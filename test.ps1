$ErrorActionPreference = 'Stop'

function Assert-True {
    param(
        [bool]$Condition,
        [string]$Message
    )
    if (-not $Condition) {
        throw "ASSERTION FAILED: $Message"
    }
}

$buildScript = Join-Path $PSScriptRoot 'build.ps1'
$exe = Join-Path $PSScriptRoot 'StartMenuShortcut.exe'

Write-Host '1. Building StartMenuShortcut.exe...'
& $buildScript
Assert-True (Test-Path $exe) 'StartMenuShortcut.exe must exist after build'

$tempRoot = Join-Path $env:TEMP ('StartMenuShortcutTest_' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tempRoot -Force | Out-Null

try {
    $ws = New-Object -ComObject WScript.Shell

    # 2. Basic shortcut creation test (notepad.exe)
    Write-Host '2. Testing shortcut creation for notepad.exe...'
    $basicOut = Join-Path $tempRoot 'basic'
    $notepad = 'C:\Windows\System32\notepad.exe'
    $proc = Start-Process -FilePath $exe -ArgumentList @('--user', "`"$notepad`"", '--out-dir', "`"$basicOut`"", '--quiet', '--force') -Wait -PassThru
    Assert-True ($proc.ExitCode -eq 0) "Expected exit code 0, got $($proc.ExitCode)"

    $lnkPath = Join-Path $basicOut 'notepad.lnk'
    Assert-True (Test-Path $lnkPath) "Expected shortcut at $lnkPath"

    $sc = $ws.CreateShortcut($lnkPath)
    Assert-True ($sc.TargetPath -ieq $notepad) "TargetPath mismatch: $($sc.TargetPath)"
    Assert-True ($sc.WorkingDirectory -ieq 'C:\Windows\System32') "WorkingDirectory mismatch: $($sc.WorkingDirectory)"
    Assert-True ($sc.IconLocation -ieq "$notepad,0") "IconLocation mismatch: $($sc.IconLocation)"
    Assert-True (-not [string]::IsNullOrWhiteSpace($sc.Description)) 'Description should be non-empty'

    # 3. Special characters path test
    Write-Host '3. Testing path with spaces and special characters...'
    $srcSpecialDir = Join-Path $tempRoot 'src'
    $outSpecialDir = Join-Path $tempRoot 'out'
    New-Item -ItemType Directory -Path $srcSpecialDir -Force | Out-Null
    $specialExe = Join-Path $srcSpecialDir "My Tool & App's (1).exe"
    Copy-Item -Path $notepad -Destination $specialExe -Force

    $proc = Start-Process -FilePath $exe -ArgumentList @('--user', "`"$specialExe`"", '--out-dir', "`"$outSpecialDir`"", '--quiet', '--force') -Wait -PassThru
    Assert-True ($proc.ExitCode -eq 0) "Special-char test exit code expected 0, got $($proc.ExitCode)"

    $specialLnk = Join-Path $outSpecialDir "My Tool & App's (1).lnk"
    Assert-True (Test-Path $specialLnk) "Expected shortcut at $specialLnk"

    $scSpecial = $ws.CreateShortcut($specialLnk)
    Assert-True ($scSpecial.TargetPath -ieq $specialExe) "Special TargetPath mismatch: $($scSpecial.TargetPath)"
    Assert-True ($scSpecial.WorkingDirectory -ieq $srcSpecialDir) "Special WorkingDirectory mismatch: $($scSpecial.WorkingDirectory)"

    # 4. Existing shortcut without --force in --quiet mode
    Write-Host '4. Testing overwrite guard without --force in --quiet mode...'
    $proc = Start-Process -FilePath $exe -ArgumentList @('--user', "`"$notepad`"", '--out-dir', "`"$basicOut`"", '--quiet') -Wait -PassThru
    Assert-True ($proc.ExitCode -eq 2) "Expected exit code 2 when shortcut exists without --force, got $($proc.ExitCode)"

    # 5. Non-.exe rejection test
    Write-Host '5. Testing non-.exe rejection...'
    $txtFile = Join-Path $tempRoot 'not_an_exe.txt'
    Set-Content -Path $txtFile -Value 'hello'
    $proc = Start-Process -FilePath $exe -ArgumentList @('--user', "`"$txtFile`"", '--out-dir', "`"$basicOut`"", '--quiet', '--force') -Wait -PassThru
    Assert-True ($proc.ExitCode -ne 0) "Expected non-zero exit code for non-.exe, got $($proc.ExitCode)"

    # 6. Install / Uninstall round-trip test
    Write-Host '6. Testing --install / --uninstall round-trip...'
    $installDir = Join-Path $env:LOCALAPPDATA 'Programs\StartMenuShortcut'
    $installedExe = Join-Path $installDir 'StartMenuShortcut.exe'
    $userKey = 'HKCU:\Software\Classes\exefile\shell\StartMenuShortcut.CurrentUser'
    $allUsersKey = 'HKCU:\Software\Classes\exefile\shell\StartMenuShortcut.AllUsers'
    $uninstallKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\StartMenuShortcut'

    $proc = Start-Process -FilePath $exe -ArgumentList @('--install', '--quiet') -Wait -PassThru
    Assert-True ($proc.ExitCode -eq 0) "Install failed with exit code $($proc.ExitCode)"
    Assert-True (Test-Path $installedExe) "Installed exe missing at $installedExe"
    Assert-True (Test-Path $userKey) "Registry key missing: $userKey"
    Assert-True (Test-Path $allUsersKey) "Registry key missing: $allUsersKey"
    Assert-True (Test-Path $uninstallKey) "Uninstall registry key missing: $uninstallKey"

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
    Assert-True ($uninstallProps.UninstallString -eq "`"$installedExe`" --uninstall") "Unexpected UninstallString: $($uninstallProps.UninstallString)"
    Assert-True ($uninstallProps.QuietUninstallString -eq "`"$installedExe`" --uninstall --quiet") "Unexpected QuietUninstallString: $($uninstallProps.QuietUninstallString)"

    $proc = Start-Process -FilePath $exe -ArgumentList @('--uninstall', '--quiet') -Wait -PassThru
    Assert-True ($proc.ExitCode -eq 0) "Uninstall failed with exit code $($proc.ExitCode)"
    Assert-True (-not (Test-Path $userKey)) "User registry key was not removed: $userKey"
    Assert-True (-not (Test-Path $allUsersKey)) "All-users registry key was not removed: $allUsersKey"
    Assert-True (-not (Test-Path $uninstallKey)) "Uninstall registry key was not removed: $uninstallKey"
    Assert-True (-not (Test-Path $installDir)) "Install directory was not removed: $installDir"

    Write-Host 'ALL TESTS PASSED'
}
finally {
    if (Test-Path $tempRoot) {
        Remove-Item -Path $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}
