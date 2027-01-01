[CmdletBinding()]
param(
    [switch]$RequireScriptAnalyzer
)

$ErrorActionPreference = 'Stop'

$repoRoot = $PSScriptRoot
$csc = 'C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe'
$programCs = Join-Path $repoRoot 'Program.cs'
$unitTestsCs = Join-Path $repoRoot 'tests\UnitTests.cs'
$analyzerSettings = Join-Path $repoRoot '.PSScriptAnalyzerSettings.psd1'

$errors = New-Object System.Collections.Generic.List[string]

function Add-LintError {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Message
    )
    $script:errors.Add($Message) | Out-Null
    Write-Host "  [FAIL] $Message" -ForegroundColor Red
}

Write-Host '1. Checking C# strict compilation (/warn:4 /warnaserror)...'
if (-not (Test-Path -Path $csc)) {
    Add-LintError "C# compiler not found at: $csc"
}
else {
    $tempDir = Join-Path $env:TEMP ('StartMenuShortcutLint_' + [Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $tempDir -Force | Out-Null
    try {
        $appOut = Join-Path $tempDir 'StartMenuShortcut.exe'
        $appOutput = & $csc /nologo /target:winexe /optimize+ /warn:4 /warnaserror /r:System.Windows.Forms.dll "/out:$appOut" "$programCs" 2>&1
        if ($LASTEXITCODE -ne 0) {
            Add-LintError "Program.cs failed strict compile check: $($appOutput -join ' ')"
        }
        else {
            Write-Host '  [OK] Program.cs compiled cleanly with /warn:4 /warnaserror'
        }

        if (Test-Path -Path $unitTestsCs) {
            $unitOut = Join-Path $tempDir 'UnitTests.exe'
            $unitOutput = & $csc /nologo /target:exe /warn:4 /warnaserror /main:StartMenuShortcut.Tests.UnitTestRunner /r:System.Windows.Forms.dll "/out:$unitOut" "$programCs" "$unitTestsCs" 2>&1
            if ($LASTEXITCODE -ne 0) {
                Add-LintError "tests/UnitTests.cs failed strict compile check: $($unitOutput -join ' ')"
            }
            else {
                Write-Host '  [OK] Program.cs + tests/UnitTests.cs compiled cleanly with /warn:4 /warnaserror'
            }
        }
    }
    finally {
        if (Test-Path -Path $tempDir) {
            Remove-Item -Path $tempDir -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

Write-Host '2. Checking version consistency in Program.cs...'
$programText = [System.IO.File]::ReadAllText($programCs)
$asmVersionMatch = [regex]::Match($programText, '\[assembly:\s*AssemblyVersion\("(\d+\.\d+\.\d+)\.\d+"\)\]')
$fileVersionMatch = [regex]::Match($programText, '\[assembly:\s*AssemblyFileVersion\("(\d+\.\d+\.\d+)\.\d+"\)\]')
$appVersionMatch = [regex]::Match($programText, 'const\s+string\s+AppVersion\s*=\s*"(\d+\.\d+\.\d+)"')

if (-not $asmVersionMatch.Success -or -not $fileVersionMatch.Success -or -not $appVersionMatch.Success) {
    Add-LintError 'Could not parse AssemblyVersion, AssemblyFileVersion, and AppVersion in Program.cs.'
}
else {
    $asmVer = $asmVersionMatch.Groups[1].Value
    $fileVer = $fileVersionMatch.Groups[1].Value
    $appVer = $appVersionMatch.Groups[1].Value
    if (($asmVer -ne $fileVer) -or ($asmVer -ne $appVer)) {
        Add-LintError "Version mismatch in Program.cs: AssemblyVersion=$asmVer.0, AssemblyFileVersion=$fileVer.0, AppVersion=$appVer"
    }
    else {
        Write-Host "  [OK] Versions aligned at $appVer"
    }
}

Write-Host '3. Checking PowerShell AST syntax...'
$psFiles = Get-ChildItem -Path $repoRoot -Recurse -File -Include '*.ps1', '*.psd1' | Where-Object {
    $_.FullName -notmatch '[\\/]\.git[\\/]'
}
$astFailed = $false
foreach ($file in $psFiles) {
    $tokens = $null
    $parseErrors = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$tokens, [ref]$parseErrors)
    if ($parseErrors -and $parseErrors.Count -gt 0) {
        $astFailed = $true
        foreach ($pe in $parseErrors) {
            Add-LintError "$($file.FullName):$($pe.Extent.StartLineNumber): $($pe.Message)"
        }
    }
}
if (-not $astFailed) {
    Write-Host "  [OK] Parsed $($psFiles.Count) PowerShell file(s) with no syntax errors"
}

Write-Host '4. Running PSScriptAnalyzer...'
$hasAnalyzer = $null -ne (Get-Module -ListAvailable -Name PSScriptAnalyzer)
if ($hasAnalyzer) {
    Import-Module -Name PSScriptAnalyzer -ErrorAction Stop
    $ps1Files = $psFiles | Where-Object { $_.Extension -ieq '.ps1' }
    $findings = @()
    foreach ($file in $ps1Files) {
        $fileFindings = Invoke-ScriptAnalyzer -Path $file.FullName -Settings $analyzerSettings
        if ($fileFindings) {
            $findings += $fileFindings
        }
    }
    if ($findings.Count -gt 0) {
        foreach ($finding in $findings) {
            Add-LintError "PSScriptAnalyzer [$($finding.Severity)] $($finding.RuleName) at $($finding.ScriptPath):$($finding.Line): $($finding.Message)"
        }
    }
    else {
        Write-Host "  [OK] PSScriptAnalyzer passed on $($ps1Files.Count) script(s)"
    }
}
elseif ($RequireScriptAnalyzer) {
    Add-LintError 'PSScriptAnalyzer is not installed (run: Install-Module PSScriptAnalyzer -Scope CurrentUser).'
}
else {
    Write-Host '  [SKIP] PSScriptAnalyzer not installed (install with: Install-Module PSScriptAnalyzer -Scope CurrentUser)' -ForegroundColor Yellow
}

Write-Host '5. Checking repository hygiene (conflict markers, tabs, trailing whitespace)...'
$hygieneFiles = Get-ChildItem -Path $repoRoot -Recurse -File -Include '*.cs', '*.ps1', '*.psd1', '*.yml', '*.yaml', '*.md' | Where-Object {
    $_.FullName -notmatch '[\\/]\.git[\\/]'
}
$hygieneFailed = $false
foreach ($file in $hygieneFiles) {
    $lines = [System.IO.File]::ReadAllLines($file.FullName)
    $checkWhitespace = @('.cs', '.ps1', '.psd1', '.yml', '.yaml') -contains $file.Extension.ToLowerInvariant()
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $line = $lines[$i]
        $lineNo = $i + 1
        if ($line -match '^(<<<<<<<|=======|>>>>>>>)(\s|$)') {
            $hygieneFailed = $true
            Add-LintError "Conflict marker at $($file.FullName):$lineNo"
        }
        if ($checkWhitespace) {
            if ($line.Contains("`t")) {
                $hygieneFailed = $true
                Add-LintError "Tab character at $($file.FullName):$lineNo"
            }
            if ($line -match '[ \t]+$') {
                $hygieneFailed = $true
                Add-LintError "Trailing whitespace at $($file.FullName):$lineNo"
            }
        }
    }
}
if (-not $hygieneFailed) {
    Write-Host "  [OK] Checked $($hygieneFiles.Count) file(s) with no hygiene issues"
}

if ($errors.Count -gt 0) {
    throw "Lint failed with $($errors.Count) error(s)."
}

Write-Host 'ALL LINT CHECKS PASSED'
