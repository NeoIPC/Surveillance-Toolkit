# The Reference Report's own withheld figures. An edition's report withholds
# rows, counts, and figures to protect the departments behind them, and its
# dataset stores each as withheld; the report reads that index as it prints.
# A withheld overview count leaves the list with its label and one note that
# names what is withheld; the nosocomial opening gives its patients and names
# the severe figures where its severe row is withheld, and keeps only its
# first sentence where the counts behind the whole sentence stand behind the
# overview's withholding. The overview counts and the nosocomial opening
# stand here; the report's tables carry their own notes, tested where those
# tables render. The verdicts and the list terms are setup assignments,
# tested as the render computes them, and the overview list is read back
# through its rendered text. The loader marks its base datasets through the
# engine (`withheld_dataset_with_marks()` of `helper-withheld-fixtures.R`),
# so the index under test is the one `withhold_cells()` records.

if (!requireNamespace("neoipcr", quietly = TRUE)) {
  rlang::abort(
    paste0("neoipcr is required to mark the withheld fixtures; the setup ",
           "action .github/actions/setup-r installs the commit named in ",
           "reports/tests/fixtures/neoipcr-commit"),
    class = "neoipc_test_package_missing")
}

test_that("the reader names the withheld overview counts by their slots", {
  # The coordinate of an overview count is its slot: every count is queried
  # at the measure it prints, its `total`, where the whole-slot mark
  # answers as it answers every part of its coordinate; a mark on any other
  # part of a one-row table withholds no overview count. An empty index
  # withholds none, in a dataset stored without the withheld surface as in
  # one whose index is empty.
  base <- withheld_base()
  slot <- function(name) withheld_reference_slot(base, name)
  expect_identical(withheld_overview_counts(withheld_dataset_with_marks(
    list(n_patients = slot("n_patients")),
    list(list(table = "n_patients", part = "total",
              keys = character())))), "n_patients")
  # A whole-slot mark answers the printed part's query: the admissions
  # count is withheld as a whole, and the reader names it.
  expect_identical(withheld_overview_counts(withheld_dataset_with_marks(
    list(n_enrollments = slot("n_enrollments")),
    list(list(table = "n_enrollments", part = "",
              keys = character())))), "n_enrollments")
  # A mark on the number of departments behind the patient-days' minimum
  # withholds that number, not the printed overview count.
  expect_identical(withheld_overview_counts(withheld_dataset_with_marks(
    list(n_patient_days = slot("n_patient_days")),
    list(list(table = "n_patient_days",
              part = "quartile_departments")))), character())
  # The departments count is an overview count the report can withhold:
  # its mark stands at part `""` or at `n`, the query at `n` answers both,
  # and the reader names it as it names the other counts, so the list
  # leaves it out with the note rather than printing a value that is not
  # there.
  expect_identical(withheld_overview_counts(withheld_dataset_with_marks(
    list(n_departments = slot("n_departments")),
    list(list(table = "n_departments", part = "n")))), "n_departments")
  # The whole-slot mark of a one-row table withholds its printed total too.
  expect_identical(withheld_overview_counts(withheld_dataset_with_marks(
    list(n_patient_days = slot("n_patient_days")),
    list(list(table = "n_patient_days", part = "")))), "n_patient_days")
  # Two withheld counts are named in the order of the reader's slots.
  expect_identical(withheld_overview_counts(withheld_dataset_with_marks(
    list(n_patients = slot("n_patients"),
         n_enrollments = slot("n_enrollments")),
    list(list(table = "n_patients", part = "total"),
         list(table = "n_enrollments", part = "")))),
    c("n_patients", "n_enrollments"))
  # The same coordinate read through the benchmark's dataset-name home —
  # the shape the join stores the index in before the loader names the
  # reference's own index out of it — answers the same.
  marked <- withheld_marked_benchmark(
    "rates", list(list(table = "n_patients", part = "total")))
  expect_identical(
    withheld_overview_counts(marked$withheld, dataset_name = "ref"),
    "n_patients")
  # A dataset with no index at all withholds nothing.
  expect_identical(withheld_overview_counts(list(n_patients = 10L)),
                   character())
})

