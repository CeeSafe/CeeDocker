# Design: a layer cache for the Linux builder

Status: done, in [three parts](#in-three-pull-requests). It is about `shared-vm` and `linux-native`;
`apple-container` uses BuildKit, which has a cache.

## Goal

A build runs only the steps that changed and those after them, by the rules people know from Docker. A wrong hit is worse than a
slow build: when in doubt, a step runs.

## Where the time went before

Measured in a shared VM with `node:22` (1152 MB, 33,527 files), on a busy Mac:

| What | Time |
|---|---|
| A build with only `FROM node:22` and `RUN true` | 16 and 19 s |
| One full copy of the image's files (a build makes two) | 5 to 7 s |
| Mounting an overlay on them instead | 5 ms |
| Hashing 750 MB of files | 3.5 s |

So the copies cost more than many steps do. Keeping a full copy for each step would also take 1.1 GB each time.

## Proposal

**Each step that changes files becomes a layer.** `RUN`, `COPY`, `ADD` and `WORKDIR` run on an OverlayFS mount of the base image and
the layers before. What the step wrote is moved to `linux/build-layers/<id>/f`, with a small file beside it that has its key.
`linux/build-layers/keys/<key>` has the ID, so that `--no-cache` can replace a layer that other builds are using. `ENV`, `CMD`, `LABEL` and the like only change settings. They are always applied again, which costs nothing.

**At the end** the mount is copied into the image's folder, as now. Images stay independent of the cache, so containers, `push` and
`save` do not change, and emptying the cache cannot break an image. If the last layer is the one that the image
already has, its files are left alone.

**A step is reused if its key is the same.** The key is the SHA-256 of the ID of the layer before and:

| Step | What else is in the key |
|---|---|
| `FROM` | The version of the image's files, so a newly pulled or rebuilt base starts over |
| `RUN` | Command, `<<EOF` texts, shell, user, folder, platform, `ENV`, declared `ARG`s, and the `--mount` options |
| `RUN --mount=type=bind` | Also the content of the mounted files |
| `COPY`, `ADD` | Options, target, and for each file its path, content, permissions, or for `--from` the ID of the last layer it takes from |

A layer's ID is random. So a stage that ran again also runs what copies from it, even if the copied files are the same; BuildKit
compares them. Extended attributes of files in the build folder are not looked at.

If files of the build folder change while a step reads them, which their sizes and times show, its layer is not kept.

As in Docker, these are **not** in the key: the times of files, the values of secrets, what is in a `type=cache` mount, and the
proxy variables. `RUN apt-get update` is therefore reused until something before it changes, or with `--no-cache`.

The key uses the ID of the layer before, not its key. If a layer is removed and made again, those that were made on top of the
old one are no longer found, and cannot end up on different files.

## What can go wrong

- **Too many layers.** With 60 layers and full paths, `mount` succeeded and silently left out the base image: Linux cuts the list at
  4096 characters. The builder therefore uses short relative paths, and before the limit, at about 170 layers, it
  copies them into one.
- **Two builds at once.** A lock for each key: the second build waits, and then uses the first one's layer. `RUN --mount=type=cache`
  has such locks already.
- **A build that is stopped halfway.** A layer gets its name only when it is complete. Half-made ones are removed by the next build.
- **A crash of the machine.** Files written just before can be empty afterwards. A build therefore ends with a `sync`, and layers
  without one count only until the next start.
- **Removing what is in use.** Builds hold a shared lock on the cache; removing layers needs it alone. A base image's files stay as
  long as a build has them mounted.
- **Secrets.** If a command writes a secret to a file, it is in the image, and then also in the cache after the image is gone. The
  folder will be readable only by its owner, and the docs will say so.
- **No OverlayFS.** Without root, `linux-native` keeps building as now, without a cache.

## In three pull requests

1. **Overlay instead of copies**, without reuse: done. Each stage is one mount, and a build makes one full copy instead of one for each
   stage and one more. The builder's main function, about 470 lines, is split into steps.
2. **Keys and reuse**, with `--no-cache` and Docker's `nocache`. Done. Reused steps say `Using cache`, as in Docker.
3. **Size limit and removal**: done. After a build, the layers not used for longest go until the rest is below the limit. Of one build,
   the last steps go first, as they are of no use without those before. A layer that `--no-cache` replaced goes at once.

Measured after the second part, with `node:22` on a busy Mac: a rebuild without changes takes 0.1 seconds instead of 11 to 15, and one
with a changed file in the second of three steps 6 seconds, mostly for the full copy.

Tests for each: the same Dockerfile built with and without the cache must give the same files, owners and permissions. Then one change
at a time, to see that exactly the right steps run again; two builds at once; a build stopped halfway; and both smoke tests.

## Not part of this

- Images that share their layers. It would save the last copy and much disk space, but changes containers, `push`, `save` and
  `load`. The layers made here are a base for it.
- `--cache-from`, `--cache-to`, and a cache shared between computers.
- Skipping stages that the target does not need, and running stages side by side.

## Decided

1. The cache is on by default, as in Docker.
2. Its limit is 10 GB, with the variable `CEEDOCKER_BUILD_CACHE_SIZE` to change it. The caches of `RUN --mount=type=cache` do not count.
3. `docker builder prune` empties it. `docker image prune` leaves the build caches alone, as in Docker.
