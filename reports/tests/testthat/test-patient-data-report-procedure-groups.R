# Pins the surgical-procedure and infectious-agent sections of the Patient Data
# Report as they render, with one patient's procedures and findings standing in
# for the import a render would run: the body-site group each procedure joins
# from all three of its ICHI codes, the notices that stand where a procedure
# records no code, records no surgical procedure, or matches no group, the ICHI
# codes each row prints, and each infection's agent under its concept name. The
# NEC and HAP sections stand here too, since the captured record holds no form
# of either stage: each names the stay its form was made on — in the words that
# mark a cancelled stay — and prints the notes stored on the form.
#
#   Rscript reports/tests/run-report-tests.R

# neoipcr's procedure and infectious-agent getters are exactly what the two
# sections call. Where it is absent the sections cannot run at all, so its
# absence fails the suite instead of skipping green.
if (!requireNamespace("neoipcr", quietly = TRUE)) {
  rlang::abort("neoipcr is required to run the Patient Data Report sections these tests read")
}

report <- "Patient-Data-Report"

# The labelled chunk of _content.qmd, through knitr's own extraction and
# evaluated as the render evaluates it — in the global environment, where the
# setup and the data frames the case assigns already stand. The `#| eval:`
# options the render gates the chunk behind read the globals _setup.qmd binds,
# so the case binds them too before this runs.
pdr_eval_chunk <- function(label) {
  purled <- knitr::purl(report_path(report, "_content.qmd"), quiet = TRUE,
                        output = tempfile(fileext = ".R"))
  lines <- readLines(purled, warn = FALSE)
  sep <- grep("^## -{4}", lines)
  ends <- c(sep[-1L], length(lines) + 1L)
  region <- which(vapply(seq_along(sep), function(i) any(grepl(
    paste0("^#\\|[[:space:]]*label:[[:space:]]*", label, "[[:space:]]*$"),
    lines[(sep[i] + 1L):(ends[i] - 1L)])), logical(1)))
  if (length(region) != 1L) {
    rlang::abort(paste0("_content.qmd holds no labelled chunk `", label,
                        "` to evaluate."))
  }
  suppressWarnings(suppressMessages(
    eval(parse(text = paste(lines[(sep[region] + 1L):(ends[region] - 1L)],
                            collapse = "\n")), envir = globalenv())))
}

# The render's string layer and the globals every gated chunk's `#| eval:`
# option reads, in the global environment as the render leaves them. It runs
# from the report directory for the string layer and restores the working
# directory on the way out, so the caller's report_path stays resolved. The data
# frames a case drives stand in for `_setup.qmd`'s import, so nothing here
# reaches DHIS2.
pdr_setup <- function() {
  old <- setwd(report_path(report))
  on.exit(setwd(old))
  logDebug <<- function(...) invisible(NULL)
  source("../common/helpers.R")
  localeObj <<- list(language = "en")
  sR <<- get_string_resources(localeObj)
  patient_found <<- TRUE
  # The typed names of agents the list does not hold, as the setup's import
  # binds them; the sections reach this whenever a finding's agent comes
  # from the list.
  unknown_names <<- tibble::tibble(agent_finding_key = integer(),
                                   name = character())
  empty <- tibble::tibble(event_key = character())
  bsi <<- empty
  nec <<- empty
  hap <<- empty
  ssi <<- empty
  surveillance_end <<- empty
  invisible(TRUE)
}