test_that("a withheld departments count reaches the overview terms", {
  local((function() {
    leaked <- c("reference_data", "overview_withheld_terms")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    base <- withheld_base()
    # The departments count is withheld like any other overview count: the
    # mark of the count carries its term into the overview's terms, the
    # count's own name, so the list leaves it out and the note names it.
    # A withheld value never stops the render; there is no refusal here.
    reference_data <<- withheld_dataset_with_marks(
      list(n_departments = withheld_reference_slot(base, "n_departments")),
      list(list(table = "n_departments", part = "n")))
    expect_identical(setup_definition("Reference-Report",
                                      "overview_withheld_terms"),
                     "numberOfDepartments")
    # A dataset that withholds another overview count carries no departments
    # term: the term follows its own coordinate alone.
    reference_data <<- withheld_dataset_with_marks(
      list(n_patient_days = withheld_reference_slot(base, "n_patient_days")),
      list(list(table = "n_patient_days", part = "")))
    expect_identical("numberOfDepartments" %in%
                       setup_definition("Reference-Report",
                                        "overview_withheld_terms"),
                     FALSE)
  }))()
})

# One chunk of the Reference Report's _setup.qmd, evaluated the way the
# render runs it: the chunk before it first, then its own body, both in the
# global environment. The harness's region reader keys on `#|` label chips,
# which _setup.qmd's fence-labelled chunks do not carry; the purl'd
# separator the fence label becomes keys this read.
run_setup_region <- function(label) {
  src <- knitr::purl(report_path("Reference-Report", "_setup.qmd"),
                     quiet = TRUE, output = tempfile(fileext = ".R"))
  lines <- readLines(src, warn = FALSE)
  sep <- grep("^## -{4}", lines)
  hit <- which(grepl(paste0("^## -{4}", label, "[- ]*$"), lines))
  if (length(hit) != 1L) {
    rlang::abort(paste0("`_setup.qmd` holds no chunk labelled `", label, "`"))
  }
  to <- if (any(sep > hit)) min(sep[sep > hit]) - 1L else length(lines)
  from <- if (any(sep < hit)) max(sep[sep < hit]) + 1L else hit + 1L
  eval(parse(text = paste(lines[from:to], collapse = "\n")), envir = globalenv())
}

test_that("the minimum check names the withheld count in place of the check", {
  local((function() {
    leaked <- c("reference_data")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    # The region spans the Methods shape checks, whose surgery derivation
    # reads the procedure table's switch as a render's params carry it from
    # the QMD default.
    params <<- modifyList(params, list(includeSurgicalProcedureRateTable = TRUE))
    base <- withheld_base()
    # A withheld value never stops a render: the minimum-departments check
    # only warns, and where the count it would check is withheld it says
    # the reference dataset withholds that count, standing in for the
    # sentence about the value it cannot read.
    reference_data <<- withheld_dataset_with_marks(
      list(n_departments = withheld_reference_slot(base, "n_departments")),
      list(list(table = "n_departments", part = "n")))
    expect_warning(run_setup_region("Department minimum check"),
                   "withholds its number of departments")
  }))()
})

test_that("a reference dataset of fewer than five departments warns", {
  local((function() {
    leaked <- c("reference_data")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    # The region's surgery derivation reads the switch as the render's
    # params carry it; see the case above.
    params <<- modifyList(params, list(includeSurgicalProcedureRateTable = TRUE))
    # A small count that prints reaches the check's own warning.
    reference_data <<- list(n_departments = 3L)
    expect_warning(run_setup_region("Department minimum check"),
                   "contains only 3 department")
  }))()
})

