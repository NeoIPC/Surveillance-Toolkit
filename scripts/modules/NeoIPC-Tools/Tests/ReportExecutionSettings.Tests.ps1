#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Pester gate holding the Partner and Reference Reports to a failing chunk that
    fails the render.

.DESCRIPTION
    A rendered Reference Report once typeset an R error into its body before a
    table, lost that table's sparse-data footnote and every later one, and the
    render still reported success. Two settings made that combination possible:
    the footnote fires only on a row whose count falls below the threshold, so
    nothing but a row that needs it shows whether it computed, and
    `execute: error: true` discards the halt where an error happens, which let a
    shown chunk's failure be typeset into the body and the chunks after it go on
    without what that chunk should have bound. A chunk hidden with `include: false`
    halts whatever `execute: error` says, so setup code is not what travels this way.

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

    The Validation Report, the Partner Certificate and the Patient Data Report
    set no `execute:` block at all, and so inherit Quarto's own default; they are
    outside this gate.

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

    # Whether a chunk-option `error` value discards the halt. Two readings, because the
    # renderer has two: a logical value is a truth value, so only `false`, `no`, `off`, `F`
    # keep the halt; a number is handed to evaluate as stop_on_error, whose measured scale is
    # 0 continue over the error and 1 stop without signalling, so a number keeps the halt only
    # at 2. An empty value is no value at all and keeps it; a name, an expression, or anything
    # else is read as discarding it, because a false alarm here costs one look at a line while
    # a miss typesets an error into a published report.
    function Test-ChunkErrorValue {
        param($Value)
        if ($null -eq $Value) { return $false }
        if ($Value -is [bool]) { return $Value }
        if ($Value -is [int] -or $Value -is [long] -or $Value -is [double]) {
            return ($Value -ne 2)
        }
        $text = "$Value".Trim().ToLowerInvariant()
        if (-not $text) { return $false }
        if ($text -in @('false', 'no', 'off', 'f')) { return $false }
        $number = [double]0
        if ($text -match '^(?<n>[0-9]+)l?$' -and [double]::TryParse($Matches.n, [ref]$number)) {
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
    # be written: the block-option comment line, or the option in the chunk header. Both
    # are the same opt-out to the renderer, which reads the value rather than the spelling
    # `true`: `on`, `T`, `error=TRUE` and a `!expr` value discard the halt, as does a number
    # other than 2, since a number is evaluate's stop_on_error and only 2 halts. What means
    # logical false (`false`, `no`, `off`, `F`) leaves it standing, and a value that is no
    # value at all is no opt-out. A value outside both readings is read as an opt-out: a
    # false alarm here costs one look at a line, a miss lets an error be typeset.
    function Find-ChunkErrorOptOut {
        param([string] $Path)
        $blockPattern = '^[ \t]*#[ \t]*\|[ \t]*error[ \t]*:[ \t]*(.*?)[ \t]*(?:\s\#.*)?$'
        $headerPattern = '^[ \t]*`{3,}\{[rR][^}\n]*[ ,({]error[ \t]*=[ \t]*([^,}\n]*)'
        $block = @(Select-String -LiteralPath $Path -Pattern $blockPattern)
        $header = @(Select-String -LiteralPath $Path -Pattern $headerPattern)
        $lines = foreach ($found in ($block + $header)) {
            $value = $found.Matches[0].Groups[1].Value.Trim()
            if (-not (Test-ChunkErrorValue $value)) { continue }
            $found.LineNumber
        }
        @($lines | Sort-Object -Unique)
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
        $scratch = Join-Path ([System.IO.Path]::GetTempPath()) 'neoipc-execution-settings-fixtures'
        New-Item -ItemType Directory -Force -Path $scratch | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $scratch 'top-level.yml'), "execute:`n  error: true`n")
        [System.IO.File]::WriteAllText((Join-Path $scratch 'bare-error.yml'), "error: true`n")
        [System.IO.File]::WriteAllText((Join-Path $scratch 'under-format.yml'), "format:`n  pdf:`n    execute:`n      error: true`n")
        [System.IO.File]::WriteAllText((Join-Path $scratch 'under-format-bare-error.yml'), "format:`n  pdf:`n    error: true`n")
        [System.IO.File]::WriteAllText((Join-Path $scratch 'variables.yml'), "format:`n  html:`n    variables:`n      execute:`n        error: true`n")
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
            '```{r Five}'
            '#| error: false # the halt stays'
            '#| error:'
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
        # 2 `true`, 7 the `!expr`, 11 `T`, 22 the numeric 0, 27 `on` discard the halt; the
        # `false` and empty value on 20 and 21, and the header `FALSE` on 15, keep it.
        Find-ChunkErrorOptOut (Join-Path $scratch 'opt-out-forms.qmd') | Should -Be @(2, 7, 11, 22, 27)
    }

    It 'flags a chunk whose numeric error lets the render pass an error' {
        # 0 and 1 reach evaluate as a stop_on_error that does not halt; only 2 halts, so 0
        # and 1 are opt-outs and 2 is not.
        Find-ChunkErrorOptOut (Join-Path $scratch 'numeric-opt-outs.qmd') | Should -Be @(2, 7)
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
            '```{r s}'
            'rlang::exec(knitr::opts_chunk$set, !!!list(error = TRUE))'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'exec-splice.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the chunk'
        $discarded = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.keeps_halt -ne 'TRUE' } | ForEach-Object { "$($_.file):$($_.line)" })
        $discarded | Should -Be @('Doc.qmd:2')
    }

    It 'splices no include inside a cell whose fence declares shortcodes = false' {
        # Quarto skips the include scan for a cell whose opening fence is exactly
        # `shortcodes = false`, and processes every other cell, one carrying the option after
        # an engine name included. _skip.qmd is reached only by the skipped cell, so a correctly
        # skipping reader reads it standalone, where `oc` binds nowhere and its set is no
        # opts_chunk set; a reader that spliced it would report it through the document's own
        # alias. _splice.qmd stands in the processed cell and is reported. The document's own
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

    It 'holds no skip for a shortcodes cell written as text inside a longer-fence cell' {
        # a three-backtick fence inside a four-backtick cell is literal text: it opens no cell,
        # so no skip opens and the include standing between the literal fences is real text
        # Quarto expands; a line scanner that let it open a skip lost the alias bound there.
        $dir = Join-Path $TestDrive 'literal-fence-in-cell'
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
        $setsFile = Join-Path $TestDrive 'literal-fence.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the document'
        $discarded = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.keeps_halt -ne 'TRUE' } | ForEach-Object { "$($_.file):$($_.line)" })
        $discarded | Should -Be @('_use.qmd:2')
    }
}
