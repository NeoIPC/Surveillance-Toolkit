#Requires -Version 7.6

<#
.SYNOPSIS
    Pester v6 tests for what makes a build of the metadata packages a release: the step of the build workflow that
    decides it, the workflow links that make the release wait on the reports' R tests, the links that skip those tests
    for a pull request touching none of the paths they read, and the build script that hands the decision to both
    packages.
.DESCRIPTION
    A release refuses a language that is not finished, any other build warns of it. Were either link lost, every build
    would pass, a release with an unfinished language among them, so both are run here as they stand: the step's own
    text, taken from .github/workflows/build.yml and run the way GitHub runs a pwsh step, against a repository made for
    the test and a build script that only notes what it is given; and the build script itself, beside a module that only
    notes how it is called. Each runs in a process of its own, since the build script imports its module by name. The
    same silent-passing loss would let a release ship over red R tests, so the workflow's own links — the new job's
    matrix and its need from the release job — are held from the same parsed file. That a pull request touching none of
    the paths the reports' R tests read skips them, and nothing else does, is held the same way: the single list, the
    deciding step run the way GitHub runs a pwsh step, and the test job's links to the deciding job and to its checkout.

    Run: Invoke-Pester ./scripts/modules/NeoIPC-Tools/Tests/MetadataReleaseBuild.Tests.ps1
#>

$ErrorActionPreference = 'Stop'

BeforeAll {
    $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..')).Path
    $utf8NoBom = [System.Text.UTF8Encoding]::new($false)

    function Write-TestText([string]$Path, [string]$Text) {
        $parent = Split-Path -Parent $Path
        if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
        [System.IO.File]::WriteAllText($Path, ($Text -replace "`r`n", "`n"), $utf8NoBom)
    }

    function Invoke-TestProcess([string]$FileName, [string[]]$Argument, [string]$WorkingDirectory, [hashtable]$Environment = @{}) {
        # A program in a directory, without the GIT_ variables that a git hook exports and that would point git at the
        # repository the hook runs for.
        $start = [System.Diagnostics.ProcessStartInfo]::new($FileName)
        $start.WorkingDirectory = $WorkingDirectory
        $start.RedirectStandardOutput = $true
        $start.RedirectStandardError = $true
        foreach ($a in $Argument) { $start.ArgumentList.Add($a) }
        foreach ($name in @($start.Environment.Keys | Where-Object { $_ -clike 'GIT_*' })) { [void]$start.Environment.Remove($name) }
        foreach ($name in $Environment.Keys) { $start.Environment[$name] = $Environment[$name] }
        $process = [System.Diagnostics.Process]::Start($start)
        $errorText = $process.StandardError.ReadToEndAsync()
        $output = $process.StandardOutput.ReadToEnd()
        $process.WaitForExit()
        [pscustomobject]@{ ExitCode = $process.ExitCode; Output = $output; Error = $errorText.Result }
    }
}