test_that("the overview list leaves withheld counts out and says so", {
  local((function() {
    leaked <- c("sR", "dR", "reference_data", "overview_withheld_terms",
                "withheld_term", "entry", "lines")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    base <- withheld_base()
    slot <- function(name) withheld_reference_slot(base, name)
    dR <<- list(numberOfDepartments = "3", numberOfPatients = "10",
                numberOfAdmissions = "12", sumOfPatientDays = "230",
                meanSurveillanceTime = "23.0")
    # A withheld count leaves the list together with its label, and the note
    # says why: a count that leaves the list owes the reader the reason, and
    # `withhold_cells()` records a lone overview mark as it records any cell.
    # The counts beside it print. The mean surveillance time is the ratio of
    # the patient-days over the admissions, so the withheld admissions take
    # it out too, and the note names both.
    reference_data <<- withheld_dataset_with_marks(
      list(n_enrollments = slot("n_enrollments")),
      list(list(table = "n_enrollments", part = "")))
    setup_definition("Reference-Report", "overview_withheld_terms")
    expect_identical(overview_withheld_terms,
                     c("numberOfAdmissions", "meanSurveillanceTime"))
    out <- paste(capture.output(build_labelled_chunk(
      report_path("Reference-Report", "content", "_introduction-list.qmd"),
      "overview-list"), type = "output"), collapse = "\n")
    expect_false(grepl(sR$headerList$numberOfAdmissions, out, fixed = TRUE))
    expect_false(grepl(sR$headerList$meanSurveillanceTime, out, fixed = TRUE))
    expect_true(grepl(sR$headerList$numberOfPatients, out, fixed = TRUE))
    expect_true(grepl(sR$headerList$sumOfPatientDays, out, fixed = TRUE))
    # The note names only the terms that left the list: the withheld
    # admissions with the mean they take down, and the counts that print
    # beside them stay unnamed. The note gives no reason, and sends the reader
    # to no methods text.
    expect_true(grepl(
      paste0("This report does not show the number of patient admissions and ",
             "the mean surveillance time per admission."),
      out, fixed = TRUE))
    # The note no longer carries its four names as one fixed sentence: a
    # note for two withheld terms says nothing of the other counts.
    expect_false(grepl("numbers of patient records and admissions", out,
                       fixed = TRUE))

    # The mean surveillance time is a ratio of the patient-days and the
    # admissions: withheld on either side, it leaves with them, and the note
    # stands wherever either count leaves the list.
    reference_data <<- withheld_dataset_with_marks(
      list(n_patient_days = slot("n_patient_days")),
      list(list(table = "n_patient_days", part = "")))
    setup_definition("Reference-Report", "overview_withheld_terms")
    expect_true("sumOfPatientDays" %in% overview_withheld_terms)
    expect_true("meanSurveillanceTime" %in% overview_withheld_terms)
    out <- paste(capture.output(build_labelled_chunk(
      report_path("Reference-Report", "content", "_introduction-list.qmd"),
      "overview-list"), type = "output"), collapse = "\n")
    # Two counts leave together, and the note names both: the list's own
    # figure names, joined without a comma at two.
    expect_true(grepl(
      paste0("This report does not show the sum of patient days and the ",
             "mean surveillance time per admission."),
      out, fixed = TRUE))

    # With the patients withheld, the admissions footnote compares nothing:
    # the admissions count prints, bare of the note that needs both counts.
    # The mean is a ratio over the admissions, not the patients, so it stays.
    reference_data <<- withheld_dataset_with_marks(
      list(n_patients = slot("n_patients")),
      list(list(table = "n_patients", part = "total")))
    setup_definition("Reference-Report", "overview_withheld_terms")
    expect_identical(overview_withheld_terms, "numberOfPatients")
    out <- paste(capture.output(build_labelled_chunk(
      report_path("Reference-Report", "content", "_introduction-list.qmd"),
      "overview-list"), type = "output"), collapse = "\n")
    expect_false(grepl(sR$headerList$numberOfPatients, out, fixed = TRUE))
    expect_true(grepl(sR$headerList$numberOfAdmissions, out, fixed = TRUE))
    expect_false(grepl(sR$headerList$admissionsExceedRecordsNote, out,
                       fixed = TRUE))
    # The withheld patients leave alone: the admissions print beside it,
    # bare of the footnote, and the note names the one count that left.
    expect_true(grepl(
      "This report does not show the number of patient records.",
      out, fixed = TRUE))

    # The departments count is an overview count like the others: withheld,
    # it leaves the list with its label, the note names it alone, and the
    # remaining counts print beside the list as before.
    reference_data <<- withheld_dataset_with_marks(
      list(n_departments = slot("n_departments")),
      list(list(table = "n_departments", part = "n")))
    setup_definition("Reference-Report", "overview_withheld_terms")
    expect_identical(overview_withheld_terms, "numberOfDepartments")
    out <- paste(capture.output(build_labelled_chunk(
      report_path("Reference-Report", "content", "_introduction-list.qmd"),
      "overview-list"), type = "output"), collapse = "\n")
    expect_false(grepl(sR$headerList$numberOfDepartments, out, fixed = TRUE))
    expect_true(grepl(sR$headerList$numberOfPatients, out, fixed = TRUE))
    expect_true(grepl(
      "This report does not show the number of departments.",
      out, fixed = TRUE))

    # Pin: a dataset with no index renders the list as it stood before the
    # index was read at all, with no note and the mean surveillance time's
    # value line as its closing line.
    reference_data <<- list()
    setup_definition("Reference-Report", "overview_withheld_terms")
    expect_identical(overview_withheld_terms, character())
    out <- paste(capture.output(build_labelled_chunk(
      report_path("Reference-Report", "content", "_introduction-list.qmd"),
      "overview-list"), type = "output"), collapse = "\n")
    for (term in c("numberOfDepartments", "numberOfPatients",
                   "numberOfAdmissions", "sumOfPatientDays",
                   "meanSurveillanceTime")) {
      expect_true(grepl(sR$headerList[[term]], out, fixed = TRUE))
    }
    # The admissions footnote stands where both counts print and differ.
    expect_true(grepl(sR$headerList$admissionsExceedRecordsNote, out,
                      fixed = TRUE))
    expect_false(grepl("withheld", out, fixed = TRUE))
    expect_false(grepl("[ \n]$", out))
  })())
})

