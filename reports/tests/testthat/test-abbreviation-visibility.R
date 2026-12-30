# Abbreviations are explained where the reader can see them: a table the
# report switches off marks nothing, so the first table that stands and
# prints an abbreviation owes the reader its explanation. A test that builds
# one chunk cannot see this, since the switched-off tables run all the same
# in the full render and are hidden afterwards; only a whole-knit Partner
# Report shows which tables explain. These whole-render cases stand on the
# fixture's reconciliation summaries being all zeros: a summary that had
# repaired a record prints its table before every clinical one and takes the
# first BSI explanation from them.
#
#   Rscript reports/tests/run-report-tests.R

# The notes the report's reader gets: the knitted tables' note lines from
# outside the hidden divisions.
knit_with_notes <- function(params = list()) {
  knit_partner_report(withheld_base()$benchmark, params, emit_notes = TRUE)
}

visible_notes <- function(report) {
  lines <- Filter(nzchar, visible_lines(report))
  knitted_notes(list(text = paste(lines, collapse = "\n")))
}

# The parameter that shows each table, the two summaries' included.
table_switches <- c(
  report_tables,
  "tbl-validation-summary" = "includeValidationSummaryTable",
  "tbl-reconciliation-summary" = "includeValidationSummaryTable")

# The calls of gt_explain_abbreviations() in the chunks of a table's file.
# knitr leaves out the code of a chunk whose `eval` option is not true, which it
# reads in the global environment, so every table is switched on there.
explaining_calls <- function(report, table) {
  before <- get0("params", envir = globalenv(), inherits = FALSE)
  assign("params", as.list(stats::setNames(
    rep(TRUE, length(table_switches)), table_switches)), envir = globalenv())
  on.exit(if (is.null(before)) rm("params", envir = globalenv())
          else assign("params", before, envir = globalenv()))
  # The species table's chunks gate their `eval` on agent_species_shown,
  # which only _setup.qmd defines; without it the purl below fails their
  # evaluation, prints the error, and leaves their code out — so an
  # expectation about that file's chunks would read the pieces knitr dropped.
  before_species <- get0("agent_species_shown", envir = globalenv(),
                         inherits = FALSE)
  assign("agent_species_shown", TRUE, envir = globalenv())
  on.exit(if (is.null(before_species))
            remove("agent_species_shown", envir = globalenv())
          else assign("agent_species_shown", before_species,
                      envir = globalenv()),
          add = TRUE)
  code <- knitr::purl(
    report_path(report, "tables", paste0("_", table, ".qmd")), quiet = TRUE,
    documentation = 0L, output = tempfile(fileext = ".R"))
  on.exit(unlink(code), add = TRUE)
  # The species file repeats the group table's chunks through knitr's
  # `<<label>>` references, which knit replaces but a purl of the single
  # file leaves as they stand, where no reader parses them. The walk below
  # wants the file's own statements, so a bare reference line becomes a
  # no-op before parsing; no other table file carries such a line.
  src <- gsub("^\\s*<<[A-Za-z0-9._-]+>>\\s*$", "NULL",
              readLines(code, encoding = "UTF-8", warn = FALSE))
  found <- list()
  walk <- function(node) {
    if (!is.call(node)) return(invisible())
    if (identical(node[[1L]], quote(gt_explain_abbreviations)))
      found[[length(found) + 1L]] <<- node
    for (part in as.list(node)[-1L]) if (!missing(part)) walk(part)
  }
  for (statement in as.list(parse(text = src, keep.source = FALSE)))
    walk(statement)
  found
}

