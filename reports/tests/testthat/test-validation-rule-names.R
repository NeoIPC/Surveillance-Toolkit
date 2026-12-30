# The table of the records that the validation rules flagged names each rule,
# gives its number in parentheses, and links the name to the rule's section on
# the public page of the rules. These tests hold the names against the rules of
# the neoipcr that the reports are tested with, so that no rule comes without
# one; they say what a rule without a name prints, which only a dataset of a
# later neoipcr can hold; and they hold the links to the page as it stood at the
# reports' release.
#
#   Rscript reports/tests/run-report-tests.R

test_that("every validation rule has a name of its own, and no other number has one", {
  for (report in c("Partner-Report", "Reference-Report")) {
    local((function() {
      install_render_setup(report, "none")
      names <- sR$`tbl-validation-summary`$rule_names
      expect_setequal(as.integer(names(names)), neoipcr::validation_rule_ids())
      expect_identical(anyDuplicated(tolower(unlist(names))), 0L)
      expect_true(all(nzchar(trimws(unlist(names)))))
    })())
  }
})

test_that("the table names each rule with its number, and one it does not know by its number", {
  unknown <- max(neoipcr::validation_rule_ids()) + 1L
  summary <- tibble::tibble(
    rule_id = c(49L, unknown, 3L, NA, NA, NA),
    record_kind = factor(c("events", "events", "enrollments",
                           "patients", "enrollments", "events")),
    n_removed = c(9L, 1L, 2L, 3L, 2L, 10L), n_exempted = 0L, n_warned = 0L)
  latex <- html <- word <- NULL
  local((function() {
    install_render_setup("Reference-Report", "none")
    table <- format_validation_summary_table(list(summary), sR)
    latex <<- as.character(gt::as_latex(table))
    word <<- as.character(gt::as_word(table))
    html <<- as.character(gt::as_raw_html(table, inline_css = FALSE))
  })())
  # Every name is a link, so it keeps the colour of the text. The number never
  # stands on a line by itself, so the space before it does not break.
  linked <- c("3" = "Two different admission dates\u00a0(3)",
              "49" = "Infection repeated within 14 days\u00a0(49)")
  for (rule in names(linked)) {
    page <- "docs/validation-rules.md"
    expect_match(latex, fixed = TRUE, paste0(
      page, "\\#rule-", rule, "}{\\normalcolor ", linked[[rule]], "} & "))
    expect_match(html, fixed = TRUE, paste0(
      page, "#rule-", rule, "\" style=\"color: inherit;\">", linked[[rule]],
      "</a>"))
  }
  # In Word, the link is a field, whose text stands after its address.
  fields <- strsplit(word, "fldCharType=\"begin\"", fixed = TRUE)[[1L]][-1L]
  expect_length(fields, length(linked))
  for (i in seq_along(linked)) {
    expect_match(fields[[i]], fixed = TRUE, paste0(
      "docs/validation-rules.md#rule-", names(linked)[[i]], "\" </w:instrText>"))
    expect_match(fields[[i]], paste0(
      "fldCharType=\"separate\".*<w:t[^>]*>", gsub("([()])", "\\\\\\1", linked[[i]]),
      "</w:t>.*fldCharType=\"end\""))
  }
  # Neither a rule without a name nor a total has a section on the page.
  expect_match(latex, paste0("\nRule\u00a0", unknown, " & "), fixed = TRUE)
  expect_match(latex, "All rules – Patient records", fixed = TRUE)
  for (text in list(latex, html, word))
    expect_length(gregexpr("validation-rules.md", text, fixed = TRUE)[[1L]], 2L)
})

test_that("the names have the room that the counts beside them leave", {
  summary <- tibble::tibble(
    rule_id = c(49L, NA), record_kind = factor(c("events", "patients")),
    n_removed = 2L, n_exempted = 1L, n_warned = 1L)
  stub_widths <- function(sR) vapply(
    list(list(summary), list(Own = summary, Reference = summary)),
    function(summaries) {
      head <- format_validation_summary_table(summaries, sR)$`_boxhead`
      unlist(head$column_width[head$type == "stub"])
    }, character(1L))
  widths <- long <- NULL
  local((function() {
    install_render_setup("Partner-Report", "none")
    widths <<- stub_widths(sR)
    # The heads of the German report: 14, 9, and 9 letters.
    sR$`tbl-validation-summary`$removed <- "Ausgeschlossen"
    sR$`tbl-validation-summary`$exempted <- "Ausnahmen"
    sR$`tbl-validation-summary`$warned <- "Warnungen"
    long <<- stub_widths(sR)
  })())
  expect_identical(widths, c("51%", "24%"))
  # Beside six such counts the names keep what their longest word needs.
  expect_identical(long, c("43%", "18%"))
})

