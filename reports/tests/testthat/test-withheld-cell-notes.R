# Pins what the Partner Report's incidence-density table says where the
# reference dataset withholds one measure of one row: a keyed part mark —
# `withhold_cells()` on one part and one row — is a coordinate the engine
# records and blanks, and the table notes the blanked cell it leaves. The
# row and column readings answer a whole-row and a keyless-column mark
# respectively, not this one, so a part mark on one row printed nowhere
# is the case this file pins.
#
#   Rscript reports/tests/run-report-tests.R

if (!requireNamespace("gt", quietly = TRUE)) {
  stop("gt is required to build the Partner rate tables these tests read")
}

if (!requireNamespace("neoipcr", quietly = TRUE)) {
  stop("neoipcr is required to mark the withheld fixtures; the CI reports-test step installs the commit named in reports/tests/fixtures/neoipcr-commit")
}

test_that("the Partner incidence-density table footnotes the cell of a
           withheld reference measure on one row", {
  merged <- withheld_base()
  ds <- withheld_dataset_with_marks(
    list(incidence_density_rate_table = withheld_reference_slot(
      merged, "incidence_density_rate_table")),
    list(list(table = "incidence_density_rate_table", part = "pooled",
              keys = c(inf = "si"))))
  withheld_table <- withheld_reference_join(
    ds, "incidence_density_rate_table")

  # The engine blanked exactly the marked measure of the marked row: a part
  # mark reaches only its own part, so the row's other reference figures
  # stand. The `si` row is marked here because its reference quartile stands
  # in the stored base — as the `hap` row's does, while the remaining rows
  # carry none (the probe of the base fixture's `q1_ref` column) — and
  # the unmarked-quartile assertions below only observe a figure that stands.
  expect_true(is.na(withheld_table$pooled_ref[1]))
  expect_false(is.na(withheld_table$ci_lower_ref[1]))
  expect_false(is.na(withheld_table$q1_ref[1]))

  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    incidence_density_rate_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-incidence-density-rates")

  note <- "The reference dataset withholds this figure."
  fn <- cell_footnotes(tbl, header_en$pooled)
  expect_equal(names(fn), "1")
  expect_equal(unname(fn[[1]]), note)

  # The row's other reference measures print unnoted: the mark names only
  # the pooled measure, and the department's own columns stand apart.
  for (column in c(header_en$q1, header_en$q2, header_en$q3)) {
    expect_equal(
      length(grep("withholds", cell_footnotes(tbl, column), fixed = TRUE)),
      0L, info = column)
  }
  own_notes <- cell_footnotes(tbl, header_en$count)
  expect_equal(length(grep("withholds", own_notes, fixed = TRUE)), 0L)
})

