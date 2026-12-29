#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Holds the build scripts to formatting every literal date with the invariant culture.
.DESCRIPTION
    Build-PartnerReport.ps1 and Build-ReferenceReport.ps1 format the nullable DateOnly period
    bounds they forward to data generation and to Quarto, and the timestamps they write into
    file names and the build-report JSON. Build-PatientDataReport.ps1,
    Build-PartnerCertificate.ps1, and Build-ValidationReport.ps1 stamp the timestamps of the
    file names and the build-report JSON they write, Build-NeoIPCCoreProtocol.ps1 the revision
    date of the protocol document, and the module's Private/PoHeader.ps1 the creation date of a
    catalogue header. The module's Public/Tracker.ps1 and Public/OnboardingOrgUnits.ps1 format
    the nullable DateOnly filter bounds they send to the API. A date formatted with the current
    culture follows that culture's calendar: under th-TH, whose culture carries the Buddhist
    calendar, 2026-12-14 reads as 2569-12-14, and every bound then arrives in the report — and
    every file name is written — 543 years off. The sites therefore pass
    [cultureinfo]::InvariantCulture.

    Most of these sites stand behind a ShouldProcess guard or the script's own full
    input graph of resolved sites, metadata and a Quarto install, so a caller-run test
    cannot observe them without the whole build; the gate therefore reads the sites
    from each script's own syntax
    tree with PowerShell's parser and evaluates each site's extracted expression under th-TH:
    a bound site with the bound parameter names bound to a fixed DateOnly, a stamp against the
    Gregorian year of its own clock read.

    What this cannot see is a date formatted through a variable other than the named parameter
    paths bound below, or a date formatted under a pattern other than a literal one holding
    'yyyy'; the count assertions turn red when a script grows a new such site, so the next
    reader looks. Binding a bound given as text is not a blind spot: PowerShell's binder reads
    ISO dates whatever the session's culture and never follows the Buddhist calendar.
.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/BuildScriptDateCulture.Tests.ps1
#>

