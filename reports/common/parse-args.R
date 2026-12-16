#' Shared CLI argument parsing utilities
#'
#' Provides a lightweight argument parser and type coercion helpers
#' for R scripts (replaces argparse which requires Python). Refusals
#' raise with `rlang::abort()`, as everywhere in the report layer.

#' Parse command-line arguments into a named list
#'
#' Supports `--long-name value`, `--long-name=value`, `-s value`,
#' and boolean flags (no value = TRUE). The value of a
#' `--long-name=value` is everything after the first equal sign, and
#' a `--long-name=` with an empty right-hand side reads as the empty
#' string, which the coercion helpers below take as absent: they
#' return NULL for it, an open bound.
#'
#' @param args Character vector of arguments (typically
#'   `commandArgs(trailingOnly = TRUE)`)
#' @param long_map Named list mapping long option names (with hyphens)
#'   to camelCase keys, e.g. `list("backup-dataset" = "backupDataset")`.
#'   Options not in the map are used as-is.
#' @param short_map Named list mapping single-character short flags
#'   to long (camelCase) keys, e.g. `list(f = "file", q = "quiet")`.
#' @return Named list of parsed arguments
parse_args <- function(args, long_map = list(), short_map = list()) {
  parsed <- list()
  i <- 1
  while (i <= length(args)) {
    arg <- args[[i]]
    if (startsWith(arg, "--")) {
      key <- sub("^--", "", arg)
      if (!is.null(long_map[[key]])) key <- long_map[[key]]
      eq <- regexpr("=", key, fixed = TRUE)
      if (eq > 0L) {
        # Split at the first equal sign by position: strsplit drops an
        # empty trailing element, so indexing the parts of `--name=`
        # has no value element to find.
        long_key <- substring(key, 1L, eq - 1L)
        if (!is.null(long_map[[long_key]])) long_key <- long_map[[long_key]]
        parsed[[long_key]] <- substring(key, eq + 1L)
      } else {
        has_next <- i < length(args)
        if (has_next) {
          next_arg <- args[[i + 1]]
          has_value <- !startsWith(next_arg, "-")
        } else {
          has_value <- FALSE
        }
        if (has_value) {
          parsed[[key]] <- args[[i + 1]]
          i <- i + 1
        } else {
          parsed[[key]] <- TRUE
        }
      }
    } else if (startsWith(arg, "-")) {
      key <- sub("^-", "", arg)
      eq <- regexpr("=", key, fixed = TRUE)
      if (nchar(key) >= 2 && eq > 0L) {
        short <- substring(key, 1L, eq - 1L)
        long <- short_map[[short]]
        if (!is.null(long)) parsed[[long]] <- substring(key, eq + 1L)
      } else {
        long <- short_map[[key]]
        if (!is.null(long)) {
          has_next <- i < length(args)
          if (has_next) {
            next_arg <- args[[i + 1]]
            has_value <- !startsWith(next_arg, "-")
          } else {
            has_value <- FALSE
          }
          if (has_value) {
            parsed[[long]] <- args[[i + 1]]
            i <- i + 1
          } else {
            parsed[[long]] <- TRUE
          }
        }
      }
    }
    i <- i + 1
  }
  parsed
}

#' Refuse a value that does not fit the argument it came from
#'
#' Raises with `rlang::abort()`, naming the argument, the form it
#' expects and the value standing there.
#'
#' @param param Name of the argument the value came from
#' @param expects The form the argument takes, for the message
#' @param x The refused value, single-valued as every CLI value is
refuse_argument <- function(param, expects, x) {
  rlang::abort(paste0("Argument \"", param, "\" must be ", expects,
                      ", not \"", format(x), "\"."))
}

