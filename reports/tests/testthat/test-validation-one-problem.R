# A finding of the Validation Report is one problem: one sentence, one
# explanation, and the solutions that the explanation points to. An explanation
# or a solution that no finding of the report needs does not print, and no text
# says what belongs to another problem. These cases hold that for every rule of
# neoipcr and every case of a rule whose findings are different problems, over
# one invented finding each (helper-validation-case-findings.R), by the
# report's own chunks.
#
#   Rscript reports/tests/run-report-tests.R

# The report's functions and its texts in the global environment, where the
# render has them, and its folder as the working directory, while `code` runs.
with_validation_report <- function(code) {
  before <- ls(globalenv())
  findings <- invented_findings()
  sources <- vapply(
    c("_mapping.qmd", "_problem_text.qmd", "_content.qmd"),
    \(file) knitr::purl(report_path("Validation-Report", file), quiet = TRUE,
                        output = tempfile(fileext = ".R")),
    character(1))
  old <- setwd(report_path("Validation-Report"))
  on.exit({
    setwd(old)
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  logDebug <<- function(...) invisible(NULL)
  source("../common/helpers.R")
  source("../common/list-names.R")
  localeObj <<- list(language = "en")
  language <<- "en"
  sR <<- get_string_resources(localeObj)
  list_names <<- list()
  support_email_address <<- "NeoIPC-Support@charite.de"
  for (file in sources[1:2])
    eval(parse(file, encoding = "UTF-8"), envir = globalenv())
  # The reader of a text in the report's language, which an earlier chunk
  # defines.
  localized_text_file <<- function(name) file.path("en", name)
  # What the report prints for some findings, by its own chunk: the numbers of
  # the explanations and of the solutions.
  details_chunk <- {
    lines <- readLines(sources[[3L]], warn = FALSE, encoding = "UTF-8")
    starts <- grep("^## -{4}", lines)
    start <- grep("^## -{4}Write problem details-", lines)
    stopifnot(length(start) == 1L)
    lines[(start + 1L):(min(c(starts[starts > start], length(lines) + 1L)) - 1L)]
  }
  printed <- function(some) {
    problems <<- some
    problem_results <<- some
    text <- paste(capture.output(
      eval(parse(text = details_chunk), envir = globalenv())), collapse = "\n")
    numbers <- function(kind) as.integer(unlist(regmatches(
      text, gregexpr(sprintf("(?<=\\{#sec-%s-)[0-9]+(?=\\})", kind), text,
                     perl = TRUE))))
    list(text = text, details = numbers("problem-details"),
         solutions = numbers("solution"))
  }
  code(findings, printed)
}

label_of <- function(finding)
  paste0("rule ", finding$rule_id,
         if (nzchar(finding$decided_by)) paste0(" (", finding$decided_by, ")"))

test_that("a report with one finding prints the explanation its sentence refers to and no other", {
  with_validation_report(function(findings, printed) {
    expect_setequal(findings$rule_id, neoipcr::validation_rule_ids())
    for (i in seq_len(nrow(findings))) {
      finding <- findings[i, ]
      bullet <- problem_text(finding$rule_id, finding$context[[1]], sR)
      cited <- as.integer(sub("^.*@sec-problem-details-([0-9]+)[^0-9]*$", "\\1", bullet))
      shown <- printed(finding)
      expect_identical(shown$details, cited, label = label_of(finding))
      # And of the solutions, those that the explanation leads to.
      expect_setequal(
        shown$solutions,
        close_solutions(cited_solutions(sprintf("en/_problem_detail_%04d.Rmd", cited))))
    }
  })
})

test_that("a report with every finding prints each explanation once", {
  with_validation_report(function(findings, printed) {
    shown <- printed(findings)
    expect_false(anyDuplicated(shown$details) > 0L)
    expect_false(anyDuplicated(shown$solutions) > 0L)
    # An explanation or a solution that no finding leads to would be a text
    # that nobody reads. The solution of a cancelled enrolment belongs to the
    # list of these enrolments, which is no finding.
    expect_setequal(shown$details, problem_detail_info$id)
    expect_setequal(shown$solutions, setdiff(solution_info$id, 19L))
    expect_setequal(
      shown$details,
      as.integer(gsub("[^0-9]", "", list.files("en", "^_problem_detail_[0-9]+\\.Rmd$"))))
    expect_setequal(
      solution_info$id,
      as.integer(gsub("[^0-9]", "", list.files("en", "^_solution_[0-9]+\\.Rmd$"))))
  })
})

test_that("no explanation and no solution points to an explanation or another text's figure, which the report may not have", {
  # A translation that the localization wrote before its English changed would
  # still hold the old references, so every language in the tree is read.
  languages <- list.files(report_path("Validation-Report"), "^[a-z]{2}$")
  expect_true(all(c("de", "en") %in% languages))
  files <- unlist(lapply(languages, \(language) file.path(
    language, list.files(report_path("Validation-Report", language),
                         "^_(problem_detail|solution)_[0-9]+\\.Rmd$"))))
  for (file in files) {
    text <- readr::read_file(report_path("Validation-Report", file))
    expect_no_match(text, "@sec-problem-details-", fixed = TRUE, info = file)
    named <- function(pattern)
      unique(regmatches(text, gregexpr(pattern, text, perl = TRUE))[[1L]])
    elsewhere <- setdiff(named("(?<=@)fig-[a-z0-9-]+"), named("(?<=\\{#)fig-[a-z0-9-]+"))
    expect_identical(elsewhere, character(0),
                     label = paste0("the figures of other texts that ", file, " points to"))
  }
})

test_that("only findings of the same problem share an explanation", {
  with_validation_report(function(findings, printed) {
    detail_of <- function(rule_id, ...) {
      deciding <- list(...)
      context <- findings$context[findings$rule_id == rule_id]
      hits <- Filter(\(one) all(vapply(
        names(deciding), \(field) identical(one[[field]], deciding[[field]]), NA)), context)
      stopifnot(length(hits) > 0L)
      unique(vapply(hits, \(one) finding_info(rule_id, one)$detail, integer(1)))
    }
    # Too many days of a substance are the same problem in one entry as in
    # several, but another one against the antibiotic days than against the
    # patient days.
    against_antibiotic_days <- detail_of(53L, days = 8L)
    against_patient_days <- detail_of(53L, days = 32L, ab_days = 35L)
    expect_identical(detail_of(62L), against_antibiotic_days)
    expect_identical(detail_of(63L), against_patient_days)
    # Above both, the antibiotic days come first: they bound the substance.
    expect_identical(detail_of(53L, days = 32L, ab_days = 6L), against_antibiotic_days)
    expect_identical(detail_of(53L, days = 32L, ab_days = NA_integer_), against_patient_days)
    # An agent that is missing is another problem than one too many, which a No,
    # a "no follow-up", and a blank have in common.
    expect_length(detail_of(55L, sec_bsi = "0"), 1L)
    expect_identical(detail_of(55L, sec_bsi = "-1"), detail_of(55L, sec_bsi = "0"))
    expect_identical(detail_of(55L, sec_bsi = NA_character_), detail_of(55L, sec_bsi = "0"))
    # A blank answer is a problem of its own where entering it takes more than
    # the answer, since the form changes other values while it is blank.
    special <- list(
      detail_of(74L, count = "ab_days"), detail_of(75L, item = "adm_type"),
      detail_of(75L, item = "end_reason"), detail_of(75L, item = "ssi_infection_type"))
    plain <- c(detail_of(74L, count = "cvc_days"), detail_of(75L, item = "pro_wound_class"))
    expect_length(unique(c(unlist(special), plain)), 6L)
    for (item in c("nec_sec_bsi", "hap_sec_bsi", "ssi_sec_bsi",
                   "hap_microbiological_test_result"))
      expect_identical(detail_of(75L, item = item), special[[4L]], label = item)
    # Otherwise different rules share an explanation only where they check the
    # same thing on different forms or codes.
    same_problem <- list(
      7:11, 12:15, 22:24, c(27L, 31L, 35L, 39L, 41L), c(28L, 32L, 36L, 40L, 42L),
      c(29L, 33L, 37L), c(30L, 34L, 38L), c(53L, 62L), c(53L, 63L))
    shared <- problem_info |>
      dplyr::distinct(.data$id, .data$detail) |>
      dplyr::summarise(rules = list(sort(.data$id)), .by = "detail")
    shared <- shared$rules[lengths(shared$rules) > 1L]
    expect_setequal(shared, lapply(same_problem, as.integer))
  })
})

test_that("each case of a rule has the sentence that the string resources hold for it", {
  with_validation_report(function(findings, printed) {
    for (rule_id in unique(problem_info$id))
      expect_setequal(
        problem_info$sentence[problem_info$id == rule_id],
        validation_rule_template_keys(rule_id))
    for (i in seq_len(nrow(findings))) {
      finding <- findings[i, ]
      bullet <- problem_text(finding$rule_id, finding$context[[1]], sR)
      expect_match(bullet, "^\\* Rule [0-9]+: .+ See @sec-problem-details-[0-9]+\\.$",
                   info = label_of(finding))
      # Every placeholder has a value.
      expect_no_match(bullet, "\\{[a-z_]+\\}", info = label_of(finding))
    }
  })
})
