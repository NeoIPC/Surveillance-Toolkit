#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Pester gate holding the Partner and Reference Reports to a failing chunk that
    fails the render.

.DESCRIPTION
    Each report must halt its render on a failing chunk rather than typeset the
    error into its body and let the chunks after it run on without what that chunk
    bound. A swallowed chunk error is a defect rather than a warning because a
    chunk's output can carry a fact that surfaces only where it is needed: a table's
    sparse-data footnote fires only on a row below the threshold, so a swallowed error
    drops that footnote and every later one while the render still reports success. A
    chunk hidden with `include: false` halts whatever `execute: error` says, so setup
    code is not what travels this way. The paragraphs below say how the gate keeps the
    halt on: the report's own `execute: error: false`, the layers Quarto merges over it,
    and a chunk's own `error: true` or `opts_chunk$set(error = …)`.

    So each of the two reports must set `execute: error: false` in its
    `_quarto.yml`, and no layer Quarto reads over it may re-set it: a
    profile or local configuration Quarto merges in, a directory's metadata, and
    a document's own YAML each take `execute`, and a document's own setting
    decides for that document alone, which is how one file could go on swallowing
    its errors while the report as a whole stops. Quarto stops its upward walk at a
    report's own `_quarto.yml` (quarto-cli 1.11.9 project-context.ts:616), so a layer
    above that file is never read; the gate holds that each report directory carries the
    file, which is what makes the layers below it the only ones Quarto merges. Quarto
    merges a `knitr:` configuration's `opts_chunk:` map over the chunk options it built
    from `execute`, at the top level and under a format, in each of those layers; the
    dotted `knitr.opts_chunk:` is not read, because Quarto passes it on as one key and a
    render with it halts as if it were absent. Beyond
    the configuration, a chunk's own `#| error: true` option outranks every one of
    those layers for that chunk, so no chunk of either report may carry it either,
    nor set the option from inside R with `opts_chunk$set(error = …)`, which carries
    to every chunk after it in the same render. The YAML is read with
    powershell-yaml, as the font gate reads it; only the chunk options are matched as
    text, being Quarto's own line format rather than YAML, and that last setting is
    read by R's parser, so this gate needs `Rscript` on the path.

    Beyond the chunk-option settings, code gets past the render guard in two ways, past this gate's
    settings check: it hands knitr's default `error` hook back to the hook store, or it hands knitr a
    replacement `evaluate` function that drops the error result before any hook is applied. A static
    reader, scripts/Get-ReportChunkErrorSets.R, flags every write to `error` or `evaluate` it can read —
    a `knit_hooks$set` taking either key or a whole hook table that carries one of them back, a
    `knit_hooks$restore` (which resets every hook), a `$delete` naming either key, and a `$append`
    naming either or handed a whole hook table, which turns the slot into a list that no longer
    dispatches as a function. Each write is read bare, through a name bound to the store, qualified, on
    an abbreviated `$` name or a numeric position the reader pins to a method, or handed to `do.call` or
    `rlang::exec`; so is a knitr render, `render` bare or qualified and its `render_*` and `stitch`
    variants alike. `$merge`
    is no way past and is not flagged: it returns a merged list without reassigning the store the render
    reads, so the installed hook stands. The reader runs over every report in the tree, not the two with
    an `execute:` block alone, the guard file that installs the hook excepted.

    The Validation Report, the Partner Certificate and the Patient Data Report set no `execute:` block at
    all and inherit Quarto's own default, so the settings check above reads only the two reports that
    carry one; the hook-removal reader, by contrast, runs over every report in the tree.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/ReportExecutionSettings.Tests.ps1
#>

BeforeDiscovery {
    $reports = @('Partner-Report', 'Reference-Report')
}

BeforeAll {
    Import-Module powershell-yaml -ErrorAction Stop
    $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..')).Path
    $reportsDir = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..' 'reports')).Path

    # The `execute` a parsed Quarto configuration carries, wherever it sits: at
    # its top level, under `format: <fmt>:`, or under a format's `variables:`,
    # which Quarto sends to the renderer beside the format's own settings.
    function Find-ExecuteSetting {
        param([System.Collections.IDictionary] $Config)
        if ($Config.Contains('execute')) { 'execute' }
        # Quarto lifts a bare execution key into the format's execute settings, so a
        # document or layer that writes `error: true` with no `execute:` key re-enables
        # the swallowed halt just the same.
        if ($Config.Contains('error')) { 'error' }
        if (-not $Config.Contains('format')) { return }
        $format = $Config['format']
        if ($format -isnot [System.Collections.IDictionary]) { return }
        foreach ($fmt in $format.Keys) {
            $fmtConfig = $format[$fmt]
            if ($fmtConfig -is [System.Collections.IDictionary]) {
                if ($fmtConfig.Contains('execute')) { "format.$fmt.execute" }
                if ($fmtConfig.Contains('error')) { "format.$fmt.error" }
                $variables = $fmtConfig['variables']
                if ($variables -is [System.Collections.IDictionary] -and $variables.Contains('execute')) {
                    "format.$fmt.variables.execute"
                }
            }
        }
    }

    # The places a report's own top-level `_quarto.yml` carries an execute setting beyond
    # its single sanctioned top-level `execute: error: false` — a bare top-level `error`, or
    # an execute or error under a format or its `variables:`. Those all swallow the halt,
    # while the top-level `execute` is the setting the report is supposed to carry.
    function Find-ExecuteSettingBeyondOwnTopLevel {
        param([System.Collections.IDictionary] $Config)
        @(Find-ExecuteSetting $Config) | Where-Object { $_ -ne 'execute' }
    }

    # The YAML Quarto reads from a .qmd or .Rmd, as one document, found the way
    # quarto-cli's readYamlFromMarkdown finds it.
    function Get-DocumentYaml {
        param([string] $Path)
        $multiline = [System.Text.RegularExpressions.RegexOptions]::Multiline
        $markdown = (Get-Content -Raw -LiteralPath $Path) -replace '\r\n?', "`n"
        $markdown = [regex]::Replace($markdown, '<!--[\W\w]*?-->', '', $multiline)
        $markdown = [regex]::Replace($markdown, '^([\t >]*`{3,})[^`\n]*\n[\W\w]*?\n\1\s*$', '', $multiline)
        $blocks = foreach ($match in [regex]::Matches($markdown,
                '(^)(---[ \t]*[\r\n]+(?![ \t]*[\r\n]+)[\W\w]*?[\r\n]+(?:---|\.\.\.))([ \t]*)$', $multiline)) {
            $block = $match.Groups[2].Value -replace '^---', '' -replace '---\s*$', ''
            $block = ($block -split "`n" | ForEach-Object TrimEnd) -join "`n"
            if (-not $block.StartsWith("`n`n") -and -not $block.StartsWith("`n---") -and $block.Trim()) { $block }
        }
        -join $blocks
    }

    # Whether a chunk-option `error` value discards the halt. The value has two readings and they
    # must be told apart: a block-option line `#| error:` and a configuration's map are read as
    # YAML, where the boolean false is spelled `false`, `no` and `off` in any case, while knitr
    # evaluates a chunk-header option as R (measured on knitr 1.52), where only the constant `FALSE`
    # and the name `F` are false and those same words are names the render resolves. -HeaderForm
    # selects the R reading. Both readings share the rest: a logical value is a truth value; a
    # number, read through its text, is evaluate's stop_on_error, whose measured
    # scale is 0 continue over the error and 1 stop without signalling, so a number keeps the halt
    # only at 2; an empty value is no value at all and keeps it. A name, an expression, or anything
    # else outside its reading is read as discarding it, because a false alarm here costs one look
    # at a line while a miss typesets an error into a published report.
    function Test-ChunkErrorValue {
        param($Value, [switch] $HeaderForm)
        if ($null -eq $Value) { return $false }
        if ($Value -is [bool]) { return $Value }
        # A number is read as its text: powershell-yaml hands `0`/`1`/`2` as integers, and the
        # text below is what every number, however typed, becomes — so a raw [int] needs no branch
        # of its own; the reader is fed a real integer directly in a dedicated test below.
        $text = "$Value".Trim()
        if (-not $text) { return $false }
        # R's logical false keeps the halt under either reading: the constant `FALSE` and the name `F`,
        # each by its own case, so a name such as `f` (which base R never binds) is not mistaken for
        # false — a chunk can write `f <- TRUE` and set `error = f`, and mistaking that name for false
        # would hide the opt-out, the safe direction the render takes.
        if ($text -cin @('FALSE', 'F')) { return $false }
        # The YAML false-words are false only to a block-option line or a configuration, which reach
        # their value as YAML text; knitr evaluates a chunk header as R, so there the words are names
        # and fall through to the safe reading below.
        if (-not $HeaderForm -and $text.ToLowerInvariant() -in @('false', 'no', 'off')) { return $false }
        # A bare number, with or without R's integer suffix, is evaluate's stop_on_error. Only the suffix
        # is read case-insensitively, so `2L` and `2l` both give the number 2, the only number that halts.
        $number = [double]0
        if ($text -match '^(?<n>[0-9]+)[lL]?$' -and [double]::TryParse($Matches.n, [ref]$number)) {
            return ($number -ne 2)
        }
        $true
    }

    # Whether a configuration's own `knitr: opts_chunk:` map holds an `error` that is not
    # false. The dotted spelling `knitr.opts_chunk:` is not read here: Quarto hands the
    # whole dotted name to the renderer as one key, and a render with that spelling halts
    # as if the line were absent (measured on Quarto 1.11.9), so flagging it would enforce
    # dead configuration. A format's `variables:` goes to Pandoc, not to the renderer.
    function Test-ChunkErrorKnitrMap {
        param([System.Collections.IDictionary] $Config)
        if (-not $Config.Contains('knitr')) { return $false }
        $knitr = $Config['knitr']
        if ($knitr -isnot [System.Collections.IDictionary]) { return $false }
        if (-not $knitr.Contains('opts_chunk')) { return $false }
        $opts = $knitr['opts_chunk']
        if ($opts -isnot [System.Collections.IDictionary]) { return $false }
        if (-not $opts.Contains('error')) { return $false }
        Test-ChunkErrorValue $opts['error']
    }

    # The chunk-option `error` a configuration carries through Quarto's `knitr:` key, at
    # its top level or under a format. Quarto merges that map over the chunk options it
    # built from `execute` (quarto-cli 1.11.9 src/resources/rmd/execute.R:365-371), and a
    # render with `knitr: opts_chunk: error: true` in the project's `_quarto.yml` typeset a
    # failing chunk although the same file set `execute: error: false`.
    function Find-ChunkErrorKnitrSetting {
        param([System.Collections.IDictionary] $Config)
        if (Test-ChunkErrorKnitrMap $Config) { 'knitr.opts_chunk' }
        if (-not $Config.Contains('format')) { return }
        $format = $Config['format']
        if ($format -isnot [System.Collections.IDictionary]) { return }
        foreach ($fmt in $format.Keys) {
            $fmtConfig = $format[$fmt]
            if ($fmtConfig -is [System.Collections.IDictionary] -and (Test-ChunkErrorKnitrMap $fmtConfig)) {
                "format.$fmt.knitr.opts_chunk"
            }
        }
    }

    # The lines of a document in which a chunk opts out of the halt, in either form it can
    # be written: the block-option comment line, or the option in the chunk header. The forms
    # hand the value to the render through different readers, so each is read with its own:
    # the block line as YAML, its `#|` run parsed from the `error` line to the run's end — a YAML
    # key's value is decided only by what follows it — the header as R. Each reading takes:
    # `on`, `T`, `error=TRUE`, and a `!expr` value as discarding the halt, as does a number
    # other than 2: a number is evaluate's stop_on_error on the bare-knitr route, where 0 and 1
    # hand the error to the output hook and only 2 halts before it, one off that scale halting
    # the render in evaluate's own check (measured on evaluate 1.0.5 / knitr 1.52); through
    # Quarto every numeric `error` already halts in its YAML validation, which is the flagging
    # direction. Logical false by that reading's own spelling (the YAML words by one, `FALSE`
    # and `F` by the other) as leaving the halt standing; a value that is no value at all,
    # standing alone in its run, as no opt-out. A value outside its reading is read as an
    # opt-out: a false alarm here costs one look at a line, a miss lets an error be typeset.
    function Find-ChunkErrorOptOut {
        param([string] $Path)
        # The key stands plain or quoted: `#| "error": true` is a YAML spelling of the same option,
        # which the render reads as one (measured on knitr 1.52 / xfun 0.62).
        $blockPattern = '^[ \t]*#[ \t]*\|[ \t]*(?:error|"error"|''error'')[ \t]*:[ \t]*(.*?)[ \t]*(?:\s\#.*)?$'
        # xfun hands a `#|` run to csv_options unless its first line opens with a `key:` pair, the
        # colon followed by a space or the line's end (measured on xfun 0.62); csv_options parses the
        # line as R `key = value` pairs separated by commas through `eval(parse(...))`, which takes a
        # quoted key as the same name (measured: `#| "error" = TRUE` typesets a failing chunk), so the
        # key stands plain or quoted here too. Its value is read with the header's R reading. The
        # `error` pair may follow other pairs on the line, so whole pairs without a comma, comment, or
        # the line's end may stand before it, and a comma, comment, or end of line ends its value.
        $csvPattern = '^[ \t]*#[ \t]*\|[ \t]*(?:[^,\#]*,[ \t]*)*?(?:error|"error"|''error'')[ \t]*=[ \t]*(.*?)[ \t]*(?:,|\#|$)'
        $headerPattern = '^[ \t]*`{3,}\{[rR][^}\n]*[ ,({]error[ \t]*=[ \t]*([^,}\n]*)'
        $blockLines = @(foreach ($found in @(Select-String -LiteralPath $Path -Pattern $blockPattern)) {
            $value = $found.Matches[0].Groups[1].Value.Trim()
            $discard = if ($value) {
                Test-ChunkErrorValue $value
            } else {
                Test-ChunkErrorRun $Path $found.LineNumber
            }
            if ($discard) { $found.LineNumber }
        })
        $csvLines = @(foreach ($found in @(Select-String -LiteralPath $Path -Pattern $csvPattern)) {
            $value = $found.Matches[0].Groups[1].Value.Trim()
            if (-not (Test-ChunkErrorValue $value -HeaderForm)) { continue }
            $found.LineNumber
        })
        $headerLines = @(foreach ($found in @(Select-String -LiteralPath $Path -Pattern $headerPattern)) {
            $value = $found.Matches[0].Groups[1].Value.Trim()
            if (-not (Test-ChunkErrorValue $value -HeaderForm)) { continue }
            $found.LineNumber
        })
        @(($blockLines + $csvLines + $headerLines) | Sort-Object -Unique)
    }

    # The lines of a `#|` run form one YAML document: xfun hands the run to the YAML parser with the
    # marker stripped, so the value may be a folded scalar on the lines under the key (measured on
    # knitr 1.52 / xfun 0.62: `#| error:` then `#|   true` sets TRUE and typesets a failing chunk).
    # A null `error` never reaches the renderer, whether it stands alone in the run or shares the
    # run with other options: Quarto refuses the empty value in YAML validation, and a bare
    # `knitr::knit` of the same option halts the render in `&&` (both measured) — so a null is no
    # opt-out, and the lone null on its own line is not flagged. A run with a null `error` and other
    # lines halts the render just the same; the gate still flags it as unreadable, since reading it
    # need not decide which stop catches it. A run whose YAML does not parse (the same-indent
    # continuation is one) likewise carries a value outside the reading and is flagged as every
    # unreadable value is; such a document fails the render in parsing, and a miss would be the
    # worse error.
    function Test-ChunkErrorRun {
        param([string] $Path, [int] $LineNumber)
        $lines = @(Get-Content -LiteralPath $Path)
        $run = @($lines[$LineNumber - 1])
        $more = $false
        for ($i = $LineNumber; $i -lt $lines.Count; $i++) {
            if ($lines[$i] -notmatch '^[ \t]*#[ \t]*\|') { break }
            $more = $true
            $run += $lines[$i]
        }
        $yaml = ($run | ForEach-Object { $_ -replace '^[ \t]*#[ \t]*\|[ \t]?', '' }) -join "`n"
        $parsed = try { ConvertFrom-Yaml $yaml } catch { return $true }
        if ($parsed -isnot [System.Collections.IDictionary]) { return $more }
        if (-not $parsed.Contains('error')) { return $more }
        $value = $parsed['error']
        if ($null -eq $value) { return $more }
        Test-ChunkErrorValue $value
    }
}

