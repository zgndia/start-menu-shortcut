[CmdletBinding()]
param(
    [ValidateSet('All', 'Unit', 'Integration', 'E2E')]
    [string]$Suite = 'All',
    [switch]$SkipBuild,
    [switch]$IncludeLint
)

$ErrorActionPreference = 'Stop'

$buildScript = Join-Path $PSScriptRoot 'build.ps1'
$lintScript = Join-Path $PSScriptRoot 'lint.ps1'
$unitScript = Join-Path $PSScriptRoot 'tests\run-unit-tests.ps1'
$integrationScript = Join-Path $PSScriptRoot 'tests\run-integration-tests.ps1'
$e2eScript = Join-Path $PSScriptRoot 'tests\run-e2e-install-tests.ps1'
$exe = Join-Path $PSScriptRoot 'StartMenuShortcut.exe'

if ($IncludeLint) {
    Write-Host '=== Lint Checks ==='
    & $lintScript
}

if (-not $SkipBuild -and $Suite -ne 'Unit') {
    Write-Host '=== Build ==='
    & $buildScript
    if (-not (Test-Path -Path $exe)) {
        throw "StartMenuShortcut.exe must exist after build: $exe"
    }
}

if ($Suite -eq 'All' -or $Suite -eq 'Unit') {
    Write-Host '=== Unit Tests ==='
    & $unitScript
}

if ($Suite -eq 'All' -or $Suite -eq 'Integration') {
    Write-Host '=== Integration Tests ==='
    & $integrationScript -ExePath $exe
}

if ($Suite -eq 'All' -or $Suite -eq 'E2E') {
    Write-Host '=== E2E Install/Uninstall Tests ==='
    & $e2eScript -ExePath $exe
}

Write-Host 'ALL TESTS PASSED'
