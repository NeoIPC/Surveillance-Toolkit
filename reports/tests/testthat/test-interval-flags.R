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

test_that("a table prints quartile intervals although one limit is open in every row", {
  # With 15 departments, the engine gives the first quartile no lower limit and
  # the third no upper one, in every row.
  open_ended <- tibble::tibble(
    q1_ci_lower = c(NA_real_, NA_real_), q1_ci_upper = c(NA_real_, 9.1),
    q1_ci_lower_open = TRUE)
  expect_true(any_quartile_interval(open_ended))
  expect_false(any_quartile_interval(open_ended[1L, ]))
  joined <- stats::setNames(open_ended, paste0(names(open_ended), "_share_ref"))
  expect_false(any_quartile_interval(joined))
  expect_true(any_quartile_interval(joined, c("_ref", "_share_ref")))
  # An earlier dataset has no such column, and a report without a reference no
  # such table.
  expect_false(any_quartile_interval(tibble::tibble(q1 = 2)))
  expect_false(any_quartile_interval(NULL))
})

# The marks of the string resources an English report formats its numbers with.
number_marks <- list(decimal_mark = ".", digit_group_separator = "\u202F")

test_that("format_ci_number prints limits as gt's own formatter renders them", {
  # The limits go through gt's own vector formatter at the string resources'
  # marks: four digits stand together, and five take the group mark.
  expect_identical(
    format_ci_number(c(12.34, 99.9, 999.5, 999.96, 1234.5, 9999.5, 12345.6,
                       0), number_marks),
    c("12.3", "99.9", "999.5", "1000.0", "1234.5", "9999.5",
      "12\u202F345.6", "0.0"))
  # Zero decimals leave no decimal point in the formatted text.
  expect_identical(format_ci_number(12.6, number_marks, decimals = 0L), "13")
  expect_identical(format_ci_number(1234.6, number_marks, decimals = 0L),
                   "1235")
  # gt itself prints the string "NA" for a missing limit; the interval text
  # must carry NA there, so `interval_display()` voids the whole text and the
  # cell keeps the bare figure.
  expect_identical(format_ci_number(NA_real_, number_marks), NA_character_)
  # A vector holding a present limit beside a missing one keeps each entry
  # its own truth: the present one formatted, the missing one still NA.
  expect_identical(format_ci_number(c(1.0, NA_real_), number_marks),
                   c("1.0", NA_character_))
})

