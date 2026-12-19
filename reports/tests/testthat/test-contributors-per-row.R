# The per-row contributors' statement beneath a pooled table: each printed
# row's own departments and patients from the table_contributors slot, in one
# clause per row joined in the table's print order; a row whose patients the
# dataset stores as withheld carries its departments only; an unlabelled row,
# an entry without a department count, and a printed row the slot carries no
# entry for (in a slot that holds per-row entries) all halt the render, so the
# list never reads as complete with a row lost; while a slot with only the
# whole-table entry, and a dataset with no contributors, print nothing. Where
# the table has an inclusion rule, the same statement carries a Quartiles half
# per row, each row its own entering departments and the row entering one
# dropping the demonstrative "those"; a row no one entered names no Quartiles
# clause and one entered at nought names its nought, while a rule of NULL
# leaves the statement its counts half alone.
# The builder is contributors_per_row_statement(); its call site, driven
# through contributors_per_row_note(), reads the slot the dataset carries.
# These cases drive the builder over the English strings directly, so they
# need no render and no neoipcr: they read what a render reads, the shared
# helpers and get_string_resources() over a report directory. The helpers reach
# the string resources by name, so the setup leaves them where a render would
# leave them, in the global environment, and removes exactly what it added.

# The refusal class for a printed row the statement was asked to list but
# cannot state; the render halts rather than drop it.
UNSTATED <- "neoipc_contributors_per_row_unstated"

# Runs one case over the English resources: the helpers and the string
# resources stand in the global environment the way install_render_setup's
# `<<-` leaves them, since get_string_resources() and format_integer() read sR
# by name. Like render_case, it records the global names present on entry and
# removes every one the case added when it ends, so a case leaves no sR for the
# next to read by mistake, and restores the working directory whether the case
# finishes or an assertion throws.
with_english_resources <- function(expr) {
  before <- ls(globalenv())
  old <- setwd(report_path("Reference-Report"))
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
    setwd(old)
  })
  source("../common/helpers.R")
  assign("localeObj", list(language = "en"), envir = globalenv())
  assign("sR", get_string_resources(localeObj), envir = globalenv())
  force(expr)
}

