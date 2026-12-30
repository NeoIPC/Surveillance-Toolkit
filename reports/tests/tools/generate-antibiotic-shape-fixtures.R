#!/usr/bin/env Rscript
# generate-antibiotic-shape-fixtures.R
#
# Regenerates the new-shape fixtures the antibiotic-utilization and risk-density
# table tests read: a reference holding several departments, and that reference
# joined through neoipcr's benchmark to a single-department report unit, which
# the generator keeps in memory alone. The fixtures carry the days-of-therapy shape —
# the use rate baked per 1000 patient-days, a per-cent share column, and the WHO
# AWaRe "nc" (no category) and Access-share risk-density rows — so the table
# tests assert against real neoipcr output rather than hand-written rows.
#
# Run from anywhere; it locates this report tree relative to itself:
#   NEOIPC_SRC=<neoipcr checkout> Rscript --vanilla \
#     reports/tests/tools/generate-antibiotic-shape-fixtures.R
#
# It needs a neoipcr that writes the days-of-therapy shape and carries the test-fixture
# builder it reads: a checkout of the neoipcr branch that carries the commit
# named in reports/tests/fixtures/neoipcr-commit, checked out exactly at that
# commit, with a clean tree, which the generator requires. The setup action
# .github/actions/setup-r installs that same commit, so the fixtures and the
# reports' R tests build against one tree. There is no default for NEOIPC_SRC:
# it would name a path that does not exist outside this workspace, and the
# workspace's own pin of repos/neoipcr can trail this commit and then cannot
# build these fixtures. It reads neoipcr only to run its calculations, never
# to change it.
#
# Author: NeoIPC

stopifnot(requireNamespace("jsonlite", quietly = TRUE))

this_file <- normalizePath(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1]))
tool_dir <- dirname(this_file)
test_dir <- dirname(tool_dir)
reports_dir <- dirname(test_dir)
repo_dir <- dirname(reports_dir)

neoipcr_src <- Sys.getenv("NEOIPC_SRC")
if (!nzchar(neoipcr_src) || !dir.exists(file.path(neoipcr_src, "R"))) {
  stop("set NEOIPC_SRC to a neoipcr checkout with an R/ directory, checked out at the",
       " commit named in reports/tests/fixtures/neoipcr-commit.")
}

# The pointer file is the one name of the commit the fixtures stand at: the
# setup action .github/actions/setup-r installs neoipcr at it, so a regeneration that moves it
# moves the checkout this generator must read along with the fixtures it writes.
source(file.path(tool_dir, "fixture-commit-check.R"))
require_fixture_commit(neoipcr_src,
                       file.path(test_dir, "fixtures", "neoipcr-commit"),
                       "reports/tests/fixtures")

# pkgload::load_all(helpers = TRUE) has segfaulted under some R builds, so load
# the package silently and source the fixture builder by hand. The builder and
# the calculations need nothing beyond the package namespace. The working
# directory stays inside the checkout until the process ends: pkgload resolves
# the package's paths against it, and the only later step that depends on the
# directory is this same session's calculation calls.
setwd(neoipcr_src)
suppressMessages(pkgload::load_all(neoipcr_src, quiet = TRUE))
source(file.path(neoipcr_src, "tests", "testthat", "helper-fixtures.R"))

# A reference of seven departments of five patients each, every department
# three times: enough departments for quartiles, enough infants per department
# for the per-cent share's, and enough substance-days per department for the
# Access share's. The seven are made to differ so both quartile sets are
# non-degenerate. Days per entry stay short so every stay's denominator is
# comparable.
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
  repeat_departments(make_patient_entry_test_ds(
    n_dep = 7L, patients_per_department = 5L, stay_days = 10L,
    entries = ref_entries), 3L),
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
# The render test reads the stub label of the group of no ATC code; neoipcr
# names it "No ATC group" on its row with the missing identifier, which the
# table folds into a stub row the test finds by label. A build that left the
# label out would print the row's number and go unnoticed.
aut <- bnch$antibiotic_utilization_table
no_code_rows <- aut[aut$row_type == "atc5" & is.na(aut$row_id), , drop = FALSE]
if (nrow(no_code_rows) != 1L ||
    !identical(as.character(no_code_rows$display_name), "No ATC group")) {
  stop("the antibiotic table does not carry exactly one atc5 row without an",
       " identifier labelled \"No ATC group\"; the render test names that label.")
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
# own_ds stays in memory for the join above and is not committed: the own-only
# case the tests drive is derived from the benchmark fixture, so the generator
# writes no own-only dataset.
written <- c(
  write_json(ref_ds, "antibiotic-shape-reference.json"),
  write_json(bnch, "antibiotic-shape-benchmark.json"))
cat("wrote new-shape fixtures with states",
    paste(names(need), got, sep = "=", collapse = ", "), ":\n",
    paste0("  ", written, collapse = "\n"), "\n", sep = "")
