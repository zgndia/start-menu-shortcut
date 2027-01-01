[![Install latest release](https://img.shields.io/badge/install_latest-GitHub_Releases-5c8dff)](https://github.com/zgndia/start-menu-shortcut/releases/latest) [![CI](https://github.com/zgndia/start-menu-shortcut/actions/workflows/ci.yml/badge.svg)](https://github.com/zgndia/start-menu-shortcut/actions/workflows/ci.yml) ![Built with C#](https://img.shields.io/badge/built_with-C%23-239120) ![Platform: Windows](https://img.shields.io/badge/platform-Windows-0078D6) [![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

# start-menu-shortcut

> Windows right-click entries to create Start Menu shortcuts for .exe files.

Start Menu Shortcut compiles into a single self-contained executable (`StartMenuShortcut.exe`) that adds Current User and All Users context menu actions to `.exe` files under your Windows account without admin rights. Each created `.lnk` shortcut sets its target path, working directory, executable icon, and version description automatically.

## Features

- **Current User and All Users entries:** Adds **Create Start Menu shortcut (Current User)** and **Create Start Menu shortcut (All Users)** to the File Explorer right-click menu for `.exe` files.
- **On-demand UAC elevation:** Installs under `HKCU` without admin rights and elevates via UAC (`HasLUAShield`) only when creating an All Users shortcut.
- **Complete `.lnk` metadata:** Uses `IShellLinkW` to set `TargetPath`, `WorkingDirectory`, `IconLocation` (index `0`), and `Description` (from `FileDescription`, falling back to the filename, truncated to 259 characters).
- **Overwrite protection:** Prompts before replacing an existing shortcut, or exits with code `2` in `--quiet` mode unless `--force` is passed.
- **Clean install and removal:** Copies itself to `%LOCALAPPDATA%\Programs\StartMenuShortcut`, registers in **Windows Settings > Apps > Installed apps**, and removes all registry entries and files on uninstall.

### Prerequisites

- Windows with the built-in 64-bit .NET Framework 4.x C# compiler (`C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe`)
- PowerShell to run `build.ps1`, `lint.ps1`, and `test.ps1`
- Optional: `PSScriptAnalyzer` (`Install-Module PSScriptAnalyzer -Scope CurrentUser`) for local PowerShell linting

### Installation

Download `StartMenuShortcut-v1.0.0.exe` (or the latest installer `.exe`) from [GitHub Releases](https://github.com/zgndia/start-menu-shortcut/releases/latest) and double-click it to install. No admin rights are required; double-click again or use **Windows Settings > Apps > Installed apps** to uninstall.

Or build from source:

```powershell
git clone https://github.com/zgndia/start-menu-shortcut.git
cd start-menu-shortcut
.\build.ps1
.\StartMenuShortcut.exe --install
```

Run `.\lint.ps1` for static checks (strict C# warning gate, version alignment, PowerShell AST/PSScriptAnalyzer, and hygiene) and `.\test.ps1` to build and execute the unit, integration, and install/uninstall E2E verification suites.

### Usage

Right-click any `.exe` file in File Explorer and choose **Create Start Menu shortcut (Current User)** or **Create Start Menu shortcut (All Users)**.

> [!NOTE]
> Entries register under `HKCU\Software\Classes\exefile\shell` so installation needs no admin rights. On Windows 11 with the default context menu, select **Show more options** (or hold <kbd>Shift</kbd> while right-clicking) to see them.

You can also invoke the tool directly from the command line:

```powershell
.\StartMenuShortcut.exe --user "C:\Tools\app.exe"
.\StartMenuShortcut.exe --all-users "C:\Tools\app.exe" --force --quiet
.\StartMenuShortcut.exe --uninstall
```

| Command | Effect |
| --- | --- |
| `StartMenuShortcut.exe` | Prompt to install or uninstall interactively |
| `StartMenuShortcut.exe --install [--quiet]` | Copy executable and register `.exe` context menu entries |
| `StartMenuShortcut.exe --uninstall [--quiet]` | Remove context menu entries and delete the install folder |
| `StartMenuShortcut.exe --user <exePath> [--out-dir <dir>] [--force] [--quiet]` | Create a shortcut in the Current User Start Menu (or `<dir>`) |
| `StartMenuShortcut.exe --all-users <exePath> [--out-dir <dir>] [--force] [--quiet]` | Create a shortcut in the All Users Start Menu (elevates via UAC unless `--out-dir` is set) |

Exit codes: `0` on success (or a canceled overwrite/UAC prompt), `1` on invalid arguments or missing/non-`.exe` targets, and `2` when the target `.lnk` already exists under `--quiet` without `--force`.

## Files and network

| What | Where |
| --- | --- |
| Installed binary | `%LOCALAPPDATA%\Programs\StartMenuShortcut\StartMenuShortcut.exe` |
| Context menu registry keys | `HKCU\Software\Classes\exefile\shell\StartMenuShortcut.CurrentUser` and `HKCU\Software\Classes\exefile\shell\StartMenuShortcut.AllUsers` |
| Uninstall registry key | `HKCU\Software\Microsoft\Windows\CurrentVersion\Uninstall\StartMenuShortcut` |
| Current User shortcuts | `%APPDATA%\Microsoft\Windows\Start Menu\Programs\<Name>.lnk` |
| All Users shortcuts | `%ProgramData%\Microsoft\Windows\Start Menu\Programs\<Name>.lnk` |

Start Menu Shortcut makes no outbound network calls and collects no telemetry. All operations stay local to the Windows filesystem and `HKCU` registry.

## Tech Stack

- **C# (.NET Framework 4.x)** compiled with built-in `csc.exe`
- **WinForms & Win32/COM interop** (`System.Windows.Forms`, `IShellLinkW`, `IPersistFile`, `shell32.dll`, `user32.dll`)
- **PowerShell** (`build.ps1`, `lint.ps1`, `test.ps1`)
- **Automated Tests & CI** (`tests/` unit, integration, and E2E suites; GitHub Actions)

## Contributing

Contributions are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md) for local setup and coding rules, [AGENTS.md](AGENTS.md) for repository invariants, [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md) for community expectations, [SECURITY.md](SECURITY.md) for private vulnerability reporting, and [CHANGELOG.md](CHANGELOG.md) for release history.

## License

Released under the [MIT License](LICENSE).

---

Built by **zgndia**
