#Requires -Version 7.6
# NeoIPC metadata pipeline — the languages a metadata package carries (private, not exported).
#
# metadata/package-languages.yml lists the languages whose translations the packages carry beside English. Each has three
# catalogues under po/: metadata.<language>.po for the form texts, antibiotics.<language>.po for the antimicrobial
# substances and their groups, and infectious_agents.<language>.po for the infectious agents. A catalogue of a language
# that is not listed reaches no package, however much of it is translated.
#
# The list gives each language, spelled as its catalogues spell it, the DHIS2 locale its translations are written under.
# The two can differ: DHIS2 shows a user the translations whose locale equals the user's own exactly, and it cannot offer
# every language under the name its catalogue has.
#
# A listed language is finished when every text the package shows in it has a translation that needs no editing. One that
# is not is warned of, and what is translated goes in; New-NeoIPCMetadataPackage -RequireCompleteTranslation refuses it.

# The three catalogues' base names, in the order their findings are reported.
$script:NeoIPCMetadataPackageCatalogues = @('metadata', 'antibiotics', 'infectious_agents')

# Why a text counts as unfinished, in the order the findings count them.
$script:NeoIPCUnfinishedTranslationReasons = @('absent', 'empty', 'in need of editing', 'made for another English text')

# The languages that DHIS2 offers without a country: those it registers when an instance first starts
# (I18nLocalePopulator.DEFAULT_LOCALES, the same in 2.40.12, 2.41.11, 2.42.7, and 2.43.3), and Indonesian under the code
# that Java writes for it up to version 16, on which DHIS2 2.40 runs.
#
# NEOIPC-COMPAT(dhis2-locale-country): remove the set, and the demand for a country, once no deployment runs a DHIS2
# release below 2.42. Until then DHIS2 registers a further language only with a country (LocaleController.addLocale
# answers 409 without one), so that a translation written under the bare language, such as uk, would reach no user.
$script:NeoIPCDhis2InitialLocales = [System.Collections.Generic.HashSet[string]]::new([string[]]@(
        'af', 'am', 'ar', 'bi', 'de', 'dz', 'en', 'es', 'fa', 'fr', 'gu', 'hi', 'id', 'in', 'it', 'km', 'lo', 'my', 'ne', 'nl',
        'no', 'ps', 'pt', 'ru', 'rw', 'sw', 'tg', 'vi', 'zh'), [System.StringComparer]::Ordinal)

function ConvertTo-NeoIPCMetadataPackageLanguage {
    # A table of languages, each with its DHIS2 locale, as the ordered table the package build reads, whose keys tell case
    # apart. Refuses an entry that no package can carry, naming where it stands (Source).
    #
    # Hebrew, Indonesian, and Yiddish need care that this does not take: DHIS2 compares a translation's locale with what
    # Java makes of the user's, and up to Java 16, on which DHIS2 2.40 runs, Java writes he, id, and yi as iw, in, and ji.
    # A package for 2.40 therefore names Hebrew iw_IL, and one for 2.41 he_IL.
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param([Parameter(Mandatory)][AllowEmptyCollection()][System.Collections.IDictionary]$Language, [Parameter(Mandatory)][string]$Source)
    $languages = [System.Collections.Specialized.OrderedDictionary]::new([System.StringComparer]::Ordinal)
    $catalogueByLocale = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::Ordinal)
    foreach ($key in $Language.Keys) {
        $code = [string]$key
        $locale = [string]$Language[$key]
        if ($code -cnotmatch '^[a-z]{2,3}(_[A-Z][a-z]{3})?(_[A-Z]{2})?$') {
            throw "$Source names the language '$code', but no catalogue can be named so: a code has two or three lower-case letters, and a script (zh_Hans) or a country in capitals (pt_BR) behind an underscore where there is one."
        }
        if ($code -ceq 'en') { throw "$Source names the language 'en', but English is the language the package itself is written in and has no catalogue." }
        if (-not $locale) { throw "$Source gives the language '$code' no locale, under which DHIS2 is to offer it, such as de or uk_UA." }
        if ($locale -ceq 'en') { throw "$Source gives the language '$code' the locale 'en', under which it would replace the package's own English texts." }
        if (-not $script:NeoIPCDhis2InitialLocales.Contains($locale)) {
            if ($locale -cmatch '^[a-z]{2,3}$') {
                throw "$Source gives the language '$code' the locale '$locale', which DHIS2 cannot offer: up to 2.41 it registers a language only with a country, such as uk_UA, but for those that a new instance knows from the start ($(@($script:NeoIPCDhis2InitialLocales | Sort-Object) -join ', '))."
            }
            $country = if ($locale -cmatch '^[a-z]{2}_(?<country>[A-Z]{2})$') { $Matches['country'] }
            $known = if ($country) { try { [System.Globalization.RegionInfo]::new($country).TwoLetterISORegionName -ceq $country } catch [System.ArgumentException] { $false } }
            if (-not $known) {
                throw "$Source gives the language '$code' the locale '$locale', which DHIS2 cannot register: a locale is a language of two lower-case letters, an underscore, and the code of an existing country in capitals, such as uk_UA."
            }
        }
        if ($catalogueByLocale.ContainsKey($locale)) { throw "$Source gives the languages '$($catalogueByLocale[$locale])' and '$code' one locale, '$locale'." }
        $catalogueByLocale[$locale] = $code
        $languages[$code] = $locale
    }
    $languages
}

