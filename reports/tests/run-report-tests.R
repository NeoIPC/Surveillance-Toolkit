# Runs the reports' R helpers' unit tests against the engine-shaped fixtures
# under `testthat/`. Run from the repository root:
#
#   Rscript reports/tests/run-report-tests.R
#
# With an argument of the form m/k it runs part m of k instead of the whole
# suite: the parts divide the folder's listing by round-robin, so every file
# stands in exactly one part and a new test file joins a part without anyone
# entering it. A part that cannot be read, a part out of the form m/k, and a
# part without a file are refused before anything runs.
#
# The helpers under test live in `reports/common/` and in the reports' own
# directories — the outlier framework `metric-states.R` stands in
# `reports/Partner-Report/`, which that report's `_setup.qmd` sources alone —
# and `testthat/helper-report-common.R` sources the same files the render
# does, so what the tests prove here holds in the render for everything the
# helpers do. The suite needs neoipcr at the commit
# reports/tests/fixtures/neoipcr-commit names: the engine-oracle file answers
# its case table against that installation and is not skipped, the action
# .github/actions/setup-r installs the commit on CI, and a local run installs
# it into any library R sees, pointing R_LIBS at one of its own if need be.

if (!requireNamespace("testthat", quietly = TRUE)) {
  rlang::abort(
    "The package 'testthat' is required to run the reports' helper tests.",
    class = "reports_testthat_missing")
}

if (!file.exists("reports/tests/tools/report-test-parts.R")) {
  # Named before the source so the refusal says the rule: the relative paths of
  # this script and its suite assume the repository root, as the header says.
  rlang::abort(
    paste0("reports/tests/tools/report-test-parts.R cannot be read;",
           " run from the repository root, as the header says."),
    class = "reports_test_folder_unreadable")
}

source("reports/tests/tools/report-test-parts.R")

args <- commandArgs(trailingOnly = TRUE)
if (length(args) > 1L) {
  rlang::abort(
    paste0("this script takes at most one argument, a part of the form m/k;",
           " ", length(args), " were given."),
    class = "reports_test_part_spec")
}

filter <- NULL
if (length(args) == 1L) {
  if (!dir.exists("reports/tests/testthat")) {
    rlang::abort(
      paste0("the suite folder reports/tests/testthat cannot be read;",
             " run from the repository root, as the header says."),
      class = "reports_test_folder_unreadable")
  }
  spec <- .report_test_part_spec(args[[1]])
  files <- .report_test_files("reports/tests/testthat")
  # The ambiguity check covers the whole suite, not just this part: one file of
  # an ambiguous pair can stand in another part's filter, while the filter
  # alternates only the shortening of this part's own names.
  .report_test_stems(files)
  part_files <- .report_test_part(files, spec$part, spec$parts)
  filter <- .report_test_filter(.report_test_stems(part_files))
}

reporter <- testthat::default_reporter()
if (identical(reporter, "Progress") && !cli::is_dynamic_tty()) {
  # Outside a terminal the progress reporter cannot overwrite its status line
  # and prints a new one ten times a second, which buries the log; without the
  # update interval it still prints the result line of each file, the failures,
  # and the summary. An agent run chooses testthat's shorter reporter here and
  # keeps it, and cli comes with testthat, so no package joins the install.
  reporter <- testthat::ProgressReporter$new(update_interval = Inf)
}

testthat::test_dir("reports/tests/testthat", reporter = reporter,
                   filter = filter, stop_on_failure = TRUE)
