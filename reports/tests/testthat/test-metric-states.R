# The outlier framework classifies each metric of a benchmarked table into a
# state relative to the reference quartiles, and names it back to the reader.
# These tests hold the framework across the move to identity keys: the state
# map must key by the lowercased row identity the caller passes, and the label
# of an infectious-agent metric must be the engine's label the table prints,
# not a glossary guess for an English row label.

make_benchmark_fixture <- function() {
  tibble::tribble(
    ~node_id, ~group, ~pooled_own, ~pooled_ref, ~ci_lower_ref, ~ci_upper_ref,
    ~ci_lower_own, ~ci_upper_own, ~q1_ref, ~q2_ref, ~q3_ref,
    # below Q1
    "a", "A", 1.0, 10, 8, 12, 0.5, 2.0, 8, 10, 12,
    # within the interquartile range
    "b", "B", 10.0, 10, 8, 12, 9.0, 11.0, 8, 10, 12,
    # above Q3
    "c", "C", 30.0, 10, 8, 12, 28.0, 32.0, 8, 10, 12,
    # zero with the quartiles present
    "d", "D", 0.0, 10, 8, 12, NA_real_, NA_real_, 8, 10, 12,
    # quartiles suppressed, extreme: disjoint CIs, 20-fold, narrow pooled CI
    "e", "E", 200.0, 10, 9, 11, 190.0, 220.0, NA_real_, NA_real_, NA_real_,
    # quartiles suppressed, not extreme: overlapping CIs
    "f", "F", 15.0, 10, 8, 12, 12.0, 18.0, NA_real_, NA_real_, NA_real_,
    # no own figure
    "g", "G", NA_real_, 10, 8, 12, NA_real_, NA_real_, 8, 10, 12,
  )
}

test_that("classify_metrics keys the state map by the lowercased identifiers", {
  states <- classify_metrics(
    make_benchmark_fixture(), identifiers = c("NodeA", "NodeB", "NodeC",
                                              "NodeD", "NodeE", "NodeF",
                                              "NodeG"))
  expect_identical(
    names(states),
    c("nodea", "nodeb", "nodec", "noded", "nodee", "nodef", "nodeg"))
  expect_identical(
    as.character(states),
    c("below_q1", "q1_to_q2", "above_q3", "zero",
      "extreme_above_pooled", "no_benchmark", "na"))
  expect_true(is.ordered(states))
})

test_that("classify_metrics still classifies by its identifier columns", {
  tbl <- make_benchmark_fixture()
  states <- classify_metrics(tbl, identifier_col = "group")
  expect_identical(names(states)[1:3], c("a", "b", "c"))
  states <- classify_metrics(tbl, combine_cols = c("node_id", "group"))
  expect_identical(names(states)[1], "a:a")
})

test_that("the state query helpers report the outliers", {
  states <- classify_metrics(
    make_benchmark_fixture(), identifiers = letters[1:7])
  expect_true(has_outliers(states))
  expect_setequal(get_outliers_below(states), c("a", "d"))
  expect_setequal(get_outliers_above(states), "c")
  empty <- classify_metrics(tibble::tibble())
  expect_false(has_outliers(empty))
})

test_that("a zero against a reference whose Q1 is itself 0 stands within the range", {
  # A rare measure: the engine gives 0 for every row a department did not
  # record, and a rare row's reference Q1 is 0 too. A figure is below the
  # reference range only where it falls below Q1, so a 0 against a Q1 of 0
  # stands within the range; the contrast row, the same 0 against a Q1 of 8,
  # keeps the zero state the main fixture pins.
  tbl <- tibble::tribble(
    ~node_id, ~group, ~pooled_own, ~pooled_ref, ~ci_lower_ref, ~ci_upper_ref,
    ~ci_lower_own, ~ci_upper_own, ~q1_ref, ~q2_ref, ~q3_ref,
    # Q1 is 0, the other quartiles stand
    "z1", "Z1", 0.0, 10, 8, 12, NA_real_, NA_real_, 0, 5, 8,
    # all three quartiles 0
    "z2", "Z2", 0.0, 10, 8, 12, NA_real_, NA_real_, 0, 0, 0,
    # the same 0 against a Q1 above 0 stays a zero
    "z3", "Z3", 0.0, 10, 8, 12, NA_real_, NA_real_, 8, 10, 12)
  states <- classify_metrics(tbl)
  expect_identical(as.character(states), c("q1_to_q2", "q1_to_q2", "zero"))
  expect_setequal(get_outliers_below(states), "z3")
})

test_that("a wrong identifier length aborts under its own class", {
  conds <- expect_condition(
    classify_metrics(make_benchmark_fixture(), identifiers = c("a", "b")),
    class = "reports_bad_identifiers")
  expect_true(inherits(conds, "reports_bad_identifiers"))
})

