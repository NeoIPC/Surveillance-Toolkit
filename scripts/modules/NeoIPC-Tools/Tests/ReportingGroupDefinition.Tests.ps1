#Requires -Version 7.6

<#
.SYNOPSIS
    Tests of Build-NeoIPCReportingGroupDefinition (Public/ReportingGroupDefinition.ps1), which writes the reporting
    classification as the AsciiDoc tables of the Core Protocol's appendix.

.DESCRIPTION
    The function is called through the module's export, as the protocol build calls it, on a small list,
    classification, and catalogue in TestDrive, and on the committed files. The tests read the fragment through
    Get-FragmentRow, which takes a tagged table apart into its rows and cells: the function writes one cell to a line
    and an empty line between rows, so the lines are its format, not a reading of AsciiDoc in general.

    The functions that write a text and a link as AsciiDoc (Private/AsciiDoc.ps1) are reached through InModuleScope;
    the Import-Module at file top runs during Pester's discovery phase, which InModuleScope requires.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/ReportingGroupDefinition.Tests.ps1
#>

Import-Module (Join-Path $PSScriptRoot '..') -Force

BeforeAll {
    Import-Module powershell-yaml -ErrorAction Stop

    # The MycoBank node's ConceptId and MycoBankNr differ, as they do in the committed list, and one member and one
    # assignment are NeoIPC's own.
    $script:ListYaml = @'
Metadata:
  UrlTemplates:
    LPSN: https://lpsn.dsmz.de/{0}
    MycoBank: https://www.mycobank.org/page/Mycobank%20%23/{0}
    NeoIPC: 'TODO: no address'
Hierarchies:
- Name: Bacteria
  ConceptType: Domain
  ConceptSource: LPSN
  ConceptId: domain/bacteria
  Children:
  - Id: 10
    Name: Staphylococcus
    ConceptType: Genus
    ConceptSource: LPSN
    ConceptId: genus/staphylococcus
  - Id: 11
    Name: Aerococcus
    ConceptType: Genus
    ConceptSource: LPSN
    ConceptId: genus/aerococcus
  - Id: 20
    Name: Klebsiella
    ConceptType: Genus
    ConceptSource: LPSN
    ConceptId: genus/klebsiella
  - Id: 30
    Name: Coryneform bacteria
    ConceptType: Group
    ConceptSource: NeoIPC
    ConceptId: 107
- Name: Eukaryota
  ConceptSource: NeoIPC
  ConceptId: 99
  Children:
  - Id: 40
    Name: Candida
    ConceptType: Genus
    ConceptSource: MycoBank
    ConceptId: 7001
    MycoBankNr: 8002
'@
    $script:ClassificationYaml = @'
Groups:
- Key: bacteria
  Name: Bacteria
  Definition: All bacteria.
  Evidence:
  - doi:10.2900/7455254
  Children:
  - Key: gram-positive
    Name: Gram-positive bacteria
    EcdcCategory: Gram-positive cocci
    Definition: Cocci and rods.
    Evidence:
    - doi:10.2900/7455254
    Children:
    - Key: cocci
      Name: Gram-positive cocci
      Definition: 'Such as *C*, _G_, a|b, {revnumber}, [x], <<y>>, and `z` & more.'
      Evidence:
      - doi:10.1016/S0723-2020(85)80051-5
      - PMID:9103613
      Members:
      - Name: Staphylococcus
        ConceptSource: LPSN
        ConceptId: genus/staphylococcus
        Evidence:
        - doi:10.1007/0-387-30745-1_38
        Reason: >-
          A reason nobody prints.
      - Name: Aerococcus
        ConceptSource: LPSN
        ConceptId: genus/aerococcus
        Evidence:
        - doi:10.2900/7455254
    - Key: rods
      Name: Gram-positive rods
      Evidence:
      - doi:10.2900/7455254
      Members:
      - Name: Coryneform bacteria
        ConceptSource: NeoIPC
        ConceptId: 107
        Evidence:
        - doi:10.2900/7455254
  - Key: enterobacterales
    Name: Enterobacterales
    EcdcCategory: Enterobacterales
    Definition: The order.
    Evidence:
    - doi:10.2900/7455254
    Members:
    - Name: Klebsiella
      ConceptSource: LPSN
      ConceptId: genus/klebsiella
      Evidence:
      - doi:10.2900/7455254
- Key: fungi
  Name: Fungi
  EcdcCategory: Fungi
  Definition: All fungi.
  Evidence:
  - doi:10.2900/7455254
  Members:
  - Name: Candida
    ConceptSource: MycoBank
    ConceptId: 7001
    Evidence:
    - doi:10.2900/7455254
Attributes:
- Key: gram-reaction
  Name: Gram reaction
  Values:
  - Key: positive
    Name: Gram-positive
  - Key: negative
    Name: Gram-negative
  Assignments:
  - Name: Bacteria
    ConceptSource: LPSN
    ConceptId: domain/bacteria
    Value: positive
    Evidence:
    - doi:10.2900/7455254
  - Name: Klebsiella
    ConceptSource: LPSN
    ConceptId: genus/klebsiella
    Value: negative
    Evidence:
    - PMID:9103613
    Reason: >-
      A reason nobody prints.
- Key: oxygen-requirement
  Name: Oxygen requirement
  Values:
  - Key: facultative
    Name: Facultatively anaerobic
  Assignments:
  - Name: Bacteria
    ConceptSource: LPSN
    ConceptId: domain/bacteria
    Value: facultative
    Evidence:
    - doi:10.2900/7455254
'@
    # Translated: Bacteria, the genus rank, All bacteria., Gram-negative; identical: Staphylococcus, Enterobacterales;
    # fuzzy: Fungi; every other label is missing.
    $script:Catalogue = @'
msgid ""
msgstr ""
"Language: de\n"

msgid "Bacteria"
msgstr "Bakterien"

msgid "Genus"
msgstr "Gattung"

msgid "All bacteria."
msgstr "Alle | Bakterien."

msgid "Gram-negative"
msgstr "Gramnegativ"

msgid "Staphylococcus"
msgstr "Staphylococcus"

msgid "Enterobacterales"
msgstr "Enterobacterales"

#, fuzzy
msgid "Fungi"
msgstr "Vielleicht Pilze"
'@

    function New-TestInput {
        # A new directory in TestDrive with the list, the classification, and the catalogue, each as given or changed.
        param([string]$List = $script:ListYaml, [string]$Classification = $script:ClassificationYaml, [string]$Catalogue = $script:Catalogue)
        $directory = Join-Path $TestDrive ([System.Guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $directory
        $encoding = [System.Text.UTF8Encoding]::new($false)
        $files = [pscustomobject]@{
            List           = Join-Path $directory 'list.yaml'
            Classification = Join-Path $directory 'groups.yaml'
            Catalogue      = Join-Path $directory 'infectious_agents.de.po'
            Output         = Join-Path $directory 'out.adoc'
        }
        [System.IO.File]::WriteAllText($files.List, $List, $encoding)
        [System.IO.File]::WriteAllText($files.Classification, $Classification, $encoding)
        [System.IO.File]::WriteAllText($files.Catalogue, $Catalogue, $encoding)
        $files
    }

    function Invoke-TestBuild {
        # Builds the English fragment, or the German one with -German, and returns the files, the report, and the text.
        param([Parameter(Mandatory)]$Files, [switch]$German)
        $culture = if ($German) { @{ TargetCulture = 'de'; CataloguePath = $Files.Catalogue } } else { @{} }
        $report = Build-NeoIPCReportingGroupDefinition -Path $Files.List -ClassificationPath $Files.Classification -OutputPath $Files.Output @culture
        [pscustomobject]@{ Report = $report; Text = [System.IO.File]::ReadAllText($Files.Output) }
    }

    function Get-FragmentRow {
        # The rows of the table under a tag, the header row first, each as the array of its cells.
        param([Parameter(Mandatory)][string]$Text, [Parameter(Mandatory)][string]$Tag)
        $match = [regex]::Match($Text, "(?s)// tag::$([regex]::Escape($Tag))\[\]\n\[[^\n]+\]\n\|===\n(.*?)\n\|===\n// end::$([regex]::Escape($Tag))\[\]\n")
        if (-not $match.Success) { throw "The fragment has no table under the tag '$Tag'." }
        foreach ($row in $match.Groups[1].Value -split '\n\n') {
            , [string[]]@($row -split '\n' | ForEach-Object { $_.Substring(1) })
        }
    }
}

Describe 'Build-NeoIPCReportingGroupDefinition' {
    Context 'the English fragment' {
        BeforeAll {
            $script:english = Invoke-TestBuild (New-TestInput)
        }

        It 'lists the groups depth first, each indented by its depth and naming the group above it' {
            $rows = @(Get-FragmentRow $script:english.Text 'groups') | Select-Object -Skip 1
            $indent = '&#160;' * 4
            @($rows | ForEach-Object { $_[0] }) | Should -BeExactly @(
                'Bacteria', "${indent}Gram-positive bacteria", "${indent}${indent}Gram-positive cocci",
                "${indent}${indent}Gram-positive rods", "${indent}Enterobacterales", 'Fungi')
            @($rows | ForEach-Object { $_[1] }) | Should -BeExactly @(
                '—', 'Bacteria', 'Gram-positive bacteria', 'Gram-positive bacteria', 'Bacteria', '—')
        }

        It 'gives each group its own ECDC category or the nearest one above it, and a dash where there is none' {
            $rows = @(Get-FragmentRow $script:english.Text 'groups') | Select-Object -Skip 1
            @($rows | ForEach-Object { $_[2] }) | Should -BeExactly @(
                '—', 'Gram-positive cocci', 'Gram-positive cocci', 'Gram-positive cocci', 'Enterobacterales', 'Fungi')
        }

        It 'gives a group without a definition its evidence alone' {
            (@(Get-FragmentRow $script:english.Text 'groups')[4])[3] | Should -BeExactly 'link:++https://doi.org/10.2900/7455254++[10.2900/7455254,window=_blank]'
        }

        It 'writes what AsciiDoc would read as markup as character references' {
            (@(Get-FragmentRow $script:english.Text 'groups')[3])[3] | Should -BeLikeExactly (
                'Such as &#42;C&#42;, &#95;G&#95;, a&#124;b, &#123;revnumber&#125;, &#91;x&#93;, ' +
                '&#60;&#60;y&#62;&#62;, and &#96;z&#96; &#38; more. (link:*').Replace('[', '`[')
        }

        It 'links a DOI and a PubMed identifier, percent-encoding the DOI in the address only' {
            $definition = (@(Get-FragmentRow $script:english.Text 'groups')[3])[3]
            $definition.Substring($definition.IndexOf(' (link:')) | Should -BeExactly (
                ' (link:++https://doi.org/10.1016/S0723-2020%2885%2980051-5++[10.1016/S0723-2020(85)80051-5,window=_blank], ' +
                'link:++https://pubmed.ncbi.nlm.nih.gov/9103613/++[PMID:9103613,window=_blank])')
        }

        It 'lists the members in the order of their groups, by name within a group, each with its group' {
            $rows = @(Get-FragmentRow $script:english.Text 'members') | Select-Object -Skip 1
            @($rows | ForEach-Object { "$($_[0])/$($_[1])" }) | Should -BeExactly @(
                'Gram-positive cocci/Aerococcus', 'Gram-positive cocci/Staphylococcus',
                'Gram-positive rods/Coryneform bacteria', 'Enterobacterales/Klebsiella', 'Fungi/Candida')
        }

        It 'links a taxon to its record by the list''s address, a MycoBank one by its MycoBank number, and leaves NeoIPC''s own unlinked' {
            $rows = @(Get-FragmentRow $script:english.Text 'members')
            $rows[1][2] | Should -BeExactly 'link:++https://lpsn.dsmz.de/genus/aerococcus++[Genus,window=_blank]'
            $rows[3][2] | Should -BeExactly 'Group'
            $rows[5][2] | Should -BeExactly 'link:++https://www.mycobank.org/page/Mycobank%20%23/8002++[Genus,window=_blank]'
        }

        It 'writes one table per attribute, with the value''s name in place of its key' {
            $gram = @(Get-FragmentRow $script:english.Text 'attribute-gram-reaction')
            $gram[0][2] | Should -BeExactly 'Gram reaction'
            @($gram | Select-Object -Skip 1 | ForEach-Object { "$($_[0])/$($_[2])" }) | Should -BeExactly @('Bacteria/Gram-positive', 'Klebsiella/Gram-negative')
            $oxygen = @(Get-FragmentRow $script:english.Text 'attribute-oxygen-requirement')
            @($oxygen | Select-Object -Skip 1 | ForEach-Object { "$($_[0])/$($_[2])" }) | Should -BeExactly @('Bacteria/Facultatively anaerobic')
        }

        It 'gives every table a header row whose labels the protocol defines, but for an attribute''s name' {
            [regex]::Matches($script:english.Text, '(?m)^\[\.small%header,cols="[0-9,]+"\]$').Count | Should -Be 4
            @(Get-FragmentRow $script:english.Text 'groups')[0] | Should -BeExactly @(
                '{agents-group-label}', '{agents-group-above-label}', '{agents-ecdc-category-label}', '{agents-definition-label}')
            @(Get-FragmentRow $script:english.Text 'members')[0] | Should -BeExactly @(
                '{agents-group-label}', '{agents-name-label}', '{agents-type-label}', '{agents-evidence-label}')
            @(Get-FragmentRow $script:english.Text 'attribute-gram-reaction')[0] | Should -BeExactly @(
                '{agents-name-label}', '{agents-type-label}', 'Gram reaction', '{agents-evidence-label}')
        }

        It 'keeps the English order whatever the session''s culture' {
            # Estonian sorts Z before T.
            $files = New-TestInput -List $script:ListYaml.Replace('Aerococcus', 'Zz').Replace('Staphylococcus', 'Ta') -Classification $script:ClassificationYaml.Replace('Aerococcus', 'Zz').Replace('Staphylococcus', 'Ta')
            $session = [CultureInfo]::CurrentCulture
            try {
                [CultureInfo]::CurrentCulture = 'et-EE'
                $rows = @(Get-FragmentRow (Invoke-TestBuild $files).Text 'members')
            }
            finally { [CultureInfo]::CurrentCulture = $session }
            $rows[1][1] | Should -BeExactly 'Ta'
            $rows[2][1] | Should -BeExactly 'Zz'
        }

        It 'prints no Reason' {
            $script:english.Text | Should -Not -Match 'nobody prints'
        }

        It 'writes UTF-8 without a BOM, with LF line endings and a final line break' {
            $files = New-TestInput
            $null = Invoke-TestBuild $files
            $bytes = [System.IO.File]::ReadAllBytes($files.Output)
            $bytes[0..2] | Should -Not -Be @(0xEF, 0xBB, 0xBF)
            $bytes | Should -Not -Contain 13
            $bytes[-1] | Should -Be 10
        }

        It 'reports what it wrote, and no label as left in English' {
            $script:english.Report.Groups | Should -Be 6
            $script:english.Report.Members | Should -Be 5
            $script:english.Report.Assignments | Should -Be 3
            $script:english.Report.UntranslatedLabels | Should -HaveCount 0
            $script:english.Report.IdenticalLabels | Should -HaveCount 0
        }
    }

    Context 'a translated fragment' {
        BeforeAll {
            $script:german = Invoke-TestBuild (New-TestInput) -German
        }

        It 'prints the catalogue''s translations, escaped, and ECDC''s category as ECDC writes it' {
            $groups = @(Get-FragmentRow $script:german.Text 'groups')
            $groups[1][0] | Should -BeExactly 'Bakterien'
            $groups[1][3] | Should -BeLikeExactly 'Alle &#124; Bakterien. (link:*'
            $groups[2][1] | Should -BeExactly 'Bakterien'
            $groups[2][2] | Should -BeExactly 'Gram-positive cocci'
            @(Get-FragmentRow $script:german.Text 'members')[1][2] | Should -BeExactly 'link:++https://lpsn.dsmz.de/genus/aerococcus++[Gattung,window=_blank]'
            @(Get-FragmentRow $script:german.Text 'attribute-gram-reaction')[2][2] | Should -BeExactly 'Gramnegativ'
        }

        It 'names each label it leaves in English once, a fuzzy translation''s among them, and tells it from an identical translation' {
            $script:german.Report.UntranslatedLabels | Should -Contain 'Fungi'
            $script:german.Report.UntranslatedLabels | Should -Contain 'Klebsiella'
            $script:german.Report.UntranslatedLabels | Should -Contain 'Oxygen requirement'
            @($script:german.Report.UntranslatedLabels | Where-Object { $_ -ceq 'Klebsiella' }) | Should -HaveCount 1
            $script:german.Report.UntranslatedLabels | Should -Not -Contain 'Staphylococcus'
            $script:german.Report.UntranslatedLabels | Should -Not -Contain 'Bacteria'
            @($script:german.Report.IdenticalLabels | Sort-Object) | Should -BeExactly @('Enterobacterales', 'Staphylococcus')
            $script:german.Text | Should -Not -Match 'Vielleicht'
        }

        It 'sorts by the translated name' {
            $files = New-TestInput -Catalogue "msgid `"`"`nmsgstr `"`"`n`nmsgid `"Aerococcus`"`nmsgstr `"Zzz`"`n"
            $rows = @(Get-FragmentRow (Invoke-TestBuild $files -German).Text 'members')
            $rows[1][1] | Should -BeExactly 'Staphylococcus'
            $rows[2][1] | Should -BeExactly 'Zzz'
        }

        It 'takes a label from the first catalogue that translates it' {
            $files = New-TestInput
            $regional = Join-Path (Split-Path $files.Output) 'infectious_agents.de-AT.po'
            [System.IO.File]::WriteAllText($regional, "msgid `"`"`nmsgstr `"`"`n`nmsgid `"Bacteria`"`nmsgstr `"Regional`"`n")
            $report = Build-NeoIPCReportingGroupDefinition -Path $files.List -ClassificationPath $files.Classification -OutputPath $files.Output -TargetCulture 'de-AT' -CataloguePath $regional, $files.Catalogue
            $groups = @(Get-FragmentRow ([System.IO.File]::ReadAllText($files.Output)) 'groups')
            $groups[1][0] | Should -BeExactly 'Regional'
            $groups[1][3] | Should -BeLikeExactly 'Alle &#124; Bakterien. (link:*'
            $report.Culture | Should -BeExactly 'de-AT'
        }

        It 'refuses a culture without a catalogue, writing nothing' {
            $files = New-TestInput
            { Build-NeoIPCReportingGroupDefinition -Path $files.List -ClassificationPath $files.Classification -OutputPath $files.Output -TargetCulture 'zu' } |
                Should -Throw "*no translation catalogue for the culture 'zu'*"
            $files.Output | Should -Not -Exist
        }

        It 'refuses a catalogue that does not exist, naming it' {
            $files = New-TestInput
            { Build-NeoIPCReportingGroupDefinition -Path $files.List -ClassificationPath $files.Classification -OutputPath $files.Output -TargetCulture 'de' -CataloguePath 'no-such.po' } |
                Should -Throw "*catalogue 'no-such.po'*"
            $files.Output | Should -Not -Exist
        }
    }

    Context 'refusals' {
        It 'refuses a classification <Case>, writing nothing' -ForEach @(
            @{ Case = 'that fails its structure check'; Old = "  Name: Fungi`n"; New = ''; Message = '*has no Name*' }
            @{ Case = 'whose member names no node of the list'; Old = 'ConceptId: genus/klebsiella'; New = 'ConceptId: genus/unknown'; Message = '*names no node of the ontology*' }
            @{ Case = 'whose assignment names no node of the list'; Old = "    ConceptId: domain/bacteria`n    Value: facultative"; New = "    ConceptId: domain/none`n    Value: facultative"; Message = '*attribute ''oxygen-requirement''*names no node of the ontology*' }
        ) {
            $changed = $script:ClassificationYaml.Replace("`r`n", "`n").Replace($Old, $New)
            $changed | Should -Not -BeExactly $script:ClassificationYaml.Replace("`r`n", "`n")
            $files = New-TestInput -Classification $changed
            { Invoke-TestBuild $files } | Should -Throw $Message
            $files.Output | Should -Not -Exist
        }

        It 'refuses a node of a source without an address in the list, naming the source' {
            $files = New-TestInput -List ($script:ListYaml -replace '(?m)^    LPSN: .*\r?\n', '')
            { Invoke-TestBuild $files } | Should -Throw "*no address for the source 'LPSN'*"
            $files.Output | Should -Not -Exist
        }

        It 'refuses to write over the <Noun> it reads, leaving it as it was' -ForEach @(
            @{ Noun = 'list'; Property = 'List' }
            @{ Noun = 'classification'; Property = 'Classification' }
            @{ Noun = 'catalogue'; Property = 'Catalogue' }
        ) {
            $files = New-TestInput
            $before = [System.IO.File]::ReadAllText($files.$Property)
            $files.Output = $files.$Property
            { Invoke-TestBuild $files -German } | Should -Throw "*is the $Noun*"
            [System.IO.File]::ReadAllText($files.$Property) | Should -BeExactly $before
        }

        It 'refuses an output that holds the very bytes of the <Noun>, as a link to it does, leaving it as it was' -ForEach @(
            @{ Noun = 'list'; Property = 'List' }
            @{ Noun = 'classification'; Property = 'Classification' }
            @{ Noun = 'catalogue'; Property = 'Catalogue' }
        ) {
            $files = New-TestInput
            $before = [System.IO.File]::ReadAllText($files.$Property)
            $null = New-Item -ItemType HardLink -Path $files.Output -Target $files.$Property
            { Invoke-TestBuild $files -German } | Should -Throw "*holds the very bytes of the $Noun*"
            [System.IO.File]::ReadAllText($files.$Property) | Should -BeExactly $before
        }

        It 'refuses a MycoBank node without a MycoBank number, naming it' {
            $files = New-TestInput -List ($script:ListYaml -replace '(?m)^    MycoBankNr: .*(\r?\n)?', '')
            { Invoke-TestBuild $files } | Should -Throw "*The node 'Candida'*has no number for the address of its record at MycoBank*"
            $files.Output | Should -Not -Exist
        }

        It 'ends at a refusal under the caller''s SilentlyContinue, saying so and writing nothing' {
            # In a process of its own, whose global preference the module's functions see: inside Pester's own try, the
            # first error ends the call whatever the function does.
            $files = New-TestInput -List ($script:ListYaml -replace '(?m)^    LPSN: .*\r?\n', '')
            $caller = Join-Path (Split-Path $files.Output) 'caller.ps1'
            $callerText = "param(`$Module, `$List, `$Classification, `$Output)`n`$PSStyle.OutputRendering = 'PlainText'`n`$ErrorView = 'NormalView'`n`$global:ErrorActionPreference = 'SilentlyContinue'`nImport-Module `$Module`nBuild-NeoIPCReportingGroupDefinition -Path `$List -ClassificationPath `$Classification -OutputPath `$Output`n"
            [System.IO.File]::WriteAllText($caller, $callerText, [System.Text.UTF8Encoding]::new($false))
            $module = Join-Path (Get-Module NeoIPC-Tools).ModuleBase 'NeoIPC-Tools.psd1'
            $said = @(& (Get-Process -Id $PID).Path -NoProfile -NonInteractive -File $caller -Module $module -List $files.List -Classification $files.Classification -Output $files.Output 2>&1 | ForEach-Object { "$_" })
            ($said -join "`n") | Should -BeLike "*no address for the source 'LPSN'*"
            $files.Output | Should -Not -Exist
        }

        It 'writes nothing and reports nothing with WhatIf' {
            $files = New-TestInput
            Build-NeoIPCReportingGroupDefinition -Path $files.List -ClassificationPath $files.Classification -OutputPath $files.Output -WhatIf | Should -BeNullOrEmpty
            $files.Output | Should -Not -Exist
        }
    }

    Context 'the committed files' {
        BeforeAll {
            $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..')).Path
            $script:canonicalPath = Join-Path $script:repoRoot 'metadata' 'common' 'infectious-agents' 'NeoIPC-Infectious-Agent-Reporting-Groups.yaml'
            $script:committedOutput = Join-Path $TestDrive 'committed.adoc'
            $script:committedReport = Build-NeoIPCReportingGroupDefinition -OutputPath $script:committedOutput -TargetCulture 'de'
            $script:committedText = [System.IO.File]::ReadAllText($script:committedOutput)
            $script:canonical = [System.IO.File]::ReadAllText($script:canonicalPath) | ConvertFrom-Yaml
        }

        It 'prints every group, member, and assignment of the classification' {
            $count = @{ Groups = 0; Members = 0 }
            $walk = {
                param($Groups)
                foreach ($group in $Groups) {
                    $count.Groups++
                    if ($group.Contains('Members')) { $count.Members += $group['Members'].Count }
                    if ($group.Contains('Children')) { & $walk $group['Children'] }
                }
            }
            & $walk $script:canonical['Groups']
            @(Get-FragmentRow $script:committedText 'groups').Count | Should -Be ($count.Groups + 1)
            @(Get-FragmentRow $script:committedText 'members').Count | Should -Be ($count.Members + 1)
            foreach ($attribute in $script:canonical['Attributes']) {
                @(Get-FragmentRow $script:committedText "attribute-$($attribute['Key'])").Count | Should -Be ($attribute['Assignments'].Count + 1)
            }
        }

        It 'gives every row of a table the cells its header has, and none of them empty' {
            foreach ($tag in @('groups', 'members') + @($script:canonical['Attributes'] | ForEach-Object { "attribute-$($_['Key'])" })) {
                $rows = @(Get-FragmentRow $script:committedText $tag)
                @($rows | Where-Object { $_.Count -ne $rows[0].Count -or $_ -contains '' }) | Should -HaveCount 0
            }
        }

        It 'is included by the protocol table for table, with every label its headings refer to defined and translatable' {
            # Read as lines, since no AsciiDoc parser is at hand here; the includes and the attribute entries stand on
            # lines of their own.
            $protocol = [System.IO.File]::ReadAllLines((Join-Path $script:repoRoot 'doc' 'protocol' 'NeoIPC-Core-Protocol.adoc'))
            $included = @($protocol | ForEach-Object { if ($_ -cmatch '^include::\{locale-dir\}/NeoIPC-Infectious-Agent-Reporting-Groups\.adoc\[tag=(.+)\]$') { $Matches[1] } })
            $written = @([regex]::Matches($script:committedText, '(?m)^// tag::(.+)\[\]$') | ForEach-Object { $_.Groups[1].Value })
            $written.Count | Should -BeGreaterThan 0
            $included | Should -BeExactly $written
            $labels = @([regex]::Matches($script:committedText, '(?m)^\|\{([a-z-]+)\}$') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique)
            $labels.Count | Should -BeGreaterThan 0
            foreach ($name in $labels) {
                @($protocol -cmatch "^:$name`: \S") | Should -HaveCount 1 -Because "the headings print {$name}"
                $protocol | Should -Contain "//po4a: entry $name"
            }
        }

        It 'reads the culture''s catalogue in po/ by default' {
            @($script:committedReport.CataloguePath | Split-Path -Leaf) | Should -BeExactly @('infectious_agents.de.po')
            $script:committedText | Should -Match '\[Gattung,window=_blank\]'
        }
    }
}

InModuleScope 'NeoIPC-Tools' {
    Describe 'Writing AsciiDoc from a text' {
        It 'writes <Text> as <Expected>' -ForEach @(
            @{ Text = "a`n  b`r`n`r`nc"; Expected = 'a b c' }
            @{ Text = 'a \ b # c + d ^ e ~ f'; Expected = 'a &#92; b &#35; c &#43; d &#94; e &#126; f' }
            @{ Text = 'a -- b -> c - d'; Expected = 'a -&#45; b &#45;&#62; c - d' }
            @{ Text = '(C) (R) (TM) ((x)) (y)'; Expected = '&#40;C) &#40;R) &#40;TM) &#40;(x)) (y)' }
            @{ Text = 'and so on...'; Expected = 'and so on&#46;..' }
            @{ Text = 'https://example.org or a@example.org'; Expected = 'https&#58;//example.org or a&#64;example.org' }
            @{ Text = "ECDC's, `"x`" = y"; Expected = "ECDC's, `"x`" = y" }
        ) {
            ConvertTo-NeoIPCAsciiDocText -Text $Text | Should -BeExactly $Expected
        }

        It 'keeps a comma, a quotation mark, and an equals sign inside the text of a link' {
            ConvertTo-NeoIPCAsciiDocLink -Url 'https://example.org/a' -Text 'a, "b" = c' |
                Should -BeExactly 'link:++https://example.org/a++[a&#44; &#34;b&#34; &#61; c,window=_blank]'
        }

        It 'refuses the address <Url>' -ForEach @(
            @{ Url = 'http://example.org' }
            @{ Url = 'https://example.org/a b' }
            @{ Url = 'https://example.org/a|b' }
            @{ Url = 'https://example.org/a++b' }
        ) {
            { ConvertTo-NeoIPCAsciiDocLink -Url $Url -Text 'x' } | Should -Throw '*cannot be written as an AsciiDoc link*'
        }
    }
}
