# Generates the stored datasets the contributors render tests read, from
# neoipcr's own test builders at the commit `neoipcr-commit` names, into
# this directory:
#
#   reference-dataset.json     the five-department exposure pool, entered
#                              quartiles and all, which the Reference
#                              Report's density tests render;
#   calc-reference-dataset.json and calc-benchmark-dataset.json
#                              neoipcr's complete calc import — infection
#                              events, substance days and surgeries
#                              included — as the reference dataset, and the
#                              same import filtered to its first department
#                              as the department dataset, joined by
#                              `get_benchmark_data()`. Both sides come from
#                              one import, so their codes join by
#                              construction, and the department carries
#                              episodes of its own: the tables that show
#                              "No data." without them stand rendered.
#
# The render tests read the files the way a report render reads a stored
# dataset, `jsonlite::unserializeJSON(readChar(...))`, so the getter hands
# the table file exactly what a real render's getter hands it, and a
# fixture cannot silently drift from the engine's own shapes.
#
# Run from the root of a neoipcr checkout at that commit, with that
# neoipcr installed:
#
#   cd <neoipcr checkout>
#   Rscript <Surveillance-Toolkit>/reports/tests/fixtures/generate-datasets.R
#
# The builders are neoipcr's own testthat helpers, sourced here with their
# siblings, and `read_metadata` is one internal they reach. testthat runs
# its test files in a child of the package's loaded namespace, where an
# internal needs no qualification; this script runs outside it, so the file
# assigns the internal out of the namespace for the builders to find.
#
# `table_contributors` does not come from the engine; it is assembled here
# in the one-row-per-table-entry shape of `n_departments` and `n_patients`
# that the reports' matcher reads, for every pooled table whose slot the
# pool carries with rows — an entry for a table the render never shows
# would carry no test. The surgery entry carries the surgical pool. The
# figures' `density` points come back from the JSON quantized to
# serializeJSON's default of eight decimals, so each returns within
# 5e-9 of its in-memory value; the tables and the contributor counts are
# integers and strings and return exactly.
#
# Written files end with one line feed, as every text file of this
# repository does; `unserializeJSON` ignores the trailing line feed.

out_dir <- dirname(normalizePath(
  sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[[1]])))
pin <- readLines(file.path(out_dir, "neoipcr-commit"), warn = FALSE)[[1]]
# A package version cannot show a commit; the installation in use here has
# to be the one built from the checked-out commit, which this can only
# report, not verify.
cat("neoipcr pinned at", pin, "; installed version",
    as.character(packageVersion("neoipcr")), "\n")

suppressMessages(library(neoipcr))
source(file.path("tests", "testthat", "helper-fixtures.R"))
read_metadata <- neoipcr:::read_metadata

pooled_tables <- c(
  "usage_density_rate_table", "incidence_density_rate_table",
  "dev_ass_incidence_density_rate_table", "antibiotic_utilization_table",
  "surgery_rate_table", "patients_exposed_table", "resistance_test_rate_table",
  "secondary_bsi_rate_table", "abr_infection_rate_table",
  "abr_infection_rate_ontology_table",
  "infectious_agent_detection_rate_per_agent_table",
  "infectious_agent_detection_rate_per_agent_ontology_table",
  "infectious_agent_detection_rate_per_inf_type_table",
  "infectious_agent_resistance_rate_table",
  "infectious_agent_resistance_rate_ontology_table")

#' One pool-wide entry per pooled table the pool carries with rows.
contributors_for <- function(pool) {
  carried <- vapply(pooled_tables, function(table) {
    slot <- pool[[table]]
    !is.null(slot) && is.data.frame(slot) && nrow(slot) > 0L
  }, logical(1))
  tables <- pooled_tables[carried]
  surgical <- tables == "surgery_rate_table"
  pool_patients <- pool$n_patients
  surgical_patients <- pool$n_surgical_patients
  data.frame(
    table = tables,
    abr = rep(NA_character_, length(tables)),
    row = rep(NA_character_, length(tables)),
    n_departments = ifelse(surgical, pool$n_surgical_departments,
                           pool$n_departments),
    n_patients = ifelse(
      surgical,
      if (is.list(surgical_patients)) surgical_patients$total else surgical_patients,
      if (is.list(pool_patients)) pool_patients$total else pool_patients),
    stringsAsFactors = FALSE)
}

reference_data <- calculate_reference_data(make_exposure_quartiles_test_ds())
reference_data$table_contributors <- contributors_for(reference_data)

# The complete calc import as the reference dataset, and as the department
# dataset of its first department: the import's tables are filtered by
# their own department keys, the form-data tables, which carry no
# department key, through the events and enrolments they belong to, and the
# metadata's departments down to the one, as a department's own import
# holds nothing else.
calc_import <- make_calc_test_ds()
calc_reference_data <- calculate_reference_data(calc_import, use_cache = FALSE)
calc_reference_data$table_contributors <- contributors_for(calc_reference_data)

filter_import_to_department <- function(import, key) {
  import$events <- import$events[
    import$events$enrollment_department_key == key, , drop = FALSE]
  import$enrollments <- import$enrollments[
    import$enrollments$department_key == key, , drop = FALSE]
  import$patients <- import$patients[
    import$patients$department_key == key, , drop = FALSE]
  kept_event_keys <- import$events$event_key
  kept_enrollment_keys <- import$enrollments$enrollment_key
  for (name in setdiff(names(import),
                       c("metadata", "events", "enrollments", "patients"))) {
    table <- import[[name]]
    if (!is.data.frame(table)) {
      next
    }
    if ("department_key" %in% names(table)) {
      import[[name]] <- table[table$department_key == key, , drop = FALSE]
    } else if ("event_key" %in% names(table)) {
      import[[name]] <- table[table$event_key %in% kept_event_keys, ,
                              drop = FALSE]
    } else if ("enrollment_key" %in% names(table)) {
      import[[name]] <- table[table$enrollment_key %in% kept_enrollment_keys, ,
                              drop = FALSE]
    }
  }
  import$metadata$departments <- import$metadata$departments[
    import$metadata$departments$department_key == key, , drop = FALSE]
  import
}

department_data <- calculate_department_data(
  filter_import_to_department(calc_import, 1L), use_cache = FALSE)
calc_benchmark_data <- get_benchmark_data(own = department_data,
                                          ref = calc_reference_data)

# A benchmark dataset carries its contributors slot keyed by the name of
# the reference it joined — the reports' reader takes the entry from
# `table_contributors$ref`; the engine writes this fixture's tables from a
# build that carries no benchmark slot, so it is assembled here in the
# engine's shape from the reference side.
calc_benchmark_data$table_contributors <- list(
  ref = calc_reference_data$table_contributors)

write_dataset <- function(dataset, name) {
  # The synthetic data carries no non-ASCII string, so serializeJSON's text
  # is printable ASCII and charToRaw yields those bytes unchanged; writeBin
  # adds the one line feed and nothing else, so the file is ASCII, LF, no
  # byte-order mark. serializeJSON passes printable non-ASCII through as
  # UTF-8 rather than escaping it, so a fixture with such a string would
  # make the file UTF-8, which the repository's text rule also allows.
  json <- jsonlite::serializeJSON(dataset)
  writeBin(charToRaw(paste0(json, "\n")), file.path(out_dir, name))
  cat(name, "written:", nchar(json), "characters\n")
}
write_dataset(reference_data, "reference-dataset.json")
write_dataset(calc_reference_data, "calc-reference-dataset.json")
write_dataset(calc_benchmark_data, "calc-benchmark-dataset.json")
