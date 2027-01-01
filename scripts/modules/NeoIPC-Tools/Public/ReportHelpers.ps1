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
Applies the env vars of the resolved auth (and any -ExtraEnvVars) for the
duration of the script block and restores the caller's process environment
afterwards through Use-ScopedEnvironment. The four NEOIPC_DHIS2_* variables
are cleared for the duration before the resolved auth sets the ones its type
uses, so an inherited credential cannot reach a child process of the build.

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

    # Every auth variable is cleared for the duration before the resolved one is set, so a value the
    # caller's session carried cannot reach a child of the build. $null in this hashtable means cleared;
    # Use-ScopedEnvironment removes the variable rather than leaving it present and empty. A new
    # hashtable, not the caller's -ExtraEnvVars: the merge below must not write into the caller's own.
    $scoped = @{
        'NEOIPC_DHIS2_TOKEN' = $null
        'NEOIPC_DHIS2_USER' = $null
        'NEOIPC_DHIS2_PASSWORD' = $null
        'NEOIPC_DHIS2_SESSION_ID' = $null
    }

    # Set env vars matching the resolved auth type
    if ($Auth.AuthType -eq 'Token') {
        $scoped['NEOIPC_DHIS2_TOKEN'] = $Auth.Token
    }
    elseif ($Auth.AuthType -eq 'Basic') {
        $scoped['NEOIPC_DHIS2_USER'] = $Auth.Username
        $scoped['NEOIPC_DHIS2_PASSWORD'] = Get-NeoIPCAuthPassword -Auth $Auth
    }

    # Extra env vars win over the auth values, as they did when the two were applied in sequence.
    if ($ExtraEnvVars) {
        foreach ($kvp in $ExtraEnvVars.GetEnumerator()) {
            $scoped[$kvp.Key] = $kvp.Value
        }
    }

    Use-ScopedEnvironment -Variables $scoped -ScriptBlock $ScriptBlock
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

.DESCRIPTION
The POSIX name for the locale's children (LC_ALL) is composed here and returned
as the LcAll key, because the rule is one rule all report builders follow:
language and territory joined with an underscore and '.UTF-8' appended, the
territory in capitals; a tag of a bare language has no POSIX name, and its
LcAll is null, which is what clears the variable for a builder. Only a language
with an optional two-letter territory is accepted; a tag carrying more, a
script or a modifier behind the territory or a territory of other than two
letters, is refused, for no child process starts with a name composed from it.

.PARAMETER Locale
Locale tag, two or three ASCII letters for the language with an optional
two-letter territory behind an underscore or a hyphen
(e.g. 'de_AT', 'de-AT', 'de', 'en_GB', 'en', 'fil_PH').

.OUTPUTS
Hashtable with keys: Language (always set, lower-cased), Territory (the two
letters in capitals, null when absent, so a composed LC_ALL always takes its
POSIX form), Code (original input), LcAll (the POSIX name described above,
null for a bare language).
#>
function Split-NeoIPCLocale {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Locale
    )

    if ($Locale -notmatch '^[A-Za-z]{2,3}([-_][A-Za-z]{2})?\z') {
        throw ('Locale ''{0}'' is not a language with an optional two-letter territory. ' +
            'Give a form such as ''de'', ''en-GB'', or ''de_AT''.') -f $Locale
    }

    $parts = $Locale -split '[-_]', 2
    $territory = if ($parts.Count -gt 1) { $parts[1].ToUpperInvariant() } else { $null }
    $language = $parts[0].ToLowerInvariant()
    $lcAll = if ($territory) { '{0}_{1}.UTF-8' -f $language, $territory } else { $null }
    return @{
        Language  = $language
        Territory = $territory
        Code      = $Locale
        LcAll     = $lcAll
    }
}

<#
.SYNOPSIS
Read the locales a caller asked for as one list.

.DESCRIPTION
Report builders take their locales as a list whose entries may also carry
several tags joined with commas and may spell one tag in more than one way.
This turns such a request into the list the build renders: every entry split
on commas, every tag trimmed, lower-cased, and spelled with the underscore as
its separator, and every repeat dropped, so one tag yields one report, one
name, and one build-report entry whatever its spellings. A list in which no
language is left, every entry empty or blank, is refused: a build of nothing
must not end as a success. It reads no report source and decides no language
the report has — the builder still refuses a language the report has no source
for. Tags come back lower-cased; Split-NeoIPCLocale gives the territory its
POSIX capitals from there.

.PARAMETER Locale
One or more locale tags, some entries carrying several of them joined with
commas (e.g. @('DE_AT', 'de-at', 'en,de')).

.OUTPUTS
[string[]] The distinct tags, lower-cased, trimmed, and spelled with the
underscore separator, in first-seen order.

.EXAMPLE
Resolve-NeoIPCLocaleList -Locale @('DE_AT', 'de-at', 'en,de')
# 'de_at', 'en', 'de'
#>
function Resolve-NeoIPCLocaleList {
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$Locale
    )

    $distinct = @(
        $Locale |
            ForEach-Object { $_ -split ',' } |
            ForEach-Object { $_.Trim().ToLowerInvariant().Replace('-', '_') } |
            Where-Object { $_ } |
            Select-Object -Unique
    )
    if ($distinct.Count -eq 0) {
        if ($Locale.Count -eq 0) {
            throw 'No language was given; give at least one, such as ''en''.'
        }
        $given = ($Locale | ForEach-Object { "'$_'" }) -join ', '
        throw ('The list of languages {0} names no language; give at least one, such as ''en''.' -f $given)
    }
    $distinct
}