# A withheld quartile keeps the bounds the engine left standing in its
# row: the interval belongs to the blanked figure, so it must not attach
# to the em dash the cell shows, while the configuration prints intervals
# for the quartiles that stand.
test_that("the Partner incidence-density table prints no interval for a
           withheld reference quartile", {
  merged <- withheld_base()
  ds <- withheld_dataset_with_marks(
    list(incidence_density_rate_table = withheld_reference_slot(
      merged, "incidence_density_rate_table")),
    list(list(table = "incidence_density_rate_table", part = "q1",
              keys = c(inf = "si"))))
  withheld_table <- withheld_reference_join(
    ds, "incidence_density_rate_table")
  expect_true(is.na(withheld_table$q1_ref[1]))
  expect_false(is.na(withheld_table$q1_ci_lower_ref[1]))
  tbl <- render_case("Partner-Report", "quartiles", "benchmark_data", list(
    incidence_density_rate_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-incidence-density-rates")

  note <- "The reference dataset withholds this figure."
  fn <- cell_footnotes(tbl, header_en$q1)
  expect_equal(names(fn), "1")
  expect_equal(unname(fn[[1]]), note)
  q_cells <- body_cells(tbl, header_en$q1)
  expect_false(grepl("(", q_cells[[1]], fixed = TRUE))
  # The `hap` row stands with its bounds in the fixture and prints its
  # interval under the same configuration.
  expect_match(q_cells[[6]], "\\(", label = "the standing hap row")
})

# The same wiring for the three tables that join the reference block as the
# incidence table does, each read by the key columns the engine names for its
# slot (`.withheld_key_columns`, R/calc-api.R:2716-2733, neoipcr commit
# dce4e0b), on benchmark tables the loader joins as the tests run. The marks
# name the engine's own grid rows — the device table's first quartile of the
# ventilator-support row, the surgery table's share of the abdominal group,
# the risk table's first quartile of the Access row, whose data position the
# chunk's group order moves apart from the display position — and `at` is that
# row's position in the grid the marked benchmark hands the chunk.
rate_cell_cases <- list(
  list(label = "tbl-device-associated-incidence-density-rates",
       slot = "dev_ass_incidence_density_rate_table", key = "dev",
       mark = "vs", at = "3", bounds = "_ref"),
  list(label = "tbl-surgical-procedure-rates", slot = "surgery_rate_table",
       key = "pro_cat", mark = "abdominal_surgery", at = "5",
       # The surgery slot's measure names carry their family token, so this
       # table's mark stands apart from the plain rate shape.
       mark_part = "q1_share",
       marked_column = "q1_share_ref", plain_column = "pooled_share_ref",
        bounds = "_share_ref"),
  list(label = "tbl-risk-density-rates", slot = "usage_density_rate_table",
        key = "factor", mark = "a", at = "7"))

test_that("the Partner rate tables footnote the cell of a withheld reference
           measure on one row", {
  for (case in rate_cell_cases) {
    merged <- withheld_base()
    marked_column <- if (is.null(case$marked_column)) "q1_ref" else
      case$marked_column
    plain_column <- if (is.null(case$plain_column)) "pooled_ref" else
      case$plain_column
    ds <- withheld_dataset_with_marks(
      stats::setNames(
        list(withheld_reference_slot(merged, case$slot)), case$slot),
      list(list(table = case$slot,
                part = if (is.null(case$mark_part)) "q1" else case$mark_part,
                keys = stats::setNames(case$mark, case$key))))
    withheld_row <- withheld_reference_join(ds, case$slot)
    # The engine blanked exactly the marked measure of the marked row,
    # before the test's own standing quartiles overwrite those columns.
    expect_true(is.na(withheld_row[[marked_column]][as.integer(case$at)]),
                info = case$slot)
    expect_false(is.na(withheld_row[[plain_column]][as.integer(case$at)]),
                 info = case$slot)
    if (!is.null(case$bounds)) {
      withheld_row <- withheld_stand_quartiles(
        withheld_row, case$bounds,
        skip_part = sub("_.*$", "", if (is.null(case$mark_part)) "q1" else
          case$mark_part),
        skip_row = as.integer(case$at))
    }

    tbl <- render_case("Partner-Report", "quartiles", "benchmark_data",
      c(stats::setNames(list(withheld_row), case$slot),
        list(dataset_names = c("own", "ref"),
             withheld = list(ref = ds$withheld))),
      label = case$label)

    note <- "The reference dataset withholds this figure."
    fn <- cell_footnotes(tbl, header_en$q1)
    expect_equal(names(fn), case$at, info = case$slot)
    expect_equal(unname(fn[[1]]), note, info = case$slot)

    # The row's other reference measures print unnoted: the mark names only
    # the mark's own measure, and the department's own columns stand apart.
    for (column in c(header_en$pooled, header_en$q2, header_en$q3,
                     header_en$count)) {
      expect_equal(
        length(grep("withholds", cell_footnotes(tbl, column), fixed = TRUE)),
        0L, info = paste(case$slot, column))
    }

    # The interval stands on the printed quartile, not on the surviving
    # bounds: the withheld cell prints no interval while the column's
    # standing rows do. Where the stored fixture carries no reference
    # quartiles, the test's own copy does, through
    # `withheld_stand_quartiles()`.
    q_cells <- body_cells(tbl, header_en$q1)
    expect_false(grepl("(", q_cells[[as.integer(case$at)]], fixed = TRUE),
                 info = case$slot)
    expect_true(any(grepl("(", q_cells, fixed = TRUE)), info = case$slot)
    if (!is.null(case$bounds)) {
      # The quartiles standing beside the marked one keep their intervals
      # on the same row: the gate answers for each quartile on its own,
      # not for the table's bootstrap as a whole.
      expect_true(
        grepl("(", body_cells(tbl, header_en$q2)[[as.integer(case$at)]],
              fixed = TRUE), info = case$slot)
      expect_true(
        grepl("(", body_cells(tbl, header_en$q3)[[as.integer(case$at)]],
              fixed = TRUE), info = case$slot)
    }
  }
})

