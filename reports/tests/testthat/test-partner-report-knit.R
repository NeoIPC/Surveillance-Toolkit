# The Partner Report as a whole, over a department's data joined with its
# reference.

# Each section with the first words beneath its heading, and the tables that
# it stands for.
partner_sections <- local({
  agents <- c("tbl-agent-per-infection-rate", "tbl-infectious-agent-species",
              "tbl-abr-infection-rate", "tbl-organism-resistance-rate")
  diagnostics <- c("tbl-infectious-agent-detection-rate",
                   "tbl-resistance-test-rate")
  surgery <- c("tbl-surgical-procedure-rates",
               "tbl-ssi-rate-per-100-procedures")
  list(
    "## Nosocomial Infections" = list(
      opening = "Nosocomial infections are the primary end point",
      tables = c("tbl-incidence-density-rates",
                 "tbl-device-associated-incidence-density-rates",
                 "tbl-secondary-bsi-rates", agents, diagnostics)),
    "### Infectious Agents" = list(
      opening = "Understanding the epidemiology of infectious agents",
      tables = agents),
    "### Diagnostics" = list(
      opening = "What microbiology finds",
      tables = diagnostics),
    "## Risk and Protective Factors" = list(
      opening = "Exposure to invasive devices",
      tables = c("tbl-risk-density-rates", "tbl-antibiotic-utilization",
                 surgery)),
    "### Surgical Procedures" = list(
      opening = "Surgical interventions in neonates",
      tables = surgery))
})

test_that("each table prints for its own parameter, and each section opens with one of its tables", {
  # Whether each of four reports shows a table, as the four bits of a number.
  # Every parameter has a number of its own, and so has every section, which
  # shows where any of its tables does: one that follows another's switch is
  # missing or too many in one of the reports.
  shown_in <- c(
    includeSurgicalProcedureRateTable = 1L, includeSsiRateTable = 3L,
    includeRiskDensityRateTable = 4L, includeAntibioticUtilisationTable = 5L,
    includeInfectiousAgentDetectionRateTable = 11L,
    includeAntibioticResistanceTestRateTable = 9L,
    includeAgentPerInfectionRateTable = 10L,
    includeInfectiousAgentSpeciesTable = 8L,
    includeResistantPathogenInfectionRateTable = 2L,
    includeOrganismResistanceRateTable = 14L,
    includeIncidenceDensityTable = 12L,
    includeDeviceAssociatedIncidenceDensityTable = 13L,
    includeSecondaryBsiRateTable = 6L)
  expect_setequal(names(shown_in), report_tables)
  expect_identical(anyDuplicated(shown_in), 0L)
  sections_in <- vapply(partner_sections, function(section) {
    Reduce(bitwOr, shown_in[report_tables[section$tables]])
  }, integer(1))
  expect_identical(anyDuplicated(sections_in), 0L)
  # The setting of the intervals decides which columns a table has and how wide
  # they are, so each of the four reports takes another one.
  intervals <- c("none", "rate", "quartiles", "all")
  for (i in 1:4) {
    on <- vapply(shown_in, function(number) bitwAnd(number, 2L^(i - 1L)) > 0L,
                 logical(1))
    report <- knit_partner_report(
      withheld_base()$benchmark,
      c(as.list(on), includeConfidenceIntervals = intervals[[i]]))
    expect_null(report$message)
    expect_identical(column_faults(report), "", info = intervals[[i]])
    expected <- names(report_tables)[on[report_tables]]
    lines <- Filter(nzchar, visible_lines(report))
    lines <- lines[!grepl("^:::", lines)]
    # The report builds a table that is switched off all the same, and hides
    # it.
    tables <- knitted_tables(list(text = paste(lines, collapse = "\n")))
    expect_setequal(intersect(tables, names(report_tables)), expected)
    for (heading in names(partner_sections)) {
      section <- partner_sections[[heading]]
      opening <- which(startsWith(lines, section$opening))
      expect_identical(opening, if (any(section$tables %in% expected))
        match(heading, lines) + 1L else integer(0), info = heading)
      expect_identical(heading %in% lines,
                       any(section$tables %in% expected), info = heading)
    }
    # And no text points to a table that is switched off.
    pointers <- unlist(regmatches(
      lines, gregexpr("@tbl-[a-z0-9-]*[a-z0-9]", lines)))
    expect_identical(
      setdiff(intersect(sub("^@", "", pointers), names(report_tables)),
              expected),
      character(0))
  }
})