test_that("the per-row statement names each printed row its own counts", {
  with_english_resources({
    cS <- sR$contributors
    contrib <- data.frame(
      table = rep("usage_density_rate_table", 4L),
      abr = rep(NA_character_, 4L),
      row = c("bsi", "hap", "ssi", NA_character_),
      n_departments = c(9L, 7L, 4L, 6L),
      n_patients = c(247L, 198L, 5L, 210L),
      stringsAsFactors = FALSE)
    ids <- c("bsi", "hap", "ssi")
    labs <- c("Sepsis/BSI", "Pneumonia/HAP", "Surgical site infection")

    # Literal pins for the lead and both clause texts, so wording drift in a
    # template cannot pass on both sides of a recomposed expectation.
    expect_identical(
      as.character(interpolate_translation(cS$perRow, rows = "X")),
      "Pooled, per row: X.")
    expect_identical(
      as.character(interpolate_translation(
        cS$clauseRow, row = "R", departments = "9", patients = "247")),
      "R, 9 departments, 247 patients")
    expect_identical(
      as.character(interpolate_translation(
        cS$clauseRowDepartments, row = "R", departments = "7")),
      "R, 7 departments")

    # Every row present: three clauses joined by the semicolon separator,
    # each naming its row, in the order the ids stand.
    expect_identical(
      contributors_per_row_statement(contrib, "usage_density_rate_table", sR,
                                     row_ids = ids, row_labels = labs),
      interpolate_translation(
        cS$perRow,
        rows = paste(
          c(interpolate_translation(cS$clauseRow, row = labs[1],
                                    departments = "9", patients = "247"),
            interpolate_translation(cS$clauseRow, row = labs[2],
                                    departments = "7", patients = "198"),
            interpolate_translation(cS$clauseRow, row = labs[3],
                                    departments = "4", patients = "5")),
          collapse = cS$separatorClauses)))

    # A row whose patients the dataset stores as withheld reads as a blank
    # count and prints its departments only; the rest keep both counts.
    withheld_slot <- contrib
    withheld_slot$n_patients[withheld_slot$row == "hap"] <- NA_integer_
    expect_identical(
      contributors_per_row_statement(withheld_slot, "usage_density_rate_table",
                                     sR, row_ids = ids, row_labels = labs),
      interpolate_translation(
        cS$perRow,
        rows = paste(
          c(interpolate_translation(cS$clauseRow, row = labs[1],
                                    departments = "9", patients = "247"),
            interpolate_translation(cS$clauseRowDepartments, row = labs[2],
                                    departments = "7"),
            interpolate_translation(cS$clauseRow, row = labs[3],
                                    departments = "4", patients = "5")),
          collapse = cS$separatorClauses)))

    # A row the slot carries no entry for (no "neonatal" row here), in a slot
    # that does hold per-row entries, halts the render: a slot listing per-row
    # entries lists one for every data row, so a printed row without one is a
    # defect.
    expect_error(
      contributors_per_row_statement(contrib, "usage_density_rate_table", sR,
                                     row_ids = c("neonatal", "hap"),
                                     row_labels = c("NEC", "Pneumonia/HAP")),
      "no entry", class = UNSTATED)

    # A slot holding only the whole-table entry (its row is NA) answers nothing,
    # however the printed row is named: the whole-table entry prints nowhere.
    whole_only <- data.frame(
      table = "usage_density_rate_table", abr = NA_character_,
      row = NA_character_, n_departments = 6L, n_patients = 210L,
      stringsAsFactors = FALSE)
    expect_identical(
      contributors_per_row_statement(whole_only, "usage_density_rate_table", sR,
                                     row_ids = "Total", row_labels = "Total"),
      character(0))

    # The silence is table-qualified: another table's per-row entries do not
    # defeat this table's whole-table-only silence (dropping the table test
    # from the gate would let it list rows it has no entry for).
    mixed <- data.frame(
      table = c("incidence_density_rate_table", "usage_density_rate_table"),
      abr = c(NA_character_, NA_character_),
      row = c("bsi", NA_character_),
      n_departments = c(9L, 6L), n_patients = c(247L, 210L),
      stringsAsFactors = FALSE)
    expect_identical(
      contributors_per_row_statement(mixed, "usage_density_rate_table", sR,
                                     row_ids = "Total", row_labels = "Total"),
      character(0))

    # No contributors at all (a dataset saved before they arrived).
    expect_identical(
      contributors_per_row_statement(NULL, "usage_density_rate_table", sR,
                                     row_ids = ids, row_labels = labs),
      character(0))
  })
})

test_that("a printed row the statement cannot state halts the render", {
  with_english_resources({
    contrib <- data.frame(
      table = rep("usage_density_rate_table", 2L),
      abr = rep(NA_character_, 2L),
      row = c("bsi", "hap"),
      n_departments = c(9L, 7L),
      n_patients = c(247L, 198L),
      stringsAsFactors = FALSE)

    # Unequal-length row_ids and row_labels is a wiring error: a printed row
    # cannot be named.
    expect_error(
      contributors_per_row_statement(contrib, "usage_density_rate_table", sR,
                                     row_ids = c("bsi", "hap"),
                                     row_labels = "Sepsis/BSI"),
      "needs both", class = UNSTATED)

    # A label the wiring left unresolved would drop its row from the list.
    expect_error(
      contributors_per_row_statement(contrib, "usage_density_rate_table", sR,
                                     row_ids = c("bsi", "hap"),
                                     row_labels = c(NA_character_, "Pneumonia/HAP")),
      "no label", class = UNSTATED)

    # An entry with no department count would drop its row; the statement keeps
    # the departments printed for every row it lists, so none may be missing.
    no_dep <- contrib
    no_dep$n_departments[no_dep$row == "bsi"] <- NA_integer_
    expect_error(
      contributors_per_row_statement(no_dep, "usage_density_rate_table", sR,
                                     row_ids = "bsi", row_labels = "Sepsis/BSI"),
      "no number of departments", class = UNSTATED)

    # An entering-departments count that is neither one shared number nor one
    # per printed row is a wiring error; it aborts rather than drop the whole
    # Quartiles half and leave the statement reading complete.
    expect_error(
      contributors_per_row_statement(
        contrib, "usage_density_rate_table", sR,
        row_ids = c("bsi", "hap"),
        row_labels = c("Sepsis/BSI", "Pneumonia/HAP"),
        inclusion = list(rule = "days", units = "device-days",
                         departments = c(1L, 2L, 3L))),
      "needs its own", class = UNSTATED)
  })
})

