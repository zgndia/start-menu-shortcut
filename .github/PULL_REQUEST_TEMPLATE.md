## Summary

<!-- Briefly describe what this pull request changes and why. -->

## Linked Issue

<!-- For example: Fixes #12 -->

## Type of Change

- [ ] Bug fix
- [ ] New feature / enhancement
- [ ] Tests or CI
- [ ] Documentation
- [ ] Refactor / cleanup

## Verification Checklist

- [ ] `.\build.ps1` succeeds
- [ ] `.\lint.ps1` passes (including C# `/warn:4 /warnaserror` and PowerShell AST/PSScriptAnalyzer checks)
- [ ] `.\test.ps1` passes (unit, integration, and E2E install/uninstall suites)
- [ ] Code stays C# 5.0 compatible (`C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe`, no C# 6+ syntax)
- [ ] Scripts stay Windows PowerShell 5.1 compatible
- [ ] `README.md` / `CHANGELOG.md` updated if user-facing behavior changed
