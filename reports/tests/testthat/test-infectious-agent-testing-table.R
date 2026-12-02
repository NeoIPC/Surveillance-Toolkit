# Pins the table of microbiological testing: the Tested share the
# engine computes beside the positive share's measures, the three tested
# infection types of the engine's table, the BSI row's missing share tested,
# and the tables' rendering unchanged for a dataset from before the engine.
#
#   Rscript reports/tests/run-report-tests.R

if (!requireNamespace("gt", quietly = TRUE)) {
  # testthat turns a failed `library()` into a skip, and a skipped file
  # is green: the columns and notes these tests pin would silently go
  # unprotected wherever gt is absent, so its absence fails the suite instead.
  stop("gt is required to build the testing tables these tests read")
}

# The render harness — the setup, the chunk extraction, `render_case`, and
# the table readers — is `helper-report-render.R`, shared with the
# resistance and secondary-BSI table tests.

# The stub labels in row order.
stub_labels <- function(gt_tbl) {
  as.character(unlist(gt_tbl$`_data`[[1]]))
}

test_that("the Partner testing table prints the Tested share beside its
           rate over the three types the engine gives it, and leaves the BSI
           row's share tested blank", {
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    infectious_agent_detection_rate_per_inf_type_table =
      fixture_detection_own()), label = "tbl-infectious-agent-detection-rate")

  # The Tested share stands outside both spanners, beside the department's
  # rate: the reference's follows its block. gt renders the spanners'
  # columns as one block, so this is the order a reader sees.
  expect_equal(html_header(tbl),
               c("", header_en$count, header_en$rate, header_en$tested,
                 header_en$pooled, header_en$q1, header_en$q2,
                 header_en$q3, header_en$tested))

  # Three rows, none of them NEC or all types: the engine's table of the
  # type comes with the three types that have a testing measure, and none
  # for the type without a test of its own or for the mix of all types.
  rows <- stub_labels(tbl)
  expect_equal(length(rows), 3L)
  expect_false(any(grepl("ll types|^Total$", rows)))
  expect_false(any(grepl("nterocolitis", rows)))

  # The BSI row carries no share tested: its form does not record whether
  # a blood culture was taken. The pneumonia row shows 9 of 12 with its
  # interval, and the SSI row, where nothing was cultured, a 0 of 50 —
  # the zero share carries an interval like any other.
  tested_cells <- body_cells(tbl, header_en$tested)
  expect_false(grepl("[0-9]", tested_cells[1]))
  expect_match(tested_cells[2], "75", fixed = TRUE)
  expect_match(tested_cells[3], "0.0", fixed = TRUE)
  expect_match(tested_cells[3], "7.1", fixed = TRUE)

  # The SSI row's positive share stands blank too: the engine's rule for
  # a share without a denominator.
  expect_false(grepl("[0-9]", body_cells(tbl, header_en$rate)[3]))

  # Each share flags on its own denominator: the pneumonia row falls below
  # the threshold with 12 infections of the type (the Tested share's
  # denominator) and with 9 tested infections (the positive share's), and
  # the two notes name what each counts.
  notes <- unlist(tbl$`_footnotes`$footnotes)
  joined <- paste(notes, collapse = "\n")
  expect_match(joined, "Fewer than 16 infections of this type", fixed = TRUE)
  expect_match(joined, "Fewer than 16 tested infections", fixed = TRUE)

  expect_equal(sum(declared_widths(tbl)), 100, tolerance = 1e-6)
})

