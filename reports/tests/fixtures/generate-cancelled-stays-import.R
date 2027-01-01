# Captures the Patient Data Report's cancelled-stay dataset into this
# directory:
#
#   pdr-cancelled-stays.json   the record below imported with the Patient Data
#                              Report's own dataset options, read from its
#                              `_setup.qmd` assignment.
#
# The record: one patient with five stays — a completed birth stay with
# admission, an infection and a surveillance-end form; a completed later
# stay; a cancelled stay of the same later date, so the copy must keep the
# two apart and never let them change places, with an open admission form, an
# open infection form and a surveillance-end form all standing on it; a
# cancelled stay whose admission form stays open; and a cancelled stay without
# any form — and a second patient held by a cancelled stay alone whose open
# admission form was never completed. Each cancelled enrolment carries the
# cancellation comment a real DHIS2 records as an internal note. The two
# completed stays' surveillance-end forms record antibiotic substances:
# the first form's two slots hold one substance with a day count different
# from the form's total and one stored without days; the second form's total
# of antibiotic days is blank and one substance stands on its first slot.
# The copy must therefore name a substance with its own stored days beside
# it, name a stored substance whose day count is absent, and name the
# substances of a form whose total is blank — every substance under the stay
# of the form that holds it. The
# enrolment and event builders replicate neoipcr's own cancelled-stay import
# tests, and the served organisation-unit response carries the full
# department, hospital and country chain the reports' options ask for — the
# raw country id on the hospital block is what the import's hierarchy relay
# joins on. Because the report asks for cancelled enrolments and incomplete
# events, the open forms on the cancelled stays come back with their status
# `ACTIVE`.
#
# The import is the real `neoipcr::import_dhis2()`, driven over httr2's
# mocked responses with neoipcr's own test fixtures standing for DHIS2; no
# response here is one an instance returned, and the dataset is what the
# import returns, never a hand-built shape: the reports read exactly what an
# import hands them. To regenerate: check out neoipcr at the commit
# `neoipcr-commit` names, install it, and run from its root:
#
#   cd <neoipcr checkout>
#   Rscript <Surveillance-Toolkit>/reports/tests/fixtures/generate-cancelled-stays-import.R
#
# The commit check below is the same one `generate-datasets.R` runs, so the
# regeneration and the reports' R test suite build against one tree. The
# helper `helper-dhis2-mock.R` is neoipcr's testthat helper, sourced from the
# checkout's `tests/testthat` directory; the fixture paths it reads resolve
# against the working directory, so this runs from the checkout's root, and
# the engine itself comes from the library the caller installed at that
# commit.
#
# Written files end with one line feed, as every text file of this repository
# does; `unserializeJSON` ignores the trailing line feed.

out_dir <- dirname(normalizePath(
  sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[[1]])))
source(file.path(out_dir, "..", "tools", "fixture-commit-check.R"))
pin <- require_fixture_commit(
  getwd(), pointer_file = file.path(out_dir, "neoipcr-commit"), fix_dir = out_dir)
cat("neoipcr at", pin, "; installed version",
    as.character(packageVersion("neoipcr")), "\n")

suppressMessages(library(neoipcr))
source(file.path("tests", "testthat", "helper-dhis2-mock.R"))

# Replicated from the cancelled-stay tests of neoipcr's test-import-dhis2.R
# at this commit: the data-element and stage ids come from the same metadata
# fixtures the mock serves, and the builders shape the enrolments and events
# those tests shape.

end_form_patient_days <- "Xn8q3giOGcB"
end_form_day_counts <- c(
  cvc_days = "Z3GQcwMosHH", pvc_days = "ZrBvuqbXY0I", inv_days = "mRAdPplmm5a",
  niv_days = "nHIk8qJetwF", ab_days = "huoQuMzJwgw", human_milk_days = "vlFLj6rwVgf",
  probiotic_days = "U4ys5n9dSRR", kangaroo_care_days = "gCZe3wijCy4")
