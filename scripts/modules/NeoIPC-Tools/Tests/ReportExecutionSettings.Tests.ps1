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
    `execute: error: true` discards the halt where an error happens, which carried a
    hidden setup chunk's failure past the chunk that could not go on without it, the
    message itself typeset into the document.

    So each of the two reports must set `execute: error: false` in its
    `_quarto.yml`, and no layer Quarto reads over the master may re-set it: a
    profile or local configuration Quarto merges in, a directory's metadata, and
    a document's own YAML each take `execute`, and a document's own setting
    decides for that document alone, which is how one file could go on swallowing
    its errors while the report as a whole stops. Beyond the configuration, a
    chunk's own `#| error: true` option outranks every one of those layers for
    that chunk, so no chunk of either report may carry it either. The YAML is
    read with powershell-yaml, as the font gate reads it; only the chunk options
    are matched as text, being Quarto's own line format rather than YAML.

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

    # The lines of a document in which a chunk opts out of the halt, in either form
    # it can be written: the block-option comment line, or the option in the chunk
    # header. Both are the same opt-out to the renderer.
    function Find-ChunkErrorOptOut {
        param([string] $Path)
        $patterns = @(
            '^[ \t]*#[ \t]*\|[ \t]*error:[ \t]*(?i:true|yes)[ \t]*$',
            '^[ \t]*`{3,}\{[rR][^}]*(?i:[ ,({])error\s*=\s*(?i:true|yes|1)\b'
        )
        @(Select-String -LiteralPath $Path -Pattern $patterns) |
            ForEach-Object { $_.LineNumber } | Sort-Object -Unique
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

    It 'has no profile or local configuration that sets execute' {
        $overrides = foreach ($file in Get-ChildItem -LiteralPath $reportDir -File |
                Where-Object Name -Match '^_quarto-.+\.ya?ml$|^_quarto\.ya?ml\.local$') {
            $config = Get-Content -Raw -LiteralPath $file.FullName | ConvertFrom-Yaml
            if ($config -is [System.Collections.IDictionary]) {
                Find-ExecuteSetting $config | ForEach-Object { "$($file.Name): $_" }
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
}

Describe 'The detectors find what they forbid' {
    BeforeAll {
        $scratch = Join-Path ([System.IO.Path]::GetTempPath()) 'neoipc-execution-settings-fixtures'
        New-Item -ItemType Directory -Force -Path $scratch | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $scratch 'top-level.yml'), "execute:`n  error: true`n")
        [System.IO.File]::WriteAllText((Join-Path $scratch 'bare-error.yml'), "error: true`n")
        [System.IO.File]::WriteAllText((Join-Path $scratch 'under-format.yml'), "format:`n  pdf:`n    execute:`n      error: true`n")
        [System.IO.File]::WriteAllText((Join-Path $scratch 'variables.yml'), "format:`n  html:`n    variables:`n      execute:`n        error: true`n")
        [System.IO.File]::WriteAllText((Join-Path $scratch 'document.qmd'), "---`nexecute:`n  error: true`n---`n`nText.`n")
        [System.IO.File]::WriteAllText((Join-Path $scratch 'opt-outs.qmd'),
            ('```{r Show}' + "`n" + '#| error: TRUE' + "`n" + '1 + 1' + "`n" + '```' + "`n"))
        [System.IO.File]::WriteAllText((Join-Path $scratch 'header-opt-out.qmd'),
            ('```{r Show, error=TRUE}' + "`n" + '1 + 1' + "`n" + '```' + "`n"))
        $script:scratch = $scratch
    }

    AfterAll {
        if (Test-Path -LiteralPath $scratch) { Remove-Item -LiteralPath $scratch -Recurse -Force }
    }

    It 'reads execute at the top level of a configuration' {
        Find-ExecuteSetting (ConvertFrom-Yaml (Get-Content -Raw (Join-Path $scratch 'top-level.yml'))) |
            Should -Be 'execute'
    }

    It 'reads a bare error key that Quarto lifts into the execute settings' {
        Find-ExecuteSetting (ConvertFrom-Yaml (Get-Content -Raw (Join-Path $scratch 'bare-error.yml'))) |
            Should -Be 'error'
    }

    It 'reads execute under a format' {
        Find-ExecuteSetting (ConvertFrom-Yaml (Get-Content -Raw (Join-Path $scratch 'under-format.yml'))) |
            Should -Be 'format.pdf.execute'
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
}
