#Requires -Version 7.6

<#
.SYNOPSIS
Classify one line of Quarto / R render output as an error, a warning, or neither.

.DESCRIPTION
Returns 'Error', 'Warning' or nothing, so every renderer that reads a child
process's interleaved stdout+stderr classifies it the same way. It exists as one
function because the patterns are subtle in three separate ways, and three
hand-kept copies of them drifted apart:

  * Four spellings of a level. Quarto writes WARNING; Pandoc brackets its own
    verbosity, "[WARNING] ..." (refs/pandoc/src/Text/Pandoc/Class/IO.hs); the
    reports' `logger` layout is "{level} [{ns}]", whose level is the string WARN;
    and LaTeX announces an error with a leading "! ".
  * ANSI colour. Quarto colours the whole of knitr's stderr RED — literally
    `colors.red(output)` in refs/quarto-cli/src/execute/rmd.ts — and may emit a
    reset first, so a line can arrive as ESC[39m ESC[31m WARN. A pattern that
    anchors on the level word, or that admits only some colours, silently drops
    every warning and error the R engine raises during a render. Any run of SGR
    sequences is therefore skipped before the level word is read.
  * Anchoring. `^(Error)|(Fehler)` binds `^` to the first alternative only, so it
    matches "Fehler" anywhere in a line — and because callers keep an error flag
    sticky, one such line stamps the rest of the render as failed.

.PARAMETER Line
A single line of render output, with its ANSI sequences intact.

.EXAMPLE
    Get-NeoIPCRenderLogLevel -Line "$([char]27)[31mWARN [partner-report] sparse"
    Warning
#>
function Get-NeoIPCRenderLogLevel {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory, ValueFromPipeline)]
        [AllowEmptyString()]
        [string]$Line
    )

    process {
        # \e is .NET's escape-character class, so the pattern needs no literal ESC.
        $ansi = '^(\e\[[0-9;]*m)*'
        # -match is case-insensitive, so ERROR / error match too.
        if ($Line -match "$ansi\[?(Error|Fehler|! )") { return 'Error' }
        if ($Line -match "$ansi\[?WARN(ING)?\b") { return 'Warning' }
        return $null
    }
}

<#
.SYNOPSIS
Whether an output line of a render or a data step is one that every build shows.

.DESCRIPTION
Two kinds of line are. Invoke-QuartoRender and Invoke-Rscript test every line the level
classifier leaves unclassified against them before falling through to Write-Verbose, which
hides the line at the verbosity people actually run.

1. load_neoipcr() (reports/common/load-neoipcr.R) announces every load on stderr: the source
   branch names the checkout it read, the installed branch the version and the library. A
   render must not run a neoipcr the operator cannot see it chose.
2. Generate-ReferenceData.R names each dataset as it begins to calculate it, which takes
   minutes for each of up to ten.

.PARAMETER Line
One line of the render output, ANSI colour sequences included.
#>
function Test-NeoIPCRenderAnnouncement {
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory, ValueFromPipeline)]
        [AllowEmptyString()]
        [string]$Line
    )

    process {
        # \e is .NET's escape-character class, so the pattern needs no literal ESC.
        $ansi = '^(\e\[[0-9;]*m)*'
        # ${ansi} bounds the variable name: "$ansiLoading" would be one identifier, and the
        # dropped anchor would match a WARN line that merely contains the phrase.
        $Line -match "${ansi}(Loading neoipcr\b|INFO \[reference-report\] Calculating dataset\b)"
    }
}

<#
.SYNOPSIS
Whether an output line announces a Patient Data Report record that holds notes.

.DESCRIPTION
Build-PatientDataReport.ps1 tests every line of a successful child build against this
classifier and, on a match, advises whoever hands the copy out that notes are free text
and can name other people. The report's `_setup.qmd` and its standalone generator
Generate-PatientData.R log the count through logWarn, which the wrapper's `-Quiet`
keeps, and echo it to the standard error when a log file swallows the console; both
prefix the level and the report's namespace, so the line reads:

    WARN [patient-data-report] The record holds 3 free-text note(s).

