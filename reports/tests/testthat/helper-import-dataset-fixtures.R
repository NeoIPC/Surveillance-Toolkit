# Raw datasets in the shape neoipcr's `import_dhis2()` hands a report's data
# step, for the tests that drive that step itself. The file
# `fixtures/import-exposure-patients.json`, read below, holds
# `jsonlite::serializeJSON(make_exposure_patients_test_ds())` — the engine's
# own three-department exposure cohort — captured from neoipcr at the commit
# named by `fixtures/neoipcr-commit` beside this directory. To regenerate:
# check out neoipcr at that commit and run that call in its `tests/testthat`
# directory — the builder is a testthat helper reading the package's own
# fixtures, so it needs the package's context — and write the serialized
# text into the file unchanged. It stands serialized in a file rather than
# `dput()` beside this loader because it carries a `.cache` environment
# beside its tables, which no literal transcription survives; the
# serialization keeps that slot as an empty environment — the calculations
# start their own cache — and is the one a report reads in production, as
# `_setup.qmd` reads a partner data file. Never shape a dataset by hand:
# the engine's calculations consume exactly what an import returns, and a
# hand-built shape hides a rename the calculations would trip on.

# `fixtures/pdr-cancelled-stays.json` and `fixtures/vr-cancelled-stays.json`,
# read below, hold the same synthetic record imported twice through the real
# `neoipcr::import_dhis2()` over httr2's mocked responses — once with the
# Patient Data Report's own dataset options, once with the Validation
# Report's — captured by `generate-cancelled-stays-import.R` beside the
# fixtures at the commit `neoipcr-commit` names. The record carries a
# completed stay beside a cancelled stay whose admission form stays open and
# a cancelled stay without any form, and a patient held by a cancelled stay
# alone; it drives the two reports' cancelled-stay render tests. Each report
# needs its own file: the Validation Report's render refuses a run where a
# rule skipped, and the Patient Data Report's options carry no multiple-birth
# column, whose absence skips rule 56.

fixture_import_exposure_patients <- function() {
  path <- report_path("tests", "fixtures", "import-exposure-patients.json")
  jsonlite::unserializeJSON(readChar(path, file.info(path)$size))
}

fixture_import_pdr_cancelled_stays <- function() {
  path <- report_path("tests", "fixtures", "pdr-cancelled-stays.json")
  jsonlite::unserializeJSON(readChar(path, file.info(path)$size))
}

fixture_import_vr_cancelled_stays <- function() {
  path <- report_path("tests", "fixtures", "vr-cancelled-stays.json")
  jsonlite::unserializeJSON(readChar(path, file.info(path)$size))
}
