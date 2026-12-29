# The Pooled column of the Partner Report's two resistance tables names its
# measure in its footnote. On engine data that measure is the engine's, not
# the one the tables printed before: the resistant-infectious-agent table's
# is the infection rate with resistant infectious agents per 1000
# patient-days, the resistance table's the infectious-agent resistance rate.
# The Partner layer's `rate_footnote_engine` stands for the department's own
# figure, so the Pooled column reads a key of its own; without these tests
# that selection could print the older measure's name on engine data, or the
# engine's name on a pre-engine table, and every test would stay green.

if (!requireNamespace("gt", quietly = TRUE)) {
  # testthat turns a failed `library()` into a skip, and a skipped file
  # is green: what these tests guard would silently vanish wherever gt
  # is absent, so its absence fails the suite instead.
  stop("gt is required to build the resistance tables these tests read")
}

test_that("the Partner engine resistance table footnotes its Pooled column
           as the engine's measure", {
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    infectious_agent_resistance_rate_table = fixture_resistance_own()),
    label = "tbl-organism-resistance-rate")
  notes <- paste(unlist(tbl$`_footnotes`$footnotes), collapse = "\n")
  expect_match(notes,
    "The infectious-agent resistance rate calculated across all departments: the infections with a result",
    fixed = TRUE)
  expect_no_match(notes, "across all infants from all departments",
    fixed = TRUE)
})

test_that("the Partner resistance table from before the engine keeps its
           Pooled footnote's measure", {
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    infectious_agent_resistance_rate_table = fixture_resistance_old()),
    label = "tbl-organism-resistance-rate")
  notes <- paste(unlist(tbl$`_footnotes`$footnotes), collapse = "\n")
  expect_match(notes,
    "The infectious-agent-specific resistance rate calculated across all infants from all departments",
    fixed = TRUE)
  expect_no_match(notes, "infectious-agent resistance rate", fixed = TRUE)
})

test_that("the Partner engine resistant-infectious-agent table footnotes its
           Pooled column as the engine's measure", {
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    abr_infection_rate_table = fixture_abr_own()),
    label = "tbl-abr-infection-rate")
  notes <- paste(unlist(tbl$`_footnotes`$footnotes), collapse = "\n")
  expect_match(notes,
    "The infection rate with resistant infectious agents calculated across all departments: the infections per 1000 patient-days",
    fixed = TRUE)
  expect_no_match(notes, "across all infants from all departments",
    fixed = TRUE)
})

test_that("the Partner resistant-infectious-agent table from before the
           engine keeps its Pooled footnote's measure", {
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    abr_infection_rate_table = fixture_abr_old()),
    label = "tbl-abr-infection-rate")
  notes <- paste(unlist(tbl$`_footnotes`$footnotes), collapse = "\n")
  expect_match(notes,
    "The infection rate with resistant infectious agents calculated across all infants from all departments",
    fixed = TRUE)
  expect_no_match(notes, "across all departments:", fixed = TRUE)
})
