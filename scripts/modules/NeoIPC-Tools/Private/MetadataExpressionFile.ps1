#Requires -Version 7.6
# NeoIPC metadata pipeline — per-expression text-file externalisation.
#
# The expression-heavy fields live in one text file per expression under <directory>/expressions/, rather than packed
# into a CSV cell, so the author edits them with editor support (multi-line, no CSV quoting, highlighting). A field is
# externalised CONSISTENTLY (always a file, even when a given value is short) where a multi-line expression is
# *possible* in it; for programRuleActions.data that capability is action-type-specific (see below).
#
# Layout (subdirectories as the structuring unit): a program rule and its actions are one unit, so they co-locate in
# a per-rule folder named by the rule — expressions/programRules/<rule>/condition.dhis2 and
# expressions/programRules/<rule>/<actionId>.data.dhis2. Program indicators and validation rules (few) stay flat per
# type — expressions/<type>/<id>.<column>.dhis2. The CSV cell stores the relative path, so the tree is free to change.
#
# Like the sharing.yaml redirect, this is a DIRECTORY concern: the in-memory package <-> rows converters keep the
# expressions inline, so the pure converters and the round-trip comparator stay untouched. Only the on-disk directory
# form splits them out — Write-... runs in ConvertFrom-NeoIPCMetadataJson (emit), Read-... in
# ConvertTo-NeoIPCMetadataJson (read). The round-trip therefore reconstructs the inline value via the read path.

# Externalised expression COLUMNS per type — CSV column names (a nested expression uses its flattened
# "<parent>_<field>" column, e.g. leftSide_expression). programRuleActions.data is gated on the action type.
$script:NeoIPCMetadataExpressionColumns = [ordered]@{
    programRules       = @('condition')
    programRuleActions = @('data')
    programIndicators  = @('expression', 'filter')
    validationRules    = @('leftSide_expression', 'rightSide_expression')
}

# programRuleActionType values whose `data` is an authored, potentially-multi-line expression (the value/message
# producers). The field/section/option togglers (HIDEFIELD/HIDESECTION/HIDEPROGRAMSTAGE/SETMANDATORYFIELD/HIDEOPTION/
# SHOWOPTIONGROUP/HIDEOPTIONGROUP) and the template-driven notification types (SENDMESSAGE/SCHEDULEMESSAGE) keep their
# rare/short data inline. Verified against ProgramRuleActionType + RuleAction.dataExpression in refs/.
$script:NeoIPCExpressionBearingActionTypes = [System.Collections.Generic.HashSet[string]]::new(
    [string[]]('ASSIGN', 'DISPLAYTEXT', 'DISPLAYKEYVALUEPAIR', 'SHOWWARNING', 'WARNINGONCOMPLETE', 'SHOWERROR', 'ERRORONCOMPLETE'),
    [System.StringComparer]::Ordinal)

# Cell pattern that marks an externalised reference (vs an inline expression): expressions/<...>.dhis2.
$script:NeoIPCMetadataExpressionRefPattern = [regex]'^expressions/.+\.dhis2$'

function Test-NeoIPCMetadataExpressionColumn {
    # True when (Type, Column) should be EMITTED to its own file. For programRuleActions.data the action type must be
    # expression-bearing (the togglers / notification types keep data inline); ActionType is ignored otherwise.
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)][string]$Type,
        [Parameter(Mandatory)][string]$Column,
        [AllowNull()][AllowEmptyString()][string]$ActionType
    )
    $cols = $script:NeoIPCMetadataExpressionColumns[$Type]
    if (-not $cols -or $cols -notcontains $Column) { return $false }
    if ($Type -eq 'programRuleActions' -and $Column -eq 'data') {
        return $script:NeoIPCExpressionBearingActionTypes.Contains([string]$ActionType)
    }
    $true
}