The count must be at least 1: a record announcing zero notes announces nothing, and
"holds 0 free-text note(s)" matching would advise on an empty record.

.PARAMETER Line
One line of the child build's output, ANSI colour sequences included.
#>
function Test-NeoIPCRecordNotesAnnouncement {
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory, ValueFromPipeline)]
        [AllowEmptyString()]
        [string]$Line
    )

    process {
        # \e is .NET's escape-character class, so the pattern needs no literal ESC.
        $ansi = '^(\e\[[0-9;]*m)*'
        # The namespace keeps the advisory on this report: another report announcing the
        # same sentence of its own record must not raise it on a Patient Data Report build.
        $Line -match "${ansi}WARN \[patient-data-report\] The record holds [1-9][0-9]* free-text note\(s\)\."
    }
}

<#
.SYNOPSIS
Whether an output line announces a Patient Data Report PDF that cannot show some of its free text.

.DESCRIPTION
Build-PatientDataReport.ps1 tests every line of a successful child build against this
classifier and, on a match, advises whoever hands the copy out that the PDF shows that
text as empty boxes and the HTML copy shows it whole. The report's `_setup.qmd` weighs
the record's free texts against the scripts its fonts cover — Hebrew, Arabic, Chinese,
Japanese, and emoji stand outside them — and logs the count of the texts outside through
logWarn for a PDF render, echoing it to the standard error when a log file swallows the
console; both prefix the level and the report's namespace, so the line reads:

    WARN [patient-data-report] The record holds free text in 2 place(s) that the PDF cannot show; the HTML copy shows it whole.

The count must be at least 1: a record announcing zero places announces nothing, and
"holds 0 place(s)" matching would advise on a record the fonts cover.

.PARAMETER Line
One line of the child build's output, ANSI colour sequences included.
#>
function Test-NeoIPCUnrenderableTextAnnouncement {
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory, ValueFromPipeline)]
        [AllowEmptyString()]
        [string]$Line
    )

    process {
        $ansi = '^(\e\[[0-9;]*m)*'
        $Line -match "${ansi}WARN \[patient-data-report\] The record holds free text in [1-9][0-9]* place\(s\) that the PDF cannot show"
    }
}

<#
.SYNOPSIS
Whether a render output line is the head of a Quarto warning of several lines.

.DESCRIPTION
Two kinds of Quarto's warnings continue on lines that carry no level of their own.
Invoke-QuartoRender forwards these as part of the warning; otherwise the build log
shows the head alone and hides the rest of what was warned about at every verbosity.

Quarto's Lua filters print "WARNING (<file>:<line>) <message>" and colour the
whole of it, so the colour reset lands on a line of its own after the message
(refs/quarto-cli/src/resources/filters/common/log.lua). A message may hold
newlines — the stray-fence diagnostic of the normalize filter begins with one,
so its head carries no text and every line of the message follows. Such a
warning ends at the first blank line, whether its head carries text or not.

"PDF validation failed for <standard>:" precedes up to five rules that the PDF
breaks, or a line that points to veraPDF's output, which Quarto also prints
where veraPDF could not run (refs/quarto-cli/src/core/verapdf.ts). No blank line
ends it: "Output created: <file>" follows.

Pandoc's "[WARNING]" lines and the reports' logger records are single lines and
are not heads in this sense.

.PARAMETER Line
One line of the render output, ANSI colour sequences included.
#>
function Test-NeoIPCRenderWarningHead {
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory, ValueFromPipeline)]
        [AllowEmptyString()]
        [string]$Line
    )

    process {
        # The location is the Lua source file and line the filter's own
        # caller_info() prints; parentheses holding anything else are some
        # other tool's warning, with no continuation to absorb.
        $ansi = '(\e\[[0-9;]*m)*'
        return $Line -match ('^' + $ansi + '(WARNING \([^)]*\.lua:\d+\)|WARN(ING)?: PDF validation failed for )')
    }
}

<#
.SYNOPSIS
The DHIS2 host a report build reads from.