test_that("the Partner secondary-BSI table footnotes the cell of a withheld
           reference measure on one row", {
  slot <- "secondary_bsi_rate_table"
  base <- withheld_base()
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(withheld_reference_slot(base, slot)), slot),
    list(list(table = slot, part = "q3",
              keys = c(event_type_key = "hap"))))
  withheld_table <- withheld_reference_join(ds, slot)
  expect_true(is.na(withheld_table$q3_ref[2]))
  expect_false(is.na(withheld_table$pooled_ref[2]))
  withheld_table <- withheld_stand_quartiles(withheld_table, "_ref",
                                            skip_part = "q3", skip_row = 2L)
  tbl <- render_case("Partner-Report", "quartiles", "benchmark_data", list(
    secondary_bsi_rate_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-secondary-bsi-rates")

  # The blanked third quartile prints no interval on its row while the
  # row's standing quartiles print theirs, bounds and all: the stored
  # fixture carries no reference quartiles at all, so the test's own copy
  # carries standing quartiles and bounds for every quartile.
  q3_cells <- body_cells(tbl, header_en$q3)
  expect_false(grepl("(", q3_cells[[2]], fixed = TRUE))
  expect_true(grepl("(", body_cells(tbl, header_en$q1)[[2]], fixed = TRUE))
  expect_true(grepl("(", body_cells(tbl, header_en$q2)[[2]], fixed = TRUE))
  expect_true(any(grepl("(", q3_cells, fixed = TRUE)))

  note <- "The reference dataset withholds this figure."
  fn <- cell_footnotes(tbl, header_en$q3)
  expect_equal(names(fn), "2")
  expect_equal(unname(fn[[1]]), note)
  for (column in c(header_en$pooled, header_en$q1, header_en$q2,
                   "followup_pooled_ref", header_en$count)) {
    expect_equal(
      length(grep("withholds", cell_footnotes(tbl, column), fixed = TRUE)),
      0L, info = column)
  }
})

# The resistance-test table arranges its rows under the render by its
# composite stub key. The fixed engine grid already returns them in that
# order, so nothing moves in a current dataset; a dataset stored before
# the grid carries the conditional rows after the routine ones, and the
# reports read stored datasets, which outlive every release. The case
# below shapes that stored order into the marked joined table, so the
# marked MRSA row stands fourth in the data and the
# arrangement moves it sixth: the note must follow the arrangement. The
# merged shape comes from the benchmark the engine builds as the test runs,
# through `helper-withheld-fixtures.R`.

test_that("the Partner resistance-test table footnotes the cell of a
           withheld reference measure on the row the arrangement moves", {
  slot <- "resistance_test_rate_table"
  base <- withheld_base()
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(withheld_reference_slot(base, slot)), slot),
    list(list(table = slot, part = "pooled",
              keys = c(cond = "routine", abr = "mrsa"))))
  withheld_table <- withheld_reference_join(ds, slot)
  expect_true(is.na(withheld_table$pooled_ref[6]))
  expect_false(is.na(withheld_table$q1_ref[6]))
  # The shape a stored dataset carries from before the fixed grid: the
  # routine rows in the grid's own order, then the conditional rows after
  # them, as the engine appended them. The marked MRSA row stands fourth
  # here; only the chunk's arrangement carries it back to sixth.
  withheld_table <- withheld_table[c(1L, 2L, 4L, 6L, 7L, 3L, 5L), ]
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    resistance_test_rate_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-resistance-test-rate")

  note <- "The reference dataset withholds this figure."
  fn <- cell_footnotes(tbl, header_en$pooled)
  expect_equal(names(fn), "6")
  expect_equal(unname(fn[[1]]), note)
  for (column in c(header_en$q1, header_en$q2, header_en$q3,
                   header_en$count)) {
    expect_equal(
      length(grep("withholds", cell_footnotes(tbl, column), fixed = TRUE)),
      0L, info = column)
  }
})

