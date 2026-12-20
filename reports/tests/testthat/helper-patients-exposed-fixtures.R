# The exposed-patients table slots as neoipcr's own builders produce them,
# for the render tests of both reports' `_tbl-patients-exposed.qmd`. The
# literals carry the builders' values and column types, captured with
# `dput()` and written in `tibble()` form — a transcription that names the
# values at `dput`'s 15 digits and lets the engine's table classes stand
# outside it, which no report code reads. They come from neoipcr at
# 10ab2561b0d68300931de27f5853df641d122b8b, which takes in its `main` at
# 4e752a4ba50dbf9699d6839963acd81979d1c8dd and carries the interval engine,
# recaptured unchanged at 8194d94ef07b9d5b372a445b1664a363899f0fff, whose
# pull request carries the sparse-data threshold the comparison join stores
# under its own name:
# each slot holds the effective value, the interval's degrees of freedom, the
# flags and the open interval sides on its columns, and no interval on the
# pooled mean — the engine stores its bounds as missing, so `no_interval`
# stands TRUE on the mean — while the mean's quartile columns carry the
# bounds the engine estimates for them. The builders
# `make_exposure_quartiles_test_ds()` (the five-department pool, whose
# quartiles the engine estimates with order statistics) and
# `make_exposure_patients_test_ds()` (the three-
# department partner dataset) stand together in `tests/testthat/helper-fixtures.R`:
#
# - `fixture_patients_exposed_reference_only()` is
#   `calculate_reference_data(make_exposure_quartiles_test_ds())`'s
#   `patients_exposed_table`;
# - `fixture_patients_exposed_benchmark_with_reference()` is
#   `get_benchmark_data(own = calculate_department_data(
#      make_exposure_patients_test_ds()),
#      ref = calculate_reference_data(make_exposure_quartiles_test_ds()))`'s
#   table of the same name;
# - `fixture_patients_exposed_benchmark_own_only()` is
#   `get_benchmark_data(own = calculate_department_data(
#      make_exposure_patients_test_ds()))`'s table of the same name;
# - `fixture_patients_exposed_benchmark_without_own()` is the table of
#   `get_benchmark_data(own = own_without_slot, ref =
#      calculate_reference_data(make_exposure_quartiles_test_ds()))`,
#   where `own_without_slot` is `calculate_department_data(
#      make_exposure_patients_test_ds())` with its `patients_exposed_table`
#   set to `NULL` before the join. This is the shape a department dataset
#   stored before the table existed takes in the benchmark: the join takes
#   the reference's table alone, so the columns carry only the `_ref`
#   suffix.
#
# Two different datasets stand on the two sides of the benchmark join on
# purpose: one department's own figures differ from the pool's, so a join
# that read the wrong side could not hide behind equal columns. To
# regenerate, check out neoipcr at the commit named by `neoipcr-commit`
# beside this directory and run those calls in its `tests/testthat`
# directory — the builders are testthat helpers that read the package's own
# fixtures, so a test file has to run inside the package, not a bare
# script — and replace the literals with `dput()` of the four tables in the
# tibble() form described above. Never shape a fixture by hand: the table
# files read exactly what the engine joins, and a hand-built shape hides a
# rename the tables would trip on.

