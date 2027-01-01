# test-validation-cancelled-enrolments.R
#
# The Validation Report's cancelled enrolments: what they change in the
# report and what they must not change. The report always reads them, so the
# comparison is between the two trios of the corpus — the same departments
# with and without the cancellations. The corpus and the chunk drive are
# `helper-validation-cancelled-corpus.R`'s; the report is driven over the real
# `neoipcr::import_dhis2()` on mocked HTTP, as the findings tests are.

# The report's English strings, read the way the drive reads them (in the
# report directory, where the string layer lives), for the assertions that
# name a text the report itself must word.
sR <- local({
  old <- setwd(report_path("Validation-Report"))
  on.exit(setwd(old))
  existed <- exists("localeObj", envir = globalenv(), inherits = FALSE)
  localeObj <<- list(language = "en")
  on.exit(if (!existed) rm("localeObj", envir = globalenv()), add = TRUE)
  get_string_resources(NULL)
})

test_that("cancelled enrolments leave the findings as they are", {
  off <- validation_cancelled_render(corpus = "clean")
  on <- validation_cancelled_render(corpus = "full")
  expect_identical(on$problems_listing, off$problems_listing)
  expect_identical(on$exceptions_entry, off$exceptions_entry)
  expect_identical(on$problem_details, off$problem_details)
  expect_identical(on$intro, off$intro)
  # The findings the two reports record are the same rows, and not none of
  # them: the differential would also hold over a corpus without findings,
  # where it could prove nothing. The internal keys the import hands out
  # count over all returned records and shift with the trio; the user-visible
  # ids and texts of the findings do not. Rule 64's context names the two
  # departments by these internal keys, so the comparison reads each render's
  # keys through that render's own departments table.
  key_cols <- c("patient_key", "enrollment_key", "event_key")
  resolve <- function(on) {
    depts <- on$data$metadata$departments
    on$findings$context <- lapply(on$findings$context, function(x) {
      for (k in c("event_department_key", "enrollment_department_key")) {
        if (!is.null(x[[k]])) {
          x[[k]] <- depts$code[match(x[[k]], depts$department_key)]
        }
      }
      x
    })
    on$findings
  }
  expect_identical(resolve(on) |> dplyr::select(-dplyr::any_of(key_cols)),
                   resolve(off) |> dplyr::select(-dplyr::any_of(key_cols)))
  expect_gt(nrow(on$findings), 0L)
  # The list's solution prints once with the list: the findings carry no
  # solutions section here, so it stands as a section of its own — and it
  # prints nowhere when the list does not.
  expect_match(on$cancelled_solution, "sec-solution-19")
  expect_identical(off$cancelled_solution, "")
  # The cancelled rows are in the dataset with the cancellations and out
  # without them: the report speaks from the returned dataset, and nothing
  # of the findings changes between the two runs.
  expect_equal(sum(off$data$enrollments$status == "CANCELLED"), 0L)
  expect_equal(sum(on$data$enrollments$status == "CANCELLED"), 9L)
})

