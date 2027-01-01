#Requires -Version 7.6

<#
.SYNOPSIS
    Tests the list of those who improved a translation, and how the localization hands it to the reports.

.DESCRIPTION
    Export-NeoIPCTranslatorList checks translators.yaml and writes its part on the reports to
    reports/common/translators.<language>.yaml. The first tests run it over invented lists, since a name is a person's;
    the others over the committed one and the steps of Invoke-Localization.ps1 that call it.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/TranslatorList.Tests.ps1
#>

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '../../../..')).Path
    Import-Module (Join-Path $PSScriptRoot '..' 'NeoIPC-Tools.psd1') -Force
    Import-Module powershell-yaml

    # The files written from a list with this text, by their names.
    function script:Get-Written {
        param([string]$Text, [switch]$Preview)
        $folder = (New-Item -ItemType Directory -Path (Join-Path $TestDrive (New-Guid))).FullName
        $list = Join-Path $folder 'translators.yaml'
        [System.IO.File]::WriteAllText($list, ($Text -replace "`r`n", "`n"))
        $out = (New-Item -ItemType Directory -Path (Join-Path $folder 'out')).FullName
        $records = @(Export-NeoIPCTranslatorList -Path $list -ReportDirectory $out -WhatIf:$Preview)
        [pscustomobject]@{ Records = $records; Files = @(Get-ChildItem -LiteralPath $out -File) }
    }
}

