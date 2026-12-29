# Pins on the Patient Data Report and its standalone generator, held together
# by the Article 15 copy: both ask the import for the cancelled enrolments it
# would otherwise drop, the generator exports the record's notes filtered to
# the patient and without their authors, and both announce a note-bearing
# record on the log channel in one and the same sentence, which the build
# wrapper recognizes to advise whoever hands the copy out. neoipcr's
# `include_incomplete = "enrollments"` no longer brings an enrolment a
# cancellation ended; only `include_cancelled_enrollments = TRUE` does. The
# Patient Data Report answers access requests under GDPR Article 15, so it must
# not silently omit a person's cancelled stays. Each test reads the dataset
# options from the report's own top-level assignment, never from what the report
# hands the import: `neoipcr::dhis2_dataset_options()` is a pure constructor, so
# reading its result reaches no network.

suppressPackageStartupMessages(library(neoipcr))

# The dataset options a report builds, read from its own top-level assignment.
# `bindings` supplies the few globals that assignment reads (a parameter, the
# department filter, the locale); they stand in the global environment for the
# read and are removed after it, so nothing leaks to the next test. The report's
# _setup.qmd is render machinery and is never sourced whole.
report_dataset_options <- function(report, bindings) {
  old <- ls(globalenv(), all.names = TRUE)
  for (nm in names(bindings)) {
    assign(nm, bindings[[nm]], envir = globalenv())
  }
  on.exit({
    added <- setdiff(ls(globalenv(), all.names = TRUE), old)
    if (length(added)) rm(list = added, envir = globalenv())
  })
  setup_definition(report, "dataset_options")
}

test_that("the Patient Data Report asks the import for cancelled enrolments", {
  opts <- report_dataset_options("Patient-Data-Report", list(
    department_code = "TEST_DEP",
    locale = "C"))
  expect_true(isTRUE(opts$include_cancelled_enrollments))
})

# The dataset options the standalone generator builds, read from its own
# top-level `ds_opt` assignment. The whole script parses its arguments and logs
# before the import, which this coverage of the dataset options does not run.
# Where `defs` names helper functions the assignment calls, their top-level
# definitions are evaluated in the same cleanup window first; the script not
# holding one yet is no error — the test that expects it then runs red.
r_assignment_value <- function(path, name, bindings, defs = NULL) {
  old <- ls(globalenv(), all.names = TRUE)
  for (nm in names(bindings)) {
    assign(nm, bindings[[nm]], envir = globalenv())
  }
  on.exit({
    added <- setdiff(ls(globalenv(), all.names = TRUE), old)
    if (length(added)) rm(list = added, envir = globalenv())
  })
  exprs <- as.list(parse(path))
  helper_defs <- Filter(
    function(x) is.call(x) && identical(as.character(x[[1]]), "<-") &&
      as.character(x[[2]]) %in% defs &&
      is.call(x[[3]]) && identical(as.character(x[[3]][[1]]), "function"),
    exprs)
  for (d in helper_defs) eval(d, envir = globalenv())
  e <- Filter(function(x) is.call(x) && identical(as.character(x[[1]]), "<-") &&
                identical(as.character(x[[2]]), name), exprs)
  if (length(e) != 1L) {
    rlang::abort(paste0("`", name, "` is not assigned exactly once at the top level"))
  }
  eval(e[[1L]], envir = globalenv())
  get(name, envir = globalenv())
}

test_that("the standalone Patient Data generator asks the import for cancelled enrolments", {
  opts <- r_assignment_value(
    report_path("Patient-Data-Report", "Generate-PatientData.R"), "ds_opt",
    list(department_code = "TEST_DEP"))
  expect_true(isTRUE(opts$include_cancelled_enrollments))
})

