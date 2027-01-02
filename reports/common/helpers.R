# Common helper functions for NeoIPC Surveillance reports
# This file is sourced by all report types

# Write text to a file as UTF-8 with LF line endings, on every platform.
#
# `writeLines(x, "path")` opens the path with file(path, "w") — that is "wt", a TEXT-mode
# connection — and R translates LF to CRLF in text mode on Windows. R's own writeLines
# documentation is explicit: "the default separator is converted to the normal separator for
# that platform (LF on Unix/Linux, CRLF on Windows). For more control, open a binary
# connection and specify the precise value you want written to the file in sep."
#
# `useBytes = TRUE` does NOT prevent this. It only suppresses re-encoding of strings with a
# marked encoding; it has no line-ending semantics at all. Every one of these report writers
# passed useBytes = TRUE and still emitted CRLF on Windows.
#
# It matters because each artifact written here is read by something else — the
# NeoIPC.Reporting .NET service, Quarto, git — so the bytes must not depend on which machine
# produced them. Binary mode writes `sep` literally, which makes sep the single thing deciding
# the line endings; hence stating it rather than leaning on the default.
write_lines_lf <- function(x, path) {
  con <- file(path, open = "wb")
  on.exit(close(con), add = TRUE)
  writeLines(x, con, sep = "\n", useBytes = TRUE)
  invisible(path)
}

parse_locales <- function(x) {
  locales <- NULL
  # split language and territory
  lists <- strsplit(x = x, split = "_")

  for(parts in lists){
    ret <- list()
    if(length(parts) > 1)
    {
      ret$language = parts[1]
      remainder <- parts[2]
      has_language <- TRUE
      has_territory <- TRUE
    } else {
      remainder <- parts[1]
      has_language <- FALSE
      has_territory <- FALSE
    }
    parts <- strsplit(x = remainder, split = "\\.")[[1]]
    if(length(parts) > 1)
    {
      if(has_territory){
        ret$territory = parts[1]
      } else {
        ret$language = parts[1]
      }
      remainder <- parts[2]
      has_codeset <- TRUE
    } else {
      remainder <- parts[1]
      has_codeset <- FALSE
    }
    parts <- strsplit(x = remainder, split = "@")[[1]]
    if(length(parts) > 1)
    {
      ret$modifier <- parts[2]
      has_modifier <- TRUE
    }

    if(has_codeset){
      ret$codeset = parts[1]
    } else if (has_territory) {
      ret$territory = parts[1]
    } else {
      ret$language = parts[1]
    }
    locales <- c(locales, list(ret))
  }
  return(locales)
}

# Sentence-case one glossary term for a language.
#
# Casing is a rendering concern, so it is applied here rather than stored as a second translated key
# beside every term.
#
# Wrapping str_to_sentence() and putting the abbreviations back afterwards was measured against the
# eleven values the retired `_sc` keys held: it reproduces all eleven, and so does this — the same
# answer, reached through a heuristic about which words are "protected" rather than by not damaging
# them in the first place. Title case is where that difference stops being cosmetic: str_to_title()
# cannot be rescued the same way, because "sepsis/BSI" is one whitespace token needing title case on
# one side of the slash and none on the other, and restoring the token undoes both.
sentence_case <- function(text, language) {
  if (!nzchar(text)) return(text)
  # Uppercase the FIRST CHARACTER ONLY, through a locale-aware call so the language's own casing rules
  # apply rather than the process locale's: Turkish `i` becomes `İ` (U+0130), while base toupper()
  # follows the PROCESS locale and yields a plain `I` wherever that locale is not Turkish or the platform
  # lacks it, so its answer would depend on the machine the report renders on.
  # Delegating to ICU also covers locales nobody here has enumerated — Azerbaijani shares the Turkish
  # rule, Lithuanian has its own — and returns a caseless script unchanged with no special case.
  #
  # NEVER str_to_sentence() or str_to_title(), despite the names. Both normalise the WHOLE string, and
  # these terms are largely abbreviations: measured against the values the retired `_sc` keys held,
  # uppercasing the first character alone reproduces 11 of 11, while str_to_sentence() reproduces 10 — it
  # renders "primary sepsis/BSI" as "Primary sepsis/bsi", and str_to_title() renders "AWaRe" as "Aware".
  paste0(stringr::str_to_upper(substr(text, 1, 1), locale = language),
         substr(text, 2, nchar(text)))
}

# The YAML handlers every string resource is read with. YAML 1.1 reads a bare
# yes, no, on, off, y or n as a logical, but in string resources such a word is
# a label (po4a writes a translated label like Yes unquoted), so it stays text;
# only true and false are logicals.
string_resource_handlers <- function() {
  keep_label <- function(x) if (tolower(x) %in% c("true", "false")) as.logical(tolower(x)) else x
  list('bool#no' = keep_label, 'bool#yes' = keep_label)
}

get_string_resources <- function(x) {
  handlers <- string_resource_handlers()

  # Layer 0: glossary (lowest priority — controlled vocabulary)
  glossary_path <- "../../glossary.yaml"
  if (file.exists(glossary_path)) {
    sR <- yaml::read_yaml(glossary_path, handlers = handlers)
  } else {
    sR <- list()
  }
  # Which keys the glossary contributes, captured before anything overrides it: these are the terms whose
  # sentence-case form is derived below rather than translated separately.
  glossary_terms <- names(sR)

  # Layer 1: common (overrides glossary), with the strings of dates and the
  # header, and those of the notice on the translation, in files of their own,
  # which a language can complete by themselves
  sR <- modifyList(sR, yaml::read_yaml("../common.yaml", handlers = handlers))
  sR <- modifyList(sR, yaml::read_yaml("../common-basics.yaml", handlers = handlers))
  sR <- modifyList(sR, yaml::read_yaml("../translation-notice.yaml", handlers = handlers))

  # Layer 2: report-specific (overrides common)
  sR <- modifyList(sR, yaml::read_yaml("content/_sR.yaml", handlers = handlers))

  # Language overrides in the order of the layers, each followed by the
  # override for the language in its territory
  tags <- c(localeObj$language,
            if (!is.null(localeObj$territory))
              paste0(localeObj$language, "_", localeObj$territory))
  for (layer in c("../../glossary.%s.yaml", "../common.%s.yaml",
                  "../common-basics.%s.yaml", "../translation-notice.%s.yaml",
                  "content.%s/_sR.yaml")) {
    for (yaml_path in sprintf(layer, tags)) {
      if (file.exists(yaml_path)) sR <- modifyList(
        sR,
        yaml::read_yaml(file = yaml_path, handlers = handlers))
    }
  }

  # Derive the sentence-case variant of every glossary term, after the whole cascade so it is built from
  # the translation that actually won. Storing these as separate keys meant translating each term twice
  # and duplicating it in every other component's glossary sidebar; worse, the casing axis multiplied
  # against plural forms, so a six-form language would have needed eighteen keys for one term.
  #
  # A term that already carries an explicit `_sc` is left alone — the escape hatch for a rendering the
  # rule cannot produce, and why this runs last rather than first.
  for (term in glossary_terms) {
    if (grepl("_(sc|tc)$", term)) next
    variant <- paste0(term, "_sc")
    if (!is.null(sR[[variant]])) next
    value <- sR[[term]]
    if (is.character(value) && length(value) == 1) {
      sR[[variant]] <- sentence_case(value, localeObj$language)
    }
  }

  return(sR)
}

#' The decimal mark gt prints for a locale
#'
#' One read, called where the report's gt locale is built: the text and the
#' tables carry this mark, and gt is the formatter that knows the comma that
#' French, Turkish, Afrikaans, and Ukrainian take, and the dot that Spanish
#' (Mexico) takes. A text formatter cannot read the mark from the session:
#' the Windows output routines ignore LC_NUMERIC and R's formatting family
#' follows options("OutDec") instead of the locale. The tables take the mark
#' from here and hand gt no locale, since a locale puts its own group mark and
#' grouping over those a call names. Where gt is not installed or does not
#' know the locale, the read stops with an error: no list of languages stands
#' in for the formatter that knows them.
#' @param gt_locale The report's language, or language and territory, as gt
#'   writes a locale.
#' @return The decimal mark gt's formatter prints.
table_decimal_mark <- function(gt_locale) {
  if (!requireNamespace("gt", quietly = TRUE)) {
    rlang::abort(paste0("gt is not installed, and the report's decimal mark ",
                        "is the one gt prints for the report locale."))
  }
  failure <- NULL
  warned <- NULL
  formatted <- withCallingHandlers(
    tryCatch(
      gt::vec_fmt_number(0.5, decimals = 1, locale = gt_locale),
      error = function(e) {
        failure <<- sprintf("gt cannot format a number for the locale %s: %s",
                            gt_locale, conditionMessage(e))
        NULL
      }
    ),
    warning = function(w) {
      warned <<- sprintf("gt does not know the locale %s: %s",
                         gt_locale, conditionMessage(w))
      invokeRestart("muffleWarning")
    }
  )
  # gt 1.4.0 raises an error on an unknown locale, the failure branch above.
  # The warning branch stands guard: were gt ever to warn and then format at
  # some mark of its own, a mark taken from that output would be gt's guess,
  # not the locale's.
  if (!is.null(warned)) {
    rlang::abort(warned)
  }
  if (!is.null(failure)) {
    rlang::abort(failure)
  }
  mark <- gsub("\\p{N}", "", formatted, perl = TRUE)
  if (nchar(mark) != 1L) {
    rlang::abort(sprintf(paste0("gt printed 0.5 for the locale %s with more ",
                                "than one separating character (%s); the ",
                                "prose carries one mark only."),
                         gt_locale, encodeString(mark, quote = "\"")))
  }
  mark
}

# Interpolate {name} placeholders into a TRANSLATED string.
#
# Use this for every string that came out of a catalogue; never glue::glue().
#
# glue() resolves each brace as an R EXPRESSION in the environment given by .envir, which defaults to the
# caller's frame. Report templates come from gettext catalogues that any account signed in to Weblate may
# write, so glue() on one is arbitrary R evaluated at render time with every local binding in scope, inside
# the container that renders clinical reports. Measured, not inferred: a template of "{nchar(secret)}"
# returns 23.
#
# Two mechanisms, because they close different holes and only the pair closes both:
#   glue_safe()        looks each brace up as a NAME and never evaluates, so no expression can run;
#   .envir = emptyenv() leaves nothing to look up but the values supplied here, so no binding can leak.
# glue_safe() alone still reads the caller's frame; emptyenv() alone still evaluates whatever it finds.
#
# The safety lives in this function rather than in an argument repeated at each call site, which is the
# point: the source-string migration adds many more interpolations, and a rule that must be remembered
# every time is a rule that will be missed once. Here, forgetting it is not possible.
#
# Returns a glue object, exactly as glue() did — several call sites rely on that class, and forcing
# character would be an unrelated behaviour change.
interpolate_translation <- function(.template, ...) {
  # Force the supplied values HERE, in this frame, before glue sees them. glue
  # takes `...` as expressions and evaluates them in `.envir`, so passing them
  # through unforced means every argument is looked up in emptyenv() — where a
  # literal survives and a variable cannot. `threshold = sparse_threshold` then
  # fails with "object 'sparse_threshold' not found", naming a variable that is
  # perfectly in scope at the call site, which reads as a scoping bug in the
  # report rather than as an unresolvable argument here. The failure needs a
  # template that references the argument AND data that reaches that branch, so
  # it hides until a footnote finally has cause to fire.
  args <- list(...)
  # Two argument shapes glue accepts and this function must not, both silent.
  # An UNNAMED argument is not data at all — glue takes it as another piece of the
  # template, concatenated onto the end — and do.call splices the forced value into
  # the call it builds, so a value that is itself a symbol or a call is evaluated
  # here, reaching exactly the bindings emptyenv() exists to keep out of reach.
  # A value of length ZERO collapses the whole interpolation to character(0),
  # discarding the literal text with it, so a NULL argument deletes the sentence
  # rather than failing (measured on glue 1.8.1). Both are refused rather than
  # rendered, because either one loses text without saying so.
  if (length(.template) != 1L || is.na(.template))
    rlang::abort(paste0(
      "the template is missing (", length(.template), " value",
      if (length(.template) == 1L) "" else "s",
      ") — glue_safe returns nothing for it, deleting the sentence ",
      "where a key was mistyped or the layer does not carry it."))
  if (length(args) > 0L) {
    names_given <- names(args)
    if (is.null(names_given) || any(!nzchar(names_given)))
      rlang::abort(paste0(
        "every value must be named — an unnamed argument is template text, ",
        "not data."))
    empty <- names_given[lengths(args) == 0L]
    if (length(empty) > 0L)
      rlang::abort(paste0(
        "zero-length value for ", paste(empty, collapse = ", "),
        " — glue would discard the whole string."))
  }
  # `quote = TRUE` is not an option on this do.call, and it is worth knowing why,
  # because it is the obvious-looking way to stop do.call re-evaluating anything.
  # It wraps each argument as `base::quote(<value>)` — an expression where a plain
  # value stood — and that expression is evaluated in `.envir`. emptyenv() has no
  # parent and no bindings, so it cannot resolve `::`, and EVERY call then fails
  # with "could not find function ::". The security property is what breaks it.
  do.call(glue::glue_safe, c(list(.template), args, list(.envir = emptyenv())))
}

# Interpolate into ALREADY-COMPOSED translated text, against an explicit allow-list.
#
# Needed where a string is assembled from several translated fragments and only then scanned for
# placeholders, so the values cannot be passed as named arguments to the call that produced each fragment.
# `allowed` is the complete set of names that text may reference.
#
# Note glue_data_safe() is NOT an allow-list on its own: its data argument is a first lookup that falls
# back to .envir, so without emptyenv() a name absent from the list still resolves against the caller.
# Verified — dropping .envir here lets a template read a caller variable again.
interpolate_composed_translation <- function(.template, allowed) {
  glue::glue_data_safe(allowed, .template, .envir = emptyenv())
}

# Prepare a finished text for a Quarto chunk option, so that the text arrives
# as it is written: every run of white space, line breaks included, becomes
# one space, and every backslash is doubled. The doubling is what the option's
# own reading undoes; quotation marks and everything else Quarto and Pandoc
# carry unchanged, so nothing else is touched. Applied once, to the finished
# text — never to parts, where a second pass would double the doubling.
chunk_option_text <- function(text) {
  gsub("\\", "\\\\", gsub("[[:space:]]+", " ", text), fixed = TRUE)
}

get_localised_path <- function(file_name, language, territory) {
  if (!is.null(territory)) {
    yaml_path <- paste0("content.", language, "_", territory, "/", file_name)
    if(file.exists(yaml_path)) {
      return(yaml_path)
    }
  }

  yaml_path <- paste0("content.", language, "/", file_name)
  if(file.exists(yaml_path)) {
      return(yaml_path)
  }

  return(paste0("content/", file_name))
}

include_localised <- function(file_name) {
  cat(
    sep = "\n",
    knitr::knit_child(
      text = readr::read_file(
        get_localised_path(
          file_name,
          localeObj$language,
          localeObj$territory)),
      quiet = TRUE)
  )
}

#' Knit a report's shared file from reports/common/ by its path relative to the
#' report directory
#'
#' get_localised_path() reaches only a report's own content.<language>[/
#' _<territory>] and content/, so a file shared by all reports, whose prose comes from
#' the string resources and so needs no localized copies, cannot go through
#' include_localised(). Each report sits one level under reports/, so "../common/"
#' resolves the same way from every report's directory.
#'
#' @param file_name The file's name as it stands in reports/common/
#' @return Nothing; the knitted file is written to the output.
include_shared <- function(file_name) {
  cat(
    sep = "\n",
    knitr::knit_child(
      text = readr::read_file(paste0("../common/", file_name)),
      quiet = TRUE)
  )
}

# The base of the address of a release page of the infectious-agent list: the
# repository's releases carry the tag `infectious-agents-v` before the version.
# The address is no translation string; this constant and the stored version
# build it alone.
infectious_agents_release_url_base <-
  "https://github.com/NeoIPC/Surveillance-Toolkit/releases/tag/infectious-agents-v"

# The address of the part of the list's README that names the list's own sources:
# as that release has it, or, where no release is known, as the list has it now.
infectious_agents_sources_url <- function(version) {
  paste0("https://github.com/NeoIPC/Surveillance-Toolkit/blob/",
         if (is.null(version)) "main" else paste0("infectious-agents-v", version),
         "/metadata/common/infectious-agents/README.md#data-sources")
}

# NEOIPC-PERMANENT(infectious-agents-release-from-metadata): a stored dataset
# predates the metadata's release member and stores no release forever, so its
# tables keep the sentence that names the list alone; no deployment can change
# what a persisted dataset holds.

#' The release of the infectious-agent list that every dataset stores alike
#'
#' A dataset that stores no release, and two that name different ones, leave no
#' single answer to give.
#'
#' @param dataset_metadata The metadata of the datasets a report is built from: the
#'   Reference Report passes `list(reference_data$metadata)`, and the Partner Report
#'   its own and the reference dataset's metadata,
#'   `list(benchmark_data$metadata$own, benchmark_data$metadata$ref)`; the reference's
#'   entry is NULL where no comparison was merged, and no dataset stands behind it.
#' @return The version, or NULL.
stored_infectious_agents_release <- function(dataset_metadata) {
  dataset_metadata <- dataset_metadata[
    !vapply(dataset_metadata, is.null, logical(1))]
  versions <- unique(vapply(dataset_metadata, function(metadata) {
    version <- metadata$infectious_agent_tables$version
    if (is.character(version) && length(version) == 1L &&
        !is.na(version) && nzchar(version)) version else ""
  }, character(1L)))
  if (length(versions) == 1L && nzchar(versions)) versions else NULL
}

#' The shared source note under each infectious-agent table
#'
#' Says that the table's groups come from the NeoIPC list of infectious agents,
#' and, where it prints names of the list's sources as well, that these stand in
#' the closing section. The section's name is filled from the report's own
#' heading string, so the note and the heading stay in step through translation.
#'
#' Where every dataset the table reads stores the same release of the list, the
#' note names it too, hyperlinked to that release's page: which infectious agents
#' a reporting group holds cannot otherwise be looked up.
#'
#' @param gt_tbl The table the note goes under.
#' @param dataset_metadata As `stored_infectious_agents_release()` takes it.
#' @param table_data The rows the table prints.
#' @return The table with the note added.
add_infectious_agents_source_note <- function(gt_tbl, dataset_metadata,
                                              table_data) {
  version <- stored_infectious_agents_release(dataset_metadata)
  names_printed <- ia_prints_names(table_data)
  if (is.null(version)) {
    return(gt::tab_source_note(
      gt_tbl,
      source_note = if (names_printed) interpolate_translation(
        sR$infectious_agents_source_note,
        section = sR$headings$sources_and_attributions) else
          sR$infectious_agents_groups_note))
  }
  release <- paste0(
    "[", version, "](", infectious_agents_release_url_base, version, ")")
  gt::tab_source_note(
    gt_tbl,
    source_note = gt::md(if (names_printed) interpolate_translation(
      sR$infectious_agents_source_note_release,
      release = release,
      section = sR$headings$sources_and_attributions) else
        interpolate_translation(
          sR$infectious_agents_groups_note_release, release = release)))
}

#' Whether a department has something to print in a table of infections over days
#'
#' A rate, one of 0 included, is a result to compare. A count stands for itself:
#' an infection without a day of its device, or without a patient-day, has no
#' rate, and the report prints it all the same.
#'
#' @param table The table of the department's dataset, joined with a reference's
#'   or alone, NULL where there is none.
#' @return TRUE where a row has a rate or a count above 0.
has_rate_or_count <- function(table) {
  any(!is.na(table$pooled_own)) || any(table$n_own > 0, na.rm = TRUE)
}

#' Where the report uses each source of its closing section
#'
#' A source stands there only for what the report prints: a kind of infection, a
#' group, or a name that comes from it. This reads that off the tables that print
#' and off their rows.
#'
#' @param agent_tables The tables of infectious agents, their rows under the
#'   label of each table's chunk, NULL for one that does not print.
#' @param bsi_kinds Whether the table of incidence densities prints the kinds of
#'   primary sepsis/BSI that recognized pathogens and common commensals tell
#'   apart.
#' @param risk_factors The factors in the rows of the table of risk and
#'   protective factors, or NULL where it does not print.
#' @param antibiotic_use Whether the table of antibiotic use prints.
#' @param surgical_procedures Whether the table of surgical procedures prints,
#'   beneath which a note names a code of WHO's classification.
#' @param income_groups Whether the title page groups countries by income.
#' @return A list by the ids of the section's sources, without those that the
#'   report does not use: the labels of the tables that use each, and
#'   "title-page" for the title page.
places_of_sources <- function(agent_tables, bsi_kinds, risk_factors,
                              antibiotic_use, surgical_procedures,
                              income_groups) {
  agent_tables <- Filter(Negate(is.null), agent_tables)
  sources <- lapply(agent_tables, ia_row_sources)
  tables_with <- function(source) {
    names(sources)[vapply(sources, \(of_rows) source %in% of_rows, logical(1))]
  }
  # NEOIPC-PERMANENT(dataset-format): the list in neoipcr 0.0.0.9008 took LPSN's
  # names without asking which the List of Recommended Names prefers, and a
  # dataset of that release, whose rows have no identities, outlives every release.
  follows_lorn <- names(agent_tables)[vapply(
    agent_tables, \(rows) "node_id" %in% names(rows), logical(1))]
  aware <- c(
    if (any(c("a", "w", "r") %in% risk_factors)) "tbl-risk-density-rates",
    if (antibiotic_use) "tbl-antibiotic-utilization")
  Filter(length, list(
    nhsn = if (bsi_kinds) "tbl-incidence-density-rates",
    neoipc_list = tables_with("neoipc_list"),
    ecdc = tables_with("neoipc_list"),
    lpsn = tables_with("lpsn"),
    lorn = intersect(tables_with("lpsn"), follows_lorn),
    mycobank = tables_with("mycobank"),
    ictv = tables_with("ictv"),
    aware = aware,
    atc = if (antibiotic_use) "tbl-antibiotic-utilization",
    ichi = if (surgical_procedures) "tbl-surgical-procedure-rates",
    world_bank = if (income_groups) "title-page"))
}

#' Join names, or references to tables, as a sentence lists them
#'
#' The conjunction, the separator of the names before the last, and the pattern
#' that a list of three or more follows are string resources, so a translated
#' report joins them in its own language.
#'
#' @param names The names, in their order.
#' @param sR The string resources.
#' @param words The strings that join them: `and`, `listJoin`, and
#'   `listSeparator`.
#' @return One string, or `names` as they are where there is at most one.
join_names <- function(names, sR, words = sR$headerList) {
  n <- length(names)
  if (n <= 1L) return(names)
  if (n == 2L) return(paste0(names[[1L]], words$and, names[[2L]]))
  as.character(interpolate_translation(
    words$listJoin, .open = "{", .close = "}",
    rest = paste(names[-n], collapse = words$listSeparator),
    last = names[[n]]))
}

