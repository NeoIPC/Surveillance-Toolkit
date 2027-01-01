#!/usr/bin/env pwsh
#Requires -Version 7.6

<#
.SYNOPSIS
Generate Validation Reports for one or more sites, or a combined report for all departments.

.DESCRIPTION
This script fetches the department/site list from DHIS2, filters by a regex, and renders the Validation Report for each site using Quarto.
With -Combined, it renders a single report covering all departments (no departmentFilter).
With -Rules, only the named validation rules are applied; the report's header says which rules were left out.
A department without findings renders a report saying so.

.PARAMETER SiteCodeFilter
    A regular expression a department code must match, compared ignoring case as -match does, applied where
    the department list is read from DHIS2. Default '.+', every department, test units left out unless
    -IncludeTestData keeps them. When nothing matches, the build warns, reports itself cancelled, and ends
    with exit code 1. PerSite set.

.PARAMETER Combined
    Render a single report covering all departments instead of one report per site: no department list is
    read, the data arrives without a department filter, and the build report records the combined layout. The
    Combined set, which takes no -SiteCodeFilter.

.PARAMETER OutputLocale
    Language the report renders in, by default English. Spaces at its ends are trimmed, and a value left
    empty meets the refusal of a list in which no language is left. Its language part is what Quarto
    receives as the report's profile (de_AT renders with profile de). The localized Quarto file is looked
    up by the locale's language; a language the report has no source for, or whose texts
    scripts/Invoke-Localization.ps1 -Update has not written, stops the build before any credential is
    asked for, anything is fetched, or anything renders, and the error names the languages the report has.
    A tag with a territory subtag (de-AT or de_AT) takes the source of its language and hands the render
    child LC_ALL de_AT.UTF-8, composed from the tag's parts; the source pins its own language's LC_ALL, so
    the territory reaches the output file's name and the children, not the rendered report. The output
    file's name carries the tag as typed. Tab-completion lists the languages the report builds in.

.PARAMETER Token
    DHIS2 personal access token, or the path of a file whose first line holds one. When empty, the
    environment variable NEOIPC_DHIS2_TOKEN is read instead; with no token at all, or with one that does
    not work, the build prompts for a DHIS2 username and password.

.PARAMETER ValidationExceptionFile
    CSV file of records exempting patients from validation findings, passed to the report. Resolved against
    the caller's current location; a path that names no file ends the build, since rendering without the
    exceptions the caller named could not be told apart from a run that named none.

.PARAMETER IncludeUnusedValidationExceptions
    Add an appendix listing the records of the -ValidationExceptionFile list for the report's departments that
    match no record, or match one but exempt nothing, for the list's upkeep. The appendix names patients and is
    not meant to be passed on. Without a list, it says that none was applied.

.PARAMETER Rules
    Numbers of the validation rules the report applies. Without it the report applies every rule; with it the
    report's header names the rules left out.

.PARAMETER IncludeTestData
    Report test departments: their codes stay in the department list, which otherwise leaves the test units
    out, and their patients stay in the report data, which otherwise excludes them.

.PARAMETER OutputDir
    Directory the reports and the build report are written to. A relative path resolves against the caller's
    current location, a tilde at its start stands for the home folder, and the directory is created when it
    does not exist yet. Defaults to the report's _output directory.

.PARAMETER Quiet
    Silences the build down to warnings: no line reaches the console, not the notices of what
    the build is generating, not the build summary the report writer prints — the verbose,
    debug, and information streams and the progress bar go quiet, and the Quarto child renders
    with --quiet. Warnings and errors stay visible: a build that fails gives its reason on the
    error stream. Takes precedence over -Verbose and -Debug.

.PARAMETER JsonReport
    Writes the build report as a JSON file into the output directory, named with the build's UTC start time.
    Without it, the build reports itself on the console only.

.PARAMETER Dhis2Scheme
    http or https for the DHIS2 requests of the build, by default https. The choice reaches the department
    list and the report's R child alike.

.PARAMETER Dhis2Hostname
    The DHIS2 instance the build reads from: the given host, else the NEOIPC_DHIS2_HOST environment variable,
    else the NeoIPC production host.