fixture_patients_exposed_reference_only <- function() {
  tibble::tibble(
    factor = factor(c("cvc", "cvc", "pvc", "pvc", "inv", "inv", "niv", "niv", "ab", "ab", "human_milk", "human_milk", "probiotic", "probiotic", "kangaroo_care", "kangaroo_care"), levels = c("cvc", "pvc", "inv", "niv", "ab", "human_milk", "probiotic", "kangaroo_care")),
    measure = factor(c("patients_exposed", "mean_days", "patients_exposed", "mean_days", "patients_exposed", "mean_days", "patients_exposed", "mean_days", "patients_exposed", "mean_days", "patients_exposed", "mean_days", "patients_exposed", "mean_days", "patients_exposed", "mean_days"), levels = c("patients_exposed", "mean_days")),
    n = c(15L, 56L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 27L, 81L, 0L, 0L, 0L, 0L),
    pooled = c(50, 3.73333333333333, 0, NA, 0, NA, 0, NA, 0, NA, 90, 3, 0, NA, 0, NA),
    ci_lower = c(17.2516862979942, NA, NA, NA, NA, NA, NA, NA, NA, NA, 63.5989035164058, NA, NA, NA, NA, NA),
    ci_upper = c(82.7483137020058, NA, NA, NA, NA, NA, NA, NA, NA, NA, 99.2760994700415, NA, NA, NA, NA, NA),
    effective_value = c(8.96995996646174, 0.639636383464835, 30, NA, 30, NA, 30, NA, 30, NA, 14.9499332774362, 2.09813659653079, 30, NA, 30, NA),
    ci_df = c(4, 2.2396351347923, NA, NA, NA, NA, NA, NA, NA, NA, 4, 3.84883673675813, NA, NA, NA, NA),
    no_interval = c(FALSE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, FALSE, TRUE, TRUE, TRUE, TRUE, TRUE),
    sparse_data = c(TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE),
    df_low = c(TRUE, TRUE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, TRUE, TRUE, FALSE, FALSE, FALSE, FALSE),
    few_patients = c(FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE),
    n_contributing_patients = c(NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_),
    q1 = c(33.3333333333333, NA, NA, NA, NA, NA, NA, NA, NA, NA, 83.3333333333333, 2, NA, NA, NA, NA),
    q2 = c(50, NA, NA, NA, NA, NA, NA, NA, NA, NA, 83.3333333333333, 3, NA, NA, NA, NA),
    q3 = c(66.6666666666667, NA, NA, NA, NA, NA, NA, NA, NA, NA, 100, 4, NA, NA, NA, NA),
    q1_ci_lower = c(NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_),
    q1_ci_upper = c(66.6666666666667, NA, NA, NA, NA, NA, NA, NA, NA, NA, 100, 4, NA, NA, NA, NA),
    q2_ci_lower = c(NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_),
    q2_ci_upper = c(NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_),
    q3_ci_lower = c(33.3333333333333, NA, NA, NA, NA, NA, NA, NA, NA, NA, 83.3333333333333, 2, NA, NA, NA, NA),
    q3_ci_upper = c(NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_),
    q1_ci_lower_open = c(TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE),
    q1_ci_upper_open = c(FALSE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, FALSE, FALSE, TRUE, TRUE, TRUE, TRUE),
    q2_ci_lower_open = c(TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE),
    q2_ci_upper_open = c(TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE),
    q3_ci_lower_open = c(FALSE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, FALSE, FALSE, TRUE, TRUE, TRUE, TRUE),
    q3_ci_upper_open = c(TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE),
    q1_zero_note = c(FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE),
    zero_departments = c(0L, NA, NA, NA, NA, NA, NA, NA, NA, NA, 0L, 0L, NA, NA, NA, NA),
    entering_departments = c(5L, NA, NA, NA, NA, NA, NA, NA, NA, NA, 5L, 5L, NA, NA, NA, NA),
    quartile_departments = c(5L, 1L, 5L, 0L, 5L, 0L, 5L, 0L, 5L, 0L, 5L, 5L, 5L, 0L, 5L, 0L))
}

