#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Proves the neoipcr call-surface checker on synthetic reports and NAMESPACE files.

.DESCRIPTION
    Builds a reports directory whose R code calls neoipcr in the ways the checker must tell
    apart and checks it two ways. The checker's module function, Get-ReportNeoipcrCallSurface,
    is called in process on each fixture: its returned findings (file, line, the called name,
    the reason) and the counts it writes to the host are asserted directly, which is how a
    caller uses it. A small set runs the command-line script scripts/Test-ReportNeoipcrCallSurface.ps1
    as a child process, because only a child process carries the exit code, and it pins that a
    `-File` run's log shows each finding's file and line. Nothing is read from a remote, and no
    live report is needed. The fixtures live under Pester's test drive, so a run writes nothing
    into the shared system temp folder.
#>
Describe 'The neoipcr call surface of the reports' {
    BeforeAll {
        $moduleRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
        Import-Module $moduleRoot -Force
        $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..')).Path
        $script:driver = Join-Path $repoRoot 'scripts/Test-ReportNeoipcrCallSurface.ps1'

        # Under Pester's test drive: the run leaves nothing in the system temp folder behind.
        $fixture = Join-Path $TestDrive 'call-surface-fixtures'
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

        # A line that names another chunk is knitr's: it runs that chunk's code there, which is no R in
        # this one. The calls around it keep their lines.
        $referringDirectory = Join-Path $fixture 'referring'
        New-Item -ItemType Directory -Path $referringDirectory -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $referringDirectory '_content.qmd'), (@(
            '```{r}'
            '#| label: shared-code'
            'one <- neoipcr::exported_fun()'
            '```'
            '```{r}'
            '<<shared-code>>'
            'two <- neoipcr::gone_fun()'
            '```'
            ''
        ) -join "`n"))
        $script:referringDirectory = $referringDirectory

        # An export pattern holds a regular expression of R's, whose classes have no
        # meaning to another engine; this pattern admits any name that begins with a
        # letter, which is what the namespace loader does with it.
        [System.IO.File]::WriteAllText((Join-Path $fixture 'NAMESPACE-Pattern-Posix'),
            "exportPattern(""^[[:alpha:]]+"")`n")
        $posix = Join-Path $fixture 'posix-pattern'
        New-Item -ItemType Directory -Path $posix -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $posix '_content.qmd'), $document)
        $script:posixDirectory = $posix

        # The reports never attach neoipcr, so a bare call of an exported name finds no function
        # on the search path and halts at render time; the check reports it. A name the project
        # assigns itself and a name of no export are the two calls that are not the package's.
        # `Report.qmd` is the rendered entry document the real reports have: it splices the two
        # partials into one render session, which is what binds `kept_fun` — bound in `_setup.qmd`
        # — where `_content.qmd` calls it. A partial's binding reaches only the documents that
        # include it, never another report's document, and the check reads that reach.
        $bareExport = Join-Path $fixture 'bare-export'
        New-Item -ItemType Directory -Path $bareExport -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $bareExport '_setup.qmd'), (@(
            '```{r Load}'
            'helper <- function() 1'
            'kept_fun <- function() 2'
            'd <- exported_fun(1)'
            '```'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $bareExport '_content.qmd'), (@(
            '```{r Body}'
            'x <- kept_fun()'
            'y <- tidyverse_call()'
            '```'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $bareExport 'Report.qmd'), (@(
            '{{< include _setup.qmd >}}'
            '{{< include _content.qmd >}}'
            ''
        ) -join "`n"))
        $script:bareExportDirectory = $bareExport

        # A name the report binds with the arrow or a for loop is its own, exactly as one bound
        # with `<-`, so the check stays silent on a later call of it; the arrow and the for loop
        # are the two forms a scan of only `<-` and `=` would miss. The bindings here are functions
        # so the later call returns a value. The check treats a self-bound name as the report's own
        # whatever it holds; R resolves a call past a binding that holds no function, but the
        # reports load neoipcr unattached, so such a bare call reaches no package function and
        # halts the render rather than being something the check would report.
        $bound = Join-Path $fixture 'bound-arrow'
        New-Item -ItemType Directory -Path $bound -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $bound '_setup.qmd'), (@(
            '```{r Bind}'
            '(function() 1) -> exported_fun'
            'for (kept_fun in list(function() 2)) {}'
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
        [System.IO.File]::WriteAllText((Join-Path $bound 'Report.qmd'), (@(
            '{{< include _setup.qmd >}}'
            '{{< include _content.qmd >}}'
            ''
        ) -join "`n"))
        $script:boundDirectory = $bound

        # A binding is silent exactly for the documents the render assembles it into, never for a
        # sibling report: `P1` binds `exported_fun` in its `_setup.qmd` and calls it bare in the
        # document that includes that setup, which stays silent; `P2` calls the same name bare with
        # no binding of its own, and its call is the finding.
        $cross = Join-Path $fixture 'cross-project'
        New-Item -ItemType Directory -Path (Join-Path $cross 'P1') -Force | Out-Null
        New-Item -ItemType Directory -Path (Join-Path $cross 'P2') -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $cross 'P1' '_setup.qmd'), (@(
            '```{r Bind}'
            'exported_fun <- function() 1'
            '```'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $cross 'P1' 'Report.qmd'), (@(
            '{{< include _setup.qmd >}}'
            ''
            '```{r Call}'
            'x <- exported_fun()'
            '```'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $cross 'P2' 'Report.qmd'), (@(
            '```{r Call}'
            'x <- exported_fun()'
            '```'
            ''
        ) -join "`n"))
        $script:crossProjectDirectory = $cross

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

        # reports/tests/ holds testthat fixtures that call a fake neoipcr's names on purpose, so the
        # collector leaves that directory out; otherwise a fixture's call would read as a report call
        # no release exports. The clean top-level report below carries one exported call the scan
        # counts, so a passing run proves the scan read the report tree and skipped the tests/, not
        # that it read nothing at all; the unexported call under tests/ is what a missing skip would
        # turn into a finding.
        $testsExcluded = Join-Path $fixture 'tests-excluded'
        New-Item -ItemType Directory -Path (Join-Path $testsExcluded 'tests') -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $testsExcluded '_content.qmd'), (@(
            '```{r Report}'
            'tbl <- neoipcr::exported_fun(x = 1)'
            '```'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $testsExcluded 'tests' 'helper-package.R'), (@(
            'local_call <- function() neoipcr::gone_fun(1)'
            ''
        ) -join "`n"))
        $script:testsExcludedDirectory = $testsExcluded

        # The exclusion above is relative to the reports root, not the raw path. A report tree that
        # merely stands under a directory named `tests` is no test directory: pointing the collector at
        # `<...>/tests/reports` here must read the top-level report's call, not skip the whole tree as an
        # absolute `tests/` search would. The exported call under it is what a raw-path match would drop.
        $reportsUnderTests = Join-Path $fixture 'tests' 'reports'
        New-Item -ItemType Directory -Path $reportsUnderTests -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $reportsUnderTests '_content.qmd'), (@(
            '```{r Report}'
            'tbl <- neoipcr::exported_fun(x = 1)'
            '```'
            ''
        ) -join "`n"))
        $script:reportsUnderTestsDirectory = $reportsUnderTests

        # A report's own `tests/` is not the top-level `reports/tests/`: the exclusion above is relative to
        # the reports root and matches only `<root>/tests/`, so `MyReport/tests/` is report code the
        # collector reads. The body carries one exported call the scan counts; the report's own tests carry
        # an exported call the scan counts (proving it was read, unlike the top-level tests/) and an
        # unexported call that turns into the finding — a report's own tests/ skipped the way the top level
        # is skipped would report neither the extra call nor the finding.
        $reportOwnTests = Join-Path $fixture 'report-own-tests'
        New-Item -ItemType Directory -Path (Join-Path $reportOwnTests 'MyReport/tests') -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $reportOwnTests 'MyReport/_content.qmd'), (@(
            '```{r Report}'
            'tbl <- neoipcr::exported_fun(x = 1)'
            '```'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $reportOwnTests 'MyReport/tests/helper.R'), (@(
            'local_call <- function() neoipcr::exported_fun(1)'
            'local_miss <- function() neoipcr::gone_fun(1)'
            ''
        ) -join "`n"))
        $script:reportOwnTestsDirectory = $reportOwnTests

        $script:fixture = $fixture
        $script:namespaceFile = Join-Path $fixture 'NAMESPACE'
        $script:namespacePattern = Join-Path $fixture 'NAMESPACE-Pattern'
        $script:namespacePosix = Join-Path $fixture 'NAMESPACE-Pattern-Posix'
        $script:exportsDirectory = $exports
        $script:unexportedDirectory = $unexported
        $script:patternedDirectory = $patterned

        # A call of the checker in process, the way a caller uses it: the findings it returns and
        # the counts it writes to the host. Every finding is a NeoIPC.ReportCallSurfaceFinding with
        # File, Line, Called, and Reason. The counts are on the information stream, so they are
        # captured on -InformationVariable rather than from the returned objects.
        function Invoke-SurfaceChecker {
            param([string]$Namespace, [string]$Reports, [string]$Label = 'the fixture')
            $info = $null
            $findings = @(Get-ReportNeoipcrCallSurface -NamespacePath $Namespace -ReportsPath $Reports `
                -Label $Label -InformationVariable info -InformationAction SilentlyContinue)
            @{ Findings = $findings; Info = ($info | ForEach-Object { $_.MessageData } | Out-String) }
        }
    }

    It 'accepts a call to an exported name and counts no call from prose or a string' {
        $r = Invoke-SurfaceChecker -Namespace $script:namespaceFile -Reports $script:exportsDirectory
        $r.Info | Should -Match '2 calls into neoipcr'
        $r.Findings | Should -BeNullOrEmpty
    }

    It 'names the file, line, name, and reason of a call the NAMESPACE does not export' {
        $r = Invoke-SurfaceChecker -Namespace $script:namespaceFile -Reports $script:unexportedDirectory
        $gone = @($r.Findings | Where-Object { $_.Called -eq 'neoipcr::gone_fun' })
        $gone.Count | Should -Be 1
        $gone[0].File | Should -Match '_content\.qmd$'
        $gone[0].Line | Should -Be 7
        $gone[0].Reason | Should -Match 'is not exported by the fixture'
        $reach = @($r.Findings | Where-Object { $_.Called -eq 'neoipcr:::kept_fun' })
        $reach.Count | Should -Be 1
        $reach[0].File | Should -Match '_content\.qmd$'
        $reach[0].Line | Should -Be 14
        $reach[0].Reason | Should -Match 'reaches into the package with `:::`'
    }

    It 'flags a triple-colon call to a name the NAMESPACE does export' {
        $r = Invoke-SurfaceChecker -Namespace $script:namespaceFile -Reports $script:unexportedDirectory
        @($r.Findings | Where-Object { $_.Called -eq 'neoipcr:::kept_fun' }).Count | Should -Be 1 -Because 'a `:::` reach is a finding whatever the export list holds'
    }

    It 'flags a bare call of an exported name that does not name the package' {
        $r = Invoke-SurfaceChecker -Namespace $script:namespaceFile -Reports $script:bareExportDirectory
        $bare = @($r.Findings | Where-Object { $_.Called -eq 'exported_fun' })
        $bare.Count | Should -Be 1
        $bare[0].File | Should -Match '_setup\.qmd$'
        $bare[0].Line | Should -Be 4
        $bare[0].Reason | Should -Match 'is a call of an exported name that does not name the package'
        $bare[0].Reason | Should -Match 'write neoipcr::exported_fun'
        $r.Findings.Called | Should -Not -Contain 'kept_fun' -Because 'a name the report assigns for itself is its own'
        $r.Findings.Called | Should -Not -Contain 'tidyverse_call' -Because 'a name of no export is not the package'
    }

    It 'lets a binding reach only the documents that include it, not a sibling report' {
        # A partial's binding is in scope exactly where the render assembles it: the entry document
        # of the report that includes it, and the partials of that same report. The check exempts a
        # bare call for a name bound in the same document, and the sibling report calling the same
        # exported name with no binding of its own stays a finding. A silence that spread across the
        # whole reports tree would read the P2 call as bound by P1 and pass.
        $r = Invoke-SurfaceChecker -Namespace $script:namespaceFile -Reports $script:crossProjectDirectory -Label 'the cross-project fixture'
        $bare = @($r.Findings | Where-Object { $_.Called -eq 'exported_fun' })
        $bare.Count | Should -Be 1 -Because 'the call in P1 is bound by the setup its document includes and stands silent, while the call in P2 has no binding in any document that assembles it'
        $bare[0].File | Should -Match 'P2[/\\]Report\.qmd$'
        $bare[0].Line | Should -Be 2
        $bare[0].Reason | Should -Match 'does not name the package'
    }

    It 'states the bare-call count as its own sentence, not as a fraction of the calls' {
        # The bare calls are counted over the exported names the reports call, not over all the
        # calls: a summary reading "1 of them" makes the count look like a share of the line above
        # it, where the line above counts every call into the package. The sentence states its own
        # base.
        $r = Invoke-SurfaceChecker -Namespace $script:namespaceFile -Reports $script:bareExportDirectory
        $r.Info | Should -Match '1 call of an exported name does not name the package\.' -Because 'the count names what it counts, agreeing with it, so the reader never reads it as a share of the calls line'
        $r.Info | Should -Not -Match 'of them' -Because 'no phrasing may carry a second meaning of the count'
    }

    It 'accepts a name an export pattern covers' {
        $r = Invoke-SurfaceChecker -Namespace $script:namespacePattern -Reports $script:patternedDirectory -Label 'the pattern fixture'
        $r.Info | Should -Match '2 calls into neoipcr' -Because 'without the count an extraction that found nothing would pass'
        $r.Info | Should -Match '1 export pattern is declared' -Because 'the fixture declares one export pattern, and the sentence agrees with its count'
        $r.Findings | Should -BeNullOrEmpty
    }

    It 'accepts a name written with quotes or backticks and a package written with backticks' {
        $r = Invoke-SurfaceChecker -Namespace $script:namespaceFile -Reports $script:quotedDirectory
        $r.Info | Should -Match '3 calls into neoipcr'
        $r.Findings | Should -BeNullOrEmpty
    }

    It 'reads a qualified call written as inline R in a line of prose' {
        $r = Invoke-SurfaceChecker -Namespace $script:namespaceFile -Reports $script:inlineDirectory -Label 'the inline fixture'
        $r.Info | Should -Match '2 calls into neoipcr'
        $gone = @($r.Findings | Where-Object { $_.Called -eq 'neoipcr::gone_fun' })
        $gone.Count | Should -Be 1
        $gone[0].File | Should -Match '_content\.qmd$'
        $gone[0].Line | Should -Be 1
    }

    It 'reads the calls of a chunk that runs another one by its name, and the other''s once' {
        $r = Invoke-SurfaceChecker -Namespace $script:namespaceFile -Reports $script:referringDirectory -Label 'the referring fixture'
        $r.Info | Should -Match '2 calls into neoipcr'
        $r.Findings.Called | Should -Be 'neoipcr::gone_fun'
        $r.Findings.Line | Should -Be 7
    }

    It 'reads a qualified call written in a chunk option, in either form' {
        $r = Invoke-SurfaceChecker -Namespace $script:namespaceFile -Reports $script:optionsDirectory -Label 'the option fixture'
        $r.Info | Should -Match '3 calls into neoipcr'
        foreach ($called in 'neoipcr::quarto_span', 'neoipcr::header_option', 'neoipcr::block_option') {
            @($r.Findings | Where-Object { $_.Called -eq $called }).Count | Should -Be 1 -Because "$called is a qualified call the render runs"
        }
        ($r.Findings | Where-Object { $_.Called -eq 'neoipcr::quarto_span' }).Line | Should -Be 1
        ($r.Findings | Where-Object { $_.Called -eq 'neoipcr::header_option' }).Line | Should -Be 3
        ($r.Findings | Where-Object { $_.Called -eq 'neoipcr::block_option' }).Line | Should -Be 4
    }

    It 'leaves a fake package under reports/tests out of the report call surface' {
        # The tests/ fixture's unexported call is no report call. A clean top-level report carries
        # one exported call, so the scan demonstrably ran and skipped the tests/: with the skip
        # removed, gone_fun would turn up among the findings.
        $r = Invoke-SurfaceChecker -Namespace $script:namespaceFile -Reports $script:testsExcludedDirectory -Label 'the tests fixture'
        $r.Findings | Should -BeNullOrEmpty -Because 'the unexported call under tests/ is skipped, so the report tree has no finding'
        $r.Info | Should -Match '1 call into neoipcr' -Because 'the top-level exported call was read, so the scan read the report tree'
    }

    It 'reads a report tree that stands under a directory named tests' {
        # The tests/ exclusion is relative to the reports root, so a checkout merely nested under a
        # directory named `tests` is read in full; a raw `tests/` path match would drop every source.
        $r = Invoke-SurfaceChecker -Namespace $script:namespaceFile -Reports $script:reportsUnderTestsDirectory -Label 'the nested-under-tests fixture'
        $r.Findings | Should -BeNullOrEmpty -Because 'the single exported call is a real report call, not a test'
        $r.Info | Should -Match '1 call into neoipcr' -Because 'the collector reads the tree under a parent named tests'
    }

    It 'reads a report''s own tests/ folder, which is not the top-level reports/tests/' {
        # The exclusion covers only <root>/tests/, so a report's own tests/ folder is report code the
        # collector reads: its exported call is counted and its unexported call is a finding. A
        # report's own tests/ skipped the way the top level is skipped would give a clean 1-call run.
        $r = Invoke-SurfaceChecker -Namespace $script:namespaceFile -Reports $script:reportOwnTestsDirectory -Label 'the report-own-tests fixture'
        $r.Info | Should -Match '3 calls into neoipcr' -Because 'all three qualified calls are counted: the body call, the report-own-tests exported call, and its unexported call'
        $gone = @($r.Findings | Where-Object { $_.Called -eq 'neoipcr::gone_fun' })
        $gone.Count | Should -Be 1 -Because "a call under a report's own tests/ is a report call, not a skipped test"
        $gone[0].File | Should -Match 'MyReport.*helper\.R$'
        $gone[0].Line | Should -Be 2
    }

    It 'reads a qualified call spread over lines as one call' {
        $r = Invoke-SurfaceChecker -Namespace $script:namespaceFile -Reports $script:exportsDirectory
        $r.Info | Should -Match '2 calls into neoipcr'
        $r.Findings | Should -BeNullOrEmpty
    }

    It 'accepts a name an export pattern admits by a class of R, not of the checker' {
        $r = Invoke-SurfaceChecker -Namespace $script:namespacePosix -Reports $script:posixDirectory -Label 'the POSIX pattern fixture'
        $r.Info | Should -Match '2 calls into neoipcr'
        $r.Findings | Should -BeNullOrEmpty
    }

    It 'throws when the check cannot run because an input is missing' {
        # A check that could not run surfaces as an exception, not a quiet empty result, so a broken
        # guard never reads as a clean surface.
        { Get-ReportNeoipcrCallSurface -NamespacePath (Join-Path $script:fixture 'NAMESPACE-Absent') `
            -ReportsPath $script:exportsDirectory } |
            Should -Throw -ExpectedMessage '*NAMESPACE-Absent*'
    }

    It 'flags no bare call under a NAMESPACE that exports only by pattern' {
        # A bare call is flagged only for a name the NAMESPACE exports BY NAME. This NAMESPACE
        # declares its exports with exportPattern and names none, so the bare `exported_fun` matches
        # no named export and there is no finding. The control reads the same fixture under a NAMESPACE
        # that names `exported_fun`, where the bare call IS a finding — so the scan read the call, and
        # the silence above is the absent named export rather than a scan that read nothing.
        $r = Invoke-SurfaceChecker -Namespace $script:namespacePattern -Reports $script:bareExportDirectory -Label 'the pattern fixture'
        $r.Findings | Should -BeNullOrEmpty -Because 'a NAMESPACE that exports only by pattern names no export for the bare-call check to match'
        $control = Invoke-SurfaceChecker -Namespace $script:namespaceFile -Reports $script:bareExportDirectory -Label 'the plain-NAMESPACE control'
        @($control.Findings | Where-Object { $_.Called -eq 'exported_fun' }).Count |
            Should -Be 1 -Because 'under a NAMESPACE that names exported_fun the same bare call is a finding, so the scan read it'
    }

    It 'reports a name an export pattern rejects, so an always-admit cannot pass' {
        $r = Invoke-SurfaceChecker -Namespace $script:namespacePosix -Reports $script:rejectedDirectory -Label 'the POSIX pattern fixture'
        $hidden = @($r.Findings | Where-Object { $_.Called -eq 'neoipcr::.hidden' })
        $hidden.Count | Should -Be 1
        $hidden[0].Reason | Should -Match 'is not exported by'
    }

    It 'stays silent on a name the project binds with the arrow or a for loop' {
        # The check promises silence on a name the project binds itself, whichever operator binds it;
        # the arrow and the for loop are the two a `<-` scan misses. The control reads a fixture that
        # calls the same exported name bare but never binds it, where the call IS a finding, so the
        # silence here is the binding scan and not a scan that read nothing.
        $r = Invoke-SurfaceChecker -Namespace $script:namespaceFile -Reports $script:boundDirectory
        $r.Findings | Should -BeNullOrEmpty
        $control = Invoke-SurfaceChecker -Namespace $script:namespaceFile -Reports $script:bareExportDirectory -Label 'the unbound control'
        @($control.Findings | Where-Object { $_.Called -eq 'exported_fun' }).Count |
            Should -Be 1 -Because 'the same bare exported call is a finding when unbound, so a scan that read nothing fails here'
    }

    # The exit code and the script's log exist only when the checker runs as a process of its own,
    # so a small set drives scripts/Test-ReportNeoipcrCallSurface.ps1 as a child. One of them pins
    # the one thing the in-process call cannot see: that a `pwsh -File` run's log carries each
    # finding's row as the registered table view renders it — suppress the return and that log goes
    # empty.

    It 'exits 0 and reports its counts for a clean surface when run as a script' {
        $out = & pwsh -NoProfile -File $driver -NamespacePath $script:namespaceFile `
            -ReportsPath $script:exportsDirectory -Label 'the fixture'
        $LASTEXITCODE | Should -Be 0
        ($out -join "`n") | Should -Match '2 calls into neoipcr'
    }

    It 'shows each finding with its file and line and exits 1 when run as a script' {
        $out = & pwsh -NoProfile -File $driver -NamespacePath $script:namespaceFile `
            -ReportsPath $script:unexportedDirectory -Label 'the fixture'
        $LASTEXITCODE | Should -Be 1
        ($out -join "`n") | Should -Match '_content\.qmd\s+7\s+neoipcr::gone_fun' -Because 'the script returns each finding and the registered table view writes file, line, and called name on one wrapped row, so a -File run''s log carries them'
        ($out -join "`n") | Should -Match '_content\.qmd\s+14\s+neoipcr:::kept_fun\s+reaches into'
    }

    It 'states the not-satisfied count in agreement with it when run as a script' {
        # The fixture's single finding makes the driver's summary singular: a reader of a CI log
        # reads "1 calls ... are" as a broken sentence, and the other summary sentences of this
        # output already agree with their counts.
        $out = & pwsh -NoProfile -File $driver -NamespacePath $script:namespaceFile `
            -ReportsPath $script:bareExportDirectory -Label 'the fixture'
        $LASTEXITCODE | Should -Be 1
        ($out -join "`n") | Should -Match '1 call of the reports is not satisfied by the fixture\.' -Because 'the summary sentence agrees with the count it states'
    }

    It 'shows each finding''s reason when the view renders at a narrow host width' {
        # A table of four configured columns loses its last column wherever the host width
        # cannot lay them all out: rendered at width 60, File, Line, and Called print, Called
        # wrapping mid-word, and the Reason that says what is wrong is gone. A CI log and a
        # pipe are such hosts, and the width they impose is not the writer's. The fixed width
        # here renders the registered view in-process, so the view cannot drift back to a form
        # whose reason depends on the host.
        $findings = @(& $driver -NamespacePath $script:namespaceFile `
            -ReportsPath $script:unexportedDirectory -Label 'the fixture')
        $rendered = $findings | Out-String -Width 60
        # Where a narrow row breaks is the host's: at a word boundary on this machine,
        # inside a word on the Linux runner. No regex over the wrapped text matches
        # both, and no join of a row's continuation lines restores what the break
        # consumed — no separator suits both break kinds. Matching the rendering with
        # its whitespace removed asserts the row's letters stand in order wherever the
        # host broke the line, and gives up asserting the spaces between them. Both
        # failure modes keep the test red: a reason that never reaches the output, and
        # a truncated cell, whose ellipsis no whitespace removal erases.
        $unspaced = $rendered -replace '\s', ''
        $unspaced | Should -Not -Match '\u2026' `
            -Because 'nothing in the narrow rendering stands truncated, so the match below reads a whole reason rather than its head'
        $unspaced | Should -Match '_content\.qmd7neoipcr::gone_funisnotexportedbythefixture' `
            -Because 'the row carries its reason to the end at a narrow width, not just its start'
        $unspaced | Should -Match '_content\.qmd14neoipcr:::kept_funreachesintothepackagewith`:::`' `
            -Because 'the row keeps the end of its reason when the host is narrow, wrapped or whole'
    }

    It 'returns the findings as objects when the script is run in-process' {
        # A script that reports data returns the objects; only a caller who receives them can
        # pipe, filter, or re-render them. Exit codes carry summaries, so the run is driven here
        # in-process, where `exit` ends the script scope and sets $LASTEXITCODE while the emitted
        # findings reach the caller.
        $findings = @(& $driver -NamespacePath $script:namespaceFile `
            -ReportsPath $script:unexportedDirectory -Label 'the fixture')
        $LASTEXITCODE | Should -Be 1 -Because 'a finding is still a failing run when the caller takes the objects'
        $findings | Should -HaveCount 2 -Because 'both findings of the fixture reach the caller'
        ($findings | Where-Object { $_.File -eq '_content.qmd' -and $_.Called -eq 'neoipcr::gone_fun' -and $_.Line }) |
            Should -HaveCount 1 -Because 'each finding arrives as the typed object, carrying its file, line, called name, and reason'
        'NeoIPC.ReportCallSurfaceFinding' | Should -BeIn $findings[0].PSObject.TypeNames
    }

    It 'gives the code for a check that could not run when an input is missing' {
        # The function throws, and the script carries that out as code 2 rather than the findings code.
        $out = & pwsh -NoProfile -File $driver -NamespacePath (Join-Path $script:fixture 'NAMESPACE-Absent') `
            -ReportsPath $script:exportsDirectory 2>&1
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
        # All three temp variables are redirected: .NET's GetTempPath reads TMPDIR on Linux
        # (else /tmp) and TMP/TEMP on Windows, and the build job that runs this suite on
        # ubuntu needs TMPDIR set for the run's own directory to land under $parent at all.
        $envSaved = @{ TMP = $env:TMP; TEMP = $env:TEMP; TMPDIR = $env:TMPDIR }
        $hadTmpDir = $null -ne $env:TMPDIR
        try {
            $env:TMP = $parent
            $env:TEMP = $parent
            $env:TMPDIR = $parent
            & pwsh -NoProfile -File $driver -NamespacePath $script:namespaceFile `
                -ReportsPath $script:exportsDirectory | Out-Null
            $LASTEXITCODE | Should -Be 0 -Because 'the run read its fixtures through a directory of its own'
            $leftover = @(Get-ChildItem -LiteralPath $parent -Directory -Filter 'neoipc-call-surface-*' |
                Where-Object FullName -ne $decoy)
            $leftover | Should -BeNullOrEmpty -Because 'a run without -TempDirectory must leave nothing behind in the system temp folder'
            Test-Path -LiteralPath (Join-Path $parent 'marker.txt') | Should -BeTrue -Because 'only what the run made is removed'
            Test-Path -LiteralPath $decoy | Should -BeTrue -Because 'a directory of the same shape is not the run''s own'
        } finally {
            $env:TMP = $envSaved.TMP
            $env:TEMP = $envSaved.TEMP
            if ($hadTmpDir) { $env:TMPDIR = $envSaved.TMPDIR }
            else { Remove-Item -LiteralPath 'Env:\TMPDIR' -ErrorAction SilentlyContinue }
            Remove-Item -LiteralPath $parent -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}
