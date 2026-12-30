#Requires -Version 7.6

<#
.SYNOPSIS
Fetch all data-element codes from DHIS2.

.DESCRIPTION
Queries `/api/metadata?dataElements:fields=code` and returns a sorted,
de-duplicated array of code strings. An export that carries no data elements
answers with the empty list; an answer that is no metadata export (without
its system field) ends with an error. Used by the cache-population script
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
    if ($null -ne $Port) { $getParams.Port = $Port }

    # As in Get-NeoIPCPlayDataCodeMap: Invoke-NeoIPCDhis2Get asks ShouldProcess, so a -Confirm or a -WhatIf
    # in the caller's scope would make this read ask or report instead of answering; the read changes nothing,
    # and a caller previewing a write elsewhere still needs the codes to see that write through.
    try {
        $resp = Invoke-NeoIPCDhis2Get @getParams -Confirm:$false -WhatIf:$false
    }
    catch {
        throw "Failed to fetch data-element codes from DHIS2: $($_.Exception.Message)"
    }

    # DHIS2 sends the export's system field with every metadata answer and omits dataElements entirely when
    # nothing matches, so only an answer that carries system proves that an empty code list is the instance's
    # answer — anything else means the read did not get a metadata export at all.
    if (-not $resp -or ($resp.PSObject.Properties.Name -notcontains 'system')) {
        throw 'The data-element read did not return a metadata export.'
    }

    $codes = if ($resp.dataElements) {
        # CaseSensitive: -Unique is case-insensitive by default, while codes are case-exact in object
        # identity (typedEquals, BaseIdentifiableObject.java:547-548) — codes differing only in case are two
        # codes, and the caller must see both.
        @($resp.dataElements | ForEach-Object { $_.code } | Where-Object { $_ }) | Sort-Object -Unique -CaseSensitive
    } else { @() }

    return $codes
}