test_that("the reports set the columns of the table closer together in the PDF alone", {
  old_to <- knitr::opts_knit$get("rmarkdown.pandoc.to")
  on.exit(knitr::opts_knit$set(rmarkdown.pandoc.to = old_to))
  table <- gt::tab_options(gt::gt(data.frame(a = 1L, b = 2L)),
                           latex.use_longtable = TRUE)
  knitr::opts_knit$set(rmarkdown.pandoc.to = "html")
  expect_identical(narrow_column_gaps(table), table)
  knitr::opts_knit$set(rmarkdown.pandoc.to = "latex")
  as_gt_prints <- gt::as_latex(table)
  narrow <- narrow_column_gaps(table)
  # What gt hands to knitr, the LaTeX packages that the table needs included,
  # with the gap set inside the group that ends behind the table.
  expect_identical(attributes(narrow), attributes(as_gt_prints))
  parts <- strsplit(as.character(narrow), "\\setlength{\\tabcolsep}{3pt}\n",
                    fixed = TRUE)[[1L]]
  expect_length(parts, 2L)
  expect_identical(paste(parts, collapse = ""), as.character(as_gt_prints))
  expect_match(parts[[1L]], "^\\\\begingroup")
  expect_match(parts[[2L]], "^\\\\begin\\{longtable.*\\\\endgroup\\s*$")
  for (report in c("Partner-Report", "Reference-Report")) {
    chunk <- readLines(report_path(report, "tables", "_tbl-validation-summary.qmd"))
    expect_true(any(grepl("narrow_column_gaps(gt_explain_abbreviations(", chunk,
                          fixed = TRUE)), info = report)
  }
})

test_that("the table may divide above each rule but the first two, and above no total, in the PDF alone", {
  summary <- function(rules) tibble::tibble(
    rule_id = c(rules, NA, NA),
    record_kind = factor(c(rep("events", length(rules)), "patients", "events")),
    n_removed = 1L, n_exempted = 0L, n_warned = 0L)
  old_to <- knitr::opts_knit$get("rmarkdown.pandoc.to")
  on.exit(knitr::opts_knit$set(rmarkdown.pandoc.to = old_to))
  latex_rows <- function(rules) {
    text <- NULL
    local((function() {
      install_render_setup("Reference-Report", "none")
      knitr::opts_knit$set(rmarkdown.pandoc.to = "latex")
      text <<- as.character(gt::as_latex(
        format_validation_summary_table(list(summary(rules)), sR)))
    })())
    lines <- strsplit(sub("^.*\\\\endhead", "", text), "\n", fixed = TRUE)[[1L]]
    grep("&.*\\\\\\\\ *$", lines, value = TRUE)
  }
  # The word that keep-tables-whole.lua looks for.
  apart <- function(rules) grepl("\\neoipcapart{}", latex_rows(rules), fixed = TRUE)
  expect_identical(apart(c(3L, 20L, 49L, 52L)),
                   c(FALSE, FALSE, TRUE, TRUE, FALSE, FALSE))
  expect_identical(apart(c(3L, 20L)), rep(FALSE, 4L))
  filter <- readLines(report_path("filters", "keep-tables-whole.lua"))
  expect_true(any(grepl('APART = "\\\\neoipcapart"', filter, fixed = TRUE)))
  # No other output of the report has the word.
  local((function() {
    install_render_setup("Reference-Report", "none")
    knitr::opts_knit$set(rmarkdown.pandoc.to = "html")
    table <- format_validation_summary_table(list(summary(c(3L, 20L, 49L))), sR)
    expect_length(table$`_transforms`, 0L)
  })())
})

test_that("a rule's address is its section on the page, in the state of the sources", {
  unknown <- max(neoipcr::validation_rule_ids()) + 1L
  urls <- NULL
  local((function() {
    install_render_setup("Reference-Report", "none")
    urls <<- validation_rule_urls(c(49L, unknown), sR, ref = "reports-v1.2.3")
  })())
  expect_identical(urls, c(
    paste0("https://github.com/NeoIPC/Surveillance-Toolkit/blob/reports-v1.2.3",
           "/docs/validation-rules.md#rule-49"), NA))
})

test_that("the sources go by their release's tag only where they are that release", {
  ref <- NULL
  of_sources <- function(version = NULL, changelog = NULL) {
    dir <- withr::local_tempdir()
    if (!is.null(version)) writeLines(version, file.path(dir, "VERSION"))
    if (!is.null(changelog))
      writeLines(changelog, file.path(dir, "CHANGELOG.md"))
    local((function() {
      install_render_setup("Reference-Report", "none")
      ref <<- report_sources_ref(dir)
    })())
    ref
  }
  log <- function(...) c("# Changelog", "", ..., "## [1.2.3] - 2026-01-01", "",
                         "### Added", "", "- A change.")
  expect_identical(of_sources("1.2.3", log("## [Unreleased]", "")),
                   "reports-v1.2.3")
  # Between two releases, VERSION still names the last one.
  expect_identical(
    of_sources("1.2.3", log("## [Unreleased]", "", "### Fixed", "", "- One.", "")),
    "main")
  # A changelog without the section, or a copy without one of the files, does
  # not say that the sources are a release.
  expect_identical(of_sources("1.2.3", log()), "main")
  expect_identical(of_sources("1.2.3"), "main")
  expect_identical(of_sources(NULL, log("## [Unreleased]", "")), "main")
})
