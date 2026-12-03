# The per-infection-agent table beside the infection-type columns is wider
# than the portrait page. In the PDF it gets a landscape page of its own, and
# there its column widths fill the landscape text width together rather than
# the portrait's.

test_that("the landscape scale fills the landscape text width with the columns", {
  # The Reference table with the four infection types and no interval:
  # stub, count, pooled, the quartiles, and four type columns.
  portrait <- c(24, 8, 14, 14, 14, 14, 32)
  scale <- ia_landscape_scale(24, 8, 14, 3 * 14, 4 * 8)
  expect_equal(sum(portrait * scale), 100)
  expect_equal((portrait * scale) / 100, portrait / sum(portrait))
})

test_that("the landscape scale fills the width of the Partner table too", {
  # The Partner table with a reference block: stub, count, own rate, pooled,
  # the quartiles, and four type columns.
  portrait <- c(22, 8, 12, 14, 14, 14, 14, 32)
  scale <- ia_landscape_scale(22, 8, 12, 14, 3 * 14, 4 * 8)
  expect_equal(sum(portrait * scale), 100)
})

test_that("the landscape wrap puts the environment around the rendered chunk", {
  out <- ia_landscape_wrap("TABLE", TRUE)
  expect_match(out, "```\\{=latex\\}")
  expect_match(out, "\\\\begin\\{landscape\\}")
  expect_match(out, "\\\\end\\{landscape\\}")
  expect_match(out, "TABLE", fixed = TRUE)
  expect_true(startsWith(out, "\n\n"))
})

test_that("the landscape wrap stands aside for a page that is not landscape", {
  expect_identical(ia_landscape_wrap("TABLE", FALSE), "TABLE")
  expect_identical(ia_landscape_wrap("TABLE", NULL), "TABLE")
  expect_identical(ia_landscape_wrap("\n\n", TRUE), "\n\n")
})

test_that("the landscape wrap hangs off the chunk hook once, not nested", {
  hook <- knitr::knit_hooks$get("chunk")
  expect_true(isTRUE(attr(hook, "ia_landscape")))
  # Sourcing the helper file a second time must leave the installed hook
  # the one it is: a wrapped wrap would put the table through two landscape
  # environments.
  source(file.path("..", "..", "common", "infectious-agent-rows.R"),
         local = new.env())
  expect_identical(knitr::knit_hooks$get("chunk"), hook)
})

# The rendered table itself: the landscape branch runs only where the format
# is the LaTeX one and the engine's type columns stand, so the width wiring
# needs the format driven the way a render drives it.
test_that("the table's widths fill the landscape text width in the PDF", {
  old_to <- knitr::opts_knit$get("rmarkdown.pandoc.to")
  on.exit(knitr::opts_knit$set(rmarkdown.pandoc.to = old_to))
  knitr::opts_knit$set(rmarkdown.pandoc.to = "latex")
  gt_tbl <- render_case(
    "Reference-Report", "all", "reference_data",
    list(infectious_agent_detection_rate_per_agent_table =
           fixture_agent_per_infection_typed()),
    label = "tbl-agent-per-infection-rate")
  expect_equal(sum(declared_widths(gt_tbl)), 100)
})

test_that("the same table keeps the portrait widths where there is no landscape page", {
  gt_tbl <- render_case(
    "Reference-Report", "all", "reference_data",
    list(infectious_agent_detection_rate_per_agent_table =
           fixture_agent_per_infection_typed()),
    label = "tbl-agent-per-infection-rate")
  # The sum past 100 is the condition the landscape page takes up.
  expect_gt(sum(declared_widths(gt_tbl)), 100)
})

test_that("the Partner table without a reference keeps the portrait budget", {
  gt_tbl <- render_case(
    "Partner-Report", "all", "benchmark_data",
    list(infectious_agent_detection_rate_per_agent_table =
           fixture_agent_per_infection_typed_own()),
    label = "tbl-agent-per-infection-rate")
  # Without the reference block the type columns come out of the stub
  # within the 100 per cent budget: this render is the non-LaTeX one, where
  # no landscape scale stands, and the budget itself must sum to 100.
  expect_equal(sum(declared_widths(gt_tbl)), 100)
})
