# The generator of docs/validation-rules.md, the public page of the validation
# rules. It reads what the Validation Report reads — the rule names and the
# reports' sentence of what the rules do from reports/common.yaml, each rule's
# own sentence from reports/Validation-Report/content/_sR.yaml, which
# explanation belongs to which rule from the mapping of
# reports/Validation-Report/_mapping.qmd, and the explanations and the
# correction steps from the English section files beside it — and writes the
# page as GitHub Markdown, in English. Run it from the repository root with
# ./scripts/Build-ValidationRulesPage.ps1. The report tests hold the committed
# page to these sources byte for byte, so a change to any of them reaches the
# page only through this file.
#
# Quarto is not involved. The page needs none of the report's rendering, and
# generating it directly keeps every copied sentence byte-identical to its
# source and lets the test re-derive the page without a Quarto install. The
# section files are Quarto Markdown, and no parser for their flavour of
# Markdown is at hand here, so the shape their texts must keep — one heading
# line of the form `### <title> {#sec-<kind>-<id>}`, inline R of the form
# `r <expression>`, and no fenced construct beyond the ones this file
# replaces — is checked here by pattern and held by the report tests.

validation_rules_page_handlers <- function(root) {
  # The handlers every other reader of these files uses: a bare yes, no, on,
  # off, y or n is a label in a string resource, not a logical. The functions
  # are taken from reports/common/helpers.R itself rather than restated here,
  # so the page and the render read the files the same way. helpers.R logs
  # only from inside its functions; sourcing it needs the quiet stub of the
  # name the test helper carries.
  env <- new.env()
  assign("logDebug", function(...) invisible(NULL), envir = env)
  source(file.path(root, "reports", "common", "helpers.R"), local = env)
  env$string_resource_handlers()
}

validation_rules_page_common <- function(root) {
  yaml::read_yaml(file.path(root, "reports", "common.yaml"),
                  handlers = validation_rules_page_handlers(root))
}

validation_rules_page_rule_names <- function(root = ".") {
  validation_rules_page_common(root)$`tbl-validation-summary`$rule_names
}

validation_rules_page_effect_sentence <- function(root = ".") {
  validation_rules_page_common(root)$validation_effect$infection_alone
}

validation_rules_page_severity_lines <- function(effect, severities) {
  # The line under each rule that says what the rule does, by rule number. The
  # warning line is the paragraph's last sentence, word for word, so a new
  # wording of it reaches the page on its own; the line is refused once it no
  # longer ends in a sentence that says a warning removes nothing, because the
  # line is then no longer derivable this way. The paragraph states only the
  # general case, so the page words the removing rules' lines itself, in two
  # sentences: the flagged infection alone goes for the rules the package
  # keeps in .infection_removal_rules, and the whole patient record with its
  # admissions and forms for every other error. That vector is an internal
  # name of neoipcr; the page reads it because the import reads it to decide
  # what a failing rule removes, so the page and the import cannot differ.
  sentences <- strsplit(effect, "(?<=\\.) ", perl = TRUE)[[1L]]
  warning_sentence <- sentences[[length(sentences)]]
  if (!grepl("only a warning", warning_sentence, fixed = TRUE) ||
      !grepl("\\.$", warning_sentence)) {
    rlang::abort(paste0("The paragraph of what the rules do no longer ends in a ",
                        "warning sentence; the warning line cannot be derived."))
  }
  error_ids <- names(severities)[severities == "error"]
  infection_removal <- tryCatch(
    utils::getFromNamespace(".infection_removal_rules", "neoipcr"),
    error = function(e) NULL)
  if (is.null(infection_removal) || !length(infection_removal) ||
      !all(infection_removal %in% suppressWarnings(as.integer(error_ids)))) {
    rlang::abort(paste0("neoipcr does not give the rules that remove the flagged ",
                        "infection alone as a known subset of its error rules; the ",
                        "page cannot say what a failing rule removes."))
  }
  lines <- rep(warning_sentence, length(severities))
  names(lines) <- names(severities)
  infection_ids <- error_ids[
    suppressWarnings(as.integer(error_ids)) %in% infection_removal]
  patient_ids <- setdiff(error_ids, infection_ids)
  lines[infection_ids] <- "This rule removes the flagged infection alone."
  lines[patient_ids] <- paste0("This rule removes the whole patient record, ",
                               "with its admissions and forms.")
  lines
}

