#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Holds a rendered review copy of the Reference Report to what it may and must say.

.DESCRIPTION
    Builds the Reference Report from the synthetic dataset of the reports' tests, once as a review copy and
    once plainly, each as a PDF and as a web page, and reads what came out:
    1. The review copy names neither the licence of the report's text nor a citation or a DOI on its title
       page or in the PDF's metadata, and its mark stands at one height on every page of an orientation.
    2. The plain report has the words of a review copy nowhere: not in the text, the metadata, or the name
       of a file.
    The builds stay local, where Quarto, PyMuPDF, and neoipcr are installed, the last also by
    NEOIPCR_DEV_PATH. They take about 2 minutes.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/ReportReviewCopy.Tests.ps1
#>

Describe 'A review copy of the Reference Report beside a plain one' {
    BeforeAll {
        $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..')).Path
        $builder = Join-Path $repoRoot 'scripts' 'Build-ReferenceReport.ps1'
        $dataset = Join-Path $repoRoot 'reports' 'tests' 'fixtures' 'reference-dataset.json'
        $script:Mark = 'Review copy of \d{1,2} \p{L}+ \d{4}\. Preliminary figures\. Not for distribution or citation\.'
        $script:SkipReason = $null
        foreach ($command in 'quarto', 'python', 'Rscript') {
            if (-not (Get-Command $command -ErrorAction SilentlyContinue)) { $script:SkipReason = "$command is not installed" }
        }
        if (-not $script:SkipReason) {
            $null = & python -c 'import pymupdf' 2>&1
            if ($LASTEXITCODE -ne 0) { $script:SkipReason = 'PyMuPDF is not installed; the PDF cannot be read' }
            elseif (-not $env:NEOIPCR_DEV_PATH) {
                $null = & Rscript -e 'library(neoipcr)' 2>&1
                if ($LASTEXITCODE -ne 0) { $script:SkipReason = 'neoipcr is not installed; no report renders' }
            }
        }
        if ($script:SkipReason) { return }

        # Each build in a pwsh of its own, whose exit code tells of a failed render.
        $script:Built = @{}
        foreach ($kind in 'review', 'plain') {
            $out = Join-Path $TestDrive $kind
            $switches = if ($kind -eq 'review') { "-ReviewCopy -ReviewCopyNote 'The final report follows, see ""Methods"" & ``d``: 100% *sure* ,, << >>.'" }
            $command = "& '$builder' -DataFile '$dataset' -OutputDir '$out' -OutputFormats pdf, html -JsonReport $switches; exit `$LASTEXITCODE"
            $log = & pwsh -NoProfile -NonInteractive -Command $command 2>&1 | Out-String
            if ($LASTEXITCODE -ne 0) { throw "The $kind build ended with exit code $LASTEXITCODE`:`n$log" }
            $files = Get-ChildItem -LiteralPath $out -File
            $facts = & python (Join-Path $PSScriptRoot 'pdf-page-facts.py') ($files | Where-Object Extension -EQ '.pdf').FullName | Out-String
            if ($LASTEXITCODE -ne 0) { throw "The page facts script failed on the $kind PDF." }
            $script:Built[$kind] = @{
                Names = $files.Name
                Pdf   = ConvertFrom-Json $facts
                Html  = $files | Where-Object Extension -EQ '.html' | Get-Content -Raw
            }
        }
        # A mark of two lines would be two lines of the page.
        $script:MarksOf = { param($Page) @($Page.lines | Where-Object { $_.text -cmatch "^$Mark$" }) }
    }

    BeforeEach {
        if ($script:SkipReason) { Set-ItResult -Skipped -Because $script:SkipReason }
    }

    It 'names no licence, no citation, and no DOI on the title page or in the metadata' {
        $title = $Built.review.Pdf.pages[0].lines.text -join "`n"
        $title | Should -Match ([regex]::Escape('The final report follows, see “Methods” & `d`: 100% *sure* ,, << >>.'))
        foreach ($text in $title, $Built.review.Pdf.metadata) {
            # The metadata name the field of a DOI in any PDF, so a DOI is looked for by its form.
            $text | Should -Not -Match 'CC BY|Creative Commons|licen[cs]ed|Licen[cs]e:|Cite as|doi:|10\.\d{4,}/'
        }
        $Built.review.Pdf.metadata | Should -Match 'Review copy, not for distribution or citation'
        # The plain report has what the review copy leaves out, or the check above would show nothing.
        $plainTitle = $Built.plain.Pdf.pages[0].lines.text -join "`n"
        $plainTitle | Should -Match 'Licence:'
        $plainTitle | Should -Match 'Cite as:'
        $Built.plain.Pdf.metadata | Should -Match 'CC BY 4\.0'
    }

    It 'has the mark in the head of every page, at one height for each orientation' {
        $pages = $Built.review.Pdf.pages
        $pages.Count | Should -BeGreaterThan 2
        foreach ($orientation in $pages | Group-Object { $_.width -gt $_.height }) {
            $heights = foreach ($page in $orientation.Group) {
                $marks = & $MarksOf $page
                # The box on the title page repeats it.
                $marks.Count | Should -Be ($page.number -eq 1 ? 2 : 1) -Because "page $($page.number) has it in its head"
                ($marks | Measure-Object -Property y0 -Minimum).Minimum
            }
            @($heights | Select-Object -Unique).Count | Should -Be 1 -Because 'the head stands alike on every page'
            $heights[0] | Should -BeLessThan 71 -Because 'the text begins an inch from the top or lower'
        }
    }

    It 'says so once at the top of the web page and in both titles' {
        $visible = $Built.review.Html -replace '(?s)<(script|style)\b.*?</\1>', '' -replace '<[^>]+>', ''
        [regex]::Matches($visible, $Mark).Count | Should -Be 1
        $Built.review.Html | Should -Match '<title>[^<]+\(Review Copy\)</title>'
        $Built.review.Pdf.metadata | Should -Match '\(Review Copy\)'
        $visible | Should -Not -Match 'Cite as|own text is licensed'
    }

    It 'leaves no trace in a plain report' {
        foreach ($text in @($Built.plain.Pdf.pages.lines.text -join ' '; $Built.plain.Pdf.metadata; $Built.plain.Html
                $Built.plain.Names -join ' ')) {
            $text | Should -Not -Match 'review.?copy'
        }
        $Built.review.Names | Should -MatchExactly 'REVIEW-COPY'
    }
}
