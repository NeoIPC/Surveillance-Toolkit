# The engine stores the limits of a reference's share that it flags as sparse
# in whole percents, rounded outwards (API-DESIGN.md §13.1.4, item 2), and
# every table prints them so: "33.3 (14–57)". Of a rate over days, a mean, a
# ratio, and the total of the infectious agents, it stores a limit from 10 on
# with two digits where the row is sparse or has few departments. No column says
# which limits these are, so the tables print each that is a whole number
# without a decimal, and every other limit with one. A share without the flag
# keeps its decimal, and so does every share of patient-days, such as that of
# the days with a device or a single antibiotic, which the engine rounds to no
# fewer digits.
#
#   Rscript reports/tests/run-report-tests.R

if (!requireNamespace("gt", quietly = TRUE)) {
  rlang::abort("gt is required to build the tables these tests read",
               class = "neoipc_test_package_missing")
}

# Every second share and every second other figure flagged as sparse, with
# limits that a dataset stored before the engine rounded them can hold, and
# whole limits in all other rows. The figures tell the kinds of rows apart in
# the printed cells: shares, rates and ratios, and shares of patient-days.
with_sparse_figures <- function(spec) {
  function(table, standing, name) {
    kinds <- list(share = pooled_share_rows(table, spec),
                  ratio = pooled_ratio_rows(table, spec))
    kinds$days <- !kinds$share & !kinds$ratio
    rows <- lapply(kinds, \(kind) standing[kind[standing]])
    # Of a kind with a single row, that one is no sparse one.
    sparse <- unlist(lapply(rows, \(row) row[seq_along(row) %% 2L == 0L]))
    table[[name("sparse_data")]] <- seq_len(nrow(table)) %in% sparse
    figures <- c(share = 33.3, ratio = 44.4, days = 41.1)
    for (kind in names(rows)) {
      table[[name("pooled")]][rows[[kind]]] <-
        figures[[kind]] + 20 * !(rows[[kind]] %in% sparse)
    }
    table[[name("ci_lower")]][standing] <- ifelse(standing %in% sparse, 14.2, 14)
    table[[name("ci_upper")]][standing] <- ifelse(standing %in% sparse, 56.8, 57)
    table
  }
}

# The cells of each kind: with the flag, and without it.
limit_cells <- list(
  share = c("33.3 (14\u201357)", "53.3 (14.0\u201357.0)"),
  ratio = c("44.4 (14.2\u201356.8)", "64.4 (14\u201357)"),
  days = c("41.1 (14.2\u201356.8)", "61.1 (14.0\u201357.0)"))

expect_limits <- function(figure, cells_of_kinds, ...) {
  tbl <- render_pooled_figure(figure, "pooled",
                              with_sparse_figures(figure$spec), ...)
  cells <- gt::extract_cells(tbl, columns = figure$column, output = "html")
  cells <- gsub("[[:space:]]+|<br>", " ", cells)
  slot <- withheld_base()$ref[[figure$case$slot]]
  kinds <- list(share = pooled_share_rows(slot, figure$spec),
                ratio = pooled_ratio_rows(slot, figure$spec))
  kinds$days <- !kinds$share & !kinds$ratio
  for (kind in names(kinds)) {
    # The column that has no figure in the base has one in every row here.
    expect_identical(cells_of_kinds[[kind]][[2L]] %in% cells,
                     any(kinds[[kind]]), info = paste(figure$name, kind))
  }
  # Beside these rows, only rows without a figure stand in the column.
  expect_identical(
    setdiff(cells, c(unlist(cells_of_kinds), "\u2014", NA)),
    character(0), info = figure$name)
  # A sparse row of one kind at least.
  expect_true(any(vapply(cells_of_kinds, \(kind) kind[[1L]] %in% cells, NA)),
              info = figure$name)
}

for (figure in Filter(\(figure) figure$interval, printed_pooled_figures())) {
  test_that(
    paste("whole limits print as such where the engine rounds them:",
          figure$name), {
      expect_limits(figure, limit_cells)
    })
  # NEOIPC-PERMANENT(dataset-format): see the marker at `rounded_ratios()`.
  test_that(
    paste("a dataset of neoipcr 0.0.0.9008 keeps the decimal of a rate's limits:",
          figure$name), {
      stored <- limit_cells
      stored$ratio[[2L]] <- "64.4 (14.0\u201357.0)"
      expect_limits(figure, stored, metadata = list())
    })
}

test_that("which reference rounds the limits of its rates stands in its
           metadata", {
  # A class's or range's reference names the versions of its rate definitions,
  # and states no number that an interval or a row needs.
  of_class <- withheld_base()$ref$metadata
  of_class$ssi_rate_interval_minimum <- NULL
  of_class$infectious_agent_minimum_departments <- NULL
  expect_identical(rounded_ratios(of_class, c(TRUE, FALSE)), c(TRUE, FALSE))
  expect_true(rounded_ratios(withheld_base()$ref$metadata))
  # NEOIPC-PERMANENT(dataset-format): the dataset that the release 0.0.0.9008
  # stored; see the marker at `rounded_ratios()`.
  stored <- antibiotic_shape_reference_stored()$metadata
  expect_gt(length(stored), 0L)
  expect_identical(rounded_ratios(stored, c(TRUE, FALSE)), c(FALSE, FALSE))
})
