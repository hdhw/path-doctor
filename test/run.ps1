$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
Import-Module (Join-Path (Split-Path -Parent $PSScriptRoot) 'src/PathDoctor.psm1') -Force

$script:passed = 0
function Assert-True($Value, [string]$Message) { if (-not $Value) { throw $Message } }
function Check([string]$Name, [scriptblock]$Body) {
    & $Body
    $script:passed++
    Write-Output "PASS $Name"
}

$testRoot = Join-Path ([IO.Path]::GetTempPath()) ('path-doctor-test-' + [Guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory($testRoot) | Out-Null
$separator = [IO.Path]::PathSeparator
$windowsHost = [Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT
try {
    Check 'existing absolute directory is clean' {
        $report = Get-PathReport -PathValue $testRoot
        Assert-True $report.ok 'expected clean report'
        Assert-True ($report.totalEntries -eq 1) 'expected one entry'
    }
    Check 'trailing separator preserves empty entry' {
        $report = Get-PathReport -PathValue ($testRoot + $separator)
        Assert-True ($report.entries.Count -eq 2) 'expected two entries'
        Assert-True ($report.issues[0].type -eq 'empty-entry') 'expected empty entry finding'
        Assert-True (-not (Get-PathReport -PathValue '').ok) 'empty PATH should have a finding'
    }
    Check 'duplicate canonical directories are reported' {
        $report = Get-PathReport -PathValue ($testRoot + $separator + $testRoot + [IO.Path]::DirectorySeparatorChar)
        Assert-True (@($report.issues | Where-Object type -eq 'duplicate-entry').Count -eq 1) 'expected one duplicate'
    }
    Check 'quoted paths are inspected after dequoting' {
        $report = Get-PathReport -PathValue ('"' + $testRoot + '"')
        Assert-True ($report.totalIssues -eq 1) 'expected only quote finding'
        Assert-True ($report.issues[0].type -eq 'quoted-entry') 'expected quote finding'
    }
    Check 'missing directories and file entries are reported' {
        $file = Join-Path $testRoot 'file.txt'
        [IO.File]::WriteAllText($file, 'test')
        $report = Get-PathReport -PathValue ($file + $separator + (Join-Path $testRoot 'absent'))
        Assert-True (@($report.issues | Where-Object type -eq 'missing-directory').Count -eq 2) 'expected two missing-directory findings'
    }
    Check 'relative entries and invalid paths are findings' {
        $report = Get-PathReport -PathValue '.'
        Assert-True (@($report.issues | Where-Object type -eq 'relative-entry').Count -eq 1) 'expected relative entry'
        $invalid = Get-PathReport -PathValue ('bad' + [char]0 + 'path')
        Assert-True (-not $invalid.ok) 'invalid entry should fail'
        if ($windowsHost) {
            Assert-True (@((Get-PathReport -PathValue 'C:relative').issues | Where-Object type -eq 'relative-entry').Count -eq 1) 'drive relative should be reported'
        }
    }
    Check 'custom separator and environment remain intact' {
        $before = [Environment]::GetEnvironmentVariable('PATH')
        $report = Get-PathReport -PathValue ($testRoot + '|' + $testRoot) -Separator '|'
        Assert-True ($report.totalEntries -eq 2) 'custom separator should split entries'
        Assert-True ([Environment]::GetEnvironmentVariable('PATH') -ceq $before) 'PATH was changed'
    }
    Check 'relative paths resolve from the PowerShell filesystem location' {
        $previousProcessDirectory = [Environment]::CurrentDirectory
        $locationPath = $ExecutionContext.SessionState.Path.CurrentFileSystemLocation.ProviderPath
        try {
            [Environment]::CurrentDirectory = [IO.Path]::GetPathRoot($locationPath)
            $report = Get-PathReport -PathValue ('.' + $separator + $locationPath)
            Assert-True (@($report.issues | Where-Object type -eq 'duplicate-entry').Count -eq 1) 'relative path used process cwd instead of PowerShell location'
            Assert-True (@($report.issues | Where-Object type -eq 'missing-directory').Count -eq 0) 'relative directory should exist'
            if ($windowsHost) {
                $driveRelative = $locationPath.Substring(0, 2) + '.'
                $report = Get-PathReport -PathValue ($driveRelative + $separator + $locationPath)
                Assert-True (@($report.issues | Where-Object type -eq 'duplicate-entry').Count -eq 1) 'drive-relative path should use the current drive location'
                $report = Get-PathReport -PathValue '/root-relative'
                Assert-True (@($report.issues | Where-Object type -eq 'relative-entry').Count -eq 1) 'forward-slash rooted paths depend on the current drive'
            }
        } finally {
            [Environment]::CurrentDirectory = $previousProcessDirectory
        }
    }
    Check 'normalization preserves a literal Unix trailing backslash' {
        if (-not $windowsHost) {
            $plain = Join-Path $testRoot 'plain'
            $backslash = $plain + '\'
            [IO.Directory]::CreateDirectory($plain) | Out-Null
            [IO.Directory]::CreateDirectory($backslash) | Out-Null
            $report = Get-PathReport -PathValue ($plain + $separator + $backslash)
            Assert-True (@($report.issues | Where-Object type -eq 'duplicate-entry').Count -eq 0) 'different Unix directory names were merged'
            Assert-True $report.ok 'both distinct Unix directories should be clean'
        }
    }
    Check 'CLI emits JSON and correct exit statuses' {
        $hostExe = (Get-Process -Id $PID).Path
        $cli = Join-Path (Split-Path -Parent $PSScriptRoot) 'path-doctor.ps1'
        $output = & $hostExe -NoProfile -File $cli -PathValue $testRoot -AsJson
        Assert-True ($LASTEXITCODE -eq 0) 'CLI clean status failed'
        Assert-True (($output | Out-String | ConvertFrom-Json).ok) 'CLI JSON is not clean'
        $output = & $hostExe -NoProfile -File $cli -PathValue (Join-Path $testRoot 'absent') -AsJson
        Assert-True ($LASTEXITCODE -eq 1) 'CLI findings status failed'
        Assert-True (-not ($output | Out-String | ConvertFrom-Json).ok) 'CLI JSON should contain findings'
    }
    Write-Output "$script:passed tests passed."
    $global:LASTEXITCODE = 0
} finally {
    $full = [IO.Path]::GetFullPath($testRoot)
    $tempBase = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd([IO.Path]::DirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
    if (-not $full.StartsWith($tempBase, [StringComparison]::OrdinalIgnoreCase) -or (Split-Path -Leaf $full) -notlike 'path-doctor-test-*') {
        throw 'Refusing to remove an unexpected test directory.'
    }
    [IO.Directory]::Delete($full, $true)
}
