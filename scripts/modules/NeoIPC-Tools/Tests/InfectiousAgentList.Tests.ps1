#Requires -Version 7.6

<#
.SYNOPSIS
    Tests of Build-NeoIPCInfectiousAgentList (Public/InfectiousAgentList.ps1), which writes the Core Protocol's list of
    infectious agents.

.DESCRIPTION
    The function is called through the module's export, as the protocol build calls it, on a small list,
    classification, and catalogue in TestDrive, and on the committed files. Get-ListRow takes the written table apart
    into rows and cells by its lines: the function writes one cell to a line and an empty line between rows. What it
    shares with Build-NeoIPCReportingGroupDefinition, the reading of the files, their refusals, and the translation of
    the labels, is tested there (ReportingGroupDefinition.Tests.ps1).

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/InfectiousAgentList.Tests.ps1
#>

BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..') -Force

    # A node without an Id with a synonym-bearing species; a synonym with a flag of its own; NeoIPC's own group; the two
    # nodes without a group; and a virus whose synonym is a former name with a record of its own.
    $script:ListYaml = @'
Metadata:
  UrlTemplates:
    LPSN: https://lpsn.dsmz.de/{0}
    ICTV: https://ictv.global/{0}
Hierarchies:
- Id: 0
  Name: Not listed
  ConceptType: Unknown
  ConceptSource: NeoIPC
  ConceptId: 1
  MRSA: true
  VRE: true
- Id: 3561
  Name: Unidentifiable
  ConceptType: Unknown
  ConceptSource: NeoIPC
  ConceptId: 101
- Name: Bacteria
  ConceptType: Domain
  ConceptSource: LPSN
  ConceptId: domain/bacteria
  Children:
  - Name: Staphylococcaceae
    ConceptType: Family
    ConceptSource: LPSN
    ConceptId: family/staphylococcaceae
    CommonCommensal: true
    Children:
    - Id: 10
      Name: Staphylococcus aureus
      ConceptType: Species
      ConceptSource: LPSN
      ConceptId: species/staphylococcus-aureus
      CommonCommensal: false
      MRSA: true
      Colistin: false
      Synonyms:
      - Id: 11
        Name: Micrococcus aureus
        ConceptSource: LPSN
        ConceptId: species/micrococcus-aureus
    - Id: 12
      Name: Coagulase-negative staphylococci
      ConceptType: Group
      ConceptSource: NeoIPC
      ConceptId: 105
  - Id: 20
    Name: Klebsiella
    ConceptType: Genus
    ConceptSource: LPSN
    ConceptId: genus/klebsiella
    3GCR: true
    Carbapenems: true
    Colistin: true
- Name: Viruses
  ConceptSource: NeoIPC
  ConceptId: 100
  Children:
  - Id: 30
    Name: Morbillivirus hominis
    ConceptType: Species
    ConceptSource: ICTV
    ConceptId: 555
    Synonyms:
    - Id: 31
      Name: Measles virus
      ConceptSource: ICTV
      ConceptId: 444
'@
    $script:ClassificationYaml = @'
Groups:
- Key: cocci
  Name: Gram-positive cocci
  EcdcCategory: Gram-positive cocci
  Evidence:
  - doi:10.2900/7455254
  Members:
  - Name: Staphylococcaceae
    ConceptSource: LPSN
    ConceptId: family/staphylococcaceae
    Evidence:
    - doi:10.2900/7455254
- Key: enterobacterales
  Name: Enterobacterales
  EcdcCategory: Enterobacterales
  Evidence:
  - doi:10.2900/7455254
  Members:
  - Name: Klebsiella
    ConceptSource: LPSN
    ConceptId: genus/klebsiella
    Evidence:
    - doi:10.2900/7455254
- Key: viruses
  Name: Viruses
  EcdcCategory: Viruses
  Evidence:
  - doi:10.2900/7455254
  Members:
  - Name: Viruses
    ConceptSource: NeoIPC
    ConceptId: 100
    Evidence:
    - doi:10.2900/7455254
Attributes:
- Key: gram-reaction
  Name: Gram reaction
  Values:
  - Key: positive
    Name: Gram-positive
  Assignments:
  - Name: Bacteria
    ConceptSource: LPSN
    ConceptId: domain/bacteria
    Value: positive
    Evidence:
    - doi:10.2900/7455254
