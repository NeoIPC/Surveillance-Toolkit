#Requires -Version 7.6
# Who improved a translation: one list for the repository, translators.yaml, which is kept by hand and read by no
# document. What a product's documents print of it is written beside them from here.

# A document has the names in one sentence, which does not hold any number of them.
$script:NeoIPCTranslatorNameLimit = 10

function Export-NeoIPCTranslatorList {
    <#
    .SYNOPSIS
        Check the list of those who improved a translation, and write each product's part beside its documents.
    .DESCRIPTION
        Reads translators.yaml, which says by product and language whether people improved a translation, and which of
        them agreed to be named. For the reports, it writes reports/common/translators.<language>.yaml with the two
        entries of the language, improved_by_people and contributors.

        The names are those of people, so the list is checked as a whole before a file is written, and a list with a
        mistake ends the run: a name where nobody improved the translation, an address, an empty name, a name twice, a
        key that the list does not have, or more than 10 names for a language, for which somebody has to decide where
        they go. The check stands here, in the build, and not in the reports, which a department waits for.

        The files are build output: git ignores them, Invoke-Localization.ps1 writes them, and the reporting image
        keeps them with the rest of reports/common.
    .PARAMETER Path
        The list. Default: the repository's translators.yaml.
    .PARAMETER ReportDirectory
        The directory to write the reports' files to. Default: the repository's reports/common.
    .PARAMETER WhatIf
        Names each file that would be written, without writing any. The summary still comes out.
    .PARAMETER Confirm
        Asks before each file is written: -Confirm asks every time, -Confirm:$false never.
    .OUTPUTS
        For each product and language, a NeoIPC.TranslatorList object { Product; Language; ImprovedByPeople; Names;
        Path }: whether people improved the translation, and how many of them the documents name.
    .EXAMPLE
        Export-NeoIPCTranslatorList | Where-Object ImprovedByPeople

        Writes the files and shows the languages that people improved.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType('NeoIPC.TranslatorList')]
    param(
        [string]$Path = (Join-Path $PSScriptRoot '..' '..' '..' '..' 'translators.yaml'),
        [string]$ReportDirectory = (Join-Path $PSScriptRoot '..' '..' '..' '..' 'reports' 'common')
    )

    $source = (Resolve-Path -LiteralPath $Path -ErrorAction Stop).Path
    # The products whose documents print the names, each with the directory of its files.
    $directories = [ordered]@{ reports = (Resolve-Path -LiteralPath $ReportDirectory -ErrorAction Stop).Path }
    $text = Get-Content -Raw -LiteralPath $source
    $findings = @(Get-NeoIPCYamlPortabilityFinding -Text $text)
    if ($findings.Count -gt 0) {
        throw "'$source' is outside the portable subset of YAML 1.2.2: $(($findings | ForEach-Object { "$($_.Location): $($_.Message)" }) -join ' ')"
    }
    Import-Module powershell-yaml -ErrorAction Stop
    $products = $text | ConvertFrom-Yaml -Ordered
    foreach ($product in $directories.Keys) {
        if ($products -isnot [System.Collections.IDictionary] -or $products[$product] -isnot [System.Collections.IDictionary]) {
            throw "'$source' has no table '$product', which says for each language whether people improved its translation."
        }
    }
    $others = @($products.Keys | Where-Object { $_ -cnotin $directories.Keys })
    if ($others.Count -gt 0) {
        throw "'$source' has the product '$($others -join "', '")', whose documents print no names. Known: $($directories.Keys -join ', ')."
    }

    $entries = @(foreach ($product in $products.Keys) {
            foreach ($language in $products[$product].Keys) {
                [pscustomobject]@{
                    Product  = $product
                    Language = $language
                    Names    = @(Get-NeoIPCTranslatorName -Entry $products[$product][$language] -Language $language -Source "'$source', $product")
                    Improved = $products[$product][$language]['improved_by_people']
                    Path     = Join-Path $directories[$product] "translators.$language.yaml"
                }
            }
        })

    foreach ($entry in $entries) {
        $lines = @(
            '# Written by scripts/Invoke-Localization.ps1 from translators.yaml, where a change belongs.'
            "improved_by_people: $($entry.Improved ? 'true' : 'false')"
            "contributors:$($entry.Names.Count -eq 0 ? ' []' : '')"
            foreach ($name in $entry.Names) { "  - $(ConvertTo-NeoIPCYamlQuoted -Text $name)" }
        )
        if ($PSCmdlet.ShouldProcess($entry.Path, 'Write who improved the translation')) {
            Write-NeoIPCTextFile -Path $entry.Path -Text (($lines -join "`n") + "`n")
        }
        [pscustomobject]@{
            PSTypeName       = 'NeoIPC.TranslatorList'
            Product          = $entry.Product
            Language         = $entry.Language
            ImprovedByPeople = $entry.Improved
            Names            = $entry.Names.Count
            Path             = $entry.Path
        }
    }
}
