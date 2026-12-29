# The risk-density table as the clustering engine stores it: the interval
# texts merge into the figure's cell, an open side prints the measure's
# minimum or the word for open, a figure without an interval stands bare with
# the no-interval note, and the stored flags — not the raw counts — choose the
# footnotes. The reference-data stand-in is the shape
# `neoipcr::get_usage_density_rate_table()` returns at the engine commit the
# fixtures are built against, its columns as the getter's documentation names
# them.

local_requireNamespace_neoipcr <- function() {
  if (!requireNamespace("neoipcr", quietly = TRUE)) {
    rlang::abort(paste0(
      "neoipcr is not installed; the table chunks ask it for the cached ",
      "table. Install the commit the report fixtures are built against ",
      "(reports/tests/fixtures/neoipcr-commit)."))
  }
}

# The row groups the table's own `tab_row_group()` calls build must all
# stand: gt refuses a `row_group_order()` over an id no row carries, so the
# fixture covers the vascular-catheter, ventilatory-support, other, and
# antibiotic groups.
interval_fixture <- function() {
  tibble::tibble(
    factor = c("cvc", "pvc", "inv", "vs", "ab", "human_milk", "w"),
    n = c(1200L, 11L, 800L, 900L, 700L, 300L, 500L),
    pooled = c(2.5, 0.5, 0.3, 4.0, 1.5, 1.2, 0.9),
    ci_lower = c(1.2, 0.01, NA, 2.0, 0.2, 0.8, 0.6),
    ci_upper = c(3.4, 1.8, NA, NA, 12.0, 1.9, 1.4),
    effective_value = c(1100, 9, 5, 850, 30, 280, 460),
    ci_df = c(11, 8, NA, 15, 4, 9, 12),
    no_interval = c(FALSE, FALSE, TRUE, FALSE, FALSE, FALSE, FALSE),
    sparse_data = c(FALSE, TRUE, FALSE, FALSE, FALSE, FALSE, FALSE),
    df_low = c(FALSE, FALSE, FALSE, FALSE, TRUE, FALSE, FALSE),
    few_patients = rep(FALSE, 7),
    n_contributing_patients = rep(NA_integer_, 7),
    q1 = c(1.0, 0.8, 0.5, 2.0, 1.0, 0.7, 0.6),
    q2 = c(2.0, 1.5, 1.2, 3.0, 2.2, 1.6, 1.4),
    q3 = c(3.0, 2.5, 2.1, 4.5, 3.3, 2.4, 2.0),
    q1_ci_lower = c(0.5, 0.3, 0.2, 1.0, 0.6, 0.4, 0.3),
    q1_ci_upper = c(1.5, 1.2, 1.0, 2.5, 1.4, 1.2, 1.1),
    q2_ci_lower = c(1.4, 1.0, 0.9, 2.2, 1.7, 1.2, 1.0),
    q2_ci_upper = c(2.6, 2.0, 1.8, 3.8, 2.8, 2.2, 1.9),
    q3_ci_lower = c(2.0, 1.8, 1.5, 3.2, 2.5, 1.9, 1.6),
    q3_ci_upper = c(4.1, 3.4, 3.0, NA, 4.4, 3.3, 2.9),
    q1_ci_lower_open = rep(FALSE, 7),
    q1_ci_upper_open = rep(FALSE, 7),
    q2_ci_lower_open = rep(FALSE, 7),
    q2_ci_upper_open = rep(FALSE, 7),
    q3_ci_lower_open = rep(FALSE, 7),
    q3_ci_upper_open = c(FALSE, FALSE, FALSE, TRUE, FALSE, FALSE, FALSE),
    q1_zero_note = c(FALSE, FALSE, FALSE, TRUE, FALSE, FALSE, FALSE),
    zero_departments = c(0L, 0L, 0L, 3L, 0L, 0L, 0L),
    entering_departments = c(20L, 20L, 20L, 10L, 20L, 20L, 20L),
    quartile_departments = rep(20L, 7))
}

reference_fixture <- function() {
  structure(
    list(usage_density_rate_table = interval_fixture()),
    class = c("neoipcr_ref_ds", "neoipcr_rep_ds", "list"))
}

test_that("the merged cells print the stored intervals, open sides included", {
  local_requireNamespace_neoipcr()
  tbl <- render_case("Reference-Report", "all", "reference_data",
                     reference_fixture(), "tbl-risk-density-rates")
  pooled <- body_cells(tbl, header_en$pooled)
  expect_equal(pooled[[1]], "2.5 (1.2\u20133.4)")
  expect_equal(pooled[[3]], "0.3")
  q3 <- body_cells(tbl, header_en$q3)
  expect_equal(q3[[1]], "3.0 (2.0\u20134.1)")
  expect_equal(q3[[4]], "4.5 (3.2\u2013open)")
  expect_equal(engine_workings_shown(tbl), character(0))
})

test_that("the stored flags choose the footnotes", {
  local_requireNamespace_neoipcr()
  tbl <- render_case("Reference-Report", "all", "reference_data",
                     reference_fixture(), "tbl-risk-density-rates")
  notes <- tbl$`_footnotes`
  body_notes <- notes[notes$locname == "data", ]
  count_notes <- body_notes[body_notes$colname == header_en$count, ]
  pooled_notes <- body_notes[body_notes$colname == header_en$pooled, ]
  q1_notes <- body_notes[body_notes$colname == header_en$q1, ]
  notes_text <- paste(unlist(body_notes$footnotes), collapse = "\n")
  expect_match(notes_text, "fewer than 16 independent events", fixed = TRUE)
  # Interval mode prints the long form of the no-interval note, naming the
  # absent confidence interval, on the figure it qualifies — the short form,
  # which also contains "cannot be estimated", would not say so.
  pooled_notes_by_row <- cell_footnotes(tbl, header_en$pooled)
  expect_equal(pooled_notes_by_row[["3"]],
    "Its uncertainty cannot be estimated from the data, so it has no confidence interval.")
  expect_match(pooled_notes_by_row[["5"]], "fewer than 8 degrees of freedom",
               fixed = TRUE)
  expect_match(notes_text, "None recorded in 3 of 10 departments",
               fixed = TRUE)
  expect_equal(nrow(count_notes), 1L)
  expect_equal(nrow(pooled_notes), 2L)
  expect_equal(nrow(q1_notes), 1L)
  expect_equal(engine_workings_shown(tbl), character(0))
})

# The threshold the footnotes name is the one the calculation stored in the
# dataset (API-DESIGN.md §13.1.2): a dataset calculated at another threshold
# prints that number, not one the report owns.
test_that("the dataset's stored threshold names the footnotes", {
  local_requireNamespace_neoipcr()
  dataset <- reference_fixture()
  dataset$metadata <- list(sparse_threshold = 20L)
  tbl <- render_case("Reference-Report", "all", "reference_data",
                     dataset, "tbl-risk-density-rates")
  notes_text <- paste(unlist(tbl$`_footnotes`$footnotes), collapse = "\n")
  expect_match(notes_text, "fewer than 20 independent events", fixed = TRUE)
  expect_no_match(notes_text, "fewer than 16", fixed = TRUE)
})

test_that("without intervals the notes still tell sparse and no-interval rows apart", {
  local_requireNamespace_neoipcr()
  # The third row as the engine stores a figure that merely has no estimable
  # interval: `no_interval` forces `sparse_data` true however large the
  # denominator, so the count behind it (900 effective patient-days here)
  # clears the threshold and the row must not be called sparse.
  fixture <- interval_fixture()
  fixture$sparse_data[3] <- TRUE
  fixture$effective_value[3] <- 900
  tbl <- render_case("Reference-Report", "none", "reference_data",
                     structure(list(usage_density_rate_table = fixture),
                               class = c("neoipcr_ref_ds", "neoipcr_rep_ds",
                                         "list")),
                     "tbl-risk-density-rates")
  notes <- tbl$`_footnotes`
  body_notes <- notes[notes$locname == "data", ]
  count_notes <- body_notes[body_notes$colname == header_en$count, ]
  pooled_notes <- body_notes[body_notes$colname == header_en$pooled, ]
  expect_equal(unique(as.character(count_notes$footnotes)),
               "The equivalent of fewer than 16 independent events; the rate is uncertain.")
  expect_equal(nrow(count_notes), 1L)
  expect_equal(unique(as.character(pooled_notes$footnotes)),
               "Its uncertainty cannot be estimated from the data.")
  expect_equal(nrow(pooled_notes), 1L)
  expect_equal(engine_workings_shown(tbl), character(0))
})

