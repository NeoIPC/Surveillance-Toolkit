#Requires -Version 7.6

# What the two AsciiDoc fragments of the Core Protocol's list of infectious agents share, the list itself
# (Build-NeoIPCInfectiousAgentList) and the definitions of the reporting groups (Build-NeoIPCReportingGroupDefinition):
# the files they read, with the checks on them, the labels in the culture's translation, the addresses of the records,
# and the form of a table.

# What stands in a cell that has nothing to say.
$script:NeoIPCPrintNone = '—'

# The parsed list, under the SHA-256 of its bytes: parsing it takes most of the time of either fragment, and one build
# writes both for each culture. The fragments change nothing in the tree.
$script:NeoIPCPrintTree = @{ Sha256 = $null; Tree = $null }

function Read-NeoIPCInfectiousAgentPrintSource {
    # The files a fragment is made from, read and checked: the list, the classification, the one beside the list unless
    # ClassificationPath names another, and, for a named culture, the catalogues, those of the culture and its parents in
    # po/ unless CataloguePath names others. Refuses a culture without a catalogue, an output path that is one of the
    # files or holds the bytes of one, a file that is not valid YAML, and a classification that fails its structure check
    # or whose members or assignments do not each name one node of the list, naming the first findings. Product is what is
    # made from the files, with its verb, for the message of Confirm-NeoIPCOutputPath. Returns
    # @{ Target; Culture; List; Tree; Classification; Index; MemberResolution; Catalogues; Maps; Untranslated; Identical },
    # where MemberResolution is what Resolve-NeoIPCReportingGroupMember returns, Maps holds the catalogues'
    # translations, and Untranslated and Identical take the labels Get-NeoIPCPrintLabel meets.
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$OutputPath,
        [Parameter(Mandatory)][CultureInfo]$TargetCulture,
        [Parameter(Mandatory)][string]$Path,
        [AllowEmptyString()][string]$ClassificationPath,
        [string[]]$CataloguePath,
        [Parameter(Mandatory)][string]$Product
    )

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
    $source = {
        param([string]$Noun, $File)
        @{ File = $File.Path; Noun = $Noun; Sha256 = [System.Convert]::ToHexStringLower([System.Security.Cryptography.SHA256]::HashData($File.Bytes)) }
    }
    $listSource = & $source 'list' $list
    Confirm-NeoIPCOutputPath -OutputPath $OutputPath -Product $Product -Source @(
        $listSource
        & $source 'classification' $classificationFile
        foreach ($catalogue in $catalogues) { & $source 'catalogue' $catalogue }
    )

    if ($script:NeoIPCPrintTree.Sha256 -cne $listSource.Sha256) {
        try { $tree = $list.Text | ConvertFrom-Yaml }
        catch { throw (Get-NeoIPCYamlRefusalMessage -Noun 'list' -Path $list.Path -Text $list.Text -Exception $_.Exception) }
        $script:NeoIPCPrintTree = @{ Sha256 = $listSource.Sha256; Tree = $tree }
    }
    $tree = $script:NeoIPCPrintTree.Tree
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
    $members = Resolve-NeoIPCReportingGroupMember -Classification $classification -Index $index
    & $refuse @(
        $members.Findings
        Resolve-NeoIPCReportingGroupAttribute -Classification $classification -Index $index | ForEach-Object { $_.Findings }
    )

    [pscustomobject]@{
        Target           = Resolve-NeoIPCFileSystemPath -Path $OutputPath -Noun 'output path'
        Culture          = $TargetCulture
        List             = $list.Path
        Tree             = $tree
        Classification   = $classification
        Index            = $index
        MemberResolution = $members
        Catalogues       = [string[]]@($catalogues | ForEach-Object { $_.Path })
        Maps             = @(foreach ($catalogue in $catalogues) { Get-NeoIPCPoTranslationMap -Path $catalogue.Path -IncludeIdentical })
        Untranslated     = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
        Identical        = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    }
}

function Get-NeoIPCPrintLabel {
    # A label of the list or the classification in the translation of the first catalogue that has one, and in English
    # where none does, which the source's Untranslated then names; its Identical names a label translated as in English.
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][pscustomobject]$Source, [Parameter(Mandatory)][string]$Text)

    if (-not $Source.Culture.Name) { return $Text }
    foreach ($map in $Source.Maps) {
        if (-not $map.Contains($Text)) { continue }
        if ($map[$Text] -ceq $Text) { [void]$Source.Identical.Add($Text) }
        return $map[$Text]
    }
    [void]$Source.Untranslated.Add($Text)
    $Text
}

function Get-NeoIPCPrintSortCulture {
    # The name of the culture whose order the rows of a table take. Sort-Object takes the invariant culture's empty name
    # for no culture and sorts by the session's, so English stands in for it.
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][pscustomobject]$Source)
    $Source.Culture.Name ? $Source.Culture.Name : 'en-GB'
}

function ConvertTo-NeoIPCAsciiDocRecordLink {
    # A text linked to the record of a node of the list at the source of its name, by the address the list gives for that
    # source, or the text alone for NeoIPC's own nodes, which have no record. Refuses a source without an address and a
    # node without the number its address takes.
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][pscustomobject]$Source,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Node,
        [Parameter(Mandatory)][string]$Text
    )

    $origin = [string]$Node['ConceptSource']
    if ($origin -ceq 'NeoIPC') { return ConvertTo-NeoIPCAsciiDocText -Text $Text }
    $template = ($Source.Tree['Metadata']?['UrlTemplates'] ?? @{})[$origin]
    if (-not $template) { throw "The list '$($Source.List)' has no address for the source '$origin', the source of '$($Node['Name'])', in Metadata.UrlTemplates." }
    # A MycoBank node's ConceptId is its record's ID in MycoBank's database, while its address takes the MycoBank number.
    $record = if ($origin -ceq 'MycoBank') { $Node['MycoBankNr'] } else { $Node['ConceptId'] }
    if (-not $record) { throw "The node '$($Node['Name'])' of the list '$($Source.List)' has no number for the address of its record at $origin." }
    ConvertTo-NeoIPCAsciiDocLink -Url ($template -f $record) -Text $Text
}

function Get-NeoIPCPrintTable {
    # The lines of an AsciiDoc table with a header row, one cell to a line and an empty line between rows. Columns gives
    # the columns' widths, Header the cells of the header row, and Row the other rows, each as the array of its cells,
    # all of them AsciiDoc already.
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][string]$Columns,
        [Parameter(Mandatory)][string[]]$Header,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Row
    )

    "[.small%header,cols=`"$Columns`"]"
    '|==='
    @(foreach ($cells in @(, $Header) + $Row) { @($cells | ForEach-Object { "|$_" }) -join "`n" }) -join "`n`n"
    '|==='
}