validation_rules_page_summaries <- function(root = ".") {
  yaml::read_yaml(
    file.path(root, "reports", "Validation-Report", "content", "_sR.yaml"),
    handlers = validation_rules_page_handlers(root))$problems
}

validation_rules_page_string_resources <- function(root = ".") {
  # The string resources the inline R of a section file reads, in English,
  # which is what the page carries: the base files of the cascade the report
  # builds its own resources from, in that order. Its get_string_resources
  # cannot be called here because its paths stand relative to the report's own
  # directory; English adds no language override file, so these five layers
  # are all of its stored resources. get_string_resources also derives a
  # sentence-case `_sc` variant of each glossary term after the cascade; the
  # page leaves those out because no English section file reads one, and inline
  # R reaching for a derived variant would then find it absent rather than read
  # a value the page had not built the same way.
  handlers <- validation_rules_page_handlers(root)
  sR <- yaml::read_yaml(file.path(root, "glossary.yaml"), handlers = handlers)
  for (path in c(file.path(root, "reports", "common.yaml"),
                 file.path(root, "reports", "common-basics.yaml"),
                 file.path(root, "reports", "translation-notice.yaml"),
                 file.path(root, "reports", "Validation-Report", "content",
                          "_sR.yaml"))) {
    sR <- modifyList(sR, yaml::read_yaml(path, handlers = handlers))
  }
  sR
}

validation_rules_page_inline_env <- function(root = ".") {
  # The environment the inline R of a section file evaluates in: the report's
  # own helper functions, its string resources, and the address the report's
  # setup binds for the contact line.
  env <- new.env()
  assign("logDebug", function(...) invisible(NULL), envir = env)
  source(file.path(root, "reports", "common", "helpers.R"), local = env)
  env$sR <- validation_rules_page_string_resources(root)
  setup <- readLines(file.path(root, "reports", "Validation-Report",
                              "_setup.qmd"))
  hits <- grep("^support_email_address <- \"(.*)\"$", setup, value = TRUE)
  if (length(hits) != 1L) {
    rlang::abort("The report's setup does not bind support_email_address exactly once.")
  }
  env$support_email_address <- sub("^support_email_address <- \"(.*)\"$",
                                   "\\1", hits[[1L]])
  env
}

validation_rules_page_eval_inline <- function(text, file, inline_env) {
  # Quarto evaluates inline R of the form `r <expression>` at render; the page
  # evaluates it here, against the report's own functions and string
  # resources, and refuses whatever it cannot give back as one text.
  spans <- unique(unlist(regmatches(
    text, gregexpr("`r [^`]*`", text, perl = TRUE))))
  for (span in spans) {
    code <- sub("^`r ", "", sub("`$", "", span))
    value <- tryCatch(
      eval(parse(text = code), envir = inline_env),
      error = function(e) rlang::abort(sprintf(
        "%s: inline R '%s' does not evaluate: %s",
        file, code, conditionMessage(e))))
    if (!(is.character(value) && length(value) == 1L && !is.na(value))) {
      rlang::abort(sprintf("%s: inline R '%s' does not give one text.", file, code))
    }
    # strsplit would drop a trailing empty piece and lose the value at the
    # end of the text; stringi's fixed replacement inserts it literally at
    # every occurrence, which a gsub replacement would not keep safe against
    # backslashes in it.
    text <- stringi::stri_replace_all_fixed(text, span, value)
  }
  if (grepl("`r ", text, fixed = TRUE)) {
    rlang::abort(sprintf("%s: inline R is left on the page unevaluated.", file))
  }
  text
}

validation_rules_page_severities <- function() {
  neoipcr::validation_rule_severities()
}