test_that("each table that prints an abbreviation explains it, under the switch that shows it", {
  # The other tables print none of the abbreviations: the resistance tables and
  # the one of antibiotic use.
  explaining <- c(
    "tbl-validation-summary", "tbl-reconciliation-summary",
    "tbl-incidence-density-rates",
    "tbl-device-associated-incidence-density-rates",
    "tbl-secondary-bsi-rates", "tbl-agent-per-infection-rate",
    "tbl-infectious-agent-detection-rate", "tbl-risk-density-rates",
    "tbl-patients-exposed", "tbl-surgical-procedure-rates",
    "tbl-ssi-rate-per-100-procedures")
  for (table in explaining) {
    # The Reference Report does not run the chunk of a table that is off.
    calls <- explaining_calls("Reference-Report", table)
    expect_length(calls, 1L)
    expect_null(calls[[1L]]$show, label = table)
    # The Partner Report runs it and hides the table afterwards.
    calls <- explaining_calls("Partner-Report", table)
    expect_length(calls, 1L)
    shown <- sprintf("!isFALSE(params$%s)", table_switches[[table]])
    # The table down to the species runs the same chunk, and only where it is
    # shown.
    if (table == "tbl-agent-per-infection-rate")
      shown <- paste("!ia_groups ||", shown)
    expect_identical(deparse(calls[[1L]]$show), shown, label = table)
  }
  for (report in c("Reference-Report", "Partner-Report"))
    for (table in setdiff(names(table_switches), explaining))
      expect_length(explaining_calls(report, table), 0L)
})

test_that("with every table on, the first printer of each abbreviation explains it", {
  report <- knit_with_notes()
  expect_null(report$message)
  notes <- visible_notes(report)
  expect_match(notes[["tbl-incidence-density-rates"]],
               "BSI, bloodstream infection", fixed = TRUE)
  expect_no_match(notes[["tbl-device-associated-incidence-density-rates"]],
                  "BSI,", fixed = TRUE)
  expect_match(notes[["tbl-device-associated-incidence-density-rates"]],
               "CVC, central venous catheter", fixed = TRUE)
  expect_match(notes[["tbl-agent-per-infection-rate"]],
               "SSI, surgical site infection", fixed = TRUE)
  expect_no_match(notes[["tbl-ssi-rate-per-100-procedures"]],
                  "SSI,", fixed = TRUE)
})

test_that("the first table that stands takes the switched-off table's explanation", {
  report <- knit_with_notes(list(includeIncidenceDensityTable = FALSE))
  expect_null(report$message)
  notes <- visible_notes(report)
  # The hidden incidence-density table printed BSI first; the device table
  # now stands as the first visible printer and must explain it.
  expect_match(notes[["tbl-device-associated-incidence-density-rates"]],
               "BSI, bloodstream infection", fixed = TRUE)
  # The detection table prints NEC in its source note on the tested share and
  # stands as the first visible printer of it: the hidden incidence table
  # consumed nothing, so the explanation lands where the reader sees it first.
  expect_match(notes[["tbl-infectious-agent-detection-rate"]],
               "NEC, necrotizing enterocolitis", fixed = TRUE)
})

test_that("two switched-off tables hand the explanation to the third", {
  report <- knit_with_notes(list(
    includeIncidenceDensityTable = FALSE,
    includeDeviceAssociatedIncidenceDensityTable = FALSE))
  expect_null(report$message)
  notes <- visible_notes(report)
  expect_match(notes[["tbl-secondary-bsi-rates"]],
               "BSI, bloodstream infection", fixed = TRUE)
})

test_that("the detection table explains SSI when the agent table is switched off", {
  report <- knit_with_notes(list(includeAgentPerInfectionRateTable = FALSE))
  expect_null(report$message)
  notes <- visible_notes(report)
  # Of the visible tables, the detection table prints SSI first, in the
  # footnote of its tested share, so its note carries the entry.
  expect_match(notes[["tbl-infectious-agent-detection-rate"]],
               "SSI, surgical site infection", fixed = TRUE)
  # The entry stands in exactly one visible table, where the hidden agent
  # table printed nothing.
  expect_equal(sum(vapply(notes, function(note)
    grepl("SSI, surgical site infection", note, fixed = TRUE), logical(1))), 1L)
})

test_that("the surgical table explains when every earlier SSI printer is off", {
  report <- knit_with_notes(list(
    includeAgentPerInfectionRateTable = FALSE,
    includeInfectiousAgentDetectionRateTable = FALSE,
    includeSsiRateTable = FALSE))
  expect_null(report$message)
  notes <- visible_notes(report)
  expect_match(notes[["tbl-surgical-procedure-rates"]],
               "SSI, surgical site infection", fixed = TRUE)
})
