# Each report's setup reads the decimal mark of its language, or language and
# territory, and hands gt no locale, which would put the locale's own marks
# over the tables'. The setups are render machinery and no test sources them
# whole, so the block is read out of each setup file and evaluated against
# synthetic locales — which pins the block the render runs, not a restatement
# of it.
#
#   Rscript reports/tests/run-report-tests.R

if (!requireNamespace("gt", quietly = TRUE)) {
  rlang::abort("gt is required to read a language's decimal mark")
}

# The block from the territory branch to the decimal mark.
locale_block <- function(report) {
  lines <- readLines(report_path(report, "_setup.qmd"), encoding = "UTF-8")
  start <- grep("^if\\(is\\.null\\(localeObj\\$territory\\)\\)\\{", lines)
  end <- grep("^sR\\$decimal_mark <- table_decimal_mark\\(locale_gt\\)$", lines)
  expect_identical(length(start), 1L)
  expect_identical(length(end), 1L)
  paste(lines[start:end], collapse = "\n")
}

# The decimal mark the block reads, and the locale that gt's option holds
# after it.
after_block <- function(block, localeObj) {
  withr::local_options(gt.locale = NULL)
  e <- new.env(parent = globalenv())
  source(report_path("common", "helpers.R"), local = e)
  e$get_string_resources <- function(x) list()
  e$localeObj <- localeObj
  eval(parse(text = block), envir = e)
  list(mark = e$sR$decimal_mark, option = getOption("gt.locale"))
}

for (report in c("Reference-Report", "Partner-Report")) {
  test_that(paste("the setup of the", report, "reads the language's decimal mark and hands gt no locale"), {
    block <- locale_block(report)
    marks <- list(
      list(localeObj = list(language = "en", territory = NULL), mark = "."),
      list(localeObj = list(language = "de", territory = NULL), mark = ","),
      list(localeObj = list(language = "es", territory = "ES"), mark = ","),
      list(localeObj = list(language = "es", territory = "MX"), mark = "."))
    for (case in marks) {
      after <- after_block(block, case$localeObj)
      expect_identical(after$mark, case$mark)
      expect_null(after$option)
    }
  })
}
