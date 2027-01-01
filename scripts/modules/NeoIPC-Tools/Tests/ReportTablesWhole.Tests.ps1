#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Gates that a table of a report's PDF stands on one page where it fits on one.

.DESCRIPTION
    LaTeX's longtable divides a table wherever a page ends. A piece of LaTeX that a filter puts into the
    preamble begins a new page before a table that fits on a page and not on the rest of the current one.
    LuaLaTeX sets the same tables with and without it here, each row writing its page to the log as the page
    goes out: tables that fit, among them one with wrapped lines, one with a foot, and one on a landscape
    page, stand on one page; tables far longer than a page keep every row, on the pages they had before, or,
    where their rows stand in groups or as a tree, on pages that end between two of these. A small render
    holds the filter to its task, and a configuration check every report that repairs gt's footnotes to list
    it. The compiled tests skip where LuaLaTeX is absent, the render where Quarto is.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/ReportTablesWhole.Tests.ps1
#>

BeforeAll {
    Import-Module powershell-yaml -ErrorAction Stop

    $script:ReportsRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..' 'reports')).Path
    $script:Piece = Join-Path $script:ReportsRoot 'filters' 'keep-tables-whole.tex'

    # A longtable as gt writes it, each row of which writes its page to the log.
    # With -Group, a heading stands above every so many of them, marked as the filter marks it. With -Branch,
    # every so many of them are a branch of a tree, marked the same way and without a heading.
    function script:Get-TableSource {
        param([string]$Name, [int]$Rows, [int]$Lines = 1, [switch]$Foot, [int]$Group, [int]$Branch, [switch]$Unmarked)

        $cell = @('line') * $Lines -join '\newline '
        $mark = $Unmarked ? '' : '\noalign{\neoipcgroup}'
        @(
            "\gdef\measured{$Name}"
            '\begin{longtable}{>{\raggedright}m{0.3\linewidth}m{0.3\linewidth}}'
            "\caption{$Name}\tabularnewline\toprule A & B \\ \midrule\endhead"
            if ($Foot) { '\midrule foot & foot \\ \endfoot' }
            foreach ($row in 1..$Rows) {
                if ($Group -and $row % $Group -eq 1) {
                    "\midrule\addlinespace[2.5pt]$mark \multicolumn{2}{l}{Group} \\[2.5pt] \midrule"
                }
                ($Branch -and $row -gt 1 -and $row % $Branch -eq 1 ? $mark : '') + "\marked{$Name}{$row}r$row & $cell \\"
            }
            '\bottomrule'
            '\end{longtable}'
            'Notes.\par'
        )
    }

    # The tables, each beneath a text two thirds down a page of its own.
    $script:Tables = @(
        @{ Name = 'fits'; Rows = 30 }
        @{ Name = 'wraps'; Rows = 12; Lines = 3 }
        @{ Name = 'foot'; Rows = 30; Foot = $true }
        @{ Name = 'short'; Rows = 5 }
        @{ Name = 'long'; Rows = 150 }
        @{ Name = 'chunks'; Rows = 450 }
    )
    # Tables of nearly a page's height, and some of several pages, beneath a text of the height given.
    $script:High = @(
        @{ Name = 'nogroups'; Above = 60; Rows = 40 }
        @{ Name = 'groups'; Above = 60; Rows = 40; Group = 10 }
        @{ Name = 'lowgroups'; Above = 140; Rows = 40; Group = 10 }
        @{ Name = 'onegroup'; Above = 60; Rows = 40; Group = 39 }
        @{ Name = 'unmarked'; Above = 60; Rows = 40; Group = 10; Unmarked = $true }
        @{ Name = 'branches'; Above = 60; Rows = 42; Branch = 7 }
        @{ Name = 'unmarkedbranches'; Above = 60; Rows = 42; Branch = 7; Unmarked = $true }
        @{ Name = 'longbranches'; Above = 60; Rows = 175; Branch = 7 }
        @{ Name = 'longgroups'; Above = 60; Rows = 170; Group = 10 }
        @{ Name = 'longfoot'; Above = 140; Rows = 170; Group = 10; Foot = $true }
        @{ Name = 'fewbranches'; Above = 60; Rows = 170; Branch = 57 }
        @{ Name = 'lowbranches'; Above = 215; Rows = 175; Branch = 7 }
    )
    # A table of nearly a page's height with groups and a foot, for each height of the text above it, in steps
    # lower than the foot and over more than the height of a group: at some of them, one group more has room
    # only without the foot.
    $script:Footed = 0..25 | ForEach-Object { [pscustomobject]@{ Name = "footed$_"; Height = 60 + 10 * $_ } }
    # The same table once more for each height of the text above it, in steps finer than the depth of a line
    # with descenders, from where the page has room for the table to where it has none.
    $script:Edge = 0..59 | ForEach-Object { [pscustomobject]@{ Name = "edge$_"; Height = 455 + $_ / 2 } }
    # Five lines of notes at the end of a page, for each height of the space above them, from where the page
    # holds them all to where the last two go on to the next. A table follows them, or a section. Once more with
    # a space that can shrink, as those of a report's page can, so that the page may hold more than its height.
    $script:Over = 0..35 | ForEach-Object { [pscustomobject]@{ Name = "over$_"; Height = 590 + $_; Shrink = 0 } }
    $script:Shrunk = 0..65 | ForEach-Object { [pscustomobject]@{ Name = "shrunk$_"; Height = 590 + $_; Shrink = 30 } }
    # Tables of nearly a page's height with a heading above them, the lower the less of the page is left.
    $script:Headed = 60, 110, 120, 130, 140 | ForEach-Object { [pscustomobject]@{ Name = "headed$_"; Above = $_ } }
    # Six notes of a line each beneath the text of a landscape page and of a portrait one, for each height of the
    # space above them, from where the page holds them all to where more than two go on to the next.
    $script:Noted = foreach ($page in @{ Name = 'wide'; From = 350 }, @{ Name = 'high'; From = 575 }) {
        0..69 | ForEach-Object { [pscustomobject]@{ Name = "$($page.Name)$_"; Page = $page.Name; Height = $page.From + $_ } }
    }

    # The page of every row, by table, in the order in which the pages went out, and what the log complains of.
    function script:Get-RowPage {
        param([switch]$WithPiece)

        $source = @(
            '\documentclass[10pt]{scrartcl}'
            '\usepackage[margin=30mm,heightrounded,a4paper]{geometry}'
            '\usepackage{longtable,booktabs,array,calc,caption,pdflscape}'
            $WithPiece ? "\input{$($script:Piece -replace '\\', '/')}" : '\newcommand\neoipcgroup{}\newcommand\neoipcnewpage{\newpage}'
            '\newcommand\marked[2]{\write-1{MARK #1 #2 PAGE \thepage.}}'
            # The height of a table's rows, which stand in the box \z@ when it begins to print them.
            '\makeatletter\let\test@LT@start\LT@start'
            '\def\LT@start{\immediate\write-1{ROWS \measured\space \the\ht\z@.}\test@LT@start}\makeatother'
            # The height at which the foot of each page stands.
            '\usepackage{scrlayer-scrpage}\cfoot*{\pagemark\savepos\write-1{FOOT \thepage\space\the\lastypos.}}'
            '\begin{document}'
            foreach ($table in $script:Tables) {
                "\clearpage\vspace*{160mm}\noindent\marked{$($table.Name)}{0}Text.\par"
                Get-TableSource @table
            }
            '\begin{landscape}\vspace*{80mm}\noindent\marked{landscape}{0}Text.\par'
            Get-TableSource -Name landscape -Rows 15
            '\end{landscape}'
            '\clearpage\vspace*{140mm}\section{Heading\marked{heading}{0}}'
            Get-TableSource -Name heading -Rows 30
            foreach ($table in $script:High) {
                "\clearpage\vspace*{$($table.Above)mm}\noindent\marked{$($table.Name)}{0}Text.\par"
                $shape = $table.Clone()
                $shape.Remove('Above')
                Get-TableSource @shape
            }
            foreach ($step in $script:Footed) {
                "\clearpage\vspace*{$($step.Height)pt}\noindent\marked{$($step.Name)}{0}Text.\par"
                Get-TableSource -Name $step.Name -Rows 36 -Group 9 -Foot
            }
            foreach ($step in $script:Edge) {
                $height = $step.Height.ToString([cultureinfo]::InvariantCulture)
                "\clearpage\vspace*{${height}pt}\noindent\marked{$($step.Name)}{0}Text, by which a page goes deeper.\par"
                Get-TableSource -Name $step.Name -Rows 10
            }
            foreach ($step in $script:Headed) {
                "\clearpage\vspace*{$($step.Above)mm}\section{Heading\marked{$($step.Name)}{0}}"
                Get-TableSource -Name $step.Name -Rows 30 -Group 5
            }
            # Nothing stands above this table, on a page that is empty but for what prints nothing.
            '\clearpage\marked{top}{0}'
            Get-TableSource -Name top -Rows 170 -Group 10
            # Five millimetres above and beneath the middle of the page.
            foreach ($above in 60, 109, 119, 140) {
                "\clearpage\vspace*{${above}mm}\noindent\marked{section$above}{0}Text.\par\neoipcnewpage"
                "\section{Heading\marked{section$above}{1}}Text.\par"
            }
            foreach ($step in @($script:Over) + $script:Shrunk) {
                foreach ($what in 'table', 'section') {
                    "\clearpage\noindent\marked{$what$($step.Name)}{0}Text.\par\vspace*{$($step.Height)pt minus $($step.Shrink)pt}"
                    # A line goes deeper by the letters y, p, and g.
                    @('Note, by a page.\par') * 4
                    "\marked{$what$($step.Name)}{100}Note, by a page.\par"
                    if ($what -eq 'table') { Get-TableSource -Name "table$($step.Name)" -Rows 5 }
                    else { "\neoipcnewpage\section{Heading\marked{section$($step.Name)}{1}}Text.\par" }
                }
            }
            foreach ($step in $script:Noted) {
                if ($step.Name -eq 'wide0') {
                    '\clearpage\pagewidth=297mm\pageheight=210mm\paperwidth=297mm\paperheight=210mm'
                    '\newgeometry{layoutwidth=297mm,layoutheight=210mm,margin=25mm,footskip=20mm,heightrounded}'
                } elseif ($step.Name -eq 'high0') {
                    '\clearpage\pagewidth=210mm\pageheight=297mm\paperwidth=210mm\paperheight=297mm\restoregeometry'
                }
                $notes = @(
                    '{\setlength{\parskip}{0pt}\widowpenalty=10000 \clubpenalty=10000 '
                    # A mark in front of a line would stay behind on the page that the line leaves.
                    foreach ($note in 1..6) { "Note\marked{$($step.Name)}{$note}, by a page.\par" }
                    '}'
                )
                "\clearpage\noindent\marked{$($step.Name)}{0}Text.\par\vspace*{$($step.Height)pt}"
                if ($WithPiece) { '\ifdim\textwidth>\textheight\neoipcmeasurenotes'; $notes; '\neoipcnotesmeasured\fi' }
                $notes
            }
            '\end{document}'
        ) -join "`n"
        $name = $WithPiece ? 'with' : 'without'
        [System.IO.File]::WriteAllText((Join-Path $TestDrive "$name.tex"), $source)
        Push-Location $TestDrive
        try {
            # The second run has the widths that the first one wrote down.
            foreach ($run in 1, 2) { $said = & lualatex -interaction=nonstopmode "$name.tex" 2>&1 | Out-String }
            $LASTEXITCODE | Should -Be 0 -Because $said
        } finally {
            Pop-Location
        }
        $log = [System.IO.File]::ReadAllText((Join-Path $TestDrive "$name.log"))
        $pages = @{}
        foreach ($mark in [regex]::Matches($log, 'MARK (\w+) (\d+) PAGE (\d+)\.')) {
            $table = $mark.Groups[1].Value
            if (-not $pages.ContainsKey($table)) { $pages[$table] = [System.Collections.Generic.List[object]]::new() }
            $pages[$table].Add([pscustomobject]@{ Row = [int]$mark.Groups[2].Value; Page = [int]$mark.Groups[3].Value })
        }
        $heights = @{}
        foreach ($mark in [regex]::Matches($log, 'ROWS (\w+) ([\d.]+)pt\.')) { $heights[$mark.Groups[1].Value] = $mark.Groups[2].Value }
        $feet = @{}
        foreach ($mark in [regex]::Matches($log, 'FOOT (\d+) (\d+)\.')) { $feet[[int]$mark.Groups[1].Value] = [long]$mark.Groups[2].Value }
        [pscustomobject]@{
            Pages = $pages; Heights = $heights; Feet = $feet
            Complaints = @([regex]::Matches($log, '(?m)^Overfull \\vbox.*$').Value)
        }
    }

    $script:HasLatex = [bool](Get-Command lualatex -ErrorAction SilentlyContinue)
    if ($script:HasLatex) {
        $script:Without = Get-RowPage
        $script:With = Get-RowPage -WithPiece
    }
}

