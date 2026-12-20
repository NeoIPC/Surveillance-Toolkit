#!/usr/bin/env Rscript

isQuietStartup <- function() {
  args <- commandArgs(trailingOnly = TRUE)
  any(args %in% c("--quiet", "-q"))
}

script_dir <- dirname(
  sub("--file=", "", grep("--file=", commandArgs(FALSE), value = TRUE)[1]))
suppressPackageStartupMessages({
  source(file.path(script_dir, "../common/load-neoipcr.R"))
  load_neoipcr(dev_pkg_path = file.path(script_dir, "../../../neoipcr"))
  source(file.path(script_dir, "../common/parse-args.R"))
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
    "  --reportingCountries, -c <list>      Comma-separated ISO codes\n",
    "  --departmentFilter, -d <list>        Comma-separated department codes\n",
    "  --includeTestUnits, -t               Include test departments\n",
    "  --includeNonCorePatients, -n         Include non-core patients\n",
    "  --validationExceptionFile, -v <path> Input CSV file path\n",
    "  --backup-dataset, -B <path>          Encrypted JSON backup (.7z)\n",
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
  birthWeightFrom,
  birthWeightTo,
  gestationWeeksFrom,
  gestationWeeksTo,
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
    include_patient = "full",
    patient_columns = c("birth_weight", "gestational_age", "siblings"),
    include_enrollment = "full",
    include_event = "full",
    surveillance_end_from = surveillance_end_from,
    surveillance_end_to = surveillance_end_to,
    birth_weight_from = birthWeightFrom,
    birth_weight_to = birthWeightTo,
    gestational_age_from = gestationWeeksFrom,
    gestational_age_to = gestationWeeksTo,
    country_filter = reportingCountries,
    department_filter = departmentFilter,
    include_test_data = isTRUE(includeTestUnits),
    include_ineligible_patients = isTRUE(includeNonCorePatients),
    include_invalid_patients = if (is.null(validationExceptionFile)) FALSE else
      get_validation_exceptions(validationExceptionFile)
  )
}

backupReferenceDataset <- function(data, backupPath) {
  timeoutSeconds <- 60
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
  password <- Sys.getenv("NEOIPC_BACKUP_PASSWORD", unset = NA)
  if (is.na(password) || identical(password, "")) {
    password <- readline("Backup password: ")
  }
  json <- jsonlite::serializeJSON(
    data,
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
  escapePosixArg <- function(value) {
    if (value == "") {
      "''"
    } else {
      paste0("'", gsub("'", "'\\''", value, fixed = TRUE), "'")
    }
  }
  escapeCmdArg <- function(value) {
    escaped <- gsub("\"", "\\\"", value)
    escaped <- gsub("\\^", "^^", escaped)
    escaped <- gsub("&", "^&", escaped, fixed = TRUE)
    escaped <- gsub("\\|", "^|", escaped)
    escaped <- gsub("<", "^<", escaped, fixed = TRUE)
    escaped <- gsub(">", "^>", escaped, fixed = TRUE)
    paste0("\"", escaped, "\"")
  }
  if (.Platform$OS.type == "windows") {
    escapedArgs <- vapply(args, escapeCmdArg, character(1))
    command <- paste0(
      "cmd /s /c \"\"",
      sevenZip,
      "\" ",
      paste(escapedArgs, collapse = " "),
      "\""
    )
  } else {
    escapedArgs <- vapply(args, escapePosixArg, character(1))
    command <- paste(
      escapePosixArg(sevenZip),
      paste(escapedArgs, collapse = " ")
    )
  }
  con <- pipe(command, "wb")
  on.exit(
    if (!is.null(con)) {
      close(con)
    },
    add = TRUE
  )
  setTimeLimit(elapsed = timeoutSeconds, transient = TRUE)
  on.exit(setTimeLimit(elapsed = Inf, transient = FALSE), add = TRUE)
  writeBin(charToRaw(json), con)
  flush(con)
  status <- close(con)
  con <- NULL
  if (!is.null(status) && status != 0) {
    rlang::abort(paste0("7z backup failed with exit code: ", status))
  }
  if (!file.exists(backupPath)) {
    rlang::abort(paste0("7z backup did not create archive: ", backupPath))
  }
  invisible(TRUE)
}

args <- parse_args(commandArgs(trailingOnly = TRUE),
  long_map = long_map, short_map = short_map)

if (isTRUE(args$help)) {
  printUsage()
  quit(status = 0)
}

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

# get_connection_options() supplies the production host default when --host is
# omitted (neoipcr itself no longer defaults to any deployment).
connectionOptions <- get_connection_options(
  scheme = args$scheme, hostname = args$hostname,
  port = args$port, path = args$path)
datasetOptions <- getDatasetOptions(
  reportingPeriodFrom = reportingPeriodFrom,
  reportingPeriodTo = reportingPeriodTo,
  birthWeightFrom = birthWeightFrom,
  birthWeightTo = birthWeightTo,
  gestationWeeksFrom = gestationWeeksFrom,
  gestationWeeksTo = gestationWeeksTo,
  reportingCountries = reportingCountries,
  departmentFilter = departmentFilter,
  includeTestUnits = includeTestUnits,
  includeNonCorePatients = includeNonCorePatients,
  validationExceptionFile = validationExceptionFile
)

logVerbose("Importing DHIS2 data...")
rawData <- neoipcr::import_dhis2(
  connection_options = connectionOptions,
  dataset_options = datasetOptions
)
if (!is.null(backupDataset)) {
  backupPath <- backupDataset
  if (is.na(backupPath) || backupPath == "") {
    rlang::abort("--backup-dataset requires a file path.")
  }
  logVerbose("Creating encrypted backup: {backupPath}")
  backupReferenceDataset(rawData, backupPath)
}
referenceData <- neoipcr::calculate_reference_data(rawData)

logDebug("Reference data calculation completed.")

json <- jsonlite::serializeJSON(
  referenceData,
  pretty = TRUE
)
if (is.null(referenceDataFile)) {
  cat(json)
} else {
  outputDir <- dirname(referenceDataFile)
  if (!dir.exists(outputDir)) {
    dir.create(outputDir, recursive = TRUE, showWarnings = FALSE)
  }
  write_lines_lf(json, referenceDataFile)
  logInfo("Reference data written to: {referenceDataFile}")
}
