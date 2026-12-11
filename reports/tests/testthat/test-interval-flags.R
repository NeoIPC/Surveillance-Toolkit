# The stored intervals and flags beside neoipcr's figures, as §13.1 of its
# API-DESIGN.md gives them: the reports read the stored values and print open
# quartile sides as the measure's minimum and as open. These helpers are the
# shared read side; the table files call them and never re-derive a flag from
# a raw count.

test_that("stored_flag reads the stored value and fails flagged", {
  tbl <- tibble::tibble(
    sparse_data = c(TRUE, FALSE, NA),
    pooled = c(1, 2, 3))
  expect_identical(stored_flag(tbl, "sparse_data"), c(TRUE, FALSE, TRUE))
  # A column the dataset does not carry is no flag to read: an older shape
  # keeps the flag off.
  # NEOIPC-PERMANENT(dataset-format): this test pins that older-shape read;
  # see the marker at the head of reports/common/interval-flags.R.
  expect_identical(stored_flag(tbl, "df_low"), rep(FALSE, 3))
})

test_that("interval_display formats a closed interval", {
  fmt <- function(x) ifelse(is.na(x), NA_character_, sprintf("%.1f", x))
  expect_identical(
    interval_display(2.5, 12.3, FALSE, FALSE, 0, "open", fmt),
    paste0("2.5", "\u2013", "12.3"))
})

test_that("interval_display prints an open lower limit as the measure's minimum", {
  fmt <- function(x) ifelse(is.na(x), NA_character_, sprintf("%.1f", x))
  expect_identical(
    interval_display(NA_real_, 12.3, TRUE, FALSE, 0, "open", fmt),
    paste0("0.0", "\u2013", "12.3"))
  # The minimum of the measure, not 0: one per patient operated on.
  expect_identical(
    interval_display(NA_real_, 3.4, TRUE, FALSE, 1, "open", fmt),
    paste0("1.0", "\u2013", "3.4"))
})

test_that("interval_display prints an open upper limit as open", {
  fmt <- function(x) ifelse(is.na(x), NA_character_, sprintf("%.1f", x))
  expect_identical(
    interval_display(2.5, NA_real_, FALSE, TRUE, 0, "open", fmt),
    paste0("2.5", "\u2013", "open"))
})

test_that("interval_display leaves no text for a limit the row does not flag open", {
  # A stored dataset without the limit and without an open flag — the older
  # shape — gets no interval text, so the table merges nothing and the cell
  # reads the bare figure as it does today.
  fmt <- function(x) ifelse(is.na(x), NA_character_, sprintf("%.1f", x))
  expect_identical(
    interval_display(NA_real_, NA_real_, FALSE, FALSE, 0, "open", fmt),
    NA_character_)
})

test_that("format_ci_number formats like the merged column's formatter", {
  # gt's `fmt_number(decimals = 1, min_sep_threshold = 2)` on the same value,
  # so a pre-formatted interval text reads as the figure beside it: gt's
  # `format_num_to_str()` marks magnitudes from 10^(min_sep_threshold + 2) —
  # 10,000 at the call sites' threshold — whatever the decimals, read from its
  # source at gt 1.4.0.
  expect_identical(format_ci_number(12.34), "12.3")
  expect_identical(format_ci_number(99.9), "99.9")
  expect_identical(format_ci_number(1234.5, big_mark = ","), "1234.5")
  expect_identical(format_ci_number(999.5, big_mark = ","), "999.5")
  expect_identical(format_ci_number(1000, big_mark = ","), "1000.0")
  expect_identical(format_ci_number(9999.5, big_mark = ","), "9999.5")
  expect_identical(format_ci_number(10000, big_mark = ","), "10,000.0")
  expect_identical(format_ci_number(12345.6, big_mark = ","), "12,345.6")
  expect_identical(format_ci_number(2.5, decimal_mark = ","), "2,5")
  expect_identical(format_ci_number(0), "0.0")
  # Zero decimals leave no decimal point in the formatted text, and the
  # grouping path must not append a mark to a fraction that is not there.
  expect_identical(format_ci_number(12.6, decimals = 0L, big_mark = ","), "13")
  expect_identical(format_ci_number(1234.6, decimals = 0L, big_mark = ","),
               "1235")
  expect_identical(format_ci_number(NA_real_), NA_character_)
})

test_that("interval_display is vectorised row by row", {
  fmt <- function(x) ifelse(is.na(x), NA_character_, sprintf("%.1f", x))
  out <- interval_display(
    c(2.5, NA_real_, 1.0), c(12.3, 20.0, NA_real_),
    c(FALSE, TRUE, FALSE), c(FALSE, FALSE, TRUE),
    0, "open", fmt)
  expect_identical(
    out,
    c(paste0("2.5", "\u2013", "12.3"),
      paste0("0.0", "\u2013", "20.0"),
      paste0("1.0", "\u2013", "open")))
})

test_that("hide_engine_columns hides the workings under prefixes and suffixes", {
  data <- tibble::tibble(
    pooled = 1, effective_value = 2, sparse_data = TRUE,
    q1_ci_lower_open = FALSE, tested_ci_df = 3, ci_df_bsi = 4)
  tbl <- hide_engine_columns(gt::gt(data),
                             prefixes = c("", "tested_"),
                             suffixes = c("", "_bsi"))
  shown <- tbl$`_boxhead`$var[tbl$`_boxhead`$type != "hidden"]
  expect_identical(as.character(shown), "pooled")
  # Names the data lacks pass: an older shape hides nothing it has not
  # (NEOIPC-PERMANENT(dataset-format): see the marker at the head of
  # reports/common/interval-flags.R).
  plain <- hide_engine_columns(gt::gt(tibble::tibble(pooled = 1)))
  expect_equal(nrow(plain$`_data`), 1L)
})

