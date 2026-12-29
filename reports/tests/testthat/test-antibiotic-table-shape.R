# The antibiotic tables changed shape at neoipcr's merge at `d3a3bde`, and a
# stored dataset keeps the earlier one forever. The reports read both and
# detect which by the columns the getter returns, never by a version string.
# These tests pin the helper that drives the scale and the AWaRe badge for the
# two shapes, against fixtures in the shapes the getters return.

test_that("the stored antibiotic table is read as the earlier shape at per 100", {
  tbl <- fixture_antibiotic_old()
  expect_false(abx_new_shape(tbl))
  expect_equal(abx_rate_scale(tbl), 100L)
})

test_that("the days-of-therapy antibiotic table is read as the newer shape at per 1000", {
  tbl <- fixture_antibiotic_new()
  expect_true(abx_new_shape(tbl))
  expect_equal(abx_rate_scale(tbl), 1000L)
})

test_that("a null or empty table reads as the earlier shape, not the newer", {
  expect_false(abx_new_shape(NULL))
  expect_false(abx_new_shape(tibble::tibble(n = 1, pooled = 1)))
})

test_that("the Reference Report's reference-only getter output, whose share column
           is named bare `pooled_share`, reads as the newer shape", {
  # get_antibiotic_utilization_table() on a reference dataset names its columns
  # without a side, unlike get_benchmark_data(), which suffixes them _own/_ref.
  expect_true(abx_new_shape(tibble::tibble(pooled = 1, pooled_share = 1)))
})

test_that("the AWaRe badge gives the bare letter in the PDF (non-HTML) branch", {
  expect_equal(
    abx_aware_badge(c("WHO_AWARE_ACCESS", "WHO_AWARE_WATCH", "WHO_AWARE_RESERVE"),
                    html = FALSE, not_classified = "Not classified"),
    c("A", "W", "R"))
})

test_that("the AWaRe badge wraps the letter in a coloured span in the HTML branch", {
  badge <- abx_aware_badge("WHO_AWARE_ACCESS", html = TRUE, not_classified = "Not classified")
  expect_match(badge, "border-radius:50%", fixed = TRUE)
  expect_match(badge, "#6eb43d", fixed = TRUE)
  expect_match(badge, ">A</span>", fixed = TRUE)
})

test_that("a not-classified substance takes the translated text in both branches", {
  # The WHO AWaRe classification gives some substances no category; the report
  # shows the value "Not classified" there, as plain text, never a badge, in PDF
  # and HTML alike.
  expect_equal(
    abx_aware_badge("nc", html = FALSE, not_classified = "Not classified"),
    "Not classified")
  expect_equal(
    abx_aware_badge("nc", html = TRUE, not_classified = "Not classified"),
    "Not classified")
  expect_false(grepl("border-radius",
    abx_aware_badge("nc", html = TRUE, not_classified = "Not classified"), fixed = TRUE))
})

test_that("an unset category and an unmapped code print nothing, in both branches", {
  for (html in c(TRUE, FALSE)) {
    expect_equal(
      abx_aware_badge(NA_character_, html = html, not_classified = "Not classified"), "")
    expect_equal(
      abx_aware_badge("ZZZ", html = html, not_classified = "Not classified"), "")
  }
})

test_that("the badge map carries no names that would leak into the display column", {
  # A named result would render its names beside the badge and fail an equality
  # check downstream; the badge column is a plain character vector.
  expect_null(names(abx_aware_badge("WHO_AWARE_ACCESS", html = FALSE,
                                    not_classified = "Not classified")))
})

test_that("the days-of-therapy fixture's unclassified substance is the only badge-less row", {
  # The badge column the report builds from the days-of-therapy table shows A/W/R for
  # the categories and the translated Not-classified label for the "nc"
  # substance, the case the reports must render as plain text rather than a badge.
  tbl <- fixture_antibiotic_new()
  badges <- abx_aware_badge(tbl$aware, html = FALSE, not_classified = "Not classified")
  expect_equal(badges, c("A", "A", "W", "R", "A", "Not classified"))
})

test_that("a benchmark holding the share's own side alone still reads as the newer shape", {
  # A department table not yet joined with a reference carries no `_ref` share
  # column; the own share column alone marks the days-of-therapy shape.
  tbl <- fixture_antibiotic_new() |>
    dplyr::select(-tidyselect::contains("_ref"))
  expect_true(abx_new_shape(tbl))
})

