# Pins the Partner surgery table as it renders from the joined two-measure
# benchmark tables the generator stores in `reports/tests/fixtures/surgery-tables.rds`:
# the department's own count and rate of each measure under "Your
# data", the reference's pooled figure and quartiles under "Reference data",
# both under the measure's spanner, each figure with its interval, the
# quartiles of the operations only where a row has one, the sparse notes under
# each measure's own count, the
# department-only join without any reference block, and the no-data note where
# the dataset carries no slot. The outlier notes are pinned in their own tests
# on the scenarios the generator designed for them: the share scenario carries
# share outliers above and below the reference range, the operations scenario
# operations outliers above and below it and share outliers below it, so a
# note joining two names and one joining three to four occur.
#
#   Rscript reports/tests/run-report-tests.R

if (!requireNamespace("gt", quietly = TRUE)) {
  rlang::abort("gt is required to build the surgery tables these tests read")
}

# One Partner case like `render_case`, but also answering the outlier state the
# table's chunk computes beside the gt object: the callout block is a separate
# asis chunk the harness does not evaluate, so the chunk's outlier texts are
# read out of the case's environment before it is cleaned.
# `join_group_names` is read out of the report's _setup.qmd like the width
# helpers, as the chunk calls it.
render_partner_case <- function(ci, table, contributors = NULL) {
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup("Partner-Report", ci)
  setup_definition("Partner-Report", "join_group_names")
  # The surgery chunk classifies each measure with the outlier framework, which
  # the render's _setup.qmd sources whole at its top. The harness pulls the
  # width helpers from _setup.qmd by name but not this standalone file, so it is
  # sourced whole here too — the same code the render loads.
  source(report_path("Partner-Report", "metric-states.R"), local = FALSE)
  assign("benchmark_data",
         c(list(surgery_rate_table = table),
           if (is.null(contributors)) list() else
             list(table_contributors = list(ref = contributors))),
         envir = globalenv())
  # The chunk reads whether its table prints from `_setup.qmd`, as the
  # section's introduction does; pull that same reading for the case.
  setup_definition("Partner-Report", "surgery_table_state")
  tbl <- build_table_chunk("Partner-Report", "tbl-surgical-procedure-rates")
  list(
    tbl = tbl,
    outlier_texts = get0("surgery_outlier_texts", envir = globalenv()),
    check = get0("check_outlier_interpretation", envir = globalenv()))
}

# The contributors' entry the reference of this benchmark carries for the
# surgery table, as `neoipcr` writes it: the surgery entry stands over the
# population, the same departments and patients as the patients-exposed table,
# not the surgical pool. The Partner table reads it through the benchmark's
# `table_contributors$ref`, the slot the engine fills when it joins a
# reference that carries one.
ref_benchmark_contributors_entry <- function(pool) {
  pop_patients <- pool$n_patients
  data.frame(
    table = "surgery_rate_table",
    abr = NA_character_,
    row = NA_character_,
    n_departments = pool$n_departments,
    n_patients = if (is.list(pop_patients)) pop_patients$total
                 else pop_patients,
    stringsAsFactors = FALSE)
}