test_that("each column has a width of its own, with quartiles in every table and beside no reference", {
  every_table <- as.list(stats::setNames(
    rep(TRUE, length(unique(report_tables))), unique(report_tables)))
  base <- withheld_base()
  with_quartiles <- showing_quartiles(base$benchmark)
  # A table has a set of widths for each of these cases.
  cases <- list(
    "quartiles with intervals" = list(with_quartiles, "all"),
    "quartiles without intervals" = list(with_quartiles, "none"),
    "no reference" = list(neoipcr::get_benchmark_data(own = base$own), "all"))
  for (case in names(cases)) {
    report <- knit_partner_report(
      cases[[case]][[1]],
      c(every_table, includeConfidenceIntervals = cases[[case]][[2]]))
    expect_null(report$message, label = case)
    expect_setequal(intersect(knitted_tables(report), names(report_tables)),
                    names(report_tables))
    expect_identical(column_faults(report), "", info = case)
  }
})

# An infection without a day of its device, or without a patient-day, is counted
# and has no rate. Where that holds for all that a department recorded, its
# tables have counts alone.
test_that("the tables of infections print where a department has a count and no rate", {
  slots <- c(
    "tbl-incidence-density-rates" = "incidence_density_rate_table",
    "tbl-device-associated-incidence-density-rates" =
      "dev_ass_incidence_density_rate_table")
  shown <- list(includeIncidenceDensityTable = TRUE,
                includeDeviceAssociatedIncidenceDensityTable = TRUE)
  source <- "Used to tell recognized pathogens from common commensals in"
  benchmark <- withheld_base()$benchmark
  for (recorded in c(1L, 0L)) {
    for (slot in slots) {
      benchmark[[slot]][c("pooled_own", "ci_lower_own", "ci_upper_own")] <- NA_real_
      benchmark[[slot]]$n_own <- 0L
      benchmark[[slot]]$n_own[[1L]] <- recorded
    }
    report <- knit_partner_report(benchmark, shown)
    expect_null(report$message, label = paste(recorded, "recorded"))
    expect_identical(intersect(names(slots), knitted_tables(report)),
                     if (recorded > 0L) names(slots) else character(0))
    # The section on sources names the first table where it prints.
    expect_identical(grepl(source, report$text, fixed = TRUE), recorded > 0L)
  }
})

# NEOIPC-PERMANENT(dataset-format): a stored dataset outlives every release, and
# a report can join one with a present dataset, on either side.
test_that("a report renders whole where neoipcr 0.0.0.9008 stored one of its two datasets", {
  every_table <- as.list(stats::setNames(
    rep(TRUE, length(unique(report_tables))), unique(report_tables)))
  every_table$includeOutlierInterpretation <- TRUE
  base <- withheld_base()
  refused <- NULL
  present_department <- withCallingHandlers(
    neoipcr::get_benchmark_data(own = base$own,
                                ref = antibiotic_shape_reference_stored()),
    neoipcr_tables_not_comparable = function(condition) {
      refused <<- condition
      invokeRestart("muffleWarning")
    })
  # Tables under other definitions stand without the reference.
  expect_false(is.null(refused))
  benchmarks <- list(
    "stored reference" = present_department,
    "stored department" = antibiotic_shape_benchmark_earlier())
  for (side in names(benchmarks)) {
    report <- knit_partner_report(benchmarks[[side]], every_table,
                                  emit_notes = TRUE)
    expect_null(report$message, label = side)
    expect_identical(column_faults(report), "", info = side)
    expect_no_match(report$text, "\\bNULL\\b", info = side)
    expect_match(report$text, "calculated under other rate definitions",
                 fixed = TRUE, info = side)
    # What the reference found says nothing of a table that it is not in.
    expect_no_match(report$text, "departments in the reference found",
                    fixed = TRUE, info = side)
    if (side == "stored reference")
      expect_setequal(knitted_tables(report), names(report_tables))
  }
})

test_that("a stored file's report misses no file of validation exceptions", {
  log <- withr::local_tempfile()
  withr::local_envvar(NEOIPC_LOG_FILE = log)
  report <- knit_partner_report(withheld_base()$benchmark)
  expect_null(report$message)
  # The log has the lines of the report's own setup, so it is the right one.
  written <- readLines(log)
  expect_gt(length(written), 0L)
  expect_length(grep("exception", written, ignore.case = TRUE), 0L)
})
