# Pins what the Partner Report's tables say about a reference dataset that
# withholds a whole printed row and about one that lacks the table: a footnote
# on the row's blanked reference figures, and a note under a table printed
# without a reference block. The withheld index answers which of the two it is;
# blanked reference figures answer neither on their own.
#
#   Rscript reports/tests/run-report-tests.R

if (!requireNamespace("gt", quietly = TRUE)) {
  rlang::abort(
    "gt is required to build the Partner rate tables these tests read",
    class = "neoipc_test_package_missing")
}

if (!requireNamespace("neoipcr", quietly = TRUE)) {
  rlang::abort(
    paste0("neoipcr is required to mark the withheld fixtures; the setup ",
           "action .github/actions/setup-r installs the commit named in ",
           "reports/tests/fixtures/neoipcr-commit"),
    class = "neoipc_test_package_missing")
}

# The render harness and the table readers, `cell_footnotes()` among them,
# are `helper-report-render.R`; the engine-marked datasets are built by
# `helper-withheld-fixtures.R`.

# The printed figures carry their own notes — a sparse figure names its
# scarcity, a merged interval whose uncertainty cannot be estimated says so —
# beside the withheld note, so the withheld note is not the column's only
# note nor its first. The reading takes the note by its text: it stands on
# the column exactly once, and on the row the case withheld.
expect_noted_at <- function(fn, note, row, info = NULL) {
  expect_equal(sum(fn == note), 1L, info = info)
  expect_equal(names(fn)[fn == note], as.character(row), info = info)
}

test_that("the withheld-row reading marks exactly the rows withheld as whole
           rows", {
  secbsi_slot <- withheld_reference_slot(withheld_base(),
                                         "secondary_bsi_rate_table")
  row_mark <- withheld_dataset_with_marks(
    list(secondary_bsi_rate_table = secbsi_slot),
    list(list(table = "secondary_bsi_rate_table",
              keys = c(event_type_key = "hap"))))$withheld
  keys <- list(event_type_key = c("nec", "hap", "ssi"))
  expect_equal(withheld_reference_rows(row_mark, "secondary_bsi_rate_table",
                                       keys),
               c(FALSE, TRUE, FALSE))

  # A whole-table mark answers every printed row.
  table_mark <- withheld_dataset_with_marks(
    list(secondary_bsi_rate_table = secbsi_slot),
    list(list(table = "secondary_bsi_rate_table")))$withheld
  expect_equal(withheld_reference_rows(table_mark, "secondary_bsi_rate_table",
                                       keys),
               rep(TRUE, 3L))

  # A part withholds no row: the table still prints the row, only without
  # that one figure.
  part_mark <- withheld_dataset_with_marks(
    list(secondary_bsi_rate_table = secbsi_slot),
    list(list(table = "secondary_bsi_rate_table", part = "pooled",
              keys = c(event_type_key = "hap"))))$withheld
  expect_equal(withheld_reference_rows(part_mark, "secondary_bsi_rate_table",
                                       keys),
               rep(FALSE, 3L))

  # The reference's entry of the named benchmark index is read by its name,
  # and an index holding nothing answers as nothing withheld.
  expect_equal(withheld_reference_rows(list(ref = row_mark),
                                       "secondary_bsi_rate_table", keys,
                                       dataset_name = "ref"),
               c(FALSE, TRUE, FALSE))
  expect_equal(withheld_reference_rows(list(), "secondary_bsi_rate_table",
                                       keys),
               rep(FALSE, 3L))

  # An unrecorded category is a real row key, named apart from a key whose
  # value is the string "NA" (`.withheld_keys()` in neoipcr's
  # R/calc-api.R). The rule-table form stands here because the
  # engine's grid holds no row keyed by a missing value: this coordinate is
  # a matcher case, vouched by `test-withheld-engine-oracle.R`, not a cell
  # withheld from a dataset.
  na_mark <- withheld_mark_cells(withheld_mark_cells_empty_index(),
                                 "secondary_bsi_rate_table",
                                 keys = c(event_type_key = NA_character_))
  expect_equal(withheld_reference_rows(
    na_mark, "secondary_bsi_rate_table",
    list(event_type_key = c("nec", NA, "NA"))),
    c(FALSE, TRUE, FALSE))

  # A key column of a different length is the caller's bug, not a short
  # answer: it would leave later key columns unread.
  expect_error(withheld_reference_rows(
    table_mark, "secondary_bsi_rate_table",
    list(event_type_key = c("nec", "hap"),
         measure = "count")),
    class = "neoipc_withheld_ragged_keys")
  # The measure reading tells the caller's ragged key columns apart the same
  # way, so a reverted refusal there too turns this red.
  expect_error(withheld_reference_measure(
    table_mark, "secondary_bsi_rate_table", "count",
    list(event_type_key = c("nec", "hap"),
         measure = "count")),
    class = "neoipc_withheld_ragged_keys")
})

test_that("the Partner secondary-BSI table footnotes the reference cells of a
           withheld row, its follow-up share included", {
  base <- withheld_base()
  # The reference slot of the merged table is marked through the engine, and
  # its blanked figures are written back: a whole-row mark blanks every
  # non-key column of the row (`.withheld_blankable_columns()` in neoipcr's
  # R/calc-api.R), so every reference figure
  # of the row stands blank in the join as the engine left it.
  ds <- withheld_dataset_with_marks(
    list(secondary_bsi_rate_table = withheld_reference_slot(
      base, "secondary_bsi_rate_table")),
    list(list(table = "secondary_bsi_rate_table",
              keys = c(event_type_key = "hap"))))
  withheld_table <- withheld_reference_join(
    ds, "secondary_bsi_rate_table")
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    secondary_bsi_rate_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-secondary-bsi-rates")

  note <- "The reference dataset withholds this row."
  marked <- c(header_en$pooled, header_en$q1, header_en$q2, header_en$q3,
              "followup_pooled_ref")
  for (column in marked) {
    fn <- cell_footnotes(tbl, column)
    expect_noted_at(fn, note, 2L, info = column)
  }

  # Nothing else about the table changed: the department's own columns carry
  # no such note, and the reference block stands, so nothing says the
  # reference lacks it.
  own_notes <- cell_footnotes(tbl, header_en$count)
  expect_equal(length(grep("withholds this row", own_notes, fixed = TRUE)),
               0L)
  expect_equal(length(unlist(tbl$`_source_notes`)), 0L)
})

test_that("the Partner secondary-BSI table prints without a reference block
           and names that the reference dataset lacks the table", {
  own_only <- withheld_reference_lacking(withheld_base(),
                                         "secondary_bsi_rate_table")
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    secondary_bsi_rate_table = own_only,
    dataset_names = c("own", "ref"),
    metadata = withheld_base()$benchmark$metadata),
    label = "tbl-secondary-bsi-rates")

  notes <- paste(unlist(tbl$`_source_notes`), collapse = "\n")
  # The stored base's reference records no range, so the note names the
  # absence alone; the edition's reason would be a claim of its own.
  expect_match(notes, "does not carry this table", fixed = TRUE)
  expect_equal(length(grep("carries only the tables", notes, fixed = TRUE)), 0L)
  # The note renders, not only stands stored. The department-only table also
  # carries its rate-formula footnote, which gt's as_raw_html refuses to render
  # without katex, the package reports' machines do not carry. That formula row
  # is held out of this HTML assertion; every other footnote stays.
  formula_footnote <- grepl("\\frac", as.character(tbl$`_footnotes`$footnotes),
                           fixed = TRUE)
  expect_true(any(formula_footnote))
  html_tbl <- tbl
  html_tbl$`_footnotes` <- tbl$`_footnotes`[!formula_footnote, ]
  expect_match(gt::as_raw_html(html_tbl), "does not carry this table", fixed = TRUE)
})

test_that("a table standing without the reference block goes unexplained when
           the render holds no reference dataset", {
  own_only <- withheld_reference_lacking(withheld_base(),
                                         "secondary_bsi_rate_table")
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    secondary_bsi_rate_table = own_only,
    dataset_names = "own"),
    label = "tbl-secondary-bsi-rates")

  expect_equal(length(unlist(tbl$`_source_notes`)), 0L)
})

