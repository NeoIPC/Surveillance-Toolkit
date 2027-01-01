#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Gates that what the title pages of the Partner Report and the Reference Report hold stands on them.

.DESCRIPTION
    A report's template sets a space between the logo and what the report prints beneath it: the table of the
    reports' data in the Partner Report, and the list with the imprint in the Reference Report. A table with the
    names of many countries is higher than what that space leaves of the page, and the space gives way to it. In a
    translated Reference Report, the space gives way to the imprint, which the notice on the translation makes
    longer.

    Quarto's Pandoc fills the template in, and LuaLaTeX sets its page here above blocks of growing height, each
    part writing its place to the log as the page goes out. The tests skip where Quarto or LuaLaTeX is absent.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/ReportTitlePage.Tests.ps1
#>

BeforeAll {
    $script:ReportsRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..' 'reports')).Path
    $script:CanRender = (Get-Command quarto -ErrorAction SilentlyContinue) -and (Get-Command lualatex -ErrorAction SilentlyContinue)

    # The pages of a block of the height given and of the text beneath it, and where on its page the block
    # begins. The text is one that the page has no room for beneath the block and the whole space.
    function script:Get-TitlePage {
        param([Parameter(Mandatory)][string]$Report, [Parameter(Mandatory)][int]$Height, [switch]$Translated)

        $folder = Join-Path $TestDrive 'pages' ([guid]::NewGuid())
        $logos = Join-Path $TestDrive 'pages' 'logos'
        $null = New-Item -ItemType Directory -Path $logos, $folder -Force
        Copy-Item -LiteralPath (Join-Path $script:ReportsRoot 'logos' 'NeoIPC-Logo.pdf') -Destination $logos
        $settings = $Translated ? "---`ntranslation-notice: true`n---`n" : "`n"
        [System.IO.File]::WriteAllText((Join-Path $folder 'settings.md'), $settings)
        Push-Location $folder
        try {
            $template = Join-Path $script:ReportsRoot $Report 'before-body.tex'
            $opening = & quarto pandoc settings.md --from markdown --to latex --template $template 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0 -Because $opening
            $source = @(
                '\documentclass[a4paper]{scrartcl}'
                '\usepackage[margin=30mm,heightrounded,a4paper]{geometry}'
                '\usepackage{graphicx,hyperref,bookmark,placeins}'
                '\newcommand\marked[1]{\savepos\write-1{MARK #1 PAGE \thepage\space AT \the\lastypos.}}'
                '\title{NeoIPC Surveillance Report}\author{}\date{}'
                if ($Report -eq 'Partner-Report') { '\subtitle{XX\_INVENTED\_NEO}' }
                '\begin{document}'
                $opening
                "\noindent\vbox to ${Height}pt{\marked{block}\hrule\vfil\hrule}\par"
                if ($Report -eq 'Partner-Report') { '\FloatBarrier\neoipctitleend' }
                '\noindent\vbox to 160pt{\marked{text}\hrule\vfil\hrule}\par'
                '\end{document}'
            ) -join "`n"
            [System.IO.File]::WriteAllText((Join-Path $folder 'title.tex'), $source)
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
        if (-not $script:CanRender) { Set-ItResult -Skipped -Because 'Quarto or LuaLaTeX is not installed'; return }
        $before = $null
        foreach ($height in 100, 150, 220, 290) {
            $places = Get-TitlePage -Report 'Partner-Report' -Height $height
            $places.block.Page | Should -Be 1 -Because "the table is $height pt high"
            # What follows takes nothing of the space.
            $places.text.Page | Should -Be 2 -Because "the table is $height pt high"
            if ($height -eq 150) {
                $places.block.At | Should -Be $before -Because 'the space is whole where the page has room for it'
            } elseif ($height -gt 150) {
                $places.block.At | Should -BeGreaterThan $before -Because 'the space gives way to a high table'
            }
            $before = $places.block.At
        }
    }
}

Describe 'The title page of the Reference Report' {
    It 'gives way to the imprint of a translated report alone' {
        if (-not $script:CanRender) { Set-ItResult -Skipped -Because 'Quarto or LuaLaTeX is not installed'; return }
        $low = Get-TitlePage -Report 'Reference-Report' -Height 100
        $translatedLow = Get-TitlePage -Report 'Reference-Report' -Height 100 -Translated
        $translatedLow.block.At | Should -Be $low.block.At -Because 'the space is whole where the page has room for it'
        # A height that the page has room for only where the space gives way.
        (Get-TitlePage -Report 'Reference-Report' -Height 340).block.Page |
            Should -Be 2 -Because 'the space of an English report stays as it is'
        $translated = Get-TitlePage -Report 'Reference-Report' -Height 340 -Translated
        $translated.block.Page | Should -Be 1
        $translated.block.At | Should -BeGreaterThan $translatedLow.block.At
    }
}
