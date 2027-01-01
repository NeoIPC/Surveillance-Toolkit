#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Pester tests for the named-placeholder check of scripts/Test-PoPlaceholders.ps1.

.DESCRIPTION
    Runs the script on a one-entry catalogue written for each case and reads the named-placeholder
    violations it prints, together with its exit code, which is the number of violations it found. A
    translation may reorder the named placeholders but must keep every name, spelled as the source
    spells it: glue refuses a name it has no value for, and a value whose name the translation dropped
    leaves the sentence without an error.

    The printed violation is the oracle rather than the exit code alone, because a script that fails
    for any other reason exits non-zero too, and would pass every case that expects a violation.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/PoPlaceholders.Tests.ps1
#>

BeforeAll {
    $checker = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' 'Test-PoPlaceholders.ps1')).Path

    # Writes a catalogue holding one translated entry, fuzzy if asked, and returns the checker's exit
    # code, the named-placeholder violations it printed, the translation it printed as found, and the
    # number of fuzzy entries its summary says it left unchecked.
    function Invoke-Checker {
        param([string]$MsgId, [string]$MsgStr, [switch]$Fuzzy)
        $dir = Join-Path ([IO.Path]::GetTempPath()) ([IO.Path]::GetRandomFileName())
        New-Item -ItemType Directory -Path $dir | Out-Null
        try {
            $flag = if ($Fuzzy) { "#, fuzzy`n" } else { '' }
            $po = "msgid `"`"`nmsgstr `"Content-Type: text/plain; charset=UTF-8\n`"`n`n" +
                  "$flag" + "msgid `"$MsgId`"`nmsgstr `"$MsgStr`"`n"
            [IO.File]::WriteAllText((Join-Path $dir 'reports.de.po'), $po, [Text.UTF8Encoding]::new($false))
            $output = & pwsh -NoProfile -File $checker -Path $dir *>&1 | Out-String
            $lines = $output -split '\r?\n'
            [pscustomobject]@{
                ExitCode   = $LASTEXITCODE
                Violations = @($lines | Where-Object { $_ -match ': error: Named placeholders: ' })
                Found      = @($lines | Where-Object { $_ -match '^\s+Found: ' } |
                    ForEach-Object { ($_ -replace '^\s+Found: ', '').Trim() })
                Fuzzy      = @($lines | Where-Object { $_ -match '^Fuzzy entries not checked: ' } |
                    ForEach-Object { [int]($_ -replace '^Fuzzy entries not checked: ', '') })
            }
        } finally {
            Remove-Item -LiteralPath $dir -Recurse -Force
        }
    }
}

Describe 'Named placeholders in a translation' {

    It 'passes a translation that keeps every name, in another order' {
        $result = Invoke-Checker '{count} infections in {department}' 'In {department}: {count} Infektionen'
        $result.Violations | Should -BeNullOrEmpty
        $result.ExitCode | Should -Be 0
    }

    It 'reports a translation that drops a name' {
        $result = Invoke-Checker '{count} infections in {department}' '{count} Infektionen'
        $result.Violations | Should -HaveCount 1
        $result.Found | Should -Be '{count}'
        $result.ExitCode | Should -Be 1
    }

    It 'reports a translation that renames one' {
        $result = Invoke-Checker 'The neonatal department at {hospital}' 'Die Abteilung der {krankenhaus}'
        $result.Violations | Should -HaveCount 1
        $result.Found | Should -Be '{krankenhaus}'
        $result.ExitCode | Should -Be 1
    }

    It 'reports a translation that changes the case of one, as glue reads names case-sensitively' {
        $result = Invoke-Checker '{column}: the number' '{Column}: die Anzahl'
        $result.Violations | Should -HaveCount 1
        $result.Found | Should -Be '{Column}'
        $result.ExitCode | Should -Be 1
    }

    It 'reports a translation that turns an escaped brace into a placeholder' {
        $result = Invoke-Checker 'Write {{name}} literally' 'Schreibe {name} wörtlich'
        $result.Violations | Should -HaveCount 1
        $result.Found | Should -Be '{name}'
        $result.ExitCode | Should -Be 1
    }

    It 'takes neither a heading anchor nor a .NET index for a named placeholder' {
        $result = Invoke-Checker 'Methods {#sec-methods} in {0} parts' 'Methoden {#sec-methoden} in {0} Teilen'
        $result.Violations | Should -BeNullOrEmpty
        $result.ExitCode | Should -Be 0
    }

    It 'takes no TeX command argument for a named placeholder' {
        $result = Invoke-Checker '{rate} per \\text{days}' '{rate} pro \\text{Tage}'
        $result.Violations | Should -BeNullOrEmpty
        $result.ExitCode | Should -Be 0
    }

    It 'leaves a fuzzy entry unchecked, since po4a does not render it' {
        $result = Invoke-Checker '{count} infections in {department}' '{count} Infektionen' -Fuzzy
        $result.Violations | Should -BeNullOrEmpty
        $result.Fuzzy | Should -Be 1
        $result.ExitCode | Should -Be 0
    }
}