# The four tables that join the reference block the same way: slot, table
# chunk, the key column the engine names, the row the case withholds and
# where it stands in the data. The incidence table gathers its rows under the
# infection groups and anchors its severe-infection stub footnote on the `si`
# row; the risk table orders four row groups and anchors stub footnotes on
# its AWaRe and kangaroo-care rows, with the withheld row the Access row —
# whose data position the group order moves apart from the display position,
# pinning that the row mask follows the data. The marks name the engine's own
# grid rows, and `at` is the withheld row's position in the grid the marked
# benchmark hands the chunk; `get_ref_surgery_rate_table()` in neoipcr's
# R/calc-tables.R names each measure of the surgery slot with its family token
# last (`pooled_share`, `q1_share`, `q1_ci_lower_share`), so the slot's
# keyless parts carry that token. The columns each case reads its
# note on are the ones the chunk builds the reference block from: where the
# department's own block shares the leaf headers, as the surgery table's
# does, the reference columns answer by the names the chunk leaves them.
rate_table_cases <- list(
  list(label = "tbl-incidence-density-rates",
       slot = "incidence_density_rate_table", key = "inf",
       mark = "nec", at = 7L,
       note_columns = c(header_en$pooled, header_en$q1, header_en$q2,
                        header_en$q3),
       own_count_column = header_en$count),
  list(label = "tbl-device-associated-incidence-density-rates",
       slot = "dev_ass_incidence_density_rate_table", key = "dev",
       mark = "vs", at = 3L,
       note_columns = c(header_en$pooled, header_en$q1, header_en$q2,
                        header_en$q3),
       own_count_column = header_en$count),
  list(label = "tbl-surgical-procedure-rates", slot = "surgery_rate_table",
       key = "pro_cat", mark = "abdominal_surgery", at = 5L,
       keyless_parts = c("pooled_share", "ci_lower_share", "ci_upper_share"),
       # The base has no quartile of the operations, so the table leaves their
       # columns out.
       note_columns = c("pooled_ref", "q1", "q2", "q3",
                        "pooled_ref_operations"),
       own_count_column = "count_share"),
  list(label = "tbl-risk-density-rates", slot = "usage_density_rate_table",
       key = "factor", mark = "a", at = 7L,
       note_columns = c(header_en$pooled, header_en$q1, header_en$q2,
                        header_en$q3),
       own_count_column = header_en$count))

test_that("the Partner rate tables footnote the reference cells of a withheld
           row over the pooled column and the quartiles", {
  for (case in rate_table_cases) {
    merged <- withheld_base()
    ds <- withheld_dataset_with_marks(
      stats::setNames(
        list(withheld_reference_slot(merged, case$slot)), case$slot),
      list(list(table = case$slot,
                keys = stats::setNames(case$mark, case$key))))
    withheld_row <- withheld_reference_join(ds, case$slot)
    benchmark <- c(
      stats::setNames(list(withheld_row), case$slot),
      list(
        dataset_names = c("own", "ref"),
        withheld = list(ref = ds$withheld)))
    tbl <- render_case("Partner-Report", "none", "benchmark_data", benchmark,
                       label = case$label)

    note <- "The reference dataset withholds this row."
    for (column in case$note_columns) {
      fn <- cell_footnotes(tbl, column)
      expect_noted_at(fn, note, case$at,
                      info = paste(case$slot, column))
    }
    own_notes <- cell_footnotes(tbl, case$own_count_column)
    expect_equal(length(grep("withholds this row", own_notes, fixed = TRUE)),
                 0L, info = case$slot)
  }
})

test_that("the Partner rate tables printed without a reference block name the
           reference dataset as lacking the table, and go unexplained without
           a reference dataset", {
  for (case in rate_table_cases) {
    own_only <- withheld_reference_lacking(withheld_base(), case$slot)
    benchmark <- c(
      stats::setNames(list(own_only), case$slot),
      list(dataset_names = c("own", "ref"),
           metadata = withheld_base()$benchmark$metadata))
    tbl <- render_case("Partner-Report", "none", "benchmark_data", benchmark,
                       label = case$label)
    notes <- paste(unlist(tbl$`_source_notes`), collapse = "\n")
    expect_match(notes, "does not carry this table", fixed = TRUE,
                 info = case$slot)
    expect_equal(length(grep("carries only the tables", notes, fixed = TRUE)),
                 0L, info = case$slot)

    benchmark$dataset_names <- "own"
    tbl <- render_case("Partner-Report", "none", "benchmark_data", benchmark,
                       label = case$label)
    expect_equal(length(unlist(tbl$`_source_notes`)), 0L, info = case$slot)
  }
})

# The four tables whose reference block stands apart: the resistance-test
# table arranges its rows under the render, the antibiotic table carries a
# stub of its own, the detection table adds the Tested share, and the patients
# exposed table joins two measures into one row. Each case marks one whole
# row of the reference dataset; the case that pins a withheld row the
# arrangement moves is the cell note of `test-withheld-cell-notes.R`, on a
# dataset shaped from before the engine's fixed grid. The marks name the
# engine's own grid rows of each table, and the expected
# positions are those rows' positions in the marked benchmark.

test_that("the Partner resistance-test table footnotes the withheld row,
           over the pooled column and the quartiles", {
  note <- "The reference dataset withholds this row."
  # The MRSA row stands sixth in the stored data and sixth once the chunk
  # arranges by its composite stub key; the mask must follow the
  # arrangement.
  base <- withheld_base()
  ds <- withheld_dataset_with_marks(
    list(resistance_test_rate_table = withheld_reference_slot(
      base, "resistance_test_rate_table")),
    list(list(table = "resistance_test_rate_table",
              keys = c(cond = "routine", abr = "mrsa"))))
  withheld_table <- withheld_reference_join(
    ds, "resistance_test_rate_table")
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    resistance_test_rate_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-resistance-test-rate")

  for (column in c(header_en$pooled, header_en$q1, header_en$q2,
                   header_en$q3)) {
    fn <- cell_footnotes(tbl, column)
    expect_noted_at(fn, note, 6L, info = column)
  }
  own_notes <- cell_footnotes(tbl, header_en$count)
  expect_equal(length(grep("withholds this row", own_notes, fixed = TRUE)),
               0L)
})

test_that("the Partner antibiotic-utilization table footnotes the withheld
           row and keeps the AWaRe badge first among the printed columns", {
  note <- "The reference dataset withholds this row."
  base <- withheld_base()
  ds <- withheld_dataset_with_marks(
    list(antibiotic_utilization_table = withheld_reference_slot(
      base, "antibiotic_utilization_table")),
    list(list(table = "antibiotic_utilization_table",
              keys = c(row_id = "J01CF04", atc5_group = "J01CF"))))
  withheld_table <- withheld_reference_join(
    ds, "antibiotic_utilization_table")
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    antibiotic_utilization_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-antibiotic-utilization")

  for (column in c(header_en$pooled, header_en$q1, header_en$q2,
                   header_en$q3)) {
    fn <- cell_footnotes(tbl, column)
    expect_equal(names(fn), "2", info = column)
    expect_equal(unname(fn[[1]]), note, info = column)
  }
  own_notes <- cell_footnotes(tbl, header_en$count)
  expect_equal(length(grep("withholds this row", own_notes, fixed = TRUE)),
               0L)
  # The share set prints beside the rate's, so the row note stands on its
  # columns too, read by those columns' internal names.
  share_note <- "Its uncertainty cannot be estimated from the data."
  for (share_column in c("share_pooled", "share_q1", "share_q2",
                         "share_q3")) {
    share_fn <- cell_footnotes(tbl, share_column)
    expect_equal(names(share_fn)[share_fn == note], "2",
                 info = share_column)
    if (share_column == "share_pooled") {
      # The four rows the mark leaves standing keep their stored share
      # figure and its stored no-interval flag, so the share's own note
      # stands beside each; the withheld row carries the row note alone.
      expect_equal(names(share_fn)[share_fn == share_note],
                   c("1", "3", "4", "5"), info = share_column)
      expect_equal(length(share_fn), 5L, info = share_column)
    } else {
      expect_equal(length(share_fn), 1L, info = share_column)
    }
  }
  # The badge stands directly after the stub: its column is the first
  # printed column of the table.
  bh <- tbl$`_boxhead`
  printed <- as.character(unlist(bh$var[
    !bh$type %in% c("hidden", "row_group", "stub")]))
  expect_equal(printed[1], "aware")
})

test_that("the Partner detection table footnotes the withheld row over the
           quartiles and the reference's Tested share", {
  note <- "The reference dataset withholds this row."
  base <- withheld_base()
  slot_name <- "infectious_agent_detection_rate_per_inf_type_table"
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(withheld_reference_slot(base, slot_name)), slot_name),
    list(list(table = slot_name, keys = c(inf = "hap"))))
  withheld_table <- withheld_reference_join(ds, slot_name)
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    infectious_agent_detection_rate_per_inf_type_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-infectious-agent-detection-rate")

  for (column in c(header_en$pooled, header_en$q1, header_en$q2,
                   header_en$q3)) {
    fn <- cell_footnotes(tbl, column)
    expect_noted_at(fn, note, 2L, info = column)
  }
  # The reference's Tested share carries the note too; the footnote reader
  # reads the stored column name, which is the joined name the chunk only
  # relabels for display. The department's own share carries none.
  tested <- cell_footnotes(tbl, "tested_pooled_ref")
  expect_noted_at(tested, note, 2L)
  own_tested <- cell_footnotes(tbl, header_en$tested)
  expect_equal(length(grep("withholds this row", own_tested, fixed = TRUE)),
               0L)
  own_notes <- cell_footnotes(tbl, header_en$count)
  expect_equal(length(grep("withholds this row", own_notes, fixed = TRUE)),
               0L)
})

