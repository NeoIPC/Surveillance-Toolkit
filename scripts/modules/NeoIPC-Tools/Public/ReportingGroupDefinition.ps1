#Requires -Version 7.6

<#
.SYNOPSIS
Build the definitions of the reporting groups as the AsciiDoc tables the Core Protocol prints, for one culture.

.DESCRIPTION
Reads the reporting classification and the infectious-agent list it classifies, and writes one AsciiDoc file with a
table for each of the parts of the classification, each in a tagged region the protocol includes by its tag:

- groups: every group, depth first, indented by its depth, with the group above it, so that the hierarchy reaches a
  screen reader as text, its ECDC category, its own or the nearest one above it, and its definition with its
  evidence;
- members: every member of every group, with its group, its type (its rank in the list), and its evidence;
- attribute-<key>, for each attribute of the classification: every assignment, with the type of the node it names, the
  name of the value, and the evidence.

The members of a group take a row each, since asciidoctor-pdf cuts off a row that is longer than a page. Members come
in the order of their groups, and within a group, as the assignments within an attribute, by their printed name in the
culture's order, in the English one for the invariant culture. The type links to the node's record at the source of its name, by the address the list gives for that
source, a MycoBank record by its MycoBank number; NeoIPC's own nodes have no record to link to. A DOI links to
doi.org, a PubMed identifier (PMID) to PubMed. The reasons of members and assignments are not printed.

The groups' names and definitions, the attributes' and values' names, and the members' names and types are printed in
the translation the catalogues give, the first catalogue that translates a label deciding, and in English where none
does; ECDC's categories stay as ECDC writes them. The headings of the columns are references to document attributes
(agents-group-label, agents-group-above-label, agents-ecdc-category-label, agents-definition-label,
agents-evidence-label, agents-name-label, agents-type-label), which the protocol defines, since they are protocol text
and translated with it.

The classification must pass its structure check, and each member and assignment must name one node of the list as the
classification's checks require; otherwise the first findings are named and nothing is written. The output is refused
where it is one of the files read, or holds the bytes of one, as a link to it does. A refusal or a failure ends the
call before anything is written, whatever the caller's error preference.

.PARAMETER OutputPath
The AsciiDoc file to write. An existing file is replaced, unless it is one of the files read.

.PARAMETER TargetCulture
The culture to print the labels in. Defaults to the invariant culture, for which the labels are the English originals.

.PARAMETER Path
Path to the ontology YAML. Defaults to the canonical file in the repository.

.PARAMETER ClassificationPath
Path to the reporting classification. Defaults to NeoIPC-Infectious-Agent-Reporting-Groups.yaml beside the list.

.PARAMETER CataloguePath
The gettext catalogues to take translations from, the most specific first. Defaults to the catalogues
infectious_agents.<culture>.po in the repository's po directory for the culture and its parents; a culture that has
none is refused. Not read for the invariant culture.

.PARAMETER WhatIf
Says which file the command would write, and writes nothing; the files are still read and checked.

.PARAMETER Confirm
Asks before writing: -Confirm asks every time, -Confirm:$false answers for the write. Without either the command does
not ask, as its confirm impact is Medium.

.OUTPUTS
[pscustomobject] with Path, Culture, CataloguePath, the numbers of Groups, Members, and Assignments printed, and the
printed labels that no catalogue translates (UntranslatedLabels) and those whose translation is identical to the
English label (IdenticalLabels), each once. Both are empty for the invariant culture.

.EXAMPLE
PS> Build-NeoIPCReportingGroupDefinition -OutputPath reporting-groups.adoc
Writes the tables in English.

