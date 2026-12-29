#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Pester gate keeping the reports' neoipcr loader free of paths into a sibling repository.

.DESCRIPTION
    load_neoipcr() (reports/common/load-neoipcr.R) loads neoipcr from a source checkout only
    when NEOIPCR_DEV_PATH names one, and otherwise from the installed package; its callers pass
    no path. This gate holds that contract over the reports' own sources:
    rule 1, no call of load_neoipcr carries an argument, spelled directly or routed through
        do.call;
    rule 2, no report file names a path into a sibling neoipcr checkout, whole or joined from
        two strings;
    rule 3, the loader takes no parameter; and
    rule 4, each report source the test lists — the four setup documents, the Partner
        Certificate, the three generators, and the shared dataset helper — keeps its bare load
        (so rule 1 cannot turn green by dropping the calls).

    The scan reads the reports' .R, .Rmd and .qmd files and is case-sensitive, since R names
    are. Rule 1 reads each file whole, so a call with
    its argument wrapped onto the next line matches too; rule 2 reads line by line, since a
    committed path sits on one line. Rules 1 and 2 read comment lines too: prose in a report
    source phrases itself around the forbidden call text rather than quoting it. Rules 3 and 4
    count only lines that are not comments, so a commented-out call neither satisfies them nor
    trips them.

    A static scan cannot reach a path assembled from fragments at run time or a loader fetched
    by name, and rules 3 and 4 skip whole-line comments but read the rest of a code line as
    written, trailing comment included; this gate is a check over the committed shape that
    broke, not a proof that no other violation exists.

    Two further spellings stay green: a loader call taking its argument through pipe syntax or
    another higher-order call instead of a visible parenthesis, which fails the render because
    the loader takes no parameter; and a checkout path whose case this case-sensitive scan does
    not match but a case-insensitive file system would resolve, `../../../NEOIPCR`. Rule 4 reads
    a line at a time, so a bare call split across two lines fails its one-call check even though
    it is bare: strictness, not a gap.

    A committed path reaching a sibling repository (../<repository>) breaches the rule that this
    repository stays self-contained: it resolves only in one outer directory's layout, and two
    such defaults in fact resolved nowhere even there, which is how the Patient Data Report's
    dataset export came to fail on a machine without an installed neoipcr while its own PDF path
    loaded. The environment variable is the single lever the source branch answers to, the one
    the reporting image's service already sets, and the one a workspace render must set
    deliberately; a caller-side default would decide the branch by where the checkout happens
    to sit.

    reports/tests/tools/ is excluded: its scripts generate stored benchmark fixtures rather
    than render reports, none of them sources the common loader, and one defines a loader of
    its own under the same name.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/ReportNeoipcrSourcePaths.Tests.ps1
#>