fixture_patients_exposed_benchmark_with_reference <- function() {
  tibble::tibble(
    factor = factor(c("cvc", "cvc", "pvc", "pvc", "inv", "inv", "niv", "niv", "ab", "ab", "human_milk", "human_milk", "probiotic", "probiotic", "kangaroo_care", "kangaroo_care"), levels = c("cvc", "pvc", "inv", "niv", "ab", "human_milk", "probiotic", "kangaroo_care")),
    measure = factor(c("patients_exposed", "mean_days", "patients_exposed", "mean_days", "patients_exposed", "mean_days", "patients_exposed", "mean_days", "patients_exposed", "mean_days", "patients_exposed", "mean_days", "patients_exposed", "mean_days", "patients_exposed", "mean_days"), levels = c("patients_exposed", "mean_days")),
    n_own = c(7L, 31L, 2L, 5L, 1L, 4L, 2L, 7L, 3L, 12L, 8L, 55L, 0L, 0L, 2L, 17L),
    pooled_own = c(43.75, 4.42857142857143, 12.5, 2.5, 6.25, 4, 12.5, 3.5, 18.75, 4, 50, 6.875, 0, NA, 12.5, 8.5),
    ci_lower_own = c(19.7534140532668, NA, 1.55136038154139, NA, 0.158111172276589, NA, 1.55136038154139, NA, 4.04737339059459, NA, 24.6510111490575, NA, 0, NA, 1.55136038154139, NA),
    ci_upper_own = c(70.1223100916823, NA, 38.3476236849263, NA, 30.2320738434532, NA, 38.3476236849263, NA, 45.6456546231612, NA, 75.3489888509425, NA, 20.5907214207823, NA, 38.3476236849263, NA),
    effective_value_own = c(16, 7, 16, 2, 16, 1, 16, 2, 16, 3, 16, 8, 16, 0, 16, 2),
    ci_df_own = c(NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_),
    no_interval_own = c(FALSE, TRUE, FALSE, TRUE, FALSE, TRUE, FALSE, TRUE, FALSE, TRUE, FALSE, TRUE, FALSE, TRUE, FALSE, TRUE),
    sparse_data_own = c(FALSE, TRUE, FALSE, TRUE, FALSE, TRUE, FALSE, TRUE, FALSE, TRUE, FALSE, TRUE, FALSE, TRUE, FALSE, TRUE),
    df_low_own = c(FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE),
    few_patients_own = c(FALSE, TRUE, FALSE, TRUE, FALSE, TRUE, FALSE, TRUE, FALSE, TRUE, FALSE, TRUE, FALSE, TRUE, FALSE, TRUE),
    n_contributing_patients_own = c(16L, 7L, 16L, 2L, 16L, 1L, 16L, 2L, 16L, 3L, 16L, 8L, 16L, 0L, 16L, 2L),
    n_ref = c(15L, 56L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 27L, 81L, 0L, 0L, 0L, 0L),
    pooled_ref = c(50, 3.73333333333333, 0, NA, 0, NA, 0, NA, 0, NA, 90, 3, 0, NA, 0, NA),
    ci_lower_ref = c(17.2516862979942, NA, NA, NA, NA, NA, NA, NA, NA, NA, 63.5989035164058, NA, NA, NA, NA, NA),
    ci_upper_ref = c(82.7483137020058, NA, NA, NA, NA, NA, NA, NA, NA, NA, 99.2760994700415, NA, NA, NA, NA, NA),
    effective_value_ref = c(8.96995996646174, 0.639636383464835, 30, NA, 30, NA, 30, NA, 30, NA, 14.9499332774362, 2.09813659653079, 30, NA, 30, NA),
    ci_df_ref = c(4, 2.2396351347923, NA, NA, NA, NA, NA, NA, NA, NA, 4, 3.84883673675813, NA, NA, NA, NA),
    no_interval_ref = c(FALSE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, FALSE, TRUE, TRUE, TRUE, TRUE, TRUE),
    sparse_data_ref = c(TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE),
    df_low_ref = c(TRUE, TRUE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, TRUE, TRUE, FALSE, FALSE, FALSE, FALSE),
    few_patients_ref = c(FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE),
    n_contributing_patients_ref = c(NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_),
    q1_ref = c(33.3333333333333, NA, NA, NA, NA, NA, NA, NA, NA, NA, 83.3333333333333, 2, NA, NA, NA, NA),
    q2_ref = c(50, NA, NA, NA, NA, NA, NA, NA, NA, NA, 83.3333333333333, 3, NA, NA, NA, NA),
    q3_ref = c(66.6666666666667, NA, NA, NA, NA, NA, NA, NA, NA, NA, 100, 4, NA, NA, NA, NA),
    q1_ci_lower_ref = c(NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_),
    q1_ci_upper_ref = c(66.6666666666667, NA, NA, NA, NA, NA, NA, NA, NA, NA, 100, 4, NA, NA, NA, NA),
    q2_ci_lower_ref = c(NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_),
    q2_ci_upper_ref = c(NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_),
    q3_ci_lower_ref = c(33.3333333333333, NA, NA, NA, NA, NA, NA, NA, NA, NA, 83.3333333333333, 2, NA, NA, NA, NA),
    q3_ci_upper_ref = c(NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_),
    q1_ci_lower_open_ref = c(TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE),
    q1_ci_upper_open_ref = c(FALSE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, FALSE, FALSE, TRUE, TRUE, TRUE, TRUE),
    q2_ci_lower_open_ref = c(TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE),
    q2_ci_upper_open_ref = c(TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE),
    q3_ci_lower_open_ref = c(FALSE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, FALSE, FALSE, TRUE, TRUE, TRUE, TRUE),
    q3_ci_upper_open_ref = c(TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE),
    q1_zero_note_ref = c(FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE),
    zero_departments_ref = c(0L, NA, NA, NA, NA, NA, NA, NA, NA, NA, 0L, 0L, NA, NA, NA, NA),
    entering_departments_ref = c(5L, NA, NA, NA, NA, NA, NA, NA, NA, NA, 5L, 5L, NA, NA, NA, NA),
    quartile_departments_ref = c(5L, 1L, 5L, 0L, 5L, 0L, 5L, 0L, 5L, 0L, 5L, 5L, 5L, 0L, 5L, 0L))
}

