# Pins the follow-up share of the secondary-BSI tables: the share of the
# type's infections that were followed up for a secondary BSI, printed beside
# the rate, bare of any interval, with the note that the infections not
# followed up are not in the rate — and the tables unchanged for a dataset
# whose engine stored no follow-up share.
#
#   Rscript reports/tests/run-report-tests.R

if (!requireNamespace("gt", quietly = TRUE)) {
  # testthat turns a failed `library()` into a skip, and a skipped file
  # is green: the columns and notes these tests pin would silently go
  # unprotected wherever gt is absent, so its absence fails the suite instead.
  stop("gt is required to build the secondary-BSI tables these tests read")
}

# The render harness — the setup, the chunk extraction, `render_case`, and
# the table readers — is `helper-report-render.R`, shared with the
# resistance and microbiological-testing table tests.

test_that("the Partner secondary-BSI table prints the followed-up share
           beside the rate, bare of any interval, a 0 alone", {
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    secondary_bsi_rate_table = fixture_secbsi_own()),
    label = "tbl-secondary-bsi-rates")

  # The columns stand in the built order: the department's share between
  # its count and rate, then the reference's block, its own share last.
  expect_equal(shown_labels(tbl),
               c(header_en$count, header_en$followed_up, header_en$rate,
                 header_en$pooled, header_en$q1, header_en$q2,
                 header_en$q3, header_en$followed_up))

  # Each share stands inside the spanner that says whose data the columns
  # are; the rate spanner above the two blocks keeps the rate figures. The
  # store lists the spanners in the order the chunk set them.
  sm <- spanner_members(tbl)
  expect_equal(sm[[1]], c(header_en$count, header_en$followed_up,
                          header_en$rate))
  expect_equal(sm[[2]], c(header_en$pooled, header_en$q1, header_en$q2,
                          header_en$q3, "followup_pooled_ref"))
  expect_equal(sm[[3]], c(header_en$rate, header_en$pooled, header_en$q1,
                          header_en$q2, header_en$q3))

  # The share stands bare: the interval belongs to the rate, and the share
  # carries none — the NEC row's share of 0 prints alone even where the rate
  # beside it folds in its interval, and that rate is absent when no
  # infection of the type was followed up.
  cells <- body_cells(tbl, header_en$followed_up)
  expect_equal(unname(cells[1]), "0.0")
  expect_match(cells[2], "80")
  expect_match(body_cells(tbl, header_en$rate)[2], "\\(")
  expect_equal(unname(body_cells(tbl, header_en$rate)[1]), "—")

  notes <- paste(unlist(tbl$`_footnotes`$footnotes), collapse = "\n")
  expect_match(notes,
    "Followed up: the share of the type", fixed = TRUE)
  # The NEC row's 14 infections of the type stand below the threshold, none
  # of them followed up: the note names the denominator the share counts —
  # all infections of the type, which is what the flag tests.
  expect_match(notes, "16 independent infections of this type",
               fixed = TRUE)

  expect_equal(sum(declared_widths(tbl)), 100, tolerance = 1e-6)
})

test_that("the Reference secondary-BSI table prints the followed-up share
           with no quartiles and no interval", {
  gt_tbl <- render_case("Reference-Report", "all", "reference_data", list(
    secondary_bsi_rate_table = fixture_secbsi_ref()),
    label = "tbl-secondary-bsi-rates")

  # One Followed up column for the one version the Reference Report prints,
  # beside the count, with no quartiles of its own — the share stands, its
  # quartiles do not — and no interval on its figure either.
  labels <- shown_labels(gt_tbl)
  expect_equal(labels, c(header_en$count, header_en$followed_up,
                         header_en$pooled, header_en$q1, header_en$q2,
                         header_en$q3))

  cells <- body_cells(gt_tbl, header_en$followed_up)
  expect_match(cells[2], "75")
  expect_match(cells[3], "66.7")
  expect_equal(grep("(", cells, fixed = TRUE), integer(0))

  # The SSI row's 12 infections of the type stand below the threshold (8 of
  # them followed up): the follow-up note names the denominator the share
  # counts, as on the Partner side, and the rate's own note names the
  # followed-up infections its denominator counts.
  notes <- paste(unlist(gt_tbl$`_footnotes`$footnotes), collapse = "\n")
  expect_match(notes, "16 independent infections of this type",
               fixed = TRUE)
  expect_match(notes, "16 independent infections with follow-up for secondary BSI",
               fixed = TRUE)

  expect_equal(sum(declared_widths(gt_tbl)), 100, tolerance = 1e-6)
})