- Key: oxygen-requirement
  Name: Oxygen requirement
  Values:
  - Key: aerobic
    Name: Aerobic
  Assignments:
  - Name: Bacteria
    ConceptSource: LPSN
    ConceptId: domain/bacteria
    Value: aerobic
    Evidence:
    - doi:10.2900/7455254
'@
    $script:Catalogue = @'
msgid ""
msgstr ""
"Language: de\n"

msgid "Measles virus"
msgstr "Masernvirus"

msgid "Morbillivirus hominis"
msgstr "Morbillivirus hominis"

msgid "Unidentifiable"
msgstr "Nicht identifizierbar"

msgid "Viruses"
msgstr "Viren"

msgid "Species"
msgstr "Art"

msgid "Unknown"
msgstr "Unbekannt"

msgid "synonym for {0}"
msgstr "Synonym für {0}"

msgid "Carbapenems"
msgstr "Carbapeneme"
'@

    function Invoke-TestBuild {
        # Builds the list from the fixture, changed as given, in a new directory, and returns the report and the text.
        param([string]$List = $script:ListYaml, [string]$Classification = $script:ClassificationYaml, [string]$Catalogue, [CultureInfo]$TargetCulture = 'de')
        $directory = Join-Path $TestDrive ([System.Guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $directory
        $encoding = [System.Text.UTF8Encoding]::new($false)
        $listPath = Join-Path $directory 'list.yaml'
        $classificationPath = Join-Path $directory 'groups.yaml'
        [System.IO.File]::WriteAllText($listPath, $List, $encoding)
        [System.IO.File]::WriteAllText($classificationPath, $Classification, $encoding)
        $culture = @{}
        if ($Catalogue) {
            $culture = @{ TargetCulture = $TargetCulture; CataloguePath = Join-Path $directory 'catalogue.po' }
            [System.IO.File]::WriteAllText($culture.CataloguePath, $Catalogue, $encoding)
        }
        $output = Join-Path $directory 'out.adoc'
        $report = Build-NeoIPCInfectiousAgentList -Path $listPath -ClassificationPath $classificationPath -OutputPath $output @culture
        [pscustomobject]@{ Report = $report; Text = [System.IO.File]::ReadAllText($output) }
    }

    function Get-ListRow {
        # The rows of the written table, the header row first, each as the array of its cells.
        param([Parameter(Mandatory)][string]$Text)
        $match = [regex]::Match($Text, '(?s)\A\[[^\n]+\]\n\|===\n(.*?)\n\|===\n\z')
        if (-not $match.Success) { throw 'The text is not one table.' }
        foreach ($row in $match.Groups[1].Value -split '\n\n') { , [string[]]@($row -split '\n' | ForEach-Object { $_.Substring(1) }) }
    }
}

Describe 'Build-NeoIPCInfectiousAgentList' {
    Context 'the English list' {
        BeforeAll {
            $script:english = Invoke-TestBuild
            $script:rows = @(Get-ListRow $script:english.Text)
            $script:byId = @{}
            foreach ($row in $script:rows) { if ($row[0] -match '\A\[\[infectious-agent-concept-(\d+)\]\]') { $script:byId[[int]$Matches[1]] = $row } }
        }

        It 'gives every node with an Id one row, with its anchor, by name, and no other node' {
            @($script:rows | Select-Object -Skip 1 | ForEach-Object { $_[0] }) | Should -BeExactly @(
                '[[infectious-agent-concept-12]]Coagulase-negative staphylococci'
                '[[infectious-agent-concept-20]]Klebsiella'
                '[[infectious-agent-concept-31]]Measles virus'
                '[[infectious-agent-concept-11]]Micrococcus aureus'
                '[[infectious-agent-concept-30]]Morbillivirus hominis'
                '[[infectious-agent-concept-0]]Not listed'
                '[[infectious-agent-concept-10]]Staphylococcus aureus'
                '[[infectious-agent-concept-3561]]Unidentifiable')
        }

        It 'heads the columns with labels the protocol defines' {
            $script:rows[0] | Should -BeExactly @('{agents-name-label}', '{agents-type-label}', '{agents-group-label}', '{agents-assumed-pathogenicity-label}', '{agents-recorded-resistances-label}')
        }

        It 'links the type of a concept to its record, and leaves NeoIPC''s own unlinked' {
            $script:byId[20][1] | Should -BeExactly 'link:++https://lpsn.dsmz.de/genus/klebsiella++[Genus,window=_blank]'
            $script:byId[12][1] | Should -BeExactly 'Group'
            $script:byId[0][1] | Should -BeExactly 'Unknown'
        }

        It 'says of a synonym what it is a synonym for, linked to its own record and to the row of its concept' {
            $script:byId[31][1] | Should -BeExactly 'link:++https://ictv.global/444++[Synonym for,window=_blank] xref:infectious-agent-concept-30[Morbillivirus hominis]'
        }

        It 'gives each its reporting group, a synonym that of its concept, and a dash to the two that belong to none' {
            $script:byId[10][2] | Should -BeExactly 'Gram-positive cocci'
            $script:byId[11][2] | Should -BeExactly 'Gram-positive cocci'
            $script:byId[31][2] | Should -BeExactly 'Viruses'
            $script:byId[0][2] | Should -BeExactly '—'
            $script:byId[3561][2] | Should -BeExactly '—'
        }

        It 'gives the effective common-commensal status, inherited or overridden' {
            $script:byId[12][3] | Should -BeExactly '{agents-common-commensal-label}'
            $script:byId[10][3] | Should -BeExactly '{agents-recognized-pathogen-label}'
            $script:byId[11][3] | Should -BeExactly '{agents-recognized-pathogen-label}'
        }

        It 'lists the effective resistance categories, and a dash for none' {
            $script:byId[20][4] | Should -BeExactly '3GCR, Carbapenems, Colistin'
            $script:byId[11][4] | Should -BeExactly 'MRSA'
            $script:byId[0][4] | Should -BeExactly 'MRSA, VRE'
            $script:byId[30][4] | Should -BeExactly '—'
        }

        It 'keeps the English order whatever the session''s culture' {
            # Estonian sorts Z before T.
            $session = [CultureInfo]::CurrentCulture
            try {
                [CultureInfo]::CurrentCulture = 'et-EE'
                $rows = @(Get-ListRow (Invoke-TestBuild -List $script:ListYaml.Replace('Name: Not listed', 'Name: Zz').Replace('Name: Unidentifiable', 'Name: Ta')).Text)
            }
            finally { [CultureInfo]::CurrentCulture = $session }
            @($rows[-2..-1] | ForEach-Object { $_[0] }) | Should -BeExactly @('[[infectious-agent-concept-3561]]Ta', '[[infectious-agent-concept-0]]Zz')
        }

        It 'reports what it wrote' {
            $script:english.Report.Concepts | Should -Be 6
            $script:english.Report.Synonyms | Should -Be 2
            $script:english.Report.UntranslatedLabels | Should -HaveCount 0
        }
    }

    Context 'a translated list' {
        BeforeAll {
            $script:german = Invoke-TestBuild -Catalogue $script:Catalogue
            $script:germanRows = @(Get-ListRow $script:german.Text)
        }

        It 'prints names, types, groups, and categories in translation, sorted by the translated name' {
            $measles = @($script:germanRows | Where-Object { $_[0] -like '*concept-31]]*' })[0]
            $measles[0] | Should -BeExactly '[[infectious-agent-concept-31]]Masernvirus'
            $measles[1] | Should -BeExactly 'link:++https://ictv.global/444++[Synonym für,window=_blank] xref:infectious-agent-concept-30[Morbillivirus hominis]'
            $measles[2] | Should -BeExactly 'Viren'
            @($script:germanRows | Where-Object { $_[0] -like '*concept-20]]*' })[0][4] | Should -BeExactly '3GCR, Carbapeneme, Colistin'
            # In English, Unidentifiable comes last.
            @($script:germanRows | Select-Object -Skip 1 | ForEach-Object { $_[0] -replace '\A\[\[.*\]\]', '' }) | Should -BeExactly @(
                'Coagulase-negative staphylococci', 'Klebsiella', 'Masernvirus', 'Micrococcus aureus', 'Morbillivirus hominis',
                'Nicht identifizierbar', 'Not listed', 'Staphylococcus aureus')
        }

        It 'names the labels it leaves in English' {
            $script:german.Report.UntranslatedLabels | Should -Contain 'Klebsiella'
            $script:german.Report.UntranslatedLabels | Should -Contain 'Genus'
            $script:german.Report.UntranslatedLabels | Should -Not -Contain 'Measles virus'
            $script:german.Report.IdenticalLabels | Should -BeExactly @('Morbillivirus hominis')
        }

        It 'puts the concept where the translation of the synonym''s label has it' {
            $rows = @(Get-ListRow (Invoke-TestBuild -Catalogue $script:Catalogue.Replace('Synonym für {0}', '{0} synonyme')).Text)
            @($rows | Where-Object { $_[0] -like '*concept-31]]*' })[0][1] |
                Should -BeExactly 'xref:infectious-agent-concept-30[Morbillivirus hominis] link:++https://ictv.global/444++[synonyme,window=_blank]'
        }

        It 'refuses a translation of the synonym''s label without the place of the concept, naming it' {
            { Invoke-TestBuild -Catalogue $script:Catalogue.Replace('Synonym für {0}', 'Synonym') } | Should -Throw "*'Synonym'*{0}*"
        }
    }

    It 'refuses a node that no reporting group reaches, naming it' {
        $classification = $script:ClassificationYaml.Replace("`r`n", "`n") -creplace '(?s)- Key: enterobacterales\n.*?(?=- Key: viruses)', ''
        { Invoke-TestBuild -Classification $classification } | Should -Throw '*Id 20*takes no reporting group*'
    }

    It 'refuses an Id given to two nodes, naming it' {
        { Invoke-TestBuild -List $script:ListYaml.Replace('Id: 12', 'Id: 20') } | Should -Throw '*Id 20*two nodes*'
    }

    It 'writes nothing with WhatIf' {
        $output = Join-Path $TestDrive 'what-if.adoc'
        Build-NeoIPCInfectiousAgentList -OutputPath $output -WhatIf | Should -BeNullOrEmpty
        $output | Should -Not -Exist
    }

    Context 'the committed list' {
        BeforeAll {
            $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..')).Path
            $output = Join-Path $TestDrive 'committed.adoc'
            $script:report = Build-NeoIPCInfectiousAgentList -OutputPath $output
            $script:text = [System.IO.File]::ReadAllText($output)
            $script:sets = Get-NeoIPCInfectiousAgentCodeSet
            $script:committed = @{}
            foreach ($row in @(Get-ListRow $script:text)) { if ($row[0] -match '\A\[\[infectious-agent-concept-(\d+)\]\]') { $script:committed[[int]$Matches[1]] = $row } }
        }

        It 'prints every option code once, with all its cells' {
            $script:report.Concepts | Should -Be $script:sets.Concepts.Count
            $script:report.Synonyms | Should -Be $script:sets.Synonyms.Count
            @($script:committed.Keys | Sort-Object) | Should -BeExactly @(@($script:sets.Concepts) + @($script:sets.Synonyms) | Sort-Object)
            @($script:committed.Values | Where-Object { $_.Count -ne 5 -or $_ -contains '' }) | Should -HaveCount 0
        }

        It 'agrees with the code sets the DHIS2 rules enumerate' {
            $commensals = @($script:committed.Keys | Where-Object { $script:committed[$_][3] -ceq '{agents-common-commensal-label}' } | Sort-Object)
            $commensals | Should -BeExactly @($script:sets.CommonCommensals)
            foreach ($pair in @(@{ Label = '3GCR'; Set = '3GCR' }, @{ Label = 'Carbapenems'; Set = 'CARBR' }, @{ Label = 'Colistin'; Set = 'COLR' }, @{ Label = 'MRSA'; Set = 'MRSA' }, @{ Label = 'VRE'; Set = 'VRE' })) {
                $printed = @($script:committed.Keys | Where-Object { ($script:committed[$_][4] -split ', ') -ccontains $pair.Label } | Sort-Object)
                $printed | Should -BeExactly @($script:sets.ResistanceCategories.($pair.Set))
            }
        }

        It 'refers to labels the protocol defines and offers for translation' {
            # Read as lines, since no AsciiDoc parser is at hand here; the attribute entries stand on lines of their own.
            $protocol = [System.IO.File]::ReadAllLines((Join-Path $script:repoRoot 'doc' 'protocol' 'NeoIPC-Core-Protocol.adoc'))
            $labels = @([regex]::Matches($script:text, '(?m)^\|\{([a-z-]+)\}$') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique)
            $labels.Count | Should -Be 7
            $include = [array]::IndexOf($protocol, 'include::{locale-dir}/NeoIPC-Infectious-Agents.adoc[]')
            foreach ($name in $labels) {
                $entry = @(0..($protocol.Count - 1) | Where-Object { $protocol[$_] -cmatch "^:$name`: \S" })
                $entry | Should -HaveCount 1 -Because "the list prints {$name}"
                $entry[0] | Should -BeLessThan $include -Because 'an attribute is defined before the text that refers to it'
                $protocol | Should -Contain "//po4a: entry $name"
            }
        }
    }
}
