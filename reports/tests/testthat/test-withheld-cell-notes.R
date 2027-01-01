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
  # At this fixture size every department rate is sparse-data, so the column
  # also carries the department's own notes on the same rows; the withheld
  # note is found by its text, and its row read off the footnote's label.
  expect_equal(names(fn)[fn == note], "1")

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

# A withheld quartile keeps its interval's bounds in its row: at the stored
# base the order-statistic interval is open below and stands above, and the
# interval belongs to the blanked figure, so it must not attach to the em
# dash the cell shows, while the configuration prints intervals for the
# quartiles that stand.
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
  expect_false(is.na(withheld_table$q1_ci_upper_ref[1]))
  expect_true(withheld_table$q1_ci_lower_open_ref[1])
  tbl <- render_case("Partner-Report", "quartiles", "benchmark_data", list(
    incidence_density_rate_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-incidence-density-rates")

  note <- "The reference dataset withholds this figure."
  fn <- cell_footnotes(tbl, header_en$q1)
  expect_equal(names(fn)[fn == note], "1")
  q_cells <- body_cells(tbl, header_en$q1)
  expect_false(grepl("(", q_cells[[1]], fixed = TRUE))
  # The `hap` row stands with its bounds in the fixture and prints its
  # interval under the same configuration.
  expect_match(q_cells[[6]], "\\(", label = "the standing hap row")
})

