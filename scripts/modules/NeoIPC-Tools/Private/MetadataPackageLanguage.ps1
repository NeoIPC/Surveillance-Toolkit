#Requires -Version 7.6
# NeoIPC metadata pipeline — the languages a metadata package carries (private, not exported).
#
# metadata/package-languages.yml lists the languages whose translations the packages carry beside English. Each has three
# catalogues under po/: metadata.<language>.po for the form texts, antibiotics.<language>.po for the antimicrobial
# substances and their groups, and infectious_agents.<language>.po for the infectious agents. A catalogue of a language
# that is not listed reaches no package, however much of it is translated.
#
# A listed language is finished when every text the package shows in it has a translation that needs no editing. One that
# is not is warned of, and what is translated goes in; New-NeoIPCMetadataPackage -RequireCompleteTranslation refuses it.

# The three catalogues' base names, in the order their findings are reported.
$script:NeoIPCMetadataPackageCatalogues = @('metadata', 'antibiotics', 'infectious_agents')

function Assert-NeoIPCMetadataPackageLanguage {
    # Refuse a value that names no language a package can carry, naming where it stands. A code is what the catalogues'
    # file names and DHIS2's locales use alike: two or three lower-case letters, then, where the language needs it, an
    # underscore and a region (pt_BR). DHIS2 tells locales apart by case, so 'DE' would be a language of its own.
    #
    # Two groups of languages need more than their code. One whose catalogue names a script (zh_Hans, sr_Latn) is refused:
    # DHIS2 reads a script only behind a region (uz_UZ_Cyrl), so the package would have to spell it otherwise than the
    # catalogue does. And Hebrew, Indonesian, and Yiddish pass here, but DHIS2 compares a translation's locale with what
    # Java makes of the user's, and up to Java 16, on which DHIS2 2.40 runs, Java writes he, id, and yi as iw, in, and ji.
    [CmdletBinding()]
    param([Parameter(Mandatory)][AllowEmptyCollection()][AllowEmptyString()][string[]]$Language, [Parameter(Mandatory)][string]$Source)
    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    foreach ($code in $Language) {
        if ($code -cnotmatch '^[a-z]{2,3}(_[A-Z]{2})?$') {
            throw "$Source names '$code', which no package can carry: a code has two or three lower-case letters, with an underscore and a region in capitals where there is one (de, pt_BR), and names no script, which DHIS2 spells otherwise than the catalogues do."
        }
        if ($code -ceq 'en') { throw "$Source names 'en', but English is the language the package itself is written in and has no catalogue." }
        if (-not $seen.Add($code)) { throw "$Source names '$code' twice." }
    }
}

function Read-NeoIPCMetadataPackageLanguage {
    # The languages package-languages.yml lists, in its order; none where the directory has no such file.
    [CmdletBinding()]
    [OutputType([string[]])]
    param([Parameter(Mandatory)][string]$MetadataDirectory)
    $path = Join-Path $MetadataDirectory 'package-languages.yml'
    if (-not (Test-Path -LiteralPath $path)) { return }
    Import-Module powershell-yaml -ErrorAction Stop
    $file = Get-Content -LiteralPath $path -Raw | ConvertFrom-Yaml -Ordered
    if ($file -isnot [System.Collections.IDictionary] -or -not $file.Contains('languages')) {
        throw "'$path' has no key 'languages', the list of the languages the metadata packages carry."
    }
    $others = @($file.Keys | Where-Object { $_ -cne 'languages' })
    if ($others.Count -gt 0) { throw "'$path' has the key '$($others -join "', '")', where only 'languages' is read." }
    $list = $file['languages']
    if ($list -isnot [System.Collections.IList]) { throw "The key 'languages' of '$path' holds no list. Write [] for no language beside English." }
    [string[]]$languages = @($list | ForEach-Object { [string]$_ })
    Assert-NeoIPCMetadataPackageLanguage -Language $languages -Source "'$path'"
    $languages
}

