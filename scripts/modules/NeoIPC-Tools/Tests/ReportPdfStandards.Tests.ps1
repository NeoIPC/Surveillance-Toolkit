#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Pester gate holding the five reports to the tagging-capable document class and to the PDF
    standard each report's own packages can honestly produce.

.DESCRIPTION
    PDF/UA-2 requires tagged structure, which only some classes and packages produce: the LaTeX
    Tagging Project's status table (https://latex3.github.io/tagging-project/tagging-status/)
    records scrartcl as incompatible with tagging — it emits every heading as ordinary paragraph
    text — and article as compatible, together with fancyhdr, float, placeins, geometry,
    graphicx, fontspec, booktabs, longtable, array, tabularx and colortbl. Not everything a
    render loads is compatible, though: caption and subcaption, which Quarto's own pandoc
    filters load into the reports' PDF renders, and multirow, which the gt tables draw, are
    recorded currently-incompatible, and babel is recorded unchecked. Quarto turns tagging on
    only for a standard that requires tagged structure, so a ua-2 declaration belongs to the
    same change as a verified ground for it: every package the render loads recorded compatible
    and a veraPDF run passed on the file. Until that change no report declares ua-2 and all
    five hold archival a-4. This gate reads each report's declaration and the class that
    grounds it with powershell-yaml from the master configuration, where Quarto resolves the
    declaration into \DocumentMetadata and the class into the \documentclass line.

    The Partner Certificate lays its single page out with the textpos package, which that table
    records as currently incompatible: under tagging its structure would be wrong, so its a-4
    declaration stands apart from the other reports', no matter what they declare.

    What this holds:
      1. each report's `_quarto.yml` sets `documentclass: article` and declares its standard
         under `format: pdf:` — all five article, and each `[a-4]` alone;
      2. no checked-in profile, local override, or report document front matter sets
         `documentclass` or `pdf-standard` for a report, since Quarto merges profiles into the
         master's configuration (mergeProfiles in quarto-cli's src/project/project-profile.ts),
         a language profile generated from `_quarto-en.yml` inherits whatever its source
         holds, and a document's front matter is merged over the project configuration;
      3. nothing under `reports/` but `CHANGELOG.md` names KOMA-Script or its machinery — the
         classes, `scrlayer-scrpage` and its layer and font commands, its `footsepline` class
         option, `wrapfig` (incompatible with tagging and used nowhere), and the `\ihead` /
         `\ifoot` / `\ofoot` / `\pagemark` furniture. `\cfoot` names scrlayer-scrpage and
         fancyhdr alike, and bare `koma` is the German word for coma, so neither joins the
         needles; a returning KOMA class or package answers to the rest;
      4. the report table covers exactly the directories under `reports/` that hold a
         `_quarto.yml`, so a new report cannot grow beside the gate ungated;
      5. each report's preamble carries the plain class hooks that keep the title,
         sectioning headings, and description labels in the sans family and bold, and
         every report that prints footer text carries the slanted shape — the look the
         reports measured before the move to this class, held so it cannot drift.

    What this cannot see is whether a rendered PDF carries the tag tree the declaration asserts;
    scripts/Test-ReportPdfTagging.ps1 inspects rendered files for that. It is the manual half
    of the pair — no CI job runs it, and qpdf must be installed to run it.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/ReportPdfStandards.Tests.ps1
#>

BeforeDiscovery {
    $reports = @(
        @{ Name = 'Partner-Certificate'; PdfStandard = @('a-4'); SlantedFooter = $true
           FooterMacro = '\CertFooterText' }
        @{ Name = 'Partner-Report'; PdfStandard = @('a-4'); SlantedFooter = $true
           FooterMacro = '\FooterText' }
        @{ Name = 'Patient-Data-Report'; PdfStandard = @('a-4'); SlantedFooter = $false
           FooterMacro = '' }
        @{ Name = 'Reference-Report'; PdfStandard = @('a-4'); SlantedFooter = $true
           FooterMacro = '\FooterText' }
        @{ Name = 'Validation-Report'; PdfStandard = @('a-4'); SlantedFooter = $false
           FooterMacro = '' }
    )
}

BeforeAll {
    Import-Module powershell-yaml -ErrorAction Stop
    $reportsDir = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..' 'reports')).Path
}