fixture_patients_exposed_benchmark_own_only <- function() {
  tibble::tibble(
    factor = factor(c("cvc", "cvc", "pvc", "pvc", "inv", "inv", "niv", "niv", "ab", "ab", "human_milk", "human_milk", "probiotic", "probiotic", "kangaroo_care", "kangaroo_care"), levels = c("cvc", "pvc", "inv", "niv", "ab", "human_milk", "probiotic", "kangaroo_care")),
    measure = factor(c("patients_exposed", "mean_days", "patients_exposed", "mean_days", "patients_exposed", "mean_days", "patients_exposed", "mean_days", "patients_exposed", "mean_days", "patients_exposed", "mean_days", "patients_exposed", "mean_days", "patients_exposed", "mean_days"), levels = c("patients_exposed", "mean_days")),
    n_own = c(7L, 31L, 2L, 5L, 1L, 4L, 2L, 7L, 3L, 12L, 8L, 55L, 0L, 0L, 2L, 17L),
    pooled_own = c(43.75, 4.42857142857143, 12.5, 2.5, 6.25, 4, 12.5, 3.5, 18.75, 4, 50, 6.875, 0, NA, 12.5, 8.5),
    ci_lower_own = c(19.7534140532668, NA, 1.55136038154139, NA, 0.158111172276589, NA, 1.55136038154139, NA, 4.04737339059459, NA, 24.6510111490575, NA, 0, NA, 1.55136038154139, NA),
    ci_upper_own = c(70.1223100916823, NA, 38.3476236849263, NA, 30.2320738434532, NA, 38.3476236849263, NA, 45.6456546231612, NA, 75.3489888509425, NA, 20.5907214207823, NA, 38.3476236849263, NA),
    effective_value_own = c(16, 7, 16, 2, 16, 1, 16, 2, 16, 3, 16, 8, 16, 0, 16, 2),
    ci_df_own = c(NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_),
    no_interval_own = c(FALSE, TRUE, FALSE, TRUE, FALSE, TRUE, FALSE, TRUE, FALSE, TRUE, FALSE, TRUE, FALSE, TRUE, FALSE, TRUE),
    sparse_data_own = c(FALSE, TRUE, FALSE, TRUE, FALSE, TRUE, FALSE, TRUE, FALSE, TRUE, FALSE, TRUE, FALSE, TRUE, FALSE, TRUE),
    df_low_own = c(FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE),
    few_patients_own = c(FALSE, TRUE, FALSE, TRUE, FALSE, TRUE, FALSE, TRUE, FALSE, TRUE, FALSE, TRUE, FALSE, TRUE, FALSE, TRUE),
    n_contributing_patients_own = c(16L, 7L, 16L, 2L, 16L, 1L, 16L, 2L, 16L, 3L, 16L, 8L, 16L, 0L, 16L, 2L))
}