# The threshold a dataset's rows were flagged against, which the sparse
# footnotes name: `calculate_reference_data()` and `calculate_department_data()`
# store it in the dataset's metadata, and `get_benchmark_data()` stores the one
# threshold it flagged the merged figures against as the join's own
# `sparse_threshold` member (API-DESIGN.md §13.1.2). The report prints the one
# its data carries, never a threshold of its own; a join spanning two dataset
# thresholds is refused by the engine, so the read never sees two.
join_ds <- function(table_names = "usage_density_rate_table", sparse_threshold,
                    own, ref) {
  slots <- stats::setNames(
    lapply(table_names, function(name)
      tibble::tibble(pooled_own = 1, pooled_ref = 2)),
    table_names)
  c(slots, list(dataset_names = c("own", "ref")),
    list(sparse_threshold = sparse_threshold),
    list(metadata = list(own = own, ref = ref)))
}

test_that("sparse_threshold_from reads the threshold a dataset stores", {
  expect_identical(
    sparse_threshold_from(list(metadata = list(sparse_threshold = 20L))), 20L)
  # The whole number as a double: `check_number_whole()` accepts one and the
  # calculation stores it as given.
  expect_identical(
    sparse_threshold_from(list(metadata = list(sparse_threshold = 20))), 20L)
})

test_that("sparse_threshold_from reads the threshold a join stores", {
  # The join's own member answers for the merged figures.
  expect_identical(
    sparse_threshold_from(join_ds(
      sparse_threshold = 20L,
      own = list(sparse_threshold = 20L),
      ref = list(sparse_threshold = 20L))),
    20L)
  # A dataset the join compares no table over keeps its own threshold in the
  # metadata — the state the report prints a not-comparable notice for — and
  # its figure stands in no table; the join's member names the threshold the
  # merged figures were flagged against, and the per-dataset entries are no
  # target of the read.
  expect_identical(
    sparse_threshold_from(join_ds(
      sparse_threshold = 20L,
      own = list(sparse_threshold = 20L),
      ref = list(sparse_threshold = 40L))),
    20L)
  # The member answers over entries that carry no threshold at all.
  expect_identical(
    sparse_threshold_from(join_ds(
      sparse_threshold = 20L, own = list(), ref = list())),
    20L)
  # The join's member as the engine stores it: `vapply(..., numeric(1))`
  # answers the threshold as a double, and the read normalizes it.
  expect_identical(
    sparse_threshold_from(join_ds(
      sparse_threshold = 20, own = list(), ref = list())),
    20L)
  # A benchmark of one unnamed dataset: its table's columns carry no
  # suffix, its metadata stands under the empty name, and the join's member
  # answers for the threshold as it does for a multi-dataset join.
  single <- list(
    usage_density_rate_table = tibble::tibble(pooled = 1),
    dataset_names = "",
    sparse_threshold = 20L,
    metadata = stats::setNames(list(list()), ""))
  expect_identical(sparse_threshold_from(single), 20L)
})

test_that("sparse_threshold_from keeps the default for a join serialized before the member", {
  # NEOIPC-PERMANENT(sparse-threshold-from-metadata): this test pins the
  # partner-data-file shape of that read; see the marker at
  # `sparse_threshold_from()` in reports/common/interval-flags.R.
  pre_member <- list(
    usage_density_rate_table = tibble::tibble(pooled_own = 1, pooled_ref = 2),
    dataset_names = c("own", "ref"),
    metadata = list(own = list(), ref = list()))
  expect_identical(sparse_threshold_from(pre_member), 16L)
})

test_that("sparse_threshold_from keeps the default for a stored dataset predating the member", {
  # NEOIPC-PERMANENT(sparse-threshold-from-metadata): this test pins that
  # older-shape read; see the marker at `sparse_threshold_from()` in
  # reports/common/interval-flags.R.
  expect_identical(sparse_threshold_from(NULL), 16L)
  expect_identical(sparse_threshold_from(list()), 16L)
  expect_identical(sparse_threshold_from(list(metadata = list())), 16L)
})

# One rule, one helper: the Partner Report's data step and
# `Generate-PartnerData.R` both build the department dataset through
# `calculate_partner_department_data()` — with a reference its threshold
# rides, and without one the engine's default stands; the comment on the
# helper in reports/common/interval-flags.R holds the reason. The fixture
# is the raw import shape; the join below stands as the report joins it,
# at the one threshold both datasets then carry.
test_that("calculate_partner_department_data takes the reference's threshold, and the default without one", {
  raw <- fixture_import_exposure_patients()
  plain <- calculate_partner_department_data(raw)
  expect_s3_class(plain, "neoipcr_rep_ds")
  expect_identical(plain$metadata$sparse_threshold, 16L)
  reference <- neoipcr::calculate_reference_data(raw, sparse_threshold = 20L)
  paired <- calculate_partner_department_data(raw, reference)
  expect_identical(paired$metadata$sparse_threshold, 20L)
  joined <- neoipcr::get_benchmark_data(own = paired, ref = reference)
  expect_identical(joined$sparse_threshold, 20)
})
