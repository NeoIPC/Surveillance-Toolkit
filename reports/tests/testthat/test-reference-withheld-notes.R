# What the Reference Report says about the rows, columns, figures, tables, and
# case-mix figures that its own dataset withholds. The marks are the engine's,
# set by its `withhold_cells()` on the stored reference
# (`withheld_marked_reference()`).

row_note <- "This report withholds this row."
column_note <- "This report withholds this column."
figure_note <- "This report withholds this figure."
table_note <- "This report does not show this table."
# How many tables a knitted report gives that sentence in place of. It stands
# there once for the PDF, which centres it, and once for every other format.
tables_not_shown <- function(text) {
  lengths(regmatches(text, gregexpr(paste("\\centering", table_note), text,
                                    fixed = TRUE)))
}

rates <- c("N", "Pooled", "Q₁", "Q₂", "Q₃")

# The dataset's figures behind the five columns of one measure in a table of
# two, whose names end in the measure's.
measure_parts <- function(count, suffix, columns) {
  figures <- c("pooled", "q1", "q2", "q3")
  limits <- c("ci_", "q1_ci_", "q2_ci_", "q3_ci_")
  stats::setNames(
    c(list(count), lapply(seq_along(figures), function(i) {
      paste0(c(figures[[i]], paste0(limits[[i]], c("lower", "upper"))),
             suffix)
    })), columns)
}

# Each table with one of its rows, by the keys the engine names it with, and
# the printed columns of that row's figures. The exposed patients and their
# mean days are two rows of the dataset and one of the table. A case whose
# columns do not follow the common names gives the figures behind each as
# `parts`.
noted_tables <- list(
  local({
    parts <- c(
      measure_parts("n", "", rates),
      measure_parts("n_receiving", "_share",
                    paste0("share_", c("count", "pooled", "q1", "q2", "q3"))))
    list(label = "tbl-antibiotic-utilization",
         slot = "antibiotic_utilization_table",
         keys = c(row_id = "J01CF04", atc5_group = "J01CF"),
         columns = names(parts), parts = parts)
  }),
  local({
    parts <- c(
      measure_parts("n_patients_operated", "_share",
                    c("count_share", "pooled", "q1", "q2", "q3")),
      measure_parts("n_operations", "_operations",
                    paste0(c("count", "pooled", "q1", "q2", "q3"),
                           "_operations")))
    # The table has columns for the quartiles of the operations only where a
    # row has them.
    with_quartiles <- function(ref) {
      operated <- !is.na(ref$surgery_rate_table$pooled_operations)
      for (quartile in paste0("q", 1:3, "_operations")) {
        ref$surgery_rate_table[[quartile]][operated] <- 1.5
      }
      ref
    }
    list(label = "tbl-surgical-procedure-rates", slot = "surgery_rate_table",
         keys = c(pro_cat = "inguinal_umbilical_hernia_repair"),
         columns = names(parts), parts = parts, prepare = with_quartiles)
  }),
  list(label = "tbl-incidence-density-rates",
       slot = "incidence_density_rate_table",
       keys = c(inf = "hap"), columns = rates),
  list(label = "tbl-device-associated-incidence-density-rates",
       slot = "dev_ass_incidence_density_rate_table",
       keys = c(dev = "vs"), columns = rates),
  list(label = "tbl-risk-density-rates", slot = "usage_density_rate_table",
       keys = c(factor = "human_milk"), columns = rates),
  list(label = "tbl-secondary-bsi-rates", slot = "secondary_bsi_rate_table",
       keys = c(event_type_key = "hap"), columns = c(rates, "Followed up")),
  list(label = "tbl-infectious-agent-detection-rate",
       slot = "infectious_agent_detection_rate_per_inf_type_table",
       keys = c(inf = "hap"), columns = c(rates, "Tested")),
  list(label = "tbl-agent-per-infection-rate",
       slot = "infectious_agent_detection_rate_per_agent_table",
       keys = c(node_id = "gram_reaction|negative"),
       columns = c(rates, "Primary sepsis/BSI", "Pneumonia",
                   "Necrotizing enterocolitis", "SSI")),
  list(label = "tbl-abr-infection-rate", slot = "abr_infection_rate_table",
       keys = c(abr = "mrsa", node_id = "gram_reaction|positive"),
       columns = rates),
  list(label = "tbl-organism-resistance-rate",
       slot = "infectious_agent_resistance_rate_table",
       keys = c(abr = "mrsa", node_id = "gram_reaction|positive"),
       columns = c(rates, "Tested")),
  list(label = "tbl-resistance-test-rate",
       slot = "resistance_test_rate_table",
       keys = c(cond = "if_3gcr", abr = "car"), columns = rates),
  list(label = "tbl-patients-exposed", slot = "patients_exposed_table",
       keys = c(factor = "ab", measure = "patients_exposed"),
       columns = c("count_exp", "pooled_exp", "q1_exp", "q2_exp", "q3_exp")),
  list(label = "tbl-patients-exposed", slot = "patients_exposed_table",
       keys = c(factor = "ab", measure = "mean_days"),
       columns = c("count_days", "pooled_days", "q1_days", "q2_days",
                   "q3_days")))

