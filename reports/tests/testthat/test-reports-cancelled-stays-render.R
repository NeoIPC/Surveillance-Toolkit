# The cancelled-stay companion render tests. They drive the two reports' own
# chunks over the datasets captured by `generate-cancelled-stays-import.R`
# and read what the rendered document body says about a cancelled stay. The
# Patient Data Report answers access requests under GDPR Article 15, so every
# stay of the person must appear — cancelled ones included — each with its
# own admission form, and a reader must be able to tell a cancelled stay from
# an ended one without knowing DHIS2's statuses. The Validation Report
# validates the cancelled stays too, so every problem it lists under a
# cancelled stay must name the stay as cancelled. The expected dates, labels,
# and wordings are computed from the fixture and the reports' own string
# resources, never written out as literals.
#
# The reports read their data through `neoipcr::import_dhis2()`, the
# repository's sanctioned boundary: these tests stand that call in for with
# the captured dataset, as the fixture doctrine allows, and read everything
# else from the reports' own files. The import call is never asserted on.

suppressPackageStartupMessages(library(neoipcr))

# The import never runs in these tests, but the setup chunks build their
# connection options as every render's does, and the engine reads a personal
# access token of its checked shape there; this synthetic value stands in for
# the test process alone and reaches no network.
TEST_DHIS2_TOKEN <- paste0("d2pat_", "abcdefghij0123456789ABCDEFGHIJKL",
  "0123456789")

# Evaluate a chunk as the render evaluates it and return its body: a chunk
# writes prose with `cat()` and can end with a visible table value, which the
# render prints; here the value is printed the same way so both reach one
# text. `build_labelled_chunk` evaluates in the global environment, where the
# driven report chunks read their data. The asymmetry to keep in mind: an
# `eval` reached through a function prints only the value it returns, while a
# render prints every visible top-level value of the chunk — a bare table
# placed mid-chunk would render yet not reach this harness, so the reports
# print what they build inside loops and end their chunks with the table.
render_body <- function(path, label) {
  out <- utils::capture.output({
    value <- build_labelled_chunk(path, label, preceding = FALSE)
    if (!is.null(value)) print(value)
  })
  paste(out, collapse = "\n")
}

# Evaluate one setup chunk, swallowing the visible value an assignment at
# its end would otherwise print.
run_setup <- function(path, label) {
  invisible(utils::capture.output(
    build_labelled_chunk(path, label, preceding = FALSE)))
}

# The global-environment cleanup the render tests share: the driven chunks
# assign as the render assigns, and everything a run adds is removed again.
local_globals <- function() {
  before <- ls(globalenv(), all.names = TRUE)
  withr::defer({
    added <- setdiff(ls(globalenv(), all.names = TRUE), before)
    if (length(added)) rm(list = added, envir = globalenv())
  }, envir = parent.frame())
}

# The document parts under the headings of one level: a run of text between
# one heading line at that level and the next, so an assertion can take a
# stay's whole section, sub-headings inside it included.
listing_parts <- function(text, level) {
  strsplit(paste0("\n", text, "\n"), paste0("(?m)^", level, " "),
    perl = TRUE)[[1]]
}

# The English month-name formatter, read from a render harness's string
# resources before the harness is taken down again.
named_dates <- function(dates, sR) {
  vapply(as.Date(dates), function(d) format_date_named(d, sR), character(1))
}

