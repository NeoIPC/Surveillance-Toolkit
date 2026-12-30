#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Pester tests for how the reports read their string resources, how the Validation Report turns a
    finding into a sentence, and how the Partner and Reference Reports build their data-validation
    summary tables.

.DESCRIPTION
    No CI job renders a report, so the code between the string resources and the rendered text is
    exercised nowhere else. Ten parts:

    - The YAML handlers every string resource is read with (string_resource_handlers() in
      reports/common/helpers.R). A translated label such as Yes reaches the catalogue unquoted, and
      YAML 1.1 would read it as a logical. Beside them, the label template that leaves the punctuation
      after a header label to the translation, and the translated unit of the mean surveillance time
      per admission.
    - The income-class labels the Partner and Reference Reports look up for a class code, whose keys
      name the class rather than repeat the code.
    - The Validation Report's formatter (_problem_text.qmd with the tables of _mapping.qmd): the
      fallback that shows a stored code where its name is missing, the label a decoration looks up,
      the choice among a rule's sentences, the rule number each problem starts with and the label of
      a problem a warning found, and the escaping
      that keeps a typed value as typed while a translated label takes the typography of the sentence
      around it. That part also pins the four surgical warnings: the sentences, the summaries the
      header list shows, the routing of all four to the one problem detail that explains them, and
      that detail's note that all four are warnings, the terms it introduces, and its pointers to the
      solutions. Where Pandoc is installed, a test also has Pandoc read a finding's Markdown.
    - The Validation Report's validation-exception list (reports/common/helpers.R): how its state is
      derived from the parameters, given a stand-in for neoipcr's reader; the upload time it reads; the
      header entry for each state; the hint on requesting an exception with its email link; and the
      administrators' appendix of the list's unused records, which Pandoc reads where it is installed.
    - The address the Validation Report's patient links start from (get_tracker_capture_base() in
      reports/common/helpers.R): which public addresses it takes and what base each yields, which it
      refuses without repeating them or any part of them, and the fallback to the address the data is
      read from. Beside it, the addresses scripts/Build-ValidationReport.ps1 refuses itself before it
      authenticates, a test that needs no R.
    - The check that holds the Validation Report's rule sentences to the rules neoipcr defines, in
      both directions (check_validation_rule_texts() in reports/common/helpers.R), given the rule
      ids, and the guard that the detail routing table holds a row for every rule the resources
      carry sentences for.
    - The rows of the reconciliation summary table in the Partner and Reference Reports
      (reconciliation_summary_rows() in reports/common/helpers.R, which the gt formatter wraps): a
      label per reconciliation id and a fallback for an id without one, the record kinds, when the
      reported column shows, and when the table gives way to a sentence. Beside them, the check that
      holds those labels to the ids neoipcr applies, given the ids, and which of the Partner Report's
      two datasets its summary tables show, with the sentence for each dataset that has no summary
      and the one that names the datasets shown when they count nothing.
    - The sentence a report shows in a table's place (no_data_table()): escaped for the LaTeX the PDF
      gets, and for the Markdown every other format reads it from, Word included. Where Pandoc is
      installed, a test also has Pandoc read that Markdown.
    - The gt formatters of both summary tables: the dash and the note for a missing count, the font
      size and the column widths, the column groups, and the validation summary's column of
      warnings, with the note on data built before warnings were counted apart. The metadata job's R
      carries gt, so this part runs on every push; where a local R has no gt it skips, and the parts
      above need no gt.
    - The Validation Report's day-of-onset sentences and the two problem details they cite and the
      solution one of them sends the reader to: that the stay rules name no admission type and keep
      the third-day boundary in the one sentence the header and the NeoIPC app show, that the
      first-three-days-of-life sentences name the admission form as where their day comes from, that
      the stay detail names whose cut-off the report applies to every admission and credits the
      Protocol with no exception to it, that the early-onset detail states the Protocol's own
      72-hour boundary and the days of life the report flags as its reading of it, counts from the
      admission rather than reading the stored day, confines the derivation to the admissions which
      record a day of life, offers no advice to correct that value for any other stay, and promises
      no module this repository's metadata does not carry, that the placeholder comments of all six
      rules state the range of the derived day, and that the solution for the day of life at
      admission leads through both the value the platform sets and the one the team records.

    The report's other setup checks call neoipcr, which no CI runner installs, and are not covered here.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/ReportStringResources.Tests.ps1
#>

BeforeDiscovery {
    # Whether R can load gt, which only the summary-table formatters need.
    $rscriptPath = (Get-Command Rscript -ErrorAction SilentlyContinue)?.Source
    $hasGt = [bool]$rscriptPath -and
        ((& $rscriptPath --vanilla -e 'cat(requireNamespace("gt", quietly = TRUE))' 2>$null) -eq 'TRUE')
    # Whether Pandoc is installed, which only the tests that have it read a report's Markdown need.
    $hasPandoc = [bool](Get-Command pandoc -ErrorAction SilentlyContinue)
}

BeforeAll {
    $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..')).Path
    $rscript = (Get-Command Rscript -ErrorAction SilentlyContinue)?.Source

    # Runs an R snippet from a report's directory, where the string-resource cascade resolves its
    # relative paths, with helpers.R and that report's English string resources loaded. Returns its
    # stdout.
    function Invoke-ReportSnippet {
        param([string]$Report, [string]$Body)
        $prelude = @'
source("../common/helpers.R")
localeObj <- list(language = "en", territory = NULL)
sR <- get_string_resources(localeObj)
'@
        $file = New-TemporaryFile
        try {
            [System.IO.File]::WriteAllText($file.FullName, "$prelude`n$Body",
                [System.Text.UTF8Encoding]::new($false))
            Push-Location (Join-Path $repoRoot 'reports' $Report)
            try { (& $rscript --vanilla $file.FullName 2>&1) -join "`n" } finally { Pop-Location }
        } finally {
            Remove-Item -LiteralPath $file.FullName -Force -ErrorAction SilentlyContinue
        }
    }

    # Runs an R snippet from the Validation Report's directory, with its formatter loaded besides and the names of the
    # lists as its setup reads them.
    function Invoke-ValidationReportSnippet {
        param([string]$Body)
        $formatter = @'
source("../common/list-names.R")
list_names <- read_list_names(localeObj)
purled <- function(qmd) {
  out <- tempfile(fileext = ".R")
  knitr::purl(qmd, output = out, quiet = TRUE)
  out
}
source(purled("_mapping.qmd"))
source(purled("_problem_text.qmd"))
'@
        Invoke-ReportSnippet -Report 'Validation-Report' -Body "$formatter`n$Body"
    }
}

