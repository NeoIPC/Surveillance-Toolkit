#!/usr/bin/env pwsh
#Requires -Version 7.6

<#
.SYNOPSIS
    Installs PowerShell modules for a workflow step, trying the gallery up to four times, and ends the step
    when one is still missing afterwards.
.DESCRIPTION
    The gallery answers late or not at all often enough that a single attempt turns a green change red. This
    script is the one place the repository's workflows install a module. It takes a table of module names to
    version ranges, where an empty text stands for any version:

        @{ 'Pester' = '[6.0,7.0)'; 'powershell-yaml' = '0.4.12'; 'PSScriptAnalyzer' = '' }

    It installs each name with Install-PSResource, retrying with growing pauses and asking again only for
    what is still missing. A module counts as present only when the module path carries it, its version
    falls inside the requested range, and a process of its own can import it; a module in a version outside
    the range is missing. An attempt that a later one repairs leaves a plain line and no error or warning, so
    GitHub has nothing to annotate that nobody has to act on. The import check never loads a module into the
    caller's session, so the step that follows picks its own version.
.PARAMETER Module
    A table of module names to version ranges: a bare version asks for exactly that one, and '[lo,hi]',
    '[lo,hi)', '(lo,hi]', '(lo,hi)' bound an interval; an empty text asks for any version. A notation
    besides these ends with an error naming the range, for the check reads only what the workflows pin.
    What the gallery makes of the text decides the install.
.PARAMETER PauseSeconds
    The pauses before the second, third, and fourth attempt, in seconds. The number of attempts is one more
    than the number of pauses.
.EXAMPLE
    ./scripts/Install-PowerShellModule.ps1 -Module @{ 'powershell-yaml' = '0.4.12' }
.NOTES
    Microsoft.PowerShell.PSResourceGet is the successor of PowerShellGet, whose module commands receive no
    further features; the import check runs in a process of its own so a Pester of the step's own choosing
    decides which module its tests load.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [hashtable]$Module,

    [int[]]$PauseSeconds = @(10, 30, 60)
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$moduleNamePattern = '^[A-Za-z0-9._-]+$'