#' The formula of a rate, as a table's footnote prints it
#'
#' "name = numerator / denominator × factor". A formula never wraps by itself,
#' so a long one runs over the edge of the page. A numerator or a denominator
#' that would make the formula longer than a line of a portrait page therefore
#' stands in lines of its own, broken where the language allows it.
#'
#' @param name,numerator,denominator The formula's words, as translated.
#' @param factor The number the fraction is multiplied by, as printed.
#' @return The formula as Markdown, for `gt::tab_footnote()`.
rate_formula <- function(name, numerator, denominator, factor) {
  # A portrait page's text is 160 mm wide. In the footnotes' type, a line of
  # 110 characters takes up to 135 mm in Latin script and up to 150 mm in
  # Cyrillic, the equals sign and the factor included.
  width <- max(40L, 110L - nchar(name, type = "width"))
  in_lines <- function(text) {
    lines <- strsplit(stringr::str_wrap(text, width), "\n", fixed = TRUE)[[1L]]
    lines <- paste0("\\text{", lines, "}")
    if (length(lines) == 1L) return(lines)
    paste0("\\begin{gathered}", paste(lines, collapse = "\\\\"),
           "\\end{gathered}")
  }
  gt::md(paste0(
    "$$\\text{", name, "} = \\frac{", in_lines(numerator), "}{",
    in_lines(denominator), "} \\times ", factor, "$$"))
}

# The World Bank income classes' codes, as neoipcr reads them, and the keys their
# labels carry in the string resources. The codes' order is the reports': high,
# upper middle, lower middle, low, then the classes they do not know, and last
# the countries without a class. The title page's list and the two reports'
# notes of their classes keep this order; a translated label never decides it.
world_bank_class_keys <- c(
  H = "high_income",
  UM = "upper_middle_income",
  LM = "lower_middle_income",
  L = "low_income")

# Whether format_countries() names an income group for a list of countries:
# where one of them has a class that the reports know. A list without the class
# column, or whose classes are all missing, names none.
names_an_income_group <- function(countries) {
  any(gsub("\\s+", "", countries[["wb_class"]]) %in%
        names(world_bank_class_keys))
}

get_localised_world_bank_class_names <- function(x) {
  x |>
    purrr::map_chr(
      \(x) {
        if (is.na(x) || !nzchar(trimws(x))) return(sR$not_available)
        key <- world_bank_class_keys[as.character(x)]
        val <- if (is.na(key)) NULL else sR$worldBankClassNames[[key]]
        if(is.null(val)) x else val
      })
}

# The name the title page's list of countries gives one income group, decided
# by the group's place in that list's order: the translated label of a known
# class, the word for a missing class for the countries without one, and the
# code itself for a class the reports do not know.
income_group_label <- function(key, class_order) {
  if (class_order == 5L) return(key)
  if (class_order == 6L) return(sR$not_available)
  name <- world_bank_class_keys[key]
  val <- if (name %in% names(sR$worldBankClassNames))
    sR$worldBankClassNames[[name]]
  if (is.null(val) || is.na(val)) sR$not_available else val
}

# The localized names of a dataset's classes, joined for a sentence: the known
# classes in the order of the title page's list, that of
# `world_bank_class_keys`, and the others, unknown classes and a missing class
# among them, in the order the argument carries them. The two reports' notes
# of their classes name them here, so no note's own sort and no translated
# name decides that order. Both notes hand in what their own unique-and-sort
# step kept: the Partner's filter drops the missing class, and the Reference's
# `sort()` drops it, so what arrives here is what each note reads.
localised_world_bank_class_list <- function(classes) {
  rank <- match(as.character(classes), names(world_bank_class_keys))
  known <- as.character(classes)[!is.na(rank)]
  rest <- as.character(classes)[is.na(rank)]
  known <- known[order(rank[!is.na(rank)])]
  c(known, rest) |>
    get_localised_world_bank_class_names() |>
    paste(collapse = ", ")
}

# The validation exception list a render applies, read by neoipcr's own reader
# so the file is checked once, the same way, wherever it is consumed. A path
# given explicitly must exist: neoipcr refuses a missing file like any other
# invalid list, so a mistyped path cannot silently drop every exception and
# remove the records it was meant to keep. With no path, the result is
# `FALSE` — no list, every flagged record removed — the value
# `dhis2_dataset_options(include_invalid_patients =)` takes without a list.
# No file is looked for then: a list changes the figures, so only one that the
# caller names counts.
get_validation_exceptions <- function(x) {
  if (!is.null(x))
    return(neoipcr::read_validation_exceptions(x))
  logInfo("No list of validation exceptions was named, so nothing that the validation finds is exempted.",
          namespace = "report-common")
  FALSE
}

# The production NeoIPC DHIS2 host. neoipcr (the library) no longer defaults to
# any deployment's host — it is a public library for any NeoIPC instance — so
# the deployment default lives here in the report tooling. Host precedence is
# explicit `hostname` argument > `NEOIPC_DHIS2_HOST` env var > this production
# default, so a plain render still targets production while a dev/staging render
# can redirect via the env var without passing `--host`.
NEOIPC_PRODUCTION_DHIS2_HOST <- "neoipc.charite.de"

get_connection_options <- function(scheme = NULL, hostname = NULL,
                                    port = NULL, path = NULL) {
  args <- list()
  if (!is.null(scheme)) args$scheme <- scheme
  # Apply the production default only when NEITHER an explicit host NOR the env var
  # is set — otherwise the middle (env) tier is unreachable and an env-redirected
  # render without --host would silently hit production.
  env_host <- Sys.getenv("NEOIPC_DHIS2_HOST", unset = "")
  args$hostname <- if (!is.null(hostname)) hostname
                   else if (nzchar(env_host)) env_host
                   else NEOIPC_PRODUCTION_DHIS2_HOST
  if (!is.null(port)) args$port <- port
  if (!is.null(path)) args$path <- path
  do.call(neoipcr::dhis2_connection_options, args)
}

#' What keeps an address from serving as the base of the Tracker Capture
#' links, as `get_tracker_capture_base()` states it in a refusal.
#'
#' The address is accepted when its raw text matches, as a whole, the shape
#' `get_tracker_capture_base()` describes. Otherwise the defect is named by
#' category, never by quoting the address or any part of it.
#' @param x The address, as a caller handed it over
#' @return NULL when the address is accepted, otherwise a verb phrase naming
#'   the defect ("contains whitespace")
base_url_defect <- function(x) {
  if (!is.character(x) || length(x) != 1L || is.na(x))
    return("is not a single text value")
  # Matched as bytes, so a character outside ASCII matches none of the ranges
  # and an invalid encoding cannot raise an error that would bypass the
  # classed refusal.
  shape <- regmatches(x, regexec(paste0(
    "\\A(?i:https?)://",
    "[A-Za-z0-9_-]+(?:\\.[A-Za-z0-9_-]+)*\\.?",
    "(?::([0-9]{1,5}))?",
    "(?:/(?:[A-Za-z0-9._~-]|%[0-9A-Fa-f]{2})*)*\\z"),
    x, perl = TRUE, useBytes = TRUE))[[1]]
  valid_port <- function(port) {
    number <- as.integer(port)
    number >= 1L && number <= 65535L
  }
  if (length(shape) == 2L && (!nzchar(shape[2]) || valid_port(shape[2])))
    return(NULL)

  if (grepl("[[:space:]]", x, useBytes = TRUE))
    return("contains whitespace")
  if (!grepl("^[Hh][Tt][Tt][Pp][Ss]?://", x, useBytes = TRUE))
    return("does not begin with `http://` or `https://`")
  if (grepl("@", x, fixed = TRUE, useBytes = TRUE))
    return(paste("contains an `@`, which is refused wherever it stands, since",
                 "before the host it introduces a user name or password"))
  if (grepl("[?#]", x, useBytes = TRUE))
    return("carries a query or a fragment (a `?` or a `#`, even an empty one)")
  authority <- sub("/.*$", "", sub("^[^:]*://", "", x, useBytes = TRUE),
                   useBytes = TRUE)
  if (startsWith(authority, "["))
    return("names its host by a bracketed literal, such as an IPv6 address")
  host <- sub(":.*$", "", authority, useBytes = TRUE)
  if (!nzchar(host))
    return("names no host")
  if (!grepl("\\A[A-Za-z0-9_-]+(?:\\.[A-Za-z0-9_-]+)*\\.?\\z", host,
             perl = TRUE, useBytes = TRUE))
    return(paste("has a host that is not made of dot-separated labels of",
                 "ASCII letters, digits, hyphens, and underscores"))
  if (grepl(":", authority, fixed = TRUE, useBytes = TRUE)) {
    port <- sub("^[^:]*:", "", authority, useBytes = TRUE)
    if (!grepl("\\A[0-9]{1,5}\\z", port, perl = TRUE, useBytes = TRUE) ||
        !valid_port(port))
      return("has a port that is not a number from 1 to 65535")
  }
  paste("has a path with a character other than ASCII letters, digits, `-`,",
        "`.`, `_`, `~`, and a `%` followed by two hexadecimal digits")
}

#' The Tracker Capture address the Validation Report's patient links start
#' from.
#'
#' The links go where the report's readers reach DHIS2: `public_base_url`
#' when the caller gives it, as a render that reads the data over an address
#' inside its own network does, and otherwise the address the data is read
#' from, the API base URL of `connection_options` with its trailing slashes and
#' then a trailing `/api` removed from its path.
#'
#' Either address must match, on its raw text and as a whole, this shape, or
#' the render is refused with an error of class
#' `neoipc_invalid_dhis2_public_base_url`:
#'
#' - `http://` or `https://`, the scheme in any case;
#' - a host of dot-separated labels of ASCII letters, digits, hyphens, and
#'   underscores, optionally ending in a dot, which admits a host name or an
#'   IPv4 address;
#' - optionally `:` and a port from 1 to 65535;
#' - a path of `/`-separated segments of ASCII letters, digits, `-`, `.`, `_`,
#'   `~`, and `%` followed by two hexadecimal digits.
#'
#' So no whitespace, user name or password, query or fragment (an empty `?` or
#' `#` included), bracketed host such as an IPv6 literal, or any other
#' character. The address is written as it stands into a Markdown link
#' destination, which Pandoc's Markdown reader ends at an unbalanced `)`,
#' takes a space before a quote as the start of a link title, collapses other
#' whitespace, and percent-encodes whitespace, `<`, `>`, `|`, `"`, `{`, `}`,
#' `[`, `]`, `^`, and the backtick, so an address outside the shape could yield
#' a link that opens somewhere else; the shape is stricter than those
#' characters, deliberately. The raw text is checked rather than what a URL
#' parser makes of it, because the link carries the text, and a parser
#' normalizes: curl reports no query for an empty `?`.
#'
#' A refusal names the defect but never repeats the address or any part of
#' it, since a refused address can carry a password. The condition carries
#' the defect in its `defect` field as well, as `base_url_defect()` words it.
#' @param public_base_url The `dhis2PublicBaseUrl` parameter: `NULL` or `""`
#'   when it is not given, and otherwise expected to be a single string
#' @param connection_options The connection options the data is read with, as
#'   `get_connection_options()` returns them; only `base_url` is read
#' @return The address with any trailing slashes removed and
#'   `/dhis-web-tracker-capture/index.html` appended
get_tracker_capture_base <- function(public_base_url, connection_options) {
  expected_shape <- paste(
    "Give `http://` or `https://`, a host name or IPv4 address, an optional",
    "port, and any context path, with no user name, password, query, or",
    "fragment.")
  if (is.null(public_base_url) || identical(public_base_url, "")) {
    base <- connection_options$base_url
    # Split at the end of the authority so that only the path loses its
    # trailing `/api`, never a host of that name.
    parts <- if (is.character(base) && length(base) == 1L && !is.na(base))
      regmatches(base, regexec("^([^/]*//[^/]*)(.*)$", base, useBytes = TRUE))[[1]]
    if (length(parts) == 3L)
      base <- paste0(parts[2], sub("/api$", "", sub("/+$", "", parts[3])))
    defect <- base_url_defect(base)
    if (!is.null(defect))
      rlang::abort(
        c("The address the data is read from cannot serve as the base of the Tracker Capture links.",
          x = paste0("The connection address ", defect, "."),
          i = paste("Pass `dhis2PublicBaseUrl` (`-Dhis2PublicBaseUrl` with",
                    "`Build-ValidationReport.ps1`) with the address at which the",
                    "report's readers reach DHIS2."),
          i = expected_shape),
        class = "neoipc_invalid_dhis2_public_base_url",
        defect = defect)
  } else {
    base <- public_base_url
    defect <- base_url_defect(base)
    if (!is.null(defect))
      rlang::abort(
        c("`dhis2PublicBaseUrl` must be an http or https base URL.",
          x = paste0("The value given ", defect, "."),
          i = expected_shape),
        class = "neoipc_invalid_dhis2_public_base_url",
        defect = defect)
  }
  paste0(sub("/+$", "", base), "/dhis-web-tracker-capture/index.html")
}

#' The templates the Validation Report renders a validation rule's findings
#' with
#'
#' Every rule has a `description`. A rule whose findings are of several cases
#' that one sentence cannot say has a further complete sentence for each:
#' rule 18 for missing patient days; rule 20 for an infectious agent without a
#' name, and for one recorded as causing a secondary sepsis, with a name and
#' without; rule 52 for an entry without a substance; rule 53 for days above
#' the patient days and not above the antibiotic days; and rule 55 for
#' infectious agents beside an answer other than Yes and beside no answer. `problem_info` in the report's `_mapping.qmd` gives each
#' case its sentence.
#' @param rule_id A validation rule id
#' @return The keys of the rule's templates in its entry under `problems` in
#'   the Validation Report's string resources
validation_rule_template_keys <- function(rule_id)
  c("description",
    if (rule_id == 18L) "description_missing",
    if (rule_id == 20L) c("description_name_missing", "description_secondary_bsi",
                          "description_secondary_bsi_name_missing"),
    if (rule_id == 52L) "description_substance_missing",
    if (rule_id == 53L) "description_patient_days",
    if (rule_id == 55L) c("description_unexpected", "description_unanswered"))

#' Check that the Validation Report's string resources carry sentences for
#' exactly the validation rules neoipcr defines
#'
#' The rules live in neoipcr; the sentences that render their findings live in
#' the report's string resources, under `problems`, keyed by rule id. Both
#' directions abort the render with an error that names the rules concerned:
#'
#' 1. A rule in `rule_ids` whose entry is not a mapping holding its templates,
#'    as [validation_rule_template_keys()] lists them, and its `summary`, each
#'    a single non-empty string, aborts with an error of class
#'    `neoipc_validation_rule_without_text`: its findings would render as a
#'    blank line, and the report's header, which names a rule it did not apply
#'    by its summary, would fail.
#' 2. A rule the string resources carry sentences for that is not in
#'    `rule_ids` aborts with an error of class
#'    `neoipc_validation_rule_text_without_rule`: the reporting service offers
#'    its callers the rules the string resources list, and
#'    `neoipcr::validate()` aborts on an id it does not know, so the mismatch
#'    fails every render rather than only one that selects the rule.
#'
#' The check reads nothing but its arguments, so the report runs it before it
#' reads any data.
#' @param sR String resources
#' @param rule_ids The validation rule ids, as `neoipcr::validation_rule_ids()`
#'   lists them
#' @return NULL, invisibly, when the string resources and the ids match
check_validation_rule_texts <- function(sR, rule_ids) {
  has_text <- function(rule_id) {
    entry <- sR$problems[[as.character(rule_id)]]
    is.list(entry) && all(vapply(
      c(validation_rule_template_keys(rule_id), "summary"),
      \(field) is.character(entry[[field]]) && length(entry[[field]]) == 1L &&
        nzchar(entry[[field]]),
      logical(1)))
  }
  unsentenced <- rule_ids[!vapply(rule_ids, has_text, logical(1))]
  if (length(unsentenced) > 0L)
    rlang::abort(
      sprintf(
        "The string resources carry no complete description and summary for validation rule(s) %s.",
        paste(unsentenced, collapse = ", ")),
      class = "neoipc_validation_rule_without_text")
  unruled <- setdiff(names(sR$problems), as.character(rule_ids))
  if (length(unruled) > 0L)
    rlang::abort(
      sprintf(
        "The string resources carry sentences for validation rule(s) %s, which neoipcr does not define.",
        paste(unruled, collapse = ", ")),
      class = "neoipc_validation_rule_text_without_rule")
  invisible(NULL)
}

#' Check the Validation Report's rule sentences against the context the
#' formatter gives them
#'
#' A placeholder in a rule's sentence must be a field the rule records, as
#' `neoipcr::validation_rule_context_fields()` declares them, or a label the
#' formatter adds for the rule, as the `context_decorations` table in the
#' Validation Report's `_mapping.qmd` names it, or a list of all rows of the
#' finding, as `context_lists()` there names it; any other placeholder would
#' fail inside the interpolation on the first finding that reaches the
#' sentence. The checks run in five directions and read their arguments, the
#' rules neoipcr declares, and — at the default of `source_sentences` — the
#' English source file, but no surveillance data, so the report runs them
#' before the import. Each aborts with an error naming the rule and the
#' placeholder, field, or label map concerned — except the refusal of a value
#' its label map holds no string for, which names the map and the values:
#'
#' 1. A decoration whose field the rule does not record, whose label map is
#'    not in `maps`, whose map carries a value with no single string behind
#'    it (a mistyped key in `label_maps()` reads as nothing), or whose
#'    placeholder none of the rule's sentences names.
#' 2. A fallback naming a field the rule does not record.
#' 3. A case read from a field the rule does not record, by which the finding
#'    would get the explanation of another problem.
#' 4. A list without the string of its items, or whose items name a field that
#'    one of its rules does not record.
#' 5. A sentence naming a placeholder the rule neither records nor decorates nor
#'    fills with a list.
#'
#' Direction 1 reads `source_sentences`, the English source file's entries,
#' rather than `sentences`: it guards the table itself, and a translation that
#' words a sentence without the label still renders, since an unused value is
#' simply not interpolated.
#' @param sentences The `problems` sub-list of the report's string resources
#'   (the rule entries themselves), as [get_string_resources()] resolves them
#' @param rule_ids The validation rule ids, as `neoipcr::validation_rule_ids()`
#'   lists them
#' @param decorations The `context_decorations` table of `_mapping.qmd`
#' @param fallbacks The `context_fallbacks` table of `_mapping.qmd`
#' @param maps The label maps, as `label_maps()` in `_mapping.qmd` returns them
#' @param case_fields The fields a finding's case is read from, by rule, as
#'   `case_fields` in `_mapping.qmd` lists them
#' @param lists The placeholders that list every row of a finding, with their
#'   rules and the string of an item, as `context_lists()` in `_mapping.qmd`
#'   returns them
#' @param source_sentences The rule entries under `problems` of the English
#'   source file `content/_sR.yaml`, read with
#'   [string_resource_handlers()] as the render reads it
#' @return NULL, invisibly, when every placeholder the sentences name is
#'   recorded, decorated, or a list, every case and every list is read from
#'   recorded fields, and every decoration and fallback stands on a recorded
#'   field and a complete label map
check_validation_rule_contexts <- function(sentences, rule_ids, decorations,
                                           fallbacks, maps, case_fields, lists,
                                           source_sentences = yaml::read_yaml(
                                             "content/_sR.yaml",
                                             handlers = string_resource_handlers())$problems) {
  context_fields <- neoipcr::validation_rule_context_fields()
  # The brace placeholders of a sentence. The pattern is warranted here: this
  # scans placeholders in strings a gettext or YAML read has already parsed.
  placeholders <- function(text)
    unique(gsub("[{}]", "", unlist(regmatches(text, gregexpr("\\{[^{}]+\\}", text)))))
  for (i in seq_len(nrow(decorations))) {
    decoration <- decorations[i, ]
    if (!decoration$field %in% context_fields[[as.character(decoration$rule_id)]])
      rlang::abort(sprintf(
        "The decoration of validation rule %d reads the field `%s`, which the rule does not record.",
        decoration$rule_id, decoration$field))
    if (!is.list(maps[[decoration$labels]]))
      rlang::abort(sprintf(
        "The decoration of validation rule %d looks its labels up in `%s`, which is not one of the label maps.",
        decoration$rule_id, decoration$labels))
    unlabelled <- names(Filter(
      function(label) !(is.character(label) && length(label) == 1L), maps[[decoration$labels]]))
    if (length(unlabelled) > 0L)
      rlang::abort(sprintf(
        "The label map `%s` carries no label for the value(s) %s.",
        decoration$labels, paste(unlabelled, collapse = ", ")))
    named_by <- placeholders(unlist(
      source_sentences[[as.character(decoration$rule_id)]][
        validation_rule_template_keys(decoration$rule_id)]))
    if (!decoration$placeholder %in% named_by)
      rlang::abort(sprintf(
        "The decoration of validation rule %d fills the placeholder `%s`, which none of the rule's sentences names.",
        decoration$rule_id, decoration$placeholder))
  }
  # A fallback replaces one recorded field by another, so both must be fields
  # the rule records.
  for (i in seq_len(nrow(fallbacks))) {
    fallback <- fallbacks[i, ]
    unrecorded <- setdiff(c(fallback$field, fallback$fallback),
                          context_fields[[as.character(fallback$rule_id)]])
    if (length(unrecorded) > 0L)
      rlang::abort(sprintf(
        "The fallback of validation rule %d reads field(s) the rule does not record: %s.",
        fallback$rule_id, paste(unrecorded, collapse = ", ")))
  }
  for (rule_id in names(case_fields)) {
    unrecorded <- setdiff(case_fields[[rule_id]], context_fields[[rule_id]])
    if (length(unrecorded) > 0L)
      rlang::abort(sprintf(
        "The cases of validation rule %s are read from field(s) the rule does not record: %s.",
        rule_id, paste(unrecorded, collapse = ", ")))
  }
  for (placeholder in names(lists)) {
    item <- lists[[placeholder]]$item
    if (!(is.character(item) && length(item) == 1L && nzchar(item)))
      rlang::abort(sprintf("The list `%s` has no string for its items.", placeholder))
    for (rule_id in lists[[placeholder]]$rules) {
      unrecorded <- setdiff(placeholders(item), context_fields[[as.character(rule_id)]])
      if (length(unrecorded) > 0L)
        rlang::abort(sprintf(
          "The items of the list `%s` name field(s) validation rule %d does not record: %s.",
          placeholder, rule_id, paste(unrecorded, collapse = ", ")))
    }
  }
  for (rule_id in rule_ids) {
    entry <- sentences[[as.character(rule_id)]]
    listed <- names(Filter(\(list) rule_id %in% list$rules, lists))
    stray <- setdiff(
      placeholders(unlist(entry[validation_rule_template_keys(rule_id)])),
      c(context_fields[[as.character(rule_id)]], listed,
        decorations$placeholder[decorations$rule_id == rule_id]))
    if (length(stray) > 0L)
      rlang::abort(sprintf(
        "The sentence(s) of validation rule %d name placeholder(s) the rule does not record: %s.",
        rule_id, paste(stray, collapse = ", ")))
  }
  invisible(NULL)
}

#' The labels of the record kinds that neoipcr's validation and reconciliation
#' summaries count
#'
#' @param sR String resources
#' @return A named character vector: the labels of `patients`, `enrollments`,
#'   and `events`, the levels of a summary's `record_kind`
record_kind_labels <- function(sR) {
  strings <- sR$`tbl-validation-summary`
  c(patients = strings$patients, enrollments = strings$admissions, events = strings$forms)
}