reference_table <- function(case, marks, ci = "all") {
  base <- withheld_base()
  if (!is.null(case$prepare)) base$ref <- case$prepare(base$ref)
  render_case("Reference-Report", ci, "reference_data",
              withheld_marked_reference(base, marks), case$label)
}

# The number of the printed row that a case names.
printed_row <- function(case) {
  stored <- withheld_base()$ref[[case$slot]]
  if (case$slot == "patients_exposed_table") {
    return(which(unique(as.character(stored$factor)) == case$keys[["factor"]]))
  }
  which(Reduce(`&`, lapply(names(case$keys), function(key) {
    as.character(stored[[key]]) %in% case$keys[[key]]
  })))
}

notes_of <- function(tbl) {
  unlist(tbl$`_footnotes`$footnotes)
}

test_that("a withheld row is noted on each of its figures and on no other", {
  for (case in noted_tables) {
    info <- paste(case$label, paste(case$keys, collapse = " "))
    row <- printed_row(case)
    expect_length(row, 1L)
    tbl <- reference_table(case, list(
      list(table = case$slot, keys = case$keys)))
    for (column in case$columns) {
      fn <- cell_footnotes(tbl, column)
      expect_identical(names(fn)[fn == row_note], as.character(row),
                       info = paste(info, column))
      # No note on the data stands beside it, whose figure is gone.
      expect_identical(unname(fn[names(fn) == row]), row_note, info = info)
    }
    expect_identical(sum(notes_of(tbl) == row_note), length(case$columns),
                     info = info)
    expect_false(any(notes_of(tbl) %in% c(column_note, figure_note)),
                 info = info)
  }
})

# The parts of the dataset's table behind each printed column of a case: the
# figure, and the limits of the interval that prints in its cell.
printed_parts <- function(case) {
  if (!is.null(case$parts)) return(case$parts)
  with_limits <- function(figure, limits) {
    c(figure, sprintf(limits, c("lower", "upper")))
  }
  parts <- c(
    list(count = "n", pooled = with_limits("pooled", "ci_%s")),
    lapply(c(q1 = "q1", q2 = "q2", q3 = "q3"), function(quartile) {
      with_limits(quartile, paste0(quartile, "_ci_%s"))
    }),
    list("Followed up" = "followup_pooled",
         Tested = with_limits("tested_pooled", "tested_ci_%s"),
         "Primary sepsis/BSI" = with_limits("pooled_bsi", "ci_%s_bsi"),
         Pneumonia = with_limits("pooled_hap", "ci_%s_hap"),
         "Necrotizing enterocolitis" =
           with_limits("pooled_nec", "ci_%s_nec"),
         SSI = with_limits("pooled_ssi", "ci_%s_ssi")))
  # The mean days have no interval, though the dataset has the columns for one.
  parts$pooled_days <- "pooled"
  # The two measures of the exposure table spell the columns of a rate each.
  spelled <- sub("_(exp|days)$", "", case$columns)
  spelled <- ifelse(spelled %in% rates,
                    c("count", "pooled", "q1", "q2", "q3")[
                      match(spelled, rates)], spelled)
  own <- case$columns %in% names(parts)
  stats::setNames(parts[ifelse(own, case$columns, spelled)], case$columns)
}