function Test-VersionRange {
    # Whether a version answers to a range in NuGet's notation: empty for any, exact for a bare version,
    # and a closed, half-open, or open interval for bracketed bounds. Parts are compared zero-padded to
    # four, so a two-part '6.0' matches the 6.0 the gallery reports.
    param([string]$Version, [string]$Range)
    if ([string]::IsNullOrWhiteSpace($Range)) { return $true }
    $text = $Range.Trim()
    if ($text -match '^[\[\(].+[,]?.*[\]\)]$') {
        $open = $text[0] -eq '('
        $closed = $text[-1] -eq ']'
        $parts = $text.Substring(1, $text.Length - 2) -split ',', 2
        if ($parts.Count -ne 2) {
            throw "Version range '$Range' is not one of the forms this script reads: a bare version, or '[lo,hi]', '[lo,hi)', '(lo,hi]', '(lo,hi)'."
        }
        $lower = [version](ConvertTo-FourPartVersion -Text $parts[0].Trim() -Range $Range)
        $upper = [version](ConvertTo-FourPartVersion -Text $parts[1].Trim() -Range $Range)
        $found = [version](ConvertTo-FourPartVersion -Text $Version -Range $Range)
        if ($open) { $above = $found -gt $lower } else { $above = $found -ge $lower }
        if ($closed) { $below = $found -le $upper } else { $below = $found -lt $upper }
        return ($above -and $below)
    }
    if ($text -match '^[\[\(\]\)]') {
        throw "Version range '$Range' is not NuGet's notation."
    }
    return ([version](ConvertTo-FourPartVersion -Text $Version -Range $Range)) -eq `
           ([version](ConvertTo-FourPartVersion -Text $text -Range $Range))
}

function ConvertTo-FourPartVersion {
    # A version of one to four parts, zero-padded to four: the gallery reports '6.0' and System.Version
    # reads that as 6.0.-1.-1, which would fail a range that a four-part 6.0.0.0 answers.
    param([string]$Text, [string]$Range)
    if ($Text -notmatch '^\d+(\.\d+){0,3}$') {
        throw "Version '$Text' in range '$Range' is not a version of one to four numbers."
    }
    $parts = @($Text -split '\.')
    while ($parts.Count -lt 4) { $parts += '0' }
    $parts -join '.'
}

function Test-ModuleUsable {
    # Present on the module path, in a version inside the range, and importable by a process of its own.
    param([string]$Name, [string]$Range)
    # The module path decides, not Get-InstalledPSResource: that reports only what PSResourceGet itself
    # installed and does not see a module standing in PSModulePath, which is how a runner carries its own.
    $found = @(Get-Module -ListAvailable -Name $Name)
    if ($found.Count -eq 0) { return @{ Ready = $false; Reason = 'not on the module path'; Version = $null } }
    $best = $null
    $bestPath = $null
    $reason = 'not on the module path'
    foreach ($candidate in $found) {
        $versionText = [string]$candidate.Version
        if (-not (Test-VersionRange -Version $versionText -Range $Range)) {
            $reason = "found $versionText, which does not satisfy '$Range'"
            continue
        }
        if ($null -eq $best -or $candidate.Version -gt $best) { $best = $candidate.Version; $bestPath = $candidate.Path }
    }
    if ($null -eq $best) { return @{ Ready = $false; Reason = $reason; Version = $null } }
    $pwsh = Join-Path $PSHome $(if ($IsWindows) { 'pwsh.exe' } else { 'pwsh' })
    # The manifest path, not the name: a name lets the resolver pick the highest version on the path,
    # which may stand outside the range while the asked-for version waits beside it.
    $quotedPath = [string]$bestPath -replace "'", "''"
    $childOut = & $pwsh -NoProfile -Command "Import-Module '$quotedPath' -ErrorAction Stop" 2>&1
    $importFailed = ($LASTEXITCODE -ne 0)
    if ($importFailed) {
        $text = (@($childOut | ForEach-Object { [string]$_ }) -join ' ').Trim()
        return @{ Ready = $false; Reason = "found $best, which no process could import: $text"; Version = $null }
    }
    return @{ Ready = $true; Reason = $null; Version = [string]$best }
}

# ── the resource-get module the gallery commands come from ───────────────────────────────────────────────
if (-not (Get-Module -ListAvailable -Name 'Microsoft.PowerShell.PSResourceGet')) {
    throw "Microsoft.PowerShell.PSResourceGet is not available, so no module can be installed. " +
          "It ships with PowerShell 7.4 and newer; the runner image must carry it."
}
Import-Module Microsoft.PowerShell.PSResourceGet

$pending = @($Module.Keys | Sort-Object)
foreach ($name in $pending) {
    if ($name -notmatch $moduleNamePattern) { throw "Module name '$name' is not a name the gallery takes." }
}
$attempts = $PauseSeconds.Count + 1
$lastError = @{}
$ready = @{}

# A module the runner already carries costs no gallery call at all.
foreach ($name in @($pending)) {
    $state = Test-ModuleUsable -Name $name -Range $Module[$name]
    if ($state.Ready) {
        Write-Host "$name (asked for '$($Module[$name])') is already available as $($state.Version); nothing installed."
        $ready[$name] = $state.Version
        $pending = @($pending | Where-Object { $_ -ne $name })
    }
}

for ($attempt = 1; $attempt -le $attempts; $attempt++) {
    if ($pending.Count -eq 0) { break }
    if ($attempt -gt 1) { Start-Sleep -Seconds $PauseSeconds[$attempt - 2] }
    foreach ($name in $pending) {
        $range = $Module[$name]
        $galleryCall = @{
            Name            = $name
            Scope           = 'CurrentUser'
            TrustRepository = $true
            AcceptLicense   = $true
            Quiet           = $true
        }
        if (-not [string]::IsNullOrWhiteSpace($range)) { $galleryCall['Version'] = $range }
        $warningText = $null
        try {
            Install-PSResource @galleryCall -ErrorAction Stop -WarningAction SilentlyContinue -WarningVariable warningText -InformationAction SilentlyContinue
        } catch {
            # A call can fail after the module already landed — a late timeout, a post-processing error.
            # The check decides, so the attempt that delivered is not counted away and re-installed over.
            $lateState = Test-ModuleUsable -Name $name -Range $range
            if ($lateState.Ready) {
                $ready[$name] = $lateState.Version
                Write-Host "$name (attempt $attempt): the gallery call failed, yet the module is there and imports as $($lateState.Version)."
                continue
            }
            $lastError[$name] = $_.Exception.Message
            Write-Host "$name (attempt $attempt): the gallery call failed: $($_.Exception.Message)"
            continue
        }
        $state = Test-ModuleUsable -Name $name -Range $range
        if ($state.Ready) {
            $ready[$name] = $state.Version
            Write-Host "$name $range installed as $($state.Version) on attempt $attempt."
        } else {
            $lastError[$name] = if ($warningText) { "the gallery warned: $warningText; $($state.Reason)" } else { $state.Reason }
            Write-Host "$name (attempt $attempt): $($lastError[$name])"
        }
    }
    $pending = @($pending | Where-Object { -not $ready.ContainsKey($_) })
}

if ($pending.Count -gt 0) {
    $lines = foreach ($name in $pending) {
        $detail = if ($lastError.ContainsKey($name)) { $lastError[$name] } else { 'the gallery was never reached' }
        "  $name (asked for '$($Module[$name])'): $detail"
    }
    throw "After $attempts attempt(s) these modules are not ready:`n$($lines -join "`n")"
}
