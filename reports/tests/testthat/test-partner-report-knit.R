# The Partner Report as a whole, over a department's data joined with its
# reference.

# Each section with the first words beneath its heading, and the tables that
# it stands for.
partner_sections <- local({
  agents <- c("tbl-agent-per-infection-rate", "tbl-abr-infection-rate",
              "tbl-organism-resistance-rate")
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
    includeInfectiousAgentDetectionRateTable = 8L,
    includeAntibioticResistanceTestRateTable = 9L,
    includeAgentPerInfectionRateTable = 10L,
    includeResistantPathogenInfectionRateTable = 2L,
    includeOrganismResistanceRateTable = 11L,
    includeIncidenceDensityTable = 12L,
    includeDeviceAssociatedIncidenceDensityTable = 13L,
    includeSecondaryBsiRateTable = 6L)
  expect_setequal(names(shown_in), report_tables)
  expect_identical(anyDuplicated(shown_in), 0L)
  sections_in <- vapply(partner_sections, function(section) {
    Reduce(bitwOr, shown_in[report_tables[section$tables]])
  }, integer(1))
  expect_identical(anyDuplicated(sections_in), 0L)
  for (bit in 2L^(0:3)) {
    on <- vapply(shown_in, function(number) bitwAnd(number, bit) > 0L,
                 logical(1))
    report <- knit_partner_report(withheld_base()$benchmark, as.list(on))
    expect_null(report$message)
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