fixture_patients_exposed_benchmark_without_own <- function() {
  tibble::tibble(
    factor = factor(c("cvc", "cvc", "pvc", "pvc", "inv", "inv", "niv", "niv", "ab", "ab", "human_milk", "human_milk", "probiotic", "probiotic", "kangaroo_care", "kangaroo_care"), levels = c("cvc", "pvc", "inv", "niv", "ab", "human_milk", "probiotic", "kangaroo_care")),
    measure = factor(c("patients_exposed", "mean_days", "patients_exposed", "mean_days", "patients_exposed", "mean_days", "patients_exposed", "mean_days", "patients_exposed", "mean_days", "patients_exposed", "mean_days", "patients_exposed", "mean_days", "patients_exposed", "mean_days"), levels = c("patients_exposed", "mean_days")),
    n_ref = c(15L, 56L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 27L, 81L, 0L, 0L, 0L, 0L),
    pooled_ref = c(50, 3.73333333333333, 0, NA, 0, NA, 0, NA, 0, NA, 90, 3, 0, NA, 0, NA),
    ci_lower_ref = c(17.2516862979942, NA, NA, NA, NA, NA, NA, NA, NA, NA, 63.5989035164058, NA, NA, NA, NA, NA),
    ci_upper_ref = c(82.7483137020058, NA, NA, NA, NA, NA, NA, NA, NA, NA, 99.2760994700415, NA, NA, NA, NA, NA),
    effective_value_ref = c(8.96995996646174, 0.639636383464835, 30, NA, 30, NA, 30, NA, 30, NA, 14.9499332774362, 2.09813659653079, 30, NA, 30, NA),
    ci_df_ref = c(4, 2.2396351347923, NA, NA, NA, NA, NA, NA, NA, NA, 4, 3.84883673675813, NA, NA, NA, NA),
    no_interval_ref = c(FALSE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, FALSE, TRUE, TRUE, TRUE, TRUE, TRUE),
    sparse_data_ref = c(TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE),
    df_low_ref = c(TRUE, TRUE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, TRUE, TRUE, FALSE, FALSE, FALSE, FALSE),
    few_patients_ref = c(FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE),
    n_contributing_patients_ref = c(NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_),
    q1_ref = c(33.3333333333333, NA, NA, NA, NA, NA, NA, NA, NA, NA, 83.3333333333333, 2, NA, NA, NA, NA),
    q2_ref = c(50, NA, NA, NA, NA, NA, NA, NA, NA, NA, 83.3333333333333, 3, NA, NA, NA, NA),
    q3_ref = c(66.6666666666667, NA, NA, NA, NA, NA, NA, NA, NA, NA, 100, 4, NA, NA, NA, NA),
    q1_ci_lower_ref = c(NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_),
    q1_ci_upper_ref = c(66.6666666666667, NA, NA, NA, NA, NA, NA, NA, NA, NA, 100, 4, NA, NA, NA, NA),
    q2_ci_lower_ref = c(NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_),
    q2_ci_upper_ref = c(NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_),
    q3_ci_lower_ref = c(33.3333333333333, NA, NA, NA, NA, NA, NA, NA, NA, NA, 83.3333333333333, 2, NA, NA, NA, NA),
    q3_ci_upper_ref = c(NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_),
    q1_ci_lower_open_ref = c(TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE),
    q1_ci_upper_open_ref = c(FALSE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, FALSE, FALSE, TRUE, TRUE, TRUE, TRUE),
    q2_ci_lower_open_ref = c(TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE),
    q2_ci_upper_open_ref = c(TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE),
    q3_ci_lower_open_ref = c(FALSE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, FALSE, FALSE, TRUE, TRUE, TRUE, TRUE),
    q3_ci_upper_open_ref = c(TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE),
    q1_zero_note_ref = c(FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE),
    zero_departments_ref = c(0L, NA, NA, NA, NA, NA, NA, NA, NA, NA, 0L, 0L, NA, NA, NA, NA),
    entering_departments_ref = c(5L, NA, NA, NA, NA, NA, NA, NA, NA, NA, 5L, 5L, NA, NA, NA, NA),
    quartile_departments_ref = c(5L, 1L, 5L, 0L, 5L, 0L, 5L, 0L, 5L, 0L, 5L, 5L, 5L, 0L, 5L, 0L))
}