# The blood-culture explanation belongs to the primary sepsis row alone:
# the engine computes the share of tested infections for the types other
# than the primary sepsis and holds the `"bsi"` row's share and all its
# columns save `total` as `NA`
# (`get_infectious_agent_detection_rate_per_inf_type_table()` in neoipcr's
# R/calc-tables.R). A reference Tested figure the dataset never held is no
# structural gap: its row prints unnoted, and removing the restriction of
# the note to the `"bsi"` row turns this case red on the `vai` row.
test_that("the Partner detection table's blood-culture note stands on the
           BSI row alone, beside a withheld Tested share of another row and
           a reference row that never held one", {
  slot <- "infectious_agent_detection_rate_per_inf_type_table"
  base <- data.frame(
    inf = c("bsi", "si", "vai"),
    n_own = c(20L, 30L, 40L), total_own = c(40L, 60L, 80L),
    tested_own = c(NA_integer_, 55L, 75L),
    pooled_own = c(50, 60, 70),
    ci_lower_own = c(40, 50, 60), ci_upper_own = c(60, 70, 80),
    tested_pooled_own = c(NA_real_, 85, 90),
    tested_ci_lower_own = c(NA_real_, 80, 85),
    tested_ci_upper_own = c(NA_real_, 90, 95),
    n_ref = c(40L, 60L, 80L), total_ref = c(70L, 90L, 110L),
    tested_ref = c(NA_integer_, 85L, NA_integer_),
    pooled_ref = c(55, 65, 75),
    ci_lower_ref = c(45, 55, 65), ci_upper_ref = c(65, 75, 85),
    tested_pooled_ref = c(NA_real_, NA_real_, NA_real_),
    tested_ci_lower_ref = c(NA_real_, 84, NA_real_),
    tested_ci_upper_ref = c(NA_real_, 92, NA_real_),
    q1_ref = c(30, 40, 50), q2_ref = c(55, 65, 75), q3_ref = c(80, 90, 100),
    stringsAsFactors = FALSE)
  # The grid home of this case is the rule table, not a marked dataset: a
  # mark can only name rows the joined table holds, and the grid of this
  # slot carries exactly the three rows of neoipcr's fixed
  # `testing_infection_types` vector in its R/calc-rates.R, from which the
  # table builder takes the row keys. The case marks
  # the `si` row and needs the `vai` row beside it, so it is built here with
  # the index in the shape neoipcr's own `withheld_mark()` records.
  mark_index <- withheld_mark_cells(withheld_mark_cells_empty_index(), slot,
                                    part = "tested_pooled",
                                    keys = c(inf = "si"))
  expect_true(is.na(base$tested_pooled_ref[2]))
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    infectious_agent_detection_rate_per_inf_type_table = base,
    dataset_names = c("own", "ref"),
    withheld = list(ref = mark_index)),
    label = "tbl-infectious-agent-detection-rate")

  bsi_note <- paste("The form currently does not record whether a blood culture",
                    "was taken, so the share takes every episode, clinical sepsis",
                    "included, and the row has no share tested.")
  withheld_note <- "The reference dataset withholds this figure."
  fn <- cell_footnotes(tbl, "tested_pooled_ref")
  # The BSI row carries the explanation, and it is the only cell of the
  # reference's Tested column that does: the withheld share of the `si` row
  # carries its own note, and the `vai` row, whose reference never held a
  # Tested figure, carries none.
  expect_equal(names(fn[grep(bsi_note, fn, fixed = TRUE)]), "1")
  expect_equal(length(grep(bsi_note, fn, fixed = TRUE)), 1L)
  expect_equal(names(fn[grep(withheld_note, fn, fixed = TRUE)]), "2")
  expect_equal(length(fn[grep(withheld_note, fn, fixed = TRUE)]), 1L)
  expect_equal(length(fn[names(fn) == "3"]), 0L)
  # The rest of the block stands: the reference's Pooled figures print in
  # every row and carry no note.
  pooled <- cell_footnotes(tbl, header_en$pooled)
  expect_equal(length(grep("withholds", pooled, fixed = TRUE)), 0L)
  expect_equal(length(grep(bsi_note, pooled, fixed = TRUE)), 0L)
})

test_that("the Partner patients-exposed table footnotes each measure's
           withheld reference figures on their own block", {
  note <- "The reference dataset withholds this figure."
  # The reference withholds the exposed share of one factor and the mean
  # days of the other: the wide row shows one blanked block each, and each
  # block's note must stand on its own rows. The engine numbers the cells in
  # mark order, as it does when withholding two cells of one dataset.
  base <- withheld_base()
  ds <- withheld_dataset_with_marks(
    list(patients_exposed_table = withheld_reference_slot(
      base, "patients_exposed_table")),
    list(
      list(table = "patients_exposed_table",
           keys = c(factor = "cvc", measure = "patients_exposed")),
      list(table = "patients_exposed_table",
           keys = c(factor = "pvc", measure = "mean_days"))))
  withheld_table <- withheld_reference_join(
    ds, "patients_exposed_table")
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    patients_exposed_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-patients-exposed")

  # The columns keep their joined names under the shared headers. The chunk
  # pivots the measures wide over the factors in the stored order, so the
  # marked factor of each block is the first printed row.
  for (column in c("pooled_exp", "q1_exp", "q2_exp", "q3_exp")) {
    fn <- cell_footnotes(tbl, column)
    expect_noted_at(fn, note, 1L, info = column)
  }
  for (column in c("pooled_days", "q1_days", "q2_days", "q3_days")) {
    fn <- cell_footnotes(tbl, column)
    expect_noted_at(fn, note, 2L, info = column)
  }
  # The department's own figures carry no such note: only the eight
  # blanked reference cells above do.
  all_notes <- tbl$`_footnotes`
  all_notes <- all_notes[all_notes$locname == "data" &
                           grepl(note, all_notes$footnotes, fixed = TRUE), ]
  expect_equal(nrow(all_notes), 8L)
  # The mark names one measure of the printed row, so the other measure of
  # that row stands printed: each wide row loses only the one blanked block,
  # and the note stands on the blanked block's own cells.
  data <- tbl$`_data`
  expect_true(is.na(data$pooled_exp[1]))
  expect_false(is.na(data$pooled_days[1]))
  expect_false(is.na(data$pooled_exp[2]))
  expect_true(is.na(data$pooled_days[2]))
})

# A mark keyed by the factor alone names a coordinate of no measure: the
# engine's coverage rule reaches both measure rows of that factor and blanks
# every non-key column of each (`.withheld_row_matches()` and
# `.withheld_blank_cell()` in neoipcr's R/calc-api.R), so no reference figure of the printed row survives and
# the row-level note stands over both blocks at once. It answers to the
# row reading keyed by the factor alone and to no other reading: remove
# that note and this case stands red.
test_that("the Partner patients-exposed table notes a factor-keyed withheld
           reference row over both measures", {
  slot <- "patients_exposed_table"
  base <- withheld_base()
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(withheld_reference_slot(base, slot)), slot),
    list(list(table = slot, keys = c(factor = "cvc"))))
  withheld_table <- withheld_reference_join(ds, slot)
  # The engine blanked both measure rows of the marked factor and left the
  # other factor's rows.
  expect_true(is.na(withheld_table$pooled_ref[1]))
  expect_true(is.na(withheld_table$q1_ref[2]))
  expect_false(is.na(withheld_table$pooled_ref[3]))
  expect_false(is.na(withheld_table$q1_ref[4]))
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    patients_exposed_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-patients-exposed")

  note <- "The reference dataset withholds this row."
  for (column in c("pooled_exp", "q1_exp", "q2_exp", "q3_exp",
                   "pooled_days", "q1_days", "q2_days", "q3_days")) {
    fn <- cell_footnotes(tbl, column)
    expect_noted_at(fn, note, 1L, info = column)
  }
  # One note per blanked reference cell: eight cells, the unmarked factor's
  # row standing unnoted.
  all_notes <- tbl$`_footnotes`
  all_notes <- all_notes[all_notes$locname == "data" &
                           grepl(note, all_notes$footnotes, fixed = TRUE), ]
  expect_equal(nrow(all_notes), 8L)
})

# The shape the classification engine hands the three infectious-agent
# tables arrives from the benchmark tables the loader joins as the tests run,
# through `helper-withheld-fixtures.R`.

# A whole-row mark blanks every non-key column of its row
# (`.withheld_blankable_columns()` in neoipcr's R/calc-api.R); the
# key columns of these tables carry no `_ref` suffix, so the engine marking
# the withheld row is exactly its reference columns falling to NA. The case
# extracts the reference slot, marks it through `withhold_cells()`, and
# writes the blanked figures back.
test_that("the Partner infectious-agent-per-infection table footnotes the
           reference cells of a withheld row", {
  note <- "The reference dataset withholds this row."
  slot_name <- "infectious_agent_detection_rate_per_agent_table"
  base <- withheld_base()
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(withheld_reference_slot(base, slot_name)), slot_name),
    list(list(table = slot_name,
              keys = c(node_id = "enterobacterales",
                       group = "Enterobacterales"))))
  joined <- withheld_reference_join(ds, slot_name)
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    infectious_agent_detection_rate_per_agent_table = joined,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-agent-per-infection-rate")

  # The table prints the joined rows in their order, which the engine takes
  # from the reference's shares: a row whose share is withheld stands behind
  # its siblings.
  row <- which(joined$node_id == "enterobacterales")
  for (column in c(header_en$pooled, header_en$q1, header_en$q2,
                   header_en$q3)) {
    fn <- cell_footnotes(tbl, column)
    expect_noted_at(fn, note, row, info = column)
  }
  own_notes <- cell_footnotes(tbl, header_en$count)
  expect_equal(length(grep("withholds this row", own_notes, fixed = TRUE)),
               0L)
})