test_that("a cancelled enrolment beside a completed stay is listed once", {
  off <- validation_cancelled_render(
    department_filter = "DEPT_C1", corpus = "clean")
  on <- validation_cancelled_render(
    department_filter = "DEPT_C1", corpus = "full")
  expect_identical(off$cancelled_enrolments, "")
  expect_identical(off$intro, on$intro)
  body <- on$cancelled_enrolments
  expect_true(grepl(sR$cancelled_enrolments$heading, body, fixed = TRUE))
  # The heading joins the numbered sections: in a report without findings an
  # unnumbered heading would make the solution it cites stand as "0.1", and
  # the list's reference would read "see Section 0.1".
  expect_match(body, paste0("## ", sR$cancelled_enrolments$heading, "\n"),
               fixed = TRUE)
  # The department heads its entries by name: the organisation unit is an
  # internal identifier, and the dashboard links below carry it already.
  expect_true(grepl("Department C1", body, fixed = TRUE))
  expect_no_match(body, "Department C1 (OU_DEPT_C1)", fixed = TRUE)
  # Every item line of the list, whole and in order: the address in the
  # link is compared too, so neither a wrong organisation unit nor a wrong
  # server address passes. The order is by admission day, then enrolment
  # day, then enrolment identifier — the enrolments stand shuffled in the
  # dataset, and the stays without an admission event sort last. The three
  # cancelled stays of PAT_C001 stand on the dates they were admitted: the
  # completed stay's admission date does not belong in the list, nor do the
  # dates of the second stay's infection and end forms.
  line <- function(id, tei, ou, date) paste0(
    "* ", as.character(interpolate_translation(
      sR$cancelled_enrolments$item,
      patient_link = paste0(
        "[", escape_markdown(id), "](", on$link_base,
        "#/dashboard?program=", on$program_id, "&ou=", ou, "&tei=", tei, ")"),
      admission_date = format_date_named(date, sR))))
  without_date <- function(id, tei) paste0(
    "* ", as.character(interpolate_translation(
      sR$cancelled_enrolments$item_without_date,
      patient_link = paste0(
        "[", escape_markdown(id), "](", on$link_base,
        "#/dashboard?program=", on$program_id,
        "&ou=OU_DEPT_C1&tei=", tei, ")"))))
  items <- grep("^\\* ", strsplit(body, "\n", fixed = TRUE)[[1]], value = TRUE)
  expect_identical(items, c(
    line("PAT_C001", "TEV_001", "OU_DEPT_C1", as.Date("2024-06-01")),
    line("PAT_C001", "TEV_001", "OU_DEPT_C1", as.Date("2024-06-05")),
    line("PAT_C002", "TEV_002", "OU_DEPT_C1", as.Date("2024-06-05")),
    line("PAT_C003", "TEV_003", "OU_DEPT_C1", as.Date("2024-06-10")),
    without_date("PAT_C001", "TEV_001"),
    without_date("PAT_C007", "TEV_007")))
  expect_no_match(body, format_date_named(as.Date("2024-02-01"), sR), fixed = TRUE)
  expect_no_match(body, format_date_named(as.Date("2024-06-07"), sR), fixed = TRUE)
  # The list of the same department reads the same in every run.
  again <- validation_cancelled_render(
    department_filter = "DEPT_C1", corpus = "full")
  expect_identical(again$cancelled_enrolments, on$cancelled_enrolments)
})

test_that("patients whose only enrolment is cancelled stand in the list alone", {
  on <- validation_cancelled_render(department_filter = "DEPT_C1")
  expect_identical(on$problems_listing, "")
  expect_true(any(on$data$patients$patient_id == "PAT_C002"))
  expect_match(on$cancelled_enrolments, "PAT\\_C002", fixed = TRUE)
  expect_match(on$cancelled_enrolments, "PAT\\_C003", fixed = TRUE)
})

test_that("a cancelled enrolment without an admission event is listed without a date", {
  on <- validation_cancelled_render(department_filter = "DEPT_C1")
  item <- grep("PAT\\_C007", strsplit(on$cancelled_enrolments, "\n")[[1]],
               fixed = TRUE, value = TRUE)
  expect_equal(length(item), 1L)
  # The line is the string for the case, with the dashboard link in front of
  # the sentence: whatever follows the link is what the string says after it.
  tail <- trimws(sub("{patient_link}", "",
                     as.character(sR$cancelled_enrolments$item_without_date),
                     fixed = TRUE))
  expect_true(endsWith(item, tail))
  expect_no_match(item, "2024", fixed = TRUE)
})