Describe 'The <_> fails the render on a failing chunk' -ForEach $reports {
    BeforeAll {
        $reportDir = Join-Path $reportsDir $_
    }

    It 'sets execute: error: false in its _quarto.yml' {
        $config = Get-Content -Raw -LiteralPath (Join-Path $reportDir '_quarto.yml') | ConvertFrom-Yaml
        $execute = $config['execute']
        $execute | Should -BeOfType ([System.Collections.IDictionary]) -Because 'the report must set execute'
        $execute['error'] | Should -BeFalse -Because 'a failing chunk must fail the render, not print into the report'
    }

    It 'sets nothing beyond that execute in its _quarto.yml' {
        # The report's own `_quarto.yml` is a Quarto configuration like any other, so a
        # `format: <fmt>: execute:` there or a bare `error` under a format, or a bare
        # top-level `error`, would re-enable the swallowed halt. Only the top-level
        # `execute` the test above fixes to false is sanctioned.
        $config = Get-Content -Raw -LiteralPath (Join-Path $reportDir '_quarto.yml') | ConvertFrom-Yaml
        @(Find-ExecuteSettingBeyondOwnTopLevel $config) |
            Should -BeNullOrEmpty -Because 'the master file''s own top-level execute: error: false is the only execute setting Quarto may read from it'
    }

    It 'sets no chunk error through knitr.opts_chunk in its _quarto.yml' {
        $config = Get-Content -Raw -LiteralPath (Join-Path $reportDir '_quarto.yml') | ConvertFrom-Yaml
        @(Find-ChunkErrorKnitrSetting $config) | Should -BeNullOrEmpty -Because 'Quarto merges that map over the options built from execute, so it would swallow the halt again'
    }

    It 'has no profile or local configuration that sets execute' {
        $overrides = foreach ($file in Get-ChildItem -LiteralPath $reportDir -File |
                Where-Object Name -Match '^_quarto-.+\.ya?ml$|^_quarto\.ya?ml\.local$') {
            $config = Get-Content -Raw -LiteralPath $file.FullName | ConvertFrom-Yaml
            if ($config -is [System.Collections.IDictionary]) {
                Find-ExecuteSetting $config | ForEach-Object { "$($file.Name): $_" }
                Find-ChunkErrorKnitrSetting $config | ForEach-Object { "$($file.Name): $_" }
            }
        }
        $overrides | Should -BeNullOrEmpty
    }

    It 'has no directory metadata that sets execute' {
        $overrides = foreach ($file in Get-ChildItem -LiteralPath $reportDir -Recurse -Include '_metadata.yml', '_metadata.yaml') {
            $config = Get-Content -Raw -LiteralPath $file.FullName | ConvertFrom-Yaml
            if ($config -is [System.Collections.IDictionary]) {
                $name = [System.IO.Path]::GetRelativePath($reportDir, $file.FullName)
                Find-ExecuteSetting $config | ForEach-Object { "${name}: $_" }
                Find-ChunkErrorKnitrSetting $config | ForEach-Object { "${name}: $_" }
            }
        }
        $overrides | Should -BeNullOrEmpty
    }

    It 'has no document whose YAML sets execute' {
        $overrides = foreach ($file in Get-ChildItem -LiteralPath $reportDir -Recurse -Include '*.qmd', '*.Rmd') {
            $yaml = Get-DocumentYaml $file.FullName
            $config = if ($yaml) { ConvertFrom-Yaml $yaml }
            if ($config -is [System.Collections.IDictionary]) {
                Find-ExecuteSetting $config | ForEach-Object { "$($file.Name): $_" }
                Find-ChunkErrorKnitrSetting $config | ForEach-Object { "$($file.Name): $_" }
            }
        }
        $overrides | Should -BeNullOrEmpty
    }

    It 'has no chunk that opts out with error: true' {
        $chunks = foreach ($file in Get-ChildItem -LiteralPath $reportDir -Recurse -Include '*.qmd', '*.Rmd') {
            $lines = Find-ChunkErrorOptOut $file.FullName
            if ($lines) { "$($file.Name): line $($lines -join ', ')" }
        }
        $chunks | Should -BeNullOrEmpty
    }

    It 'has no chunk that sets error through opts_chunk$set' {
        # Quarto writes execute: error: false once, into the session's default chunk
        # options, and knitr merges each chunk over whatever that store holds when the
        # chunk runs — so a setting made in one chunk carries to every chunk after it.
        $setsFile = Join-Path $TestDrive 'chunk-error-sets.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $reportDir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the report must be readable by the parser'
        $settings = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.keeps_halt -ne 'TRUE' })
        $shown = ($settings | ForEach-Object { "$($_.file):$($_.line) = $($_.value)" }) -join '; '
        $settings | Should -BeNullOrEmpty -Because ('a setting of error that is not false lets a later failing chunk be typeset; found ' + $shown)
    }
}

Describe 'Each report is its own Quarto project' {
    It 'holds its own _quarto.yml, so no layer above it is read' -ForEach $reports {
        # resolveProjectConfig walks up from a document and stops at the first directory
        # holding a _quarto.yml (quarto-cli 1.11.9 project-context.ts:616), and merges
        # directory metadata only from that file down (project-shared.ts:320-321), so a report
        # whose own directory holds the file is governed by nothing above it. Holding that file
        # is what makes the per-report layers the gate reads the only ones Quarto sees; were it
        # absent, a parent's _quarto.yml and any execute in it would govern the report.
        $reportDir = Join-Path $reportsDir $_
        $own = @(Get-ChildItem -LiteralPath $reportDir -File |
            Where-Object Name -Match '^_quarto\.ya?ml$')
        $own | Should -Not -BeNullOrEmpty -Because 'Quarto stops its upward walk at the report''s own project file, so a report without one would be governed by a parent layer'
    }
}