Describe 'Export-NeoIPCTranslatorList' {
    Context 'over invented lists' {
        It 'writes a file for each language, with the names as they stand and in their order' {
            $written = Get-Written @'
reports:
  de:
    improved_by_people: true
    contributors: ["Zoë \"Zo\" Müller", "a_pseudonym*", Анна Приклад]
  sv:
    improved_by_people: true
    contributors: []
  fr:
    improved_by_people: false
'@
            $written.Files.Name | Sort-Object | Should -BeExactly @('translators.de.yaml', 'translators.fr.yaml', 'translators.sv.yaml')
            $read = @{}
            foreach ($file in $written.Files) { $read[$file.Name] = Get-Content -Raw -LiteralPath $file.FullName | ConvertFrom-Yaml -Ordered }
            $read['translators.de.yaml']['improved_by_people'] | Should -BeTrue
            @($read['translators.de.yaml']['contributors']) | Should -BeExactly @('Zoë "Zo" Müller', 'a_pseudonym*', 'Анна Приклад')
            $read['translators.sv.yaml']['improved_by_people'] | Should -BeTrue
            @($read['translators.sv.yaml']['contributors']).Count | Should -Be 0
            $read['translators.fr.yaml']['improved_by_people'] | Should -BeExactly $false
            @($read['translators.fr.yaml']['contributors']).Count | Should -Be 0

            $written.Records.Language | Should -BeExactly @('de', 'sv', 'fr')
            $written.Records.ImprovedByPeople | Should -Be @($true, $true, $false)
            $written.Records.Names | Should -Be @(3, 0, 0)
            # Every file is in the portable subset of YAML, with LF and without a byte order mark.
            foreach ($file in $written.Files) {
                $bytes = [System.IO.File]::ReadAllBytes($file.FullName)
                $bytes | Should -Not -Contain 13
                $bytes[0] | Should -Be 0x23
                & (Get-Module NeoIPC-Tools) { param($Text) Get-NeoIPCYamlPortabilityFinding -Text $Text } (Get-Content -Raw -LiteralPath $file.FullName) |
                    Should -BeNullOrEmpty
            }
        }

        It 'writes nothing with -WhatIf' {
            $written = Get-Written -Preview "reports:`n  de:`n    improved_by_people: false`n"
            $written.Records.Language | Should -BeExactly 'de'
            $written.Files | Should -BeNullOrEmpty
        }

        It 'takes 10 names and refuses 11, for which a place has to be found' {
            $ten, $eleven = foreach ($count in 10, 11) {
                $names = (1..$count | ForEach-Object { "Name $_" }) -join ', '
                "reports:`n  de:`n    improved_by_people: true`n    contributors: [$names]`n"
            }
            (Get-Written $ten).Records.Names | Should -Be 10
            { Get-Written $eleven } | Should -Throw '*11 names*10*'
        }

        It 'refuses <Case>, and writes no file' -ForEach @(
            @{ Case = 'a name under false'; Entry = '{ improved_by_people: false, contributors: [A Name] }'; Says = '*de*improved_by_people*false*' }
            @{ Case = 'an empty list under false'; Entry = '{ improved_by_people: false, contributors: [] }'; Says = '*de*improved_by_people*false*' }
            @{ Case = 'a language that does not say whether people improved it'; Entry = '{ contributors: [A Name] }'; Says = '*de*improved_by_people*' }
            @{ Case = 'people without a list of names'; Entry = '{ improved_by_people: true }'; Says = '*de*contributors*' }
            @{ Case = 'people said by a text'; Entry = '{ improved_by_people: "true", contributors: [] }'; Says = '*de*improved_by_people*' }
            @{ Case = 'an address beside a name'; Entry = '{ improved_by_people: true, contributors: ["A Name <a.name@example.org>"] }'; Says = '*de*address*' }
            @{ Case = 'an address in place of a name'; Entry = '{ improved_by_people: true, contributors: [a.name@example.org] }'; Says = '*de*address*' }
            @{ Case = 'a web address'; Entry = '{ improved_by_people: true, contributors: ["https://example.org/a"] }'; Says = '*de*address*' }
            @{ Case = 'an empty name'; Entry = '{ improved_by_people: true, contributors: [" "] }'; Says = '*de*empty*' }
            @{ Case = 'a name on two lines'; Entry = '{ improved_by_people: true, contributors: ["A\nName"] }'; Says = '*de*control character*' }
            @{ Case = 'a name twice'; Entry = '{ improved_by_people: true, contributors: [A Name, B Name, A Name] }'; Says = '*de*twice*' }
            @{ Case = 'a single name that is no list'; Entry = '{ improved_by_people: true, contributors: A Name }'; Says = '*de*contributors*' }
            @{ Case = 'another detail of a person'; Entry = '{ improved_by_people: true, contributors: [{ name: A Name, agreed: "2027-01-01" }] }'; Says = '*de*contributors*' }
            @{ Case = 'an unknown key'; Entry = '{ improved_by_people: true, contributors: [], agreed: "2027-01-01" }'; Says = '*de*agreed*' }
        ) {
            $folder = (New-Item -ItemType Directory -Path (Join-Path $TestDrive (New-Guid))).FullName
            $list = Join-Path $folder 'translators.yaml'
            # The sound language stands first, so that nothing is written before the whole list is checked.
            [System.IO.File]::WriteAllText($list, "reports:`n  fr:`n    improved_by_people: false`n  de: $Entry`n")
            { Export-NeoIPCTranslatorList -Path $list -ReportDirectory $folder } | Should -Throw $Says
            (Get-ChildItem -LiteralPath $folder).Name | Should -BeExactly 'translators.yaml'
        }

        It 'does not repeat an address in what it says' {
            $text = "reports:`n  de:`n    improved_by_people: true`n    contributors: ['A Name <a.name@example.org>']`n"
            $refusal = { Get-Written $text } | Should -Throw -PassThru
            $refusal.Exception.Message | Should -Match 'address'
            $refusal.Exception.Message | Should -Not -Match 'example\.org'
        }

        It 'refuses <Case>' -ForEach @(
            @{ Case = 'a product whose documents print no names'; Text = "reports: {}`ndocumentation: {}`n"; Says = '*documentation*' }
            @{ Case = 'a list without the reports'; Text = "{}`n"; Says = '*reports*' }
            @{ Case = 'a language in capitals'; Text = "reports:`n  DE:`n    improved_by_people: false`n"; Says = '*DE*' }
            @{ Case = 'English, from which the others are translated'; Text = "reports:`n  en:`n    improved_by_people: false`n"; Says = '*en*' }
            @{ Case = 'a value that readers of YAML take for different things'; Text = "reports:`n  de:`n    improved_by_people: yes`n    contributors: []`n"; Says = '*yes*' }
        ) {
            { Get-Written $Text } | Should -Throw $Says
        }
    }

    Context 'over the committed list' {
        It 'has an entry for each language in which a report comes, and for no other' {
            $out = (New-Item -ItemType Directory -Path (Join-Path $TestDrive 'committed')).FullName
            $written = @(Export-NeoIPCTranslatorList -ReportDirectory $out)
            $languages = Get-ChildItem -Path (Join-Path $script:repoRoot 'reports') -Directory |
                ForEach-Object { Get-ChildItem -LiteralPath $_.FullName -Filter "$($_.Name).*.qmd" } |
                ForEach-Object { $_.BaseName.Split('.')[1] } | Sort-Object -Unique
            $languages | Should -Contain 'de'
            $written.Language | Sort-Object | Should -BeExactly $languages
        }
    }

    Context 'in the localization pipeline' {
        It 'takes its step with <Arguments>' -ForEach @(
            @{ Arguments = '-Update -NonInteractive' }
            @{ Arguments = '-Update -Config reports -NonInteractive' }
            @{ Arguments = '-Render -Config reports' }
        ) {
            $said = & pwsh -NoProfile -NonInteractive -Command "& '$(Join-Path $script:repoRoot 'scripts' 'Invoke-Localization.ps1')' $Arguments -DryRun" *>&1
            $said | Out-String | Should -Match 'Export-NeoIPCTranslatorList'
        }

        It 'has git ignore the files, which are build output, and keep the list' {
            git -C $script:repoRoot check-ignore --quiet -- 'reports/common/translators.de.yaml'
            $LASTEXITCODE | Should -Be 0
            git -C $script:repoRoot check-ignore --quiet -- 'translators.yaml'
            $LASTEXITCODE | Should -Be 1
        }
    }
}