# `ab` holds the substance slots: each entry names the substance data element
# and the option code stored on it, and — where the form stores a day count —
# the days data element and its value. A slot without a days element is a
# substance stored without days, which the copy still names.
end_form_values <- function(days = 10L, ab_days = 0L, blank = character(),
                            ab = list()) {
  counts <- end_form_day_counts[setdiff(names(end_form_day_counts), blank)]
  c(if (!is.null(days))
      list(list(dataElement = end_form_patient_days, value = as.character(days))),
    lapply(names(counts), \(nm) list(
      dataElement = unname(counts[[nm]]),
      value = if (identical(nm, "ab_days")) as.character(ab_days) else "0")),
    unlist(lapply(ab, function(slot) {
      vals <- list(list(dataElement = slot$de, value = slot$code))
      if (!is.null(slot$days_de))
        vals <- c(vals, list(list(dataElement = slot$days_de,
                                  value = as.character(slot$days))))
      vals
    }), recursive = FALSE))
}
pass_stages <- list(
  adm = "YGowWPumDia", pro = "BHWwaviIFvy", bsi = "wDQxhhyAkEU",
  ssi = "cZhr3Wm2fc8", end = "DDLi3OGC5Yh",
  nec = "Cp8UiWONR1B", hap = "gS3zQzPpsgV")
pass_des <- list(
  adm_dol = "rvq4L9wWbwW", adm_type = "AgBqfnnsUzd",
  bsi_org1 = "aeua6ZD9pb7", bsi_no_pos_culture = "i4yQcpPDttA",
  bsi_ab_treatment = "NjFq3pakY2I", bsi_finding_temperature = "kjLgZFbq5fZ",
  bsi_finding_wbc = "si9TqVvY3ZS", end_days = end_form_patient_days)

pass_enrolment <- function(id, te, at, status = "COMPLETED", note = NULL) {
  # A cancelled enrolment carries its cancellation comment as an internal
  # note, as a real DHIS2 cancellation records it. The served bodies arrive
  # through `jsonlite::toJSON(auto_unbox = TRUE)`, so the note list stands
  # wrapped in `I()` to stay an array of one.
  notes <- if (is.null(note)) I(list()) else I(list(list(
    note = paste0("ENOTE_", id),
    value = note,
    storedBy = "neoipc_user",
    storedAt = paste0(at, "T12:05:00.000"),
    createdBy = "meUser0001")))
  list(enrollment = id, trackedEntity = te,
       enrolledAt = paste0(at, "T12:00:00.000"),
       followUp = FALSE, orgUnit = "OU_DEPT_1", status = status,
       notes = notes)
}
pass_event <- function(id, stage, enrolment, te, at, dv = list(),
                       status = "COMPLETED")
  list(event = id, programStage = stage, enrollment = enrolment,
       trackedEntity = te, occurredAt = paste0(at, "T12:00:00.000"),
       createdAt = paste0(at, "T12:00:00.000"),
       followup = FALSE, orgUnit = "OU_DEPT_1", status = status,
       notes = I(list()),
       dataValues = dv)
pass_admission <- function(id, enrolment, te, at, dol, type = NULL,
                           status = "COMPLETED") {
  dv <- list(list(dataElement = pass_des$adm_dol, value = as.character(dol)))
  if (!is.null(type))
    dv <- c(dv, list(list(dataElement = pass_des$adm_type,
                          value = as.character(type))))
  pass_event(id, pass_stages$adm, enrolment, te, at, dv, status = status)
}
pass_bsi <- function(id, enrolment, te, at, agent = TRUE,
                     status = "COMPLETED") {
  dv <- if (agent)
    list(list(dataElement = pass_des$bsi_org1, value = "42"))
  else
    list(
      list(dataElement = pass_des$bsi_no_pos_culture, value = "true"),
      list(dataElement = pass_des$bsi_ab_treatment, value = "true"),
      list(dataElement = pass_des$bsi_finding_temperature, value = "true"),
      list(dataElement = pass_des$bsi_finding_wbc, value = "true"))
  pass_event(id, pass_stages$bsi, enrolment, te, at, dv, status)
}
pass_end <- function(id, enrolment, te, at, days = 10L, ab_days = 0L,
                     blank = character(), ab = list())
  pass_event(id, pass_stages$end, enrolment, te, at,
             end_form_values(days, ab_days, blank, ab))