# The same coordinate's quartile under the configuration that prints the
# intervals: the stored bounds of the marked row belong to the blanked
# quartile and may not stand under the em dash, on the row the chunk's
# arrangement moves as on the others.
test_that("the Partner resistance-test table prints no interval for a
           withheld reference quartile on the arranged row", {
  slot <- "resistance_test_rate_table"
  base <- withheld_base()
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(withheld_reference_slot(base, slot)), slot),
    list(list(table = slot, part = "q1",
              keys = c(cond = "routine", abr = "mrsa"))))
  withheld_table <- withheld_reference_join(ds, slot)
  expect_true(is.na(withheld_table$q1_ref[6]))
  expect_false(is.na(withheld_table$q1_ci_lower_ref[6]))
  withheld_table <- withheld_table[c(1L, 2L, 4L, 6L, 7L, 3L, 5L), ]
  tbl <- render_case("Partner-Report", "quartiles", "benchmark_data", list(
    resistance_test_rate_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-resistance-test-rate")

  note <- "The reference dataset withholds this figure."
  fn <- cell_footnotes(tbl, header_en$q1)
  expect_equal(names(fn), "6")
  expect_equal(unname(fn[[1]]), note)
  q_cells <- body_cells(tbl, header_en$q1)
  expect_false(grepl("(", q_cells[[6]], fixed = TRUE))
  expect_true(any(grepl("(", q_cells, fixed = TRUE)))
})

# The antibiotic-utilization table's own stub of ATC5 group and substance
# rows comes from the benchmark the engine joins as the test runs, through
# `helper-withheld-fixtures.R`.
test_that("the Partner antibiotic-utilization table footnotes the cell of a
           withheld reference measure on one row", {
  slot <- "antibiotic_utilization_table"
  base <- withheld_base()
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(withheld_reference_slot(base, slot)), slot),
    list(list(table = slot, part = "q2",
              keys = c(row_id = "J01CF04", atc5_group = "J01CF"))))
  withheld_table <- withheld_reference_join(ds, slot)
  expect_true(is.na(withheld_table$q2_ref[2]))
  expect_false(is.na(withheld_table$pooled_ref[2]))
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    antibiotic_utilization_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-antibiotic-utilization")

  note <- "The reference dataset withholds this figure."
  fn <- cell_footnotes(tbl, header_en$q2)
  expect_equal(names(fn), "2")
  expect_equal(unname(fn[[1]]), note)
  for (column in c(header_en$pooled, header_en$q1, header_en$q3,
                   header_en$count)) {
    expect_equal(
      length(grep("withholds", cell_footnotes(tbl, column), fixed = TRUE)),
      0L, info = column)
  }
})

# The same coordinate under the configuration that prints the intervals:
# the stored fixture carries no reference quartiles, so the test's copy
# carries standing quartiles and bounds, and the blanked quartile may
# print none of them.
test_that("the Partner antibiotic-utilization table prints no interval for a
           withheld reference quartile", {
  slot <- "antibiotic_utilization_table"
  base <- withheld_base()
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(withheld_reference_slot(base, slot)), slot),
    list(list(table = slot, part = "q2",
              keys = c(row_id = "J01CF04", atc5_group = "J01CF"))))
  withheld_table <- withheld_reference_join(ds, slot)
  expect_true(is.na(withheld_table$q2_ref[2]))
  expect_false(is.na(withheld_table$pooled_ref[2]))
  withheld_table <- withheld_stand_quartiles(withheld_table, "_ref",
                                            skip_part = "q2", skip_row = 2L)
  tbl <- render_case("Partner-Report", "quartiles", "benchmark_data", list(
    antibiotic_utilization_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-antibiotic-utilization")

  q2_cells <- body_cells(tbl, header_en$q2)
  expect_false(grepl("(", q2_cells[[2]], fixed = TRUE))
  expect_true(grepl("(", body_cells(tbl, header_en$q1)[[2]], fixed = TRUE))
  expect_true(grepl("(", body_cells(tbl, header_en$q3)[[2]], fixed = TRUE))
  expect_true(any(grepl("(", q2_cells, fixed = TRUE)))
})

# The shape the classification engine hands the three infectious-agent
# tables stands in the benchmark tables the engine joins as the tests run,
# through `helper-withheld-fixtures.R`.
test_that("the Partner infectious-agent-per-infection table footnotes the
           cell of a withheld reference measure on one row", {
  slot <- "infectious_agent_detection_rate_per_agent_table"
  base <- withheld_base()
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(withheld_reference_slot(base, slot)), slot),
    list(list(table = slot, part = "q2",
              keys = c(node_id = "enterobacterales",
                       group = "Enterobacterales"))))
  withheld_table <- withheld_reference_join(ds, slot)
  expect_true(is.na(withheld_table$q2_ref[6]))
  expect_false(is.na(withheld_table$pooled_ref[6]))
  tbl <- render_case("Partner-Report", "quartiles", "benchmark_data", list(
    infectious_agent_detection_rate_per_agent_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-agent-per-infection-rate")

  # The marked row's fixture carries the second quartile's bounds; they
  # belong to the blanked figure and must not stand under the em dash,
  # while the standing rows of the column print their intervals.
  q_cells <- body_cells(tbl, header_en$q2)
  expect_false(grepl("(", q_cells[[6]], fixed = TRUE))
  expect_true(any(grepl("(", q_cells, fixed = TRUE)))

  note <- "The reference dataset withholds this figure."
  fn <- cell_footnotes(tbl, header_en$q2)
  expect_equal(names(fn), "6")
  expect_equal(unname(fn[[1]]), note)
  for (column in c(header_en$pooled, header_en$q1, header_en$q3,
                   header_en$count)) {
    expect_equal(
      length(grep("withholds", cell_footnotes(tbl, column), fixed = TRUE)),
      0L, info = column)
  }
})

