#!/usr/bin/env pwsh
#Requires -Version 7.6

<#
.SYNOPSIS
    Renders the NeoIPC Surveillance Reference Report.

.DESCRIPTION
    Wrapper around the Reference-Report Quarto report — the aggregate reference/benchmark view across
    participating departments, as opposed to the single-department Partner Report.

    Two modes, selected by parameter set. Online resolves DHIS2 credentials through the shared auth helper
    and acquires the reference dataset from the instance. DataFile renders from a previously exported
    dataset instead, which needs no credentials and makes a render reproducible from a fixed input.

    Three kinds of files that this script writes are not for publication:
      1. the archive of -BackupDataset, which holds the records of every patient of the import;
      2. the unwithheld twins of -UnwithheldTwinDir and the audit's findings, which hold the figures that
         the published reports withhold;
      3. the report, with its dataset, of a class or range that no published report has, or to which fewer
         than 5 departments contribute, of which an -EditionSet build alone writes one. The published
         reports withhold nothing for its sake, so it can give back figures that they withhold. The build
         warns, and the names of both files contain NOT-FOR-PUBLICATION.

    The build writes every dataset under a name that contains NOT-FOR-PUBLICATION and gives it the name of
    its published report only once it has read that at least 5 departments contribute to it. So a dataset
    that a build leaves behind before that is marked as well. Whatever ends a build early, it names at its
    end the datasets and twins that it leaves.

.PARAMETER Token
    DHIS2 personal access token, or the path of a file whose first line holds one. When empty, the
    environment variable NEOIPC_DHIS2_TOKEN is read instead; with no token at all, or with one that does
    not work, the build prompts for a DHIS2 username and password. Online set; DataFile mode needs no credentials.

.PARAMETER DataFile
    Render from this previously exported dataset rather than querying DHIS2. The floor of
    contributing departments counts this file just as it counts an online build's, which R
    reads, so this mode needs Rscript too. A dataset of a birth-weight class or gestational-age
    range, as -EditionSet writes them, renders as that report does, with the class-range-edition
    preset and without any further table that -EnableElements or -Preset switches on. The output's
    file name carries the slug of a published report. Where the bounds of such a dataset are of no
    published report, or it was calculated without any withholding, as earlier releases of neoipcr
    did, the file name contains NOT-FOR-PUBLICATION and the build warns. An unwithheld twin is
    refused.

.PARAMETER OutputFormats
    One or more of pdf, html, docx, json. Defaults to pdf.

.PARAMETER OutputLocales
    Languages the report renders in, by default English; the report renders once per locale and format.
    Entries may also arrive comma-joined, are taken case-insensitively with the underscore and the hyphen
    spelled as one, and repeats collapse. The localized Quarto file is looked up by the locale's language;
    a language the report has no source for, or whose texts scripts/Invoke-Localization.ps1 -Update has
    not written, stops the build before any credential is asked for, any folder is created, anything is
    fetched, or anything renders, and the error names the languages the report has. A tag with a territory
    subtag (de-AT or de_AT) takes the source of its language and hands the children LC_ALL de_AT.UTF-8,
    composed from the tag's parts; the source pins its own language's LC_ALL, so the territory reaches the
    output file's name and the children, not the rendered report. File names carry the tag folded to one
    lower-cased spelling (de-AT and de_AT both name de_at). Tab-completion lists the languages the report
    builds in.

.PARAMETER Preset
    A named parameter preset from the report's presets.json, seeded over the document's own defaults
    before the parameters given on the command line: every parameter this call names explicitly
    overrides the preset's value for it, and the preset's remaining parameters still apply, but for a
    table it switches on, which the report of a class or range does not take over. Tab-completion
    lists the preset names the file carries. The two inclusion filters stand apart: the builder sets
    testUnitFilter and defaultPatientFilter on every build from -IncludeTestUnits and
    -IncludeNonCorePatients, so a preset carrying them would not take effect here.

.PARAMETER EditionSet
    Build the whole set of reference-report editions in one run: the overall edition plus the four
    birth-weight-class and gestational-age-range editions. One whole-range import stands behind all
    five: the data generation asks the engine to calculate each edition from that one import,
    writing each edition's dataset beside the overall one, and each edition renders from its own
    dataset — the four class and range editions with the class-range-edition preset, the overall
    edition without it. An explicitly named -Preset reaches every render, the overall among them;
    the class and range editions additionally apply class-range-edition beneath it. Only what a
    -Preset or -EnableElements switches on stays with the overall edition: the dataset of a class or
    range holds no table beyond those its report prints. -DisableElements reaches every render. The overall
    edition's render outputs keep the unslugged names; the class and range editions carry their
    slug. The floor of 5 contributing departments stays a hard stop for the overall edition. A class
    or range edition below it renders, for a rehearsal to look at, but is not for publication: the
    build warns with its count, the names of the report and of its dataset contain
    NOT-FOR-PUBLICATION beside the slug, the audit's command leaves it out, and the build report that
    -JsonReport writes says why.

    Not supported with -DataFile, which renders one existing dataset, or with -BirthWeightFrom,
    -BirthWeightTo, -GestationWeeksFrom, or -GestationWeeksTo, which ask for one report: the set
    calculates every edition from one whole-range import. A -Preset whose parameters carry one of
    these, or an Edition or File parameter the child would take for its own, or — explicitly named or
    carried by a -Preset — a parameter value starting with a dash, is refused before any credential is
    asked for, so no route reaches an unsupported combination. The editions and the build report's
    editions field belong to this Reference Report wrapper alone; the other Build-* wrappers do not
    carry them.

.PARAMETER UnwithheldTwinDir
    With -EditionSet, the folder for the unwithheld twin of each edition's dataset: the same calculation
    before the edition's withholding, which scripts/Audit-WithheldRecoveries.R reads beside the published
    dataset to find a withheld figure that the printed ones give back. A twin holds the very figures that the
    edition withholds, so it is never published, uploaded, or rendered. Name a folder that is neither published
    nor backed up to a shared place, best outside the repository. It must lie outside the output directory, from
    which the reports are published; each file's name ends in UNWITHHELD-TWIN.json; and the build report that
    -JsonReport writes names the twins in a field of their own, not among its outputs. The build ends with the
    audit's command for these files, whose findings, which name withheld figures too, go into the same folder.
    The path resolves as that of -OutputDir does. Omitted, no twin is calculated.

.PARAMETER OutputDir
    Directory the reports, the generated data, and the build report are written to. A relative path resolves
    against the caller's current location, a tilde at its start stands for the home folder, and the directory
    is created when it does not exist yet. Defaults to the report's _output directory.

.PARAMETER ReportingPeriodFrom
    Earliest date of the reporting period: surveillance data before it stays out. The report layer
    reads dates as ISO yyyy-MM-dd alone, so the value reaches data acquisition and the report in that
    form whatever the session's culture. Online set.

.PARAMETER ReportingPeriodTo
    Latest date of the reporting period: surveillance data after it stays out, formatted as
    -ReportingPeriodFrom is. Online set.

.PARAMETER BirthWeightFrom
    Minimal included birth weight, in whole grams. This bound and the three that follow narrow what the
    report is calculated from, not the import: it reads the patients of every birth weight and gestational
    age, so the report of a class takes as long to import as the overall one. The bounds of a published
    class or range (500 to 999 g, 1000 to 1499 g, 24 to 27 weeks, 28 to 31 weeks) give the same report that
    -EditionSet builds, with the figures withheld that the published reports together would give back. For
    any other bounds none of these is withheld: do not publish such a report or its dataset. The build warns,
    and the names of both contain NOT-FOR-PUBLICATION, while those of a published class or range carry its
    slug. Online set.

.PARAMETER BirthWeightTo
    Maximal included birth weight. Online set.

.PARAMETER GestationWeeksFrom
    Minimal included gestational age, in weeks. Online set.

.PARAMETER GestationWeeksTo
    Maximal included gestational age, in weeks. Online set.

.PARAMETER ReportingCountries
    ISO 3166-1 alpha-2 codes of the countries whose departments the reference data covers, from the set the
    network reports from (DE, EE, GR, IT, ZA, ES, CH, GB); one or more. Without it every participating
    country is covered. Online set.

.PARAMETER ValidationExceptionFile
    CSV file listing patients to include despite failed validation. A file that does not exist ends the build
    before the import. Without it, no list applies. Online set.

.PARAMETER IncludeTestUnits
    Keep the patients of departments flagged as test units in the reference data, which by default filters
    them out. Online set.

.PARAMETER IncludeNonCorePatients
    Include patients who do not meet the core inclusion criteria; without it the reference data covers only
    patients in the NEOIPC_CORE set. Online set.

.PARAMETER BackupDataset
    Additionally write a password-protected archive of the acquired dataset, for off-site keeping. It holds
    the records of every patient of the import, also in the build of a single class or range: no id of a
    patient, no name or code of a department, and no free text, but each patient's birth weight, gestational
    age, and exact dates, with the country. So the archive is never published. It goes into the folder of
    -BackupDir or, without one, of -UnwithheldTwinDir; a build with neither is refused. The figures can be
    calculated from it again, but neoipcr's validate() cannot run on it, since it reads what the import
    leaves out. The build report names the archive in its backup field, not among its outputs. The build asks
    for the backup password at a hidden prompt, clears any value the environment already carried before
    asking, and hands what it read to the data child in the NEOIPC_BACKUP_PASSWORD environment variable; an
    ambient value of that variable is not used. An empty password, or one of blanks alone, ends the build
    before the import, and so does, on Windows, one with a quotation mark, a percent sign, a line break, or
    a backslash at its end, none of which reaches 7-Zip as typed. Online set.

.PARAMETER BackupDir
    The folder for the archive of -BackupDataset, created when it does not exist yet. It must lie outside the
    output directory, from which the reports are published, and on Windows, its path must not contain two
    percent signs. The path resolves as that of -OutputDir does. Online set.

.PARAMETER HideIntroductionTexts
    Leave the sections' introduction texts out of the rendered report.

.PARAMETER HideMethodsTexts
    Leave the sections' methods texts out of the rendered report.

