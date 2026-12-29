#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Gates the reports' hanging indent for a wrapped row label of a gt table.

.DESCRIPTION
    gt indents a stub row in the LaTeX output with `\hspace*{Npt}` at the
    label's start, and the reports' own deeper levels ride on en spaces
    (U+2002) before the label text; the indent and the space gt writes after
    it stand on the first line only, so a
    label long enough to wrap puts its continuation lines at the cell margin
    and the row's level reads away. The repository filter gives each such
    cell a hanging indent instead: the first line keeps what gt gave it, and
    `\hangindent` holds every later line where the first line's text begins:
    gt's points and any en spaces, plus the space gt writes after the indent,
    counted as one space of the cell's base font, which is read before any
    style switch inside the cell. A small render
    holds the repair on the three prefixes — the points of
    `tab_stub_indent()`, the en spaces past its cap, and one label carrying
    both — and holds bare cells, captions, a note block, and a table outside
    the longtable untouched. A configuration check holds every report that
    lists the sibling gt filters to list this one too. The render test stays
    local where Quarto is absent.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/ReportGtStubIndent.Tests.ps1
#>

BeforeAll {
    Import-Module powershell-yaml -ErrorAction Stop

    $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..')).Path
    $script:ReportsRoot = Join-Path $script:RepoRoot 'reports'
    $script:FilterPath = Join-Path $script:ReportsRoot 'filters' 'hang-gt-stub-indent.lua'
    $script:FactsScript = Join-Path $PSScriptRoot 'pdf-page-facts.py'
    $script:Utf8NoBom = [System.Text.UTF8Encoding]::new($false)
    $script:EnSpace = [char]::ConvertFromUtf32(0x2002)

    # The longtable of a footnoted gt table as the reports' chunks hand it
    # on, with one row indented by `tab_stub_indent()` — the body row starts
    # at the line start, the way gt writes one row per line. gt sets a
    # width-given stub column with the ragged-right prefix
    # `>{\raggedright\arraybackslash}` before it: a justified first line
    # would stretch or shrink the space after `\hspace*`, which the tests
    # compare against.
    $script:IndentedRowLatex = @(
        '```{=latex}'
        '\begin{longtable}{@{\extracolsep{\fill}}>{\raggedright\arraybackslash}p{0.6\linewidth}|r}'
        '\caption{A caption} \\'
        '\toprule'
        ' & v \\ '
        '\midrule\endhead\addlinespace[2.5pt]'
        '\hspace*{11.25pt} Alpha genus with a long printed name & 1 \\'
        'Beta & 2 \\'
        '\bottomrule'
        '\end{longtable}'
        '```'
    ) -join "`n"

    # A label past `tab_stub_indent()`'s five levels: the reports' own en
    # spaces ride before it, one per level, and gt hands them on as text.
    $script:EnSpaceRowLatex = @(
        '```{=latex}'
        '\begin{longtable}{@{\extracolsep{\fill}}>{\raggedright\arraybackslash}p{0.6\linewidth}|r}'
        '\toprule'
        ' & v \\ '
        '\midrule\endhead'
        "$($script:EnSpace)Gamma & 1 \\"
        'Beta & 2 \\'
        '\end{longtable}'
        '```'
    ) -join "`n"

    # The same table under the reports' own cap: gt's points and the en
    # spaces before one label, so the hanging width is the sum of both.
    $script:BothPrefixRowLatex = @(
        '```{=latex}'
        '\begin{longtable}{@{\extracolsep{\fill}}>{\raggedright\arraybackslash}p{0.6\linewidth}|r}'
        '\toprule'
        ' & v \\ '
        '\midrule\endhead'
        "\hspace*{18.75pt} $($script:EnSpace)$($script:EnSpace)Delta & 1 \\"
        '\end{longtable}'
        '```'
    ) -join "`n"

    # A styled stub cell: gt wraps the cell in a group per `cell_text`
    # weight and style, so the indent stands behind the group's opening —
    # the shape of an italic rank row of the infectious-agent tables.
    $script:ItalicRowLatex = @(
        '```{=latex}'
        '\begin{longtable}{@{\extracolsep{\fill}}>{\raggedright\arraybackslash}p{0.6\linewidth}|r}'
        '\toprule'
        ' & v \\ '
        '\midrule\endhead'
        '{\itshape \hspace*{11.25pt} Alpha genus with a long printed name} & 1 \\'
        'Beta & 2 \\'
        '\end{longtable}'
        '```'
    ) -join "`n"

    # A stub cell whose style group is nested inside a second one. gt 1.x
    # writes both declarations in one group (see ConsolidatedStyleRowLatex
    # below); this nested form is the defensive shape the filter's step-in
    # takes group by group.
    $script:NestedStyleRowLatex = @(
        '```{=latex}'
        '\begin{longtable}{@{\extracolsep{\fill}}>{\raggedright\arraybackslash}p{0.6\linewidth}|r}'
        '\toprule'
        ' & v \\ '
        '\midrule\endhead'
        '{\itshape {\bfseries \hspace*{11.25pt} Alpha genus with a long printed name}} & 1 \\'
        '\end{longtable}'
        '```'
    ) -join "`n"

    # A stub cell carrying both styles at once: gt 1.4.0 consolidates them
    # into one group whose opening declares both, the shape of a bold order
    # or genus row that its rank also sets italic.
    $script:ConsolidatedStyleRowLatex = @(
        '```{=latex}'
        '\begin{longtable}{@{\extracolsep{\fill}}>{\raggedright\arraybackslash}p{0.6\linewidth}|r}'
        '\toprule'
        ' & v \\ '
        '\midrule\endhead'
        '{\itshape \bfseries \hspace*{11.25pt} Alpha genus with a long printed name} & 1 \\'
        '\end{longtable}'
        '```'
    ) -join "`n"

    # A stub cell whose style set an alignment: gt wraps it in
    # `\multicolumn`, whose closing brace would not match a prepend at the
    # line's start; the reports set no stub alignment, and such a line
    # stands untouched.
    $script:MulticolumnRowLatex = @(
        '```{=latex}'
        '\begin{longtable}{@{\extracolsep{\fill}}>{\raggedright\arraybackslash}p{0.6\linewidth}|r}'
        '\toprule'
        ' & v \\ '
        '\midrule\endhead'
        '{\multicolumn{1}{c}{\hspace*{11.25pt} Alpha genus with a long printed name}} & 1 \\'
        '\end{longtable}'
        '```'
    ) -join "`n"

    # A level-zero row: gt still writes the indent, of nothing. A Total
    # carries no level to hold on a wrap.
    $script:ZeroIndentRowLatex = @(
        '```{=latex}'
        '\begin{longtable}{@{\extracolsep{\fill}}>{\raggedright\arraybackslash}p{0.6\linewidth}|r}'
        '\toprule'
        ' & v \\ '
        '\midrule\endhead'
        '\hspace*{0pt} Total & 1 \\'
        '\end{longtable}'
        '```'
    ) -join "`n"

    # A cell whose hspace stands mid-line, behind another column: not the
    # row label, and not the filter's.
    $script:MidLineHspaceLatex = @(
        '```{=latex}'
        '\begin{longtable}{@{\extracolsep{\fill}}l|r}'
        '\toprule'
        ' & v \\ '
        '\midrule\endhead'
        'Beta & \hspace*{11.25pt} 2 \\'
        '\end{longtable}'
        '```'
    ) -join "`n"

    # The same note block the sibling filter takes apart: a line indented
    # inside the note is prose, not a stub row.
    $script:NoteBlockLatex = @(
        '```{=latex}'
        '\begin{longtable}{@{\extracolsep{\fill}}l|r}'
        '\toprule'
        'Beta & 2 \\'
        '\end{longtable}'
        '```'
        ''
        '```{=latex}'
        '\begin{minipage}{\linewidth}'
        '\hspace*{11.25pt} An indented note line.\\'
        '\end{minipage}'
        '```'
    ) -join "`n"

    # gt's float form: no longtable stands, and the tables of the reports
    # that print one keep their cells as gt wrote them.
    $script:FloatTableLatex = @(
        '```{=latex}'
        '\begin{table}[t]'
        '\begin{tabular*}{\linewidth}{@{\extracolsep{\fill}}l|r}'
        '\toprule'
        ' & v \\ '
        '\midrule\addlinespace[2.5pt]'
        '\hspace*{11.25pt} Alpha & 1 \\'
        '\bottomrule'
        '\end{tabular*}'
        '\end{table}'
        '```'
    ) -join "`n"

    # A note minipage standing inside the longtable, with a line indented
    # there: the note's prose, not a stub row, even though it stands between
    # the table's begin and end.
    $script:NestedNoteLatex = @(
        '```{=latex}'
        '\begin{longtable}{@{\extracolsep{\fill}}l|r}'
        '\toprule'
        ' & v \\ '
        '\midrule\endhead'
        '\hspace*{11.25pt} Alpha & 1 \\'
        '\midrule'
        '\multicolumn{2}{@{}p{\linewidth}@{}}{'
        '\begin{minipage}{\linewidth}'
        '\hspace*{11.25pt} An indented note line inside the table.\\'
        '\end{minipage}'
        '} \\'
        '\end{longtable}'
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

Describe 'The stub row indent filter' {
    BeforeAll {
        if (-not (Get-Command quarto -ErrorAction SilentlyContinue)) {
            $script:QuartoMissing = $true
        }
    }

    It 'hangs the indent of a stub cell set in italics' {
        if ($script:QuartoMissing) {
            Set-ItResult -Skipped -Because 'Quarto is not installed; only the render shows the wrap'
            return
        }

        $scratch = Join-Path $TestDrive 'italic'
        New-Item -ItemType Directory -Path $scratch | Out-Null
        $tex = Invoke-LatexRender -Directory $scratch -Name 'italic' -Body $script:ItalicRowLatex

        $tex | Should -Match '\\hangindent=\\dimexpr11\.25pt\+\\fontdimen2\\font\\relax\s*\\hangafter=1\s*\{\\itshape \\hspace\*\{11\.25pt\} Alpha' `
            -Because 'gt sets an italic row''s indent behind the style group''s opening, counts its space into the first line, and the wrapped line must hang under both'
    }

    It 'hangs the indent of a stub cell carrying two styles' {
        if ($script:QuartoMissing) {
            Set-ItResult -Skipped -Because 'Quarto is not installed; only the render shows the wrap'
            return
        }

        $scratch = Join-Path $TestDrive 'nestedstyle'
        New-Item -ItemType Directory -Path $scratch | Out-Null
        $tex = Invoke-LatexRender -Directory $scratch -Name 'nestedstyle' -Body $script:NestedStyleRowLatex

        $tex | Should -Match '\\hangindent=\\dimexpr11\.25pt\+\\fontdimen2\\font\\relax\s*\\hangafter=1\s*\{\\itshape \{\\bfseries \\hspace\*\{11\.25pt\} Alpha' `
            -Because 'the hang of the indent with its space rides before every opening of a nested style group'
    }

    It 'hangs the indent of a stub cell whose two styles gt consolidated into one group' {
        if ($script:QuartoMissing) {
            Set-ItResult -Skipped -Because 'Quarto is not installed; only the render shows the wrap'
            return
        }

        $scratch = Join-Path $TestDrive 'consolidated'
        New-Item -ItemType Directory -Path $scratch | Out-Null
        $tex = Invoke-LatexRender -Directory $scratch -Name 'consolidated' -Body $script:ConsolidatedStyleRowLatex

        $tex | Should -Match '\\hangindent=\\dimexpr11\.25pt\+\\fontdimen2\\font\\relax\s*\\hangafter=1\s*\{\\itshape \\bfseries \\hspace\*\{11\.25pt\} Alpha' `
            -Because 'gt writes both styles of one stub cell in a single consolidated group, and the hang of the indent with its space rides before that group'
    }

    It 'leaves a stub cell wrapped for its alignment as it is' {
        if ($script:QuartoMissing) {
            Set-ItResult -Skipped -Because 'the filter is only needed when a render happens'
            return
        }

        $scratch = Join-Path $TestDrive 'multicol'
        New-Item -ItemType Directory -Path $scratch | Out-Null
        $tex = Invoke-LatexRender -Directory $scratch -Name 'multicol' -Body $script:MulticolumnRowLatex

        $tex | Should -Not -Match '\\hangindent' `
            -Because 'a prepend before a multicolumn wrapper would leave its closing brace unmatched'
    }

    It 'hangs the points of tab_stub_indent over the wrapped lines' {
        if ($script:QuartoMissing) {
            Set-ItResult -Skipped -Because 'Quarto is not installed; only the render shows the wrap'
            return
        }

        $scratch = Join-Path $TestDrive 'points'
        New-Item -ItemType Directory -Path $scratch | Out-Null
        $tex = Invoke-LatexRender -Directory $scratch -Name 'points' -Body $script:IndentedRowLatex

        $tex | Should -Match '\\hangindent=\\dimexpr11\.25pt\+\\fontdimen2\\font\\relax\s*\\hangafter=1\s*\\hspace\*\{11\.25pt\} Alpha' `
            -Because 'the first line keeps gt''s indent with the space gt adds after it, so every later line must hang under both'
    }

    It 'hangs the wrapped line at the first line of the same label' {
        if ($script:QuartoMissing) {
            Set-ItResult -Skipped -Because 'Quarto is not installed; only the render shows the wrap'
            return
        }
        if (-not (Get-Command python -ErrorAction SilentlyContinue) -or
            ((@(& python -c 'import pymupdf' 2>$null | Out-String).Trim() -ne '') -or ($LASTEXITCODE -ne 0))) {
            Set-ItResult -Skipped -Because 'PyMuPDF is not installed; the page facts cannot be read'
            return
        }

        # gt puts its own space after `\hspace*{Npt}`, which the first line
        # pays; the hang has to count it or the wrapped line stands that
        # space short of the first line's text.  One cell, one label long
        # enough to wrap.
        $scratch = Join-Path $TestDrive 'pair'
        New-Item -ItemType Directory -Path $scratch | Out-Null
        $mdPath = Join-Path $scratch 'pair.md'
        $frontMatter = @(
            '---'
            'title: "Small"'
            'format: markdown'
            'execute:'
            '  enabled: false'
            '---'
        ) -join "`n"
        $body = @(
            '```{=latex}'
            '\begin{longtable}{@{}>{\raggedright\arraybackslash}p{0.5\linewidth}@{}}'
            '\hspace*{11.25pt} Alpha genus with a printed name long enough to force a wrap inside this cell \\'
            '\end{longtable}'
            '```'
        ) -join "`n"
        [System.IO.File]::WriteAllText($mdPath, $frontMatter + "`n`n" + $body + "`n", $script:Utf8NoBom)

        $render = & quarto render $mdPath --to pdf --lua-filter $script:FilterPath 2>&1 | Out-String
        $renderTail = ($render -split "`n" | Select-Object -Last 12) -join "`n"
        $LASTEXITCODE | Should -Be 0 -Because "the small document must compile to a PDF; the last lines were:`n$renderTail"

        $facts = & python $script:FactsScript (Join-Path $scratch 'pair.pdf') | Out-String
        $LASTEXITCODE | Should -Be 0 -Because 'the page facts script must read the compiled PDF'
        $lines = @(
            foreach ($page in ($facts | ConvertFrom-Json).pages) {
                foreach ($line in $page.lines) {
                    [pscustomobject]@{ number = $page.number; text = $line.text; x0 = $line.x0; y0 = $line.y0 }
                }
            }
        )
        $firstLine = @($lines | Where-Object { $_.text -like 'Alpha genus*' })
        $firstLine.Count | Should -Be 1 -Because 'the label must start its own line in the compiled page'
        $continuation = @(
            $lines | Where-Object {
                $_.number -eq $firstLine[0].number -and $_.y0 -gt $firstLine[0].y0 -and $_.y0 -lt $firstLine[0].y0 + 20
            } | Sort-Object y0
        )
        $continuation.Count | Should -BeGreaterOrEqual 1 `
            -Because 'the label must be long enough to wrap in the compiled page, or the comparison is empty'
        $offset = $continuation[0].x0 - $firstLine[0].x0
        # In gt's ragged-right column no space of the first line is
        # stretched, so with the space counted in the hang the two lines
        # start at the same position and only the glyph bearings of the two
        # first words remain between the ink starts; a missing space is a
        # full space width away.  The bearing gap is bounded only by the two
        # words, which the fixed fixture text pins here; other fonts would
        # call for reading that gap again, not widening the bound blindly.
        [Math]::Abs($offset) | Should -BeLessOrEqual 0.5 `
            -Because 'the wrapped line begins under the first line, gt''s space after the indent counted into the hang, not left out of it'
    }

    It 'hangs the en spaces of the levels past the cap' {
        if ($script:QuartoMissing) {
            Set-ItResult -Skipped -Because 'Quarto is not installed; only the render shows the wrap'
            return
        }

        $scratch = Join-Path $TestDrive 'enspace'
        New-Item -ItemType Directory -Path $scratch | Out-Null
        $tex = Invoke-LatexRender -Directory $scratch -Name 'enspace' -Body $script:EnSpaceRowLatex

        $tex | Should -Match ('\\hangindent=0\.5em\s*\\hangafter=1\s*\u2002Gamma') `
            -Because 'one en space is half the cell''s type, so the hang of one level is half an em'
    }

    It 'hangs both prefixes of one label together' {
        if ($script:QuartoMissing) {
            Set-ItResult -Skipped -Because 'Quarto is not installed; only the render shows the wrap'
            return
        }

        $scratch = Join-Path $TestDrive 'both'
        New-Item -ItemType Directory -Path $scratch | Out-Null
        $tex = Invoke-LatexRender -Directory $scratch -Name 'both' -Body $script:BothPrefixRowLatex

        $tex | Should -Match ('\\hangindent=\\dimexpr18\.75pt\+\\fontdimen2\\font\+1em\\relax\s*\\hangafter=1\s*\\hspace\*\{18\.75pt\} \u2002\u2002Delta') `
            -Because 'a label past the cap carries gt''s points with its space and the en spaces, and the wrapped line must hang under all of them'
    }

    It 'leaves a level-zero row without a hang' {
        if ($script:QuartoMissing) {
            Set-ItResult -Skipped -Because 'the filter is only needed when a render happens'
            return
        }

        $scratch = Join-Path $TestDrive 'zero'
        New-Item -ItemType Directory -Path $scratch | Out-Null
        $tex = Invoke-LatexRender -Directory $scratch -Name 'zero' -Body $script:ZeroIndentRowLatex

        $tex | Should -Not -Match '\\hangindent' `
            -Because 'a row of level zero carries no indent, so its wrapped lines stand where the label already stands'
    }

    It 'leaves an hspace behind another column as it is' {
        if ($script:QuartoMissing) {
            Set-ItResult -Skipped -Because 'the filter is only needed when a render happens'
            return
        }

        $scratch = Join-Path $TestDrive 'midline'
        New-Item -ItemType Directory -Path $scratch | Out-Null
        $tex = Invoke-LatexRender -Directory $scratch -Name 'midline' -Body $script:MidLineHspaceLatex

        $tex | Should -Match 'Beta & \\hspace\*\{11\.25pt\} 2' `
            -Because 'a line starting at a bare cell is not a row label'
        $tex | Should -Not -Match '\\hangindent' `
            -Because 'only a label prefix at the line start gets a hang'
    }

    It 'leaves the note block as it is' {
        if ($script:QuartoMissing) {
            Set-ItResult -Skipped -Because 'the filter is only needed when a render happens'
            return
        }

        $scratch = Join-Path $TestDrive 'note'
        New-Item -ItemType Directory -Path $scratch | Out-Null
        $tex = Invoke-LatexRender -Directory $scratch -Name 'note' -Body $script:NoteBlockLatex

        $tex | Should -Match '\\begin\{minipage\}\{\\linewidth\}\r?\n\\hspace\*\{11\.25pt\}' `
            -Because 'an indented line inside a note is prose, not a stub row'
        $tex | Should -Not -Match '\\hangindent' `
            -Because 'the note holds no row label to hang'
    }

    It 'leaves an indented line in a note minipage inside the table as it is' {
        if ($script:QuartoMissing) {
            Set-ItResult -Skipped -Because 'the filter is only needed when a render happens'
            return
        }

        $scratch = Join-Path $TestDrive 'nested'
        New-Item -ItemType Directory -Path $scratch | Out-Null
        $tex = Invoke-LatexRender -Directory $scratch -Name 'nested' -Body $script:NestedNoteLatex

        $tex | Should -Match '\\hangindent=\\dimexpr11\.25pt\+\\fontdimen2\\font\\relax\s*\\hangafter=1\s*\\hspace\*\{11\.25pt\} Alpha' `
            -Because 'the row above the note is a stub row and keeps its hang over the indent with its space'
        ($tex -split "`n" | Where-Object {
            $_ -match 'An indented note line' -and $_ -match '\\hangindent'
        }).Count | Should -Be 0 `
            -Because 'a line indented inside a note is prose, not a stub row'
    }

    It 'leaves a table without the longtable as it is' {
        if ($script:QuartoMissing) {
            Set-ItResult -Skipped -Because 'the filter is only needed when a render happens'
            return
        }

        $scratch = Join-Path $TestDrive 'float'
        New-Item -ItemType Directory -Path $scratch | Out-Null
        $tex = Invoke-LatexRender -Directory $scratch -Name 'float' -Body $script:FloatTableLatex

        $tex | Should -Not -Match '\\hangindent' `
            -Because 'the repair belongs to the longtable form the reports'' wide tables take'
    }

    It 'leaves a bare row and the caption as they are' {
        if ($script:QuartoMissing) {
            Set-ItResult -Skipped -Because 'the filter is only needed when a render happens'
            return
        }

        $scratch = Join-Path $TestDrive 'bare'
        New-Item -ItemType Directory -Path $scratch | Out-Null
        $tex = Invoke-LatexRender -Directory $scratch -Name 'points' -Body $script:IndentedRowLatex

        ($tex -split "`n" | Where-Object { $_ -match '^Beta & 2' -and $_ -notmatch '\\hangindent' }).Count |
            Should -BeGreaterThan 0 -Because 'a row with no indent must stay exactly as gt wrote it'
        ($tex -split "`n" | Where-Object { $_ -match 'caption\{A caption\}' -and $_ -notmatch '\\hangindent' }).Count |
            Should -BeGreaterThan 0 -Because 'the caption line is not a row label'
    }
}

Describe 'The stub row indent filter configuration' {
    It 'names the filter in every report with the gt longtable repairs' {
        $configPaths = @(Get-ChildItem -LiteralPath $script:ReportsRoot -Filter '_quarto.yml' -File -Recurse)
        $configPaths.Count | Should -BeGreaterThan 0 -Because 'the reports live under reports/'

        foreach ($configPath in $configPaths) {
            $config = ConvertFrom-Yaml -ErrorAction Stop ([System.IO.File]::ReadAllText($configPath))
            if ($null -eq $config) { continue }

            if (@($config.filters) -contains '../filters/split-gt-footnote-block.lua') {
                @($config.filters) | Should -Contain '../filters/hang-gt-stub-indent.lua' `
                    -Because "$($configPath.Name) renders the wide gt tables whose wrapped row labels need this filter"
            }
        }
    }
}