test_that("the list separates each department from its items with blank lines", {
  # Pandoc reads a `* ` line right below a paragraph line as paragraph text
  # with a stray asterisk: each department name must stand between blank
  # lines, with its first item two lines below the name.
  on <- validation_cancelled_render()
  lines <- strsplit(on$cancelled_enrolments, "\n", fixed = TRUE)[[1]]
  name_idx <- which(grepl("^Department C[0-9]+", lines))
  expect_equal(length(name_idx), 4L)
  for (i in name_idx) {
    expect_equal(lines[i - 1L], "")
    expect_equal(lines[i + 1L], "")
    expect_true(startsWith(lines[i + 2L], "* "))
  }
})

test_that("the list prints where the report has no problem", {
  on <- validation_cancelled_render(department_filter = "DEPT_C1")
  expect_identical(on$problems_listing, "")
  expect_match(on$intro, sR$no_problems_detected, fixed = TRUE)
  expect_match(on$cancelled_enrolments, "PAT\\_C001", fixed = TRUE)
  # With no problem details there is no solutions section to carry it, so
  # the solution the list points at prints as a section of its own.
  expect_match(on$cancelled_solution, "sec-solution-19")
  expect_identical(on$problem_details, "")
})

test_that("a department without cancellations says nothing about them", {
  on <- validation_cancelled_render(department_filter = "DEPT_C2")
  expect_identical(on$cancelled_enrolments, "")
  expect_identical(on$cancelled_solution, "")
  expect_no_match(on$problem_details, "sec-solution-19")
  # The department is not silent because it found nothing: its stay enrolled
  # out of line with its admission event stands in the listing.
  expect_match(on$problems_listing, "PAT\\_C006", fixed = TRUE)
})

test_that("the one requested code the dataset leaves out holds no record", {
  on <- validation_cancelled_render(department_filter = "DEPT_C3")
  # The import resolves the code and goes through, then drops the department
  # no record names: the one code asked for that stands outside the dataset
  # reads under the no-record sentence. A department without a record must
  # not read as a department without a problem.
  expect_false(is.null(on$data))
  expect_match(on$header_departments, "DEPT\\_C3", fixed = TRUE)
  expect_match(
    on$intro,
    as.character(interpolate_translation(
      sR$department_without_records, departments = "DEPT\\_C3")),
    fixed = TRUE)
  expect_no_match(on$intro, sR$no_problems_detected, fixed = TRUE)
  # The sentence on the department says it already.
  expect_no_match(on$intro, sR$no_patient_record_found, fixed = TRUE)
})

test_that("the same code asked for twice reads as one department", {
  on <- validation_cancelled_render(
    department_filter = c("DEPT_C3", "DEPT_C3"))
  expect_match(
    on$intro,
    as.character(interpolate_translation(
      sR$department_without_records, departments = "DEPT\\_C3")),
    fixed = TRUE)
  expect_no_match(on$intro,
                  as.character(interpolate_translation(
                    sR$department_state_unclear, codes = "DEPT\\_C3")),
                  fixed = TRUE)
})

test_that("several codes some of which stand outside the dataset read unclear", {
  on <- validation_cancelled_render(
    department_filter = c("DEPT_C1", "DEPT_C3"))
  expect_match(on$header_departments, "DEPT\\_C1", fixed = TRUE)
  expect_match(on$header_departments, "DEPT\\_C3", fixed = TRUE)
  # The report cannot tell, per code, why the dataset names no record; the
  # sentence for that state names the left-out code as typed. The department
  # the records do name still stands on its own findings beside it. The
  # unclear sentence opens with the bare sentence of the one-department case
  # and only then adds what it cannot tell, so the distinction is read at the
  # sentence's end: the bare sentence stands alone only where it is the one
  # the report gave.
  expect_match(
    on$intro,
    as.character(interpolate_translation(
      sR$department_state_unclear, codes = "DEPT\\_C3")),
    fixed = TRUE)
  expect_no_match(
    on$intro,
    paste0(as.character(interpolate_translation(
      sR$department_without_records, departments = "DEPT\\_C3")), "\n"),
    fixed = TRUE)
  expect_match(on$intro, sR$no_problems_detected, fixed = TRUE)
})

