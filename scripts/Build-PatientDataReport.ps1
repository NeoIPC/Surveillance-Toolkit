#!/usr/bin/env pwsh
#Requires -Version 7.6

<#
.SYNOPSIS
    Renders the Patient Data Report for a single patient — the GDPR Article 15(3) subject-access output.

.DESCRIPTION
    Wrapper around the Patient-Data-Report Quarto report. It resolves DHIS2 credentials through the shared
    auth helper, exports that one patient's records, and drives the render, emitting a build report
    alongside the output.

    Scope is deliberately one patient: this exists to answer a data-subject access request, so the report
    covers exactly the records of the identified patient and nothing else.

    A record can hold free-text notes on its stays and forms. Notes are staff text and can name other
    people, whose rights limit what the copy may contain (Article 15, paragraph 4), so a build whose child
    reports notes on the record raises one warning to whoever hands the copy out, asking them to read every
    note first. -Quiet keeps the warning, since everything below a warning is silenced and the notes must be
    read regardless; -JsonReport records the number of notes, and -WhatIf never reaches either.

.PARAMETER PatientId
    The NeoIPC patient identifier whose records the report covers.

.PARAMETER DepartmentCode
    Code of the department the patient is under surveillance in; the records are read for that department.
    Tab-completion offers the department codes of the instance being built against.

.PARAMETER OutputFormat
    pdf, html, or json, by default pdf. The json format does not render: it exports the patient's records
    through the data generation script instead.

.PARAMETER OutputLocale
    Language the report renders in, by default English. The localized Quarto file is looked up by the
    locale's language and falls back to the base one; a locale with a territory subtag (de_AT) additionally
    sets the render child's LC_ALL to that locale's UTF-8 form. The json export carries no report text and
    ignores this. Tab-completion lists the locales the report ships.

.PARAMETER Token
    DHIS2 personal access token, or the path of a file whose first line holds one. When empty, the
    environment variable NEOIPC_DHIS2_TOKEN is read instead; with no token at all, or with one that does
    not work, the build prompts for a DHIS2 username and password.

.PARAMETER Quiet
    Silences the build down to warnings: no line reaches the console, not the notices of what
    the build is generating, not the build summary the report writer prints — the verbose,
    debug, and information streams and the progress bar go quiet, and the R child runs with
    its quiet flag. Quarto's lines are neither shown nor kept, and the
    render is not asked to be quiet itself: under Quarto's quiet flag a render that succeeds
    drops the engine's messages, and the warning that the copy of a record with notes carries
    rides on those messages. Warnings and errors stay visible: a build that fails gives its
    reason on the error stream. Takes precedence over -Verbose and -Debug.

.PARAMETER JsonReport
    Writes the build report as a JSON file into the output directory, named with the build's UTC start time.
    Without it, the build reports itself on the console only.

.PARAMETER OutputDir
    Directory the report and the build report are written to. A relative path resolves against the caller's
    current location, a tilde at its start stands for the home folder, and the directory is created when it
    does not exist yet. Defaults to the report's _output directory.

.PARAMETER Dhis2Scheme
    http or https for the DHIS2 requests of the build, by default https. The choice reaches the report's R
    child directly.

.PARAMETER Dhis2Hostname
    The DHIS2 instance the build reads from: the given host, else the NEOIPC_DHIS2_HOST environment variable,
    else the NeoIPC production host.

.PARAMETER Dhis2Port
    Port of the DHIS2 instance, for one served on a non-default port. Defaults to the scheme's own port.

.PARAMETER Dhis2Path
    The API base path the report's R code reads the data from, and the last part of the key that keeps each
    instance's tab-completion cache apart.

.PARAMETER WhatIf
    Shows what the build would export or render for the patient without doing it; the build finishes and
    reports itself as if nothing had been produced.

.PARAMETER Confirm
    Asks before generating: -Confirm asks, -Confirm:$false answers. Without either the build does not ask, as
    its confirm impact is Medium.

.EXAMPLE
    ./scripts/Build-PatientDataReport.ps1 'NEOIPC-000123' -DepartmentCode 'NEO_DE_01' -OutputFormat html

