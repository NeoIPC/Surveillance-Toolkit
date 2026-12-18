#' Edition sets of one whole-range import
#'
#' The shared part of building the reference report's edition set: splitting the
#' repeated `--edition slug=path` specifications out of the raw command
#' arguments (`parse-args.R` keeps one value per key, so the repeats cannot pass
#' through it), the table that turns an edition slug into the bounds
#' `calculate_reference_data()` narrows the import to, and the refusals around
#' them. `Generate-ReferenceData.R` sources this file; so do the tests.

#' Split the repeated --edition specifications out of raw arguments
#'
#' Takes the raw trailing arguments and returns the `slug=path`
#' specifications that follow each `--edition` (in either the separate-word
#' or the `--edition=spec` form) together with the remaining arguments, so
#' the rest can go through `parse_args()` untouched.
#'
#' @param args Character vector of raw trailing arguments
#' @return A list with `specs`, the specification strings in command-line
#'   order, and `kept`, the arguments that are not edition specifications
split_edition_args <- function(args) {
  specs <- character(0)
  kept <- character(0)
  i <- 1L
  while (i <= length(args)) {
    arg <- args[[i]]
    if (identical(arg, "--edition")) {
      if (i == length(args)) {
        rlang::abort("--edition requires a slug=path specification.")
      }
      # An option token is no specification, long or short: swallowing it
      # would push the real specification into parse_args() unnoticed and
      # report the refusal against the wrong token.
      if (startsWith(args[[i + 1L]], "-")) {
        rlang::abort(paste0(
          "--edition requires a slug=path specification, not the option '",
          args[[i + 1L]], "'."
        ))
      }
      specs <- c(specs, args[[i + 1L]])
      i <- i + 2L
    } else if (startsWith(arg, "--edition=")) {
      specs <- c(specs, sub("^--edition=", "", arg))
      i <- i + 1L
    } else {
      kept <- c(kept, arg)
      i <- i + 1L
    }
  }
  # A token that still starts with --edition after the two forms above were
  # taken is a misspelling of the flag, not some other option: parse_args()
  # would absorb it into the parsed list unnoticed and a specification given
  # this way would silently drop its edition. The two accepted forms above
  # are exact, as parse_args() maps options case-sensitively; the refusal
  # reads the prefix ignoring case, because the accepted names differ only
  # in case and a capitalised misspelling drops its edition just the same.
  near_miss <- kept[startsWith(tolower(kept), "--edition")]
  if (length(near_miss) > 0L) {
    rlang::abort(paste0(
      "'--edition' takes a slug=path specification; '", near_miss[[1]],
      "' is no such option."
    ))
  }
  list(specs = specs, kept = kept)
}

#' The engine's edition bounds of one edition slug
#'
#' The published class and range editions and the bounds each narrows the
#' whole-range import to, keyed by the slug the build names its dataset and
#' render output with. `overall` is the unbounded edition: the import as it
#' stands.
#'
#' @param slug One of `reference_edition_slugs()`
#' @return The named list of bounds `calculate_reference_data()` takes as its
#'   `edition`, or NULL for the overall edition
reference_edition_bounds <- function(slug) {
  switch(slug,
    "overall" = NULL,
    "500-999-g" = list(birth_weight_from = 500L, birth_weight_to = 999L),
    "1000-1499-g" = list(birth_weight_from = 1000L, birth_weight_to = 1499L),
    "24-27-weeks" = list(gestational_age_from = 24L, gestational_age_to = 27L),
    "28-31-weeks" = list(gestational_age_from = 28L, gestational_age_to = 31L),
    rlang::abort(paste0(
      "Unknown edition '", slug, "'. Published editions: ",
      paste(reference_edition_slugs(), collapse = ", "), "."
    ))
  )
}

#' The published edition slugs, in build order
#'
#' The five editions of the reference report, overall first: the name each
#' edition's dataset and render output carries, and what the usage and the
#' refusals list.
#'
#' @return A character vector of the five slugs, overall first
reference_edition_slugs <- function() {
  c("overall", "500-999-g", "1000-1499-g", "24-27-weeks", "28-31-weeks")
}

#' Turn edition specifications into slug, path, and engine edition
#'
#' Validates each `slug=path` specification: a slug the set publishes,
#' given once, with a non-empty output path no other edition already names.
#'
#' @param specs Character vector of `slug=path` strings, as
#'   `split_edition_args()` returns them
#' @return A list of entries, each with `slug`, `path`, and `edition` (the
#'   value for `calculate_reference_data()`'s `edition` argument)
parse_edition_specs <- function(specs) {
  seen <- character(0)
  seen_paths <- character(0)
  editions <- list()
  for (spec in specs) {
    eq <- regexpr("=", spec, fixed = TRUE)
    if (eq < 2L) {
      rlang::abort(paste0(
        "Edition specification '", spec, "' is not of the form slug=path."
      ))
    }
    slug <- substr(spec, 1L, eq - 1L)
    path <- substr(spec, eq + 1L, nchar(spec))
    if (!nzchar(path)) {
      rlang::abort(paste0(
        "Edition specification '", spec, "' names no output path."
      ))
    }
    if (slug %in% seen) {
      rlang::abort(paste0(
        "Edition '", slug, "' is specified twice; one dataset per edition."
      ))
    }
    # Two editions writing one path lose the first dataset silently when the
    # loop overwrites it; the build names each edition its own file.
    if (path %in% seen_paths) {
      rlang::abort(paste0(
        "Edition '", slug, "' names output path '", path,
        "', already given to another edition; one output path per edition."
      ))
    }
    edition <- reference_edition_bounds(slug)
    seen <- c(seen, slug)
    seen_paths <- c(seen_paths, path)
    editions[[length(editions) + 1L]] <- list(
      slug = slug,
      path = path,
      edition = edition
    )
  }
  editions
}

#' Refuse what an edition set cannot run against
#'
#' An edition set calculates every edition from one whole-range import, so an
#' import already bounded by birth weight or gestational age is refused
#' outright, and a `--file` output is one no edition calculation would write —
#' each specification names its own path. All of it stands before the import:
#' a refused run must not have paid for one. An empty edition set is the
#' single-dataset build and passes whatever else is given.
#'
#' @param editions The entries `parse_edition_specs()` returns
#' @param birth_weight_from,birth_weight_to Import birth weight bounds, or NULL
#' @param gestational_age_from,gestational_age_to Import gestational age
#'   bounds, or NULL
#' @param output_file The raw `--file` value, or NULL. It is taken before the
#'   spellings `as_null()` turns into NULL, because any given value at all is
#'   one the set would not write.
validate_edition_set <- function(
  editions,
  birth_weight_from = NULL,
  birth_weight_to = NULL,
  gestational_age_from = NULL,
  gestational_age_to = NULL,
  output_file = NULL
) {
  if (length(editions) == 0L) {
    return(invisible(NULL))
  }
  if (length(c(birth_weight_from, birth_weight_to,
               gestational_age_from, gestational_age_to)) > 0L) {
    rlang::abort(paste0(
      "An edition set calculates every edition from one whole-range ",
      "import; run it without the birth weight and gestational age bounds."
    ))
  }
  if (!is.null(output_file)) {
    rlang::abort(paste0(
      "Each edition specification names its own output file; --file is ",
      "not combined with --edition."
    ))
  }
  invisible(NULL)
}