test_that("the opening gives its patients and names the withheld severe row", {
  # Where an edition withholds the severe-infection row and its patients'
  # count stands, the opening gives both: the patients it included, and the
  # severe figures it withholds, in the figures' place. This is not the note
  # for figures the dataset could not print at all, which names no figure the
  # report still prints. The whole-row mark answers the same query as the mark
  # at the printed part; a mark on another row does not reach the severe
  # infections.
  local((function() {
    leaked <- c("params", "ref_counts", "dR", "sR", "reference_data",
                "show_section_nosocomial", "show_nosocomial_opening",
                "opening_flags_records", "nosocomial_opening_printable",
                "nosocomial_severe_withheld",
                "nosocomial_severe_infections_clause",
                "nosocomial_patients_clause", "nosocomial_overall_sentence")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    params <<- list(includeIntroductionTexts = TRUE,
                    includeIncidenceDensityTable = TRUE)
    reference_data <<- list()
    ref_counts <<- list(n_patients = 10L, n_severe_infections = NA_integer_,
                        n_patients_with_severe_infection = NA_integer_)
    dR <<- list(numberOfSevereInfections = NA_character_,
                numberOfPatients = "10")
    setup_definition("Reference-Report", "show_section_nosocomial")
    setup_definition("Reference-Report", "show_nosocomial_opening")
    setup_definition("Reference-Report", "opening_flags_records")
    base <- withheld_base()
    inc_slot <- list(incidence_density_rate_table = withheld_reference_slot(
      base, "incidence_density_rate_table"))
    # The withheld count of the severe row, marked at the part the opening
    # prints: the sentence in the figure's place gives the patients the
    # report still counts and names the severe figures it withholds.
    reference_data <<- withheld_dataset_with_marks(
      inc_slot,
      list(list(table = "incidence_density_rate_table", part = "n",
                keys = c(inf = "si"))))
    setup_definition("Reference-Report", "nosocomial_severe_withheld")
    expect_true(nosocomial_severe_withheld)
    setup_definition("Reference-Report", "nosocomial_opening_printable")
    expect_false(nosocomial_opening_printable)
    setup_definition("Reference-Report",
                     "nosocomial_severe_infections_clause")
    expect_identical(
      as.character(nosocomial_severe_infections_clause),
      as.character(interpolate_translation(
        sR$nosocomial_severe_infections_withheld_clause,
        patient_count = "10")))
    setup_definition("Reference-Report", "nosocomial_patients_clause")
    expect_identical(nosocomial_patients_clause, "")
    setup_definition("Reference-Report", "nosocomial_overall_sentence")
    expect_identical(
      as.character(nosocomial_overall_sentence),
      paste0("Overall, 10 patients were included, but this report ",
             "withholds its severe-infection figures."))
    # The whole-row mark of the severe row answers the same query: the
    # engine may record either, and both blank the count the opening gives.
    reference_data <<- withheld_dataset_with_marks(
      inc_slot,
      list(list(table = "incidence_density_rate_table",
                keys = c(inf = "si"))))
    setup_definition("Reference-Report", "nosocomial_severe_withheld")
    expect_true(nosocomial_severe_withheld)
    setup_definition("Reference-Report",
                     "nosocomial_severe_infections_clause")
    expect_identical(
      as.character(nosocomial_severe_infections_clause),
      as.character(interpolate_translation(
        sR$nosocomial_severe_infections_withheld_clause,
        patient_count = "10")))
    # A key of another row does not reach the severe infections.
    reference_data <<- withheld_dataset_with_marks(
      inc_slot,
      list(list(table = "incidence_density_rate_table", part = "n",
                keys = c(inf = "hap"))))
    setup_definition("Reference-Report", "nosocomial_severe_withheld")
    expect_false(nosocomial_severe_withheld)
    # Pin: an unmarked blank count keeps the existing note for figures the
    # dataset could not print, and the sentence wrapper closes it as it
    # closes the figures.
    reference_data <<- list()
    setup_definition("Reference-Report", "nosocomial_severe_withheld")
    expect_false(nosocomial_severe_withheld)
    setup_definition("Reference-Report", "nosocomial_opening_printable")
    expect_identical(setup_definition("Reference-Report",
                                      "nosocomial_severe_infections_clause"),
                     opening_omitted(sR, opening_flags_records, "clause"))
    setup_definition("Reference-Report", "nosocomial_patients_clause")
    expect_identical(
      as.character(setup_definition("Reference-Report",
                                    "nosocomial_overall_sentence")),
      paste0("Overall, ",
             opening_omitted(sR, opening_flags_records, "clause"), "."))
    # Pin: sound counts are untouched, and the wrapper sentence reads as it
    # did before the withheld states moved into the same variable.
    ref_counts <<- list(n_patients = 10L, n_severe_infections = 5L,
                        n_patients_with_severe_infection = 3L)
    dR <<- list(numberOfSevereInfections = "5", numberOfPatients = "10",
                numberOfPatientsWithSevereInfection = "3")
    setup_definition("Reference-Report", "nosocomial_opening_printable")
    expect_identical(
      as.character(setup_definition("Reference-Report",
                                    "nosocomial_severe_infections_clause")),
      as.character(severe_infections_clause(5L, "5", sR)))
    setup_definition("Reference-Report", "nosocomial_patients_clause")
    expect_identical(
      as.character(setup_definition("Reference-Report",
                                    "nosocomial_patients_clause")),
      as.character(interpolate_translation(sR$nosocomial_patients_clause,
                                           infected_count = "3",
                                           patient_count = "10")))
    expect_identical(
      as.character(setup_definition("Reference-Report",
                                    "nosocomial_overall_sentence")),
      paste0("Overall, 5 severe infections were recorded, and 3 of 10 ",
             "patients had at least one."))
  })())
})

