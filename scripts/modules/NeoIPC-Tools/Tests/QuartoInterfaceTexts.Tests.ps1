#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Pester gate on the wiring that translates the text Quarto generates itself.

.DESCRIPTION
    Quarto writes the cross-reference prefixes, the table-of-contents title and the callout
    titles from its bundled language files, keyed on the document's `lang`. It ships none for
    some languages (Afrikaans, Estonian, Nepali, Ukrainian) and leaves single texts of the others
    in English, so the repository translates `reports/common/_language.yml` through po4a into
    sibling files `<stem>-<lang>.yml`, and Build-LocaleReportSources.ps1 names that file in every
    localized report.

    The file must keep step with the strings of the installed Quarto, and po4a must write a sibling
    for every language in which a report comes: it builds a target only for a language [po4a_langs]
    names and ignores any other silently, which would leave a report's own English in place of
    Quarto's translation. Every check that needs Quarto skips, visibly, without it — and the
    toolkit's build ships no Quarto, so there they always skip.

    The generator function is extracted from the script by syntax tree rather than copied
    here, so what runs is the code that ships (PoTemplateChurn.Tests.ps1 holds the pattern).
#>

BeforeAll {
    Import-Module powershell-yaml -ErrorAction Stop

    $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..')).Path
    $script:RepoRoot = $repoRoot
    $script:ConfigPath = Join-Path $repoRoot 'po' 'reports.po4a.cfg'
    $script:LanguageFile = Join-Path $repoRoot 'reports' 'common' '_language.yml'
    $script:ReportsDir = Split-Path (Split-Path $script:LanguageFile -Parent) -Parent
    $script:GitIgnorePath = Join-Path $repoRoot 'reports' '.gitignore'

    $script:ConfigLines = Get-Content -LiteralPath $script:ConfigPath
    $script:LanguageKeys = ([System.IO.File]::ReadAllText($script:LanguageFile) |
        ConvertFrom-Yaml -ErrorAction Stop).Keys

    $generatorPath = Join-Path $repoRoot 'scripts' 'Build-LocaleReportSources.ps1'
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($generatorPath, [ref]$null, [ref]$null)

    $definition = $ast.FindAll({ param($node)
        $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
        $node.Name -eq 'Build-LocaleQmd' }, $true) | Select-Object -First 1
    if (-not $definition) {
        throw "Build-LocaleQmd is not defined in $generatorPath, so this gate is inspecting nothing."
    }
    . ([scriptblock]::Create($definition.Extent.Text))

    $script:MasterFixture = @'
---
title: "Test"
lang: en
params:
  dataFile: "data.json"
---

```{r setup}
Sys.setenv(LC_ALL = "en_GB.UTF-8")
```
'@

    function script:Find-QuartoShareLanguageDir {
        # The `quarto` on PATH is often a symlink into the real installation (a Linux or macOS
        # package manager's usual layout), and share/language stands beside the target, not beside
        # the link; the link's own directory would send the caller one or two levels astray.
        $quarto = Get-Command quarto -ErrorAction SilentlyContinue
        if (-not $quarto) { return $null }
        $source = $quarto.Source
        $item = Get-Item -LiteralPath $source
        if ($item.LinkType) {
            $target = $item.ResolveLinkTarget($true)
            if ($target) { $source = $target.FullName }
        }
        Join-Path (Split-Path (Split-Path $source -Parent) -Parent) 'share/language'
    }

    # Keys of Quarto's own base file that reports/common/_language.yml leaves out on purpose: no
    # report prints them (website and notebook chrome, search, listing pages, code tools, theorem
    # environments, navigation toggles, the Draft badge). Naming them is what turns a key Quarto
    # adds into a red test rather than an untriaged silence.
    $script:DeliberatelyOmitted = @(
        'article-notebook-label', 'back-to-top', 'code-line', 'code-lines', 'code-links-title',
        'code-summary', 'code-tools-hide-all-code', 'code-tools-menu-caption', 'code-tools-show-all-code',
        'code-tools-source-code', 'code-tools-view-source', 'copy-button-tooltip',
        'copy-button-tooltip-success', 'crossref-ch-prefix', 'crossref-cnj-title', 'crossref-cor-title',
        'crossref-def-title', 'crossref-exm-title', 'crossref-exr-title', 'crossref-lem-title',
        'crossref-lof-title', 'crossref-lol-title', 'crossref-lot-title', 'crossref-lst-title',
        'crossref-prp-title', 'crossref-thm-title', 'draft', 'environment-proof-title',
        'environment-remark-title', 'environment-solution-title', 'launch-binder-title',
        'launch-dev-container-title', 'listing-page-category-all', 'listing-page-field-author',
        'listing-page-field-categories', 'listing-page-field-date', 'listing-page-field-description',
        'listing-page-field-filemodified', 'listing-page-field-filename',
        'listing-page-field-readingtime', 'listing-page-field-subtitle', 'listing-page-field-title',
        'listing-page-field-wordcount', 'listing-page-filter', 'listing-page-minutes-compact',
        'listing-page-no-matches', 'listing-page-order-by', 'listing-page-order-by-date-asc',
        'listing-page-order-by-date-desc', 'listing-page-order-by-default',
        'listing-page-order-by-number-asc', 'listing-page-order-by-number-desc', 'listing-page-words',
        'manuscript-meca-bundle', 'navigation-breadcrumbs-label', 'navigation-page-label',
        'navigation-section-label', 'navigation-site-label', 'navigation-toolbar-label',
        'notebook-preview-back', 'notebook-preview-download', 'notebook-preview-download-src',
        'other-links-title', 'related-notebooks-title', 'repo-action-links-edit',
        'repo-action-links-issue', 'repo-action-links-source', 'revealjs-menu-button-label',
        'search-clear-button-title', 'search-copy-link-title', 'search-detached-cancel-button-title',
        'search-hide-matches-text', 'search-label', 'search-matching-documents-text',
        'search-more-match-text', 'search-more-matches-text', 'search-no-results-text',
        'search-submit-button-title', 'search-text-placeholder', 'section-title-abstract',
        'section-title-citation', 'section-title-copyright', 'section-title-reuse',
        'source-notebooks-prefix', 'toc-title-website', 'toggle-dark-mode', 'toggle-navigation',
        'toggle-reader-mode', 'toggle-section', 'toggle-sidebar', 'tools-download', 'tools-share'
    )
}