test_that("the per-row clause takes the singular of a count that is one", {
  with_english_resources({
    cS <- sR$contributors

    # One patient among several departments takes the patients-only singular
    # of the both-count clause: a patient transferred between departments
    # contributes to each but counts once.
    one_patient <- data.frame(
      table = rep("resistance_test_rate_table", 2L),
      abr = c("3gcr", "3gcr"), row = c("node_a", "node_b"),
      n_departments = c(5L, 6L), n_patients = c(1L, 2L),
      stringsAsFactors = FALSE)
    expect_identical(
      contributors_per_row_statement(one_patient, "resistance_test_rate_table",
                                     sR, row_ids = "node_a",
                                     row_labels = "Node A", abr = "3gcr"),
      interpolate_translation(cS$perRow,
        rows = interpolate_translation(
          cS$clauseRow_patients_one, row = "Node A",
          departments = "5", patients = "1")))
    expect_identical(
      contributors_per_row_statement(one_patient, "resistance_test_rate_table",
                                     sR, row_ids = "node_b",
                                     row_labels = "Node B", abr = "3gcr"),
      interpolate_translation(cS$perRow,
        rows = interpolate_translation(
          cS$clauseRow, row = "Node B", departments = "6", patients = "2")))

    # One department, many patients takes the departments-only singular of the
    # both-count clause.
    one_department <- data.frame(
      table = "resistance_test_rate_table", abr = "3gcr", row = "node_a",
      n_departments = 1L, n_patients = 30L, stringsAsFactors = FALSE)
    expect_identical(
      contributors_per_row_statement(one_department, "resistance_test_rate_table",
                                     sR, row_ids = "node_a",
                                     row_labels = "Node A", abr = "3gcr"),
      interpolate_translation(cS$perRow,
        rows = interpolate_translation(
          cS$clauseRow_departments_one, row = "Node A",
          departments = "1", patients = "30")))

    # Both counts one takes the doubly singular clause.
    both_one <- data.frame(
      table = "resistance_test_rate_table", abr = "3gcr", row = "Total",
      n_departments = 1L, n_patients = 1L, stringsAsFactors = FALSE)
    expect_identical(
      contributors_per_row_statement(both_one, "resistance_test_rate_table",
                                     sR, row_ids = "Total", row_labels = "Total",
                                     abr = "3gcr"),
      interpolate_translation(cS$perRow,
        rows = interpolate_translation(
          cS$clauseRow_departments_one_patients_one, row = "Total",
          departments = "1", patients = "1")))

    # A withheld row whose departments stand one takes the departments-only
    # singular.
    withheld_one_dep <- data.frame(
      table = "incidence_density_rate_table", abr = NA_character_,
      row = "bsi", n_departments = 1L, n_patients = NA_integer_,
      stringsAsFactors = FALSE)
    expect_identical(
      contributors_per_row_statement(withheld_one_dep,
                                     "incidence_density_rate_table", sR,
                                     row_ids = "bsi", row_labels = "BSI"),
      interpolate_translation(cS$perRow,
        rows = interpolate_translation(
          cS$clauseRowDepartments_departments_one, row = "BSI",
          departments = "1")))
  })
})

