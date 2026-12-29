#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Pester gate holding every report's PDF font families to the reports' set.

.DESCRIPTION
    Every report renders with `documentclass: scrartcl`. KOMA-Script sets the
    title, the section headings, and the description labels in \sffamily, so
    the document's sans-serif family is the face every heading takes. Pandoc's
    LaTeX template passes the `sansfont` variable to fontspec as that family,
    as it passes `mainfont` and `monofont`; left unset, the heading face stays
    fontspec's Latin Modern Sans, which printed neither Greek nor Cyrillic in
    the reports' renders, and the missing glyph failed the PDF/A-4 check the
    reports declare.

    So each report's `_quarto.yml` must set `mainfont`, `sansfont`, and
    `monofont` under `format: pdf:`, each to one of the families the reports
    use — EB Garamond and Noto Sans, both SIL OFL. The gate checks these
    three keys and no other font setting. Beyond the master, it checks three
    levels: the profile or local configuration Quarto merges into the
    master's configuration, a directory's metadata, and a document's own
    YAML. In none of these levels may one of the three keys stand at its top
    level, directly under a format, or under a format's `variables:`, at any
    value; in the merged level, neither may `format` or `format: pdf:` be
    anything but a mapping, which would replace the master's PDF format
    outright. The file reads each with powershell-yaml; a check of a YAML
    file parses it rather than matching its text.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/ReportFontFamilies.Tests.ps1
#>

BeforeDiscovery {
    $reports = @(
        'Partner-Report',
        'Reference-Report',
        'Validation-Report',
        'Partner-Certificate',
        'Patient-Data-Report'
    )
}

