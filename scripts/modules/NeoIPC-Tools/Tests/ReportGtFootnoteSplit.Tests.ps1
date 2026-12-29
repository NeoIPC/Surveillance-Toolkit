#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Gates the reports' repair that lets gt's source note divide across pages.

.DESCRIPTION
    gt writes a footnoted longtable's source note as a minipage of the full
    text width, an unbreakable box: where the table ends near a page foot, the
    whole note block jumps to the next page and leaves the space under the
    table empty. The repository filter replaces that box's environment with a
    group of its own, ends every note line gt divides with a forced break as a
    paragraph of its own without the document's paragraph space, and carries
    widow and club penalties in the group, so no page tears one line out of a
    note's head or foot; a note of four lines or more still divides between
    pages, and a note of a single line can still move whole. A small render
    holds the repair on gt's note under a longtable, both as separate raw
    blocks and fenced whole, and the hand-written wider shapes — a narrower
    minipage, two note blocks in one, a note holding a minipage of its own, a
    note opening before the longtable closes, and a note under a plain table —
    stay untouched. A compiled render holds four notes of two, two, three, and
    one lines whole on one page and the formula inside its note, for a table
    of each of eight calibrated lengths, several of which carry the note block
    across a page's foot without a note itself dividing.
    A configuration check holds every report that lists the sibling footnote
    filter to list this one too. The render tests stay local where Quarto is
    absent.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/ReportGtFootnoteSplit.Tests.ps1
#>

BeforeAll {
    Import-Module powershell-yaml -ErrorAction Stop

    $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..')).Path
    $script:ReportsRoot = Join-Path $script:RepoRoot 'reports'
    $script:FilterPath = Join-Path $script:ReportsRoot 'filters' 'split-gt-footnote-block.lua'
    $script:FactsScript = Join-Path $PSScriptRoot 'pdf-page-facts.py'
    $script:Utf8NoBom = [System.Text.UTF8Encoding]::new($false)

    # The LaTeX of a footnoted gt table as the reports' chunks hand it on.  The
    # verbatim chunk output reaches pandoc's reader as separate raw blocks per
    # LaTeX environment, the source-note minipage its own block directly after
    # the longtable.
    $script:GtFootnoteLatex = @(
        '```{=latex}'
        '\begin{longtable}{@{\extracolsep{\fill}}l|r@{}}'
        'Alpha & 11 \\'
        '\end{longtable}'
        '```'
        ''
        '```{=latex}'
        '\begin{minipage}{\linewidth}'
        '\vspace{.05em}'
        'A limit note.\\'
        '\end{minipage}'
        '```'
    ) -join "`n"

    # The same table fenced whole: one raw block holding the longtable and the
    # note, the shape an author's ```{=latex}` fence or an inline chunk hands
    # pandoc as one block.
    $script:GtWholeTableLatex = @(
        '```{=latex}'
        '\begin{longtable}{@{\extracolsep{\fill}}l|r@{}}'
        'Alpha & 11 \\'
        '\end{longtable}'
        ''
        '\begin{minipage}{\linewidth}'
        '\vspace{.05em}'
        'A limit note.\\'
        '\end{minipage}'
        '```'
    ) -join "`n"

    # A whole fenced block holding a longtable and two full-width note blocks
    # beside one another, the shape of hand-written LaTeX rather than of one gt
    # table.
    $script:TwoNotesWholeTableLatex = @(
        '```{=latex}'
        '\begin{longtable}{@{\extracolsep{\fill}}l|r@{}}'
        'Alpha & 11 \\'
        '\end{longtable}'
        ''
        '\begin{minipage}{\linewidth}'
        'One note.\\'
        '\end{minipage}'
        ''
        '\begin{minipage}{\linewidth}'
        'Another note.\\'
        '\end{minipage}'
        '```'
    ) -join "`n"

    # A whole fenced block whose full-width note block holds a minipage of its
    # own: one gt table's note never does, and the filter takes such hand-written
    # LaTeX for what it is.
    $script:NestedNoteWholeTableLatex = @(
        '```{=latex}'
        '\begin{longtable}{@{\extracolsep{\fill}}l|r@{}}'
        'Alpha & 11 \\'
        '\end{longtable}'
        ''
        '\begin{minipage}{\linewidth}'
        'A note that holds \begin{minipage}{0.5\linewidth}a narrow block\end{minipage} inside.'
        '\end{minipage}'
        '```'
    ) -join "`n"

    # A whole fenced block whose note block opens before the longtable, so a
    # repair keyed on the closed table ahead of it would tear the shape apart.
    $script:NoteBeforeTableWholeTableLatex = @(
        '```{=latex}'
        '\begin{minipage}{\linewidth}'
        'A limit note.\\'
        '\end{minipage}'
        ''
        '\begin{longtable}{@{\extracolsep{\fill}}l|r@{}}'
        'Alpha & 11 \\'
        '\end{longtable}'
        '```'
    ) -join "`n"

    # The same note as gt writes it without the longtable: the note's full-width
    # minipage stands inside a plain table float, where the float itself keeps
    # the note from dividing and the shape is not the one the reports leave on a
    # page's foot.
    $script:GtTabularNoteLatex = @(
        '```{=latex}'
        '\begin{table}'
        '\begin{tabular*}{\linewidth}{@{\extracolsep{\fill}}l|r}'
        'Alpha & 11 \\'
        '\end{tabular*}'
        '\begin{minipage}{\linewidth}'
        '\vspace{.05em}'
        'A limit note.\\'
        '\end{minipage}'
        '\end{table}'
        '```'
    ) -join "`n"

    function script:Invoke-LatexRender {
        param(
            [string]$Directory,
            [string]$Name,
            [string]$Body
        )

        $mdPath = Join-Path $Directory "$Name.md"
        $frontMatter = @(
            '---'
            'title: "Small"'
            'format: markdown'
            'execute:'
            '  enabled: false'
            '---'
        ) -join "`n"
        [System.IO.File]::WriteAllText($mdPath, $frontMatter + "`n`n" + $Body + "`n", $script:Utf8NoBom)

        $render = & quarto render $mdPath --to latex --lua-filter $script:FilterPath 2>&1 | Out-String
        $renderTail = ($render -split "`n" | Select-Object -Last 12) -join "`n"
        $LASTEXITCODE | Should -Be 0 -Because "the filter must accept a small LaTeX document; the last lines were:`n$renderTail"
        return [System.IO.File]::ReadAllText((Join-Path $Directory "$Name.tex"))
    }
}

