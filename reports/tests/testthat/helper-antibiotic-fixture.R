# Loads the new-shape antibiotic fixtures the reports' tests read. The
# fixtures were produced by reports/tests/tools/generate-antibiotic-shape-fixtures.R
# from neoipcr's merged get_benchmark_data output — the exact object a report
# reads after unserializeJSON + rename_legacy_antibiotic_table — so the render
# tests drive the reports against neoipcr's real days-of-therapy shape, not a hand-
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
# unserializeJSON. rename_legacy_antibiotic_table() is defined in the Partner
# Report's _setup.qmd, the only report setup that needs it, applied there on the
# report's own read, and not sourced by the render harness; the fixtures already
# carry the renamed slot, so a test that drives a report needs no extra step.
antibiotic_fixture <- function(name) {
  path <- antibiotic_fixture_path(name)
  jsonlite::unserializeJSON(readChar(path, file.info(path)$size, useBytes = TRUE))
}

# The fixtures the tests read. There is no own-only fixture file: the own-only
# case is derived from the benchmark fixture by fixture_antibiotic_new_own_render()
# in helper-antibiotic-shape.R.
antibiotic_shape_benchmark <- function() antibiotic_fixture("antibiotic-shape-benchmark.json")
antibiotic_shape_reference <- function() antibiotic_fixture("antibiotic-shape-reference.json")

# The stored earlier-shape reference, the classed neoipcr_ref_ds the release tag
# v0.0.0.9008 wrote (see
# reports/tests/tools/generate-antibiotic-shape-reference-stored.R). A Reference
# render reads it with the days-of-therapy getter and so renders the earlier shape, as a
# stored dataset reaches the reports. NEOIPC-PERMANENT(dataset-format): a stored
# dataset holds the earlier shape forever.
antibiotic_shape_reference_stored <- function() antibiotic_fixture("antibiotic-shape-reference-stored.json")

# The not-comparable benchmark: an earlier-shape department benchmarked against the
# days-of-therapy reference, which get_benchmark_data() refuses to join (no stamps), so
# its antibiotic table holds the department's own earlier figures and empty
# reference columns, with the table recorded in not_comparable. See
# reports/tests/tools/generate-antibiotic-shape-earlier-benchmark.R. The render test
# drives the report against exactly what the merge returns, not a hand-trimmed
# table. NEOIPC-PERMANENT(dataset-format): a stored dataset holds the earlier shape
# forever.
antibiotic_shape_benchmark_earlier <- function() antibiotic_fixture("antibiotic-shape-benchmark-earlier.json")