test_that("the withheld opening reads one patient in the singular", {
  # The withheld sentence agrees with the patients it counts, as the printed
  # severe sentence does: one patient reads "1 patient was included, but this
  # report withholds its severe-infection figures".
  local((function() {
    leaked <- c("params", "ref_counts", "dR", "sR", "reference_data",
                "show_section_nosocomial", "show_nosocomial_opening",
                "opening_flags_records", "nosocomial_opening_printable",
                "nosocomial_severe_withheld",
                "nosocomial_severe_infections_clause",
                "nosocomial_patients_clause", "nosocomial_overall_sentence")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    params <<- list(includeIntroductionTexts = TRUE,
                    includeIncidenceDensityTable = TRUE)
    base <- withheld_base()
    inc_slot <- list(incidence_density_rate_table = withheld_reference_slot(
      base, "incidence_density_rate_table"))
    reference_data <<- withheld_dataset_with_marks(
      inc_slot,
      list(list(table = "incidence_density_rate_table", part = "n",
                keys = c(inf = "si"))))
    ref_counts <<- list(n_patients = 1L, n_severe_infections = NA_integer_,
                        n_patients_with_severe_infection = NA_integer_)
    dR <<- list(numberOfSevereInfections = NA_character_,
                numberOfPatients = "1")
    setup_definition("Reference-Report", "show_section_nosocomial")
    setup_definition("Reference-Report", "show_nosocomial_opening")
    setup_definition("Reference-Report", "opening_flags_records")
    setup_definition("Reference-Report", "nosocomial_severe_withheld")
    setup_definition("Reference-Report", "nosocomial_opening_printable")
    setup_definition("Reference-Report",
                     "nosocomial_severe_infections_clause")
    expect_identical(
      as.character(nosocomial_severe_infections_clause),
      paste0("1 patient was included, but this report withholds its ",
             "severe-infection figures"))
    setup_definition("Reference-Report", "nosocomial_patients_clause")
    setup_definition("Reference-Report", "nosocomial_overall_sentence")
    expect_identical(
      as.character(nosocomial_overall_sentence),
      paste0("Overall, 1 patient was included, but this report withholds ",
             "its severe-infection figures."))
  })())
})