# The metadata the mock serves, built once: the substance slot ids below are
# read off this very body, so the served events name exactly the data
# elements the served metadata declares.
metadata_body <- build_metadata_response(
  "2.40.12.0", surveillance_end = TRUE, patient_eligibility = TRUE,
  reconciliation = TRUE, nec_hap = TRUE)
md <- jsonlite::fromJSON(as.character(metadata_body), simplifyVector = FALSE)

# The surveillance-end form's substance slots, by their code: the engine's
# substance reader pairs `NEOIPC_SURVEILLANCE_END_AB_SUBST_NN` with its
# `_DAYS` companion, and these slots stand for what the form's two first
# substance lines hold.
end_stage <- Filter(function(stage) any(vapply(
  stage$programStageDataElements, function(pde)
    identical(pde$dataElement$code, "NEOIPC_SURVEILLANCE_END_AB_SUBST_01"),
  logical(1))), md$programs[[1]]$programStages)[[1]]
slot_ids <- lapply(end_stage$programStageDataElements, function(pde)
  list(code = pde$dataElement$code, de = pde$dataElement$id))
slot_by_code <- stats::setNames(
  lapply(slot_ids, function(x) x$de), vapply(slot_ids, function(x) x$code,
                                             character(1)))
stopifnot(all(c("NEOIPC_SURVEILLANCE_END_AB_SUBST_01",
                "NEOIPC_SURVEILLANCE_END_AB_SUBST_01_DAYS",
                "NEOIPC_SURVEILLANCE_END_AB_SUBST_02") %in%
                names(slot_by_code)))
# Three of the served antimicrobial substances, by option code, sorted so the
# same three stand on the same slots on every regeneration; their names reach
# the copy through the import's own option table.
substance_codes <- sort(vapply(
  Filter(function(o) identical(o$optionSet$code,
                               "NEOIPC_ANTIMICROBIAL_SUBSTANCES"),
         md$options),
  function(o) o$code, character(1)))
stopifnot(length(substance_codes) >= 3L)
# Each entry pairs a form slot ("01", "02") with the option code to store on
# it and the day count to store beside it; a NULL day count stores the
# substance on the slot alone.
ab_on_slots <- function(slots, codes, days)
  Map(function(slot, code, day)
        list(de = slot_by_code[[paste0(
               "NEOIPC_SURVEILLANCE_END_AB_SUBST_", slot)]],
             code = code,
             days_de = if (is.null(day)) NULL else slot_by_code[[paste0(
               "NEOIPC_SURVEILLANCE_END_AB_SUBST_", slot, "_DAYS")]],
             days = day),
      as.list(slots), as.list(codes), days)

