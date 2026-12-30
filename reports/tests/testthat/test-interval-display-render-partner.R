# The Partner Report's tables read the engine columns the Reference Report's
# tests pin in `test-interval-display-render.R` joined onto the department's
# own figures: the department's stored interval merges into its cell the same
# way, the reference keeps its open quartile sides, and the stored flags —
# not the joined raw counts — choose both blocks' footnotes. Where a figure
# is a percentage over a denominator of units the note takes the share form
# and names that denominator; a rate over patient-days or a ratio of two
# counts keeps the rate form. Every fixture hands the table its `dataset_
# names` and the join's `sparse_threshold` member, the shape the engine's
# join carries; the vascular-catheter and incidence tables learn a reference
# dataset from the names, the others ask for a `pooled_ref` column.

if (!requireNamespace("gt", quietly = TRUE)) {
  rlang::abort("gt is required to build the Partner tables these tests read")
}

# One benchmark list out of the joined table, in the shape the Partner
# Report's data step returns it: the join's own threshold member beside the
# dataset names, at the default the engine flags its synthetic fixtures at.
join <- function(name, tbl) {
  c(stats::setNames(list(tbl), name),
    list(dataset_names = c("own", "ref"), sparse_threshold = 16))
}

norm <- function(cells) gsub("[[:space:]]+|<br>", " ", cells)

notes_text <- function(tbl) {
  paste(unlist(tbl$`_footnotes`$footnotes), collapse = "\n")
}

# The rate form, quoted wherever a density or ratio row is flagged sparse.
rate_note <- "The equivalent of fewer than 16 independent events; the rate is uncertain, as its confidence interval shows."

share_note <- function(units) {
  paste0("The equivalent of fewer than 16 independent ", units,
         " in the denominator; the share is uncertain, ",
         "as its confidence interval shows.")
}

# The vascular-catheter table: the department's own density merges, the
# reference's quartiles keep their open sides, and both blocks' flags choose
# their notes; the reference's Q1 zero note counts its departments.
test_that("the Partner risk-density table merges both stored intervals", {
  # The rows carry every factor group the table builds, as gt refuses a
  # group order over an id no row holds; a row the interval could not be
  # estimated stands with NA bounds, as the engine stores it.
  t <- fixture_risk_own()
  tbl <- render_case("Partner-Report", "all", "benchmark_data",
                     join("usage_density_rate_table", t),
                     "tbl-risk-density-rates")
  expect_equal(norm(body_cells(tbl, header_en$rate))[[1]], "1.5 (0.9\u20132.3)")
  expect_equal(norm(body_cells(tbl, header_en$rate))[[3]], "0.3")
  expect_equal(norm(body_cells(tbl, header_en$pooled))[[1]], "2.5 (1.2\u20133.4)")
  expect_equal(norm(body_cells(tbl, header_en$q3))[[4]], "4.5 (3.2\u2013open)")
  text <- notes_text(tbl)
  expect_match(text, rate_note, fixed = TRUE)
  # Interval mode prints the long form of the no-interval note, the one
  # naming the absent confidence interval, on the row's own figure.
  rate_notes <- cell_footnotes(tbl, header_en$rate)
  expect_equal(rate_notes[["3"]],
    "Its uncertainty cannot be estimated from the data, so it has no confidence interval.")
  # And the reference's degrees-of-freedom note stands on the pooled cell of
  # its own row, not in the footnote footer alone.
  pooled_notes <- cell_footnotes(tbl, header_en$pooled)
  expect_match(pooled_notes[["5"]], "fewer than 8 degrees of freedom",
               fixed = TRUE)
  expect_match(text, "None recorded in 3 of 10 departments", fixed = TRUE)
  expect_equal(engine_workings_shown(tbl), character(0))
  # Placement of the zero note in the rendered table, not in gt's record: gt
  # resolves an integer `rows` against the stored data order and the mark
  # follows its row when `tab_row_group()` moves it, so the note must stand
  # beside the ventilatory-support row's Q1 only. The equation footnotes on
  # the column labels are dropped before the render below because this
  # machine's R library carries no katex, whose absence gt reports as a
  # missing equation renderer while building the footnote footer; the body,
  # whose marks this asserts on, is built without it.
  html_tbl <- tbl
  html_tbl$`_footnotes` <- tbl$`_footnotes`[
    !grepl("$$", as.character(tbl$`_footnotes`$footnotes), fixed = TRUE), ]
  html <- gt::as_raw_html(html_tbl)
  zero_cell <- regmatches(
    html, regexpr(
      paste0("(?s)<td class=\"gt_footnote\"[^>]*>(?:(?!</td>).)*?",
             "None recorded in 3 of 10 departments.*?</td>"),
      html, perl = TRUE))
  expect_length(zero_cell, 1L)
  mark <- sub("(?s).*?<sup>(.*?)</sup>.*", "\\1", zero_cell, perl = TRUE)
  body_q1_cells <- regmatches(
    html, gregexpr(
      paste0('(?s)<td headers="[^"]*', header_en$q1,
             '[^"]*"[^>]*>(?:(?!</td>).)*?</td>'), html,
      perl = TRUE))[[1]]
  marked <- grep(paste0("<sup>", mark, "</sup>"), body_q1_cells, fixed = TRUE)
  expect_length(marked, 1L)
  expect_match(body_q1_cells[marked], 'headers="grp_vs', fixed = TRUE)
})

# The reference block's notes do not depend on the interval being printed: in
# no-interval mode the sparse reference row keeps its note in the short
# `_no_ci` form on the pooled cell, as the helper and the own block do.
test_that("the Partner risk-density table notes the reference's sparse row short when no interval prints", {
  t <- fixture_risk_own()
  tbl <- render_case("Partner-Report", "none", "benchmark_data",
                     join("usage_density_rate_table", t),
                     "tbl-risk-density-rates")
  pooled_notes <- cell_footnotes(tbl, header_en$pooled)
  expect_equal(pooled_notes[["2"]],
    "The equivalent of fewer than 16 independent events; the rate is uncertain.")
  text <- notes_text(tbl)
  expect_no_match(text, "confidence interval", fixed = TRUE)
  expect_equal(engine_workings_shown(tbl), character(0))
})

# The threshold the notes name is the one the engine stored on the join it
# built (API-DESIGN.md §13.1.2): `get_benchmark_data()` carries the one
# threshold it flagged the merged figures against as the join's own
# `sparse_threshold` member, and the report reads that member.
test_that("the join's stored threshold names the Partner notes", {
  t <- fixture_risk_own()
  bm <- join("usage_density_rate_table", t)
  bm$sparse_threshold <- 20L
  tbl <- render_case("Partner-Report", "all", "benchmark_data", bm,
                     "tbl-risk-density-rates")
  text <- notes_text(tbl)
  expect_match(text, "fewer than 20 independent events", fixed = TRUE)
  expect_no_match(text, "fewer than 16", fixed = TRUE)
})