test_that("the unclear state reads before the findings it stands beside", {
  on <- validation_cancelled_render(
    department_filter = c("DEPT_C2", "DEPT_C3"))
  sentence <- as.character(interpolate_translation(
    sR$department_state_unclear, codes = "DEPT\\_C3"))
  expect_match(on$intro, sentence, fixed = TRUE)
  # The department with findings speaks through the hint and the problems
  # intro; the sentence for the other code comes before them, as it stands
  # where the findings begin.
  expect_match(on$intro, sR$exception_request_hint_title, fixed = TRUE)
  expect_true(
    regexpr(sentence, on$intro, fixed = TRUE)[[1L]] > 0L &&
      regexpr(sentence, on$intro, fixed = TRUE)[[1L]] <
        regexpr(sR$exception_request_hint_title, on$intro, fixed = TRUE)[[1L]])
  expect_match(on$problems_listing, "PAT\\_C006", fixed = TRUE)
})

test_that("a mistyped code among good ones names it as typed", {
  on <- validation_cancelled_render(
    department_filter = c("DEPT_C1", "DEPT_NOPE"))
  # The import does not tell the causes of an unanswered code apart and the
  # sentence names them; what the report must never do is drop such a code
  # silently: the sentence names it as typed, and the good department reads
  # on unaffected.
  expect_match(
    on$intro,
    as.character(interpolate_translation(
      sR$department_state_unclear, codes = "DEPT\\_NOPE")),
    fixed = TRUE)
  expect_match(on$header_departments, "DEPT\\_C1", fixed = TRUE)
  expect_match(on$header_departments, "DEPT\\_NOPE", fixed = TRUE)
  expect_match(on$intro, sR$no_problems_detected, fixed = TRUE)
})

test_that("a filter whose codes resolve to nothing reads as not found", {
  # The import's refusal of a filter that names no visible department is an
  # anticipated state: the report names every requested code as answered
  # none for and reads on rather than failing.
  on <- validation_cancelled_render(department_filter = "DEPT_NOPE")
  expect_null(on$data)
  expect_match(
    on$intro,
    as.character(interpolate_translation(
      sR$department_not_found, codes = "DEPT\\_NOPE")),
    fixed = TRUE)
  expect_match(on$header_departments, "DEPT\\_NOPE", fixed = TRUE)
  expect_no_match(on$intro, sR$no_problems_detected, fixed = TRUE)
  expect_no_match(on$intro, sR$no_patient_record_found, fixed = TRUE)
  expect_identical(on$cancelled_enrolments, "")
  expect_identical(on$cancelled_solution, "")
  expect_identical(on$problem_details, "")
  # Such a code prints as it was typed, and nothing in it becomes markup. The
  # header's lines are inline expressions, whose value Quarto escapes again
  # unless it is marked with `I()`.
  typed <- "[DEPT](https://example.org)<b>"
  on <- validation_cancelled_render(department_filter = typed, rules = c(3, 26))
  expect_identical(on$header_departments, I(escape_markdown(typed)))
  expect_s3_class(on$rules_text, "AsIs")
  expect_match(on$intro, escape_markdown(typed), fixed = TRUE)
  # A rule that does not exist is refused here, too, where nothing is validated.
  expect_error(
    validation_cancelled_render(department_filter = "DEPT_NOPE", rules = c(3, 999)),
    "rules that do not exist: 999")
})

