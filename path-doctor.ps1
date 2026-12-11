[CmdletBinding()]
param(
    [AllowEmptyString()][string]$PathValue = [Environment]::GetEnvironmentVariable('PATH'),
    [char]$Separator = [IO.Path]::PathSeparator,
    [switch]$AsJson,
    [switch]$Help
)

$ErrorActionPreference = 'Stop'
if ($Help) {
    @'
path-doctor - inspect PATH without changing your environment

Usage: ./path-doctor.ps1 [-PathValue <string>] [-Separator <char>] [-AsJson]

Defaults to the current process PATH and the platform's PATH separator.
Findings: empty, relative, quoted, duplicate, missing, or invalid paths.
No files or environment variables are changed.

Exit: 0 clean, 1 findings, 2 unexpected audit error.
Use -Help to display this message.
'@
    exit 0
}
try {
    Import-Module (Join-Path $PSScriptRoot 'src/PathDoctor.psm1') -Force
    $report = Get-PathReport -PathValue $PathValue -Separator $Separator
    if ($AsJson) { $report | ConvertTo-Json -Depth 6 }
    else {
        foreach ($issue in $report.issues) {
            $quoted = ConvertTo-Json -InputObject $issue.value -Compress
            Write-Output "[$($issue.index)] $($issue.type): $quoted"
        }
        Write-Output "$($report.totalEntries) entries, $($report.totalIssues) findings."
    }
    if ($report.ok) { exit 0 }
    exit 1
} catch {
    [Console]::Error.WriteLine("path-doctor: $($_.Exception.Message)")
    exit 2
}