#' The label of an entry in a report's header or overview list
#'
#' The entry's name in the translated `term_label` template, which carries
#' the punctuation the report's language puts after a label (a French
#' translation writes a no-break space before the colon), as the term of a
#' Markdown definition list. The name is a translated string and is escaped
#' as one.
#' @param term The entry's name, a translated string
#' @param sR String resources
#' @return The label as Markdown text
term_label <- function(term, sR)
  as.character(interpolate_translation(sR$term_label, term = escape_markdown_translation(term)))

# The abbreviations a report's tables explain, each paired with the glossary
# term holding its expansion. HAP is not among them because these two reports
# print it nowhere, and the resistance descriptors the interpretation texts
# use (3GCR, CARBR, COLR, MRSA, VRE, ESBL and the like) name categories no
# table footnote of these reports expands.
abbreviation_expansion <- list(
  bsi = "bloodstream_infection",
  cvc = "central_venous_catheter",
  inv = "invasive_ventilation",
  niv = "non_invasive_ventilation",
  nec = "necrotizing_enterocolitis",
  pvc = "peripheral_venous_catheter",
  ssi = "surgical_site_infection"
)

# The abbreviations the render has explained so far: under each key of
# `abbreviation_expansion`, the printed forms in lower case, since a
# translated report prints the translated abbreviation in one table and the
# English one in another. helpers.R is sourced once at the start of every
# render, so this environment is empty when a render begins and fills as the
# tables print.
abbreviations_explained <- new.env(parent = emptyenv())

# Whether a catalogue writes the term itself where the abbreviation stands, as
# the Ukrainian "інфекція кровотоку" for BSI: more than one word, in small
# letters, without two capitals in a row. "інвазивна ШВЛ" for INV holds an
# abbreviation. A script without letter case has no small letters, so its
# forms count as abbreviations.
spelled_out <- function(form)
  grepl("[\\s\\p{Z}]", form, perl = TRUE) & grepl("\\p{Ll}", form, perl = TRUE) &
    !grepl("\\p{Lu}{2}", form, perl = TRUE)

# The spanners gt 1.4.0 renders: a spanner covering only hidden columns
# prints neither its label nor its note in either output.
shown_spanners <- function(tbl) {
  sp <- tbl$`_spanners`
  if (is.null(sp) || nrow(sp) == 0L) return(sp)
  boxhead <- tbl$`_boxhead`
  hidden <- boxhead$var[boxhead$type == "hidden"]
  keep <- vapply(sp$vars, function(vars)
    !all(as.character(vars) %in% hidden), logical(1))
  sp[keep, , drop = FALSE]
}

# The notes gt 1.4.0 renders, as text. Every placed note stands in
# `_footnotes`; one anchored to a hidden column or to a spanner of no shown
# column stands in neither output whenever a note at a shown place stands
# beside it. Alone: a hidden label's note aborts both outputs, a hidden
# cell's note the LaTeX build while HTML still prints it, and a hidden
# spanner's note aborts nothing - it simply never shows. gt refuses a
# spanner note for an unknown spanner at placement, so an anchor's grpname
# is always a spanner the table carries.
shown_footnotes <- function(tbl) {
  fn <- tbl$`_footnotes`
  if (is.null(fn) || nrow(fn) == 0L) return(character(0))
  boxhead <- tbl$`_boxhead`
  hidden <- boxhead$var[boxhead$type == "hidden"]
  hidden_spanner <- setdiff(
    as.character(tbl$`_spanners`$spanner_id),
    as.character(shown_spanners(tbl)$spanner_id))
  fn$footnotes[!(
    (fn$locname %in% c("data", "columns_columns") & fn$colname %in% hidden) |
      (fn$locname == "columns_groups" & fn$grpname %in% hidden_spanner))]
}

#' Explains the abbreviations a table prints in the table's own footnotes
#'
#' The first table a render shows explains the abbreviations it prints, in
#' the order of the alphabet; every later table that meets one of them stays
#' quiet, as the reader has the explanation above. The search reads the
#' table's visible column labels, its spanner labels where the spanner shows
#' a column, the row labels and row-group labels in the stub, the stubhead,
#' its footnotes where these stand at places the table shows, and its source
#' notes, besides the strings a caller hands in `extra`; it reads neither the
#' body cells nor gt's own title. A
#' table switched off before it prints marks nothing, so a later table takes
#' its explanation over. The search reads each abbreviation as one word:
#' letters and digits from any script bind it to the word (the Ukrainian
#' "показник BSI" counts, Greek "λόγοςBSI" does not), while a hyphen or a
#' slash opens an edge ("CVC-associated", "sepsis/BSI"); a letter glued in
#' front makes another abbreviation ("LCBSI" is no "BSI"). Only the plural's
#' "s" glued behind is the abbreviation itself ("SSIs" explains SSI, "SSIx"
#' is another word), in every language: no catalogue carries plural forms of
#' the abbreviations. A translation that leaves the English abbreviation
#' standing in some of its strings — a German table printing "CVC-associated"
#' while the glossary writes ZVK — is met by searching the English form beside
#' the translated one. Each form is explained by itself, at the first table
#' that prints it: a reader who has read what CVC stands for does not know ZVK
#' yet. Where the glossary writes the term out as a phrase in place of an
#' abbreviation, that form needs no entry. An entry whose expansion repeats its
#' abbreviation, letter case aside, is left out, though the form counts as
#' explained.
#' CI prints as it stands and is explained nowhere.
#' @param tbl A built gt table, drawn as it stands, or the empty result of a
#'   withheld table, which is returned unchanged
#' @param sR String resources
#' @param extra Strings the table carries that gt does not record: a caption
#'   Quarto attaches as the chunk's `tbl-cap` option
#' @param show Whether the report shows this table to its reader. A Partner
#'   Report chunk runs whether or not its table is switched on, and a
#'   switched-off table prints to no reader: pass its switch, and the table
#'   explains nothing and consumes nothing. A render that does not define
#'   the switch shows the table, as the reports never lack their params.
#' @return tbl, with the abbreviations footnote added if it prints a form that no
#'   table before it has explained
gt_explain_abbreviations <- function(tbl, sR, extra = character(0),
                                     show = TRUE) {
  # A withheld table prints nothing, its caption with it, and a switched-off
  # Partner table runs all the same before the report hides it: neither is
  # seen, so neither explains anything or consumes an explanation — a later
  # table that shows the abbreviation still owes the reader the note. The empty
  # result stays invisible, or its chunk would print the word "NULL".
  if (is.null(tbl)) return(invisible(NULL))
  if (!isTRUE(show)) return(tbl)
  boxhead <- tbl$`_boxhead`
  stub <- tbl$`_stub_df`
  # Only the places gt renders explain: shown_footnotes and shown_spanners
  # drop the notes and spanner labels gt keeps but does not render, which
  # their comments give.
  shown_notes <- shown_footnotes(tbl)
  printed <- c(
    unlist(boxhead$column_label[boxhead$type != "hidden"]),
    unlist(lapply(shown_spanners(tbl)$spanner_label, as.character)),
    as.character(stub$row_id),
    unlist(stub$group_label),
    as.character(tbl$`_stubhead`$label),
    as.character(shown_notes),
    unlist(tbl$`_source_notes`),
    as.character(extra))
  printed <- printed[!is.na(printed)]
  # The abbreviation reads as one word: the lookbehind and the lookahead
  # bind it to no other letter or digit, and only the plural's s may stand
  # behind it.
  as_one_word <- function(form) paste0(
    "(?<![\\p{L}\\p{N}])(", stringr::str_escape(form),
    ")(?:s)?(?![\\p{L}\\p{N}])")
  is_printed <- function(form)
    any(grepl(as_one_word(form), printed, perl = TRUE))
  entries <- character(0)
  for (key in names(abbreviation_expansion)) {
    # The key's own letters are the English abbreviation, which a translation
    # leaves standing in some of its strings. chartr() reads them alike in
    # every locale; toupper() makes a Turkish "i" another letter.
    english <- chartr(paste(letters, collapse = ""),
                      paste(LETTERS, collapse = ""), key)
    forms <- unique(as.character(
      c(sR[[key]], sR[[paste0(key, "_sc")]], english)))
    forms <- forms[nzchar(forms) & !spelled_out(forms)]
    forms <- forms[vapply(forms, is_printed, logical(1))]
    forms <- forms[!duplicated(tolower(forms))]
    forms <- forms[!tolower(forms) %in% abbreviations_explained[[key]]]
    abbreviations_explained[[key]] <- c(
      abbreviations_explained[[key]], tolower(forms))
    term <- as.character(sR[[abbreviation_expansion[[key]]]])
    for (form in forms) {
      # An entry whose expansion repeats its abbreviation, letter case aside,
      # explains nothing; the form still counts as explained.
      if (identical(tolower(form), tolower(term))) next
      entries <- c(entries, stats::setNames(as.character(
        interpolate_translation(sR$abbreviation_entry,
                                abbr = form, term = term)), form))
    }
  }
  if (length(entries) == 0) return(tbl)
  entries <- entries[order(names(entries), method = "radix")]
  # The note carries no location, which is what places it before the marked
  # footnotes of the table: the AMA order of a table's notes is abbreviation
  # note, footnotes, source notes. The entries join by the catalogue's
  # clause separator; a bare "; " would read as a question mark in Greek.
  # separatorClauses stands under contributors in common.yaml, which every
  # report reads; without it, paste() stops the chunk.
  gt::tab_footnote(tbl, footnote = as.character(interpolate_translation(
    sR$abbreviation_footnote, entries = paste(
      entries, collapse = as.character(sR$contributors$separatorClauses)))))
}

#' Escapes a list marker at the start of a line of the report's Markdown
#'
#' A translated template is the report's Markdown and is not escaped, so a
#' translation that starts with a list marker would open a list where its line
#' starts a list item or a definition: an ordinal as many languages write it
#' ("54. kural", "54)"), a number in parentheses ("(54)"), which opens a list
#' at any number, Pandoc's `#` and `@` markers, or a bullet followed by a
#' space. The punctuation that makes the marker is escaped, as
#' [escape_markdown_translation()] escapes it in a translated value.
#' @param x character vector, one line each
#' @return the vector with each leading marker escaped
escape_leading_list_marker <- function(x) {
  token <- "(?:[[:alnum:]]+|#|@[[:alnum:]_-]*)"
  x <- sub(paste0("^(", token, ")([.)])"), "\\1\\\\\\2", x, perl = TRUE)
  x <- sub(paste0("^\\((?=", token, "\\))"), "\\\\(", x, perl = TRUE)
  sub("^([*+-])(?=\\s|$)", "\\\\\\1", x, perl = TRUE)
}

#' The state of the Validation Report's validation-exception list
#'
#' Switched off when the caller asked for the report without a list it holds
#' or gives, which an upload time alone shows as well, since the reporting
#' service passes no file then; none without a list; unusable when neoipcr
#' refuses the list given, reading it or resolving it onto the dataset; and
#' applied otherwise. Only neoipcr's refusal of the list
#' (`neoipcr_invalid_exception_list`) makes it unusable: any other error is a
#' defect of the render and propagates.
#' @param apply `applyValidationExceptions`
#' @param file `validationExceptionFile`, or NULL
#' @param uploaded_at `validationExceptionFileUploadedAt`, or NULL
#' @param read_and_resolve A function of the file's path returning the list
#'   read (`list`) and its records resolved onto the dataset (`keys`)
#' @return A list: `state`, one of `"applied"`, `"none"`, `"switched_off"`,
#'   and `"unusable"`; `list` and `keys` when the list was applied; and
#'   `refusal`, neoipcr's message, when it is unusable
validation_exception_state <- function(apply, file, uploaded_at, read_and_resolve) {
  if (isFALSE(apply) && (!is.null(file) || !is.null(uploaded_at)))
    return(list(state = "switched_off"))
  if (is.null(file))
    return(list(state = "none"))
  tryCatch(
    c(list(state = "applied"), read_and_resolve(file)),
    neoipcr_invalid_exception_list = function(cnd)
      list(state = "unusable", refusal = conditionMessage(cnd)))
}

#' The upload time of the Validation Report's validation-exception list
#'
#' Reads `validationExceptionFileUploadedAt`, which the reporting service
#' passes as `yyyy-mm-ddThh:mm:ssZ`. The same time with fractional seconds,
#' or with an offset from UTC in place of the `Z`, is read as well; any other
#' form is not, an ISO 8601 time without seconds or without a zone included.
#' @param x The parameter's value, or NULL
#' @return The time as a POSIXct in UTC, NA when `x` is in none of these
#'   forms, or NULL when `x` is NULL
validation_exception_upload_time <- function(x) {
  if (is.null(x))
    return(NULL)
  lubridate::fast_strptime(
    x, c("%Y-%m-%dT%H:%M:%OS%Ou", "%Y-%m-%dT%H:%M:%OS%OO", "%Y-%m-%dT%H:%M:%OS%Oz"),
    tz = "UTC", lt = FALSE)
}

#' Whether the validation-exception list exempted any record from a rule
#'
#' @param summary The validation summary of the render's findings, or NULL
#'   unless the list was applied
#' @return TRUE or FALSE
validation_exceptions_exempted <- function(summary)
  !is.null(summary) && any(summary$n_exempted[!is.na(summary$rule_id)] > 0L)

#' The Validation Report's header entry for the validation-exception list
#'
#' The definitions of the "Validation exceptions" entry, as Markdown text:
#' when the list was uploaded, where that is known and the report has a list
#' to speak of; the list's state; and, when the list was applied, one line per
#' rule naming the records it exempted, in rule order, counted at the rule's
#' level as neoipcr's `validation_summary()` counts them, which is how the
#' Partner and Reference Reports' table counts them. The templates are the
#' report's Markdown, as the rules' sentences are; the values put into them
#' are escaped, and so is a list marker a translation starts a line with.
#' @param state One of `"applied"`, `"none"`, `"switched_off"`, and
#'   `"unusable"`
#' @param uploaded_at The list's upload time, as
#'   [validation_exception_upload_time()] reads it, or NULL
#' @param summary The validation summary of the render's findings, or NULL
#'   unless the list was applied
#' @param sR String resources
#' @return A character vector, one element per definition
validation_exception_overview <- function(state, uploaded_at, summary, sR) {
  strings <- sR$validation_exceptions
  per_rule <- if (identical(state, "applied") && !is.null(summary)) {
    exempted <- summary[!is.na(summary$rule_id) & summary$n_exempted > 0L, ]
    exempted[order(exempted$rule_id), ]
  }
  state_line <- switch(state,
    applied      = if (NROW(per_rule) > 0L) strings$applied else strings$applied_none_exempted,
    none         = strings$none,
    switched_off = strings$switched_off,
    unusable     = strings$unusable,
    rlang::abort(sprintf("Unknown validation-exception state '%s'.", state), .internal = TRUE))
  kinds <- record_kind_labels(sR)
  escape_leading_list_marker(c(
    if (!identical(state, "none") && length(uploaded_at) == 1L && !is.na(uploaded_at))
      as.character(interpolate_translation(
        strings$uploaded,
        date = escape_markdown(format_date_named(uploaded_at, sR)))),
    state_line,
    if (NROW(per_rule) > 0L)
      vapply(seq_len(nrow(per_rule)), \(i) as.character(interpolate_translation(
        strings$rule_records,
        rule  = per_rule$rule_id[i],
        kind  = escape_markdown_translation(kinds[[as.character(per_rule$record_kind[i])]]),
        count = escape_markdown(format_integer(
          per_rule$n_exempted[i], big_mark = sR$digit_group_separator)))),
        character(1))))
}

#' Percent-encodes a value for a mailto link's header fields
#'
#' Every reserved character is encoded, a `%` included that already reads as
#' an escape, and each line break as `%0D%0A`, which RFC 6068 requires in a
#' message body.
#' @param x A string
#' @return The encoded string
mailto_encode <- function(x)
  utils::URLencode(gsub("\r?\n", "\r\n", x), reserved = TRUE, repeated = TRUE)

#' The Validation Report's hint on requesting a validation exception
#'
#' The sentence, with its link to the NeoIPC support team, which opens an
#' email asking for what the team needs to assess the request and to write
#' the exception record: the department, the patient, the enrolment, the
#' form, and the rule.
#' @param sR String resources
#' @param support_email_address The support team's address
#' @return The hint as Markdown text
exception_request_hint <- function(sR, support_email_address) {
  mailto <- paste0(
    support_email_address,
    "?subject=", mailto_encode(sR$exception_request_hint_email_subject),
    "&body=", mailto_encode(sR$exception_request_hint_email_body))
  # The link is markup built here and handed to the sentence as a value; its
  # label is a translated string set inside that markup.
  support_link <- paste0(
    "[", escape_markdown_translation(sR$support_email_address_link_text), "](mailto:", mailto, ")")
  as.character(interpolate_translation(sR$exception_request_hint, support_link = support_link))
}

#' The Validation Report's appendix of unused validation exceptions
#'
#' The appendix an administrator can add: the exception list's records for
#' the report's departments that match no record, or match one but exempt
#' nothing, as neoipcr's `validation_exception_usage()` reports them, in a
#' table; or a sentence saying why there is nothing to list. A matched record
#' whose rule the render did not run, which exempted nothing for want of a
#' run, is not listed. A list whose records do not name their department is
#' kept whole by neoipcr, so its records could be other departments', and
#' none is listed. The records name patients, so the appendix is meant for the
#' list's upkeep, not for partners.
#' @param state The list's state, as for [validation_exception_overview()]
#' @param usage The list's usage, or NULL unless the list was applied
#' @param sR String resources
#' @return Markdown lines
unused_validation_exceptions_markdown <- function(state, usage, sR) {
  strings <- sR$unused_validation_exceptions
  lines <- c(paste0("## ", strings$heading, " {.unnumbered}"), "")
  if (!identical(state, "applied"))
    return(c(lines, if (identical(state, "unusable")) strings$unusable else strings$not_applied))
  if (!"DEPARTMENT_CODE" %in% names(usage))
    return(c(lines, strings$no_department_codes))
  if (nrow(usage) == 0L)
    return(c(lines, strings$no_records))
  unused <- usage[!usage$matched | usage$n_exempted %in% 0L, ]
  if (nrow(unused) == 0L)
    return(c(lines, strings$none_unused))
  date_text <- function(d) ifelse(is.na(d), escape_markdown_translation(sR$missing_value),
                                  escape_markdown(format_date_named(d, sR)))
  text <- function(x) ifelse(is.na(x) | !nzchar(x), escape_markdown_translation(sR$missing_value),
                             vapply(as.character(x), escape_markdown, character(1)))
  rows <- paste(
    "|", vapply(unused$RULE_ID, \(id) as.character(id), character(1)),
    "|", text(unused$DEPARTMENT_CODE),
    "|", text(unused$NEOIPC_PATIENT_ID),
    "|", date_text(unused$ENROLMENT_DATE),
    "|", text(toupper(unused$EVENT_TYPE)),
    "|", date_text(unused$EVENT_DATE),
    "|", escape_markdown_translation(ifelse(unused$matched, strings$exempts_nothing, strings$matches_nothing)),
    "|")
  header <- paste(
    "|", paste(vapply(c(strings$rule, sR$header$department, strings$patient, strings$enrolment_date,
                        strings$form, strings$form_date, strings$outcome),
                      escape_markdown_translation, character(1)), collapse = " | "),
    "|")
  # A pipe table wider than Pandoc's line limit, as this one always is, takes
  # its column widths from the dashes of this line. The codes and ids cannot
  # break, so they get the width; a date gets enough for its locale's format.
  separator <- paste0("|", paste(strrep("-", c(3L, 8L, 7L, 6L, 3L, 6L, 5L)), collapse = "|"), "|")
  c(lines, strings$intro, "", header, separator, rows)
}

get_dataset_options <- function(
    reportingPeriodFrom,
    reportingPeriodTo,
    reportingCountries,
    departmentFilter,
    testUnitFilter,
    defaultPatientFilter,
    validationExceptionFile
    ) {
  # The bounds arrive as Quarto parameter text: lubridate::as_date() turns
  # `15.01.2024` into an NA bound on a warning alone, which a stored dataset
  # then prints; as_date_or_null takes ISO yyyy-MM-dd alone and refuses the
  # rest. The defaults below bound an open side, so the pair's order is
  # checked once they stand.
  surveillance_end_from <- dplyr::coalesce(
    as_date_or_null(reportingPeriodFrom, "reportingPeriodFrom"),
    as.Date("2024-01-01"))
  surveillance_end_to <- dplyr::coalesce(
    as_date_or_null(reportingPeriodTo, "reportingPeriodTo"),
    Sys.Date())
  refuse_reversed_dates(surveillance_end_from, surveillance_end_to,
                        "reportingPeriodFrom", "reportingPeriodTo")
  neoipcr::dhis2_dataset_options(
    include_world_bank_class = "full",
    include_country = "full",
    include_department = "pseudo",
    include_patient = "pseudo",
    patient_columns = c("birth_weight", "gestational_age"),
    include_enrollment = "pseudo",
    include_event = "pseudo",
    surveillance_end_from = surveillance_end_from,
    surveillance_end_to = surveillance_end_to,
    country_filter = if (!is.null(reportingCountries))
      unlist(strsplit(reportingCountries, ",")),
    department_filter = if (!is.null(departmentFilter))
      unlist(strsplit(departmentFilter, ",")),
    include_test_data = !dplyr::coalesce(testUnitFilter, TRUE),
    include_ineligible_patients = !dplyr::coalesce(defaultPatientFilter, TRUE),
    include_invalid_patients = get_validation_exceptions(
      validationExceptionFile),
    # The tables print DHIS2's names of the antibiotics as they come, and the
    # list of countries looks each up by its English name. A request that names
    # no language is answered in that of the account that imports, and one with
    # `translate = FALSE` as well from DHIS2 2.42 on.
    locale = "en")
}

#' Import records at neoipcr's pseudonymized tier
#'
#' The import of the reports that print figures and name no record. A neoipcr
#' before 0.0.0.9009 refuses it before its first request, and advises the full
#' tier, which these reports never ask for; the refusal given here names the
#' version instead. Every other error passes as it is, one of the same class
#' included, which neoipcr also raises for data that a rule cannot judge.
#' @param connection_options,dataset_options As `neoipcr::import_dhis2()` takes
#'   them
#' @return The imported dataset
import_pseudonymized <- function(connection_options, dataset_options) {
  withCallingHandlers(
    neoipcr::import_dhis2(connection_options = connection_options,
                          dataset_options = dataset_options),
    neoipcr_validation_needs_facts = function(e) {
      if (!neoipcr_takes_pseudonymized()) {
        rlang::abort(c(
          paste0("This report imports no identifier of a patient, which needs ",
                 "neoipcr 0.0.0.9009 or later."),
          x = paste0("The neoipcr loaded, ", utils::packageVersion("neoipcr"),
                     ", refuses such an import."),
          i = "Install release 0.0.0.9009 of neoipcr or a later one."),
          call = NULL)
      }
    })
}

#' Whether the neoipcr loaded validates a pseudonymized import
#'
#' Told by a function that neoipcr exports from the same release on, since its
#' version number does not tell: between two releases it stays the earlier one.
neoipcr_takes_pseudonymized <- function() {
  "filter_for_calculation" %in% getNamespaceExports("neoipcr")
}

