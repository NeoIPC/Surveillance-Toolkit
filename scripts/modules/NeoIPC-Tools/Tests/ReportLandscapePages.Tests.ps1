#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Gates the landscape pages of the reports' PDF renders standing upright.

.DESCRIPTION
    The per-infection-agent table is wider than the portrait page, so the
    reports place it on a landscape page of its own. A page turned by the
    viewer keeps the running header and footer at the page edge the portrait
    page gave them, rotated with the text; a page that is itself landscape
    stands upright instead, header, footer, and text alike. A small document
    rendered with the Reference Report's own preamble holds that: the
    landscape pages carry no rotation, no text of them runs sideways, the
    funding statement and page number stand at the bottom and the header mark
    at the top of every one of them, the header and footer line up with the
    text the way they do on a portrait page, on a second landscape block as on
    the first, the footer keeps its place on every portrait and on every
    landscape page, nothing of the body touches either, a long table runs on
    over two of them, a page holds at least as much of the body as the
    portrait page does, the portrait pages before and after stand as they did,
    and the internal link leads onto a landscape page. A configuration check
    holds that the two reports handing a wide table a landscape page define
    both of the macros that switch the page between orientations, and define
    them alike, that no config names one without its pair, and that no report
    still turns its pages by the viewer. The render stays local, where Quarto
    and PyMuPDF are installed.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/ReportLandscapePages.Tests.ps1
#>

BeforeAll {
    Import-Module powershell-yaml -ErrorAction Stop

    $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..')).Path
    $script:ReportsRoot = Join-Path $script:RepoRoot 'reports'
    $script:ReferenceConfigPath = Join-Path $script:ReportsRoot 'Reference-Report' '_quarto.yml'
    $script:LogosDir = Join-Path $script:ReportsRoot 'logos'
    $script:FactsScript = Join-Path $PSScriptRoot 'pdf-page-facts.py'
    $script:Utf8NoBom = [System.Text.UTF8Encoding]::new($false)

    # The marks the small document puts into the running header and footer.
    $script:HeadMark = 'Headmark of the render'
    $script:FundingToken = 'Funding statement standing at the bottom of the page'

    # The small document's body: a portrait page with a link to the section,
    # the two fences of the report helper around a section holding a long
    # table over forty rows, a portrait page, a second landscape block of one
    # page, and a portrait page to close. The table gives the first landscape
    # block at least two pages, as the wide infectious-agent table does.
    function script:Get-SmallDocumentBody {
        $rows = 1..40 | ForEach-Object {
            ('Agentline {0:d2} with enough filler words to fill the row & {1:d2} \\' -f $_, $_)
        }
        $fence = [string][char]96 * 3
        @(
            'Portrait text before the landscape section, long enough to give'
            'the page its lines and to lead the reader to the jump below. See'
            'the [landscape section](#sec-landscape-agents) for the wide table.'
            ''
            "$fence{=latex}"
            '\IAlandscapeBegin'
            $fence
            ''
            '## Infectious agents across landscape pages {#sec-landscape-agents}'
            ''
            "$fence{=latex}"
            '\begin{longtable}{p{9cm}|r}'
            $rows
            '\end{longtable}'
            $fence
            ''
            'The table alone would end its lines at a column edge, so this'
            'paragraph fills the landscape line width from its first letter to'
            'its last, as the opening texts of a report section do beside the'
            'wide table: every line but the last reaches the right edge of the'
            'text block, so the header and the footer can be measured against'
            'that edge on a landscape page just as they are on a portrait one.'
            ''
            "$fence{=latex}"
            '\IAlandscapeEnd'
            $fence
            ''
            'Portrait text after the landscape pages, standing under the'
            'header and above the footer as it did before the wide table. This'
            'paragraph runs over several lines of ordinary words and their'
            'spaces, so that its justified lines reach the right edge of the'
            'text block, as the landscape paragraph above does.'
            ''
            "$fence{=latex}"
            '\IAlandscapeBegin'
            $fence
            ''
            'A report opens landscape pages more than once, so a second'
            'landscape block follows, whose paragraph fills the landscape line'
            'width as the one of the first block does: every line but the last'
            'reaches the right edge of the text block, which the header and the'
            'footer line up with on this page as on the landscape pages before.'
            ''
            "$fence{=latex}"
            '\IAlandscapeEnd'
            $fence
            ''
            'Portrait text after the second landscape block, standing under the'
            'header and above the footer as the portrait pages before it do.'
            'This paragraph runs over several lines of ordinary words and their'
            'spaces as well, so that its justified lines reach the right edge of'
            'the text block, as the paragraphs above do.'
        ) -join "`n"
    }

    # The small document's preamble: the Reference Report's own PDF format,
    # without its template partials and chunk device, the logos found through
    # a graphics path, and the header and footer marks of the test.
    function script:Get-SmallDocumentFrontMatter {
        $config = ConvertFrom-Yaml ([System.IO.File]::ReadAllText($script:ReferenceConfigPath))
        $pdf = $config.format.pdf
        $pdf.Remove('template-partials') | Out-Null
        $pdf.Remove('knitr') | Out-Null
        $logos = $script:LogosDir -replace '\\', '/'
        $marks = '\graphicspath{{' + $logos + '/}}' + "`n" +
            '\ohead{' + $script:HeadMark + '}' + "`n" +
            '\renewcommand{\FooterText}{' + $script:FundingToken + '}'
        $pdf['include-in-header'] = @{
            text = $pdf.'include-in-header'.text + "`n" + $marks
        }
        # The language loads babel, whose commands the preamble uses.
        $front = @{
            title = 'Landscape pages'
            lang = 'en'
            execute = @{ enabled = $false }
            format = @{ pdf = $pdf }
        }
        return '---' + "`n" + (ConvertTo-Yaml $front) + '---'
    }

    function script:Build-SmallDocument {
        param([string]$Directory)

        $mdPath = Join-Path $Directory 'landscape.md'
        $text = (Get-SmallDocumentFrontMatter) + "`n`n" + (Get-SmallDocumentBody) + "`n"
        [System.IO.File]::WriteAllText($mdPath, $text, $script:Utf8NoBom)

        $render = & quarto render $mdPath --to pdf 2>&1 | Out-String
        if ($LASTEXITCODE -ne 0) {
            $tail = ($render -split "`n" | Select-Object -Last 15) -join "`n"
            throw "quarto rendered the small document with exit code $LASTEXITCODE; the last lines were:`n$tail"
        }
        $pdfPath = Join-Path $Directory 'landscape.pdf'
        if (-not (Test-Path -LiteralPath $pdfPath)) {
            throw "quarto left no landscape.pdf where it renders to; the render output was:`n$render"
        }

        $facts = & python $script:FactsScript $pdfPath | Out-String
        if ($LASTEXITCODE -ne 0) {
            throw "the page facts script failed on the rendered document with exit code $LASTEXITCODE"
        }
        return ConvertFrom-Json $facts
    }
}