BeforeAll {
    $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..')).Path
    $reportsDir = Join-Path $repoRoot 'reports'
    $toolsDir = Join-Path $reportsDir 'tests' 'tools'

    # The reports' own sources: R, Rmd and Quarto files under reports/, minus the tools
    # directory (see the block help).
    $reportFiles = Get-ChildItem -LiteralPath $reportsDir -Recurse -File |
        Where-Object { $_.Extension -in '.R', '.Rmd', '.qmd' } |
        Where-Object { -not $_.FullName.StartsWith($toolsDir, [System.StringComparison]::OrdinalIgnoreCase) }

    function Get-LineHits {
        # Every line of a file matching the case-sensitive $Pattern, as
        # "<relative path>:<line number>: <line>", so a failure names each violation
        # instead of just one.
        param([object[]]$Files, [string]$Pattern)
        $hits = [System.Collections.Generic.List[string]]::new()
        foreach ($file in $Files) {
            $relative = $file.FullName.Substring($repoRoot.Length).TrimStart('\', '/')
            Select-String -LiteralPath $file.FullName -Pattern $Pattern -CaseSensitive |
                ForEach-Object { $hits.Add(('{0}:{1}: {2}' -f $relative, $_.LineNumber, $_.Line.Trim())) }
        }
        , $hits
    }

    function Get-TextHit {
        # Every match of the case-sensitive $Pattern in each file read whole, as
        # "<relative path>:<line number>: <text>". A .NET character class crosses newlines,
        # so rule 1 sees an argument wrapped onto the next line, which the line-based
        # Select-String of Get-LineHits would miss.
        param([object[]]$Files, [string]$Pattern)
        $hits = [System.Collections.Generic.List[string]]::new()
        $regex = [regex]::new($Pattern)
        foreach ($file in $Files) {
            $relative = $file.FullName.Substring($repoRoot.Length).TrimStart('\', '/')
            $text = Get-Content -LiteralPath $file.FullName -Raw
            if ($null -eq $text) { continue }  # -Raw of an empty file is $null, which no .NET Matches call takes.
            foreach ($match in $regex.Matches($text)) {
                $line = 1 + [regex]::Matches($text.Substring(0, $match.Index), "`n").Count
                $shown = ($match.Value -replace '\s+', ' ').Trim()
                $hits.Add(('{0}:{1}: {2}' -f $relative, $line, $shown))
            }
        }
        , $hits
    }
}

Describe 'The reports load neoipcr only the one way' {

    It 'calls load_neoipcr nowhere with an argument' {
        # The call-with-argument clause of rule 1. A call of the loader is `load_neoipcr()`,
        # optionally with whitespace inside the parentheses (the one-line shape rule 4 counts as
        # the bare call); any real token in the argument position is the argument this contract
        # forbids, and `\s*[^)\s]` right after the open parenthesis reads that position across
        # lines, the file having been read whole. The `(?<![\w.])` guard keeps a longer name
        # ending in the loader's (a `reload_neoipcr`) from matching, and the backtick clause
        # reads the same call spelled `` `load_neoipcr` ``, the way R quotes a name holding no
        # odd character. The definition `load_neoipcr <- function` has no parenthesis at the
        # name and cannot match. The do.call clause catches the loader named as a value, as
        # `do.call(load_neoipcr, list(dev_pkg_path = x))`, in either quoting style or backticked;
        # a longer name preceded by a word character or a dot (`reload_neoipcr`) is kept out by
        # the same lookbehind, while a name preceded by anything else still matches, as it should:
        # `do.call(neoipcr::load_neoipcr, list(x = 1))` is the loader called with an argument.
        $pattern = '(?<![\w.])load_neoipcr\s*\(\s*[^)\s]|`load_neoipcr`\s*\(\s*[^)\s]|do\.call\s*\(\s*(''load_neoipcr''|"load_neoipcr"|`load_neoipcr`|(?<![\w.])load_neoipcr\b)'
        $hits = Get-TextHit -Files $reportFiles -Pattern $pattern
        ($hits | Should -BeNullOrEmpty)
    }

    It 'names no path into a sibling neoipcr checkout' {
        # The clause of rule 2 that reads whole paths. First alternative: a `../`- or `..\`-
        # prefixed path ending at the `neoipcr` name, as a checkout path ends — a file merely
        # named for the package (the loader's own `../common/load-neoipcr.R`) fails the
        # lookahead, which forbids a name character (`.` of `.R`, `-`, a letter) after it. The
        # path's characters exclude quotes, parentheses, and whitespace: a committed path holds
        # none of them, and a quantifier admitting whitespace would walk the lazy match out of
        # the path into prose on the same line. Second alternative: a string starting with `..`
        # joined to a string ending at `neoipcr`, the split form of the same path as
        # `file.path(dir, "..", "neoipcr")` or `paste0("../", "neoipcr")`; the backreference
        # closes the `..` string with its own quote character, and the `neoipcr` string takes
        # either style, so a join reads green in double, single, or mixed quotes alike; joins
        # of three or more strings are beyond the reach the block help declares.
        $pattern = '\.\.[/\\][^"''()\s]*?neoipcr(?![\w.\-])|([''"])\.\.[^''"]*\1\s*,\s*[''"][^''"]*neoipcr(?![\w.\-])'
        $hits = Get-LineHits -Files $reportFiles -Pattern $pattern
        ($hits | Should -BeNullOrEmpty)
    }

    It 'keeps the loader a function of no parameter' {
        # The clause of rule 3, on the loader's own definition: a commented-out copy does not
        # count, so the definition has to stand as live code.
        $loader = Join-Path $repoRoot 'reports/common/load-neoipcr.R'
        $signature = Select-String -LiteralPath $loader -Pattern '(?<![\w.])load_neoipcr\s*<-\s*function\s*\(([^)]*)\)' -CaseSensitive |
            Where-Object { $_.Line -notmatch '^\s*#' }
        $signature | Should -HaveCount 1
        $signature[0].Matches[0].Groups[1].Value | Should -Be ''
    }

    It 'keeps a bare load in each listed report source' {
        # Rule 4, so rule 1 cannot be satisfied by deleting the calls: each source listed here
        # keeps one line with a bare live call, the line-by-line read counting lines rather than
        # the calls on them; commented-out calls count for neither the one nor an excess, and the
        # `(?<![\w.])` guard keeps a longer name's bare call out of the count.
        foreach ($source in 'Partner-Report/_setup.qmd', 'Reference-Report/_setup.qmd',
            'Validation-Report/_setup.qmd', 'Patient-Data-Report/_setup.qmd',
            'Partner-Certificate/_setup.qmd', 'Partner-Report/Generate-PartnerData.R',
            'Reference-Report/Generate-ReferenceData.R',
            'Patient-Data-Report/Generate-PatientData.R') {
            $file = Join-Path $repoRoot ('reports/{0}' -f $source)
            $reason = 'the {0} must load neoipcr with no argument' -f $source
            $calls = Select-String -LiteralPath $file -Pattern '(?<![\w.])load_neoipcr\s*\(\s*\)' -CaseSensitive |
                Where-Object { $_.Line -notmatch '^\s*#' }
            @($calls) | Should -HaveCount 1 -Because $reason
        }
    }
}
