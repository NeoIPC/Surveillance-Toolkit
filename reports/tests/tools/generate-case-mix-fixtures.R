#!/usr/bin/env Rscript
# generate-case-mix-fixtures.R
#
# Regenerates the case-mix figure fixtures the reports' case-mix figure tests
# render: a department dataset, a reference dataset whose stored curve is
# trimmed at both ends because single departments own its tails, a
# single-department reference dataset for which the engine stores no curve at
# all, each of these references joined to the department dataset through
# get_benchmark_data(), and the reference dataset of the gestational-age range
# of 24 to 27 weeks. The datasets go through the public pipeline —
# calculate_department_data(), calculate_reference_data(), get_benchmark_data() —
# over synthetic imports assembled with the package's test fixture builders, so
# the fixtures carry exactly what a render reads, the join's dataset column and
# the benchmark's dataset_names slot among them; nothing mirrors the join by
# hand. What is saved is the pipeline's return untouched, the render's whole
# input with its classes, and the timestamp in its metadata's calculated field
# moves the stored bytes at every regeneration. One reference dataset carries
# both the birth-weight and the gestational-age figures, which is how the
# pipeline stores them.
#
# Run from anywhere; it locates this report tree relative to itself:
#   NEOIPC_SRC=<neoipcr checkout> Rscript --vanilla \
#     reports/tests/tools/generate-case-mix-fixtures.R
#
# It needs a checkout of neoipcr sitting exactly at the commit named in
# reports/tests/fixtures/neoipcr-commit, with a clean tree, which the generator
# requires. There is no default for NEOIPC_SRC: it
# would name a path that does not exist outside one machine. The reports'
# figure tests themselves read the committed fixtures and install no neoipcr.
# This generator reads neoipcr only to run its calculations, never to change
# it.
#
# Author: NeoIPC

this_file <- normalizePath(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1]))
tool_dir <- dirname(this_file)
test_dir <- dirname(tool_dir)
reports_dir <- dirname(test_dir)

neoipcr_src <- Sys.getenv("NEOIPC_SRC")
if (nzchar(neoipcr_src)) {
  # One canonical path: the guard below and the setwd() beside the load
  # would otherwise resolve a relative NEOIPC_SRC twice, once from the
  # starting directory and once from inside the checkout.
  neoipcr_src <- normalizePath(neoipcr_src, mustWork = FALSE)
}
if (!nzchar(neoipcr_src) || !dir.exists(file.path(neoipcr_src, "R"))) {
  rlang::abort(paste0("set NEOIPC_SRC to a neoipcr checkout with an R/ ",
                     "directory, checked out at the commit named in ",
                     "reports/tests/fixtures/neoipcr-commit."))
}

source(file.path(tool_dir, "fixture-commit-check.R"))
require_fixture_commit(neoipcr_src,
                       file.path(test_dir, "fixtures", "neoipcr-commit"),
                       "reports/tests/fixtures")

# The working directory stays inside the checkout until the process ends, as
# pkgload resolves the package's paths against it. The load carries the
# package's test helpers, which is where the fixture builders used below
# live.
cat("Loading neoipcr from", neoipcr_src, "\n")
setwd(neoipcr_src)
suppressMessages(pkgload::load_all(neoipcr_src, quiet = TRUE))