# The same wiring for the three tables that join the reference block as the
# incidence table does, each read by the key columns the engine names for its
# slot (`.withheld_key_columns` in neoipcr's R/calc-api.R), on benchmark
# tables the loader joins as the tests run. The marks
# name the engine's own grid rows — the device table's first quartile of the
# ventilator-support row, the surgery table's share of the abdominal group,
# the risk table's first quartile of the Access row, whose data position the
# chunk's group order moves apart from the display position — and `at` is that
# row's position in the grid the marked benchmark hands the chunk.
# gt keys a cell footnote by the column's name in the data, never by its
# label, and the tables differ in which name they print under: the device and
# risk chunks rename the joined reference columns to the header text before
# `gt()`, while the surgery chunk prints under the internal measure names,
# which two spanners make necessary because its share and operations measures
# share every header text. Each case therefore names the columns to read:
# `q1_column` where the marked measure's note stands, and `other_columns` on
# which no note may stand.
rate_cell_cases <- list(
  list(label = "tbl-device-associated-incidence-density-rates",
       slot = "dev_ass_incidence_density_rate_table", key = "dev",
       mark = "vs", at = "3", bounds = "_ref",
       q1_column = header_en$q1,
       other_columns = c(header_en$pooled, header_en$q2, header_en$q3,
                         header_en$count)),
  list(label = "tbl-surgical-procedure-rates", slot = "surgery_rate_table",
        key = "pro_cat", mark = "abdominal_surgery", at = "5",
        # The surgery slot's measure names carry their family token, so this
        # table's mark stands apart from the plain rate shape.
        mark_part = "q1_share",
        marked_column = "q1_share_ref", plain_column = "pooled_share_ref",
        bounds = "_share_ref",
        q1_column = "q1",
        # The reference columns of both measures, the department's own
        # columns, and in particular the operations measure's own first
        # quartile: the mark names one cell of the share measure alone.
        other_columns = c("pooled_ref", "q2", "q3", "pooled", "count_share",
                          "count_operations", "pooled_operations",
                          "pooled_ref_operations", "q1_ref_operations",
                          "q2_ref_operations", "q3_ref_operations")),
  list(label = "tbl-risk-density-rates", slot = "usage_density_rate_table",
       key = "factor", mark = "a", at = "7",
       q1_column = header_en$q1,
       other_columns = c(header_en$pooled, header_en$q2, header_en$q3,
                         header_en$count)))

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
    # The columns of the operations' quartiles print only where a row has one.
    if (identical(case$slot, "surgery_rate_table")) {
      withheld_row$q1_operations_ref[1] <- 1.5
    }

    tbl <- render_case("Partner-Report", "quartiles", "benchmark_data",
      c(stats::setNames(list(withheld_row), case$slot),
        list(dataset_names = c("own", "ref"),
             withheld = list(ref = ds$withheld))),
      label = case$label)

    note <- "The reference dataset withholds this figure."
    fn <- cell_footnotes(tbl, case$q1_column)
    # The department's own notes share the map's rows at this fixture size,
    # so the withheld note is located by its text and read at its label.
    expect_equal(names(fn)[fn == note], case$at,
                 info = case$slot)

    # The row's other reference measures print unnoted: the mark names only
    # the mark's own measure, and the department's own columns stand apart.
    for (column in case$other_columns) {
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

# The surgery table splices the reference pooled interval over a rows mask
# that names the figure beside its two bounds: a keyed mark of one row's
# pooled share blanks that row's figure, and the row must print the bare
# dash — an interval merged over the missing figure would stand for a
# number the report never shows. The stored row carries no interval (the
# slot gives a zero share no bounds), so the case stands closed bounds on
# every row itself: the state the mask answers for. Without the figure
# clause in the mask the marked row prints the dash and the standing
# interval beside it.
test_that("the Partner surgical-procedure-rates table prints no pooled
           interval on the row whose reference pooled figure is withheld", {
  note <- "The reference dataset withholds this figure."
  slot <- "surgery_rate_table"
  base <- withheld_base()
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(withheld_reference_slot(base, slot)), slot),
    list(list(table = slot, part = "pooled_share",
              keys = c(pro_cat = "abdominal_surgery"))))
  withheld_table <- withheld_reference_join(ds, slot)
  expect_true(is.na(withheld_table$pooled_share_ref[5]))
  # Bounds stand on every row, the marked one included: they are the state
  # the mask answers for.
  withheld_table$ci_lower_share_ref <- 1.0
  withheld_table$ci_upper_share_ref <- 2.0
  tbl <- render_case("Partner-Report", "pooled", "benchmark_data", list(
    surgery_rate_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-surgical-procedure-rates")

  fn <- cell_footnotes(tbl, "pooled_ref")
  expect_equal(names(fn)[fn == note], "5")
  expect_equal(
    length(grep("withholds", cell_footnotes(tbl, "pooled_ref_operations"),
                fixed = TRUE)), 0L)
  # The first column under the Pooled header is the reference's share, the
  # department's own standing under "Rate": the marked row prints the bare
  # dash, and every row that keeps its figure prints the merged interval the
  # standing bounds give.
  cells <- body_cells(tbl, header_en$pooled, 1L)
  expect_equal(cells[[5]], "\u2014", info = cells[[5]])
  standing <- which(!is.na(withheld_table$pooled_share_ref))
  standing <- standing[standing != 5L]
  expect_true(length(standing) > 0L)
  expect_true(all(grepl("(", cells[standing], fixed = TRUE)),
              info = paste(cells[standing], collapse = " | "))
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
  expect_equal(names(fn)[fn == note], "6")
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
  expect_false(is.na(withheld_table$q1_ci_upper_ref[6]))
  expect_true(withheld_table$q1_ci_lower_open_ref[6])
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

# The chunk's own-side readings are position vectors into the table the
# arrangement has already moved: the sparse-data footnote on the count
# column and the merged interval of the department's own rate. A stored
# department dataset carries a sparse row — a small count is ordinary
# collected data — and leaves the rate of a row without tested infections
# blank; both readings must follow the arrangement to the row they speak
# for, the way the reference note above does.

test_that("the Partner resistance-test table notes the sparse count on the
           arranged row", {
  slot <- "resistance_test_rate_table"
  base <- withheld_base()
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(withheld_reference_slot(base, slot)), slot), list())
  joined <- withheld_reference_join(ds, slot)
  joined <- joined[c(1L, 2L, 4L, 6L, 7L, 3L, 5L), ]
  # The stored sparse row: the MRSA row stands fourth in this stored order
  # and the arrangement moves it sixth. The report reads the engine's
  # sparse-data flag, so the shape a department with one small-count row
  # carries is provisioned outright: counts above the threshold with the
  # flag clear, this row's count below it and the flag set, as the engine
  # emits them together.
  joined$n_own <- 20L
  joined$n_own[4L] <- 12L
  joined$sparse_data_own <- rep(FALSE, nrow(joined))
  joined$sparse_data_own[4L] <- TRUE
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    resistance_test_rate_table = joined,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-resistance-test-rate")

  fn <- cell_footnotes(tbl, header_en$count)
  expect_equal(names(fn), "6")
  expect_match(unname(fn[[1]]), "fewer than 16 independent infectious agents",
               fixed = TRUE)
})

