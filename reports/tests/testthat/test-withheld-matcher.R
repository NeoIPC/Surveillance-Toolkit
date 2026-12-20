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