Describe 'The build workflow''s step that renders the metadata packages' {
    BeforeAll {
        Import-Module powershell-yaml -ErrorAction Stop
        $workflow = Get-Content -LiteralPath (Join-Path $repoRoot '.github/workflows/build.yml') -Raw | ConvertFrom-Yaml
        $step = @($workflow['jobs']['build-metadata']['steps'] | Where-Object { [string]$_['run'] -clike '*`$isRelease*' })

        function New-TestRepository([string]$Name, [string[]]$Tag) {
            # A repository at metadata version 1.2.3 with the tags given, and a build script that notes its switch.
            $dir = Join-Path $TestDrive $Name
            Write-TestText (Join-Path $dir 'metadata/VERSION') "1.2.3`n"
            Write-TestText (Join-Path $dir 'scripts/Build-NeoIPCMetadataDistribution.ps1') @'
param([string]$OutputDirectory, [string]$Version, [switch]$RequireCompleteTranslation)
"built $Version, a release: $RequireCompleteTranslation"
'@
            $identity = '-c', 'user.name=test', '-c', 'user.email=test@example.org', '-c', 'commit.gpgsign=false', '-c', 'tag.gpgsign=false'
            foreach ($command in @('init', '--quiet'), @('add', '--all'), ($identity + 'commit', '--quiet', '-m', 'test')) {
                $run = Invoke-TestProcess 'git' $command $dir
                if ($run.ExitCode -ne 0) { throw "git $command failed: $($run.Error)" }
            }
            foreach ($t in $Tag) { if ((Invoke-TestProcess 'git' ($identity + 'tag', $t) $dir).ExitCode -ne 0) { throw "Tagging $t failed." } }
            $dir
        }
        function Invoke-TestStep([string]$Directory, [string]$RefType) {
            # GitHub writes the step to a file between these two lines and runs it with this command.
            $file = Join-Path $TestDrive "step-$([guid]::NewGuid().ToString('N')).ps1"
            Write-TestText $file ("`$ErrorActionPreference = 'stop'`n" + $step[0]['run'] + "`nif ((Test-Path -LiteralPath variable:\LASTEXITCODE)) { exit `$LASTEXITCODE }`n")
            Invoke-TestProcess 'pwsh' @('-NoProfile', '-command', ". '$file'") $Directory @{ GITHUB_REF_TYPE = $RefType }
        }
    }

    It 'is one step, run by pwsh' {
        $step.Count | Should -Be 1
        $step[0]['shell'] | Should -BeExactly 'pwsh'
    }
    It 'builds <Case> as a release: <Release>' -ForEach @(
        @{ Case = 'the tag of a release'; RefType = 'tag'; Tag = @('metadata-v1.2.3'); Release = $true }
        @{ Case = 'a branch whose version has no tag yet'; RefType = 'branch'; Tag = @('metadata-v1.2.2', 'reports-v1.2.3'); Release = $true }
        @{ Case = 'a branch whose version is released'; RefType = 'branch'; Tag = @('metadata-v1.2.3'); Release = $false }
    ) {
        $dir = New-TestRepository "repo-$([guid]::NewGuid().ToString('N'))" $Tag
        $run = Invoke-TestStep $dir $RefType
        $run.Output.Trim() | Should -BeExactly "built 1.2.3, a release: $Release" -Because $run.Error
        $run.ExitCode | Should -Be 0
    }
    It 'fails, and builds nothing, where git cannot list the tags' {
        $dir = Join-Path $TestDrive 'no-repository'
        Write-TestText (Join-Path $dir 'metadata/VERSION') "1.2.3`n"
        Write-TestText (Join-Path $dir 'scripts/Build-NeoIPCMetadataDistribution.ps1') "'built'`n"
        $run = Invoke-TestStep $dir 'branch'
        $run.ExitCode | Should -Not -Be 0
        $run.Output | Should -Not -BeLike '*built*'
    }
}

