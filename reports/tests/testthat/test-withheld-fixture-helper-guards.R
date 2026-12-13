# The withheld fixture helpers raise through `rlang::abort()` with a class,
# so a broken mark or a wrong-shaped base is told apart from any other error
# without parsing its text, as the repository's R rule asks. These cases
# drive the base-shape guards with what they must not receive; each aborts
# with the fixture class, naming itself in the message.

if (!requireNamespace("neoipcr", quietly = TRUE)) {
  rlang::abort(
    paste0("neoipcr is required to mark the withheld fixtures; the CI ",
           "reports-test step installs the commit named in ",
           "reports/tests/fixtures/neoipcr-commit"),
    class = "neoipc_test_package_missing")
}

test_that("the withheld fixture helpers abort with the fixture class", {
  expect_error(withheld_reference_slot(list(), "n_patients"),
               class = "neoipc_withheld_fixture")
  expect_error(
    withheld_reference_slot(
      structure(list(ref = list()), class = "withheld_base"),
      "no_such_slot"),
    class = "neoipc_withheld_fixture")
  expect_error(withheld_marked_reference(list(), list()),
               class = "neoipc_withheld_fixture")
  expect_error(withheld_dataset_with_marks(list(list()), list()),
               class = "neoipc_withheld_fixture")
})

# `withheld_reference_lacking()` must hand the render the state the engine's
# own join emits for a reference dataset without the slot, never a hand-built
# shape: the derivation stands pinned to the engine beside it.
test_that("withheld_reference_lacking derives the state the engine's join emits", {
  base <- withheld_base()
  for (slot in c("incidence_density_rate_table", "surgery_rate_table",
                 "patients_exposed_table")) {
    ref <- base$ref
    ref[[slot]] <- NULL
    derived <- neoipcr::get_benchmark_data(own = base$own, ref = ref)[[slot]]
    expect_identical(withheld_reference_lacking(base, slot), derived)
  }
})