Describe 'The <Name> declares the tagging-capable class and an honest PDF standard' -ForEach $reports {
    It 'sets documentclass: article in its _quarto.yml' {
        $config = Get-Content -Raw -LiteralPath (Join-Path (Join-Path $reportsDir $Name) '_quarto.yml') |
            ConvertFrom-Yaml
        $config.format.pdf.documentclass | Should -Be 'article'
    }

    It 'declares pdf-standard <PdfStandard> in its _quarto.yml' {
        $config = Get-Content -Raw -LiteralPath (Join-Path (Join-Path $reportsDir $Name) '_quarto.yml') |
            ConvertFrom-Yaml
        @($config.format.pdf.'pdf-standard') | Should -Be $PdfStandard
    }

    It 'sets papersize: a4, the value the template turns into the a4paper class option' {
        # Quarto's template emits `$papersize$paper`, so `a4paper` reaches the class as
        # `a4paperpaper`: KOMA-Script ignores the unknown option and renders A4 from its
        # own default, article ignores it and renders US letter.
        $config = Get-Content -Raw -LiteralPath (Join-Path (Join-Path $reportsDir $Name) '_quarto.yml') |
            ConvertFrom-Yaml
        $config.format.pdf.papersize | Should -Be 'a4'
    }

    It 'leaves documentclass and pdf-standard to the master in every checked-in profile' {
        $reportDir = Join-Path $reportsDir $Name
        $offenders = foreach ($file in Get-ChildItem -LiteralPath $reportDir -File |
                Where-Object Name -Match '^_quarto-.+\.ya?ml$|^_quarto\.ya?ml\.local$') {
            $config = Get-Content -Raw -LiteralPath $file.FullName | ConvertFrom-Yaml
            if ($config.format.pdf -is [System.Collections.IDictionary]) {
                foreach ($key in 'documentclass', 'pdf-standard') {
                    if ($config.format.pdf.Contains($key)) { "$($file.Name): $key" }
                }
            }
        }
        $offenders | Should -BeNullOrEmpty
    }

    It 'leaves documentclass and pdf-standard out of every document front matter' {
        # Quarto merges a .qmd's front matter over the project configuration, so a document
        # could undo what the master declares; the first delimited block is the front matter.
        $offenders = foreach ($qmd in Get-ChildItem -LiteralPath (Join-Path $reportsDir $Name) -Filter '*.qmd' -File) {
            $lines = @(Get-Content -LiteralPath $qmd.FullName)
            if ($lines.Count -lt 2 -or $lines[0] -ne '---') { continue }
            $close = 1..($lines.Count - 1) | Where-Object { $lines[$_] -eq '---' } | Select-Object -First 1
            if (-not $close) { continue }
            $front = ($lines[1..($close - 1)] -join "`n")
            if (-not $front.Trim()) { continue }
            $fm = $front | ConvertFrom-Yaml
            if ($fm -isnot [System.Collections.IDictionary]) { continue }
            $keys = foreach ($key in 'documentclass', 'pdf-standard') {
                if ($fm.Contains($key)) { "top-level $key" }
            }
            $pdf = $null
            if ($fm.Contains('format') -and $fm['format'] -is [System.Collections.IDictionary] -and
                    $fm['format'].Contains('pdf') -and $fm['format']['pdf'] -is [System.Collections.IDictionary]) {
                $pdf = $fm['format']['pdf']
            }
            if ($pdf) {
                foreach ($key in 'documentclass', 'pdf-standard') {
                    if ($pdf.Contains($key)) { $keys += 'format.pdf.{0}' -f $key }
                }
            }
            foreach ($key in $keys) { "$($qmd.Name): $key" }
        }
        $offenders | Should -BeNullOrEmpty
    }

    It 'keeps the title, headings, and description labels in the sans family and bold' {
        # The class the reports come from set these in the sans family and bold; measured
        # on PDFs of the two routes for one document, that is Latin Modern Sans Bold at
        # 20.66 pt for the title, 14.35 pt and 11.96 pt for the first two heading levels,
        # and 9.96 pt for a description label. The plain class hooks reproducing that are
        # part of the configuration, so the look cannot drift back silently.
        $config = Get-Content -Raw -LiteralPath (Join-Path (Join-Path $reportsDir $Name) '_quarto.yml') |
            ConvertFrom-Yaml
        $header = ''
        $included = $config.format.pdf.'include-in-header'
        if ($included -is [System.Collections.IDictionary]) { $header = [string]$included.text }
        $header | Should -Not -BeNullOrEmpty
        $header.Contains('\renewcommand\section{\@startsection{section}') | Should -BeTrue
        $header.Contains('\renewcommand\subsection{\@startsection{subsection}') | Should -BeTrue
        $header.Contains('\renewcommand\subsubsection{\@startsection{subsubsection}') | Should -BeTrue
        $header.Contains('\normalfont\Large\bfseries\sffamily') | Should -BeTrue
        $header.Contains('\normalfont\large\bfseries\sffamily') | Should -BeTrue
        $header.Contains('\normalfont\normalsize\bfseries\sffamily') | Should -BeTrue
        $header.Contains('\descriptionlabel[1]{\hspace\labelsep\normalfont\bfseries\sffamily #1}') |
            Should -BeTrue
        $header.Contains('\sffamily\bfseries\huge #1') | Should -BeTrue
    }

    It 'sets the running footer to the shape the earlier route had it in' {
        # The footer text measured slanted and the page number upright on the earlier
        # route's PDFs; a slanted shape therefore belongs wherever the report prints
        # footer text, in both page styles, and nowhere a bare page number stands
        # alone. The shape is asserted on the text macro itself, so a slant moved to
        # another slot cannot satisfy it.
        $config = Get-Content -Raw -LiteralPath (Join-Path (Join-Path $reportsDir $Name) '_quarto.yml') |
            ConvertFrom-Yaml
        $header = ''
        $included = $config.format.pdf.'include-in-header'
        if ($included -is [System.Collections.IDictionary]) { $header = [string]$included.text }
        $header | Should -Not -BeNullOrEmpty
        if ($SlantedFooter) {
            # Slanted on both page styles, and on the footer text itself: an earlier
            # presence-only reading passed with the shape nowhere on the footer text.
            $slanted = ([regex]::Matches($header, [regex]::Escape('\slshape' + $FooterMacro))).Count
            $slanted | Should -Be 2
        }
        else {
            $header.Contains('\slshape') | Should -BeFalse
        }
    }
}

