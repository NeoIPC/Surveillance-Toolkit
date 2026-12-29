# Captures the Patient Data Report's cancelled-stay dataset into this
# directory:
#
#   pdr-cancelled-stays.json   the record below imported with the Patient Data
#                              Report's own dataset options, read from its
#                              `_setup.qmd` assignment.
#
# The record: one patient with five stays — stay 1, a completed birth stay
# with admission, two infection forms (one holding an infectious agent alone
# and one holding no value at all), a completed surgical operation, and a
# surveillance-end form; stay 2, a completed later stay; stay 3, a cancelled
# stay of that same later date, so the copy must keep the two apart and never
# let them change places, with an open admission form, an open infection
# form, a completed operation and a surveillance-end form all standing on it;
# stay 4, a cancelled stay whose admission form stays open but whose
# surveillance-end form was completed, a sepsis form whose infectious agent
# is a word typed at the form with no code beside it, and a surgical-site
# infection form whose secondary-bloodstream-infection element holds an
# agent code no list entry carries any more, so the copy prints that code;
# and stay 5, a cancelled stay without any form — and a second patient, held
# by a cancelled stay alone whose open admission form was never completed.
# The two stays of the shared later date
# each carry a surgical-site infection form too, one with a named infectious
# agent and one without, so an infection of every kind reaches the copy under
# the stay it belongs to, and an agent stands only in its own form's block.
# Each cancelled enrolment carries the cancellation comment a real DHIS2
# records as an internal note. Notes stand on forms as well as on stays: on
# stay 1's admission form and on its agent-holding infection form, and on
# stay 4's surveillance-end form, this one on a form that records no
# antibiotic substance at all — and such a form's note reaches the copy just
# the same. A note's author comes back as DHIS2 serves it, the whole tracker
# User object beside the plain `storedBy`, and storing a note updates the
# form's last-update moment; neither author reaches a copy, since the report
# names none and the export drops both columns. Every enrolment records the
# moment its record was created (`createdAt`); for the two stays sharing the
# later admission date these moments fall in the order opposite to the stay
# keys' own, so a copy that numbers shared dates in creation order must name
# the pair by the creation moments and never by the keys. Stay 1's
# agent-holding infection form and the empty one stand on a completed stay,
# and the open infection form and one operation on a cancelled stay, so every
# infection and every operation reaches the copy under the stay it belongs
# to. The birth stay carries, beside these, one necrotizing enterocolitis
# form and one pneumonia form that stand open and hold nothing but a note,
# one sepsis form whose infectious agent is a name typed at the form
# because no list entry answers it, one surgical-site infection form holding
# a stored infectious agent while its own questions stay unanswered, another
# that holds nothing but a note, a further surveillance-end form holding
# nothing but one antibiotic substance with its days, and a note on the
# operation of 3 January: none of these is complete, and every one of them
# is what the report's own import hands over, so each must reach the copy
# under its own
# stay with what it holds. The birth stay's own note is a pair, and the two
# are served in the order opposite to their storage moments — the copy has
# to read them by those moments, never by the order they came in; one of
# the pair is Markdown markup, tags, a backslash, a struck-through stretch,
# and a line break, and it must reach the copy standing for itself, printed
# as typed with its line intact. A third patient holds a completed stay with
# one admission form and no note anywhere, so a record without notes and a
# patient without any form of a stage can be told apart from the rest.
# Three surveillance-end forms record antibiotic substances: form 1, on
# stay 1, holds on its two slots one substance with a day count different
# from the form's total and one stored without days; form 2, on stay 2, has a
# blank total of antibiotic days, one substance on its first slot, and on its
# second a day count with no substance stored on it; form 3, on stay 3,
# totals zero days and stores on its first slot a substance code no served
# option names any more, the code an option carried before it was retired,
# kept by a form entered back when that option stood — the copy must print
# what the form holds even where no name answers the code. The copy must
# therefore name a substance with its own stored days beside it, name a
# stored substance whose day count is absent, name the substances of a form
# whose total is blank — every substance under the stay of the form that
# holds it — name the day count of a slot whose substance is absent, and show
# that a form stored zero antibiotic days. The enrolment and event builders
# replicate neoipcr's own cancelled-stay import tests, and the served
# organisation-unit response carries the full department, hospital and
# country chain the reports' options ask for — the raw country id on the
# hospital block is what the import's hierarchy relay joins on. Because the
# report asks for cancelled enrolments and incomplete events, the open forms
# on the cancelled stays come back with their status `ACTIVE`.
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
# regeneration and the CI reports-test step build against one tree. The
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
      vals <- if (!is.null(slot$code))
        list(list(dataElement = slot$de, value = slot$code))
      else
        list()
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
  pro_emergency = "DTZ9HfILgnX", pro_implant = "OVCzlltgwNt",
  pro_revision = "vVHhhpB31DW", pro_primary_closure = "BsacMxp5fja",
  pro_wound_class = "Yu7iGKrtyeL", pro_main_code = pro_main_code_de_id,
  bsi_org1 = "aeua6ZD9pb7", bsi_no_pos_culture = "i4yQcpPDttA",
  bsi_ab_treatment = "NjFq3pakY2I", bsi_finding_temperature = "kjLgZFbq5fZ",
  bsi_finding_wbc = "si9TqVvY3ZS", end_days = end_form_patient_days,
  ssi_type = "bRwNwkGZDnx", ssi_org1 = "Au49L8nPTTv")

