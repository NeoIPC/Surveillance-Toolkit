# The cancelled-stay companion render tests. They drive the Patient Data
# Report's own chunks over the dataset captured by
# `generate-cancelled-stays-import.R` and read what the rendered document body
# says about a cancelled stay. The Patient Data Report answers access requests
# under GDPR Article 15, so every stay of the person must appear — cancelled
# ones included — each with its own admission form, and a reader must be able
# to tell a cancelled stay from an ended one without knowing DHIS2's
# statuses. Two stays of one person can share an admission date: the copy
# then numbers their headings, in one order every section of the report
# keeps, so a value never stands under the wrong stay's heading — in the
# surveillance-end section too, where a cancelled stay is again named in
# words. A substance stored without a day count is still named on the copy,
# as are the substances of a form whose total of antibiotic days is blank,
# each under the stay of the form that records it. The expected dates,
# labels, and wordings are computed from the fixture and the report's own
# string resources, never written out as literals.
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

# The headings at one level, in the order the body carries them.
heading_lines <- function(text, level) {
  lines <- trimws(strsplit(text, "\n", fixed = TRUE)[[1]])
  sub(paste0("^", level, " "), "", lines[startsWith(lines, paste0(level, " "))],
    fixed = FALSE)
}

# The body of one section: the text from its heading line to just before the
# next heading at that level or higher. An exact heading match, so a
# numbered heading and its unnumbered sibling never share one section.
section_of <- function(text, heading, level = "###") {
  lines <- strsplit(text, "\n", fixed = TRUE)[[1]]
  start <- which(trimws(lines) == paste0(level, " ", heading))
  if (length(start) != 1L)
    return(NULL)
  later <- grep(paste0("^#{2,", nchar(level), "} "),
    lines[-seq_len(start[[1]])])
  end <- if (length(later)) start[[1]] + min(later) - 1L else length(lines) + 1L
  paste(lines[seq(start[[1]], end - 1L)], collapse = "\n")
}

# The stays of one patient in the one order every section keeps: by admission
# date, then by the stay's key; two stays sharing an admission date take
# numbered headings. Computed here independently of the report's own
# `stay_headings`, so the agreement is the contract.
expected_stay_headings <- function(enrollment, sR) {
  stays <- enrollment |>
    dplyr::arrange(.data$enrolledAt, .data$enrollment_key)
  labels <- named_dates(stays$enrolledAt, sR)
  # Numbered by the admission date itself, as the report numbers: a printed
  # label that leaves the year out must not merge two years into one group.
  dates <- as.character(stays$enrolledAt)
  shared <- duplicated(dates) | duplicated(dates, fromLast = TRUE)
  number <- ave(seq_along(dates), dates, FUN = seq_along)
  stays$heading <- ifelse(shared, paste0(labels, " (", number, ")"), labels)
  stays
}

# The English month-name formatter, read from a render harness's string
# resources before the harness is taken down again.
named_dates <- function(dates, sR) {
  vapply(as.Date(dates), function(d) format_date_named(d, sR), character(1))
}

# A day count as the report writes it.
day_label_of <- function(n, sR) paste0(n, sR$unit_separator, sR$days)

