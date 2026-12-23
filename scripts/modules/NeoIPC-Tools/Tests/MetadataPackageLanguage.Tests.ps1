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
        It 'reads the languages in the order the file gives them, each with its DHIS2 locale' {
            $dir = New-TestMetadataDirectory -Name 'list-two' -LanguageList "languages:`n  uk: uk_UA`n  de: de`n"
            $languages = Read-NeoIPCMetadataPackageLanguage -MetadataDirectory $dir
            @($languages.Keys | ForEach-Object { "$_=$($languages[$_])" }) | Should -BeExactly @('uk=uk_UA', 'de=de')
            $languages.Contains('DE') | Should -BeFalse -Because 'DHIS2 tells locales apart by case'
        }
        It 'reads none from an empty table, and none where the directory has no file' {
            (Read-NeoIPCMetadataPackageLanguage -MetadataDirectory (New-TestMetadataDirectory -Name 'list-empty' -LanguageList "languages: {}`n")).Count | Should -Be 0
            (Read-NeoIPCMetadataPackageLanguage -MetadataDirectory (New-TestMetadataDirectory -Name 'list-none')).Count | Should -Be 0
        }
        It 'takes a catalogue that names a region or a script, under a locale DHIS2 can register' {
            $dir = New-TestMetadataDirectory -Name 'list-variants' -LanguageList "languages:`n  pt_BR: pt_BR`n  zh_Hans: zh_CN`n  ne: ne`n"
            $languages = Read-NeoIPCMetadataPackageLanguage -MetadataDirectory $dir
            @($languages.Keys | ForEach-Object { "$_=$($languages[$_])" }) | Should -BeExactly @('pt_BR=pt_BR', 'zh_Hans=zh_CN', 'ne=ne')
        }
        It 'refuses <Case>' -ForEach @(
            @{ Case = 'a file without the table'; Text = "locales:`n  de: de`n"; Says = "*'languages'*" }
            @{ Case = 'another key beside the table'; Text = "languages:`n  de: de`nlanguage: uk`n"; Says = "*'language'*" }
            @{ Case = 'a list of languages without their locales'; Text = "languages:`n  - de`n"; Says = '*table*' }
            @{ Case = 'a single language that is no table'; Text = "languages: de`n"; Says = '*table*' }
            @{ Case = 'the table left blank'; Text = "languages:`n"; Says = '*table*' }
            @{ Case = 'an empty file'; Text = "# nothing`n"; Says = "*'languages'*" }
            @{ Case = 'a catalogue in capitals'; Text = "languages:`n  DE: de`n"; Says = "*'DE'*" }
            @{ Case = 'a language tag with a hyphen, which no catalogue carries'; Text = "languages:`n  pt-BR: pt_BR`n"; Says = "*'pt-BR'*" }
            @{ Case = 'English, the language the package is written in'; Text = "languages:`n  en: en_GB`n"; Says = "*'en'*" }
            @{ Case = 'a language twice'; Text = "languages:`n  de: de`n  uk: uk_UA`n  de: de_AT`n"; Says = '*de*' }
            @{ Case = 'a language without a locale'; Text = "languages:`n  de:`n"; Says = "*'de'*locale*" }
            # NEOIPC-COMPAT(dhis2-locale-country): see $NeoIPCDhis2InitialLocales in Private/MetadataPackageLanguage.ps1
            @{ Case = 'a locale that DHIS2 up to 2.41 registers only with a country'; Text = "languages:`n  uk: uk`n"; Says = "*'uk'*country*uk_UA*" }
            @{ Case = 'a locale whose country does not exist'; Text = "languages:`n  uk: uk_UK`n"; Says = "*'uk_UK'*" }
            @{ Case = 'a locale spelled as a language tag'; Text = "languages:`n  uk: uk-UA`n"; Says = "*'uk-UA'*" }
            @{ Case = 'a locale in capitals'; Text = "languages:`n  de: DE`n"; Says = "*'DE'*" }
            @{ Case = 'a language of three letters as a locale, which DHIS2 does not know'; Text = "languages:`n  fil: fil_PH`n"; Says = "*'fil_PH'*" }
            @{ Case = 'English as a locale, which would replace the package''s own texts'; Text = "languages:`n  de: en`n"; Says = "*'en'*" }
            @{ Case = 'two catalogues under one locale'; Text = "languages:`n  pt: pt`n  pt_BR: pt`n"; Says = "*'pt'*" }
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

        It 'carries the listed languages and no other, whatever catalogues there are, each under its DHIS2 locale' {
            $dir = New-TestMetadataDirectory -Name 'pkg-de-uk' -LanguageList "languages:`n  uk: uk_UA`n  de: de`n"
            $package = (New-NeoIPCMetadataPackage -MetadataDirectory $dir -PoDirectory $twoLanguages @build).Package
            Get-TestTranslation $package | Should -BeExactly @(
                'de/NAME=DE Fever', 'de/SHORT_NAME=DE Fever short', 'de/DESCRIPTION=DE Fever above 38 degrees',
                'uk_UA/NAME=UK Fever', 'uk_UA/SHORT_NAME=UK Fever short', 'uk_UA/DESCRIPTION=UK Fever above 38 degrees')
            Get-TestTranslation $package 'userRoles' | Should -BeExactly @('de/NAME=DE Reports', 'uk_UA/NAME=UK Reports')
            $warned | Should -BeNullOrEmpty -Because 'both languages are finished'
        }
        It 'carries no translation where the table is empty or absent' {
            foreach ($dir in (New-TestMetadataDirectory -Name 'pkg-empty' -LanguageList "languages: {}`n"), (New-TestMetadataDirectory -Name 'pkg-absent')) {
                Get-TestTranslation (New-NeoIPCMetadataPackage -MetadataDirectory $dir -PoDirectory $twoLanguages @build).Package | Should -BeNullOrEmpty
            }
        }
        It 'takes -Language before the directory''s table, an empty one included' {
            $dir = New-TestMetadataDirectory -Name 'pkg-override' -LanguageList "languages:`n  de: de`n"
            @(Get-TestTranslation (New-NeoIPCMetadataPackage -MetadataDirectory $dir -PoDirectory $twoLanguages -Language @{ es = 'es' } @build).Package)[0] | Should -BeExactly 'es/NAME=ES Fever'
            Get-TestTranslation (New-NeoIPCMetadataPackage -MetadataDirectory $dir -PoDirectory $twoLanguages -Language @{} @build).Package | Should -BeNullOrEmpty
        }
        It 'refuses a -Language that names <Case>' -ForEach @(
            @{ Case = 'no catalogue'; Given = @{ DE = 'de' }; Says = "*-Language*'DE'*" }
            @{ Case = 'a locale DHIS2 cannot register'; Given = @{ uk = 'uk' }; Says = "*-Language*'uk'*" }
        ) {
            $dir = New-TestMetadataDirectory -Name "pkg-badcode-$([guid]::NewGuid().ToString('N'))"
            { New-NeoIPCMetadataPackage -MetadataDirectory $dir -PoDirectory $twoLanguages -Language $Given @build } | Should -Throw $Says
        }

        It 'leaves out <Case>, and says that it is <Says>' -ForEach @(
            @{ Case = 'an entry that needs editing'; Says = 'in need of editing'; Name = { Format-TestEntry 'NAME' 'Fever' 'DE Fever' -Fuzzy } }
            @{ Case = 'an empty entry'; Says = 'empty'; Name = { Format-TestEntry 'NAME' 'Fever' '' } }
            @{ Case = 'an entry of blanks alone'; Says = 'empty'; Name = { Format-TestEntry 'NAME' 'Fever' '  ' } }
            @{ Case = 'an entry the catalogue lacks'; Says = 'absent'; Name = { '' } }
            @{ Case = 'a translation of an earlier English text'; Says = 'made for another English text'; Name = { Format-TestEntry 'NAME' 'Feverish' 'DE Feverish' } }
            @{ Case = 'a translation of an English text that differed in case alone'; Says = 'made for another English text'; Name = { Format-TestEntry 'NAME' 'fever' 'DE fever' } }
        ) {
            $dir = New-TestMetadataDirectory -Name "pkg-open-$([guid]::NewGuid().ToString('N'))" -LanguageList "languages:`n  de: de`n"
            $rest = (Format-TestFinished 'DE').Replace((Format-TestEntry 'NAME' 'Fever' 'DE Fever'), (& $Name))
            $po = New-TestCatalogue -Name "po-open-$([guid]::NewGuid().ToString('N'))" -Metadata @{ de = $rest }
            $package = (New-NeoIPCMetadataPackage -MetadataDirectory $dir -PoDirectory $po @build).Package
            Get-TestTranslation $package | Should -Be @('de/SHORT_NAME=DE Fever short', 'de/DESCRIPTION=DE Fever above 38 degrees')
            @($warned).Count | Should -Be 1
            $line = "  metadata.de.po: 1 $Says, dataElements/NEOIPC_TEST_FEVER/NAME"
            "$warned" -split "`n" | Should -Contain 'de: 1 of 4 texts have no finished translation'
            "$warned" -split "`n" | Should -Contain $line
            $message = try { New-NeoIPCMetadataPackage -MetadataDirectory $dir -PoDirectory $po -RequireCompleteTranslation @build; '' } catch { $_.Exception.Message }
            $message -split "`n" | Should -Contain $line
            $message | Should -BeLike '*metadata/package-languages.yml*' -Because 'the reader has to find the list'
            $message | Should -BeLike '*Weblate*' -Because 'two of the three catalogues are finished there'
        }
        It 'takes a translation that reads like the English for finished, and carries none for it' {
            $dir = New-TestMetadataDirectory -Name 'pkg-same' -LanguageList "languages:`n  de: de`n"
            $same = (Format-TestFinished 'DE').Replace((Format-TestEntry 'NAME' 'Fever' 'DE Fever'), (Format-TestEntry 'NAME' 'Fever' 'Fever'))
            $po = New-TestCatalogue -Name 'po-same' -Metadata @{ de = $same }
            $package = (New-NeoIPCMetadataPackage -MetadataDirectory $dir -PoDirectory $po -RequireCompleteTranslation @build).Package
            Get-TestTranslation $package | Should -Be @('de/SHORT_NAME=DE Fever short', 'de/DESCRIPTION=DE Fever above 38 degrees')
            $warned | Should -BeNullOrEmpty
        }
        It 'names every unfinished language in one refusal' {
            $dir = New-TestMetadataDirectory -Name 'pkg-two-open' -LanguageList "languages:`n  de: de`n  uk: uk_UA`n"
            $po = New-TestCatalogue -Name 'po-two-open' -Metadata ([ordered]@{ de = ''; uk = (Format-TestEntry 'NAME' 'Fever' 'UK Fever') })
            $message = try { New-NeoIPCMetadataPackage -MetadataDirectory $dir -PoDirectory $po -RequireCompleteTranslation @build; '' } catch { $_.Exception.Message }
            $message | Should -BeLike '*de: 4 of 4 texts*'
            $message | Should -BeLike '*uk: 3 of 4 texts*'
        }

        It 'refuses a listed language of which the catalogue <Missing> is missing, required or not' -ForEach @(
            @{ Missing = 'metadata.de.po' }, @{ Missing = 'antibiotics.de.po' }, @{ Missing = 'infectious_agents.de.po' }
        ) {
            $dir = New-TestMetadataDirectory -Name "pkg-lacks-$Missing" -LanguageList "languages:`n  de: de`n"
            $po = New-TestCatalogue -Name "po-lacks-$Missing" -Metadata @{ de = (Format-TestFinished 'DE') }
            Remove-Item -LiteralPath (Join-Path $po $Missing)
            { New-NeoIPCMetadataPackage -MetadataDirectory $dir -PoDirectory $po @build } | Should -Throw "*$Missing*"
        }
        It 'refuses a catalogue whose file name differs from the language in case, on every file system' {
            $dir = New-TestMetadataDirectory -Name 'pkg-filecase' -LanguageList "languages:`n  de: de`n"
            $po = New-TestCatalogue -Name 'po-filecase' -Metadata @{ DE = (Format-TestFinished 'DE') }
            { New-NeoIPCMetadataPackage -MetadataDirectory $dir -PoDirectory $po @build } | Should -Throw '*metadata.de.po*'
        }
        # Windows and macOS take the two file names for one.
        It 'takes no catalogue whose name differs from the language in case beside the language''s own' -Skip:($IsWindows -or $IsMacOS) {
            $dir = New-TestMetadataDirectory -Name 'pkg-twocases' -LanguageList "languages:`n  de: de`n"
            $po = New-TestCatalogue -Name 'po-twocases' -Metadata @{ de = (Format-TestFinished 'DE') }
            Write-TestText (Join-Path $po 'metadata.DE.po') (Format-TestFinished 'OTHER')
            Get-TestTranslation (New-NeoIPCMetadataPackage -MetadataDirectory $dir -PoDirectory $po @build).Package |
                Should -BeExactly @('de/NAME=DE Fever', 'de/SHORT_NAME=DE Fever short', 'de/DESCRIPTION=DE Fever above 38 degrees')
        }
    }

    Describe 'New-NeoIPCMetadataPackage: the option names and their completeness, from the lists of the repository' {
        BeforeAll {
            # The build with the option domains. German has every text of the two lists but four, Spanish every one, but
            # Spanish is not listed.
            $antibiotics = @(Get-NeoIPCAntibioticTranslationString -ExcludeListElement | ForEach-Object { $_ })
            $agents = @(Get-NeoIPCInfectiousAgentTranslationString)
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
            $dir = New-TestMetadataDirectory -Name 'pkg-lists' -LanguageList "languages:`n  de: de`n"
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
            $lines | Should -Contain "  antibiotics.de.po: 1 empty, $($antibiotics[-1] -replace '\s+', ' ')"
            $lines | Should -Contain "  infectious_agents.de.po: 2 absent and 1 in need of editing, $($agents[-3]); $($agents[-2]); $($agents[-1])"
        }
        It 'as a release, refuses the language whose lists are not finished, and builds the one whose lists are, under its locale' {
            $release = @{ MetadataDirectory = $dir; PoDirectory = $po; RequireCompleteTranslation = $true; PassThru = $true; WarningAction = 'SilentlyContinue' }
            { New-NeoIPCMetadataPackage @release } | Should -Throw '*  antibiotics.de.po: 1 empty*infectious_agents.de.po: 2 absent*'
            $spanish = (New-NeoIPCMetadataPackage @release -Language @{ es = 'es_ES' }).Package
            foreach ($type in 'options', 'optionGroups', 'optionGroupSets', 'dataElements') {
                @($spanish[$type] | Where-Object { $_.Contains('translations') } | ForEach-Object { $_['translations'] } | ForEach-Object { $_['locale'] } | Select-Object -Unique) |
                    Should -BeExactly @('es_ES') -Because "$type take the locale the table gives, not the catalogue's name"
            }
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
            $noCatalogue = New-TestMetadataDirectory -Name 'dictionary' -LanguageList "languages:`n  dz: dz`n"
            { New-NeoIPCMetadataPackage -MetadataDirectory $noCatalogue -SkipGeneration } | Should -Throw '*metadata.dz.po*'
            $message = try { Export-NeoIPCDataDictionary -MetadataDirectory $noCatalogue -OutputDirectory (Join-Path $TestDrive 'dictionary-out') -Format Csv; '' } catch { $_.Exception.Message }
            $message | Should -Not -BeLike '*dz.po*'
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
            @{ Given = 'de'; Language = @{ de = 'de' }; Expected = @('de') }
            @{ Given = 'es, as es_ES,'; Language = @{ es = 'es_ES' }; Expected = @('es_ES') }
            @{ Given = 'none'; Language = @{}; Expected = @() }
            @{ Given = 'in capitals, no language of the catalogues,'; Language = @{ DE = 'de' }; Expected = @() }
        ) {
            $options = (New-NeoIPCPathogenOptionSet @agents -PoDirectory $po -Language $Language)['options']
            & $languagesOf @($options | Where-Object { $_['code'] -ceq '11' })[0] | Should -Be $Expected
        }
        It 'infectious agents: without -Language, every catalogue counts' {
            $options = (New-NeoIPCPathogenOptionSet @agents -PoDirectory $po)['options']
            & $languagesOf @($options | Where-Object { $_['code'] -ceq '11' })[0] | Should -Be @('de', 'es')
        }
        It 'antibiotics: -Language takes the named catalogues under their locales, an empty one none, and its absence all' {
            $locales = { param($Arguments) @((Get-NeoIPCAntibioticLocaleMap -PoDirectory $po @Arguments) | ForEach-Object { $_.Locale }) }
            & $locales @{ Language = @{ es = 'es_ES' } } | Should -BeExactly @('es_ES')
            & $locales @{ Language = @{} } | Should -BeNullOrEmpty
            & $locales @{} | Should -BeExactly @('de', 'es')
        }
        It 'takes a translation of blanks alone for none' {
            Write-TestText (Join-Path $TestDrive 'agents/blank/infectious_agents.de.po') "msgid `"Species`"`nmsgstr `"  `"`n`nmsgid `"Genus`"`nmsgstr `"Gattung`"`n"
            $options = (New-NeoIPCPathogenOptionSet @agents -PoDirectory (Join-Path $TestDrive 'agents/blank'))['options']
            & $languagesOf @($options | Where-Object { $_['code'] -ceq '11' })[0] | Should -BeNullOrEmpty
            & $languagesOf @($options | Where-Object { $_['code'] -ceq '10' })[0] | Should -BeExactly @('de')
        }
        It 'the texts the agents'' names are made of are the names, the ranks they show, and the word for a synonym' {
            # A synonym shows no rank, and "Unknown" is never shown.
            Get-NeoIPCInfectiousAgentTranslationString -Path $yaml | Should -Be @('Escherichia', 'Genus', 'Escherichia coli', 'Species', 'Bacterium coli', 'synonym', 'Unidentifiable organism')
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
            $open | ForEach-Object { "$($_.Language)|$($_.Catalogue)|$($_.Text)|$($_.Reason)" } |
                Should -BeExactly @('de|antibiotics.de.po|Access|in need of editing', 'de|infectious_agents.de.po|Genus|absent')
        }
        It 'counts a catalogue''s texts by reason, names the first five, and counts the others' {
            $finding = @('uk', 'de' | ForEach-Object {
                    $language = $_
                    1..7 | ForEach-Object { [pscustomobject]@{ Language = $language; Catalogue = "metadata.$language.po"; Text = "text  $_"; Reason = @('empty', 'absent', 'in need of editing')[$_ % 3] } }
                }) | Where-Object { $_.Language -ceq 'de' -or $_.Text -ceq 'text  1' }
            Format-NeoIPCUnfinishedPackageTranslation -Finding $finding -Total 20 | Should -BeExactly (@(
                    'de: 7 of 20 texts have no finished translation'
                    '  metadata.de.po: 3 absent, 2 empty, and 2 in need of editing, text 1; text 2; text 3; text 4; text 5; and 2 more'
                    'uk: 1 of 20 texts have no finished translation'
                    '  metadata.uk.po: 1 absent, text 1') -join "`n")
        }
    }

    Describe 'Two options of one option set under one translated name' {
        # Tracker Capture finds an option's code by the name it shows and takes the first (OptionSetService.getCode in
        # d2-tracker/dhis2.angular.services.js), so the second option would be stored as the first.
        BeforeAll {
            function New-TestOptionDirectory([string]$Name) {
                # Two option sets of two options each, and the directory's own objects.
                $dir = New-TestMetadataDirectory -Name $Name -LanguageList "languages:`n  de: de`n  uk: uk_UA`n"
                Write-TestText (Join-Path $dir 'common/optionSets.csv') "id,code,name,valueType,version,options,sharing`nosColour001,TEST_COLOUR,Colours,TEXT,1,opRed000001 opCrimson01,`nosFruit0001,TEST_FRUIT,Fruits,TEXT,1,opCherry001 opApple0001,`n"
                Write-TestText (Join-Path $dir 'common/options.csv') "id,code,name,sortOrder,optionSet,sharing`nopRed000001,R,Red,1,osColour001,`nopCrimson01,C,Crimson,2,osColour001,`nopCherry001,K,Cherry,1,osFruit0001,`nopApple0001,A,Apple,2,osFruit0001,`n"
                $dir
            }
            function Format-TestOptions([string]$Red, [string]$Crimson, [string]$Cherry) {
                # The finished texts of these sets and options, the names of three options as given.
                $entries = [ordered]@{
                    'optionSets/TEST_COLOUR/NAME' = 'Colours', 'Set 1'; 'optionSets/TEST_FRUIT/NAME' = 'Fruits', 'Set 2'
                    'options/TEST_COLOUR/R/NAME' = 'Red', $Red; 'options/TEST_COLOUR/C/NAME' = 'Crimson', $Crimson
                    'options/TEST_FRUIT/K/NAME' = 'Cherry', $Cherry; 'options/TEST_FRUIT/A/NAME' = 'Apple', 'Apfel'
                }
                -join ($entries.Keys | ForEach-Object { "`nmsgctxt `"$_`"`nmsgid `"$($entries[$_][0])`"`nmsgstr `"$($entries[$_][1])`"`n" })
            }
            $options = @{ SkipGeneration = $true; PassThru = $true; WarningAction = 'SilentlyContinue'; WarningVariable = 'sharedWarned' }
        }

        It 'stops a release and warns at any other build, naming the set, the name, and the codes, when <Case>' -ForEach @(
            @{ Case = 'two translations are alike'; Red = 'Rot'; Crimson = 'Rot'; Shown = 'Rot'; Complete = $true }
            @{ Case = 'a translation is another option''s English name, which stands for want of a translation'; Red = 'Crimson'; Crimson = ''; Shown = 'Crimson'; Complete = $false }
        ) {
            $dir = New-TestOptionDirectory "shared-$([guid]::NewGuid().ToString('N'))"
            $po = New-TestCatalogue -Name "po-shared-$([guid]::NewGuid().ToString('N'))" -Metadata @{
                de = (Format-TestFinished 'DE') + (Format-TestOptions $Red $Crimson 'Kirsche'); uk = (Format-TestFinished 'UK') + (Format-TestOptions 'One' 'Two' 'Three') }
            $null = New-NeoIPCMetadataPackage -MetadataDirectory $dir -PoDirectory $po @options
            $line = "de: TEST_COLOUR shows '$Shown' for R and C"
            "$($sharedWarned -join "`n")" -split "`n" | Should -Contain $line
            $message = try { New-NeoIPCMetadataPackage -MetadataDirectory $dir -PoDirectory $po -RequireCompleteTranslation @options; '' } catch { $_.Exception.Message }
            $message -split "`n" | Should -Contain $line
            $message -split "`n" | Where-Object { $_ -clike '*TEST_FRUIT shows*' -or $_ -clike 'uk*shows*' } | Should -BeNullOrEmpty
            if ($Complete) { $message | Should -Not -BeLike '*no finished translation*' }
            else { $message | Should -BeLike '*no finished translation*' -Because 'one refusal names both problems' }
        }
        It 'lets options of different sets, and names that differ in case alone, share a name' {
            $dir = New-TestOptionDirectory 'shared-none'
            $po = New-TestCatalogue -Name 'po-shared-none' -Metadata @{
                de = (Format-TestFinished 'DE') + (Format-TestOptions 'Kirsche' 'kirsche' 'Kirsche'); uk = (Format-TestFinished 'UK') + (Format-TestOptions 'One' 'Two' 'Three') }
            { New-NeoIPCMetadataPackage -MetadataDirectory $dir -PoDirectory $po -RequireCompleteTranslation @options } | Should -Not -Throw
            $sharedWarned | Should -BeNullOrEmpty
        }
    }
}
