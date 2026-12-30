#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Pester v6 tests for the step of the build workflow that guards the catalogues Weblate owns.
.DESCRIPTION
    The repository owns the .pot templates and Weblate owns the .po translations; which catalogue
    families are Weblate-owned stands in po/weblate-owned.txt, the one list both this gate and
    scripts/Test-PoPlaceholders.ps1 read, so the two cannot name different owners. The step's own
    text is taken from .github/workflows/build.yml, its GitHub expressions replaced as Actions
    replaces them, and run against a repository made for the test under the same command Actions
    uses. A change to an owned catalogue by a hand committer is refused; the same change committed
    under Weblate's identity passes, as does any change to a catalogue the list does not name. A
    list that is missing, names no catalogue, or holds a line that is no name ends the step with an
    error, since a gate that could not read its own list vouches for nothing.

    Run: Invoke-Pester ./scripts/modules/NeoIPC-Tools/Tests/CatalogueOwnership.Tests.ps1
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

    function Invoke-TestProcess([string]$FileName, [string[]]$Argument, [string]$WorkingDirectory) {
        # A program in a directory, without the GIT_ variables that a git hook exports and that
        # would point git at the repository the hook runs for.
        $start = [System.Diagnostics.ProcessStartInfo]::new($FileName)
        $start.WorkingDirectory = $WorkingDirectory
        $start.RedirectStandardOutput = $true
        $start.RedirectStandardError = $true
        foreach ($a in $Argument) { $start.ArgumentList.Add($a) }
        foreach ($name in @($start.Environment.Keys | Where-Object { $_ -clike 'GIT_*' })) { [void]$start.Environment.Remove($name) }
        $process = [System.Diagnostics.Process]::Start($start)
        $errorText = $process.StandardError.ReadToEndAsync()
        $output = $process.StandardOutput.ReadToEnd()
        $process.WaitForExit()
        [pscustomobject]@{ ExitCode = $process.ExitCode; Output = $output; Error = $errorText.Result }
    }

    function Get-TestBash {
        # Actions runs a bash step with the runner's bash. On Windows the bash on PATH may be the
        # one from WSL, which cannot see the test repository on this drive, so Git's own bash
        # answers here. Git names the folder <root>/<system>/libexec/git-core, whichever of its
        # git.exe files stands on PATH, so the root is three folders up from there.
        if ($IsWindows) {
            Join-Path (Resolve-Path (Join-Path (git --exec-path) '../../..')).Path 'bin/bash.exe'
        } else { 'bash' }
    }
}