#' Escape a value for insertion into Pandoc Markdown as literal text.
#'
#' Outside code, Pandoc treats any punctuation or space character preceded by a
#' backslash as that character itself, so escaping every punctuation character
#' makes a value someone typed — a free-text infectious-agent name, a patient
#' id — render as typed whatever it contains, rather than as emphasis, a link,
#' or raw HTML.
#' A value is a phrase inside a sentence, a heading or a link, where a line
#' break would end the block it sits in, so runs of whitespace, line breaks
#' included, become one space first.
#' @param x character vector
#' @return the vector with its whitespace runs collapsed and every punctuation
#'   character backslash-escaped
escape_markdown <- function(x)
  gsub("([[:punct:]])", "\\\\\\1", gsub("[[:space:]]+", " ", x, perl = TRUE),
       perl = TRUE)

#' Format integer with locale-specific thousand separator
#' @param x numeric value to format
#' @param big_mark thousand separator character
#' @return formatted string
format_integer <- function(x, big_mark = sR$digit_group_separator)
  dplyr::if_else(x < 10000, format(as.integer(x), big.mark = ""), format(as.integer(x), big.mark = big_mark))

#' The names of countries in the report's language, in its alphabetical order
#'
#' A country without an entry in `countryNames` of `common.yaml` keeps the name
#' that DHIS2 gives its organisation unit.
#' @param names The countries' names in DHIS2, in English
#' @param sR String resources
#' @return The names, sorted by the collation of the session, which each
#'   report's setup sets to its language
country_names <- function(names, sR) {
  translated <- unlist(sR$countryNames)[gsub("\\s+", "", names)]
  sort(dplyr::coalesce(unname(translated), names))
}

#' Format countries grouped by World Bank class
#'
#' The groups stand in the classes' own order, not in that of their translated
#' names: high, upper middle, lower middle, low income, then the classes the
#' reports do not know, and last the countries without one. Within a group, the
#' countries follow the collation of the report's language.
#' @param countries Tibble with the countries' `name` and, where the reports
#'   read the class, their `wb_class` codes
#' @return The named groups as one string, or a plain list of the names where
#'   the tibble carries no class column
format_countries <- function(countries) {
  if (is.null(countries) || nrow(countries) == 0) {
    return(sR$not_available)
  }

  # Group by WB class and format
  if("wb_class" %in% rlang::names2(countries)) {
    formatted <- countries |>
      dplyr::mutate(
        wb_class_key = dplyr::na_if(
          dplyr::if_else(is.na(.data$wb_class), NA_character_,
                         gsub("\\s+", "", as.character(.data$wb_class))),
          "")) |>
      dplyr::mutate(
        wb_class_order = dplyr::case_when(
          !is.na(match(.data$wb_class_key, names(world_bank_class_keys))) ~
            as.integer(match(.data$wb_class_key,
                             names(world_bank_class_keys))),
          is.na(.data$wb_class_key) ~ 6L,
          .default = 5L),
        # Where the dataset first carries each group, so the summarise's rows
        # keep that order and the arrange below needs no tie-breaker.
        wb_class_first = match(
          paste(.data$wb_class_order, .data$wb_class_key),
          paste(.data$wb_class_order, .data$wb_class_key))) |>
      dplyr::group_by(.data$wb_class_order, .data$wb_class_key) |>
      dplyr::summarise(
        wb_class_label = income_group_label(.data$wb_class_key[[1]],
                                            .data$wb_class_order[[1]]),
        wb_class_first = min(.data$wb_class_first),
        country_list = paste(country_names(.data$name, sR), collapse = "*, *"),
        .groups = "drop") |>
      dplyr::arrange(.data$wb_class_order, .data$wb_class_first) |>
      dplyr::mutate(
        formatted = paste0(.data$wb_class_label, ": *", .data$country_list, "*")
      ) |>
      dplyr::pull("formatted") |>
      paste(collapse = "; ")
  } else {
    formatted <- paste(country_names(countries$name, sR), collapse = ", ")
  }

  return(formatted)
}

#' Format a range filter (birthweight or gestational age) for display
#' @param from Lower bound (NULL, NA or the empty string if no lower bound)
#' @param to Upper bound (NULL, NA or the empty string if no upper bound)
#' @param unit Unit string (e.g. sR$gramm_abbreviation or sR$week_abbreviation)
#' @param all_label Label when both bounds are absent (e.g. sR$headerList$allBirthweights)
#' @return Formatted filter string
format_range_filter <- function(from, to, unit, all_label) {
  # A bound counts only as a single non-empty value, so a stored NA or the
  # empty string is no bound and answers the whole-cohort label or the other
  # bound's end, never a "NA" placeholder. This is the unset reading the
  # introduction's range edition makes in _setup.qmd.
  bound_set <- function(bound)
    length(bound) == 1L && !is.na(bound) && nzchar(as.character(bound))
  has_from <- bound_set(from)
  has_to <- bound_set(to)
  if (!has_from && !has_to) {
    all_label
  } else if (!has_from) {
    paste0("\u2264 ", format_integer(to), sR$unit_separator, unit)
  } else if (!has_to) {
    paste0("\u2265 ", format_integer(from), sR$unit_separator, unit)
  } else {
    paste0(format_integer(from), "\u2013", format_integer(to),
           sR$unit_separator, unit)
  }
}

#' A report's title with the class or range that its dataset is bounded to
#'
#' @param title The report's title
#' @param terms The bounds as the report's header words them, one per variable
#' @param sR String resources
#' @return The title as one string
title_with_range <- function(title, terms, sR) {
  paste0(title, ": ", paste(terms, collapse = sR$headerList$and))
}

#' The Quarto profile that a report has in a language
#'
#' A report's title, and the subject that some have, stand in its profile of
#' the language alone. A language whose translation is not begun has no profile,
#' and its report prints in English, these texts included.
#' @param language The language's code, as in the name of the profile's file
#' @param dir The report's folder
#' @return The profile's entries as a list
language_profile <- function(language, dir = ".") {
  profiles <- file.path(dir, sprintf("_quarto-%s.yml", c(language, "en")))
  profiles <- profiles[file.exists(profiles)]
  if (length(profiles) == 0L) {
    rlang::abort(
      "the report has no Quarto profile of its language and none in English",
      class = "neoipc_report_profile_missing")
  }
  yaml::read_yaml(profiles[[1L]])
}

#' The title that a report has in a language
#'
#' @inheritParams language_profile
#' @return The title as one string
profile_title <- function(language, dir = ".") {
  language_profile(language, dir)$title
}

#' Add entries to a knitted document's front matter
#'
#' @param text The knitted text, whose front matter, where it has one, has none
#'   of the entries
#' @param entries The entries, a named list
#' @return The text, as one string, with the entries in its front matter
with_front_matter <- function(text, entries) {
  text <- paste(text, collapse = "\n")
  entries <- trimws(yaml::as.yaml(entries), "right")
  if (!startsWith(text, "---\n")) {
    return(paste0("---\n", entries, "\n---\n\n", text))
  }
  paste0("---\n", entries, substring(text, 4L))
}

#' A hook of knitr that changes the knitted document as a whole
#'
#' knitr applies its hook `document` to every text that a chunk knits by itself,
#' such as the report's localized texts, as well. Those stay as they are.
#' @param change A function that takes the document's text and returns it changed
#' @return The hook
whole_document_hook <- function(change) {
  function(text) {
    if (isTRUE(knitr::opts_knit$get("child"))) text else change(text)
  }
}

#' A text for the properties of a PDF
#'
#' Pandoc writes a dash there as hyphens, which only a page's text turns into a
#' dash again.
#' @param text The text, in Markdown
#' @return The text with each dash as it stands
pdf_property_text <- function(text) {
  gsub("([\u2013\u2014])", "`\\1`{=latex}", text)
}

#' Give a knitted document its title
#'
#' @param text The knitted text, whose front matter, where it has one, names
#'   no title
#' @param title The title
#' @param latex Whether the text becomes a PDF by way of LaTeX
#' @return The text, as one string, with the title in its front matter
with_document_title <- function(text, title, latex = knitr::is_latex_output()) {
  titles <- list(title = title)
  if (latex) {
    # The cover's title stands in Noto Sans, which has no sign for a range that
    # is open on one side; the text's own font has both.
    titles$title <- gsub("([\u2264\u2265])", "`{\\\\rmfamily \\1}`{=latex}",
                         title)
    titles[["title-meta"]] <- pdf_property_text(title)
  }
  with_front_matter(text, titles)
}

#' The date as day, month name and four-digit year
#'
#' No report prints the locale's `%x`, whose two-digit year and ambiguous
#' day-or-month order a reader cannot resolve. The order of the parts and
#' the month names are string resources, so each language sets its own form
#' through Weblate; English reads "2 December 2026". The first day of a month
#' has a form of its own, `first_day_of_month`, which French writes "1er".
#'
#' Where a language writes the day with a full stop, as German does in
#' "2. Dezember 2026", a no-break space follows it. With an ordinary space, a
#' paragraph or a definition of Markdown that begins with the date would be
#' read as the second item of a numbered list.
#' @param d A Date or POSIXt, possibly several
#' @param sR String resources
#' @return The dates as text; an NA input prints as NA
format_date_named <- function(d, sR) {
  parts <- as.POSIXlt(d)
  months <- c("january", "february", "march", "april", "may", "june", "july",
              "august", "september", "october", "november", "december")
  vapply(seq_along(d), function(i) {
    if (is.na(d[i])) return(NA_character_)
    date <- as.character(interpolate_translation(
      sR$date_format,
      day = if (parts$mday[i] == 1L) sR$first_day_of_month
            else as.character(parts$mday[i]),
      month = sR$months[[months[parts$mon[i] + 1L]]],
      year = as.character(parts$year[i] + 1900L)))
    sub("^([0-9]+[.]) ", "\\1\u00a0", date)
  }, character(1))
}

#' A reporting period, its two named dates joined by an en dash. One date alone
#' is no period.
#' @param from The period's start date, or NULL.
#' @param to The period's end date, or NULL.
#' @param sR The string resources, whose date names both dates take.
#' @return The joined period, or NULL where either date is missing.
format_reporting_period <- function(from, to, sR) {
  if (is.null(from) || is.null(to) || length(from) != 1L ||
        length(to) != 1L || is.na(from) || is.na(to)) {
    return(NULL)
  }
  paste(format_date_named(from, sR), format_date_named(to, sR), sep = "\u2013")
}

#' The instant as the named date, a 24-hour time and the UTC marker
#'
#' The date half is [format_date_named()]; the time is `%H:%M` in UTC, which
#' needs no locale and no meridiem.
#' @param t A POSIXt in any zone
#' @param sR String resources
#' @return The timestamp as text, e.g. "2 December 2026 07:26 UTC";
#'   an NA input prints as NA
format_timestamp_named <- function(t, sR) {
  vapply(seq_along(t), function(i) {
    if (is.na(t[i])) return(NA_character_)
    # Read the calendar day in UTC too: an instant tagged to, or untagged on,
    # a zone east of UTC has its UTC half on the day before its local one,
    # and the marker at the end promises the UTC reading of both halves.
    utc <- as.POSIXct(format(t[i], "%Y-%m-%d %H:%M:%S", tz = "UTC"),
                      tz = "UTC")
    paste(format_date_named(utc, sR), format(t[i], "%H:%M", tz = "UTC"),
          "UTC")
  }, character(1))
}

#' Format the surveillance-end dates the build passed, for the title table
#'
#' Both bounds are inclusive: neoipcr keeps records with a surveillance-end
#' date on or after `from` and on or before `to`. An open side takes a plain
#' phrase rather than a comparison, which reads oddly before a date; a closed
#' range takes the form of the effective analysis period's row beside it, and
#' a selection with neither bound stands as the "all" label.
#' @param from Earliest selected surveillance-end date (NULL if open)
#' @param to Latest selected surveillance-end date (NULL if open)
#' @param sR String resources
#' @return Formatted selection string
format_selected_surveillance_ends <- function(from, to, sR) {
  if (is.null(from) && is.null(to)) {
    sR$headerList$allSurveillanceEnds
  } else if (is.null(from)) {
    as.character(interpolate_translation(sR$headerList$surveillanceEndUpTo,
                                         date = format_date_named(to, sR)))
  } else if (is.null(to)) {
    as.character(interpolate_translation(sR$headerList$surveillanceEndFrom,
                                         date = format_date_named(from, sR)))
  } else {
    paste(format_date_named(from, sR), format_date_named(to, sR), sep = "\u2013")
  }
}

#' Whether a dataset's validation summary holds anything to show: absent on a
#' dataset written before neoipcr recorded one, and empty (0×0) on one built
#' with the validation pass switched off.
#' @param summary The `validationSummary` slot of a calculated dataset
#' @return TRUE when the slot is a table with columns
has_validation_summary <- function(summary) {
  !is.null(summary) && ncol(summary) > 0L
}

#' The summaries a Partner Report table shows, and a sentence for each dataset
#' without one
#'
#' The validation and the reconciliation summary tables compare the
#' department's data with the reference data where the report has them. A
#' dataset's summary slot is shown when it is a table with columns, which is
#' what [has_validation_summary()] and [has_reconciliation_summary()] both
#' test. A dataset without one is described by a sentence instead: `absent`
#' when the slot is missing (`NULL`), as on a dataset written before neoipcr
#' recorded the summary, and `empty` when it is 0×0, as on one built without
#' the step the summary counts. The reference data are shown whenever they
#' carry a summary, whether or not the department's data do. With reference
#' data, the summaries shown are named by the labels the report's other
#' tables give the two datasets, so each gets a column group that says whose
#' it is; without, the department's summary stays unnamed, as a single
#' dataset's is. When the summaries shown count nothing, the table gives way
#' to a sentence that names the datasets they belong to, since beside a
#' sentence about the other dataset an unnamed one would read as describing
#' the department's data.
#' @param own The summary slot of the department's data
#' @param ref The summary slot of the reference data; ignored without them
#' @param has_reference Whether the report has reference data
#' @param own_notes,reference_notes The sentences for the department's data
#'   and for the reference data, named `absent` and `empty`
#' @param zero_notes The sentences for summaries shown that count nothing,
#'   named `own`, `reference` and `both` for the datasets they belong to
#' @param sR String resources
#' @return A list of `summaries`, the summaries to show, `notes`, the
#'   sentences for the datasets without one, the department's first, and
#'   `zero_note`, the sentence for the summaries shown should they count
#'   nothing, NULL when none is shown
compared_summaries <- function(own, ref, has_reference, own_notes, reference_notes,
                               zero_notes, sR) {
  datasets <- list(
    list(key = "own", slot = own, notes = own_notes, label = sR$own_data_label))
  if (has_reference)
    datasets <- c(datasets, list(list(
      key = "reference", slot = ref, notes = reference_notes, label = sR$reference_data)))
  summaries <- list()
  labels <- character()
  shown <- character()
  notes <- character()
  for (dataset in datasets) {
    if (is.null(dataset$slot)) {
      notes <- c(notes, dataset$notes[["absent"]])
    } else if (ncol(dataset$slot) == 0L) {
      notes <- c(notes, dataset$notes[["empty"]])
    } else {
      summaries <- c(summaries, list(dataset$slot))
      labels <- c(labels, dataset$label)
      shown <- c(shown, dataset$key)
    }
  }
  if (has_reference)
    names(summaries) <- labels
  zero_note <- if (length(shown) == 2L) zero_notes[["both"]]
               else if (length(shown) == 1L) zero_notes[[shown]]
  list(summaries = summaries, notes = notes, zero_note = zero_note)
}

#' What the toolkit's repository calls the state of these report sources
#'
#' The tag of the reports' release where the sources are one, and `main`
#' everywhere else. Between two releases, VERSION still names the last one, so
#' the changelog decides: its section "[Unreleased]" is empty in a release and
#' lists the changes since then in every other state. A copy of the sources
#' without the two files tells neither.
#' @param reports_dir The folder of the reports, seen from a report's own.
#' @return A tag or a branch, as an address on GitHub names it.
report_sources_ref <- function(reports_dir = "..") {
  version <- file.path(reports_dir, "VERSION")
  changelog <- file.path(reports_dir, "CHANGELOG.md")
  if (!file.exists(version) || !file.exists(changelog)) return("main")
  lines <- readLines(changelog, warn = FALSE, encoding = "UTF-8")
  sections <- grep("^## \\[", lines)
  unreleased <- match("## [Unreleased]", trimws(lines))
  if (is.na(unreleased)) return("main")
  end <- c(sections[sections > unreleased], length(lines) + 1L)[[1L]]
  changes <- lines[seq_along(lines) > unreleased & seq_along(lines) < end]
  if (any(nzchar(trimws(changes)))) return("main")
  paste0("reports-v", trimws(readLines(version, n = 1L, warn = FALSE)))
}

#' How a table names validation rules
#'
#' A rule's name, with its number in parentheses. A rule without a name, which
#' only the dataset of a neoipcr newer than these reports can hold, goes by its
#' number alone. A no-break space holds the end of a label together, so that no
#' number stands on a line by itself where a narrow column wraps the name.
#' @param rule_ids The rules' numbers
#' @param sR String resources
#' @return The labels, one per number
validation_rule_labels <- function(rule_ids, sR) {
  strings <- sR$`tbl-validation-summary`
  labels <- vapply(as.character(rule_ids), function(rule) {
    name <- strings$rule_names[[rule]]
    as.character(if (is.null(name)) {
      interpolate_translation(strings$rule_label_unnamed, rule = rule)
    } else {
      interpolate_translation(strings$rule_label, name = name, rule = rule)
    })
  }, character(1), USE.NAMES = FALSE)
  sub(" (\\S+)$", "\u00a0\\1", labels)
}

#' What the validation rules did to the records that they flagged
#'
#' NEOIPC-PERMANENT(dataset-format): the rules of neoipcr 0.0.0.9008 and
#' earlier removed the patient's record for every error, and those of releases
#' before it had no warnings. A stored dataset outlives every release, and the
#' present text would deny what its table counts.
#' @param summary The dataset's validation summary, or NULL
#' @param removes_infections Whether the rules of the dataset's release remove
#'   an infection alone where they flag one that does not count
#' @param sR String resources
#' @return The sentences for the text above the table of the records flagged
validation_effect_text <- function(summary, removes_infections, sR) {
  if (removes_infections) {
    sR$validation_effect$infection_alone
  } else if ("n_warned" %in% names(summary)) {
    sR$validation_effect$patient_always
  } else {
    sR$validation_effect$patient_always_without_warnings
  }
}

#' Where the public page of the validation rules explains a rule
#'
#' @param rule_ids The rules' numbers
#' @param sR String resources
#' @param ref The state of the toolkit's repository whose page is meant
#' @return The addresses, one per number, NA for a rule without a name in the
#'   string resources, since the page does not know it either
validation_rule_urls <- function(rule_ids, sR, ref = report_sources_ref()) {
  named <- as.character(rule_ids) %in%
    names(sR$`tbl-validation-summary`$rule_names)
  ifelse(named,
         paste0("https://github.com/NeoIPC/Surveillance-Toolkit/blob/", ref,
                "/docs/validation-rules.md#rule-", rule_ids),
         NA_character_)
}

#' Let a table divide above rows of its own in the PDF
#'
#' A table that fits on a page stands on one. Where that would leave more than
#' half of the page before it empty, it divides between two of its groups of
#' rows, and a table without groups moves as a whole. This is for one whose rows
#' stand each for itself: reports/filters/keep-tables-whole.lua finds the word
#' that it puts into a cell of a row, and the table may divide above that row by
#' the same rule. LaTeX prints nothing for the word.
#' @param gt_tbl The table
#' @param column The name of a column whose cells take the word
#' @param rows The numbers of the rows
#' @return The table, as it is in every format but the PDF
let_divide_above <- function(gt_tbl, column, rows) {
  if (!knitr::is_latex_output() || length(rows) == 0L) return(gt_tbl)
  gt::text_transform(
    gt_tbl,
    locations = gt::cells_body(columns = tidyselect::all_of(column), rows = rows),
    fn = function(text) paste0(text, "\\neoipcapart{}"))
}

#' Link cells of a table without giving them the colour of a link
#'
#' For a column in which every entry is a link, where the colour would only
#' set the column apart. In Word the link is a field, since a hyperlink of its
#' own names an entry of the document's list of addresses, which gt writes
#' only where it saves the document itself; gt takes the content of a cell for
#' markup where it stands in the container that its own Markdown cells have
#' (gt 1.4.0). A format beside HTML, PDF, and Word prints the plain text.
#' @param gt_tbl The table
#' @param column The name of the column
#' @param urls An address per row, NA for a row without a link
#' @return The table
link_in_text_colour <- function(gt_tbl, column, urls) {
  rows <- which(!is.na(urls))
  if (length(rows) == 0L) return(gt_tbl)
  gt::fmt(
    gt_tbl, columns = tidyselect::all_of(column), rows = rows,
    fns = list(
      html = function(x) paste0(
        "<a href=\"", urls[rows], "\" style=\"color: inherit;\">",
        htmltools::htmlEscape(x), "</a>"),
      latex = function(x) paste0(
        "\\href{", gsub("#", "\\#", urls[rows], fixed = TRUE),
        "}{\\normalcolor ", escape_latex(x), "}"),
      word = function(x) {
        run <- function(...) paste0("<w:r><w:rPr/>", ..., "</w:r>")
        mark <- function(type)
          run("<w:fldChar w:fldCharType=\"", type, "\"/>")
        paste0(
          "<md_container><w:p><w:pPr/>", mark("begin"),
          run("<w:instrText xml:space=\"preserve\"> HYPERLINK \"", urls[rows],
              "\" </w:instrText>"),
          mark("separate"),
          run("<w:t xml:space=\"preserve\">", htmltools::htmlEscape(x), "</w:t>"),
          mark("end"), "</w:p></md_container>")
      },
      default = as.character))
}

# NEOIPC-PERMANENT(dataset-format): the rules by the first release of
# neoipcr that holds them, counted from 0.0.0.9009, the first release whose
# stored datasets carry the stamp. A later release that registers rules
# gains its own entry, and the id test in test-validation-summary-blanks.R
# checks this map against the pinned package's `validation_rule_ids()`, so
# a pin that moves to new rules catches the missing entry. Rule 16 stood in
# the registry up to neoipcr 0.0.0.9001 and is gone with 0.0.0.9002, so no
# release this map counts holds it.
validation_rule_releases <- list("0.0.0.9009" = c(1:15, 17:75))