test_that("the Partner resistance-category infection table footnotes the cell
           of a withheld reference measure on one row", {
  slot <- "abr_infection_rate_table"
  base <- withheld_base()
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(withheld_reference_slot(base, slot)), slot),
    list(list(table = slot, part = "q1",
              keys = c(abr = "3gcr", node_id = "enterobacterales",
                       group = "Enterobacterales"))))
  withheld_table <- withheld_reference_join(ds, slot)
  expect_true(is.na(withheld_table$q1_ref[5]))
  expect_false(is.na(withheld_table$pooled_ref[5]))
  tbl <- render_case("Partner-Report", "quartiles", "benchmark_data", list(
    abr_infection_rate_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-abr-infection-rate")

  # The marked row's fixture carries the first quartile's bounds (zero
  # counts included); they belong to the blanked figure and must not stand
  # under the em dash, while the standing rows of the column print theirs.
  q_cells <- body_cells(tbl, header_en$q1)
  expect_false(grepl("(", q_cells[[5]], fixed = TRUE))
  expect_true(any(grepl("(", q_cells, fixed = TRUE)))

  note <- "The reference dataset withholds this figure."
  fn <- cell_footnotes(tbl, header_en$q1)
  expect_equal(names(fn), "5")
  expect_equal(unname(fn[[1]]), note)
  for (column in c(header_en$pooled, header_en$q2, header_en$q3,
                   header_en$count)) {
    expect_equal(
      length(grep("withholds", cell_footnotes(tbl, column), fixed = TRUE)),
      0L, info = column)
  }
})

test_that("the Partner infectious-agent resistance table footnotes the cell
           of a withheld reference measure on one row", {
  slot <- "infectious_agent_resistance_rate_table"
  base <- withheld_base()
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(withheld_reference_slot(base, slot)), slot),
    list(list(table = slot, part = "q3",
              keys = c(abr = "3gcr", node_id = "enterobacterales",
                       group = "Enterobacterales"))))
  withheld_table <- withheld_reference_join(ds, slot)
  expect_true(is.na(withheld_table$q3_ref[4]))
  expect_false(is.na(withheld_table$pooled_ref[4]))
  tbl <- render_case("Partner-Report", "quartiles", "benchmark_data", list(
    infectious_agent_resistance_rate_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-organism-resistance-rate")

  # The marked row's fixture carries the third quartile's bounds; they
  # belong to the blanked figure and must not stand under the em dash,
  # while the standing rows of the column print their intervals.
  q_cells <- body_cells(tbl, header_en$q3)
  expect_false(grepl("(", q_cells[[4]], fixed = TRUE))
  expect_true(any(grepl("(", q_cells, fixed = TRUE)))

  note <- "The reference dataset withholds this figure."
  fn <- cell_footnotes(tbl, header_en$q3)
  expect_equal(names(fn), "4")
  expect_equal(unname(fn[[1]]), note)
  for (column in c(header_en$pooled, header_en$q1, header_en$q2,
                   header_en$count)) {
    expect_equal(
      length(grep("withholds", cell_footnotes(tbl, column), fixed = TRUE)),
      0L, info = column)
  }
})

