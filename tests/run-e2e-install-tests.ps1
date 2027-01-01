[CmdletBinding()]
param(
    [string]$ExePath
)

$ErrorActionPreference = 'Stop'

function Assert-True {
    param(
        [Parameter(Mandatory = $true)]
        [bool]$Condition,
        [Parameter(Mandatory = $true)]
        [string]$Message
    )
    if (-not $Condition) {
        throw "ASSERTION FAILED: $Message"
    }
}

$repoRoot = Split-Path -Path $PSScriptRoot -Parent
if ([string]::IsNullOrWhiteSpace($ExePath)) {
    $ExePath = Join-Path $repoRoot 'StartMenuShortcut.exe'
}
Assert-True (Test-Path -Path $ExePath) "StartMenuShortcut.exe not found at $ExePath"

$installDir = Join-Path $env:LOCALAPPDATA 'Programs\StartMenuShortcut'
$installedExe = Join-Path $installDir 'StartMenuShortcut.exe'
$userKey = 'HKCU:\Software\Classes\exefile\shell\StartMenuShortcut.CurrentUser'
$allUsersKey = 'HKCU:\Software\Classes\exefile\shell\StartMenuShortcut.AllUsers'
$uninstallKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\StartMenuShortcut'

$backupDir = Join-Path $env:TEMP ('StartMenuShortcutBackup_' + [Guid]::NewGuid().ToString('N'))
$backupExe = Join-Path $backupDir 'StartMenuShortcut.exe'
$wasInstalled = (Test-Path -Path $installedExe) -or (Test-Path -Path $userKey) -or (Test-Path -Path $allUsersKey) -or (Test-Path -Path $uninstallKey)

if ($wasInstalled -and (Test-Path -Path $installedExe)) {
    New-Item -ItemType Directory -Path $backupDir -Force | Out-Null
    Copy-Item -Path $installedExe -Destination $backupExe -Force
    Write-Host 'Backed up existing StartMenuShortcut installation for restoration.'
}

