#!/usr/bin/env pwsh
#Requires -Version 7.6

<#
.SYNOPSIS
    Fails when the reports call a neoipcr function that a given NAMESPACE does not
    export, reach into neoipcr with `:::`, or call an exported name without naming
    the package.

.DESCRIPTION
    Runs scripts/Get-ReportNeoipcrCalls.R over a directory of reports and compares
    every qualified call it finds with the exports of a NAMESPACE read as the
    namespace loader reads it. Each finding is printed as file, line, and the called
    name, so the reader can open the call.

    A bare call is checked too: the reports never attach neoipcr — their `_setup.qmd` sources
    the loader, which loads it without attaching — so a call of an exported name without a
    namespace finds no function on the search path and halts at render time; the finding says
    to write `neoipcr::name()`. Two kinds of name are left alone: one the reports assign for
    themselves, since R's scoping sends that call to the project's own function, and one
    an export pattern admits, since such a pattern admits base names like `c` and `list`
    that the reports call by their own right.

    The exit code is 1 for any finding and 2 when the check itself could not run; the
    count of findings is printed, not carried in the code. A NAMESPACE that exports by
    pattern admits any name that pattern matches, as the namespace loader's own
    listing does; the run says how many patterns it declared.

.PARAMETER NamespacePath
    The NAMESPACE file to check against, read from the neoipcr remote at the tag
    under test.

.PARAMETER ReportsPath
    The reports directory. Defaults to the reports directory of the repository.

.PARAMETER Label
    How to name the version the NAMESPACE is from in the output, for example
    "v0.0.0.9009".

.EXAMPLE
    scripts/Test-ReportNeoipcrCallSurface.ps1 -NamespacePath ../neoipcr-9009/NAMESPACE -Label v0.0.0.9009
#>
param(
    [Parameter(Mandatory = $true)]
    [string]$NamespacePath,
    [string]$ReportsPath,
    [string]$Label = 'the given NAMESPACE',
    [string]$TempDirectory
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
if (-not $ReportsPath) {
    $ReportsPath = Join-Path $repoRoot 'reports'
}
$collector = Join-Path $PSScriptRoot 'Get-ReportNeoipcrCalls.R'

# The reasons the check could not run go to standard error, not through Write-Error: under
# ErrorActionPreference Stop, Write-Error throws and the exit code 2 below is never reached,
# which would leave a broken guard reporting the findings code.
foreach ($required in @($collector, $NamespacePath, $ReportsPath)) {
    if (-not (Test-Path -LiteralPath $required)) {
        [Console]::Error.WriteLine("Not found: $required")
        exit 2
    }
}

$rscript = Get-Command Rscript -ErrorAction SilentlyContinue
if (-not $rscript) {
    [Console]::Error.WriteLine('Rscript is not on the path, so the reports cannot be read.')
    exit 2
}

$createdDirectory = $null
$workDirectory = $TempDirectory
if (-not $workDirectory) {
    $workDirectory = Join-Path ([System.IO.Path]::GetTempPath()) ("neoipc-call-surface-" + [Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $workDirectory | Out-Null
    $createdDirectory = $workDirectory
}

try {
    $callsPath = Join-Path $workDirectory 'calls.tsv'
    $exportsPath = Join-Path $workDirectory 'exports.tsv'
    $patternHitsPath = Join-Path $workDirectory 'pattern-hits.tsv'
    $symbolsPath = Join-Path $workDirectory 'symbols.tsv'

    & $rscript.Source --vanilla $collector $ReportsPath $callsPath $NamespacePath $exportsPath $patternHitsPath $symbolsPath
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $callsPath)) {
        [Console]::Error.WriteLine("The call collector failed with exit code $LASTEXITCODE.")
        exit 2
    }

    # The collector writes all four tables on every run, so one that is missing means the
    # reading came apart rather than that the reports hold nothing, and the check says so
    # rather than reporting a clean surface.
    foreach ($written in @($exportsPath, $patternHitsPath, $symbolsPath)) {
        if (-not (Test-Path -LiteralPath $written)) {
            [Console]::Error.WriteLine("The collector wrote no $([System.IO.Path]::GetFileName($written)), so the surface it read cannot be judged.")
            exit 2
        }
    }

    $exports = @(Get-Content -LiteralPath $exportsPath | Where-Object { $_ })
    $patterns = @($exports | Where-Object { $_ -like 'pattern:*' })
    $named = @($exports | Where-Object { $_ -notlike 'pattern:*' })
    $patternHits = @(Get-Content -LiteralPath $patternHitsPath | Where-Object { $_ })

    $calls = @(Import-Csv -Delimiter "`t" -LiteralPath $callsPath)
    $symbols = @(Import-Csv -Delimiter "`t" -LiteralPath $symbolsPath)
    $assigned = @($symbols | Where-Object { $_.kind -eq 'assign' } | ForEach-Object { $_.name } | Sort-Object -Unique)
    $findings = [System.Collections.Generic.List[object]]::new()
    foreach ($call in $calls) {
        if ($call.operator -eq ':::') {
            $findings.Add([pscustomobject]@{
                File = $call.file; Line = $call.line; Called = "neoipcr$($call.operator)$($call.called)"
                Reason = 'reaches into the package with `:::`'
            })
            continue
        }
        if ($named -ccontains $call.called) { continue }
        if ($patternHits -ccontains $call.called) { continue }
        $findings.Add([pscustomobject]@{
            File = $call.file; Line = $call.line; Called = "neoipcr$($call.operator)$($call.called)"
            Reason = "is not exported by $Label"
        })
    }
    # The reports load neoipcr without attaching it (reports/common/load-neoipcr.R), so a bare
    # call of one of its exports finds no function on the search path and halts the render; the
    # check catches it here as CI's early warning. A name the report assigns for itself is left
    # alone: the report means its own value there, and only the render can say which binding a
    # name reaches — R skips a binding that is not a function, but with neoipcr unattached such a
    # call finds no function and halts. A name an export pattern admits is not flagged here
    # either: such a pattern admits base names like `c` and `list`, which the reports call by
    # their own right, while a named export of neoipcr is the API the reports are meant to qualify.
    $unqualified = 0
    foreach ($symbol in $symbols) {
        if ($symbol.kind -ne 'call') { continue }
        if (-not ($named -ccontains $symbol.name)) { continue }
        if ($assigned -ccontains $symbol.name) { continue }
        $unqualified++
        $findings.Add([pscustomobject]@{
            File = $symbol.file; Line = $symbol.line; Called = $symbol.name
            Reason = "is a call of an exported name that does not name the package; write neoipcr::$($symbol.name)()"
        })
    }

    Write-Host "$($calls.Count) calls into neoipcr, $($named.Count) exported names of $Label."
    if ($unqualified) {
        Write-Host "$unqualified of them call an exported name without naming the package."
    }
    if ($patterns.Count) {
        Write-Host "$($patterns.Count) export patterns are declared; a name R matches against one is accepted."
    }
    foreach ($finding in $findings) {
        Write-Host ("{0}:{1}  {2}  {3}" -f $finding.File, $finding.Line, $finding.Called, $finding.Reason)
    }
    if ($findings.Count) {
        Write-Host "$($findings.Count) calls of the reports are not satisfied by $Label."
        exit 1
    }
    exit 0
} finally {
    if ($createdDirectory) {
        Remove-Item -LiteralPath $createdDirectory -Recurse -Force -ErrorAction SilentlyContinue
    }
}
