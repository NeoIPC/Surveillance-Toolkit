#Requires -Version 7.6

# Writing AsciiDoc from texts that are no AsciiDoc, such as names, definitions, and identifiers.

function ConvertTo-NeoIPCAsciiDocText {
    # The AsciiDoc that prints a text as it is, inline or in a table cell: each character AsciiDoc could read as markup
    # is written as a character reference, which every Asciidoctor converter prints as the character, and each run of
    # white space, line breaks among it, as one space. An apostrophe stays, for Asciidoctor to typeset. With LinkText,
    # the characters that end or divide the text of a link are written as references too.
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Text, [switch]$LinkText)

    # Of the parentheses, those of the symbols (C), (R), and (TM) and of an index term; of the hyphens, those that would
    # make a dash or an arrow; of the full stops, the first of an ellipsis; and the colon of an address and the at sign
    # of an e-mail address, which would become links.
    $pattern = '[\\*_`#+^~\[\]{}|<>&@]|\((?=C\)|R\)|TM\)|\()|(?<=-)-|-(?=>)|\.(?=\.\.)|:(?=//)'
    if ($LinkText) { $pattern += '|[,"=]' }
    [regex]::Replace(($Text -replace '\s+', ' '), $pattern, { param($match) "&#$([int]$match.Value[0]);" })
}

function ConvertTo-NeoIPCAsciiDocLink {
    # An AsciiDoc link that opens in a new window. The address stands in an inline passthrough, so that no character of
    # it is read as markup; one that would end the passthrough or the table cell is refused.
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Url, [Parameter(Mandatory)][string]$Text)

    if ($Url -cnotmatch '\Ahttps://[^\s|\[\]]+\z' -or $Url.Contains('++')) { throw "The address '$Url' cannot be written as an AsciiDoc link." }
    "link:++$Url++[$(ConvertTo-NeoIPCAsciiDocText -Text $Text -LinkText),window=_blank]"
}

function Get-NeoIPCEvidenceUrl {
    # The address of an item of evidence in the form the classification's checks require: a DOI's at doi.org, its suffix
    # percent-encoded but for the slashes, or a PubMed identifier's at PubMed.
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Evidence)

    if ($Evidence.StartsWith('doi:', [System.StringComparison]::Ordinal)) {
        return 'https://doi.org/' + ([uri]::EscapeDataString($Evidence.Substring(4)) -replace '%2F', '/')
    }
    if ($Evidence.StartsWith('PMID:', [System.StringComparison]::Ordinal)) { return "https://pubmed.ncbi.nlm.nih.gov/$($Evidence.Substring(5))/" }
    throw "The evidence '$Evidence' is neither a DOI nor a PMID."
}