BeforeAll {
    Import-Module powershell-yaml -ErrorAction Stop
    $reportsDir = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..' 'reports')).Path

    # The families the reports set as PDF fonts: EB Garamond for the serif body,
    # Noto Sans for the humanist sans of the headings and of the three reports
    # that set it as their body font.
    $fontFamilies = @('EB Garamond', 'Noto Sans')

    # Names each font key the master configuration of a report leaves unset, or
    # sets to a family the reports do not use.
    function Find-FontSetting {
        param([System.Collections.IDictionary] $Config)
        $pdf = $Config['format']
        $pdf = if ($pdf -is [System.Collections.IDictionary]) { $pdf['pdf'] }
        $pdf = if ($pdf -is [System.Collections.IDictionary]) { $pdf } else { @{} }
        foreach ($key in 'mainfont', 'sansfont', 'monofont') {
            if (-not $pdf.Contains($key) -or $pdf[$key] -isnot [string] -or -not $pdf[$key]) {
                "$key is not set"
            } elseif ($pdf[$key] -notin $fontFamilies) {
                "$key is `"$($pdf[$key])`", outside the reports' families"
            }
        }
    }

    # Names each font key a parsed Quarto configuration sets: at its top level,
    # which Quarto passes to Pandoc as document metadata that reaches the same
    # template variable; under any `format: <fmt>:`, beside the master's own;
    # or under that format's `variables:`, which Quarto sends as a Pandoc
    # defaults variable that outranks the metadata field. With -RawMerge, for a
    # file Quarto merges into the master's configuration, it also names a
    # `format` or `format: pdf:` that is not a mapping, which would replace the
    # master's PDF format outright.
    function Find-AnyFontSetting {
        param([System.Collections.IDictionary] $Config, [switch] $RawMerge)
        foreach ($key in 'mainfont', 'sansfont', 'monofont') {
            if ($Config.Contains($key)) { $key }
        }
        if (-not $Config.Contains('format')) { return }
        $format = $Config['format']
        if ($format -isnot [System.Collections.IDictionary]) {
            if ($RawMerge) { 'format (not a mapping)' }
            return
        }
        if ($RawMerge -and $format.Contains('pdf') -and
                $format['pdf'] -isnot [System.Collections.IDictionary]) {
            'format.pdf (not a mapping)'
        }
        foreach ($fmt in $format.Keys) {
            $fmtConfig = $format[$fmt]
            if ($fmtConfig -is [System.Collections.IDictionary]) {
                foreach ($key in 'mainfont', 'sansfont', 'monofont') {
                    if ($fmtConfig.Contains($key)) { "format.$fmt.$key" }
                    $variables = $fmtConfig['variables']
                    if ($variables -is [System.Collections.IDictionary] -and $variables.Contains($key)) {
                        "format.$fmt.variables.$key"
                    }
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
}

Describe ("The {0} sets its PDF fonts from the reports' families" -f '<_>') -ForEach $reports {
    BeforeAll {
        $reportDir = Join-Path $reportsDir $_
    }

    It 'sets mainfont, sansfont, and monofont to a family of the reports in its _quarto.yml' {
        $config = Get-Content -Raw -LiteralPath (Join-Path $reportDir '_quarto.yml') | ConvertFrom-Yaml
        Find-FontSetting $config | Should -BeNullOrEmpty
    }

    It 'has no profile or local configuration that sets a font' {
        $profiles = Get-ChildItem -LiteralPath $reportDir -File |
            Where-Object Name -Match "^_quarto-.+\.ya?ml`$|^_quarto\.ya?ml\.local`$"
        $overrides = foreach ($file in $profiles) {
            $config = Get-Content -Raw -LiteralPath $file.FullName | ConvertFrom-Yaml
            if ($config -is [System.Collections.IDictionary]) {
                Find-AnyFontSetting $config -RawMerge | ForEach-Object { "$($file.Name): $_" }
            }
        }
        $overrides | Should -BeNullOrEmpty
    }

    It 'has no directory metadata that sets a font' {
        $overrides = foreach ($file in Get-ChildItem -LiteralPath $reportDir -Recurse -Include '_metadata.yml', '_metadata.yaml') {
            $config = Get-Content -Raw -LiteralPath $file.FullName | ConvertFrom-Yaml
            if ($config -is [System.Collections.IDictionary]) {
                $name = [System.IO.Path]::GetRelativePath($reportDir, $file.FullName)
                Find-AnyFontSetting $config | ForEach-Object { "${name}: $_" }
            }
        }
        $overrides | Should -BeNullOrEmpty
    }

    It 'has no document whose YAML sets a font' {
        $overrides = foreach ($file in Get-ChildItem -LiteralPath $reportDir -Recurse -Include '*.qmd', '*.Rmd') {
            $yaml = Get-DocumentYaml $file.FullName
            $config = if ($yaml) { ConvertFrom-Yaml $yaml }
            if ($config -is [System.Collections.IDictionary]) {
                Find-AnyFontSetting $config | ForEach-Object { "$($file.Name): $_" }
            }
        }
        $overrides | Should -BeNullOrEmpty
    }
}

# The Patient-Data-Report prints free text typed by the entering person, so its
# PDF falls back to three families beyond Noto Sans for the signs of mathematics,
# of the symbol blocks, and for Devanagari. Without them each such sign prints
# as an empty box, silently, and the file fails the PDF/A-4 check the reports
# declare. A font of the list the machine lacks ends the render with a fatal
# error, which is why the reporting image installs all three; the render itself,
# not this gate, proves the glyphs.
Describe 'The Patient-Data-Report names the fallback families of its PDF' {
    It 'falls back to the three families that cover the signs Noto Sans lacks' {
        $quartoPath = Join-Path $reportsDir 'Patient-Data-Report' '_quarto.yml'
        $config = Get-Content -Raw -LiteralPath $quartoPath | ConvertFrom-Yaml
        $fallback = $config['format']['pdf']['mainfontfallback']
        $fallback | Should -Be @('Noto Sans Math:', 'Noto Sans Symbols 2:',
            'Noto Sans Devanagari:mode=harf')
    }
}
