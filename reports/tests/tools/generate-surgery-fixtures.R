#!/usr/bin/env Rscript
# generate-surgery-fixtures.R
#
# Regenerates the surgery fixture the reports' surgery table chunks render
# against: a department dataset whose surgical procedures fill only some of the
# procedure groups, a reference dataset whose surgery table shows quartiles on
# some procedure-group rows and no quartiles on others, a reference dataset
# whose surgery table shows no quartiles on any row, and the benchmark joins of
# the department dataset with and without a reference. The datasets go through
# the public pipeline — calculate_department_data(), calculate_reference_data(),
# get_benchmark_data() — over synthetic imports assembled with the package's
# test fixture builders, so the fixture carries exactly what a render reads, the
# join's dataset column and the benchmark's dataset_names slot among them;
# nothing mirrors the join by hand. What is saved is the pipeline's return
# untouched, the render's whole input with its classes, and the timestamp in its
# metadata's calculated field moves the stored bytes at every regeneration.
#
# The scenarios, by the name each object is saved under:
#   1. department.operations_in_some_groups — one department of six infants,
#      three operations on two of them: neurosurgery and
#      inguinal_umbilical_hernia_repair hold procedures, every other
#      procedure-group row holds none.
#   2. reference.mixed_quartiles — six departments of six infants, each three
#      times, hernia repairs in four of the six and neurosurgery in three, one
#      department's first operated patient carrying a second hernia procedure so
#      the two measures' counts differ on the overall and the hernia row: the
#      overall and the hernia row show their share quartiles, each with the
#      first quartile's lower and the third quartile's upper limit open, while
#      every other row, the neurosurgery row among them, shows no quartiles; no
#      row carries operations quartiles, no department operating on five infants
#      in a group.
#   3. reference.no_quartiles — five departments, too few of them entering the
#      quartiles: every row of the surgery table shows no quartiles.
#   4. benchmark.with_reference — the department dataset joined to the mixed
#      reference, both sides suffixed and the reference contributing no quartiles
#      for the rows that show none.
#   5. benchmark.without_reference — the department dataset benchmarked alone,
#      its table carrying no reference side at all.
#   6. benchmark.with_share_outliers — the reference dataset of six departments
#      of twelve infants, each three times, every infant operated on and the
#      procedures filling
#      the five procedure groups the department also touches (hernia, abdominal
#      wall, head-neck, cardiac and skin groups) with per-department shares
#      their group rows' quartiles show, benchmarked against two departments of
#      eight infants whose procedures fill the hernia and wall groups and, in
#      one of them, one head-neck procedure. Its own share lies above the third quartile of
#      the hernia and wall groups, stands below the first in the head-neck
#      group, and is zero in the cardiac and skin groups: the share outlier
#      notes each name two and
#      three groups, so the two-name and three-name joins render from pipeline
#      data. No group row reaches five departments operating on five infants in
#      it, so no group shows operations quartiles and the operations notes stay
#      empty.
#   7. benchmark.with_operations_outliers — the reference dataset of six
#      departments of eighteen infants, each three times, seventeen of the
#      infants operated on and each group's procedures leaving five operated
#      infants per group: the overall row and four groups show their operations
#      quartiles, the hernia and
#      cardiac rows three distinct points — 2.4, 3.0 and 3.6 — and the wall and
#      head-neck rows uniform 3.0. Its benchmark partner, the department dataset
#      of two departments of eight infants, operates one infant per department on
#      eight procedures of the hernia group — eight per patient operated on —
#      and two on eight of the wall group — four — both above the third
#      quartile, and one infant on one procedure of the head-neck and of the
#      cardiac group each, one procedure per operated infant, below the first:
#      both operations outlier notes render, each naming two groups.
#   8. reference.operations_quartiles — the reference dataset of scenario 7,
#      saved on its own so a render reads the reference edition, not a joined
#      benchmark: its overall row and four groups show their operations
#      quartiles, the same rows showing their share quartiles, so the surgery
#      table's contributors' statement names both measures in one note. This is
#      the scenario the contributors' two-clause render reads; nothing about it is
#      shaped by hand, it is scenario 7's reference dataset as the pipeline
#      returns it.
#   9. reference.differing_measure_counts — a reference dataset of nineteen
#      departments of twenty infants, department d operating on d of them, from
#      the fifth on with d - 4 procedures more than infants. No department
#      stands three times here, so all nineteen shares differ, and all fifteen
#      ratios of operations: a quartile lies between two departments and each
#      of its limits is one's, which three equal ones would hide. The overall row
#      shows both measures' quartiles, but its two entering-department counts
#      differ, 19 departments clearing the share's five-patient minimum while
#      15 clear the operations' five operated. The contributors' note then
#      words the operations clause over a count the share clause does not
#      share, so a wiring that read the share's count for the operations clause
#      prints 19 where the engine gives 15.
#  10. reference.joined_groups — six departments of six infants, three of them
#      operated on in each. All six repair hernias and three do neurosurgery,
#      while one alone does cardiac surgery and two others operate on head and
#      neck: the reference gives these two groups together, in the row
#      "joined", and no row of their own.
#  11. benchmark.with_joined_groups — two departments of eight infants, with
#      hernia repairs, neurosurgery, and one cardiac procedure, against scenario
#      10: a group that the reference has joined holds the department's figures
#      alone, 0 in the one that the department does not do, and the row "joined"
#      the reference's alone.
#  12. reference.few_operate — six departments of six infants, of which two
#      operate: the reference withholds its table of operations and the three
#      totals of the overview.
#  13. benchmark.with_few_operate — the department dataset of scenario 1 against
#      scenario 12.
#
# Run from anywhere; it locates this report tree relative to itself:
#   NEOIPC_SRC=<neoipcr checkout> Rscript --vanilla \
#     reports/tests/tools/generate-surgery-fixtures.R
#
# It needs a checkout of neoipcr sitting exactly at the commit named in
# reports/tests/fixtures/neoipcr-commit, with a clean tree, which the generator
# requires. There is no default for NEOIPC_SRC: it would name a path
# that does not exist outside one machine. The fixture is pure data: a test
# reading it installs no neoipcr. This generator reads neoipcr only to run its
# calculations, never to change it.
#
# Author: NeoIPC

