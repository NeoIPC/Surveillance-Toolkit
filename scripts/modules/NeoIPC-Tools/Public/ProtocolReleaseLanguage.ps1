#Requires -Version 7.6
# The languages a release of the NeoIPC Core Protocol may publish.
#
# doc/protocol/release-languages.yml lists, per language, the day an expert approved its infection definitions and a
# digest of the texts that approval covered. A language that is not listed is built for the working editions and
# carries the notice that no expert has approved it, but it reaches no release: publishing an infection definition
# that nobody read would put an unreviewed clinical rule in front of a hospital.
#
# The digest is printed by scripts/protocol-release-digest.py over the committed sources of the set the approval
# answers for: the "Infection Definitions" chapter of the protocol, the two sections that state which infections are
# counted, and the definition files. It moves when a text, a translation, or the width of the set changes, so an
# approval is tied to exactly the texts it covered, whoever reads them later.
#
# A listed language is published only when its texts are also translated: po4a wrote its sources, and no text of the
# set stands empty or marked as needing editing. Otherwise the release leaves it out and names why, in its own words
# and in the log.

# The shape of a digest, as the list and the script spell it: the algorithm, a colon, and sixty-four lower-case hex digits.
$script:NeoIPCProtocolReleaseDigestPattern = '^sha256:[0-9a-f]{64}$'

function Read-NeoIPCProtocolReleaseLanguage {
    <#
    .SYNOPSIS
        Reads the languages doc/protocol/release-languages.yml lists for the Core Protocol's releases.

    .DESCRIPTION
        Returns the listed languages in the order the file gives them, an ordered table keyed by language
        code, each with its day of approval (Approved) and the digest of the texts that approval covered
        (Digest); no language where the directory has no such file. Refuses a file whose shape is not the
        one the release reads.

    .PARAMETER ProtocolDirectory
        The directory standing at doc/protocol, which holds release-languages.yml beside the protocol.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param([Parameter(Mandatory)][string]$ProtocolDirectory)
    $path = Join-Path $ProtocolDirectory 'release-languages.yml'
    if (-not (Test-Path -LiteralPath $path)) { return [System.Collections.Specialized.OrderedDictionary]::new([System.StringComparer]::Ordinal) }
    Import-Module powershell-yaml -ErrorAction Stop
    $file = Get-Content -LiteralPath $path -Raw | ConvertFrom-Yaml -Ordered
    if ($file -isnot [System.Collections.IDictionary] -or -not $file.Contains('languages')) {
        throw "'$path' has no key 'languages', the table of the languages whose infection definitions an expert approved."
    }
    $others = @($file.Keys | Where-Object { $_ -cne 'languages' })
    if ($others.Count -gt 0) { throw "'$path' has the key '$($others -join "', '")', where only 'languages' is read." }
    if ($file['languages'] -isnot [System.Collections.IDictionary]) {
        throw "The key 'languages' of '$path' holds no table that gives each language its day of approval and its digest, such as de: {approved: 2026-12-15, digest: sha256:...}. Write {{}} for no approved language."
    }
    $languages = [System.Collections.Specialized.OrderedDictionary]::new([System.StringComparer]::Ordinal)
    foreach ($key in $file['languages'].Keys) {
        $code = [string]$key
        if ($code -cnotmatch '^[a-z]{2,3}(_[A-Z][a-z]{3})*(_[A-Z]{2})?$') {
            throw "$path names the language '$code', but no catalogue is named so: a code has two or three lower-case letters, with a script (zh_Hans) or a country in capitals (pt_BR) behind an underscore where there is one."
        }
        if ($code -ceq 'en') { throw "$path names the language 'en', but English is the language the protocol is written in and needs no approval beside the authors'." }
        $entry = $file['languages'][$key]
        if ($entry -isnot [System.Collections.IDictionary]) {
            throw "$path gives the language '$code' no table of its approval, where 'approved' and 'digest' stand."
        }
        $approved = [string]$entry['approved']
        $digest = [string]$entry['digest']
        if (-not $approved) { throw "$path gives the language '$code' no 'approved' day, the day an expert approved its infection definitions, written 2026-12-15." }
        # The day is read on the calendar, not only in its shape: 2026-13-45 is written like a day and is none.
        $day = [datetime]::MinValue
        $dayStyles = [System.Globalization.DateTimeStyles]::None
        if (-not [datetime]::TryParseExact($approved, 'yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture, $dayStyles, [ref]$day)) {
            throw "$path gives the language '$code' the 'approved' day '$approved', which is not a day written 2026-12-15."
        }
        if (-not $digest) { throw "$path gives the language '$code' no 'digest', the digest of the texts that approval covered, as scripts/protocol-release-digest.py prints it." }
        if ($digest -cnotmatch $script:NeoIPCProtocolReleaseDigestPattern) {
            throw "$path gives the language '$code' the digest '$digest', which is not one: the algorithm, a colon, and sixty-four lower-case hexadecimal digits, as scripts/protocol-release-digest.py prints it."
        }
        $languages[$code] = [pscustomobject]@{ Approved = $approved; Digest = $digest }
    }
    $languages
}

function Get-NeoIPCProtocolTranslationDigest {
    <#
    .SYNOPSIS
        The digest a catalogue's language currently earns over the infection-definitions set.

    .DESCRIPTION
        Runs scripts/protocol-release-digest.py over the catalogue against the protocol's committed sources
        and returns the digest the list carries, with the count of texts covered and the texts that have no
        finished translation. The digest is what a language's approval answers for; it moves when a text, a
        translation, or the width of the set changes. Refuses a catalogue the script cannot read.

    .PARAMETER Catalogue
        The gettext catalogue of one language, po/documentation.<language>.po.

    .PARAMETER ProtocolDirectory
        The directory standing at doc/protocol, which holds the protocol and its definitions.

    .PARAMETER Python
        The interpreter to run the script with, as the build resolves it.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$Catalogue,
        [Parameter(Mandatory)][string]$ProtocolDirectory,
        [Parameter(Mandatory)][string]$Python
    )
    $scriptPath = Join-Path (Join-Path $script:NeoIPCRepoRoot 'scripts') 'protocol-release-digest.py'
    $arguments = @(
        $scriptPath, $Catalogue,
        '--master', (Join-Path $ProtocolDirectory 'NeoIPC-Core-Protocol.adoc'),
        '--definitions', (Join-Path $ProtocolDirectory 'definitions')
    )
    # The streams merge so that the script's diagnostic on refusal reaches the message thrown below;
    # on success the script writes nothing to standard error, and the JSON arrives alone.
    $output = & $Python @arguments 2>&1
    $text = ($output | Out-String).Trim()
    if ($LASTEXITCODE -ne 0) { throw "scripts/protocol-release-digest.py refused '$Catalogue' with its exit code $LASTEXITCODE`: $text" }
    $report = $text | ConvertFrom-Json
    [pscustomobject]@{
        Digest     = "sha256:$($report.digest)"
        Count      = [int]$report.count
        Incomplete = @($report.incomplete | ForEach-Object { [pscustomobject]@{ Msgid = [string]$_.msgid; Reason = [string]$_.reason } })
    }
}

