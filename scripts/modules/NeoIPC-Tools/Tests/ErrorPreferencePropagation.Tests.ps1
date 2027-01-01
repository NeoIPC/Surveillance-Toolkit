#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Pester tests that a module cmdlet stops its caller when its own work fails, under a caller who asked
    to be silenced.

.DESCRIPTION
    A cmdlet that neither sets $ErrorActionPreference nor wraps its work stops only itself on a bare throw:
    a caller running with $ErrorActionPreference = 'SilentlyContinue' sees the cmdlet return and carries on
    as if the work had succeeded. Each test runs a cmdlet in a child process at global scope, where only
    the global preference reaches the module, with a failing input and a preference of SilentlyContinue,
    and writes a marker file after the call. The marker stands for the caller continuing; none of these
    failures may write it, and the child must exit non-zero.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/ErrorPreferencePropagation.Tests.ps1
#>

BeforeAll {
    $script:moduleRoot = (Join-Path $PSScriptRoot '..')

    # Runs one case in a child pwsh at global scope, where the child's own $ErrorActionPreference reaches
    # the module, as it does for a script that calls the module. The scratch directory and the case travel
    # as arguments; the child writes the marker only if the cmdlet's failure did not stop it. The 'csv' case
    # separates the process's working directory from PowerShell's location, like every session that changed
    # directory, so a relative write that was never resolved lands in 'elsewhere' instead of 'here'.
    function Invoke-SilencedCall {
        param([string]$Case, [string]$Scratch)
        $runner = Join-Path $Scratch 'runner.ps1'
        $body = @(
            '#Requires -Version 7.6',
            'param([string]$ModuleRoot, [string]$Case, [string]$Scratch)',
            'Import-Module -Name $ModuleRoot',
            "`$ErrorActionPreference = 'SilentlyContinue'",
            'switch ($Case) {',
            "    'convert' { ConvertFrom-NeoIPCMetadataJson -Path (Join-Path `$Scratch 'pkg.json') -OutputDirectory (Join-Path `$Scratch 'out') }",
            "    'translation' { Export-NeoIPCMetadataTranslation -Path (Join-Path `$Scratch 'missing-package.json') -PoDirectory (Join-Path `$Scratch 'po') }",
            "    'verify' { `$null = Test-NeoIPCMetadataImport -Path (Join-Path `$Scratch 'pkg.json') -Auth @{} -Hostname 'example.invalid' }",
            "    'served' { `$null = Test-NeoIPCProgramRuleActionServed -Path (Join-Path `$Scratch 'pkg.json') -Auth @{} -Hostname 'example.invalid' }",
            "    'antibiotic' { `$po = Join-Path `$Scratch 'apo'; New-Item -ItemType Directory -Force -Path (Join-Path `$po 'antibiotics.pot') | Out-Null; `$md = [System.IO.Path]::GetFullPath((Join-Path `$ModuleRoot '../../../metadata/common/antibiotics')); `$null = Export-NeoIPCAntibioticTranslation -SubstancePath (Join-Path `$md 'NeoIPC-Antibiotics.csv') -GroupPath (Join-Path `$md 'NeoIPC-Antibiotic-Groups.csv') -AwareGroupPath (Join-Path `$md 'NeoIPC-Antibiotic-AWaRe-Groups.csv') -ListElementsPath (Join-Path `$md 'ListElements.csv') -PoDirectory `$po }",
            "    'csv' { `[System.Environment]::CurrentDirectory = (Join-Path `$Scratch 'elsewhere'); Push-Location (Join-Path `$Scratch 'here'); & (Get-Module NeoIPC-Tools) { Write-NeoIPCMetadataCsv -Path 'rel.csv' -Columns @('id') -Rows @([ordered]@{ id = 'a' }) }; Pop-Location }",
            "    'playcsv' { New-Item -ItemType Directory -Force -Path (Join-Path `$Scratch 'outcsv/trackedEntities.csv') | Out-Null; `$null = Export-NeoIPCPlayDataCsv -InputPath (Join-Path `$Scratch 'payload.json') -OutputDirectory (Join-Path `$Scratch 'outcsv') -Auth @{} -Hostname 'example.invalid' }",
            '}',
            "Set-Content -LiteralPath (Join-Path `$Scratch 'marker.txt') -Value 'continued'"
        ) -join "`n"
        [System.IO.File]::WriteAllText($runner, $body + "`n", [System.Text.UTF8Encoding]::new($false))
        $output = & pwsh -NoProfile -NonInteractive -File $runner -ModuleRoot $script:moduleRoot -Case $Case -Scratch $Scratch 2>&1
        [pscustomobject]@{ ExitCode = $LASTEXITCODE; Output = @($output | ForEach-Object { "$_" }) }
    }
}

