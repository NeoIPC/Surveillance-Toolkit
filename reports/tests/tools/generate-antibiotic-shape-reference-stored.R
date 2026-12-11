#!/usr/bin/env Rscript
# generate-antibiotic-shape-reference-stored.R
#
# Regenerates the earlier-shape stored reference fixture the Reference Report's
# antibiotic-utilization render test drives: the Reference×earlier case, where the
# report computes its table with the days-of-therapy getter over a stored
# earlier-shape
# dataset. The fixture carries the earlier shape — the use rate with no per-cent
# share column, no receiving count, and no share quartiles — so the test asserts
# the note the earlier shape prints against real neoipcr output rather than a
# hand-drawn row.
#
# Unlike generate-antibiotic-shape-fixtures.R, which reads the days-of-therapy
# shape, this reads the neoipcr release that writes the earlier shape: tag
# v0.0.0.9008 (the `tested` pin in reports/compatibility.yml). It uses the
# release's own route — the tag's test helper make_calc_test_ds() builds a
# neoipcr_ds that the tag's own tests pass straight to
# calculate_reference_data(ds, use_cache = FALSE) — so nothing is written from
# scratch and no class is stamped; unserializeJSON() gives a classed
# neoipcr_ref_ds back, exactly as a stored dataset reaches the reports.
# NEOIPC-PERMANENT(dataset-format): a stored dataset holds the earlier shape
# forever, however new the getter that reads it.
#
# Run from anywhere; it locates this report tree relative to itself:
#   NEOIPC_SRC=<neoipcr checkout at tag v0.0.0.9008> Rscript --vanilla \
#     reports/tests/tools/generate-antibiotic-shape-reference-stored.R
#
# It needs a checkout of neoipcr at v0.0.0.9008 (not the merge at `d3a3bde`,
# which removed make_calc_test_ds's earlier shape and the share-free table)
# through NEOIPC_SRC; there is no default, because the workspace's own pin is
# neither that tag nor the days-of-therapy shape. It reads neoipcr only to run
# its calculations, never to change it.
#
# Author: NeoIPC

stopifnot(requireNamespace("jsonlite", quietly = TRUE))

this_file <- normalizePath(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1]))
tool_dir <- dirname(this_file)
test_dir <- dirname(tool_dir)
reports_dir <- dirname(test_dir)

neoipcr_src <- Sys.getenv("NEOIPC_SRC")
if (!nzchar(neoipcr_src) || !dir.exists(file.path(neoipcr_src, "R"))) {
  stop("set NEOIPC_SRC to a neoipcr checkout at tag v0.0.0.9008 (with an R/ directory);",
       " this generator has no default because the tag is neither the workspace pin nor",
       " the days-of-therapy shape the other antibiotic fixtures read.")
}

# The release's own test helpers build the dataset its own tests feed the
# reference calculation, so load the package with them. Its calculations need
# nothing beyond the namespace.
suppressWarnings({
  setwd(neoipcr_src)
  suppressMessages(pkgload::load_all(neoipcr_src, helpers = TRUE, quiet = TRUE))
})

ref_ds <- calculate_reference_data(make_calc_test_ds(), use_cache = FALSE)
stopifnot(inherits(ref_ds, "neoipcr_ref_ds"))

# The stored earlier-shape reference, confirmed before writing so a neoipcr change
# that moves the shape fails here rather than as a green test over a
# days-of-therapy fixture. The earlier shape's antibiotic table has rows and
# carries none of the days-of-therapy columns the share classifier and the new
# "No." denominator rely on.
days_of_therapy_cols <- c("pooled_share", "n_receiving", "n_any_antibiotic",
                   "pooled_share_own", "pooled_share_ref",
                   "n_receiving_own", "n_receiving_ref", "n_any_antibiotic_own",
                   "q1_share_ref", "q2_share_ref", "q3_share_ref",
                   "ci_lower_share_own", "ci_upper_share_own")
tbl <- ref_ds$antibiotic_utilization_table
present_days_of_therapy <- intersect(days_of_therapy_cols, names(tbl))
if (nrow(tbl) == 0L) {
  stop("the reference's antibiotic table has no rows; the earlier-shape fixture would render nothing.")
}
if (length(present_days_of_therapy) > 0L) {
  stop("the reference's antibiotic table carries days-of-therapy columns: ",
       paste(present_days_of_therapy, collapse = ", "),
       "; expected the earlier shape (no pooled_share, no n_receiving, no share quartiles).",
       " Is NEOIPC_SRC at tag v0.0.0.9008?")
}

fixtures_dir <- file.path(test_dir, "fixtures")
dir.create(fixtures_dir, showWarnings = FALSE, recursive = TRUE)
path <- file.path(fixtures_dir, "antibiotic-shape-reference-stored.json")
# serializeJSON returns one UTF-8 string whose newlines are LF; writeLines
# translates those to CRLF on Windows (it has no line-terminator argument that
# pins LF), so the bytes go to a binary connection, which leaves them LF on
# every platform.
text <- paste0(as.character(jsonlite::serializeJSON(ref_ds, pretty = TRUE)), "\n")
writeBin(charToRaw(enc2utf8(text)), path)
cat("wrote the earlier-shape stored reference fixture (",
    nrow(tbl), " rows ):\n  ", path, "\n", sep = "")
