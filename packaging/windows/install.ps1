# Installs CeeDocker's tray icon and control panel for the user who runs this, without administrator rights:
#
#   powershell -ExecutionPolicy Bypass -File install.ps1              installs, and starts the tray icon at each login
#   powershell -ExecutionPolicy Bypass -File install.ps1 -NoLogin     installs, but does not start it at login
#   powershell -ExecutionPolicy Bypass -File install.ps1 -Remove      removes it
#
# The engine is CeeDocker in WSL2, which this does not install: see docs/install.md. If Docker's client is beside this
# script (docker.exe, docker-compose.exe and docker-buildx.exe, each optional), it is installed too, and connected to the
# engine. The folder goes into the user's PATH, for `docker` and `ceedocker`.
param([switch]$NoLogin, [switch]$Remove)
$ErrorActionPreference = 'Stop'

$folder = Join-Path $env:LOCALAPPDATA 'Programs\CeeDocker'
$program = Join-Path $folder 'ceedocker.exe'
$menuLink = Join-Path ([Environment]::GetFolderPath('Programs')) 'CeeDocker.lnk'
$plugins = Join-Path $env:USERPROFILE '.docker\cli-plugins'
$pluginNames = 'docker-compose.exe', 'docker-buildx.exe'
# Which plugins this script put there: another Docker's stay.
$ownPlugins = Join-Path $folder 'plugins.txt'
$loginLink = Join-Path ([Environment]::GetFolderPath('Startup')) 'CeeDocker.lnk'

# Windows cannot replace a program that runs. Only the installed one is ended.
$hadIcon = $false
Get-Process ceedocker -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $program } | ForEach-Object {
    $hadIcon = $true
    Stop-Process -Id $_.Id -Force
    $_.WaitForExit(5000) | Out-Null
}

# Unlike `setx` and GetEnvironmentVariable, this keeps variables such as %USERPROFILE% in PATH as they are.
function Set-OwnPath([bool]$wanted) {
    $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment', $true)
    $old = [string]$key.GetValue('Path', '', 'DoNotExpandEnvironmentNames')
    $entries = @($old -split ';' | Where-Object { $_ -and $_.TrimEnd('\') -ne $folder })
    if ($wanted) { $entries += $folder }
    $new = $entries -join ';'
    if ($new -ne $old) {
        $key.SetValue('Path', $new, 'ExpandString')
        # Setting any variable this way tells Windows that they changed, for terminals opened from now on.
        [Environment]::SetEnvironmentVariable('CEEDOCKER_INSTALL', $null, 'User')
    }
    $key.Close()
}

if ($Remove) {
    $docker = Join-Path $folder 'docker.exe'
    if (Test-Path $docker) {
        # What it says on its error output is no reason to stop.
        $ErrorActionPreference = 'Continue'
        if ((& $docker context show 2>$null) -eq 'ceedocker') { & $docker context use default 2>$null | Out-Null }
        & $docker context rm ceedocker 2>$null | Out-Null
        $ErrorActionPreference = 'Stop'
    }
    if (Test-Path $ownPlugins) {
        Get-Content $ownPlugins | Where-Object { $_ -in $pluginNames } | ForEach-Object {
            $path = Join-Path $plugins $_
            if (Test-Path $path) { Remove-Item $path }
        }
    }
    Set-OwnPath $false
    foreach ($path in $menuLink, $loginLink, $program, $docker, $ownPlugins, (Join-Path $folder 'CeeDocker.ico')) {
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
Set-OwnPath $true
$hasClient = Test-Path (Join-Path $PSScriptRoot 'docker.exe')
if ($hasClient) {
    Copy-Item (Join-Path $PSScriptRoot 'docker.exe') $folder -Force
    $own = @(if (Test-Path $ownPlugins) { Get-Content $ownPlugins })
    foreach ($name in $pluginNames) {
        $from = Join-Path $PSScriptRoot $name
        $to = Join-Path $plugins $name
        if ((Test-Path $from) -and ((-not (Test-Path $to)) -or ($name -in $own))) {
            New-Item -ItemType Directory -Force $plugins | Out-Null
            Copy-Item $from $to -Force
            if ($name -notin $own) { $own += $name }
        }
    }
    Set-Content $ownPlugins $own
}
Write-Output "Installed $program"
if ($hasClient) {
    & $program setup --use
    if ($LASTEXITCODE -ne 0) { Write-Output "Docker's client is not connected yet. Once CeeDocker runs in WSL, run: ceedocker setup --use" }
    Write-Output 'Open a new terminal to use docker and ceedocker.'
}

# The icon keeps WSL on, and with it the engine and its containers: without it, they stop soon after an update.
function Start-Icon {
    $conhost = Join-Path $env:SystemRoot 'System32\conhost.exe'
    $words = "--headless `"$program`" tray"
    $desktops = @(Get-Process explorer -ErrorAction SilentlyContinue | ForEach-Object { $_.SessionId })
    if ($desktops -contains (Get-Process -Id $PID).SessionId) {
        Start-Process $conhost $words -WorkingDirectory $env:USERPROFILE
        return $true
    }
    if (-not $desktops) { return $false }
    # Over SSH this is another session than the desktop's, where nobody would see the icon. A task runs in the desktop's.
    $task = 'CeeDockerStartIcon'
    $action = New-ScheduledTaskAction -Execute $conhost -Argument $words -WorkingDirectory $env:USERPROFILE
    $who = New-ScheduledTaskPrincipal -UserId ([Security.Principal.WindowsIdentity]::GetCurrent().Name) -LogonType Interactive
    # A task ends its program after three days, unless told otherwise, and on a laptop that is not plugged in.
    $settings = New-ScheduledTaskSettingsSet -ExecutionTimeLimit 0 -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
    Register-ScheduledTask -TaskName $task -Action $action -Principal $who -Settings $settings -Force | Out-Null
    Start-ScheduledTask $task
    for ($i = 0; $i -lt 40 -and -not (Get-Process ceedocker -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $program }); $i++) {
        Start-Sleep -Milliseconds 250
    }
    Unregister-ScheduledTask $task -Confirm:$false
    return $i -lt 40
}

$isShown = $false
if ($hadIcon -or -not $NoLogin) {
    try { $isShown = Start-Icon } catch { Write-Output "The icon could not be started: $_" }
}
if ($isShown) {
    Write-Output 'The icon is beside the clock. Its menu opens the control panel.'
} else {
    Write-Output 'Open CeeDocker from the Start menu: its icon appears beside the clock, and its control panel opens.'
}
