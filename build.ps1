$ErrorActionPreference = 'Stop'

$csc = 'C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path $csc)) {
    throw "C# compiler not found at: $csc"
}

$src = Join-Path $PSScriptRoot 'Program.cs'
$out = Join-Path $PSScriptRoot 'StartMenuShortcut.exe'

if (-not (Test-Path $src)) {
    throw "Source file not found at: $src"
}

& $csc /nologo /target:winexe /optimize+ /r:System.Windows.Forms.dll "/out:$out" "$src"
if ($LASTEXITCODE -ne 0) {
    throw "Compilation failed with exit code $LASTEXITCODE"
}

if (-not (Test-Path $out)) {
    throw "Expected output executable was not created: $out"
}

Write-Host "Built: $out"