test_that("the Partner resistance-test table merges the department's rate
           interval on the arranged rows", {
  slot <- "resistance_test_rate_table"
  base <- withheld_base()
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(withheld_reference_slot(base, slot)), slot), list())
  joined <- withheld_reference_join(ds, slot)
  # The grid's two rows without tested infections already print a blank
  # rate (positions 5 and 7 in the fixed grid), which the arrangement
  # returns to fifth and seventh in display order. The stored order below
  # carries them first, so the pre-arrange position vector no longer lines
  # up with the arranged rows: the merge must follow the arrangement.
  expect_equal(which(is.na(joined$pooled_own)), c(5L, 7L))
  # The department rows whose own interval stands are read as non-sparse
  # here, as a department with sound counts carries them: the engine's
  # sparse-data flag withholds the interval of the rate it flags, and the
  # fixture's every row is flagged at its collection size.
  joined$sparse_data_own <- is.na(joined$ci_lower_own)
  joined <- joined[c(5L, 7L, 1L, 2L, 3L, 4L, 6L), ]
  tbl <- render_case("Partner-Report", "rate", "benchmark_data", list(
    resistance_test_rate_table = joined,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-resistance-test-rate")

  rate_cells <- body_cells(tbl, header_en$rate)
  # The blank rows stand fifth and seventh in display order: a bare dash,
  # never an interval around the dash. A position vector from `tbl_data`
  # would merge the interval onto these two instead of onto the two first
  # rows, which stand in the pre-arrange positions those blanks held.
  expect_false(grepl("(", rate_cells[[5]], fixed = TRUE))
  expect_false(grepl("(", rate_cells[[7]], fixed = TRUE))
  # And the two standing rows that the blanks vacated in the stored order
  # keep their intervals.
  expect_match(rate_cells[[1]], "\\(", label = "the standing first row")
  expect_match(rate_cells[[2]], "\\(", label = "the standing second row")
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
# (`testing_infection_types` in neoipcr's R/calc-rates.R):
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
  bsi_note <- paste("The form currently does not record whether a blood culture",
                    "was taken, so the share takes every episode, clinical sepsis",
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
# that prints the intervals: at the stored base the first quartile's
# interval is open below and stands above; the standing bound belongs to
# the blanked quartile and may not attach to its em dash, while the same cell
# prints its interval where no mark covers the quartile.
test_that("the Partner detection table prints no interval for a withheld
           reference quartile", {
  slot <- "infectious_agent_detection_rate_per_inf_type_table"
  base <- withheld_base("bsi")
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(withheld_reference_slot(base, slot)), slot),
    list(list(table = slot, part = "q1", keys = c(inf = "hap"))))
  withheld_table <- withheld_reference_join(ds, slot)
  expect_true(is.na(withheld_table$q1_ref[2]))
  expect_false(is.na(withheld_table$q1_ci_upper_ref[2]))
  expect_true(withheld_table$q1_ci_lower_open_ref[2])
  tbl <- render_case("Partner-Report", "quartiles", "benchmark_data", list(
    infectious_agent_detection_rate_per_inf_type_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-infectious-agent-detection-rate")

  note <- "The reference dataset withholds this figure."
  fn <- cell_footnotes(tbl, header_en$q1)
  expect_equal(names(fn)[fn == note], "2")
  expect_false(grepl("(", body_cells(tbl, header_en$q1)[[2]], fixed = TRUE))
  unmarked <- render_case(
    "Partner-Report", "quartiles", "benchmark_data",
    c(base$benchmark[slot], list(dataset_names = c("own", "ref"))),
    label = "tbl-infectious-agent-detection-rate")
  expect_match(body_cells(unmarked, header_en$q1)[[2]], "\\(")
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

  # The fixture carries the marked second quartile's bounds: the standing
  # first quartile of the CVC exposed share prints its interval around its
  # figure, while the blanked quartile of that share may print none of them.
  # The mean-days section prints the intervals the reference stores for its
  # quartiles: the stored base gives a second quartile only to the CVC and
  # the ventilator-inhibitor factors, each with an open order-statistic
  # interval, so exactly those two cells carry one — unmarked, as the mark
  # names the exposed share alone.
  q2_cells <- body_cells(tbl, header_en$q2, 1L)
  expect_false(grepl("(", q2_cells[[1]], fixed = TRUE))
  expect_match(body_cells(tbl, header_en$q1, 1L)[[1]], "\\(",
               label = "the standing first quartile of the CVC factor")
  expect_equal(
    sum(grepl("(", body_cells(tbl, header_en$q2, 2L), fixed = TRUE)), 2L)
  expect_equal(names(fn)[fn == note], "1")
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
  # The stored reference answers the CVC exposed share with no interval at
  # all, so this case pins the note on the blanked figure, not a dropped
  # interval; the standing interval of a Pooled figure is the incidence
  # table's case above.
  expect_true(withheld_table$no_interval_ref[1])
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    patients_exposed_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-patients-exposed")

  note <- "The reference dataset withholds this figure."
  fn <- cell_footnotes(tbl, "pooled_exp")
  expect_equal(names(fn)[fn == note], "1")
  # The other measure of the factor, and the same measure of the other
  # factor, print unnoted: the mark names one factor and one measure.
  for (column in c("pooled_days", "q1_exp", "q2_exp", "q3_exp",
                   "q1_days", "q2_days", "q3_days")) {
    expect_equal(
      length(grep("withholds", cell_footnotes(tbl, column), fixed = TRUE)),
      0L, info = column)
  }
})

# The mean days print merged quartile intervals as the exposed share does:
# a mark of one of their bounds keyed to a factor and the mean days removes
# that cell's interval — the text needs the standing bound where the store
# does not mark the side open — and the cell of the figure that keeps
# printing stands noted. The stored fixture stands the CVC row's first
# mean-days quartile with its figure, so the mark's blank of the upper
# bound is the only change the case reads.
test_that("the Partner patients-exposed table footnotes the mean-days
           quartile of a factor whose reference interval bound is withheld", {
  note <- "The reference dataset withholds this figure."
  slot <- "patients_exposed_table"
  base <- withheld_base()
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(withheld_reference_slot(base, slot)), slot),
    list(list(table = slot, part = "q1_ci_upper",
              keys = c(factor = "cvc", measure = "mean_days"))))
  withheld_table <- withheld_reference_join(ds, slot)
  marked <- which(withheld_table$factor == "cvc" &
                  withheld_table$measure == "mean_days")
  expect_true(is.na(withheld_table$q1_ci_upper_ref[marked]))
  tbl <- render_case("Partner-Report", "quartiles", "benchmark_data", list(
    patients_exposed_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-patients-exposed")

  fn <- cell_footnotes(tbl, "q1_days")
  expect_equal(names(fn)[fn == note], "1")
  # The marked cell prints its figure without the interval the blanked
  # upper bound left without text; the exposed share's first quartile of
  # the same row is a different measure and prints untouched.
  days_cells <- body_cells(tbl, header_en$q1, 2L)
  expect_false(grepl("(", days_cells[[1]], fixed = TRUE),
               info = days_cells[[1]])
  # The cell is the figure alone, not a blank: an em dash here would mean
  # the figure itself stopped printing, and the assertion above would pass
  # on the blank without reading the case the comment describes.
  expect_false(days_cells[[1]] == "\u2014", info = days_cells[[1]])
  # The bound names the mean days alone: neither the exposed share's
  # columns nor the other mean-days columns stand noted.
  for (column in c("pooled_exp", "q1_exp", "q2_exp", "q3_exp",
                   "pooled_days", "q2_days", "q3_days")) {
    expect_equal(
      length(grep("withholds", cell_footnotes(tbl, column), fixed = TRUE)),
      0L, info = column)
  }
})

# The antibiotic table's ungrouped substance row stands with a missing
# `atc5_group`: its value is the row's ATC5 metadata
# (`get_antibiotic_utilization_table()` in neoipcr's R/calc-tables.R), and the
# join that merged the two datasets matches NA keys (`na_matches = "na"` in
# `get_benchmark_data()`, neoipcr's
# R/calc-api.R), so the row is present in the real joined table. A withheld mark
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

  bsi_note <- paste("The form currently does not record whether a blood culture",
                    "was taken, so the share takes every episode, clinical sepsis",
                    "included, and the row has no share tested.")
  fn <- cell_footnotes(tbl, "tested_pooled_ref")
  expect_equal(length(grep(bsi_note, fn, fixed = TRUE)), 1L)
  expect_equal(length(grep("withholds", fn, fixed = TRUE)), 0L)
})

