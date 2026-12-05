#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Proves the neoipcr call-surface checker on synthetic reports and NAMESPACE files.

.DESCRIPTION
    Builds a reports directory whose R code calls neoipcr in the ways the checker must
    tell apart, runs scripts/Test-ReportNeoipcrCallSurface.ps1 over it as a caller
    would, and asserts on its findings and exit code. Nothing is read from a remote,
    and no live report is needed.
#>
Describe 'The neoipcr call surface of the reports' {
    BeforeAll {
        $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..')).Path
        $script:driver = Join-Path $repoRoot 'scripts' 'Test-ReportNeoipcrCallSurface.ps1'
        $fixture = Join-Path ([System.IO.Path]::GetTempPath()) 'neoipc-call-surface-fixtures'
        if (Test-Path -LiteralPath $fixture) { Remove-Item -LiteralPath $fixture -Recurse -Force }
        $exports = Join-Path $fixture 'exported'
        $unexported = Join-Path $fixture 'unexported'
        $patterned = Join-Path $fixture 'patterned'
        $quoted = Join-Path $fixture 'quoted'
        New-Item -ItemType Directory -Path $exports, $unexported, $patterned, $quoted -Force | Out-Null

        [System.IO.File]::WriteAllText((Join-Path $fixture 'NAMESPACE'), "export(exported_fun)`nexport(kept_fun)`n")
        [System.IO.File]::WriteAllText((Join-Path $fixture 'NAMESPACE-Pattern'), "exportPattern(""^(exported_|kept_)"")`n")

        # Prose and a string name qualified calls that are no calls; the report body
        # starts below them, so a finding's line is the line in the document.
        $document = @(
            'Text above the code.'
            ''
            'A comment cannot be a call: `neoipcr::never_written`.'
            ''
            '```{r Show a table}'
            '#| echo: false'
            'tbl <- neoipcr::exported_fun('
            '  x = 1'
            ')'
            'other <- neoipcr::kept_fun()'
            'label <- "neoipcr::in_a_string"'
            '```'
            ''
        ) -join "`n"
        [System.IO.File]::WriteAllText((Join-Path $exports '_content.qmd'), $document)

        $broken = $document -replace 'neoipcr::exported_fun\(', 'neoipcr::gone_fun('
        $broken += '```{r Reach into the package}' + "`n" + 'neoipcr:::kept_fun()' + "`n" + '```' + "`n"
        [System.IO.File]::WriteAllText((Join-Path $unexported '_content.qmd'), $broken)

        [System.IO.File]::WriteAllText((Join-Path $patterned '_content.qmd'), $document)

        # The parser keeps the quoting characters of a name written with quotes or
        # backticks, and of a package written with backticks.
        $quoted_document = @(
            'Text.'
            ''
            '```{r Quote the names}'
            'one <- neoipcr::"exported_fun"('
            '  x = 1'
            ')'
            'two <- neoipcr::`kept_fun`()'
            'three <- `neoipcr`::kept_fun()'
            '```'
            ''
        ) -join "`n"
        [System.IO.File]::WriteAllText((Join-Path $quoted '_content.qmd'), $quoted_document)
        $script:quotedDirectory = $quoted

        # A render runs inline R as surely as a chunk, so a qualified call in a span
        # written in a line of prose counts.
        $inlineDirectory = Join-Path $fixture 'inline'
        New-Item -ItemType Directory -Path $inlineDirectory -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $inlineDirectory '_content.qmd'),
            ('Prose with `r neoipcr::exported_fun()` and `r neoipcr::gone_fun()` inside.' + "`n"))
        $script:inlineDirectory = $inlineDirectory
        $script:fixture = $fixture
        $script:exportsDirectory = $exports
        $script:unexportedDirectory = $unexported
        $script:patternedDirectory = $patterned
    }

    AfterAll {
        if (Test-Path -LiteralPath $script:fixture) {
            Remove-Item -LiteralPath $script:fixture -Recurse -Force
        }
    }

    It 'accepts a call to an exported name and counts no call from prose or a string' {
        $out = & pwsh -NoProfile -File $driver -NamespacePath (Join-Path $fixture 'NAMESPACE') `
            -ReportsPath $exportsDirectory -Label 'the fixture'
        $LASTEXITCODE | Should -Be 0
        ($out -join "`n") | Should -Match '2 calls into neoipcr'
    }

    It 'names the file and the line of a call the NAMESPACE does not export' {
        $out = & pwsh -NoProfile -File $driver -NamespacePath (Join-Path $fixture 'NAMESPACE') `
            -ReportsPath $unexportedDirectory -Label 'the fixture'
        $LASTEXITCODE | Should -Be 1
        ($out -join "`n") | Should -Match '_content\.qmd:7\s+neoipcr::gone_fun'
        ($out -join "`n") | Should -Match '_content\.qmd:14\s+neoipcr:::kept_fun\s+reaches into'
    }

    It 'fails on a triple-colon call to a name the NAMESPACE does export' {
        $out = & pwsh -NoProfile -File $driver -NamespacePath (Join-Path $fixture 'NAMESPACE') `
            -ReportsPath $unexportedDirectory -Label 'the fixture'
        ($out -join "`n") | Should -Match 'neoipcr:::kept_fun'
    }

    It 'accepts a name an export pattern covers' {
        $out = & pwsh -NoProfile -File $driver -NamespacePath (Join-Path $fixture 'NAMESPACE-Pattern') `
            -ReportsPath $patternedDirectory -Label 'the pattern fixture'
        $LASTEXITCODE | Should -Be 0
        # The count proves the calls were read and accepted by the pattern; without it
        # an extraction that found nothing would pass.
        ($out -join "`n") | Should -Match '2 calls into neoipcr'
        ($out -join "`n") | Should -Match 'export patterns are declared'
    }

    It 'accepts a name written with quotes or backticks and a package written with backticks' {
        $out = & pwsh -NoProfile -File $driver -NamespacePath (Join-Path $fixture 'NAMESPACE') `
            -ReportsPath $quotedDirectory -Label 'the fixture'
        $LASTEXITCODE | Should -Be 0
        ($out -join "`n") | Should -Match '3 calls into neoipcr'
    }

    It 'reads a qualified call written as inline R in a line of prose' {
        $out = & pwsh -NoProfile -File $driver -NamespacePath (Join-Path $fixture 'NAMESPACE') `
            -ReportsPath $inlineDirectory -Label 'the inline fixture'
        $LASTEXITCODE | Should -Be 1
        ($out -join "`n") | Should -Match '2 calls into neoipcr'
        ($out -join "`n") | Should -Match '_content\.qmd:1\s+neoipcr::gone_fun'
    }

    It 'reads a qualified call spread over lines as one call' {
        $out = & pwsh -NoProfile -File $driver -NamespacePath (Join-Path $fixture 'NAMESPACE') `
            -ReportsPath $exportsDirectory -Label 'the fixture'
        ($out -join "`n") | Should -Match '2 calls into neoipcr'
    }
}