test_that("the standalone Patient Data generator exports the patient's notes without their authors", {
  ds <- fixture_import_pdr_cancelled_stays()
  patient <- ds$patients |> dplyr::filter(patient_id == "PAT_1")
  pk <- patient$patient_key
  department <- ds$metadata$departments |>
    dplyr::filter(department_key == patient$department_key)
  res <- r_assignment_value(
    report_path("Patient-Data-Report", "Generate-PatientData.R"), "result",
    list(ds = ds, pk = pk, patient = patient, department = department),
    defs = c("patient_note_tables", "patient_result", "strip_staff_keys",
             "patient_unknown_names", "staff_key_columns"))
  expect_true(all(c("enrollmentNotes", "eventNotes") %in% names(res)))
  own_enrollments <- ds$enrollments |> dplyr::filter(patient_key == pk)
  own_events <- ds$events |> dplyr::filter(patient_key == pk)
  # The copy holds exactly the notes of this patient's stays and forms; the
  # fixture's second patient holds a note of its own, which must not appear.
  expect_equal(
    sort(res$enrollmentNotes$value),
    sort(ds$enrollment_notes |>
           dplyr::filter(.data$enrollment_key %in%
                           own_enrollments$enrollment_key) |>
           dplyr::pull(.data$value)))
  expect_equal(
    sort(res$eventNotes$value),
    sort(ds$eventNotes |>
           dplyr::filter(.data$event_key %in% own_events$event_key) |>
           dplyr::pull(.data$value)))
  expect_gt(nrow(res$eventNotes), 0L)
  expect_false("storedBy" %in% names(res$enrollmentNotes))
  expect_false("createdBy" %in% names(res$enrollmentNotes))
  expect_false("storedBy" %in% names(res$eventNotes))
  expect_false("createdBy" %in% names(res$eventNotes))
})

test_that("the copy exports no notes tables for an older dataset without the slots", {
  ds <- fixture_import_pdr_cancelled_stays()
  ds$enrollment_notes <- NULL
  ds$eventNotes <- NULL
  patient <- ds$patients |> dplyr::filter(patient_id == "PAT_1")
  pk <- patient$patient_key
  department <- ds$metadata$departments |>
    dplyr::filter(department_key == patient$department_key)
  res <- r_assignment_value(
    report_path("Patient-Data-Report", "Generate-PatientData.R"), "result",
    list(ds = ds, pk = pk, patient = patient, department = department),
    defs = c("patient_note_tables", "patient_result", "strip_staff_keys",
             "patient_unknown_names", "staff_key_columns"))
  expect_null(res$enrollmentNotes)
  expect_null(res$eventNotes)
})

# The announcement a note-bearing record earns on the log channel: the report's
# setup and the standalone generator state it in one identical sentence, which
# is what Build-PatientDataReport.ps1 recognizes to print its own advisory. The
# literal below is the subject of that identity, not a label looked up — the
# log channel is English, as every other log line of the reports is.
announcement_sentence <- "The record holds {n_record_notes} free-text note(s)."

# A sentence passed to a named call in a file, read from its syntax tree —
# from an R script directly, from a .qmd through knitr's own chunk parser,
# never a scan over its text. NULL where the file holds no such call.
# The announcement is a warning, not an information line: `-Quiet` on the
# wrapper keeps warnings, and whoever hands the copy out must learn of the
# notes; the build wrapper's classifier accepts the sentence at this level
# only.
sentence_in_call <- function(path, fname, needle) {
  if (tolower(tools::file_ext(path)) == "qmd") {
    code_file <- withr::local_tempfile(fileext = ".R")
    suppressMessages(knitr::purl(path, output = code_file, quiet = TRUE))
    code <- parse(code_file)
  } else {
    code <- parse(path)
  }
  found <- NULL
  walk <- function(e) {
    if (!is.null(found) || !is.call(e)) return(invisible())
    if (identical(e[[1L]], as.name(fname))) {
      for (i in seq_along(e)[-1L]) {
        arg <- e[[i]]
        if (is.character(arg) && any(grepl(needle, arg, fixed = TRUE))) {
          found <<- arg
          break
        }
      }
    }
    for (i in seq_along(e)) {
      part <- e[[i]]
      if (!is.null(part) && is.language(part)) walk(part)
    }
    invisible()
  }
  for (e in code) walk(e)
  found
}

