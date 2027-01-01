#!/usr/bin/env Rscript

isQuietStartup <- function() {
  args <- commandArgs(trailingOnly = TRUE)
  any(args %in% c("--quiet", "-q"))
}

script_dir <- dirname(
  sub("--file=", "", grep("--file=", commandArgs(FALSE), value = TRUE)[1]))
suppressPackageStartupMessages({
  source(file.path(script_dir, "../common/load-neoipcr.R"))
  load_neoipcr()
  source(file.path(script_dir, "../common/parse-args.R"))
  source(file.path(script_dir, "../common/reference-editions.R"))
  source(file.path(script_dir, "../common/logging.R"))
  source(file.path(script_dir, "../common/helpers.R"))
  library(jsonlite)
})

printUsage <- function() {
  cat(
    "Usage: Rscript --vanilla ",
    "reports/Reference-Report/Generate-ReferenceData.R [options]\n\n",
    "Options (same as Reference Report):\n",
    "  --file, -f <path>                    Output JSON file path\n",
    "                                       (stdout if omitted)\n",
    "  --reportingPeriodFrom, -s <date>     YYYY-MM-DD\n",
    "  --reportingPeriodTo, -e <date>       YYYY-MM-DD\n",
    "  --birthWeightFrom, -w <number>       Minimal included birth weight\n",
    "  --birthWeightTo, -W <number>         Maximal included birth weight\n",
    "  --gestationWeeksFrom, -g <number>    Minimal included gestational age\n",
    "  --gestationWeeksTo, -G <number>      Maximal included gestational age\n",
    "                                       These four narrow the calculation, not\n",
    "                                       the import, which reads every patient.\n",
    "                                       Only for the bounds of a published edition\n",
    "                                       does the dataset withhold what the other\n",
    "                                       reports would give back; do not publish\n",
    "                                       one with other bounds.\n",
    "  --reportingCountries, -c <list>      Comma-separated ISO codes\n",
    "  --departmentFilter, -d <list>        Comma-separated department codes\n",
    "  --includeTestUnits, -t               Include test departments\n",
    "  --includeNonCorePatients, -n         Include non-core patients\n",
    "  --validationExceptionFile, -v <path> Input CSV file path\n",
    "  --backup-dataset, -B <path>          Encrypted JSON backup, a new .7z file\n",
    "                                       under the password in\n",
    "                                       NEOIPC_BACKUP_PASSWORD. It names the\n",
    "                                       departments of a --departmentFilter.\n",
    "  --edition <slug>=<path>              Calculate one edition of a set from the\n",
    "                                       whole-range import and write its dataset\n",
    "                                       to <path>; repeat once per edition\n",
    "                                       (", paste(reference_edition_slugs(), collapse = ", "), ").\n",
    "                                       Not combined with --file or the birth\n",
    "                                       weight and gestational age bounds.\n",
    "  --unwithheld-twin <slug>=<path>      Beside an --edition of the same slug, write\n",
    "                                       the same calculation without withholding,\n",
    "                                       which only the audit reads; it is never\n",
    "                                       published or uploaded. Repeat per edition.\n",
    "  --quiet, -q                          Suppress non-critical output\n",
    "  --verbose, -V                        Verbose output\n",
    "  --debug, -D                          Debug output\n",
    "  --help, -h                           Show this help\n\n",
    "Connection settings:\n",
    "  --scheme <scheme>                    URL scheme (default: https)\n",
    "  --host <hostname>                    DHIS2 hostname\n",
    "  --port <port>                        DHIS2 port\n",
    "  --path <path>                        API base path\n",
    sep = ""
  )
}

long_map <- list(
  "backup-dataset" = "backupDataset",
  "host" = "hostname"
)

