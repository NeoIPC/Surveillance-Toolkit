#Requires -Version 7.6
# Who improved a translation: one list for the repository, translators.yaml, which is kept by hand and read by no
# document. What a product's documents print of it is written beside them from here.

function Export-NeoIPCTranslatorList {
    <#
    .SYNOPSIS
        Check the list of those who improved a translation, and write each product's part beside its documents.
    .DESCRIPTION
        Reads translators.yaml, which says by product and language whether people improved a translation, and which of
        them agreed to be named. For the reports, it writes reports/common/translators.<language>.yaml with the two
        entries of the language, improved_by_people and contributors.

        The names are those of people, so the list is checked as a whole before a file is written, and a list with a
        mistake ends the run: a name where nobody improved the translation, what looks like an address or a number of a
        person, a name twice, a sign that cannot be seen or that the reports do not print, a key that the list does not
        have, or more than 10 names for a language, for which somebody has to decide where they go. The check stands
        here, in the build, and not in the reports, which a department waits for. What it says names the place in the
        list and never what stands there, since a build log is public.

        The files are build output: git ignores them, Invoke-Localization.ps1 writes them, and the reporting image
        keeps them with the rest of reports/common. The file of a language that has left the list is deleted, so that
        no report goes on naming people by it. A file that cannot be deleted or written ends the run.
    .PARAMETER Path
        The list. Default: the repository's translators.yaml.
    .PARAMETER ReportDirectory
        The directory to write the reports' files to. Default: the repository's reports/common.
    .PARAMETER WhatIf
        Names each file that would be written or deleted, without touching any. The summary still comes out.
    .PARAMETER Confirm
        Asks before each file is written or deleted: -Confirm asks every time, -Confirm:$false never.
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

    # A file that cannot be written or deleted goes on naming people, also one who has withdrawn, so the run ends there.
    $ErrorActionPreference = 'Stop'
    $source = (Resolve-Path -LiteralPath $Path).Path
    # The products whose documents print the names, each with the directory of its files.
    $directories = [System.Collections.Specialized.OrderedDictionary]::new([System.StringComparer]::Ordinal)
    $directories['reports'] = (Resolve-Path -LiteralPath $ReportDirectory).Path
    $text = Get-Content -Raw -LiteralPath $source
    $findings = @(Get-NeoIPCYamlPortabilityFinding -Text $text)
    if ($findings.Count -gt 0) {
        throw "'$source' has something that readers of YAML do not read alike, at $(($findings.Location | Select-Object -Unique) -join ', '). Put a name in quotation marks."
    }
    Import-Module powershell-yaml
    $products = $text | ConvertFrom-Yaml -Ordered
    foreach ($product in $directories.Keys) {
        if ($products -isnot [System.Collections.IDictionary] -or $products[$product] -isnot [System.Collections.IDictionary]) {
            throw "'$source' has no table '$product', which says for each language whether people improved its translation."
        }
    }
    $keys = @($products.Keys)
    foreach ($i in 0..($keys.Count - 1)) {
        if ($keys[$i] -cnotin $directories.Keys) {
            throw "'$source', product $($i + 1): its documents print no names. Those of these do: $($directories.Keys -join ', ')."
        }
    }

    $entries = @(foreach ($product in $products.Keys) {
            $position = 0
            foreach ($language in $products[$product].Keys) {
                $position++
                if ($language -cnotmatch '^[a-z]{2,3}$' -or $language -ceq 'en') {
                    throw "'$source', $product, language $($position): no document looks for it. A language has the code of two or three small letters by which the documents come in it, without a territory, and English is the original."
                }
                [pscustomobject]@{
                    Product  = $product
                    Language = $language
                    Names    = @(Get-NeoIPCTranslatorName -Entry $products[$product][$language] -At "'$source', $product, '$language'")
                    Improved = $products[$product][$language]['improved_by_people']
                    Path     = Join-Path $directories[$product] "translators.$language.yaml"
                }
            }
        })

    # Every file that this function writes begins with this line, and it deletes no other file.
    $mark = '# Written by scripts/Invoke-Localization.ps1 from translators.yaml, where a change belongs.'
    foreach ($product in $directories.Keys) {
        $listed = @(($entries | Where-Object Product -CEQ $product).Path)
        foreach ($file in Get-ChildItem -LiteralPath $directories[$product] -Filter 'translators.*.yaml' -File) {
            if ($file.FullName -in $listed -or (Get-Content -LiteralPath $file.FullName -TotalCount 1) -cne $mark) { continue }
            if ($PSCmdlet.ShouldProcess($file.FullName, 'Delete the file of a language that is not in the list')) { Remove-Item -LiteralPath $file.FullName -Force }
        }
    }

    foreach ($entry in $entries) {
        $lines = @(
            $mark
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