this_file <- normalizePath(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1]))
tool_dir <- dirname(this_file)
test_dir <- dirname(tool_dir)

neoipcr_src <- Sys.getenv("NEOIPC_SRC")
if (!nzchar(neoipcr_src) || !dir.exists(file.path(neoipcr_src, "R"))) {
  rlang::abort(paste0("set NEOIPC_SRC to a neoipcr checkout with an R/ ",
                     "directory, checked out at the commit named in ",
                     "reports/tests/fixtures/neoipcr-commit."),
               class = "reports_fixture_commit")
}

source(file.path(tool_dir, "fixture-commit-check.R"))
require_fixture_commit(neoipcr_src,
                       file.path(test_dir, "fixtures", "neoipcr-commit"),
                       "reports/tests/fixtures")

# pkgload::load_all(helpers = TRUE) has segfaulted under some R builds, so load
# the package silently and source the fixture builders by hand. The working
# directory stays inside the checkout until the process ends, as pkgload
# resolves the package's paths against it.
cat("Loading neoipcr from", neoipcr_src, "\n")
setwd(neoipcr_src)
suppressMessages(pkgload::load_all(neoipcr_src, quiet = TRUE))
source(file.path(neoipcr_src, "tests", "testthat", "helper-fixtures.R"))

# One synthetic import over `n_depts` departments: department d holds
# dept_pats[d] patients, one stay each; the first dept_operated[d] of them
# carry the department's dept_ops[d] surgical procedures in all, one to each
# operated infant and every surplus procedure to the first of them, so the
# first dept_operated[d] patients of department d are the ones operated on.
# op_codes cycles through the main codes of the forms over the procedures in
# order, which is how one import places procedures in several classifier
# groups. Every stay shares the enrolment and event dates that hold all
# imports of this fixture in one surveillance period; the benchmark joins
# their tables because every dataset from one engine commit carries the same
# rate-definition stamp, the one thing the join checks.
make_surgery_import <- function(dept_pats, dept_operated, dept_ops,
                                op_codes = "PAM.MK.AA") {
  if (!all(dept_pats >= 1L)) {
    rlang::abort("every department of a surgery import holds at least one patient.",
                 class = "reports_fixture_generation")
  }
  if (!all(dept_operated <= dept_pats)) {
    rlang::abort("a department cannot operate on more patients than it holds.",
                 class = "reports_fixture_generation")
  }
  if (!all(dept_ops >= dept_operated)) {
    rlang::abort("every patient operated on carries at least one procedure.",
                 class = "reports_fixture_generation")
  }
  if (!all(ifelse(dept_ops > 0, dept_operated >= 1, TRUE))) {
    rlang::abort("a department with procedures operates on at least one patient.",
                 class = "reports_fixture_generation")
  }
  n_depts <- length(dept_pats)
  patient_key <- unlist(lapply(seq_len(n_depts), function(d)
    seq(sum(dept_pats[seq_len(d - 1L)]) + 1L, sum(dept_pats[seq_len(d)]))))
  dept_of_patient <- rep(seq_len(n_depts), times = dept_pats)

  # One admission and one surveillance-end form per stay; the procedures
  # follow, the first operated patient of a department carrying the surplus.
  event_type_keys <- character(0)
  enrollment_keys <- integer(0)
  patient_keys <- integer(0)
  dept_of_event <- integer(0)
  pro_positions <- integer(0)
  event_key <- 0L
  for (d in seq_len(n_depts)) {
    pats <- patient_key[dept_of_patient == d]
    for (p in pats) {
      event_key <- event_key + 1L
      event_type_keys <- c(event_type_keys, "adm")
      enrollment_keys <- c(enrollment_keys, p)
      patient_keys <- c(patient_keys, p)
      dept_of_event <- c(dept_of_event, d)
      event_key <- event_key + 1L
      event_type_keys <- c(event_type_keys, "end")
      enrollment_keys <- c(enrollment_keys, p)
      patient_keys <- c(patient_keys, p)
      dept_of_event <- c(dept_of_event, d)
    }
    if (dept_ops[d] > 0) {
      ops <- dept_ops[d] - (dept_operated[d] - 1L)
      operated_patients <- pats[seq_len(dept_operated[d])]
      for (j in seq_along(operated_patients)) {
        n_here <- if (j == 1) ops else 1L
        for (k in seq_len(n_here)) {
          event_key <- event_key + 1L
          event_type_keys <- c(event_type_keys, "pro")
          enrollment_keys <- c(enrollment_keys, operated_patients[j])
          patient_keys <- c(patient_keys, operated_patients[j])
          dept_of_event <- c(dept_of_event, d)
          pro_positions <- c(pro_positions, event_key)
        }
      }
    }
  }

  md <- read_test_metadata(
    dataset_options = dhis2_dataset_options(
      include_department = "full", include_country = "full"))
  md$departments      <- make_test_metadata_departments(n_depts)
  md$hospitals        <- make_test_metadata_hospitals(n_depts)
  md$countries        <- make_test_metadata_countries(n_depts)
  md$worldBankClasses <- make_test_metadata_wb_classes(n_depts)
  md$eventTypes       <- make_test_metadata_event_types()
  md$dataset_options  <- dhis2_dataset_options(
    include_department = "full",
    include_country    = "full",
    include_patient    = "full",
    include_enrollment = "full",
    include_event      = "full")

  make_test_ds(
    metadata = md,
    patients = make_test_patients(
      length(patient_key), department_key = dept_of_patient,
      birth_weight = rep(1200L, length(patient_key)),
      gest_age = rep("30+0", length(patient_key)),
      total_gestation_days = rep(210L, length(patient_key))),
    enrollments = make_test_enrollments(
      length(patient_key), patient_keys = patient_key,
      department_key = dept_of_patient,
      enrolledAt = rep(as.Date("2024-01-01"), length(patient_key))),
    events = make_test_events(
      n = length(event_type_keys),
      enrollment_keys = enrollment_keys, patient_keys = patient_keys,
      event_type_keys = event_type_keys,
      occurredAt = rep(as.Date("2024-01-10"), length(event_type_keys)),
      department_key = dept_of_event),
    admissionData = make_test_admission_data(
      which(event_type_keys == "adm")),
    surveillanceEndData = make_test_surveillance_end_data(
      which(event_type_keys == "end"),
      patient_days = rep(100L, sum(event_type_keys == "end"))),
    surgeryData = make_test_surgery_data(
      pro_positions,
      main_procedure_code = rep_len(op_codes, length(pro_positions))))
}

