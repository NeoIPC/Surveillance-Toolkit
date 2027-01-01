#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Pester gate on the languages in which the reports come: every place that lists them agrees.

.DESCRIPTION
    A report comes in the languages that the first group of `profile: group:` in its `_quarto.yml` names, English
    first. What such a language needs stands in several other places, and a place that is missed fails late or not at
    all: without the language in [po4a_langs] the report prints in English, without its marks in the quotation filter
    the quotation marks are those of no language, and a report left out of the generator keeps an outdated source.

    No test here names a language, so a further one needs a change of these places alone. That each report's generated
    sources are current, and that each language has a POSIX locale, is what Build-LocaleReportSources.ps1 -Check says,
    which RelativePathWrites.Tests.ps1 runs.
#>

BeforeDiscovery {
    $reportsDir = Join-Path $PSScriptRoot '..' '..' '..' '..' 'reports'
    $script:Reports = @(Get-ChildItem -LiteralPath $reportsDir -Directory |
        Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName "$($_.Name).qmd") } |
        ForEach-Object { @{ Report = $_.Name } })
}

BeforeAll {
    Import-Module powershell-yaml -ErrorAction Stop

    $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..')).Path
    $script:ReportsDir = Join-Path $script:RepoRoot 'reports'

    function script:Read-Yaml([string]$RelativePath) {
        [System.IO.File]::ReadAllText((Join-Path $script:RepoRoot $RelativePath)) | ConvertFrom-Yaml -ErrorAction Stop
    }

    function script:Get-ReportLanguage([string]$Report) {
        # The comma keeps a report of a single language an array.
        , @((Read-Yaml "reports/$Report/_quarto.yml").profile.group[0])
    }

    $script:Languages = Get-ReportLanguage 'Reference-Report'
    $script:Translations = @($script:Languages | Where-Object { $_ -ne 'en' })
}

Describe 'The languages of the <Report>' -ForEach $Reports {
    It 'are those of every other report' {
        # The catalogue of the reports is one, so a language that is complete is complete for each of them.
        $own = Get-ReportLanguage $Report
        $own | Should -Be $script:Languages
    }

    It 'begin with English, the language of its source' {
        $own = Get-ReportLanguage $Report
        $own[0] | Should -BeExactly 'en'
    }

    It 'have a source each, and no other language has one' {
        $sources = @(Get-ChildItem -LiteralPath (Join-Path $script:ReportsDir $Report) -Filter "$Report.*.qmd" -File |
            ForEach-Object { $_.BaseName.Substring($Report.Length + 1) })
        $sources | Sort-Object | Should -Be ($script:Translations | Sort-Object)
    }
}

Describe 'A language of the reports' {
    It 'is one for which po4a writes the localized files' {
        $line = @(Get-Content -LiteralPath (Join-Path $script:RepoRoot 'po' 'reports.po4a.cfg') |
            Where-Object { $_ -match '^\[po4a_langs\] ' })
        $line.Count | Should -Be 1
        $po4aLanguages = $line[0] -replace '^\[po4a_langs\] ', '' -split '\s+'
        $script:Translations | Where-Object { $_ -notin $po4aLanguages } | Should -BeNullOrEmpty
    }

    It 'has the catalogues of the texts, the terms, and the names that a report prints' {
        $missing = foreach ($language in $script:Translations) {
            foreach ($catalogue in 'reports', 'glossary', 'antibiotics', 'infectious_agents') {
                $path = "po/$catalogue.$language.po"
                if (-not (Test-Path -LiteralPath (Join-Path $script:RepoRoot $path))) { $path }
            }
        }
        $missing | Should -BeNullOrEmpty
    }

    It 'has its quotation marks in the filter that sets them' {
        # The entries of the filter's table, read line by line: nothing here parses Lua. The marks stand between
        # straight single quotes, four to an entry.
        $table = [System.IO.File]::ReadAllText((Join-Path $script:ReportsDir 'filters' 'pandoc-quotes.lua'))
        $entries = @([regex]::Matches($table, "(?m)^    (?:\['(?<key>[\w-]+)'\]|(?<key>\w+))\s*= \{(?:\s*'(?:\\'|[^'])+',?){4}\s*\},?\s*$") |
            ForEach-Object { $_.Groups['key'].Value })
        $entries.Count | Should -BeGreaterThan 50 -Because 'the table itself must have been found'
        @($entries | Group-Object | Where-Object Count -GT 1).Name | Should -BeNullOrEmpty -Because 'the later of two entries wins silently'
        $script:Languages | Where-Object { $_ -notin $entries } | Should -BeNullOrEmpty
    }
}

