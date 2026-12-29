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
    # quartiles suppressed, above the pooled interval, which the department's
    # own overlaps
    "e", "E", 15.0, 10, 9, 11, 10.5, 21.0, NA_real_, NA_real_, NA_real_,
    # quartiles suppressed, above the pooled figure and within its interval
    "f", "F", 11.0, 10, 8, 12, 9.0, 18.0, NA_real_, NA_real_, NA_real_,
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
      "above_pooled", "no_benchmark", "na"))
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
  expect_identical(get_outliers(states), list(
    above_q3 = "c", above_pooled = "e", below_q1 = c("a", "d"),
    below_pooled = character(0)))
  # A row above the pooled interval counts by itself: without quartiles, no
  # other sign of an excess stands beside it.
  expect_true(has_outliers(states["e"]))
  expect_false(has_outliers(states[c("b", "f", "g")]))
  empty <- classify_metrics(tibble::tibble())
  expect_false(has_outliers(empty))
  expect_false(has_outliers(NULL))
})

test_that("a figure of 0 is known as one whatever the reference gives", {
  # No state tells a 0 where the reference gives no quartiles or a Q1 of 0. A
  # figure that merely prints as 0.0 has an event behind it.
  tbl <- tibble::tribble(
    ~row, ~pooled_own, ~ci_lower_own, ~ci_upper_own, ~pooled_ref, ~ci_lower_ref,
    ~ci_upper_ref, ~q1_ref, ~q2_ref, ~q3_ref,
    "Q1 above", 0, 0, 1, 10, 8, 12, 8, 10, 12,
    "Q1 at 0", 0, 0, 1, 10, 8, 12, 0, 1, 2,
    "far away", 0, 0, 1, 10, 9, 11, NA, NA, NA,
    "too few days", 0, 0, 40, 10, 9, 11, NA, NA, NA,
    "prints as 0", 0.04, 0.01, 0.2, 10, 8, 12, 8, 10, 12,
    "not measured", NA, NA, NA, 10, 8, 12, 8, 10, 12)
  states <- classify_metrics(tbl, identifier_col = "row")
  expect_identical(as.character(states), c(
    "zero", "q1_to_q2", "extreme_below_pooled", "no_benchmark", "below_q1", "na"))
  expect_identical(is_at_zero(states, names(states)),
                   c(TRUE, TRUE, TRUE, TRUE, FALSE, FALSE))
  expect_false(is_at_zero(states, "no such row"))
  # A map written by hand says it by its state alone.
  expect_true(is_at_zero(factor(c(x = "zero"), levels = metric_state_levels), "x"))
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
  expect_identical(unlist(get_outliers(states), use.names = FALSE), "z3")
})

test_that("a figure is compared with the reference as the table prints both", {
  # A reference stores its quartiles and its limits at 1 decimal, the
  # precision the tables print, while the department's figure stands in full:
  # one that prints as the quartile does lies at the quartile.
  tbl <- tibble::tribble(
    ~node_id, ~group, ~pooled_own, ~q1_ref, ~q2_ref, ~q3_ref,
    # prints 5.0, as Q3 does
    "at_q3", "A", 5.04, 1.0, 3.0, 5.0,
    # prints 5.1
    "above", "B", 5.06, 1.0, 3.0, 5.0,
    # prints 1.0, as Q1 does
    "at_q1", "C", 0.96, 1.0, 3.0, 5.0,
    # prints 0.9
    "below", "D", 0.94, 1.0, 3.0, 5.0,
    # prints 0.0 but is an event recorded, which the text on a department
    # that recorded none would deny
    "rare", "E", 0.04, 0.1, 0.3, 0.5,
    "none", "F", 0.0, 0.1, 0.3, 0.5,
    # quartiles stored in full by an older reference compare as they print
    # NEOIPC-PERMANENT(dataset-format): see the marker at the head of
    # reports/Partner-Report/metric-states.R.
    "older", "G", 5.04, 1.02, 3.01, 5.01)
  expect_identical(
    as.character(classify_metrics(tbl)),
    c("q2_to_q3", "above_q3", "q1_to_q2", "below_q1", "below_q1", "zero",
      "q2_to_q3"))
})