test_that("the Surgical Procedures section groups a procedure by all three of
           its codes and shows a notice where its codes place no group", {
  before <- ls(globalenv())
  pdr_setup()
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })

  events <<- tibble::tibble(
    event_key = paste0("s", 1:5),
    enrollment_key = "1",
    event_type_key = "pro",
    occurredAt = as.Date("2026-01-05"))
  # One stay: the heading stands as the setup builds it from the import's
  # enrolments, the events as the import hands them — every form stands
  # under the heading of the stay it was made on, so the section iterates
  # the stay headings.
  stay_headings <<- tibble::tibble(enrollment_key = "1",
                                  heading = "5 January 2026")
  enrollment <<- tibble::tibble(enrollment_key = "1", status = "COMPLETED")
  form_notes <<- tibble::tibble(
    event_key = character(), value = character(),
    storedAt = as.POSIXct(character()))
  surgery <<- tibble::tibble(
    event_key = paste0("s", 1:5),
    main_procedure_code = c("HIJ.LA.AF", "HIJ.LA.AF", "ZZZ.ZZ.ZZ",
                            NA_character_, NA_character_),
    side_procedure_code_1 = c("KBF.LI.AA", NA_character_, NA_character_,
                              NA_character_, NA_character_),
    side_procedure_code_2 = c(NA_character_, NA_character_, NA_character_,
                              NA_character_, "KBF.LI.AA"))

  # The section's own kable markdown, the value the report embeds, is read back
  # as a reader sees it: pipe rows split on their column boundaries, the header
  # and the alignment row dropped, each cell trimmed. kable's markdown has no
  # parser, so the split is the reader's own, checked against known labels at
  # each column position. strsplit drops the trailing field the closing pipe
  # leaves, so only the leading one is removed here.
  surgery_md <- suppressMessages(capture.output({
    pdr_eval_chunk("Form Printers")
    pdr_eval_chunk("Surgical Procedures")
  }))
  body <- surgery_md[grepl("^\\|", surgery_md) & !grepl("^[| :.-]+$", surgery_md)]
  rows <- lapply(body, function(line) trimws(strsplit(line, "|", fixed = TRUE)[[1]][-1L]))
  header <- rows[[1L]]
  group_of <- vapply(rows[-1L], function(r) r[[length(header)]], character(1))
  code_of <- vapply(rows[-1L], function(r) r[[2L]], character(1))

  # The header names the procedure's body-site group.
  expect_true("Procedure group" %in% header)
  expect_false("Category" %in% header)

  # Procedure 1: HIJ.LA.AF on its own is no surgical procedure, yet with its
  # side code KBF.LI.AA it joins the abdominal group. The group can only stand
  # if the section offers all three of the procedure's codes, not its main one
  # alone — which still reports no surgical procedure, as checked below.
  expect_equal(
    as.character(neoipcr::get_procedure_group("HIJ.LA.AF", NA_character_, NA_character_)),
    "not_surgery")
  expect_equal(group_of[[1L]], sR$procedure_groups[["abdominal_surgery"]])

  # Procedures 2 to 5: the codes that place the procedure in no body-site group,
  # in no group at all, record no code, and place it through its second side
  # code with no main code to place it.
  expect_equal(group_of[[2L]], sR$procedure_group$not_surgery)
  expect_equal(group_of[[3L]], sR$procedure_group$no_group)
  expect_equal(group_of[[4L]], sR$procedure_group$no_code)
  expect_equal(group_of[[5L]], sR$procedure_groups[["abdominal_surgery"]])

  # The Code column lists every code the procedure records, so the codes printed
  # are those that decided the group: both codes on procedure 1, the second side
  # code alone on procedure 5. Procedure 4 records none, and its cell says the
  # plain phrase rather than standing empty.
  expect_equal(code_of[[1L]], "HIJ.LA.AF, KBF.LI.AA")
  expect_equal(code_of[[5L]], "KBF.LI.AA")
  expect_equal(code_of[[4L]], sR$not_recorded)
})

test_that("the infections section names each infectious agent by its concept name", {
  before <- ls(globalenv())
  pdr_setup()
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })

  # A real entry that tells the two name columns and the two id columns apart:
  # its list name differs from its concept name and neither holds the other, and
  # its id differs from its concept id. Read from the same getter the section
  # uses, so the test names no agent that a list release could retire.
  pool <- neoipcr::get_infectious_agents() |>
    dplyr::filter(id != 0L, id != concept_id, !is.na(name), !is.na(concept_name))
  pool <- pool[pool$name != pool$concept_name &
                 !mapply(grepl, pool$name, pool$concept_name, MoreArgs = list(fixed = TRUE)) &
                 !mapply(grepl, pool$concept_name, pool$name, MoreArgs = list(fixed = TRUE)), ]
  agent <- pool[1L, ]
  events <<- tibble::tibble(event_key = "e1", enrollment_key = "1",
                            event_type_key = "bsi",
                            occurredAt = as.Date("2026-02-01"))
  # The BSI forms stand under the stay they were made on, as in the record.
  stay_headings <<- tibble::tibble(enrollment_key = "1",
                                  heading = "1 February 2026")
  enrollment <<- tibble::tibble(enrollment_key = "1", status = "COMPLETED")
  form_notes <<- tibble::tibble(
    event_key = character(), value = character(),
    storedAt = as.POSIXct(character()))
  bsi <<- tibble::tibble(event_key = "e1")
  pathogens <<- tibble::tibble(
    event_key = "e1", secondary_bsi = FALSE, pathogen_key = agent$id)

  printed <- capture.output({
    pdr_eval_chunk("Form Printers")
    pdr_eval_chunk("Infections")
    pdr_eval_chunk("BSI")
  })

  # The infection's agent prints under its concept name, joined on the agent's
  # id: the concept name shows, the list name it differs from does not, and a
  # join on the differing concept id would print neither.
  expect_true(any(grepl(agent$concept_name, printed, fixed = TRUE)))
  expect_false(any(grepl(agent$name, printed, fixed = TRUE)))
})

