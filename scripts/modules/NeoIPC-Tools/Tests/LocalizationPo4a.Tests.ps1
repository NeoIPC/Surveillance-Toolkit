#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Pester gate on how Invoke-Localization.ps1 calls po4a: every localized file is written on every run.

.DESCRIPTION
    Left to itself, po4a writes a localized file only when a source, the catalogue, or the configuration is
    NEWER than it, compared in whole seconds, and names the files it skips only under --verbose. After a
    checkout or a copy they all carry one second, so a changed translation stays out of its file while the
    run reports success. The script therefore passes po4a's --force, which has nothing to do with the
    script's own -Force (po4a's --keep 0).

    The first block asserts the arguments and needs no po4a. The second, tagged po4a, runs po4a over a small
    project whose files carry one second, and needs what po4a needs: Perl with its modules, and gettext, on
    Windows inside WSL. Its tests of the caller's environment prove on Linux alone: on Windows po4a runs
    inside WSL, where the run touches no variable of this process, so there they pass without proving.
    The third, tagged alike, runs the reports' own entries for the files that hold their titles.

    The functions are extracted from the script by syntax tree rather than copied here, so what runs is the
    code that ships. Dot-sourcing is not available: the script executes on load.
#>

BeforeAll {
    # The names that the extracted functions read from the script's scope.
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..')).Path
    $script:po4aSubmodule = Join-Path $repoRoot 'tools' 'po4a'
    $script:Force = $false
    $script:DryRun = $false

    # The extracted Invoke-Po4a needs Use-ScopedEnvironment from NeoIPC-Tools on the branch that is
    # not Windows, where po4a runs as a child of this process.
    Import-Module -Name (Join-Path $repoRoot 'scripts' 'modules' 'NeoIPC-Tools') -Force -Verbose:$false

    $scriptPath = Join-Path $repoRoot 'scripts' 'Invoke-Localization.ps1'
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($scriptPath, [ref]$null, [ref]$null)
    foreach ($name in 'Test-Po4aSubmodule', 'Invoke-Po4a') {
        $definition = $ast.FindAll({ param($node)
            $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
            $node.Name -eq $name }, $true) | Select-Object -First 1
        if (-not $definition) { throw "$name is not defined in $scriptPath, so this gate is inspecting nothing." }
        . ([scriptblock]::Create($definition.Extent.Text))
    }
}

Describe 'The arguments of po4a' {
    BeforeAll {
        # The echo of a dry run is the command that a real run executes.
        function script:Get-Po4aCommand([switch]$KeepAll, [switch]$NoUpdate) {
            $script:DryRun = $true
            $script:Force = [bool]$KeepAll
            try { Invoke-Po4a -ConfigPath 'po/reports.po4a.cfg' -NoUpdate:$NoUpdate 6>&1 | Out-String }
            finally { $script:DryRun = $false; $script:Force = $false }
        }
    }

    It 'has po4a write every localized file, whether or not the run updates the catalogues' {
        Get-Po4aCommand | Should -MatchExactly ' --force\b'
        Get-Po4aCommand -NoUpdate | Should -MatchExactly ' --force\b'
    }

    It 'leaves the threshold to the configuration unless the run asks for incomplete translations' {
        Get-Po4aCommand | Should -Not -Match '--keep'
        Get-Po4aCommand -KeepAll | Should -MatchExactly ' --keep 0\b'
    }

    It 'has po4a leave the catalogues alone only where the run renders' {
        Get-Po4aCommand | Should -Not -Match '--no-update'
        Get-Po4aCommand -NoUpdate | Should -MatchExactly ' --no-update\b'
    }
}