# The Pooled mean days print no interval even for the reference: their
# bounds stand missing in the stored data and the chunk drops them
# (`get_patients_exposed_table()` in neoipcr's R/calc-tables.R); the mean days'
# quartiles do print intervals wherever the configuration prints intervals,
# as the mean-days quartile test above shows. A mark naming only the Pooled
# interval of a mean-days row therefore withholds a figure no cell shows,
# and the standing quartiles and pooled figure of that row's mean days
# print unnoted.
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
  expect_equal(names(fn)[fn == note], "7")
})

# A withheld bound takes the whole interval out, never its half: a standing
# bound beside the figure could let a reader narrow the withheld one, which
# depends on the interval method. The marks below blank one bound of one
# interval each and pin that the cell shows the figure alone, noted, while
# the other intervals of the row print. Quartile bounds are marked per
# quartile — first, second and third each — so no quartile's gate can drop
# its bound unnoticed.
test_that("the Partner incidence-density table drops the interval of a
           withheld bound, per quartile and pooled", {
  slot <- "incidence_density_rate_table"
  merged <- withheld_base()
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(withheld_reference_slot(merged, slot)), slot),
    lapply(c("ci_upper", "q1_ci_lower", "q2_ci_upper", "q3_ci_upper"),
           function(part) {
             list(table = slot, part = part, keys = c(inf = "si"))
           }))
  withheld_table <- withheld_reference_join(ds, slot)
  # In this reference copy every marked quartile bound is an open side with
  # no value to blank, so the test's own copy stands the quartile bounds, as
  # the device block's copy does, and re-blanks the marked bounds as the
  # engine's blanking leaves them. The state the merge gate reads: each
  # marked bound blank where its interval's other parts stand.
  withheld_table <- withheld_stand_quartiles(withheld_table, "_ref")
  withheld_table$q1_ci_lower_ref[1] <- NA_real_
  withheld_table$q2_ci_upper_ref[1] <- NA_real_
  withheld_table$q3_ci_upper_ref[1] <- NA_real_
  expect_true(is.na(withheld_table$ci_upper_ref[1]))
  expect_false(is.na(withheld_table$ci_lower_ref[1]))
  expect_true(is.na(withheld_table$q1_ci_lower_ref[1]))
  expect_true(is.na(withheld_table$q2_ci_upper_ref[1]))
  expect_true(is.na(withheld_table$q3_ci_upper_ref[1]))
  expect_false(is.na(withheld_table$q3_ci_lower_ref[1]))
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    incidence_density_rate_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-incidence-density-rates")

  note <- "The reference dataset withholds this figure."
  for (column in c(header_en$pooled, header_en$q1, header_en$q2,
                   header_en$q3)) {
    # The marked row shows its figure alone, with the note; the standing
    # `hap` row shows its full interval in every column.
    fn <- cell_footnotes(tbl, column)
    expect_equal(names(fn)[fn == note], "1",
                 info = column)
    expect_false(grepl("(", body_cells(tbl, column)[[1]], fixed = TRUE),
                 label = column)
    expect_true(grepl("(", body_cells(tbl, column)[[6]], fixed = TRUE),
                label = column)
  }
})