short_map <- list(
  f = "file",
  s = "reportingPeriodFrom",
  e = "reportingPeriodTo",
  w = "birthWeightFrom",
  W = "birthWeightTo",
  g = "gestationWeeksFrom",
  G = "gestationWeeksTo",
  c = "reportingCountries",
  d = "departmentFilter",
  t = "includeTestUnits",
  n = "includeNonCorePatients",
  v = "validationExceptionFile",
  B = "backupDataset",
  q = "quiet",
  V = "verbose",
  D = "debug",
  h = "help"
)

getDatasetOptions <- function(
  reportingPeriodFrom,
  reportingPeriodTo,
  reportingCountries,
  departmentFilter,
  includeTestUnits,
  includeNonCorePatients,
  validationExceptionFile
) {
  # The defaults bound an open side, so the pair's order is checked once
  # they stand: a reportingPeriodTo before the default start would else
  # build an empty reference dataset in silence.
  surveillance_end_from <- if (is.null(reportingPeriodFrom)) {
    as.Date("2024-01-01")
  } else {
    as.Date(reportingPeriodFrom)
  }
  surveillance_end_to <- if (is.null(reportingPeriodTo)) {
    Sys.Date()
  } else {
    as.Date(reportingPeriodTo)
  }
  refuse_reversed_dates(surveillance_end_from, surveillance_end_to,
                        "reportingPeriodFrom", "reportingPeriodTo")
  neoipcr::dhis2_dataset_options(
    include_country = "full",
    include_department = "pseudo",
    include_world_bank_class = "full",
    include_patient = "pseudo",
    patient_columns = c("birth_weight", "gestational_age"),
    include_enrollment = "pseudo",
    include_event = "pseudo",
    surveillance_end_from = surveillance_end_from,
    surveillance_end_to = surveillance_end_to,
    country_filter = reportingCountries,
    department_filter = departmentFilter,
    include_test_data = isTRUE(includeTestUnits),
    include_ineligible_patients = isTRUE(includeNonCorePatients),
    include_invalid_patients = if (is.null(validationExceptionFile)) FALSE else
      get_validation_exceptions(validationExceptionFile),
    # As `get_dataset_options()` in common/helpers.R, which says why.
    locale = "en"
  )
}

findSevenZip <- function() {
  sevenZip <- Sys.which("7z")
  if (is.na(sevenZip) || sevenZip == "") {
    if (.Platform$OS.type == "windows") {
      candidates <- c(
        file.path(
          Sys.getenv("ProgramFiles"),
          "7-Zip",
          "7z.exe"
        ),
        file.path(
          Sys.getenv("ProgramFiles(x86)"),
          "7-Zip",
          "7z.exe"
        )
      )
      candidates <- candidates[file.exists(candidates)]
      if (length(candidates) > 0) {
        sevenZip <- candidates[[1]]
      }
    }
  }
  if (is.na(sevenZip) || sevenZip == "") {
    rlang::abort("7z is required for --backup-dataset but was not found in PATH.")
  }
  sevenZip
}

# Some installations stand 7-Zip in a batch file. Such a file can only be
# started through cmd, and cmd reads a password with a percent sign, a
# quotation mark, a caret, or a line break, a path with two percent signs,
# and a backslash at the end otherwise than as typed. The refusals below and
# the quoting in backupReferenceDataset() are for that case alone; a real
# program is started directly, with no shell in between.
sevenZipStandsAsBatchFile <- function(sevenZip) {
  grepl("[.](cmd|bat)$", tolower(sevenZip))
}

