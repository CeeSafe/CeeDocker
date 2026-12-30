# Installs CeeDocker on Windows, or updates it, from a GitHub release (https://github.com/CeeSafe/CeeDocker; docs/install.md):
#
#   irm https://ceesafe.github.io/CeeDocker/install.ps1 | iex
#
# The engine goes into WSL2, with the packages it needs, for which Linux asks for your password there. The tray icon, the
# control panel and `ceedocker` go into your Windows user folder. It needs no administrator.
#
# $env:CEEDOCKER_VERSION = "v0.1.0"   installs that release instead of the latest
# $env:CEEDOCKER_WSL_DISTRO           the distribution for the engine, instead of WSL's default one
# $env:CEEDOCKER_SSH_HOST             uses the engine of that computer, so that nothing goes into WSL
#
# The archive is checked against the release's SHA256SUMS before anything is installed.
& {
    $ErrorActionPreference = 'Stop'
    # Windows PowerShell shows the progress of a download so often that it takes many times as long.
    $ProgressPreference = 'SilentlyContinue'
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $repo = 'CeeSafe/CeeDocker'
    $version = if ($env:CEEDOCKER_VERSION) { $env:CEEDOCKER_VERSION } else { 'latest' }

    # PROCESSOR_ARCHITEW6432 is set in a 32-bit process on 64-bit Windows.
    $machine = if ($env:PROCESSOR_ARCHITEW6432) { $env:PROCESSOR_ARCHITEW6432 } else { $env:PROCESSOR_ARCHITECTURE }
    $arch = switch ($machine) {
        'AMD64' { 'x64' }
        'ARM64' { 'arm64' }
        default { throw "ceedocker install: there is no CeeDocker for Windows on '$machine'" }
    }

    $wslWords = @()
    if (-not $env:CEEDOCKER_SSH_HOST) {
        $env:WSL_UTF8 = '1'
        $names = @()
        if (Get-Command wsl.exe -ErrorAction SilentlyContinue) {
            # The first one listed is the default one.
            $names = @(& wsl.exe --list --quiet 2>$null | ForEach-Object { "$_".Replace("`0", '').Trim() } | Where-Object { $_ })
        }
        $distro = if ($env:CEEDOCKER_WSL_DISTRO) { $env:CEEDOCKER_WSL_DISTRO } else { $names | Select-Object -First 1 }
        if (-not $distro -or $distro -notin $names -or $distro -like 'docker-desktop*') {
            throw ("ceedocker install: the engine needs a Linux distribution in WSL2, such as Ubuntu. As an administrator, run" +
                " 'wsl --install -d Ubuntu', restart Windows if it asks for that, open Ubuntu once, and run this again")
        }
        $wslWords = @('-d', $distro)
    }

    # CEEDOCKER_DOWNLOAD_BASE (a URL of a folder with the files) is for tests.
    $base = if ($env:CEEDOCKER_DOWNLOAD_BASE) { $env:CEEDOCKER_DOWNLOAD_BASE }
        elseif ($version -eq 'latest') { "https://github.com/$repo/releases/latest/download" }
        else { "https://github.com/$repo/releases/download/$version" }
    $asset = "ceedocker-windows-$arch.zip"
    $work = Join-Path ([IO.Path]::GetTempPath()) ([Guid]::NewGuid().ToString())
    New-Item -ItemType Directory -Path $work | Out-Null
    try {
        Write-Host "ceedocker install: downloading $asset ($version)"
        foreach ($name in $asset, 'SHA256SUMS') {
            Invoke-WebRequest -UseBasicParsing "$base/$name" -OutFile (Join-Path $work $name)
        }
        $line = Get-Content (Join-Path $work 'SHA256SUMS') | Where-Object { $_.EndsWith("  $asset") } | Select-Object -First 1
        if (-not $line) { throw "ceedocker install: SHA256SUMS has no line for $asset" }
        $actual = (Get-FileHash -Algorithm SHA256 (Join-Path $work $asset)).Hash
        if ($actual -ne ($line -split '\s+')[0]) {
            throw "ceedocker install: $asset does not match its SHA-256 in SHA256SUMS; nothing was installed"
        }
        $new = Join-Path $work 'new'
        Expand-Archive (Join-Path $work $asset) -DestinationPath $new
        if ($wslWords) {
            Write-Host "ceedocker install: installing the engine in $distro"
            & wsl.exe @wslWords --cd (Join-Path $new 'wsl') -- sh ./install.sh --from . --packages
            if ($LASTEXITCODE -ne 0) { throw "ceedocker install: the engine could not be installed in $distro" }
        }
        # In a process of its own, as Windows may allow no script files in this one.
        & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $new 'install.ps1')
        if ($LASTEXITCODE -ne 0) { throw 'ceedocker install: the part for Windows could not be installed' }
        Write-Host 'ceedocker install: done. Open a new terminal to use ceedocker'
    }
    finally {
        Remove-Item -Recurse -Force $work
    }
}
