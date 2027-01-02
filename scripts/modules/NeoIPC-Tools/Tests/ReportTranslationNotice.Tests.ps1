#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Gates that the notice on a report's translation prints names as they stand, and that the line above it stands on
    its page.

.DESCRIPTION
    A name in the notice is a person's, so Pandoc may set none of its signs in another way, as it sets the quotation
    marks, apostrophes, and hyphens of a text.

    The notice closes the PDF of a translated Partner Report, Validation Report, and Patient Data Report, wherever on
    a page the text before it ends, and a line sets it off from that text. The reports' own function writes both
    here, and LuaLaTeX sets them beneath texts of growing height, each part writing its page to the log as the
    page goes out. The test skips where R, Quarto, or LuaLaTeX is absent.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/ReportTranslationNotice.Tests.ps1
#>

BeforeAll {
    $script:Common = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..' 'reports' 'common')).Path
    $script:CanRender = @('Rscript', 'quarto', 'lualatex').Where({ -not (Get-Command $_ -ErrorAction SilentlyContinue) }).Count -eq 0
}

Describe 'The notice that closes a translated report' {
    It 'prints the name <_> as it stands' -ForEach @(
        "Bo `"Bob`" O'Neil--Lee", 'J. R. Smith...', "D'Arc-'t", '*a_b* [c] #1 $2 {names} \x ~y^ `z`', 'Олексій Ґудзь'
    ) {
        if (-not $script:CanRender) { Set-ItResult -Skipped -Because 'R, Quarto, or LuaLaTeX is not installed'; return }
        $folder = (New-Item -ItemType Directory -Path (Join-Path $TestDrive (New-Guid))).FullName
        [System.IO.File]::WriteAllText((Join-Path $folder '_translations.yaml'), "corrections_url: `"https://example.org/`"`nlanguages:`n  de:`n    reviewed: false`n")
        $quoted = $_.Replace('\', '\\').Replace('"', '\"')
        [System.IO.File]::WriteAllText((Join-Path $folder 'translators.de.yaml'), "improved_by_people: true`ncontributors:`n  - `"$quoted`"`n")
        $script = Join-Path $folder 'print.R'
        [System.IO.File]::WriteAllText($script, (@(
                    'source("helpers.R")'
                    'source("translation-notice.R")'
                    'notice <- translation_notice(yaml::read_yaml("../translation-notice.yaml"), "de", names = TRUE, dir = commandArgs(TRUE)[[1L]])'
                    'writeLines(enc2utf8(notice$long), file.path(commandArgs(TRUE)[[1L]], "notice.md"), useBytes = TRUE)'
                ) -join "`n"))
        $filter = Join-Path $script:Common '..' 'filters' 'pandoc-quotes.lua'
        Push-Location $script:Common
        try {
            $said = & Rscript --vanilla $script $folder 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0 -Because $said
        } finally {
            Pop-Location
        }
        # Into a file, since Quarto's Pandoc loses output that it writes into a pipe.
        $html = Join-Path $folder 'notice.html'
        & quarto pandoc --from markdown --to html --wrap=none --metadata lang=de --lua-filter $filter -o $html (Join-Path $folder 'notice.md')
        $LASTEXITCODE | Should -Be 0
        $text = [System.Net.WebUtility]::HtmlDecode(([System.IO.File]::ReadAllText($html) -replace '<[^>]+>'))
        $stop = $_.EndsWith('.') ? '' : '.'
        $text.Contains("came from human contributors: $_$stop No expert", [StringComparison]::Ordinal) | Should -BeTrue -Because $text
    }

    It 'has its line above it on every page it can begin on' {
        if (-not $script:CanRender) { Set-ItResult -Skipped -Because 'R, Quarto, or LuaLaTeX is not installed'; return }
        $printing = @(
            'source("helpers.R")'
            'source("translation-notice.R")'
            'print_translation_notice(list(long = paste(rep("Unofficial translation.", 20L), collapse = " "), url = "https://example.org/"), latex = TRUE)'
        ) -join "`n"
        $script = Join-Path $TestDrive 'print.R'
        [System.IO.File]::WriteAllText($script, $printing)
        Push-Location $script:Common
        try {
            $markdown = (& Rscript --vanilla $script) -join "`n"
            $LASTEXITCODE | Should -Be 0
        } finally {
            Pop-Location
        }
        $latex = ($markdown | & quarto pandoc --from markdown --to latex) -join "`n"
        $LASTEXITCODE | Should -Be 0
        $latex | Should -Match '\\rule' -Because 'the line is what the test looks for'

        $source = @(
            '\documentclass[a4paper,10pt,parskip=half]{scrartcl}'
            '\usepackage[margin=25mm,heightrounded]{geometry}'
            # Within the line that it marks, since TeX can end a page beneath a mark between two.
            '\newcommand\marked[1]{\leavevmode\write-1{MARK \place\space #1 PAGE \thepage.}}'
            '\let\setrule\rule'
            '\renewcommand\rule{\marked{line}\setrule}'
            '\begin{document}'
            foreach ($height in 560..700) {
                "\clearpage\setcounter{page}{1}\gdef\place{$height}\noindent\vbox to ${height}pt{\hrule\vfil\hrule}\par"
                $latex -replace 'Unofficial', '\marked{notice}Unofficial'
            }
            '\end{document}'
        ) -join "`n"
        [System.IO.File]::WriteAllText((Join-Path $TestDrive 'notice.tex'), $source)
        Push-Location $TestDrive
        try {
            $said = & lualatex -interaction=nonstopmode notice.tex 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0 -Because $said
        } finally {
            Pop-Location
        }
        $log = [System.IO.File]::ReadAllText((Join-Path $TestDrive 'notice.log'))
        $pages = [regex]::Matches($log, 'MARK (\d+) (\w+) PAGE (\d+)\.') | ForEach-Object {
            [pscustomobject]@{ Height = [int]$_.Groups[1].Value; Part = $_.Groups[2].Value; Page = [int]$_.Groups[3].Value }
        } | Group-Object Height
        $pages | Should -HaveCount 141
        $first = foreach ($place in $pages) {
            $line = $place.Group.Where({ $_.Part -eq 'line' })
            $line | Should -HaveCount 1
            $begins = $place.Group.Where({ $_.Part -eq 'notice' })[0].Page
            $begins | Should -Be $line[0].Page -Because "the text above is $($place.Name) pt high"
            $begins
        }
        $first | Select-Object -Unique | Should -Be 1, 2 -Because 'the heights go over the end of the page'
    }
}