# The engine's detection shape over the rows it names
# (`testing_infection_types`, R/calc-rates.R:531, neoipcr commit dce4e0b):
# the primary sepsis row holds no share tested at all, so its Tested cell
# carries the blood-culture explanation, which must not follow the mark of
# another row's Tested share. The case reads the stored family whose
# reference holds primary sepsis: only there the BSI row stands with a
# share and no share tested, which is where the note can print.
test_that("the Partner detection table footnotes the cell of a withheld
           reference Tested share on its own row", {
  slot <- "infectious_agent_detection_rate_per_inf_type_table"
  base <- withheld_base("bsi")
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(withheld_reference_slot(base, slot)), slot),
    list(list(table = slot, part = "tested_pooled", keys = c(inf = "hap"))))
  withheld_table <- withheld_reference_join(ds, slot)
  expect_true(is.na(withheld_table$tested_pooled_ref[2]))
  expect_false(is.na(withheld_table$pooled_ref[2]))
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    infectious_agent_detection_rate_per_inf_type_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-infectious-agent-detection-rate")

  note <- "The reference dataset withholds this figure."
  bsi_note <- paste("The form does not record whether a blood culture was",
                    "taken, so the share takes every episode, clinical sepsis",
                    "included, and the row has no share tested.")
  fn <- cell_footnotes(tbl, "tested_pooled_ref")
  expect_equal(unname(fn[["2"]]), note)
  expect_equal(length(grep("does not record whether a blood culture",
                           fn, fixed = TRUE)),
               1L)
  expect_equal(names(fn[grep(bsi_note, fn, fixed = TRUE)]), "1")
  # The row's other reference measures print unnoted.
  for (column in c(header_en$pooled, header_en$q1, header_en$q2,
                   header_en$q3, header_en$count)) {
    expect_equal(
      length(grep("withholds", cell_footnotes(tbl, column), fixed = TRUE)),
      0L, info = column)
  }
})

# The detection table's quartiles of the reference under the configuration
# that prints the intervals: the marked row's standing bounds belong to
# the blanked quartile and may not attach to its em dash, while the other
# rows print their intervals.
test_that("the Partner detection table prints no interval for a withheld
           reference quartile", {
  slot <- "infectious_agent_detection_rate_per_inf_type_table"
  base <- withheld_base("bsi")
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(withheld_reference_slot(base, slot)), slot),
    list(list(table = slot, part = "q1", keys = c(inf = "hap"))))
  withheld_table <- withheld_reference_join(ds, slot)
  expect_true(is.na(withheld_table$q1_ref[2]))
  expect_false(is.na(withheld_table$q1_ci_lower_ref[2]))
  tbl <- render_case("Partner-Report", "quartiles", "benchmark_data", list(
    infectious_agent_detection_rate_per_inf_type_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-infectious-agent-detection-rate")

  note <- "The reference dataset withholds this figure."
  fn <- cell_footnotes(tbl, header_en$q1)
  expect_equal(names(fn), "2")
  expect_equal(unname(fn[[1]]), note)
  q_cells <- body_cells(tbl, header_en$q1)
  expect_false(grepl("(", q_cells[[2]], fixed = TRUE))
  expect_match(q_cells[[3]], "\\(", label = "the standing surgical-site row")
})

# One row per factor and measure, as the joined table arrives before the
# chunk pivots the measures into columns; the marks name the engine's own
# exposure factors.
test_that("the Partner patients-exposed table footnotes the cell of one
           withheld measure of one factor without touching the other", {
  slot <- "patients_exposed_table"
  base <- withheld_base()
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(withheld_reference_slot(base, slot)), slot),
    list(list(table = slot, part = "q2",
              keys = c(factor = "cvc", measure = "patients_exposed"))))
  withheld_table <- withheld_reference_join(ds, slot)
  expect_true(is.na(withheld_table$q2_ref[1]))
  expect_false(is.na(withheld_table$pooled_ref[1]))
  tbl <- render_case("Partner-Report", "quartiles", "benchmark_data", list(
    patients_exposed_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-patients-exposed")

  # The blanked quartile of the exposed share of its own factor stands
  # noted; the same quartile of the mean days prints unnoted, as does every
  # other reference figure of both factors.
  note <- "The reference dataset withholds this figure."
  fn <- cell_footnotes(tbl, "q2_exp")

  # The fixture carries the marked second quartile's bounds: they belong to
  # the blanked figure and must not stand under the em dash, while the
  # standing first quartile of the same factor prints its interval. The
  # mean-days section shows no interval, its bounds dropped by the chunk.
  q2_cells <- body_cells(tbl, header_en$q2, 1L)
  expect_false(grepl("(", q2_cells[[1]], fixed = TRUE))
  expect_match(body_cells(tbl, header_en$q1, 1L)[[1]], "\\(",
               label = "the standing first quartile of the CVC factor")
  expect_equal(
    sum(grepl("(", body_cells(tbl, header_en$q2, 2L), fixed = TRUE)), 0L)
  expect_equal(names(fn), "1")
  expect_equal(unname(fn[[1]]), note)
  for (column in c("pooled_exp", "q1_exp", "q3_exp", "pooled_days",
                   "q1_days", "q2_days", "q3_days")) {
    expect_equal(
      length(grep("withholds", cell_footnotes(tbl, column), fixed = TRUE)),
      0L, info = column)
  }
})

