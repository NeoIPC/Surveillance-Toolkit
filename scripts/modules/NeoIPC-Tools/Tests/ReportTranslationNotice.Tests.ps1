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
    It 'prints a name as it stands' {
        if (-not $script:CanRender) { Set-ItResult -Skipped -Because 'R, Quarto, or LuaLaTeX is not installed'; return }
        $names = "Bo `"Bob`" O'Neil--Lee", 'J. R. Smith...', "D'Arc-'t", '*a_b* [c] #1 $2 {names} \x ~y^ `z`', 'Олексій Ґудзь',
            'Bo ,,Bob'''' <<Lee>> ``Al`` !`a? ?`b!', "M.ª Ɔbɛ D´Arc Ann`u{2011}Lee Jo–Ann—Al",
            "Bo `u{201C}Bob`u{201D} ‘Al’ `u{201E}Lee`u{201C} «Jo» … D’Arc", "Bo ‘‘Bob’’"
        $folder = (New-Item -ItemType Directory -Path (Join-Path $TestDrive 'names')).FullName
        foreach ($place in 0..($names.Count - 1)) {
            $own = (New-Item -ItemType Directory -Path (Join-Path $folder $place)).FullName
            [System.IO.File]::WriteAllText((Join-Path $own '_translations.yaml'), "corrections_url: `"https://example.org/`"`nlanguages:`n  de:`n    reviewed: false`n")
            $quoted = $names[$place].Replace('\', '\\').Replace('"', '\"')
            [System.IO.File]::WriteAllText((Join-Path $own 'translators.de.yaml'), "improved_by_people: true`ncontributors:`n  - `"$quoted`"`n")
        }
        $script = Join-Path $folder 'print.R'
        [System.IO.File]::WriteAllText($script, (@(
                    'source("helpers.R")'
                    'source("translation-notice.R")'
                    'folder <- commandArgs(TRUE)[[1L]]'
                    'sR <- yaml::read_yaml("../translation-notice.yaml")'
                    'for (format in c("html", "latex")) {'
                    '  knitr::opts_knit$set(rmarkdown.pandoc.to = format)'
                    "  notices <- vapply(0:$($names.Count - 1), function(place)"
                    '    translation_notice(sR, "de", names = TRUE, dir = file.path(folder, place))$long, "")'
                    '  writeLines(enc2utf8(paste0(notices, "\n")), file.path(folder, paste0(format, ".md")), useBytes = TRUE)'
                    '}'
                ) -join "`n"))
        Push-Location $script:Common
        try {
            $said = & Rscript --vanilla $script $folder 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0 -Because $said
        } finally {
            Pop-Location
        }
        # Into a file, since Quarto's Pandoc loses output that it writes into a pipe.
        $filter = Join-Path $script:Common '..' 'filters' 'pandoc-quotes.lua'
        foreach ($format in 'html', 'latex') {
            & quarto pandoc --from markdown --to $format --wrap=none --metadata lang=de --lua-filter $filter -o (Join-Path $folder "notice.$format") (Join-Path $folder "$format.md")
            $LASTEXITCODE | Should -Be 0
        }
        $html = foreach ($paragraph in [regex]::Matches([System.IO.File]::ReadAllText((Join-Path $folder 'notice.html')), '(?s)<p>(.*?)</p>')) {
            [System.Net.WebUtility]::HtmlDecode($paragraph.Groups[1].Value -replace '<[^>]+>')
        }

        # For the PDF, the signs as the text font sets them, whose ligatures turn a bare quotation mark into a curly one.
        # They go into a file, since MiKTeX breaks the lines of the log after 79 characters whatever limit it is given.
        [System.IO.File]::WriteAllText((Join-Path $folder 'set.tex'), (@(
                    '\documentclass{article}\usepackage{fontspec}\usepackage{hyperref}'
                    '\IfFontExistsTF{EB Garamond}{}{\typeout{NO FONT}\stop}\setmainfont{EB Garamond}'
                    '\directlua{luatexbase.add_to_callback("post_linebreak_filter", function(head)'
                    '  local text = ""'
                    '  local function read(list) for item in node.traverse(list) do'
                    '    if item.id == node.id("glyph") then text = text .. utf8.char(item.char)'
                    '    elseif item.id == node.id("glue") and item.width > 0 then text = text .. " "'
                    '    elseif item.id == node.id("disc") and item.replace then read(item.replace)'
                    '    elseif item.id == node.id("hlist") and item.head then read(item.head) end end end'
                    '  read(head) signs:write(text, string.char(10)) return true end, "read")'
                    '  signs = io.open("signs.txt", "wb")}'
                    # Each notice on one line, so that no space is lost at the end of one.
                    '\begin{document}\hsize5000pt\parindent0pt'
                    [System.IO.File]::ReadAllText((Join-Path $folder 'notice.latex'))
                    '\par\directlua{signs:close()}\end{document}') -join "`n"))
        Push-Location $folder
        try {
            $said = & lualatex -interaction=nonstopmode set.tex 2>&1 | Out-String
            $code = $LASTEXITCODE
        } finally {
            Pop-Location
        }
        $prints = [ordered]@{ HTML = $html }
        if ($said -notmatch 'NO FONT') {
            $code | Should -Be 0 -Because $said
            $prints.PDF = [System.IO.File]::ReadAllLines((Join-Path $folder 'signs.txt'))
        }

        $wrong = foreach ($format in $prints.Keys) {
            $prints[$format] | Should -HaveCount $names.Count -Because "the $format has a notice for each name"
            foreach ($place in 0..($names.Count - 1)) {
                $stop = $names[$place].EndsWith('.') ? '' : '.'
                $line = $prints[$format][$place]
                if (-not $line.Contains("human contributors: $($names[$place])$stop No", [StringComparison]::Ordinal)) {
                    "$($names[$place]) in the ${format}: $line"
                }
            }
        }
        $wrong | Should -BeNullOrEmpty
        if ($prints.Count -eq 1) { Set-ItResult -Skipped -Because 'EB Garamond is not installed, so only the HTML was looked at' }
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