# The detection table's engine shape, its two shares and their flags:
# `bsi` carries no tested share, as the form records no blood culture.
detection_fixture <- function(flags = TRUE) {
  t <- tibble::tibble(
    inf = c("ssi", "hap", "nec", "bsi"),
    n = c(120L, 90L, 40L, 70L),
    tested = c(200L, 160L, 5L, 140L),
    pooled = c(60.0, 50.0, 80.0, 30.0),
    ci_lower = c(45.0, 35.0, NA, 22.0),
    ci_upper = c(75.0, 70.0, NA, 40.0),
    effective_value = c(110, 85, 30, 60),
    ci_df = c(14, 12, NA, 11),
    q1 = c(55, 50, 60, 0),
    q2 = c(60, 55, 65, 25),
    q3 = c(70, 65, 75, 45),
    q1_ci_lower = c(40, 38, 45, 0),
    q1_ci_upper = c(70, 65, 72, 30),
    q2_ci_lower = c(50, 48, 55, 20),
    q2_ci_upper = c(72, 70, 78, 35),
    q3_ci_lower = c(65, 60, 68, 40),
    q3_ci_upper = c(NA, 78, 85, 55),
    q1_ci_lower_open = rep(FALSE, 4),
    q1_ci_upper_open = rep(FALSE, 4),
    q2_ci_lower_open = rep(FALSE, 4),
    q2_ci_upper_open = rep(FALSE, 4),
    q3_ci_lower_open = rep(FALSE, 4),
    q3_ci_upper_open = c(TRUE, FALSE, FALSE, FALSE),
    q1_zero_note = c(FALSE, FALSE, FALSE, TRUE),
    zero_departments = c(0L, 0L, 0L, 2L),
    entering_departments = rep(12L, 4),
    quartile_departments = rep(12L, 4),
    total = c(250L, 210L, 60L, 300L),
    tested_pooled = c(80.0, 85.0, 66.7, NA_real_),
    tested_ci_lower = c(60.5, 70.0, 55.0, NA_real_),
    tested_ci_upper = c(92.0, NA, 80.0, NA_real_))
  if (flags) {
    t <- t |> cbind(tibble::tibble(
      no_interval = c(FALSE, FALSE, TRUE, FALSE),
      sparse_data = rep(FALSE, 4),
      df_low = rep(FALSE, 4),
      few_patients = rep(FALSE, 4),
      n_contributing_patients = rep(NA_integer_, 4),
      tested_no_interval = rep(FALSE, 4),
      tested_sparse_data = c(FALSE, FALSE, TRUE, FALSE),
      tested_df_low = rep(FALSE, 4),
      tested_effective_value = c(150, 120, 4, NA_real_),
      tested_ci_df = c(13, 10, 3, NA_real_),
      tested_few_patients = rep(FALSE, 4),
      tested_n_contributing_patients = rep(NA_integer_, 4),
      tested_q1 = c(70, 75, 60, NA_real_),
      tested_q2 = c(80, 82, 70, NA_real_),
      tested_q3 = c(88, 90, 80, NA_real_),
      tested_q1_ci_lower = c(55, 60, 48, NA_real_),
      tested_q1_ci_upper = c(78, 80, 68, NA_real_),
      tested_q2_ci_lower = c(68, 74, 60, NA_real_),
      tested_q2_ci_upper = c(86, 88, 78, NA_real_),
      tested_q3_ci_lower = c(79, 84, 72, NA_real_),
      tested_q3_ci_upper = c(95, 97, 88, NA_real_),
      tested_q1_ci_lower_open = rep(FALSE, 4),
      tested_q1_ci_upper_open = rep(FALSE, 4),
      tested_q2_ci_lower_open = rep(FALSE, 4),
      tested_q2_ci_upper_open = rep(FALSE, 4),
      tested_q3_ci_lower_open = rep(FALSE, 4),
      tested_q3_ci_upper_open = rep(FALSE, 4),
      tested_q1_zero_note = rep(FALSE, 4),
      tested_zero_departments = rep(0L, 4),
      tested_entering_departments = rep(12L, 4),
      tested_quartile_departments = rep(12L, 4)))
  }
  if (!flags) {
    # An engine-shaped table from before the interval flags: plain bounds,
    # no flags; the tested denominator stands in for the flag below.
    t$tested[[1]] <- 10L
  }
  structure(list(
    infectious_agent_detection_rate_per_inf_type_table = t),
    class = c("neoipcr_ref_ds", "neoipcr_rep_ds", "list"))
}

detection_flags <- function(tbl) {
  notes <- tbl$`_footnotes`
  notes[notes$locname == "data", ]
}

test_that("the detection table merges both shares' stored intervals", {
  local_requireNamespace_neoipcr()
  tbl <- render_case("Reference-Report", "all", "reference_data",
                     detection_fixture(), "tbl-infectious-agent-detection-rate")
  # This table shows the default pattern, which wraps the interval under a
  # configuration that prints both pooled and quartile intervals.
  cells <- function(column) {
    gsub("[[:space:]]+|<br>", " ", body_cells(tbl, column), perl = FALSE)
  }
  expect_equal(cells(header_en$pooled)[[1]], "60.0 (45.0\u201375.0)")
  expect_equal(cells(header_en$tested)[[1]], "80.0 (60.5\u201392.0)")
  expect_equal(cells(header_en$q3)[[1]], "70.0 (65.0\u2013open)")
  expect_equal(body_cells(tbl, header_en$pooled)[[3]], "80.0")
  expect_equal(engine_workings_shown(tbl), character(0))
})

test_that("the detection table's notes follow the stored flags", {
  local_requireNamespace_neoipcr()
  tbl <- render_case("Reference-Report", "all", "reference_data",
                     detection_fixture(), "tbl-infectious-agent-detection-rate")
  body_notes <- detection_flags(tbl)
  text <- paste(unlist(body_notes$footnotes), collapse = "\n")
  expect_match(text, "16 independent infections of this type in the denominator",
               fixed = TRUE)
  expect_match(text, "cannot be estimated", fixed = TRUE)
  expect_match(text, "None recorded in 2 of 12 departments", fixed = TRUE)
  expect_match(text, "no share tested", fixed = TRUE)
  expect_equal(nrow(body_notes[body_notes$colname == header_en$pooled, ]), 1L)
  expect_equal(engine_workings_shown(tbl), character(0))
})

# The incidence-density table, inline pattern, its rows covering the two
# row groups the chunk builds.
incidence_fixture <- function() {
  tibble::tibble(
    inf = c("si", "bsi", "nec"),
    n = c(900L, 40L, 9L),
    pooled = c(1.8, 0.7, 0.4),
    ci_lower = c(1.1, NA, 0.1),
    ci_upper = c(2.9, NA, 1.6),
    effective_value = c(850, 30, 7),
    ci_df = c(14, NA, 5),
    no_interval = c(FALSE, TRUE, FALSE),
    sparse_data = c(FALSE, FALSE, TRUE),
    df_low = rep(FALSE, 3),
    few_patients = rep(FALSE, 3),
    n_contributing_patients = rep(NA_integer_, 3),
    q1 = c(0.8, 0.3, 0.2),
    q2 = c(1.5, 0.6, 0.5),
    q3 = c(3.0, 1.2, 0.9),
    q1_ci_lower = c(0.4, 0.1, 0.05),
    q1_ci_upper = c(1.1, 0.5, 0.4),
    q2_ci_lower = c(1.0, 0.4, 0.3),
    q2_ci_upper = c(2.1, 0.9, 0.8),
    q3_ci_lower = c(2.0, 0.8, 0.6),
    q3_ci_upper = c(NA, 1.8, 1.4),
    q1_ci_lower_open = rep(FALSE, 3),
    q1_ci_upper_open = rep(FALSE, 3),
    q2_ci_lower_open = rep(FALSE, 3),
    q2_ci_upper_open = rep(FALSE, 3),
    q3_ci_lower_open = rep(FALSE, 3),
    q3_ci_upper_open = c(TRUE, FALSE, FALSE),
    q1_zero_note = rep(FALSE, 3),
    zero_departments = rep(0L, 3),
    entering_departments = rep(15L, 3),
    quartile_departments = rep(15L, 3))
}