cat("Calculating the department dataset\n")
own_ds <- calculate_department_data(
  make_surgery_import(6L, 2L, 3L, op_codes = c("MAA.FA.AA", "PAM.MK.AA")),
  use_cache = FALSE)
cat("Calculating the mixed reference dataset\n")
ref_mixed_ds <- calculate_reference_data(
  repeat_departments(make_surgery_import(
    dept_pats = rep(6L, 6L),
    dept_operated = c(3L, 3L, 1L, 1L, 1L, 3L),
    # Department 1's first operated patient carries a second procedure, so
    # the two measures' counts differ on the overall and the hernia row; the
    # neurosurgery row holds one procedure for each patient operated on and
    # stands equal.
    dept_ops = c(4L, 3L, 1L, 1L, 1L, 3L),
    op_codes = c(rep("PAM.MK.AA", 8L), rep("MAA.FA.AA", 2L),
                 "PAM.MK.AA", "PAM.MK.AA", "MAA.FA.AA")), 3L),
  use_cache = FALSE)
cat("Calculating the quartile-less reference dataset\n")
ref_none_ds <- calculate_reference_data(
  make_surgery_import(
    dept_pats = c(4L, 6L, 6L, 6L, 6L),
    dept_operated = c(3L, 4L, 5L, 5L, 6L),
    dept_ops = c(5L, 6L, 7L, 5L, 6L)),
  use_cache = FALSE)
cat("Joining the benchmarks\n")
bnch_with <- get_benchmark_data(own = own_ds, ref = ref_mixed_ds)
bnch_without <- get_benchmark_data(own = own_ds)