Describe 'The build workflow gates the releases of the metadata and the reports on the reports'' R tests' {
    BeforeAll {
        Import-Module powershell-yaml -ErrorAction Stop
        $workflow = Get-Content -LiteralPath (Join-Path $repoRoot '.github/workflows/build.yml') -Raw | ConvertFrom-Yaml
    }

    It 'waits for the reports'' R tests before releasing' {
        $release = $workflow['jobs']['release-assets']
        @($release['needs']) | Should -Contain 'report-r-tests' -Because 'were the need lost, release-assets would ship a release without ever waiting for the R tests'
        [string]$release['if'] | Should -Match 'contains\(fromJSON\(''\["success","skipped"\]''\), needs\.report-r-tests\.result\)' -Because 'the clause must be the tolerance for exactly success and skipped: a mere mention of the result, or a comparison of another shape, would refuse every release that runs no R tests or let a red part pass'
    }

    It 'starts the reports'' R tests on every trigger the deciding job does not skip, and on the release tags of the metadata and the reports' {
        # The release gate reads a skipped job as passing, so what the condition
        # leaves out is released untested. That makes the exact text the contract.
        # !cancelled() stands first because GitHub runs an implicit success() before
        # every condition that holds no status function of its own: with the need on
        # the deciding job, that implicit check alone would skip the R tests whenever
        # the decision fails, which is the opposite of the rule that every doubt runs
        # the tests. The tag half holds the metadata and reports releases to the gate:
        # the decision answers 'true' on every trigger but a pull
        # request, and only its own explicit 'false' skips — so no metadata-v or
        # reports-v release goes out with the R tests silently off.
        [string]$workflow['jobs']['report-r-tests']['if'] |
            Should -BeExactly '!cancelled() && (github.ref_type != ''tag'' || startsWith(github.ref_name, ''metadata-v'') || startsWith(github.ref_name, ''reports-v'')) && (needs.reports-r-test-decision.result != ''success'' || needs.reports-r-test-decision.outputs.run != ''false'')' -Because 'the reports'' R tests test the reports, and the metadata whose names they read; only an explicit false from the decision may skip them, and never where the decision itself did not stand'
        [string]$workflow['jobs']['build-metadata']['if'] |
            Should -BeExactly 'github.ref_type != ''tag'' || startsWith(github.ref_name, ''metadata-v'')' -Because 'a narrower condition would release metadata without its tests'
    }

    It 'runs the reports'' R tests as four parts, none cancelled by another''s failure' {
        $job = $workflow['jobs']['report-r-tests']
        $job | Should -Not -BeNullOrEmpty -Because 'the job is the suite the release waits on; losing it must read as a failed assertion here, not as an error about indexing a missing key'
        @($job['strategy']['matrix']['part']) | Should -Be @('1/4', '2/4', '3/4', '4/4') -Because 'the four parts together are the whole suite the release waits on; a dropped part would let a release ship green on a quarter less suite'
        $job['strategy']['fail-fast'] | Should -BeExactly $false -Because 'one red part must not cancel the others and hide their failures behind the first, and GitHub cancels them where the line is missing'
    }

    It 'runs each job''s own part of the suite, and lets a red one count' {
        $job = $workflow['jobs']['report-r-tests']
        $step = @($job['steps'] | Where-Object { [string]$_['run'] -match 'run-report-tests\.R' })
        $step.Count | Should -Be 1 -Because 'the job runs its part once'
        [string]$step[0]['run'] | Should -BeExactly 'Rscript reports/tests/run-report-tests.R ${{ matrix.part }}' -Because 'a part written out would run one quarter of the suite four times, and anything after the command could swallow its exit code'
        $step[0]['env']['NOT_CRAN'] | Should -BeExactly 'true' -Because 'testthat skips a test whose package is missing without it, and a skipped test is green'
        foreach ($place in @($job) + @($job['steps'])) {
            $place.Contains('continue-on-error') | Should -BeFalse -Because 'the release and the branch protection would read a red part as passed'
        }
    }
}

Describe 'Build-NeoIPCMetadataDistribution.ps1 hands the decision to both packages' {
    It 'with -RequireCompleteTranslation <Required>' -ForEach @(@{ Required = $true }, @{ Required = $false }) {
        $dir = Join-Path $TestDrive "script-$Required"
        Write-TestText (Join-Path $dir 'scripts/Build-NeoIPCMetadataDistribution.ps1') (Get-Content -LiteralPath (Join-Path $repoRoot 'scripts/Build-NeoIPCMetadataDistribution.ps1') -Raw)
        Write-TestText (Join-Path $dir 'metadata/VERSION') "1.2.3`n"
        $module = Join-Path $dir 'scripts/modules/NeoIPC-Tools'
        Write-TestText (Join-Path $module 'NeoIPC-Tools.psd1') "@{ ModuleVersion = '1.0'; RootModule = 'NeoIPC-Tools.psm1'; FunctionsToExport = '*' }`n"
        Write-TestText (Join-Path $module 'NeoIPC-Tools.psm1') @'
function Update-NeoIPCGeneratedMetadataDirectory { [CmdletBinding(SupportsShouldProcess)] param($MetadataDirectory) }
function New-NeoIPCMetadataPackage {
    param($MetadataDirectory, $Manifest, [switch]$Compress, $OutputPath, [switch]$Play, $Password, [switch]$RequireCompleteTranslation)
    [System.IO.File]::WriteAllText($OutputPath, '{}')
    Write-Host "package play=$Play required=$RequireCompleteTranslation"
}
'@
        $switch = if ($Required) { @('-RequireCompleteTranslation') } else { @() }
        $run = Invoke-TestProcess 'pwsh' (@('-NoProfile', '-File', (Join-Path $dir 'scripts/Build-NeoIPCMetadataDistribution.ps1'), '-Version', '1.2.3', '-OutputDirectory', (Join-Path $dir 'out')) + $switch) $dir
        $run.ExitCode | Should -Be 0 -Because $run.Error
        @($run.Output -split "`r?`n" | Where-Object { $_ -clike 'package *' }) | Should -Be @("package play=False required=$Required", "package play=True required=$Required")
    }
}