test_that("the abr beside a row id selects that category's own entry", {
  with_english_resources({
    cS <- sR$contributors
    # The same row id under two categories carries its own counts; abr picks
    # the entry, so the two categories do not merge.
    collide <- data.frame(
      table = rep("resistance_test_rate_table", 2L),
      abr = c("3gcr", "car"), row = c("node", "node"),
      n_departments = c(3L, 5L), n_patients = c(12L, 40L),
      stringsAsFactors = FALSE)
    expect_identical(
      contributors_per_row_statement(collide, "resistance_test_rate_table", sR,
                                     row_ids = "node", row_labels = "Node",
                                     abr = "3gcr"),
      interpolate_translation(cS$perRow,
        rows = interpolate_translation(cS$clauseRow, row = "Node",
                                       departments = "3", patients = "12")))
    expect_identical(
      contributors_per_row_statement(collide, "resistance_test_rate_table", sR,
                                     row_ids = "node", row_labels = "Node",
                                     abr = "car"),
       interpolate_translation(cS$perRow,
         rows = interpolate_translation(cS$clauseRow, row = "Node",
                                        departments = "5", patients = "40")))
  })
})

test_that("the one per-row statement carries its Quartiles half", {
  with_english_resources({
    cS <- sR$contributors
    contrib <- data.frame(
      table = rep("usage_density_rate_table", 4L),
      abr = rep(NA_character_, 4L),
      row = c("bsi", "hap", "ssi", NA_character_),
      n_departments = c(9L, 7L, 4L, 6L),
      n_patients = c(247L, 198L, 5L, 210L),
      stringsAsFactors = FALSE)
    ids <- c("bsi", "hap", "ssi")
    labs <- c("Sepsis/BSI", "Pneumonia/HAP", "Surgical site infection")
    rule <- "at least 50 device-days"

    # Literal pins for the Quartiles clause and its singular: the count
    # entering one department drops the demonstrative "those".
    expect_identical(
      as.character(interpolate_translation(
        cS$clauseRowQuartiles, row = "R", quartile_departments = "3",
        inclusion_rule = rule)),
      "R, 3 departments, those with at least 50 device-days")
    expect_identical(
      as.character(interpolate_translation(
        cS$clauseRowQuartiles_quartile_departments_one, row = "R",
        quartile_departments = "1", inclusion_rule = rule)),
      "R, 1 department with at least 50 device-days")

    # Each printed row its own entering departments, the row entering one
    # taking the singular, in the one statement beside the counts half.
    inclusion <- list(rule = "days", units = "device-days",
                      departments = c(3L, 2L, 1L))
    expect_identical(
      contributors_per_row_statement(contrib, "usage_density_rate_table", sR,
                                     row_ids = ids, row_labels = labs,
                                     inclusion = inclusion),
      interpolate_translation(
        cS$perRowQuartiles,
        rows = paste(
          c(interpolate_translation(cS$clauseRow, row = labs[1],
                                    departments = "9", patients = "247"),
            interpolate_translation(cS$clauseRow, row = labs[2],
                                    departments = "7", patients = "198"),
            interpolate_translation(cS$clauseRow, row = labs[3],
                                    departments = "4", patients = "5")),
          collapse = cS$separatorClauses),
        quartile_rows = paste(
          c(interpolate_translation(cS$clauseRowQuartiles, row = labs[1],
                                    quartile_departments = "3",
                                    inclusion_rule = rule),
            interpolate_translation(cS$clauseRowQuartiles, row = labs[2],
                                    quartile_departments = "2",
                                    inclusion_rule = rule),
            interpolate_translation(cS$clauseRowQuartiles_quartile_departments_one,
                                    row = labs[3], quartile_departments = "1",
                                    inclusion_rule = rule)),
          collapse = cS$separatorClauses)))

    # A rule of NULL gives the statement its counts half alone, the form a table
    # without quartiles takes.
    expect_identical(
      contributors_per_row_statement(contrib, "usage_density_rate_table", sR,
                                     row_ids = ids, row_labels = labs,
                                     inclusion = list(rule = NULL)),
      interpolate_translation(
        cS$perRow,
        rows = paste(
          c(interpolate_translation(cS$clauseRow, row = labs[1],
                                    departments = "9", patients = "247"),
            interpolate_translation(cS$clauseRow, row = labs[2],
                                    departments = "7", patients = "198"),
            interpolate_translation(cS$clauseRow, row = labs[3],
                                    departments = "4", patients = "5")),
          collapse = cS$separatorClauses)))
  })
})

