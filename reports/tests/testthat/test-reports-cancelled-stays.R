# Pins that both reports and the standalone generator ask the import for the
# cancelled enrolments it would otherwise drop. neoipcr's
# `include_incomplete = "enrollments"` no longer brings an enrolment a
# cancellation ended; only `include_cancelled_enrollments = TRUE` does. The
# Patient Data Report answers access requests under GDPR Article 15, so it must
# not silently omit a person's cancelled stays. Each test reads the dataset
# options from the report's own top-level assignment, never from what the report
# hands the import: `neoipcr::dhis2_dataset_options()` is a pure constructor, so
# reading its result reaches no network.

suppressPackageStartupMessages(library(neoipcr))

# The dataset options a report builds, read from its own top-level assignment.
# `bindings` supplies the few globals that assignment reads (a parameter, the
# department filter, the locale); they stand in the global environment for the
# read and are removed after it, so nothing leaks to the next test. The report's
# _setup.qmd is render machinery and is never sourced whole.
report_dataset_options <- function(report, bindings) {
  old <- ls(globalenv(), all.names = TRUE)
  for (nm in names(bindings)) {
    assign(nm, bindings[[nm]], envir = globalenv())
  }
  on.exit({
    added <- setdiff(ls(globalenv(), all.names = TRUE), old)
    if (length(added)) rm(list = added, envir = globalenv())
  })
  setup_definition(report, "dataset_options")
}

test_that("the Patient Data Report asks the import for cancelled enrolments", {
  opts <- report_dataset_options("Patient-Data-Report", list(
    department_code = "TEST_DEP",
    locale = "C"))
  expect_true(isTRUE(opts$include_cancelled_enrollments))
})

test_that("the Validation Report asks the import for cancelled enrolments", {
  opts <- report_dataset_options("Validation-Report", list(
    departmentFilter = NULL,
    params = list(includeTestData = FALSE),
    locale = "C"))
  expect_true(isTRUE(opts$include_cancelled_enrollments))
})

# The dataset options the standalone generator builds, read from its own
# top-level `ds_opt` assignment. The whole script parses its arguments and logs
# before the import, which this coverage of the dataset options does not run.
r_assignment_value <- function(path, name, bindings) {
  old <- ls(globalenv(), all.names = TRUE)
  for (nm in names(bindings)) {
    assign(nm, bindings[[nm]], envir = globalenv())
  }
  on.exit({
    added <- setdiff(ls(globalenv(), all.names = TRUE), old)
    if (length(added)) rm(list = added, envir = globalenv())
  })
  e <- Filter(function(x) is.call(x) && identical(as.character(x[[1]]), "<-") &&
                identical(as.character(x[[2]]), name), as.list(parse(path)))
  if (length(e) != 1L) {
    rlang::abort(paste0("`", name, "` is not assigned exactly once at the top level"))
  }
  eval(e[[1L]], envir = globalenv())
  get(name, envir = globalenv())
}

test_that("the standalone Patient Data generator asks the import for cancelled enrolments", {
  opts <- r_assignment_value(
    report_path("Patient-Data-Report", "Generate-PatientData.R"), "ds_opt",
    list(department_code = "TEST_DEP"))
  expect_true(isTRUE(opts$include_cancelled_enrollments))
})
