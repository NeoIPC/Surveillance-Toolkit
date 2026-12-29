#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Gates that the table on the Partner Report's title page stands on that page.

.DESCRIPTION
    The report's template sets a space between the logo and the table of the reports' data. A table with the
    names of many countries is higher than what that space leaves of the page, and the space gives way to it.
    LuaLaTeX sets the template's own page here beneath tables of growing height, each writing its page to
    the log as the page goes out. The test skips where LuaLaTeX is absent.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/ReportTitlePage.Tests.ps1
#>

BeforeAll {
    $script:ReportsRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..' 'reports')).Path
    $script:HasLatex = [bool](Get-Command lualatex -ErrorAction SilentlyContinue)

    # The pages of a table of the height given and of the text beneath it, and where on its page the table
    # begins. The text is one that the page has no room for beneath the table and the whole space.
    function script:Get-TitlePage {
        param([Parameter(Mandatory)][int]$Height)

        $logos = Join-Path $TestDrive 'logos'
        $folder = Join-Path $TestDrive "height$Height"
        $null = New-Item -ItemType Directory -Path $logos, $folder -Force
        Copy-Item -LiteralPath (Join-Path $script:ReportsRoot 'logos' 'NeoIPC-Logo.pdf') -Destination $logos
        Copy-Item -LiteralPath (Join-Path $script:ReportsRoot 'Partner-Report' 'before-body.tex') -Destination $folder
        $source = @(
            '\documentclass[a4paper]{scrartcl}'
            '\usepackage[margin=30mm,heightrounded,a4paper]{geometry}'
            '\usepackage{graphicx,hyperref,bookmark,placeins}'
            '\newcommand\marked[1]{\savepos\write-1{MARK #1 PAGE \thepage\space AT \the\lastypos.}}'
            '\title{NeoIPC Surveillance Partner Report}\subtitle{XX\_INVENTED\_NEO}\author{}\date{}'
            '\begin{document}'
            '\input{before-body.tex}'
            "\noindent\vbox to ${Height}pt{\marked{table}\hrule\vfil\hrule}\par"
            '\FloatBarrier\neoipctitleend'
            '\noindent\vbox to 160pt{\marked{text}\hrule\vfil\hrule}\par'
            '\end{document}'
        ) -join "`n"
        [System.IO.File]::WriteAllText((Join-Path $folder 'title.tex'), $source)
        Push-Location $folder
        try {
            $said = & lualatex -interaction=nonstopmode title.tex 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0 -Because $said
        } finally {
            Pop-Location
        }
        $log = [System.IO.File]::ReadAllText((Join-Path $folder 'title.log'))
        $places = @{}
        foreach ($mark in [regex]::Matches($log, 'MARK (\w+) PAGE (\d+) AT (\d+)\.')) {
            $places[$mark.Groups[1].Value] = [pscustomobject]@{
                Page = [int]$mark.Groups[2].Value; At = [long]$mark.Groups[3].Value / 65536
            }
        }
        $places
    }
}

Describe 'The title page of the Partner Report' {
    It 'holds the table of the reports'' data at any height that leaves the logo its room' {
        if (-not $script:HasLatex) { Set-ItResult -Skipped -Because 'LuaLaTeX is not installed'; return }
        $before = $null
        foreach ($height in 100, 150, 220, 290) {
            $places = Get-TitlePage -Height $height
            $places.table.Page | Should -Be 1 -Because "the table is $height pt high"
            # What follows takes nothing of the space.
            $places.text.Page | Should -Be 2 -Because "the table is $height pt high"
            if ($height -eq 150) {
                $places.table.At | Should -Be $before -Because 'the space is whole where the page has room for it'
            } elseif ($height -gt 150) {
                $places.table.At | Should -BeGreaterThan $before -Because 'the space gives way to a high table'
            }
            $before = $places.table.At
        }
    }
}
