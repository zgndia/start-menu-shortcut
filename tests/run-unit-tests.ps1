[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Path $PSScriptRoot -Parent
$csc = 'C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path -Path $csc)) {
    throw "C# compiler not found at: $csc"
}

$programCs = Join-Path $repoRoot 'Program.cs'
$unitTestsCs = Join-Path $PSScriptRoot 'UnitTests.cs'

$tempDir = Join-Path $env:TEMP ('StartMenuShortcutUnitTests_' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tempDir -Force | Out-Null

try {
    $runnerExe = Join-Path $tempDir 'UnitTests.exe'
    Write-Host 'Compiling unit tests...'
    & $csc /nologo /target:exe /warn:4 /warnaserror /main:StartMenuShortcut.Tests.UnitTestRunner /r:System.Windows.Forms.dll "/out:$runnerExe" "$programCs" "$unitTestsCs"
    if ($LASTEXITCODE -ne 0) {
        throw "Unit test compilation failed with exit code $LASTEXITCODE"
    }

    Write-Host 'Running unit tests...'
    & $runnerExe
    if ($LASTEXITCODE -ne 0) {
        throw "Unit tests failed with exit code $LASTEXITCODE"
    }
}
finally {
    if (Test-Path -Path $tempDir) {
        Remove-Item -Path $tempDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}