test_that("the nosocomial opening assembles at the section's lead-in", {
  # The content file prints the section's lead sentence and the opening's
  # own sentence beside it; the seam between them belongs to the render, so
  # the file is knitted as the render knits it. Where the opening's sentence
  # stands it reads after the lead-in with one space; where the joint
  # withholding leaves the opening silent the lead-in stands bare, with no
  # dangling space at the seam.
  local((function() {
    leaked <- c("params", "ref_counts", "dR", "sR", "reference_data",
                "show_section_nosocomial", "show_nosocomial_opening",
                "opening_flags_records", "overview_withheld_terms",
                "nosocomial_opening_printable", "nosocomial_severe_withheld",
                "nosocomial_severe_infections_clause",
                "nosocomial_patients_clause", "nosocomial_overall_sentence")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    params <<- list(includeIntroductionTexts = TRUE,
                    includeIncidenceDensityTable = TRUE)
    base <- withheld_base()
    slot <- function(name) withheld_reference_slot(base, name)
    inc_slot <- list(incidence_density_rate_table = slot(
      "incidence_density_rate_table"))
    opening <- function() {
      for (v in c("show_section_nosocomial", "show_nosocomial_opening",
                  "opening_flags_records", "nosocomial_severe_withheld",
                  "nosocomial_opening_printable",
                  "nosocomial_severe_infections_clause",
                  "nosocomial_patients_clause", "nosocomial_overall_sentence")) {
        setup_definition("Reference-Report", v)
      }
    }
    # The severe row withheld while the patients' count stands: the opening's
    # sentence follows the lead-in, joined by one space.
    reference_data <<- withheld_dataset_with_marks(
      inc_slot,
      list(list(table = "incidence_density_rate_table", part = "n",
                keys = c(inf = "si"))))
    ref_counts <<- list(n_patients = 10L, n_severe_infections = NA_integer_,
                        n_patients_with_severe_infection = NA_integer_)
    dR <<- list(numberOfSevereInfections = NA_character_,
                numberOfPatients = "10")
    opening()
    out <- methods_text("Reference-Report", "_nosocomial_infections.Rmd")
    expect_match(collapse_ws(out),
                 "focus of the NeoIPC Surveillance. Overall, 10 ",
                 fixed = TRUE)
    expect_no_match(out, "Surveillance\\. {2,}")
    # The note for figures the dataset could not print stands in the same
    # sentence, closed the same way.
    reference_data <<- list()
    opening()
    out <- methods_text("Reference-Report", "_nosocomial_infections.Rmd")
    expect_match(collapse_ws(out),
                 "NeoIPC Surveillance. Overall, no figures can be given",
                 fixed = TRUE)
    # The joint state leaves the opening silent: the lead-in stands bare,
    # the space standing inside the sentence's expression rather than the
    # static prose, so the line ends at the period with no trailing space.
    reference_data <<- withheld_dataset_with_marks(
      list(n_patients = slot("n_patients"), n_enrollments = slot("n_enrollments"),
           n_patient_days = slot("n_patient_days"),
           n_patients_with_severe_infection =
             slot("n_patients_with_severe_infection"),
           incidence_density_rate_table =
             slot("incidence_density_rate_table")),
      list(list(table = "n_patients", part = "total"),
           list(table = "n_enrollments"), list(table = "n_patient_days"),
           list(table = "n_patients_with_severe_infection", part = "n"),
           list(table = "incidence_density_rate_table", part = "n",
                keys = c(inf = "si"))))
    ref_counts <<- list(n_patients = NA_integer_,
                        n_severe_infections = NA_integer_,
                        n_patients_with_severe_infection = NA_integer_)
    dR <<- list(numberOfSevereInfections = format_integer(NA_integer_),
                numberOfPatients = format_integer(NA_integer_))
    opening()
    expect_identical(as.character(nosocomial_overall_sentence), "")
    out <- methods_text("Reference-Report", "_nosocomial_infections.Rmd")
    trimmed <- sub("[[:space:]]*\n+$", "", out)
    expect_no_match(trimmed, " $")
    expect_match(trimmed, "focus of the NeoIPC Surveillance\\.$")
  })())
})