test_that("each part of a withheld figure is noted in the column that prints it", {
  for (case in noted_tables) {
    parts <- printed_parts(case)
    limits <- list()
    for (column in names(parts)) {
      for (part in parts[[column]]) {
        mark <- list(table = case$slot, part = part, keys = case$keys)
        if (grepl("ci_", part)) limits <- c(limits, list(mark))
        notes <- reference_table(case, list(mark))$`_footnotes`
        noted <- notes[notes$footnotes == figure_note, ]
        info <- paste(case$label, column, part)
        expect_identical(as.character(noted$colname), column, info = info)
        expect_equal(noted$rownum, printed_row(case), info = info)
        expect_false(any(notes$footnotes %in% c(column_note, row_note)),
                     info = info)
      }
    }
    # Where no interval prints, a withheld limit is no figure the reader misses.
    if (length(limits) > 0L) {
      expect_false(figure_note %in%
                     notes_of(reference_table(case, limits, ci = "none")),
                   info = case$label)
    }
  }
})

test_that("a withheld column is noted at its label", {
  for (case in noted_tables[!duplicated(vapply(noted_tables, `[[`, "", "slot"))]) {
    part <- printed_parts(case)[[1]]
    tbl <- reference_table(case, list(list(table = case$slot, part = part)))
    count <- if (case$slot == "patients_exposed_table")
      c("count_exp", "count_days") else case$columns[[1]]
    fn <- column_footnotes(tbl)
    expect_setequal(names(fn)[fn == column_note], count)
    expect_false(any(notes_of(tbl) %in% c(row_note, figure_note)),
                 info = case$label)
  }
})

test_that("a dataset that withholds nothing gives no table such a note", {
  for (case in noted_tables) {
    tbl <- reference_table(case, list())
    expect_false(any(c(row_note, column_note, figure_note) %in%
                       notes_of(tbl)), info = case$label)
  }
})

test_that("a table of which every row is withheld gives way to a sentence", {
  for (case in noted_tables) {
    expect_output(
      expect_null(reference_table(case, list(list(table = case$slot)))),
      table_note, fixed = TRUE)
    # And the texts that speak of the table can tell.
    expect_true(table_prints_figures(TRUE, withheld_base()$ref, case$slot),
                info = case$slot)
    expect_false(table_prints_figures(
      TRUE, withheld_marked_reference(withheld_base(),
                                      list(list(table = case$slot))),
      case$slot), info = case$slot)
  }
  # Marks over each row, which is how a class withholds its exposures.
  usage <- withheld_base()$ref$usage_density_rate_table
  marks <- lapply(as.character(usage$factor), function(factor) {
    list(table = "usage_density_rate_table", keys = c(factor = factor))
  })
  exposures <- Filter(\(case) case$slot == "usage_density_rate_table",
                      noted_tables)[[1]]
  expect_output(expect_null(reference_table(exposures, marks)), table_note,
                fixed = TRUE)
  # With one row left, the table stands.
  tbl <- reference_table(exposures, marks[-1])
  expect_s3_class(tbl, "gt_tbl")
  expect_identical(sum(notes_of(tbl) == row_note),
                   length(rates) * (nrow(usage) - 1L))
})

test_that("the table of antibiotic use stands without its withheld counts", {
  # The table asks its counts whether any antibiotic was given at all.
  case <- noted_tables[[1]]
  tbl <- reference_table(case, list(list(table = case$slot, part = "n")))
  expect_s3_class(tbl, "gt_tbl")
  expect_output(
    reference_table(modifyList(case, list(prepare = function(ref) {
      ref$antibiotic_utilization_table$n <- 0L
      ref
    })), list()),
    "No antibiotic utilization data", fixed = TRUE)
})