Describe 'Printf placeholders in a translation' {

    It 'takes no per cent sign before a word for a placeholder' {
        (Invoke-Checker 'At least 70% of the consumption' 'Mindestens 70 % des Verbrauchs').ExitCode | Should -Be 0
        (Invoke-Checker 'At least 70% of the consumption' 'Щонайменше 70 % споживання').ExitCode | Should -Be 0
    }

    It 'takes no per cent sign before a hyphenated word for a placeholder' {
        # Dutch writes "95 %-intervallen"; a hyphen-flag class would read it as %i.
        (Invoke-Checker 'Confidence intervals are 95% intervals' 'De intervallen zijn 95 %-intervallen').ExitCode | Should -Be 0
        (Invoke-Checker 'Group size in % of the cohort' 'Groep %-grootte').ExitCode | Should -Be 0
    }

    It 'reports a translation that drops one' {
        (Invoke-Checker '%s: 5%d of %-8.2f' '%s: 5%d of').ExitCode | Should -Be 1
    }

    It 'takes a per cent sign against a letter for part of the word, in German and Dutch' {
        # German writes "100%ige", Dutch "100%-grootte"; a bare %i or %-g would be a placeholder.
        (Invoke-Checker 'Coverage is 100% of the units' 'Abdeckung ist 100%ige der Einheiten').ExitCode | Should -Be 0
        (Invoke-Checker 'Group size in % of the cohort' 'Groep 100%-grootte').ExitCode | Should -Be 0
    }

    It 'takes a per cent sign behind a number for no placeholder, in Estonian' {
        # Estonian writes the ending of the case after a hyphen, as in "50%-s juhtudest".
        (Invoke-Checker 'In 50% of the cases' '50%-s juhtudest').ExitCode | Should -Be 0
        (Invoke-Checker 'In {value}% of the cases' '{value}%-s juhtudest').ExitCode | Should -Be 0
    }

    It 'counts the real placeholder of a text that holds such a word beside it' {
        $result = Invoke-Checker '{count} infections, %s of %-8.2f units' '{count} Infektionen, %s van %-8.2f eenheden (100%ige, 100%-grootte)'
        $result.ExitCode | Should -Be 0
        $result.Violations | Should -BeNullOrEmpty
    }

    It 'finds no conversion written directly against a letter or a number in the repository''s own templates' {
        # The check reads a conversion that a letter follows as the tail of a word, and one that a number or
        # its placeholder precedes as a per cent sign, not as a placeholder; a template holding such a
        # conversion would then go unchecked, so it is refused here rather than passed over.
        $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..')).Path
        $templates = @(
            (Get-ChildItem -LiteralPath (Join-Path $repoRoot 'po') -File -Filter '*.pot').FullName
            (Get-ChildItem -LiteralPath (Join-Path $repoRoot 'scripts' 'po') -File -Filter '*.pot').FullName
        )
        $templates.Count | Should -BeGreaterThan 0
        $hits = foreach ($template in $templates) {
            $text = [IO.File]::ReadAllText($template)
            $conversion = '%[+0#-]*[0-9]*\.?[0-9]*[sdifuxoegcp]'
            foreach ($m in [regex]::Matches($text, "$conversion[A-Za-z]|[0-9}]$conversion")) {
                '{0}: {1}' -f (Split-Path -Leaf $template), $m.Value
            }
        }
        @($hits) | Should -BeNullOrEmpty
    }
}