test_that("the Partner surgery table renders both measures with the reference
           beside them and names the one group outside it", {
  case <- render_partner_case("all",
                              surgery_engine_fixtures$benchmark$with_reference$surgery_rate_table)
  tbl <- case$tbl

  # The nine rows in the engine's fixed factor order, under the shared group
  # labels and the table block's overall label.
  expect_equal(as.character(tbl$`_data`$pro_cat),
               c("Overall", "Neurosurgery", "Cardiac and great-vessel surgery",
                 "Non-cardiac thoracic surgery", "Abdominal surgery",
                 "Abdominal wall surgery", "Inguinal and umbilical hernia repair",
                 "Head, neck, and upper airway surgery",
                 "Skin, soft tissue, perineal, and urogenital surgery"))

  # Per measure: the department's No. and Rate under "Your data", the
  # reference's Pooled and quartiles under "Reference data" — the heading
  # "Pooled" stands over reference figures only, as in every other Partner
  # table. No row of this scenario has quartiles of the operations, so their
  # columns are left out.
  expect_equal(shown_labels(tbl),
               c(header_en$count_no, header_en$rate, header_en$pooled,
                 header_en$q1, header_en$q2, header_en$q3,
                 header_en$count_no, header_en$rate, header_en$pooled))
  # The declared fixed widths must sum to 100: gt's LaTeX writer turns each
  # width into a fraction of \linewidth and never scales them up to
  # table.width, so an unused share becomes space between the columns and the
  # narrow columns overflow.
  expect_equal(sum(declared_widths(tbl)), 100, tolerance = 1e-6)
  sm <- spanner_members(tbl)
  expect_equal(sm[["Patients operated on (%)"]],
               c("count_share", "pooled", "pooled_ref", "q1", "q2", "q3"))
  expect_equal(sm[["Operations per patient operated on"]],
               c("count_operations", "pooled_operations",
                 "pooled_ref_operations"))
  expect_equal(sm[["Your data"]], c("count_share", "pooled"))
  expect_equal(sm[["Reference data"]][1:4],
               c("pooled_ref", "q1", "q2", "q3"))

  # gt prints a spanner of the higher level above the lower one's: the two
  # measures stand over the four side spanners, as in every other benchmarked
  # table. The side spanners of the operations measure carry the same labels
  # as the share's, which the label-keyed lookup above cannot tell apart, so
  # the built table's spanner frame pins the levels and the operations sides'
  # members and labels: spanners nested the other way round, or an exchange
  # of own and reference figures there, would leave these lines.
  sp <- tbl$`_spanners`
  lab <- as.character(sp$spanner_label)
  lvl <- vapply(seq_len(nrow(sp)), function(i) sp$spanner_level[[i]], integer(1))
  measures <- which(lab %in% c("Patients operated on (%)",
                               "Operations per patient operated on"))
  expect_length(measures, 2L)
  expect_equal(lvl[measures], c(2L, 2L))
  sides <- which(lab %in% c("Your data", "Reference data"))
  expect_length(sides, 4L)
  expect_equal(lvl[sides], rep(1L, 4))
  own_ops <- sides[vapply(sides, function(i)
    "count_operations" %in% as.character(sp$vars[[i]]), logical(1))]
  expect_length(own_ops, 1L)
  expect_equal(lab[own_ops], "Your data")
  expect_equal(as.character(sp$vars[[own_ops]]),
               c("count_operations", "pooled_operations"))
  ref_ops <- sides[vapply(sides, function(i)
    "pooled_ref_operations" %in% as.character(sp$vars[[i]]), logical(1))]
  expect_length(ref_ops, 1L)
  expect_equal(lab[ref_ops], "Reference data")
  expect_equal(as.character(sp$vars[[ref_ops]]), "pooled_ref_operations")

  # Each measure's "No." is its own Counted: the patients operated on, then the
  # procedures. The department has two patients operated and three procedures,
  # both in neurosurgery and hernia repair — the procedures split two and one.
  expect_equal(unname(body_cells(tbl, header_en$count_no, nth = 1L)),
               c("2", "2", "0", "0", "0", "0", "1", "0", "0"))
  expect_equal(unname(body_cells(tbl, header_en$count_no, nth = 2L)),
               c("3", "2", "0", "0", "0", "0", "1", "0", "0"))

  # The department's figures carry their intervals, and the reference's pooled
  # ones theirs where they stand. The share quartiles are pinned per column.
  # The open sides of the first and third quartiles' intervals print as the
  # share's minimum and as open.
  expect_equal(unname(body_cells(tbl, header_en$rate, nth = 1L)[1]),
               "33.3 (4.3–77.7)")
  expect_equal(unname(body_cells(tbl, header_en$pooled, nth = 1L)[1]),
               "33.3 (23.9–44.0)")
  expect_equal(unname(body_cells(tbl, header_en$q1, nth = 1L)[1]),
               "16.7 (0.0–16.7)")
  expect_equal(unname(body_cells(tbl, header_en$q2, nth = 1L)[7]),
               "25.0 (0.0–50.0)")
  expect_equal(unname(body_cells(tbl, header_en$q3, nth = 1L)[1]),
               "50.0 (50.0–open)")
  expect_equal(unname(body_cells(tbl, header_en$rate, nth = 2L)[1]),
               "1.5 (1.0–80.6)")
  expect_equal(unname(body_cells(tbl, header_en$pooled, nth = 2L)[1]),
               "1.1 (1.0–1.6)")
  expect_equal(unname(body_cells(tbl, header_en$pooled, nth = 2L)[2]),
               "1.0 (1.0–2.4)")
  expect_equal(unname(body_cells(tbl, header_en$pooled, nth = 2L)[7]),
               "1.1 (1.0–1.8)")

  # A zero share splices nothing the reference does not have: the department's
  # zero row carries its own interval, while the reference's zero pooled figure
  # prints bare because its confidence bounds are absent — merging a figure
  # into an interval whose bounds are absent would print substituted dashes
  # between the parentheses. The reference's own quartiles stand bare where the
  # display test hid them.
  expect_equal(unname(body_cells(tbl, header_en$rate, nth = 1L)[3]),
               "0.0 (0.0–45.9)")
  expect_equal(unname(body_cells(tbl, header_en$pooled, nth = 1L)[3]), "0.0")
  expect_equal(unname(body_cells(tbl, header_en$pooled, nth = 1L)[7]),
               "25.0 (14.9–38.3)")
  expect_equal(unname(body_cells(tbl, header_en$q2, nth = 1L)[3]), "—")
  expect_equal(unname(body_cells(tbl, header_en$rate, nth = 2L)[3]), "—")

  # The sparse note under each measure's own count where the engine's flag
  # marks a non-missing figure. The share's denominator is patients, not
  # events, so it stands on its own sentence, naming the threshold and the
  # unit and pointing at the interval it prints; it covers all nine rows,
  # since the six-patient denominator flags every share the table prints. The
  # operations' note keeps the event wording, on the three rows that print a
  # figure of their own.
  share_sparse <- cell_footnotes(tbl, "count_share")
  ops_sparse <- cell_footnotes(tbl, "count_operations")
  expect_setequal(names(share_sparse), as.character(1:9))
  expect_true(all(share_sparse == paste0(
    "The equivalent of fewer than 16 independent patients in the ",
    "denominator; the share is uncertain, as its confidence interval ",
    "shows.")))
  expect_setequal(names(ops_sparse), c("1", "2", "7"))
  sparse_events <- paste(
    "The equivalent of fewer than 16 independent events; the rate is",
    "uncertain, as its confidence interval shows.")
  expect_true(all(ops_sparse == sparse_events))
  # Its two patients operated on are too few for an interval of certain width.
  expect_setequal(names(cell_footnotes(tbl, "pooled_operations")),
                  c("1", "2", "7"))
  expect_match(cell_footnotes(tbl, "pooled_operations"),
               "Fewer than 9 infants", fixed = TRUE)
  # The reference's figures take the notes of their own flags at the figure:
  # its neurosurgery operations rest on nine procedures.
  expect_identical(cell_footnotes(tbl, "pooled_ref_operations"),
                   c("2" = sparse_events))

  # The footnotes, each pinned by enough of its text to tell it from its
  # sibling: the two "No." definitions, the two department rate notes, the two
  # reference pooled notes, the definition and the counting rule.
  notes <- paste(unlist(tbl$`_footnotes`$footnotes), collapse = "\n")
  # Each footnote names its own column's heading: the department's notes lead
  # with "Rate" beside the "Rate" heading, the reference's with "Pooled".
  expect_match(notes,
               "Rate: The share of your department's patients with at least 1",
               fixed = TRUE)
  expect_match(notes,
               "Rate: The operations per patient your department operated on",
               fixed = TRUE)
  expect_match(notes, "Pooled: The share of patients with at least 1 surgical",
               fixed = TRUE)
  expect_match(notes,
               "of the row's group, of any group in the overall row",
               fixed = TRUE)
  expect_match(notes, "surgical procedures of the row's group, each counted once",
               fixed = TRUE)
  expect_match(notes,
               "share of your department's patients with at least 1 surgical",
               fixed = TRUE)
  expect_match(notes,
               "operations per patient your department operated on in the",
               fixed = TRUE)
  expect_match(notes, paste0("The share of patients with at least 1 surgical ",
                             "procedure of the row's group, calculated across ",
                             "all departments in the reference data."),
               fixed = TRUE)
  expect_match(notes, paste0("The operations per patient operated on in the ",
                             "row's group, calculated across all departments ",
                             "in the reference data."), fixed = TRUE)
  expect_match(notes, "A surgical procedure makes at least 1 incision",
               fixed = TRUE)
  expect_match(notes, "Each procedure counts once, by all its codes",
               fixed = TRUE)

  # The reference is there to read, so the interpretation runs. The department
  # sits inside the reference's share range in hernia repair. In neurosurgery,
  # whose operations the reference flags as sparse, its share has no quartiles
  # and lies above the interval of the pooled one, (3.6–16.4).
  expect_identical(case$check, TRUE)
  expect_length(case$outlier_texts, 1L)
  expect_match(case$outlier_texts, paste0(
    "in Neurosurgery (33.3%, upper limit 16.4%), where the reference gives no ",
    "quartiles."), fixed = TRUE)
  # The joined reference here carries no contributors entry: the statement
  # prints nowhere, while the reference's own quartiles print on these rows —
  # the entry's absence keeps it out, not a missing reference. The note on the
  # open limits of those quartiles stands alone.
  expect_identical(
    vapply(tbl$`_source_notes`, as.character, character(1)),
    "An interval that ends in “open” has no upper limit: too few departments enter the quartile to give one.")
})

