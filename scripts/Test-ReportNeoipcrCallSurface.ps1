#!/usr/bin/env pwsh
#Requires -Version 7.6

<#
.SYNOPSIS
    Command-line entry over Get-ReportNeoipcrCallSurface: fails when the reports call a
    neoipcr function that a given NAMESPACE does not export, reach into neoipcr with
    `:::`, or call an exported name without naming the package.

.DESCRIPTION
    Imports the NeoIPC-Tools module and runs its Get-ReportNeoipcrCallSurface over a
    directory of reports against a NAMESPACE read as the namespace loader reads it.
    That function does the checking and returns each finding as a
    NeoIPC.ReportCallSurfaceFinding object; this script returns those objects as its own
    output, writes a one-line summary to the host, and carries the result out through the
    exit code.

    A bare call is checked too: the reports never attach neoipcr — their `_setup.qmd`
    sources the loader, which loads it without attaching — so a call of a named export
    without a namespace finds no function on the search path and halts at render time; the
    finding says to write `neoipcr::name()`. A bare call is flagged only for a name the
    NAMESPACE exports by name. Two names are left alone: one the report binds for itself in
    the same rendered document — an included partial's binding stands exactly in the
    documents that include it, never in a sibling report — since R's scoping sends that call
    to the project's own binding, and one that is no named export — the base names `c` and
    `list` the reports call by their own right among them. A qualified call that reaches a
    name by matching an export pattern is accepted on the qualified side, not here.

    The findings are the script's output objects: a caller can pipe them, filter them, or
    write them on. The module's format file registers a wrapped table view over them — one row
    per finding, carried in one wrapped column so that the Reason shows whatever the host's
    width. A `pwsh -File` run's log therefore shows every finding's file, line, called name,
    and reason without the script writing lines itself.

    The exit code is 1 for any finding and 2 when the check itself could not run; the count
    of findings is printed, not carried in the code. A NAMESPACE that exports by pattern
    admits any name that pattern matches, as the namespace loader's own listing does; the
    run says how many patterns it declared.

.PARAMETER NamespacePath
    The NAMESPACE file to check against, read from the neoipcr remote at the tag under test.

.PARAMETER ReportsPath
    The reports directory. Defaults to the reports directory of the repository.

.PARAMETER Label
    How to name the version the NAMESPACE is from in the output, for example "v0.0.0.9009".

.PARAMETER TempDirectory
    The directory the collector writes its intermediate tables into. When omitted, a
    fresh directory is made under the system temp folder and removed when the run ends;
    a directory named here is used as given and left in place for the caller to manage.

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

# A check that cannot run — a module that fails to import, a missing input, no Rscript, a failed
# collector, or a table the collector never wrote — surfaces as an exception here. It is caught
# and carried out as exit code 2 rather than the findings code, so a broken guard never reads as
# a clean surface. The reason goes to standard error, where a run that captured 2>&1 reads it.
try {
    Import-Module (Join-Path $PSScriptRoot 'modules/NeoIPC-Tools') -Force
    $findings = @(Get-ReportNeoipcrCallSurface -NamespacePath $NamespacePath -ReportsPath $ReportsPath `
        -Label $Label -TempDirectory $TempDirectory)
} catch {
    [Console]::Error.WriteLine($_.Exception.Message)
    exit 2
}

if ($findings.Count) {
    if ($findings.Count -eq 1) {
        Write-Host "$($findings.Count) call of the reports is not satisfied by $Label."
    } else {
        Write-Host "$($findings.Count) calls of the reports are not satisfied by $Label."
    }
    $findings
    exit 1
}
exit 0
