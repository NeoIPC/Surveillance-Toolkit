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
culture's order, in the English one for the invariant culture. The type links to the node's record at the source of
its name, by the address the list gives for that source, a MycoBank record by its MycoBank number; NeoIPC's own nodes
have no record to link to. A DOI links to doi.org, a PubMed identifier (PMID) to PubMed. The reasons of members and
assignments are not printed.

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
    $source = Read-NeoIPCInfectiousAgentPrintSource -OutputPath $OutputPath -TargetCulture $TargetCulture -Path $Path -ClassificationPath $ClassificationPath -CataloguePath $CataloguePath -Product 'the definitions are'

    $labelCell = { param([string]$Text) ConvertTo-NeoIPCAsciiDocText -Text (Get-NeoIPCPrintLabel -Source $source -Text $Text) }
    $evidenceCell = {
        # A DOI is printed without doi: before it, so that most fit on one line of their column in the PDF.
        param($Evidence)
        @(foreach ($item in $Evidence) { ConvertTo-NeoIPCAsciiDocLink -Url (Get-NeoIPCEvidenceUrl -Evidence $item) -Text ($item -creplace '\Adoi:', '') }) -join ', '
    }
    $typeCell = {
        # The type of the node an entry names; a node without one, such as the top-level Viruses, is NeoIPC's own.
        param([System.Collections.IDictionary]$Entry)
        $node = $source.Index.Concepts["$($Entry['ConceptSource'])|$($Entry['ConceptId'])"][0].Node
        $type = $node['ConceptType'] ? (Get-NeoIPCPrintLabel -Source $source -Text $node['ConceptType']) : $script:NeoIPCPrintNone
        ConvertTo-NeoIPCAsciiDocRecordLink -Source $source -Node $node -Text $type
    }
    $sorted = {
        # Members or assignments with their printed names, in the culture's order of those names.
        param($Entry)
        @(foreach ($item in $Entry) { [pscustomobject]@{ Entry = $item; Name = Get-NeoIPCPrintLabel -Source $source -Text $item['Name'] } }) |
            Sort-Object -Property Name -Culture (Get-NeoIPCPrintSortCulture -Source $source)
    }
    $region = {
        param([string]$Tag, [string]$Columns, [string[]]$Header, [object[]]$Row)
        "// tag::$Tag[]"
        Get-NeoIPCPrintTable -Columns $Columns -Header $Header -Row $Row
        "// end::$Tag[]"
        ''
    }

    $groups = @(Get-NeoIPCReportingGroupNode -Groups $source.Classification['Groups'])
    $groupRows = @(foreach ($group in $groups) {
            $evidence = & $evidenceCell $group.Group['Evidence']
            , @(
                ('&#160;' * 4 * $group.Depth) + (& $labelCell $group.Group['Name'])
                $group.Parent ? (& $labelCell $group.Parent['Name']) : $script:NeoIPCPrintNone
                $group.Category ? (ConvertTo-NeoIPCAsciiDocText -Text $group.Category) : $script:NeoIPCPrintNone
                $group.Group['Definition'] ? "$(& $labelCell $group.Group['Definition']) ($evidence)" : $evidence
            )
        })
    $memberRows = @(foreach ($leaf in @($groups | Where-Object { $_.Group.Contains('Members') })) {
            $groupCell = & $labelCell $leaf.Group['Name']
            foreach ($member in @(& $sorted $leaf.Group['Members'])) {
                , @(
                    $groupCell
                    ConvertTo-NeoIPCAsciiDocText -Text $member.Name
                    & $typeCell $member.Entry
                    & $evidenceCell $member.Entry['Evidence']
                )
            }
        })
    $assignments = 0
    # The columns' widths, in percent, leave room on an A4 page for the longest word of each column and for a DOI of up to
    # 30 characters, since asciidoctor-pdf breaks a longer word in the middle, as it does the few longer DOIs.
    $lines = @(
        & $region 'groups' '23,20,20,37' @('{agents-group-label}', '{agents-group-above-label}', '{agents-ecdc-category-label}', '{agents-definition-label}') $groupRows
        & $region 'members' '20,27,15,38' @('{agents-group-label}', '{agents-name-label}', '{agents-type-label}', '{agents-evidence-label}') $memberRows
        foreach ($attribute in $source.Classification['Attributes']) {
            $valueNames = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::Ordinal)
            foreach ($value in $attribute['Values']) { $valueNames[$value['Key']] = $value['Name'] }
            $rows = @(foreach ($assignment in @(& $sorted $attribute['Assignments'])) {
                    $assignments++
                    , @(
                        ConvertTo-NeoIPCAsciiDocText -Text $assignment.Name
                        & $typeCell $assignment.Entry
                        & $labelCell $valueNames[$assignment.Entry['Value']]
                        & $evidenceCell $assignment.Entry['Evidence']
                    )
                })
            & $region "attribute-$($attribute['Key'])" '25,10,27,38' @('{agents-name-label}', '{agents-type-label}', (& $labelCell $attribute['Name']), '{agents-evidence-label}') $rows
        }
    )

    if ($PSCmdlet.ShouldProcess($OutputPath, 'Write the definitions of the reporting groups')) {
        Write-NeoIPCTextFile -Path $source.Target -Text ($lines -join "`n")
        [pscustomobject]@{
            Path               = $source.Target
            Culture            = $TargetCulture.Name
            CataloguePath      = $source.Catalogues
            Groups             = $groups.Count
            Members            = $memberRows.Count
            Assignments        = $assignments
            UntranslatedLabels = [string[]]@($source.Untranslated)
            IdenticalLabels    = [string[]]@($source.Identical)
        }
    }
}