.DESCRIPTION
The given host, else the NEOIPC_DHIS2_HOST environment variable, else the
NeoIPC production host: the order in which the reports' R scripts resolve
theirs (get_connection_options in reports/common/helpers.R). A build resolves
its host once and passes it to every part, its R and Quarto children
included, so the department list and the report data come from the same
instance. The report tooling is the only place with a default host; the
module's DHIS2 functions have none. A host given as white space only is an
error rather than none, since the build would otherwise read from another
instance than the one it was given.

.PARAMETER Hostname
The host given to the build, or nothing.
#>
function Resolve-NeoIPCReportHostname {
    [CmdletBinding()]
    [OutputType([string])]
    param([string]$Hostname)
    if (-not [string]::IsNullOrEmpty($Hostname)) {
        if ([string]::IsNullOrWhiteSpace($Hostname)) { throw 'The DHIS2 host given holds only white space, which names no host.' }
        return $Hostname.Trim()
    }
    $fromEnvironment = $env:NEOIPC_DHIS2_HOST
    if (-not [string]::IsNullOrWhiteSpace($fromEnvironment)) { return $fromEnvironment.Trim() }
    'neoipc.charite.de'
}

<#
.SYNOPSIS
Run a script block with NeoIPC auth environment variables scoped.

.DESCRIPTION
Saves current NEOIPC_DHIS2_* env vars, sets them from the Auth hashtable,
runs the script block, then restores original env vars in a finally block.

This allows R/Quarto child processes to pick up credentials via neoipcr's
get_auth_data() without passing them on the command line.

.PARAMETER Auth
Authentication hashtable from Resolve-NeoIPCAuth.

.PARAMETER ScriptBlock
The script block to execute with scoped env vars.

.PARAMETER ExtraEnvVars
Optional hashtable of additional env vars to scope (save/restore).
Values of $null will remove the env var during the scope.
#>
function Invoke-WithNeoIPCAuth {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Auth,

        [Parameter(Mandatory)]
        [scriptblock]$ScriptBlock,

        [Parameter()]
        [hashtable]$ExtraEnvVars
    )

    $envNames = @(
        'NEOIPC_DHIS2_TOKEN',
        'NEOIPC_DHIS2_USER',
        'NEOIPC_DHIS2_PASSWORD',
        'NEOIPC_DHIS2_SESSION_ID'
    )
    if ($ExtraEnvVars) {
        $envNames += $ExtraEnvVars.Keys
        $envNames = $envNames | Select-Object -Unique
    }

    # Save current values
    $saved = @{}
    foreach ($name in $envNames) {
        $saved[$name] = [Environment]::GetEnvironmentVariable($name, 'Process')
    }

    try {
        # Clear all auth env vars first. [NullString]::Value removes a variable; $null would bind as '' and leave it
        # present but empty, here and in the caller's session afterwards.
        foreach ($name in @('NEOIPC_DHIS2_TOKEN', 'NEOIPC_DHIS2_USER',
                           'NEOIPC_DHIS2_PASSWORD', 'NEOIPC_DHIS2_SESSION_ID')) {
            [Environment]::SetEnvironmentVariable($name, [NullString]::Value, 'Process')
        }

        # Set env vars matching the resolved auth type
        if ($Auth.AuthType -eq 'Token') {
            $env:NEOIPC_DHIS2_TOKEN = $Auth.Token
        }
        elseif ($Auth.AuthType -eq 'Basic') {
            $env:NEOIPC_DHIS2_USER = $Auth.Username
            $env:NEOIPC_DHIS2_PASSWORD = Get-NeoIPCAuthPassword -Auth $Auth
        }

        # Set extra env vars
        if ($ExtraEnvVars) {
            foreach ($kvp in $ExtraEnvVars.GetEnumerator()) {
                [Environment]::SetEnvironmentVariable($kvp.Key, $kvp.Value ?? [NullString]::Value, 'Process')
            }
        }

        # Execute the script block
        & $ScriptBlock
    }
    finally {
        # Restore original env vars
        foreach ($name in $saved.Keys) {
            [Environment]::SetEnvironmentVariable($name, $saved[$name] ?? [NullString]::Value, 'Process')
        }
    }
}

<#
.SYNOPSIS
Stream and parse Quarto render output, detecting errors and warnings.

