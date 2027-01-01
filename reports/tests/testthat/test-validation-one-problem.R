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
      # Whatever the printed texts refer to is printed with them.
      referred <- regmatches(shown$text, gregexpr("(?<=@sec-solution-)[0-9]+", shown$text, perl = TRUE))
      expect_identical(setdiff(as.integer(unlist(referred)), shown$solutions), integer(0),
                       label = paste("what is missing for", label_of(finding)))
    }
  })
})

# What the explanation of each rule's finding is about: a phrase of its title,
# and for a rule whose findings are different problems the finding it belongs
# to. Written by hand from what the rules check, and not read from the mapping,
# which would repeat its faults: two explanations exchanged there are an error
# that nothing else shows.
expected_titles <- function() tibble::tribble(
  ~rule_id, ~when, ~phrase,
  1L, NULL, "Does Not Have an Enrolment",
  2L, NULL, "the Enrolment Is Still Active",
  3L, NULL, "Admission Form Differs From the Admission Date in the Enrolment",
  4L, NULL, "End of the Surveillance Is Earlier Than the Date of Admission",
  5L, NULL, "Admission Form Is Not Completed",
  6L, NULL, "the Surveillance End Form Is Not Completed",
  7L, NULL, "an Event Form Is Not Completed",
  8L, NULL, "an Event Form Is Not Completed",
  9L, NULL, "an Event Form Is Not Completed",
  10L, NULL, "an Event Form Is Not Completed",
  11L, NULL, "an Event Form Is Not Completed",
  12L, NULL, "Not Within the Time Frame of a Documented Admission",
  13L, NULL, "Not Within the Time Frame of a Documented Admission",
  14L, NULL, "Not Within the Time Frame of a Documented Admission",
  15L, NULL, "Not Within the Time Frame of a Documented Admission",
  17L, NULL, "Overlaps With That of Another Enrolment",
  18L, \(x) is.na(x$patient_days), "Number of Patient Days Is Missing",
  18L, \(x) !is.na(x$patient_days), "Patient Days Does Not Match",
  19L, NULL, "Did Not Occur During the Follow-Up Period",
  20L, \(x) x$name %in% c(NA, " "), "Name of an Infectious Agent Is Missing",
  20L, \(x) !x$name %in% c(NA, " "), "Infectious Agent Cannot Be Assigned",
  21L, NULL, "Less Than the Total Number of Antibiotic Days",
  22L, NULL, "Invalid ICHI Code",
  23L, NULL, "Invalid ICHI Code",
  24L, NULL, "Invalid ICHI Code",
  25L, NULL, "no Surveillance End Form",
  26L, NULL, "no Admission Form",
  27L, NULL, "Day of Life Stored in the Form",
  28L, NULL, "Day of Occurrence After Admission Stored in the Form",
  29L, NULL, "First Three Days of Life",
  30L, NULL, "Before the Third Day of the Stay",
  31L, NULL, "Day of Life Stored in the Form",
  32L, NULL, "Day of Occurrence After Admission Stored in the Form",
  33L, NULL, "First Three Days of Life",
  34L, NULL, "Before the Third Day of the Stay",
  35L, NULL, "Day of Life Stored in the Form",
  36L, NULL, "Day of Occurrence After Admission Stored in the Form",
  37L, NULL, "First Three Days of Life",
  38L, NULL, "Before the Third Day of the Stay",
  39L, NULL, "Day of Life Stored in the Form",
  40L, NULL, "Day of Occurrence After Admission Stored in the Form",
  41L, NULL, "Day of Life Stored in the Form",
  42L, NULL, "Day of Occurrence After Admission Stored in the Form",
  43L, NULL, "More Than 120 Days and Has No Surveillance End Form",
  44L, NULL, "More Than 120 Days and Its Surveillance End Form Is Not Completed",
  45L, NULL, "After Day of Life 120",
  46L, NULL, "Day of Life at Admission Is Missing or Implausible",
  47L, NULL, "A Later Enrolment Is Recorded as an Admission From the Delivery Room",
  48L, NULL, "Recorded Death",
  49L, NULL, "Recorded Again Within 14 Days",
  50L, NULL, "Device-Associated but the Enrolment Has No Days of That Device",
  51L, NULL, "Day Count Exceeds the Number of Patient Days",
  52L, \(x) is.na(x$substance_code), "Entry Has No Substance",
  52L, \(x) !is.na(x$substance_code), "Entry Has No Days",
  53L, \(x) x$ab_days %in% 0L, "Although the Antibiotic Days Are 0",
  53L, \(x) x$ab_days %in% 6L, "Entry Has More Days Than the Antibiotic Days",
  53L, \(x) x$ab_days %in% c(35L, NA), "Entry Has More Days Than the Patient Days",
  54L, NULL, "Recorded in Two Entries",
  55L, \(x) x$sec_bsi %in% "1", "No Infectious Agent Is Recorded",
  55L, \(x) x$sec_bsi %in% c("0", "-1"), "That the Form Does Not Confirm",
  55L, \(x) is.na(x$sec_bsi), "An Answer Is Missing on Which the Infectious Agents Depend",
  56L, NULL, "Fewer Than Two Infants",
  57L, NULL, "Neither a Birth Weight Nor a Gestational Age",
  58L, NULL, "Gestational Age Is Recorded in a Format",
  59L, NULL, "Definition of Clinical Sepsis",
  60L, NULL, "Necrotizing Enterocolitis Form Meets Neither Definition",
  61L, NULL, "Does Not Meet the Definition of the Type It Records",
  62L, \(x) x$ab_days == 0L, "Although the Antibiotic Days Are 0",
  62L, \(x) x$ab_days > 0L, "Together Have More Days Than the Antibiotic Days",
  63L, NULL, "Together Have More Days Than the Patient Days",
  64L, NULL, "A Form Belongs to Another Department",
  65L, NULL, "The Patient Record Belongs to a Department",
  66L, NULL, "Wound Class",
  67L, NULL, "Code of the Operation Itself Is Missing",
  68L, NULL, "Does Not Tell Us Which Kind of Operation",
  69L, NULL, "Percutaneous Drainage",
  70L, NULL, "An Earlier Operation",
  71L, NULL, "Several Operations on the Same Day",
  72L, NULL, "Cannot Be Assigned to an Operation",
  73L, NULL, "The Birth Weight Is Missing",
  74L, \(x) x$count == "ab_days", "The Antibiotic Days Are Missing",
  74L, \(x) x$count != "ab_days", "A Number of Days Is Missing",
  75L, \(x) x$item == "adm_type", "Admission Type Is Missing",
  75L, \(x) x$item == "end_reason", "Reason for the End of the Surveillance Is Missing",
  75L, \(x) x$item == "pro_main_procedure_code", "Main Procedure Code Is Missing",
  75L, \(x) x$item == "ssi_infection_type", "Type of the Surgical Site Infection Is Missing",
  75L, \(x) x$item %in% c("nec_sec_bsi", "hap_sec_bsi", "ssi_sec_bsi",
                          "hap_microbiological_test_result"),
    "An Answer Is Missing on Which the Infectious Agents Depend",
  75L, \(x) x$item %in% c("pro_wound_class", "pro_implant", "pro_primary_closure",
                          "pro_revision_procedure", "bsi_dev_ass", "hap_dev_ass",
                          "ssi_infection_present"),
    "A Compulsory Answer Is Missing")

