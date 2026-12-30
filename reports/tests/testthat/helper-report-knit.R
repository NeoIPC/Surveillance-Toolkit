# Knits the whole Reference Report or Partner Report over one stored dataset,
# as a render does before Pandoc: every chunk of every included file, in order,
# under the report's own parameters. The table tests build one chunk at a time, so what
# happens between the chunks, or in one whose table the report does not show,
# is seen here alone.
#
# It needs no Quarto. The include shortcodes and the parameters of the front
# matter are resolved here, and a table prints a line with its caption, one
# naming its number of rows, one per footnote it carries, and one each that
# names the columns that its code does not know and those that it gives no width,
# since the package gt needs for a formula in HTML is not a requirement of the
# reports' tests. The knit runs in a process of its own: the report's
# setup attaches packages and assigns into the global environment, where gt
# reads the variables of a table's column widths.

# Each table of both reports under the parameter that shows it.
report_tables <- c(
  "tbl-incidence-density-rates" = "includeIncidenceDensityTable",
  "tbl-device-associated-incidence-density-rates" =
    "includeDeviceAssociatedIncidenceDensityTable",
  "tbl-secondary-bsi-rates" = "includeSecondaryBsiRateTable",
  "tbl-agent-per-infection-rate" = "includeAgentPerInfectionRateTable",
  "tbl-infectious-agent-species" = "includeInfectiousAgentSpeciesTable",
  "tbl-abr-infection-rate" = "includeResistantPathogenInfectionRateTable",
  "tbl-organism-resistance-rate" = "includeOrganismResistanceRateTable",
  "tbl-infectious-agent-detection-rate" =
    "includeInfectiousAgentDetectionRateTable",
  "tbl-resistance-test-rate" = "includeAntibioticResistanceTestRateTable",
  "tbl-risk-density-rates" = "includeRiskDensityRateTable",
  "tbl-patients-exposed" = "includeRiskDensityRateTable",
  "tbl-antibiotic-utilization" = "includeAntibioticUtilisationTable",
  "tbl-surgical-procedure-rates" = "includeSurgicalProcedureRateTable",
  "tbl-ssi-rate-per-100-procedures" = "includeSsiRateTable")

# `params` changes the report's defaults; `preset` names one of its
# `presets.json` and is laid under them. `to` is the format of Pandoc that the
# report is knitted for, as "latex" for the PDF. The answer holds the knitted
# `text`, or, where the report stopped, `text` as NULL and the `message` and
# `class` of the error that stopped it. `emit_notes` adds the footnotes of the
# tables to the text, and `emit_rows` the names of their rows. `language` and
# `reports` knit the report's file in a language, from the folder of the reports
# that has it, such as the copy that `localized_reports()` makes.
knit_reference_report <- function(dataset, preset = NULL, params = list(),
                                  to = "html", emit_notes = FALSE,
                                  emit_rows = FALSE, language = "en",
                                  reports = report_path()) {
  data_file <- tempfile(fileext = ".json")
  on.exit(unlink(data_file))
  write_lf(as.character(jsonlite::serializeJSON(dataset)), data_file)
  if (!is.null(preset)) {
    presets <- jsonlite::read_json(
      report_path("Reference-Report", "presets.json"))$presets
    if (is.null(presets[[preset]])) {
      rlang::abort(sprintf("the report has no preset '%s'", preset),
                   class = "report_knit_unknown_preset")
    }
    params <- utils::modifyList(presets[[preset]], params)
  }
  params$referenceDataFile <- normalizePath(data_file, winslash = "/")
  callr::r(knit_report_here, args = list(
    dir = normalizePath(file.path(reports, "Reference-Report"), winslash = "/"),
    file = report_file("Reference-Report", language), changed = params, to = to,
    emit_notes = emit_notes, emit_rows = emit_rows),
    env = c(callr::rcmd_safe_env(), NEOIPCR_DEV_PATH = "", LANGUAGE = "en"))
}

# The file of a report in a language, which the English one has without a tag.
report_file <- function(report, language) {
  paste0(report, if (language != "en") paste0(".", language), ".qmd")
}

# The same for the Partner Report over a department's data joined with its
# reference, as `get_benchmark_data()` hands them over and a build stores them.
# `to` is the format of Pandoc that the report is knitted for, as "latex" for
# the PDF.
knit_partner_report <- function(benchmark, params = list(), to = "html",
                                emit_notes = FALSE, emit_rows = FALSE,
                                language = "en", reports = report_path()) {
  data_file <- tempfile(fileext = ".json")
  on.exit(unlink(data_file))
  write_lf(as.character(jsonlite::serializeJSON(benchmark)), data_file)
  params$partnerDataFile <- normalizePath(data_file, winslash = "/")
  callr::r(knit_report_here, args = list(
    dir = normalizePath(file.path(reports, "Partner-Report"), winslash = "/"),
    file = report_file("Partner-Report", language), changed = params, to = to,
    emit_notes = emit_notes, emit_rows = emit_rows),
    env = c(callr::rcmd_safe_env(), NEOIPCR_DEV_PATH = "", LANGUAGE = "en"))
}