test_that("the Partner surgery table notes each side's share by its stored flags", {
  # The department's neurosurgery share stands without an interval, and few
  # infants carry its hernia share. The reference's hernia share is sparse,
  # with an interval of few degrees of freedom, and its first quartile of 0
  # rests on zeros.
  table <- surgery_engine_fixtures$benchmark$with_reference$surgery_rate_table
  neuro <- which(table$pro_cat == "neurosurgery")
  hernia <- which(table$pro_cat == "inguinal_umbilical_hernia_repair")
  table$no_interval_share_own[neuro] <- TRUE
  table$ci_lower_share_own[neuro] <- NA_real_
  table$ci_upper_share_own[neuro] <- NA_real_
  table$few_patients_share_own[hernia] <- TRUE
  table$sparse_data_share_ref[hernia] <- TRUE
  table$df_low_share_ref[hernia] <- TRUE
  table$q1_zero_note_share_ref[hernia] <- TRUE
  noted <- function(tbl, column, row) {
    notes <- cell_footnotes(tbl, column)
    unname(notes[names(notes) == as.character(row)])
  }
  tbl <- render_partner_case("all", table)$tbl
  sparse <- "The equivalent of fewer than 16 independent patients in the denominator; the share is uncertain"
  uncertain <- "Its uncertainty cannot be estimated from the data"
  expect_equal(unname(body_cells(tbl, header_en$rate, nth = 1L)[neuro]),
               "33.3")
  expect_identical(noted(tbl, "pooled", neuro),
                   paste0(uncertain, ", so it has no confidence interval."))
  expect_length(noted(tbl, "count_share", neuro), 0L)
  expect_identical(noted(tbl, "pooled", hernia), paste(
    "Fewer than 9 infants, or infants contributing very unequally, carry",
    "this figure, so the width of its interval is itself uncertain."))
  expect_equal(unname(body_cells(tbl, header_en$pooled, nth = 1L)[hernia]),
               "25.0 (14–39)")
  expect_identical(noted(tbl, "pooled_ref", hernia), c(
    paste0(sparse, ", as its confidence interval shows."),
    paste("The pooled interval rests on fewer than 8 degrees of freedom, as",
          "few departments, or a few large ones, carry the pooled figure, so",
          "its own width is uncertain.")))
  expect_identical(noted(tbl, "q1", hernia),
                   "None recorded in 6 of 18 departments.")
  # Without the intervals, only the notes that do not explain one remain.
  tbl <- render_partner_case("none", table)$tbl
  expect_identical(noted(tbl, "pooled", neuro), paste0(uncertain, "."))
  expect_length(noted(tbl, "pooled", hernia), 0L)
  expect_identical(noted(tbl, "pooled_ref", hernia), paste0(sparse, "."))
  expect_length(noted(tbl, "q1", hernia), 0L)
})

test_that("each setting of the Partner Report prints its own intervals of the surgery table alone", {
  table <- surgery_engine_fixtures$benchmark$with_operations_outliers$surgery_rate_table
  table$q1_zero_note_share_ref[1] <- TRUE
  columns <- list(rate = c("pooled", "pooled_operations"),
                  pooled = c("pooled_ref", "pooled_ref_operations"),
                  quartiles = c("q1", "q2", "q3", "q1_ref_operations",
                                "q2_ref_operations", "q3_ref_operations"))
  sparse <- "as its confidence interval shows"
  for (ci in names(columns)) {
    tbl <- render_partner_case(ci, table)$tbl
    merged <- vapply(tbl$`_boxhead`$var[
      tbl$`_boxhead`$type == "default"], function(column) {
        any(grepl("(", gt::extract_cells(tbl, columns = column,
                                         output = "html"), fixed = TRUE))
      }, logical(1))
    expect_setequal(names(merged)[merged], columns[[ci]])
    # A note speaks of the interval of the figure it stands for, and the note
    # on a quartile of zeros explains that quartile's.
    expect_true(length(cell_footnotes(tbl, "count_operations")) > 0L)
    expect_identical(
      any(grepl(sparse, cell_footnotes(tbl, "count_operations"),
                fixed = TRUE)), ci == "rate", info = ci)
    expect_identical(length(cell_footnotes(tbl, "q1")) > 0L,
                     ci == "quartiles", info = ci)
  }
})

