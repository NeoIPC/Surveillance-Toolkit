#!/usr/bin/env Rscript
# generate-stored-department.R
#
# Regenerates the department's dataset that an earlier release of neoipcr stored,
# with infections whose infectious agents are resistant: the Partner Report's
# tables of infectious agents, of resistant infections, and of resistance rates
# print rows from it only where a department has some. A Partner Report is built
# from such a file alone, beside a present reference, and beside one that an
# earlier release stored as well.
# NEOIPC-PERMANENT(dataset-format): a stored dataset holds its shape forever,
# however new the release that joins it.
#
# It reads the last neoipcr release that writes this shape, tag v0.0.0.9008, by
# the tag's own route: its test helper make_calc_test_ds() builds the dataset
# that the tag's tests pass to calculate_department_data(). Its two infections
# get infectious agents whose resistance the tables count, Klebsiella pneumoniae
# (3rd generation cephalosporins) and Staphylococcus aureus (methicillin).
#
# Run from anywhere; it locates this report tree relative to itself:
#   NEOIPC_SRC=<neoipcr checkout at tag v0.0.0.9008> Rscript --vanilla \
#     reports/tests/tools/generate-stored-department.R
#
# There is no default for NEOIPC_SRC, since no other fixture's checkout is at
# that tag. It reads neoipcr only to run its calculations, never to change it.
#
# Author: NeoIPC

stopifnot(requireNamespace("jsonlite", quietly = TRUE))

this_file <- normalizePath(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1]))
path <- file.path(dirname(dirname(this_file)), "fixtures", "stored-department.json")

neoipcr_src <- Sys.getenv("NEOIPC_SRC")
if (!nzchar(neoipcr_src) || !dir.exists(file.path(neoipcr_src, "R"))) {
  stop("set NEOIPC_SRC to a neoipcr checkout at tag v0.0.0.9008 (with an R/ directory).")
}
suppressWarnings({
  setwd(neoipcr_src)
  suppressMessages(pkgload::load_all(neoipcr_src, helpers = TRUE, quiet = TRUE))
})

ds <- make_calc_test_ds()
findings <- ds$infectiousAgentFindings
stopifnot(nrow(findings) == 2L)
taxonomy <- get_pathogen_taxonomy()
key_of <- function(name) taxonomy$input_id[match(name, taxonomy$input_name)]
findings$pathogen_key <- as.integer(c(key_of("Klebsiella pneumoniae"),
                                      key_of("Staphylococcus aureus")))
findings[["3gcr"]][] <- c("yes", NA)
findings[["car"]][] <- c("no", NA)
findings[["cor"]][] <- NA
findings[["mrsa"]][] <- c(NA, "yes")
findings[["vre"]][] <- NA
ds$infectiousAgentFindings <- findings

department <- calculate_department_data(ds, use_cache = FALSE)
stopifnot(inherits(department, "neoipcr_rep_ds"))

# What the tests need of the file, so that a checkout of another release fails
# here: the columns of the earlier shape, and rows to print in each table.
for (slot in c("infectious_agent_detection_rate_per_agent_table",
               "abr_infection_rate_table", "organism_resistance_rate_table")) {
  table <- department[[slot]]
  if (!all(c("taxon", ".ontology_path") %in% names(table)) ||
      "node_id" %in% names(table) || sum(table$n) == 0L) {
    stop("the table `", slot, "` has not the earlier shape, or no infection. ",
         "Is NEOIPC_SRC at tag v0.0.0.9008?")
  }
}

# serializeJSON returns one UTF-8 string whose newlines are LF; writeLines
# translates those to CRLF on Windows, so the bytes go to a file as they are.
text <- paste0(as.character(jsonlite::serializeJSON(department, pretty = TRUE)), "\n")
writeBin(charToRaw(enc2utf8(text)), path)
cat("wrote the stored department's dataset:\n  ", path, "\n", sep = "")