Describe 'The reports'' generated language files' {
    It 'match the interface strings of the installed Quarto, key by key' {
        # Drift check against Quarto's own base file, not against constants copied here: a renamed
        # key or a reworded default upstream fails at once, and so does a key Quarto adds — it must
        # land in reports/common/_language.yml or in the deliberate omissions, never in silence.
        $languageDir = Find-QuartoShareLanguageDir
        if (-not $languageDir) {
            Set-ItResult -Skipped -Because 'Quarto is not installed; the toolkit''s build ships no Quarto, so there this always skips'
            return
        }
        $bundledPath = Join-Path $languageDir '_language.yml'
        if (-not (Test-Path -LiteralPath $bundledPath)) {
            throw "Quarto is on PATH but carries no _language.yml under $languageDir."
        }
        $bundled = [System.IO.File]::ReadAllText($bundledPath) | ConvertFrom-Yaml -ErrorAction Stop
        $mine = [System.IO.File]::ReadAllText($script:LanguageFile) | ConvertFrom-Yaml -ErrorAction Stop
        foreach ($key in @($mine.Keys)) {
            $bundled.ContainsKey($key) | Should -BeTrue `
                -Because "Quarto has no $key, and a key the file names must be one Quarto actually reads"
            $mine[$key] | Should -BeExactly $bundled[$key] `
                -Because "$key must hold Quarto's current default, not English that drifted stale"
        }
        $leftOut = @($bundled.Keys | Where-Object { -not $mine.ContainsKey($_) })
        @($leftOut | Where-Object { $script:DeliberatelyOmitted -notcontains $_ }) | Should -BeNullOrEmpty `
            -Because 'a key Quarto added is either a string a report prints, so it belongs in the file, or it is not, so it belongs in the deliberate omissions'
        @($script:DeliberatelyOmitted | Where-Object { -not $bundled.ContainsKey($_) }) | Should -BeNullOrEmpty `
            -Because 'the omissions list names keys Quarto no longer has, and must go stale as loudly as the file would'
    }

    It 'are generated by an active po4a entry named the way Quarto resolves siblings' {
        $entry = @($script:ConfigLines | Where-Object { $_ -match '^\[type: yaml\] reports/common/_language\.yml ' })
        $entry.Count | Should -Be 1 -Because 'the entry translating Quarto''s interface text must be active exactly once'
        $entry[0] | Should -Match ' \$lang:reports/common/_language-\$lang\.yml ' `
            -Because 'po4a must write one sibling for every language of [po4a_langs]'
        $entry[0] | Should -Not -Match '_language\.\S+\.yml' -Because 'po4a''s dot style names files Quarto never reads'
        $entry[0] | Should -Match 'opt:"--keep 0"' `
            -Because 'without it a sibling below po4a''s default threshold is not written, and the report that names the file prints all of these texts in English'
    }

    It 'carry no leftover comment from the disabled entry' {
        # The entry is now active and reports/common/_language.yml is tracked, so neither the
        # "Missing file" FIXME nor the commented-out entry has a reason to remain.
        $stale = @($script:ConfigLines | Where-Object { $_ -match 'FIXME' -or ($_ -match '^#\s*\[type:' -and $_ -match '_language\.yml') })
        $stale.Count | Should -Be 0 -Because 'the entry is active and the file is tracked, so both leftover lines are wrong'
    }

    It 'have every their keys listed in the po4a entry, which is what po4a extracts' {
        $entry = @($script:ConfigLines | Where-Object { $_ -match '^\[type: yaml\] reports/common/_language\.yml ' })
        if ($entry.Count -ne 1) {
            throw 'there is no active entry: an unlisted key is invisible to po4a''s YAML module, so every string of the file is untranslatable'
        }
        $listed = [regex]::Match($entry[0], "opt:`"-o keys='([^']*)'`"").Groups[1].Value -split '\s+'
        @($listed | Sort-Object -Unique) | Should -Be @($script:LanguageKeys | Sort-Object -Unique) `
            -Because 'po4a''s YAML module extracts only the keys the config names'
    }

    It 'stay out of git, as the tracked English source is' {
        $ignore = Get-Content -LiteralPath $script:GitIgnorePath
        $ignore | Should -Contain '_language-*.yml'
    }
}

Describe 'A generated language file against a real Quarto' {
    # po4a's YAML module writes a master key whose value is empty as a key with no value
    # (TransTractor.pm's do_hash: an empty element prints 'name:' and moves on to the next key,
    # the translation never consulted), and Quarto refuses such a field outright: 'Field "x" has
    # empty value but it must instead be a string'. One rejected sibling stops every language's
    # render, because a bad file named by `language:` is read before any document builds. Only a
    # build proves the generated files are what Quarto accepts, so this generates one sibling
    # through the pinned po4a from a stub catalogue and renders a small document with it. The skip
    # check covers a machine that lacks Quarto or po4a — the toolkit's build ships neither, so
    # there it always skips; po4a present but its gettext missing fails the first run, loudly,
    # with po4a's own output.
    It 'builds a small document with a sibling generated from a stub catalogue' {
        $quarto = Get-Command quarto -ErrorAction SilentlyContinue
        $wsl = Get-Command wsl -ErrorAction SilentlyContinue
        $nativePo4a = Get-Command po4a -ErrorAction SilentlyContinue
        $submodule = Join-Path $script:RepoRoot 'tools/po4a/po4a'
        if (-not $quarto -or ((-not $nativePo4a) -and (-not ($wsl -and (Test-Path -LiteralPath $submodule))))) {
            Set-ItResult -Skipped -Because 'Quarto, or po4a (native or through WSL on the tools/po4a submodule), is missing; the toolkit''s build ships neither and always skips this'
            return
        }
        if ($wsl -and -not $nativePo4a) {
            $msgmerge = ('msgmerge' | & $wsl.Source -e bash -c 'command -v msgmerge' | Out-String).Trim()
            if (-not $msgmerge) {
                Set-ItResult -Skipped -Because 'WSL carries no msgmerge, which po4a needs to build its catalogues'
                return
            }
        }

        $scratch = Join-Path $TestDrive 'gen'
        New-Item -ItemType Directory -Path $scratch | Out-Null

        # The tracked English source is the master: what the pipeline ships must render, keys and
        # values as they are committed. The catalogue is the invented part, a scratch language.et.po
        # nobody commits.
        $masterCopy = Join-Path $scratch '_language.yml'
        Copy-Item -LiteralPath $script:LanguageFile -Destination $masterCopy

        $keys = ([System.IO.File]::ReadAllText($masterCopy) | ConvertFrom-Yaml -ErrorAction Stop).Keys
        $keyString = @($keys | Sort-Object -Unique) -join ' '
        $cfg = @(
            '[po4a_langs] et'
            '[po4a_paths] language.pot $lang:language.$lang.po'
            '[options] --width 0 --master-charset UTF-8 --localized-charset UTF-8 --wrap-po newlines --master-language en'
            "[type: yaml] _language.yml et:_language-et.yml opt:`"-o keys='$keyString'`" opt:`"--keep 0`""
        ) -join "`n"
        $utf8NoBom = [System.Text.UTF8Encoding]::new($false)
        [System.IO.File]::WriteAllText((Join-Path $scratch 'language.po4a.cfg'), $cfg + "`n", $utf8NoBom)

        $qmd = @'
