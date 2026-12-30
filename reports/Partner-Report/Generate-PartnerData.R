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
  source(file.path(script_dir, "../common/logging.R"))
  source(file.path(script_dir, "../common/helpers.R"))
  source(file.path(script_dir, "../common/interval-flags.R"))
  source(file.path(script_dir, "../common/withheld.R"))
  source(file.path(script_dir, "../common/legacy-dataset.R"))
  library(jsonlite)
})

printUsage <- function() {
  cat(
    "Usage: Rscript --vanilla ",
    "reports/Partner-Report/Generate-PartnerData.R [options]\n\n",
    "Generate partner data JSON for one or more departments.\n",
    "Authentication is handled by neoipcr via environment variables\n",
    "(NEOIPC_DHIS2_TOKEN or NEOIPC_DHIS2_SESSION_ID) or interactive\n",
    "prompts.\n\n",
    "Required:\n",
    "  --unitCodes, -u <codes>           Comma-separated department codes\n\n",
    "Options:\n",
    "  --file, -f <path>                 Output JSON file path\n",
    "                                    (stdout if omitted)\n",
    "  --referenceDataFile, -r <path>    Pre-computed reference data JSON\n",
    "  --overallReferenceDataFile, -R <path>  The overall reference, for its\n",
    "                                    design effects alone, beside the\n",
    "                                    reference of a class or range\n",
    "  --reportingPeriodFrom, -s <date>  YYYY-MM-DD\n",
    "  --reportingPeriodTo, -e <date>    YYYY-MM-DD\n",
    "  --birthWeightFrom, -w <number>    Minimal included birth weight\n",
    "  --birthWeightTo, -W <number>      Maximal included birth weight\n",
    "  --gestationWeeksFrom, -g <number> Minimal included gestational age\n",
    "  --gestationWeeksTo, -G <number>   Maximal included gestational age\n",
    "  --includeNonCorePatients, -n <true|false>  Include non-core patients\n",
    "                                    (true when the flag is given alone)\n",
    "  --includeTestData, -t <true|false>  Include test departments\n",
    "                                    (true when the flag is given alone)\n",
    "  --validationExceptionFile, -v <path> Input CSV file path\n",
    "  --quiet, -q                       Suppress non-critical output\n",
    "  --verbose, -V                     Verbose output\n",
    "  --debug, -D                       Debug output\n",
    "  --help, -h                        Show this help\n\n",
    "Connection settings:\n",
    "  --scheme <scheme>                 URL scheme (default: https)\n",
    "  --host <hostname>                 DHIS2 hostname\n",
    "  --port <port>                     DHIS2 port\n",
    "  --path <path>                     API base path\n",
    sep = ""
  )
}

long_map <- list(
  "host" = "hostname"
)

short_map <- list(
  f = "file",
  u = "unitCodes",
  r = "referenceDataFile",
  R = "overallReferenceDataFile",
  s = "reportingPeriodFrom",
  e = "reportingPeriodTo",
  w = "birthWeightFrom",
  W = "birthWeightTo",
  g = "gestationWeeksFrom",
  G = "gestationWeeksTo",
  n = "includeNonCorePatients",
  t = "includeTestData",
  v = "validationExceptionFile",
  q = "quiet",
  V = "verbose",
  D = "debug",
  h = "help"
)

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

configure_logging(report = "partner-report", verbosity = verbosity)

outputFile <- as_null(args$file, "file")
unitCodes <- as_vector_or_null(args$unitCodes, "unitCodes")
referenceDataFile <- as_null(args$referenceDataFile, "referenceDataFile")
overallReferenceDataFile <- as_null(args$overallReferenceDataFile,
                                    "overallReferenceDataFile")
reportingPeriodFrom <- as_date_or_null(args$reportingPeriodFrom, "reportingPeriodFrom")
reportingPeriodTo <- as_date_or_null(args$reportingPeriodTo, "reportingPeriodTo")
refuse_reversed_dates(reportingPeriodFrom, reportingPeriodTo,
                      "reportingPeriodFrom", "reportingPeriodTo")