# A note's author as DHIS2 serves it: the request asks for the notes without
# narrowing them, so `createdBy` comes back as the whole tracker User object,
# which the import matches on its `uid` — while `storedBy` is the plain
# username. Neither author reaches a copy: the report names no author, and
# the export drops both columns.
pass_note_author <- function()
  list(uid = "meUser0001", username = "neoipc_user",
       firstName = "Test", surname = "Author")

pass_enrolment <- function(id, te, at, created_at, status = "COMPLETED",
                           notes = NULL) {
  # A cancelled enrolment carries its cancellation comment as an internal
  # note, as a real DHIS2 cancellation records it. Each entry of `notes`
  # gives the text and the moment it was stored; the birth stay's pair is
  # served in the array order opposite to those moments, so a copy that
  # reads the pair by the order it came in instead of by storage stands
  # out. The served bodies arrive through `jsonlite::toJSON(auto_unbox =
  # TRUE)`, so the note list stands wrapped in `I()` to stay an array.
  note_rows <- if (is.null(notes)) I(list()) else I(Map(
    function(entry, n) list(
      note = paste0("ENOTE_", id, "_", n),
      value = entry$value,
      storedBy = "neoipc_user",
      storedAt = entry$stored_at,
      createdBy = pass_note_author()),
    notes, seq_along(notes)))
  list(enrollment = id, trackedEntity = te,
       enrolledAt = paste0(at, "T12:00:00.000"),
       createdAt = created_at,
       followUp = FALSE, orgUnit = "OU_DEPT_1", status = status,
       notes = note_rows)
}
# A note on a form, as a real DHIS2 records one: same shape as the
# enrolment's, served on the event body.
pass_event_note <- function(id, value, at)
  list(note = paste0("VNOTE_", id), value = value,
       storedBy = "neoipc_user", storedAt = paste0(at, "T18:20:00.000"),
       createdBy = pass_note_author())
pass_event <- function(id, stage, enrolment, te, at, dv = list(),
                       status = "COMPLETED", notes = NULL,
                       updated_at = NULL)
  list(event = id, programStage = stage, enrollment = enrolment,
       trackedEntity = te, occurredAt = paste0(at, "T12:00:00.000"),
       createdAt = paste0(at, "T12:00:00.000"),
       # A served body always carries the last update; storing a note updates
       # the form, so `updated_at` names that date for a form that has one.
       updatedAt = if (is.null(updated_at)) paste0(at, "T12:00:00.000")
                   else paste0(updated_at, "T18:20:00.000"),
       followup = FALSE, orgUnit = "OU_DEPT_1", status = status,
       notes = if (is.null(notes)) I(list()) else I(list(notes)),
       dataValues = dv)
