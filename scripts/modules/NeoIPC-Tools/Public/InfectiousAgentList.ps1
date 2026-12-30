#Requires -Version 7.6

<#
.SYNOPSIS
Build the Core Protocol's list of infectious agents as an AsciiDoc table, for one culture.

.DESCRIPTION
Reads the infectious-agent list and its reporting classification, and writes one AsciiDoc file with one table: a row
for every node of the list with an Id, which is every infectious agent the DHIS2 forms offer, in the order of the
printed names in the culture, or in the English one for the invariant culture. A row gives

- the name, with the anchor infectious-agent-concept-<Id>;
- the type: a concept's rank, linked to its record at the source of its name, by the address the list gives for that
  source, a MycoBank record by its MycoBank number, and unlinked for NeoIPC's own; or, for a synonym, what it is a
  synonym for, linked to the synonym's own record and to the row of the current name;
- the reporting group, a synonym's being that of its concept, and none for the Ids 0 and 3561, which do not say what
  the infectious agent was;
- the assumed pathogenicity, common commensal or recognized pathogen; and
- the resistance categories recorded for it.

The status and the categories are the effective ones, from the functions the generated DHIS2 rules take their code sets
from, so the printed list agrees with the forms.

Names, types, groups, and categories are printed in the translation the catalogues give, the first catalogue that
translates a label deciding, and in English where none does. The headings of the columns and the two words for the
assumed pathogenicity are references to document attributes (agents-name-label, agents-type-label, agents-group-label,
agents-assumed-pathogenicity-label, agents-recorded-resistances-label, agents-common-commensal-label,
agents-recognized-pathogen-label), which the protocol defines, since they are protocol text and translated with it.

An Id given to two nodes, a node that no reporting group reaches, other than the Ids 0 and 3561, and a classification
that fails its structure check or names a node the list lacks are refused. So is an output that is one of the files
read, or holds the bytes of one, as a link to it does. A refusal or a failure ends the call before anything is written,
whatever the caller's error preference.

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
[pscustomobject] with Path, Culture, CataloguePath, the numbers of Concepts and Synonyms printed, and the printed
labels that no catalogue translates (UntranslatedLabels) and those whose translation is identical to the English label
(IdenticalLabels), each once. Both are empty for the invariant culture.

.EXAMPLE
PS> Build-NeoIPCInfectiousAgentList -OutputPath infectious-agents.adoc
Writes the list in English.

