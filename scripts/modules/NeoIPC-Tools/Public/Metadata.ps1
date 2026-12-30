#Requires -Version 7.6
# Public NeoIPC metadata-pipeline cmdlets. The conversion is pure file processing (no DHIS2 API):
# a DHIS2 metadata.json on disk <-> a reviewable directory of one CSV per object type. The heavy
# lifting lives in Private/Metadata.ps1 (engine + orchestration) and Private/MetadataTypeMaps.ps1.

function ConvertFrom-NeoIPCMetadataJson {
    <#
    .SYNOPSIS
        Convert a DHIS2 metadata.json export into the reviewable per-type CSV directory.
    .DESCRIPTION
        Initializes a per-type CSV directory from an export. Reads a (PII-cleaned) DHIS2 metadata JSON file, prunes
        per-instance noise, extracts nested-only child objects (programStageDataElements,
        programTrackedEntityAttributes, trackedEntityTypeAttributes, analyticsPeriodBoundaries) into their own
        tables, and writes one UTF-8/no-BOM/LF CSV per object type into OutputDirectory. The matrix-generated
        families — the per-slot pathogen / substance data elements and the resistance / field-gating / substance
        program-rule variables, rules and actions — ARE materialized as ordinary rows (their opaque UID in the `id`
        column, expressions externalized under expressions/). What stays excluded — because a richer file is its
        canonical source and it is generated at build instead — is: the two domain option sets (NEOIPC_PATHOGENS,
        NEOIPC_ANTIMICROBIAL_SUBSTANCES) + their options (from the infectious-agents YAML / antibiotics CSVs), the
        antibiotic option groups / group-sets, and the superseded (retired) HAP aggregate rule + its actions —
        that rule while it is still active: a directory may carry its inert retirement copy, and that row ships
        like any other (docs/metadata-deployment.md §5).
        Idempotent: replaces only the per-type files it owns. No DHIS2 API calls.
    .PARAMETER Path
        Path to the DHIS2 metadata.json export.
    .PARAMETER OutputDirectory
        Directory to write the per-type CSV files into (created if absent). The named sharing profiles live
        here as sharing.yaml: an authored file is the source of truth (an unrecognized sharing shape then
        fails loud, to be named by hand); when absent, the profiles are derived from the package and written
        out, so the materialized directory is self-contained.
    .PARAMETER WhatIf
        Shows the output directory, the sharing profiles, the expression files, and every CSV it would write,
        and writes none of them; the reading and conversion still run through.
    .PARAMETER Confirm
        Asks before each write: -Confirm asks every time, -Confirm:$false answers for the writes. Without
        either the command does not ask, as its confirm impact is Medium.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$OutputDirectory
    )
    # A failure here has to end the caller too: its refusals are throws, and a bare throw under a caller's
    # SilentlyContinue stops only the statement, leaving the caller to treat a half-written directory as a
    # materialized package.
    $ErrorActionPreference = 'Stop'
    if (-not (Test-Path -LiteralPath $Path)) { throw "Metadata file not found: '$Path'." }
    $package = ConvertFrom-NeoIPCMetadataJsonText -Json (Get-Content -LiteralPath $Path -Raw)
    $ugMap = Get-NeoIPCUserGroupKeyMap -UserGroups @($package['userGroups'])
    $sharingPath = Join-Path $OutputDirectory 'sharing.yaml'
    $writeSharing = -not (Test-Path -LiteralPath $sharingPath)
    if ($writeSharing) { Initialize-NeoIPCSharingProfileFromPackage -Package $package }
    else { Import-NeoIPCSharingProfile -Path $sharingPath -KeyToId $ugMap.KeyToId }
    $rows = ConvertFrom-NeoIPCMetadataPackage -Package $package
    if (-not (Test-Path -LiteralPath $OutputDirectory)) {
        if ($PSCmdlet.ShouldProcess($OutputDirectory, 'Create directory')) {
            New-Item -ItemType Directory -Path $OutputDirectory -Force | Out-Null
        }
    }
    if ($writeSharing -and $PSCmdlet.ShouldProcess($sharingPath, 'Write sharing profiles')) {
        Export-NeoIPCSharingProfile -Path $sharingPath -IdToKey $ugMap.IdToKey
    }
    # Externalize the expression-heavy fields to one text file per expression (mutates the rows: the eligible cell
    # becomes a relative file reference). Must run before the CSV write so the cells carry references, not values.
    if ($PSCmdlet.ShouldProcess((Join-Path $OutputDirectory 'expressions'), 'Write expression files')) {
        Write-NeoIPCMetadataExpressionFiles -Rows $rows -Directory $OutputDirectory
    }
    foreach ($type in $rows.Keys) {
        $target = Join-Path $OutputDirectory "$type.csv"
        if ($PSCmdlet.ShouldProcess($target, 'Write CSV')) {
            Write-NeoIPCMetadataCsv -Path $target -Columns (Get-NeoIPCMetadataColumns -Type $type) -Rows $rows[$type]
        }
    }
}

function ConvertTo-NeoIPCMetadataJson {
    <#
    .SYNOPSIS
        Build the importable DHIS2 metadata JSON from the per-type CSV directory.
    .DESCRIPTION
        Reads the per-type CSV files, coerces cells back to typed values, re-nests nested-only children
        into their parents, and emits a DHIS2 metadata package as JSON (every id a valid UID — push with
        idScheme=UID). The output carries the config + the materialized matrix families but omits what the directory
        does not hold — the two domain option sets (NEOIPC_PATHOGENS, NEOIPC_ANTIMICROBIAL_SUBSTANCES) + their
        options and the antibiotic option groups / group-sets, which stay generated from the YAML / antibiotics CSVs.
        The complete importable package is assembled by New-NeoIPCMetadataPackage (directory read + option-domain
        generation + authored org-unit/user overlay), export-free, not by this round-trip cmdlet. Returns the JSON
        string, or writes it to OutputPath (UTF-8, no BOM) when given.
    .PARAMETER Path
        Directory containing the per-type CSV files.
    .PARAMETER OutputPath
        Optional file to write the JSON to; if omitted the JSON string is returned.
    .PARAMETER Compress
        Emit compact JSON instead of indented.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][string]$Path,
        [string]$OutputPath,
        [switch]$Compress
    )
    if (-not (Test-Path -LiteralPath $Path)) { throw "Metadata directory not found: '$Path'." }
    $package = Read-NeoIPCMetadataDirectoryPackage -Path $Path
    $json = $package | ConvertTo-Json -Depth 100 -Compress:$Compress
    if ($OutputPath) {
        Write-NeoIPCTextFile -Path $OutputPath -Text $json
        return
    }
    $json
}

