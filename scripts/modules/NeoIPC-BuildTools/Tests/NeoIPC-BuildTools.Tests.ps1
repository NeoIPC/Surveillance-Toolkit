#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Pester tests for the NeoIPC-BuildTools antibiotic list and translation import.

.DESCRIPTION
    Covers Import-AntibioticPoTranslation and New-AntibioticsList: catalogue parsing (real translations
    kept; header, identical, fuzzy and obsolete entries skipped), multi-line continuation reassembly,
    culture parent-chain fallback, ordinal case sensitivity, and the AWaRe badge mapping.

    Internals are reached through InModuleScope so the private, non-exported helpers are in scope. The
    Import-Module at file top runs during Pester's discovery phase, which InModuleScope requires — a
    BeforeAll import would be too late, and discovery would fail reporting that no such module is loaded.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-BuildTools/Tests/NeoIPC-BuildTools.Tests.ps1
#>
$ErrorActionPreference = 'Stop'
Import-Module -Name (Join-Path $PSScriptRoot '..') -Force

InModuleScope 'NeoIPC-BuildTools' {

    BeforeAll {
        # Set-TestFileContent — writes fixtures with LF endings on every platform, so a fixture means
        # the same thing on a Windows developer machine and on the Linux CI runner. Dot-sourced from an
        # outermost BeforeAll because neither script scope nor the top of InModuleScope is visible
        # during Pester's run phase (see the header of TestFileHelpers.ps1).
        . (Join-Path $PSScriptRoot '..' '..' 'TestFileHelpers.ps1')
    }

    Describe 'Import-AntibioticPoTranslation' {
        BeforeAll {
            $script:poDir = Join-Path $TestDrive 'po'
            New-Item -ItemType Directory -Path $script:poDir -Force | Out-Null
            # A de catalogue exercising every branch: real translation, identical (untranslated), fuzzy, multi-line,
            # obsolete (#~), and the header. Only the real + multi-line entries should survive into the map.
            @(
                'msgid ""'
                'msgstr ""'
                '"Language: de\n"'
                ''
                'msgid "Meropenem"'
                'msgstr "Meropenem DE"'
                ''
                'msgid "Amikacin"'
                'msgstr "Amikacin"'
                ''
                '#, fuzzy'
                'msgid "Vancomycin"'
                'msgstr "Vancomycin DE"'
                ''
                'msgid "Multi"'
                'msgstr ""'
                '"Zeile1\n"'
                '"Zeile2"'
                ''
                '#~ msgid "Obsolete"'
                '#~ msgstr "Veraltet"'
                ''
                'msgid "Substance"'
                'msgstr "Substanz"'
            ) | Set-TestFileContent -LiteralPath (Join-Path $script:poDir 'antibiotics.de.po') -Encoding utf8NoBOM
        }

        It 'reads a CRLF catalogue identically to the LF form' {
            # The fixture writers in this suite are pinned to LF, so this case makes the CRLF-input
            # coverage explicit instead of relying on which platform runs the suite. It matters here in
            # particular: a gettext catalogue is rewritten in turn by po4a, msgmerge and Weblate, and a
            # Windows-side tool can hand this reader a CRLF file at any time. The bytes are written
            # deliberately with WriteAllText — routing them through Set-TestFileContent would normalize
            # them and the test would assert nothing.
            $crlfDir = Join-Path $TestDrive 'po-crlf'
            New-Item -ItemType Directory -Path $crlfDir -Force | Out-Null
            $lfText = [System.IO.File]::ReadAllText((Join-Path $script:poDir 'antibiotics.de.po'))
            [System.IO.File]::WriteAllText(
                (Join-Path $crlfDir 'antibiotics.de.po'),
                ($lfText -replace "`n", "`r`n"),
                [System.Text.UTF8Encoding]::new($false))

            $fromCrlf = Import-AntibioticPoTranslation -PoDirectory $crlfDir -TargetCulture ([CultureInfo]'de')
            $fromLf   = Import-AntibioticPoTranslation -PoDirectory $script:poDir -TargetCulture ([CultureInfo]'de')

            $fromCrlf['Meropenem'] | Should -BeExactly 'Meropenem DE'
            $fromCrlf['Substance'] | Should -BeExactly 'Substanz'
            ($fromCrlf.Keys | Sort-Object) -join '|' | Should -BeExactly (($fromLf.Keys | Sort-Object) -join '|')
        }

        It 'maps real translations and skips header / identical / fuzzy / obsolete entries' {
            $map = Import-AntibioticPoTranslation -PoDirectory $script:poDir -TargetCulture ([CultureInfo]'de')
            $map['Meropenem'] | Should -BeExactly 'Meropenem DE'
            $map['Substance'] | Should -BeExactly 'Substanz'
            $map.ContainsKey('Amikacin') | Should -BeFalse   # identical -> no real translation
            $map.ContainsKey('Vancomycin') | Should -BeFalse # fuzzy -> ignored (as gettext does)
            $map.ContainsKey('Obsolete') | Should -BeFalse   # #~ obsolete -> ignored
            $map.ContainsKey('') | Should -BeFalse            # header skipped
        }
        It 'reassembles a multi-line msgstr continuation' {
            $map = Import-AntibioticPoTranslation -PoDirectory $script:poDir -TargetCulture ([CultureInfo]'de')
            $map['Multi'] | Should -BeExactly "Zeile1`nZeile2"
        }
        It 'falls back along the culture parent chain (de-DE -> de)' {
            $map = Import-AntibioticPoTranslation -PoDirectory $script:poDir -TargetCulture ([CultureInfo]'de-DE')
            $map['Meropenem'] | Should -BeExactly 'Meropenem DE'
        }
        It 'returns an empty map when no catalogue exists for the culture' {
            $map = Import-AntibioticPoTranslation -PoDirectory $script:poDir -TargetCulture ([CultureInfo]'fr')
            $map.Count | Should -Be 0
        }
        It 'is case-sensitive (Ordinal) on the msgid key' {
            $map = Import-AntibioticPoTranslation -PoDirectory $script:poDir -TargetCulture ([CultureInfo]'de')
            $map.ContainsKey('meropenem') | Should -BeFalse
            $map.ContainsKey('Meropenem') | Should -BeTrue
        }
    }

    Describe 'New-AntibioticsList' {
        BeforeAll {
            $root = Join-Path $TestDrive 'abxlist'
            $abx = Join-Path $root 'meta' 'common' 'antibiotics'
            New-Item -ItemType Directory -Path $abx -Force | Out-Null
            @('id,atc_code,name,atc_group,aware_category',
                'J01DH02,J01DH02,Meropenem,J01DH,Watch',        # ATC code + AWaRe
                'tmp_001,,Micronomicin,J01GB,Watch',            # blank ATC code (tmp_* id) + AWaRe
                'J01XX99,J01XX99,Noclass,J01XX,') | Set-TestFileContent -LiteralPath (Join-Path $abx 'NeoIPC-Antibiotics.csv') -Encoding utf8NoBOM   # no AWaRe category
            @('id,value', 'substance,Substance', 'atc_code,ATC-Code', 'aware_category,AWaRe Category') | Set-TestFileContent -LiteralPath (Join-Path $abx 'ListElements.csv') -Encoding utf8NoBOM
            # The categories, which decide both the badge file a row points at and the name read out for
            # it. `Not recommended` is here because it is the category with a space in it, and the file
            # name is the category with spaces hyphenated -- a rule stated in two languages, so a fixture
            # that only ever saw single words would let the two drift apart unnoticed.
            @('code,category,name,shortName,description,uid',
                'WHO_AWARE_WATCH,Watch,AWaRe Watch,AWaRe W,,O8M678OescV',
                'WHO_AWARE_NOT_RECOMMENDED,Not recommended,AWaRe Not recommended,AWaRe N,,jH2kLp9QrSt') |
                Set-TestFileContent -LiteralPath (Join-Path $abx 'NeoIPC-Antibiotic-AWaRe-Groups.csv') -Encoding utf8NoBOM
            $po = Join-Path $root 'po'
            New-Item -ItemType Directory -Path $po -Force | Out-Null
            @('msgid ""', 'msgstr ""', '"Language: de\n"', '', 'msgid "Meropenem"', 'msgstr "Meropenem DE"', '', 'msgid "Substance"', 'msgstr "Substanz"') | Set-TestFileContent -LiteralPath (Join-Path $po 'antibiotics.de.po') -Encoding utf8NoBOM
            $script:listMeta = Join-Path $root 'meta'
        }

        It 'localizes the substance name and carries the AWaRe category and its name' {
            $rows = @(New-AntibioticsList -TargetCulture ([CultureInfo]'de') -MetadataPath $script:listMeta)
            $rows.Count | Should -Be 3
            $mero = @($rows | Where-Object { $_.Id -eq 'J01DH02' })[0]
            $mero.Substance | Should -BeExactly 'Meropenem DE'
            # The category itself rather than a letter: the letter is the initial of a translated word and
            # varies by language, so it cannot identify the badge or name it for a screen reader.
            $mero.AWaReCategory | Should -BeExactly 'Watch'
            $mero.AWaReName | Should -BeExactly 'AWaRe Watch'
        }
        It 'guards a blank atc_code (tmp_* ids): no ATC code/url, AWaRe still present' {
            $rows = @(New-AntibioticsList -TargetCulture ([CultureInfo]'de') -MetadataPath $script:listMeta)
            $tmp = @($rows | Where-Object { $_.Id -eq 'tmp_001' })[0]
            $tmp.AtcCode | Should -BeExactly ''
            $tmp.AtcUrl | Should -BeNullOrEmpty
            $tmp.AWaReCategory | Should -BeExactly 'Watch'
        }
        It 'AsciiDoc mode: names the badge file from the category and the alt text from its name' {
            $ad = @(New-AntibioticsList -TargetCulture ([CultureInfo]'de') -MetadataPath $script:listMeta -AsciiDoc)
            $mero = @($ad | Where-Object { $_ -match 'Meropenem' })[0]
            $mero | Should -Match 'image:AWaRe-Watch\.svg\[AWaRe Watch,20\]'
        }
        It 'AsciiDoc mode: hyphenates a category whose name carries a space' {
            # `Not recommended` is WHO's fourth category and the only one that is two words, so it is the
            # only row that can catch the file-name rule drifting from the generator's. On a metadata tree
            # of its own: rewriting the shared one would leave whichever test ran next reading a substance
            # list it did not provision.
            $spaced = Join-Path -Path $TestDrive -ChildPath 'abxspaced'
            $spacedAbx = Join-Path -Path $spaced -ChildPath 'common' -AdditionalChildPath 'antibiotics'
            New-Item -ItemType Directory -Path $spacedAbx -Force | Out-Null
            @('id,atc_code,name,atc_group,aware_category', 'J01ZZ01,J01ZZ01,Combo,J01ZZ,Not recommended') |
                Set-TestFileContent -LiteralPath (Join-Path -Path $spacedAbx -ChildPath 'NeoIPC-Antibiotics.csv') -Encoding utf8NoBOM
            @('id,value', 'substance,Substance', 'atc_code,ATC-Code', 'aware_category,AWaRe Category') |
                Set-TestFileContent -LiteralPath (Join-Path -Path $spacedAbx -ChildPath 'ListElements.csv') -Encoding utf8NoBOM
            @('code,category,name,shortName,description,uid',
                'WHO_AWARE_NOT_RECOMMENDED,Not recommended,AWaRe Not recommended,AWaRe N,,jH2kLp9QrSt') |
                Set-TestFileContent -LiteralPath (Join-Path -Path $spacedAbx -ChildPath 'NeoIPC-Antibiotic-AWaRe-Groups.csv') -Encoding utf8NoBOM

            $ad = @(New-AntibioticsList -TargetCulture ([CultureInfo]::InvariantCulture) -MetadataPath $spaced -AsciiDoc)
            @($ad | Where-Object { $_ -match 'Combo' })[0] |
                Should -Match 'image:AWaRe-Not-recommended\.svg\[AWaRe Not recommended,20\]'
        }
        It 'emits no AWaRe badge when the substance has no aware_category' {
            $rows = @(New-AntibioticsList -TargetCulture ([CultureInfo]'de') -MetadataPath $script:listMeta)
            $noclass = @($rows | Where-Object { $_.Id -eq 'J01XX99' })[0]
            $noclass.AWaReCategory | Should -BeNullOrEmpty
            $noclass.AWaReUrl | Should -BeNullOrEmpty
        }
        It 'falls back to the English name with a warning when no catalogue exists for the culture' {
            $rows = @(New-AntibioticsList -TargetCulture ([CultureInfo]'fr') -MetadataPath $script:listMeta -WarningAction SilentlyContinue)
            @($rows | Where-Object { $_.Id -eq 'J01DH02' })[0].Substance | Should -BeExactly 'Meropenem'
        }
        It 'AsciiDoc mode: localizes the header and renders a blank ATC cell for a tmp_* substance' {
            $ad = @(New-AntibioticsList -TargetCulture ([CultureInfo]'de') -MetadataPath $script:listMeta -AsciiDoc)
            @($ad | Where-Object { $_ -match '^\|Substanz \|' }).Count | Should -Be 1   # localized table header
            $tmpLine = @($ad | Where-Object { $_ -match 'Micronomicin' })[0]
            $tmpLine | Should -Match '^\|Micronomicin \| \|'                            # empty ATC cell
        }
    }

    Describe 'The order of the printed list of antibiotics' {
        It 'is the English one for the invariant culture, whatever the session''s culture' {
            # On the committed list, whose names Estonian, with Z before T, orders otherwise.
            $metadata = Join-Path -Path $PSScriptRoot -ChildPath '..' -AdditionalChildPath '..', '..', '..', 'metadata'
            $session = [CultureInfo]::CurrentCulture
            try {
                [CultureInfo]::CurrentCulture = 'en-GB'
                $english = @(New-AntibioticsList -TargetCulture ([CultureInfo]::InvariantCulture) -MetadataPath $metadata -AsciiDoc)
                [CultureInfo]::CurrentCulture = 'et-EE'
                $estonian = @(New-AntibioticsList -TargetCulture ([CultureInfo]::InvariantCulture) -MetadataPath $metadata -AsciiDoc)
            }
            finally { [CultureInfo]::CurrentCulture = $session }
            $english.Count | Should -BeGreaterThan 100
            ($estonian -join "`n") | Should -BeExactly ($english -join "`n")
        }
    }

    Describe 'Get-MissingPdfCharacter' {
        BeforeAll {
            # The form of Asciidoctor PDF 2.3.24's message, with the font list that the protocol's theme gives.
            function Get-GlyphMessage([string]$Character, [string]$Code) {
                "asciidoctor: WARNING: Could not locate the character ``$Character' (\u$Code) in the following fonts: Noto Serif, Noto Serif Complete, Noto Sans Math"
            }
        }

        It 'returns each character once, in the order of the report' {
            $found = @((Get-GlyphMessage '⁹' '2079'), (Get-GlyphMessage 'ʼ' '02bc'), (Get-GlyphMessage '⁹' '2079') | Get-MissingPdfCharacter)
            $found.CodePoint | Should -BeExactly @('U+2079', 'U+02BC')
            $found.Character | Should -BeExactly @([string][char]0x2079, [string][char]0x02BC)
        }

        It 'reads the character from its code where the console has garbled it' {
            (Get-GlyphMessage 'Ôü╣' '2079' | Get-MissingPdfCharacter).Character | Should -BeExactly ([string][char]0x2079)
        }

        It 'reads a character outside the Basic Multilingual Plane' {
            (Get-GlyphMessage '😀' '1f600' | Get-MissingPdfCharacter).CodePoint | Should -BeExactly 'U+1F600'
        }

        It 'reads the error record into which PowerShell wraps a line of standard error' {
            $record = [System.Management.Automation.ErrorRecord]::new(
                [System.Management.Automation.RemoteException]::new((Get-GlyphMessage '⋮' '22ee')), 'NativeCommandError', 'NotSpecified', $null)
            ($record | Get-MissingPdfCharacter).CodePoint | Should -BeExactly 'U+22EE'
        }

        It 'returns nothing for the warnings that concern text printed correctly, and for an empty line' {
            $other = @(
                'The following text could not be fully converted to the Windows-1252 character set:'
                '| ☑'
                ''
                $null
                'asciidoctor: WARNING: could not locate image: img/Missing.svg')
            @($other | Get-MissingPdfCharacter).Count | Should -Be 0
        }
    }

    Describe 'Get-Po4aOutputPath' {
        BeforeAll {
            # A config in the shape of po/documentation.po4a.cfg: a langs line, an [options] line whose
            # free-form tail must not be mistaken for a document entry, two document entries with
            # different masters, and a comment. The second master is what distinguishes "reads the entry
            # it was asked for" from "reads the last entry it saw".
            $script:cfg = Join-Path $TestDrive 'documentation.po4a.cfg'
            Set-TestFileContent -LiteralPath $script:cfg -Value @(
                '[po4a_langs] de es tr'
                '[po4a_paths] po/documentation.pot $lang:po/documentation.$lang.po'
                '[options] --width 0 --master-charset UTF-8 --package-name "NeoIPC Surveillance Documentation"'
                ''
                '# a comment naming doc/protocol/NeoIPC-Core-Protocol.adoc, which must not be parsed'
                '[type: asciidoc] doc/protocol/NeoIPC-Core-Protocol.adoc $lang:doc/protocol/$lang/NeoIPC-Core-Protocol.adoc opt:"-o compat=asciidoctor"'
                '[type: asciidoc] doc/protocol/definitions/Some-Definition.adoc $lang:doc/protocol/$lang/definitions/Some-Definition.adoc opt:"-o compat=asciidoctor --keep 0"'
            )
        }

        It 'returns one record per declared language, with $lang substituted' {
            $paths = @(Get-Po4aOutputPath $script:cfg 'doc/protocol/NeoIPC-Core-Protocol.adoc')
            $paths.Count | Should -Be 3
            $paths.Language | Should -Be @('de', 'es', 'tr')
            $paths[0].Path | Should -BeExactly 'doc/protocol/de/NeoIPC-Core-Protocol.adoc'
        }

        It 'reads the entry for the master it was asked for, not another one' {
            $paths = @(Get-Po4aOutputPath $script:cfg 'doc/protocol/definitions/Some-Definition.adoc')
            $paths[1].Path | Should -BeExactly 'doc/protocol/es/definitions/Some-Definition.adoc'
        }

        It 'throws when the config declares no translation of that master' {
            # Silence rather than a wrong path: a caller checking its own convention against this one must
            # not be told "no languages declared" when the truth is "this file is not in the config".
            { Get-Po4aOutputPath $script:cfg 'doc/protocol/Not-In-The-Config.adoc' } |
                Should -Throw '*declares no translated path*'
        }
    }
}