# What the sentence of each rule's finding says, in the same way: a phrase that
# no other sentence holds, where " ... " stands for what the finding fills in.
# Two sentences exchanged in the string resources or in the mapping are an
# error that the explanation beside them does not show.
expected_sentences <- function() tibble::tribble(
  ~rule_id, ~when, ~phrase,
  1L, NULL, "does not have an enrolment",
  2L, NULL, "the enrolment is still active",
  3L, NULL, "differs from the admission date in the enrolment",
  4L, NULL, "is earlier than the date of admission on the admission form",
  5L, NULL, "admission form is not completed",
  6L, NULL, "a completed enrolment but the surveillance end form is not completed",
  7L, NULL, "but a sepsis form is not completed",
  8L, NULL, "but a necrotizing enterocolitis form is not completed",
  9L, NULL, "but a pneumonia form is not completed",
  10L, NULL, "but a surgical procedure form is not completed",
  11L, NULL, "but a surgical site infection form is not completed",
  12L, NULL, "contains a sepsis form with an infection date",
  13L, NULL, "contains a necrotizing enterocolitis form with an infection date",
  14L, NULL, "contains a pneumonia form with an infection date",
  15L, NULL, "contains a surgical procedure form with a procedure date",
  17L, NULL, "overlaps with that of another enrolment",
  18L, \(x) is.na(x$patient_days), "is missing from the surveillance end form",
  18L, \(x) !is.na(x$patient_days), "The number of patient days ... does not match the calculated value",
  19L, NULL, "did not occur during the follow-up period",
  20L, \(x) x$name %in% c(NA, " ") && !x$secondary_bsi,
    "Infectious agent 1 is recorded as 'Not listed', but its name is missing",
  20L, \(x) x$name %in% c(NA, " ") && x$secondary_bsi,
    "causing a secondary bloodstream infection is recorded as 'Not listed', but its name is missing",
  20L, \(x) !x$name %in% c(NA, " ") && !x$secondary_bsi, "manually entered as infectious agent 1 (",
  20L, \(x) !x$name %in% c(NA, " ") && x$secondary_bsi,
    "manually entered as infectious agent 1 causing a secondary bloodstream infection (",
  21L, NULL, "is less than the total number of antibiotic days",
  22L, NULL, "as the main procedure code",
  23L, NULL, "as the first side procedure code",
  24L, NULL, "as the second side procedure code",
  25L, NULL, "but no surveillance end form",
  26L, NULL, "but no admission form",
  27L, NULL, "day of life stored in the sepsis form",
  28L, NULL, "after admission stored in the sepsis form",
  29L, NULL, "The sepsis occurred on day of life",
  30L, NULL, "The sepsis occurred on day ... of the stay",
  31L, NULL, "day of life stored in the pneumonia form",
  32L, NULL, "after admission stored in the pneumonia form",
  33L, NULL, "The pneumonia occurred on day of life",
  34L, NULL, "The pneumonia occurred on day ... of the stay",
  35L, NULL, "day of life stored in the necrotizing enterocolitis form",
  36L, NULL, "after admission stored in the necrotizing enterocolitis form",
  37L, NULL, "The necrotizing enterocolitis occurred on day of life",
  38L, NULL, "The necrotizing enterocolitis occurred on day ... of the stay",
  39L, NULL, "day of life stored in the surgical procedure form",
  40L, NULL, "after admission stored in the surgical procedure form",
  41L, NULL, "day of life stored in the surgical site infection form",
  42L, NULL, "after admission stored in the surgical site infection form",
  43L, NULL, "and has no surveillance end form",
  44L, NULL, "and its surveillance end form is not completed",
  45L, NULL, "after day of life 120",
  46L, NULL, "records a transfer or readmission after the day of birth",
  47L, NULL, "but the patient has an earlier enrolment dated",
  48L, NULL, "death was recorded on",
  49L, NULL, "lie fewer than the 14 days",
  50L, NULL, "-associated, but the ... days on the enrolment's surveillance end form",
  51L, NULL, "exceeds the number of patient days",
  52L, \(x) is.na(x$substance_code), "has days ... but no substance",
  52L, \(x) !is.na(x$substance_code), "has no days",
  53L, \(x) x$ab_days %in% c(0L, 6L), "has more days ... than the antibiotic days",
  53L, \(x) x$ab_days %in% c(35L, NA), "has more days ... than the patient days",
  54L, NULL, "is recorded in entry ... and in entry",
  55L, \(x) x$sec_bsi %in% "1", "but no infectious agent is recorded for it",
  55L, \(x) x$sec_bsi %in% c("0", "-1"), "the question about it is answered with",
  55L, \(x) is.na(x$sec_bsi), "the question about it is not answered",
  56L, NULL, "recorded as part of a multiple birth",
  57L, NULL, "holds neither a birth weight nor a gestational age",
  58L, NULL, "not in the format the registration form requires",
  59L, NULL, "The completed sepsis form meets neither",
  60L, NULL, "on the completed necrotizing enterocolitis form meet neither",
  61L, NULL, "do not meet the definition of the type of infection it records",
  62L, NULL, "together have more days ... than the antibiotic days",
  63L, NULL, "together have more days ... than the patient days",
  64L, NULL, "The form belongs to another department",
  65L, NULL, "belongs to a department in which the patient is not enrolled",
  66L, NULL, "is recorded with wound class I",
  67L, NULL, "only says how the site of the operation was reached",
  68L, NULL, "does not tell us which kind of operation was done",
  69L, NULL, "holds the code of a percutaneous drainage",
  70L, NULL, "could also have been caused by an earlier operation",
  71L, NULL, "Several operations on the same day could have caused",
  72L, NULL, "cannot be assigned to an operation",
  73L, NULL, "does not hold a birth weight",
  74L, NULL, "does not state the number of",
  75L, NULL, "The completed form leaves the field")

