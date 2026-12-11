# path-doctor

Find confusing entries in your PATH without changing your environment. Written in PowerShell; works with Windows PowerShell 5.1 and PowerShell 7 on Windows, Linux, and macOS.

## Run

```powershell
git clone https://github.com/hdhw/path-doctor.git
cd path-doctor
./path-doctor.ps1
./path-doctor.ps1 -AsJson
./path-doctor.ps1 -Help
```

To inspect an explicit value instead of the current process PATH:

```powershell
./path-doctor.ps1 -PathValue '/usr/bin:/missing:/usr/bin' -Separator ':'
```

On Windows, the default separator is `;`; on Unix, it is `:`. `-Separator` is a single character. An empty PATH is one empty entry. Quote your whole input so your shell passes it as one argument.

## Findings

| Type | Meaning |
| --- | --- |
| `empty-entry` | An empty component, often introduced by leading/trailing separators |
| `relative-entry` | A directory whose meaning can depend on the process's current directory or drive |
| `quoted-entry` | An entry surrounded by double quotes; quotes are removed for inspection |
| `duplicate-entry` | A normalized directory already appeared earlier |
| `missing-directory` | The resolved entry is absent or is a file instead of a directory |
| `invalid-or-inaccessible-path` | The path could not be resolved or inspected |

Entries and findings use zero-based indexes. JSON includes `ok`, `separator`, `totalEntries`, `totalIssues`, `entries`, and `issues`. Text output quotes path values so embedded control characters do not produce misleading lines.

Windows `%VARIABLE%` references are expanded for inspection. Unix `$VARIABLE` expressions are not expanded. Relative entries resolve against PowerShell's current filesystem location; Windows drive-relative entries use that drive's PowerShell location. A path rooted with a single slash on Windows still depends on the current drive and is reported as relative. Duplicate checks normalize full paths and platform directory separators, with case-insensitive comparison on Windows and case-sensitive comparison elsewhere. Symlinks are not resolved to common identities. A duplicate can also have other findings.

The tool inspects the current process environment. It does not inspect registry settings, write PATH, create directories, test executable permissions, or check which executable a command resolves to. Existence and access can change after a report is produced.

Exit **0**: no findings. Exit **1**: findings. Exit **2**: unexpected audit failure. Invalid PowerShell parameter bindings use the host's error behavior. If your host restricts script execution, follow your machine's script policy.

## Use as a module

```powershell
Import-Module ./src/PathDoctor.psm1
$report = Get-PathReport -PathValue $env:PATH
$report.issues
```

## Test

```powershell
./test/run.ps1
```

Ten standalone checks cover directory resolution, quotes, duplicates, missing directories, invalid/relative entries, custom separators, unchanged environment, PowerShell location semantics, platform-specific separators, and CLI JSON/exit codes. The Unix separator regression runs on Unix hosts. No Pester installation is needed. CI runs PowerShell 7 on Windows and Linux.

MIT licensed.