Describe 'The detectors find what they forbid' {
    BeforeAll {
        # Under Pester's test drive, so the run leaves nothing in the shared system temp folder.
        $scratch = Join-Path $TestDrive 'execution-settings-fixtures'
        New-Item -ItemType Directory -Force -Path $scratch | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $scratch 'top-level.yml'), "execute:`n  error: true`n")
        [System.IO.File]::WriteAllText((Join-Path $scratch 'bare-error.yml'), "error: true`n")
        [System.IO.File]::WriteAllText((Join-Path $scratch 'under-format.yml'), "format:`n  pdf:`n    execute:`n      error: true`n")
        [System.IO.File]::WriteAllText((Join-Path $scratch 'under-format-bare-error.yml'), "format:`n  pdf:`n    error: true`n")
        [System.IO.File]::WriteAllText((Join-Path $scratch 'variables.yml'), "format:`n  html:`n    variables:`n      execute:`n        error: true`n")
        # A master _quarto.yml that carries its sanctioned top-level execute: false and,
        # beyond it, a format that swallows the halt; and one that carries only the sanction.
        [System.IO.File]::WriteAllText((Join-Path $scratch 'master-format.yml'), "execute:`n  error: false`nformat:`n  pdf:`n    execute:`n      error: true`n")
        [System.IO.File]::WriteAllText((Join-Path $scratch 'master-clean.yml'), "execute:`n  error: false`n")
        [System.IO.File]::WriteAllText((Join-Path $scratch 'document.qmd'), "---`nexecute:`n  error: true`n---`n`nText.`n")
        [System.IO.File]::WriteAllText((Join-Path $scratch 'opt-outs.qmd'),
            ('```{r Show}' + "`n" + '#| error: TRUE' + "`n" + '1 + 1' + "`n" + '```' + "`n"))
        [System.IO.File]::WriteAllText((Join-Path $scratch 'header-opt-out.qmd'),
            ('```{r Show, error=TRUE}' + "`n" + '1 + 1' + "`n" + '```' + "`n"))
        # Every spelling a chunk's opt-out takes, and the values that mean the halt stays.
        [System.IO.File]::WriteAllText((Join-Path $scratch 'opt-out-forms.qmd'), (@(
            '```{r One}'
            '#| error: true # a comment after the value'
            '1 + 1'
            '```'
            ''
            '```{r Two}'
            '#| error: !expr is_production'
            '1 + 1'
            '```'
            ''
            '```{r Three, error=T}'
            '1 + 1'
            '```'
            ''
            '```{r Four, error=FALSE}'
            '1 + 1'
            '```'
            ''
            '```{r Five-false}'
            '#| error: false # the halt stays'
            '1 + 1'
            '```'
            ''
            '```{r Five-zero}'
            '#| error: 0'
            '1 + 1'
            '```'
            ''
            '```{r Six}'
            '#| error: on'
            '1 + 1'
            '```'
            ''
        ) -join "`n"))
        # `error:` with no value stops knitr 1.51 ("invalid 'x' type in 'x && y'") and is not a
        # boolean to Quarto's schema, so it stands in its own document, not the forms document.
        [System.IO.File]::WriteAllText((Join-Path $scratch 'empty-error.qmd'), (@(
            '```{r Empty}'
            '#| error:'
            '1 + 1'
            '```'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $scratch 'knitr-top-level.yml'),
            "execute:`n  error: false`nknitr:`n  opts_chunk:`n    error: true`n")
        [System.IO.File]::WriteAllText((Join-Path $scratch 'knitr-under-format.yml'),
            "format:`n  pdf:`n    knitr:`n      opts_chunk:`n        error: on`n")
        [System.IO.File]::WriteAllText((Join-Path $scratch 'knitr-false.yml'),
            "knitr:`n  opts_chunk:`n    error: false`n")
        # The dotted spelling is one key to Quarto, and a render with it halts as if the
        # line were absent, so the detector must not report it.
        [System.IO.File]::WriteAllText((Join-Path $scratch 'knitr-dotted.yml'),
            "knitr.opts_chunk:`n  error: true`n")
        # A number is no truth value to the renderer: eng_r hands it to evaluate as
        # stop_on_error, whose measured scale is 0 continue, 1 stop-without-signalling, 2
        # halt. So a numeric error keeps the halt only at 2; 0 and 1 let an error through.
        [System.IO.File]::WriteAllText((Join-Path $scratch 'numeric-opt-outs.qmd'), (@(
            '```{r Zero}'
            '#| error: 0'
            '1 + 1'
            '```'
            ''
            '```{r One}'
            '#| error: 1'
            '1 + 1'
            '```'
            ''
            '```{r Two}'
            '#| error: 2'
            '1 + 1'
            '```'
            ''
        ) -join "`n"))
        # `#| key = value` runs, which xfun's csv_options parses as R through `eval(parse(...))`
        # (measured on xfun 0.62), so their `error` keeps the halt only at R's own `FALSE`/`F` and at
        # the number 2 — the header reading, not the YAML words. A comma carries a second option whose
        # pair must not hide the `error` before or after it. That parse accepts a quoted key, so
        # `#| "error" = TRUE` is the same opt-out as the plain pair, typesetting a failing chunk
        # (measured on xfun 0.62) — the key may stand in double or single quotes, plain or beside a
        # preceding pair.
        [System.IO.File]::WriteAllText((Join-Path $scratch 'csv-error-forms.qmd'), (@(
            '```{r Csv-true}'
            '#| error = TRUE'
            '1 + 1'
            '```'
            '```{r Csv-false}'
            '#| error = FALSE'
            '1 + 1'
            '```'
            '```{r Csv-off}'
            '#| error = off'
            '1 + 1'
            '```'
            '```{r Csv-two}'
            '#| error = 2'
            '1 + 1'
            '```'
            '```{r Csv-pair-first}'
            '#| eval = FALSE, error = TRUE'
            '1 + 1'
            '```'
            '```{r Csv-pair-second}'
            '#| error = TRUE, eval = FALSE'
            '1 + 1'
            '```'
            '```{r Csv-quoted-true}'
            '#| "error" = TRUE'
            '1 + 1'
            '```'
            '```{r Csv-quoted-pair-first}'
            '#| label = "x", "error" = TRUE'
            '1 + 1'
            '```'
            '```{r Csv-single-quoted-true}'
            "#| 'error' = TRUE"
            '1 + 1'
            '```'
            ''
        ) -join "`n"))
        # The YAML block-option run is one document, so `error` reaches the render in spellings a
        # one-line reading misses; each form was rendered over a failing chunk (Quarto 1.11.9 /
        # knitr 1.52 / xfun 0.62): a quoted key parses to the same option and typesets the error; a
        # continuation line indented under the key is that document's folded scalar, so `error:`
        # then `#|   true` sets TRUE and typesets; a same-indent continuation breaks the YAML, so
        # that render dies in parsing; and `#| 'error': false` and the folded `false` keep the halt.
        # A null `error` is no opt-out, with or without other options in its run: its render halts,
        # Quarto refusing the empty value in YAML validation and a bare `knitr::knit` dying in `&&`
        # (both measured). The gate still flags a null that shares its run with following lines: a
        # run whose `error` the reading cannot see is unreadable, and a false alarm costs one look
        # at a line that halts the render either way.
        [System.IO.File]::WriteAllText((Join-Path $scratch 'yaml-forms-extra.qmd'), (@(
            '```{r Quoted-true}'
            '#| "error": true'
            '1 + 1'
            '```'
            ''
            '```{r Quoted-false}'
            '#| ''error'': false'
            '1 + 1'
            '```'
            ''
            '```{r Fold-true}'
            '#| error:'
            '#|   true'
            '1 + 1'
            '```'
            ''
            '```{r Fold-false}'
            '#| error:'
            '#|   false'
            '1 + 1'
            '```'
            ''
            '```{r Null-then-option}'
            '#| error:'
            '#| eval: false'
            '1 + 1'
            '```'
            ''
            '```{r Fold-same-indent}'
            '#| error:'
            '#| true'
            '1 + 1'
            '```'
            ''
        ) -join "`n"))
        $script:scratch = $scratch
    }

    AfterAll {
        if (Test-Path -LiteralPath $scratch) { Remove-Item -LiteralPath $scratch -Recurse -Force }
    }

    It 'reads execute at the top level of a configuration' {
        Find-ExecuteSetting (ConvertFrom-Yaml (Get-Content -Raw (Join-Path $scratch 'top-level.yml'))) |
            Should -Be 'execute'
    }

    It 'reads an error set through knitr.opts_chunk at the top level' {
        @(Find-ChunkErrorKnitrSetting (ConvertFrom-Yaml (Get-Content -Raw (Join-Path $scratch 'knitr-top-level.yml')))) |
            Should -Be 'knitr.opts_chunk'
    }

    It 'reads an error set through knitr.opts_chunk under a format' {
        @(Find-ChunkErrorKnitrSetting (ConvertFrom-Yaml (Get-Content -Raw (Join-Path $scratch 'knitr-under-format.yml')))) |
            Should -Be 'format.pdf.knitr.opts_chunk'
    }

    It 'leaves a knitr.opts_chunk error that is false alone' {
        @(Find-ChunkErrorKnitrSetting (ConvertFrom-Yaml (Get-Content -Raw (Join-Path $scratch 'knitr-false.yml')))) |
            Should -BeNullOrEmpty
    }

    It 'leaves the dotted knitr.opts_chunk spelling alone, which Quarto does not read' {
        @(Find-ChunkErrorKnitrSetting (ConvertFrom-Yaml (Get-Content -Raw (Join-Path $scratch 'knitr-dotted.yml')))) |
            Should -BeNullOrEmpty
    }

    It 'reads every way a chunk sets error through opts_chunk$set' {
        [System.IO.File]::WriteAllText((Join-Path $scratch 'opts-set-forms.qmd'), (@(
            '```{r One}'
            'knitr::opts_chunk$set(error = TRUE)'
            '```'
            ''
            '```{r Two}'
            '  opts_chunk$set('
            '    error = FALSE'
            '  )'
            '```'
            ''
            '```{r Three}'
            '# knitr::opts_chunk$set(error = 1)'
            's <- "opts_chunk$set(error = 2)"'
            'knitr:::opts_chunk$set(error = is_production)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'sets.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $scratch $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the fixtures'
        $discarded = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.keeps_halt -ne 'TRUE' } | ForEach-Object { "$($_.file):$($_.line)" })
        # The value only the render can answer is read as discarding the halt; the FALSE
        # written across lines keeps it, and neither the comment nor the string is a call.
        $discarded | Should -Be @('opts-set-forms.qmd:2', 'opts-set-forms.qmd:14')
    }

    It 'reads a chunk that sets error to a name, never R''s false, as discarding the halt' {
        # `f <- TRUE; opts_chunk$set(error = f)` gives the render a logical TRUE, which
        # discards the halt. A name is not R's false, even `f`; only `FALSE` and base's `F` read as
        # false (the constant `FALSE` and the name `F` base R binds to it), so an unresolved name such as `f` is read
        # as discarding the halt without resolving its binding, the safe direction. The `f <- TRUE`
        # stands for whatever the render resolves it to.
        $dir = Join-Path $TestDrive 'alias-true-error'
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'alias-true.qmd'), (@(
            '```{r Alias-true}'
            'f <- TRUE'
            'knitr::opts_chunk$set(error = f)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'alias-true.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the fixture'
        @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.keeps_halt -ne 'TRUE' } | ForEach-Object { "$($_.file):$($_.line)" }) |
            Should -Be 'alias-true.qmd:3'
    }

    It 'reads a bare error key that Quarto lifts into the execute settings' {
        Find-ExecuteSetting (ConvertFrom-Yaml (Get-Content -Raw (Join-Path $scratch 'bare-error.yml'))) |
            Should -Be 'error'
    }

    It 'reads execute under a format' {
        Find-ExecuteSetting (ConvertFrom-Yaml (Get-Content -Raw (Join-Path $scratch 'under-format.yml'))) |
            Should -Be 'format.pdf.execute'
    }

    It 'reads a bare error under a format, which Quarto lifts the same way' {
        Find-ExecuteSetting (ConvertFrom-Yaml (Get-Content -Raw (Join-Path $scratch 'under-format-bare-error.yml'))) |
            Should -Be 'format.pdf.error'
    }

    It 'reads execute under a format''s variables' {
        Find-ExecuteSetting (ConvertFrom-Yaml (Get-Content -Raw (Join-Path $scratch 'variables.yml'))) |
            Should -Be 'format.html.variables.execute'
    }

    It 'reads a format that swallows the halt beyond a master file''s own top-level execute' {
        @(Find-ExecuteSettingBeyondOwnTopLevel (ConvertFrom-Yaml (Get-Content -Raw (Join-Path $scratch 'master-format.yml')))) |
            Should -Be 'format.pdf.execute'
    }

    It 'leaves a master file that carries only its sanctioned top-level execute alone' {
        @(Find-ExecuteSettingBeyondOwnTopLevel (ConvertFrom-Yaml (Get-Content -Raw (Join-Path $scratch 'master-clean.yml')))) |
            Should -BeNullOrEmpty
    }

    It 'reads execute from a document''s own YAML' {
        $config = ConvertFrom-Yaml (Get-DocumentYaml (Join-Path $scratch 'document.qmd'))
        $config.Contains('execute') | Should -BeTrue
    }

    It 'finds a chunk that opts out on its own comment line' {
        Find-ChunkErrorOptOut (Join-Path $scratch 'opt-outs.qmd') | Should -Be 2
    }

    It 'finds a chunk that opts out in its header' {
        Find-ChunkErrorOptOut (Join-Path $scratch 'header-opt-out.qmd') | Should -Be 1
    }

    It 'reads every spelling of the opt-out and none of the values that keep the halt' {
        # 2 `true`, 7 the `!expr`, 11 `T`, 25 the numeric 0, 30 `on` discard the halt; the
        # `false` on 20 and the header `FALSE` on 15 keep it. Each value stands in its own chunk,
        # since knitr refuses a repeated block option key. 0 and `on` reach knitr as a halt value
        # only with Quarto's YAML validation off (the schema wants a boolean); the reader still
        # reads what stands in the file.
        Find-ChunkErrorOptOut (Join-Path $scratch 'opt-out-forms.qmd') | Should -Be @(2, 7, 11, 25, 30)
    }

    It 'reads an empty chunk error as keeping the halt' {
        # `error:` with no value is no opt-out; its own document because both renderers refuse it.
        @(Find-ChunkErrorOptOut (Join-Path $scratch 'empty-error.qmd')) | Should -BeNullOrEmpty
    }

    It 'reads an error option written in the csv_options form, whose value is read as R' {
        # xfun reads a `#|` run through csv_options unless its first line opens with a `key:` pair
        # followed by a space or the line's end, so the value is parsed as R: TRUE, `off` (a name),
        # and a later `error` pair discard the halt, R's `FALSE` and the number 2 keep it. That parse
        # takes a quoted key as the same name, so the quoted `error` pairs are opt-outs too.
        Find-ChunkErrorOptOut (Join-Path $scratch 'csv-error-forms.qmd') |
            Should -Be @(2, 10, 18, 22, 26, 30, 34)
    }

    It 'flags a chunk whose numeric error lets the render pass an error' {
        # 0 and 1 reach evaluate as a stop_on_error that does not halt; only 2 halts, so 0
        # and 1 are opt-outs and 2 is not — measured at the bare-knitr layer the stitch route
        # takes; through Quarto every numeric `error` already halts in YAML validation, the
        # flagging direction.
        Find-ChunkErrorOptOut (Join-Path $scratch 'numeric-opt-outs.qmd') | Should -Be @(2, 7)
    }

    It 'reads the YAML run around the error option, not just its own line' {
        # The YAML spellings above the fixture proves out of the render: 2 the quoted key and 12 the
        # folded `true` set the option and typeset a failing chunk; 24 the null error sharing its
        # run with another option is flagged unreadable — its render halts, at Quarto's YAML
        # validation or in `&&`, and the flag costs one look at a line that cannot typeset; 30 the
        # same-indent continuation breaks the YAML, a value outside the reading, flagged as every
        # unreadable value is. The `false` on 7 and the folded `false` on 18 keep the halt.
        Find-ChunkErrorOptOut (Join-Path $scratch 'yaml-forms-extra.qmd') | Should -Be @(2, 12, 24, 30)
    }

    It 'reads numeric, list, and alias forms of opts_chunk$set(error = ...)' {
        # Its own directory, so the collector over it reads only these chunks.
        $dir = Join-Path $TestDrive 'opts-set-numeric-alias'
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'opts-set-numeric-alias.qmd'), (@(
            '```{r Set-zero}'
            'knitr::opts_chunk$set(error = 0)'
            '```'
            ''
            '```{r Set-two}'
            'knitr::opts_chunk$set(error = 2)'
            '```'
            ''
            '```{r Set-list}'
            'opts_chunk$set(list(error = TRUE))'
            '```'
            ''
            '```{r Set-alias}'
            'oc <- knitr::opts_chunk'
            'oc$set(error = TRUE)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'numeric-alias.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the fixtures'
        $rows = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile)
        $discarded = @($rows | Where-Object { $_.keeps_halt -ne 'TRUE' } |
            ForEach-Object { "$($_.file):$($_.line)" })
        # A numeric 0, the unnamed list, and the alias all discard the halt; only the
        # numeric 2 keeps it.
        $discarded | Should -Be @('opts-set-numeric-alias.qmd:2', 'opts-set-numeric-alias.qmd:10',
            'opts-set-numeric-alias.qmd:15')
        @($rows | Where-Object { $_.line -eq '6' -and $_.keeps_halt -eq 'TRUE' }) |
            Should -Not -BeNullOrEmpty -Because 'a numeric error of 2 is evaluate halt-on-first-error'
    }

    It 'reads a name-held list, a super-assign alias, and a resolvable name set' {
        # knitr unwraps any single unnamed argument that evaluates to a list, a `<<-` reaches
        # the same option store as `<-`, and a bare name the render resolves may set error to
        # anything — all three discard the halt and must be flagged.
        $dir = Join-Path $TestDrive 'opts-set-name-alias-name'
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'forms.qmd'), (@(
            '```{r Name-held-list}'
            'o <- list(error = TRUE)'
            'opts_chunk$set(o)'
            '```'
            ''
            '```{r Super-alias}'
            'oc <<- knitr::opts_chunk'
            'oc$set(error = TRUE)'
            '```'
            ''
            '```{r Resolvable-name}'
            'no <- TRUE'
            'opts_chunk$set(error = no)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'name-alias-name.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the fixtures'
        $rows = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile)
        $discarded = @($rows | Where-Object { $_.keeps_halt -ne 'TRUE' } |
            ForEach-Object { "$($_.file):$($_.line)" })
        $discarded | Should -Be @('forms.qmd:3', 'forms.qmd:8', 'forms.qmd:13')
    }

    It 'reads a chunk that subsets with an omitted argument' {
        # `df[, 2]` holds R's empty symbol mid-call; the reader steps over it and still reports
        # the error set in the same chunk, rather than stopping on the subsetting form.
        $dir = Join-Path $TestDrive 'opts-set-omitted-arg'
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'subsets.qmd'), (@(
            '```{r Subset}'
            'd <- df[, 2]'
            'knitr::opts_chunk$set(error = TRUE)'
            'e <- df[]'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'omitted-arg.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'a subsetting call with an omitted argument must not stop the reader'
        $rows = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile)
        $discarded = @($rows | Where-Object { $_.keeps_halt -ne 'TRUE' } |
            ForEach-Object { "$($_.file):$($_.line)" })
        $discarded | Should -Be @('subsets.qmd:3')
    }

    It 'carries an alias bound in an included setup file to a later included file' {
        # Quarto splices each include's chunks where its shortcode stands and runs the whole
        # document in one session, so `oc`, bound in the setup file included first, reaches a set
        # in the file included later; chunk-local reading cannot see that carry.
        $dir = Join-Path $TestDrive 'alias-carries-includes'
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '---'
            'title: t'
            '---'
            '{{< include _content.qmd >}}'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_content.qmd'), (@(
            '{{< include _setup.qmd >}}'
            ''
            'prose'
            ''
            '{{< include _tables.qmd >}}'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_setup.qmd'), (@(
            '```{r bind}'
            'oc <- knitr::opts_chunk'
            '```'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_tables.qmd'), (@(
            '```{r use}'
            'oc$set(error = TRUE)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'alias-carries.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the include tree'
        $discarded = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.keeps_halt -ne 'TRUE' } | ForEach-Object { "$($_.file):$($_.line)" })
        $discarded | Should -Be @('_tables.qmd:2')
    }

    It 'carries an alias through one document only, never across two documents' {
        # A project renders each document in its own session, so an alias bound in one
        # document's include tree must not reach a set in another's, where the name is unknown:
        # a session-wide carry would flag what no render can actually reach.
        $dir = Join-Path $TestDrive 'alias-scoped-per-document'
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'DocA.qmd'), (@(
            '---'
            'title: a'
            '---'
            '{{< include _setupA.qmd >}}'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_setupA.qmd'), (@(
            '```{r bind}'
            'oc <- knitr::opts_chunk'
            '```'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir 'DocB.qmd'), (@(
            '---'
            'title: b'
            '---'
            '{{< include _contentB.qmd >}}'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_contentB.qmd'), (@(
            '```{r use}'
            'oc$set(error = TRUE)'
            '```'
            ''
            '```{r control}'
            'knitr::opts_chunk$set(error = TRUE)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'alias-scoped.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over both documents'
        $discarded = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.keeps_halt -ne 'TRUE' } | ForEach-Object { "$($_.file):$($_.line)" })
        # only the control set is reported: DocB never binds oc, so its set is no opts_chunk set
        $discarded | Should -Be @('_contentB.qmd:6')
    }

    It 'resolves a nested include against the rendered document''s directory, not the file holding it' {
        # resolvePath binds every include to the rendered document's directory, so the alias in
        # _shared.qmd — reached from sub/_outer.qmd by a path relative to the document, not to
        # the file holding the shortcode — carries to _tail.qmd. A reader that resolved each
        # include against its own file would look for sub/_shared.qmd and miss the binding.
        $dir = Join-Path $TestDrive 'include-entry-dir'
        New-Item -ItemType Directory -Force -Path (Join-Path $dir 'sub') | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '---'
            'title: a'
            '---'
            '{{< include sub/_outer.qmd >}}'
            '{{< include _tail.qmd >}}'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir 'sub/_outer.qmd'), (@(
            '{{< include _shared.qmd >}}'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_shared.qmd'), (@(
            '```{r bind}'
            'oc <- knitr::opts_chunk'
            '```'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_tail.qmd'), (@(
            '```{r use}'
            'oc$set(error = TRUE)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'entry-dir.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the include tree'
        $discarded = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.keeps_halt -ne 'TRUE' } | ForEach-Object { "$($_.file):$($_.line)" })
        $discarded | Should -Be @('_tail.qmd:2')
    }

    It 'follows an include of a file whatever its extension' {
        # standaloneInclude reads whatever file the path names; only following .qmd would miss
        # an opts_chunk$set written in a chunk inside an included .md.
        $dir = Join-Path $TestDrive 'include-any-extension'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '---'
            '---'
            '{{< include _setup.md >}}'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_setup.md'), (@(
            '```{r s}'
            'knitr::opts_chunk$set(error = TRUE)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'any-ext.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the include tree'
        $discarded = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.keeps_halt -ne 'TRUE' } | ForEach-Object { "$($_.file):$($_.line)" })
        $discarded | Should -Be @('_setup.md:2')
    }

    It 'follows a quoted include target with a space in its name' {
        # the shortcode parser strips a quoted parameter's quotes, so `"a b.qmd"` names the
        # file `a b.qmd`; a reader that took the token to the first space would capture `"a`.
        $dir = Join-Path $TestDrive 'include-quoted-name'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '---'
            '---'
            '{{< include "_my setup.qmd" >}}'
            '{{< include _usec.qmd >}}'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_my setup.qmd'), (@(
            '```{r b}'
            'oc <- knitr::opts_chunk'
            '```'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_usec.qmd'), (@(
            '```{r u}'
            'oc$set(error = TRUE)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'quoted.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the include tree'
        $discarded = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.keeps_halt -ne 'TRUE' } | ForEach-Object { "$($_.file):$($_.line)" })
        $discarded | Should -Be @('_usec.qmd:2')
    }

    It 'follows an include whose name is capitalized inside an included file' {
        # an included file's lines match the name case-insensitively, so `{{< INCLUDE ... >}}`
        # splices _bind.qmd, whose alias then carries to the file included after it.
        $dir = Join-Path $TestDrive 'include-capitalized-name'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '---'
            '---'
            '{{< include _inc.qmd >}}'
            '{{< include _used.qmd >}}'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_inc.qmd'), (@(
            '{{< INCLUDE _bind.qmd >}}'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_bind.qmd'), (@(
            '```{r b}'
            'oc <- knitr::opts_chunk'
            '```'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_used.qmd'), (@(
            '```{r u}'
            'oc$set(error = TRUE)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'capitalized.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the include tree'
        $discarded = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.keeps_halt -ne 'TRUE' } | ForEach-Object { "$($_.file):$($_.line)" })
        $discarded | Should -Be @('_used.qmd:2')
    }

    It 'reads the document''s own capitalized include as no include' {
        # the handler dispatches by the exact name, so a capitalized name on the document's own
        # lines is left literal; the alias in _bind.qmd therefore never reaches the set below it.
        $dir = Join-Path $TestDrive 'include-root-capitalized'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir '_bind.qmd'), (@(
            '```{r b}'
            'oc <- knitr::opts_chunk'
            '```'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '---'
            '---'
            '{{< Include _bind.qmd >}}'
            ''
            '```{r use}'
            'oc$set(error = TRUE)'
            '```'
            ''
            '```{r control}'
            'knitr::opts_chunk$set(error = TRUE)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'root-capitalized.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the document'
        $discarded = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.keeps_halt -ne 'TRUE' } | ForEach-Object { "$($_.file):$($_.line)" })
        # only the control: a capitalized include is literal on the document itself, so oc is unknown there
        $discarded | Should -Be @('Doc.qmd:10')
    }

    It 'splices only a standalone include shortcode, not a joined or trailing one' {
        # Quarto's block test wants a single space after `{{<` and nothing after `>}}`; an
        # include written inline or with trailing text is no standalone include and must not be
        # spliced, or it would carry an alias Quarto never bound.
        $dir = Join-Path $TestDrive 'include-inline-not-spliced'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '---'
            '---'
            '{{<include _e1.qmd >}}'
            '{{< include _e2.qmd >}} and more text'
            ''
            '```{r use}'
            'oc$set(error = TRUE)'
            '```'
            ''
            '```{r control}'
            'knitr::opts_chunk$set(error = TRUE)'
            '```'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_e1.qmd'), (@(
            '```{r b}'
            'oc <- knitr::opts_chunk'
            '```'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_e2.qmd'), (@(
            '```{r b}'
            'oc <- knitr::opts_chunk'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'inline.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the document'
        $discarded = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.keeps_halt -ne 'TRUE' } | ForEach-Object { "$($_.file):$($_.line)" })
        # only the control: no standalone include splices _e1 or _e2, so oc stays unknown in `use`
        $discarded | Should -Be @('Doc.qmd:11')
    }

    It 'reads do.call and rlang::exec forms of opts_chunk$set' {
        # the option table's $set reaches the store whether called directly, handed to do.call,
        # or handed to rlang::exec; a list that names no `error` sets nothing.
        $dir = Join-Path $TestDrive 'do-call-exec-set'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '```{r a}'
            'do.call(knitr::opts_chunk$set, list(error = TRUE))'
            '```'
            ''
            '```{r b}'
            'rlang::exec(opts_chunk$set, error = TRUE)'
            '```'
            ''
            '```{r c}'
            'oc <- knitr::opts_chunk'
            'do.call(oc$set, list(error = TRUE))'
            '```'
            ''
            '```{r d}'
            'do.call(knitr::opts_chunk$set, list(dpi = 300))'
            '```'
            ''
            '```{r e}'
            'rlang::exec(knitr::opts_chunk$set, list(error = TRUE))'
            '```'
            ''
            '```{r f}'
            'do.call(args = list(error = TRUE), what = opts_chunk$set)'
            '```'
            ''
            '```{r g}'
            'do.call(knitr::opts_chunk$set, args = list(error = TRUE))'
            '```'
            ''
            '```{r h}'
            'do.call(what = opts_chunk$set, list(error = TRUE))'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'do-call-exec.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the chunks'
        $discarded = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.keeps_halt -ne 'TRUE' } | ForEach-Object { "$($_.file):$($_.line)" })
        $discarded | Should -Be @('Doc.qmd:2', 'Doc.qmd:6', 'Doc.qmd:11', 'Doc.qmd:19',
            'Doc.qmd:23', 'Doc.qmd:27', 'Doc.qmd:31')
    }

    It 'reads an rlang splice of an argument list into opts_chunk$set' {
        # `!!!list(...)` splices the arguments into the call, so the `error` it names sets the
        # store as surely as a named argument written out.
        $dir = Join-Path $TestDrive 'exec-splice-set'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '```{r Splice-true}'
            'rlang::exec(knitr::opts_chunk$set, !!!list(error = TRUE))'
            '```'
            ''
            '```{r Splice-false}'
            'rlang::exec(knitr::opts_chunk$set, !!!list(error = FALSE))'
            '```'
            ''
            '```{r Splice-dpi}'
            'rlang::exec(knitr::opts_chunk$set, !!!list(dpi = 300))'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'exec-splice.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the chunk'
        # Only the spliced TRUE discards the halt. The spliced FALSE and the spliced list
        # that names no `error` are decided solely by unwrapping the `!!!`: a reader that left
        # them opaque would read each as the store's value and report a third discarded line.
        $discarded = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.keeps_halt -ne 'TRUE' } | ForEach-Object { "$($_.file):$($_.line)" })
        $discarded | Should -Be @('Doc.qmd:2')
    }

    It 'splices no include inside a cell whose fence declares shortcodes = false' {
        # Quarto skips the include scan for a cell whose whole verbatim carries the marker
        # `shortcodes = false`, matched case-sensitively and only where `shortcodes` follows the fence
        # and `{` with nothing but whitespace between. The opening cell `{shortcodes=false}` carries it
        # and is skipped; the `{r, shortcodes = false}` cell is not, because the engine name `r, `
        # sits where the match needs `shortcodes` — so even a lower-case `false` leaves the cell
        # eligible when an engine name precedes it. _skip.qmd, in the skipped cell, is read
        # standalone, where `oc` binds nowhere and its set is no opts_chunk set, so nothing is
        # reported for it; a reader that spliced it would report it through the document's own
        # alias. _splice.qmd, in the unmarked cell, is expanded and reported. The document's own
        # set controls that the reader ran.
        $dir = Join-Path $TestDrive 'shortcodes-false-cell'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '```{r setup}'
            'oc <- knitr::opts_chunk'
            'knitr::opts_chunk$set(error = TRUE)'
            '```'
            ''
            '```{shortcodes=false}'
            '{{< include _skip.qmd >}}'
            '```'
            ''
            '```{r, shortcodes = false}'
            '{{< include _splice.qmd >}}'
            '```'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_skip.qmd'), (@(
            '```{r s}'
            'oc$set(error = TRUE)'
            '```'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_splice.qmd'), (@(
            '```{r s}'
            'oc$set(error = TRUE)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'shortcodes-false.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the document'
        $discarded = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.keeps_halt -ne 'TRUE' } | ForEach-Object { "$($_.file):$($_.line)" } | Sort-Object)
        $discarded | Should -Be @('_splice.qmd:2', 'Doc.qmd:3')
    }

    It 'does not skip a cell whose fence declares shortcodes = FALSE, since the marker is case-sensitive' {
        # The marker matches only the lower-case word: ` ```{shortcodes = FALSE} ` is not the marker, so
        # its cell keeps the include scan, `{{< include _use.qmd >}}` splices into the document, and the
        # setup chunk's `oc` is bound where the spliced `oc$set(error = TRUE)` reads as a chunk-option
        # set. The lower-case ` ```{shortcodes=false} ` cell of the test above is the marker and is
        # skipped, leaving its include unreported. A reader that matched the marker case-insensitively
        # would skip this capitalized cell too and report nothing here, so this test pins the case.
        $dir = Join-Path $TestDrive 'shortcodes-false-capital'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '```{r setup}'
            'oc <- knitr::opts_chunk'
            '```'
            ''
            '```{shortcodes = FALSE}'
            '{{< include _use.qmd >}}'
            '```'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_use.qmd'), (@(
            '```{r u}'
            'oc$set(error = TRUE)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'shortcodes-false-capital.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the document'
        $discarded = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.keeps_halt -ne 'TRUE' } | ForEach-Object { "$($_.file):$($_.line)" } | Sort-Object)
        $discarded | Should -Be @('_use.qmd:2') -Because 'a capitalized FALSE is not the lower-case marker, so the cell keeps its include and the spliced set is read'
    }

    It 'splices an include standing inside an ordinary code cell' {
        # Quarto expands the shortcode before the engine runs, so the cell's remaining code
        # still parses; a reader that kept the raw shortcode line would fail to parse the chunk,
        # and a render erroring on it is no excuse for the gate dying.
        $dir = Join-Path $TestDrive 'include-in-code-cell'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '```{r a}'
            'x <- 1'
            '{{< include _tail.qmd >}}'
            'y <- 2'
            '```'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_tail.qmd'), (@(
            '```{r s}'
            'knitr::opts_chunk$set(error = TRUE)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'in-cell.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'a shortcode line inside a chunk must not stop the reader'
        $discarded = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.keeps_halt -ne 'TRUE' } | ForEach-Object { "$($_.file):$($_.line)" })
        $discarded | Should -Be @('_tail.qmd:2')
    }

    It 'skips every include in a cell whose text holds the shortcodes-false marker' {
        # Quarto searches the cell's whole text for the marker (base.ts:356-361), so the
        # ` ```{shortcodes=false} ` line standing inside the markdown cell that holds this
        # ` ````markdown ` block makes Quarto skip that cell for the include scan, and the include
        # inside it is never expanded. With
        # `_bind.qmd` unexpanded, `oc` is no known alias, so `_use.qmd`'s `oc$set(error = TRUE)`
        # is no chunk-error setting — nothing is reported.
        $dir = Join-Path $TestDrive 'marker-in-cell'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '````markdown'
            '```{shortcodes=false}'
            '{{< include _bind.qmd >}}'
            '```'
            '````'
            ''
            '{{< include _use.qmd >}}'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_bind.qmd'), (@(
            '```{r b}'
            'oc <- knitr::opts_chunk'
            '```'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_use.qmd'), (@(
            '```{r u}'
            'oc$set(error = TRUE)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'marker-in-cell.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the document'
        @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile) |
            Should -BeNullOrEmpty -Because 'the whole markdown cell is skipped, so _bind.qmd never expands and _use.qmd''s oc is no opts_chunk alias'
    }

    It 'splices an include in an ordinary markdown cell that holds no such marker' {
        # The same document without the marker: a plain ` ```markdown ` block is not a cell of its
        # own — it toggles the code state inside the surrounding markdown cell — so that cell keeps
        # its include, `oc` is bound, and `_use.qmd`'s `oc$set(error = TRUE)` is the opt-out that
        # must be reported.
        $dir = Join-Path $TestDrive 'ordinary-markdown-cell'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '````markdown'
            'some prose text'
            '{{< include _bind.qmd >}}'
            '````'
            ''
            '{{< include _use.qmd >}}'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_bind.qmd'), (@(
            '```{r b}'
            'oc <- knitr::opts_chunk'
            '```'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_use.qmd'), (@(
            '```{r u}'
            'oc$set(error = TRUE)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'ordinary-markdown.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the document'
        $discarded = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.keeps_halt -ne 'TRUE' } | ForEach-Object { "$($_.file):$($_.line)" })
        $discarded | Should -Be @('_use.qmd:2')
    }

    It 'keeps a markdown region open past a longer fence, so its include is not spliced' {
        # A region opened with three backticks closes only on three, not on the four that sit inside
        # it: quarto_cell_of closes a fence only on a run equal to the one it opened with, matching
        # breakQuartoMd, which closes a fence only on a run === inCode (quarto-cli 1.11.9,
        # break-quarto-md.ts:222-223). The four-backtick line here stands inside the ``` region and
        # the `{{< include _bind.qmd >}}` follows it within that region; the region's markdown cell
        # also names ` ```{shortcodes = false} ` on its first line, so Quarto skips the whole cell for
        # the include scan — _bind never expands, `oc` binds no alias, and the `_use.qmd` set below is
        # no chunk error. A reader that closed a fence on any run at least as long (`closed >= fence`
        # in place of `closed == fence` in quarto_cell_of) closes the region at the ```` line, splices
        # _bind, and would report `_use.qmd:2`; that is one mutation this test pins out. A reader that
        # opens a code cell on any bare run of backticks (cutting `non_cell_open_regex` to a run with
        # no `{lang}` tag) reports `_use.qmd:2` on this document too, so the fixture is red under that
        # second mutation as well.
        $dir = Join-Path $TestDrive 'region-longer-fence'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            'Prose naming the marker ```{shortcodes = false} inline.'
            ''
            '```'
            '````'
            '{{< include _bind.qmd >}}'
            '```'
            ''
            '{{< include _use.qmd >}}'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_bind.qmd'), (@(
            '```{r b}'
            'oc <- knitr::opts_chunk'
            '```'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_use.qmd'), (@(
            '```{r u}'
            'oc$set(error = TRUE)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'region-longer-fence.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the document'
        @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile) |
            Should -BeNullOrEmpty -Because 'the include stays inside the longer-fenced region, so _bind never binds oc and the set below is no chunk error'
    }

    It 'keeps a code cell open past a longer fence, so its include is not spliced' {
        # A `{lang}` code cell opens on the ```{shortcodes=false} fence and closes only on a bare
        # fence of the same run; the longer ```` line inside it is not the close. The cell carries the
        # shortcodes=false marker, so its include is skipped and _bind never expands. With the close
        # at `>=` (in quarto_cell_of) the four-backtick line closes the cell early, the include
        # becomes a top-level directive that splices _bind, and a later region splices _use —
        # reporting `_use.qmd:2`. This test pins the run-length close that keeps it green.
        $dir = Join-Path $TestDrive 'code-cell-longer-fence'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '```{shortcodes=false}'
            '````'
            '{{< include _bind.qmd >}}'
            '```'
            ''
            '{{< include _use.qmd >}}'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_bind.qmd'), (@(
            '```{r b}'
            'oc <- knitr::opts_chunk'
            '```'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_use.qmd'), (@(
            '```{r u}'
            'oc$set(error = TRUE)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'code-cell-longer-fence.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the document'
        @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile) |
            Should -BeNullOrEmpty -Because 'the code cell stays open past the longer fence, its include skipped, so _bind never binds oc and the set below is no chunk error'
    }

    It 'reads a bare four-backtick line as a region, not a code cell' {
        # A bare ` ```` ` line with no `{lang}` is a plain region fence, not a code cell: only a
        # `{lang}` fence opens a code cell (non_cell_open_regex). Here a four-backtick block holds the
        # include, but the whole surrounding markdown cell — the region and the marker-naming prose
        # before it — is one cell whose text names shortcodes=false, so the include is skipped, _bind
        # never binds oc, and the _use set below is no chunk error. A reader that opened a code cell
        # of its own on any backtick fence (cutting non_cell_open_regex to a bare run of backticks)
        # opens a cell at the opening ```` whose cell holds no marker, so it splices _bind and reports
        # `_use.qmd:2`; that is the mutation this test pins. Closing a fence on a longer run
        # (`closed >= fence`) leaves it green, since the block holds no longer fence.
        $dir = Join-Path $TestDrive 'bare-four-tick-region'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            'Prose naming the marker ```{shortcodes = false} inline.'
            ''
            '````'
            '{{< include _bind.qmd >}}'
            '````'
            ''
            '{{< include _use.qmd >}}'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_bind.qmd'), (@(
            '```{r b}'
            'oc <- knitr::opts_chunk'
            '```'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_use.qmd'), (@(
            '```{r u}'
            'oc$set(error = TRUE)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'bare-four-tick-region.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the document'
        @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile) |
            Should -BeNullOrEmpty -Because 'the bare four-backtick line is a region, its include skipped with the marker cell, so _bind never binds oc and the set below is no chunk error'
    }

    It 'flags a chunk that replaces the error output hook, at the line it stands on' {
        # Code gets past the render guard in two ways: it puts knitr's default `error` output hook
        # back, or it hands knitr a replacement `evaluate` function that drops the error result before
        # the hook is applied — measured: an evaluator that keeps the error result still halts at the
        # guard, one that drops the result typesets. The gate flags each write to `error` or `evaluate`
        # it can read on the hooks table or a name bound to it, on an abbreviated `$` name or a numeric
        # position pinned to a method, through the alias and qualified routes it follows for
        # opts_chunk, and through `do.call` or `rlang::exec` whether the argument is a literal
        # `list(...)`, a bare hook table, or a name bound to one; it also flags a `$delete` naming
        # either key as a hook write, though neither deletion is a way past (with the `error` hook gone
        # the next error still halts, and with `evaluate` gone the render stops on `could not find
        # function "evaluate"`), and a `$append(error = ...)` or `$append(<hook table>)`, which merges
        # into the slot so a function hook becomes a list that can
        # no longer be applied. What the gate cannot read is a hook
        # write behind `eval(parse(...))` or an untraceable alias: that route removes the guard and is
        # caught nowhere, so the gate flags every hook write it can read. Each flagged route carries a
        # negative — merge (it returns a merged list without reassigning the hook store, so the guard's
        # hook stands), a write to another hook, the report's own render helper, a delete
        # of other hooks, a `do.call`/`exec` naming another hook — that must not fire.
        $dir = Join-Path $TestDrive 'hook-removal-forms'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '```{r Set-error}'
            'knitr::knit_hooks$set(error = function(x, options) x)'
            '```'
            ''
            '```{r Alias-set}'
            'kh <- knitr::knit_hooks'
            'kh$set(error = "x")'
            '```'
            ''
            '```{r List-set}'
            'knitr::knit_hooks$set(list(error = "x", dpi = 300))'
            '```'
            ''
            '```{r Reinstates}'
            'knitr::knit_hooks$set(knitr::hooks_markdown())'
            '```'
            ''
            '```{r Restore}'
            'knitr::knit_hooks$restore()'
            '```'
            ''
            '```{r Render-markdown}'
            'knitr::render_markdown()'
            '```'
            ''
            '```{r Delete-error}'
            'knitr::knit_hooks$delete("error")'
            '```'
            ''
            '```{r Delete-vector}'
            'knitr::knit_hooks$delete(c("plot", "error"))'
            '```'
            ''
            '```{r Do-call-delete}'
            'do.call(knitr::knit_hooks$delete, list("error"))'
            '```'
            ''
            '```{r Exec-delete}'
            'rlang::exec(knitr::knit_hooks$delete, "error")'
            '```'
            ''
            '```{r Do-call-set}'
            'do.call(knitr::knit_hooks$set, list(error = "x"))'
            '```'
            ''
            '```{r Do-call-restore}'
            'do.call(knitr::knit_hooks$restore, list())'
            '```'
            ''
            '```{r Exec-set-single-list}'
            'rlang::exec(knitr::knit_hooks$set, list(error = function(x, options) x))'
            '```'
            ''
            '```{r Exec-restore-bare-head}'
            'exec(knitr::knit_hooks$restore)'
            '```'
            ''
            '```{r Bare-receiver-set}'
            'knit_hooks$set(error = "x")'
            '```'
            ''
            '```{r Chunk-option}'
            'knitr::opts_chunk$set(error = TRUE)'
            '```'
            ''
            '```{r Merge-store-unchanged}'
            'knitr::knit_hooks$merge(list(error = "x"))'
            '```'
            ''
            '```{r Legit-chunk-hook}'
            'knitr::knit_hooks$set(chunk = function(x, options) x)'
            '```'
            ''
            '```{r Report-render-helper}'
            'render_outlier_section(framing, labels)'
            '```'
            ''
            '```{r Delete-other}'
            'knitr::knit_hooks$delete(c("plot", "source"))'
            '```'
            ''
            '```{r Do-call-set-bare-table}'
            'do.call(knitr::knit_hooks$set, knitr::hooks_markdown())'
            '```'
            ''
            '```{r Do-call-set-list-bare-table}'
            'do.call(knitr::knit_hooks$set, list(knitr::hooks_markdown()))'
            '```'
            ''
            '```{r Exec-set-bare-table}'
            'rlang::exec(knitr::knit_hooks$set, knitr::hooks_markdown())'
            '```'
            ''
            '```{r Exec-set-splat}'
            'rlang::exec(knitr::knit_hooks$set, !!!knitr::hooks_markdown())'
            '```'
            ''
            '```{r Do-call-set-symbol}'
            'tbl <- knitr::hooks_markdown()'
            'do.call(knitr::knit_hooks$set, tbl)'
            '```'
            ''
            '```{r Neg-do-call-list-chunk}'
            'do.call(knitr::knit_hooks$set, list(chunk = function(x, options) x))'
            '```'
            ''
            '```{r Neg-exec-chunk}'
            'rlang::exec(knitr::knit_hooks$set, chunk = function(x, options) x)'
            '```'
            ''
            '```{r Direct-set-symbol}'
            'knitr::knit_hooks$set(tbl)'
            '```'
            ''
            '```{r Do-call-set-list-symbol}'
            'do.call(knitr::knit_hooks$set, list(tbl))'
            '```'
            ''
            '```{r Neg-set-chunk-symbol}'
            'knitr::knit_hooks$set(chunk = tbl)'
            '```'
            ''
            '```{r Bare-render}'
            'render_markdown()'
            '```'
            ''
            '```{r Alias-render}'
            'r <- knitr::render_markdown'
            'r()'
            '```'
            ''
            '```{r Do-call-render}'
            'do.call(knitr::render_html, list())'
            '```'
            ''
            '```{r Exec-render}'
            'rlang::exec(knitr::render_jekyll)'
            '```'
            ''
            '```{r String-render}'
            'do.call("render_markdown", list())'
            '```'
            ''
            '```{r Pmatch-set-args}'
            'do.call(knitr::knit_hooks$set, arg = list(error = function(x, options) x))'
            '```'
            ''
            '```{r Neg-string-helper}'
            'do.call("render_outlier_section", list(framing))'
            '```'
            ''
            '```{r Triple-colon-render}'
            'knitr:::render_markdown()'
            '```'
            ''
            '```{r Bound-set-method}'
            's <- knitr::knit_hooks$set'
            's(error = function(x, options) x)'
            '```'
            ''
            '```{r Bound-restore-method}'
            'rs <- knit_hooks$restore'
            'rs()'
            '```'
            ''
            '```{r Neg-bound-set-chunk}'
            's2 <- knitr::knit_hooks$set'
            's2(chunk = function(x, options) x)'
            '```'
            ''
            '```{r Base-do-call-set}'
            'base::do.call(knitr::knit_hooks$set, list(error = function(x, options) x))'
            '```'
            ''
            '```{r Base-do-call-restore}'
            'base::do.call(knitr::knit_hooks$restore, list())'
            '```'
            ''
            '```{r Exec-string-render}'
            'rlang::exec("render_markdown")'
            '```'
            ''
            '```{r Bound-delete-method}'
            'd <- knitr::knit_hooks$delete'
            'd("error")'
            '```'
            ''
            '```{r Direct-append-error}'
            'knitr::knit_hooks$append(error = function(x, options) x)'
            '```'
            ''
            '```{r Alias-append-error}'
            'a <- knitr::knit_hooks$append'
            'a(error = function(x, options) x)'
            '```'
            ''
            '```{r Do-call-append-error}'
            'do.call(knitr::knit_hooks$append, list(error = function(x, options) x))'
            '```'
            ''
            '```{r Exec-append-error}'
            'rlang::exec(knit_hooks$append, error = function(x, options) x)'
            '```'
            ''
            '```{r Neg-append-chunk}'
            'knitr::knit_hooks$append(chunk = function(x, options) x)'
            '```'
            ''
            '```{r Two-set-names-one-chunk}'
            'sa <- knitr::knit_hooks$set'
            'sb <- knitr::knit_hooks$set'
            'sa(error = function(x, options) x)'
            '```'
            ''
            '```{r Append-symbol}'
            'knitr::knit_hooks$append(tbl)'
            '```'
            ''
            '```{r Base-do-call-set-option}'
            'base::do.call(knitr::opts_chunk$set, list(error = TRUE))'
            '```'
            ''
            '```{r Base3-do-call-set-option}'
            'base:::do.call(knitr::opts_chunk$set, list(error = TRUE))'
            '```'
            ''
            '```{r Base3-do-call-set-hook}'
            'base:::do.call(knitr::knit_hooks$set, list(error = function(x, options) x))'
            '```'
            ''
            '```{r Bound-opts-set}'
            'oc <- knitr::opts_chunk$set'
            'oc(error = TRUE)'
            '```'
            ''
            '```{r Neg-bound-opts-dpi}'
            'ocd <- knitr::opts_chunk$set'
            'ocd(dpi = 300)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'hook-removal.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the document'
        $hookRows = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.kind -eq 'knit-hooks' } | ForEach-Object { "$($_.file):$($_.line)" })
        $hookRows | Should -Be @(
            'Doc.qmd:2',   # set(error = ...)
            'Doc.qmd:7',   # kh$set(error = ...) through an alias
            'Doc.qmd:11',  # set(list(error = ...))
            'Doc.qmd:15',  # set(hooks_markdown()) reinstalls the default error hook
            'Doc.qmd:19',  # restore() resets every hook, the guard among them
            'Doc.qmd:23',  # knitr::render_markdown() reinstalls the whole default set
            'Doc.qmd:27',  # delete("error") — a hook write
            'Doc.qmd:31',  # delete(c("plot", "error")) names error among a vector of keys
            'Doc.qmd:35',  # do.call(delete, list("error"))
            'Doc.qmd:39',  # rlang::exec(delete, "error")
            'Doc.qmd:43',  # do.call(set, list(error = ...))
            'Doc.qmd:47',  # do.call(restore, list())
            'Doc.qmd:51',  # rlang::exec(set, list(error = ...)) unwraps and installs
            'Doc.qmd:55',  # exec(restore) reached through a bare exec head
            'Doc.qmd:59',  # knit_hooks$set(error = ...) on a bare receiver
            'Doc.qmd:83',  # do.call(set, hooks_markdown()) splices a bare hook table into set
            'Doc.qmd:87',  # do.call(set, list(hooks_markdown())) a lone unnamed table element
            'Doc.qmd:91',  # exec(set, hooks_markdown()) a bare hook table positional
            'Doc.qmd:95',  # exec(set, !!!hooks_markdown()) the !!! splat is one unnamed argument
            'Doc.qmd:100',  # do.call(set, tbl) a name bound to a hook table, unreadable as a list
            'Doc.qmd:112',  # knit_hooks$set(tbl) a name bound to a hook table handed straight to set
            'Doc.qmd:116',   # do.call(set, list(tbl)) the same name as a lone element of list(...)
            'Doc.qmd:124',  # render_markdown() called bare by its export name
            'Doc.qmd:129',  # r() where r is bound to knitr::render_markdown
            'Doc.qmd:133',  # do.call(knitr::render_html, list()) a render handed to do.call
            'Doc.qmd:137',  # rlang::exec(knitr::render_jekyll) a render reached through exec
            'Doc.qmd:141',  # do.call("render_markdown", list()) the render named as a string
            'Doc.qmd:145',   # do.call(set, arg = list(error = ...)) a partly matched `args` argument
            'Doc.qmd:153',   # knitr:::render_markdown() the `:::` half of the render rule
            'Doc.qmd:158',   # s(error = ...) where s is bound to knitr::knit_hooks$set
            'Doc.qmd:163',   # rs() where rs is bound to knit_hooks$restore
            'Doc.qmd:172',   # base::do.call(knit_hooks$set, list(error = ...)) a qualified do.call
            'Doc.qmd:176',   # base::do.call(knit_hooks$restore, list()) a qualified do.call
            'Doc.qmd:180',   # rlang::exec("render_markdown") the render named as a string to exec
            'Doc.qmd:185',   # d("error") where d is bound to knitr::knit_hooks$delete
            'Doc.qmd:189',   # append(error = ...) turns the function hook into a list that can no longer be applied
            'Doc.qmd:194',   # a(error = ...) where a is bound to knitr::knit_hooks$append
            'Doc.qmd:198',   # do.call(append, list(error = ...)) an append reached through do.call
            'Doc.qmd:202',   # rlang::exec(knit_hooks$append, error = ...) an append reached through exec
            'Doc.qmd:212',   # sa(error = ...) a name bound to set in the same chunk as a second such name
            'Doc.qmd:216',   # append(tbl) a name bound to a hook table handed straight to append
            'Doc.qmd:228'    # base:::do.call(knit_hooks$set, list(error = ...)) a triple-colon do.call
        ) -Because 'each route that reinstalls or removes the error hook is flagged, and each negative that leaves it is not: the string-named report helper do.call("render_outlier_section", ...) stays unflagged, as does a name bound to the set method called with a chunk (never an error), or a second name bound to the set method in a chunk where the first name is the one called'
        $chunkRows = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.kind -eq 'chunk-option' } | ForEach-Object { "$($_.file):$($_.line)" })
        $chunkRows | Should -Be @('Doc.qmd:63', 'Doc.qmd:220', 'Doc.qmd:224', 'Doc.qmd:233') -Because 'the chunk-option `error` set directly, through `base::do.call` or `base:::do.call`, or through a name bound to opts_chunk$set is read as a chunk-option setting, not a hook removal'
    }

    It 'flags the hook write reached by [[, a parenthesized head, with(), or a chained binding' {
        # Further routes write the error hook without a plain `knit_hooks$set`: the `[[` index R reads
        # as `$` (`knit_hooks[["set"]]`), whether called at once or bound to a name and called from it
        # (`s <- knitr::knit_hooks[["set"]]; s(error = ...)`), a call head wrapped in parentheses
        # (`(knit_hooks$set)(...)`, R parses `(x)` as a call to `(`), `with()` over the hook table
        # (which binds the table as the enclosing environment, so a bare `set` in its body is the
        # table's method), and a chained binding `a <- b <- knit_hooks` (R parses it as
        # `a <- (b <- knit_hooks)`, an assignment whose value is the table, so both names bind to it).
        # Each is a way past the guard and must be flagged; the same route writing another hook
        # (`c$set(chunk = ...)`, `with(knit_hooks, set(chunk = ...))`) leaves the guard and is not
        # flagged, and neither is a method bound through a computed index (`m <- kh[[idx]]`) whose
        # name the reader cannot resolve. A hook table bound as a function default, and a later
        # `a <- b` copying an alias, are routes the reader header names as uncaught and so are absent here.
        $dir = Join-Path $TestDrive 'hook-reader-extra-forms'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '```{r Index-set}'
            'knitr::knit_hooks[["set"]](error = function(x, options) x)'
            '```'
            ''
            '```{r Index-restore}'
            'knitr::knit_hooks[["restore"]]()'
            '```'
            ''
            '```{r Paren-head}'
            '(knitr::knit_hooks$set)(error = function(x, options) x)'
            '```'
            ''
            '```{r With-set}'
            'with(knitr::knit_hooks, set(error = function(x, options) x))'
            '```'
            ''
            '```{r With-delete}'
            'with(knitr::knit_hooks, delete("error"))'
            '```'
            ''
            '```{r Chained-binding}'
            'a <- b <- knitr::knit_hooks'
            'a$set(error = function(x, options) x)'
            '```'
            ''
            '```{r Neg-chained-chunk}'
            'c <- d <- knitr::knit_hooks'
            'c$set(chunk = function(x, options) x)'
            '```'
            ''
            '```{r Neg-with-chunk}'
            'with(knitr::knit_hooks, set(chunk = function(x, options) x))'
            '```'
            ''
            '```{r Index-bound-set-method}'
            's <- knitr::knit_hooks[["set"]]'
            's(error = function(x, options) x)'
            '```'
            ''
            '```{r Neg-index-computed}'
            'kh <- knitr::knit_hooks'
            'idx <- "set"'
            'm <- kh[[idx]]'
            'm(error = function(x, options) x)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'extra-forms.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the document'
        $hookRows = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.kind -eq 'knit-hooks' } | ForEach-Object { "$($_.file):$($_.line)" })
        $hookRows | Should -Be @(
            'Doc.qmd:2',   # knit_hooks[["set"]](error = ...) the [[ index read as $
            'Doc.qmd:6',   # knit_hooks[["restore"]]() the [[ index on restore, which resets every hook
            'Doc.qmd:10',  # (knit_hooks$set)(error = ...) a call head wrapped in parentheses
            'Doc.qmd:14',  # with(knit_hooks, set(error = ...)) a method reached through with's data argument
            'Doc.qmd:18',  # with(knit_hooks, delete("error")) a delete naming error, reached through with
            'Doc.qmd:23',  # a$set(error = ...) where a and b are both bound by a <- b <- knit_hooks
            'Doc.qmd:37'   # s(error = ...) where s is bound to knitr::knit_hooks[["set"]] through the [[ index
        ) -Because 'each [[ / parenthesized / with / chained-binding route that reinstalls or removes the error hook is flagged, including a method bound to a name through a literal-string [[ index; the same route writing another hook (c$set(chunk = ...), with(knit_hooks, set(chunk = ...))) or a method bound through a computed index the reader cannot resolve (m <- kh[[idx]]) leaves the guard and is not flagged'
    }

    It 'reads a delete whose keys vector is reached through a qualified head, without crashing' {
        # `knit_hooks$delete(base::c("error"))` reaches the same removal the bare `c(...)` does. The
        # reader names a keys call's container from its head: a bare name directly, and a `::`-
        # qualified head through the qualification's operand — a `::` call read whole as a name
        # gives a three-element character vector no `&&` can decide, and R aborts that coercion
        # naming no file, which is why the head is reduced to one name first. The removal is
        # flagged where it stands, while a base-qualified vector naming only other hooks is not a
        # finding.
        $dir = Join-Path $TestDrive 'qualified-delete'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '```{r Qualified-delete}'
            'knitr::knit_hooks$delete(base::c("plot", "error"))'
            '```'
            ''
            '```{r Neg-qualified-delete-other}'
            'knitr::knit_hooks$delete(base::c("plot", "source"))'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'qualified-delete.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'a base-qualified c(...) keys vector must not crash the reader'
        $hookRows = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.kind -eq 'knit-hooks' } | ForEach-Object { "$($_.file):$($_.line)" })
        $hookRows | Should -Be @('Doc.qmd:2') -Because 'a delete whose base-qualified c names error is the removal; the same base-qualified vector naming only other hooks is not'
    }

    It 'reads opts_chunk$restore as a chunk-option setting that discards the halt' {
        # knitr 1.52's opts_chunk exposes restore beside set; opts_chunk$restore() resets the stored
        # options to knitr's defaults, which puts error back to TRUE — the same halt-discarding
        # outcome as opts_chunk$set(error = TRUE), so it must be flagged as a chunk-option opt-out
        # reached bare, through a table alias, through a name bound to the restore method, and through
        # do.call and rlang::exec. merge() changes no stored option, and lock() changes none of its
        # own — on knitr 1.52 a locked store warns and still applies later changes, so it hides
        # nothing from the reader — and neither is a finding; a chunk that sets error to FALSE keeps
        # the halt and is not a
        # discard either. delete("error") and append(error = ...) break the render rather than opting
        # out, and are left to the render failure, not a row.
        $dir = Join-Path $TestDrive 'opts-restore-forms'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '```{r Bare-restore}'
            'knitr::opts_chunk$restore()'
            '```'
            ''
            '```{r Alias-table-restore}'
            't <- knitr::opts_chunk'
            't$restore()'
            '```'
            ''
            '```{r Bound-restore-method}'
            'r <- knitr::opts_chunk$restore'
            'r()'
            '```'
            ''
            '```{r Do-call-restore}'
            'do.call(knitr::opts_chunk$restore, list())'
            '```'
            ''
            '```{r Exec-restore}'
            'rlang::exec(knitr::opts_chunk$restore)'
            '```'
            ''
            '```{r Neg-merge}'
            'knitr::opts_chunk$merge(list(error = TRUE))'
            '```'
            ''
            '```{r Neg-keep-halt}'
            'knitr::opts_chunk$set(error = FALSE)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'opts-restore.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the document'
        $discarded = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.kind -eq 'chunk-option' -and $_.keeps_halt -ne 'TRUE' } |
            ForEach-Object { "$($_.file):$($_.line)" })
        $discarded | Should -Be @(
            'Doc.qmd:2',   # knitr::opts_chunk$restore() reached qualified
            'Doc.qmd:7',   # t$restore() through a name bound to the table
            'Doc.qmd:12',  # r() where r is bound to opts_chunk$restore
            'Doc.qmd:16',  # do.call(opts_chunk$restore, list()) a restore handed to do.call
            'Doc.qmd:20'   # rlang::exec(opts_chunk$restore) a restore handed to exec
        ) -Because 'opts_chunk$restore resets error to TRUE, the same discard as set(error = TRUE), on every route set is reached; merge changes no stored option and a chunk that sets error to FALSE keeps the halt, so neither is a discard'
    }

    It 'flags a hook removal in a shared helper .R file, not only in a chunk' {
        # A setup chunk source()s a shared helper .R, whose code runs in the render exactly as chunk
        # code does, so a hook replaced there defeats the guard as surely as in a chunk. The gate reads
        # every .R in the tree directly, so it catches the helper's write by reading that file itself —
        # it does not follow the source() call.
        $dir = Join-Path $TestDrive 'hook-in-helper'
        New-Item -ItemType Directory -Path (Join-Path $dir 'common') -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '```{r Load}'
            'source("common/_helper.R")'
            '```'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir 'common' '_helper.R'), (@(
            'knitr::knit_hooks$set(error = function(x, options) x)'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'hook-in-helper.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the helper'
        @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.kind -eq 'knit-hooks' } | ForEach-Object { "$($_.file):$($_.line)" }) |
            Should -Be @('common/_helper.R:1') -Because 'the shared helper .R file the gate reads directly carries the hook write'
    }

    It 'flags a chunk-error setting in a shared common/ helper that reaches every report' {
        # A shared helper sourced at run time carries an opts_chunk$set that reaches each report's
        # later chunks, exactly as one written in a chunk does. The gate reads every .R in the tree
        # directly, so it catches the helper's setting by reading that file itself; it does not follow
        # the source() call. A scan rooted at one report directory — the scope the per-report gate
        # uses — leaves this sibling out, so the whole-tree root is what reaches it.
        $dir = Join-Path $TestDrive 'opts-in-helper'
        New-Item -ItemType Directory -Path (Join-Path $dir 'common') -Force | Out-Null
        New-Item -ItemType Directory -Path (Join-Path $dir 'subreport') -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'subreport' 'Body.qmd'), (@(
            '```{r Keep}'
            'knitr::opts_chunk$set(error = FALSE)'
            '```'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir 'common' '_opts.R'), (@(
            'knitr::opts_chunk$set(error = TRUE)'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'opts-in-helper.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the shared helper'
        @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.kind -eq 'chunk-option' -and $_.keeps_halt -ne 'TRUE' } |
            ForEach-Object { "$($_.file):$($_.line)" }) |
            Should -Be @('common/_opts.R:1') -Because 'the shared helper .R file the gate reads directly carries the chunk-option setting that discards the halt'
        # The same helper stands outside a scan rooted at the report directory: the sibling common/ is
        # not under it. The clean report is read (its error = FALSE keeps the halt and is no finding),
        # so this empty result is the scan's scope, not a reader that did not run.
        $reportOnly = Join-Path $TestDrive 'opts-in-helper-report-only.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') (Join-Path $dir 'subreport') $reportOnly
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the report directory'
        @(Import-Csv -Delimiter "`t" -LiteralPath $reportOnly |
            Where-Object { $_.kind -eq 'chunk-option' -and $_.keeps_halt -ne 'TRUE' }) |
            Should -BeNullOrEmpty -Because 'a scan rooted at one report directory never reaches the sibling common/ helper, so the gate must run over the whole reports tree'
    }

    It 'does not flag the guard file that installs the error hook' {
        # error-halt-guard.R installs the guard with knit_hooks$set(error = ...); it is the file
        # the gate exempts by path, the legitimate installer. Every other write is flagged. The
        # control file stands in the same `common/` directory with the same hook write, and must
        # be flagged: that proves the gate read the guard file's own directory, so its empty result
        # is the exemption at work, not a file the reader never reached.
        $dir = Join-Path $TestDrive 'guard-exempt'
        New-Item -ItemType Directory -Path (Join-Path $dir 'common') -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '```{r Guard}'
            'source("common/error-halt-guard.R")'
            'register_render_halt_guard()'
            '```'
            ''
        ) -join "`n"))
        $install = @(
            'register_render_halt_guard <- function() {'
            '  knitr::knit_hooks$set(error = function(x, options) {'
            '    rlang::abort("render halt guard")'
            '  })'
            '}'
            ''
        )
        [System.IO.File]::WriteAllText((Join-Path $dir 'common' 'error-halt-guard.R'), ($install -join "`n"))
        # Same hook write, a name the gate does not exempt: the positive control.
        [System.IO.File]::WriteAllText((Join-Path $dir 'common' '_control.R'), ($install -join "`n"))
        $setsFile = Join-Path $TestDrive 'guard-exempt.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the guard'
        $rows = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile)
        ($rows | Where-Object { $_.kind -eq 'knit-hooks' } | ForEach-Object { "$($_.file):$($_.line)" }) |
            Should -Be @('common/_control.R:1') -Because 'the identical write at a non-exempt path is flagged, so the reader did reach this directory'
        @($rows | Where-Object { $_.file -eq 'common/error-halt-guard.R' }) |
            Should -BeNullOrEmpty -Because 'the file that installs the guard is exempt, so its own write is no finding'
    }

    It 'runs the reader over the real reports tree for both kinds, exempting the guard and skipping the tests' {
        # The gate must be pointed at the whole reports/ tree, not one report's directory, so a hook
        # write or a chunk-option setting in a shared helper or any of the five reports is caught, and
        # reports/tests/ — which holds testthat fixtures that touch knitr's hook store (a guard's
        # restore, a hook set) — must be excluded. Sentinels pin both directions for both kinds: one
        # the scan must find (the tree was read in full, so the negatives cannot pass on an empty
        # scan), and one under tests/ it must not (removing the directory skip would fail here, not
        # pass unnoticed). The guard file common/error-halt-guard.R is exempt by path, and no report
        # code carries a hook write or a chunk-option that discards the halt. The reader runs over the
        # git-tracked files of the working tree, copied under the test drive — not over HEAD. A gate
        # that read HEAD would let an uncommitted hook write or `opts_chunk$set(error = TRUE)` in the
        # Validation Report, the Partner Certificate, the Patient Data Report, or common/ pass a local
        # run before the commit, exactly the case a per-report Describe already reads from the working
        # tree; the whole-tree gate must read the same state the developer sees. Tracked files are the
        # ones copied, so the ignored rendered output of a maintainer's machine — `_output/`, Quarto
        # caches — is not dragged into the test drive, and a tracked file that is deleted in the
        # working tree is skipped rather than failing the copy. The sentinels are written into the
        # copy, and the reports the gate checks are never changed by the test that checks them.
        $extractRoot = Join-Path $TestDrive 'real-reports-copy'
        foreach ($rel in @(git -C $repoRoot ls-files -- 'reports')) {
            $source = Join-Path $repoRoot $rel
            if (-not (Test-Path -LiteralPath $source -PathType Leaf)) { continue }
            $target = Join-Path $extractRoot $rel
            New-Item -ItemType Directory -Force -Path (Split-Path -Parent $target) | Out-Null
            Copy-Item -LiteralPath $source -Destination $target -Force
        }
        $reportsRoot = Join-Path $extractRoot 'reports'
        $hookWrite = 'knitr::knit_hooks$set(error = function(x, options) x)'
        $sentinel = Join-Path $reportsRoot 'common' '_gate-scan-sentinel.R'
        $testsSentinel = Join-Path $reportsRoot 'tests' '_gate-scan-excluded.R'
        [System.IO.File]::WriteAllText($sentinel, ($hookWrite + "`n"))
        [System.IO.File]::WriteAllText($testsSentinel, ($hookWrite + "`n"))
        # A chunk-option sentinel in the shared common/ directory: the hook sentinel alone would not
        # prove the chunk-option scan reaches common/, which is a separate finding the gate reports.
        $optsSentinel = Join-Path $reportsRoot 'common' '_gate-scan-opts-sentinel.R'
        [System.IO.File]::WriteAllText($optsSentinel, ('knitr::opts_chunk$set(error = TRUE)' + "`n"))
        $setsFile = Join-Path $TestDrive 'real-reports-sets.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $reportsRoot $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the copied reports tree'
        $all = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile)
        @($all | Where-Object { $_.file -eq 'common/_gate-scan-sentinel.R' -and $_.kind -eq 'knit-hooks' }) |
            Should -Not -BeNullOrEmpty -Because 'a hook write in the copied tree is found, so the scan read the whole tree'
        @($all | Where-Object { $_.file -eq 'common/_gate-scan-opts-sentinel.R' -and $_.kind -eq 'chunk-option' -and $_.keeps_halt -ne 'TRUE' }) |
            Should -Not -BeNullOrEmpty -Because 'a chunk-option setting in the shared common/ directory is found, so the chunk-option scan reaches common/'
        @($all | Where-Object { $_.file -eq 'tests/_gate-scan-excluded.R' }) |
            Should -BeNullOrEmpty -Because 'a hook write under reports/tests/ is excluded, so dropping the directory skip fails here rather than passing unnoticed'
        $hookRows = @($all | Where-Object { $_.kind -eq 'knit-hooks' } | Where-Object { $_.file -ne 'common/_gate-scan-sentinel.R' })
        @($hookRows | Where-Object { $_.file -eq 'common/error-halt-guard.R' }) |
            Should -BeNullOrEmpty -Because 'the real guard file is exempt by path, so its install of the hook is no finding'
        $hookRows | Should -BeNullOrEmpty -Because 'no rendered report removes or reinstalls the error hook'
        @($all | Where-Object { $_.kind -eq 'chunk-option' -and $_.keeps_halt -ne 'TRUE' } |
            Where-Object { $_.file -ne 'common/_gate-scan-opts-sentinel.R' }) |
            Should -BeNullOrEmpty -Because 'no rendered report or shared helper sets a chunk error that is not false'
    }

    It 'reads a reports tree that stands under a directory named tests' {
        # The reports/tests/ exclusion is relative to the reports root, so a checkout merely nested under
        # a directory named `tests` is read in full. The reports root here is `<...>/tests/reports`; a
        # raw `tests/` path match would skip every source and report nothing.
        $root = Join-Path $TestDrive 'nested-tests'
        $reportsRoot = Join-Path $root 'tests' 'reports'
        New-Item -ItemType Directory -Force -Path $reportsRoot | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $reportsRoot 'Doc.qmd'), (@(
            '```{r Set-error}'
            'knitr::knit_hooks$set(error = function(x, options) x)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'nested-tests.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $reportsRoot $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the tree under a parent named tests'
        @((Import-Csv -Delimiter "`t" -LiteralPath $setsFile) |
            Where-Object { $_.file -eq 'Doc.qmd' -and $_.kind -eq 'knit-hooks' }) |
            Should -Not -BeNullOrEmpty -Because 'a report under a parent named tests is read, not skipped'
    }

    It 'exempts the guard file when the reports directory is given as a relative path' {
        # The guard-file exemption compares a source's path relative to the reports root; a relative
        # reports directory given at the call site must be normalized to that same root, or the guard
        # file's own install is reported. The reports root here is passed to the reader as a path
        # relative to the working directory, exactly as `Rscript … scripts/Get-ReportChunkErrorSets.R
        # reports <out>` does from the repository root. The guard is exempt; the control's identical
        # write is flagged, so the reader reached the directory and the empty guard result is the
        # exemption at work.
        $base = Join-Path $TestDrive 'rel-path'
        $reportsRoot = Join-Path $base 'reports'
        New-Item -ItemType Directory -Force -Path (Join-Path $reportsRoot 'common') | Out-Null
        $install = @(
            'register_render_halt_guard <- function() {'
            '  knitr::knit_hooks$set(error = function(x, options) rlang::abort("render halt guard"))'
            '}'
            ''
        )
        [System.IO.File]::WriteAllText((Join-Path $reportsRoot 'common' 'error-halt-guard.R'), ($install -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $reportsRoot 'common' '_control.R'), ($install -join "`n"))
        $setsFile = Join-Path $TestDrive 'rel-path.tsv'
        $relativeReports = [System.IO.Path]::GetRelativePath((Get-Location).Path, $reportsRoot)
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $relativeReports $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run on a relative reports path'
        $rows = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile)
        $flagged = @($rows | Where-Object { $_.kind -eq 'knit-hooks' } | ForEach-Object { $_.file })
        $flagged | Should -Contain 'common/_control.R' -Because 'the control write is flagged, so the relative tree was read at its real path'
        @($rows | Where-Object { $_.file -eq 'common/error-halt-guard.R' }) |
            Should -BeNullOrEmpty -Because 'the guard file is exempt by path even when the reports directory is given relatively'
    }

    It 'reads a tests folder that stands inside a report' {
        # The reports/tests/ exclusion is only the top-level directory directly under the reports root.
        # A `tests/` that belongs to one report (one level deeper) is ordinary report code and must be
        # read, its hook write flagged.
        $reportsRoot = Join-Path $TestDrive 'tests-in-report'
        New-Item -ItemType Directory -Force -Path (Join-Path $reportsRoot 'MyReport' 'tests') | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $reportsRoot 'MyReport' 'tests' 'Broken.R'), (@(
            'knitr::knit_hooks$set(error = function(x, options) x)'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'tests-in-report.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $reportsRoot $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over a tests folder inside a report'
        @((Import-Csv -Delimiter "`t" -LiteralPath $setsFile) |
            Where-Object { $_.file -eq 'MyReport/tests/Broken.R' -and $_.kind -eq 'knit-hooks' }) |
            Should -Not -BeNullOrEmpty -Because 'a tests folder inside a report is read, not mistaken for the top-level reports/tests/'
    }

    It 'pins every knitr render and stitch export in the render-name list the gate reads' {
        # The gate matches a bare or aliased render by an exact list of knitr's `render_*` export names
        # and its three `stitch*` exports (`stitch` restores both the hook store and the chunk-option
        # store on exit, so it disables the halt exactly as a render does), because a bare name carries
        # no namespace. The list is checked against the installed NAMESPACE at
        # the pin, so this test proves the comment by reading the same constant the gate uses and comparing
        # it with `getNamespaceExports("knitr")`. The direction that matters is that every render_* and
        # stitch* the installed knitr exports is in the list: a knitr that adds one the list lacks would
        # leave that export unread by the gate, so this test fails there. A name the list carries that an
        # older knitr does not export is harmless — no code can call a render that package does not have —
        # so the check needs no skip whatever knitr the machine it runs on carries, and the version is
        # never pinned.
        $gateLines = Get-Content -LiteralPath (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R')
        $start = ($gateLines | Select-String -Pattern 'knitr_render_names <- c\(' | Select-Object -First 1).LineNumber
        $block = ''
        for ($i = $start - 1; $i -lt $gateLines.Count; $i++) {
            $block = $block + ' ' + $gateLines[$i]
            if ($gateLines[$i].TrimEnd().EndsWith(')')) { break }
        }
        # Run the comparison in R, through a scratch script, so the pinned names — quoted names with
        # commas — need no quoting through the shell: the block defining the constant is written verbatim
        # and appended with the live comparison and the exports the list omits, if any.
        $probe = Join-Path $TestDrive 'render-names-check.R'
        $probeBody = @(
            $block.Trim()
            'stopifnot(length(knitr_render_names) > 0L)'
            'live <- sort(grep("^render_|^stitch", getNamespaceExports("knitr"), value = TRUE))'
            'pinned <- sort(knitr_render_names)'
            'uncovered <- setdiff(live, pinned)'
            'cat("UNCOVERED|", paste(uncovered, collapse = ","), "|", paste(live, collapse = ","))'
            ''
        ) -join "`n"
        [System.IO.File]::WriteAllText($probe, $probeBody)
        $out = (& Rscript --vanilla $probe 2>&1) -join ''
        $LASTEXITCODE | Should -Be 0 -Because 'the extraction and comparison must run: a nonzero exit means the block was mis-captured or the probe failed to parse, not a pass'
        $parts = $out -split '\|'
        $uncovered = @($parts[1].Trim() -split ',' | Where-Object { $_ })
        $live = @($parts[2].Trim() -split ',' | Where-Object { $_ })
        $live | Should -Not -BeNullOrEmpty -Because 'the installed knitr must export at least one render_* or stitch*, so the probe read its exports rather than coming back empty'
        $uncovered | Should -BeNullOrEmpty -Because 'every render_* and stitch* export of the installed knitr must stand in the list the gate reads; an export the list omits is a render route the gate would not flag'
    }

    It 'pins the hook-store method names and order the gate resolves accesses against' {
        # The gate resolves an abbreviated `$` name and a numeric `[[` index against one pinned vector
        # of the hook table's methods, by name and by position — the store is a plain list whose element
        # order comes from knitr's `new_defaults()`. Both directions are pinned with `identical()`, the
        # order included: a knitr release that renames, adds, or reorders a method would make the gate
        # resolve `$d` or `[[2]]` to the wrong method, silently misreading every abbreviated or numeric
        # write. The comparison runs on the live stores the render reads, `knit_hooks` and `opts_chunk`,
        # which carry the same seven methods in the same order (measured on knitr 1.52), so the same
        # vector answers both stores.
        $gateLines = Get-Content -LiteralPath (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R')
        $start = ($gateLines | Select-String -Pattern 'knitr_store_methods <- c\(' | Select-Object -First 1).LineNumber
        $block = ''
        for ($i = $start - 1; $i -lt $gateLines.Count; $i++) {
            $block = $block + ' ' + $gateLines[$i]
            if ($gateLines[$i].TrimEnd().EndsWith(')')) { break }
        }
        $probe = Join-Path $TestDrive 'store-methods-check.R'
        $probeBody = @(
            $block.Trim()
            'stopifnot(length(knitr_store_methods) > 0L)'
            'cat("KH|", identical(knitr_store_methods, names(knitr::knit_hooks)),' +
                ' " OC|", identical(knitr_store_methods, names(knitr::opts_chunk)),' +
                ' " LIVE|", paste(names(knitr::knit_hooks), collapse = ","))'
            ''
        ) -join "`n"
        [System.IO.File]::WriteAllText($probe, $probeBody)
        $out = (& Rscript --vanilla $probe 2>&1) -join ''
        $LASTEXITCODE | Should -Be 0 -Because 'the extraction and comparison must run: a nonzero exit means the block was mis-captured or the probe failed to parse, not a pass'
        $out | Should -Match '\bKH\|\s+TRUE\b' -Because 'the pinned vector must equal the live knit_hooks methods exactly, names and order alike'
        $out | Should -Match '\bOC\|\s+TRUE\b' -Because 'the pinned vector must equal the live opts_chunk methods too, so one vector covers both stores'
    }

    It 'emits a kind column naming each finding chunk-option or knit-hooks' {
        # The two findings are different things; the column names them, and the summary counts
        # each kind. This pins the column the other hook tests read.
        $dir = Join-Path $TestDrive 'kind-column'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '```{r Hook}'
            'knitr::knit_hooks$set(error = "x")'
            '```'
            ''
            '```{r Opt}'
            'knitr::opts_chunk$set(error = TRUE)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'kind-column.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the document'
        $rows = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile)
        ($rows.kind | Sort-Object -Unique) | Should -Be @('chunk-option', 'knit-hooks')
        ($rows | Where-Object { $_.file -eq 'Doc.qmd' -and $_.line -eq '2' }).kind |
            Should -Be 'knit-hooks' -Because 'the hook write on line 2 is a knit-hooks finding'
        ($rows | Where-Object { $_.file -eq 'Doc.qmd' -and $_.line -eq '6' }).kind |
            Should -Be 'chunk-option' -Because 'the chunk-option error on line 6 is a chunk-option setting'
    }

    It 'flags hook writes reached by an abbreviated or numeric access, and writes to the evaluate hook' {
        # knit_hooks is a plain list, so R resolves a unique `$` prefix (`$se` is `set`, `$res` is
        # `restore`) and a `[[` index by element order (`[[2]]` is `set`). A string subscript reaches an
        # abbreviated method only through a named `exact`: measured on knitr 1.52,
        # `[["se", exact = FALSE]]` reaches `set`, while `[["se", FALSE]]` — the second positional
        # subscript is `j`, which a dim-less list rejects with "incorrect number of subscripts" — and
        # `[["se"]]` under R's exact default reach nothing, so both stand among the negatives. Each
        # positive form below reaches the named method on the store the render reads, so it is the
        # same write the `$set` route is. One is flagged from the safe side of what the reader can
        # see: `exact = isTRUE(FALSE)` carries an `exact` the reader cannot resolve to a literal —
        # and it evaluates to FALSE at run time, so its partial match does reach `set` and does drop
        # the halt. The `evaluate` hook stands beside
        # `error` in the flagged set: knitr's R engine evaluates every chunk through
        # `knit_hooks$get("evaluate")` (knitr 1.52 eng_r), and an evaluator that drops the failing
        # chunk's error from its result typesets that chunk with the guard installed and its hook
        # never called (measured on knitr 1.52) — a replaced `evaluate` is a second way past the guard.
        # The negatives hold the same rule from the other side: an index onto `get` or `lock`, an
        # out-of-range index, an unresolvable name, an index whose extra positional subscript or
        # further tag reaches no method at run time (`[[` recognises the literal `exact` tag alone
        # and counts every other tag, an abbreviation of `exact` included, as a subscript the
        # dim-less store rejects — measured on R 4.6.2), and a `merge` naming `evaluate` all leave the
        # store's error hook standing (a `get` or `lock` call finds a method that takes the argument
        # as no hook, and a `merge` returns its list without reassigning the store); a subscript into
        # a format's hook table reaches a table the render never reads, and a chunk-option
        # `evaluate = FALSE` is the legitimate chunk skip, not a hook write.
        $dir = Join-Path $TestDrive 'hook-access-forms'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '```{r Dollar-set-prefix}'
            'knitr::knit_hooks$se(error = function(x, options) x)'
            '```'
            ''
            '```{r Dollar-restore-prefix}'
            'knitr::knit_hooks$res()'
            '```'
            ''
            '```{r Dollar-delete-prefix}'
            'knitr::knit_hooks$d("error")'
            '```'
            ''
            '```{r Dollar-append-prefix}'
            'knitr::knit_hooks$a(error = function(x, options) x)'
            '```'
            ''
            '```{r Alias-dollar-set-prefix}'
            'kh <- knitr::knit_hooks'
            'kh$se(error = function(x, options) x)'
            '```'
            ''
            '```{r Index-two-set}'
            'knitr::knit_hooks[[2]](error = function(x, options) x)'
            '```'
            ''
            '```{r Index-four-append}'
            'knitr::knit_hooks[[4]](error = function(x, options) x)'
            '```'
            ''
            '```{r Index-six-restore}'
            'knitr::knit_hooks[[6]]()'
            '```'
            ''
            '```{r Index-string-exact-false}'
            'knitr::knit_hooks[["se", exact = FALSE]](error = function(x, options) x)'
            '```'
            ''
            '```{r Neg-index-string-positional-false}'
            'knitr::knit_hooks[["se", FALSE]](error = function(x, options) x)'
            '```'
            ''
            '```{r Neg-index-string-prefix-name-exact-false}'
            'knitr::knit_hooks[["se", ex = FALSE]](error = function(x, options) x)'
            '```'
            ''
            '```{r Index-string-exact-computed}'
            'knitr::knit_hooks[["se", exact = isTRUE(FALSE)]](error = function(x, options) x)'
            '```'
            ''
            '```{r Neg-index-string-absent-exact}'
            'knitr::knit_hooks[["se"]](error = function(x, options) x)'
            '```'
            ''
            '```{r Neg-index-numeric-positional-false}'
            'knitr::knit_hooks[[2, FALSE]](error = function(x, options) x)'
            '```'
            ''
            '```{r Set-evaluate}'
            'knitr::knit_hooks$set(evaluate = function(label, code, envir, ...) NULL)'
            '```'
            ''
            '```{r Set-list-evaluate}'
            'knitr::knit_hooks$set(list(evaluate = function(label, code, envir, ...) NULL))'
            '```'
            ''
            '```{r Do-call-set-evaluate}'
            'do.call(knitr::knit_hooks$set, list(evaluate = function(label, code, envir, ...) NULL))'
            '```'
            ''
            '```{r Delete-evaluate}'
            'knitr::knit_hooks$delete("evaluate")'
            '```'
            ''
            '```{r Neg-index-one-get}'
            'knitr::knit_hooks[[1]](error = function(x, options) x)'
            '```'
            ''
            '```{r Neg-index-seven-lock}'
            'knitr::knit_hooks[[7]](error = function(x, options) x)'
            '```'
            ''
            '```{r Neg-index-out-of-range}'
            'knitr::knit_hooks[[99]](error = function(x, options) x)'
            '```'
            ''
            '```{r Neg-dollar-get-prefix}'
            'knitr::knit_hooks$g(error = function(x, options) x)'
            '```'
            ''
            '```{r Neg-merge-evaluate}'
            'knitr::knit_hooks$merge(evaluate = function(label, code, envir, ...) NULL)'
            '```'
            ''
            '```{r Neg-append-other-hook}'
            'knitr::knit_hooks$append(text = function(x, options) x)'
            '```'
            ''
            '```{r Neg-format-table}'
            'knitr::hooks_markdown()[[2]](error = function(x, options) x)'
            '```'
            ''
            '```{r Neg-opts-evaluate-option}'
            'knitr::opts_chunk$set(evaluate = FALSE)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'hook-access-forms.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the document'
        $rows = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile)
        @($rows | Where-Object { $_.kind -eq 'knit-hooks' } | ForEach-Object { "$($_.file):$($_.line)" }) |
            Should -Be @('Doc.qmd:2', 'Doc.qmd:6', 'Doc.qmd:10', 'Doc.qmd:14', 'Doc.qmd:19',
                'Doc.qmd:23', 'Doc.qmd:27', 'Doc.qmd:31', 'Doc.qmd:35', 'Doc.qmd:47',
                'Doc.qmd:59', 'Doc.qmd:63', 'Doc.qmd:67', 'Doc.qmd:71') -Because (
                'every access that reaches set, restore, delete, or append on the store the render ' +
                'reads is the same hook write the $set route is, and so is every write naming ' +
                'error or evaluate, while an access onto get or lock, an index the run rejects or ' +
                'that selects no method, a merge, an append of another hook, a format table, and ' +
                'the chunk-option evaluate stay unflagged')
        @($rows | Where-Object { $_.kind -eq 'chunk-option' }) |
            Should -BeNullOrEmpty -Because 'a chunk-option evaluate = FALSE is the chunk skip, not an error setting'
    }

    It 'flags the stitch routes, which restore the hook store and the option store on exit' {
        # knitr's `stitch` renders a document and runs `opts_chunk$restore()` and
        # `knit_hooks$restore()` on exit (read in the installed knitr 1.52 source; `stitch_rhtml`
        # and `stitch_rmd` call `stitch`), so a chunk that calls any of the three resets every hook
        # — the render guard among them — and every chunk option, silently handing the default
        # `error` back for every chunk after it. The gate reads these like the render routes:
        # qualified, bare by the export name, through a name bound to one, or handed to `do.call`
        # as a string. A report helper whose name shares the prefix is no knitr export and stays
        # unflagged, exactly as the report's own `render_outlier_section` does.
        $dir = Join-Path $TestDrive 'stitch-forms'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '```{r Stitch-qualified}'
            'knitr::stitch("report.Rmd")'
            '```'
            ''
            '```{r Stitch-rmd-bare}'
            'stitch_rmd(text)'
            '```'
            ''
            '```{r Stitch-alias}'
            'st <- knitr::stitch'
            'st("report.Rmd")'
            '```'
            ''
            '```{r Stitch-do-call-string}'
            'do.call("stitch", list())'
            '```'
            ''
            '```{r Neg-stitch-helper}'
            'stitch_deck_of_record(slides)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'stitch-forms.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the document'
        @(@(Import-Csv -Delimiter "`t" -LiteralPath $setsFile) |
            Where-Object { $_.kind -eq 'knit-hooks' } | ForEach-Object { "$($_.file):$($_.line)" }) |
            Should -Be @('Doc.qmd:2', 'Doc.qmd:6', 'Doc.qmd:11', 'Doc.qmd:15') -Because (
                'the stitch family is flagged qualified, bare by its export name, through a bound ' +
                'name, and handed to do.call as a string, while a report helper sharing the prefix is not')
    }
}