function Read-NeoIPCMetadataDirectoryPackage {
    <#
    .SYNOPSIS
        Read a per-type CSV metadata directory into a parsed DHIS2 package (hashtable).
    .DESCRIPTION
        The directory-read half of ConvertTo-NeoIPCMetadataJson, factored out so the package assembler
        (New-NeoIPCMetadataPackage) can source its config + materialized matrix families from the directory the
        same way the round-trip does — instead of from the seed export. Reads each per-type CSV, resolves the
        sharing profiles (sharing.yaml), re-inlines the externalized expression files, and re-nests the
        nested-only children. Excluded types (org units, users — authored separately) and the still-generated
        families (the domain option sets, the antibiotic option groups) are simply absent from the directory and
        therefore from the result. No DHIS2 API calls.
    .PARAMETER Path
        Directory containing the per-type CSV files (+ sharing.yaml + expressions/).
    .OUTPUTS
        An [ordered] hashtable: type -> object[].
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.IDictionary])]
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { throw "Metadata directory not found: '$Path'." }
    $ugCsv = Join-Path $Path 'userGroups.csv'
    $ugObjs = if (Test-Path -LiteralPath $ugCsv) { @(Read-NeoIPCMetadataCsv -Path $ugCsv) } else { @() }
    Import-NeoIPCSharingProfile -Path (Join-Path $Path 'sharing.yaml') -KeyToId (Get-NeoIPCUserGroupKeyMap -UserGroups $ugObjs).KeyToId
    $rows = [ordered]@{}
    foreach ($type in $script:NeoIPCMetadataTypeMaps.Keys) {
        $csv = Join-Path $Path "$type.csv"
        if (Test-Path -LiteralPath $csv) { $rows[$type] = Read-NeoIPCMetadataCsv -Path $csv }
    }
    # Re-inline any externalized expression files (a cell that is an expressions/...dhis2 reference) before re-nesting.
    Read-NeoIPCMetadataExpressionFiles -Rows $rows -Directory $Path
    $package = ConvertTo-NeoIPCMetadataPackage -Rows $rows
    # A retired rule (docs/metadata-deployment.md §5) belongs in a directory only as the retirement's inert write:
    # one row, under the deployed rule's UID, with condition lowercase 'false' — case-sensitive, surrounding
    # whitespace aside, since DHIS2's grammar skips whitespace but registers the constant only in that spelling —
    # no actions listed, and no action row
    # pointing at it. The directory ships its rows verbatim, so any other
    # retired-name row reaches the instance: an active one keeps the retirement from happening at all, a wrongly-
    # cased or action-carrying one ships metadata DHIS2 cannot use. Refuse before any consumer — the package
    # build, the round-trip gate, the refresh — reads the directory.
    # Ignore-case: this guard matches rule NAMES, and inside one program the instance rejects a second rule
    # whose name equals another's ignoring case, under a UID that also differs ignoring case (E4057,
    # ProgramRuleObjectBundleHook.java:59-63), so the retired rule reaches it under any spelling — one the
    # instance would take as that rule on import.
    $retiredRuleNames = [System.Collections.Generic.HashSet[string]]::new(
        [string[]]@($script:NeoIPCMetadataRetiredRuleNames | ForEach-Object { ConvertTo-NeoIPCSubstanceUnpaddedName $_ }), [System.StringComparer]::OrdinalIgnoreCase)
    $retiredRows = @(@($package['programRules']) | Where-Object {
        $_ -is [System.Collections.IDictionary] -and [string]$_['name'] -and
        $retiredRuleNames.Contains((ConvertTo-NeoIPCSubstanceUnpaddedName ([string]$_['name'])))
    })
    if ($retiredRows.Count -gt 1) {
        throw "The metadata directory carries $($retiredRows.Count) rows for the retired program rule '$([string]$retiredRows[0]['name'])'; the retirement is one row, the inert write."
    }
    if ($retiredRows.Count -eq 1) {
        $retiredRow = $retiredRows[0]
        # The row's purpose is to land the inert write on the deployed rule, so its UID belongs to the accepted
        # shape: under an id that differs from it other than in case the package would build and fail only at
        # deployment, as E4057 refusing the retired name a second time — that hook compares UIDs ignoring case,
        # so this ordinal comparison is what refuses a case variant of the deployed UID. Every retired name is a
        # deployed rule, so a name the map does not carry is an incomplete retirement record, not a name the
        # check stands down for.
        $retiredName = ConvertTo-NeoIPCSubstanceUnpaddedName ([string]$retiredRow['name'])
        $expectedUid = $script:NeoIPCMetadataRetiredRuleUids[$retiredName]
        if (-not $expectedUid) {
            throw "Program rule '$([string]$retiredRow['name'])' carries a retired name with no deployed UID recorded in NeoIPCMetadataRetiredRuleUids; the retirement map must record the deployed UID beside the name."
        }
        if (([string]$retiredRow['id']) -cne $expectedUid) {
            throw "Program rule '$([string]$retiredRow['name'])' is retired under UID '$expectedUid'; the directory carries the row under '$([string]$retiredRow['id'])' — the inert write must land on the deployed rule, so write it under '$expectedUid' or drop the row."
        }
        $condition = ([string]$retiredRow['condition']).Trim()
        if ($condition -ceq 'false') {
            if ((Get-NeoIPCDeployRefIdList $retiredRow['programRuleActions']).Count -gt 0) {
                throw "Program rule '$([string]$retiredRow['name'])' is written inert (condition 'false') but still lists actions; the retirement's inert write carries none — remove the actions or drop the row."
            }
            $retiredRuleId = [string]$retiredRow['id']
            # DHIS2 UIDs are case-sensitive, so the programRule foreign-key match is too; an empty id on either
            # side is not a match (rows without a UID are broken metadata for other checks, not this guard's to
            # diagnose).
            if ($retiredRuleId) {
                $survivor = @(@($package['programRuleActions']) | Where-Object {
                        if ($_ -isnot [System.Collections.IDictionary]) { return $false }
                        $pr = $_['programRule']
                        $ownerId = if ($pr -is [System.Collections.IDictionary]) { [string]$pr['id'] } else { [string]$pr }
                        $ownerId -and $ownerId -ceq $retiredRuleId
                    }) | Select-Object -First 1
                if ($survivor) {
                    throw "Program rule '$([string]$retiredRow['name'])' is written inert (condition 'false') while its action rows are still present; the retirement's inert write carries no action, so delete those action rows."
                }
            }
        }
        elseif ($condition -ieq 'false') {
            throw "Program rule '$([string]$retiredRow['name'])' carries condition '$([string]$retiredRow['condition'])', which DHIS2 does not read as boolean false: its grammar registers the constant exactly lowercase 'false'; write the condition exactly 'false' or drop the row."
        }
        else {
            throw "Program rule '$([string]$retiredRow['name'])' is retired but the directory carries its condition as '$([string]$retiredRow['condition'])'; the directory holds a retired rule only as the retirement's inert write (condition 'false', no actions) or not at all — write the inert row or drop it."
        }
    }
    $package
}

function Compare-NeoIPCMetadata {
    <#
    .SYNOPSIS
        Semantic diff between two DHIS2 metadata packages (modulo noise, deferred fields, excluded types).
    .DESCRIPTION
        Normalizes both sides (strip-list + deferred fields applied recursively), matches objects by id per
        type, and reports Added / Removed / Changed records. An empty result means the two packages are
        semantically equal. Each argument may be a metadata.json path or an already-parsed package hashtable.
    .PARAMETER Reference
        Reference package (path or parsed).
    .PARAMETER Difference
        Difference package (path or parsed).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$Reference,
        [Parameter(Mandatory)]$Difference
    )
    $ref = if ($Reference -is [string]) { ConvertFrom-NeoIPCMetadataJsonText -Json (Get-Content -LiteralPath $Reference -Raw) } else { $Reference }
    $dif = if ($Difference -is [string]) { ConvertFrom-NeoIPCMetadataJsonText -Json (Get-Content -LiteralPath $Difference -Raw) } else { $Difference }
    Compare-NeoIPCMetadataCore -Reference $ref -Difference $dif
}

function Test-NeoIPCMetadataRoundTrip {
    <#
    .SYNOPSIS
        Verify a metadata.json round-trips faithfully through the CSV directory.
    .DESCRIPTION
        Runs ConvertFrom-NeoIPCMetadataJson -> ConvertTo-NeoIPCMetadataJson and compares the rebuilt package
        against the original with Compare-NeoIPCMetadata. Returns the diff list; empty means a faithful
        round-trip (modulo the strip-list, deferred translations, and excluded/deferred types).
    .PARAMETER Path
        Path to the DHIS2 metadata.json export to verify.
    .PARAMETER WorkDirectory
        Optional directory for the intermediate CSVs (a temp directory is used if omitted). The intermediate
        directory is self-contained: emit derives and writes its sharing.yaml, which the read-back reads.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Path,
        [string]$WorkDirectory
    )
    $dir = if ($WorkDirectory) { $WorkDirectory } else { Join-Path ([System.IO.Path]::GetTempPath()) ('neoipc-rt-' + [System.IO.Path]::GetRandomFileName()) }
    ConvertFrom-NeoIPCMetadataJson -Path $Path -OutputDirectory $dir
    $rebuilt = ConvertFrom-NeoIPCMetadataJsonText -Json (ConvertTo-NeoIPCMetadataJson -Path $dir)
    $baseline = ConvertFrom-NeoIPCMetadataJsonText -Json (Get-Content -LiteralPath $Path -Raw)
    Compare-NeoIPCMetadataCore -Reference $baseline -Difference $rebuilt
}

function Merge-NeoIPCMetadataJson {
    <#
    .SYNOPSIS
        Build the canonical pipeline input by splicing selected types from a supplement export into a base export.
    .DESCRIPTION
        DHIS2 cannot export everything in one file: the full /api/metadata export omits program notification
        templates (ProgramNotificationTemplate is not a metadata-export type), while a program dependency
        export (/api/programs/{id}/metadata) includes them but drops analytics groups, attributes, and
        expression-only data elements. This merges them: the full export is the BASE, and only the named
        Types (default: programNotificationTemplates) are taken from the supplement. No DHIS2 API calls.
    .PARAMETER BasePath
        Path to the full metadata export JSON (the base — the most complete export).
    .PARAMETER SupplementPath
        Path to the supplement export JSON (e.g. the program dependency export carrying the templates).
    .PARAMETER Types
        Top-level type names to take from the supplement (default: programNotificationTemplates).
    .PARAMETER OutputPath
        Optional file to write the merged JSON to (UTF-8, no BOM); if omitted the JSON string is returned.
    .PARAMETER Compress
        Emit compact JSON instead of indented.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][string]$BasePath,
        [Parameter(Mandatory)][string]$SupplementPath,
        [string[]]$Types = @('programNotificationTemplates'),
        [string]$OutputPath,
        [switch]$Compress
    )
    if (-not (Test-Path -LiteralPath $BasePath)) { throw "Base metadata file not found: '$BasePath'." }
    if (-not (Test-Path -LiteralPath $SupplementPath)) { throw "Supplement metadata file not found: '$SupplementPath'." }
    $base = ConvertFrom-NeoIPCMetadataJsonText -Json (Get-Content -LiteralPath $BasePath -Raw)
    $supplement = ConvertFrom-NeoIPCMetadataJsonText -Json (Get-Content -LiteralPath $SupplementPath -Raw)
    $merged = Merge-NeoIPCMetadataPackage -Base $base -Supplement $supplement -Types $Types
    $json = $merged | ConvertTo-Json -Depth 100 -Compress:$Compress
    if ($OutputPath) {
        Write-NeoIPCTextFile -Path $OutputPath -Text $json
        return
    }
    $json
}

