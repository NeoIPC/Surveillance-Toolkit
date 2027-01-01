#Requires -Version 7.6
# The checks of one language's entry in translators.yaml, for Export-NeoIPCTranslatorList (Public/TranslatorList.ps1).

function Get-NeoIPCTranslatorName {
    # The names of a language's entry, in their order, or a refusal of the entry. What is refused as an address is not
    # repeated in the message, which a public build log keeps.
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][AllowNull()][object]$Entry,
        [Parameter(Mandatory)][string]$Language,
        [Parameter(Mandatory)][string]$Source
    )
    $at = "$Source, '$Language'"
    if ($Language -cnotmatch '^[a-z]{2,3}(_[A-Z]{2})?$' -or $Language -ceq 'en') {
        throw "$Source has the language '$Language', which is no code of a translation, such as de or pt_BR."
    }
    if ($Entry -isnot [System.Collections.IDictionary]) { throw "$at has no entry with 'improved_by_people'." }
    $others = @($Entry.Keys | Where-Object { $_ -cnotin 'improved_by_people', 'contributors' })
    if ($others.Count -gt 0) {
        throw "$at has the key '$($others -join "', '")'. It takes 'improved_by_people' and 'contributors' alone: nothing else of a person belongs here."
    }
    if ($Entry['improved_by_people'] -isnot [bool]) { throw "$at does not say by 'improved_by_people' whether people improved the translation, true or false." }
    if (-not $Entry['improved_by_people']) {
        if ($Entry.Contains('contributors')) { throw "$at has 'contributors' where 'improved_by_people' is false." }
        return
    }
    $names = $Entry['contributors']
    if ($names -isnot [System.Collections.IList] -or @($names | Where-Object { $_ -isnot [string] }).Count -gt 0) {
        throw "$at has no 'contributors' that are a list of names. Write [] where nobody is named."
    }
    if (@($names | Where-Object { $_ -match '[@<>]|://' }).Count -gt 0) {
        throw "$at has an address among its 'contributors', who stand there by their names alone."
    }
    if (@($names | Where-Object { [string]::IsNullOrWhiteSpace($_) }).Count -gt 0) { throw "$at has an empty name among its 'contributors'." }
    if (@($names | Where-Object { $_ -match '[\x00-\x1F\x7F]' }).Count -gt 0) {
        throw "$at has a line break or another control character in a name among its 'contributors'."
    }
    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    foreach ($name in $names) {
        if (-not $seen.Add($name.Trim())) { throw "$at has the name '$name' twice among its 'contributors'." }
    }
    if ($names.Count -gt $script:NeoIPCTranslatorNameLimit) {
        throw "$at has $($names.Count) names, and the sentence that prints them holds $($script:NeoIPCTranslatorNameLimit). Decide where a longer list goes."
    }
    foreach ($name in $names) { $name.Trim() }
}