# The same table read at the Pooled column: only the chunk's per-measure
# reading answers a part mark here — the row reading answers whole-row marks
# alone and the column reading keyless marks alone — so this case stands
# red when that reading is removed.
test_that("the Partner patients-exposed table footnotes a withheld Pooled
           figure of one measure without touching the other measure's", {
  slot <- "patients_exposed_table"
  base <- withheld_base()
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(withheld_reference_slot(base, slot)), slot),
    list(list(table = slot, part = "pooled",
              keys = c(factor = "cvc", measure = "patients_exposed"))))
  withheld_table <- withheld_reference_join(ds, slot)
  expect_true(is.na(withheld_table$pooled_ref[1]))
  expect_false(is.na(withheld_table$ci_lower_ref[1]))
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    patients_exposed_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-patients-exposed")

  note <- "The reference dataset withholds this figure."
  fn <- cell_footnotes(tbl, "pooled_exp")
  expect_equal(names(fn), "1")
  expect_equal(unname(fn[[1]]), note)
  # The other measure of the factor, and the same measure of the other
  # factor, print unnoted: the mark names one factor and one measure.
  for (column in c("pooled_days", "q1_exp", "q2_exp", "q3_exp",
                   "q1_days", "q2_days", "q3_days")) {
    expect_equal(
      length(grep("withholds", cell_footnotes(tbl, column), fixed = TRUE)),
      0L, info = column)
  }
})

# The antibiotic table's ungrouped substance row stands with a missing
# `atc5_group`: its value is the row's ATC5 metadata (R/calc-tables.R:1070
# at the engine's pinned commit), and the join that merged the two
# datasets matches NA keys (`na_matches = "na"`, R/calc-api.R:846-847
# there), so the row is present in the real joined table. A withheld mark
# can name that absence as its key value, and the report's own matcher
# answers it: its key signature names an NA value apart from an empty one
# (reports/common/withheld.R). The engine's internal matcher never runs at
# render time — `withhold_cells()` is the only withheld surface the engine
# exports — so this case pins that the chunk's reading carries the missing
# value to that matcher rather than losing the mark.
test_that("the Partner antibiotic-utilization table footnotes the cell of a
           reference mark keyed on the missing ATC5 group", {
  slot <- "antibiotic_utilization_table"
  base <- withheld_base()
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(withheld_reference_slot(base, slot)), slot),
    list(list(table = slot, part = "q1",
              keys = c(row_id = "J01CA04", atc5_group = NA_character_))))
  withheld_table <- withheld_reference_join(ds, slot)
  expect_true(is.na(withheld_table$q1_ref[4]))
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    antibiotic_utilization_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-antibiotic-utilization")

  note <- "The reference dataset withholds this figure."
  fn <- cell_footnotes(tbl, header_en$q1)
  expect_equal(unname(fn[["4"]]), note)
})

# A mark naming only the Tested share's interval withholds a figure the
# detection table never prints: the share stands, and nothing of the mark
# may show. The interval columns are dropped before the table is built,
# under every configuration (the chunk's own drop), so the readings must
# not answer these parts at all.
test_that("the Partner detection table leaves a mark of the Tested share's
           interval alone", {
  slot <- "infectious_agent_detection_rate_per_inf_type_table"
  base <- withheld_base()
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(withheld_reference_slot(base, slot)), slot),
    list(list(table = slot, part = "tested_ci_lower", keys = c(inf = "hap"))))
  withheld_table <- withheld_reference_join(ds, slot)
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    infectious_agent_detection_rate_per_inf_type_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-infectious-agent-detection-rate")

  # The Tested share of the marked row stands, unnoted: the mark names the
  # interval the table drops, never the share it prints.
  expect_false(is.na(withheld_table$tested_pooled_ref[2]))
  fn <- cell_footnotes(tbl, "tested_pooled_ref")
  expect_equal(length(grep("withholds", fn, fixed = TRUE)), 0L)
})

