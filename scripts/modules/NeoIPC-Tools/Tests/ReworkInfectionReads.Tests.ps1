#Requires -Version 7.6
#requires -Module Pester
#requires -Module powershell-yaml

<#
.SYNOPSIS
    Pester gate for the reworked infection reads of both reports.

.DESCRIPTION
    Both reports replace three pooled figures with figures the reader can
    act on: the infection section opens with counts instead of a mean of
    infections per patient, which has no time base; the infectious-agent texts quote the share per
    infection type instead of the pooled detection rate, which depends on each department's mix of
    infection types; and the sepsis and NEC kinds, the exposed patients and their mean days, and the
    departments' follow-up enter where the pooled figure alone stood. Each substitution is a read
    removed as much as a read added, and a left-behind pooled read renders a figure the methods text
    no longer explains. The gate holds both halves of that substitution:

    - The STRUCTURAL half reads the report sources, the three English string layers, and the
      reports catalogue's keys list as text and YAML, and runs everywhere. It names the
      dataset row keys of the kinds (bsi_recognized,
      bsi_commensal, bsi_clinical, nec_surgical, nec_medical) and the column carrying the count the
      recognized-pathogen footnote shows, so the reports and the package cannot drift from one
      another silently; a recoded key that the dataset never carries drops its row from the table
      without a word, which is the failure this half exists to catch. It matches only the reports'
      own literals, so a rename on the package side escapes it and surfaces only in a real render:
      the dataset names it holds stand agreed with the package change that computes them.
    - The BEHAVIOURAL half executes the shared helpers under R and is skipped where Rscript is
      absent, as the interpolation gate's half is; on CI its presence assertion makes an absent R
      a failure, not a silence.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/ReworkInfectionReads.Tests.ps1
#>

BeforeDiscovery {
    # Whether R can load gt, which the decimal-mark reads need: the metadata
    # job installs gt through the shared R setup, so this gate's R half runs
    # there on every push; where a local R has no gt, the tests that need gt
    # skip, and on CI they fail.
    $rscriptPath = (Get-Command Rscript -ErrorAction SilentlyContinue)?.Source
    $hasGt = [bool]$rscriptPath -and
        ((& $rscriptPath --vanilla -e 'cat(requireNamespace("gt", quietly = TRUE))' 2>$null) -eq 'TRUE')
}

BeforeAll {
    $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..')).Path
    $reportsDir = Join-Path $repoRoot 'reports'
    $helpers = Join-Path $reportsDir 'common' 'helpers.R'
    $rscript = (Get-Command Rscript -ErrorAction SilentlyContinue)?.Source

    # The reads of the patients clause a dataset-format marker still governs:
    # each marker matched to its own read, with no other interpolation between
    # the two, so an older marker cannot stand in for the guard's own.
    function Measure-MarkerBoundClauseReads {
        param([string]$Text)
        # The 2400 characters bound the distance a stray marker could
        # otherwise reach — the extract_counts marker's first such target
        # sits thousands of characters away — and nothing more: the pairing
        # rule stands in the lookahead, which lets no interpolation stand
        # between a marker and the clause read it governs.
        ([regex]::Matches($Text, 'NEOIPC-PERMANENT\(dataset-format\)((?!interpolate_translation\()[\s\S]){0,2400}?interpolate_translation\(\s*sR\$nosocomial_patients_clause')).Count
    }

    # Runs an R snippet against a freshly sourced helpers.R and returns its stdout, so each
    # assertion is independent of the others' bindings, as in ReportInterpolationHygiene.Tests.ps1.
    # The existence guard is load-bearing: an ABSENT function also prints no PASS, and the guard
    # keeps that failure a refusal rather than an accident of the snippet.
    function Invoke-RSnippet {
        param([string]$Body, [string[]]$Guard)
        $guardLines = if ($null -eq $Guard) { '' } else {
            ($Guard | ForEach-Object {
                'stopifnot(exists("{0}"), is.function(get("{0}")))' -f $_
            }) -join "`n"
        }
        $script = "source('$($helpers -replace '\\', '/')')`n$guardLines`n$Body"
        $file = New-TemporaryFile
        try {
            [System.IO.File]::WriteAllText($file.FullName, $script, [System.Text.UTF8Encoding]::new($false))
            (& $rscript --vanilla $file.FullName 2>&1) -join "`n"
        } finally {
            Remove-Item -LiteralPath $file.FullName -Force -ErrorAction SilentlyContinue
        }
    }

    function Get-ReportSource {
        param([string]$RelativePath)
        (Get-Content -LiteralPath (Join-Path $reportsDir $RelativePath) -Raw)
    }

    # Every report source text (R, R Markdown, Quarto, YAML) outside the generated language layers,
    # as "file:text" pairs the pattern searches.
    function Get-AllReportSources {
        Get-ChildItem -LiteralPath $reportsDir -Recurse -File -Include '*.qmd', '*.Rmd', '*.R', '*.yaml' |
            Where-Object { $_.FullName -notmatch '[\\/]+content\.[a-z]' } |
            ForEach-Object {
                [pscustomobject]@{
                    Path = [IO.Path]::GetRelativePath($repoRoot, $_.FullName)
                    Text = Get-Content -LiteralPath $_.FullName -Raw
                }
            }
    }

    function Find-ReportSourceMatching {
        param([string]$Pattern)
        (Get-AllReportSources | Where-Object { $_.Text -match $Pattern }).Path
    }

    function Get-EnglishStringLayer {
        param([string]$RelativePath)
        ConvertFrom-Yaml (Get-Content -LiteralPath (Join-Path $reportsDir $RelativePath) -Raw)
    }

    # The {named} placeholders of a translatable string, as the string resources define them.
    function Get-StringPlaceholders {
        param([string]$Value)
        @([regex]::Matches($Value, '\{([a-z_][a-z0-9_]*)\}') | ForEach-Object { $_.Groups[1].Value })
    }
}

