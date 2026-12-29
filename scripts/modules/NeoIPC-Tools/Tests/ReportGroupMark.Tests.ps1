#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Holds that the group mark of the tables' numbers prints in the reports' PDF.

.DESCRIPTION
    The English tables group their numbers with the mark of the string
    resources, which reaches LaTeX as it stands, where Pandoc writes the mark
    of the running text as LaTeX's own spacing. A font without a glyph for the
    mark prints a box in its place, and no render fails for it. A small
    document with the preamble of each report that has such tables, whose raw
    LaTeX carries numbers of five digits in the weights and shapes that a table
    prints, holds that every character of them has a glyph. The render stays
    local, where Quarto and PyMuPDF are installed.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/ReportGroupMark.Tests.ps1
#>

BeforeAll {
    Import-Module powershell-yaml -ErrorAction Stop

    $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..')).Path
    $script:ReportsRoot = Join-Path $script:RepoRoot 'reports'
    $script:FactsScript = Join-Path $PSScriptRoot 'pdf-page-facts.py'
    $script:Utf8NoBom = [System.Text.UTF8Encoding]::new($false)
    $strings = ConvertFrom-Yaml ([System.IO.File]::ReadAllText((Join-Path $script:ReportsRoot 'common.yaml')))
    $script:GroupMark = $strings.digit_group_separator
}

Describe 'The group mark of the tables'' numbers' {
    It 'prints as a space in the PDF of the <_>' -ForEach 'Reference-Report', 'Partner-Report' {
        if (-not (Get-Command quarto -ErrorAction SilentlyContinue)) {
            Set-ItResult -Skipped -Because 'Quarto is not installed; only a render shows the glyphs'
            return
        }
        if (-not (Get-Command python -ErrorAction SilentlyContinue)) {
            Set-ItResult -Skipped -Because 'Python is not installed; the text of the PDF cannot be read'
            return
        }
        & python -c 'import pymupdf' 2>$null
        if ($LASTEXITCODE -ne 0) {
            Set-ItResult -Skipped -Because 'PyMuPDF is not installed; the text of the PDF cannot be read'
            return
        }

        # The report's own PDF format, without its template partials and chunk
        # device, the logos found through a graphics path.
        $config = ConvertFrom-Yaml ([System.IO.File]::ReadAllText((Join-Path $script:ReportsRoot $_ '_quarto.yml')))
        $pdf = $config.format.pdf
        $pdf.Remove('template-partials') | Out-Null
        $pdf.Remove('knitr') | Out-Null
        $logos = (Join-Path $script:ReportsRoot 'logos') -replace '\\', '/'
        $pdf['include-in-header'] = @{ text = $pdf.'include-in-header'.text + "`n" + '\graphicspath{{' + $logos + '/}}' }
        $front = ConvertTo-Yaml @{ title = 'Group marks'; lang = 'en'; execute = @{ enabled = $false }; format = @{ pdf = $pdf } }

        $number = '10' + $script:GroupMark + '753'
        $fence = [string][char]96 * 3
        $body = @(
            "$fence{=latex}"
            '\begin{longtable}{l|r}'
            "plain & $number \\"
            "bold & \textbf{$number} \\"
            "italic & \textit{$number} \\"
            "small & {\fontsize{7.5pt}{9pt}\selectfont $number} \\"
            '\end{longtable}'
            $fence
        ) -join "`n"
        $directory = Join-Path $TestDrive $_
        New-Item -ItemType Directory -Path $directory | Out-Null
        $mdPath = Join-Path $directory 'marks.md'
        [System.IO.File]::WriteAllText($mdPath, "---`n$front---`n`n$body`n", $script:Utf8NoBom)
        $render = & quarto render $mdPath --to pdf 2>&1 | Out-String
        $LASTEXITCODE | Should -Be 0 -Because "quarto renders the small document; it said:`n$render"

        $facts = & python $script:FactsScript (Join-Path $directory 'marks.pdf') | Out-String
        $LASTEXITCODE | Should -Be 0 -Because 'the page facts script reads the rendered document'
        $lines = @((ConvertFrom-Json $facts).pages.lines.text)
        @($lines | Where-Object { $_ -match '10\s753$' }).Count | Should -Be 4 `
            -Because 'the four numbers of the table stand in the PDF, each with a space between its groups'
        # A glyph that the font lacks extracts as a control character.
        foreach ($line in $lines) {
            $line | Should -Not -Match '[\p{Cc}\uFFFD]' -Because "every character of '$line' has a glyph"
        }
    }
}