.PARAMETER IncludeSsiRateGroupsAndStrata
    Show the surgical-site infection rate table's procedure-group rows, the infection-risk strata within
    them, and each group's remaining-procedures row beside the overall row and its depths it always renders;
    omitted, the table renders the overall row and its depths only.

.PARAMETER ConfidenceIntervals
    Which confidence intervals the report shows: all, none, or the families rate, pooled, and quartiles,
    one or more. "rate" is the interval of the pooled rate, the report's only rate column. Passed to
    the report as a comma-joined display mode; omitted, the report keeps its own default.

.PARAMETER CitationDoi
    The edition's Zenodo digital object identifier, printed in the report's citation. The release render
    gives it — the maintainer reserves it before that render, so the PDF prints its own DOI — and a test
    render leaves it out, where the citation prints without the DOI clause.

.PARAMETER EditionCitationDoi
    With -EditionSet, the Zenodo digital object identifier of each report of the set, as
    'overall=10.5281/zenodo.1234567','500-999-g=...', for the editions overall, 500-999-g, 1000-1499-g,
    24-27-weeks, and 28-31-weeks. The set refuses -CitationDoi, whose one DOI all five would print, and a
    list that leaves an edition out, so that no report prints without its DOI unnoticed; one that has none
    is named with nothing behind the sign, as '24-27-weeks='. Omitted, no citation prints a DOI. Under
    pwsh -File, which hands over no array, the entries join into one value with commas.

.PARAMETER CitationEdition
    The edition's label, as in "January 2027", printed after the report title in the citation of the
    overall edition. A range-narrowed edition already carries its narrowed ranges after the title, so the
    label joins the citation only there. Omitted, the citation keeps what it had without it.

.PARAMETER CitationYear
    The year of publication, printed in the citation of every report of the build. Omitted, the citation
    prints the year in which the analysis period ends, which is the wrong one for an edition that appears
    in the year after; the render refuses a year before that one. The dataset stores neither the year nor
    the label or the DOI, so a later render of it with -DataFile needs all three again.

.PARAMETER ReviewCopy
    Mark every report of the build as a review copy, for readers who see it before it is published. The head
    of every page of the PDF says so with the day of the build in UTC, that the figures are preliminary, and that
    the copy is neither to be passed on nor cited; the top of the text says it once in every format, and the
    title of the report names it as well. In a language that has no translation of these words yet, they print
    in English. The licence of the report's text and its citation are left out, so
    -CitationDoi, -EditionCitationDoi, -CitationEdition, and -CitationYear are refused beside it. The name of
    every file that the build writes contains REVIEW-COPY, that of a dataset too, which says nothing of a
    review copy within itself. Send the report alone, not the dataset beside it.

.PARAMETER ReviewCopyNote
    With -ReviewCopy, a sentence that stands under the mark at the top of the text, such as "The final report
    is planned to cover the period to 31 December 2026.", in one line. It prints in every language of the
    build, untranslated and without any formatting. Its quotation marks, dashes, and ellipses are set as in
    the rest of the report, and every other character prints as given.

.PARAMETER JsonReport
    Writes the build report as a JSON file into the output directory, named with the build's UTC start time.
    Without it, the build reports itself on the console only. The report carries skippedLocales, listing every
    render the build skipped together with its format and reason, an entry whose format is empty standing for
    every format of its locale, and standing empty when the build skipped nothing, so a reader of the report
    can tell why fewer files exist than the build was asked to write. Five further fields stand only where
    they apply: reviewCopy, true for a build with -ReviewCopy; editions, with the dataset, the number of contributing departments, and the DOI of each report
    of a set, as far as the build got to them, and with notForPublication, the reason, where one is not to be
    published; unwithheldTwins, with the twins and the audit's command; notForPublication, the reason for a
    single report or, where the build renders none from it, for its dataset; and leftBehind, the datasets and
    twins that a build which ended early leaves and that are none of its outputs.

.PARAMETER Quiet
    Silences the build down to warnings: no line reaches the console, not the notices of what
    the build is generating, not the build summary the report writer prints — the verbose,
    debug, and information streams and the progress bar go quiet, and the R and Quarto children
    run with their quiet flags. Warnings and errors stay visible: a build that fails gives its
    reason on the error stream. Takes precedence over -Verbose and -Debug.

.PARAMETER Dhis2Scheme
    http or https for the DHIS2 requests of the build, by default https. The choice reaches the data
    acquisition and the report's R child alike. Online set.

.PARAMETER Dhis2Hostname
    The DHIS2 instance the build reads from: the given host, else the NEOIPC_DHIS2_HOST environment variable,
    else the NeoIPC production host. Online set.

.PARAMETER Dhis2Port
    Port of the DHIS2 instance, for one served on a non-default port. Defaults to the scheme's own port.
    Online set.

.PARAMETER Dhis2Path
    The API base path the report's R code reads the data from. Online set.

.PARAMETER WhatIf
    Shows the data generation and each render without doing either; the build finishes and reports itself as
    if nothing had been produced.

.PARAMETER Confirm
    Asks before each step: -Confirm asks every time, -Confirm:$false answers for them. Without either the
    build does not ask, as its confirm impact is Medium.

.EXAMPLE
    ./scripts/Build-ReferenceReport.ps1 -OutputFormats pdf,html

.EXAMPLE
    ./scripts/Build-ReferenceReport.ps1 ./reference-data.json -OutputFormats pdf

.NOTES
NEOIPCR_DEV_PATH must be set in the shell before starting the builder when a render is to
read a neoipcr checkout: the builder starts its R generators with R --vanilla, which skips
the user's .Renviron, and starts Quarto without it, so a variable set in .Renviron reaches
the document and not the figures. Each render names in the build log which neoipcr it
loaded.
#>

[CmdletBinding(SupportsShouldProcess = $true, DefaultParameterSetName = 'Online')]
param(
    [Parameter(ParameterSetName='Online')]
    [string]$Token,

    [Parameter(ParameterSetName='DataFile', Mandatory, Position=0)]
    [ValidateScript({ Test-Path -LiteralPath $_ })]
    [string]$DataFile,

    [Parameter()]
    [ValidateSet('pdf','html','docx','json')]
    [string[]]$OutputFormats = @('pdf'),
    [ArgumentCompleter({
        param($commandName, $parameterName, $wordToComplete, $commandAst, $fakeBoundParameters)
        Import-Module (Join-Path $PSScriptRoot 'modules' 'NeoIPC-Tools') -Force -Verbose:$false
        Get-NeoIPCReportLanguages -ReportDirPath (Join-Path $PSScriptRoot '..' 'reports' 'Reference-Report') -BaseName 'Reference-Report' |
            Where-Object { $_ -like "$wordToComplete*" } |
            Sort-Object
    })]
    [Parameter()]
    [string[]]$OutputLocales = @('en'),
    [ArgumentCompleter({
        param($commandName, $parameterName, $wordToComplete, $commandAst, $fakeBoundParameters)
        $presetsPath = Join-Path $PSScriptRoot '..' 'reports' 'Reference-Report' 'presets.json'
        if (-not (Test-Path -LiteralPath $presetsPath)) { return }
        @(((Get-Content -LiteralPath $presetsPath -Raw) | ConvertFrom-Json).presets.PSObject.Properties.Name) |
            Where-Object { $_ -like "$wordToComplete*" } |
            Sort-Object
    })]
    [Parameter()]
    [string]$Preset,
    [Parameter()]
    [switch]$EditionSet,
    [Parameter(ParameterSetName='Online')]
    [ValidateNotNullOrWhiteSpace()]
    [string]$UnwithheldTwinDir,
    [Parameter()]
    [string]$OutputDir = $null,
    [Parameter(ParameterSetName='Online')]
    [Nullable[System.DateOnly]]
    $ReportingPeriodFrom = $null,
    [Parameter(ParameterSetName='Online')]
    [Nullable[System.DateOnly]]
    $ReportingPeriodTo = $null,
    [Parameter(ParameterSetName='Online')]
    [int]$BirthWeightFrom,
    [Parameter(ParameterSetName='Online')]
    [int]$BirthWeightTo,
    [Parameter(ParameterSetName='Online')]
    [int]$GestationWeeksFrom,
    [Parameter(ParameterSetName='Online')]
    [int]$GestationWeeksTo,
    [Parameter(ParameterSetName='Online')]
    [ValidateSet('DE','EE','GR','IT','ZA','ES','CH','GB')]
    [string[]]$ReportingCountries,
    [Parameter(ParameterSetName='Online')]
    [string]$ValidationExceptionFile,
    [Parameter(ParameterSetName='Online')]
    [switch]$IncludeTestUnits,
    [Parameter(ParameterSetName='Online')]
    [switch]$IncludeNonCorePatients,
    [Parameter(ParameterSetName='Online')]
    [switch]$BackupDataset,
    [Parameter(ParameterSetName='Online')]
    [ValidateNotNullOrWhiteSpace()]
    [string]$BackupDir,
    [Parameter()]
    [switch]$HideIntroductionTexts,
    [Parameter()]
    [switch]$HideMethodsTexts,
    [Parameter()]
    [switch]$IncludeSsiRateGroupsAndStrata,

    # Rows of the two tables of resistances by infectious agent: "groups",
    # the reporting groups of the released classification, or "ontology", the
    # full infectious-agent ontology. Omitted, "groups" renders, the report's
    # default. The infectious agents found have a table for each: the element
    # InfectiousAgentSpecies of -EnableElements adds the one of the ontology.
    [Parameter()]
    [ValidateSet('groups', 'ontology')]
    [string]$InfectiousAgentRows,
    # The edition's Zenodo DOI, printed in the report's citation; the release render
    # gives it, a test render leaves it out and the citation prints without the DOI.
    [Parameter()]
    [string]$CitationDoi,
    # The same for each report of an edition set, as slug=doi. An empty value, such as that of a
    # variable that is not set, would otherwise leave all five without a DOI unnoticed.
    [Parameter(ParameterSetName='Online')]
    [ValidateNotNullOrWhiteSpace()]
    [string[]]$EditionCitationDoi,
    # The edition's label ("January 2027"), printed after the report title in the
    # citation of the overall edition; a range-narrowed edition keeps its ranges there.
    [Parameter()]
    [string]$CitationEdition,
    # The year of publication, printed in every report's citation.
    [Parameter()]
    [ValidateRange(1000, 9999)]
    [int]$CitationYear,
    # Marks the reports as review copies, preliminary and neither to be passed on nor cited.
    [Parameter()]
    [switch]$ReviewCopy,
    # A sentence under that mark at the top of the text.
    [Parameter()]
    [ValidateNotNullOrWhiteSpace()]
    [string]$ReviewCopyNote,
    [Parameter()]
    [ValidateSet('all', 'none', 'rate', 'pooled', 'quartiles')]
    [string[]]$ConfidenceIntervals,
    [Parameter()]
    [switch]$JsonReport,
    [Parameter()]
    [switch]$Quiet,

    [Parameter(ParameterSetName='Online')]
    [string]$Dhis2Scheme = $null,

    [Parameter(ParameterSetName='Online')]
    [string]$Dhis2Hostname = $null,

    [Parameter(ParameterSetName='Online')]
    [Nullable[int]]$Dhis2Port = $null,

    [Parameter(ParameterSetName='Online')]
    [string]$Dhis2Path = $null,

    # Elements to enable on top of the QMD defaults. Each listed element
    # has its visibility flag(s) forced to true.
    [Parameter()]
    [ValidateSet(
        'PatientPopulation',
        'NosocomialInfections',
        'InfectiousAgents',
        'RiskFactors',
        'Surgery',
        'ValidationSummary',
        'BirthWeightDistribution',
        'GestationalAgeDistribution',
        'IncidenceDensityRates',
        'DeviceAssociatedRates',
        'AgentPerInfectionRates',
        'InfectiousAgentSpecies',
        'AntibioticResistanceRates',
        'OrganismResistanceRates',
        'InfectiousAgentDetectionRates',
        'ResistanceTestRates',
        'AntibioticUtilisationRates',
        'RiskDensityRates',
        'SurgicalProcedureRates',
        'SurgicalSiteInfectionRates',
        'SecondaryBloodstreamInfectionRates'
    )]
    [string[]]$EnableElements = @(),
    # Elements to disable on top of the QMD defaults. Each listed element
    # has its visibility flag(s) forced to false. If an element appears in
    # both -EnableElements and -DisableElements, -DisableElements wins.
    [Parameter()]
    [ValidateSet(
        'PatientPopulation',
        'NosocomialInfections',
        'InfectiousAgents',
        'RiskFactors',
        'Surgery',
        'ValidationSummary',
        'BirthWeightDistribution',
        'GestationalAgeDistribution',
        'IncidenceDensityRates',
        'DeviceAssociatedRates',
        'AgentPerInfectionRates',
        'InfectiousAgentSpecies',
        'AntibioticResistanceRates',
        'OrganismResistanceRates',
        'InfectiousAgentDetectionRates',
        'ResistanceTestRates',
        'AntibioticUtilisationRates',
        'RiskDensityRates',
        'SurgicalProcedureRates',
        'SurgicalSiteInfectionRates',
        'SecondaryBloodstreamInfectionRates'
    )]
    [string[]]$DisableElements = @()
)

