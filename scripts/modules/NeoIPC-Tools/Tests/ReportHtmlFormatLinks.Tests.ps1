#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Gates that the reports' web pages offer no other format under a link that leads nowhere.

.DESCRIPTION
    Quarto writes a list "Other Formats" into the web page of a document with several formats, and links
    each by the name that it would give the file. The reports' builds give every file a name of their own,
    so each of these links leads back to the page itself. The setting `format-links: false` leaves the list
    out. A configuration check holds every report with a web page to it, and a small render shows the list
    with and without the setting; the render skips where Quarto is absent.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/ReportHtmlFormatLinks.Tests.ps1
#>

BeforeAll {
    Import-Module powershell-yaml -ErrorAction Stop
}

Describe 'The web page of a report' {
    It 'offers no other format, in each report that has one' {
        $reportsRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..' 'reports')).Path
        $pages = foreach ($file in Get-ChildItem -Path (Join-Path $reportsRoot '*' '_quarto.yml') -File) {
            $formats = (ConvertFrom-Yaml ([System.IO.File]::ReadAllText($file.FullName))).format
            if ($formats -is [System.Collections.IDictionary] -and $formats.Contains('html')) {
                [pscustomobject]@{ Report = $file.Directory.Name; Links = $formats.html.'format-links' }
            }
        }
        $pages.Report | Should -Be 'Partner-Report', 'Patient-Data-Report', 'Reference-Report', 'Validation-Report'
        foreach ($page in $pages) { $page.Links | Should -BeFalse -Because $page.Report }
        @($pages.Links | Where-Object { $null -eq $_ }) | Should -BeNullOrEmpty
    }

    It 'lists the other formats unless the setting leaves them out' {
        if (-not (Get-Command quarto -ErrorAction SilentlyContinue)) {
            Set-ItResult -Skipped -Because 'Quarto is not installed; only a render writes the list'
            return
        }
        $listed = foreach ($setting in 'link-external-icon: true', 'format-links: false') {
            $path = Join-Path $TestDrive 'small.qmd'
            [System.IO.File]::WriteAllText($path,
                "---`ntitle: Small`nformat:`n  html:`n    $setting`n  docx: default`n---`n`nText.`n")
            $said = & quarto render $path --to html 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0 -Because $said
            [System.IO.File]::ReadAllText((Join-Path $TestDrive 'small.html')).Contains('MS Word')
        }
        $listed | Should -Be $true, $false
    }
}