function Assert-NeoIPCMetadataPackageCatalogue {
    # Refuse a language of which a catalogue is missing, naming every one. The names are compared with those the directory
    # holds rather than looked up, since a file system that ignores case would find metadata.DE.po for metadata.de.po here
    # and not on another machine.
    [CmdletBinding()]
    param([Parameter(Mandatory)][string[]]$Language, [Parameter(Mandatory)][string]$PoDirectory)
    if (-not (Test-Path -LiteralPath $PoDirectory -PathType Container)) { throw "PO directory not found: '$PoDirectory'." }
    $present = [System.Collections.Generic.HashSet[string]]::new([string[]]@(Get-ChildItem -LiteralPath $PoDirectory -File | ForEach-Object { $_.Name }), [System.StringComparer]::Ordinal)
    $missing = @(foreach ($code in $Language) {
            foreach ($catalogue in $script:NeoIPCMetadataPackageCatalogues) { if (-not $present.Contains("$catalogue.$code.po")) { "$catalogue.$code.po" } }
        })
    if ($missing.Count -gt 0) {
        throw "The metadata package lists a language without its catalogue: '$PoDirectory' has no $($missing -join ', '). A language of the package needs all three: $($script:NeoIPCMetadataPackageCatalogues -join ', ')."
    }
}

function Get-NeoIPCUnfinishedPackageTranslation {
    # Every text of the package that a language's catalogue has no finished translation of, as { Language; Catalogue; Text }:
    # one that is empty, that needs editing, that is absent, or whose English is not the package's. A translation that
    # reads like its English is finished, as with an infectious agent's Latin name. Unit holds the form texts
    # (Get-NeoIPCMetadataTranslationUnit), found by their context and their English; AntibioticText and AgentText the
    # lists' texts, found by their English alone. Text is the context of a form text and the English of a list's.
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string[]]$Language,
        [Parameter(Mandatory)][string]$PoDirectory,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Unit,
        [Parameter(Mandatory)][AllowEmptyCollection()][string[]]$AntibioticText,
        [Parameter(Mandatory)][AllowEmptyCollection()][string[]]$AgentText
    )
    $ordinal = [System.StringComparer]::Ordinal
    foreach ($code in $Language) {
        $read = { param([string]$Catalogue) Get-Content -LiteralPath (Join-Path $PoDirectory "$Catalogue.$code.po") -Raw }

        $englishByContext = [System.Collections.Generic.Dictionary[string, string]]::new($ordinal)
        foreach ($entry in (Read-NeoIPCMetadataPoText -Text (& $read 'metadata'))) {
            if (-not $entry.Fuzzy -and -not [string]::IsNullOrEmpty([string]$entry.Msgstr)) { $englishByContext[[string]$entry.Msgctxt] = [string]$entry.Msgid }
        }
        foreach ($u in $Unit) {
            $english = $null
            if (-not $englishByContext.TryGetValue([string]$u.Msgctxt, [ref]$english) -or $english -cne [string]$u.Msgid) {
                [pscustomobject]@{ Language = $code; Catalogue = "metadata.$code.po"; Text = [string]$u.Msgctxt }
            }
        }

        foreach ($list in @{ Catalogue = 'antibiotics'; Text = $AntibioticText }, @{ Catalogue = 'infectious_agents'; Text = $AgentText }) {
            $finished = [System.Collections.Generic.HashSet[string]]::new($ordinal)
            foreach ($entry in (Read-NeoIPCAntibioticPoText -Text (& $read $list.Catalogue))) {
                if (-not $entry.Fuzzy -and -not [string]::IsNullOrEmpty([string]$entry.Msgstr)) { [void]$finished.Add([string]$entry.Msgid) }
            }
            foreach ($text in $list.Text) {
                if (-not $finished.Contains($text)) { [pscustomobject]@{ Language = $code; Catalogue = "$($list.Catalogue).$code.po"; Text = $text } }
            }
        }
    }
}

function Format-NeoIPCUnfinishedPackageTranslation {
    # The findings of Get-NeoIPCUnfinishedPackageTranslation as one text: a line per language with its count out of Total,
    # and below it each catalogue's count with the first of its texts.
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][object[]]$Finding, [Parameter(Mandatory)][int]$Total)
    $shown = 5
    $lines = foreach ($language in ($Finding | Group-Object -Property Language -CaseSensitive)) {
        "$($language.Name): $($language.Count) of $Total texts have no finished translation"
        foreach ($catalogue in ($language.Group | Group-Object -Property Catalogue -CaseSensitive)) {
            $first = @($catalogue.Group | Select-Object -First $shown | ForEach-Object { $_.Text -replace '\s+', ' ' })
            $more = $catalogue.Count - $first.Count
            "  $($catalogue.Name): $($catalogue.Count), $($first -join '; ')$(if ($more -gt 0) { "; and $more more" })"
        }
    }
    $lines -join "`n"
}