#' Fill the rules a stored dataset must have run but does not list with zero
#'
#' The joined table leaves a rule one dataset's summary does not list empty
#' on that side. Only that dataset's own stamp tells what the counts rest
#' on: the cell prints 0 where the stamp stands at or after the release
#' `validation_rule_releases` first holds the rule — the stamp names the
#' neoipcr that calculated the dataset, and that release's registry held the
#' rule, which is what the 0 rests on; it does not say the rule ran on the
#' import behind the file, which an earlier version may have made — and
#' stays blank where the stamp is older, missing, or unparseable and where
#' the map does not name the rule, since the rule may not have existed in
#' that build. Rule 45 is the
#' exception neoipcr's own import makes: the pass leaves it out where the
#' dataset's options set `include_ineligible_patients` (neoipcr
#' `R/import-dhis2.R`, `.eligibility_rules`), so such a side keeps its blank
#' whatever its stamp. Each side's metadata travels on its summary as the
#' `neoipcr_metadata` attribute; a summary without it reads as a dataset of
#' no known stamp. The totals rows are complete on both sides and stay
#' untouched.
#' @param joined The per-rule counts joined across the summaries, the
#'   per-side count columns named by their index in `summaries`.
#' @param summaries The summaries behind `joined`, in the same order.
#' @param count_cols The joined's per-side count columns.
#' @return `joined`, with the proven rules' empty cells filled with 0.
fill_known_rule_zero_counts <- function(joined, summaries, count_cols) {
  rule_ids <- unique(joined$rule_id)
  rule_ids <- rule_ids[!is.na(rule_ids)]
  first_release <- function(rule_id) {
    hits <- vapply(validation_rule_releases, function(rules) rule_id %in% rules,
                   logical(1))
    if (!any(hits)) return(NULL)
    package_version(names(validation_rule_releases)[which(hits)[1]])
  }
  for (i in seq_along(summaries)) {
    metadata <- attr(summaries[[i]], "neoipcr_metadata")
    stamp <- dataset_neoipcr_version(metadata)
    if (is.null(stamp))
      next
    skip_rule_45 <- isTRUE(
      metadata$dataset_options$include_ineligible_patients)
    proven <- rule_ids[vapply(rule_ids, function(rule_id) {
      release <- first_release(rule_id)
      !is.null(release) && stamp >= release && !(skip_rule_45 && rule_id == 45L)
    }, logical(1))]
    side_cols <- intersect(paste0(c("removed_", "exempted_", "warned_"), i),
                           count_cols)
    for (col in side_cols) {
      fill_rows <- !is.na(joined$rule_id) & joined$rule_id %in% proven &
        is.na(joined[[col]])
      joined[[col]][fill_rows] <- 0L
    }
  }
  joined
}

#' Format the validation summaries of one or more datasets as a table
#'
#' One row per rule that flagged a record, in rule order, with the kind of
#' record the rule concerns and its counts, then one row per record kind with
#' the totals across all rules. `summaries` is a list of `validationSummary`
#' tibbles as neoipcr's `import_dhis2()` documents them (`rule_id`,
#' `record_kind`, `n_removed`, `n_exempted`, `n_warned`, the totals rows
#' carrying `NA` for the rule); when the list is named, each name labels a
#' column group over its dataset's counts. Where a stored summary does not
#' list a rule another's rows show, the cell prints 0 or stays blank by the
#' rule's own provenance — see [fill_known_rule_zero_counts()], which the
#' table applies and which reads each summary's `neoipcr_metadata` attribute,
#' the dataset metadata the caller carries on it. The footnotes read that
#' attribute too, for what the summary's totals count. A summary without
#' `n_warned` gets no column of warnings, and a footnote of its own on its
#' removed records, which include the warnings' records.
#' `NULL` when no summary removed, exempted, or warned of anything, so the
#' caller can say so instead of printing a table of zeros.
#' @param summaries List of validation-summary tibbles, named to label each
#'   dataset's column group; each may carry the `neoipcr_metadata` attribute,
#'   the dataset metadata as the dataset stored it.
#' @param sR String resources
#' @param font_size The table's font size, as `compute_col_widths()` gives the
#'   report's other tables; NULL keeps gt's default
#' @return A gt table, or NULL
format_validation_summary_table <- function(summaries, sR, font_size = NULL) {
  strings <- sR$`tbl-validation-summary`
  kind_labels <- record_kind_labels(sR)

  # NEOIPC-PERMANENT(validation-summary-warnings): a stored reference dataset
  # or partner-data file written before neoipcr counted the records a warning
  # flagged apart from the removed ones carries no `n_warned`. Such a file
  # outlives every deployment, and the rules that are warnings now removed
  # their records then, so its removed records include them; without this the
  # table would refuse the file.
  has_warned <- vapply(summaries, \(summary) "n_warned" %in% names(summary), logical(1))
  counts <- purrr::map2(summaries, seq_along(summaries), function(summary, i) {
    counted <- summary |>
      dplyr::select("rule_id", "record_kind", "n_removed", "n_exempted",
                    tidyselect::any_of("n_warned")) |>
      dplyr::mutate(
        rule_id     = as.integer(.data$rule_id),
        record_kind = as.character(.data$record_kind)) |>
      dplyr::rename(
        !!paste0("removed_", i)  := "n_removed",
        !!paste0("exempted_", i) := "n_exempted")
    if (has_warned[[i]])
      counted <- dplyr::rename(counted, !!paste0("warned_", i) := "n_warned")
    counted
  })
  joined <- purrr::reduce(counts, dplyr::full_join, by = c("rule_id", "record_kind"))
  count_cols <- setdiff(names(joined), c("rule_id", "record_kind"))
  if (length(summaries) > 1L)
    joined <- fill_known_rule_zero_counts(joined, summaries, count_cols)
  if (!any(unlist(joined[count_cols]) > 0, na.rm = TRUE))
    return(NULL)

  # interpolate_translation() refuses a zero-length value, so a row set that
  # is empty — a summary with totals but no rule rows cannot arise from
  # neoipcr, but the shape is allowed — gets its labels without it.
  labels_for <- function(template, ...) {
    values <- list(...)
    if (length(values[[1]]) == 0L) character() else
      as.character(interpolate_translation(template, ...))
  }
  rules <- joined |>
    dplyr::filter(!is.na(.data$rule_id)) |>
    dplyr::arrange(.data$rule_id) |>
    dplyr::mutate(
      label   = validation_rule_labels(.data$rule_id, sR),
      records = unname(kind_labels[.data$record_kind]),
      total   = FALSE)
  totals <- joined |>
    dplyr::filter(is.na(.data$rule_id)) |>
    dplyr::mutate(record_kind = factor(.data$record_kind, levels = names(kind_labels))) |>
    dplyr::arrange(.data$record_kind) |>
    dplyr::mutate(
      label   = labels_for(
        strings$total_label, records = unname(kind_labels[as.character(.data$record_kind)])),
      records = NA_character_,
      total   = TRUE)
  tbl_data <- dplyr::bind_rows(rules, totals) |>
    dplyr::select("label", "records", tidyselect::all_of(count_cols), "total")

  tbl <- tbl_data |>
    dplyr::select(!"total") |>
    gt::gt(rowname_col = "label") |>
    gt::sub_missing(missing_text = "") |>
    link_in_text_colour("label", c(
      validation_rule_urls(rules$rule_id, sR), rep(NA_character_, nrow(totals)))) |>
    gt::tab_options(
      latex.header_repeat = TRUE,
      latex.use_longtable = TRUE,
      table.width = gt::pct(100),
      table.font.size = font_size,
      footnotes.marks = "extended") |>
    gt::fmt_integer(
      columns = tidyselect::all_of(count_cols),
      sep_mark = sR$digit_group_separator,
      min_sep_threshold = 2) |>
    gt::cols_label(records = strings$records) |>
    gt::tab_style(
      style = gt::cell_text(weight = "bold"),
      locations = list(
        gt::cells_column_spanners(),
        gt::cells_column_labels(),
        gt::cells_stub(rows = tbl_data$total))) |>
    gt::tab_style(
      style = gt::cell_borders(sides = "top", weight = gt::px(2)),
      locations = list(
        gt::cells_body(rows = which(tbl_data$total)[1]),
        gt::cells_stub(rows = which(tbl_data$total)[1]))) |>
    # Two rules stay together at the least, and the totals with the last one.
    let_divide_above("records", seq_len(nrow(rules))[-(1:2)]) |>
    gt::tab_source_note(strings$rule_footnote)

  # What a dataset's counts say follows the release that built it, so each
  # dataset has notes of its own. One that both have alike stands at the first
  # alone, whose column has the same head.
  # NEOIPC-PERMANENT(dataset-format): from version 2 on, the rows for all rules
  # say what became of the dataset. One without the number was imported while
  # they counted the records that the findings concern, and it outlives every
  # release.
  noted <- character()
  note_at <- function(tbl, column, note) {
    note <- as.character(note)
    if (note %in% noted) return(tbl)
    noted <<- c(noted, note)
    gt::tab_footnote(
      tbl, footnote = note,
      locations = gt::cells_column_labels(columns = tidyselect::all_of(column)),
      placement = "right")
  }
  for (i in seq_along(summaries)) {
    cols <- c(paste0("removed_", i), paste0("exempted_", i),
              if (has_warned[[i]]) paste0("warned_", i))
    final_count <- isTRUE(
      attr(summaries[[i]], "neoipcr_metadata")$validation_summary_version >= 2)
    # The removed records of a summary without `n_warned` include the
    # warnings' records.
    removed_note <- if (final_count) {
      interpolate_translation(strings$removed_footnote, column = strings$removed)
    } else if (has_warned[[i]]) {
      interpolate_translation(strings$removed_footnote_earlier, column = strings$removed)
    } else {
      interpolate_translation(strings$warned_absent_footnote, column = strings$removed)
    }
    exempted_note <- if (final_count) {
      interpolate_translation(strings$exempted_footnote, column = strings$exempted)
    } else {
      interpolate_translation(strings$exempted_footnote_earlier, column = strings$exempted)
    }
    tbl <- tbl |>
      gt::cols_label(
        !!cols[1] := strings$removed,
        !!cols[2] := strings$exempted) |>
      note_at(cols[1], removed_note) |>
      note_at(cols[2], exempted_note)
    if (has_warned[[i]])
      tbl <- tbl |>
        gt::cols_label(!!cols[3] := strings$warned) |>
        note_at(cols[3], if (final_count) {
          interpolate_translation(strings$warned_footnote, column = strings$warned)
        } else {
          interpolate_translation(strings$warned_footnote_earlier, column = strings$warned)
        })
    if (!is.null(names(summaries)))
      tbl <- tbl |>
        gt::tab_spanner(label = names(summaries)[i], columns = tidyselect::all_of(cols),
                        id = paste0("dataset_", i))
  }
  # The rules' names wrap in a stub of a fixed width, and every other column
  # keeps its natural one, so that none is set narrower than its text. The
  # stub leaves 22 % of the line to the record kinds and 9 % to each count, and
  # 1 % more for each letter that a count's head has beyond 8, as many as the
  # longest English one. It keeps 18 %, which the longest word in it needs.
  # cols_width() evaluates its formula without its environment, so the width
  # is injected into it.
  head_letters <- unlist(lapply(has_warned, function(warned)
    nchar(c(strings$removed, strings$exempted, if (warned) strings$warned))))
  stub_width <- gt::pct(max(18, 78 - sum(9 + pmax(0, head_letters - 8))))
  rlang::inject(gt::cols_width(tbl, gt::stub() ~ !!stub_width))
}

#' Set the columns of a table closer together in the PDF
#'
#' LaTeX puts 6 pt on each side of a column. Half of that gives a table of many
#' narrow columns the room that heads need which are longer in another language.
#' Where the columns do not fill the line, gt spreads them over it, so a table
#' with room to spare looks the same.
#' @param tbl A gt table
#' @return In a PDF, the table's LaTeX with gaps of half the width, as gt hands
#'   it to knitr; `tbl` as it is in every other format
narrow_column_gaps <- function(tbl) {
  if (!knitr::is_latex_output()) return(tbl)
  latex <- gt::as_latex(tbl)
  latex[] <- sub("\\begin{longtable", "\\setlength{\\tabcolsep}{3pt}\n\\begin{longtable",
                 latex, fixed = TRUE)
  latex
}

#' Whether a dataset's reconciliation summary holds anything to show: absent
#' on a dataset written before neoipcr recorded one, or calculated from a raw
#' dataset written before then, and empty (0×0) on one imported with the
#' reconciliations switched off.
#' @param summary The `reconciliationSummary` slot of a calculated dataset
#' @return TRUE when the slot is a table with columns
has_reconciliation_summary <- function(summary) {
  !is.null(summary) && ncol(summary) > 0L
}

#' The label of each reconciliation, keyed by the id neoipcr gives it
#'
#' The string resources key a label by what the reconciliation repairs, not
#' by its id, so the ids `neoipcr::reconciliation_ids()` lists are mapped
#' here. The labels are listed one by one as literal `sR$` references: the
#' string-layer check reads those to tell a live key from a dead one.
#' @param sR String resources
#' @return A list of labels named by reconciliation id
reconciliation_labels <- function(sR) list(
  "1" = sR$`tbl-reconciliation-summary`$reconciliations$admission_day_of_life,
  "2" = sR$`tbl-reconciliation-summary`$reconciliations$form_day_of_life,
  "3" = sR$`tbl-reconciliation-summary`$reconciliations$gestation_days_from_text,
  "4" = sR$`tbl-reconciliation-summary`$reconciliations$implausible_gestation_days,
  "5" = sR$`tbl-reconciliation-summary`$reconciliations$ssi_secondary_bsi_agents,
  "6" = sR$`tbl-reconciliation-summary`$reconciliations$culture_negative_sepsis_agents)

#' How the reconciliation labels differ from the reconciliations neoipcr
#' applies
#'
#' A reconciliation without a label keeps its row in the reconciliation table,
#' labelled by its number, so a difference does not fail the render; it is
#' reported instead, naming each id neoipcr applies that has no label here and
#' each id labelled here that neoipcr does not apply. A label whose string
#' resource is missing counts as no label, since its row falls back the same
#' way.
#' @param sR String resources
#' @param ids The reconciliation ids, as `neoipcr::reconciliation_ids()` lists
#'   them
#' @return The warning to log, or NULL when every id has a label and every
#'   label an id
reconciliation_label_mismatch <- function(sR, ids) {
  labels <- reconciliation_labels(sR)
  labelled <- as.integer(names(labels)[!vapply(labels, is.null, logical(1))])
  ids <- as.integer(ids)
  missing <- setdiff(ids, labelled)
  surplus <- setdiff(labelled, ids)
  if (length(missing) == 0L && length(surplus) == 0L)
    return(NULL)
  paste0(
    "The reconciliation labels do not match neoipcr::reconciliation_ids()",
    if (length(missing) > 0L)
      paste0("; no label for ", paste(missing, collapse = ", ")),
    if (length(surplus) == 1L)
      paste0("; a label for ", surplus, ", which neoipcr does not apply"),
    if (length(surplus) > 1L)
      paste0("; labels for ", paste(surplus, collapse = ", "),
             ", which neoipcr does not apply"),
    ".",
    if (length(missing) > 0L)
      " The table labels a reconciliation without a label by its number.")
}

#' Log a warning when the reconciliation labels differ from the
#' reconciliations the loaded neoipcr applies, as
#' [reconciliation_label_mismatch()] describes it.
#' @param sR String resources
#' @return The warning, invisibly, or NULL when the labels match
check_reconciliation_labels <- function(sR) {
  mismatch <- reconciliation_label_mismatch(sR, neoipcr::reconciliation_ids())
  if (!is.null(mismatch))
    logWarn(logger::skip_formatter(mismatch), namespace = "report-common")
  invisible(mismatch)
}

#' The rows of the reconciliation summary table
#'
#' One row per reconciliation, in id order, with its label, the kind of record
#' it acts on and, per dataset, the records it repaired and the ones it
#' reported and kept as stored. `summaries` is a list of
#' `reconciliationSummary` tibbles as neoipcr's `import_dhis2()` documents
#' them (`reconciliation_id`, `record_kind`, `n_repaired`, `n_reported`), in
#' the order their columns are shown. A count is `NA` where the import could
#' not read the records the reconciliation acts on, and where a dataset does
#' not carry the reconciliation at all. The reported columns are left out
#' unless some dataset reported a record, since a column of zeros tells the
#' reader nothing. An id without a label, as a dataset written by a newer
#' neoipcr can carry, is labelled by its number, and a record kind without one
#' by its name. Kept free of gt so that a test can run it where gt is not
#' installed.
#' @param summaries List of reconciliation-summary tibbles
#' @param sR String resources
#' @return A tibble with `label`, `records` and, for the i-th summary,
#'   `repaired_<i>` and, where shown, `reported_<i>`; NULL when every count is
#'   zero, so the caller can say so instead of printing a table of zeros
reconciliation_summary_rows <- function(summaries, sR) {
  strings <- sR$`tbl-reconciliation-summary`
  kind_labels <- record_kind_labels(sR)
  labels <- reconciliation_labels(sR)

  counts <- purrr::map2(summaries, seq_along(summaries), function(summary, i) {
    summary |>
      dplyr::select("reconciliation_id", "record_kind", "n_repaired", "n_reported") |>
      dplyr::mutate(
        reconciliation_id = as.integer(.data$reconciliation_id),
        record_kind       = as.character(.data$record_kind)) |>
      dplyr::rename(
        !!paste0("repaired_", i) := "n_repaired",
        !!paste0("reported_", i) := "n_reported")
  })
  joined <- purrr::reduce(counts, dplyr::full_join, by = c("reconciliation_id", "record_kind")) |>
    dplyr::arrange(.data$reconciliation_id)
  count_cols <- setdiff(names(joined), c("reconciliation_id", "record_kind"))
  # A missing count is not a zero: the import could not read the records that
  # reconciliation acts on, so it cannot say that none needed reconciling, and
  # the table shows the gap rather than a sentence that would hide it.
  values <- unlist(joined[count_cols])
  if (all(!is.na(values) & values == 0L))
    return(NULL)
  reported_cols <- count_cols[startsWith(count_cols, "reported_")]
  if (!any(unlist(joined[reported_cols]) > 0L, na.rm = TRUE))
    count_cols <- setdiff(count_cols, reported_cols)

  label_of <- function(id) {
    label <- labels[[as.character(id)]]
    if (is.null(label))
      as.character(interpolate_translation(strings$unknown_label, reconciliation = id))
    else
      label
  }
  joined |>
    dplyr::mutate(
      label   = purrr::map_chr(.data$reconciliation_id, label_of),
      records = dplyr::coalesce(unname(kind_labels[.data$record_kind]), .data$record_kind)) |>
    dplyr::select("label", "records", tidyselect::all_of(count_cols))
}

#' Whether a reconciliation corrected any record of the datasets compared
#'
#' The sentence that announces the table of the reconciliations says that
#' records were corrected, so it asks this first. Rows in the table are
#' not enough: they can count only records that were reported and kept as
#' stored, or show a dash for a count the dataset does not give.
#' @param summaries List of the `reconciliationSummary` slots that the report
#'   compares, `NULL` for a dataset without one
#' @return TRUE where a dataset counts a repaired record
reconciliation_corrected_records <- function(summaries) {
  repaired <- unlist(lapply(summaries, `[[`, "n_repaired"))
  any(repaired > 0L, na.rm = TRUE)
}

#' Format the reconciliation summaries of one or more datasets as a table
#'
#' The rows [reconciliation_summary_rows()] builds, as a gt table; when
#' `summaries` is named, each name labels a column group over its dataset's
#' counts. A missing count shows as the dash the report's other tables show
#' for a missing value, and a note under the table says what it means.
#' @param summaries List of reconciliation-summary tibbles, named to label
#'   each dataset's column group
#' @param sR String resources
#' @param font_size The table's font size, as `compute_col_widths()` gives the
#'   report's other tables; NULL keeps gt's default
#' @return A gt table, or NULL when every count is zero
format_reconciliation_summary_table <- function(summaries, sR, font_size = NULL) {
  rows <- reconciliation_summary_rows(summaries, sR)
  if (is.null(rows))
    return(NULL)
  strings <- sR$`tbl-reconciliation-summary`
  count_cols <- setdiff(names(rows), c("label", "records"))

  tbl <- rows |>
    gt::gt(rowname_col = "label") |>
    gt::sub_missing() |>
    gt::tab_options(
      latex.header_repeat = TRUE,
      latex.use_longtable = TRUE,
      table.width = gt::pct(100),
      table.font.size = font_size,
      footnotes.marks = "extended") |>
    gt::fmt_integer(
      columns = tidyselect::all_of(count_cols),
      sep_mark = sR$digit_group_separator,
      min_sep_threshold = 2) |>
    gt::cols_label(records = sR$`tbl-validation-summary`$records) |>
    gt::tab_style(
      style = gt::cell_text(weight = "bold"),
      locations = list(gt::cells_column_spanners(), gt::cells_column_labels()))
  # The labels are phrases, so the stub is the one column given a width,
  # which wraps them; without one the PDF sets each label on one line past
  # the margin. The record kinds and the counts take their natural width, as
  # in the validation summary table, so no header and no column group's label
  # is set narrower than its text. The stub leaves 20 % of the line to the
  # record kinds and 13 % to each count, room for headers and column group
  # labels well beyond the English ones. cols_width() evaluates its formula
  # without its environment, so the width is injected into it.
  stub_width <- gt::pct(80 - 13 * length(count_cols))
  tbl <- rlang::inject(gt::cols_width(tbl, gt::stub() ~ !!stub_width))
  if (anyNA(rows[count_cols]))
    tbl <- tbl |>
      gt::tab_source_note(strings$missing_count_footnote)
  if ("reported_1" %in% count_cols)
    tbl <- tbl |>
      gt::tab_footnote(
        footnote = interpolate_translation(strings$reported_footnote, column = strings$reported),
        locations = gt::cells_column_labels(columns = "reported_1"),
        placement = "right")

  for (i in seq_along(summaries)) {
    repaired <- paste0("repaired_", i)
    reported <- paste0("reported_", i)
    tbl <- tbl |>
      gt::cols_label(!!repaired := strings$repaired)
    if (reported %in% count_cols)
      tbl <- tbl |>
        gt::cols_label(!!reported := strings$reported)
    if (!is.null(names(summaries)))
      tbl <- tbl |>
        gt::tab_spanner(label = names(summaries)[i],
                        columns = tidyselect::all_of(intersect(c(repaired, reported), count_cols)),
                        id = paste0("dataset_", i))
  }
  tbl
}