test_that("the incidence table merges stored intervals with open sides", {
  local_requireNamespace_neoipcr()
  tbl <- render_case("Reference-Report", "all", "reference_data",
                     structure(
                       list(incidence_density_rate_table = incidence_fixture()),
                       class = c("neoipcr_ref_ds", "neoipcr_rep_ds", "list")),
                     "tbl-incidence-density-rates")
  expect_equal(body_cells(tbl, header_en$pooled)[[1]], "1.8 (1.1\u20132.9)")
  expect_equal(body_cells(tbl, header_en$pooled)[[2]], "0.7")
  expect_equal(body_cells(tbl, header_en$q3)[[1]], "3.0 (2.0\u2013open)")
  text <- paste(unlist(tbl$`_footnotes`$footnotes), collapse = "\n")
  expect_match(text, "cannot be estimated", fixed = TRUE)
  expect_match(text, "fewer than 16 independent events", fixed = TRUE)
  expect_equal(engine_workings_shown(tbl), character(0))
})

test_that("the resistance-test table merges stored intervals and flags", {
  local_requireNamespace_neoipcr()
  tbl <- render_case("Reference-Report", "all", "reference_data", structure(
    list(resistance_test_rate_table = tibble::tibble(
      abr = c("amp", "gen"),
      i = c(1, 2),
      cond = c("none", "if_3gcr"),
      n = c(400L, 8L),
      pooled = c(72.5, 12.5),
      ci_lower = c(65.0, NA_real_),
      ci_upper = c(80.1, NA_real_),
      effective_value = c(380, 6),
      ci_df = c(15, NA_real_),
      no_interval = c(FALSE, TRUE),
      sparse_data = c(FALSE, TRUE),
      df_low = rep(FALSE, 2),
      few_patients = rep(FALSE, 2),
      n_contributing_patients = rep(NA_integer_, 2),
      q1 = c(60, 8),
      q2 = c(70, 12),
      q3 = c(85, 20),
      q1_ci_lower = c(50, 5),
      q1_ci_upper = c(66, 10),
      q2_ci_lower = c(62, 9),
      q2_ci_upper = c(78, 18),
      q3_ci_lower = c(72, 15),
      q3_ci_upper = c(NA_real_, 30),
      q1_ci_lower_open = rep(FALSE, 2),
      q1_ci_upper_open = rep(FALSE, 2),
      q2_ci_lower_open = rep(FALSE, 2),
      q2_ci_upper_open = rep(FALSE, 2),
      q3_ci_lower_open = rep(FALSE, 2),
      q3_ci_upper_open = c(TRUE, FALSE),
      q1_zero_note = rep(FALSE, 2),
      zero_departments = rep(0L, 2),
      entering_departments = rep(11L, 2),
      quartile_departments = rep(11L, 2))),
    class = c("neoipcr_ref_ds", "neoipcr_rep_ds", "list")),
    label = "tbl-resistance-test-rate")
  pooled <- gsub("[[:space:]]+|<br>", " ", body_cells(tbl, header_en$pooled))
  expect_equal(pooled[[1]], "72.5 (65.0\u201380.1)")
  expect_equal(pooled[[2]], "12.5")
  q3 <- gsub("[[:space:]]+|<br>", " ", body_cells(tbl, header_en$q3))
  expect_equal(q3[[1]], "85.0 (72.0\u2013open)")
  text <- paste(unlist(tbl$`_footnotes`$footnotes), collapse = "\n")
  expect_match(text, "cannot be estimated", fixed = TRUE)
  expect_equal(engine_workings_shown(tbl), character(0))
})

# The secondary-BSI table reads its stored slot directly, so the case needs
# no installed neoipcr; the follow-up share keeps its raw-count note.
test_that("the secondary-BSI table merges stored intervals and flags", {
  tbl <- render_case("Reference-Report", "all", "reference_data", list(
    secondary_bsi_rate_table = tibble::tibble(
      event_type_key = c("ssi", "hap"),
      n = c(700L, 12L),
      pooled = c(2.5, 4.0),
      ci_lower = c(1.2, NA_real_),
      ci_upper = c(3.4, NA_real_),
      effective_value = c(650, 8),
      ci_df = c(13, NA_real_),
      no_interval = c(FALSE, TRUE),
      sparse_data = c(FALSE, TRUE),
      df_low = rep(FALSE, 2),
      few_patients = rep(FALSE, 2),
      n_contributing_patients = rep(NA_integer_, 2),
      q1 = c(1.0, 2.0),
      q2 = c(2.0, 3.5),
      q3 = c(3.0, 5.0),
      q1_ci_lower = c(0.5, 1.0),
      q1_ci_upper = c(1.5, 2.8),
      q2_ci_lower = c(1.4, 2.6),
      q2_ci_upper = c(2.6, 4.4),
      q3_ci_lower = c(2.0, 4.0),
      q3_ci_upper = c(4.1, NA_real_),
      q1_ci_lower_open = rep(FALSE, 2),
      q1_ci_upper_open = rep(FALSE, 2),
      q2_ci_lower_open = rep(FALSE, 2),
      q2_ci_upper_open = rep(FALSE, 2),
      q3_ci_lower_open = rep(FALSE, 2),
      q3_ci_upper_open = c(FALSE, TRUE),
      q1_zero_note = rep(FALSE, 2),
      zero_departments = rep(0L, 2),
      entering_departments = rep(14L, 2),
      quartile_departments = rep(14L, 2),
      followup_n = c(650L, 9L),
      total_n = c(710L, 11L),
      followup_pooled = c(91.5, 81.8),
      followup_q1 = c(88, 75),
      followup_q2 = c(92, 82),
      followup_q3 = c(96, 90))),
    label = "tbl-secondary-bsi-rates")
  expect_equal(body_cells(tbl, header_en$pooled)[[1]], "2.5 (1.2\u20133.4)")
  expect_equal(body_cells(tbl, header_en$pooled)[[2]], "4.0")
  expect_equal(body_cells(tbl, header_en$q3)[[2]], "5.0 (4.0\u2013open)")
  text <- paste(unlist(tbl$`_footnotes`$footnotes), collapse = "\n")
  expect_match(text, "cannot be estimated", fixed = TRUE)
  # The hap row's 11 infections of the type stand below the threshold (9 of
  # them followed up): the follow-up share's note names all infections of the
  # type, without an interval clause — the share has no interval of its own.
  # The count carries no second sparse note beyond the no-interval note on
  # the pooled cell: the rate's stored flag stands on this row, but its
  # interval cannot be estimated, and the no-interval note takes its place.
  expect_match(text,
               "16 independent infections of this type",
               fixed = TRUE)
  expect_equal(engine_workings_shown(tbl), character(0))
})

# A two-row secondary-BSI table with its follow-up shares all above the
# threshold: the rows' own sparse rendering is the only note left, so the
# two tests that use it — "follows the stored flag over the raw count" and
# "from before the engine notes the raw counts" — see one note column.
sec_bsi_flag_fixture <- function(sparse) {
  tibble::tibble(
    event_type_key = c("ssi", "hap"),
    n = c(700L, 12L),
    pooled = c(2.5, 4.0),
    ci_lower = c(1.2, 2.1),
    ci_upper = c(3.4, 6.2),
    effective_value = c(650, 8),
    ci_df = c(13, 9),
    no_interval = rep(FALSE, 2),
    sparse_data = sparse,
    df_low = rep(FALSE, 2),
    few_patients = rep(FALSE, 2),
    n_contributing_patients = rep(NA_integer_, 2),
    q1 = c(1.0, 2.0),
    q2 = c(2.0, 3.5),
    q3 = c(3.0, 5.0),
    q1_ci_lower = c(0.5, 1.0),
    q1_ci_upper = c(1.5, 2.8),
    q2_ci_lower = c(1.4, 2.6),
    q2_ci_upper = c(2.6, 4.4),
    q3_ci_lower = c(2.0, 4.0),
    q3_ci_upper = c(4.1, 6.0),
    q1_ci_lower_open = rep(FALSE, 2),
    q1_ci_upper_open = rep(FALSE, 2),
    q2_ci_lower_open = rep(FALSE, 2),
    q2_ci_upper_open = rep(FALSE, 2),
    q3_ci_lower_open = rep(FALSE, 2),
    q3_ci_upper_open = rep(FALSE, 2),
    q1_zero_note = rep(FALSE, 2),
    zero_departments = rep(0L, 2),
    entering_departments = rep(14L, 2),
    quartile_departments = rep(14L, 2),
    followup_n = c(650L, 150L),
    total_n = c(710L, 200L),
    followup_pooled = c(91.5, 75.0),
    followup_q1 = c(88, 75),
    followup_q2 = c(92, 82),
    followup_q3 = c(96, 90))
}