# The import as the archive takes it, without what someone typed. Anything can
# stand in a description, a name included, and in a code or a gestational age
# that has not the form of one. No figure reads any of it: such a code of a
# procedure belongs to no group whatever it says, and a code of a substance that
# the option set lacks counts nowhere, so a fixed text stands for either, and the
# calculations take such an age for none. A procedure's code that has the form
# can still end in any text behind a `#`, and in capitals behind an `&`. The
# groups and the risk strata follow from its stems, which are all that stays.
withoutFreeText <- function(data) {
  has <- function(slot, columns) intersect(columns, names(data[[slot]]))
  for (column in has("surgeryData", c("procedure_description", "infection_signs"))) {
    data$surgeryData[[column]] <- rep(NA_character_, nrow(data$surgeryData))
  }
  for (column in has("surgeryData", c("main_procedure_code", "side_procedure_code_1",
                                      "side_procedure_code_2"))) {
    code <- data$surgeryData[[column]]
    code[!is.na(code) & !neoipcr::is_valid_ichi_code(code)] <- "no ICHI code"
    data$surgeryData[[column]] <- gsub("[&#][^/]*", "", code)
  }
  for (column in has("substanceDays", "substance_code")) {
    code <- data$substanceDays[[column]]
    known <- as.character(data$metadata$antimicrobialSubstances$code)
    code[!is.na(code) & !code %in% known] <- "no substance code"
    data$substanceDays[[column]] <- code
  }
  for (slot in c("patients", "editionClassValues")) {
    for (column in has(slot, "gest_age")) {
      age <- data[[slot]][[column]]
      age[!grepl("^[2-4][0-9][+][0-6]$", age)] <- NA_character_
      data[[slot]][[column]] <- age
    }
  }
  # A finding of the validation quotes what it objects to. Its rule and the keys
  # of its records say which finding it is.
  for (column in has("validationResults", "context")) {
    data$validationResults[[column]] <- lapply(
      data$validationResults[[column]],
      function(context) {
        for (name in names(context)[vapply(context, is.character, logical(1))]) {
          context[[name]] <- rep(NA_character_, length(context[[name]]))
        }
        context
      })
  }
  data
}