# The Patient Data Report's sections for one patient, rendered over the
# captured dataset. The chunk order is the render's: the setup's Data Import
# and Filter to patient first — knitr evaluates the content file's guard
# options at extraction, so the guard names must exist before any content
# chunk is read. The English string resources are read as the render reads
# them, from the report directory. `list_names` gives the names of NeoIPC's
# lists in the report's language.
pdr_page <- function(patient_id, ds, list_names = list()) {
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
  source("../common/list-names.R")
  locale <<- "en"
  localeObj <<- list(language = "en")
  sR <<- get_string_resources(localeObj)
  list_names <<- list_names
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
  # value never stands at the wrong stay's heading. The headings are
  # numbered here by the rule of the shared order, independently of any
  # heading the report computes.
  stays <- expected_stay_headings(enrollment, sR)
  stay_details <- stays |>
    dplyr::left_join(
      admission |>
        dplyr::inner_join(
          events |> dplyr::select("event_key", "enrollment_key"),
          dplyr::join_by("event_key")) |>
        dplyr::select("enrollment_key", "event_key",
          dplyr::any_of(c("type", "dol"))),
      dplyr::join_by("enrollment_key")) |>
    dplyr::transmute(
      stay_key = .data$enrollment_key,
      heading = .data$heading,
      cancelled = .data$status == "CANCELLED",
      has_form = !is.na(.data$event_key),
      form_type = .data$type)

  # The surveillance-end forms in that same order, each carrying its stay's
  # status for the cancellation wordings.
  end_details <- stays |>
    dplyr::inner_join(
      surveillance_end |>
        dplyr::inner_join(
          events |> dplyr::select("event_key", "enrollment_key",
            "occurredAt"),
          dplyr::join_by("event_key")),
      dplyr::join_by("enrollment_key")) |>
    dplyr::transmute(
      heading = .data$heading,
      cancelled = .data$status == "CANCELLED",
      day_label = purrr::map_chr(.data$patient_days,
        \(n) day_label_of(n, sR)))

  # The substances each surveillance-end form stores, under the heading of
  # the stay that form ends: a name stands on the copy even where its day
  # count does not.
  substance_by_stay <- substance_days |>
    dplyr::inner_join(
      events |> dplyr::select("event_key", "enrollment_key"),
      dplyr::join_by("event_key")) |>
    dplyr::inner_join(
      ds$metadata$options |>
        dplyr::filter(.data$optionSet_code ==
          "NEOIPC_ANTIMICROBIAL_SUBSTANCES") |>
        dplyr::select(substance_code = "code", display_name = "displayName"),
      dplyr::join_by("substance_code"))

  list(
    stays = render_body(content, "Enrollment and Admission"),
    # Rendered for every patient the harness shows, so a patient without
    # end forms has a section of its own to assert on, not an empty string.
    surveillance_end = render_body(content, "Surveillance End"),
    audit = render_body(content, "Audit Trail"),
    demographics = render_body(content, "Demographics"),
    # The first chunk names the infectious agents that the second one prints.
    sepsis = paste0(render_body(content, "Infections"),
                    render_body(content, "BSI")),
    stay_details = stay_details,
    end_details = end_details,
    substance_by_stay = substance_by_stay,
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

  # The record under Article 15 is the whole record: five stays, each under
  # its own heading, in the one order every section keeps — by date, then
  # stay key — with the two stays sharing an admission date numbered so the
  # copy cannot let them change places.
  details <- page$stay_details
  expect_equal(nrow(details), 5L)
  expect_equal(heading_lines(page$stays, "###"), details$heading)

  # The cancellation is said in words a reader of the copy understands, at
  # each cancelled stay and only at them.
  expect_true(is.character(page$cancel_note))
  for (i in seq_len(nrow(details))) {
    section <- section_of(page$stays, details$heading[i])
    expect_false(is.null(section),
      label = paste("stay", details$heading[i], "renders once"))
    if (details$cancelled[i]) {
      expect_match(section, page$cancel_note, fixed = TRUE)
    } else {
      expect_no_match(section, page$cancel_note, fixed = TRUE)
    }

    # Each stay shows its own admission form: the completed stays their
    # types, and the cancelled stays whose forms stayed open keep those
    # forms' values; the stay with no form shows none.
    if (details$has_form[i]) {
      expect_match(section, page$day_of_life_field, fixed = TRUE)
      if (!is.na(details$form_type[i])) {
        expect_match(section,
          pdr_admission_label(page$admission_type_labels, details$form_type[i]),
          fixed = TRUE)
      }
    } else {
      expect_no_match(section, page$day_of_life_field, fixed = TRUE)
    }
  }
})

