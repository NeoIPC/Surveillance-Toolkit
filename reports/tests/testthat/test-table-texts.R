# Texts and notes at the reports' tables that hold only for some of the states a
# table can have: what they quote stands in the table, and what they speak of is
# printed.

if (!requireNamespace("neoipcr", quietly = TRUE)) {
  rlang::abort("neoipcr is required to read and to withhold the stored datasets")
}

both_reports <- c("Reference-Report", "Partner-Report")

# The notes on the counts of a built table of the records flagged, by the head
# that each explains.
count_notes <- function(table) {
  notes <- as.character(unlist(table$`_footnotes`$footnotes))
  stats::setNames(notes, sub(":.*$", "", notes))
}
infection_alone <- "except where the rule removes the infection alone."

test_that("the notes on the validation rules' counts quote the rows of the totals", {
  # The rules of the pinned neoipcr, over an infection that came too soon after
  # another (rule 49) and one whose sepsis lacks its criteria (rule 59): the
  # first leaves its patient and admission out of the totals, removed or
  # exempted, and a warning (rule 71) counts its own.
  finding <- function(rule, record) tibble::tibble(
    rule_id = rule, patient_key = record, enrollment_key = record,
    event_key = record)
  summarize <- utils::getFromNamespace(".validation_summary", "neoipcr")
  summary <- summarize(
    removed = rbind(finding(49L, 1L), finding(59L, 2L)),
    exempted = finding(49L, 3L), warned = finding(71L, 4L),
    patient_rules = setdiff(
      neoipcr::validation_rule_ids(),
      utils::getFromNamespace(".infection_removal_rules", "neoipcr")))
  totals <- summary[is.na(summary$rule_id), ]
  expect_identical(as.character(totals$record_kind),
                   c("patients", "enrollments", "events"))
  expect_identical(totals$n_removed, c(1L, 1L, 2L))
  expect_identical(totals$n_exempted, c(0L, 0L, 1L))
  expect_identical(totals$n_warned, c(1L, 1L, 1L))
  attr(summary, "removes_infections") <- TRUE
  for (report in both_reports) {
    local((function() {
      install_render_setup(report, "none")
      read <- count_notes
      table <- format_validation_summary_table(list(summary), sR)
      notes <- read(table)
      expect_setequal(names(notes), c("Removed", "Exempted", "Warnings"))
      quoted <- "All rules"
      for (note in notes) {
        expect_match(note, fixed = TRUE, paste0(
          "The rows \u201c", quoted, "\u201d also count the admission and the ",
          "patient record that each belongs to"))
      }
      expect_identical(
        grepl(infection_alone, notes[c("Removed", "Exempted", "Warnings")],
              fixed = TRUE), c(TRUE, TRUE, FALSE))
      # Every rule of an earlier release removed the patient, whose summary
      # counts all of them.
      attr(summary, "removes_infections") <- FALSE
      notes <- read(format_validation_summary_table(list(summary), sR))
      expect_false(any(grepl("except where", notes, fixed = TRUE)))
      labels <- as.character(table$`_data`$label)
      expect_identical(startsWith(labels, quoted), is.na(table$`_data`$records))
      expect_identical(
        source_note_texts(table),
        if (report == "Partner-Report") paste(
          "Each name leads to the explanation of its rule. Your department's",
          "Validation Report lists the records under the same numbers.") else
          paste("Each name leads to the explanation of its rule, whose number",
                "stands in parentheses."), info = report)
      # A summary that does not count the warnings apart says so in the same
      # words otherwise.
      older <- read(format_validation_summary_table(
        list(dplyr::select(summary, -"n_warned")), sR))
      expect_true(startsWith(older[["Removed"]], notes[["Removed"]]))
      expect_match(older[["Removed"]], "count here as well.", fixed = TRUE)
    })())
  }
})

# A dataset as an earlier release stored it: without the flags beside its
# intervals, or, of a joined benchmark, beside those of one side.
without_flags <- function(dataset, pattern = "no_interval") {
  structure(lapply(dataset, function(member) {
    if (!is.data.frame(member)) return(member)
    member[!grepl(pattern, names(member))]
  }), class = class(dataset))
}