# Makes every refusal below final. Without it, a throw does not stop the build of a caller whose
# ErrorAction or session silences errors, nor does an error of a called function in any session but one
# that stops at errors: the build would go on with other settings than those asked for, or write the
# private files where it had just refused to, and end as a success. Thrown again, a refusal also stops a
# script that calls this one, unless its session silences errors; ThrowTerminatingError stops none.
trap { throw $_ }
# An error that the build meets on its way is shown and cuts nothing short, whatever the caller does with errors:
# the build's status, its outputs, the warnings on files that it leaves behind, and the exit code follow it.
$ErrorActionPreference = 'Continue'

Import-Module (Join-Path $PSScriptRoot 'modules' 'NeoIPC-Tools') -Force -Verbose:$false
# One host for every part of the build, the department list and the report data alike.
$Dhis2Hostname = Resolve-NeoIPCReportHostname -Hostname $Dhis2Hostname

# "all" and "none" are the whole setting, not components: naming one beside
# another value asks for every interval and a part of it at once. The render
# refuses such a value through resolve_ci_components(); refuse it here, so
# the build stops before its first data step.
if ($ConfidenceIntervals) {
    Assert-NeoIPCConfidenceIntervalsValue -Value $ConfidenceIntervals
}

$isDataFileMode = $PSCmdlet.ParameterSetName -eq 'DataFile'

if ($isDataFileMode -and ($OutputFormats -contains 'json')) {
    throw "The 'json' format is not supported with -DataFile. The data file is already JSON."
}

# What -EditionSet refuses: -DataFile renders one existing dataset and has no import to
# calculate the editions from, and an import already bound by birth weight or gestational age is
# one no edition of the set could be cut from whole — the set calculates every edition from one
# whole-range import.
if ($EditionSet -and $isDataFileMode) {
    throw '-EditionSet acquires its own whole-range import and renders one existing dataset per edition; it cannot be combined with -DataFile.'
}
if ($EditionSet) {
    $boundImportParameters = @('BirthWeightFrom', 'BirthWeightTo', 'GestationWeeksFrom', 'GestationWeeksTo') |
        Where-Object { $PSBoundParameters.ContainsKey($_) }
    if ($boundImportParameters) {
        throw ("-EditionSet calculates every edition from one whole-range import; it cannot be combined with -{0}." -f ($boundImportParameters -join ', -'))
    }
    # A value starting with a dash reaches the child as one more option token
    # of its own, long or short, whatever parameter carried it; the import
    # behind all five editions would carry a change no caller named. The
    # module's Get-NeoIPCReferenceEditionPresetConflict weighs the preset's
    # parameters the same way once the named preset has resolved.
    $dashValueParameters = @($PSBoundParameters.GetEnumerator() |
        Where-Object { $_.Value -is [string] -and $_.Value.StartsWith('-') } |
        ForEach-Object { $_.Key })
    if ($dashValueParameters) {
        throw ("-EditionSet passes parameter values as values, not options; -{0} carries a value starting with a dash." -f ($dashValueParameters -join ', -'))
    }
}

$scriptTimestamp = (Get-Date -AsUTC).ToString("yyyy-MM-dd_HHmmss'Z'", [cultureinfo]::InvariantCulture)
$repoRootDirPath = Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')
$reportDirPath = Resolve-Path -LiteralPath (Join-Path $repoRootDirPath 'reports/Reference-Report')

# This build refuses a dataset with fewer than this many contributing departments:
# pooled figures from one or two would show those departments' own rates instead of
# a reference. The count comes from the dataset the build acquires, before anything
# renders. Renderers other than this builder carry their own treatment of the count.
$minimumContributingDepartments = 5

# The class and range editions -EditionSet builds besides the overall one, as slugs: the same slugs
# Generate-ReferenceData.R maps to the engine's edition bounds, the file names of the edition
# datasets, and the suffix of the edition render outputs.
$referenceEditionSlugs = @('500-999-g', '1000-1499-g', '24-27-weeks', '28-31-weeks')

# The DOI that each report of the set prints in its citation, by its slug.
$editionDois = $null
if ($EditionSet -and $CitationDoi) {
    throw '-CitationDoi gives one DOI, which all five reports of an -EditionSet build would print. Give each its own with -EditionCitationDoi.'
}
if ($EditionCitationDoi) {
    if (-not $EditionSet) {
        throw '-EditionCitationDoi names the DOI of each report of an -EditionSet build; a single report takes its own with -CitationDoi.'
    }
    $editionDois = Resolve-NeoIPCReferenceEditionDoi -Value $EditionCitationDoi -Slug (@('overall') + $referenceEditionSlugs)
}

# A review copy prints no citation, so whoever gives a part of one means the published report.
if ($ReviewCopy) {
    $citationParameters = @('CitationDoi', 'EditionCitationDoi', 'CitationEdition', 'CitationYear') |
        Where-Object { $PSBoundParameters.ContainsKey($_) }
    if ($citationParameters) {
        throw ("-ReviewCopy leaves out the citation; it cannot be combined with -{0}." -f ($citationParameters -join ', -'))
    }
}
if ($ReviewCopyNote) {
    if (-not $ReviewCopy) {
        throw '-ReviewCopyNote gives the sentence under the mark of a review copy, which this build does not make without -ReviewCopy.'
    }
    # What the render cannot take ends the build here and not after the import.
    if ($ReviewCopyNote -match '[\n\v\f\r\u0085\u2028\u2029]') {
        throw '-ReviewCopyNote takes one line. Write the note as one paragraph without a line break, also at its end.'
    }
    $null = Format-QmdParamValue -Name 'ReviewCopyNote' -Value $ReviewCopyNote
}

# Resolve the named preset to its render parameters here, so a name the presets file
# does not carry ends the build before it starts asking for credentials. The
# parameters seed $qmdParams below, under the explicit assignments, which win.
$presetParameters = $null
if ($Preset) {
    $presetParameters = Get-NeoIPCReportPreset -PresetsFilePath (Join-Path $reportDirPath 'presets.json') -Name $Preset
}

# A preset's parameters reach the R child the same way a named parameter's do,
# so the whole-range refusal above has to weigh them too. The check is the
# module's Get-NeoIPCReferenceEditionPresetConflict, held and tested there
# with the other edition surface; this is the point where an unknown preset
# name has already ended the build and no credential was asked for yet.
if ($EditionSet -and $presetParameters) {
    $presetEditionConflicts = @(Get-NeoIPCReferenceEditionPresetConflict -PresetParameters $presetParameters)
    if ($presetEditionConflicts) {
        throw ("-EditionSet calculates every edition from one whole-range import; the preset carries -{0}." -f ($presetEditionConflicts -join ', -'))
    }
}

# The class and range editions of an -EditionSet build render with this preset; the overall edition
# renders with the call's own parameters alone. Resolved here so a presets file without the entry
# ends the build before it asks for credentials.
$editionPresetParameters = $null
if ($EditionSet) {
    $editionPresetParameters = Get-NeoIPCReportPreset -PresetsFilePath (Join-Path $reportDirPath 'presets.json') -Name 'class-range-edition'
}

$outputDirPath = if ($OutputDir) { Resolve-NeoIPCReportFolder -Path $OutputDir } else { Join-Path $reportDirPath '_output' }