# Where a reference withholds its overall surgical site infection rate, the
# engine takes the resistance tables out of it whole and records each under no
# key (its API-DESIGN.md, §13.10.4). The department's rows then stand beside a
# reference without a figure, and the report says that the reference withholds
# them, since a dash alone reads as a reference in which nothing was found.
test_that("the Partner resistance tables say that a withheld surgical site
           infection rate takes the reference's rows with it", {
  base <- withheld_base()
  ref <- neoipcr::withhold_cells(
    base$ref, "ssi_rate_table",
    keys = c(row_kind = "overall", level = NA, parent_group = NA))
  benchmark <- neoipcr::get_benchmark_data(own = base$own, ref = ref)
  labels <- c(
    abr_infection_rate_table = "tbl-abr-infection-rate",
    infectious_agent_resistance_rate_table = "tbl-organism-resistance-rate",
    resistance_test_rate_table = "tbl-resistance-test-rate")
  for (slot in names(labels)) {
    expect_identical(nrow(ref[[slot]]), 0L, info = slot)
    tbl <- render_case("Partner-Report", "none", "benchmark_data", c(
      benchmark[slot],
      list(dataset_names = c("own", "ref"), withheld = benchmark$withheld)),
      label = labels[[slot]])
    for (column in c(header_en$pooled, header_en$q1, header_en$q2,
                     header_en$q3)) {
      fn <- cell_footnotes(tbl, column)
      noted <- names(fn)[fn == "The reference dataset withholds this row."]
      expect_identical(sort(as.integer(noted)),
                       seq_len(nrow(benchmark[[slot]])),
                       info = paste(slot, column))
    }
  }
})

test_that("the Partner resistance-category infection table footnotes the
           reference cells of a withheld row", {
  note <- "The reference dataset withholds this row."
  base <- withheld_base()
  ds <- withheld_dataset_with_marks(
    list(abr_infection_rate_table = withheld_reference_slot(
      base, "abr_infection_rate_table")),
    list(list(table = "abr_infection_rate_table",
              keys = c(abr = "3gcr", node_id = "enterobacterales",
                       group = "Enterobacterales"))))
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    abr_infection_rate_table = withheld_reference_join(
      ds, "abr_infection_rate_table"),
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-abr-infection-rate")

  for (column in c(header_en$pooled, header_en$q1, header_en$q2,
                   header_en$q3)) {
    fn <- cell_footnotes(tbl, column)
    expect_noted_at(fn, note, 5L, info = column)
  }
  own_notes <- cell_footnotes(tbl, header_en$count)
  expect_equal(length(grep("withholds this row", own_notes, fixed = TRUE)),
               0L)
})

test_that("the Partner infectious-agent resistance table footnotes the
           reference cells of a withheld row", {
  note <- "The reference dataset withholds this row."
  base <- withheld_base()
  ds <- withheld_dataset_with_marks(
    list(infectious_agent_resistance_rate_table = withheld_reference_slot(
      base, "infectious_agent_resistance_rate_table")),
    list(list(table = "infectious_agent_resistance_rate_table",
              keys = c(abr = "3gcr", node_id = "enterobacterales",
                       group = "Enterobacterales"))))
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    infectious_agent_resistance_rate_table = withheld_reference_join(
      ds, "infectious_agent_resistance_rate_table"),
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-organism-resistance-rate")

  for (column in c(header_en$pooled, header_en$q1, header_en$q2,
                   header_en$q3)) {
    fn <- cell_footnotes(tbl, column)
    expect_noted_at(fn, note, 4L, info = column)
  }
  own_notes <- cell_footnotes(tbl, header_en$count)
  expect_equal(length(grep("withholds this row", own_notes, fixed = TRUE)),
               0L)
})

absent_note <- "does not carry this table"
edition_note <- "carries only the tables its report printed"
lacking_cases <- list(
  list(label = "tbl-resistance-test-rate",
       slot = "resistance_test_rate_table"),
  list(label = "tbl-antibiotic-utilization",
       slot = "antibiotic_utilization_table"),
  list(label = "tbl-infectious-agent-detection-rate",
       slot = "infectious_agent_detection_rate_per_inf_type_table"),
  list(label = "tbl-patients-exposed",
       slot = "patients_exposed_table"))

test_that("the four tables printed without a reference block name the
           reference dataset as lacking the table, and go unexplained without
           a reference dataset", {
  for (case in lacking_cases) {
    own_only <- withheld_reference_lacking(withheld_base(), case$slot)
    benchmark <- c(
      stats::setNames(list(own_only), case$slot),
      list(dataset_names = c("own", "ref"),
           metadata = withheld_base()$benchmark$metadata))
    tbl <- render_case("Partner-Report", "none", "benchmark_data", benchmark,
                       label = case$label)
    notes <- paste(unlist(tbl$`_source_notes`), collapse = "\n")
    expect_match(notes, absent_note, fixed = TRUE, info = case$slot)

    benchmark$dataset_names <- "own"
    tbl <- render_case("Partner-Report", "none", "benchmark_data", benchmark,
                       label = case$label)
    notes <- paste(unlist(tbl$`_source_notes`), collapse = "\n")
    expect_equal(length(grep(absent_note, notes, fixed = TRUE)), 0L,
                 info = case$slot)
  }
})

test_that("a reference that records a class or range gives the edition's
           reason; one with no recorded range, and one without dataset
           options at all, name the absence alone", {
  slot <- "patients_exposed_table"
  own_only <- withheld_reference_lacking(withheld_base(), slot)
  base_notes <- function(metadata) {
    benchmark <- c(
      stats::setNames(list(own_only), slot),
      list(dataset_names = c("own", "ref"), metadata = metadata))
    tbl <- render_case("Partner-Report", "none", "benchmark_data", benchmark,
                       label = "tbl-patients-exposed")
    paste(unlist(tbl$`_source_notes`), collapse = "\n")
  }
  # A class bound on the reference's dataset options: the edition's reason.
  edition_metadata <- withheld_base()$benchmark$metadata
  edition_metadata$ref$dataset_options$birth_weight_from <- 500L
  edition_metadata$ref$dataset_options$birth_weight_to <- 999L
  notes <- base_notes(edition_metadata)
  expect_match(notes, edition_note, fixed = TRUE)
  expect_equal(length(grep(absent_note, notes, fixed = TRUE)), 0L)
  # A range bound alone, on the gestational side, does the same.
  ga_metadata <- withheld_base()$benchmark$metadata
  ga_metadata$ref$dataset_options$gestational_age_from <- 28L
  notes <- base_notes(ga_metadata)
  expect_match(notes, edition_note, fixed = TRUE)
  # A whole-range reference, no bound set, names the absence alone.
  notes <- base_notes(withheld_base()$benchmark$metadata)
  expect_match(notes, absent_note, fixed = TRUE)
  expect_equal(length(grep(edition_note, notes, fixed = TRUE)), 0L)
  # A reference without dataset options is told the same way.
  no_opts <- withheld_base()$benchmark$metadata
  no_opts$ref$dataset_options <- NULL
  notes <- base_notes(no_opts)
  expect_match(notes, absent_note, fixed = TRUE)
  expect_equal(length(grep(edition_note, notes, fixed = TRUE)), 0L)
})

# A keyless part mark — no row keys — withholds one measure of the slot in
# every row (`.withheld_blank_cell()` in neoipcr's R/calc-api.R), so
# the printed reference column stands blank as a whole. The note says so at
# the column; the measures the marks do not name keep printing, because a
# benchmark shows every measure no mark names.
column_note <- "The reference dataset withholds this column."

