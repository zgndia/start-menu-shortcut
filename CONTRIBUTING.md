# Contributing to start-menu-shortcut

Thanks for taking the time to contribute. This repository is intentionally small, dependency-free, and focused on doing one Windows utility job reliably.

Before participating, please read our [Code of Conduct](CODE_OF_CONDUCT.md). For security issues, follow [SECURITY.md](SECURITY.md) instead of opening a public issue.

## Prerequisites

- Windows 10 or 11 with the built-in 64-bit .NET Framework 4.x compiler (`C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe`)
- Windows PowerShell 5.1 (or later)
- Optional: `PSScriptAnalyzer` for full local linting:
  ```powershell
  Install-Module -Name PSScriptAnalyzer -Scope CurrentUser
  ```

## Local Workflow

```powershell
# Build StartMenuShortcut.exe
.\build.ps1

# Run strict C# compile, version check, PowerShell AST, PSScriptAnalyzer, and hygiene checks
.\lint.ps1

# Run all test suites (unit, integration, and E2E install/uninstall)
.\test.ps1

# Run an individual suite
.\test.ps1 -Suite Unit
.\test.ps1 -Suite Integration
.\test.ps1 -Suite E2E
```

`tests\run-e2e-install-tests.ps1` automatically backs up and restores any pre-existing `StartMenuShortcut` installation under `%LOCALAPPDATA%\Programs\StartMenuShortcut` and `HKCU`.

## Coding Rules

- **C# 5.0 only:** Everything must compile with the built-in .NET Framework 4.x `csc.exe` under `/warn:4 /warnaserror`. Do not use C# 6+ syntax (`$"..."`, `nameof`, `?.`, expression-bodied members, `using var`, etc.).
- **Zero external dependencies:** Only built-in .NET Framework assemblies (`System.Windows.Forms.dll`) and standard Win32/COM interop.
- **PowerShell 5.1 compatibility:** Avoid PowerShell 7+ operators (`&&`, `||`, `??`, `?:`) and keep scripts clean under `.PSScriptAnalyzerSettings.psd1`.
- **No network or telemetry:** Keep all operations strictly local to the Windows filesystem and `HKCU` registry (plus on-demand UAC elevation for All Users shortcuts).
- **Keep versions in sync:** `AssemblyVersion`, `AssemblyFileVersion`, and `AppVersion` in `Program.cs` must stay aligned (`lint.ps1` enforces this).
- **Small, focused changes:** Avoid speculative abstractions or unrelated edits. Match `.editorconfig` and `.gitattributes`.

## Finding Issues

- **`good first issue`**: Self-contained fixes, isolated CLI/edge-case improvements, or focused tests with clear entry points.
- **`help wanted`**: Broader fixes involving Win32/COM behavior, console/UAC interaction, uninstall reliability, or multi-file work.

## Pull Request Process

1. Fork or branch from `main`.
2. Make a minimal change with matching tests in `tests/`.
3. Verify `.\build.ps1`, `.\lint.ps1`, and `.\test.ps1` all pass.
4. Update `README.md` and `CHANGELOG.md` (`[Unreleased]`) when user-facing behavior changes.
5. Open a PR using `.github/PULL_REQUEST_TEMPLATE.md` and link the relevant issue (`Fixes #<id>`).
