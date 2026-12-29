#Requires -Version 7.6

<#
.SYNOPSIS
    Pester tests for Use-ScopedEnvironment, the helper that returns a scoped environment change to the caller.

.DESCRIPTION
    Use-ScopedEnvironment sets environment variables for the duration of a script block and restores the
    caller's process environment afterwards, removing what the caller did not have. These tests cover the
    properties the callers in this repository rely on:
    Invoke-WithNeoIPCAuth and the five report builders, which scope credentials and LC_ALL, and
    Invoke-Localization, which scopes the Perl paths. A variable holds a made-up value or is removed
    between tests; nothing reaches DHIS2 or a child process.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/UseScopedEnvironment.Tests.ps1
#>

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '..') -Force

InModuleScope 'NeoIPC-Tools' {
    Describe 'Use-ScopedEnvironment' {
        BeforeAll {
            $script:ModulePath = (Get-Module NeoIPC-Tools).Path
            $script:Existing = 'NEOIPC_TEST_SCOPED_EXISTING'
            $script:Absent = 'NEOIPC_TEST_SCOPED_ABSENT'
            $script:Empty = 'NEOIPC_TEST_SCOPED_EMPTY'
            $script:Remove = [NullString]::Value
            $script:Saved = @{}
            foreach ($name in @($Existing, $Absent, $Empty)) {
                $script:Saved[$name] = [Environment]::GetEnvironmentVariable($name, 'Process')
            }
            [Environment]::SetEnvironmentVariable($Existing, 'caller-value', 'Process')
            [Environment]::SetEnvironmentVariable($Empty, '', 'Process')
            [Environment]::SetEnvironmentVariable($Absent, $script:Remove, 'Process')

            # The three properties a process-environment value can have, named so an assertion says which one broke.
            function Get-EnvState([string]$Name) {
                $value = [Environment]::GetEnvironmentVariable($Name, 'Process')
                if ($null -eq $value) { return 'absent' }
                if ($value -eq '') { return 'empty' }
                return "value:$value"
            }
        }

        AfterAll {
            foreach ($name in @($Existing, $Absent, $Empty)) {
                $restored = $script:Saved[$name]
                if ($null -eq $restored) {
                    [Environment]::SetEnvironmentVariable($name, [NullString]::Value, 'Process')
                } else {
                    [Environment]::SetEnvironmentVariable($name, $restored, 'Process')
                }
            }
        }

        It 'Removes a variable the caller did not have, rather than leaving it present and empty' {
            Use-ScopedEnvironment -Variables @{ $Absent = 'scoped-value' } -ScriptBlock { }
            Get-EnvState $Absent | Should -Be 'absent'
        }

        It 'Restores the value the caller had' {
            Use-ScopedEnvironment -Variables @{ $Existing = 'scoped-value' } -ScriptBlock { }
            Get-EnvState $Existing | Should -Be 'value:caller-value'
        }

        It 'Restores a value that was present and empty to present and empty, not to absent' {
            Use-ScopedEnvironment -Variables @{ $Empty = 'scoped-value' } -ScriptBlock { }
            Get-EnvState $Empty | Should -Be 'empty'
        }

        It 'Shows the scoped value inside the block, to the block''s own scope and to a child command alike' {
            $childLine = Use-ScopedEnvironment -Variables @{ $Existing = 'scoped-value' } -ScriptBlock {
                $inner = ${env:NEOIPC_TEST_SCOPED_EXISTING}
                $child = (pwsh -NoProfile -Command "[Environment]::GetEnvironmentVariable('NEOIPC_TEST_SCOPED_EXISTING', 'Process')")
                "$inner|$($child.Trim())"
            }
            $childLine | Should -Be 'scoped-value|scoped-value'
            Get-EnvState $Existing | Should -Be 'value:caller-value'
        }

        It 'Restores the environment when the block throws' {
            { Use-ScopedEnvironment -Variables @{ $Absent = 'scoped-value' } -ScriptBlock { throw 'probe failure' } } |
                Should -Throw 'probe failure'
            Get-EnvState $Absent | Should -Be 'absent'
        }

        It 'Restores the environment when the block exits' {
            # A builder refuses with `exit` from inside the scoped region, so the restore must run on that
            # path. The script runs in a child runspace of this process: `exit` would end a Pester test
            # itself, while the process environment the helper restores is shared either way.
            $scriptPath = Join-Path $TestDrive 'exits-from-scoped-block.ps1'
            @(
                'Import-Module ''' + $script:ModulePath + ''' -Force'
                'Write-Output ''before'''
                'Use-ScopedEnvironment -Variables @{ ' + $Absent + ' = ''scoped-value'' } -ScriptBlock {'
                '    Write-Output ''inside'''
                '    exit 3'
                '}'
                'Write-Output ''after'''
            ) | Set-Content -LiteralPath $scriptPath
            $runs = [powershell]::Create()
            try {
                $runs.AddScript("& '$scriptPath'") | Out-Null
                $lines = @($runs.Invoke())
                $lines -join ',' | Should -Be 'before,inside'
                # Counted, not piped: an empty error stream pipes nothing, and `Should` then binds no input.
                @($runs.Streams.Error).Count | Should -Be 0
            } finally {
                $runs.Dispose()
            }
            Get-EnvState $Absent | Should -Be 'absent'
        }

        It 'Unwinds nested scopes to the outer value and then the caller''s' {
            Use-ScopedEnvironment -Variables @{ $Absent = 'outer' } -ScriptBlock {
                Use-ScopedEnvironment -Variables @{ $Absent = 'inner' } -ScriptBlock {
                    ${env:NEOIPC_TEST_SCOPED_ABSENT} | Should -Be 'inner'
                }
                ${env:NEOIPC_TEST_SCOPED_ABSENT} | Should -Be 'outer'
            }
            Get-EnvState $Absent | Should -Be 'absent'
        }

        It 'Clears an inherited value for the duration when given null, and brings it back afterwards' {
            $insideState = Use-ScopedEnvironment -Variables @{ $Existing = $null } -ScriptBlock {
                Get-EnvState $Existing
            }
            $insideState | Should -Be 'absent'
            Get-EnvState $Existing | Should -Be 'value:caller-value'
        }

        It 'Restores what it snapshotted even when the block empties the hashtable it was given' {
            $vars = @{ $Absent = 'scoped-value' }
            Use-ScopedEnvironment -Variables $vars -ScriptBlock {
                $vars.Remove($Absent) | Out-Null
                ${env:NEOIPC_TEST_SCOPED_ABSENT} | Should -Be 'scoped-value'
            }
            Get-EnvState $Absent | Should -Be 'absent'
        }

        It 'Is exported, so a builder reaches it through Import-Module alone' {
            # A builder calls Import-Module and sees only the exported surface; an unexported function
            # would pass the module-internal tests above and still be unreachable from a builder.
            (Get-Module NeoIPC-Tools).ExportedFunctions.Keys | Should -Contain 'Use-ScopedEnvironment'
        }
    }
}
