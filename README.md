# Start Menu Shortcut

Lightweight, self-contained Windows utility (`StartMenuShortcut.exe`) that adds two right-click context menu entries to `.exe` files:

- **Create Start Menu shortcut (Current User)** — creates `<ExeName>.lnk` in `%APPDATA%\Microsoft\Windows\Start Menu\Programs`
- **Create Start Menu shortcut (All Users)** — shows the Windows UAC shield icon, elevates via UAC on demand, and creates `<ExeName>.lnk` in `%ProgramData%\Microsoft\Windows\Start Menu\Programs`

Each shortcut sets `TargetPath`, `WorkingDirectory`, `IconLocation` (index `0` from the target `.exe`), and `Description` (from the file's `FileDescription` version info, falling back to the filename).

## Windows 11 Context Menu Note

These entries are registered under `HKCU\Software\Classes\exefile\shell` (no admin rights required to install). On Windows 11:
- If you use the **classic context menu** (when enabled), both options appear immediately when you right-click any `.exe` file.
- If you use the **default modern Windows 11 menu**, right-click the `.exe` and select **Show more options** (or hold `Shift` while right-clicking).

## Install & Uninstall

- **Double-click** `StartMenuShortcut.exe` to interactively install (or uninstall if already installed).
- **Install from CLI:**
  ```powershell
  .\StartMenuShortcut.exe --install
  ```
  This copies the executable to `%LOCALAPPDATA%\Programs\StartMenuShortcut\StartMenuShortcut.exe` and registers both context menu entries for your user account.
- **Uninstall from CLI:**
  ```powershell
  .\StartMenuShortcut.exe --uninstall
  ```
  Removes both registry entries and deletes `%LOCALAPPDATA%\Programs\StartMenuShortcut`.

## Build & Test

Requires only the built-in .NET Framework 4.x C# compiler (`C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe`).

```powershell
.\build.ps1   # Compile StartMenuShortcut.exe
.\test.ps1    # Build and run end-to-end verification tests
```

## CLI Reference

| Command | Description |
| --- | --- |
| `StartMenuShortcut.exe` | Toggle install/uninstall via prompt |
| `StartMenuShortcut.exe --install [--quiet]` | Install exe and register `.exe` context menu entries |
| `StartMenuShortcut.exe --uninstall [--quiet]` | Unregister context menu entries and remove installed folder |
| `StartMenuShortcut.exe --user <exePath> [--force] [--quiet]` | Create shortcut in Current User Start Menu |
| `StartMenuShortcut.exe --all-users <exePath> [--force] [--quiet]` | Create shortcut in All Users Start Menu (elevates via UAC if needed) |
| `--out-dir <dir>` | Override destination directory (for testing / custom folders) |

When `--quiet` is used and the destination `.lnk` already exists without `--force`, the tool exits with code `2`.