Describe 'A module cmdlet that fails stops even a SilentlyContinue caller' {

    BeforeEach {
        $script:scratch = Join-Path $TestDrive ([System.Guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $script:scratch | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $script:scratch 'pkg.json'), '{ not json', [System.Text.UTF8Encoding]::new($false))
        [System.IO.File]::WriteAllText((Join-Path $script:scratch 'payload.json'), '{}', [System.Text.UTF8Encoding]::new($false))
        New-Item -ItemType Directory -Path (Join-Path $script:scratch 'here') | Out-Null
        New-Item -ItemType Directory -Path (Join-Path $script:scratch 'elsewhere') | Out-Null
    }

    It 'ConvertFrom-NeoIPCMetadataJson on a malformed package leaves the caller nothing to carry on with' {
        $result = Invoke-SilencedCall -Case 'convert' -Scratch $script:scratch

        (Join-Path $script:scratch 'marker.txt') | Should -Not -Exist -Because 'the caller must not run on past the failure'
        Join-Path $script:scratch 'out' | Should -Not -Exist
        $result.ExitCode | Should -Not -Be 0
    }

    It 'Export-NeoIPCMetadataTranslation on a package it cannot read writes no template' {
        $result = Invoke-SilencedCall -Case 'translation' -Scratch $script:scratch

        (Join-Path $script:scratch 'marker.txt') | Should -Not -Exist -Because 'the caller must not run on past the failure'
        (Join-Path $script:scratch 'po/metadata.pot') | Should -Not -Exist
        $result.ExitCode | Should -Not -Be 0
    }

    It 'Test-NeoIPCMetadataImport on a malformed package stops instead of reporting' {
        $result = Invoke-SilencedCall -Case 'verify' -Scratch $script:scratch

        (Join-Path $script:scratch 'marker.txt') | Should -Not -Exist -Because 'the caller must not run on past the failure'
        $result.ExitCode | Should -Not -Be 0
    }

    It 'Test-NeoIPCProgramRuleActionServed on a malformed package stops instead of reporting' {
        $result = Invoke-SilencedCall -Case 'served' -Scratch $script:scratch

        (Join-Path $script:scratch 'marker.txt') | Should -Not -Exist -Because 'the caller must not run on past the failure'
        $result.ExitCode | Should -Not -Be 0
    }

    It 'Export-NeoIPCAntibioticTranslation on a blocked catalogue write stops after the first file' {
        $result = Invoke-SilencedCall -Case 'antibiotic' -Scratch $script:scratch

        # 'apo/antibiotics.pot' exists as a directory, so the template's WriteAllText fails; the caller may
        # not run on past it, or the generator's next line would write the .po files of a catalogue whose
        # template was never produced.
        (Join-Path $script:scratch 'marker.txt') | Should -Not -Exist -Because 'the caller must not run on past the failure'
        $result.ExitCode | Should -Not -Be 0
    }

    It 'Write-NeoIPCMetadataCsv anchors a relative -Path at PowerShell''s location, not the process folder' {
        $result = Invoke-SilencedCall -Case 'csv' -Scratch $script:scratch

        # 'rel.csv' is a path the resolver accepts; the case pins the anchoring, not a refusal. Before the
        # writer resolved its -Path, the relative name reached .NET and landed in the process folder
        # ('elsewhere'); the resolver anchors it at PowerShell's location, so it lands in 'here'. Nothing
        # in this case fails, so a clean exit is part of what is pinned.
        (Join-Path $script:scratch 'here/rel.csv') | Should -Exist -Because 'the relative path must be anchored at PowerShell''s location'
        (Join-Path $script:scratch 'elsewhere/rel.csv') | Should -Not -Exist -Because 'the process folder of .NET must never resolve the writer''s relative path'
        $result.ExitCode | Should -Be 0 -Because 'nothing in this case fails'
    }

    It 'Export-NeoIPCPlayDataCsv on a blocked write does not run on to the remaining CSVs' {
        $result = Invoke-SilencedCall -Case 'playcsv' -Scratch $script:scratch

        # 'outcsv/trackedEntities.csv' exists as a directory, so the first WriteAllText fails; the other
        # CSVs of the same run may not be written while the caller sleeps through the failure.
        (Join-Path $script:scratch 'marker.txt') | Should -Not -Exist -Because 'the caller must not run on past the failure'
        (Join-Path $script:scratch 'outcsv/eventDataValues.csv') | Should -Not -Exist -Because 'a failed write must not leave the rest of the set behind'
        $result.ExitCode | Should -Not -Be 0
    }
}
