#!/usr/bin/env Rscript

script_dir <- dirname(
  sub("--file=", "", grep("--file=", commandArgs(FALSE), value = TRUE)[1]))
source(file.path(script_dir, "..", "reports", "common", "parse-args.R"))
source(file.path(script_dir, "..", "reports", "common", "audit-withheld.R"))

# A rehearsal run of the withheld-figure audit. It reads, per edition, the
# published serialized dataset the render read and the unwithheld twin of the
# same calculation, which `calculate_unwithheld_reference_data()` returns and
# stamps, and reports every withheld figure the printed figures give back
# exactly: first through the declared sum identities, whose every component
# must stand printed, and then — under its own status — through the
# coincidence of standing equal to another edition's figure at the same
# coordinate. The head of `audit-identities.R`, the list for the Reference
# Reports, says how an identity is
# written. Case-mix figures are compared bin by bin. The twin withholds what
# the calculation itself does, whatever the edition, so the audit has no true
# value for these: it counts them as not checked, and names an edition of
# which it could check none. A figure that no identity
# stands for is counted apart from one that an
# identity does not give back, since nothing was asked about it: the audit
# checks the arithmetic it was given and is no proof that nothing can be
# worked out, which its output says with the number of figures it did not
# weigh, the number of identities that had nothing to check, and the number of
# those that give their figure in the twins. An edition whose files cannot be
# read, whose published file holds a malformed withheld
# index or still holds a figure that it withholds, or whose twin does not
# match its published dataset, is reported
# unusable — by name and file, with what the reading refused — and dropped, rather than have its figures read
# as true values or the refusal end the run: the other editions keep their
# findings, and a run with an unusable edition ends non-zero. Recoveries are
# the principal investigator's decision; the audit only reports them.