function Read-NeoIPCMetadataPackageLanguage {
    # The languages package-languages.yml lists with their DHIS2 locales, in its order; none where the directory has no
    # such file.
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param([Parameter(Mandatory)][string]$MetadataDirectory)
    $path = Join-Path $MetadataDirectory 'package-languages.yml'
    if (-not (Test-Path -LiteralPath $path)) { return [System.Collections.Specialized.OrderedDictionary]::new([System.StringComparer]::Ordinal) }
    Import-Module powershell-yaml -ErrorAction Stop
    $file = Get-Content -LiteralPath $path -Raw | ConvertFrom-Yaml -Ordered
    if ($file -isnot [System.Collections.IDictionary] -or -not $file.Contains('languages')) {
        throw "'$path' has no key 'languages', the table of the languages the metadata packages carry."
    }
    $others = @($file.Keys | Where-Object { $_ -cne 'languages' })
    if ($others.Count -gt 0) { throw "'$path' has the key '$($others -join "', '")', where only 'languages' is read." }
    if ($file['languages'] -isnot [System.Collections.IDictionary]) {
        throw "The key 'languages' of '$path' holds no table that gives each language its DHIS2 locale, such as uk: uk_UA. Write {} for no language beside English."
    }
    ConvertTo-NeoIPCMetadataPackageLanguage -Language $file['languages'] -Source "'$path'"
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
    # Every text of the package that a language's catalogue has no finished translation of, as { Language; Catalogue; Text;
    # Reason }, the reason being one of $NeoIPCUnfinishedTranslationReasons. A translation that reads like its English is
    # finished, as with an infectious agent's Latin name. Unit holds the form texts (Get-NeoIPCMetadataTranslationUnit),
    # found by their context and compared by their English; AntibioticText and AgentText the lists' texts, found by their
    # English, so that one whose English has changed is absent. Text is the context of a form text and the English of a
    # list's.
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string[]]$Language,
        [Parameter(Mandatory)][string]$PoDirectory,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Unit,
        [Parameter(Mandatory)][AllowEmptyCollection()][string[]]$AntibioticText,
        [Parameter(Mandatory)][AllowEmptyCollection()][string[]]$AgentText
    )
    $absent, $empty, $needsEditing, $otherEnglish = $script:NeoIPCUnfinishedTranslationReasons
    $reasonOf = {
        param($Entry, [string]$English)
        if (-not $Entry) { $absent }
        elseif ([string]$Entry.Msgid -cne $English) { $otherEnglish }
        elseif ([string]::IsNullOrWhiteSpace([string]$Entry.Msgstr)) { $empty }
        elseif ($Entry.Fuzzy) { $needsEditing }
    }
    foreach ($code in $Language) {
        $read = { param([string]$Catalogue) Get-Content -LiteralPath (Join-Path $PoDirectory "$Catalogue.$code.po") -Raw }

        $byContext = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::Ordinal)
        foreach ($entry in (Read-NeoIPCMetadataPoText -Text (& $read 'metadata'))) { $byContext[[string]$entry.Msgctxt] = $entry }
        foreach ($u in $Unit) {
            $entry = $null
            [void]$byContext.TryGetValue([string]$u.Msgctxt, [ref]$entry)
            $reason = & $reasonOf $entry ([string]$u.Msgid)
            if ($reason) { [pscustomobject]@{ Language = $code; Catalogue = "metadata.$code.po"; Text = [string]$u.Msgctxt; Reason = $reason } }
        }

        foreach ($list in @{ Catalogue = 'antibiotics'; Text = $AntibioticText }, @{ Catalogue = 'infectious_agents'; Text = $AgentText }) {
            $byEnglish = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::Ordinal)
            foreach ($entry in (Read-NeoIPCAntibioticPoText -Text (& $read $list.Catalogue))) { $byEnglish[[string]$entry.Msgid] = $entry }
            foreach ($text in $list.Text) {
                $entry = $null
                [void]$byEnglish.TryGetValue($text, [ref]$entry)
                $reason = & $reasonOf $entry $text
                if ($reason) { [pscustomobject]@{ Language = $code; Catalogue = "$($list.Catalogue).$code.po"; Text = $text; Reason = $reason } }
            }
        }
    }
}