test_that("the share classifier reads the share as the rate, by the quartiles", {
  # The share sits beside the rate in the same benchmark table, under `_share`
  # names. The classifier classifies it by the reference quartiles of the share,
  # not of the rate: J01CA's own share 90 is above Q3 70, J01XY's 10 below Q1 30,
  # J01CE's 50 between Q1 and Q2, and J01XX's 0 at zero. That each state tracks
  # the share column, not the rate, is the projection the classifier must build.
  states <- classify_antibiotic_share(fixture_antibiotic_new())
  expect_equal(as.character(states[["atc5:j01ca"]]), "above_q3")
  expect_equal(as.character(states[["atc5:j01xy"]]), "below_q1")
  expect_equal(as.character(states[["atc5:j01ce"]]), "q1_to_q2")
  expect_equal(as.character(states[["atc5:j01xx"]]), "zero")
})

test_that("an earlier-shape dataset classifies no share", {
  # A stored dataset holds no share columns, so the classifier returns an empty
  # map and the registry gains no share key rather than an empty one.
  expect_length(classify_antibiotic_share(fixture_antibiotic_old()), 0)
})

test_that("the share classifier reads only share columns, never the rate", {
  # The projection holds no column of the rate, so the classifier meets one
  # own-side column. Were a rate column left in, the classifier would find two
  # own-side candidates and classify nothing; emptying the share's own column
  # (and only it) must empty the result while every rate column stands.
  tbl <- fixture_antibiotic_new()
  tbl$pooled_share_own <- NA_real_
  states <- classify_antibiotic_share(tbl)
  expect_gt(length(states), 0L)
  expect_true(all(as.character(states) == "na"))
})

# The text above the list of each direction, here the direction's own name.
outlier_framings <- stats::setNames(names(outlier_directions),
                                    names(outlier_directions))

test_that("a group judged by the pooled rate stands in a list of its own", {
  # Four groups, one in each direction: two without quartiles, whose figures
  # stand far from the pooled ones with intervals apart.
  tbl <- tibble::tribble(
    ~row_id, ~row_type, ~display_name, ~pooled_own, ~ci_lower_own, ~ci_upper_own,
    ~pooled_ref, ~ci_lower_ref, ~ci_upper_ref, ~q1_ref, ~q2_ref, ~q3_ref,
    "J01AA", "atc5", "below a tenth", 1, 0.5, 2, 20, 15, 25, NA, NA, NA,
    "J01BB", "atc5", "below Q1", 5, 3, 7, 20, 15, 25, 10, 20, 30,
    "J01CC", "atc5", "above pooled", 90, 60, 120, 5, 4, 6, NA, NA, NA,
    "J01DD", "atc5", "above Q3", 40, 30, 50, 20, 15, 25, 10, 20, 30)
  expect_identical(
    antibiotic_outlier_sections(classify_metrics(tbl, identifier_col = "row_id"),
                                tbl, outlier_framings),
    c("above_q3\n\n- above Q3", "above_pooled\n\n- above pooled",
      "below_q1\n\n- below Q1", "below_pooled\n\n- below a tenth"))
})

test_that("an entry is worded from the group's own figures, among the substances'", {
  # The substances stand between the groups in the table and enter no list, so
  # a group's place among the listed rows is not its place in the table.
  tbl <- tibble::tribble(
    ~row_id, ~row_type, ~display_name, ~pooled_own, ~ci_upper_ref,
    "J01CA01", "substance", "Ampicillin", 70, 9,
    "J01CF", "atc5", "Beta-lactamase resistant penicillins", 30, 8,
    "J01DH02", "substance", "Meropenem", 60, 7,
    NA, "atc5", "No ATC group", 20, 6)
  tbl <- dplyr::mutate(
    tbl, pooled_ref = 5, ci_lower_ref = 4, q1_ref = NA_real_, q2_ref = NA_real_,
    q3_ref = NA_real_, no_interval_ref = FALSE, df_low_ref = FALSE,
    sparse_data_ref = FALSE)
  sR <- list(decimal_mark = ".", digit_group_separator = "\u202F",
             outlier = list(above_pooled_entry = "{name}: {figure}, {limit}"))
  expect_identical(
    antibiotic_outlier_sections(
      classify_metrics(tbl, identifier_col = "row_id"),
      tbl[tbl$row_type == "atc5", ], outlier_framings,
      function(labels, metrics, direction, state_map)
        beside_upper_limits(labels, metrics, state_map, sR)),
    paste("above_pooled\n\n- Beta-lactamase resistant penicillins: 30.0, 8.0",
          "- No ATC group: 20.0, 6.0", sep = "\n"))
})

