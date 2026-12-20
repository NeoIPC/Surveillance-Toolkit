# Pins the Reference surgery table as it renders from the engine-built
# two-measure table (`helper-surgery-engine-fixtures.R`, scenario
# mixed_quartiles): each measure (the share of patients operated on, the
# operations per patient operated on) over its own "No." count, pooled figure
# and quartiles, the share carrying its intervals while the operations print
# bare, the row order the engine gives, and the no-data note where a stored
# dataset carries no slot. In this scenario the share's quartiles stand in the
# rows that show them, each interval with one side open, so every quartile
# cell prints bare; the operations show no quartiles anywhere.
#
#   Rscript reports/tests/run-report-tests.R

if (!requireNamespace("gt", quietly = TRUE)) {
  rlang::abort("gt is required to build the surgery tables these tests read")
}

test_that("the Reference surgery table renders the two measures, each over its
           own count, pooled figure and quartiles", {
  tbl <- render_case("Reference-Report", "all", "reference_data", list(
    surgery_rate_table = surgery_engine_fixtures$reference$mixed_quartiles$surgery_rate_table),
    label = "tbl-surgical-procedure-rates")

  # All nine groups of the engine's fixed factor order, overall first.
  expect_equal(as.character(tbl$`_data`$pro_cat),
               c("Overall", "Neurosurgery", "Cardiac and great-vessel surgery",
                 "Non-cardiac thoracic surgery", "Abdominal surgery",
                 "Abdominal wall surgery", "Inguinal and umbilical hernia repair",
                 "Head, neck, and upper airway surgery",
                 "Skin, soft tissue, perineal, and urogenital surgery"))

  # Two measures, each headed No. / Pooled / Q1 / Q2 / Q3 in the boxhead order.
  expect_equal(shown_labels(tbl),
               c(header_en$count_no, header_en$pooled, header_en$q1,
                 header_en$q2, header_en$q3,
                 header_en$count_no, header_en$pooled, header_en$q1,
                 header_en$q2, header_en$q3))

  # The declared fixed widths sum to 100: gt's LaTeX writer turns each width
  # into a fraction of \linewidth and never scales them up to table.width, so
  # an unused share becomes space between the columns.
  expect_equal(sum(declared_widths(tbl)), 100, tolerance = 1e-6)

  sm <- spanner_members(tbl)
  expect_equal(names(sm),
               c("Patients operated on (%)", "Operations per patient operated on"))
  expect_equal(sm[[1]], c("count_share", "pooled", "q1", "q2", "q3"))
  expect_equal(sm[[2]], c("count_operations", "pooled_operations",
                          "q1_operations", "q2_operations", "q3_operations"))

  # Each measure's count is its own Counted: the share counts the patients
  # operated on, the operations count the procedures. One patient operated on
  # in department 1 stands under two hernia procedures, so the two columns
  # differ on the overall and the hernia row; the neurosurgery row, four
  # procedures for four patients operated on, stands equal.
  expect_equal(unname(body_cells(tbl, header_en$count_no, nth = 1L)),
               c("13", "4", "0", "0", "0", "0", "9", "0", "0"))
  expect_equal(unname(body_cells(tbl, header_en$count_no, nth = 2L)),
               c("14", "4", "0", "0", "0", "0", "10", "0", "0"))

  # The share's pooled figure carries its interval wherever the engine stored
  # one; the groups without patients carry no interval, and their zero pooled
  # figure prints bare — not a pair of parentheses around substituted dashes.
  expect_equal(unname(body_cells(tbl, header_en$pooled, nth = 1L)),
               c("31.0 (14.7–51.6)", "9.5 (1.7–27.1)", "0.0", "0.0", "0.0",
                 "0.0", "21.4 (4.8–50.4)", "0.0", "0.0"))

  # The share's quartiles stand in the overall and the hernia rows, each of
  # their intervals with one side left open, so every quartile cell prints
  # bare; a merged one-sided interval would print the substitution text
  # inside the parentheses.
  dashed <- rep("—", 5)
  expect_equal(unname(body_cells(tbl, header_en$q1, nth = 1L)),
               c("16.7", dashed, "0.0", "—", "—"))
  expect_equal(unname(body_cells(tbl, header_en$q2, nth = 1L)),
               c("16.7", dashed, "16.7", "—", "—"))
  expect_equal(unname(body_cells(tbl, header_en$q3, nth = 1L)),
               c("50.0", dashed, "41.7", "—", "—"))

  # The operations block prints bare: no interval columns reach its cells.
  # This scenario shows no operations quartiles anywhere, so their cells
  # stand em-dashed wherever the row itself is shown.
  expect_equal(unname(body_cells(tbl, header_en$pooled, nth = 2L)),
               c("1.1", "1.0", rep("—", 4), "1.1", rep("—", 2)))
  expect_equal(unname(body_cells(tbl, header_en$q1, nth = 2L)),
               rep("—", 9L))
  expect_equal(unname(body_cells(tbl, header_en$q2, nth = 2L)),
               rep("—", 9L))
  expect_equal(unname(body_cells(tbl, header_en$q3, nth = 2L)),
               rep("—", 9L))
  ops_cells <- unlist(list(
    body_cells(tbl, header_en$pooled, nth = 2L),
    body_cells(tbl, header_en$q1, nth = 2L),
    body_cells(tbl, header_en$q2, nth = 2L),
    body_cells(tbl, header_en$q3, nth = 2L)))
  expect_false(any(grepl("(", ops_cells, fixed = TRUE)))

  # The footnotes: each measure's formula pinned by its full text, so an operand
  # interpolated into the wrong formula would not pass; the definition and the
  # counting rule; and the contributors' statement filled with the overall row's
  # share-quartile departments (7, its count pinned in full below).
  notes <- paste(unlist(tbl$`_footnotes`$footnotes), collapse = "\n")
  expect_match(notes,
               "Patients operated on (%) = patients with at least one surgical procedure of the group / all patients × 100",
               fixed = TRUE)
  expect_match(notes,
               "Operations per patient operated on = procedures of the group / patients operated on in the group",
               fixed = TRUE)
  expect_match(notes, "A surgical procedure makes at least 1 incision", fixed = TRUE)
  expect_match(notes, "Each procedure counts once, by all its codes", fixed = TRUE)
  # Each measure's "No." footnote: the share's count names the patients and the
  # overall row's any-group reading; the
  # operations' count names the procedures. A wrong interpolation into either
  # would not match.
  expect_match(notes,
               "of the row's group, of any group in the overall row", fixed = TRUE)
  expect_match(notes,
               "surgical procedures of the row's group, each counted once",
               fixed = TRUE)
  # The source note gives the operations rule beside the share's entering
  # count, which the engine stores the same in every row; the scenario's
  # operations quartile count is 0, so the full text pinned here fails if
  # the note ever reads the operations' column.
  source <- paste(unlist(tbl$`_source_notes`), collapse = "\n")
  expect_match(source, paste0(
    "Quartiles: for the share, the 7 departments that operated in the ",
    "period with at least 5 patients; for the operations per patient ",
    "operated on, those with at least 5 patients operated on in the group, ",
    "at least 5 departments wherever quartiles show."), fixed = TRUE)

  # The sparse-data notes under the flagged measures' pooled figures: every
  # zero group's share figure and the hernia row's, seven of the nine rows,
  # with the interval sentence in this configuration; the operations in the
  # three rows that show an operations pooled figure at all, with the bare
  # event wording. The share's denominator is patients, not events, so it
  # stands on its own sentence, naming the threshold and the unit.
  share_sparse <- cell_footnotes(tbl, "pooled")
  expect_setequal(names(share_sparse), as.character(3:9))
  expect_true(all(share_sparse == paste0(
    "The equivalent of fewer than 16 independent patients in the ",
    "denominator; the share is uncertain, as its confidence interval ",
    "shows.")))
  ops_sparse <- cell_footnotes(tbl, "pooled_operations")
  expect_setequal(names(ops_sparse), c("1", "2", "7"))
  expect_true(all(ops_sparse ==
    "The equivalent of fewer than 16 independent events; the rate is uncertain."))
})