birthWeightFrom <- as_number_or_null(args$birthWeightFrom, "birthWeightFrom")
birthWeightTo <- as_number_or_null(args$birthWeightTo, "birthWeightTo")
gestationWeeksFrom <- as_number_or_null(args$gestationWeeksFrom, "gestationWeeksFrom")
gestationWeeksTo <- as_number_or_null(args$gestationWeeksTo, "gestationWeeksTo")
includeNonCorePatients <- as_bool(args$includeNonCorePatients,
                                  default = FALSE, param = "includeNonCorePatients")
includeTestData <- as_bool(args$includeTestData,
                           default = FALSE, param = "includeTestData")
validationExceptionFile <- as_null(args$validationExceptionFile, "validationExceptionFile")

if (is.null(unitCodes)) {
  logError("--unitCodes is required.")
  quit(status = 1)
}

# Connection options
# get_connection_options() supplies the production host default when --host is
# omitted (neoipcr itself no longer defaults to any deployment).
connectionOptions <- get_connection_options(
  scheme = args$scheme, hostname = args$hostname,
  port = args$port, path = args$path)

# Dataset options (mirrors _setup.qmd)
datasetOptions <- neoipcr::dhis2_dataset_options(
  department_filter = unitCodes,
  surveillance_end_from = reportingPeriodFrom,
  surveillance_end_to = reportingPeriodTo,
  birth_weight_from = birthWeightFrom,
  birth_weight_to = birthWeightTo,
  gestational_age_from = gestationWeeksFrom,
  gestational_age_to = gestationWeeksTo,
  include_ineligible_patients = includeNonCorePatients,
  include_invalid_patients = if (is.null(validationExceptionFile)) FALSE else
    get_validation_exceptions(validationExceptionFile),
  include_world_bank_class = "full",
  include_country = "full",
  include_hospital = "pseudo",
  include_department = "pseudo",
  include_patient = "pseudo",
  patient_columns = c("birth_weight", "gestational_age"),
  include_enrollment = "pseudo",
  include_event = "pseudo",
  include_test_data = includeTestData,
  # As `get_dataset_options()` in common/helpers.R, which says why.
  locale = "en"
)

logVerbose("Importing DHIS2 data...")
imported_data <- import_pseudonymized(
  connection_options = connectionOptions,
  dataset_options = datasetOptions
)

# Load the reference data that is provided
read_reference_file <- function(path) {
  if (is.null(path)) {
    return(NULL)
  }
  if (!file.exists(path)) {
    rlang::abort(sprintf("Reference data file not found: '%s'", path))
  }
  logVerbose("Loading reference data: {path}")
  rename_legacy_antibiotic_table(jsonlite::unserializeJSON(
    readChar(path, file.info(path)$size)))
}
reference_data <- read_reference_file(referenceDataFile)
overall_reference_data <- read_reference_file(overallReferenceDataFile)

unit_data <- calculate_partner_department_data(
  imported_data, reference_data = reference_data,
  overall_reference_data = overall_reference_data)

# If reference data is provided, produce a neoipcr_bnch_ds (benchmark).
# Otherwise, output the neoipcr_rep_ds (department data) directly.
output_data <- if (!is.null(reference_data)) {
  logVerbose("Computing benchmark data...")
  neoipcr::get_benchmark_data(own = unit_data, ref = reference_data)
} else {
  unit_data
}
effects_caution <- network_effects_caution(output_data)
if (!is.null(effects_caution)) logWarn(effects_caution)

logDebug("Data generation completed.")

json <- jsonlite::serializeJSON(output_data, pretty = TRUE)
if (is.null(outputFile)) {
  cat(json)
} else {
  outputDir <- dirname(outputFile)
  if (!dir.exists(outputDir)) {
    dir.create(outputDir, recursive = TRUE, showWarnings = FALSE)
  }
  write_lines_lf(json, outputFile)
  logInfo("Partner data written to: {outputFile}")
}