# Two folders hold what is never published, the twins' and the archive's, and are refused inside
# the output directory: whoever publishes or uploads its content would take them along.
$twinDirPath = $null
if ($UnwithheldTwinDir) {
    if (-not $EditionSet) {
        throw '-UnwithheldTwinDir takes the unwithheld twins of an -EditionSet build; no other build writes any.'
    }
    $twinDirPath = Resolve-NeoIPCReportFolder -Path $UnwithheldTwinDir
    # The audit separates a dataset's path from its twin's at the first comma.
    if ($outputDirPath.Contains(',')) {
        throw "The output directory '$outputDirPath' carries a comma, at which the audit would cut the path of a dataset short. Name another one for a build with -UnwithheldTwinDir."
    }
}

# The archive of the patients' records holds more than any twin, so it stands no nearer to what is
# published: in the folder named for it, or else beside the twins.
$backupDirPath = $null
if ($BackupDir -and -not $BackupDataset) {
    throw '-BackupDir names the folder for the archive of -BackupDataset, which this build does not write.'
}
if ($BackupDataset) {
    $backupDirPath = if ($BackupDir) { Resolve-NeoIPCReportFolder -Path $BackupDir } else { $twinDirPath }
    if (-not $backupDirPath) {
        throw "-BackupDataset writes the records of every patient of the import, which do not belong in the output directory, from which the reports are published. Name a folder for the archive with -BackupDir."
    }
    # The data step refuses it too, but only after the password was typed.
    if ($IsWindows -and $backupDirPath -match '%.+%') {
        throw "On Windows, the path of the archive's folder, '$backupDirPath', cannot contain two percent signs (%), since cmd can put an environment variable's value there. Name another folder with -BackupDir."
    }
}

$privateDirs = [ordered]@{ '-UnwithheldTwinDir' = $twinDirPath; '-BackupDir' = $backupDirPath }
$insideMessage = "The folder of {0}, '{1}', lies in the output directory, from which the reports are published. Name one outside it."
foreach ($privateDir in $privateDirs.GetEnumerator()) {
    if ($privateDir.Value -and (Test-NeoIPCPathWithin -Path $privateDir.Value -Directory $outputDirPath)) {
        throw ($insideMessage -f $privateDir.Key, $privateDir.Value)
    }
}

$OutputLocales = Resolve-NeoIPCLocaleList -Locale $OutputLocales

# Validate the locale inputs against the report's own sources and resolve what
# each render takes from them, ahead of every folder the build would create, of
# the auth below that may ask for a user name and a password, and of every
# render: a language the report has no source for, or whose texts
# scripts/Invoke-Localization.ps1 -Update has not written, is refused here and
# leaves no output folder behind. A tag with a territory (de-AT or de_AT) goes
# on to the source of its language, and its children take the POSIX name
# Split-NeoIPCLocale composed for it as LC_ALL.
$localeMeta = [ordered]@{}
foreach ($oneLocale in $OutputLocales) {
    $oneParts = Split-NeoIPCLocale -Locale $oneLocale
    $oneQmdFilePath = Resolve-NeoIPCLocaleQmd -ReportDirPath $reportDirPath -BaseName 'Reference-Report' -Locale $oneLocale
    $localeMeta[$oneLocale] = @{
        Language     = $oneParts.Language
        QmdFileName  = [System.IO.Path]::GetFileName($oneQmdFilePath)
        LcAll        = $oneParts.LcAll
    }
}

# Here and not when their files are written, which is after the import, and the output directory's default
# too, which no fresh checkout has.
$folders = [ordered]@{ '-OutputDir' = $outputDirPath } + $privateDirs
foreach ($folder in $folders.GetEnumerator()) {
    if ($folder.Value) {
        Initialize-NeoIPCReportFolder -Path $folder.Value -Parameter $folder.Key -WhatIf:$WhatIfPreference
    }
}
# Once the folders exist, a file written into each proves that it takes one, and tells what the paths do not
# where two have different roots, as a mapped drive and its network path do. In the output directory, an
# online build gives each dataset its report's name after the import. A preview has made no folder and writes
# no file.
if (-not $WhatIfPreference) {
    Assert-NeoIPCFolderWritable -Path $outputDirPath -Renaming:(-not $isDataFileMode)
    foreach ($privateDir in $privateDirs.GetEnumerator()) {
        if ($privateDir.Value -and (Test-NeoIPCFolderWithin -Path $privateDir.Value -Directory $outputDirPath)) {
            throw ($insideMessage -f $privateDir.Key, $privateDir.Value)
        }
    }
}

# The provider's path, since R does not know a drive that the caller made with New-PSDrive. A value of blanks names
# no file.
$validationExceptionPath = $null
if (-not [string]::IsNullOrWhiteSpace($ValidationExceptionFile)) {
    $validationExceptionPath = (Resolve-Path -LiteralPath $ValidationExceptionFile -ErrorAction SilentlyContinue).ProviderPath
    if (-not $validationExceptionPath) {
        throw "Validation exception file not found: $ValidationExceptionFile"
    }
}

# Every file of the build has a name that begins so, and those of a review copy say what they are, since on
# somebody's disk one could be taken for the published report.
$reportNameStem = "${scriptTimestamp}_NeoIPC-Surveillance-Reference-Report$(if ($ReviewCopy) { '.REVIEW-COPY' })"
$buildReportFilePath = Join-Path $outputDirPath "$reportNameStem-Build.json"

$quartoCmd = Get-Command -Name quarto -ErrorAction SilentlyContinue
if (-not $quartoCmd) {
    throw 'Quarto CLI not found in PATH.'
}

$rscriptCmd = Get-Command -Name Rscript -ErrorAction SilentlyContinue
if (-not $rscriptCmd) {
    throw 'Rscript not found in PATH.'
}

$OutputFormats = $OutputFormats | ForEach-Object { $_ -split ',' } |
    ForEach-Object { $_.Trim().ToLowerInvariant() } |
    Where-Object { $_ } |
    Select-Object -Unique

$wantsJson = $OutputFormats -contains 'json'
$renderFormats = $OutputFormats | Where-Object { $_ -ne 'json' }

# The files of a report with bounds say in their names what they are, since they can lie beside the
# overall report's: those of a published class or range carry its slug, and all others that they are
# not for publication.
$editionNameSuffixOf = {
    param([string]$Edition)
    switch ($Edition) { 'overall' { '' } 'other' { '.NOT-FOR-PUBLICATION' } default { ".$Edition" } }
}
# Every dataset is written under a name that says it is not for publication. It takes the name of its
# published report only once the build has read in it that enough departments contribute, so that one
# that a build leaves behind before that is marked, too.
$markedDatasetEnding = "$(& $editionNameSuffixOf 'other').json"
$markedDatasetPathOf = {
    param([string]$Path)
    $Path.EndsWith($markedDatasetEnding, [System.StringComparison]::Ordinal) ? $Path : ($Path -replace '\.json$', $markedDatasetEnding)
}
$publishDataset = {
    param([string]$MarkedPath)
    $publishedPath = $MarkedPath.Substring(0, $MarkedPath.Length - $markedDatasetEnding.Length) + '.json'
    # A build under -Confirm has asked for the generation already.
    Move-Item -LiteralPath $MarkedPath -Destination $publishedPath -Confirm:$false -ErrorAction Stop
    $publishedPath
}
# Which report a single build is asked for: the overall one, a published class or range by its slug,
# or 'other' for bounds of no published report.
$requestedEdition = 'overall'
if (-not $EditionSet -and -not $isDataFileMode) {
    $requestedBounds = @{
        BirthWeightFrom = $BirthWeightFrom; BirthWeightTo = $BirthWeightTo
        GestationWeeksFrom = $GestationWeeksFrom; GestationWeeksTo = $GestationWeeksTo
    }
    if ($presetParameters) {
        foreach ($name in @($requestedBounds.Keys)) {
            if (-not $requestedBounds[$name]) { $requestedBounds[$name] = $presetParameters[$name] }
        }
    }
    $asksForWeights = $requestedBounds.BirthWeightFrom -or $requestedBounds.BirthWeightTo
    $asksForWeeks = $requestedBounds.GestationWeeksFrom -or $requestedBounds.GestationWeeksTo
    $requestedSlug =
        if ($asksForWeights -and -not $asksForWeeks) { "$($requestedBounds.BirthWeightFrom)-$($requestedBounds.BirthWeightTo)-g" }
        elseif ($asksForWeeks -and -not $asksForWeights) { "$($requestedBounds.GestationWeeksFrom)-$($requestedBounds.GestationWeeksTo)-weeks" }
    if ($asksForWeights -or $asksForWeeks) {
        $requestedEdition = if ($referenceEditionSlugs -ccontains $requestedSlug) { $requestedSlug } else { 'other' }
    }
}

$editionTwinPaths = [ordered]@{}
if ($isDataFileMode) {
    # DataFile mode: data already exists, resolve its path. The provider's path, since R does not know a drive
    # that the caller made with New-PSDrive.
    $resolvedDataFilePath = (Resolve-Path -LiteralPath $DataFile).ProviderPath
    $jsonFilePath = $resolvedDataFilePath
    $needsJson = $false
    $jsonIntermediate = $false
    $backupFilePath = $null
    Write-Verbose "DataFile mode: rendering from $resolvedDataFilePath"
} else {
    # An online build acquires its dataset through R even when it asks for no
    # json output: the floor of contributing departments counts the dataset
    # before anything renders, and the render then shows the very dataset the
    # gate counted — one import either way. An acquired dataset that asked for
    # no json stays an intermediate, removed when the build ends clean.
    $needsJson = $true

    # The overall report carries no slug, in a set as in a build of its own; the
    # class and range editions carry theirs beside the stem.
    $jsonFilePath = Join-Path $outputDirPath "$reportNameStem$(& $editionNameSuffixOf $requestedEdition).json"
    # Of an edition set build, every dataset stands beside the reports as an output for the
    # upload and the audit: none of them is intermediate, whatever -OutputFormats asked for.
    $jsonIntermediate = $needsJson -and (-not $wantsJson) -and (-not $EditionSet)
    $backupFilePath = if ($backupDirPath) { Join-Path $backupDirPath "$reportNameStem.dataset.json.7z" } else { $null }
    $editionDatasetPaths = $null
    if ($EditionSet) {
        $editionDatasetPaths = [ordered]@{ overall = $jsonFilePath }
        foreach ($editionSlug in $referenceEditionSlugs) {
            $editionDatasetPaths[$editionSlug] = Join-Path $outputDirPath "$reportNameStem.$editionSlug.json"
        }
        if ($twinDirPath) {
            foreach ($editionSlug in $editionDatasetPaths.Keys) {
                $editionTwinPaths[$editionSlug] = Join-Path $twinDirPath "$reportNameStem.$editionSlug.UNWITHHELD-TWIN.json"
            }
        }
    }
}

