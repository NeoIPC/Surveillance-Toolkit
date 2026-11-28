# Pins the Tested column of the resistance tables: the engine's `tested_*`
# names are read behind `any_of()` guards, so nothing would fail if upstream
# renamed a column — the table would simply print without it and the suite
# would stay green. These tests build both reports' resistance table from the
# engine-shaped fixtures, which carry the `tested_*` columns, and read the
# built table: the column's name, its place beside the count, the footnotes
# defining and flagging the measure, the widths' sum, and the share standing
# no narrower than the rate whose interval it carries.
#
#   Rscript reports/tests/run-report-tests.R

if (!requireNamespace("gt", quietly = TRUE)) {
  # testthat turns a failed `library()` into a skip, and a skipped file
  # is green: the rename protection these tests exist for would silently
  # vanish wherever gt is absent, so its absence fails the suite instead.
  stop("gt is required to build the resistance tables these tests read")
}

report_path <- function(...) {
  rel <- file.path("..", "..", ...)
  if (file.exists(rel) || dir.exists(rel)) rel
  else file.path("reports", ...)
}

# The render evaluates its chunks in the document's global environment and
# gt reads the width formulas' variables along the search path — so the
# setup the harness supplies stands in the global environment too, which is
# also what the chunk's own assignments add to; `render_case` removes
# everything an added case leaves.

# The string resources and the helpers a report's chunk needs, with the
# report's own `compute_col_widths()` read out of its _setup.qmd, which is
# not sourced whole because it is render machinery. The string layer reads
# its files relative to the report directory, as the render does.
install_render_setup <- function(report, ci) {
  suppressMessages(library(gt))
  old <- setwd(report_path(report))
  on.exit(setwd(old))
  logDebug <<- function(...) invisible(NULL)
  source("../common/helpers.R")
  source("../common/infectious-agent-rows.R")
  localeObj <<- list(language = "en")
  locale_gt <<- "en"
  ci_config <<- ci
  include_rate_ci <<- ci %in% c("all", "rate")
  include_pooled_ci <<- ci %in% c("all", "pooled")
  include_quartile_ci <<- ci %in% c("all", "quartiles")
  ci_pattern_inline <<- "{1} ({2}–{3})"
  sparse_threshold <<- 16L
  params <<- list()
  infectious_agent_rows <<- "groups"
  setup_src <- knitr::purl("_setup.qmd", quiet = TRUE,
                           output = tempfile(fileext = ".R"))
  cw_def <- Filter(function(e) {
    is.call(e) && identical(as.character(e[[1]]), "<-") &&
      identical(as.character(e[[2]]), "compute_col_widths")
  }, as.list(parse(setup_src)))[[1]]
  eval(cw_def, envir = globalenv())
  sR <<- get_string_resources(localeObj)
  invisible(TRUE)
}

header_en <- local({
  old <- setwd(report_path("Partner-Report"))
  on.exit(setwd(old))
  env <- new.env(parent = parent.env(globalenv()))
  env$logDebug <- function(...) invisible(NULL)
  env$localeObj <- list(language = "en")
  source("../common/helpers.R", local = env)
  env$get_string_resources(env$localeObj)$table_headers
})

# The labelled table chunk alone, through knitr's own extraction: purl
# normalizes the document to R, fences every chunk with a `## ----`
# comment, and carries the chunk's options along as `#|` comment lines,
# which parse as they stand. The labelled chunk is the region between
# the separator heading its label and the next separator, so a chunk's
# end never depends on its options. Evaluated as the render evaluates it.
build_table_chunk <- function(report, label = "tbl-organism-resistance-rate") {
  purled <- knitr::purl(report_path(report, "tables",
    "_tbl-organism-resistance-rate.qmd"), quiet = TRUE,
    output = tempfile(fileext = ".R"))
  lines <- readLines(purled, warn = FALSE)
  sep <- grep("^## -{4}", lines)
  ends <- c(sep[-1L], length(lines) + 1L)
  region <- which(vapply(seq_along(sep), function(i) any(grepl(
    paste0("^#\\|[[:space:]]*label:[[:space:]]*", label, "[[:space:]]*$"),
    lines[(sep[i] + 1L):(ends[i] - 1L)])), logical(1)))
  stopifnot(length(region) == 1L, ends[region] - 1L >= sep[region] + 1L)
  from <- sep[region] + 1L
  to <- ends[region] - 1L
  suppressWarnings(suppressMessages(
    eval(parse(text = paste(lines[from:to], collapse = "\n")),
         envir = globalenv())))
}

# Runs one case: the setup and the data in the global environment, the chunk
# through it, the built table back, and every name the case added removed
# again, so one case leaves nothing the next could read by mistake.
render_case <- function(report, ci, data_name, data_value) {
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup(report, ci)
  assign(data_name, data_value, envir = globalenv())
  build_table_chunk(report)
}

