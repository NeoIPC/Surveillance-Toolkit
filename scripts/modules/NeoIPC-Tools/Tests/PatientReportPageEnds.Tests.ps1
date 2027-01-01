#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Gates what stands at the end of a page of the Patient Data Report.

.DESCRIPTION
    Every table of the report is one that Pandoc writes for LaTeX's longtable, and nearly every heading stands
    directly above one. By itself, longtable sets the head of a table alone on a page where only the rule beneath
    the last row lacks the room, and leaves a heading behind where the table's first row lacks it. The report's
    piece page-ends.tex prevents both.

    LuaLaTeX sets a table beneath texts of growing height here, by itself and under what stands above the tables
    of the report, with the piece and without it, each part writing its page to the log as the page goes out. The
    piece takes a page out of TeX's hands and gives it back, so the tests also hold it to losing no part of one.
    They skip where LuaLaTeX is absent.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/PatientReportPageEnds.Tests.ps1
#>

BeforeDiscovery {
    $script:Headings = 'a heading of level 2', 'a heading of level 3', 'a heading and a line', 'two headings', 'a paragraph''s heading'
}

BeforeAll {
    Import-Module powershell-yaml -ErrorAction Stop

    $script:Report = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..' 'reports' 'Patient-Data-Report')).Path

    # What stands above a table, each heading with a mark. Quarto lets a paragraph's heading stand on a line of its
    # own by an empty box.
    $script:Above = [ordered]@{
        'nothing'                = ''
        'a heading of level 2'   = '\subsection{\marked{heading}Heading}'
        'a heading of level 3'   = '\subsubsection{\marked{heading}Heading}'
        'a heading and a line'   = '\subsection{\marked{heading}Heading}A line.\par'
        'two headings'           = '\subsection{\marked{heading}Heading}\subsubsection{\marked{heading}Heading}'
        'a paragraph''s heading' = '\paragraph{\marked{heading}Heading}\mbox{}\par'
    }
    # The heights of the text above that, in points, on a page 700 pt high: from one that leaves the whole table its
    # room to one that leaves no line.
    $script:Places = @(
        foreach ($name in $script:Above.Keys) { foreach ($height in 540..690) { @{ Above = $name; Height = $height; First = 0 } } }
        # A first row that is higher than a page, and one that leaves the heading no room above it on one.
        foreach ($first in 720, 650) { foreach ($height in 10, 300, 640) { @{ Above = 'a heading of level 2'; Height = $height; First = $first } } }
    )

    # The pages of the text, the headings, the heads, and the rows of each table.
    function script:Get-PartPage {
        param([switch]$WithPiece)

        $source = @(
            '\documentclass[a4paper,10pt,parskip=half]{scrartcl}'
            '\usepackage[margin=25mm,heightrounded]{geometry}'
            '\usepackage{longtable,booktabs,array}'
            if ($WithPiece) { [System.IO.File]::ReadAllText((Join-Path $script:Report 'page-ends.tex')) }
            '\newcommand\marked[1]{\write-1{MARK \place\space #1 PAGE \thepage.}}'
            '\begin{document}'
            foreach ($number in 0..($script:Places.Count - 1)) {
                "\clearpage\setcounter{page}{1}\gdef\place{$number}\noindent\vbox to $($script:Places[$number].Height)pt{\marked{text}\hrule\vfil\hrule}\par"
                'A line.\par'
                $script:Above[$script:Places[$number].Above]
                # As Pandoc writes a table.
                '\begin{longtable}[]{@{}ll@{}}'
                '\toprule\noalign{}'
                '\marked{head}A & B \\'
                '\midrule\noalign{}'
                '\endhead'
                '\bottomrule\noalign{}'
                '\endlastfoot'
                "\marked{row}Row & \rule{0pt}{$($script:Places[$number].First)pt}x \\"
                @('\marked{row}Row & x \\') * 3
                '\end{longtable}'
            }
            '\end{document}'
        ) -join "`n"
        $name = $WithPiece ? 'with' : 'without'
        [System.IO.File]::WriteAllText((Join-Path $TestDrive "$name.tex"), $source)
        Push-Location $TestDrive
        try {
            $said = & lualatex -interaction=nonstopmode "$name.tex" 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0 -Because $said
        } finally {
            Pop-Location
        }
        $log = [System.IO.File]::ReadAllText((Join-Path $TestDrive "$name.log"))
        $found = foreach ($place in $script:Places) {
            [pscustomobject]@{
                Above = $place.Above; Height = $place.Height; First = $place.First
                text = [System.Collections.Generic.List[int]]::new(); heading = [System.Collections.Generic.List[int]]::new()
                head = [System.Collections.Generic.List[int]]::new(); row = [System.Collections.Generic.List[int]]::new()
            }
        }
        foreach ($mark in [regex]::Matches($log, 'MARK (\d+) (\w+) PAGE (\d+)\.')) {
            $found[[int]$mark.Groups[1].Value].($mark.Groups[2].Value).Add([int]$mark.Groups[3].Value)
        }
        $found
    }

    # The heights at which a page holds the head of a table and none of its rows.
    function script:Find-EmptyHead {
        param([object[]]$Place)
        $Place.Where({ $rows = $_.row; $_.head.Where({ $_ -notin $rows }) }).Height
    }

    # The heights at which a heading and the first row beneath it stand on two pages.
    function script:Find-LoneHeading {
        param([object[]]$Place)
        $Place.Where({ $first = $_.row[0]; $_.heading.Where({ $_ -ne $first }) }).Height
    }

    $script:HasLatex = [bool](Get-Command lualatex -ErrorAction SilentlyContinue)
    if ($script:HasLatex) {
        $script:Without = Get-PartPage
        $script:With = Get-PartPage -WithPiece
    }
}