test_that("localize_metric_name returns the table's own label for an identity", {
  # The labels differ from anything the identity's own words could print.
  labels <- c(
    "total" = "All infectious agents",
    "lpsn|genus/staphylococcus~n.o.s." = "Staphylococcus, other",
    "3gcr:enterobacterales" = "Enterobacterales with resistance",
    "gram-positive-cocci" = "Gram-positive cocci")
  expect_identical(localize_metric_name("total", sR = NULL, labels = labels),
                   "All infectious agents")
  expect_identical(
    localize_metric_name("lpsn|genus/staphylococcus~n.o.s.", sR = NULL,
                         labels = labels),
    "Staphylococcus, other")
  # The text names the category beside the row: the table prints the same
  # row in every category's block, so the bare label names any of them.
  expect_identical(
    localize_metric_name("3gcr:enterobacterales", sR = NULL, labels = labels),
    "3gcr: Enterobacterales with resistance")
})

test_that("localize_metric_name still resolves the glossary identifiers", {
  sR <- list(
    "3gcr_label" = "3GCR",
    carbr_label = "CARBR",
    "tbl-resistance-test-rate" = list(carbr_if_3gcr = "in case of 3GCR"))
  expect_identical(localize_metric_name("car:if_3gcr", sR),
                   "CARBR (in case of 3GCR)")
  expect_identical(
    localize_metric_name("car:routine", sR,
                         table_name = "resistance_test_rate_table"),
    "CARBR")
})

test_that("resistance-fixture rows are named by category and row together", {
  # The fixture repeats its genus row in two categories' blocks: identity
  # alone already separates them, and the outlier text must say which block
  # a named row belongs to.
  fixture <- fixture_abr_infection_rate_groups()
  labels <- ia_metric_labels(fixture)
  expect_true(all(c("3gcr:total", "car:total", "3gcr:enterobacterales",
                    "car:enterobacterales") %in% names(labels)))
  # Read under labels no title-cased key could print, so the assertions tell
  # the table's label from a fallback that words the identity itself.
  labels["3gcr:total"] <- "Agents (total)"
  labels["car:total"] <- "Agents (total)"
  labels["3gcr:enterobacterales"] <- "Enterobacterales with resistance"
  labels["car:enterobacterales"] <- "Enterobacterales with carbapenemase"
  sR <- list("3gcr_label" = "3GCR", "carbr_label" = "CARBR")
  expect_identical(localize_metric_name("3gcr:total", sR, labels = labels),
                   "3GCR: Agents (total)")
  expect_identical(localize_metric_name("car:total", sR, labels = labels),
                   "CARBR: Agents (total)")
  expect_identical(
    localize_metric_name("3gcr:enterobacterales", sR, labels = labels),
    "3GCR: Enterobacterales with resistance")
  expect_identical(
    localize_metric_name("car:enterobacterales", sR, labels = labels),
    "CARBR: Enterobacterales with carbapenemase")
})

# One row with its quartiles hidden, the pooled interval narrow (9 to 11 of
# 10) or wide (4 to 25 of 10), the department's own interval disjoint above,
# and the engine's flags as the caller's benchmark join hands them over with
# the `_ref` suffix.
one_suppressed_row <- function(ci_lower_ref, ci_upper_ref,
                               no_interval_ref = FALSE,
                               df_low_ref = FALSE,
                               sparse_data_ref = FALSE) {
  tibble::tibble(
    node_id = "x", group = "X", pooled_own = 200, pooled_ref = 10,
    ci_lower_ref = ci_lower_ref, ci_upper_ref = ci_upper_ref,
    ci_lower_own = 190, ci_upper_own = 220,
    q1_ref = NA_real_, q2_ref = NA_real_, q3_ref = NA_real_,
    no_interval_ref = no_interval_ref, df_low_ref = df_low_ref,
    sparse_data_ref = sparse_data_ref)
}

test_that("the flags, not the width, gate the extreme callout of a flagged table", {
  # A design-effect interval of a few departments is legitimately wide; where
  # the table carries the engine's flags, those flags — not a width ratio —
  # say whether the pooled interval can carry an extreme callout.
  states <- classify_metrics(
    one_suppressed_row(4, 25), identifiers = "row-x")
  expect_identical(as.character(states), "extreme_above_pooled")
})

test_that("the degrees-of-freedom flag on the pooled row suppresses the callout", {
  states <- classify_metrics(
    one_suppressed_row(9, 11, df_low_ref = TRUE), identifiers = "row-x")
  expect_identical(as.character(states), "no_benchmark")
})

test_that("the sparse-data flag on the pooled row suppresses the callout", {
  states <- classify_metrics(
    one_suppressed_row(9, 11, sparse_data_ref = TRUE), identifiers = "row-x")
  expect_identical(as.character(states), "no_benchmark")
})

test_that("an unknown flag on the pooled row suppresses the callout", {
  # A stored dataset whose flag the caller cannot read must not be read as
  # "not flagged": err on the side of naming no extreme.
  states <- classify_metrics(
    one_suppressed_row(9, 11, df_low_ref = NA), identifiers = "row-x")
  expect_identical(as.character(states), "no_benchmark")
})