Describe 'The source-note block filter' {
    BeforeAll {
        if (-not (Get-Command quarto -ErrorAction SilentlyContinue)) {
            $script:QuartoMissing = $true
        }
    }

    It 'takes gt''s note box open so the note can divide' {
        if ($script:QuartoMissing) {
            Set-ItResult -Skipped -Because 'Quarto is not installed; only the render itself shows the box'
            return
        }

        $scratch = Join-Path $TestDrive 'gt'
        New-Item -ItemType Directory -Path $scratch | Out-Null
        $tex = Invoke-LatexRender -Directory $scratch -Name 'note' -Body $script:GtFootnoteLatex

        $boxes = ([regex]::Matches($tex, [regex]::Escape('\begin{minipage}{\linewidth}'))).Count
        $boxes | Should -Be 0 -Because 'the note under a longtable must stop standing in a box that no page can break'
        $tex | Should -Match 'A limit note\.\\par\r?\n\\par\}' `
            -Because 'each note ends as a paragraph of its own, the way the minipage ended the whole note, so the widow and club penalties of the group reach its last line'
        $tex | Should -Match '\\widowpenalty=10000 ?\\clubpenalty=10000' `
            -Because 'the group must carry the widow and club penalties its paragraphs need at their own boundaries'
        $tex | Should -Match 'A limit note\.' `
            -Because 'the note text must stand as it did, only outside the box'
    }

    It 'opens the box in a whole-table raw block too' {
        if ($script:QuartoMissing) {
            Set-ItResult -Skipped -Because 'the filter is only needed when a render happens'
            return
        }

        $scratch = Join-Path $TestDrive 'whole'
        New-Item -ItemType Directory -Path $scratch | Out-Null
        $tex = Invoke-LatexRender -Directory $scratch -Name 'whole' -Body $script:GtWholeTableLatex

        $boxes = ([regex]::Matches($tex, [regex]::Escape('\begin{minipage}{\linewidth}'))).Count
        $boxes | Should -Be 0 -Because 'one fenced raw block holding longtable and note must lose the box as well'
        $tex | Should -Match 'A limit note\.\\par\r?\n\\par\}' `
            -Because 'the fenced shape must end each note as its own paragraph too, the way `\end{minipage}` did the whole note'
        $tex | Should -Match 'A limit note\.' `
            -Because 'the note text must stand as it did, only outside the box'
    }

    It 'keeps the note text whole' {
        if ($script:QuartoMissing) {
            Set-ItResult -Skipped -Because 'the filter rewrites the block around the note only'
            return
        }

        $scratch = Join-Path $TestDrive 'text'
        New-Item -ItemType Directory -Path $scratch | Out-Null
        $tex = Invoke-LatexRender -Directory $scratch -Name 'note' -Body $script:GtFootnoteLatex

        $tex | Should -Match '\\vspace\{\.05em\}\r?\nA limit note\.' `
            -Because 'the filter may take the box apart and end the note as a paragraph, but must leave every token of the note itself in order'
    }

    It 'ends every note line of a multi-note block as its own paragraph' {
        if ($script:QuartoMissing) {
            Set-ItResult -Skipped -Because 'the filter is only needed when a render happens'
            return
        }

        # gt writes each note of the block as one line ending in a forced
        # line break, all of them inside one paragraph.  A page may break a
        # paragraph at any of its lines, and the widow and club penalties
        # guard only the lines next to the paragraph's start and end, so a
        # page could tear a line out of the middle of a two-line note;
        # ending every note line as its own paragraph puts each note's own
        # start and end under those penalties.
        $scratch = Join-Path $TestDrive 'multinote'
        New-Item -ItemType Directory -Path $scratch | Out-Null
        $body = $script:GtFootnoteLatex.Replace(
            'A limit note.\\',
            @('First limit note.\\', 'Second limit note with a formula $\sqrt{2}$ inside.\\', 'Third limit note.\\') -join "`n")
        $tex = Invoke-LatexRender -Directory $scratch -Name 'multinote' -Body $body

        $breaks = ([regex]::Matches($tex, '\\\\\r?\n')).Count
        $breaks | Should -Be 1 `
            -Because 'the only forced break left in the document is the longtable row, and no note line may still stand inside one paragraph at a forced break, where no penalty reaches it'
        ([regex]::Matches($tex, '\\\\\r?\n(?=\\par\})')).Count | Should -Be 0 `
            -Because 'a forced break before the closing paragraph end would leave the last note line inside the previous paragraph'
        ([regex]::Matches($tex, '\\par\r?\n(?=(Second|Third) limit|\\par\})')).Count |
            Should -Be 3 -Because 'the first, second, and third note each end their own paragraph, the second and third beginning after a paragraph end and the block closing on one'
        $tex | Should -Match 'First limit note\.\\par' `
            -Because 'the first note must end its own paragraph'
        $tex | Should -Match '\$\\sqrt\{2\}\$ inside\.\\par' `
            -Because 'the note with the formula must end its own paragraph in turn, keeping its formula'
        $tex | Should -Match '\\setlength\{\\parskip\}\{0pt\}\\widowpenalty' `
            -Because 'the group must zero the paragraph space right where it sets the penalties; a template tightlist also zeroes parskip, so only this adjacency is the filter''s own doing'
    }

    It 'keeps every note of a table whole on the compiled page' {
        if ($script:QuartoMissing) {
            Set-ItResult -Skipped -Because 'Quarto is not installed; only the compiled page shows where a page ends'
            return
        }
        if (-not (Get-Command python -ErrorAction SilentlyContinue) -or
            ((@(& python -c 'import pymupdf' 2>$null | Out-String).Trim() -ne '') -or ($LASTEXITCODE -ne 0))) {
            Set-ItResult -Skipped -Because 'PyMuPDF is not installed; the page facts cannot be read'
            return
        }

        # gt keeps all the notes of a block in one paragraph divided by forced
        # line breaks, and the page may end after any of them at no cost: where
        # a table's end brings the note block across a page's foot, the old
        # shape tore a line out of a note's head or foot.  Whether it does only
        # depends on where the page ends, so one document carries one table for
        # each of eight lengths, each beginning on a new page, four notes of
        # two, two, three, and one lines beneath it, and one render reads all
        # of them.  Every word names its table and its note, so a line says
        # what it came from; the formula carries its table's number beside
        # it.  The eight lengths are calibrated against the compiled page:
        # the shortest leaves the note block room above the foot, and
        # several press it across, so no check below can go green on a
        # document that never reaches a page's end.
        $scratch = Join-Path $TestDrive 'tear'
        New-Item -ItemType Directory -Path $scratch | Out-Null
        $mdPath = Join-Path $scratch 'tear.md'
        $frontMatter = @(
            '---'
            'title: "Small"'
            'format: markdown'
            'execute:'
            '  enabled: false'
            '---'
        ) -join "`n"
        $parts = foreach ($n in 76..83) {
            $rows = 1..$n | ForEach-Object { ('r{0:d2}{1:d2} & 1 \\' -f $n, $_) }
            $notes = @(
                '\vspace{.05em}'
                ((1..13 | ForEach-Object { ('one{0:d2}{1:d2}' -f $n, $_) }) -join ' ') + '\\'
                ((1..13 | ForEach-Object { ('two{0:d2}{1:d2}' -f $n, $_) }) -join ' ') + '\\'
                ((1..9 | ForEach-Object { ('three{0:d2}{1:d2}' -f $n, $_) }) -join ' ') + (' [t{0:d2}: $\sqrt{{2}}$] ' -f $n) + ((10..21 | ForEach-Object { ('three{0:d2}{1:d2}' -f $n, $_) }) -join ' ') + '\\'
                ('four{0:d2}01' -f $n) + '\\'
            )
            @(
                '```{=latex}'
                '\clearpage'
                '\begin{longtable}{@{\extracolsep{\fill}}l|r@{}}'
                $rows
                '\end{longtable}'
                ''
                '\begin{minipage}{\linewidth}'
                $notes
                '\end{minipage}'
                '```'
            ) -join "`n"
        }
        [System.IO.File]::WriteAllText($mdPath, $frontMatter + "`n`n" + ($parts -join "`n`n") + "`n", $script:Utf8NoBom)

        $render = & quarto render $mdPath --to pdf --lua-filter $script:FilterPath 2>&1 | Out-String
        $renderTail = ($render -split "`n" | Select-Object -Last 12) -join "`n"
        $LASTEXITCODE | Should -Be 0 -Because "the small document must compile to a PDF; the last lines were:`n$renderTail"

        $factsJson = & python $script:FactsScript (Join-Path $scratch 'tear.pdf') | Out-String
        $LASTEXITCODE | Should -Be 0 -Because 'the page facts script must read the compiled PDF'
        $lines = @(
            foreach ($page in ($factsJson | ConvertFrom-Json).pages) {
                foreach ($line in $page.lines) {
                    [pscustomobject]@{ number = $page.number; text = $line.text; y0 = $line.y0; y1 = $line.y1 }
                }
            }
        )

        $renderedLines = @{ one = 2; two = 2; three = 3; four = 1 }
        $threePageByTable = @{}
        $fourPageByTable = @{}
        foreach ($n in 76..83) {
            $nn = '{0:d2}' -f $n
            foreach ($note in @('one', 'two', 'three', 'four')) {
                $noteLines = @($lines | Where-Object {
                    ($_.text -split '\s+') | Where-Object { $_ -match ('^{0}{1}\d\d$' -f $note, $nn) }
                })
                $noteLines.Count | Should -Be $renderedLines[$note] `
                    -Because ("table {0}'s {1} note must render as {2} line(s), or the comparison below is empty" -f $n, $note, $renderedLines[$note])
                $pages = @($noteLines | Select-Object -ExpandProperty number -Unique)
                $pages.Count | Should -BeLessOrEqual 1 `
                    -Because ("table {0}'s {1} note keeps its lines on one page; gt's forced breaks let the page tear them out of one paragraph" -f $n, $note)
                if ($note -eq 'three') { $threePageByTable[$nn] = $pages[0] }
                if ($note -eq 'four') { $fourPageByTable[$nn] = $pages[0] }
            }
        }
        $crossed = @($threePageByTable.Keys | Where-Object {
            $threePageByTable[$_] -ne $fourPageByTable[$_]
        })
        $crossed.Count | Should -BeGreaterOrEqual 1 `
            -Because 'at least one length must carry the one-line note alone across the page foot; where the note block never reaches a page end, the geometry has drifted and the checks above are vacuous'
        $formulaLines = @($lines | Where-Object { $_.text -match '\u221A' })
        $formulaLines.Count | Should -BeGreaterOrEqual 1 `
            -Because 'the formulas must stand in the compiled pages'
        # The compiled page's formula splits in the extraction: the text
        # marker and the radical become separate lines of overlapping height
        # where one visual line stands.  The marker names its table, so it
        # carries the pairing, and the radical must share the marker's page
        # and height.
        foreach ($n in 76..83) {
            $nn = '{0:d2}' -f $n
            $markerLines = @($lines | Where-Object { $_.text -match ('t{0}:' -f $nn) })
            $markerLines.Count | Should -Be 1 `
                -Because ('exactly one extracted line must carry the marker of one table''s formula, where the marker of table {0} stands at the head of its own note line' -f $n)
            $marker = $markerLines[0]
            $marker.number | Should -Be $threePageByTable[$nn] `
                -Because ('the formula of table {0} must stand on the page of its own three-line note, not carried off alone by a page break' -f $n)
            $radicals = @($formulaLines | Where-Object {
                $_.number -eq $marker.number -and $_.y0 -lt $marker.y1 -and $_.y1 -gt $marker.y0
            })
            $radicals.Count | Should -BeGreaterOrEqual 1 `
                -Because ('the radical of table {0}''s formula must stand beside its marker on the same line of the page' -f $n)
        }
    }

    It 'leaves a block of two note blocks as it is' {
        if ($script:QuartoMissing) {
            Set-ItResult -Skipped -Because 'the filter is only needed when a render happens'
            return
        }

        $scratch = Join-Path $TestDrive 'twonotes'
        New-Item -ItemType Directory -Path $scratch | Out-Null
        $tex = Invoke-LatexRender -Directory $scratch -Name 'twonotes' -Body $script:TwoNotesWholeTableLatex

        $boxes = ([regex]::Matches($tex, [regex]::Escape('\begin{minipage}{\linewidth}'))).Count
        $boxes | Should -Be 2 -Because 'one gt note block never holds two full-width blocks, so this hand-written shape keeps both boxes rather than half of one'
    }

    It 'leaves a note block that holds another as it is' {
        if ($script:QuartoMissing) {
            Set-ItResult -Skipped -Because 'the filter is only needed when a render happens'
            return
        }

        $scratch = Join-Path $TestDrive 'nested'
        New-Item -ItemType Directory -Path $scratch | Out-Null
        $tex = Invoke-LatexRender -Directory $scratch -Name 'nested' -Body $script:NestedNoteWholeTableLatex

        $boxes = ([regex]::Matches($tex, [regex]::Escape('\begin{minipage}'))).Count
        $boxes | Should -Be 2 -Because 'a note block holding a minipage of its own is hand-written LaTeX, and taking the outer box apart would leave the inner one without its shape'
    }

    It 'leaves a note that opens before the longtable as it is' {
        if ($script:QuartoMissing) {
            Set-ItResult -Skipped -Because 'the filter is only needed when a render happens'
            return
        }

        $scratch = Join-Path $TestDrive 'before'
        New-Item -ItemType Directory -Path $scratch | Out-Null
        $tex = Invoke-LatexRender -Directory $scratch -Name 'before' -Body $script:NoteBeforeTableWholeTableLatex

        $boxes = ([regex]::Matches($tex, [regex]::Escape('\begin{minipage}{\linewidth}'))).Count
        $boxes | Should -Be 1 -Because 'a note that opens before the longtable is not gt''s source note after the table, and stays as written'
    }

    It 'leaves a narrower minipage as it is' {
        if ($script:QuartoMissing) {
            Set-ItResult -Skipped -Because 'the filter is only needed when a render happens'
            return
        }

        $scratch = Join-Path $TestDrive 'narrow'
        New-Item -ItemType Directory -Path $scratch | Out-Null
        $body = $script:GtFootnoteLatex.Replace('\begin{minipage}{\linewidth}', '\begin{minipage}{0.5\linewidth}')
        $tex = Invoke-LatexRender -Directory $scratch -Name 'narrow' -Body $body

        $boxes = ([regex]::Matches($tex, [regex]::Escape('\begin{minipage}{0.5\linewidth}'))).Count
        $boxes | Should -Be 1 -Because 'hand-written LaTeX, which a narrower minipage marks, must keep its box'
    }

    It 'leaves a note under a plain table as it is' {
        if ($script:QuartoMissing) {
            Set-ItResult -Skipped -Because 'the filter is only needed when a render happens'
            return
        }

        $scratch = Join-Path $TestDrive 'tabular'
        New-Item -ItemType Directory -Path $scratch | Out-Null
        $tex = Invoke-LatexRender -Directory $scratch -Name 'tabular' -Body $script:GtTabularNoteLatex

        $boxes = ([regex]::Matches($tex, [regex]::Escape('\begin{minipage}{\linewidth}'))).Count
        $boxes | Should -Be 1 -Because 'a note inside a plain table float stands in the float, not on the page, and its box leaves no empty space under the table'
    }

    It 'opens one box per footnoted table' {
        if ($script:QuartoMissing) {
            Set-ItResult -Skipped -Because 'the filter is only needed when a render happens'
            return
        }

        $scratch = Join-Path $TestDrive 'twice'
        New-Item -ItemType Directory -Path $scratch | Out-Null
        $body = $script:GtFootnoteLatex + "`n`n" + $script:GtFootnoteLatex
        $tex = Invoke-LatexRender -Directory $scratch -Name 'twice' -Body $body

        $boxes = ([regex]::Matches($tex, [regex]::Escape('\begin{minipage}{\linewidth}'))).Count
        $boxes | Should -Be 0 -Because 'both source-note blocks must lose the box, and neither twice'
        $notes = ([regex]::Matches($tex, 'A limit note\.')).Count
        $notes | Should -Be 2 -Because 'both notes must still stand'
    }
}

Describe 'The source-note block filter configuration' {
    It 'names the filter in every report that fixes the gt footnote block' {
        $configPaths = @(Get-ChildItem -LiteralPath $script:ReportsRoot -Filter '_quarto.yml' -File -Recurse)
        $configPaths.Count | Should -BeGreaterThan 0 -Because 'the reports live under reports/'

        foreach ($configPath in $configPaths) {
            $config = ConvertFrom-Yaml -ErrorAction Stop ([System.IO.File]::ReadAllText($configPath))
            if ($null -eq $config) { continue }

            if (@($config.filters) -contains '../filters/fix-gt-footnote-display-math.lua') {
                @($config.filters) | Should -Contain '../filters/split-gt-footnote-block.lua' `
                    -Because "$($configPath.Name) renders gt tables with footnotes, whose source-note block needs this filter"
            }
        }
    }
}