test_that("an empty table is withheld only where the dataset says so", {
  rows <- withheld_base()$ref$abr_infection_rate_table
  removal <- withheld_mark_cells(withheld_mark_cells_empty_index(),
                                 "abr_infection_rate_table",
                                 part = "row_removed")
  empty <- list(abr_infection_rate_table = rows[0, ])
  expect_false(withheld_table_whole(empty, "abr_infection_rate_table"))
  empty$withheld <- removal
  expect_true(withheld_table_whole(empty, "abr_infection_rate_table"))
  expect_false(withheld_table_whole(empty, "resistance_test_rate_table"))
  # A removal recorded under the keys of its row says the same, and so does a
  # mark over a column, which the table has with or without such a removal.
  empty$withheld <- withheld_mark_cells(
    withheld_mark_cells_empty_index(), "abr_infection_rate_table",
    part = "row_removed",
    keys = c(abr = "mrsa", node_id = "total", group = "Total"))
  expect_true(withheld_table_whole(empty, "abr_infection_rate_table"))
  empty$withheld <- withheld_mark_cells(
    withheld_mark_cells_empty_index(), "abr_infection_rate_table",
    part = "pooled")
  expect_true(withheld_table_whole(empty, "abr_infection_rate_table"))
  # The same record beside standing rows says that others left the table.
  standing <- list(abr_infection_rate_table = rows, withheld = removal)
  expect_false(withheld_table_whole(
    standing, "abr_infection_rate_table",
    lapply(rows[c("abr", "node_id", "group")], as.character)))
})

test_that("the report whose surgical site infection rate is withheld says so wherever it takes figures along", {
  # The calculation withholds the rows beneath the overall one with it.
  ssi_row <- function(row_kind, level) {
    list(table = "ssi_rate_table",
         keys = c(row_kind = row_kind, level = level, parent_group = NA))
  }
  dataset <- withheld_marked_reference(withheld_base(), c(
    lapply(c("superficial_incisional", "deep_incisional", "organ_space"),
           \(depth) ssi_row("depth", depth)),
    list(ssi_row("overall", NA))))
  report <- knit_reference_report(dataset, preset = "full")
  expect_null(report$message)
  text <- collapse_ws(report$text)
  # The table of the infectious agents down to the species, those of the
  # resistance, and that of the surgical site infections.
  expect_identical(tables_not_shown(text), 5L)
  expect_identical(
    intersect(c("tbl-infectious-agent-species",
                "tbl-abr-infection-rate", "tbl-organism-resistance-rate",
                "tbl-resistance-test-rate", "tbl-ssi-rate-per-100-procedures"),
              knitted_tables(report)),
    character(0))
  expect_no_match(text, "An empty table indicates", fixed = TRUE)
  expect_no_match(text, "Resistance testing completeness is reported",
                  fixed = TRUE)
  expect_match(text, "This report does not show the counts of infectious agents.",
               fixed = TRUE)
  expect_no_match(text, "In total,", fixed = TRUE)
  expect_no_match(text, "incomplete or inconsistent", fixed = TRUE)

  # Nothing of it stands in the report of the same dataset unmarked.
  report <- knit_reference_report(withheld_base()$ref, preset = "full")
  text <- collapse_ws(report$text)
  expect_no_match(text, "This report (withholds|does not show)")
  expect_match(text, "An empty table indicates", fixed = TRUE)
  expect_match(text, "Resistance testing completeness is reported",
               fixed = TRUE)
})

test_that("no report prints the word NULL where the reference withholds its tables", {
  # A chunk prints its last value unless that is invisible, and a table that
  # gives way to a sentence is NULL. So the whole text is searched, whichever
  # chunk or helper hands it on.
  base <- withheld_base()
  # The rate of surgical site infections first, since it takes others with it.
  slots <- vapply(pooled_figure_cases(), `[[`, "", "slot")
  slots <- c("ssi_rate_table", setdiff(slots, "ssi_rate_table"))
  reference <- base$ref
  for (slot in slots) {
    if (nrow(reference[[slot]]) > 0L)
      reference <- neoipcr::withhold_cells(reference, slot)
  }
  tables <- list(includeResistantPathogenInfectionRateTable = TRUE,
                 includeOrganismResistanceRateTable = TRUE,
                 includeAntibioticResistanceTestRateTable = TRUE,
                 includeOutlierInterpretation = TRUE)
  reports <- list(
    reference = knit_reference_report(reference, preset = "full"),
    partner = knit_partner_report(
      neoipcr::get_benchmark_data(own = base$own, ref = reference), tables),
    "partner alone" = knit_partner_report(
      neoipcr::get_benchmark_data(own = base$own), tables))
  for (report in names(reports)) {
    expect_null(reports[[report]]$message, label = report)
    expect_no_match(reports[[report]]$text, "\\bNULL\\b", info = report)
  }
  expect_match(reports$reference$text, table_note, fixed = TRUE)
})

