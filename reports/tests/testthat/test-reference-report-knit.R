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

# The caption of each table, as the string resources give it.
report_captions <- local({
  strings <- yaml::read_yaml(report_path("common.yaml"))
  captions <- vapply(names(report_tables), function(label) {
    caption <- strings[[label]][["tbl-cap"]]
    if (is.null(caption)) NA_character_ else caption
  }, character(1))
  captions[["tbl-secondary-bsi-rates"]] <- strings$headings$secondary_bsi
  captions[["tbl-organism-resistance-rate"]] <-
    strings$headings$organism_resistance
  for (label in c("tbl-agent-per-infection-rate",
                  "tbl-infectious-agent-detection-rate")) {
    captions[[label]] <- strings[[label]]$tbl_cap_engine
  }
  captions
})

# What the introduction says of the denominators: it names three where the
# report has a rate over each, and none otherwise.
denominators_named <- paste(
  "The rates in this report have different denominators, such as patient-days,",
  "infections, or surgical procedures. The text and the notes of each table",
  "name them.")
denominators_unnamed <- paste(
  "The rates in this report have different denominators. The text and the notes",
  "of each table name them.")
tables_by_denominator <- list(
  c("tbl-incidence-density-rates", "tbl-risk-density-rates"),
  c("tbl-secondary-bsi-rates", "tbl-infectious-agent-detection-rate",
    "tbl-agent-per-infection-rate"),
  "tbl-ssi-rate-per-100-procedures")

test_that("each table prints for its own parameter and under its own caption, and the introduction names their denominators", {
  switches <- unique(report_tables)
  # Every parameter has its own pattern of on and off over the four reports, so
  # a table that follows another one's is missing or too many in one of them.
  patterns <- vapply(seq_along(switches), bitwAnd, integer(4), 2L^(0:3)) > 0
  # A dataset with rows in every table.
  dataset <- withheld_base("bsi")$ref
  # The setting of the intervals decides which columns a table has and how wide
  # they are, so each of the four reports takes another one.
  intervals <- c("none", "pooled", "quartiles", "all")
  for (i in 1:4) {
    on <- stats::setNames(patterns[i, ], switches)
    report <- knit_reference_report(
      dataset,
      params = c(as.list(on), includeConfidenceIntervals = intervals[[i]]))
    expect_null(report$message)
    expect_identical(column_faults(report), "", info = intervals[[i]])
    expected <- names(report_tables)[on[report_tables]]
    captions <- knitted_captions(report)
    captions <- captions[names(captions) %in% names(report_tables)]
    expect_mapequal(captions, report_captions[expected])
    text <- paste(visible_lines(report), collapse = "\n")
    named <- all(vapply(tables_by_denominator,
                        \(tables) any(tables %in% expected), logical(1)))
    expect_identical(grepl(denominators_named, text, fixed = TRUE), named,
                     info = i)
    expect_identical(grepl(denominators_unnamed, text, fixed = TRUE), !named,
                     info = i)
    # And no text points to a table that is switched off.
    pointers <- unlist(regmatches(
      text, gregexpr("@tbl-[a-z0-9-]*[a-z0-9]", text)))
    expect_identical(
      intersect(sub("^@", "", pointers),
                setdiff(names(report_tables), expected)),
      character(0))
  }
})

test_that("each column has a width of its own where every table has quartiles", {
  switches <- unique(report_tables)
  report <- knit_reference_report(
    showing_quartiles(withheld_base("bsi")$ref),
    params = as.list(stats::setNames(rep(TRUE, length(switches)), switches)))
  expect_null(report$message)
  expect_setequal(intersect(knitted_tables(report), names(report_tables)),
                  names(report_tables))
  expect_identical(column_faults(report), "")
})

test_that("the advice to compare with the median and the introduction follow each table alone", {
  # Each of these tables has a median, and prints it where it is switched on.
  medians <- c(includeIncidenceDensityTable = "incidence_density_rate_table",
               includeDeviceAssociatedIncidenceDensityTable =
                 "dev_ass_incidence_density_rate_table",
               includeSecondaryBsiRateTable = "secondary_bsi_rate_table")
  dataset <- withheld_base()$ref
  for (slot in medians) dataset[[slot]]$q2 <- 7.1
  # Each of these is a table on infectious agents in the section on
  # diagnostics, which the report may print without the section on the agents.
  diagnostics <- c("includeInfectiousAgentDetectionRateTable",
                   "includeAntibioticResistanceTestRateTable")
  switches <- unique(report_tables)
  for (switch in c(names(medians), diagnostics)) {
    report <- knit_reference_report(
      dataset, params = as.list(stats::setNames(switches == switch,
                                                switches)))
    expect_null(report$message)
    text <- paste(visible_lines(report), collapse = "\n")
    expect_identical(
      grepl("For benchmarking at unit level, the departmental median", text,
            fixed = TRUE),
      switch %in% names(medians), info = switch)
    expect_identical(
      grepl("nosocomial infections, their causative infectious agents,", text,
            fixed = TRUE),
      switch %in% diagnostics, info = switch)
  }
})

test_that("the report of a class or range needs none of the tables its dataset leaves out, and names none", {
  report <- knit_reference_report(fixture_class_edition(),
                                  preset = "class-range-edition")
  expect_null(report$message)
  expect_identical(knitted_tables(report), class_report_tables)
  lines <- visible_lines(report)
  introduction <- lines[seq(match("## Introduction", lines) + 1L,
                            match("## Methodology", lines) - 1L)]
  expect_length(grep("infectious agent|[Ss]urgical", introduction), 0L)
  expect_match(introduction, denominators_unnamed, all = FALSE, fixed = TRUE)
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
    "No infectious-agent resistance data available for these report settings.",
    "No surgical procedure data available for this report.",
    "No surgical site infection data available for these report settings.")) {
    expect_match(report$text, paste0("\n", sentence, "\n"), fixed = TRUE)
  }
})
