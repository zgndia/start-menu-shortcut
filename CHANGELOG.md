# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added
- Zero-dependency C# unit test suite (`tests/UnitTests.cs`, `tests/run-unit-tests.ps1`).
- Isolated CLI, binary PE/version smoke, and `.lnk` COM integration tests (`tests/run-integration-tests.ps1`).
- Registry and `%LOCALAPPDATA%` install/uninstall E2E suite with automatic backup and restore of pre-existing installations (`tests/run-e2e-install-tests.ps1`).
- Static check and lint script (`lint.ps1`) with `/warn:4 /warnaserror`, version consistency check, PowerShell AST syntax validation, `PSScriptAnalyzer` integration (`.PSScriptAnalyzerSettings.psd1`), and repo hygiene checks.
- GitHub Actions workflows for CI (`.github/workflows/ci.yml`) and draft releases (`.github/workflows/release.yml`), plus `.github/dependabot.yml` and `.github/CODEOWNERS`.
- GitHub Issue Forms (`bug_report.yml`, `feature_request.yml`, `config.yml`) and pull request template (`PULL_REQUEST_TEMPLATE.md`).
- Repository standards and community docs: `LICENSE` (MIT), `CONTRIBUTING.md`, `AGENTS.md`, `CODE_OF_CONDUCT.md`, `SECURITY.md`, `.editorconfig`, and `.gitattributes`.

### Changed
- Updated `test.ps1` to orchestrate `Unit`, `Integration`, and `E2E` suites (with `-Suite`, `-SkipBuild`, and `-IncludeLint` flags).
- Changed visibility of internal helper methods in `Program.cs` from `private` to `internal` for direct unit testing without altering runtime behavior.
- Updated `README.md` with CI/license badges, lint and test suite references, and links to community and security docs.

## [1.0.0] - 2026-12-31

### Added
- Single-file self-contained Windows executable (`StartMenuShortcut.exe`) compiled with built-in .NET Framework 4.x `csc.exe`.
- Per-user `HKCU` installation adding **Create Start Menu shortcut (Current User)** and **Create Start Menu shortcut (All Users)** (with `HasLUAShield` and on-demand UAC elevation) to the `.exe` right-click context menu.
- Windows Settings > Apps > Installed apps registration (`UninstallString` and `QuietUninstallString`).
- CLI modes: interactive toggle (no args), `--install`, `--uninstall`, `--user <exePath>`, `--all-users <exePath>`, `--out-dir <dir>`, `--force`, and `--quiet`.
- Shortcut creation via `IShellLinkW`/`IPersistFile` with target path, working directory, icon (index `0`), and `FileDescription` metadata.
- First prebuilt GitHub Release (`StartMenuShortcut-v1.0.0.exe` and `SHA256SUMS.txt`).