test_that("the report and the generator announce a note-bearing record in one and the same sentence, on the warning channel and on stderr", {
  for (path in c(report_path("Patient-Data-Report", "_setup.qmd"),
                 report_path("Patient-Data-Report", "Generate-PatientData.R"))) {
    expect_equal(sentence_in_call(path, "logWarn", "free-text note"),
      announcement_sentence)
    # The logger writes to the log file alone when NEOIPC_LOG_FILE is set,
    # while the wrapper reads the child's own streams: both files also write
    # the announced line straight to stderr with sprintf(...), at the level
    # the wrapper recognizes. It is written, not messaged: knitr routes a
    # chunk's messages into the log at INFO, muffling the wrapper's line.
    expect_match(sentence_in_call(path, "sprintf", "free-text note"),
      "WARN [patient-data-report] The record holds", fixed = TRUE)
  }
})

# The stderr echo the wrapper reads when the logger writes to its file
# alone: with NEOIPC_LOG_FILE set both files write the logger's own warning
# line straight to stderr, and nothing while the variable is unset. The line
# must not travel as a message: knitr routes a chunk's messages into the log
# at INFO and muffles them, so a render would carry nothing the wrapper can
# read.
test_that("the guarded echo puts the logger's warning line on stderr, not on the message channel", {
  for (path in c(report_path("Patient-Data-Report", "_setup.qmd"),
                 report_path("Patient-Data-Report", "Generate-PatientData.R"))) {
    if (tolower(tools::file_ext(path)) == "qmd") {
      code_file <- withr::local_tempfile(fileext = ".R")
      suppressMessages(knitr::purl(path, output = code_file, quiet = TRUE))
      code <- parse(code_file)
    } else {
      code <- parse(path)
    }
    block <- NULL
    walk <- function(e) {
      if (!is.null(block) || !is.call(e)) return(invisible())
      if (identical(e[[1L]], as.name("if")) &&
          grepl("NEOIPC_LOG_FILE", deparse(e[[2L]]), fixed = TRUE) &&
          any(grepl("free-text note", deparse(e[[3L]]), fixed = TRUE))) {
        block <<- e
        return(invisible())
      }
      for (i in seq_along(e)) {
        part <- e[[i]]
        if (!is.null(part) && is.language(part)) walk(part)
      }
      invisible()
    }
    for (e in code) walk(e)
    expect_false(is.null(block))
    env <- new.env()
    assign("n_record_notes", 3L, envir = env)
    echoed <- ""
    silenced <- ""
    local({
      withr::local_envvar(NEOIPC_LOG_FILE = "echo-test.log")
      echoed <<- paste(capture.output(eval(block, env), type = "message"),
                       collapse = "\n")
      withr::local_envvar(NEOIPC_LOG_FILE = "")
      silenced <<- paste(capture.output(eval(block, env), type = "message"),
                         collapse = "\n")
    })
    expect_equal(echoed,
      "WARN [patient-data-report] The record holds 3 free-text note(s).")
    expect_equal(silenced, "")
    if (!is.null(block) && tolower(tools::file_ext(path)) == "qmd") {
      # The same block under a render whose message hook sends messages into
      # the log, in a child process as the build runs it: the written line
      # reaches the child's stderr, where the build wrapper reads it.
      probe_qmd <- withr::local_tempfile(fileext = ".qmd")
      probe_out <- withr::local_tempfile(fileext = ".md")
      probe_driver <- withr::local_tempfile(fileext = ".R")
      probe_err <- withr::local_tempfile(fileext = ".err")
      writeLines(c("```{r}",
                   "knitr::knit_hooks$set(message = function(x, options) '')",
                   "n_record_notes <- 3L",
                   'Sys.setenv(NEOIPC_LOG_FILE = "render-child.log")',
                   paste(deparse(block), collapse = "\n"),
                   "```"), probe_qmd)
      to_slash <- function(p) gsub("\\\\", "/", p)
      writeLines(c(
        "suppressPackageStartupMessages(library(knitr))",
        sprintf("knitr::knit(\"%s\", \"%s\", quiet = TRUE)",
                to_slash(probe_qmd), to_slash(probe_out))), probe_driver)
      status <- system2(
        file.path(R.home("bin"), "Rscript"),
        c("--vanilla", shQuote(probe_driver)),
        stdout = FALSE, stderr = probe_err)
      expect_equal(status, 0L)
      err <- paste(readLines(probe_err, warn = FALSE), collapse = "\n")
      expect_match(err,
        "WARN [patient-data-report] The record holds 3 free-text note(s).",
        fixed = TRUE)
    }
  }
})

