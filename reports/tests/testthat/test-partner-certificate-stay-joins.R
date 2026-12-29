# The Partner Certificate's certified-period values come from the end forms
# of the department's stays, by `_setup.qmd`, read with the harness as the
# top-level assignment `stay_end_form_years`. Case 1 is a form of the
# department's stay recorded under another organisation unit, and it counts;
# case 2 is a form recorded under the department for another department's
# stay, and it does not. The fixtures hold no surveillance data; the event
# columns stand as neoipcr's `import_dhis2()` gives them, with the stay's
# department key beside the key of the unit the form was recorded under.
# The block with the period comes from the top-level function
# `certificate_period_block`, which the tests read in the same way; no test
# drives a Quarto render. Two tests evaluate the certificate's own content
# chunk instead, which pins the wiring of the block into the document body and
# the path of the signature.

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
    )
  )
}

# The hospital the block sets in the sentence, as the render gives it.
certificate_hospital <- function(name) {
  paste(
    "\\vspace*{1.25\\baselineskip}",
    paste0("\\large \\bfseries ", name, "\\normalsize \\normalfont"),
    "\\vspace*{1.25\\baselineskip}",
    sep = "\n\n"
  )
}

# The block interpolates its sentence with the helpers, as the render does:
# it defines the block's own chunk and the helpers above it, so a test that
# calls the block loads the helpers into the global environment the way the
# setup does and takes them out again.
with_certificate_helpers <- function(code) {
  old <- setwd(report_path("Partner-Certificate"))
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
    setwd(old)
  })
  suppressMessages(source("../common/helpers.R"))
  code
}

test_that("the period block names the line and the years when the years are there", {
  setup_definition("Partner-Certificate", "certificate_period_block")
  expect_identical(
    with_certificate_helpers(certificate_period_block(
      certificate_period_strings(),
      list(startYear = 2021, endYear = 2023, hospitalName = "Test Hospital"))),
    c("DURING A PERIOD",
      "\\vspace*{1.25\\baselineskip}",
      "\\Huge \\bfseries 2021-2023\\normalsize \\normalfont",
      "\\vspace*{1.25\\baselineskip}",
      paste0("the department at ", certificate_hospital("Test Hospital"),
             " took part")))
})

test_that("the period block names one year when the stay ends in the year it starts", {
  setup_definition("Partner-Certificate", "certificate_period_block")
  expect_identical(
    with_certificate_helpers(certificate_period_block(
      certificate_period_strings(),
      list(startYear = 2022, endYear = 2022, hospitalName = "Test Hospital"))),
    c("IN ONE YEAR",
      "\\vspace*{1.25\\baselineskip}",
      "\\Huge \\bfseries 2022\\normalsize \\normalfont",
      "\\vspace*{1.25\\baselineskip}",
      paste0("the department at ", certificate_hospital("Test Hospital"),
             " took part")))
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

test_that("the certificate shows a signature that lies outside the report's folder", {
  setup_definition("Partner-Certificate", "certificate_period_block")
  folder <- withr::local_tempdir()
  file.create(file.path(folder, "a signature.png"))
  # The build gives the path with the separators of the system.
  given <- file.path(folder, "..", basename(folder), "a signature.png")
  if (.Platform$OS.type == "windows") given <- chartr("/", "\\", given)
  body <- certificate_body(utils::modifyList(
    certificate_chunk_data(2021, 2023), list(signatureImagePath = given)))
  named <- sub("^!\\[\\]\\((.*)\\)\\{fig-align.*$", "\\1", grep("^!\\[\\]\\(", body, value = TRUE))
  expect_length(named, 1L)
  # Markdown takes a backslash before a punctuation character for its escape.
  expect_true(file.exists(gsub("\\\\([[:punct:]])", "\\1", named)), label = named)
})

test_that("the content chunk prints the period lines", {
  setup_definition("Partner-Certificate", "certificate_period_block")
  strings <- yaml::read_yaml(
    report_path("Partner-Certificate", "content", "_sR.yaml"))
  body <- certificate_body(certificate_chunk_data(2021, 2023))
  expect_true(any(grepl(strings$content[3], body, fixed = TRUE)))
  # The signature block's date line: its standfirst with today's named date.
  expect_true(any(grepl(paste0(strings$content[7],
                               " \\d{1,2} [A-Z][a-z]+ \\d{4}"), body)))
  expect_true(any(grepl(
    "\\Huge \\bfseries 2021-2023\\normalsize \\normalfont", body,
    fixed = TRUE)))
  expect_true(any(grepl(
    "the neonatal department at \\vspace*{1.25\\baselineskip}", body,
    fixed = TRUE)))
  expect_identical(
    length(grep(
      "\\large \\bfseries Test Department\\normalsize \\normalfont", body,
      fixed = TRUE)),
    1L)
})