# The device-associated table stores no reference quartiles, so the marks
# of its second quartile's upper bound reach the chunk through the tests'
# own copy, standing quartiles and bounds filled in as the helper fills
# them and the marked bound left blank as the engine leaves it. The pooled
# mark blanks the stored bound through the engine itself.
test_that("the Partner device-associated table drops the second quartile's
           interval of a withheld bound", {
  slot <- "dev_ass_incidence_density_rate_table"
  base <- withheld_base()
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(withheld_reference_slot(base, slot)), slot),
    list(list(table = slot, part = "ci_upper", keys = c(dev = "vs")),
         list(table = slot, part = "q2_ci_upper", keys = c(dev = "vs"))))
  withheld_table <- withheld_reference_join(ds, slot)
  expect_true(is.na(withheld_table$ci_upper_ref[3]))
  withheld_table <- withheld_stand_quartiles(withheld_table, "_ref")
  # The marked bound stands blank as the engine's blanking leaves it while
  # its quartile's figure and lower bound print.
  withheld_table$q2_ci_upper_ref[3] <- NA_real_
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    dev_ass_incidence_density_rate_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-device-associated-incidence-density-rates")

  note <- "The reference dataset withholds this figure."
  for (column in c(header_en$pooled, header_en$q2)) {
    fn <- cell_footnotes(tbl, column)
    expect_equal(names(fn)[fn == note], "3",
                 info = column)
    expect_false(grepl("(", body_cells(tbl, column)[[3]], fixed = TRUE),
                 label = column)
  }
  for (column in c(header_en$q1, header_en$q3)) {
    expect_true(grepl("(", body_cells(tbl, column)[[3]], fixed = TRUE),
                info = column)
  }
})

# The device table read through the same coordinate as its second
# quartile's bound, but marking the quartile figure itself: the interval
# stands on the figure too, and the bounds the engine left standing stay
# hidden with it.
test_that("the Partner device-associated table prints no interval for a
           withheld second quartile", {
  slot <- "dev_ass_incidence_density_rate_table"
  base <- withheld_base()
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(withheld_reference_slot(base, slot)), slot),
    list(list(table = slot, part = "q2", keys = c(dev = "vs"))))
  withheld_table <- withheld_reference_join(ds, slot)
  withheld_table <- withheld_stand_quartiles(withheld_table, "_ref",
                                            skip_part = "q2", skip_row = 3L)
  expect_true(is.na(withheld_table$q2_ref[3]))
  expect_false(is.na(withheld_table$q2_ci_lower_ref[3]))
  tbl <- render_case("Partner-Report", "quartiles", "benchmark_data", list(
    dev_ass_incidence_density_rate_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-device-associated-incidence-density-rates")

  note <- "The reference dataset withholds this figure."
  expect_equal(unname(cell_footnotes(tbl, header_en$q2)[["3"]]), note)
  expect_false(grepl("(", body_cells(tbl, header_en$q2)[[3]], fixed = TRUE))
  for (column in c(header_en$q1, header_en$q3)) {
    expect_true(grepl("(", body_cells(tbl, column)[[3]], fixed = TRUE),
                info = column)
  }
})

# The antibiotic table's standing quartiles come from the helper as in the
# quartile test above; both bounds of the second quartile stand blank on
# the marked substance row, whose quartile figure prints.
test_that("the Partner antibiotic-utilization table drops the interval of
           withheld quartile bounds", {
  slot <- "antibiotic_utilization_table"
  base <- withheld_base()
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(withheld_reference_slot(base, slot)), slot),
    list(list(table = slot, part = "q2_ci_upper",
              keys = c(row_id = "J01CF04", atc5_group = "J01CF"))))
  withheld_table <- withheld_reference_join(ds, slot)
  withheld_table <- withheld_stand_quartiles(withheld_table, "_ref")
  # The marked upper bound stands blank as the engine's blanking leaves it
  # while the figure and the lower bound print: the state a bound-blind
  # gate would print as a half interval.
  withheld_table$q2_ci_upper_ref[2] <- NA_real_
  expect_false(is.na(withheld_table$q2_ref[2]))
  tbl <- render_case("Partner-Report", "quartiles", "benchmark_data", list(
    antibiotic_utilization_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-antibiotic-utilization")

  note <- "The reference dataset withholds this figure."
  fn <- cell_footnotes(tbl, header_en$q2)
  expect_equal(names(fn)[fn == note], "2")
  expect_false(grepl("(", body_cells(tbl, header_en$q2)[[2]], fixed = TRUE))
  for (column in c(header_en$q1, header_en$q3)) {
    expect_true(grepl("(", body_cells(tbl, column)[[2]], fixed = TRUE),
                info = column)
  }
})