pass_admission <- function(id, enrolment, te, at, dol, type = NULL,
                           status = "COMPLETED", notes = NULL,
                           updated_at = NULL) {
  dv <- list(list(dataElement = pass_des$adm_dol, value = as.character(dol)))
  if (!is.null(type))
    dv <- c(dv, list(list(dataElement = pass_des$adm_type,
                          value = as.character(type))))
  pass_event(id, pass_stages$adm, enrolment, te, at, dv, status = status,
             notes = notes, updated_at = updated_at)
}
pass_bsi <- function(id, enrolment, te, at, agent = TRUE,
                     status = "COMPLETED", dv = NULL, notes = NULL,
                     updated_at = NULL) {
  if (is.null(dv))
    dv <- if (agent)
      list(list(dataElement = pass_des$bsi_org1, value = "42"))
    else
      list(
        list(dataElement = pass_des$bsi_no_pos_culture, value = "true"),
        list(dataElement = pass_des$bsi_ab_treatment, value = "true"),
        list(dataElement = pass_des$bsi_finding_temperature, value = "true"),
        list(dataElement = pass_des$bsi_finding_wbc, value = "true"))
  pass_event(id, pass_stages$bsi, enrolment, te, at, dv, status, notes,
    updated_at = updated_at)
}
# A surgical-site infection form. The infection type alone makes the form, as
# on any table-driven infection stage: the form answers the stage's one
# classification, and the agent stands beside it where the culture named one.
# The values are those of the engine's own reconciliation fixture.
pass_ssi <- function(id, enrolment, te, at, agent = FALSE, type = TRUE,
                     sec_agent = NULL,
                     status = "COMPLETED", notes = NULL, updated_at = NULL) {
  dv <- if (type) list(list(dataElement = pass_des$ssi_type, value = "1"))
       else list()
  if (agent)
    dv <- c(dv, list(list(dataElement = pass_des$ssi_org1, value = "42")))
  if (!is.null(sec_agent))
    dv <- c(dv, list(list(dataElement = ssi_sec_de, value = sec_agent)))
  pass_event(id, pass_stages$ssi, enrolment, te, at, dv, status = status,
             notes = notes, updated_at = updated_at)
}
# A necrotizing enterocolitis or pneumonia form that stands open and holds
# nothing but a note: the stage's own table takes no row for such a form, so
# only a section that follows the events reaches it. The served metadata
# holds no infectious-agent data element at these two stages, so a form of
# either with an infectious agent alone is not to be had here.
pass_note_only <- function(id, stage, enrolment, te, at, value, note_at)
  pass_event(id, stage, enrolment, te, at, dv = list(), status = "ACTIVE",
             notes = pass_event_note(id, value, note_at),
             updated_at = note_at)
# An operation's form, as neoipcr's own `pass_procedure` shapes it at this
# commit: emergency, implant and revision answered, a primary closure of a
# class-1 wound, and the ICHI code of the procedure worked.
pass_procedure <- function(id, enrolment, te, at, code, status = "COMPLETED",
                           notes = NULL, updated_at = NULL) {
  dv <- list(
    list(dataElement = pass_des$pro_emergency, value = "false"),
    list(dataElement = pass_des$pro_implant, value = "false"),
    list(dataElement = pass_des$pro_revision, value = "false"),
    list(dataElement = pass_des$pro_primary_closure, value = "true"),
    list(dataElement = pass_des$pro_wound_class, value = "1"),
    list(dataElement = pass_des$pro_main_code, value = code))
  pass_event(id, pass_stages$pro, enrolment, te, at, dv, status,
             notes = notes, updated_at = updated_at)
}
pass_end <- function(id, enrolment, te, at, days = 10L, ab_days = 0L,
                     blank = character(), ab = list(), notes = NULL,
                     updated_at = NULL)
  pass_event(id, pass_stages$end, enrolment, te, at,
             end_form_values(days, ab_days, blank, ab), notes = notes,
             updated_at = updated_at)