print_usage <- function() {
  cat(
    "Usage: Rscript --vanilla scripts/Audit-WithheldRecoveries.R [options]\n\n",
    "Audit the rehearsal's datasets for withheld figures the printed\n",
    "figures give back exactly. Checks the arithmetic of the identities it\n",
    "is given and is no proof that nothing can be worked out. Reads\n",
    "datasets as the renders read them (jsonlite serialized JSON); never\n",
    "calls DHIS2.\n\n",
    "Options:\n",
    "  --edition <name>=<published.json>[,<twin.json>]\n",
    "  --edition=<name>=<published.json>[,<twin.json>]\n",
    "      One rehearsal edition, repeatable; a name given twice is\n",
    "      refused. The published file is the dataset the render read;\n",
    "      the twin is what neoipcr's\n",
    "      calculate_unwithheld_reference_data() returns for the same\n",
    "      import and edition, which the published file's withheld marks\n",
    "      are measured against — a twin that carries withheld marks is\n",
    "      refused without that function's stamp, or where the published\n",
    "      dataset does not withhold the same. What both withhold is\n",
    "      counted as not checked. The\n",
    "      first comma after the name separates the published path from\n",
    "      the twin path, so a published path carries no comma; a twin\n",
    "      path keeps any it holds. An edition without a twin is\n",
    "      reported as no-unwithheld-twin wherever it withholds. A\n",
    "      published file or twin that cannot be read, a twin that does\n",
    "      not match its published dataset, or a published file whose\n",
    "      withheld index is malformed or that still holds a figure its\n",
    "      index withholds, reports that edition as\n",
    "      unusable, naming the edition, the file and what was refused;\n",
    "      the other editions are audited as before and the run ends\n",
    "      with a non-zero status.\n",
    "  --identities <file.R>\n",
    "      An R file assigning `audit_identities`, the declared sum\n",
    "      identities. The list for the Reference Reports is\n",
    "      scripts/audit-identities.R. An identity whose components are\n",
    "      not all printed never fires. A file that assigns no list, or\n",
    "      an empty one, is refused. Without the option, no arithmetic\n",
    "      is checked.\n",
    "  --output <file.csv>\n",
    "      Write the findings table to this file (LF, UTF-8, no BOM),\n",
    "      and the answers of the identities beside it, to the same\n",
    "      name with .identities.csv at its end.\n",
    "  --no-printed-equal\n",
    "      Skip the printed-equal section, listing only the arithmetic\n",
    "      recoveries.\n",
    "  --help, -h\n",
    "      Show this help.\n\n",
    "What the findings mean:\n",
    paste0(audit_status_lines(), "\n"),
    "\nExit codes:\n",
    "  0  The audit ran. Read its output: it ends so with recovered\n",
    "     figures as well, and where it says LOOK because identities\n",
    "     give an unexpected figure, since a single record that a\n",
    "     validation exception let through causes that.\n",
    "  1  An edition was unusable, or the run was refused.\n",
    "  2  No edition was given.\n",
    "  3  The audit did not check the arithmetic that it was given: the\n",
    "     list has no identity for an edition, none of an edition's\n",
    "     could be asked, or one names a table that its dataset does\n",
    "     not hold.\n",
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
audit_identities <- if (is.null(identity_file)) list() else
  audit_read_identities(identity_file)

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
    read <- list(name = spec$name, published = published, twin = twin,
                 index = index)
    audit_check_edition(read, declarations$slot_keys,
                        declarations$layout_columns,
                        declarations$figure_axis_pieces)
    edition <- read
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

# The identities run through the same reading `audit_recoveries()` applies, so a
# malformed identity gets its refusal here rather than reaching the edition and
# target checks.
audit_identities <- audit_normalize_identities(audit_identities)
audit_validate_identities(audit_identities)

audit_check_identity_editions(editions, audit_identities)
# The warnings on the identities are taken into the output: R would print the
# one on those with nothing to check ahead of it, and of more than 10 on missing
# rows their number alone.
missing_rows <- character()
withCallingHandlers(
  audit_check_identity_targets(
    editions, audit_identities,
    slot_keys = declarations$slot_keys,
    layout_columns = declarations$layout_columns,
    figure_axis_pieces = declarations$figure_axis_pieces),
  audit_identity_row_absent = function(cnd) {
    missing_rows <<- c(missing_rows, conditionMessage(cnd))
    invokeRestart("muffleWarning")
  })
unused <- NULL
findings <- withCallingHandlers(
  audit_recoveries(
    editions, audit_identities,
    slot_keys = declarations$slot_keys,
    layout_columns = declarations$layout_columns,
    figure_axis_pieces = declarations$figure_axis_pieces,
    printed_equal = !isTRUE(args$noPrintedEqual)),
  audit_identity_unused = function(cnd) {
    unused <<- cnd
    invokeRestart("muffleWarning")
  })
answers <- audit_identity_answers(
  editions, audit_identities,
  slot_keys = declarations$slot_keys,
  layout_columns = declarations$layout_columns,
  figure_axis_pieces = declarations$figure_axis_pieces)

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
  cat("What this means:\n",
      paste0(audit_status_lines(unique(findings$status)), "\n"), sep = "")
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
  withheld <- !findings$status %in% c("rounded", "unusable-edition")
  # An identity weighs a figure only where the figures it calculates with are
  # printed, and then leaves the value it gives.
  weighed <- withheld & findings$status != "not-checked" &
    !is.na(findings$candidate)
  cat(sprintf(
    paste0("\nThis audit checks the arithmetic it was given and is no proof ",
           "that nothing can be\nworked out. It weighed %d of the %d withheld ",
           "figures against an identity, and %d not.\n"),
    sum(weighed), sum(withheld), sum(withheld & !weighed)))
  unchecked <- Filter(function(edition_name) {
    rows <- withheld & findings$edition == edition_name
    any(rows) && all(findings$status[rows] == "not-checked")
  }, names(editions))
  if (length(unchecked) > 0L) {
    cat(sprintf(
      paste0("For %s, the twin withholds all that the published dataset does, ",
             "so the audit has\nno true value there and cannot confirm a ",
             "recovery.\n"),
      paste(unchecked, collapse = ", ")))
  }
  rounded <- findings[findings$status == "rounded", ]
  if (nrow(rounded) > 0L) {
    cat("\nPublished at 1 decimal, since the figure in full would tell more:\n")
    for (row_number in seq_len(nrow(rounded))) {
      cat(sprintf("  %s %s %s: %s for %s\n",
                  rounded$edition[[row_number]],
                  rounded$table[[row_number]],
                  rounded$row[[row_number]],
                  format(rounded$candidate[[row_number]]),
                  format(rounded$true_value[[row_number]], digits = 7)))
    }
  }
  not_checked <- findings[findings$status == "not-checked", ]
  if (nrow(not_checked) > 0L) {
    cat(sprintf(
      paste0("\nNot checked: %d withheld figures, tables, or rows that the ",
             "twin withholds as well,\nso that their true values are not ",
             "known here.\n"),
      nrow(not_checked)))
    reached <- not_checked[!is.na(not_checked$identity), ]
    if (nrow(reached) > 0L) {
      cat("Printed figures yield a value for these of them:\n")
    }
    for (row_number in seq_len(nrow(reached))) {
      cat(sprintf("  %s %s %s: %s from %s (%s)\n",
                  reached$edition[[row_number]],
                  reached$table[[row_number]],
                  reached$measure[[row_number]],
                  format(reached$candidate[[row_number]]),
                  reached$given_by[[row_number]],
                  reached$identity[[row_number]]))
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

# Whether the identities fit these datasets, whatever they withhold, and what
# they did in this run.
unasked <- list()
use <- character()
if (length(answers) == 0L) {
  cat("\nNo identities were given, so no arithmetic was checked.\n")
} else {
  unasked <- audit_unasked_editions(names(editions), audit_identities, answers)
  use <- audit_identity_use(
    editions, audit_identities, unused$unused, unused$unknown,
    slot_keys = declarations$slot_keys,
    layout_columns = declarations$layout_columns,
    figure_axis_pieces = declarations$figure_axis_pieces)
  cat(sprintf(
    paste0("\nThe identities: %d of %d give their figure, read from the ",
           "unwithheld twins, or from\nthe published dataset of an edition ",
           "without one.\n"),
    sum(answers == "holds"), length(answers)))
  print_names <- function(chosen, text) {
    if (any(chosen)) {
      cat(sprintf(text, sum(chosen)), ":\n",
          sprintf("  %s\n", names(answers)[chosen]), sep = "")
    }
  }
  unexpected <- audit_unexpected_answers(audit_identities, answers)
  print_names(answers %in% c("higher", "lower") & !unexpected,
              paste("%d give another figure, since they hold for some sets of",
                    "records only, and so recover nothing. This is usual;",
                    "nothing to do, although a list that no longer fits could",
                    "look the same here"))
  print_names(unexpected,
              paste("LOOK: %d give another figure, which no record that passes",
                    "the validation causes. Compare them with the build's list",
                    "of validation exceptions. If none of these explains it,",
                    "correct the list of identities before you rely on this",
                    "audit"))
  print_names(answers == "no-table",
              paste("LOOK: %d name a table that the dataset of their edition",
                    "does not hold. Correct the list of identities, or build",
                    "the dataset again, and run the audit again"))
  # A report that the run lacks is the caller's to give; a figure withheld in
  # every file is not.
  lacks_edition <- vapply(audit_identities, function(identity) {
    named <- vapply(c(list(identity$target, identity$total),
                      identity$components),
                    function(spec) spec$edition, character(1))
    !all(named %in% names(editions))
  }, logical(1))
  print_names(answers == "not-known" & !lacks_edition,
              paste("%d could not be asked, since a figure that they need is",
                    "withheld in every file given for its edition. This is",
                    "usual; nothing to do where that edition has its twin"))
  print_names(answers == "not-known" & lacks_edition,
              paste("%d could not be asked, since they name an edition that the",
                    "run does not have. Give all reports of the build, under",
                    "the names that the list uses"))
  print_use <- function(chosen, text) {
    if (any(use == chosen)) {
      cat(sprintf("%d of the %d identities %s\n", sum(use == chosen),
                  length(use), text))
    }
  }
  print_use("weighed", paste("weighed a withheld figure; the findings above",
                             "say with what result."))
  print_use("not-printed",
            paste("stand for a withheld figure and weighed nothing, since a",
                  "figure that they need is not printed either. This is usual;",
                  "nothing to do."))
  to_do <- c(
    unused = "This is usual; nothing to do.",
    unknown = paste("Give these editions with their twins, or count them as",
                    "not audited."))
  cat(sprintf("%s. %s\n", unused$texts, to_do[names(unused$texts)]), sep = "")
  if (length(missing_rows) > 0L) {
    cat(sprintf(paste("%d warnings on rows that a table does not hold. Correct",
                      "the list of identities where a key is mistyped:\n"),
                length(missing_rows)),
        sprintf("  %s\n", missing_rows), sep = "")
  }
}
if (length(unasked$none) > 0L) {
  cat(sprintf(
    paste0("LOOK: No identity of the list is for %s, so that the audit checked ",
           "no arithmetic\nthere. Compare the names given in --edition with ",
           "those in the list.\n"),
    paste(unasked$none, collapse = ", ")))
}
if (length(unasked$unasked) > 0L) {
  cat(sprintf(
    paste0("LOOK: None of the identities of %s could be asked, so that the ",
           "audit checked no\narithmetic there. Give all reports of the build, ",
           "each with its twin.\n"),
    paste(unasked$unasked, collapse = ", ")))
}

output_file <- as_null(args$output)
if (!is.null(output_file)) {
  audit_write_csv(findings, output_file)
  cat(sprintf("Findings written to: %s\n", output_file))
  answers_file <- paste0(sub("[.]csv$", "", output_file), ".identities.csv")
  audit_write_csv(audit_identity_table(audit_identities, answers, use),
                  answers_file)
  cat(sprintf("Answers of the identities written to: %s\n", answers_file))
}

# The audit only reports; whether a recovery may be made is the principal
# investigator's decision, so the exit code carries no verdict. It does
# carry the run's own integrity: a run in which an edition could not be
# audited, no identity could be asked of an edition, or an identity names a
# table that its dataset does not hold, ends non-zero, so that it never reads as
# a clean one. An identity that gives an unexpected figure does not change the
# code, since a single record that an exception let through causes it.
quit(status = if (length(unusable) > 0L) 1L else
  if (length(unlist(unasked)) > 0L || any(answers == "no-table")) 3L else 0L)