# One synthetic import: patient i carries birth weight bw[i] and completed
# gestational days ga[i], enrols once in department dept[i], and shares the
# enrolment dates that hold all imports in one surveillance period, so the
# benchmark joins their figures. Departments are given explicitly because a
# failing figure tail is a tail of few departments, and which departments the
# records span decides what the reference stores.
make_fig_ds <- function(bw, dept, ga) {
  n <- length(dept)
  n_dep <- max(dept)
  md <- read_test_metadata(
    dataset_options = dhis2_dataset_options(
      include_department = "full", include_country = "full",
      include_patient = "full", include_enrollment = "full", include_event = "full"))
  md$departments      <- make_test_metadata_departments(n_dep)
  md$hospitals        <- make_test_metadata_hospitals(n)
  md$countries        <- make_test_metadata_countries(n)
  md$worldBankClasses <- make_test_metadata_wb_classes(n)
  md$eventTypes       <- make_test_metadata_event_types()
  # Both gestational-age columns are always passed: an all-missing vector has
  # to stay missing, since dropping the override lets the builder's default
  # fill every patient with 210 days. The text carries the completed week the
  # days stand in, as in neoipcr's own figure fixtures; the figures read the
  # days wherever they stand and never consult the text.
  ds <- make_test_ds(
    metadata = md,
    patients = make_test_patients(
      n, department_key = dept, birth_weight = bw,
      total_gestation_days = ga,
      gest_age = ifelse(is.na(ga), NA_character_,
                        paste0(as.integer(ga) %/% 7L, "+0"))),
    enrollments = make_test_enrollments(n,
      patient_keys = seq_len(n), department_key = dept,
      enrolledAt = rep(as.Date("2024-01-01"), n)))
  # The calculations refuse an import whose events table lacks the
  # enrollment-and-event department pair this version writes, so the import
  # carries admission and surveillance-end events like a current one, joined
  # in the patients' own departments; the case-mix figures read none of them.
  ds$events <- make_test_events(
    n = 2L * n,
    enrollment_keys = rep(seq_len(n), each = 2L),
    patient_keys = rep(seq_len(n), each = 2L),
    event_type_keys = rep(c("adm", "end"), n),
    enrollment_department_key = rep(dept, each = 2L),
    event_department_key = rep(dept, each = 2L),
    include_department = "full")
  adm_keys <- ds$events$event_key[ds$events$event_type_key == "adm"]
  ds$admissionData <- make_test_admission_data(adm_keys)
  end_keys <- ds$events$event_key[ds$events$event_type_key == "end"]
  ds$surveillanceEndData <- make_test_surveillance_end_data(end_keys)
  ds$substanceDays <- make_test_substance_days(integer(0))
  ds
}

# The department's own cohort: 26 records of each variable and two patients
# lacking both, one department. Its figures keep the counts per bin, which the
# reports' bars draw.
own_bw <- c(1200, 1450, 1650, 1800, 1950, 2100, 2200, 2250, 2300,
            2350, 2400, 2450, 2500, 2550, 2600, 2650, 2700, 2750,
            2800, 2850, 2900, 3000, 3100, 3250, 3400, 3600,
            NA_real_, NA_real_)
own_ga <- c(161, 168, 175, 182, 189, 196, 203, 210, 217,
            224, 228, 231, 234, 238, 242, 245, 249, 252,
            255, 259, 262, 266, 270, 273, 277, 280,
            NA_real_, NA_real_)

# The trimmed reference: five departments, 31 birth weights and 27
# gestational ages over them. The lowest birth weights and the two highest
# stand in department 1 and department 5 alone, as the lowest and highest
# gestational ages do, so each tail past those points fails the department
# test and the stored curve keeps only the middle — trimmed at both ends,
# well inside the scale.
ref_trim_dept <- c(rep(1L, 7L), rep(2L, 6L), rep(3L, 6L), rep(4L, 6L),
                   rep(5L, 6L))
ref_trim_bw <- c(900, 1100, 2200, 2350, 2500, 2650, 2800,
                 2400, 2500, 2600, 2700, 2800, 2900,
                 2300, 2450, 2550, 2700, 2900, 3100,
                 2350, 2500, 2650, 2800, 2950, 3050,
                 2450, 2600, 2750, 3000, 4200, 4500)
ref_trim_ga <- c(133, 140, 231, 238, 245, 252, NA,
                 235, 242, 249, 256, 263, NA,
                 240, 247, 254, 261, 268, NA,
                 233, 244, 251, 258, 265, NA,
                 237, 246, 255, 264, 301, 315)

# The curve-less reference: one department's 20 birth weights and 18
# gestational ages. No tail spans three departments at any edge, so no trim
# point exists, the density piece stores no rows, and the marks and the scale
# stand.
ref_empty_dept <- rep(1L, 20L)
ref_empty_bw <- seq(2300L, 3250L, by = 50L)
ref_empty_ga <- c(seq(203L, 322L, by = 7L), NA_real_, NA_real_)