try {
    Write-Host '1. Testing --install --quiet...'
    $proc = Start-Process -FilePath $ExePath -ArgumentList @('--install', '--quiet') -Wait -PassThru
    Assert-True ($proc.ExitCode -eq 0) "Install failed with exit code $($proc.ExitCode)"
    Assert-True (Test-Path -Path $installedExe) "Installed exe missing at $installedExe"
    Assert-True (Test-Path -Path $userKey) "Registry key missing: $userKey"
    Assert-True (Test-Path -Path $allUsersKey) "Registry key missing: $allUsersKey"
    Assert-True (Test-Path -Path $uninstallKey) "Uninstall registry key missing: $uninstallKey"

    $userLabel = (Get-ItemProperty -Path $userKey).'(default)'
    $userCmd = (Get-ItemProperty -Path "$userKey\command").'(default)'
    $allLabel = (Get-ItemProperty -Path $allUsersKey).'(default)'
    $allProps = Get-ItemProperty -Path $allUsersKey
    $allCmd = (Get-ItemProperty -Path "$allUsersKey\command").'(default)'
    $uninstallProps = Get-ItemProperty -Path $uninstallKey

    Assert-True ($userLabel -eq 'Create Start Menu shortcut (Current User)') "Unexpected user label: $userLabel"
    Assert-True ($userCmd -eq "`"$installedExe`" --user `"%1`"") "Unexpected user command: $userCmd"
    Assert-True ($allLabel -eq 'Create Start Menu shortcut (All Users)') "Unexpected all-users label: $allLabel"
    Assert-True ($null -ne $allProps.PSObject.Properties['HasLUAShield']) 'Missing HasLUAShield property on all-users key'
    Assert-True ($allCmd -eq "`"$installedExe`" --all-users `"%1`"") "Unexpected all-users command: $allCmd"
    Assert-True ($uninstallProps.DisplayName -eq 'Start Menu Shortcut') "Unexpected DisplayName: $($uninstallProps.DisplayName)"
    Assert-True ($uninstallProps.DisplayVersion -eq '1.0.0') "Unexpected DisplayVersion: $($uninstallProps.DisplayVersion)"
    Assert-True ($uninstallProps.Publisher -eq 'zgndia') "Unexpected Publisher: $($uninstallProps.Publisher)"
    Assert-True ($uninstallProps.InstallLocation -eq $installDir) "Unexpected InstallLocation: $($uninstallProps.InstallLocation)"
    Assert-True ($uninstallProps.DisplayIcon -eq $installedExe) "Unexpected DisplayIcon: $($uninstallProps.DisplayIcon)"
    Assert-True ($uninstallProps.UninstallString -eq "`"$installedExe`" --uninstall") "Unexpected UninstallString: $($uninstallProps.UninstallString)"
    Assert-True ($uninstallProps.QuietUninstallString -eq "`"$installedExe`" --uninstall --quiet") "Unexpected QuietUninstallString: $($uninstallProps.QuietUninstallString)"
    Assert-True ($uninstallProps.URLInfoAbout -eq 'https://github.com/zgndia/start-menu-shortcut') "Unexpected URLInfoAbout: $($uninstallProps.URLInfoAbout)"
    Assert-True ($uninstallProps.NoModify -eq 1) "Unexpected NoModify: $($uninstallProps.NoModify)"
    Assert-True ($uninstallProps.NoRepair -eq 1) "Unexpected NoRepair: $($uninstallProps.NoRepair)"

    Write-Host '2. Testing idempotent re-install (--install --quiet)...'
    $proc = Start-Process -FilePath $ExePath -ArgumentList @('--install', '--quiet') -Wait -PassThru
    Assert-True ($proc.ExitCode -eq 0) "Re-install failed with exit code $($proc.ExitCode)"
    Assert-True (Test-Path -Path $installedExe) 'Installed exe missing after re-install'
    Assert-True (Test-Path -Path $userKey) 'User key missing after re-install'
    Assert-True (Test-Path -Path $allUsersKey) 'All-users key missing after re-install'
    Assert-True (Test-Path -Path $uninstallKey) 'Uninstall key missing after re-install'

    Write-Host '3. Testing --uninstall --quiet...'
    $proc = Start-Process -FilePath $ExePath -ArgumentList @('--uninstall', '--quiet') -Wait -PassThru
    Assert-True ($proc.ExitCode -eq 0) "Uninstall failed with exit code $($proc.ExitCode)"
    Assert-True (-not (Test-Path -Path $userKey)) "User registry key was not removed: $userKey"
    Assert-True (-not (Test-Path -Path $allUsersKey)) "All-users registry key was not removed: $allUsersKey"
    Assert-True (-not (Test-Path -Path $uninstallKey)) "Uninstall registry key was not removed: $uninstallKey"
    Assert-True (-not (Test-Path -Path $installDir)) "Install directory was not removed: $installDir"

    Write-Host '4. Testing idempotent re-uninstall (--uninstall --quiet)...'
    $proc = Start-Process -FilePath $ExePath -ArgumentList @('--uninstall', '--quiet') -Wait -PassThru
    Assert-True ($proc.ExitCode -eq 0) "Re-uninstall failed with exit code $($proc.ExitCode)"

    Write-Host 'ALL E2E INSTALL TESTS PASSED'
}
finally {
    if ($wasInstalled -and (Test-Path -Path $backupExe)) {
        Write-Host 'Restoring pre-existing StartMenuShortcut installation...'
        $restoreProc = Start-Process -FilePath $backupExe -ArgumentList @('--install', '--quiet') -Wait -PassThru
        if ($restoreProc.ExitCode -ne 0) {
            throw "Failed to restore pre-existing StartMenuShortcut installation (exit code $($restoreProc.ExitCode))."
        }
        Assert-True (Test-Path -Path $installedExe) 'Restored exe missing'
        Assert-True (Test-Path -Path $userKey) 'Restored user registry key missing'
        Assert-True (Test-Path -Path $allUsersKey) 'Restored all-users registry key missing'
        Assert-True (Test-Path -Path $uninstallKey) 'Restored uninstall registry key missing'
        Write-Host 'Pre-existing installation restored.'
    }
    elseif (-not $wasInstalled) {
        if ((Test-Path -Path $userKey) -or (Test-Path -Path $allUsersKey) -or (Test-Path -Path $uninstallKey) -or (Test-Path -Path $installDir)) {
            [void](Start-Process -FilePath $ExePath -ArgumentList @('--uninstall', '--quiet') -Wait -PassThru)
        }
    }

    if (Test-Path -Path $backupDir) {
        Remove-Item -Path $backupDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}