# Each report's own code uses none of these forms, so the per-report scan above never
# exercises the rule that handles it. Each test here carries one such form, so its rule is
# exercised: the rule is real, and the reports simply contain nothing that reaches it.
Describe 'A form no report uses still fails the reader when its rule is dropped' {
    BeforeAll {
        $reader = Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R'
    }

    It 'reads an opts_chunk alias bound with the equals sign' {
        # The alias scan admits `<-`, `<<-` and `=`; the reports bind with `<-` alone, so the
        # `=` branch is exercised nowhere but here. A binding made with `=` reaches the very
        # store the render reads, so a set through it must be reported like one through `<-`.
        $dir = Join-Path $TestDrive 'alias-equals'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '```{r Bind}'
            'ac = knitr::opts_chunk'
            '```'
            ''
            '```{r Set}'
            'ac$set(error = TRUE)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'alias-equals.tsv'
        & Rscript --vanilla $reader $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the document'
        @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.keeps_halt -ne 'TRUE' } | ForEach-Object { "$($_.file):$($_.line)" }) |
            Should -Be @('Doc.qmd:6')
    }

    It 'reads opts_chunk$set made through a bare exec' {
        # The reader matches both `rlang::exec` and a bare `exec`, which is what a file that
        # attaches rlang runs; only the qualified form appears in the existing test, so the
        # bare symbol is exercised nowhere else.
        $dir = Join-Path $TestDrive 'bare-exec'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '```{r Set}'
            'exec(knitr::opts_chunk$set, error = TRUE)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'bare-exec.tsv'
        & Rscript --vanilla $reader $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the document'
        @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.keeps_halt -ne 'TRUE' } | ForEach-Object { "$($_.file):$($_.line)" }) |
            Should -Be @('Doc.qmd:2')
    }

    It 'resolves an include led by a slash against the project root, not the file holding it' {
        # A document in a subdirectory includes a partial by a root-led path. The document
        # binds an opts_chunk alias that the partial then sets through, so the partial's
        # `oc$set` is readable only once spliced after the binding — scanned on its own it
        # names an unknown alias and yields nothing. Resolving the slash against the
        # document's own directory instead of the project root finds no partial to splice, so
        # the setting is never read: only the root-led resolution surfaces it.
        $proj = Join-Path $TestDrive 'slash-include'
        $sub = Join-Path $proj 'sub'
        New-Item -ItemType Directory -Force -Path $sub | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $proj '_quarto.yml'), "title: proj`n")
        [System.IO.File]::WriteAllText((Join-Path $sub 'Doc.qmd'), (@(
            '```{r Bind}'
            'oc <- knitr::opts_chunk'
            '```'
            ''
            '{{< include /_inc.qmd >}}'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $proj '_inc.qmd'), (@(
            '```{r Set}'
            'oc$set(error = TRUE)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'slash-include.tsv'
        & Rscript --vanilla $reader $proj $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the project'
        @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.keeps_halt -ne 'TRUE' } | ForEach-Object { "$($_.file):$($_.line)" }) |
            Should -Be @('_inc.qmd:2')
    }

    It 'keeps the halt for a chunk that sets error to F' {
        # R's own false is the constant `FALSE` and the name `F` base R binds to it; the reports set the halt
        # with `FALSE`, so the name `F` is exercised nowhere but here. A chunk setting
        # `error = F` keeps the halt and must not be read as an opt-out.
        $dir = Join-Path $TestDrive 'false-constant'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '```{r Set}'
            'knitr::opts_chunk$set(error = F)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'false-constant.tsv'
        & Rscript --vanilla $reader $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the document'
        $rows = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile)
        @($rows | Where-Object { $_.keeps_halt -ne 'TRUE' }) |
            Should -BeNullOrEmpty -Because 'a chunk setting error to F keeps the halt, not opts out of it'
        $rows | ForEach-Object keeps_halt | Should -Be @('TRUE') -Because 'the name F is R''s false'
    }

    It 'reads a numeric, no, off, and F error through Quarto''s knitr opts_chunk map' {
        # powershell-yaml types `no`, `off` and `F` as text and `0`/`1`/`2` as integers, which
        # the value reader reaches through their text; the per-report scan never carries these
        # keeps-halt spellings, so they are tested here (the integer reading the map also feeds is
        # reached directly by the value reader below). A number keeps the halt only at 2; no, off
        # and F keep it.
        $cases = @(
            @{ Text = '0'; Flagged = $true }
            @{ Text = '1'; Flagged = $true }
            @{ Text = '2'; Flagged = $false }
            @{ Text = 'no'; Flagged = $false }
            @{ Text = 'off'; Flagged = $false }
            @{ Text = 'F'; Flagged = $false }
        )
        foreach ($case in $cases) {
            $config = "knitr:`n  opts_chunk:`n    error: $($case.Text)" | ConvertFrom-Yaml
            $found = @(Find-ChunkErrorKnitrSetting $config)
            if ($case.Flagged) {
                $found | Should -Be @('knitr.opts_chunk') -Because "a configuration error of $($case.Text) discards the halt"
            } else {
                $found | Should -BeNullOrEmpty -Because "a configuration error of $($case.Text) keeps the halt"
            }
        }
    }

    It 'reads a real integer error through the value reader itself' {
        # The value reader is called directly with the typed value too, not only through the YAML
        # map above, so a genuine [int] must reach its text: 2 keeps the halt, 0 and 1 discard it.
        # Without the reader's numeric text handling a raw integer would fall through as a name.
        Test-ChunkErrorValue ([int]2) | Should -BeFalse -Because 'the number 2 keeps the halt'
        Test-ChunkErrorValue ([int]0) | Should -BeTrue -Because 'the number 0 discards the halt'
        Test-ChunkErrorValue ([int]1) | Should -BeTrue -Because 'the number 1 discards the halt'
    }

    It 'reads the false-words by the form that carries them: R names for a header, YAML for a block option' {
        # The -HeaderForm switch selects the reading a chunk header gets from knitr, which evaluates
        # the value as R: only FALSE and F are false there. Without the switch the reader keeps the
        # YAML reading the block-option line and a configuration carry, where the false-words spell
        # the boolean false. The switch changes only the word reading, never the numeric or the
        # empty value.
        Test-ChunkErrorValue 'off' -HeaderForm | Should -BeTrue -Because 'a header error = off is the name off, which the render resolves to whatever the document binds'
        Test-ChunkErrorValue 'no' -HeaderForm | Should -BeTrue -Because 'a header error = no is the name no'
        Test-ChunkErrorValue 'False' -HeaderForm | Should -BeTrue -Because 'a header error = False is the name False, not R''s false, which is the all-caps constant'
        Test-ChunkErrorValue 'false' -HeaderForm | Should -BeTrue -Because 'a header error = false is the name false'
        Test-ChunkErrorValue 'FALSE' -HeaderForm | Should -BeFalse -Because 'the constant FALSE keeps the halt under either reading'
        Test-ChunkErrorValue 'F' -HeaderForm | Should -BeFalse -Because 'the name F is base R''s false under either reading'
        Test-ChunkErrorValue 'off' | Should -BeFalse -Because 'the block form reads off as the YAML false that keeps the halt'
        Test-ChunkErrorValue 'False' | Should -BeFalse -Because 'the block form reads False as the YAML false that keeps the halt'
    }

    It 'flags a chunk header whose error is a name, reading the name as the render does' {
        # `{r, error = f}` hands the render the name f (bound to TRUE above it), not the constant FALSE,
        # so it discards the halt — the render's reader takes a name as a name. The check of the header
        # text must match: lower-casing it collapses the name `f` onto base R's `F` and hides the
        # opt-out. Only the exact constant FALSE and the name F keep the halt, plus the block-option
        # YAML false-words, which the same check reaches as text. The check fails if it lower-cases the
        # header, where `f` would read as R's false; it holds when it reads a name as a name.
        $dir = Join-Path $TestDrive 'header-name-error'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '```{r Name-true, error = f}'
            '1 + 1'
            '```'
            '```{r Keep-constant, error = F}'
            '1 + 1'
            '```'
            '```{r Keep-block-yaml}'
            '#| error: false'
            '1 + 1'
            '```'
            ''
        ) -join "`n"))
        @(Find-ChunkErrorOptOut (Join-Path $dir 'Doc.qmd')) |
            Should -Be 1 -Because 'the header error = f discards the halt, while error = F and #| error: false keep it'
    }

    It 'reads a header false-word as the R name it is, not as the YAML false the block form means' {
        # knitr evaluates a chunk header's option as R (measured on knitr 1.52): `off <- TRUE` above
        # `{r error = off}` typeset the error instead of halting. Only the constant FALSE and the name
        # F are R's false there, so `no`, `False` and `false` in a header are names the render
        # resolves, read as discarding the halt, the safe direction. The block-option line reaches
        # xfun as YAML, where the same words spell the boolean false and keep the halt — the two
        # forms cannot share one value reading.
        $dir = Join-Path $TestDrive 'header-r-names'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '```{r Header-off, error=off}'
            '1 + 1'
            '```'
            '```{r Header-no, error=no}'
            '1 + 1'
            '```'
            '```{r Header-capital-false, error=False}'
            '1 + 1'
            '```'
            '```{r Header-lower-false, error=false}'
            '1 + 1'
            '```'
            '```{r Keeps-constant, error=FALSE}'
            '1 + 1'
            '```'
            '```{r Keeps-name-F, error=F}'
            '1 + 1'
            '```'
            '```{r Block-off}'
            '#| error: off'
            '1 + 1'
            '```'
            '```{r Block-no}'
            '#| error: no'
            '1 + 1'
            '```'
            '```{r Block-capital-false}'
            '#| error: False'
            '1 + 1'
            '```'
            '```{r Block-lower-false}'
            '#| error: false'
            '1 + 1'
            '```'
            ''
        ) -join "`n"))
        @(Find-ChunkErrorOptOut (Join-Path $dir 'Doc.qmd')) |
            Should -Be @(1, 4, 7, 10) -Because 'the header off, no, False and false are names that discard the halt, while error = FALSE and error = F keep it and the block form''s YAML false-words keep it'
    }

    It 'keeps a code chunk open past a shorter fence, by its run length' {
        # A chunk opened with four backticks closes only on four, not on the three that sit
        # inside it; the reports open every chunk with three, so the run-length close is
        # exercised nowhere but here. The three sit inside a multi-line string, so the chunk is
        # valid R and the set on the line after them must be read. A line stands before the
        # opening fence because knitr 1.51 closes a four-backtick chunk that opens on the first
        # line at the inner three and then fails to parse; a close that matched the three would
        # end the chunk mid-string, leaving the set outside and the chunk unparseable.
        $dir = Join-Path $TestDrive 'fence-run-length'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            'Prose before the chunk.'
            '````{r Set}'
            'x <- "'
            '```'
            '"'
            'knitr::opts_chunk$set(error = TRUE)'
            '````'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'fence-run-length.tsv'
        & Rscript --vanilla $reader $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the document'
        @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.keeps_halt -ne 'TRUE' } | ForEach-Object { "$($_.file):$($_.line)" }) |
            Should -Be @('Doc.qmd:6')
    }

    It 'walks a short `::` call or a short assignment without crashing, reading it as no route' {
        # A `::` operator called as a function, and its result called, index slot 3 of a shorter
        # call than the reader's `ns::name` shape: `` `::`(rlang)(x) `` and `` `::`(knitr)() `` parse,
        # though R refuses either the moment it runs them ("1 argument passed to '::' which requires 2").
        # The reader walks the parsed tree without running it, so its arity guard steps over both and the
        # run exits clean rather than dying on the index. `=` and `<-` are ordinary names too: a call to
        # them on fewer than an assignment's two arguments (`` `<-`(y) ``, `` `=`() ``) likewise parses
        # though R refuses it ('incorrect number of arguments to "<-"'); it has no right-hand side for
        # the alias scanner, which steps over rather than indexing a slot the call does not hold.
        $dir = Join-Path $TestDrive 'arity-short-colons'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '```{r Short-colons}'
            'y <- `::`(rlang)(x)'
            'z <- `::`(knitr)()'
            '```'
            ''
            '```{r Short-assign}'
            '`<-`(y)'
            '`=`()'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'arity-short-colons.tsv'
        & Rscript --vanilla $reader $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must not die on a `::` call or an assignment shorter than its expected shape'
        @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile) |
            Should -BeNullOrEmpty -Because 'a `::` or an `=`/`<-` called as a function names no hook route'
    }

    It 'reads hook writes reached through parentheses, named with(), and an index with further arguments' {
        # Every form below replaced the `error` hook on knitr 1.52: parentheses group a receiver, an
        # alias's source, or a do.call `what`
        # without changing what the access reaches; `with` binds the table by its argument names, so
        # `with(expr = set(error = f), data = knitr::knit_hooks)` writes the hook exactly as the
        # positional call does; and `[[` with a further argument (`exact = TRUE`) names a method the
        # plain `[["set"]]` does. The numeric index and the abbreviated `$` name are read in the
        # access-forms test above, against the store's pinned method order.
        $dir = Join-Path $TestDrive 'hook-unwrapped-forms'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '```{r Parens-table}'
            '(knitr::knit_hooks)$set(error = f)'
            '```'
            '```{r Parens-alias-source}'
            'x <- (knitr::knit_hooks)'
            'x$set(error = f)'
            '```'
            '```{r Parens-method-alias}'
            's <- (knitr::knit_hooks$set)'
            's(error = f)'
            '```'
            '```{r Parens-what}'
            'do.call((knitr::knit_hooks$set), list(error = f))'
            '```'
            '```{r With-named-args}'
            'with(expr = set(error = f), data = knitr::knit_hooks)'
            '```'
            '```{r With-parenthesized-body}'
            'with(knitr::knit_hooks, (set)(error = f))'
            '```'
            '```{r With-do-call-body}'
            'with(knitr::knit_hooks, do.call(set, list(error = f)))'
            '```'
            '```{r Index-further-arg}'
            'knitr::knit_hooks[["set", exact = TRUE]](error = f)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'hook-unwrapped-forms.tsv'
        & Rscript --vanilla $reader $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the document'
        $expect = @('Doc.qmd:2', 'Doc.qmd:6', 'Doc.qmd:10', 'Doc.qmd:13',
            'Doc.qmd:16', 'Doc.qmd:19', 'Doc.qmd:22', 'Doc.qmd:25')
        @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.keeps_halt -ne 'TRUE' } | ForEach-Object { "$($_.file):$($_.line)" }) |
            Should -Be $expect -Because 'each unwrapped form is the same hook write the `$` route is'
    }

    It 'reads opts_chunk writes reached through the index, parentheses, and with()' {
        # The header says the hook write is flagged "as it reads opts_chunk", so the opts_chunk side
        # must reach these forms too: the `[[` index R reads as `$`, the parenthesized call head, and
        # the `with` body whose bare `set` is the store's own method. The numeric index and the
        # abbreviated `$` name resolve on this store by the same pinned order as on `knit_hooks` —
        # the store-methods test pins both stores against one vector, measured identical. The last two
        # cases hold that from each side: index 7 is `lock`, which writes nothing, and the abbreviation
        # `$se` stands for `set`, which does.
        $dir = Join-Path $TestDrive 'opts-unwrapped-forms'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '```{r Index-set}'
            'knitr::opts_chunk[["set"]](error = TRUE)'
            '```'
            '```{r Parens-set}'
            '(knitr::opts_chunk$set)(error = TRUE)'
            '```'
            '```{r With-set}'
            'with(knitr::opts_chunk, set(error = TRUE))'
            '```'
            '```{r Index-restore}'
            'knitr::opts_chunk[["restore"]]()'
            '```'
            '```{r Index-two-set}'
            'knitr::opts_chunk[[2]](error = TRUE)'
            '```'
            '```{r Index-seven-lock}'
            'knitr::opts_chunk[[7]](error = TRUE)'
            '```'
            '```{r Dollar-set-prefix}'
            'knitr::opts_chunk$se(error = TRUE)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'opts-unwrapped-forms.tsv'
        & Rscript --vanilla $reader $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the document'
        $expect = @('Doc.qmd:2', 'Doc.qmd:5', 'Doc.qmd:8', 'Doc.qmd:11', 'Doc.qmd:14', 'Doc.qmd:20')
        @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.keeps_halt -ne 'TRUE' } | ForEach-Object { "$($_.file):$($_.line)" }) |
            Should -Be $expect -Because ('an opts_chunk set or restore reached through any of these forms' +
            ' is the same halt loss the direct call is')
    }

    It 'reads a delete whose keys head is a computed call as no route, without crashing' {
        # The head of `fns[[1]](x, y)("error")` is itself a call whose head is the call `fns[[1]]`;
        # `as.character` of that is three strings, and an `&&` over them aborts R with "'length = 3'
        # in coercion to 'logical(1)'", naming no file — the same crash the qualified-head read
        # guards, for a head shape that guard did not hold. The keys argument names no literal hook,
        # so no row is right; the bare `delete("error")` beside it keeps its row, so a guard that
        # simply stopped reading deletes cannot pass either.
        $dir = Join-Path $TestDrive 'delete-computed-head'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '```{r Delete-computed-head}'
            'knitr::knit_hooks$delete(fns[[1]](x, y)("error"))'
            '```'
            '```{r Delete-bare-error}'
            'knitr::knit_hooks$delete("error")'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'delete-computed-head.tsv'
        & Rscript --vanilla $reader $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'a head the reader cannot reduce to one name must be read as no container, not abort the run'
        @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.keeps_halt -ne 'TRUE' } | ForEach-Object { "$($_.file):$($_.line)" }) |
            Should -Be @('Doc.qmd:5') -Because 'the computed keys head names no hook while the literal string still names the error hook'
    }
}