test_that("the Partner surgery table drops the intervals the configuration
           leaves out", {
  case <- render_partner_case("none",
                              surgery_engine_fixtures$benchmark$with_reference$surgery_rate_table)
  tbl <- case$tbl
  expect_equal(shown_labels(tbl),
               c(header_en$count_no, header_en$rate, header_en$pooled,
                 header_en$q1, header_en$q2, header_en$q3,
                 header_en$count_no, header_en$rate, header_en$pooled))
  bare <- unlist(list(
    body_cells(tbl, header_en$rate, nth = 1L),
    body_cells(tbl, header_en$rate, nth = 2L),
    body_cells(tbl, header_en$pooled, nth = 1L),
    body_cells(tbl, header_en$pooled, nth = 2L),
    body_cells(tbl, header_en$q1, nth = 1L)))
  expect_false(any(grepl("(", bare, fixed = TRUE)))
  expect_equal(unname(body_cells(tbl, header_en$rate, nth = 1L)[1]), "33.3")
  expect_equal(unname(body_cells(tbl, header_en$q3, nth = 1L)[7]), "50.0")
  # The share's sparse note takes the no-interval variant once its interval
  # leaves the table, dropping the clause that points at it.
  share_sparse <- cell_footnotes(tbl, "count_share")
  expect_setequal(names(share_sparse), as.character(1:9))
  expect_true(all(share_sparse ==
    "The equivalent of fewer than 16 independent patients in the denominator; the share is uncertain."))
})

test_that("the Partner surgery table stands the contributors note over the
           joined reference, worded as the Reference Report words its own", {
   # The benchmark joins the mixed_quartiles reference, whose share quartiles
   # show on two rows while its operations quartiles show nowhere: the note
   # gives the entry's pooled sentence and the share's clause, and no
   # operations clause. The numbers are the fixture's: 18 departments, 108
   # patients, 18 departments entering the share's quartiles.
   pool <- surgery_engine_fixtures$reference$mixed_quartiles
   case <- render_partner_case(
     "all", surgery_engine_fixtures$benchmark$with_reference$surgery_rate_table,
     contributors = ref_benchmark_contributors_entry(pool))
   source <- vapply(case$tbl$`_source_notes`, as.character, character(1))
   expect_length(source, 2L)
   expect_match(source[[1L]], "An interval that ends in “open”", fixed = TRUE)
   expect_identical(source[[2L]], paste0(
     "Pooled: 18 departments, 108 patients. Quartiles: 18 departments, ",
     "those with at least 5 patients and a surgical procedure in the period."))
 })

test_that("the Partner surgery table prints the pooled contributors sentence
           when no row shows its quartiles", {
   # The benchmark over the no_quartiles reference: the share's and the
   # operations' quartiles stand blanked on every row, so neither measure
   # earns a clause, while the entry still stands and the pooled sentence
   # prints with it. This reference has five departments and twenty-eight
   # patients, so the sentence's numbers come from the entry, not the table.
   pool <- surgery_engine_fixtures$reference$no_quartiles
   table <- surgery_engine_fixtures$benchmark$with_reference$surgery_rate_table
   blanked <- c("q1", "q2", "q3")
   for (side in c("share", "operations")) {
     for (q in blanked)
       table[[paste0(q, "_", side, "_ref")]] <- NA_real_
   }
   case <- render_partner_case("all", table,
                               contributors = ref_benchmark_contributors_entry(pool))
   source <- paste(unlist(case$tbl$`_source_notes`), collapse = "\n")
   expect_identical(source, "Pooled: 5 departments, 28 patients.")
 })

test_that("the Partner surgery note's operations clause names each printed
           row's own count, skipping a row whose count stands blanked", {
    # The stored operations quartiles show nowhere and every stored count
    # reads 0, so quartiles and counts are both overwritten here: a join over
    # a reference whose departments enter the operations quartiles stands
    # them the same way. The
    # clause lists every row that carries a count, printed rows and rows the
    # engine stores a count for alike — only a blanked count drops its row,
    # as cell withholding blanks it — so the overall row leaves the list and
    # the eight groups that remain stand in the printed order, each naming
    # its own count. The overall row's share count stands blanked with it,
    # as every figure of a withheld row goes together; the share clause then
    # reads the pooled count from the first row that still carries one. The
    # labels are the displayed ones, so a misaligned
    # count or label fails this whole-note match.
    pool <- surgery_engine_fixtures$reference$mixed_quartiles
    table <- surgery_engine_fixtures$benchmark$with_reference$surgery_rate_table
    rows <- as.character(table$pro_cat)
    q1 <- rep(NA_real_, nrow(table))
    q1[rows %in% c("overall", "abdominal_surgery",
                    "inguinal_umbilical_hernia_repair")] <- 0
    table$q1_operations_ref <- q1
    table$q2_operations_ref <- q1
    table$q3_operations_ref <- q1
    counts <- rep(1L, nrow(table))
    counts[rows == "overall"] <- NA
    counts[rows == "abdominal_surgery"] <- 4L
    counts[rows == "inguinal_umbilical_hernia_repair"] <- 2L
    table$quartile_departments_operations_ref <- counts
    table$quartile_departments_share_ref[rows == "overall"] <- NA
    case <- render_partner_case("all", table,
                                contributors = ref_benchmark_contributors_entry(pool))
    source <- as.character(case$tbl$`_source_notes`[[2L]])
    expect_identical(source, paste0(
      "Pooled: 18 departments, 108 patients. Quartiles: 18 departments, ",
      "those with at least 5 patients and a surgical procedure in the period; ",
      "for the operations per patient operated on, for each row, the ",
      "departments with at least 5 patients operated on in the group: ",
      "Neurosurgery 1, Cardiac and great-vessel surgery 1, ",
      "Non-cardiac thoracic surgery 1, Abdominal surgery 4, Abdominal wall ",
      "surgery 1, Inguinal and umbilical hernia repair 2, Head, neck, and ",
      "upper airway surgery 1, Skin, soft tissue, perineal, and urogenital ",
      "surgery 1."))
  })

