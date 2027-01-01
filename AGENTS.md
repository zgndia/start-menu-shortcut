# AGENTS.md

Operational guide for coding agents working in `start-menu-shortcut`.

## Repository Map

- `Program.cs` — Single-file C# 5.0 WinForms/Win32 utility (`StartMenuShortcut.exe`): CLI parser, interactive toggle, `HKCU` install/uninstall, UAC re-launch for All Users, and `IShellLinkW`/`IPersistFile` shortcut creation.
- `build.ps1` — Compiles `Program.cs` with built-in .NET Framework 4.x `csc.exe`.
- `lint.ps1` — Runs strict `/warn:4 /warnaserror` C# compile checks, `AssemblyVersion`/`AssemblyFileVersion`/`AppVersion` consistency check, PowerShell AST parse check, `PSScriptAnalyzer` (when installed; mandatory with `-RequireScriptAnalyzer`), and hygiene checks.
- `test.ps1` — Entry point running `Unit`, `Integration`, and `E2E` suites (or `-Suite <name>`).
- `tests/UnitTests.cs` & `tests/run-unit-tests.ps1` — Zero-dependency unit tests compiled directly against `Program.cs` into `$env:TEMP`.
- `tests/run-integration-tests.ps1` — Binary PE/version smoke checks and CLI/COM `.lnk` tests in an isolated `$env:TEMP` directory (zero registry mutation).
- `tests/run-e2e-install-tests.ps1` — `HKCU` and `%LOCALAPPDATA%` install/uninstall lifecycle tests with automatic backup/restore of any pre-existing installation.
- `.github/workflows/ci.yml` — Four CI jobs on `windows-latest`: `lint`, `unit-tests`, `integration-tests`, `e2e-install-tests`.
- `.github/workflows/release.yml` — Tag-triggered (`v*.*.*`) draft release workflow validating version match, lint, tests, binary packaging, and `SHA256SUMS.txt`.

## Hard Invariants

1. **C# 5.0 only:** `csc.exe` at `C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe` does NOT support C# 6+ syntax (`$"..."`, `nameof`, `?.`, `=>` members, `using var`, tuples).
2. **Zero external dependencies:** Do not introduce NuGet packages, `.csproj` SDK requirements, or third-party runtimes.
3. **PowerShell 5.1 compatibility:** All `.ps1` scripts must run on Windows PowerShell 5.1 without `&&`/`||` or PS7-only syntax and pass `.PSScriptAnalyzerSettings.psd1`.
4. **Zero network/telemetry:** Never add outbound requests or analytics.
5. **Version alignment:** Keep `AssemblyVersion`, `AssemblyFileVersion`, and `AppVersion` in `Program.cs` synchronized.
6. **Live desktop & registry safety:** Never mutate real user Start Menu folders or leave test registry keys behind. Keep integration tests under `$env:TEMP` with `--out-dir`; rely on `tests/run-e2e-install-tests.ps1` backup/restore for `HKCU` install tests.
7. **No committed binaries:** Never commit `*.exe`, `*.pdb`, or `SHA256SUMS.txt`.

## Verification Commands

```powershell
.\build.ps1
.\lint.ps1
.\test.ps1
```

In CI, `lint.ps1 -RequireScriptAnalyzer` is enforced. Do not claim verification passed unless you actually ran the commands above on your final diff.

## Scope & PR Hygiene

- Make the smallest surgical change that fixes the issue or satisfies the request.
- Preserve existing `README.md` structure when editing docs.
- Add or update tests in `tests/UnitTests.cs`, `tests/run-integration-tests.ps1`, or `tests/run-e2e-install-tests.ps1` alongside behavior changes.
- Update `CHANGELOG.md` under `[Unreleased]` for user-visible changes.