test_that("the per-row quartiles follow the table's own rule for its rows", {
  with_english_resources({
    cS <- sR$contributors
    contrib <- data.frame(
      table = "usage_density_rate_table", abr = NA_character_,
      row = c("bsi", "hap"), n_departments = c(9L, 7L),
      n_patients = c(247L, 198L), stringsAsFactors = FALSE)
    ids <- c("bsi", "hap")
    labs <- c("Sepsis/BSI", "Pneumonia/HAP")
    counts_txt <- paste(
      c(interpolate_translation(cS$clauseRow, row = labs[1],
                               departments = "9", patients = "247"),
        interpolate_translation(cS$clauseRow, row = labs[2],
                               departments = "7", patients = "198")),
      collapse = cS$separatorClauses)

    # A row no one entered (a blank quartile count) is counted but names no
    # Quartiles clause; a row entered at nought names its nought, so its blank
    # quartiles print their reason. The counts half lists both rows.
    expect_identical(
      contributors_per_row_statement(
        contrib, "usage_density_rate_table", sR, row_ids = ids,
        row_labels = labs,
        inclusion = list(rule = "count", units = "patient-days",
                         departments = c(NA_integer_, 0L))),
      interpolate_translation(
        cS$perRowQuartiles, rows = counts_txt,
        quartile_rows = interpolate_translation(
          cS$clauseRowQuartiles, row = labs[2], quartile_departments = "0",
          inclusion_rule = "at least 5 patient-days")))

    # Where every printed row shares one entered count, the wiring's single
    # number reaches each row that shows quartiles.
    expect_identical(
      contributors_per_row_statement(
        contrib, "usage_density_rate_table", sR, row_ids = ids,
        row_labels = labs,
        inclusion = list(rule = "days", units = "device-days",
                         departments = 4L)),
      interpolate_translation(
        cS$perRowQuartiles, rows = counts_txt,
        quartile_rows = paste(
          c(interpolate_translation(cS$clauseRowQuartiles, row = labs[1],
                                    quartile_departments = "4",
                                    inclusion_rule = "at least 50 device-days"),
            interpolate_translation(cS$clauseRowQuartiles, row = labs[2],
                                    quartile_departments = "4",
                                    inclusion_rule = "at least 50 device-days")),
          collapse = cS$separatorClauses)))
  })
})