# The outlier scenarios, as imports only the fixture builders assemble. The procedure codes stand for the groups they classify into:
# hernia PAM.MK.AA, abdominal wall PAL.MK.AA, head-neck KAA.AD.AA, cardiac
# HBB.JD.AA and skin LAB.LL.AA (R/calc-procedure-categories.R of the required
# engine commit). The first patient of a department carries the department's
# surplus procedures (see make_surgery_import), so a department's procedure
# counts per group follow from where the codes sit in its import: the outlier
# scenarios put a patient's whole group block in the code vector first.
cat("Calculating the share-outlier datasets\n")
# The two department shapes alternate so every group's per-department share
# differs across departments but the skin group's, which stands uniform at two
# of twelve; a uniform group still shows its quartiles here, its pooled share
# of 16.7 clearing the display test.
dept_share_a <- c(rep("PAM.MK.AA", 3L), rep("PAL.MK.AA", 3L),
                  rep("KAA.AD.AA", 2L), rep("HBB.JD.AA", 2L),
                  rep("LAB.LL.AA", 2L))
dept_share_b <- c(rep("PAM.MK.AA", 2L), rep("PAL.MK.AA", 2L),
                  rep("KAA.AD.AA", 3L), rep("HBB.JD.AA", 3L),
                  rep("LAB.LL.AA", 2L))
ref_share_ds <- calculate_reference_data(
  repeat_departments(make_surgery_import(
    dept_pats = rep(12L, 6L),
    dept_operated = rep(12L, 6L),
    dept_ops = rep(12L, 6L),
    op_codes = unlist(rep(list(c(dept_share_a, dept_share_b)), 3L))), 3L),
  use_cache = FALSE)
own_share_ds <- calculate_department_data(
  make_surgery_import(
    dept_pats = c(8L, 8L),
    dept_operated = c(8L, 8L),
    dept_ops = c(8L, 8L),
    # The first department also runs one head-neck procedure, so the own share
    # of that group is a true sub-quartile figure (below_q1) rather than zero;
    # the cardiac and skin groups stay at zero. The below note then names three
    # groups spanning both sub-states the note covers.
    op_codes = c(rep("PAM.MK.AA", 5L), rep("PAL.MK.AA", 2L), "KAA.AD.AA",
                 rep("PAM.MK.AA", 5L), rep("PAL.MK.AA", 3L))),
  use_cache = FALSE)
cat("Calculating the operations-outlier datasets\n")
# The first patient of each department carries 44 procedures and the sixteen
# singleton patients one each; spreading those 44 unevenly between the hernia
# and cardiac groups across departments — 18 - 2 d hernia and 4 + 2 d cardiac
# for department d, the wall and head-neck blocks standing at 11 — leaves five
# operated infants per group in every department and spreads the two groups'
# per-department operations rates over {2.0, 2.4, ..., 4.0}, so the hernia and
# cardiac rows show three distinct operations quartiles, 2.4, 3.0 and 3.6,
# while the wall and head-neck groups stay uniform at 3.0.
p1_hernia <- 18L - 2L * seq_len(6L)
ref_ops_blocks <- vapply(seq_len(6L), function(d) c(
  rep("PAM.MK.AA", p1_hernia[d]), rep("PAL.MK.AA", 11L),
  rep("KAA.AD.AA", 11L), rep("HBB.JD.AA", 22L - p1_hernia[d]),
  rep("PAM.MK.AA", 4L), rep("PAL.MK.AA", 4L),
  rep("KAA.AD.AA", 4L), rep("HBB.JD.AA", 4L)), character(60L))
ref_ops_ds <- calculate_reference_data(
  repeat_departments(make_surgery_import(
    dept_pats = rep(18L, 6L),
    dept_operated = rep(17L, 6L),
    dept_ops = rep(60L, 6L),
    op_codes = as.vector(ref_ops_blocks)), 3L),
  use_cache = FALSE)
own_ops_ds <- calculate_department_data(
  make_surgery_import(
    dept_pats = c(8L, 8L),
    dept_operated = c(4L, 4L),
    dept_ops = c(18L, 18L),
    op_codes = rep(c(rep("PAM.MK.AA", 8L), rep("PAL.MK.AA", 8L),
                     "KAA.AD.AA", "HBB.JD.AA"), 2L)),
  use_cache = FALSE)
cat("Joining the outlier benchmarks\n")
bnch_share <- get_benchmark_data(own = own_share_ds, ref = ref_share_ds)
bnch_ops <- get_benchmark_data(own = own_ops_ds, ref = ref_ops_ds)

q_columns <- function(tbl, suffix = "") {
  grep(paste0("^q[123]_.*", suffix, "$"), names(tbl), value = TRUE)
}

# The quartile points and their interval limits, without the `_open_` flags
# and the zero note: what stands or is NA as a figure.
point_ci_columns <- function(tbl, suffix = "") {
  grep(paste0("^q[123](_ci_(lower|upper))?_(share|operations)", suffix, "$"),
       names(tbl), value = TRUE)
}

# The flags naming an open side of a quartile interval: FALSE where the limit
# stands, TRUE where that side is open — and, on a row that shows no
# quartiles, TRUE for all of them, the open sides of an unknown quartile.
open_flag_columns <- function(tbl, suffix = "") {
  grep(paste0("^q[123]_ci_(lower|upper)_open_(share|operations)", suffix, "$"),
       names(tbl), value = TRUE)
}