---
title: "Small"
lang: et
toc: true
format: html
language: _language.yml
execute:
  enabled: false
---

## One

Text under one heading, referencing @tbl-small.

## Two

| a | b |
|---|---|
| 1 | 2 |

: Small caption {#tbl-small}
'@
        [System.IO.File]::WriteAllText((Join-Path $scratch 'small.qmd'), $qmd, $utf8NoBom)

        # First run extracts the template and msginit's the empty catalogue.
        $wslRepo = $null
        if ($wsl -and -not $nativePo4a) {
            Push-Location $script:RepoRoot
            try { $wslRepo = (& wsl wslpath -a . | Out-String).Trim() } finally { Pop-Location }
        }
        $runPo4a = {
            Push-Location $scratch
            try {
                if ($nativePo4a) {
                    (& po4a language.po4a.cfg --keep 0 2>&1 | Out-String)
                } else {
                    $wslScratch = (& wsl wslpath -a . | Out-String).Trim()
                    (& wsl -e bash -c "cd '$wslScratch' && PERL_UNICODE=SDA PERLLIB='$wslRepo/tools/po4a/lib' '$wslRepo/tools/po4a/po4a' language.po4a.cfg --keep 0" 2>&1 | Out-String)
                }
            } finally {
                Pop-Location
            }
        }
        $extractOut = & $runPo4a
        $LASTEXITCODE | Should -Be 0 -Because "the first po4a run (template and catalogue) must succeed; output:`n$extractOut"

        # Fill two msgstrs of the fresh catalogue: the table prefix and the contents title, the two
        # strings the small document prints — the prefix in the numbered caption of the labeled
        # table, the title above the table of contents. An unlabeled table's caption carries no
        # prefix at all, so the label is what puts crossref-tbl-title on the page; a reference to
        # the table is not needed for that, it only spells the prefix again in the link text.
        # The po4a YAML module names the key only in the `#. type:` comment, so the stubs key on the
        # msgid, unique in a catalogue of this master.
        $poPath = Join-Path $scratch 'language.et.po'
        $stubs = @{ 'Table' = 'Tabel'
                    'Table of contents' = 'Sisukord' }
        $poLines = Get-Content -LiteralPath $poPath
        $currentId = $null
        $filled = 0
        $poLines = foreach ($line in $poLines) {
            if ($line -match '^msgid "(.+)"$') { $currentId = $Matches[1]; $line; continue }
            if ($currentId -and $line -eq 'msgstr ""' -and $stubs.ContainsKey($currentId)) {
                $filled += 1
                $stub = $stubs[$currentId]
                $currentId = $null
                'msgstr "' + $stub + '"'
            } else {
                $line
            }
        }
        $filled | Should -Be 2 -Because 'the catalogue must offer the stub translation for both msgids the document prints'
        [System.IO.File]::WriteAllText((Join-Path $scratch 'language.et.po'), ($poLines -join "`n") + "`n", $utf8NoBom)

        # The second run must not treat run 1's sibling as current: po4a compares file ages, and a
        # fast machine leaves the filled catalogue and the generated file in the same second, where
        # po4a sees nothing newer. Removing the sibling makes the regeneration unconditional.
        $sibling = Join-Path $scratch '_language-et.yml'
        Remove-Item -LiteralPath $sibling -ErrorAction SilentlyContinue

        $buildOut = & $runPo4a
        $LASTEXITCODE | Should -Be 0 -Because "the second po4a run must generate the sibling; output:`n$buildOut"
        Test-Path -LiteralPath $sibling | Should -BeTrue -Because 'po4a withheld the sibling even at --keep 0'
        $generated = [System.IO.File]::ReadAllText($sibling) | ConvertFrom-Yaml -ErrorAction Stop
        $generated.'crossref-tbl-title' | Should -BeExactly 'Tabel' -Because 'the stub translation must reach the generated file'
        $generated.'toc-title-document' | Should -BeExactly 'Sisukord' -Because 'the second stub translation must reach the generated file'

        $render = (& quarto render (Join-Path $scratch 'small.qmd') --to html 2>&1 | Out-String)
        $renderTail = ($render -split "`n" | Select-Object -Last 12) -join "`n"
        $LASTEXITCODE | Should -Be 0 -Because "a document built on the generated file must render; the last lines were:`n$renderTail"
        # The caption of the labeled table is where the language file meets the page: Quarto
        # numbers it through its cross-reference machinery, which spells the prefix from
        # crossref-tbl-title; the contents title stands above the table of contents.
        $html = [System.IO.File]::ReadAllText((Join-Path $scratch 'small.html'))
        $html | Should -Match 'Tabel&nbsp;1: Small caption' `
            -Because 'the translated crossref prefix must stand in the numbered caption, not merely somewhere on the page'
        $html | Should -Match 'Sisukord' -Because 'the translated contents title must reach the rendered document'
    }
}

Describe 'Build-LocaleQmd''s language wiring' {
    It 'names the reports'' language file in a wrapper, whether or not Quarto translates its language' -ForEach @(
        @{ Locale = 'et'; LcAll = 'et_EE.UTF-8' }
        @{ Locale = 'de'; LcAll = 'de_DE.UTF-8' }
    ) {
        $built = Build-LocaleQmd -MasterText $script:MasterFixture -Locale $Locale -LcAll $LcAll
        @($built -split "`n" -ceq 'language: ../common/_language.yml').Count | Should -Be 1
        $built | Should -Match "(?m)^lang: $Locale$"
    }

    It 'leaves the English master without it, whose texts Quarto has' {
        $masters = @(Get-ChildItem -LiteralPath $script:ReportsDir -Directory |
            ForEach-Object { Join-Path $_.FullName "$($_.Name).qmd" } | Where-Object { Test-Path -LiteralPath $_ })
        $masters | Should -Not -BeNullOrEmpty
        $masters | ForEach-Object { [System.IO.File]::ReadAllText($_) | Should -Not -Match '(?m)^language:' }
    }
}