test_that("a figure halfway between two decimals is compared as its cell prints", {
  # 13 days per 2,000 patient-days print as 0.6, since their binary fraction
  # lies a hair below 0.65, and stand at a quartile of 0.6. `round()` takes
  # them to 0.7.
  own <- c(13, 49, 39, 91) / 2000 * 100
  cells <- as.numeric(gt::vec_fmt_number(own, decimals = 1, use_seps = FALSE,
                                         locale = "en"))
  expect_false(identical(cells, round(own, 1)))
  tbl <- tibble::tibble(
    node_id = letters[1:4], group = LETTERS[1:4], pooled_own = own,
    q1_ref = cells, q2_ref = cells + 1, q3_ref = cells + 2)
  expect_identical(as.character(classify_metrics(tbl)), rep("q1_to_q2", 4L))
  tbl <- dplyr::mutate(
    tbl,
    q1_ref = cells - 0.3,
    q2_ref = cells - 0.1,
    q3_ref = cells)
  expect_identical(as.character(classify_metrics(tbl)), rep("q2_to_q3", 4L))
})

test_that("a figure without quartiles is high above the pooled interval, whatever its own", {
  # The department's own interval reaches from below the pooled one to far
  # above it, as that of a few events does, or is missing.
  row <- function(own, lower = 0.1, upper = 90, limit = 2.9) {
    tibble::tibble(
      node_id = "a", pooled_own = own, pooled_ref = 2.4,
      ci_lower_ref = 2.0, ci_upper_ref = limit,
      ci_lower_own = lower, ci_upper_own = upper,
      no_interval_ref = FALSE, df_low_ref = FALSE, sparse_data_ref = FALSE,
      q1_ref = NA_real_, q2_ref = NA_real_, q3_ref = NA_real_)
  }
  state <- function(...) as.character(classify_metrics(row(...)))
  expect_identical(state(4.2), "above_pooled")
  expect_identical(state(4.2, NA, NA), "above_pooled")
  # Above the pooled figure and not above its interval; both compare as they
  # print, and a limit that a reference stores in full does so, too.
  expect_identical(state(2.7), "no_benchmark")
  expect_identical(state(2.94), "no_benchmark")
  expect_identical(state(2.96), "above_pooled")
  expect_identical(state(2.96, limit = 2.96), "no_benchmark")
  # No limit, nothing to lie above.
  expect_identical(state(400, limit = NA), "no_benchmark")
  # The state map hands over what the callout prints beside the name.
  expect_identical(attr(classify_metrics(row(4.23)), "figures"),
                   list(own = 4.2, upper = 2.9))
})

test_that("a quartile that stands beside a withheld one judges its own side", {
  # Every figure lies above the pooled interval, which 0 and 0.5 lie far
  # below; the texts on a figure that the pooled one judges say that the
  # reference gives no quartiles, so it judges only where none stands.
  state <- function(own, q1 = NA, q2 = NA, q3 = NA) {
    as.character(classify_metrics(tibble::tibble(
      node_id = "a", pooled_own = own, pooled_ref = 10,
      ci_lower_ref = 8, ci_upper_ref = 12, ci_lower_own = own / 2,
      ci_upper_own = own * 2, no_interval_ref = FALSE, df_low_ref = FALSE,
      sparse_data_ref = FALSE, q1_ref = as.numeric(q1), q2_ref = as.numeric(q2),
      q3_ref = as.numeric(q3))))
  }
  expect_identical(state(20, q2 = 10, q3 = 15), "above_q3")
  expect_identical(state(20, q3 = 15), "above_q3")
  expect_identical(state(0.5, q1 = 5, q2 = 10), "below_q1")
  expect_identical(state(0, q1 = 5), "zero")
  # On the side of the withheld quartile, nothing is told of the figure.
  expect_identical(state(20, q1 = 5, q2 = 10), "no_benchmark")
  expect_identical(state(0.5, q2 = 10, q3 = 15), "no_benchmark")
  expect_identical(state(0, q1 = 0, q2 = 0), "no_benchmark")
  # A median that stands alone tells of neither side.
  expect_identical(state(20, q2 = 10), "no_benchmark")
  expect_identical(state(0.5, q2 = 10), "no_benchmark")
  expect_identical(state(20), "above_pooled")
  expect_identical(state(0.5), "extreme_below_pooled")
})