Describe 'A build of a report in another language' {
    BeforeAll {
        Import-Module -Name (Join-Path $PSScriptRoot '..') -Force
        $script:ScriptsDir = Join-Path $script:RepoRoot 'scripts'
        $script:Signature = Join-Path $TestDrive 'signature.png'
        [System.IO.File]::WriteAllBytes($script:Signature, [byte[]](1, 2, 3))
        # The builder takes a language only where its texts stand, which
        # scripts/Invoke-Localization.ps1 -Update writes and the repository does
        # not hold. This route renders, so the languages it asks for get a stand-in
        # at that generated path; the AfterAll removes exactly what this block wrote.
        $script:StandInTexts = @()
        $script:StandInTextDirs = @()
        foreach ($report in 'Partner-Certificate', 'Validation-Report', 'Patient-Data-Report') {
            foreach ($language in 'de', 'uk') {
                $textsDir = Join-Path $script:ReportsDir "$report/content.$language"
                $textsFile = Join-Path $textsDir '_sR.yaml'
                if (Test-Path -LiteralPath $textsFile) { continue }
                if (-not (Test-Path -LiteralPath $textsDir)) {
                    New-Item -ItemType Directory -Path $textsDir | Out-Null
                    $script:StandInTextDirs += $textsDir
                }
                Set-Content -LiteralPath $textsFile -Value 'strings: {}' -Encoding utf8NoBOM
                $script:StandInTexts += $textsFile
            }
        }
        # Stands in for the real program, which Invoke-QuartoRender calls from the module's scope.
        function global:quarto {
            param([Parameter(ValueFromRemainingArguments)] $Arguments)
            $global:QuartoArgsLog += @($Arguments)
            $global:LASTEXITCODE = 0
        }
    }
    AfterAll {
        Remove-Item -Path 'Function:\quarto' -ErrorAction SilentlyContinue
        Remove-Variable -Name QuartoArgsLog -Scope Global -ErrorAction SilentlyContinue
        foreach ($textsFile in $script:StandInTexts) {
            Remove-Item -LiteralPath $textsFile -Force -ErrorAction SilentlyContinue
        }
        foreach ($textsDir in $script:StandInTextDirs) {
            if ((Test-Path -LiteralPath $textsDir -PathType Container) -and (@(Get-ChildItem -LiteralPath $textsDir -Force).Count -eq 0)) {
                Remove-Item -LiteralPath $textsDir -Force -Recurse -ErrorAction SilentlyContinue
            }
        }
    }

    # The report's title, its author, and its keywords stand in the language's profile alone. Quarto takes the
    # first language of the group, English, where the call names none. The builders of the Partner Report and of
    # the Reference Report read a dataset first, so the tests of each hold them to it.
    It 'names the profile of the language: <Builder> <Mode>' -ForEach @(
        @{ Builder = 'Build-PartnerCertificate.ps1'; Mode = 'with the values given'
            Arguments = @{ StartYear = 2024; EndYear = 2025; NumberOfPatients = 7; HospitalName = 'H' }; Signed = $true }
        @{ Builder = 'Build-PartnerCertificate.ps1'; Mode = 'for a department'
            Arguments = @{ DepartmentCode = '^DEPT_A1$' }; Signed = $true }
        @{ Builder = 'Build-ValidationReport.ps1'; Mode = 'for a department'; Arguments = @{ SiteCodeFilter = '^DEPT_A1$' } }
        @{ Builder = 'Build-ValidationReport.ps1'; Mode = 'for all departments together'; Arguments = @{ Combined = $true } }
        @{ Builder = 'Build-PatientDataReport.ps1'; Mode = 'for a patient'
            Arguments = @{ PatientId = 'P1'; DepartmentCode = 'DEPT_A1' } }
    ) {
        Mock Import-Module { }
        Mock Resolve-NeoIPCAuth { @{ AuthType = 'None' } }
        Mock Get-NeoIPCDepartments { 'DEPT_A1' }
        $given = $Arguments
        if ($Signed) { $given += @{ Signatory = 'S'; SignatureImagePath = $script:Signature } }
        foreach ($locale in @{ Name = 'de'; Profile = 'de' }, @{ Name = 'de_AT'; Profile = 'de' }, @{ Name = 'uk'; Profile = 'uk' }) {
            $global:QuartoArgsLog = @()
            $global:LASTEXITCODE = 0
            & (Join-Path $script:ScriptsDir $Builder) @given -OutputLocale $locale.Name -Dhis2Hostname 'dhis2.example.org' `
                -Quiet -OutputDir (Join-Path $TestDrive 'out') -WarningAction SilentlyContinue 6>$null
            $sent = @($global:QuartoArgsLog)
            @($sent -ceq 'render').Count | Should -Be 1
            @($sent -ceq '--profile').Count | Should -Be 1 -Because "the build in $($locale.Name) must name one"
            $sent[$sent.IndexOf('--profile') + 1] | Should -BeExactly $locale.Profile
        }
    }
}

Describe 'The completion of the output language' {
    BeforeAll {
        Import-Module -Name (Join-Path $PSScriptRoot '..') -Force
    }

    It 'offers the languages the report builds in and nothing else: <Builder>' -ForEach @(
        @{ Builder = 'Build-PartnerReport.ps1'; Parameter = 'OutputLocales'; Report = 'Partner-Report' }
        @{ Builder = 'Build-ReferenceReport.ps1'; Parameter = 'OutputLocales'; Report = 'Reference-Report' }
        @{ Builder = 'Build-ValidationReport.ps1'; Parameter = 'OutputLocale'; Report = 'Validation-Report' }
        @{ Builder = 'Build-PartnerCertificate.ps1'; Parameter = 'OutputLocale'; Report = 'Partner-Certificate' }
        @{ Builder = 'Build-PatientDataReport.ps1'; Parameter = 'OutputLocale'; Report = 'Patient-Data-Report' }
    ) {
        $line = "& '{0}' -{1} " -f (Join-Path $script:RepoRoot 'scripts' $Builder), $Parameter
        $offered = [System.Management.Automation.CommandCompletion]::CompleteInput($line, $line.Length, $null)
        # What completion offers and what the builder's refusal accepts are one set
        # read from one call: the languages whose source and texts both stand.
        $languages = Get-NeoIPCReportLanguages `
            -ReportDirPath (Join-Path $script:ReportsDir $Report) -BaseName $Report
        $offered.CompletionMatches.CompletionText | Sort-Object | Should -Be ($languages | Sort-Object)
    }
}

Describe 'The countries that a report can name' {
    It 'are all that the organisation units hold, so that each has a name in every language' {
        $units = Import-Csv -LiteralPath (Join-Path $script:RepoRoot 'metadata' 'common' 'organisationUnits.csv')
        $countries = @($units | Where-Object { $_.level -eq '2' -and $_.code -cne 'TEST_UNITS' }).name
        $countries | Should -Not -BeNullOrEmpty
        $names = (Read-Yaml 'reports/common.yaml').countryNames
        # A report looks a country up by its English name without the spaces, country_names() in helpers.R.
        $countries | Where-Object { $names[($_ -replace '\s+', '')] -cne $_ } | Should -BeNullOrEmpty
    }
}