Describe 'Pull requests that touch nothing the reports'' R tests read skip them' {
    BeforeAll {
        Import-Module powershell-yaml -ErrorAction Stop
        $workflow = Get-Content -LiteralPath (Join-Path $repoRoot '.github/workflows/build.yml') -Raw | ConvertFrom-Yaml
        $listFile = Join-Path $repoRoot '.github/reports-r-test-paths.txt'
        $decisionJob = $workflow['jobs']['reports-r-test-decision']
        $decisionSteps = @()
        if ($decisionJob) { $decisionSteps = @($decisionJob['steps'] | Where-Object { [string]$_['run'] -clike '*reports-r-test-paths.txt*' }) }

        function New-DecisionRepository([string]$Name, [string[]]$ListText, [string[]]$BaseFiles, [hashtable[]]$Commits) {
            # A repository whose main branch holds a base commit — the list file where one is
            # given, a README, and the base files — and whose change branch stands on it with
            # the commits given, each naming writes of 'path=content' and moves of 'old=new'.
            $dir = Join-Path $TestDrive $Name
            if ($null -ne $ListText) { Write-TestText (Join-Path $dir '.github/reports-r-test-paths.txt') (($ListText -join "`n") + "`n") }
            Write-TestText (Join-Path $dir 'README.md') "base`n"
            foreach ($item in $BaseFiles) {
                $path, $text = $item -split '=', 2
                Write-TestText (Join-Path $dir $path) $text
            }
            $identity = '-c', 'user.name=test', '-c', 'user.email=test@example.org', '-c', 'commit.gpgsign=false', '-c', 'tag.gpgsign=false'
            foreach ($command in @('init', '--quiet'), @('add', '--all'), ($identity + @('commit', '--quiet', '-m', 'test base'))) {
                $run = Invoke-TestProcess 'git' $command $dir
                if ($run.ExitCode -ne 0) { throw "git $command failed: $($run.Error)" }
            }
            $base = (Invoke-TestProcess 'git' @('rev-parse', 'HEAD') $dir).Output.Trim()
            if ((Invoke-TestProcess 'git' @('checkout', '-q', '-b', 'change') $dir).ExitCode -ne 0) { throw 'Could not start the change branch.' }
            foreach ($commit in $Commits) {
                foreach ($item in $commit.Write) {
                    $path, $text = $item -split '=', 2
                    Write-TestText (Join-Path $dir $path) $text
                }
                foreach ($item in $commit.Move) {
                    $from, $to = $item -split '>', 2
                    $parent = Split-Path -Parent (Join-Path $dir $to)
                    if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
                    $move = Invoke-TestProcess 'git' @('mv', $from, $to) $dir
                    if ($move.ExitCode -ne 0) { throw "git mv $item failed: $($move.Error)" }
                }
                foreach ($command in @('add', '--all'), ($identity + @('commit', '--quiet', '-m', $commit.Message))) {
                    $run = Invoke-TestProcess 'git' $command $dir
                    if ($run.ExitCode -ne 0) { throw "git $command failed: $($run.Error)" }
                }
            }
            $head = (Invoke-TestProcess 'git' @('rev-parse', 'HEAD') $dir).Output.Trim()
            @{ Dir = $dir; Base = $base; Head = $head }
        }

        function Invoke-DecisionStep([hashtable]$Repo, [string]$EventName) {
            # GitHub writes the step to a file between the same two lines the metadata step's
            # helper uses, and hands it the event's name, the output file, and the two SHAs of
            # the pull request the event names. The run's own paths and their umlauts are read
            # back from the output file, which needs no console encoding.
            if ($decisionSteps.Count -ne 1) { throw 'The build workflow holds no single step reading .github/reports-r-test-paths.txt, so there is no decision to run at all.' }
            $file = Join-Path $TestDrive ("decide-{0}.ps1" -f [guid]::NewGuid().ToString('N'))
            Write-TestText $file ("`$ErrorActionPreference = 'stop'`n" + [string]$decisionSteps[0]['run'] + "`nif ((Test-Path -LiteralPath variable:\LASTEXITCODE)) { exit `$LASTEXITCODE }`n")
            $outFile = Join-Path $TestDrive ("gho-{0}.txt" -f [guid]::NewGuid().ToString('N'))
            $proc = Invoke-TestProcess 'pwsh' @('-NoProfile', '-command', ". '$file'") $Repo.Dir @{
                GITHUB_EVENT_NAME = $EventName
                GITHUB_OUTPUT = $outFile
                BASE_SHA = $Repo.Base
                HEAD_SHA = $Repo.Head
            }
            $runValue = $null
            $pathsValue = @()
            if (Test-Path -LiteralPath $outFile) {
                $delim = $null
                foreach ($line in (Get-Content -LiteralPath $outFile)) {
                    if ($null -ne $delim) {
                        if ($line -ceq $delim) { $delim = $null } else { $pathsValue += $line }
                        continue
                    }
                    if ($line -cmatch '^run=(.*)$') { $runValue = $Matches[1] }
                    elseif ($line -cmatch '^paths<<(.+)$') { $delim = $Matches[1] }
                }
            }
            [pscustomobject]@{ ExitCode = $proc.ExitCode; Output = $proc.Output; Error = $proc.Error; Run = $runValue; Paths = @($pathsValue) }
        }
    }

    It 'has one deciding step, run by pwsh, that reads the one list' {
        $decisionJob | Should -Not -BeNullOrEmpty -Because 'a pull request that touches nothing the reports'' R tests read must meet a job that decides it; losing that job must read as a failed assertion here, not as skipped tests everywhere'
        $decisionSteps.Count | Should -Be 1 -Because 'the decision is one step, and it is the only reader of the list'
        $decisionSteps[0]['shell'] | Should -BeExactly 'pwsh' -Because 'this file runs the step as it stands, the way it runs the metadata release''s step, and that needs a shell it can start here too'
        $decisionJob['outputs']['run'] | Should -BeExactly '${{ steps.decide.outputs.run }}' -Because 'the skip answer the test job reads is the deciding step''s own output; a job-level copy of it would be a second answer to drift from the decision'
        $decisionJob['outputs']['paths'] | Should -BeExactly '${{ steps.decide.outputs.paths }}' -Because 'the list the test job hands its checkout comes from the deciding step itself, so that no job-level copy of it can drift from what the decision read'
        $decisionSteps[0]['env']['BASE_SHA'] | Should -BeExactly '${{ github.event.pull_request.base.sha }}' -Because 'the step compares the event''s own base commit of the pull request; another source would decide on commits the event does not name'
        $decisionSteps[0]['env']['HEAD_SHA'] | Should -BeExactly '${{ github.event.pull_request.head.sha }}' -Because 'the step compares the event''s own head commit of the pull request; another source would decide on commits the event does not name'
    }

    It 'lists paths that all exist' {
        (Test-Path -LiteralPath $listFile) | Should -BeTrue -Because 'the single list is what both the decision and the checkout read; without it every doubt runs the tests forever'
        $entries = @(Get-Content -LiteralPath $listFile | ForEach-Object { $_.Trim() } | Where-Object { $_ -and -not $_.StartsWith('#') })
        $entries.Count | Should -BeGreaterThan 0 -Because 'an empty list runs the tests on every pull request, which is the safe half but no list at all'
        $stepTexts = @(
            foreach ($job in @($decisionJob, $workflow['jobs']['report-r-tests'])) {
                foreach ($step in @($job['steps'])) {
                    [string]$step['run']
                    [string]$step['name']
                    ConvertTo-Json -Depth 100 -Compress $step['with']
                }
            }
        )
        foreach ($entry in $entries) {
            (Test-Path -LiteralPath (Join-Path $repoRoot $entry)) | Should -BeTrue -Because "the list names $entry, which no path of the repository answers; a mistyped entry is a path no pull request could ever run the tests with"
            $copies = @(foreach ($text in $stepTexts) {
                foreach ($line in ($text -split '\r?\n')) {
                    $item = $line.Trim().TrimStart('-').Trim()
                    $item = $item.TrimStart('"', "'")
                    if ($item.StartsWith("/$entry", [StringComparison]::Ordinal)) { $line.Trim() }
                }
            })
            $copies | Should -BeNullOrEmpty -Because "the rooted pattern /$entry reaches the test job's checkout through the deciding job's outputs alone; a copy of the list written into either job would be a second list to drift, and the hands-the-checkout test pins only the wire between them"
        }
    }

    It 'hands the checkout its paths only from the deciding job' {
        $rJob = $workflow['jobs']['report-r-tests']
        $checkout = @($rJob['steps'] | Where-Object { [string]$_['uses'] -clike 'actions/checkout*' })
        $checkout.Count | Should -Be 1 -Because 'the job checks out once, and the check is of that one checkout'
        [string]$checkout[0]['with']['sparse-checkout'] | Should -BeExactly '${{ needs.reports-r-test-decision.outputs.paths }}' -Because 'the checkout must take the very list the decision read, so that no second copy of it stands anywhere to drift; the decision answers it with the repository root anchored in front of every entry'
        $checkout[0]['with']['sparse-checkout-cone-mode'] | Should -BeExactly $false -Because 'single files stand in the list, and cone mode will not take them'
    }

    It 'skips on a pull request alone' {
        $text = [string]$decisionSteps[0]['run']
        ($text | Select-String -Pattern 'GITHUB_EVENT_NAME' -AllMatches).Matches.Count | Should -Be 1 -Because 'one event test is what leaves every other trigger running everything'
        $text | Should -Match '\$env:GITHUB_EVENT_NAME -ceq ''pull_request''' -Because 'a push to main, a tag, and a hand-started run go on running everything; only the pull request is decided'
    }

    It 'waits on the deciding job' {
        @($workflow['jobs']['report-r-tests']['needs']) | Should -Contain 'reports-r-test-decision' -Because 'the job needs the decision to have spoken, and its condition reads the answer the need brings'
    }

    It 'holds no if on a step of the reports'' R test job' {
        # A step condition decides beside the job condition: the job can run
        # while one step silently skips what the job was run to see.
        $skipping = @($workflow['jobs']['report-r-tests']['steps'] | Where-Object { $_.ContainsKey('if') })
        $skipping.Count | Should -Be 0 -Because 'an if on a step of this job decides beside the job''s own condition, and can drop the checkout or the R step in silence over exactly the red the release gates above were guarded against'
    }

    It 'decides <Name>' -ForEach @(
        @{ Name = 'a pull request that changes only paths outside the list skips them'; Event = 'pull_request'
           ListText = @('reports/', ('docs/Pr{0}fung.md' -f [char]0xFC), 'glossary.yaml', '.github/reports-r-test-paths.txt')
           Commits = @(@{ Message = 'only notes'; Write = @('notes/x.txt=x') })
           WantRun = 'false' }
        @{ Name = 'a pull request that changes a listed path runs them'; Event = 'pull_request'
           ListText = @('reports/', ('docs/Pr{0}fung.md' -f [char]0xFC), 'glossary.yaml', '.github/reports-r-test-paths.txt')
           Commits = @(@{ Message = 'a test joins the suite'; Write = @('reports/test-new.R=x') })
           WantRun = 'true' }
        @{ Name = 'the last push outside the list cannot skip what the first push put in it'; Event = 'pull_request'
           ListText = @('reports/', ('docs/Pr{0}fung.md' -f [char]0xFC), 'glossary.yaml', '.github/reports-r-test-paths.txt')
           Commits = @(@{ Message = 'first touches a listed path'; Write = @('reports/tool.R=x') },
                       @{ Message = 'then only notes'; Write = @('notes/x.txt=x') })
           WantRun = 'true' }
        @{ Name = 'a move of a listed file out of the list still runs them'; Event = 'pull_request'
           ListText = @('reports/', ('docs/Pr{0}fung.md' -f [char]0xFC), 'glossary.yaml', '.github/reports-r-test-paths.txt')
           BaseFiles = @('reports/x.R=old')
           Commits = @(@{ Message = 'moved out'; Move = @('reports/x.R>other/x.R') })
           WantRun = 'true' }
        @{ Name = 'a listed path with an umlaut is matched, not quoted away'; Event = 'pull_request'
           ListText = @('reports/', ('docs/Pr{0}fung.md' -f [char]0xFC), 'glossary.yaml', '.github/reports-r-test-paths.txt')
           Commits = @(@{ Message = 'umlaut listed'; Write = @(('docs/Pr{0}fung.md' -f [char]0xFC) + '=x') })
           WantRun = 'true' }
        @{ Name = 'a change outside the list with an umlaut skips them'; Event = 'pull_request'
           ListText = @('reports/', ('docs/Pr{0}fung.md' -f [char]0xFC), 'glossary.yaml', '.github/reports-r-test-paths.txt')
           Commits = @(@{ Message = 'umlaut outside'; Write = @(('notes/Pr{0}fung.md' -f [char]0xFC) + '=x') })
           WantRun = 'false' }
        @{ Name = 'a push runs everything the checkout holds, list and all'; Event = 'push'
           ListText = @('reports/', ('docs/Pr{0}fung.md' -f [char]0xFC), 'glossary.yaml', '.github/reports-r-test-paths.txt')
           Commits = @(@{ Message = 'only notes'; Write = @('notes/x.txt=x') })
           WantRun = 'true' }
        @{ Name = 'a hand-started run runs everything'; Event = 'workflow_dispatch'
           ListText = @('reports/', ('docs/Pr{0}fung.md' -f [char]0xFC), 'glossary.yaml', '.github/reports-r-test-paths.txt')
           Commits = @(@{ Message = 'only notes'; Write = @('notes/x.txt=x') })
           WantRun = 'true' }
        @{ Name = 'a list of nothing but a comment runs the tests and checks out everything'; Event = 'pull_request'
           ListText = @('# only a comment stands here')
           Commits = @(@{ Message = 'only notes'; Write = @('notes/x.txt=x') })
           WantRun = 'true' }
        @{ Name = 'a list that is not there at all runs the tests and checks out everything'; Event = 'pull_request'
           ListText = $null
           Commits = @(@{ Message = 'only notes'; Write = @('notes/x.txt=x') })
           WantRun = 'true' }
        @{ Name = 'what git cannot answer runs the tests and checks out everything'; Event = 'pull_request'
           ListText = @('reports/', ('docs/Pr{0}fung.md' -f [char]0xFC), 'glossary.yaml', '.github/reports-r-test-paths.txt')
           Commits = @(@{ Message = 'only notes'; Write = @('notes/x.txt=x') })
           WantRun = 'true'; Doubt = $true }
    ) {
        # Every trigger hands the test job the rooted list: the entries as the
        # list file holds them, each with the repository root anchored in
        # front. A list that is not there, or one emptied by its own comment,
        # hands nothing down — the answer that leaves the checkout whole.
        $WantPaths = @()
        if ($null -ne $ListText) {
            $WantPaths = @($ListText | ForEach-Object { $_.Trim() } | Where-Object { $_ -and -not $_.StartsWith('#') } | ForEach-Object { "/$_" })
        }
        $repo = New-DecisionRepository ("skip-{0}" -f [guid]::NewGuid().ToString('N')) $ListText $BaseFiles $Commits
        if ($Doubt) {
            $WantPaths = @()
            $repo = @{ Dir = $repo.Dir; Base = 'no-such-object-a'; Head = 'no-such-object-b' }
        }
        $d = Invoke-DecisionStep $repo $Event
        $d.ExitCode | Should -Be 0 -Because "the decision must answer even where it cannot tell, not fall over; its error: $($d.Error) / its output: $($d.Output)"
        $d.Run | Should -BeExactly $WantRun -Because "of $($d.Output)$($d.Error)"
        @($d.Paths) | Should -Be $WantPaths -Because 'on every trigger the test job hears the very list the decision read, rooted with a leading slash on each line; the step that narrows its checkout has nothing else to go by'
    }
}
