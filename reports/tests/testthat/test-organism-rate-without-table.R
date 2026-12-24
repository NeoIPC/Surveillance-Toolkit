test_that("the Reference organism-resistance table prints its note when the
            dataset holds no resistance table", {
  expect_output(
    render_case("Reference-Report", "all", "reference_data", list(),
                label = "tbl-organism-resistance-rate"),
    "No organism-specific resistance data available for these report settings.",
    fixed = TRUE)
})

test_that("the sibling infectious-agent tables say the dataset holds no table
            for them", {
  expect_error(
    render_case("Reference-Report", "all", "reference_data", list(),
                label = "tbl-abr-infection-rate"),
    class = "neoipcr_table_not_in_dataset")
  expect_error(
    render_case("Reference-Report", "all", "reference_data", list(),
                label = "tbl-agent-per-infection-rate"),
    class = "neoipcr_table_not_in_dataset")
  expect_error(
    render_case("Reference-Report", "all", "reference_data", list(),
                label = "tbl-secondary-bsi-rates"),
    class = "neoipcr_table_not_in_dataset")
  expect_error(
    render_case("Reference-Report", "all", "reference_data", list(),
                label = "tbl-infectious-agent-detection-rate"),
    class = "neoipcr_table_not_in_dataset")
})

test_that("the stop at a table the dataset lacks says why it lacks it", {
  reason <- function(dataset) {
    tryCatch(abort_table_not_stored(dataset, "secondary_bsi_rate_table"),
             error = conditionMessage)
  }
  expect_match(reason(list()), "`secondary_bsi_rate_table`", fixed = TRUE)
  expect_match(reason(list()), "a version of neoipcr that did not compute",
               fixed = TRUE)
  # A dataset over the whole range stores its bounds empty.
  whole <- list(metadata = list(dataset_options = list(
    birth_weight_from = NULL, gestational_age_to = NULL)))
  expect_match(reason(whole), "a version of neoipcr that did not compute",
               fixed = TRUE)
  for (bound in c("birth_weight_from", "gestational_age_to")) {
    of_a_range <- list(metadata = list(dataset_options = stats::setNames(
      list(500L), bound)))
    expect_match(reason(of_a_range),
                 "holds only the tables that its report prints", fixed = TRUE)
  }
})