function Test-NeoIPCMetadataExpression {
    <#
    .SYNOPSIS
        Lint the DHIS2 expressions in a metadata package for the issue classes a parser does not catch.
    .DESCRIPTION
        Walks every expression-bearing field (program-rule conditions, program-rule-action data, program-
        indicator expression/filter, validation-rule left/right sides) and applies three NeoIPC-specific
        rules. Returns finding objects (Rule, Severity, ObjectType, ObjectId, ObjectName, Field, Message,
        Expression); an empty result means nothing at or above MinimumSeverity. No DHIS2 API calls.

        Rules (all parse and validate clean in DHIS2, which is why they are linted here):
          - MixedBooleanPrecedence (Warning): a parenthesized group mixes && and || directly; && binds
            tighter than ||, so the grouping may not be what was intended.
          - NegativeSentinelComparison (Warning): an == / != comparison against -1 — for a yes/no or
            categorical data item this is almost always a typo. A comparison of an item whose option set
            holds the code -1 (a "not tested" option, say), referred to by its program-rule variable or its
            data element, is none.
          - LegacyD2FunctionArgForm (Info): a name-argument d2-function (d2:hasValue/count/countIfValue/
            countIfZeroPos/lastEventDate) uses the #/A/C/V{...} reference form instead of the canonical
            quoted name; Update-NeoIPCMetadata -Canonicalize rewrites it.
    .PARAMETER Path
        Path to a DHIS2 metadata export JSON to lint.
    .PARAMETER Package
        An already-parsed metadata package (hashtable) to lint, instead of -Path.
    .PARAMETER MinimumSeverity
        Lowest severity to return: Info (all, incl. the style findings), Warning (default — the likely
        bugs), or Error.
    #>
    [CmdletBinding(DefaultParameterSetName = 'Path')]
    [OutputType([System.Collections.Generic.List[object]])]
    param(
        [Parameter(Mandatory, ParameterSetName = 'Path')][string]$Path,
        [Parameter(Mandatory, ParameterSetName = 'Package')]$Package,
        [ValidateSet('Info', 'Warning', 'Error')][string]$MinimumSeverity = 'Warning'
    )
    if ($PSCmdlet.ParameterSetName -eq 'Path') {
        if (-not (Test-Path -LiteralPath $Path)) { throw "Metadata file not found: '$Path'." }
        $pkg = ConvertFrom-NeoIPCMetadataJsonText -Json (Get-Content -LiteralPath $Path -Raw)
    }
    else { $pkg = $Package }
    # A PSCustomObject (e.g. ConvertFrom-Json WITHOUT -AsHashtable) silently yields $null for $pkg[$type], so
    # every collection would scan empty and the linter would report clean — fail loudly instead of mis-passing.
    if ($pkg -isnot [System.Collections.IDictionary]) {
        throw 'Package must be a dictionary/hashtable (parse the export with ConvertFrom-Json -AsHashtable).'
    }

    # The items whose option set holds the code -1, by data-element or attribute UID and by the name of each
    # program-rule variable that reads one: comparing them against -1 tests a real option.
    $ordinal = [System.StringComparer]::Ordinal
    $codeById = [System.Collections.Hashtable]::new($ordinal)
    foreach ($opt in @($pkg['options'])) { if ($opt -is [System.Collections.IDictionary]) { $codeById[[string]$opt['id']] = [string]$opt['code'] } }
    $setsWithNegativeOne = [System.Collections.Generic.HashSet[string]]::new($ordinal)
    foreach ($set in @($pkg['optionSets'])) {
        if ($set -is [System.Collections.IDictionary] -and @($set['options'] | ForEach-Object { if ($_ -is [System.Collections.IDictionary]) { $codeById[[string]$_['id']] } }) -ccontains '-1') {
            [void]$setsWithNegativeOne.Add([string]$set['id'])
        }
    }
    $negativeOneItem = [System.Collections.Generic.HashSet[string]]::new($ordinal)
    foreach ($itemType in 'dataElements', 'trackedEntityAttributes') {
        foreach ($item in @($pkg[$itemType])) {
            if ($item -is [System.Collections.IDictionary] -and $item['optionSet'] -is [System.Collections.IDictionary] -and $setsWithNegativeOne.Contains([string]$item['optionSet']['id'])) {
                [void]$negativeOneItem.Add([string]$item['id'])
            }
        }
    }
    $negativeOneVariable = [System.Collections.Generic.HashSet[string]]::new($ordinal)
    foreach ($v in @($pkg['programRuleVariables'])) {
        if ($v -isnot [System.Collections.IDictionary]) { continue }
        foreach ($ref in 'dataElement', 'trackedEntityAttribute') {
            if ($v[$ref] -is [System.Collections.IDictionary] -and $negativeOneItem.Contains([string]$v[$ref]['id'])) { [void]$negativeOneVariable.Add([string]$v['name']) }
        }
    }

    $rank = @{ Info = 0; Warning = 1; Error = 2 }
    $min = $rank[$MinimumSeverity]
    $findings = [System.Collections.Generic.List[object]]::new()
    foreach ($type in $script:NeoIPCMetadataExpressionFields.Keys) {
        foreach ($o in @($pkg[$type])) {
            if ($o -isnot [System.Collections.IDictionary]) { continue }
            $oid = [string]$o['id']
            $oname = [string]$o['name']
            foreach ($slot in (Get-NeoIPCMetadataExpressionSlot -Object $o -Type $type)) {
                foreach ($f in (Get-NeoIPCMetadataExpressionFinding -Expression $slot.Value -ObjectType $type -ObjectId $oid -ObjectName $oname -Field $slot.Path -NegativeOneVariable $negativeOneVariable -NegativeOneItem $negativeOneItem)) {
                    if ($rank[$f.Severity] -ge $min) { $findings.Add($f) }
                }
            }
        }
    }
    $byRule = $findings | Group-Object Rule | ForEach-Object { "$($_.Name)=$($_.Count)" }
    Write-Verbose ("Expression lint: {0} finding(s) at >= {1} ({2})." -f $findings.Count, $MinimumSeverity, ($byRule -join ', '))
    return $findings
}