test_that("the Reference surgery table drops the interval columns the
           configuration leaves out, keeping the same visible layout", {
  none <- render_case("Reference-Report", "none", "reference_data", list(
    surgery_rate_table = surgery_engine_fixtures$reference$mixed_quartiles$surgery_rate_table),
    label = "tbl-surgical-procedure-rates")

  expect_equal(shown_labels(none),
               c(header_en$count_no, header_en$pooled, header_en$q1,
                 header_en$q2, header_en$q3,
                 header_en$count_no, header_en$pooled, header_en$q1,
                 header_en$q2, header_en$q3))
  # The share goes bare: the pooled interval leaves the cell.
  expect_equal(unname(body_cells(none, header_en$pooled, nth = 1L)),
               c("31.0", "9.5", "0.0", "0.0", "0.0", "0.0", "21.4", "0.0", "0.0"))
  bare <- unlist(list(
    body_cells(none, header_en$pooled, nth = 1L),
    body_cells(none, header_en$q1, nth = 1L)))
  expect_false(any(grepl("(", bare, fixed = TRUE)))

  # The share's sparse note takes the no-interval variant once its interval
  # leaves the table, dropping the clause that points at it.
  share_sparse <- cell_footnotes(none, "pooled")
  expect_setequal(names(share_sparse), as.character(3:9))
  expect_true(all(share_sparse ==
    "The equivalent of fewer than 16 independent patients in the denominator; the share is uncertain."))
})

