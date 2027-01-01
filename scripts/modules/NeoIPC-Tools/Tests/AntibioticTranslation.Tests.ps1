#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Pester tests for Export-NeoIPCAntibioticTranslation, the antibiotic catalogue generator, on a -WhatIf run.

.DESCRIPTION
    A -WhatIf run promises to write nothing; it must not fail either. Where the PO directory does not exist,
    its creation is shown, not done, and the run has to carry on from the path where the directory would be
    instead of dying on the resolution of a directory that was never created.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/AntibioticTranslation.Tests.ps1
#>

BeforeAll {
    Import-Module -Name (Join-Path $PSScriptRoot '..') -Force
}

Describe 'Export-NeoIPCAntibioticTranslation with -WhatIf' {

    It 'completes a preview for a PO directory that does not exist yet, writing nothing' {
        $po = Join-Path $TestDrive 'po'

        { $summary = Export-NeoIPCAntibioticTranslation -PoDirectory $po -WhatIf 6>$null } | Should -Not -Throw

        $po | Should -Not -Exist
        (Join-Path $po 'antibiotics.pot') | Should -Not -Exist
    }

    It 'writes nothing to a PO directory that exists' {
        # Green before and after the resolver change: it pins the ShouldProcess gates and the resolved
        # directory against writing under -WhatIf, not a fix.
        $po = Join-Path $TestDrive 'po'
        New-Item -ItemType Directory -Path $po | Out-Null

        { $summary = Export-NeoIPCAntibioticTranslation -PoDirectory $po -WhatIf 6>$null } | Should -Not -Throw

        (Join-Path $po 'antibiotics.pot') | Should -Not -Exist
    }
}