# The shown column labels in table order: everything but the row-group key
# and the hidden helper columns.
shown_labels <- function(gt_tbl) {
  bh <- gt_tbl$`_boxhead`
  as.character(unlist(bh$column_label[!bh$type %in% c("hidden", "row_group")]))
}

# The declared column widths in percent, named by their column, as
# `cols_width()` recorded them in the boxhead; the columns it left
# unlisted carry no width. gt stores what it was given in full — `pct()`
# is `paste0(x, "%")` — so a comparison to 100 needs no slack beyond
# floating-point noise.
declared_widths <- function(gt_tbl) {
  bh <- gt_tbl$`_boxhead`
  w <- unlist(unname(bh$column_width))
  pct <- endsWith(w, "%")
  widths <- as.numeric(sub("%$", "", w[pct]))
  labels <- as.character(unlist(bh$column_label))[pct]
  stopifnot(length(widths) > 0L)
  stats::setNames(widths, labels)
}

# The text of a table's footnotes on one column's cells, in row order.
cell_footnotes <- function(gt_tbl, column) {
  notes <- gt_tbl$`_footnotes`
  data_notes <- notes[notes$locname == "data" & notes$colname == column, ]
  stats::setNames(as.character(data_notes$footnotes),
                  data_notes$rownum)
}

test_that("the Partner resistance table prints the Tested column beside the
           count, each sparse mark on its own cell and its own footnote", {
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    infectious_agent_resistance_rate_table = fixture_resistance_own()))

  labels <- shown_labels(tbl)
  expect_true(header_en$tested %in% labels)
  expect_true(match(header_en$count, labels) <
                match(header_en$tested, labels))
  expect_true(match(header_en$tested, labels) <
                match(header_en$rate, labels))

  expect_match(paste(unlist(tbl$`_footnotes`$footnotes), collapse = "\n"),
    "The infections of your department with a resistance test result for the category",
    fixed = TRUE)
  expect_equal(sum(declared_widths(tbl)), 100, tolerance = 1e-6)

  # The second row is Tested-sparse under a sound rate and the fourth
  # rate-sparse under a sound Tested share: each mark sits on its own
  # cell and cites its own denominator, not one note shared between
  # columns that speak of different events.
  tested_notes <- cell_footnotes(tbl, header_en$tested)
  expect_equal(names(tested_notes), "2")
  expect_match(tested_notes[[1]],
    "Fewer than 16 infections with an infectious agent to which this category applies",
    fixed = TRUE)
  count_notes <- cell_footnotes(tbl, header_en$count)
  expect_equal(names(count_notes), "4")
  expect_match(count_notes[[1]],
    "Fewer than 16 events; interpret rate and confidence interval with caution.",
    fixed = TRUE)
})

test_that("the Partner Tested column stands no narrower than the rate
           column whose interval it carries, at the default setting", {
  tbl <- render_case("Partner-Report", "rate", "benchmark_data", list(
    infectious_agent_resistance_rate_table = fixture_resistance_own()))
  widths <- declared_widths(tbl)
  expect_equal(sum(widths), 100, tolerance = 1e-6)
  expect_gte(unname(widths[header_en$tested]),
             unname(widths[header_en$rate]))
})

test_that("the Reference resistance table prints the Tested column with
           intervals off, each sparse mark on its own cell and its own
           footnote, without overrunning the page", {
  gt_tbl <- render_case("Reference-Report", "none", "reference_data", list(
    infectious_agent_resistance_rate_table = fixture_resistance_ref()))

  labels <- shown_labels(gt_tbl)
  expect_true(header_en$tested %in% labels)
  expect_true(match(header_en$count, labels) <
                match(header_en$tested, labels))
  expect_true(match(header_en$tested, labels) <
                match(header_en$pooled, labels))

  expect_match(paste(unlist(gt_tbl$`_footnotes`$footnotes), collapse = "\n"),
    "The resistance test rate calculated across all departments", fixed = TRUE)
  expect_equal(sum(declared_widths(gt_tbl)), 100, tolerance = 1e-6)

  tested_notes <- cell_footnotes(gt_tbl, header_en$tested)
  expect_equal(names(tested_notes), "2")
  expect_match(tested_notes[[1]],
    "Fewer than 16 infections with an infectious agent to which this category applies; interpret the share with caution.",
    fixed = TRUE)
  count_notes <- cell_footnotes(gt_tbl, header_en$count)
  expect_equal(names(count_notes), "4")
  expect_match(count_notes[[1]],
    "Fewer than 16 events; interpret rate with caution.", fixed = TRUE)
})

test_that("a resistance table from before the engine prints no Tested column",
          {
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    organism_resistance_rate_table = fixture_resistance_old()))

  expect_false(header_en$tested %in% shown_labels(tbl))
  expect_equal(sum(declared_widths(tbl)), 100, tolerance = 1e-6)
})