# The quartile points of both measures, per row, of the reference editions and
# of the joined table under its suffix; the department edition carries none.
report_quartiles <- function(name, tbl, suffix = "") {
  share <- paste0("q1_share", suffix)
  ops <- paste0("q1_operations", suffix)
  ci_cols <- grep(paste0("^q[123]_ci_(lower|upper)_(share|operations)", suffix, "$"),
                  names(tbl), value = TRUE)
  body <- if (all(c(share, ops) %in% names(tbl))) {
    standing <- if (length(ci_cols)) rowSums(!is.na(as.matrix(tbl[ci_cols]))) else 0L
    paste(sprintf("%s[s=%s,o=%s,%d/%d ci]", tbl$pro_cat,
                  ifelse(is.na(tbl[[share]]), "-", "+"),
                  ifelse(is.na(tbl[[ops]]), "-", "+"),
                  standing, length(ci_cols)),
          collapse = " ")
  } else {
    "(no quartile columns)"
  }
  cat(sprintf("%-32s %d rows %s\n", name, nrow(tbl), body))
}

own_tbl <- own_ds$surgery_rate_table
ref_mixed_tbl <- ref_mixed_ds$surgery_rate_table
ref_none_tbl <- ref_none_ds$surgery_rate_table
report_quartiles("department", own_tbl)
report_quartiles("reference.mixed_quartiles", ref_mixed_tbl)
report_quartiles("reference.no_quartiles", ref_none_tbl)
report_quartiles("benchmark.with_reference", bnch_with$surgery_rate_table, "_ref")
report_quartiles("benchmark.without_reference", bnch_without$surgery_rate_table)
report_quartiles("benchmark.with_share_outliers", bnch_share$surgery_rate_table, "_ref")
report_quartiles("benchmark.with_operations_outliers", bnch_ops$surgery_rate_table, "_ref")

# The outlier sets as the Partner Report classifies them, over the procedure-
# group rows only: the overall row is the aggregate over the groups, not one
# the outlier notes name. Above: the own figure beyond the row's third
# quartile; below: beneath the first, or zero where the quartiles stand.
outlier_sets <- function(tbl, share) {
  fam <- if (share) "share" else "operations"
  own <- tbl[[paste0("pooled_", fam, "_own")]]
  q1 <- tbl[[paste0("q1_", fam, "_ref")]]
  q3 <- tbl[[paste0("q3_", fam, "_ref")]]
  group <- as.character(tbl$pro_cat) != "overall"
  list(
    above = sort(as.character(
      tbl$pro_cat[group & !is.na(q1) & !is.na(own) & own != 0 & own > q3])),
    below = sort(as.character(
      tbl$pro_cat[group & !is.na(q1) & !is.na(q3) & !is.na(own) &
                    (own == 0 | own < q1)])))
}

# Confirm the fixture carries the states the chunks must survive before
# writing, so an engine change that moves them fails here rather than as a
# green render over dead fixtures.
hernia <- "inguinal_umbilical_hernia_repair"
neuro <- "neurosurgery"
h <- ref_mixed_tbl$pro_cat == hernia
n <- ref_mixed_tbl$pro_cat == neuro
mixed_q_cols <- q_columns(ref_mixed_tbl)
# The interval limits only: which of them stand is what this reports, and a
# row's `_open_` flags stand as well whatever their values, so they must not
# be swept into a check of standing limits.
mixed_ci_cols <- grep("^q[123]_ci_(lower|upper)_(share|operations)$",
                      mixed_q_cols, value = TRUE)
cat("hernia interval limits standing: ",
    paste(mixed_ci_cols[!is.na(unlist(ref_mixed_tbl[h, mixed_ci_cols]))],
          collapse = ", "),
    " (of ", length(mixed_ci_cols), ")\n", sep = "")
shown_rows <- h | ref_mixed_tbl$pro_cat == "overall"
inner_ci_cols <- c("q1_ci_upper_share", "q2_ci_lower_share",
                   "q2_ci_upper_share", "q3_ci_lower_share")