# The metadata the mock serves, built once: the substance slot ids below are
# read off this very body, so the served events name exactly the data
# elements the served metadata declares.
metadata_body <- build_metadata_response(
  "2.40.12.0", surveillance_end = TRUE, patient_eligibility = TRUE,
  reconciliation = TRUE, nec_hap = TRUE, procedure_codes = TRUE)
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
# The free-text companion of the sepsis stage's first infectious-agent
# element: a name typed there where no stored option answers the agent is
# what the import files under `unknownPathogenNames`, keyed by the agent
# finding it stands on. Read off the served metadata, so the typed name
# stands on the very element the import's name reader pairs with the agent
# element.
bsi_name_de <- {
  hits <- unlist(lapply(md$programs[[1]]$programStages, function(stage)
    Filter(function(pde)
      identical(pde$dataElement$code, "NEOIPC_BSI_PATHOGEN_1_NAME"),
      stage$programStageDataElements)), recursive = FALSE)
  stopifnot(length(hits) == 1L)
  hits[[1]]$dataElement$id
}
# The secondary-bloodstream-infection agent element of the surgical-site
# infection stage: the code stored there names the agent of a secondary
# infection, and the import marks the finding as one. Read off the served
# metadata, as the sepsis stage's free-text companion above.
ssi_sec_de <- {
  hits <- unlist(lapply(md$programs[[1]]$programStages, function(stage)
    Filter(function(pde)
      identical(pde$dataElement$code, "NEOIPC_SSI_SEC_BSI_PATHOGEN_1"),
      stage$programStageDataElements)), recursive = FALSE)
  stopifnot(length(hits) == 1L)
  hits[[1]]$dataElement$id
}
# Three of the served antimicrobial substances, by option code, sorted so the
# same three stand on the same slots on every regeneration; their names reach
# the copy through the import's own option table.
substance_codes <- sort(vapply(
  Filter(function(o) identical(o$optionSet$code,
                               "NEOIPC_ANTIMICROBIAL_SUBSTANCES"),
         md$options),
  function(o) o$code, character(1)))