.EXAMPLE
PS> (Build-NeoIPCReportingGroupDefinition -OutputPath reporting-groups.de.adoc -TargetCulture de).UntranslatedLabels
Writes the tables in German and returns the labels they leave in English.
#>
function Build-NeoIPCReportingGroupDefinition {
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$OutputPath,
        [CultureInfo]$TargetCulture = [CultureInfo]::InvariantCulture,
        [string]$Path = (Join-Path $PSScriptRoot '..' '..' '..' '..' 'metadata' 'common' 'infectious-agents' 'NeoIPC-Infectious-Agents.yaml'),
        [string]$ClassificationPath,
        [string[]]$CataloguePath
    )

    # Under Stop, so that a refusal or a failure ends the call whatever the caller's preference: under SilentlyContinue
    # or Ignore, PowerShell drops a throw that no try encloses and runs on past it, here into the write.
    $ErrorActionPreference = 'Stop'
    Import-Module powershell-yaml -ErrorAction Stop

    $list = Read-NeoIPCTextFile -Path $Path -Noun 'list'
    $classificationFile = Read-NeoIPCTextFile -Path (Resolve-NeoIPCReportingClassificationPath -ListPath $list.Path -ClassificationPath $ClassificationPath) -Noun 'classification'
    $catalogues = @(
        if ($TargetCulture.Name) {
            if (-not $CataloguePath) {
                $CataloguePath = @(for ($culture = $TargetCulture; $culture.Name; $culture = $culture.Parent) {
                        $candidate = Join-Path $script:NeoIPCRepoRoot 'po' "infectious_agents.$($culture.Name).po"
                        if (Test-Path -LiteralPath $candidate -PathType Leaf) { $candidate }
                    })
                if (-not $CataloguePath) { throw "The repository has no translation catalogue for the culture '$($TargetCulture.Name)' or a parent of it, po/infectious_agents.$($TargetCulture.Name).po." }
            }
            foreach ($catalogue in $CataloguePath) { Read-NeoIPCTextFile -Path $catalogue -Noun 'catalogue' }
        }
    )
    $target = Resolve-NeoIPCFileSystemPath -Path $OutputPath -Noun 'output path'
    $source = {
        param([string]$Noun, $File)
        @{ File = $File.Path; Noun = $Noun; Sha256 = [System.Convert]::ToHexStringLower([System.Security.Cryptography.SHA256]::HashData($File.Bytes)) }
    }
    Confirm-NeoIPCOutputPath -OutputPath $OutputPath -Product 'the definitions are' -Source @(
        & $source 'list' $list
        & $source 'classification' $classificationFile
        foreach ($catalogue in $catalogues) { & $source 'catalogue' $catalogue }
    )

    try { $tree = $list.Text | ConvertFrom-Yaml }
    catch { throw (Get-NeoIPCYamlRefusalMessage -Noun 'list' -Path $list.Path -Text $list.Text -Exception $_.Exception) }
    try { $classification = $classificationFile.Text | ConvertFrom-Yaml }
    catch {
        throw (Get-NeoIPCYamlRefusalMessage -Noun 'classification' -Path $classificationFile.Path -Text $classificationFile.Text -Exception $_.Exception)
    }

    $refuse = {
        param([object[]]$Finding)
        if ($Finding.Count -eq 0) { return }
        $shown = @($Finding | Select-Object -First 5 | ForEach-Object { if ($_.Location) { "$($_.Location): $($_.Message)" } else { $_.Message } }) -join ' '
        throw "The classification '$($classificationFile.Path)' fails its checks, with $($Finding.Count) finding(s): $shown"
    }
    & $refuse @(Get-NeoIPCReportingGroupStructureFinding -Classification $classification)
    $index = Get-NeoIPCInfectiousAgentIndex -Tree $tree
    & $refuse @(
        (Resolve-NeoIPCReportingGroupMember -Classification $classification -Index $index).Findings
        Resolve-NeoIPCReportingGroupAttribute -Classification $classification -Index $index | ForEach-Object { $_.Findings }
    )

    # What the catalogues give each label, the most specific first, and which labels they leave in English.
    $maps = @(foreach ($catalogue in $catalogues) { Get-NeoIPCPoTranslationMap -Path $catalogue.Path -IncludeIdentical })
    $untranslated = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    $identical = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    $label = {
        param([string]$Text)
        if (-not $TargetCulture.Name) { return $Text }
        foreach ($map in $maps) {
            if (-not $map.Contains($Text)) { continue }
            if ($map[$Text] -ceq $Text) { [void]$identical.Add($Text) }
            return $map[$Text]
        }
        [void]$untranslated.Add($Text)
        $Text
    }

    $none = '—'
    $urlTemplates = $tree['Metadata']?['UrlTemplates'] ?? @{}
    $evidenceCell = {
        # A DOI is printed without doi: before it, so that most fit on one line of their column in the PDF.
        param($Evidence)
        @(foreach ($item in $Evidence) { ConvertTo-NeoIPCAsciiDocLink -Url (Get-NeoIPCEvidenceUrl -Evidence $item) -Text ($item -creplace '\Adoi:', '') }) -join ', '
    }
    $typeCell = {
        # The node's type, linked to its record at the source of its name; a node without a type, such as the top-level
        # Viruses, is NeoIPC's own, which has no record.
        param([System.Collections.IDictionary]$Entry)
        $source = [string]$Entry['ConceptSource']
        $node = $index.Concepts["$source|$($Entry['ConceptId'])"][0].Node
        $type = if ($node['ConceptType']) { & $label ([string]$node['ConceptType']) } else { $none }
        if ($source -ceq 'NeoIPC') { return ConvertTo-NeoIPCAsciiDocText -Text $type }
        $template = $urlTemplates[$source]
        if (-not $template) { throw "The list '$($list.Path)' has no address for the source '$source', the source of '$($Entry['Name'])', in Metadata.UrlTemplates." }
        # A MycoBank node's ConceptId is its record's ID in MycoBank's database, while its address takes the MycoBank
        # number.
        $record = if ($source -ceq 'MycoBank') { $node['MycoBankNr'] } else { $node['ConceptId'] }
        if (-not $record) { throw "The node '$($Entry['Name'])' of the list '$($list.Path)' has no number for the address of its record at $source." }
        ConvertTo-NeoIPCAsciiDocLink -Url ($template -f $record) -Text $type
    }
    $sorted = {
        # Members or assignments with their printed names, in the culture's order of those names. Sort-Object takes the
        # invariant culture's empty name for no culture and sorts by the session's, so English stands in for it.
        param($Entry)
        $order = $TargetCulture.Name ? $TargetCulture.Name : 'en-GB'
        @(foreach ($item in $Entry) { [pscustomobject]@{ Entry = $item; Name = & $label ([string]$item['Name']) } }) | Sort-Object -Property Name -Culture $order
    }
    $table = {
        param([string]$Tag, [string]$Columns, [string[]]$Header, [string[]]$Row)
        "// tag::$Tag[]"
        "[.small%header,cols=`"$Columns`"]"
        '|==='
        @(@($Header | ForEach-Object { "|$_" }) -join "`n"; $Row) -join "`n`n"
        '|==='
        "// end::$Tag[]"
        ''
    }

    $groups = @(Get-NeoIPCReportingGroupNode -Groups $classification['Groups'])
    $groupRows = foreach ($group in $groups) {
        $evidence = & $evidenceCell $group.Group['Evidence']
        @(
            ('&#160;' * 4 * $group.Depth) + (ConvertTo-NeoIPCAsciiDocText -Text (& $label $group.Group['Name']))
            $group.Parent ? (ConvertTo-NeoIPCAsciiDocText -Text (& $label $group.Parent['Name'])) : $none
            $group.Category ? (ConvertTo-NeoIPCAsciiDocText -Text $group.Category) : $none
            $group.Group['Definition'] ? "$(ConvertTo-NeoIPCAsciiDocText -Text (& $label $group.Group['Definition'])) ($evidence)" : $evidence
        ).ForEach({ "|$_" }) -join "`n"
    }
    $memberRows = foreach ($leaf in @($groups | Where-Object { $_.Group.Contains('Members') })) {
        $groupCell = ConvertTo-NeoIPCAsciiDocText -Text (& $label $leaf.Group['Name'])
        foreach ($member in @(& $sorted $leaf.Group['Members'])) {
            @(
                $groupCell
                ConvertTo-NeoIPCAsciiDocText -Text $member.Name
                & $typeCell $member.Entry
                & $evidenceCell $member.Entry['Evidence']
            ).ForEach({ "|$_" }) -join "`n"
        }
    }
    $assignments = 0
    # The columns' widths, in percent, leave room on an A4 page for the longest word of each column and for a DOI of up to
    # 30 characters, since asciidoctor-pdf breaks a longer word in the middle, as it does the few longer DOIs.
    $lines = @(
        & $table 'groups' '23,20,20,37' @('{agents-group-label}', '{agents-group-above-label}', '{agents-ecdc-category-label}', '{agents-definition-label}') $groupRows
        & $table 'members' '20,27,15,38' @('{agents-group-label}', '{agents-name-label}', '{agents-type-label}', '{agents-evidence-label}') $memberRows
        foreach ($attribute in $classification['Attributes']) {
            $valueNames = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::Ordinal)
            foreach ($value in $attribute['Values']) { $valueNames[$value['Key']] = $value['Name'] }
            $rows = foreach ($assignment in @(& $sorted $attribute['Assignments'])) {
                $assignments++
                @(
                    ConvertTo-NeoIPCAsciiDocText -Text $assignment.Name
                    & $typeCell $assignment.Entry
                    ConvertTo-NeoIPCAsciiDocText -Text (& $label $valueNames[$assignment.Entry['Value']])
                    & $evidenceCell $assignment.Entry['Evidence']
                ).ForEach({ "|$_" }) -join "`n"
            }
            $header = ConvertTo-NeoIPCAsciiDocText -Text (& $label $attribute['Name'])
            & $table "attribute-$($attribute['Key'])" '25,10,27,38' @('{agents-name-label}', '{agents-type-label}', $header, '{agents-evidence-label}') $rows
        }
    )

    if ($PSCmdlet.ShouldProcess($OutputPath, 'Write the definitions of the reporting groups')) {
        Write-NeoIPCTextFile -Path $target -Text ($lines -join "`n")
        [pscustomobject]@{
            Path               = $target
            Culture            = $TargetCulture.Name
            CataloguePath      = [string[]]@($catalogues | ForEach-Object { $_.Path })
            Groups             = $groups.Count
            Members            = @($memberRows).Count
            Assignments        = $assignments
            UntranslatedLabels = [string[]]@($untranslated)
            IdenticalLabels    = [string[]]@($identical)
        }
    }
}