validation_rules_page_mapping <- function(root = ".") {
  # _mapping.qmd is a single R chunk between two fence lines, which the render
  # sources as the report's own file does. No Quarto parser is at hand here,
  # so the fences are taken at their known positions and the file is refused
  # if anything else looks like a fence.
  path <- file.path(root, "reports", "Validation-Report", "_mapping.qmd")
  lines <- readLines(path)
  if (!grepl("^```\\{r", lines[[1L]]) ||
      !identical(lines[[length(lines)]], "```")) {
    rlang::abort("_mapping.qmd does not read as a single fenced R chunk.")
  }
  body <- lines[-c(1L, length(lines))]
  if (any(grepl("^```", body))) {
    rlang::abort("_mapping.qmd holds more than one chunk; the page reads a single one.")
  }
  env <- new.env()
  eval(parse(text = paste0(body, collapse = "\n")), envir = env)
  env
}

validation_rules_page_section_files <- function(root = ".") {
  en <- file.path(root, "reports", "Validation-Report", "en")
  files <- list.files(en, pattern = "^_(problem_detail|solution)_[0-9]{4}\\.Rmd$")
  file.path(en, sort(files))
}

validation_rules_page_heading_anchors <- function(text) {
  # Every heading line carrying an attribute anchor, at any level: a section's
  # own heading and, in one solution, two sub-headings whose own anchors the
  # text refers to.
  lines <- strsplit(text, "\n", fixed = TRUE)[[1L]]
  found <- grep("^#{2,6} .+ \\{#sec-[a-z0-9-]+\\}$", lines)
  lapply(found, function(i) {
    hit <- regmatches(lines[[i]],
                      regexec("^(#{2,6}) (.+) \\{#(sec-[a-z0-9-]+)\\}$",
                              lines[[i]]))[[1L]]
    list(line = i, level = hit[[2L]], title = hit[[3L]], anchor = hit[[4L]])
  })
}

validation_rules_page_titles <- function(files) {
  titles <- list()
  for (file in files) {
    headings <- validation_rules_page_heading_anchors(readr::read_file(file))
    section <- Filter(function(h)
      identical(h$level, "###") &&
        grepl("^sec-(problem-details|solution)-[0-9]+$", h$anchor), headings)
    if (length(section) != 1L) {
      rlang::abort(sprintf("%s: expected one section heading of that shape, found %d.",
                           file, length(section)))
    }
    for (heading in headings) {
      if (!is.null(titles[[heading$anchor]])) {
        rlang::abort(sprintf("%s: anchor %s stands twice on the page.",
                             file, heading$anchor))
      }
      titles[[heading$anchor]] <- heading$title
    }
  }
  titles
}

validation_rules_page_strip_attribute_block <- function(line, file) {
  # An attribute block standing after an image's closing parenthesis —
  # `{#fig-… fig-alt="…"}` — is dropped with a scanner rather than a pattern:
  # the quoted values carry escaped quotation marks, which a base-R regular
  # expression over them reads badly.
  start <- regexpr("){#", line, fixed = TRUE)
  if (start == -1L) {
    return(line)
  }
  chars <- strsplit(line, "", fixed = TRUE)[[1L]]
  open <- start + 2L
  position <- open + 1L
  depth <- 1L
  in_quote <- FALSE
  while (TRUE) {
    if (position > length(chars)) {
      rlang::abort(sprintf("%s: attribute block opened by line '%s' is not closed.",
                         file, line))
    }
    char <- chars[[position]]
    if (in_quote) {
      if (identical(char, "\\")) {
        position <- position + 2L
        next
      }
      if (identical(char, "\"")) {
        in_quote <- FALSE
      }
    } else if (identical(char, "\"")) {
      in_quote <- TRUE
    } else if (identical(char, "{")) {
      depth <- depth + 1L
    } else if (identical(char, "}")) {
      depth <- depth - 1L
      if (depth == 0L) {
        break
      }
    }
    position <- position + 1L
  }
  # position stands on the closing brace. A block closing the line has no
  # remainder, so the empty tail is taken by the explicit guard rather than by
  # (position + 1L):length(chars), which would count down over two spurious
  # indices once position passes the end.
  after <- if (position >= length(chars)) "" else
    paste0(chars[(position + 1L):length(chars)], collapse = "")
  if (!grepl("^[ \t]*$", after)) {
    rlang::abort(sprintf("%s: text follows an attribute block on line '%s'.",
                 file, line))
  }
  paste0(chars[seq_len(start)], collapse = "")
}

