#!/usr/bin/env Rscript

script_dir <- dirname(
  sub("--file=", "", grep("--file=", commandArgs(FALSE), value = TRUE)[1]))
source(file.path(script_dir, "..", "reports", "common", "parse-args.R"))
source(file.path(script_dir, "..", "reports", "common", "audit-withheld.R"))

# A rehearsal run of the withheld-figure audit. It reads, per edition, the
# published serialized dataset the render read and the unwithheld twin of the
# same calculation, and reports every withheld figure the printed figures
# give back exactly: first through the declared sum identities, whose every
# component must stand printed, and then — under its own status — through the
# coincidence of standing equal to another edition's figure at the same
# coordinate. Case-mix figures are compared bin by bin. A twin that does not
# match its published dataset aborts its edition rather than have its figures
# read as the edition's true values. Recoveries are the principal
# investigator's decision; the audit only reports them.

print_usage <- function() {
  cat(
    "Usage: Rscript --vanilla scripts/Audit-WithheldRecoveries.R [options]\n\n",
    "Audit the rehearsal's datasets for withheld figures the printed\n",
    "figures give back exactly. Reads datasets as the renders read them\n",
    "(jsonlite serialized JSON); never calls DHIS2.\n\n",
    "Options:\n",
    "  --edition <name>=<published.json>[,<twin.json>]\n",
    "      One rehearsal edition, repeatable; a name given twice is\n",
    "      refused. The published file is the dataset the render read;\n",
    "      the twin is the same calculation without withholding, which\n",
    "      the published file's withheld marks are measured against. The\n",
    "      first comma after the name separates the published path from\n",
    "      the twin path, so a published path carries no comma; a twin\n",
    "      path keeps any it holds. An edition without a twin is\n",
    "      reported as no-unwithheld-twin wherever it withholds. A twin\n",
    "      that does not match its published dataset aborts the audit of\n",
    "      that edition, naming the mismatches.\n",
    "  --identities <file.R>\n",
    "      An R file assigning `audit_identities`, the declared sum\n",
    "      identities (see the repository's example identity file). An\n",
    "      identity whose components are not all printed never fires.\n",
    "  --output <file.csv>\n",
    "      Write the findings table to this file (LF, UTF-8, no BOM).\n",
    "  --no-printed-equal\n",
    "      Skip the printed-equal section, listing only the arithmetic\n",
    "      recoveries.\n",
    "  --help, -h\n",
    "      Show this help.\n",
    sep = ""
  )
}

load_dataset_json <- function(path) {
  if (!file.exists(path)) {
    rlang::abort(sprintf("The file '%s' does not exist.", path))
  }
  jsonlite::unserializeJSON(readChar(path, file.info(path)$size))
}

long_map <- list("identities" = "identities", "output" = "output",
                 "no-printed-equal" = "noPrintedEqual")
short_map <- list(h = "help")

raw_args <- commandArgs(trailingOnly = TRUE)
split <- audit_split_edition_args(raw_args)
edition_specs <- split$editions

args <- parse_args(split$rest, long_map = long_map, short_map = short_map)

if (isTRUE(args$help) || length(edition_specs) == 0L) {
  print_usage()
  quit(status = if (length(edition_specs) == 0L && !isTRUE(args$help))
    2L else 0L)
}

identity_file <- as_null(args$identities)
audit_identities <- list()
if (!is.null(identity_file)) {
  env <- new.env(parent = baseenv())
  source(identity_file, local = env)
  audit_identities <- get0("audit_identities", envir = env,
                           ifnotfound = list())
  if (is.null(audit_identities)) audit_identities <- list()
}

specs <- lapply(edition_specs, audit_parse_edition_spec)
audit_check_edition_names(vapply(specs, function(spec) spec$name,
                                 character(1)))

declarations <- audit_engine_declarations()

# The datasets answer before the identities do: each edition's index is
# read and validated, and the twin pairing guard answers its pair, before
# any identity is weighed — a twin from another calculation must not be
# blamed on the identity file by a later check.
editions <- list()
for (spec in specs) {
  published <- load_dataset_json(spec$published)
  index <- audit_validate_index(published$withheld)
  twin <- if (!is.null(spec$twin)) load_dataset_json(spec$twin) else NULL
  if (!is.null(twin)) {
    mismatches <- audit_twin_mismatches(published, twin)
    if (length(mismatches) > 0L) {
      audit_abort_twin_mismatch(list(name = spec$name), mismatches)
    }
  }
  editions[[spec$name]] <- list(
    name = spec$name, published = published, twin = twin, index = index)
}

# The identities run through the same reading `audit_recoveries()` applies,
# after the NULL filter, so a malformed identity gets its refusal here
# rather than reaching the edition and target checks.
audit_identities <- audit_identities[!vapply(audit_identities, is.null,
                                             logical(1))]
audit_identities <- audit_normalize_identities(audit_identities)
audit_validate_identities(audit_identities)

audit_check_identity_editions(editions, audit_identities)
audit_check_identity_targets(
  editions, audit_identities,
  slot_keys = declarations$slot_keys,
  layout_columns = declarations$layout_columns,
  figure_axis_pieces = declarations$figure_axis_pieces)

findings <- audit_recoveries(
  editions, audit_identities,
  slot_keys = declarations$slot_keys,
  layout_columns = declarations$layout_columns,
  figure_axis_pieces = declarations$figure_axis_pieces,
  printed_equal = !isTRUE(args$noPrintedEqual))

if (nrow(findings) == 0L) {
  cat("No withheld coordinates were found in the given datasets.\n")
} else {
  cat("Withheld-figure audit:\n")
  for (edition_name in names(editions)) {
    rows <- findings[findings$edition == edition_name, ]
    if (nrow(rows) == 0L) {
      cat(sprintf("  %s: no withheld coordinates\n", edition_name))
      next
    }
    statuses <- table(rows$status)
    cat(sprintf(
      "  %s: %d withheld figures; %s\n",
      edition_name, nrow(rows),
      paste(sprintf("%s %d", names(statuses), as.integer(statuses)),
            collapse = ", ")))
  }
  recovered <- findings[findings$status == "recovered", ]
  if (nrow(recovered) > 0L) {
    cat("\nRecovered figures — the principal investigator decides:\n")
    for (row_number in seq_len(nrow(recovered))) {
      cat(sprintf("  %s %s %s: %s = %s (%s)\n",
                  recovered$edition[[row_number]],
                  recovered$table[[row_number]],
                  recovered$measure[[row_number]],
                  format(recovered$true_value[[row_number]]),
                  recovered$given_by[[row_number]],
                  recovered$identity[[row_number]]))
    }
  }
  printed_equal <- findings[findings$status == "printed-equal", ]
  if (nrow(printed_equal) > 0L) {
    cat("\nPrinted-equal candidates — equal, but no arithmetic hands them back:\n")
    for (row_number in seq_len(nrow(printed_equal))) {
      cat(sprintf("  %s %s %s: %s equals %s\n",
                  printed_equal$edition[[row_number]],
                  printed_equal$table[[row_number]],
                  printed_equal$measure[[row_number]],
                  format(printed_equal$true_value[[row_number]]),
                  printed_equal$given_by[[row_number]]))
    }
  }
}

output_file <- as_null(args$output)
if (!is.null(output_file)) {
  audit_write_csv(findings, output_file)
  cat(sprintf("Findings written to: %s\n", output_file))
}

# The audit only reports; whether a recovery may be made is the principal
# investigator's decision, so the exit code carries no verdict.
quit(status = 0L)
