#!/usr/bin/env pwsh
#Requires -Version 7.6

<#
.SYNOPSIS
    Fails when the reports call a neoipcr function that a given NAMESPACE does not
    export, or reach into neoipcr with `:::`.

.DESCRIPTION
    Runs scripts/Get-ReportNeoipcrCalls.R over a directory of reports and compares
    every qualified call it finds with the exports of a NAMESPACE read as the
    namespace loader reads it. Each finding is printed as file, line, and the called
    name, so the reader can open the call.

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
foreach ($required in @($collector, $NamespacePath, $ReportsPath)) {
    if (-not (Test-Path -LiteralPath $required)) {
        Write-Error "Not found: $required"
        exit 2
    }
}

$rscript = Get-Command Rscript -ErrorAction SilentlyContinue
if (-not $rscript) {
    Write-Error 'Rscript is not on the path, so the reports cannot be read.'
    exit 2
}

$workDirectory = $TempDirectory
if (-not $workDirectory) {
    $workDirectory = Join-Path ([System.IO.Path]::GetTempPath()) ("neoipc-call-surface-" + [Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $workDirectory | Out-Null
}
$callsPath = Join-Path $workDirectory 'calls.tsv'
$exportsPath = Join-Path $workDirectory 'exports.tsv'

& $rscript.Source --vanilla $collector $ReportsPath $callsPath $NamespacePath $exportsPath
if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $callsPath)) {
    Write-Error "The call collector failed with exit code $LASTEXITCODE."
    exit 2
}

$exports = @(Get-Content -LiteralPath $exportsPath | Where-Object { $_ })
$patterns = @($exports | Where-Object { $_ -like 'pattern:*' } | ForEach-Object { $_.Substring(8) })
$named = @($exports | Where-Object { $_ -notlike 'pattern:*' })

$calls = @(Import-Csv -Delimiter "`t" -LiteralPath $callsPath)
$findings = [System.Collections.Generic.List[object]]::new()
foreach ($call in $calls) {
    if ($call.operator -eq ':::') {
        $findings.Add([pscustomobject]@{ File = $call.file; Line = $call.line; Operator = $call.operator; Called = $call.called; Reason = 'reaches into the package with `:::`' })
        continue
    }
    if ($named -ccontains $call.called) { continue }
    if ($patterns.Count -and @($patterns | Where-Object { $call.called -cmatch $_ }).Count) { continue }
    $findings.Add([pscustomobject]@{ File = $call.file; Line = $call.line; Operator = $call.operator; Called = $call.called; Reason = 'is not exported by' })
}

Write-Host "$($calls.Count) calls into neoipcr, $($named.Count) exported names of $Label."
if ($patterns.Count) {
    Write-Host "$($patterns.Count) export patterns are declared; a name a pattern matches is accepted."
}
foreach ($finding in $findings) {
    Write-Host ("{0}:{1}  neoipcr{2}{3}  {4} {5}" -f $finding.File, $finding.Line, $finding.Operator,
        $finding.Called, $finding.Reason, $Label)
}
if ($findings.Count) {
    Write-Host "$($findings.Count) calls of the reports are not satisfied by $Label."
    exit 1
}
exit 0