Describe 'A table in LaTeX' {
    BeforeEach {
        if (-not $script:HasLatex) { Set-ItResult -Skipped -Because 'LuaLaTeX is not installed' }
    }

    It 'stands on the page after its text where it fits on a page and not on the rest of one: <_>' -ForEach 'fits', 'wraps', 'foot', 'landscape' {
        $text, $rows = $script:Without.Pages[$_].Where({ $_.Row -eq 0 }, 'Split')
        @($rows.Page | Select-Object -Unique).Count | Should -Be 2 -Because 'the piece has nothing to do otherwise'
        $rows[0].Page | Should -Be $text[0].Page

        $text, $rows = $script:With.Pages[$_].Where({ $_.Row -eq 0 }, 'Split')
        $rows.Page | Select-Object -Unique | Should -Be ($text[0].Page + 1)
    }

    It 'is not divided where the page is short of room by less than the depth of a line' {
        $beneath = foreach ($step in $script:Edge) {
            $text, $rows = $script:With.Pages[$step.Name].Where({ $_.Row -eq 0 }, 'Split')
            $pages = @($rows.Page | Select-Object -Unique)
            $pages | Should -HaveCount 1 -Because "the text above the table is $($step.Height) pt high"
            $pages[0] -eq $text[0].Page
        }
        $beneath | Select-Object -Unique | Should -Be $true, $false -Because 'the steps go over the edge'
    }

    It 'is divided between two groups of its rows where more than half a page would stay empty' {
        $text, $rows = $script:With.Pages.groups.Where({ $_.Row -eq 0 }, 'Split')
        $rows.Row | Should -Be (1..40)
        $byGroup = $rows | Group-Object { [int][math]::Floor(($_.Row - 1) / 10) } |
            ForEach-Object { @($_.Group.Page | Select-Object -Unique) -join '+' }
        # As many groups as the page has room for, and none of them torn.
        $byGroup | Should -Be @("$($text[0].Page)", "$($text[0].Page)", "$($text[0].Page + 1)", "$($text[0].Page + 1)")
    }

    It 'is divided between two branches where its rows stand as a tree' {
        $text, $rows = $script:With.Pages.branches.Where({ $_.Row -eq 0 }, 'Split')
        $rows.Row | Should -Be (1..42)
        $pages = $rows | Group-Object { [int][math]::Floor(($_.Row - 1) / 7) } |
            ForEach-Object { @($_.Group.Page | Select-Object -Unique) -join '+' }
        $pages | Should -HaveCount 6
        $pages[0] | Should -Be "$($text[0].Page)"
        $pages | Select-Object -Unique | Should -Be @("$($text[0].Page)", "$($text[0].Page + 1)")
        # No branch more has room on the first page than the piece leaves there.
        $before, $after = foreach ($run in $script:Without, $script:With) {
            $first = $run.Pages.branches[0].Page
            $run.Pages.branches.Where({ $_.Page -eq $first }).Count - 1
        }
        $before - $after | Should -BeGreaterOrEqual 0
        $before - $after | Should -BeLessThan 7
    }

    It 'is as high with the marks as without them: <_>' -ForEach 'groups', 'branches' {
        $unmarked = $script:With.Heights[$_ -eq 'groups' ? 'unmarked' : 'unmarkedbranches']
        $unmarked | Should -Not -BeNullOrEmpty
        $script:With.Heights[$_] | Should -Be $unmarked
    }

    It 'tears no group where a foot stands beneath the part on the first page' {
        $divided = foreach ($step in $script:Footed) {
            $text, $rows = $script:With.Pages[$step.Name].Where({ $_.Row -eq 0 }, 'Split')
            $rows.Row | Should -Be (1..36)
            foreach ($group in $rows | Group-Object { [int][math]::Floor(($_.Row - 1) / 9) }) {
                $group.Group.Page | Select-Object -Unique |
                    Should -HaveCount 1 -Because "the text above the table is $($step.Height) pt high"
            }
            $rows[0].Page -eq $text[0].Page -and $rows[-1].Page -gt $text[0].Page
        }
        $divided | Should -Contain $true
    }

    It 'moves as a whole where <Why>: <Name>' -ForEach @(
        @{ Name = 'nogroups'; Why = 'its rows stand in no groups' }
        @{ Name = 'lowgroups'; Why = 'less than half a page would stay empty' }
        @{ Name = 'onegroup'; Why = 'the page has no room for its first group' }
    ) {
        $text, $rows = $script:With.Pages[$Name].Where({ $_.Row -eq 0 }, 'Split')
        $rows.Row | Should -Be (1..40)
        $rows.Page | Select-Object -Unique | Should -Be ($text[0].Page + 1)
    }

    It 'stays beneath its text where the page has room for it' {
        $script:With.Pages.short.Page | Select-Object -Unique | Should -HaveCount 1
    }

    It 'keeps every row, once and in order: <Name>' -ForEach @(
        @{ Name = 'fits'; Rows = 30 }, @{ Name = 'wraps'; Rows = 12 }, @{ Name = 'foot'; Rows = 30 }
        @{ Name = 'landscape'; Rows = 15 }, @{ Name = 'long'; Rows = 150 }, @{ Name = 'chunks'; Rows = 450 }
    ) {
        $script:With.Pages[$Name].Row | Should -Be (0..$Rows)
    }

    It 'ends each page between two <What> where it is longer than a page: <Name>' -ForEach @(
        @{ Name = 'longbranches'; What = 'branches'; Last = 175; Size = 7 }
        @{ Name = 'longgroups'; What = 'groups'; Last = 170; Size = 10 }
        @{ Name = 'longfoot'; What = 'groups'; Last = 170; Size = 10 }
        @{ Name = 'top'; What = 'groups'; Last = 170; Size = 10 }
    ) {
        $text, $rows = $script:With.Pages[$Name].Where({ $_.Row -eq 0 }, 'Split')
        $rows.Row | Should -Be (1..$Last)
        foreach ($part in $rows | Group-Object { [int][math]::Floor(($_.Row - 1) / $Size) }) {
            $part.Group.Page | Select-Object -Unique | Should -HaveCount 1 -Because "row $($part.Group[0].Row) begins the part"
        }
        $rows[0].Page | Should -Be $text[0].Page
        $pages = @($rows | Group-Object Page -NoElement)
        $pages.Count | Should -BeGreaterThan 3
        # Every page between the first and the last lacks less than one part.
        $before = $script:Without.Pages[$Name].Where({ $_.Row -ge 1 }) | Group-Object Page -NoElement
        $full = $before[1].Count
        foreach ($page in $pages[1..($pages.Count - 2)]) {
            $page.Count | Should -BeGreaterThan ($full - $Size)
            $page.Count | Should -BeLessOrEqual $full
        }
    }

    It 'ends a page as before where the last branch would leave more than half of it empty, or it has none' {
        $before, $after = foreach ($run in $script:Without, $script:With) {
            , @($run.Pages.fewbranches.Where({ $_.Row -ge 1 }) | Group-Object Page | ForEach-Object { $_.Group[-1].Row })
        }
        # The first branch ends high on the second page, the second one low on the third.
        $before[1] | Should -BeGreaterThan 57
        $after[0..1] | Should -Be $before[0..1]
        $after[2] | Should -Be 114
        $after[-1] | Should -Be 170
    }

    It 'begins on the next page, and ends each between two branches, where the present one has room for no row' {
        $text, $rows = $script:With.Pages.lowbranches.Where({ $_.Row -eq 0 }, 'Split')
        $rows.Row | Should -Be (1..175)
        $rows[0].Page | Should -Be ($text[0].Page + 1)
        foreach ($part in $rows | Group-Object { [int][math]::Floor(($_.Row - 1) / 7) }) {
            $part.Group.Page | Select-Object -Unique | Should -HaveCount 1
        }
    }

    It 'divides as before where it is longer than a page and has no such place: <_>' -ForEach 'long', 'chunks' {
        $before, $after = foreach ($run in $script:Without, $script:With) {
            $first = $run.Pages[$_][0].Page
            , @($run.Pages[$_].Page.ForEach({ $_ - $first }))
        }
        $after[-1] | Should -BeGreaterOrEqual 2
        $after | Should -Be $before
    }

    It 'does not leave a heading behind that stands directly above it' {
        $script:With.Pages.heading[1].Page | Should -Be $script:With.Pages.heading[0].Page
    }

    It 'is divided between two groups of its rows directly beneath a heading, too, however low that stands' {
        $torn = foreach ($step in $script:Headed) {
            $heading, $rows = $script:With.Pages[$step.Name].Where({ $_.Row -eq 0 }, 'Split')
            $rows.Row | Should -Be (1..30)
            $byGroup = $rows | Group-Object { [int][math]::Floor(($_.Row - 1) / 5) } |
                ForEach-Object { @($_.Group.Page | Select-Object -Unique) -join '+' }
            $byGroup | Select-Object -Unique |
                Should -Be @("$($heading[0].Page)", "$($heading[0].Page + 1)") -Because "the space above the heading is $($step.Above) mm high"
            $before = $script:Without.Pages[$step.Name].Where({ $_.Row -ge 1 }) |
                Group-Object { [int][math]::Floor(($_.Row - 1) / 5) } |
                ForEach-Object { @($_.Group.Page | Select-Object -Unique).Count }
            [pscustomobject]@{ Above = $step.Above; Torn = $before -contains 2 }
        }
        # LaTeX itself tears a group there, in the lower half of the page as well.
        $torn.Where({ $_.Torn }).Above | Should -Not -BeNullOrEmpty
        $torn.Where({ $_.Torn -and $_.Above -gt 118 }) | Should -Not -BeNullOrEmpty
    }

    It 'follows notes that go on to the next page, and leaves no page for them alone: <What>, <Space>' -ForEach @(
        @{ What = 'table'; Space = 'a fixed space above them'; Steps = 'Over' }
        @{ What = 'section'; Space = 'a fixed space above them'; Steps = 'Over' }
        @{ What = 'table'; Space = 'one that can shrink'; Steps = 'Shrunk' }
        @{ What = 'section'; Space = 'one that can shrink'; Steps = 'Shrunk' }
    ) {
        $carried = foreach ($step in (Get-Variable -Name $Steps -Scope Script -ValueOnly)) {
            $marks = $script:With.Pages["$What$($step.Name)"]
            $first = $marks.Where({ $_.Row -eq 0 })[0].Page
            $last = $marks.Where({ $_.Row -eq 100 })[0].Page
            $marks.Where({ $_.Row -in 1..5 }).Page | Select-Object -Unique |
                Should -Be ($first + 1) -Because "the space above the notes is $($step.Height) pt high"
            $last -gt $first
        }
        $carried | Select-Object -Unique | Should -Be $false, $true -Because 'the steps go over the edge'
    }

    It 'leaves no one or two lines of its notes over from a landscape page, whose foot stays in place' {
        # How many of the six notes go on to the next page, for each height of the space above them.
        $over = foreach ($run in $script:Without, $script:With) {
            , @(foreach ($step in $script:Noted | Where-Object Page -EQ 'wide') {
                    $text, $notes = $run.Pages[$step.Name].Where({ $_.Row -eq 0 }, 'Split')
                    $notes.Row | Should -Be (1..6) -Because 'the notes that are measured are not printed'
                    $notes.Where({ $_.Page -gt $text[0].Page }).Count
                })
        }
        $over[0] | Select-Object -Unique | Should -Be (0..4) -Because 'the steps go over the edge'
        # The page takes them where they are one or two, and is as it was otherwise.
        $over[1] | Should -Be $over[0].ForEach({ $_ -in 1, 2 ? 0 : $_ })
        $feet = foreach ($step in $script:Noted | Where-Object Page -EQ 'wide') { $script:With.Feet[$script:With.Pages[$step.Name][0].Page] }
        $feet | Select-Object -Unique | Should -HaveCount 1
    }

    It 'lets its notes go on from a portrait page as before, since other text follows them' {
        $before, $after = foreach ($run in $script:Without, $script:With) {
            , @(foreach ($step in $script:Noted | Where-Object Page -EQ 'high') {
                    $text, $notes = $run.Pages[$step.Name].Where({ $_.Row -eq 0 }, 'Split')
                    $notes.Where({ $_.Page -gt $text[0].Page }).Count
                })
        }
        $before | Should -Contain 1
        $after | Should -Be $before
    }

    It 'measures its notes without a trace in the counters and in the structure of a tagged PDF' {
        $notes = 'First note.\stepcounter{test}\par Second note.\par'
        $elements = foreach ($measured in '', "\neoipcmeasurenotes $notes \neoipcnotesmeasured ") {
            $name = $measured ? 'measured' : 'plain'
            $source = "\DocumentMetadata{uncompress,tagging=on,lang=en}`n\documentclass{article}`n\newcounter{test}`n" +
                [System.IO.File]::ReadAllText($script:Piece) +
                "`n\begin{document}`nText.\par $measured$notes`n\typeout{COUNT \arabic{test}.}\end{document}"
            [System.IO.File]::WriteAllText((Join-Path $TestDrive "$name.tex"), $source)
            Push-Location $TestDrive
            try { $said = & lualatex -interaction=nonstopmode "$name.tex" 2>&1 | Out-String } finally { Pop-Location }
            $LASTEXITCODE | Should -Be 0 -Because $said
            $said | Should -Match 'COUNT 1\.' -Because "the notes are $name"
            $pdf = [System.Text.Encoding]::Latin1.GetString([System.IO.File]::ReadAllBytes((Join-Path $TestDrive "$name.pdf")))
            [regex]::Matches($pdf, '/Type */StructElem').Count
        }
        $elements[0] | Should -BeGreaterThan 3 -Because 'the PDF has tags'
        $elements[1] | Should -Be $elements[0]
    }

    It 'runs over no page' {
        $script:With.Complaints | Should -BeNullOrEmpty
    }
}