BeforeAll {
    $expected = @(
        @{ Name = 'Build-PartnerReport.ps1'; Path = 'Build-PartnerReport.ps1'; Bound = 4; Timestamp = 1 }
        @{ Name = 'Build-ReferenceReport.ps1'; Path = 'Build-ReferenceReport.ps1'; Bound = 2; Timestamp = 1 }
        @{ Name = 'Build-PatientDataReport.ps1'; Path = 'Build-PatientDataReport.ps1'; Bound = 0; Timestamp = 1 }
        @{ Name = 'Build-PartnerCertificate.ps1'; Path = 'Build-PartnerCertificate.ps1'; Bound = 0; Timestamp = 1 }
        @{ Name = 'Build-ValidationReport.ps1'; Path = 'Build-ValidationReport.ps1'; Bound = 0; Timestamp = 1 }
        @{ Name = 'Build-NeoIPCCoreProtocol.ps1'; Path = 'Build-NeoIPCCoreProtocol.ps1'; Bound = 0; Timestamp = 1 }
        @{ Name = 'PoHeader.ps1'; Path = 'modules/NeoIPC-Tools/Private/PoHeader.ps1'; Bound = 0; Timestamp = 1 }
        @{ Name = 'Tracker.ps1'; Path = 'modules/NeoIPC-Tools/Public/Tracker.ps1'; Bound = 7; Timestamp = 0 }
        @{ Name = 'OnboardingOrgUnits.ps1'; Path = 'modules/NeoIPC-Tools/Public/OnboardingOrgUnits.ps1'; Bound = 1; Timestamp = 0 }
    )
    $groups = foreach ($expectation in $expected) {
        $scriptPath = Join-Path $PSScriptRoot '..' '..' '..' $expectation.Path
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
        $namedParamPaths = @('AdmissionDateFrom', 'AdmissionDateTo', 'UpdatedAfter',
                             'UpdatedBefore', 'OccurredAfter', 'OccurredBefore', 'OpeningDate')
        $boundAsts = @($sites | Where-Object {
            $_.Expression -is [System.Management.Automation.Language.VariableExpressionAst] -and
            (($_.Expression.VariablePath.UserPath -like 'ReportingPeriod*') -or
             ($_.Expression.VariablePath.UserPath -in $namedParamPaths)) -and
            $_.Arguments[0].Value -eq 'yyyy-MM-dd'
        })
        $timestampAsts = @($sites | Where-Object { $boundAsts -notcontains $_ })
        # Every remaining literal yyyy pattern here stamps a file name or the
        # build-report JSON, a document revision date, or a catalogue creation
        # date off a clock:
        # [datetime]::Now, [datetime]::UtcNow, Get-Date or Get-Date -AsUTC. The expectation
        # counts below pin how many such sites each script holds, so a new
        # one turns red and this reader is revisited.
        $clockOf = {
            param($node)
            $text = $node.Expression.Extent.Text
            # The classification reads the receiver's source text, since the
            # parsed extent is all the gate has: a UTC read spelled neither
            # 'UtcNow' nor '-AsUTC' would count as local. Case-insensitive,
            # as PowerShell spells commands and parameters in any case.
            if ($text.Contains('UtcNow', [System.StringComparison]::OrdinalIgnoreCase) -or
                $text.Contains('-AsUTC', [System.StringComparison]::OrdinalIgnoreCase)) { 'utc' } else { 'local' }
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

Describe 'The build scripts format their named date parameters with the invariant culture' {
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
            $AdmissionDateFrom = [DateOnly]::new(2026, 12, 14)
            $AdmissionDateTo = [DateOnly]::new(2026, 12, 14)
            $UpdatedAfter = [DateOnly]::new(2026, 12, 14)
            $UpdatedBefore = [DateOnly]::new(2026, 12, 14)
            $OccurredAfter = [DateOnly]::new(2026, 12, 14)
            $OccurredBefore = [DateOnly]::new(2026, 12, 14)
            $OpeningDate = [DateOnly]::new(2026, 12, 14)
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

Describe 'The build scripts stamp their file names, build-report JSON, revision date, and catalogue header with Gregorian timestamps' {
    It 'holds the sites that stamp a clock' {
        foreach ($group in $groups) {
            $group.Timestamp.Count | Should -Be $group.ExpectedTimestamp `
                -Because "$($group.Name) stamps its clock sites here"
        }
    }

    It 'gives the files of one report build one time, in UTC' {
        # The one stamp of each script names its reports, its datasets, and its build report, so
        # that they can be told to belong together.
        foreach ($group in $groups | Where-Object Name -Match '^Build-(Partner|Reference|Patient|Validation)') {
            $group.Timestamp.Count | Should -Be 1 -Because "$($group.Name) reads the clock once"
            $group.Timestamp.Clock | Should -BeExactly 'utc' -Because "a time zone tells the files of $($group.Name) apart from its build report"
        }
    }

    It 'writes the Gregorian year at every timestamp under a Buddhist-calendar culture' {
        # Each site is judged against its own clock's Gregorian year,
        # since local time and UTC disagree on it near the turn of the
        # year.
        $years = @{ local = [datetime]::Now.Year.ToString(); utc = [datetime]::UtcNow.Year.ToString() }
        $original = [cultureinfo]::CurrentCulture
        try {
            [cultureinfo]::CurrentCulture = [cultureinfo]::new('th-TH')
            foreach ($group in $groups) {
                foreach ($site in $group.Timestamp) {
                    $block = [scriptblock]::Create($site.Extent)
                    (& $block).Substring(0, 4) | Should -BeExactly $years[$site.Clock] `
                        -Because ("$($group.Name) writes the stamp at line $($site.Line) " +
                                  "($($site.Extent)) in the session's calendar")
                }
            }
        } finally {
            [cultureinfo]::CurrentCulture = $original
        }
    }
}
