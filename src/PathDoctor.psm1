Set-StrictMode -Version Latest

function Get-PathReport {
    [CmdletBinding()]
    param(
        [AllowEmptyString()][string]$PathValue = [Environment]::GetEnvironmentVariable('PATH'),
        [char]$Separator = [IO.Path]::PathSeparator
    )
    $windowsHost = [Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT
    $comparer = if ($windowsHost) { [StringComparer]::OrdinalIgnoreCase } else { [StringComparer]::Ordinal }
    $seen = New-Object 'System.Collections.Generic.Dictionary[string,int]' ($comparer)
    $entries = New-Object 'System.Collections.Generic.List[object]'
    $issues = New-Object 'System.Collections.Generic.List[object]'
    $parts = $PathValue.Split([char[]]@($Separator), [StringSplitOptions]::None)
    for ($index = 0; $index -lt $parts.Length; $index++) {
        $original = $parts[$index]
        $value = $original
        $types = New-Object 'System.Collections.Generic.List[string]'
        if ($value.Length -eq 0) {
            $types.Add('empty-entry')
        } else {
            if ($value.StartsWith('"') -and $value.EndsWith('"') -and $value.Length -ge 2) {
                $types.Add('quoted-entry')
                $value = $value.Substring(1, $value.Length - 2)
            }
            if ($windowsHost) { $value = [Environment]::ExpandEnvironmentVariables($value) }
            if ($value.Length -eq 0) {
                $types.Add('empty-entry')
            } else {
                try {
                    $rooted = [IO.Path]::IsPathRooted($value)
                    $driveRelative = $windowsHost -and $value -match '^[A-Za-z]:(?![\\/])'
                    $rootRelative = $windowsHost -and $value -match '^[\\/](?![\\/])'
                    if (-not $rooted -or $driveRelative -or $rootRelative) { $types.Add('relative-entry') }
                    $basePath = $ExecutionContext.SessionState.Path.CurrentFileSystemLocation.ProviderPath
                    if (-not $rooted) {
                        $resolved = [IO.Path]::GetFullPath([IO.Path]::Combine($basePath, $value))
                    } elseif ($driveRelative) {
                        $resolved = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($value)
                    } elseif ($rootRelative) {
                        $tail = $value.TrimStart([char[]]@('\', '/'))
                        $resolved = [IO.Path]::GetFullPath([IO.Path]::Combine([IO.Path]::GetPathRoot($basePath), $tail))
                    } else {
                        $resolved = [IO.Path]::GetFullPath($value)
                    }
                    $key = $resolved.TrimEnd([char[]]@([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar))
                    if ($seen.ContainsKey($key)) { $types.Add('duplicate-entry') }
                    else { $seen.Add($key, $index) }
                    if (-not (Test-Path -LiteralPath $resolved -PathType Container -ErrorAction Stop)) { $types.Add('missing-directory') }
                } catch {
                    $types.Add('invalid-or-inaccessible-path')
                }
            }
        }
        $entry = [pscustomobject]@{ index = $index; value = $original; issues = $types.ToArray() }
        $entries.Add($entry)
        foreach ($type in $types) { $issues.Add([pscustomobject]@{ index = $index; type = $type; value = $original }) }
    }
    [pscustomobject]@{
        ok = $issues.Count -eq 0
        separator = [string]$Separator
        totalEntries = $entries.Count
        totalIssues = $issues.Count
        entries = $entries.ToArray()
        issues = $issues.ToArray()
    }
}

Export-ModuleMember -Function Get-PathReport