function Resolve-NeoIPCProtocolReleaseLanguage {
    <#
    .SYNOPSIS
        Which of the built languages a release of the Core Protocol may publish.

    .DESCRIPTION
        Reads the list and digests the built languages, and returns { Publishable; Withheld; Missing }.
        Only a language the list carries, whose digest still covers what its catalogue holds, whose texts
        of the set are all finished, and whose sources po4a wrote, is published; the rest are withheld, each
        naming why. A language the list carries but the caller's set does not hold at all is Missing: the
        release build fails over that, since the list promised the language to its readers.

    .PARAMETER ProtocolDirectory
        The directory standing at doc/protocol, which holds the list and the protocol.

    .PARAMETER PoDirectory
        The directory holding the gettext catalogues, po/documentation.<language>.po.

    .PARAMETER Language
        The languages the caller built, whose sources po4a wrote; an empty set is a release with English
        alone.

    .PARAMETER Python
        The interpreter to digest with, as the build resolves it.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$ProtocolDirectory,
        [Parameter(Mandatory)][string]$PoDirectory,
        [Parameter(Mandatory)][AllowEmptyCollection()][string[]]$Language,
        [Parameter(Mandatory)][string]$Python
    )
    $listed = Read-NeoIPCProtocolReleaseLanguage -ProtocolDirectory $ProtocolDirectory
    $built = @($Language)
    $missing = @(foreach ($code in $listed.Keys) {
            if ($built -cnotcontains $code) {
                [pscustomobject]@{ Language = $code; Reason = 'is listed for the release, but the build holds no sources of it, so po4a wrote none' }
            }
        })
    $publishable = [System.Collections.Generic.List[string]]::new()
    $withheld = [System.Collections.Generic.List[object]]::new()
    foreach ($code in $Language) {
        $catalogue = Join-Path $PoDirectory "documentation.$code.po"
        if (-not (Test-Path -LiteralPath $catalogue)) {
            $withheld.Add([pscustomobject]@{ Language = $code; Reason = "no catalogue '$catalogue' is there" })
            continue
        }
        if (-not $listed.Contains($code)) {
            $withheld.Add([pscustomobject]@{ Language = $code; Reason = 'is not listed in release-languages.yml, where a release language stands with its day of approval and its digest' })
            continue
        }
        $approval = $listed[$code]
        $result = Get-NeoIPCProtocolTranslationDigest -Catalogue $catalogue -ProtocolDirectory $ProtocolDirectory -Python $Python
        if ($result.Incomplete.Count -gt 0) {
            $counts = @(foreach ($reason in @('empty', 'in need of editing')) {
                    $n = @($result.Incomplete | Where-Object { $_.Reason -ceq $reason }).Count
                    if ($n -gt 0) { "$n $reason" }
                })
            $withheld.Add([pscustomobject]@{ Language = $code; Reason = "$($result.Incomplete.Count) of its $($result.Count) texts of the infection definitions have no finished translation ($($counts -join ', '))" })
            continue
        }
        if ($result.Digest -cne $approval.Digest) {
            $withheld.Add([pscustomobject]@{ Language = $code; Reason = "holds texts that changed since the approval of $($approval.Approved): its digest is $($result.Digest), the list carries $($approval.Digest)" })
            continue
        }
        $publishable.Add($code)
    }
    [pscustomobject]@{ Publishable = @($publishable); Withheld = @($withheld); Missing = $missing }
}