# The resistance-test and detection tables store their quartiles and
# bounds, so their marks reach the chunk through the engine. The
# resistance-test row arrives in the stored order the quartile test above
# arranges, and the marks stand on the interval parts beside the standing
# figures: the first quartile's interval is open below and stands above in
# the stored base, so its standing upper bound carries the mark. This
# reference copy answers the resistance-test Pooled column with no interval
# in any row, so only the first quartile's bound is marked here; a Pooled
# bound taken from a column that prints its interval is pinned by the
# detection table's withheld-bound case below.
test_that("the Partner resistance-test table drops the interval of a
           withheld bound", {
  slot <- "resistance_test_rate_table"
  base <- withheld_base()
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(withheld_reference_slot(base, slot)), slot),
    list(list(table = slot, part = "q1_ci_upper",
              keys = c(cond = "routine", abr = "mrsa"))))
  withheld_table <- withheld_reference_join(ds, slot)
  expect_true(is.na(withheld_table$q1_ci_upper_ref[6]))
  expect_true(withheld_table$q1_ci_lower_open_ref[6])
  expect_true(withheld_table$no_interval_ref[6])
  withheld_table <- withheld_table[c(1L, 2L, 4L, 6L, 7L, 3L, 5L), ]
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    resistance_test_rate_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-resistance-test-rate")

  note <- "The reference dataset withholds this figure."
  fn <- cell_footnotes(tbl, header_en$q1)
  expect_equal(names(fn)[fn == note], "6")
  expect_false(grepl("(", body_cells(tbl, header_en$q1)[[6]], fixed = TRUE))
  expect_true(any(grepl("(", body_cells(tbl, header_en$q1), fixed = TRUE)))
})

test_that("the Partner detection table drops the interval of a withheld
           bound", {
  slot <- "infectious_agent_detection_rate_per_inf_type_table"
  base <- withheld_base("bsi")
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(withheld_reference_slot(base, slot)), slot),
    lapply(c("ci_upper", "q1_ci_upper"), function(part) {
      list(table = slot, part = part, keys = c(inf = "hap"))
    }))
  withheld_table <- withheld_reference_join(ds, slot)
  expect_true(is.na(withheld_table$ci_upper_ref[2]))
  expect_false(is.na(withheld_table$ci_lower_ref[2]))
  expect_true(is.na(withheld_table$q1_ci_upper_ref[2]))
  expect_true(withheld_table$q1_ci_lower_open_ref[2])
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    infectious_agent_detection_rate_per_inf_type_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-infectious-agent-detection-rate")

  # The marked row shows its figure alone, noted, in both columns, where the
  # table without the marks prints both intervals.
  unmarked <- render_case(
    "Partner-Report", "all", "benchmark_data",
    c(base$benchmark[slot], list(dataset_names = c("own", "ref"))),
    label = "tbl-infectious-agent-detection-rate")
  note <- "The reference dataset withholds this figure."
  for (column in c(header_en$pooled, header_en$q1)) {
    fn <- cell_footnotes(tbl, column)
    expect_equal(names(fn)[fn == note], "2",
                 info = column)
    expect_false(grepl("(", body_cells(tbl, column)[[2]], fixed = TRUE),
                 label = column)
    expect_match(body_cells(unmarked, column)[[2]], "\\(", label = column)
  }
})

# The share set prints beside the rate's under the same leaf headers, so its
# columns carry their internal names into the notes; the mark names one
# share, and the rate columns of the same row must stand unnoted.
test_that("the Partner antibiotic-utilization table footnotes the share of a
           withheld reference figure on one row", {
  slot <- "antibiotic_utilization_table"
  base <- withheld_base()
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(withheld_reference_slot(base, slot)), slot),
    list(list(table = slot, part = "pooled_share",
              keys = c(row_id = "J01CF04", atc5_group = "J01CF"))))
  withheld_table <- withheld_reference_join(ds, slot)
  expect_true(is.na(withheld_table$pooled_share_ref[2]))
  expect_false(is.na(withheld_table$pooled_ref[2]))
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    antibiotic_utilization_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-antibiotic-utilization")

  note <- "The reference dataset withholds this figure."
  share_note <- "Its uncertainty cannot be estimated from the data."
  fn <- cell_footnotes(tbl, "share_pooled")
  expect_equal(names(fn)[fn == note], "2")
  # The mark blanks the share figure on row 2 alone, so the share's own
  # no-interval note stands on the four rows that keep their stored figure
  # and its stored flag; the marked row carries the withheld note alone.
  expect_equal(names(fn)[fn == share_note], c("1", "3", "4", "5"))
  expect_equal(length(fn), 5L)
  # The mark names only the share: the rate set's columns print unnoted.
  for (column in c(header_en$pooled, header_en$q1, header_en$q2,
                   header_en$q3)) {
    expect_equal(
      length(grep("withholds", cell_footnotes(tbl, column), fixed = TRUE)),
      0L, info = column)
  }
})