test_that("the surveillance-end section keeps the shared stay order and names each stay's substances under its own heading", {
  ds <- fixture_import_pdr_cancelled_stays()
  page <- pdr_page("PAT_1", ds)

  # The surveillance-end headings stand in the same order, with the same
  # numbering, as the stay headings of the admission section.
  expect_equal(heading_lines(page$surveillance_end, "###"),
    page$end_details$heading)

  # Each end form shows its own patient days, and its stay's cancellation
  # stands under its heading.
  for (i in seq_len(nrow(page$end_details))) {
    ed <- page$end_details[i, ]
    section <- section_of(page$surveillance_end, ed$heading)
    expect_false(is.null(section))
    expect_match(section, ed$day_label, fixed = TRUE)
    if (ed$cancelled) {
      expect_match(section, page$cancel_note, fixed = TRUE)
    } else {
      expect_no_match(section, page$cancel_note, fixed = TRUE)
    }
  }

  # The substances of the birth stay's form: the one with a day count shows
  # name and days, and the one stored without days shows its name without a
  # day count — the copy keeps what the form holds. The stay is found by
  # that stored substance, never by a date written here.
  substances <- page$substance_by_stay |>
    dplyr::inner_join(
      page$stay_details |>
        dplyr::transmute(enrollment_key = .data$stay_key,
          heading = .data$heading),
      dplyr::join_by("enrollment_key"))
  without_days <- substances |> dplyr::filter(is.na(.data$days))
  expect_equal(nrow(without_days), 1L)
  birth_heading <- without_days$heading[[1]]
  birth <- substances |> dplyr::filter(.data$heading == birth_heading)
  expect_equal(nrow(birth), 2L)
  with_days <- birth |> dplyr::filter(!is.na(.data$days))
  expect_equal(nrow(with_days), 1L)
  birth_section <- section_of(page$surveillance_end, birth_heading)
  # The day count is asserted on the substance's own line, not anywhere in
  # the section: the form's total of antibiotic days stands in the same
  # section and could otherwise carry a wrong day count's assertion.
  with_days_line <- grep(with_days$display_name[[1]],
    strsplit(birth_section, "\n", fixed = TRUE)[[1]], fixed = TRUE,
    value = TRUE)
  expect_equal(length(with_days_line), 1L)
  expect_match(with_days_line, day_label_of(with_days$days[[1]], page$sR),
    fixed = TRUE)
  # The birth form's own total of antibiotic days stands as its own line;
  # its value differs from the one substance's days, so the two lines hold
  # each other out.
  expect_match(birth_section,
    paste0("**", page$sR$field$antibiotic_days), fixed = TRUE)
  stored_name <- without_days$display_name[[1]]
  name_lines <- grep(stored_name, strsplit(birth_section, "\n",
    fixed = TRUE)[[1]], fixed = TRUE, value = TRUE)
  expect_gte(length(name_lines), 1L)
  for (line in name_lines) {
    expect_no_match(line, page$sR$days, fixed = TRUE)
  }

  # Each substance stands under the stay of the form that records it: the
  # birth stay's names appear nowhere in the sections of the later stays,
  # and the later completed stay's own substance stands under its own
  # heading.
  later_completed <- page$end_details |>
    dplyr::filter(!.data$cancelled, .data$heading != birth_heading)
  expect_equal(nrow(later_completed), 1L)
  later_heading <- later_completed$heading[[1]]
  later_section <- section_of(page$surveillance_end, later_heading)
  later_substances <- substances |>
    dplyr::filter(.data$heading == later_heading)
  expect_equal(nrow(later_substances), 1L)
  # This form's total of antibiotic days is blank, and the substance stands
  # on the copy with its own stored days: the name's line carries the days,
  # and the form's total line is absent.
  later_line <- grep(later_substances$display_name[[1]],
    strsplit(later_section, "\n", fixed = TRUE)[[1]], fixed = TRUE,
    value = TRUE)
  expect_equal(length(later_line), 1L)
  expect_match(later_line, day_label_of(later_substances$days[[1]],
    page$sR), fixed = TRUE)
  expect_no_match(later_section,
    paste0("**", page$sR$field$antibiotic_days), fixed = TRUE)
  for (other in page$end_details$heading[
      page$end_details$heading != later_heading]) {
    other_section <- section_of(page$surveillance_end, other)
    expect_no_match(other_section, later_substances$display_name[[1]],
      fixed = TRUE)
  }
  for (other in page$end_details$heading[page$end_details$heading !=
      birth_heading]) {
    other_section <- section_of(page$surveillance_end, other)
    for (nm in birth$display_name) {
      expect_no_match(other_section, nm, fixed = TRUE)
    }
  }

  # The audit trail holds the cancelled stays' stored events too.
  for (d in page$audit_dates) {
    expect_match(page$audit, d, fixed = TRUE)
  }
})