test_that("the whole-measure reading answers keyless marks and whole-table
           marks, and no keyed one", {
  parts <- c("pooled", "ci_lower", "ci_upper")
  base <- withheld_base()
  secbsi_slot <- withheld_reference_slot(base, "secondary_bsi_rate_table")
  usage_slot <- withheld_reference_slot(base, "usage_density_rate_table")
  # A keyless part mark withholds its one measure.
  keyless <- withheld_dataset_with_marks(
    list(secondary_bsi_rate_table = secbsi_slot),
    list(list(table = "secondary_bsi_rate_table",
              part = "pooled")))$withheld
  expect_equal(withheld_reference_columns(keyless, "secondary_bsi_rate_table",
                                          parts),
               c(pooled = TRUE, ci_lower = FALSE, ci_upper = FALSE))
  # A part mark of one row withholds that row's figure, not the column.
  keyed <- withheld_dataset_with_marks(
    list(secondary_bsi_rate_table = secbsi_slot),
    list(list(table = "secondary_bsi_rate_table", part = "pooled",
              keys = c(event_type_key = "hap"))))$withheld
  expect_equal(withheld_reference_columns(keyed, "secondary_bsi_rate_table",
                                          parts),
               c(pooled = FALSE, ci_lower = FALSE, ci_upper = FALSE))
  # A whole-row mark withholds the row's figures, not a measure.
  row_mark <- withheld_dataset_with_marks(
    list(secondary_bsi_rate_table = secbsi_slot),
    list(list(table = "secondary_bsi_rate_table",
              keys = c(event_type_key = "hap"))))$withheld
  expect_equal(withheld_reference_columns(row_mark, "secondary_bsi_rate_table",
                                          parts),
               c(pooled = FALSE, ci_lower = FALSE, ci_upper = FALSE))
  # A whole-table mark withholds every measure.
  whole <- withheld_dataset_with_marks(
    list(secondary_bsi_rate_table = secbsi_slot),
    list(list(table = "secondary_bsi_rate_table")))$withheld
  expect_equal(withheld_reference_columns(whole, "secondary_bsi_rate_table",
                                          parts),
               c(pooled = TRUE, ci_lower = TRUE, ci_upper = TRUE))
  # The named benchmark entry and the empty index read as the row reading
  # does.
  expect_equal(withheld_reference_columns(list(ref = keyless),
                                          "secondary_bsi_rate_table", parts,
                                          dataset_name = "ref"),
               c(pooled = TRUE, ci_lower = FALSE, ci_upper = FALSE))
  expect_equal(withheld_reference_columns(list(), "secondary_bsi_rate_table",
                                          parts),
               c(pooled = FALSE, ci_lower = FALSE, ci_upper = FALSE))
  # A mark over another table's slot answers no part of this one.
  other <- withheld_dataset_with_marks(
    list(usage_density_rate_table = usage_slot),
    list(list(table = "usage_density_rate_table",
              part = "pooled")))$withheld
  expect_equal(withheld_reference_columns(other, "secondary_bsi_rate_table",
                                          parts),
               c(pooled = FALSE, ci_lower = FALSE, ci_upper = FALSE))
  # A restored index row with a missing part names no coordinate and adds
  # no hit, beside a keyless mark or on its own. Such a row cannot come from
   # `withhold_cells()`, which always records a part (empty for a whole cell),
   # so it stands hand-built as the deserialized corruption it models.
  restored <- withheld_mark_cells(withheld_mark_cells_empty_index(),
                                  "secondary_bsi_rate_table",
                                  part = NA_character_)
  expect_equal(withheld_reference_columns(restored, "secondary_bsi_rate_table",
                                          parts),
               c(pooled = FALSE, ci_lower = FALSE, ci_upper = FALSE))
  expect_equal(withheld_reference_columns(withheld_mark_cells(restored,
                                          "secondary_bsi_rate_table",
                                          part = "pooled"),
                                          "secondary_bsi_rate_table", parts),
               c(pooled = TRUE, ci_lower = FALSE, ci_upper = FALSE))
})

test_that("the Partner agent-per-infection table keeps the reference measures
           no withheld mark names when a keyless mark withholds the
           all-types column", {
  slot <- "infectious_agent_detection_rate_per_agent_table"
  base <- withheld_base()
  ref_slot <- withheld_reference_slot(base, slot)
  # The table also carries the department's sepsis/BSI share; the reference
  # dataset holds that measure while this joined table prints none of it,
  # so the SSI marks are set on the slot the dataset keeps.
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(ref_slot), slot),
    lapply(c("pooled", "ci_lower", "ci_upper", "pooled_ssi",
             "ci_lower_ssi", "ci_upper_ssi"),
           function(part) list(table = slot, part = part)))
  withheld_table <- withheld_reference_join(ds, slot)
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    infectious_agent_detection_rate_per_agent_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-agent-per-infection-rate")

  # The reference block stands with its four columns; the department's own
  # sepsis/BSI column prints its share of every row beside them.
  labels <- shown_labels(tbl)
  expect_true(all(c(header_en$pooled, header_en$q1, header_en$q2,
                    header_en$q3) %in% labels))
  bsi_label <- labels[grepl("BSI", labels, fixed = TRUE)]
  expect_equal(length(bsi_label), 1L)
  em_dash <- "\u2014"
  expect_true(all(body_cells(tbl, bsi_label) != em_dash))
  # The withheld Pooled column prints blank in every row, the kept quartiles
  # print their figures, and the note stands at the withheld column's header
  # beside its standing explanation — not at the quartiles.
  expect_true(all(body_cells(tbl, header_en$pooled) == em_dash))
  expect_true(all(body_cells(tbl, header_en$q1) != em_dash))
  fn <- column_footnotes(tbl)
  expect_true(column_note %in% fn[names(fn) == header_en$pooled])
  for (column in c(header_en$q1, header_en$q2, header_en$q3))
    expect_equal(length(grep("withholds this column", fn[names(fn) == column],
                             fixed = TRUE)),
                 0L, info = column)
  # Nothing claims the reference lacks this table: it holds it, withheld.
  notes <- paste(unlist(tbl$`_source_notes`), collapse = "\n")
  expect_equal(length(grep("carries only the tables|does not carry this table",
                           notes)), 0L)
})

test_that("the three infectious-agent tables name the reference dataset as
           lacking their table, and go unexplained without a reference
           dataset", {
  trio_cases <- list(
    list(label = "tbl-agent-per-infection-rate",
         slot = "infectious_agent_detection_rate_per_agent_table"),
    list(label = "tbl-abr-infection-rate", slot = "abr_infection_rate_table"),
    list(label = "tbl-organism-resistance-rate",
         slot = "infectious_agent_resistance_rate_table"))
  for (case in trio_cases) {
    own_only <- withheld_reference_lacking(withheld_base(), case$slot)
    benchmark <- c(
      stats::setNames(list(own_only), case$slot),
      list(dataset_names = c("own", "ref"),
           metadata = withheld_base()$benchmark$metadata))
    tbl <- render_case("Partner-Report", "none", "benchmark_data", benchmark,
                       label = case$label)
    notes <- paste(unlist(tbl$`_source_notes`), collapse = "\n")
    expect_match(notes, absent_note, fixed = TRUE, info = case$slot)

    benchmark$dataset_names <- "own"
    tbl <- render_case("Partner-Report", "none", "benchmark_data", benchmark,
                       label = case$label)
    notes <- paste(unlist(tbl$`_source_notes`), collapse = "\n")
    expect_equal(length(grep(absent_note, notes, fixed = TRUE)), 0L,
                 info = case$slot)
  }
})

test_that("a refused benchmark join keeps the agent-per-infection table
           department-only, with no note of a lacking table", {
  all_na_ref <- withheld_base()$benchmark$
    infectious_agent_detection_rate_per_agent_table |>
    dplyr::mutate(dplyr::across(dplyr::ends_with("_ref"),
                                ~ NA_real_))
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    infectious_agent_detection_rate_per_agent_table = all_na_ref,
    dataset_names = c("own", "ref"),
    not_comparable = data.frame(
      table = "infectious_agent_detection_rate_per_agent_table",
      dataset = "ref", stringsAsFactors = FALSE)),
    label = "tbl-agent-per-infection-rate")
  # The department's rows stand alone: no reference block.
  expect_false(header_en$pooled %in% shown_labels(tbl))
  # And nothing says the reference lacks the table — the join was refused,
  # the not-comparable callout below the table says so.
  notes <- paste(unlist(tbl$`_source_notes`), collapse = "\n")
  expect_equal(length(grep("carries only the tables", notes, fixed = TRUE)),
               0L)
})

test_that("the Partner resistance table keeps its reference block when the
           Tested share of the reference is withheld", {
  slot <- "infectious_agent_resistance_rate_table"
  base <- withheld_base()
  ref_slot <- withheld_reference_slot(base, slot)
  # The Tested counts behind the share: the reference dataset holds them,
  # though this joined table prints no Tested counts column and so carries
  # no `_ref` column for them.
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(ref_slot), slot),
    lapply(c("tested_pooled", "tested_ci_lower", "tested_ci_upper",
             "tested_n", "tested_total"),
           function(part) list(table = slot, part = part)))
  # The join writes the marked slot back: what the marks withhold, the
  # joined table now holds blank.
  rows <- withheld_reference_join(ds, slot)
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    infectious_agent_resistance_rate_table = rows,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-organism-resistance-rate")
  # The printed reference block stands untouched: the reference's Tested
  # share is no column of this table, and no mark names a printed column.
  expect_true(all(c(header_en$pooled, header_en$q1, header_en$q2,
                    header_en$q3) %in% shown_labels(tbl)))
  fn <- column_footnotes(tbl)
  expect_equal(length(grep("withholds this column", fn, fixed = TRUE)), 0L)
})

test_that("the Partner resistance-test table notes a whole withheld
           reference column and keeps the quartiles", {
  slot <- "resistance_test_rate_table"
  base <- withheld_base()
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(withheld_reference_slot(base, slot)), slot),
    lapply(c("pooled", "ci_lower", "ci_upper"),
           function(part) list(table = slot, part = part)))
  withheld_table <- withheld_reference_join(ds, slot)
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    resistance_test_rate_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-resistance-test-rate")
  fn <- column_footnotes(tbl)
  expect_true(column_note %in% fn[names(fn) == header_en$pooled])
  for (column in c(header_en$q1, header_en$q2, header_en$q3))
    expect_equal(length(grep("withholds this column", fn[names(fn) == column],
                             fixed = TRUE)),
                 0L, info = column)
  # A part withholds no row: no row note stands anywhere.
  row_notes <- tbl$`_footnotes`
  expect_equal(length(grep("withholds this row", row_notes$footnotes,
                           fixed = TRUE)), 0L)
})

test_that("the Partner detection table notes its Tested column when the
           reference withholds it wholly", {
  slot <- "infectious_agent_detection_rate_per_inf_type_table"
  base <- withheld_base()
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(withheld_reference_slot(base, slot)), slot),
    lapply(c("tested_pooled", "tested_ci_lower", "tested_ci_upper"),
           function(part) list(table = slot, part = part)))
  withheld_table <- withheld_reference_join(ds, slot)
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    infectious_agent_detection_rate_per_inf_type_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-infectious-agent-detection-rate")
  # The reference's Tested column keeps its engine name under the shared
  # header, so the note stands on that variable.
  fn <- column_footnotes(tbl)
  expect_true(column_note %in% fn[names(fn) == "tested_pooled_ref"])
  expect_equal(length(grep("withholds this column",
                           fn[names(fn) == header_en$pooled],
                           fixed = TRUE)), 0L)
})