.NOTES
NEOIPCR_DEV_PATH must be set in the shell before starting the builder when a JSON export is
to read a neoipcr checkout: that branch runs its standalone generator with Rscript --vanilla,
which skips the user's .Renviron. PDF and HTML run Quarto alone, and Quarto's R engine inherits the user's .Renviron. Each
build step names in the build log which neoipcr it loaded.
#>

[CmdletBinding(SupportsShouldProcess = $true, DefaultParameterSetName = 'Render')]
param(
    [Parameter(Mandatory, Position = 0)]
    [string]$PatientId,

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
    [Parameter(Mandatory, Position = 1)]
    [string]$DepartmentCode,

    [ValidateSet('pdf', 'html', 'json')]
    [Parameter(Position = 2)]
    [string]$OutputFormat = 'pdf',

    [ArgumentCompleter({
        param($commandName, $parameterName, $wordToComplete, $commandAst, $fakeBoundParameters)
        @(
            Get-ChildItem -LiteralPath "$PSScriptRoot/../reports/Patient-Data-Report/" -File -Filter 'Patient-Data-Report.*.qmd' |
            Select-Object -ExpandProperty Name |
            ForEach-Object { if($_ -match 'Patient-Data-Report\.(.+)\.qmd') { $Matches[1] } }) + 'en' |
            Where-Object { $_ -like "$wordToComplete*" } |
            Sort-Object
    })]
    [Parameter(Position = 3)]
    [string]$OutputLocale = 'en',

    [Parameter()]
    [string]$Token,

    [Parameter()]
    [switch]$Quiet,
    [switch]$JsonReport,

    [Parameter()]
    [string]$OutputDir = $null,

    [Parameter()]
    [string]$Dhis2Scheme = $null,

    [Parameter()]
    [string]$Dhis2Hostname = $null,

    [Parameter()]
    [Nullable[int]]$Dhis2Port = $null,

    [Parameter()]
    [string]$Dhis2Path = $null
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

$currentDir = Get-Location
$reportDirPath = Resolve-Path -LiteralPath "$PSScriptRoot/../reports/Patient-Data-Report/"

# Resolve OutputDir BEFORE changing directory (it's relative to the caller's CWD)
if ($OutputDir) {
    $outputDirPath = Resolve-NeoIPCReportFolder -Path $OutputDir
    Initialize-NeoIPCReportFolder -Path $outputDirPath -Parameter '-OutputDir' -WhatIf:$WhatIfPreference
    $outputDirExplicit = $true
} else {
    $outputDirPath = Join-Path $reportDirPath '_output'
    $outputDirExplicit = $false
}

# After every refusal above, since it may ask for a user name and a password.
$auth = Resolve-NeoIPCAuth -Token $Token -Scheme $Dhis2Scheme -Hostname $Dhis2Hostname -Port $Dhis2Port -ApiPath $Dhis2Path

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
# The render is not handed --quiet under -Quiet, here alone: under that flag
# Quarto drops the engine's messages once a render succeeds, and the warning
# that the copy of a record with notes carries rides on those messages — it
# has to reach whoever hands the copy out, in every way of calling the
# wrapper. The build's own console silence stands: under -Quiet the render's
# plain lines are neither shown nor kept. The other report
# wrappers keep the mapping; they announce nothing that has to be seen.
$quartoVerbosityArgs = switch ($logLevel) {
    'quiet'   { @() }
    'verbose' { @('--log-level', 'info') }
    'debug'   { @('--log-level', 'debug') }
    default   { @() }
}

# Snapshot the bound parameters in script scope — inside the Invoke-WithNeoIPCAuth
# scriptblock $PSBoundParameters is the scriptblock's own (empty) dictionary. Feeds the
# build report's reproducibility fields.
$paramSnapshot = Get-NeoIPCParameterSnapshot -BoundParameters $PSBoundParameters

Invoke-WithNeoIPCAuth -Auth $auth -ExtraEnvVars @{ 'LC_ALL' = $null; 'NEOIPC_LOG_LEVEL' = $logLevel } -ScriptBlock {

$errors = @()
$outputFiles = @()
$recordNotes = 0
$unrenderableTexts = 0
$buildCompleted = $false
$startedAt = (Get-Date -AsUTC).ToString('o')
$scriptTimestamp = [datetime]::UtcNow.ToString("yyyy-MM-dd_HHmmss'Z'", [cultureinfo]::InvariantCulture)
$generatedDataFilePath = $null

try {
    Set-Location -LiteralPath $reportDirPath

    Write-Progress -Activity 'Patient Data Report Build' -Status "Generating $OutputFormat for $PatientId" -PercentComplete 50

    $localeParts = Split-NeoIPCLocale -Locale $OutputLocale

    if ($localeParts.Territory) {
        $env:LC_ALL = "${OutputLocale}.UTF-8"
    } else {
        [Environment]::SetEnvironmentVariable('LC_ALL', $null, 'Process')
    }

    if ($OutputFormat -eq 'json') {
        $outFileName = "${scriptTimestamp}_NeoIPC-Surveillance-Patient-Data-Report_${PatientId}.json"
        $outFilePath = Join-Path $outputDirPath $outFileName
        $generatedDataFilePath = $outFilePath

        if ($PSCmdlet.ShouldProcess($outFileName, "Generate patient data JSON for $PatientId")) {
            Write-Host "Generating patient data JSON for $PatientId..."
            $rArgs = @('--vanilla', 'Generate-PatientData.R',
                '--patient-id', $PatientId,
                '--department', $DepartmentCode,
                '--output', $outFilePath)
            if ($Dhis2Scheme) { $rArgs += @('--scheme', $Dhis2Scheme) }
            if ($Dhis2Hostname) { $rArgs += @('--host', $Dhis2Hostname) }
            if ($Dhis2Port) { $rArgs += @('--port', $Dhis2Port) }
            if ($Dhis2Path) { $rArgs += @('--path', $Dhis2Path) }
            $rArgs += $rscriptVerbosityArgs
            $rResult = Invoke-Rscript -Arguments $rArgs -Description "Generate-PatientData.R" -InformationAction $moduleInformationAction
            if ($rResult.Status -eq 'Error') {
                $errMsg = "Generate-PatientData.R failed (exit code $($rResult.ExitCode))."
                Write-Error $errMsg
                $errors += $errMsg
            } else {
                $outputFiles += $outFilePath
            }
        }
    } else {
        $quartoFile = Resolve-NeoIPCLocaleQmd -ReportDirPath $reportDirPath -BaseName 'Patient-Data-Report' -Locale $OutputLocale
        $outFileName = "${scriptTimestamp}_NeoIPC-Surveillance-Patient-Data-Report_${PatientId}.${OutputLocale}.${OutputFormat}"

        if ($PSCmdlet.ShouldProcess($outFileName, "Render patient data report for $PatientId")) {
            Write-Host "Generating patient data report ($OutputFormat) for $PatientId..."
            $quartoArgs = @('render', $quartoFile,
                '--profile', $localeParts.Language,
                '--to', $OutputFormat,
                '-P', "patientId:$(Format-QmdParamValue -Name patientId -Value $PatientId)",
                '-P', "departmentCode:$(Format-QmdParamValue -Name departmentCode -Value $DepartmentCode)",
                '-o', $outFileName)
            if ($outputDirExplicit) { $quartoArgs += @('--output-dir', $outputDirPath) }
            if ($Dhis2Scheme) { $quartoArgs += @('-P', "dhis2Scheme:$(Format-QmdParamValue -Name dhis2Scheme -Value $Dhis2Scheme)") }
            if ($Dhis2Hostname) { $quartoArgs += @('-P', "dhis2Hostname:$(Format-QmdParamValue -Name dhis2Hostname -Value $Dhis2Hostname)") }
            if ($Dhis2Port) { $quartoArgs += @('-P', "dhis2Port:$Dhis2Port") }
            if ($Dhis2Path) { $quartoArgs += @('-P', "dhis2Path:$(Format-QmdParamValue -Name dhis2Path -Value $Dhis2Path)") }
            $quartoArgs += $quartoVerbosityArgs
            $result = Invoke-QuartoRender -Arguments $quartoArgs -Description "patient data report for $PatientId" -InformationAction $moduleInformationAction
            if ($result.Status -eq 'Error') {
                $errMsg = "Quarto render failed for $PatientId (exit code $($result.ExitCode))."
                Write-Error $errMsg
                $errors += $errMsg
            } else {
                $outputFiles += (Join-Path $outputDirPath $outFileName)
            }
        }
    }

    # A child that found notes on the record announced them on stderr, and the
    # reader of the copy has to be told: notes are staff free text and can name
    # other people, whose rights limit what the copy may contain. Both branches
    # announce one line, so both get the same advisory. Under -WhatIf no child
    # ran and there is no result to read.
    $childResult = if ($OutputFormat -eq 'json') { $rResult } else { $result }
    if ($childResult -and $childResult.Status -eq 'Success') {
        # Free text outside the scripts the PDF's fonts cover shows there as
        # empty boxes; the HTML copy shows it whole. The render weighs the
        # record and announces the count, and the reader of the copy has to
        # learn which PDFs need the HTML copy read with them.
        $noteLines = @($childResult.Messages |
            Where-Object { Test-NeoIPCRecordNotesAnnouncement -Line $_ })
        $textLines = @($childResult.Messages |
            Where-Object { Test-NeoIPCUnrenderableTextAnnouncement -Line $_ })
        # Both announced counts ride into the build report, read back from the
        # lines that announced them, and both readings stand before every
        # warning below: a caller whose $WarningPreference is Stop ends the
        # try block at the first warning, and the finally block still writes
        # the report — that caller relies on it for what the warnings after
        # the stopped one could no longer tell them.
        if ($noteLines.Count -gt 0 -and
            $noteLines[0] -match 'The record holds ([1-9][0-9]*) free-text note') {
            $recordNotes = [int]$Matches[1]
        }
        if ($textLines.Count -gt 0 -and
            $textLines[0] -match 'The record holds free text in ([1-9][0-9]*) place') {
            $unrenderableTexts = [int]$Matches[1]
        }
        if ($noteLines.Count -gt 0) {
            # A warning, not an information line or a console write: `-Quiet`
            # keeps the warning, since everything below a warning is
            # silenced, and the build report holds the number of notes in
            # every case — also where the caller stops at this warning.
            Write-Warning 'This record holds notes. Read every note before handing out a copy: notes are free text and can name other people, whose rights limit what the copy may contain (Article 15, paragraph 4).'
        }
        if ($textLines.Count -gt 0) {
            Write-Warning 'This record holds free text the PDF cannot show. Hand out the HTML copy with it: the HTML copy shows that text whole.'
        }
    }

    $buildCompleted = $true
}
catch {
    $errors += $_.Exception.Message
    Write-Error $_.Exception.Message
}
finally {
    Set-Location -LiteralPath $currentDir

    Write-Progress -Activity 'Patient Data Report Build' -Completed

    $buildReportFilePath = Join-Path $outputDirPath "${scriptTimestamp}_NeoIPC-Surveillance-Patient-Data-Report-Build.json"
    $reportFilePath = if ($JsonReport) { $buildReportFilePath } else { $null }
    $generatedDataFile = [ordered]@{
        filePath = $generatedDataFilePath
        requested = ($OutputFormat -eq 'json')
        intermediate = $false
    }
    $status = Write-NeoIPCBuildReport -Name 'Patient Data Report Build' -StartedAt $startedAt `
        -Errors $errors -OutputFilePaths $outputFiles -BuildCompleted $buildCompleted `
        -BuildReportFilePath $reportFilePath `
        -ScriptTimestamp $scriptTimestamp -OutputDirPath $outputDirPath `
        -OutputLocales @($OutputLocale) -OutputFormats @($OutputFormat) `
        -GeneratedDataFile $generatedDataFile `
        -ParameterHash $paramSnapshot.hash -Parameters $paramSnapshot.source `
        -ExtraFields ([ordered]@{ patientId = $PatientId; departmentCode = $DepartmentCode;
            recordNotes = $recordNotes; unrenderableTexts = $unrenderableTexts }) `
        -InformationAction $moduleInformationAction

    if ($status -ne 'success') {
        exit 1
    }
}

} # end Invoke-WithNeoIPCAuth
