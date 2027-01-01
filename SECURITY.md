# Security Policy

## Supported Versions

Security fixes apply to the latest release on the `1.x` line and the `main` branch.

| Version | Supported |
| --- | --- |
| Latest `1.x` release | Yes |
| Older releases | No |

## Reporting a Vulnerability

Please **do not** open a public GitHub issue for security vulnerabilities.

Instead, report vulnerabilities privately through [GitHub Security Advisories](https://github.com/zgndia/start-menu-shortcut/security/advisories/new). Include:

- A clear description of the vulnerability and potential impact
- Steps or a minimal command to reproduce it
- The affected version or commit SHA and Windows version

Reports are reviewed by the maintainer as quickly as possible. Once a fix is ready, we can coordinate disclosure and credit you if you wish.

## Security Scope

Examples of issues considered in scope for private reporting:

- Command-line or registry argument injection affecting `HKCU\Software\Classes\exefile\shell` or elevated `--all-users` re-launch
- Arbitrary file deletion or path traversal during `--uninstall` or shortcut creation
- Privilege escalation flaws in the on-demand UAC elevation flow
- Unexpected outbound network activity or unauthorized persistence
- Tampering with release workflows, CI checks, or `SHA256SUMS.txt`

## Verifying Downloads

Release executables are currently **unsigned** (Windows SmartScreen may display a prompt before running). Always verify downloads against the `SHA256SUMS.txt` asset attached to each GitHub Release:

```powershell
Get-FileHash -Algorithm SHA256 .\StartMenuShortcut-v1.0.0.exe
```