.PARAMETER Dhis2Port
    Port of the DHIS2 instance, for one served on a non-default port. Defaults to the scheme's own port.

.PARAMETER Dhis2Path
    The API base path the report's R code reads the data from, and the last part of the key that keeps each
    instance's tab-completion cache apart. The site list is read from the instance's /api root whatever this
    says, as every read of the NeoIPC-Tools module is.

.PARAMETER Dhis2PublicBaseUrl
    The base URL at which the report's readers reach DHIS2, which the Tracker Capture links of the report's
    patients start from: http:// or https://, the host, an optional port, and any context path, for example
    https://neoipc.example.org/dhis. Give it when the data is read over an address the readers cannot open,
    such as a tunnel or an internal host. Omitted, the links point at the DHIS2 instance the data is read from.
    The host is a host name or an IPv4 address of dot-separated labels of ASCII letters, digits, hyphens, and
    underscores; the path may also carry full stops, tildes, and percent-encoded bytes. Before it authenticates
    or renders, the script itself refuses a value with any '@', which before the host introduces a user name
    or password, any '?' or '#', which begins a query or fragment, or any whitespace or control character.
    The report refuses any other value outside this shape, such as one with a bracketed host such as an IPv6
    literal. No refusal repeats the value.

.PARAMETER WhatIf
    Shows each report the build would render, combined or per site, without rendering any of it. The
    department list is still read, and the build report notes each planned report as a would-render step.

.PARAMETER Confirm
    Asks before rendering: -Confirm asks for every report, -Confirm:$false answers for them. Without either
    the build does not ask, as its confirm impact is Medium.

.EXAMPLE
    .\Build-ValidationReport.ps1 -SiteCodeFilter 'NEO_AT.*' -OutputLocale 'de' -Token $myToken -Verbose

.EXAMPLE
    .\Build-ValidationReport.ps1 -Combined -Rules 1, 3, 25 -Token $myToken

.EXAMPLE
    .\Build-ValidationReport.ps1 -Combined -OutputLocale 'en' -Token $myToken -JsonReport

.EXAMPLE
    .\Build-ValidationReport.ps1 -Combined -OutputDir ./data -ValidationExceptionFile ../NeoIPC/validation-exceptions_ref.csv -JsonReport