# Where only 1 or 2 departments operate, the calculation gives the overall rows
# of the operations and of the surgical site infections alone, both withheld,
# and withholds the three totals taken from the first.
few_departments_operate <- function() {
  reference <- withheld_base()$ref
  reference$surgery_rate_table <- reference$surgery_rate_table[
    reference$surgery_rate_table$pro_cat == "overall", ]
  reference$ssi_rate_table <- reference$ssi_rate_table[
    reference$ssi_rate_table$row_kind == "overall", ]
  reference <- neoipcr::withhold_cells(
    reference, "ssi_rate_table",
    keys = c(row_kind = "overall", level = NA, parent_group = NA))
  reference <- neoipcr::withhold_cells(reference, "surgery_rate_table",
                                       keys = c(pro_cat = "overall"))
  for (slot in c("n_surgical_departments", "n_surgical_patients",
                 "n_surgical_procedures")) {
    reference <- neoipcr::withhold_cells(reference, slot)
  }
  reference
}

test_that("a report of a network in which hardly any department operates gives no number of the operations", {
  report <- knit_reference_report(few_departments_operate(), preset = "full")
  expect_null(report$message)
  expect_identical(
    intersect(c("tbl-surgical-procedure-rates",
                "tbl-ssi-rate-per-100-procedures"), knitted_tables(report)),
    character(0))
  section <- sub("^.*### Surgical Procedures", "", report$text)
  section <- collapse_ws(sub("## Sources and Attributions.*$", "", section))
  expect_match(section, table_note, fixed = TRUE)
  # The section's opening, which gives the three totals.
  expect_no_match(section, "operated on", fixed = TRUE)
})

test_that("a department's operations stand beside a reference in which hardly any department operates", {
  benchmark <- neoipcr::get_benchmark_data(own = withheld_base()$own,
                                           ref = few_departments_operate())
  for (label in c("tbl-surgical-procedure-rates",
                  "tbl-ssi-rate-per-100-procedures")) {
    tbl <- render_case("Partner-Report", "pooled", "benchmark_data", benchmark,
                       label = label)
    # Every row says why it has no figure of the reference, not the first alone.
    notes <- cell_footnotes(tbl, "pooled_ref")
    withheld <- notes[notes == "The reference dataset withholds this row."]
    expect_identical(names(withheld),
                     as.character(seq_len(nrow(tbl$`_data`))), info = label)
  }
})

test_that("a report whose every infectious agent leaves with the surgical site infections says so", {
  # Where these infections alone have an infectious agent, the calculation
  # takes every row out of the table of the agents but the Total, whose
  # figures over all infection types it withholds.
  base <- withheld_base()
  slot <- "infectious_agent_detection_rate_per_agent_table"
  base$ref[[slot]][c("n_bsi", "n_hap", "n_nec")] <- 0L
  dataset <- withheld_marked_reference(base, list(list(
    table = "ssi_rate_table",
    keys = c(row_kind = "overall", level = NA, parent_group = NA))))
  expect_identical(dataset[[slot]]$level, 0L)
  expect_true(is.na(dataset[[slot]]$n))
  report <- knit_reference_report(dataset, preset = "full")
  expect_null(report$message)
  expect_true("tbl-agent-per-infection-rate" %in% knitted_tables(report))
  expect_match(collapse_ws(report$text),
               "This report does not show the counts of infectious agents.",
               fixed = TRUE)
})

test_that("the opening on infectious agents reads each count that a mark withholds", {
  # The opening gives the infectious agents and the infections with one, the
  # count and the denominator of the table's Total.
  slot <- "infectious_agent_detection_rate_per_agent_table"
  base <- withheld_base()
  total <- which(ia_total_rows(base$ref[[slot]]))
  expect_length(total, 1L)
  for (part in c("n", "total")) {
    dataset <- withheld_marked_reference(base, list(list(
      table = slot, part = part,
      keys = unlist(base$ref[[slot]][total, c("node_id", "group")]))))
    text <- collapse_ws(knit_reference_report(dataset, preset = "full")$text)
    expect_match(text,
                 "This report does not show the counts of infectious agents.",
                 fixed = TRUE, info = part)
    expect_no_match(text, "incomplete or inconsistent", fixed = TRUE,
                    info = part)
  }
})