# The Patient Data Report's sections for one patient, rendered over the
# captured dataset. The chunk order is the render's: the setup's Data Import
# and Filter to patient first — knitr evaluates the content file's guard
# options at extraction, so the guard names must exist before any content
# chunk is read. The English string resources are read as the render reads
# them, from the report directory.
pdr_page <- function(patient_id, ds) {
  # The report directory first: `report_path` resolves against the test
  # directory, as everywhere else in the suite.
  setup <- report_path("Patient-Data-Report", "_setup.qmd")
  content <- report_path("Patient-Data-Report", "_content.qmd")
  local_globals()
  old <- setwd(report_path("Patient-Data-Report"))
  # Registered before the string layer can throw, so the working directory
  # is restored on the failure path too — the harness guards this hazard by
  # name.
  on.exit(setwd(old))
  source("../common/helpers.R")
  source("../common/logging.R")
  locale <<- "en"
  localeObj <<- list(language = "en")
  sR <<- get_string_resources(localeObj)
  setwd(old)
  params <<- list(patientId = patient_id, departmentCode = "DEP_1",
    dhis2Scheme = "https", dhis2Hostname = "dhis2.example.org",
    dhis2Port = NULL, dhis2Path = NULL)
  testthat::local_mocked_bindings(
    import_dhis2 = function(connection_options, dataset_options) ds,
    .package = "neoipcr")
  withr::local_envvar(NEOIPC_DHIS2_TOKEN = TEST_DHIS2_TOKEN)
  run_setup(setup, "Data Import")
  run_setup(setup, "Filter to patient")

  # What the record holds for each stay, in the order the render must show
  # them: the stay's own admission form joined by way of its event, so a
  # value never stands at the wrong stay's heading.
  form_events <- admission |>
    dplyr::inner_join(
      events |> dplyr::select("event_key", "enrollment_key"),
      dplyr::join_by("event_key"))
  stay_details <- enrollment |>
    dplyr::arrange(.data$enrolledAt) |>
    dplyr::left_join(
      form_events |>
        dplyr::select("enrollment_key", "event_key",
          dplyr::any_of(c("type", "dol"))),
      dplyr::join_by("enrollment_key")) |>
    dplyr::mutate(
      date_label = named_dates(.data$enrolledAt, sR),
      cancelled = .data$status == "CANCELLED",
      has_form = !is.na(.data$event_key),
      # `.keep = "none"` retains only the new columns, so the form's type
      # must be carried through the mutate by name to survive into the
      # assertions.
      form_type = .data$type,
      .keep = "none")

  end_details <- surveillance_end |>
    dplyr::inner_join(
      events |> dplyr::select("event_key", "occurredAt"),
      dplyr::join_by("event_key")) |>
    dplyr::arrange(.data$occurredAt) |>
    dplyr::mutate(
      date_label = named_dates(.data$occurredAt, sR),
      day_label = paste0(.data$patient_days, sR$unit_separator, sR$days),
      .keep = "none")

  list(
    stays = render_body(content, "Enrollment and Admission"),
    surveillance_end = if (nrow(surveillance_end) > 0) {
      render_body(content, "Surveillance End")
    } else {
      ""
    },
    audit = render_body(content, "Audit Trail"),
    demographics = render_body(content, "Demographics"),
    stay_details = stay_details,
    end_details = end_details,
    audit_dates = named_dates(sort(unique(events$occurredAt)), sR),
    admission_type_labels = sR$admission_type,
    day_of_life_field = sR$field$day_of_life,
    cancel_note = sR$stay_cancelled_notice,
    sR = sR)
}

# The admission type's label as the report's own mapping names it.
pdr_admission_label <- function(labels, code) {
  key <- switch(as.character(code),
    "1" = "delivery_room", "2" = "day_of_birth",
    "3" = "after_day_of_birth", as.character(code))
  labels[[key]] %||% as.character(code)
}

test_that("the Patient Data Report renders every stay of the patient, cancelled ones named", {
  ds <- fixture_import_pdr_cancelled_stays()
  page <- pdr_page("PAT_1", ds)

  # The record under Article 15 is the whole record: four stays, each under
  # its own heading.
  details <- page$stay_details
  expect_equal(nrow(details), 4L)
  parts <- listing_parts(page$stays, "###")
  for (i in seq_len(nrow(details))) {
    hit <- parts[grepl(details$date_label[i], parts, fixed = TRUE)]
    expect_equal(length(hit), 1L,
      label = paste("stay of", details$date_label[i], "renders once"))
  }

  # The cancellation is said in words a reader of the copy understands, at
  # each cancelled stay and only at them.
  expect_true(is.character(page$cancel_note))
  for (i in seq_len(nrow(details))) {
    hit <- parts[grepl(details$date_label[i], parts, fixed = TRUE)]
    if (details$cancelled[i]) {
      expect_match(hit[[1]], page$cancel_note, fixed = TRUE)
    } else {
      expect_no_match(hit[[1]], page$cancel_note, fixed = TRUE)
    }
  }

  # Each stay shows its own admission form: the completed stays their types,
  # and the cancelled stay whose form stayed open keeps that form's values;
  # the stay with no form shows none.
  for (i in seq_len(nrow(details))) {
    hit <- parts[grepl(details$date_label[i], parts, fixed = TRUE)]
    if (details$has_form[i]) {
      expect_match(hit[[1]], page$day_of_life_field, fixed = TRUE)
      if (!is.na(details$form_type[i])) {
        expect_match(hit[[1]],
          pdr_admission_label(page$admission_type_labels, details$form_type[i]),
          fixed = TRUE)
      }
    } else {
      expect_no_match(hit[[1]], page$day_of_life_field, fixed = TRUE)
    }
  }

  # Both surveillance-end forms render, not one: date and patient days of
  # each stay that ended under surveillance.
  for (i in seq_len(nrow(page$end_details))) {
    expect_match(page$surveillance_end, page$end_details$date_label[i],
      fixed = TRUE)
    expect_match(page$surveillance_end, page$end_details$day_label[i],
      fixed = TRUE)
  }

  # The audit trail holds the cancelled stay's stored events too.
  for (d in page$audit_dates) {
    expect_match(page$audit, d, fixed = TRUE)
  }
})

test_that("the Patient Data Report renders a patient held by a cancelled stay alone", {
  ds <- fixture_import_pdr_cancelled_stays()
  page <- pdr_page("PAT_2", ds)

  expect_match(page$demographics, "PAT_2", fixed = TRUE)
  expect_equal(nrow(page$stay_details), 1L)
  expect_true(page$stay_details$cancelled)
  expect_match(page$stays, page$stay_details$date_label[1], fixed = TRUE)
  expect_match(page$stays, page$cancel_note %||% "<<missing>>",
    fixed = TRUE)
  expect_match(page$stays, page$day_of_life_field, fixed = TRUE)
  expect_equal(page$surveillance_end, "")
})