test_that("format_ci_number stays what the tables' own formatter prints for the same figure", {
  # The figure beside an interval goes through `fmt_number()` with the marks
  # and the threshold that every table gives it.
  figures <- c(999.5, 999.96, 1000, 1234.5, 9999.5, 10000, 12345.6)
  for (mark in c(".", ",")) {
    marks <- utils::modifyList(number_marks, list(decimal_mark = mark))
    cells <- gt::gt(data.frame(figure = figures)) |>
      gt::fmt_number(columns = "figure", decimals = 1,
                     sep_mark = marks$digit_group_separator,
                     min_sep_threshold = 2, dec_mark = marks$decimal_mark) |>
      gt::extract_cells(columns = "figure", output = "plain")
    expect_identical(format_ci_number(figures, marks), cells)
  }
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

test_that("interval_display prints the limits of a sparse share as whole percents", {
  fmt <- function(x, ...) format_ci_number(x, number_marks, ...)
  # Row by row: the engine's whole limits lose their decimal, and a row that
  # is not marked keeps it, though its limits are whole numbers too.
  expect_identical(
    interval_display(c(14, 14), c(57, 57), FALSE, FALSE, 0, "open", fmt,
                     whole = c(TRUE, FALSE)),
    c("14\u201357", "14.0\u201357.0"))
  # The ends of the scale stay on it, without a sign.
  expect_identical(
    interval_display(c(0, -1e-9), c(100, 100 + 1e-9), FALSE, FALSE, 0, "open",
                     fmt, whole = TRUE),
    c("0\u2013100", "0\u2013100"))
  # A row without limits keeps its bare figure.
  expect_identical(
    interval_display(NA_real_, NA_real_, FALSE, FALSE, 0, "open", fmt,
                     whole = TRUE),
    NA_character_)
  # NEOIPC-PERMANENT(dataset-format): a dataset stored before the engine
  # rounded such limits holds them with decimals, and the text rounds them
  # outwards; see the marker at `interval_display()` in
  # reports/common/interval-flags.R. A limit that a binary fraction holds a
  # hair beside a whole number stays at that number.
  expect_identical(
    interval_display(c(14.9, 0.4, 7.0000000001), c(56.1, 99.2, 28.9999999999),
                     FALSE, FALSE, 0, "open", fmt, whole = TRUE),
    c("14\u201357", "0\u2013100", "7\u201329"))
  # An open side beside a whole limit.
  expect_identical(
    interval_display(c(NA_real_, 14), c(57, NA_real_), c(TRUE, FALSE),
                     c(FALSE, TRUE), 0, "open", fmt, whole = TRUE),
    c("0\u201357", "14\u2013open"))
})

test_that("a reference's rate prints a whole limit from 10 on without a decimal", {
  fmt <- function(x, ...) format_ci_number(x, number_marks, ...)
  # Below 10, a limit has 1 decimal; from 10 on, one with a decimal keeps it.
  expect_identical(
    interval_display(c(7, 9, 10, 10.1, 12), c(9, 10, 57, 57.2, 120),
                     FALSE, FALSE, 0, "open", fmt, reference_ratio = TRUE),
    c("7.0–9.0", "9.0–10", "10–57", "10.1–57.2", "12–120"))
  # A lower limit that is whole beside an upper one that is not.
  expect_identical(
    interval_display(c(43, 43), c(69.1, NA_real_), FALSE, c(FALSE, TRUE), 0,
                     "open", fmt, reference_ratio = TRUE),
    c("43.0–69.1", "43.0–open"))
  # A row that is none, such as a department's own rate or a share, keeps it.
  expect_identical(
    interval_display(c(12, 12), c(57, 57), FALSE, FALSE, 0, "open", fmt,
                     reference_ratio = c(TRUE, FALSE)),
    c("12–57", "12.0–57.0"))
  # The hair that the arithmetic of rounding leaves beside a whole number.
  expect_identical(
    interval_display(12 - 1e-9, 120 + 1e-9, FALSE, FALSE, 0, "open", fmt,
                     reference_ratio = TRUE),
    "12–120")
  # No text for a limit that is missing, and an open side as elsewhere.
  expect_identical(
    interval_display(c(NA_real_, NA_real_), c(57, 57), c(FALSE, TRUE), FALSE,
                     0, "open", fmt, reference_ratio = TRUE),
    c(NA_character_, "0.0–57"))
})

test_that("whole_percent_rows marks the shares that the reference flags as sparse", {
  data <- tibble::tibble(
    sparse_data = c(TRUE, TRUE, FALSE, NA),
    tested_sparse_data = c(FALSE, TRUE, FALSE, FALSE),
    sparse_data_share_ref = c(FALSE, FALSE, TRUE, FALSE))
  # A flag that no caller can read counts as raised, as in every other read.
  expect_identical(whole_percent_rows(data), c(TRUE, TRUE, FALSE, TRUE))
  # The total and a rate over days keep their decimal, flagged or not.
  expect_identical(whole_percent_rows(data, share = c(FALSE, TRUE, TRUE, TRUE)),
                   c(FALSE, TRUE, FALSE, TRUE))
  expect_identical(whole_percent_rows(data, prefix = "tested_"),
                   c(FALSE, TRUE, FALSE, FALSE))
  expect_identical(whole_percent_rows(data, suffix = "_share_ref"),
                   c(FALSE, FALSE, TRUE, FALSE))
  # NEOIPC-PERMANENT(dataset-format): a dataset stored before the flag keeps
  # its limits as they were printed; see the marker at the head of
  # reports/common/interval-flags.R.
  expect_identical(whole_percent_rows(data["sparse_data"], suffix = "_bsi"),
                   rep(FALSE, 4))
})

test_that("partner_ref_ci_texts prints whole percents for the pooled share alone", {
  sR <- list(interval_open = "open")
  fmt <- function(x, ...) format_ci_number(x, number_marks, ...)
  data <- tibble::tibble(
    pooled_ref = 33.3, ci_lower_ref = 14, ci_upper_ref = 57,
    q1_ci_lower_ref = 0, q1_ci_upper_ref = 25,
    q2_ci_lower_ref = 20, q2_ci_upper_ref = 50,
    q3_ci_lower_ref = 30, q3_ci_upper_ref = NA_real_,
    q3_ci_upper_open_ref = TRUE,
    sparse_data_ref = TRUE)
  # The engine stores a quartile's limits at one decimal in every row: each is
  # a department's figure, or a value between two.
  share <- partner_ref_ci_texts(data, sR, fmt, share = TRUE)
  expect_identical(share$pooled_ref_ci_text, "14\u201357")
  expect_identical(share$q2_ci_text_ref, "20.0\u201350.0")
  expect_identical(share$q3_ci_text_ref, "30.0\u2013open")
  fine <- partner_ref_ci_texts(dplyr::mutate(data, sparse_data_ref = FALSE),
                               sR, fmt, share = TRUE)
  expect_identical(fine$pooled_ref_ci_text, "14.0\u201357.0")
  # A rate's limits print as whole numbers from 10 on alone, flagged or not,
  # and its quartiles' limits as those of a share.
  low <- dplyr::mutate(data, ci_lower_ref = 7)
  rate <- partner_ref_ci_texts(low, sR, fmt, ratio = TRUE)
  expect_identical(rate$pooled_ref_ci_text, "7.0\u201357")
  expect_identical(rate$q2_ci_text_ref, "20.0\u201350.0")
  # Those of a figure that is neither keep their decimal.
  expect_identical(partner_ref_ci_texts(low, sR, fmt)$pooled_ref_ci_text,
                   "7.0\u201357.0")
  expect_identical(partner_ref_ci_texts(low, sR, fmt, share = TRUE)$pooled_ref_ci_text,
                   "7\u201357")
})

test_that("hide_engine_columns hides the workings under prefixes and suffixes", {
  data <- tibble::tibble(
    pooled = 1, effective_value = 2, sparse_data = TRUE,
    q1_ci_lower_open = FALSE, tested_ci_df = 3, ci_df_bsi = 4,
    few_departments = TRUE, tested_few_departments = TRUE,
    few_departments_bsi = FALSE, design_effect = 1.2,
    tested_design_effect = 1.4, design_effect_bsi = 1)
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

test_that("no_interval_notes tells few departments from an unestimable uncertainty", {
  sR <- list(
    few_departments_note = "few, long", few_departments_note_short = "few",
    no_interval_note = "none, long", no_interval_note_short = "none")
  data <- tibble::tibble(
    pooled = c(1, 2, 3, 4),
    few_departments = c(TRUE, FALSE, FALSE, TRUE))
  rows <- c(TRUE, TRUE, FALSE, FALSE)
  noted <- function(tbl) {
    notes <- tbl$`_footnotes`
    stats::setNames(as.character(notes$footnotes), notes$rownum)
  }
  # A figure that prints its interval takes neither note, whatever its flag.
  expect_identical(
    noted(no_interval_notes(gt::gt(data), sR, "pooled", rows,
                            few_departments = data$few_departments,
                            include_ci = TRUE)),
    c("1" = "few, long", "2" = "none, long"))
  expect_identical(
    noted(no_interval_notes(gt::gt(data), sR, "pooled", rows,
                            few_departments = data$few_departments,
                            include_ci = FALSE)),
    c("1" = "few", "2" = "none"))
  # A dataset stored before the flag tells no reason apart
  # (NEOIPC-PERMANENT(dataset-format): see the marker at the head of
  # reports/common/interval-flags.R).
  older <- data["pooled"]
  expect_identical(
    noted(no_interval_notes(gt::gt(older), sR, "pooled", rows,
                            few_departments =
                              stored_flag(older, "few_departments"),
                            include_ci = TRUE)),
    c("1" = "none, long", "2" = "none, long"))
  expect_identical(
    nrow(no_interval_notes(gt::gt(data), sR, "pooled", rep(FALSE, 4),
                           few_departments = data$few_departments,
                           include_ci = TRUE)$`_footnotes`),
    0L)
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

test_that("calculate_partner_department_data takes the design effects of a reference over all patients", {
  # The engine names the reference whose effects a department's figures took
  # in the metadata, and leaves a missing value where they took none.
  raw <- fixture_import_exposure_patients()
  reference <- neoipcr::calculate_reference_data(raw)
  paired <- calculate_partner_department_data(raw, reference)
  expect_type(paired$metadata$network_effects, "character")
  expect_false(is.na(paired$metadata$network_effects))
  expect_identical(
    calculate_partner_department_data(raw)$metadata$network_effects,
    NA_character_)
})

test_that("calculate_partner_department_data still calculates against a reference without design effects", {
  raw <- fixture_import_exposure_patients()
  reference <- neoipcr::calculate_reference_data(raw, sparse_threshold = 20L)
  of_a_class <- reference
  of_a_class$metadata$dataset_options$birth_weight_from <- 500L
  of_a_class$metadata$dataset_options$birth_weight_to <- 999L
  # NEOIPC-PERMANENT(dataset-format): this test pins the second of the two;
  # see the marker at `calculate_partner_department_data()` in
  # reports/common/interval-flags.R.
  before_ssi_rate <- reference
  before_ssi_rate$ssi_rate_table <- NULL
  plain <- neoipcr::calculate_department_data(raw, sparse_threshold = 20L)
  for (without in list(of_a_class, before_ssi_rate)) {
    paired <- calculate_partner_department_data(raw, without)
    # The reference's threshold rides here as well.
    expect_identical(paired$metadata$sparse_threshold, 20L)
    expect_identical(paired$metadata$network_effects, NA_character_)
    expect_identical(paired$usage_density_rate_table,
                     plain$usage_density_rate_table)
  }
})

test_that("a department over a class takes the design effects of the overall reference beside the class's", {
  raw <- fixture_import_exposure_patients()
  overall <- neoipcr::calculate_reference_data(raw, sparse_threshold = 20L)
  of_a_class <- overall
  of_a_class$metadata$dataset_options$birth_weight_from <- 500L
  paired <- calculate_partner_department_data(
    raw, of_a_class, overall_reference_data = overall)
  against_overall <- calculate_partner_department_data(raw, overall)
  expect_false(is.na(paired$metadata$network_effects))
  expect_identical(paired$metadata$network_effects,
                   against_overall$metadata$network_effects)
  expect_identical(paired$metadata$sparse_threshold, 20L)
  expect_identical(paired$usage_density_rate_table,
                   against_overall$usage_density_rate_table)

  # Whoever builds the report hears of the missing effects, and of the remedy
  # where there is one.
  caution <- function(own, ref) {
    network_effects_caution(neoipcr::get_benchmark_data(own = own, ref = ref))
  }
  expect_null(caution(paired, of_a_class))
  expect_null(caution(against_overall, overall))
  without <- calculate_partner_department_data(raw, of_a_class)
  expect_match(caution(without, of_a_class),
               "without the network's design effects", fixed = TRUE)
  expect_match(caution(without, of_a_class), "from the overall reference",
               fixed = TRUE)
  expect_no_match(caution(without, overall), "from the overall reference",
                  fixed = TRUE)
  expect_null(network_effects_caution(
    neoipcr::get_benchmark_data(own = without)))
})

test_that("a reference over all patients gives its own design effects, whatever stands beside it", {
  raw <- fixture_import_exposure_patients()
  overall <- neoipcr::calculate_reference_data(raw)
  other <- overall
  other$usage_density_rate_table$design_effect <- 2.5
  taken <- function(...) {
    calculate_partner_department_data(raw, ...)$metadata$network_effects
  }
  expect_false(identical(taken(other), taken(overall)))
  expect_identical(taken(overall, other), taken(overall))
  expect_identical(taken(overall, overall), taken(overall))
})

test_that("an overall reference that cannot lend its design effects is refused", {
  raw <- fixture_import_exposure_patients()
  overall <- neoipcr::calculate_reference_data(raw)
  of_a_class <- overall
  of_a_class$metadata$dataset_options$birth_weight_from <- 500L
  expect_error(
    calculate_partner_department_data(raw, NULL, overall),
    class = "neoipc_overall_reference_alone")
  # Either one with the other threshold belongs to another edition.
  other_threshold <- neoipcr::calculate_reference_data(
    raw, sparse_threshold = 20L)
  expect_error(
    calculate_partner_department_data(raw, of_a_class, other_threshold),
    class = "neoipc_overall_reference_threshold")
  other_class <- other_threshold
  other_class$metadata$dataset_options$birth_weight_from <- 500L
  expect_error(
    calculate_partner_department_data(raw, other_class, overall),
    class = "neoipc_overall_reference_threshold")
  # And so does one of another period, on either side of it, or without a
  # limit where the other has one.
  of_period <- function(reference, from, to) {
    reference$metadata$dataset_options["surveillance_end_from"] <-
      list(if (!is.null(from)) as.Date(from))
    reference$metadata$dataset_options["surveillance_end_to"] <-
      list(if (!is.null(to)) as.Date(to))
    reference
  }
  year <- of_period(of_a_class, "2024-01-01", "2024-12-31")
  for (other in list(c("2023-01-01", "2024-12-31"),
                     c("2024-01-01", "2025-12-31"))) {
    expect_error(
      calculate_partner_department_data(
        raw, year, of_period(overall, other[[1]], other[[2]])),
      paste("2024-01-01 to 2024-12-31 for the one compared with and",
            paste(other, collapse = " to "), "for the overall one"),
      class = "neoipc_overall_reference_period")
  }
  expect_error(calculate_partner_department_data(raw, year, overall),
               "open to open for the overall one",
               class = "neoipc_overall_reference_period")
  expect_no_error(calculate_partner_department_data(
    raw, year, of_period(overall, "2024-01-01", "2024-12-31")))
  # One that is itself a class's was named by mistake, so its figures must not
  # go out without the effects that were asked for.
  expect_error(
    calculate_partner_department_data(raw, of_a_class, of_a_class),
    class = "neoipcr_ref_not_whole_range")
})

# The top-level expressions of the two scripts that calculate a department's
# figures. Neither can run here without a DHIS2 instance.
script_expressions <- function() {
  purled <- knitr::purl(report_path("Partner-Report", "_setup.qmd"),
                        quiet = TRUE, output = tempfile(fileext = ".R"))
  on.exit(unlink(purled))
  list(
    generator = parse(report_path("Partner-Report", "Generate-PartnerData.R"),
                      keep.source = FALSE),
    report = parse(purled, keep.source = FALSE))
}

# What the expressions warn of, run over the given values.
warnings_of <- function(expressions, ...) {
  warned <- character(0)
  frame <- list2env(list(...))
  frame$logWarn <- function(message, ...) warned <<- c(warned, message)
  frame$logInfo <- frame$logDebug <- function(...) invisible(NULL)
  for (expression in as.list(expressions)) eval(expression, frame)
  warned
}

# The report says nothing of missing design effects, so this is their one sign.
test_that("both scripts warn where a department's figures took no design effects", {
  raw <- fixture_import_exposure_patients()
  reference <- neoipcr::calculate_reference_data(raw)
  joined <- function(own) neoipcr::get_benchmark_data(own = own, ref = reference)
  without <- joined(neoipcr::calculate_department_data(raw))
  with <- joined(calculate_partner_department_data(raw, reference))
  for (expressions in script_expressions()) {
    about <- Filter(\(e) "effects_caution" %in% all.names(e),
                    as.list(expressions))
    # The two scripts have the join under different names.
    warned <- function(join) {
      warnings_of(about, benchmark_data = join, output_data = join)
    }
    expect_match(warned(without), "without the network's design effects",
                 fixed = TRUE)
    expect_length(warned(with), 0L)
  }
})

test_that("the report warns that it ignores an overall reference beside calculated figures", {
  stored <- withr::local_tempfile(fileext = ".json")
  write_lf(as.character(jsonlite::serializeJSON(
    fixture_calc_benchmark_dataset())), stored)
  branch <- Filter(
    \(e) is.call(e) && identical(e[[1]], quote(`if`)) &&
      identical(e[[2]], quote(!is.null(params$partnerDataFile))),
    as.list(script_expressions()$report))
  expect_length(branch, 1L)
  source(report_path("common", "legacy-dataset.R"), local = TRUE)
  warned <- function(overall) {
    warnings_of(
      branch, reference_data = NULL,
      params = list(partnerDataFile = stored,
                    overallReferenceDataFile = overall),
      rename_legacy_antibiotic_table = rename_legacy_antibiotic_table)
  }
  expect_match(warned("overall.json"), "ignoring overallReferenceDataFile",
               fixed = TRUE)
  expect_length(warned(NULL), 0L)
})

# A call that leaves a reference out still gives a dataset and a join.
test_that("both scripts hand both references to the calculation", {
  find_calls <- function(e) {
    if (!is.call(e)) return(list())
    c(if (identical(e[[1]], quote(calculate_partner_department_data))) list(e),
      unlist(lapply(as.list(e)[-1], find_calls), recursive = FALSE))
  }
  scripts <- script_expressions()
  for (script in list(
    list(expressions = scripts$generator,
         paths = list(quote(referenceDataFile),
                      quote(overallReferenceDataFile))),
    list(expressions = scripts$report,
         paths = list(quote(params$referenceDataFile),
                      quote(params$overallReferenceDataFile))))) {
    expressions <- script$expressions
    calls <- unlist(lapply(expressions, find_calls), recursive = FALSE)
    expect_length(calls, 1L)
    expect_identical(calls[[1]]$reference_data, quote(reference_data))
    expect_identical(calls[[1]]$overall_reference_data,
                     quote(overall_reference_data))
    source_text <- paste(vapply(expressions, function(e) {
      paste(deparse(e), collapse = "\n")
    }, character(1)), collapse = "\n")
    for (read in c(
      call("<-", quote(reference_data),
           call("read_reference_file", script$paths[[1]])),
      call("<-", quote(overall_reference_data),
           call("read_reference_file", script$paths[[2]])))) {
      expect_match(source_text, deparse(read), fixed = TRUE)
    }
  }
})

test_that("calculate_partner_department_data passes on every other refusal of a reference", {
  # A reference whose list of withheld cells is damaged could hide a withheld
  # effect, so the calculation stops instead of leaving the effects out.
  raw <- fixture_import_exposure_patients()
  damaged <- neoipcr::calculate_reference_data(raw)
  damaged$withheld <- data.frame(cell = 1L)
  expect_error(calculate_partner_department_data(raw, damaged),
               class = "neoipcr_malformed_withheld_index")
})