bnch_tbl <- bnch_with$surgery_rate_table
scenario_checks <- list(
  # Scenario 1: the department's operations fill two procedure groups, the
  # table keeps all nine rows, and no other group holds any.
  own_rows_nine = nrow(own_tbl) == 9L,
  own_two_groups = identical(as.character(own_tbl$pro_cat[own_tbl$n_operations > 0L]),
                             c("overall", neuro, hernia)),
  own_others_empty = all(own_tbl$n_operations[!(own_tbl$pro_cat %in% c("overall", neuro, hernia))] == 0L),
  # Scenario 2: the overall and the hernia row of the mixed reference show
  # their share quartiles with every interval limit standing but the first
  # quartile's lower and the third quartile's upper one, and the neurosurgery
  # row, whose presence the same selection
  # checks, shows no quartile at all.
  ref_mixed_rows_nine = nrow(ref_mixed_tbl) == 9L,
  ref_mixed_one_hernia = sum(h) == 1L,
  ref_mixed_one_neuro = sum(n) == 1L,
  ref_mixed_shown_quartiles = all(!is.na(unlist(ref_mixed_tbl[shown_rows, c("q1_share", "q2_share", "q3_share")]))),
  ref_mixed_inner_limits = all(!is.na(unlist(ref_mixed_tbl[shown_rows, inner_ci_cols]))),
  ref_mixed_outer_limits_absent = all(is.na(unlist(ref_mixed_tbl[shown_rows,
                                 setdiff(mixed_ci_cols, inner_ci_cols)]))),
  ref_mixed_neuro_quartiles_absent = all(is.na(unlist(ref_mixed_tbl[n, point_ci_columns(ref_mixed_tbl)]))),
  ref_mixed_neuro_open_flags = all(unlist(ref_mixed_tbl[n, open_flag_columns(ref_mixed_tbl)])),
  # Scenario 3: the quartile-less reference shows no quartile of either
  # family on any row, the quartile figures of the reference edition
  # standing empty and every open side of them flagged.
  ref_none_rows_nine = nrow(ref_none_tbl) == 9L,
  ref_none_has_quartile_columns = length(q_columns(ref_none_tbl)) > 0L,
  ref_none_quartiles_absent = all(is.na(unlist(ref_none_tbl[point_ci_columns(ref_none_tbl)]))),
  ref_none_open_flags = all(unlist(ref_none_tbl[open_flag_columns(ref_none_tbl)])),
  # Scenarios 4 and 5: the join with a reference carries both sides by
  # suffix and keeps the mixed state, the reference's inner limits among
  # it; the join without one carries no reference side.
  join_names = identical(bnch_with$dataset_names, c("own", "ref")),
  join_both_sides = all(c("n_patients_own", "pooled_share_ref") %in% names(bnch_tbl)),
  join_hernia_q1 = !is.na(bnch_tbl$q1_share_ref[bnch_tbl$pro_cat == hernia]),
  join_overall_q1 = !is.na(bnch_tbl$q1_share_ref[bnch_tbl$pro_cat == "overall"]),
  join_inner_limits = all(!is.na(unlist(bnch_tbl[bnch_tbl$pro_cat %in% c("overall", hernia),
                             paste0(inner_ci_cols, "_ref")]))),
  join_neuro_q1_absent = is.na(bnch_tbl$q1_share_ref[bnch_tbl$pro_cat == neuro]),
  no_join_names_own = identical(bnch_without$dataset_names, "own"),
  no_join_has_no_ref = !any(grepl("_ref$", names(bnch_without$surgery_rate_table))))
failed_checks <- names(scenario_checks)[!vapply(scenario_checks, isTRUE, logical(1))]
if (length(failed_checks) > 0L) {
  rlang::abort(paste0("fixture scenario checks failed: ",
                     paste(failed_checks, collapse = ", "), "."),
               class = "reports_fixture_generation")
}

wall <- "abdominal_wall_surgery"
head_neck <- "head_neck_upper_airway_surgery"
cardiac <- "cardiac_great_vessel_surgery"
skin <- "skin_soft_tissue_urogenital_surgery"
ops_tbl <- bnch_ops$surgery_rate_table
share_scenario_sets <- list(
  share = outlier_sets(bnch_share$surgery_rate_table, share = TRUE),
  operations = outlier_sets(bnch_share$surgery_rate_table, share = FALSE))
ops_scenario_sets <- list(
  share = outlier_sets(bnch_ops$surgery_rate_table, share = TRUE),
  operations = outlier_sets(bnch_ops$surgery_rate_table, share = FALSE))