#' Refuse a date pair whose start is later than its end
#'
#' Raises with `rlang::abort()`, naming both arguments and both dates.
#' Such a pair selects no record at all. A pair open on either side
#' bounds one end and stands; equal bounds select one day and stand. An
#' NA bound is a missing value that survived its coercer and names the
#' argument it came from rather than comparing.
#'
#' @param from The start date, or NULL when open
#' @param to The end date, or NULL when open
#' @param from_param,to_param Names of the two arguments, for the message
#' @return NULL invisibly when the pair stands
refuse_reversed_dates <- function(from, to, from_param, to_param) {
  if (!is.null(from) && is.na(from)) {
    refuse_argument(from_param, "a date or empty", from)
  }
  if (!is.null(to) && is.na(to)) {
    refuse_argument(to_param, "a date or empty", to)
  }
  if (is.null(from) || is.null(to) || from <= to) return(invisible(NULL))
  rlang::abort(paste0("Argument \"", from_param,
                      "\" must name a date no later than \"", to_param,
                      "\", not ", format(from), " after ", format(to), "."))
}

#' Read the reporting-period bounds from a render's params
#'
#' Quarto hands a `-P` value to R as plain text: `as_date_or_null` takes
#' ISO yyyy-MM-dd alone and refuses the rest naming the parameter, an
#' absent bound stays NULL, an open bound, and a pair whose start is
#' later than its end is refused naming both parameters.
#'
#' @param params The render's `params` list
#' @return A list of `reportingPeriodFrom` and `reportingPeriodTo`, each
#'   a Date or NULL
reporting_period_params <- function(params) {
  reportingPeriodFrom <- as_date_or_null(params$reportingPeriodFrom,
                                         "reportingPeriodFrom")
  reportingPeriodTo <- as_date_or_null(params$reportingPeriodTo,
                                       "reportingPeriodTo")
  refuse_reversed_dates(reportingPeriodFrom, reportingPeriodTo,
                        "reportingPeriodFrom", "reportingPeriodTo")
  list(reportingPeriodFrom = reportingPeriodFrom,
       reportingPeriodTo = reportingPeriodTo)
}

#' Whether a value is a single missing value
#'
#' A single `NA` of any type or a `NaN`, which a base comparison like
#' `val == ""` would turn into "missing value where TRUE/FALSE needed".
#'
#' @param x A value to check
#' @return TRUE for a single NA, FALSE otherwise
is_missing_value <- function(x) length(x) == 1L && isTRUE(is.na(x))

#' The words naming each side of a boolean
bool_true_words <- c("true", "t", "1", "yes", "y")
bool_false_words <- c("false", "f", "0", "no", "n")
#' The words that name a boolean
bool_words <- c(bool_true_words, bool_false_words)

#' Whether a value reads as a boolean
#'
#' A boolean flag or a word `as_bool` below understands. Callers that
#' take a boolean or something else — a file path, say — branch on
#' this rather than on `as_bool` answering for a value it cannot read.
#'
#' @param x A value to check
#' @return TRUE when `as_bool` takes the value, FALSE otherwise
is_bool_word <- function(x) {
  if (is.logical(x)) return(length(x) == 1L && !is.na(x))
  length(x) == 1L && !is.na(x) && tolower(as.character(x)) %in% bool_words
}

#' Normalise an empty value to NULL, refusing a missing one
#'
#' Returns NULL for NULL, zero-length, empty strings, and the words
#' named in `null_words`. A CLI value is single-valued: one of more
#' than one element is refused naming the argument. A logical value
#' from a boolean flag passes through, which only `as_bool` below
#' takes; the date, number and vector coercions refuse it. A missing
#' value is refused naming the argument.
#'
#' @param x A value to check
#' @param param Name of the argument this value came from, for the
#'   error message
#' @param null_words The words that stand for no value; a caller whose
#'   values legitimately hold one of them narrows the set — a country
#'   list reads "NA" as the ISO 3166 code for Namibia, so it passes
#'   only "null" and "none"
#' @return The trimmed character value, the flag value, or NULL
as_null <- function(x, param, null_words = c("null", "na", "none")) {
  if (is.null(x)) return(NULL)
  if (length(x) == 0) return(NULL)
  if (is_missing_value(x)) refuse_argument(param, "text or empty", x)
  if (length(x) > 1L) refuse_argument(param, "a single value", x)
  if (is.logical(x)) return(x)
  val <- trimws(as.character(x))
  if (val == "" || tolower(val) %in% null_words) return(NULL)
  val
}