# Snapshot the bound parameters in script scope — inside the Invoke-WithNeoIPCAuth
# scriptblock $PSBoundParameters is the scriptblock's own (empty) dictionary. Feeds the
# build report's reproducibility fields.
$paramSnapshot = Get-NeoIPCParameterSnapshot -BoundParameters $PSBoundParameters

$authForEnv = if ($isDataFileMode) { @{ AuthType = 'None' } }
else { Resolve-NeoIPCAuth -Token $Token -Scheme $Dhis2Scheme -Hostname $Dhis2Hostname -Port $Dhis2Port -ApiPath $Dhis2Path }

# Resolve the unified log verbosity from -Quiet / -Verbose / -Debug. It reaches
# the child processes two ways: the NEOIPC_LOG_LEVEL environment variable (read
# by the QMDs / neoipcr) and native --quiet/--verbose/--debug flags on the child
# commands. Snapshot the common-parameter flags and resolve the level (and the
# per-child flag arrays) here in the script scope; inside the
# Invoke-WithNeoIPCAuth scriptblock $PSBoundParameters is the scriptblock's own
# (empty) dictionary, so the scriptblock reads the resolved arrays via closure.
# By value, since -Verbose:$false names the parameter, too.
$debugRequested   = [bool]$PSBoundParameters['Debug']
$verboseRequested = [bool]$PSBoundParameters['Verbose']
# Snapshot whether the switches below were named at all, for the preset overrides in
# the render scriptblock below: there $PSBoundParameters is the scriptblock's own empty
# dictionary, so mere presence cannot be asked from inside it.
$hideIntroductionTextsRequested = $PSBoundParameters.ContainsKey('HideIntroductionTexts')
$hideMethodsTextsRequested = $PSBoundParameters.ContainsKey('HideMethodsTexts')
$includeSsiRateGroupsAndStrataRequested = $PSBoundParameters.ContainsKey('IncludeSsiRateGroupsAndStrata')
$logLevel =
    if ($Quiet) { 'quiet' }
    elseif ($debugRequested) { 'debug' }
    elseif ($verboseRequested) { 'verbose' }
    else { 'normal' }

# -Quiet silences everything below a warning. SilentlyContinue does not: it leaves
# Write-Host lines on screen, this script's own as well as the module functions'. Ignore
# silences the script's own, the build scriptblock below included; a module function's
# lines need -InformationAction Ignore at the call, which the render and report calls take
# from $moduleInformationAction.
$moduleInformationAction = 'SilentlyContinue'
if ($Quiet) {
    $VerbosePreference       = 'SilentlyContinue'
    $DebugPreference         = 'SilentlyContinue'
    $InformationPreference   = 'Ignore'
    $ProgressPreference      = 'SilentlyContinue'
    $moduleInformationAction = 'Ignore'
}

# Native verbosity flags for the child processes, derived from the same level.
$rscriptVerbosityArgs = switch ($logLevel) {
    'quiet'   { @('--quiet') }
    'verbose' { @('--verbose') }
    'debug'   { @('--debug') }
    default   { @() }
}
$quartoVerbosityArgs = switch ($logLevel) {
    'quiet'   { @('--quiet') }
    'verbose' { @('--log-level', 'info') }
    'debug'   { @('--log-level', 'debug') }
    default   { @() }
}