test_that("a secondary-BSI table with the intervals switched off keeps the
           follow-up share and its note free of any mention of one", {
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    secondary_bsi_rate_table = fixture_secbsi_own()),
    label = "tbl-secondary-bsi-rates")

  # Without intervals the rate stands bare too, and the sparse note names
  # only the share — nothing promises an interval the setting withheld.
  expect_match(body_cells(tbl, header_en$rate)[2], "75")
  expect_equal(grep("(", body_cells(tbl, header_en$followed_up),
                    fixed = TRUE), integer(0))
  notes <- paste(unlist(tbl$`_footnotes`$footnotes), collapse = "\n")
  expect_match(notes, "Followed up: the share of the type", fixed = TRUE)
  expect_false(grepl("confidence interval", notes, fixed = TRUE))

  expect_equal(sum(declared_widths(tbl)), 100, tolerance = 1e-6)
})

test_that("a secondary-BSI table whose engine stored no follow-up share
           prints no Followed up column", {
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    secondary_bsi_rate_table = fixture_secbsi_old()),
    label = "tbl-secondary-bsi-rates")

  expect_false(header_en$followed_up %in% shown_labels(tbl))
  # No share, then no note about one either: neither the definition beside
  # the column nor the sparse mark of a share the table does not print.
  notes <- paste(unlist(tbl$`_footnotes`$footnotes), collapse = "\n")
  expect_false(grepl("Followed up", notes, fixed = TRUE))
  expect_equal(sum(declared_widths(tbl)), 100, tolerance = 1e-6)
})

test_that("the Partner secondary-BSI table stands on infections alone: a
           department whose follow-up found nothing still prints its
           share", {
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    secondary_bsi_rate_table = fixture_secbsi_own_no_positives()),
    label = "tbl-secondary-bsi-rates")

  # The no-data guard now tests the follow-up share's denominator: the
  # department had infections of the types, so the table prints, and the
  # share stands as a zero wherever the denominator holds.
  expect_equal(shown_labels(tbl),
               c(header_en$count, header_en$followed_up, header_en$rate,
                 header_en$pooled, header_en$q1, header_en$q2,
                 header_en$q3, header_en$followed_up))
  expect_match(body_cells(tbl, header_en$followed_up)[1], "0.0",
               fixed = TRUE)

  expect_equal(sum(declared_widths(tbl)), 100, tolerance = 1e-6)
})

test_that("a Reference secondary-BSI table from before the follow-up share
           prints no Followed up column", {
  gt_tbl <- render_case("Reference-Report", "all", "reference_data", list(
    secondary_bsi_rate_table = fixture_secbsi_ref_old()),
    label = "tbl-secondary-bsi-rates")

  expect_false(header_en$followed_up %in% shown_labels(gt_tbl))
  notes <- paste(unlist(gt_tbl$`_footnotes`$footnotes), collapse = "\n")
  expect_false(grepl("Followed up", notes, fixed = TRUE))
  expect_equal(sum(declared_widths(gt_tbl)), 100, tolerance = 1e-6)
})

test_that("the Partner secondary-BSI table states the rate formula without reference data", {
  own_only <- fixture_secbsi_own() |>
    dplyr::select(-dplyr::ends_with("_ref"))
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    secondary_bsi_rate_table = own_only),
    label = "tbl-secondary-bsi-rates")

  notes <- vapply(tbl$`_footnotes`$footnotes,
                  function(note) paste(as.character(note), collapse = "\n"),
                  character(1))
  formula <- grep("\\frac", notes, fixed = TRUE, value = TRUE)
  expect_length(formula, 1L)
  expect_match(
    formula[[1L]],
    paste0("\\text{Secondary BSI rate} = \\frac{\\text{Number of infections ",
           "with secondary BSI}}{\\text{Number of infections with follow-up ",
           "for secondary BSI}} \\times 100"),
    fixed = TRUE)
})
