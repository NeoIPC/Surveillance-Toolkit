#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Pester tests for the locale helpers behind a report build's language choice.

.DESCRIPTION
    Split-NeoIPCLocale takes a locale or language tag apart and refuses a tag that
    is more than a language with an optional territory. Resolve-NeoIPCLocaleQmd
    takes a report's source for a language from the QMD files the report directory
    holds: it returns the suffixed source of the asked-for language, refuses a
    language the report does not have naming the languages it has, and refuses a
    language whose report texts were never generated. Resolve-NeoIPCLocaleList
    folds a messy request into one canonical tag per report. The fixture reports
    carry one file per language they have, from a constant the test itself decides,
    and the generated texts file beside it where the resolve is to go on.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/ReportLocale.Tests.ps1
#>

Import-Module (Join-Path $PSScriptRoot '..') -Force

BeforeAll {
    $script:FixtureDir = Join-Path $TestDrive 'Locale-Report'
    New-Item -ItemType Directory -Path $FixtureDir | Out-Null
    # A fixture with two translations, neither of them French. The language set is a test
    # constant, so the refusal message is asserted against a list the test decides itself
    # and not against the same file-name split the function under test makes.
    $script:FixtureLanguages = @('de', 'it')
    foreach ($name in @('Locale-Report') + ($FixtureLanguages | ForEach-Object { "Locale-Report.$_" })) {
        Set-Content -LiteralPath (Join-Path $FixtureDir "$name.qmd") -Value "---\ntitle: fixture\n---" -Encoding utf8NoBOM
    }
    # The resolve asks a non-English language for the report's own generated texts,
    # what scripts/Invoke-Localization.ps1 -Update writes beside the source; this
    # fixture stands in for that run where its sources stand.
    foreach ($language in $FixtureLanguages) {
        $textsDir = Join-Path $FixtureDir "content.$language"
        New-Item -ItemType Directory -Path $textsDir | Out-Null
        Set-Content -LiteralPath (Join-Path $textsDir '_sR.yaml') -Value 'strings: {}' -Encoding utf8NoBOM
    }
    $script:HasText = @($FixtureLanguages + 'en' | Sort-Object)
    # A second fixture with sources that stand without their texts, for the refusal
    # of the missing ones; its 'it' carries the generated file to show that the
    # resolve goes on where the texts stand.
    $script:TextsFixtureDir = Join-Path $TestDrive 'Locale-Texts-Report'
    New-Item -ItemType Directory -Path $TextsFixtureDir | Out-Null
    foreach ($name in @('Locale-Texts-Report', 'Locale-Texts-Report.de', 'Locale-Texts-Report.it')) {
        Set-Content -LiteralPath (Join-Path $TextsFixtureDir "$name.qmd") -Value "---\ntitle: fixture\n---" -Encoding utf8NoBOM
    }
    $itTextsDir = Join-Path $TextsFixtureDir 'content.it'
    New-Item -ItemType Directory -Path $itTextsDir | Out-Null
    Set-Content -LiteralPath (Join-Path $itTextsDir '_sR.yaml') -Value 'strings: {}' -Encoding utf8NoBOM
}

