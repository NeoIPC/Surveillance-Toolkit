#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Pester tests that both report builders know the surgical-site infection rate table as an element and read their switches by the bound value.

.DESCRIPTION
    Reads the element surface of scripts/Build-PartnerReport.ps1 and scripts/Build-ReferenceReport.ps1
    without running either: Get-Command supplies the parameter metadata with its ValidateSet members,
    and each script's own syntax tree supplies the $elementMapping from its body. The reference
    builder's behaviour with these names is covered in ReferenceReportBuilder.Tests.ps1; this file
    pins the same names and mapping on both builders, the partner builder included, which has no
    builder harness. A second Describe reads each script's syntax tree for the switches' reading.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/BuildElementMapping.Tests.ps1
#>

BeforeAll {
    $script:ScriptsDir = Join-Path $PSScriptRoot '..' '..' '..'
    # The element name -EnableElements and -DisableElements take for the surgical-site infection
    # rate per 100 surgical procedures table, and the visibility flag it stands for.
    $script:ElementName = 'SurgicalSiteInfectionRates'
    $script:RateParameter = 'includeSsiRateTable'

    # The members of a string parameter's ValidateSet, as parameter binding sees them.
    $script:ValidValues = {
        param($Command, $ParameterName)
        @((Get-Command $Command).Parameters[$ParameterName].Attributes |
            Where-Object { $_ -is [System.Management.Automation.ValidateSetAttribute] } |
            ForEach-Object ValidValues)
    }

    # One builder's $elementMapping as a hashtable of element name to the parameter names it
    # forces, read from the script's syntax tree: the file is parsed, not run.
    $script:ElementMapping = {
        param($Command)
        $ast = (Get-Command $Command).ScriptBlock.Ast
        $assign = $ast.Find({
            param($node)
            $node -is [System.Management.Automation.Language.AssignmentStatementAst] -and
            $node.Left.Extent.Text -eq '$elementMapping'
        }, $true)
        if (-not $assign) { throw "no elementMapping assignment found in $Command" }
        $map = @{}
        $isString = { param($node) $node -is [System.Management.Automation.Language.StringConstantExpressionAst] }
        foreach ($pair in $assign.Right.Expression.KeyValuePairs) {
            $name = $pair.Item1.Find($isString, $true).Value
            $keys = @($pair.Item2.FindAll($isString, $true) | ForEach-Object Value)
            $map[$name] = $keys
        }
        $map
    }

    $script:ReferencePath = Join-Path $ScriptsDir 'Build-ReferenceReport.ps1'
}

Describe 'The surgical-site infection rate table on the builders'' element surface' {
    It '<Name> accepts SurgicalSiteInfectionRates in -EnableElements' -ForEach @(
        @{ Name = 'Build-PartnerReport.ps1' }
        @{ Name = 'Build-ReferenceReport.ps1' }
    ) {
        # The element name belongs in the set so that a misspelling fails at binding instead of
        # reaching the mapping as a name nothing answers.
        & $ValidValues (Join-Path $ScriptsDir $Name) 'EnableElements' |
            Should -Contain $ElementName
    }

    It '<Name> accepts SurgicalSiteInfectionRates in -DisableElements' -ForEach @(
        @{ Name = 'Build-PartnerReport.ps1' }
        @{ Name = 'Build-ReferenceReport.ps1' }
    ) {
        & $ValidValues (Join-Path $ScriptsDir $Name) 'DisableElements' |
            Should -Contain $ElementName
    }

    It '<Name> maps SurgicalSiteInfectionRates to the rate table''s visibility flag' -ForEach @(
        @{ Name = 'Build-PartnerReport.ps1' }
        @{ Name = 'Build-ReferenceReport.ps1' }
    ) {
        $map = & $ElementMapping (Join-Path $ScriptsDir $Name)
        $map.Keys | Should -Contain $ElementName -Because 'an element of the report needs a mapping entry, or the override names a flag nothing forces'
        $map[$ElementName] | Should -Contain $RateParameter
    }

    It 'the reference builder''s Surgery group covers both surgery tables' {
        # Turning the section off must hide the rate table with the procedure-rates table,
        # not leave the section half-rendered.
        $map = & $ElementMapping $ReferencePath
        $map['Surgery'] | Should -Contain 'includeSurgicalProcedureRateTable'
        $map['Surgery'] | Should -Contain $RateParameter
    }

    It '<Name> declares the groups-and-strata switch' -ForEach @(
        @{ Name = 'Build-PartnerReport.ps1' }
        @{ Name = 'Build-ReferenceReport.ps1' }
    ) {
        $command = Get-Command (Join-Path $ScriptsDir $Name)
        $command.Parameters.Keys | Should -Contain 'IncludeSsiRateGroupsAndStrata'
        $command.Parameters['IncludeSsiRateGroupsAndStrata'].ParameterType.Name |
            Should -Be ([switch].Name) -Because 'the caller asks for the groups and strata rows, and the parameter passes no value'
    }
}

Describe 'The builders read their switches by the bound value' {
    It '<Name> reads no switch through its .IsPresent' -ForEach @(
        @{ Name = 'Build-PartnerReport.ps1' }
        @{ Name = 'Build-ReferenceReport.ps1' }
    ) {
        # A switch's .IsPresent is its bound value, so code that reads it
        # treats an explicit `-Name:$false` as an omission; both builders
        # instead ask $PSBoundParameters whether a switch was named and
        # forward the value it holds. This pin reads the syntax tree for any
        # member access named IsPresent. The two switches of the Online
        # parameter set reach here alone, as no test can drive them without a
        # DHIS2 instance; the switches a DataFile-mode render reaches have
        # behaviour cases for their forwarded values in
        # PartnerReportBuilder.Tests.ps1.
        $ast = (Get-Command (Join-Path $ScriptsDir $Name)).ScriptBlock.Ast
        $presenceReads = @($ast.FindAll({
            param($node)
            $node -is [System.Management.Automation.Language.MemberExpressionAst] -and
            $node.Member.Value -eq 'IsPresent'
        }, $true))
        $presenceReads | Should -BeNullOrEmpty -Because ('.IsPresent of a switch in {0} would read an explicit -Switch:$false as an omission' -f $Name)
    }
}