validation_rules_page_fig_captions <- function(files) {
  # The caption every figure reference must print, keyed on the figure's
  # anchor. A reference can reach a figure of another section, so this is
  # read across all files before any of them is prepared.
  captions <- list()
  for (file in files) {
    lines <- strsplit(readr::read_file(file), "\n", fixed = TRUE)[[1L]]
    for (line in lines[grep("^!\\[.+\\]\\([^)]*\\)\\{#fig-", lines)]) {
      hit <- regmatches(line, regexec("^!\\[(.+)\\]\\([^)]*\\)\\{#(fig-[a-z0-9-]+)",
                                      line))[[1L]]
      anchor <- hit[[3L]]
      if (!is.null(captions[[anchor]])) {
        rlang::abort(sprintf("%s: figure %s is defined twice.", file, anchor))
      }
      captions[[anchor]] <- hit[[2L]]
    }
  }
  captions
}

validation_rules_page_prepare_section <- function(text, file, links,
                                                  inline_env) {
  # The page's form of one section file: the text byte-identical to the
  # source except for the Quarto-only shapes replaced here — the page break
  # div, the callout divs, the report-relative picture paths and their
  # attribute blocks, the heading's anchor, the inline R, which the render of
  # the report evaluates, and the cross-references, which GitHub does not
  # resolve and which print with the title of their target.
  newpage_div <- paste0("::: {.content-visible unless-format=\"html\"}\n",
                        "\\newpage\n:::\n")
  text <- gsub(newpage_div, "", text, fixed = TRUE)
  if (grepl("content-visible", text, fixed = TRUE)) {
    rlang::abort(sprintf("%s: a content-visible div this file does not know.", file))
  }
  text <- sub("^[ \t\r\n]+", "", text)

  callout_labels <- c(tip = "Tip", note = "Note", warning = "Warning",
                      caution = "Caution", important = "Important")
  lines <- strsplit(text, "\n", fixed = TRUE)[[1L]]
  prepared <- character(0)
  callout <- NA_character_
  for (line in lines) {
    if (!is.na(callout) && identical(line, ":::")) {
      callout <- NA_character_
      next
    }
    if (identical(line, ":::")) {
      rlang::abort(sprintf("%s: a plain ':::' div ends nowhere this file knows.", file))
    }
    div <- regmatches(line, regexec("^::: \\{\\.callout-([a-z-]+)\\}$",
                                    line))[[1L]]
    if (length(div) == 2L) {
      if (is.na(callout)) {
        kind <- div[[2L]]
        if (is.null(callout_labels[[kind]])) {
          rlang::abort(sprintf("%s: callout kind '%s' is unknown.", file, kind))
        }
        callout <- kind
        prepared <- c(prepared, sprintf("> **%s:**", callout_labels[[kind]]), ">")
      } else {
        rlang::abort(sprintf("%s: a div opens inside a callout.", file))
      }
      next
    }
    if (grepl("^:::", line)) {
      rlang::abort(sprintf("%s: a div this file does not know: '%s'.", file, line))
    }
    prepared <- c(prepared, if (is.na(callout)) line else
      if (nzchar(line)) paste0("> ", line) else ">")
  }
  if (!is.na(callout)) {
    rlang::abort(sprintf("%s: the %s callout is not closed.", file, callout))
  }

  text <- paste0(prepared, collapse = "\n")
  text <- gsub("](img/", "](../reports/Validation-Report/img/", text,
               fixed = TRUE)
  # A figure keeps its anchor as a raw HTML anchor above the picture, so the
  # references to it can lead there on GitHub, which anchors no images; its
  # attribute block, which the report's PDF needs and the page cannot use, is
  # dropped by the scanner.
  lines <- strsplit(text, "\n", fixed = TRUE)[[1L]]
  prepared <- character(0)
  for (line in lines) {
    figure <- regmatches(line,
      regexec("^!\\[.+\\]\\([^)]*\\)\\{#(fig-[a-z0-9-]+)", line))[[1L]]
    stripped <- validation_rules_page_strip_attribute_block(line, file)
    if (length(figure) == 2L) {
      prepared <- c(prepared, sprintf("<a id=\"%s\"></a>", figure[[2L]]))
    }
    prepared <- c(prepared, stripped)
  }

  lines <- prepared
  for (heading in validation_rules_page_heading_anchors(
    paste0(lines, collapse = "\n"))) {
    lines[[heading$line]] <- sprintf("%s <a id=\"%s\"></a>%s",
                                     heading$level, heading$anchor,
                                     heading$title)
  }

  text <- paste0(lines, collapse = "\n")
  references <- unique(unlist(
    regmatches(text, gregexpr("@(sec|fig)-[a-z0-9-]+", text))))
  # Longest first: a reference to `@sec-solution-6-1` would otherwise lose
  # its suffix to an earlier fixed replacement of `@sec-solution-6`.
  references <- references[order(nchar(references), decreasing = TRUE)]
  for (reference in references) {
    anchor <- sub("^@", "", reference)
    target <- links[[anchor]]
    if (is.null(target)) {
      rlang::abort(sprintf("%s: reference %s names no section or figure of the page.",
                           file, reference))
    }
    text <- gsub(reference, sprintf("[%s](#%s)", target, anchor), text,
                 fixed = TRUE)
  }
  text <- validation_rules_page_eval_inline(text, file, inline_env)
  trimws(text, which = "both")
}