# The department dataset is calculated at the threshold of the reference it
# is benchmarked against, never at a default of its own: `get_benchmark_data()`
# refuses datasets calculated at different thresholds, so a department kept
# at the engine default could not be benchmarked against a reference stored
# at another, and the report would have no data to render. This test drives
# the report's own data step over a stored reference: `referenceDataFile`
# reaches it through `_setup.qmd`'s real read of the file, and the import is
# the real `neoipcr::import_dhis2()` run against the synthetic instance of
# `helper-dhis2-mock.R`, served through httr2's response mock so no request
# leaves the process. The test asserts the data step's request shapes on the
# URLs that mock records: the step must reach exactly the six endpoints the
# import performs, must read the program by its `NEOIPC_CORE` code and the
# World Bank class set from `/api/metadata`, must ask `/api/organisationUnits`
# for the department type, and must scope the three tracker reads to the
# resolved program id over the accessible units — assertions a replaced
# `import_dhis2` could never satisfy, since it records nothing. With the unit
# parameter empty the step queries the accessible units, so only these URLs
# can show that it reached an instance at all. The reference
# beside it is calculated over the same wire through the same import path,
# with the dataset options the data step itself passes, at the stored
# threshold; the eligibility and validation filters run on their report
# defaults. The join carries the reference's threshold, and the rendered
# footnotes name it.
test_that("the Partner Report calculates its department data at the reference's threshold", {
  before <- ls(globalenv())
  on.exit({
    if (exists("reference_file")) unlink(reference_file)
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup("Partner-Report", "all")
  suppressPackageStartupMessages(library(neoipcr))
  # A render in production takes its credentials the same way: the build
  # wrapper exports one of the `NEOIPC_DHIS2_*` variables and
  # `dhis2_connection_options()` reads it. The mock answers regardless of
  # what the request carries; what this pins is the path the connection
  # options take without a real instance.
  withr::local_envvar(NEOIPC_DHIS2_SESSION_ID = "test-session")
  # The reference is produced over the same wire with the dataset options
  # the Partner Report's data step passes (its `_setup.qmd` import call), so
  # the two sides of the join hold the same dimensions; only the stored
  # threshold differs.
  report_dataset_options <- neoipcr::dhis2_dataset_options(
    include_ineligible_patients = FALSE,
    include_invalid_patients = FALSE,
    include_world_bank_class = "full",
    include_country = "full",
    include_hospital = "pseudo",
    include_department = "pseudo",
    include_patient = "pseudo",
    patient_columns = c("birth_weight", "gestational_age"),
    include_enrollment = "pseudo",
    include_event = "pseudo",
    include_test_data = FALSE)
  reference_mock <- new_report_import_mock()
  httr2::local_mocked_responses(reference_mock$mock)
  raw <- neoipcr::import_dhis2(
    get_connection_options(hostname = "dhis2.example.org"),
    report_dataset_options)
  stored <- neoipcr::calculate_reference_data(raw, sparse_threshold = 20L)
  reference_file <- tempfile(fileext = ".json")
  writeBin(charToRaw(jsonlite::serializeJSON(stored)), reference_file)
  params <<- modifyList(params, list(
    dhis2Hostname = "dhis2.example.org",
    referenceDataFile = reference_file))
  setup_definition("Partner-Report", "periodParams")
  setup_definition("Partner-Report", "typedParams")
  setup_definition("Partner-Report", "reference_overridden")
  src <- knitr::purl(report_path("Partner-Report", "_setup.qmd"),
                     quiet = TRUE, output = tempfile(fileext = ".R"))
  # One top-level `if` of the purled setup, selected by its condition.
  run_branch <- function(condition) {
    e <- Filter(function(x) {
      is.call(x) && identical(as.character(x[[1]]), "if") &&
        grepl(condition, deparse(x[[2]]), fixed = TRUE)
    }, as.list(parse(src)))
    if (length(e) != 1L) {
      rlang::abort(paste0(
        "the Partner Report's setup holds no single top-level `if` on ",
        condition))
    }
    eval(e[[1L]], envir = globalenv())
  }
  # The reference is read from the file the import above wrote, over the same
  # wire as a top-level definition the harness reads by name, not a data-step
  # branch. The data step's own import is the partner read below, over a fresh
  # mock bound now, so the URLs the test records belong to that step alone.
  setup_definition("Partner-Report", "read_reference_file")
  setup_definition("Partner-Report", "reference_data")
  report_mock <- new_report_import_mock()
  httr2::local_mocked_responses(report_mock$mock)
  run_branch("params$partnerDataFile")
  us <- report_mock$urls()
  expect_length(us, 7L)
  paths <- vapply(us, function(u)
    sub("^/api/", "", httr2::url_parse(u)$path), character(1))
  expect_setequal(paths,
                  c("me", "metadata", "organisationUnits",
                    "systemSettings/KeyTrackedEntityInstanceMaxLimit",
                    "tracker/trackedEntities", "tracker/enrollments",
                    "tracker/events"))
  expect_match(grep("/api/metadata", us, value = TRUE),
               "NEOIPC_CORE", fixed = TRUE)
  expect_match(grep("/api/metadata", us, value = TRUE),
               "WORLD_BANK_CLASSES", fixed = TRUE)
  expect_match(grep("/api/organisationUnits", us, value = TRUE),
               "NEO_DEPARTMENT", fixed = TRUE)
  tracker <- grep("/tracker/", us, value = TRUE)
  expect_length(tracker, 3L)
  expect_match(tracker, "ouMode=ACCESSIBLE", fixed = TRUE)
  # The tracker reads must carry the id the metadata read resolved for the
  # NEOIPC_CORE code — taken from the corpus itself, never a hand-copied UID.
  program_id <- jsonlite::fromJSON(
    report_path("tests", "fixtures", "dhis2-import", "metadata-program.json"),
    simplifyVector = FALSE)$programs[[1]]$id
  expect_match(tracker, paste0("program=", program_id), fixed = TRUE)
  bm <- get("benchmark_data", envir = globalenv())
  expect_s3_class(bm, "neoipcr_bnch_ds")
  expect_equal(bm$sparse_threshold, 20)
  expect_equal(bm$metadata$own$sparse_threshold, 20)
  setup_definition("Partner-Report", "sparse_threshold")
  tbl <- build_table_chunk("Partner-Report", "tbl-patients-exposed")
  text <- notes_text(tbl)
  expect_match(text, "fewer than 20", fixed = TRUE)
  expect_no_match(text, "fewer than 16", fixed = TRUE)
  expect_equal(engine_workings_shown(tbl), character(0))
})

# The other side of that threshold rule: a department dataset stored before
# the reference was re-selected can carry a sparse-data threshold of its own,
# and `get_benchmark_data()` refuses such a join outright. An ordinary user
# must still get the report: the department's figures stand on their own
# flags and notes, every benchmark table takes its no-benchmark rendering,
# and the header says why the comparison is absent. Only this one classed
# condition falls back; every other condition the join raises stays
# uncaught.
test_that("the Partner Report renders a stored department dataset whose
           sparse-data threshold disagrees with the reference without a
           benchmark, and records both thresholds", {
  before <- ls(globalenv())
  on.exit({
    if (exists("partner_file")) unlink(partner_file)
    if (exists("reference_file")) unlink(reference_file)
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup("Partner-Report", "all")
  suppressPackageStartupMessages(library(neoipcr))
  raw <- fixture_import_exposure_patients()
  stored_own <- neoipcr::calculate_department_data(raw)
  stored_ref <- neoipcr::calculate_reference_data(raw, sparse_threshold = 20L)
  partner_file <- tempfile(fileext = ".json")
  reference_file <- tempfile(fileext = ".json")
  writeBin(charToRaw(jsonlite::serializeJSON(stored_own)), partner_file)
  writeBin(charToRaw(jsonlite::serializeJSON(stored_ref)), reference_file)
  params <<- modifyList(params, list(
    partnerDataFile = partner_file, referenceDataFile = reference_file))
  setup_definition("Partner-Report", "periodParams")
  setup_definition("Partner-Report", "typedParams")
  setup_definition("Partner-Report", "stored_sparse_threshold")
  setup_definition("Partner-Report", "benchmark_threshold_mismatch")
  src <- knitr::purl(report_path("Partner-Report", "_setup.qmd"),
                     quiet = TRUE, output = tempfile(fileext = ".R"))
  run_branch <- function(condition) {
    e <- Filter(function(x) {
      is.call(x) && identical(as.character(x[[1]]), "if") &&
        grepl(condition, deparse(x[[2]]), fixed = TRUE)
    }, as.list(parse(src)))
    if (length(e) != 1L) {
      rlang::abort(paste0(
        "the Partner Report's setup holds no single top-level `if` on ",
        condition))
    }
    eval(e[[1L]], envir = globalenv())
  }
  setup_definition("Partner-Report", "read_reference_file")
  setup_definition("Partner-Report", "reference_data")
  # The branch warns about the refusal; the test waits for that line and
  # pins it, so the warning stands asserted here rather than printed where a
  # whole-suite log reads it as a fault.
  logged <- capture.output(
    run_branch("params$partnerDataFile"), type = "output")
  expect_match(paste(logged, collapse = "\n"),
               "different sparse-data thresholds (16 and 20)", fixed = TRUE)
  bm <- get("benchmark_data", envir = globalenv())
  expect_s3_class(bm, "neoipcr_bnch_ds")
  expect_false("ref" %in% bm$dataset_names)
  expect_equal(bm$sparse_threshold, 16)
  mismatch <- get("benchmark_threshold_mismatch", envir = globalenv())
  expect_equal(mismatch, list(own = 16, reference = 20))
})

# A department dataset stored before the engine recorded its threshold in
# `metadata$sparse_threshold` outlives every deployment that reads it; the
# report's reader then applies the engine's own default, 16, and the note
# names that default beside the reference's threshold.
test_that("the Partner Report reads a stored department dataset without a
           sparse-data threshold member at the engine's default of 16", {
  before <- ls(globalenv())
  on.exit({
    if (exists("partner_file")) unlink(partner_file)
    if (exists("reference_file")) unlink(reference_file)
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup("Partner-Report", "all")
  suppressPackageStartupMessages(library(neoipcr))
  raw <- fixture_import_exposure_patients()
  stored_own <- neoipcr::calculate_department_data(raw)
  stored_own$metadata$sparse_threshold <- NULL
  stored_ref <- neoipcr::calculate_reference_data(raw, sparse_threshold = 20L)
  partner_file <- tempfile(fileext = ".json")
  reference_file <- tempfile(fileext = ".json")
  writeBin(charToRaw(jsonlite::serializeJSON(stored_own)), partner_file)
  writeBin(charToRaw(jsonlite::serializeJSON(stored_ref)), reference_file)
  params <<- modifyList(params, list(
    partnerDataFile = partner_file, referenceDataFile = reference_file))
  setup_definition("Partner-Report", "periodParams")
  setup_definition("Partner-Report", "typedParams")
  setup_definition("Partner-Report", "stored_sparse_threshold")
  setup_definition("Partner-Report", "benchmark_threshold_mismatch")
  src <- knitr::purl(report_path("Partner-Report", "_setup.qmd"),
                     quiet = TRUE, output = tempfile(fileext = ".R"))
  run_branch <- function(condition) {
    e <- Filter(function(x) {
      is.call(x) && identical(as.character(x[[1]]), "if") &&
        grepl(condition, deparse(x[[2]]), fixed = TRUE)
    }, as.list(parse(src)))
    if (length(e) != 1L) {
      rlang::abort(paste0(
        "the Partner Report's setup holds no single top-level `if` on ",
        condition))
    }
    eval(e[[1L]], envir = globalenv())
  }
  setup_definition("Partner-Report", "read_reference_file")
  setup_definition("Partner-Report", "reference_data")
  # The reader's default carries the same refusal notice as the mismatching
  # stored threshold; the test waits for it and pins the default beside the
  # reference's own number.
  logged <- capture.output(
    run_branch("params$partnerDataFile"), type = "output")
  expect_match(paste(logged, collapse = "\n"),
               "different sparse-data thresholds (16 and 20)", fixed = TRUE)
  mismatch <- get("benchmark_threshold_mismatch", envir = globalenv())
  expect_equal(mismatch, list(own = 16, reference = 20))
  bm <- get("benchmark_data", envir = globalenv())
  expect_false("ref" %in% bm$dataset_names)
})

# The incidence table: the department's own density merges and takes the
# rate-form note on its count; the reference's third quartile opens.
test_that("the Partner incidence table merges the joined intervals", {
  n <- 3L
  t <- tibble::tibble(
    inf = c("si", "bsi", "nec"),
    n_own = c(900L, 40L, 9L),
    pooled_own = c(1.8, 0.7, 0.4),
    ci_lower_own = c(1.1, NA_real_, 0.1),
    ci_upper_own = c(2.9, NA_real_, 1.6),
    n_ref = c(2000L, 90L, 30L),
    pooled_ref = c(1.5, 0.5, 0.3),
    ci_lower_ref = c(1.0, 0.2, 0.1),
    ci_upper_ref = c(2.2, 1.0, 0.7),
    q1_ref = c(0.8, 0.3, 0.2),
    q2_ref = c(1.5, 0.6, 0.5),
    q3_ref = c(3.0, 1.2, 0.9),
    q1_ci_lower_ref = c(0.4, 0.1, 0.05),
    q1_ci_upper_ref = c(1.1, 0.5, 0.4),
    q2_ci_lower_ref = c(1.0, 0.4, 0.3),
    q2_ci_upper_ref = c(2.1, 0.9, 0.8),
    q3_ci_lower_ref = c(2.0, 0.8, 0.6),
    q3_ci_upper_ref = c(NA_real_, 1.8, 1.4),
    q3_ci_lower_open_ref = rep(FALSE, n),
    q3_ci_upper_open_ref = c(TRUE, FALSE, FALSE),
    q1_ci_lower_open_ref = rep(FALSE, n),
    q1_ci_upper_open_ref = rep(FALSE, n),
    q2_ci_lower_open_ref = rep(FALSE, n),
    q2_ci_upper_open_ref = rep(FALSE, n)) |>
    cbind(flag_cols(list(sparse_data = c(FALSE, FALSE, TRUE),
                         no_interval = c(FALSE, TRUE, FALSE)), n))
  tbl <- render_case("Partner-Report", "all", "benchmark_data",
                     join("incidence_density_rate_table", t),
                     "tbl-incidence-density-rates")
  expect_equal(norm(body_cells(tbl, header_en$rate))[[1]], "1.8 (1.1\u20132.9)")
  expect_equal(norm(body_cells(tbl, header_en$rate))[[2]], "0.7")
  expect_equal(norm(body_cells(tbl, header_en$q3))[[1]], "3.0 (2.0\u2013open)")
  text <- notes_text(tbl)
  expect_match(text, rate_note, fixed = TRUE)
  expect_match(text, "cannot be estimated", fixed = TRUE)
  expect_equal(engine_workings_shown(tbl), character(0))
})

# The device-associated table, its own row flagged sparse on an interval it
# still carries, so the note stands; the reference opens its third quartile.
device_join_fixture <- function() {
  n <- 3L
  tibble::tibble(
    dev = c("cvc", "pvc", "inv"),
    n_own = c(300L, 12L, 60L),
    pooled_own = c(4.5, 1.0, 2.0),
    ci_lower_own = c(3.8, NA_real_, 1.4),
    ci_upper_own = c(5.3, NA_real_, 2.8),
    n_ref = c(900L, 40L, 200L),
    pooled_ref = c(3.5, 1.2, 2.4),
    ci_lower_ref = c(3.0, 0.6, 1.9),
    ci_upper_ref = c(4.1, 2.2, 3.0),
    q1_ref = c(2.8, 0.8, 1.6),
    q2_ref = c(3.4, 1.1, 2.3),
    q3_ref = c(4.2, 1.8, 3.1),
    q1_ci_lower_ref = c(2.2, 0.4, 1.1),
    q1_ci_upper_ref = c(3.3, 1.2, 2.0),
    q2_ci_lower_ref = c(2.8, 0.7, 1.8),
    q2_ci_upper_ref = c(4.0, 1.6, 2.8),
    q3_ci_lower_ref = c(3.5, 1.2, 2.4),
    q3_ci_upper_ref = c(NA_real_, 2.6, 4.0),
    q3_ci_upper_open_ref = c(TRUE, FALSE, FALSE)) |>
    cbind(flag_cols(list(sparse_data = c(FALSE, FALSE, TRUE),
                         no_interval = c(FALSE, TRUE, FALSE)), n))
}

test_that("the Partner device-associated table merges the joined intervals", {
  t <- device_join_fixture()
  tbl <- render_case("Partner-Report", "all", "benchmark_data",
                     join("dev_ass_incidence_density_rate_table", t),
                     "tbl-device-associated-incidence-density-rates")
  expect_equal(norm(body_cells(tbl, header_en$rate))[[1]], "4.5 (3.8\u20135.3)")
  expect_equal(norm(body_cells(tbl, header_en$rate))[[2]], "1.0")
  expect_equal(norm(body_cells(tbl, header_en$pooled))[[1]], "3.5 (3.0\u20134.1)")
  expect_equal(norm(body_cells(tbl, header_en$q3))[[1]], "4.2 (3.5\u2013open)")
  text <- notes_text(tbl)
  expect_match(text, rate_note, fixed = TRUE)
  expect_match(text, "cannot be estimated", fixed = TRUE)
  expect_equal(engine_workings_shown(tbl), character(0))
})

# The device table's reference block too: with no interval printed, its
# flagged sparse row keeps the note in the short `_no_ci` form.
test_that("the Partner device table notes the reference's sparse row short when no interval prints", {
  t <- device_join_fixture() |>
    cbind(flag_cols(list(sparse_data = c(TRUE, FALSE, FALSE),
                         no_interval = FALSE), nrow(device_join_fixture()),
                    suffix = "_ref"))
  tbl <- render_case("Partner-Report", "none", "benchmark_data",
                     join("dev_ass_incidence_density_rate_table", t),
                     "tbl-device-associated-incidence-density-rates")
  pooled_notes <- cell_footnotes(tbl, header_en$pooled)
  expect_equal(pooled_notes[["1"]],
    "The equivalent of fewer than 16 independent events; the rate is uncertain.")
  text <- notes_text(tbl)
  expect_no_match(text, "confidence interval", fixed = TRUE)
  expect_equal(engine_workings_shown(tbl), character(0))
})

# The device table's Q1 zero note stands with the intervals: the tests of
# this table never flagged a reference row zero before this one, and
# `q1_zero_notes()` silently drops the note when its suffix names no column.
test_that("the Partner device table notes the reference's zero row under Q1", {
  t <- device_join_fixture()
  t$q1_ref[3] <- 0
  t <- t |>
    cbind(flag_cols(list(q1_zero_note = c(FALSE, FALSE, TRUE)), 3L,
                    suffix = "_ref")) |>
    cbind(tibble::tibble(zero_departments_ref = c(0L, 0L, 4L),
                         entering_departments_ref = c(20L, 20L, 11L)))
  tbl <- render_case("Partner-Report", "all", "benchmark_data",
                     join("dev_ass_incidence_density_rate_table", t),
                     "tbl-device-associated-incidence-density-rates")
  q1_notes <- cell_footnotes(tbl, header_en$q1)
  note <- if ("3" %in% names(q1_notes)) q1_notes[["3"]] else ""
  expect_match(note, "None recorded in 4 of 11 departments", fixed = TRUE)
  expect_equal(engine_workings_shown(tbl), character(0))
})

# Where the table prints no interval, the share form of the reference's
# sparse-data note takes its short wording too: the microbiological-testing
# table's reference row reads the short positive share note here.
test_that("the Partner testing table notes the reference's sparse share short when no interval prints", {
  n <- 3L
  t <- fixture_detection_own() |>
    dplyr::mutate(
      q1_ci_lower_open_ref = rep(FALSE, n),
      q1_ci_upper_open_ref = rep(FALSE, n),
      q2_ci_lower_open_ref = rep(FALSE, n),
      q2_ci_upper_open_ref = rep(FALSE, n),
      q3_ci_lower_open_ref = rep(FALSE, n),
      q3_ci_upper_open_ref = rep(FALSE, n)) |>
    cbind(flag_cols(list(sparse_data = FALSE, no_interval = FALSE), n)) |>
    cbind(flag_cols(list(sparse_data = c(TRUE, FALSE, FALSE),
                         no_interval = FALSE), n, suffix = "_ref"))
  tbl <- render_case("Partner-Report", "none", "benchmark_data",
                     join("infectious_agent_detection_rate_per_inf_type_table",
                          t),
                     "tbl-infectious-agent-detection-rate")
  text <- notes_text(tbl)
  expect_match(
    text,
    "The equivalent of fewer than 16 independent tested infections in the denominator; the share is uncertain.",
    fixed = TRUE)
  expect_no_match(text, "the share is uncertain, as its confidence interval",
                  fixed = TRUE)
  expect_equal(engine_workings_shown(tbl), character(0))
})

# The antibiotic-utilization table as the benchmark join hands it: the
# department's own share is sparse on the second row and stands without an
# interval on the third, the first row's share interval rests on few degrees
# of freedom, and the reference's share is sparse on the third row. The table
# prints none of the share's engine columns.
ab_partner_utilization_fixture <- function() {
  n <- 3L
  tibble::tibble(
    row_id = c("A01", "A01AB", "G01"),
    atc5_group = c("A01", "A01", "G01"),
    row_type = c("atc5", "substance", "atc5"),
    display_name = c("STOMATOLOGICAL", "PENICILLINS", "ANTIINFECTIVES"),
    aware = c("WHO_AWARE_ACCESS", "WHO_AWARE_ACCESS", "WHO_AWARE_WATCH"),
    n_own = c(500L, 480L, 9L),
    pooled_own = c(6.0, 5.5, 0.2),
    ci_lower_own = c(5.4, 4.9, NA_real_),
    ci_upper_own = c(6.7, 6.1, NA_real_),
    n_ref = c(1200L, 1100L, 60L),
    pooled_ref = c(5.0, 4.6, 0.4),
    ci_lower_ref = c(4.5, 4.1, 0.1),
    ci_upper_ref = c(5.6, 5.2, 0.9),
    q1_ref = c(3.8, 3.4, 0.2),
    q2_ref = c(5.0, 4.6, 0.4),
    q3_ref = c(6.4, 6.0, 0.7),
    q1_ci_lower_ref = c(3.2, 2.9, 0.05),
    q1_ci_upper_ref = c(4.4, 4.0, 0.3),
    q2_ci_lower_ref = c(4.2, 3.9, 0.15),
    q2_ci_upper_ref = c(5.9, 5.4, 0.7),
    q3_ci_lower_ref = c(5.4, 5.1, 0.3),
    q3_ci_upper_ref = c(NA_real_, 7.4, 1.2),
    q3_ci_upper_open_ref = c(TRUE, FALSE, FALSE)) |>
    cbind(flag_cols(list(sparse_data = c(FALSE, TRUE, TRUE),
                         no_interval = c(FALSE, FALSE, TRUE)), n)) |>
    # The utilization share columns the engine stores beside the rate, as
    # `.utilization_share_columns` names them and the benchmark join suffixes
    # them; the table prints none of them.
    cbind(tibble::tibble(
      n_receiving_own = c(120L, 115L, 2L),
      n_any_antibiotic_own = c(300L, 290L, 4L),
      pooled_share_own = c(40.0, 39.5, 50.0),
      ci_lower_share_own = c(36.0, 35.1, NA_real_),
      ci_upper_share_own = c(44.2, 43.8, NA_real_),
      effective_value_share_own = c(105.0, 101.0, 1.0),
      ci_df_share_own = c(2.5, 2.4, NA_real_),
      no_interval_share_own = c(FALSE, FALSE, TRUE),
      sparse_data_share_own = c(FALSE, TRUE, TRUE),
      df_low_share_own = c(TRUE, FALSE, FALSE),
      few_patients_share_own = c(FALSE, FALSE, FALSE),
      n_contributing_patients_share_own = c(10L, 9L, 1L),
      pooled_share_ref = c(38.0, 37.2, 45.0),
      sparse_data_share_ref = c(FALSE, FALSE, TRUE),
      q1_share_ref = c(30.0, 29.5, 40.0),
      q1_ci_lower_open_share_ref = c(FALSE, FALSE, FALSE),
      quartile_departments_share_ref = c(6L, 6L, 2L)))
}

# A flagged row still carrying its interval takes the rate-form note; the row
# without one stands bare with the no-interval note.
test_that("the Partner antibiotic-utilization table merges the joined figures", {
  t <- ab_partner_utilization_fixture()
  tbl <- render_case("Partner-Report", "all", "benchmark_data",
                     join("antibiotic_utilization_table", t),
                     "tbl-antibiotic-utilization")
  expect_equal(norm(body_cells(tbl, header_en$rate))[[1]], "6.0 (5.4\u20136.7)")
  expect_equal(norm(body_cells(tbl, header_en$rate))[[3]], "0.2")
  expect_equal(norm(body_cells(tbl, header_en$q3))[[1]], "6.4 (5.4\u2013open)")
  text <- notes_text(tbl)
  expect_match(text, rate_note, fixed = TRUE)
  expect_match(text, "cannot be estimated", fixed = TRUE)
  expect_equal(engine_workings_shown(tbl), character(0))
})

# The share's stored flags choose the share's own notes, on the share's own
# cells: the department's second row takes the share form of the sparse-data
# note on its share count, naming the patients given any antibiotic as the
# denominator; its third row stands under its share with the no-interval note
# and its first row's figure with the few-infants width note, the department's
# few-degrees-of-freedom flag read as that width, the department's clusters
# being its infants; the reference's sparse share row stands under the
# reference's share figure.
test_that("the Partner antibiotic-utilization table notes the share's stored flags", {
  t <- ab_partner_utilization_fixture()
  tbl <- render_case("Partner-Report", "all", "benchmark_data",
                     join("antibiotic_utilization_table", t),
                     "tbl-antibiotic-utilization")
  expect_equal(cell_footnotes(tbl, "share_count")[["2"]],
               share_note("patients given any antibiotic"))
  expect_equal(
    cell_footnotes(tbl, "share_rate")[["3"]],
    "Its uncertainty cannot be estimated from the data, so it has no confidence interval.")
  expect_match(
    cell_footnotes(tbl, "share_rate")[["1"]],
    "Fewer than 9 infants, or infants contributing very unequally, carry this figure, so the width of its interval is itself uncertain.",
    fixed = TRUE)
  expect_equal(cell_footnotes(tbl, "share_pooled")[["3"]],
               share_note("patients given any antibiotic"))
  # The no-interval row's sparse flag stands excluded: no sparse note reaches
  # the share's own count there.
  expect_false("3" %in% names(cell_footnotes(tbl, "share_count")))
  expect_equal(engine_workings_shown(tbl), character(0))
})

# A dataset stored before the share flags chose the note from the raw count
# of patients given any antibiotic — the denominator the note names — never
# from the smaller receiving count: a row with few receivers among many
# patients given any antibiotic stands without a note, and only a row whose
# denominator is sparse takes one, as the rate's own fallback does.
test_that("the Partner antibiotic-utilization share falls back to the raw denominator without stored flags", {
  # NEOIPC-PERMANENT(dataset-format): this test pins the dataset's rendering
  # from before the share flags; see the marker at the head of
  # reports/common/interval-flags.R.
  t <- ab_partner_utilization_fixture()
  t <- dplyr::select(t, -dplyr::any_of(c(
    "sparse_data_share_own", "no_interval_share_own", "df_low_share_own",
    "few_patients_share_own")))
  t$n_receiving_own[2] <- 4L
  t$pooled_share_own[2] <- 1.38
  t$n_receiving_own[3] <- 9L
  t$n_any_antibiotic_own[3] <- 9L
  t$pooled_share_own[3] <- 100
  tbl <- render_case("Partner-Report", "all", "benchmark_data",
                     join("antibiotic_utilization_table", t),
                     "tbl-antibiotic-utilization")
  expect_false("2" %in% names(cell_footnotes(tbl, "share_count")))
  expect_equal(cell_footnotes(tbl, "share_count")[["3"]],
               share_note("patients given any antibiotic"))
})

test_that("the Partner antibiotic-utilization table notes the share short when no interval prints", {
  t <- ab_partner_utilization_fixture()
  tbl <- render_case("Partner-Report", "none", "benchmark_data",
                     join("antibiotic_utilization_table", t),
                     "tbl-antibiotic-utilization")
  share_short <- "The equivalent of fewer than 16 independent patients given any antibiotic in the denominator; the share is uncertain."
  expect_equal(cell_footnotes(tbl, "share_count")[["2"]], share_short)
  expect_equal(cell_footnotes(tbl, "share_pooled")[["3"]], share_short)
  expect_equal(
    cell_footnotes(tbl, "share_rate")[["3"]],
    "Its uncertainty cannot be estimated from the data.")
  text <- notes_text(tbl)
  expect_no_match(text, "as its confidence interval", fixed = TRUE)
  expect_no_match(text, "degrees of freedom", fixed = TRUE)
  expect_equal(engine_workings_shown(tbl), character(0))
})

# The department's intervals and the reference's print or not by themselves,
# so a note speaks of an interval only where that of its own figure prints.
test_that("the Partner antibiotic shares' notes follow the interval of their own figure", {
  units <- "patients given any antibiotic"
  short <- sub(", as its confidence interval shows", "", share_note(units),
               fixed = TRUE)
  for (printed in c("rate", "pooled")) {
    tbl <- render_case("Partner-Report", printed, "benchmark_data",
                       join("antibiotic_utilization_table",
                            ab_partner_utilization_fixture()),
                       "tbl-antibiotic-utilization")
    own <- printed == "rate"
    expect_equal(cell_footnotes(tbl, "share_count")[["2"]],
                 if (own) share_note(units) else short, info = printed)
    expect_identical("1" %in% names(cell_footnotes(tbl, "share_rate")), own,
                     info = printed)
    expect_equal(cell_footnotes(tbl, "share_pooled")[["3"]],
                 if (own) short else share_note(units), info = printed)
  }
})

# The resistance-test table: the department's share is a percentage over the
# infectious agents eligible for a resistance test, so its sparse-data note
# takes the share form and names that denominator.
test_that("the Partner resistance-test table merges the joined intervals", {
  n <- 2L
  t <- tibble::tibble(
    abr = c("amp", "gen"),
    i = c(1, 2),
    cond = c("none", "if_3gcr"),
    n_own = c(400L, 8L),
    pooled_own = c(72.5, 12.5),
    ci_lower_own = c(65.0, 4.1),
    ci_upper_own = c(80.1, 27.1),
    n_ref = c(900L, 60L),
    pooled_ref = c(68.0, 20.0),
    ci_lower_ref = c(64.0, 8.0),
    ci_upper_ref = c(72.1, 38.0),
    q1_ref = c(58.0, 12.0),
    q2_ref = c(68.0, 20.0),
    q3_ref = c(78.0, 30.0),
    q1_ci_lower_ref = c(52.0, 6.0),
    q1_ci_upper_ref = c(64.0, 18.0),
    q2_ci_lower_ref = c(61.0, 10.0),
    q2_ci_upper_ref = c(75.0, 28.0),
    q3_ci_lower_ref = c(70.0, 18.0),
    q3_ci_upper_ref = c(NA_real_, 44.0),
    q3_ci_upper_open_ref = c(TRUE, FALSE)) |>
    cbind(flag_cols(list(sparse_data = c(FALSE, TRUE),
                         no_interval = FALSE), n))
  tbl <- render_case("Partner-Report", "all", "benchmark_data",
                     join("resistance_test_rate_table", t),
                     "tbl-resistance-test-rate")
  expect_equal(norm(body_cells(tbl, header_en$rate))[[1]],
               "72.5 (65.0\u201380.1)")
  expect_equal(norm(body_cells(tbl, header_en$pooled))[[1]],
               "68.0 (64.0\u201372.1)")
  expect_equal(norm(body_cells(tbl, header_en$q3))[[1]], "78.0 (70.0\u2013open)")
  expect_match(
    notes_text(tbl),
    share_note(
      "infectious agents eligible for antibiotic resistance test recording"),
    fixed = TRUE)
  expect_equal(engine_workings_shown(tbl), character(0))
})

# The secondary-BSI table: the rate's denominator is the followed-up
# infections, so its own sparse row's note names them in the share form.
test_that("the Partner secondary-BSI table merges the joined intervals", {
  n <- 3L
  t <- tibble::tibble(
    event_type_key = c("nec", "hap", "ssi"),
    n_own = c(0L, 30L, 5L),
    followup_n_own = c(0L, 40L, 8L),
    total_n_own = c(14L, 50L, 30L),
    followup_pooled_own = c(0.0, 80.0, 26.7),
    pooled_own = c(0.0, 75.0, 62.5),
    ci_lower_own = c(NA_real_, 59.1, 24.5),
    ci_upper_own = c(NA_real_, 86.1, 91.5),
    pooled_ref = c(5.0, 65.0, 55.0),
    ci_lower_ref = c(3.0, 63.0, 52.0),
    ci_upper_ref = c(8.0, 67.0, 58.0),
    q1_ref = c(2.0, 55.0, 48.0),
    q2_ref = c(5.0, 62.0, 55.0),
    q3_ref = c(8.0, 80.0, 62.0),
    q1_ci_lower_ref = c(1.0, 50.0, 42.0),
    q1_ci_upper_ref = c(4.0, 60.0, 52.0),
    q2_ci_lower_ref = c(3.0, 57.0, 49.0),
    q2_ci_upper_ref = c(7.0, 68.0, 60.0),
    q3_ci_lower_ref = c(5.0, 75.0, 55.0),
    q3_ci_upper_ref = c(12.0, NA_real_, 70.0),
    q3_ci_upper_open_ref = c(FALSE, TRUE, FALSE)) |>
    cbind(flag_cols(list(sparse_data = c(FALSE, FALSE, TRUE),
                         no_interval = c(TRUE, FALSE, FALSE)), n))
  tbl <- render_case("Partner-Report", "all", "benchmark_data",
                     join("secondary_bsi_rate_table", t),
                     "tbl-secondary-bsi-rates")
  expect_equal(norm(body_cells(tbl, header_en$rate))[[2]],
               "75.0 (59.1\u201386.1)")
  expect_equal(norm(body_cells(tbl, header_en$pooled))[[1]], "5.0 (3.0\u20138.0)")
  expect_equal(norm(body_cells(tbl, header_en$q3))[[2]], "80.0 (75.0\u2013open)")
  # The two sparse notes stand apart: the rate's own note names the
  # followed-up infections its denominator counts, and the follow-up share's
  # note names all infections of the type without an interval clause.
  expect_match(
    notes_text(tbl),
    share_note("infections with follow-up for secondary BSI"), fixed = TRUE)
  expect_match(
    notes_text(tbl),
    "The equivalent of fewer than 16 independent infections of this type in the denominator; the share is uncertain.",
    fixed = TRUE)
  expect_match(notes_text(tbl), "cannot be estimated", fixed = TRUE)
  expect_equal(engine_workings_shown(tbl), character(0))
})

# The stored flag, not the raw count, calls the department's sparse note on
# this table: the flagged row keeps its note though its own count stands at
# twice the threshold, and the clean row below the threshold keeps none. The
# join's reference block carries the departments' quartile count too, which
# stays hidden with the other workings — the table drops it where it drops
# the reference's follow-up helper columns.
test_that("the Partner secondary-BSI table follows the stored flag over the raw count", {
  n <- 3L
  t <- tibble::tibble(
    event_type_key = c("nec", "hap", "ssi"),
    n_own = c(40L, 5L, 30L),
    followup_n_own = c(50L, 10L, 40L),
    total_n_own = c(60L, 90L, 70L),
    followup_pooled_own = c(83.3, 11.1, 57.1),
    pooled_own = c(80.0, 50.0, 75.0),
    ci_lower_own = c(59.1, 24.5, 59.1),
    ci_upper_own = c(86.1, 91.5, 86.1),
    pooled_ref = c(60.0, 55.0, 58.0),
    ci_lower_ref = c(53.0, 52.0, 51.0),
    ci_upper_ref = c(67.0, 62.0, 61.0),
    q1_ref = c(50.0, 48.0, 49.0),
    q2_ref = c(60.0, 55.0, 58.0),
    q3_ref = c(70.0, 68.0, 62.0),
    q1_ci_lower_ref = c(42.0, 40.0, 41.0),
    q1_ci_upper_ref = c(58.0, 52.0, 54.0),
    q2_ci_lower_ref = c(52.0, 49.0, 50.0),
    q2_ci_upper_ref = c(68.0, 62.0, 63.0),
    q3_ci_lower_ref = c(60.0, 58.0, 55.0),
    q3_ci_upper_ref = c(80.0, 78.0, 72.0)) |>
    cbind(flag_cols(list(sparse_data = c(TRUE, FALSE, FALSE),
                         no_interval = rep(FALSE, n),
                         df_low = rep(FALSE, n),
                         few_patients = rep(FALSE, n)), n)) |>
    cbind(flag_cols(list(sparse_data = rep(FALSE, n),
                         no_interval = rep(FALSE, n),
                         df_low = rep(FALSE, n),
                         few_patients = rep(FALSE, n)), n, suffix = "_ref")) |>
    cbind(tibble::tibble(
      n_ref = c(500L, 400L, 450L),
      quartile_departments_ref = rep(10L, n)))
  tbl <- render_case("Partner-Report", "all", "benchmark_data",
                     join("secondary_bsi_rate_table", t),
                     "tbl-secondary-bsi-rates")
  # Only the flagged row notes: row 1, whose 40 own counts stand above the
  # threshold; row 2, with 5, stands clean because the flag says so.
  count_notes <- cell_footnotes(tbl, header_en$count)
  expect_equal(names(count_notes), "1")
  expect_match(
    count_notes[[1]],
    share_note("infections with follow-up for secondary BSI"), fixed = TRUE)
  expect_equal(engine_workings_shown(tbl), character(0))
})

# The same table as a dataset stored before the engine held flags: with no
# flag column anywhere, the raw own count calls the note again — row 2 with
# its 5 own counts, which the flagged rendering in "follows the stored flag
# over the raw count" above kept clean.
test_that("the Partner secondary-BSI table from before the engine notes the raw counts", {
  # NEOIPC-PERMANENT(dataset-format): this test pins the pre-engine dataset's
  # rendering; see the marker at the head of reports/common/interval-flags.R.
  n <- 3L
  t <- old_shape(tibble::tibble(
    event_type_key = c("nec", "hap", "ssi"),
    n_own = c(40L, 5L, 30L),
    followup_n_own = c(50L, 10L, 40L),
    total_n_own = c(60L, 90L, 70L),
    followup_pooled_own = c(83.3, 11.1, 57.1),
    pooled_own = c(80.0, 50.0, 75.0),
    ci_lower_own = c(59.1, 24.5, 59.1),
    ci_upper_own = c(86.1, 91.5, 86.1),
    n_ref = c(500L, 400L, 450L),
    pooled_ref = c(60.0, 55.0, 58.0),
    ci_lower_ref = c(53.0, 52.0, 51.0),
    ci_upper_ref = c(67.0, 62.0, 61.0),
    q1_ref = c(50.0, 48.0, 49.0),
    q2_ref = c(60.0, 55.0, 58.0),
    q3_ref = c(70.0, 68.0, 62.0),
    q1_ci_lower_ref = c(42.0, 40.0, 41.0),
    q1_ci_upper_ref = c(58.0, 52.0, 54.0),
    q2_ci_lower_ref = c(52.0, 49.0, 50.0),
    q2_ci_upper_ref = c(68.0, 62.0, 63.0),
    q3_ci_lower_ref = c(60.0, 58.0, 55.0),
    q3_ci_upper_ref = c(80.0, 78.0, 72.0)) |>
    cbind(flag_cols(list(sparse_data = c(TRUE, FALSE, FALSE),
                         no_interval = rep(FALSE, n)), n)) |>
    cbind(tibble::tibble(quartile_departments_ref = rep(10L, n))))
  tbl <- render_case("Partner-Report", "all", "benchmark_data",
                     join("secondary_bsi_rate_table", t),
                     "tbl-secondary-bsi-rates")
  count_notes <- cell_footnotes(tbl, header_en$count)
  expect_equal(names(count_notes), "2")
  expect_match(
    count_notes[[1]],
    share_note("infections with follow-up for secondary BSI"), fixed = TRUE)
})

# The resistance-category table: the engine's rate is per 1000 patient-days,
# so its own sparse row's note keeps the rate form.
test_that("the Partner resistance-category table merges the joined intervals", {
  n <- 2L
  t <- tibble::tibble(
    abr = c("3gcr", "3gcr"),
    level = c(0, 1),
    rank = c(NA_character_, "Species"),
    node_id = c("3gcr", "ncbitaxon:Ecoli"),
    parent_id = c(NA_character_, "3gcr"),
    group = c("3GCR", "Escherichia coli"),
    n_own = c(250L, 12L),
    total_own = c(25000, 900),
    n_total_only_own = c(0L, NA_integer_),
    pooled_own = c(3.3, 10.0),
    ci_lower_own = c(2.4, 5.0),
    ci_upper_own = c(4.6, 18.0),
    pooled_ref = c(4.0, 12.0),
    ci_lower_ref = c(3.4, 7.0),
    ci_upper_ref = c(4.7, 20.0),
    q1_ref = c(3.0, 8.0),
    q2_ref = c(4.0, 12.0),
    q3_ref = c(6.0, 18.0),
    q1_ci_lower_ref = c(2.4, 5.0),
    q1_ci_upper_ref = c(3.8, 11.0),
    q2_ci_lower_ref = c(3.2, 8.0),
    q2_ci_upper_ref = c(5.0, 16.0),
    q3_ci_lower_ref = c(4.6, 12.0),
    q3_ci_upper_ref = c(NA_real_, 26.0),
    q3_ci_upper_open_ref = c(TRUE, FALSE),
    q1_zero_note_ref = c(TRUE, FALSE),
    zero_departments_ref = c(4L, 0L),
    entering_departments_ref = rep(18L, n),
    quartile_departments_ref = rep(18L, n)) |>
    cbind(flag_cols(list(sparse_data = c(FALSE, TRUE),
                         no_interval = FALSE), n))
  tbl <- render_case("Partner-Report", "all", "benchmark_data",
                     join("abr_infection_rate_table", t),
                     "tbl-abr-infection-rate")
  expect_equal(norm(body_cells(tbl, header_en$rate))[[1]], "3.3 (2.4\u20134.6)")
  expect_equal(norm(body_cells(tbl, header_en$pooled))[[1]], "4.0 (3.4\u20134.7)")
  expect_equal(norm(body_cells(tbl, header_en$q3))[[1]], "6.0 (4.6\u2013open)")
  expect_match(notes_text(tbl), rate_note, fixed = TRUE)
  expect_match(notes_text(tbl), "None recorded in 4 of 18 departments",
               fixed = TRUE)
  expect_equal(engine_workings_shown(tbl), character(0))
})

# The infectious-agent resistance table: both the resistance rate and the
# tested share take the share form on the engine's rows, the rate naming the
# infections with a result for the agent as its denominator.
test_that("the Partner infectious-agent resistance table merges its intervals", {
  n <- 2L
  t <- tibble::tibble(
    abr = c("3gcr", "3gcr"),
    level = c(0, 1),
    rank = c(NA_character_, "Species"),
    node_id = c("3gcr", "ncbitaxon:Ecoli"),
    parent_id = c(NA_character_, "3gcr"),
    group = c("3GCR", "Escherichia coli"),
    n_own = c(400L, 8L),
    total_own = c(550L, 12L),
    pooled_own = c(72.5, 12.5),
    ci_lower_own = c(65.0, 4.1),
    ci_upper_own = c(80.1, 27.1),
    tested_n_own = c(480L, 9L),
    tested_total_own = c(576L, 10L),
    tested_pooled_own = c(83.3, 90.0),
    tested_ci_lower_own = c(79.0, 40.0),
    tested_ci_upper_own = c(87.0, 99.0),
    pooled_ref = c(70.0, 15.0),
    ci_lower_ref = c(66.0, 6.0),
    ci_upper_ref = c(73.9, 29.0),
    q1_ref = c(60.0, 8.0),
    q2_ref = c(70.0, 14.0),
    q3_ref = c(80.0, 24.0),
    q1_ci_lower_ref = c(52.0, 4.0),
    q1_ci_upper_ref = c(66.0, 12.0),
    q2_ci_lower_ref = c(61.0, 8.0),
    q2_ci_upper_ref = c(76.0, 22.0),
    q3_ci_lower_ref = c(72.0, 16.0),
    q3_ci_upper_ref = c(NA_real_, 34.0),
    q3_ci_upper_open_ref = c(TRUE, FALSE),
    q1_zero_note_ref = c(TRUE, FALSE),
    zero_departments_ref = c(2L, 0L),
    entering_departments_ref = rep(11L, n),
    quartile_departments_ref = rep(11L, n)) |>
    cbind(flag_cols(list(sparse_data = c(FALSE, TRUE),
                         no_interval = FALSE), n)) |>
    cbind(flag_cols(list(sparse_data = c(FALSE, TRUE),
                         no_interval = FALSE), n, prefix = "tested_"))
  tbl <- render_case("Partner-Report", "all", "benchmark_data",
                     join("infectious_agent_resistance_rate_table", t),
                     "tbl-organism-resistance-rate")
  expect_equal(norm(body_cells(tbl, header_en$rate))[[1]],
               "72.5 (65.0\u201380.1)")
  expect_equal(norm(body_cells(tbl, header_en$tested))[[1]],
               "83.3 (79.0\u201387.0)")
  expect_equal(norm(body_cells(tbl, header_en$q3))[[1]], "80.0 (72.0\u2013open)")
  expect_match(
    notes_text(tbl),
    share_note(paste("infections with a result for an infectious agent at",
                     "or beneath the row")),
    fixed = TRUE)
  expect_match(notes_text(tbl), "None recorded in 2 of 11 departments",
               fixed = TRUE)
  expect_equal(engine_workings_shown(tbl), character(0))
})

# The microbiological-testing table: the positive share's note names its
# tested infections in the table's own wording, the tested share's note names
# the type's infections, and the reference's sparse pooled cell reads the
# same positive-share wording as the department's.
test_that("the Partner testing table's notes follow the stored flags", {
  n <- 3L
  t <- fixture_detection_own() |>
    dplyr::mutate(
      q3_ci_upper_ref = c(NA_real_, 85.0, 75.0),
      q3_ci_upper_open_ref = c(TRUE, FALSE, FALSE),
      q1_ci_lower_open_ref = rep(FALSE, n),
      q1_ci_upper_open_ref = rep(FALSE, n),
      q2_ci_lower_open_ref = rep(FALSE, n),
      q2_ci_upper_open_ref = rep(FALSE, n),
      q3_ci_lower_open_ref = rep(FALSE, n)) |>
    cbind(flag_cols(list(sparse_data = c(FALSE, TRUE, FALSE),
                         no_interval = FALSE), n)) |>
    cbind(flag_cols(list(sparse_data = c(FALSE, FALSE, TRUE),
                         no_interval = FALSE), n, prefix = "tested_")) |>
    cbind(flag_cols(list(sparse_data = c(TRUE, FALSE, FALSE),
                         no_interval = FALSE), n, suffix = "_ref"))
  tbl <- render_case("Partner-Report", "all", "benchmark_data",
                     join("infectious_agent_detection_rate_per_inf_type_table",
                          t),
                     "tbl-infectious-agent-detection-rate")
  expect_equal(norm(body_cells(tbl, header_en$rate))[[1]],
               "66.7 (53.6\u201378.2)")
  # The reference's sparse share has whole percents for limits.
  expect_equal(norm(body_cells(tbl, header_en$pooled))[[1]],
               "60.0 (57\u201363)")
  expect_equal(norm(body_cells(tbl, header_en$q3))[[1]], "75.0 (70.0\u2013open)")
  text <- notes_text(tbl)
  expect_match(
    text,
    "The equivalent of fewer than 16 independent tested infections in the denominator; the share is uncertain, as its confidence interval shows.",
    fixed = TRUE)
  expect_match(
    text,
    "The equivalent of fewer than 16 independent infections of this type in the denominator; the share is uncertain, as its confidence interval shows.",
    fixed = TRUE)
  expect_equal(engine_workings_shown(tbl), character(0))
})

# The infectious-agent table over the typed tree, the department's own rows:
# its engine share is over infections with an identified agent, so its
# sparse-data note takes the share form naming them, and a row the engine
# could not draw an interval for stands bare with the no-interval note.
test_that("the Partner infectious-agent table merges the own intervals", {
  t <- fixture_agent_per_infection_typed_own() |>
    dplyr::mutate(
      ci_lower_bsi_own = c(15.0, 28.0, 8.0),
      ci_upper_bsi_own = c(50.0, 55.0, 30.0),
      ci_lower_hap_own = rep(NA_real_, 3L),
      ci_upper_hap_own = rep(NA_real_, 3L),
      ci_lower_nec_own = rep(NA_real_, 3L),
      ci_upper_nec_own = rep(NA_real_, 3L),
      ci_lower_ssi_own = rep(NA_real_, 3L),
      ci_upper_ssi_own = rep(NA_real_, 3L),
      # The engine stores no bounds on a row whose interval it could not
      # estimate; the department's row with the flag stands as it stores it.
      ci_lower_own = c(10.2, NA_real_, 5.1),
      ci_upper_own = c(37.8, NA_real_, 42.9)) |>
    cbind(flag_cols(list(sparse_data = TRUE, no_interval = c(FALSE, TRUE,
                                                              FALSE)), 3L))
  tbl <- render_case("Partner-Report", "all", "benchmark_data",
                     join("infectious_agent_detection_rate_per_agent_table", t),
                     "tbl-agent-per-infection-rate")
  expect_equal(norm(body_cells(tbl, header_en$rate))[[1]],
               "20.0 (10.2\u201337.8)")
  expect_equal(norm(body_cells(tbl, header_en$rate))[[2]], "24.0")
  expect_match(
    notes_text(tbl),
    share_note("infections with an identified infectious agent"), fixed = TRUE)
  expect_match(notes_text(tbl), "cannot be estimated", fixed = TRUE)
  expect_equal(engine_workings_shown(tbl), character(0))
})

# The same table with a reference beside the department: both blocks' stored
# flags choose their notes — the department's sparse share and its few infants
# on the own cells, the reference's sparse rows and degrees of freedom beside
# the pooled figure. The Total takes the rate keys on both sides, a share row
# the share form, and the reference's open Total quartile prints the measure's
# minimum there, 100 agents per 100 confirmed infections (§13.1.4 of the
# engine's API-DESIGN.md).
test_that("the Partner infectious-agent table notes both blocks by their flags", {
  n <- 3L
  t <- tibble::tibble(
    level = c(0L, 1L, 2L),
    rank = c(NA_character_, "Domain", "Species"),
    node_id = c(NA_character_, "ncbitaxon:2", "ncbitaxon:Ecoli"),
    parent_id = c(NA_character_, NA_character_, "ncbitaxon:2"),
    group = c("Total", "Bacteria", "Escherichia coli"),
    n_own = c(250L, 100L, 12L),
    total_own = c(455L, 455L, 11L),
    pooled_own = c(55.0, 40.0, 10.0),
    ci_lower_own = c(48.0, 33.0, 4.0),
    ci_upper_own = c(62.0, 47.0, 20.0),
    n_total_only_own = c(3L, NA_integer_, NA_integer_),
    n_ref = c(3000L, 1200L, 60L),
    pooled_ref = c(60.0, 45.0, 8.0),
    ci_lower_ref = c(55.0, 40.0, 5.0),
    ci_upper_ref = c(65.0, 50.0, 12.0),
    q1_ref = c(120, 30, 5),
    q2_ref = c(140, 42, 7),
    q3_ref = c(160, 52, 9),
    q1_ci_lower_ref = c(95, 22, 2.0),
    q1_ci_upper_ref = c(140, 38, 9.5),
    q2_ci_lower_ref = c(120, 35, 4.0),
    q2_ci_upper_ref = c(160, 49, 11.0),
    q3_ci_lower_ref = c(140, 44, 5.0),
    q3_ci_upper_ref = c(190, 60, 14.0),
    q1_ci_lower_open_ref = c(TRUE, FALSE, FALSE),
    q1_ci_upper_open_ref = rep(FALSE, n),
    q2_ci_lower_open_ref = rep(FALSE, n),
    q2_ci_upper_open_ref = rep(FALSE, n),
    q3_ci_lower_open_ref = rep(FALSE, n),
    q3_ci_upper_open_ref = rep(FALSE, n),
    q1_zero_note_ref = c(FALSE, TRUE, FALSE),
    zero_departments_ref = c(0L, 4L, 0L),
    entering_departments_ref = rep(18L, n),
    quartile_departments_ref = rep(18L, n)) |>
    cbind(flag_cols(list(sparse_data = c(TRUE, TRUE, FALSE),
                         no_interval = FALSE, df_low = FALSE,
                         few_patients = c(FALSE, FALSE, TRUE)),
                    n, suffix = "_own")) |>
    cbind(flag_cols(list(sparse_data = c(TRUE, TRUE, FALSE),
                         no_interval = FALSE,
                         df_low = c(FALSE, FALSE, TRUE),
                         few_patients = FALSE),
                    n, suffix = "_ref"))
  tbl <- render_case("Partner-Report", "all", "benchmark_data",
                     join("infectious_agent_detection_rate_per_agent_table", t),
                     "tbl-agent-per-infection-rate")
  rate_notes <- cell_footnotes(tbl, header_en$rate)
  expect_match(rate_notes[["2"]],
               "infections with an identified infectious agent in the denominator",
               fixed = TRUE)
  expect_match(rate_notes[["3"]], "Fewer than 9 infants", fixed = TRUE)
  # The Total's count cell carries two notes — the sparse-data rate sentence
  # and the uncounted-agents note — and gt records one row per call, both
  # named for the row, so each wording is sought across that row's notes only;
  # the second assertion pins the sentence to the flagged Total row, which
  # fails if the chunk drops the flag's row mask.
  count_notes <- cell_footnotes(tbl, header_en$count)
  expect_true(any(grepl("independent events; the rate is uncertain",
                        count_notes[names(count_notes) == "1"],
                        fixed = TRUE)))
  expect_false(any(grepl("independent events; the rate is uncertain",
                         count_notes[names(count_notes) != "1"],
                         fixed = TRUE)))
  pooled_notes <- cell_footnotes(tbl, header_en$pooled)
  expect_match(pooled_notes[["1"]],
               "independent events; the rate is uncertain", fixed = TRUE)
  expect_match(pooled_notes[["2"]],
               "infections with an identified infectious agent in the denominator",
               fixed = TRUE)
  expect_match(pooled_notes[["3"]], "fewer than 8 degrees of freedom",
               fixed = TRUE)
  expect_match(norm(body_cells(tbl, header_en$q1))[[1]],
               "(100.0\u2013140.0)", fixed = TRUE)
  expect_match(notes_text(tbl), "None recorded in 4 of 18 departments",
               fixed = TRUE)
  expect_equal(engine_workings_shown(tbl), character(0))
})

# The patients-exposed table: each block carries its own mean-days footnote,
# the department's on its count and the reference's on the pooled figure.
test_that("the Partner patients-exposed table notes both sparse means", {
  n <- 4L
  t <- tibble::tibble(
    factor = rep(c("cvc", "pvc"), each = 2),
    measure = rep(c("patients_exposed", "mean_days"), 2),
    n_own = c(120L, 300L, 8L, 20L),
    pooled_own = c(50.0, 2.5, 12.5, 4.0),
    ci_lower_own = c(45, 1.7, 10, NA_real_),
    ci_upper_own = c(55, 3.9, 15, NA_real_),
    n_ref = c(1200L, 3000L, 60L, 90L),
    pooled_ref = c(48.0, 3.2, 11.0, 3.8),
    ci_lower_ref = c(43, 2.6, 6, NA_real_),
    ci_upper_ref = c(53, 4.1, 17, NA_real_),
    q1_ref = c(38, 2.4, 8, 3.1),
    q2_ref = c(48, 3.2, 11, 3.8),
    q3_ref = c(58, 4.0, 14, 4.5),
    q1_ci_lower_ref = c(33, 1.9, 5, 2.5),
    q1_ci_upper_ref = c(43, 3.0, 10, 3.6),
    q2_ci_lower_ref = c(42, 2.6, 9, 3.2),
    q2_ci_upper_ref = c(54, 4.0, 13, 4.5),
    q3_ci_lower_ref = c(52, 3.3, 12, 3.9),
    q3_ci_upper_ref = c(64, 4.9, 17, 5.3),
    q1_ci_lower_open_ref = rep(FALSE, n),
    q1_ci_upper_open_ref = rep(FALSE, n),
    q2_ci_lower_open_ref = rep(FALSE, n),
    q2_ci_upper_open_ref = rep(FALSE, n),
    q3_ci_lower_open_ref = rep(FALSE, n),
    q3_ci_upper_open_ref = rep(FALSE, n)) |>
    cbind(flag_cols(list(sparse_data = c(FALSE, TRUE, FALSE, FALSE),
                         no_interval = c(FALSE, FALSE, TRUE, TRUE),
                         df_low = FALSE, few_patients = FALSE),
                    n, suffix = "_own")) |>
    cbind(flag_cols(list(sparse_data = c(FALSE, TRUE, FALSE, FALSE),
                         no_interval = c(FALSE, FALSE, TRUE, TRUE),
                         df_low = FALSE, few_patients = FALSE),
                    n, suffix = "_ref"))
  tbl <- render_case("Partner-Report", "all", "benchmark_data",
                     join("patients_exposed_table", t),
                     "tbl-patients-exposed")
  sparse <- paste("The equivalent of fewer than 16 independent exposed",
                  "patients; the mean is uncertain, as its confidence",
                  "interval shows.")
  no_interval <- paste("Its uncertainty cannot be estimated from the data, so",
                       "it has no confidence interval.")
  expect_equal(cell_footnotes(tbl, "count_days"), c("1" = sparse))
  expect_equal(cell_footnotes(tbl, "rate_days"), c("2" = no_interval))
  expect_equal(cell_footnotes(tbl, "pooled_days"),
               c("1" = sparse, "2" = no_interval))
  expect_equal(engine_workings_shown(tbl), character(0))
})

# The few-infants note is the engine's own remark on the width of the
# interval, and the flag on the row calls it; interval mode is where it
# stands, beside the merged figure it qualifies.
test_that("the Partner risk-density table notes few infants where the flag stands", {
  t <- fixture_risk_own()
  t$few_patients_own <- c(FALSE, FALSE, FALSE, TRUE, FALSE, FALSE, FALSE)
  tbl <- render_case("Partner-Report", "all", "benchmark_data",
                     join("usage_density_rate_table", t),
                     "tbl-risk-density-rates")
  rate_notes <- cell_footnotes(tbl, header_en$rate)
  expect_match(rate_notes[["4"]], "Fewer than 9 infants", fixed = TRUE)
  expect_equal(engine_workings_shown(tbl), character(0))
})

# A row without an interval carries only the no-interval note. The engine
# forces the sparse-data flag on such a row and can store few contributing
# patients beside it, but neither note reads well beside a figure with no
# interval to qualify: the sparse-data note explains the width of an
# interval that is not printed, and the few-patients note speaks of an
# interval the engine could not estimate.
test_that("the Partner risk-density table gives a no-interval row no sparse or few-infants note", {
  t <- fixture_risk_own()
  # The third row is the no-interval one, and the fixture stores the engine's
  # forced sparse-data flag on it; the test adds the few contributing infants
  # the engine likewise records when fewer than nine departments contribute.
  t$few_patients_own[3] <- TRUE
  tbl <- render_case("Partner-Report", "all", "benchmark_data",
                     join("usage_density_rate_table", t),
                     "tbl-risk-density-rates")
  rate_notes <- cell_footnotes(tbl, header_en$rate)
  expect_match(rate_notes[["3"]], "cannot be estimated", fixed = TRUE)
  expect_false(grepl("Fewer than 9 infants", rate_notes[["3"]], fixed = TRUE))
  # The sparse note hangs on the count cell; only the second row's flag
  # reaches it there, the third row's forced one not.
  count_notes <- cell_footnotes(tbl, header_en$count)
  expect_equal(names(count_notes), "2")
  expect_equal(engine_workings_shown(tbl), character(0))
})

# The density table as a dataset stored before the interval engine held it:
# no flag column stands anywhere, so the raw department-day count chooses the
# department's sparse row — the third row with its 12 patient-days, where the
# engine's flag had called the second — while the reference block, which
# before the engine no raw count of it printed, keeps no note of its own and
# the no-interval, degrees-of-freedom and quartile-zero notes, which no raw
# count can produce, stand nowhere. The stored intervals still merge.
test_that("the Partner risk-density table from before the engine notes the raw counts", {
  # NEOIPC-PERMANENT(dataset-format): this test pins the pre-engine dataset's
  # rendering; see the marker at the head of reports/common/interval-flags.R.
  t <- old_shape(fixture_risk_own())
  # Row 1 stands below the threshold on its raw days; its own interval prints,
  # so the long-form note's clause points at a printed interval.
  t$days_own[1] <- 12
  tbl <- render_case("Partner-Report", "all", "benchmark_data",
                     join("usage_density_rate_table", t),
                     "tbl-risk-density-rates")
  expect_equal(norm(body_cells(tbl, header_en$rate))[[1]], "1.5 (0.9\u20132.3)")
  expect_equal(norm(body_cells(tbl, header_en$pooled))[[1]],
               "2.5 (1.2\u20133.4)")
  count_notes <- cell_footnotes(tbl, header_en$count)
  expect_equal(names(count_notes), "1")
  expect_equal(count_notes[[1]], rate_note)
  text <- notes_text(tbl)
  expect_false(grepl("cannot be estimated", text, fixed = TRUE))
  expect_false(grepl("degrees of freedom", text, fixed = TRUE))
  expect_false(grepl("None recorded", text, fixed = TRUE))
  expect_equal(engine_workings_shown(tbl), character(0))
})

# The exposed-patients table from the same pre-engine shape: the raw exposed-
# patient count below the threshold calls the department's one note — the
# percutaneous-catheter row with its 8 patients, which the engine's flags had
# kept clean — in the share form naming patients, with the clause on its
# printed interval; the mean rows, whose flags the engine alone carries, print
# no note at all.
test_that("the Partner patients-exposed table from before the engine notes the raw counts", {
  # NEOIPC-PERMANENT(dataset-format): this test pins the pre-engine dataset's
  # rendering; see the marker at the head of reports/common/interval-flags.R.
  n <- 4L
  t <- old_shape(tibble::tibble(
    factor = rep(c("cvc", "pvc"), each = 2),
    measure = rep(c("patients_exposed", "mean_days"), 2),
    n_own = c(120L, 300L, 8L, 20L),
    pooled_own = c(50.0, 2.5, 12.5, 4.0),
    ci_lower_own = c(45, NA_real_, 10, NA_real_),
    ci_upper_own = c(55, NA_real_, 15, NA_real_),
    n_ref = c(1200L, 3000L, 60L, 90L),
    pooled_ref = c(48.0, 3.2, 11.0, 3.8),
    ci_lower_ref = c(43, NA_real_, 6, NA_real_),
    ci_upper_ref = c(53, NA_real_, 17, NA_real_),
    q1_ref = c(38, 2.4, 8, 3.1),
    q2_ref = c(48, 3.2, 11, 3.8),
    q3_ref = c(58, 4.0, 14, 4.5),
    q1_ci_lower_ref = c(33, 1.9, 5, 2.5),
    q1_ci_upper_ref = c(43, 3.0, 10, 3.6),
    q2_ci_lower_ref = c(42, 2.6, 9, 3.2),
    q2_ci_upper_ref = c(54, 4.0, 13, 4.5),
    q3_ci_lower_ref = c(52, 3.3, 12, 3.9),
    q3_ci_upper_ref = c(64, 4.9, 17, 5.3),
    q1_ci_lower_open_ref = rep(FALSE, n),
    q1_ci_upper_open_ref = rep(FALSE, n),
    q2_ci_lower_open_ref = rep(FALSE, n),
    q2_ci_upper_open_ref = rep(FALSE, n),
    q3_ci_lower_open_ref = rep(FALSE, n),
    q3_ci_upper_open_ref = rep(FALSE, n)))
  tbl <- render_case("Partner-Report", "all", "benchmark_data",
                     join("patients_exposed_table", t),
                     "tbl-patients-exposed")
  # The patients-exposed table labels its columns rather than renaming them,
  # so the footnote record names the column by its variable.
  count_notes <- cell_footnotes(tbl, "count_exp")
  expect_equal(names(count_notes), "2")
  expect_equal(
    count_notes[[1]],
    "The equivalent of fewer than 16 independent patients in the denominator; the share is uncertain, as its confidence interval shows.")
  text <- notes_text(tbl)
  expect_false(grepl("the mean is uncertain", text, fixed = TRUE))
  expect_false(grepl("cannot be estimated", text, fixed = TRUE))
  expect_equal(engine_workings_shown(tbl), character(0))
})

# The exposed-patients table's reference block too, as captured from
# neoipcr's own builder: with the setting printing no interval at all, every
# flagged sparse reference figure still carries the patients note in its
# short `_no_ci` form on the pooled cell.
test_that("the Partner patients-exposed table notes the reference's sparse shares short when no interval prints", {
  tbl <- render_case("Partner-Report", "none", "benchmark_data",
                     join("patients_exposed_table",
                          fixture_patients_exposed_benchmark_with_reference()),
                     "tbl-patients-exposed")
  pooled_notes <- cell_footnotes(tbl, "pooled_exp")
  expect_match(pooled_notes[["1"]],
    "The equivalent of fewer than 16 independent patients in the denominator; the share is uncertain.")
  text <- notes_text(tbl)
  # The abbreviation footnote spells out "CI, confidence interval", so the
  # short form is shown by the note carrying no clause on an interval it
  # suppressed, not by the phrase "confidence interval" being absent.
  expect_no_match(text, "the share is uncertain, as its confidence interval",
                  fixed = TRUE)
  expect_equal(engine_workings_shown(tbl), character(0))
})
