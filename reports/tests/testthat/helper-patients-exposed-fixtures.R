# The exposed-patients table slots as neoipcr's own builders produce them,
# for the render tests of both reports' `_tbl-patients-exposed.qmd`. The
# literals carry the builders' values and column types, captured with
# `dput()` and written in `tibble()` form. They come from neoipcr at
# 8f43b86950b86375f7de0305bc6f2a292022c419 on its `main`, where
# `make_exposure_quartiles_test_ds()` (the five-department pool, with
# bootstrap quartiles) and `make_exposure_patients_test_ds()` (the three-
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
# regenerate, check out neoipcr at that commit and run those calls in its
# `tests/testthat` directory — the builders are testthat helpers, so a test
# file has to run with the helpers loaded, not a bare script — and replace
# the literals with `dput()` of the four tables. Never shape a fixture by
# hand: the table files read exactly what the engine joins, and a hand-built
# shape hides a rename the tables would trip on.

fixture_patients_exposed_reference_only <- function() {
  tibble::tibble(
    factor = factor(c("cvc", "cvc", "pvc", "pvc", "inv", "inv", "niv", "niv", "ab", "ab", "human_milk", "human_milk", "probiotic", "probiotic", "kangaroo_care", "kangaroo_care"), levels = c("cvc", "pvc", "inv", "niv", "ab", "human_milk", "probiotic", "kangaroo_care")),
    measure = factor(c("patients_exposed", "mean_days", "patients_exposed", "mean_days", "patients_exposed", "mean_days", "patients_exposed", "mean_days", "patients_exposed", "mean_days", "patients_exposed", "mean_days", "patients_exposed", "mean_days", "patients_exposed", "mean_days"), levels = c("patients_exposed", "mean_days")),
    n = c(15L, 56L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 27L, 81L, 0L, 0L, 0L, 0L),
    pooled = c(50, 3.73333333333333, 0, NA, 0, NA, 0, NA, 0, NA, 90, 3, 0, NA, 0, NA),
    ci_lower = c(31.2970285868027, NA, 0, NA, 0, NA, 0, NA, 0, NA, 73.4711549525792, NA, 0, NA, 0, NA),
    ci_upper = c(68.7029714131973, NA, 11.5703308222028, NA, 11.5703308222028, NA, 11.5703308222028, NA, 11.5703308222028, NA, 97.8882862970277, NA, 11.5703308222028, NA, 11.5703308222028, NA),
    q1 = c(33.3333333333333, NA, NA, NA, NA, NA, NA, NA, NA, NA, 83.3333333333333, 2, NA, NA, NA, NA),
    q2 = c(50, NA, NA, NA, NA, NA, NA, NA, NA, NA, 83.3333333333333, 3, NA, NA, NA, NA),
    q3 = c(66.6666666666667, NA, NA, NA, NA, NA, NA, NA, NA, NA, 100, 4, NA, NA, NA, NA),
    q1_ci_lower = c(0, NA, NA, NA, NA, NA, NA, NA, NA, NA, 50, NA, NA, NA, NA, NA),
    q1_ci_upper = c(66.6666666666667, NA, NA, NA, NA, NA, NA, NA, NA, NA, 100, NA, NA, NA, NA, NA),
    q2_ci_lower = c(16.6666666666667, NA, NA, NA, NA, NA, NA, NA, NA, NA, 66.6666666666667, NA, NA, NA, NA, NA),
    q2_ci_upper = c(83.3333333333333, NA, NA, NA, NA, NA, NA, NA, NA, NA, 100, NA, NA, NA, NA, NA),
    q3_ci_lower = c(33.3333333333333, NA, NA, NA, NA, NA, NA, NA, NA, NA, 83.3333333333333, NA, NA, NA, NA, NA),
    q3_ci_upper = c(100, NA, NA, NA, NA, NA, NA, NA, NA, NA, 100, NA, NA, NA, NA, NA),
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
    n_ref = c(15L, 56L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 27L, 81L, 0L, 0L, 0L, 0L),
    pooled_ref = c(50, 3.73333333333333, 0, NA, 0, NA, 0, NA, 0, NA, 90, 3, 0, NA, 0, NA),
    ci_lower_ref = c(31.2970285868027, NA, 0, NA, 0, NA, 0, NA, 0, NA, 73.4711549525792, NA, 0, NA, 0, NA),
    ci_upper_ref = c(68.7029714131973, NA, 11.5703308222028, NA, 11.5703308222028, NA, 11.5703308222028, NA, 11.5703308222028, NA, 97.8882862970277, NA, 11.5703308222028, NA, 11.5703308222028, NA),
    q1_ref = c(33.3333333333333, NA, NA, NA, NA, NA, NA, NA, NA, NA, 83.3333333333333, 2, NA, NA, NA, NA),
    q2_ref = c(50, NA, NA, NA, NA, NA, NA, NA, NA, NA, 83.3333333333333, 3, NA, NA, NA, NA),
    q3_ref = c(66.6666666666667, NA, NA, NA, NA, NA, NA, NA, NA, NA, 100, 4, NA, NA, NA, NA),
    q1_ci_lower_ref = c(0, NA, NA, NA, NA, NA, NA, NA, NA, NA, 50, NA, NA, NA, NA, NA),
    q1_ci_upper_ref = c(66.6666666666667, NA, NA, NA, NA, NA, NA, NA, NA, NA, 100, NA, NA, NA, NA, NA),
    q2_ci_lower_ref = c(16.6666666666667, NA, NA, NA, NA, NA, NA, NA, NA, NA, 66.6666666666667, NA, NA, NA, NA, NA),
    q2_ci_upper_ref = c(83.3333333333333, NA, NA, NA, NA, NA, NA, NA, NA, NA, 100, NA, NA, NA, NA, NA),
    q3_ci_lower_ref = c(33.3333333333333, NA, NA, NA, NA, NA, NA, NA, NA, NA, 83.3333333333333, NA, NA, NA, NA, NA),
    q3_ci_upper_ref = c(100, NA, NA, NA, NA, NA, NA, NA, NA, NA, 100, NA, NA, NA, NA, NA),
    quartile_departments_ref = c(5L, 1L, 5L, 0L, 5L, 0L, 5L, 0L, 5L, 0L, 5L, 5L, 5L, 0L, 5L, 0L))
}