backupReferenceDataset <- function(data, backupPath, password, sevenZip) {
  json <- jsonlite::serializeJSON(
    withoutFreeText(data),
    pretty = FALSE
  )
  args <- c(
    "a",
    "-t7z",
    "-mx=9",
    "-m0=lzma2",
    "-ms=on",
    "-mhe=on",
    "-y",
    "-aoa",
    paste0("-p", password),
    backupPath,
    "-siReferenceData.json"
  )
  if (verbosity == "quiet") {
    args <- c(args, "-bso0", "-bse0", "-bd")
  }
  # The archive always reaches 7-Zip over a pipe the script writes itself; no
  # shell parses its bytes, so no time limit stands on the wait for the child:
  # a 7-Zip that works is given as long as it needs. cmd comes in only where
  # 7-Zip itself stands as a batch file, the one way such a file is started.
  # There every argument goes over cmd's parsing twice, into the batch file and
  # again from its %*; quoted, everything the refusals below leave stands that
  # course unchanged. A caret escape would survive the quotes and reach 7-Zip
  # as a literal caret, so the arguments are quoted and never escaped.
  if (sevenZipStandsAsBatchFile(sevenZip)) {
    command <- paste0(
      "\"", sevenZip, "\" ",
      paste(paste0("\"", args, "\""), collapse = " ")
    )
    child <- processx::process$new(
      "cmd.exe",
      c("/s", "/c", paste0("\"", command, "\"")),
      windows_verbatim_args = TRUE,
      stdin = "|",
      stdout = "",
      stderr = ""
    )
  } else {
    child <- processx::process$new(
      sevenZip,
      args,
      stdin = "|",
      stdout = "",
      stderr = ""
    )
  }
  # However this function ends, the child is ended with it: a 7-Zip that still
  # waits for input must not survive the script.
  on.exit(child$kill(), add = TRUE)
  # One call to write_input() hands over only what the pipe takes and returns
  # the bytes that were not written: on Linux the child's input is a socket
  # pair whose buffers hold only a few hundred thousand bytes, so a large
  # import always leaves a rest there, while Windows tends to take the whole
  # vector at once. The write therefore repeats with the rest. A call that
  # wrote nothing gives a live child a moment to take more; a dead one is
  # noticed at once, and the wait below reports its exit status.
  wrote <- TRUE
  rest <- charToRaw(json)
  while (length(rest) > 0L && wrote) {
    left <- tryCatch(
      child$write_input(rest),
      error = function(condition) {
        rest
      }
    )
    left <- if (is.null(left)) raw() else left
    if (length(left) == length(rest)) {
      if (child$is_alive()) {
        Sys.sleep(0.01)
      } else {
        wrote <- FALSE
      }
    }
    rest <- left
  }
  if (!wrote) {
    message("the archive could not be written to 7-Zip.")
  }
  # 7-Zip ends the archive only when its input ends; the end must be sent even
  # where the write failed, or the wait below is endless. The close of a pipe
  # whose reader is gone can fail itself; the child is then ended here, which
  # ends the wait too.
  closed <- tryCatch(
    {
      processx::processx_conn_close(child$get_input_connection())
      TRUE
    },
    error = function(condition) {
      FALSE
    }
  )
  if (!closed) {
    message("the end of the archive could not be handed to 7-Zip.")
    child$kill()
  }
  # The write failed or not, the child has said what it thinks of the task: its
  # exit code is what the reader needs, never the message of the call that
  # choked on the dead pipe.
  child$wait()
  status <- child$get_exit_status()
  if (is.null(status) || is.na(status)) {
    rlang::abort("7z backup ended with no exit status to read.")
  }
  if (!wrote || status != 0) {
    # A 7-Zip that ends with 0 ended well on what it did get; where the write
    # stopped early, it is the missing data that failed the backup, and the
    # exit code of an otherwise sound run says nothing a reader needs.
    reason <- if (!wrote && status == 0L) {
      paste0(
        "7z backup did not hand the whole dataset to 7-Zip, which ended ",
        "with exit code: 0"
      )
    } else {
      paste0("7z backup failed with exit code: ", status)
    }
    head <- if (file.exists(backupPath) && !dir.exists(backupPath)) {
      readBin(backupPath, what = "raw", n = 6L)
    } else {
      raw()
    }
    # A 7-Zip that dies mid-write leaves its signature and a stub behind, and
    # a reader who only sees a file at the path would count that a backup.
    if (length(head) == 6L &&
        identical(as.integer(head),
                  as.integer(c(0x37, 0x7A, 0xBC, 0xAF, 0x27, 0x1C)))) {
      reason <- paste0(
        reason,
        "; the file at the backup path is not a whole archive, only what",
        " 7-Zip left there. A backup is an archive that opens with its",
        " password."
      )
    }
    rlang::abort(reason)
  }
  if (!file.exists(backupPath)) {
    rlang::abort(paste0("7z backup did not create archive: ", backupPath))
  }
  invisible(TRUE)
}

rawArgs <- commandArgs(trailingOnly = TRUE)

# Asking for help is never an argument error: the usage answers on the raw
# arguments before any of them is read, whatever else the command line holds —
# including a dangling --edition that split_edition_args() would refuse.
if (any(rawArgs %in% c("--help", "-h"))) {
  printUsage()
  quit(status = 0)
}

# The repeated --edition and --unwithheld-twin specifications leave parse_args()
# before it runs: that parser keeps one value per key, so the editions would
# arrive as a single spec.
splitArgs <- split_edition_args(rawArgs)
splitTwinArgs <- split_edition_args(splitArgs$kept, option = "--unwithheld-twin")

args <- parse_args(splitTwinArgs$kept,
  long_map = long_map, short_map = short_map)
editionSet <- parse_edition_specs(splitArgs$specs)
editionTwins <- parse_edition_specs(splitTwinArgs$specs)

# Verbosity precedence: an explicit CLI flag wins; otherwise inherit
# NEOIPC_LOG_LEVEL (set by the PowerShell wrapper or the .NET service);
# otherwise default to normal. Republish the resolved level so neoipcr and any
# child processes share it.
verbosity <- if (isTRUE(args$quiet)) {
  "quiet"
} else if (isTRUE(args$debug)) {
  "debug"
} else if (isTRUE(args$verbose)) {
  "verbose"
} else {
  Sys.getenv("NEOIPC_LOG_LEVEL", unset = "normal")
}
Sys.setenv(NEOIPC_LOG_LEVEL = verbosity)

