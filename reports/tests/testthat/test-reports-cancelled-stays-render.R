# The cancelled-stay companion render tests. They drive the Patient Data
# Report's own chunks over the dataset captured by
# `generate-cancelled-stays-import.R` and read what the rendered document body
# says about a cancelled stay. The Patient Data Report answers access requests
# under GDPR Article 15, so every stay of the person must appear — cancelled
# ones included — each with its own admission form, and a reader must be able
# to tell a cancelled stay from an ended one without knowing DHIS2's
# statuses. Two stays of one person can share an admission date: the copy
# then numbers their headings by the moment each stay was recorded, in one
# order every section of the report keeps, so a value never stands under the
# wrong stay's heading — in the surveillance-end section too, where a
# cancelled stay is again named in words. A substance stored without a day
# count is still named on the copy, as are the substances of a form whose
# total of antibiotic days is blank, each under the stay of the form that
# records it; a day count stored without a substance is named as such. Every
# infection form and every operation names the stay it was made on, so an
# infection on a cancelled stay cannot drift to another stay, and a form that
# holds no value at all still shows its stay, its date and that nothing
# further is recorded — as does a form entered back without its date, and a
# stay whose admission date was left empty, neither printing a bare NA. The internal notes of stays and forms are the
# person's data as much as any stored value: their text and their moment of
# storage reach the copy, never their author. The expected dates, labels, and
# wordings are computed from the fixture and the report's own string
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

# The parts of a section in the order they stand, split at the bold stay
# lines: each part runs from one line reading "**<prefix><heading>**" — the
# stay named by itself in bold, as the report's `stay_from` string words it —
# to just before the next such line, and carries the heading that line
# names. The prefix comes from the report's own string resources, never from
# a literal.
stay_blocks <- function(text, prefix) {
  lines <- strsplit(text, "\n", fixed = TRUE)[[1]]
  starts <- grep(paste0("^\\*\\*", prefix), lines)
  if (length(starts) == 0) return(NULL)
  ends <- c(starts[-1] - 1L, length(lines))
  lapply(seq_along(starts), function(i) {
    block_lines <- lines[starts[[i]]:ends[[i]]]
    list(
      heading = trimws(sub("\\*\\*$", "",
        sub(paste0("^\\*\\*", prefix), "", block_lines[[1]]))),
      text = paste(block_lines, collapse = "\n"))
  })
}

# The parts of a section in the order they stand, split at every heading
# line at the given level: a section that shows one form per heading — the
# surveillance-end section shows one per end form — repeats a heading the
# number of forms it holds, so `section_of`, which insists on uniqueness,
# cannot address those parts.
form_sections <- function(text, level = "###") {
  lines <- strsplit(text, "\n", fixed = TRUE)[[1]]
  starts <- grep(paste0("^", level, " "), lines)
  if (length(starts) == 0) return(NULL)
  ends <- c(starts[-1] - 1L, length(lines))
  lapply(seq_along(starts), function(i) {
    list(
      heading = trimws(sub(paste0("^", level, " "), "",
        lines[[starts[[i]]]])),
      text = paste(lines[starts[[i]]:ends[[i]]], collapse = "\n"))
  })
}

# The one part of a `form_sections` split that stands under `heading` and
# shows `date_label` — the date of the form the part renders.
form_section_of <- function(sections, heading, date_label) {
  at <- which(vapply(sections,
    \(f) identical(f$heading, heading) &&
      grepl(date_label, f$text, fixed = TRUE), logical(1)))
  expect_equal(length(at), 1L)
  sections[[at]]$text
}

# The helpers' escape of a stored text, loaded fresh for the assertions
# that must state what the escaped text reads. Loading it here keeps the
# test honest about the helper it expects the report to use.
report_helpers_env <- function() {
  h <- new.env()
  sys.source(report_path("common", "helpers.R"), envir = h)
  h
}

# The words the copy uses to name a stay by itself, built from the report's
# own string so the assertions state what the copy must read.
stay_from_line <- function(heading, sR) {
  as.character(report_helpers_env()$interpolate_translation(
    sR$stay_from, date = heading))
}