Describe 'Inline R spans in a translation' {

    It 'passes a translation that keeps every span, in another order' {
        (Invoke-Checker '`r cases` of `r patients` patients' 'Von `r patients` Patienten `r cases`').ExitCode | Should -Be 0
    }

    It 'reports a translation that <Change>' -ForEach @(
        @{ Change = 'drops a span'; Translation = '`r cases` Patienten' }
        @{ Change = 'rewrites a span'; Translation = '`r cases` von `r infants` Patienten' }
        @{ Change = 'writes a span in other letter case'; Translation = '`r cases` von `r Patients` Patienten' }
        @{ Change = 'holds one span twice and another not at all'; Translation = '`r cases` von `r cases` Patienten' }
    ) {
        (Invoke-Checker '`r cases` of `r patients` patients' $Translation).ExitCode | Should -Be 1
    }
}

Describe 'Active entries whose msgid the family template no longer carries' {

    BeforeAll {
        # Writes a family with its template and a German catalogue, plus a catalogue of no family at
        # all, where an entry with its translation, an entry still untranslated, an obsolete entry,
        # and a fuzzy entry all carry a msgid the template has dropped and only the two active
        # translated-and-untranslated entries are named by. Returns the checker's exit code, its
        # warning lines, the summary line counting them, and the msgid line numbers of the two
        # entries the warnings must point at, read off the catalogue as written.
        function Invoke-StaleChecker {
            param([switch]$ReportOnly, [switch]$WithMsgctxt, [switch]$BrokenTemplate)
            $dir = Join-Path ([IO.Path]::GetTempPath()) ([IO.Path]::GetRandomFileName())
            New-Item -ItemType Directory -Path $dir | Out-Null
            try {
                $utf8 = [Text.UTF8Encoding]::new($false)
                $header = "msgid `"`"`nmsgstr `"Content-Type: text/plain; charset=UTF-8\n`"`n`n"
                $potExtra = if ($WithMsgctxt) {
                    'msgctxt "ctx.shared"' + "`n" + 'msgid "shared wording"' + "`n" + 'msgstr ""' + "`n"
                } else { '' }
                $pot = if ($BrokenTemplate) {
                    'Not a gettext file: a template this script cannot read.' + "`n"
                } else {
                    $header + 'msgid "kept source"' + "`n" + 'msgstr ""' + "`n`n" +
                    'msgid "another kept"' + "`n" + 'msgstr ""' + "`n" + $potExtra
                }
                [IO.File]::WriteAllText((Join-Path $dir 'family.pot'), $pot, $utf8)
                $po = $header +
                      'msgid "kept source"' + "`n" + 'msgstr "Uebersetzt"' + "`n`n" +
                      '#~ msgid "vanished obsolete"' + "`n" + '#~ msgstr "Veraltet"' + "`n`n" +
                      'msgid "vanished translated"' + "`n" + 'msgstr "Verschwunden"' + "`n`n" +
                      'msgid "vanished untranslated"' + "`n" + 'msgstr ""' + "`n`n" +
                      '#, fuzzy' + "`n" + 'msgid "vanished fuzzy"' + "`n" + 'msgstr "Unscharf"' + "`n"
                if ($WithMsgctxt) {
                    # The first pair's context and msgid both stand in the template; the second's
                    # msgid does, under the other context, while its own context is gone.
                    $po += "`n" +
                           'msgctxt "ctx.shared"' + "`n" + 'msgid "shared wording"' + "`n" +
                           'msgstr "Geteilter Wortlaut"' + "`n`n" +
                           'msgctxt "ctx.gone"' + "`n" + 'msgid "shared wording"' + "`n" +
                           'msgstr "Entfallener Wortlaut"' + "`n"
                }
                [IO.File]::WriteAllText((Join-Path $dir 'family.de.po'), $po, $utf8)
                if ($BrokenTemplate) {
                    # A second catalogue of the same family: an unreadable template that is not
                    # remembered as such is re-read and re-reported once per member.
                    [IO.File]::WriteAllText((Join-Path $dir 'family.fr.po'), $po, $utf8)
                }
                [IO.File]::WriteAllText((Join-Path $dir 'lonely.de.po'), $header, $utf8)
                $physical = $po -split "`n"
                $pwshArgs = @('-NoProfile', '-File', $checker, '-Path', $dir)
                if ($ReportOnly) { $pwshArgs += '-ReportOnly' }
                $output = & pwsh @pwshArgs *>&1 | Out-String
                $lines = $output -split '\r?\n'
                [pscustomobject]@{
                    ExitCode          = $LASTEXITCODE
                    Warnings          = @($lines | Where-Object { $_ -match ': warning: ' })
                    Summary           = @($lines | Where-Object { $_ -match '^Stale active entries' })
                    Errors            = @($lines | Where-Object { $_ -match ':1:1: error: ' })
                    InspectedLine     = @($lines | Where-Object { $_ -match 'could not be inspected' })
                    TranslatedLine    = [Array]::IndexOf($physical, 'msgid "vanished translated"') + 1
                    UntranslatedLine  = [Array]::IndexOf($physical, 'msgid "vanished untranslated"') + 1
                }
            } finally {
                Remove-Item -LiteralPath $dir -Recurse -Force
            }
        }
    }

    It 'names the translated entry whose msgid the template dropped, at its msgid line' {
        $result = Invoke-StaleChecker
        $warning = @($result.Warnings | Where-Object { $_ -match 'vanished translated' })
        $warning | Should -HaveCount 1
        $warning[0] | Should -Match ('family\.de\.po:' + $result.TranslatedLine + ':1: warning: msgid "')
        $warning[0] | Should -Match 'family\.pot no longer carries it\.$'
        $warning[0] | Should -Not -Match 'untranslated'
    }

    It 'names the stale entry that is still untranslated, marked as such' {
        $result = Invoke-StaleChecker
        $warning = @($result.Warnings | Where-Object { $_ -match 'vanished untranslated' })
        $warning | Should -HaveCount 1
        $warning[0] | Should -Match ('family\.de\.po:' + $result.UntranslatedLine + ':1: warning: msgid "')
        $warning[0] | Should -Match '\(untranslated\)'
    }

    It 'leaves the obsolete and the fuzzy entry unreported, as neither is active' {
        $result = Invoke-StaleChecker
        $result.Warnings | Should -HaveCount 2
        $result.Warnings | Should -Not -Match 'vanished obsolete'
        $result.Warnings | Should -Not -Match 'vanished fuzzy'
    }

    It 'counts the stale entries in the summary and passes the run without -ReportOnly' {
        $result = Invoke-StaleChecker
        $result.ExitCode | Should -Be 0
        $result.Summary | Should -HaveCount 1
        $result.Summary[0] | Should -Match 'Stale active entries \(warning only\): 2'
    }

    It 'passes the run with -ReportOnly too' {
        (Invoke-StaleChecker -ReportOnly).ExitCode | Should -Be 0
    }

    It 'compares the msgid together with its msgctxt, as one key''s vanished pair stays gone under another key''s equal text' {
        $result = Invoke-StaleChecker -WithMsgctxt
        $warnings = @($result.Warnings | Where-Object { $_ -match 'shared wording' })
        $warnings | Should -HaveCount 1
        $result.Warnings | Should -HaveCount 3
        $result.ExitCode | Should -Be 0
    }

    It 'reports an unreadable family template once for the whole family, and fails the run under -ReportOnly' {
        $result = Invoke-StaleChecker -BrokenTemplate -ReportOnly
        $result.ExitCode | Should -Be 1
        $result.Errors | Should -HaveCount 1
        $result.Errors[0] | Should -Match 'family\.pot:1:1: error: parsed no entries'
        $result.InspectedLine | Should -HaveCount 1
        $result.InspectedLine[0] | Should -Match '^1 catalogue\(s\) could not be inspected'
    }
}

