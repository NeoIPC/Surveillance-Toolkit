#!/usr/bin/env Rscript

script_dir <- dirname(
  sub("--file=", "", grep("--file=", commandArgs(FALSE), value = TRUE)[1]))
suppressPackageStartupMessages({
  source(file.path(script_dir, "../common/load-neoipcr.R"))
  load_neoipcr()
  source(file.path(script_dir, "../common/parse-args.R"))
  source(file.path(script_dir, "../common/logging.R"))
  source(file.path(script_dir, "../common/helpers.R"))
  library(jsonlite)
  library(dplyr, warn.conflicts = FALSE)
})

print_usage <- function() {
  cat(
    "Usage: Rscript --vanilla reports/Patient-Data-Report/Generate-PatientData.R [options]\n\n",
    "Export all surveillance data for a single patient as JSON.\n",
    "Authentication is handled by neoipcr via environment variables\n",
    "(NEOIPC_DHIS2_TOKEN or NEOIPC_DHIS2_SESSION_ID) or interactive\n",
    "prompts.\n\n",
    "Required:\n",
    "  --patient-id, -p <id>           NeoIPC patient ID\n",
    "  --department, -d <code>         Department code\n\n",
    "Options:\n",
    "  --output, -o <path>             Output file path (stdout if omitted)\n",
    "  --quiet, -q                     Suppress non-critical output\n",
    "  --verbose, -V                   Verbose output\n",
    "  --debug, -D                     Debug output\n\n",
    "Connection settings:\n",
    "  --scheme <scheme>               URL scheme (default: https)\n",
    "  --host <hostname>               DHIS2 hostname\n",
    "  --port <port>                   DHIS2 port\n",
    "  --path <path>                   API base path\n\n",
    "  --help, -h                      Show this help\n",
    sep = ""
  )
}

long_map <- list(
  "patient-id" = "patientId",
  "department" = "department"
)

short_map <- list(
  p = "patientId",
  d = "department",
  o = "output",
  q = "quiet",
  V = "verbose",
  D = "debug",
  h = "help"
)

args <- parse_args(commandArgs(trailingOnly = TRUE),
  long_map = long_map, short_map = short_map)

if (isTRUE(args$help)) {
  print_usage()
  quit(status = 0)
}

# Verbosity precedence: an explicit CLI flag wins; otherwise inherit
# NEOIPC_LOG_LEVEL (set by the PowerShell wrapper or the .NET service);
# otherwise default to normal. Republish the resolved level so neoipcr and any
# child processes share it.
verbosity <- if (isTRUE(args$quiet)) {
  "quiet"
} else if (isTRUE(args$debug)) {
  "debug"
} else if (isTRUE(args$verbose)) {
  "verbose"
} else {
  Sys.getenv("NEOIPC_LOG_LEVEL", unset = "normal")
}
Sys.setenv(NEOIPC_LOG_LEVEL = verbosity)

configure_logging(report = "patient-data-report", verbosity = verbosity)

patient_id <- as_null(args$patientId, "patientId")
department_code <- as_null(args$department, "department")

if (is.null(patient_id)) {
  logError("--patient-id is required.")
  quit(status = 1)
}
if (is.null(department_code)) {
  logError("--department is required.")
  quit(status = 1)
}

# Connection options — auth handled by neoipcr via env vars or interactive
# prompt. get_connection_options() supplies the production host default when
# --host is omitted (neoipcr itself no longer defaults to any deployment).
conn_opt <- get_connection_options(
  scheme = args$scheme, hostname = args$host,
  port = args$port, path = args$path)

ds_opt <- neoipcr::dhis2_dataset_options(
  department_filter = department_code,
  include_patient = "full",
  patient_columns = c("id", "sex", "birth_weight", "gestational_age",
                       "delivery_mode", "siblings"),
  include_enrollment = "full",
  include_event = "full",
  include_country = "full",
  include_hospital = "full",
  include_department = "full",
  include_user = "pseudo",
  include_timestamps = TRUE,
  include_notes = c("enrollments", "events"),
  include_test_data = TRUE,
  include_invalid_patients = TRUE,
  include_ineligible_patients = TRUE,
  include_incomplete = c("enrollments", "events"),
  # The import returns a cancelled enrolment only when asked; an Article 15 copy must show it.
  include_cancelled_enrollments = TRUE,
  # A copy of the stored record under GDPR Article 15 shows every value as stored.
  reconcile = FALSE,
  translate = TRUE
)

ds <- neoipcr::import_dhis2(connection_options = conn_opt, dataset_options = ds_opt)

# Filter to the requested patient
patient <- ds$patients |> dplyr::filter(patient_id == !!patient_id)

if (nrow(patient) == 0) {
  logError("No patient with ID '{patient_id}' found in department '{department_code}'.")
  quit(status = 1)
}

pk <- patient$patient_key

department <- ds$metadata$departments |>
  dplyr::filter(department_key == patient$department_key)

# Staff attribution columns dropped from the copy. A note or a form records
# who stored and who last changed it; those are staff keys, and an Article 15
# copy of the person's own record carries none of them — the same rule the
# note tables follow, applied to every table. The creation and update
# moments are kept; only the person keys go.
staff_key_columns <- function(tb) {
  nms <- names(tb)
  suffixed <- grep("_(storedBy|createdBy|updatedBy|completedBy)$", nms, value = TRUE)
  bare <- intersect(nms, c("storedBy", "createdBy", "updatedBy", "completedBy"))
  union(suffixed, bare)
}

