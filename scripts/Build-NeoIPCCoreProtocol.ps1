#!/usr/bin/env pwsh
#Requires -Version 7.6

<#
.SYNOPSIS
    Builds the NeoIPC Core Protocol document for one or more target cultures.

.DESCRIPTION
    Assembles the protocol from its AsciiDoc sources and the generated reference lists, then renders it.
    Each generated input is produced only when its own sources are newer than the output, so a rebuild
    after editing one list does not regenerate everything:

    - the antibiotics list, localized from its gettext catalogue;
    - the list of infectious agents and the definitions of the reporting groups, both from the canonical
      infectious-agent list and the reporting classification, localized from the list's gettext catalogue;
    - the collection sheets, derived from the canonical metadata;
    - the drawn figures, whose hand-maintained skeletons are localized by measurement.

    Localized output paths carry a culture suffix, so building several cultures does not overwrite one
    another.

.EXAMPLE
    ./scripts/Build-NeoIPCCoreProtocol.ps1

.EXAMPLE
    ./scripts/Build-NeoIPCCoreProtocol.ps1 -TargetCultures de,es
#>
[CmdletBinding(DefaultParameterSetName = 'Build')]
param(
    [Parameter(ParameterSetName = 'Build', Position = 0)]
    [ArgumentCompleter({
        param($commandName, $parameterName, $wordToComplete, $commandAst,$fakeBoundParameters)
        [CultureInfo]::GetCultures([System.Globalization.CultureTypes]::AllCultures) | Where-Object { $_.Name -like "$wordToComplete*" } | ForEach-Object { $_.Name }
    })]
    [CultureInfo[]]$TargetCultures,
    [Parameter(ParameterSetName = 'Build')]
    [switch]$Html,
    [Parameter(ParameterSetName = 'Build')]
    [switch]$Pdf,
    [Parameter(ParameterSetName = 'Build')]
    [switch]$Release,
    [Parameter(Mandatory, ParameterSetName = 'Clean')]
    [switch]$Clean
    )

Import-Module -Name (Join-Path -Resolve -Path $PSScriptRoot -ChildPath 'modules' -AdditionalChildPath 'NeoIPC-BuildTools') -Force -Verbose:$false
$toolsModuleDir = Join-Path -Resolve -Path $PSScriptRoot -ChildPath 'modules' -AdditionalChildPath 'NeoIPC-Tools'
Import-Module -Name $toolsModuleDir -Force -Verbose:$false

if ($Clean -or $Html -or $Pdf) { $All = $false } else { $All = $true }

$workspaceFolder = Join-Path -Resolve -Path $PSScriptRoot -ChildPath '..'
$metadataFolder =  Join-Path -Resolve -Path $workspaceFolder -ChildPath 'metadata'
$artifactsFolder = Join-Path -Resolve -Path $workspaceFolder -ChildPath 'artifacts' -ErrorAction SilentlyContinue
$antibioticsDir = Join-Path -Resolve -Path $metadataFolder -ChildPath 'common' -AdditionalChildPath 'antibiotics'
$poDir = Join-Path -Resolve -Path $workspaceFolder -ChildPath 'po'
$infectiousAgentsDir = Join-Path -Resolve -Path $metadataFolder -ChildPath 'common' -AdditionalChildPath 'infectious-agents'
$docDir = Join-Path -Resolve -Path $workspaceFolder -ChildPath 'doc'
$protocolDir = Join-Path -Resolve -Path $docDir -ChildPath 'protocol'
# The hand-maintained skeletons for the figures that are drawn rather than derived. Source, unlike
# everything the build writes into img/.
$figuresDir = Join-Path -Resolve -Path $protocolDir -ChildPath 'figures'
$commonDir = Join-Path -Resolve -Path $workspaceFolder -ChildPath 'common'
# The collection sheets are derived from the canonical metadata by a generator rather than transformed
# from a resource file, so this build needs the metadata directory it reads and an interpreter to run it.
# Resolved once, here, because a missing interpreter should stop the build before any culture is rendered
# rather than part-way through the first one.
$sheetMetadataDir = Join-Path -Resolve -Path $metadataFolder -ChildPath 'common'
$sheetGenerator = Join-Path -Resolve -Path $PSScriptRoot -ChildPath 'build-collection-sheets.py'
$python = Find-Python

$infectiousAgentsFileName = 'NeoIPC-Infectious-Agents.adoc'
$reportingGroupsFileName = 'NeoIPC-Infectious-Agent-Reporting-Groups.adoc'
$antibioticsFileName = 'NeoIPC-Antibiotics.adoc'
$protocolFileName = 'NeoIPC-Core-Protocol.adoc'