Describe 'Summary counts across catalogues with untranslated entries' {
    # The parser keeps untranslated entries for the stale-entry check, so the counting loop must
    # leave them out of every file's count — including the first file's, where a count left over
    # from a previous file would subtract nothing.
    It 'counts every translated entry once, no untranslated one, and no fuzzy one twice' {
        # The violation entry pins the per-file count in the "Files with violations" footer, which
        # is printed only for a file with at least one violation.
        $dir = Join-Path ([IO.Path]::GetTempPath()) ([IO.Path]::GetRandomFileName())
        New-Item -ItemType Directory -Path $dir | Out-Null
        try {
            $header = "msgid `"`"`nmsgstr `"Content-Type: text/plain; charset=UTF-8\n`"`n`n"
            $utf8 = [Text.UTF8Encoding]::new($false)
            $first = $header +
                "msgid `"first`"`nmsgstr `"erster`"`n`n" +
                "msgid `"second`"`nmsgstr `"zweiter`"`n`n" +
                "msgid `"Hello {name} and {count}`"`nmsgstr `"Hallo {name}`"`n`n" +
                "msgid `"open`"`nmsgstr `"`"`n"
            $second = $header +
                "msgid `"open2`"`nmsgstr `"`"`n`n" +
                "#, fuzzy`nmsgid `"third`"`nmsgstr `"dritter`"`n"
            [IO.File]::WriteAllText((Join-Path $dir 'reports.de.po'), $first, $utf8)
            [IO.File]::WriteAllText((Join-Path $dir 'reports.fr.po'), $second, $utf8)
            $output = & pwsh -NoProfile -File $checker -Path $dir *>&1 | Out-String
            $lines = $output -split '\r?\n'
            $totals = @($lines | Where-Object { $_ -match '^Total entries validated: ' } |
                ForEach-Object { [int]($_ -replace '^Total entries validated: ', '') })
            $fuzzy = @($lines | Where-Object { $_ -match '^Fuzzy entries not checked: ' } |
                ForEach-Object { [int]($_ -replace '^Fuzzy entries not checked: ', '') })
            # reports.de.po: the header plus two plain and one violating translated entries;
            # reports.fr.po: the header only. Both catalogues carry an untranslated entry: a count
            # that subtracts the previous file's empties only loses what the last file's are worth.
            $totals | Should -HaveCount 1
            $totals[0] | Should -Be 5
            $fuzzy[0] | Should -Be 1
            # The exit code is the violation count: the dropped {count} placeholder.
            $LASTEXITCODE | Should -Be 1
            @($lines | Where-Object { $_ -match 'reports\.de\.po: 1 violation\(s\) in 4 entries' }) |
                Should -HaveCount 1
            @($lines | Where-Object { $_ -match 'reports\.fr\.po' }) | Should -HaveCount 0
        } finally {
            Remove-Item -LiteralPath $dir -Recurse -Force
        }
    }
}