test_that("an exception list naming a cancelled stay exempts nothing", {
  dir <- withr::local_tempdir()
  path <- file.path(dir, "exceptions.csv")
  write_lf(c(
    "RULE_ID,NEOIPC_PATIENT_ID,DEPARTMENT_CODE,ENROLMENT_DATE,EVENT_TYPE,EVENT_DATE",
    "26,PAT_C002,DEPT_C1,2024-06-05,,"), path)
  off <- validation_cancelled_render(
    department_filter = "DEPT_C1", corpus = "clean",
    validation_exception_file = path)
  on <- validation_cancelled_render(
    department_filter = "DEPT_C1", corpus = "full",
    validation_exception_file = path)
  expect_identical(on$exceptions_entry, off$exceptions_entry)
  expect_identical(on$intro, off$intro)
  expect_identical(on$problems_listing, off$problems_listing)
  expect_identical(on$problem_details, off$problem_details)
})

test_that("a stay whose patient is registered elsewhere is not in the department's own report", {
  # The only stay of Department C5 is the cancelled one of a patient who is
  # registered in another department, and the import drops a stay whose
  # patient it does not read. So the report names C5 as a department without
  # a record, and prints neither the claim nor a list.
  on <- validation_cancelled_render(department_filter = "DEPT_C5")
  expect_false(is.null(on$data))
  expect_match(on$intro, as.character(interpolate_translation(
    sR$department_without_records, departments = "DEPT\\_C5")), fixed = TRUE)
  expect_identical(on$cancelled_enrolments, "")
  expect_no_match(on$intro, sR$no_problems_detected, fixed = TRUE)
})

test_that("an unfiltered report names only the departments no record touches", {
  on <- validation_cancelled_render()
  # The sentence stands and keeps what it claims: Department C7 is touched by
  # a surveillance-end event alone, holds no stay and no patient row of its
  # own, and is named with its code; Department C5's cancelled stay is a
  # record, so the fifth stands no more in this sentence than the departments
  # with patients do.
  expect_match(on$intro, "No patient record was found for:", fixed = TRUE)
  expect_match(on$intro, "Department C7 (DEPT\\_C7)", fixed = TRUE)
  expect_no_match(on$intro, "Department C5", fixed = TRUE)
  # The stay that stands in the fifth department is named in the list with
  # the link of the department it names, though no patient row stands there.
  item <- grep("PAT\\_C010", strsplit(on$cancelled_enrolments, "\n",
                                      fixed = TRUE)[[1]],
               fixed = TRUE, value = TRUE)
  expect_equal(length(item), 1L)
  expect_identical(item, paste0(
    "* ", as.character(interpolate_translation(
      sR$cancelled_enrolments$item,
      patient_link = paste0(
        "[PAT\\_C010](", on$link_base,
        "#/dashboard?program=", on$program_id, "&ou=OU_DEPT_C5&tei=TEV_010)"),
      admission_date = format_date_named(as.Date("2024-07-12"), sR)))))
})

test_that("a report over a platform with no record claims no clean bill", {
  on <- validation_cancelled_render(corpus = "empty")
  # An unfiltered report that read no record says what it found instead of
  # the claim: a missing record must never read as no problem.
  expect_no_match(on$intro, sR$no_problems_detected, fixed = TRUE)
  expect_match(on$intro, "No patient record was found.", fixed = TRUE)
  expect_identical(on$cancelled_enrolments, "")
})

test_that("two departments of one short name keep their own groups", {
  on <- validation_cancelled_render()
  lines <- strsplit(on$cancelled_enrolments, "\n", fixed = TRUE)[[1]]
  expect_match(on$cancelled_enrolments, "Department C1 (DEPT\\_C1)", fixed = TRUE)
  expect_match(on$cancelled_enrolments, "Department C1 (DEPT\\_C6)", fixed = TRUE)
  c6_head <- grep("Department C1 \\(DEPT\\\\_C6\\)", lines)
  c011 <- grep("PAT\\\\_C011", lines)
  c002 <- grep("PAT\\\\_C002", lines)
  expect_equal(length(c6_head), 1L)
  expect_equal(length(c011), 1L)
  expect_true(c011 > c6_head)
  expect_true(all(c002 < c6_head))
  # The departments follow each other by name, and the two of one name by
  # their identifier.
  expect_identical(
    grep("^Department C", lines, value = TRUE),
    c("Department C1 (DEPT\\_C1)", "Department C1 (DEPT\\_C6)",
      "Department C4", "Department C5"))
  # Where only one of the two is in the report, nothing is ambiguous and the
  # name stands plain.
  c6_only <- validation_cancelled_render(department_filter = "DEPT_C6")
  expect_match(c6_only$cancelled_enrolments, "Department C1", fixed = TRUE)
  expect_no_match(c6_only$cancelled_enrolments, "Department C1 (", fixed = TRUE)
})