test_that("a list names the figure and the limit that it lies above", {
  tbl <- tibble::tibble(
    node_id = c("a", "b", "c"), pooled_own = c(1, 1234.56, 4.2), pooled_ref = 2,
    ci_lower_ref = 1.8, ci_upper_ref = c(2.2, 1030, 2.9),
    q1_ref = NA_real_, q2_ref = NA_real_, q3_ref = NA_real_,
    no_interval_ref = FALSE, df_low_ref = FALSE, sparse_data_ref = FALSE)
  states <- classify_metrics(tbl, identifiers = c("A", "B", "C"))
  sR <- list(decimal_mark = ".", digit_group_separator = "\u202F", outlier = list(
    above_pooled_entry = "{name}: {figure}, upper limit {limit}",
    surgery_share_above_pooled_group = "{name} ({figure}%, {limit}%)",
    surgery_operations_above_pooled_group = "{name} ({figure}, {limit})"))
  # Out of the table's order, under names that are not the metrics'.
  expect_identical(
    beside_upper_limits(c("Third", "Second"), c("c", "b"), states, sR),
    c("Third: 4.2, upper limit 2.9", "Second: 1234.6, upper limit 1030.0"))
  # The numbers take the report language's decimal mark, as the table's do.
  expect_identical(
    beside_upper_limits("Third", "c", states,
                        utils::modifyList(sR, list(decimal_mark = ","))),
    "Third: 4,2, upper limit 2,9")
  expect_identical(
    vapply(c("share", "operations"), function(form)
      beside_upper_limits("Third", "c", states, sR, form), ""),
    c(share = "Third (4.2%, 2.9%)", operations = "Third (4.2, 2.9)"))
  expect_identical(beside_upper_limits(character(0), character(0), states, sR),
                   character(0))
  # A map written by hand has no figures.
  expect_identical(beside_upper_limits(
    "Third", "c", factor(c(c = "above_pooled"), levels = metric_state_levels),
    sR), "Third")
})

test_that("a low figure without quartiles needs a tenth and intervals apart as they print", {
  # A tenth alone or intervals apart alone make no low figure.
  expect_identical(as.character(classify_metrics(tibble::tibble(
    node_id = c("not a tenth", "overlapping", "both"), pooled_own = c(2, 0.9, 0.9),
    pooled_ref = 10, ci_lower_ref = 8, ci_upper_ref = 12, ci_lower_own = 0.1,
    ci_upper_own = c(3, 9, 3), no_interval_ref = FALSE, df_low_ref = FALSE,
    sparse_data_ref = FALSE, q1_ref = NA_real_, q2_ref = NA_real_, q3_ref = NA_real_))),
    c("no_benchmark", "no_benchmark", "extreme_below_pooled"))
  # An upper limit of 0.96 prints as the 1.0 at which the
  # reference's interval begins, and so does a figure without an interval.
  below <- function(own, upper) {
    tibble::tibble(
      node_id = "a", pooled_own = own, pooled_ref = 12,
      ci_lower_ref = 1, ci_upper_ref = 30,
      ci_lower_own = if (is.na(upper)) NA_real_ else 0.1,
      ci_upper_own = upper,
      no_interval_ref = FALSE, df_low_ref = FALSE, sparse_data_ref = FALSE,
      q1_ref = NA_real_, q2_ref = NA_real_, q3_ref = NA_real_)
  }
  expect_identical(as.character(classify_metrics(below(0.5, 0.96))),
                   "no_benchmark")
  expect_identical(as.character(classify_metrics(below(0.5, 0.94))),
                   "extreme_below_pooled")
  expect_identical(as.character(classify_metrics(below(0.96, NA))),
                   "no_benchmark")
  expect_identical(as.character(classify_metrics(below(0.94, NA))),
                   "extreme_below_pooled")
})