$discoveredCultures = $null -eq $TargetCultures
if ($discoveredCultures) {
    # Discover cultures from the per-language subdirectories po4a writes, plus the invariant source at
    # the directory root. A directory counts only if it holds the protocol itself, which is what keeps
    # img/, figures/ and definitions/ out and means no name has to be excluded by hand.
    #
    # Discovery is gated below rather than trusted, because a build that finds one culture exits exactly
    # as one that finds ten: nothing about a reduced set is visible in the exit status, the output tree or
    # the log unless the build says so itself.
    $TargetCultures = @([CultureInfo]::InvariantCulture) + @(
        Get-ChildItem -Path $protocolDir -Directory |
        Where-Object { Test-Path -LiteralPath (Join-Path -Path $_.FullName -ChildPath $protocolFileName) -PathType Leaf } |
        ForEach-Object { [CultureInfo]$_.Name }
    )
}
else {
    foreach ($c in $TargetCultures) {
        $p = Get-LocalisedPath $protocolDir $protocolFileName $c -Subdirectory
        if (-not (Test-Path -LiteralPath $p -PathType Leaf)) {
            Write-Error ("File '$p' does not exist. Run the localization pipeline first — po4a writes " +
                "the translated protocol into doc/protocol/<culture>/, and only writes one at all for a " +
                "culture whose catalogue is translated above po4a's --keep threshold.")
            exit 1
        }
    }
}

if ($discoveredCultures) {
    # Assert the discovered set against the localization config, the one independent witness to where a
    # translated protocol lives. Discovery reads the filesystem; so does any check derived from it, which
    # is why comparing discovery to itself would establish nothing. The config is written by the side that
    # produces those files, so the two agreeing is a real statement -- and their disagreeing is exactly
    # the defect that hid here for seven months, when po4a moved its output and the builder did not follow.
    #
    # Only for auto-discovery: naming -TargetCultures is an explicit request for a subset, and the loop
    # above already fails on a culture whose source is absent.
    $declaredSources = Get-Po4aOutputPath (Join-Path $poDir 'documentation.po4a.cfg') 'doc/protocol/NeoIPC-Core-Protocol.adoc'
    $writtenSources = @($declaredSources | Where-Object { Test-Path -LiteralPath (Join-Path $workspaceFolder $_.Path) -PathType Leaf })
    $renderedNames = @($TargetCultures | ForEach-Object { $_.Name } | Where-Object { $_ })
    $overlooked = @($writtenSources | Where-Object { $_.Language -notin $renderedNames })
    if ($overlooked) {
        Write-Error ("The localization config declares a translated protocol at $($overlooked.Path -join ', ') " +
            "and the file is there, but culture discovery did not find it. The build and " +
            "po/documentation.po4a.cfg disagree about where a translated source lives.")
        exit 1
    }
    # Report the languages po4a declared and did not write, so a reduced culture set is never silent. They
    # are below the config's --keep threshold: po4a withholds a translation too sparse to publish, which is
    # working as intended and is not an error.
    $withheld = @($declaredSources | Where-Object { $_.Language -notin @($writtenSources.Language) })
    if ($withheld) {
        Write-Host ("Below the localization threshold, no source written, not built: {0}" -f (($withheld.Language) -join ', '))
    }
}