test_that("the header states the asked rules and the given list honestly", {
  dir <- withr::local_tempdir()
  path <- file.path(dir, "exceptions.csv")
  write_lf(c(
    "RULE_ID,NEOIPC_PATIENT_ID,DEPARTMENT_CODE,ENROLMENT_DATE,EVENT_TYPE,EVENT_DATE",
    "26,PAT_C002,DEPT_C1,2024-06-05,,"), path)
  all_rules <- as.character(interpolate_translation(
    sR$rules_applied_all, count = length(neoipcr::validation_rule_ids())))
  on <- validation_cancelled_render(
    department_filter = "DEPT_NOPE", rules = c(3, 26),
    validation_exception_file = path)
  # Two rules were asked for and a list given: the header may claim neither
  # all rules stood to run nor that no list came, where the render reached
  # no dataset at all.
  expect_false(grepl(all_rules, on$rules_text, fixed = TRUE))
  expect_identical(on$exceptions_entry, "")
  # Where no list was given the honest entry stands, entry and label.
  plain <- validation_cancelled_render(department_filter = "DEPT_NOPE")
  expect_match(plain$exceptions_entry,
               as.character(sR$header$validation_exceptions), fixed = TRUE)
  # A list that an administrator switched off was not to be read, which the
  # header says in every report.
  switched_off <- validation_cancelled_render(
    department_filter = "DEPT_NOPE", validation_exception_file = path,
    apply_validation_exceptions = FALSE)
  expect_match(switched_off$exceptions_entry,
               sR$validation_exceptions$switched_off, fixed = TRUE)
  # The subset also holds where a dataset stands: the findings come from the
  # asked rules and the header counts them, not the whole catalogue.
  some <- validation_cancelled_render(
    department_filter = "DEPT_C1", rules = c(3, 26))
  expect_false(grepl(all_rules, some$rules_text, fixed = TRUE))
  expect_true(all(some$findings$rule_id %in% c(3L, 26L)))
})

test_that("a department filter without a usable code is refused", {
  # An empty entry is a filter that names nothing usable: the render stops
  # rather than printing a report that says nothing about the request.
  expect_error(validation_cancelled_render(department_filter = ""), "usable")
  expect_error(validation_cancelled_render(department_filter = c(NA, "")),
               "usable")
})

test_that("the unused-exception appendix reads the live records alone", {
  dir <- withr::local_tempdir()
  path <- file.path(dir, "exceptions.csv")
  write_lf(c(
    "RULE_ID,NEOIPC_PATIENT_ID,DEPARTMENT_CODE,ENROLMENT_DATE,EVENT_TYPE,EVENT_DATE",
    "26,PAT_C002,DEPT_C1,2024-06-05,,",
    "56,PAT_C002,DEPT_C1,,,"), path)
  # The records name PAT_C002's cancelled stay, and the patient, who has no
  # other. They exempt nothing in either trio: the appendix must read them as
  # matching no record with the cancellations in the dataset as without them.
  off <- validation_cancelled_render(
    validation_exception_file = path, include_unused_exceptions = TRUE,
    corpus = "clean")
  on <- validation_cancelled_render(
    validation_exception_file = path, include_unused_exceptions = TRUE,
    corpus = "full")
  expect_identical(on$unused_exceptions, off$unused_exceptions)
  expect_match(on$unused_exceptions, "PAT\\_C002", fixed = TRUE)
})
