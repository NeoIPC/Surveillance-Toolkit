#Requires -Version 7.6

<#
.SYNOPSIS
Fetch all data-element codes from DHIS2.

.DESCRIPTION
Queries `/api/metadata?dataElements:fields=code` and returns a sorted,
de-duplicated array of code strings. Used by the cache-population script
to feed the `-DataElementCode` argument completer on `Read-EventInfo`.

.PARAMETER Auth
Authentication hashtable from Resolve-NeoIPCAuth.

.PARAMETER Scheme
http or https. Default https.

.PARAMETER Hostname
The DHIS2 host. Without it, the NEOIPC_DHIS2_HOST environment variable; with neither, the call stops.

.PARAMETER Port
The DHIS2 port. Default: the scheme's.

.OUTPUTS
Sorted array of data-element code strings.
#>
function Get-NeoIPCDataElementCodes {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Auth,

        [Parameter()] [string]$Scheme = $null,
        [Parameter()] [string]$Hostname = $null,
        [Parameter()] [Nullable[int]]$Port = $null
    )

    $getParams = @{
        Auth            = $Auth
        Path            = 'api/metadata'
        QueryParameters = @{
            'dataElements:fields' = 'code'
            'dataElements:filter' = 'code:!null'
        }
    }
    if ($Scheme)   { $getParams.Scheme   = $Scheme }
    if ($Hostname) { $getParams.Hostname = $Hostname }
    if ($Port)     { $getParams.Port     = $Port }

    try {
        $resp = Invoke-NeoIPCDhis2Get @getParams
    }
    catch {
        throw "Failed to fetch data-element codes from DHIS2: $($_.Exception.Message)"
    }

    $codes = if ($resp.dataElements) {
        # CaseSensitive: -Unique is case-insensitive by default, while codes are case-exact in object
        # identity (typedEquals, BaseIdentifiableObject.java:547-548) — codes differing only in case are two
        # codes, and the caller must see both.
        @($resp.dataElements | ForEach-Object { $_.code } | Where-Object { $_ }) | Sort-Object -Unique -CaseSensitive
    } else { @() }

    return $codes
}