validation_rules_page_ids <- function(known, given, list_name) {
  # The page writes one section per rule name, so every rule the names carry
  # needs a row in each other list, and a row the names do not carry would
  # point at a section that is not on the page.
  missing <- setdiff(known, given)
  extra <- setdiff(given, known)
  if (length(missing) || length(extra)) {
    refusal <- sprintf(paste0(
      "The page cannot be written: %s for rules the names do not carry: %s; ",
      "names of rules the %s does not carry: %s."),
      list_name, paste0(extra, collapse = ", "),
      list_name, paste0(missing, collapse = ", "))
    if (identical(list_name, "severity")) {
      # A run against an older installed neoipcr reads a rule list of its own,
      # which is the one thing outside these sources that the page needs.
      refusal <- paste0(refusal, paste0(
        " A severity list read from an installed neoipcr older than these ",
        "sources gives this; the tests' own pin names its version in ",
        "reports/tests/fixtures/neoipcr-commit."))
    }
    rlang::abort(refusal)
  }
}

validation_rules_page_render <- function(root = ".") {
  names_map <- validation_rules_page_rule_names(root)
  effect <- validation_rules_page_effect_sentence(root)
  problems <- validation_rules_page_summaries(root)
  severities <- validation_rules_page_severities()
  unknown_severities <- setdiff(unique(as.character(severities)),
                                c("error", "warning"))
  if (length(unknown_severities)) {
    # The page offers the reader one of two lines per rule; a third value
    # would be handed the line for removing rules without a word about it.
    rlang::abort(sprintf("The page cannot be written: severities it does not know: %s.",
                         paste0(unknown_severities, collapse = ", ")))
  }
  severity_lines <- validation_rules_page_severity_lines(effect, severities)
  mapping <- validation_rules_page_mapping(root)

  rule_ids <- names(names_map)
  known <- sort(as.integer(rule_ids))
  validation_rules_page_ids(known, sort(as.integer(names(severities))),
                            "severity")
  validation_rules_page_ids(known, sort(as.integer(names(problems))),
                            "sentence")
  validation_rules_page_ids(known, sort(unique(mapping$problem_info$id)),
                            "mapping row")
  for (id in rule_ids) {
    # The sentence sits under the rule's name on the page; a missing one
    # would leave the section standing there without a word of its own.
    if (!(is.character(problems[[id]]$summary) &&
          length(problems[[id]]$summary) == 1L)) {
      rlang::abort(sprintf("Rule %s carries no summary sentence for the page.", id))
    }
  }

  files <- validation_rules_page_section_files(root)
  titles <- validation_rules_page_titles(files)
  links <- c(titles, validation_rules_page_fig_captions(files))
  inline_env <- validation_rules_page_inline_env(root)
  detail_files <- vapply(mapping$problem_detail_info$id, function(id)
    files[[grep(sprintf("_problem_detail_%04d\\.Rmd$", id), files)]],
    character(1))
  names(detail_files) <- mapping$problem_detail_info$sortOrder
  detail_files <- detail_files[order(as.integer(names(detail_files)))]
  solution_files <- vapply(mapping$solution_info$id, function(id)
    files[[grep(sprintf("_solution_%04d\\.Rmd$", id), files)]], character(1))
  names(solution_files) <- mapping$solution_info$sortOrder
  solution_files <- solution_files[order(as.integer(names(solution_files)))]

  details_of <- function(id) {
    # A rule whose findings can be different problems has an explanation for
    # each, in the order in which the explanations stand on the page.
    details <- unique(mapping$problem_info$detail[
      mapping$problem_info$id == as.integer(id)])
    details <- details[order(match(details, mapping$problem_detail_info$id[
      order(mapping$problem_detail_info$sortOrder)]))]
    links <- vapply(details, function(detail) {
      title <- titles[[sprintf("sec-problem-details-%d", detail)]]
      if (is.null(title)) {
        # sprintf would drop a null title silently, leaving the rule without
        # its link into the explanations.
        rlang::abort(sprintf("Rule %s names no problem detail of the page.", id))
      }
      sprintf("[%s](#sec-problem-details-%d)", title, detail)
    }, character(1))
    if (length(links) == 1L) {
      return(paste("Explanation:", links))
    }
    c("Explanations, one for each problem that the rule can find:", "",
      paste("-", links))
  }

  page <- c(
    "# The Validation Rules of the NeoIPC Surveillance",
    "",
    paste0("The tables of flagged records in the Partner Report and the ",
           "Reference Report name the rule that flagged a record and link ",
           "its name to its section here."),
    "",
    "## The Rules",
    "",
    paste0("A validation rule checks one property of a surveillance record ",
           "against the protocol. The sentence under each rule here says ",
           "what the rule checks."),
    "",
    effect,
    ""
  )
  for (id in rule_ids) {
    page <- c(page,
      sprintf("### <a id=\"rule-%s\"></a>%s (%s)", id, names_map[[id]], id),
      "", problems[[id]]$summary, "", severity_lines[[id]], "",
      details_of(id), "")
  }
  page <- c(page,
    "## Explanations",
    "",
    paste0("The sections below explain what a flagged record of a rule ",
           "means; each rule above links to its explanation."),
    ""
  )
  for (file in detail_files) {
    page <- c(page, validation_rules_page_prepare_section(
      readr::read_file(file), file, links, inline_env), "")
  }
  page <- c(page,
    "## Correcting a Record",
    "",
    paste0("The explanations name the steps a correction needs; the ",
           "sections below explain each step once."),
    ""
  )
  for (file in solution_files) {
    page <- c(page, validation_rules_page_prepare_section(
      readr::read_file(file), file, links, inline_env), "")
  }
  page <- c(page, paste0(
    "<!-- Generated from the reports' sources by ",
    "scripts/Build-ValidationRulesPage.ps1; do not edit by hand. -->"))
  paste0(paste0(page, collapse = "\n"), "\n")
}

validation_rules_page_write <- function(root = ".") {
  page <- validation_rules_page_render(root)
  path <- file.path(root, "docs", "validation-rules.md")
  # LF and UTF-8 on every platform, pinned here as the repository requires of
  # any code writing a text file.
  con <- file(path, open = "wb")
  on.exit(close(con))
  writeBin(charToRaw(page), con)
  cat(sprintf("Wrote %s (%d bytes).\n", path, nchar(page, type = "bytes")))
}

if (sys.nframe() == 0L) {
  source(file.path(".", "reports", "common", "load-neoipcr.R"), local = TRUE)
  load_neoipcr()
  validation_rules_page_write(".")
}