Invoke-WithNeoIPCAuth -Auth $authForEnv -ExtraEnvVars @{ 'LC_ALL' = $null; 'NEOIPC_BACKUP_PASSWORD' = $null; 'NEOIPC_LOG_LEVEL' = $logLevel } -ScriptBlock {

# The typed password reaches the data child in NEOIPC_BACKUP_PASSWORD, scoped to the call of that child
# by Use-ScopedEnvironment below, so it never stays in the session the build runs in.
$backupPassword = $null
if (-not $isDataFileMode -and $BackupDataset -and [string]::IsNullOrWhiteSpace($env:NEOIPC_BACKUP_PASSWORD)) {
    $secureBackupPassword = Read-Host -Prompt 'Backup password' -AsSecureString
    $backupPassword =
        [System.Net.NetworkCredential]::new('', $secureBackupPassword).Password
    if ([string]::IsNullOrWhiteSpace($backupPassword)) {
        throw 'The archive of -BackupDataset needs a password.'
    }
    # The command line of cmd, by which the data step starts 7-Zip on Windows, changes a password
    # with one of these, and the archive would not open with the one that was typed.
    if ($IsWindows -and $backupPassword -match '["%\r\n]|\\$') {
        throw 'On Windows, the password of the archive cannot contain a quotation mark ("), a percent sign (%), or a line break, or end in a backslash (\).'
    }
}

$qmdParams = @{}
# The preset seeds values for parameters this call does not name; the assignments that
# follow set every parameter given on the command line, so an explicit parameter wins
# over the preset's value for it. The two filter parameters below belong to the call
# itself and are set on every build, whatever any preset holds.
if ($presetParameters) {
    foreach ($presetParameter in $presetParameters.GetEnumerator()) {
        $qmdParams[$presetParameter.Key] = $presetParameter.Value
    }
}
if ($ReportingPeriodFrom -ne $null) {
    $qmdParams.reportingPeriodFrom = $ReportingPeriodFrom.ToString('yyyy-MM-dd', [cultureinfo]::InvariantCulture)
}
if ($ReportingPeriodTo -ne $null) {
    $qmdParams.reportingPeriodTo = $ReportingPeriodTo.ToString('yyyy-MM-dd', [cultureinfo]::InvariantCulture)
}
if ($BirthWeightFrom) { $qmdParams.birthWeightFrom = $BirthWeightFrom }
if ($BirthWeightTo) { $qmdParams.birthWeightTo = $BirthWeightTo }
if ($GestationWeeksFrom) { $qmdParams.gestationWeeksFrom = $GestationWeeksFrom }
if ($GestationWeeksTo) { $qmdParams.gestationWeeksTo = $GestationWeeksTo }
if ($ReportingCountries) { $qmdParams.reportingCountries = ($ReportingCountries -join ',') }
if ($validationExceptionPath) { $qmdParams.validationExceptionFile = $validationExceptionPath }
$qmdParams.testUnitFilter = (-not $IncludeTestUnits)
$qmdParams.defaultPatientFilter = (-not $IncludeNonCorePatients)
# The switch's bound value, not mere presence: -HideIntroductionTexts:$false names the
# parameter explicitly and must lift a preset's false, so the call wins in both directions.
if ($hideIntroductionTextsRequested) {
    $qmdParams['includeIntroductionTexts'] = if ($HideIntroductionTexts) { $false } else { $true }
}
if ($hideMethodsTextsRequested) {
    $qmdParams['includeMethodsTexts'] = if ($HideMethodsTexts) { $false } else { $true }
}
if ($includeSsiRateGroupsAndStrataRequested) {
    $qmdParams['includeSsiRateGroupsAndStrata'] = [bool]$IncludeSsiRateGroupsAndStrata
}
# Parameter binding is not case-sensitive, the report setup's comparison
# is: forward the lower-cased value it takes.
if ($InfectiousAgentRows) { $qmdParams['infectiousAgentRows'] = $InfectiousAgentRows.ToLowerInvariant() }
# The edition's DOI, the same in every locale; the report's citation prints it when
# present and omits the DOI clause when not.
if ($CitationDoi) { $qmdParams['citationDoi'] = $CitationDoi }
# The edition's label, likewise the same in every locale; it joins the citation's
# title only in the overall edition, which the report's setup decides.
if ($CitationEdition) { $qmdParams['citationEdition'] = $CitationEdition }
if ($CitationYear) { $qmdParams['citationYear'] = $CitationYear }
# The call's alone, whatever a preset holds, since the names of the files follow the call.
$qmdParams['reviewCopy'] = [bool]$ReviewCopy
$qmdParams['reviewCopyNote'] = $ReviewCopyNote
# The day in the names of the files, the same in every report of the build.
$qmdParams['reviewCopyDate'] = if ($ReviewCopy) { $scriptTimestamp.Substring(0, 10) }
# Parameter binding is not case-sensitive, the report setup's comparison is:
# forward the lower-cased values it takes.
if ($ConfidenceIntervals) {
    $qmdParams['includeConfidenceIntervals'] = ($ConfidenceIntervals | ForEach-Object { $_.ToLowerInvariant() }) -join ','
}

# Map user-friendly element names to internal Quarto metadata keys.
# Each element can map to multiple keys (e.g. a section includes its
# figures and tables together). Section introduction/methods texts are
# gated globally by -HideIntroductionTexts / -HideMethodsTexts, not per
# section.
$elementMapping = @{
    'PatientPopulation'                 = @('includeBirthWeightFigure',
                                            'includeGestationalAgeFigure')
    'NosocomialInfections'              = @('includeIncidenceDensityTable',
                                            'includeDeviceAssociatedIncidenceDensityTable')
    'InfectiousAgents'                  = @('includeAgentPerInfectionRateTable',
                                            'includeResistantPathogenInfectionRateTable')
    'RiskFactors'                       = @('includeRiskDensityRateTable')
    'Surgery'                           = @('includeSurgicalProcedureRateTable',
                                            'includeSsiRateTable')
    'ValidationSummary'                 = @('includeValidationSummaryTable')
    'BirthWeightDistribution'           = @('includeBirthWeightFigure')
    'GestationalAgeDistribution'        = @('includeGestationalAgeFigure')
    'IncidenceDensityRates'             = @('includeIncidenceDensityTable')
    'DeviceAssociatedRates'             = @('includeDeviceAssociatedIncidenceDensityTable')
    'AgentPerInfectionRates'            = @('includeAgentPerInfectionRateTable')
    'InfectiousAgentSpecies'            = @('includeInfectiousAgentSpeciesTable')
    'AntibioticResistanceRates'         = @('includeResistantPathogenInfectionRateTable')
    'OrganismResistanceRates'           = @('includeOrganismResistanceRateTable')
    'InfectiousAgentDetectionRates'     = @('includeInfectiousAgentDetectionRateTable')
    'ResistanceTestRates'               = @('includeAntibioticResistanceTestRateTable')
    'AntibioticUtilisationRates'        = @('includeAntibioticUtilisationTable')
    'RiskDensityRates'                  = @('includeRiskDensityRateTable')
    'SurgicalProcedureRates'            = @('includeSurgicalProcedureRateTable')
    'SurgicalSiteInfectionRates'        = @('includeSsiRateTable')
    'SecondaryBloodstreamInfectionRates' = @('includeSecondaryBsiRateTable')
}
$elementParameterNames = @($elementMapping.Values | ForEach-Object { $_ } | Select-Object -Unique)

# Apply per-element overrides on top of QMD defaults.
# -EnableElements forces listed elements ON; -DisableElements forces them OFF.
# Elements in neither list keep their QMD defaults (no -P flag emitted).
# If an element appears in both lists, -DisableElements wins (disables run second).
foreach ($element in $EnableElements) {
    foreach ($key in $elementMapping[$element]) {
        $qmdParams[$key] = $true
    }
}
foreach ($element in $DisableElements) {
    foreach ($key in $elementMapping[$element]) {
        $qmdParams[$key] = $false
    }
}

$errors = @()
$outputFiles = @()
# Locales whose render this build skipped, each with its reason, into the build report.
$skippedLocales = @()
$buildCompleted = $false
$startedAt = (Get-Date -AsUTC).ToString('o')
$totalSteps = 0
$completedSteps = 0
# One round per rendered edition: an -EditionSet build renders the overall edition and each class or
# range edition of the set, every other build one round with no edition. Built as a list because a
# one-element result of an if expression is unwrapped by assignment, which would leave the single
# round of a plain build as a bare $null that foreach iterates zero times.
$renderEditions = [System.Collections.Generic.List[object]]::new()
if ($EditionSet) {
    $renderEditions.Add('overall')
    foreach ($renderSlug in $referenceEditionSlugs) {
        $renderEditions.Add($renderSlug)
    }
} else {
    $renderEditions.Add($null)
}
if ($needsJson) { $totalSteps++ }
$totalSteps += ($renderFormats.Count * $OutputLocales.Count * $renderEditions.Count)

# The finally below reads these even when the build threw before they were
# assembled, so the variables must exist ahead of the try.
$editionReport = $null
$twinReport = $null
$datasetsGenerated = $false
# Why a single report, or its dataset alone, is not for publication.
$notForPublicationReason = $null
# The editions of a set that fewer departments contribute to than a published report needs, each with
# what to say of it.
$editionsBelowFloor = [ordered]@{}
$singleEdition = $requestedEdition

try {
    if ($needsJson) {
        $completedSteps++
        $percentComplete = if ($totalSteps -gt 0) { [int](100 * $completedSteps / $totalSteps) } else { 0 }
        Write-Progress -Activity 'Reference Report Build' -Status 'Generating JSON' -PercentComplete $percentComplete
        # In set mode one child call writes every edition's dataset, so the
        # confirmation names the set rather than one path of it.
        $generateTarget = if ($EditionSet) {
            "$($editionDatasetPaths.Count) edition datasets in $outputDirPath"
        } else {
            $jsonFilePath
        }
        if ($PSCmdlet.ShouldProcess($generateTarget, 'Generate reference data JSON')) {
            $jsonFilePath = & $markedDatasetPathOf $jsonFilePath
            if ($EditionSet) {
                foreach ($editionSlug in @($editionDatasetPaths.Keys)) {
                    $editionDatasetPaths[$editionSlug] = & $markedDatasetPathOf $editionDatasetPaths[$editionSlug]
                }
                Write-Verbose "Generating reference data JSON for $($editionDatasetPaths.Count) editions in $outputDirPath"
            } else {
                Write-Verbose "Generating reference data JSON: $jsonFilePath"
            }
            $rArgs = @('--vanilla', (Join-Path $reportDirPath 'Generate-ReferenceData.R'))
            if ($EditionSet) {
                # One R process, one import: the child cuts every edition from the whole-range
                # import itself and writes each edition's dataset to its named path.
                foreach ($editionEntry in $editionDatasetPaths.GetEnumerator()) {
                    $rArgs += @('--edition', "$($editionEntry.Key)=$($editionEntry.Value)")
                }
                foreach ($twinEntry in $editionTwinPaths.GetEnumerator()) {
                    $rArgs += @('--unwithheld-twin', "$($twinEntry.Key)=$($twinEntry.Value)")
                }
            } else {
                $rArgs += @('--file', $jsonFilePath)
            }
            $rArgs += $rscriptVerbosityArgs
            foreach ($kvp in $qmdParams.GetEnumerator()) {
                if (-not [string]::IsNullOrWhiteSpace([string]$kvp.Value)) {
                    $rArgs += @("--$($kvp.Key)", "$($kvp.Value)")
                }
            }
            if ($IncludeTestUnits) { $rArgs += '--includeTestUnits' }
            if ($IncludeNonCorePatients) { $rArgs += '--includeNonCorePatients' }
            if ($BackupDataset) { $rArgs += @('--backup-dataset', $backupFilePath) }
            if ($Dhis2Scheme) { $rArgs += @('--scheme', $Dhis2Scheme) }
            if ($Dhis2Hostname) { $rArgs += @('--host', $Dhis2Hostname) }
            if ($Dhis2Port) { $rArgs += @('--port', $Dhis2Port) }
            if ($Dhis2Path) { $rArgs += @('--path', $Dhis2Path) }
            $rResult = Use-ScopedEnvironment -Variables @{ NEOIPC_BACKUP_PASSWORD = $backupPassword } -ScriptBlock {
                Invoke-Rscript -Arguments $rArgs -Command $rscriptCmd -Description "Generate-ReferenceData.R" -InformationAction $moduleInformationAction
            }
            if ($rResult.Status -eq 'Error') {
                throw "Generate-ReferenceData.R failed (exit code $($rResult.ExitCode))."
            }
            $datasetsGenerated = $true
        } elseif (-not $WhatIfPreference) {
            Write-Warning 'The generation of the reference data was declined at the prompt, so this build has nothing to render.'
            return
        }
    }

    # The floor of contributing departments: pooled figures from a dataset built
    # by too few departments would show their own rates, not a reference, so a
    # build whose dataset falls below the floor warns with the count it found,
    # renders nothing, and its own finally reports it as cancelled. An online
    # -WhatIf preview has generated no dataset to count and previews as planned;
    # a -DataFile preview names a real file and counts it, which is the same read
    # the real build would make. -WhatIf over stale output of the same names
    # counts that dataset the same way, and cancels on it the same way.
    $floorDatasetPath = if ($isDataFileMode) { $resolvedDataFilePath } else { $jsonFilePath }
    $contributingDepartments = $null
    if (Test-Path -LiteralPath $floorDatasetPath) {
        $contributingDepartments = Get-NeoIPCReferenceDatasetDepartmentCount -DatasetFilePath $floorDatasetPath
    }
    $belowFloor = $null -ne $contributingDepartments -and $contributingDepartments -lt $minimumContributingDepartments
    if ($belowFloor) {
        $notForPublicationReason = "Fewer than {0} departments contribute to this dataset (found {1}). No Reference Report is published from so few, so do not publish the dataset." -f $minimumContributingDepartments, $contributingDepartments
    }

    # A class or range edition of a set falls below five contributing departments while the pooled
    # import still stands well above the floor. No Reference Report is published from so few, and
    # neoipcr counts such an edition among the parts of its division that print nothing: the others
    # withhold nothing for its sake, so that its figures can give theirs back. The set renders it all
    # the same, for a rehearsal to look at, and leaves its dataset the name that says it is not for
    # publication. The counts are read and assembled before the overall hard stop decides, so the
    # build report of a cancelled set names the counts the build had already read. Only then do the
    # other datasets take the names of their reports, all of them, so that a count that cannot be
    # read leaves no part of the set under those names.
    $editionReport = $null
    if ($EditionSet) {
        $editionReport = [ordered]@{}
        $overallEdition = [ordered]@{
            datasetFilePath = $editionDatasetPaths['overall']
        }
        if ($null -ne $contributingDepartments) {
            $overallEdition['contributingDepartments'] = $contributingDepartments
        }
        if ($belowFloor) { $overallEdition['notForPublication'] = $notForPublicationReason }
        $editionReport['overall'] = $overallEdition
        foreach ($editionSlug in $referenceEditionSlugs) {
            $editionDatasetPath = $editionDatasetPaths[$editionSlug]
            $editionEntry = [ordered]@{
                datasetFilePath = $editionDatasetPath
            }
            if (Test-Path -LiteralPath $editionDatasetPath) {
                $editionDepartments = Get-NeoIPCReferenceDatasetDepartmentCount -DatasetFilePath $editionDatasetPath
                $editionEntry['contributingDepartments'] = $editionDepartments
                if ($editionDepartments -lt $minimumContributingDepartments) {
                    $editionsBelowFloor[$editionSlug] = "Fewer than {0} departments contribute to the {1} edition (found {2}). No Reference Report is published from so few, and the other reports withhold nothing for its sake. Do not publish this report or its dataset: together with the others, it can give back figures that they withhold." -f $minimumContributingDepartments, $editionSlug, $editionDepartments
                    Write-Warning $editionsBelowFloor[$editionSlug]
                    $editionEntry['notForPublication'] = $editionsBelowFloor[$editionSlug]
                }
            }
            $editionReport[$editionSlug] = $editionEntry
        }
        if ($editionDois) {
            foreach ($editionSlug in @($editionReport.Keys)) {
                $editionReport[$editionSlug]['citationDoi'] = $editionDois[$editionSlug]
            }
        }
        if ($datasetsGenerated -and -not $belowFloor) {
            foreach ($editionName in @($editionDatasetPaths.Keys)) {
                if ($editionReport[$editionName]['contributingDepartments'] -ge $minimumContributingDepartments) {
                    $editionDatasetPaths[$editionName] = & $publishDataset $editionDatasetPaths[$editionName]
                    $editionReport[$editionName]['datasetFilePath'] = $editionDatasetPaths[$editionName]
                    if ($editionName -eq 'overall') { $jsonFilePath = $editionDatasetPaths[$editionName] }
                }
                $outputFiles += $editionDatasetPaths[$editionName]
                Write-Verbose "Generated output: $($editionDatasetPaths[$editionName])"
            }
        }
        if ($datasetsGenerated -and -not $belowFloor -and $editionTwinPaths.Count -gt 0) {
            # The twins stand in a field of their own, never among the outputs. The audit's
            # findings name withheld figures as the twins do, so its command writes them beside
            # the twins. It reads the reports that are published together, so one below the floor
            # is left out: with it, the audit would take figures for printed that nobody prints.
            # Where the overall floor cancels the set, there is nothing to audit.
            $quoteForCommand = { param($Text) "'" + ($Text -replace "'", "''") + "'" }
            $auditCommand = @('Rscript', '--vanilla', (& $quoteForCommand (Join-Path $PSScriptRoot 'Audit-WithheldRecoveries.R')))
            foreach ($editionName in $editionDatasetPaths.Keys) {
                if ($editionsBelowFloor.Contains($editionName)) { continue }
                $auditCommand += @('--edition', (& $quoteForCommand "$editionName=$($editionDatasetPaths[$editionName]),$($editionTwinPaths[$editionName])"))
            }
            $auditCommand += @('--identities', (& $quoteForCommand (Join-Path $PSScriptRoot 'audit-identities-example.R')))
            $auditCommand += @('--output', (& $quoteForCommand (Join-Path $twinDirPath "$reportNameStem.UNWITHHELD-audit-findings.csv")))
            $twinReport = [ordered]@{
                purpose = 'For the audit alone: these files hold the figures that the editions withhold. Never publish or upload them.'
                filePaths = $editionTwinPaths
                auditCommand = $auditCommand -join ' '
            }
        }
    }

    if ($belowFloor) {
        Write-Warning ("Fewer than {0} departments contribute to this build's dataset (found {1}); this build renders no Reference Report." -f $minimumContributingDepartments, $contributingDepartments)
        return
    }

    # A single report over the bounds of a class or range, or over the stored dataset of
    # one, is laid out as such a report in a set is, which its dataset decides: it holds
    # the same few tables, whatever the bounds. A preview under -WhatIf of a build that
    # has no dataset yet goes by the bounds of the call.
    if (-not $EditionSet -and (Test-Path -LiteralPath $floorDatasetPath)) {
        $singleEdition = Get-NeoIPCReferenceDatasetEdition -DatasetFilePath $floorDatasetPath -EditionTableFilePath (Join-Path $repoRootDirPath 'reports/common/reference-editions.R')
        # The report refuses such a dataset too, but only after Quarto has started.
        if ($singleEdition -eq 'unwithheld') {
            throw "The dataset '$floorDatasetPath' is an unwithheld twin: it holds the figures that the published reports withhold, for their audit alone. No report is rendered from it."
        }
        if (-not $isDataFileMode -and $singleEdition -ne $requestedEdition) {
            throw "The dataset of this build is not the one asked for: by its birth-weight and gestational-age bounds, the call was for '$requestedEdition', and the dataset is '$singleEdition'."
        }
        if ($datasetsGenerated) {
            if ($singleEdition -ne 'other') { $jsonFilePath = & $publishDataset $jsonFilePath }
            if (-not $jsonIntermediate) { $outputFiles += $jsonFilePath }
            Write-Verbose "Generated output: $jsonFilePath"
        }
    }
    if ($singleEdition -ne 'overall') {
        $editionPresetParameters = Get-NeoIPCReportPreset -PresetsFilePath (Join-Path $reportDirPath 'presets.json') -Name 'class-range-edition'
        if (@($elementParameterNames | Where-Object { $qmdParams[$_] -eq $true })) {
            Write-Warning "The report of a class or range prints the tables that its dataset holds and no other, so no table that -EnableElements or -Preset switches on is added to it."
        }
    }
    if ($singleEdition -eq 'other') {
        $notForPublicationReason = "This dataset of a birth-weight class or gestational-age range belongs to no published report, so nothing is withheld in it for the published ones' sake. Do not publish this report or its dataset: together with them, it can give back figures that they withhold."
        Write-Warning $notForPublicationReason
    }

    $quartoArgsCommon = @()
    $quartoArgsCommon += $quartoVerbosityArgs
    $outputDirRelative = [System.IO.Path]::GetRelativePath($reportDirPath, $outputDirPath)
    $quartoArgsCommon += @('--output-dir', $outputDirRelative)

    # The fallback render's title file, written the first time a locale needs it and
    # removed in the finally below; every fallback locale takes the same English
    # title, so one file serves the whole build. $titleWriteDecided latches the ask
    # for its write: whether to write it is the caller's decision once for the
    # build, not once per fallback locale.
    $titleMetadataPath = $null
    $titleWriteDecided = $false

    Push-Location -LiteralPath $reportDirPath
    try {
        # Each locale's language, source, and LC_ALL were resolved in the
        # pre-flight that refused a language the report has no source for,
        # before the auth and any render.
        foreach ($locale in $OutputLocales) {
            $profileName = $localeMeta[$locale].Language
            $qmdFileName = $localeMeta[$locale].QmdFileName
            # LC_ALL goes to the render's child processes for the duration of each
            # render: removed rather than left present and empty, so the QMD file
            # can set its own default LC_ALL.
            $lcAllForLocale = $localeMeta[$locale].LcAll

            # The citation names the report by its own title, which lives only in the
            # Quarto profile this render uses (no documented route reaches a profile's
            # merged front matter from an R chunk), so the title is read here and handed
            # to the render. Profiles come from the po4a path, and po4a writes none for a
            # locale still holding every string untranslated; such a locale renders its
            # strings in English anyway, but its document title lived in the absent
            # profile alone, so the fallback render is handed the English profile's title
            # as document title and citation title both, with a warning naming the locale.
            # The English profile is checked into the repository as the title's source,
            # and a checkout without it is broken: the build stops there rather than
            # leaving the citation silently out.
            # powershell-yaml parses the profile, the module the toolchain reads YAML with.
            Import-Module powershell-yaml -ErrorAction Stop
            $profileYamlPath = Join-Path $reportDirPath "_quarto-$profileName.yml"
            $titleFromEnglishProfile = $false
            if (-not (Test-Path -LiteralPath $profileYamlPath)) {
                Write-Warning ("The Quarto language profile '_quarto-{0}.yml' for locale '{1}' does not exist, so its document title and its citation take the English profile's title." -f $profileName, $locale)
                $titleFromEnglishProfile = $true
                $profileYamlPath = Join-Path $reportDirPath '_quarto-en.yml'
                if (-not (Test-Path -LiteralPath $profileYamlPath)) {
                    throw "The English Quarto profile '$profileYamlPath' does not exist; the citation needs its title."
                }
            }
            $profileTitle = (Get-Content -LiteralPath $profileYamlPath -Raw | ConvertFrom-Yaml)['title']
            $qmdParams['citationTitle'] = $profileTitle

            # The document title cannot reach the fallback render through a --metadata
            # pair: Quarto keeps a metadata name it does not consume itself out of its
            # own metadata and hands the pair to pandoc raw, so the title block and the
            # PDF take it but the HTML page title, which Quarto builds from its own
            # metadata, stays the input file's name. A metadata file joins Quarto's own
            # metadata the way a profile's own title: entry does, and all three titles
            # come out as the English render's. powershell-yaml quotes a value carrying ": " so
            # the YAML read keeps it one string, and the file is written LF, UTF-8
            # without a mark: ConvertTo-Yaml ends its lines with CRLF on Windows, where
            # every writer here is LF.
            if ($titleFromEnglishProfile -and -not $titleWriteDecided) {
                $titleWriteDecided = $true
                if ($PSCmdlet.ShouldProcess('the render title metadata file', 'Write')) {
                    $titleMetadataPath = Join-Path ([System.IO.Path]::GetTempPath()) ('neoipc-reference-title-{0}.yml' -f [guid]::NewGuid())
                    $titleYaml = (ConvertTo-Yaml ([ordered]@{ title = $profileTitle })) -replace "`r`n", "`n"
                    [System.IO.File]::WriteAllText($titleMetadataPath, $titleYaml, (New-Object System.Text.UTF8Encoding $false))
                }
            }
            if ($titleFromEnglishProfile -and -not $titleMetadataPath -and -not $WhatIfPreference) {
                # The caller declined the write, and this locale's document title lives
                # only in the profile po4a never wrote: rendering now would print the
                # report without a document title, the silent loss the file exists to
                # prevent. -WhatIf is exempt because the preview declines every write
                # and performs no render. This line is reached only by an answer of no
                # at the prompt; a host that cannot prompt throws inside ShouldProcess
                # instead, and that build is reported as failed by the catch.
                $reason = 'the render title metadata file was not written, so the report would print without its document title'
                $skippedLocales += [ordered]@{ locale = $locale; format = ''; reason = $reason }
                Write-Warning ("Skipping the render for locale '{0}': {1}." -f $locale, $reason)
                continue
            }

            foreach ($editionRound in $renderEditions) {
                # The class and range editions render with the edition preset seeded beneath every
                # $qmdParams entry — a parameter named on the command line, the -Preset's own, and the
                # filters the build forces all outrank it; the overall edition renders from $qmdParams
                # alone. One thing does not outrank the edition preset: an element switched on. The
                # dataset of a class or range holds only the tables its report prints, so a further
                # one would stop the render, and -EnableElements names the overall report's.
                $roundEdition = if ($null -ne $editionRound) { $editionRound } else { $singleEdition }
                $isClassOrRangeRound = $roundEdition -ne 'overall'
                $editionParams = @{}
                if ($isClassOrRangeRound) {
                    foreach ($presetParameter in $editionPresetParameters.GetEnumerator()) {
                        $editionParams[$presetParameter.Key] = $presetParameter.Value
                    }
                }
                foreach ($paramEntry in $qmdParams.GetEnumerator()) {
                    if ($isClassOrRangeRound -and $paramEntry.Value -eq $true -and $elementParameterNames -contains $paramEntry.Key) {
                        continue
                    }
                    $editionParams[$paramEntry.Key] = $paramEntry.Value
                }
                if ($EditionSet) {
                    # Each report cites its own DOI or none, whatever a preset carries.
                    $editionParams['citationDoi'] = if ($editionDois) { $editionDois[$editionRound] } else { $null }
                }
                $editionDataFile = if ($null -ne $editionRound) { $editionDatasetPaths[$editionRound] } else { $jsonFilePath }
                # The slug, or the words that the report is not for publication, mark the
                # report of a class or range off from the overall one, whose name has
                # neither.
                $editionNameSuffix = & $editionNameSuffixOf $roundEdition
                if ($editionsBelowFloor.Contains($roundEdition)) { $editionNameSuffix += & $editionNameSuffixOf 'other' }

                foreach ($format in $renderFormats) {
                    $completedSteps++
                    $percentComplete = if ($totalSteps -gt 0) { [int](100 * $completedSteps / $totalSteps) } else { 0 }
                    $renderLabel = if ($null -ne $editionRound) { "$format for $locale ($editionRound edition)" } else { "$format for $locale" }
                    Write-Progress -Activity 'Reference Report Build' `
                        -Status "Rendering $renderLabel" -PercentComplete $percentComplete
                    $outFileName = "${reportNameStem}${editionNameSuffix}.${locale}.${format}"
                    $outFilePath = Join-Path $outputDirPath $outFileName
                    $quartoArgs = @('render', $qmdFileName, '--profile', $profileName, '--to', $format, '-o', $outFileName)
                    # Quarto names an HTML report's figure files after the .qmd, not after the output,
                    # so the reports in one folder would all show the figures of the one rendered last.
                    if ($format -eq 'html') { $quartoArgs += '--embed-resources' }
                    if ($titleFromEnglishProfile -and $titleMetadataPath) {
                        # Quarto skips a --profile whose file does not exist without a word,
                        # and this locale's document title lived only there, so the fallback
                        # would render titleless without the title file written above; a
                        # locale that has its own profile takes its title from that file.
                        $quartoArgs += @('--metadata-file', $titleMetadataPath)
                    }
                    # All parameters via -P; Build-QmdParamPairs hands over a value only when
                    # it is neither null, empty, nor whitespace, the rule the JSON data step
                    # above applies unchanged, so both steps pass the same set (R reads params$,
                    # conditional blocks use cat() + when-meta="alwaysTrue" wrappers)
                    $quartoArgs += Build-QmdParamPairs -Values $editionParams
                    if ($needsJson -or $isDataFileMode) {
                        $quartoArgs += @('-P', "referenceDataFile:$(Format-QmdParamValue -Name referenceDataFile -Value $editionDataFile)")
                    }
                    if (-not $isDataFileMode) {
                        if ($Dhis2Scheme) { $quartoArgs += @('-P', "dhis2Scheme:$(Format-QmdParamValue -Name dhis2Scheme -Value $Dhis2Scheme)") }
                        if ($Dhis2Hostname) { $quartoArgs += @('-P', "dhis2Hostname:$(Format-QmdParamValue -Name dhis2Hostname -Value $Dhis2Hostname)") }
                        if ($Dhis2Port) { $quartoArgs += @('-P', "dhis2Port:$Dhis2Port") }
                        if ($Dhis2Path) { $quartoArgs += @('-P', "dhis2Path:$(Format-QmdParamValue -Name dhis2Path -Value $Dhis2Path)") }
                    }
                    $quartoArgs += $quartoArgsCommon
                    if ($PSCmdlet.ShouldProcess($outFilePath, "Render $renderLabel")) {
                        Write-Verbose "Rendering $renderLabel"
                        $renderResult = Use-ScopedEnvironment -Variables @{ LC_ALL = $lcAllForLocale } -ScriptBlock {
                            Invoke-QuartoRender -Arguments $quartoArgs -Description $renderLabel -InformationAction $moduleInformationAction
                        }
                        if ($renderResult.Status -eq 'Error') {
                            $errors += $renderResult.Messages
                            throw "Quarto render failed for $locale/$format."
                        }
                        $outputFiles += $outFilePath
                        Write-Verbose "Generated output: $outFilePath"
                    } elseif (-not $WhatIfPreference) {
                        # A declined render leaves no file, and the reader of a scheduled
                        # build has only the report to tell why: the decline is recorded as
                        # a skipped render, with its edition where the build has several.
                        # -WhatIf is exempt because the preview declines every render as
                        # its own manner, which is no skip.
                        $skippedRender = [ordered]@{ locale = $locale; format = $format; reason = "the $format render was declined at the prompt, so no file was written" }
                        if ($null -ne $editionRound) { $skippedRender['edition'] = $editionRound }
                        $skippedLocales += $skippedRender
                    }
                }
            }
        }
    }
    finally {
        Pop-Location
        if ($titleMetadataPath -and (Test-Path -LiteralPath $titleMetadataPath)) {
            Remove-Item -LiteralPath $titleMetadataPath -Force
        }
    }

    $buildCompleted = $true
}
catch {
    $errors += $_.Exception.Message
    Write-Error $_.Exception.Message
}
finally {
    # The intermediate dataset of a build that completed is removed; a cancelled
    # build keeps it, because the build report names its path as what the build
    # acquired and a below-floor operator needs it to inspect the count.
    if ($jsonIntermediate -and $buildCompleted -and $errors.Count -eq 0 -and (Test-Path -LiteralPath $jsonFilePath)) {
        if ($PSCmdlet.ShouldProcess($jsonFilePath, 'Remove intermediate JSON')) {
            # The end of this block names a file that stays.
            try {
                Remove-Item -LiteralPath $jsonFilePath -Force -ErrorAction Stop
            } catch {
                Write-Warning "The dataset '$jsonFilePath' cannot be removed: $($_.Exception.Message)"
            }
        }
    }

    Write-Progress -Activity 'Reference Report Build' -Completed

    $json = [ordered]@{
        filePath = if ($needsJson) { $jsonFilePath } else { $null }
        requested = $wantsJson
        intermediate = $jsonIntermediate
    }
    $backup = [ordered]@{
        enabled = [bool]$BackupDataset
        filePath = if ($BackupDataset) { $backupFilePath } else { $null }
    }
    $reportFilePath = if ($JsonReport) { $buildReportFilePath } else { $null }
    # A Reference build reports skippedLocales on every run, empty when it skipped
    # nothing: a reader finding no key cannot tell a clean build from a report written
    # before the field existed.
    $extraFields = [ordered]@{ skippedLocales = @($skippedLocales) }
    if ($ReviewCopy) { $extraFields['reviewCopy'] = $true }
    if ($null -ne $editionReport) {
        # editions maps each edition's slug to its dataset path and its
        # contributing-department count.
        $extraFields['editions'] = $editionReport
    }
    if ($null -ne $twinReport) { $extraFields['unwithheldTwins'] = $twinReport }
    if ($notForPublicationReason -and -not $EditionSet) { $extraFields['notForPublication'] = $notForPublicationReason }
    # What the build wrote and lists neither among its outputs nor as the twins of a finished set. The data
    # step removes its files when it fails, but not when it is stopped from outside.
    $leftTwins = if ($null -eq $twinReport) { @($editionTwinPaths.Values | Where-Object { Test-Path -LiteralPath $_ }) }
    $leftDatasets = if ($needsJson) {
        @(@($jsonFilePath) + @($editionDatasetPaths.Values) | Select-Object -Unique |
            Where-Object { $_ -and $outputFiles -notcontains $_ -and (Test-Path -LiteralPath $_) })
    }
    if ($leftTwins -or $leftDatasets) { $extraFields['leftBehind'] = @(@($leftDatasets) + @($leftTwins) | Where-Object { $_ }) }
    $buildReportArgs = @{
        Name                 = 'Reference Report Build'
        StartedAt            = $startedAt
        Errors               = $errors
        OutputFilePaths      = $outputFiles
        BuildCompleted       = $buildCompleted
        BuildReportFilePath  = $reportFilePath
        ScriptTimestamp      = $scriptTimestamp
        OutputDirPath        = $outputDirPath
        OutputLocales        = $OutputLocales
        OutputFormats        = $OutputFormats
        GeneratedDataFile    = $json
        Backup               = $backup
        ParameterHash        = $paramSnapshot.hash
        Parameters           = $paramSnapshot.source
        ExtraFields          = $extraFields
    }
    $status = Write-NeoIPCBuildReport @buildReportArgs -InformationAction $moduleInformationAction
    if ($null -ne $twinReport) {
        Write-Host "Unwithheld twins, in '$twinDirPath'. $($twinReport.purpose)"
        Write-Host 'The audit of the withheld figures:'
        Write-Host "  $($twinReport.auditCommand)"
    }
    if ($leftTwins) {
        Write-Warning "This build ended early and left files that hold withheld figures. Delete them: $($leftTwins -join ', ')"
    }
    if ($leftDatasets) {
        Write-Warning "This build leaves datasets that are none of its outputs. Publish none of them, and delete them once you have looked at them: $($leftDatasets -join ', ')"
    }
    # Repeated below the list of outputs, which names these files among the others.
    if ($notForPublicationReason) { Write-Warning $notForPublicationReason }
    foreach ($belowFloorNotice in $editionsBelowFloor.Values) { Write-Warning $belowFloorNotice }
    # Also of a build that failed after the archive was written.
    if ($BackupDataset -and (Test-Path -LiteralPath $backupFilePath)) {
        Write-Host "Archive with the records of every patient of the import: '$backupFilePath'. Never publish it."
    }

    if ($status -ne 'success') {
        exit 1
    }
}

} # end Invoke-WithNeoIPCAuth