test_that("the generator counts exactly the notes its copy carries", {
  ds <- fixture_import_pdr_cancelled_stays()
  patient <- ds$patients |> dplyr::filter(patient_id == "PAT_1")
  pk <- patient$patient_key
  n <- r_assignment_value(
    report_path("Patient-Data-Report", "Generate-PatientData.R"),
    "n_record_notes", list(ds = ds, pk = pk),
    defs = c("patient_note_tables", "strip_staff_keys", "staff_key_columns"))
  own_enrollments <- ds$enrollments |> dplyr::filter(patient_key == pk)
  own_events <- ds$events |> dplyr::filter(patient_key == pk)
  expect_equal(n,
    nrow(ds$enrollment_notes |>
      dplyr::filter(.data$enrollment_key %in% own_enrollments$enrollment_key)) +
      nrow(ds$eventNotes |>
        dplyr::filter(.data$event_key %in% own_events$event_key)))
})

test_that("the generator counts no notes for an older dataset without the slots", {
  ds <- fixture_import_pdr_cancelled_stays()
  ds$enrollment_notes <- NULL
  ds$eventNotes <- NULL
  patient <- ds$patients |> dplyr::filter(patient_id == "PAT_1")
  pk <- patient$patient_key
  n <- r_assignment_value(
    report_path("Patient-Data-Report", "Generate-PatientData.R"),
    "n_record_notes", list(ds = ds, pk = pk),
    defs = c("patient_note_tables", "strip_staff_keys", "staff_key_columns"))
  expect_equal(n, 0L)
})

# Both callers of the import ask it for the notes of stays and of forms.
# Without the forms' notes the copy could hold a form whose note was never
# even read, and the record would promise notes it does not print.
test_that("both callers ask the import for notes on stays and on forms", {
  opts <- report_dataset_options("Patient-Data-Report", list(
    department_code = "TEST_DEP",
    locale = "C"))
  expect_true(all(c("enrollments", "events") %in% opts$include_notes))
  gopts <- r_assignment_value(
    report_path("Patient-Data-Report", "Generate-PatientData.R"), "ds_opt",
    list(department_code = "TEST_DEP"))
  expect_true(all(c("enrollments", "events") %in% gopts$include_notes))
})

# The whole copy the generator builds for one patient, read from its own
# top-level `result` assignment through the same window that first evaluates
# the helpers it calls.
generator_result <- function(ds, patient_id) {
  patient <- ds$patients |> dplyr::filter(patient_id == !!patient_id)
  pk <- patient$patient_key
  department <- ds$metadata$departments |>
    dplyr::filter(department_key == patient$department_key)
  r_assignment_value(
    report_path("Patient-Data-Report", "Generate-PatientData.R"), "result",
    list(ds = ds, pk = pk, patient = patient, department = department),
    defs = c("patient_note_tables", "patient_result", "strip_staff_keys",
             "patient_unknown_names", "staff_key_columns"))
}

