#Requires -Version 7.6

<#
.SYNOPSIS
    Pester tests for Get-NeoIPCDataElementCodes.

.DESCRIPTION
    Covers Public/DataElements.ps1. The DHIS2 read is mocked with one answer whose data-element codes
    include a pair that differs only in case and a codeless row, because the argument-completer list this
    feeds is exactly where a case-folded code would vanish; other answers cover no data elements at all
    and a failing read. No HTTP call is ever made.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/DataElements.Tests.ps1
#>

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '..') -Force

InModuleScope 'NeoIPC-Tools' {
    Describe 'The data-element codes fetched for the argument completer' {
        BeforeAll {
            $script:Auth = @{ AuthType = 'Token'; Token = 'not-a-real-token' }
        }
        BeforeEach {
            Mock Invoke-WebRequest { throw 'A test made an HTTP call.' }
            Mock Invoke-RestMethod { throw 'A test made an HTTP call.' }
            Mock Invoke-NeoIPCDhis2Get { [pscustomobject]@{ dataElements = @($script:Rows) } }
        }
        It 'keeps two codes that differ only in case' {
            # Codes are case-exact in object identity (typedEquals, BaseIdentifiableObject.java:547-548):
            # two spellings are two data elements, and the completer must offer both, not whichever the
            # sort happened to keep.
            $script:Rows = @(
                [pscustomobject]@{ code = 'DEalpha1' },
                [pscustomobject]@{ code = 'dealpha1' },
                [pscustomobject]@{ code = 'DEBETA002' },
                [pscustomobject]@{ code = 'DEBETA002' }
            )
            $codes = @(Get-NeoIPCDataElementCodes -Auth $script:Auth)
            # Counted with -ceq, not -Contain: the membership assertions must not fold either, or the test
            # passes on one twin standing in for both.
            @($codes | Where-Object { $_ -ceq 'DEalpha1' }).Count | Should -Be 1
            @($codes | Where-Object { $_ -ceq 'dealpha1' }).Count | Should -Be 1
            @($codes | Where-Object { $_ -ceq 'DEBETA002' }).Count | Should -Be 1 -Because 'an exact repeat is still one code'
            $codes.Count | Should -Be 3
        }
        It 'drops a row without a code' {
            $script:Rows = @(
                [pscustomobject]@{ code = 'DEGAMMA03' },
                [pscustomobject]@{ code = '' }
            )
            @(Get-NeoIPCDataElementCodes -Auth $script:Auth) | Should -Be @('DEGAMMA03')
        }
        It 'returns nothing when the instance carries no data elements' {
            Mock Invoke-NeoIPCDhis2Get { [pscustomobject]@{ } }
            @(Get-NeoIPCDataElementCodes -Auth $script:Auth) | Should -Be @()
        }
        It 'reports a failed read as a fetch failure' {
            Mock Invoke-NeoIPCDhis2Get { throw 'Failed to fetch ''api/metadata'' from DHIS2: 503 (Service Unavailable)' }
            { Get-NeoIPCDataElementCodes -Auth $script:Auth } | Should -Throw '*Failed to fetch data-element codes from DHIS2*'
        }
    }
}