# The number of the one line of such a table that a finding belongs to.
line_for <- function(expected, finding) {
  fits <- Filter(
    \(line) is.null(expected$when[[line]]) || all(expected$when[[line]](finding$context[[1]])),
    which(expected$rule_id == finding$rule_id))
  expect_identical(length(fits), 1L, label = paste("the lines for", label_of(finding)))
  fits
}

test_that("each finding is told in the sentence of its own problem", {
  with_validation_report(function(findings, printed) {
    expected <- expected_sentences()
    phrases <- unique(expected$phrase)
    patterns <- paste0("\\Q", gsub(" ... ", " \\E.*\\Q ", phrases, fixed = TRUE), "\\E")
    used <- logical(nrow(expected))
    for (i in seq_len(nrow(findings))) {
      finding <- findings[i, ]
      line <- line_for(expected, finding)
      used[line] <- TRUE
      bullet <- problem_text(finding$rule_id, finding$context[[1]], sR)
      held <- phrases[vapply(patterns, grepl, NA, x = bullet, perl = TRUE)]
      expect_identical(held, expected$phrase[[line]], label = label_of(finding))
    }
    expect_true(all(used))
  })
})

test_that("each finding prints the explanation of its own problem", {
  with_validation_report(function(findings, printed) {
    expected <- expected_titles()
    used <- logical(nrow(expected))
    for (i in seq_len(nrow(findings))) {
      finding <- findings[i, ]
      fits <- line_for(expected, finding)
      used[fits] <- TRUE
      titles <- grep("\\{#sec-problem-details-[0-9]+\\}$",
                     strsplit(printed(finding)$text, "\n", fixed = TRUE)[[1]], value = TRUE)
      expect_length(titles, 1L)
      expect_match(titles, expected$phrase[[fits]], fixed = TRUE, label = label_of(finding))
    }
    # A line of the table that no finding meets would hold nothing.
    expect_true(all(used))
    # And no phrase fits the title of two explanations.
    headings <- vapply(
      list.files("en", "^_problem_detail_[0-9]+\\.Rmd$", full.names = TRUE),
      \(file) grep("^### ", readr::read_lines(file), value = TRUE)[[1L]], "")
    for (phrase in unique(expected$phrase))
      expect_identical(sum(grepl(phrase, headings, fixed = TRUE)), 1L, label = phrase)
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
  # still hold the old references, so every language in the tree is read: the
  # English, and those that a localization run has written here.
  languages <- list.files(report_path("Validation-Report"), "^[a-z]{2}$")
  expect_true("en" %in% languages)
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
    # An entry without days is another problem than one without a substance,
    # which lets the platform delete the entries after it.
    expect_identical(detail_of(52L, days = NA_integer_), detail_of(52L, days = 0L))
    expect_false(detail_of(52L, days = 0L) == detail_of(52L, substance_code = NA_character_))
    # Too many days of a substance are another problem against the antibiotic
    # days than against the patient days, and another one in a single entry,
    # which is corrected, than in several, which become one.
    against_antibiotic_days <- detail_of(53L, days = 8L, ab_days = 6L)
    against_patient_days <- detail_of(53L, days = 32L, ab_days = 35L)
    expect_length(unique(c(against_antibiotic_days, against_patient_days,
                           detail_of(62L, ab_days = 6L), detail_of(63L))), 4L)
    # Above both, the antibiotic days come first: they bound the substance.
    expect_identical(detail_of(53L, days = 32L, ab_days = 6L), against_antibiotic_days)
    expect_identical(detail_of(53L, days = 32L, ab_days = NA_integer_), against_patient_days)
    # With 0 antibiotic days, the platform can delete the substances. That comes
    # before everything else that is wrong with them.
    no_antibiotic_days <- detail_of(53L, days = 8L, ab_days = 0L)
    expect_false(no_antibiotic_days %in% c(against_antibiotic_days, against_patient_days))
    expect_identical(detail_of(53L, days = 32L, ab_days = 0L), no_antibiotic_days)
    expect_identical(detail_of(62L, ab_days = 0L), no_antibiotic_days)
    # An agent beside a No is the same problem as one beside a "no follow-up".
    # Beside a blank, the blank is the problem, whichever of two rules finds it.
    expect_identical(detail_of(55L, sec_bsi = "-1"), detail_of(55L, sec_bsi = "0"))
    expect_identical(detail_of(55L, sec_bsi = NA_character_), detail_of(75L, item = "nec_sec_bsi"))
    # A blank answer is a problem of its own where entering it takes more than
    # the answer, since the form changes other values while it is blank.
    special <- c(
      detail_of(74L, count = "ab_days"), detail_of(75L, item = "adm_type"),
      detail_of(75L, item = "end_reason"), detail_of(75L, item = "ssi_infection_type"),
      detail_of(75L, item = "pro_main_procedure_code"), detail_of(75L, item = "nec_sec_bsi"))
    plain <- c(detail_of(74L, count = "cvc_days"), detail_of(75L, item = "pro_wound_class"))
    expect_length(unique(c(special, plain)), 8L)
    for (item in c("hap_sec_bsi", "ssi_sec_bsi", "hap_microbiological_test_result"))
      expect_identical(detail_of(75L, item = item), detail_of(75L, item = "nec_sec_bsi"),
                       label = item)
    # Otherwise different rules share an explanation only where they check the
    # same thing on different forms or codes, find substances beside 0
    # antibiotic days, or find the same blank answer.
    same_problem <- list(
      7:11, 12:15, 22:24, c(27L, 31L, 35L, 39L, 41L), c(28L, 32L, 36L, 40L, 42L),
      c(29L, 33L, 37L), c(30L, 34L, 38L), c(53L, 62L), c(55L, 75L))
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

test_that("a finding on a surgical site infection names every operation it concerns", {
  # The operation that is the cause need not be the first: rule 72's can be the
  # one without a code that stands behind a correct one.
  with_validation_report(function(findings, printed) {
    for (rule_id in 70:72) {
      context <- Filter(\(one) nrow(one) == 3L, findings$context[findings$rule_id == rule_id])[[1L]]
      bullet <- problem_text(rule_id, context, sR)
      for (row in 1:3) {
        code <- context$procedure_code[[row]]
        description <- context$procedure_description[[row]]
        named <- if (is.na(code)) c(sR$missing_value, sR$missing_value)
          else c(description, escape_markdown(code))
        item <- sub("{procedure_description}", named[[1L]], sR$procedure_in_sentence, fixed = TRUE)
        item <- sub("{procedure_code}", named[[2L]], item, fixed = TRUE)
        expect_match(bullet, item, fixed = TRUE,
                     label = sprintf("rule %d, operation %d", rule_id, row))
      }
      # What was typed is no markup in the list either.
      context$procedure_description[[2L]] <- "A *bold* [link](x)"
      expect_match(problem_text(rule_id, context, sR), "A \\*bold\\* \\[link\\]\\(x\\)",
                   fixed = TRUE)
    }
  })
})