test_that("the copy holds the stays of exactly its patient, cancelled ones included", {
  ds <- fixture_import_pdr_cancelled_stays()
  res <- generator_result(ds, "PAT_1")
  own <- ds$patients |> dplyr::filter(patient_id == "PAT_1")
  own_enrollments <- ds$enrollments |>
    dplyr::semi_join(own, by = "patient_key")
  expect_equal(nrow(res$enrollment), nrow(own_enrollments))
  expect_true(all(res$enrollment$patient_key == own$patient_key))
  # The cancelled stay of this person stands in the copy: the Article 15
  # answer is the whole record, cancellation included.
  expect_gt(sum(res$enrollment$status == "CANCELLED"), 0L)
})

test_that("the copy carries no staff attribution on any of its tables", {
  ds <- fixture_import_pdr_cancelled_stays()
  for (patient_id in c("PAT_1", "PAT_2", "PAT_3")) {
    res <- generator_result(ds, patient_id)
    tables <- Filter(is.data.frame, res)
    expect_gt(length(tables), 5L)
    for (nm in names(tables)) {
      hits <- grep("(?:^|_)(storedBy|createdBy|updatedBy|completedBy)$",
        names(tables[[nm]]), value = TRUE)
      expect_equal(hits, character(),
        info = paste("table", nm, "of", patient_id))
    }
  }
})

test_that("the copy holds the typed names of unlisted infectious agents", {
  ds <- fixture_import_pdr_cancelled_stays()
  res <- generator_result(ds, "PAT_1")
  # The words the hospital wrote for the agents the catalogue does not hold
  # stand in the copy, exactly as stored.
  expect_equal(sort(res$unknownPathogenNames$name),
    sort(c("Staphylococcus <coagulase> \\ negative",
           "Enterococcus <draft> sp.")))
  # A patient without findings carries the table as empty, its columns kept.
  other <- generator_result(ds, "PAT_3")
  expect_equal(nrow(other$unknownPathogenNames), 0L)
  expect_equal(names(other$unknownPathogenNames),
    names(res$unknownPathogenNames))
})

test_that("the copy keeps one shape whichever patient it is built for", {
  ds <- fixture_import_pdr_cancelled_stays()
  res <- generator_result(ds, "PAT_1")
  for (patient_id in c("PAT_2", "PAT_3")) {
    other <- generator_result(ds, patient_id)
    expect_equal(names(other), names(res))
    for (nm in names(res)) {
      if (is.data.frame(res[[nm]])) {
        expect_identical(names(other[[nm]]), names(res[[nm]]),
          info = paste(nm, "for", patient_id))
      }
    }
  }
})

test_that("the announcement counts the notes of the record it is built for", {
  ds <- fixture_import_pdr_cancelled_stays()
  gen_path <- report_path("Patient-Data-Report", "Generate-PatientData.R")
  # The patient without a single note announces none: the count follows the
  # record, not some other patient's notes.
  quiet <- ds$patients |> dplyr::filter(patient_id == "PAT_3")
  n_quiet <- r_assignment_value(gen_path, "n_record_notes",
    list(ds = ds, pk = quiet$patient_key),
    defs = c("patient_note_tables", "strip_staff_keys", "staff_key_columns"))
  expect_equal(n_quiet, 0L)
  patient <- ds$patients |> dplyr::filter(patient_id == "PAT_1")
  pk <- patient$patient_key
  n <- r_assignment_value(gen_path, "n_record_notes",
    list(ds = ds, pk = pk),
    defs = c("patient_note_tables", "strip_staff_keys", "staff_key_columns"))
  expect_gt(n, 0L)
})

# The exported moments carry their zone: a copy read on another machine
# places the notes at the same instants, whichever timezone it runs in.
test_that("the exported copy stamps its moments with their zone", {
  ds <- fixture_import_pdr_cancelled_stays()
  res <- generator_result(ds, "PAT_1")
  out <- r_assignment_value(
    report_path("Patient-Data-Report", "Generate-PatientData.R"), "out",
    list(result = res))
  text <- paste(as.character(out), collapse = "\n")
  expect_match(text, 'storedAt": "[0-9T:.Z-]+Z"')
  expect_no_match(text, "\\+0[0-9]:00")
})
