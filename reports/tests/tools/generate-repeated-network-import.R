#!/usr/bin/env Rscript
# generate-repeated-network-import.R
#
# Regenerates reports/tests/fixtures/import-repeated-network.json, the raw import
# that the tests of the reports of a birth-weight class or gestational-age range
# calculate from. It holds neoipcr's own invented network, imported through the
# package from its recorded responses, with each department three times, so that
# its 15 departments fill the published classes and ranges: some figures of such
# a report are printed, and some are withheld. Nothing in it comes from a patient.
#
# Run from anywhere; it locates this report tree relative to itself:
#   NEOIPC_SRC=<neoipcr checkout> Rscript --vanilla \
#     reports/tests/tools/generate-repeated-network-import.R
#
# It needs a checkout of neoipcr sitting exactly at the commit named in
# reports/tests/fixtures/neoipcr-commit, with a clean tree, which the generator
# requires. There is no default for NEOIPC_SRC: it would name a path that does
# not exist outside one machine. The checkout is only read.
#
# Author: NeoIPC

this_file <- normalizePath(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1]))
tool_dir <- dirname(this_file)
test_dir <- dirname(tool_dir)

neoipcr_src <- Sys.getenv("NEOIPC_SRC")
if (nzchar(neoipcr_src)) {
  # One canonical path, since the working directory changes below.
  neoipcr_src <- normalizePath(neoipcr_src, mustWork = FALSE)
}
if (!nzchar(neoipcr_src) || !dir.exists(file.path(neoipcr_src, "R"))) {
  rlang::abort(paste0("set NEOIPC_SRC to a neoipcr checkout with an R/ ",
                      "directory, checked out at the commit named in ",
                      "reports/tests/fixtures/neoipcr-commit."))
}
source(file.path(tool_dir, "fixture-commit-check.R"))
require_fixture_commit(neoipcr_src,
                       file.path(test_dir, "fixtures", "neoipcr-commit"),
                       "reports/tests/fixtures")

# The import's helpers read the recorded responses relative to the package's
# test directory, and mock the requests only under testthat.
Sys.setenv(TESTTHAT = "true")
setwd(file.path(neoipcr_src, "tests", "testthat"))
suppressMessages(pkgload::load_all(neoipcr_src, quiet = TRUE))
import <- repeat_departments(import_tier(tier_opts("full"), tier_fixtures()), 3L)

out <- file.path(test_dir, "fixtures", "import-repeated-network.json")
text <- paste0(jsonlite::serializeJSON(import), "\n")
con <- file(out, open = "wb")
writeBin(charToRaw(enc2utf8(text)), con)
close(con)
cat("Wrote", basename(out), "with", nchar(text), "characters\n")