Describe 'Stale entries listed per catalogue, capped at ten' {
    # A family whose catalogues lag their template by thousands of entries would otherwise list every
    # one of them and drown the run in warnings. So: one summary line per catalogue, at most ten
    # entries beneath it, the rest behind -Verbose; the entry lines themselves are unchanged.

    BeforeAll {
        # Writes one family: a template with a single kept entry, a German catalogue whose $Stale
        # msgids the template has dropped (plus the kept one, translated, so the catalogue parses
        # clean of violations), and a French catalogue carrying only the kept entry. Runs the
        # checker over the directory and returns its exit code and full output text; -Verbose from
        # the caller rides through because the run collects every stream.
        function Invoke-CappedStaleRun {
            param([int]$Stale, [switch]$VerboseRun)
            $dir = Join-Path ([IO.Path]::GetTempPath()) ([IO.Path]::GetRandomFileName())
            New-Item -ItemType Directory -Path $dir | Out-Null
            try {
                $utf8 = [Text.UTF8Encoding]::new($false)
                $header = "msgid `"`"`nmsgstr `"Content-Type: text/plain; charset=UTF-8\n`"`n`n"
                $kept = 'msgid "kept source"' + "`n" + 'msgstr "uebersetzt"' + "`n"
                $pot = $header + 'msgid "kept source"' + "`n" + 'msgstr ""' + "`n"
                $gone = ($null = [System.Text.StringBuilder]::new())
                for ($i = 1; $i -le $Stale; $i++) {
                    $null = $gone.AppendLine("msgid `"vanished $i`"`nmsgstr `"uebersetzt $i`"`n")
                }
                [IO.File]::WriteAllText((Join-Path $dir 'family.pot'), $pot, $utf8)
                [IO.File]::WriteAllText((Join-Path $dir 'family.de.po'), $header + $kept + $gone, $utf8)
                [IO.File]::WriteAllText((Join-Path $dir 'family.fr.po'), $header + $kept, $utf8)
                $pwshArgs = @('-NoProfile', '-File', $checker, '-Path', $dir)
                if ($VerboseRun) { $pwshArgs += '-Verbose' }
                $output = & pwsh @pwshArgs *>&1 | Out-String
                [pscustomobject]@{
                    ExitCode = $LASTEXITCODE
                    Output   = $output
                    Lines    = $output -split '\r?\n'
                }
            } finally {
                Remove-Item -LiteralPath $dir -Recurse -Force
            }
        }
    }

    It 'gives each catalogue with stale entries one summary line, and none to the catalogue without' {
        $result = Invoke-CappedStaleRun -Stale 3
        @($result.Lines | Where-Object { $_ -match '^family, de: 3 stale active entries \(warning only\)$' }) |
            Should -HaveCount 1
        @($result.Lines | Where-Object { $_ -match '^family, fr:' }) | Should -HaveCount 0
        # All three entries stand beneath the catalogue's line, so none is unlisted and the total names no
        # hidden count: the note would be a lie here, as every stale entry in this run is really listed.
        @($result.Lines | Where-Object {
            $_ -match '^Stale active entries \(warning only\): 3$' }) |
            Should -HaveCount 1
    }

    It 'lists all ten entries when the catalogue holds exactly ten, with no continuation line' {
        $result = Invoke-CappedStaleRun -Stale 10
        @($result.Lines | Where-Object { $_ -match ': warning: ' }) | Should -HaveCount 10
        $result.Output | Should -Not -Match 'lists all'
        @($result.Lines | Where-Object {
            $_ -match '^Stale active entries \(warning only\): 10$' }) |
            Should -HaveCount 1
        $result.ExitCode | Should -Be 0
    }

    It 'lists ten of eleven and sends the rest behind -Verbose' {
        $result = Invoke-CappedStaleRun -Stale 11
        @($result.Lines | Where-Object { $_ -match ': warning: ' }) | Should -HaveCount 10
        $result.Output | Should -Not -Match '"vanished 11"'
        @($result.Lines | Where-Object { $_ -match '^… and 1 more; -Verbose lists all$' }) |
            Should -HaveCount 1
        $result.ExitCode | Should -Be 0
    }

    It 'names in the total the count hidden behind -Verbose when a catalogue overflows ten' {
        # Fourteen stale entries: ten listed, four behind -Verbose. The total counts all fourteen and
        # names the four it does not show, so the reader is not left to subtract. A catalogue of ten or
        # fewer lists every entry, so its total names no hidden count -- the exactly-ten test and the
        # three-entry one hold that case.
        $result = Invoke-CappedStaleRun -Stale 14
        @($result.Lines | Where-Object { $_ -match ': warning: ' }) | Should -HaveCount 10
        @($result.Lines | Where-Object {
            $_ -match '^Stale active entries \(warning only\): 14, of which 4 not listed$' }) |
            Should -HaveCount 1
        @($result.Lines | Where-Object { $_ -match '^… and 4 more; -Verbose lists all$' }) |
            Should -HaveCount 1
        $result.ExitCode | Should -Be 0
    }

    It 'lists every entry when run with -Verbose, and drops the continuation line' {
        $result = Invoke-CappedStaleRun -Stale 11 -VerboseRun
        $result.Output | Should -Match '"vanished 11"'
        $result.Output | Should -Not -Match 'lists all'
        @($result.Lines | Where-Object { $_ -match '^family, de: 11 stale active entries' }) |
            Should -HaveCount 1
    }

    It 'separates a four-figure count so a wall of thousands reads as one number' {
        $result = Invoke-CappedStaleRun -Stale 1001
        @($result.Lines | Where-Object {
            $_ -match '^family, de: 1,001 stale active entries \(warning only\)$' }) |
            Should -HaveCount 1
        @($result.Lines | Where-Object { $_ -match '^… and 991 more; -Verbose lists all$' }) |
            Should -HaveCount 1
    }

    It 'counts no stale entries without the not-listed note, since nothing is counted' {
        # The note marks that the summary counts stale entries beyond those listed; at zero stale it
        # qualifies nothing, so the line reads as a plain zero and the run leaves the note off.
        $result = Invoke-CappedStaleRun -Stale 0
        @($result.Lines | Where-Object {
            $_ -match '^Stale active entries \(warning only\): 0$' }) |
            Should -HaveCount 1
        $result.Output | Should -Not -Match 'not listed'
        $result.ExitCode | Should -Be 0
    }
}

