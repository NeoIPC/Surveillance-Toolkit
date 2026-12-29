# The agent table takes its landscape page for itself: the section's heading
# and texts stay on the portrait page, and the landscape page opens with the
# table's caption, the notes following it. In a report without the texts, the
# headings alone would stay there, so they go onto the landscape page. The
# antibiotic table, which runs over several landscape pages anyway, still opens
# with its heading. A table
# that does not print — switched off by its parameter, withheld as a whole,
# or without rows — takes no landscape page. A section whose table fits the
# portrait page keeps every line there, exactly as before.

# Whether one landscape page holds every line of `needles` together.
on_one_page <- function(pages, needles) {
  any(vapply(pages, function(page) all(vapply(
    needles, grepl, logical(1), page, fixed = TRUE)), logical(1)))
}

# How often `needle` stands in `text`.
count_in <- function(text, needle) {
  length(regmatches(text, gregexpr(needle, text, fixed = TRUE))[[1]])
}

# The position of the first `needle` in `text`, or -1 where it does not
# stand. A heading is sought with its leading line break, since "### " also
# stands inside a "#### " line.
first_at <- function(text, needle) {
  hit <- regexpr(needle, text, fixed = TRUE)
  as.integer(if (hit < 0L) -1L else hit)
}

# The position of the open fence of the landscape page that holds `needle`,
# or -1 where `needle` stands on no landscape page.
begin_of_page_with <- function(text, needle) {
  needle_at <- first_at(text, needle)
  begins <- as.integer(gregexpr("\\IAlandscapeBegin", text, fixed = TRUE)[[1]])
  ends <- as.integer(gregexpr("\\IAlandscapeEnd", text, fixed = TRUE)[[1]])
  begins <- begins[begins > 0L & begins < needle_at]
  ends <- ends[ends > 0L]
  if (needle_at < 0L || length(begins) == 0L || length(ends) == 0L) {
    return(-1L)
  }
  begin_at <- max(begins)
  end_at <- min(ends[ends > begin_at])
  if (length(end_at) == 0L || needle_at > end_at) -1L else begin_at
}

# How often `needle` stands in the agent section's range: from the subheading
# the agent table file opens with to the next level-3 heading, which is where
# the file's include sits. Both of the agent file's fences stand in this
# range; the other table files included between the two headings emit no
# landscape fence, and a fence added there would count into these zero-count
# assertions too.
count_in_agent_file <- function(text, needle) {
  sub_at <- first_at(text, "\n#### Infectious Agents Detected")
  expect_gt(sub_at, 0L)
  after <- regexpr("\n### ", substring(text, sub_at + 1L), fixed = TRUE)
  end_at <- if (after < 0L) nchar(text) else sub_at + after
  count_in(substring(text, sub_at, end_at), needle)
}

test_that("the Reference report opens the agent table's landscape page after the section", {
  report <- knit_reference_report(
    withheld_marked_reference(withheld_base(), list()),
    preset = "full", to = "latex")
  expect_null(report$message)
  text <- report$text
  pages <- landscape_pages(report)
  # The table stands on a landscape page of its own: no landscape page holds
  # the section's heading, the heading and the texts between them stand
  # before the open fence, and the table's markers follow it. The caption
  # and table markers come from the knit harness in that order, so they show
  # chunk order at the knit; the open fence's `\clearpage` is what puts the
  # table, whose caption rides with it, on the landscape page.
  expect_false(any(grepl("### Infectious Agents", pages, fixed = TRUE)))
  expect_true(any(grepl(
    "[table tbl-agent-per-infection-rate:", pages, fixed = TRUE)))
  heading_at <- first_at(text, "\n### Infectious Agents")
  subheading_at <- first_at(text, "\n#### Infectious Agents Detected")
  begin_at <- begin_of_page_with(text, "[table tbl-agent-per-infection-rate:")
  caption_at <- first_at(text, "[caption tbl-agent-per-infection-rate:")
  table_at <- first_at(text, "[table tbl-agent-per-infection-rate:")
  expect_gt(heading_at, 0L)
  expect_gt(begin_at, 0L)
  expect_lt(heading_at, begin_at)
  expect_lt(subheading_at, begin_at)
  expect_lt(begin_at, caption_at)
  expect_lt(caption_at, table_at)
})