test_that("the Reference surgery table prints no contributors note when no
           row shows its quartiles", {
  # The engine's no_quartiles scenario: every row meets no display test, with
  # em-dashed quartiles and intervals, no entering or zero counts, and the
  # department counts the engine stores either way. The note explains shown
  # quartiles, so the table prints without it.
  tbl <- render_case("Reference-Report", "all", "reference_data", list(
    surgery_rate_table = surgery_engine_fixtures$reference$no_quartiles$surgery_rate_table),
    label = "tbl-surgical-procedure-rates")
  expect_length(tbl$`_source_notes`, 0)
  q_cells <- unlist(list(
    body_cells(tbl, header_en$q1, nth = 1L),
    body_cells(tbl, header_en$q2, nth = 1L),
    body_cells(tbl, header_en$q3, nth = 1L),
    body_cells(tbl, header_en$q1, nth = 2L),
    body_cells(tbl, header_en$q2, nth = 2L),
    body_cells(tbl, header_en$q3, nth = 2L)))
  expect_true(all(q_cells == "—"))
})

test_that("the Reference surgery table keeps its department count when cell withholding blanks the overall row", {
  # Cell withholding blanks the cells of a small row, and the overall row of
  # a sparse scenario is such a row; it carries the department count the
  # engine stores the same in every row, blanked with the rest. The count
  # stands in the group rows, and the source note reads the first row that
  # carries it, so the blanked overall row never turns the note's number into
  # NA.
  stored <-
    surgery_engine_fixtures$reference$mixed_quartiles$surgery_rate_table
  blanked <- stored
  overall <- blanked$pro_cat == "overall"
  blanked$quartile_departments_share[overall] <- NA
  blanked$pooled_share[overall] <- NA_real_
  expect_true(is.na(blanked$quartile_departments_share[overall]))
  tbl <- render_case("Reference-Report", "all", "reference_data",
                     list(surgery_rate_table = blanked),
                     label = "tbl-surgical-procedure-rates")
  source <- paste(unlist(tbl$`_source_notes`), collapse = "\n")
  expect_match(source, "the 7 departments that operated in the period",
               fixed = TRUE)
})

test_that("the Reference surgery table prints no contributors note when cell
           withholding blanks the department count in every row", {
  # Every small row withheld: the engine blanks the department count with the
  # measures of each row, so no row carries it and the first row that carries
  # it is none. The table still renders, and the note whose number the count
  # is stands nowhere — not with an NA count read as a figure.
  blanked <-
    surgery_engine_fixtures$reference$mixed_quartiles$surgery_rate_table
  blanked$quartile_departments_share[] <- NA
  expect_true(all(is.na(blanked$quartile_departments_share)))
  tbl <- render_case("Reference-Report", "all", "reference_data",
                     list(surgery_rate_table = blanked),
                     label = "tbl-surgical-procedure-rates")
  expect_length(tbl$`_source_notes`, 0)
})

test_that("the Reference surgery table renders a two-measure stored table that
           carries no rows", {
  # A shaped table can carry the two measure families' columns without a
  # single row: the count behind the quartiles is then read from no row at
  # all, and nothing shows quartiles. The table renders and no contributors
  # note stands.
  empty <-
    surgery_engine_fixtures$reference$mixed_quartiles$surgery_rate_table[0, ]
  expect_identical(nrow(empty), 0L)
  tbl <- render_case("Reference-Report", "all", "reference_data",
                     list(surgery_rate_table = empty),
                     label = "tbl-surgical-procedure-rates")
  expect_length(tbl$`_source_notes`, 0)
})

test_that("the Reference surgery table prints its no-data note for a stored
           dataset it cannot read a table from", {
  # NEOIPC-PERMANENT(dataset-format): see the reading in the table chunk.
  tbl <- NULL
  printed <- capture.output(
    tbl <- render_case("Reference-Report", "all", "reference_data", list(),
                       label = "tbl-surgical-procedure-rates"))
  expect_null(tbl)
  expect_match(paste(printed, collapse = "\n"),
               "No surgical procedure data available for this report.",
               fixed = TRUE)
})

test_that("the Reference surgery table prints its no-data note for a stored
           dataset whose slot holds the single-rate table", {
  # NEOIPC-PERMANENT(dataset-format): see the reading in the table chunk.
  # The engine that stored this shape filled the slot with the one measure of
  # rate over procedures, its quartiles and intervals; the two measure columns
  # the reading needs are absent.
  old_shape <- tibble::tibble(
    pro_cat = c("overall", "neurosurgery"),
    n = c(30L, 4L),
    pooled = c(11.2, 11.2),
    ci_lower = c(8.0, 1.1), ci_upper = c(14.7, 25.5),
    q1 = c(9.0, 9.0), q2 = c(11.0, 11.0), q3 = c(14.0, 14.0),
    q1_ci_lower = c(7.5, 7.5), q1_ci_upper = c(10.4, 10.4),
    q2_ci_lower = c(9.6, 9.6), q2_ci_upper = c(12.4, 12.4),
    q3_ci_lower = c(11.8, 11.8), q3_ci_upper = c(16.2, 16.2))
  tbl <- NULL
  printed <- capture.output(
    tbl <- render_case("Reference-Report", "all", "reference_data",
                       list(surgery_rate_table = old_shape),
                       label = "tbl-surgical-procedure-rates"))
  expect_null(tbl)
  expect_match(paste(printed, collapse = "\n"),
               "No surgical procedure data available for this report.",
               fixed = TRUE)
})

