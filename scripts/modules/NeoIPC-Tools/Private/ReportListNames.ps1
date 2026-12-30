#Requires -Version 7.6
# The lists behind Export-NeoIPCReportListName (Public/ReportListNames.ps1), and how it writes a name.

function Get-NeoIPCReportNameList {
    # The lists whose names the reports print, each as { Name; Catalogue; Entry }: what the file of names calls it, the
    # base name of its catalogue under po, and its entries in order, from the key by which the reports look a name up to
    # the English name, which is the catalogue's key.
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][string]$ListDirectory)

    $antibiotics = Join-Path $ListDirectory 'antibiotics'
    $entry = [System.Collections.Specialized.OrderedDictionary]::new([System.StringComparer]::Ordinal)
    foreach ($group in @(Get-NeoIPCAntibioticGroup -Path (Join-Path $antibiotics 'NeoIPC-Antibiotic-Groups.csv'))) {
        $entry[[string]$group.Code] = [string]$group.Name
    }
    foreach ($substance in @(Get-NeoIPCAntibioticSubstance -Path (Join-Path $antibiotics 'NeoIPC-Antibiotics.csv'))) {
        # The reports' tables hold substances and groups in one column, told apart by the code alone.
        if ($entry.Contains([string]$substance.Id)) { throw "The code '$($substance.Id)' names a substance and an ATC group." }
        $entry[[string]$substance.Id] = [string]$substance.Name
    }
    [pscustomobject]@{ Name = 'antibiotics'; Catalogue = 'antibiotics'; Entry = $entry }

    # A table names its rows from the list and its groups, and a stored one from an earlier release, which has no other
    # key in common with this one than the English name. A synonym may have been a row's name then.
    Import-Module powershell-yaml -ErrorAction Stop
    $agents = Join-Path $ListDirectory 'infectious-agents'
    $tree = Get-Content -LiteralPath (Join-Path $agents 'NeoIPC-Infectious-Agents.yaml') -Raw | ConvertFrom-Yaml
    $classification = Get-Content -LiteralPath (Join-Path $agents 'NeoIPC-Infectious-Agent-Reporting-Groups.yaml') -Raw | ConvertFrom-Yaml
    $names = @(
        foreach ($node in Get-NeoIPCReportingGroupNode -Groups $classification['Groups']) { $node.Group['Name'] }
        foreach ($attribute in $classification['Attributes']) { foreach ($value in $attribute['Values']) { $value['Name'] } }
        (Get-NeoIPCInfectiousAgentIndex -Tree $tree).NodeNames.Keys
    )
    $entry = [System.Collections.Specialized.OrderedDictionary]::new([System.StringComparer]::Ordinal)
    foreach ($name in $names) { $entry[[string]$name] = [string]$name }
    [pscustomobject]@{ Name = 'infectious_agents'; Catalogue = 'infectious_agents'; Entry = $entry }
}

function ConvertTo-NeoIPCYamlQuoted {
    # A text as a double-quoted YAML scalar, which every reader takes for a string.
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Text)
    if ($Text -match '[\x00-\x1F\x7F]') { throw "The text '$Text' holds a control character, which no name has." }
    '"' + $Text.Replace('\', '\\').Replace('"', '\"') + '"'
}