test_that("the Partner surgery table renders the department-only join without
           any reference block or outlier note", {
  case <- render_partner_case("all",
                              surgery_engine_fixtures$benchmark$without_reference$surgery_rate_table)
  tbl <- case$tbl
  expect_equal(shown_labels(tbl),
               c(header_en$count_no, header_en$rate,
                 header_en$count_no, header_en$rate))
  expect_equal(sum(declared_widths(tbl)), 100, tolerance = 1e-6)
  sm <- spanner_members(tbl)
  expect_equal(names(sm),
               c("Patients operated on (%)", "Operations per patient operated on"))
  expect_equal(sm[["Patients operated on (%)"]], c("count_share", "pooled"))
  expect_equal(unname(body_cells(tbl, header_en$rate, nth = 1L)[1]),
               "33.3 (4.3–77.7)")
  expect_equal(unname(body_cells(tbl, header_en$rate, nth = 2L)[1]),
               "1.5 (1.0–80.6)")
  expect_length(case$outlier_texts, 0L)
  expect_identical(case$check, FALSE)
  # No reference block, and no contributors entry in the benchmark: no note.
  expect_length(tbl$`_source_notes`, 0L)
})

test_that("the Partner surgery table prints its no-data note for a stored
           dataset it cannot read a table from", {
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup("Partner-Report", "all")
  assign("benchmark_data", list(), envir = globalenv())
  setup_definition("Partner-Report", "surgery_table_state")
  tbl <- NULL
  printed <- capture.output(
    tbl <- build_table_chunk("Partner-Report", "tbl-surgical-procedure-rates"))
  expect_null(tbl)
  expect_match(paste(printed, collapse = "\n"),
               "No surgical procedure data available for this report.",
               fixed = TRUE)
})

test_that("the Partner surgery table names the older release for a stored
           dataset whose slot holds the single-rate table", {
  # NEOIPC-PERMANENT(dataset-format): see the reading in the table chunk.
  # The engine that stored this shape filled the slot with its one measure
  # of rate over procedures, the columns neoipcr's table held before the two
  # measures, down to the last commit of that era; the department's own share
  # columns the reading needs are absent. The department did have operations,
  # so the reading says which form the data stand in instead of claiming
  # there are none.
  old_shape <- tibble::tibble(
    pro_cat = c("overall", "neurosurgery"),
    n_own = c(30L, 4L),
    rate_own = c(12.5, 8.3),
    ci_lower_own = c(8.0, 1.1), ci_upper_own = c(14.7, 25.5),
    q1_own = c(9.0, 9.0), q2_own = c(11.0, 11.0), q3_own = c(14.0, 14.0))
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup("Partner-Report", "all")
  assign("benchmark_data", list(surgery_rate_table = old_shape),
         envir = globalenv())
  setup_definition("Partner-Report", "surgery_table_state")
  tbl <- NULL
  printed <- capture.output(
    tbl <- build_table_chunk("Partner-Report", "tbl-surgical-procedure-rates"))
  expect_null(tbl)
  expect_match(paste(printed, collapse = "\n"),
               paste0("The surgical procedure data were saved by an earlier ",
                      "release in a form this report cannot show."),
               fixed = TRUE)
})

test_that("the Partner surgery table names the older release for a stored
           dataset whose slot holds the released single-rate table", {
  # Coverage pin, green on the current code: the case above builds the older
  # table neoipcr's tests used, while the release stored the pooled figure
  # under `pooled_own`; the reading accepts either name, and this pins the
  # released one.
  released_shape <- tibble::tibble(
    pro_cat = c("overall", "neurosurgery"),
    n_own = c(30L, 4L),
    pooled_own = c(12.5, 8.3),
    ci_lower_own = c(8.0, 1.1), ci_upper_own = c(14.7, 25.5),
    q1_own = c(9.0, 9.0), q2_own = c(11.0, 11.0), q3_own = c(14.0, 14.0))
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup("Partner-Report", "all")
  assign("benchmark_data", list(surgery_rate_table = released_shape),
         envir = globalenv())
  setup_definition("Partner-Report", "surgery_table_state")
  tbl <- NULL
  printed <- capture.output(
    tbl <- build_table_chunk("Partner-Report", "tbl-surgical-procedure-rates"))
  expect_null(tbl)
  expect_match(paste(printed, collapse = "\n"),
               paste0("The surgical procedure data were saved by an earlier ",
                      "release in a form this report cannot show."),
               fixed = TRUE)
})

# The gate is the decision recorded by the merge; the note the reader sees is
# a separate callout chunk after the table, as in every other benchmarked
# table whose reference the merge refused. Driving that chunk asserts the note
# prints: dropping the chunk's cat() turns this red while the gate stays green.
test_that("the Partner surgery table prints the not-comparable callout when the merge refused its reference", {
  bm <- surgery_engine_fixtures$benchmark$without_reference
  bm$not_comparable <- data.frame(table = "surgery_rate_table",
                                  stringsAsFactors = FALSE)
  printed <- capture.output(
    render_case("Partner-Report", "all", "benchmark_data", bm,
                label = "not_comparable_surgical_procedures",
                table = "tbl-surgical-procedure-rates", preceding = FALSE))
  joined <- paste(printed, collapse = "\n")
  expect_match(joined, "{.callout-warning}", fixed = TRUE)
  expect_match(joined, "calculated under other rate definitions", fixed = TRUE)
})

