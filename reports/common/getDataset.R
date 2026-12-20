#!/usr/bin/env Rscript

script_dir <- dirname(
  sub("--file=", "", grep("--file=", commandArgs(FALSE), value = TRUE)[1]))
suppressPackageStartupMessages({
  source(file.path(script_dir, "load-neoipcr.R"))
  load_neoipcr(dev_pkg_path = file.path(script_dir, "../../neoipcr"))
  source(file.path(script_dir, "parse-args.R"))
  source(file.path(script_dir, "helpers.R"))
  library(jsonlite)
})

print_usage <- function() {
  cat(
    "Usage: Rscript --vanilla reports/common/getDataset.R [options]\n\n",
    "Get a NeoIPC Surveillance dataset from a DHIS2 server.\n",
    "Authentication is handled by neoipcr via environment variables\n",
    "(NEOIPC_DHIS2_TOKEN or NEOIPC_DHIS2_SESSION_ID) or interactive\n",
    "prompts.\n\n",
    "Options:\n",
    "  --output, -o <path>                  Output file path (stdout if omitted)\n",
    "  --raw, -r                            Write raw JSON instead of serialized\n",
    "                                       S3 objects (default: TRUE)\n",
    "  --no-raw                             Write serialized S3 objects\n\n",
    "Filter settings:\n",
    "  --date-from <date>                   Minimum surveillance end date (YYYY-MM-DD)\n",
    "  --date-to <date>                     Maximum surveillance end date (YYYY-MM-DD)\n",
    "  --birth-weight-from <grams>          Minimum birth weight (grams)\n",
    "  --birth-weight-to <grams>            Maximum birth weight (grams)\n",
    "  --gestational-age-from <weeks>       Minimum gestational age (weeks)\n",
    "  --gestational-age-to <weeks>         Maximum gestational age (weeks)\n",
    "  --countries <codes>                  Comma-separated ISO 3166 codes\n",
    "  --include-invalid-patients <val>     TRUE, FALSE, or CSV exception file\n\n",
    "Connection settings:\n",
    "  --scheme <scheme>                    URL scheme (default: https)\n",
    "  --host <hostname>                    DHIS2 hostname\n",
    "  --port <port>                        DHIS2 port\n",
    "  --path <path>                        API base path\n\n",
    "  --help, -h                           Show this help\n",
    sep = ""
  )
}

long_map <- list(
  "date-from" = "dateFrom",
  "date-to" = "dateTo",
  "birth-weight-from" = "birthWeightFrom",
  "birth-weight-to" = "birthWeightTo",
  "gestational-age-from" = "gestationalAgeFrom",
  "gestational-age-to" = "gestationalAgeTo",
  "include-invalid-patients" = "includeInvalidPatients",
  "no-raw" = "noRaw"
)

short_map <- list(
  o = "output",
  r = "raw",
  h = "help"
)

args <- parse_args(commandArgs(trailingOnly = TRUE),
  long_map = long_map, short_map = short_map)

if (isTRUE(args$help)) {
  print_usage()
  quit(status = 0)
}

# Connection options — auth handled by neoipcr via env vars or interactive
# prompt. get_connection_options() supplies the production host default when
# --host is omitted (neoipcr itself no longer defaults to any deployment).
conn_opt <- get_connection_options(
  scheme = args$scheme, hostname = args$host,
  port = args$port, path = args$path)

# Dataset options — the refusals name the options as they are typed.
surveillance_end_from <- as_date_or_null(args$dateFrom, "--date-from")
surveillance_end_to <- as_date_or_null(args$dateTo, "--date-to")
refuse_reversed_dates(surveillance_end_from, surveillance_end_to,
                      "--date-from", "--date-to")
birth_weight_from <- as_number_or_null(args$birthWeightFrom, "--birth-weight-from")
birth_weight_to <- as_number_or_null(args$birthWeightTo, "--birth-weight-to")
gestational_age_from <- as_number_or_null(args$gestationalAgeFrom, "--gestational-age-from")
gestational_age_to <- as_number_or_null(args$gestationalAgeTo, "--gestational-age-to")
country_filter <- as_vector_or_null(args$countries, "--countries")

# The value is a boolean word or a validation-exception file path; a
# path stands as written and travels into the dataset options beside
# the booleans.
include_invalid_patients <- as_null(args$includeInvalidPatients, "--include-invalid-patients")
if (is_bool_word(include_invalid_patients)) {
  include_invalid_patients <- as_bool(include_invalid_patients,
                                      param = "--include-invalid-patients")
}

ds_opt <- neoipcr::dhis2_dataset_options(
  surveillance_end_from = surveillance_end_from,
  surveillance_end_to = surveillance_end_to,
  birth_weight_from = birth_weight_from,
  birth_weight_to = birth_weight_to,
  gestational_age_from = gestational_age_from,
  gestational_age_to = gestational_age_to,
  country_filter = country_filter,
  include_invalid_patients = include_invalid_patients,
  include_country = "full",
  include_world_bank_class = "full",
  include_patient = "full",
  patient_columns = c("id", "sex", "birth_weight", "gestational_age",
                       "delivery_mode", "siblings"),
  include_enrollment = "full",
  include_event = "full"
)

ds <- neoipcr::import_dhis2(connection_options = conn_opt, dataset_options = ds_opt)

use_raw <- !isTRUE(args$noRaw)
if (use_raw) {
  out <- jsonlite::serializeJSON(ds)
} else {
  out <- jsonlite::toJSON(ds)
}

output_path <- as_null(args$output, "output")
if (is.null(output_path)) {
  cat(out)
} else {
  write_lines_lf(out, output_path)
}