# The import of the gestational-age range: in each of 5 departments the same
# infants, 2, 3, 4, and 5 of them in weeks 24 to 27 and one in each of weeks 28
# to 31 and 33. Within the range every tail spans all departments. The range's
# figure shows week 27, at its own bound, and leaves out week 24, which the
# overall report over the same infants leaves out as its lowest.
range_weeks <- c(rep(24:27, times = 2:5), 28:31, 33L)
range_dept <- rep(1:5, each = length(range_weeks))
range_ga <- rep(7 * range_weeks + 2, times = 5L)
range_bw <- 5 * range_ga - 100

cat("Calculating the department dataset\n")
own_ds <- calculate_department_data(
  make_fig_ds(own_bw, rep(1L, length(own_bw)), own_ga), use_cache = FALSE)
cat("Calculating the trimmed reference dataset\n")
ref_trimmed_ds <- calculate_reference_data(
  make_fig_ds(ref_trim_bw, ref_trim_dept, ref_trim_ga), use_cache = FALSE)
cat("Calculating the curve-less reference dataset\n")
ref_empty_ds <- calculate_reference_data(
  make_fig_ds(ref_empty_bw, ref_empty_dept, ref_empty_ga), use_cache = FALSE)
cat("Calculating the reference dataset of a gestational-age range\n")
ref_range_ds <- calculate_reference_data(
  make_fig_ds(range_bw, range_dept, range_ga),
  edition = "24\u201327 weeks", use_cache = FALSE)
cat("Joining the benchmarks\n")
bnch_trimmed <- get_benchmark_data(own = own_ds, ref = ref_trimmed_ds)
bnch_empty <- get_benchmark_data(own = own_ds, ref = ref_empty_ds)

report_figure <- function(name, piece) {
  x_col <- if ("birth_weight" %in% names(piece$density)) "birth_weight" else
    "gestational_age"
  n_row <- nrow(piece$density)
  span <- if (n_row > 1L) {
    paste0("[", min(piece$density[[x_col]]), ", ", max(piece$density[[x_col]]), "]")
  } else {
    "(none)"
  }
  cat(sprintf(
    "%-28s density rows %3d span %s scale [%s, %s] n=%s\n",
    name, n_row, span, min(piece$scale$min), max(piece$scale$max),
    max(piece$location_parameters$n)))
}

ref_bw <- ref_trimmed_ds$birth_weight_figure
ref_ga <- ref_trimmed_ds$gestational_age_figure
empty_bw <- ref_empty_ds$birth_weight_figure
empty_ga <- ref_empty_ds$gestational_age_figure
report_figure("reference.trimmed.birth_weight", ref_bw)
report_figure("reference.trimmed.gestational_age", ref_ga)
report_figure("reference.empty.birth_weight", empty_bw)
report_figure("reference.empty.gestational_age", empty_ga)
report_figure("benchmark.ref_trimmed.birth_weight", bnch_trimmed$birth_weight_figure)
report_figure("benchmark.ref_trimmed.gestational_age", bnch_trimmed$gestational_age_figure)

