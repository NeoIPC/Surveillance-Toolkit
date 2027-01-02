#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Gates that no head of a table's column in a report's PDF breaks inside a word that could have room.

.DESCRIPTION
    The reports set the widths of a table's columns for English heads. A filter hands LaTeX the cells of each
    table, and a piece of LaTeX that it puts into the preamble measures them and gives a column the room for the
    longest word of its head, at the cost of the others. Quarto renders the same tables with and without the
    filter here, as gt writes them, and LuaLaTeX sets them, writing every line of every cell to a file with the
    width of its column. The lines say which words were divided, and which widths changed. A configuration check
    holds every report that repairs gt's footnotes to list the filter. The rendered tests skip where Quarto or
    LuaLaTeX is absent.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/ReportHeadRoom.Tests.ps1
#>

BeforeAll {
    Import-Module powershell-yaml -ErrorAction Stop

    $script:ReportsRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..' 'reports')).Path
    $script:Filter = (Join-Path $script:ReportsRoot 'filters' 'room-for-heads.lua') -replace '\\', '/'

    # A longtable as gt 1.4.0 writes it, each of whose columns takes a share of the line. The first cell of a row
    # is its name. A head across columns is given as its text, its first column, and its last.
    function script:Get-GtTable {
        param([string]$Name, [double[]]$Share, [string[]]$Head, [object[]]$Row, [object[]]$Over)

        $width = {
            param([double]$Of)
            "\dimexpr $($Of.ToString('0.00', [cultureinfo]::InvariantCulture))\linewidth -2\tabcolsep-1.5\arrayrulewidth"
        }
        $columns = foreach ($i in 0..($Share.Count - 1)) {
            ">{\ragged$($i -eq 0 ? 'right' : 'left')\arraybackslash}p{$(& $width $Share[$i])}" + ($i -eq 0 ? '|' : '')
        }
        @(
            "\gdef\testtable{$Name}"
            '\begingroup'
            '\setlength\LTleft{0\linewidth}'
            '\setlength\LTright{0\linewidth}\fontsize{9.0pt}{10.0pt}\selectfont'
            "\begin{longtable}{@{\extracolsep{\fill}}$(-join $columns)}"
            '\toprule'
            if ($Over) {
                $text, $from, $to = $Over
                $of = ($Share[($from - 1)..($to - 1)] | Measure-Object -Sum).Sum
                $cell = "\multicolumn{$($to - $from + 1)}{>{\centering\arraybackslash}m{$(& $width $of)}}{\parbox{\linewidth}{{\bfseries $text}}}"
                (@('') * ($from - 1) + $cell + @('') * ($Share.Count - $to)) -join ' & ' | ForEach-Object { "$_ \\ " }
                "\cmidrule(lr){$from-$to}"
            }
            ($Head.ForEach({ $_ ? "{\bfseries $($_ -replace '\*$', '}\textsuperscript{\textit{*}}')" + ($_.EndsWith('*') ? '' : '}') : '' }) -join ' & ') + ' \\ '
            '\midrule\endhead\addlinespace[2.5pt]'
            foreach ($cells in $Row) { ($cells -join ' & ') + ' \\ ' }
            '\bottomrule'
            '\end{longtable}'
            '\endgroup'
        ) -join "`n"
    }

    $name, $deep = '3.75pt', '15pt' | ForEach-Object { "\hangindent=\dimexpr$_+\fontdimen2\font\relax \hangafter=1 \hspace*{$_} " }
    $figures = '10,0 \newline(8,1--12,2)'
    $script:Tables = @(
        # Every head fits.
        @{ Name = 'fits'; Share = 0.40, 0.20, 0.20, 0.20; Head = '', 'N', 'Rate', 'Gepoolt'
            Row = , @("${name}Bakterien", '12', $figures, $figures) }
        # The others have more than enough beyond their widest line. A cell counts something.
        @{ Name = 'spare'; Share = 0.40, 0.10, 0.25, 0.25; Head = '', 'Nekrotisierende Enterokolitis', 'Rate', 'Anteil'
            Row = @("${name}Bakterien", '\stepcounter{test}12', $figures, $figures), @("${name}Pilze", '1', $figures, $figures) }
        # The widest line of the names is the second one of a name, which hangs.
        @{ Name = 'hanging'; Share = 0.28, 0.10, 0.62; Head = '', 'Enterokolitis', 'Zahl'
            Row = , @("${deep}Pilze Koagulasenegative", '12', "1000,$('1234567890' * 5)1") }
        # Every other column is as wide as its widest line, but for a little.
        @{ Name = 'gaps'; Share = 0.16, 0.12, 0.12, 0.12, 0.12, 0.12, 0.12, 0.12
            Head = '', 'Zusammengefasst', 'Zahl', 'Zahl', 'Zahl', 'Zahl', 'Zahl', 'Zahl'
            Row = , (@('Bakterien', '12') + @('100,12345') * 6) }
        # So much is wanting that the names have to go on two lines.
        @{ Name = 'names'; Share = 0.42, 0.08, 0.25, 0.25; Head = '', 'Wundinfektionsrate', 'Zahl', 'Zahl'
            Row = , @("${name}Gramnegative Stäbchen, nicht Klebsiella", '12', '1000,1234567890123456', '1000,1234567890123456') }
        # As much as the names can give, which is less than what is wanting: down to a long word with its indent, to
        # one on a further line, which hangs, and to words that no-break spaces hold together.
        @{ Name = 'indent'; Share = 0.27, 0.08, 0.325, 0.325; Head = '', 'Wundinfektionsrate', 'Zahl', 'Zahl'
            Row = , @('\hspace*{15pt} Koagulasenegative', '12', "1000,$('1234567890' * 2)1234", "1000,$('1234567890' * 2)1234") }
        @{ Name = 'further'; Share = 0.28, 0.08, 0.32, 0.32; Head = '', 'Wundinfektionsrate', 'Zahl', 'Zahl'
            Row = , @("${deep}Pilze Koagulasenegative", '12', "1000,$('1234567890' * 2)123", "1000,$('1234567890' * 2)123") }
        @{ Name = 'tied'; Share = 0.30, 0.08, 0.31, 0.31; Head = '', 'Wundinfektionsrate', 'Zahl', 'Zahl'
            Row = , @('Stamm~12~der~Gruppe~B', '12', "1000,$('1234567890' * 2)12", "1000,$('1234567890' * 2)12") }
        # Figures that reach into the gap behind their columns: three of them, which can keep their distance, three in
        # a row with a cell over two columns, one in the last column, so many that they cannot keep it, should the head
        # have its room, and a head that would have it only with the figures closer than they may come.
        @{ Name = 'reach'; Share = 0.16, 0.12, 0.12, 0.12, 0.12, 0.12, 0.12, 0.12
            Head = '', 'Zusammengefasst', 'Zahl', 'Zahl', 'Zahl', 'Zahl', 'Zahl', 'Zahl'
            Row = , (@('Bakterien', '12') + @('(10,0–100,0)') * 3 + @('100,1234') * 3) }
        @{ Name = 'spanned'; Share = 0.16, 0.12, 0.12, 0.12, 0.12, 0.12, 0.12, 0.12
            Head = '', 'Zusammengefasst', 'Zahl', 'Zahl', 'Zahl', 'Zahl', 'Zahl', 'Zahl'
            Row = (@('Bakterien') + @('100,1234') * 7), (@('Summe', '12') + @('(10,0–100,0)') * 3 + '100,1234' + '\multicolumn{2}{r}{1 und 2}') }
        @{ Name = 'last'; Share = 0.16, 0.12, 0.12, 0.12, 0.12, 0.12, 0.12, 0.12
            Head = '', 'Zusammengefasst', 'Zahl', 'Zahl', 'Zahl', 'Zahl', 'Zahl', 'Zahl'
            Row = , (@('Bakterien', '12') + @('100,12345') * 5 + '(10,0–10,0)') }
        @{ Name = 'closer'; Share = 0.16, 0.12, 0.12, 0.12, 0.12, 0.12, 0.12, 0.12
            Head = '', 'Zusammengefasst', 'Zahl', 'Zahl', 'Zahl', 'Zahl', 'Zahl', 'Zahl'
            Row = , (@('Bakterien', '12') + @('(10,0–100,0)') * 5 + '100,12345') }
        @{ Name = 'least'; Share = 0.16, 0.12, 0.12, 0.12, 0.12, 0.12, 0.12, 0.12
            Head = '', 'Wundinfektionsrate', 'Zahl', 'Zahl', 'Zahl', 'Zahl', 'Zahl', 'Zahl'
            Row = , (@('Bakterien', '12') + @('(10,0–100,0)') * 5 + '100,12345') }
        # No width of a page is enough for these.
        @{ Name = 'toolong'; Share = 0.20, 0.20, 0.20, 0.20, 0.20
            Head = '', 'Donaudampfschiffahrtsgesellschaft', 'Rindfleischetikettierungsgesetz', 'Lebensversicherungsgesellschaft', 'Verkehrsinfrastrukturfinanzierung'
            Row = , @('Bakterien', '1', '2', '3', '4') }
        # A head with a slash, in a column too narrow for the whole and in one with room for it.
        @{ Name = 'slash'; Share = 0.50, 0.13, 0.37; Head = '', 'Sepsis/Bakteriurie', 'Sepsis/Bakteriurie'
            Row = , @('Bakterien', '1', '2') }
        # A head that LaTeX has no place to divide reaches into the gap.
        @{ Name = 'letter'; Share = 0.60, 0.04, 0.36; Head = '', 'N*', 'Rate'; Row = , @('Bakterien', '1', '2') }
        # A head over one column alone.
        @{ Name = 'over'; Share = 0.60, 0.10, 0.30; Head = '', 'Rate', 'Rate'; Over = 'Referenzdatensatz', 2, 2
            Row = , @('Bakterien', '1', '2') }
        # One over two, of which the first gains what the second and the names give. It counts something, too.
        @{ Name = 'across'; Share = 0.50, 0.10, 0.40; Head = '', 'Enterokolitis', 'Rate'; Over = '\stepcounter{test}Beide', 2, 3
            Row = , @('Bakterien', '1', '2') }
        # Two over several columns that go on two lines, which LaTeX sets to both margins: the one with a divided
        # word, the other without, and with another word on its first line than it would have to the left margin.
        @{ Name = 'divided'; Share = 0.69, 0.14, 0.17; Head = '', 'N', 'Rate'
            Over = 'Rate nach Art der Resistenz im Jahr', 2, 3; Row = , @('Bakterien', '1', '2') }
        @{ Name = 'undivided'; Share = 0.68, 0.15, 0.17; Head = '', 'N', 'Rate'
            Over = 'Anteil der Patienten mit der Therapie', 2, 3; Row = , @('Bakterien', '1', '2') }
        # An interval without an upper limit behind a space, where LaTeX divides its word, and on a line of its own,
        # where it does not. In the first column, the interval has no room, in the second one all but its mark has,
        # and in the third one everything.
        @{ Name = 'open'; Share = 0.45, 0.12, 0.14, 0.29; Head = '', 'Rate', 'Rate', 'Rate'
            Row = @('Bakterien', '4 (50,0–offen)', '98,5 (50,0–offen)\textsuperscript{\textit{**}}', '98,5 (50,0–offen)'),
            @('Pilze', '98,5 \newline(50,0–offen)', '98,5 \newline(50,0–offen)\textsuperscript{\textit{**}}', '98,5 \newline(50,0–offen)') }
        # A head without room beside such intervals: in columns too narrow for them, which the column of the names is
        # not, and in columns in which all but their marks have room.
        @{ Name = 'dashes'; Share = 0.20, 0.14, 0.11, 0.11, 0.11, 0.11, 0.11, 0.11
            Head = '', 'Wundinfektionsrate', 'Zahl', 'Zahl', 'Zahl', 'Zahl', 'Zahl', 'Zahl'
            Row = , (@('Koagulasenegative', '12') + @('(50,0–offen)\textsuperscript{\textit{*}}') * 6) }
        @{ Name = 'fitting'; Share = 0.18, 0.12, 0.14, 0.14, 0.14, 0.14, 0.14
            Head = '', 'Wundinfektionsrate', 'Zahl', 'Zahl', 'Zahl', 'Zahl', 'Zahl'
            Row = , (@('Bakterien', '12') + @('(50,0–offen)\textsuperscript{\textit{**}}') * 5) }
        # A name that never divides, in a column beneath the heads as well, which nothing widens.
        @{ Name = 'aware'; Share = 0.80, 0.06, 0.14; Head = '', 'AWaRe', 'Rate'; Row = , @('Bakterien', 'A', '2') }
        @{ Name = 'cell'; Share = 0.80, 0.06, 0.14; Head = '', 'N', 'Rate'; Row = , @('Bakterien', 'AWaRe', '2') }
    )

    # Every line of every cell: the table that it stands in, the width of its paragraph, and its text. LaTeX
    # writes a line for each once a paragraph is set. The piece measures without a limit to the lines, which
    # leaves those out. They go into a file of their own, since MiKTeX breaks the lines of the log after 79
    # characters, whatever max_print_line says.
    $script:Header = @'
\usepackage{array,booktabs}
\directlua{
  test_file = io.open(tex.jobname .. ".lines", "wb")
  test_file:setvbuf("no")
  local function text_of(list)
    local text = ""
    for item in node.traverse(list) do
      local kind = node.type(item.id)
      if kind == "glyph" then
        text = text .. utf8.char(item.char)
      elseif kind == "glue" and item.width > 0 then
        text = text .. " "
      elseif kind == "hlist" and item.head then
        text = text .. text_of(item.head)
      elseif kind == "disc" and item.replace then
        text = text .. text_of(item.replace)
      end
    end
    return text
  end
  luatexbase.add_to_callback("post_linebreak_filter", function(head)
    for line in node.traverse_id(node.id("hlist"), head) do
      if line.width < 50000000 then
        test_file:write((token.get_macro("testtable") or "none")
          .. " " .. line.width .. " " .. node.dimensions(line.head) .. " " .. text_of(line.head) .. string.char(10))
      end
    end
    return true
  end, "test_lines")
}
\AddToHook{env/longtable/before}{\typeout{GAP \testtable\space \number\tabcolsep.}}
\AddToHook{env/longtable*/before}{\typeout{GAP \testtable\space \number\tabcolsep.}}
\newcounter{test}
\AtEndDocument{\typeout{COUNT \arabic{test}.}}
'@

    # The lines of every table, set with the filter or without it, and what the log complains of.
    function script:Get-TableLine {
        param([switch]$WithFilter, [string]$Language = 'de', [switch]$Tagged)

        $stem = "$Language-" + ($WithFilter ? 'with' : 'without') + ($Tagged ? '-tagged' : '')
        $source = @(
            '---', 'title: Small', "lang: $Language"
            # Quarto's own default takes no tags.
            if ($Tagged) { 'documentclass: article' }
            'format:', '  latex:', '    include-in-header:', '      text: |'
            $script:Header -split '\r?\n' | ForEach-Object { "        $_" }
            '        \AtBeginDocument{\typeout{MINS \the\lefthyphenmin/\the\righthyphenmin.}}'
            if ($WithFilter) { 'filters:', "  - path: `"$script:Filter`"", '    at: post-quarto' }
            '---', ''
            foreach ($table in $script:Tables) { '```{=latex}', (Get-GtTable @table), '```', '' }
        ) -join "`n"
        [System.IO.File]::WriteAllText((Join-Path $TestDrive "$stem.md"), $source)
        Push-Location $TestDrive
        try {
            $said = & quarto render "$stem.md" --to latex 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0 -Because $said
            if ($Tagged) {
                $tex = [System.IO.File]::ReadAllText((Join-Path $TestDrive "$stem.tex"))
                [System.IO.File]::WriteAllText((Join-Path $TestDrive "$stem.tex"), "\DocumentMetadata{uncompress,tagging=on,lang=$Language}`n$tex")
            }
            # The second run has the widths that the first one wrote down.
            foreach ($run in 1, 2) { $said = & lualatex -interaction=nonstopmode "$stem.tex" 2>&1 | Out-String }
            $LASTEXITCODE | Should -Be 0 -Because $said
        } finally {
            Pop-Location
        }
        $log = [System.IO.File]::ReadAllText((Join-Path $TestDrive "$stem.log"))
        $lines = @{}
        foreach ($line in [System.IO.File]::ReadAllLines((Join-Path $TestDrive "$stem.lines"))) {
            $table, $width, $natural, $text = $line.Split(' ', 4)
            if (-not $lines.ContainsKey($table)) { $lines[$table] = [System.Collections.Generic.List[object]]::new() }
            $lines[$table].Add([pscustomobject]@{ Width = [long]$width; Over = [math]::Max(0, [long]$natural - [long]$width); Text = $text.Trim() })
        }
        # On each side of a column, in the last run.
        $gaps = @{}
        foreach ($match in [regex]::Matches($log, 'GAP (\w+) (\d+)\.')) { $gaps[$match.Groups[1].Value] = [long]$match.Groups[2].Value }
        [pscustomobject]@{
            Lines = $lines
            Gaps = $gaps
            Count = [regex]::Match($log, 'COUNT (\d+)\.').Groups[1].Value
            Elements = [regex]::Matches([System.Text.Encoding]::Latin1.GetString([System.IO.File]::ReadAllBytes((Join-Path $TestDrive "$stem.pdf"))), '/Type */StructElem').Count
            Mins = [regex]::Match($log, 'MINS (\d/\d)\.').Groups[1].Value
            Source = [System.IO.File]::ReadAllText((Join-Path $TestDrive "$stem.tex"))
        }
    }

    $script:CanRender = (Get-Command quarto -ErrorAction SilentlyContinue) -and (Get-Command lualatex -ErrorAction SilentlyContinue)
    if ($script:CanRender) {
        $script:Without = Get-TableLine
        $script:With = Get-TableLine -WithFilter
    }
}

Describe 'The head of a column' {
    BeforeEach {
        if (-not $script:CanRender) { Set-ItResult -Skipped -Because 'Quarto or LuaLaTeX is not installed' }
    }

    It 'is divided inside a word without the filter, and whole with it: <Word>' -ForEach @(
        @{ Name = 'spare'; Word = 'Nekrotisierende' }
        @{ Name = 'spare'; Word = 'Enterokolitis' }
        @{ Name = 'gaps'; Word = 'Zusammengefasst' }
        @{ Name = 'names'; Word = 'Wundinfektionsrate' }
        @{ Name = 'over'; Word = 'Referenzdatensatz' }
        @{ Name = 'across'; Word = 'Enterokolitis' }
        @{ Name = 'aware'; Word = 'AWaRe' }
    ) {
        $script:Without.Lines[$Name].Text | Should -Not -Contain $Word
        $script:With.Lines[$Name].Text | Should -Contain $Word
        $script:With.Lines[$Name].Text -match '-$' | Should -BeNullOrEmpty
    }

    It 'keeps every width to the point where <Why>: <Name>' -ForEach @(
        @{ Name = 'fits'; Why = 'every head fits' }
        @{ Name = 'letter'; Why = 'a head has no place to divide' }
    ) {
        $script:With.Lines[$Name].Width | Should -Be $script:Without.Lines[$Name].Width
        $script:With.Lines[$Name].Text | Should -Be $script:Without.Lines[$Name].Text
    }

    It 'takes the room from what the other columns have to spare, and none of their lines divides anew' {
        # Behind the head that gains the room, in the order in which the lines are set.
        $of = { param($Run) $Run.Lines.spare.Text[$Run.Lines.spare.Text.IndexOf('Rate')..($Run.Lines.spare.Count - 1)] }
        & $of $script:With | Should -Be (& $of $script:Without)
        # Each gives in proportion to what it has.
        $before, $after = foreach ($run in $script:Without, $script:With) {
            , @('Bakterien', 'Rate', 'Anteil').ForEach({ $text = $_; $run.Lines.spare.Where({ $_.Text -eq $text })[0].Width })
        }
        foreach ($i in 0..2) { $after[$i] | Should -BeLessThan $before[$i] }
        ($before[0] - $after[0]) | Should -BeGreaterThan ($before[1] - $after[1]) -Because 'the names have the most to spare'
    }

    It 'takes it from the gaps next, so that every line stays as it was' {
        $script:With.Gaps.spare | Should -Be $script:Without.Gaps.spare -Because 'the others have enough to spare there'
        $script:With.Gaps.gaps | Should -BeLessThan $script:Without.Gaps.gaps
        $script:With.Gaps.gaps | Should -BeGreaterThan ($script:Without.Gaps.gaps / 2)
        $script:With.Lines.gaps.Where({ $_.Text -match '^\d|Bakterien|Zahl' }).Text |
            Should -Be $script:Without.Lines.gaps.Where({ $_.Text -match '^\d|Bakterien|Zahl' }).Text
        # The text of a column without a line to spare is as wide as before, or by a fraction of a point less.
        $before, $after = foreach ($run in $script:Without, $script:With) { $run.Lines.gaps.Where({ $_.Text -eq 'Zahl' })[0].Width }
        [math]::Abs($before - $after) | Should -BeLessThan (3 * 65536)
    }

    It 'takes it from the names last, which go on more lines and keep their words' {
        $names = { param($Run) $Run.Lines.names.Where({ $_.Text -match 'Gram|Stäb|nicht|Kleb' }).Text }
        & $names $script:Without | Should -Be 'Gramnegative Stäbchen, nicht Klebsiella'
        & $names $script:With | Should -HaveCount 2
        (& $names $script:With) -join ' ' | Should -Be 'Gramnegative Stäbchen, nicht Klebsiella'
    }

    It 'leaves the names their longest word with its indent, and what a no-break space holds together' {
        foreach ($run in $script:Without, $script:With) {
            $run.Lines.indent.Text | Should -Contain 'Koagulasenegative'
            $run.Lines.further.Text | Should -Contain 'Koagulasenegative'
            $tied = $run.Lines.tied.Where({ $_.Text -match 'Gruppe' })
            $tied.Text | Should -Be 'Stamm 12 der Gruppe B'
            $tied.Over | Should -Be 0
        }
        foreach ($table in 'indent', 'further', 'tied') {
            # Where more is wanting than the names can give, the gaps have given their half before.
            $script:With.Gaps[$table] | Should -Be ($script:Without.Gaps[$table] / 2) -Because $table
            # And the names have given all that they can: a point less would divide the word.
            $given = { param($Run) $Run.Lines[$table].Where({ $_.Text -match 'Koag|Stamm' })[0].Width }
            (& $given $script:With) | Should -BeLessThan (& $given $script:Without) -Because $table
        }
    }

    It 'leaves the names the width of a line that hangs' {
        foreach ($run in $script:Without, $script:With) {
            $run.Lines.hanging.Text | Should -Contain "1000,$('1234567890' * 5)1" -Because 'the longest line of all is read as well'
        }
        $names = { param($Run) $Run.Lines.hanging.Where({ $_.Text -match 'Pilze|Koag|gative' }).Text }
        & $names $script:Without | Should -Be 'Pilze', 'Koagulasenegative'
        & $names $script:With | Should -Be 'Pilze', 'Koagulasenegative'
        $script:Without.Lines.hanging.Text | Should -Not -Contain 'Enterokolitis'
        $script:With.Lines.hanging.Text | Should -Contain 'Enterokolitis'
    }

    It 'brings no figure that reaches into a gap closer to the next column, unless its word has room by it' {
        # The least that stands behind the figures of a table: a gap on each side of two columns, or the one behind the
        # last column.
        $space = {
            param($Run, $Table, [int]$First = 5, [int]$Gaps = 2)
            $Run.Lines[$Table].Where({ $_.Text -match '^\(10' }) | Select-Object -First $First |
                ForEach-Object { $Gaps * $Run.Gaps[$Table] - $_.Over } | Measure-Object -Minimum | ForEach-Object Minimum
        }
        foreach ($table in 'reach', 'spanned', 'last', 'closer') {
            $script:Without.Lines[$table].Text | Should -Not -Contain 'Zusammengefasst'
            $script:With.Lines[$table].Text | Should -Contain 'Zusammengefasst'
            $script:With.Gaps[$table] | Should -BeLessThan $script:Without.Gaps[$table] -Because 'the figures have to keep something of it'
        }
        # As far apart as before, and no column keeps more than that takes.
        foreach ($case in @{ Table = 'reach'; First = 3 }, @{ Table = 'spanned'; First = 3 }, @{ Table = 'last'; Gaps = 1 }) {
            $before, $after = foreach ($run in $script:Without, $script:With) { & $space $run @case }
            [math]::Abs($after - $before) | Should -BeLessThan 2000 -Because $case.Table
        }
        # Closer where the head has its room by it, and a third of what stands on each side of a column always stays.
        & $space $script:With 'closer' | Should -BeLessThan (& $space $script:Without 'closer')
        & $space $script:With 'closer' | Should -BeGreaterThan ($script:Without.Gaps.closer / 3)
        # No closer where it would have to be less for that.
        $script:With.Lines.least.Text | Should -Not -Contain 'Wundinfektionsrate'
        & $space $script:With 'least' | Should -BeGreaterThan ((& $space $script:Without 'least') - 2000)
    }

    It 'leaves a table as wide as it was' {
        foreach ($table in 'spare', 'gaps', 'reach', 'closer', 'least') {
            $before, $after = foreach ($run in $script:Without, $script:With) {
                # The cells of the last row, and the gaps between them: gt leaves none before the first column.
                $columns = ($script:Tables | Where-Object Name -EQ $table).Share.Count
                $heads = $run.Lines[$table].Where({ $_.Text -cmatch '^(Bakterien|12|\(1|1)' }) | Select-Object -First $columns
                ($heads | Measure-Object Width -Sum).Sum + (2 * $columns - 1) * $run.Gaps[$table]
            }
            [math]::Abs($after - $before) | Should -BeLessThan 20000 -Because $table
        }
    }

    It 'is measured without a trace: a counter that a cell or a head over columns moves moves once for each' {
        $script:Without.Count | Should -Be 2
        $script:With.Count | Should -Be 2
    }

    It 'is measured without a trace: the structure of a tagged PDF has nothing of it' {
        $all = $script:Tables
        try {
            # One whose heads fit, one in which all cells are measured, and one with a head that is tried first.
            $script:Tables = @($all | Where-Object Name -In 'fits', 'spare', 'divided')
            $elements = (Get-TableLine -Tagged).Elements
            $elements | Should -BeGreaterThan 20 -Because 'the PDF has tags'
            (Get-TableLine -Tagged -WithFilter).Elements | Should -Be $elements
        } finally {
            $script:Tables = $all
        }
    }

    It 'is divided still where no width is enough, and the table stays as wide as the text' {
        $script:With.Lines.toolong.Text -match '-$' | Should -Not -BeNullOrEmpty
        # Every column has the same width as every other one that lacks room.
        $script:With.Lines.toolong.Where({ $_.Text -match '^\d$' }).Width | Measure-Object -Minimum -Maximum |
            ForEach-Object { ($_.Maximum - $_.Minimum) / $_.Minimum | Should -BeLessThan 0.5 }
    }

    It 'is divided after its slash where the whole has no room, and only there' {
        $script:Without.Lines.slash.Text -match '-$' | Should -Not -BeNullOrEmpty
        $script:With.Lines.slash.Text.Where({ $_ -match 'Sepsis|Bakteriurie' }) |
            Should -Be 'Sepsis/', 'Bakteriurie', 'Sepsis/Bakteriurie'
    }

    It 'leaves a head over several columns the width of them all' {
        $width = { param($Run, $Text) $Run.Lines.across.Where({ $_.Text -eq $Text })[0].Width }
        $gain = (& $width $script:With 'Beide') - (& $width $script:Without 'Beide')
        $gain | Should -BeGreaterThan 0 -Because 'the names have given some of it'
        # The names give what the two columns gain together.
        (& $width $script:Without 'Bakterien') - (& $width $script:With 'Bakterien') - $gain |
            ForEach-Object { [math]::Abs($_) } | Should -BeLessThan 1000
    }

    It 'keeps its words whole over several columns, too, and its lines where they divide none' {
        # The head is tried in a box first, and its lines are the last that hold its words.
        $lines = { param($Run, $Name, $Words) $Run.Lines[$Name].Text.Where({ $_ -match $Words }) | Select-Object -Last 2 }
        & $lines $script:Without 'divided' 'nach Art|im Jahr' | Select-Object -First 1 | Should -Match '-$'
        (& $lines $script:With 'divided' 'nach Art|im Jahr') -join ' ' | Should -Be 'Rate nach Art der Resistenz im Jahr'
        # To the left margin alone, the second "der" would stand on the second line.
        foreach ($run in $script:Without, $script:With) {
            & $lines $run 'undivided' 'Patienten|Therapie' | Should -Be 'Anteil der Patienten mit der', 'Therapie'
        }
    }
}

Describe 'An interval without an upper limit' {
    BeforeEach {
        if (-not $script:CanRender) { Set-ItResult -Skipped -Because 'Quarto or LuaLaTeX is not installed' }
    }

    It 'ends a line at its dash where the column is too narrow for it, and not inside its word' {
        # The font has one letter for two f's.
        $lines = { param($Run) $Run.Lines.open.Text.Replace('ﬀ', 'ff').Where({ $_ -match '–|fen' }) }
        (& $lines $script:Without) -match '-$' | Should -Not -BeNullOrEmpty
        & $lines $script:With | Should -Be @(
            '(50,0–', 'offen)', '(50,0–offen)**', '98,5 (50,0–offen)'
            '(50,0–', 'offen)', '(50,0–offen)**', '(50,0–offen)')
    }

    It 'leaves a head beside it the room that it does not take in two lines, and stays on one where it has the room' {
        $lines = { param($Table) $script:With.Lines[$Table].Text.Replace('ﬀ', 'ff').Where({ $_ -match '–|fen' }) }
        $script:Without.Lines.dashes.Text | Should -Not -Contain 'Wundinfektionsrate'
        $script:With.Lines.dashes.Text | Should -Contain 'Wundinfektionsrate'
        & $lines 'dashes' | Should -Be (@('(50,0–', 'offen)*') * 6)
        $script:With.Gaps.dashes | Should -Be $script:Without.Gaps.dashes -Because 'the columns of the intervals have enough to spare'
        $script:With.Lines.fitting.Text | Should -Contain 'Wundinfektionsrate'
        & $lines 'fitting' | Should -Be (@('(50,0–offen)**') * 5)
    }
}

Describe 'A word of a report' {
    BeforeEach {
        if (-not $script:CanRender) { Set-ItResult -Skipped -Because 'Quarto or LuaLaTeX is not installed' }
    }

    It 'does not divide where it is the name AWaRe, in a cell that is too narrow for it, too' {
        $script:Without.Lines.cell.Text | Should -Not -Contain 'AWaRe'
        $script:With.Lines.cell.Text | Should -Contain 'AWaRe'
    }

    It 'leaves 3 letters on each line at the least in Greek, and as many as before in German' {
        $greek = $script:Tables
        try {
            # The words are not the point here, and the standard font has no Greek letters.
            $script:Tables = @($greek | Where-Object Name -EQ 'fits')
            (Get-TableLine -Language 'el').Mins | Should -Be '1/1'
            (Get-TableLine -Language 'el' -WithFilter).Mins | Should -Be '3/3'
        } finally {
            $script:Tables = $greek
        }
        $script:With.Mins | Should -Be $script:Without.Mins
    }
}

Describe 'The filter that hands over the cells' {
    BeforeEach {
        if (-not $script:CanRender) { Set-ItResult -Skipped -Because 'Quarto or LuaLaTeX is not installed' }
    }

    It 'leaves a table as it is whose columns have <What>' -ForEach @(
        @{ What = 'widths of their own'; Columns = 'lrr' }
        @{ What = 'one share of the line beside widths of their own'
            Columns = '@{\extracolsep{\fill}}>{\raggedright\arraybackslash}p{\dimexpr 0.38\linewidth -2\tabcolsep-1.5\arrayrulewidth}|lr' }
    ) {
        $table = "\begin{longtable}{$Columns}`n\toprule`n & A/B & C \\ `n\midrule\endhead`nx & 1 & 2 \\ `n\bottomrule`n\end{longtable}"
        $path = Join-Path $TestDrive 'plain.md'
        [System.IO.File]::WriteAllText($path,
            "---`ntitle: Plain`nfilters:`n  - path: `"$script:Filter`"`n    at: post-quarto`n---`n`n``````{=latex}`n$table`n```````n")
        $said = & quarto render $path --to latex 2>&1 | Out-String
        $LASTEXITCODE | Should -Be 0 -Because $said
        $tex = [System.IO.File]::ReadAllText((Join-Path $TestDrive 'plain.tex'))
        # Quarto gives a table without a caption a star, so that it counts for none.
        $tex.Substring($tex.IndexOf('\begin{document}')).Replace('longtable*}', 'longtable}') | Should -Match ([regex]::Escape($table))
    }

    It 'is named by every report that repairs gt''s footnotes, before the one that keeps tables whole' {
        $repairing = foreach ($file in Get-ChildItem -LiteralPath $script:ReportsRoot -Filter '_quarto.yml' -File -Recurse) {
            $filters = @((ConvertFrom-Yaml ([System.IO.File]::ReadAllText($file.FullName))).filters)
            if ($filters -contains '../filters/split-gt-footnote-block.lua') { @{ Report = $file.Directory.Name; Filters = $filters } }
        }
        $repairing.Report | Should -Be 'Partner-Report', 'Reference-Report'
        foreach ($one in $repairing) {
            $behind = @($one.Filters.Where({ $_ -is [System.Collections.IDictionary] -and $_.at -eq 'post-quarto' }).path)
            $behind | Should -Be '../filters/room-for-heads.lua', '../filters/keep-tables-whole.lua' -Because $one.Report
        }
    }
}
