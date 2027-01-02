#Requires -Version 7.6

<#
.SYNOPSIS
    Pester v6 tests for the languages a protocol release may publish: the list in
    doc/protocol/release-languages.yml, the digest each approval answers for, and the decision the
    release build takes from the two.
.DESCRIPTION
    Run: Invoke-Pester ./scripts/modules/NeoIPC-Tools/Tests/ProtocolReleaseLanguage.Tests.ps1
#>

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '..') -Force

InModuleScope 'NeoIPC-Tools' {
    BeforeAll {
        $script:python = (Get-Command python | Select-Object -First 1).Source

        function Write-TestText([string]$Path, [string]$Text) {
            $parent = Split-Path -Parent $Path
            if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
            [System.IO.File]::WriteAllText($Path, ($Text -replace "`r`n", "`n"), [System.Text.UTF8Encoding]::new($false))
        }

        function New-TestProtocolDirectory([string]$Name, [string]$LanguageList) {
            # The smallest protocol directory the reader reads: the master with the three sections of
            # the set, one definition file, and po/ beside the directory. $LanguageList is the text of
            # release-languages.yml; without it, the file is absent.
            $dir = Join-Path $TestDrive $Name
            Write-TestText (Join-Path $dir 'NeoIPC-Core-Protocol.adoc') (
                "= A Protocol`n`n" +
                "[#sec-collect-device-associated-infection]`n==== Device-associated Infection`nBody A`n`n" +
                "[#sec-collect-secondary-bloodstream-infection]`n==== Secondary Bloodstream Infection`nBody B`n`n" +
                "[#sec-def]`n== Infection Definitions`n=== The First`ninclude::{locale-dir}/definitions/Definition-One.adoc[]`n`n" +
                "=== The Second`nBody D`n`n[#sec-dd]`n== Data Dictionary`nAlso out.`n")
            Write-TestText (Join-Path $dir 'definitions/Definition-One.adoc') ".. Definition One`nDefinition body one`n"
            if ($PSBoundParameters.ContainsKey('LanguageList')) { Write-TestText (Join-Path $dir 'release-languages.yml') $LanguageList }
            $dir
        }

        function New-TestCatalogue([string]$Name, [string]$Entries) {
            # A po/ directory holding one documentation catalogue with the given entries.
            $dir = Join-Path $TestDrive $Name
            $header = "msgid `"`"`nmsgstr `"`"`n`"MIME-Version: 1.0\n`"`n`"Content-Type: text/plain; charset=UTF-8\n`"`n`n"
            Write-TestText (Join-Path $dir 'documentation.de.po') ($header + $Entries)
            $dir
        }

        function Format-TestEntry([string]$File, [int]$Line, [string]$English, [string]$Translation, [switch]$Fuzzy) {
            "#: $File`:$Line`n$(if ($Fuzzy) { "#, fuzzy`n" })msgid `"$English`"`nmsgstr `"$Translation`"`n"
        }

        # One entry per text of the test protocol directory, as po4a writes them, all finished.
        function Format-TestEntries {
            (Format-TestEntry 'doc/master/NeoIPC-Core-Protocol.adoc' 4 'Body A' 'Text A') +
            (Format-TestEntry 'doc/master/NeoIPC-Core-Protocol.adoc' 7 'Body B' 'Text B') +
            (Format-TestEntry 'doc/master/definitions/Definition-One.adoc' 2 'Definition body one' 'Text C') +
            (Format-TestEntry 'doc/master/NeoIPC-Core-Protocol.adoc' 14 'Body D' 'Text D')
        }

    }

    Describe 'Read-NeoIPCProtocolReleaseLanguage (doc/protocol/release-languages.yml)' {
        It 'reads the languages in the order the file gives them, each with its day and digest' {
            $dir = New-TestProtocolDirectory -Name 'list-two' -LanguageList @"
languages:
  de:
    approved: "2026-12-15"
    digest: sha256:0000000000000000000000000000000000000000000000000000000000000000
  uk:
    approved: "2026-12-20"
    digest: sha256:1111111111111111111111111111111111111111111111111111111111111111
"@
            $languages = Read-NeoIPCProtocolReleaseLanguage -ProtocolDirectory $dir
            @($languages.Keys) | Should -BeExactly @('de', 'uk')
            $languages['de'].Approved | Should -BeExactly '2026-12-15'
            $languages['uk'].Digest | Should -BeExactly 'sha256:1111111111111111111111111111111111111111111111111111111111111111'
            $languages.Contains('DE') | Should -BeFalse -Because 'a catalogue spells its language in lower case'
        }
        It 'reads none from an empty table, and none where the directory has no file' {
            (Read-NeoIPCProtocolReleaseLanguage -ProtocolDirectory (New-TestProtocolDirectory -Name 'list-empty' -LanguageList "languages: {}`n")).Count | Should -Be 0
            (Read-NeoIPCProtocolReleaseLanguage -ProtocolDirectory (New-TestProtocolDirectory -Name 'list-none')).Count | Should -Be 0
        }
        It 'refuses <Case>' -ForEach @(
            @{ Case = 'a file without the table'; Text = "approvals:`n  de: {}`n"; Says = "*'languages'*" }
            @{ Case = 'another key beside the table'; Text = "languages: {}`nlanguage: de`n"; Says = "*'language'*" }
            @{ Case = 'a language that is no table'; Text = "languages:`n  de: 2026-12-15`n"; Says = "*'de'*" }
            @{ Case = 'a language without a day'; Text = "languages:`n  de:`n    digest: sha256:0000000000000000000000000000000000000000000000000000000000000000`n"; Says = "*approved*" }
            @{ Case = 'a language without a digest'; Text = "languages:`n  de:`n    approved: `"2026-12-15`"`n"; Says = '*digest*' }
            @{ Case = 'a digest that is no SHA-256'; Text = "languages:`n  de:`n    approved: `"2026-12-15`"`n    digest: md5:000000`n"; Says = "*digest*" }
            @{ Case = 'a day that is no date'; Text = "languages:`n  de:`n    approved: 15.12.2026`n    digest: sha256:0000000000000000000000000000000000000000000000000000000000000000`n"; Says = "*approved*" }
            @{ Case = 'a day the calendar does not have'; Text = "languages:`n  de:`n    approved: `"2026-13-45`"`n    digest: sha256:0000000000000000000000000000000000000000000000000000000000000000`n"; Says = '*approved*' }
            @{ Case = 'a language in capitals'; Text = "languages:`n  DE:`n    approved: `"2026-12-15`"`n    digest: sha256:0000000000000000000000000000000000000000000000000000000000000000`n"; Says = "*'DE'*" }
            @{ Case = 'English, the language the protocol is written in'; Text = "languages:`n  en:`n    approved: `"2026-12-15`"`n    digest: sha256:0000000000000000000000000000000000000000000000000000000000000000`n"; Says = "*'en'*" }
        ) {
            $dir = New-TestProtocolDirectory -Name "refuse-$([guid]::NewGuid().ToString('N'))" -LanguageList $Text
            { Read-NeoIPCProtocolReleaseLanguage -ProtocolDirectory $dir } | Should -Throw $Says
        }
        It 'the repository''s own list is there and readable' {
            $protocol = Join-Path $script:NeoIPCRepoRoot 'doc/protocol'
            Test-Path -LiteralPath (Join-Path $protocol 'release-languages.yml') | Should -BeTrue
            { Read-NeoIPCProtocolReleaseLanguage -ProtocolDirectory $protocol } | Should -Not -Throw
        }
    }

    Describe 'Get-NeoIPCProtocolTranslationDigest (scripts/protocol-release-digest.py)' {
        It 'digests the set of a catalogue and says it complete' {
            $protocol = New-TestProtocolDirectory -Name 'digest-tree'
            $po = New-TestCatalogue -Name 'digest-po' -Entries (Format-TestEntries)
            $result = Get-NeoIPCProtocolTranslationDigest -Catalogue (Join-Path $po 'documentation.de.po') -ProtocolDirectory $protocol -Python $script:python
            $result.Digest | Should -MatchExactly '^sha256:[0-9a-f]{64}$'
            $result.Count | Should -Be 4 -Because 'the two collect texts, the definition body, and Body D'
            @($result.Incomplete).Count | Should -Be 0
        }
        It 'does not change when the catalogue holds more texts out of the set' {
            $protocol = New-TestProtocolDirectory -Name 'digest-stable'
            $plain = New-TestCatalogue -Name 'digest-stable-po' -Entries (Format-TestEntries)
            $withExtra = New-TestCatalogue -Name 'digest-extra-po' -Entries ((Format-TestEntries) + (Format-TestEntry 'doc/master/NeoIPC-Core-Protocol.adoc' 21 'Also out.' 'Aussen'))
            $first = Get-NeoIPCProtocolTranslationDigest -Catalogue (Join-Path $plain 'documentation.de.po') -ProtocolDirectory $protocol -Python $script:python
            $second = Get-NeoIPCProtocolTranslationDigest -Catalogue (Join-Path $withExtra 'documentation.de.po') -ProtocolDirectory $protocol -Python $script:python
            $second.Digest | Should -BeExactly $first.Digest
            $second.Count | Should -Be $first.Count -Because 'the text outside the set joins neither the digest nor the count'
        }
        It 'lists a translation that is empty or still needs editing' {
            $protocol = New-TestProtocolDirectory -Name 'digest-incomplete'
            $entries = (Format-TestEntry 'doc/master/NeoIPC-Core-Protocol.adoc' 4 'Body A' 'Text A') +
            (Format-TestEntry 'doc/master/NeoIPC-Core-Protocol.adoc' 7 'Body B' '') +
            (Format-TestEntry 'doc/master/NeoIPC-Core-Protocol.adoc' 14 'Body D' 'Text D' -Fuzzy)
            $po = New-TestCatalogue -Name 'digest-incomplete-po' -Entries $entries
            $result = Get-NeoIPCProtocolTranslationDigest -Catalogue (Join-Path $po 'documentation.de.po') -ProtocolDirectory $protocol -Python $script:python
            $reasons = @($result.Incomplete | ForEach-Object { "$($_.Msgid)=$($_.Reason)" })
            $reasons | Should -Contain 'Body B=empty' -Because 'Body B holds no translation'
            $reasons | Should -Contain 'Body D=in need of editing' -Because 'Body D is marked fuzzy'
        }
        It 'refuses a catalogue it cannot read' {
            $protocol = New-TestProtocolDirectory -Name 'digest-broken'
            $po = New-TestCatalogue -Name 'digest-broken-po' -Entries 'not a catalogue at all'
            { Get-NeoIPCProtocolTranslationDigest -Catalogue (Join-Path $po 'documentation.de.po') -ProtocolDirectory $protocol -Python $script:python } | Should -Throw -ExpectedMessage '*refused*exit code 2*cannot read*'
        }
        It 'the committed German catalogue digests over the real protocol, holding more than a hundred texts' {
            # The digest covers the committed sources, so this holds the reference style of the
            # committed catalogue against the committed master; which parts of the named set carry
            # texts of their own is what the digest script's own tests pin.
            $protocol = Join-Path $script:NeoIPCRepoRoot 'doc/protocol'
            $result = Get-NeoIPCProtocolTranslationDigest -Catalogue (Join-Path $script:NeoIPCRepoRoot 'po/documentation.de.po') -ProtocolDirectory $protocol -Python $script:python
            $result.Digest | Should -MatchExactly '^sha256:[0-9a-f]{64}$'
            $result.Count | Should -BeGreaterThan 100 -Because 'the definitions, the chapter, and the two sections hold far more than a hundred texts'
        }
    }

    Describe 'Resolve-NeoIPCProtocolReleaseLanguage (the release''s languages)' {
        It 'publishes a language whose digest the list carries and whose texts are all translated' {
            $protocol = New-TestProtocolDirectory -Name 'ok'
            $po = New-TestCatalogue -Name 'ok-po' -Entries (Format-TestEntries)
            $approved = Get-NeoIPCProtocolTranslationDigest -Catalogue (Join-Path $po 'documentation.de.po') -ProtocolDirectory $protocol -Python $script:python
            $dir = New-TestProtocolDirectory -Name 'ok-list' -LanguageList "languages:`n  de:`n    approved: `"2026-12-15`"`n    digest: $($approved.Digest)`n"
            $result = Resolve-NeoIPCProtocolReleaseLanguage -ProtocolDirectory $dir -PoDirectory $po -Language @('de') -Python $script:python
            @($result.Publishable) | Should -BeExactly @('de')
            @($result.Withheld).Count | Should -Be 0
        }
        It 'withholds a language the list does not carry, naming that' {
            $po = New-TestCatalogue -Name 'unlisted-po' -Entries (Format-TestEntries)
            $dir = New-TestProtocolDirectory -Name 'unlisted-list' -LanguageList "languages: {}`n"
            $result = Resolve-NeoIPCProtocolReleaseLanguage -ProtocolDirectory $dir -PoDirectory $po -Language @('de') -Python $script:python
            @($result.Publishable).Count | Should -Be 0
            (@($result.Withheld) | Where-Object { $_.Language -ceq 'de' }).Reason | Should -BeLike '*not listed*'
        }
        It 'withholds a language whose texts changed since its approval, naming the change' {
            # The list is written from a digest of the catalogue as it stood; a new translation or a
            # changed English text moves the digest, and the approval no longer covers what is there.
            $protocol = New-TestProtocolDirectory -Name 'changed'
            $po = New-TestCatalogue -Name 'changed-po' -Entries (Format-TestEntries)
            $approved = Get-NeoIPCProtocolTranslationDigest -Catalogue (Join-Path $po 'documentation.de.po') -ProtocolDirectory $protocol -Python $script:python
            $dir = New-TestProtocolDirectory -Name 'changed-list' -LanguageList "languages:`n  de:`n    approved: `"2026-12-15`"`n    digest: $($approved.Digest)`n"
            (Resolve-NeoIPCProtocolReleaseLanguage -ProtocolDirectory $dir -PoDirectory $po -Language @('de') -Python $script:python).Publishable | Should -Contain 'de'
            Write-TestText (Join-Path $po 'documentation.de.po') ((Get-Content -LiteralPath (Join-Path $po 'documentation.de.po') -Raw) -replace 'Text D', 'Text D amended')
            $result = Resolve-NeoIPCProtocolReleaseLanguage -ProtocolDirectory $dir -PoDirectory $po -Language @('de') -Python $script:python
            @($result.Publishable).Count | Should -Be 0
            (@($result.Withheld) | Where-Object { $_.Language -ceq 'de' }).Reason | Should -BeLike '*changed*'
        }
        It 'withholds a language whose texts stand empty, naming the count' {
            $protocol = New-TestProtocolDirectory -Name 'fuzzy'
            $entries = (Format-TestEntries) -replace 'msgstr "Text D"', 'msgstr ""'
            $po = New-TestCatalogue -Name 'fuzzy-po' -Entries $entries
            $approved = Get-NeoIPCProtocolTranslationDigest -Catalogue (Join-Path $po 'documentation.de.po') -ProtocolDirectory $protocol -Python $script:python
            $dir = New-TestProtocolDirectory -Name 'fuzzy-list' -LanguageList "languages:`n  de:`n    approved: `"2026-12-15`"`n    digest: $($approved.Digest)`n"
            $result = Resolve-NeoIPCProtocolReleaseLanguage -ProtocolDirectory $dir -PoDirectory $po -Language @('de') -Python $script:python
            @($result.Publishable).Count | Should -Be 0
            (@($result.Withheld) | Where-Object { $_.Language -ceq 'de' }).Reason | Should -BeLike '*1 of its 4 texts*(1 empty)*'
        }
        It 'withholds a language whose texts still need editing, naming the count' {
            $protocol = New-TestProtocolDirectory -Name 'editing'
            $entries = (Format-TestEntries) -replace 'msgid "Body D"', "#, fuzzy`nmsgid `"Body D`""
            $po = New-TestCatalogue -Name 'editing-po' -Entries $entries
            $approved = Get-NeoIPCProtocolTranslationDigest -Catalogue (Join-Path $po 'documentation.de.po') -ProtocolDirectory $protocol -Python $script:python
            $dir = New-TestProtocolDirectory -Name 'editing-list' -LanguageList "languages:`n  de:`n    approved: `"2026-12-15`"`n    digest: $($approved.Digest)`n"
            $result = Resolve-NeoIPCProtocolReleaseLanguage -ProtocolDirectory $dir -PoDirectory $po -Language @('de') -Python $script:python
            @($result.Publishable).Count | Should -Be 0
            (@($result.Withheld) | Where-Object { $_.Language -ceq 'de' }).Reason | Should -BeLike '*1 of its 4 texts*(1 in need of editing)*'
        }
        It 'withholds a language whose catalogue the po directory does not hold' {
            # The release build hands the resolver the languages whose sources po4a wrote; a language
            # named without its catalogue here can only mean it was never translated, so it is withheld.
            $po = Join-Path $TestDrive 'kept-po'
            New-Item -ItemType Directory -Path $po -Force | Out-Null
            Write-TestText (Join-Path $po 'documentation.tr.po') "msgid `"`"`nmsgstr `"`"`n"
            $dir = New-TestProtocolDirectory -Name 'kept-list' -LanguageList "languages: {}`n"
            $result = Resolve-NeoIPCProtocolReleaseLanguage -ProtocolDirectory $dir -PoDirectory $po -Language @('de', 'tr') -Python $script:python
            (@($result.Withheld) | Where-Object { $_.Language -ceq 'de' }).Reason | Should -BeLike '*no catalogue*'
        }
        It 'reports a listed language the caller does not hold as missing, and nothing else withholds it' {
            # po4a wrote no sources for a language the list promises to readers. It is neither published nor
            # merely withheld: only the release build can fail over it, so the decision hands it out apart.
            $po = New-TestCatalogue -Name 'missing-po' -Entries (Format-TestEntries)
            $dir = New-TestProtocolDirectory -Name 'missing-list' -LanguageList "languages:`n  de:`n    approved: `"2026-12-15`"`n    digest: sha256:0000000000000000000000000000000000000000000000000000000000000000`n"
            $result = Resolve-NeoIPCProtocolReleaseLanguage -ProtocolDirectory $dir -PoDirectory $po -Language @() -Python $script:python
            (@($result.Missing) | Where-Object { $_.Language -ceq 'de' }).Reason | Should -BeLike '*no sources*'
            @($result.Publishable).Count | Should -Be 0
            @($result.Withheld).Count | Should -Be 0 -Because 'a language that was never built is not withheld from a build that never held it'
        }
    }
}

# A release build reads whether doc/protocol/<language>/ is there to decide what it may publish, so the
# repository must track none of those folders -- the build's input is a run's output. doc/protocol/.gitignore
# covers the languages the po4a configuration names as one pattern; this is the check that the pattern still
# reaches every language that configuration names, which an enumerated list was not.
$po4aLanguagesLine = Get-Content -LiteralPath (Join-Path (Join-Path $PSScriptRoot '../../../..') 'po/documentation.po4a.cfg') |
    Where-Object { $_ -match '^\[po4a_langs\]' } | Select-Object -First 1
$ignoreFolderCases = @((($po4aLanguagesLine -replace '^\[po4a_langs\]\s*', '') -split '\s+' |
    Where-Object { $_ }) | ForEach-Object { @{ language = $_ } })

Describe 'Every language po4a writes lands under a gitignored folder' {
    BeforeAll {
        $script:ignoreRepositoryRoot = (Resolve-Path (Join-Path $PSScriptRoot '../../../..')).Path
    }
    It 'git check-ignore takes doc/protocol/<language>/ as ignored for <language>' -ForEach $ignoreFolderCases {
        $ignored = git -C $script:ignoreRepositoryRoot check-ignore "doc/protocol/$language/"
        $LASTEXITCODE | Should -Be 0 -Because "po4a writes doc/protocol/$language/, which no release should tempt the repository to track"
        @($ignored) | Should -Be "doc/protocol/$language/"
    }
}