test_that("the callout names an outlier ATC5 group and the no-ATC-group row on the real bare-code row_id", {
  # The real neoipcr antibiotic table names its group rows by a bare uppercase
  # ATC5 code (`J01CF`), with the substances-without-a-group rolled into one
  # group whose `row_id` is `NA` and whose display name neoipcr's gettext gives
  # as "No ATC group". classify_metrics() folds its state-map keys to lower
  # case; the callout must match the group rows on the same fold and hold the
  # `NA` row under one key it can look up, or neither the named group nor the
  # ungrouped row is named. A department above Q3 on both metrics is named for
  # the rate and the share; the ungrouped row, below Q1 on the rate and above
  # Q3 on the share, is named on both too.
  tbl <- tibble::tribble(
    ~row_id, ~atc5_group, ~row_type, ~display_name, ~aware,
    ~pooled_own, ~q1_ref, ~q2_ref, ~q3_ref,
    ~pooled_share_own, ~q1_share_ref, ~q2_share_ref, ~q3_share_ref,
    "J01CF", "J01CF", "atc5", "Beta-lactamase resistant penicillins",
    "WHO_AWARE_ACCESS", 120, 10, 20, 30, 90, 30, 50, 70,
    NA, NA, "atc5", "No ATC group", NA,
    5, 10, 20, 30, 100, 30, 50, 70,
  )
  group_rows <- tbl[tbl$row_type == "atc5", ]
  rate <- antibiotic_outlier_sections(
    classify_metrics(tbl, identifier_col = "row_id"), group_rows,
    outlier_framings)
  share <- antibiotic_outlier_sections(
    classify_antibiotic_share(tbl), group_rows, outlier_framings)
  rate_text <- paste(rate, collapse = "\n")
  share_text <- paste(share, collapse = "\n")
  # The bare-code group is named on both metrics, never dropped for a case
  # difference, and never rendered as a stray "NA".
  expect_match(rate_text, "Beta-lactamase resistant penicillins", fixed = TRUE)
  expect_match(share_text, "Beta-lactamase resistant penicillins", fixed = TRUE)
  expect_match(rate_text, "No ATC group", fixed = TRUE)
  expect_match(share_text, "No ATC group", fixed = TRUE)
  expect_false(grepl("(^|[^A-Za-z])NA([^A-Za-z]|$)", rate_text))
  expect_false(grepl("(^|[^A-Za-z])NA([^A-Za-z]|$)", share_text))
})

test_that("a metric standing at zero is named below the first quartile only where that quartile stands above 0", {
  # A group used by fewer than three quarters of the departments stands at a
  # first quartile of 0, and a figure of 0 equals that quartile rather than
  # falling below it: it joins the below section only where the quartile stands
  # above 0, on the rate and the share alike. The zero row with a first quartile
  # of 10 is named below and the one with a first quartile of 0 is not; a
  # below-quartile non-zero row keeps its place through `below_q1`.
  tbl <- tibble::tribble(
    ~row_id, ~atc5_group, ~row_type, ~display_name,
    ~pooled_own, ~q1_ref, ~q2_ref, ~q3_ref,
    ~pooled_share_own, ~q1_share_ref, ~q2_share_ref, ~q3_share_ref,
    "J01DH", "J01DH", "atc5", "Carbapenems",
    0, 0, 40, 80, 0, 0, 40, 80,
    "J01EG", "J01EG", "atc5", "Beta-lactamase inhibitor combinations",
    0, 10, 40, 80, 0, 25, 40, 80,
    "J01EA", "J01EA", "atc5", "Beta-lactamase susceptible penicillins",
    5, 20, 40, 60, 5, 20, 40, 60,
  )
  group_rows <- tbl[tbl$row_type == "atc5", ]
  rate <- antibiotic_outlier_sections(
    classify_metrics(tbl, identifier_col = "row_id"), group_rows,
    outlier_framings)
  share <- antibiotic_outlier_sections(
    classify_antibiotic_share(tbl), group_rows, outlier_framings)
  rate_text <- paste(rate, collapse = "\n")
  share_text <- paste(share, collapse = "\n")
  expect_no_match(rate_text, "Carbapenems", fixed = TRUE)
  expect_no_match(share_text, "Carbapenems", fixed = TRUE)
  expect_match(rate_text, "Beta-lactamase inhibitor combinations", fixed = TRUE)
  expect_match(share_text, "Beta-lactamase inhibitor combinations", fixed = TRUE)
  expect_match(rate_text, "Beta-lactamase susceptible penicillins", fixed = TRUE)
  expect_match(share_text, "Beta-lactamase susceptible penicillins", fixed = TRUE)
})