test_that("the Partner patients-exposed table notes both Pooled columns when
           the reference withholds the measure of both", {
  # The slot carries one `pooled` column over both measures, so a keyless
  # mark of it blanks both printed shares at once.
  slot <- "patients_exposed_table"
  base <- withheld_base()
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(withheld_reference_slot(base, slot)), slot),
    lapply(c("pooled", "ci_lower", "ci_upper"),
           function(part) list(table = slot, part = part)))
  withheld_table <- withheld_reference_join(ds, slot)
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    patients_exposed_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-patients-exposed")
  fn <- column_footnotes(tbl)
  expect_equal(unique(fn[names(fn) == "pooled_exp"]), column_note)
  expect_equal(unique(fn[names(fn) == "pooled_days"]), column_note)
  for (column in c("q1_exp", "q1_days", "q2_exp", "q2_days",
                   "q3_exp", "q3_days"))
    expect_equal(length(grep("withholds this column", fn[names(fn) == column],
                             fixed = TRUE)),
                 0L, info = column)
})

test_that("the Partner antibiotic-utilization table notes its Pooled column
           when the reference withholds it wholly", {
  slot <- "antibiotic_utilization_table"
  base <- withheld_base()
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(withheld_reference_slot(base, slot)), slot),
    lapply(c("pooled", "ci_lower", "ci_upper"),
           function(part) list(table = slot, part = part)))
  withheld_table <- withheld_reference_join(ds, slot)
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    antibiotic_utilization_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-antibiotic-utilization")
  fn <- column_footnotes(tbl)
  expect_true(column_note %in% fn[names(fn) == header_en$pooled])
  for (column in c(header_en$q1, header_en$q2, header_en$q3))
    expect_equal(length(grep("withholds this column", fn[names(fn) == column],
                             fixed = TRUE)),
                 0L, info = column)
})

test_that("the Partner rate tables note a wholly withheld reference column
           at its header, over the same shapes as the withheld row", {
  for (case in rate_table_cases) {
    base <- withheld_base()
    ds <- withheld_dataset_with_marks(
      stats::setNames(
        list(withheld_reference_slot(base, case$slot)), case$slot),
      lapply(
        if (is.null(case$keyless_parts)) c("pooled", "ci_lower", "ci_upper")
        else case$keyless_parts,
        function(part) list(table = case$slot, part = part)))
    withheld_table <- withheld_reference_join(ds, case$slot)
    benchmark <- c(
      stats::setNames(list(withheld_table), case$slot),
      list(dataset_names = c("own", "ref"),
           withheld = list(ref = ds$withheld)))
    tbl <- render_case("Partner-Report", "none", "benchmark_data", benchmark,
                       label = case$label)
    fn <- column_footnotes(tbl)
    expect_true(column_note %in% fn[names(fn) == case$note_columns[[1]]],
                info = case$slot)
    for (column in case$note_columns[-1])
      expect_equal(length(grep("withholds this column",
                               fn[names(fn) == column], fixed = TRUE)),
                   0L, info = case$slot)
  }
})

test_that("the Partner resistance-category infection table notes its Pooled
           column when the reference withholds it wholly", {
  slot <- "abr_infection_rate_table"
  base <- withheld_base()
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(withheld_reference_slot(base, slot)), slot),
    lapply(c("pooled", "ci_lower", "ci_upper"),
           function(part) list(table = slot, part = part)))
  withheld_table <- withheld_reference_join(ds, slot)
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    abr_infection_rate_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-abr-infection-rate")
  fn <- column_footnotes(tbl)
  expect_true(column_note %in% fn[names(fn) == header_en$pooled])
  for (column in c(header_en$q1, header_en$q2, header_en$q3))
    expect_equal(length(grep("withholds this column", fn[names(fn) == column],
                             fixed = TRUE)),
                 0L, info = column)
})

test_that("the Partner secondary-BSI table notes the follow-up column, and a
           stored shape without it stands unnoted", {
  slot <- "secondary_bsi_rate_table"
  base <- withheld_base()
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(withheld_reference_slot(base, slot)), slot),
    list(list(table = slot, part = "followup_pooled")))
  with_followup <- withheld_reference_join(ds, slot)
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    secondary_bsi_rate_table = with_followup,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-secondary-bsi-rates")
  fn <- column_footnotes(tbl)
  expect_true(column_note %in% fn[names(fn) == "followup_pooled_ref"])
  expect_equal(length(grep("withholds this column",
                           fn[names(fn) == header_en$pooled],
                           fixed = TRUE)), 0L)
  # A stored shape that predates the follow-up share: the same mark stands,
  # its measure is no column of this table, and the table renders unnoted
  # there. Without the follow-up share the chunk's guard falls to the
  # secondary BSI count, this stored benchmark's own rows leave it zero, and
  # the chunk cats the standing sentence in place of the table as visible
  # output, one copy in each format branch, the PDF one and the shared
  # non-PDF one; the test waits for those lines and pins them, so the
  # sentence stands asserted here rather than printed where a whole-suite
  # log reads it as stray table markup.
  without_followup <- base$benchmark$secondary_bsi_rate_table |>
    dplyr::select(-dplyr::starts_with("followup_"))
  printed <- capture.output(
    tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
      secondary_bsi_rate_table = without_followup,
      dataset_names = c("own", "ref"),
      withheld = list(ref = ds$withheld)),
      label = "tbl-secondary-bsi-rates"),
    type = "output")
  expect_identical(sum(grepl("No data.", printed, fixed = TRUE)), 2L)
  expect_identical(sum(grepl('unless-format="pdf"', printed,
                             fixed = TRUE)), 1L)
  expect_identical(sum(grepl('when-format="pdf"', printed,
                             fixed = TRUE)), 1L)
  fn <- column_footnotes(tbl)
  expect_equal(length(grep("withholds this column", fn, fixed = TRUE)), 0L)
})

# A keyless mark of a whole column stands its note at that column's header.
# The follow-up share above answers to the single-part branch of the
# reading; these two cases answer to the groups the header note composes —
# the pooled column with its interval, and a quartile with its interval.
# Neither the row nor the cell reading answers a keyless mark, so removing
# the matching branch of `ref_withheld_labels` turns the case it notes red:
# the Pooled mark the first, the first-quartile mark the second.
test_that("the Partner secondary-BSI table notes a wholly withheld Pooled
           column and a wholly withheld quartile at their headers", {
  slot <- "secondary_bsi_rate_table"
  base <- withheld_base()
  render_secbsi <- function(marks) {
    ref_slot <- withheld_reference_slot(base, slot)
    ds <- withheld_dataset_with_marks(
      stats::setNames(list(ref_slot), slot), marks)
    tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
      secondary_bsi_rate_table = withheld_reference_join(ds, slot),
      dataset_names = c("own", "ref"),
      withheld = list(ref = ds$withheld)),
      label = "tbl-secondary-bsi-rates")
    tbl
  }

  pooled_tbl <- render_secbsi(
    list(list(table = slot, part = "pooled"),
         list(table = slot, part = "ci_lower"),
         list(table = slot, part = "ci_upper")))
  fn <- column_footnotes(pooled_tbl)
  expect_true(column_note %in% fn[names(fn) == header_en$pooled])
  for (column in c(header_en$q1, "followup_pooled_ref"))
    expect_equal(length(grep("withholds this column",
                             fn[names(fn) == column], fixed = TRUE)),
                 0L, info = column)

  quartile_tbl <- render_secbsi(list(list(table = slot, part = "q1")))
  fn <- column_footnotes(quartile_tbl)
  expect_true(column_note %in% fn[names(fn) == header_en$q1])
  expect_equal(length(grep("withholds this column",
                           fn[names(fn) == header_en$pooled],
                           fixed = TRUE)), 0L)
})