function Get-NeoIPCMetadataExpressionRuleSegmentMap {
    # programRule id -> subdirectory segment: the rule CODE (or the id for a rule with no code). A program rule and its
    # actions' expressions share this subdirectory. Rule codes match ^[A-Z][A-Z0-9_]*$ and UIDs are alphanumeric, so
    # both are path-safe without sanitisation and unique per type, so no name-sanitiser and no collision check are
    # needed — a defensive path-safety assertion is the only guard (against a malformed code slipping through).
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([AllowNull()]$RuleRows)
    # Ordinal: keyed by program rule UID, case-exact in object identity (typedEquals,
    # BaseIdentifiableObject.java:547-548).
    $byId = [System.Collections.Hashtable]::new([System.StringComparer]::Ordinal)
    foreach ($r in @($RuleRows)) {
        if ($null -eq $r) { continue }   # @($null) is a 1-element null array, so a missing programRules key lands here
        $rid = [string]$r['id']
        if ($rid -eq '') { continue }
        $code = [string]$r['code']
        $seg = if ($code -ne '') { $code } else { $rid }
        if ($seg -notmatch '^[A-Za-z0-9_]+$') { throw "Program rule '$rid' has a path-unsafe expression-folder segment '$seg' — a rule code must match ^[A-Z][A-Z0-9_]*`$." }
        $byId[$rid] = $seg
    }
    $byId
}

function Get-NeoIPCMetadataExpressionFilePath {
    # The directory-relative path (forward slashes) of a field's expression file. A program rule's condition and its
    # actions' data co-locate under one per-rule subdirectory named by the rule CODE
    # (expressions/programRules/<RULE_CODE>/...); the action's file keeps its own UID inside that folder (actions
    # carry no code). Program indicators and validation rules stay flat per-type, keyed by CODE (or the UID for a
    # code-less object, e.g. the placeholder validation rule). $RuleSegment is the rule id -> segment map.
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][string]$Type,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Row,
        [Parameter(Mandatory)][string]$Column,
        [Parameter(Mandatory)][hashtable]$RuleSegment
    )
    $id = [string]$Row['id']
    switch ($Type) {
        'programRules' { 'expressions/programRules/{0}/{1}.dhis2' -f $RuleSegment[$id], $Column }
        'programRuleActions' {
            $rid = [string]$Row['programRule']
            $seg = if ($RuleSegment.ContainsKey($rid)) { $RuleSegment[$rid] } elseif ($rid -ne '') { $rid } else { $id }
            'expressions/programRules/{0}/{1}.{2}.dhis2' -f $seg, $id, $Column
        }
        default {
            $code = [string]$Row['code']
            $key = if ($code -ne '') { $code } else { $id }
            'expressions/{0}/{1}.{2}.dhis2' -f $Type, $key, $Column
        }
    }
}

