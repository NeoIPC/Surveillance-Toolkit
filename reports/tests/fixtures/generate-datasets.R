# Generates the stored datasets the contributors render tests read, from
# neoipcr's own test builders at the commit `neoipcr-commit` names, into
# this directory:
#
#   reference-dataset.json     neoipcr's exposure pool of five departments,
#                              each three times, entered quartiles and all,
#                              which the Reference Report's density tests
#                              render;
#   calc-reference-dataset.json and calc-benchmark-dataset.json
#                              neoipcr's calc import — infection events and
#                              substance days included, its one surgical
#                              procedure left out — as the reference
#                              dataset, and the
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
# The figures' `density` points come back from the JSON quantized to
# serializeJSON's default of eight decimals, so each returns within
# 5e-9 of its in-memory value; the tables and the contributor counts are
# integers and strings and return exactly.
#
# Written files end with one line feed, as every text file of this
# repository does; `unserializeJSON` ignores the trailing line feed.

out_dir <- dirname(normalizePath(
  sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[[1]])))
# The checkout this runs from has to stand at the commit the setup action
# installs, with a clean tree; that the installed neoipcr was built from it is
# the caller's to see to, since a package version cannot show a commit.
source(file.path(out_dir, "..", "tools", "fixture-commit-check.R"))
pin <- require_fixture_commit(
  getwd(), pointer_file = file.path(out_dir, "neoipcr-commit"), fix_dir = out_dir)
cat("neoipcr at", pin, "; installed version",
    as.character(packageVersion("neoipcr")), "\n")

suppressMessages(library(neoipcr))
source(file.path("tests", "testthat", "helper-fixtures.R"))
read_metadata <- neoipcr:::read_metadata

# The time of the calculation, fixed so that a regeneration changes no byte
# that the engine did not change.
at_fixture_time <- function(dataset) {
  dataset$metadata$calculated <-
    as.POSIXct("2024-01-03 12:00:00", tz = "UTC")
  dataset
}

reference_data <- at_fixture_time(calculate_reference_data(
  repeat_departments(make_exposure_quartiles_test_ds(), 3L)))

# The complete calc import as the reference dataset, and as the department
# dataset of its first department: the import's tables are filtered by
# their own department keys, the form-data tables, which carry no
# department key, through the events and enrolments they belong to, and the
# metadata's departments down to the one, as a department's own import
# holds nothing else. The import's one surgical procedure stays out: with it,
# the reference would withhold the resistance tables and every row that counts
# the surgical site infections apart (neoipcr's API-DESIGN.md, §13.10.4), and
# without any procedure, it publishes them.
calc_import <- make_calc_test_ds()
calc_import$events <- calc_import$events[
  calc_import$events$event_type_key != "pro", , drop = FALSE]
calc_import$surgeryData <- calc_import$surgeryData[0L, , drop = FALSE]
calc_reference_data <- at_fixture_time(
  calculate_reference_data(calc_import, use_cache = FALSE))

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

department_data <- at_fixture_time(calculate_department_data(
  filter_import_to_department(calc_import, 1L), use_cache = FALSE))
calc_benchmark_data <- get_benchmark_data(own = department_data,
                                          ref = calc_reference_data)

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
