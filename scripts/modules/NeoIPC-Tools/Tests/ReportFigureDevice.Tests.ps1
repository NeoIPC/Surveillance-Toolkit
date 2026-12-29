#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Pester gate holding the Partner and Reference Reports' PDF figures to the Cairo device in Noto Sans.

.DESCRIPTION
    Both reports declare PDF/A-4, which requires every font to be embedded. Quarto's `fig-format: pdf`
    selects R's pdf() device, which writes a figure's text in the standard Helvetica without embedding
    it; each report's _quarto.yml therefore sets knitr's chunk option `dev: cairo_pdf`, with the family
    "Noto Sans" as its device argument, under `format: pdf:`. Nothing else would notice that setting
    disappearing: the PDF still renders and still declares PDF/A-4.

    So the gate reads every Quarto configuration file of the two reports with powershell-yaml. The
    master must set the device and its family there and no other device option, in that place or in
    its top-level `knitr`: from version 1.44, knitr reads both spellings of `fig.format` as `dev` and
    `dev-args` as `dev.args`, as the comments in quarto-cli's src/resources/rmd/hooks.R note, and
    Quarto turns `fig-format` into `dev` on every chunk's merged options, so an alias beside the
    setting replaces it.

    Nothing else may set knitr's options at all. Quarto merges one level's `knitr` over another's with
    lodash's `mergeWith` (`mergeConfigs` in quarto-cli's src/core/config.ts), under which a value that
    is not a mapping, such as `knitr: true`, replaces the master's options outright instead of merging
    into them; refusing the key, rather than particular options under it, covers every form a level
    could give it. So each place below is held to setting no `knitr` key at the top level or under
    `format: pdf:`:
      1. a profile (`_quarto-<name>.yml` or `.yaml`) and the local configuration (`_quarto.yml.local`
         or `_quarto.yaml.local`), which Quarto merges into the master's configuration before it
         resolves any format (`mergeProfiles` in quarto-cli's src/project/project-profile.ts). A
         `format` or `format: pdf:` there that is not a mapping, `pdf: default` among them, would
         replace the master's whole PDF format the same way, so it is refused too. The language
         profiles other than English are generated from `_quarto-en.yml` and not checked in, so a
         fresh checkout holds them to it through their source;
      2. a directory's metadata (`_metadata.yml` or `_metadata.yaml`), which Quarto reads from the
         report's directory down to the document's (`directoryMetadataForInputFile` in quarto-cli's
         src/project/project-shared.ts) and resolves as a level of its own between the project and
         the document, reading `pdf: default` or `pdf: true` there as no setting
         (`formatFromMetadata` in src/config/metadata.ts);
      3. a document's own YAML, resolved the same way, which Quarto reads from every block in a .qmd
         or .Rmd outside HTML comments and fenced code, concatenated. The blocks are found with the
         expressions Quarto itself uses (`readYamlFromMarkdown` in quarto-cli's src/core/yaml.ts),
         since no parser reads a .qmd's metadata short of Quarto, and each is then parsed with
         powershell-yaml;
      4. a figure chunk's own options, a line of its own (`#| dev: png`) or a key in the chunk header
         (`{r name, dev = "png"}`), indented or not, matched by regex because R's parser cannot read
         a whole .qmd file. Quarto hands a chunk's `dev-args` to knitr as `dev.args` and its
         `fig-format` as `dev` (src/resources/rmd/hooks.R in quarto-cli), and knitr itself draws a
         chunk whose header sets `fig.format` with that device, so those names count too;
      5. R code that calls knitr's `opts_chunk$set()`, in the reports' sources and in reports/common,
         since such a call reaches past every file above. The reports set no chunk option that way,
         so any call is refused.
    Quarto's `fig-format` as a format option, rather than a knitr chunk option, is not checked: Quarto
    derives knitr's `dev` from it and then merges the knitr chunk options over it (`knitr_options` in
    quarto-cli's src/resources/rmd/execute.R), so it cannot displace the Cairo device.

    What this cannot see is Quarto itself ceasing to honour format-level knitr options; the
    NeoIPC-Reporting integration test that inspects a rendered Partner Report's fonts covers that.

    A figure of the Cairo device brings a transparency group, and LaTeX's graphics driver gives every
    PDF it includes another, so that the figure's object would hold the key `/Group` twice. The gate
    holds the LaTeX header of both reports to the line that turns the driver's group off.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/ReportFigureDevice.Tests.ps1
#>

BeforeDiscovery {
    $reports = @('Partner-Report', 'Reference-Report')
}

BeforeAll {
    Import-Module powershell-yaml -ErrorAction Stop
    $reportsDir = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..' 'reports')).Path

    # Names each figure-device chunk option, under any of its names, that a parsed Quarto
    # configuration sets at the top level or under `format: pdf:`.
    function Find-DeviceSetting {
        param([System.Collections.IDictionary] $Config)
        foreach ($scope in 'knitr', 'format.pdf.knitr') {
            $chunkOptions = $Config
            foreach ($key in $scope.Split('.') + 'opts_chunk') {
                $chunkOptions = if ($chunkOptions -is [System.Collections.IDictionary]) { $chunkOptions[$key] }
            }
            if ($chunkOptions -isnot [System.Collections.IDictionary]) { continue }
            foreach ($option in 'dev', 'dev.args', 'dev-args', 'fig.format', 'fig-format') {
                if ($chunkOptions.Contains($option)) { "$scope.opts_chunk.$option" }
            }
        }
    }

    # Names each place a parsed Quarto configuration sets knitr's options in any form. With -RawMerge,
    # for a file Quarto merges into the master's configuration before resolving formats, it also names
    # a `format` or `format: pdf:` that is not a mapping, which would replace the master's.
    function Find-KnitrSetting {
        param([System.Collections.IDictionary] $Config, [switch] $RawMerge)
        if ($Config.Contains('knitr')) { 'knitr' }
        if (-not $Config.Contains('format')) { return }
        $format = $Config['format']
        if ($format -isnot [System.Collections.IDictionary]) {
            if ($RawMerge) { 'format (not a mapping)' }
            return
        }
        if (-not $format.Contains('pdf')) { return }
        $pdf = $format['pdf']
        if ($pdf -is [System.Collections.IDictionary]) {
            if ($pdf.Contains('knitr')) { 'format.pdf.knitr' }
        } elseif ($RawMerge) {
            'format.pdf (not a mapping)'
        }
    }

    # The YAML Quarto reads from a .qmd or .Rmd, as one document, found the way quarto-cli's
    # readYamlFromMarkdown finds it.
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
}

Describe 'The <_> draws its PDF figures with the Cairo device in Noto Sans' -ForEach $reports {
    BeforeAll {
        $reportDir = Join-Path $reportsDir $_
    }

    It 'sets dev: cairo_pdf with the family Noto Sans in its _quarto.yml, and no other device option' {
        $config = Get-Content -Raw -LiteralPath (Join-Path $reportDir '_quarto.yml') | ConvertFrom-Yaml
        $chunkOptions = $config.format.pdf.knitr.opts_chunk
        $chunkOptions.dev | Should -Be 'cairo_pdf'
        $chunkOptions.'dev.args'.cairo_pdf.family | Should -Be 'Noto Sans'
        Find-DeviceSetting $config |
            Should -Be @('format.pdf.knitr.opts_chunk.dev', 'format.pdf.knitr.opts_chunk.dev.args')
    }

    # NEOIPC-COMPAT(graphics-transparency-group): see the Reference Report's _quarto.yml. The line has
    # to come after the package that loads the driver, which defines the two names.
    It 'turns off the transparency group of LaTeX''s graphics driver, after graphicx, since Cairo''s figures bring one' {
        $config = Get-Content -Raw -LiteralPath (Join-Path $reportDir '_quarto.yml') | ConvertFrom-Yaml
        $header = @($config.format.pdf.'include-in-header'.text -split '\r?\n' | ForEach-Object Trim)
        $driverGroupOff = '\makeatletter\let\Gread@transgrouptrue\Gread@transgroupfalse\makeatother'
        $header | Should -Contain $driverGroupOff
        $header.IndexOf($driverGroupOff) | Should -BeGreaterThan $header.IndexOf('\usepackage{graphicx}')
        $header | Should -Contain '\usepackage{graphicx}'
    }

    It 'has no profile or local configuration that sets knitr options or replaces the PDF format' {
        $profiles = Get-ChildItem -LiteralPath $reportDir -File |
            Where-Object Name -Match '^_quarto-.+\.ya?ml$|^_quarto\.ya?ml\.local$'
        $overrides = foreach ($file in $profiles) {
            $config = Get-Content -Raw -LiteralPath $file.FullName | ConvertFrom-Yaml
            if ($config -is [System.Collections.IDictionary]) {
                Find-KnitrSetting $config -RawMerge | ForEach-Object { "$($file.Name): $_" }
            }
        }
        $overrides | Should -BeNullOrEmpty
    }

    It 'has no directory metadata that sets knitr options' {
        $overrides = foreach ($file in Get-ChildItem -LiteralPath $reportDir -Recurse -Include '_metadata.yml', '_metadata.yaml') {
            $config = Get-Content -Raw -LiteralPath $file.FullName | ConvertFrom-Yaml
            if ($config -is [System.Collections.IDictionary]) {
                $name = [System.IO.Path]::GetRelativePath($reportDir, $file.FullName)
                Find-KnitrSetting $config | ForEach-Object { "${name}: $_" }
            }
        }
        $overrides | Should -BeNullOrEmpty
    }

    It 'has no document whose YAML sets knitr options' {
        $overrides = foreach ($file in Get-ChildItem -LiteralPath $reportDir -Recurse -Include '*.qmd', '*.Rmd') {
            $yaml = Get-DocumentYaml $file.FullName
            $config = if ($yaml) { ConvertFrom-Yaml $yaml }
            if ($config -is [System.Collections.IDictionary]) {
                Find-KnitrSetting $config | ForEach-Object { "$($file.Name): $_" }
            }
        }
        $overrides | Should -BeNullOrEmpty
    }

    It 'has no figure chunk that sets its own device or its arguments' {
        $chunkDevice = '^\s*#\|\s*(dev|dev[.-]args|fig-format|fig\.format)\s*:|^\s*`{3,}\s*\{r\b[^}]*\b(dev(\.args)?|fig\.format)\s*='
        $hits = Get-ChildItem -LiteralPath $reportDir -Recurse -Include '*.qmd', '*.Rmd' |
            Select-String -Pattern $chunkDevice |
            ForEach-Object { "$($_.Path | Split-Path -Leaf):$($_.LineNumber): $($_.Line.Trim())" }
        $hits | Should -BeNullOrEmpty
    }

    It 'has no R code that sets knitr chunk options' {
        $sources = @($reportDir, (Join-Path $reportsDir 'common')) |
            ForEach-Object { Get-ChildItem -LiteralPath $_ -Recurse -Include '*.qmd', '*.Rmd', '*.R' }
        $hits = $sources |
            Select-String -Pattern 'opts_chunk\s*\$\s*set\s*\(' |
            ForEach-Object { "$($_.Path | Split-Path -Leaf):$($_.LineNumber): $($_.Line.Trim())" }
        $hits | Should -BeNullOrEmpty
    }
}
