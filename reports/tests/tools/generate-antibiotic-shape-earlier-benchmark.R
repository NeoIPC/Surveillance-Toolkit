#!/usr/bin/env Rscript
# generate-antibiotic-shape-earlier-benchmark.R
#
# Regenerates the benchmark the Partner Report's "earlier-shape department beside
# a days-of-therapy network" render test drives: what get_benchmark_data() actually
# returns when a department whose data file holds the earlier shape is benchmarked
# against the days-of-therapy reference. The two are not comparable — a department's
# earlier-shape data file carries no rate-definition stamps, so its antibiotic
# table never joins the days-of-therapy reference: get_benchmark_data() leaves the
# reference's columns of that table empty, records the table in the result's
# not_comparable, and raises a neoipcr_tables_not_comparable warning. The report
# renders that as the department's own earlier table, own-only, under the not-
# comparable callout. The fixture is that real result, not a hand-trimmed table.
# NEOIPC-PERMANENT(dataset-format): a stored dataset holds the earlier shape
# forever, however new the getter that reads it.
#
# The two neoipcr releases it needs share the one neoipcr namespace slot, so a
# second pkgload::load_all() would silently replace the first mid-use; they
# therefore run in two phases, one Rscript each, joined by a data file in a
# directory the caller names with --dep-dir=, which the tool requires:
#   --phase=stored      the tag v0.0.0.9008 builds the earlier department and
#                       serializes it to <dir>/antibiotic-earlier-department.json
#   --phase=benchmark   the checkout at the fixture commit reads that file and
#                       the committed days-of-therapy reference fixture, and
#                       writes the not-comparable benchmark fixture
# Run the two phases in turn (from the repository root, or with an absolute path):
#   NEOIPC_SRC_STORED=<tag v0.0.0.9008> \
#     Rscript --vanilla reports/tests/tools/generate-antibiotic-shape-earlier-benchmark.R --phase=stored --dep-dir=<dir>
#   NEOIPC_SRC_DAYS_OF_THERAPY=<days-of-therapy checkout> \
#     Rscript --vanilla reports/tests/tools/generate-antibiotic-shape-earlier-benchmark.R --phase=benchmark --dep-dir=<dir>
# The days-of-therapy checkout must be checked out exactly at the commit named in
# reports/tests/fixtures/neoipcr-commit, with a clean tree — the one the fixtures
# and the reports' R test suite stand at, which the benchmark phase requires. Both
# source paths are by environment, with no default: the workspace's own pin is
# the tag, not the days-of-therapy shape. It reads neoipcr only to run its
# calculations,
# never to change it.
#
# Author: NeoIPC

stopifnot(requireNamespace("jsonlite", quietly = TRUE))

phase <- local({
  a <- commandArgs(FALSE)
  i <- grep("^--phase=", a)
  if (length(i) == 0L) stop("pass --phase=stored or --phase=benchmark.")
  sub("^--phase=", "", a[i[1]])
})

this_file <- normalizePath(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1]))
tool_dir <- dirname(this_file)
test_dir <- dirname(tool_dir)
# The two phases join through a directory: --phase=stored writes the earlier
# department data file there, --phase=benchmark reads it. The tool requires
# --dep-dir=: a default from the environment would make the repository's tool
# depend on a caller outside it, and a temporary directory cannot serve —
# tempdir() is one per R session, which R removes at exit, so the benchmark
# phase of a second session would never find the stored phase's file.
arg_opt <- function(name) {
  a <- commandArgs(FALSE)
  i <- grep(paste0("^", name, "="), a)
  if (length(i) == 0L) "" else sub(paste0("^", name, "="), "", a[i[1]])
}
job_dir <- arg_opt("--dep-dir")
if (!nzchar(job_dir)) {
  stop("pass --dep-dir=<dir>: the directory the two phases join through. ",
       "The earlier department file written by --phase=stored must stand there ",
       "until --phase=benchmark reads it.")
}
dir.create(job_dir, showWarnings = FALSE, recursive = TRUE)
fixtures_dir <- file.path(test_dir, "fixtures")