if ($Release) {
    # A release publishes the infection definitions an expert approved, language by language, in the list
    # at doc/protocol/release-languages.yml. A built language whose approval its texts no longer answer to
    # is left out and named; a language the list carries but po4a never wrote fails the release, because
    # the list promised that language to its readers. English, the language the protocol is written in,
    # is never in the list and is always published.
    $decision = Resolve-NeoIPCProtocolReleaseLanguage -ProtocolDirectory $protocolDir -PoDirectory $poDir `
        -Language @($TargetCultures | ForEach-Object { $_.Name } | Where-Object { $_ }) -Python $python
    if (@($decision.Missing).Count -gt 0) {
        throw ('The release lists languages whose sources po4a did not write: ' +
            (($decision.Missing | ForEach-Object { "$($_.Language): $($_.Reason)" }) -join '; '))
    }
    foreach ($withheldLanguage in $decision.Withheld) {
        Write-Host ("Withheld from the release: {0}: {1}" -f $withheldLanguage.Language, $withheldLanguage.Reason)
    }
    $releaseLanguages = @($decision.Publishable)
    $TargetCultures = @($TargetCultures | Where-Object { -not $_.Name -or $releaseLanguages -ccontains $_.Name })
}

# Every build, not only a release one, decides each culture's disclaimer from this list: a built language
# the list does not carry prints the sentence at the foot of its own title page, English never does, and a
# release build can print no language the list does not carry.
$approvedLanguages = @((Read-NeoIPCProtocolReleaseLanguage -ProtocolDirectory $protocolDir).Keys)

# Name the set rather than leaving it to be inferred from what appears in artifacts/. A build that
# renders one culture and a build that renders ten differ in nothing else an operator sees, which is how
# the seven-month gap above went unnoticed.
#
# Write-Host rather than Write-Information deliberately, against PSAvoidUsingWriteHost: this file's five
# existing Write-Information calls emit NOTHING by default, because $InformationPreference is
# SilentlyContinue and neither this script nor its module sets it. A line that announces what the build
# is about to do, and that nobody sees unless they already knew to ask for it, does not do the job it
# exists for. Which stream progress belongs on across this repository is a settled question nowhere and
# is tracked separately; until it is settled, being visible wins.
Write-Host ("Building the protocol for {0} culture(s): {1}" -f $TargetCultures.Count,
    (($TargetCultures | ForEach-Object { if ($_.Name) { $_.Name } else { 'invariant' } }) -join ', '))

if ($Clean) {
    $artifactsFolder | Where-Object { Test-Path -LiteralPath $_ -PathType Container } | Remove-Item -Recurse -Force -Verbose:($VerbosePreference -eq 'Continue')
    $TargetCultures | ForEach-Object {
        # -Subdirectory on the lists and the reporting groups, matching where the build writes them.
        Get-LocalisedPath $protocolDir $antibioticsFileName $_ -Subdirectory | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Remove-Item -Verbose:($VerbosePreference -eq 'Continue')
        Get-LocalisedPath $protocolDir $infectiousAgentsFileName $_ -Subdirectory | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Remove-Item -Verbose:($VerbosePreference -eq 'Continue')
        Get-LocalisedPath $protocolDir $reportingGroupsFileName $_ -Subdirectory | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Remove-Item -Verbose:($VerbosePreference -eq 'Continue')
        # Everything in a culture's image directory is generated or copied there, so all of it goes.
        Get-ChildItem -Path (Get-LocalisedPath $protocolDir 'img' $_ -Subdirectory) -File -ErrorAction SilentlyContinue |
            Remove-Item -Verbose:($VerbosePreference -eq 'Continue')
    }
    return
}

if (-not $artifactsFolder) {
    Write-Debug -Message "Creating build artifacts directory"
    $artifactsFolder = (New-Item -Path $workspaceFolder -Name 'artifacts' -ItemType Directory).FullName
}
# What this build set out to produce, one culture per line (the untranslated source as '.'), so the
# release-asset steps can check each culture's archive by name instead of letting a missing directory
# vanish under a nullglob. Written before the first render: a build that dies mid-way never becomes a
# release anyway, so this names the decision, not the wreckage.
[System.IO.File]::WriteAllText((Join-Path $artifactsFolder 'build-languages.txt'),
    (($TargetCultures | ForEach-Object { if ($_.Name) { $_.Name } else { '.' } }) -join "`n") + "`n",
    [System.Text.UTF8Encoding]::new($false))

# Document version metadata, derived from doc/protocol/VERSION (the release source of truth) so it stays in
# sync with the released version instead of being hardcoded. revnumber is the protocol's MAJOR.MINOR
# document revision — its human-facing revision line (e.g. 1.3, continuing the historical 1.2 -> 1.3
# progression), deliberately two-component, not the full semver. A semver pre-release suffix (e.g.
# 1.3.0-preview1) marks a PREVIEW build: revremark carries the identifier and the preview watermark is
# applied; a plain X.Y.Z is a final release (no remark, no watermark). $revNumber and $preRelease hold the
# BARE values (what Export-AsciiDocReferences substitutes into {revnumber}/{revremark} include/image paths);
# the key=value forms are assembled only for asciidoctor's -a CLI flags.
$version = (Get-Content -LiteralPath (Join-Path $protocolDir 'VERSION') -Raw).Trim()
$preRelease = if ($version -match '-(.+)$') { $Matches[1] } else { $null }
$revNumber = ((($version -split '-', 2)[0] -split '\.')[0..1] -join '.')
$revNumberArg = "revnumber=$revNumber"
if ($preRelease) { $revRemark = "revremark=$preRelease" } else { $revRemark = 'revremark!' }


# The images the protocol reaches that this build does not generate. Every one of them is an INVARIANT
# MARK: it may not vary by language. The NeoIPC logo is a wordmark -- the mark is a name, which is why
# even its text form is never translated -- and a licence badge's recognizability would be the whole of
# its function. A localized variant of either is a defect rather than an improvement, so the build refuses
# one instead of quietly preferring it.
#
# Everything else the protocol shows is generated per culture, including the AWaRe badges: each draws a
# single letter, and WHO governs its own translations of the categories, so a Spanish badge reads A/P/R.
$invariantMarks = @{ (Join-Path -Resolve -Path $commonDir -ChildPath 'img') = @('NeoIPC-Logo.svg') }

function Copy-InvariantMark {
    # Put a mark that must read the same in every language into one culture's image directory, refusing a
    # per-culture variant of it rather than using one. The refusal is the point: preferring the variant is
    # what a build would otherwise do, silently, publishing a mark nobody decided to vary.
    param(
        [Parameter(Mandatory)][string]$SourceDirectory,
        [Parameter(Mandatory)][string]$FileName,
        [Parameter(Mandatory)][string]$DestinationDirectory,
        [Parameter(Mandatory)][CultureInfo]$TargetCulture
    )

    # Most specific first, and empty for a culture with no file of its own -- which is the state every
    # culture is supposed to be in. For the invariant culture it is the shared file itself.
    $localised = @(Get-LocalisedPath $SourceDirectory $FileName $TargetCulture -All -Existing)
    $shared = Join-Path -Path $SourceDirectory -ChildPath $FileName
    if ($TargetCulture.Name -and $localised) {
        throw ("'$FileName' is a mark that must read the same in every language, and " +
            "'$($localised[0])' is a per-culture variant of it. Remove the variant, or move the image " +
            "out of the invariant set if it really is one a language may change.")
    }
    if (-not (Test-Path -LiteralPath $shared -PathType Leaf)) {
        throw "The protocol needs the image '$FileName', and there is none at '$shared'."
    }
    $destination = Join-Path -Path $DestinationDirectory -ChildPath $FileName
    Build-Target $destination $shared {
        Copy-Item -LiteralPath $shared -Destination $destination
    }
}

$attributes = @{}
$attributes.revnumber = $revNumber
if ($preRelease) { $attributes.revremark = $preRelease }
foreach ($targetCulture in $targetCultures)
{
    if ($targetCulture.Name) { $attributes.lang = $targetCulture.TwoLetterISOLanguageName } else { $attributes.Remove('lang') }

    if ($targetCulture.Name)
    {
        $revDate = "revdate=$([datetime]::UtcNow.ToString('d', $targetCulture))"
        Write-Information "Generating NeoIPC documentation for locale '$($targetCulture.Name)'"
    }
    else
    {
        $revDate = "revdate=$([datetime]::UtcNow.ToString('yyyy-MM-dd', [cultureinfo]::InvariantCulture))"
        Write-Information "Generating NeoIPC Core Protocol for the default locale (en-GB)"
    }

    # This document reaches two kinds of file and they live in different places, which is why the renderer
    # needs both switches below rather than one root.
    #
    # SHARED, at doc/protocol: the header and the PDF theme. Reached by plain relative paths, so
    # --base-dir has to keep pointing here even when the source being rendered is one level down.
    # Asciidoctor's base directory is what {docdir} becomes, and {docdir} is what a relative target
    # resolves against -- so this single flag preserves every shared reference unchanged.
    #
    # LOCALIZED, at doc/protocol/<culture>: the translated protocol, its definitions, the two generated
    # lists and this culture's images. Reached through {locale-dir}, which is '.' for the invariant
    # source at the root.
    #
    # `lang` reaches asciidoctor here for the first time. It was only ever put in $attributes, which is
    # read by the dependency lister and by nothing else -- so the two things the document keys on it,
    # doc/locale/attributes-<lang>.adoc (asciidoctor's own caption translations) and the localized title
    # page and watermark, were never selected. A localized build silently used English captions and the
    # English title page, and nobody saw it because no localized build has run since 2025-12-29.
    $localeDir = if ($targetCulture.Name) { $targetCulture.Name } else { '.' }
    $attributes['locale-dir'] = $localeDir
    $cultureArgs = @('-B', $protocolDir, '-a', "locale-dir=$localeDir")
    if ($targetCulture.Name) { $cultureArgs += @('-a', "lang=$($targetCulture.TwoLetterISOLanguageName)") }

    # One decision from the release list, two carriers: the generator draws the sentence on this culture's
    # title page, and the HTML call below sets the attribute the funding statement's twin stands under.
    # Ordinal like the release filter above, because the list's keys are matched as written.
    $unapprovedCulture = [bool]$targetCulture.Name -and $targetCulture.Name -cnotin $approvedLanguages

    # One image directory per culture, holding every image the protocol needs -- this culture's own figure
    # where there is one, the shared file otherwise. The document's `:imagesdir:` is {locale-dir}/img, so
    # each target is a plain file name that resolves to the right file in every language, and neither the
    # document nor a translator has to encode a culture in one.
    $cultureImgDir = Get-LocalisedPath $protocolDir 'img' $targetCulture -Subdirectory
    if (-not (Test-Path -LiteralPath $cultureImgDir -PathType Container)) {
        Write-Debug -Message "Creating the image directory for '$localeDir'"
        $null = New-Item -Path $cultureImgDir -ItemType Directory
    }
    foreach ($entry in $invariantMarks.GetEnumerator()) {
        $entry.Value | ForEach-Object {
            Copy-InvariantMark -SourceDirectory $entry.Key -FileName $_ `
                -DestinationDirectory $cultureImgDir -TargetCulture $targetCulture
        }
    }

    # Beside the translated protocol, not flat with a culture suffix: the protocol reaches both generated
    # lists through {locale-dir}, the same prefix its localized definitions use, so a culture's fragments
    # are all in one place and the include line is identical for every culture. Flat would resolve the
    # German protocol's list include to the English list -- silently, since a list in the wrong language
    # renders perfectly well.
    $antibioticsListFile = Get-LocalisedPath $protocolDir $antibioticsFileName $targetCulture -Subdirectory
    # New-AntibioticsList reads the base antibiotic + UI-label CSVs plus the per-locale gettext catalogue
    # po/antibiotics.<lang>.po (the translation source that replaced the retired .<lang>.csv sidecars), so the
    # incremental-build dependency set must track all three (the two base CSVs always exist; the .po is per-locale).
    #
    # The AWaRe groups file is one of them because the badge cell is derived from it -- both which file
    # the row points at and the name a screen reader reads out. The module is another: this list is
    # assembled by code rather than copied, so a change to the assembler changes the output exactly as a
    # change to the data does, and a target that tracks only the data goes stale silently.
    $antibioticsListInputs = @(
        (Join-Path $antibioticsDir 'NeoIPC-Antibiotics.csv')
        (Join-Path $antibioticsDir 'ListElements.csv')
        (Join-Path $antibioticsDir 'NeoIPC-Antibiotic-AWaRe-Groups.csv')
        (Join-Path -Path $PSScriptRoot -ChildPath 'modules' -AdditionalChildPath 'NeoIPC-BuildTools', 'NeoIPC-BuildTools.psm1')
    ) + @(Get-LocalisedPath $poDir 'antibiotics.po' $targetCulture -All -Existing)
    Build-Target $antibioticsListFile $antibioticsListInputs {
        Write-Verbose "Generating list of antibiotics"
        # Not Out-File: it joins pipeline items with [Environment]::NewLine, so the generated AsciiDoc
        # would be CRLF on Windows and LF in CI. These lists are po4a inputs, and po4a wraps and
        # re-emits their text — the extracted strings must not depend on the platform that built them.
        $lines = New-AntibioticsList -TargetCulture $targetCulture -MetadataPath $metadataFolder -AsciiDoc
        [System.IO.File]::WriteAllText($antibioticsListFile, (($lines -join "`n") + "`n"), [System.Text.UTF8Encoding]::new($false))
    }
    # The list of infectious agents and the definitions of its reporting groups, from the same files. The generators'
    # helpers are spread over NeoIPC-Tools, so every source file of the module is an input.
    $infectiousAgentsInputs = @(
        (Join-Path $infectiousAgentsDir 'NeoIPC-Infectious-Agent-Reporting-Groups.yaml')
        (Join-Path $infectiousAgentsDir 'NeoIPC-Infectious-Agents.yaml')
        (Join-Path $toolsModuleDir 'NeoIPC-Tools.psm1')
        Get-ChildItem -Path (Join-Path $toolsModuleDir 'Private'), (Join-Path $toolsModuleDir 'Public') -Filter '*.ps1' -File | Select-Object -ExpandProperty FullName
    ) + @(Get-LocalisedPath $poDir 'infectious_agents.po' $targetCulture -All -Existing)
    foreach ($fragment in @(
            @{ Name = 'List of infectious agents'; File = $infectiousAgentsFileName; Command = 'Build-NeoIPCInfectiousAgentList' }
            @{ Name = 'Reporting groups'; File = $reportingGroupsFileName; Command = 'Build-NeoIPCReportingGroupDefinition' }
        )) {
        $fragmentFile = Get-LocalisedPath $protocolDir $fragment.File $targetCulture -Subdirectory
        Build-Target $fragmentFile $infectiousAgentsInputs {
            Write-Verbose "Generating '$($fragment.File)'"
            $built = & $fragment.Command -OutputPath $fragmentFile -TargetCulture $targetCulture
            if ($targetCulture.Name) {
                # Every label of the list's catalogue that the fragment shows in English, named, so that no localized
                # protocol passes for more translated than it is. A translation identical to the English label is a
                # translation. The headings and the words for the assumed pathogenicity are strings of the protocol's
                # own catalogue, as its text is.
                Write-Host ("{0} for '{1}': {2} labels translated as in English, {3} left in English for want of a translation{4}" -f
                    $fragment.Name, $targetCulture.Name, $built.IdenticalLabels.Count, $built.UntranslatedLabels.Count,
                    ($built.UntranslatedLabels ? ": '$($built.UntranslatedLabels -join "', '")'" : ''))
            }
        }
    }
    # The seven collection sheets, derived from the canonical metadata rather than transformed from a
    # hand-maintained resource file -- and, in the same run, the figures that ARE drawn rather than
    # derived, whose skeletons live in doc/protocol/figures. Those two are different jobs and one tool,
    # because localizing either needs the same three things and nothing else in this repository has all
    # of them: the fonts to measure in, the wrapping, and this culture's figure strings.
    #
    # ONE run emits all of them, so the target is one representative sheet and the inputs are everything
    # the generator reads: the metadata it derives fields from, the presentation decisions, the figure
    # strings, the logo, the skeletons, the generator itself, and this locale's catalogues -- plus the
    # release language list, which decides the disclaimer the generator draws on the title page.
    #
    # A missing metadata catalogue stops the build rather than yielding a silently English sheet. The
    # culture set here is what po4a actually produced, so a culture arriving without one is a gap worth
    # hearing about rather than papering over.
    $sheetInputs = @(
        (Join-Path $sheetMetadataDir 'dataElements.csv')
        (Join-Path $sheetMetadataDir 'programStageSections.csv')
        (Join-Path $sheetMetadataDir 'programStageDataElements.csv')
        (Join-Path $sheetMetadataDir 'optionSets.csv')
        (Join-Path $sheetMetadataDir 'options.csv')
        (Join-Path $sheetMetadataDir 'trackedEntityAttributes.csv')
        (Join-Path $sheetMetadataDir 'programTrackedEntityAttributes.csv')
        (Join-Path -Path $sheetMetadataDir -ChildPath 'antibiotics' -AdditionalChildPath 'NeoIPC-Antibiotic-AWaRe-Groups.csv')
        (Join-Path $commonDir 'sheet-layout.yaml')
        (Join-Path $commonDir 'figure-strings.yaml')
        (Join-Path -Path $commonDir -ChildPath 'img' -AdditionalChildPath 'NeoIPC-Logo-Horizontal.svg')
        (Join-Path $workspaceFolder 'glossary.yaml')
        (Join-Path $protocolDir 'release-languages.yml')
        $sheetGenerator
    ) + @(Get-ChildItem -Path $figuresDir -Filter '*.svg' -File | Select-Object -ExpandProperty FullName) +
        @(Get-LocalisedPath $commonDir 'figure-strings.yaml' $targetCulture -All -Existing) +
        @(Get-LocalisedPath $poDir 'metadata.po' $targetCulture -All -Existing) +
        @(Get-LocalisedPath $poDir 'glossary.po' $targetCulture -All -Existing)
    Build-Target (Join-Path $cultureImgDir 'NeoIPC-Core-Master-Sheet.svg') $sheetInputs {
        Write-Verbose "Generating the data collection sheets"
        $sheetArgs = @('--out', $cultureImgDir, '--format', 'svg')
        if ($targetCulture.Name) { $sheetArgs += @('--language', $targetCulture.TwoLetterISOLanguageName) }
        # A form printed from a pre-release protocol says so on its face. The sheets are detached from the
        # document the moment somebody prints one, so the page watermark cannot speak for them: whoever is
        # holding it at a cot side has no other way to know the definitions on it are provisional.
        if ($preRelease) { $sheetArgs += '--preview' }
        # The title page speaks for itself on this; the document's own sentence rides the attribute on
        # the HTML call. A printed page and an HTML page carry the notice through their own tooling, from
        # one decision taken from the release list.
        if ($unapprovedCulture) { $sheetArgs += '--unapproved' }
        & $python $sheetGenerator @sheetArgs
        if ($LASTEXITCODE -ne 0) {
            throw "The data collection sheets could not be generated for '$(
                if ($targetCulture.Name) { $targetCulture.Name } else { 'the invariant culture' })'."
        }
        # The generator draws every skeleton it finds, which is right: it has no business knowing what a
        # release is. Whether the document REFERENCES the watermark is this build's business, and only a
        # pre-release does -- `:page-foreground-image:` sits inside `ifdef::revremark[]`. Left behind, it
        # would ship in a final release's HTML assets as a file saying "Preview Version" about a document
        # that is not one, which is a worse thing to publish than it looks.
        if (-not $preRelease) {
            Remove-Item -Path (Join-Path $cultureImgDir 'Preview-Watermark.svg') -ErrorAction Ignore
        }
    }
    # The forms a partner prints, compiled from the same layout the figures above were drawn from. They are
    # a deliverable of the protocol product rather than an input to the document, so they are written to
    # artifacts/ and attached to a protocol release, never to the image directory the document reads.
    #
    # The culture set is this loop's, which is the decision rather than a convenience: a language the
    # protocol is not published in does not get published forms either. The sheets could be built for more
    # languages than that -- their labels come from the metadata catalogue and do not depend on the
    # protocol's translation level at all -- and shipping a form labelled with a language it is mostly not
    # written in is the misdeclaration the protocol's own threshold exists to prevent.
    $formsDir = Get-LocalisedPath $artifactsFolder 'forms' $targetCulture -Subdirectory
    Build-Target (Join-Path $formsDir 'NeoIPC-Core-Master-Sheet.pdf') $sheetInputs {
        Write-Information "Compiling the printed collection forms"
        if (-not (Test-Path -LiteralPath $formsDir -PathType Container)) {
            $null = New-Item -Path $formsDir -ItemType Directory -Force
        }
        # --figures at a path that does not exist: the drawn figures belong to the document, not to the
        # forms, and the generator documents this as the way to skip them.
        $formArgs = @('--out', $formsDir, '--format', 'typst',
                      '--figures', (Join-Path $formsDir 'no-drawn-figures'))
        if ($targetCulture.Name) { $formArgs += @('--language', $targetCulture.TwoLetterISOLanguageName) }
        if ($preRelease) { $formArgs += '--preview' }
        & $python $sheetGenerator @formArgs
        if ($LASTEXITCODE -ne 0) {
            throw "The printed collection forms could not be generated for '$(
                if ($targetCulture.Name) { $targetCulture.Name } else { 'the invariant culture' })'."
        }
        # Named here rather than left to fail as "term not recognized" three lines down. The forms are part
        # of the protocol product now, so building the protocol means building them: a build that quietly
        # skipped them would publish a release missing a deliverable, with nothing saying so.
        if (-not (Get-Command typst -ErrorAction Ignore)) {
            throw ('typst is not on PATH, so the printed collection forms cannot be compiled. Install the ' +
                   'version this repository measures against (see docs/data-collection-sheet-generation.md).')
        }
        $fontsDir = Join-Path $commonDir 'fonts'
        foreach ($source in Get-ChildItem -LiteralPath $formsDir -Filter '*.typ' -File) {
            # --ignore-system-fonts is not optional: --font-path ADDS to whatever the machine has
            # installed, so without it a face this repository does not ship is answered by some other
            # file, chosen silently and differently per machine. The standard is checked rather than
            # asserted -- Typst fails the export instead of emitting a document that misdeclares one.
            & typst compile --font-path $fontsDir --ignore-system-fonts --pdf-standard 'a-2a,ua-1' `
                $source.FullName ([System.IO.Path]::ChangeExtension($source.FullName, 'pdf'))
            if ($LASTEXITCODE -ne 0) { throw "Typst could not compile '$($source.Name)'." }
        }
        # What is left behind is Typst source and the badges the generator emits whatever format is asked
        # of it. Neither is a form, and this directory is published as-is.
        Get-ChildItem -LiteralPath $formsDir -File |
            Where-Object { $_.Extension -ne '.pdf' } |
            Remove-Item -Force
    }

    # The protocol source is po4a's output, so it takes the subdirectory convention. Everything else
    # resolved in this loop is generated by this build and stays flat with a culture suffix.
    $protocolFile = Get-LocalisedPath $protocolDir $protocolFileName $targetCulture -Resolve -Subdirectory
    if ($All -or $Html) {
        # HTML keeps its images as files, so they have to travel with it: an inlined figure is part of the
        # page, but a plain `image:` macro becomes an <img src> that the browser resolves against the
        # document. Asciidoctor never copies an image, so the artifacts directory needs the same per-culture
        # layout the source tree has -- which is what {locale-dir}/img means on this side of the build.
        #
        # The whole directory goes, rather than the subset a reference count says is needed: a figure
        # nobody remembers to copy is a broken image in the published HTML and renders perfectly in the
        # PDF, so the count is exactly the thing that must not be trusted.
        $htmlImgDir = Get-LocalisedPath $artifactsFolder 'img' $targetCulture -Subdirectory
        if (-not (Test-Path -LiteralPath $htmlImgDir -PathType Container)) {
            $null = New-Item -Path $htmlImgDir -ItemType Directory -Force
        }
        Copy-Item -Path (Join-Path $cultureImgDir '*') -Destination $htmlImgDir -Force

        $att = $attributes.Clone()
        $att['backend-html5'] = $true
        $outputFile = Get-LocalisedPath $artifactsFolder 'index.html' $targetCulture
        # The PDF carries no twin of this switch, because its title page draws the sentence inside the
        # background figure.
        $htmlArgs = if ($unapprovedCulture) { @($cultureArgs) + @('-a', 'draft-disclaimer=true') } else { @($cultureArgs) }
        Build-Target $outputFile (@($protocolFile)+@(Export-AsciiDocReferences $protocolFile $att -BaseDirectory $protocolDir)) {
            Write-Information "Generating HTML"
            # -v, not -w. Asciidoctor reports a cross-reference whose target does not exist as
            # "possible invalid reference" at INFO level, guarded by `if logger.info?`, so at the
            # default WARN level it is never emitted at all: the anchor is rendered, the link is dead,
            # and the build is green. Seven such references shipped in this protocol undetected.
            # Raising the failure level to match is safe rather than noisy - INFO has nine call sites
            # in Asciidoctor 2.0.26 (refs/asciidoctor), and every one is a real defect: a dropped
            # include, a reference to a missing attribute, a bad inline-macro substitution, or this.
            # None fires on a document that is correct, and this repository uses no optional includes.
            # -D and the source are absolute because @htmlArgs carries --base-dir: asciidoctor resolves
            # a relative output directory against the base directory, not the working directory, so the
            # relative form the four renderer calls used would write into doc/protocol/artifacts.
            asciidoctor @htmlArgs -a $revNumberArg -a $revRemark -a $revDate -b html5 -v --failure-level=INFO -D $artifactsFolder -o $([System.IO.Path]::GetFileName($outputFile)) $protocolFile
            if (-not $?) { exit 1 }
            Write-Verbose "Linting HTML"

            # linthtml is pretty picky about the paths it gets so we
            # temporarily move our working directory to the workspace
            # directory to make sure it is happy
            $locationBackup = Get-Location
            try {
                Set-Location $workspaceFolder
                $allOutput = & linthtml --config (((Resolve-Path -Relative "$docDir/.linthtmlrc.yaml") -replace "\\","/") -replace "^\./","") (((Resolve-Path -Relative $outputFile) -replace "\\","/") -replace "^\./","") 2>&1
                $success = $?
                $stderr = $allOutput | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] }
                $stdout = $allOutput | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] }
                # For some reason linthtml writes standard output to STDERR and error messages to STDOUT
                foreach ($msg in $stderr) {
                    if ($msg.Exception.Message.Trim().Length -gt 0) {
                        Write-Verbose $msg.Exception.Message
                    }
                }
                if (-not $success) {
                    foreach ($msg in $stdout) {
                        if ($msg.Trim().Length -gt 0) {
                            Write-Error $msg
                        }
                    }
                    exit 1
                }
            }
            finally {
                Set-Location $locationBackup
            }
        }
    }
    if ($All -or $Pdf) {
        if ($targetCulture.TextInfo.IsRightToLeft) {
            # Asciidoctor PDF sets text from left to right alone, so a PDF of such a language would be wrong.
            Write-Host "No PDF for '$($targetCulture.Name)': Asciidoctor PDF cannot set a right-to-left script."
        } else {
            $att = $attributes.Clone()
            $att['backend-pdf'] = $true
            $outputFile = Get-LocalisedPath $artifactsFolder 'NeoIPC-Core-Protocol.pdf' $targetCulture
            Build-Target $outputFile (@($protocolFile)+@(Export-AsciiDocReferences $protocolFile $att -BaseDirectory $protocolDir)) {
                Write-Information "Generating PDF"
                # No --failure-level here, unlike the HTML backend above -- and not at any
                # value, which is the part worth reading before "fixing" this by setting WARN instead.
                # Asciidoctor PDF emits NOTHING at INFO: it has zero logger.info sites and two
                # logger.info? guards, both wrapping logger.WARN calls (the AFM encoding fallback and
                # the missing-glyph report). So it uses info? as a verbosity switch on warn-severity
                # messages, the opposite idiom to core's, where logger.info is both the severity and the
                # emission. -v alone unlocks them, at WARN -- so every failure level from WARN down
                # fails on them, and the INFO in the flag was never the operative part. Visibility was.
                #
                # What it fails on is output that is correct: the ballot-box characters in the
                # eligibility table warn about a Windows-1252 conversion and then render perfectly. What
                # it stays silent on is output that was broken -- a diagram drawn entirely in a
                # substituted font, Greek replaced by the logical-NOT sign, an astral codepoint
                # truncated, not one diagnostic between them. A gate that fires on the correct case and
                # misses the broken one is worse than none, because it teaches the reader around it.
                #
                # -v stays. Only the gate was wrong; those same warnings are how the font substitution
                # was found at all, and they are worth reading in the log without failing the build.
                #
                # One of them does fail it, read out of the output below: a character of the text that no
                # font of the theme has. It is never a false alarm, since the PDF prints an empty box
                # there, and it is easy to bring in, since a translation can use a character that no other
                # language does.
                if ($IsWindows) {
                    Write-Warning "Asciidoctor Mathematical is not supported on Windows. The STEM expressions will not be converted in your pdf output."
                    asciidoctor-pdf @cultureArgs -a compress -a $revNumberArg -a $revRemark -a $revDate -v -D $artifactsFolder -o $([System.IO.Path]::GetFileName($outputFile)) $protocolFile 2>&1 | Tee-Object -Variable pdfMessages | Out-Host
                } else {
                    asciidoctor-pdf @cultureArgs -a compress -a $revNumberArg -a $revRemark -a $revDate -a mathematical-format=svg -r asciidoctor-mathematical -v -D $artifactsFolder -o $([System.IO.Path]::GetFileName($outputFile)) $protocolFile 2>&1 | Tee-Object -Variable pdfMessages | Out-Host
                }
                if ($LASTEXITCODE -ne 0) { exit 1 }
                $missing = @($pdfMessages | Get-MissingPdfCharacter)
                if ($missing) {
                    # Without the file, or the next run would take it for up to date and pass.
                    Remove-Item -LiteralPath $outputFile
                    Write-Error -ErrorAction Continue "The PDF prints an empty box for $(($missing | ForEach-Object { "$($_.Character) ($($_.CodePoint))" }) -join ', '): no font of doc/NeoIPC.theme.yml has the character. Add a font that has it to 'fallbacks' there, or write the text without it."
                    exit 1
                }
            }
        }
    }
}
