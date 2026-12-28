# The engine stores the limits of a reference's share that it flags as sparse
# in whole percents, rounded outwards (API-DESIGN.md §13.1.4, item 2), and
# every table prints them so: "33.3 (14–57)". Of a rate over days, a mean, a
# ratio, and the total of the infectious agents, it stores a limit from 10 on
# with two digits where the row is sparse or has few departments. No column says
# which limits these are, so the tables print each that is a whole number
# without a decimal, and every other limit with one. A share without the flag
# keeps its decimal.
#
#   Rscript reports/tests/run-report-tests.R

if (!requireNamespace("gt", quietly = TRUE)) {
  rlang::abort("gt is required to build the tables these tests read",
               class = "neoipc_test_package_missing")
}

# Every second share and every second other figure flagged as sparse, with
# limits that a dataset stored before the engine rounded them can hold, and
# whole limits in all other rows. The figures tell the four kinds of rows
# apart in the printed cells.
with_sparse_figures <- function(spec) {
  function(table, standing, name) {
    is_share <- pooled_share_rows(table, spec)
    shares <- standing[is_share[standing]]
    others <- standing[!is_share[standing]]
    sparse <- c(shares[c(TRUE, FALSE)], others[c(TRUE, FALSE)])
    table[[name("sparse_data")]] <- seq_len(nrow(table)) %in% sparse
    table[[name("pooled")]][standing] <-
      ifelse(is_share[standing], 33.3, 44.4) + 20 * !(standing %in% sparse)
    table[[name("ci_lower")]][standing] <- ifelse(standing %in% sparse, 14.2, 14)
    table[[name("ci_upper")]][standing] <- ifelse(standing %in% sparse, 56.8, 57)
    table
  }
}

sparse_share <- "33.3 (14\u201357)"
sparse_other <- "44.4 (14.2\u201356.8)"
other_rows <- c("53.3 (14.0\u201357.0)", "64.4 (14\u201357)")

expect_whole_percents <- function(figure) {
  tbl <- render_pooled_figure(figure, "pooled",
                              with_sparse_figures(figure$spec))
  cells <- gt::extract_cells(tbl, columns = figure$column, output = "html")
  cells <- gsub("[[:space:]]+|<br>", " ", cells)
  info <- figure$name
  shares <- !isFALSE(figure$spec$share)
  others <- !isTRUE(figure$spec$share)
  expect_identical(sparse_share %in% cells, shares, info = info)
  expect_identical(sparse_other %in% cells, others, info = info)
  # Beside the rows without a flag, only rows without a figure stand in the
  # column.
  expect_identical(
    setdiff(cells, c(sparse_share, sparse_other, other_rows, "\u2014", NA)),
    character(0), info = info)
}

for (figure in Filter(\(figure) figure$interval, printed_pooled_figures())) {
  test_that(
    paste("a sparse share's limits print as whole percents:", figure$name), {
      expect_whole_percents(figure)
    })
}
