# The stored datasets of `reports/tests/fixtures/`, produced by its
# `generate-datasets.R` with neoipcr at the commit `neoipcr-commit` names.
# Their provenance and regeneration are that script's header; what it says
# to expect on the round trip: the tables and `table_contributors` return
# from the JSON exactly, and the figures' `density` points quantized to
# `serializeJSON`'s default of eight decimals — up to six significant
# digits at a density's size — which nothing here asserts on.
#
# All load through the same call a report render's `_setup.qmd` uses on a
# stored dataset, so the datasets reach the getter still classed and hand
# back their stored tables there. `table_contributors` is hand-shaped in
# that script: the engine writes no such slot yet, and the script shapes
# the slot's entries from the tables' own counts.

fixture_json_path <- function(name) {
  rel <- file.path("..", "fixtures", name)
  if (file.exists(rel)) rel else file.path("reports", "tests", "fixtures", name)
}

load_fixture_dataset <- function(name) {
  path <- fixture_json_path(name)
  jsonlite::unserializeJSON(readChar(path, file.info(path)$size))
}

fixture_reference_dataset <- function() {
  load_fixture_dataset("reference-dataset.json")
}

fixture_calc_reference_dataset <- function() {
  load_fixture_dataset("calc-reference-dataset.json")
}

fixture_calc_benchmark_dataset <- function() {
  load_fixture_dataset("calc-benchmark-dataset.json")
}
