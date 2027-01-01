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

function Invoke-CliProcess {
    param(
        [Parameter(Mandatory = $true)]
        [string]$FilePath,
        [Parameter(Mandatory = $true)]
        [string]$Arguments,
        [string]$WorkingDirectory
    )
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $FilePath
    $psi.Arguments = $Arguments
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.CreateNoWindow = $true
    if ($WorkingDirectory) {
        $psi.WorkingDirectory = $WorkingDirectory
    }

    $proc = New-Object System.Diagnostics.Process
    $proc.StartInfo = $psi
    [void]$proc.Start()
    $stdOut = $proc.StandardOutput.ReadToEnd()
    $stdErr = $proc.StandardError.ReadToEnd()
    $proc.WaitForExit()
    $exitCode = $proc.ExitCode
    $proc.Dispose()

    return [PSCustomObject]@{
        ExitCode = $exitCode
        StdOut   = $stdOut
        StdErr   = $stdErr
    }
}

function Get-PeSubsystem {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )
    $bytes = [System.IO.File]::ReadAllBytes($Path)
    $peOffset = [BitConverter]::ToInt32($bytes, 0x3C)
    # PE signature (4) + COFF header (20) + Subsystem offset inside Optional Header (68)
    return [BitConverter]::ToUInt16($bytes, $peOffset + 4 + 20 + 68)
}

function Get-LongPath {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )
    if (-not ('StartMenuShortcutTestNative.PathUtil' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Text;

namespace StartMenuShortcutTestNative
{
    public static class PathUtil
    {
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern uint GetLongPathName(string lpszShortPath, StringBuilder lpszLongPath, uint cchBuffer);

        public static string GetLongPath(string path)
        {
            StringBuilder sb = new StringBuilder(1024);
            uint len = GetLongPathName(path, sb, (uint)sb.Capacity);
            if (len == 0)
            {
                return path;
            }
            if (len > sb.Capacity)
            {
                sb = new StringBuilder((int)len + 1);
                len = GetLongPathName(path, sb, (uint)sb.Capacity);
                if (len == 0)
                {
                    return path;
                }
            }
            return sb.ToString();
        }
    }
}
'@
    }
    return [StartMenuShortcutTestNative.PathUtil]::GetLongPath($Path)
}

$repoRoot = Split-Path -Path $PSScriptRoot -Parent
if ([string]::IsNullOrWhiteSpace($ExePath)) {
    $ExePath = Join-Path $repoRoot 'StartMenuShortcut.exe'
}

Write-Host '1. Binary smoke checks...'
Assert-True (Test-Path -Path $ExePath) "StartMenuShortcut.exe not found at $ExePath"

$versionInfo = [System.Diagnostics.FileVersionInfo]::GetVersionInfo($ExePath)
Assert-True ($versionInfo.ProductName -eq 'Start Menu Shortcut') "Unexpected ProductName: $($versionInfo.ProductName)"
Assert-True ($versionInfo.CompanyName -eq 'zgndia') "Unexpected CompanyName: $($versionInfo.CompanyName)"
Assert-True ($versionInfo.FileVersion -eq '1.0.0.0') "Unexpected FileVersion: $($versionInfo.FileVersion)"

$subsystem = Get-PeSubsystem -Path $ExePath
Assert-True ($subsystem -eq 2) "Expected PE Windows GUI subsystem (2), got $subsystem"