test_that("an edition that withholds its overview's counts keeps the first sentence", {
  # The joint withholding rule: a report that withholds its overview's
  # counts withholds every row over patients or patient-days with them, the
  # severe row among them and the patients' count with them. The opening
  # then keeps only its first sentence — the counts behind its second are
  # gone together — and the overview's note names what is withheld, so the
  # opening needs no sentence of its own in this state. Neither dropped
  # string returns: the opening says its piece only where the patients'
  # count stands, and the patients clause stays silent.
  local((function() {
    leaked <- c("params", "ref_counts", "dR", "sR", "reference_data",
                "show_section_nosocomial", "show_nosocomial_opening",
                "opening_flags_records", "overview_withheld_terms",
                "nosocomial_opening_printable", "nosocomial_severe_withheld",
                "nosocomial_severe_infections_clause",
                "nosocomial_patients_clause", "nosocomial_overall_sentence")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    params <<- list(includeIntroductionTexts = TRUE,
                    includeIncidenceDensityTable = TRUE)
    base <- withheld_base()
    slot <- function(name) withheld_reference_slot(base, name)
    # The joint marking an edition that withholds its overview's counts
    # stores: the overview's counts, the patients' severe count beside
    # them, and the severe row with them all.
    reference_data <<- withheld_dataset_with_marks(
      list(n_patients = slot("n_patients"),
           n_enrollments = slot("n_enrollments"),
           n_patient_days = slot("n_patient_days"),
           n_patients_with_severe_infection =
             slot("n_patients_with_severe_infection"),
           incidence_density_rate_table =
             slot("incidence_density_rate_table")),
      list(list(table = "n_patients", part = "total"),
           list(table = "n_enrollments"),
           list(table = "n_patient_days"),
           list(table = "n_patients_with_severe_infection", part = "n"),
           list(table = "incidence_density_rate_table", part = "n",
                keys = c(inf = "si"))))
    # The blanked state as the engine's join leaves it.
    ref_counts <<- list(n_patients = NA_integer_,
                        n_severe_infections = NA_integer_,
                        n_patients_with_severe_infection = NA_integer_)
    dR <<- list(numberOfSevereInfections = format_integer(NA_integer_),
                numberOfPatients = format_integer(NA_integer_))
    setup_definition("Reference-Report", "show_section_nosocomial")
    setup_definition("Reference-Report", "show_nosocomial_opening")
    setup_definition("Reference-Report", "opening_flags_records")
    setup_definition("Reference-Report", "nosocomial_severe_withheld")
    expect_true(nosocomial_severe_withheld)
    setup_definition("Reference-Report", "nosocomial_opening_printable")
    expect_false(nosocomial_opening_printable)
    setup_definition("Reference-Report",
                     "nosocomial_severe_infections_clause")
    expect_identical(as.character(nosocomial_severe_infections_clause), "")
    setup_definition("Reference-Report", "nosocomial_patients_clause")
    expect_identical(nosocomial_patients_clause, "")
    setup_definition("Reference-Report", "nosocomial_overall_sentence")
    expect_identical(as.character(nosocomial_overall_sentence), "")
    # The overview's note then names what the opening left out; the
    # departments' count stays in the list, so the terms name the withheld
    # counts and no more.
    setup_definition("Reference-Report", "overview_withheld_terms")
    expect_identical(overview_withheld_terms,
                     c("numberOfPatients", "numberOfAdmissions",
                       "sumOfPatientDays", "meanSurveillanceTime"))
    # With the four gone together the note names all four, in the order the
    # list gives them, the last one closed by the serial comma's "and"; the
    # departments' count prints above it, unnamed.
    dR$numberOfDepartments <<- "3"
    dR$numberOfAdmissions <<- format_integer(NA_integer_)
    dR$sumOfPatientDays <<- format_integer(NA_integer_)
    dR$meanSurveillanceTime <<- format_integer(NA_integer_)
    out <- paste(capture.output(build_labelled_chunk(
      report_path("Reference-Report", "content", "_introduction-list.qmd"),
      "overview-list"), type = "output"), collapse = "\n")
    expect_true(grepl(sR$headerList$numberOfDepartments, out, fixed = TRUE))
    expect_false(grepl(sR$headerList$numberOfPatients, out, fixed = TRUE))
    expect_false(grepl(sR$headerList$numberOfAdmissions, out, fixed = TRUE))
    expect_false(grepl(sR$headerList$sumOfPatientDays, out, fixed = TRUE))
    expect_true(grepl(
      paste0("This report does not show the number of patient records, the ",
             "number of patient admissions, the sum of patient days, and ",
             "the mean surveillance time per admission."),
      out, fixed = TRUE))
    expect_null(sR[["nosocomial_patients_withheld_clause"]])
  })())
})

test_that("the patients clause ends at the infections in silence", {
  # The patients clause has no withheld branch: the engine withholds the
  # patients' counts only where the severe count goes too, and the clause ends
  # at the infections once that count cannot print, so a clause on a dataset
  # the engine writes never stands with its own counts withheld. A hand-marked
  # dataset pins the silence here — the severe count printing while the
  # patients' counts stand marked, a state the joint rule never produces; a
  # merely absent figure ends the clause the same way.
  local((function() {
    leaked <- c("params", "ref_counts", "dR", "sR", "reference_data",
                "show_section_nosocomial", "show_nosocomial_opening",
                "opening_flags_records", "nosocomial_opening_printable",
                "nosocomial_severe_infections_clause",
                "nosocomial_patients_clause", "nosocomial_overall_sentence")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    params <<- list(includeIntroductionTexts = TRUE,
                    includeIncidenceDensityTable = TRUE)
    base <- withheld_base()
    reference_data <<- withheld_dataset_with_marks(
      list(n_patients = withheld_reference_slot(base, "n_patients"),
           n_patients_with_severe_infection = withheld_reference_slot(
             base, "n_patients_with_severe_infection")),
      list(list(table = "n_patients", part = "total"),
           list(table = "n_patients_with_severe_infection", part = "n")))
    ref_counts <<- list(n_patients = NA_integer_, n_severe_infections = 5L,
                        n_patients_with_severe_infection = NA_integer_)
    dR <<- list(numberOfSevereInfections = "5",
                numberOfPatients = format_integer(NA_integer_))
    setup_definition("Reference-Report", "show_section_nosocomial")
    setup_definition("Reference-Report", "show_nosocomial_opening")
    setup_definition("Reference-Report", "opening_flags_records")
    setup_definition("Reference-Report", "nosocomial_opening_printable")
    expect_true(nosocomial_opening_printable)
    setup_definition("Reference-Report",
                     "nosocomial_severe_infections_clause")
    expect_identical(
      as.character(nosocomial_severe_infections_clause),
      as.character(severe_infections_clause(5L, "5", sR)))
    setup_definition("Reference-Report", "nosocomial_patients_clause")
    expect_identical(nosocomial_patients_clause, "")
    expect_identical(
      as.character(setup_definition("Reference-Report",
                                    "nosocomial_overall_sentence")),
      "Overall, 5 severe infections were recorded.")
    expect_null(sR[["nosocomial_patients_withheld_clause"]])
    # Pin: a blanked patients count whose coordinate is absent ends the
    # clause the same way.
    reference_data <<- list()
    setup_definition("Reference-Report", "nosocomial_patients_clause")
    expect_identical(nosocomial_patients_clause, "")
  })())
})