# Confirm the fixtures carry the states the tests render before writing, so an
# engine change that moves them fails here rather than as a green test over
# dead fixtures. The row counts use NROW: nrow() of a piece the engine stopped
# storing is NULL, the comparison over it is length zero, and c() drops such a
# named element silently, which would take the check away exactly when it is
# needed.
carried_states <- c(
  "the department's birth-weight figure keeps its frequency table" =
    !is.null(own_ds$birth_weight_figure$frequency),
  "the department's birth-weight figure keeps a density curve" =
    NROW(own_ds$birth_weight_figure$density) > 1L,
  "the department's gestational-age figure keeps its frequency table" =
    !is.null(own_ds$gestational_age_figure$frequency),
  "the department's gestational-age figure keeps a density curve" =
    NROW(own_ds$gestational_age_figure$density) > 1L,
  "the trimmed reference's birth-weight figure stores the counts of its curve's span alone" =
    NROW(ref_bw$frequency) > 0L &&
      sum(ref_bw$frequency$n) < ref_bw$location_parameters$n &&
      min(ref_bw$frequency$birth_weight_cat) > min(ref_bw$density$birth_weight) &&
      max(ref_bw$frequency$birth_weight_cat) < max(ref_bw$density$birth_weight),
  "the trimmed reference's birth-weight figure keeps a density curve" =
    NROW(ref_bw$density) > 1L,
  "the trimmed reference's birth-weight curve keeps its columns" =
    all(c("birth_weight", "density") %in% names(ref_bw$density)),
  "the trimmed birth-weight curve's lowest point stands above its scale's start" =
    min(ref_bw$density$birth_weight) > min(ref_bw$scale$min),
  "the trimmed birth-weight curve's highest point stands below its scale's end" =
    max(ref_bw$density$birth_weight) < max(ref_bw$scale$max),
  "the trimmed reference's gestational-age figure stores the counts of its curve's span alone" =
    NROW(ref_ga$frequency) > 0L &&
      sum(ref_ga$frequency$n) < ref_ga$location_parameters$n &&
      min(ref_ga$frequency$gestational_age_cat) > min(ref_ga$density$gestational_age) &&
      max(ref_ga$frequency$gestational_age_cat) < max(ref_ga$density$gestational_age),
  "the trimmed reference's gestational-age figure keeps a density curve" =
    NROW(ref_ga$density) > 1L,
  "the trimmed reference's gestational-age curve keeps its columns" =
    all(c("gestational_age", "density") %in% names(ref_ga$density)),
  "the trimmed gestational-age curve's lowest point stands above its scale's start" =
    min(ref_ga$density$gestational_age) > min(ref_ga$scale$min),
  "the trimmed gestational-age curve's highest point stands below its scale's end" =
    max(ref_ga$density$gestational_age) < max(ref_ga$scale$max),
  "the curve-less reference's birth-weight figure stores no curve and no counts" =
    NROW(empty_bw$density) == 0L && identical(nrow(empty_bw$frequency), 0L),
  "the curve-less reference's birth-weight density piece keeps its columns" =
    all(c("birth_weight", "density") %in% names(empty_bw$density)),
  "the curve-less reference's gestational-age figure stores no curve and no counts" =
    NROW(empty_ga$density) == 0L && identical(nrow(empty_ga$frequency), 0L),
  "the curve-less reference's gestational-age density piece keeps its columns" =
    all(c("gestational_age", "density") %in% names(empty_ga$density)),
  "the range's gestational-age figure stores the counts of weeks 25 to 27, its highest among them" =
    identical(as.numeric(
      ref_range_ds$gestational_age_figure$frequency$gestational_age_cat),
      7 * 25:27 + 3.5))
lost_states <- names(carried_states)[!carried_states]
if (length(lost_states) > 0L) {
  rlang::abort(c("the calculated fixtures lost a state the tests render:",
                 lost_states))
}
# The join's own shape, which the figure tests read by name: both datasets
# named, each piece carrying the dataset column, the reference contributing its
# rows of counts per bin where it stores any, and the department's marks first.
for (case in list(list(bnch = bnch_trimmed, counts = c("own", "ref")),
                  list(bnch = bnch_empty, counts = "own"))) {
  bnch <- case$bnch
  join_shapes <- c(
    "both datasets are named" =
      identical(bnch$dataset_names, c("own", "ref")),
    "the birth-weight density names its dataset on its first row" =
      identical(as.character(bnch$birth_weight_figure$density$dataset[1]), "own"),
    "the birth-weight marks carry the department's row, then the reference's" =
      identical(as.character(bnch$birth_weight_figure$location_parameters$dataset),
                c("own", "ref")),
    "the birth-weight frequency holds the rows of the datasets that store counts" =
      identical(as.character(unique(bnch$birth_weight_figure$frequency$dataset)),
                case$counts),
    "the gestational-age scale carries the dataset column" =
      "dataset" %in% names(bnch$gestational_age_figure$scale))
  lost_shapes <- names(join_shapes)[!join_shapes]
  if (length(lost_shapes) > 0L) {
    rlang::abort(c("the benchmark join lost a shape the figure tests read:",
                   lost_shapes))
  }
}

fixtures <- list(
  reference = list(
    trimmed = ref_trimmed_ds,
    empty_curve = ref_empty_ds,
    range = ref_range_ds),
  benchmark = list(
    ref_trimmed = bnch_trimmed,
    ref_empty_curve = bnch_empty))

out_path <- file.path(test_dir, "fixtures", "case-mix-figures.rds")
saveRDS(fixtures, out_path, version = 2L)
cat("Wrote", out_path, "\n")