# The Validation Report's problems listing over the captured dataset, driven
# chunk by chunk as the render drives it. The locale chunk stands in by
# assignment here, as the render harness always stands in for it, so the
# test process keeps its own locale. The listing is what the report writes;
# `problem_results` rides beside it so the test names the stays by what the
# run itself recorded.
vr_listing <- function(ds) {
  local_globals()
  # The Validation Report's chunks read their string resources by paths
  # relative to the report directory, so the whole drive runs there, reading
  # each file's regions from one purl.
  old <- setwd(report_path("Validation-Report"))
  on.exit(setwd(old))
  source("../common/helpers.R")
  source("../common/logging.R")
  locale <<- "en"
  localeObj <<- list(language = "en")
  language <<- "en"
  sR <<- get_string_resources(localeObj)
  departmentFilter <<- "DEP_1"
  support_email_address <<- "NeoIPC-Support@charite.de"
  params <<- list(departmentFilter = "DEP_1", dhis2Scheme = "https",
    dhis2Hostname = "dhis2.example.org", dhis2Port = NULL, dhis2Path = NULL,
    dhis2PublicBaseUrl = "https://dhis2.example.org", includeTestData = TRUE,
    applyValidationExceptions = NULL, validationExceptionFile = NULL,
    validationExceptionFileUploadedAt = NULL, rules = NULL)
  withr::local_envvar(NEOIPC_DHIS2_TOKEN = TEST_DHIS2_TOKEN)
  src_setup <- knitr::purl("_setup.qmd", quiet = TRUE,
    output = tempfile(fileext = ".R"))
  src_problems <- knitr::purl("_problems.qmd", quiet = TRUE,
    output = tempfile(fileext = ".R"))
  for (file in c("_mapping.qmd", "_problem_text.qmd")) {
    purled <- knitr::purl(file, quiet = TRUE, output = tempfile(fileext = ".R"))
    eval(parse(text = paste(readLines(purled, warn = FALSE),
      collapse = "\n")), envir = globalenv())
  }
  eval_chunk_region(src_setup, "Check the rule sentences")
  testthat::local_mocked_bindings(
    import_dhis2 = function(connection_options, dataset_options) ds,
    .package = "neoipcr")
  eval_chunk_region(src_setup, "Data Import")
  eval_chunk_region(src_setup, "Filter metadata to in-scope departments")
  eval_chunk_region(src_setup, "Validate")
  # One `c()` before the paste: two vectors in one `paste` would join them
  # element-wise with a space between, which puts a space before every
  # heading, as the Aggregating region emits nothing of its own.
  listing <- paste(c(
    capture.output(eval_chunk_region(src_problems, "Aggregating problems")),
    capture.output(eval_chunk_region(src_problems, "Write problems"))),
    collapse = "\n")
  cancelled_keys <- ds$enrollments |>
    dplyr::filter(.data$status == "CANCELLED") |>
    dplyr::pull("enrollment_key")
  findings <- problem_results |> dplyr::distinct()
  list(
    listing = listing,
    cancelled_dates_with_problems = as.character(
      findings |>
        dplyr::filter(.data$enrollment_key %in% cancelled_keys) |>
        dplyr::pull("enrollment_date") |>
        unique()),
    uncancelled_dates_with_problems = as.character(
      findings |>
        dplyr::filter(!.data$enrollment_key %in% cancelled_keys) |>
        dplyr::pull("enrollment_date") |>
        unique()),
    date_label = named_dates,
    cancel_notice = sR$stay_cancelled_notice,
    sR = sR)
}

test_that("the Validation Report names a cancelled stay at every problem it lists under it", {
  ds <- fixture_import_vr_cancelled_stays()
  run <- vr_listing(ds)

  # The premise the report must face: the cancelled stays are validated,
  # and some of their records carry problems.
  expect_true(length(run$cancelled_dates_with_problems) > 0L)

  # Every cancelled stay with a problem is named as cancelled in words, at
  # its heading; the parts are the stays' whole sections, findings included.
  expect_true(is.character(run$cancel_notice))
  parts <- listing_parts(run$listing, "####")
  for (d in run$cancelled_dates_with_problems) {
    label <- run$date_label(d, run$sR)
    expect_equal(sum(grepl(label, parts, fixed = TRUE)), 1L)
    hit <- parts[grepl(label, parts, fixed = TRUE)]
    expect_match(hit[[1]], run$cancel_notice, fixed = TRUE)
  }

  # And only at them: a stay that was never cancelled reads as a running
  # surveillance still reads. The premise holds on this record because rule
  # 47 lands on a completed stay; the assertion below says so rather than
  # letting an empty vector make the loop vacuous.
  expect_true(length(run$uncancelled_dates_with_problems) > 0L)
  for (d in run$uncancelled_dates_with_problems) {
    label <- run$date_label(d, run$sR)
    hit <- parts[grepl(label, parts, fixed = TRUE)]
    expect_equal(length(hit), 1L)
    expect_no_match(hit[[1]], run$cancel_notice, fixed = TRUE)
  }
})