.DESCRIPTION
A failed render's reason reaches the caller on the error stream, once per error line, so
it survives a quiet build; its warnings go on as warnings and the rest of the output is
verbose. The word on a finished render is the one host line this helper writes.

.PARAMETER Arguments
Array of arguments to pass to quarto.

.PARAMETER Description
Human-readable description for log messages (e.g. "partner report for NEO_AT_01").

.OUTPUTS
PSCustomObject with Status ('Success', 'Error'), ExitCode, and Messages.
#>
function Invoke-QuartoRender {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string[]]$Arguments,

        [Parameter()]
        [string]$Description = 'Quarto render'
    )

    # Every line of a render's error is an error of its own: the first must not end the call in a session that
    # stops at errors.
    if (-not $PSBoundParameters.ContainsKey('ErrorAction')) { $ErrorActionPreference = 'Continue' }
    # A module's function does not see the preferences that a build's own -Verbose and -Debug set, but the
    # level that the build hands its children says the same.
    if (-not $PSBoundParameters.ContainsKey('Verbose') -and $env:NEOIPC_LOG_LEVEL -in 'verbose', 'debug') { $VerbosePreference = 'Continue' }
    if (-not $PSBoundParameters.ContainsKey('Debug') -and $env:NEOIPC_LOG_LEVEL -eq 'debug') { $DebugPreference = 'Continue' }

    $messages = [System.Collections.Generic.List[string]]::new()
    $errorLines = [System.Collections.Generic.List[string]]::new()
    $isError = $false
    $inBacktrace = $false
    $pendingErrorLine = $null
    $warningBody = $false

    Write-Debug "Quarto command: quarto $($Arguments -join ' ')"

    & quarto @Arguments 2>&1 | ForEach-Object -Process {
        $s = "$_"
        if ($s -eq 'System.Management.Automation.RemoteException') { $s = '' }

        $messages.Add($s) | Out-Null

        if ($isError) {
            if ($s -match '^Backtrace:') {
                $inBacktrace = $true
                if ($pendingErrorLine) {
                    $errorLines.Add($pendingErrorLine) | Out-Null
                    Write-Error $pendingErrorLine
                    $pendingErrorLine = $null
                }
            }
            elseif ($inBacktrace) {
                # Silently collect backtrace lines (available in Messages)
            }
            elseif ($s -match '^\s*$') {
                # skip blank lines in error block
            }
            else {
                if ($pendingErrorLine) {
                    $errorLines.Add($pendingErrorLine) | Out-Null
                    Write-Error $pendingErrorLine
                    $pendingErrorLine = $null
                }
                $errorLines.Add($s) | Out-Null
                Write-Error $s
            }
        }
        elseif ($warningBody) {
            # The rest of a warning runs to the first blank line — the colour
            # reset Quarto prints after a filter's message — or to the line on
            # the finished file, whatever its lines look like: a sentence that
            # happens to begin with WARNING or ERROR is still part of the
            # message, and must neither restart the classification nor mark the
            # render as failed.
            if (($s -replace '\e\[[0-9;]*m', '') -match '^(\s*$|Output created:)') {
                $warningBody = $false
                $s | Write-Verbose
            }
            else {
                $s | Write-Warning
            }
        }
        elseif ((Get-NeoIPCRenderLogLevel -Line $s) -eq 'Error') {
            $isError = $true
            $pendingErrorLine = $s
        }
        elseif ((Get-NeoIPCRenderLogLevel -Line $s) -eq 'Warning') {
            # Anything the classifier misses falls to the else branch, where
            # Write-Verbose hides it unless -Verbose was passed — so a report
            # could warn about the records it was built from while the build log
            # stayed silent at the verbosity people actually run.
            $s | Write-Warning
            $warningBody = Test-NeoIPCRenderWarningHead -Line $s
        }
        elseif (Test-NeoIPCRenderAnnouncement -Line $s) {
            # The loader's line naming the neoipcr it loaded: the build log shows
            # it at normal verbosity, or a render runs a package nobody can see
            # it chose.
            $s | Write-Host
        }
        else {
            $s | Write-Verbose
        }
    }

    if ($pendingErrorLine) {
        $errorLines.Add($pendingErrorLine) | Out-Null
        Write-Error $pendingErrorLine
    }

    $exitCode = $LASTEXITCODE

    if ($isError -or $exitCode -ne 0) {
        $status = 'Error'
        if ($exitCode -ne 0) {
            $messages.Add("Quarto exit code $exitCode") | Out-Null
        }
        # Safety net: if the process failed but nothing got classified as an
        # error above (regex didn't match), the caller of a quiet run would hear
        # nothing at all. The tail of the captured output goes to the error
        # stream, the one stream that survives quiet.
        if ($errorLines.Count -eq 0) {
            $tailCount = [math]::Min(40, $messages.Count)
            Write-Error "Quarto render failed (exit code $exitCode) but no recognised error line was captured. Last $tailCount lines of output:"
            $messages | Select-Object -Last $tailCount | ForEach-Object {
                if ($_ -ne '') { Write-Error "  $_" }
            }
        }
    }
    else {
        $status = 'Success'
        Write-Host "done." -ForegroundColor Green
    }

    [PSCustomObject]@{
        Status   = $status
        ExitCode = $exitCode
        Messages = $messages
    }
}