#' Format dataset metadata and counts into display-ready values (dR fields)
#' @param metadata List with data_up_to, effective_analysis_period, countries,
#'   dataset_options, and the effective_analysis_period_is_whole_range_import
#'   record neoipcr stamps on an edition's dataset
#' @param counts Named list of raw numeric values (n_departments, n_patients, etc.)
#' @param sR String resources
#' @return Named list of formatted display values
format_dataset_resources <- function(metadata, counts, sR) {
  if (is.null(sR$decimal_mark)) {
    rlang::abort(paste0("The string resources carry no decimal mark; the ",
                        "setups read it from gt with table_decimal_mark() ",
                        "where they build the report locale."))
  }
  fmt_decimal <- function(x) {
    # The same mark the shares carry: format() follows options(OutDec), so it
    # is pinned to the dot and the mark arrives from the resources the setups
    # read from gt — an opening prints "12,5 days" beside its "100,0 %".
    sub(".", sR$decimal_mark,
        format(x, digits = 2, nsmall = 1, scientific = FALSE,
               decimal.mark = "."),
        fixed = TRUE)
  }

  result <- list(
    dataUpToTimestamp = if (!is.null(metadata$data_up_to)) {
      format_timestamp_named(metadata$data_up_to, sR)
    } else {
      format_timestamp_named(lubridate::now("UTC"), sR)
    },
    effectiveAnalysisPeriod = if (!is.null(metadata$effective_analysis_period)) {
      paste(
        format_date_named(metadata$effective_analysis_period$from, sR),
        format_date_named(metadata$effective_analysis_period$to, sR),
        sep = "\u2013"
      )
    } else {
      sR$not_available
    },
    selectedSurveillanceEnds = format_selected_surveillance_ends(
      metadata$dataset_options$surveillance_end_from,
      metadata$dataset_options$surveillance_end_to,
      sR
    ),
    effectiveAnalysisPeriodFootnote = if (isTRUE(
      metadata$effective_analysis_period_is_whole_range_import)) {
      # neoipcr calculated this dataset from a whole-range import and
      # records that its period is that import's span; the report presents
      # one class or range of those patients, and the plain footnote would
      # name the wrong ones. The stored bounds are no sign: an import
      # narrowed at the source carries the very options an edition stores.
      sR$headerList$effectiveAnalysisPeriodFootnoteEdition
    } else {
      sR$headerList$effectiveAnalysisPeriodFootnote
    },
    countriesList = {
      countries_data <- metadata$countries
      if (!is.data.frame(countries_data)) {
        countries_data <- tibble::tibble(name = countries_data)
      }
      # format_countries expects `name` (the raw, locale-independent
      # DHIS2 org unit name) as the lookup key into sR$countryNames.
      format_countries(countries_data)
    },
    birthweightFilter = format_range_filter(
      metadata$dataset_options$birth_weight_from,
      metadata$dataset_options$birth_weight_to,
      sR$gramm_abbreviation, sR$headerList$allBirthweights
    ),
    gestationalAgeFilter = format_range_filter(
      metadata$dataset_options$gestational_age_from,
      metadata$dataset_options$gestational_age_to,
      sR$week_abbreviation, sR$headerList$allGestationalAges
    ),
    numberOfDepartments = format_integer(counts$n_departments),
    numberOfPatients = format_integer(counts$n_patients),
    numberOfAdmissions = format_integer(counts$n_enrollments),
    sumOfPatientDays = format_integer(counts$n_patient_days),
    # The mean keeps its "days" wording only where it has a value to word:
    # a count the dataset lacks leaves character(0) and the list's empty
    # value line, while counts with no ratio — a missing one, or no
    # admissions to divide by — stand as NA, printed unworded like every
    # other NA count. The formatter turns those ratios into the strings
    # "NA", "Inf", or "NaN", which pass the lists' printability guard and
    # pick up the days wording. Each count is read with the arithmetic guard,
    # since both enter the division; a date, a text count, or a list there
    # leaves the mean as NA like a missing count, and a factor, whose
    # comparison gives NA, is caught before the `> 0` test reads it.
    meanSurveillanceTime = {
      time_days <- counts$n_patient_days
      time_admissions <- counts$n_enrollments
      if (length(time_days) == 0L || length(time_admissions) == 0L) {
        character(0)
      } else if (arithmetic_count_printable(time_days) &&
                 arithmetic_count_printable(time_admissions) &&
                 time_admissions > 0) {
        fmt_decimal(time_days / time_admissions)
      } else {
        NA_character_
      }
    },
    numberOfSevereInfections = format_integer(counts$n_severe_infections)
  )

  # The patients with at least one severe infection: an optional field like the
  # infectious agents', so a dataset without the slot leaves no field for the
  # opening sentence to print, and its clause is left out.
  # NEOIPC-PERMANENT(dataset-format): never make this field required. A stored
  # dataset outlives every release, and these reports render a dataset saved
  # before the slot existed no matter how far compatibility moves on.
  if (!is.null(counts$n_patients_with_severe_infection)) {
    result$numberOfPatientsWithSevereInfection <- format_integer(
      counts$n_patients_with_severe_infection
    )
  }

  # The patient records without a recorded birth weight: optional as well,
  # since a dataset over a birth-weight class or gestational-age range has no
  # such count.
  # NEOIPC-PERMANENT(dataset-format): see the patients with a severe infection
  # above; a stored dataset without the count gives no figure, never a 0.
  if (!is.null(counts$n_patients_without_birth_weight)) {
    result$numberOfPatientsWithoutBirthWeight <- format_integer(
      counts$n_patients_without_birth_weight
    )
  }

  # Infectious agent fields (optional — present in Reference-Report and
  # Partner-Report): like the patients' slot above, a stored dataset before
  # the infectious-agent columns leaves no field for the openings, and the
  # setups then keep those openings out; where the fields are there, the
  # setups let the opening through only under a printability test on these
  # counts, and infectious_agents_opening() then agrees with them.
  if (!is.null(counts$n_infectious_agents)) {
    result$numberOfInfectiousAgents <- format_integer(counts$n_infectious_agents)
  }
  if (!is.null(counts$n_infections_with_agent)) {
    result$numberOfInfectionsWithAgent <- format_integer(counts$n_infections_with_agent)
  }

  # Surgery fields (optional — present in Reference-Report)
  if (!is.null(counts$n_surgical_departments)) {
    result$numberOfSurgicalDepartments <- format_integer(counts$n_surgical_departments)
    # The share of departments that operate, guarded under the same rule as
    # the operated-patients' share below: a denominator of zero or NA turns
    # the division into "Inf" or "NaN", which format through the percent word
    # and pass the printability guard. An unprintable numerator or a
    # denominator that is unprintable or zero stands the share as NA, like
    # every other NA count. Both counts are read with the arithmetic guard,
    # since both enter the division; one that is not a number stands the
    # share as NA like an unprintable one.
    result$proportionOfSurgicalDepartments <- if (
      length(counts$n_surgical_departments) == 0L ||
      length(counts$n_departments) == 0L) {
      character(0)
    } else if (arithmetic_count_printable(counts$n_surgical_departments) &&
      arithmetic_count_printable(counts$n_departments) &&
      counts$n_departments > 0) {
      format_percent_value(
        fmt_decimal(counts$n_surgical_departments / counts$n_departments * 100),
        sR)
    } else {
      NA_character_
    }
  }
  if (!is.null(counts$n_surgical_procedures)) {
    result$numberOfSurgicalProcedures <- format_integer(counts$n_surgical_procedures)
  }
  if (!is.null(counts$n_surgical_patients)) {
    result$numberOfSurgicalPatients <- format_integer(counts$n_surgical_patients)
    # The share of the dataset's patients operated on, worded like the
    # departments' share above and guarded under the same rule as the mean
    # surveillance time's ratio: a slot carrying no value leaves the share
    # without one, while an unprintable numerator or a denominator that is
    # unprintable or zero stands the share as NA, printed unworded like every
    # other NA count. Both counts are read with the arithmetic guard, since
    # both enter the division.
    result$proportionOfOperatedPatients <- if (length(counts$n_surgical_patients) == 0L ||
      length(counts$n_patients) == 0L) {
      character(0)
    } else if (arithmetic_count_printable(counts$n_surgical_patients) &&
      arithmetic_count_printable(counts$n_patients) && counts$n_patients > 0) {
      format_percent_value(
        fmt_decimal(counts$n_surgical_patients / counts$n_patients * 100), sR)
    } else {
      NA_character_
    }
  }
  if (!is.null(counts$n_surgical_procedures) && !is.null(counts$n_surgical_patients)) {
    # The procedures per patient operated on, under the same rule as the mean
    # surveillance time's ratio above: an operated-patient count of zero
    # turns the division into the strings "Inf" or "NaN", which pass the
    # lists' printability guard and print as figures. A ratio with no divisor
    # stands as NA like every other NA count, a slot carrying no value leaves
    # the ratio itself without one, and each count is read with the arithmetic
    # guard, since both enter the division.
    per_procedures <- counts$n_surgical_procedures
    per_patients <- counts$n_surgical_patients
    result$numberOfSurgicalProceduresPerPatient <- {
      if (length(per_procedures) == 0L || length(per_patients) == 0L) {
        character(0)
      } else if (arithmetic_count_printable(per_procedures) &&
                 arithmetic_count_printable(per_patients) && per_patients > 0) {
        fmt_decimal(per_procedures / per_patients)
      } else {
        NA_character_
      }
    }
  }

  result
}

#' The note on the count of surgical site infections, with those left out
#'
#' neoipcr leaves a surgical site infection recorded as present at the time of
#' surgery out of the rate and counts it apart. The note on the count says how
#' many there are, so that a reader who misses one of their own finds it here.
#' @param note The note on the count, ready to print.
#' @param sR The string resources.
#' @param n_present The count apart, as the overall row stores it, or nothing
#'   where the dataset withholds it.
#' @return The note, followed by the sentence where there are any.
ssi_count_note <- function(note, sR, n_present) {
  if (length(n_present) != 1L || is.na(n_present) || n_present == 0) {
    return(note)
  }
  strings <- sR$`tbl-ssi-rate-per-100-procedures`
  paste(note, interpolate_translation(
    if (is_count_one(n_present)) strings$not_counted_one
    else strings$not_counted,
    count = format_integer(n_present)))
}

#' What the interval of a reference's figure over surgical site infections needs
#'
#' neoipcr gives such a figure an interval only from a number of departments and
#' of procedures on, and outside the table of their rate from a number of
#' infections as well, which the reference dataset states.
#' NEOIPC-PERMANENT(dataset-format): never drop the NULL answer. A dataset
#' calculated before that rule states no such numbers, and it outlives every
#' release.
#' @param metadata The reference dataset's metadata.
#' @param sR The string resources.
#' @param include_ci Whether the table prints the reference's intervals.
#' @param rate Whether the note is for the table of the rate itself.
#' @param beside_own Whether the reference stands beside a department's own
#'   figures, which take an interval from fewer, so that the note names it.
#' @return The note for the figures below, ready to print, or NULL.
ssi_interval_minimum_note <- function(metadata, sR, include_ci, rate = FALSE,
                                      beside_own = FALSE) {
  minimum <- metadata$ssi_rate_interval_minimum
  if (is.null(minimum)) {
    return(NULL)
  }
  departments <- format_integer(minimum$departments)
  procedures <- format_integer(minimum$procedures)
  if (rate) {
    return(interpolate_translation(
      if (!include_ci) sR$ssi_rate_interval_note_short
      else if (beside_own) sR$ssi_rate_interval_note_reference
      else sR$ssi_rate_interval_note,
      departments = departments, procedures = procedures))
  }
  interpolate_translation(
    if (!include_ci) sR$ssi_interval_note_short
    else if (beside_own) sR$ssi_interval_note_reference
    else sR$ssi_interval_note,
    infections = format_integer(minimum$infections),
    departments = departments, procedures = procedures)
}

#' The contributors' statement beneath a pooled table
#'
#' The statement words the table's entry of the dataset's contributors slot:
#' its departments, its patients, and — where the table prints quartiles —
#' the departments that reach the quartiles' minimum. Where the table's rows
#' differ in the departments entering their quartiles, the statement gives
#' the rule and each row's count, the rows named as the table prints them;
#' where the table pools measures whose entering departments differ between
#' them, it gives one clause per measure. Every count agrees with the noun after it:
#' English takes the singular where a stored count is exactly one number
#' equal to one, zero and a count that is not one number taking the plural,
#' and the Quartiles half of one entering department reads "1 department
#' with …", without the demonstrative "those" the plural stands with. A
#' dataset that carries no entry, because it
#' predates the contributors or comes without the reference that carries
#' them, leaves the statement out; a withheld number of patients leaves the
#' patients out of the sentence, the form a report of a class or range takes
#' where its division's joint rule withholds the counts. A withheld or
#' missing patient count takes that departments-only form wherever it falls,
#' so on a table pooling measures the sentence loses the measures'
#' clauses along with the patients.
#' @param contrib The dataset's contributors slot, NULL where it has none.
#' @param table The slot of the table the statement stands beneath.
#' @param patients_withheld Whether the dataset withholds the entry's number
#'   of patients, as a read of the dataset's counts answers.
#' @param sR The string resources.
#' @param abr,row The resistance category and row of a per-row entry, where
#'   a table's rows differ in the departments that contribute.
#' @param inclusion NULL where the table prints no quartiles; otherwise a
#'   list with the `rule` ("days" or "count") and the denominator `units`
#'   in words, either the shared number of `departments` that reach the
#'   minimum or, where the rows differ, the `labels` and `counts` of the
#'   rows, and the optional `scope` opening the shared-count sentence:
#'   "plain" (the default) where no unit refers to the row, "row" where the
#'   table's rows each own their denominator, and "share" in the share
#'   table. The per-row list reads it as "for each row" or "for each
#'   share".
#' @param measures NULL, or a list of per-measure inclusions for a table that
#'   pools measures whose entering departments differ between them. Each item
#'   carries a `rule` and its `counts`, and is otherwise as `inclusion`
#'   carries it: a `measure` names the clause in words where the measures
#'   must be told apart, and `labels` stand with the per-row `counts` of a
#'   measure whose printed rows differ, named as the table prints them. A
#'   measure with one shared count needs no `labels`, and the pooled figure a
#'   single entry stands for needs no `measure` name. The shared `"days"` and
#'   `"count"` rules interpolate the measure's `units`; a `rule` that is
#'   neither is a key naming a template of its own in the `sR` contributors
#'   block, which words the rule and needs no `units` — the surgery share's
#'   `inclusionSurgeryShare` among them. The list then carries the
#'   statement's Quartiles half.
#' @param column The heading of the column of pooled figures, with which a
#'   statement without a Quartiles half opens. With that half, it opens with
#'   "Pooled", the heading of every table that shows quartiles.
#' @return The statement, or `character(0)` where the dataset has no entry.
contributors_statement <- function(contrib, table, patients_withheld, sR,
                                   abr = NULL, row = NULL,
                                   inclusion = NULL, measures = NULL,
                                   column = sR$table_headers$pooled) {
  if (is.null(contrib)) {
    return(character(0))
  }
  hit <- contrib$table == table
  hit <- hit & if (is.null(abr)) is.na(contrib$abr) else
    !is.na(contrib$abr) & contrib$abr == abr
  hit <- hit & if (is.null(row)) is.na(contrib$row) else
    !is.na(contrib$row) & contrib$row == row
  if (!any(hit)) {
    return(character(0))
  }
  entry <- contrib[hit, ][1, ]
  # An entry blanked whole — where the withheld coordinate names no part of
  # the table — carries no department count to state either, and a statement
  # that can say nothing of the table stands out entirely. The departments
  # guard takes the length-safe form of the patients guard below.
  if (length(entry$n_departments) != 1L || is.na(entry$n_departments)) {
    return(character(0))
  }
  departments <- format_integer(entry$n_departments)
  # A missing patient count is read as one not to print, the way a withheld
  # one is: the sentence would otherwise name "NA patients".
  if (isTRUE(patients_withheld) || length(entry$n_patients) != 1L ||
      is.na(entry$n_patients)) {
    return(interpolate_translation(
      contributors_pooled_only_key(sR, entry),
      column = column, departments = departments))
  }
  patients <- format_integer(entry$n_patients)
  if (!is.null(measures)) {
    clauses <- contributors_measure_clauses(measures, sR)
    if (length(clauses) == 0L) {
      return(interpolate_translation(
        contributors_pooled_patients_key(sR, entry),
        column = column, departments = departments, patients = patients))
    }
    return(interpolate_translation(
      contributors_measures_key(sR, entry),
      departments = departments, patients = patients,
      clauses = paste(clauses,
                      collapse = sR$contributors$separatorClauses)))
  }
  if (is.null(inclusion)) {
    return(interpolate_translation(
      contributors_pooled_patients_key(sR, entry),
      column = column, departments = departments, patients = patients))
  }
  scope <- if (is.null(inclusion$scope)) "plain" else inclusion$scope
  scope <- rlang::arg_match(scope, c("plain", "row", "share"))
  rule <- if (identical(inclusion$rule, "days")) {
    interpolate_translation(sR$contributors$inclusionDays,
                            units = inclusion$units)
  } else {
    interpolate_translation(sR$contributors$inclusionCount,
                            units = inclusion$units)
  }
  if (!is.null(inclusion$labels)) {
    counts <- contributors_row_counts(sR, inclusion$labels, inclusion$counts,
                                      inclusion$groups)
    if (!nzchar(counts)) {
      return(interpolate_translation(
        contributors_pooled_patients_key(sR, entry),
        column = column, departments = departments, patients = patients))
    }
    return(interpolate_translation(
      contributors_per_row_key(sR, scope, entry),
      departments = departments, patients = patients,
      inclusion_rule = rule, counts = counts))
  }
  interpolate_translation(
    contributors_quartiles_key(sR, scope, entry, inclusion),
    departments = departments, patients = patients,
    quartile_departments = format_integer(inclusion$departments),
    inclusion_rule = rule)
}

# The whole-sentence key answering the stored counts. A singular key is
# named for the placeholders of the counts standing singular in it, the
# counts in the order they appear in the sentence; every key is reached by
# its literal name so the localization extraction and a grep find each one.
contributors_pooled_only_key <- function(sR, entry) {
  if (is_count_one(entry$n_departments)) {
    sR$contributors$pooledOnly_departments_one
  } else {
    sR$contributors$pooledOnly
  }
}

contributors_pooled_patients_key <- function(sR, entry) {
  if (is_count_one(entry$n_departments)) {
    if (is_count_one(entry$n_patients)) {
      sR$contributors$pooledPatients_departments_one_patients_one
    } else {
      sR$contributors$pooledPatients_departments_one
    }
  } else if (is_count_one(entry$n_patients)) {
    sR$contributors$pooledPatients_patients_one
  } else {
    sR$contributors$pooledPatients
  }
}

contributors_quartiles_key <- function(sR, scope, entry, inclusion) {
  one_d <- is_count_one(entry$n_departments)
  one_p <- is_count_one(entry$n_patients)
  one_q <- is_count_one(inclusion$departments)
  cS <- sR$contributors
  if (identical(scope, "row")) {
    if (one_d) {
      if (one_p) {
        if (one_q) {
          cS$pooledPatientsQuartilesRow_departments_one_patients_one_quartile_departments_one
        } else {
          cS$pooledPatientsQuartilesRow_departments_one_patients_one
        }
      } else if (one_q) {
        cS$pooledPatientsQuartilesRow_departments_one_quartile_departments_one
      } else {
        cS$pooledPatientsQuartilesRow_departments_one
      }
    } else if (one_p) {
      if (one_q) {
        cS$pooledPatientsQuartilesRow_patients_one_quartile_departments_one
      } else {
        cS$pooledPatientsQuartilesRow_patients_one
      }
    } else if (one_q) {
      cS$pooledPatientsQuartilesRow_quartile_departments_one
    } else {
      cS$pooledPatientsQuartilesRow
    }
  } else if (identical(scope, "share")) {
    if (one_d) {
      if (one_p) {
        if (one_q) {
          cS$pooledPatientsQuartilesShare_departments_one_patients_one_quartile_departments_one
        } else {
          cS$pooledPatientsQuartilesShare_departments_one_patients_one
        }
      } else if (one_q) {
        cS$pooledPatientsQuartilesShare_departments_one_quartile_departments_one
      } else {
        cS$pooledPatientsQuartilesShare_departments_one
      }
    } else if (one_p) {
      if (one_q) {
        cS$pooledPatientsQuartilesShare_patients_one_quartile_departments_one
      } else {
        cS$pooledPatientsQuartilesShare_patients_one
      }
    } else if (one_q) {
      cS$pooledPatientsQuartilesShare_quartile_departments_one
    } else {
      cS$pooledPatientsQuartilesShare
    }
  } else {
    if (one_d) {
      if (one_p) {
        if (one_q) {
          cS$pooledPatientsQuartiles_departments_one_patients_one_quartile_departments_one
        } else {
          cS$pooledPatientsQuartiles_departments_one_patients_one
        }
      } else if (one_q) {
        cS$pooledPatientsQuartiles_departments_one_quartile_departments_one
      } else {
        cS$pooledPatientsQuartiles_departments_one
      }
    } else if (one_p) {
      if (one_q) {
        cS$pooledPatientsQuartiles_patients_one_quartile_departments_one
      } else {
        cS$pooledPatientsQuartiles_patients_one
      }
    } else if (one_q) {
      cS$pooledPatientsQuartiles_quartile_departments_one
    } else {
      cS$pooledPatientsQuartiles
    }
  }
}

# The per-row list sentence: the share table opens "for each share", every
# other table "for each row" as it stands in the plural key; the list's own
# noun stays plural whatever a row's count is, and only the pooled half
# agrees with its counts.
contributors_per_row_key <- function(sR, scope, entry) {
  one_d <- is_count_one(entry$n_departments)
  one_p <- is_count_one(entry$n_patients)
  cS <- sR$contributors
  if (identical(scope, "share")) {
    if (one_d) {
      if (one_p) {
        cS$pooledPatientsQuartilesPerRowShare_departments_one_patients_one
      } else {
        cS$pooledPatientsQuartilesPerRowShare_departments_one
      }
    } else if (one_p) {
      cS$pooledPatientsQuartilesPerRowShare_patients_one
    } else {
      cS$pooledPatientsQuartilesPerRowShare
    }
  } else if (one_d) {
    if (one_p) {
      cS$pooledPatientsQuartilesPerRow_departments_one_patients_one
    } else {
      cS$pooledPatientsQuartilesPerRow_departments_one
    }
  } else if (one_p) {
    cS$pooledPatientsQuartilesPerRow_patients_one
  } else {
    cS$pooledPatientsQuartilesPerRow
  }
}

contributors_measures_key <- function(sR, entry) {
  if (is_count_one(entry$n_departments)) {
    if (is_count_one(entry$n_patients)) {
      sR$contributors$pooledPatientsQuartilesMeasures_departments_one_patients_one
    } else {
      sR$contributors$pooledPatientsQuartilesMeasures_departments_one
    }
  } else if (is_count_one(entry$n_patients)) {
    sR$contributors$pooledPatientsQuartilesMeasures_patients_one
  } else {
    sR$contributors$pooledPatientsQuartilesMeasures
  }
}

#' The entered quartile departments of a table's rows
#'
#' The dataset fills the entering departments of every quartile-carrying
#' row: the table's shared count where its rows enter alike, each row's own
#' count where they differ. A count of zero enters just as a positive one
#' does, so the blank quartiles a table prints stand beside the reason.
#' A table of which no row shows a quartile prints none of their columns and
#' answers nothing, nor does one without the column, of a dataset saved before
#' the engine carried it.
#' @param dataset The dataset the table reads.
#' @param table The slot of the table.
#' @return NULL, or a list with the shared `count` or the rows' `counts`,
#'   aligned to the table's rows.
table_quartile_departments <- function(dataset, table) {
  tbl <- dataset[[table]]
  if (is.null(tbl)) {
    return(NULL)
  }
  # The entering departments stand bare in a reference dataset. The
  # benchmark join suffixes the embedded reference's whole table `_ref`,
  # and quartiles are computed for the reference side only, so a benchmark
  # table carries this count under that suffix alone.
  suffix <- if ("quartile_departments" %in% names(tbl)) "" else "_ref"
  counts <- tbl[[paste0("quartile_departments", suffix)]]
  if (is.null(counts) || !shows_quartile(tbl, suffix)) {
    return(NULL)
  }
  entered <- unique(counts[!is.na(counts)])
  if (length(entered) == 0L) {
    return(NULL)
  }
  if (length(entered) == 1L) {
    return(list(count = entered))
  }
  list(counts = counts)
}