Describe 'The end of a page of the Patient Data Report' {
    BeforeEach {
        if (-not $script:HasLatex) { Set-ItResult -Skipped -Because 'LuaLaTeX is not installed' }
    }

    It 'loses no part of a page' {
        $parts = { "$($_.Above), $($_.Height) pt: $($_.text.Count) text, $($_.heading.Count) headings, $($_.row.Count) rows" }
        ($script:With | ForEach-Object $parts) -join "`n" | Should -BeExactly (($script:Without | ForEach-Object $parts) -join "`n")
        $script:With.Where({ $_.text.Count -ne 1 -or $_.row.Count -ne 4 }) | Should -BeNullOrEmpty
    }

    It 'sends no head of a table to the next page without a row' {
        Find-EmptyHead $script:Without | Should -Not -BeNullOrEmpty -Because 'the piece has nothing to do otherwise'
        Find-EmptyHead $script:With | Should -BeNullOrEmpty
    }

    It 'leaves no heading behind: <_>' -ForEach $script:Headings {
        $above = $_
        Find-LoneHeading $script:Without.Where({ $_.Above -eq $above -and -not $_.First }) |
            Should -Not -BeNullOrEmpty -Because 'the piece has nothing to do otherwise'
        Find-LoneHeading $script:With.Where({ $_.Above -eq $above -and -not $_.First }) | Should -BeNullOrEmpty
    }

    It 'leaves a heading with its text where no page has room for it and the first row' {
        $high = @($script:With.Where({ $_.First }))
        $high | Should -HaveCount 6
        foreach ($place in $high) {
            $because = "a first row of $($place.First) pt beneath a text of $($place.Height) pt"
            $place.heading | Should -Be $place.text -Because $because
            $place.row[0] | Should -BeGreaterThan $place.text[0] -Because $because
        }
    }

    It 'moves a heading only where the first row beneath it would go to the next page' {
        foreach ($number in 0..($script:With.Count - 1)) {
            if ($script:With[$number].First) { continue }
            $with = $script:With[$number]
            $without = $script:Without[$number]
            if ($with.heading.Count -and $with.heading[0] -ne $with.text[0]) {
                # An empty foot of the height of a rule can cost the first row its room.
                $near = $script:Without.Where({ $_.Above -eq $with.Above -and $_.Height -in $with.Height..($with.Height + 3) })
                $near.Where({ $_.row[0] -ne $_.text[0] }) | Should -Not -BeNullOrEmpty -Because "$($with.Above) at $($with.Height) pt"
            } elseif ($without.heading.Count) {
                $with.heading | Should -Be $without.heading -Because "$($with.Above) at $($with.Height) pt"
            }
        }
    }
}

Describe 'The configuration of the Patient Data Report' {
    It 'puts the piece into the preamble of its PDF' {
        $config = ConvertFrom-Yaml ([System.IO.File]::ReadAllText((Join-Path $script:Report '_quarto.yml')))
        $config.format.pdf.'include-in-header' | Should -Contain 'page-ends.tex'
    }
}