need_src <- function(var, what) {
  src <- Sys.getenv(var)
  if (!nzchar(src) || !dir.exists(file.path(src, "R"))) {
    stop("set ", var, " to a neoipcr checkout (with an R/ directory): ", what, ".")
  }
  normalizePath(src)
}

# serializeJSON returns one UTF-8 string whose newlines are LF; writeLines
# translates those to CRLF on Windows (it has no line-terminator argument that
# pins LF), so the bytes go to a binary connection, which leaves them LF on every
# platform.
write_json_lf <- function(obj, path) {
  text <- paste0(as.character(jsonlite::serializeJSON(obj, pretty = TRUE)), "\n")
  writeBin(charToRaw(enc2utf8(text)), path)
  path
}

# The reports' stored-dataset rename (common/legacy-dataset.R,
# rename_legacy_antibiotic_table): the stored field is
# antibiotic_utilisation_table (British), the reports read
# antibiotic_utilization_table (z). Copied with two differences for this
# tool's plain-R context: no logInfo call, which the shared function makes
# and this context does not stand, and no drop of the old slot —
# get_benchmark_data() rebuilds the benchmark object from the current
# class, so the committed fixtures carry only the new name either way.
rename_legacy_antibiotic_table <- function(ds) {
  if (is.null(ds) || is.null(ds$antibiotic_utilisation_table)) return(ds)
  if (is.null(ds$antibiotic_utilization_table))
    ds$antibiotic_utilization_table <- ds$antibiotic_utilisation_table
  ds
}

# The days-of-therapy columns an earlier-shape antibiotic table must not carry:
# no share
# column, no receiving count, no share quartiles.
days_of_therapy_own_cols <- c("pooled_share_own", "n_receiving_own", "n_any_antibiotic_own",
                       "ci_lower_share_own", "ci_upper_share_own")

load_neoipcr <- function(src) {
  suppressWarnings(suppressMessages(
    pkgload::load_all(src, helpers = TRUE, quiet = TRUE)))
}

if (identical(phase, "stored")) {
  # The earlier-shape department data file, written by the tag with the tag's own
  # test-fixture builder, and roundtripped through the stored bytes exactly as it
  # reaches the reports. The working directory sits in the package so
  # make_calc_test_ds() reads its metadata through testthat::test_path().
  stored_src <- need_src("NEOIPC_SRC_STORED",
                         "at tag v0.0.0.9008, the earlier-shape data file the department holds")
  setwd(stored_src)
  load_neoipcr(stored_src)
  own_ds_stored <- calculate_department_data(make_calc_test_ds(), use_cache = FALSE)
  # At the tag, calculate_department_data() returns the report-unit class
  # neoipcr_rep_ds; the merge at `d3a3bde` renamed it neoipcr_ds.
  stopifnot(inherits(own_ds_stored, "neoipcr_rep_ds"))
  own_ds <- rename_legacy_antibiotic_table(
    jsonlite::unserializeJSON(jsonlite::serializeJSON(own_ds_stored, pretty = TRUE)))
  own_tbl <- own_ds$antibiotic_utilization_table
  stopifnot(nrow(own_tbl) > 0L)
  present_days_of_therapy <- intersect(days_of_therapy_own_cols, names(own_tbl))
  if (length(present_days_of_therapy) > 0L) {
    stop("the earlier department table carries days-of-therapy columns (",
         paste(present_days_of_therapy, collapse = ", "),
         "); it is not the earlier shape. Is NEOIPC_SRC_STORED at tag v0.0.0.9008?")
  }
  out <- write_json_lf(own_ds, file.path(job_dir, "antibiotic-earlier-department.json"))
  cat("wrote the earlier department data file (", nrow(own_tbl), " rows):\n  ", out, "\n", sep = "")
  quit(status = 0L)
}