# The same mark on the primary sepsis row must not swallow the
# blood-culture footnote that explains that row's structural gap: the
# withheld reading never masks a figure it does not withhold. The note
# needs the reference BSI row's standing share, so the case reads the
# family whose reference holds primary sepsis.
test_that("the Partner detection table keeps the blood-culture footnote
           against a mark of the Tested share's interval", {
  slot <- "infectious_agent_detection_rate_per_inf_type_table"
  base <- withheld_base("bsi")
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(withheld_reference_slot(base, slot)), slot),
    list(list(table = slot, part = "tested_ci_lower", keys = c(inf = "bsi"))))
  withheld_table <- withheld_reference_join(ds, slot)
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    infectious_agent_detection_rate_per_inf_type_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-infectious-agent-detection-rate")

  bsi_note <- paste("The form does not record whether a blood culture was",
                    "taken, so the share takes every episode, clinical sepsis",
                    "included, and the row has no share tested.")
  fn <- cell_footnotes(tbl, "tested_pooled_ref")
  expect_equal(length(grep(bsi_note, fn, fixed = TRUE)), 1L)
  expect_equal(length(grep("withholds", fn, fixed = TRUE)), 0L)
})

# The mean days print no interval, theirs included
# (R/calc-tables.R:560-561 at the engine's pinned commit, and the chunk's
# drop of the mean days' bounds): a mark
# naming only the interval of a mean-days row withholds a figure no cell
# shows, and the standing quartiles and pooled figure of that row's mean
# days print unnoted.
test_that("the Partner patients-exposed table leaves a mark of a withheld
           mean-days interval alone", {
  slot <- "patients_exposed_table"
  base <- withheld_base()
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(withheld_reference_slot(base, slot)), slot),
    list(list(table = slot, part = "ci_lower",
              keys = c(factor = "cvc", measure = "mean_days"))))
  withheld_table <- withheld_reference_join(ds, slot)
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    patients_exposed_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-patients-exposed")

  for (column in c("pooled_days", "q1_days", "q2_days", "q3_days",
                   "pooled_exp", "q1_exp", "q2_exp", "q3_exp")) {
    expect_equal(
      length(grep("withholds", cell_footnotes(tbl, column), fixed = TRUE)),
      0L, info = column)
  }
})

# Under the display that drops the confidence intervals — the report's
# default off — a mark naming only the pooled interval withholds a bound no
# cell shows: the standing Pooled
# figure prints unnoted. The interval belongs to the Pooled column, so a
# mark of it answered the column while the chunk read the interval parts
# whatever the configuration printed.
test_that("the Partner incidence-density table leaves a mark of the dropped
           pooled interval alone", {
  merged <- withheld_base()
  ds <- withheld_dataset_with_marks(
    list(incidence_density_rate_table = withheld_reference_slot(
      merged, "incidence_density_rate_table")),
    list(list(table = "incidence_density_rate_table", part = "ci_lower",
              keys = c(inf = "nec"))))
  withheld_table <- withheld_reference_join(
    ds, "incidence_density_rate_table")
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    incidence_density_rate_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-incidence-density-rates")

  # The Pooled figure of the marked row stands and prints unnoted: the mark
  # names only the interval the configuration does not print.
  expect_false(is.na(withheld_table$pooled_ref[7]))
  for (column in c(header_en$pooled, header_en$q1, header_en$q2,
                   header_en$q3)) {
    expect_equal(
      length(grep("withholds", cell_footnotes(tbl, column), fixed = TRUE)),
      0L, info = column)
  }
})

# The same mark under the configuration that prints the pooled interval:
# the bound the mark withholds belongs to the Pooled column, so that column
# of the marked row stands noted. This pins the other half of the filter —
# a part the configuration prints is still read.
test_that("the Partner incidence-density table notes the cell of a withheld
           pooled interval where that interval prints", {
  merged <- withheld_base()
  ds <- withheld_dataset_with_marks(
    list(incidence_density_rate_table = withheld_reference_slot(
      merged, "incidence_density_rate_table")),
    list(list(table = "incidence_density_rate_table", part = "ci_lower",
              keys = c(inf = "nec"))))
  withheld_table <- withheld_reference_join(
    ds, "incidence_density_rate_table")
  tbl <- render_case("Partner-Report", "pooled", "benchmark_data", list(
    incidence_density_rate_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-incidence-density-rates")

  note <- "The reference dataset withholds this figure."
  fn <- cell_footnotes(tbl, header_en$pooled)
  expect_equal(unname(fn[["7"]]), note)
})
