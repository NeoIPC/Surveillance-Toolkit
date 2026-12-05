# The Partner Certificate's certified-period values come from the end forms
# of the department's stays, by `_setup.qmd`, read with the harness as the
# top-level assignment `stay_end_form_years`. Case 1 is a form of the
# department's stay recorded under another organisation unit, and it counts;
# case 2 is a form recorded under the department for another department's
# stay, and it does not. The fixtures hold no surveillance data; the event
# columns stand as neoipcr's `import_dhis2()` gives them, with the stay's
# department key beside the key of the unit the form was recorded under.
# Where the events carry no department of the stay — what an older neoipcr
# gives — the certificate leaves the period out and prints the note naming
# the release that introduced the column, from the top-level functions
# `events_carry_stay_department` and `certificate_period_block`. Those
# functions hold the decision the render makes, and the tests read them the
# way the harness reads `stay_end_form_years`; no test drives a Quarto
# render. Two tests instead evaluate the certificate's own content chunk,
# which pins the wiring of the block into the document body. One test pins
# the note's wording in the certificate's own string file, where a render
# would read it from.

certificate_department <- function() {
  tibble::tribble(
    ~department_key, ~hospital_key,
    "dept_certified", "hospital_one"
  )
}

certificate_end_forms <- function() {
  tibble::tribble(
    ~enrollment_department_key, ~event_department_key, ~event_type_key, ~occurredAt,
    # Case 1: the stay is the certified department's, its form recorded under
    # another unit. It counts, and it is the earliest of the certified forms.
    "dept_certified", "dept_neighbour", "end", as.Date("2021-03-05"),
    # Two ordinary end forms of the department's own stays.
    "dept_certified", "dept_certified", "end", as.Date("2022-08-10"),
    "dept_certified", "dept_certified", "end", as.Date("2023-06-15"),
    # Case 2: the form is recorded under the department for another
    # department's stay. It does not count, and its year would move the far
    # end of the certified period if it did.
    "dept_neighbour", "dept_certified", "end", as.Date("2030-01-02"),
    # An admission form, which does not end the stay. It does not count, and
    # its year would move the start of the certified period if it did.
    "dept_certified", "dept_certified", "adm", as.Date("2019-01-01")
  )
}

test_that("the certificate's end-form years follow the stay's department and not the recording unit", {
  setup_definition("Partner-Certificate", "stay_end_form_years")
  years <- stay_end_form_years(certificate_end_forms(), certificate_department())
  expect_identical(sort(years), c(2021, 2022, 2023))
})

certificate_period_strings <- function() {
  list(
    content = c(
      "funding statement",
      "IN ONE YEAR",
      "DURING A PERIOD",
      "the department at {hospital} took part",
      "{patient_count} newborns",
      "for the team",
      "Berlin,"
    ),
    period_unavailable_note = "PERIOD UNAVAILABLE NOTE"
  )
}

test_that("the certificate notices events that carry no department of the stay", {
  # NEOIPC-COMPAT(partner-certificate-stay-department): remove with the
  # branch it tests.
  setup_definition("Partner-Certificate", "events_carry_stay_department")
  old_events <- tibble::tribble(
    ~event_department_key, ~event_type_key, ~occurredAt,
    "dept_certified", "end", as.Date("2022-03-01")
  )
  expect_false(events_carry_stay_department(old_events))
  expect_true(events_carry_stay_department(certificate_end_forms()))
})

test_that("the period block names the line and the years when the years are there", {
  setup_definition("Partner-Certificate", "certificate_period_block")
  expect_identical(
    certificate_period_block(
      certificate_period_strings(), list(startYear = 2021, endYear = 2023)),
    c("DURING A PERIOD",
      "\\vspace*{1.25\\baselineskip}",
      "\\Huge \\bfseries 2021-2023\\normalsize \\normalfont",
      "\\vspace*{1.25\\baselineskip}"))
})

test_that("the period block names one year when the stay ends in the year it starts", {
  setup_definition("Partner-Certificate", "certificate_period_block")
  expect_identical(
    certificate_period_block(
      certificate_period_strings(), list(startYear = 2022, endYear = 2022)),
    c("IN ONE YEAR",
      "\\vspace*{1.25\\baselineskip}",
      "\\Huge \\bfseries 2022\\normalsize \\normalfont",
      "\\vspace*{1.25\\baselineskip}"))
})