pass_fixtures <- function(enrolments, events) {
  completed <- vapply(
    Filter(function(e) identical(e$status, "COMPLETED"), enrolments),
    function(e) e$enrollment, character(1))
  patients_fixture <- jsonlite::fromJSON(
    read_fixture_text("tracker-trackedEntities-eligibility.json"),
    simplifyVector = FALSE)
  served_tes <- vapply(enrolments, function(e) e$trackedEntity, character(1))
  completed_tes <- vapply(
    Filter(function(e) identical(e$status, "COMPLETED"), enrolments),
    function(e) e$trackedEntity, character(1))
  served_patients <- function(req) {
    query <- httr2::url_parse(req$url)$query
    rows <- Filter(
      function(te) te$trackedEntity %in% served_tes,
      patients_fixture$trackedEntities)
    if (identical(query$programStatus, "COMPLETED"))
      rows <- Filter(function(te) te$trackedEntity %in% completed_tes, rows)
    body <- patients_fixture
    body$trackedEntities <- I(rows)
    jsonlite::toJSON(body, auto_unbox = TRUE, null = "null")
  }
  served_enrolments <- function(req) {
    query <- httr2::url_parse(req$url)$query
    rows <- enrolments
    if (identical(query$programStatus, "COMPLETED"))
      rows <- Filter(function(e) identical(e$status, "COMPLETED"), rows)
    jsonlite::toJSON(list(enrollments = rows), auto_unbox = TRUE, null = "null")
  }
  served_events <- function(req) {
    query <- httr2::url_parse(req$url)$query
    rows <- events
    if (identical(query$status, "COMPLETED"))
      rows <- Filter(function(e) identical(e$status, "COMPLETED"), rows)
    if (identical(query$programStatus, "COMPLETED"))
      rows <- Filter(function(e) e$enrollment %in% completed, rows)
    requested <- query_values(httr2::url_build(httr2::url_parse(req$url)),
                              "enrollments")
    if (length(requested) > 0L)
      rows <- Filter(
        function(e) e$enrollment %in% as.character(requested), rows)
    jsonlite::toJSON(list(events = rows), auto_unbox = TRUE, null = "null")
  }
  list(
    me                = read_fixture_text("me-nested.json"),
    metadata          = metadata_body,
    # The engine's own org-unit fixture carries id and path only, because
    # the engine tests that use it never read the hospital or country tier.
    # The report reads those tiers, so this serves the shape the import's
    # own request asks a real instance for: the department's `parent` is the
    # hospital, and the hospital block carries its own `parent.id`, the
    # country id of the COUNTRY group in the metadata fixtures.
    organisationUnits = paste0(
      '{"organisationUnits":[{"id":"OU_DEPT_1","code":"DEP_1",',
      '"path":"/haxLFU9equr/SYN_HOSP_1/OU_DEPT_1",',
      '"displayName":"Test Department","displayShortName":"Test Dept",',
      '"displayDescription":"The capture unit\'s synthetic department",',
      '"openingDate":"2020-01-01T00:00:00.000",',
      '"parent":{"id":"SYN_HOSP_1","code":"SYN_HOSP",',
      '"displayName":"Synthetic General Hospital",',
      '"displayShortName":"Synthetic GH",',
      '"displayDescription":"The capture unit\'s synthetic hospital",',
      '"parent":{"id":"TS5pOUJsdoa"}',
      '}}]}'),
    trackedEntities   = served_patients,
    enrollments       = served_enrolments,
    events            = served_events)
}

# query_values as neoipcr's own test helper defines it: every value of a
# repeated query parameter, read off the raw query string — httr2's parsed
# query keeps only the first of two parameters of one name, which would
# serve the mock's event bodies for the first enrolment of each request.
query_values <- function(url, name) {
  qs <- sub("^[^?]*\\?", "", url)
  parts <- strsplit(qs, "&", fixed = TRUE)[[1]]
  hit <- startsWith(parts, paste0(name, "="))
  vapply(parts[hit],
         function(p) utils::URLdecode(sub(paste0("^", name, "="), "", p)),
         character(1), USE.NAMES = FALSE)
}

# The report's own dataset options, read from the single top-level
# `dataset_options` assignment of its `_setup.qmd`: what the test renders
# with the same options the report imports with, read once so neither can
# drift from the other. `bindings` stands in the few globals that assignment
# reads.
report_dataset_options <- function(qmd, bindings) {
  purled <- knitr::purl(qmd, quiet = TRUE, output = tempfile(fileext = ".R"))
  exprs <- Filter(function(x) is.call(x) &&
                    identical(as.character(x[[1]]), "<-") &&
                    identical(as.character(x[[2]]), "dataset_options"),
                  as.list(parse(purled)))
  if (length(exprs) != 1L)
    rlang::abort(paste0(qmd, " must assign dataset_options exactly once."))
  old <- ls(globalenv(), all.names = TRUE)
  for (nm in names(bindings)) assign(nm, bindings[[nm]], envir = globalenv())
  on.exit({
    added <- setdiff(ls(globalenv(), all.names = TRUE), old)
    if (length(added)) rm(list = added, envir = globalenv())
  })
  eval(exprs[[1L]], envir = globalenv())
  get("dataset_options", envir = globalenv())
}