test_that("each side's notes on its counts follow the rules of its own release", {
  # A summary with something to show, since the invented records have no flag.
  flagged <- function(dataset) {
    counts <- tibble::tibble(
      rule_id = c(49L, NA, NA, NA),
      record_kind = factor(c("events", "patients", "enrollments", "events")),
      n_removed = c(1L, 0L, 0L, 1L), n_exempted = 0L, n_warned = 0L)
    dataset$validationSummary <- if ("dataset_names" %in% names(dataset))
      list(own = counts, ref = counts) else counts
    dataset
  }
  base <- withheld_base("rates")
  # The columns with a note that has the exception, and those with one that
  # does not.
  noted <- function(report, dataset) {
    table <- render_case(
      report, "none",
      if (report == "Partner-Report") "benchmark_data" else "reference_data",
      flagged(dataset), "tbl-validation-summary")
    notes <- table$`_footnotes`
    notes <- notes[grepl("^(removed|exempted)_", notes$colname), ]
    alone <- grepl(infection_alone, unlist(notes$footnotes), fixed = TRUE)
    list(alone = sort(notes$colname[alone]), always = sort(notes$colname[!alone]))
  }
  none <- character(0)
  first <- c("exempted_1", "removed_1")
  second <- c("exempted_2", "removed_2")
  expect_identical(noted("Reference-Report", base$ref),
                   list(alone = first, always = none))
  expect_identical(noted("Reference-Report", without_flags(base$ref)),
                   list(alone = none, always = first))
  # Notes that both sides have alike stand at the first alone.
  expect_identical(noted("Partner-Report", base$benchmark),
                   list(alone = first, always = none))
  expect_identical(
    noted("Partner-Report", without_flags(base$benchmark, "no_interval.*_ref$")),
    list(alone = first, always = second))
  expect_identical(
    noted("Partner-Report", without_flags(base$benchmark, "no_interval.*_own$")),
    list(alone = second, always = first))
})

test_that("the text above the table of the records flagged says what the rules of
           the dataset's release did", {
  warned <- tibble::tibble(rule_id = 49L, n_removed = 1L, n_warned = 0L)
  unwarned <- warned["rule_id"]
  alone <- "it removes that infection alone."
  warning <- "A rule that is only a warning removes nothing"
  local((function() {
    install_render_setup("Reference-Report", "none")
    present <- validation_effect_text(warned, TRUE, sR)
    earlier <- validation_effect_text(warned, FALSE, sR)
    oldest <- validation_effect_text(unwarned, FALSE, sR)
    for (text in c(present, earlier, oldest)) {
      expect_match(text, "^A rule removes the whole patient record, with its")
      expect_match(text, "xception list can keep a record\\.$")
    }
    expect_identical(grepl(alone, c(present, earlier, oldest), fixed = TRUE),
                     c(TRUE, FALSE, FALSE))
    expect_identical(grepl(warning, c(present, earlier, oldest), fixed = TRUE),
                     c(TRUE, TRUE, FALSE))
    # A dataset without a summary, as of a release before it had one.
    expect_identical(validation_effect_text(NULL, FALSE, sR), oldest)
  })())
})

test_that("each report asks its own dataset which rules it was built with", {
  base <- withheld_base("rates")
  alone <- "it removes that infection alone."
  warning <- "A rule that is only a warning removes nothing"
  above <- function(report, data, sentence = alone) {
    knitted <- if (report == "Reference-Report")
      knit_reference_report(data) else knit_partner_report(data)
    expect_null(knitted$message)
    grepl(sentence, paste(visible_lines(knitted), collapse = " "), fixed = TRUE)
  }
  expect_true(above("Reference-Report", base$ref))
  expect_false(above("Reference-Report", without_flags(base$ref)))
  expect_true(above("Partner-Report", base$benchmark))
  earlier <- without_flags(base$benchmark, "no_interval.*_own$")
  expect_false(above("Partner-Report", earlier))
  # The department's summary decides, not that of the reference beside it.
  unwarned <- function(side) {
    earlier$validationSummary[[side]]$n_warned <- NULL
    earlier
  }
  expect_false(above("Partner-Report", unwarned("own"), warning))
  expect_true(above("Partner-Report", unwarned("ref"), warning))
})

