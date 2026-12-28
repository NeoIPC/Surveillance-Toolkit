# A table that runs over a page in the PDF repeats its column heads there. gt
# writes such a table as a longtable and repeats the heads only when asked to,
# so every table that takes the first option takes the second.

# The calls to gt's `tab_options()` that a piece of code asks for a longtable
# with, wherever they stand in it.
longtable_options <- function(code) {
  found <- list()
  walk <- function(node) {
    if (is.call(node)) {
      if ("latex.use_longtable" %in% names(node)) {
        found[[length(found) + 1L]] <<- as.list(node)
      }
      for (part in as.list(node)) if (!missing(part)) walk(part)
    }
  }
  for (expression in as.list(code)) walk(expression)
  found
}

report_code <- function(path) {
  if (endsWith(path, ".R")) return(parse(path, encoding = "UTF-8"))
  purled <- withr::local_tempfile(fileext = ".R")
  knitr::purl(path, output = purled, quiet = TRUE)
  parse(purled, encoding = "UTF-8")
}

test_that("every table of both reports repeats its column heads on each of its pages", {
  # A chunk that a parameter of the report switches off would be read as a
  # comment; without a value, none is.
  assign("params", list(), envir = globalenv())
  withr::defer(rm("params", envir = globalenv()))
  files <- unlist(lapply(c("Partner-Report", "Reference-Report"), \(report) {
    list.files(report_path(report, "tables"), pattern = "^_tbl-.*\\.qmd$",
               full.names = TRUE)
  }))
  # These two print a table that helpers.R builds.
  shared <- grepl("-(validation|reconciliation)-summary[.]qmd$", files)
  expect_identical(sum(shared), 4L)
  # These two run the chunks of the table of the reporting groups again.
  again <- grepl("-infectious-agent-species[.]qmd$", files)
  expect_identical(sum(again), 2L)
  files <- c(files[!shared & !again], report_path("common", "helpers.R"))
  for (file in files) {
    options <- longtable_options(report_code(file))
    expect_length(options, if (endsWith(file, "helpers.R")) 2L else 1L)
    for (option in options) {
      expect_true(isTRUE(option$latex.header_repeat), info = file)
    }
  }
})
