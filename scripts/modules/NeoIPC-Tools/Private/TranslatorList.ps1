#Requires -Version 7.6
# The checks of one language's entry in translators.yaml, for Export-NeoIPCTranslatorList (Public/TranslatorList.ps1).

# A document has the names in one sentence, which does not hold any number of them.
$script:NeoIPCTranslatorNameLimit = 10

# The signs that a name can have, as the inside of a character class: what ASCII prints, the letters of the Latin, the
# Greek, and the Cyrillic script with their marks, and the typographer's hyphens, dashes, and quotation marks. The text
# font of the Reference Report and the Partner Report, EB Garamond, has all of these and no letter of another script,
# which would print as an empty box and end the file's conformance with PDF/A. TranslatorList.Tests.ps1 holds the list
# to the font.
$script:NeoIPCTranslatorNameSigns = -join @(
    '\x20-\x7E'
    '\u00AA\u00BA\u00C0-\u00D6\u00D8-\u00F6\u00F8-\u02AF\u1E00-\u1EFF\u2C60-\u2C7F'
    '\u02B0-\u02BF\u0300-\u033E'
    '\u0386\u0388-\u038A\u038C\u038E-\u03A1\u03A3-\u03CF\u1F00-\u1FFC'
    '\u0400-\u045F\u0462\u0463\u0472-\u0475\u048A-\u04FF\u0510-\u0513\u051A-\u051D\u0524-\u0529\u052E\u052F'
    '\u00AB\u00B4\u00B7\u00BB\u2010\u2011\u2013\u2014\u2018-\u201A\u201C-\u201E\u2026\u2039\u203A'
)

# The endings of web addresses in the countries of the surveillance and its languages, and the general ones.
$script:NeoIPCWebAddressEndings = 'com|org|net|info|eu|at|be|ch|cz|de|dk|ee|es|fi|fr|gr|ie|it|lt|lu|lv|nl|no|pl|pt|se|ua|uk|za'

function Get-NeoIPCTranslatorName {
    # The names of a language's entry, in their order and each in Unicode's composed form with single spaces, or a refusal
    # of the entry. A public build log keeps the message, so a refusal gives a name's place in the list and never the name
    # or another value of the entry.
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][AllowNull()][object]$Entry,
        # Where the entry stands, for the message.
        [Parameter(Mandatory)][string]$At
    )
    if ($Entry -isnot [System.Collections.IDictionary]) { throw "$At has no entry with 'improved_by_people'." }
    if (@($Entry.Keys | Where-Object { $_ -cnotin 'improved_by_people', 'contributors' }).Count -gt 0) {
        throw "$At has a key beside 'improved_by_people' and 'contributors'. Nothing else of a person belongs here."
    }
    if ($Entry['improved_by_people'] -isnot [bool]) { throw "$At does not say by 'improved_by_people' whether people improved the translation, true or false." }
    if (-not $Entry['improved_by_people']) {
        if ($Entry.Contains('contributors')) { throw "$At has 'contributors' where 'improved_by_people' is false." }
        return
    }
    $given = $Entry['contributors']
    if ($given -isnot [System.Collections.IList] -or @($given | Where-Object { $_ -isnot [string] }).Count -gt 0) {
        throw "$At has no 'contributors' that are a list of names. Write [] where nobody is named."
    }

    $names = [System.Collections.Generic.List[string]]::new()
    foreach ($text in $given) {
        $place = "$At, name $($names.Count + 1)"
        # Before the white space is brought into one form, since a line break and a tab are white space as well.
        if ($text -cmatch '[\p{C}\p{Zl}\p{Zp}]') { throw "$place has a line break or another sign that cannot be seen." }
        $name = ($text.Normalize([System.Text.NormalizationForm]::FormC) -replace '\s+', ' ').Trim()
        if ($name.Length -eq 0) { throw "$place is empty." }
        # The two checks for an address catch the slips of a person who copies a name with what stands beside it, and not
        # every address. First an at-sign, also a wide or a small one or the word in brackets, an angle bracket, a slash,
        # and the beginning of a web address.
        if ($name -match '[@\uFF20\uFE6B<>/]|[([{]\s*[aä]t\s*[)\]}]|\bwww\.|\bmailto:') {
            throw "$place has an address, and a name stands alone here."
        }
        # Then the end of one: a full stop with small letters behind it, or with one of the usual endings in any letters.
        # "J.R.", "St.John", "A.van Dijk", and "M.Ch." are none, since a single letter counts before a usual ending in
        # small letters alone.
        $ending = $script:NeoIPCWebAddressEndings
        if ($name -cmatch "[\p{L}\p{Nd}]{2,}\.(?:\p{Ll}{2,}|(?i:$ending)\b)|[\p{L}\p{Nd}]\.(?:$ending)\b") {
            throw "$place has a full stop between two words, as an address has, and a name stands alone here. Put a space behind an abbreviation."
        }
        # A pseudonym can have a year. A telephone number, or the identifier of a researcher, has more digits.
        if ([regex]::Matches($name, '\p{Nd}').Count -gt 4) { throw "$place has more than 4 digits, as a telephone number or an identifier has." }
        if ($name -cnotmatch '\p{L}') { throw "$place has no letter." }
        if ($name -cmatch "[^$script:NeoIPCTranslatorNameSigns]") {
            throw "$place has a sign that is not among those that the reports print, which are above all the letters of the Latin, the Greek, and the Cyrillic script. Its bearer has to give a spelling in one of these."
        }
        $same = $names.IndexOf($name)
        if ($same -ge 0) { throw "$place is the same as name $($same + 1)." }
        $names.Add($name)
    }
    if ($names.Count -gt $script:NeoIPCTranslatorNameLimit) {
        throw "$At has $($names.Count) names, and the sentence that prints them holds $script:NeoIPCTranslatorNameLimit. Decide where a longer list goes."
    }
    $names
}