# The knit itself, which runs alone in the new process and so names every
# function it takes from a package.
knit_report_here <- function(dir, file, changed, to = "html",
                             emit_notes = FALSE, emit_rows = FALSE) {
  setwd(dir)
  knitr::opts_knit$set(rmarkdown.pandoc.to = to)
  expand <- function(path) {
    lines <- readLines(path, warn = FALSE, encoding = "UTF-8")
    target <- regmatches(
      lines, regexec("^\\{\\{< include (\\S+) >\\}\\}$", lines))
    unlist(Map(function(line, hit) {
      if (length(hit) == 0L) line else c(expand(hit[[2]]), "")
    }, lines, target), use.names = FALSE)
  }
  lines <- expand(file)
  matter <- which(lines == "---")[1:2]
  params <- yaml::yaml.load(
    lines[seq(matter[[1]] + 1L, matter[[2]] - 1L)])$params
  params[names(changed)] <- changed
  assign("params", params, envir = globalenv())
  # Quarto's inline code is written `{r} x`, knitr's `r x`.
  body <- gsub("`{r} ", "`r ", lines[-seq_len(matter[[2]])], fixed = TRUE)
  # Of the three packages the setup attaches beside gt and patchwork, the
  # report's chunks read ggplot2 alone, and the tests have no other of them.
  attached <- grep("^library\\((tidyverse|smplot2|scales),", body)
  stopifnot(length(attached) == 3L)
  body[attached] <- c("library(ggplot2)", "", "")
  output <- file.path(tempdir(), "figure-")
  knitr::opts_chunk$set(echo = FALSE, error = FALSE, dev = "pdf",
                        fig.path = output)
  # Quarto's name for knitr's `results`.
  knitr::opts_hooks$set(output = function(options) {
    if (identical(options$output, "asis")) options$results <- "asis"
    options
  })
  # The package registers its own method when it loads, so it loads first.
  loadNamespace("gt")
  registerS3method(
    "knit_print", "gt_tbl",
    function(x, options, ...) {
      # Each note gt renders (shown_footnotes), on its own line in the
      # order the table carries it; a note's own line breaks stand as
      # spaces, since the harness reads these lines one at a time.
      # A test opts into these lines, which raw-text tests of the
      # footnote-free output must not see, those of hidden tables among
      # them. The knit runs in a new process, which only its arguments
      # reach.
      note_lines <- ""
      note_text <- if (isTRUE(emit_notes)) shown_footnotes(x) else character(0)
      if (length(note_text) > 0L)
        note_lines <- paste0(sprintf(
          "[note %s: %s]\n", options$label,
          vapply(note_text,
                 function(f) gsub("\n", " ", as.character(f), fixed = TRUE),
                 character(1))), collapse = "")
      # A column that prints under the name that the dataset gives it, such as
      # `taxon`, is one that the table's code does not know. Every head of a
      # table is a string resource, none of which looks like such a name.
      head <- x[["_boxhead"]]
      shown <- as.character(unlist(head$column_label[head$type == "default"]))
      unknown <- grep("^[a-z0-9._]+$", shown, value = TRUE)
      if (length(unknown) > 0L)
        note_lines <- paste0(note_lines, sprintf(
          "[unknown columns %s: %s]\n", options$label,
          paste(unknown, collapse = " ")))
      # A printed column that the table's code gives no width takes what the
      # others leave, which can be too little for its figures.
      printed <- head$type %in% c("default", "stub")
      unsized <- printed & !vapply(head$column_width, function(width) {
        any(nzchar(unlist(width)))
      }, logical(1))
      if (any(unsized))
        note_lines <- paste0(note_lines, sprintf(
          "[columns without a width %s: %s]\n", options$label,
          paste(head$var[unsized], collapse = " ")))
      if (isTRUE(emit_rows) && "stub" %in% head$type)
        note_lines <- paste0(note_lines, paste0(sprintf(
          "[row %s: %s]\n", options$label,
          as.character(x[["_data"]][[head$var[head$type == "stub"]]])),
          collapse = ""))
      knitr::asis_output(sprintf(
        "\n[caption %s: %s]\n[table %s: %d rows]\n%s", options$label,
        trimws(options[["tbl-cap"]]), options$label, nrow(x[["_data"]]),
        note_lines))
    },
    envir = asNamespace("knitr"))
  tryCatch({
    text <- suppressWarnings(suppressMessages(
      knitr::knit(text = body, quiet = TRUE, envir = globalenv())))
    list(text = paste(enc2utf8(text), collapse = "\n"))
  }, error = function(cnd) {
    list(text = NULL, message = conditionMessage(cnd), class = class(cnd))
  })
}

# The labels of the tables and figures a knitted report built, in their order.
knitted_tables <- function(knitted) {
  hits <- gregexpr("(?<=\\[table )[^:]+(?=: )", knitted$text, perl = TRUE)
  regmatches(knitted$text, hits)[[1]]
}