Describe 'Weblate-owned catalogues report stale entries as one drain line' {
    # A family named in po/weblate-owned.txt awaits the next drain pull request, which is the only
    # writer of its catalogues; per-entry warnings there name nothing a run can act on. So the
    # family gets one line counting its entries and languages, its entries only behind -Verbose,
    # and the repository-owned catalogues keep the per-catalogue warnings exactly as before.

    BeforeAll {
        # Writes two families to one directory: documentation, which the owned list names, and
        # antibiotics, which it does not. Each template carries the kept entry alone; documentation
        # lags it by two entries in German and one in French, antibiotics by one in German.
        function Invoke-SplitStaleRun {
            param([switch]$VerboseRun, [string]$OutFile)
            $dir = Join-Path ([IO.Path]::GetTempPath()) ([IO.Path]::GetRandomFileName())
            New-Item -ItemType Directory -Path $dir | Out-Null
            try {
                $utf8 = [Text.UTF8Encoding]::new($false)
                $header = "msgid `"`"`nmsgstr `"Content-Type: text/plain; charset=UTF-8\n`"`n`n"
                # The two families use different msgid words so a quiet run can be asserted free
                # of the owned family's entries while the repository-owned warning still names its
                # own msgids: one shared word would make the two indistinguishable in the output.
                function Test-StaleEntries([int]$Count, [string]$Word) {
                    $text = [Text.StringBuilder]::new()
                    for ($i = 1; $i -le $Count; $i++) {
                        $null = $text.AppendLine("msgid `"$Word $i`"`nmsgstr `"uebersetzt $i`"`n")
                    }
                    $text.ToString()
                }
                [IO.File]::WriteAllText((Join-Path $dir 'documentation.pot'),
                    $header + 'msgid "kept source"' + "`n" + 'msgstr ""' + "`n", $utf8)
                [IO.File]::WriteAllText((Join-Path $dir 'documentation.de.po'),
                    $header + 'msgid "kept source"' + "`n" + 'msgstr "Uebersetzt"' + "`n`n" + (Test-StaleEntries 2 'gone'), $utf8)
                [IO.File]::WriteAllText((Join-Path $dir 'documentation.fr.po'),
                    $header + 'msgid "kept source"' + "`n" + 'msgstr "Traduit"' + "`n`n" + (Test-StaleEntries 1 'gone'), $utf8)
                [IO.File]::WriteAllText((Join-Path $dir 'antibiotics.pot'),
                    $header + 'msgid "kept source"' + "`n" + 'msgstr ""' + "`n", $utf8)
                [IO.File]::WriteAllText((Join-Path $dir 'antibiotics.de.po'),
                    $header + 'msgid "kept source"' + "`n" + 'msgstr "Resistent"' + "`n`n" + (Test-StaleEntries 1 'away'), $utf8)
                # The case's own list, not the repository's default: the classification by family
                # name is what is under test, and a default read from the repository root would make
                # these results depend on the committed list's contents.
                [IO.File]::WriteAllText((Join-Path $dir 'owned.txt'), "documentation`n", $utf8)
                $pwshArgs = @('-NoProfile', '-File', $checker, '-Path', $dir,
                    '-WeblateOwnedFile', (Join-Path $dir 'owned.txt'))
                if ($VerboseRun) { $pwshArgs += '-Verbose' }
                if ($OutFile) { $pwshArgs += @('-OutputFile', $OutFile) }
                $output = & pwsh @pwshArgs *>&1 | Out-String
                [pscustomobject]@{
                    ExitCode = $LASTEXITCODE
                    Output   = $output
                    Lines    = $output -split '\r?\n'
                }
            } finally {
                Remove-Item -LiteralPath $dir -Recurse -Force
            }
        }
    }

    It 'gives the owned family one line counting its entries and languages, without the word warning' {
        $result = Invoke-SplitStaleRun
        $drain = @($result.Lines | Where-Object { $_ -match '^documentation: ' })
        $drain | Should -HaveCount 1
        $drain[0] | Should -BeExactly 'documentation: 3 stale active entries in 2 languages await the Weblate drain'
        $drain[0] | Should -Not -Match 'warning'
    }

    It 'lists the owned entries only behind -Verbose, which the build job does not set' {
        $quiet = Invoke-SplitStaleRun
        $quiet.Output | Should -Not -Match 'gone 1'
        $quiet.Output | Should -Not -Match 'gone 2'
        $verbose = Invoke-SplitStaleRun -VerboseRun
        $verbose.Output | Should -Match '"gone 1"'
        $verbose.Output | Should -Match '"gone 2"'
        $verbose.ExitCode | Should -Be 0
    }

    It 'keeps the repository-owned catalogue''s per-catalogue warning and its entry texts' {
        $result = Invoke-SplitStaleRun
        @($result.Lines | Where-Object {
            $_ -match '^antibiotics, de: 1 stale active entries \(warning only\)$' }) |
            Should -HaveCount 1
        @($result.Lines | Where-Object { $_ -match 'antibiotics\.de\.po:\d+:1: warning: msgid "away 1"' }) |
            Should -HaveCount 1
    }

    It 'counts the two kinds apart in the summary' {
        $result = Invoke-SplitStaleRun
        @($result.Lines | Where-Object { $_ -match '^Stale active entries \(warning only\): 1$' }) |
            Should -HaveCount 1
        @($result.Lines | Where-Object {
            $_ -match '^Stale active entries awaiting the Weblate drain: 3$' }) |
            Should -HaveCount 1
        $result.ExitCode | Should -Be 0
    }

    It 'writes the owned family to the -OutputFile report by name, not only the total' {
        # A reader of the report file must see which family awaits the drain, as the base version's
        # per-catalogue lines let them; the count-only summary line would not say which catalogue.
        $outFile = Join-Path ([IO.Path]::GetTempPath()) ([IO.Path]::GetRandomFileName() + '.txt')
        try {
            $null = Invoke-SplitStaleRun -OutFile $outFile
            $written = Get-Content -LiteralPath $outFile
            @($written | Where-Object {
                $_ -eq 'documentation: 3 stale active entries in 2 languages await the Weblate drain' }) |
                Should -HaveCount 1
            ($written -join "`n") | Should -Not -Match 'gone 1'
        } finally {
            Remove-Item -LiteralPath $outFile -Force -ErrorAction SilentlyContinue
        }
    }
}