# The stored flag, not the raw count, calls the count cell's sparse note: the
# row with its flag set notes though its 700 infections stand far above the
# threshold, and the clean row with 12 keeps none.
test_that("the secondary-BSI table follows the stored flag over the raw count", {
  tbl <- render_case("Reference-Report", "all", "reference_data", list(
    secondary_bsi_rate_table = sec_bsi_flag_fixture(c(TRUE, FALSE))),
    label = "tbl-secondary-bsi-rates")
  count_notes <- cell_footnotes(tbl, header_en$count)
  expect_equal(names(count_notes), "1")
  expect_match(count_notes[[1]],
               "16 independent infections with follow-up for secondary BSI",
               fixed = TRUE)
  expect_equal(engine_workings_shown(tbl), character(0))
})

# The same table without the flag columns: with no flag to read, the raw
# count calls the note again — row 2 with its 12, which the flagged
# rendering in "follows the stored flag over the raw count" above kept clean.
test_that("the secondary-BSI table from before the engine notes the raw counts", {
  # NEOIPC-PERMANENT(dataset-format): this test pins the pre-engine dataset's
  # rendering; see the marker at the head of reports/common/interval-flags.R.
  tbl <- render_case("Reference-Report", "all", "reference_data", list(
    secondary_bsi_rate_table = old_shape(sec_bsi_flag_fixture(c(TRUE, FALSE)))),
    label = "tbl-secondary-bsi-rates")
  count_notes <- cell_footnotes(tbl, header_en$count)
  expect_equal(names(count_notes), "2")
  expect_match(count_notes[[1]],
               "16 independent infections with follow-up for secondary BSI",
               fixed = TRUE)
})

# The infectious-agent tree, engine rows, read straight from the stored
# slot; the ssi column stands beside the pooled share of all types.
agent_tree_fixture <- function() {
  tibble::tibble(
    level = c(0, 1, 2),
    rank = c(NA_character_, "Domain", "Species"),
    node_id = c(NA_character_, "ncbitaxon:2", "ncbitaxon:Ecoli"),
    parent_id = c(NA_character_, NA_character_, "ncbitaxon:2"),
    group = c("Total", "Bacteria", "Escherichia coli"),
    n = c(250L, 100L, 12L),
    total = c(455L, 455L, 11L),
    pooled = c(55.0, 40.0, 10.0),
    ci_lower = c(48.0, 33.0, NA_real_),
    ci_upper = c(62.0, 47.0, NA_real_),
    effective_value = c(430, 400, 9),
    ci_df = c(19, 17, NA_real_),
    no_interval = c(FALSE, FALSE, TRUE),
    sparse_data = c(FALSE, TRUE, TRUE),
    df_low = rep(FALSE, 3),
    few_patients = rep(FALSE, 3),
    n_contributing_patients = rep(NA_integer_, 3),
    q1 = c(40, 30, 8),
    q2 = c(50, 42, 11),
    q3 = c(60, 52, 15),
    q1_ci_lower = c(30, 22, 5),
    q1_ci_upper = c(45, 38, 10),
    q2_ci_lower = c(42, 35, 9),
    q2_ci_upper = c(58, 49, 14),
    q3_ci_lower = c(50, 44, 12),
    q3_ci_upper = c(70, NA_real_, 20),
    q1_ci_lower_open = rep(FALSE, 3),
    q1_ci_upper_open = rep(FALSE, 3),
    q2_ci_lower_open = rep(FALSE, 3),
    q2_ci_upper_open = rep(FALSE, 3),
    q3_ci_lower_open = rep(FALSE, 3),
    q3_ci_upper_open = c(FALSE, TRUE, FALSE),
    q1_zero_note = c(FALSE, TRUE, FALSE),
    zero_departments = c(0L, 4L, 0L),
    entering_departments = rep(18L, 3),
    quartile_departments = rep(18L, 3),
    n_total_only = c(3L, NA_integer_, NA_integer_),
    n_ssi = c(120L, 60L, 5L),
    total_ssi = c(200L, 200L, 6L),
    pooled_ssi = c(60.0, 30.0, 2.5),
    ci_lower_ssi = c(52.0, 22.0, 0.3),
    ci_upper_ssi = c(67.0, 39.0, 12.0))
}

test_that("the agent tree merges the pooled, type, and quartile intervals", {
  tbl <- render_case("Reference-Report", "all", "reference_data",
    list(infectious_agent_detection_rate_per_agent_table = agent_tree_fixture()),
    label = "tbl-agent-per-infection-rate")
  norm <- function(cells) gsub("[[:space:]]+|<br>", " ", cells)
  expect_equal(norm(body_cells(tbl, header_en$pooled))[1],
               "55.0 (48.0\u201362.0)")
  expect_equal(norm(body_cells(tbl, header_en$pooled))[3], "10.0")
  expect_equal(norm(body_cells(tbl, "SSI"))[2], "30.0 (22.0\u201339.0)")
  expect_equal(norm(body_cells(tbl, header_en$q3))[2], "52.0 (44.0\u2013open)")
  text <- paste(unlist(tbl$`_footnotes`$footnotes), collapse = "\n")
  expect_match(text, "cannot be estimated", fixed = TRUE)
  expect_match(text, paste("fewer than 16 independent infections with an",
                           "identified infectious agent"), fixed = TRUE)
  expect_match(text, "None recorded in 4 of 18 departments", fixed = TRUE)
  expect_equal(engine_workings_shown(tbl), character(0))
})

# The agent tree's other flags, each on its own cell: the Total, flagged on
# its count, takes the rate sentence, a group row flagged sparse the share
# sentence, and a flagged row the few-infants note beside the figure it
# qualifies. The Total's Q1, open below, prints the measure's minimum there —
# 100 agents per 100 confirmed infections — and an open side elsewhere prints
# 0, each row reading its own minimum.
test_that("the agent table notes the Total, the few infants and the open Total quartile by their flags", {
  local_requireNamespace_neoipcr()
  fixture <- agent_tree_fixture()
  fixture$sparse_data <- c(TRUE, TRUE, FALSE)
  fixture$few_patients <- c(FALSE, FALSE, TRUE)
  fixture$q1 <- c(120, 30, 8)
  fixture$q1_ci_lower <- c(95, 22, 5)
  fixture$q1_ci_upper <- c(140, 38, 10)
  fixture$q1_ci_lower_open[1] <- TRUE
  tbl <- render_case("Reference-Report", "all", "reference_data",
    list(infectious_agent_detection_rate_per_agent_table = fixture),
    label = "tbl-agent-per-infection-rate")
  count_notes <- cell_footnotes(tbl, header_en$count)
  expect_match(count_notes[["1"]],
               "independent events; the rate is uncertain", fixed = TRUE)
  pooled_notes <- cell_footnotes(tbl, header_en$pooled)
  expect_match(pooled_notes[["2"]],
               "infections with an identified infectious agent in the denominator",
               fixed = TRUE)
  # The third row carries two notes on its pooled cell, its no-interval note
  # and the few-infants note; gt records one row per call, both named for the
  # row, so the wording is sought across that row's notes only — and nowhere
  # else, which is what fails if the chunk drops the flag's row mask.
  expect_true(any(grepl("Fewer than 9 infants",
                        pooled_notes[names(pooled_notes) == "3"],
                        fixed = TRUE)))
  expect_false(any(grepl("Fewer than 9 infants",
                         pooled_notes[names(pooled_notes) != "3"],
                         fixed = TRUE)))
  norm <- function(cells) gsub("[[:space:]]+|<br>", " ", cells)
  expect_match(norm(body_cells(tbl, header_en$q1))[[1]],
               "(100.0\u2013140.0)", fixed = TRUE)
  expect_equal(engine_workings_shown(tbl), character(0))
})