# The record, laid out as the report tests read it: a patient with their
# birth stay completed with an infection and an end form, a cancelled stay
# with an open form and a cancelled stay without any form, a later completed
# stay and a cancelled stay of the very same date — its own open admission
# form, an open infection form and an end form — and a patient held by a
# cancelled stay alone.
enrolments <- list(
  pass_enrolment("ENR_1", "TE_1", "2024-01-01"),
  pass_enrolment("ENR_0", "TE_1", "2023-12-15", status = "CANCELLED",
                 note = "Cancelled: patient discharged before the stay started."),
  pass_enrolment("ENR_3", "TE_1", "2023-12-20", status = "CANCELLED",
                 note = "Cancelled: enrolment opened in error."),
  pass_enrolment("ENR_4", "TE_1", "2024-03-01"),
  pass_enrolment("ENR_5", "TE_1", "2024-03-01", status = "CANCELLED",
                 note = "Cancelled: department entered the stay twice."),
  pass_enrolment("ENR_2", "TE_2", "2024-02-01", status = "CANCELLED",
                 note = "Cancelled: admission recorded in error."))
events <- list(
  pass_admission("EVT_A1", "ENR_1", "TE_1", "2024-01-01", 1, type = 2),
  pass_bsi("EVT_B1", "ENR_1", "TE_1", "2024-01-05"),
  pass_end("EVT_E1", "ENR_1", "TE_1", "2024-01-10", days = 10, ab_days = 3,
            ab = ab_on_slots(c("01", "02"), substance_codes[c(1, 2)],
                             list(2L, NULL))),
  pass_admission("EVT_A0", "ENR_0", "TE_1", "2023-12-15", 1,
                 status = "ACTIVE"),
  pass_admission("EVT_A4", "ENR_4", "TE_1", "2024-03-01", 61, type = 3),
  pass_end("EVT_E4", "ENR_4", "TE_1", "2024-03-06", days = 6,
           blank = "ab_days",
           ab = ab_on_slots("01", substance_codes[3], list(3L))),
  pass_admission("EVT_A5", "ENR_5", "TE_1", "2024-03-01", 59, type = 1,
                 status = "ACTIVE"),
  pass_bsi("EVT_B5", "ENR_5", "TE_1", "2024-03-04",
           status = "ACTIVE"),
  pass_end("EVT_E5", "ENR_5", "TE_1", "2024-03-05", days = 2),
  pass_admission("EVT_A2", "ENR_2", "TE_2", "2024-02-01", 1,
                 status = "ACTIVE"))

mock <- new_dhis2_mock(pass_fixtures(enrolments, events))
httr2::local_mocked_responses(mock$mock)

conn <- neoipcr::dhis2_connection_options(
  session_id = "test", hostname = "dhis2.example.org")

# The toolkit tree this script stands in: reports/tests/fixtures three levels
# below reports.
reports_dir <- normalizePath(file.path(out_dir, "..", ".."), winslash = "/")
pdr_opts <- report_dataset_options(
  file.path(reports_dir, "Patient-Data-Report", "_setup.qmd"),
  list(department_code = "DEP_1", locale = "C"))

ds_pdr <- neoipcr::import_dhis2(connection_options = conn,
                                dataset_options = pdr_opts)

write_dataset <- function(dataset, name) {
  # The synthetic data carries no non-ASCII string, so serializeJSON's text
  # is printable ASCII and charToRaw yields those bytes unchanged; writeBin
  # adds the one line feed and nothing else, so the file is ASCII, LF, no
  # byte-order mark.
  json <- jsonlite::serializeJSON(dataset)
  writeBin(charToRaw(paste0(json, "\n")), file.path(out_dir, name))
  cat(name, "written:", nchar(json), "characters\n")
}
write_dataset(ds_pdr, "pdr-cancelled-stays.json")

cat("PDR enrolments:", nrow(ds_pdr$enrollments), "statuses:",
    paste(as.character(ds_pdr$enrollments$status), collapse = ", "), "\n")