test_that("a case-mix figure is withheld with each of its pieces", {
  base <- withheld_base()
  for (figure in c("birth_weight_figure", "gestational_age_figure")) {
    for (piece in c("density", "frequency", "location_parameters", "scale")) {
      dataset <- withheld_marked_reference(
        base, list(list(table = figure, part = piece)))
      expect_true(withheld_figure(dataset, figure), info = piece)
    }
    expect_false(withheld_figure(base$ref, figure))
  }
})

test_that("the text points to no table without figures and to no median that none prints", {
  pointer <- "enterocolitis, as well as the composite endpoint 'severe infection',"
  devices <- "Device-associated infections can be found in"
  guidance <- "the departmental median (Q₂) is generally more representative"
  text_of <- function(dataset) {
    report <- knit_reference_report(dataset, preset = "class-range-edition")
    expect_null(report$message)
    collapse_ws(report$text)
  }
  dataset <- withheld_marked_reference(withheld_base(), list())
  dataset[class_edition_missing_tables] <- list(NULL)
  text <- text_of(dataset)
  expect_match(text, pointer, fixed = TRUE)
  expect_match(text, devices, fixed = TRUE)
  expect_match(text, guidance, fixed = TRUE)
  # A reference of fewer than 15 departments has no quartile in any row.
  few <- dataset
  for (slot in c("incidence_density_rate_table",
                 "dev_ass_incidence_density_rate_table")) {
    few[[slot]][paste0("q", 1:3)] <- NA_real_
  }
  text <- text_of(few)
  expect_match(text, pointer, fixed = TRUE)
  expect_no_match(text, guidance, fixed = TRUE)
  withheld <- withheld_marked_reference(
    withheld_base(), list(list(table = "incidence_density_rate_table")))
  withheld[class_edition_missing_tables] <- list(NULL)
  text <- text_of(withheld)
  expect_no_match(text, pointer, fixed = TRUE)
  expect_match(text, devices, fixed = TRUE)
})

test_that("a class that withholds its patients prints neither figure nor table of them", {
  marks <- c(
    lapply(c("n_patients", "n_enrollments", "n_patient_days",
             "birth_weight_figure", "gestational_age_figure",
             "incidence_density_rate_table", "patients_exposed_table",
             "usage_density_rate_table"), function(table) list(table = table)),
    list(list(table = "dev_ass_incidence_density_rate_table",
              keys = c(dev = "niv"))))
  dataset <- withheld_marked_reference(withheld_base(), marks)
  dataset[class_edition_missing_tables] <- list(NULL)
  report <- knit_reference_report(dataset, preset = "class-range-edition")
  expect_null(report$message)
  text <- collapse_ws(report$text)
  for (variable in c("birth weights", "gestational ages")) {
    expect_match(text, paste0(
      "This report does not show the distribution of ", variable,
      ". Distribution of ", variable,
      " of the infants included in this report."), fixed = TRUE)
  }
  expect_no_match(text, "Not enough data", fixed = TRUE)
  # No text speaks of a table that prints no figures: no reference to the
  # withheld table of risk and protective factors before the closing section,
  # and the AWaRe entry within it, whose explanation of the risk densities
  # prints with the reference leading to the caption above the withheld note.
  shown <- collapse_ws(paste(visible_lines(report), collapse = "\n"))
  risk_refs <- gregexpr("@tbl-risk-density-rates", shown,
                        fixed = TRUE)[[1]]
  expect_equal(sum(risk_refs != -1L), 1L)
  at_sections <- gregexpr("Sources and Attributions", shown, fixed = TRUE)[[1]]
  closing <- at_sections[length(at_sections)]
  expect_no_match(substr(shown, 1, closing), "@tbl-risk-density-rates",
                  fixed = TRUE)
  expect_match(substr(shown, closing, nchar(shown)),
               "in @tbl-risk-density-rates come from it", fixed = TRUE)
  expect_no_match(shown, "Besides the inherent risk factors", fixed = TRUE)
  expect_match(shown, paste(
    "The rates in this report have different denominators. The text and the",
    "notes of each table name them."), fixed = TRUE)
  expect_identical(knitted_tables(report),
                   "tbl-device-associated-incidence-density-rates")
  expect_identical(tables_not_shown(text), 3L)
})