.EXAMPLE
PS> (Build-NeoIPCInfectiousAgentList -OutputPath infectious-agents.de.adoc -TargetCulture de).UntranslatedLabels
Writes the list in German and returns the labels it leaves in English.
#>
function Build-NeoIPCInfectiousAgentList {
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
    $source = Read-NeoIPCInfectiousAgentPrintSource -OutputPath $OutputPath -TargetCulture $TargetCulture -Path $Path -ClassificationPath $ClassificationPath -CataloguePath $CataloguePath -Product 'the list to print is'

    $commensal = [System.Collections.Generic.Dictionary[int, bool]]::new()
    foreach ($flag in @(Get-NeoIPCCommonCommensalFlag -Node $source.Tree)) {
        if (-not $commensal.TryAdd($flag['Id'], $flag['CommonCommensal'])) { throw "The Id $($flag['Id']) is that of two nodes of the list '$($source.List)'; an Id is the option code of one infectious agent." }
    }
    $resistance = [System.Collections.Generic.Dictionary[int, System.Collections.IDictionary]]::new()
    foreach ($flag in @(Get-NeoIPCResistanceFlag -Node $source.Tree)) { $resistance[$flag['Id']] = $flag }

    $groupCells = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::Ordinal)
    foreach ($leaf in $source.MemberResolution.Leaves) {
        $groupCells[$leaf.Key] = ConvertTo-NeoIPCAsciiDocText -Text (Get-NeoIPCPrintLabel -Source $source -Text $leaf.Group['Name'])
    }

    # What a synonym's cell says before and after the current name, one of the two empty in most languages. It begins the
    # cell, so its first letter is a capital, where the name does not come first.
    $synonymFor = Get-NeoIPCPrintLabel -Source $source -Text 'synonym for {0}'
    $around = @($synonymFor -split '\{0\}' | ForEach-Object { $_.Trim() })
    if ($around.Count -ne 2 -or -not ($around[0] -or $around[1])) { throw "The translation '$synonymFor' of 'synonym for {0}' does not say where the current name, {0}, stands." }
    if ($around[0]) { $around[0] = $around[0].Substring(0, 1).ToUpper($TargetCulture) + $around[0].Substring(1) }

    $synonyms = 0
    $entries = @(foreach ($entry in $source.Index.IdBearing) {
            if ($entry.IsSynonym) { $synonyms++ }
            [pscustomobject]@{ Id = [int]$entry.Id; Entry = $entry; Name = Get-NeoIPCPrintLabel -Source $source -Text $entry.Node['Name'] }
        }) | Sort-Object -Property Name, Id -Culture (Get-NeoIPCPrintSortCulture -Source $source)
    $rows = @(foreach ($item in $entries) {
            $node = $item.Entry.Node
            $type = if ($item.Entry.IsSynonym) {
                $concept = $source.Index.Concepts[$item.Entry.ConceptKey][0].Node
                $name = ConvertTo-NeoIPCAsciiDocText -Text (Get-NeoIPCPrintLabel -Source $source -Text $concept['Name']) -LinkText
                @(
                    if ($around[0]) { ConvertTo-NeoIPCAsciiDocRecordLink -Source $source -Node $node -Text $around[0] }
                    # A concept without an Id has no row to refer to.
                    $null -ne $concept['Id'] ? "xref:infectious-agent-concept-$($concept['Id'])[$name]" : $name
                    if ($around[1]) { ConvertTo-NeoIPCAsciiDocRecordLink -Source $source -Node $node -Text $around[1] }
                ) -join ' '
            }
            else {
                $rank = $node['ConceptType'] ? (Get-NeoIPCPrintLabel -Source $source -Text $node['ConceptType']) : $script:NeoIPCPrintNone
                ConvertTo-NeoIPCAsciiDocRecordLink -Source $source -Node $node -Text $rank
            }

            $groupKey = $source.MemberResolution.Resolved[$item.Entry.Location]
            if (-not $groupKey -and $item.Id -notin $script:NeoIPCUngroupedInfectiousAgentIds) { throw "The node $($item.Entry.Location) of the list '$($source.List)' takes no reporting group." }

            $categories = @(foreach ($flag in $script:NeoIPCResistanceCategoryByFlag.Keys) {
                    if ($resistance[$item.Id][$script:NeoIPCResistanceCategoryByFlag[$flag]]) { ConvertTo-NeoIPCAsciiDocText -Text (Get-NeoIPCPrintLabel -Source $source -Text $flag) }
                })
            , @(
                "[[infectious-agent-concept-$($item.Id)]]$(ConvertTo-NeoIPCAsciiDocText -Text $item.Name)"
                $type
                $groupKey ? $groupCells[$groupKey] : $script:NeoIPCPrintNone
                $commensal[$item.Id] ? '{agents-common-commensal-label}' : '{agents-recognized-pathogen-label}'
                $categories ? ($categories -join ', ') : $script:NeoIPCPrintNone
            )
        })
    $header = @('{agents-name-label}', '{agents-type-label}', '{agents-group-label}', '{agents-assumed-pathogenicity-label}', '{agents-recorded-resistances-label}')
    # The columns' widths, in percent, leave room on an A4 page for nearly every name of a genus or a species, since
    # asciidoctor-pdf breaks a word longer than its column in the middle.
    $lines = Get-NeoIPCPrintTable -Columns '26,24,19,16,15' -Header $header -Row $rows

    if ($PSCmdlet.ShouldProcess($OutputPath, 'Write the list of infectious agents')) {
        Write-NeoIPCTextFile -Path $source.Target -Text (($lines -join "`n") + "`n")
        [pscustomobject]@{
            Path               = $source.Target
            Culture            = $TargetCulture.Name
            CataloguePath      = $source.Catalogues
            Concepts           = $rows.Count - $synonyms
            Synonyms           = $synonyms
            UntranslatedLabels = [string[]]@($source.Untranslated)
            IdenticalLabels    = [string[]]@($source.Identical)
        }
    }
}
