#!/usr/bin/env pwsh
#Requires -Version 7.6

<#
.SYNOPSIS
Refresh local NeoIPC tab-completion caches.

.DESCRIPTION
Single entry point for every tab-completion cache the NeoIPC-Tools module
reads. Caches are partitioned by server URL so different DHIS2 instances
maintain separate state.

Cache files (under `data/<server-key>/`):

- `site-codes.txt`  — NEOIPC department codes for `-OrgUnitCode` completers.
- `de-codes.txt`    — data-element codes for `Read-EventInfo -DataElementCode`.

.PARAMETER Sites
Refresh the site-codes cache.

.PARAMETER DataElements
Refresh the data-element-codes cache.

.PARAMETER Token
Optional token string or path to a file containing the token. If omitted,
uses the environment variable NEOIPC_DHIS2_TOKEN. Without a token, or with one
that does not work, prompts for a username and password.

.PARAMETER Dhis2Scheme
http or https. Default https.

.PARAMETER Dhis2Hostname
The DHIS2 host whose caches to refresh. Without it, the NEOIPC_DHIS2_HOST
environment variable; with neither, the NeoIPC production instance, which
the report builds default to as well, so that the caches this fills are the
ones their tab completion reads. Unlike the module's own functions, this
script reaches the production instance when no host is given.

.PARAMETER Dhis2Port
The DHIS2 port. Default: the scheme's.

.PARAMETER Dhis2Path
The API base path the report builds' R code reads from, used here only as
the last part of the key that keeps each instance's caches apart. The
department and data-element codes are read from the instance's /api root
whatever this says, as every read of the NeoIPC-Tools module is.

.EXAMPLE
.\Update-NeoIPCCache.ps1                      # default: refresh everything
.\Update-NeoIPCCache.ps1 -Sites               # only site codes
.\Update-NeoIPCCache.ps1 -DataElements        # only data-element codes
.\Update-NeoIPCCache.ps1 -Dhis2Hostname neoipc-demo.charite.de
#>
[CmdletBinding()]
param(
    [Parameter()]
    [switch]$Sites,

    [Parameter()]
    [switch]$DataElements,

    [Parameter(Position = 0)]
    [string]$Token,

    [Parameter()]
    [string]$Dhis2Scheme = $null,

    [Parameter()]
    [string]$Dhis2Hostname = $null,

    [Parameter()]
    [Nullable[int]]$Dhis2Port = $null,

    [Parameter()]
    [string]$Dhis2Path = $null
)

Import-Module (Join-Path $PSScriptRoot 'modules' 'NeoIPC-Tools') -Force -Verbose:$false
# The host the report builds default to, so the cache this fills is the one their completion reads. Resolved inside a
# try, so that a blank host stops the script even where the caller's SilentlyContinue would let the resolver's error pass.
try { $Dhis2Hostname = Resolve-NeoIPCReportHostname -Hostname $Dhis2Hostname } catch { $PSCmdlet.ThrowTerminatingError($_) }

# Default: refresh all caches
if (-not $Sites -and -not $DataElements) {
    $Sites = $true
    $DataElements = $true
}

$auth = Resolve-NeoIPCAuth -Token $Token -Scheme $Dhis2Scheme -Hostname $Dhis2Hostname -Port $Dhis2Port

$connArgs = @{ Auth = $auth }
if ($Dhis2Scheme)   { $connArgs.Scheme   = $Dhis2Scheme }
if ($Dhis2Hostname) { $connArgs.Hostname = $Dhis2Hostname }
if ($Dhis2Port)     { $connArgs.Port     = $Dhis2Port }
# -Dhis2Path is used only for cache-key partitioning (Get-NeoIPCServerKey
# below); the readers hardcode 'api/<endpoint>' paths.

$serverKey = Get-NeoIPCServerKey -Scheme $Dhis2Scheme -Hostname $Dhis2Hostname -Port $Dhis2Port -Path $Dhis2Path
$cacheDir = Join-Path $PSScriptRoot '..' 'data' $serverKey
if (-not (Test-Path -LiteralPath $cacheDir)) {
    New-Item -ItemType Directory -Path $cacheDir -Force | Out-Null
}

if ($Sites) {
    $siteList = Get-NeoIPCDepartments @connArgs
    $sitePath = Join-Path $cacheDir 'site-codes.txt'
    # Set-Content joins with [Environment]::NewLine. These cache files are not committed, but they are
    # read back by other tooling, so they follow the same LF contract as everything else.
    [System.IO.File]::WriteAllText(
        $sitePath, (($siteList -join "`n") + "`n"), [System.Text.UTF8Encoding]::new($false))
    Write-Host "Cached $($siteList.Count) site codes to $sitePath" -ForegroundColor Green
}

if ($DataElements) {
    $deCodes = Get-NeoIPCDataElementCodes @connArgs
    $dePath = Join-Path $cacheDir 'de-codes.txt'
    [System.IO.File]::WriteAllText(
        $dePath, (($deCodes -join "`n") + "`n"), [System.Text.UTF8Encoding]::new($false))
    Write-Host "Cached $($deCodes.Count) DE codes to $dePath" -ForegroundColor Green
}