configure_logging(report = "reference-report", verbosity = verbosity)

referenceDataFile <- as_null(args$file, "file")
reportingPeriodFrom <- as_date_or_null(args$reportingPeriodFrom, "reportingPeriodFrom")
reportingPeriodTo <- as_date_or_null(args$reportingPeriodTo, "reportingPeriodTo")
birthWeightFrom <- as_number_or_null(args$birthWeightFrom, "birthWeightFrom")
birthWeightTo <- as_number_or_null(args$birthWeightTo, "birthWeightTo")
gestationWeeksFrom <- as_number_or_null(args$gestationWeeksFrom, "gestationWeeksFrom")
gestationWeeksTo <- as_number_or_null(args$gestationWeeksTo, "gestationWeeksTo")
reportingCountries <- as_vector_or_null(args$reportingCountries, "reportingCountries")
departmentFilter <- as_vector_or_null(args$departmentFilter, "departmentFilter")
includeTestUnits <- as_bool(args$includeTestUnits, default = FALSE,
                            param = "includeTestUnits")
includeNonCorePatients <- as_bool(
  args$includeNonCorePatients,
  default = FALSE,
  param = "includeNonCorePatients"
)
validationExceptionFile <- as_null(args$validationExceptionFile, "validationExceptionFile")
backupDataset <- as_null(args$backupDataset, "backupDataset")

# An edition set calculates every edition from one whole-range import, so it
# runs against neither an import bound at its edges nor a single --file
# output. The refusal ends the run before the import: the engine would abort
# on a bound edition, but only after the data was pulled. --file is passed
# raw, before as_null() spells: any given value at all is one the set would
# not write.
validate_edition_set(
  editionSet,
  birth_weight_from = birthWeightFrom,
  birth_weight_to = birthWeightTo,
  gestational_age_from = gestationWeeksFrom,
  gestational_age_to = gestationWeeksTo,
  output_file = args$file
)

# The bounds of a single report narrow its calculation and not the import.
singleEdition <- reference_edition_from_bounds(
  birth_weight_from = birthWeightFrom,
  birth_weight_to = birthWeightTo,
  gestational_age_from = gestationWeeksFrom,
  gestational_age_to = gestationWeeksTo
)

