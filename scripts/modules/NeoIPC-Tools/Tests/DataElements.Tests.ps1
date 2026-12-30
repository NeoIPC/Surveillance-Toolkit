#Requires -Version 7.6

<#
.SYNOPSIS
    Pester tests for Get-NeoIPCDataElementCodes.

.DESCRIPTION
    Covers Public/DataElements.ps1. The DHIS2 read is mocked with one answer whose data-element codes
    include a pair that differs only in case and a codeless row, because the argument-completer list this
    feeds is exactly where a case-folded code would vanish; other answers cover no data elements at all,
    an answer that is no metadata export, and a failing read, and one test passes -Port 0 through. The
    -WhatIf handling runs the real GET helper against a faked transport, since only its own ShouldProcess
    answers a caller's -WhatIf. No HTTP call is ever made.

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
            # Every answer carries the system field: a metadata export always does (DefaultMetadataExportService),
            # and an answer without it is no export at all.
            Mock Invoke-NeoIPCDhis2Get { [pscustomobject]@{ system = 'fake instance'; dataElements = @($script:Rows) } }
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
            # An export whose filter matches nothing carries the system field and no dataElements key at all
            # (DefaultMetadataExportService.getMetadataAsObjectNode writes the list only when it found objects).
            Mock Invoke-NeoIPCDhis2Get { [pscustomobject]@{ system = 'fake instance' } }
            @(Get-NeoIPCDataElementCodes -Auth $script:Auth) | Should -Be @()
        }
        It 'ends with an error when the answer is no metadata export' {
            # Without the system field this is not an export, so the missing dataElements proves nothing: the read
            # answered something else, and empty codes here would be the argument completer offering nothing
            # while the instance has its data elements.
            Mock Invoke-NeoIPCDhis2Get { [pscustomobject]@{ dataElements = @([pscustomobject]@{ code = 'DEFAKE0001' }) } }
            { Get-NeoIPCDataElementCodes -Auth $script:Auth } | Should -Throw '*did not return a metadata export*'
        }
        It 'passes the port through when it is 0' {
            # Port 0 is a port the caller gave, not the absence of one: `if ($Port)` would test it false and the
            # request would go to the scheme's default port while the caller believes it named another.
            $script:GotPort = 'not passed'
            Mock Invoke-NeoIPCDhis2Get {
                $script:GotPort = $Port
                [pscustomobject]@{ system = 'fake instance'; dataElements = @([pscustomobject]@{ code = 'DEPORT0001' }) }
            }
            $codes = @(Get-NeoIPCDataElementCodes -Auth $script:Auth -Hostname 'given.example.org' -Port 0)
            $script:GotPort | Should -Be 0 -Because 'the read must ask the host on the port the caller gave'
            $codes | Should -Contain 'DEPORT0001'
        }
        It 'reports a failed read as a fetch failure' {
            Mock Invoke-NeoIPCDhis2Get { throw 'Failed to fetch ''api/metadata'' from DHIS2: 503 (Service Unavailable)' }
            { Get-NeoIPCDataElementCodes -Auth $script:Auth } | Should -Throw '*Failed to fetch data-element codes from DHIS2*'
        }
    }

    Describe 'The data-element read through the real GET helper' {
        # The -WhatIf handling can only be observed through the real Invoke-NeoIPCDhis2Get, whose own ShouldProcess
        # answers a caller's -WhatIf with no; the transport is faked below, as in PlayData.Tests.ps1.
        BeforeEach {
            Mock Invoke-WebRequest { [pscustomobject]@{ StatusCode = 200; Content = '{"system":"fake instance","dataElements":[{"code":"DEWHATIF01"}]}' } }
            Mock Invoke-RestMethod { throw 'A test made an HTTP call.' }
        }
        It 'reads the codes although the caller previews with -WhatIf' {
            # $WhatIfPreference in the caller's scope is what -WhatIf sets; the read is a metadata read this
            # command's caller makes for its own purpose, and it must answer even under that preview.
            $codes = & { $WhatIfPreference = $true; @(Get-NeoIPCDataElementCodes -Auth $script:Auth -Hostname 'given.example.org') }
            $codes | Should -Contain 'DEWHATIF01'
        }
    }
}
