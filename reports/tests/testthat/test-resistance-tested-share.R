# Pins the Tested column of the resistance tables: the engine's `tested_*`
# names are read behind `any_of()` guards, so nothing would fail if upstream
# renamed a column — the table would simply print without it and the suite
# would stay green. These tests build both reports' resistance table from the
# engine-shaped fixtures, which carry the `tested_*` columns, and read the
# built table: the column's name, its place beside the count, the footnotes
# defining and flagging the measure, the widths' sum, and the share standing
# no narrower than the rate whose interval it carries.
#
#   Rscript reports/tests/run-report-tests.R

if (!requireNamespace("gt", quietly = TRUE)) {
  # testthat turns a failed `library()` into a skip, and a skipped file
  # is green: the rename protection these tests exist for would silently
  # vanish wherever gt is absent, so its absence fails the suite instead.
  stop("gt is required to build the resistance tables these tests read")
}

# The render harness — the setup, the chunk extraction, `render_case`, and
# the table readers — is `helper-report-render.R`, shared with the
# microbiological-testing and secondary-BSI table tests.

test_that("the Partner resistance table prints the Tested column beside the
           count, each sparse mark on its own cell and its own footnote", {
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    infectious_agent_resistance_rate_table = fixture_resistance_own()),
    label = "tbl-organism-resistance-rate")

  labels <- shown_labels(tbl)
  expect_true(header_en$tested %in% labels)
  expect_true(match(header_en$count, labels) <
                match(header_en$tested, labels))
  expect_true(match(header_en$tested, labels) <
                match(header_en$rate, labels))

  expect_match(paste(unlist(tbl$`_footnotes`$footnotes), collapse = "\n"),
    "The infections of your department with a resistance test result for the category",
    fixed = TRUE)
  expect_equal(sum(declared_widths(tbl)), 100, tolerance = 1e-6)

  # The second row is Tested-sparse under a sound rate and the fourth
  # rate-sparse under a sound Tested share: each mark sits on its own
  # cell and cites its own denominator, not one note shared between
  # columns that speak of different events.
  tested_notes <- cell_footnotes(tbl, header_en$tested)
  expect_equal(names(tested_notes), "2")
  expect_match(tested_notes[[1]],
    "The equivalent of fewer than 16 independent infections with an infectious agent to which this category applies in the denominator; the share is uncertain, as its confidence interval shows.",
    fixed = TRUE)
  count_notes <- cell_footnotes(tbl, header_en$count)
  expect_equal(names(count_notes), "4")
  expect_match(count_notes[[1]],
    "The equivalent of fewer than 16 independent infections with a result for an infectious agent at or beneath the row in the denominator; the share is uncertain, as its confidence interval shows.",
    fixed = TRUE)
})

test_that("the Partner Tested column stands no narrower than the rate
           column whose interval it carries, at the default setting", {
  tbl <- render_case("Partner-Report", "rate", "benchmark_data", list(
    infectious_agent_resistance_rate_table = fixture_resistance_own()),
    label = "tbl-organism-resistance-rate")
  widths <- declared_widths(tbl)
  expect_equal(sum(widths), 100, tolerance = 1e-6)
  expect_gte(unname(widths[header_en$tested]),
             unname(widths[header_en$rate]))
})

test_that("the Reference resistance table prints the Tested column with
           intervals off, each sparse mark on its own cell and its own
           footnote, without overrunning the page", {
  gt_tbl <- render_case("Reference-Report", "none", "reference_data", list(
    infectious_agent_resistance_rate_table = fixture_resistance_ref()),
    label = "tbl-organism-resistance-rate")

  labels <- shown_labels(gt_tbl)
  expect_true(header_en$tested %in% labels)
  expect_true(match(header_en$count, labels) <
                match(header_en$tested, labels))
  expect_true(match(header_en$tested, labels) <
                match(header_en$pooled, labels))

  expect_match(paste(unlist(gt_tbl$`_footnotes`$footnotes), collapse = "\n"),
    "The resistance test rate calculated across all departments", fixed = TRUE)
  expect_equal(sum(declared_widths(gt_tbl)), 100, tolerance = 1e-6)

  tested_notes <- cell_footnotes(gt_tbl, header_en$tested)
  expect_equal(names(tested_notes), "2")
  expect_match(tested_notes[[1]],
    "The equivalent of fewer than 16 independent infections with an infectious agent to which this category applies in the denominator; the share is uncertain.",
    fixed = TRUE)
  count_notes <- cell_footnotes(gt_tbl, header_en$count)
  expect_equal(names(count_notes), "4")
  expect_match(count_notes[[1]],
    "The equivalent of fewer than 16 independent infections with a result for an infectious agent at or beneath the row in the denominator; the share is uncertain.",
    fixed = TRUE)
})

test_that("a resistance table from before the engine prints neither the
           Tested column nor the internal ontology path", {
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    organism_resistance_rate_table = fixture_resistance_old()),
    label = "tbl-organism-resistance-rate")

  expect_false(header_en$tested %in% shown_labels(tbl))
  # The 0.0.0.9008 benchmark keeps the ontology path under its unsuffixed
  # name, which the exclusion must drop beside the engine's suffixed ones.
  expect_false(".ontology_path" %in% shown_labels(tbl))
  expect_equal(sum(declared_widths(tbl)), 100, tolerance = 1e-6)
})