Describe 'The Partner Certificate typesets its translated signature alt text safely' {
    It 'escapes it for LaTeX instead of only dropping the braces' {
        # A translation may hold any character LaTeX reserves; dropped braces leave a
        # percent sign commenting out the rest of the line and an ampersand ending a
        # cell, so the text goes through escape_latex(), the repository's own helper.
        $content = Get-Content -Raw -LiteralPath (Join-Path (Join-Path $reportsDir 'Partner-Certificate') '_content.qmd')
        $content.Contains('escape_latex(sR$signature_alt)') | Should -BeTrue
        $content.Contains("gsub('[{}]', '', sR" + '$signature_alt)') | Should -BeFalse
    }
}

Describe 'Nothing under reports/ names KOMA-Script or its machinery' {
    It 'holds every source free of the class, its page furniture, and wrapfig' {
        # Plain-text patterns matched case-insensitively. CHANGELOG.md names the old class in
        # its history and is not rewritten, so it stays out of the scan.
        $needles = @(
            'scrartcl', 'scrbook', 'scrreprt', 'scrlayer', 'scrheadings', 'scrbase',
            'koma-script', 'komascript', 'komafont',
            'footsepline', 'wrapfig',
            '\ModifyLayer', '\ihead', '\ifoot', '\ofoot', '\pagemark'
        )
        $sources = Get-ChildItem -LiteralPath $reportsDir -Recurse -Include `
            '*.qmd', '*.Rmd', '*.R', '*.tex', '*.lua', '*.yml', '*.yaml', '*.json', '*.md' |
            Where-Object FullName -NotMatch '[\\/]_output[\\/]'
        $hits = foreach ($needle in $needles) {
            $sources | Select-String -SimpleMatch -Pattern $needle |
                Where-Object { -not $_.Path.EndsWith([System.IO.Path]::DirectorySeparatorChar + 'CHANGELOG.md') } |
                ForEach-Object {
                    "$needle at $([System.IO.Path]::GetRelativePath($reportsDir, $_.Path)):$($_.LineNumber)"
                }
        }
        $hits | Should -BeNullOrEmpty
    }
}

Describe 'The report table covers the reports that exist' -ForEach @(@{ Table = $reports }) {
    It 'holds one row per directory under reports/ with a _quarto.yml' {
        # A directory outside the table escapes the per-report tests; a row without its
        # directory fails those tests on the missing _quarto.yml.
        $configured = @(
            Get-ChildItem -LiteralPath $reportsDir -Directory |
                Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName '_quarto.yml') } |
                ForEach-Object Name | Sort-Object
        )
        $configured | Should -Be @($Table.Name | Sort-Object)
    }
}