.NOTES
NEOIPCR_DEV_PATH must be set in the shell before starting the builder when a render is to
read a neoipcr checkout: Quarto starts its R engine without startup flags, so a variable
set in the user's .Renviron does reach these renders, but the shell is the setting that
covers every builder alike. Each render names in the build log which neoipcr it loaded.
#>
[CmdletBinding(SupportsShouldProcess = $true, DefaultParameterSetName = 'PerSite')]
param(
    [ArgumentCompleter({
        param($commandName, $parameterName, $wordToComplete, $commandAst, $fakeBoundParameters)
        Import-Module (Join-Path $PSScriptRoot 'modules' 'NeoIPC-Tools') -Force -Verbose:$false
        $serverKey = Get-NeoIPCServerKey `
            -Scheme $fakeBoundParameters['Dhis2Scheme'] `
            -Hostname (Resolve-NeoIPCReportHostname -Hostname $fakeBoundParameters['Dhis2Hostname']) `
            -Port $fakeBoundParameters['Dhis2Port'] `
            -Path $fakeBoundParameters['Dhis2Path']
        $cacheFile = Join-Path $PSScriptRoot '..' 'data' $serverKey 'site-codes.txt'
        if (Test-Path -LiteralPath $cacheFile) {
            Get-Content -LiteralPath $cacheFile |
                Where-Object { $_ -like "$wordToComplete*" } |
                Sort-Object
        } else {
            $cacheBase = Join-Path $PSScriptRoot '..' 'data'
            Get-ChildItem -LiteralPath $cacheBase -Recurse -Filter 'site-codes.txt' -ErrorAction SilentlyContinue |
                Get-Content |
                Sort-Object -Unique |
                Where-Object { $_ -like "$wordToComplete*" }
        }
    })]
    [Parameter(ParameterSetName = 'PerSite', Position = 0)]
    [string]$SiteCodeFilter = '.+',

    [Parameter(ParameterSetName = 'Combined', Mandatory)]
    [switch]$Combined,

    [ArgumentCompleter({
        param($commandName, $parameterName, $wordToComplete, $commandAst, $fakeBoundParameters)
        Import-Module (Join-Path $PSScriptRoot 'modules' 'NeoIPC-Tools') -Force -Verbose:$false
        Get-NeoIPCReportLanguages -ReportDirPath (Join-Path $PSScriptRoot '..' 'reports' 'Validation-Report') -BaseName 'Validation-Report' |
            Where-Object { $_ -like "$wordToComplete*" } |
            Sort-Object
    })]
    [Parameter(Position = 1)]
    [string]$OutputLocale = 'en',

    [Parameter(Position = 2)]
    [string]$Token,

    [string]$ValidationExceptionFile,

    [Parameter()]
    [switch]$IncludeUnusedValidationExceptions,

    [Parameter()]
    [int[]]$Rules,

    [Parameter()]
    [switch]$IncludeTestData,

    [Parameter()]
    [string]$OutputDir = $null,

    [Parameter()]
    [switch]$Quiet,
    [switch]$JsonReport,

    [Parameter()]
    [string]$Dhis2Scheme = $null,

    [Parameter()]
    [string]$Dhis2Hostname = $null,

    [Parameter()]
    [Nullable[int]]$Dhis2Port = $null,

    [Parameter()]
    [string]$Dhis2Path = $null,

    [Parameter()]
    [string]$Dhis2PublicBaseUrl = $null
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

# -Dhis2PublicBaseUrl is checked before anything else runs: authentication can
# prompt for credentials, -OutputDir is created, the build report records the
# bound parameters, and -Debug prints the Quarto command line. So every part of
# a URL that can carry a secret is refused here: user information, which comes
# with an '@', and a query or fragment, which begin with '?' or '#'. The other
# shapes the report refuses carry none, and it refuses them without repeating
# the value. No refusal here repeats the value either; they are thrown here
# rather than from a [ValidateScript()], whose own message would repeat it.
# The report refuses all of these values as well, but a value with a line
# terminator never reaches it: Quarto matches each -P argument against
# /^([^=:]+)[=:](.*)$/, whose `.` does not match `\n`, `\r`, U+2028, or
# U+2029, and drops an argument that does not match without a warning
# (parseMetadataFlagValue() in Quarto's src/command/render/flags.ts, line 510
# at v1.11.9). The report would then link to the address the data is read
# from, the one the caller has just said the readers cannot open. .NET's `\s`
# matches every Unicode separator, so it covers U+2028 and U+2029 as well.
if ($Dhis2PublicBaseUrl) {
    if ($Dhis2PublicBaseUrl.Contains('@')) {
        throw ("-Dhis2PublicBaseUrl contains an '@', which before the host introduces a user name or " +
            'password. Give the address at which the readers reach DHIS2 without credentials.')
    }
    if ($Dhis2PublicBaseUrl -match '[\s\p{Cc}]') {
        throw ('-Dhis2PublicBaseUrl contains whitespace or a control character, such as a line break. ' +
            'Give the address at which the readers reach DHIS2 without either.')
    }
    if ($Dhis2PublicBaseUrl.IndexOfAny([char[]]'?#') -ge 0) {
        throw ("-Dhis2PublicBaseUrl contains a '?' or '#', which begins a query or fragment, where a " +
            'token can travel. Give the address at which the readers reach DHIS2 without either.')
    }
}

$reportDirPath = Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..' 'reports' 'Validation-Report')

$isCombined = $PSCmdlet.ParameterSetName -eq 'Combined'

# Resolve ValidationExceptionFile BEFORE changing directory (it's relative to
# the caller's CWD). A path that does not resolve aborts the build: dropping it
# would render without the exceptions the caller asked for, and the report
# could not tell the difference from a run that never named a file.
$validationExceptionPath = $null
if ($ValidationExceptionFile) {
    # The provider's path, since R does not know a drive that the caller made with New-PSDrive.
    $validationExceptionPath = (Resolve-Path -LiteralPath $ValidationExceptionFile -ErrorAction SilentlyContinue).ProviderPath
    if (-not $validationExceptionPath) {
        throw "Validation exception file not found: '$ValidationExceptionFile'"
    }
}

# A language the report has no source for is refused here, ahead of the auth
# that may ask for a user name and a password and of every fetch, import, and
# render. A tag with a territory (de-AT or de_AT) goes on to the source of its
# language, and its children take the POSIX name Split-NeoIPCLocale composed
# for it as LC_ALL. The tag is trimmed as the list rule trims, and a value left
# empty meets the very refusal a list of none gets.
$OutputLocale = $OutputLocale.Trim()
if (-not $OutputLocale) {
    Resolve-NeoIPCLocaleList -Locale @($OutputLocale)
}
$localeParts = Split-NeoIPCLocale -Locale $OutputLocale
$language = $localeParts.Language
$qmdFilePath = Resolve-NeoIPCLocaleQmd -ReportDirPath $reportDirPath -BaseName 'Validation-Report' -Locale $OutputLocale
$qmdFileName = [System.IO.Path]::GetFileName($qmdFilePath)
$lcAllForLocale = $localeParts.LcAll

# Resolve OutputDir BEFORE changing directory (it's relative to the caller's
# CWD) and behind every locale refusal, so a build the language refuses leaves
# no output folder behind.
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

# Quoted through Format-QmdParamValue because a plain value here could arrive as
# something other than the address: a fallback would then send the report's links
# to the address the data is read from instead of the instance the caller named,
# and the report's own check decides what the text it gets accepts.
$publicBaseUrlParam = if ($Dhis2PublicBaseUrl) {
    "dhis2PublicBaseUrl:$(Format-QmdParamValue -Name dhis2PublicBaseUrl -Value $Dhis2PublicBaseUrl)"
}

$wd = Get-Location

# Resolve the unified log verbosity from -Quiet / -Verbose / -Debug. It reaches
# the Quarto child two ways: the NEOIPC_LOG_LEVEL environment variable (read by
# the QMD / neoipcr) and native --quiet/--log-level flags on the render command.
# Snapshot the common-parameter flags and resolve the level (and the Quarto flag
# array) here in the script scope; inside the Invoke-WithNeoIPCAuth scriptblock
# $PSBoundParameters is the scriptblock's own (empty) dictionary, so the
# scriptblock reads the resolved array via closure. -Verbose and -Debug count by
# value, since -Verbose:$false names the parameter, too, and -Rules by presence:
# `-Rules 0` is an array a Boolean test reads as false, and it must reach the
# render so validate() rejects it.
$debugRequested   = [bool]$PSBoundParameters['Debug']
$verboseRequested = [bool]$PSBoundParameters['Verbose']
$rulesSpecified   = $PSBoundParameters.ContainsKey('Rules')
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

# Native verbosity flags for the Quarto child, derived from the same level.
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

Invoke-WithNeoIPCAuth -Auth $auth -ExtraEnvVars @{ 'LC_ALL' = $null; 'NEOIPC_LOG_LEVEL' = $logLevel } -ScriptBlock {

$errors = @()
$outputFiles = @()
$buildLog = @()
$buildCompleted = $false
$siteCodes = $null
$startedAt = (Get-Date -AsUTC).ToString('o')
$scriptTimestamp = [datetime]::UtcNow.ToString("yyyy-MM-dd_HHmmss'Z'", [cultureinfo]::InvariantCulture)
$totalSteps = 0
$completedSteps = 0

try {
    Set-Location -LiteralPath $reportDirPath

    # The department list is read inside the auth scope and the try, as in the other
    # builders, so that a filter matching nothing warns, reports the build cancelled,
    # and ends with exit code 1 rather than ending the script before the build report.
    if (-not $isCombined) {
        $deptArgs = @{ Auth = $auth; SiteCodeFilter = $SiteCodeFilter }
        if (-not $IncludeTestData) { $deptArgs.ExcludeTestUnits = $true }
        if ($Dhis2Scheme) { $deptArgs.Scheme = $Dhis2Scheme }
        if ($Dhis2Hostname) { $deptArgs.Hostname = $Dhis2Hostname }
        if ($Dhis2Port) { $deptArgs.Port = $Dhis2Port }
        $siteCodes = Get-NeoIPCDepartments @deptArgs

        if (-not $siteCodes -or $siteCodes.Count -eq 0) {
            Write-Warning "No sites matched filter '$SiteCodeFilter'. Nothing to do."
            return
        }
    }

    $totalSteps = if ($isCombined) { 1 } else { $siteCodes.Count }

    if ($isCombined) {
        # Combined mode: single report with no departmentFilter (covers all departments)
        $completedSteps++
        $pct = [int](100 * $completedSteps / $totalSteps)
        Write-Progress -Activity 'Validation Report Build' -Status 'Rendering combined report' -PercentComplete $pct

        $outFileName = "${scriptTimestamp}_NeoIPC-Surveillance-Validation-Report.${OutputLocale}.pdf"
        $currentEntry = New-NeoIPCBuildStep -OutputLocale $OutputLocale -OutputFormat 'pdf' -OutputFileName $outFileName -QmdFilePath $qmdFileName
        $quartoArgs = @('render', $qmdFileName, '--profile', $language, '--to', 'pdf', '-o', $outFileName)
        if ($outputDirExplicit) { $quartoArgs += @('--output-dir', $outputDirPath) }
        if ($IncludeTestData) {
            $quartoArgs += @('-P', 'includeTestData:true')
        }
        if ($validationExceptionPath) {
            $quartoArgs += @('-P', "validationExceptionFile:$(Format-QmdParamValue -Name validationExceptionFile -Value $validationExceptionPath)")
        }
        if ($IncludeUnusedValidationExceptions) {
            $quartoArgs += @('-P', 'includeUnusedValidationExceptions:true')
        }
        if ($rulesSpecified) {
            $quartoArgs += @('-P', "rules:[$($Rules -join ',')]")
        }
        if ($Dhis2Scheme) { $quartoArgs += @('-P', "dhis2Scheme:$(Format-QmdParamValue -Name dhis2Scheme -Value $Dhis2Scheme)") }
        if ($Dhis2Hostname) { $quartoArgs += @('-P', "dhis2Hostname:$(Format-QmdParamValue -Name dhis2Hostname -Value $Dhis2Hostname)") }
        if ($Dhis2Port) { $quartoArgs += @('-P', "dhis2Port:$Dhis2Port") }
        if ($Dhis2Path) { $quartoArgs += @('-P', "dhis2Path:$(Format-QmdParamValue -Name dhis2Path -Value $Dhis2Path)") }
        if ($publicBaseUrlParam) { $quartoArgs += @('-P', $publicBaseUrlParam) }
        $quartoArgs += $quartoVerbosityArgs

        if ($PSCmdlet.ShouldProcess($outFileName, 'Render combined validation report')) {
            Write-Host "Generating combined validation report..."
            $result = Use-ScopedEnvironment -Variables @{ LC_ALL = $lcAllForLocale } -ScriptBlock {
                Invoke-QuartoRender -Arguments $quartoArgs -Description 'combined validation report' -InformationAction $moduleInformationAction
            }
            $currentEntry = $currentEntry | Complete-NeoIPCBuildStep -Result $result
            if ($result.Status -eq 'Error') {
                $errMsg = 'Quarto render failed for combined report.'
                Write-Error $errMsg
                $errors += $errMsg
            } else {
                $outputFiles += (Join-Path $outputDirPath $outFileName)
            }
        } else {
            $currentEntry = $currentEntry | Complete-NeoIPCBuildStep -Messages @('WhatIf: would render combined validation report')
        }
        $buildLog += $currentEntry
    } else {
        # PerSite mode: one report per site
        foreach ($siteCode in $siteCodes) {
            $completedSteps++
            $pct = [int](100 * $completedSteps / $totalSteps)
            Write-Progress -Activity 'Validation Report Build' -Status "Rendering report for $siteCode" -PercentComplete $pct

            $outFileName = "${scriptTimestamp}_NeoIPC-Surveillance-Validation-Report_${siteCode}.${OutputLocale}.pdf"
            $currentEntry = New-NeoIPCBuildStep -SiteCode $siteCode -OutputLocale $OutputLocale -OutputFormat 'pdf' -OutputFileName $outFileName -QmdFilePath $qmdFileName
            $quartoArgs = @('render', $qmdFileName, '--profile', $language, '--to', 'pdf', '-P', "departmentFilter:$(Format-QmdParamValue -Name departmentFilter -Value $siteCode)", '-o', $outFileName)
            if ($outputDirExplicit) { $quartoArgs += @('--output-dir', $outputDirPath) }
            if ($IncludeTestData) {
                $quartoArgs += @('-P', 'includeTestData:true')
            }
            if ($validationExceptionPath) {
                $quartoArgs += @('-P', "validationExceptionFile:$(Format-QmdParamValue -Name validationExceptionFile -Value $validationExceptionPath)")
            }
            if ($IncludeUnusedValidationExceptions) {
                $quartoArgs += @('-P', 'includeUnusedValidationExceptions:true')
            }
            if ($rulesSpecified) {
                $quartoArgs += @('-P', "rules:[$($Rules -join ',')]")
            }
            if ($Dhis2Scheme) { $quartoArgs += @('-P', "dhis2Scheme:$(Format-QmdParamValue -Name dhis2Scheme -Value $Dhis2Scheme)") }
            if ($Dhis2Hostname) { $quartoArgs += @('-P', "dhis2Hostname:$(Format-QmdParamValue -Name dhis2Hostname -Value $Dhis2Hostname)") }
            if ($Dhis2Port) { $quartoArgs += @('-P', "dhis2Port:$Dhis2Port") }
            if ($Dhis2Path) { $quartoArgs += @('-P', "dhis2Path:$(Format-QmdParamValue -Name dhis2Path -Value $Dhis2Path)") }
            if ($publicBaseUrlParam) { $quartoArgs += @('-P', $publicBaseUrlParam) }
            $quartoArgs += $quartoVerbosityArgs

            if ($PSCmdlet.ShouldProcess($outFileName, "Render validation report for $siteCode")) {
                Write-Host "Generating validation report for $siteCode..."
                $result = Use-ScopedEnvironment -Variables @{ LC_ALL = $lcAllForLocale } -ScriptBlock {
                    Invoke-QuartoRender -Arguments $quartoArgs -Description "validation report for $siteCode" -InformationAction $moduleInformationAction
                }
                $currentEntry = $currentEntry | Complete-NeoIPCBuildStep -Result $result
                if ($result.Status -eq 'Error') {
                    $errMsg = "Quarto render failed for $siteCode."
                    Write-Error $errMsg
                    $errors += $errMsg
                } else {
                    $outputFiles += (Join-Path $outputDirPath $outFileName)
                }
            } else {
                $currentEntry = $currentEntry | Complete-NeoIPCBuildStep -Messages @("WhatIf: would render validation report for $siteCode")
            }
            $buildLog += $currentEntry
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

    Write-Progress -Activity 'Validation Report Build' -Completed

    $buildReportFilePath = Join-Path $outputDirPath "${scriptTimestamp}_NeoIPC-Surveillance-Validation-Report-Build.json"
    $siteCodes = if ($isCombined) { $null } else { $siteCodes }
    $reportFilePath = if ($JsonReport) { $buildReportFilePath } else { $null }
    $status = Write-NeoIPCBuildReport -Name 'Validation Report Build' -StartedAt $startedAt `
        -Errors $errors -OutputFilePaths $outputFiles -BuildCompleted $buildCompleted `
        -BuildReportFilePath $reportFilePath `
        -ScriptTimestamp $scriptTimestamp -OutputDirPath $outputDirPath `
        -SiteCodes $siteCodes -OutputLocales @($OutputLocale) `
        -BuildSteps $buildLog `
        -ParameterHash $paramSnapshot.hash -Parameters $paramSnapshot.source `
        -ExtraFields ([ordered]@{ outputLayout = if ($isCombined) { 'combined' } else { 'per-site' } }) `
        -InformationAction $moduleInformationAction

    if ($status -ne 'success') {
        exit 1
    }
}

} # end Invoke-WithNeoIPCAuth