test_that("the Partner report opens the agent table's landscape page after the section", {
  show_all <- as.list(
    stats::setNames(rep(list(TRUE), length(report_tables)),
                    names(report_tables)))
  report <- knit_partner_report(
    withheld_base()$benchmark,
    params = c(show_all, list(includeOutlierInterpretation = FALSE)),
    to = "latex")
  expect_null(report$message)
  text <- report$text
  pages <- landscape_pages(report)
  # The table stands on a landscape page of its own: no landscape page holds
  # the section's heading, the heading and the texts between them stand
  # before the open fence, and the table's markers follow it. The caption
  # and table markers come from the knit harness in that order, so they show
  # chunk order at the knit; the open fence's `\clearpage` is what puts the
  # table, whose caption rides with it, on the landscape page.
  expect_false(any(grepl("### Infectious Agents", pages, fixed = TRUE)))
  expect_true(any(grepl(
    "[table tbl-agent-per-infection-rate:", pages, fixed = TRUE)))
  heading_at <- first_at(text, "\n### Infectious Agents")
  subheading_at <- first_at(text, "\n#### Infectious Agents Detected")
  begin_at <- begin_of_page_with(text, "[table tbl-agent-per-infection-rate:")
  caption_at <- first_at(text, "[caption tbl-agent-per-infection-rate:")
  table_at <- first_at(text, "[table tbl-agent-per-infection-rate:")
  expect_gt(heading_at, 0L)
  expect_gt(begin_at, 0L)
  expect_lt(heading_at, begin_at)
  expect_lt(subheading_at, begin_at)
  expect_lt(begin_at, caption_at)
  expect_lt(caption_at, table_at)
})

test_that("without the texts, the agent table's landscape page has its headings", {
  knit <- list(
    "Reference-Report" = function(params) knit_reference_report(
      withheld_marked_reference(withheld_base(), list()), params = params,
      to = "latex"),
    "Partner-Report" = function(params) knit_partner_report(
      withheld_base()$benchmark, params = params, to = "latex"))
  for (name in names(knit)) {
    for (hidden in list(c("includeIntroductionTexts", "includeMethodsTexts"),
                        "includeIntroductionTexts", "includeMethodsTexts")) {
      info <- paste(name, paste(hidden, collapse = ", "))
      report <- knit[[name]](as.list(stats::setNames(
        rep(FALSE, length(hidden)), hidden)))
      expect_null(report$message, info = info)
      pages <- landscape_pages(report)
      # One page with the table, whichever fence opens it.
      expect_identical(
        sum(grepl("[table tbl-agent-per-infection-rate:", pages,
                  fixed = TRUE)), 1L, info = info)
      expect_identical(count_in(report$text, "\\IAlandscapeBegin"),
                       count_in(report$text, "\\IAlandscapeEnd"), info = info)
      expect_identical(on_one_page(pages, c(
        "\n### Infectious Agents", "\n#### Infectious Agents Detected",
        "[table tbl-agent-per-infection-rate:")), length(hidden) == 2L,
        info = info)
    }
  }
})

# The antibiotic table takes a landscape page only where the intervals of
# its quartiles leave the portrait page no room; the heading rides with the
# table in both turns of that condition.
test_that("the Reference report opens the antibiotic use on its landscape page", {
  slot <- "antibiotic_utilization_table"
  dataset <- withheld_marked_reference(withheld_base(), list())
  dataset[[slot]] <- antibiotic_shape_reference()[[slot]]
  report <- knit_reference_report(
    dataset, preset = "full", to = "latex",
    params = list(includeConfidenceIntervals = "all"))
  expect_null(report$message)
  expect_true(on_one_page(landscape_pages(report), c(
    "### Antibiotic Utilization",
    "[table tbl-antibiotic-utilization:")))
})

test_that("the antibiotic heading stays portrait where its table does", {
  slot <- "antibiotic_utilization_table"
  dataset <- withheld_marked_reference(withheld_base(), list())
  dataset[[slot]] <- antibiotic_shape_reference()[[slot]]
  report <- knit_reference_report(
    dataset, preset = "full", to = "latex",
    params = list(includeConfidenceIntervals = "pooled"))
  expect_null(report$message)
  # The heading stands in the document, just not on a landscape page.
  expect_true(grepl("### Antibiotic Utilization", report$text, fixed = TRUE))
  pages <- landscape_pages(report)
  expect_false(any(grepl("[table tbl-antibiotic-utilization:", pages,
                        fixed = TRUE)))
  expect_false(any(grepl("### Antibiotic Utilization", pages, fixed = TRUE)))
})

test_that("the Partner report opens the antibiotic use on its landscape page", {
  show_all <- as.list(
    stats::setNames(rep(list(TRUE), length(report_tables)),
                    names(report_tables)))
  report <- knit_partner_report(
    withheld_base()$benchmark,
    params = c(show_all, list(includeOutlierInterpretation = FALSE,
                              includeConfidenceIntervals = "all")),
    to = "latex")
  expect_null(report$message)
  expect_true(on_one_page(landscape_pages(report), c(
    "### Antibiotic Utilization",
    "[table tbl-antibiotic-utilization:")))
})