# The infectious-agent tables follow the report's row identity: with the
# ontology rows the table names its withheld reading by the ontology slot
# (`ia_slot` in the chunk), so marks stand under that name alone. Hardcoding
# the groups slot name in the chunk's reading turns the first case red on
# the absence of the note, and hardcoding the ontology name turns the
# second red on its presence.
test_that("the Partner infectious-agent tables read the withheld index of
           the slot their rows come from, not of the other identity", {
  groups_slot <- "infectious_agent_detection_rate_per_agent_table"
  ontology_slot <- "infectious_agent_detection_rate_per_agent_ontology_table"
  note <- "The reference dataset withholds this row."
  base <- withheld_base()
  mark_ds <- function(slot, keys) {
    withheld_dataset_with_marks(
      stats::setNames(list(withheld_reference_slot(base, slot)), slot),
      list(list(table = slot, keys = keys)))
  }

  # Ontology rows, marked under the ontology slot: the withheld row stands
  # noted across the reference block.
  ds <- mark_ds(ontology_slot,
                c(node_id = "LPSN|species/escherichia-coli"))
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup("Partner-Report", "none")
  benchmark_data <<- list(
    infectious_agent_detection_rate_per_agent_ontology_table =
      withheld_reference_join(ds, ontology_slot),
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld))
  # The refusals come through the setup's own statement, as in the render;
  # this benchmark names none, so the derivation stands empty.
  setup_definition("Partner-Report", "not_comparable_tables")
  tbl <- build_table_chunk("Partner-Report", "tbl-infectious-agent-species")
  for (column in c(header_en$pooled, header_en$q1, header_en$q2,
                   header_en$q3)) {
    fn <- cell_footnotes(tbl, column)
    expect_noted_at(fn, note, 9L, info = column)
  }

  # The same marks under the groups slot name, over ontology rows: the
  # reading names the ontology slot, so nothing is noted.
  ds <- mark_ds(groups_slot, c(node_id = "enterobacterales"))
  benchmark_data <<- list(
    infectious_agent_detection_rate_per_agent_ontology_table =
      withheld_reference_join(ds, groups_slot),
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld))
  tbl <- build_table_chunk("Partner-Report", "tbl-infectious-agent-species")
  all_notes <- tbl$`_footnotes`
  all_notes <- all_notes[all_notes$locname == "data", ]
  expect_equal(length(grep("withholds", all_notes$footnotes, fixed = TRUE)),
               0L)
})

# A keyless mark naming only the Tested share's interval withholds a bound
# the detection table drops under every configuration, before the table is
# built: the Tested column stands, and its header must not speak of a
# withheld figure. The column reading answered the part while the chunk
# carried it in the reading whatever the table printed.
test_that("the Partner detection table leaves a keyless mark of the Tested
           share's interval unnoted", {
  slot <- "infectious_agent_detection_rate_per_inf_type_table"
  base <- withheld_base()
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(withheld_reference_slot(base, slot)), slot),
    list(list(table = slot, part = "tested_ci_lower")))
  withheld_table <- withheld_reference_join(ds, slot)
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    infectious_agent_detection_rate_per_inf_type_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-infectious-agent-detection-rate")
  fn <- column_footnotes(tbl)
  expect_equal(length(grep("withholds this column", fn, fixed = TRUE)), 0L)
})

# Under the display that drops the confidence intervals, a keyless mark
# naming only the pooled interval withholds bounds no cell shows: the
# standing Pooled column prints unnoted. The mark spreads over every row of
# the measure, but the measure it names is the interval, not the figure.
test_that("the Partner antibiotic-utilization table leaves a keyless mark of
           the dropped pooled interval unnoted", {
  slot <- "antibiotic_utilization_table"
  base <- withheld_base()
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(withheld_reference_slot(base, slot)), slot),
    list(list(table = slot, part = "ci_lower")))
  withheld_table <- withheld_reference_join(ds, slot)
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    antibiotic_utilization_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-antibiotic-utilization")
  fn <- column_footnotes(tbl)
  expect_equal(length(grep("withholds this column", fn, fixed = TRUE)), 0L)
})

# The same keyless interval mark under the configuration that prints the
# pooled interval: the column loses its bounds as a whole, so its header
# stands noted. This pins the other half of the filter — a part the
# configuration prints is still read by the column note too.
test_that("the Partner surgical-procedure table notes its Pooled column for a
           keyless mark of the pooled interval where that interval prints", {
  slot <- "surgery_rate_table"
  base <- withheld_base()
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(withheld_reference_slot(base, slot)), slot),
    list(list(table = slot, part = "ci_lower_share")))
  withheld_table <- withheld_reference_join(ds, slot)
  tbl <- render_case("Partner-Report", "pooled", "benchmark_data", list(
    surgery_rate_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-surgical-procedure-rates")
  # The surgery table's own block shares the Pooled header, so the column
  # note stands under the name the chunk leaves the reference's column.
  fn <- column_footnotes(tbl)
  expect_true(column_note %in% fn[names(fn) == "pooled_ref"])
})

# Where the calculation withholds the overall rate of surgical site infections,
# it takes the rows of the infectious agents that these infections alone grew
# out of the reference's table of the reporting groups, since such a row says as
# much by standing there. So neither report may tell such an agent from one that
# the reference never recorded: the reference in which it stood is set against
# the same one without its rows. The table down to the species goes whole.
test_that("no report tells an agent of the withheld infections alone from one never recorded", {
  slot <- "infectious_agent_detection_rate_per_agent_table"
  overall_rate <- list(list(
    table = "ssi_rate_table",
    keys = c(row_kind = "overall", level = NA, parent_group = NA)))
  found_alone <- never_found <- withheld_base("bsi")
  agents <- withheld_base("bsi")$ref[[slot]]
  # The Gram-positive agents, which the fixture has in 6 pneumonias.
  rows <- which(agents$n_hap == 6L)
  expect_gt(length(rows), 0L)
  never_found$ref[[slot]] <- agents[-rows, ]
  agents[rows, "n_hap"] <- 0L
  found_alone$ref[[slot]] <- agents
  references <- lapply(list(found_alone, never_found),
                       withheld_marked_reference, marks = overall_rate)
  # The case is one only where the calculation did take rows out. The record
  # of the removal does not show that: it stands on both references alike.
  expect_lt(nrow(references[[1]][[slot]]), nrow(found_alone$ref[[slot]]))
  expect_identical(nrow(references[[1]][[slot]]),
                   nrow(references[[2]][[slot]]))
  species <- "infectious_agent_detection_rate_per_agent_ontology_table"
  expect_gt(nrow(found_alone$ref[[species]]), 0L)
  for (reference in references) expect_identical(nrow(reference[[species]]), 0L)
  expect_true("row_removed" %in% references[[1]]$withheld$part)
  expect_identical(references[[1]]$withheld, references[[2]]$withheld)

  printed <- function(report, data_name, data, label) {
    # A table that is withheld whole prints a sentence and builds none.
    text <- utils::capture.output(
      tbl <- render_case(report, "all", data_name, data, label = label))
    notes <- tbl$`_footnotes`
    list(text, if (!is.null(tbl)) as.character(gt::as_latex(tbl)),
         notes[c("locname", "colname", "rownum", "footnotes")])
  }
  benchmarks <- lapply(references, function(ref) {
    neoipcr::get_benchmark_data(own = withheld_base("bsi")$own, ref = ref)
  })
  for (label in c("tbl-agent-per-infection-rate",
                  "tbl-infectious-agent-species")) {
    expect_identical(
      printed("Reference-Report", "reference_data", references[[1]], label),
      printed("Reference-Report", "reference_data", references[[2]], label),
      info = label)
    expect_identical(
      printed("Partner-Report", "benchmark_data", benchmarks[[1]], label),
      printed("Partner-Report", "benchmark_data", benchmarks[[2]], label),
      info = label)
  }
  # Nor do the texts that compare the department with the reference, whose
  # reasons for a missing benchmark follow the same record.
  texts <- lapply(benchmarks, function(benchmark) {
    report <- knit_partner_report(
      benchmark, list(includeOutlierInterpretation = TRUE))
    expect_null(report$message)
    # Without the time of the report and the place of its figures' files.
    lines <- visible_lines(report)
    sub("src=\"[^\"]*\"", "", lines[!grepl("UTC$", lines)])
  })
  expect_identical(texts[[1]], texts[[2]])
})

# A bound of the operations' intervals is named with the measure after it, and
# a quartile's with the quartile before it. A mark of one stands noted at the
# column that prints it, and nowhere where the setting prints no interval.
test_that("the Partner surgical-procedure table notes a mark of an
           operations interval where it prints one", {
  slot <- "surgery_rate_table"
  base <- withheld_base()
  columns <- c(ci_lower_operations = "pooled_ref_operations",
               q1_ci_upper_operations = "q1_ref_operations")
  for (part in names(columns)) {
    ds <- withheld_dataset_with_marks(
      stats::setNames(list(withheld_reference_slot(base, slot)), slot),
      list(list(table = slot, part = part)))
    withheld_table <- withheld_reference_join(ds, slot)
    expect_true(paste0(part, "_ref") %in% names(withheld_table), info = part)
    expect_true(all(is.na(withheld_table[[paste0(part, "_ref")]])),
                info = part)
    # The base has no quartile of the operations, whose columns print only
    # where a row has one.
    withheld_table$q1_operations_ref[1] <- 1.5
    render <- function(ci) {
      render_case("Partner-Report", ci, "benchmark_data", list(
        surgery_rate_table = withheld_table,
        dataset_names = c("own", "ref"),
        withheld = list(ref = ds$withheld)),
        label = "tbl-surgical-procedure-rates")
    }
    fn <- column_footnotes(render("all"))
    expect_identical(names(fn)[fn == column_note], columns[[part]],
                     info = part)
    expect_equal(length(grep("withholds",
                             unlist(render("none")$`_footnotes`$footnotes),
                             fixed = TRUE)), 0L, info = part)
  }
})

