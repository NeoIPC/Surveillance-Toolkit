#!/usr/bin/env Rscript
# generate-antibiotic-shape-fixtures.R
#
# Regenerates the new-shape fixtures the antibiotic-utilization and risk-density
# table tests read: a reference holding several departments, a single-department
# report unit, and the two joined through neoipcr's benchmark. The fixtures carry
# the December shape — the use rate baked per 1000 patient-days, a per-cent share
# column, and the WHO AWaRe "nc" (no category) and Access-share risk-density
# rows — so the table tests assert against real neoipcr output rather than
# hand-written rows.
#
# Run from anywhere; it locates this report tree relative to itself:
#   NEOIPC_SRC=<neoipcr checkout> Rscript --vanilla \
#     reports/tests/tools/generate-antibiotic-shape-fixtures.R
#
# It needs a neoipcr that writes the December shape and carries the test-fixture
# builder it reads: a checkout of neoipcr main at commit 8f43b86 or later. Give it
# through NEOIPC_SRC; the workspace's own pin of repos/neoipcr can trail this floor
# and then cannot build these fixtures. It reads neoipcr only to run its
# calculations, never to change it.
#
# Author: NeoIPC

stopifnot(requireNamespace("jsonlite", quietly = TRUE))

this_file <- normalizePath(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1]))
tool_dir <- dirname(this_file)
test_dir <- dirname(tool_dir)
reports_dir <- dirname(test_dir)
repo_dir <- dirname(reports_dir)

neoipcr_src <- Sys.getenv("NEOIPC_SRC", unset = normalizePath(
  file.path(repo_dir, "..", "repos", "neoipcr"), mustWork = FALSE))
if (!dir.exists(file.path(neoipcr_src, "R"))) {
  stop("neoipcr checkout not found at '", neoipcr_src,
       "'; set NEOIPC_SRC to one with an R/ directory.")
}

# pkgload::load_all(helpers = TRUE) has segfaulted under some R builds, so load
# the package silently and source the fixture builder by hand. The builder and
# the calculations need nothing beyond the package namespace.
suppressWarnings({
  old <- getwd()
  setwd(neoipcr_src)
  on.exit(setwd(old), add = TRUE)
  suppressMessages(pkgload::load_all(neoipcr_src, quiet = TRUE))
  source(file.path(neoipcr_src, "tests", "testthat", "helper-fixtures.R"))
})

# A reference of seven departments of five patients each: enough infants per
# department for the per-cent share's quartiles, and enough substance-days per
# department for the Access share's. The departments are made to differ so both
# quartile sets are non-degenerate. Days per entry stay short so every stay's
# denominator is comparable.
ref_entries <- do.call(rbind, lapply(1:7, function(k) {
  pk <- 5 * (k - 1) + seq_len(5)
  n_access <- c(1, 2, 3, 4, 5, 2, 2)[k]
  n_watch <- c(5, 4, 3, 2, 1, 4, 3)[k]
  rbind(
    tibble::tibble(patient_key = pk[seq_len(n_access)], substance_code = "J01CA04", days = 10L),
    tibble::tibble(patient_key = pk[seq_len(n_watch)], substance_code = "J01MA09", days = 10L),
    tibble::tibble(patient_key = pk, substance_code = "J01CF04", days = 10L)
  )
}))
ref_ds <- calculate_reference_data(
  make_patient_entry_test_ds(n_dep = 7L, patients_per_department = 5L, stay_days = 10L,
                             entries = ref_entries),
  use_cache = FALSE)

# A single-department report unit: one substance whose share runs over the
# reference's third quartile, one whose share runs under its first, and a
# substance without an AWaRe category so the "nc" row appears in both tables.
own_entries <- tibble::tibble(
  patient_key = c(1:5, 1L, 2L),
  substance_code = c(rep("J01CA04", 5), "J01MA09", "J01DH02"),
  days = 10L)
own_ds <- calculate_department_data(
  make_patient_entry_test_ds(n_dep = 1L, patients_per_department = 5L, stay_days = 10L,
                             entries = own_entries),
  use_cache = FALSE)

bnch <- get_benchmark_data(own = own_ds, ref = ref_ds)

# Confirm the fixtures carry the states the table tests depend on before writing,
# so a neoipcr change that moves them fails here rather than as a green test over
# dead fixtures. The share classifier is this report's own, sourced in the order
# it needs: the row-folder before the state engine, the state engine before the
# share wrapper.
logDebug <- function(...) invisible(NULL)
source(file.path(reports_dir, "common", "infectious-agent-rows.R"))
source(file.path(reports_dir, "Partner-Report", "metric-states.R"))
source(file.path(reports_dir, "common", "antibiotic-table-shape.R"))

share_states <- classify_antibiotic_share(bnch$antibiotic_utilization_table)
need <- c(j01ca04 = "above_q3", j01ma09 = "below_q1")
got <- as.character(share_states[names(need)])
if (!identical(got, unname(need))) {
  stop("share states are ", paste(names(need), got, sep = "=", collapse = ", "),
       "; expected ", paste(names(need), need, sep = "=", collapse = ", "),
       ". The fixtures no longer carry the states the table tests assert.")
}
rd <- bnch$usage_density_rate_table
if (!"nc" %in% unique(as.character(bnch$antibiotic_utilization_table$aware)) ||
    !"nc" %in% unique(as.character(rd$factor)) ||
    !"access_share" %in% unique(as.character(rd$factor))) {
  stop("the fixtures no longer carry the nc and access_share rows.")
}

fixtures_dir <- file.path(test_dir, "fixtures")
dir.create(fixtures_dir, showWarnings = FALSE, recursive = TRUE)
write_json <- function(obj, name) {
  path <- file.path(fixtures_dir, name)
  # serializeJSON returns one UTF-8 string whose newlines are LF; writeLines
  # translates those to CRLF on Windows (it has no line-terminator argument that
  # pins LF), so the bytes go to a binary connection, which leaves them LF on
  # every platform.
  text <- paste0(as.character(jsonlite::serializeJSON(obj, pretty = TRUE)), "\n")
  writeBin(charToRaw(enc2utf8(text)), path)
  path
}
written <- c(
  write_json(own_ds, "antibiotic-shape-own.json"),
  write_json(ref_ds, "antibiotic-shape-reference.json"),
  write_json(bnch, "antibiotic-shape-benchmark.json"))
cat("wrote new-shape fixtures with states",
    paste(names(need), got, sep = "=", collapse = ", "), ":\n",
    paste0("  ", written, collapse = "\n"), "\n", sep = "")