function Write-NeoIPCMetadataExpressionFiles {
    # Emit side (directory): for every externalised expression column with a non-empty value, write the value
    # to <Directory>/expressions/<type>/<id>.<column>.dhis2 and REPLACE the row cell with the relative file path.
    # Mutates $Rows in place. The file is written as conforming text — trailing whitespace stripped, exactly one
    # closing newline — and the read side strips that again, so write-then-read round-trips the value and the
    # expression reaching the API payload is unchanged. (This deliberately no longer writes verbatim bytes: see
    # the note at the write call below for why the generator conforms rather than the editors carving it out.)
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$Rows,
        [Parameter(Mandatory)][string]$Directory,
        # CollectOnly answers the writes only: the function computes every expression path and replaces each cell
        # exactly as the writing run does, but creates no directory and writes no file. A -WhatIf caller uses it to
        # learn which files the real run would name without touching disk (Update-NeoIPCGeneratedMetadataDirectory,
        # via Get-NeoIPCMetadataReferencedExpressionPaths). ExpressionPathsOut receives the set of computed paths
        # when a caller passes one.
        [switch]$CollectOnly,
        # A case-EXACT set on purpose (HashSet[string]'s .NET default, ordinal — unlike PowerShell's @{}, which
        # folds cases): two paths differing only in letter case name different files, and folding them would let
        # a -WhatIf preview treat one of the siblings as unreferenced.
        [System.Collections.Generic.HashSet[string]]$ExpressionPathsOut
    )
    $resolvedDirectory = Resolve-NeoIPCFileSystemPath -Path $Directory -Noun 'metadata directory'
    $ruleSeg = Get-NeoIPCMetadataExpressionRuleSegmentMap -RuleRows $Rows['programRules']
    foreach ($type in @($Rows.Keys)) {
        if (-not $script:NeoIPCMetadataExpressionColumns[$type]) { continue }
        $cols = $script:NeoIPCMetadataExpressionColumns[$type]
        foreach ($row in @($Rows[$type])) {
            $actionType = [string]$row['programRuleActionType']
            foreach ($col in $cols) {
                if (-not $row.Contains($col)) { continue }
                $val = [string]$row[$col]
                if ($val -eq '') { continue }
                if (-not (Test-NeoIPCMetadataExpressionColumn -Type $type -Column $col -ActionType $actionType)) { continue }
                if ([string]$row['id'] -eq '') { throw "Cannot externalise the '$col' expression of a $type row with no id." }
                $rel = Get-NeoIPCMetadataExpressionFilePath -Type $type -Row $row -Column $col -RuleSegment $ruleSeg
                # $null -ne, not a bare truth test: the caller hands an EMPTY collection that fills during the
                # walk, and an empty collection is falsey.
                if ($null -ne $ExpressionPathsOut) { [void]$ExpressionPathsOut.Add($rel) }
                if ($CollectOnly) { $row[$col] = $rel; continue }
                $abs = Join-Path $resolvedDirectory ($rel -replace '/', [System.IO.Path]::DirectorySeparatorChar)
                $sub = Split-Path -Parent $abs
                if (-not (Test-Path -LiteralPath $sub)) { New-Item -ItemType Directory -Path $sub -Force | Out-Null }
                # Emit a conforming text file — trailing whitespace stripped, exactly one closing newline —
                # rather than expecting an .editorconfig carve-out to protect unconventional output. The
                # generator is the right place to fix this: an editor honouring `insert_final_newline` would
                # otherwise add a newline that the next externalisation removed, leaving two writers
                # disagreeing about one file, which is the failure the whole text contract exists to stop.
                # Two expressions were found already carrying a stray trailing newline from exactly that.
                #
                # Safe because trailing whitespace is not content here: the DHIS2 expression grammar skips
                # whitespace between tokens, so neither the space some expressions carried after a closing
                # ')' nor this newline changes how anything evaluates. The reader strips it again, so the
                # value that reaches the API payload is unchanged and the round-trip stays stable — write
                # then read is idempotent for any input.
                $val = $val.TrimEnd()
                [System.IO.File]::WriteAllText($abs, $val + "`n", [System.Text.UTF8Encoding]::new($false))
                $row[$col] = $rel
            }
        }
    }
}

function Read-NeoIPCMetadataExpressionFiles {
    # Read side (directory): the inverse — for every externalised expression column whose cell is a file reference
    # (matches the expressions/...dhis2 pattern), read the file content back into the cell with its trailing
    # whitespace stripped — mirroring the write side, which appends exactly one newline so the file conforms to the
    # text contract. Interior newlines of a multi-line expression and any leading whitespace are untouched. Mutates
    # $Rows in place. An inline value (no reference pattern) is left untouched, so an un-migrated or hand-authored
    # inline expression still reads. Fails loud on a referenced-but-missing file (a broken reference).
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Rows, [Parameter(Mandatory)][string]$Directory)
    $resolvedDirectory = Resolve-NeoIPCFileSystemPath -Path $Directory -Noun 'metadata directory' -Existing
    foreach ($type in @($Rows.Keys)) {
        if (-not $script:NeoIPCMetadataExpressionColumns[$type]) { continue }
        $cols = $script:NeoIPCMetadataExpressionColumns[$type]
        foreach ($row in @($Rows[$type])) {
            foreach ($col in $cols) {
                if (-not $row.Contains($col)) { continue }
                $val = [string]$row[$col]
                if (-not $script:NeoIPCMetadataExpressionRefPattern.IsMatch($val)) { continue }
                $abs = Join-Path $resolvedDirectory ($val -replace '/', [System.IO.Path]::DirectorySeparatorChar)
                if (-not (Test-Path -LiteralPath $abs)) { throw "Expression file referenced by $type '$([string]$row['id'])' column '$col' not found: '$val'." }
                # TrimEnd mirrors the write side, which strips trailing whitespace and appends exactly one
                # newline so the file conforms to the text contract like every other committed file. The
                # expression that reaches the API payload therefore carries neither, and write-then-read is
                # idempotent. Safe for content too: leading whitespace and every interior newline of a
                # multi-line expression are untouched.
                $row[$col] = [System.IO.File]::ReadAllText($abs).TrimEnd()
            }
        }
    }
}