Describe 'The Weblate-owned list is read or the run refuses' {
    # The list is the one both this script and the catalogue-ownership job read, so both refuse the
    # same states — a missing file, a list without any name, and a line that is no name — rather
    # than one reader quietly proceeding with a shorter list than the other's.

    BeforeAll {
        # Runs the checker over the smallest catalogue that would pass, pointed at a list file
        # written for the case; -Missing leaves the file out and lets the parameter name it.
        function Invoke-ListRun {
            param([string]$ListContent, [switch]$Missing)
            $dir = Join-Path ([IO.Path]::GetTempPath()) ([IO.Path]::GetRandomFileName())
            New-Item -ItemType Directory -Path $dir | Out-Null
            try {
                $utf8 = [Text.UTF8Encoding]::new($false)
                $header = "msgid `"`"`nmsgstr `"Content-Type: text/plain; charset=UTF-8\n`"`n`n"
                [IO.File]::WriteAllText((Join-Path $dir 'reports.de.po'),
                    $header + 'msgid "kept source"' + "`n" + 'msgstr "Uebersetzt"' + "`n", $utf8)
                $listFile = Join-Path $dir 'owned.txt'
                if (-not $Missing) {
                    [IO.File]::WriteAllText($listFile, $ListContent, $utf8)
                }
                $output = & pwsh -NoProfile -File $checker -Path $dir -WeblateOwnedFile $listFile *>&1 | Out-String
                [pscustomobject]@{ ExitCode = $LASTEXITCODE; Output = $output }
            } finally {
                Remove-Item -LiteralPath $dir -Recurse -Force
            }
        }
    }

    It 'refuses a missing list, since a run that could not read the owners vouches for nothing' {
        $run = Invoke-ListRun -ListContent '' -Missing
        $run.ExitCode | Should -Be 1
        $run.Output | Should -BeLike '*vouches for nothing*'
    }

    It 'refuses a list without any name' {
        $run = Invoke-ListRun -ListContent "# comments only, no name`n`n"
        $run.ExitCode | Should -Be 1
        $run.Output | Should -BeLike '*vouches for nothing*'
    }

    It 'refuses a line that is no name, so nothing read from the list can carry a pattern of its own' {
        $run = Invoke-ListRun -ListContent "reports`nBad Name`n"
        $run.ExitCode | Should -Be 1
        $run.Output | Should -BeLike '*vouches for nothing*'
    }

    It 'refuses a capitalised line, so both readers of the list refuse exactly the same files' {
        # The workflow gate's grep -E '^[a-z0-9_]+$' is case-sensitive: a list holding `Reports`
        # passes a case-insensitive name check here yet is refused there, and this run would then
        # treat the family as repository-owned and warn on entries only Weblate can drain.
        $run = Invoke-ListRun -ListContent "Reports`n"
        $run.ExitCode | Should -Be 1
        $run.Output | Should -BeLike '*is no name*'
    }

    It 'accepts a list of names' {
        (Invoke-ListRun -ListContent "reports`ndocumentation`n").ExitCode | Should -Be 0
    }
}