if (length(editionSet) > 0L || !is.null(singleEdition)) {
  require_withholding_neoipcr()
}
validate_edition_twins(editionTwins, editionSet)
if (!is.null(referenceDataFile) && !is.character(referenceDataFile)) {
  rlang::abort("--file requires a file path.")
}
# An empty value reads as none, which would leave the archive out without a
# word, and 7-Zip gives a file without an extension its own.
if (!is.null(args$backupDataset) &&
    !isTRUE(grepl("[.]7z$", backupDataset, ignore.case = TRUE))) {
  rlang::abort("--backup-dataset requires a file path that ends in .7z.")
}
backupPassword <- Sys.getenv("NEOIPC_BACKUP_PASSWORD")
if (!is.null(backupDataset)) {
  # R reads a tilde at the start as the home folder, and 7-Zip as a name; and
  # 7-Zip reads a dash there as an option.
  backupDataset <- path.expand(backupDataset)
  if (startsWith(backupDataset, "-")) {
    backupDataset <- file.path(".", backupDataset)
  }
  sevenZip <- findSevenZip()
  if (!requireNamespace("processx", quietly = TRUE)) {
    rlang::abort(paste(
      "The backup of the dataset needs the R package processx,",
      "which hands the archive to 7-Zip."
    ))
  }
  # Everything the data step rules out for a shell's sake is ruled out only
  # for a batch file's shell: a real program is started directly, and these
  # values reach it as typed.
  if (sevenZipStandsAsBatchFile(sevenZip) && grepl("%.+%", backupDataset)) {
    rlang::abort(paste(
      "On Windows, when 7-Zip stands as a batch file, the path of",
      "--backup-dataset cannot contain two percent signs (%), since cmd can",
      "put an environment variable's value there."
    ))
  }
  if (file.exists(backupDataset) && !dir.exists(backupDataset)) {
    rlang::abort(paste0(
      "The file '", backupDataset, "' exists already. 7-Zip would add to it ",
      "rather than replace it, so --backup-dataset needs a new one."
    ))
  }
  # 7-Zip writes an archive without a password as readily, and calls it a
  # success.
  if (!grepl("[^\\h\\v]", backupPassword, perl = TRUE)) {
    rlang::abort(paste(
      "The archive of --backup-dataset needs a password,",
      "in the environment variable NEOIPC_BACKUP_PASSWORD."
    ))
  }
  if (.Platform$OS.type == "windows") {
    if (sevenZipStandsAsBatchFile(sevenZip)) {
      # The command line of cmd changes a password with one of these, and the
      # archive would not open with the one given; the caret, which later
      # parsing layers take in pairs, is among them.
      if (grepl("[\"%^\r\n]|\\\\$", backupPassword)) {
        rlang::abort(paste(
          "On Windows, when 7-Zip stands as a batch file, the password of the",
          "archive cannot contain a quotation mark (\"), a percent sign (%),",
          "a caret (^), or a line break, or end in a backslash (\\)."
        ))
      }
    } else if (grepl("\"", backupPassword, fixed = TRUE)) {
      rlang::abort(paste(
        "On Windows, 7-Zip reads a quotation mark (\") in its command line as",
        "a quoting character of its own, so the password of the archive",
        "cannot contain one."
      ))
    }
  }
}
# Every file is written after the import, so a path that cannot take its file
# ends the run here.
for (path in c(vapply(editionTwins, `[[`, character(1), "path"),
               vapply(editionSet, `[[`, character(1), "path"),
               referenceDataFile, backupDataset)) {
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  if (!dir.exists(dirname(path))) {
    rlang::abort(paste0(
      "The folder of the output file '", path, "' cannot be created."
    ))
  }
  if (dir.exists(path)) {
    rlang::abort(paste0("The output file '", path, "' is a folder."))
  }
  # A file that exists is opened as it is, and its folder otherwise takes an
  # empty one of another name: a store that keeps what is written to it would
  # not take the output file a second time.
  probe <- if (file.exists(path)) path else
    tempfile(".neoipc-probe-", dirname(path))
  opened <- suppressWarnings(tryCatch(
    close(file(probe, open = "ab")),
    error = function(e) e))
  if (inherits(opened, "error")) {
    rlang::abort(paste0("The output file '", path, "' cannot be written."))
  }
  if (probe != path && unlink(probe, expand = FALSE) != 0L) {
    logWarn("The empty file '{probe}' stays: its folder lets nothing be deleted.")
  }
}

# A calculation that carries no withheld index at all has marked nothing, and
# the dataset it writes is the one the upload takes and the audit reads, both of
# which need the file's index present even when it is empty. So the run says so
# rather than let the reader of the dataset find the absence.
refuse_without_withheld_index <- function(referenceData, name) {
  if (is.null(referenceData[["withheld"]])) {
    rlang::abort(paste0(
      "The calculated ", name, " edition carries no withheld index; the ",
      "loaded neoipcr does not withhold over its calculations."
    ))
  }
}

write_reference_data <- function(referenceData, path) {
  json <- jsonlite::serializeJSON(
    referenceData,
    pretty = TRUE
  )
  if (is.null(path)) {
    cat(json)
  } else {
    write_lines_lf(json, path)
    logInfo("Reference data written to: {path}")
  }
}

# get_connection_options() supplies the production host default when --host is
# omitted (neoipcr itself no longer defaults to any deployment).
connectionOptions <- get_connection_options(
  scheme = args$scheme, hostname = args$hostname,
  port = args$port, path = args$path)
