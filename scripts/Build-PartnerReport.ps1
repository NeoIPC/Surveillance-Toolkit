#!/usr/bin/env pwsh
#Requires -Version 7.6

<#
.SYNOPSIS
Batch-generate Partner Reports for one or more sites and languages.

.DESCRIPTION
This script fetches the department/site list from DHIS2, filters by a regex, and renders the Partner Report for each site and language using Quarto.
It requires a DHIS2 API token provided as the -Token parameter or via the NEOIPC_DHIS2_TOKEN environment variable (token can be a raw token or a file path containing the token).

In DataFile mode (-DataFile), the script renders a formatted report from a pre-computed partner data JSON file without needing network access.

.PARAMETER SiteCodeFilter
    A regular expression a department code must match, compared ignoring case as -match does, applied where
    the department list is read from DHIS2. Default '.+', every department in the hierarchy. When nothing
    matches, the build warns, reports itself cancelled, and ends with exit code 1. Online set.

.PARAMETER DataFile
    A pre-computed partner data JSON file — the json format of an online run — rendered into the report
    without any network access. DataFile set, which takes no online data parameters and refuses the json
    output format.

.PARAMETER OutputLocales
    Languages the report renders in, by default English; every site renders once per locale. Entries may
    also arrive comma-joined, are taken case-insensitively with the underscore and the hyphen spelled as
    one, and repeats collapse. The localized Quarto file is looked up by the locale's language; a language
    the report has no source for, or whose texts scripts/Invoke-Localization.ps1 -Update has not written,
    stops the build before any credential is asked for, anything is fetched, or anything renders, and the
    error names the languages the report has. A tag with a territory subtag (de-AT or de_AT) takes the
    source of its language and hands the children LC_ALL de_AT.UTF-8, composed from the tag's parts; the
    source pins its own language's LC_ALL, so the territory reaches the output file's name and the
    children, not the rendered report. File names carry the tag folded to one lower-cased spelling
    (de-AT and de_AT both name de_at). Tab-completion lists the languages the report builds in.

.PARAMETER Token
    DHIS2 personal access token, or the path of a file whose first line holds one. When empty, the
    environment variable NEOIPC_DHIS2_TOKEN is read instead; with no token at all, or with one that does
    not work, the build prompts for a DHIS2 username and password. Online set; DataFile mode needs no credentials.

.PARAMETER OutputDir
    Directory the reports, data files, and build report are written to. A relative path resolves against the
    caller's current location, a tilde at its start stands for the home folder, and the directory is created
    when it does not exist yet. Defaults to the report's _output directory.

.PARAMETER ReferenceDataFile
    Path to the reference data JSON passed to data generation and to the report as the reference data set the
    report compares against. Resolved against the caller's current location before the build enters the
    report directory.

.PARAMETER OverallReferenceDataFile
    Path to the overall reference's data JSON, of the same edition as -ReferenceDataFile, where that is the
    reference of a birth-weight class or gestational-age range. A department's figures that few of its infants
    carry take the network's design effects for their confidence intervals, which the reference of a class or
    range does not hold; the report compares with -ReferenceDataFile alone. Without it, such intervals can be
    too narrow, and the build warns. Resolved like -ReferenceDataFile, which it needs. Online set.

.PARAMETER ReportingPeriodFrom
    Earliest date of the reporting period: surveillance data before it stays out of the report. Passed to the
    data generation and the render alike.

.PARAMETER ReportingPeriodTo
    Latest date of the reporting period: surveillance data after it stays out of the report.

.PARAMETER BirthWeightFrom
    Minimal included birth weight.

.PARAMETER BirthWeightTo
    Maximal included birth weight.

.PARAMETER GestationWeeksFrom
    Minimal included gestational age, in weeks.

.PARAMETER GestationWeeksTo
    Maximal included gestational age, in weeks.

.PARAMETER IncludeNonCorePatients
    Include patients who do not meet the core inclusion criteria; without it the data covers only patients in
    the NEOIPC_CORE set.

.PARAMETER ValidationExceptionFile
    CSV file listing patients to include despite failed validation, passed to the data generation and the
    report. Resolved against the caller's current location. Without it, no list applies.

.PARAMETER IncludeTestData
    Include the patients of test departments in the report data; without it, patients of departments flagged
    as test units stay out of the dataset even where the department filter matched such a department.

.PARAMETER HideIntroductionTexts
    Leave the sections' introduction texts out of the rendered report.

.PARAMETER IncludeSsiRateGroupsAndStrata
    Show the surgical-site infection rate table's procedure-group rows, the infection-risk strata within
    them, and each group's remaining-procedures row beside the overall row and its depths it always renders;
    omitted, the table renders the overall row and its depths only.

.PARAMETER ConfidenceIntervals
    Which confidence intervals the report shows: all, none, or the families rate, pooled, and quartiles, one
    or more. Passed to the report as a comma-joined display mode; omitted, the report keeps its default of
    rate intervals.

.PARAMETER HideMethodsTexts
    Leave the sections' methods texts out of the rendered report.

.PARAMETER HideOutlierInterpretation
    Leave the interpretation text that accompanies flagged outliers out of the rendered report.

