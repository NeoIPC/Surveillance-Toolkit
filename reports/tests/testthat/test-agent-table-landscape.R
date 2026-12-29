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

test_that("the landscape fences call the preamble's macros for a landscape page as raw LaTeX", {
  open <- ia_landscape_open()
  close <- ia_landscape_close()
  expect_match(open, "```{=latex}", fixed = TRUE)
  expect_match(open, "\\IAlandscapeBegin", fixed = TRUE)
  expect_match(close, "\\IAlandscapeEnd", fixed = TRUE)
  expect_false(grepl("\\IAlandscapeBegin", close, fixed = TRUE))
  # The two fences stand the same way in the text: nothing but the macro
  # names differ, or one format's writer would drop one.
  expect_identical(sub("Begin", "End", open, fixed = TRUE), close)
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

# In the PDF, a cell's text runs over the next column where it is too wide for
# its own. The widths of the texts were measured there in points, at a type of
# 8 points: the Total's interval, as wide as few infections give it, and the
# marks of two notes, two signs each. LaTeX takes the type to whole points.
test_that("each infection type's column holds the Total's interval with two marks", {
  old_to <- knitr::opts_knit$get("rmarkdown.pandoc.to")
  on.exit(knitr::opts_knit$set(rmarkdown.pandoc.to = old_to))
  knitr::opts_knit$set(rmarkdown.pandoc.to = "latex")
  two_marks <- 10.8
  # The text of a landscape page is 247 mm wide: the 297 mm of A4 landscape
  # less the 25 mm margins the landscape macros set.
  page <- 247 / 25.4 * 72.27
  cases <- list(
    list(report = "Reference-Report", name = "reference_data",
         data = withheld_base()$ref, interval = 43.7,
         settings = c("pooled", "all")),
    list(report = "Partner-Report", name = "benchmark_data",
         data = withheld_base()$benchmark, interval = 49.4,
         settings = c("rate", "all")))
  types <- c("Primary sepsis/BSI", "Pneumonia", "Necrotizing enterocolitis",
             "SSI")
  for (case in cases) {
    for (ci in case$settings) {
      tbl <- render_case(case$report, ci, case$name, case$data,
                         label = "tbl-agent-per-infection-rate")
      options <- tbl$`_options`
      size <- options$value[options$parameter == "table_font_size"][[1]]
      points <- round(as.numeric(sub("px$", "", size)) * 0.75)
      widths <- declared_widths(tbl)[types]
      expect_false(anyNA(widths))
      expect_gte(min(widths) / 100 * page,
                 (case$interval + two_marks) * points / 8)
    }
  }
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

test_that("the sentence in place of a withheld table takes no landscape page", {
  slot <- "infectious_agent_detection_rate_per_agent_table"
  sentence <- "This report does not show this table"
  knitted <- function(dataset) {
    report <- knit_reference_report(dataset, preset = "full", to = "latex")
    expect_null(report$message)
    report
  }
  dataset <- withheld_marked_reference(withheld_base(), list())
  expect_match(landscape_pages(knitted(dataset)),
               "[table tbl-agent-per-infection-rate:", fixed = TRUE,
               all = FALSE)
  # A dataset withholds the whole table by leaving its rows blank or by
  # taking them out.
  emptied <- dataset
  emptied[[slot]] <- emptied[[slot]][0L, ]
  emptied$withheld <- withheld_mark_cells(
    withheld_mark_cells_empty_index(), slot, part = "row_removed")
  blanked <- withheld_marked_reference(withheld_base(),
                                       list(list(table = slot)))
  for (withheld in lapply(list(emptied, blanked), knitted)) {
    expect_false("tbl-agent-per-infection-rate" %in% knitted_tables(withheld))
    expect_match(withheld$text, sentence, fixed = TRUE)
    expect_false(any(grepl(sentence, landscape_pages(withheld), fixed = TRUE)))
  }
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
