#Requires -Version 7.6

<#
.SYNOPSIS
    Pester v6 tests for the languages a metadata package carries: the list in metadata/package-languages.yml, which
    translations reach the package, and what happens to a language that is not finished.
.DESCRIPTION
    Run: Invoke-Pester ./scripts/modules/NeoIPC-Tools/Tests/MetadataPackageLanguage.Tests.ps1
#>

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '..') -Force

InModuleScope 'NeoIPC-Tools' {
    BeforeAll {
        $utf8NoBom = [System.Text.UTF8Encoding]::new($false)

        function Write-TestText([string]$Path, [string]$Text) {
            $parent = Split-Path -Parent $Path
            if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
            [System.IO.File]::WriteAllText($Path, ($Text -replace "`r`n", "`n"), $utf8NoBom)
        }

        function New-TestMetadataDirectory([string]$Name, [string]$LanguageList) {
            # The smallest directory the assembler reads: one data element with two texts, one user role, and the
            # sharing profile. $LanguageList is the text of package-languages.yml; without it, the file is absent.
            $dir = Join-Path $TestDrive $Name
            Write-TestText (Join-Path $dir 'common/userRoles.csv') "id,code,name,sharing`nroleBase001,NEOIPC_REPORTS,Reports,`n"
            Write-TestText (Join-Path $dir 'common/sharing.yaml') "PUBLIC_READ:`n  public: `"r-------`"`n"
            Write-TestText (Join-Path $dir 'common/dataElements.csv') "id,code,name,shortName,description`ndeFever0001,NEOIPC_TEST_FEVER,Fever,Fever short,Fever above 38 degrees`n"
            if ($PSBoundParameters.ContainsKey('LanguageList')) { Write-TestText (Join-Path $dir 'package-languages.yml') $LanguageList }
            $dir
        }

        function New-TestCatalogue([string]$Name, [System.Collections.IDictionary]$Metadata) {
            # A po/ directory with one metadata catalogue per language of $Metadata, language -> its entries as text, and
            # an empty catalogue of the two lists beside it.
            $dir = Join-Path $TestDrive $Name
            foreach ($language in $Metadata.Keys) {
                $header = "msgid `"`"`nmsgstr `"`"`n`"Language: $language\n`"`n"
                Write-TestText (Join-Path $dir "metadata.$language.po") ($header + $Metadata[$language])
                Write-TestText (Join-Path $dir "antibiotics.$language.po") $header
                Write-TestText (Join-Path $dir "infectious_agents.$language.po") $header
            }
            $dir
        }

        function Format-TestEntry([string]$Token, [string]$English, [string]$Translation, [switch]$Fuzzy) {
            "`n$(if ($Fuzzy) { "#, fuzzy`n" })msgctxt `"dataElements/NEOIPC_TEST_FEVER/$Token`"`nmsgid `"$English`"`nmsgstr `"$Translation`"`n"
        }

        # Every text of the test directory's two objects, finished in one language.
        function Format-TestFinished([string]$Prefix) {
            (Format-TestEntry 'NAME' 'Fever' "$Prefix Fever") + (Format-TestEntry 'SHORT_NAME' 'Fever short' "$Prefix Fever short") +
            (Format-TestEntry 'DESCRIPTION' 'Fever above 38 degrees' "$Prefix Fever above 38 degrees") +
            "`nmsgctxt `"userRoles/NEOIPC_REPORTS/NAME`"`nmsgid `"Reports`"`nmsgstr `"$Prefix Reports`"`n"
        }

        function Get-TestTranslation($Package, [string]$Type = 'dataElements') {
            # locale/PROPERTY=value of the type's one object, in the order the package gives them.
            $object = @($Package[$Type])[0]
            @(if ($object.Contains('translations')) { $object['translations'] | ForEach-Object { "$($_['locale'])/$($_['property'])=$($_['value'])" } })
        }
    }

    Describe 'Read-NeoIPCMetadataPackageLanguage (metadata/package-languages.yml)' {
        It 'reads the languages in the order the file gives them' {
            $dir = New-TestMetadataDirectory -Name 'list-two' -LanguageList "languages:`n  - uk`n  - de`n"
            Read-NeoIPCMetadataPackageLanguage -MetadataDirectory $dir | Should -Be @('uk', 'de')
        }
        It 'reads none from an empty list, and none where the directory has no file' {
            @(Read-NeoIPCMetadataPackageLanguage -MetadataDirectory (New-TestMetadataDirectory -Name 'list-empty' -LanguageList "languages: []`n")).Count | Should -Be 0
            @(Read-NeoIPCMetadataPackageLanguage -MetadataDirectory (New-TestMetadataDirectory -Name 'list-none')).Count | Should -Be 0
        }
        It 'refuses <Case>' -ForEach @(
            @{ Case = 'a file without the list'; Text = "locales:`n  - de`n"; Says = "*'languages'*" }
            @{ Case = 'another key beside the list'; Text = "languages:`n  - de`nlanguage: uk`n"; Says = "*'language'*" }
            @{ Case = 'a single language that is no list'; Text = "languages: de`n"; Says = '*list*' }
            @{ Case = 'the list left blank'; Text = "languages:`n"; Says = '*list*' }
            @{ Case = 'an empty file'; Text = "# nothing`n"; Says = "*'languages'*" }
            @{ Case = 'a code in capitals, which DHIS2 takes for another language'; Text = "languages:`n  - DE`n"; Says = "*'DE'*" }
            @{ Case = 'a language tag with a hyphen, which no catalogue carries'; Text = "languages:`n  - pt-BR`n"; Says = "*'pt-BR'*" }
            @{ Case = 'a code with a script, which DHIS2 does not read in that form'; Text = "languages:`n  - zh_Hans`n"; Says = "*'zh_Hans'*script*" }
            @{ Case = 'English, the language the package is written in'; Text = "languages:`n  - en`n"; Says = "*'en'*" }
            @{ Case = 'a language twice'; Text = "languages:`n  - de`n  - uk`n  - de`n"; Says = "*'de'*twice*" }
        ) {
            $dir = New-TestMetadataDirectory -Name "refuse-$([guid]::NewGuid().ToString('N'))" -LanguageList $Text
            { Read-NeoIPCMetadataPackageLanguage -MetadataDirectory $dir } | Should -Throw $Says
        }
        It 'the repository''s own list is there and readable' {
            $metadata = Join-Path $script:NeoIPCRepoRoot 'metadata'
            Test-Path -LiteralPath (Join-Path $metadata 'package-languages.yml') | Should -BeTrue
            { Read-NeoIPCMetadataPackageLanguage -MetadataDirectory $metadata } | Should -Not -Throw
        }
    }

    Describe 'New-NeoIPCMetadataPackage: the languages of a package' {
        BeforeAll {
            $build = @{ SkipGeneration = $true; PassThru = $true; WarningAction = 'SilentlyContinue'; WarningVariable = 'warned' }
            $twoLanguages = New-TestCatalogue -Name 'po-two' -Metadata ([ordered]@{ de = (Format-TestFinished 'DE'); uk = (Format-TestFinished 'UK'); es = (Format-TestFinished 'ES') })
        }

        It 'carries the listed languages and no other, whatever catalogues there are' {
            $dir = New-TestMetadataDirectory -Name 'pkg-de-uk' -LanguageList "languages:`n  - uk`n  - de`n"
            $package = (New-NeoIPCMetadataPackage -MetadataDirectory $dir -PoDirectory $twoLanguages @build).Package
            Get-TestTranslation $package | Should -Be @(
                'de/NAME=DE Fever', 'de/SHORT_NAME=DE Fever short', 'de/DESCRIPTION=DE Fever above 38 degrees',
                'uk/NAME=UK Fever', 'uk/SHORT_NAME=UK Fever short', 'uk/DESCRIPTION=UK Fever above 38 degrees')
            Get-TestTranslation $package 'userRoles' | Should -Be @('de/NAME=DE Reports', 'uk/NAME=UK Reports')
            $warned | Should -BeNullOrEmpty -Because 'both languages are finished'
        }
        It 'carries no translation where the list is empty or absent' {
            foreach ($dir in (New-TestMetadataDirectory -Name 'pkg-empty' -LanguageList "languages: []`n"), (New-TestMetadataDirectory -Name 'pkg-absent')) {
                Get-TestTranslation (New-NeoIPCMetadataPackage -MetadataDirectory $dir -PoDirectory $twoLanguages @build).Package | Should -BeNullOrEmpty
            }
        }
        It 'takes -Language before the directory''s list, an empty one included' {
            $dir = New-TestMetadataDirectory -Name 'pkg-override' -LanguageList "languages:`n  - de`n"
            @(Get-TestTranslation (New-NeoIPCMetadataPackage -MetadataDirectory $dir -PoDirectory $twoLanguages -Language es @build).Package)[0] | Should -BeExactly 'es/NAME=ES Fever'
            Get-TestTranslation (New-NeoIPCMetadataPackage -MetadataDirectory $dir -PoDirectory $twoLanguages -Language @() @build).Package | Should -BeNullOrEmpty
        }
        It 'refuses a -Language that is no language code' {
            $dir = New-TestMetadataDirectory -Name 'pkg-badcode'
            { New-NeoIPCMetadataPackage -MetadataDirectory $dir -PoDirectory $twoLanguages -Language 'DE' @build } | Should -Throw "*'DE'*"
        }

        It 'leaves out <Case>, and warns of it' -ForEach @(
            @{ Case = 'an entry that needs editing'; Name = { Format-TestEntry 'NAME' 'Fever' 'DE Fever' -Fuzzy } }
            @{ Case = 'an empty entry'; Name = { Format-TestEntry 'NAME' 'Fever' '' } }
            @{ Case = 'an entry the catalogue lacks'; Name = { '' } }
            @{ Case = 'a translation of an earlier English text'; Name = { Format-TestEntry 'NAME' 'Feverish' 'DE Feverish' } }
            @{ Case = 'a translation of an English text that differed in case alone'; Name = { Format-TestEntry 'NAME' 'fever' 'DE fever' } }
        ) {
            $dir = New-TestMetadataDirectory -Name "pkg-open-$([guid]::NewGuid().ToString('N'))" -LanguageList "languages:`n  - de`n"
            $rest = (Format-TestFinished 'DE').Replace((Format-TestEntry 'NAME' 'Fever' 'DE Fever'), (& $Name))
            $po = New-TestCatalogue -Name "po-open-$([guid]::NewGuid().ToString('N'))" -Metadata @{ de = $rest }
            $package = (New-NeoIPCMetadataPackage -MetadataDirectory $dir -PoDirectory $po @build).Package
            Get-TestTranslation $package | Should -Be @('de/SHORT_NAME=DE Fever short', 'de/DESCRIPTION=DE Fever above 38 degrees')
            @($warned).Count | Should -Be 1
            "$warned" | Should -BeLike '*de: 1 of 4 texts*metadata.de.po*dataElements/NEOIPC_TEST_FEVER/NAME*'
            { New-NeoIPCMetadataPackage -MetadataDirectory $dir -PoDirectory $po -RequireCompleteTranslation @build } |
                Should -Throw '*de: 1 of 4 texts*metadata.de.po*dataElements/NEOIPC_TEST_FEVER/NAME*'
        }
        It 'takes a translation that reads like the English for finished, and carries none for it' {
            $dir = New-TestMetadataDirectory -Name 'pkg-same' -LanguageList "languages:`n  - de`n"
            $same = (Format-TestFinished 'DE').Replace((Format-TestEntry 'NAME' 'Fever' 'DE Fever'), (Format-TestEntry 'NAME' 'Fever' 'Fever'))
            $po = New-TestCatalogue -Name 'po-same' -Metadata @{ de = $same }
            $package = (New-NeoIPCMetadataPackage -MetadataDirectory $dir -PoDirectory $po -RequireCompleteTranslation @build).Package
            Get-TestTranslation $package | Should -Be @('de/SHORT_NAME=DE Fever short', 'de/DESCRIPTION=DE Fever above 38 degrees')
            $warned | Should -BeNullOrEmpty
        }
        It 'names every unfinished language in one refusal' {
            $dir = New-TestMetadataDirectory -Name 'pkg-two-open' -LanguageList "languages:`n  - de`n  - uk`n"
            $po = New-TestCatalogue -Name 'po-two-open' -Metadata ([ordered]@{ de = ''; uk = (Format-TestEntry 'NAME' 'Fever' 'UK Fever') })
            $message = try { New-NeoIPCMetadataPackage -MetadataDirectory $dir -PoDirectory $po -RequireCompleteTranslation @build; '' } catch { $_.Exception.Message }
            $message | Should -BeLike '*de: 4 of 4 texts*'
            $message | Should -BeLike '*uk: 3 of 4 texts*'
        }

        It 'refuses a listed language of which the catalogue <Missing> is missing, required or not' -ForEach @(
            @{ Missing = 'metadata.de.po' }, @{ Missing = 'antibiotics.de.po' }, @{ Missing = 'infectious_agents.de.po' }
        ) {
            $dir = New-TestMetadataDirectory -Name "pkg-lacks-$Missing" -LanguageList "languages:`n  - de`n"
            $po = New-TestCatalogue -Name "po-lacks-$Missing" -Metadata @{ de = (Format-TestFinished 'DE') }
            Remove-Item -LiteralPath (Join-Path $po $Missing)
            { New-NeoIPCMetadataPackage -MetadataDirectory $dir -PoDirectory $po @build } | Should -Throw "*$Missing*"
        }
        It 'refuses a catalogue whose file name differs from the language in case, on every file system' {
            $dir = New-TestMetadataDirectory -Name 'pkg-filecase' -LanguageList "languages:`n  - de`n"
            $po = New-TestCatalogue -Name 'po-filecase' -Metadata @{ DE = (Format-TestFinished 'DE') }
            { New-NeoIPCMetadataPackage -MetadataDirectory $dir -PoDirectory $po @build } | Should -Throw '*metadata.de.po*'
        }
        # Windows and macOS take the two file names for one.
        It 'takes no catalogue whose name differs from the language in case beside the language''s own' -Skip:($IsWindows -or $IsMacOS) {
            $dir = New-TestMetadataDirectory -Name 'pkg-twocases' -LanguageList "languages:`n  - de`n"
            $po = New-TestCatalogue -Name 'po-twocases' -Metadata @{ de = (Format-TestFinished 'DE') }
            Write-TestText (Join-Path $po 'metadata.DE.po') (Format-TestFinished 'OTHER')
            Get-TestTranslation (New-NeoIPCMetadataPackage -MetadataDirectory $dir -PoDirectory $po @build).Package |
                Should -BeExactly @('de/NAME=DE Fever', 'de/SHORT_NAME=DE Fever short', 'de/DESCRIPTION=DE Fever above 38 degrees')
        }
    }

    Describe 'New-NeoIPCMetadataPackage: the option names and their completeness, from the lists of the repository' {
        BeforeAll {
            # The one build with the option domains. German has every text of the two lists but four, Spanish every one, but
            # Spanish is not listed.
            $antibiotics = @(Get-NeoIPCAntibioticTranslationString -ExcludeListElement | ForEach-Object { $_ })
            $agents = @(Get-NeoIPCPathogenTranslationString)
            $entries = {
                param([string[]]$Text, [string]$Prefix)
                -join ($Text | ForEach-Object { "`nmsgid `"$(ConvertTo-NeoIPCPoString $_)`"`nmsgstr `"$(ConvertTo-NeoIPCPoString "$Prefix $_")`"`n" })
            }
            $po = New-TestCatalogue -Name 'po-lists' -Metadata ([ordered]@{ de = (Format-TestFinished 'DE'); es = (Format-TestFinished 'ES') })
            # What is left open: of the antibiotics the last text empty, of the agents the last three absent, fuzzy, and
            # under an English that differs in case alone.
            Write-TestText (Join-Path $po 'antibiotics.de.po') ((& $entries $antibiotics[0..($antibiotics.Count - 2)] 'DE') + "`nmsgid `"$(ConvertTo-NeoIPCPoString $antibiotics[-1])`"`nmsgstr `"`"`n")
            Write-TestText (Join-Path $po 'infectious_agents.de.po') ((& $entries $agents[0..($agents.Count - 4)] 'DE') +
                "`n#, fuzzy`nmsgid `"$($agents[-2])`"`nmsgstr `"DE`"`n`nmsgid `"$($agents[-1].ToUpperInvariant())`"`nmsgstr `"DE`"`n")
            Write-TestText (Join-Path $po 'antibiotics.es.po') (& $entries $antibiotics 'ES')
            Write-TestText (Join-Path $po 'infectious_agents.es.po') (& $entries $agents 'ES')
            $dir = New-TestMetadataDirectory -Name 'pkg-lists' -LanguageList "languages:`n  - de`n"
            $package = (New-NeoIPCMetadataPackage -MetadataDirectory $dir -PoDirectory $po -PassThru -WarningVariable listsWarned -WarningAction SilentlyContinue).Package
            $setCode = @{}
            foreach ($set in $package['optionSets']) { $setCode[[string]$set['id']] = [string]$set['code'] }
        }

        It 'gives <Domain> their names in the listed language, and none in another' -ForEach @(
            @{ Domain = 'the infectious agents'; Type = 'options'; Set = 'NEOIPC_PATHOGENS' }
            @{ Domain = 'the antimicrobial substances'; Type = 'options'; Set = 'NEOIPC_ANTIMICROBIAL_SUBSTANCES' }
            @{ Domain = 'the antibiotic groups'; Type = 'optionGroups'; Set = 'NEOIPC_ANTIMICROBIAL_SUBSTANCES' }
            @{ Domain = 'the sets of antibiotic groups'; Type = 'optionGroupSets'; Set = 'NEOIPC_ANTIMICROBIAL_SUBSTANCES' }
        ) {
            $objects = @($package[$Type] | Where-Object { $setCode[[string]$_['optionSet']['id']] -ceq $Set })
            $objects.Count | Should -BeGreaterThan 0
            $names = @($objects | Where-Object { $_.Contains('translations') } | ForEach-Object { $_['translations'] } | Where-Object { $_['property'] -ceq 'NAME' })
            @($names | ForEach-Object { $_['locale'] } | Select-Object -Unique) | Should -BeExactly @('de')
            # At most the four texts left open can keep a name from its translation.
            $names.Count | Should -BeGreaterOrEqual ($objects.Count - 4)
        }
        It 'asks each list''s own catalogue for the texts of that list, and counts them all' {
            $total = 4 + $antibiotics.Count + $agents.Count
            @($listsWarned).Count | Should -Be 1
            $lines = "$listsWarned" -split "`n"
            $lines | Should -Contain "de: 4 of $total texts have no finished translation"
            $lines | Should -Contain "  antibiotics.de.po: 1, $($antibiotics[-1] -replace '\s+', ' ')"
            $lines | Should -Contain "  infectious_agents.de.po: 3, $($agents[-3]); $($agents[-2]); $($agents[-1])"
        }
        It 'asks for no label of the printed antibiotic list, which no package shows' {
            $labels = @(Import-Csv -LiteralPath (Join-Path $script:NeoIPCRepoRoot 'metadata/common/antibiotics/ListElements.csv') | ForEach-Object { $_.value })
            $labels.Count | Should -BeGreaterThan 0
            $antibiotics | Where-Object { $_ -cin $labels } | Should -BeNullOrEmpty
            @(Get-NeoIPCAntibioticTranslationString | ForEach-Object { $_ }) | Should -Be (@($antibiotics) + $labels) -Because 'the catalogue keeps them'
        }
        It 'the data dictionary reads no language, since it is English' {
            # The list names a language without catalogues, which a package that reads it refuses at once. The dictionary
            # gets past that and stops only where this small directory has no form to document.
            $noCatalogue = New-TestMetadataDirectory -Name 'dictionary' -LanguageList "languages:`n  - xx`n"
            { New-NeoIPCMetadataPackage -MetadataDirectory $noCatalogue -SkipGeneration } | Should -Throw '*metadata.xx.po*'
            $message = try { Export-NeoIPCDataDictionary -MetadataDirectory $noCatalogue -OutputDirectory (Join-Path $TestDrive 'dictionary-out') -Format Csv; '' } catch { $_.Exception.Message }
            $message | Should -Not -BeLike '*xx.po*'
        }
    }

    Describe 'The option names of a package: the listed languages alone' {
        BeforeAll {
            $yaml = Join-Path $TestDrive 'agents/agents.yaml'
            Write-TestText $yaml @'
Hierarchies:
  - Id: 10
    Name: Escherichia
    ConceptType: Genus
    Children:
      - Id: 11
        Name: Escherichia coli
        ConceptType: Species
        Synonyms:
          - Id: 12
            Name: Bacterium coli
            ConceptType: Species
      - Id: 13
        Name: Unidentifiable organism
        ConceptType: Unknown
'@
            Write-TestText (Join-Path $TestDrive 'agents/uids.csv') "id,uid`n10,optAgent010`n11,optAgent011`n12,optAgent012`n13,optAgent013`n"
            $agents = @{ Path = $yaml; UidSidecarPath = (Join-Path $TestDrive 'agents/uids.csv') }
            $po = Join-Path $TestDrive 'agents/po'
            Write-TestText (Join-Path $po 'infectious_agents.de.po') "msgid `"Species`"`nmsgstr `"Art`"`n"
            Write-TestText (Join-Path $po 'infectious_agents.es.po') "msgid `"Species`"`nmsgstr `"especie`"`n"
            Write-TestText (Join-Path $po 'antibiotics.de.po') "msgid `"Ampicillin`"`nmsgstr `"Ampicillin DE`"`n"
            Write-TestText (Join-Path $po 'antibiotics.es.po') "msgid `"Ampicillin`"`nmsgstr `"Ampicilina`"`n"
            $languagesOf = { param($Option) @(if ($Option.Contains('translations')) { $Option['translations'] | ForEach-Object { $_['locale'] } }) }
        }

        It 'infectious agents: -Language <Given> gives <Expected>' -ForEach @(
            @{ Given = 'de'; Language = @('de'); Expected = @('de') }
            @{ Given = 'none'; Language = @(); Expected = @() }
            @{ Given = 'in capitals, no language of the catalogues,'; Language = @('DE'); Expected = @() }
        ) {
            $options = (New-NeoIPCPathogenOptionSet @agents -PoDirectory $po -Language $Language)['options']
            & $languagesOf @($options | Where-Object { $_['code'] -ceq '11' })[0] | Should -Be $Expected
        }
        It 'infectious agents: without -Language, every catalogue counts' {
            $options = (New-NeoIPCPathogenOptionSet @agents -PoDirectory $po)['options']
            & $languagesOf @($options | Where-Object { $_['code'] -ceq '11' })[0] | Should -Be @('de', 'es')
        }
        It 'antibiotics: -Language takes the named catalogues, an empty one none, and its absence all' {
            $locales = { param($Arguments) @((Get-NeoIPCAntibioticLocaleMap -PoDirectory $po @Arguments) | ForEach-Object { $_.Locale }) }
            & $locales @{ Language = @('es') } | Should -Be @('es')
            & $locales @{ Language = @() } | Should -BeNullOrEmpty
            & $locales @{} | Should -Be @('de', 'es')
        }
        It 'the texts the agents'' names are made of are the names, the ranks they show, and the word for a synonym' {
            # A synonym shows no rank, and "Unknown" is never shown.
            Get-NeoIPCPathogenTranslationString -Path $yaml | Should -Be @('Escherichia', 'Genus', 'Escherichia coli', 'Species', 'Bacterium coli', 'synonym', 'Unidentifiable organism')
        }
    }

    Describe 'Get-NeoIPCUnfinishedPackageTranslation: the two lists' {
        It 'asks each list''s catalogue for every text of the list' {
            $po = Join-Path $TestDrive 'lists/po'
            Write-TestText (Join-Path $po 'metadata.de.po') "msgid `"`"`nmsgstr `"`"`n"
            Write-TestText (Join-Path $po 'antibiotics.de.po') "msgid `"Ampicillin`"`nmsgstr `"Ampicillin`"`n`n#, fuzzy`nmsgid `"Access`"`nmsgstr `"Zugang`"`n"
            Write-TestText (Join-Path $po 'infectious_agents.de.po') "msgid `"Species`"`nmsgstr `"Art`"`n"
            $open = @(Get-NeoIPCUnfinishedPackageTranslation -Language de -PoDirectory $po -Unit @() `
                    -AntibioticText @('Ampicillin', 'Access') -AgentText @('Species', 'Genus'))
            $open | ForEach-Object { "$($_.Language)|$($_.Catalogue)|$($_.Text)" } | Should -Be @('de|antibiotics.de.po|Access', 'de|infectious_agents.de.po|Genus')
        }
        It 'names the first five texts of a catalogue and counts the others' {
            $finding = @('uk', 'de' | ForEach-Object { $language = $_; 1..7 | ForEach-Object { [pscustomobject]@{ Language = $language; Catalogue = "metadata.$language.po"; Text = "text  $_" } } }) |
                Where-Object { $_.Language -ceq 'de' -or $_.Text -ceq 'text  1' }
            Format-NeoIPCUnfinishedPackageTranslation -Finding $finding -Total 20 | Should -BeExactly (@(
                    'de: 7 of 20 texts have no finished translation', '  metadata.de.po: 7, text 1; text 2; text 3; text 4; text 5; and 2 more',
                    'uk: 1 of 20 texts have no finished translation', '  metadata.uk.po: 1, text 1') -join "`n")
        }
    }
}