datasetOptions <- getDatasetOptions(
  reportingPeriodFrom = reportingPeriodFrom,
  reportingPeriodTo = reportingPeriodTo,
  reportingCountries = reportingCountries,
  departmentFilter = departmentFilter,
  includeTestUnits = includeTestUnits,
  includeNonCorePatients = includeNonCorePatients,
  validationExceptionFile = validationExceptionFile
)

logVerbose("Importing DHIS2 data...")
rawData <- import_pseudonymized(
  connection_options = connectionOptions,
  dataset_options = datasetOptions
)
if (!is.null(backupDataset)) {
  logVerbose("Creating encrypted backup: {backupDataset}")
  backupReferenceDataset(rawData, backupDataset, backupPassword, sevenZip)
}
if (length(editionSet) > 0L) {
  # One import stands behind all editions: the loop names the edition
  # argument on every calculation, so the run needs an edition-capable
  # neoipcr, refused above before the import if it is not. Each bounded
  # edition's calculation narrows the import to its bounds; the overall
  # edition takes NULL and is the import as it stands. Every edition is
  # calculated before any dataset is written, as in the single-dataset
  # branch below: a failed calculation then leaves no dataset of the set
  # on disk that the failed run's build report does not name.
  # The build shows the lines on the calculations, each of which takes minutes.
  calculated <- list()
  datasets <- length(editionSet) + length(editionTwins)
  for (edition in editionSet) {
    logInfo("Calculating dataset {length(calculated) + 1L} of {datasets}: ",
            "{edition$slug}")
    referenceData <- neoipcr::calculate_reference_data(
      rawData,
      edition = edition$edition
    )
    refuse_without_withheld_index(referenceData, edition$slug)
    logDebug("Reference data calculation completed for {edition$slug}.")
    calculated[[length(calculated) + 1L]] <- list(
      path = edition$path,
      referenceData = referenceData
    )
  }
  twins <- list()
  for (twin in editionTwins) {
    logInfo("Calculating dataset ",
            "{length(calculated) + length(twins) + 1L} of {datasets}: ",
            "{twin$slug}, unwithheld")
    unwithheld <- neoipcr::calculate_unwithheld_reference_data(
      rawData,
      edition = twin$edition
    )
    # The stamp is what every route to published output refuses the file by, so
    # a twin without it is not written.
    if (!identical(unwithheld$metadata$edition_withholding, "unwithheld")) {
      rlang::abort(paste0(
        "The unwithheld twin of the ", twin$slug, " edition carries no stamp ",
        "that marks it as unwithheld, so it is not written."
      ))
    }
    twins[[length(twins) + 1L]] <- list(path = twin$path, data = unwithheld)
  }
  # A set that cannot be written whole leaves nothing: neither datasets that the
  # failed run's build report does not name nor a twin that nobody looks for.
  written <- character(0)
  tryCatch({
    for (entry in calculated) {
      written <- c(written, entry$path)
      write_reference_data(entry$referenceData, entry$path)
    }
    for (entry in twins) {
      written <- c(written, entry$path)
      write_reference_data(entry$data, entry$path)
      logInfo(paste("That file holds the figures its edition withholds, for the",
                    "audit alone. Never publish or upload it."))
    }
  }, error = function(e) {
    # As they are named, since brackets in a folder's name are a pattern else.
    unlink(written, expand = FALSE)
    rlang::abort("The datasets of the edition set could not be written, so none is kept.",
                 parent = e)
  })
} else {
  logInfo("Calculating dataset")
  if (is.null(singleEdition)) {
    referenceData <- neoipcr::calculate_reference_data(rawData)
  } else {
    referenceData <- neoipcr::calculate_reference_data(
      rawData, edition = singleEdition)
    refuse_without_withheld_index(referenceData, "class or range")
  }

  logDebug("Reference data calculation completed.")

  write_reference_data(referenceData, referenceDataFile)
  if (reference_edition_slug_of(referenceData) == "other") {
    logWarn(unpublished_edition_caution())
  }
}