function Update-NeoIPCMetadata {
    <#
    .SYNOPSIS
        Apply source transforms to a metadata package: canonicalize expressions and/or regenerate UIDs.
    .DESCRIPTION
        A deliberate, reviewable rewrite of the metadata source (distinct from the faithful round-trip). The
        input package is never mutated — a transformed copy is produced. No DHIS2 API calls.

        -Canonicalize rewrites the name-argument d2-functions (d2:hasValue/lastEventDate/count/countIfZeroPos/
        countIfValue) from the #/A/C/V{name} reference form to the quoted-name form ('name') — byte-for-byte
        the rewrite Tracker Capture's engine applies internally, making the source engine-version-independent.

        -RegenerateUids re-mints every owned object id (deterministically, salted by the old id) and rewrites
        every reference to it — structured {id} references AND expression-embedded UIDs (#{uid.uid}, I{uid}) —
        via one bounded-token pass. The org-unit family (non-closure deployment config), the excluded PII /
        server-generated types, the system default UIDs, and any reference to an object not present in the
        package all keep their UID. Useful for detaching a play/test package from the
        source instance's id space.

        At least one transform switch is required. By default the transformed package is emitted as JSON
        (returned, or written to OutputPath). With -PassThru the result object (Package + counts + UidMap) is
        returned instead.
    .PARAMETER Path
        Path to a DHIS2 metadata export JSON to transform.
    .PARAMETER Package
        An already-parsed metadata package (hashtable) to transform, instead of -Path.
    .PARAMETER Canonicalize
        Rewrite the name-argument d2-functions to the canonical quoted-name form.
    .PARAMETER RegenerateUids
        Re-mint every owned object id and rewrite all references consistently.
    .PARAMETER OutputPath
        Optional file to write the transformed JSON to (UTF-8, no BOM); if omitted the JSON string is
        returned (unless -PassThru is given).
    .PARAMETER Compress
        Emit compact JSON instead of indented.
    .PARAMETER PassThru
        Return the result object (Package + CanonicalizedSlots + RegeneratedUids + UidMap) instead of JSON.
    #>
    [CmdletBinding(DefaultParameterSetName = 'Path')]
    [OutputType([string], [hashtable])]
    param(
        [Parameter(Mandatory, ParameterSetName = 'Path')][string]$Path,
        [Parameter(Mandatory, ParameterSetName = 'Package')]$Package,
        [switch]$Canonicalize,
        [switch]$RegenerateUids,
        [string]$OutputPath,
        [switch]$Compress,
        [switch]$PassThru
    )
    if (-not ($Canonicalize -or $RegenerateUids)) { throw 'Specify at least one transform: -Canonicalize and/or -RegenerateUids.' }
    if ($PSCmdlet.ParameterSetName -eq 'Path') {
        if (-not (Test-Path -LiteralPath $Path)) { throw "Metadata file not found: '$Path'." }
        $pkg = ConvertFrom-NeoIPCMetadataJsonText -Json (Get-Content -LiteralPath $Path -Raw)
    }
    else { $pkg = $Package }

    $result = Update-NeoIPCMetadataPackage -Package $pkg -Canonicalize:$Canonicalize -RegenerateUids:$RegenerateUids
    Write-Verbose ("Metadata transform: canonicalized {0} expression slot(s), regenerated {1} UID(s)." -f $result.CanonicalizedSlots, $result.RegeneratedUids)

    if ($OutputPath) {
        $json = $result.Package | ConvertTo-Json -Depth 100 -Compress:$Compress
        Write-NeoIPCTextFile -Path $OutputPath -Text $json
        if ($PassThru) { return $result }
        return
    }
    if ($PassThru) { return $result }
    $result.Package | ConvertTo-Json -Depth 100 -Compress:$Compress
}

function Select-NeoIPCMetadataClosure {
    <#
    .SYNOPSIS
        Prune a DHIS2 metadata export to the dependency closure of the NEOIPC_CORE program.
    .DESCRIPTION
        Computes the transitive closure of everything a seed program needs and drops the rest — the
        deterministic, Node-free replacement for DHIS2's own dependency export (which silently drops
        expression-embedded references because it never parses expression text). The closure follows
        structured {id} references at any depth, bare-string UID references (e.g. a SEND_MESSAGE action's
        templateUid), reverse-by-program / -stage edges (program rules / variables / indicators that point
        AT the program), and a grammar-complete expression-UID safety net that proves no expression-embedded
        reference was dropped. It also recovers NeoIPC metadata the program does not reference: grouping
        objects whose members intersect the closure (ATC / AWaRe option groups, data-element groups) and the
        deployment-authored custom attributes. Two classes are never followed: the excluded PII / server-generated
        types (users, category option combos) and the non-closure org-unit family (org units, org-unit groups /
        group-sets, levels) — deployment config the program references only by code, converted and round-tripped
        elsewhere but never pulled into the program package. No DHIS2 API calls.

        By default the pruned package is emitted as JSON (returned, or written to OutputPath). The closure
        diagnostics are always written to the verbose / warning streams and, with -PassThru, returned as an
        object: ExpressionMisses (expression references the structured walk missed — the DHIS2-export bug,
        expected 0 for NeoIPC; recovered by the safety net), ExpressionUnresolved (expression references to
        non-indexed targets — overlays / unmapped types), and DanglingStringRefs (bare-string UID references
        such as a templateUid with no matching object in the package).
    .PARAMETER Path
        Path to the DHIS2 metadata export JSON to prune (e.g. the Merge-NeoIPCMetadataJson output).
    .PARAMETER Package
        An already-parsed metadata package (ordered hashtable) to prune, instead of -Path.
    .PARAMETER SeedType
        Top-level type of the seed object (default: programs).
    .PARAMETER SeedCode
        Code of the seed object within SeedType (default: NEOIPC_CORE).
    .PARAMETER OutputPath
        Optional file to write the pruned JSON to (UTF-8, no BOM); if omitted the JSON string is returned
        (unless -PassThru is given).
    .PARAMETER Compress
        Emit compact JSON instead of indented.
    .PARAMETER PassThru
        Return the closure result object (Package + diagnostics) instead of the pruned JSON.
    #>
    [CmdletBinding(DefaultParameterSetName = 'Path')]
    [OutputType([string], [hashtable])]
    param(
        [Parameter(Mandatory, ParameterSetName = 'Path')][string]$Path,
        [Parameter(Mandatory, ParameterSetName = 'Package')]$Package,
        [string]$SeedType = 'programs',
        [string]$SeedCode = 'NEOIPC_CORE',
        [string]$OutputPath,
        [switch]$Compress,
        [switch]$PassThru
    )
    if ($PSCmdlet.ParameterSetName -eq 'Path') {
        if (-not (Test-Path -LiteralPath $Path)) { throw "Metadata file not found: '$Path'." }
        $pkg = ConvertFrom-NeoIPCMetadataJsonText -Json (Get-Content -LiteralPath $Path -Raw)
    }
    else { $pkg = $Package }

    $result = Get-NeoIPCMetadataClosure -Package $pkg -SeedType $SeedType -SeedCode $SeedCode

    Write-Verbose ("Closure seeded at {0} ({1}/{2}): indexed {3}, included {4}." -f $result.SeedId, $SeedType, $SeedCode, $result.IndexedCount, $result.IncludedCount)
    foreach ($m in $result.ExpressionMisses) {
        Write-Warning ("Expression reference recovered by the safety net (the structured walk missed it): {0} [{1}] -> {2}, first seen on {3}." -f $m.Uid, $m.Form, $m.TargetType, $m.FirstSeenOn)
    }
    foreach ($d in $result.DanglingStringRefs) {
        Write-Warning ("Dangling {0} reference {1} (on {2} {3}) has no target in the package." -f $d.Field, $d.Uid, $d.FromType, $d.FromId)
    }
    foreach ($s in $result.StructuredUnresolved) {
        Write-Warning ("Structured reference {0} (on {1} {2}) targets a present type that is neither mapped, excluded, nor deferred — dropped. Map that type if NeoIPC adopts it." -f $s.Uid, $s.FromType, $s.FromId)
    }
    if (@($result.ExpressionUnresolved).Count -gt 0) {
        Write-Verbose ("{0} expression reference(s) resolve to non-indexed targets (excluded / non-closure / unmapped types): {1}" -f @($result.ExpressionUnresolved).Count, ((@($result.ExpressionUnresolved) | ForEach-Object { $_.Uid }) -join ', '))
    }

    if ($OutputPath) {
        $json = $result.Package | ConvertTo-Json -Depth 100 -Compress:$Compress
        Write-NeoIPCTextFile -Path $OutputPath -Text $json
        if ($PassThru) { return $result }
        return
    }
    if ($PassThru) { return $result }
    $result.Package | ConvertTo-Json -Depth 100 -Compress:$Compress
}