Describe 'The build workflow''s step that guards the Weblate-owned catalogues' {
    BeforeAll {
        Import-Module powershell-yaml -ErrorAction Stop
        $workflow = Get-Content -LiteralPath (Join-Path $repoRoot '.github/workflows/build.yml') -Raw | ConvertFrom-Yaml
        $step = @($workflow['jobs']['catalogue-ownership']['steps'] | Where-Object { [string]$_['run'] -clike '*weblate-owned.txt*' })
        $ownedList = "reports`ndocumentation`ninfectious_agents`nmetadata`nglossary`n"

        function New-OwnershipRepository([string]$Name, [object]$List) {
            # A repository on main holding one .pot and one .de.po for each of the six catalogues,
            # its origin/main ref at that commit as actions/checkout with full depth leaves it, and
            # the list file as the case gives it; -List $null leaves the list file out entirely.
            # The type is [object] on purpose: a [string] parameter turns $null into an empty
            # string, and the missing-list case would then commit an empty list file, which the
            # step refuses with a different message than a missing file gives.
            $dir = Join-Path $TestDrive $Name
            foreach ($family in @('reports', 'documentation', 'infectious_agents', 'metadata', 'glossary', 'antibiotics')) {
                Write-TestText (Join-Path $dir "po/$family.pot") "msgid `"`"`nmsgstr `"`"`n"
                Write-TestText (Join-Path $dir "po/$family.de.po") "msgid `"`"`nmsgstr `"`"`n"
            }
            if ($null -ne $List) { Write-TestText (Join-Path $dir 'po/weblate-owned.txt') $List }
            $identity = @('-c', 'user.name=test', '-c', 'user.email=test@example.org', '-c', 'commit.gpgsign=false')
            foreach ($command in @(@('init', '--quiet'), @('symbolic-ref', 'HEAD', 'refs/heads/main'), @('add', '--all'), ($identity + @('commit', '--quiet', '-m', 'test')))) {
                $run = Invoke-TestProcess 'git' $command $dir
                if ($run.ExitCode -ne 0) { throw "git $command failed: $($run.Error)" }
            }
            $commit = (Invoke-TestProcess 'git' @('rev-parse', 'HEAD') $dir).Output.Trim()
            if ((Invoke-TestProcess 'git' @('update-ref', 'refs/remotes/origin/main', $commit) $dir).ExitCode -ne 0) { throw 'Setting origin/main failed.' }
            $dir
        }
        function Set-HeadCommit([string]$Directory, [string]$File, [string]$CommitterEmail) {
            # One commit ahead of origin/main, changing one catalogue under the committer the case
            # gives; its sha is what the workflow names for the pull request's head.
            $path = Join-Path $Directory $File
            Write-TestText $path ((Get-Content -LiteralPath $path -Raw) + "msgid `"change`"`nmsgstr `"Aenderung`"`n")
            $identity = @('-c', 'user.name=test', '-c', "user.email=$CommitterEmail", '-c', 'commit.gpgsign=false')
            foreach ($command in @(@('add', $File), ($identity + @('commit', '--quiet', '-m', 'change')))) {
                $run = Invoke-TestProcess 'git' $command $Directory
                if ($run.ExitCode -ne 0) { throw "git $command failed: $($run.Error)" }
            }
            (Invoke-TestProcess 'git' @('rev-parse', 'HEAD') $Directory).Output.Trim()
        }
        function Invoke-OwnershipStep([string]$Directory, [string]$HeadSha) {
            # Actions writes the step between its own lines and runs it with bash -e -o pipefail.
            $text = $step[0]['run'].Replace('${{ github.base_ref }}', 'main').Replace('${{ github.event.pull_request.head.sha }}', $HeadSha)
            $file = Join-Path $TestDrive "step-$([guid]::NewGuid().ToString('N')).sh"
            Write-TestText $file $text
            Invoke-TestProcess (Get-TestBash) @('--noprofile', '--norc', '-eo', 'pipefail', $file) $Directory
        }
    }

    It 'is one step, run by bash' {
        $step.Count | Should -Be 1
        $step[0]['shell'] | Should -BeExactly 'bash'
    }

    It 'refuses a hand-written change to <Family>, which the list names' -ForEach @(
        @{ Family = 'reports' }
        @{ Family = 'documentation' }
        @{ Family = 'infectious_agents' }
        @{ Family = 'metadata' }
        @{ Family = 'glossary' }
    ) {
        $dir = New-OwnershipRepository "hand-$Family" $ownedList
        $head = Set-HeadCommit $dir "po/$Family.de.po" 'someone@example.org'
        $run = Invoke-OwnershipStep $dir $head
        $run.ExitCode | Should -Be 1
        $run.Output | Should -BeLike "*::error file=po/$Family.de.po::*"
    }

    It 'lets the same change through when its commit is Weblate''s, whoever wrote the translation' {
        $dir = New-OwnershipRepository 'weblate-commit' $ownedList
        $head = Set-HeadCommit $dir 'po/reports.de.po' 'hosted@weblate.org'
        $run = Invoke-OwnershipStep $dir $head
        $run.ExitCode | Should -Be 0 -Because $run.Error
        $run.Output | Should -BeLike '*No Weblate-owned catalogue was modified outside Weblate.*'
    }

    It 'lets a hand-written change to antibiotics through, which the list does not name' {
        $dir = New-OwnershipRepository 'antibiotics-hand' $ownedList
        $head = Set-HeadCommit $dir 'po/antibiotics.de.po' 'someone@example.org'
        $run = Invoke-OwnershipStep $dir $head
        $run.ExitCode | Should -Be 0 -Because $run.Error
    }

    It 'refuses a pull request while the list is missing, since the gate cannot tell owned from repository-owned then' {
        $dir = New-OwnershipRepository 'list-missing' $null
        $head = Set-HeadCommit $dir 'po/reports.de.po' 'hosted@weblate.org'
        $run = Invoke-OwnershipStep $dir $head
        $run.ExitCode | Should -Be 1
        $run.Output | Should -BeLike '*weblate-owned.txt is missing*'
    }

    It 'refuses a list that names no catalogue' {
        $dir = New-OwnershipRepository 'list-nameless' "# only a comment here`n"
        $head = Set-HeadCommit $dir 'po/reports.de.po' 'hosted@weblate.org'
        $run = Invoke-OwnershipStep $dir $head
        $run.ExitCode | Should -Be 1
        $run.Output | Should -BeLike '*lists no catalogue*'
    }

    It 'refuses a line that is no name, so nothing read from the list can carry a pattern of its own' {
        $dir = New-OwnershipRepository 'list-bad-line' "reports`nBad Name`n"
        $head = Set-HeadCommit $dir 'po/reports.de.po' 'hosted@weblate.org'
        $run = Invoke-OwnershipStep $dir $head
        $run.ExitCode | Should -Be 1
        $run.Output | Should -BeLike '*is no name*'
        $run.Output | Should -BeLike '*Bad Name*'
    }
}

# Loaded here, at the file's top level, so it stands loaded when InModuleScope names it: Pester
# fails the file's discovery with "No modules named 'NeoIPC-Tools' are currently loaded" otherwise.
Import-Module (Join-Path $PSScriptRoot '..') -Force

InModuleScope 'NeoIPC-Tools' {
    Describe 'The module''s list of the same catalogues agrees with the shared list file' {
        # PoHeader.ps1 keeps $NeoIPCWeblateOwnedCatalogue because PowerShell callers of the header
        # contract need it, and its comment says it and po/weblate-owned.txt name the same families;
        # this test is what makes nobody have to remember that agreement.
        BeforeAll {
            $script:ownedListPath = Join-Path (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..')).Path 'po/weblate-owned.txt'
        }

        It 'names exactly the families the shared list names' {
            $names = @(Get-Content -LiteralPath $script:ownedListPath | Where-Object { $_ -and -not $_.StartsWith('#') })
            $names | Should -Not -BeNullOrEmpty
            @($script:NeoIPCWeblateOwnedCatalogue | Sort-Object) |
                Should -BeExactly (@($names | Sort-Object)) -Because 'the module and the shared list must name the same owners'
        }
    }
}