<#
.SYNOPSIS
Run an Rscript command and parse its output, handling multi-line rlang errors.

.DESCRIPTION
A failed run's reason reaches the caller on the error stream, once per error line, so it
survives a quiet build; its warnings go on as warnings and the rest of the output is
verbose.

.PARAMETER Arguments
Array of arguments to pass to Rscript.

.PARAMETER Description
Label used in debug/error messages. Default: 'Rscript'.

.PARAMETER Command
The Rscript executable. Default: 'Rscript'.

.OUTPUTS
PSCustomObject with Status ('Success' or 'Error'), ExitCode, Messages, and ErrorLines.
#>
function Invoke-Rscript {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string[]]$Arguments,

        [Parameter()]
        [string]$Description = 'Rscript',

        [Parameter()]
        [string]$Command = 'Rscript'
    )

    # As in Invoke-QuartoRender: the first line of an error must not end the call, and the build's verbosity
    # comes from the level that it hands its children.
    if (-not $PSBoundParameters.ContainsKey('ErrorAction')) { $ErrorActionPreference = 'Continue' }
    if (-not $PSBoundParameters.ContainsKey('Verbose') -and $env:NEOIPC_LOG_LEVEL -in 'verbose', 'debug') { $VerbosePreference = 'Continue' }
    if (-not $PSBoundParameters.ContainsKey('Debug') -and $env:NEOIPC_LOG_LEVEL -eq 'debug') { $DebugPreference = 'Continue' }

    $messages = [System.Collections.Generic.List[string]]::new()
    $errorLines = [System.Collections.Generic.List[string]]::new()
    $isError = $false
    $inBacktrace = $false

    Write-Debug "$Description command: $Command $($Arguments -join ' ')"

    & $Command @Arguments 2>&1 | ForEach-Object -Process {
        $s = "$_"
        if ($s -eq 'System.Management.Automation.RemoteException') { $s = '' }

        $messages.Add($s) | Out-Null

        if ($isError) {
            if ($s -match '^Backtrace:') {
                $inBacktrace = $true
            }
            elseif ($inBacktrace) {
                # Silently collect backtrace lines (available in Messages)
            }
            elseif ($s -match '^\s*$') {
                # skip blank lines in error block
            }
            elseif ($s -eq 'Execution halted') {
                # final R line after an error
            }
            else {
                $errorLines.Add($s) | Out-Null
                Write-Error $s
            }
        }
        elseif ((Get-NeoIPCRenderLogLevel -Line $s) -eq 'Error') {
            $isError = $true
            $errorLines.Add($s) | Out-Null
            Write-Error $s
        }
        elseif ((Get-NeoIPCRenderLogLevel -Line $s) -eq 'Warning') {
            $s | Write-Warning
        }
        elseif (Test-NeoIPCRenderAnnouncement -Line $s) {
            # The loader's line naming the neoipcr it loaded, shown as in the
            # Quarto render's loop.
            $s | Write-Host
        }
        else {
            $s | Write-Verbose
        }
    }

    $exitCode = $LASTEXITCODE

    if ($isError -or $exitCode -ne 0) {
        $status = 'Error'
        if ($exitCode -ne 0 -and -not $isError) {
            $messages.Add("$Description exit code $exitCode") | Out-Null
        }
        # Safety net: if the process failed but nothing got classified as an
        # error above (regex didn't match), the caller of a quiet run would hear
        # nothing at all. The tail of the captured output goes to the error
        # stream, the one stream that survives quiet.
        if ($errorLines.Count -eq 0) {
            $tailCount = [math]::Min(40, $messages.Count)
            Write-Error "$Description failed (exit code $exitCode) but no recognised error line was captured. Last $tailCount lines of output:"
            $messages | Select-Object -Last $tailCount | ForEach-Object {
                if ($_ -ne '') { Write-Error "  $_" }
            }
        }
    }
    else {
        $status = 'Success'
    }

    [PSCustomObject]@{
        Status     = $status
        ExitCode   = $exitCode
        Messages   = $messages
        ErrorLines = $errorLines
    }
}