test_that("a table pooling two measures carries both in its per-row statement", {
  with_english_resources({
    cS <- sR$contributors
    # A table whose printed rows are pooled under two measures (the antibiotic
    # table: the days of therapy and the patients receiving each substance)
    # names each row its own counts half, then one Quartiles clause per
    # measure, worded as the whole-table statement words it. The counts half is
    # measure-agnostic: the slot carries one entry per row, while the two
    # measures ride the Quartiles half. Leading one measure and dropping the
    # other would lose its entering departments from the report.
    contrib <- data.frame(
      table = rep("antibiotic_utilization_table", 4L),
      abr = rep(NA_character_, 4L),
      row = c("atc_a", "atc_b", "atc_c", NA_character_),
      n_departments = c(9L, 7L, 4L, 6L),
      n_patients = c(247L, 198L, 5L, 210L),
      stringsAsFactors = FALSE)
    ids <- c("atc_a", "atc_b", "atc_c")
    labs <- c("Amoxicillin", "Meropenem", "Vancomycin")
    rows_txt <- paste(
      c(interpolate_translation(cS$clauseRow, row = labs[1],
                                departments = "9", patients = "247"),
        interpolate_translation(cS$clauseRow, row = labs[2],
                                departments = "7", patients = "198"),
        interpolate_translation(cS$clauseRow, row = labs[3],
                                departments = "4", patients = "5")),
      collapse = cS$separatorClauses)
    measures <- list(
      list(rule = "days", units = cS$unitsPatientDays, labels = labs,
           counts = c(3L, 3L, 3L)),
      list(measure = cS$measureReceiving, rule = "count",
           units = cS$unitsPatientsGivenAntibiotic, labels = labs,
           counts = c(2L, 2L, 2L)))
    # The two measures' clauses composed independently, through the shared-count
    # keys their singleton entered counts select. Building the expectation from
    # these literals, not from the builder's own measure helper, is what lets
    # the assembled statement below fail if the measures' clauses were keyed or
    # ordered wrong; composing them through that helper would move both sides
    # together and prove nothing about the assembly.
    days_clause <- as.character(interpolate_translation(
      cS$clauseShared, quartile_departments = "3",
      inclusion_rule = interpolate_translation(cS$inclusionDays,
        units = cS$unitsPatientDays)))
    receiving_clause <- as.character(interpolate_translation(
      cS$measureShared, measure = cS$measureReceiving,
      quartile_departments = "2",
      inclusion_rule = interpolate_translation(cS$inclusionCount,
        units = cS$unitsPatientsGivenAntibiotic)))

    # Literal pin for the new lead, so wording drift in the template cannot
    # pass on both sides of a recomposed expectation.
    expect_identical(
      as.character(interpolate_translation(cS$perRowMeasures,
                                          rows = "X", clauses = "C")),
      "Pooled, per row: X. Quartiles: C.")

    # A shared count stands in a measure-less clause, whose singular drops the
    # demonstrative "those".
    expect_identical(
      days_clause,
      "3 departments, those with at least 50 patient-days in the period")

    # The named measure's clause names the measure inside the sentence.
    expect_identical(
      receiving_clause,
      "for the patients receiving a substance, 2 departments, those with at least 5 patients given an antibiotic")

    # The two-measure statement: per-row counts, then the two measures' clauses
    # in order, composed here from the independently built clause literals.
    expect_identical(
      contributors_per_row_statement(contrib, "antibiotic_utilization_table", sR,
                                     row_ids = ids, row_labels = labs,
                                     measures = measures),
      interpolate_translation(
        cS$perRowMeasures, rows = rows_txt,
        clauses = paste(c(days_clause, receiving_clause),
                        collapse = cS$separatorClauses)))

    # An empty `measures` is the no-measures form, so the statement is the counts
    # half alone in the `perRow` lead. Both empty shapes a caller might pass stand
    # for "no measures pooled here"; pinning each holds that contract, since a
    # zero-length argument that reached the builder would otherwise reach the
    # measure-clause loop with nothing to enter and could silently take a
    # different key than a non-empty pool.
    expect_identical(
      contributors_per_row_statement(contrib, "antibiotic_utilization_table", sR,
                                     row_ids = ids, row_labels = labs,
                                     measures = character(0)),
      interpolate_translation(cS$perRow, rows = rows_txt))
    expect_identical(
      contributors_per_row_statement(contrib, "antibiotic_utilization_table", sR,
                                     row_ids = ids, row_labels = labs,
                                     measures = list()),
      interpolate_translation(cS$perRow, rows = rows_txt))
  })
})

test_that("a printed row without an entry halts the render", {
  with_english_resources({
    contrib <- data.frame(
      table = "usage_density_rate_table", abr = NA_character_,
      row = "bsi", n_departments = 9L, n_patients = 247L,
      stringsAsFactors = FALSE)
    # The slot carries an entry for "bsi" only; "hap" prints and would enter a
    # quartile count. A slot listing per-row entries lists one for every data
    # row, so a printed row without one is a defect and the render halts, rather
    # than the two halves silently naming different rows.
    expect_error(
      contributors_per_row_statement(
        contrib, "usage_density_rate_table", sR,
        row_ids = c("bsi", "hap"),
        row_labels = c("Sepsis/BSI", "Pneumonia/HAP"),
        inclusion = list(rule = "days", units = "device-days",
                         departments = c(3L, 7L))),
      "no entry", class = UNSTATED)
  })
})
