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

        # An export pattern holds a regular expression of R's, whose classes have no
        # meaning to another engine; this pattern admits any name that begins with a
        # letter, which is what the namespace loader does with it.
        [System.IO.File]::WriteAllText((Join-Path $fixture 'NAMESPACE-Pattern-Posix'),
            "exportPattern(""^[[:alpha:]]+"")`n")
        $posix = Join-Path $fixture 'posix-pattern'
        New-Item -ItemType Directory -Path $posix -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $posix '_content.qmd'), $document)
        $script:posixDirectory = $posix

        # A report attaches the package through the loader its `_setup.qmd` sources, so a
        # bare call of an exported name reaches it. A name the project assigns itself and
        # a name of no export are the two calls that are not the package's.
        $attached = Join-Path $fixture 'attached'
        New-Item -ItemType Directory -Path $attached -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $attached '_setup.qmd'), (@(
            '```{r Load}'
            'helper <- function() 1'
            'kept_fun <- function() 2'
            'd <- exported_fun(1)'
            '```'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $attached '_content.qmd'), (@(
            '```{r Body}'
            'x <- kept_fun()'
            'y <- tidyverse_call()'
            '```'
            ''
        ) -join "`n"))
        $script:attachedDirectory = $attached

        # A name the project binds with the arrow or a for loop is its own exactly as one
        # bound with `<-`, so the check stays silent on a later call of it; these two forms
        # are the ones a scan of only `<-` and `=` would miss.
        $bound = Join-Path $fixture 'bound-arrow'
        New-Item -ItemType Directory -Path $bound -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $bound '_setup.qmd'), (@(
            '```{r Bind}'
            '42 -> exported_fun'
            'for (kept_fun in list(1)) {}'
            '```'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $bound '_content.qmd'), (@(
            '```{r Call}'
            'x <- exported_fun()'
            'y <- kept_fun()'
            '```'
            ''
        ) -join "`n"))
        $script:boundDirectory = $bound

        # A name an export pattern REJECTS — it begins with a dot, so the POSIX class for a
        # letter does not admit it — is a finding even under that pattern.
        $rejected = Join-Path $fixture 'pattern-rejected'
        New-Item -ItemType Directory -Path $rejected -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $rejected '_content.qmd'), (@(
            '```{r Bad}'
            'x <- neoipcr::.hidden(1)'
            '```'
            ''
        ) -join "`n"))
        $script:rejectedDirectory = $rejected

        # Quarto's own inline form and the two places a chunk's options hold R: the header
        # after the engine name, and a block option behind `!expr`. A render runs all
        # three, so a qualified call written there counts as one written in the body.
        $optionsDirectory = Join-Path $fixture 'option-code'
        New-Item -ItemType Directory -Path $optionsDirectory -Force | Out-Null
        $option_document = @(
            'A Quarto span `{r} neoipcr::quarto_span()` runs.'
            ''
            '```{r, fig.cap=neoipcr::header_option()}'
            '#| fig.cap: !expr neoipcr::block_option()'
            '1 + 1'
            '```'
            ''
        ) -join "`n"
        [System.IO.File]::WriteAllText((Join-Path $optionsDirectory '_content.qmd'), $option_document)
        $script:optionsDirectory = $optionsDirectory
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

    It 'flags a call of the attached package that does not name it' {
        $out = & pwsh -NoProfile -File $driver -NamespacePath (Join-Path $fixture 'NAMESPACE') `
            -ReportsPath $attachedDirectory -Label 'the fixture'
        $LASTEXITCODE | Should -Be 1
        ($out -join "`n") | Should -Match '_setup\.qmd:4\s+exported_fun\s+is a call of an exported name'
        ($out -join "`n") | Should -Match 'write neoipcr::exported_fun'
        ($out -join "`n") | Should -Not -Match 'kept_fun\s+is a call'
        ($out -join "`n") | Should -Not -Match 'tidyverse_call'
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

    It 'reads a qualified call written in a chunk option, in either form' {
        $out = & pwsh -NoProfile -File $driver -NamespacePath (Join-Path $fixture 'NAMESPACE') `
            -ReportsPath $optionsDirectory -Label 'the option fixture'
        $LASTEXITCODE | Should -Be 1
        ($out -join "`n") | Should -Match '3 calls into neoipcr'
        ($out -join "`n") | Should -Match '_content\.qmd:1\s+neoipcr::quarto_span'
        ($out -join "`n") | Should -Match '_content\.qmd:3\s+neoipcr::header_option'
        ($out -join "`n") | Should -Match '_content\.qmd:4\s+neoipcr::block_option'
    }

    It 'reads a qualified call spread over lines as one call' {
        $out = & pwsh -NoProfile -File $driver -NamespacePath (Join-Path $fixture 'NAMESPACE') `
            -ReportsPath $exportsDirectory -Label 'the fixture'
        ($out -join "`n") | Should -Match '2 calls into neoipcr'
    }

    It 'accepts a name an export pattern admits by a class of R, not of the checker' {
        $out = & pwsh -NoProfile -File $driver -NamespacePath (Join-Path $fixture 'NAMESPACE-Pattern-Posix') `
            -ReportsPath $posixDirectory -Label 'the POSIX pattern fixture'
        $LASTEXITCODE | Should -Be 0
        ($out -join "`n") | Should -Match '2 calls into neoipcr'
    }

    It 'gives the code for a check that could not run when an input is missing' {
        # Under ErrorActionPreference Stop, a written error would throw and the code
        # would never be reached, leaving the findings code in its place.
        $out = & pwsh -NoProfile -File $driver -NamespacePath (Join-Path $fixture 'NAMESPACE-Absent') `
            -ReportsPath $exportsDirectory 2>&1
        $LASTEXITCODE | Should -Be 2
        ($out -join "`n") | Should -Match 'NAMESPACE-Absent'
    }

    It 'removes the directory it created for itself when the run ends' {
        # A run cannot succeed without its work directory, since the collector writes its
        # tables there, so the exit code below is what proves a directory was made. The
        # marker says the cleanup removed that directory rather than the folder holding it.
        $parent = Join-Path ([System.IO.Path]::GetTempPath()) ('neoipc-surface-parent-' + [Guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $parent | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $parent 'marker.txt'), 'stay')
        $decoy = Join-Path $parent 'neoipc-call-surface-decoy'
        New-Item -ItemType Directory -Path $decoy | Out-Null
        $envTemporary = @{ TMP = $env:TMP; TEMP = $env:TEMP }
        try {
            $env:TMP = $parent
            $env:TEMP = $parent
            & pwsh -NoProfile -File $driver -NamespacePath (Join-Path $fixture 'NAMESPACE') `
                -ReportsPath $exportsDirectory | Out-Null
            $LASTEXITCODE | Should -Be 0 -Because 'the run read its fixtures through a directory of its own'
            $leftover = @(Get-ChildItem -LiteralPath $parent -Directory -Filter 'neoipc-call-surface-*' |
                Where-Object FullName -ne $decoy)
            $leftover | Should -BeNullOrEmpty -Because 'a run without -TempDirectory must leave nothing behind in the system temp folder'
            Test-Path -LiteralPath (Join-Path $parent 'marker.txt') | Should -BeTrue -Because 'only what the run made is removed'
            Test-Path -LiteralPath $decoy | Should -BeTrue -Because 'a directory of the same shape is not the run''s own'
        } finally {
            $env:TMP = $envTemporary.TMP
            $env:TEMP = $envTemporary.TEMP
            Remove-Item -LiteralPath $parent -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'leaves a bare call of a name an export pattern admits unqualified' {
        # The reports attach the package, so a bare name is a call of it — but a name an
        # export pattern admits is left alone, because such a pattern admits base names.
        # Under this NAMESPACE the bare `exported_fun` is admitted by the pattern, so the
        # run must find nothing at all.
        $out = & pwsh -NoProfile -File $driver -NamespacePath (Join-Path $fixture 'NAMESPACE-Pattern') `
            -ReportsPath $attachedDirectory -Label 'the pattern fixture'
        ($out -join "`n") | Should -Not -Match 'does not name the package'
        $LASTEXITCODE | Should -Be 0
    }

    It 'reports a name an export pattern rejects, so an always-admit cannot pass' {
        $out = & pwsh -NoProfile -File $driver -NamespacePath (Join-Path $fixture 'NAMESPACE-Pattern-Posix') `
            -ReportsPath $rejectedDirectory -Label 'the POSIX pattern fixture'
        $LASTEXITCODE | Should -Be 1
        ($out -join "`n") | Should -Match '\.hidden\s+is not exported by'
    }

    It 'stays silent on a name the project binds with the arrow or a for loop' {
        # The check promises silence on a name the project binds itself, whichever operator
        # binds it; the arrow and the for loop are the two a `<-` scan misses.
        $out = & pwsh -NoProfile -File $driver -NamespacePath (Join-Path $fixture 'NAMESPACE') `
            -ReportsPath $boundDirectory -Label 'the fixture'
        ($out -join "`n") | Should -Not -Match 'does not name the package'
        $LASTEXITCODE | Should -Be 0
    }
}