test_that("the period block leaves the period out and gives the note when a year is missing", {
  # NEOIPC-COMPAT(partner-certificate-stay-department): remove with the
  # branch it tests; the note branch stands unset for no other reason.
  setup_definition("Partner-Certificate", "certificate_period_block")
  note <- c("PERIOD UNAVAILABLE NOTE", "\\vspace*{1.25\\baselineskip}")
  expect_identical(
    certificate_period_block(
      certificate_period_strings(), list(startYear = NULL, endYear = NULL)),
    note)
  expect_identical(
    certificate_period_block(
      certificate_period_strings(), list(startYear = 2021, endYear = NULL)),
    note)
})

test_that("the certificate's strings hold the note naming the release the period needs", {
  # NEOIPC-COMPAT(partner-certificate-stay-department): remove with the
  # branch it tests.
  strings <- yaml::read_yaml(
    report_path("Partner-Certificate", "content", "_sR.yaml"))
  expect_identical(
    strings$period_unavailable_note,
    paste0("The certified period cannot be shown, because computing it ",
           "needs version 0.0.0.9009 or later of the NeoIPC R package, ",
           "neoipcr."))
})

# The certificate's own content chunk, read as the render reads it: the
# resources, the data the render would carry, and the block read out of the
# setup. This pins the wiring of the block into the document body without a
# Quarto render.
certificate_body <- function(values) {
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  }, add = TRUE)
  old <- setwd(report_path("Partner-Certificate"))
  on.exit(setwd(old), add = TRUE)
  logDebug <<- function(...) invisible(NULL)
  suppressMessages(source("../common/helpers.R"))
  localeObj <<- list(language = "en")
  sR <<- get_string_resources(localeObj)
  assign("data", values, envir = globalenv())
  purled <- knitr::purl("_content.qmd", quiet = TRUE,
                        output = tempfile(fileext = ".R"))
  lines <- readLines(purled, warn = FALSE)
  sep <- grep("^## -{4}", lines)
  if (length(sep) < 1L) {
    rlang::abort("the purled content file shows no chunk to evaluate.")
  }
  capture.output(eval(
    parse(text = paste(lines[(sep[[1]] + 1L):length(lines)], collapse = "\n")),
    envir = globalenv()))
}

certificate_chunk_data <- function(startYear, endYear) {
  list(
    startYear = startYear,
    endYear = endYear,
    hospitalName = "Test Department",
    nPatients = 12L,
    signatory = "Test Signatory",
    signatureImagePath = "signature.png"
  )
}

test_that("the content chunk prints the note in the body with the department sentence after it", {
  # NEOIPC-COMPAT(partner-certificate-stay-department): remove with the
  # branch it tests.
  setup_definition("Partner-Certificate", "certificate_period_block")
  strings <- yaml::read_yaml(
    report_path("Partner-Certificate", "content", "_sR.yaml"))
  body <- certificate_body(certificate_chunk_data(NULL, NULL))
  note_at <- grep(strings$period_unavailable_note, body, fixed = TRUE)
  hospital_at <- grep("Test Department", body, fixed = TRUE)
  expect_gte(length(note_at), 1L)
  expect_gte(length(hospital_at), 1L)
  expect_gt(hospital_at[[1]], note_at[[1]])
  expect_false(any(grepl("\\Huge \\bfseries", body, fixed = TRUE)))
})

test_that("the content chunk prints the period lines where the years are there", {
  setup_definition("Partner-Certificate", "certificate_period_block")
  strings <- yaml::read_yaml(
    report_path("Partner-Certificate", "content", "_sR.yaml"))
  body <- certificate_body(certificate_chunk_data(2021, 2023))
  expect_true(any(grepl(strings$content[3], body, fixed = TRUE)))
  expect_true(any(grepl(
    "\\Huge \\bfseries 2021-2023\\normalsize \\normalfont", body,
    fixed = TRUE)))
  expect_false(any(grepl(strings$period_unavailable_note, body, fixed = TRUE)))
})