# A table the dataset withholds gives way to a sentence, and neither the
# sentence nor the section's heading takes a landscape page: the fences stay
# silent wherever the table does not print.
test_that("the withheld infectious agents table leaves its heading portrait", {
  slot <- "infectious_agent_detection_rate_per_agent_table"
  dataset <- withheld_marked_reference(
    withheld_base(), list(list(table = slot)))
  report <- knit_reference_report(dataset, preset = "full", to = "latex")
  expect_null(report$message)
  expect_true(grepl("### Infectious Agents", report$text, fixed = TRUE))
  pages <- landscape_pages(report)
  expect_false(any(grepl("[table tbl-agent-per-infection-rate:", pages,
                        fixed = TRUE)))
  expect_false(any(grepl("### Infectious Agents", pages, fixed = TRUE)))
})

# The fences belong to the table: the report that switches the agent table
# off by its parameter must neither open a landscape page nor close one. The
# include of the table file is plain text, taken into the document whole, so
# the chunk of the close fence is knitted even when the parameter suppresses
# the section; only the identical guard on both fences keeps the pair
# together, as an unmatched close fence would close a landscape page the
# render never opened.
test_that("the Partner report opens no landscape page with the agent table switched off", {
  show_all <- as.list(
    stats::setNames(rep(list(TRUE), length(report_tables)),
                    names(report_tables)))
  show_all$includeAgentPerInfectionRateTable <- FALSE
  report <- knit_partner_report(
    withheld_base()$benchmark,
    params = c(show_all, list(includeOutlierInterpretation = FALSE,
                              includeConfidenceIntervals = "pooled")),
    to = "latex")
  expect_null(report$message)
  # Both fences stand in the knitted text when the section is on; with the
  # parameter off neither may stand anywhere in it.
  expect_equal(count_in(report$text, "\\IAlandscapeBegin"), 0)
  expect_equal(count_in(report$text, "\\IAlandscapeEnd"), 0)
  expect_true(grepl("### Infectious Agents", report$text, fixed = TRUE))
  expect_false(any(grepl(
    "### Infectious Agents", landscape_pages(report), fixed = TRUE)))
})

# The three states in which the agent table does not print — switched off,
# withheld whole, or without rows — must open no landscape page from either
# side of the table file, where both fences of the agent table now stand.

test_that("the Reference report opens no landscape page with the agent table switched off", {
  report <- knit_reference_report(
    withheld_marked_reference(withheld_base(), list()),
    preset = "full", to = "latex",
    params = list(includeAgentPerInfectionRateTable = FALSE))
  expect_null(report$message)
  # The table chunk and both of the file's fence chunks read the same
  # parameter: no table and no fence of the agent file stands in the text,
  # while the section itself keeps its heading.
  expect_true(grepl("\n### Infectious Agents", report$text, fixed = TRUE))
  expect_equal(count_in(report$text, "[table tbl-agent-per-infection-rate:"), 0)
  expect_equal(count_in_agent_file(report$text, "\\IAlandscapeBegin"), 0)
})

test_that("the withheld agent table opens no landscape page within its own file", {
  slot <- "infectious_agent_detection_rate_per_agent_table"
  dataset <- withheld_marked_reference(
    withheld_base(), list(list(table = slot)))
  report <- knit_reference_report(dataset, preset = "full", to = "latex")
  expect_null(report$message)
  # The withheld sentence takes the table's place, and no open fence of the
  # file stands around it.
  expect_equal(count_in_agent_file(report$text, "\\IAlandscapeBegin"), 0)
})

test_that("the Partner report opens no landscape page when the department has no agent rows", {
  show_all <- as.list(
    stats::setNames(rep(list(TRUE), length(report_tables)),
                    names(report_tables)))
  benchmark <- withheld_base()$benchmark
  benchmark$infectious_agent_detection_rate_per_agent_table$n_own <- 0
  report <- knit_partner_report(
    benchmark,
    params = c(show_all, list(includeOutlierInterpretation = FALSE)),
    to = "latex")
  expect_null(report$message)
  # The department without rows gives way to the one-cell stand-in the
  # `no_data_table()` helper prints, and no fence of the file opens a
  # landscape page for it. The stand-in is raw LaTeX, not a gt table, so the
  # knit's gt marker of the real table stands absent beside it.
  expect_true(grepl("\n### Infectious Agents", report$text, fixed = TRUE))
  expect_equal(
    count_in_agent_file(
      report$text, "\\begin{longtable}{p{\\dimexpr\\linewidth-2\\tabcolsep\\relax}}"),
    1)
  expect_equal(count_in(report$text, "[table tbl-agent-per-infection-rate:"), 0)
  expect_equal(count_in_agent_file(report$text, "\\IAlandscapeBegin"), 0)
})
