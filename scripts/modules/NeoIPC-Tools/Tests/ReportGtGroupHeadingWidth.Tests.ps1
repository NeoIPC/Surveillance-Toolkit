#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Gates the reports' fix for the width of a gt table with row groups.

.DESCRIPTION
    gt sets a row group's heading in a cell as wide as the whole table, to which LaTeX adds its space between
    columns on both sides, so that every rule of such a table ends 12 pt beyond the text's margin. A small
    render exercises the repository filter that takes this space off the cell's width, and leaves gt's other
    cells as they are. A configuration check holds every report that repairs gt's footnotes to list this
    filter too. The render tests skip where Quarto is absent.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/ReportGtGroupHeadingWidth.Tests.ps1
#>

BeforeAll {
    Import-Module powershell-yaml -ErrorAction Stop

    $script:ReportsRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..' 'reports')).Path
    $script:FilterPath = Join-Path $script:ReportsRoot 'filters' 'fix-gt-group-heading-width.lua'

    # A table with the given cell across its columns, as a report's chunk hands it on.
    function script:Convert-CellToLatex {
        param([string]$Name, [string[]]$Cell)

        $markdown = @(
            '---', 'title: "Small"', '---', ''
            '```{=latex}'
            '\begin{longtable}{@{\extracolsep{\fill}}rr}'
            '\toprule'
            foreach ($one in $Cell) { "$one \\[2.5pt]"; '\midrule\addlinespace[2.5pt]'; '1 & 3 \\' }
            '\bottomrule'
            '\end{longtable}'
            '```', ''
        ) -join "`n"
        $path = Join-Path $TestDrive "$Name.md"
        [System.IO.File]::WriteAllText($path, $markdown)
        $said = & quarto render $path --to latex --lua-filter $script:FilterPath 2>&1 | Out-String
        $LASTEXITCODE | Should -Be 0 -Because $said
        [System.IO.File]::ReadAllText((Join-Path $TestDrive "$Name.tex"))
    }
}

Describe 'The row group heading filter' {
    BeforeEach {
        if (-not (Get-Command quarto -ErrorAction SilentlyContinue)) {
            Set-ItResult -Skipped -Because 'Quarto is not installed; only a render runs the filter'
        }
    }

    It 'takes the space between columns off the width of every heading' {
        $tex = Convert-CellToLatex -Name 'headings' -Cell @(
            foreach ($name in 'One', 'Two') { "\multicolumn{2}{>{\raggedright\arraybackslash}m{1\linewidth}}{\parbox{\linewidth}{$name}}" })
        foreach ($name in 'One', 'Two') {
            $tex | Should -Match ([regex]::Escape(
                    "\multicolumn{2}{>{\raggedright\arraybackslash}m{\dimexpr 1\linewidth-2\tabcolsep\relax}}{\parbox{\linewidth}{$name}}"))
        }
    }

    It 'leaves as it is: <Case>' -ForEach @(
        @{ Case = 'a heading in a table without a width'; Cell = '\multicolumn{2}{l}{One}' }
        @{ Case = 'a cell whose width has the space off already'
            Cell = '\multicolumn{2}{>{\raggedright\arraybackslash}m{\dimexpr 0.40\linewidth -2\tabcolsep-1.5\arrayrulewidth}}{}' }
        @{ Case = 'a column spanner'; Cell = '\multicolumn{2}{>{\centering\arraybackslash}m{0.40\linewidth}}{One}' }
    ) {
        Convert-CellToLatex -Name ($Case -replace '\W', '-') -Cell $Cell | Should -Match ([regex]::Escape($Cell))
    }
}

Describe 'The row group heading filter configuration' {
    It 'names the filter in every report that repairs gt''s footnotes' {
        $repairing = foreach ($file in Get-ChildItem -LiteralPath $script:ReportsRoot -Filter '_quarto.yml' -File -Recurse) {
            $filters = @((ConvertFrom-Yaml ([System.IO.File]::ReadAllText($file.FullName))).filters)
            if ($filters -contains '../filters/split-gt-footnote-block.lua') { @{ Report = $file.Directory.Name; Filters = $filters } }
        }
        $repairing.Report | Should -Be 'Partner-Report', 'Reference-Report'
        foreach ($one in $repairing) {
            $one.Filters | Should -Contain '../filters/fix-gt-group-heading-width.lua' -Because $one.Report
        }
    }
}