fixture_patients_exposed_benchmark_own_only <- function() {
  tibble::tibble(
    factor = factor(c("cvc", "cvc", "pvc", "pvc", "inv", "inv", "niv", "niv", "ab", "ab", "human_milk", "human_milk", "probiotic", "probiotic", "kangaroo_care", "kangaroo_care"), levels = c("cvc", "pvc", "inv", "niv", "ab", "human_milk", "probiotic", "kangaroo_care")),
    measure = factor(c("patients_exposed", "mean_days", "patients_exposed", "mean_days", "patients_exposed", "mean_days", "patients_exposed", "mean_days", "patients_exposed", "mean_days", "patients_exposed", "mean_days", "patients_exposed", "mean_days", "patients_exposed", "mean_days"), levels = c("patients_exposed", "mean_days")),
    n_own = c(7L, 31L, 2L, 5L, 1L, 4L, 2L, 7L, 3L, 12L, 8L, 55L, 0L, 0L, 2L, 17L),
    pooled_own = c(43.75, 4.42857142857143, 12.5, 2.5, 6.25, 4, 12.5, 3.5, 18.75, 4, 50, 6.875, 0, NA, 12.5, 8.5),
    ci_lower_own = c(19.7534140532668, NA, 1.55136038154139, NA, 0.158111172276589, NA, 1.55136038154139, NA, 4.04737339059459, NA, 24.6510111490575, NA, 0, NA, 1.55136038154139, NA),
    ci_upper_own = c(70.1223100916823, NA, 38.3476236849263, NA, 30.2320738434532, NA, 38.3476236849263, NA, 45.6456546231612, NA, 75.3489888509425, NA, 20.5907214207823, NA, 38.3476236849263, NA))
}

fixture_patients_exposed_benchmark_without_own <- function() {
  tibble::tibble(
    factor = factor(c("cvc", "cvc", "pvc", "pvc", "inv", "inv", "niv", "niv", "ab", "ab", "human_milk", "human_milk", "probiotic", "probiotic", "kangaroo_care", "kangaroo_care"), levels = c("cvc", "pvc", "inv", "niv", "ab", "human_milk", "probiotic", "kangaroo_care")),
    measure = factor(c("patients_exposed", "mean_days", "patients_exposed", "mean_days", "patients_exposed", "mean_days", "patients_exposed", "mean_days", "patients_exposed", "mean_days", "patients_exposed", "mean_days", "patients_exposed", "mean_days", "patients_exposed", "mean_days"), levels = c("patients_exposed", "mean_days")),
    n_ref = c(15L, 56L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 27L, 81L, 0L, 0L, 0L, 0L),
    pooled_ref = c(50, 3.73333333333333, 0, NA, 0, NA, 0, NA, 0, NA, 90, 3, 0, NA, 0, NA),
    ci_lower_ref = c(31.2970285868027, NA, 0, NA, 0, NA, 0, NA, 0, NA, 73.4711549525792, NA, 0, NA, 0, NA),
    ci_upper_ref = c(68.7029714131973, NA, 11.5703308222028, NA, 11.5703308222028, NA, 11.5703308222028, NA, 11.5703308222028, NA, 97.8882862970277, NA, 11.5703308222028, NA, 11.5703308222028, NA),
    q1_ref = c(33.3333333333333, NA, NA, NA, NA, NA, NA, NA, NA, NA, 83.3333333333333, 2, NA, NA, NA, NA),
    q2_ref = c(50, NA, NA, NA, NA, NA, NA, NA, NA, NA, 83.3333333333333, 3, NA, NA, NA, NA),
    q3_ref = c(66.6666666666667, NA, NA, NA, NA, NA, NA, NA, NA, NA, 100, 4, NA, NA, NA, NA),
    q1_ci_lower_ref = c(0, NA, NA, NA, NA, NA, NA, NA, NA, NA, 50, NA, NA, NA, NA, NA),
    q1_ci_upper_ref = c(66.6666666666667, NA, NA, NA, NA, NA, NA, NA, NA, NA, 100, NA, NA, NA, NA, NA),
    q2_ci_lower_ref = c(16.6666666666667, NA, NA, NA, NA, NA, NA, NA, NA, NA, 66.6666666666667, NA, NA, NA, NA, NA),
    q2_ci_upper_ref = c(83.3333333333333, NA, NA, NA, NA, NA, NA, NA, NA, NA, 100, NA, NA, NA, NA, NA),
    q3_ci_lower_ref = c(33.3333333333333, NA, NA, NA, NA, NA, NA, NA, NA, NA, 83.3333333333333, NA, NA, NA, NA, NA),
    q3_ci_upper_ref = c(100, NA, NA, NA, NA, NA, NA, NA, NA, NA, 100, NA, NA, NA, NA, NA),
    quartile_departments_ref = c(5L, 1L, 5L, 0L, 5L, 0L, 5L, 0L, 5L, 0L, 5L, 5L, 5L, 0L, 5L, 0L))
}