Describe 'A localized file that is no older than its catalogue' -Tag 'po4a' {
    BeforeAll {
        # Inside the repository, in a directory git ignores: po4a runs from the repository's root and reads the
        # paths of a configuration from there.
        $script:project = "artifacts/po4a-test-$([guid]::NewGuid().ToString('N'))"
        $script:projectPath = Join-Path $repoRoot $project
        New-Item -ItemType Directory -Path $projectPath | Out-Null
        $script:noon = [datetime]::new(2026, 1, 1, 12, 0, 0, [System.DateTimeKind]::Utc)

        function script:Set-ProjectFile([string]$Name, [string]$Text) {
            [System.IO.File]::WriteAllText((Join-Path $projectPath $Name), $Text.ReplaceLineEndings("`n"),
                                           [System.Text.UTF8Encoding]::new($false))
        }
        function script:Read-ProjectFile([string]$Name) {
            [System.IO.File]::ReadAllText((Join-Path $projectPath $Name))
        }

        Set-ProjectFile 'words.txt' "The infant is well.`n"
        Set-ProjectFile 'words.po4a.cfg' @"
[po4a_langs] de
[po4a_paths] $project/words.pot `$lang:$project/words.`$lang.po
[options] --master-charset UTF-8 --localized-charset UTF-8
[type: text] $project/words.txt `$lang:$project/words.`$lang.txt
"@
        # A caller may stand anywhere: the script has po4a run from the repository's root.
        Push-Location -LiteralPath $TestDrive
    }

    AfterAll {
        Pop-Location
        if (Test-Path -LiteralPath $projectPath) { Remove-Item -LiteralPath $projectPath -Recurse -Force }
    }

    BeforeEach {
        # A finished run, and then a translation that changes while every file keeps one second.
        Set-ProjectFile 'words.de.po' @'
msgid ""
msgstr ""
"Language: de\n"
"MIME-Version: 1.0\n"
"Content-Type: text/plain; charset=UTF-8\n"
"Content-Transfer-Encoding: 8bit\n"

msgid "The infant is well."
msgstr "Dem Kind geht es gut."
'@
        Invoke-Po4a -ConfigPath "$project/words.po4a.cfg" *> $null
        Read-ProjectFile 'words.de.txt' | Should -Match 'Dem Kind geht es gut\.'
        Set-ProjectFile 'words.de.po' ((Read-ProjectFile 'words.de.po') -creplace 'Dem Kind geht es gut', 'Das Kind ist wohlauf')
        foreach ($file in Get-ChildItem -LiteralPath $projectPath -File) { $file.LastWriteTimeUtc = $noon }
    }

    It 'takes the changed translation in when the run <Run>' -ForEach @(
        @{ Run = 'renders'; NoUpdate = $true }
        @{ Run = 'updates the catalogues'; NoUpdate = $false }
    ) {
        Invoke-Po4a -ConfigPath "$project/words.po4a.cfg" -NoUpdate:$NoUpdate *> $null
        Read-ProjectFile 'words.de.txt' | Should -Match 'Das Kind ist wohlauf\.'
    }

    It 'takes the changed translation in when the localized file is the newer one' {
        (Get-Item -LiteralPath (Join-Path $projectPath 'words.de.txt')).LastWriteTimeUtc = $noon.AddHours(1)
        Invoke-Po4a -ConfigPath "$project/words.po4a.cfg" -NoUpdate *> $null
        Read-ProjectFile 'words.de.txt' | Should -Match 'Das Kind ist wohlauf\.'
    }

    It 'leaves the environment of its caller as it found it when the run <Outcome>' -ForEach @(
        @{ Outcome = 'succeeds'; Config = 'words.po4a.cfg'; Fails = $false }
        @{ Outcome = 'fails'; Config = 'absent.po4a.cfg'; Fails = $true }
    ) {
        function Get-Environment {
            $all = [Environment]::GetEnvironmentVariables()
            @($all.Keys | Sort-Object -CaseSensitive | ForEach-Object { "$_=$($all[$_])" })
        }
        $priorPerlLib = [Environment]::GetEnvironmentVariable('PERLLIB')
        $priorPerlUnicode = [Environment]::GetEnvironmentVariable('PERL_UNICODE')
        try {
            # The caller carries a PERLLIB of its own, and no PERL_UNICODE: an absent variable must
            # be absent again after the run, where present-and-empty is what a restore with $null leaves.
            [Environment]::SetEnvironmentVariable('PERLLIB', 'the-callers-own')
            [Environment]::SetEnvironmentVariable('PERL_UNICODE', [NullString]::Value)
            $before = Get-Environment
            $failure = $null
            try { Invoke-Po4a -ConfigPath "$project/$Config" *> $null } catch { $failure = $_ }
            [bool]$failure | Should -Be $Fails
            # Only the names of the differing variables reach the failure text: the values can hold
            # what a caller carried, and the log of a public build is not where to print them. The
            # empty list is joined before the assertion, whose parameter set an empty pipeline binds not.
            $differing = @(Compare-Object -CaseSensitive $before (Get-Environment) |
                ForEach-Object { ($_.InputObject -split '=', 2)[0] } | Sort-Object -Unique -CaseSensitive)
            ($differing -join ' ;; ') | Should -Be '' -Because 'every environment variable must stand after the run as before it, by name and value (=> gained or changed, <= lost or of an older value)'
        } finally {
            foreach ($prior in @(@('PERLLIB', $priorPerlLib), @('PERL_UNICODE', $priorPerlUnicode))) {
                [Environment]::SetEnvironmentVariable($prior[0], ($null -eq $prior[1] ? [NullString]::Value : $prior[1]))
            }
        }
    }
}

