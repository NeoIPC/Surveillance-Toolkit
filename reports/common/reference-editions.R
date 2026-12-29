#' Edition sets of one whole-range import
#'
#' The shared part of building the reference report's edition set: splitting the
#' repeated `--edition slug=path` and `--unwithheld-twin slug=path`
#' specifications out of the raw command arguments (`parse-args.R` keeps one
#' value per key, so the repeats cannot pass through it), the table that turns an
#' edition slug into the bounds `calculate_reference_data()` narrows the import
#' to, the bounds of a single report as the same edition, which published report
#' a stored dataset is, and the refusals around them. `Generate-ReferenceData.R`,
#' the Reference Report's `_setup.qmd`, and, through `Rscript`, the build script's
#' `Get-NeoIPCReferenceDatasetEdition` read it.

#' Split a repeated slug=path option out of raw arguments
#'
#' Takes the raw trailing arguments and returns the `slug=path`
#' specifications that follow each `option` (in either the separate-word
#' or the `option=spec` form) together with the remaining arguments, so
#' the rest can go through `parse_args()` untouched.
#'
#' @param args Character vector of raw trailing arguments
#' @param option The repeated option, `--edition` or `--unwithheld-twin`
#' @return A list with `specs`, the specification strings in command-line
#'   order, and `kept`, the arguments that are not such specifications
split_edition_args <- function(args, option = "--edition") {
  specs <- character(0)
  kept <- character(0)
  i <- 1L
  while (i <= length(args)) {
    arg <- args[[i]]
    if (identical(arg, option)) {
      if (i == length(args)) {
        rlang::abort(paste(option, "requires a slug=path specification."))
      }
      # An option token is no specification, long or short: swallowing it
      # would push the real specification into parse_args() unnoticed and
      # report the refusal against the wrong token.
      if (startsWith(args[[i + 1L]], "-")) {
        rlang::abort(paste0(
          option, " requires a slug=path specification, not the option '",
          args[[i + 1L]], "'."
        ))
      }
      specs <- c(specs, args[[i + 1L]])
      i <- i + 2L
    } else if (startsWith(arg, paste0(option, "="))) {
      specs <- c(specs, substring(arg, nchar(option) + 2L))
      i <- i + 1L
    } else {
      kept <- c(kept, arg)
      i <- i + 1L
    }
  }
  # A token that still starts with the option after the two forms above were
  # taken is a misspelling of it, not some other option: parse_args()
  # would absorb it into the parsed list unnoticed and a specification given
  # this way would silently drop its edition. The two accepted forms above
  # are exact, as parse_args() maps options case-sensitively; the refusal
  # reads the prefix ignoring case, because a capitalized misspelling drops
  # its edition just the same.
  near_miss <- kept[startsWith(tolower(kept), option)]
  if (length(near_miss) > 0L) {
    rlang::abort(paste0(
      "'", option, "' takes a slug=path specification; '", near_miss[[1]],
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

#' The engine's edition for the bounds of a single report
#'
#' A report of a birth-weight class or gestational-age range is calculated from
#' a whole-range import, whose other patients decide what the report withholds.
#' So its bounds go to `calculate_reference_data()` as the `edition`, never to
#' the import, which the calculation would refuse. Bounds that no published
#' report has are taken as well, and nothing is withheld for them: such a report
#' beside the published ones can give withheld figures back, so it is not for
#' publication.
#'
#' @param birth_weight_from,birth_weight_to The birth weights in whole grams, or
#'   NULL for an open side
#' @param gestational_age_from,gestational_age_to The gestational ages in
#'   completed weeks, or NULL for an open side
#' @return The named list of the bounds given, or NULL where none is
reference_edition_from_bounds <- function(
  birth_weight_from = NULL,
  birth_weight_to = NULL,
  gestational_age_from = NULL,
  gestational_age_to = NULL
) {
  bounds <- list(
    birth_weight_from = birth_weight_from,
    birth_weight_to = birth_weight_to,
    gestational_age_from = gestational_age_from,
    gestational_age_to = gestational_age_to
  )
  # The calculation refuses such bounds too, but only after the import.
  values <- lapply(bounds, function(bound) {
    if (is.null(bound)) return(NULL)
    value <- suppressWarnings(as.numeric(bound))
    if (length(value) != 1L || is.na(value) || value < 0 || value %% 1 != 0) {
      rlang::abort(paste0(
        "'", paste(bound, collapse = ", "), "' is no bound of a birth weight ",
        "in whole grams or of a gestational age in completed weeks."
      ))
    }
    value
  })
  for (of in c("birth_weight", "gestational_age")) {
    from <- values[[paste0(of, "_from")]]
    to <- values[[paste0(of, "_to")]]
    if (!is.null(from) && !is.null(to) && from > to) {
      rlang::abort(paste0(
        "The lower bound ", from, " lies above the upper bound ", to, "."
      ))
    }
  }
  bounds <- bounds[!vapply(bounds, is.null, logical(1))]
  if (length(bounds) > 0L) bounds else NULL
}

#' Which published report has the given bounds
#'
#' @param bounds The named list `reference_edition_from_bounds()` returns
#' @return A slug of `reference_edition_slugs()`, or `"other"` for bounds that
#'   no published report has
reference_edition_slug_of_bounds <- function(bounds) {
  for (slug in reference_edition_slugs()) {
    published <- reference_edition_bounds(slug)
    if (setequal(names(bounds), names(published)) &&
        all(unlist(bounds[names(published)]) == unlist(published))) {
      return(slug)
    }
  }
  "other"
}

#' Which published report a reference dataset is
#'
#' Read from the bounds that the dataset's own options carry, so that a build
#' from a stored dataset names and lays out the report as the one that
#' calculated it did. The bounds alone make no published report: a class that
#' neoipcr calculated from an import of its patients alone has nothing withheld
#' for the published reports' sake, and gives the figures that the published one
#' withholds. Such a dataset of a tagged release, up to `v0.0.0.9008`, has no
#' `withheld` index or does not record that its period is that of a whole-range
#' import. One that a neoipcr between that tag and the next calculated can have
#' both without the withholding, which nothing in it tells, so it is taken for
#' the published report.
#'
#' @param dataset A reference dataset, as `calculate_reference_data()` returns
#'   it or as a file stores it
#' @return A slug of `reference_edition_slugs()`; `"other"` for a class or range
#'   that is no published report; or `"unwithheld"` for the twin that
#'   `calculate_unwithheld_reference_data()` stamps for the audit
reference_edition_slug_of <- function(dataset) {
  if (identical(dataset$metadata$edition_withholding, "unwithheld")) {
    return("unwithheld")
  }
  options <- dataset$metadata$dataset_options
  slug <- reference_edition_slug_of_bounds(reference_edition_from_bounds(
    options$birth_weight_from, options$birth_weight_to,
    options$gestational_age_from, options$gestational_age_to))
  whole_range <- isTRUE(
    dataset$metadata$effective_analysis_period_is_whole_range_import)
  if (slug != "overall" && (is.null(dataset[["withheld"]]) || !whole_range)) {
    return("other")
  }
  slug
}

#' The class or range that a Partner Report compares with
#'
#' Its name in the report's file name, by which the reports of one department
#' against several references are told apart. The bounds of a published report
#' give that report's slug, and any others a name made in the same way.
#'
#' @param dataset A reference dataset, or a department's dataset, whose
#'   reference, where it holds one, is read
#' @return The name, such as `"500-999-g"`, `"from-1500-g"` or
#'   `"24-27-weeks"`; `"overall"` for a reference without bounds; `"none"` for
#'   a department's dataset without a reference
compared_reference_name <- function(dataset) {
  metadata <- if (inherits(dataset, "neoipcr_bnch_ds")) {
    dataset$metadata$ref
  } else if (inherits(dataset, "neoipcr_ref_ds")) {
    dataset$metadata
  }
  if (is.null(metadata)) return("none")
  options <- metadata$dataset_options
  range_name <- function(from, to, unit) {
    if (is.null(from) && is.null(to)) return(NULL)
    paste(c(if (is.null(to)) "from", if (is.null(from)) "to",
            from, to, unit), collapse = "-")
  }
  name <- c(
    range_name(options$birth_weight_from, options$birth_weight_to, "g"),
    range_name(options$gestational_age_from, options$gestational_age_to,
               "weeks"))
  if (is.null(name)) "overall" else paste(name, collapse = ".")
}

#' Refuse a neoipcr that does not withhold in a class or range
#'
#' Asked before the import, which such a run would otherwise pay for. Taking the
#' `edition` argument is not enough: neoipcr took it before it withheld what the
#' published reports together give back, under the same version number, and
#' exports `calculate_unwithheld_reference_data()` only since it does.
require_withholding_neoipcr <- function() {
  if (!"edition" %in% names(formals(neoipcr::calculate_reference_data)) ||
      !"calculate_unwithheld_reference_data" %in% getNamespaceExports("neoipcr")) {
    rlang::abort(paste0(
      "The report of a birth-weight class or gestational-age range, alone or ",
      "in an edition set, needs a neoipcr whose calculate_reference_data() ",
      "takes an edition argument and withholds in it what the published ",
      "reports together would give back. The one loaded does not: it lacks ",
      "the argument or calculate_unwithheld_reference_data()."
    ))
  }
  invisible(NULL)
}

#' What to say of a class's or range's dataset that is no published report
#'
#' @return The caution, as one string
unpublished_edition_caution <- function() {
  paste0(
    "This dataset of a birth-weight class or gestational-age range belongs to ",
    "no published report, so nothing is withheld in it for the published ",
    "reports' sake. Do not publish it or its report: together with the ",
    "published ones, they can give back figures that those withhold."
  )
}

#' Refuse to render an unwithheld twin
#'
#' neoipcr's table functions refuse it too, but a report whose tables are all
#' switched off calls none of them, and its case-mix figures and counts would
#' print what the published report withholds.
#'
#' @param dataset A reference dataset
refuse_unwithheld_dataset <- function(dataset) {
  if (identical(reference_edition_slug_of(dataset), "unwithheld")) {
    rlang::abort(paste0(
      "This dataset is the unwithheld twin of a published one: it holds the ",
      "figures that the published reports withhold, for their audit alone. No ",
      "report is rendered from it."
    ), class = "neoipc_unwithheld_dataset")
  }
  invisible(NULL)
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

#' A path in the one spelling in which two paths of one file are the same
#'
#' `normalizePath()` leaves a path that does not exist yet as it was given: with
#' its dots, on Linux without its directory, and on Windows in its case, though
#' Windows and macOS take two spellings that differ in case for one file. So the
#' three are settled here.
#'
#' @param path Character vector of file paths
#' @return The paths to compare, none of them to open
comparable_path <- function(path) {
  directory <- normalizePath(dirname(path), winslash = "/", mustWork = FALSE)
  relative <- !grepl("^(/|[A-Za-z]:)", directory)
  directory[relative] <- file.path(getwd(), directory[relative])
  parts <- strsplit(directory, "/", fixed = TRUE)
  directory <- vapply(parts, function(part) {
    kept <- character(0)
    for (one in part) {
      if (one == "..") kept <- utils::head(kept, -1L)
      else if (one != ".") kept <- c(kept, one)
    }
    paste(kept, collapse = "/")
  }, character(1))
  tolower(file.path(directory, basename(path)))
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
    if (comparable_path(path) %in% seen_paths) {
      rlang::abort(paste0(
        "Edition '", slug, "' names output path '", path,
        "', already given to another edition; one output path per edition."
      ))
    }
    edition <- reference_edition_bounds(slug)
    seen <- c(seen, slug)
    seen_paths <- c(seen_paths, comparable_path(path))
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

#' Refuse a twin that no edition of the set stands beside
#'
#' The unwithheld twin of an edition holds the figures that the edition's
#' published dataset withholds, and exists for the audit alone, which reads the
#' two side by side. So a twin is written only beside its edition, never over a
#' published dataset's path, and only to a file whose name says what it is. All
#' refusals stand before the import.
#'
#' @param twins,editions The entries `parse_edition_specs()` returns for the
#'   `--unwithheld-twin` and the `--edition` specifications
validate_edition_twins <- function(twins, editions) {
  slugs <- vapply(editions, `[[`, character(1), "slug")
  paths <- comparable_path(vapply(editions, `[[`, character(1), "path"))
  for (twin in twins) {
    if (!grepl("UNWITHHELD", basename(twin$path), fixed = TRUE)) {
      rlang::abort(paste0(
        "The unwithheld twin of '", twin$slug, "' would be written to '",
        twin$path, "', a name that does not tell what the file holds; the ",
        "name must contain UNWITHHELD."
      ))
    }
    if (!twin$slug %in% slugs) {
      rlang::abort(paste0(
        "The unwithheld twin of '", twin$slug, "' is asked for without its ",
        "edition; the audit reads a twin beside its published dataset."
      ))
    }
    if (comparable_path(twin$path) %in% paths) {
      rlang::abort(paste0(
        "The unwithheld twin of '", twin$slug, "' names the path of a ",
        "published dataset, '", twin$path, "'; it needs one of its own."
      ))
    }
  }
  invisible(NULL)
}