abr_fixture <- function() {
  tibble::tibble(
    abr = c("3gcr", "3gcr"),
    level = c(0, 1),
    rank = c(NA_character_, "Species"),
    node_id = c("3gcr", "ncbitaxon:Ecoli"),
    parent_id = c(NA_character_, "3gcr"),
    group = c("3GCR", "Escherichia coli"),
    n = c(250L, 12L),
    pooled = c(55.0, 10.0),
    ci_lower = c(48.0, NA_real_),
    ci_upper = c(62.0, NA_real_),
    effective_value = c(300, 9),
    ci_df = c(18, NA_real_),
    no_interval = c(FALSE, TRUE),
    sparse_data = c(FALSE, TRUE),
    df_low = rep(FALSE, 2),
    few_patients = rep(FALSE, 2),
    n_contributing_patients = rep(NA_integer_, 2),
    q1 = c(40, 8),
    q2 = c(50, 11),
    q3 = c(60, 15),
    q1_ci_lower = c(30, 5),
    q1_ci_upper = c(45, 10),
    q2_ci_lower = c(42, 9),
    q2_ci_upper = c(58, 14),
    q3_ci_lower = c(50, 12),
    q3_ci_upper = c(NA_real_, 20),
    q1_ci_lower_open = rep(FALSE, 2),
    q1_ci_upper_open = rep(FALSE, 2),
    q2_ci_lower_open = rep(FALSE, 2),
    q2_ci_upper_open = rep(FALSE, 2),
    q3_ci_lower_open = rep(FALSE, 2),
    q3_ci_upper_open = c(TRUE, FALSE),
    q1_zero_note = c(TRUE, FALSE),
    zero_departments = c(4L, 0L),
    entering_departments = rep(18L, 2),
    quartile_departments = rep(18L, 2),
    n_total_only = rep(NA_integer_, 2))
}

test_that("the resistance table merges the stored intervals and flags", {
  tbl <- render_case("Reference-Report", "all", "reference_data",
    list(abr_infection_rate_table = abr_fixture()),
    label = "tbl-abr-infection-rate")
  norm <- function(cells) gsub("[[:space:]]+|<br>", " ", cells)
  expect_equal(norm(body_cells(tbl, header_en$pooled))[1],
               "55.0 (48.0\u201362.0)")
  expect_equal(norm(body_cells(tbl, header_en$pooled))[2], "10.0")
  expect_equal(norm(body_cells(tbl, header_en$q3))[1],
               "60.0 (50.0\u2013open)")
  text <- paste(unlist(tbl$`_footnotes`$footnotes), collapse = "\n")
  expect_match(text, "cannot be estimated", fixed = TRUE)
  expect_match(text, "None recorded in 4 of 18 departments", fixed = TRUE)
  expect_equal(engine_workings_shown(tbl), character(0))
})

test_that("a stored table without flags keeps the raw-count notes", {
  # NEOIPC-PERMANENT(dataset-format): this test pins the pre-engine dataset's
  # rendering; see the marker at the head of reports/common/interval-flags.R.
  local_requireNamespace_neoipcr()
  tbl <- render_case("Reference-Report", "all", "reference_data",
                     detection_fixture(flags = FALSE),
                     "tbl-infectious-agent-detection-rate")
  text <- paste(unlist(detection_flags(tbl)$footnotes), collapse = "\n")
  # The engine-shape table without flags falls back to the raw tested counts,
  # and the note names that denominator in the share form.
  expect_match(text, "16 independent tested infections in the denominator",
               fixed = TRUE)
  expect_equal(engine_workings_shown(tbl), character(0))
  pooled <- gsub("[[:space:]]+|<br>", " ", body_cells(tbl, header_en$pooled))
  expect_equal(pooled[[1]], "60.0 (45.0–75.0)")
})

# The density table as a dataset stored before the interval engine holds it:
# the raw patient-days under the threshold choose the one note, with no flag
# column standing anywhere; the no-interval, degrees-of-freedom and
# quartile-zero notes, which have no raw-count counterpart, stand nowhere,
# while every stored interval — the pooled figure's and the quartiles' —
# merges as it does beside the engine's columns.
test_that("a risk-density table stored before the engine notes the raw counts", {
  # NEOIPC-PERMANENT(dataset-format): this test pins the pre-engine dataset's
  # rendering; see the marker at the head of reports/common/interval-flags.R.
  local_requireNamespace_neoipcr()
  tbl <- render_case("Reference-Report", "all", "reference_data",
                     structure(
                       list(usage_density_rate_table =
                          old_shape(interval_fixture())),
                       class = c("neoipcr_ref_ds", "neoipcr_rep_ds", "list")),
                     "tbl-risk-density-rates")
  expect_equal(body_cells(tbl, header_en$pooled)[[1]], "2.5 (1.2\u20133.4)")
  expect_equal(body_cells(tbl, header_en$q3)[[1]], "3.0 (2.0\u20134.1)")
  count_notes <- cell_footnotes(tbl, header_en$count)
  expect_equal(names(count_notes), "2")
  expect_equal(count_notes[[1]],
    "The equivalent of fewer than 16 independent events; the rate is uncertain, as its confidence interval shows.")
  text <- paste(unlist(tbl$`_footnotes`$footnotes), collapse = "\n")
  expect_false(grepl("cannot be estimated", text, fixed = TRUE))
  expect_false(grepl("degrees of freedom", text, fixed = TRUE))
  expect_false(grepl("None recorded", text, fixed = TRUE))
  expect_equal(engine_workings_shown(tbl), character(0))
})

# The remaining rate tables share the inline shape: one pooled figure with a
# Clopper-Pearson or design-effect interval, three order-statistic quartiles,
# and the engine's workings beside them. Each fixture carries one row whose
# pooled row is open on one side, one without an interval, and the Q1 zero
# note on one row.
device_fixture <- function() {
  tibble::tibble(
    dev = c("cvc", "pvc", "inv"),
    n = c(300L, 12L, 60L),
    pooled = c(4.5, 1.0, 2.0),
    ci_lower = c(3.8, NA_real_, 1.4),
    ci_upper = c(5.3, NA_real_, 2.8),
    effective_value = c(280, 9, 55),
    ci_df = c(13, NA_real_, 8),
    no_interval = c(FALSE, TRUE, FALSE),
    sparse_data = c(FALSE, TRUE, FALSE),
    df_low = rep(FALSE, 3),
    few_patients = rep(FALSE, 3),
    n_contributing_patients = rep(NA_integer_, 3),
    q1 = c(3.0, 0.5, 1.2),
    q2 = c(4.0, 1.0, 2.0),
    q3 = c(5.5, 1.8, 2.9),
    q1_ci_lower = c(2.4, 0.2, 0.9),
    q1_ci_upper = c(3.6, 1.0, 1.6),
    q2_ci_lower = c(3.2, 0.6, 1.4),
    q2_ci_upper = c(5.0, 1.4, 2.6),
    q3_ci_lower = c(4.2, 1.0, 2.1),
    q3_ci_upper = c(NA_real_, 2.8, 4.0),
    q1_ci_lower_open = rep(FALSE, 3),
    q1_ci_upper_open = rep(FALSE, 3),
    q2_ci_lower_open = rep(FALSE, 3),
    q2_ci_upper_open = rep(FALSE, 3),
    q3_ci_lower_open = rep(FALSE, 3),
    q3_ci_upper_open = c(TRUE, FALSE, FALSE),
    q1_zero_note = c(FALSE, TRUE, FALSE),
    zero_departments = c(0L, 5L, 0L),
    entering_departments = rep(16L, 3),
    quartile_departments = rep(16L, 3))
}

test_that("the device-associated table merges the stored intervals", {
  local_requireNamespace_neoipcr()
  tbl <- render_case("Reference-Report", "all", "reference_data", structure(
    list(dev_ass_incidence_density_rate_table = device_fixture()),
    class = c("neoipcr_ref_ds", "neoipcr_rep_ds", "list")),
    "tbl-device-associated-incidence-density-rates")
  expect_equal(body_cells(tbl, header_en$pooled)[[1]],
               "4.5 (3.8–5.3)")
  expect_equal(body_cells(tbl, header_en$pooled)[[2]], "1.0")
  expect_equal(body_cells(tbl, header_en$q3)[[1]], "5.5 (4.2–open)")
  text <- paste(unlist(tbl$`_footnotes`$footnotes), collapse = "\n")
  expect_match(text, "cannot be estimated", fixed = TRUE)
  expect_match(text, "None recorded in 5 of 16 departments", fixed = TRUE)
  expect_equal(engine_workings_shown(tbl), character(0))
})