#' The inclusion clause of a table's statement, where it has quartiles
#'
#' NULL leaves the Quartiles sentence out of the statement, which is also
#' the form a table without quartiles takes and the surgery table takes,
#' whose slot the tables' wiring does not pass to the statement. Where the rows the
#' table prints differ in their entering departments, the clause names
#' them per row through `row_labels`; a row whose label the wiring left
#' unresolved stands unnamed and enters neither the list nor the shared
#' count. A table whose rows differ and gives no labels carries no
#' Quartiles sentence, since its rows would stand unnamed.
#' @param dataset The dataset the table reads.
#' @param table The slot of the table.
#' @param rule "days" or "count", the kind of the row's denominator.
#' @param units The denominator's name in words.
#' @param row_labels The rows' labels as the table prints them, aligned to
#'   its rows; where NULL, differing counts give no clause.
#' @param scope How the statement opens its Quartiles half: "plain",
#'   "row" or "share", as the table's unit refers to the row; it rides the
#'   list on to `contributors_statement()`.
#' @param row_groups The heading that each row stands under, aligned to the
#'   labels, in a table that repeats its row names under several headings.
#' @return The list `contributors_statement()` expects, or NULL.
contributors_inclusion <- function(dataset, table, rule, units,
                                   row_labels = NULL, scope = "plain",
                                   row_groups = NULL) {
  entered <- table_quartile_departments(dataset, table)
  if (is.null(entered)) {
    return(NULL)
  }
  # `[[`, not `$`: `$count` would partially match the `counts` element of a
  # table whose rows differ and mistake its per-row vector for the shared
  # count.
  if (!is.null(entered[["count"]])) {
    return(list(rule = rule, units = units, departments = entered[["count"]],
                scope = scope))
  }
  if (is.null(row_labels) || length(row_labels) != length(entered$counts)) {
    return(NULL)
  }
  # A row the table does not print stands no name and enters no clause.
  # Where the rows it prints all enter alike, the clause gives the rule and
  # the one count they share, even where a row the table does not print
  # differs; the pooled figures keep their origin in the whole stored table.
  shared <- unique(entered$counts[!is.na(row_labels) & !is.na(entered$counts)])
  if (length(shared) == 1L) {
    return(list(rule = rule, units = units, departments = shared,
                scope = scope))
  }
  if (length(shared) == 0L) {
    return(NULL)
  }
  list(rule = rule, units = units, labels = row_labels,
       counts = entered$counts, groups = row_groups, scope = scope)
}

#' The labels and counts of the rows that print quartiles
#'
#' A row whose entering count is missing stands no name, and a label the
#' wiring could not resolve stands no name either: no unnamed count enters
#' the list. A row at zero names its nought, so its blank quartiles print
#' their reason. What only sets a name back in the stub is left out: the dash
#' of a row that belongs to the one above it, and the en spaces that
#' `ia_indent_labels()` in infectious-agent-rows.R puts before a tree's deep
#' rows.
#' @param sR The string resources, which carry the separator between a
#'   label and its count and between the list's entries.
#' @param labels,counts The rows' printed labels and counts, aligned.
#' @param groups The headings the rows stand under, aligned to the labels, or
#'   NULL where no row name repeats.
#' @return "label n, label n" of the named rows, under each of their headings
#'   as "heading: label n, label n; heading: label n", or "".
contributors_row_counts <- function(sR, labels, counts, groups = NULL) {
  keep <- !is.na(counts) & !is.na(labels)
  # Format each count on its own: `format_integer` reaches format(), which
  # pads a vector to the width of its widest element and would write
  # "INV  0" beside a two-digit row.
  counts_txt <- vapply(counts[keep], format_integer, character(1L))
  names_txt <- sub("^(\u2002+|\\\\- )", "", labels[keep])
  entries <- paste0(names_txt, sR$contributors$joinLabelCount, counts_txt)
  in_list <- function(x) paste(x, collapse = sR$contributors$separatorList)
  if (is.null(groups)) {
    return(in_list(entries))
  }
  headings <- unique(groups[keep])
  paste(vapply(headings, function(heading) {
    paste(interpolate_translation(sR$term_label, term = heading),
          in_list(entries[groups[keep] == heading]))
  }, character(1L)), collapse = sR$contributors$separatorClauses)
}

#' The per-measure clauses of a table pooling measures
#'
#' A measure whose named rows share one count names that count, a measure
#' whose named rows differ names each named row's count at nought included,
#' and a measure the dataset carries no named counts of speaks no clause; a
#' row the wiring left unnamed enters none of it, though its count still
#' stands in the pooled figures. A measure given no `measure` word — the
#' table's own measure — needs none, as its clause is the first.
#' @param measures The list the wiring gave `contributors_statement()`. Each
#'   measure's `rule` is either the shared `"days"` or `"count"`, interpolated
#'   over that measure's `units`, or a key naming a template of its own in the
#'   `sR` contributors block, which words the rule and carries no `{units}`
#'   placeholder — the surgery share's `inclusionSurgeryShare` among them.
#' @param sR The string resources.
#' @return The clauses, empty where no measure has quartiles.
contributors_measure_clauses <- function(measures, sR) {
  clauses <- character(0)
  for (m in measures) {
    named <- !is.na(m$counts) &
      if (is.null(m$labels)) TRUE else !is.na(m$labels)
    present <- m$counts[named]
    if (length(present) == 0L) {
      next
    }
    rule <- if (identical(m$rule, "days") || identical(m$rule, "count")) {
      interpolate_translation(
        if (identical(m$rule, "days")) sR$contributors$inclusionDays
        else sR$contributors$inclusionCount, units = m$units)
    } else {
      # A rule that is neither "days" nor "count" names a key of its own. Its
      # wording is inside the template, which carries no placeholder to fill, so
      # this branch hands the interpolation no units.
      interpolate_translation(sR$contributors[[m$rule]])
    }
    entered <- unique(present)
    # A measure-less clause takes no `measure` argument at all:
    # interpolate_translation() rejects a zero-length argument outright,
    # and rightly so — glue handed a NULL there would discard the whole
    # string.
    if (length(entered) == 1L) {
      clauses <- c(clauses, if (is.null(m$measure)) {
        interpolate_translation(
          if (is_count_one(entered)) {
            sR$contributors$clauseShared_departments_one
          } else {
            sR$contributors$clauseShared
          },
          quartile_departments = format_integer(entered),
          inclusion_rule = rule)
      } else {
        interpolate_translation(
          if (is_count_one(entered)) {
            sR$contributors$measureShared_departments_one
          } else {
            sR$contributors$measureShared
          },
          measure = m$measure,
          quartile_departments = format_integer(entered),
          inclusion_rule = rule)
      })
    } else if (length(entered) > 1L && !is.null(m$labels)) {
      counts <- contributors_row_counts(sR, m$labels, m$counts)
      if (nzchar(counts))
        clauses <- c(clauses, if (is.null(m$measure)) {
          interpolate_translation(
            sR$contributors$clausePerRow, inclusion_rule = rule,
            counts = counts)
        } else {
          interpolate_translation(
            sR$contributors$measurePerRow, measure = m$measure,
            inclusion_rule = rule, counts = counts)
        })
    }
  }
  clauses
}

#' The contributors' entry a dataset carries for the statement
#'
#' The reference dataset stands `table_contributors` as a plain frame of its
#' entries; the engine carries the benchmark dataset's slot keyed by the name
#' of the reference it was joined from, and a Partner Report's tables join
#' their benchmark from a reference carried under `ref`. The entry there
#' answers the benchmark's pooled columns; a slot without that name, one an
#' older engine wrote, answers nothing.
#' NEOIPC-PERMANENT(dataset-format): never drop the NULL return and the
#' keyed-slot read below. A stored dataset outlives every release; one saved
#' before the engine wrote this slot carries none, and one an older engine
#' wrote keys it another way, and its tables must still render.
#' @param dataset The dataset the table reads.
#' @return The frame of entries, or NULL where the dataset carries none.
contributors_entry <- function(dataset) {
  contrib <- dataset$table_contributors
  if (is.null(contrib) || is.data.frame(contrib)) {
    return(contrib)
  }
  if ("ref" %in% names(contrib)) contrib[["ref"]] else NULL
}

#' The contributors' statement for a table, read from the whole dataset
#'
#' The table files' one call. It reads the statement only where the dataset
#' carries the contributors at all, and words the entry through
#' `contributors_statement()`. A per-class dataset stores a withheld number of
#' patients as a blank cell, so this note reads the patients through with none
#' marked withheld: the blank patient count itself reaches the departments-only
#' clause, and no separate withheld signal is passed. A rule of NULL, or a
#' table that answers no entering count, gives the statement without its
#' Quartiles sentence.
#' @param dataset The dataset the table reads: the reference dataset of a
#'   Reference Report, the benchmark dataset of a Partner Report.
#' @param table The slot of the table the statement stands beneath.
#' @param sR The string resources.
#' @param rule "days", "count", or NULL where the table prints no quartiles.
#' @param units The denominator's name in words, with `rule`.
#' @param abr,row The category and row of a per-row entry.
#' @param row_labels The rows' labels as the table prints them, where its
#'   rows can differ in their entering departments.
#' @param measures The per-measure inclusions of a table pooling measures, as
#'   `contributors_statement()` takes them.
#' @param scope How the Quartiles half opens, with `rule` and `units`, as
#'   `contributors_inclusion()` takes it.
#' @param row_groups The headings the rows stand under, with `row_labels`, as
#'   `contributors_inclusion()` takes them.
#' @param column The heading of the column of pooled figures, as
#'   `contributors_statement()` takes it.
#' @return The statement, or `character(0)` where the dataset has no entry.
contributors_note <- function(dataset, table, sR, rule = NULL,
                              units = NULL, abr = NULL, row = NULL,
                              row_labels = NULL, measures = NULL,
                              scope = "plain", row_groups = NULL,
                              column = sR$table_headers$pooled) {
  contrib <- contributors_entry(dataset)
  if (is.null(contrib)) {
    return(character(0))
  }
  inclusion <- if (is.null(rule) || !is.null(measures)) {
    NULL
  } else {
    contributors_inclusion(dataset, table, rule, units, row_labels, scope,
                           row_groups)
  }
  contributors_statement(
    contrib, table, FALSE,
    sR, abr = abr, row = row, inclusion = inclusion, measures = measures,
    column = column)
}

#' Whether a standing opening count can fill a printed figure
#'
#' One rule governs every count the openings print: a count the dataset does
#' not carry is absent and leaves its clause out; a count it does carry must
#' be one non-missing number wherever its clause prints, or the opening would
#' name a figure that has no value. A standing count that is not one number
#' never stops the render: the opening it backs leaves its figures out and
#' says so, as [opening_omitted()] words it. Every guard that decides whether
#' an opening gives its own figures reads the raw counts alone, the printed
#' figures being formatted from them. The setups compute the opening verdicts
#' on every render and let them reach the printed text only where the
#' section shows its opening; the per-infection-type verdict is computed
#' only where that opening shows.
#' @param count A raw count as the render carries it, or a formatted figure
#'   as the dataset resources hold it.
#' @return TRUE where the value is one and not missing.
opening_count_printable <- function(count) {
  length(count) == 1L && !is.na(count)
}

#' The mean surveillance time per admission as an opening list prints it
#'
#' A printable mean is worded through the catalogue's own value template.
#' Where the admissions count prints exactly zero, the mean is no number:
#' a mean over no admissions is neither zero nor a dash, and the standing
#' not-available wording takes its place. A count behind the mean that
#' cannot be read prints as it stands, like every other count in the list.
#' @param admissions The admissions count as the list prints it
#' @param mean_days The mean surveillance time as the dataset resources
#'   hold it: a printable value, or NA
#' @param sR String resources
#' @return The entry's value, worded, not-available, or as it stands
opening_mean_surveillance_time <- function(admissions, mean_days, sR) {
  if (opening_count_printable(mean_days))
    interpolate_translation(sR$headerList$meanSurveillanceTimeValue,
                            days = mean_days)
  else if (identical(admissions, "0") && identical(mean_days, NA_character_))
    sR$not_available
  else
    mean_days
}

#' Whether a raw count can carry a figure that is divided
#'
#' The ratios and shares of a report divide the raw counts behind them or
#' compare a denominator to zero, so a count that is not one number there
#' stops the render instead of standing its figures out: the division of a
#' date, a text count, or a list is undefined, and a factor in a comparison
#' gives NA and trips the guard's test. This guard adds a numeric test to
#' [opening_count_printable()] for the counts a guard feeds to a division or
#' to `> 0`, so a standing count that is not a number leaves its figure out
#' as a missing count does. The guards that read a formatted figure and
#' compare it as a string, the introduction lists, keep reading
#' [opening_count_printable()], which admits that figure.
#' @param count A raw count as the render carries it, entering arithmetic.
#' @return TRUE where the value is one non-missing number.
arithmetic_count_printable <- function(count) {
  opening_count_printable(count) && is.numeric(count)
}

#' The note an opening prints in place of figures it leaves out
#'
#' A report never stops on a situation its data can produce. Where the counts
#' behind an opening cannot all be printed, the opening leaves its figures
#' out and this note says so, naming the counts its own sentence withholds;
#' where a Validation Report can name the flagged records behind the
#' disagreement, the hint rides along and points at it, since that report
#' names the records and how to correct them, so that building one and
#' correcting what it raises resolves the disagreement.
#' @param sR String resources; `opening_counts_omitted` and
#'   `infection_type_figures_omitted` give the infectious-agent section's
#'   note, `severe_infection_counts_omitted` and its capital companion the
#'   severe opening's, and `opening_counts_validation_hint` the hint.
#' @param findings TRUE where the reader can have the flagged records listed
#'   by a Validation Report over the dataset, as
#'   [validation_summary_has_findings()] reads it. The comparison with the
#'   reference dataset passes FALSE: a partner can build a Validation Report
#'   over their own departments only, so the reference dataset's findings
#'   name no record its reader could correct.
#' @param form `"clause"` where the severe clause of the nosocomial opening
#'   stands and the opening's lead sentence closes the note,
#'   `"sentence"` where the reference comparison of the Partner Report holds
#'   the whole sentence and the code closes it, `"opening"` where the content
#'   file's lead-in stands before the infectious-agent slot and the code
#'   closes the note, and `"types"` where the note replaces the
#'   infectious-agent section's per-infection-type clause block, which the
#'   resources word as its own sentence.
#' @return One character string.
opening_omitted <- function(sR, findings, form) {
  form <- rlang::arg_match(form, c("clause", "opening", "sentence", "types"))
  note <- switch(form,
                 clause = sR$severe_infection_counts_omitted,
                 opening = sR$opening_counts_omitted,
                 sentence = sR$severe_infection_counts_omitted_sentence,
                 types = sR$infection_type_figures_omitted)
  closed <- !identical(form, "clause")
  if (!findings) {
    if (closed) paste0(note, ".") else note
  } else if (closed) {
    paste0(note, ". ", sR$opening_counts_validation_hint, ".")
  } else {
    paste0(note, ". ", sR$opening_counts_validation_hint)
  }
}

#' Whether a dataset's validation summary records any finding
#'
#' The hint on an omitted opening's figures rides only where a Validation
#' Report could say something: neoipcr's validation pass counts its findings
#' in the dataset's `validationSummary`, one row per rule that flagged a
#' record; a warned record stays in the dataset and a removed record leaves
#' it, and either kind can stand behind counts that disagree. A dataset
#' rendered without a validation pass carries a 0-row summary and one
#' serialized before the slot existed carries none, and nothing then names
#' any record: bare note.
#' NEOIPC-PERMANENT(dataset-format): never drop the reading of a dataset
#' without the slot: a stored dataset outlives every release, and its
#' openings still render, only without the hint.
#' @param summary The dataset's `validationSummary`, or NULL where the slot
#'   carries nothing.
#' @return TRUE where any row counts a removed or a warned record.
validation_summary_has_findings <- function(summary) {
  if (!is.data.frame(summary) || nrow(summary) == 0L) return(FALSE)
  flagged <- intersect(c("n_removed", "n_warned"), names(summary))
  sum(vapply(flagged, \(col) sum(summary[[col]], na.rm = TRUE), numeric(1))) > 0
}

#' Join a number and the percent sign as the language spells them
#'
#' Whether the percent sign stands closed on the number ("42.1%") or after a
#' space ("42.1 %") is the language's to decide, not the code's: the percent
#' resource holds the whole form and the number enters through its `value`
#' placeholder, so a translation moves the sign without a code change.
#' @param number_text The number, formatted at the locale's marks already.
#' @param sR The string resources, which carry the percent resource.
#' @return The number with the percent sign where the language puts it.
format_percent_value <- function(number_text, sR) {
  # The interpolator hands back its glue object, as the catalogue strings'
  # clause assembly needs; the formatted figure goes into table fields and
  # text pieces that compared plain strings before, so it leaves as one.
  as.character(interpolate_translation(sR$percent_value, value = number_text))
}

#' Whether every standing per-type count can fill a printed figure
#'
#' The clause block a type's figures stand in prints whole or not at all, so
#' the setups ask this once before formatting: a type the counts are absent
#' for takes no figure and no check, and the same holds of its tested and
#' agent counts once its infection count stands at none — a type whose
#' infections are none keeps its clause out whatever else its counts hold. A
#' standing count that is not one number keeps the whole clause block from
#' printing, and the setups then replace it with [opening_omitted()].
#' @param with_agent Named list of the infections with an infectious agent
#'   recorded, by type key.
#' @param tested Named list of the tested infections of the same keys.
#' @param totals Named list of the infection counts of the same keys.
#' @return TRUE where no standing count of the keys all three lists name is
#'   missing its single number.
agent_type_fields_printable <- function(with_agent, tested, totals) {
  absent <- \(v) is.null(v) || length(v) == 0L
  types <- Reduce(intersect, list(names(with_agent), names(tested),
                                  names(totals)))
  types <- types[vapply(types, \(t) !(absent(with_agent[[t]]) ||
                                      absent(tested[[t]]) ||
                                      absent(totals[[t]])), logical(1))]
  # The total decides before the zero-drop: a type stands out as having no
  # infection only once its own infection count is one number, and only then
  # do its tested and agent counts enter the clause. The total of every
  # candidate type and the tested and agent counts of each type that survives
  # the zero-drop are read with the arithmetic guard, since the total enters
  # the `> 0` test and the other two enter the shares format_agent_type_fields
  # divides.
  for (type in types) {
    if (!arithmetic_count_printable(totals[[type]])) return(FALSE)
  }
  types <- types[vapply(types, \(t) totals[[t]] > 0, logical(1))]
  for (type in types) {
    if (!arithmetic_count_printable(tested[[type]]) ||
        !arithmetic_count_printable(with_agent[[type]])) return(FALSE)
  }
  TRUE
}

#' Format the per-infection-type infectious-agent figures the texts give
#'
#' The infectious-agent sections of both reports give, per infection type, the
#' infections with an infectious agent recorded and the share of the tested
#' infections they are, and for the types whose form records testing also how
#' many of the type's infections were tested and the share they are. A pooled
#' share over all types would follow each department's mix of infection types
#' rather than what the departments test. A type a count is absent for, or one
#' whose infections stand at none, is absent from the result, and the text then
#' omits its clause. The setups call this only once
#' [agent_type_fields_printable()] has cleared the counts, so no standing
#' count of a printed type lacks its single number here. A tested count of 0
#' leaves the share among the tested without a denominator, and the clause
#' assembler takes the form that names no figure for the agent.
#'
#' @param with_agent Named list of the infections with an infectious agent
#'   recorded, by type key (`bsi`, `hap`, `ssi`).
#' @param tested Named list of the tested infections of the same keys.
#' @param totals Named list of the infection counts of the same keys.
#' @param sR String resources; the percent is formatted with one decimal at the
#'   resources' `decimal_mark` and spelled by their percent resource.
#' @return Named list per type, of the formatted `count`, `tested`, `total`,
#'   `tested_share` and `share`, and the raw `total_n` and `tested_n` the
#'   clause selection reads.
format_agent_type_fields <- function(with_agent, tested, totals, sR) {
  types <- intersect(names(with_agent), names(tested))
  types <- intersect(types, names(totals))
  absent <- \(v) is.null(v) || length(v) == 0L
  types <- types[vapply(types, \(t) !(absent(with_agent[[t]]) ||
                                      absent(tested[[t]]) ||
                                      absent(totals[[t]])), logical(1))]
  types <- types[vapply(types, \(t) totals[[t]] > 0, logical(1))]
  fmt_pct <- function(x) {
    mark <- if (!is.null(sR$decimal_mark)) sR$decimal_mark else "."
    format_percent_value(sub(".", mark, sprintf("%.1f", x), fixed = TRUE), sR)
  }
  not_available <- if (!is.null(sR$not_available)) sR$not_available else "n/a"
  lapply(types, function(type) {
    count <- with_agent[[type]]
    n_tested <- tested[[type]]
    total <- totals[[type]]
    list(
      count = format_integer(count),
      tested = format_integer(n_tested),
      total = format_integer(total),
      tested_share = fmt_pct(if (total > 0) n_tested / total * 100 else 0),
      share = if (n_tested > 0) fmt_pct(count / n_tested * 100) else not_available,
      # The raw counts the clause selection reads: the formatted figures carry
      # digit-group separators and cannot be compared.
      total_n = total,
      tested_n = n_tested
    )
  }) |> stats::setNames(types)
}