test_that("the Partner surgery table prints its no-data note for a dataset
           whose two-measure slot records no operations", {
  # The two-measure shape, so the sentence naming an older release is wrong
  # here: the department simply has no surgical procedures.
  stored <-
    surgery_engine_fixtures$benchmark$without_reference$surgery_rate_table
  expect_true(all(c("n_patients_operated_own", "n_operations_own") %in%
                    names(stored)))
  no_operations <- dplyr::mutate(
    stored, n_patients_operated_own = 0L, n_operations_own = 0L)
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup("Partner-Report", "all")
  assign("benchmark_data", list(surgery_rate_table = no_operations),
         envir = globalenv())
  setup_definition("Partner-Report", "surgery_table_state")
  tbl <- NULL
  printed <- capture.output(
    tbl <- build_table_chunk("Partner-Report", "tbl-surgical-procedure-rates"))
  expect_null(tbl)
  expect_match(paste(printed, collapse = "\n"),
               "No surgical procedure data available for this report.",
               fixed = TRUE)
})

test_that("the Partner surgery table names the older release for a stored
           dataset whose slot holds the two-measure table without the
           sparse-data flags", {
  # NEOIPC-PERMANENT(dataset-format): see the reading in the table chunk.
  # The Reference Report's shape check names the sparse-data flags among the
  # columns of the current two-measure table; a stored side that lacks them
  # is an older form, and reading it as a current table loses the sparse
  # footnotes silently.
  stored <-
    surgery_engine_fixtures$benchmark$without_reference$surgery_rate_table
  expect_true(all(c("sparse_data_share_own", "sparse_data_operations_own") %in%
                    names(stored)))
  no_flags <- dplyr::select(
    stored, -dplyr::any_of(c("sparse_data_share_own",
                             "sparse_data_operations_own")))
  expect_false("sparse_data_share_own" %in% names(no_flags))
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup("Partner-Report", "all")
  # The chunk's table path classifies through the outlier framework, which the
  # render's _setup.qmd sources whole; loaded here so an older shape wrongly
  # read as current fails on the rendering, not on a missing helper.
  source(report_path("Partner-Report", "metric-states.R"), local = FALSE)
  assign("benchmark_data", list(surgery_rate_table = no_flags),
         envir = globalenv())
  setup_definition("Partner-Report", "surgery_table_state")
  tbl <- NULL
  printed <- capture.output(
    tbl <- build_table_chunk("Partner-Report", "tbl-surgical-procedure-rates"))
  expect_null(tbl)
  expect_match(paste(printed, collapse = "\n"),
               paste0("The surgical procedure data were saved by an earlier ",
                      "release in a form this report cannot show."),
               fixed = TRUE)
})

test_that("the Partner surgery table names the older release for a stored
           dataset whose two-measure own side lacks the operations pooled
           figure", {
  # NEOIPC-PERMANENT(dataset-format): see the reading in the table chunk.
  # A side missing one column the table path reads would otherwise render
  # with that measure's sparse marks silently dropped; the shape check
  # names it, as the Reference Report's check names every column it reads.
  stored <-
    surgery_engine_fixtures$benchmark$without_reference$surgery_rate_table
  expect_true("pooled_operations_own" %in% names(stored))
  no_pooled_ops <- dplyr::select(
    stored, -dplyr::any_of("pooled_operations_own"))
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup("Partner-Report", "all")
  source(report_path("Partner-Report", "metric-states.R"), local = FALSE)
  assign("benchmark_data", list(surgery_rate_table = no_pooled_ops),
         envir = globalenv())
  setup_definition("Partner-Report", "surgery_table_state")
  tbl <- NULL
  printed <- capture.output(
    tbl <- build_table_chunk("Partner-Report", "tbl-surgical-procedure-rates"))
  expect_null(tbl)
  expect_match(paste(printed, collapse = "\n"),
               paste0("The surgical procedure data were saved by an earlier ",
                      "release in a form this report cannot show."),
               fixed = TRUE)
})

test_that("the Partner surgery table names the older release for a stored
           dataset whose own side holds the operations measure without the
           share measure", {
  # NEOIPC-PERMANENT(dataset-format): see the reading in the table chunk.
  # Such a side records operations, so the no-data sentence would claim the
  # department had none; the reading names the older release instead.
  stored <-
    surgery_engine_fixtures$benchmark$without_reference$surgery_rate_table
  expect_true(all(c("pooled_share_own", "pooled_operations_own") %in%
                    names(stored)))
  operations_only <- dplyr::select(
    stored, -dplyr::any_of(c("pooled_share_own", "ci_lower_share_own",
                             "ci_upper_share_own", "sparse_data_share_own")))
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup("Partner-Report", "all")
  source(report_path("Partner-Report", "metric-states.R"), local = FALSE)
  assign("benchmark_data", list(surgery_rate_table = operations_only),
         envir = globalenv())
  setup_definition("Partner-Report", "surgery_table_state")
  tbl <- NULL
  printed <- capture.output(
    tbl <- build_table_chunk("Partner-Report", "tbl-surgical-procedure-rates"))
  expect_null(tbl)
  expect_match(paste(printed, collapse = "\n"),
               paste0("The surgical procedure data were saved by an earlier ",
                      "release in a form this report cannot show."),
               fixed = TRUE)
})

test_that("localize_procedure_groups names the groups the shared block holds
           and leaves a code it has not caught up with standing", {
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup("Partner-Report", "all")
  expect_equal(
    unname(localize_procedure_groups(
      c("overall", "abdominal_surgery", "joined", "retina_procedures"), sR)),
    c("Overall", sR$procedure_groups$abdominal_surgery, "Other procedures",
      "retina_procedures"))
})