Describe 'Split-NeoIPCLocale takes a tag apart' {
    It 'splits the bare language' {
        $parts = Split-NeoIPCLocale -Locale 'de'
        $parts.Language | Should -BeExactly 'de'
        $parts.Territory | Should -BeNullOrEmpty
        $parts.Code | Should -BeExactly 'de'
    }

    It 'splits the underscore form with the territory upper-cased, as its LC_ALL form needs it' {
        $parts = Split-NeoIPCLocale -Locale 'de_at'
        $parts.Language | Should -BeExactly 'de'
        $parts.Territory | Should -BeExactly 'AT'
    }

    It 'splits the hyphenated tag the same way' {
        $parts = Split-NeoIPCLocale -Locale 'de-AT'
        $parts.Language | Should -BeExactly 'de'
        $parts.Territory | Should -BeExactly 'AT'
    }

    It 'takes the three-letter language, which a two-letter rule would refuse' {
        $parts = Split-NeoIPCLocale -Locale 'fil_PH'
        $parts.Language | Should -BeExactly 'fil'
        $parts.Territory | Should -BeExactly 'PH'
        $parts.LcAll | Should -BeExactly 'fil_PH.UTF-8'
    }

    It 'refuses a tag that carries more than a language with an optional territory' {
        # No glibc locale answers to these names; the pass-through that used to
        # stand here handed them to every child verbatim as LC_ALL.
        foreach ($tag in 'de-Latn-AT', 'de_AT@euro', 'de_AT.UTF-8', 'zh_Hans_CN', 'ca_ES@valencia') {
            { Split-NeoIPCLocale -Locale $tag } |
                Should -Throw -ExpectedMessage '*is not a language with an optional two-letter territory*' -Because "$tag names no locale a child could load"
        }
    }

    It 'keeps the code as it was given' {
        (Split-NeoIPCLocale -Locale 'de-AT').Code | Should -BeExactly 'de-AT'
    }

    It 'composes the POSIX LC_ALL name for a tag with a territory, and offers none without one' {
        # The builders hand this name to the render's children instead of composing it
        # themselves; the null for a bare language is what clears LC_ALL for them.
        $parts = Split-NeoIPCLocale -Locale 'de'
        $parts.ContainsKey('LcAll') | Should -BeTrue -Because 'the builders read the composed name from this key'
        $parts.LcAll | Should -BeNullOrEmpty
        (Split-NeoIPCLocale -Locale 'de_at').LcAll | Should -BeExactly 'de_AT.UTF-8'
        (Split-NeoIPCLocale -Locale 'de-AT').LcAll | Should -BeExactly 'de_AT.UTF-8'
    }

    It 'names the tag and the allowed form in the refusal' {
        # One fixed text for every refused tag, naming what was given and what is
        # wanted. .NET's $ also matches before a line break at the end, so the rule
        # anchors at \z: a tag cut off by a line break stands no better than @euro.
        { Split-NeoIPCLocale -Locale 'de_AT@euro' } |
            Should -Throw -ExpectedMessage "*Locale 'de_AT@euro' is not a language with an optional two-letter territory*Give a form such as 'de', 'en-GB', or 'de_AT'*"
        { Split-NeoIPCLocale -Locale ('de-at' + [char]10) } |
            Should -Throw -ExpectedMessage '*is not a language with an optional two-letter territory*' -Because 'a line break is not a territory'
    }
}

Describe 'Resolve-NeoIPCLocaleList folds tags and refuses none' {
    It 'folds the two separator spellings of one tag into one tag' {
        # One tag, one report, one name, one build-report entry whatever its
        # spelling — which holds of the separator only once the fold unifies it.
        Resolve-NeoIPCLocaleList -Locale @('de-AT', 'de_AT') | Should -BeExactly @('de_at')
        Resolve-NeoIPCLocaleList -Locale @('de-AT') | Should -BeExactly @('de_at')
    }

    It 'keeps the tags an empty entry stands beside' {
        # An empty entry beside a real one names nothing extra: the build renders
        # the languages that are named, as it did before the empty was trimmed.
        Resolve-NeoIPCLocaleList -Locale @('en,,de') | Should -BeExactly @('en', 'de')
        Resolve-NeoIPCLocaleList -Locale @('en, ') | Should -BeExactly @('en')
    }

    It 'refuses a list in which no language is left' {
        # A build that reports success and has made nothing is the fault this
        # refusal prevents; the message names what was given and what is wanted.
        { Resolve-NeoIPCLocaleList -Locale ',' } |
            Should -Throw -ExpectedMessage '*names no language*give at least one*' -Because "',' names no language"
        { Resolve-NeoIPCLocaleList -Locale ' , ' } |
            Should -Throw -ExpectedMessage '*names no language*give at least one*' -Because "' , ' names no language"
    }

    It 'takes an empty entry of its own beside a real language' {
        # An empty entry is the fold's to drop: parameter binding must not
        # refuse it before the fold can name the languages that stand.
        Resolve-NeoIPCLocaleList -Locale @('en', '') | Should -BeExactly @('en')
    }

    It 'refuses a list whose only entry is empty' {
        { Resolve-NeoIPCLocaleList -Locale @('') } |
            Should -Throw -ExpectedMessage '*names no language*give at least one*' -Because "@('') names no language"
    }

    It 'says no language was given for an empty list' {
        # An empty array names nothing to quote, so the refusal states the
        # gap outright instead of quoting an empty list.
        { Resolve-NeoIPCLocaleList -Locale @() } |
            Should -Throw -ExpectedMessage '*No language was given*give at least one*' -Because '@() gives nothing to name'
    }
}