#' Assemble the infectious-agent sentences from the formatted type fields
#'
#' The sentences of the section's opening: the BSI sentence stands alone,
#' and the pneumonia and SSI clauses join into one sentence over a
#' semicolon. A type absent from the fields leaves its clause out, and no
#' sentence stands where none of its types is present; the tail then
#' stands alone, so the paragraph still refers to the table. Each clause
#' takes the form that agrees with its counts: one infection of the type,
#' one tested infection, and none tested at all, where the sentence names
#' no figure for the agent.
#' @param fields The result of [format_agent_type_fields()].
#' @param sR String resources; the `agent-type-clauses` block gives them.
#' @param tail Text closed by the final full stop, the sentence's table
#'   reference where the report prints one.
#' @return One character string; where no type is present, the tail alone
#'   closed, or empty where no tail was given.
agent_type_clauses <- function(fields, sR, tail = "") {
  clauses <- character(0)
  if (!is.null(fields$bsi)) {
    clauses <- c(clauses, if (fields$bsi$total_n == 1) {
      interpolate_translation(
        sR$`agent-type-clauses`$bsi_total_one, total = fields$bsi$total,
        count = fields$bsi$count, share = fields$bsi$share)
    } else {
      interpolate_translation(
        sR$`agent-type-clauses`$bsi, total = fields$bsi$total,
        count = fields$bsi$count, share = fields$bsi$share)
    })
  }
  mid <- character(0)
  if (!is.null(fields$hap)) {
    # Each clause is interpolated by name so the placeholders and the values
    # stay visible beside each other.
    mid <- c(mid, if (fields$hap$tested_n == 0) {
      if (fields$hap$total_n == 1) {
        interpolate_translation(
          sR$`agent-type-clauses`$hap_total_one_not_tested,
          total = fields$hap$total, tested = fields$hap$tested,
          tested_share = fields$hap$tested_share)
      } else {
        interpolate_translation(
          sR$`agent-type-clauses`$hap_not_tested,
          total = fields$hap$total, tested = fields$hap$tested,
          tested_share = fields$hap$tested_share)
      }
    } else if (fields$hap$total_n == 1 && fields$hap$tested_n == 1) {
      interpolate_translation(
        sR$`agent-type-clauses`$hap_total_one_tested_one,
        total = fields$hap$total, tested = fields$hap$tested,
        tested_share = fields$hap$tested_share,
        count = fields$hap$count, share = fields$hap$share)
    } else if (fields$hap$tested_n == 1) {
      interpolate_translation(
        sR$`agent-type-clauses`$hap_tested_one,
        total = fields$hap$total, tested = fields$hap$tested,
        tested_share = fields$hap$tested_share,
        count = fields$hap$count, share = fields$hap$share)
    } else {
      interpolate_translation(
        sR$`agent-type-clauses`$hap,
        total = fields$hap$total, tested = fields$hap$tested,
        tested_share = fields$hap$tested_share,
        count = fields$hap$count, share = fields$hap$share)
    })
  }
  if (!is.null(fields$ssi)) {
    # The SSI clause begins mid-sentence behind the pneumonia clause and opens
    # a sentence of its own alone, so it carries both families of forms.
    mid <- c(mid, if (fields$ssi$tested_n == 0) {
      if (length(mid) > 0L) {
        if (fields$ssi$total_n == 1) {
          interpolate_translation(
            sR$`agent-type-clauses`$ssi_total_one_not_tested,
            total = fields$ssi$total, tested = fields$ssi$tested,
            tested_share = fields$ssi$tested_share)
        } else {
          interpolate_translation(
            sR$`agent-type-clauses`$ssi_not_tested,
            total = fields$ssi$total, tested = fields$ssi$tested,
            tested_share = fields$ssi$tested_share)
        }
      } else if (fields$ssi$total_n == 1) {
        interpolate_translation(
          sR$`agent-type-clauses`$ssi_alone_total_one_not_tested,
          total = fields$ssi$total, tested = fields$ssi$tested,
          tested_share = fields$ssi$tested_share)
      } else {
        interpolate_translation(
          sR$`agent-type-clauses`$ssi_alone_not_tested,
          total = fields$ssi$total, tested = fields$ssi$tested,
          tested_share = fields$ssi$tested_share)
      }
    } else if (length(mid) > 0L) {
      if (fields$ssi$total_n == 1 && fields$ssi$tested_n == 1) {
        interpolate_translation(
          sR$`agent-type-clauses`$ssi_total_one_tested_one,
          total = fields$ssi$total, tested = fields$ssi$tested,
          tested_share = fields$ssi$tested_share,
          count = fields$ssi$count, share = fields$ssi$share)
      } else if (fields$ssi$tested_n == 1) {
        interpolate_translation(
          sR$`agent-type-clauses`$ssi_tested_one,
          total = fields$ssi$total, tested = fields$ssi$tested,
          tested_share = fields$ssi$tested_share,
          count = fields$ssi$count, share = fields$ssi$share)
      } else {
        interpolate_translation(
          sR$`agent-type-clauses`$ssi,
          total = fields$ssi$total, tested = fields$ssi$tested,
          tested_share = fields$ssi$tested_share,
          count = fields$ssi$count, share = fields$ssi$share)
      }
    } else if (fields$ssi$total_n == 1 && fields$ssi$tested_n == 1) {
      interpolate_translation(
        sR$`agent-type-clauses`$ssi_alone_total_one_tested_one,
        total = fields$ssi$total, tested = fields$ssi$tested,
        tested_share = fields$ssi$tested_share,
        count = fields$ssi$count, share = fields$ssi$share)
    } else if (fields$ssi$tested_n == 1) {
      interpolate_translation(
        sR$`agent-type-clauses`$ssi_alone_tested_one,
        total = fields$ssi$total, tested = fields$ssi$tested,
        tested_share = fields$ssi$tested_share,
        count = fields$ssi$count, share = fields$ssi$share)
    } else {
      interpolate_translation(
        sR$`agent-type-clauses`$ssi_alone,
        total = fields$ssi$total, tested = fields$ssi$tested,
        tested_share = fields$ssi$tested_share,
        count = fields$ssi$count, share = fields$ssi$share)
    })
  }
  if (length(mid) > 0L) clauses <- c(clauses, paste(mid, collapse = "; "))
  if (length(clauses) == 0L) {
    if (nzchar(tail)) paste0(trimws(tail), ".") else ""
  } else {
    paste0(paste(clauses, collapse = ". "), tail, ".")
  }
}

#' Whether a raw dataset count is the single number one
#'
#' The openings agree with the counts they print, and only the single number
#' one takes the singular form. A stored dataset can carry no count, one
#' missing value, or several values; none of those is one, and a missing value
#' compared to 1 is NA, which aborts a render at the if.
#' @param x The raw count, as the dataset stored it.
#' @return TRUE only when x is one value, not missing, and equal to 1.
is_count_one <- function(x) length(x) == 1L && !is.na(x) && x == 1

#' Pick the severe-infections text of a nosocomial section's opening
#'
#' The same selection in both reports' setups, so the shape lives once: the
#' text agrees with the count it gives, English taking the plural at zero and
#' at two or more. The setups reach it only once the opening's counts are all
#' printable, as [opening_count_printable()] reads them; where a standing
#' count is not one number, the setups leave its figures out with
#' [opening_omitted()] instead.
#' @param count The raw severe-infection count, as the dataset stored it.
#' @param count_text The formatted count, as the dataset resources give it.
#' @param sR String resources; `nosocomial_severe_infections_clause` gives them.
#' @return One character string.
severe_infections_clause <- function(count, count_text, sR) {
  if (is_count_one(count)) {
    interpolate_translation(sR$nosocomial_severe_infections_clause_one,
                            count = count_text)
  } else {
    interpolate_translation(sR$nosocomial_severe_infections_clause,
                            count = count_text)
  }
}

#' Read the neoipcr version a stored dataset carries
#'
#' The stamp a dataset's metadata stores names the release that calculated
#' it, and it came in with 0.0.0.9009: a missing, `NA`, or unparseable stamp
#' proves nothing newer and reads as NULL. Both readers of a stored stamp,
#' [dataset_agents_invariant_holds()] and [fill_known_rule_zero_counts()],
#' share this one.
#' @param metadata The dataset's metadata, as the dataset stored it.
#' @return The stamp's `package_version`, or NULL where none can be read.
dataset_neoipcr_version <- function(metadata) {
  stamp <- if (is.list(metadata)) metadata$neoipcr_version else NULL
  if (length(stamp) != 1L || is.na(stamp)) return(NULL)
  tryCatch(package_version(as.character(stamp)), error = function(e) NULL)
}

#' Read whether the dataset's counts carry the agents invariant
#'
#' neoipcr 0.0.0.9009 and later count an infection as one with an infectious
#' agent only where one of its findings names one, and record it in the
#' agents count under every agent named there, the placeholder and
#' unclassified codes included; every infection with an agent then stands
#' beneath at least one entry of the agents count, and the two totals cannot
#' contradict each other. Older stored datasets counted the infections with
#' an agent by event membership, before the join to the infectious-agent
#' catalogue, while findings the catalogue did not classify dropped out of
#' the agents count: an infection standing on such a finding alone entered
#' the infections count with no agent beneath it, so its agents count can be
#' the smaller of the two. The stamp the dataset stores separates the
#' contracts; a stamp that is missing or does not parse counts as earlier,
#' so no newer contract is imposed on it.
#' NEOIPC-PERMANENT(dataset-format): never drop the older branch of this
#' reading. A stored dataset of 0.0.0.9008 and earlier counts an infection
#' with any finding row as one with an agent, even rows the catalogue does
#' not classify, while its agents come from after that join, so its smaller
#' agents count follows from how it was calculated; a dataset stored before
#' 0.0.0.9009 outlives every release and keeps rendering its own counts.
#' @param metadata The dataset's metadata, as the dataset stored it.
#' @return TRUE where `neoipcr_version` stands 0.0.0.9009 or later, FALSE
#'   for an older, a missing, or an unparseable stamp.
dataset_agents_invariant_holds <- function(metadata) {
  version <- dataset_neoipcr_version(metadata)
  !is.null(version) && version >= package_version("0.0.0.9009")
}

#' Pick the infectious-agent opening's counts so they agree
#'
#' The opening gives the recorded agents and the confirmed infections they
#' stand in. Each count reads in the singular exactly where it is one: one
#' confirmed infection stands singular even with several agents, and one
#' agent stands singular even against several infections. The setups call
#' this only once every raw count behind the opening stands at one
#' printable number, and once the dataset's count contract leaves no
#' contradiction between the agents count and the infections count
#' standing under it; a dataset whose counts fail either test leaves its
#' figures out with [opening_omitted()] — see
#' [dataset_agents_invariant_holds()] for the contract that tells a
#' contradiction from two counts that legitimately differ.
#' @param agents The raw count of infectious agents, as the dataset stored it.
#' @param infections The raw count of infections with an agent, as stored.
#' @param agents_text The formatted agent count.
#' @param infections_text The formatted infection count.
#' @param sR String resources; `infectious_agents_recorded` and its three
#'   singular forms give them.
#' @return One character string, closed with its own full stop.
infectious_agents_opening <- function(agents, infections, agents_text,
                                      infections_text, sR) {
  if (is_count_one(infections)) {
    if (is_count_one(agents)) {
      interpolate_translation(
        sR$infectious_agents_recorded_infections_one_agents_one,
        agent_count = agents_text, infection_count = infections_text)
    } else {
      interpolate_translation(
        sR$infectious_agents_recorded_infections_one,
        agent_count = agents_text, infection_count = infections_text)
    }
  } else if (is_count_one(agents)) {
    interpolate_translation(
      sR$infectious_agents_recorded_agents_one,
      agent_count = agents_text, infection_count = infections_text)
  } else {
    interpolate_translation(
      sR$infectious_agents_recorded,
      agent_count = agents_text, infection_count = infections_text)
  }
}

#' Pick the surgery section's opening sentence so it agrees
#'
#' The sentence gives the departments that operate and the patients operated
#' on among them, and its verb follows the patient count: one patient
#' operated on stands singular. No form follows the departments count: the
#' catalogue holds one entry for one English text, and this sentence is one
#' text whatever the departments count. The setup reaches this only where the
#' section shows its tables and the introduction texts print. Where any
#' figure is missing or NA — an absent slot, a share whose denominator
#' carried none, a ratio standing at NA — the helper answers the empty
#' string: the report is public and a sentence with holes in it is
#' unreadable, so the section opens with its table or the table's note
#' instead.
#' @param patients The raw count of operated patients, as the dataset stored it.
#' @param parts A named list of the formatted figures by placeholder name,
#'   as the dataset resources give them.
#' @param sR String resources; `surgical_procedures_recorded` and its
#'   singular form give them.
#' @param table_reference The closing reference to the surgical procedure
#'   rates table, as its `opening_cross_reference` string gives it where the
#'   table prints; the empty string where it does not.
#' @return The filled sentence as a glue object, closed with its own full
#'   stop, or the empty string where a figure is missing or NA.
surgical_section_opening <- function(patients, parts, sR,
                                     table_reference = "") {
  figures_present <- vapply(parts, function(part) {
    length(part) == 1L && !is.na(part) && nzchar(part)
  }, logical(1))
  if (!all(figures_present)) {
    return("")
  }
  form <- if (is_count_one(patients)) {
    sR$surgical_procedures_recorded_patients_one
  } else {
    sR$surgical_procedures_recorded
  }
  interpolate_translation(
    form,
    department_count = parts$department_count,
    department_total = parts$department_total,
    department_share = parts$department_share,
    patient_count = parts$patient_count,
    patient_total = parts$patient_total,
    patient_share = parts$patient_share,
    operations_per_patient = parts$operations_per_patient,
    table_reference = table_reference)
}

#' The groups of surgical procedures as the reports print them
#'
#' The overall row and the row of the groups that a reference gives together
#' take their names from the strings of their table, and the groups theirs from
#' the shared block `procedure_groups`. A code that no string names stays as it
#' stands, so that a group the strings have not caught up with shows rather than
#' vanishing.
#' @param codes the codes in `pro_cat`
#' @param sR String resources
#' @return the names in the order of the codes, named by them
localize_procedure_groups <- function(codes, sR) {
  labels <- c(
    overall = sR$`tbl-surgical-procedure-rates`$overall,
    joined = sR$`tbl-surgical-procedure-rates`$joined_groups,
    unlist(sR$procedure_groups, use.names = TRUE))
  vapply(as.character(codes), function(code)
    if (code %in% names(labels)) labels[[code]] else code, character(1))
}

#' The groups of surgical procedures that a reference gives together
#'
#' A group in which only 1 or 2 departments operate has no row of its own in a
#' reference: it stands with others in the row `joined`, whose column
#' `joined_groups` names them.
#' NEOIPC-PERMANENT(dataset-format): a dataset of neoipcr 0.0.0.9008 has a row
#' for every group and neither that row nor that column, and it outlives every
#' release.
#' @param rows the table of surgical procedures
#' @param suffix what a join gave the columns of the reference
#' @return the codes of the groups, none where the table joins none
joined_procedure_groups <- function(rows, suffix = "") {
  groups <- rows[[paste0("joined_groups", suffix)]]
  as.character(unlist(strsplit(
    as.character(groups[!is.na(groups)]), ",", fixed = TRUE)))
}

#' The note that names the groups in the row `joined`
#'
#' @param gt_tbl the built table, whose rows stand in the order of `rows`
#' @param rows the table of surgical procedures
#' @param sR String resources
#' @param suffix what a join gave the columns of the reference
#' @param closing a sentence that ends the note, or NULL
#' @return the built table, with the note at the row's label where it has the row
joined_groups_note <- function(gt_tbl, rows, sR, suffix = "", closing = NULL) {
  groups <- joined_procedure_groups(rows, suffix)
  if (length(groups) == 0L) {
    return(gt_tbl)
  }
  gt_tbl |>
    gt::tab_footnote(
      footnote = paste(c(interpolate_translation(
        sR$`tbl-surgical-procedure-rates`$joined_groups_note,
        row = sR$`tbl-surgical-procedure-rates`$joined_groups,
        groups = paste(localize_procedure_groups(groups, sR),
                       collapse = sR$contributors$separatorClauses)),
        closing), collapse = " "),
      locations = gt::cells_stub(rows = rows$pro_cat %in% "joined"),
      placement = "right")
}

#' Escape text for insertion into LaTeX as literal text
#'
#' Each of the ten characters LaTeX reserves becomes what typesets it, so a
#' translated sentence placed in raw LaTeX renders as written whatever it
#' contains, where an `&` would end the table cell it sits in and a `%` drop
#' the rest of the line. Every other character, non-ASCII included, is left
#' alone: LuaLaTeX reads it as itself.
#' @param x character vector
#' @return the vector with every reserved character escaped
escape_latex <- function(x) {
  reserved <- c(
    "\\" = "\\textbackslash{}", "{" = "\\{", "}" = "\\}", "#" = "\\#",
    "$" = "\\$", "%" = "\\%", "&" = "\\&", "_" = "\\_",
    "~" = "\\textasciitilde{}", "^" = "\\textasciicircum{}")
  vapply(strsplit(x, "", fixed = TRUE), function(chars) {
    hit <- chars %in% names(reserved)
    chars[hit] <- reserved[chars[hit]]
    paste(chars, collapse = "")
  }, character(1), USE.NAMES = FALSE)
}

#' Escape a translated string for insertion into Pandoc Markdown
#'
#' For a string from the string resources that the code places into Markdown
#' it builds: a sentence standing as a paragraph of its own, or a label inside
#' a sentence, a heading or the text of a link. Unlike [escape_markdown()],
#' which keeps a value exactly as typed, this leaves the four characters
#' Pandoc's smart typography reads unescaped — `'`, `"`, `-`, and `.` — so a
#' translation's apostrophes, quotation marks, dashes, and ellipses are set as
#' in the rest of the report. Every other ASCII punctuation character is
#' backslash-escaped, so none can open emphasis, a link, math, raw TeX or
#' HTML, or a citation. The first characters of a paragraph, or of a list item
#' a translated sentence begins with the string, can open a list as well, so a
#' leading `-`, and the full stop after a leading number or word, as in "1."
#' or "z. B.", are escaped too. Runs of whitespace, line breaks included,
#' become one space first, and the ends are trimmed, since a line break or an
#' indent could end the block or make it a code block. Not for a link's
#' title: Pandoc never sets a title's quotation marks, and a `"` left
#' unescaped can end it.
#' @param x character vector
#' @return the vector escaped as described
escape_markdown_translation <- function(x) {
  x <- gsub("[[:space:]]+", " ", trimws(x), perl = TRUE)
  x <- gsub("([!#$%&()*+,/:;<=>?@\\[\\\\\\]^_`{|}~])", "\\\\\\1", x, perl = TRUE)
  x <- sub("^-", "\\\\-", x, perl = TRUE)
  sub("^([[:alnum:]]+)\\.", "\\1\\\\.", x, perl = TRUE)
}

#' A text that prints sign by sign as it stands
#'
#' Unlike a translation's, its quotation marks, apostrophes, hyphens, and full
#' stops are escaped as well, since the typography of a person's name is the
#' person's own.
#' @param x character vector
#' @param latex Whether the document becomes a PDF by way of LaTeX, where the
#'   ligatures of the text font set some signs in another way than they stand
#' @return the vector as Markdown, with every ASCII punctuation character escaped
escape_markdown_literal <- function(x, latex = knitr::is_latex_output()) {
  x <- gsub("([!-/:-@\\[-`{-~])", "\\\\\\1", x, perl = TRUE)
  if (!latex) return(x)
  # Pandoc hands these to LaTeX as they are, and the font makes curly marks of the
  # first two and one quotation mark of two of the others. Hyphens and apostrophes
  # Pandoc keeps from it itself.
  x <- gsub("\\`", "`\\textasciigrave{}`{=latex}", x, fixed = TRUE)
  x <- gsub("\\\"", "`\\textquotedbl{}`{=latex}", x, fixed = TRUE)
  gsub("([,<>])(?=\\\\\\1)", "\\1`\\\\/`{=latex}", x, perl = TRUE)
}

# A sentence in a table's place, shaped as a one-cell longtable in the PDF so
# the chunk's caption still has a table to sit on. The cell is a paragraph
# column as wide as the text block less the column padding, so a sentence
# longer than a line, as a translation often is, wraps instead of running into
# the margin the way an `l` column sets it; centring it keeps a short sentence
# where the natural-width column put it. The longtable is raw LaTeX, so the
# sentence is escaped for it. Every other format gets the sentence as a plain
# paragraph, Word included, escaped for Markdown: Pandoc's docx writer drops a
# raw LaTeX block, and the sentence with it.
no_data_table <- function(message = sR$no_data) {
  cat(
    '::: {.content-visible unless-format="pdf"}',
    escape_markdown_translation(message),
    ":::",
    "",
    '::: {.content-visible when-format="pdf"}',
    "\\begin{longtable}{p{\\dimexpr\\linewidth-2\\tabcolsep\\relax}}",
    paste0("\\centering ", escape_latex(message)),
    "\\end{longtable}",
    ":::",
    sep = "\n"
  )
}

# Expand a confidence-interval parameter into a report's components; both
# report setups call this. `accepted` names the report's own components
# ("pooled" and "quartiles" in the Reference Report, where "rate" arrives as
# an alias because its only rate column IS the pooled rate; "rate", "pooled"
# and "quartiles" in the Partner Report, where "rate" is the department's own
# rate). The value is trimmed before anything is compared with it: "all" is
# every accepted component and "none" is none, and both stand alone — either
# name beside another part of the value asks for the whole setting and a
# piece of it at once, and is refused. Anything else splits at commas, and
# each part must name a component or an alias, so an empty part, from a
# doubled, leading, or trailing comma, is refused. An alias name wins over an
# accepted component it equals. The setting is one string: `NULL`, `NA`, and
# multi-element values are no reader's setting but a caller's mistake, and
# are refused outright.
# A part the report does not know stops the render here with a message
# naming the part and the accepted values: dropped in silence it renders
# fewer intervals than the reader asked for. Returns the components without
# duplicates: an alias beside its own component names that component once.
resolve_ci_components <- function(config, accepted, aliases = NULL) {
  quoted <- function(x) paste0('"', x, '"')
  known <- c(accepted, names(aliases))
  accepted_text <- paste(quoted(known), collapse = ", ")
  if (!is.character(config) || length(config) != 1L || anyNA(config)) {
    rlang::abort(paste0(
      'Confidence-interval setting must be a single comma-separated string, got a ',
      class(config)[[1]], ' of length ', length(config), '. ',
      'Accepted values are "all", "none", and the components ', accepted_text,
      ', combined with commas.'
    ))
  }
  # The trim happens once, here, so every comparison below — the convenience
  # names included — sees the trimmed value. strsplit of the empty string
  # yields no part at all, so the empty value, spaces included, is refused
  # here, before the split.
  trimmed <- trimws(config)
  if (identical(trimmed, "")) {
    rlang::abort(paste0(
      'Confidence-interval value ', quoted(config), ' names no component. ',
      'Accepted values are "all", "none", and the components ', accepted_text,
      ', combined with commas.'
    ))
  }
  if (identical(trimmed, "all")) return(accepted)
  if (identical(trimmed, "none")) return(character(0))
  # strsplit drops a trailing empty field without leaving a part to check, so
  # the trailing comma is refused here, before the split.
  if (grepl(",$", trimmed)) {
    rlang::abort(paste0(
      'Confidence-interval value ', quoted(config), ' contains an empty part. ',
      'Accepted values are "all", "none", and the components ', accepted_text,
      ', combined with commas.'
    ))
  }
  parts <- trimws(unlist(strsplit(trimmed, ",")))
  # A leading or doubled comma leaves an empty part for strsplit to keep.
  if (any(parts == "")) {
    rlang::abort(paste0(
      'Confidence-interval value ', quoted(config), ' contains an empty part. ',
      'Accepted values are "all", "none", and the components ', accepted_text,
      ', combined with commas.'
    ))
  }
  standalone_hits <- parts[parts %in% c("all", "none")]
  if (length(standalone_hits) > 0L) {
    rlang::abort(paste0(
      'Confidence-interval value ', quoted(config), ' uses ',
      quoted(standalone_hits[[1]]),
      ' beside other parts; "all" and "none" stand alone. ',
      'Accepted values are "all", "none", and the components ', accepted_text,
      ', combined with commas.'
    ))
  }
  unknown <- parts[!parts %in% known]
  if (length(unknown) > 0L) {
    rlang::abort(paste0(
      'Unknown confidence-interval part ', quoted(unknown[[1]]),
      ' in value ', quoted(config), '. ',
      'Accepted values are "all", "none", and the components ', accepted_text,
      ', combined with commas.'
    ))
  }
  mapped <- parts
  aliased <- parts %in% names(aliases)
  mapped[aliased] <- unname(aliases[parts[aliased]])
  unique(mapped)
}