Describe 'The infection section opens with counts, not a mean' {

    # The skip re-asks for Rscript at discovery, where Pester evaluates -Skip;
    # a BeforeAll variable is still unset at that moment, as in
    # ReportInterpolationHygiene.Tests.ps1.
    Context 'the dataset resources carry the counts' -Skip:(-not $env:CI -and -not (Get-Command Rscript -ErrorAction SilentlyContinue)) {

        It 'Rscript is present on CI because the behavioural half needs it' {
            $rscript | Should -Not -BeNullOrEmpty -Because 'the behavioural half of this gate needs Rscript'
        }

        It 'formats the patients with at least one severe infection and drops the mean' {
            $out = Invoke-RSnippet -Guard @('format_dataset_resources') -Body @'
counts <- list(n_departments = 7L, n_patients = 100L, n_enrollments = 120L,
               n_patient_days = 400L, n_severe_infections = 30L,
               n_patients_with_severe_infection = 25L)
sR <- list(headerList = list(allBirthweights = "all", allGestationalAges = "all"),
             not_available = "n/a",
             unit_separator = " ",
             digit_group_separator = " ", decimal_mark = ".",
             date_format = "{day} {month} {year}", first_day_of_month = "1",
             months = list(january = "January", february = "February",
                           march = "March", april = "April", may = "May",
                           june = "June", july = "July", august = "August",
                           september = "September", october = "October",
                           november = "November", december = "December"))
out <- format_dataset_resources(list(), counts, sR)
without <- format_dataset_resources(
  list(), counts[names(counts) != "n_patients_with_severe_infection"], sR)
ok <- identical(out$numberOfPatientsWithSevereInfection, "25") &&
      is.null(out$averageSevereInfectionsPerPatient) &&
      is.null(without$numberOfPatientsWithSevereInfection)
cat(if (ok) "PASS" else "FAIL", "\n")
'@
            $out | Should -MatchExactly '\bPASS\b' -Because 'the opening gives counts, the mean of infections per patient has no time base, and a dataset without the slot leaves the field out'
        }

        It 'the setups take the decimal mark from gt through table_decimal_mark' -Skip:(-not $env:CI -and -not $hasGt) {
            # The mark is read once, where the report's gt locale is already at
            # hand, through the formatter that prints the tables, and prose and
            # tables both take it: French, Turkish,
            # Afrikaans, and Ukrainian print the comma gt knows, Spanish
            # (Mexico) prints the dot Spain does not, and English and Nepali
            # print the dot. Nepali and English are in the list because the
            # metadata job installs gt and the gate runs there on every push.
            $body = @'
langs <- c("af", "de", "el", "es", "et", "fr", "it", "lt", "nl", "sv", "tr", "uk", "ne", "en")
expected <- c("af" = ",", "de" = ",", "el" = ",", "es" = ",", "et" = ",",
              "fr" = ",", "it" = ",", "lt" = ",", "nl" = ",", "sv" = ",",
              "tr" = ",", "uk" = ",", "ne" = ".", "en" = ".")
gtmark <- function(locale) substr(gt::vec_fmt_number(0.5, decimals = 1, locale = locale), 2, 2)
got <- vapply(langs, \(l) table_decimal_mark(l), character(1))
mx <- table_decimal_mark("es-MX")
unknown <- tryCatch({ table_decimal_mark("xx"); "printed anyway" },
                    error = function(e) if (grepl("xx", conditionMessage(e))) "refused" else conditionMessage(e))
ok <- all(got == expected[langs]) &&
      all(got == vapply(langs, gtmark, character(1))) &&
      mx == gtmark("es-MX") && mx == "." && identical(unknown, "refused")
cat(if (ok) "PASS" else paste("FAIL:", paste(langs, got, collapse = " "), "es-MX:", mx, "xx:", unknown), "\n")
'@
            $out = Invoke-RSnippet -Guard @('table_decimal_mark') -Body $body
            $out | Should -MatchExactly '\bPASS\b' -Because 'the prose decimal mark is the one gt prints for the report locale, every language and territory alike, and an unknown locale is refused'
        }

        It 'the reader stays silent and the mark is read where the locale is set' {
            # get_string_resources serves all five reports and the tests of the
            # string resources, including jobs that install R without gt; a
            # warning there lands ahead of the text those tests compare. Both
            # setups load gt before calling the reader, so the mark is read
            # once instead, for the locale of the report's language, and the
            # render stops where gt is absent or does not know that locale.
            # The tables take the mark from there, and gt gets no locale,
            # whose own marks would stand in the tables' place.
            $helpersText = Get-ReportSource 'common/helpers.R'
            $helpersText | Should -Not -Match 'sR\$decimal_mark <-' -Because 'the reader builds no mark, so it warns no caller whose gt is absent'
            $helpersText | Should -Not -Match 'fixed list of five languages' -Because 'no fallback list belongs in the reader: a mark it guessed could contradict the tables'
            $helpersText | Should -Match 'table_decimal_mark <- function' -Because 'one function takes the gt locale and returns the mark'
            $helpersText | Should -Match 'table_decimal_mark[\s\S]{0,1200}?requireNamespace\("gt"' -Because 'the function names gt as absent when it refuses'
            $helpersText | Should -Match 'table_decimal_mark[\s\S]{0,1200}?rlang::abort\(' -Because 'absence or an unknown locale stops the render where no fallback would quietly print the wrong mark'
            foreach ($file in 'Reference-Report/_setup.qmd', 'Partner-Report/_setup.qmd') {
                $setup = Get-ReportSource $file
                $setup | Should -Match 'sR <- get_string_resources\(localeObj\)[\s\S]{0,500}?sR\$decimal_mark <- table_decimal_mark\(locale_gt\)' -Because "$file reads the mark once, for the locale of its language"
                $setup | Should -Not -Match 'options\([^\r\n]*gt\.locale' -Because "$file hands gt no locale"
            }
        }

        It 'the mean surveillance time per admission prints at the mark the shares use' {
            # The list gives the mean beside the shares, which the resources
            # format at the locale's mark; format() alone follows options(OutDec),
            # so a German list printed "10.0 days" beside "100,0 %".
            $out = Invoke-RSnippet -Guard @('format_dataset_resources') -Body @'
counts <- list(n_departments = 7L, n_patients = 32L, n_enrollments = 40L,
               n_patient_days = 400L, n_severe_infections = 30L,
               n_surgical_departments = 4L, n_surgical_procedures = 5L,
               n_surgical_patients = 2L)
sR <- list(headerList = list(allBirthweights = "all", allGestationalAges = "all"),
           not_available = "n/a", percent_value = "{value}%",
           digit_group_separator = " ", decimal_mark = ",",
           date_format = "{day} {month} {year}", first_day_of_month = "1",
           months = list(january = "January", february = "February",
                         march = "March", april = "April", may = "May",
                         june = "June", july = "July", august = "August",
                         september = "September", october = "October",
                         november = "November", december = "December"))
out <- format_dataset_resources(list(), counts, sR)
plain <- format_dataset_resources(list(), counts, modifyList(sR, list(decimal_mark = ".")))
ok <- identical(out$meanSurveillanceTime, "10,0") &&
      identical(plain$meanSurveillanceTime, "10.0") &&
      identical(out$numberOfSurgicalProceduresPerPatient, "2,5") &&
      identical(out$proportionOfSurgicalDepartments, "57,1%")
cat(if (ok) "PASS" else paste("FAIL:", out$meanSurveillanceTime, out$numberOfSurgicalProceduresPerPatient, out$proportionOfSurgicalDepartments), "\n")
'@
            $out | Should -MatchExactly '\bPASS\b' -Because 'the decimals the dataset resources format print at the resources'' decimal mark, the dot where the mark is the dot'
        }

        It 'the openings agree with one infection and one agent, and the printability rule names their shapes' {
            # The selection may be handed one number, no number, or a missing
            # value; only the single number one takes the singular, and the
            # shapes without a figure to interpolate never reach the
            # selection: opening_count_printable reads them where the setups
            # gate every opening, and a gated opening stands in its place
            # with the omission note. The setups reach a selection only where
            # the opening prints, which is where the dataset carries a value:
            # this is the shared contract the setups guard by hiding the
            # opening and, for a standing but broken count, by falling back.
            $out = Invoke-RSnippet -Guard @('is_count_one', 'severe_infections_clause',
                                            'infectious_agents_opening',
                                            'opening_count_printable') -Body @'
sR <- list(
  nosocomial_severe_infections_clause = "{count} severe infections were recorded",
  nosocomial_severe_infections_clause_one = "{count} severe infection was recorded",
  infectious_agents_recorded = "{agent_count} infectious agents were recorded in {infection_count} microbiologically confirmed infections, in the primary infection or a secondary bloodstream infection following it.",
  infectious_agents_recorded_infections_one = "{agent_count} infectious agents were recorded in {infection_count} microbiologically confirmed infection, in the primary infection or a secondary bloodstream infection following it.",
  infectious_agents_recorded_infections_one_agents_one = "{agent_count} infectious agent was recorded in {infection_count} microbiologically confirmed infection, in the primary infection or a secondary bloodstream infection following it.",
  infectious_agents_recorded_agents_one = "{agent_count} infectious agent was recorded in {infection_count} microbiologically confirmed infections, in the primary infection or a secondary bloodstream infection following it.")
plain <- c(
  as.character(severe_infections_clause(1, "1", sR)),
  as.character(severe_infections_clause(2, "2", sR)),
  as.character(severe_infections_clause(0, "0", sR)),
  as.character(infectious_agents_opening(3, 1, "3", "1", sR)),
  as.character(infectious_agents_opening(1, 1, "1", "1", sR)),
  as.character(infectious_agents_opening(3, 2, "3", "2", sR)),
  as.character(infectious_agents_opening(1, 2, "1", "2", sR)))
wanted <- c(
  "1 severe infection was recorded",
  "2 severe infections were recorded",
  "0 severe infections were recorded",
  "3 infectious agents were recorded in 1 microbiologically confirmed infection, in the primary infection or a secondary bloodstream infection following it.",
  "1 infectious agent was recorded in 1 microbiologically confirmed infection, in the primary infection or a secondary bloodstream infection following it.",
  "3 infectious agents were recorded in 2 microbiologically confirmed infections, in the primary infection or a secondary bloodstream infection following it.",
  "1 infectious agent was recorded in 2 microbiologically confirmed infections, in the primary infection or a secondary bloodstream infection following it.")
read <- vapply(list(1L, 0, "3", NA, NA_character_, NULL, character(0), c(3L, 2L)),
               opening_count_printable, logical(1))
cat(if (identical(plain, wanted) && identical(unname(read),
        c(TRUE, TRUE, TRUE, FALSE, FALSE, FALSE, FALSE, FALSE))) "PASS"
    else paste("FAIL:", paste(plain, collapse = " / "), "|", paste(read, collapse = ",")), "\n")
'@
            $out | Should -MatchExactly '\bPASS\b' -Because 'the openings agree with the count of one, and the printability rule admits exactly one standing non-missing value, raw or formatted, and refuses the missing, the empty, and the several'
        }

        It 'the older count contract prints its stored counts against the invariant' {
            # The agents-below-infections contradiction belongs to the count
            # contract of neoipcr 0.0.0.9009 and later, which counts an
            # infection with an agent only through the catalogue and so
            # cannot carry fewer agents than the infections they stand in.
            # Older stored datasets counted the infections before that join,
            # and one naming only codes the catalogue lacks stands in the
            # infections alone: their opening prints the counts the dataset
            # holds, while every other check on the counts stands for them as
            # for any dataset. A dataset whose stamp is missing or does not
            # parse counts as older, never newer. The setups' fallback reads
            # the contradiction only under this contract, pinned textually
            # where the contract is carried to the openings.
            $out = Invoke-RSnippet -Guard @('is_count_one', 'interpolate_translation',
                                            'infectious_agents_opening',
                                            'dataset_agents_invariant_holds') -Body @'
sR <- list(
  infectious_agents_recorded = "{agent_count} infectious agents were recorded in {infection_count} microbiologically confirmed infections, in the primary infection or a secondary bloodstream infection following it.",
  infectious_agents_recorded_infections_one = "{agent_count} infectious agents were recorded in {infection_count} microbiologically confirmed infection, in the primary infection or a secondary bloodstream infection following it.",
  infectious_agents_recorded_infections_one_agents_one = "{agent_count} infectious agent was recorded in {infection_count} microbiologically confirmed infection, in the primary infection or a secondary bloodstream infection following it.")
legacy <- as.character(infectious_agents_opening(2, 3, "2", "3", sR))
older_shapes <- identical(dataset_agents_invariant_holds(list()), FALSE) &&
                identical(dataset_agents_invariant_holds(list(neoipcr_version = NA)), FALSE) &&
                identical(dataset_agents_invariant_holds(list(neoipcr_version = "n/a")), FALSE)
newer_stamps <- dataset_agents_invariant_holds(list(neoipcr_version = "0.0.0.9009")) &&
                dataset_agents_invariant_holds(list(neoipcr_version = "0.0.0.9100")) &&
                dataset_agents_invariant_holds(list(neoipcr_version = "1.2.3"))
cat(if (identical(legacy, "2 infectious agents were recorded in 3 microbiologically confirmed infections, in the primary infection or a secondary bloodstream infection following it.") &&
         older_shapes && newer_stamps) "PASS"
    else paste("FAIL:", legacy, older_shapes, newer_stamps), "\n")
'@
            $out | Should -MatchExactly '\bPASS\b' -Because 'the opening prints the counts of any stored dataset, the classification tells the older contract from the newer one, and a missing or unparseable stamp counts as earlier'
        }

        It 'the omission note carries its hint only on a validation finding' {
            # The report never stops on a disagreement its data can produce:
            # the openings fall back to one composed note in four forms —
            # the clause form for the nosocomial opening the static prose
            # closes, the sentence form for the reference comparison holding
            # a whole sentence, the opening form for the infectious-agent
            # opening a lead-in stands before, and the types form for that
            # section's per-infection-type clause block. The clause and
            # sentence forms read the severe-infection pair, the opening and
            # types forms the infectious-agent keys, each closed as its slot
            # needs. The Validation Report hint rides only where the
            # dataset's validation summary records a removed or a warned
            # record — a dataset rendered without a validation pass or
            # stored before the slot existed gets the bare note, and a record
            # exempted from the one rule that names it stays in the dataset,
            # nothing flagged about it.
            $out = Invoke-RSnippet -Guard @('opening_omitted',
                                            'validation_summary_has_findings') -Body @'
sR <- list(
  opening_counts_omitted = "AG",
  severe_infection_counts_omitted = "SV",
  severe_infection_counts_omitted_sentence = "SS",
  infection_type_figures_omitted = "TP",
  opening_counts_validation_hint = "HI")
forms <- c(
  opening_omitted(sR, FALSE, "clause"),
  opening_omitted(sR, TRUE, "clause"),
  opening_omitted(sR, FALSE, "opening"),
  opening_omitted(sR, TRUE, "opening"),
  opening_omitted(sR, FALSE, "sentence"),
  opening_omitted(sR, TRUE, "sentence"),
  opening_omitted(sR, FALSE, "types"),
  opening_omitted(sR, TRUE, "types"))
wanted <- c("SV", "SV. HI", "AG.", "AG. HI.",
            "SS.", "SS. HI.", "TP.", "TP. HI.")
refused <- tryCatch({ opening_omitted(sR, FALSE, "clause "
                                      ); FALSE },
                    error = function(e) TRUE)
sum_row <- function(removed, warned, exempted = 0L) data.frame(
  rule_id = c(7L, NA_integer_), n_removed = removed, n_exempted = exempted,
  n_warned = warned, stringsAsFactors = FALSE)
read <- c(
  validation_summary_has_findings(NULL),
  validation_summary_has_findings(data.frame()),
  validation_summary_has_findings(sum_row(1L, 0L)),
  validation_summary_has_findings(sum_row(0L, 1L)),
  validation_summary_has_findings(sum_row(0L, 0L, 3L)),
  validation_summary_has_findings(sum_row(NA_integer_, 0L)),
  validation_summary_has_findings(data.frame(rule_id = 7L)))
cat(if (identical(forms, wanted) && refused &&
         identical(unname(read), c(FALSE, FALSE, TRUE, TRUE, FALSE, FALSE, FALSE))) "PASS"
    else paste("FAIL:", paste(forms, collapse = " / "), paste(read, collapse = ",")), "\n")
'@
            $out | Should -MatchExactly '\bPASS\b' -Because 'the note composes in its four forms with and without the hint, an unknown form is refused, and the hint condition reads exactly a removed or a warned record — not an exempted one, not a missing count, and not a dataset the pass did not run'
        }

        It 'interpolate_translation refuses a template the layer does not carry' {
            # A mistyped key hands the interpolation NULL, and glue_safe
            # answers it with nothing: the sentence would drop out of the
            # report silently, so the missing template is refused instead.
            $out = Invoke-RSnippet -Guard @('interpolate_translation') -Body @'
sR <- list(real_key = "{count} thing")
refused_null <- tryCatch({ interpolate_translation(NULL, count = "1"); FALSE },
                         error = function(e) grepl("template is missing", conditionMessage(e)))
refused_absent <- tryCatch({ interpolate_translation(sR$definitely_not_a_key, count = "1"); FALSE },
                           error = function(e) grepl("template is missing", conditionMessage(e)))
stood <- identical(as.character(interpolate_translation(sR$real_key, count = "1")), "1 thing")
cat(if (refused_null && refused_absent && stood) "PASS" else "FAIL", "\n")
'@
            $out | Should -MatchExactly '\bPASS\b' -Because 'a missing template fails the render where it would otherwise delete its sentence'
        }
    }

    Context 'no report source reads the mean per patient' {

        It 'no report source references averageSevereInfectionsPerPatient' {
            Find-ReportSourceMatching 'averageSevereInfectionsPerPatient' | Should -BeNullOrEmpty -Because 'the mean per patient leaves with the counts sentence that replaces it'
        }

        It 'both openings add the patients clause only when the dataset has the count' {
            # The Reference Report reaches the patients clause through one
            # wrapper sentence; the Partner Report still prints the two
            # clauses side by side. Pin each file's real composition, so
            # neither shape can silently become the other's. The Reference
            # pattern closes the line at its slot: the wrapper string carries
            # the period, so nothing may stand behind the slot.
            $openingSlot = @{
                'Partner-Report/content/_nosocomial_infections.Rmd' =
                    '`r nosocomial_severe_infections_clause``r nosocomial_patients_clause`\.'
                'Reference-Report/content/_nosocomial_infections.Rmd' =
                    '`r if \(nzchar\(nosocomial_overall_sentence\)\) paste0\(" ", nosocomial_overall_sentence\)`(?=\r?\n)'
            }
            foreach ($file in $openingSlot.Keys | Sort-Object) {
                $text = Get-ReportSource $file
                $text | Should -Match $openingSlot[$file] -Because "$file stands the opening's second sentence as its setup composes it"
            }
            $refSetup = Get-ReportSource 'Reference-Report/_setup.qmd'
            $refSetup | Should -Match 'nosocomial_overall_sentence <- if \(!show_nosocomial_opening \|\|\s*\r?\n\s+identical\(nosocomial_severe_infections_clause, ""\)\) "" else' -Because 'the Reference Report keeps only its first sentence where the opening''s second sentence fell silent'
            $refSetup | Should -Match 'interpolate_translation\(sR\$nosocomial_opening_overall,\s+clauses = paste0\(nosocomial_severe_infections_clause,\s+nosocomial_patients_clause\)\)' -Because 'the wrapper closes the severe and patients clauses as the opening''s second sentence, so the clause still rides only the dataset''s own counts'
            $common = Get-EnglishStringLayer 'common.yaml'
            $common.nosocomial_patients_clause | Should -Match 'had at least one' -Because 'the clause names what the slot counts'
            (Get-StringPlaceholders $common.nosocomial_patients_clause) |
                Sort-Object | Should -Be @('infected_count', 'patient_count') -Because 'the clause gives the patients and their denominator'
            # The marker beside each clause guard, not merely somewhere in the
            # file: an older marker for another read must not stand in for the
            # one this path needs. The Partner Report reads the clause twice,
            # at its own guard and at the reference comparison, so it needs
            # two marker-bound reads.
            $markerBound = @{ 'Reference-Report/_setup.qmd' = 1; 'Partner-Report/_setup.qmd' = 2 }
            foreach ($file in $markerBound.Keys | Sort-Object) {
                $text = Get-ReportSource $file
                $text | Should -Match 'n_patients_with_severe_infection' -Because "$file reads the slot"
                Measure-MarkerBoundClauseReads $text |
                    Should -Be $markerBound[$file] -Because "$file marks the stored-dataset path of every clause guard, at the guard"
            }
        }

        It 'each clause guard depends on its own marker' {
            # Deleting the marker at either guard must take the file below its
            # count of marker-bound reads: the remaining markers stand too far
            # away or behind another interpolation, so none can stand in for
            # the deleted one.
            $cases = @(
                @{ File = 'Partner-Report/_setup.qmd'; Need = 2
                   Guards = @('nosocomial_patients_clause <-', 'nosocomial_reference_comparison <-') }
                @{ File = 'Reference-Report/_setup.qmd'; Need = 1
                   Guards = @('nosocomial_patients_clause <-') }
            )
            foreach ($case in $cases) {
                $text = Get-ReportSource $case.File
                foreach ($guard in $case.Guards) {
                    $guardAt = $text.IndexOf($guard, [StringComparison]::Ordinal)
                    $guardAt | Should -BeGreaterThan 0 -Because "$($case.File) defines $guard"
                    $markerToken = 'NEOIPC-PERMANENT(dataset-format)'
                    $markerAt = $text.LastIndexOf($markerToken, $guardAt, [StringComparison]::Ordinal)
                    $markerAt | Should -BeGreaterThan 0 -Because "$guard stands under a dataset-format marker in $($case.File)"
                    $stripped = $text.Substring(0, $markerAt) +
                        (' ' * $markerToken.Length) +
                        $text.Substring($markerAt + $markerToken.Length)
                    (Measure-MarkerBoundClauseReads $stripped) |
                        Should -BeLessThan $case.Need -Because "deleting the marker at $guard in $($case.File) leaves a clause read no marker governs"
                }
            }
        }

        It 'the reference comparison stands without the patients count' {
            $text = Get-ReportSource 'Partner-Report/_setup.qmd'
            # The reference infection figure and the patients clause stand on
            # their own guards: a stored reference dataset without the slot
            # still has the figure, and only the clause leaves.
            $text | Should -Match 'reference_comparison_printable <-\s*\r?\n\s*opening_count_printable\(ref_counts\$n_severe_infections\)' -Because 'the reference sentence prints its infection count alone, and that count alone decides whether the comparison stands'
            # Between the guard and the bare sentence stand the two verdicts
            # this match names, the refusal of the table and the withheld
            # verdict of the reference's own index, each reached within a
            # short window — and nothing more: the rule is the note's own
            # text, the bare opening_omitted sentence, which the match names.
            $text | Should -Match 'if \(!reference_comparison_printable\)[\s\S]{0,260}?nosocomial_reference_not_comparable[\s\S]{0,420}?nosocomial_reference_infections_withheld[\s\S]{0,90}?paste0\(" ", opening_omitted\(sR, FALSE, "sentence"\)\)' -Because 'the comparison note stands bare: a partner can build a Validation Report over their own departments only, so no validation finding ever rides the hint onto the comparison'
            $text | Should -Match 'show_nosocomial_opening &&\s*\r?\n\s*!is\.null\(ref_counts\)' -Because 'the sentence is written only where the nosocomial opening block prints'
            $text | Should -Match 'length\(ref_counts\$n_severe_infections\) > 0L' -Because 'the reference sentence guards only the infection count'
            $text | Should -Match 'length\(ref_counts\$n_patients_with_severe_infection\) == 0L' -Because 'the patients clause alone leaves where the reference dataset lacks the slot'
            $sR = Get-EnglishStringLayer 'Partner-Report/content/_sR.yaml'
            $sR.nosocomial_reference_infections | Should -Not -Match 'patient' -Because 'the reference sentence itself carries no patient figure'
            (Get-StringPlaceholders $sR.nosocomial_reference_infections) |
                Sort-Object | Should -Be @('infection_count') -Because 'the reference sentence gives only the infection count'
            $common = Get-EnglishStringLayer 'common.yaml'
            $common.nosocomial_patients_clause | Should -Match 'had at least one' -Because 'the shared clause the comparison reuses names the patients'
        }

        It 'the count-dependent clauses carry their singular forms' {
            $common = Get-EnglishStringLayer 'common.yaml'
            $common.nosocomial_patients_clause_one | Should -Match '\bpatient had\b' -Because 'one patient reads "1 of 1 patient"'
            $clauseBlock = $common.'agent-type-clauses'
            foreach ($base in 'bsi', 'hap', 'ssi', 'ssi_alone') {
                $clauseBlock.$base | Should -Not -BeNullOrEmpty
            }
            foreach ($key in 'bsi_total_one', 'hap_tested_one',
                              'hap_not_tested', 'hap_total_one_not_tested',
                              'ssi_tested_one', 'ssi_not_tested',
                              'ssi_total_one_not_tested', 'ssi_alone_tested_one',
                              'ssi_alone_not_tested',
                              'ssi_alone_total_one_not_tested') {
                $clauseBlock.$key | Should -Not -BeNullOrEmpty -Because "common.yaml carries the singular or untested form $key"
            }
            $sR = Get-EnglishStringLayer 'Partner-Report/content/_sR.yaml'
            $sR.nosocomial_reference_infections_one | Should -Match 'severe infection was recorded'
        }

        It 'no clause stands for counts that cannot occur' {
            # A total of one infection is tested none or one times, never more,
            # so a bare _total_one form of the clause family that gives a share
            # among the tested would need more tested infections than
            # infections.
            $clauseBlock = (Get-EnglishStringLayer 'common.yaml').'agent-type-clauses'
            $helpersText = Get-ReportSource 'common/helpers.R'
            foreach ($key in 'hap_total_one', 'ssi_total_one', 'ssi_alone_total_one') {
                $clauseBlock.$key | Should -BeNullOrEmpty -Because "common.yaml carries no ${key}: one infection is tested none or one times"
                $helpersText | Should -Not -Match ('agent-type-clauses`\$' + $key + '(?!_)') -Because "helpers.R selects no $key clause"
            }
        }

        It 'the pneumonia forms tested once end at the share' {
            # With one tested infection, "of them" has no plural antecedent;
            # the SSI forms end at the share and the pneumonia forms follow.
            $clauseBlock = (Get-EnglishStringLayer 'common.yaml').'agent-type-clauses'
            foreach ($key in 'hap_tested_one', 'hap_total_one_tested_one') {
                # An absent key would let the ending assertion pass on $null:
                # the form must be there before its ending can be right.
                $clauseBlock.$key | Should -Not -BeNullOrEmpty -Because "common.yaml carries $key for one tested pneumonia"
                $clauseBlock.$key | Should -Not -Match ' of them$' -Because 'one tested pneumonia leaves no plural for "of them" to point back at'
            }
        }
    }

    Context 'the openings agree with a count of one' {

        It 'both setups select the singular severe-infections clause at one infection' {
            # The selection lives in reports/common/helpers.R, where both
            # setups reach it: the assertion reads the helpers for the form
            # and the setups for the raw count handed to it.
            Get-ReportSource 'common/helpers.R' |
                Should -Match 'sR\$nosocomial_severe_infections_clause_one' -Because 'the shared selection reads the singular form at one infection'
            foreach ($file in 'Reference-Report/_setup.qmd', 'Partner-Report/_setup.qmd') {
                $text = Get-ReportSource $file
                $text | Should -Match 'severe_infections_clause\([\s\S]{0,60}n_severe_infections' -Because "$file feeds its raw severe-infection count to the shared selection"
            }
            $common = Get-EnglishStringLayer 'common.yaml'
            $common.nosocomial_severe_infections_clause |
                Should -Match '\{count\} severe infections were recorded' -Because 'the plural form agrees with two or more infections and with none'
            $common.nosocomial_severe_infections_clause_one |
                Should -Match '\{count\} severe infection was recorded' -Because 'the singular form agrees with one infection'
        }

        It 'the raw counts pick their singular forms through one guard' {
            # A missing count compared to 1 is NA, and NA aborts the render
            # at the if. Every raw-count singular test of the setups goes
            # through is_count_one, which reads a missing value as not-one.
            Get-ReportSource 'common/helpers.R' |
                Should -Match 'is_count_one <- function\(x\) length\(x\) == 1L && !is\.na\(x\) && x == 1' -Because 'the one guard treats length, missingness, and value in the right order'
            foreach ($file in 'Reference-Report/_setup.qmd', 'Partner-Report/_setup.qmd') {
                Get-ReportSource $file |
                    Should -Not -Match '\$n_\w+\)? == 1(?![\dL])' -Because "$file leaves no raw-count comparison to 1 outside is_count_one"
            }
        }

        It 'the infectious-agent openings select their forms by both counts' {
            # The selection gives every combination of the two counts its own
            # agreement: four forms, no missing combination. The selection
            # lives in the shared helpers; each setup hands it both raw counts.
            $helpers = Get-ReportSource 'common/helpers.R'
            $helpers | Should -Match 'sR\$infectious_agents_recorded_infections_one_agents_one' -Because 'the shared selection gives the all-singular opening at one agent in one infection'
            $helpers | Should -Match 'sR\$infectious_agents_recorded_infections_one(?!_agents_one)' -Because 'the shared selection gives the singular opening at one infection with more agents'
            $helpers | Should -Match '(?s)is_count_one\(agents\)\s*\)\s*\{[^}]*sR\$infectious_agents_recorded_agents_one' -Because 'the shared selection gives the agent-singular opening at one agent in several infections'
            foreach ($file in 'Reference-Report/_setup.qmd', 'Partner-Report/_setup.qmd') {
                $text = Get-ReportSource $file
                $text | Should -Match 'infectious_agents_opening\([\s\S]{0,120}n_infectious_agents,[\s\S]{0,60}n_infections_with_agent' -Because "$file hands the shared selection both raw counts"
            }
            $common = Get-EnglishStringLayer 'common.yaml'
            $common.infectious_agents_recorded |
                Should -Match '\{agent_count\} infectious agents were recorded in \{infection_count\} microbiologically confirmed infections' -Because 'the plural form agrees with two or more of both counts'
            $common.infectious_agents_recorded_infections_one |
                Should -Match '\{agent_count\} infectious agents were recorded in \{infection_count\} microbiologically confirmed infection(?!s)' -Because 'the form agrees with one confirmed infection and its several agents'
            $common.infectious_agents_recorded_infections_one_agents_one |
                Should -Match '\{agent_count\} infectious agent was recorded in \{infection_count\} microbiologically confirmed infection(?!s)' -Because 'the form agrees with one agent in one confirmed infection'
            $common.infectious_agents_recorded_agents_one |
                Should -Match '\{agent_count\} infectious agent was recorded in \{infection_count\} microbiologically confirmed infections' -Because 'the form agrees with one agent in several confirmed infections'
        }

        It 'both setups carry the stored count contract to the opening' {
            # The contract's test reads the dataset's own stamp: each setup
            # classifies the metadata its counts were calculated with and
            # applies it at the infectious opening's fallback, where the
            # agents-below-infections comparison carries force. The shared
            # selection takes no verdict from a caller at all: the check
            # stands in the setups, so no call can silently acquire it.
            $helpersText = Get-ReportSource 'common/helpers.R'
            $helpersText | Should -Match 'dataset_agents_invariant_holds <- function\(' -Because 'the classification of the stored stamp lives in the shared helpers, where both setups reach it'
            $helpersText | Should -Not -Match 'agents_invariant_holds\s*=' -Because 'the shared selection reads no stored-contract verdict, so no call can quietly take an unconditional check of its own'
            foreach ($file in 'Reference-Report/_setup.qmd', 'Partner-Report/_setup.qmd') {
                $text = Get-ReportSource $file
                if ($file -like 'Reference*') {
                    $text | Should -Match 'dataset_agents_invariant_holds\(\s*reference_data\$metadata\s*\)' -Because "$file classifies the very metadata the dataset was stored with"
                } else {
                    $text | Should -Match 'dataset_agents_invariant_holds\(\s*benchmark_data\$metadata\$own\s*\)' -Because "$file classifies the metadata of the dataset whose counts the opening prints"
                }
                $text | Should -Match '!\(agents_invariant_holds &&\s*\w+\$n_infectious_agents <\s*\w+\$n_infections_with_agent\)' -Because "$file applies the contract it read from the dataset to the opening's own comparison, in the fallback, never a hard-coded verdict"
            }
        }

        It 'each opening prints its figures only where the dataset allows them' {
            # A stored dataset predating the agents columns keeps rendering
            # with the infectious-agent opening hidden, as the markers marked
            # NEOIPC-PERMANENT(dataset-format) promise; where the opening is
            # shown, a standing count that is not one number, or a pair of
            # counts the dataset's own contract says cannot differ yet do,
            # falls the opening back to the composed omission note with its
            # hint. Each opening therefore stands under two flags, computed
            # before the selectors: a visibility flag, printed where the
            # visibility params ask for the opening and the dataset carries
            # its counts, gating the content block and every read behind it,
            # and a printability flag, gating the selector call and the note
            # that takes the figures' place.
            foreach ($setup in 'Partner-Report/_setup.qmd', 'Reference-Report/_setup.qmd') {
                $text = Get-ReportSource $setup
                # The Partner Report flags on the department's own summary;
                # the Reference Report has one dataset and one bare
                # flag. Pin each file's real spelling so a rename to the other
                # file's flag cannot slip past a shared optional group.
                if ($setup -like 'Partner*') {
                    $flagName = 'opening_flags_records_own'
                } else {
                    $flagName = 'opening_flags_records'
                }
                $text | Should -Match 'show_nosocomial_opening <- params\$includeIntroductionTexts &&' -Because "$setup computes the nosocomial opening's flag from the introduction-texts param before selecting its clause"
                $text | Should -Match 'show_infectious_opening <- params\$includeIntroductionTexts &&' -Because "$setup computes the infectious-agent opening's flag from the introduction-texts param before selecting its opening"
                $text | Should -Match 'show_nosocomial_opening <- params\$includeIntroductionTexts &&\s*\n\s+show_section_nosocomial' -Because "$setup hides the nosocomial opening together with its section"
                $text | Should -Match 'show_infectious_opening <- params\$includeIntroductionTexts &&\s*\n\s+show_section_infectious' -Because "$setup hides the infectious-agent opening together with its section"
                if ($setup -like 'Reference*') {
                    # Without the guard a NULL table errors at the read, where
                    # no flag can hide it: the reference must read an absent
                    # agent table as NULL before the flags run.
                    $text | Should -Match 'is\.null\(reference_data\$infectious_agent_detection_rate_per_agent_table\)' -Because "$setup guards the agent-table read against a stored dataset that lacks the table"
                    $text | Should -Match 'is\.null\(reference_data\$infectious_agent_detection_rate_per_inf_type_table\)' -Because "$setup guards the infections-with-an-agent read the same way"
                }
                # The visibility flag tests a value the dataset carries, not a
                # NULL: a filter that matches no row pulls a length-zero
                # vector, which the printability rule refuses — one standing
                # value it is not — so a length-zero pull routes to the
                # omission note; the >= 1L test hides the opening at absence
                # instead, before any fallback.
                $text | Should -Match 'length\(\w+\$n_severe_infections\) >= 1L' -Because "$setup reads an absent severe-infection count as no value, including the length-zero pull of a table without the row"
                $text | Should -Match 'length\(\w+\$n_infectious_agents\) >= 1L' -Because "$setup reads an absent agent count as no value, including the length-zero pull of a table without the row"
                $text | Should -Match 'length\(\w+\$n_infections_with_agent\) >= 1L' -Because "$setup reads an absent infections-with-an-agent count as no value, including the length-zero pull of a table without the row"
                $text | Should -Match 'if \(!show_nosocomial_opening\) "" else\s*\r?\n\s+if \(nosocomial_opening_printable\)\s*\r?\n\s+severe_infections_clause\(' -Because "$setup runs the severe-infections selector only in the shown branch under its printability flag"
                # The Reference Report's setup also writes the opening's lead-in
                # and the sentence on withheld counts between the two; no
                # further assignment may stand there.
                $text | Should -Match 'if \(!show_infectious_opening\) "" else\s[^<]*\bif \(infectious_opening_printable\)\s*\r?\n\s+infectious_agents_opening\(' -Because "$setup runs the infectious-agent selector only in the shown branch under its printability flag"
                if ($setup -like 'Reference*') {
                    # The withheld edition is told apart from the unprintable
                    # one by the index: where the edition withholds the severe
                    # row with the overview's counts, the opening names the
                    # patients it still counts, singular at one patient, and
                    # keeps only its first sentence when the patients' counts
                    # go too; only the state that is neither puts the note in
                    # the severe opening's place.
                    $text | Should -Match 'nosocomial_severe_withheld <- withheld_is_withheld\(\s*reference_data, "incidence_density_rate_table", part = "n",\s*keys = c\(inf = "si"\)\)' -Because "$setup reads the withheld verdict for the severe row from the index, not from the blanked figure"
                    $text | Should -Match 'if \(nosocomial_severe_withheld\)' -Because "$setup answers a withheld edition apart from an unprintable standing count"
                    $text | Should -Match 'if \(opening_count_printable\(ref_counts\$n_patients\)\)' -Because "$setup prints the withheld sentence's patient count only where the dataset gives it as one number"
                    $text | Should -Match 'if \(is_count_one\(ref_counts\$n_patients\)\)\s*\r?\n\s+sR\$nosocomial_severe_infections_withheld_clause_one' -Because "$setup takes the one-patient form of the withheld sentence at one patient"
                    $text | Should -Match 'patient_count = dR\$numberOfPatients\) else ""' -Because "$setup keeps the opening at its first sentence where the patients' counts are withheld with the severe row"
                    $text | Should -Match ('else opening_omitted\(sR, ' + $flagName + ', "clause"\)') -Because "$setup puts the clause-form note in the severe opening's place where its standing counts cannot be printed and none are withheld"
                } else {
                    $text | Should -Match ('else\s*\r?\n\s+opening_omitted\(sR, ' + $flagName + ', "clause"\)') -Because "$setup puts the clause-form note in the severe opening's place where its standing counts cannot be printed"
                }
                $text | Should -Match ('else\s*\r?\n\s+opening_omitted\(sR, ' + $flagName + ', "opening"\)') -Because "$setup puts the opening-form note, the lower-case clause the code closes, in the infectious-agent opening's place: the opening's lead-in stands before it, so a capital sentence would read wrong after the comma"
                $text | Should -Match 'infectious_opening_clauses <- if \(!show_infectious_opening \|\|\s+!infectious_opening_printable\) "" else' -Because "$setup prints the per-type clause block only where the opening itself prints: a note already standing in the opening's place says the figures are missing, and the block would only repeat it"
                $text | Should -Match ('else\s*\r?\n\s+opening_omitted\(sR, ' + $flagName + ', "types"\)') -Because "$setup puts the per-type figures' own sentence in the clause block's place where an opening that prints loses its type counts"
                $flag = [regex]::Match($text, '(?m)^show_section_infectious +<-')
                $selectorIndex = $text.IndexOf('severe_infections_clause(')
                $flag.Success | Should -BeTrue -Because "$setup defines the section flag the opening flags read"
                $selectorIndex | Should -BeGreaterOr 0 -Because "$setup carries the severe-infections selector call"
                $flag.Index | Should -BeLessThan $selectorIndex -Because "$setup computes the section flags before the selectors that read them"
            }
            foreach ($content in 'Partner-Report/_content.qmd', 'Reference-Report/_content.qmd') {
                $text = Get-ReportSource $content
                $text | Should -Match '\.show\(show_nosocomial_opening\)' -Because "$content prints the nosocomial opening under its flag"
                $text | Should -Match '\.show\(show_infectious_opening\)' -Because "$content prints the infectious-agent opening under its flag"
            }
        }

        It 'the guarded reference reads hand the flag a value, a zero-row absence, or NULL' -Skip:(-not $env:CI -and -not (Get-Command Rscript -ErrorAction SilentlyContinue)) {
            # This mirrors the guarded reads the Reference setup commits, to
            # pin the semantics they rest on: dplyr::filter errors on a NULL
            # table, where no flag can hide the read, a filter that matches
            # no row pulls a length-zero vector, and the guard turns the
            # absent table into NULL — so the length(...) >= 1L flag hides
            # the opening in both absence shapes and shows it only for a
            # carried value.
            # dplyr must be present for the reads to run; the snippet refuses
            # without it rather than dying in the middle.
            $out = Invoke-RSnippet -Body @'
stopifnot(requireNamespace("dplyr", quietly = TRUE))
read_counts <- function(reference_data) list(
  n_infectious_agents = if (is.null(reference_data$infectious_agent_detection_rate_per_agent_table))
    NULL else reference_data$infectious_agent_detection_rate_per_agent_table |>
      dplyr::filter(group == "Total") |> dplyr::pull("n"),
  n_infections_with_agent = if (is.null(reference_data$infectious_agent_detection_rate_per_inf_type_table))
    NULL else reference_data$infectious_agent_detection_rate_per_inf_type_table |>
      dplyr::filter(inf == "all") |> dplyr::pull("n"))
present <- read_counts(list(
  infectious_agent_detection_rate_per_agent_table = data.frame(group = "Total", n = 7L),
  infectious_agent_detection_rate_per_inf_type_table = data.frame(inf = "all", n = 5L)))
gone <- read_counts(list())
norow <- read_counts(list(
  infectious_agent_detection_rate_per_agent_table = data.frame(group = "agent", n = 1L),
  infectious_agent_detection_rate_per_inf_type_table = data.frame(inf = "bsi", n = 1L)))
shown <- function(c) length(c$n_infectious_agents) >= 1L && length(c$n_infections_with_agent) >= 1L
unguarded <- tryCatch({
  dplyr::filter(NULL, group == "Total"); "no error"
}, error = function(e) "errors")
cat(if (shown(present) && !shown(gone) && !shown(norow) &&
         identical(present$n_infectious_agents, 7L) &&
         is.null(gone$n_infectious_agents) &&
         length(norow$n_infections_with_agent) == 0L &&
         unguarded == "errors") "PASS" else "FAIL", "\n")
'@
            $out | Should -MatchExactly '\bPASS\b' -Because 'a carried count shows the opening, an absent table or a table without the row hides it, and only the guard stands between a NULL table and an aborted render'
        }

        It 'both openings print the selected clauses' {
            $openingSlot = @{
                'Partner-Report/content/_nosocomial_infections.Rmd' =
                    '`r nosocomial_severe_infections_clause``r nosocomial_patients_clause`\.'
                'Reference-Report/content/_nosocomial_infections.Rmd' =
                    '`r if \(nzchar\(nosocomial_overall_sentence\)\) paste0\(" ", nosocomial_overall_sentence\)`(?=\r?\n)'
            }
            foreach ($file in $openingSlot.Keys | Sort-Object) {
                $text = Get-ReportSource $file
                $text | Should -Match $openingSlot[$file] -Because "$file prints the count-agreeing opening as its setup composes it"
            }
            foreach ($file in 'Reference-Report/content/_infectious_agents.Rmd',
                              'Partner-Report/content/_infectious-agents.Rmd') {
                $text = Get-ReportSource $file
                $text | Should -Match '`r infectious_agents_recorded` `r dR(\$own)?\$agentTypeClauses`' -Because "$file prints the count-agreeing infectious-agent opening and its per-type clauses as one pair of slots"
                $text | Should -Not -Match 'primary infection or a secondary' -Because "$file carries no static tail for the opening: the note must be able to replace the whole sentence, so its closing prose belongs to the translatable keys"
            }
            $common = Get-EnglishStringLayer 'common.yaml'
            foreach ($key in 'infectious_agents_recorded',
                             'infectious_agents_recorded_infections_one',
                             'infectious_agents_recorded_infections_one_agents_one',
                             'infectious_agents_recorded_agents_one') {
                $common.$key |
                    Should -Match ', in the primary infection or a secondary bloodstream infection following it\.$' -Because "$key closes its own sentence: the fallback replaces the whole sentence, so no static tail may stand behind the slot"
            }
            foreach ($key in 'opening_counts_omitted',
                             'severe_infection_counts_omitted',
                             'severe_infection_counts_omitted_sentence',
                             'opening_counts_validation_hint',
                             'infection_type_figures_omitted') {
                # A $null from a deleted key matches nothing, so absence must
                # fail here: the R tests compose their expectations from the
                # same keys and would stay green while a render printed a
                # bare period.
                $common.$key |
                    Should -Not -BeNullOrEmpty -Because "common.yaml carries $key, which the composition reads"
            }
            $common.opening_counts_omitted |
                Should -BeExactly 'no figures can be given, because the dataset''s counts of infectious agents are incomplete or inconsistent' -Because 'the infectious-agent opening keeps the decided lower-case wording, so it reads right after the lead-in comma'
            $common.opening_counts_omitted |
                Should -Not -Match '\.$' -Because 'the opening-form note is closed by the code, which also joins the hint with its own full stop'
            $common.severe_infection_counts_omitted |
                Should -BeExactly 'no figures can be given, because the dataset''s counts of severe infections are incomplete or inconsistent' -Because 'the nosocomial opening names the figures its own sentence withholds'
            $common.severe_infection_counts_omitted |
                Should -Not -Match '\.$' -Because 'the clause-form note ends open, the opening''s own lead sentence closes it'
            $common.severe_infection_counts_omitted_sentence |
                Should -BeExactly 'No figures can be given for the reference data, because its counts of severe infections are incomplete or inconsistent' -Because 'the reference comparison holds a whole sentence, names the reference data it withholds figures for, and opens it in the capital form'
            $common.severe_infection_counts_omitted_sentence |
                Should -Not -Match '\.$' -Because 'the sentence-form note is closed by the code, which also joins the hint with its own full stop'
            $common.opening_counts_validation_hint |
                Should -BeExactly 'A Validation Report names the records behind the flagged data and how to correct them; correcting what it reports restores these figures' -Because 'the hint is the translator-facing pointer to the Validation Report, descriptive because the reports rule forbids the imperative in Partner Report strings, and its decided wording stands pinned like the note wordings'
            $common.opening_counts_validation_hint |
                Should -Not -Match '\.$' -Because 'the hint carries no closing full stop, which the composition adds with the sentence'
            $common.infection_type_figures_omitted |
                Should -BeExactly 'The figures by infection type cannot be given, because the dataset''s counts of infectious agents are incomplete or inconsistent' -Because 'the clause block says with its own decided sentence which figures are missing'
            $common.infection_type_figures_omitted |
                Should -Not -Match '\.$' -Because 'the block-form note is closed by the code, which also joins the hint with its own full stop'
            Get-ReportSource 'common.yaml' |
                Should -Not -Match 'opening_counts_omitted_sentence' -Because 'no reader selects a capital infectious-agent note: the comparison fills its whole-sentence slot from the severe pair, and a key no reader names would teach translators a form the reports never print'
        }
    }

    Context 'the Reference exposed-patients table fits the text width' {

        It 'the visible column widths total the whole text width' {
            # gt reads pct() as a fraction of the line width, so widths that
            # total over 100 % push the table past the text area of the PDF.
            # The visible columns are the stub and, on each side of the two
            # spanners, the count, the pooled share, and the three quartiles.
            $text = Get-ReportSource 'Reference-Report/tables/_tbl-patients-exposed.qmd'
            $block = [regex]::Match($text, '(?s)cols_width\(.*?\) \|>').Value
            $block | Should -Not -BeNullOrEmpty -Because 'the table sizes its columns'
            [decimal[]]$widths = [regex]::Matches($block, 'pct\(([\d.]+)\)') | ForEach-Object { [decimal]::Parse($_.Groups[1].Value, [cultureinfo]::InvariantCulture) }
            $widths.Count | Should -Be 11 -Because 'the stub and the two sides of five columns each have a width'
            [System.Linq.Enumerable]::Sum($widths) | Should -Be 100 -Because 'they fill exactly the 100 % of the text width'
        }
    }

    Context 'the Partner exposed-patients table fits the text width' {

        It 'every width block of the Partner table totals the whole text width' {
            # The Partner table sizes its columns in three blocks: beside a
            # reference with the quartiles' intervals, beside one without
            # them, and without a reference. Each block must fill the
            # whole width on its own: gt reads pct() against the text area
            # and sums no column widths, so a block under 100 % prints an
            # under-filled table and gt never says so.
            $text = Get-ReportSource 'Partner-Report/tables/_tbl-patients-exposed.qmd'
            $blocks = @([regex]::Matches($text, '(?s)cols_width\((.*?)\)\r?\n'))
            $blocks.Count | Should -Be 3 -Because 'the table sizes its columns once for each of the three'
            # A figure that prints its interval beside one that does not
            # has 3 more, and the other 3 less.
            $text | Should -Match ([regex]::Escape('more <- 3 * (include_rate_ci - include_pooled_ci)'))
            foreach ($block in $blocks) {
                $widths = [regex]::Matches($block.Groups[1].Value, 'pct\(([\d.]+)(?: ([+-]) more)?\)')
                $widths.Count | Should -Be ([regex]::Matches($block.Groups[1].Value, 'pct\(').Count) -Because 'the sum has every width'
                foreach ($more in -3, 0, 3) {
                    $sum = [decimal]0
                    foreach ($pct in $widths) {
                        $sum += [decimal]::Parse($pct.Groups[1].Value, [cultureinfo]::InvariantCulture)
                        if ($pct.Groups[2].Success) { $sum += $pct.Groups[2].Value -eq '+' ? $more : -$more }
                    }
                    $sum | Should -Be 100 -Because 'each width block fills exactly the 100 % of the text width'
                }
            }
        }
    }

    Context 'the catalogues carry the strings the reports read' {

        It 'the po4a key lists name the opening-count, infectious-agent, and reference-comparison keys and leave out the two that no report reads' {
            # po4a's yaml module extracts only the keys the keys= list names,
            # so a string the list misses never reaches the template, Weblate,
            # or the translated layers.
            $cfg = Get-Content -LiteralPath (Join-Path $repoRoot 'po' 'reports.po4a.cfg') -Raw
            $commonLine = @($cfg -split "`n" |
                Where-Object { $_ -match '^\[type: yaml\] reports/common\.yaml ' })
            $partnerLine = @($cfg -split "`n" |
                Where-Object { $_ -match '^\[type: yaml\] reports/Partner-Report/content/_sR\.yaml ' })
            $commonLine.Count | Should -Be 1
            $partnerLine.Count | Should -Be 1
            foreach ($key in 'agent-type-clauses', 'nosocomial_patients_clause',
                             'nosocomial_patients_clause_one',
                             'nosocomial_severe_infections_clause',
                             'nosocomial_severe_infections_clause_one',
                             'infectious_agents_recorded',
                             'infectious_agents_recorded_infections_one',
                             'infectious_agents_recorded_infections_one_agents_one',
                             'infectious_agents_recorded_agents_one',
                             'opening_counts_omitted',
                             'severe_infection_counts_omitted',
                             'severe_infection_counts_omitted_sentence',
                             'opening_counts_validation_hint',
                             'infection_type_figures_omitted') {
                $commonLine[0] |
                    Should -Match ([regex]::Escape($key) + '(?![a-z0-9_-])') -Because "the common.yaml keys list extracts $key"
            }
            $commonLine[0] |
                Should -Not -Match 'opening_counts_omitted_sentence' -Because 'no reader selects a capital infectious-agent note, and a key no reader names would teach translators a form the reports never print'
            foreach ($key in 'nosocomial_reference_infections', 'nosocomial_reference_infections_one') {
                $partnerLine[0] |
                    Should -Match ([regex]::Escape($key) + '(?![a-z0-9_])') -Because "the Partner Report's keys list extracts $key"
            }
            $partnerLine[0] |
                Should -Not -Match 'nosocomial_reference_comparison' -Because 'the comparison sentence is assembled from the severe pair and the clause keys, so its name stands outside the keys list'
        }

    }

    Context 'the shared R setup these checks run through installs gt' {

        It 'the R setup installs gt and its version line fails the step without it' {
            # The decimal-mark reads check what gt prints; the version line
            # below the install names a missing gt at the step that should have
            # brought it, in the jobs that take this setup, which installs gt
            # and names it where packageVersion refuses the step if
            # the install did not take. The gate's mark expectations are
            # written against gt 1.4.0, so the setup pins that version. The
            # assertions read the composite action, where the install now
            # stands, and the workflow, where both jobs that read R must take
            # the setup through that action: a job installing R by a second
            # copy would run its R checks where no version line refuses a
            # missing gt.
            $setup = Get-Content -LiteralPath (Join-Path $repoRoot '.github' 'actions' 'setup-r' 'action.yml') -Raw
            $setup | Should -Match 'function\(server\) install\.packages\(missing_for\("gt"\)' -Because 'the shared R setup installs gt through its helper, which asks one package server after the other, so the R checks read what gt prints'
            $setup | Should -Match 'for \(p in c\([^\r\n]*"gt"' -Because 'the version line names gt, and packageVersion fails the step when gt is missing'
            $setup | Should -Match 'identical\(format\(packageVersion\("gt"' -Because 'the setup pins the gt version the gate reads are written against'
            $workflow = Get-Content -LiteralPath (Join-Path $repoRoot '.github/workflows/build.yml') -Raw | ConvertFrom-Yaml
            foreach ($job in 'build-metadata', 'report-r-tests') {
                @($workflow.jobs.$job.steps | Where-Object { $_.uses -eq './.github/actions/setup-r' }).Count |
                    Should -Be 1 -Because "$job runs its R checks through the shared setup, so it cannot drift to an R without the pinned gt"
            }
        }

        It 'the R setup is done with gt once nothing that gt needs is missing, from the cache as from a server' {
            # A ready-made build is copied into the library without a look at
            # its requirements, so the version line alone passes a gt that no
            # test can use, and the cache would keep it for a week.
            $setup = Get-Content -LiteralPath (Join-Path $repoRoot '.github' 'actions' 'setup-r' 'action.yml') -Raw | ConvertFrom-Yaml
            $step = @($setup.runs.steps | Where-Object { $_.run -match 'install\.packages\(missing_for\("gt"\)' })
            $step.Count | Should -Be 1
            $step[0].run | Should -Match 'done = function\(\) !length\(missing_for\("gt"\)\)' -Because 'a server that sent gt without one of its requirements has not delivered it, and the next one is asked'
            $step[0].run | Should -Match '(?m)^stopifnot\(identical\(format\(packageVersion\("gt", lib\.loc = lib\)\), "1\.4\.0"\)\)\r?\n(#[^\n]*\n)*lacking <- missing_for\("gt"\)\r?\nif \(length\(lacking\)\) \{\r?\n\s+stop\(' -Because 'the step ends red where gt stands at its version and lacks what it needs'
            $step[0].if | Should -BeNullOrEmpty -Because 'a restored library is checked as well'
        }

        It 'a package is missing what it needs until every requirement stands, whether or not it loads' -Skip:(-not $env:CI -and -not (Get-Command Rscript -ErrorAction SilentlyContinue)) {
            $setup = Get-Content -LiteralPath (Join-Path $repoRoot '.github' 'actions' 'setup-r' 'action.yml') -Raw | ConvertFrom-Yaml
            $run = @($setup.runs.steps | Where-Object { $_.run -match "<<'RSCRIPT'" })[0].run
            $helper = Join-Path $TestDrive 'install-packages.R'
            [System.IO.File]::WriteAllText($helper, [regex]::Match($run, "(?s)<<'RSCRIPT'\r?\n(.*?)\r?\nRSCRIPT").Groups[1].Value + "`n")
            $probe = Join-Path $TestDrive 'probe.R'
            # `importing` does not load without `needed`; `calling`, which names
            # it in its DESCRIPTION alone as gt does some of its requirements,
            # loads and would fail in use; `outer` needs `calling`.
            [System.IO.File]::WriteAllText($probe, @'
args <- commandArgs(TRUE)
for (e in as.list(parse(args[[1]], keep.source = FALSE)))
  if (is.call(e) && identical(e[[1]], as.name("<-")) && as.character(e[[2]]) %in% c("missing_for", "constraint_met", "description_edges")) eval(e)
root <- file.path(args[[2]], "packages")
lib <- file.path(args[[2]], "library")
dir.create(lib)
needs <- c(needed = "", importing = "needed", calling = "needed", outer = "calling")
for (package in names(needs)) {
  dir.create(file.path(root, package), recursive = TRUE)
  writeLines(c(paste("Package:", package), "Version: 1.0", "Title: T", "Description: D.", "Author: A", "Maintainer: A <a@example.org>",
               "License: MIT", if (nzchar(needs[[package]])) paste("Imports:", needs[[package]])), file.path(root, package, "DESCRIPTION"))
  writeLines(if (package == "importing") "import(needed)" else character(), file.path(root, package, "NAMESPACE"))
}
Sys.setenv(R_LIBS = lib)
.libPaths(c(lib, .libPaths()))
install.packages(file.path(root, names(needs)), lib = lib, repos = NULL, type = "source", quiet = TRUE)
answer <- function(...) sprintf("[%s]", paste(missing_for(c(...)), collapse = " "))
cat("complete:", answer(names(needs), "stats"), "\n")
unlink(file.path(lib, "needed"), recursive = TRUE)
cat("standing:", format(packageVersion("calling", lib.loc = lib)), "\n")
cat("importing:", answer("importing"), "calling:", answer("calling"), "outer:", answer("outer"),
    "others:", answer("stats", "neverinstalled"), "\n")
'@ + "`n")
            $out = & $rscript --vanilla $probe $helper ($TestDrive -replace '\\', '/') 2>&1 | Out-String
            $out | Should -Match 'complete: \[\] \r?\n(?s:.*)standing: 1\.0 \r?\n(?s:.*)importing: \[importing needed\] calling: \[needed\] outer: \[needed\] others: \[neverinstalled\]' -Because 'neither the version of a package nor that it loads says that what it needs is there'
        }

        It 'one job alone saves the installed packages, one that runs once, and from the default branch alone' {
            # Every other job would pack the same packages for nothing, and a cache that a pull request saved would
            # take the room of those that every pull request reads.
            $setup = Get-Content -LiteralPath (Join-Path $repoRoot '.github' 'actions' 'setup-r' 'action.yml') -Raw | ConvertFrom-Yaml
            $setup.inputs.'save-library'.default | Should -BeExactly 'false' -Because 'a job saves only where it says so'
            $setup.runs.steps[-1].uses | Should -Match '^actions/cache/save@' -Because 'the library is saved once every step before has checked it'
            $setup.runs.steps[-1].if | Should -BeExactly "inputs.save-library == 'true' && github.ref == 'refs/heads/main' && steps.library.outputs.cache-hit != 'true'"
            $workflow = Get-Content -LiteralPath (Join-Path $repoRoot '.github/workflows/build.yml') -Raw | ConvertFrom-Yaml
            $saving = @(foreach ($job in $workflow.jobs.Keys) {
                    foreach ($step in $workflow.jobs.$job.steps) {
                        if ($step.uses -eq './.github/actions/setup-r' -and $step.with -and $step.with['save-library'] -eq 'true') { $job }
                    }
                })
            $saving | Should -Be @('build-metadata') -Because 'without a saving job no run finds a library, and report-r-tests has several jobs at once'
            $workflow.jobs.'build-metadata'.strategy | Should -BeNullOrEmpty -Because 'the job that saves runs once in a run'
        }
    }
}

Describe 'The sepsis and NEC kinds are rows of the incidence-density table' {

    Context 'the table files carry the kinds' {

        It 'both table files recode the five kinds and the unclassified count' {
            $countColumns = @{
                'Reference-Report/tables/_tbl-incidence-density-rates.qmd' = '"n_agent_unclassified"'
                'Partner-Report/tables/_tbl-incidence-density-rates.qmd' = '"n_agent_unclassified_own"'
            }
            $dropPatterns = @{
                'Reference-Report/tables/_tbl-incidence-density-rates.qmd' = 'any_of\("n_agent_unclassified"\)'
                'Partner-Report/tables/_tbl-incidence-density-rates.qmd' = 'any_of\(\s*c\("n_ref", "n_agent_unclassified_own", "n_agent_unclassified_ref",\s*"quartile_departments_ref"\)'
            }
            foreach ($file in $countColumns.Keys | Sort-Object) {
                $text = Get-ReportSource $file
                foreach ($key in 'bsi_recognized', 'bsi_commensal', 'bsi_clinical',
                                 'nec_surgical', 'nec_medical') {
                    # The recode arm, not the bare string: a guard mentioning the key
                    # without mapping it to its label would drop the row silently.
                    $text | Should -Match ('"' + $key + '"\s*~') -Because "$file recodes the $key row to its label"
                }
                $text | Should -Match $countColumns[$file] -Because "$file reads the count column the dataset carries"
                $text | Should -Match $dropPatterns[$file] -Because "$file keeps the footnote's count out of the printed columns"
            }
        }
    }

    Context 'the strings carry the kinds' {

        It 'the labels and the kinds footnotes exist' {
            $common = Get-EnglishStringLayer 'common.yaml'
            $block = $common.'tbl-incidence-density-rates'
            foreach ($key in 'bsi_recognized', 'bsi_commensal', 'bsi_clinical',
                             'nec_surgical', 'nec_medical', 'bsi_kinds_footnote', 'bsi_kinds_footnote_one',
                             'nec_kinds_footnote') {
                $block.$key | Should -Not -BeNullOrEmpty -Because "common.yaml labels the $key row or footnotes the kinds"
            }
        }

        It 'the recognized-pathogen footnote carries the count of unclassified BSIs' {
            $common = Get-EnglishStringLayer 'common.yaml'
            $common.'tbl-incidence-density-rates'.bsi_kinds_footnote |
                Should -Match '\{count\}' -Because 'the footnote names how many BSIs carried an infectious agent the list cannot classify'
        }
    }
}

Describe 'The exposed patients and their days are a table of their own' {

    Context 'both reports carry it' {

        It 'the table files exist in both reports' {
            Join-Path $reportsDir 'Reference-Report/tables/_tbl-patients-exposed.qmd' |
                Should -Exist -Because 'the table of exposed patients and their mean days joins both reports'
            Join-Path $reportsDir 'Partner-Report/tables/_tbl-patients-exposed.qmd' |
                Should -Exist
        }

        It 'both content files include the table' {
            Get-ReportSource 'Reference-Report/_content.qmd' | Should -Match '_tbl-patients-exposed'
            Get-ReportSource 'Partner-Report/_content.qmd' | Should -Match '_tbl-patients-exposed'
        }
    }

    Context 'the strings carry it' {

        It 'the caption and the two measures are strings' {
            $common = Get-EnglishStringLayer 'common.yaml'
            $block = $common.'tbl-patients-exposed'
            $block.'tbl-cap' | Should -Be 'Patients Exposed to Risk and Protective Factors and Their Days of Exposure'
            $block.patients_exposed | Should -Not -BeNullOrEmpty
            $block.mean_days | Should -Not -BeNullOrEmpty
            $block.no_data | Should -Not -BeNullOrEmpty
            $common.abbreviation_footnote | Should -Match '\{entries\}' -Because 'the footnote wraps the pairs it is given'
            $common.abbreviation_entry | Should -Match '\{abbr\}' -Because 'each pair names its abbreviation'
            $common.abbreviation_entry | Should -Match '\{term\}' -Because 'each pair names its expansion'
            $block.percent | Should -Not -BeNullOrEmpty -Because 'the share columns are headed for the percentage they hold'
            $block.mean | Should -Not -BeNullOrEmpty -Because 'the mean days column is headed for the mean it holds'
            $block.total_days | Should -Not -BeNullOrEmpty -Because 'the days count column is headed for the days it sums'
        }

        It 'the mean days print their own intervals and those of their quartiles' {
            # The engine stores an interval for each mean of days and
            # order-statistic intervals for its quartiles, and both tables merge
            # them beside the figures. Bound columns and merged texts enter the
            # table only to be merged and hidden, never to print as columns of
            # their own.
            foreach ($file in 'Reference-Report/tables/_tbl-patients-exposed.qmd',
                              'Partner-Report/tables/_tbl-patients-exposed.qmd') {
                $text = Get-ReportSource $file
                if ($file -like 'Partner-*') {
                    $text | Should -Match 'paste0\("q", q, "_days"\), paste0\("q", q, "_days_ci_text"\)' -Because "$file merges the mean quartiles' stored intervals beside their figures"
                    $text | Should -Match '"q1_days_ci_text", "q2_days_ci_text", "q3_days_ci_text"' -Because 'the merged texts hide again, so no interval column stands in the rendered table'
                    $text | Should -Match 'rep\(c\("lower", "upper"\), 3\), "_days"' -Because 'the mean-days bounds hide again after the merge'
                    $text | Should -Match 'for \(figure in c\("rate_exp", "pooled_exp", "rate_days", "pooled_days"\)\)' -Because "$file merges the means' stored intervals beside their figures"
                    $text | Should -Match '"rate_days_ci_text", "pooled_days_ci_text"' -Because "the means' merged texts hide again"
                } else {
                    $text | Should -Match 'c\(q1_days, q1_ci_text_days\)' -Because "$file merges the mean quartiles' stored intervals beside their figures"
                    $text | Should -Match '"q1_ci_text_days", "q2_ci_text_days", "q3_ci_text_days"' -Because 'the merged texts hide again, so no interval column stands in the rendered table'
                    $text | Should -Match '"q1_ci_lower_mean_days", "q1_ci_upper_mean_days"' -Because 'the mean-days bounds hide again after the merge'
                    $text | Should -Match 'c\(pooled_days, pooled_ci_text_days\)' -Because "$file merges the mean's stored interval beside its figure"
                    $text | Should -Match '"ci_lower_days", "ci_upper_days", "pooled_ci_text_days"' -Because "the mean's bounds and its merged text hide again"
                }
            }
        }

        It 'both table files print their no-data note when the dataset lacks the table' {
            $text = Get-ReportSource 'Reference-Report/tables/_tbl-patients-exposed.qmd'
            $text | Should -Match 'tryCatch' -Because 'a dataset saved before the table aborts the getter, and the note must stand where the table cannot'
            # Both files read a stored dataset that may predate the table slot,
            # and both must carry that path under the dataset-format marker.
            foreach ($file in 'Reference-Report/tables/_tbl-patients-exposed.qmd',
                              'Partner-Report/tables/_tbl-patients-exposed.qmd') {
                $text = Get-ReportSource $file
                $text | Should -Match 'NEOIPC-PERMANENT\(dataset-format\)' -Because "$($file): a stored dataset outlives every release"
                $text | Should -Match 'no_data_table\(sR\$`tbl-patients-exposed`\$no_data\)'
            }
        }

        It 'the Partner labels stand only for columns the table has' {
            $text = Get-ReportSource 'Partner-Report/tables/_tbl-patients-exposed.qmd'
            $text | Should -Match 'names\(labels\) %in% names\(tbl_data\)' -Because 'without reference data the reference columns are absent, and gt refuses to label one'
            $text | Should -Match 'cols_label\(!!!labels\)'
        }

        It 'both table files head the columns for what they hold' {
            foreach ($file in 'Reference-Report/tables/_tbl-patients-exposed.qmd',
                              'Partner-Report/tables/_tbl-patients-exposed.qmd') {
                $text = Get-ReportSource $file
                $text | Should -Match 'tbl-patients-exposed`\$total_days' -Because "$file heads the days-count column for the days it sums"
            }
            $partner = Get-ReportSource 'Partner-Report/tables/_tbl-patients-exposed.qmd'
            $partner | Should -Match 'tbl-patients-exposed`\$percent' -Because 'the share column is headed for the percentage it holds, not a rate'
            $partner | Should -Match 'tbl-patients-exposed`\$mean' -Because 'the mean days column is headed for the mean it holds, not a rate'
        }

        It 'the interval bounds are formatted before the merges splice them' {
            foreach ($file in 'Reference-Report/tables/_tbl-patients-exposed.qmd',
                              'Partner-Report/tables/_tbl-patients-exposed.qmd') {
                $text = Get-ReportSource $file
                # The cols_merge calls splice what fmt_number printed, so the
                # format must cover every value column but the counts: an
                # enumerated whitelist drops a bound column and the raw value
                # reaches the cell. Negation is what keeps the coverage total.
                $text | Should -Match '(?s)fmt_number\(\s*columns\s*=\s*!\s*tidyselect::any_of\(' -Because "$file formats every value column but the counts, so no merged interval bound reaches the cell unformatted"
            }
        }

        It 'both table files label all eight factors' {
            # The labels themselves are the shared glossary terms and derived
            # sentence-case variants, not a second copy in the table's block;
            # what the file must show is each dataset key bound to an sR
            # lookup, as a recode arm or through the label vector.
            foreach ($file in 'Reference-Report/tables/_tbl-patients-exposed.qmd',
                              'Partner-Report/tables/_tbl-patients-exposed.qmd') {
                $text = Get-ReportSource $file
                foreach ($key in 'cvc', 'pvc', 'inv', 'niv', 'ab',
                                 'human_milk', 'probiotic', 'kangaroo_care') {
                    # Either binding form counts, quoted or bare, at the
                    # start of a line or within one: the recode arm's tilde
                    # or the named label vector's equals sign, in a file
                    # that recodes through that vector and reads it for its
                    # contributors' row names besides.
                    $text | Should -Match ('(?m)((^[\t ]*|[\s,(])"?' + $key +
                                 '"?\s*[~=]\s*sR\$)') -Because "$file binds the $key factor to its label"
                }
            }
        }
    }
}

Describe 'The case-mix figure captions spell the percent through the language' {
    It 'the quartile markers join through the percent resource in all four figures' {
        foreach ($file in 'Partner-Report/figures/_fig-bw.qmd',
                          'Partner-Report/figures/_fig-ga.qmd',
                          'Reference-Report/figures/_fig-bw.qmd',
                          'Reference-Report/figures/_fig-ga.qmd') {
            $text = Get-ReportSource $file
            foreach ($q in '25', '50', '75') {
                $text | Should -Match ('quantile_' + $q + '\s*=\s*format_percent_value\("' + $q + '", sR\)') -Because "$file joins the $q value to the $q marker slot through the percent resource, so the markers cannot trade slots and a language that spaces the sign spaces it"
            }
            $text | Should -Not -Match 'sprintf\("%i%s",\s*\d+L,\s*sR\$percent_symbol\)' -Because "$file must not put the percent sign on the number in code"
        }
    }

    It 'the markers print closed in English and after a space where the resource says so' -Skip:(-not $env:CI -and -not (Get-Command Rscript -ErrorAction SilentlyContinue)) {
        $out = Invoke-RSnippet -Guard @('format_percent_value') -Body @'
sR <- list(percent_value = "{value}%")
spaced <- modifyList(sR, list(percent_value = "{value} %"))
ok <- identical(format_percent_value("25", sR), "25%") &&
      identical(format_percent_value("25", spaced), "25 %")
cat(if (ok) "PASS" else "FAIL", "\n")
'@
        $out | Should -MatchExactly '\bPASS\b' -Because 'every percentage, the quartile markers among them, leaves the code only through the percent resource, which holds the spacing'
    }

    It 'no report file reads a percent symbol key' {
        (Find-ReportSourceMatching 'sR\$percent_symbol') | Should -BeNullOrEmpty -Because 'the string layer holds no bare percent symbol, and a file reading one would place the sign where only the percent resource may put it'
    }

    It 'the English catalogue itself closes the percent value right after the number' {
        Get-ReportSource 'common.yaml' | Should -Match 'percent_value:\s*"\{value\}%"' -Because 'the resource behaviour is pinned above, and this is the value every language starts from and English prints'
    }

    It 'no bare percent symbol key stands in the string layer or the extraction list' {
        Get-ReportSource 'common.yaml' | Should -Not -Match 'percent_symbol' -Because 'nothing reads a bare symbol, and a key the reports do not read teaches translators a form the reports never print'
        $cfg = Get-Content -LiteralPath (Join-Path $repoRoot 'po/reports.po4a.cfg') -Raw
        $cfg | Should -Not -Match 'percent_symbol' -Because 'the extraction list carries only keys the master still holds'
    }
}

Describe 'The infectious-agent texts quote the types, not the pooled share' {

    Context 'the infectious-agent texts hold no pooled read' -Skip:(-not $env:CI -and -not (Get-Command Rscript -ErrorAction SilentlyContinue)) {

        It 'Rscript is present on CI because the behavioural half needs it' {
            $rscript | Should -Not -BeNullOrEmpty -Because 'the behavioural half of this gate needs Rscript'
        }

        It 'the dataset resources carry no pooled detection rate' {
            $out = Invoke-RSnippet -Guard @('format_dataset_resources') -Body @'
counts <- list(n_departments = 7L, n_patients = 100L, n_enrollments = 120L,
               n_patient_days = 400L, n_severe_infections = 30L,
               n_infectious_agents = 40L, n_infections_with_agent = 20L,
               n_infections_overall = 60L)
sR <- list(headerList = list(allBirthweights = "all", allGestationalAges = "all"),
             not_available = "n/a",
             unit_separator = " ",
             digit_group_separator = " ", decimal_mark = ".",
             date_format = "{day} {month} {year}", first_day_of_month = "1",
             months = list(january = "January", february = "February",
                           march = "March", april = "April", may = "May",
                           june = "June", july = "July", august = "August",
                           september = "September", october = "October",
                           november = "November", december = "December"))
out <- format_dataset_resources(list(), counts, sR)
cat(if (is.null(out$infectiousAgentDetectionRate)) "PASS" else "FAIL", "\n")
'@
            $out | Should -MatchExactly '\bPASS\b' -Because 'the pooled share depends on each department''s mix of infection types'
        }

        It 'the per-type fields give both shares and drop what has no infections' {
            $out = Invoke-RSnippet -Guard @('format_agent_type_fields') -Body @'
sR <- list(digit_group_separator = " ", percent_value = "{value}%",
           not_available = "n/a")
fields <- format_agent_type_fields(
  with_agent = list(bsi = 10L, hap = 8L, ssi = 0L),
  tested = list(bsi = 50L, hap = 20L, ssi = 0L),
  totals = list(bsi = 50L, hap = 40L, ssi = 5L), sR = sR)
dropped <- format_agent_type_fields(
  with_agent = list(bsi = 10L, hap = NULL, ssi = 1L),
  tested = list(bsi = 50L, hap = 20L, ssi = 1L),
  totals = list(bsi = 50L, hap = 40L, ssi = 0L), sR = sR)
comma <- modifyList(sR, list(decimal_mark = ","))
commaFields <- format_agent_type_fields(
  with_agent = list(bsi = 10L), tested = list(bsi = 50L),
  totals = list(bsi = 50L), sR = comma)
ok <- identical(fields$bsi$share, "20.0%") &&
      identical(commaFields$bsi$share, "20,0%") &&
      identical(fields$hap$tested_share, "50.0%") &&
      identical(fields$hap$share, "40.0%") &&
      identical(fields$ssi$share, "n/a") &&
      is.null(dropped$hap) && is.null(dropped$ssi)
cat(if (ok) "PASS" else "FAIL", "\n")
'@
            $out | Should -MatchExactly '\bPASS\b' -Because 'the text gives the share of the tested and the share tested in the form the percent resource spells, a type without infections its total no clause, and a type never tested no share among the tested'
        }

        It 'the clauses join as the template has them and leave out absent types' {
            $out = Invoke-RSnippet -Guard @('format_agent_type_fields', 'agent_type_clauses') -Body @'
sR <- list(percent_value = "{value}%", not_available = "n/a",
           digit_group_separator = " ",
           `agent-type-clauses` = list(
             bsi = "Of the {total} episodes of primary sepsis/BSI, {count} ({share}) had an infectious agent recorded",
             bsi_total_one = "Of the {total} episode of primary sepsis/BSI, {count} ({share}) was recorded",
             hap = "Of the {total} pneumonias, {tested} ({tested_share}) were tested microbiologically, and the test recorded an infectious agent in {count} ({share}) of them",
             hap_total_one_tested_one = "Of the {total} pneumonia, {tested} ({tested_share}) was tested microbiologically, and the test recorded an infectious agent in {count} ({share}) of it",
             hap_not_tested = "Of the {total} pneumonias, none was tested microbiologically",
             ssi = "of the {total} SSIs, {tested} ({tested_share}) were tested, and the test recorded one in {count} ({share})",
             ssi_total_one_tested_one = "of the {total} SSI, {tested} ({tested_share}) was tested, and the test recorded one in {count} ({share})",
             ssi_not_tested = "of the {total} SSIs, none was tested",
             ssi_alone = "Of the {total} SSIs, {tested} ({tested_share}) were tested, and the test recorded one in {count} ({share})",
             ssi_alone_total_one_tested_one = "Of the {total} SSI, {tested} ({tested_share}) was tested, and the test recorded one in {count} ({share})",
             ssi_alone_not_tested = "Of the {total} SSIs, none was tested"))
fields <- format_agent_type_fields(
  with_agent = list(hap = 8L, ssi = 1L),
  tested = list(hap = 20L, ssi = 2L),
  totals = list(hap = 40L, ssi = 5L), sR = sR)
joined <- agent_type_clauses(fields, sR)
tailed <- agent_type_clauses(fields, sR, tail = " (@tbl-infectious-agent-detection-rate)")
alone <- agent_type_clauses(list(ssi = fields$ssi), sR)
none <- agent_type_clauses(list(), sR)
tailOnly <- agent_type_clauses(list(), sR, tail = " (@tbl-infectious-agent-detection-rate)")
untested <- agent_type_clauses(format_agent_type_fields(
  with_agent = list(hap = 0L, ssi = 0L),
  tested = list(hap = 0L, ssi = 0L),
  totals = list(hap = 40L, ssi = 5L), sR = sR), sR)
singular <- agent_type_clauses(format_agent_type_fields(
  with_agent = list(bsi = 1L, hap = 1L, ssi = 1L),
  tested = list(bsi = 1L, hap = 1L, ssi = 1L),
  totals = list(bsi = 1L, hap = 1L, ssi = 1L), sR = sR), sR)
ok <- startsWith(joined, "Of the 40 pneumonias") &&
      grepl("; of the 5 SSIs", joined, fixed = TRUE) &&
      grepl("\\.$", joined) && !grepl(";;", joined) &&
      grepl("\\(@tbl-infectious-agent-detection-rate\\)\\.$", tailed) &&
      startsWith(alone, "Of the 5 SSIs") &&
      identical(none, "") &&
      identical(tailOnly, "(@tbl-infectious-agent-detection-rate).") &&
      identical(untested, paste0("Of the 40 pneumonias, none was tested microbiologically",
                                 "; of the 5 SSIs, none was tested.")) &&
      grepl("episode of primary sepsis/BSI, 1 (100.0%) was recorded", singular, fixed = TRUE) &&
      grepl("Of the 1 pneumonia, 1 (100.0%) was tested", singular, fixed = TRUE) &&
      grepl("; of the 1 SSI, 1 (100.0%) was tested", singular, fixed = TRUE)
cat(if (ok) "PASS" else "FAIL", "\n")
'@
            $out | Should -MatchExactly '\bPASS\b' -Because 'pneumonia and SSI join one sentence over a semicolon, the SSI clause opens its own sentence alone, the table reference closes the text even without any clause, none tested takes the form naming no figure, one infection takes the singular, and absent types leave no sentence'
        }
    }

    Context 'the reports read no pooled detection rate' {

        It 'no report source reads the pooled rate field' {
            Find-ReportSourceMatching '\$(infectiousAgentDetectionRate|overallNumberOfInfections)\b' | Should -BeNullOrEmpty -Because 'the section quotes the types, and no report source reads the pooled rate field; the include parameter of the detection table keeps its name'
        }

        It 'both setups read the tested counts of the per-infection-type table' {
            Get-ReportSource 'Reference-Report/_setup.qmd' |
                Should -Match '_list\("tested"\)' -Because 'the reference gives the share of the tested from the table that counts them'
            Get-ReportSource 'Partner-Report/_setup.qmd' |
                Should -Match '_list\("tested"\)' -Because 'the department gives the share of the tested from the table that counts them'
        }

        It 'the outlier registry has no all metric for the per-type table' {
            $setup = Get-ReportSource 'Partner-Report/_setup.qmd'
            $setup | Should -Not -Match 'metrics\s*=\s*c\("all"'
            $setup | Should -Not -Match 'total_metric\s*=\s*"all"'
            # That the callout leaves out the pooled "all" row which a stored
            # dataset can carry is tested on its text, in
            # reports/tests/testthat/test-callout-composition.R.
        }

        It 'the type clauses point at the table that carries the shares' {
            $setup = Get-ReportSource 'Reference-Report/_setup.qmd'
            # The clauses quote the per-infection-type shares, which the
            # per-agent distribution table does not carry; the reference that
            # closes them must reach the detection-rate table the figures
            # stand in, shown under that table's own parameter.
            $setup | Should -Match 'dR\$refAgentDetectionTable <- if \(params\$includeInfectiousAgentDetectionRateTable\)\s*\n\s*" \(@tbl-infectious-agent-detection-rate\)"' -Because 'the clauses close with a reference to the table that carries the shares'
            $setup | Should -Match 'tail = dR\$refAgentDetectionTable' -Because 'the clauses take the reference from the detection-rate table that carries the shares'
            Find-ReportSourceMatching 'refAgentPerInfTable' |
                Should -BeNullOrEmpty -Because 'no report source reads the distribution table under refAgentPerInfTable'
        }

        It 'the exposed-patients table drops the interval columns by the names the table prints' {
            $table = Get-ReportSource 'Partner-Report/tables/_tbl-patients-exposed.qmd'
            # The pivot renames the department's interval bounds before the
            # drop list applies: naming them by their pre-rename names lets
            # the membership filter skip them and leaves the bounds in the
            # table with their internal names.
            $table | Should -Match 'own_ci_cols <- c\(\s*\n\s*"ci_lower_rate_exp", "ci_upper_rate_exp",\s*\n\s*"ci_lower_rate_days", "ci_upper_rate_days"\s*\)' -Because 'the department bounds are listed for dropping under the post-rename names the membership filter sees'
            $dropIndex = $table.IndexOf('own_ci_cols <- c(')
            $useIndex = $table.IndexOf('cols_to_drop <- c(cols_to_drop, own_ci_cols)')
            $dropIndex | Should -BeGreaterOr 0 -Because 'the drop list stands in the file'
            $useIndex | Should -BeGreaterOr 0 -Because 'the list feeds the drop taken where intervals are off'
            $dropIndex | Should -BeLessThan $useIndex -Because 'the list names the columns where they still stand under those names when the drop applies'
        }

        It 'the per-type detection callouts carry no all-zero string and no "pathogen" wording' {
            $sR = Get-EnglishStringLayer 'Partner-Report/content/_sR.yaml'
            # The all-same callouts speak of the four infection types lying
            # all above or all below the reference range, not of the pooled
            # "all" row, so they stay; only the zero string of that row goes.
            $sR.outlier.agent_detection_per_inf_type_all_zero | Should -BeNullOrEmpty
            # The prefix names the whole family, the engine callouts
            # included, so the check covers every member the layer carries.
            $callouts = @($sR.outlier.Keys |
                Where-Object { $_ -like 'agent_detection_per_inf_type_interpretation_*' })
            $callouts | Should -Not -BeNullOrEmpty -Because 'the string layer carries the per-type detection callouts under their prefix'
            foreach ($base in 'agent_detection_per_inf_type_interpretation_all_above',
                              'agent_detection_per_inf_type_interpretation_all_below',
                              'agent_detection_per_inf_type_interpretation_some_above',
                              'agent_detection_per_inf_type_interpretation_some_below') {
                # The four base names are the floor of the family: a rename
                # out of the prefix fails here, not a silently narrower loop.
                $callouts | Should -Contain $base -Because "the string layer keeps $base in the family"
            }
            foreach ($key in $callouts) {
                # An absent key would let the wording assertion pass on $null.
                $sR.outlier.$key | Should -Not -BeNullOrEmpty -Because "the per-type outlier keeps $key"
                $sR.outlier.$key | Should -Not -Match 'athogen'
            }
        }

        It 'the clause strings carry the template figures' {
            $common = Get-EnglishStringLayer 'common.yaml'
            $block = $common.'agent-type-clauses'
            foreach ($key in 'bsi', 'hap', 'ssi', 'ssi_alone') {
                $block.$key | Should -Not -BeNullOrEmpty -Because "common.yaml carries the $key clause"
            }
            $block.bsi | Should -Match 'had an infectious agent recorded'
            $block.hap | Should -Match 'were tested microbiologically'
            $block.hap | Should -Match '\{tested_share\}' -Because 'the text gives the share tested beside the share of the tested'
        }

        It 'both infectious-agent texts quote the types through the assembled clauses' {
            foreach ($file in 'Reference-Report/content/_infectious_agents.Rmd',
                              'Partner-Report/content/_infectious-agents.Rmd') {
                $text = Get-ReportSource $file
                $text | Should -Match 'agentTypeClauses' -Because "$file quotes the types through the assembled clauses"
                $text | Should -Not -Match '\$infectiousAgentDetectionRate\b'
            }
        }
    }
}

Describe 'The Partner Report shows the secondary-BSI and antibiotic tables by default' {

    It 'the two include parameters default to true in every language front end' {
        $files = Get-ChildItem -LiteralPath (Join-Path $reportsDir 'Partner-Report') -File -Filter 'Partner-Report*.qmd'
        $files.Count | Should -BeGreaterThan 0
        foreach ($file in $files) {
            $qmd = Get-Content -LiteralPath $file.FullName -Raw
            $qmd | Should -Match '(?m)^\s*includeSecondaryBsiRateTable:\s*true\s*$' -Because "$($file.Name) defaults the secondary-BSI table on"
            $qmd | Should -Match '(?m)^\s*includeAntibioticUtilisationTable:\s*true\s*$' -Because "$($file.Name) defaults the antibiotic table on"
        }
    }
}
