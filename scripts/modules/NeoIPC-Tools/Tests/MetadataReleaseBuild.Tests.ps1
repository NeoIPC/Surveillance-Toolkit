#Requires -Version 7.6

<#
.SYNOPSIS
    Pester v6 tests for what makes a build of the metadata packages a release: the step of the build workflow that
    decides it, and the build script that hands the decision to both packages.
.DESCRIPTION
    A release refuses a language that is not finished, any other build warns of it. Were either link lost, every build
    would pass, a release with an unfinished language among them, so both are run here as they stand: the step's own
    text, taken from .github/workflows/build.yml and run the way GitHub runs a pwsh step, against a repository made for
    the test and a build script that only notes what it is given; and the build script itself, beside a module that only
    notes how it is called. Each runs in a process of its own, since the build script imports its module by name.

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