.PARAMETER OutputFormats
    Formats to produce, by default pdf. The pdf, html, and docx formats render the report once per site,
    locale, and format; json asks the data generation for each site's partner data without rendering —
    online mode only, refused with -DataFile.

.PARAMETER JsonReport
    Writes the build report as a JSON file into the output directory, named with the build's UTC start time.
    Without it, the build reports itself on the console only.

.PARAMETER Dhis2Scheme
    http or https for the DHIS2 requests of the build, by default https. The choice reaches the department
    list, the data generation, and the render alike. Online set.

.PARAMETER Dhis2Hostname
    The DHIS2 instance the build reads from: the given host, else the NEOIPC_DHIS2_HOST environment variable,
    else the NeoIPC production host. Online set.

.PARAMETER Dhis2Port
    Port of the DHIS2 instance, for one served on a non-default port. Defaults to the scheme's own port.
    Online set.

.PARAMETER Dhis2Path
    The API base path the report's R code reads the data from, and the last part of the key that keeps each
    instance's tab-completion cache apart. The site list is read from the instance's /api root whatever this
    says, as every read of the NeoIPC-Tools module is. Online set.

.PARAMETER Quiet
    Silences the build down to warnings: no line reaches the console, not the notices of what
    the build is generating, not the build summary the report writer prints — the verbose,
    debug, and information streams and the progress bar go quiet, and the R and Quarto children
    run with their quiet flags. Warnings and errors stay visible: a build that fails gives its
    reason on the error stream. Takes precedence over -Verbose and -Debug.

.PARAMETER WhatIf
    Shows each data generation per site and each render per site, locale, and format without running any of
    them, recording every planned step in the build report.

.PARAMETER Confirm
    Asks before each step: -Confirm asks for every one of them, -Confirm:$false answers for them. Without
    either the build never asks, as its confirm impact is Low.

.NOTES
- Cleans Quarto temporary files before each render to avoid cross-iteration contamination.
- Streams and parses Quarto output to detect and report errors and warnings.
- NEOIPCR_DEV_PATH must be set in the shell before starting the builder when a render is to
  read a neoipcr checkout: this builder starts its R generators with R --vanilla, which skips
  the user's .Renviron, and starts Quarto without it, so a variable set in .Renviron reaches
  the document and not the figures. Each render names in the build log which neoipcr it
  loaded.

.EXAMPLE
    .\Build-PartnerReport.ps1 -SiteCodeFilter 'NEO_.*' -OutputLocales @('en','de') -OutputDir 'C:\tmp\partner-reports' -ReferenceDataFile '2026-01-28_124237Z.Reference-Report.json' -IncludeNonCorePatients -Verbose

.EXAMPLE
    .\Build-PartnerReport.ps1 -DataFile 'partner-data.json' -OutputLocales @('en','de') -OutputFormats pdf -OutputDir 'C:\tmp\partner-reports' -Verbose