test_that("the copy names each substance in the report's language, and one without a translation as DHIS2 does", {
  ds <- fixture_import_pdr_cancelled_stays()
  english <- pdr_page("PAT_1", ds)
  stored <- unique(english$substance_by_stay[c("substance_code", "display_name")])
  expect_gt(nrow(stored), 1L)
  german <- stats::setNames(paste0(stored$display_name[-1L], "-Salz"),
                            stored$substance_code[-1L])
  page <- pdr_page("PAT_1", ds, list_names = list(antibiotics = german))
  expected <- english$surveillance_end
  for (name in stored$display_name[-1L])
    expected <- gsub(paste0("  - ", name), paste0("  - ", name, "-Salz"),
                     expected, fixed = TRUE)
  expect_false(identical(expected, english$surveillance_end))
  expect_identical(page$surveillance_end, expected)
})

test_that("the copy names each infectious agent in the report's language, and one without a translation in English", {
  ds <- fixture_import_pdr_cancelled_stays()
  # The two findings of the record, of which one was a group of infectious
  # agents, each in a sepsis of its own.
  agents <- neoipcr::get_infectious_agents()
  name <- "Coagulase-negative staphylococci"
  ds$infectiousAgentFindings$pathogen_key[1L] <- agents$id[agents$name == name]
  ds$sepsisData <- dplyr::add_row(
    ds$sepsisData, event_key = ds$infectiousAgentFindings$event_key)
  english <- pdr_page("PAT_1", ds)$sepsis
  expect_match(english, paste0("|", name), fixed = TRUE)
  expect_match(english, "|Clostridium tetani", fixed = TRUE)
  # As long as the English name, so that the table is as wide.
  german <- "Koagulase-neg. Staphylokokken..."
  expect_identical(nchar(german), nchar(name))
  page <- pdr_page("PAT_1", ds, list_names = list(
    infectious_agents = stats::setNames(german, name)))
  expect_identical(page$sepsis, gsub(name, german, english, fixed = TRUE))
})

test_that("the import asks for the names in the language alone, as DHIS2 knows it", {
  asked <- NULL
  testthat::local_mocked_bindings(
    import_dhis2 = function(connection_options, dataset_options) {
      asked <<- dataset_options
      rlang::abort("asked", class = "asked")
    }, .package = "neoipcr")
  withr::local_envvar(NEOIPC_DHIS2_TOKEN = TEST_DHIS2_TOKEN)
  setup <- report_path("Patient-Data-Report", "_setup.qmd")
  local_globals()
  old <- setwd(report_path("Patient-Data-Report"))
  source("../common/helpers.R")
  setwd(old)
  locale <<- "de_DE.UTF-8"
  localeObj <<- parse_locales(locale)[[1]]
  params <<- list(patientId = "PAT_1", departmentCode = "DEP_1",
                  dhis2Scheme = "https", dhis2Hostname = "dhis2.example.org",
                  dhis2Port = NULL, dhis2Path = NULL)
  expect_error(run_setup(setup, "Data Import"), class = "asked")
  expect_identical(asked$locale, "de")
  expect_true(asked$translate)
})

test_that("the Patient Data Report renders a patient held by a cancelled stay alone", {
  ds <- fixture_import_pdr_cancelled_stays()
  page <- pdr_page("PAT_2", ds)

  expect_match(page$demographics, "PAT_2", fixed = TRUE)
  expect_equal(nrow(page$stay_details), 1L)
  expect_true(page$stay_details$cancelled)
  # A lone stay shares no date and takes no number.
  expect_equal(heading_lines(page$stays, "###"), page$stay_details$heading)
  section <- section_of(page$stays, page$stay_details$heading)
  expect_match(section, page$cancel_note, fixed = TRUE)
  expect_match(section, page$day_of_life_field, fixed = TRUE)
  # The body is empty because the report's own chunk guard skips the section
  # for a patient without end forms — the harness renders every chunk
  # unconditionally and never substitutes the empty string itself.
  expect_equal(page$surveillance_end, "")
})