test_that("the device-associated table picks the no-interval footnote when
           the configuration prints no intervals", {
  local_requireNamespace_neoipcr()
  fixture <- device_fixture()
  # The second row's own sparse flag stands beside `no_interval`, so the
  # no-interval note alone reaches it; the third row's flag decides without a
  # no-interval note competing, and it takes the short-form sparse note.
  fixture$sparse_data[3] <- TRUE
  tbl <- render_case("Reference-Report", "none", "reference_data", structure(
    list(dev_ass_incidence_density_rate_table = fixture),
    class = c("neoipcr_ref_ds", "neoipcr_rep_ds", "list")),
    "tbl-device-associated-incidence-density-rates")
  notes <- tbl$`_footnotes`
  body_notes <- notes[notes$locname == "data", ]
  count_notes <- body_notes[body_notes$colname == header_en$count, ]
  expect_equal(unique(as.character(count_notes$footnotes)),
               "The equivalent of fewer than 16 independent events; the rate is uncertain.")
  expect_equal(nrow(count_notes), 1L)
  expect_no_match(
    paste(unlist(body_notes$footnotes), collapse = "\n"),
    "as its confidence interval shows", fixed = TRUE)
  expect_equal(engine_workings_shown(tbl), character(0))
})

ab_utilization_fixture <- function() {
  tibble::tibble(
    row_id = c("A01", "A01AB", "G01"),
    atc5_group = c("A01", "A01", "G01"),
    row_type = c("atc5", "substance", "atc5"),
    display_name = c("STOMATOLOGICAL", "PENICILLINS", "ANTIINFECTIVES"),
    aware = c("WHO_AWARE_ACCESS", "WHO_AWARE_ACCESS", "WHO_AWARE_WATCH"),
    n = c(500L, 480L, 9L),
    pooled = c(6.0, 5.5, 0.2),
    ci_lower = c(5.4, 4.9, NA_real_),
    ci_upper = c(6.7, 6.1, NA_real_),
    effective_value = c(480, 460, 6),
    ci_df = c(12, 11, NA_real_),
    no_interval = c(FALSE, FALSE, TRUE),
    sparse_data = c(FALSE, FALSE, TRUE),
    df_low = rep(FALSE, 3),
    few_patients = rep(FALSE, 3),
    n_contributing_patients = rep(NA_integer_, 3),
    q1 = c(4.0, 3.5, 0.1),
    q2 = c(6.0, 5.5, 0.2),
    q3 = c(7.5, 7.0, 0.3),
    q1_ci_lower = c(3.2, 2.8, 0.05),
    q1_ci_upper = c(4.8, 4.2, 0.2),
    q2_ci_lower = c(5.0, 4.6, 0.1),
    q2_ci_upper = c(7.0, 6.4, 0.3),
    q3_ci_lower = c(6.5, 6.0, 0.2),
    q3_ci_upper = c(8.8, 8.1, 0.5),
    q1_ci_lower_open = rep(FALSE, 3),
    q1_ci_upper_open = rep(FALSE, 3),
    q2_ci_lower_open = rep(FALSE, 3),
    q2_ci_upper_open = rep(FALSE, 3),
    q3_ci_lower_open = rep(FALSE, 3),
    q3_ci_upper_open = rep(FALSE, 3),
    q1_zero_note = rep(FALSE, 3),
    zero_departments = rep(0L, 3),
    entering_departments = rep(15L, 3),
    quartile_departments = rep(15L, 3),
    # The utilization share columns `.utilization_share_columns` stores beside
    # the rate, quartiles and their limits and open flags included. The engine
    # writes all of them for every row of the new shape, read from the neoipcr
    # source at the commit the shape fixtures' pointer names, and the table's
    # share interval texts read them under the `new_shape` gate.
    n_receiving = c(120L, 115L, 2L),
    n_any_antibiotic = c(300L, 290L, 4L),
    pooled_share = c(40.0, 39.5, 50.0),
    ci_lower_share = c(36.0, 35.1, NA_real_),
    ci_upper_share = c(44.2, 43.8, NA_real_),
    effective_value_share = c(105.0, 101.0, 1.0),
    ci_df_share = c(2.5, 2.4, NA_real_),
    no_interval_share = c(FALSE, FALSE, TRUE),
    sparse_data_share = c(FALSE, TRUE, TRUE),
    df_low_share = c(TRUE, FALSE, FALSE),
    few_patients_share = rep(FALSE, 3),
    n_contributing_patients_share = c(10L, 9L, 1L),
    q1_share = c(30.0, 29.5, 40.0),
    q2_share = c(40.0, 39.5, 50.0),
    q3_share = c(52.0, 51.0, 60.0),
    q1_ci_lower_share = c(25.0, 24.1, 35.0),
    q1_ci_upper_share = c(35.5, 34.8, 45.5),
    q2_ci_lower_share = c(38.0, 37.2, 45.0),
    q2_ci_upper_share = c(42.0, 41.5, 55.5),
    q3_ci_lower_share = c(48.0, 47.0, 55.0),
    q3_ci_upper_share = c(56.0, 55.2, 65.5),
    q1_ci_lower_open_share = rep(FALSE, 3),
    q1_ci_upper_open_share = rep(FALSE, 3),
    q2_ci_lower_open_share = rep(FALSE, 3),
    q2_ci_upper_open_share = rep(FALSE, 3),
    q3_ci_lower_open_share = rep(FALSE, 3),
    q3_ci_upper_open_share = rep(FALSE, 3),
    q1_zero_note_share = rep(FALSE, 3),
    zero_departments_share = rep(0L, 3),
    entering_departments_share = rep(6L, 3),
    quartile_departments_share = rep(6L, 3))
}

test_that("the antibiotic-utilization table merges the stored intervals", {
  local_requireNamespace_neoipcr()
  tbl <- render_case("Reference-Report", "all", "reference_data", structure(
    list(antibiotic_utilization_table = ab_utilization_fixture()),
    class = c("neoipcr_ref_ds", "neoipcr_rep_ds", "list")),
    "tbl-antibiotic-utilization")
  expect_equal(body_cells(tbl, header_en$pooled)[[1]], "6.0 (5.4–6.7)")
  expect_equal(body_cells(tbl, header_en$pooled)[[3]], "0.2")
  text <- paste(unlist(tbl$`_footnotes`$footnotes), collapse = "\n")
  expect_match(text, "cannot be estimated", fixed = TRUE)
  expect_equal(engine_workings_shown(tbl), character(0))
})

# The share's own flags choose its own notes, on its own cells: the row with
# an interval but a sparse denominator takes the share form of the sparse-data
# note on the share's count, naming the patients given any antibiotic as the
# denominator it counts; the row without an interval stands under the share's
# figure with the no-interval note, and the degrees-of-freedom flag stands on
# the first row's figure.
test_that("the antibiotic-utilization table notes the share's stored flags", {
  local_requireNamespace_neoipcr()
  tbl <- render_case("Reference-Report", "all", "reference_data", structure(
    list(antibiotic_utilization_table = ab_utilization_fixture()),
    class = c("neoipcr_ref_ds", "neoipcr_rep_ds", "list")),
    "tbl-antibiotic-utilization")
  expect_equal(
    cell_footnotes(tbl, "share_count")[["2"]],
    "The equivalent of fewer than 16 independent patients given any antibiotic in the denominator; the share is uncertain, as its confidence interval shows.")
  expect_equal(
    cell_footnotes(tbl, "share_pooled")[["3"]],
    "Its uncertainty cannot be estimated from the data, so it has no confidence interval.")
  expect_match(cell_footnotes(tbl, "share_pooled")[["1"]],
               "fewer than 8 degrees of freedom", fixed = TRUE)
  # The no-interval row's sparse flag stands excluded: no sparse note reaches
  # the share's count there.
  expect_false("3" %in% names(cell_footnotes(tbl, "share_count")))
  expect_equal(engine_workings_shown(tbl), character(0))
})

test_that("a share that the dataset withholds takes no note, and one without an interval that note alone", {
  local_requireNamespace_neoipcr()
  # Every flag stands on both rows: only the second row's share is not there.
  t <- ab_utilization_fixture()
  t$pooled_share[2] <- NA_real_
  flags <- c("sparse_data_share", "no_interval_share", "df_low_share")
  t[2:3, flags] <- TRUE
  for (printed in c("all", "none")) {
    tbl <- render_case("Reference-Report", printed, "reference_data", structure(
      list(antibiotic_utilization_table = t),
      class = c("neoipcr_ref_ds", "neoipcr_rep_ds", "list")),
      "tbl-antibiotic-utilization")
    notes <- cell_footnotes(tbl, "share_pooled")
    expect_false("2" %in% names(notes), info = printed)
    expect_match(notes[names(notes) == "3"], "cannot be estimated",
                 fixed = TRUE, info = printed)
    expect_length(notes[names(notes) == "3"], 1L)
    expect_length(cell_footnotes(tbl, "share_count"), 0L)
  }
})