outlier_checks <- list(
  # Scenario 6: the share outlier notes each name two groups above the third
  # quartile and three below the first — one of the three a true sub-quartile
  # figure, the two others zero — and the operations notes stay empty, no
  # group reaching five departments operating on five infants in it.
  share_outliers_above = identical(share_scenario_sets$share$above, sort(c(hernia, wall))),
  share_outliers_below = identical(share_scenario_sets$share$below, sort(c(head_neck, cardiac, skin))),
  share_ops_outliers_above_empty = length(share_scenario_sets$operations$above) == 0L,
  share_ops_outliers_below_empty = length(share_scenario_sets$operations$below) == 0L,
  # The own head-neck share is a true below-quartile figure, not a zero:
  # the note's three names span both sub-states the below note covers.
  share_head_neuro_true_below = bnch_share$surgery_rate_table$pooled_share_own[
    bnch_share$surgery_rate_table$pro_cat == head_neck] > 0,
  # Scenario 7: the hernia and cardiac rows show the spread operations
  # quartiles 2.4, 3.0 and 3.6 — three distinct points, so the quartile
  # columns cannot exchange unnoticed — and the wall and head-neck rows the
  # uniform 3.0; the own operations name two groups above the third quartile
  # and two below the first. The share note of this join names four groups,
  # all below, and none above.
  ops_q1_spread = all(abs(ops_tbl$q1_operations_ref[as.character(ops_tbl$pro_cat) %in%
        c(hernia, cardiac)] - 2.4) < 1e-9),
  ops_q2_spread = all(abs(ops_tbl$q2_operations_ref[as.character(ops_tbl$pro_cat) %in%
        c(hernia, cardiac)] - 3) < 1e-9),
  ops_q3_spread = all(abs(ops_tbl$q3_operations_ref[as.character(ops_tbl$pro_cat) %in%
        c(hernia, cardiac)] - 3.6) < 1e-9),
  ops_q_uniform_rows = all(unlist(ops_tbl[as.character(ops_tbl$pro_cat) %in% c(wall, head_neck),
                    c("q1_operations_ref", "q2_operations_ref",
                      "q3_operations_ref")]) == 3),
  ops_outliers_above = identical(ops_scenario_sets$operations$above, sort(c(hernia, wall))),
  ops_outliers_below = identical(ops_scenario_sets$operations$below, sort(c(head_neck, cardiac))),
  ops_share_outliers_above_empty = length(ops_scenario_sets$share$above) == 0L,
  ops_share_outliers_below = identical(ops_scenario_sets$share$below, sort(c(hernia, wall, head_neck, cardiac))))
failed_checks <- names(outlier_checks)[!vapply(outlier_checks, isTRUE, logical(1))]
if (length(failed_checks) > 0L) {
  rlang::abort(paste0("fixture outlier checks failed: ",
                     paste(failed_checks, collapse = ", "), "."),
               class = "reports_fixture_generation")
}

# The reference edition scenario 7 saves on its own as `operations_quartiles`,
# checked the way the surgery render's contributors' gate reads it. Some row
# shows share quartiles and some shows operations quartiles, and the two
# department counts the gate takes both stand: the share count the first row that
# carries it gives, and the operations count the overall row gives. This is the
# one reference scenario whose note names both measures; scenarios 2 and 3 show
# only the share's quartiles or none, so they carry a one-clause note or none.
ref_ops_tbl <- ref_ops_ds$surgery_rate_table
overall_row <- ref_ops_tbl$pro_cat == "overall"
contributor_checks <- list(
  ops_ref_share_shown = any(!is.na(ref_ops_tbl$q1_share)),
  ops_ref_operations_shown = any(!is.na(ref_ops_tbl$q1_operations)),
  ops_ref_share_count_present =
    any(!is.na(ref_ops_tbl$quartile_departments_share)),
  ops_ref_overall_operations_count_present =
    any(overall_row & !is.na(ref_ops_tbl$quartile_departments_operations)),
  ops_ref_overall_operations_count_positive =
    any(overall_row & !is.na(ref_ops_tbl$quartile_departments_operations) &
          ref_ops_tbl$quartile_departments_operations > 0))
# Scenario 9: a reference whose overall row shows both measures' quartiles with
# the two entering-department counts differing. A department enters the share's
# quartiles on its patients in the period and the operations' on its patients
# operated on (get_ref_surgery_rate_table); nineteen departments of twenty
# infants all clear the share's five-patient minimum, but department d operated
# on d of them, so only the 15 with d >= 5 enter the operations'. The
# operations clause's count thus differs from the share's, which a scenario
# whose two counts coincide cannot tell apart. The departments all differ in
# both measures, so an order statistic taken one place off changes the figure.
cat("Calculating the differing-counts reference dataset\n")
ref_differing_ds <- calculate_reference_data(
  make_surgery_import(
    dept_pats = rep(20L, 19L),
    dept_operated = seq_len(19L),
    dept_ops = seq_len(19L) + c(rep(0L, 4L), seq_len(15L))),
  use_cache = FALSE)
# The scenario-9 state, as the contributors' gate reads it: the overall row
# shows both measures' quartiles, and the two entering-department counts stand
# different — the state a wrong-column read of the operations count overwrites.
diff_tbl <- ref_differing_ds$surgery_rate_table
diff_overall <- diff_tbl$pro_cat == "overall"
contributor_checks <- c(contributor_checks, list(
  diff_share_shown = any(!is.na(diff_tbl$q1_share)),
  diff_operations_shown = any(!is.na(diff_tbl$q1_operations)),
  diff_overall_share_count_present =
    any(diff_overall & !is.na(diff_tbl$quartile_departments_share)),
  diff_overall_operations_count_present =
    any(diff_overall & !is.na(diff_tbl$quartile_departments_operations)),
  diff_counts_differ = any(diff_overall &
    !is.na(diff_tbl$quartile_departments_share) &
    !is.na(diff_tbl$quartile_departments_operations) &
    diff_tbl$quartile_departments_share != diff_tbl$quartile_departments_operations)))
