# Loads the new-shape antibiotic fixtures the reports' tests read. The
# fixtures were produced by reports/tests/tools/generate-antibiotic-shape-fixtures.R
# from neoipcr's merged get_benchmark_data output — the exact object a report
# reads after unserializeJSON + rename_legacy_antibiotic_table — so the render
# tests drive the reports against neoipcr's real December shape, not a hand-
# written sketch of it. Regenerate with the generator before a report-side
# change lands; its self-check refuses to write if the classifier states drift.

# The fixture directory, from wherever the test runs. report_path() reaches the
# report tree from either the test tree or the repository root; the fixtures sit
# one directory above testthat/ on either path.
antibiotic_fixture_path <- function(name) {
  direct <- file.path("..", "fixtures", name)
  if (file.exists(direct)) return(normalizePath(direct, mustWork = TRUE))
  from_root <- file.path("reports", "tests", "fixtures", name)
  normalizePath(from_root, mustWork = TRUE)
}

# The serialized stored dataset a report reads, in the shape it holds after
# unserializeJSON. rename_legacy_antibiotic_table() lives in each report's
# _setup.qmd and is not sourced by the render harness; the fixtures already
# carry the renamed slot, so a test that drives a report needs no extra step.
antibiotic_fixture <- function(name) {
  path <- antibiotic_fixture_path(name)
  jsonlite::unserializeJSON(readChar(path, file.info(path)$size, useBytes = TRUE))
}

# The three fixtures together, for a case that runs both the own and reference
# side as the report's setup would.
antibiotic_shape_benchmark <- function() antibiotic_fixture("antibiotic-shape-benchmark.json")
antibiotic_shape_own <- function() antibiotic_fixture("antibiotic-shape-own.json")
antibiotic_shape_reference <- function() antibiotic_fixture("antibiotic-shape-reference.json")