#>
[CmdletBinding(SupportsShouldProcess=$true, ConfirmImpact='Low', DefaultParameterSetName='Online')]
param(
    [ArgumentCompleter({
        param($commandName, $parameterName, $wordToComplete, $commandAst, $fakeBoundParameters)
        Import-Module (Join-Path $PSScriptRoot 'modules' 'NeoIPC-Tools') -Force -Verbose:$false
        $serverKey = Get-NeoIPCServerKey `
            -Scheme $fakeBoundParameters['Dhis2Scheme'] `
            -Hostname (Resolve-NeoIPCReportHostname -Hostname $fakeBoundParameters['Dhis2Hostname']) `
            -Port $fakeBoundParameters['Dhis2Port'] `
            -Path $fakeBoundParameters['Dhis2Path']
        $cacheFilePath = Join-Path $PSScriptRoot '..' 'data' $serverKey 'site-codes.txt'
        if (Test-Path -LiteralPath $cacheFilePath) {
            Get-Content -LiteralPath $cacheFilePath |
                Where-Object { $_ -like "$wordToComplete*" } |
                Sort-Object
        } else {
            $cacheBaseDirPath = Join-Path $PSScriptRoot '..' 'data'
            Get-ChildItem -LiteralPath $cacheBaseDirPath -Recurse -Filter 'site-codes.txt' -ErrorAction SilentlyContinue |
                Get-Content |
                Sort-Object -Unique |
                Where-Object { $_ -like "$wordToComplete*" }
        }
    })]
    [Parameter(ParameterSetName='Online', Position=0)]
    [string]
    $SiteCodeFilter = '.+',

    [Parameter(ParameterSetName='DataFile', Mandatory, Position=0)]
    [ValidateScript({ Test-Path -LiteralPath $_ })]
    [string]
    $DataFile,

    [ArgumentCompleter({
        param($commandName, $parameterName, $wordToComplete, $commandAst, $fakeBoundParameters)
        Import-Module (Join-Path $PSScriptRoot 'modules' 'NeoIPC-Tools') -Force -Verbose:$false
        Get-NeoIPCReportLanguages -ReportDirPath (Join-Path $PSScriptRoot '..' 'reports' 'Partner-Report') -BaseName 'Partner-Report' |
            Where-Object { $_ -like "$wordToComplete*" } |
            Sort-Object
    })]
    [Parameter(Position=1)]
    [string[]]
    $OutputLocales = @('en'),

    [Parameter(ParameterSetName='Online')]
    [string]
    $Token = $null,

    [Parameter()]
    [string]
    $OutputDir = $null,

    [Parameter()]
    [string]
    $ReferenceDataFile = $null,

    [Parameter(ParameterSetName='Online')]
    [string]
    $OverallReferenceDataFile = $null,

    [Parameter(ParameterSetName='Online')]
    [Nullable[System.DateOnly]]
    $ReportingPeriodFrom = $null,

    [Parameter(ParameterSetName='Online')]
    [Nullable[System.DateOnly]]
    $ReportingPeriodTo = $null,

    [Parameter(ParameterSetName='Online')]
    [Nullable[int]]
    $BirthWeightFrom = $null,

    [Parameter(ParameterSetName='Online')]
    [Nullable[int]]
    $BirthWeightTo = $null,

    [Parameter(ParameterSetName='Online')]
    [Nullable[int]]
    $GestationWeeksFrom = $null,

    [Parameter(ParameterSetName='Online')]
    [Nullable[int]]
    $GestationWeeksTo = $null,

    [Parameter(ParameterSetName='Online')]
    [switch]
    $IncludeNonCorePatients,

    [Parameter(ParameterSetName='Online')]
    [string]
    $ValidationExceptionFile,

    [Parameter(ParameterSetName='Online')]
    [switch]
    $IncludeTestData,

    [Parameter()]
    [switch]
    $HideIntroductionTexts,

    [Parameter()]
    [switch]
    $IncludeSsiRateGroupsAndStrata,

    [Parameter()]
    [ValidateSet('all', 'none', 'rate', 'pooled', 'quartiles')]
    [string[]]
    $ConfidenceIntervals,

    [Parameter()]
    [switch]
    $HideMethodsTexts,

    [Parameter()]
    [switch]
    $HideOutlierInterpretation,

    # Rows of the two tables of resistances by infectious agent: "groups",
    # the reporting groups of the released classification, or "ontology", the
    # full infectious-agent ontology. Omitted, "groups" renders, the report's
    # default. The infectious agents found have a table for each: the element
    # InfectiousAgentSpecies of -EnableElements adds the one of the ontology.
    [Parameter()]
    [ValidateSet('groups', 'ontology')]
    [string]
    $InfectiousAgentRows,

    [Parameter()]
    [ValidateSet('pdf','html','docx','json')]
    [string[]]
    $OutputFormats = @('pdf'),

    [Parameter()]
    [switch]
    $JsonReport,

    [Parameter(ParameterSetName='Online')]
    [string]
    $Dhis2Scheme = $null,

    [Parameter(ParameterSetName='Online')]
    [string]
    $Dhis2Hostname = $null,

    [Parameter(ParameterSetName='Online')]
    [Nullable[int]]
    $Dhis2Port = $null,

    # The API base path the report's R code reads the data from, and the last
    # part of the key that keeps each instance's tab-completion cache apart.
    # The site list is read from the instance's /api root whatever this says,
    # as every read of the NeoIPC-Tools module is.
    [Parameter(ParameterSetName='Online')]
    [string]
    $Dhis2Path = $null,

    # Elements to enable on top of the QMD defaults. Each listed element
    # has its visibility flag forced to true.
    [Parameter()]
    [ValidateSet(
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
    # has its visibility flag forced to false. If an element appears in
    # both -EnableElements and -DisableElements, -DisableElements wins.
    [Parameter()]
    [ValidateSet(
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
    [string[]]$DisableElements = @(),

    [switch]$Quiet
)

# Makes every refusal below final. Without it, a throw does not stop the build of a caller whose
# ErrorAction or session silences errors, and the build would go on with other settings than those asked
# for. Thrown again, a refusal also stops a script that calls this one, unless its session silences errors.
trap { throw $_ }
# An error that the build meets on its way is shown and cuts nothing short, whatever the caller does with errors:
# the build's status, its outputs, and the exit code follow it.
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

# --- Runtime validation ---
$isDataFileMode = $PSCmdlet.ParameterSetName -eq 'DataFile'

if ($isDataFileMode -and ($OutputFormats -contains 'json')) {
    throw "The 'json' format is not supported with -DataFile. The data file is already JSON."
}

# Separate json from Quarto-renderable formats
$wantsJson = $OutputFormats -contains 'json'
$renderFormats = @($OutputFormats | Where-Object { $_ -ne 'json' })

# Map user-friendly element names to internal Quarto parameter names
$elementMapping = @{
    'ValidationSummary' = 'includeValidationSummaryTable'
    'BirthWeightDistribution' = 'includeBirthWeightFigure'
    'GestationalAgeDistribution' = 'includeGestationalAgeFigure'
    'IncidenceDensityRates' = 'includeIncidenceDensityTable'
    'DeviceAssociatedRates' = 'includeDeviceAssociatedIncidenceDensityTable'
    'AgentPerInfectionRates' = 'includeAgentPerInfectionRateTable'
    'InfectiousAgentSpecies' = 'includeInfectiousAgentSpeciesTable'
    'AntibioticResistanceRates' = 'includeResistantPathogenInfectionRateTable'
    'OrganismResistanceRates' = 'includeOrganismResistanceRateTable'
    'InfectiousAgentDetectionRates' = 'includeInfectiousAgentDetectionRateTable'
    'ResistanceTestRates' = 'includeAntibioticResistanceTestRateTable'
    'AntibioticUtilisationRates' = 'includeAntibioticUtilisationTable'
    'RiskDensityRates' = 'includeRiskDensityRateTable'
    'SurgicalProcedureRates' = 'includeSurgicalProcedureRateTable'
    'SurgicalSiteInfectionRates' = 'includeSsiRateTable'
    'SecondaryBloodstreamInfectionRates' = 'includeSecondaryBsiRateTable'
}

# --- Start script ---
$wd = Get-Location
$reportDirPath = Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..' 'reports' 'Partner-Report')

# Resolve ReferenceDataFile if provided BEFORE changing directory
# ReferenceDataFile is relative to current directory; resolve it absolutely first,
# then make it relative to partnerReportDir for Quarto
$resolvedReferenceDataFilePath = $null
if ($ReferenceDataFile) {
    # Resolve absolute path from current directory. The provider's path, here and below, since R and Quarto do not
    # know a drive that the caller made with New-PSDrive.
    $absoluteRefFilePath = (Resolve-Path -LiteralPath $ReferenceDataFile -ErrorAction SilentlyContinue).ProviderPath
    if (-not $absoluteRefFilePath) {
        throw "Reference data file not found: $ReferenceDataFile"
    }

    # Convert to path relative to partnerReportDir for Quarto
    $resolvedReferenceDataFilePath = Resolve-Path -LiteralPath $absoluteRefFilePath -Relative -RelativeBasePath $reportDirPath
}

# The overall reference in the same two forms: absolute for the R script, relative to the
# report's directory for Quarto.
$absoluteOverallRefFilePath = $null
$resolvedOverallRefFilePath = $null
if ($OverallReferenceDataFile) {
    if (-not $ReferenceDataFile) {
        throw '-OverallReferenceDataFile lends its design effects to a comparison with the reference of a class or range, which -ReferenceDataFile names.'
    }
    $absoluteOverallRefFilePath = (Resolve-Path -LiteralPath $OverallReferenceDataFile -ErrorAction SilentlyContinue).ProviderPath
    if (-not $absoluteOverallRefFilePath) {
        throw "Overall reference data file not found: $OverallReferenceDataFile"
    }
    $resolvedOverallRefFilePath = Resolve-Path -LiteralPath $absoluteOverallRefFilePath -Relative -RelativeBasePath $reportDirPath
}

# Resolve DataFile if provided
$resolvedDataFilePath = $null
if ($DataFile) {
    $absoluteDataFilePath = (Resolve-Path -LiteralPath $DataFile -ErrorAction SilentlyContinue).ProviderPath
    if (-not $absoluteDataFilePath) {
        throw "Data file not found: $DataFile"
    }
    $resolvedDataFilePath = Resolve-Path -LiteralPath $absoluteDataFilePath -Relative -RelativeBasePath $reportDirPath
}

# Resolve ValidationExceptionFile BEFORE changing directory (relative to caller's CWD)
$resolvedValidationExceptionFilePath = $null
if ($ValidationExceptionFile) {
    $absolutePath = (Resolve-Path -LiteralPath $ValidationExceptionFile -ErrorAction SilentlyContinue).ProviderPath
    if (-not $absolutePath) {
        throw "Validation exception file not found: $ValidationExceptionFile"
    }
    $resolvedValidationExceptionFilePath = Resolve-Path -LiteralPath $absolutePath -Relative -RelativeBasePath $reportDirPath
}

# One list from whatever the request was shaped like, ahead of every count, name,
# and entry below: comma-joined entries are as many tags, and one tag named twice
# renders one report, not one per spelling.
$OutputLocales = Resolve-NeoIPCLocaleList -Locale $OutputLocales

# A language a report has no source for is refused here, ahead of the auth that
# may ask for a user name and a password and of every render. One entry per
# asked-for locale: the language the render's --profile and the source choice
# follow, the source file, and the POSIX LC_ALL name Split-NeoIPCLocale composed
# for the tag, for the render's children.
$localeMeta = [ordered]@{}
foreach ($locale in $OutputLocales) {
    $oneParts = Split-NeoIPCLocale -Locale $locale
    $localeMeta[$locale] = @{
        Language     = $oneParts.Language
        QmdFilePath  = Resolve-NeoIPCLocaleQmd -ReportDirPath $reportDirPath -BaseName 'Partner-Report' -Locale $locale
        LcAll        = $oneParts.LcAll
    }
}

# Resolve OutputDir BEFORE changing directory (it's relative to the caller's CWD)
# and behind the locale refusals above, so a build the languages refuse leaves no
# output folder behind.
$outputDirPath = $null
if ($OutputDir) {
    $outputDirPath = Resolve-NeoIPCReportFolder -Path $OutputDir
    Initialize-NeoIPCReportFolder -Path $outputDirPath -Parameter '-OutputDir' -WhatIf:$WhatIfPreference
}

# In DataFile mode no DHIS2 auth is needed, but we still scope LC_ALL.
# Pass a dummy auth hashtable that clears env vars without setting new ones.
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
# Snapshot whether the switches below were named at all, for the forwarding to the
# children in the scriptblock below: there $PSBoundParameters is the scriptblock's
# own empty dictionary, so mere presence cannot be asked from inside it.
$hideIntroductionTextsRequested = $PSBoundParameters.ContainsKey('HideIntroductionTexts')
$includeSsiRateGroupsAndStrataRequested = $PSBoundParameters.ContainsKey('IncludeSsiRateGroupsAndStrata')
$hideMethodsTextsRequested = $PSBoundParameters.ContainsKey('HideMethodsTexts')
$hideOutlierInterpretationRequested = $PSBoundParameters.ContainsKey('HideOutlierInterpretation')
$includeNonCorePatientsRequested = $PSBoundParameters.ContainsKey('IncludeNonCorePatients')
$includeTestDataRequested = $PSBoundParameters.ContainsKey('IncludeTestData')
$logLevel =
    if ($Quiet) { 'quiet' }
    elseif ($debugRequested) { 'debug' }
    elseif ($verboseRequested) { 'verbose' }
    else { 'normal' }

# -Quiet silences everything below a warning. SilentlyContinue does not: it leaves
# Write-Host lines on screen, this script's own as well as the module functions'. Ignore
# silences the script's own, the build scriptblock below included; a module function's
# lines need -InformationAction Ignore at the call, which the data step, the render, and the
# report call take from $moduleInformationAction.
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

# Snapshot the bound parameters in script scope — inside the Invoke-WithNeoIPCAuth
# scriptblock $PSBoundParameters is the scriptblock's own (empty) dictionary. Feeds the
# build report's reproducibility fields.
$paramSnapshot = Get-NeoIPCParameterSnapshot -BoundParameters $PSBoundParameters

Invoke-WithNeoIPCAuth -Auth $authForEnv -ExtraEnvVars @{ 'LC_ALL' = $null; 'NEOIPC_LOG_LEVEL' = $logLevel } -ScriptBlock {

# Prepare build tracking before try block so variables are always initialized,
# even if an early exception (e.g. auth failure) skips the rest of the try body
$errors = @()
$outputFiles = @()
$buildCompleted = $false
$startedAt = (Get-Date -AsUTC).ToString('o')
$scriptTimestamp = [datetime]::UtcNow.ToString("yyyy-MM-dd_HHmmss'Z'", [cultureinfo]::InvariantCulture)
$buildLog = @()
$totalSteps = 0
$completedSteps = 0

try {
    Set-Location -LiteralPath $reportDirPath

    if ($isDataFileMode) {
        # DataFile mode: no auth, no department fetch
        # Extract unit codes from the serialized R object's metadata via a temp script
        $dataFilePathForR = $absoluteDataFilePath -replace '\\', '/'
        $tempRFilePath = [System.IO.Path]::GetTempFileName() -replace '\.tmp$', '.R'
        try {
            # Not Set-Content: it appends [Environment]::NewLine after the string it is given, while
            # the here-string's own newlines come from this file (LF). On Windows that produced a
            # genuinely MIXED file — LF throughout the body, CRLF at the end — which is the state
            # that is corrupt rather than merely wrong. WriteAllText writes the text verbatim.
            $rScript = @"
x <- jsonlite::unserializeJSON(readChar('$dataFilePathForR', file.info('$dataFilePathForR')`$size))
if (inherits(x, 'neoipcr_bnch_ds')) {
  cat(paste(x`$metadata`$own`$dataset_options`$department_filter, collapse = ','))
} else if (inherits(x, 'neoipcr_rep_ds')) {
  cat(paste(x`$metadata`$dataset_options`$department_filter, collapse = ','))
} else {
  stop('Unknown data type in file')
}
"@
            [System.IO.File]::WriteAllText($tempRFilePath, (($rScript -replace "`r`n", "`n") + "`n"), [System.Text.UTF8Encoding]::new($false))
            $siteString = & Rscript --vanilla $tempRFilePath 2>$null
        } finally {
            Remove-Item -LiteralPath $tempRFilePath -ErrorAction SilentlyContinue
        }
        if (-not $siteString) {
            throw "Could not extract unit codes from data file: $DataFile"
        }
        $siteCodes = @($siteString -split ',')
        Write-Verbose "DataFile mode: rendering from $DataFile (sites: $($siteCodes -join ', '))"
    } else {
        # Online mode: auth already resolved as $authForEnv above
        $auth = $authForEnv

        # Fetch departments
        $deptArgs = @{ Auth = $auth; SiteCodeFilter = $SiteCodeFilter }
        if ($Dhis2Scheme) { $deptArgs.Scheme = $Dhis2Scheme }
        if ($Dhis2Hostname) { $deptArgs.Hostname = $Dhis2Hostname }
        if ($Dhis2Port) { $deptArgs.Port = $Dhis2Port }
        $siteCodes = Get-NeoIPCDepartments @deptArgs

        if (-not $siteCodes -or $siteCodes.Count -eq 0) {
            Write-Warning "No sites matched filter '$SiteCodeFilter'. Nothing to do.";
            return
        }
    }

    # The class or range compared with, which tells apart the files of one department's reports against
    # several references. A stored comparison holds its own reference, and the report prints that one.
    $editionTableFilePath = Join-Path $reportDirPath '..' 'common' 'reference-editions.R'
    $referenceName = if ($isDataFileMode) { Get-NeoIPCComparedReferenceName -DatasetFilePath $absoluteDataFilePath -EditionTableFilePath $editionTableFilePath } else { 'none' }
    if ($referenceName -eq 'none' -and $ReferenceDataFile) {
        $referenceName = Get-NeoIPCComparedReferenceName -DatasetFilePath $absoluteRefFilePath -EditionTableFilePath $editionTableFilePath
    }
    $referenceSuffix = if ($referenceName -in 'none', 'overall') { '' } else { ".$referenceName" }

    # $outputDirPath already resolved before Set-Location

    # Step counts depend on $siteCodes which is resolved inside the try block
    if ($wantsJson -and -not $isDataFileMode) { $totalSteps += $siteCodes.Count }
    if ($renderFormats.Count -gt 0) { $totalSteps += ($siteCodes.Count * $OutputLocales.Count * $renderFormats.Count) }

    # --- JSON data generation (Online mode only) ---
    if ($wantsJson -and -not $isDataFileMode) {
        $rscriptCmd = Get-Command -Name Rscript -ErrorAction SilentlyContinue
        if (-not $rscriptCmd) {
            throw 'Rscript not found in PATH.'
        }

        foreach ($siteCode in $siteCodes) {
            $jsonFileName = "${scriptTimestamp}_NeoIPC-Surveillance-Partner-Data_${siteCode}${referenceSuffix}.json"
            $jsonOutFilePath = if ($outputDirPath) {
                Join-Path $outputDirPath $jsonFileName
            } else {
                Join-Path $reportDirPath '_output' $jsonFileName
            }

            $currentEntry = New-NeoIPCBuildStep -SiteCode $siteCode -OutputFormat 'json' -OutputFileName $jsonFileName

            $completedSteps++
            $pct = if ($totalSteps -gt 0) { [int](100 * $completedSteps / $totalSteps) } else { 0 }
            Write-Progress -Activity 'Partner Report Build' -Status "Generating JSON for $siteCode" -PercentComplete $pct

            if ($PSCmdlet.ShouldProcess($jsonOutFilePath, "Generate partner data JSON for $siteCode")) {
                Write-Host "Generating partner data JSON for $siteCode..."
                $rArgs = @('--vanilla', (Join-Path $reportDirPath 'Generate-PartnerData.R'),
                           '--file', $jsonOutFilePath, '--unitCodes', $siteCode)
                if ($resolvedReferenceDataFilePath) {
                    # Resolve to absolute path for R script (it doesn't run from partnerReportDir)
                    $absRefFilePathForR = Join-Path $reportDirPath $resolvedReferenceDataFilePath
                    $rArgs += @('--referenceDataFile', $absRefFilePathForR)
                }
                if ($absoluteOverallRefFilePath) { $rArgs += @('--overallReferenceDataFile', $absoluteOverallRefFilePath) }
                if ($ReportingPeriodFrom -ne $null) { $rArgs += @('--reportingPeriodFrom', $ReportingPeriodFrom.ToString('yyyy-MM-dd', [cultureinfo]::InvariantCulture)) }
                if ($ReportingPeriodTo -ne $null) { $rArgs += @('--reportingPeriodTo', $ReportingPeriodTo.ToString('yyyy-MM-dd', [cultureinfo]::InvariantCulture)) }
                if ($BirthWeightFrom -ne $null) { $rArgs += @('--birthWeightFrom', $BirthWeightFrom) }
                if ($BirthWeightTo -ne $null) { $rArgs += @('--birthWeightTo', $BirthWeightTo) }
                if ($GestationWeeksFrom -ne $null) { $rArgs += @('--gestationWeeksFrom', $GestationWeeksFrom) }
                if ($GestationWeeksTo -ne $null) { $rArgs += @('--gestationWeeksTo', $GestationWeeksTo) }
                # The bound value travels as an explicit word, which Generate-PartnerData.R's
                # as_bool reads; a named switch never rides on the flag's bare presence.
                if ($includeNonCorePatientsRequested) { $rArgs += @('--includeNonCorePatients', $(if ($IncludeNonCorePatients) { 'true' } else { 'false' })) }
                if ($includeTestDataRequested) { $rArgs += @('--includeTestData', $(if ($IncludeTestData) { 'true' } else { 'false' })) }
                if ($resolvedValidationExceptionFilePath) {
                    $absVefFilePathForR = Join-Path $reportDirPath $resolvedValidationExceptionFilePath
                    $rArgs += @('--validationExceptionFile', $absVefFilePathForR)
                }
                if ($Dhis2Scheme) { $rArgs += @('--scheme', $Dhis2Scheme) }
                if ($Dhis2Hostname) { $rArgs += @('--host', $Dhis2Hostname) }
                if ($Dhis2Port) { $rArgs += @('--port', $Dhis2Port) }
                if ($Dhis2Path) { $rArgs += @('--path', $Dhis2Path) }
                $rArgs += $rscriptVerbosityArgs

                $rResult = Invoke-Rscript -Arguments $rArgs -Command $rscriptCmd -Description "Generate-PartnerData.R ($siteCode)" -InformationAction $moduleInformationAction

                $currentEntry = $currentEntry | Complete-NeoIPCBuildStep -Result $rResult
                if ($rResult.Status -eq 'Success') {
                    Write-Host "done." -ForegroundColor Green
                    $outputFiles += $jsonOutFilePath
                } else {
                    $errMsg = "Generate-PartnerData.R failed (exit code $($rResult.ExitCode)) for site $siteCode."
                    Write-Error $errMsg
                    $errors += $errMsg
                }
            } else {
                $currentEntry = $currentEntry | Complete-NeoIPCBuildStep -Messages @("WhatIf: would generate partner data JSON for $siteCode")
            }

            $buildLog += $currentEntry
        }
    }

    # --- Quarto rendering (if any renderable formats requested) ---
    if ($renderFormats.Count -gt 0) {
        # Check Quarto once before iterating (time-consuming; no need to repeat)
        try {
            Test-QuartoInstallation
        }
        catch {
            throw "Quarto checks failed: $($_.Exception.Message)"
        }

        # Loop by locale and site. Each locale's parts, source, and LC_ALL were
        # resolved in the pre-flight above, which refused a language the report
        # has no source for before anything was fetched or rendered.
        foreach ($locale in $OutputLocales) {
            $lang = $localeMeta[$locale].Language
            $qmdFilePath = $localeMeta[$locale].QmdFilePath
            $lcAllForLocale = $localeMeta[$locale].LcAll

            foreach ($siteCode in $siteCodes) {
                Write-Host "Generating partner report for $siteCode (locale: $locale)..."

                # Build -P parameter list (only supported QMD params)
                $qmdParams = @{}

                $qmdParams['unitCodes'] = $siteCode

                if ($isDataFileMode) {
                    # DataFile mode: pass data file to QMD
                    $qmdParams['partnerDataFile'] = $resolvedDataFilePath
                } else {
                    # Online mode: pass data params
                    if ($ReportingPeriodFrom -ne $null) { $qmdParams['reportingPeriodFrom'] = $ReportingPeriodFrom.ToString('yyyy-MM-dd', [cultureinfo]::InvariantCulture) }
                    if ($ReportingPeriodTo -ne $null) { $qmdParams['reportingPeriodTo'] = $ReportingPeriodTo.ToString('yyyy-MM-dd', [cultureinfo]::InvariantCulture) }
                    if ($BirthWeightFrom -ne $null) { $qmdParams['birthWeightFrom'] = $BirthWeightFrom }
                    if ($BirthWeightTo -ne $null) { $qmdParams['birthWeightTo'] = $BirthWeightTo }
                    if ($GestationWeeksFrom -ne $null) { $qmdParams['gestationWeeksFrom'] = $GestationWeeksFrom }
                    if ($GestationWeeksTo -ne $null) { $qmdParams['gestationWeeksTo'] = $GestationWeeksTo }
                    if ($includeNonCorePatientsRequested) {
                        $qmdParams['includeNonCorePatients'] = [bool]$IncludeNonCorePatients
                    }
                    if ($includeTestDataRequested) {
                        $qmdParams['includeTestData'] = [bool]$IncludeTestData
                    }
                    if ($resolvedValidationExceptionFilePath) { $qmdParams['validationExceptionFile'] = $resolvedValidationExceptionFilePath }
                    if ($Dhis2Scheme) { $qmdParams['dhis2Scheme'] = $Dhis2Scheme }
                    if ($Dhis2Hostname) { $qmdParams['dhis2Hostname'] = $Dhis2Hostname }
                    if ($Dhis2Port) { $qmdParams['dhis2Port'] = $Dhis2Port }
                    if ($Dhis2Path) { $qmdParams['dhis2Path'] = $Dhis2Path }
                }

                if ($resolvedReferenceDataFilePath) { $qmdParams['referenceDataFile'] = $resolvedReferenceDataFilePath }
                if ($resolvedOverallRefFilePath) { $qmdParams['overallReferenceDataFile'] = $resolvedOverallRefFilePath }
                # The switch's bound value, not mere presence: -HideIntroductionTexts:$false
                # names the parameter explicitly and must forward the keeping value rather
                # than be ignored, so the call wins in both directions.
                if ($hideIntroductionTextsRequested) {
                    $qmdParams['includeIntroductionTexts'] = if ($HideIntroductionTexts) { $false } else { $true }
                }
                # Parameter binding is not case-sensitive, the report setup's
                # comparison is: forward the lower-cased values it takes.
                if ($ConfidenceIntervals) { $qmdParams['includeConfidenceIntervals'] = ($ConfidenceIntervals | ForEach-Object { $_.ToLowerInvariant() }) -join ',' }
                if ($hideMethodsTextsRequested) {
                    $qmdParams['includeMethodsTexts'] = if ($HideMethodsTexts) { $false } else { $true }
                }
                if ($includeSsiRateGroupsAndStrataRequested) {
                    $qmdParams['includeSsiRateGroupsAndStrata'] = [bool]$IncludeSsiRateGroupsAndStrata
                }
                # Parameter binding is not case-sensitive, the report setup's
                # comparison is: forward the lower-cased value it takes.
                if ($InfectiousAgentRows) { $qmdParams['infectiousAgentRows'] = $InfectiousAgentRows.ToLowerInvariant() }
                if ($hideOutlierInterpretationRequested) {
                    $qmdParams['includeOutlierInterpretation'] = if ($HideOutlierInterpretation) { $false } else { $true }
                }

                # Apply per-element overrides on top of QMD defaults.
                # -EnableElements forces listed elements ON; -DisableElements forces them OFF.
                # Elements in neither list keep their QMD defaults (no -P flag emitted).
                # If an element appears in both lists, -DisableElements wins (disables run second).
                foreach ($element in $EnableElements) {
                    $qmdParams[$elementMapping[$element]] = $true
                }
                foreach ($element in $DisableElements) {
                    $qmdParams[$elementMapping[$element]] = $false
                }

                $paramPairs = Build-QmdParamPairs -Values $qmdParams

                # For each requested output format, render a report
                foreach ($format in $renderFormats) {
                    # QUARTO requires the -o value to be filename-only (no path component). Use GetFileName just to be safe.
                    $outFileName = [System.IO.Path]::GetFileName("${scriptTimestamp}_NeoIPC-Surveillance-Partner-Report_${siteCode}${referenceSuffix}.${locale}.${format}")

                    # Prepare log entry for this run/format
                    $currentEntry = New-NeoIPCBuildStep -SiteCode $siteCode -OutputLocale $lang -OutputFormat $format -OutputFileName $outFileName -QmdFilePath $qmdFilePath -QmdParams $qmdParams

                    # Build Quarto argument list for this format
                    $quartoArgs = @('render', '--profile', $lang, $qmdFilePath, '--to', $format, '-o', $outFileName)
                    # Quarto names an HTML report's figure files after the .qmd, not after the
                    # output, so the reports of several departments in one folder would all show
                    # the figures of the department rendered last.
                    if ($format -eq 'html') { $quartoArgs += '--embed-resources' }
                    if ($outputDirPath) {
                        $quartoArgs += '--output-dir'
                        $quartoArgs += $outputDirPath
                    }

                    # All parameters via -P (R reads params$, conditional
                    # blocks use cat() + when-meta="alwaysTrue" wrappers)
                    $quartoArgs += $paramPairs
                    $quartoArgs += $quartoVerbosityArgs

                    # Render (or report) - respect WhatIf via ShouldProcess
                    $completedSteps++
                    $pct = if ($totalSteps -gt 0) { [int](100 * $completedSteps / $totalSteps) } else { 0 }
                    Write-Progress -Activity 'Partner Report Build' -Status "Rendering $format for $siteCode ($lang)" -PercentComplete $pct

                    $target = "$outFileName for site $siteCode (lang: $lang, format: $format)"
                    if ($PSCmdlet.ShouldProcess($target, "Render Partner Report")) {
                        $result = Use-ScopedEnvironment -Variables @{ LC_ALL = $lcAllForLocale } -ScriptBlock {
                            Invoke-QuartoRender -Arguments $quartoArgs -Description $target -InformationAction $moduleInformationAction
                        }
                        $currentEntry = $currentEntry | Complete-NeoIPCBuildStep -Result $result
                        if ($result.Status -eq 'Success') {
                            $outFilePath = if ($outputDirPath) { Join-Path $outputDirPath $outFileName } else { Join-Path $reportDirPath '_output' $outFileName }
                            $outputFiles += $outFilePath
                        }
                        else {
                            $errMsg = "Quarto returned exit code $($result.ExitCode) for site $siteCode (lang: $lang, format: $format)."
                            Write-Error $errMsg
                            $errors += $errMsg
                        }
                    }
                    else {
                        # WhatIf / dry-run: report planned action
                        Write-Host "WhatIf: would render $target" -ForegroundColor DarkYellow
                        $currentEntry.status = 'planned'
                        $currentEntry.messages += "WhatIf: would render $target"
                        $currentEntry.messages += "Params: $(ConvertTo-Json -Depth 3 $qmdParams | Out-String)"
                    }

                    # Add current entry to aggregated log
                    $buildLog += $currentEntry
                }
            }
        }
    }


    $buildCompleted = $true
}
catch {
    $errors += $_.Exception.Message
    Write-Error $_.Exception.Message
}
finally {
    Set-Location -LiteralPath $wd

    Write-Progress -Activity 'Partner Report Build' -Completed

    $buildReportDirPath = if ($outputDirPath) { $outputDirPath } else { Join-Path $reportDirPath '_output' }
    $buildReportFilePath = Join-Path $buildReportDirPath "${scriptTimestamp}_NeoIPC-Surveillance-Partner-Report-Build.json"
    $reportFilePath = if ($JsonReport) { $buildReportFilePath } else { $null }
    $status = Write-NeoIPCBuildReport -Name 'Partner Report Build' -StartedAt $startedAt `
        -Errors $errors -OutputFilePaths $outputFiles -BuildCompleted $buildCompleted `
        -BuildReportFilePath $reportFilePath `
        -ScriptTimestamp $scriptTimestamp -OutputDirPath $buildReportDirPath `
        -SiteCodes $siteCodes -OutputLocales $OutputLocales -OutputFormats $OutputFormats `
        -ParameterHash $paramSnapshot.hash -Parameters $paramSnapshot.source `
        -BuildSteps $buildLog `
        -InformationAction $moduleInformationAction

    if ($status -ne 'success') {
        exit 1
    }
}

} # end Invoke-WithNeoIPCAuth
