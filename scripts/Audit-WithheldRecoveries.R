#!/usr/bin/env Rscript

script_dir <- dirname(
  sub("--file=", "", grep("--file=", commandArgs(FALSE), value = TRUE)[1]))
source(file.path(script_dir, "..", "reports", "common", "parse-args.R"))
source(file.path(script_dir, "..", "reports", "common", "audit-withheld.R"))

# A rehearsal run of the withheld-figure audit. It reads, per edition, the
# published serialized dataset the render read and the unwithheld twin of the
# same calculation — the same build with no cell withheld, which a file that
# carries withheld marks of its own cannot be — and reports every withheld
# figure the printed figures
# give back exactly: first through the declared sum identities, whose every
# component must stand printed, and then — under its own status — through the
# coincidence of standing equal to another edition's figure at the same
# coordinate. Each identity reads one printed total less its printed
# components; a recovery that would add two printed figures, one drawn from
# two divisions combined, is beyond this form. Case-mix figures are compared
# bin by bin. An edition whose
# files cannot be read, whose published file holds a malformed withheld
# index, or whose twin does not match its published dataset, is reported
# unusable — by name and file, with what the reading refused — and dropped, rather than have its figures read
# as true values or the refusal end the run: the other editions keep their
# findings, and a run with an unusable edition ends non-zero. Recoveries are
# the principal investigator's decision; the audit only reports them.

print_usage <- function() {
  cat(
    "Usage: Rscript --vanilla scripts/Audit-WithheldRecoveries.R [options]\n\n",
    "Audit the rehearsal's datasets for withheld figures the printed\n",
    "figures give back exactly. Reads datasets as the renders read them\n",
    "(jsonlite serialized JSON); never calls DHIS2.\n\n",
    "Options:\n",
    "  --edition <name>=<published.json>[,<twin.json>]\n",
    "  --edition=<name>=<published.json>[,<twin.json>]\n",
    "      One rehearsal edition, repeatable; a name given twice is\n",
    "      refused. The published file is the dataset the render read;\n",
    "      the twin is the same calculation without withholding, which\n",
    "      the published file's withheld marks are measured against — a\n",
    "      twin that carries withheld marks of its own is refused, as\n",
    "      marks would answer every true value as missing and such a\n",
    "      file is no unwithheld calculation. The\n",
    "      first comma after the name separates the published path from\n",
    "      the twin path, so a published path carries no comma; a twin\n",
    "      path keeps any it holds. An edition without a twin is\n",
    "      reported as no-unwithheld-twin wherever it withholds. A\n",
    "      published file or twin that cannot be read, a twin that does\n",
    "      not match its published dataset, or a published file whose\n",
    "      withheld index is malformed, reports that edition as\n",
    "      unusable, naming the edition, the file and what was refused;\n",
    "      the other editions are audited as before and the run ends\n",
    "      with a non-zero status.\n",
    "  --identities <file.R>\n",
    "      An R file assigning `audit_identities`, the declared sum\n",
    "      identities (see the repository's example identity file). An\n",
    "      identity whose components are not all printed never fires.\n",
    "      Each identity reads one printed total less its printed\n",
    "      components: a recovery that would add two printed figures —\n",
    "      one drawn from two divisions combined — is beyond this form.\n",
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

# One dataset read, each failure named by its own path: jsonlite's parse
# errors name no file, so the reading names it — the published and the twin
# file apart, that a broken twin is never blamed on the published file.
load_dataset_json_named <- function(path, what) {
  tryCatch(
    load_dataset_json(path),
    error = function(cnd) {
      rlang::abort(
        sprintf("its %s file '%s' was refused: %s",
                what, path, conditionMessage(cnd)),
        class = "audit_named_file_refusal")
    })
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
# blamed on the identity file by a later check. The published and the twin
# file are read apart, each refusal naming its own file; any other refusal
# here names the edition and its published file. Either way it ends that
# edition's audit alone: it joins the findings as one `unusable-edition` row
# and the run ends non-zero, while the editions that read stay in every
# later step.
editions <- list()
unusable <- list()
for (spec in specs) {
  edition <- NULL
  reason <- NULL
  tryCatch({
    published <- load_dataset_json_named(spec$published, "published")
    index <- audit_validate_index(published$withheld)
    twin <- if (!is.null(spec$twin)) {
      load_dataset_json_named(spec$twin, "twin")
    } else {
      NULL
    }
    if (!is.null(twin)) {
      mismatches <- audit_twin_mismatches(published, twin)
      if (length(mismatches) > 0L) {
        audit_abort_twin_mismatch(list(name = spec$name), mismatches)
      }
    }
    edition <- list(name = spec$name, published = published, twin = twin,
                    index = index)
  }, audit_named_file_refusal = function(cnd) {
    reason <<- sprintf("edition '%s': %s", spec$name, conditionMessage(cnd))
  }, error = function(cnd) {
    reason <<- sprintf("edition '%s' (published file '%s'): %s",
                       spec$name, spec$published, conditionMessage(cnd))
  })
  if (is.null(edition)) {
    unusable[[spec$name]] <- reason
  } else {
    editions[[spec$name]] <- edition
  }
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

# An unusable edition is absent from the audit, so it reports itself as one
# row naming what refused it — the findings file then holds every edition
# the run was given, usable or not.
for (edition_name in names(unusable)) {
  findings <- rbind(findings, data.frame(
    edition = edition_name, cell = NA_integer_,
    table = NA_character_, part = NA_character_,
    coordinate = NA_character_, measure = NA_character_,
    piece = NA_character_, row = NA_character_,
    true_value = NA_real_, status = "unusable-edition",
    identity = NA_character_, candidate = NA_real_,
    given_by = unusable[[edition_name]], stringsAsFactors = FALSE))
}

if (nrow(findings) == 0L) {
  cat("No withheld coordinates were found in the given datasets.\n")
} else {
  cat("Withheld-figure audit:\n")
  for (edition_name in names(unusable)) {
    cat(sprintf("  %s\n", unusable[[edition_name]]))
  }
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
# investigator's decision, so the exit code carries no verdict. It does
# carry the run's own integrity: an edition that could not be audited ends
# the run non-zero, so a partial audit never reads as a clean one.
quit(status = if (length(unusable) > 0L) 1L else 0L)