Describe 'The landscape pages of a report render' {
    BeforeAll {
        if (-not (Get-Command quarto -ErrorAction SilentlyContinue)) {
            $script:SkipReason = 'Quarto is not installed; only a render shows the pages'
        }
        elseif (-not (Get-Command python -ErrorAction SilentlyContinue)) {
            $script:SkipReason = 'Python is not installed; the page facts cannot be read'
        }
        elseif ((@(& python -c 'import pymupdf' 2>$null | Out-String).Trim() -ne '') -or ($LASTEXITCODE -ne 0)) {
            $script:SkipReason = 'PyMuPDF is not installed; the page facts cannot be read'
        }
        else {
            $script:Facts = Build-SmallDocument -Directory $TestDrive
            $script:Landscape = @($script:Facts.pages | Where-Object { $_.width -gt $_.height } | Sort-Object number)
            $script:Portrait = @($script:Facts.pages | Where-Object { $_.width -le $_.height } | Sort-Object number)
            # The landscape pages of each block: a page that does not follow
            # the landscape page before it opens the next block.
            $script:Blocks = [System.Collections.Generic.List[System.Collections.Generic.List[object]]]::new()
            foreach ($page in $script:Landscape) {
                if ($script:Blocks.Count -eq 0 -or $page.number -ne ($script:Blocks[-1][-1].number + 1)) {
                    $script:Blocks.Add([System.Collections.Generic.List[object]]::new())
                }
                $script:Blocks[-1].Add($page)
            }
            $script:PortraitAfter = $script:Portrait |
                Where-Object { $_.number -gt $script:Landscape[-1].number } | Select-Object -First 1

            # The body of a page: everything but the header mark, the funding
            # statement, and the page number, which separate the header and
            # footer bands from it.
            $script:BodyOf = {
                param($page)
                @(($page.lines | Where-Object {
                    $_.text -notlike ('*' + $script:HeadMark + '*') -and
                    $_.text -notlike ('*' + $script:FundingToken + '*') -and
                    $_.text -notmatch '^\d+$'
                }))
            }
            $script:FooterOf = {
                param($page)
                $funding = @($page.lines | Where-Object { $_.text -like ('*' + $script:FundingToken + '*') })
                $bottom = ($funding | Measure-Object -Property y0 -Minimum).Minimum
                if ($null -eq $bottom) {
                    throw "page $($page.number) carries no funding statement, so its footer cannot be located"
                }
                @($funding + @($page.lines | Where-Object {
                    $_.text -match '^\d+$' -and $_.y0 -ge $bottom - 4
                }))
            }
        }
    }

    It 'gives the landscape pages no page rotation' {
        if ($script:SkipReason) {
            Set-ItResult -Skipped -Because $script:SkipReason
            return
        }
        $script:Blocks.Count | Should -Be 2 `
            -Because 'the landscape pages of one long table follow one another, and the second block stands apart from them'
        $script:Blocks[0].Count | Should -BeGreaterOrEqual 2 `
            -Because 'the long table must run on over a landscape page the way the infectious-agent table does'
        foreach ($page in $script:Landscape) {
            $page.rotation | Should -Be 0 `
                -Because "landscape page $($page.number) is a landscape page itself, not a portrait page turned by the viewer"
        }
    }

    It 'rotates no text on a landscape page' {
        if ($script:SkipReason) {
            Set-ItResult -Skipped -Because $script:SkipReason
            return
        }
        foreach ($page in $script:Landscape) {
            foreach ($line in $page.lines) {
                [Math]::Abs($line.dir[1]) | Should -BeLessThan 0.01 `
                    -Because "the text '$($line.text)' on landscape page $($page.number) stands upright, along the wide page"
            }
        }
    }

    It 'stands the footer at the bottom of every landscape page' {
        if ($script:SkipReason) {
            Set-ItResult -Skipped -Because $script:SkipReason
            return
        }
        foreach ($page in $script:Landscape) {
            $funding = @($page.lines | Where-Object { $_.text -like ('*{0}*' -f $script:FundingToken) })
            $funding.Count | Should -Be 1 -Because "the funding statement stands on landscape page $($page.number)"
            $funding[0].y0 | Should -BeGreaterThan (0.7 * $page.height) `
                -Because 'the funding statement stands at the bottom, where the portrait footer stands'
            $marks = @($page.lines | Where-Object { $_.text -match '^\d+$' -and $_.y0 -ge $funding[0].y0 - 4 })
            $marks.Count | Should -BeGreaterOrEqual 1 `
                -Because "the page number stands in the footer band of landscape page $($page.number)"
        }
    }

    It 'stands the header above the text of every landscape page' {
        if ($script:SkipReason) {
            Set-ItResult -Skipped -Because $script:SkipReason
            return
        }
        foreach ($page in $script:Landscape) {
            $head = @($page.lines | Where-Object { $_.text -like ('*{0}*' -f $script:HeadMark) })
            $head.Count | Should -Be 1 -Because "the header mark stands on landscape page $($page.number)"
            $body = & $script:BodyOf $page
            $head[0].y1 | Should -BeLessThan ((($body | Measure-Object -Property y0 -Minimum).Minimum) - 1) `
                -Because 'the header stands above the body, clear of it, as it does on a portrait page'
        }
    }

    It 'lines the header and footer up with the text' {
        if ($script:SkipReason) {
            Set-ItResult -Skipped -Because $script:SkipReason
            return
        }
        # On the landscape page of each block that carries the paragraph and on
        # the portrait page after them, the same two distances must stand: the
        # funding statement begins as far right of the text's left edge as the
        # hspace inside the footer field gives it, and the header mark ends as
        # far from the body's right edge as it does on the portrait page. The
        # relation is measured on the pages with the paragraph, the last of
        # their block, whose justified lines reach the text's right edge; a
        # page holding only the long table ends its body at a column edge.
        $relation = {
            param($page)
            $body = & $script:BodyOf $page
            $funding = $page.lines | Where-Object { $_.text -like ('*{0}*' -f $script:FundingToken) } |
                Select-Object -First 1
            $head = $page.lines | Where-Object { $_.text -like ('*{0}*' -f $script:HeadMark) } |
                Select-Object -First 1
            return @{
                fundingOffset = $funding.x0 - (($body | Measure-Object -Property x0 -Minimum).Minimum)
                headEnd = $head.x1 - (($body | Measure-Object -Property x1 -Maximum).Maximum)
            }
        }
        $onPortrait = & $relation $script:PortraitAfter
        # The hspace of 1.73 cm inside the footer field is 49 pt; the whole
        # hspace must stand between the text's left edge and the funding
        # statement's first glyph, and nothing wider than the field's margin.
        $onPortrait.fundingOffset | Should -BeGreaterOrEqual 44 `
            -Because 'the footer field starts at the text''s left edge on a portrait page, the hspace inside it the only offset'
        $onPortrait.fundingOffset | Should -BeLessOrEqual 54 `
            -Because 'the funding statement starts no further right than the hspace of 1.73 cm reaches'
        foreach ($block in $script:Blocks) {
            $onLandscape = & $relation $block[-1]
            [Math]::Abs($onLandscape.fundingOffset - $onPortrait.fundingOffset) | Should -BeLessThan 2 `
                -Because "the footer field of landscape page $($block[-1].number) starts at the text's left edge as the portrait one does"
            [Math]::Abs($onLandscape.headEnd - $onPortrait.headEnd) | Should -BeLessThan 3 `
                -Because "the header line of landscape page $($block[-1].number) is as wide as the text, as the portrait one is"
        }
    }

    It 'keeps the footer in one place on the pages of each orientation' {
        if ($script:SkipReason) {
            Set-ItResult -Skipped -Because $script:SkipReason
            return
        }
        # The place of a page's footer: where the funding statement begins and
        # stands, and where the page number ends, which is the footer's right
        # edge.
        $placeOf = {
            param($page)
            $footer = & $script:FooterOf $page
            $funding = $footer | Where-Object { $_.text -like ('*{0}*' -f $script:FundingToken) } | Select-Object -First 1
            $mark = $footer | Where-Object { $_.text -match '^\d+$' } | Select-Object -First 1
            @{ left = $funding.x0; top = $funding.y0; right = $mark.x1 }
        }
        foreach ($orientation in 'portrait', 'landscape') {
            $pages = $orientation -eq 'portrait' ? $script:Portrait : $script:Landscape
            $pages.Count | Should -BeGreaterOrEqual 3 -Because 'the document holds pages before, between, and after its two blocks'
            $first = & $placeOf $pages[0]
            foreach ($page in $pages | Select-Object -Skip 1) {
                $place = & $placeOf $page
                foreach ($edge in 'left', 'top', 'right') {
                    [Math]::Abs($place.$edge - $first.$edge) | Should -BeLessThan 1 `
                        -Because "the $edge edge of the footer on page $($page.number) stands where page $($pages[0].number) has it"
                }
            }
        }
    }

    It 'lets no body text touch the header or the footer' {
        if ($script:SkipReason) {
            Set-ItResult -Skipped -Because $script:SkipReason
            return
        }
        foreach ($page in $script:Landscape) {
            $body = & $script:BodyOf $page
            $footer = & $script:FooterOf $page
            (($body | Measure-Object -Property y1 -Maximum).Maximum) |
                Should -BeLessThan (($footer | Measure-Object -Property y0 -Minimum).Minimum) `
                -Because "the body of landscape page $($page.number) ends above the footer with room left"
        }
    }

    It 'gives a landscape page as much body as the portrait page holds' {
        if ($script:SkipReason) {
            Set-ItResult -Skipped -Because $script:SkipReason
            return
        }
        $first = $script:Landscape[0]
        $body = & $script:BodyOf $first
        $span = (($body | Measure-Object -Property y1 -Maximum).Maximum) -
            (($body | Measure-Object -Property y0 -Minimum).Minimum)
        $span | Should -BeGreaterOrEqual 425 `
            -Because 'the 30 mm margins of the landscape block leave about 150 mm of body for the table, clear of the header and the footer'
    }

    It 'leaves the portrait pages before and after as they were' {
        if ($script:SkipReason) {
            Set-ItResult -Skipped -Because $script:SkipReason
            return
        }
        $firstLandscape = $script:Landscape[0].number
        $before = $script:Facts.pages | Where-Object { $_.number -eq ($firstLandscape - 1) }
        $after = $script:PortraitAfter
        foreach ($page in @($before) + @($after)) {
            $page | Should -Not -BeNullOrEmpty -Because 'the landscape block stands between portrait pages'
            $page.rotation | Should -Be 0 -Because "portrait page $($page.number) keeps its own orientation"
            $page.width | Should -BeLessThan $page.height `
                -Because "the page $($page.number) beside the landscape pages stands portrait"
            @($page.lines | Where-Object { $_.text -like ('*{0}*' -f $script:FundingToken) }).Count |
                Should -Be 1 -Because "portrait page $($page.number) still carries the funding statement in its footer"
        }
        # The page before the block is the title page, which stands plain
        # without a header; the header mark holds for the page after it.
        @($after.lines | Where-Object { $_.text -like ('*{0}*' -f $script:HeadMark) }).Count |
            Should -Be 1 -Because "portrait page $($after.number) after the block carries the header mark again"
    }

    It 'leads the internal link onto a landscape page' {
        if ($script:SkipReason) {
            Set-ItResult -Skipped -Because $script:SkipReason
            return
        }
        $landscapeNumbers = @($script:Landscape | ForEach-Object { $_.number })
        $led = $false
        foreach ($page in $script:Facts.pages) {
            foreach ($link in $page.links) {
                if ($landscapeNumbers -contains ($link.to + 1)) { $led = $true }
            }
        }
        $led | Should -BeTrue -Because 'a link into the landscape section lands on its landscape page'
    }
}

Describe 'The landscape pages configuration of the reports' {
    It 'defines both landscape macros in the reports that hand their fences' {
        # The two reports whose wide table takes a landscape page define both
        # macros in their preamble; no config that names one may lack its pair.
        $macroReports = @('Reference-Report', 'Partner-Report')
        # The render above takes the Reference Report's macros alone, so the
        # Partner Report's must be the same lines for it to stand for both.
        $macrosOf = @{}
        foreach ($report in $macroReports) {
            $configPath = Join-Path $script:ReportsRoot $report '_quarto.yml'
            $config = ConvertFrom-Yaml ([System.IO.File]::ReadAllText($configPath))
            $headerText = $config.format.pdf.'include-in-header'.text
            $headerText | Should -Match '\\IAlandscapeBegin' `
                -Because "$report opens landscape pages, and the macro of that name must stand in its preamble"
            $headerText | Should -Match '\\IAlandscapeEnd' `
                -Because "$report closes landscape pages, and the macro of that name must stand beside its pair"
            $macrosOf[$report] = [regex]::Match($headerText,
                '(?ms)^\\newlength\{\\IAportraitfootskip\}.*?^\\newcommand\{\\IAlandscapeEnd\}\{%\r?\n.*?^\}').Value
            $macrosOf[$report] | Should -Not -BeNullOrEmpty -Because "the lines of $report's two macros must be found to be compared"
        }
        $macrosOf['Partner-Report'] | Should -BeExactly $macrosOf['Reference-Report'] `
            -Because 'the two reports switch their pages with the same lines'

        $configPaths = @(Get-ChildItem -LiteralPath $script:ReportsRoot -Filter '_quarto.yml' -File -Recurse)
        $configPaths.Count | Should -BeGreaterThan 0 -Because 'the reports live under reports/'
        foreach ($configPath in $configPaths) {
            $config = ConvertFrom-Yaml -ErrorAction Stop ([System.IO.File]::ReadAllText($configPath))
            $headerText = $config.format.pdf.'include-in-header'.text
            if ($null -ne $headerText -and $headerText -match '\\IAlandscapeBegin') {
                $headerText | Should -Match '\\IAlandscapeEnd' `
                    -Because "$($configPath.Directory.Name) names the opening macro, whose pair must stand in the same preamble"
            }
            if ($null -ne $headerText -and $headerText -match '\\IAlandscapeEnd') {
                $headerText | Should -Match '\\IAlandscapeBegin' `
                    -Because "$($configPath.Directory.Name) names the closing macro, whose pair must stand in the same preamble"
            }
        }
    }

    It 'turns no page by the viewer anywhere under reports' {
        $sources = @(Get-ChildItem -Path $script:ReportsRoot -File -Recurse `
            -Include '*.R', '*.qmd', '*.yml', '*.yaml', '*.lua', '*.tex', '*.md')
        $turning = @($sources | Where-Object {
            ([System.IO.File]::ReadAllText($_.FullName)) -match 'pdflscape|\\begin\{landscape\}|\\end\{landscape\}'
        })
        # The count, not the names, because an empty pipeline leaves `Should`
        # without a value to bind; the Because names what a positive count
        # shows in the test output above it.
        $turning.Count | Should -Be 0 `
            -Because 'no file under reports turns a page by the viewer; the names above, if any, are the offenders'
    }
}