$tempRoot = Join-Path $env:TEMP ('StartMenuShortcutInt_' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tempRoot -Force | Out-Null
$tempRoot = Get-LongPath -Path $tempRoot

try {
    $ws = New-Object -ComObject WScript.Shell
    $notepad = 'C:\Windows\System32\notepad.exe'

    Write-Host '2. Basic --user shortcut creation for notepad.exe...'
    $basicOut = Join-Path $tempRoot 'basic'
    $res = Invoke-CliProcess -FilePath $ExePath -Arguments "--user `"$notepad`" --out-dir `"$basicOut`" --quiet --force"
    Assert-True ($res.ExitCode -eq 0) "Expected exit 0, got $($res.ExitCode). StdErr: $($res.StdErr)"
    $basicLnk = Join-Path $basicOut 'notepad.lnk'
    Assert-True (Test-Path -Path $basicLnk) "Expected shortcut at $basicLnk"
    $sc = $ws.CreateShortcut($basicLnk)
    Assert-True ($sc.TargetPath -ieq $notepad) "TargetPath mismatch: $($sc.TargetPath)"
    Assert-True ($sc.WorkingDirectory -ieq 'C:\Windows\System32') "WorkingDirectory mismatch: $($sc.WorkingDirectory)"
    Assert-True ($sc.IconLocation -ieq "$notepad,0") "IconLocation mismatch: $($sc.IconLocation)"
    Assert-True (-not [string]::IsNullOrWhiteSpace($sc.Description)) 'Description should be non-empty'

    Write-Host '3. Spaces and special characters in path and filename...'
    $srcSpecialDir = Join-Path $tempRoot 'src special'
    $outSpecialDir = Join-Path $tempRoot 'out special'
    New-Item -ItemType Directory -Path $srcSpecialDir -Force | Out-Null
    $specialExe = Join-Path $srcSpecialDir "My Tool & App's (1).exe"
    Copy-Item -Path $notepad -Destination $specialExe -Force
    $res = Invoke-CliProcess -FilePath $ExePath -Arguments "--user `"$specialExe`" --out-dir `"$outSpecialDir`" --quiet --force"
    Assert-True ($res.ExitCode -eq 0) "Special-char exit 0 expected, got $($res.ExitCode). StdErr: $($res.StdErr)"
    $specialLnk = Join-Path $outSpecialDir "My Tool & App's (1).lnk"
    Assert-True (Test-Path -Path $specialLnk) "Expected shortcut at $specialLnk"
    $scSpecial = $ws.CreateShortcut($specialLnk)
    Assert-True ($scSpecial.TargetPath -ieq $specialExe) "Special TargetPath mismatch: $($scSpecial.TargetPath)"
    Assert-True ($scSpecial.WorkingDirectory -ieq $srcSpecialDir) "Special WorkingDirectory mismatch: $($scSpecial.WorkingDirectory)"

    Write-Host '4. Unicode filename...'
    $unicodeDir = Join-Path $tempRoot 'unicode'
    New-Item -ItemType Directory -Path $unicodeDir -Force | Out-Null
    $unicodeName = "$([char]0x00DC)mlaut Tool $([char]0x2014) Test"
    $unicodeExe = Join-Path $unicodeDir ($unicodeName + '.exe')
    Copy-Item -Path $notepad -Destination $unicodeExe -Force
    $res = Invoke-CliProcess -FilePath $ExePath -Arguments "--user `"$unicodeExe`" --out-dir `"$unicodeDir`" --quiet --force"
    Assert-True ($res.ExitCode -eq 0) "Unicode exit 0 expected, got $($res.ExitCode). StdErr: $($res.StdErr)"
    $unicodeLnk = Join-Path $unicodeDir ($unicodeName + '.lnk')
    Assert-True (Test-Path -Path $unicodeLnk) "Expected Unicode shortcut at $unicodeLnk"
    $scUnicode = $ws.CreateShortcut($unicodeLnk)
    Assert-True ($scUnicode.TargetPath -ieq $unicodeExe) "Unicode TargetPath mismatch: $($scUnicode.TargetPath)"

    Write-Host '5. Relative target path and relative --out-dir...'
    $relRoot = Join-Path $tempRoot 'relative'
    New-Item -ItemType Directory -Path $relRoot -Force | Out-Null
    $relExe = Join-Path $relRoot 'app.exe'
    Copy-Item -Path $notepad -Destination $relExe -Force
    $res = Invoke-CliProcess -FilePath $ExePath -Arguments '--user app.exe --out-dir nested\menu --quiet --force' -WorkingDirectory $relRoot
    Assert-True ($res.ExitCode -eq 0) "Relative path exit 0 expected, got $($res.ExitCode). StdErr: $($res.StdErr)"
    $relLnk = Join-Path $relRoot 'nested\menu\app.lnk'
    Assert-True (Test-Path -Path $relLnk) "Expected relative shortcut at $relLnk"
    $scRel = $ws.CreateShortcut($relLnk)
    Assert-True ($scRel.TargetPath -ieq $relExe) "Relative TargetPath mismatch: $($scRel.TargetPath)"

    Write-Host '6. Case-insensitive CLI flags...'
    $caseOut = Join-Path $tempRoot 'case-out'
    $res = Invoke-CliProcess -FilePath $ExePath -Arguments "--USER `"$notepad`" --OUT-DIR `"$caseOut`" --FORCE --QUIET"
    Assert-True ($res.ExitCode -eq 0) "Case-insensitive flags exit 0 expected, got $($res.ExitCode). StdErr: $($res.StdErr)"
    Assert-True (Test-Path -Path (Join-Path $caseOut 'notepad.lnk')) 'Case-insensitive flags did not create shortcut'

    Write-Host '7. Dummy .exe without version info falls back to filename for Description...'
    $dummyDir = Join-Path $tempRoot 'dummy'
    New-Item -ItemType Directory -Path $dummyDir -Force | Out-Null
    $dummyExe = Join-Path $dummyDir 'NoVersionTool.exe'
    Set-Content -Path $dummyExe -Value 'MZ dummy' -NoNewline
    $res = Invoke-CliProcess -FilePath $ExePath -Arguments "--user `"$dummyExe`" --out-dir `"$dummyDir`" --quiet --force"
    Assert-True ($res.ExitCode -eq 0) "Dummy exe exit 0 expected, got $($res.ExitCode). StdErr: $($res.StdErr)"
    $scDummy = $ws.CreateShortcut((Join-Path $dummyDir 'NoVersionTool.lnk'))
    Assert-True ($scDummy.Description -eq 'NoVersionTool') "Expected fallback Description 'NoVersionTool', got '$($scDummy.Description)'"

    Write-Host '8. Nested non-existent --out-dir and --all-users with --out-dir (no UAC)...'
    $nestedOut = Join-Path $tempRoot 'a\b\c\all-users'
    $res = Invoke-CliProcess -FilePath $ExePath -Arguments "--all-users `"$notepad`" --out-dir `"$nestedOut`" --quiet --force"
    Assert-True ($res.ExitCode -eq 0) "--all-users --out-dir exit 0 expected, got $($res.ExitCode). StdErr: $($res.StdErr)"
    Assert-True (Test-Path -Path (Join-Path $nestedOut 'notepad.lnk')) 'Nested --all-users shortcut missing'

    Write-Host '9. Overwrite guard (exit 2 without --force, exit 0 with --force)...'
    $overwriteDir = Join-Path $tempRoot 'overwrite'
    New-Item -ItemType Directory -Path $overwriteDir -Force | Out-Null
    $altExe = Join-Path $overwriteDir 'notepad.exe'
    Copy-Item -Path $notepad -Destination $altExe -Force
    $res = Invoke-CliProcess -FilePath $ExePath -Arguments "--user `"$notepad`" --out-dir `"$overwriteDir`" --quiet --force"
    Assert-True ($res.ExitCode -eq 0) "Seed shortcut failed: $($res.StdErr)"
    $overwriteLnk = Join-Path $overwriteDir 'notepad.lnk'

    $res = Invoke-CliProcess -FilePath $ExePath -Arguments "--user `"$altExe`" --out-dir `"$overwriteDir`" --quiet"
    Assert-True ($res.ExitCode -eq 2) "Expected exit 2 without --force, got $($res.ExitCode)"
    Assert-True ($res.StdErr -match 'already exists') "Expected overwrite error on stderr, got: $($res.StdErr)"
    $scBefore = $ws.CreateShortcut($overwriteLnk)
    Assert-True ($scBefore.TargetPath -ieq $notepad) 'Existing shortcut was modified despite missing --force'

    $res = Invoke-CliProcess -FilePath $ExePath -Arguments "--user `"$altExe`" --out-dir `"$overwriteDir`" --quiet --force"
    Assert-True ($res.ExitCode -eq 0) "Expected exit 0 with --force, got $($res.ExitCode). StdErr: $($res.StdErr)"
    $scAfter = $ws.CreateShortcut($overwriteLnk)
    Assert-True ($scAfter.TargetPath -ieq $altExe) "Shortcut target was not updated after --force: $($scAfter.TargetPath)"

    Write-Host '10. Error handling edge cases...'
    $txtFile = Join-Path $tempRoot 'not_an_exe.txt'
    $batFile = Join-Path $tempRoot 'script.bat'
    $dirAsExe = Join-Path $tempRoot 'folder.exe'
    Set-Content -Path $txtFile -Value 'hello'
    Set-Content -Path $batFile -Value '@echo off'
    New-Item -ItemType Directory -Path $dirAsExe -Force | Out-Null

    $res = Invoke-CliProcess -FilePath $ExePath -Arguments "--quiet --user `"$txtFile`" --out-dir `"$basicOut`" --force"
    Assert-True ($res.ExitCode -eq 1) "Expected exit 1 for .txt, got $($res.ExitCode)"
    Assert-True ($res.StdErr -match '\.exe') "Expected .exe message on stderr for .txt, got: $($res.StdErr)"

    $res = Invoke-CliProcess -FilePath $ExePath -Arguments "--quiet --user `"$batFile`" --out-dir `"$basicOut`" --force"
    Assert-True ($res.ExitCode -eq 1) "Expected exit 1 for .bat, got $($res.ExitCode)"
    Assert-True ($res.StdErr -match '\.exe') "Expected .exe message on stderr for .bat, got: $($res.StdErr)"

    $missingExe = Join-Path $tempRoot 'does_not_exist.exe'
    $res = Invoke-CliProcess -FilePath $ExePath -Arguments "--quiet --user `"$missingExe`" --out-dir `"$basicOut`" --force"
    Assert-True ($res.ExitCode -eq 1) "Expected exit 1 for missing exe, got $($res.ExitCode)"
    Assert-True ($res.StdErr -match 'does not exist') "Expected missing-file message on stderr, got: $($res.StdErr)"

    $res = Invoke-CliProcess -FilePath $ExePath -Arguments "--quiet --user `"$dirAsExe`" --out-dir `"$basicOut`" --force"
    Assert-True ($res.ExitCode -eq 1) "Expected exit 1 for directory named .exe, got $($res.ExitCode)"

    $res = Invoke-CliProcess -FilePath $ExePath -Arguments '--quiet --user'
    Assert-True ($res.ExitCode -eq 1) "Expected exit 1 for missing target after --user, got $($res.ExitCode)"

    $res = Invoke-CliProcess -FilePath $ExePath -Arguments "--quiet --user `"$notepad`" --out-dir"
    Assert-True ($res.ExitCode -eq 1) "Expected exit 1 for missing path after --out-dir, got $($res.ExitCode)"

    $res = Invoke-CliProcess -FilePath $ExePath -Arguments '--quiet --unknown-flag'
    Assert-True ($res.ExitCode -eq 1) "Expected exit 1 for unknown flag, got $($res.ExitCode)"
    Assert-True ($res.StdErr -match 'Unknown argument') "Expected 'Unknown argument' on stderr, got: $($res.StdErr)"

    $res = Invoke-CliProcess -FilePath $ExePath -Arguments '--install --uninstall --quiet'
    Assert-True ($res.ExitCode -eq 1) "Expected exit 1 for --install --uninstall, got $($res.ExitCode)"

    $res = Invoke-CliProcess -FilePath $ExePath -Arguments "--user `"$notepad`" --all-users `"$notepad`" --quiet"
    Assert-True ($res.ExitCode -eq 1) "Expected exit 1 for --user --all-users, got $($res.ExitCode)"

    $res = Invoke-CliProcess -FilePath $ExePath -Arguments '--quiet'
    Assert-True ($res.ExitCode -eq 1) "Expected exit 1 for no mode flag, got $($res.ExitCode)"

    Write-Host 'ALL INTEGRATION TESTS PASSED'
}
finally {
    if (Test-Path -Path $tempRoot) {
        Remove-Item -Path $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}