function Format-NeoIPCUnfinishedPackageTranslation {
    # The findings of Get-NeoIPCUnfinishedPackageTranslation as one text: a line per language with its count out of Total,
    # and below it each catalogue's counts by reason with the first of its texts.
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][object[]]$Finding, [Parameter(Mandatory)][int]$Total)
    $shown = 5
    $lines = foreach ($language in ($Finding | Group-Object -Property Language -CaseSensitive)) {
        "$($language.Name): $($language.Count) of $Total texts have no finished translation"
        foreach ($catalogue in ($language.Group | Group-Object -Property Catalogue -CaseSensitive)) {
            $counts = @(foreach ($reason in $script:NeoIPCUnfinishedTranslationReasons) {
                    $count = @($catalogue.Group | Where-Object { $_.Reason -ceq $reason }).Count
                    if ($count -gt 0) { "$count $reason" }
                })
            $counted = if ($counts.Count -gt 2) { "$($counts[0..($counts.Count - 2)] -join ', '), and $($counts[-1])" } else { $counts -join ' and ' }
            $first = @($catalogue.Group | Select-Object -First $shown | ForEach-Object { $_.Text -replace '\s+', ' ' })
            $more = $catalogue.Count - $first.Count
            "  $($catalogue.Name): $counted, $($first -join '; ')$(if ($more -gt 0) { "; and $more more" })"
        }
    }
    $lines -join "`n"
}

function Get-NeoIPCSharedOptionName {
    # The names that two or more options of one option set show in a language, as { Language; OptionSet; Name; Code }, an
    # option without a translation showing its English. Tracker Capture finds an option's code by the name it shows and
    # takes the first that matches (OptionSetService.getCode in d2-tracker/dhis2.angular.services.js), comparing exactly,
    # so it would store every other option of that name as the first. Language is the package's table of languages.
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)]$Package, [Parameter(Mandatory)][System.Collections.IDictionary]$Language)
    $ordinal = [System.StringComparer]::Ordinal
    $setCode = [System.Collections.Generic.Dictionary[string, string]]::new($ordinal)
    foreach ($set in @($Package['optionSets'])) { if ($set) { $setCode[[string]$set['id']] = [string]$set['code'] } }
    foreach ($code in $Language.Keys) {
        $locale = [string]$Language[$code]
        $codesByName = [System.Collections.Specialized.OrderedDictionary]::new($ordinal)
        foreach ($option in @($Package['options'])) {
            if (-not $option) { continue }
            $shown = [string]$option['name']
            foreach ($t in @($option['translations'])) { if ($t -and [string]$t['locale'] -ceq $locale -and [string]$t['property'] -ceq 'NAME') { $shown = [string]$t['value'] } }
            $key = "$([string]$option['optionSet']['id'])`n$shown"
            if (-not $codesByName.Contains($key)) { $codesByName[$key] = [System.Collections.Generic.List[string]]::new() }
            $codesByName[$key].Add([string]$option['code'])
        }
        foreach ($key in $codesByName.Keys) {
            if ($codesByName[$key].Count -lt 2) { continue }
            $setId, $name = $key -split "`n", 2
            [pscustomobject]@{ Language = [string]$code; OptionSet = $setCode[$setId]; Name = $name; Code = $codesByName[$key].ToArray() }
        }
    }
}
