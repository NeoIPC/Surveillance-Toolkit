#Requires -Version 7.6
function Update-NeoIPCGeneratedMetadataDirectory {
    <#
    .SYNOPSIS
        Regenerate the ontology / capability-matrix families and re-materialize them into the canonical metadata
        directory's common/ tree.
    .DESCRIPTION
        The matrix-generated families — the per-slot pathogen / substance data elements and the resistance /
        field-gating / virus / substance program-rule variables, rules and actions — are COMMITTED under common/ (as
        CSV rows + externalized expression files under expressions/) so a human can review them and git can show drift.
        Their SOURCE OF TRUTH is the generators (Add-NeoIPCGeneratedMetadata): a change to the infectious-agent
        ontology, the antibiotic sources, or a generator only reaches common/ once the directory is re-materialized.
        This command does exactly that — regenerate the generated-class objects (UID-preserving, reconciled against the
        assembled install base, which carries the option-set UIDs that common/ deliberately omits) and write the result
        back into common/ through the faithful directory writer (ConvertFrom-NeoIPCMetadataJson: UTF-8 / no-BOM / LF
        CSVs, one file per expression with trailing whitespace trimmed and one closing newline). So a build that runs
        this first always ships the current generators, and drift between the generators and the committed directory
        surfaces as a reviewable git diff. Only the generated families change in content; hand-authored config (the
        infection-definition business rules, the other data elements and option sets) keeps its content, but every
        CSV of common/ is rewritten in the writer's canonical form (fixed column order, sorted rows and lists, minimal
        quoting), so a hand edit in another form shows up in that diff too. The domain YAML and the org-unit / user
        overlay are not written. Idempotent. No DHIS2 API calls.

        REMOVALS AND RENAMES: after the tables are written, this command sweeps the expressions/ tree against them.
        The just-written CSVs are authoritative — every expression file that should exist is named by a cell of the
        four expression-bearing tables — so the sweep deletes every .dhis2 under expressions/ that no cell names and
        prunes the directories that then stand empty. This is what makes a DROPPED or RENAMED generated object (a
        lowered slot count, an ontology change that removes or renames a rule) surface as a deletion in git status
        like any other change, not a lingering unchanged tracked file. The drift-as-git-diff guarantee therefore covers
        additions, content changes, AND removals/renames. The sweep runs only here, in the full re-materialize; a
        partial ConvertFrom-NeoIPCMetadataJson caller rewrites only the files its own rows name and runs no sweep, so
        its current "replaces only files it owns" contract stands. A CSV that names an expression file missing from
        disk stops the whole run before any removal, so a sweep never deletes against a set it cannot trust. Under
        -WhatIf the run writes nothing to disk, so the on-disk CSVs are the pre-run set the sweep cannot read as
        current; it instead reads the referenced set from the regenerated package through the same path computation
        the writing run uses, and waives the missing-file check for that preview alone, so -WhatIf names each orphan it would
        remove without touching disk.

        The writer rewrites a type's .csv only where the regenerated package carries that type with at least one
        row. A type that carries rows but no longer externalizes any expression therefore gets its .csv rewritten,
        and the sweep reads it back as naming no expression and removes every file the old .csv had named (each type's
        files sit in folders under expressions/; a programRuleAction's files sit under the owning rule's folder at
        expressions/programRules/<rule code>/). A type whose rows drop to zero gets no .csv rewrite at all: the last
        run's .csv stands unchanged, its rows keep naming their expression files, and the sweep leaves both that stale
        table and its files in place — retiring a whole family is a hand decision, and the unchanged .csv is invisible
        to git status. The -WhatIf preview is what catches the case: it builds its set from the regenerated package,
        which references none of that type's files, so it names them as orphans while the real run reads the stale
        table back and leaves them standing — the one case where -WhatIf names more than the real run removes. A
        type the directory never carried has no CSV and contributes no reference.

        Why an assembled install base is the UID source, not common/ alone: the option-domain families
        (NEOIPC_PATHOGENS / NEOIPC_ANTIMICROBIAL_SUBSTANCES option sets + options + groups) are NOT materialized into
        common/ (a richer source — the ontology YAML + UID sidecar + antibiotic CSVs — owns them, and they are
        generated at build), so the generators, which reconcile every reproduced object against the deployed option
        set, need a source that carries them. New-NeoIPCMetadataPackage assembles exactly that.
    .PARAMETER MetadataDirectory
        The canonical metadata directory root (contains common/). common/ is rewritten in place.
    .PARAMETER PathogenCount
        Pathogen slots per applicable stage (1-9). Default: the module-wide count.
    .PARAMETER SubstanceCount
        Antimicrobial-substance slots (1-99). Default: the module-wide count.
    .PARAMETER OntologyPath
        Path to the infectious-agent YAML. Defaults (in each generator) to the canonical file in the repository.
    .PARAMETER PoDirectory
        Directory of the po4a locale catalogues the option labels are localized from. Defaults to the repository's po/.
    .PARAMETER WhatIf
        Regenerates the generated-class objects and shows the re-materialization of the generated matrix families
        into common/ and the removal of any orphaned expression files it would perform, writing and removing nothing
        on disk. Computing the referenced set recomputes the module's in-memory sharing-profile registry, the same
        state the writing run's conversion leaves it in. The removal preview names each orphan against the regenerated
        package's path set (the set the real run would write), not the stale on-disk CSVs it is about to replace.
    .PARAMETER Confirm
        Asks before rewriting common/: -Confirm asks every time, -Confirm:$false answers for the write. Without
        either the command does not ask, as its confirm impact is Medium.
    .OUTPUTS
        String. The success stream carries the sweep's result: the common/-relative path of each orphaned expression
        file removed (writing run) or named by the -WhatIf preview. A run that finds no orphan emits nothing, and a
        file an interactive -Confirm declined is emitted by no stream.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)][string]$MetadataDirectory,
        [ValidateRange(1, 9)][int]$PathogenCount = $script:NeoIPCPathogenSlotCount,
        [ValidateRange(1, 99)][int]$SubstanceCount = $script:NeoIPCSubstanceSlotCount,
        [string]$OntologyPath,
        [string]$PoDirectory
    )
    if (-not (Test-Path -LiteralPath $MetadataDirectory)) { throw "Metadata directory not found: '$MetadataDirectory'." }
    $common = Join-Path $MetadataDirectory 'common'
    if (-not (Test-Path -LiteralPath $common)) { throw "Common metadata directory not found: '$common'." }
    # Absolute before anything downstream sees it: the orphan sweep cuts this root off enumerated full paths by
    # length, which yields garbage for a relative one, and every write below then shares one resolved root.
    $common = (Resolve-Path -LiteralPath $common).Path

    # UID-preservation source: the assembled install base carries the deployed option sets (from the UID sidecar) that
    # the committed common/ tree omits and the generators reconcile against. Config is the current common/ package. No
    # translation is wanted: the common/ tree holds none.
    $export = ConvertFrom-NeoIPCMetadataJsonText -Json (New-NeoIPCMetadataPackage -MetadataDirectory $MetadataDirectory -Language @{})
    $config = ConvertFrom-NeoIPCMetadataJsonText -Json (ConvertTo-NeoIPCMetadataJson -Path $common)

    $genArgs = @{ Config = $config; Export = $export; PathogenCount = $PathogenCount; SubstanceCount = $SubstanceCount }
    if ($OntologyPath) { $genArgs['OntologyPath'] = $OntologyPath }
    if ($PoDirectory) { $genArgs['PoDirectory'] = $PoDirectory }
    $regen = Add-NeoIPCGeneratedMetadata @genArgs

    # One JSON text shared by both runs: the writing run turns this exact string into tables, and the -WhatIf preview
    # below reads the path set out of the same string, so the two cannot drift on what the tables name.
    $regenJson = $regen | ConvertTo-Json -Depth 100

    if ($PSCmdlet.ShouldProcess($common, 'Re-materialize the generated matrix families')) {
        $tmp = [System.IO.Path]::GetTempFileName()
        try {
            Write-NeoIPCTextFile -Path $tmp -Text $regenJson
            ConvertFrom-NeoIPCMetadataJson -Path $tmp -OutputDirectory $common -Confirm:$false
        }
        finally { Remove-Item -LiteralPath $tmp -ErrorAction SilentlyContinue }

        # The tables are now the authoritative row set just written; sweep the expressions/ tree against them so a
        # dropped or renamed generated object leaves no orphan. Removal is announced through this command's own
        # ShouldProcess (the caller's -WhatIf / -Confirm govern it), not the -Confirm:$false the writer ran under.
        Remove-NeoIPCMetadataOrphanExpressionFiles -CommonDirectory $common -CallerCmdlet $PSCmdlet
    }
    if ($WhatIfPreference) {
        # -WhatIf wrote nothing, so the on-disk tables are the pre-run set the sweep cannot read as current: the
        # referenced paths come from $regenJson through the collect-only conversion, and the missing-file check is
        # waived because the disk state a preview looks at is stale by design. The sweep's own per-file
        # ShouldProcess calls then name each orphan and remove none.
        $previewRefs = Get-NeoIPCMetadataReferencedExpressionPaths -Json $regenJson -CommonDirectory $common
        Remove-NeoIPCMetadataOrphanExpressionFiles -CommonDirectory $common -CallerCmdlet $PSCmdlet -ReferencedPaths $previewRefs -SkipMissingCheck
    }
}