# The stays of one patient in the one order every section keeps: by admission
# date, then by the moment the stay was recorded, then by the stay's key; two
# stays sharing an admission date take numbered headings. Computed here
# independently of the report's own `stay_headings`, so the agreement is the
# contract.
expected_stay_headings <- function(enrollment, sR) {
  # The creation stamp is read when present and the order falls back to the
  # remaining keys when the record was read without timestamps, as the
  # report's rule does.
  order_on <- intersect(c("enrolledAt", "createdAt", "enrollment_key"), names(enrollment))
  stays <- dplyr::arrange(enrollment, dplyr::pick(dplyr::all_of(order_on)))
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
  # The render reaches this chunk before every section; a standalone chunk
  # evaluation needs the printers it defines, and its end — a function
  # definition — prints nothing of the copy, so it goes through the
  # value-swallowing helper.
  run_setup(content, "Form Printers")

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
      enrolled_at = .data$enrolledAt,
      created = if ("createdAt" %in% names(stays)) .data$createdAt else NA,
      cancelled = .data$status == "CANCELLED",
      has_form = !is.na(.data$event_key),
      form_type = .data$type,
      form_dol = .data$dol)

  # The surveillance-end forms in that same order — every form of the stage,
  # whether or not the stage's table holds its row — each carrying its stay's
  # status for the cancellation wordings, its own date, and its day count as
  # the report writes it where the form stores one.
  end_details <- stays |>
    dplyr::inner_join(
      events |>
        dplyr::filter(.data$event_type_key == "end") |>
        dplyr::select("event_key", "enrollment_key", form_at = "occurredAt") |>
        dplyr::left_join(surveillance_end, dplyr::join_by("event_key")),
      dplyr::join_by("enrollment_key")) |>
    dplyr::transmute(
      event_key = .data$event_key,
      heading = .data$heading,
      cancelled = .data$status == "CANCELLED",
      date_label = purrr::map_chr(.data$form_at,
        \(d) format_date_named(d, sR)),
      day_label = purrr::map_chr(.data$patient_days,
        \(n) if (is.na(n)) NA_character_ else day_label_of(n, sR)))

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

  # The day counts stored without a substance, under the heading of the stay
  # whose end form stores them — the copy has to name them as substance-free
  # rather than drop them.
  days_only <- substance_days |>
    dplyr::filter(is.na(.data$substance_code), !is.na(.data$days)) |>
    dplyr::inner_join(
      events |> dplyr::select("event_key", "enrollment_key", "occurredAt"),
      dplyr::join_by("event_key")) |>
    dplyr::inner_join(
      stays |> dplyr::select("enrollment_key", "heading"),
      dplyr::join_by("enrollment_key")) |>
    dplyr::transmute(
      event_key = .data$event_key,
      heading = .data$heading,
      days = .data$days,
      date_label = purrr::map_chr(.data$occurredAt,
        \(d) format_date_named(d, sR)))

  # The infection forms in the order the copy must show them — every form of
  # an infection stage, including one that holds no value at all, under the
  # heading of the stay it was made on — with the infectious agents each
  # form found, named by the catalogue the report names them from.
  agents <- neoipcr::get_infectious_agents() |>
    dplyr::mutate(.keep = "none", pathogen_key = as.character(id),
      name = concept_name)
  infection_forms <- events |>
    dplyr::filter(.data$event_type_key %in% c("bsi", "nec", "hap", "ssi")) |>
    dplyr::inner_join(
      stays |> dplyr::select("enrollment_key", "heading",
        stay_status = "status"),
      dplyr::join_by("enrollment_key")) |>
    dplyr::arrange(match(.data$enrollment_key, stays$enrollment_key),
      .data$occurredAt) |>
    dplyr::transmute(
      event_key = .data$event_key,
      enrollment_key = .data$enrollment_key,
      stage = .data$event_type_key,
      heading = .data$heading,
      cancelled = .data$stay_status == "CANCELLED",
      date_label = purrr::map_chr(.data$occurredAt,
        \(d) format_date_named(d, sR)))
  valueless_forms <- infection_forms |>
    dplyr::filter(!(
      .data$event_key %in% c(pathogens$event_key, bsi$event_key,
        nec$event_key, hap$event_key, ssi$event_key) |
      # A note is an answer too: a form that holds one is not without
      # values, and the sentence must not stand above its note.
      (.data$event_key %in% (if ("eventNotes" %in% names(ds))
        ds$eventNotes$event_key else integer()))))
  infection_form_agents <- pathogens |>
    dplyr::mutate(pathogen_key = as.character(.data$pathogen_key)) |>
    dplyr::inner_join(agents, dplyr::join_by("pathogen_key"))

  # The operations under the heading of the stay they were made on.
  surgery_by_stay <- surgery |>
    dplyr::inner_join(
      events |> dplyr::select("event_key", "enrollment_key", "occurredAt"),
      dplyr::join_by("event_key")) |>
    dplyr::inner_join(
      stays |> dplyr::select("enrollment_key", "heading",
        stay_status = "status"),
      dplyr::join_by("enrollment_key")) |>
    dplyr::arrange(match(.data$enrollment_key, stays$enrollment_key),
      .data$occurredAt) |>
    dplyr::transmute(
      event_key = .data$event_key,
      enrollment_key = .data$enrollment_key,
      heading = .data$heading,
      cancelled = .data$stay_status == "CANCELLED",
      date_label = purrr::map_chr(.data$occurredAt,
        \(d) format_date_named(d, sR)),
      main_code = .data$main_procedure_code)

  # The internal notes of the patient's stays and forms, each under the
  # heading of its stay and with the moment of storage as the report's own
  # formatter writes it. The author columns are left out here because the
  # copy must never carry an author; what the fixture holds in them is
  # asserted against elsewhere.
  # The presence rule of the report's own setup: the notes tables stand in
  # the dataset only when the import asked for those note kinds.
  stay_notes <- if ("enrollment_notes" %in% names(ds)) {
    ds$enrollment_notes |>
      dplyr::inner_join(
        stays |> dplyr::select("enrollment_key", "heading"),
        dplyr::join_by("enrollment_key")) |>
      dplyr::transmute(
        enrollment_key = .data$enrollment_key,
        heading = .data$heading,
        value = .data$value,
        stamp = purrr::map_chr(.data$storedAt,
          \(t) format_timestamp_named(t, sR)))
  } else {
    dplyr::tibble(enrollment_key = integer(), heading = character(),
      value = character(), stamp = character())
  }
  form_notes <- if ("eventNotes" %in% names(ds)) {
    ds$eventNotes |>
      dplyr::inner_join(
        events |> dplyr::select("event_key", "enrollment_key",
          "event_type_key", "occurredAt"),
        dplyr::join_by("event_key")) |>
      dplyr::inner_join(
        stays |> dplyr::select("enrollment_key", "heading"),
        dplyr::join_by("enrollment_key")) |>
      dplyr::transmute(
        event_key = .data$event_key,
        stage = .data$event_type_key,
        heading = .data$heading,
        date_label = purrr::map_chr(.data$occurredAt,
          \(d) format_date_named(d, sR)),
        value = .data$value,
        stamp = purrr::map_chr(.data$storedAt,
          \(t) format_timestamp_named(t, sR)))
  } else {
    dplyr::tibble(event_key = integer(), stage = character(),
      heading = character(), date_label = character(),
      value = character(), stamp = character())
  }

  page <- list(
    stays = render_body(content, "Enrollment and Admission"),
    # Rendered for every patient the harness shows, so a patient without
    # end forms has a section of its own to assert on, not an empty string.
    surveillance_end = render_body(content, "Surveillance End"),
    audit = render_body(content, "Audit Trail"),
    demographics = render_body(content, "Demographics"),
    infections = render_body(content, "Infections"),
    bsi = render_body(content, "BSI"),
    ssi = render_body(content, "SSI"),
    nec = render_body(content, "NEC"),
    hap = render_body(content, "HAP"),
    surgical = render_body(content, "Surgical Procedures"),
    stay_details = stay_details,
    end_details = end_details,
    substance_by_stay = substance_by_stay,
    days_only = days_only,
    infection_forms = infection_forms,
    valueless_forms = valueless_forms,
    infection_form_agents = infection_form_agents,
    surgery_by_stay = surgery_by_stay,
    stay_notes = stay_notes,
    form_notes = form_notes,
    audit_dates = named_dates(sort(unique(events$occurredAt)), sR),
    # The events every audit trail row stands for, counted per stay: the
    # trail has to name each stay under exactly as many rows as its events.
    audit_event_counts = tapply(seq_len(nrow(events)),
                                as.character(events$enrollment_key), length),
    admission_type_labels = sR$admission_type,
    day_of_life_field = sR$field$day_of_life,
    cancel_note = sR$stay_cancelled_notice,
    stay_from_prefix = sub("[{]date[}].*$", "", sR$stay_from),
    stays_numbered = sR$stays_numbered,
    note_label = sR$notes,
    no_form_values = sR$no_form_values,
    substance_not_recorded = sR$substance_not_recorded,
    sR = sR)
  page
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
  # its own heading, in the one order every section keeps — by date, then by
  # the moment the stay was recorded, then by the stay's key — with the two
  # stays sharing an admission date numbered so the copy cannot let them
  # change places.
  details <- page$stay_details
  expect_equal(nrow(details), 5L)
  expect_equal(heading_lines(page$stays, "###"),
    unname(vapply(details$heading, stay_from_line, character(1),
      sR = page$sR)))

  # Two stays of this record begin on one day, so exactly one sentence
  # explains their numbers, under the Admission heading and before the
  # stays themselves are listed.
  expect_equal(length(gregexpr(page$stays_numbered, page$stays,
    fixed = TRUE)[[1]]), 1L)
  expect_lt(
    regexpr(page$stays_numbered, page$stays, fixed = TRUE)[[1]],
    regexpr("###", page$stays, fixed = TRUE)[[1]])

  # The two lines below pin the fixture's shape, not the rendered order: of
  # the two stays sharing a date, the one recorded first carries the later
  # stay key. The rendered order is pinned by the heading equality above —
  # were the report to number stays by their keys, that equality could not
  # hold, since the keys here run opposite the creation order.
  dates <- as.character(details$enrolled_at)
  pair <- details[duplicated(dates) | duplicated(dates, fromLast = TRUE), ]
  expect_equal(nrow(pair), 2L)
  expect_true(pair$created[[1]] < pair$created[[2]])
  expect_true(pair$stay_key[[1]] > pair$stay_key[[2]])

  # The cancellation is said in words a reader of the copy understands, at
  # each cancelled stay and only at them.
  expect_true(is.character(page$cancel_note))
  for (i in seq_len(nrow(details))) {
    section <- section_of(page$stays,
      stay_from_line(details$heading[i], page$sR))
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

test_that("each admission form shows its own stay's day of life", {
  ds <- fixture_import_pdr_cancelled_stays()
  page <- pdr_page("PAT_1", ds)

  # The two stays sharing an admission date were admitted on different days
  # of life, so each admission section shows its own form's value and not
  # the other's: a value read off the wrong form would otherwise stand
  # unseen in a copy that only asked whether a day of life was shown.
  dates <- as.character(page$stay_details$enrolled_at)
  pair <- page$stay_details |>
    dplyr::filter(duplicated(dates) | duplicated(dates, fromLast = TRUE))
  expect_equal(nrow(pair), 2L)
  expect_false(pair$form_dol[[1]] == pair$form_dol[[2]])
  for (i in seq_len(nrow(pair))) {
    section <- section_of(page$stays,
      stay_from_line(pair$heading[[i]], page$sR))
    expect_false(is.null(section))
    expect_match(section, as.character(pair$form_dol[[i]]), fixed = TRUE)
    expect_no_match(section, as.character(pair$form_dol[[3 - i]]),
      fixed = TRUE)
  }
})

test_that("the surveillance-end section keeps the shared stay order and names each stay's substances under its own heading", {
  ds <- fixture_import_pdr_cancelled_stays()
  page <- pdr_page("PAT_1", ds)

  # The end forms stand under the stay headings in the same order, with the
  # same numbering, as the admission section numbers the stays: every form
  # of the stage, whether or not the stage's own table holds a row for it.
  forms <- form_sections(page$surveillance_end)
  expect_false(is.null(forms))
  expect_equal(vapply(forms, \(f) f$heading, character(1)),
    unname(vapply(page$end_details$heading, stay_from_line, character(1),
      sR = page$sR)))

  # Each end form shows its own patient days where it stores them, and its
  # stay's cancellation stands under its heading.
  for (i in seq_len(nrow(page$end_details))) {
    ed <- page$end_details[i, ]
    section <- forms[[i]]$text
    expect_equal(forms[[i]]$heading,
      stay_from_line(ed$heading, page$sR))
    if (!is.na(ed$day_label)) {
      expect_match(section, ed$day_label, fixed = TRUE)
    }
    if (ed$cancelled) {
      expect_match(section, page$cancel_note, fixed = TRUE)
    } else {
      expect_no_match(section, page$cancel_note, fixed = TRUE)
    }
  }

  # The substances of the end forms: the form storing a substance without a
  # day count shows its name without one — the copy keeps what the form
  # holds. The completed stay carries two end forms, so the parts are read
  # per form, never by a date written here.
  substances <- page$substance_by_stay |>
    dplyr::inner_join(
      page$end_details |>
        dplyr::transmute(event_key = .data$event_key,
          heading = .data$heading, form_date = .data$date_label),
      dplyr::join_by("event_key"))
  without_days <- substances |> dplyr::filter(is.na(.data$days))
  expect_equal(nrow(without_days), 1L)
  birth_heading <- without_days$heading[[1]]
  birth <- substances |> dplyr::filter(.data$heading == birth_heading)
  expect_equal(nrow(birth), 3L)
  with_days <- birth |> dplyr::filter(!is.na(.data$days))
  expect_equal(nrow(with_days), 2L)
  # Each substance is asserted on its own form's part, on the substance's
  # own line, not anywhere in the section: the form's total of antibiotic
  # days stands in the same part and could otherwise carry a wrong day
  # count's assertion. The stay's two forms share the substance name with
  # different day counts, so the parts hold each other out.
  wd_section <- form_section_of(forms,
    stay_from_line(birth_heading, page$sR),
    without_days$form_date[[1]])
  wd_lines <- grep(without_days$display_name[[1]],
    strsplit(wd_section, "\n", fixed = TRUE)[[1]], fixed = TRUE,
    value = TRUE)
  expect_gte(length(wd_lines), 1L)
  for (line in wd_lines) {
    expect_no_match(line, page$sR$days, fixed = TRUE)
  }
  for (i in seq_len(nrow(with_days))) {
    row <- with_days[i, ]
    own_part <- form_section_of(forms,
      stay_from_line(row$heading, page$sR), row$form_date)
    own_line <- grep(row$display_name,
      strsplit(own_part, "\n", fixed = TRUE)[[1]], fixed = TRUE,
      value = TRUE)
    expect_equal(length(own_line), 1L)
    expect_match(own_line, day_label_of(row$days, page$sR), fixed = TRUE)
  }
  # The substance form's own total of antibiotic days stands as its own
  # line on its part.
  expect_match(wd_section,
    paste0("**", page$sR$field$antibiotic_days), fixed = TRUE)

  # Each substance stands under the stay of the form that records it: the
  # completed stay's names appear nowhere in the parts of the other stays,
  # and the later stay's own substance stands under its own heading.
  later_rows <- which(!page$end_details$cancelled &
    page$end_details$heading != birth_heading)
  expect_equal(length(later_rows), 1L)
  later_index <- later_rows
  later_heading <- page$end_details$heading[later_index]
  later_section <- forms[[later_index]]$text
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
  for (i in seq_len(nrow(page$end_details))) {
    od <- page$end_details[i, ]
    part <- forms[[i]]$text
    if (!(od$heading == later_heading)) {
      expect_no_match(part, later_substances$display_name[[1]],
        fixed = TRUE)
    }
    if (!(od$heading == birth_heading)) {
      for (nm in unique(birth$display_name)) {
        expect_no_match(part, nm, fixed = TRUE)
      }
    }
  }

  # The audit trail holds the cancelled stays' stored events too.
  for (d in page$audit_dates) {
    expect_match(page$audit, d, fixed = TRUE)
  }
})

test_that("a stored substance code no served option names and a zero total of antibiotic days still reach the copy", {
  ds <- fixture_import_pdr_cancelled_stays()
  page <- pdr_page("PAT_1", ds)

  # The entry form allowed a substance to be stored on a slot; the option
  # behind one stored code was retired since, so no served name answers it
  # any more — and that same form totals zero antibiotic days. Dropping the
  # row would hide what the form holds, so the code stands in the copy as
  # stored, and the zero stands as a number.
  served_codes <- ds$metadata$options |>
    dplyr::filter(.data$optionSet_code ==
      "NEOIPC_ANTIMICROBIAL_SUBSTANCES") |>
    dplyr::pull(.data$code)
  unserved <- ds$substanceDays |>
    dplyr::filter(!is.na(.data$substance_code),
      !(.data$substance_code %in% served_codes))
  expect_equal(nrow(unserved), 1L)
  ev <- ds$events |>
    dplyr::filter(.data$event_key == unserved$event_key[[1]])
  expect_equal(nrow(ev), 1L)
  section <- section_of(page$surveillance_end, stay_from_line(
    page$stay_details$heading[[match(ev$enrollment_key[[1]],
      page$stay_details$stay_key)]], page$sR))
  expect_false(is.null(section))
  code_line <- grep(paste0(unserved$substance_code[[1]]),
    strsplit(section, "\n", fixed = TRUE)[[1]], fixed = TRUE, value = TRUE)
  expect_equal(length(code_line), 1L)
  # No day count stands beside it: the slot stores the code alone, and the
  # zero of the form's total is the form's own figure, not this row's.
  expect_no_match(code_line, page$sR$days, fixed = TRUE)
  # That form's total of antibiotic days is stored as zero, and the copy
  # says so: a total left out over being zero would read as no answer.
  expect_equal(ds$surveillanceEndData$ab_days[
    match(unserved$event_key[[1]], ds$surveillanceEndData$event_key)], 0)
  expect_match(section, paste0("**", page$sR$field$antibiotic_days),
    fixed = TRUE)
  zero_line <- grep(paste0("**", page$sR$field$antibiotic_days),
    strsplit(section, "\n", fixed = TRUE)[[1]], fixed = TRUE, value = TRUE)
  expect_equal(length(zero_line), 1L)
  expect_match(zero_line, day_label_of(0L, page$sR), fixed = TRUE)
})

test_that("the Patient Data Report renders a patient held by a cancelled stay alone", {
  ds <- fixture_import_pdr_cancelled_stays()
  page <- pdr_page("PAT_2", ds)

  expect_match(page$demographics, "PAT_2", fixed = TRUE)
  expect_equal(nrow(page$stay_details), 1L)
  expect_true(page$stay_details$cancelled)
  # A lone stay shares no date and takes no number.
  expect_equal(heading_lines(page$stays, "###"),
    stay_from_line(page$stay_details$heading, page$sR))
  expect_no_match(page$stays, page$stays_numbered, fixed = TRUE)
  section <- section_of(page$stays,
    stay_from_line(page$stay_details$heading, page$sR))
  expect_match(section, page$cancel_note, fixed = TRUE)
  expect_match(section, page$day_of_life_field, fixed = TRUE)
  # The body is empty because the report's own chunk guard skips the section
  # for a patient without end forms — the harness renders every chunk
  # unconditionally and never substitutes the empty string itself.
  expect_equal(page$surveillance_end, "")
})

test_that("each infection form names the stay it was made on, and its infectious agents stand under it", {
  ds <- fixture_import_pdr_cancelled_stays()
  page <- pdr_page("PAT_1", ds)

  # A copy of the whole record shows every sepsis form, each under the
  # heading of the stay it was made on — including the forms that hold only
  # an infectious agent, which no stage value carries and which the stage
  # tables alone would leave out.
  expect_true(is.character(page$stay_from_prefix))
  forms <- page$infection_forms |> dplyr::filter(.data$stage == "bsi")
  expect_gte(nrow(forms), 1L)
  # Above each form the stay is named by itself, in bold as a whole, in the
  # very words the headings under Admission use.
  expect_match(page$bsi, paste0("**",
    stay_from_line(forms$heading[[1]], page$sR), "**"), fixed = TRUE)
  blocks <- stay_blocks(page$bsi, page$stay_from_prefix)
  expect_false(is.null(blocks))
  expect_equal(length(blocks), nrow(forms))
  for (i in seq_along(blocks)) {
    expect_equal(blocks[[i]]$heading, forms$heading[[i]])
    expect_match(blocks[[i]]$text, forms$date_label[[i]], fixed = TRUE)
    if (forms$cancelled[[i]]) {
      expect_match(blocks[[i]]$text, page$cancel_note, fixed = TRUE)
    } else {
      expect_no_match(blocks[[i]]$text, page$cancel_note, fixed = TRUE)
    }
  }

  # Each infectious agent stands in the block of the form that found it and
  # in no other block.
  agents <- page$infection_form_agents |>
    dplyr::inner_join(forms, dplyr::join_by("event_key"))
  expect_gte(nrow(agents), 1L)
  for (i in seq_along(blocks)) {
    own <- agents |>
      dplyr::filter(.data$event_key == forms$event_key[[i]])
    for (nm in unique(own$name)) {
      expect_match(blocks[[i]]$text, nm, fixed = TRUE)
    }
    for (nm in unique(agents$name[!(agents$name %in% own$name)])) {
      expect_no_match(blocks[[i]]$text, nm, fixed = TRUE)
    }
  }

  # The record holds infection forms, so the copy does not say that no
  # infection was recorded.
  expect_true(is.character(page$sR$no_infections))
  expect_no_match(page$infections, page$sR$no_infections, fixed = TRUE)
})

test_that("surgical-site infection forms stand under their stays, with their agents in their own block", {
  ds <- fixture_import_pdr_cancelled_stays()
  page <- pdr_page("PAT_1", ds)

  # The record holds one surgical-site infection form on each stay of the
  # shared date, the cancelled and the completed one, two more on the
  # completed stay of the infection pair — one holding infectious agents
  # alone, one holding nothing but a note — and one on the cancelled stay
  # whose secondary-bloodstream-infection element holds a retired agent
  # code: all five stand in the copy under the heading of their stay, each
  # cancelled stay named cancelled, and the infectious agents stand only in
  # the block of the form that found them.
  forms <- page$infection_forms |> dplyr::filter(.data$stage == "ssi")
  expect_equal(nrow(forms), 5L)
  blocks <- stay_blocks(page$ssi, page$stay_from_prefix)
  expect_false(is.null(blocks))
  expect_equal(length(blocks), nrow(forms))
  agents <- page$infection_form_agents |>
    dplyr::inner_join(forms, dplyr::join_by("event_key"))
  # The finding behind the retired code has no catalogue name, so only the
  # two named agents cross into `agents`; the copy prints the code for the
  # retired option, which is what the section below reads back.
  expect_equal(nrow(agents), 2L)
  for (i in seq_len(nrow(forms))) {
    at <- which(vapply(blocks,
      \(b) identical(b$heading, forms$heading[[i]]) &&
        grepl(forms$date_label[[i]], b$text, fixed = TRUE), logical(1)))
    expect_equal(length(at), 1L)
    text <- blocks[[at]]$text
    expect_match(text, forms$date_label[[i]], fixed = TRUE)
    if (forms$cancelled[[i]]) {
      expect_match(text, page$cancel_note, fixed = TRUE)
    } else {
      expect_no_match(text, page$cancel_note, fixed = TRUE)
    }
    own <- agents |>
      dplyr::filter(.data$event_key == forms$event_key[[i]])
    if (nrow(own) > 0) {
      expect_match(text, own$name[[1]], fixed = TRUE)
    } else {
      expect_no_match(text, agents$name[[1]], fixed = TRUE)
    }
  }
})

test_that("an infection form that holds no value still names its stay, its date, and that nothing further is recorded", {
  ds <- fixture_import_pdr_cancelled_stays()
  page <- pdr_page("PAT_1", ds)

  # A form that exists and holds nothing is still a form the reader has to
  # see, at its stay and on its date, with the copy saying in words that the
  # form holds nothing further.
  expect_true(is.character(page$no_form_values))
  forms <- page$infection_forms |> dplyr::filter(.data$stage == "bsi")
  valueless <- forms |>
    dplyr::filter(.data$event_key %in% page$valueless_forms$event_key)
  expect_gte(nrow(valueless), 1L)
  blocks <- stay_blocks(page$bsi, page$stay_from_prefix)
  expect_false(is.null(blocks))
  for (i in seq_along(blocks)) {
    if (forms$event_key[[i]] %in% valueless$event_key) {
      expect_match(blocks[[i]]$text, page$no_form_values, fixed = TRUE)
      expect_match(blocks[[i]]$text, forms$date_label[[i]], fixed = TRUE)
    } else {
      expect_no_match(blocks[[i]]$text, page$no_form_values, fixed = TRUE)
    }
  }
})

test_that("each operation stands under the stay it was made on", {
  ds <- fixture_import_pdr_cancelled_stays()
  page <- pdr_page("PAT_1", ds)

  # Every operation of the record shows under the heading of its stay, with
  # that stay's cancellation where it stands cancelled — an operation of a
  # stay cancelled by mistake must not read as one of the completed stay.
  ops <- page$surgery_by_stay
  expect_gte(nrow(ops), 2L)
  for (h in unique(ops$heading)) {
    section <- section_of(page$surgical, stay_from_line(h, page$sR))
    expect_false(is.null(section),
      label = paste("operations of stay", h, "render under their heading"))
    own <- ops |> dplyr::filter(.data$heading == h)
    for (code in unique(own$main_code)) {
      expect_match(section, code, fixed = TRUE)
    }
    if (any(own$cancelled)) {
      expect_match(section, page$cancel_note, fixed = TRUE)
    } else {
      expect_no_match(section, page$cancel_note, fixed = TRUE)
    }
    for (code in unique(ops$main_code[!(ops$main_code %in% own$main_code)])) {
      expect_no_match(section, code, fixed = TRUE)
    }
  }

  # The patient without operations is told so, in words.
  page2 <- pdr_page("PAT_2", ds)
  expect_true(is.character(page2$sR$no_procedures))
  expect_match(page2$surgical, page2$sR$no_procedures, fixed = TRUE)
})

test_that("the internal notes reach the copy with their text and their moment, and no author with them", {
  h <- report_helpers_env()
  ds <- fixture_import_pdr_cancelled_stays()
  page <- pdr_page("PAT_1", ds)

  # Every note of a stay stands in that stay's section of the admission
  # section, with the moment it was stored. The note enters the document
  # escaped, so the escaped text is what stands there.
  expect_true(is.character(page$note_label))
  expect_gte(nrow(page$stay_notes), 1L)
  for (i in seq_len(nrow(page$stay_notes))) {
    n <- page$stay_notes[i, ]
    section <- section_of(page$stays, stay_from_line(n$heading, page$sR))
    expect_false(is.null(section))
    expect_match(section, h$escape_markdown_lines(n$value), fixed = TRUE)
    expect_match(section, n$stamp, fixed = TRUE)
    expect_match(section, page$note_label, fixed = TRUE)
  }
  # A stay without a note shows none — no notes label over an empty list.
  noteless <- page$stay_details |>
    dplyr::filter(!(
      .data$stay_key %in% page$stay_notes$enrollment_key))
  expect_gte(nrow(noteless), 1L)
  for (stay_heading in noteless$heading) {
    expect_no_match(
      section_of(page$stays, stay_from_line(stay_heading, page$sR)),
      page$note_label, fixed = TRUE)
  }

  # Every note of a form stands in the copy at its form: a sepsis form's
  # note in that form's block of the sepsis section, an admission form's
  # note in its stay's section of the admission section, and a
  # surveillance-end form's note in its form's part of the
  # surveillance-end section — on a form that records no antibiotic
  # substance too.
  form_block_of_note <- function(n) {
    stage <- as.character(n$stage)
    if (stage == "adm") {
      return(section_of(page$stays, stay_from_line(n$heading, page$sR)))
    }
    if (stage == "end") {
      return(form_section_of(form_sections(page$surveillance_end),
        stay_from_line(n$heading, page$sR), n$date_label))
    }
    if (stage == "pro") {
      # The operations stand in one part per stay, each stay once.
      parts <- form_sections(page$surgical)
      at <- which(vapply(parts, \(p) identical(p$heading,
        stay_from_line(n$heading, page$sR)), logical(1)))
      expect_equal(length(at), 1L)
      return(parts[[at]]$text)
    }
    # The infection stages: the block of the form's own row within that
    # stage, the section's blocks following the stage-filtered row order.
    # The wanted stage is named apart from the column: data-masking in
    # `filter` would resolve a bare `stage` to the table's own column and
    # compare it with itself.
    section_text <- switch(stage,
      bsi = page$bsi, ssi = page$ssi, nec = page$nec, hap = page$hap)
    stage_forms <- page$infection_forms |>
      dplyr::filter(.data$stage == .env$stage)
    at <- which(stage_forms$event_key == n$event_key)
    expect_equal(length(at), 1L)
    blocks <- stay_blocks(section_text, page$stay_from_prefix)
    expect_false(is.null(blocks))
    blocks[[at]]$text
  }
  expect_gte(nrow(page$form_notes), 1L)
  for (i in seq_len(nrow(page$form_notes))) {
    n <- page$form_notes[i, ]
    # `event_type_key` comes from the import as a factor; a factor `switch`
    # expression would index the branches by position, so it is named here.
    container <- form_block_of_note(n)
    expect_false(is.null(container))
    expect_match(container, h$escape_markdown_lines(n$value), fixed = TRUE)
    expect_match(container, n$stamp, fixed = TRUE)
    expect_match(container, page$note_label, fixed = TRUE)
  }

  # No author reaches the copy. The import resolves the notes tables'
  # author fields to user keys, so no user name stands in the data to be
  # searched for; the expectation instead writes a sentinel into every
  # author column of a copy and asks to find it nowhere — a copy that ever
  # printed an author column would show it.
  rendered <- paste(page$stays, page$surveillance_end, page$audit,
    page$demographics, page$infections, page$bsi, page$ssi, page$nec,
    page$hap, page$surgical, sep = "\n")
  ds_sent <- ds
  for (tb in c("enrollment_notes", "eventNotes")) {
    ds_sent[[tb]]$storedBy <- 991111L
    ds_sent[[tb]]$createdBy <- 991111L
  }
  page_sent <- pdr_page("PAT_1", ds_sent)
  rendered_sent <- paste(page_sent$stays, page_sent$surveillance_end,
    page_sent$audit, page_sent$demographics, page_sent$infections,
    page_sent$bsi, page_sent$ssi, page_sent$nec, page_sent$hap,
    page_sent$surgical, sep = "\n")
  expect_no_match(rendered_sent, "991111", fixed = TRUE)

  # A note of another patient's stay appears nowhere in this copy, neither
  # as the text as stored nor as the escaped text it would have to stand in.
  foreign_notes <- ds$enrollment_notes |>
    dplyr::filter(!(
      .data$enrollment_key %in% page$stay_details$stay_key))
  expect_gte(nrow(foreign_notes), 1L)
  for (v in foreign_notes$value) {
    expect_no_match(rendered, v, fixed = TRUE)
    expect_no_match(rendered, h$escape_markdown_lines(v), fixed = TRUE)
  }

  # A lone cancelled stay shows its own note too.
  page2 <- pdr_page("PAT_2", ds)
  expect_equal(nrow(page2$stay_notes), 1L)
  section <- section_of(page2$stays,
    stay_from_line(page2$stay_notes$heading[[1]], page2$sR))
  expect_match(section, h$escape_markdown_lines(page2$stay_notes$value[[1]]),
    fixed = TRUE)
  expect_match(section, page2$stay_notes$stamp[[1]], fixed = TRUE)
})

test_that("day counts stored without a substance are named as such", {
  ds <- fixture_import_pdr_cancelled_stays()
  page <- pdr_page("PAT_1", ds)

  # The entry form allows a number of days without a substance; the JSON
  # copy holds it, so the report may not drop it either. It stands under the
  # heading of the stay whose end form stores it, named as a substance no
  # one recorded, with its days.
  expect_true(is.character(page$substance_not_recorded))
  expect_equal(nrow(page$days_only), 1L)
  stored <- page$days_only[1, ]
  forms <- form_sections(page$surveillance_end)
  section <- form_section_of(forms, stay_from_line(stored$heading, page$sR),
    stored$date_label)
  lines <- strsplit(section, "\n", fixed = TRUE)[[1]]
  named <- grep(page$substance_not_recorded, lines, fixed = TRUE,
    value = TRUE)
  expect_equal(length(named), 1L)
  expect_match(named, day_label_of(stored$days, page$sR), fixed = TRUE)

  # No other form's section carries the wording.
  for (i in seq_along(forms)) {
    if (identical(forms[[i]]$heading,
          stay_from_line(stored$heading, page$sR)) &&
        grepl(stored$date_label, forms[[i]]$text, fixed = TRUE)) next
    expect_no_match(forms[[i]]$text, page$substance_not_recorded,
      fixed = TRUE)
  }
})

test_that("the audit trail names the stay of every event", {
  ds <- fixture_import_pdr_cancelled_stays()
  page <- pdr_page("PAT_1", ds)

  # Two stays sharing an admission date leave "Admission | <that date>"
  # standing twice word for word; the trail tells them apart by naming each
  # event's stay. A trail row is an event, so every stay that holds an event
  # has to stand in the trail under its heading; the stay that holds no event
  # at all — cancelled before anything was entered — has no row that could
  # carry its heading and rightly shows none.
  expect_true(is.character(page$stay_from_prefix))
  expect_equal(length(unique(page$stay_details$heading)), 5L)
  event_stays <- page$stay_details |>
    dplyr::filter(.data$stay_key %in% names(page$audit_event_counts))
  expect_equal(nrow(event_stays), 4L)
  # Each stay is named in as many trail rows as it holds events — naming a
  # stay somewhere is not enough when the events could stand under it wrong.
  audit_lines <- strsplit(page$audit, "\n", fixed = TRUE)[[1]]
  for (i in seq_len(nrow(event_stays))) {
    expect_equal(
      sum(grepl(event_stays$heading[[i]], audit_lines, fixed = TRUE)),
      page$audit_event_counts[[as.character(event_stays$stay_key[[i]])]])
  }
})

test_that("a stay taken out of the record stops the build, its forms and notes counted", {
  ds <- fixture_import_pdr_cancelled_stays()
  # The stop's message is no string resource: the literals below are the
  # subject these expectations test.

  # Deliberate fault: the cancelled stay of 15 December is dropped from the
  # dataset while its forms stay. Nothing of them can print now — not the
  # admission form, not the end form, not the note standing on that form,
  # not the cancellation comment on the stay itself — and a copy that left
  # them out would read as complete, so the build has to stop and count
  # what it refused to hide.
  target <- ds$enrollments |>
    dplyr::filter(.data$enrolledAt == as.Date("2023-12-15"))
  expect_equal(nrow(target), 1L)
  ds_copy <- ds
  ds_copy$enrollments <- ds$enrollments |>
    dplyr::filter(.data$enrollment_key != target$enrollment_key[[1]])
  err <- tryCatch({
    pdr_page("PAT_1", ds_copy)
    NA_character_
  }, error = function(e) conditionMessage(e))
  expect_false(isTRUE(is.na(err)))

  # The stay of 15 December holds one admission form and one surveillance-
  # end form; one note stands on that end form, and the stay's cancellation
  # comment is a note on the stay.
  for (wanted in c("1 admission form", "1 surveillance-end form",
                   "1 note on a form that prints nowhere",
                   "1 note on a stay that prints nowhere")) {
    expect_match(err, wanted, fixed = TRUE)
  }
})

test_that("a dataset without the notes tables renders the record without notes", {
  ds <- fixture_import_pdr_cancelled_stays()

  # The copy this fault removes tables from really carries both, with notes
  # in each: without the rows the drop would prove nothing.
  expect_true(all(c("enrollment_notes", "eventNotes") %in% names(ds)))
  expect_gte(nrow(ds$enrollment_notes), 1L)
  expect_gte(nrow(ds$eventNotes), 1L)

  # Deliberate fault: a dataset carrying neither notes table — a notes table
  # stands in the dataset only for the note kinds the import asked for. The
  # copy then shows the record as it is, not an error, and the stays stay
  # whole around the missing tables.
  ds_copy <- ds
  ds_copy$enrollment_notes <- NULL
  ds_copy$eventNotes <- NULL
  page <- pdr_page("PAT_1", ds_copy)

  expect_equal(nrow(page$stay_notes), 0L)
  expect_no_match(page$stays, paste0("**", page$sR$notes, "**"), fixed = TRUE)
  expect_equal(nrow(page$stay_details), 5L)
})

test_that("a dataset without the stay creation stamp still orders by date and key", {
  ds <- fixture_import_pdr_cancelled_stays()
  page <- pdr_page("PAT_1", ds)

  # The copy this fault drops the stamp from really carries it: without the
  # column the drop would prove nothing.
  expect_true("createdAt" %in% names(ds$enrollments))

  # Deliberate fault: enrolments without createdAt, which the ordering reads
  # between the admission date and the stay key. Without that stamp the copy
  # still lists every stay once; the remaining two columns decide the order.
  ds_copy <- ds
  ds_copy$enrollments$createdAt <- NULL
  page_f <- pdr_page("PAT_1", ds_copy)

  expect_equal(nrow(page_f$stay_details), nrow(page$stay_details))
  expect_equal(sort(page_f$stay_details$heading), sort(page$stay_details$heading))
  expect_equal(nrow(page_f$stay_notes), nrow(page$stay_notes))
})

test_that("a BSI form whose infectious agent carries no secondary flag still shows the agent", {
  ds <- fixture_import_pdr_cancelled_stays()
  page_base <- pdr_page("PAT_1", ds)

  # Deliberate fault: the secondary-infection flag of the sole infectious
  # agent row on the 5 January form is left unset. The two tables split the
  # rows by that flag, and a row whose flag stands unset belongs to neither
  # of them: the copy then hides the agent it found and says the form holds
  # nothing further. An unset flag is no secondary infection, so the row
  # belongs to the first table.
  form <- ds$events |>
    dplyr::filter(.data$occurredAt == as.Date("2024-01-05"))
  expect_equal(nrow(form), 1L)
  rows <- which(ds$infectiousAgentFindings$event_key == form$event_key[[1]])
  expect_equal(length(rows), 1L)
  agent_names <- unique(page_base$infection_form_agents$name[
    page_base$infection_form_agents$event_key == form$event_key[[1]]])
  expect_gte(length(agent_names), 1L)

  ds_copy <- ds
  ds_copy$infectiousAgentFindings$secondary_bsi[rows] <- NA
  page <- pdr_page("PAT_1", ds_copy)

  own_stay <- page$stay_details |>
    dplyr::filter(.data$stay_key == form$enrollment_key[[1]])
  blocks <- stay_blocks(page$bsi, page$stay_from_prefix)
  expect_false(is.null(blocks))
  # Blocks align with the forms, and one stay can hold two forms: the block
  # of this form is the one standing at its index among the bsi forms.
  forms <- page$infection_forms |> dplyr::filter(.data$stage == "bsi")
  own_index <- which(forms$event_key == form$event_key[[1]])
  expect_equal(length(own_index), 1L)
  expect_equal(blocks[[own_index]]$heading, own_stay$heading[[1]])
  for (nm in agent_names) {
    expect_match(blocks[[own_index]]$text, nm, fixed = TRUE)
  }
  expect_no_match(blocks[[own_index]]$text, page$no_form_values, fixed = TRUE)
})

test_that("notes entered on both admission forms of a stay reach the copy", {
  h <- report_helpers_env()
  ds <- fixture_import_pdr_cancelled_stays()

  # A second admission form on the birth stay: the same stay answered twice
  # at the admission stage, which the Tracker data model permits and the
  # import hands over in full. A note stands on each of the two forms; the
  # copy carries the stay once, so both notes have to print under it.
  birth_admission <- ds$events |>
    dplyr::filter(
      .data$event_type_key == "adm",
      .data$occurredAt == as.Date("2024-01-01"),
      .data$patient_key == ds$patients$patient_key[
        ds$patients$patient_id == "PAT_1"])
  expect_equal(nrow(birth_admission), 1L)
  form <- ds$admissionData |>
    dplyr::filter(.data$event_key == birth_admission$event_key[[1]])
  expect_equal(nrow(form), 1L)

  second_key <- max(ds$events$event_key) + 3L
  ds_copy <- ds
  ds_copy$events <- dplyr::bind_rows(
    ds_copy$events,
    birth_admission |> dplyr::mutate(event_key = second_key))
  ds_copy$admissionData <- dplyr::bind_rows(
    ds_copy$admissionData,
    form |> dplyr::mutate(event_key = second_key))
  first_text <- "Entered on the first admission form."
  second_text <- "Entered on the second admission form."
  note_row <- ds$eventNotes[1L, ]
  ds_copy$eventNotes <- dplyr::bind_rows(
    ds_copy$eventNotes,
    note_row |> dplyr::mutate(
      event_key = birth_admission$event_key[[1]], value = first_text),
    note_row |> dplyr::mutate(event_key = second_key, value = second_text))

  page <- pdr_page("PAT_1", ds_copy)
  # Both notes print whatever order the section reads the two forms in:
  # one form's note alone would leave the copy silently incomplete. The
  # notes enter the document escaped.
  expect_match(page$stays, h$escape_markdown_lines(first_text),
    fixed = TRUE)
  expect_match(page$stays, h$escape_markdown_lines(second_text),
    fixed = TRUE)
})

test_that("a form no stay answers stops the copy instead of printing nowhere", {
  ds <- fixture_import_pdr_cancelled_stays()
  # The stop's message is no string resource: the literals below are the
  # subject these expectations test.

  # Deliberate fault 1: an admission form moved to a stay the record does
  # not hold. Its line in the audit trail could stand while its content —
  # admission type, day of life — printed nowhere, so the stop has to
  # count this kind too.
  admission <- ds$events |>
    dplyr::filter(
      .data$event_type_key == "adm",
      .data$patient_key == ds$patients$patient_key[
        ds$patients$patient_id == "PAT_1"])
  expect_gte(nrow(admission), 1L)
  ds_copy <- ds
  row <- which(ds_copy$events$event_key == admission$event_key[[1]])
  ds_copy$events$enrollment_key[row] <-
    max(ds$enrollments$enrollment_key) + 9L
  expect_error(pdr_page("PAT_1", ds_copy), "1 admission form",
    fixed = TRUE)

  # Deliberate fault 2: an operation on a stay the record does not hold.
  # The form prints nowhere — no stay section ever reaches it — and the
  # copy would read as complete while hiding a stored form, so the build
  # has to stop and say how many forms of which kind stand without a stay.
  operation <- ds$events |>
    dplyr::filter(
      .data$event_type_key == "pro",
      .data$patient_key == ds$patients$patient_key[
        ds$patients$patient_id == "PAT_1"])
  expect_gte(nrow(operation), 1L)
  ds_copy <- ds
  row <- which(ds_copy$events$event_key == operation$event_key[[1]])
  ds_copy$events$enrollment_key[row] <-
    max(ds$enrollments$enrollment_key) + 7L
  expect_error(pdr_page("PAT_1", ds_copy), "1 operation", fixed = TRUE)

  # Deliberate fault 3: an infection form with no stay named on it at all.
  # A blank stay reference is the same hole: the form finds no section.
  infection <- ds$events |>
    dplyr::filter(
      .data$event_type_key == "ssi",
      .data$patient_key == ds$patients$patient_key[
        ds$patients$patient_id == "PAT_1"])
  expect_gte(nrow(infection), 1L)
  ds_copy <- ds
  row <- which(ds_copy$events$event_key == infection$event_key[[1]])
  ds_copy$events$enrollment_key[row] <- NA
  expect_error(pdr_page("PAT_1", ds_copy), "1 infection form", fixed = TRUE)

  # Deliberate fault 4: a note stored on an end form whose stay is gone —
  # the note rides out with its form, so the stop names it too.
  noted_end <- ds$events |>
    dplyr::filter(.data$event_type_key == "end") |>
    dplyr::semi_join(ds$eventNotes, dplyr::join_by(event_key))
  expect_equal(nrow(noted_end), 1L)
  ds_copy <- ds
  row <- which(ds_copy$events$event_key == noted_end$event_key[[1]])
  ds_copy$events$enrollment_key[row] <-
    max(ds$enrollments$enrollment_key) + 7L
  expect_error(pdr_page("PAT_1", ds_copy), "1 surveillance-end form",
    fixed = TRUE)
  expect_error(pdr_page("PAT_1", ds_copy), "note", fixed = TRUE)

  # Deliberate fault 5: the cancelled stay of 20 December 2023 dropped from
  # the record while its cancellation comment stays. The stay holds no form,
  # so no form-side count can see it; without a note-side stop the comment
  # prints nowhere and the copy reads complete.
  no_form_stay <- ds$enrollments |>
    dplyr::filter(.data$enrolledAt == as.Date("2023-12-20"))
  expect_equal(nrow(no_form_stay), 1L)
  expect_equal(sum(ds$events$enrollment_key == no_form_stay$enrollment_key[[1]]), 0L)
  expect_equal(sum(ds$enrollment_notes$enrollment_key ==
                     no_form_stay$enrollment_key[[1]]), 1L)
  ds_copy <- ds
  stay_row <- which(ds_copy$enrollments$enrollment_key ==
                      no_form_stay$enrollment_key[[1]])
  ds_copy$enrollments <- ds_copy$enrollments[-stay_row, ]
  expect_error(pdr_page("PAT_1", ds_copy),
    "1 note on a stay that prints nowhere", fixed = TRUE)

  # Deliberate fault 6: the event of a noted infection form dropped from
  # the record while its note row stays. The form is gone from every read,
  # so the note reaches no copy at all — and no stay-side count sees it,
  # since the stay itself stands and prints. The import never hands over a
  # note without its form, so such a note is a broken record. The note
  # tables carry no patient key, so the message names the import and says
  # the note may concern another patient.
  noted_infection <- ds$events |>
    dplyr::filter(.data$event_type_key == "bsi") |>
    dplyr::semi_join(ds$eventNotes, dplyr::join_by(event_key))
  expect_equal(nrow(noted_infection), 1L)
  ds_copy <- ds
  ev_row <- which(ds_copy$events$event_key == noted_infection$event_key[[1]])
  ds_copy$events <- ds_copy$events[-ev_row, ]
  expect_error(pdr_page("PAT_1", ds_copy),
    "1 note without a form in this department's import, which may concern another patient",
    fixed = TRUE)

  # The record as stored stops nothing: every form of it finds its stay.
  expect_no_error(pdr_page("PAT_1", ds))
})

test_that("a note on a form whose stage's table holds no row still reaches the copy", {
  ds <- fixture_import_pdr_cancelled_stays()

  # The infection form of 8 January holds no value at all, so the stage's
  # own table holds no row for it. Every section follows its stage's
  # events, so such a form prints wherever its stage is, its note prints
  # with it, and the copy is not stopped: a sound record gets its copy.
  # The form is read out as a form without values, and its note stands
  # beneath the named label, never bare.
  valueless <- ds$events |>
    dplyr::filter(
      .data$event_type_key == "bsi",
      .data$occurredAt == as.Date("2024-01-08"))
  expect_equal(nrow(valueless), 1L)
  expect_equal(nrow(ds$sepsisData |>
    dplyr::filter(.data$event_key == valueless$event_key[[1]])), 0L)
  ds_copy <- ds
  row <- which(ds_copy$events$event_key == valueless$event_key[[1]])
  ds_copy$events$event_type_key[row] <-
    factor("ssi", levels = levels(ds$events$event_type_key))
  ds_copy$eventNotes <- dplyr::bind_rows(ds_copy$eventNotes,
    ds$eventNotes[1L, ] |> dplyr::mutate(
      event_key = valueless$event_key[[1]],
      value = "Entered on a form whose stage table holds no row."))
  page <- pdr_page("PAT_1", ds_copy)

  # The form is now an SSI form with no value: it stands, reads as without
  # values (a note is not a stored value), and prints its named note.
  expect_match(page$ssi,
    "Entered on a form whose stage table holds no row", fixed = TRUE)
  # The note is named by its form: the bare label stands nowhere in the
  # section any more.
  expect_no_match(page$ssi, paste0("**", page$sR$notes, "**"), fixed = TRUE)
  # A note is not a stored value, and a form that holds a note does not
  # claim "nothing further is recorded on this form" above it, so the
  # without-values line is absent for this note-bearing form.
  blocks <- stay_blocks(page$ssi, page$stay_from_prefix)
  moved <- blocks[vapply(blocks, function(b)
    grepl("Entered on a form whose stage table holds no row", b$text,
      fixed = TRUE), logical(1))]
  expect_equal(length(moved), 1L)
  expect_no_match(moved[[1]]$text, page$no_form_values, fixed = TRUE)
})

test_that("the Infections intro follows the forms, not the stage's own tables", {
  ds <- fixture_import_pdr_cancelled_stays()

  # Deliberate fault of the record: every infection stage's own table
  # stands empty while the forms of those stages stand in the event list —
  # which is what an import yields wherever a form answered nothing. The
  # intro guard reads the forms: were it to ask the stage's tables instead,
  # the copy would claim no infection was recorded while sections below
  # still print the forms' agents.
  ds_copy <- ds
  ds_copy$sepsisData <- dplyr::filter(ds$sepsisData, FALSE)
  ds_copy$necData <- dplyr::filter(ds$necData, FALSE)
  ds_copy$pneumoniaData <- dplyr::filter(ds$pneumoniaData, FALSE)
  ds_copy$ssiData <- dplyr::filter(ds$ssiData, FALSE)
  page <- pdr_page("PAT_1", ds_copy)

  expect_gte(nrow(ds$events |>
    dplyr::filter(.data$event_type_key == "bsi")), 2L)
  expect_equal(nrow(ds_copy$ssiData), 0L)
  expect_match(page$bsi, page$sR$primary_sepsis_bsi_sc, fixed = TRUE)
  expect_no_match(page$infections, page$sR$no_infections, fixed = TRUE)
})

test_that("a form with stage answers but no agent does not claim to hold nothing", {
  ds <- fixture_import_pdr_cancelled_stays()

  # A form that answered the stage's questions records answers even where
  # this section prints none of their values, so the line stands only for a
  # form that holds nothing at all — no agent and no row in the stage's
  # table. No form of the record answers a stage question without naming an
  # agent, so the copy answers one on the sepsis form of 4 March and drops
  # its agent: the form now stands in the stage's table with no agent, and
  # must print its date without claiming to hold nothing.
  form <- ds$events |>
    dplyr::filter(.data$event_type_key == "bsi",
      .data$occurredAt == as.Date("2024-03-04"))
  expect_equal(nrow(form), 1L)
  event_key <- form$event_key[[1]]
  expect_equal(nrow(ds$sepsisData |>
    dplyr::filter(.data$event_key == !!event_key)), 0L)
  expect_gte(nrow(ds$infectiousAgentFindings |>
    dplyr::filter(.data$event_key == !!event_key)), 1L)
  ds_copy <- ds
  ds_copy$infectiousAgentFindings <- ds$infectiousAgentFindings |>
    dplyr::filter(.data$event_key != !!event_key)
  ds_copy$sepsisData <- dplyr::bind_rows(ds$sepsisData,
    dplyr::tibble(event_key = !!event_key))
  page <- pdr_page("PAT_1", ds_copy)

  forms <- page$infection_forms |> dplyr::filter(.data$stage == "bsi")
  own_index <- which(forms$event_key == event_key)
  expect_equal(length(own_index), 1L)
  blocks <- stay_blocks(page$bsi, page$stay_from_prefix)
  expect_match(blocks[[own_index]]$text, forms$date_label[[own_index]],
    fixed = TRUE)
  expect_no_match(blocks[[own_index]]$text, page$no_form_values, fixed = TRUE)
})

test_that("a form that answers one question alone prints what it holds", {
  h <- report_helpers_env()
  ds <- fixture_import_pdr_cancelled_stays()
  page <- pdr_page("PAT_1", ds)

  # A surgical site infection's form that holds infectious agents alone has
  # no row in the stage's own table; the agents must reach the copy below
  # their stay all the same.
  ssi_agents_only <- ds$events |>
    dplyr::filter(.data$event_type_key == "ssi") |>
    dplyr::anti_join(ds$ssiData, by = "event_key") |>
    dplyr::semi_join(ds$infectiousAgentFindings, by = "event_key")
  expect_gte(nrow(ssi_agents_only), 1L)
  own_agents <- ds$infectiousAgentFindings |>
    dplyr::filter(.data$event_key %in% ssi_agents_only$event_key)
  catalogue <- neoipcr::get_infectious_agents()
  agent_names <- catalogue$concept_name[match(as.character(own_agents$pathogen_key),
    as.character(catalogue$id))]
  expect_true(all(nzchar(agent_names)))
  for (nm in unique(agent_names)) {
    expect_match(page$ssi, nm, fixed = TRUE)
  }

  # A surveillance-end form that holds one antibiotic substance with its
  # days alone has no row in the end table either; the substance and its
  # days stand on the copy.
  end_days_only <- ds$events |>
    dplyr::filter(.data$event_type_key == "end") |>
    dplyr::anti_join(ds$surveillanceEndData, by = "event_key") |>
    dplyr::semi_join(ds$substanceDays, by = "event_key")
  expect_gte(nrow(end_days_only), 1L)
  sub_rows <- ds$substanceDays |>
    dplyr::filter(.data$event_key %in% end_days_only$event_key)
  options <- ds$metadata$options |>
    dplyr::filter(.data$optionSet_code == "NEOIPC_ANTIMICROBIAL_SUBSTANCES")
  display <- options$displayName[match(sub_rows$substance_code, options$code)]
  expect_true(all(nzchar(display)))
  for (nm in unique(display)) {
    expect_match(page$surveillance_end, nm, fixed = TRUE)
  }
  expect_match(page$surveillance_end,
    paste0(as.character(sub_rows$days[[1]]), page$sR$unit_separator,
      page$sR$days), fixed = TRUE)

  # An open form that holds nothing but a note — at NEC, at HAP, and at
  # SSI — prints under its stay with its note: the record stays silent at
  # no stage.
  for (stage in c("nec", "hap", "ssi")) {
    stage_table <- switch(stage, nec = "necData", hap = "pneumoniaData",
      ssi = "ssiData")
    noted <- ds$events |>
      dplyr::filter(.data$event_type_key == stage) |>
      dplyr::anti_join(ds[[stage_table]], by = "event_key") |>
      dplyr::semi_join(ds$eventNotes, by = "event_key")
    expect_gte(nrow(noted), 1L)
    notes <- ds$eventNotes |>
      dplyr::filter(.data$event_key %in% noted$event_key)
    for (j in seq_len(nrow(notes))) {
      expect_match(page[[stage]], h$escape_markdown_lines(notes$value[[j]]),
        fixed = TRUE)
    }
  }
})

test_that("free text enters the document escaped and keeps its lines", {
  h <- report_helpers_env()
  ds <- fixture_import_pdr_cancelled_stays()
  page <- pdr_page("PAT_1", ds)

  stays <- ds$enrollments |>
    dplyr::filter(.data$patient_key == ds$patients$patient_key[
      ds$patients$patient_id == "PAT_1"])
  pair <- ds$enrollment_notes |>
    dplyr::semi_join(stays, by = "enrollment_key") |>
    dplyr::arrange(.data$storedAt)
  markup_row <- pair[grepl("<clean>", pair$value, fixed = TRUE), ]
  expect_equal(nrow(markup_row), 1L)
  # The plain twin is the one earlier note of the same stay — the record's
  # other notes stand on other stays and must not enter the pair.
  plain_row <- pair |>
    dplyr::filter(.data$enrollment_key == markup_row$enrollment_key[[1]],
      .data$storedAt < markup_row$storedAt[[1]])
  expect_equal(nrow(plain_row), 1L)
  expect_true(grepl("\n", markup_row$value[[1]], fixed = TRUE))

  escaped <- h$escape_markdown_lines(markup_row$value[[1]])
  # The line break survives as a Markdown hard break, and the tag, the
  # strike, and the backslash enter the document as typed, never as markup.
  expect_true(grepl("  \n", escaped, fixed = TRUE))
  expect_match(page$stays, escaped, fixed = TRUE)
  expect_no_match(page$stays, "<clean>", fixed = TRUE)
  expect_no_match(page$stays, "~~out~~", fixed = TRUE)
  expect_no_match(page$stays, "\n#1", fixed = TRUE)

  # The pair prints in the order of the moments they were stored,
  # whichever order the import happened to hand the rows over in.
  pos_earlier <- regexpr(h$escape_markdown_lines(plain_row$value[[1]]),
    page$stays, fixed = TRUE)
  pos_later <- regexpr(escaped, page$stays, fixed = TRUE)
  expect_gt(pos_earlier, 0)
  expect_gt(pos_later, 0)
  expect_lt(pos_earlier, pos_later)
})

# The Pandoc that the installed Quarto ships — the one the render runs —
# or the one on the PATH; NULL when neither is found, which the tests that
# read a rendered document name as skipped.
find_pandoc <- function() {
  exe <- unname(Sys.which("pandoc"))
  if (nzchar(exe)) return(exe)
  quarto <- unname(Sys.which("quarto"))
  if (nzchar(quarto)) {
    side <- file.path(dirname(quarto), "tools", "pandoc")
    for (cand in c(paste0(side, ".exe"), side)) {
      if (file.exists(cand)) return(cand)
    }
  }
  NULL
}

# A Markdown fragment converted to a full document in the given format by
# that Pandoc, read in and back through files so that no text rides on the
# shell's encoding. The output comes back as one string.
pandoc_convert <- function(exe, md, to) {
  md_file <- tempfile(fileext = ".md")
  out_file <- tempfile(fileext = if (identical(to, "html")) ".html" else ".tex")
  con <- file(md_file, open = "wb")
  writeBin(charToRaw(paste0(enc2utf8(md), "\n")), con)
  close(con)
  status <- suppressWarnings(system2(exe,
    c(shQuote(md_file), "-f", "markdown", "-t", to,
      "-o", shQuote(out_file)),
    stdout = NULL, stderr = NULL))
  expect_identical(status, 0L)
  paste(readLines(out_file, encoding = "UTF-8", warn = FALSE), collapse = "\n")
}

# The two notes of one stay, with the indices of their rows in the
# dataset's own table: the earlier plain one and the later `<clean>` one.
# Their values are rewritten to the shape a test needs — the record drives
# the report through the import's mock, which is the harness's one
# sanctioned replacement.
pdr_note_pair <- function(ds) {
  notes <- ds$enrollment_notes
  markup_at <- which(grepl("<clean>", notes$value, fixed = TRUE))
  expect_equal(length(markup_at), 1L)
  twin_at <- which(notes$enrollment_key == notes$enrollment_key[[markup_at]] &
    notes$storedAt < notes$storedAt[[markup_at]])
  expect_equal(length(twin_at), 1L)
  c(twin = twin_at[[1]], markup = markup_at[[1]])
}

# The section of the admission copy one stay's notes stand in, by the
# heading the report itself gave the stay.
stay_note_section <- function(page, heading) {
  section_of(page$stays, stay_from_line(heading, page$sR))
}

test_that("a note whose text is missing or empty reads as not recorded", {
  h <- report_helpers_env()
  ds <- fixture_import_pdr_cancelled_stays()
  pair_at <- pdr_note_pair(ds)
  note_key <- ds$enrollment_notes$enrollment_key[[pair_at[["twin"]]]]
  ds$enrollment_notes$value[[pair_at[["twin"]]]] <- NA_character_
  ds$enrollment_notes$value[[pair_at[["markup"]]]] <- ""
  page <- pdr_page("PAT_1", ds)

  rows <- page$stay_notes[page$stay_notes$enrollment_key == note_key, ]
  expect_equal(nrow(rows), 2L)
  section <- stay_note_section(page, rows$heading[[1]])
  expect_false(is.null(section))
  # Neither the bare NA of the import's missing text nor the bare stamp of
  # the empty one: both say what is missing in the copy's own words.
  expect_no_match(section, "- NA", fixed = TRUE)
  recorded <- as.character(h$escape_markdown(as.character(page$sR$not_recorded)))
  expect_match(section, paste0("- ", recorded, " (", rows$stamp[[1]], ")"),
    fixed = TRUE)
  expect_match(section, paste0("- ", recorded, " (", rows$stamp[[2]], ")"),
    fixed = TRUE)
})

test_that("a note with an empty line between its paragraphs keeps its shape", {
  h <- report_helpers_env()
  ds <- fixture_import_pdr_cancelled_stays()
  pair_at <- pdr_note_pair(ds)
  # The earlier note carries blank lines at both ends, which stand for
  # nothing; the later one an empty line inside, which stands for the
  # paragraph break its author typed, with trailing blank lines to drop.
  note_key <- ds$enrollment_notes$enrollment_key[[pair_at[["twin"]]]]
  ds$enrollment_notes$value[[pair_at[["twin"]]]] <- "\nAlpha note.\n"
  ds$enrollment_notes$value[[pair_at[["markup"]]]] <-
    "First paragraph.\n\nSecond paragraph.\n\n\n"
  page <- pdr_page("PAT_1", ds)

  rows <- page$stay_notes[page$stay_notes$enrollment_key == note_key, ]
  expect_equal(nrow(rows), 2L)
  # The harness keeps the table's own row order while the copy prints the
  # notes in the order they were stored: the stamp of each note is read
  # from its row by its text, never by a row position.
  alpha_stamp <- rows$stamp[grepl("Alpha", rows$value, fixed = TRUE)]
  multi_stamp <- rows$stamp[grepl("First paragraph", rows$value, fixed = TRUE)]
  expect_equal(length(alpha_stamp), 1L)
  expect_equal(length(multi_stamp), 1L)
  section <- stay_note_section(page, rows$heading[[1]])
  expect_false(is.null(section))
  # The note's lines are a list item: an empty line ends a paragraph and
  # no hard break stands before it; every further line stands indented so
  # it stays inside the item; and an empty line after each note.
  expect_match(section, paste0(
    "- ", h$escape_markdown("Alpha note."),
    " (", alpha_stamp[[1]], ")\n\n",
    "- ", h$escape_markdown("First paragraph."), "\n\n  ",
    h$escape_markdown("Second paragraph."),
    " (", multi_stamp[[1]], ")"),
    fixed = TRUE)
})

test_that("Pandoc keeps a note with paragraphs inside one list item", {
  exe <- find_pandoc()
  if (is.null(exe)) {
    skip("no Pandoc found in an installed Quarto or on the PATH")
  }
  skip_if_not_installed("xml2")
  ds <- fixture_import_pdr_cancelled_stays()
  pair_at <- pdr_note_pair(ds)
  note_key <- ds$enrollment_notes$enrollment_key[[pair_at[["twin"]]]]
  ds$enrollment_notes$value[[pair_at[["twin"]]]] <- "\nAlpha note.\n"
  ds$enrollment_notes$value[[pair_at[["markup"]]]] <-
    "First paragraph.\n\nSecond paragraph.\n\n\n"
  page <- pdr_page("PAT_1", ds)
  rows <- page$stay_notes[page$stay_notes$enrollment_key == note_key, ]
  section <- stay_note_section(page, rows$heading[[1]])
  html <- pandoc_convert(exe, section, "html")

  doc <- xml2::read_html(html, encoding = "UTF-8")
  items <- xml2::xml_find_all(doc, ".//li")
  texts <- xml2::xml_text(items)
  # Both notes stand in the list, each in one item of its own: a second
  # paragraph must not fall out of the item and carry the later notes into
  # the text around the list.
  alpha <- items[grepl("Alpha note", texts, fixed = TRUE)]
  expect_equal(length(alpha), 1L)
  second <- items[grepl("Second paragraph", texts, fixed = TRUE)]
  expect_equal(length(second), 1L)
  paragraphs <- xml2::xml_find_all(second[[1]], ".//p")
  expect_equal(length(paragraphs), 2L)
  outside <- xml2::xml_find_all(doc,
    ".//p[contains(text(), 'Second paragraph')]/parent::*")
  expect_equal(length(outside), 1L)
  expect_identical(xml2::xml_name(outside[[1]]), "li")
})

test_that("a word too long for one LaTeX line gets break points in a PDF only", {
  h <- report_helpers_env()
  ds <- fixture_import_pdr_cancelled_stays()
  pair_at <- pdr_note_pair(ds)
  # A 59-character word whose 40th escaped character is the backslash of
  # the escaped period: the break must step back over the escape rather
  # than cut between the backslash and the period.
  ds$enrollment_notes$value[[pair_at[["markup"]]]] <-
    paste0(strrep("a", 39), ".", strrep("a", 20), " tail.")
  page <- pdr_page("PAT_1", ds)
  expect_no_match(page$stays, "allowbreak", fixed = TRUE)

  old_to <- knitr::opts_knit$get("rmarkdown.pandoc.to")
  on.exit(knitr::opts_knit$set(rmarkdown.pandoc.to = old_to))
  knitr::opts_knit$set(rmarkdown.pandoc.to = "latex")
  page_tex <- pdr_page("PAT_1", ds)
  span <- "`\\allowbreak{}`{=latex}"
  expect_match(page_tex$stays, paste0(
    strrep("a", 39), span, "\\.", strrep("a", 20)), fixed = TRUE)
})

test_that("Pandoc carries the break points into LaTeX and drops them elsewhere", {
  exe <- find_pandoc()
  if (is.null(exe)) {
    skip("no Pandoc found in an installed Quarto or on the PATH")
  }
  h <- report_helpers_env()
  ds <- fixture_import_pdr_cancelled_stays()
  pair_at <- pdr_note_pair(ds)
  ds$enrollment_notes$value[[pair_at[["markup"]]]] <-
    paste0(strrep("a", 39), ".", strrep("a", 20), " tail.")
  old_to <- knitr::opts_knit$get("rmarkdown.pandoc.to")
  on.exit(knitr::opts_knit$set(rmarkdown.pandoc.to = old_to))
  knitr::opts_knit$set(rmarkdown.pandoc.to = "latex")
  page_tex <- pdr_page("PAT_1", ds)
  span <- "`\\allowbreak{}`{=latex}"
  note_lines <- grep("allowbreak",
    strsplit(page_tex$stays, "\n", fixed = TRUE)[[1]], fixed = TRUE,
    value = TRUE)
  expect_gte(length(note_lines), 1L)

  tex <- pandoc_convert(exe, note_lines[[1]], "latex")
  expect_match(tex, "\\allowbreak{}", fixed = TRUE)
  expect_no_match(tex, "{=latex}", fixed = TRUE)
  html <- pandoc_convert(exe, note_lines[[1]], "html")
  expect_no_match(html, "allowbreak", fixed = TRUE)
  expect_match(html, paste0(strrep("a", 39), ".", strrep("a", 20)),
    fixed = TRUE)
})

test_that("a missing demographic or audit value reads as not recorded", {
  ds <- fixture_import_pdr_cancelled_stays()
  # The copy's own words stand for every value the record does not hold.
  # The fixture's first patient already lacks a sex; the birth weight, the
  # gestational age, and the stored moments of two audit rows are taken
  # away for the test.
  ds$patients$sex[[1]] <- NA
  ds$patients$birth_weight[[1]] <- NA
  ds$patients$total_gestation_days[[1]] <- NA
  own_events <- which(ds$events$patient_key == 1L)
  ds$events$createdAt[[own_events[[1]]]] <- as.POSIXct(NA)
  ds$events$updatedAt[[own_events[[2]]]] <- as.POSIXct(NA)
  page <- pdr_page("PAT_1", ds)
  not_recorded <- as.character(page$sR$not_recorded)
  # A table cell with the given label and value, with the label and value
  # escaped: a label like "Birth weight (g)" would otherwise open a
  # capturing group, and an unescaped pipe would open an empty alternation
  # that matches every string.
  cell_pattern <- function(label) {
    esc <- function(x) gsub("([]|[{}()+*^$|?.\\\\])", "\\\\\\1", x)
    paste0("\\| *", esc(label), " *\\| *", esc(not_recorded), " *\\|")
  }

  # No bare NA and no "N/A" in either table: every missing value speaks.
  expect_no_match(page$demographics, "\\| *NA *\\|")
  expect_no_match(page$demographics, "N/A", fixed = TRUE)
  expect_match(page$demographics, cell_pattern(page$sR$field$sex))
  expect_match(page$demographics, cell_pattern(page$sR$field$birth_weight))
  expect_match(page$demographics, cell_pattern(page$sR$field$gestational_age))

  expect_no_match(page$audit, "\\| *NA *\\|")
  expect_gte(
    lengths(regmatches(page$audit,
      gregexpr(not_recorded, page$audit, fixed = TRUE)))[[1]], 2)
})

test_that("a missing text is shaped as an empty one", {
  # A stored note can arrive as a missing value through the JSON shapes;
  # the shaper turns it into the empty text it stands for, never into the
  # string "NA" the copy exists to keep out.
  h <- report_helpers_env()
  expect_equal(h$escape_markdown_lines(NA_character_), "")
  expect_equal(h$escape_markdown_lines(c("kept", NA)), c("kept", ""))
})

test_that("two stays without an admission date take numbers and one alone stays plain", {
  ds <- fixture_import_pdr_cancelled_stays()
  h <- report_helpers_env()
  # Stays 4 and 3 of the first patient, the second created before the
  # first: their admission dates are taken away together, so the copy must
  # number them in the order it lists stays.
  ds$enrollments$enrolledAt[
    ds$enrollments$enrollment_key %in% c(3L, 4L)] <- NA
  page <- pdr_page("PAT_1", ds)
  numbered <- function(n) as.character(h$interpolate_translation(
    page$sR$stay_without_date_numbered, number = n))
  plain <- as.character(h$interpolate_translation(page$sR$stay_without_date))

  first <- section_of(page$stays, numbered(1))
  second <- section_of(page$stays, numbered(2))
  expect_false(is.null(first))
  expect_false(is.null(second))
  # The order is the listing's: stay 4, created first and cancelled, takes
  # number 1; stay 3, the birth stay standing complete, takes number 2.
  expect_lt(regexpr(numbered(1), page$stays, fixed = TRUE)[[1]],
    regexpr(numbered(2), page$stays, fixed = TRUE)[[1]])
  expect_match(first, page$sR$stay_cancelled_notice, fixed = TRUE)
  expect_no_match(first, page$sR$admission_type$day_of_birth, fixed = TRUE)
  expect_match(second, page$sR$admission_type$day_of_birth, fixed = TRUE)
  # The audit trail names the numbered stay of every event it lists; the
  # stay without a form of its own stands in no trail row.
  expect_match(page$audit, numbered(2), fixed = TRUE)
  expect_no_match(page$audit, numbered(1), fixed = TRUE)

  # One stay alone without a date keeps the plain words: a lone stay needs
  # no number, and the old string stays for it.
  ds_single <- fixture_import_pdr_cancelled_stays()
  ds_single$enrollments$enrolledAt[
    ds_single$enrollments$enrollment_key == 5L] <- NA
  page_single <- pdr_page("PAT_2", ds_single)
  expect_match(page_single$stays, plain, fixed = TRUE)
  expect_no_match(page_single$stays, "Stay 1 (", fixed = TRUE)
})

test_that("a record whose stay holds no form says so, and a record read without times keeps the old words", {
  ds <- fixture_import_pdr_cancelled_stays()
  # The third patient's one form goes with its one event: the stay stands,
  # and the copy must say that no form is recorded.
  own_events <- ds$events$event_key[ds$events$patient_key == 3L]
  expect_gte(length(own_events), 1L)
  ds$events <- dplyr::filter(ds$events, !.data$event_key %in% own_events)
  ds$admissionData <- dplyr::filter(
    ds$admissionData, !.data$event_key %in% own_events)
  page <- pdr_page("PAT_3", ds)
  expect_match(page$audit, page$sR$audit_no_forms, fixed = TRUE)
  expect_no_match(page$audit, page$sR$no_audit_data, fixed = TRUE)

  # The old sentence stands where the record was read without its stored
  # times: there the copy cannot tell a form from none.
  ds_notimes <- fixture_import_pdr_cancelled_stays()
  ds_notimes$events$createdAt <- NULL
  ds_notimes$events$updatedAt <- NULL
  page_notimes <- pdr_page("PAT_1", ds_notimes)
  expect_match(page_notimes$audit, page_notimes$sR$no_audit_data,
    fixed = TRUE)
})

test_that("every admission form of a stay prints its values under its own date", {
  ds <- fixture_import_pdr_cancelled_stays()
  h <- report_helpers_env()
  # A second admission form on the birth stay: the same fields, a different
  # type and date. The copy must print both forms' values, each under a
  # line naming its date, and the second form here stands without a date
  # for the form's own words to show.
  birth_adm <- ds$events |>
    dplyr::filter(.data$enrollment_key == 3L,
      .data$event_type_key == "adm")
  expect_equal(nrow(birth_adm), 1L)
  second_form <- birth_adm
  second_form$event_key <- 901L
  second_form$occurredAt <- as.Date(NA)
  form_rows <- ds$admissionData |>
    dplyr::filter(.data$event_key == birth_adm$event_key[[1]])
  expect_gte(nrow(form_rows), 1L)
  form_rows$event_key <- 901L
  form_rows$type <- "3"
  ds$events <- dplyr::bind_rows(ds$events, second_form)
  ds$admissionData <- dplyr::bind_rows(ds$admissionData, form_rows)
  page <- pdr_page("PAT_1", ds)

  heading <- h$format_date_named(as.Date("2024-01-01"), page$sR)
  section <- stay_note_section(page, heading)
  expect_false(is.null(section))
  # The two forms' types stand apart: the one the record holds and the
  # type of the second form, which today prints nowhere.
  first_label <- page$sR$admission_type$day_of_birth
  second_label <- page$sR$admission_type$after_day_of_birth
  expect_match(section, first_label, fixed = TRUE)
  expect_match(section, second_label, fixed = TRUE)
  # With more than one form, a line stands above each: the date of the one
  # whose event carries a date, the plain words for the one whose event
  # does not.
  first_line <- as.character(h$interpolate_translation(
    page$sR$admission_form_of, date = heading))
  second_line <- as.character(h$interpolate_translation(
    page$sR$admission_form_without_date))
  expect_match(section, first_line, fixed = TRUE)
  expect_match(section, second_line, fixed = TRUE)

  # A single form needs no line: it stands under the stay's own heading as
  # before, with the date line's words nowhere in the section.
  page_single <- pdr_page("PAT_2", fixture_import_pdr_cancelled_stays())
  heading_single <- h$format_date_named(as.Date("2024-02-01"),
    page_single$sR)
  section_single <- stay_note_section(page_single, heading_single)
  expect_false(is.null(section_single))
  expect_no_match(section_single, as.character(h$interpolate_translation(
    page_single$sR$admission_form_of, date = heading_single)),
    fixed = TRUE)
})

test_that("an admission form without values says so under its date", {
  ds <- fixture_import_pdr_cancelled_stays()
  h <- report_helpers_env()
  # Two further admission forms on the birth stay: one whose record holds
  # no value row at all, one whose value row holds neither a type nor a day
  # of life. Each is a form, so each stands under a line of its own and
  # says what it lacks; none may vanish, and none may leave a table of
  # empty cells.
  birth_adm <- ds$events |>
    dplyr::filter(.data$enrollment_key == 3L,
      .data$event_type_key == "adm")
  expect_equal(nrow(birth_adm), 1L)
  form_rows <- ds$admissionData |>
    dplyr::filter(.data$event_key == birth_adm$event_key[[1]])
  empty_no_row <- birth_adm
  empty_no_row$event_key <- 902L
  empty_no_row$occurredAt <- as.Date("2024-03-05")
  empty_fields <- birth_adm
  empty_fields$event_key <- 903L
  empty_fields$occurredAt <- as.Date(NA)
  empty_row <- form_rows
  empty_row$event_key <- 903L
  empty_row$type <- NA
  empty_row$dol <- NA
  ds$events <- dplyr::bind_rows(ds$events, empty_no_row, empty_fields)
  ds$admissionData <- dplyr::bind_rows(ds$admissionData, empty_row)
  page <- pdr_page("PAT_1", ds)

  heading <- h$format_date_named(as.Date("2024-01-01"), page$sR)
  section <- stay_note_section(page, heading)
  expect_false(is.null(section))
  dated_form <- as.character(h$interpolate_translation(
    page$sR$admission_form_of,
    date = h$format_date_named(as.Date("2024-03-05"), page$sR)))
  expect_match(section, dated_form, fixed = TRUE)
  expect_match(section, as.character(h$interpolate_translation(
    page$sR$admission_form_without_date)), fixed = TRUE)
  # Both empty forms speak; no third statement stands anywhere else.
  expect_equal(
    lengths(regmatches(section, gregexpr(
      as.character(page$sR$no_form_values), section, fixed = TRUE)))[[1]], 2)
  # Exactly the two tables the stay always holds — the heading table and
  # the one form's values — and no third: an empty form leaves no table of
  # empty cells. Separator lines are counted whole, one per table, so the
  # column count of a table does not enter.
  table_separators <- grep("^\\|(:?-+\\|)+$",
    strsplit(section, "\n", fixed = TRUE)[[1]])
  expect_equal(length(table_separators), 2L)
})

test_that("free text the PDF cannot show is announced for a PDF render only", {
  # The PDF's fonts cover the Latin, Greek, Cyrillic, and Devanagari
  # letters and the signs without a script of their own; Hebrew, Arabic,
  # Chinese, Japanese, and emoji stand outside them and would print as
  # empty boxes. The build names such texts for a PDF alone: the HTML copy
  # shows them whole. Devanagari is covered by a fallback font and the
  # mathematical signs by theirs, so neither is announced.
  withr::local_envvar(NEOIPC_LOG_FILE = tempfile())
  announce <- function(patient_id, ds, latex) {
    old_to <- knitr::opts_knit$get("rmarkdown.pandoc.to")
    on.exit(knitr::opts_knit$set(rmarkdown.pandoc.to = old_to))
    if (latex) knitr::opts_knit$set(rmarkdown.pandoc.to = "latex")
    capture.output(
      type = "message",
      page <- pdr_page(patient_id, ds))
  }

  ds <- fixture_import_pdr_cancelled_stays()
  pair_at <- pdr_note_pair(ds)
  ds$enrollment_notes$value[[pair_at[["twin"]]]] <- "\u05e9\u05dc\u05d5\u05dd \u05e2\u05d3\u05d9\u05d9\u05dd"
  ds$enrollment_notes$value[[pair_at[["markup"]]]] <-
    paste0("\u4e2d\u6587 ", "\U0001F600")
  line <- sprintf(
    "WARN [patient-data-report] The record holds free text in %d place(s) that the PDF cannot show; the HTML copy shows it whole.",
    2)
  expect_match(paste(announce("PAT_1", ds, latex = TRUE), collapse = "\n"),
    line, fixed = TRUE)
  # The very record renders in silence for the HTML copy.
  expect_no_match(
    paste(announce("PAT_1", ds, latex = FALSE), collapse = "\n"),
    "the PDF cannot show", fixed = TRUE)

  # Covered scripts and signs stay unannounced: Devanagari through its
  # fallback font, the mathematical and symbol signs through theirs.
  ds_covered <- fixture_import_pdr_cancelled_stays()
  pair_at <- pdr_note_pair(ds_covered)
  ds_covered$enrollment_notes$value[[pair_at[["twin"]]]] <-
    "\u0915\u092e\u0932 \u0935\u0923"
  ds_covered$enrollment_notes$value[[pair_at[["markup"]]]] <-
    "WBC \u2265 12, lines \u2192 \u2713"
  expect_no_match(
    paste(announce("PAT_1", ds_covered, latex = TRUE), collapse = "\n"),
    "the PDF cannot show", fixed = TRUE)
})

test_that("the announced number of notes holds for every shape of the record", {
  # The number the build announces covers both note tables: a note on a
  # stay, a note on a form, and both together must announce their true
  # count, and a record without notes must announce nothing. The wrapper
  # reads this line back, so the shape of the line stands here too.
  line <- function(n) sprintf(
    "WARN [patient-data-report] The record holds %d free-text note(s).", n)
  all_notes <- fixture_import_pdr_cancelled_stays()
  expect_equal(nrow(all_notes$enrollment_notes |>
    dplyr::filter(.data$enrollment_key %in% c(1L, 3L, 4L, 6L, 7L))), 5L)
  expect_equal(nrow(all_notes$eventNotes), 7L)

  withr::local_envvar(NEOIPC_LOG_FILE = tempfile())

  announce <- function(patient_id, ds) {
    msgs <- capture.output(
      type = "message",
      page <- pdr_page(patient_id, ds))
    list(page = page, text = paste(msgs, collapse = "\n"))
  }

  both <- announce("PAT_1", fixture_import_pdr_cancelled_stays())
  expect_match(both$text, line(12), fixed = TRUE)

  ds_form_only <- fixture_import_pdr_cancelled_stays()
  ds_form_only$enrollment_notes <- NULL
  form_only <- announce("PAT_1", ds_form_only)
  expect_match(form_only$text, line(7), fixed = TRUE)
  expect_no_match(form_only$text, line(12), fixed = TRUE)

  ds_stay_only <- fixture_import_pdr_cancelled_stays()
  ds_stay_only$eventNotes <- NULL
  stay_only <- announce("PAT_1", ds_stay_only)
  expect_match(stay_only$text, line(5), fixed = TRUE)
  expect_no_match(stay_only$text, line(12), fixed = TRUE)

  # A record with no notes at all — its own, and its neighbour's: the
  # third patient holds none in the fixture.
  none <- announce("PAT_3", fixture_import_pdr_cancelled_stays())
  expect_no_match(none$text, "free-text note", fixed = TRUE)
})

test_that("the name typed for an unlisted infectious agent stands in the copy", {
  h <- report_helpers_env()
  ds <- fixture_import_pdr_cancelled_stays()
  page <- pdr_page("PAT_1", ds)

  typed_all <- ds$unknownPathogenNames
  expect_gte(nrow(typed_all), 1L)
  # The unlisted agent's own form: the finding carrying the list's "Not
  # listed" entry and the word typed beside it. A second typed name stands
  # on a finding with no code at all in this record now; its own test names
  # it below.
  finding <- ds$infectiousAgentFindings |>
    dplyr::filter(as.character(.data$pathogen_key) == "0")
  expect_equal(nrow(finding), 1L)
  typed <- typed_all |>
    dplyr::filter(.data$agent_finding_key == finding$agent_finding_key[[1]])
  expect_equal(nrow(typed), 1L)
  catalogue <- neoipcr::get_infectious_agents()
  unlisted <- catalogue$concept_name[as.character(catalogue$id) == "0"]
  expect_equal(length(unlisted), 1L)

  event <- ds$events |> dplyr::filter(.data$event_key == finding$event_key[[1]])
  date_label <- h$format_date_named(event$occurredAt[[1]], page$sR)
  blocks <- stay_blocks(page$bsi, page$stay_from_prefix)
  # The form's own block: the one dated as its event date, not a block that
  # only carries that date in a note's stored moment.
  own <- blocks[vapply(blocks, function(b)
    grepl(paste0(":** ", date_label), b$text, fixed = TRUE), logical(1))]
  expect_equal(length(own), 1L)
  # The wording for an unlisted agent stands, and beside it the word the
  # hospital wrote, escaped like every other free text.
  expect_match(own[[1]]$text, unlisted, fixed = TRUE)
  expect_match(own[[1]]$text, h$escape_markdown_lines(typed$name[[1]]),
    fixed = TRUE)
  expect_no_match(page$bsi, "<coagulase>", fixed = TRUE)

  # An older import stands without the typed-name table: the report reads
  # it all the same, and the copy shows the wording for the unlisted agent
  # alone — no typed name, and no "NA" where one would have stood.
  ds_old <- ds
  ds_old$unknownPathogenNames <- NULL
  page_old <- pdr_page("PAT_1", ds_old)
  expect_match(page_old$bsi, unlisted, fixed = TRUE)
  expect_no_match(page_old$bsi, h$escape_markdown_lines(typed$name[[1]]),
    fixed = TRUE)
  expect_no_match(page_old$bsi, "\\bNA\\b")
})

# The order the copy names an infectious agent by, wherever its name prints:
# the list's name, with the typed name beside it where the list's entry is
# "Not listed" (the test above); the typed name alone; the code, where the
# list no longer has it; "Not recorded" where neither a name nor a code was
# recorded. The BSI form of 7 March holds a typed name with no code of its
# own, as the import leaves a form whose agent was typed because no stored
# option answered; the SSI form of 6 March stores, on its secondary-BSI
# element, a code no list entry carries — the code an option held before it
# was retired.
test_that("a typed name without a code of its own stands alone in the copy", {
  h <- report_helpers_env()
  ds <- fixture_import_pdr_cancelled_stays()
  typed <- ds$unknownPathogenNames |>
    dplyr::filter(grepl("Enterococcus", .data$name))
  expect_equal(nrow(typed), 1L)
  finding <- ds$infectiousAgentFindings |>
    dplyr::filter(.data$agent_finding_key == typed$agent_finding_key[[1]])
  expect_equal(nrow(finding), 1L)
  # The import leaves the finding without a code, so the copy cannot name
  # the agent through the list: only the word the hospital wrote stands.
  expect_true(is.na(finding$pathogen_key[[1]]))

  page <- pdr_page("PAT_1", ds)
  event <- ds$events |>
    dplyr::filter(.data$event_key == finding$event_key[[1]])
  date_label <- h$format_date_named(event$occurredAt[[1]], page$sR)
  blocks <- stay_blocks(page$bsi, page$stay_from_prefix)
  own <- blocks[vapply(blocks, function(b)
    grepl(paste0(":** ", date_label), b$text, fixed = TRUE), logical(1))]
  expect_equal(length(own), 1L)
  # The form stands under the stay admitted on 1 March 2024, the only stay
  # carrying these forms: the date alone must not let a misgrouped form pass.
  expect_match(own[[1]]$heading,
    h$format_date_named(as.Date("2024-03-01"), page$sR), fixed = TRUE)
  expect_match(own[[1]]$text, h$escape_markdown_lines(typed$name[[1]]),
    fixed = TRUE)
  # The wording for what was not recorded does not stand beside the name:
  # something was written, and the copy says it, escaped like every other
  # free text, with no "Not listed" and no "Not recorded" before it.
  expect_no_match(own[[1]]$text, page$sR$not_recorded, fixed = TRUE)
  expect_no_match(own[[1]]$text, "Not listed", fixed = TRUE)
})

test_that("a code the list no longer has prints the code it holds", {
  h <- report_helpers_env()
  ds <- fixture_import_pdr_cancelled_stays()
  stale <- ds$infectiousAgentFindings |>
    dplyr::filter(.data$pathogen_key == "999999")
  expect_equal(nrow(stale), 1L)
  expect_true(stale$secondary_bsi[[1]])
  # No typed name answers this finding; the code stands on its own.
  expect_equal(nrow(dplyr::filter(ds$unknownPathogenNames,
    .data$agent_finding_key == stale$agent_finding_key[[1]])), 0L)

  page <- pdr_page("PAT_1", ds)
  event <- ds$events |>
    dplyr::filter(.data$event_key == stale$event_key[[1]])
  date_label <- h$format_date_named(event$occurredAt[[1]], page$sR)
  blocks <- stay_blocks(page$ssi, page$stay_from_prefix)
  own <- blocks[vapply(blocks, function(b)
    grepl(paste0(":** ", date_label), b$text, fixed = TRUE), logical(1))]
  expect_equal(length(own), 1L)
  # The form stands under the stay admitted on 1 March 2024.
  expect_match(own[[1]]$heading,
    h$format_date_named(as.Date("2024-03-01"), page$sR), fixed = TRUE)
  # The cell names the code it holds — the copy does not deny that
  # something was recorded — and it does so under the secondary heading,
  # the same order the primary tables keep.
  expect_match(own[[1]]$text, page$sR$section$secondary_bsi, fixed = TRUE)
  expect_match(own[[1]]$text, as.character(h$interpolate_translation(
    page$sR$agent_code_not_in_list, code = "999999")), fixed = TRUE)
  expect_no_match(own[[1]]$text, page$sR$not_recorded, fixed = TRUE)
})

test_that("where neither a name nor a code was recorded the copy says so", {
  h <- report_helpers_env()
  ds <- fixture_import_pdr_cancelled_stays()
  typed <- ds$unknownPathogenNames |>
    dplyr::filter(grepl("Enterococcus", .data$name))
  expect_equal(nrow(typed), 1L)
  # An older import hands the finding over without the typed-name table:
  # from the report's sight neither a name nor a code was recorded, and the
  # cell says so in words — never a blank, never "NA".
  ds_old <- ds
  ds_old$unknownPathogenNames <- NULL
  page_old <- pdr_page("PAT_1", ds_old)
  finding <- ds$infectiousAgentFindings |>
    dplyr::filter(.data$agent_finding_key == typed$agent_finding_key[[1]])
  event <- ds$events |>
    dplyr::filter(.data$event_key == finding$event_key[[1]])
  date_label <- h$format_date_named(event$occurredAt[[1]], page_old$sR)
  blocks <- stay_blocks(page_old$bsi, page_old$stay_from_prefix)
  own <- blocks[vapply(blocks, function(b)
    grepl(paste0(":** ", date_label), b$text, fixed = TRUE), logical(1))]
  expect_equal(length(own), 1L)
  # The form stands under the stay admitted on 1 March 2024.
  expect_match(own[[1]]$heading,
    h$format_date_named(as.Date("2024-03-01"), page_old$sR), fixed = TRUE)
  expect_match(own[[1]]$text, page_old$sR$not_recorded, fixed = TRUE)
  expect_no_match(page_old$bsi, "Enterococcus", fixed = TRUE)
  expect_no_match(own[[1]]$text, "\\bNA\\b")
})

test_that("notes are named by the form they stand under", {
  h <- report_helpers_env()
  ds <- fixture_import_pdr_cancelled_stays()
  page <- pdr_page("PAT_1", ds)

  expect_match(page$stays, page$sR$notes_on_stay, fixed = TRUE)
  expect_match(page$stays, page$sR$notes_on_admission, fixed = TRUE)
  # The bare word stands nowhere: where notes print, the label names the
  # stay, the admission form, or the dated form.
  for (text in list(page$stays, page$bsi, page$ssi, page$surgical)) {
    expect_no_match(text, paste0("**", page$sR$notes, "**"), fixed = TRUE)
  }

  # One operation's note names its operation, with the procedure's date.
  noted_pro <- ds$events |>
    dplyr::filter(.data$event_type_key == "pro") |>
    dplyr::semi_join(ds$eventNotes, by = "event_key")
  expect_gte(nrow(noted_pro), 1L)
  pro_label <- as.character(h$interpolate_translation(
    page$sR$notes_on_operation,
    date = h$format_date_named(noted_pro$occurredAt[[1]], page$sR)))
  expect_match(page$surgical, pro_label, fixed = TRUE)

  # One stage form's note names its form and its date.
  noted_ssi <- ds$events |>
    dplyr::filter(.data$event_type_key == "ssi") |>
    dplyr::semi_join(ds$eventNotes, by = "event_key")
  expect_gte(nrow(noted_ssi), 1L)
  ssi_label <- as.character(h$interpolate_translation(page$sR$notes_on_form,
    form = page$sR$form_names$ssi,
    date = h$format_date_named(noted_ssi$occurredAt[[1]], page$sR)))
  expect_match(page$ssi, ssi_label, fixed = TRUE)
})

test_that("an empty stored value says not recorded, never NA", {
  ds <- fixture_import_pdr_cancelled_stays()

  # An infectious agent with no code and no word typed beside it: the name
  # cell speaks the plain phrase. The record holds a sepsis form whose agent
  # is a typed name alone and one whose finding carries neither, so the
  # faulted row is named by the shape under test, never by a row order.
  # (The moment and the source are faulted on their own below.)
  ds_copy <- ds
  plain <- ds$infectiousAgentFindings |>
    dplyr::filter(!is.na(.data$pathogen_key)) |>
    dplyr::semi_join(
      ds$events |> dplyr::filter(.data$event_type_key == "bsi"),
      by = "event_key") |>
    dplyr::anti_join(ds$unknownPathogenNames, by = "agent_finding_key")
  expect_gte(nrow(plain), 1L)
  ds_copy$infectiousAgentFindings$pathogen_key[
    ds_copy$infectiousAgentFindings$agent_finding_key ==
      plain$agent_finding_key[[1]]] <- NA
  page <- pdr_page("PAT_1", ds_copy)
  expect_match(page$bsi, page$sR$not_recorded, fixed = TRUE)
  expect_no_match(page$bsi, "\\bNA\\b")

  # No source anywhere on the findings: the table drops the source column,
  # since asking every row for a source none was stored for says nothing.
  ds_copy <- ds
  ds_copy$infectiousAgentFindings$source <- NA
  page <- pdr_page("PAT_1", ds_copy)
  expect_no_match(page$bsi, page$sR$field$source, fixed = TRUE)

  # A note without a stored moment: the stamp speaks the plain phrase.
  ds_copy <- ds
  adm_note <- ds$eventNotes |>
    dplyr::semi_join(
      ds$events |> dplyr::filter(.data$event_type_key == "adm"),
      by = "event_key")
  expect_gte(nrow(adm_note), 1L)
  row <- which(ds_copy$eventNotes$value == adm_note$value[[1]])
  expect_equal(length(row), 1L)
  ds_copy$eventNotes$storedAt[row] <- NA
  page <- pdr_page("PAT_1", ds_copy)
  expect_match(page$stays, paste0(" (", page$sR$not_recorded, ")"),
    fixed = TRUE)
})

test_that("operations are counted from their forms, not the stage's table", {
  h <- report_helpers_env()
  ds <- fixture_import_pdr_cancelled_stays()

  # The record's operation forms stand in the event list while the stage's
  # own table stands empty: the audit trail will still list the operations,
  # so the section may not claim none were recorded — it prints the forms,
  # each saying in words that its codes were not recorded.
  pro <- ds$events |> dplyr::filter(.data$event_type_key == "pro")
  expect_gte(nrow(pro), 1L)
  ds_copy <- ds
  ds_copy$surgeryData <- dplyr::filter(ds$surgeryData, FALSE)
  page <- pdr_page("PAT_1", ds_copy)
  expect_no_match(page$surgical, page$sR$no_procedures, fixed = TRUE)
  own <- pro |>
    dplyr::semi_join(
      ds$enrollments |>
        dplyr::filter(.data$patient_key == ds$patients$patient_key[
          ds$patients$patient_id == "PAT_1"]),
      by = "enrollment_key")
  expect_gte(nrow(own), 1L)
  expect_match(page$surgical,
    h$format_date_named(own$occurredAt[[1]], page$sR), fixed = TRUE)
  expect_match(page$surgical, page$sR$not_recorded, fixed = TRUE)
})

test_that("a cancelled stay reads as the department's cancelled entry", {
  ds <- fixture_import_pdr_cancelled_stays()
  page <- pdr_page("PAT_1", ds)

  cancelled <- page$stay_details |> dplyr::filter(.data$cancelled)
  expect_gte(nrow(cancelled), 1L)
  # The sentence the department's readers asked for, verbatim, wherever a
  # cancelled stay is named.
  expect_match(page$stays,
    "The department cancelled this stay's entry in the surveillance.",
    fixed = TRUE)
})

# DHIS2 asks for an event's date in a program that registers patients only
# where the event is active or completed, so a scheduled form stands in the
# record without one; a stay's admission date can be left empty too. Neither
# may vanish from a copy handed out under
# Article 15, and neither may print "NA": fields and cells say that nothing
# was recorded, and a line that names a stay or a form by its date reads as
# English without one.
test_that("a form entered back without its date stands under its stay", {
  h <- report_helpers_env()
  ds <- fixture_import_pdr_cancelled_stays()
  # The SSI form that carries a note: both its date field and its note
  # label name the date, so both must find words where the form has none.
  noted_ssi <- ds$events |>
    dplyr::filter(.data$event_type_key == "ssi") |>
    dplyr::semi_join(ds$eventNotes, by = "event_key")
  expect_gte(nrow(noted_ssi), 1L)
  event_key <- noted_ssi$event_key[[1]]
  stay <- ds$enrollments |>
    dplyr::filter(.data$enrollment_key == noted_ssi$enrollment_key[[1]])
  expect_equal(nrow(stay), 1L)
  ds_copy <- ds
  ds_copy$events$occurredAt[ds_copy$events$event_key == event_key] <- NA
  page <- pdr_page("PAT_1", ds_copy)

  # The form has not vanished: its stay still stands in the section, named
  # by the stay's own admission date. The stay may carry several forms of
  # this kind, each under its own line, so their texts stand together.
  heading <- h$format_date_named(stay$enrolledAt[[1]], page$sR)
  blocks <- stay_blocks(page$ssi, page$stay_from_prefix)
  own <- blocks[vapply(blocks, function(b) b$heading == heading, logical(1))]
  expect_gte(length(own), 1L)
  text <- paste(vapply(own, function(b) b$text, character(1)), collapse = "\n")
  # The date field says in words what the form does not hold.
  expect_match(text,
    paste0("**", page$sR$field$event_date, ":** ", page$sR$not_recorded),
    fixed = TRUE)
  # The note on it still names the form, in words that fit a dateless form.
  expect_match(text, as.character(h$interpolate_translation(
    page$sR$notes_on_form_without_date, form = page$sR$form_names$ssi)),
    fixed = TRUE)
  expect_no_match(text, "\\bNA\\b")
})

test_that("a stay without an admission date is still handed out", {
  ds <- fixture_import_pdr_cancelled_stays()
  cancelled <- ds$enrollments |>
    dplyr::filter(.data$status == "CANCELLED")
  expect_gte(nrow(cancelled), 1L)
  ds_copy <- ds
  ds_copy$enrollments$enrolledAt[
    ds_copy$enrollments$enrollment_key == cancelled$enrollment_key[[1]]] <- NA
  page <- pdr_page("PAT_1", ds_copy)

  # The stay has not vanished: its section still carries the words that name
  # a cancelled stay, and where the heading would name the admission date
  # the copy has its own words.
  expect_match(page$stays, page$sR$stay_cancelled_notice, fixed = TRUE)
  expect_match(page$stays, page$sR$stay_without_date, fixed = TRUE)
  # The field for the admission date says in words what the record holds
  # not, and nowhere in the section does a bare NA stand.
  expect_match(page$stays, page$sR$field$enrolled_at, fixed = TRUE)
  expect_match(page$stays, page$sR$not_recorded, fixed = TRUE)
  expect_no_match(page$stays, "\\bNA\\b")
  # The audit trail rows of this stay find the reader to its section: the
  # Stay cell holds the words the section's heading holds for it. The other
  # cells of those rows are no concern of this test.
  audit_lines <- strsplit(page$audit, "\n", fixed = TRUE)[[1]]
  audit_lines <- audit_lines[grepl("|", audit_lines, fixed = TRUE)]
  cells <- lapply(audit_lines, function(line) {
    strsplit(line, "|", fixed = TRUE)[[1]]
  })
  stay_cells <- vapply(cells, function(cs) trimws(cs[[3]]), character(1))
  expect_gte(sum(stay_cells == page$sR$stay_without_date), 1L)
})