test_that("the NEC and HAP sections name each form's stay in words and print
           the notes standing on that form", {
  before <- ls(globalenv())
  pdr_setup()
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })

  # One cancelled stay carrying one NEC and one HAP form, each with a note:
  # the captured record holds no form of either stage, so the case stands
  # them in. The stay line, the cancellation in words, and the notes have to
  # reach both sections just as they reach the stages the record holds.
  stay_headings <<- tibble::tibble(enrollment_key = "1",
                                  heading = "3 March 2026")
  enrollment <<- tibble::tibble(enrollment_key = "1", status = "CANCELLED",
                               enrolledAt = as.Date("2026-03-03"))
  events <<- tibble::tibble(
    event_key = c("n1", "p1"), enrollment_key = "1",
    event_type_key = c("nec", "hap"),
    occurredAt = as.Date(c("2026-03-04", "2026-03-05")))
  admission <<- tibble::tibble(event_key = character())
  nec <<- tibble::tibble(event_key = "n1")
  hap <<- tibble::tibble(event_key = "p1")
  pathogens <<- tibble::tibble(event_key = character(),
                              secondary_bsi = logical(),
                              pathogen_key = integer())
  nec_at <- as.POSIXct("2026-03-04 09:15", tz = "UTC")
  hap_at <- as.POSIXct("2026-03-05 16:40", tz = "UTC")
  form_notes <<- tibble::tibble(
    event_key = c("n1", "p1"),
    value = c("Note on the NEC form.", "Note on the HAP form."),
    storedAt = c(nec_at, hap_at))
  stay_notes <<- tibble::tibble(
    enrollment_key = integer(), value = character(),
    storedAt = as.POSIXct(character()))

  capture.output(pdr_eval_chunk("Form Printers"))
  # The chunk that defines the stay join the two sections call; its own
  # section output is captured aside, so the assertions read them alone.
  capture.output(pdr_eval_chunk("Enrollment and Admission"))
  nec_body <- paste(capture.output(pdr_eval_chunk("NEC")), collapse = "\n")
  hap_body <- paste(capture.output(pdr_eval_chunk("HAP")), collapse = "\n")

  stay_line <- paste0("**", stay_from_line("3 March 2026"), "**")
  for (body in c(nec_body, hap_body)) {
    expect_match(body, stay_line, fixed = TRUE)
    expect_match(body, sR$stay_cancelled_notice, fixed = TRUE)
  }
  # The notes enter the document escaped, as every free text does.
  expect_match(nec_body, escape_markdown_lines("Note on the NEC form."),
    fixed = TRUE)
  expect_match(nec_body, format_timestamp_named(nec_at, sR), fixed = TRUE)
  expect_no_match(nec_body, escape_markdown_lines("Note on the HAP form."),
    fixed = TRUE)
  expect_match(hap_body, escape_markdown_lines("Note on the HAP form."),
    fixed = TRUE)
  expect_match(hap_body, format_timestamp_named(hap_at, sR), fixed = TRUE)
  expect_no_match(hap_body, escape_markdown_lines("Note on the NEC form."),
    fixed = TRUE)

  # Each form carries its own event date and not the other's.
  expect_match(nec_body, format_date_named(as.Date("2026-03-04"), sR),
    fixed = TRUE)
  expect_no_match(nec_body, format_date_named(as.Date("2026-03-05"), sR),
    fixed = TRUE)
  expect_match(hap_body, format_date_named(as.Date("2026-03-05"), sR),
    fixed = TRUE)
  expect_no_match(hap_body, format_date_named(as.Date("2026-03-04"), sR),
    fixed = TRUE)
})