if (identical(phase, "benchmark")) {
  days_of_therapy_src <- need_src("NEOIPC_SRC_DAYS_OF_THERAPY",
                           "checked out at the commit named in reports/tests/fixtures/neoipcr-commit,")
  source(file.path(tool_dir, "fixture-commit-check.R"))
  require_fixture_commit(days_of_therapy_src,
                         file.path(fixtures_dir, "neoipcr-commit"),
                         "reports/tests/fixtures")
  dep_path <- file.path(job_dir, "antibiotic-earlier-department.json")
  if (!file.exists(dep_path)) {
    stop("run --phase=stored first; no earlier department at ", dep_path, ".")
  }
  own_ds <- jsonlite::unserializeJSON(
    readChar(dep_path, file.info(dep_path)$size, useBytes = TRUE))
  setwd(days_of_therapy_src)
  load_neoipcr(days_of_therapy_src)
  # The days-of-therapy reference is the committed fixture the reference tests already
  # read, not a freshly calculated one: benchmarking against the very tree the
  # reports are tested against carries that fixture's rate-definition stamps into
  # this result, so its not_comparable record and empty reference columns match the
  # render the reports produce. A fresh calculate_reference_data() here would carry
  # whatever the working tree holds and could drift from the committed reference.
  ref_path <- file.path(fixtures_dir, "antibiotic-shape-reference.json")
  if (!file.exists(ref_path)) {
    stop("run reports/tests/tools/generate-antibiotic-shape-fixtures.R first;",
         " no days-of-therapy reference at ", ref_path, ".")
  }
  ref_ds <- jsonlite::unserializeJSON(
    readChar(ref_path, file.info(ref_path)$size, useBytes = TRUE))
  stopifnot(inherits(ref_ds, "neoipcr_ref_ds"))
  # get_benchmark_data() benchmarks the antibiotic table each dataset already
  # carries, reading its `antibiotic_utilization_table` slot; it does not
  # recalculate one, so the earlier department's stored table keeps its shape. Its
  # lack of rate-definition stamps then keeps it not comparable with the reference.
  bnch <- suppressWarnings(get_benchmark_data(own = own_ds, ref = ref_ds))

  # Confirm the result is the not-comparable state the render test needs before
  # writing, so a neoipcr change that joins the two fails here rather than as a
  # green test over a fixture that no longer reproduces the not-comparable render.
  nc <- bnch$not_comparable
  if (is.null(nc) || !is.data.frame(nc) ||
      !("antibiotic_utilization_table" %in% as.character(nc$table))) {
    stop("get_benchmark_data did not record antibiotic_utilization_table as not-
comparable; the earlier department joined the days-of-therapy reference. The fixture
would no longer reproduce the not-comparable render.")
  }
  bnch_tbl <- bnch$antibiotic_utilization_table
  for (col in intersect(c("pooled_ref", "q1_ref", "q2_ref", "q3_ref",
                          "ci_lower_ref", "ci_upper_ref"), names(bnch_tbl))) {
    if (!all(is.na(bnch_tbl[[col]]))) {
      stop("reference column '", col, "' is not all-empty; the earlier department
joined the days-of-therapy reference.")
    }
  }
  # The department keeps its own earlier per-100 rate figures (never empty), so
  # the render has its own rows; and it has no own share column, so the table
  # takes the earlier shape.
  stopifnot("pooled_own" %in% names(bnch_tbl),
            any(!is.na(bnch_tbl$pooled_own)),
            !("pooled_share_own" %in% names(bnch_tbl)))

  dir.create(fixtures_dir, showWarnings = FALSE, recursive = TRUE)
  out <- write_json_lf(bnch, file.path(fixtures_dir, "antibiotic-shape-benchmark-earlier.json"))
  cat("wrote the not-comparable earlier benchmark fixture (",
      nrow(bnch_tbl), " rows; not_comparable tables: ",
      paste(unique(as.character(nc$table)), collapse = ", "), " ):\n  ", out, "\n", sep = "")
  quit(status = 0L)
}

stop("unknown --phase '", phase, "'; expected stored or benchmark.")