# The engine hands the surgery slot's key column as a factor over its fixed
# grid rows, `overall` first and the eight groups in their order
# (`.surgery_row_levels` in neoipcr's R/calc-tables.R); the stored
# fixture keeps that type, and the chunk's label recode must work on it and
# keep the grid's row order. The first expectation pins the engine's own
# type on the fixture: a hand-built character column would hide a chunk that
# fails on the real one.
test_that("the Partner surgical-procedure table recodes the engine's pro_cat
           factor and keeps the grid's row order", {
  slot <- "surgery_rate_table"
  base <- withheld_base()
  stored <- withheld_reference_join(base$benchmark, slot)
  expect_true(is.factor(stored$pro_cat))
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(withheld_reference_slot(base, slot)), slot),
    list(list(table = slot, keys = c(pro_cat = "abdominal_surgery"))))
  withheld_table <- withheld_reference_join(ds, slot)
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    surgery_rate_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-surgical-procedure-rates")
  stub <- as.character(tbl$`_data`$pro_cat)
  # Every grid row stands in the engine's order, the overall row first and
  # the abdominal group fifth, under its label where the resources hold one.
  expect_equal(nrow(tbl$`_data`), 9L)
  expect_equal(stub[1], "Overall")
  expect_equal(stub[2], "Neurosurgery")
  expect_equal(stub[5], "Abdominal surgery")
})

# The share measures print beside the rate's under the same leaf headers, so
# the column note of their keyless mark reads the columns by their internal
# names — the other half of the column reading the rate parts above already
# pin. One keyless mark per printed share measure, read alone: the note of
# the marked measure stands and no other share column carries a note. The
# pooled share's bounds print only under the configuration that keeps the
# pooled interval, so their cases render under it, as the rate's Pooled
# header does above.
share_column_cases <- list(
  list(part = "pooled_share", column = "share_pooled", display = "none"),
  list(part = "q1_share", column = "share_q1", display = "none"),
  list(part = "q2_share", column = "share_q2", display = "none"),
  list(part = "q3_share", column = "share_q3", display = "none"),
  list(part = "ci_lower_share", column = "share_pooled", display = "pooled"),
  list(part = "ci_upper_share", column = "share_pooled", display = "pooled"))

test_that("the Partner antibiotic-utilization table notes each printed share
           column for a keyless mark of that measure", {
  slot <- "antibiotic_utilization_table"
  base <- withheld_base()
  for (case in share_column_cases) {
    ds <- withheld_dataset_with_marks(
      stats::setNames(list(withheld_reference_slot(base, slot)), slot),
      list(list(table = slot, part = case$part)))
    withheld_table <- withheld_reference_join(ds, slot)
    tbl <- render_case("Partner-Report", case$display, "benchmark_data", list(
      antibiotic_utilization_table = withheld_table,
      dataset_names = c("own", "ref"),
      withheld = list(ref = ds$withheld)),
      label = "tbl-antibiotic-utilization")
    fn <- column_footnotes(tbl)
    expect_true(column_note %in% fn[names(fn) == case$column],
                info = case$part)
    other <- if (case$column == "share_pooled") "share_q1" else "share_pooled"
    expect_equal(length(grep("withholds", fn[names(fn) == other],
                             fixed = TRUE)), 0L, info = case$part)
  }
})

# Under the display that drops the confidence intervals, a keyless mark of
# one of the pooled share's bounds withholds a bound no cell shows: no share
# column stands noted, as the rate's Pooled column under the same mark does.
test_that("the Partner antibiotic-utilization table leaves a keyless mark of
           a dropped pooled share interval unnoted", {
  slot <- "antibiotic_utilization_table"
  base <- withheld_base()
  for (part in c("ci_lower_share", "ci_upper_share")) {
    ds <- withheld_dataset_with_marks(
      stats::setNames(list(withheld_reference_slot(base, slot)), slot),
      list(list(table = slot, part = part)))
    withheld_table <- withheld_reference_join(ds, slot)
    tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
      antibiotic_utilization_table = withheld_table,
      dataset_names = c("own", "ref"),
      withheld = list(ref = ds$withheld)),
      label = "tbl-antibiotic-utilization")
    expect_equal(length(grep("withholds", column_footnotes(tbl),
                             fixed = TRUE)), 0L, info = part)
  }
})

# The engine names the antibiotic slot's share quartile interval columns
# with the family token last — `q1_ci_lower_share` up to
# `q3_ci_upper_share`. The share quartiles print merged intervals in the
# printed columns, so a keyless mark of one of their bounds takes the
# interval from every row of that quartile and notes its column, the way a
# keyless mark of the measure does, while the other share quartiles keep
# printed theirs. The stored fixture holds these quartiles open on every
# side, where the open limit pre-empts the bound column, so the case stands
# closed bounds with the helper and leaves the marked column blank as the
# keyless mark does.
test_that("the Partner antibiotic-utilization table notes the share quartile
           column of a keyless mark of its merged interval bound", {
  slot <- "antibiotic_utilization_table"
  base <- withheld_base()
  for (part in c("q1_ci_lower_share", "q3_ci_upper_share")) {
    ds <- withheld_dataset_with_marks(
      stats::setNames(list(withheld_reference_slot(base, slot)), slot),
      list(list(table = slot, part = part)))
    withheld_table <- withheld_reference_join(ds, slot)
    q <- substr(part, 2, 2)
    # The stored fixture holds the share quartiles open on every side,
    # where an open limit pre-empts the bound column beside it; standing
    # closed bounds are what the mark of one bound can take the interval
    # with, the marked column then blank as the keyless mark leaves it.
    withheld_table <- withheld_stand_quartiles(withheld_table, "_share_ref")
    withheld_table[[paste0(part, "_ref")]] <- NA_real_
    tbl <- render_case("Partner-Report", "quartiles", "benchmark_data", list(
      antibiotic_utilization_table = withheld_table,
      dataset_names = c("own", "ref"),
      withheld = list(ref = ds$withheld)),
      label = "tbl-antibiotic-utilization")
    fn <- column_footnotes(tbl)
    marked_column <- paste0("share_q", q)
    expect_true(column_note %in% fn[names(fn) == marked_column],
                info = part)
    # The mark names the share alone: no other share column and none of
    # the reference rate columns the leaf headers are shared with stand noted.
    # This chunk renames the rate columns to their header text, so the rate
    # columns are read under that text, the share columns under their names.
    for (column in c("share_pooled", "share_q1", "share_q2", "share_q3",
                     header_en$pooled, header_en$q1,
                     header_en$q2, header_en$q3)) {
      if (column == marked_column) next
      expect_equal(length(grep("withholds", fn[names(fn) == column],
                               fixed = TRUE)), 0L,
                   info = paste(part, column))
    }
    # The marked quartile prints its figures without the interval the
    # blanked bound column took from every row; the standing quartile
    # prints its merged interval in every row.
    marked_cells <- body_cells(tbl, header_en[[paste0("q", q)]], 2L)
    expect_equal(sum(grepl("(", marked_cells, fixed = TRUE)), 0L,
                 info = paste(part, paste(marked_cells, collapse = " | ")))
    standing <- if (q == "1") "2" else "1"
    standing_cells <- body_cells(tbl, header_en[[paste0("q", standing)]], 2L)
    expect_true(all(grepl("(", standing_cells, fixed = TRUE)),
                info = paste(standing_cells, collapse = " | "))
  }
})

# The slot's quartile bounds are one part each over both printed measures,
# so a keyless mark of one takes the interval from every row of that
# quartile in both blocks at once, and each block's column stands noted by
# the same mark — the exposed share's column and the mean days'.
test_that("the Partner patients-exposed table notes both blocks' column for
           a keyless mark of a shared quartile bound", {
  slot <- "patients_exposed_table"
  base <- withheld_base()
  for (part in c("q1_ci_upper", "q3_ci_lower")) {
    ds <- withheld_dataset_with_marks(
      stats::setNames(list(withheld_reference_slot(base, slot)), slot),
      list(list(table = slot, part = part)))
    withheld_table <- withheld_reference_join(ds, slot)
    q <- substr(part, 2, 2)
    tbl <- render_case("Partner-Report", "quartiles", "benchmark_data", list(
      patients_exposed_table = withheld_table,
      dataset_names = c("own", "ref"),
      withheld = list(ref = ds$withheld)),
      label = "tbl-patients-exposed")
    fn <- column_footnotes(tbl)
    for (column in c(paste0("q", q, "_exp"), paste0("q", q, "_days")))
      expect_true(column_note %in% fn[names(fn) == column],
                  info = paste(part, column))
    for (column in c("pooled_exp", "pooled_days", "q1_exp", "q1_days",
                     "q2_exp", "q2_days", "q3_exp", "q3_days")) {
      if (column %in% c(paste0("q", q, "_exp"), paste0("q", q, "_days")))
        next
      expect_equal(length(grep("withholds", fn[names(fn) == column],
                               fixed = TRUE)), 0L,
                   info = paste(part, column))
    }
    # Both blocks lose the marked quartile's intervals in every row; the
    # other quartiles of both blocks keep whatever the store holds.
    for (block in 1:2)
      expect_equal(
        sum(grepl("(", body_cells(tbl, header_en[[paste0("q", q)]], block),
                  fixed = TRUE)), 0L,
        info = paste(part, block))
    # The standing quartiles keep their merged interval text in both
    # blocks — closed bounds where the store holds them, the measure's
    # open limits where it does not — so the zero count above reads the
    # mark's blank and not a table that merged none anywhere.
    standing_parts <- setdiff(c("q1", "q2", "q3"), paste0("q", q))
    for (sq in standing_parts)
      for (block in 1:2)
        expect_true(
          any(grepl("(", body_cells(tbl, header_en[[sq]], block),
                    fixed = TRUE)),
          info = paste(part, sq, block))
  }
})