test_that("the Reference surgery table prints its no-data note for a slot
           holding a two-measure department edition without the quartiles", {
  # NEOIPC-PERMANENT(dataset-format): see the reading in the table chunk.
  # The department edition of the same two measures: it carries the pooled
  # columns a shape check first meets, but not the quartile and department-
  # count columns the reading renames and pulls — the shape check must reach
  # every column the reading reads, or the print aborts on a missing one
  # instead of printing the note.
  department_edition <- tibble::tibble(
    pro_cat = c("overall", "neurosurgery"),
    n_patients = c(50L, 6L),
    n_patients_operated = c(30L, 4L),
    n_operations = c(33L, 5L),
    pooled_share = c(60.0, 8.0),
    ci_lower_share = c(44.3, 2.3),
    ci_upper_share = c(74.3, 19.3),
    pooled_operations = c(1.1, 1.3),
    ci_lower_operations = c(1.0, 1.1),
    ci_upper_operations = c(1.2, 1.4),
    sparse_data_share = c(FALSE, FALSE),
    sparse_data_operations = c(FALSE, FALSE))
  tbl <- NULL
  printed <- capture.output(
    tbl <- render_case("Reference-Report", "all", "reference_data",
                       list(surgery_rate_table = department_edition),
                       label = "tbl-surgical-procedure-rates"))
  expect_null(tbl)
  expect_match(paste(printed, collapse = "\n"),
               "No surgical procedure data available for this report.",
               fixed = TRUE)
})

test_that("a share quartile splices its own interval, not the first
           quartile's bound", {
  # The stored mixed scenario carries no row whose second quartile stands on
  # its own two bounds while the first is left open, the case that tells a
  # per-quartile gate from one gating every interval on the first quartile's
  # bounds. The hernia row is amended to hold it: its second quartile gets
  # both bounds closed, its first keeps the open side the engine left it.
  stored <-
    surgery_engine_fixtures$reference$mixed_quartiles$surgery_rate_table
  hernia <- which(stored$pro_cat == "inguinal_umbilical_hernia_repair")
  stored$q2_ci_lower_share[hernia] <- 20
  stored$q2_ci_upper_share[hernia] <- 30
  stored$q2_ci_lower_open_share[hernia] <- FALSE
  stored$q2_ci_upper_open_share[hernia] <- FALSE
  tbl <- render_case("Reference-Report", "all", "reference_data",
                     list(surgery_rate_table = stored),
                     label = "tbl-surgical-procedure-rates")
  cells_q1 <- unname(body_cells(tbl, header_en$q1, nth = 1L))
  cells_q2 <- unname(body_cells(tbl, header_en$q2, nth = 1L))
  cells_q3 <- unname(body_cells(tbl, header_en$q3, nth = 1L))
  # The first quartile prints bare on its own open side while the second
  # splices the bounds it was given: a gate reading the first quartile's
  # bounds for all three would leave the second cell bare as well.
  expect_equal(cells_q1[7L], "0.0")
  expect_equal(cells_q2[7L], "16.7 (20.0–30.0)")
  expect_equal(cells_q3[7L], "41.7")
})

test_that("the Reference surgery table prints its no-data note for a slot
           holding a two-measure reference edition without the sparse-data
           flags", {
  # NEOIPC-PERMANENT(dataset-format): see the reading in the table chunk.
  # The first two-measure release stored the table without the sparse-data
  # flag columns; the shape check names them, so this shape prints the note.
  stored <-
    surgery_engine_fixtures$reference$mixed_quartiles$surgery_rate_table
  expect_true(all(c("sparse_data_share", "sparse_data_operations") %in%
                    names(stored)))
  no_flags <- dplyr::select(
    stored, -dplyr::any_of(c("sparse_data_share", "sparse_data_operations")))
  tbl <- NULL
  printed <- capture.output(
    tbl <- render_case("Reference-Report", "all", "reference_data",
                       list(surgery_rate_table = no_flags),
                       label = "tbl-surgical-procedure-rates"))
  expect_null(tbl)
  expect_match(paste(printed, collapse = "\n"),
               "No surgical procedure data available for this report.",
               fixed = TRUE)
})
