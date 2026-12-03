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
})
