# Installs CeeDocker's tray icon and control panel for the user who runs this, without administrator rights:
#
#   powershell -ExecutionPolicy Bypass -File install.ps1              installs, and starts the tray icon at each login
#   powershell -ExecutionPolicy Bypass -File install.ps1 -NoLogin     installs, but does not start it at login
#   powershell -ExecutionPolicy Bypass -File install.ps1 -Remove      removes it
#
# The engine is CeeDocker in WSL2, which this does not install: see docs/install.md.
param([switch]$NoLogin, [switch]$Remove)
$ErrorActionPreference = 'Stop'

$folder = Join-Path $env:LOCALAPPDATA 'Programs\CeeDocker'
$program = Join-Path $folder 'ceedocker.exe'
$menuLink = Join-Path ([Environment]::GetFolderPath('Programs')) 'CeeDocker.lnk'
$loginLink = Join-Path ([Environment]::GetFolderPath('Startup')) 'CeeDocker.lnk'

# Windows cannot replace a program that runs. Only the installed one is ended.
Get-Process ceedocker -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $program } | ForEach-Object {
    Stop-Process -Id $_.Id -Force
    $_.WaitForExit(5000) | Out-Null
}

if ($Remove) {
    foreach ($path in $menuLink, $loginLink, $program, (Join-Path $folder 'CeeDocker.ico')) {
        if (Test-Path $path) { Remove-Item $path }
    }
    if ((Test-Path $folder) -and -not (Get-ChildItem $folder)) { Remove-Item $folder }
    Write-Output 'Removed CeeDocker from Windows. The engine in WSL is as it was.'
    exit 0
}

New-Item -ItemType Directory -Force $folder | Out-Null
foreach ($name in 'ceedocker.exe', 'CeeDocker.ico') {
    Copy-Item (Join-Path $PSScriptRoot $name) $folder -Force
}

# ceedocker.exe starts wsl.exe, and both are console programs. conhost gives them a console without a window.
function New-Link($path, $arguments) {
    $link = (New-Object -ComObject WScript.Shell).CreateShortcut($path)
    $link.TargetPath = Join-Path $env:SystemRoot 'System32\conhost.exe'
    $link.Arguments = "--headless `"$program`" $arguments"
    $link.WorkingDirectory = $env:USERPROFILE
    $link.IconLocation = Join-Path $folder 'CeeDocker.ico'
    $link.Description = 'CeeDocker'
    $link.Save()
}
New-Link $menuLink 'tray --open'
if (-not $NoLogin) {
    New-Link $loginLink 'tray'
} elseif (Test-Path $loginLink) {
    Remove-Item $loginLink
}
Write-Output "Installed $program"
Write-Output 'Open CeeDocker from the Start menu: its icon appears beside the clock, and its control panel opens.'