test_that("the notes on what counts in a Total alone speak of one as of one", {
  base <- withheld_base()
  noted <- function(report, count) {
    partner <- report == "Partner-Report"
    dataset <- if (partner) base$benchmark else base$ref
    column <- if (partner) "n_total_only_own" else "n_total_only"
    vapply(list(
      c("tbl-agent-per-infection-rate",
        "infectious_agent_detection_rate_per_agent_table"),
      c("tbl-abr-infection-rate", "abr_infection_rate_table")),
      function(case) {
        table <- dataset[[case[[2L]]]]
        table[[column]][ia_total_rows(table)] <- count
        built <- render_case(
          report, "none", if (partner) "benchmark_data" else "reference_data",
          c(stats::setNames(list(table), case[[2L]]),
            if (partner) list(dataset_names = c("own", "ref"))), case[[1L]])
        notes <- as.character(unlist(built$`_footnotes`$footnotes))
        unique(grep("not in the released list|in this Total", notes,
                    value = TRUE))
      }, character(1L))
  }
  for (report in both_reports) {
    expect_identical(noted(report, 1L), c(
      paste("1 infectious agent is \u201cUnidentifiable\u201d, \u201cNot",
            "listed\u201d, or not in the released list. It counts in the Total",
            "only."),
      paste("1 of the infections in this Total has no row in this block because",
            "its resistant infectious agents are Unidentifiable, Not listed, or",
            "codes the released infectious-agent list lacks.")), info = report)
    expect_match(noted(report, 2L), "^2 (infectious agents are|.* have no row)")
  }
})

test_that("the note on the bacteria's first rows quotes the rows that the table has", {
  groups <- fixture_agent_per_infection_groups()
  block <- function(...) {
    ids <- c(...)
    rows <- groups[rep(2L, length(ids)), ]
    rows$node_id <- unname(ids)
    rows$group <- names(ids)
    dplyr::bind_rows(groups[1L, ], rows, groups[-(1:2), ])
  }
  local((function() {
    install_render_setup("Reference-Report", "none")
    note <- function(table) ia_summary_note(table, ia_summary_rows(table), sR)
    named <- function(first, last) paste0(
      "The rows from \u201c", first, "\u201d to \u201c", last,
      "\u201d divide the bacteria by Gram reaction and by oxygen requirement. ",
      "The groups beneath count the same infections again.")
    expect_identical(
      as.character(note(block(
        "Gram-positive" = "gram_reaction|positive",
        "Gram-negative" = "gram_reaction|negative",
        "Aerobic" = "oxygen_requirement|aerobic",
        "Facultatively anaerobic" = "oxygen_requirement|facultative-anaerobic"))),
      named("Gram-positive", "Facultatively anaerobic"))
    expect_identical(
      as.character(note(block(
        "Gram-negative" = "gram_reaction|negative",
        "Aerobic" = "oxygen_requirement|aerobic"))),
      named("Gram-negative", "Aerobic"))
    # Rows of one of the two divisions alone, as of a few infectious agents.
    for (table in list(
      groups, block("Gram-positive" = "gram_reaction|positive",
                    "Gram-negative" = "gram_reaction|negative"))) {
      expect_identical(as.character(note(table)), paste(
        "The rows for the Gram reaction and the oxygen requirement count the",
        "same infections as the groups beneath them."))
    }
  })())
})

test_that("the tables of resistances name no rows, which differ between their categories", {
  base <- withheld_base()
  for (report in both_reports) {
    partner <- report == "Partner-Report"
    for (table in c("tbl-abr-infection-rate", "tbl-organism-resistance-rate")) {
      tbl <- render_case(
        report, "none", if (partner) "benchmark_data" else "reference_data",
        if (partner) base$benchmark else base$ref, table)
      notes <- source_note_texts(tbl)
      expect_length(grep("^The rows for the Gram reaction and the oxygen",
                         notes), 1L)
      expect_length(grep("divide the bacteria", notes, fixed = TRUE), 0L)
    }
  }
})

test_that("the table of the patients exposed explains its two counts", {
  base <- withheld_base()
  for (report in both_reports) {
    partner <- report == "Partner-Report"
    tbl <- render_case(
      report, "none", if (partner) "benchmark_data" else "reference_data",
      if (partner) base$benchmark else base$ref, "tbl-patients-exposed")
    notes <- column_footnotes(tbl)
    expect_identical(notes[["count_exp"]], paste0(
      "N: The patients", if (partner) " in your department",
      " with at least one day of the factor."), info = report)
    expect_identical(notes[["count_days"]],
                     "Total days: Their days of the factor.", info = report)
  }
})