#' Coerce a value to logical with a default
#'
#' A missing value is refused naming the argument; a flag passes
#' through; an empty value takes the default; a word that names no
#' boolean is refused naming the argument, so `--someFlag=yesx`
#' cannot quietly mean FALSE.
#'
#' @param x A value to coerce
#' @param default Default value if x is NULL/empty
#' @param param Name of the argument this value came from, for the
#'   error message
#' @return Logical value or default
as_bool <- function(x, default = NULL, param) {
  if (is_missing_value(x)) refuse_argument(param, "a boolean or empty", x)
  x <- as_null(x, param)
  if (is.null(x)) return(default)
  if (is.logical(x)) return(x)
  val <- tolower(as.character(x))
  if (val %in% bool_true_words) return(TRUE)
  if (val %in% bool_false_words) return(FALSE)
  refuse_argument(param, "a boolean or empty", x)
}

#' Coerce a value to Date or NULL
#'
#' Takes ISO `yyyy-MM-dd` only: `as.Date()` turns `15-01-2024` into
#' the year 15 and takes `2024-01-15 extra` as 2024-01-15, and an
#' explicit format alone still ignores the trailing characters, so
#' the pattern is checked before the conversion. A missing value and
#' a value outside the pattern abort, naming the argument and the
#' value, as does a pattern that names no real day: these bounds
#' reach the report title tables, where an NA would print.
#'
#' @param x A value to coerce: an ISO date string; anything else, a
#'   flag included, is refused
#' @param param Name of the argument this value came from, for the
#'   error message
#' @return Date or NULL
as_date_or_null <- function(x, param) {
  if (is_missing_value(x)) refuse_argument(param, "a date or empty", x)
  x <- as_null(x, param)
  if (is.null(x)) return(NULL)
  if (!grepl("^[0-9]{4}-[0-9]{2}-[0-9]{2}$", x)) {
    refuse_argument(param, "a date or empty", x)
  }
  date <- as.Date(x, format = "%Y-%m-%d")
  if (is.na(date)) {
    refuse_argument(param, "a date or empty", x)
  }
  date
}

#' Coerce a value to numeric or NULL
#'
#' A value that is no number aborts naming the argument, rather than
#' turning into NA on a warning.
#'
#' @param x A value to coerce
#' @param param Name of the argument this value came from, for the
#'   error message
#' @return Numeric value or NULL
as_number_or_null <- function(x, param) {
  if (is_missing_value(x)) refuse_argument(param, "a number or empty", x)
  x <- as_null(x, param)
  if (is.null(x)) return(NULL)
  if (is.logical(x)) refuse_argument(param, "a number or empty", x)
  num <- suppressWarnings(as.numeric(x))
  if (any(is.na(num))) refuse_argument(param, "a number or empty", x)
  num
}

#' Coerce a value to a character vector or NULL
#'
#' Splits a comma-separated string into a character vector. In a list
#' `NA` is an ISO 3166 code — Namibia — not a word for no value, so
#' the null-like words here hold no "na". A string whose parts are all
#' empty holds no item and is refused naming the argument; a list that
#' reaches a filter holds at least one item.
#'
#' @param x A value to coerce
#' @param param Name of the argument this value came from, for the
#'   error message
#' @return Character vector or NULL
as_vector_or_null <- function(x, param) {
  x <- as_null(x, param, null_words = c("null", "none"))
  if (is.null(x)) return(NULL)
  if (is.logical(x)) refuse_argument(param, "text or empty", x)
  parts <- strsplit(as.character(x), ",", fixed = TRUE)[[1]]
  parts <- trimws(parts)
  parts <- parts[nzchar(parts)]
  if (length(parts) == 0L) {
    refuse_argument(param, "a comma-separated list of at least one value", x)
  }
  parts
}

#' Print usage text to stdout
#'
#' @param ... Character strings to concatenate and print
print_usage <- function(...) {
  cat(..., sep = "")
}