stopifnot(length(substance_codes) >= 3L)
# The option this record stores that no longer stands in the served set: the
# code an option carried before it was retired, kept by a form entered back
# when the option existed.
stopifnot(!("99" %in% substance_codes))
# Likewise for the infectious-agent list: the code the surgical-site
# infection form below stores on its secondary-bloodstream-infection element
# stands for the agent of an option retired since, and no list entry carries
# it — the copy has to name the code it holds.
stopifnot(!("999999" %in% as.character(neoipcr::get_infectious_agents()$id)))
# Each entry pairs a form slot ("01", "02") with the option code to store on
# it and the day count to store beside it; a NULL day count stores the
# substance on the slot alone, and a NULL code the day count alone.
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
  # The eligibility fixture standing for DHIS2's patients holds TE_1 and
  # TE_2 only; the third patient is served in the same shape, built here as
  # the enrolments and events are. The attribute identifiers are the served
  # program metadata's own for these questions — the patient identifier
  # carries code NEOIPC_PATIENT_ID —, not codes of their own.
  extra_patients <- list(
    list(trackedEntity = "TE_3", orgUnit = "OU_DEPT_1", inactive = FALSE,
         potentialDuplicate = FALSE,
         attributes = list(
           list(attribute = "yQwpowV0o08", value = "PAT_3"),
           list(attribute = "ZbL9VmLRB6D", value = "1500"),
           list(attribute = "qLGOhTzMVyY", value = "32+1"),
           list(attribute = "Qyu9KOWyazL", value = "205"))))
  served_patients <- function(req) {
    query <- httr2::url_parse(req$url)$query
    rows <- Filter(
      function(te) te$trackedEntity %in% served_tes,
      patients_fixture$trackedEntities)
    rows <- c(Filter(function(te) te$trackedEntity %in% served_tes,
                     extra_patients), rows)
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
# birth stay completed with two infection forms (one holding an infectious
# agent alone, its own note on the form, and one holding no value at all),
# an open necrotizing enterocolitis form and an open pneumonia form each
# holding nothing but a note, a sepsis form whose infectious agent is a
# name typed at the form, an operation with its own note, a surgical-site
# infection form holding an infectious agent alone and another standing
# open with nothing but a note, an end form, and a further end form
# holding nothing but one antibiotic substance with its days; a cancelled
# stay with an open form and a cancelled stay without any form; a later
# completed
# stay and a cancelled stay of the very same date — its own open admission
# form, an open infection form, an operation and an end form; a patient
# held by a cancelled stay alone; and a third patient held by one
# completed stay with a single admission form and no note anywhere. The
# birth stay carries two notes of its own beside its admission, served in
# the array order opposite to their storage moments. The later two stays
# share their admission date, and
# the completed one was recorded first: its creation moment is thirty minutes
# earlier than the cancelled one's, while the keys the import assigns stand
# the other way round — so the copy's numbering of the shared date must
# follow the creation moments, not the keys.
enrolments <- list(
  pass_enrolment("ENR_1", "TE_1", "2024-01-01", "2024-01-01T13:30:00.000",
                 notes = list(
                   list(value = "Wound <clean> \\ dry; drain ~~out~~\n#1 dressing held",
                        stored_at = "2024-01-01T12:05:00.000"),
                   list(value = "Discharge postponed one day.",
                        stored_at = "2024-01-01T11:50:00.000"))),
  pass_enrolment("ENR_0", "TE_1", "2023-12-15", "2023-12-15T12:20:00.000",
                 status = "CANCELLED",
                 notes = list(list(
                   value = "Cancelled: patient discharged before the stay started.",
                   stored_at = "2023-12-15T12:05:00.000"))),
  pass_enrolment("ENR_3", "TE_1", "2023-12-20", "2023-12-20T12:15:00.000",
                 status = "CANCELLED",
                 notes = list(list(
                   value = "Cancelled: enrolment opened in error.",
                   stored_at = "2023-12-20T12:05:00.000"))),
  pass_enrolment("ENR_4", "TE_1", "2024-03-01", "2024-03-01T14:30:00.000",
                 status = "CANCELLED",
                 notes = list(list(
                   value = "Cancelled: department entered the stay twice.",
                   stored_at = "2024-03-01T12:05:00.000"))),
  pass_enrolment("ENR_5", "TE_1", "2024-03-01", "2024-03-01T14:00:00.000"),
  pass_enrolment("ENR_2", "TE_2", "2024-02-01", "2024-02-01T12:10:00.000",
                 status = "CANCELLED",
                 notes = list(list(
                   value = "Cancelled: admission recorded in error.",
                   stored_at = "2024-02-01T12:05:00.000"))),
  pass_enrolment("ENR_6", "TE_3", "2024-01-20", "2024-01-20T12:00:00.000"))
events <- list(
  pass_admission("EVT_A1", "ENR_1", "TE_1", "2024-01-01", 1, type = 2,
                 notes = pass_event_note("EVT_A1",
                                         "Confirmed at the ward round.",
                                         "2024-01-01"),
                 updated_at = "2024-01-01"),
  pass_note_only("EVT_N1", pass_stages$nec, "ENR_1", "TE_1", "2024-01-02",
                 "Necrosis suspected at the ward round.", "2024-01-02"),
  pass_procedure("EVT_P1", "ENR_1", "TE_1", "2024-01-03", code = "KCF.JK.AA",
                 notes = pass_event_note("EVT_P1",
                                         "Closing reviewed after the operation.",
                                         "2024-01-03"),
                 updated_at = "2024-01-03"),
  pass_note_only("EVT_H1", pass_stages$hap, "ENR_1", "TE_1", "2024-01-04",
                 "Awaiting the chest radiograph.", "2024-01-04"),
  pass_bsi("EVT_B1", "ENR_1", "TE_1", "2024-01-05",
           notes = pass_event_note("EVT_B1",
                                   "Agent confirmed by the laboratory.",
                                   "2024-01-06"),
           updated_at = "2024-01-06"),
  pass_bsi("EVT_B2", "ENR_1", "TE_1", "2024-01-06", dv = list(
    list(dataElement = pass_des$bsi_org1, value = "0"),
    list(dataElement = bsi_name_de,
         value = "Staphylococcus <coagulase> \\ negative"))),
  pass_ssi("EVT_S6", "ENR_1", "TE_1", "2024-01-07", type = FALSE,
           agent = TRUE),
  pass_bsi("EVT_B3", "ENR_1", "TE_1", "2024-01-08", dv = list()),
  pass_ssi("EVT_S7", "ENR_1", "TE_1", "2024-01-09", type = FALSE,
           status = "ACTIVE",
           notes = pass_event_note("EVT_S7",
                                   "Wound reviewed at midnight.",
                                   "2024-01-09"),
           updated_at = "2024-01-09"),
  pass_end("EVT_E1", "ENR_1", "TE_1", "2024-01-10", days = 10, ab_days = 3,
            ab = ab_on_slots(c("01", "02"), substance_codes[c(1, 2)],
                             list(2L, NULL))),
  pass_end("EVT_E6", "ENR_1", "TE_1", "2024-01-11", days = NULL,
           blank = names(end_form_day_counts),
           ab = ab_on_slots("01", substance_codes[1], list(5L))),
  pass_admission("EVT_A0", "ENR_0", "TE_1", "2023-12-15", 1,
                 status = "ACTIVE"),
  pass_end("EVT_E0", "ENR_0", "TE_1", "2023-12-20", days = 1,
           blank = "ab_days",
            notes = pass_event_note("EVT_E0",
                                    "Entered at the final ward round.",
                                    "2023-12-20"),
           updated_at = "2023-12-20"),
  pass_admission("EVT_A5", "ENR_5", "TE_1", "2024-03-01", 61, type = 3),
  pass_end("EVT_E5", "ENR_5", "TE_1", "2024-03-06", days = 6,
           blank = "ab_days",
           ab = ab_on_slots(c("01", "02"), list(substance_codes[3], NULL),
                            list(3L, 7L))),
  pass_ssi("EVT_S5", "ENR_5", "TE_1", "2024-03-04", agent = TRUE),
  pass_admission("EVT_A4", "ENR_4", "TE_1", "2024-03-01", 59, type = 1,
                 status = "ACTIVE"),
  pass_bsi("EVT_B4", "ENR_4", "TE_1", "2024-03-04",
           status = "ACTIVE"),
  pass_procedure("EVT_P4", "ENR_4", "TE_1", "2024-03-02", code = "AAA.FA.AE"),
  pass_end("EVT_E4", "ENR_4", "TE_1", "2024-03-05", days = 2,
           ab = ab_on_slots("01", "99", list(NULL))),
  pass_ssi("EVT_S4", "ENR_4", "TE_1", "2024-03-03"),
  # A sepsis form whose infectious agent is the word typed at the form: no
  # stored option answered, so the form holds no code and the import leaves
  # the finding without one, with the typed name beside it.
  pass_bsi("EVT_B5", "ENR_4", "TE_1", "2024-03-07", dv = list(
    list(dataElement = bsi_name_de,
         value = "Enterococcus <draft> sp."))),
  # A surgical-site infection form whose secondary-bloodstream-infection
  # element holds the code of an infectious-agent option retired since: the
  # form keeps what it stored, and no list entry answers the code.
  pass_ssi("EVT_S8", "ENR_4", "TE_1", "2024-03-06", sec_agent = "999999"),
  pass_admission("EVT_A2", "ENR_2", "TE_2", "2024-02-01", 1,
                 status = "ACTIVE"),
  pass_admission("EVT_A6", "ENR_6", "TE_3", "2024-01-20", 1, type = 1))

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
