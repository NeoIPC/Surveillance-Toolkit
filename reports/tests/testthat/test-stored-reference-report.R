# A reference stored by an earlier release of neoipcr renders as a whole
# report, with every table switched on: a table's chunk that reads a column
# the dataset lacks stops the report, whatever the tables' own tests cover.
# NEOIPC-PERMANENT(dataset-format): a stored dataset outlives every release.

test_that("the Reference Report prints every table of a reference stored by neoipcr 0.0.0.9008", {
  dataset <- antibiotic_shape_reference_stored()
  # A report of fewer than 5 departments is not published, and its setup
  # says so in place of the tables.
  dataset$n_departments <- 6L
  report <- knit_reference_report(dataset, preset = "full")
  expect_null(report$message)
  # It holds no table of exposed patients or of surgical site infections, and
  # its surgical table gives one rate where the report prints two measures.
  expect_setequal(
    knitted_tables(report),
    c("tbl-incidence-density-rates",
      "tbl-device-associated-incidence-density-rates",
      "tbl-secondary-bsi-rates", "tbl-infectious-agent-detection-rate",
      "tbl-agent-per-infection-rate", "tbl-abr-infection-rate",
      "tbl-organism-resistance-rate", "tbl-resistance-test-rate",
      "tbl-risk-density-rates", "tbl-antibiotic-utilization"))
  # Its rules removed the patient's record for every error.
  text <- paste(visible_lines(report), collapse = " ")
  expect_match(text, "A rule removes the whole patient record", fixed = TRUE)
  expect_no_match(text, "it removes that infection alone", fixed = TRUE)
  # The two tables whose measure has changed since stand under the caption of
  # their own definition.
  captions <- knitted_captions(report)
  expect_identical(captions[["tbl-agent-per-infection-rate"]],
                   "Infectious Agents Detected in Nosocomial Infections")
  expect_match(captions[["tbl-infectious-agent-detection-rate"]],
               "Infections in Which an Infectious Agent Has Been Identified",
               fixed = TRUE)
})

test_that("such a reference prints none of its columns by their own name, whichever intervals are asked for", {
  dataset <- antibiotic_shape_reference_stored()
  dataset$n_departments <- 6L
  log <- withr::local_tempfile()
  withr::local_envvar(NEOIPC_LOG_FILE = log)
  # The intervals decide which columns a table merges, hides, and leaves out.
  for (intervals in c("none", "pooled", "quartiles", "all")) {
    report <- knit_reference_report(
      dataset, preset = "full",
      params = list(includeConfidenceIntervals = intervals))
    expect_null(report$message, label = intervals)
    if (is.null(report$text)) next
    expect_in("tbl-secondary-bsi-rates", knitted_tables(report))
    expect_identical(column_faults(report), "", info = intervals)
  }
  # The report's log exists only where it has a line.
  said <- if (file.exists(log)) readLines(log) else character(0)
  expect_length(grep("without a width", said), 0L)
})
