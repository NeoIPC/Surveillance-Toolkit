# The engine stores beside every pooled figure of a reference whether its data
# are sparse and whether its interval rests on few degrees of freedom
# (API-DESIGN.md §13.1.2). Every table says so on the rows it flags, and on no
# other: a figure that prints beside others with a note reads as certain
# without one. A share is sparse in its denominator and every other figure in
# its events, and the note says which.
#
#   Rscript reports/tests/run-report-tests.R

if (!requireNamespace("gt", quietly = TRUE)) {
  rlang::abort("gt is required to build the tables these tests read",
               class = "neoipc_test_package_missing")
}

# The values the flagged figures take, which find their rows again wherever the
# table prints them, and tell the shares from the other figures there.
flagged_share <- 77.7
flagged_other <- 88.8

# Every second standing figure flagged with `flag`, with limits of its own.
# The rows alternate within the shares and within the other figures, so that a
# table of both flags some of each.
with_flag <- function(flag, spec) {
  function(table, standing, name) {
    is_share <- pooled_share_rows(table, spec)
    flagged <- c(standing[is_share[standing]][c(TRUE, FALSE)],
                 standing[!is_share[standing]][c(TRUE, FALSE)])
    flagged <- flagged[!is.na(flagged)]
    # The table is the engine's own, so a flag that it renames is missed here
    # and not only in a report, which reads a missing flag as one not set.
    expect_true(name(flag) %in% names(table), info = name(flag))
    table[[name(flag)]] <- seq_len(nrow(table)) %in% flagged
    table[[name("pooled")]][flagged] <-
      ifelse(is_share[flagged], flagged_share, flagged_other)
    table[[name("ci_lower")]][standing] <- 14
    table[[name("ci_upper")]][standing] <- 97
    table
  }
}

# The notes on uncertainty that a rendered table holds in its cells, with
# their rows; every flag but the one under test is off.
uncertainty_notes <- function(tbl, pattern) {
  notes <- tbl$`_footnotes`[tbl$`_footnotes`$locname == "data", ]
  notes <- notes[notes$colname != header_en$followed_up, ]
  notes <- notes[grepl(pattern, as.character(notes$footnotes)), ]
  data.frame(row = as.integer(notes$rownum),
             column = as.character(notes$colname),
             text = as.character(notes$footnotes))
}

flagged_rows <- function(tbl, figure,
                         values = c(flagged_share, flagged_other)) {
  cells <- gt::extract_cells(tbl, columns = figure$column, output = "html")
  which(Reduce(`|`, lapply(format(values), \(value) startsWith(cells, value))))
}

# The two settings that print one kind of interval alone, so that a table which
# asks for the wrong kind shows.
for (figure in printed_pooled_figures()) {
  for (ci in c("pooled", "quartiles")) {
    test_that(paste("a sparse figure says so:", ci, figure$name), {
      tbl <- render_pooled_figure(figure, ci,
                                  with_flag("sparse_data", figure$spec))
      rows <- flagged_rows(tbl, figure)
      expect_gt(length(rows), 0L)
      notes <- uncertainty_notes(tbl, "fewer than 16 independent")
      expect_identical(sort(notes$row), rows)
      # Which note a row has follows what that row's figure is.
      in_denominator <- grepl("in the denominator", notes$text, fixed = TRUE)
      expect_identical(sort(notes$row[in_denominator]),
                       flagged_rows(tbl, figure, flagged_share))
      expect_identical(sort(notes$row[!in_denominator]),
                       flagged_rows(tbl, figure, flagged_other))
      # A note beside another figure of the table would speak of that one.
      for (kind in split(notes$column, in_denominator)) {
        expect_length(unique(kind), 1L)
      }
      if (figure$column %in% unlist(lapply(type_share_figures(),
                                           \(spec) spec$columns))) {
        expect_identical(unique(notes$column), figure$column)
      }
      # The note points at an interval only where one prints.
      long <- figure$interval && ci == "pooled"
      expect_identical(
        unique(grepl("confidence interval shows", notes$text, fixed = TRUE)),
        long)
    })
  }

  test_that(paste("an interval on few degrees of freedom says so:",
                  figure$name), {
    flag <- with_flag("df_low", figure$spec)
    pattern <- "fewer than 8 degrees of freedom"
    tbl <- render_pooled_figure(figure, "pooled", flag)
    rows <- flagged_rows(tbl, figure)
    expect_gt(length(rows), 0L)
    expect_identical(sort(uncertainty_notes(tbl, pattern)$row),
                     if (figure$interval) rows else integer(0))
    tbl <- render_pooled_figure(figure, "quartiles", flag)
    expect_identical(nrow(uncertainty_notes(tbl, pattern)), 0L)
  })
}

# The department's own figures have notes of their own, on its flags. Each stands
# in one of its columns: beside a figure of the reference, it would speak of that.
for (case in pooled_figure_cases()) {
  test_that(paste("the notes on the department's uncertainty stand at its figures:",
                  case$label), {
    base <- withheld_base()$benchmark
    table <- base[[case$slot]]
    flags <- grep(paste0("^(tested_)?(no_interval|few_departments|sparse_data|",
                         "df_low|few_patients)(_|$)"),
                  names(table), value = TRUE)
    table[flags] <- FALSE
    own_flags <- grep("_own$", flags, value = TRUE)
    noted <- function(flag, pattern) {
      raised <- grep(flag, own_flags, value = TRUE)
      expect_gt(length(raised), 0L)
      table[raised] <- TRUE
      base[[case$slot]] <- table
      tbl <- render_case("Partner-Report", "all", "benchmark_data", base,
                         case$label)
      spanners <- spanner_members(tbl)
      own <- unlist(spanners[names(spanners) == "Your data"])
      # The one table whose columns stand beneath no such heading.
      if (case$label == "tbl-patients-exposed")
        own <- c("count_exp", "rate_exp", "count_days", "rate_days")
      notes <- uncertainty_notes(tbl, pattern)
      expect_gt(nrow(notes), 0L)
      expect_identical(setdiff(notes$column, own), character(0),
                       info = paste(case$label, flag))
    }
    noted("no_interval", "cannot be estimated from the data")
    noted("sparse_data", "fewer than 16 independent")
    noted("few_patients", "Fewer than 9 infants")
  })
}
