# A Partner Report from the dataset of a department that an earlier release of
# neoipcr stored, with resistant infectious agents in it, so that the tables of
# infectious agents print rows. The present neoipcr joins such a dataset with
# no other, but hands it on, alone or beside a reference, with columns that the
# earlier release did not have or named otherwise.
# NEOIPC-PERMANENT(dataset-format): a stored dataset outlives every release.
#
#   Rscript reports/tests/run-report-tests.R

source(report_path("common", "legacy-dataset.R"), local = TRUE)

agent_tables <- c(
  "tbl-agent-per-infection-rate" =
    "infectious_agent_detection_rate_per_agent_table",
  "tbl-abr-infection-rate" = "abr_infection_rate_table",
  "tbl-organism-resistance-rate" = "infectious_agent_resistance_rate_table")

# The department's dataset, which reports/tests/tools/generate-stored-department.R
# writes, as a file that a caller of the report has kept.
stored_department <- function() {
  path <- report_path("tests", "fixtures", "stored-department.json")
  jsonlite::unserializeJSON(readChar(path, file.info(path)$size, useBytes = TRUE))
}

# What the present neoipcr makes of it, alone and beside a reference of each
# age. It warns of the tables that it does not join.
stored_department_benchmarks <- function() {
  own <- stored_department()
  join <- function(...) withCallingHandlers(
    neoipcr::get_benchmark_data(own = own, ...),
    neoipcr_tables_not_comparable = function(cnd) invokeRestart("muffleWarning"))
  list("alone" = join(),
       "a present reference" = join(ref = withheld_base("rare")$ref),
       "a stored reference" = join(ref = antibiotic_shape_reference_stored()))
}

test_that("a stored department's report prints its infections, whatever stands beside them", {
  # The present reference has what an older department's table lacks: rows whose
  # resistance only 1 or 2 departments found.
  marks <- withheld_base("rare")$ref$abr_infection_rate_table
  expect_true(any(marks$resistant_in_few_departments))
  every_table <- as.list(stats::setNames(
    rep(TRUE, length(unique(report_tables))), unique(report_tables)))
  every_table$includeOutlierInterpretation <- TRUE
  log <- withr::local_tempfile()
  withr::local_envvar(NEOIPC_LOG_FILE = log)
  benchmarks <- stored_department_benchmarks()
  settings <- list(c(ci = "none", rows = "groups"), c(ci = "all", rows = "ontology"))
  for (beside in names(benchmarks)) {
    for (setting in settings) {
      info <- paste(c(beside, setting), collapse = ", ")
      every_table$includeConfidenceIntervals <- setting[["ci"]]
      every_table$infectiousAgentRows <- setting[["rows"]]
      report <- knit_partner_report(benchmarks[[beside]], every_table,
                                    to = "latex")
      expect_null(report$message, label = info)
      if (is.null(report$text)) next
      expect_setequal(intersect(knitted_tables(report), names(agent_tables)),
                      names(agent_tables))
      expect_identical(column_faults(report), "", info = info)
      expect_no_match(report$text, "No resistant infectious agents were detected",
                      fixed = TRUE, info = info)
    }
  }
  expect_length(grep("without a width", readLines(log)), 0L)
})

test_that("a stored department's tables set the names of its infectious agents by their rank", {
  stub_rows <- function(tbl, style, value) {
    styled <- vapply(tbl$`_styles`$styles, function(set) {
      identical(set$cell_text[[style]], value)
    }, logical(1L))
    rows <- tbl$`_styles`$rownum[tbl$`_styles`$locname == "stub" & styled]
    as.character(tbl$`_data`$group)[sort(unique(rows))]
  }
  benchmark <- stored_department_benchmarks()[["alone"]]
  # A species is in italics, and a genus, whose name the table writes with
  # "spp.", is bold.
  for (label in names(agent_tables)) {
    drawn <- render_case("Partner-Report", "none", "benchmark_data",
                         restore_legacy_agent_tables(benchmark), label)
    expect_in(c("Klebsiella pneumoniae", "Staphylococcus aureus"),
              stub_rows(drawn, "style", "italic"))
    expect_in("*Klebsiella* spp.", stub_rows(drawn, "weight", "bold"))
  }
})

