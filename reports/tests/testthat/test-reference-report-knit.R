# The Reference Report as a whole, over a stored dataset of all patients and
# over one of a birth-weight class or a gestational-age range, which holds only
# the tables that its report prints.

class_report_tables <- c(
  "tbl-incidence-density-rates",
  "tbl-device-associated-incidence-density-rates",
  "tbl-risk-density-rates", "tbl-patients-exposed")

test_that("the Reference Report calculates no table that its parameters hide", {
  report <- knit_reference_report(fixture_reference_dataset())
  expect_null(report$message)
  built <- knitted_tables(report)
  expect_identical(
    setdiff(c(class_report_tables, "tbl-agent-per-infection-rate",
              "tbl-infectious-agent-detection-rate"), built),
    character(0))
  expect_identical(
    intersect(c("tbl-secondary-bsi-rates", "tbl-abr-infection-rate",
                "tbl-organism-resistance-rate", "tbl-resistance-test-rate",
                "tbl-antibiotic-utilization"), built),
    character(0))
})

test_that("the report of a class or range needs none of the tables its dataset leaves out", {
  report <- knit_reference_report(fixture_class_edition(),
                                  preset = "class-range-edition")
  expect_null(report$message)
  expect_identical(knitted_tables(report), class_report_tables)
})

test_that("a table without data prints its sentence, not the sentence's markup", {
  # knitr sets what a chunk writes as code, each line behind "## ", unless the
  # chunk prints it as it stands.
  report <- knit_reference_report(
    fixture_class_edition(), preset = "class-range-edition",
    params = list(includeOrganismResistanceRateTable = TRUE,
                  includeSurgicalProcedureRateTable = TRUE,
                  includeSsiRateTable = TRUE))
  expect_null(report$message)
  expect_no_match(report$text, "\n## [^[:alnum:]]")
  expect_no_match(report$text, "\n## No ")
  for (sentence in c(
    "No organism-specific resistance data available for these report settings.",
    "No surgical procedure data available for this report.",
    "No surgical site infection data available for these report settings.")) {
    expect_match(report$text, paste0("\n", sentence, "\n"), fixed = TRUE)
  }
})
