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

# `fixtures/pdr-cancelled-stays.json`, read below, holds a synthetic record
# imported through the real `neoipcr::import_dhis2()` over httr2's mocked
# responses with the Patient Data Report's own dataset options, read from its
# `_setup.qmd` assignment, captured by `generate-cancelled-stays-import.R`
# beside the fixture at the commit `neoipcr-commit` names. The record carries
# a completed birth stay with two infection forms — one holding an infectious
# agent alone, one holding no value at all — a surgical operation, and a
# surveillance-end form; a cancelled stay beside a completed one of the same
# later admission date, with an open admission form, an open infection form,
# an operation, and a surveillance-end form all standing on it; a cancelled
# stay whose admission form stays open but whose surveillance-end form was
# completed, which further carries a sepsis form whose infectious agent is a
# word typed at the form with no code beside it and a surgical-site
# infection form whose secondary-bloodstream-infection element holds an
# agent code no list entry carries any more; a cancelled stay without any
# form; a surgical-site infection
# form on each of the two stays of one date, one naming an infectious agent
# and one not; antibiotic substances of which one is stored without a day
# count, a day count of which one is stored without a substance, and a
# substance code no served option names any more on the cancelled stay's
# form, which totals zero days; one free-text note on the birth stay and a
# cancellation comment on each of the four cancelled stays, free-text notes
# on the birth stay's admission form and infection form, and on one
# completed
# surveillance-end form that holds no antibiotic substance at all; and a
# patient held by a cancelled stay alone. Every stay records the moment it
# was created, and for the two stays of one date those moments fall in the
# order opposite to the stay keys' own. It drives the Patient Data Report's
# cancelled-stay render tests.

fixture_import_exposure_patients <- function() {
  path <- report_path("tests", "fixtures", "import-exposure-patients.json")
  jsonlite::unserializeJSON(readChar(path, file.info(path)$size))
}

fixture_import_pdr_cancelled_stays <- function() {
  path <- report_path("tests", "fixtures", "pdr-cancelled-stays.json")
  jsonlite::unserializeJSON(readChar(path, file.info(path)$size))
}

# neoipcr's own invented network with each department three times, for the tests
# of a birth-weight class or gestational-age range: the exposure cohort above has
# no patient in any. `tools/generate-repeated-network-import.R` writes it.
fixture_import_repeated_network <- function() {
  path <- report_path("tests", "fixtures", "import-repeated-network.json")
  jsonlite::unserializeJSON(readChar(path, file.info(path)$size))
}