test_that("only a table of the earlier shape gets its columns back", {
  columns <- c("taxon", ".ontology_path")
  own <- stored_department()
  # As the earlier release gave them, row by row.
  restored <- restore_legacy_agent_tables(stored_department_benchmarks()[["alone"]])
  for (slot in agent_tables) {
    given <- own[[if (is.null(own[[slot]])) "organism_resistance_rate_table" else slot]]
    expect_identical(as.data.frame(restored[[slot]][columns]),
                     as.data.frame(given[columns]), info = slot)
    expect_length(grep("^(taxon|[.]ontology_path)_", names(restored[[slot]])), 0L)
    expect_false(any(is.na(ia_row_sources(restored[[slot]])) &
                       restored[[slot]]$taxon == "species"), info = slot)
  }
  # Beside an older reference, a present department keeps its own tables.
  base <- withheld_base("rare")
  beside_older <- withCallingHandlers(
    neoipcr::get_benchmark_data(own = base$own,
                                ref = antibiotic_shape_reference_stored()),
    neoipcr_tables_not_comparable = function(cnd) invokeRestart("muffleWarning"))
  expect_true("taxon_ref" %in% names(beside_older$abr_infection_rate_table))
  restored <- restore_legacy_agent_tables(beside_older)
  expect_identical(
    setdiff(names(beside_older$abr_infection_rate_table),
            names(restored$abr_infection_rate_table)),
    paste0(columns, "_ref"))
  expect_setequal(names(restored), names(beside_older))
  # And two present datasets are as neoipcr joined them.
  expect_identical(restore_legacy_agent_tables(base$benchmark), base$benchmark)
})

# neoipcr 0.0.0.9008 divided by the days of a row without asking whether there
# are any, so an infection without a day of its device, or without a
# patient-day, has an infinite rate in a dataset that it stored, and so can the
# quartile of a reference with such a department.
test_that("a rate over no days prints as one that does not exist, beside its count", {
  slots <- c(
    "tbl-incidence-density-rates" = "incidence_density_rate_table",
    "tbl-device-associated-incidence-density-rates" =
      "dev_ass_incidence_density_rate_table",
    "tbl-risk-density-rates" = "usage_density_rate_table")
  # The first row of each table, which has a count, or every row has the value in
  # place of its rate and its third quartile.
  over_no_days <- function(dataset, value, every) {
    for (slot in slots) {
      rows <- if (every) seq_len(nrow(dataset[[slot]])) else 1L
      figures <- intersect(c("pooled", "rate", "q3"), names(dataset[[slot]]))
      dataset[[slot]][rows, figures] <- value
    }
    dataset
  }
  # As the report's setup takes it in.
  taken_in <- function(report, name, dataset) {
    before <- ls(globalenv())
    on.exit(rm(list = setdiff(ls(globalenv()), before), envir = globalenv()))
    install_render_setup(report, "none")
    assign(name, dataset, envir = globalenv())
    setup_definition(report, name)
    get(name, envir = globalenv())
  }
  printed_cells <- function(tbl) {
    shown <- !tbl$`_boxhead`$type %in% c("hidden", "row_group", "stub")
    vapply(tbl$`_boxhead`$var[shown], function(column) {
      gt::extract_cells(tbl, columns = column, output = "html")
    }, character(nrow(tbl$`_data`)))
  }
  # The other rows of the reference have quartiles, so that the table prints them.
  reports <- list(
    "Partner-Report" = list(name = "benchmark_data", read = function(...)
      neoipcr::get_benchmark_data(own = over_no_days(stored_department(), ...))),
    "Reference-Report" = list(name = "reference_data", read = function(...)
      over_no_days(showing_quartiles(antibiotic_shape_reference_stored()), ...)))
  for (report in names(reports)) {
    of <- reports[[report]]
    for (every in c(FALSE, TRUE)) {
      infinite <- of$read(Inf, every)
      none <- of$read(NA_real_, every)
      for (label in names(slots)) {
        cells <- lapply(list(infinite, none), function(dataset) {
          printed_cells(render_case(
            report, "all", of$name, taken_in(report, of$name, dataset), label))
        })
        case <- paste(report, label, if (every) "without any rate")
        expect_identical(cells[[1]], cells[[2]], info = case)
        expect_length(grep("Inf", cells[[1]], fixed = TRUE), 0L)
        # The counts stand, one in each row.
        expect_identical(nrow(cells[[1]]), nrow(none[[slots[[label]]]]),
                         info = case)
      }
    }
  }
})