# A dataset stored before the share flags chose the note from the raw count
# of patients given any antibiotic — the denominator the note names, as the
# engine flags on it too (neoipcr's `.figure_flags()` on the share's
# effective denominator) — never from the smaller receiving count: a row with
# few receivers among many patients given any antibiotic stands without a
# note, and only a row whose denominator is sparse takes one.
test_that("the antibiotic-utilization share falls back to the raw denominator without stored flags", {
  # NEOIPC-PERMANENT(dataset-format): this test pins the dataset's rendering
  # from before the share flags; see the marker at the head of
  # reports/common/interval-flags.R.
  local_requireNamespace_neoipcr()
  t <- dplyr::select(ab_utilization_fixture(), -dplyr::any_of(c(
    "sparse_data_share", "no_interval_share", "df_low_share",
    "few_patients_share")))
  t$n_receiving[2] <- 4L
  t$pooled_share[2] <- 1.38
  t$n_receiving[3] <- 9L
  t$n_any_antibiotic[3] <- 9L
  t$pooled_share[3] <- 100
  tbl <- render_case("Reference-Report", "all", "reference_data", structure(
    list(antibiotic_utilization_table = t),
    class = c("neoipcr_ref_ds", "neoipcr_rep_ds", "list")),
    "tbl-antibiotic-utilization")
  expect_false("2" %in% names(cell_footnotes(tbl, "share_count")))
  expect_equal(
    cell_footnotes(tbl, "share_count")[["3"]],
    "The equivalent of fewer than 16 independent patients given any antibiotic in the denominator; the share is uncertain, as its confidence interval shows.")
})

test_that("the antibiotic-utilization table gives the share short notes when no interval prints", {
  local_requireNamespace_neoipcr()
  tbl <- render_case("Reference-Report", "none", "reference_data", structure(
    list(antibiotic_utilization_table = ab_utilization_fixture()),
    class = c("neoipcr_ref_ds", "neoipcr_rep_ds", "list")),
    "tbl-antibiotic-utilization")
  expect_equal(
    cell_footnotes(tbl, "share_count")[["2"]],
    "The equivalent of fewer than 16 independent patients given any antibiotic in the denominator; the share is uncertain.")
  expect_equal(
    cell_footnotes(tbl, "share_pooled")[["3"]],
    "Its uncertainty cannot be estimated from the data.")
  text <- paste(unlist(tbl$`_footnotes`$footnotes), collapse = "\n")
  expect_no_match(text, "degrees of freedom", fixed = TRUE)
  expect_no_match(text, "as its confidence interval shows", fixed = TRUE)
  expect_equal(engine_workings_shown(tbl), character(0))
})

pe_fixture <- function() {
  tibble::tibble(
    factor = rep(c("cvc", "pvc"), each = 2),
    measure = rep(c("patients_exposed", "mean_days"), 2),
    n = c(120L, 300L, 8L, 20L),
    pooled = c(50.0, 2.5, 12.5, 4.0),
    ci_lower = c(45.0, NA_real_, NA_real_, NA_real_),
    ci_upper = c(55.0, NA_real_, NA_real_, NA_real_),
    no_interval = c(FALSE, TRUE, TRUE, TRUE),
    sparse_data = c(FALSE, FALSE, TRUE, FALSE),
    df_low = rep(FALSE, 4),
    q1 = c(40, 2.0, 10, 3.5),
    q2 = c(50, 2.5, 12, 4.0),
    q3 = c(60, 3.0, 15, 4.5),
    q1_ci_lower = c(35, NA_real_, 8, NA_real_),
    q1_ci_upper = c(46, NA_real_, 11, NA_real_),
    q2_ci_lower = c(44, NA_real_, 10, NA_real_),
    q2_ci_upper = c(56, NA_real_, 14, NA_real_),
    q3_ci_lower = c(52, NA_real_, 12, NA_real_),
    q3_ci_upper = c(NA_real_, NA_real_, 18, NA_real_),
    q1_ci_lower_open = rep(FALSE, 4),
    q1_ci_upper_open = rep(FALSE, 4),
    q2_ci_lower_open = rep(FALSE, 4),
    q2_ci_upper_open = rep(FALSE, 4),
    q3_ci_lower_open = rep(FALSE, 4),
    q3_ci_upper_open = c(TRUE, NA, FALSE, NA),
    q1_zero_note = rep(FALSE, 4),
    zero_departments = c(0L, NA_integer_, 0L, NA_integer_),
    entering_departments = c(18L, NA_integer_, 18L, NA_integer_),
    quartile_departments = c(18L, NA_integer_, 18L, NA_integer_))
}

test_that("the patients-exposed table merges the share's stored intervals", {
  tbl <- render_case("Reference-Report", "all", "reference_data",
    list(patients_exposed_table = pe_fixture()),
    "tbl-patients-exposed")
  pooled <- body_cells(tbl, "Pooled")
  expect_true(any(grepl("50.0 (45.0–55.0)", pooled, fixed = TRUE)))
  expect_true(any(grepl("12.5", pooled, fixed = TRUE)))
  text <- paste(unlist(tbl$`_footnotes`$footnotes), collapse = "\n")
  expect_match(text, "cannot be estimated", fixed = TRUE)
  expect_equal(engine_workings_shown(tbl), character(0))
})

# The mean days keeps footnotes of its own: its flag tests the equivalent
# number of exposed patients behind the mean, and the text names the mean. The
# stored shape carries no interval on the mean, so that is what renders; the
# interval form stands for a mean row flagged with an interval of its own.
test_that("the patients-exposed table notes a sparse mean without an interval", {
  fixture <- pe_fixture()
  fixture$sparse_data <- c(FALSE, TRUE, FALSE, FALSE)
  tbl <- render_case("Reference-Report", "all", "reference_data",
    list(patients_exposed_table = fixture),
    "tbl-patients-exposed")
  text <- paste(unlist(tbl$`_footnotes`$footnotes), collapse = "\n")
  expect_match(text, "the mean is uncertain.", fixed = TRUE)
  expect_false(grepl("as its confidence interval shows", text, fixed = TRUE))
})

test_that("the patients-exposed table notes a sparse mean with its interval", {
  fixture <- pe_fixture()
  fixture$sparse_data <- c(FALSE, TRUE, FALSE, FALSE)
  fixture$no_interval <- c(FALSE, FALSE, TRUE, TRUE)
  fixture$ci_lower <- c(45, 2.1, NA_real_, NA_real_)
  fixture$ci_upper <- c(55, 2.9, NA_real_, NA_real_)
  tbl <- render_case("Reference-Report", "all", "reference_data",
    list(patients_exposed_table = fixture),
    "tbl-patients-exposed")
  text <- paste(unlist(tbl$`_footnotes`$footnotes), collapse = "\n")
  expect_match(
    text,
    "the mean is uncertain, as its confidence interval shows.",
    fixed = TRUE)
})

# A sparse mean row stands in the interval-free form the engine stores for
# every mean; its absent interval is by the design of the measure, not a data
# limit, so the row never takes the no-interval note.
test_that("the patients-exposed table gives a sparse mean no no-interval note", {
  fixture <- pe_fixture()
  fixture$sparse_data <- c(FALSE, TRUE, FALSE, FALSE)
  fixture$no_interval <- c(FALSE, TRUE, FALSE, FALSE)
  tbl <- render_case("Reference-Report", "all", "reference_data",
    list(patients_exposed_table = fixture),
    "tbl-patients-exposed")
  text <- paste(unlist(tbl$`_footnotes`$footnotes), collapse = "\n")
  expect_match(text, "the mean is uncertain.", fixed = TRUE)
  expect_no_match(text, "cannot be estimated", fixed = TRUE)
  notes <- tbl$`_footnotes`
  mean_body_notes <- notes[notes$locname == "data" &
                             notes$colname == "count_days" &
                             grepl("the mean is uncertain",
                                   as.character(notes$footnotes), fixed = TRUE), ]
  expect_equal(nrow(mean_body_notes), 1L)
  expect_equal(as.character(mean_body_notes$footnotes),
               "The equivalent of fewer than 16 independent exposed patients; the mean is uncertain.")
})

