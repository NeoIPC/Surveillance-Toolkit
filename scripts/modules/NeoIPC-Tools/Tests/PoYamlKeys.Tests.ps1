#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Pester tests for the read-only verdict of scripts/Update-Po4aYamlKeys.ps1 -Check.

.DESCRIPTION
    po4a's YAML module extracts only the values whose keys the config's keys option names, so a key
    added to a master goes untranslated in silence until the config lists it. -Check answers whether
    every key list matches its master without writing anything, which is what a continuous-integration
    step needs; refreshing the config is the plain run's job.

    Each case runs the script in a temporary repository root holding one config and its YAML master,
    because the config's paths are relative to the directory po4a runs in.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/PoYamlKeys.Tests.ps1
#>

BeforeAll {
    $updater = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' 'Update-Po4aYamlKeys.ps1')).Path

    # Writes a repository root with one YAML master carrying the keys alpha, beta, and gamma, and one
    # config listing that master under the given keys option — with a manual-keys marker when asked —
    # runs the script there with the given switches, and returns the exit code, the output, and whether
    # the config was left byte-for-byte as it was.
    function Invoke-YamlKeys {
        param([string]$KeysOption, [switch]$ManualKeys, [switch]$Check, [switch]$DryRun)
        $dir = Join-Path ([IO.Path]::GetTempPath()) ([IO.Path]::GetRandomFileName())
        New-Item -ItemType Directory -Path (Join-Path $dir 'po') | Out-Null
        try {
            $utf8 = [Text.UTF8Encoding]::new($false)
            [IO.File]::WriteAllText((Join-Path $dir 'master.yaml'), "alpha: One`nbeta:`n  gamma: Two`n", $utf8)
            $marker = if ($ManualKeys) { ' # manual-keys' } else { '' }
            $cfg = "[po4a_langs] de fr`n[po4a_paths] po/test.pot `$lang:po/test.`$lang.po`n`n" +
                   "[type: yaml] master.yaml po/test.`$lang.yaml opt:`"-o keys='$KeysOption'`"$marker`n"
            $cfgPath = Join-Path $dir 'po/test.po4a.cfg'
            [IO.File]::WriteAllText($cfgPath, $cfg, $utf8)
            $before = [IO.File]::ReadAllBytes($cfgPath)
            $pwshArgs = @('-NoProfile', '-WorkingDirectory', $dir, '-File', $updater,
                          '-ConfigFile', 'po/test.po4a.cfg')
            if ($Check) { $pwshArgs += '-Check' }
            if ($DryRun) { $pwshArgs += '-DryRun' }
            $output = & pwsh @pwshArgs *>&1 | Out-String
            [pscustomobject]@{
                ExitCode  = $LASTEXITCODE
                Output    = $output
                Unchanged = (([IO.File]::ReadAllBytes($cfgPath) -join ',') -eq ($before -join ','))
            }
        } finally {
            Remove-Item -LiteralPath $dir -Recurse -Force
        }
    }
}

Describe 'Update-Po4aYamlKeys.ps1 -Check' {

    It 'passes a config whose key list names every key of its master' {
        $result = Invoke-YamlKeys -KeysOption 'alpha beta gamma' -Check
        $result.ExitCode | Should -Be 0
        $result.Unchanged | Should -BeTrue
    }

    It 'names the master whose key list does not yet carry a key of its file, and writes nothing' {
        $result = Invoke-YamlKeys -KeysOption 'alpha beta' -Check
        $result.ExitCode | Should -Be 1
        $result.Output | Should -Match 'master\.yaml'
        $result.Unchanged | Should -BeTrue
    }

    It 'leaves a curated manual-keys list unchecked' {
        $result = Invoke-YamlKeys -KeysOption 'alpha' -ManualKeys -Check
        $result.ExitCode | Should -Be 0
        $result.Unchanged | Should -BeTrue
    }

    It 'refuses -Check together with -DryRun' {
        $result = Invoke-YamlKeys -KeysOption 'alpha beta gamma' -Check -DryRun
        $result.ExitCode | Should -Not -Be 0
        $result.Unchanged | Should -BeTrue
    }

    It 'still writes the refreshed list without either switch' {
        $result = Invoke-YamlKeys -KeysOption 'alpha beta'
        $result.ExitCode | Should -Be 0
        $result.Unchanged | Should -BeFalse
    }
}