failed_checks <- names(contributor_checks)[!vapply(contributor_checks, isTRUE, logical(1))]
if (length(failed_checks) > 0L) {
  rlang::abort(paste0("fixture contributors checks failed: ",
                     paste(failed_checks, collapse = ", "), "."),
               class = "reports_fixture_generation")
}

cat("Calculating the reference datasets of few operating departments\n")
ref_joined_ds <- calculate_reference_data(
  make_surgery_import(
    dept_pats = rep(6L, 6L),
    dept_operated = rep(3L, 6L),
    dept_ops = rep(3L, 6L),
    op_codes = c("PAM.MK.AA", "MAA.FA.AA", "HBB.JD.AA",
                 rep(c("PAM.MK.AA", "MAA.FA.AA", "KAA.AD.AA"), 2L),
                 rep("PAM.MK.AA", 9L))),
  use_cache = FALSE)
own_joined_ds <- calculate_department_data(
  make_surgery_import(
    dept_pats = c(8L, 8L),
    dept_operated = c(2L, 2L),
    dept_ops = c(2L, 2L),
    op_codes = c("PAM.MK.AA", "HBB.JD.AA", "PAM.MK.AA", "MAA.FA.AA")),
  use_cache = FALSE)
ref_few_ds <- calculate_reference_data(
  make_surgery_import(
    dept_pats = rep(6L, 6L),
    dept_operated = c(3L, 2L, 0L, 0L, 0L, 0L),
    dept_ops = c(3L, 2L, 0L, 0L, 0L, 0L)),
  use_cache = FALSE)
bnch_joined <- get_benchmark_data(own = own_joined_ds, ref = ref_joined_ds)
bnch_few <- get_benchmark_data(own = own_ds, ref = ref_few_ds)

joined_tbl <- ref_joined_ds$surgery_rate_table
joined_row <- joined_tbl$pro_cat == "joined"
joined_bnch_tbl <- bnch_joined$surgery_rate_table
joined_bnch_groups <- joined_bnch_tbl$pro_cat %in% c(cardiac, head_neck)
few_checks <- list(
  # Scenario 10.
  joined_last = identical(which(joined_row), nrow(joined_tbl)),
  joined_names_groups = identical(joined_tbl$joined_groups[joined_row],
                                  paste(cardiac, head_neck, sep = ",")),
  joined_groups_gone = !any(joined_tbl$pro_cat %in% c(cardiac, head_neck)),
  joined_operations = joined_tbl$n_operations[joined_row] == 3L,
  joined_neuro_stands = joined_tbl$n_operations[joined_tbl$pro_cat == neuro] == 3L,
  # Scenario 11.
  joined_own_figures = identical(
    joined_bnch_tbl$n_operations_own[joined_bnch_groups], c(1L, 0L)),
  joined_reference_empty =
    all(is.na(joined_bnch_tbl$pooled_share_ref[joined_bnch_groups])),
  joined_row_reference_alone =
    is.na(joined_bnch_tbl$n_operations_own[joined_bnch_tbl$pro_cat == "joined"]) &&
    !is.na(joined_bnch_tbl$pooled_share_ref[joined_bnch_tbl$pro_cat == "joined"]),
  # Scenarios 12 and 13.
  few_one_empty_row = nrow(ref_few_ds$surgery_rate_table) == 1L &&
    is.na(ref_few_ds$surgery_rate_table$n_operations),
  few_totals_withheld = all(is.na(unlist(ref_few_ds[c(
    "n_surgical_departments", "n_surgical_patients", "n_surgical_procedures")]))),
  few_own_figures = identical(
    bnch_few$surgery_rate_table$n_operations_own[1:2], c(3L, 2L)))
failed_checks <- names(few_checks)[!vapply(few_checks, isTRUE, logical(1))]
if (length(failed_checks) > 0L) {
  print(as.data.frame(joined_tbl[c("pro_cat", "joined_groups", "n_operations")]))
  rlang::abort(paste0("fixture checks of few operating departments failed: ",
                     paste(failed_checks, collapse = ", "), "."),
               class = "reports_fixture_generation")
}

fixtures <- list(
  department = list(
    operations_in_some_groups = own_ds),
  reference = list(
    mixed_quartiles = ref_mixed_ds,
    no_quartiles = ref_none_ds,
    operations_quartiles = ref_ops_ds,
    differing_measure_counts = ref_differing_ds,
    joined_groups = ref_joined_ds,
    few_operate = ref_few_ds),
  benchmark = list(
    with_reference = bnch_with,
    without_reference = bnch_without,
    with_share_outliers = bnch_share,
    with_operations_outliers = bnch_ops,
    with_joined_groups = bnch_joined,
    with_few_operate = bnch_few))

out_path <- file.path(test_dir, "fixtures", "surgery-tables.rds")
saveRDS(fixtures, out_path, version = 2L)
cat("Wrote", out_path, "\n")