test_that("join_group_names joins the names with the string layer's own
           conjunction and list pattern, not English ones", {
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup("Partner-Report", "all")
  setup_definition("Partner-Report", "join_group_names")
  names_three <- c("Allogeneic transplant", "Cardiac surgery", "Neurosurgery")

  # English: the shared conjunction for two names, the serial comma of a
  # longer list.
  expect_identical(join_group_names(names_three[1:2], sR),
                   "Allogeneic transplant and Cardiac surgery")
  expect_identical(join_group_names(names_three, sR),
                   "Allogeneic transplant, Cardiac surgery, and Neurosurgery")
  expect_identical(join_group_names("Neurosurgery", sR), "Neurosurgery")

  # A translated layer decides both the conjunction and the pattern a list of
  # three or more follows; the join carries neither English "and" nor
  # English-only list punctuation through it.
  sR_de <- modifyList(sR, list(headerList = modifyList(
    sR$headerList,
    list(and = " und ", listJoin = "{rest} sowie {last}"))))
  expect_identical(join_group_names(names_three[1:2], sR_de),
                   "Allogeneic transplant und Cardiac surgery")
  expect_identical(join_group_names(names_three, sR_de),
                   "Allogeneic transplant, Cardiac surgery sowie Neurosurgery")

  # The separator among the names before the last is a string of its own: a
  # layer that lists with the ideographic comma prints it between them and
  # no English comma.
  sR_zh <- modifyList(sR, list(headerList = modifyList(
    sR$headerList,
    list(listJoin = "{rest}及{last}", listSeparator = "、"))))
  expect_identical(join_group_names(names_three, sR_zh),
                   "Allogeneic transplant、Cardiac surgery及Neurosurgery")
})

test_that("the share outlier notes join their groups with the string layer's
           conjunction", {
  # The share scenario's department departs from the reference on the share
  # alone: above the range in abdominal wall surgery and hernia repair, a pair
  # joined by the conjunction resource, and below it in three groups, a list
  # the English layer's serial-comma pattern joins. No group shows the
  # reference's operations quartiles in this scenario, so no operations note
  # can stand.
  case <- render_partner_case(
    "all",
    surgery_engine_fixtures$benchmark$with_share_outliers$surgery_rate_table)
  expect_identical(case$check, TRUE)
  expect_length(case$outlier_texts, 2L)
  expect_match(case$outlier_texts[1], paste0(
    "The share of patients operated on is above the reference range in ",
    "Abdominal wall surgery and Inguinal and umbilical hernia repair. ",
    "This may reflect a higher-acuity case mix or a surgical referral ",
    "centre profile."), fixed = TRUE)
  expect_match(case$outlier_texts[2], paste0(
    "The share of patients operated on is below the reference range in ",
    "Cardiac and great-vessel surgery, Head, neck, and upper airway ",
    "surgery, and Skin, soft tissue, perineal, and urogenital surgery. ",
    "This may reflect patients transferred elsewhere for surgery."),
    fixed = TRUE)
  expect_false(any(grepl("Operations per patient", case$outlier_texts,
                         fixed = TRUE)))
})

test_that("a group without reference quartiles is set against the pooled figure
           of its measure", {
  # Both measures stand above the interval of the reference's pooled figure in
  # abdominal wall surgery, and in neurosurgery with an interval of their own
  # that reaches below it, and far below the pooled figure in hernia repair.
  # There is no quartile to compare with. No other group has a figure. The
  # figures of operations are half those of the share, so that a sentence with
  # the other measure's figure or limit shows.
  table <- surgery_engine_fixtures$benchmark$with_share_outliers$surgery_rate_table
  row <- function(group) which(table$pro_cat == group)
  for (measure in c("share", "operations")) {
    scale <- c(share = 1, operations = 0.5)[[measure]]
    set <- function(rows, column, side, value) {
      name <- paste(column, measure, side, sep = "_")
      table[[name]][rows] <<- value
    }
    set(TRUE, "pooled", "own", NA_real_)
    for (quartile in c("q1", "q2", "q3")) set(TRUE, quartile, "ref", NA_real_)
    for (flag in c("no_interval", "df_low", "sparse_data")) set(TRUE, flag, "ref", FALSE)
    set(TRUE, "pooled", "ref", 5 * scale)
    set(TRUE, "ci_lower", "ref", 4 * scale)
    set(TRUE, "ci_upper", "ref", 6 * scale)
    above <- row("abdominal_wall_surgery")
    set(above, "pooled", "own", 60 * scale)
    set(above, "ci_lower", "own", 40 * scale)
    set(above, "ci_upper", "own", 80 * scale)
    slightly <- row("neurosurgery")
    set(slightly, "pooled", "own", 6.4 * scale)
    set(slightly, "ci_lower", "own", 1 * scale)
    set(slightly, "ci_upper", "own", 20 * scale)
    below <- row("inguinal_umbilical_hernia_repair")
    set(below, "pooled", "own", 0.4 * scale)
    set(below, "ci_lower", "own", 0.1 * scale)
    set(below, "ci_upper", "own", 1 * scale)
  }
  expect_identical(render_partner_case("all", table)$outlier_texts, c(
    paste("The share of patients operated on is above the confidence interval of",
          "the pooled share of the reference population in Neurosurgery (6.4%,",
          "upper limit 6.0%) and Abdominal wall surgery (60.0%, upper limit",
          "6.0%), where the reference gives no quartiles. This may reflect a",
          "higher-acuity case mix or a surgical referral centre profile."),
    paste("The share of patients operated on is below a tenth of the pooled share",
          "of the reference population in Inguinal and umbilical hernia repair,",
          "where the reference gives no quartiles. This may reflect patients",
          "transferred elsewhere for surgery."),
    paste("Operations per patient operated on are above the confidence interval",
          "of the pooled number of the reference population in Neurosurgery (3.2,",
          "upper limit 3.0) and Abdominal wall surgery (30.0, upper limit 3.0),",
          "where the reference gives no quartiles. This may reflect complex cases",
          "or staged and repeated procedures."),
    paste("Operations per patient operated on are below a tenth of the pooled",
          "number of the reference population in Inguinal and umbilical hernia",
          "repair, where the reference gives no quartiles. This may reflect fewer",
          "staged or repeated procedures.")))
  # A pooled figure that the engine flags carries no verdict.
  table$df_low_share_ref[] <- TRUE
  table$no_interval_operations_ref[] <- TRUE
  expect_length(render_partner_case("all", table)$outlier_texts, 0L)
})