# The infectious-agent resistance table, engine rows: the rate and the
# Tested share beside the tree, each with its own flags.
agent_fixture <- function() {
  tibble::tibble(
    abr = c("3gcr", "3gcr"),
    level = c(0, 1),
    rank = c(NA_character_, "Species"),
    node_id = c("3gcr", "ncbitaxon:Ecoli"),
    parent_id = c(NA_character_, "3gcr"),
    group = c("3GCR", "Escherichia coli"),
    n = c(400L, 8L),
    total = c(550L, 12L),
    pooled = c(72.5, 12.5),
    ci_lower = c(65.0, NA_real_),
    ci_upper = c(80.1, NA_real_),
    effective_value = c(380, 6),
    ci_df = c(15, NA_real_),
    no_interval = c(FALSE, TRUE),
    sparse_data = c(FALSE, TRUE),
    df_low = rep(FALSE, 2),
    few_patients = rep(FALSE, 2),
    n_contributing_patients = rep(NA_integer_, 2),
    q1 = c(60, 8),
    q2 = c(70, 12),
    q3 = c(80, 15),
    q1_ci_lower = c(52, 4),
    q1_ci_upper = c(66, 10),
    q2_ci_lower = c(64, 9),
    q2_ci_upper = c(76, 14),
    q3_ci_lower = c(72, 12),
    q3_ci_upper = c(NA_real_, 20),
    q1_ci_lower_open = rep(FALSE, 2),
    q1_ci_upper_open = rep(FALSE, 2),
    q2_ci_lower_open = rep(FALSE, 2),
    q2_ci_upper_open = rep(FALSE, 2),
    q3_ci_lower_open = rep(FALSE, 2),
    q3_ci_upper_open = c(TRUE, FALSE),
    q1_zero_note = c(TRUE, FALSE),
    zero_departments = c(2L, 0L),
    entering_departments = rep(11L, 2),
    quartile_departments = rep(11L, 2),
    tested_n = c(480L, 10L),
    tested_total = c(576L, 9L),
    tested_pooled = c(83.3, 90.0),
    tested_ci_lower = c(79.0, 40.0),
    tested_ci_upper = c(87.0, 99.0),
    tested_effective_value = c(460, 7),
    tested_ci_df = c(16, 5),
    tested_no_interval = c(FALSE, FALSE),
    tested_sparse_data = c(FALSE, TRUE),
    tested_df_low = rep(FALSE, 2))
}

test_that("the organism-resistance table merges both shares' stored intervals", {
  tbl <- render_case("Reference-Report", "all", "reference_data",
    list(infectious_agent_resistance_rate_table = agent_fixture()),
    "tbl-organism-resistance-rate")
  expect_equal(body_cells(tbl, header_en$pooled)[[1]],
               "72.5 (65.0–80.1)")
  expect_equal(body_cells(tbl, header_en$pooled)[[2]], "12.5")
  expect_equal(body_cells(tbl, header_en$tested)[[1]],
               "83.3 (79.0–87.0)")
  expect_equal(body_cells(tbl, header_en$q3)[[1]], "80.0 (72.0–open)")
  text <- paste(unlist(tbl$`_footnotes`$footnotes), collapse = "\n")
  expect_match(text, "cannot be estimated", fixed = TRUE)
  expect_match(text, "infections with an infectious agent to which this",
               fixed = TRUE)
  expect_match(text, "None recorded in 2 of 11 departments", fixed = TRUE)
  expect_equal(engine_workings_shown(tbl), character(0))
})

# The incidence, resistance-test, and secondary-BSI tables read their Q1 zero
# notes through `q1_zero_notes()`, which silently drops the note when its
# suffix names no column — no test of these three tables asserted the note
# before this one. Each stands here with a row the engine marks zero, under
# its Q1 column.
test_that("the incidence, resistance-test, and secondary-BSI zero notes stand", {
  local_requireNamespace_neoipcr()
  incidence_tbl <- incidence_fixture()
  incidence_tbl$q1[2] <- 0
  incidence_tbl$q1_zero_note[2] <- TRUE
  incidence_tbl$zero_departments[2] <- 6L
  incidence_tbl$entering_departments[2] <- 12L
  incidence_tbl$quartile_departments[2] <- 12L
  resistance_tbl <- tibble::tibble(
    abr = c("amp", "gen"),
    i = c(1, 2),
    cond = c("none", "if_3gcr"),
    n = c(400L, 8L),
    pooled = c(72.5, 12.5),
    ci_lower = c(65.0, NA_real_),
    ci_upper = c(80.1, NA_real_),
    effective_value = c(380, 6),
    ci_df = c(15, NA_real_),
    no_interval = c(FALSE, TRUE),
    sparse_data = c(FALSE, TRUE),
    df_low = rep(FALSE, 2),
    few_patients = rep(FALSE, 2),
    n_contributing_patients = rep(NA_integer_, 2),
    q1 = c(60, 0),
    q2 = c(70, 12),
    q3 = c(85, 20),
    q1_ci_lower = c(50, 5),
    q1_ci_upper = c(66, 10),
    q2_ci_lower = c(62, 9),
    q2_ci_upper = c(78, 18),
    q3_ci_lower = c(72, 15),
    q3_ci_upper = c(NA_real_, 30),
    q1_ci_lower_open = rep(FALSE, 2),
    q1_ci_upper_open = rep(FALSE, 2),
    q2_ci_lower_open = rep(FALSE, 2),
    q2_ci_upper_open = rep(FALSE, 2),
    q3_ci_lower_open = rep(FALSE, 2),
    q3_ci_upper_open = c(TRUE, FALSE),
    q1_zero_note = c(FALSE, TRUE),
    zero_departments = c(0L, 3L),
    entering_departments = c(11L, 7L),
    quartile_departments = c(11L, 7L))
  sec_bsi_tbl <- tibble::tibble(
    event_type_key = c("ssi", "hap"),
    n = c(700L, 12L),
    pooled = c(2.5, 4.0),
    ci_lower = c(1.2, NA_real_),
    ci_upper = c(3.4, NA_real_),
    effective_value = c(650, 8),
    ci_df = c(13, NA_real_),
    no_interval = c(FALSE, TRUE),
    sparse_data = c(FALSE, TRUE),
    df_low = rep(FALSE, 2),
    few_patients = rep(FALSE, 2),
    n_contributing_patients = rep(NA_integer_, 2),
    q1 = c(0, 2.0),
    q2 = c(2.0, 3.5),
    q3 = c(3.0, 5.0),
    q1_ci_lower = c(0.5, 1.0),
    q1_ci_upper = c(1.5, 2.8),
    q2_ci_lower = c(1.4, 2.6),
    q2_ci_upper = c(2.6, 4.4),
    q3_ci_lower = c(2.0, 4.0),
    q3_ci_upper = c(4.1, NA_real_),
    q1_ci_lower_open = rep(FALSE, 2),
    q1_ci_upper_open = rep(FALSE, 2),
    q2_ci_lower_open = rep(FALSE, 2),
    q2_ci_upper_open = rep(FALSE, 2),
    q3_ci_lower_open = rep(FALSE, 2),
    q3_ci_upper_open = c(FALSE, TRUE),
    q1_zero_note = c(TRUE, FALSE),
    zero_departments = c(5L, 0L),
    entering_departments = c(16L, 14L),
    quartile_departments = c(16L, 14L),
    followup_n = c(650L, 9L),
    total_n = c(710L, 11L),
    followup_pooled = c(91.5, 81.8),
    followup_q1 = c(88, 75),
    followup_q2 = c(92, 82),
    followup_q3 = c(96, 90))
  cases <- list(
    list(label = "tbl-incidence-density-rates", row = 2L,
         note = "None recorded in 6 of 12 departments",
         dataset = structure(
           list(incidence_density_rate_table = incidence_tbl),
           class = c("neoipcr_ref_ds", "neoipcr_rep_ds", "list"))),
    list(label = "tbl-resistance-test-rate", row = 2L,
         note = "None recorded in 3 of 7 departments",
         dataset = structure(
           list(resistance_test_rate_table = resistance_tbl),
           class = c("neoipcr_ref_ds", "neoipcr_rep_ds", "list"))),
    list(label = "tbl-secondary-bsi-rates", row = 1L,
         note = "None recorded in 5 of 16 departments",
         dataset = list(secondary_bsi_rate_table = sec_bsi_tbl)))
  for (case in cases) {
    tbl <- render_case("Reference-Report", "all", "reference_data",
                       case$dataset, case$label)
    q1_notes <- cell_footnotes(tbl, header_en$q1)
    row_key <- as.character(case$row)
    note <- if (row_key %in% names(q1_notes)) q1_notes[[row_key]] else ""
    expect_match(note, case$note, fixed = TRUE, info = case$label)
    expect_equal(engine_workings_shown(tbl), character(0),
                 info = case$label)
  }
})
