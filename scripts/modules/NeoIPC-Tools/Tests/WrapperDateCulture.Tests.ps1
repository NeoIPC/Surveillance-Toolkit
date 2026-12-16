#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Holds the report wrappers to formatting every literal date with the invariant culture.
.DESCRIPTION
    Build-PartnerReport.ps1 and Build-ReferenceReport.ps1 format the nullable DateOnly period
    bounds they forward to data generation and to Quarto, and the timestamps in the file names
    they write. A date formatted with the current culture follows that culture's calendar: under
    th-TH, whose culture carries the Buddhist calendar, 2026-12-14 reads as 2569-12-14, and every
    bound then arrives in the report — and every file name is written — 543 years off.
    The sites therefore pass [cultureinfo]::InvariantCulture.

    Most of these sites stand behind a ShouldProcess guard or the wrapper's full input graph of
    resolved sites, metadata and a Quarto install, so a caller-run test cannot observe them
    without the whole build; the gate therefore reads the sites from each wrapper's own syntax
    tree with PowerShell's parser and evaluates each site's extracted expression under th-TH:
    a bound site with the bound parameter names bound to a fixed DateOnly, a file-name timestamp
    against the Gregorian year of its own clock read.

    What this cannot see is a date formatted through another variable than the two bound
    parameters or a date formatted under a pattern other than a literal one holding 'yyyy'; the
    count assertions turn red when a wrapper grows a new such site, so the next reader looks.
    Binding a bound given as text is not a blind spot: PowerShell's binder reads ISO dates
    whatever the session's culture and never follows the Buddhist calendar.
.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/WrapperDateCulture.Tests.ps1
#>

BeforeAll {
    $expected = @(
        @{ Name = 'Build-PartnerReport.ps1'; Bound = 4; Timestamp = 3 }
        @{ Name = 'Build-ReferenceReport.ps1'; Bound = 2; Timestamp = 1 }
    )
    $groups = foreach ($expectation in $expected) {
        $scriptPath = Join-Path $PSScriptRoot '..' '..' '..' $expectation.Name
        $parseErrors = $null
        $tokens = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile(
            $scriptPath, [ref]$tokens, [ref]$parseErrors)
        $parseErrors | Should -BeNullOrEmpty
        $sites = $ast.FindAll({
            param($node)
            $node -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and
            $node.Member -is [System.Management.Automation.Language.StringConstantExpressionAst] -and
            $node.Member.Value -eq 'ToString' -and
            $node.Arguments.Count -ge 1 -and
            $node.Arguments[0] -is [System.Management.Automation.Language.StringConstantExpressionAst] -and
            $node.Arguments[0].Value -like '*yyyy*'
        }, $true)
        $boundAsts = @($sites | Where-Object {
            $_.Expression -is [System.Management.Automation.Language.VariableExpressionAst] -and
            $_.Expression.VariablePath.UserPath -like 'ReportingPeriod*' -and
            $_.Arguments[0].Value -eq 'yyyy-MM-dd'
        })
        $timestampAsts = @($sites | Where-Object { $boundAsts -notcontains $_ })
        # Every remaining literal yyyy pattern here stamps a file name
        # off a clock: [datetime]::Now, [datetime]::UtcNow or Get-Date.
        # The expectation counts below pin how many sites each wrapper
        # holds, so a new one turns red and this reader is revisited.
        $clockOf = {
            param($node)
            $text = $node.Expression.Extent.Text
            if ($text -eq '[datetime]::Now') { 'local' } else { 'utc' }
        }
        @{
            Name = $expectation.Name
            ExpectedBound = $expectation.Bound
            ExpectedTimestamp = $expectation.Timestamp
            Bound = @($boundAsts | ForEach-Object { @{
                Extent = $_.Extent.Text
                Line = $_.Extent.StartLineNumber
            } })
            Timestamp = @($timestampAsts | ForEach-Object { @{
                Extent = $_.Extent.Text
                Line = $_.Extent.StartLineNumber
                Clock = (& $clockOf $_)
            } })
        }
    }
}

Describe 'The report wrappers format their period bounds with the invariant culture' {
    It 'holds the sites that format the bounds' {
        foreach ($group in $groups) {
            $group.Bound.Count | Should -Be $group.ExpectedBound `
                -Because "$($group.Name) formats its bounds here"
        }
    }

    It 'writes the Gregorian year at every bound site under a Buddhist-calendar culture' {
        $original = [cultureinfo]::CurrentCulture
        try {
            [cultureinfo]::CurrentCulture = [cultureinfo]::new('th-TH')
            $ReportingPeriodFrom = [DateOnly]::new(2026, 12, 14)
            $ReportingPeriodTo = [DateOnly]::new(2026, 12, 14)
            foreach ($group in $groups) {
                foreach ($site in $group.Bound) {
                    $block = [scriptblock]::Create($site.Extent)
                    & $block | Should -BeExactly '2026-12-14' `
                        -Because ("$($group.Name) formats the site at line $($site.Line) " +
                                  "($($site.Extent)) in the session's calendar")
                }
            }
        } finally {
            [cultureinfo]::CurrentCulture = $original
        }
    }
}

Describe 'The report wrappers stamp their file names with Gregorian timestamps' {
    It 'holds the sites that stamp the file names' {
        foreach ($group in $groups) {
            $group.Timestamp.Count | Should -Be $group.ExpectedTimestamp `
                -Because "$($group.Name) stamps its file names here"
        }
    }

    It 'writes the Gregorian year at every timestamp under a Buddhist-calendar culture' {
        # Each site is judged against its own clock's Gregorian year:
        # the Partner Report stamps some names from local time and
        # others from UTC, and those two disagree on their year near
        # the turn of the year.
        $years = @{ local = [datetime]::Now.Year.ToString(); utc = [datetime]::UtcNow.Year.ToString() }
        $original = [cultureinfo]::CurrentCulture
        try {
            [cultureinfo]::CurrentCulture = [cultureinfo]::new('th-TH')
            foreach ($group in $groups) {
                foreach ($site in $group.Timestamp) {
                    $block = [scriptblock]::Create($site.Extent)
                    (& $block).Substring(0, 4) | Should -BeExactly $years[$site.Clock] `
                        -Because ("$($group.Name) writes the file-name stamp at line $($site.Line) " +
                                  "($($site.Extent)) in the session's calendar")
                }
            }
        } finally {
            [cultureinfo]::CurrentCulture = $original
        }
    }
}