function Remove-NeoIPCMetadataOrphanExpressionFiles {
    # Orphan sweep (directory): after a FULL re-materialize, the just-written CSVs are authoritative — every
    # expression file that should exist is named by a cell of the four expression-bearing tables (their cells hold
    # the relative expressions/<...>.dhis2 path; the read side keys the same on the reference pattern). Delete every
    # .dhis2 under expressions/ that NO such cell names, and prune the directories that then stand empty: an orphan
    # of a dropped or renamed generated object is unchanged on disk, so git does not flag it, and only this sweep
    # removes it. Nothing else is touched — no other file kind, nothing outside expressions/, nothing behind a
    # symbolic link. It runs only in the full-directory caller (Update-NeoIPCGeneratedMetadataDirectory), never in a
    # partial ConvertFrom-NeoIPCMetadataJson caller, whose row set names only its own files.
    #
    # Referenced paths are read with Import-Csv, never a text search of the CSV: the parser resolves quoted cells so
    # a path with embedded whitespace survives intact, which a search over raw lines would split. Comparison against
    # the file set is case-exact with one kind of slash throughout — DHIS2 UIDs and rule codes are case-exact, so
    # expressions/Foo/... and expressions/foo/... name different files, and a folder must never spare the sibling its
    # other spelling names. The fail-closed existence check below shares this case-exact comparison: it asks
    # membership of the sweep's own enumerated file set, never the file system, because NTFS answers a path of
    # either letter case. A case-mismatched cell is absent from the enumerated set, the check throws, and the
    # whole run fails closed before any file is removed.
    #
    # Fail-closed before any removal: a cell that names a file absent from disk means the folder is not the
    # whole-directory state this sweep assumes (a partial write, a hand deletion) — a sweep run now could delete files
    # still referenced, so it refuses the whole run rather than removing against a set it cannot trust.
    #
    # The caller passes its own cmdlet as -CallerCmdlet so each removal is announced through the SAME ShouldProcess
    # as the writing: under -WhatIf the command names every file and removes none, otherwise it names them under
    # -Verbose. The helper takes the caller's cmdlet rather than its own so a partial caller cannot get a sweep, and
    # so -WhatIf / -Confirm reach the removals through the full-directory command that owns them.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$CommonDirectory,
        [Parameter(Mandatory)][System.Management.Automation.PSCmdlet]$CallerCmdlet,
        # The -WhatIf preview pair, used only by Update-NeoIPCGeneratedMetadataDirectory to name orphans of the run it
        # previews, before the new tables exist on disk: ReferencedPaths takes the path set computed from the current
        # generation instead of the on-disk CSVs, and SkipMissingCheck answers its fail-closed check as present,
        # because the disk state a preview looks at is stale by design. Together they lift the guarantee that the set
        # was read from the authoritative tables — the caller vouches for it — so the real run passes neither and
        # keeps reading the CSVs and failing closed on them.
        [AllowEmptyCollection()][AllowNull()][string[]]$ReferencedPaths,
        [switch]$SkipMissingCheck
    )
    $exprRoot = Join-Path $CommonDirectory 'expressions'
    # A full re-materialize with no externalized expression leaves no expressions/ folder; nothing to sweep.
    if (-not (Test-Path -LiteralPath $exprRoot)) { return }
    # The sweep never touches anything behind a link, so it refuses a tree it would otherwise follow through: a
    # reparse point at $CommonDirectory or $exprRoot itself would resolve in the walk below, exactly as a linked
    # file inside it does (guard further down). This tree is git-tracked; a link here is not the generator's doing.
    foreach ($check in @($CommonDirectory, $exprRoot)) {
        if ((Get-Item -LiteralPath $check -Force).LinkType) {
            throw "Refusing to sweep '$check': it is a reparse point, and the sweep removes only real files inside common/expressions/."
        }
    }

    # Whether this run is the preview (as the CALLER cmdlet sees it, which is what its ShouldProcess consults): a
    # bound -WhatIf reads through MyInvocation, since a caller from another scope (a test harness) keeps its bound
    # switch out of module-internal reach; the preference variable covers the ambient and shared-scope cases.
    $previewRun = if ($CallerCmdlet.MyInvocation.BoundParameters.ContainsKey('WhatIf')) {
        [bool]$CallerCmdlet.MyInvocation.BoundParameters['WhatIf'] } else { [bool]$WhatIfPreference }
    $ordinal = [System.StringComparer]::Ordinal
    $referenced = [System.Collections.Generic.HashSet[string]]::new($ordinal)
    if ($null -ne $ReferencedPaths) {
        # The preview pair: the caller computed this set from the current generation (see the parameter comment).
        foreach ($rel in $ReferencedPaths) { [void]$referenced.Add([string]$rel) }
    }
    else {
        # The four types whose expression columns the write externalizes; a cell of one of their CSVs, matching the
        # reference pattern, names an expression file. A type with no CSV left by this write contributes no reference.
        foreach ($type in @($script:NeoIPCMetadataExpressionColumns.Keys)) {
            $csv = Join-Path $CommonDirectory "$type.csv"
            if (-not (Test-Path -LiteralPath $csv)) { continue }
            foreach ($record in (Import-Csv -LiteralPath $csv)) {
                foreach ($prop in $record.PSObject.Properties) {
                    $value = [string]$prop.Value
                    if ($script:NeoIPCMetadataExpressionRefPattern.IsMatch($value)) {
                        [void]$referenced.Add($value)
                    }
                }
            }
        }
    }

    $onDisk = @(Get-ChildItem -LiteralPath $exprRoot -Recurse -File -Force -Filter '*.dhis2' | ForEach-Object {
        $_.FullName.Substring($CommonDirectory.Length).TrimStart([System.IO.Path]::DirectorySeparatorChar, '/').Replace([System.IO.Path]::DirectorySeparatorChar, '/')
    })

    # Fail-closed on a referenced file the sweep could not keep, before any removal is considered. Membership uses the
    # sweep's own case-exact comparison over the on-disk set, never Test-Path: NTFS resolves a path that differs from
    # the file's stored spelling only in letter case, so Test-Path would pass such a reference and the case-exact
    # orphan comparison below would then remove the very file the CSV names.
    $onDiskSet = [System.Collections.Generic.HashSet[string]]::new($ordinal)
    foreach ($rel in $onDisk) { [void]$onDiskSet.Add($rel) }
    $missing = [System.Collections.Generic.List[string]]::new()
    foreach ($rel in $referenced) {
        if (-not $onDiskSet.Contains($rel)) { $missing.Add($rel) }
    }
    if (-not $SkipMissingCheck -and $missing.Count -gt 0) {
        $listed = $missing | ForEach-Object { "expressions reference '$($_)'" }
        throw "The metadata directory names an expression file that is not on disk ($($missing.Count)): $($listed -join '; '). The expressions/ folder is not the complete state this sweep assumes; no orphan was removed."
    }

    $orphan = @($onDisk | Where-Object { -not $referenced.Contains($_) })

    foreach ($rel in $orphan) {
        $abs = Join-Path $CommonDirectory ($rel -replace '/', [System.IO.Path]::DirectorySeparatorChar)
        $item = Get-Item -LiteralPath $abs -Force
        if ($item.LinkType -eq 'SymbolicLink') {
            throw "Refusing to remove the expression path '$rel': it is a symbolic link, and the sweep removes only real files inside common/expressions/."
        }
        # The success stream carries the sweep's result: each path is emitted when -WhatIf named it (the ShouldProcess
        # prompt goes to the host alone, reachable on no stream, so this output is the machine-readable record of the
        # preview) and again once removed for real. An interactive decline through -Confirm emits neither: the user
        # refused that file, so the run names it as removed on no channel.
        if ($CallerCmdlet.ShouldProcess($rel, 'Remove orphan expression file')) {
            # Consent for this file is the ShouldProcess above; -Confirm:$false suppresses a second prompt that a
            # lowered $ConfirmPreference or a forced -Confirm would otherwise raise per file.
            Remove-Item -LiteralPath $abs -Force -Confirm:$false
            Write-Verbose "Removed orphan expression file '$rel'."
            $rel
        }
        elseif ($previewRun) {
            $rel
        }
    }

    # Prune the directories that the removal emptied (a renamed rule's old folder), bottom-up, sparing the
    # expressions/ root itself. Git tracks no directories, so pruning is disk hygiene that keeps the tree matching
    # the CSVs exactly; only already-empty directories under expressions/ are removed, never a non-empty one.
    if ($CallerCmdlet.ShouldProcess($exprRoot, 'Remove empty expression directories')) {
        $dirs = @(Get-ChildItem -LiteralPath $exprRoot -Recurse -Directory -Force | Sort-Object { $_.FullName.Length } -Descending)
        foreach ($dir in $dirs) {
            # A directory reparse point (a junction or symbolic link) is not a directory this sweep created: removing
            # it would unlink what stands behind it, which the sweep never touches — real files and plain
            # directories only. It keeps its place on disk even when its target reads as empty.
            if ($dir.LinkType) { continue }
            if (@(Get-ChildItem -LiteralPath $dir.FullName -Force).Count -eq 0) {
                Remove-Item -LiteralPath $dir.FullName -Force -Recurse:$false
                Write-Verbose "Removed empty expression directory '$($dir.FullName.Substring($CommonDirectory.Length).TrimStart([System.IO.Path]::DirectorySeparatorChar, '/').Replace([System.IO.Path]::DirectorySeparatorChar, '/'))'."
            }
        }
    }
}