test_that("the Partner testing table marks the BSI row's missing share tested
           with the note on the form's silence", {
  tbl <- render_case("Partner-Report", "rate", "benchmark_data", list(
    infectious_agent_detection_rate_per_inf_type_table =
      fixture_detection_own()), label = "tbl-infectious-agent-detection-rate")

  # The note rides the BSI row (row 1), not a column: every BSI is in the
  # positive share's denominator precisely because the share tested cannot
  # be given, and the other two rows carry a share tested and no such note.
  # The pneumonia row carries the Tested share's own sparse flag on the same
  # column, so the row is named rather than the whole column.
  notes <- cell_footnotes(tbl, header_en$tested)
  expect_true("1" %in% names(notes))
  expect_match(notes[["1"]], "blood culture", fixed = TRUE)
  expect_setequal(names(notes)[grepl("blood culture", notes)], "1")

  # The engine's reference share tested is blank on the BSI row for the same
  # reason, so the same note marks the reference column's cell there too.
  ref_notes <- tbl$`_footnotes`
  ref_notes <- ref_notes[ref_notes$locname == "data" &
                           ref_notes$colname == "tested_pooled_ref", ]
  expect_match(paste(ref_notes$footnotes, collapse = "\n"),
               "blood culture", fixed = TRUE)
})

test_that("the Reference testing table prints both shares' measures and
           carries the note that NEC has no row", {
  gt_tbl <- render_case("Reference-Report", "all", "reference_data", list(
    infectious_agent_detection_rate_per_inf_type_table =
      fixture_detection_ref()), label = "tbl-infectious-agent-detection-rate")

  # One Tested column for the one version the Reference Report prints,
  # beside the count, and the positive share's Pooled and quartiles
  # beside it under their spanner.
  labels <- html_header(gt_tbl)
  expect_equal(labels, c("", header_en$count, header_en$tested,
                         header_en$pooled, header_en$q1, header_en$q2,
                         header_en$q3))

  rows <- stub_labels(gt_tbl)
  expect_equal(length(rows), 3L)
  expect_false(any(grepl("nterocolitis", rows)))

  # NEC has no row because its infectious agents are recorded only for a
  # secondary BSI; the source note says so and points at the table that
  # gives them.
  notes <- paste(unlist(gt_tbl$`_footnotes`$footnotes), collapse = "\n")
  src <- paste(unlist(gt_tbl$`_source_notes`), collapse = "\n")
  expect_match(src, "NEC has no row", fixed = TRUE)

  # The BSI row's missing share tested carries the note on the form's
  # silence here too, as in the Partner Report.
  expect_match(notes, "blood culture", fixed = TRUE)

  # The share flag names the share's own denominator.
  expect_match(notes, "Fewer than 16 infections of this type", fixed = TRUE)

  expect_equal(sum(declared_widths(gt_tbl)), 100, tolerance = 1e-6)
})

test_that("a testing table with the intervals switched off keeps its share
           and its notes free of any mention of one", {
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    infectious_agent_detection_rate_per_inf_type_table =
      fixture_detection_own()), label = "tbl-infectious-agent-detection-rate")

  # The Tested share stands bare beside the bare rate, and each sparse note
  # names only its share — nothing promises an interval the setting withheld.
  # The zero share of the row without a culture is bare as well.
  expect_match(body_cells(tbl, header_en$tested)[2], "75")
  expect_match(body_cells(tbl, header_en$tested)[3], "0.0", fixed = TRUE)
  expect_equal(grep("(", body_cells(tbl, header_en$tested),
                    fixed = TRUE), integer(0))
  notes <- paste(unlist(tbl$`_footnotes`$footnotes), collapse = "\n")
  expect_match(notes, "Fewer than 16 infections of this type", fixed = TRUE)
  expect_match(notes, "Fewer than 16 tested infections", fixed = TRUE)
  expect_false(grepl("confidence interval", notes, fixed = TRUE))

  expect_equal(sum(declared_widths(tbl)), 100, tolerance = 1e-6)
})

test_that("a testing table from before the engine keeps its rows and prints
           no Tested column", {
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    infectious_agent_detection_rate_per_inf_type_table =
      fixture_detection_old()), label = "tbl-infectious-agent-detection-rate")

  # The header carries the pre-engine columns exactly: the count, the rate,
  # and the reference's block, and nothing else — no Tested column, and no
  # left-over denominator column of the engine data either.
  expect_equal(html_header(tbl),
               c("", header_en$count, header_en$rate, header_en$pooled,
                 header_en$q1, header_en$q2, header_en$q3))
  rows <- stub_labels(tbl)
  expect_equal(length(rows), 5L)
  expect_equal(sum(declared_widths(tbl)), 100, tolerance = 1e-6)
})