strip_staff_keys <- function(tb) {
  drop <- staff_key_columns(tb)
  if (length(drop) == 0) tb else dplyr::select(tb, -dplyr::all_of(drop))
}

# The patient's note tables for the copy. A note is staff free text and can
# name other people, whose rights limit what the copy may contain; the
# author columns are pseudonymized keys, but keys still, so the copy carries
# neither. An import carries a notes table only for the note kinds it asked
# for, and a copy of a dataset without one holds no notes.
patient_note_tables <- function(ds, pk) {
  tables <- list()
  if ("enrollment_notes" %in% names(ds)) {
    tables$enrollmentNotes <- ds$enrollment_notes |>
      dplyr::semi_join(
        ds$enrollments |> dplyr::filter(patient_key == pk),
        by = "enrollment_key") |>
      strip_staff_keys()
  }
  if ("eventNotes" %in% names(ds)) {
    tables$eventNotes <- ds$eventNotes |>
      dplyr::semi_join(
        ds$events |> dplyr::filter(patient_key == pk),
        by = "event_key") |>
      strip_staff_keys()
  }
  tables
}

# The free-text names typed for infectious agents no list entry answers, for
# this patient's findings only. The copy prints the typed name beside
# "Not listed", and the JSON carries the table so the person sees the word
# the hospital wrote. It stands in the dataset only when the import asked for
# those names.
patient_unknown_names <- function(ds, pk) {
  if (!("unknownPathogenNames" %in% names(ds))) {
    return(dplyr::tibble(agent_finding_key = integer(), name = character()))
  }
  patient_findings <- ds$infectiousAgentFindings |>
    dplyr::semi_join(
      ds$events |> dplyr::filter(patient_key == pk),
      by = "event_key")
  ds$unknownPathogenNames |>
    dplyr::semi_join(patient_findings, by = "agent_finding_key")
}

# One patient's whole copy: every stay, cancelled ones included, and each
# stage's forms the person's events record, over the note tables and the
# typed names. Staff attribution is stripped from every table alike.
patient_result <- function(ds, pk, patient, department) {
  ev <- ds$events |> dplyr::filter(patient_key == pk)
  by_event <- function(tb) strip_staff_keys(
    ds[[tb]] |> dplyr::semi_join(ev, by = "event_key"))
  result <- list(
    patient = strip_staff_keys(patient),
    enrollment = strip_staff_keys(
      ds$enrollments |> dplyr::filter(patient_key == pk)),
    events = strip_staff_keys(ev),
    admission = by_event("admissionData"),
    surveillanceEnd = by_event("surveillanceEndData"),
    sepsis = by_event("sepsisData"),
    nec = by_event("necData"),
    pneumonia = by_event("pneumoniaData"),
    ssi = by_event("ssiData"),
    surgery = by_event("surgeryData"),
    substanceDays = by_event("substanceDays"),
    infectiousAgentFindings = by_event("infectiousAgentFindings"),
    department = strip_staff_keys(department),
    # Under the full department tier the hospital key sits on the department,
    # not on the patient. A department without a hospital exports an empty
    # `hospital`.
    hospital = strip_staff_keys(
      ds$metadata$hospitals |>
        dplyr::semi_join(department, dplyr::join_by(hospital_key),
                         na_matches = "never")),
    unknownPathogenNames = patient_unknown_names(ds, pk)
  )
  c(result, patient_note_tables(ds, pk))
}

result <- patient_result(ds, pk, patient, department)

# The wrapper Build-PatientDataReport.ps1 recognizes a note-bearing record
# through Test-NeoIPCRecordNotesAnnouncement, which matches this sentence
# verbatim. The report's `_setup.qmd` announces the same sentence, and the
# unit tests pin the two together. A warning, not an information line:
# `-Quiet` on the wrapper keeps warnings, and whoever hands the copy out must
# learn of the notes.
n_record_notes <- sum(vapply(patient_note_tables(ds, pk), nrow, integer(1)))
if (n_record_notes > 0) {
  logWarn("The record holds {n_record_notes} free-text note(s).")
  # With a log file set the logger writes to that file and prints nothing on
  # the console, while the wrapper reads this process's own streams; the
  # line is written to stderr there in the logger's own shape. It goes as
  # written text, not through message(), which the logger's message handler
  # would log again at INFO.
  if (nzchar(Sys.getenv("NEOIPC_LOG_FILE"))) {
    writeLines(sprintf(
      "WARN [patient-data-report] The record holds %d free-text note(s).",
      n_record_notes), stderr())
  }
}

out <- jsonlite::toJSON(result, pretty = TRUE, auto_unbox = TRUE,
  Date = "ISO8601", POSIXt = "ISO8601", null = "null", na = "null",
  UTC = TRUE)

output_path <- as_null(args$output, "output")
if (is.null(output_path)) {
  cat(out)
} else {
  write_lines_lf(out, output_path)
  logInfo("Patient data written to '{output_path}'.")
}