Describe 'The profile that holds the title of a report' -Tag 'po4a' {
    # Quarto passes over a profile that has no file without a word, and the title stands there alone, so the report
    # prints without one. Each entry runs as the configuration of the reports has it, over a catalogue that holds
    # one translation, and not the title's. The Reference Report's builder takes the English title where the
    # profile is missing, which ReferenceReportBuilder.Tests.ps1 holds it to.
    BeforeAll {
        Import-Module powershell-yaml -ErrorAction Stop
        $script:titleProject = "artifacts/po4a-test-$([guid]::NewGuid().ToString('N'))"
        $script:titleProjectPath = Join-Path $repoRoot $titleProject
        $script:reportsConfig = [System.IO.File]::ReadAllLines((Join-Path $repoRoot 'po' 'reports.po4a.cfg'))

        function script:Write-TitleProjectFile([string]$Name, [string]$Text) {
            [System.IO.File]::WriteAllText((Join-Path $titleProjectPath $Name), $Text.ReplaceLineEndings("`n"),
                                           [System.Text.UTF8Encoding]::new($false))
        }
    }

    AfterAll {
        if (Test-Path -LiteralPath $titleProjectPath) { Remove-Item -LiteralPath $titleProjectPath -Recurse -Force }
    }

    It 'is written however little of it is translated, with the English title: <Report>' -ForEach @(
        @{ Report = 'Partner-Report'; Translated = 'NeoIPC Surveillance team' }
        @{ Report = 'Partner-Certificate'; Translated = 'NeoIPC Surveillance team' }
        @{ Report = 'Validation-Report'; Translated = 'The NeoIPC Surveillance team' }
        @{ Report = 'Patient-Data-Report'; Translated = 'NeoIPC Surveillance — GDPR Art. 15(3) Data Export' }
    ) {
        $entry = @($reportsConfig -cmatch "^\[type: yaml\] reports/$Report/_quarto-en\.yml ")
        $entry.Count | Should -Be 1 -Because 'the configuration names the profile of each report once'

        New-Item -ItemType Directory -Path (Join-Path $titleProjectPath $Report) -Force | Out-Null
        $source = [System.IO.File]::ReadAllText((Join-Path $repoRoot 'reports' $Report '_quarto-en.yml'))
        Write-TitleProjectFile "$Report/_quarto-en.yml" $source
        Write-TitleProjectFile "$Report.po4a.cfg" (@(
            '[po4a_langs] de'
            "[po4a_paths] $titleProject/$Report/titles.pot `$lang:$titleProject/$Report/titles.`$lang.po"
            $reportsConfig -cmatch '^\[options\] '
            $entry[0].Replace('reports/', "$titleProject/")
            '') -join "`n")
        Write-TitleProjectFile "$Report/titles.de.po" @"
msgid ""
msgstr ""
"Language: de\n"
"MIME-Version: 1.0\n"
"Content-Type: text/plain; charset=UTF-8\n"
"Content-Transfer-Encoding: 8bit\n"

msgid "$Translated"
msgstr "übersetzt"
"@
        Invoke-Po4a -ConfigPath "$titleProject/$Report.po4a.cfg" *> $null

        $profilePath = Join-Path $titleProjectPath $Report '_quarto-de.yml'
        Test-Path -LiteralPath $profilePath | Should -BeTrue -Because 'without it the report prints no title'
        $written = [System.IO.File]::ReadAllText($profilePath)
        $written | Should -Match 'übersetzt' -Because 'the one translation must have reached the file'
        ($written | ConvertFrom-Yaml).title | Should -BeExactly ($source | ConvertFrom-Yaml).title
    }
}