<#
.SYNOPSIS
Split a locale code into its language and territory components.

.PARAMETER Locale
Locale code (e.g. 'de_AT', 'de', 'en_GB', 'en').

.OUTPUTS
Hashtable with keys: Language (always set), Territory (null when absent), Code (original input).
#>
function Split-NeoIPCLocale {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Locale
    )

    $parts = $Locale -split '_', 2
    return @{
        Language  = $parts[0].ToLowerInvariant()
        Territory = if ($parts.Count -gt 1) { $parts[1] } else { $null }
        Code      = $Locale
    }
}

<#
.SYNOPSIS
Resolve the localized QMD file for a report.

.DESCRIPTION
Looks for BaseName.Language.qmd first, falls back to BaseName.qmd.
Throws if neither exists.

.PARAMETER ReportDirPath
Directory containing the QMD files.

.PARAMETER BaseName
Base name of the report (e.g. 'Partner-Report').

.PARAMETER Locale
Locale or language code (e.g. 'en', 'de', 'de_AT').
#>
function Resolve-NeoIPCLocaleQmd {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$ReportDirPath,

        [Parameter(Mandatory)]
        [string]$BaseName,

        [Parameter(Mandatory)]
        [string]$Locale
    )

    $language = (Split-NeoIPCLocale -Locale $Locale).Language

    if ($language -eq 'en') {
        $qmdFilePath = Join-Path $ReportDirPath "$BaseName.qmd"
    }
    else {
        $qmdFilePath = Join-Path $ReportDirPath "$BaseName.$language.qmd"
    }

    if (Test-Path -LiteralPath $qmdFilePath) {
        return $qmdFilePath
    }

    # Fallback to default (no language suffix)
    $defaultQmdFilePath = Join-Path $ReportDirPath "$BaseName.qmd"
    if (Test-Path -LiteralPath $defaultQmdFilePath) {
        return $defaultQmdFilePath
    }

    throw "No QMD found for '$BaseName' in locale '$Locale'. Expected '$qmdFilePath' or '$defaultQmdFilePath'."
}

<#
.SYNOPSIS
Resolve the folder a report build writes to, as its caller names it.

.DESCRIPTION
Takes a path relative to the caller's current location, which .NET's current directory does not follow;
one with a tilde at its start for the home folder, which PowerShell expands for its own commands and not
for a script's parameter; and one on a drive that the caller made with New-PSDrive. The folder need not
exist, and none is created. A path that leads to no folder of the file system is refused.

.PARAMETER Path
The path as the caller gave it.

.OUTPUTS
[string] The full path of the folder.

.EXAMPLE
$outputDirPath = Resolve-NeoIPCReportFolder -Path '~/reports'

Gives the folder reports in the caller's home folder.
#>
function Resolve-NeoIPCReportFolder {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    # Inside a try, so that a refusal reaches the caller even where SilentlyContinue would let it pass here.
    try {
        [System.IO.Path]::GetFullPath((Resolve-NeoIPCFileSystemPath -Path $Path -Noun 'folder' -SessionState $PSCmdlet.SessionState))
    }
    catch { $PSCmdlet.ThrowTerminatingError($_) }
}