Describe 'A section that a report begins on a new page' {
    It 'begins on the present one where that has more than half of its height left' {
        if (-not $script:HasLatex) { Set-ItResult -Skipped -Because 'LuaLaTeX is not installed'; return }
        foreach ($name in 'section60', 'section109') {
            $script:With.Pages[$name].Page | Select-Object -Unique | Should -HaveCount 1 -Because $name
        }
        foreach ($name in 'section119', 'section140') {
            $script:With.Pages[$name][1].Page | Should -Be ($script:With.Pages[$name][0].Page + 1) -Because $name
        }
    }
}

Describe 'The filter that keeps tables whole' {
    It 'puts the piece into the preamble of a PDF, and marks where it may divide a table' {
        if (-not (Get-Command quarto -ErrorAction SilentlyContinue)) {
            Set-ItResult -Skipped -Because 'Quarto is not installed; only a render runs the filter'
            return
        }
        $filter = (Join-Path $script:ReportsRoot 'filters' 'keep-tables-whole.lua') -replace '\\', '/'
        $path = Join-Path $TestDrive 'small.md'
        # The heading of a group as gt 1.4.0 writes it, the first beneath the rule of the table's head.
        $rule = '\midrule\addlinespace[2.5pt]'
        $heading = '\multicolumn{2}{>{\raggedright\arraybackslash}m{\dimexpr 1\linewidth-2\tabcolsep\relax}}{Group} \\[2.5pt]'
        $table = @(
            '\begin{longtable}{ll}'
            "\toprule A & B \\ $rule\endhead"
            foreach ($group in 1..2) { if ($group -gt 1) { $rule }; $heading; $rule; "r$group & x \\" }
            '\bottomrule'
            '\end{longtable}'
        ) -join "`n"
        # A tree of rows as gt writes it: 3.75 pt for each of its first five levels, and an en space, which the
        # reports put before the label, for each level more. A row under a head that is repeated is none of it.
        $en = [char]0x2002
        $tree = @(
            '\begin{longtable}{ll}'
            "\toprule \hspace*{7.5pt} A & B \\ $rule\endhead"
            'Total & x \\ '
            '\hspace*{3.75pt} Bacteria & x \\ '
            '{\bfseries \hspace*{18.75pt} Order} & x \\ '
            "{\itshape \hspace*{18.75pt} ${en}Family} & x \\ "
            "{\itshape \hspace*{18.75pt} ${en}${en}Species 1} & x \\ "
            "{\itshape \hspace*{18.75pt} ${en}${en}Species 2} & x \\ "
            "{\itshape \hspace*{18.75pt} ${en}Second family} & x \\ "
            '\hspace*{3.75pt} Fungi & x \\ '
            # The room before a figure is none of the row's depth.
            'Unknown & \hspace*{18.75pt} x \\ '
            '\hspace*{11.25pt} Genus & x \\ '
            # A row that is held to the one above it.
            '\hspace*{7.5pt} Not shown\neoipcwithabove{} & x \\ '
            'Last & x \\ '
            # A row that stands for itself, as deep as the one above it.
            'Own & x\neoipcapart{} \\ '
            '\bottomrule'
            '\end{longtable}'
        ) -join "`n"
        [System.IO.File]::WriteAllText($path,
            ("---`ntitle: Small`nfilters:`n  - path: `"$filter`"`n    at: post-quarto`n---`n`nText.`n`n" +
             "``````{=latex}`n$table`n```````n`n{{< pagebreak >}}`n`n``````{=latex}`n$tree`n```````n"))
        $said = & quarto render $path --to latex 2>&1 | Out-String
        $LASTEXITCODE | Should -Be 0 -Because $said
        $tex = [System.IO.File]::ReadAllText((Join-Path $TestDrive 'small.tex'))
        $body = $tex.IndexOf('\begin{document}')
        $preamble = $tex.Substring(0, $body)
        $preamble | Should -Match ([regex]::Escape('\def\LT@start{\neoipc@keep@table@whole'))
        [regex]::Matches($tex.Substring($body), 'neoipcgroup') | Should -HaveCount 6
        # Beneath the rule, which closes the table on the page before.
        $tex | Should -Match ([regex]::Escape("r1 & x \\`n$rule\noalign{\neoipcgroup}`n\multicolumn"))
        # Where a branch of the tree ends, by its points as by its en spaces.
        @([regex]::Matches($tex, '\\noalign\{\\neoipcgroup\}[^\n]*?([\w ]+)\}? &').ForEach({ $_.Groups[1].Value.Trim() })) |
            Should -Be 'Second family', 'Fungi', 'Unknown', 'Last', 'Own'
        # The words that hold a row to the one above it, or part it from that, are such that LaTeX knows.
        foreach ($word in 'withabove', 'apart') { $preamble | Should -Match ([regex]::Escape("\newcommand*\neoipc$word{}")) }
        # The page break of the shortcode is the piece's own.
        $tex.Substring($body) | Should -Match '(?m)^\\neoipcnewpage\{\}$'
        $tex.Substring($body) | Should -Not -Match '\\newpage'
    }

    It 'sets the notes of a table twice, for the piece to measure them, and no other group of LaTeX' {
        if (-not (Get-Command quarto -ErrorAction SilentlyContinue)) {
            Set-ItResult -Skipped -Because 'Quarto is not installed; only a render runs the filter'
            return
        }
        $filters = foreach ($name in 'split-gt-footnote-block.lua', 'keep-tables-whole.lua') {
            (Join-Path $script:ReportsRoot 'filters' $name) -replace '\\', '/'
        }
        $path = Join-Path $TestDrive 'notes.md'
        # As gt 1.4.0 writes a table's notes, which the first filter takes out of their box.
        $table = "\begin{longtable}{ll}`n\toprule`nA & B \\ `n\midrule\endhead`na & b \\ `n\bottomrule`n\end{longtable}"
        $notes = "\begin{minipage}{\linewidth}`n\textsuperscript{*}First {note}.\\`nSecond note.\\`n\end{minipage}"
        [System.IO.File]::WriteAllText($path,
            ("---`ntitle: Notes`nfilters:`n  - `"$($filters[0])`"`n  - path: `"$($filters[1])`"`n    at: post-quarto`n---`n`n" +
             "``````{=latex}`n$table`n$notes`n```````n`n``````{=latex}`n{\itshape Other text.}`n```````n"))
        $said = & quarto render $path --to latex 2>&1 | Out-String
        $LASTEXITCODE | Should -Be 0 -Because $said
        $tex = [System.IO.File]::ReadAllText((Join-Path $TestDrive 'notes.tex'))
        $tex = $tex.Substring($tex.IndexOf('\begin{document}'))
        $found = [regex]::Match($tex,
            '(?s)\\ifdim\\textwidth>\\textheight\\neoipcmeasurenotes\n(?<first>\{.*?\\par\})\n\\neoipcnotesmeasured\\fi\n(?<second>\{.*?\\par\})')
        $found.Success | Should -BeTrue
        $found.Groups['first'].Value | Should -Match 'First \{note\}\.\\par\nSecond note\.'
        $found.Groups['second'].Value | Should -BeExactly $found.Groups['first'].Value
        [regex]::Matches($tex, 'Other text') | Should -HaveCount 1
    }

    It 'is named by every report that repairs gt''s footnotes' {
        $repairing = foreach ($file in Get-ChildItem -LiteralPath $script:ReportsRoot -Filter '_quarto.yml' -File -Recurse) {
            $filters = @((ConvertFrom-Yaml ([System.IO.File]::ReadAllText($file.FullName))).filters)
            if ($filters -contains '../filters/split-gt-footnote-block.lua') { @{ Report = $file.Directory.Name; Filters = $filters } }
        }
        $repairing.Report | Should -Be 'Partner-Report', 'Reference-Report'
        foreach ($one in $repairing) {
            $entry = @($one.Filters.Where({ $_ -is [System.Collections.IDictionary] -and $_.path -eq '../filters/keep-tables-whole.lua' }))
            $entry | Should -HaveCount 1 -Because $one.Report
            $entry[0].at | Should -Be 'post-quarto' -Because 'no page break of the shortcode stands in the document before'
        }
    }
}