function New-NeoIPCMetadataPackage {
    <#
    .SYNOPSIS
        Assemble an importable DHIS2 metadata package from the canonical metadata directory — export-free.
    .DESCRIPTION
        The production / play package build, sourced from the `metadata/` directory and, for its translations, the
        gettext catalogues of `po/` (no seed export; push with idScheme=UID):
          1. Reads the config + the materialized matrix families (per-slot DEs / PRVs / rules / actions) from
             `common/` (Read-NeoIPCMetadataDirectoryPackage), and drops the excluded authored types (the org-unit
             scaffold, users) — those are read separately from the overlay.
          2. Splices in the still-generated OPTION-DOMAIN families — the NEOIPC_PATHOGENS option set + options
             (from the infectious-agent YAML + the UID sidecar) and the NEOIPC_ANTIMICROBIAL_SUBSTANCES option
             set / options / option groups / group-sets (from the antibiotics curation CSVs) — via
             Add-NeoIPCGeneratedOptionMetadata. -SkipGeneration omits this (config + matrix only).
          3. Reads the org units, users, and group memberships from the selected overlay — `common` scaffold +
             the variant (play, or a production OverlayPath) — preserving the committed UIDs, and stitches them
             in group-side, collision-checking every authored UID (Join-NeoIPCMetadataPackage). production with
             no overlay carries none (the WHO install-base convention: config + groups/roles, no org units/users).
          4. Adds the translations of the package's languages, those that package-languages.yml in MetadataDirectory
             lists or -Language names, from their gettext catalogues in PoDirectory: metadata.<language>.po for the
             directory's own objects, antibiotics.<language>.po and infectious_agents.<language>.po for the option
             domains. They are written under the DHIS2 locale the list gives the language. A language that is not
             listed stays out, whatever its catalogues hold. Two kinds of name have no catalogue and stay English:
             those of the two generated option sets, which only administrators see, and those of the overlay's org
             units.
          5. Checks these translations, and warns of what it finds; with -RequireCompleteTranslation it stops instead:
             a. a text without a finished translation, one that is absent, empty, in need of editing, or made for
                another English text, which stays English; the finding counts these texts and names the first of each
                catalogue;
             b. two options of one option set that show the same name in a language, of which Tracker Capture would
                store one for the other.
             A listed language of which a catalogue is missing always stops the build.
        By default the assembled package is emitted as JSON (returned, or written to OutputPath). No DHIS2 API calls,
        and no dependency on the seed metadata.json.
    .PARAMETER MetadataDirectory
        The canonical metadata directory root (contains common/ and play/). Config + matrix families are read from
        common/; the org-unit / user overlay from common/ + (play/ under -Play, or the production -OverlayPath).
    .PARAMETER OverlayPath
        production only: an out-of-band directory of real org units / users / memberships (same layout as play/).
        Omit for the install base (no org units / users). Not valid with -Play.
    .PARAMETER Play
        Build the play variant: the production base plus the committed synthetic test org units / users under
        play/. Mutually exclusive with -OverlayPath; production (no -Play) is the default.
    .PARAMETER Password
        Login password for every authored user. Defaults to a clearly-test value that passes DHIS2's import
        password policy (the bare demo password 'district' is rejected — E4005 — for imported users).
    .PARAMETER SkipGeneration
        Skip the option-domain generation step, emitting config + the materialized matrix families exactly as the
        directory carries them — for tests / partial directories. The canonical build leaves this off.
    .PARAMETER Language
        The languages whose translations the package carries, in place of those that package-languages.yml lists: a
        table of each language, spelled as its catalogues spell it, and the DHIS2 locale to write its translations
        under, such as @{ de = 'de'; uk = 'uk_UA' }. An empty table gives an English package.
    .PARAMETER PoDirectory
        The directory of the languages' gettext catalogues. Defaults to the repository's po/ directory.
    .PARAMETER RequireCompleteTranslation
        Stop, instead of warning, when a language of the package is not finished or gives two options of one option set
        the same name. A release is built with it.
    .PARAMETER OutputPath
        Optional file to write the package JSON to (UTF-8, no BOM); if omitted the JSON string is returned
        (unless -PassThru).
    .PARAMETER Compress
        Emit compact JSON instead of indented.
    .PARAMETER PassThru
        Return the result object (Package + OrgUnitCount + UserCount) instead of JSON.
    .PARAMETER Manifest
        Optional package manifest (a dictionary), emitted as a top-level `package` key — placed first for readability
        (the WHO dhis2-package-exporter key-sorts its output, so first-position is a local choice; the manifest's
        FIELD names follow the WHO convention). Import-safe: DHIS2's JSON metadata import tree-walks the top-level
        keys and skips any whose plural name matches no metadata schema (DefaultRenderService.fromMetadata), so an
        unrecognized `package` key is dropped, not rejected (the disabled FAIL_ON_UNKNOWN_PROPERTIES on the shared
        jsonMapper additionally tolerates unknown per-object fields). The Metadata Package Installer reads it.
        The manifest's contents (code / type / version / DHIS2Version / ...) are the caller's policy, not built here.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingPlainTextForPassword', 'Password',
        Justification = 'Forwards the synthetic play accounts'' known, clearly-test password to the authoring compiler — not a real secret.')]
    [CmdletBinding(DefaultParameterSetName = 'Production')]
    [OutputType([string], [hashtable])]
    param(
        [Parameter(Mandatory)][string]$MetadataDirectory,
        [Parameter(ParameterSetName = 'Production')][string]$OverlayPath,
        [Parameter(Mandatory, ParameterSetName = 'Play')][switch]$Play,
        [string]$Password = 'NeoIPC-Play1',
        [switch]$SkipGeneration,
        [ValidateNotNull()][System.Collections.IDictionary]$Language,
        [string]$PoDirectory = (Join-Path $PSScriptRoot '..' '..' '..' '..' 'po'),
        [switch]$RequireCompleteTranslation,
        [System.Collections.IDictionary]$Manifest,
        [string]$OutputPath,
        [switch]$Compress,
        [switch]$PassThru
    )
    if (-not (Test-Path -LiteralPath $MetadataDirectory)) { throw "Metadata directory not found: '$MetadataDirectory'." }
    $commonDir = Join-Path $MetadataDirectory 'common'
    if (-not (Test-Path -LiteralPath $commonDir)) { throw "Common metadata directory not found: '$commonDir'." }
    $languages = if ($PSBoundParameters.ContainsKey('Language')) { ConvertTo-NeoIPCMetadataPackageLanguage -Language $Language -Source '-Language' }
    else { Read-NeoIPCMetadataPackageLanguage -MetadataDirectory $MetadataDirectory }
    if ($languages.Count -gt 0) { Assert-NeoIPCMetadataPackageCatalogue -Language @($languages.Keys) -PoDirectory $PoDirectory }
    # The org-unit / user overlay: -Play -> the committed synthetic test hierarchy under play/; production with
    # -OverlayPath -> an out-of-band real-data overlay; production with no overlay -> none (the install base is
    # config + groups/roles + generated families, no org-unit instances and no users — the WHO package convention).
    $variantDir = if ($Play) { Join-Path $MetadataDirectory 'play' }
    elseif ($OverlayPath) { $OverlayPath }
    else { $null }
    if ($variantDir -and -not (Test-Path -LiteralPath $variantDir)) { throw "Overlay directory not found: '$variantDir'." }

    # Config + the materialized matrix families come from the directory ALONE — no export. Drop the excluded
    # authored types (the org-unit scaffold, users): they are read separately below from the selected overlay.
    # (A miswritten retired rule is refused inside Read-NeoIPCMetadataDirectoryPackage, before the package
    #  reaches any consumer.)
    $config = Read-NeoIPCMetadataDirectoryPackage -Path $commonDir
    foreach ($t in $script:NeoIPCMetadataExcludedTypes) { if ($config.Contains($t)) { $config.Remove($t) } }

    # userRole CODE -> real UID, from the directory config (for the authored user role assignments), plus DHIS2's own
    # first-start Superuser role, which the package does not define and which an authored user names by its code.
    # Codes and UIDs are case-exact in DHIS2, so the map and the comparisons distinguish case. Two directory roles
    # under one code are refused when their ids differ or either is blank, since an assignment naming the code could
    # mean either; two under one name are refused the same way, since the instance's unique constraint on the role
    # name, case-sensitive on PostgreSQL (UserRole.hbm.xml:18), would refuse the second only on import, mid-deployment.
    $roleUid = [System.Collections.Hashtable]::new([System.StringComparer]::Ordinal)
    $roleUid['Superuser'] = $script:NeoIPCDhis2SuperuserRoleUid
    $roleIdByName = [System.Collections.Hashtable]::new([System.StringComparer]::Ordinal)
    foreach ($r in @($config['userRoles'])) {
        if ($r -isnot [System.Collections.IDictionary]) { continue }
        if ([string]$r['id'] -ceq $script:NeoIPCDhis2SuperuserRoleUid -or [string]$r['code'] -ceq 'Superuser') {
            throw "The directory defines DHIS2's first-start Superuser role ('$($r['id'])'); the package leaves that role to DHIS2."
        }
        $rId = [string]$r['id']
        if ($r['name']) {
            $rName = [string]$r['name']
            if ($roleIdByName.ContainsKey($rName) -and (([string]$roleIdByName[$rName] -cne $rId) -or -not $rId)) {
                throw "Two user roles in the metadata directory are named '$rName' and '$rName' (roles '$($roleIdByName[$rName])' and '$rId'); DHIS2 refuses a second role of one name."
            }
            $roleIdByName[$rName] = $rId
        }
        if ($r['code']) {
            $rCode = [string]$r['code']
            if ($roleUid.ContainsKey($rCode) -and (([string]$roleUid[$rCode] -cne $rId) -or -not $rId)) {
                throw "Two user roles in the metadata directory carry the code '$rCode' (roles '$($roleUid[$rCode])' and '$rId'); the role assignment cannot tell them apart."
            }
            $roleUid[$rCode] = $rId
        }
    }

    # Splice in the still-generated OPTION-DOMAIN (pathogen options from the YAML + UID sidecar; antibiotic option
    # set / options / groups / group-sets from the curation CSVs) — export-free. The matrix families are already
    # materialized in the directory config. -SkipGeneration emits config + matrix only (tests / partial directories).
    if (-not $SkipGeneration) { $config = Add-NeoIPCGeneratedOptionMetadata -Config $config -PoDirectory $PoDirectory -Language $languages }

    # Authored org units / users + memberships from the selected overlay (common scaffold + variant). With no
    # overlay (the production install base) there are none.
    if ($variantDir) {
        $orgUnits = Read-NeoIPCAuthoredOrgUnit -Path @((Join-Path $commonDir 'organisationUnits.csv'), (Join-Path $variantDir 'organisationUnits.csv'))
        # Ordinal: keyed by org-unit CODE, case-exact in object identity (typedEquals,
        # BaseIdentifiableObject.java:547-548).
        $ouUid = [System.Collections.Hashtable]::new([System.StringComparer]::Ordinal)
        foreach ($o in $orgUnits) { $ouUid[[string]$o['code']] = [string]$o['id'] }
        $userArgs = @{
            UserPath              = (Join-Path $variantDir 'users.csv')
            RoleAssignmentPath    = (Join-Path $variantDir 'userRoleAssignments.csv')
            OrgUnitAssignmentPath = (Join-Path $variantDir 'userOrgUnitAssignments.csv')
            RoleUid               = $roleUid
            OrgUnitUid            = $ouUid
            Password              = $Password
        }
        $users = ConvertFrom-NeoIPCAuthoredUserCsv @userArgs
        $ougPaths = @(@((Join-Path $commonDir 'organisationUnitGroupMemberships.csv'), (Join-Path $variantDir 'organisationUnitGroupMemberships.csv')) | Where-Object { Test-Path -LiteralPath $_ })
        $ougMembership = ConvertFrom-NeoIPCAuthoredOrgUnitGroupMembership -OrgUnit $orgUnits -MembershipPath $ougPaths
        $ugPath = Join-Path $variantDir 'userGroupMemberships.csv'
        # Ordinal empty fallbacks matching the compilers' maps: every membership map entering the assembly
        # is keyed case-exactly, whether populated or empty.
        $ugMembership = if (Test-Path -LiteralPath $ugPath) { ConvertFrom-NeoIPCAuthoredUserGroupMembership -MembershipPath $ugPath -User $users } else { [System.Collections.Specialized.OrderedDictionary]::new([System.StringComparer]::Ordinal) }
    }
    else {
        $orgUnits = @(); $users = @(); $ougMembership = [System.Collections.Specialized.OrderedDictionary]::new([System.StringComparer]::Ordinal); $ugMembership = [System.Collections.Specialized.OrderedDictionary]::new([System.StringComparer]::Ordinal)
    }

    $package = Join-NeoIPCMetadataPackage -Config $config -OrgUnit $orgUnits -User $users -OrgUnitGroupMembership $ougMembership -UserGroupMembership $ugMembership

    if ($languages.Count -gt 0) {
        # The option domains took their translations when they were generated; the directory's own objects take theirs
        # here. What is unfinished is judged on the texts the package shows, not on the catalogues' templates, so that a
        # text the templates have not taken in yet counts too.
        [object[]]$units = @(Get-NeoIPCMetadataTranslationUnit -Package $package | ForEach-Object { $_ })
        [string[]]$antibioticTexts = @(if (-not $SkipGeneration) { Get-NeoIPCAntibioticTranslationString -ExcludeListElement | ForEach-Object { $_ } })
        [string[]]$agentTexts = @(if (-not $SkipGeneration) { Get-NeoIPCInfectiousAgentTranslationString })
        $unfinished = @(Get-NeoIPCUnfinishedPackageTranslation -Language @($languages.Keys) -PoDirectory $PoDirectory -Unit $units -AntibioticText $antibioticTexts -AgentText $agentTexts)

        # Each catalogue is read by the language's own name, not chosen by Import-NeoIPCMetadataTranslation, whose -Locale
        # ignores case and would take a metadata.DE.po along where a file system holds one beside metadata.de.po.
        $catalogues = [System.Collections.Hashtable]::new([System.StringComparer]::Ordinal)
        foreach ($code in $languages.Keys) { $catalogues[$languages[$code]] = Read-NeoIPCMetadataPoText -Text (Get-Content -LiteralPath (Join-Path $PoDirectory "metadata.$code.po") -Raw) }
        $package = Add-NeoIPCMetadataTranslationToPackage -Package $package -PoByLocale $catalogues

        # Judged on the finished package, since a missing translation shows the English name, which can be another's too.
        $shared = @(Get-NeoIPCSharedOptionName -Package $package -Language $languages)
        $problems = @(
            if ($unfinished.Count -gt 0) {
                $total = $units.Count + $antibioticTexts.Count + $agentTexts.Count
                "The metadata package lists a language that is not finished. $(if ($RequireCompleteTranslation) { 'Finish these translations, those of the catalogues metadata and infectious_agents on Weblate and those of antibiotics in this repository, or take the language off metadata/package-languages.yml.' } else { 'These texts stay English.' })`n$(Format-NeoIPCUnfinishedPackageTranslation -Finding $unfinished -Total $total)"
            }
            if ($shared.Count -gt 0) {
                $listed = $shared | ForEach-Object { "$($_.Language): $($_.OptionSet) shows '$($_.Name)' for $($_.Code -join ' and ')" }
                "In the metadata package, two options of one option set show the same name in a language. Tracker Capture finds an option by the name it shows and would store one for the other. Give each a name of its own.`n$($listed -join "`n")"
            }
        )
        if ($RequireCompleteTranslation -and $problems.Count -gt 0) { throw ($problems -join "`n") }
        $problems | ForEach-Object { Write-Warning $_ }
    }

    if ($Manifest) {
        # Emit the manifest as the top-level `package` key, placed first for readability (the WHO exporter key-sorts,
        # so first-position is a local choice; the field NAMES follow WHO). Import-safe: DHIS2's JSON metadata import
        # skips any top-level key whose plural name matches no schema (DefaultRenderService.fromMetadata), so `package`
        # is dropped, not rejected. The manifest's contents are the caller's policy.
        $withManifest = [ordered]@{ package = $Manifest }
        foreach ($k in @($package.Keys)) { $withManifest[$k] = $package[$k] }
        $package = $withManifest
    }
    $variantLabel = if ($Play) { 'play' } elseif ($OverlayPath) { 'production+overlay' } else { 'production' }
    Write-Verbose ("Assembled '{0}' package: {1} org units, {2} users, {3} top-level types." -f $variantLabel, @($orgUnits).Count, @($users).Count, @($package.Keys).Count)

    if ($PassThru) { return @{ Package = $package; OrgUnitCount = @($orgUnits).Count; UserCount = @($users).Count } }
    $json = $package | ConvertTo-Json -Depth 100 -Compress:$Compress
    if ($OutputPath) {
        Write-NeoIPCTextFile -Path $OutputPath -Text $json
        return
    }
    $json
}

function Import-NeoIPCMetadata {
    <#
    .SYNOPSIS
        POST a metadata package to a DHIS2 instance's /api/metadata, returning the import summary.
    .DESCRIPTION
        One POST of a metadata package to /api/metadata, returning a normalized summary of the import report. With
        -DryRun the server only validates (importMode=VALIDATE) and commits nothing. References resolve by UID (the
        package is UID-keyed), so no idScheme override is needed.

        This is a single, plain import: it replaces every object it is given with the package's version, so it
        clears what belongs to the instance (org-unit assignments, memberships, translations the package lacks), and
        a set created in the same request can lose its option groups. To bring an instance to a package, use
        Deploy-NeoIPCMetadata, which writes only what differs, keeps what belongs to the instance, orders the
        requests the way DHIS2 needs, and verifies the result. Deploy-NeoIPCMetadata sends each of its metadata
        imports through this cmdlet.

        It DRIVES a DHIS2 instance. A real (non-DryRun) import is high-impact and prompts for confirmation by
        default; pass -Confirm:$false to run unattended (a dry-run does not prompt). Auth comes from a
        Resolve-NeoIPCAuth hashtable; for the local http stack pass -Scheme http -Hostname localhost -Port 8080 and a
        Basic-auth hashtable.

        The summary object carries DryRun, HttpStatusCode (transport), Status (OK / WARNING / ERROR), the create/
        update/delete/ignore/total counts, the per-type reports, ErrorMessage (the top-level WebMessage
        message when the body carries no structured report — e.g. a Hibernate persistence error, or the HTTP 400
        "Checksum validation failed" with which DHIS2 2.41 and later refuse a token 2.40 issued, which ErrorMessage
        follows with what to do about the token), and Raw (the full parsed response) for callers that need the
        conflict detail.
        A non-OK status is reported, not thrown: the caller decides how to react (Deploy-NeoIPCMetadata fails on any
        status but OK). The body is read whatever the transport code, because DHIS2 answers an import with conflicts
        HTTP 409 while still returning the full report.
    .PARAMETER Path
        Path to a metadata package JSON file to import.
    .PARAMETER Json
        A metadata package JSON string to import, instead of -Path (e.g. the New-NeoIPCMetadataPackage return).
    .PARAMETER Auth
        Auth hashtable from Resolve-NeoIPCAuth (Token or Basic).
    .PARAMETER Hostname
        The DHIS2 host. Mandatory, with no default, so an import always names its target.
    .PARAMETER Scheme
        http or https. Default https.
    .PARAMETER Port
        DHIS2 port. Default none (the scheme's).
    .PARAMETER ImportStrategy
        DHIS2 importStrategy: CREATE_AND_UPDATE (default), CREATE, UPDATE, or DELETE.
    .PARAMETER AtomicMode
        DHIS2 atomicMode: ALL (default — all-or-nothing) or NONE (import what is valid, report the rest).
    .PARAMETER DryRun
        Validate only (importMode=VALIDATE); the server commits nothing.
    .PARAMETER WhatIf
        Shows the request it would send — a validation for a -DryRun, the import strategy otherwise — and sends
        nothing.
    .PARAMETER Confirm
        Asks before a real import, whose impact is High: -Confirm:$false runs it unattended. A -DryRun changes
        nothing server-side and does not ask unless -Confirm asks for one.
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High', DefaultParameterSetName = 'Path')]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory, ParameterSetName = 'Path')][string]$Path,
        [Parameter(Mandatory, ParameterSetName = 'Json')][string]$Json,
        [Parameter(Mandatory)][hashtable]$Auth,
        [Parameter(Mandatory)][string]$Hostname,
        [string]$Scheme = 'https',
        [Nullable[int]]$Port = $null,
        [ValidateSet('CREATE_AND_UPDATE', 'CREATE', 'UPDATE', 'DELETE')][string]$ImportStrategy = 'CREATE_AND_UPDATE',
        [ValidateSet('ALL', 'NONE')][string]$AtomicMode = 'ALL',
        [switch]$DryRun
    )
    # Resolved here, so that the confirmation names the host the import goes to, and a blank host stops the cmdlet before
    # it asks anything.
    try { $Hostname = Resolve-NeoIPCDhis2Hostname -Hostname $Hostname }
    catch { $PSCmdlet.ThrowTerminatingError($_) }
    if ($PSCmdlet.ParameterSetName -eq 'Path') {
        # A terminating error, not a throw: a plain throw stops only its own statement, so this command reads on
        # past it (observed on PowerShell 7.7), and a ThrowTerminatingError instead ends this command at the
        # guard — a -ErrorAction SilentlyContinue caller drops even the terminating error for itself, but by then
        # no read has started. The resolver anchors a relative path at PowerShell's current location, which the
        # .NET read below needs as an absolute path, and refuses a path on a drive of another provider. A
        # caller's SilentlyContinue can drop that refusal, so the guard below rechecks the name: the resolver
        # never hands on a refused path, and an unset $packagePath fails the guard before the read.
        $packagePath = $null
        $packagePath = Resolve-NeoIPCFileSystemPath -Path $Path -Noun 'metadata package'
        if (-not $packagePath -or -not (Test-Path -LiteralPath $packagePath)) {
            $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new(
                [System.IO.FileNotFoundException]::new("Metadata package not found: '$Path'."),
                'NeoIPCMetadataPackageNotFound', 'ObjectNotFound', $Path))
        }
        try { $payload = [System.IO.File]::ReadAllText($packagePath) }
        catch {
            # ReadAllText on a directory or an unreadable file raises a statement-terminating error that, uncaught under
            # SilentlyContinue, ends only this assignment and lets an empty body reach the POST. The catch makes it one
            # terminating error here, so the call ends before it sends anything.
            $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new(
                [System.IO.FileLoadException]::new("Metadata package could not be read: '$Path'."),
                'NeoIPCMetadataPackageUnreadable', 'ReadError', $Path))
        }
    }
    else { $payload = $Json }

    $query = [ordered]@{
        importStrategy = $ImportStrategy
        atomicMode     = $AtomicMode
        importMode     = if ($DryRun) { 'VALIDATE' } else { 'COMMIT' }
    }

    $postArgs = @{
        Auth            = $Auth
        Path            = 'api/metadata'
        Body            = $payload
        QueryParameters = $query
    }
    if ($Scheme) { $postArgs.Scheme = $Scheme }
    if ($Hostname) { $postArgs.Hostname = $Hostname }
    if ($null -ne $Port) { $postArgs.Port = $Port }

    $portSuffix = if ($null -ne $Port) { ":$Port" } else { '' }
    $target = "${Scheme}://${Hostname}${portSuffix}/api/metadata"
    $action = if ($DryRun) { 'Validate metadata import (dry-run)' } else { "Import metadata ($ImportStrategy)" }
    # A real COMMIT can create/update/delete metadata on a live instance, so it confirms by default
    # (ConfirmImpact=High). A -DryRun only validates (importMode=VALIDATE) and changes nothing server-side, so it
    # shouldn't nag — drop its confirmation unless the caller asked for one explicitly. -WhatIf still applies.
    if ($DryRun -and -not $PSBoundParameters.ContainsKey('Confirm')) { $ConfirmPreference = 'None' }
    # Ask for confirmation. A host that cannot present the question — one run with -NonInteractive or with its input
    # closed, as CI or a scheduled task often is — raises a statement-terminating MethodInvocationException; uncaught it
    # ends only this ShouldProcess statement and the call falls through to the POST below, but the catch carries it to one
    # clean terminating error here, whether or not the caller set -ErrorAction Stop. -WhatIf and a No answer return $false
    # and write nothing; -Confirm:$false answers Yes and writes.
    $confirmed = $true
    try {
        $confirmed = $PSCmdlet.ShouldProcess($target, $action)
    }
    catch {
        $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new(
            [System.InvalidOperationException]::new("PowerShell could not ask to confirm `"$action`" on $target, so nothing was written: give -Confirm:`$false to write without asking.", $_.Exception),
            'NeoIPCConfirmationUnavailable', 'InvalidOperation', $target))
    }
    if (-not $confirmed) { return }

    # Own confirmation done above; suppress the inner helper's ShouldProcess.
    $response = Invoke-NeoIPCDhis2Post @postArgs -Confirm:$false

    # DHIS2 returns the ImportReport either wrapped in a WebMessage (.response) or plain, depending on API version.
    $body = $response.Body
    $hasResponse = $body -and ($body.PSObject.Properties.Name -contains 'response') -and $body.response
    $report = if ($hasResponse) { $body.response } else { $body }
    $stats = if ($report -and ($report.PSObject.Properties.Name -contains 'stats')) { $report.stats } else { $null }
    $status = if ($report -and ($report.PSObject.Properties.Name -contains 'status')) { $report.status }
    elseif ($body -and ($body.PSObject.Properties.Name -contains 'status')) { $body.status } else { $null }

    # When the import fails at the persistence layer (e.g. a Hibernate not-null/transient flush error),
    # DHIS2 returns a bare WebMessage with a top-level `message` and NO `.response`/typeReports node — so
    # the structured-report fields above are all null and the real cause hides in `message`. Surface it so
    # callers and logs name the actual fault instead of an opaque "status ERROR (HTTP 409)".
    $errorMessage = if (-not $hasResponse -and $body) {
        $m = if ($body.PSObject.Properties.Name -contains 'message') { $body.message } else { $null }
        $dm = if ($body.PSObject.Properties.Name -contains 'devMessage') { $body.devMessage } else { $null }
        (@($m, $dm) | Where-Object { $_ }) -join ' / '
    }
    else { $null }
    # The POST is the only request, so DHIS2's refusal of the token's checksum arrives here rather than in a GET's error.
    $hint = Get-NeoIPCDhis2TokenHint -StatusCode ([int]$response.StatusCode) -Message $errorMessage -Auth $Auth
    if ($hint) { $errorMessage = "$($errorMessage.TrimEnd('.')). $hint" }

    Write-Verbose ("metadata import ({0}): HTTP {1}, status {2}{3}{4}." -f `
        ($(if ($DryRun) { 'dry-run' } else { 'commit' })), $response.StatusCode, $status,
        $(if ($stats) { ", created=$($stats.created) updated=$($stats.updated) ignored=$($stats.ignored) total=$($stats.total)" } else { '' }),
        $(if ($errorMessage) { " — $errorMessage" } else { '' }))

    [pscustomobject]@{
        DryRun         = [bool]$DryRun
        HttpStatusCode = $response.StatusCode
        Status         = $status
        Created        = if ($stats) { $stats.created } else { $null }
        Updated        = if ($stats) { $stats.updated } else { $null }
        Deleted        = if ($stats) { $stats.deleted } else { $null }
        Ignored        = if ($stats) { $stats.ignored } else { $null }
        Total          = if ($stats) { $stats.total } else { $null }
        TypeReports    = if ($report -and ($report.PSObject.Properties.Name -contains 'typeReports')) { $report.typeReports } else { $null }
        ErrorMessage   = $errorMessage
        Raw            = $body
    }
}

function Export-NeoIPCMetadataTranslation {
    <#
    .SYNOPSIS
        Extract a metadata package's translatable strings to the gettext source template metadata.pot.
    .DESCRIPTION
        Walks every translatable property of every object (name / shortName / description / formName /
        subjectTemplate / ...; the DHIS2 ObjectTranslation tokens verified against refs/dhis2-core) and writes the
        English source template beside the reports' documentation / glossary PO. Each entry has
        msgctxt = <type>/<key>/<TOKEN> (key = optionSetCode/optionCode for options, else code — code-stable across
        UID regeneration and matching the legacy per-locale CSV sidecars — else the object UID for the types that
        carry no code (program rule actions and the placeholder validation rule), whose msgctxt is therefore NOT
        regeneration-stable), msgid = the English base value, an empty msgstr, and its Weblate priority:NNN flag.
        A source-string flag belongs on the source string alone: Weblate reads it from the template, which it
        treats as this bilingual component's source translation, and strips it when writing each language.

        Only the template is written. Every per-language catalogue is Weblate's, and Weblate is its only writer —
        it brings each one up to a changed template through its own msgmerge add-on, and creates the catalogue for
        a newly added language from this template. A second writer on those files conflicts every language of the
        catalogue at once, because both sides rewrite adjacent header lines in one hunk git cannot auto-merge.
        Import-NeoIPCMetadataTranslation reads them back onto a package. The two domain-authored option sets
        (NEOIPC_PATHOGENS, NEOIPC_ANTIMICROBIAL_SUBSTANCES) are excluded here as everywhere — their translations
        belong with the option generation from the canonical YAML / antibiotics CSV. Program rules and program rule
        variables are left out as well, with the actions that assign a value to a variable: only administrators see
        these names and descriptions, and with a translated variable name Capture and Tracker Capture evaluate the
        rules that use the variable wrongly. No DHIS2 API calls.
    .PARAMETER Path
        Path to a DHIS2 metadata export JSON to extract from.
    .PARAMETER Package
        An already-parsed metadata package (hashtable) to extract from, instead of -Path.
    .PARAMETER PoDirectory
        Directory for metadata.pot (created if absent).
    .PARAMETER Validate
        Run `msgfmt -c` on the generated template (best-effort; via WSL on Windows; skipped if gettext is unavailable).
    .PARAMETER WhatIf
        Shows the PO directory it would create and the metadata.pot it would write, and does neither; the string
        extraction and the keep-the-old-date comparison still run through.
    .PARAMETER Confirm
        Asks before each write: -Confirm asks every time, -Confirm:$false answers for the writes. Without either
        the command does not ask, as its confirm impact is Medium.
    #>
    [CmdletBinding(SupportsShouldProcess, DefaultParameterSetName = 'Path')]
    param(
        [Parameter(Mandatory, ParameterSetName = 'Path')][string]$Path,
        [Parameter(Mandatory, ParameterSetName = 'Package')]$Package,
        [Parameter(Mandatory)][string]$PoDirectory,
        [switch]$Validate
    )
    # The generator's refusals have to end the caller too: a caller running on after one would commit a
    # catalogue it believes was regenerated, which an unreadable package and a stale date make look alike.
    $ErrorActionPreference = 'Stop'
    if ($PSCmdlet.ParameterSetName -eq 'Path') {
        if (-not (Test-Path -LiteralPath $Path)) { throw "Metadata file not found: '$Path'." }
        $pkg = ConvertFrom-NeoIPCMetadataJsonText -Json (Get-Content -LiteralPath $Path -Raw)
    }
    else { $pkg = $Package }
    if ($pkg -isnot [System.Collections.IDictionary]) {
        throw 'Package must be a dictionary/hashtable (parse the export with ConvertFrom-Json -AsHashtable).'
    }
    if (-not (Test-Path -LiteralPath $PoDirectory)) {
        if ($PSCmdlet.ShouldProcess($PoDirectory, 'Create directory')) { New-Item -ItemType Directory -Path $PoDirectory -Force | Out-Null }
    }
    # Resolved after the creation, which runs on the location as PowerShell sees it: the .NET reads and
    # writes below anchor a relative path at the process's working directory instead.
    $PoDirectory = Resolve-NeoIPCFileSystemPath -Path $PoDirectory -Noun 'catalogue directory'

    $units = Get-NeoIPCMetadataTranslationUnit -Package $pkg
    $potEntries = ConvertTo-NeoIPCMetadataPoEntry -Unit $units
    $potPath = Join-Path $PoDirectory 'metadata.pot'
    # Keep the date already on disk when nothing else changed. POT-Creation-Date is stamped from the clock,
    # so a regeneration that found no new string still produces a different file -- and committing that makes
    # Weblate merge the header into every language of the component, a diff across all its catalogues carrying
    # no content. It also destroys the signal, since a run that changed one template then looks exactly like
    # a run that changed nothing.
    #
    # Asked by re-rendering with the OLD date and comparing, rather than by diffing around the date line:
    # this writer is ours, so it can simply be asked "would this be the same file?", which is exact and needs
    # no rule about which lines are allowed to differ. When something DID change the fresh stamp is kept, so
    # the field comes to mean when the template last changed -- which is what a reader assumes it means.
    $potText = Write-NeoIPCMetadataPoText -Entry $potEntries
    if (Test-Path -LiteralPath $potPath) {
        $existing = [System.IO.File]::ReadAllText($potPath)
        $wasStamped = [regex]::Match($existing, '(?m)^"POT-Creation-Date: (?<stamp>.+)\\n"$')
        if ($wasStamped.Success) {
            $asBefore = Write-NeoIPCMetadataPoText -Entry $potEntries -PotCreationDate $wasStamped.Groups['stamp'].Value
            if ($asBefore -ceq $existing) { $potText = $asBefore }
        }
    }
    if ($PSCmdlet.ShouldProcess($potPath, 'Write POT')) {
        [System.IO.File]::WriteAllText($potPath, $potText, [System.Text.UTF8Encoding]::new($false))
        if ($Validate -and -not (Test-NeoIPCMetadataPoSyntax -Path $potPath)) { throw "Generated $potPath failed msgfmt validation." }
    }
    Write-Verbose ("metadata.pot: {0} source string(s)." -f $potEntries.Count)
}

function Import-NeoIPCMetadataTranslation {
    <#
    .SYNOPSIS
        Apply per-language gettext PO translations onto a metadata package as translations[].
    .DESCRIPTION
        Reads metadata.<lang>.po from PoDirectory and injects each kept (non-fuzzy, non-empty) translation onto
        the matching object/property as a translations[] entry ({ property = <TOKEN>, locale, value }). Objects
        are matched by the same stable msgctxt the export uses; an object's translations[] is rebuilt entirely
        from the PO (deterministically ordered by locale then token), so the PO is the single source of truth.
        Fuzzy and empty entries are skipped, and so is one whose msgid is not the object's present English value,
        since it translates an earlier text. By default the package is emitted as JSON (returned, or written to
        OutputPath); with -PassThru the package hashtable is returned. No DHIS2 API calls.
    .PARAMETER Path
        Path to the DHIS2 metadata export JSON to inject translations into.
    .PARAMETER Package
        An already-parsed metadata package (hashtable) to inject into, instead of -Path.
    .PARAMETER PoDirectory
        Directory containing metadata.<lang>.po.
    .PARAMETER Locale
        Languages to apply. Default: every language whose catalogue is present in PoDirectory. Which languages
        exist is Weblate's decision, not this repository's — it creates a catalogue when a language is added and
        no local list is consulted — so discovering them is what keeps a newly added language from being silently
        dropped on import. Naming locales explicitly narrows that set, matched against the catalogues found so the
        catalogue's own spelling of a locale is what reaches the package. A named language with no catalogue is
        skipped; if that leaves nothing to apply the cmdlet throws rather than rebuild every translations[] from
        an empty set, which would strip the package instead of leaving it alone.
    .PARAMETER OutputPath
        Optional file to write the JSON to (UTF-8, no BOM); if omitted the JSON string is returned (unless -PassThru).
    .PARAMETER Compress
        Emit compact JSON instead of indented.
    .PARAMETER PassThru
        Return the package hashtable instead of JSON.
    #>
    [CmdletBinding(DefaultParameterSetName = 'Path')]
    [OutputType([string], [hashtable])]
    param(
        [Parameter(Mandatory, ParameterSetName = 'Path')][string]$Path,
        [Parameter(Mandatory, ParameterSetName = 'Package')]$Package,
        [Parameter(Mandatory)][string]$PoDirectory,
        [string[]]$Locale,
        [string]$OutputPath,
        [switch]$Compress,
        [switch]$PassThru
    )
    if ($PSCmdlet.ParameterSetName -eq 'Path') {
        if (-not (Test-Path -LiteralPath $Path)) { throw "Metadata file not found: '$Path'." }
        $pkg = ConvertFrom-NeoIPCMetadataJsonText -Json (Get-Content -LiteralPath $Path -Raw)
    }
    else { $pkg = $Package }
    if ($pkg -isnot [System.Collections.IDictionary]) {
        throw 'Package must be a dictionary/hashtable (parse the export with ConvertFrom-Json -AsHashtable).'
    }
    if (-not (Test-Path -LiteralPath $PoDirectory)) { throw "PO directory not found: '$PoDirectory'." }

    # Matched by regex rather than -Filter because the pattern has to yield the locale, not just select files:
    # the capture is what names the language. It also pins the shape to exactly one dot-segment between the base
    # name and the extension, so metadata.pot cannot be read as a catalogue whatever the matching engine does with
    # a `*.po` wildcard. Sorted so the discovered set is deterministic — Get-ChildItem's own order is
    # filesystem-dependent.
    $present = @(Get-ChildItem -LiteralPath $PoDirectory -File | ForEach-Object {
            if ($_.Name -match '^metadata\.(?<locale>[^.]+)\.po$') { $Matches['locale'] }
        } | Sort-Object)
    # Select FROM the discovered set, never from the caller's argument: -in compares case-insensitively, so
    # -Locale 'DE' passes a filter meant to validate it and would otherwise carry that spelling into both the
    # filename and the emitted translations[] locale — which DHIS2 treats as a different locale from 'de', so
    # the German UI would silently fall back to English. The catalogue's own spelling is authoritative.
    $wanted = if ($PSBoundParameters.ContainsKey('Locale')) { @($present | Where-Object { $_ -in $Locale }) } else { $present }

    # Injection rebuilds each object's translations[] entirely from what is loaded here, so an empty set does not
    # mean "change nothing" — it means "the catalogues say this object has no translations", and every existing
    # one is dropped. Silently wiping a package because -PoDirectory pointed a level too high, or at a checkout
    # Weblate has not populated yet, is the wrong failure; say so instead.
    if ($present.Count -eq 0) {
        throw ("No metadata.<lang>.po found in '$PoDirectory'. Importing from it would rebuild every " +
               "translations[] from nothing and so strip the package's existing translations.")
    }
    if ($wanted.Count -eq 0) {
        throw ("None of the requested locale(s) has a catalogue in '$PoDirectory' (present: " +
               ($present -join ', ') + "). Importing anyway would strip the package's existing translations.")
    }
    # Ordinal: keys are the caller's locale tokens, matched exactly like the metadata.<locale>.po file names
    # built from them, and passed to Add-NeoIPCMetadataTranslationToPackage which keys its own map the same way.
    $poByLocale = [System.Collections.Hashtable]::new([System.StringComparer]::Ordinal)
    foreach ($loc in $wanted) {
        $poPath = Join-Path $PoDirectory "metadata.$loc.po"
        $poByLocale[$loc] = Read-NeoIPCMetadataPoText -Text (Get-Content -LiteralPath $poPath -Raw)
    }
    Write-Verbose ("Applying translations from {0} PO file(s): {1}." -f $poByLocale.Count, (@($poByLocale.Keys | Sort-Object) -join ', '))
    $result = Add-NeoIPCMetadataTranslationToPackage -Package $pkg -PoByLocale $poByLocale

    if ($PassThru) { return $result }
    $json = $result | ConvertTo-Json -Depth 100 -Compress:$Compress
    if ($OutputPath) {
        Write-NeoIPCTextFile -Path $OutputPath -Text $json
        return
    }
    $json
}