<#
.SYNOPSIS
Make a folder that a report build writes to, where it does not exist yet.

.DESCRIPTION
Ends in an error where the path is a file or lies below one, or where the folder cannot be made, so that a
build stops there and does not find out when it writes its report.

.PARAMETER Path
The full path of the folder, as Resolve-NeoIPCReportFolder gives it.

.PARAMETER Parameter
The build's parameter that names the folder, for the error's text.

.PARAMETER WhatIf
Says which folder it would make, and makes none; a path that is a file is still refused.

.PARAMETER Confirm
Asks before it makes the folder, which it does not without this switch, as its confirm impact is Medium. A
folder that is declined ends in an error, like one that cannot be made.

.EXAMPLE
Initialize-NeoIPCReportFolder -Path $outputDirPath -Parameter '-OutputDir' -WhatIf:$WhatIfPreference

Makes the output directory of a build, or says so in a preview, whose preference a module's function does
not see.
#>
function Initialize-NeoIPCReportFolder {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter(Mandatory)]
        [string]$Parameter
    )

    # Inside a try, so that a refusal reaches the caller even where SilentlyContinue would let it pass here.
    try {
        if (Test-Path -LiteralPath $Path -PathType Container) { return }
        # New-Item takes the path of an existing file without a word, and a path below one, too.
        if (Test-Path -LiteralPath $Path) {
            throw "The path of $Parameter, '$Path', is a file. Name a folder."
        }
        New-Item -ItemType Directory -Path $Path -Force -ErrorAction Stop | Out-Null
        if (-not $WhatIfPreference -and -not (Test-Path -LiteralPath $Path -PathType Container)) {
            throw "The folder of $Parameter, '$Path', was not made."
        }
    }
    catch { $PSCmdlet.ThrowTerminatingError($_) }
}

<#
.SYNOPSIS
Verify that Quarto is installed and knitr support is available.
#>
function Test-QuartoInstallation {
    [CmdletBinding()]
    param()

    $errors = [System.Collections.Generic.List[string]]::new()

    # Quarto emits terminal spinner frames (|), (/), (-), (\) that clutter
    # captured output. Filter them out before logging or error-checking.
    $spinnerPattern = '^\([|/\-\\]\) '

    try {
        $outInstall = & quarto check install 2>&1 |
            Where-Object { $_ -notmatch $spinnerPattern }
        if ($LASTEXITCODE -ne 0) {
            $errors.Add("'quarto check install' failed with exit code $LASTEXITCODE. Output: $([string]::Join("`n", $outInstall))")
        }
        else {
            Write-Verbose "quarto check install output:`n$([string]::Join("`n", $outInstall))"
            if ($outInstall -match 'Error|ERROR|FAILED|NOT FOUND') {
                $errors.Add("'quarto check install' output indicates problems: $([string]::Join("`n", $outInstall))")
            }
        }
    }
    catch {
        $errors.Add("Failed to run 'quarto check install': $($_.Exception.Message)")
    }

    try {
        $outKnitr = & quarto check knitr 2>&1 |
            Where-Object { $_ -notmatch $spinnerPattern }
        if ($LASTEXITCODE -ne 0) {
            $errors.Add("'quarto check knitr' failed with exit code $LASTEXITCODE. Output: $([string]::Join("`n", $outKnitr))")
        }
        else {
            Write-Verbose "quarto check knitr output:`n$([string]::Join("`n", $outKnitr))"
            if ($outKnitr -match 'Error|ERROR|FAILED|NOT FOUND') {
                $errors.Add("'quarto check knitr' output indicates problems: $([string]::Join("`n", $outKnitr))")
            }
        }
    }
    catch {
        $errors.Add("Failed to run 'quarto check knitr': $($_.Exception.Message)")
    }

    if ($errors.Count -gt 0) {
        throw ("Quarto checks failed:`n" + ($errors -join "`n`n"))
    }
}