test_that("the introduction names a denominator only where the report has a rate over it", {
  switches <- c("includeIncidenceDensityTable", "includeRiskDensityRateTable",
                "includeAgentPerInfectionRateTable",
                "includeSecondaryBsiRateTable",
                "includeInfectiousAgentDetectionRateTable",
                "includeSsiRateTable")
  local((function() {
    leaked <- c("params", "reference_data", "incidence_table_prints",
                "risk_table_prints", "agent_per_infection_prints",
                "rates_denominators")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    reference_data <<- withheld_base()$ref
    paragraph <- function(...) {
      on <- c(...)
      params <<- as.list(stats::setNames(switches %in% on, switches))
      incidence_table_prints <<- params$includeIncidenceDensityTable
      risk_table_prints <<- params$includeRiskDensityRateTable
      agent_per_infection_prints <<- params$includeAgentPerInfectionRateTable
      setup_definition("Reference-Report", "rates_denominators")
      utils::tail(strsplit(trimws(methods_text(
        "Reference-Report", "_introduction.Rmd")), "\n+")[[1L]], 1L)
    }
    introduction_contents <<- ""
    named <- paste("The rates in this report have different denominators, such as",
                   "patient-days, infections, or surgical procedures. The text",
                   "and the notes of each table name them.")
    unnamed <- paste("The rates in this report have different denominators. The",
                     "text and the notes of each table name them.")
    for (days in switches[1:2]) for (infections in switches[3:5]) {
      expect_identical(paragraph(days, infections, switches[[6L]]), named,
                       info = paste(days, infections))
      expect_identical(paragraph(days, infections), unnamed)
      expect_identical(paragraph(infections, switches[[6L]]), unnamed)
      expect_identical(paragraph(days, switches[[6L]]), unnamed)
    }
    # A table that the dataset withholds whole prints no rate.
    reference_data <<- withheld_marked_reference(
      withheld_base(), list(list(table = "ssi_rate_table")))
    expect_identical(paragraph(switches[c(1L, 3L, 6L)]), unnamed)
  })())
})

test_that("the Partner Report's introductions speak of the reference where their table shows it", {
  prose <- function(file) collapse_ws(methods_text("Partner-Report", file))
  local((function() {
    leaked <- c("params", "benchmark_data", "surgery_table_state",
                "surgery_prose_names_table", "risk_table_prints",
                "own_table_prints", "not_comparable_tables",
                "risk_table_compares", "surgery_table_compares")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    texts <- function(dataset, operations = TRUE) {
      params <<- list(includeRiskDensityRateTable = TRUE,
                      includeSurgicalProcedureRateTable = operations)
      benchmark_data <<- dataset
      for (name in c("own_table_prints", "risk_table_prints",
                     "surgery_table_state", "surgery_prose_names_table",
                     "not_comparable_tables", "risk_table_compares",
                     "surgery_table_compares"))
        setup_definition("Partner-Report", name)
      list(risk = prose("_tbl-intro-risk-density.Rmd"),
           surgery = prose("_tbl-intro-surgical-procedure.Rmd"),
           table = prose("_methods-surgical-procedures.Rmd"))
    }
    dataset <- list(
      usage_density_rate_table =
        withheld_base()$benchmark$usage_density_rate_table,
      surgery_rate_table =
        surgery_engine_fixtures$benchmark$with_reference$surgery_rate_table)
    risk <- "shows where your department differs from the others."
    surgery <- "The reference shows how your department's differ from"
    first <- "The kinds of operations in a department bear on its infection rates."
    shown <- texts(dataset)
    expect_match(shown$risk, risk, fixed = TRUE)
    expect_match(shown$surgery, paste(first, surgery), fixed = TRUE)
    expect_match(shown$table, "The table gives the share of patients operated on",
                 fixed = TRUE)
    # A reference that has the tables and is not comparable with them, and none.
    refused <- c(dataset, list(not_comparable = data.frame(
      table = c("usage_density_rate_table", "surgery_rate_table"))))
    alone <- lapply(dataset, \(table)
      dplyr::select(table, !dplyr::ends_with("_ref")))
    for (own in list(texts(refused), texts(alone))) {
      expect_match(own$risk, "human milk, kangaroo care, and probiotics.$")
      expect_identical(own$surgery, first)
      expect_identical(own$table, shown$table)
    }
    # A department without operations has no table to speak of.
    none <- dataset
    none$surgery_rate_table <- dplyr::mutate(
      none$surgery_rate_table, n_patients_operated_own = 0L,
      n_operations_own = 0L)
    without <- texts(none)
    expect_identical(without$surgery, first)
    expect_identical(without$table, "")
    expect_identical(texts(dataset, operations = FALSE)$table, "")
  })())
})