<#
.SYNOPSIS
List the languages a report can be built in.

.DESCRIPTION
A report builds in English while its unsuffixed source stands, and in every
further language whose suffixed source and own generated texts both stand;
scripts/Invoke-Localization.ps1 -Update writes those texts into
content.<language>/_sR.yaml beside the source, and only where the translation
is complete enough for it to accept them. The builders' tab-completion offers
these languages and Resolve-NeoIPCLocaleQmd refuses every other language to
them, so what completion offers and what a build takes are one set read from
one call.

.PARAMETER ReportDirPath
Directory containing the report's sources and the texts' directories.

.PARAMETER BaseName
Base name of the report (e.g. 'Partner-Report').

.OUTPUTS
[string[]] The language tags the report builds in, lower-cased and sorted.
#>
function Get-NeoIPCReportLanguages {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$ReportDirPath,

        [Parameter(Mandatory)]
        [string]$BaseName
    )

    $languages = @()
    if (Test-Path -LiteralPath (Join-Path $ReportDirPath "$BaseName.qmd")) {
        $languages += 'en'
    }
    foreach ($language in (Get-ChildItem -LiteralPath $ReportDirPath -File -Filter "$BaseName.*.qmd" |
        ForEach-Object { ($_.BaseName -split '\.', 3)[1].ToLowerInvariant() })) {
        # English is the unsuffixed master and Resolve-NeoIPCLocaleQmd maps it
        # there alone, so a suffixed English source names no buildable language.
        if ($language -ne 'en' -and
            (Test-Path -LiteralPath (Join-Path $ReportDirPath "content.$language" '_sR.yaml'))) {
            $languages += $language
        }
    }
    return @($languages | Sort-Object -Unique)
}

<#
.SYNOPSIS
Resolve the localized QMD file for a report.

.DESCRIPTION
Returns BaseName.Language.qmd for the locale's language, or BaseName.qmd for
English. A language the report has no source for is refused, never answered
with the English source: the file an ignored language would name still carries
that language in its name, so its readers would take an English report for a
translated one. The refusal names the languages the report builds in, the set
Get-NeoIPCReportLanguages gives; where further sources stand whose texts are
missing, it adds that scripts/Invoke-Localization.ps1 -Update writes those. A
language whose own generated texts do not stand is refused for the same reason:
the build would render English texts under that language's name, and the run
named above is what writes those texts, and only where the translation is
complete enough for it to accept them.

.PARAMETER ReportDirPath
Directory containing the QMD files.

.PARAMETER BaseName
Base name of the report (e.g. 'Partner-Report').

.PARAMETER Locale
Locale or language code, with an underscore or a hyphen between the parts
(e.g. 'en', 'de', 'de_AT', 'de-AT').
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
    $available = @(Get-NeoIPCReportLanguages -ReportDirPath $ReportDirPath -BaseName $BaseName)

    if ($available -contains $language) {
        if ($language -eq 'en') {
            return Join-Path $ReportDirPath "$BaseName.qmd"
        }
        return Join-Path $ReportDirPath "$BaseName.$language.qmd"
    }

    if ($language -ne 'en' -and (Test-Path -LiteralPath (Join-Path $ReportDirPath "$BaseName.$language.qmd"))) {
        # The source stands; its language's texts do not. The report's own
        # translated strings reach the render from content.<language>/_sR.yaml,
        # which only the po4a run of scripts/Invoke-Localization.ps1 -Update
        # writes, and only once the translation is complete enough; without it
        # the source answers in English while its name promises the language.
        throw (('The {0} report has no texts in language ''{1}''. Run ' +
            './scripts/Invoke-Localization.ps1 -Update to write them; where they ' +
            'are still missing afterwards, the translation is not complete enough.') -f $BaseName, $language)
    }

    # The languages the report has are the ones it builds in, the set
    # Get-NeoIPCReportLanguages gives and the builders' completion offers; the
    # English master counts as en only while it stands. Where sources stand
    # whose texts are missing, that run is what turns them buildable, and the
    # reader of a short list on a fresh checkout is told so.
    $quoted = ($available | ForEach-Object { "'$_'" }) -join ', '
    $message = ('The {0} report has no source for language ''{1}'' (asked for as ''{2}''). ' +
        'Languages the report has: {3}.') -f $BaseName, $language, $Locale, $quoted
    $textlessSources = @(
        Get-ChildItem -LiteralPath $ReportDirPath -File -Filter "$BaseName.*.qmd" |
            ForEach-Object { ($_.BaseName -split '\.', 3)[1] } |
            Where-Object { $available -notcontains $_ }
    )
    if ($textlessSources.Count -gt 0) {
        $message += ' Some languages stand with their source but without their texts; ' +
            './scripts/Invoke-Localization.ps1 -Update writes them.'
    }
    throw $message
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
