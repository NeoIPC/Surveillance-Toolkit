# Many comments of the reports and their tests say which function of neoipcr
# holds the rule they follow, since the reports restate rules that the engine
# does not export. They name the function and its file, as in
# "`withhold_cells()` in neoipcr's R/calc-api.R". A line number would move with
# every change of the engine and then point at another function without anyone
# noticing, while a function that is gone or renamed turns this file red.

if (!requireNamespace("neoipcr", quietly = TRUE)) {
  rlang::abort(
    paste0("neoipcr is required to look the cited functions up; the setup ",
           "action .github/actions/setup-r installs the commit named in ",
           "reports/tests/fixtures/neoipcr-commit"),
    class = "neoipc_test_package_missing")
}

# The comments of every source file of the reports and of the scripts, each
# run of comment lines as one text, so that a citation can stand across lines.
comment_texts <- function() {
  files <- unlist(lapply(
    c(report_path("."), report_path("..", "scripts")), list.files,
    pattern = "[.](R|qmd|Rmd|ps1)$", recursive = TRUE, full.names = TRUE))
  unlist(lapply(files, function(file) {
    lines <- readLines(file, warn = FALSE, encoding = "UTF-8")
    is_comment <- grepl("^\\s*#", lines)
    runs <- cumsum(c(TRUE, diff(is_comment) != 0L))
    texts <- vapply(split(sub("^\\s*#+['|]?\\s*", "", lines), runs), paste,
                    character(1), collapse = " ")
    texts <- texts[vapply(split(is_comment, runs), `[[`, logical(1), 1L)]
    stats::setNames(texts, rep(basename(file), length(texts)))
  }))
}

test_that("no comment cites neoipcr by line", {
  by_line <- grep("R/[A-Za-z0-9_-]+[.]R(:[0-9]|,? lines? [0-9])",
                  comment_texts())
  expect_identical(unique(names(comment_texts())[by_line]), character(0))
})

# Whether the function stands in the file that the comment names is left open:
# an installed package does not say.
test_that("every function that a comment cites exists in neoipcr", {
  name <- "`[.A-Za-z][A-Za-z0-9._]*(?:[(][)])?`"
  between <- "(?:,? and |, | |; )"
  # The names stand before the package and the file, one or several joined by
  # commas or "and", with "in", "both in", or an opening parenthesis between,
  # or they stand between the package and the file: "neoipcr's", the names,
  # "in its", the file.
  before <- paste0(
    "(?:", name, between, "*)+[ ,(]*(?:(?:both|all three|all) )?(?:in )?",
    "neoipcr's R/[a-z]")
  after <- paste0("neoipcr's (?:", name, between, "*)+[ (]*(?:in )?(?:its )?",
                  "R/[a-z]")
  texts <- comment_texts()
  cited <- unlist(lapply(c(before, after), function(pattern) {
    regmatches(texts, gregexpr(pattern, texts, perl = TRUE))
  }))
  # The reading finds the citations at all.
  expect_gt(length(cited), 60L)
  names <- unique(gsub("[`()]", "", unlist(
    regmatches(cited, gregexpr(name, cited, perl = TRUE)))))
  held <- ls(asNamespace("neoipcr"), all.names = TRUE)
  expect_identical(setdiff(names, held), character(0))
})