# The same wiring for the share set's remaining measures: a keyed mark of
# each quartile share, and of either bound of the pooled share under the
# display that prints those bounds — the interval parts of a measure the
# table prints, unlike its quartile counterpart.
share_cell_cases <- list(
  list(part = "q1_share", column = "share_q1", display = "none"),
  list(part = "q2_share", column = "share_q2", display = "none"),
  list(part = "q3_share", column = "share_q3", display = "none"),
  list(part = "ci_lower_share", column = "share_pooled", display = "pooled"),
  list(part = "ci_upper_share", column = "share_pooled", display = "pooled"))

test_that("the Partner antibiotic-utilization table footnotes each share
           measure of a withheld reference figure on one row", {
  note <- "The reference dataset withholds this figure."
  long_note <- paste0("Its uncertainty cannot be estimated from the data, ",
                      "so it has no confidence interval.")
  slot <- "antibiotic_utilization_table"
  base <- withheld_base()
  for (case in share_cell_cases) {
    ds <- withheld_dataset_with_marks(
      stats::setNames(list(withheld_reference_slot(base, slot)), slot),
      list(list(table = slot, part = case$part,
                keys = c(row_id = "J01CF04", atc5_group = "J01CF"))))
    withheld_table <- withheld_reference_join(ds, slot)
    if (startsWith(case$part, "ci_")) {
      # The mark removes the bound and leaves the row's share figure
      # standing; the base stores the share's no-interval and sparse
      # flags TRUE in every row, so the cell would take the share's own
      # note beside the withheld one. Clearing the marked row's flags
      # leaves the withheld note alone there.
      withheld_table$no_interval_share_ref[2] <- FALSE
      withheld_table$sparse_data_share_ref[2] <- FALSE
    }
    expect_true(is.na(withheld_table[[paste0(case$part, "_ref")]][2]),
                info = case$part)
    expect_false(is.na(withheld_table$pooled_ref[2]))
    tbl <- render_case("Partner-Report", case$display, "benchmark_data", list(
      antibiotic_utilization_table = withheld_table,
      dataset_names = c("own", "ref"),
      withheld = list(ref = ds$withheld)),
      label = "tbl-antibiotic-utilization")
    fn <- cell_footnotes(tbl, case$column)
    expect_equal(names(fn)[fn == note], "2", info = case$part)
    if (startsWith(case$part, "ci_")) {
      # The rows the mark leaves standing keep their stored no-interval
      # flag, so the share's own note stands beside each figure; the
      # marked row carries the withheld note alone.
      expect_equal(names(fn)[fn == long_note], c("1", "3", "4", "5"),
                   info = case$part)
      expect_equal(length(fn), 5L, info = case$part)
    } else {
      expect_equal(length(fn), 1L, info = case$part)
    }
    # The mark names only the share: the rate set's columns print unnoted.
    for (column in c(header_en$pooled, header_en$q1, header_en$q2,
                     header_en$q3)) {
      expect_equal(
        length(grep("withholds", cell_footnotes(tbl, column), fixed = TRUE)),
        0L, info = paste(case$part, column))
    }
  }
})

# Under the display that drops the intervals, a keyed mark of one of the
# pooled share's bounds names a bound no cell shows: the cell of the
# standing share prints unnoted, as the rate cells do under the same mark.
test_that("the Partner antibiotic-utilization table leaves a keyed mark of a
           dropped pooled share interval unnoted", {
  slot <- "antibiotic_utilization_table"
  base <- withheld_base()
  for (part in c("ci_lower_share", "ci_upper_share")) {
    ds <- withheld_dataset_with_marks(
      stats::setNames(list(withheld_reference_slot(base, slot)), slot),
      list(list(table = slot, part = part,
                keys = c(row_id = "J01CF04", atc5_group = "J01CF"))))
    withheld_table <- withheld_reference_join(ds, slot)
    tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
      antibiotic_utilization_table = withheld_table,
      dataset_names = c("own", "ref"),
      withheld = list(ref = ds$withheld)),
      label = "tbl-antibiotic-utilization")
    expect_equal(
      length(grep("withholds", cell_footnotes(tbl, "share_pooled"),
                  fixed = TRUE)), 0L, info = part)
  }
})