# The lines that name a printed column which its table's code does not know, or
# gives no width, as one string, which a failed comparison shows whole. A report
# has none, whatever its dataset and its parameters: the string is empty.
column_faults <- function(knitted) {
  paste(grep("^\\[(unknown columns|columns without a width) ",
             strsplit(knitted$text, "\n", fixed = TRUE)[[1]], value = TRUE),
        collapse = "\n")
}

# The names of a table's rows, in their order.
knitted_rows <- function(knitted, label) {
  lines <- strsplit(knitted$text, "\n", fixed = TRUE)[[1]]
  start <- paste0("[row ", label, ": ")
  lines <- lines[startsWith(lines, start)]
  substr(lines, nchar(start) + 1L, nchar(lines) - 1L)
}

# The captions of those tables, each under its table's label.
knitted_captions <- function(knitted) {
  lines <- grep("^\\[caption ", strsplit(knitted$text, "\n", fixed = TRUE)[[1]],
                value = TRUE)
  stats::setNames(sub("^\\[caption [^:]+: (.*)\\]$", "\\1", lines),
                  sub("^\\[caption ([^:]+): .*$", "\\1", lines))
}

# The footnotes of those tables, each table's notes joined under its label;
# a table that carries none holds no entry, and indexing its label gives NA.
# Pass the text of the visible lines to read what the report's reader sees.
knitted_notes <- function(knitted) {
  out <- stats::setNames(character(0), character(0))
  lines <- grep("^\\[note ", strsplit(knitted$text, "\n", fixed = TRUE)[[1]],
                value = TRUE)
  for (line in lines) {
    label <- sub("^\\[note ([^:]+): .*$", "\\1", line)
    text <- sub("^\\[note [^:]+: (.*)\\]$", "\\1", line)
    if (label %in% names(out))
      out[[label]] <- paste(out[[label]], text, sep = " | ")
    else
      out[[label]] <- text
  }
  out
}

# The lines of a knitted report that its reader gets. The report hides a part
# that its parameters turn off in a division of its own, and what stands there
# is left out, as are comments.
visible_lines <- function(knitted) {
  text <- gsub("(?s)<!--.*?-->", "", knitted$text, perl = TRUE)
  open <- character(0)
  shown <- character(0)
  for (line in trimws(strsplit(text, "\n", fixed = TRUE)[[1]])) {
    opens <- grepl("^:::+ *\\{", line)
    if (opens) open <- c(open, line)
    if (!any(grepl("content-hidden", open, fixed = TRUE)))
      shown <- c(shown, line)
    if (!opens && grepl("^:::+$", line)) open <- utils::head(open, -1L)
  }
  shown
}

# What stands on each landscape page of a report knitted for the PDF.
landscape_pages <- function(knitted) {
  parts <- strsplit(knitted$text, "\\IAlandscapeBegin", fixed = TRUE)[[1]][-1]
  vapply(strsplit(parts, "\\IAlandscapeEnd", fixed = TRUE), `[[`,
         character(1), 1L)
}

# The boxes that compare the department with the reference in a knitted Partner
# Report, each under the label of the table it stands beneath: its lines from
# the heading on, without the empty ones and those that the reader does not get.
knitted_comparisons <- function(knitted) {
  boxes <- list()
  table <- NA_character_
  open <- character(0)
  for (line in visible_lines(knitted)) {
    if (grepl("^:::+ *\\{", line)) {
      open <- c(open, line)
      if (grepl(".callout-tip", line, fixed = TRUE))
        boxes[[length(boxes) + 1L]] <- list(table = table, lines = character(0))
    } else if (grepl("^:::+$", line)) {
      open <- utils::head(open, -1L)
    } else if (grepl("^\\[table .+: \\d+ rows\\]$", line)) {
      table <- sub("^\\[table (.+): \\d+ rows\\]$", "\\1", line)
    } else if (nzchar(line) && any(grepl(".callout-tip", open, fixed = TRUE))) {
      boxes[[length(boxes)]]$lines <- c(boxes[[length(boxes)]]$lines, line)
    }
  }
  stats::setNames(lapply(boxes, `[[`, "lines"),
                  vapply(boxes, `[[`, character(1), "table"))
}

# The tables that the dataset of a birth-weight class or a gestational-age
# range stores as NULL, since the report of a class or range does not print
# them (neoipcr's API-DESIGN.md, §13.11.2).
class_edition_missing_tables <- c(
  "antibiotic_utilization_table", "surgery_rate_table", "ssi_rate_table",
  "infectious_agent_detection_rate_per_agent_table",
  "infectious_agent_detection_rate_per_agent_ontology_table",
  "abr_infection_rate_table", "abr_infection_rate_ontology_table",
  "infectious_agent_resistance_rate_table",
  "infectious_agent_resistance_rate_ontology_table",
  "secondary_bsi_rate_table",
  "infectious_agent_detection_rate_per_inf_type_table",
  "resistance_test_rate_table")

# The stored reference dataset as a class edition holds it.
fixture_class_edition <- function() {
  dataset <- fixture_reference_dataset()
  dataset[class_edition_missing_tables] <- list(NULL)
  dataset$metadata$dataset_options$birth_weight_from <- 500L
  dataset$metadata$dataset_options$birth_weight_to <- 999L
  dataset
}