<#
.SYNOPSIS
Format a value for a Quarto -P parameter as a single-quoted YAML scalar.

.DESCRIPTION
Quarto reads each -P value as YAML, and a value that stands there plain can arrive as something other than the text given: everything after a space and a hash sign falls away, a colon and a space turn the value into a mapping, surrounding spaces are lost, and the words null, true, and false or a number-like word arrive as no value, a boolean, or a number. Within a single-quoted scalar every character reaches the render as given, except those the refusal below stops before they can, and only the quote itself is written doubled inside.

Two classes of character are refused, with no quoting as alternative. A value holding a line feed, a carriage return, or the separators U+2028 and U+2029: Quarto splits the pair at the first colon or equals sign with a pattern whose value half stops at exactly those four characters, and a pair it does not match it drops without a word, so the value would be gone from the render in silence. A value holding any other C0 control character, NUL included: the YAML reader behind -P refuses a NUL anywhere in its input before it parses anything, and rejects every other control character but a tab inside a single-quoted scalar; the error with which it fails the render prints the offending line, so such a value would end the build and write its content into the log.

.PARAMETER Value
The string to format. The empty string formats to a pair of quotes; whether an empty value is passed to the render is the caller's decision, not this function's.

.PARAMETER Name
The parameter the value belongs to, which a refused value is named by in the error message. The message names no value, since parameter values can carry patient data.

.OUTPUTS
The value as a single-quoted YAML scalar.
#>
function Format-QmdParamValue {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Value,

        [Parameter()]
        [string]$Name
    )

    # parseMetadataFlagValue (quarto-cli) pairs each -P argument with
    # /^([^=:]+)[=:](.*)$/ and drops one that does not match; the dot excludes
    # line feed, carriage return, U+2028, and U+2029. What survives that reads
    # through js-yaml 4.1.1, which quarto-cli's import map pins from Skypack:
    # it refuses a NUL anywhere in its input before parsing anything, with
    # 'null byte is not allowed in input', and a single-quoted scalar segment
    # holding any other C0 control besides a tab throws 'expected valid JSON
    # character'. Both throws stand in quarto-cli's bundled copy of the same
    # reader, js-yaml 4.1.0, at js-yaml.js:2395-2398 and :1138; the :1138 throw
    # is reached from readSingleQuotedScalar at :1422. Either error fails the
    # render with the offending line printed.
    if ($Value -match '[\u0000-\u0008\u000A-\u001F\u2028\u2029]') {
        $located = if ($Name) { "The value of the $Name parameter" } else { 'A parameter value' }
        throw "$located contains a character the Quarto -P reading cannot take: a line break or separator drops the whole parameter without a warning, and any other C0 control character fails the render with the value in the error."
    }

    # YAML 1.2, section 6.9: the single quote is the only character that needs
    # doubling inside a single-quoted scalar.
    "'" + $Value.Replace("'", "''") + "'"
}

<#
.SYNOPSIS
Convert a hashtable of parameter values into Quarto -P key:value argument pairs.

.DESCRIPTION
String values go through Format-QmdParamValue, so each reaches the render as the text given. Booleans are written as the lowercase words true and false, which Quarto's YAML reader takes as booleans. Values of the other types go plain: the reports keep their numeric parameters as numbers, and a quoted value arrives as text whatever it looked like — text is neither the boolean nor the number the report expects. A value that is null, empty, or only whitespace is skipped: no pair is emitted for it, which is how the builders read such a value as not given.

.PARAMETER Values
Hashtable of parameter names and values.

.OUTPUTS
Array of alternating '-P' and 'key:value' strings.
#>
function Build-QmdParamPairs {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Values
    )

    $pairs = @()
    foreach ($k in $Values.Keys) {
        $v = $Values[$k]
        if ($null -ne $v -and -not ([string]::IsNullOrWhiteSpace([string]$v))) {
            $pairs += '-P'
            $pairs += if ($v -is [string]) { "${k}:$(Format-QmdParamValue -Name $k -Value $v)" } elseif ($v -is [bool]) { "${k}:$($v.ToString().ToLowerInvariant())" } else { "${k}:$v" }
        }
    }
    return $pairs
}