# The merged share interval is what the bound's mark removes on its row.
# The stored fixture leaves the share bounds blank in every row and the
# helper stands quartile bounds only, so the unmarked rows take standing
# bounds by direct write while the marked row keeps the blank its mark
# leaves. The marked cell prints the share alone, noted; the standing cells
# print the merged interval unnoted.
test_that("the Partner antibiotic-utilization table withholds the share
           interval on the marked row and prints it on the standing ones", {
  slot <- "antibiotic_utilization_table"
  base <- withheld_base()
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(withheld_reference_slot(base, slot)), slot),
    list(list(table = slot, part = "ci_lower_share",
              keys = c(row_id = "J01CF04", atc5_group = "J01CF"))))
  withheld_table <- withheld_reference_join(ds, slot)
  for (row in seq_len(nrow(withheld_table)))
    if (row != 2L) {
      withheld_table$ci_lower_share_ref[row] <- 96.0
      withheld_table$ci_upper_share_ref[row] <- 99.0
    }
  # The standing rows take bounds by the direct writes and the marked row
  # keeps the blank its mark leaves. The base stores the share's
  # no-interval and sparse flags TRUE in every row, so the flags would
  # note the standing shares beside their intervals and the marked one
  # under the withheld note; the flags go, and the withheld note stands
  # alone on the table.
  withheld_table$no_interval_share_ref[] <- FALSE
  withheld_table$sparse_data_share_ref[] <- FALSE
  tbl <- render_case("Partner-Report", "pooled", "benchmark_data", list(
    antibiotic_utilization_table = withheld_table,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-antibiotic-utilization")
  cells <- body_cells(tbl, header_en$pooled, 2L)
  expect_true(all(grepl("(", cells[-2], fixed = TRUE)),
              info = paste(cells[-2], collapse = " | "))
  expect_false(grepl("(", cells[[2]], fixed = TRUE))
  fn <- cell_footnotes(tbl, "share_pooled")
  expect_equal(names(fn), "2")
})

# The share quartiles print merged intervals in the printed columns: a
# keyed mark of one of their bounds removes the merged interval of that
# cell, a part of the interval that column prints, and the cell stands
# noted just as the rate's cells do under a bound mark.
# The stored fixture holds these quartiles open on every side, where the
# open limit pre-empts the bound column, so the case stands closed bounds
# with the helper and puts the mark's blank back on the marked cell.
share_quartile_bound_cases <- list(
  list(part = "q1_ci_lower_share", column = "share_q1", bound = 1L),
  list(part = "q3_ci_upper_share", column = "share_q3", bound = 3L))

test_that("the Partner antibiotic-utilization table footnotes the share
           quartile of a row whose reference interval bound is withheld", {
  note <- "The reference dataset withholds this figure."
  slot <- "antibiotic_utilization_table"
  base <- withheld_base()
  for (case in share_quartile_bound_cases) {
    ds <- withheld_dataset_with_marks(
      stats::setNames(list(withheld_reference_slot(base, slot)), slot),
      list(list(table = slot, part = case$part,
                keys = c(row_id = "J01CF04", atc5_group = "J01CF"))))
    withheld_table <- withheld_reference_join(ds, slot)
    expect_true(is.na(withheld_table[[paste0(case$part, "_ref")]][2]),
                info = case$part)
    # The stored fixture holds the share quartiles open on every side,
    # where an open limit pre-empts the bound column beside it; the helper
    # stands closed bounds, and the marked bound of the marked row is put
    # back blank as the mark left it, so that only that cell loses the
    # merged interval the standing bounds give the others.
    withheld_table <- withheld_stand_quartiles(withheld_table, "_share_ref")
    withheld_table[[paste0(case$part, "_ref")]][2] <- NA_real_
    tbl <- render_case("Partner-Report", "quartiles", "benchmark_data", list(
      antibiotic_utilization_table = withheld_table,
      dataset_names = c("own", "ref"),
      withheld = list(ref = ds$withheld)),
      label = "tbl-antibiotic-utilization")
    fn <- cell_footnotes(tbl, case$column)
    expect_equal(names(fn), "2", info = case$part)
    expect_equal(unname(fn[[1]]), note, info = case$part)
    # The marked cell prints its figure without the interval the blanked
    # bound left without text; the standing rows print theirs.
    cells <- body_cells(tbl, header_en[[paste0("q", case$bound)]], 2L)
    expect_false(grepl("(", cells[[2]], fixed = TRUE),
                 info = paste(case$part, cells[[2]]))
    expect_true(all(grepl("(", cells[-2], fixed = TRUE)),
                info = paste(case$part, paste(cells[-2], collapse = " | ")))
    # The mark names the share alone: neither the rate set nor the other
    # share columns stand noted.
    for (column in c(header_en$pooled, header_en$q1, header_en$q2,
                     header_en$q3,
                     "share_pooled", "share_q1", "share_q2", "share_q3")) {
      if (column == case$column) next
      expect_equal(
        length(grep("withholds", cell_footnotes(tbl, column), fixed = TRUE)),
        0L, info = paste(case$part, column))
    }
  }
})
