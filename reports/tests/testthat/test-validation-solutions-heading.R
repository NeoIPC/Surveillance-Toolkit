# The Validation Report's assembler prints the problem details a run raised
# and then the solutions those details cite. A problem whose detail cites no
# solution (the mapping's empty `usedSolutions` rows stand for it) must not
# leave the Solutions heading and its lead-in over an empty section. These
# cases evaluate the assembler's own asis chunks: the catalogues come from
# the report's _mapping.qmd, the texts from its language directory, and the
# raised problems stand in for what neoipcr::validate() answers a render —
# the chunks compute the displayed details and the closed solutions
# themselves, over the real catalogues.

# Runs `code` in the report's directory with the mapping's catalogues and
# functions in place, and leaves the global environment as it was.
with_mapping <- function(code) {
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  }, add = TRUE)
  # The paths are read before the directory is entered: report_path is
  # relative to the tests directory, as everywhere in the harness.
  report_dir <- report_path("Validation-Report")
  mapping <- knitr::purl(file.path(report_dir, "_mapping.qmd"), quiet = TRUE,
                         output = tempfile(fileext = ".R"))
  content <- knitr::purl(file.path(report_dir, "_content.qmd"), quiet = TRUE,
                         output = tempfile(fileext = ".R"))
  old <- setwd(report_dir)
  on.exit(setwd(old), add = TRUE)
  logDebug <<- function(...) invisible(NULL)
  suppressMessages(source("../common/helpers.R"))
  localeObj <<- list(language = "en")
  sR <<- get_string_resources(localeObj)
  language <<- "en"
  support_email_address <<- "NeoIPC-Support@charite.de"
  records_exempted <<- FALSE
  warning_rule_ids <<- integer()
  suppressWarnings(suppressMessages(
    eval(parse(mapping, encoding = "UTF-8"), envir = globalenv())))
  code(content)
}

validation_section <- function(problem_ids) with_mapping(function(content) {
  problems <<- dplyr::tibble(rule_id = as.integer(problem_ids))
  report_problems <<- sort(unique(problems$rule_id))
  lines <- readLines(content, warn = FALSE)
  sep <- grep("^## -{4}", lines)
  ends <- c(sep[-1L], length(lines) + 1L)
  # The chunks carry their labels inline (`{r Write problems intro}`), which
  # purl moves into the separator heading rather than a `#| label:` line.
  chunk_labels <- sub("-+$", "", substring(lines[sep], 8L))
  region_of <- function(label) {
    hit <- which(chunk_labels == label)
    if (length(hit) != 1L) {
      rlang::abort(paste0("_content.qmd holds no labelled chunk `", label,
                         "` for the harness to evaluate."))
    }
    lines[(sep[[hit]] + 1L):(ends[[hit]] - 1L)]
  }
  suppressWarnings(suppressMessages(capture.output({
    eval(parse(text = paste(region_of("Write problems intro"),
                            collapse = "\n")), envir = globalenv())
    eval(parse(text = paste(region_of("Write problem details"),
                            collapse = "\n")), envir = globalenv())
  })))
})

test_that("a problem prints the solutions its text leads to and no other", {
  # The mapping lists by hand what the texts cite. A solution listed beyond
  # that, the deletion of a patient record at worst, prints beside a problem
  # that nothing solves by it.
  with_mapping(function(content) {
    for (id in problem_detail_info$id) {
      text <- readr::read_file(sprintf("en/_problem_detail_%04d.Rmd", id))
      cited <- regmatches(text, gregexpr("@sec-solution-[0-9]+", text))[[1L]]
      listed <- problem_detail_info$usedSolutions[[match(id, problem_detail_info$id)]]
      expect_setequal(
        close_solutions(listed),
        close_solutions(as.integer(sub("@sec-solution-", "", cited, fixed = TRUE))))
    }
  })
})

test_that("a raised problem whose detail cites no solution prints no Solutions heading", {
  section <- validation_section(20L)
  expect_true(any(grepl(
    "^### The Manually Entered Infectious Agent Cannot Be Assigned", section)))
  expect_false(any(grepl("^## Solutions", section)))
  expect_false(any(grepl(
    "Since the NeoIPC Surveillance currently uses the Tracker Capture App",
    section, fixed = TRUE)))
  # Nothing stands after the detail: neither the solutions' page break nor
  # their heading. Page breaks before it (the section's and the problems
  # introduction's own) are not this defect's shape.
  detail_at <- max(grep("^### The Manually Entered Infectious Agent", section))
  expect_false(any(grepl("\\newpage",
                         section[detail_at:length(section)], fixed = TRUE)))
})

test_that("the second detail citing no solution prints no Solutions heading either", {
  section <- validation_section(26L)
  expect_true(any(grepl(
    "^### The Patient Record Has a Completed Enrolment but no Admission Form",
    section)))
  expect_false(any(grepl("^## Solutions", section)))
  detail_at <- max(grep("^### The Patient Record Has a Completed Enrolment",
                        section))
  expect_false(any(grepl("\\newpage",
                         section[detail_at:length(section)], fixed = TRUE)))
})

test_that("the third detail citing no solution prints no Solutions heading either", {
  section <- validation_section(64L)
  expect_true(any(grepl(
    "^### A Record Stands Under a Department Other Than Its Stay's",
    section)))
  expect_false(any(grepl("^## Solutions", section)))
  detail_at <- max(grep("^### A Record Stands Under a Department", section))
  expect_false(any(grepl("\\newpage",
                         section[detail_at:length(section)], fixed = TRUE)))
})

test_that("raised problems with solutions still print the section and its texts", {
  section <- validation_section(1L)
  expect_true(any(grepl(
    "^### The Patient Record Does Not Have an Enrolment", section)))
  expect_true(any(grepl("^## Solutions", section)))
  expect_true(any(grepl(
    "Since the NeoIPC Surveillance currently uses the Tracker Capture App",
    section, fixed = TRUE)))
  expect_true(any(grepl(
    "^### Opening the Tracked Entity Instance Dashboard of a Patient Record",
    section)))
})

test_that("the details chunk prints exactly what selected_details() selects, in order", {
  # Two rules at once, one whose details cite solutions and one whose detail
  # cites none: the printed anchors must be the selection of both, in the
  # tables' orders — none dropped because a second rule joined the selection,
  # none borrowed from a rule outside it. A second print of one file, which
  # unique() would hide, fails the length.
  rules <- c(1L, 20L)
  section <- validation_section(rules)
  with_mapping(function(content) {
    anchors <- function(kind)
      as.integer(unlist(regmatches(
        section, gregexpr(sprintf("(?<=\\{#sec-%s-)[0-9]+(?=\\})", kind),
                         section, perl = TRUE))))
    selected <- selected_details(sort(unique(rules)))
    expect_identical(anchors("problem-details"), selected$id)
    solution_ids <- close_solutions(unlist(selected$usedSolutions))
    expect_identical(
      anchors("solution"),
      solution_info |>
        dplyr::filter(id %in% solution_ids) |>
        dplyr::arrange(sortOrder) |>
        dplyr::pull(id))
  })
})
