# The reports' matcher answers the coverage rule of neoipcr's internal
# `withheld_is_withheld()` (R/calc-api.R:3049-3080 of the commit named in
# reports/tests/fixtures/neoipcr-commit) over the cases the two sides share in
# `helper-withheld-rule.R`; the engine itself answers the same table in
# `test-withheld-engine-oracle.R`. `withheld.R` names the rule's lines.

test_that("the matcher answers the shared rule's cases", {
  for (case in withheld_rule_cases()) {
    index <- withheld_rule_case_index(case)
    expect_equal(
      withheld_is_withheld(index, case$table, part = case$part,
                           keys = case$keys),
      case$expect,
      info = case$label)
  }
})

# The engine records every coordinate the dataset cases below mark, so
# it is required where they begin: without it a green file would vouch for
# marking that never happened. The CI reports-test step installs the pinned
# commit; a local run names a library carrying it on the library path. The
# rule cases above answer the reports' matcher alone and stand without it.

if (!requireNamespace("neoipcr", quietly = TRUE)) {
  rlang::abort(
    paste0("neoipcr is required to mark the withheld fixtures; the CI ",
           "reports-test step installs the commit named in ",
           "reports/tests/fixtures/neoipcr-commit"),
    class = "neoipc_test_package_missing")
}

test_that("the matcher reads a dataset's own slot and a benchmark's named entry", {
  dataset <- withheld_dataset_with_marks(
    list(n_patients = withheld_reference_slot(withheld_base(),
                                              "n_patients")),
    list(list(table = "n_patients", part = "total")))
  index <- dataset$withheld
  expect_true(withheld_is_withheld(dataset, "n_patients", part = "total"))
  expect_false(withheld_is_withheld(dataset, "n_patients",
                                    part = "severe_infection"))
  benchmark <- list(ref = index)
  expect_true(withheld_is_withheld(benchmark, "n_patients", part = "total",
                                   dataset_name = "ref"))
  # A dataset named in no entry of the exported index withholds nothing
  # (R/calc-api.R:743-753 at the pinned commit: the entry appears only for
  # a dataset with rows in its index).
  expect_false(withheld_is_withheld(benchmark, "n_patients", part = "total",
                                    dataset_name = "own"))
})

test_that("an empty or absent index answers nothing", {
  expect_false(withheld_is_withheld(withheld_mark_cells_empty_index(),
                                    "n_patients", part = "total"))
  expect_false(withheld_is_withheld(list(), "n_patients", part = "total"))
  expect_false(withheld_is_withheld(
    withheld_dataset_with_marks(list()), "n_patients", part = "total"))
})

test_that("a malformed query key is refused, as the engine refuses it", {
  index <- withheld_dataset_with_marks(
    list(n_patients = withheld_reference_slot(withheld_base(),
                                              "n_patients")),
    list(list(table = "n_patients", part = "total")))$withheld
  # An unnamed key would sign as no key at all and let a whole-table mark
  # answer for a row; the engine refuses the same query (`.withheld_keys`,
  # R/calc-api.R:3122-3140 at the pinned commit).
  expect_error(withheld_is_withheld(index, "n_patients", part = "total",
                                    keys = c("si")),
               class = "neoipc_withheld_unnamed_keys")
  expect_error(withheld_is_withheld(index, "n_patients", part = "total",
                                    keys = c(inf = "si", inf = "bsi")),
               class = "neoipc_withheld_unnamed_keys")
  # A well-formed query is answered by the rule, not refused: the index's
  # keyless mark over `n_patients` constrains no key of the table, so it
  # covers a fuller key inside that table as the coverage rule gives it.
  expect_true(withheld_is_withheld(index, "n_patients", part = "total",
                                   keys = c(inf = "si")))
})

# Which printed rows the reference quartiles are withheld from, as the
# Partner setup reads it (`reports/Partner-Report/_setup.qmd`, state
# `reference_withheld`): the reading answers each printed row through the
# matcher at the quartile parts alone, so a row taken on one of its
# quartiles is covered and its neighbours are not. The marks name two
# rows of the incidence table's engine grid, one on its third quartile
# and one on its first.
test_that("the quartile reading covers a printed row withheld on one of its
           quartiles alone", {
  slot <- "incidence_density_rate_table"
  base <- withheld_base()
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(withheld_reference_slot(base, slot)), slot),
    list(list(table = slot, part = "q3", keys = c(inf = "nec")),
         list(table = slot, part = "q1", keys = c(inf = "si"))))
  table_data <- data.frame(inf = c("si", "bsi", "nec"),
                           stringsAsFactors = FALSE)
  covered <- withheld_reference_quartile_rows(ds$withheld, slot, table_data)
  expect_equal(covered, c(TRUE, FALSE, TRUE))
})

# The reports' mirror of the engine's key columns: the reading above locates
# marks by these columns, and the engine keys each slot's marks by
# `.withheld_key_columns` (R/calc-api.R:3177-3194 at the pin). The mirror
# and the engine must agree slot for slot, or a mark locates rows the
# reading never finds. The engine's internal list answers through the
# installed pin, which the CI reports-test step installs.
test_that("the reports' slot key columns mirror the engine's at the pin", {
  expect_identical(withheld_slot_key_columns,
                   neoipcr:::.withheld_key_columns)
})