test_that("the prepared counts are the marked dataset's, blank or standing", {
  # The overview and the opening print what the `Preparing localised data`
  # chunk of the Reference Report derives into `ref_counts`; the prose
  # tests above hand that variable its staged values. This derives it from
  # a real marked dataset: the report's `Importing data` chunk loads one
  # stored reference dataset as `reference_data`, so the marks run on the
  # base's stored reference through the engine's own `withhold_cells()`,
  # and the counts §13.11.2 withholds together blank together — the
  # patients, admissions, and patient-days over whom the report's figures
  # stand, the patients with a severe infection with them, and the severe
  # row the opening names. What no mark reaches must stand at the stored
  # value, or the blanks would say nothing. The chunk's surgery read pulls
  # a column the surgery table stored at the pinned engine does not carry,
  # so this derives over a reference without that section — the shape the
  # chunk's own `NULL` guard keeps open.
  local((function() {
    leaked <- c("ref_counts", "ia_agent_table", "ia_total_row",
                "reference_data", "sR", "params")
    on.exit(rm(list = intersect(leaked, ls(globalenv())),
               envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    base <- withheld_base()
    marks <- list(
      list(table = "n_patients"),
      list(table = "n_enrollments"),
      list(table = "n_patient_days"),
      list(table = "n_patients_with_severe_infection"),
      list(table = "incidence_density_rate_table", part = "n",
           keys = c(inf = "si")))
    marked <- withheld_marked_reference(base, marks)
    marked$surgery_rate_table <- NULL
    reference_data <<- marked
    setup_definition("Reference-Report", "ia_agent_table")
    setup_definition("Reference-Report", "ia_total_row")
    setup_definition("Reference-Report", "ref_counts")
    expect_identical(ref_counts$n_patients, NA_integer_)
    expect_identical(ref_counts$n_enrollments, NA_integer_)
    expect_identical(ref_counts$n_patient_days, NA_integer_)
    expect_identical(ref_counts$n_patients_with_severe_infection, NA_integer_)
    expect_identical(ref_counts$n_severe_infections, NA_integer_)
    # What no mark reaches stands: the departments every report states and
    # the infectious-agent total the opening gives.
    expect_identical(ref_counts$n_departments, base$ref$n_departments)
    expect_false(any(vapply(
      list(ref_counts$n_departments, ref_counts$n_infectious_agents),
      function(x) length(x) != 1L || is.na(x), logical(1))))
    # Without the marks the same derivation gives the stored values, so
    # the blanks above come from the marks and not from the derivation.
    unmarked <- base$ref
    unmarked$surgery_rate_table <- NULL
    reference_data <<- unmarked
    setup_definition("Reference-Report", "ia_agent_table")
    setup_definition("Reference-Report", "ref_counts")
    expect_identical(ref_counts$n_patients, base$ref$n_patients$total)
    expect_identical(ref_counts$n_enrollments, base$ref$n_enrollments$total)
    expect_identical(ref_counts$n_patient_days,
                     base$ref$n_patient_days$total)
    si_n <- base$ref$incidence_density_rate_table$n[
      base$ref$incidence_density_rate_table$inf == "si"]
    expect_identical(ref_counts$n_severe_infections, si_n)
    expect_false(is.na(ref_counts$n_severe_infections))
  })())
})