test_that("the operations outlier notes carry their own departing groups and
           the overall row never joins one", {
  # The operations scenario's department departs on both measures: every one
  # of its four procedure groups with patients sits below the reference's
  # share range — a four-name list — while its operations stand above it in
  # abdominal wall surgery and hernia repair and below it in cardiac and
  # head-and-neck surgery. The department's overall share is below the
  # reference range too, but the overall row is no procedure group, so the
  # notes name four groups without it.
  case <- render_partner_case(
    "all",
    surgery_engine_fixtures$benchmark$with_operations_outliers$surgery_rate_table)
  expect_length(case$outlier_texts, 3L)
  expect_match(case$outlier_texts[1], paste0(
    "The share of patients operated on is below the reference range in ",
    "Cardiac and great-vessel surgery, Abdominal wall surgery, Inguinal and ",
    "umbilical hernia repair, and Head, neck, and upper airway surgery. ",
    "This may reflect patients transferred elsewhere for surgery."),
    fixed = TRUE)
  expect_match(case$outlier_texts[2], paste0(
    "Operations per patient operated on are above the reference range in ",
    "Abdominal wall surgery and Inguinal and umbilical hernia repair. ",
    "This may reflect complex cases or staged and repeated procedures."),
    fixed = TRUE)
  expect_match(case$outlier_texts[3], paste0(
    "Operations per patient operated on are below the reference range in ",
    "Cardiac and great-vessel surgery and Head, neck, and upper airway ",
    "surgery. This may reflect fewer staged or repeated procedures."),
    fixed = TRUE)
  expect_false(any(grepl("Overall", case$outlier_texts, fixed = TRUE)))

  # This scenario has quartiles of the reference's operations, and the table
  # its columns for them. The cardiac row pins three distinct quartile points
  # with their intervals — an exchange of the quartile columns breaks one of
  # the three — and the abdominal wall row, uniform across the reference
  # departments, stands 3.0 on all three. An open lower limit prints as the 1
  # operation that every patient operated on had.
  tbl <- case$tbl
  expect_equal(shown_labels(tbl),
               rep(c(header_en$count_no, header_en$rate, header_en$pooled,
                     header_en$q1, header_en$q2, header_en$q3), 2L))
  quartiles <- function(tbl, row) {
    vapply(header_en[c("q1", "q2", "q3")], function(header) {
      body_cells(tbl, header, nth = 2L)[[row]]
    }, character(1), USE.NAMES = FALSE)
  }
  expect_equal(quartiles(tbl, 3L),
               c("2.4 (1.0–2.8)", "3.0 (2.4–3.6)", "3.6 (3.2–open)"))
  expect_equal(quartiles(tbl, 6L),
               c("3.0 (1.0–3.0)", "3.0 (3.0–3.0)", "3.0 (3.0–open)"))
  expect_equal(sum(declared_widths(tbl)), 100, tolerance = 1e-6)

  # The setting that prints no interval of the quartiles keeps their columns.
  tbl <- render_partner_case(
    "rate",
    surgery_engine_fixtures$benchmark$with_operations_outliers$surgery_rate_table)$tbl
  expect_equal(quartiles(tbl, 3L), c("2.4", "3.0", "3.6"))
  expect_equal(sum(declared_widths(tbl)), 100, tolerance = 1e-6)
})

test_that("the Partner surgery table points a group that the reference gives
           together with others to the row that has them", {
  joined <- surgery_engine_fixtures$benchmark$with_joined_groups
  case <- render_partner_case("all", joined$surgery_rate_table)
  tbl <- case$tbl
  rows <- as.character(tbl$`_data`$pro_cat)
  cardiac <- match("Cardiac and great-vessel surgery", rows)
  head_neck <- match("Head, neck, and upper airway surgery", rows)
  other <- match("Other procedures", rows)
  expect_identical(other, 10L)

  # The department's own figures stand in every group's row, and the
  # reference's in the row of the groups together.
  expect_equal(unname(body_cells(tbl, header_en$count_no)[c(cardiac, head_neck, other)]),
               c("1", "0", "—"))
  expect_equal(unname(body_cells(tbl, header_en$pooled)[c(cardiac, head_neck)]),
               c("—", "—"))
  expect_match(unname(body_cells(tbl, header_en$pooled)[other]), "^8\\.3")
  note <- "The reference gives this group within “Other procedures”."
  for (column in c("pooled_ref", "pooled_ref_operations")) {
    notes <- cell_footnotes(tbl, column)
    expect_setequal(names(notes)[notes == note], c(cardiac, head_neck))
  }
  expect_identical(unname(stub_footnotes(tbl)), paste(
    "Other procedures: Cardiac and great-vessel surgery; Head, neck, and",
    "upper airway surgery. Your department's figures stand in the rows of these",
    "groups."))
  # Neither a 0 of the department nor its procedure is judged against a
  # reference that is not there.
  expect_no_match(paste(case$outlier_texts, collapse = " "),
                  "Cardiac|Head, neck|Other")

  # Without a reference, no row of it stands.
  own <- surgery_engine_fixtures$benchmark$without_reference$surgery_rate_table
  alone <- render_partner_case("all", own)$tbl
  expect_length(alone$`_data`$pro_cat, 9L)
  expect_length(stub_footnotes(alone), 0L)
})

test_that("the Partner surgery table says of a reference with fewer than 3
           operating departments that it withholds its rows", {
  tbl <- render_case("Partner-Report", "all", "benchmark_data",
                     surgery_engine_fixtures$benchmark$with_few_operate,
                     label = "tbl-surgical-procedure-rates")
  expect_equal(unname(body_cells(tbl, header_en$count_no)[1:2]), c("2", "2"))
  expect_equal(unique(unname(body_cells(tbl, header_en$pooled))), "—")
  notes <- cell_footnotes(tbl, "pooled_ref")
  expect_identical(unique(unname(notes)),
                   "The reference dataset withholds this row.")
  expect_length(notes, 9L)
})
