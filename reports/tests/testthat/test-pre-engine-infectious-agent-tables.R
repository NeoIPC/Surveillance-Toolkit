# The engine's infectious-agent tables carry bookkeeping columns no cell
# shows, and the benchmark join gives the ontology path suffixed names. A
# dataset stored before those names arrived holds the node's path under the
# unsuffixed `.ontology_path`, so every chunk that can render both shapes
# excludes it beside the suffixed names. Each such exclusion needs its own
# pre-engine render: without one, the exclusion could go missing and every
# test would stay green while the printed table leaks the internal column.

test_that("a Partner resistant-infectious-agent table from before the engine prints no internal ontology path", {
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    abr_infection_rate_table = fixture_abr_old()),
    label = "tbl-abr-infection-rate")

  expect_false(".ontology_path" %in% shown_labels(tbl))
  expect_equal(sum(declared_widths(tbl)), 100, tolerance = 1e-6)
})

test_that("a Partner per-agent table from before the engine prints no internal ontology path", {
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    infectious_agent_detection_rate_per_agent_table = fixture_agent_old()),
    label = "tbl-agent-per-infection-rate")

  expect_false(".ontology_path" %in% shown_labels(tbl))
  expect_equal(sum(declared_widths(tbl)), 100, tolerance = 1e-6)

  # Its rows count infectious agents and not infections, so none of the notes
  # on the engine's shares may stand beneath it.
  notes <- vapply(tbl$`_footnotes`$footnotes, as.character, "")
  expect_match(notes, "Number of infectious agents that were detected",
               fixed = TRUE, all = FALSE)
  expect_no_match(notes, "Identified:|Total:|an infectious agent of the row")
})