Describe 'Resolve-NeoIPCLocaleQmd answers from the report''s own sources' {
    It 'takes the suffixed source of a bare language' {
        Resolve-NeoIPCLocaleQmd -ReportDirPath $FixtureDir -BaseName 'Locale-Report' -Locale 'de' |
            Should -BeExactly (Join-Path $FixtureDir 'Locale-Report.de.qmd')
    }

    It 'takes the source without a suffix for English' {
        Resolve-NeoIPCLocaleQmd -ReportDirPath $FixtureDir -BaseName 'Locale-Report' -Locale 'en' |
            Should -BeExactly (Join-Path $FixtureDir 'Locale-Report.qmd')
    }

    It 'goes on to the source of its language for the underscore tag' {
        Resolve-NeoIPCLocaleQmd -ReportDirPath $FixtureDir -BaseName 'Locale-Report' -Locale 'de_AT' |
            Should -BeExactly (Join-Path $FixtureDir 'Locale-Report.de.qmd')
    }

    It 'goes on to the source of its language for the hyphenated tag' {
        Resolve-NeoIPCLocaleQmd -ReportDirPath $FixtureDir -BaseName 'Locale-Report' -Locale 'de-AT' |
            Should -BeExactly (Join-Path $FixtureDir 'Locale-Report.de.qmd')
    }

    It 'refuses a language the report does not have' {
        { Resolve-NeoIPCLocaleQmd -ReportDirPath $FixtureDir -BaseName 'Locale-Report' -Locale 'zz' } |
            Should -Throw '*has no source for language*'
    }

    It 'names the asked-for language in the refusal' {
        { Resolve-NeoIPCLocaleQmd -ReportDirPath $FixtureDir -BaseName 'Locale-Report' -Locale 'zz' } |
            Should -Throw '*language ''zz''*'
    }

    It 'names the languages the report has, which are the ones it builds in' {
        # The expected list is the fixture's own constant, so this pins how the function
        # reads languages off the file names instead of re-running that split in the test.
        $message = $null
        try { Resolve-NeoIPCLocaleQmd -ReportDirPath $FixtureDir -BaseName 'Locale-Report' -Locale 'zz' }
        catch { $message = $_.Exception.Message }
        $message | Should -Not -BeNullOrEmpty
        $joined = "'$(($script:HasText | Sort-Object) -join "', '")'"
        $message | Should -Match ([regex]::Escape($joined)) -Because "the refusal must name exactly the report's languages: $joined"
    }

    It 'refuses French, a language the fixture has no source for' {
        # The fixture's own files decide which language is absent here; the guard below
        # reads them before the refusal is asked for.
        $languages = Get-ChildItem -LiteralPath $FixtureDir -File -Filter 'Locale-Report.*.qmd' |
            ForEach-Object { ($_.BaseName -split '\.', 3)[1] }
        'fr' | Should -Not -BeIn @($languages)
        $languages | Should -Not -Contain 'fr'
        $message = $null
        try { Resolve-NeoIPCLocaleQmd -ReportDirPath $FixtureDir -BaseName 'Locale-Report' -Locale 'fr' }
        catch { $message = $_.Exception.Message }
        $message | Should -Not -BeNullOrEmpty -Because 'the fixture has no French source'
        $joined = "'$(($script:HasText | Sort-Object) -join "', '")'"
        $message | Should -Match ([regex]::Escape($joined)) -Because 'the refusal to French must name exactly the languages the report has'
    }

    It 'refuses a language whose report texts were never generated' {
        # The source file alone renders English under the asked-for language's
        # name; the generated texts are what make the render speak that language.
        { Resolve-NeoIPCLocaleQmd -ReportDirPath $TextsFixtureDir -BaseName 'Locale-Texts-Report' -Locale 'de' } |
            Should -Throw -ExpectedMessage "*Locale-Texts-Report report has no texts in language 'de'*"
    }

    It 'names the run that writes the texts and what their absence after it means' {
        # The run writes the file only from its completeness threshold, so the
        # refusal must hold for both cases: never written, and not yet complete.
        $message = $null
        try { Resolve-NeoIPCLocaleQmd -ReportDirPath $TextsFixtureDir -BaseName 'Locale-Texts-Report' -Locale 'de' }
        catch { $message = $_.Exception.Message }
        $message | Should -Match 'Invoke-Localization\.ps1 -Update' -Because 'the user is told which run writes the texts'
        $message | Should -Match 'not complete enough' -Because 'the texts stand only where the translation is complete enough'
    }

    It 'refuses a territory tag whose language has no texts' {
        { Resolve-NeoIPCLocaleQmd -ReportDirPath $TextsFixtureDir -BaseName 'Locale-Texts-Report' -Locale 'de_AT' } |
            Should -Throw '*has no texts in language*'
    }

    It 'resolves the language of the fixture whose texts stand' {
        Resolve-NeoIPCLocaleQmd -ReportDirPath $TextsFixtureDir -BaseName 'Locale-Texts-Report' -Locale 'it' |
            Should -BeExactly (Join-Path $TextsFixtureDir 'Locale-Texts-Report.it.qmd')
    }

    It 'names the run that writes the texts when it refuses a language with no source' {
        # A reader of the short list on a fresh checkout must not take it for the
        # whole truth: the fixture's sources stand in a language whose texts are
        # missing, and the refusal points at the run that writes them.
        $message = $null
        try { Resolve-NeoIPCLocaleQmd -ReportDirPath $TextsFixtureDir -BaseName 'Locale-Texts-Report' -Locale 'zz' }
        catch { $message = $_.Exception.Message }
        $message | Should -Match 'Languages the report has' -Because 'the refusal still names the buildable languages'
        $message | Should -Match 'Invoke-Localization\.ps1 -Update' -Because 'a sourceless refusal still names the run that writes the missing texts'
    }
}

Describe 'Get-NeoIPCReportLanguages names the languages a report builds in' {
    It 'takes every language whose source and texts both stand' {
        Get-NeoIPCReportLanguages -ReportDirPath $FixtureDir -BaseName 'Locale-Report' |
            Should -BeExactly (@('de', 'en', 'it') | Sort-Object)
    }

    It 'leaves out the language whose source stands without its texts' {
        Get-NeoIPCReportLanguages -ReportDirPath $TextsFixtureDir -BaseName 'Locale-Texts-Report' |
            Should -BeExactly (@('en', 'it') | Sort-Object)
    }

    It 'gives English alone where no language has its texts' {
        $bareDir = Join-Path $TestDrive 'Locale-Bare-Report'
        New-Item -ItemType Directory -Path $bareDir | Out-Null
        foreach ($name in @('Locale-Bare-Report', 'Locale-Bare-Report.de')) {
            Set-Content -LiteralPath (Join-Path $bareDir "$name.qmd") -Value "---`ntitle: fixture`n---" -Encoding utf8NoBOM
        }
        Get-NeoIPCReportLanguages -ReportDirPath $bareDir -BaseName 'Locale-Bare-Report' |
            Should -BeExactly 'en'
    }
}