test_that("the pooled row of a no-interval row reads no extreme", {
  # The engine stores a pooled 0 or 100 % with `no_interval`, no limits and
  # the sparse flag forced; the bound checks of the non-overlap gate are what
  # turn the callout away here, the flag term standing behind them.
  states <- classify_metrics(
    one_suppressed_row(NA_real_, NA_real_, no_interval_ref = TRUE,
                       sparse_data_ref = TRUE),
    identifiers = "row-x")
  expect_identical(as.character(states), "no_benchmark")
})

test_that("the no-interval flag alone, beside readable bounds, suppresses the callout", {
  # The pooled figure above without limits is turned away by the bound checks
  # before any flag is read, so it never reaches the no-interval term of
  # `pooled_flagged()`. That term stands on its own: a pooled figure the
  # engine declares it could not measure carries no extreme verdict whatever
  # its bounds, so the case is pinned here with readable bounds and the other
  # two flags clear.
  states <- classify_metrics(
    one_suppressed_row(9, 11, no_interval_ref = TRUE), identifiers = "row-x")
  expect_identical(as.character(states), "no_benchmark")
})

test_that("an absent flag column leaves a well-flagged row's callout standing", {
  # A caller that hands no flag columns — a dataset stored before the engine —
  # keeps the non-overlap, magnitude, and width gates alone. A narrow pooled
  # interval passes all three, so the callout stands.
  tbl <- one_suppressed_row(9, 11) |>
    dplyr::select(-no_interval_ref, -df_low_ref, -sparse_data_ref)
  states <- classify_metrics(tbl, identifiers = "row-x")
  expect_identical(as.character(states), "extreme_above_pooled")
})

test_that("a wide pooled interval suppresses the callout where no flags stand", {
  # A dataset stored before the engine carries none of the three flag columns,
  # so the width gate `narrow_enough` decides for it: a pooled interval wider
  # than twice the figure cannot carry an extreme verdict.
  tbl <- one_suppressed_row(4, 25) |>
    dplyr::select(-no_interval_ref, -df_low_ref, -sparse_data_ref)
  states <- classify_metrics(tbl, identifiers = "row-x")
  expect_identical(as.character(states), "no_benchmark")
})

test_that("classify_antibiotic_share gates the share's callout on the share's
           engine flags, not on the width", {
  # The days-of-therapy table's share of patients is the second metric of the
  # same benchmark table and reads the same classifier as the rate, under the
  # same condition 3: a flagged pooled share carries no extreme verdict even
  # with a narrow interval, an unflagged one carries it even where the design
  # effect legitimately widens the interval, and the width gate stands only
  # for a table stored before the flags.
  share_tbl <- tibble::tribble(
    ~row_id, ~pooled_share_own, ~ci_lower_share_own, ~ci_upper_share_own,
    ~pooled_share_ref, ~ci_lower_share_ref, ~ci_upper_share_ref,
    ~q1_share_ref, ~q2_share_ref, ~q3_share_ref,
    ~no_interval_share_ref, ~df_low_share_ref, ~sparse_data_share_ref,
    # The flagged pooled share: narrow, otherwise extreme.
    "flagged", 200.0, 190.0, 220.0, 10.0, 9.0, 11.0,
    NA_real_, NA_real_, NA_real_, TRUE, FALSE, FALSE,
    # The unflagged pooled share: wide by the design effect, otherwise extreme.
    "unflagged", 200.0, 190.0, 220.0, 10.0, 5.0, 60.0,
    NA_real_, NA_real_, NA_real_, FALSE, FALSE, FALSE)
  states <- classify_antibiotic_share(share_tbl)
  expect_identical(names(states), c("flagged", "unflagged"))
  expect_identical(as.character(states),
                   c("no_benchmark", "extreme_above_pooled"))
})

test_that("the labels of an identity win over the glossary, and the category
           stands beside them", {
  sR <- list("3gcr_label" = "3GCR")
  labels <- c("3gcr:enterobacterales" = "Enterobacterales with resistance",
              "3gcr:total" = "Agents (total)")
  expect_identical(
    localize_metric_name("3gcr:enterobacterales", sR, labels = labels),
    "3GCR: Enterobacterales with resistance")
  # Every block's Total reads as its block's, not as any other's.
  expect_identical(localize_metric_name("3gcr:total", sR, labels = labels),
                   "3GCR: Agents (total)")
})

# The days-of-therapy risk-density shape adds an `nc` factor code (substances with no
# AWaRe category); the outlier callout resolves its identifier through
# localize_metric_name, where `access_share` already reads its block label but
# `nc` fell through to the raw code. NEOIPC-PERMANENT(dataset-format): a stored
# days-of-therapy dataset carries the `nc` code.
test_that("localize_metric_name resolves the days-of-therapy risk-density `nc` code to its Not-classified label", {
  sR <- list(not_classified = "Not classified")
  expect_identical(
    localize_metric_name("nc", sR, table_name = "usage_density_rate_table"),
    "Not classified")
})