function Get-NeoIPCMetadataReferencedExpressionPaths {
    # The paths a conversion of $Json would write under <CommonDirectory>/expressions/, computed without writing:
    # the same parse and row conversion ConvertFrom-NeoIPCMetadataJson runs, with the expression write in its
    # collect-only mode. Update-NeoIPCGeneratedMetadataDirectory uses it so -WhatIf can name the orphans of the run
    # being previewed, whose tables are not yet on disk. The sharing-profile step mirrors the real conversion's
    # branch for the same sharing.yaml state, because ConvertFrom-NeoIPCMetadataPackage reads the sharing state that
    # step prepares; here it only reads $CommonDirectory's file and writes nothing to disk (the in-memory
    # sharing-profile registry is replaced as a side effect, the same state the real run would set).
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)][string]$Json,
        [Parameter(Mandatory)][string]$CommonDirectory
    )
    $package = ConvertFrom-NeoIPCMetadataJsonText -Json $Json
    $ugMap = Get-NeoIPCUserGroupKeyMap -UserGroups @($package['userGroups'])
    $sharingPath = Join-Path $CommonDirectory 'sharing.yaml'
    if (-not (Test-Path -LiteralPath $sharingPath)) { Initialize-NeoIPCSharingProfileFromPackage -Package $package }
    else { Import-NeoIPCSharingProfile -Path $sharingPath -KeyToId $ugMap.KeyToId }
    $rows = ConvertFrom-NeoIPCMetadataPackage -Package $package
    $paths = [System.Collections.Generic.HashSet[string]]::new()
    Write-NeoIPCMetadataExpressionFiles -Rows $rows -Directory $CommonDirectory -CollectOnly -ExpressionPathsOut $paths
    @($paths | Sort-Object)
}
