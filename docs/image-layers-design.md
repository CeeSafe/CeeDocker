# Design: images that share their layers

It is about `shared-vm` and `linux-native` as root. Apple's `container` stores images in its own way, and without root there is no
OverlayFS mount, so there every image keeps all its files.

## Goal

An image stores only what no other image has. Before, each had a full copy of its files: `docker tag` copied hundreds of megabytes, and so
did every build, even one that changed a single file.

## How images are stored

A version of an image is a folder with a list of its layers, the topmost first. There are two places for layers, in
`~/.ceedocker/linux`:

| Folder | Layers of | Removed |
|---|---|---|
| `l/<key>/f` | Images that were pulled or loaded | With the last image that has them |
| `build-layers/<id>/f` | [Builds](layer-cache-design.md) | By the limit of the build cache or `docker builder prune`. While an image has them they stay, but after `prune` no build uses them again |

A container is an OverlayFS mount of the layers and a folder for what it writes. What only reads an image, such as `save`, gets a read-only
mount of it. A list with `<image>/<version>/rootfs` for all files is still read, so images of older versions work as before. They share their
files once they are pulled again.

## Pulling

Layers that another image has are not downloaded again. CeeDocker downloads public images itself (`src/registry_pull.cee`): one connection to
the registry carries all requests, and up to six layers come side by side. Each file is checked against its digest before it gets its name.

`skopeo` downloads in all other cases, and whenever that fails. It is used for a registry if this machine has any login (`docker login`,
`skopeo login`), a proxy, or settings for registries, their certificates or signatures. `CEEDOCKER_PULL=skopeo` always uses it, and
`CEEDOCKER_PULL=trace` says why it was used after a failure.

Images in Docker's older format keep all their settings this way. `skopeo` rewrites those settings and drops some, so such an image has another ID
once it is pulled again, with the same files.

`tar` unpacks each layer into an empty folder, and the marks for deleted
files are turned into those of OverlayFS.

- **The key of a layer** is the SHA-256 of the key of the layer below and of the digest of its archive. That digest was checked at the download.
  The IDs that an image claims for its layers are not: with those, one image could put its files in the place of another's.
- **Links cannot lead out**, as each archive is unpacked apart from the layers below. Attributes of OverlayFS itself are left out.
- **Folders that an archive does not list** get the owner and permissions they have in the layers below.
- **What this cannot do** goes the older way, with `umoci` and a full copy: files in a folder that is a link below, links to files of
  other layers, and names that are not UTF-8.
- **A layer counts** once its files are surely on the disk. One that a crash left halfway is unpacked again.

## Pushing

`push` sends an image layer by layer, and `skopeo` leaves out those that the registry has.

- **A layer that was pulled** is sent as the archive it came in, so an image keeps the layers of its base. The archive is with the pulled
  image: once that is removed, a new archive is made, which the registry does not know yet.
- **Other layers** get an archive when they are pushed. It is always the same for the same layer, or a second push would send it again.
- **Deleted files** are those that the layers below show, and the layers together with this one do not. So what OverlayFS notes itself, partly in
  attributes that need a tool of their own, is not read. Their marks are mounted over the layer, and one pass archives both in the order
  of the names. At the end of an archive, the marks would change the times of folders that are unpacked already.
- **The IDs of layers** in the settings of a pulled image are only its claims. If two images disagree on one, a new archive is made.
- If any of this fails, all files are sent as one layer.

## What must not go too early

`l/lock` has three places. Pulls, loads and builds hold the first together, and unused layers are only removed when none runs. The second lets one
pull unpack at a time. Containers that are being made, `tag`, `push` until it has the archives, and the
trimming of the build cache hold the third, and removing an image waits for them.

An image that a container has is not removed, also if the container is stopped.

## Not part of this

- `save` still writes one layer with all files.
- `docker images` shows the size of all layers of an image, as Docker does, and not how much of it is shared.