test_that("the median is compared as it prints too", {
  # A dataset of an earlier release stores it in full; 5.04 lies at a median
  # that prints as 5.0, not above it.
  tbl <- tibble::tibble(node_id = c("a", "b"), group = c("A", "B"),
                        pooled_own = c(5.04, 5.06), q1_ref = 1,
                        q2_ref = c(5.01, 4.96), q3_ref = 9)
  expect_identical(as.character(classify_metrics(tbl)),
                   c("q1_to_q2", "q2_to_q3"))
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

test_that("the Total of a table stored before the engine is named as the table prints it", {
  # Such a table keys its rows by their English labels, so no identity's
  # label names the row.
  sR <- list("3gcr_label" = "3GCR", total = "Insgesamt")
  expect_identical(
    localize_metric_name("3gcr:total", sR, table_name = "abr_infection_rate_table"),
    "3GCR: Insgesamt")
})

test_that("resistance-fixture rows are named by category and row together", {
  # The fixture repeats its genus row in two categories' blocks: identity
  # alone already separates them, and the outlier text must say which block
  # a named row belongs to.
  fixture <- fixture_abr_infection_rate_groups()
  labels <- ia_metric_labels(fixture, "Total")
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
# 10) or wide (4 to 25 of 10), the department's figure far above, and the
# engine's flags as the caller's benchmark join hands them over with the `_ref`
# suffix.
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

test_that("the flags, not the width, gate the callout of a flagged table", {
  # A design-effect interval of a few departments is legitimately wide; where
  # the table carries the engine's flags, those flags — not a width ratio —
  # say whether the pooled interval can judge the department's figure.
  states <- classify_metrics(
    one_suppressed_row(4, 25), identifiers = "row-x")
  expect_identical(as.character(states), "above_pooled")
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
  # "not flagged": err on the side of naming nothing.
  states <- classify_metrics(
    one_suppressed_row(9, 11, df_low_ref = NA), identifiers = "row-x")
  expect_identical(as.character(states), "no_benchmark")
})

test_that("a pooled figure without an interval judges nothing", {
  # The engine stores a pooled 0 or 100 % with `no_interval`, no limits and
  # the sparse flag forced; the bound checks are what turn the callout away
  # here, the flag term standing behind them.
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
  # engine declares it could not measure carries no verdict whatever its
  # bounds, so the case is pinned here with readable bounds and the other
  # two flags clear.
  states <- classify_metrics(
    one_suppressed_row(9, 11, no_interval_ref = TRUE), identifiers = "row-x")
  expect_identical(as.character(states), "no_benchmark")
})

test_that("an absent flag column leaves a well-flagged row's callout standing", {
  # A caller that hands no flag columns — a dataset stored before the engine —
  # keeps the width gate alone. A narrow pooled interval passes it, so the
  # callout stands.
  tbl <- one_suppressed_row(9, 11) |>
    dplyr::select(-no_interval_ref, -df_low_ref, -sparse_data_ref)
  states <- classify_metrics(tbl, identifiers = "row-x")
  expect_identical(as.character(states), "above_pooled")
})

test_that("a wide pooled interval suppresses the callout where no flags stand", {
  # A dataset stored before the engine carries none of the three flag columns,
  # so the width gate decides for it: a pooled interval wider than twice the
  # figure cannot carry a verdict.
  tbl <- one_suppressed_row(4, 25) |>
    dplyr::select(-no_interval_ref, -df_low_ref, -sparse_data_ref)
  states <- classify_metrics(tbl, identifiers = "row-x")
  expect_identical(as.character(states), "no_benchmark")
})

test_that("classify_antibiotic_share gates the share's callout on the share's
           engine flags, not on the width", {
  # The days-of-therapy table's share of patients is the second metric of the
  # same benchmark table and reads the same classifier as the rate, under the
  # same condition: a flagged pooled share carries no verdict even with a
  # narrow interval, an unflagged one carries it even where the design effect
  # legitimately widens the interval, and the width gate stands only for a
  # table stored before the flags.
  share_tbl <- tibble::tribble(
    ~row_id, ~pooled_share_own, ~ci_lower_share_own, ~ci_upper_share_own,
    ~pooled_share_ref, ~ci_lower_share_ref, ~ci_upper_share_ref,
    ~q1_share_ref, ~q2_share_ref, ~q3_share_ref,
    ~no_interval_share_ref, ~df_low_share_ref, ~sparse_data_share_ref,
    # The flagged pooled share: narrow, the department's above it.
    "flagged", 200.0, 190.0, 220.0, 10.0, 9.0, 11.0,
    NA_real_, NA_real_, NA_real_, TRUE, FALSE, FALSE,
    # The unflagged pooled share: wide by the design effect, likewise.
    "unflagged", 200.0, 190.0, 220.0, 10.0, 5.0, 60.0,
    NA_real_, NA_real_, NA_real_, FALSE, FALSE, FALSE)
  states <- classify_antibiotic_share(share_tbl)
  expect_identical(names(states), c("flagged", "unflagged"))
  expect_identical(as.character(states),
                   c("no_benchmark", "above_pooled"))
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