Describe 'Report string resources' -Skip:(-not $env:CI -and -not (Get-Command Rscript -ErrorAction SilentlyContinue)) {

    It 'reads a bare yes, no, on, off, y or n as text and only true and false as logicals' {
        $body = @'
parsed <- yaml::yaml.load(
  "a: Yes\nb: no\nc: on\nd: OFF\ne: y\nf: n\ng: true\nh: False\ni: TRUE",
  handlers = string_resource_handlers())
cat(vapply(parsed, function(value) paste(class(value), format(value)), character(1)), sep = "|")
'@
        Invoke-ValidationReportSnippet $body | Should -BeExactly (
            'character Yes|character no|character on|character OFF|character y|character n|' +
            'logical TRUE|logical FALSE|logical TRUE')
    }

    It 'gives a header label the punctuation its translation sets after it, and escapes the name' {
        # A French translation writes a no-break space before the colon; the name is a translated
        # string, escaped as one.
        $body = @'
french <- local({
  sR$term_label <- "{term} :"
  term_label("Le", sR)
})
cat(term_label(sR$headerList$created, sR), identical(french, "Le :"), term_label("A*B", sR), sep = "|")
'@
        Invoke-ValidationReportSnippet $body | Should -BeExactly 'Created:|TRUE|A\*B:'
    }

    It 'gives the mean surveillance time in the words of the translation' {
        $body = @'
cat(as.character(interpolate_translation(sR$headerList$meanSurveillanceTimeValue, days = "12.3")))
'@
        Invoke-ValidationReportSnippet $body | Should -BeExactly '12.3 days'
    }

    It 'carries the Reference Report licence imprint and names its closing section in the page-1 note' {
        # The page-1 imprint (licence, copyright holder, citation labels) and the closing
        # section's shared strings reach the report through the cascade. The page-1 note names
        # the closing section through {section}, filled from its own heading.
        $body = @'
stopifnot(
  is.character(sR$headerList$licenceText),
  is.character(sR$headerList$licenceLabel),
  is.character(sR$headerList$copyrightHolderLabel),
  is.character(sR$headerList$citeAs),
  is.character(sR$sourceLabels$licence),
  is.character(sR$headings$sources_and_attributions),
  is.character(sR$sourcesAttributions$intro),
  is.character(sR$sourcesAttributions$infectiousAgentSources),
  is.character(sR$sourcesAttributions$antibioticSources),
  is.character(sR$sourcesAttributions$translationCatalogue),
  is.character(sR$infectious_agents_source_note))
cat(interpolate_translation(sR$headerList$thirdPartyTermsNote,
    section = sR$headings$sources_and_attributions))
'@
        $text = Invoke-ReportSnippet -Report 'Reference-Report' -Body $body
        $licence = Invoke-ReportSnippet -Report 'Reference-Report' -Body 'cat(sR$headerList$licenceText)'
        $licence | Should -Match 'CC BY 4\.0' -Because 'the report''s own text is licensed CC BY 4.0'
        $licence | Should -Match 'non-commercial' -Because 'the reproduced non-commercial content makes the whole report non-commercial only'
        $text | Should -Match 'listed under Sources and Attributions\.' -Because 'the page-1 note names the closing section by its heading'
        $note = Invoke-ReportSnippet -Report 'Reference-Report' -Body @'
cat(interpolate_translation(sR$infectious_agents_source_note,
  section = sR$headings$sources_and_attributions))
'@
        $note | Should -Match 'listed under Sources and Attributions\.$' -Because 'the table source note names the closing section by its heading'
    }

    It 'carries the shared attribution strings and the table source note in the Partner Report too' {
        # The closing section and the source note are shared by both reports through the common
        # cascade; a string that drifted into a Reference-only file would drop them from the
        # Partner render silently, so the same strings and the {section} fill are asserted here.
        $body = @'
stopifnot(
  is.character(sR$sourceLabels$licence),
  is.character(sR$headings$sources_and_attributions),
  is.character(sR$sourcesAttributions$intro),
  is.character(sR$sourcesAttributions$infectiousAgentSources),
  is.character(sR$sourcesAttributions$antibioticSources),
  is.character(sR$sourcesAttributions$translationCatalogue),
  is.character(sR$infectious_agents_source_note))
cat(interpolate_translation(sR$infectious_agents_source_note,
  section = sR$headings$sources_and_attributions))
'@
        $note = Invoke-ReportSnippet -Report 'Partner-Report' -Body $body
        $note | Should -Match 'listed under Sources and Attributions\.$' -Because 'the shared table source note names the closing section in the Partner Report'
    }

    It 'labels every income class by its code, and shows an unknown code as it is' {
        $body = @'
cat(get_localised_world_bank_class_names(c("H", "UM", "LM", "L", "XX")), sep = "|")
cat("\n")
countries <- tibble::tibble(name = c("A", "B", "C"), wb_class = c("L M", "H", "XX"))
cat(format_countries(countries))
'@
        $text = Invoke-ValidationReportSnippet $body
        $text | Should -Match '^High income\|Upper middle income\|Lower middle income\|Low income\|XX'
        $text | Should -Match 'High income: \*B\*'
        $text | Should -Match 'Lower middle income: \*A\*'
    }

    It 'shows the stored code where a substance has no name' {
        $body = @'
context <- tibble::tibble(index = 4L, substance_code = "J99XX99", substance = NA_character_, days = NA_integer_)
cat(problem_text(52L, context, sR))
'@
        Invoke-ValidationReportSnippet $body | Should -Match 'the substance is J99XX99 and its days are not available'
    }

    It 'shows the missing-value string where neither the name nor the code is recorded' {
        $body = @'
context <- tibble::tibble(index = 2L, substance_code = NA_character_, substance = NA_character_, days = 5L)
cat(problem_text(52L, context, sR))
'@
        Invoke-ValidationReportSnippet $body | Should -Match 'the substance is not available and its days are 5'
    }

    It 'renders the label a decoration looks up for a recorded code' {
        $body = @'
context <- tibble::tibble(sec_bsi = factor("0", levels = c("1", "0", "-1")), organisms = 2L)
cat(problem_text(55L, context, sR))
'@
        Invoke-ValidationReportSnippet $body | Should -Match "item is 'No', but the number"
    }

    It 'renders the second sentence for a secondary-BSI item that was never answered' {
        $body = @'
context <- tibble::tibble(sec_bsi = factor(NA, levels = c("1", "0", "-1")), organisms = 2L)
cat(problem_text(55L, context, sR))
'@
        $text = Invoke-ValidationReportSnippet $body
        $text | Should -Match 'item has not been answered, but the number'
        $text | Should -Not -Match 'not available'
    }

    It 'chooses rule 54''s sentence from the days of the substance''s entries: <Case>' -ForEach @(
        @{ Case = 'different days'; Days = '3L'; Other = '4L'; Total = '7L'; Ab = '9L'
           Pattern = 'with different numbers of days \(3 and 4\), probably one for each treatment course' }
        @{ Case = 'the same days'; Days = '3L'; Other = '3L'; Total = '6L'; Ab = '9L'
           Pattern = 'both with the same number of days \(3\)' }
        @{ Case = 'an entry without days'; Days = '3L'; Other = 'NA_integer_'; Total = '3L'; Ab = '9L'
           Pattern = 'is recorded in entry 1 and in entry 2\. See' }
        @{ Case = 'a first entry without days'; Days = 'NA_integer_'; Other = '4L'; Total = '4L'; Ab = '9L'
           Pattern = 'is recorded in entry 1 and in entry 2\. See' }
        @{ Case = 'an entry of zero days'; Days = '0L'; Other = '4L'; Total = '4L'; Ab = '9L'
           Pattern = 'is recorded in entry 1 and in entry 2\. See' }
        @{ Case = 'a second entry of zero days'; Days = '3L'; Other = '0L'; Total = '3L'; Ab = '9L'
           Pattern = 'is recorded in entry 1 and in entry 2\. See' }
        @{ Case = 'two entries of zero days'; Days = '0L'; Other = '0L'; Total = '0L'; Ab = '9L'
           Pattern = 'is recorded in entry 1 and in entry 2\. See' }
        @{ Case = 'days adding up to the antibiotic days'; Days = '3L'; Other = '4L'; Total = '7L'; Ab = '7L'
           Pattern = 'with different numbers of days \(3 and 4\), probably one for each treatment course' }
        @{ Case = 'an entry without days, the other above the antibiotic days'; Days = 'NA_integer_'; Other = '8L'
           Total = '8L'; Ab = '5L'; Pattern = 'is recorded in entry 1 and in entry 2\. See' }
        @{ Case = 'no antibiotic days on the form'; Days = '3L'; Other = '4L'; Total = '7L'; Ab = 'NA_integer_'
           Pattern = 'probably one for each treatment course' }
    ) {
        $body = @"
context <- tibble::tibble(substance_code = "J01CA04", substance = "Amoxicillin", index = 1L,
  index_other = 2L, days = $Days, days_other = $Other, ab_days = $Ab, substance_days = $Total)
cat(problem_text(54L, context, sR))
"@
        Invoke-ValidationReportSnippet $body | Should -Match $Pattern
    }

    It 'renders rule 62''s sentence, with the stored code where the substance has no name' {
        $body = @'
context <- tibble::tibble(substance_code = "J99XX99", substance = NA_character_,
  substance_days = 7L, ab_days = 5L)
cat(problem_text(62L, context, sR))
'@
        Invoke-ValidationReportSnippet $body |
            Should -Match ('^\* Rule 62: The antibiotic substance J99XX99 is recorded in more than one entry, ' +
                'and its entries together record more days \(7\) than the total antibiotic days \(5\)\.')
    }

    It 'renders rule 63''s sentence, naming the substance and both day counts' {
        $body = @'
context <- tibble::tibble(substance_code = "J01CA04", substance = "Amoxicillin",
  substance_days = 25L, patient_days = 20L)
cat(problem_text(63L, context, sR))
'@
        $expected = '^\* Rule 63: The antibiotic substance Amoxicillin is recorded in more than one ' +
            'entry, and its entries together record more days \(25\) than the patient days \(20\)\. ' +
            'Separate treatment courses cannot add up to more than the patient days either, since a ' +
            'substance day is an antibiotic day and an antibiotic day is a patient day, so either a ' +
            'course was entered twice, an entry records too many days, or the patient days are too ' +
            'few\.'
        Invoke-ValidationReportSnippet $body | Should -Match $expected
    }

    It 'renders rule 63''s sentence, with the stored code where the substance has no name' {
        $body = @'
context <- tibble::tibble(substance_code = "J99XX99", substance = NA_character_,
  substance_days = 25L, patient_days = 20L)
cat(problem_text(63L, context, sR))
'@
        Invoke-ValidationReportSnippet $body |
            Should -Match ('^\* Rule 63: The antibiotic substance J99XX99 is recorded in more than one ' +
                'entry, and its entries together record more days \(25\) than the patient days \(20\)\.')
    }

    It 'renders rule 73''s warning sentence, which carries no context' {
        $body = @'
context <- tibble::tibble(.rows = 1L)
cat(problem_text(73L, context, sR, warning_rule_ids = c(1L, 73L)))
'@
        $expected = '^\* Rule 73 \(warning\): The patient record holds no birth weight although a ' +
            'gestational age is recorded\. Without a birth weight the patient falls outside the ' +
            'reports that group by birth weight\.'
        Invoke-ValidationReportSnippet $body | Should -Match $expected
    }

    It 'renders rule 74''s warning sentence for each day count, by its name' {
        $counts = [ordered]@{
            cvc_days = 'CVC days'
            pvc_days = 'PVC days'
            inv_days = 'INV days'
            niv_days = 'NIV days'
            ab_days = 'antibiotic days'
            human_milk_days = 'human milk days'
            probiotic_days = 'probiotic days'
            kangaroo_care_days = 'kangaroo care days'
        }
        $body = @'
for (count in c("cvc_days", "pvc_days", "inv_days", "niv_days", "ab_days",
                "human_milk_days", "probiotic_days", "kangaroo_care_days"))
  cat(problem_text(74L, tibble::tibble(count = count), sR, warning_rule_ids = 74L), "\n", sep = "")
'@
        $lines = @((Invoke-ValidationReportSnippet $body) -split "`n" | Where-Object { $_ -match '^\*' })
        $lines.Count | Should -Be $counts.Count
        $index = 0
        foreach ($label in $counts.Values) {
            $lines[$index++] | Should -Match ('^\* Rule 74 \(warning\): The completed surveillance end form ' +
                "does not state the number of $label\.")
        }
    }

    Context 'the compulsory answers rule 75 asks for' {
        BeforeAll {
            # Each answer the report names, as neoipcr names it (the event type of the form and the
            # column of the form's table), with the sentence of a finding.
            $body = @'
for (item in names(label_maps(sR)$compulsory_answers))
  cat(item, "|", problem_text(75L, tibble::tibble(item = item), sR, warning_rule_ids = 75L), "\n", sep = "")
'@
            $sentences = @{}
            foreach ($line in (Invoke-ValidationReportSnippet $body) -split "`n" -match '^[a-z]+_') {
                $item, $sentence = $line -split '\|', 2
                # Pandoc drops the backslash of an escaped character.
                $sentences[$item] = $sentence -replace '\\(?=[^\w\s])'
            }

            # The data elements the forms make compulsory, each under neoipcr's name for the answer,
            # with the name the form shows.
            $metadata = Join-Path $repoRoot 'metadata' 'common'
            $elements = @{}
            foreach ($element in Import-Csv -LiteralPath (Join-Path $metadata 'dataElements.csv') -Encoding utf8) {
                $elements[$element.id] = $element
            }
            $eventTypes = @{
                ADMISSION = 'adm'; SURGERY = 'pro'; BSI = 'bsi'; NEC = 'nec'; HAP = 'hap'; SSI = 'ssi'
                SURVEILLANCE_END = 'end'
            }
            $columns = @{ secondary_bsi = 'sec_bsi'; device_association = 'dev_ass' }
            $compulsory = @{}
            Import-Csv -LiteralPath (Join-Path $metadata 'programStageDataElements.csv') -Encoding utf8 |
                Where-Object { $_.compulsory -eq 'True' } |
                ForEach-Object {
                    $element = $elements[$_.dataElement]
                    if ($element.code -notmatch '^NEOIPC_(ADMISSION|SURGERY|BSI|NEC|HAP|SSI|SURVEILLANCE_END)_(.+)$') {
                        throw "The code $($element.code) names no form."
                    }
                    $column = $Matches[2].ToLowerInvariant()
                    $compulsory["$($eventTypes[$Matches[1]])_$($columns[$column] ?? $column)"] = $element.formName
                }
        }

        It 'names each answer in its warning as the form does' {
            $sentences.Count | Should -Be 15
            foreach ($item in $sentences.Keys) {
                $compulsory.Keys | Should -Contain $item
                $sentences[$item] | Should -BeLikeExactly (
                    "* Rule 75 (warning): The completed form leaves the field '$($compulsory[$item])' blank. *")
            }
        }

        It 'leaves out no answer the metadata make compulsory but the day counts and those no analysis reads' {
            # Rules 18 and 74 ask for the day counts. The others here are read by no figure of
            # neoipcr's and by none of its rules that remove a record, so a blank changes nothing. An
            # answer the metadata make compulsory fails this test until it is sorted.
            $sortedElsewhere = @(
                'patient_days', 'cvc_days', 'pvc_days', 'inv_days', 'niv_days', 'ab_days',
                'human_milk_days', 'kangaroo_care_days', 'probiotic_days' | ForEach-Object { "end_$_" }
                'bsi_dol', 'nec_dol', 'hap_dol', 'ssi_dol'
                'pro_procedure_description', 'pro_asa_score', 'pro_duration', 'pro_endoscopic_procedure'
                'hap_imaging_findings', 'hap_respiratory_support')
            $compulsory.Keys | Where-Object { $_ -notin $sentences.Keys } | Sort-Object |
                Should -Be ($sortedElsewhere | Sort-Object)
        }
    }

    It 'renders rule 66''s sentence, naming the tract-opening code' {
        $body = @'
context <- tibble::tibble(wound_class = "1", procedure_code = "KMA.DB.BB")
cat(problem_text(66L, context, sR))
'@
        # The interpolated code reaches the report's markdown with its dots escaped.
        $expected = '^\* Rule 66: The surgical procedure is recorded with wound class I, although one of ' +
            "its codes opens a tract \('KMA\\\.DB\\\.BB'\)\. The NeoIPC Surveillance Protocol rules an " +
            'operation that opens a tract out of class I, and the full wound criteria decide how ' +
            'high its class reaches, so either the wound class is recorded too low or the codes do ' +
            'not describe the operation that was done\. See @sec-problem-details-38\.'
        Invoke-ValidationReportSnippet $body | Should -Match $expected
    }

    It 'renders rule 67''s sentence, naming the approach code' {
        $body = @'
context <- tibble::tibble(procedure_code = "KMA.PB.AA")
cat(problem_text(67L, context, sR))
'@
        $expected = "^\* Rule 67: The surgical procedure is placed by its approach codes alone " +
            "\('KMA\\\.PB\\\.AA'\)\. The code names the road taken \(a laparoscopy, a thoracotomy, or a " +
            'craniotomy\), and no other code of the procedure places an operation in a group, so the ' +
            'operation itself may have been left out of the codes\.'
        Invoke-ValidationReportSnippet $body | Should -Match $expected
    }

    It 'renders rule 68''s sentence, naming the code NeoIPC cannot group' {
        $body = @'
context <- tibble::tibble(procedure_code = "KMA.FA.AA")
cat(problem_text(68L, context, sR))
'@
        $expected = '^\* Rule 68: The surgical procedure holds a code NeoIPC cannot group from the ' +
            "procedure's codes \('KMA\\\.FA\\\.AA'\): no procedure group places it, NeoIPC has asked " +
            'the partners what the code means, or its group depends on the procedure''s other ' +
            'codes or on what was done\. The report asks what the form describes\.'
        Invoke-ValidationReportSnippet $body | Should -Match $expected
    }

    It 'renders rule 69''s sentence, and its wording for a missing description' {
        $body = @'
context <- tibble::tibble(procedure_description = "Open appendectomy", procedure_code = "KMA.JB.AE")
cat(problem_text(69L, context, sR), "\n", sep = "")
context <- tibble::tibble(procedure_description = NA_character_, procedure_code = "KMA.JB.AE")
cat(problem_text(69L, context, sR))
'@
        $entered, $missing = (Invoke-ValidationReportSnippet $body) -split "`n"
        $entered | Should -Match ("^\* Rule 69: The surgical procedure \('Open appendectomy'\) carries a " +
            "percutaneous abdominal drainage \('KMA\\\.JB\\\.AE'\), which is no surgical procedure, so the " +
            'report asks what the form describes beside it: an open drainage coded percutaneous belongs ' +
            'among the abdominal procedures and should carry their codes, while a true percutaneous ' +
            'drainage is no procedure and should not stand on the surgical procedure form\.')
        $missing | Should -Match "^\* Rule 69: The surgical procedure \('not available'\)"
    }

    It 'renders rule 64''s sentence about the record''s department' {
        $body = @'
context <- tibble::tibble(event_department_key = 42L, enrollment_department_key = 17L)
cat(problem_text(64L, context, sR))
'@
        # The department keys are internal integers the report never shows, so the sentence names
        # no department; the report files each finding under its record's own department.
        $expected = '^\* Rule 64: The event is recorded under a department other than the one its ' +
            'stay stands under\. The analyses count an infection and its days for the department of ' +
            'the stay wherever the record was recorded, so what the message reports is a record the ' +
            'team wants to look at, not one the analyses misread, and it asks which side of the ' +
            'pair carries the wrong department\. See @sec-problem-details-40\.'
        Invoke-ValidationReportSnippet $body | Should -Match $expected
    }

    It 'renders rule 65''s sentence about the record''s department' {
        $body = @'
context <- tibble::tibble(department_key = 42L, enrollment_department_key = c(17L, 44L))
cat(problem_text(65L, context, sR))
'@
        # The context holds one row per stay; the sentence reads it no deeper, as it names nothing.
        $expected = '^\* Rule 65: The patient record stands under a department none of the ' +
            'patient''s stays stands under\. The analyses count each stay, and what it contributes, ' +
            'for the department of that stay, so what this message reports is a record the team ' +
            'wants to look at, not one the analyses misread; where the patient moved between ' +
            'departments and the record stands under the department of one of its stays, nothing ' +
            'is reported\. See @sec-problem-details-40\.'
        Invoke-ValidationReportSnippet $body | Should -Match $expected
    }

    It 'renders rule 70''s sentence, naming another procedure that holds the infection' {
        $body = @'
context <- tibble::tibble(procedure_description = "Revision of hip replacement", procedure_code = "ZFZ.GZ.AA")
cat(problem_text(70L, context, sR, warning_rule_ids = 70L:72L))
'@
        $expected = '^\* Rule 70 \(warning\): Another surgical procedure \(''Revision of hip replacement''\) ' +
            'with its code ''ZFZ\\\.GZ\\\.AA'' holds this surgical site infection in its follow-up window ' +
            'beside the one the infection is attributed to, and the record cannot tell which of the ' +
            'operations opened the infected site\. See @sec-problem-details-41\.'
        Invoke-ValidationReportSnippet $body | Should -Match $expected
    }

    It 'renders rule 71''s sentence, naming one of the procedures of the shared date' {
        $body = @'
context <- tibble::tibble(procedure_description = "Laparoscopic cholecystectomy", procedure_code = "KND.JB.AA")
cat(problem_text(71L, context, sR, warning_rule_ids = 70L:72L))
'@
        $expected = '^\* Rule 71 \(warning\): Two or more of the patient''s surgical procedures of one date ' +
            'hold this surgical site infection in their follow-up windows, so the surgical site infection ' +
            'rate counts it once; one of them is the procedure \(''Laparoscopic cholecystectomy''\) with its ' +
            'code ''KND\\\.JB\\\.AA'', and the record cannot tell which of the operations opened the infected ' +
            'site\. See @sec-problem-details-41\.'
        Invoke-ValidationReportSnippet $body | Should -Match $expected
    }

    It 'renders rule 72''s sentence, and its wording for a missing description and code' {
        $body = @'
context <- tibble::tibble(procedure_description = "Percutaneous drainage of abdomen", procedure_code = "JHJ.FC.BA")
cat(problem_text(72L, context, sR, warning_rule_ids = 70L:72L), "\n", sep = "")
context <- tibble::tibble(procedure_description = NA_character_, procedure_code = "JHJ.FC.BA")
cat(problem_text(72L, context, sR, warning_rule_ids = 70L:72L), "\n", sep = "")
context <- tibble::tibble(procedure_description = NA_character_, procedure_code = NA_character_)
cat(problem_text(72L, context, sR, warning_rule_ids = 70L:72L))
'@
        $entered, $missing, $codeless = (Invoke-ValidationReportSnippet $body) -split "`n"
        $expected = '^\* Rule 72 \(warning\): A surgical procedure form \(''Percutaneous drainage of abdomen''\) ' +
            'with its code ''JHJ\\\.FC\\\.BA'' holds this surgical site infection in its follow-up window, ' +
            'but no surgical procedure the report can attribute the infection to takes it, for one of ' +
            'five reasons: \(1\) no procedure group places the operation the form describes; \(2\) a ' +
            'recorded revision closed the window of the operation the form describes before the ' +
            'infection''s date; \(3\) a procedure that no procedure group places, dated on or after the ' +
            'most recent procedure whose window holds the infection, has voided the attribution; \(4\) ' +
            'the form describes no surgical procedure at all; or \(5\) the operation took place on the ' +
            'patient''s death date, which takes only the infection recorded as present at that surgery\. ' +
            'The surgical site infection rate therefore leaves the infection out, while every other ' +
            'count keeps it\. See @sec-problem-details-41\.'
        $entered | Should -Match $expected
        $missing | Should -Match "^\* Rule 72 \(warning\): A surgical procedure form \('not available'\) with its code"
        $codeless | Should -Match (
            "^\* Rule 72 \(warning\): A surgical procedure form \('not available'\) with its code " +
            "'not available' holds this surgical site infection") -Because (
            'a form without any code reaches this message as readily as one with it, and the sentence ' +
            'has to read with the wording for a missing value in the code place too')
    }

    It 'summarizes the four surgical warnings for the header list' {
        $body = @'
cat(sR$problems[["66"]]$summary, sR$problems[["67"]]$summary, sR$problems[["68"]]$summary,
    sR$problems[["69"]]$summary, sep = "\n")
'@
        $summaries = (Invoke-ValidationReportSnippet $body) -split "`n"
        $summaries[0] | Should -BeExactly (
            'A surgical procedure is recorded with wound class I although one of its codes opens a tract.')
        $summaries[1] | Should -BeExactly (
            'A surgical procedure is placed by its approach codes alone, with no code placing the operation done through them.')
        $summaries[2] | Should -BeExactly (
            'A surgical procedure holds a code NeoIPC cannot group from the procedure''s codes.')
        $summaries[3] | Should -BeExactly (
            'A surgical procedure carries a percutaneous abdominal drainage, which is no surgical procedure.')
    }

    It 'routes the four surgical warnings to their problem detail' {
        $body = @'
cat(vapply(66L:69L, problem_primary_detail, integer(1)), sep = "|")
'@
        Invoke-ValidationReportSnippet $body | Should -BeExactly '38|38|38|38'
    }

    It 'summarizes rules 63 and 73 for the header list' {
        $body = @'
cat(sR$problems[["63"]]$summary, sR$problems[["73"]]$summary, sep = "\n")
'@
        $summaries = (Invoke-ValidationReportSnippet $body) -split "`n"
        $summaries[0] | Should -BeExactly (
            'The entries of one antibiotic substance together record more days than the patient days.')
        $summaries[1] | Should -BeExactly (
            'A patient record holds no birth weight although its gestational age is recorded.')
    }

    It 'summarizes the two department warnings for the header list' {
        $body = @'
cat(sR$problems[["64"]]$summary, sR$problems[["65"]]$summary, sep = "\n")
'@
        $summaries = (Invoke-ValidationReportSnippet $body) -split "`n"
        $summaries[0] | Should -BeExactly (
            'An event is recorded under a department other than the one its stay stands under.')
        $summaries[1] | Should -BeExactly (
            'A patient record stands under a department none of the patient''s stays stands under.')
    }

    It 'summarizes the three attribution warnings for the header list' {
        $body = @'
cat(sR$problems[["70"]]$summary, sR$problems[["71"]]$summary, sR$problems[["72"]]$summary, sep = "\n")
'@
        $summaries = (Invoke-ValidationReportSnippet $body) -split "`n"
        $summaries[0] | Should -BeExactly (
            'A second surgical procedure holds a surgical site infection in its follow-up window beside ' +
            'the one the infection is attributed to, so the record cannot say which operation opened the ' +
            'infected site.')
        $summaries[1] | Should -BeExactly (
            'Two or more surgical procedures of one date hold a surgical site infection in their ' +
            'follow-up windows together, so the surgical site infection rate counts it once.')
        $summaries[2] | Should -BeExactly (
            'A surgical procedure form holds a surgical site infection in its follow-up window although ' +
            'no surgical procedure takes it.')
    }

    It 'routes the two department warnings to their problem detail' {
        $body = @'
cat(vapply(c(64L, 65L), problem_primary_detail, integer(1)), sep = "|")
'@
        Invoke-ValidationReportSnippet $body | Should -BeExactly '40|40'
    }

    It 'routes the three attribution warnings to their problem detail' {
        $body = @'
cat(vapply(70L:72L, problem_primary_detail, integer(1)), sep = "|")
'@
        Invoke-ValidationReportSnippet $body | Should -BeExactly '41|41|41'
    }

    It 'routes the attribution warnings to the surgical forms'' solutions' {
        # Detail 41 sends the team to the surgery forms like detail 38: correct the record, reopen
        # for editing, complete again, delete a form that is no procedure — the same set.
        $body = @'
cat(identical(problem_detail_info$usedSolutions[[which(problem_detail_info$id == 41L)]],
              c(15L, 9L, 8L, 12L)))
'@
        Invoke-ValidationReportSnippet $body | Should -BeExactly 'TRUE'
    }

    It 'summarizes rule 54''s pair with both rules that supplant it' {
        $body = @'
cat(sR$problems[["54"]]$summary)
'@
        Invoke-ValidationReportSnippet $body | Should -BeExactly (
            'The same antibiotic substance is recorded in two substance entries; where its entries ' +
            'together record more days than the total antibiotic days or the patient days, rule 62 ' +
            'or 63 reports them instead.')
    }

    It 'routes rules 63 and 73 to 75 to their problem details' {
        $body = @'
cat(vapply(c(63L, 73L:75L), problem_primary_detail, integer(1)), sep = "|")
'@
        Invoke-ValidationReportSnippet $body | Should -BeExactly '30|39|42|43'
    }

    It 'includes the patient days detail wherever the substance entries detail appears' {
        # Problem detail 30 links to problem detail 10, which the report only prints when a
        # finding's usedDetails name it; every problem drawing on detail 30 has to name it too.
        $body = @'
hit <- vapply(problem_info$usedDetails, function(d) 30L %in% d, logical(1))
cat(all(vapply(problem_info$usedDetails[hit], function(d) 10L %in% d, logical(1))))
'@
        Invoke-ValidationReportSnippet $body | Should -BeExactly 'TRUE'
    }

    It 'carries problem detail 38 for the surgical warnings' {
        $detail = Get-Content -LiteralPath (
            Join-Path $repoRoot 'reports' 'Validation-Report' 'en' '_problem_detail_0038.Rmd') -Raw
        $detail | Should -Match (
            '### The Codes of a Surgical Procedure Leave a Question Open \{#sec-problem-details-38\}')
        $detail | Should -Match (
            'NeoIPC Surveillance groups a surgical procedure by the codes of the International ' +
            'Classification of Health Interventions \(ICHI\) recorded on its surgical procedure form:')
        $detail | Should -Match (
            'All four are warnings: the patient record stays in the analyses, ' +
            'and the message asks the team to look at the form\.')
        $detail | Should -Match (
            'The NeoIPC Surveillance Protocol rules an operation that opens a tract out of class I, ' +
            'and the full wound criteria decide whether it is class II, III, or IV')
        $detail | Should -Match (
            'no procedure group places it, NeoIPC has asked the partners what the code means, ' +
            'or its group depends on the procedure''s other codes or on what was done')
        $detail | Should -Match (
            'What is open is NeoIPC''s grouping of the code, not the code''s ICHI classification')
        $detail | Should -Match (
            'the codes name a laparoscopy, a thoracotomy, or a craniotomy')
        $detail | Should -Match (
            'see @sec-solution-15\), reopen it for editing if it is complete \(see @sec-solution-9\) ' +
            'and check the wound class and the codes against the operation that was done')
        $detail | Should -Match (
            'Correct a recording error where you find one; where the record is correct after all, ' +
            'tell the NeoIPC Surveillance support team what was done\.')
        $detail | Should -Match (
            'If you reopened the form, complete it again after the correction \(see @sec-solution-8\)\.')
        $detail | Should -Match (
            'If the form does not describe a surgical procedure at all, delete it \(see @sec-solution-12\)\.')
    }

    It 'carries problem detail 39 for the missing birth weight' {
        $detail = Get-Content -LiteralPath (
            Join-Path $repoRoot 'reports' 'Validation-Report' 'en' '_problem_detail_0039.Rmd') -Raw
        $detail | Should -Match (
            '### The Patient Record Lacks the Birth Weight \{#sec-problem-details-39\}')
        $detail | Should -Match (
            'falls outside every birth-weight range and is missing from the reports of those ' +
            'ranges, while the overall report and the reports of the gestational-age groups keep ' +
            'the patient')
        $detail | Should -Match (
            'The registration form of a site outside the NeoDeco trial requires a birth weight only ' +
            'where the gestational age is missing')
        $detail | Should -Match (
            'at a trial site the birth weight is required, and a record that lacks one reached the ' +
            'dataset around the form')
        $detail | Should -Match (
            'see @sec-solution-1\) and edit its profile \(see @sec-solution-17\)')
        $detail | Should -Match (
            'the patient stays in the surveillance')
    }

    It 'names the immediately-after-birth weight in the missing-birth-weight detail' {
        $detail = Get-Content -LiteralPath (
            Join-Path $repoRoot 'reports' 'Validation-Report' 'en' '_problem_detail_0039.Rmd') -Raw
        $detail | Should -Match (
            'enter the infant''s weight immediately after birth, for instance from the birth ' +
            'register or the delivery or transfer records')
        $detail | Should -Match (
            'where that weight is unknown, the NeoIPC Surveillance Protocol lets the treating ' +
            'physician estimate the birth weight')
        $detail | Should -Not -Match 'first measurement' -Because (
            'the first weight taken in the department can be a later one, which the Protocol''s ' +
            'definition of the birth weight excludes')
    }

    It 'carries problem detail 40 for the department warnings' {
        $detail = Get-Content -LiteralPath (
            Join-Path $repoRoot 'reports' 'Validation-Report' 'en' '_problem_detail_0040.Rmd') -Raw
        $detail | Should -Match (
            '### A Record Stands Under a Department Other Than Its Stay''s \{#sec-problem-details-40\}')
        $detail | Should -Match (
            'counts an infection, and its days, for the department of its stay wherever the ' +
            'record was recorded')
        $detail | Should -Match (
            'Both are warnings: nothing is removed from the analyses, the figures already stand ' +
            'under the department of the stay, and the message asks the team to look at where the ' +
            'record sits\.')
        $detail | Should -Match (
            'Either the event was recorded under the wrong department or the enrolment itself ' +
            'stands under the wrong one')
        $detail | Should -Match (
            'a record standing under the department of any one of the patient''s stays is left ' +
            'alone; what is reported is a record that no stay of the patient can explain')
        $detail | Should -Match (
            'tell the NeoIPC Surveillance support team which department is the right one, so the ' +
            'record can be placed under it\.')
    }

    It 'carries problem detail 41 for the attribution warnings' {
        $detail = Get-Content -LiteralPath (
            Join-Path $repoRoot 'reports' 'Validation-Report' 'en' '_problem_detail_0041.Rmd') -Raw
        $detail | Should -Match (
            '### The Record Cannot Say Which Operation Opened the Infected Site \{#sec-problem-details-41\}')
        $detail | Should -Match (
            'attributes each surgical site infection by date to the most recent surgical procedure of ' +
            'the patient''s record whose follow-up window holds the infection''s date')
        $detail | Should -Match (
            'an infection whose type the form does not record') -Because (
            'the 90-day window after an implant holds an infection of an unrecorded type as well')
        $detail | Should -Match (
            'A procedure recorded as a revision closes the windows of the procedures before it, its own ' +
            'date included in every window it closes') -Because (
            'a revision can leave an infection held by no open window although every form reads right, ' +
            'and an infection on the revision''s own date is still held by the earlier window')
        $detail | Should -Match (
            'opens a window of its own if a procedure group places it') -Because (
            'a revision no procedure group places closes windows without opening one')
        $detail | Should -Match (
            'All three are warnings: no record is removed and the figures stand as they are calculated')
        $detail | Should -Match (
            'Rule 70 reports a surgical site infection') -Because (
            'a reader who arrives from "Rule 70 (warning)" must find the paragraph that explains it')
        $detail | Should -Match (
            'Rule 71 reports a surgical site infection') -Because (
            'every rule''s paragraph opens with its number, not only two of the three')
        $detail | Should -Match (
            'The rate counts the infection only under the most recent procedure whose window holds it') -Because (
            'rule 70 reports one window holding the infection beside another, so the rate''s single ' +
            'placement must not read as the only window holding it')
        $detail | Should -Not -Match 'window holds it alone' -Because (
            '"holds it alone" describes a window no other window shares, which rule 70 reports the ' +
            'opposite of')
        $detail | Should -Match (
            'the record cannot tell which of the operations opened the infected site, which the ' +
            'definition of an organ/space surgical site infection needs to know\.')
        $detail | Should -Match (
            'counts the infection once, in the row of the procedures'' group where they share a group ' +
            'and otherwise in the overall row alone')
        $detail | Should -Match (
            'Rule 72 reports a surgical site infection')
        $detail | Should -Match (
            'a procedure that no procedure group places, dated on or after the most recent procedure ' +
            'whose window holds the infection, has voided the attribution') -Because (
            'the voiding procedure''s date stands against the most recent procedure whose window holds ' +
            'the infection, which is what the message''s own terms name it by')
        $detail | Should -Match (
            'the form describes; a recorded revision closed') -Because (
            'items that carry commas of their own are separated by semicolons, which the AMA Manual ' +
            'requires where a series is not simple')
        $detail | Should -Match (
            'which takes only the infection recorded as present at that surgery') -Because (
            'a procedure on the death date does take one infection, and it leaves the rate alone ' +
            'silently')
        $detail | Should -Match (
            'whether the infection was recorded as present at that surgery') -Because (
            'that item of the infection form is what the team checks when the form names a procedure ' +
            'on the death date')
        $detail | Should -Match (
            'leaves the surgical site infection rate alone while every other count that holds surgical ' +
            'site infections keeps it')
        $detail | Should -Match (
            'where the forms are right as recorded, the finding stands as a warning about what the ' +
            'record cannot tell')
        $detail | Should -Match (
            'see @sec-solution-15\), reopen it for editing if it is complete \(see @sec-solution-9\)')
        $detail | Should -Match (
            'If you reopened a form, complete it again after the correction \(see @sec-solution-8\)\.')
    }

    It 'gives rule 49''s sentence the days between the two infections' {
        $body = @'
cat(sR$problems[["49"]]$description, sR$problems[["49"]]$summary, sep = "\n")
'@
        $description, $summary = (Invoke-ValidationReportSnippet $body) -split "`n"
        $description | Should -Match ('Between the infection dated \{occurredAt\} and the patient''s ' +
            'last infection of the same type that stands as a new infection, dated ' +
            '\{occurredAt_previous\}, lie fewer than the 14 days the NeoIPC Surveillance Protocol ' +
            'requires between two such infections \(days between them: \{days_between\}\)\.') -Because (
            'the walk measures the interval to the previous infection that is itself no repeat, and ' +
            'the count in parentheses reads whatever it is, one day or none')
        $description | Should -Not -Match '\{days_between\} days\)' -Because (
            'the noun beside the number inside the parentheses prints as "1 days", where the ' +
            'antibiotic rules set the bare count inside and the noun outside')
        $description | Should -Not -Match 'is recorded after' -Because (
            'two infections of one date carry no after, and the rule reports the unconfirmed one of ' +
            'them, or the later-created of two alike')
        $summary | Should -Match ('recorded again fewer than 14 days from the patient''s last infection ' +
            'of the type that stood as a new one\.') -Because (
            'two infections of one date leave no after in the summary either, which shows beside ' +
            'the rule''s checkbox on its own')
        $body = @'
context <- tibble::tibble(occurredAt = as.Date("2024-01-16"),
                          occurredAt_previous = as.Date("2024-01-15"), days_between = 1L)
cat(problem_text(49L, context, sR), "\n", sep = "")
context <- tibble::tibble(occurredAt = as.Date("2024-01-16"),
                          occurredAt_previous = as.Date("2024-01-16"), days_between = 0L)
cat(problem_text(49L, context, sR))
'@
        $oneDay, $noDay = (Invoke-ValidationReportSnippet $body) -split "`n"
        $oneDay | Should -Match ('^\* Rule 49: Between the infection dated .+ and the patient''s last ' +
            'infection of the same type that stands as a new infection, dated .+, lie fewer than the ' +
            '14 days the NeoIPC Surveillance Protocol requires between two such infections ' +
            '\(days between them: 1\)\. See @sec-problem-details-27\.') -Because (
            'a one-day interval reads as one day, not as "1 days"')
        $noDay | Should -Match '\* Rule 49: .+\(days between them: 0\)\. See @sec-problem-details-27\.' -Because (
            'two infections of one date give the count 0, and the sentence says neither stands after ' +
            'the other')
    }

    It 'writes the 14-day detail as the validation now walks the patient''s infections' {
        $detail = Get-Content -LiteralPath (
            Join-Path $repoRoot 'reports' 'Validation-Report' 'en' '_problem_detail_0027.Rmd') -Raw
        $detail | Should -Match (
            'dated fewer than 14 days after that patient''s last infection of the same type that ' +
            'itself stands as a new infection')
        $detail | Should -Match 'the message names the one no microbiological test confirmed' -Because (
            'infections of one date are ordered by confirmation, and the unconfirmed one fails')
        $detail | Should -Match 'a form the message names opens no new interval'
        $detail | Should -Match (
            'opens no new interval: the next infection of the type is measured ' +
            'against the same previous infection\.') -Because (
            'the sentence opens with the rule so the reader learns the consequence first')
        $detail | Should -Match 'a new infectious agent isolated in the same organ system' -Because (
            'what causes an infection is an infectious agent, which may be neither a pathogen nor an ' +
            'organism')
        $detail | Should -Not -Match 'pathogen|organism' -Because (
            'the report''s own term is infectious agent')
        $detail | Should -Not -Match 'either may carry the message' -Because (
            'a tie on the date is decided, not left to chance')
    }

    It 'says what the note on warnings holds now: warnings remove nothing, and not every error removes the patient' {
        $note = Invoke-ValidationReportSnippet 'cat(sR$problems_warning_note)'
        $note | Should -Match 'so the validation removes nothing because of it\.'
        $note | Should -Match (
            'the messages of rules 19, 29, 30, 33, 34, 37, 38, and 49 remove only the infection they report') -Because (
            'the labels beside the note print rule numbers, and "only" says that the patient record is kept')
        $note | Should -Not -Match 'on its own' -Because (
            'an infection that the analyses "leave out on its own" can be read as one left out by itself, ' +
            'without anyone''s doing')
        $note | Should -Match 'while the patient record stays; the other messages remove the patient record itself\.' -Because (
            'the errors that report an infection the analyses leave out on its own remove that ' +
            'infection, not the patient')
        $note | Should -Not -Match 'unlike the other problems'
        $note | Should -Match (
            'An enrolment that is still open stays out of the analyses until its surveillance has ' +
            'ended, warning or not\.')
    }

    It 'takes the patient days into problem detail 30' {
        $detail = (Get-Content -LiteralPath (
            Join-Path $repoRoot 'reports' 'Validation-Report' 'en' '_problem_detail_0030.Rmd') -Raw) -replace '\s+', ' '
        $detail | Should -Match 'Five messages report a violation of these rules' -Because (
            'rule 63 adds the sum of a substance''s entries above the patient days to the shapes ' +
            'this detail explains, beside the sum above the total antibiotic days')
        $detail | Should -Match (
            'so their message is no warning: either a course was entered twice, an entry records too ' +
            'many days, or the days they are judged against are too few')
        $detail | Should -Match (
            'the stored number can be too low even though every date on the form is right, and ' +
            'another message reports such a number')
        $detail | Should -Match (
            'When the record also carries the message on the stored patient days, correct the ' +
            'patient days first \(see @sec-problem-details-10\)')
    }

    It 'lists a problem detail for every rule whose sentences the resources carry' {
        $body = @'
missing <- setdiff(as.integer(names(sR$problems)), problem_info$id)
cat(if (length(missing) == 0L) "ok" else paste("no detail for", paste(missing, collapse = ", ")))
'@
        Invoke-ValidationReportSnippet $body | Should -BeExactly 'ok'
    }

    It 'starts each problem with its rule number' {
        $body = @'
context <- tibble::tibble(sec_bsi = factor("0", levels = c("1", "0", "-1")), organisms = 2L)
cat(problem_text(55L, context, sR))
'@
        Invoke-ValidationReportSnippet $body | Should -Match '^\* Rule 55: The secondary bloodstream infection item'
    }

    It 'labels a problem a warning found as a warning, and only such a problem' {
        $body = @'
warnings <- c(43L, 44L, 54L)
context <- tibble::tibble(substance_code = "J01CA04", substance = "Amoxicillin", index = 1L,
  index_other = 2L, days = 3L, days_other = 4L, ab_days = 9L, substance_days = 7L)
cat(problem_text(54L, context, sR, warning_rule_ids = warnings))
cat("\n")
context <- tibble::tibble(substance_code = "J01CA04", substance = "Amoxicillin",
  substance_days = 7L, ab_days = 5L)
cat(problem_text(62L, context, sR, warning_rule_ids = warnings))
'@
        $warningLine, $errorLine = (Invoke-ValidationReportSnippet $body) -split "`n"
        $warningLine | Should -Match '^\* Rule 54 \(warning\): The antibiotic substance Amoxicillin'
        $errorLine | Should -Match '^\* Rule 62: The antibiotic substance Amoxicillin'
    }

    It 'keeps a translated label that starts with an ordinal from opening a list' {
        $body = @'
sR$problem_rule_label <- "{rule}. kural:"
sR$validation_exceptions$rule_records <- "{rule}) kural – {kind} ({count})"
context <- tibble::tibble(sec_bsi = factor("0", levels = c("1", "0", "-1")), organisms = 2L)
cat(problem_text(55L, context, sR))
cat("\n")
summary <- tibble::tibble(
  rule_id = 54L, record_kind = factor("enrollments", levels = c("patients", "enrollments", "events")),
  n_flagged = 0L, n_exempted = 2L)
cat(validation_exception_overview("applied", NULL, summary, sR)[[2]])
'@
        $finding, $overview = (Invoke-ValidationReportSnippet $body) -split "`n"
        $finding | Should -Match '^\* 55\\\. kural: The secondary'
        $overview | Should -Match '^54\\\) kural'
    }

    It 'escapes each list marker a line can start with, and nothing else: <Line>' -ForEach @(
        @{ Line = '54. kural'; Expected = '54\. kural' }
        @{ Line = '54) kural'; Expected = '54\) kural' }
        @{ Line = '(54) kural'; Expected = '\(54) kural' }
        @{ Line = '(iv) kural'; Expected = '\(iv) kural' }
        @{ Line = '#. kural'; Expected = '#\. kural' }
        @{ Line = '(#) kural'; Expected = '\(#) kural' }
        @{ Line = '(@) kural'; Expected = '\(@) kural' }
        @{ Line = '@note. kural'; Expected = '@note\. kural' }
        @{ Line = '- kural'; Expected = '\- kural' }
        @{ Line = '+ kural'; Expected = '\+ kural' }
        @{ Line = '* kural'; Expected = '\* kural' }
        @{ Line = '**Rule 54:** kural'; Expected = '**Rule 54:** kural' }
        @{ Line = '(see below) kural'; Expected = '(see below) kural' }
        @{ Line = '-5 kural'; Expected = '-5 kural' }
    ) {
        Invoke-ValidationReportSnippet "cat(escape_leading_list_marker('$Line'))" | Should -BeExactly $Expected
    }

    It 'reads the upload time the service passes, and the ISO 8601 forms its documentation names: <Value>' -ForEach @(
        @{ Value = '2026-09-30T14:03:00Z'; Expected = '2026-09-30 14:03:00' }
        @{ Value = '2026-09-30T14:03:00.1234567Z'; Expected = '2026-09-30 14:03:00' }
        @{ Value = '2026-09-30T16:03:00+02:00'; Expected = '2026-09-30 14:03:00' }
        @{ Value = '2026-09-30T16:03:00+0200'; Expected = '2026-09-30 14:03:00' }
        @{ Value = 'the day before yesterday'; Expected = 'NA' }
        @{ Value = '2026/09/30 14:03:00'; Expected = 'NA' }
        @{ Value = '26-09-30 14:03:00'; Expected = 'NA' }
        @{ Value = '2026-09-30T14:03:00'; Expected = 'NA' }
        @{ Value = '2026-09-30T14:03Z'; Expected = 'NA' }
        @{ Value = '2026-09-30T14:03:00Z and more'; Expected = 'NA' }
        @{ Value = '2026-02-30T14:03:00Z'; Expected = 'NA' }
    ) {
        Invoke-ValidationReportSnippet "cat(format(validation_exception_upload_time('$Value'), '%Y-%m-%d %H:%M:%S'))" |
            Should -BeExactly $Expected
    }

    It 'derives the exception list''s state from the parameters: <Case>' -ForEach @(
        @{ Case = 'a list switched off'; Apply = 'FALSE'; File = '"list.csv"'; Uploaded = 'NULL'
           Expected = 'switched_off|FALSE|-' }
        @{ Case = 'the upload time alone, switched off'; Apply = 'FALSE'; File = 'NULL'
           Uploaded = '"2026-09-30T14:03:00Z"'; Expected = 'switched_off|FALSE|-' }
        @{ Case = 'switched off without a list'; Apply = 'FALSE'; File = 'NULL'; Uploaded = 'NULL'
           Expected = 'none|FALSE|-' }
        @{ Case = 'an upload time without a list'; Apply = 'TRUE'; File = 'NULL'
           Uploaded = '"2026-09-30T14:03:00Z"'; Expected = 'none|FALSE|-' }
        @{ Case = 'a list applied'; Apply = 'TRUE'; File = '"list.csv"'; Uploaded = 'NULL'
           Expected = 'applied|TRUE|the keys' }
    ) {
        $body = @"
read <- FALSE
state <- validation_exception_state($Apply, $File, $Uploaded, function(path) {
  read <<- TRUE
  list(list = "the list", keys = "the keys")
})
cat(state`$state, read, if (is.null(state`$keys)) "-" else state`$keys, sep = "|")
"@
        Invoke-ValidationReportSnippet $body | Should -BeExactly $Expected
    }

    It 'skips a list neoipcr refuses, with the refusal, and lets any other error through' {
        $body = @'
refused <- validation_exception_state(TRUE, "list.csv", NULL, function(path)
  rlang::abort("The list is refused.", class = "neoipcr_invalid_exception_list"))
cat(refused$state, refused$refusal, sep = "|")
cat("\n")
failed <- tryCatch(
  validation_exception_state(TRUE, "list.csv", NULL, function(path) stop("A defect.")),
  error = function(cnd) paste("error:", conditionMessage(cnd)))
cat(if (is.character(failed)) failed else failed$state)
'@
        $refused, $failed = (Invoke-ValidationReportSnippet $body) -split "`n"
        $refused | Should -BeExactly 'unusable|The list is refused.'
        $failed | Should -BeExactly 'error: A defect.'
    }

    It 'counts the list as having exempted records only where a rule exempted one' {
        $body = @'
cat(validation_exceptions_exempted(NULL),
    validation_exceptions_exempted(tibble::tibble(rule_id = c(3L, NA), n_exempted = c(0L, 2L))),
    validation_exceptions_exempted(tibble::tibble(rule_id = c(3L, NA), n_exempted = c(1L, 1L))),
    sep = "|")
'@
        Invoke-ValidationReportSnippet $body | Should -BeExactly 'FALSE|FALSE|TRUE'
    }

    It 'lists in the header the upload date, then the records an applied exception list exempted, in rule order' {
        $body = @'
summary <- tibble::tibble(
  rule_id     = c(56L, 3L, 54L, 12L, NA_integer_),
  record_kind = factor(c("patients", "enrollments", "enrollments", "events", "patients"),
                       levels = c("patients", "enrollments", "events")),
  n_flagged   = c(0L, 1L, 0L, 0L, 1L),
  n_exempted  = c(1L, 0L, 2L, 3L, 2L))
cat(validation_exception_overview(
  "applied", validation_exception_upload_time("2026-09-30T14:03:00Z"), summary, sR), sep = "\n")
'@
        $lines = (Invoke-ValidationReportSnippet $body) -split "`n"
        $lines.Count | Should -Be 5
        $lines[0] | Should -Match '^List uploaded on \S'
        $lines[1] | Should -BeExactly 'Applied; records exempted:'
        # In rule order, each with the label of the records its rule concerns; a rule that exempted
        # nothing gets no line, and the totals row is not a rule.
        $lines[2] | Should -Match '^Rule 12 \S Forms \(3\)$'
        $lines[3] | Should -Match '^Rule 54 \S Patient admissions \(2\)$'
        $lines[4] | Should -Match '^Rule 56 \S Patient records \(1\)$'
    }

    It 'states in the header why no exception list was applied: <State>' -ForEach @(
        @{ State = 'none'; Expected = 'No exception list' }
        @{ State = 'switched_off'; Expected = 'Not applied; an administrator rendered this report without the exception list' }
        @{ State = 'unusable'; Expected = 'Not applied; the list could not be read or applied to these departments' }
    ) {
        Invoke-ValidationReportSnippet "cat(validation_exception_overview('$State', NULL, NULL, sR))" |
            Should -BeExactly $Expected
    }

    It 'gives the upload date of a list the report speaks of, and none without a list: <State>' -ForEach @(
        @{ State = 'switched_off'; Count = 2 }
        @{ State = 'unusable'; Count = 2 }
        @{ State = 'none'; Count = 1 }
    ) {
        $body = "cat(validation_exception_overview('$State', validation_exception_upload_time('2026-09-30T14:03:00Z'), NULL, sR), sep = '\n')"
        $lines = (Invoke-ValidationReportSnippet $body) -split "`n"
        $lines.Count | Should -Be $Count
        $lines[0] | Should -Match $(if ($Count -eq 2) { '^List uploaded on \S' } else { '^No exception list$' })
    }

    It 'says in the header that an applied exception list exempted nothing' {
        $body = @'
summary <- tibble::tibble(
  rule_id = NA_integer_,
  record_kind = factor("patients", levels = c("patients", "enrollments", "events")),
  n_flagged = 1L, n_exempted = 0L)
cat(validation_exception_overview("applied", NULL, summary, sR))
'@
        Invoke-ValidationReportSnippet $body | Should -BeExactly 'Applied; no record exempted'
    }

    It 'links the hint on requesting an exception to an email asking for the department, the patient, the enrolment, the form, and the rule' {
        $text = Invoke-ValidationReportSnippet 'cat(exception_request_hint(sR, "support@example.org"))'
        $text | Should -MatchExactly ('\[support email address\]\(mailto:support@example\.org\?' +
            'subject=Request%20for%20a%20validation%20exception&body=Dear%20')
        # Reserved characters are encoded, and every line break as RFC 6068 requires.
        $text | Should -MatchExactly 'team%2C%0D%0APlease%20consider'
        $text | Should -MatchExactly '%0D%0ADepartment%3A%0D%0A'
        $text | Should -MatchExactly '%0D%0AAdmission%20date%20of%20the%20enrolment%3A%0D%0A'
        $text | Should -MatchExactly '%0D%0ARule%20number%3A%0D%0A'
        $text | Should -Not -MatchExactly '(?<!%0D)%0A'
        $text | Should -Match 'naming the department, the patient''s NeoIPC-ID'
        $text | Should -Match 'as long as the patient''s NeoIPC-ID and the dates'
    }

    It 'encodes a percent sign in an email field that already reads as an escape' {
        Invoke-ValidationReportSnippet 'cat(mailto_encode("50%20 off\nnext"))' |
            Should -BeExactly '50%2520%20off%0D%0Anext'
    }

    It 'tables the unused exception records, values escaped, and says why there is nothing to list' {
        $body = @'
usage <- tibble::tibble(
  RULE_ID           = c(3L, 12L, 1L, 25L),
  NEOIPC_PATIENT_ID = c("PAT_1", "PAT|2", "PAT_9", "PAT_4"),
  ENROLMENT_DATE    = as.Date(c("2024-01-01", "2024-01-01", NA, "2024-01-01")),
  EVENT_TYPE        = c(NA, "bsi", NA, NA),
  EVENT_DATE        = as.Date(c(NA, "2024-01-06", NA, NA)),
  DEPARTMENT_CODE   = "DEPT_1",
  matched           = c(TRUE, TRUE, FALSE, TRUE),
  n_exempted        = c(1L, 0L, 0L, NA))
cat(unused_validation_exceptions_markdown("applied", usage, sR), sep = "\n")
cat("\n=====\n")
cat(unused_validation_exceptions_markdown("switched_off", NULL, sR), sep = "\n")
cat("\n=====\n")
cat(unused_validation_exceptions_markdown("unusable", NULL, sR), sep = "\n")
cat("\n=====\n")
cat(unused_validation_exceptions_markdown("applied", usage[0, ], sR), sep = "\n")
cat("\n=====\n")
cat(unused_validation_exceptions_markdown("applied", usage[usage$n_exempted %in% 1L, ], sR), sep = "\n")
cat("\n=====\n")
cat(unused_validation_exceptions_markdown(
  "applied", usage[, names(usage) != "DEPARTMENT_CODE"], sR), sep = "\n")
'@
        $applied, $switchedOff, $unusable, $noRecords, $noneUnused, $noCodes =
            (Invoke-ValidationReportSnippet $body) -split '====='
        $applied | Should -Match '## Unused Validation Exceptions \{\.unnumbered\}'
        # The record that exempted one is not listed, nor the matched one whose rule the render did not
        # run; the other two are, with their outcome.
        $applied | Should -Not -Match 'PAT\\_1'
        $applied | Should -Not -Match 'PAT\\_4'
        $applied | Should -Not -Match '\| NA \|'
        $applied | Should -MatchExactly '\| 12 \| DEPT\\_1 \| PAT\\\|2 \|.*\| BSI \|.*\| Exempts nothing \|'
        $applied | Should -MatchExactly '\| 1 \| DEPT\\_1 \| PAT\\_9 \| not available \|.*\| Matches no record \|'
        $switchedOff | Should -Match 'No validation exception list was applied to this report'
        $unusable | Should -Match 'could not be read or applied to the departments of this report'
        $noRecords | Should -Match 'holds no record for the departments of this report'
        $noneUnused | Should -Match 'matches a record in their data'
        # A list without department codes is kept whole, so its records could be other departments'.
        $noCodes | Should -Match 'does not name the department of its records'
        $noCodes | Should -Not -Match 'PAT'
    }

    It 'gives Pandoc the appendix as a table of seven columns, the widest for the codes' -Skip:(-not $hasPandoc) {
        $body = @'
usage <- tibble::tibble(
  RULE_ID = 1L, NEOIPC_PATIENT_ID = "PAT|9", ENROLMENT_DATE = as.Date(NA), EVENT_TYPE = NA_character_,
  EVENT_DATE = as.Date(NA), DEPARTMENT_CODE = "DEPT_1", matched = FALSE, n_exempted = NA_integer_)
cat(unused_validation_exceptions_markdown("applied", usage, sR), sep = "\n")
'@
        $markdown = Invoke-ValidationReportSnippet $body
        $native = ($markdown | & pandoc -f markdown -t native 2>&1) -join "`n"
        $widths = [regex]::Matches($native, 'ColWidth ([0-9.e-]+)') | ForEach-Object { [double]$_.Groups[1].Value }
        $widths.Count | Should -Be 7
        # Rule, Department, NeoIPC-ID, Admission date, Form, Form date, Outcome.
        $widths[1] | Should -BeGreaterThan $widths[0]
        $widths[2] | Should -BeGreaterThan $widths[4]
        $native | Should -Match 'Str "PAT\|9"'
    }

    It 'falls back to the missing-value string for a code the label map does not carry' {
        $body = @'
context <- tibble::tibble(sec_bsi = factor("9", levels = c("9")), organisms = 2L)
cat(problem_text(55L, context, sR))
'@
        Invoke-ValidationReportSnippet $body | Should -Match "item is 'not available', but the number"
    }

    It 'leaves the quotation marks of a translated label to smart typography, and escapes a typed value''s' {
        # A label and the missing-value string are the report's own wording, set like the sentence
        # around them; a name is whatever someone typed, kept as typed.
        $body = @'
sR$secondary_bsi_items$absent <- "it's \"no\""
sR$missing_value <- "isn't \"known\""
cat(
  problem_text(55L, tibble::tibble(sec_bsi = factor("0", levels = c("1", "0", "-1")), organisms = 2L), sR),
  problem_text(52L, tibble::tibble(index = 2L, substance_code = NA_character_, substance = NA_character_,
                                   days = 5L), sR),
  problem_text(20L, tibble::tibble(index = 1L, secondary_bsi = FALSE, name = "it's \"x\""), sR),
  sep = "\n")
'@
        $lines = (Invoke-ValidationReportSnippet $body) -split "`n"
        $lines[0] | Should -Match ([regex]::Escape(@'
item is 'it's "no"', but the number
'@))
        $lines[1] | Should -Match ([regex]::Escape(@'
the substance is isn't "known" and its days are 5
'@))
        $lines[2] | Should -Match ([regex]::Escape(@'
('it\'s \"x\"')
'@))
    }

    It 'gives a translated label the typographic quotation marks of the sentence around it' -Skip:(-not $hasPandoc) {
        # Pandoc reads the finding's bullet as the report does; a label escaped in full would keep its
        # straight marks. The entities are decoded so the check does not depend on how a Pandoc version
        # spells them.
        $body = @'
sR$secondary_bsi_items$absent <- "it's \"no\""
cat(problem_text(55L, tibble::tibble(sec_bsi = factor("0", levels = c("1", "0", "-1")), organisms = 2L), sR))
'@
        $markdown = Invoke-ValidationReportSnippet $body
        $html = ($markdown | & pandoc -f markdown -t html --ascii --wrap=none 2>&1) -join "`n"
        [System.Net.WebUtility]::HtmlDecode($html) |
            Should -Match ([regex]::Escape("item is `u{2018}it`u{2019}s `u{201C}no`u{201D}`u{2019}, but the number"))
    }
}

Describe 'The address the Validation Report links its patients to' -Skip:(-not $env:CI -and -not (Get-Command Rscript -ErrorAction SilentlyContinue)) -ForEach @(@{
    # Each value is an R expression, so a value that is not a string can be given as well. Withheld,
    # an R expression too, names the parts of the value a refusal must not repeat any more than the
    # value itself: its host and any user name or password it carries.
    Accepted = @(
        @{ Case = 'a host alone'; Value = '"https://neoipc.example.org"'
           Expected = 'https://neoipc.example.org/dhis-web-tracker-capture/index.html' }
        @{ Case = 'a port'; Value = '"http://localhost:8080"'
           Expected = 'http://localhost:8080/dhis-web-tracker-capture/index.html' }
        @{ Case = 'a context path'; Value = '"https://neoipc.example.org/dhis"'
           Expected = 'https://neoipc.example.org/dhis/dhis-web-tracker-capture/index.html' }
        @{ Case = 'trailing slashes'; Value = '"https://neoipc.example.org/dhis//"'
           Expected = 'https://neoipc.example.org/dhis/dhis-web-tracker-capture/index.html' }
        @{ Case = 'an upper-case scheme'; Value = '"HTTPS://neoipc.example.org"'
           Expected = 'HTTPS://neoipc.example.org/dhis-web-tracker-capture/index.html' }
        @{ Case = 'a host with an underscore'; Value = '"http://dhis2_web:8080/dhis"'
           Expected = 'http://dhis2_web:8080/dhis/dhis-web-tracker-capture/index.html' }
        @{ Case = 'an IPv4 address'; Value = '"http://192.0.2.10:8080"'
           Expected = 'http://192.0.2.10:8080/dhis-web-tracker-capture/index.html' }
        @{ Case = 'a percent-encoded path segment'; Value = '"https://neoipc.example.org/caf%C3%A9"'
           Expected = 'https://neoipc.example.org/caf%C3%A9/dhis-web-tracker-capture/index.html' }
    )
    Refused = @(
        @{ Case = 'an empty query'; Value = '"https://neoipc.example.org/dhis?"'
           Withheld = '"neoipc.example.org"'; Defect = 'query or a fragment' }
        @{ Case = 'an empty fragment'; Value = '"https://neoipc.example.org/dhis#"'
           Withheld = '"neoipc.example.org"'; Defect = 'query or a fragment' }
        @{ Case = 'a query'; Value = '"https://neoipc.example.org/dhis?a=1"'
           Withheld = '"neoipc.example.org"'; Defect = 'query or a fragment' }
        @{ Case = 'a fragment'; Value = '"https://neoipc.example.org/dhis#top"'
           Withheld = '"neoipc.example.org"'; Defect = 'query or a fragment' }
        @{ Case = 'a single slash after the scheme'; Value = '"https:/neoipc.example.org/dhis"'
           Withheld = '"neoipc.example.org"'; Defect = 'does not begin with' }
        @{ Case = 'no scheme'; Value = '"neoipc.example.org/dhis"'
           Withheld = '"neoipc.example.org"'; Defect = 'does not begin with' }
        @{ Case = 'the ftp scheme'; Value = '"ftp://admin:secret@neoipc.example.org/"'
           Withheld = 'c("admin", "secret", "neoipc.example.org")'; Defect = 'does not begin with' }
        @{ Case = 'the javascript scheme'; Value = '"javascript:alert(1)"'
           Withheld = '"alert(1)"'; Defect = 'does not begin with' }
        @{ Case = 'an IPv6 literal'; Value = '"http://[::1]:8080/dhis"'
           Withheld = '"::1"'; Defect = 'bracketed literal' }
        @{ Case = 'a parenthesis in the path'; Value = '"https://neoipc.example.org/a)b"'
           Withheld = '"neoipc.example.org"'; Defect = 'path with a character' }
        @{ Case = 'a lone percent sign'; Value = '"https://neoipc.example.org/100%"'
           Withheld = '"neoipc.example.org"'; Defect = 'path with a character' }
        @{ Case = 'a space in the path'; Value = '"https://neoipc.example.org/my dhis"'
           Withheld = '"neoipc.example.org"'; Defect = 'whitespace' }
        @{ Case = 'surrounding whitespace'; Value = '" https://neoipc.example.org\n"'
           Withheld = '"neoipc.example.org"'; Defect = 'whitespace' }
        @{ Case = 'a user name and password'; Value = '"https://admin:district@neoipc.example.org/dhis"'
           Withheld = 'c("admin", "district", "neoipc.example.org")'; Defect = 'an `@`' }
        @{ Case = 'a password with a number sign'; Value = '"https://admin:S3cret#1@neoipc.example.org/dhis"'
           Withheld = 'c("admin", "S3cret#1", "neoipc.example.org")'; Defect = 'an `@`' }
        @{ Case = 'a password with a slash'; Value = '"https://admin:s3/cret@neoipc.example.org/"'
           Withheld = 'c("admin", "s3/cret", "neoipc.example.org")'; Defect = 'an `@`' }
        @{ Case = 'a password with a question mark'; Value = '"https://admin:s3?cret@neoipc.example.org/"'
           Withheld = 'c("admin", "s3?cret", "neoipc.example.org")'; Defect = 'an `@`' }
        @{ Case = 'a password with a space'; Value = '"https://admin:s3 cret@neoipc.example.org/"'
           Withheld = 'c("admin", "s3 cret", "neoipc.example.org")'; Defect = 'whitespace' }
        @{ Case = 'an at sign in the path'; Value = '"https://neoipc.example.org/a@b"'
           Withheld = '"neoipc.example.org"'; Defect = 'an `@`' }
        @{ Case = 'port 0'; Value = '"https://neoipc.example.org:0/dhis"'
           Withheld = '"neoipc.example.org"'; Defect = 'port that is not' }
        @{ Case = 'port 65536'; Value = '"https://neoipc.example.org:65536/dhis"'
           Withheld = '"neoipc.example.org"'; Defect = 'port that is not' }
        @{ Case = 'a colon without a port'; Value = '"https://neoipc.example.org:/dhis"'
           Withheld = '"neoipc.example.org"'; Defect = 'port that is not' }
        @{ Case = 'no host'; Value = '"https:///dhis"'; Defect = 'names no host' }
        @{ Case = 'a host outside ASCII'; Value = '"https://bücher.example/dhis"'
           Withheld = '"bücher.example"'; Defect = 'host that is not' }
        @{ Case = 'two values'; Value = 'c("https://a.example.org", "https://b.example.org")'
           Withheld = 'c("a.example.org", "b.example.org")'; Defect = 'not a single text value' }
        @{ Case = 'an empty sequence'; Value = 'list()'; Defect = 'not a single text value' }
        @{ Case = 'a number'; Value = '8080'; Withheld = '"8080"'; Defect = 'not a single text value' }
        @{ Case = 'a logical'; Value = 'TRUE'; Defect = 'not a single text value' }
        @{ Case = 'a missing value'; Value = 'NA_character_'; Defect = 'not a single text value' }
    )
    # Without a public address, the links start from the address the data is read from.
    FallbackAccepted = @(
        @{ Case = '/api'; Connection = 'https://data.example.org/api'
           Expected = 'https://data.example.org/dhis-web-tracker-capture/index.html' }
        @{ Case = '/api/'; Connection = 'https://data.example.org/api/'
           Expected = 'https://data.example.org/dhis-web-tracker-capture/index.html' }
        @{ Case = '/api//'; Connection = 'https://data.example.org/api//'
           Expected = 'https://data.example.org/dhis-web-tracker-capture/index.html' }
        @{ Case = '/dhis/api'; Connection = 'https://data.example.org/dhis/api'
           Expected = 'https://data.example.org/dhis/dhis-web-tracker-capture/index.html' }
        @{ Case = 'no path'; Connection = 'http://localhost:8080'
           Expected = 'http://localhost:8080/dhis-web-tracker-capture/index.html' }
        @{ Case = 'a host named api'; Connection = 'https://api'
           Expected = 'https://api/dhis-web-tracker-capture/index.html' }
        @{ Case = 'an empty public address'; Public = '""'; Connection = 'https://data.example.org/api'
           Expected = 'https://data.example.org/dhis-web-tracker-capture/index.html' }
    )
    # Withheld names the parts of the connection address a refusal must not repeat any more than the
    # address itself: the base the fallback derives from it where the path is `/api`, and its host.
    FallbackRefused = @(
        @{ Case = 'an IPv6 literal'; Connection = 'http://[fd00::1]:8080/api'
           Withheld = 'c("http://[fd00::1]:8080", "fd00::1")'; Defect = 'bracketed literal' }
        @{ Case = 'a host outside ASCII'; Connection = 'https://bücher.example/api'
           Withheld = 'c("https://bücher.example", "bücher.example")'; Defect = 'host that is not' }
        @{ Case = 'a query'; Connection = 'https://data.example.org/api?a=1'
           Withheld = 'c("https://data.example.org", "data.example.org")'; Defect = 'query or a fragment' }
    )
}) {

    BeforeAll {
        # Every case runs in one R process, which prints a tab-separated line for each: its key, then
        # `ok` and the base the links start from, or the class of the condition raised, whether its
        # message repeats the value, the value trimmed, the connection address, or one of the parts
        # withheld, whether it names `dhis2PublicBaseUrl`, whether it says the address is the one the
        # data is read from, whether it states the defect, and the defect.
        $runner = @'
run_case <- function(key, value, connection, withheld = NULL) {
  outcome <- tryCatch(
    c("ok", get_tracker_capture_base(value, list(base_url = connection))),
    neoipc_invalid_dhis2_public_base_url = function(cnd) {
      message <- conditionMessage(cnd)
      given <- if (is.character(value)) value[!is.na(value)]
      withheld <- c(given, trimws(given), connection, withheld)
      c(class(cnd)[1],
        any(vapply(withheld[nzchar(withheld)], grepl, logical(1), x = message, fixed = TRUE)),
        grepl("dhis2PublicBaseUrl", message, fixed = TRUE),
        grepl("address the data is read from", message, fixed = TRUE),
        grepl(cnd$defect, message, fixed = TRUE),
        cnd$defect)
    },
    error = function(cnd) c("unclassed", class(cnd)[1]))
  cat(key, outcome, sep = "\t")
  cat("\n")
}
'@
        # A refusal of a value given does not repeat the connection address either, nor the base the
        # fallback would derive from it, nor its host.
        $connection = 'https://data.example.org/api'
        $connectionParts = '"https://data.example.org", "data.example.org"'
        $calls = @(
            foreach ($case in @($Accepted) + @($Refused)) {
                "run_case(`"given:$($case.Case)`", $($case.Value), `"$connection`", " +
                    "c($connectionParts, $($case.Withheld ?? 'NULL')))"
            }
            foreach ($case in @($FallbackAccepted) + @($FallbackRefused)) {
                "run_case(`"fallback:$($case.Case)`", $($case.Public ?? 'NULL'), `"$($case.Connection)`", " +
                    "$($case.Withheld ?? 'NULL'))"
            })
        $results = @{}
        foreach ($line in (Invoke-ReportSnippet -Report 'Validation-Report' -Body ((@($runner) + $calls) -join "`n")) -split "`n") {
            $fields = $line -split "`t"
            if ($fields.Count -ge 2) { $results[$fields[0]] = $fields[1..($fields.Count - 1)] }
        }
    }

    It 'takes a public address with <Case> as it stands, less trailing slashes' -ForEach $Accepted {
        $results["given:$Case"] -join '|' | Should -BeExactly "ok|$Expected"
    }

    It 'refuses a public address with <Case>, without repeating it' -ForEach $Refused {
        $outcome = $results["given:$Case"]
        $outcome[0] | Should -BeExactly 'neoipc_invalid_dhis2_public_base_url'
        $outcome[1..4] -join '|' | Should -BeExactly 'FALSE|TRUE|FALSE|TRUE' -Because (
            'a refusal names the parameter and states the defect but never repeats the value or any part of it')
        $outcome[5] | Should -Match ([regex]::Escape($Defect))
    }

    It 'links to the address the data is read from, less a trailing /api, for a connection with <Case>' -ForEach $FallbackAccepted {
        $results["fallback:$Case"] -join '|' | Should -BeExactly "ok|$Expected"
    }

    It 'refuses a connection address with <Case> as the base, naming dhis2PublicBaseUrl instead' -ForEach $FallbackRefused {
        $outcome = $results["fallback:$Case"]
        $outcome[0] | Should -BeExactly 'neoipc_invalid_dhis2_public_base_url'
        $outcome[1..4] -join '|' | Should -BeExactly 'FALSE|TRUE|TRUE|TRUE' -Because (
            'a refusal of the connection address names the parameter to give instead and states the ' +
            'defect but never repeats the address or any part of it')
        $outcome[5] | Should -Match ([regex]::Escape($Defect))
    }
}

Describe 'The public address Build-ValidationReport.ps1 refuses itself' {

    BeforeAll {
        $wrapper = Join-Path $repoRoot 'scripts' 'Build-ValidationReport.ps1'

        # The message the wrapper stops with for a public address. The token is malformed, so the
        # authentication stops the wrapper before it reads or writes anything; a refusal therefore
        # comes back only when the address is checked before the authentication.
        function Get-WrapperRefusal {
            param([string]$Value)
            try {
                & $wrapper -Combined -WhatIf -Token 'not-a-token' -Dhis2PublicBaseUrl $Value
            } catch {
                $_.Exception.Message
            }
        }
    }

    It 'refuses a value with <Case> before it authenticates, without repeating the value or any part of it' -ForEach @(
        @{ Case = 'a trailing line feed'; Value = "https://neoipc.example.org/dhis`n" }
        @{ Case = 'a trailing carriage return and line feed'; Value = "https://neoipc.example.org/dhis`r`n" }
        @{ Case = 'a carriage return'; Value = "https://neoipc.example.org/dhis`rx" }
        @{ Case = 'a line separator'; Value = "https://neoipc.example.org/dhis`u{2028}" }
        @{ Case = 'a paragraph separator'; Value = "https://neoipc.example.org/dhis`u{2029}" }
        @{ Case = 'a next-line character'; Value = "https://neoipc.example.org/dhis`u{85}" }
        @{ Case = 'a space'; Value = 'https://neoipc.example.org/my dhis' }
        @{ Case = 'a tab'; Value = "https://neoipc.example.org/my`tdhis" }
        @{ Case = 'a no-break space'; Value = "https://neoipc.example.org/my`u{a0}dhis" }
        @{ Case = 'a null character'; Value = "https://neoipc.example.org/dhis`0" }
        @{ Case = 'a delete character'; Value = "https://neoipc.example.org/dhis`u{7f}" }
        @{ Case = 'a user name and password'; Value = 'https://admin:district@neoipc.example.org/dhis'
           Refusal = "an '@'"; Withheld = 'admin', 'district' }
        @{ Case = 'a password and a line break'; Value = "https://admin:district@neoipc.example.org/dhis`n"
           Refusal = "an '@'"; Withheld = 'admin', 'district' }
        @{ Case = 'an at sign in the path'; Value = 'https://neoipc.example.org/a@b'; Refusal = "an '@'" }
        @{ Case = 'a token in a query'; Value = 'https://neoipc.example.org/dhis?api_key=S3cret'
           Refusal = "a '?' or '#'"; Withheld = 'api_key', 'S3cret' }
        @{ Case = 'an empty query'; Value = 'https://neoipc.example.org/dhis?'; Refusal = "a '?' or '#'" }
        @{ Case = 'a token in a fragment'; Value = 'https://neoipc.example.org/dhis#access_token=S3cret'
           Refusal = "a '?' or '#'"; Withheld = 'access_token', 'S3cret' }
    ) {
        $thrown = Get-WrapperRefusal $Value
        $thrown | Should -BeLike "-Dhis2PublicBaseUrl contains $($Refusal ?? 'whitespace or a control character')*"
        foreach ($part in @($Value, $Value.Trim(), 'neoipc.example.org') + @($Withheld | Where-Object { $_ })) {
            $thrown.Contains($part) | Should -BeFalse -Because 'a refusal never repeats the value or any part of it'
        }
    }
}

Describe 'The Validation Report''s rule sentences against the rules neoipcr defines' -Skip:(-not $env:CI -and -not (Get-Command Rscript -ErrorAction SilentlyContinue)) {

    BeforeAll {
        # check_validation_rule_texts() is given the rule ids, so it runs without neoipcr. Each case
        # prints `ok`, or the class of the error raised and its message, on a line of its own. The ids
        # given are the ones the English string resources carry sentences for, and each case changes
        # one side. The last five cases name rules by number whose sentences the resources must carry
        # whatever the installed neoipcr registers: the four surgical warnings, rules 66 to 69, rules
        # 63 and 73, the two department warnings, rules 64 and 65, the three attribution warnings,
        # rules 70 to 72, and the blank answers, rules 74 and 75, so that a resources file missing one
        # of their sentences fails here.
        $body = @'
check <- function(sR, ids) tryCatch(
  {
    check_validation_rule_texts(sR, ids)
    "ok"
  },
  error = function(cnd) paste(class(cnd)[1], conditionMessage(cnd), sep = "\t"))
ids <- as.integer(names(sR$problems))
extra <- sR
extra$problems[["99"]] <- sR$problems[["1"]]
blank <- sR
blank$problems[["3"]]$summary <- ""
one_sentence <- sR
one_sentence$problems[["55"]]$description_unanswered <- NULL
bare_text <- sR
bare_text$problems[["7"]] <- "A sentence where the rule's templates and summary belong."
no_same_days <- sR
no_same_days$problems[["54"]]$description_same_days <- NULL
cat(check(sR, ids), check(extra, ids), check(sR, c(ids, 16L)), check(blank, ids),
    check(one_sentence, ids), check(bare_text, ids), check(no_same_days, ids),
    check(sR, union(ids, 66L:69L)), check(sR, union(ids, c(63L, 73L))),
    check(sR, union(ids, c(64L, 65L))), check(sR, union(ids, 70L:72L)),
    check(sR, union(ids, 74L:75L)), sep = "\n")
'@
        $lines = (Invoke-ReportSnippet -Report 'Validation-Report' -Body $body) -split "`n"
    }

    It 'passes string resources that carry complete sentences for exactly the rules given' {
        $lines[0] | Should -BeExactly 'ok'
    }

    It 'names a rule the string resources carry sentences for that is not among the rules given' {
        $lines[1] | Should -BeExactly ("neoipc_validation_rule_text_without_rule`tThe string resources carry " +
            'sentences for validation rule(s) 99, which neoipcr does not define.')
    }

    It 'names a rule given that the string resources carry no complete sentences for: <Case>' -ForEach @(
        @{ Case = 'no entry'; Line = 2; Rule = 16 }
        @{ Case = 'a blank summary'; Line = 3; Rule = 3 }
        @{ Case = 'no second sentence for rule 55'; Line = 4; Rule = 55 }
        @{ Case = 'text where the entry belongs'; Line = 5; Rule = 7 }
        @{ Case = 'no sentence for rule 54''s entries of the same days'; Line = 6; Rule = 54 }
    ) {
        $lines[$Line] | Should -BeExactly ("neoipc_validation_rule_without_text`tThe string resources " +
            "carry no complete description and summary for validation rule(s) $Rule.")
    }

    It 'carries sentences for the four surgical warnings, rules 66 to 69' {
        $lines[7] | Should -BeExactly 'ok'
    }

    It 'carries sentences for rules 63 and 73' {
        $lines[8] | Should -BeExactly 'ok'
    }

    It 'carries sentences for the two department warnings, rules 64 and 65' {
        $lines[9] | Should -BeExactly 'ok'
    }

    It 'carries sentences for the three attribution warnings, rules 70 to 72' {
        $lines[10] | Should -BeExactly 'ok'
    }

    It 'carries sentences for the blank answers, rules 74 and 75' {
        $lines[11] | Should -BeExactly 'ok'
    }
}

Describe 'Reconciliation summary rows' -Skip:(-not $env:CI -and -not (Get-Command Rscript -ErrorAction SilentlyContinue)) {

    BeforeAll {
        # A reconciliation summary shaped as neoipcr's import writes it: one row per reconciliation, with
        # the record kind each counts.
        # The labels are spelled out key by key rather than read back through reconciliation_labels(), so
        # that a label mapped to the wrong id fails here instead of passing against itself.
        $fixture = @'
reconciliation_summary <- function(
    repaired, reported, ids = seq_len(6L),
    kinds = c("enrollments", "events", "patients", "patients", "events", "events"))
  tibble::tibble(
    reconciliation_id = ids,
    record_kind       = factor(kinds, levels = unique(c("patients", "enrollments", "events", kinds))),
    n_repaired        = as.integer(repaired),
    n_reported        = as.integer(reported))
reconciliation_strings <- sR$`tbl-reconciliation-summary`$reconciliations
expected_labels <- c(
  reconciliation_strings$admission_day_of_life,
  reconciliation_strings$form_day_of_life,
  reconciliation_strings$gestation_days_from_text,
  reconciliation_strings$implausible_gestation_days,
  reconciliation_strings$ssi_secondary_bsi_agents,
  reconciliation_strings$culture_negative_sepsis_agents)
'@

        function Invoke-ReconciliationSnippet {
            param([string]$Body)
            Invoke-ReportSnippet -Report 'Partner-Report' -Body "$fixture`n$Body"
        }
    }

    It 'labels every reconciliation and names the kind of record it counts' {
        $body = @'
rows <- reconciliation_summary_rows(
  list(reconciliation_summary(c(2, 5, 0, 1, 0, 3), rep(0, 6))), sR)
cat(names(rows), sep = "|"); cat("\n")
cat(rows$records, sep = "|"); cat("\n")
cat(rows$repaired_1, sep = "|"); cat("\n")
cat(identical(rows$label, expected_labels), length(expected_labels) == 6L,
    all(nzchar(expected_labels)), !anyDuplicated(expected_labels), sep = "|")
'@
        Invoke-ReconciliationSnippet $body | Should -BeExactly (@(
            'label|records|repaired_1'
            'Patient admissions|Forms|Patient records|Patient records|Forms|Forms'
            '2|5|0|1|0|3'
            'TRUE|TRUE|TRUE|TRUE') -join "`n")
    }

    It 'orders the rows by reconciliation id whatever order the summaries hold them in' {
        # The first dataset lacks reconciliation 3, so a join on it appends that row last, and both
        # arrive in reverse order.
        $body = @'
own <- reconciliation_summary(
  c(1, 2, 0, 4, 5), rep(0, 5), ids = c(1L, 2L, 4L, 5L, 6L),
  kinds = c("enrollments", "events", "patients", "events", "events"))[5:1, ]
ref <- reconciliation_summary(c(1, 2, 3, 0, 4, 5), rep(0, 6))[6:1, ]
rows <- reconciliation_summary_rows(list(own = own, ref = ref), sR)
cat(identical(rows$label, expected_labels)); cat("\n")
cat(rows$repaired_1, sep = "|"); cat("\n")
cat(rows$repaired_2, sep = "|")
'@
        Invoke-ReconciliationSnippet $body | Should -BeExactly (@(
            'TRUE'
            '1|2|NA|0|4|5'
            '1|2|3|0|4|5') -join "`n")
    }

    It 'shows the reported counts of every dataset once any dataset reported a record' {
        $body = @'
own <- reconciliation_summary(c(1, 0, 0, 0, 0, 0), rep(0, 6))
ref <- reconciliation_summary(c(4, 2, 0, 0, 1, 3), c(0, 0, 0, 0, 0, 2))
rows <- reconciliation_summary_rows(list(own = own, ref = ref), sR)
cat(names(rows), sep = "|"); cat("\n")
cat(rows$reported_1, sep = "|"); cat("\n")
cat(rows$reported_2, sep = "|")
'@
        Invoke-ReconciliationSnippet $body | Should -BeExactly (@(
            'label|records|repaired_1|reported_1|repaired_2|reported_2'
            '0|0|0|0|0|0'
            '0|0|0|0|0|2') -join "`n")
    }

    It 'gives way to a sentence only when every count is zero, and keeps a count it could not take' {
        $body = @'
zeros <- reconciliation_summary(rep(0, 6), rep(0, 6))
cat(is.null(reconciliation_summary_rows(list(zeros), sR))); cat("\n")
unread <- reconciliation_summary(c(NA, NA, 0, 0, NA, NA), c(NA, NA, 0, 0, NA, NA))
rows <- reconciliation_summary_rows(list(unread), sR)
cat(names(rows), sep = "|"); cat("\n")
cat(rows$repaired_1, sep = "|")
'@
        Invoke-ReconciliationSnippet $body | Should -BeExactly (@(
            'TRUE'
            'label|records|repaired_1'
            'NA|NA|0|0|NA|NA') -join "`n")
    }

    It 'labels a reconciliation without a label by its number, and a record kind without one by its name' {
        $body = @'
newer <- reconciliation_summary(
  c(0, 3), c(0, 0), ids = c(1L, 7L), kinds = c("enrollments", "departments"))
rows <- reconciliation_summary_rows(list(newer), sR)
cat(rows$label[2], rows$records[2], sep = "|")
'@
        Invoke-ReconciliationSnippet $body | Should -BeExactly 'Reconciliation 7|departments'
    }

    It 'shows no count for a reconciliation one dataset does not carry' {
        $body = @'
own <- reconciliation_summary(c(1, 0, 0, 0, 0, 0), rep(0, 6))
ref <- reconciliation_summary(
  c(1, 0, 0, 0, 0, 0, 2), rep(0, 7), ids = seq_len(7L),
  kinds = c("enrollments", "events", "patients", "patients", "events", "events", "events"))
rows <- reconciliation_summary_rows(list(own = own, ref = ref), sR)
cat(nrow(rows), rows$repaired_1[7], rows$repaired_2[7], rows$label[7], sep = "|")
'@
        Invoke-ReconciliationSnippet $body | Should -BeExactly '7|NA|2|Reconciliation 7'
    }

    It 'names each id neoipcr applies without a label, and each label neoipcr does not apply' {
        # The ids are passed as neoipcr::reconciliation_ids() would list them; a label whose string
        # resource is missing counts as none, since its row falls back to the number as well. Only a
        # missing label leaves a row labelled by its number, so only then does the warning say so.
        $body = @'
cat(is.null(reconciliation_label_mismatch(sR, 1:6))); cat("\n")
cat(reconciliation_label_mismatch(sR, 1:7)); cat("\n")
cat(reconciliation_label_mismatch(sR, 1:5)); cat("\n")
cat(reconciliation_label_mismatch(sR, c(1:5, 8L))); cat("\n")
unlabelled <- sR
unlabelled$`tbl-reconciliation-summary`$reconciliations$ssi_secondary_bsi_agents <- NULL
cat(reconciliation_label_mismatch(unlabelled, 1:6)); cat("\n")
cat(reconciliation_label_mismatch(sR, 1:4))
'@
        $lines = (Invoke-ReconciliationSnippet $body) -split "`n"
        $lines[0] | Should -BeExactly 'TRUE'
        $lines[1] | Should -Match '; no label for 7\.'
        $lines[1] | Should -Not -Match 'a label for'
        $lines[2] | Should -Match '; a label for 6, which neoipcr does not apply\.$'
        $lines[2] | Should -Not -Match 'no label for'
        $lines[3] | Should -Match '; no label for 8; a label for 6, which neoipcr does not apply\.'
        $lines[4] | Should -Match '; no label for 5\.'
        $lines[5] | Should -Match '; labels for 5, 6, which neoipcr does not apply\.$'
        foreach ($line in $lines[1, 3, 4]) {
            $line | Should -Match 'labels a reconciliation without a label by its number\.$'
        }
        foreach ($line in $lines[2, 5]) {
            $line | Should -Not -Match 'by its number'
        }
    }

    It 'shows each dataset of the Partner Report that has a summary, and a sentence for each that has none' {
        # Each case prints the column groups shown, the sentences for the datasets without a
        # summary, and the sentence for summaries shown that count nothing, by the key of their
        # string. A missing slot and an empty one are told apart on either side, the reference data
        # are shown whenever they carry a summary, and the sentence for a count of nothing names the
        # datasets shown.
        $body = @'
strings <- sR$`tbl-reconciliation-summary`
own_notes <- c(absent = strings$own_not_recorded, empty = strings$own_not_reconciled)
reference_notes <- c(absent = strings$reference_not_recorded, empty = strings$reference_not_reconciled)
zero_notes <- c(
  own = strings$own_no_reconciliations,
  reference = strings$reference_no_reconciliations,
  both = strings$both_no_reconciliations)
note_keys <- c(own = own_notes, reference = reference_notes)
summary <- reconciliation_summary(c(1, 0, 0, 0, 0, 0), rep(0, 6))
unreconciled <- tibble::tibble()
show <- function(own, ref, has_reference) {
  shown <- compared_summaries(own, ref, has_reference, own_notes, reference_notes, zero_notes, sR)
  groups <- if (is.null(names(shown$summaries))) sprintf("%d unnamed", length(shown$summaries))
            else paste(names(shown$summaries), collapse = "+")
  zero <- if (is.null(shown$zero_note)) "-" else names(zero_notes)[match(shown$zero_note, zero_notes)]
  cat(groups, " / ", paste(names(note_keys)[match(shown$notes, note_keys)], collapse = "+"),
      " / ", zero, "\n", sep = "")
}
show(summary, NULL, FALSE)
show(NULL, NULL, FALSE)
show(unreconciled, NULL, FALSE)
show(summary, summary, FALSE)
show(summary, summary, TRUE)
show(NULL, summary, TRUE)
show(unreconciled, summary, TRUE)
show(summary, NULL, TRUE)
show(summary, unreconciled, TRUE)
show(NULL, unreconciled, TRUE)
'@
        Invoke-ReconciliationSnippet $body | Should -BeExactly (@(
            '1 unnamed /  / own'
            '0 unnamed / own.absent / -'
            '0 unnamed / own.empty / -'
            '1 unnamed /  / own'
            'Your data+Reference data /  / both'
            'Reference data / own.absent / reference'
            'Reference data / own.empty / reference'
            'Your data / reference.absent / own'
            'Your data / reference.empty / own'
            ' / own.absent+reference.empty / -') -join "`n")
    }
}

Describe 'A sentence in a table''s place' -Skip:(-not $env:CI -and -not (Get-Command Rscript -ErrorAction SilentlyContinue)) {

    It 'escapes the sentence for the LaTeX the PDF gets, and for the Markdown every other format reads' {
        # Quarto's `pdf` matches LaTeX output only, so the paragraph reaches HTML and Word alike;
        # Pandoc's Word writer drops a raw LaTeX block.
        $body = @'
no_data_table("50 % & more_{x} #1 $5 ~a ^b \\c")
'@
        Invoke-ReportSnippet -Report 'Partner-Report' -Body $body | Should -BeExactly (@(
            '::: {.content-visible unless-format="pdf"}'
            '50 \% \& more\_\{x\} \#1 \$5 \~a \^b \\c'
            ':::'
            ''
            '::: {.content-visible when-format="pdf"}'
            '\begin{longtable}{p{\dimexpr\linewidth-2\tabcolsep\relax}}'
            '\centering 50 \% \& more\_\{x\} \#1 \$5 \textasciitilde{}a \textasciicircum{}b \textbackslash{}c'
            '\end{longtable}'
            ':::') -join "`n")
    }

    It 'leaves every character LaTeX does not reserve as it is, non-ASCII included' {
        # Compared in R, so the text never crosses a console encoding.
        $body = @'
text <- "– „ok“ ü α . , ; : ! ? ' \" ( ) [ ] / | < > = + * -"
cat(identical(escape_latex(text), text), identical(escape_latex(c("a%", "")), c("a\\%", "")),
    sep = "|")
'@
        Invoke-ReportSnippet -Report 'Partner-Report' -Body $body | Should -BeExactly 'TRUE|TRUE'
    }

    It 'leaves the characters smart typography reads to it, and escapes a paragraph''s list marker' {
        # A paragraph that starts with a hyphen, or with a number or a word and a full stop, would
        # open a list; a line break or an indent would end the paragraph or make it a code block.
        $body = @'
cat(escape_markdown_translation(c(
  "it's \"so\" -- and so...", "- a", "1. Juni", "z. B. so", " a\n  b ")), sep = "|")
'@
        Invoke-ReportSnippet -Report 'Partner-Report' -Body $body |
            Should -BeExactly 'it''s "so" -- and so...|\- a|1\. Juni|z\. B. so|a b'
    }

    It 'gives every other format a paragraph that Pandoc reads as the sentence, beside the PDF block' -Skip:(-not $hasPandoc) {
        # Pandoc reads the Markdown itself, so an escape that leaves raw TeX, a Div fence or a list
        # marker live fails here: unescaped, the `\c` swallows the closing fence and nests the PDF block
        # in this one. HTML stands for every format but the PDF; the entities are decoded so the check
        # does not depend on how a Pandoc version spells them.
        $body = @'
no_data_table("50 % & more_{x} #1 $5 ~a ^b \\c -- it's \"so\"...")
'@
        $markdown = Invoke-ReportSnippet -Report 'Partner-Report' -Body $body
        $html = ($markdown | & pandoc -f markdown -t html --ascii --wrap=none 2>&1) -join "`n"
        [System.Net.WebUtility]::HtmlDecode($html) | Should -BeExactly (@(
            '<div class="content-visible" data-unless-format="pdf">'
            "<p>50 % & more_{x} #1 `$5 ~a ^b \c `u{2013} it`u{2019}s `u{201C}so`u{201D}`u{2026}</p>"
            '</div>'
            '<div class="content-visible" data-when-format="pdf">'
            ''
            '</div>') -join "`n")
    }
}

Describe 'Summary tables' -Skip:(-not $hasGt) {

    BeforeAll {
        $fixture = @'
reconciliation_summary <- function(repaired, reported = rep(0, 6))
  tibble::tibble(
    reconciliation_id = seq_len(6L),
    record_kind       = factor(c("enrollments", "events", "patients", "patients", "events", "events")),
    n_repaired        = as.integer(repaired),
    n_reported        = as.integer(reported))
validation_summary <- tibble::tibble(
  rule_id = c(3L, NA), record_kind = factor(c("patients", "patients")),
  n_removed = c(2L, 2L), n_exempted = c(0L, 0L))
latex <- function(tbl) as.character(gt::as_latex(tbl))
'@

        function Invoke-SummaryTableSnippet {
            param([string]$Body)
            Invoke-ReportSnippet -Report 'Partner-Report' -Body "$fixture`n$Body"
        }
    }

    It 'shows a missing count as a dash, with a note that says what it means, and only then' {
        $body = @'
note <- sR$`tbl-reconciliation-summary`$missing_count_footnote
unread <- latex(format_reconciliation_summary_table(
  list(reconciliation_summary(c(NA, 2, 0, 0, NA, 3))), sR, font_size = 11L))
read <- latex(format_reconciliation_summary_table(
  list(reconciliation_summary(c(1, 2, 0, 0, 0, 3))), sR, font_size = 11L))
cat(lengths(regmatches(unread, gregexpr("& — ", unread))),
    grepl(note, unread, fixed = TRUE), grepl(sR$not_available, unread, fixed = TRUE),
    grepl(note, read, fixed = TRUE), sep = "|")
'@
        Invoke-SummaryTableSnippet $body | Should -BeExactly '2|TRUE|FALSE|FALSE'
    }

    It 'sets both tables in the font size given, and gives the stub alone a width' {
        # gt sets a font size in px as three quarters of it in pt and its baseline skip as 1.2 times
        # that, each rounded to a whole point: 11 px, the size compute_col_widths() gives a table
        # without confidence intervals, becomes 8 pt (8.25) on a 10 pt baseline skip (9.9). The
        # counts and the record kinds take their natural width. The stub leaves 20 % to the record
        # kinds and 13 % to each count in the table of the reconciliations, and 22 % and 9 % in that
        # of the validation, which has up to six counts.
        $body = @'
two <- latex(format_reconciliation_summary_table(
  list(reconciliation_summary(c(1, 2, 0, 0, 0, 3), c(0, 0, 0, 0, 0, 2))), sR, font_size = 11L))
validation <- latex(format_validation_summary_table(list(validation_summary), sR, font_size = 11L))
cat(grepl("\\fontsize{8.0pt}{10.0pt}", two, fixed = TRUE),
    grepl("\\fontsize{8.0pt}{10.0pt}", validation, fixed = TRUE),
    grepl("p{\\dimexpr 0.54\\linewidth", two, fixed = TRUE),
    grepl("}|lrr}", two, fixed = TRUE),
    grepl("p{\\dimexpr 0.60\\linewidth", validation, fixed = TRUE),
    grepl("}|lrr}", validation, fixed = TRUE), sep = "|")
'@
        Invoke-SummaryTableSnippet $body | Should -BeExactly 'TRUE|TRUE|TRUE|TRUE|TRUE|TRUE'
    }

    It 'labels the records each rule of the validation summary counts with the string resources'' labels' {
        $body = @'
sR$`tbl-validation-summary`$patients <- "LABEL-PATIENTS"
sR$`tbl-validation-summary`$admissions <- "LABEL-ADMISSIONS"
sR$`tbl-validation-summary`$forms <- "LABEL-FORMS"
summary <- tibble::tibble(
  rule_id = c(3L, 12L, 56L, NA), record_kind = factor(c("enrollments", "events", "patients", "patients")),
  n_removed = c(1L, 1L, 1L, 3L), n_exempted = c(0L, 0L, 0L, 0L))
tex <- latex(format_validation_summary_table(list(summary), sR, font_size = 11L))
cat(vapply(c("LABEL-PATIENTS", "LABEL-ADMISSIONS", "LABEL-FORMS"),
           \(label) grepl(label, tex, fixed = TRUE), logical(1)), sep = "|")
'@
        Invoke-SummaryTableSnippet $body | Should -BeExactly 'TRUE|TRUE|TRUE'
    }

    It 'labels a column group for each named summary, and none for a single unnamed one' {
        # How gt wraps the group label in the LaTeX is gt's own and moved across versions:
        # 1.4.0 applies the bold weight the formatter asks for on the spanners, which 1.3.0
        # dropped. The group and its label hold across gt versions; the braces around the
        # label do not, so the test pins the group and the label, not the styling.
        $body = @'
has_group <- function(tbl, label) {
  grepl(paste0("multicolumn\\{[0-9]+\\}\\{[^}]*\\}\\{[^}]*", label), latex(tbl))
}
cat(has_group(format_reconciliation_summary_table(
      list("Reference data" = reconciliation_summary(c(1, 0, 0, 0, 0, 0))), sR), "Reference data"),
    has_group(format_validation_summary_table(
      list("Reference data" = validation_summary), sR), "Reference data"),
    grepl("multicolumn", latex(format_reconciliation_summary_table(
      list(reconciliation_summary(c(1, 0, 0, 0, 0, 0))), sR)), fixed = TRUE),
    grepl("multicolumn", latex(format_validation_summary_table(list(validation_summary), sR)),
          fixed = TRUE), sep = "|")
'@
        Invoke-SummaryTableSnippet $body | Should -BeExactly 'TRUE|TRUE|FALSE|FALSE'
    }

    # NEOIPC-PERMANENT(validation-summary-warnings): see reports/common/helpers.R.
    It 'gives a summary that counts warnings their column, and notes that an older one counts them as removed' {
        # The summary without n_warned is the fixture's, the shape of data built before neoipcr
        # counted warnings apart. The footnotes are read off the gt object, which names the column
        # each one marks.
        $body = @'
warned <- tibble::tibble(
  rule_id = c(54L, NA, NA, NA), record_kind = factor(c("enrollments", "patients", "enrollments", "events")),
  n_removed = 0L, n_exempted = 0L, n_warned = c(2L, 2L, 2L, 0L))
strings <- sR$`tbl-validation-summary`
tbl <- format_validation_summary_table(list("Own" = warned, "Reference" = validation_summary), sR)
notes <- tbl[["_footnotes"]]
note_on <- function(column) notes$footnotes[notes$colname == column]
cat(paste(setdiff(names(tbl[["_data"]]), c("label", "records")), collapse = ","),
    identical(unlist(note_on("warned_1")),
              as.character(interpolate_translation(strings$warned_footnote_earlier, column = strings$warned))),
    identical(unlist(note_on("removed_2")),
              as.character(interpolate_translation(strings$warned_absent_footnote, column = strings$removed))),
    length(note_on("removed_1")),
    is.null(format_validation_summary_table(list(warned), sR)),
    is.null(format_validation_summary_table(list(dplyr::mutate(warned, n_warned = 0L)), sR)),
    sep = "|")
'@
        Invoke-SummaryTableSnippet $body |
            Should -BeExactly 'removed_1,exempted_1,warned_1,removed_2,exempted_2|TRUE|TRUE|1|FALSE|TRUE'
    }

    # NEOIPC-PERMANENT(validation-summary-warnings): see reports/common/helpers.R.
    It 'gives each removed column one note, which an older summary first in the table does not change' {
        # The common note goes on the first summary that counts warnings apart, and an older summary's
        # removed column carries only its own, which says that they count there, alone in a table or
        # first in one.
        $body = @'
warned <- tibble::tibble(
  rule_id = c(54L, NA, NA, NA), record_kind = factor(c("enrollments", "patients", "enrollments", "events")),
  n_removed = 0L, n_exempted = 0L, n_warned = c(2L, 2L, 2L, 0L))
strings <- sR$`tbl-validation-summary`
removed <- as.character(interpolate_translation(strings$removed_footnote_earlier, column = strings$removed))
absent <- as.character(interpolate_translation(strings$warned_absent_footnote, column = strings$removed))
notes_on <- function(tbl, column) {
  notes <- tbl[["_footnotes"]]
  unlist(notes$footnotes[notes$colname == column])
}
mixed <- format_validation_summary_table(list("Own" = validation_summary, "Reference" = warned), sR)
older <- format_validation_summary_table(list(validation_summary), sR)
cat(identical(notes_on(mixed, "removed_1"), absent),
    identical(notes_on(mixed, "removed_2"), removed),
    identical(notes_on(older, "removed_1"), absent),
    sep = "|")
'@
        Invoke-SummaryTableSnippet $body | Should -BeExactly 'TRUE|TRUE|TRUE'
    }
}

Describe 'The Validation Report''s day-of-onset texts' -Skip:(-not $env:CI -and -not (Get-Command Rscript -ErrorAction SilentlyContinue)) {

    BeforeAll {
        # The sentences of the six onset rules, each prefixed with its rule id and the kind of sentence,
        # the groups separated by a marker. The stay rules (30, 34, and 38) judge every admission and
        # derive the day of the stay from the dates; the early-onset rules (29, 33, and 37) derive the
        # day of life and never read the one stored on the infection form. No Rscript run is free, so
        # one run prints all twelve sentences; the marker separates them because a run's line breaks
        # reach the caller as whatever the platform writes.
        $body = @'
for (id in c("29", "33", "37")) {
  cat(id, "D", sR$problems[[id]]$description, "%%@%%", sep = "\t")
  cat(id, "S", sR$problems[[id]]$summary, "%%@%%", sep = "\t")
}
for (id in c("30", "34", "38")) {
  cat(id, "D", sR$problems[[id]]$description, "%%@%%", sep = "\t")
  cat(id, "S", sR$problems[[id]]$summary, "%%@%%", sep = "\t")
}
'@
        $sentences = @{}
        foreach ($chunk in ((Invoke-ValidationReportSnippet $body) -split '%%@%%')) {
            $parts = ($chunk.Trim()) -split "`t", 3
            if ($parts.Count -eq 3) {
                $sentences["$($parts[0])$($parts[1])"] = ($parts[2] -replace '\s+', ' ').Trim()
            }
        }
    }

    It 'states the stay rule for every admission, naming no admission type: <Rule>' -ForEach @(
        @{ Rule = '30'; Text = 'the sepsis rule' }
        @{ Rule = '34'; Text = 'the pneumonia rule' }
        @{ Rule = '38'; Text = 'the necrotizing enterocolitis rule' }
    ) {
        $text = $sentences["${Rule}D"]
        $text | Should -Not -BeNullOrEmpty -Because 'the catalogue carries a sentence for the rule'
        ($text -replace '\s+', ' ') | Should -Not -Match 'admitted|referr' -Because (
            "$Text flags an infection before the third day of any stay, so its sentence has no reason " +
            'to name an admission type or a referral, and naming one would narrow the rule')
        $sentences["${Rule}S"] | Should -Match 'before the third day of the stay' -Because (
            "$Text is the one sentence the report's header and the NeoIPC app show for the rule, and a " +
            'summary naming another boundary would contradict the finding beside it')
    }

    It 'names where it takes the day of life, in each first-three-days-of-life sentence: <Rule>' -ForEach @(
        @{ Rule = '29'; Text = 'the sepsis rule' }
        @{ Rule = '33'; Text = 'the pneumonia rule' }
        @{ Rule = '37'; Text = 'the necrotizing enterocolitis rule' }
    ) {
        $text = ($sentences["${Rule}D"] -replace '\s+', ' ')
        $text | Should -Not -BeNullOrEmpty -Because 'the catalogue carries a sentence for the rule'
        $text | Should -Match 'admission form' -Because (
            "$Text judges a day of life the report derives rather than the one stored on the infection " +
            'form, and the sentence has to say where it comes from')
        $sentences["${Rule}S"] | Should -Match 'within the first three days of life' -Because (
            "$Text is the one sentence the report's header and the NeoIPC app show for the rule, and a " +
            'summary naming another boundary would contradict the finding beside it')
    }

    It 'states the stay rule for every admission in its problem detail' {
        $detail = (Get-Content -LiteralPath (Join-Path $repoRoot 'reports' 'Validation-Report' 'en' '_problem_detail_0020.Rmd') -Raw) -replace '\s+', ' '
        $detail | Should -Match 'The Infection Occurred Before the Third Day of the Stay' -Because (
            'the heading names the stay and its third day as the boundary and no admission type, ' +
            'the restriction the rule no longer carries')
        $detail | Should -Match 'only where one of them was entered as the wrong date' -Because (
            'the detail asks for a date correction only where a date really stands wrong, not as a ' +
            'blanket instruction')
        $detail | Should -Match 'before the third day of the stay — day 1 or day 2 of it' -Because (
            'a whole day of the stay below 3 is day 1 or day 2, and the detail has to say which ' +
            'days of the stay a finding in fact means')
        $detail | Should -Match 'to every admission' -Because (
            'the stay rule judges every admission, and the detail a finding cites has to say so')
        $detail | Should -Match 'transferred or readmitted' -Because (
            'the day-of-stay cut-off stands in the Protocol for a transferred or readmitted infant, ' +
            'and the detail has to say whose cut-off the report applies to every admission')
        $detail | Should -Not -Match 'Protocol''s own exception' -Because (
            'the Protocol sets the exception for its 72-hour window after birth and states none for ' +
            'the day-3 cut-off, so the detail may not credit one to it for the stay rule')
        $detail | Should -Match 'exception the NeoIPC support team has accepted keeps a record out' -Because (
            'the exception list is the report''s own mechanism for these rules, and the detail has to ' +
            'say what an accepted exception does without attributing it to the Protocol')
    }

    It 'states the range of the derived day in each rule''s translator comment' {
        # The placeholder comments are the translators' only notice of what values reach {dol} and
        # {dos}: the rules judge a day of life of 1, 2, or 3 and a day of the stay of 1 or 2, and
        # leave an infection dated before the stay's first day to rules 12 to 14, which report it
        # where the enrolment carries its admission event. The comment wraps, so the file is
        # collapsed before the ranges are counted.
        $yaml = Get-Content -LiteralPath (Join-Path $repoRoot 'reports' 'Validation-Report' 'content' '_sR.yaml') -Raw
        $flat = ($yaml -replace '(?m)^\s*#\s*', ' ') -replace '\s+', ' '
        $dol = [regex]::Matches($flat, '\{dol\}[^.]*?a whole number from 1 to 3, the day of birth being day 1\.')
        $dos = [regex]::Matches($flat, '\{dos\}[^.]*?a whole number 1 or 2, the day of admission being day 1\.')
        $dol.Count | Should -Be 3 -Because (
            'rules 29, 33, and 37 each derive a day of life the report flags on days 1 to 3, and no ' +
            'other rule shows a {dol} that is derived')
        $dos.Count | Should -Be 3 -Because (
            'rules 30, 34, and 38 each derive a day of the stay before its third day, and no other ' +
            'rule shows a {dos} that is derived')
    }

    It 'leads through a wrong recorded day of life at admission for a transfer or readmission too' {
        $solution = (Get-Content -LiteralPath (Join-Path $repoRoot 'reports' 'Validation-Report' 'en' '_solution_0018.Rmd') -Raw) -replace '\s+', ' '
        $solution | Should -Match 'transferred or readmitted after the day of birth' -Because (
            'problem detail 19 sends a reader whose admission form records the day of life there, ' +
            'which is the admission type 3 case, to this solution, and a type-2 infant on the day ' +
            'of birth is the case the platform itself sets to day 1')
        $solution | Should -Match 'a value the team records' -Because (
            'the platform sets day 1 only for the other admission types, so the solution has to say ' +
            'this value is corrected by recording it, not by reopening for the platform to set it')
        $solution | Should -Match 'need the same treatment as above' -Because (
            'a wrong recorded day of life reaches the derived day wherever that day is used, so the ' +
            'solution has to send the reader through the infection and procedure forms as well')
    }

    It 'states the early-onset detail in the Protocol''s own terms and its own derivation' {
        $detail = (Get-Content -LiteralPath (Join-Path $repoRoot 'reports' 'Validation-Report' 'en' '_problem_detail_0019.Rmd') -Raw) -replace '\s+', ' '
        $detail | Should -Match 'read as an entry error' -Because (
            'an early-onset finding is a notice that the surveillance does not count the infection, ' +
            'not a claim of an entry error, and the detail opens by saying so')
        $detail | Should -Match 'within 72 hours after birth' -Because (
            'the Protocol sets the early-onset boundary as a 72-hour window after birth, which the ' +
            'day-of-life filter only approximates')
        $detail | Should -Match 'distorts their own statistics and the reference data' -Because (
            'the detail has to say why recording early-onset infections matters beyond the finding ' +
            'itself: the department''s statistics and the reference data both take the distortion')
        $detail | Should -Match 'only where one of them was entered as the wrong date' -Because (
            'the detail asks for a date correction only where a date really stands wrong, not as a ' +
            'blanket instruction')
        $detail | Should -Match 'flags an infection on a day of life of 1, 2, or 3, the day of birth being day 1' -Because (
            'the Protocol speaks in hours and the rules flag whole days, and the reader has to be ' +
            'told which days of life a finding in fact means')
        $detail | Should -Not -Match 'early-onset infection module' -Because (
            'this repository''s metadata carries one program with no early-onset stage, so the ' +
            'detail may not offer its readers a module they cannot opt into')
        $detail | Should -Match 'counts the days from the admission in the enrolment to the date of the infection' -Because (
            'the detail has to tell the partner how the report arrives at the day of life it judged, ' +
            'that it counts from the admission date in the enrolment rather than reading the stored ' +
            'day, and whose admission date moves the day when the two disagree')
        $detail | Should -Match 'records as a transfer or readmission after the day of birth' -Because (
            'only such an admission contributes a recorded day of life to the derivation')
        $detail | Should -Not -Match 'if[^.]*wrong[^.]*correct it' -Because (
            'correcting the admission form''s recorded day of life changes the derived day only for the ' +
            'admissions that record one, and unqualified advice sends a partner to edit a value that ' +
            'settles nothing for any other stay')
        $detail | Should -Not -Match 'We have planned|will in any case be done' -Because (
            'checked-in prose describes what is, not what the project intends to offer')
    }
}
