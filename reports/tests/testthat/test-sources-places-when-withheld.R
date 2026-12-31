# The closing "Sources and Attributions" section lists each source a text or a
# caption of the report names: the tables that print figures; WHO's AWaRe
# classification wherever the methods text of the table of risk and protective
# factors prints, which names it, that table withheld whole or not — the caption
# of that table names no AWaRe, so without the explanation a table that prints
# no figures lists none; and the ATC classification wherever the table of
# antibiotic use is switched on, explanation or not, because that table's
# caption names ATC and prints above the note that stands in for a withheld
# table. The note beside the ATC entry on translated group names follows the
# figures that table prints. These runs drive the report's own `_setup.qmd` assignments over a
# marked dataset and the shared section chunk, so the places and the flag come
# from the same lines the render runs. Two tests knit the whole report over a
# withheld table, so the equality of the flags and what prints is read from the
# knit's visible lines, the text a reader of the report gets. The section's
# wording for given places is pinned in test-sources-attributions.R; these tests
# hold which places the setup computes.

# Resolved once at sourcing time, as in test-sources-attributions.R: the
# directory's source names, which the rendered bullets print, and the string
# layer's methods texts.
sources_yaml_path <- normalizePath(report_path("common", "_sources.yaml"))
common_yaml_path <- normalizePath(report_path("common.yaml"))
sources_directory <- yaml::read_yaml(sources_yaml_path)$sources
names(sources_directory) <- vapply(sources_directory, \(s) s$id, character(1))
methods_strings <- yaml::read_yaml(common_yaml_path)$methods
translated_groups_note <-
  yaml::read_yaml(common_yaml_path)$sourcesAttributions$antibioticGroupsTranslated
# Every table of the report switched off, as `knit_reference_report` takes them.
all_tables_off <- stats::setNames(
  as.list(rep(FALSE, length(unique(unname(report_tables))))),
  unique(unname(report_tables)))

# One Reference Report edition driven as the render drives it: the marked
# `reference_data`, the switches in `params_state`, and the translated names in
# `names` (empty by default), read through the setup assignments the section
# needs; then the shared chunk, purl'd and evaluated as `run_section_chunk` in
# test-sources-attributions.R does. The answer carries the section's text, the
# `source_places` the setup assigned, and its `names_translated`. `marks` are
# whole-table marks as `withheld_marked_reference()` takes them.
reference_edition <- function(marks = list(), params_state = list(),
                              names = list()) {
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup("Reference-Report", "none")
  params <<- modifyList(list(
    includeIncidenceDensityTable = FALSE,
    includeInfectiousAgentSpeciesTable = FALSE,
    includeSurgicalProcedureRateTable = FALSE,
    includeRiskDensityRateTable = FALSE,
    includeAntibioticUtilisationTable = FALSE,
    includeMethodsTexts = FALSE), params_state)
  list_names <<- names
  reference_data <<- withheld_marked_reference(withheld_base("rates"), marks)
  src <- knitr::purl(report_path("Reference-Report", "_setup.qmd"),
                    quiet = TRUE, output = tempfile(fileext = ".R"))
  for (name in c("surgery_table_printed", "surgery_prose_names_table",
                 "agent_species_shown", "incidence_table_prints",
                 "risk_table_prints", "antibiotic_table_prints",
                 "risk_methods_prints",
                 "printed_agent_rows", "printed_agent_tables", "source_places",
                 "names_translated",
                 "infectious_agents_release")) {
    setup_definition("Reference-Report", name, src = src, optional = TRUE)
  }
  chunk <- knitr::purl(report_path("common", "_sources_attributions.Rmd"),
                       quiet = TRUE, output = tempfile(fileext = ".R"))
  old <- setwd(report_path("Reference-Report"))
  on.exit(setwd(old), add = TRUE)
  out <- capture.output(
    suppressWarnings(suppressMessages(
      eval(parse(chunk), envir = globalenv()))),
    type = "output")
  list(section = paste(out, collapse = "\n"),
       places = get("source_places", envir = globalenv()),
       translated = get("names_translated", envir = globalenv()))
}

# The rendered entry of one source: its "* " line and the lines beneath it, or
# NA where the section carries no entry for it. The references to tables stand
# inside the entry, in the sentence that says what the report uses the source
# for.
entry_block <- function(section, id) {
  name <- sources_directory[[id]]$name
  lines <- strsplit(section, "\n", fixed = TRUE)[[1]]
  starts <- which(startsWith(lines, "* ") & grepl(name, lines, fixed = TRUE))
  if (length(starts) != 1L) return(NA_character_)
  ends <- which(startsWith(lines, "* ") | startsWith(lines, "### "))
  later <- ends[ends > starts[1L]]
  end <- if (length(later) > 0L) later[1L] - 1L else length(lines)
  paste(lines[seq.int(starts[1L], end)], collapse = "\n")
}

test_that("a withheld table keeps the sources its methods text names", {
  risk <- reference_edition(
    marks = list(list(table = "usage_density_rate_table")),
    params_state = list(includeRiskDensityRateTable = TRUE,
                        includeMethodsTexts = TRUE))
  expect_true("tbl-risk-density-rates" %in% risk$places$aware)
  aware_block <- entry_block(risk$section, "aware")
  expect_false(is.na(aware_block))
  expect_match(aware_block, "@tbl-risk-density-rates", fixed = TRUE)
  abx <- reference_edition(
    marks = list(list(table = "antibiotic_utilization_table")),
    params_state = list(includeAntibioticUtilisationTable = TRUE,
                        includeMethodsTexts = TRUE))
  expect_true("tbl-antibiotic-utilization" %in% abx$places$atc)
  atc_block <- entry_block(abx$section, "atc")
  expect_false(is.na(atc_block))
  expect_match(atc_block, "@tbl-antibiotic-utilization", fixed = TRUE)
  # The explanation of antibiotic use names the ATC classification and no AWaRe,
  # so the AWaRe entry does not gain the antibiotic table from it.
  expect_false("tbl-antibiotic-utilization" %in% abx$places$aware)
})

test_that("AWaRe stays out where no text and no caption names it", {
  risk_off <- reference_edition(
    marks = list(list(table = "usage_density_rate_table")),
    params_state = list(includeRiskDensityRateTable = TRUE))
  expect_null(risk_off$places$aware)
  expect_true(is.na(entry_block(risk_off$section, "aware")))
})

test_that("the tables that print figures place their sources as before", {
  edition <- reference_edition(
    params_state = list(includeRiskDensityRateTable = TRUE,
                        includeAntibioticUtilisationTable = TRUE,
                        includeMethodsTexts = TRUE))
  factors <- withheld_base("rates")$ref$usage_density_rate_table$factor
  expect_true(any(c("a", "w", "r") %in% factors))
  expect_equal(edition$places$aware,
               c("tbl-risk-density-rates", "tbl-antibiotic-utilization"))
  expect_equal(edition$places$atc, "tbl-antibiotic-utilization")
  expect_match(entry_block(edition$section, "aware"),
               "@tbl-risk-density-rates", fixed = TRUE)
  expect_match(entry_block(edition$section, "aware"),
               "@tbl-antibiotic-utilization", fixed = TRUE)
  expect_match(entry_block(edition$section, "atc"),
               "@tbl-antibiotic-utilization", fixed = TRUE)
})

test_that("the ATC entry follows the switch, its note of translated names the printed figures", {
  groups <- withheld_base("rates")$ref$antibiotic_utilization_table
  atc_group <- sort(unique(groups$row_id[nchar(groups$row_id) == 5L]))
  expect_gte(length(atc_group), 1L)
  translated <- list(antibiotics = stats::setNames(
    "Localized group name", atc_group[[1L]]))
  state <- list(includeAntibioticUtilisationTable = TRUE,
                includeMethodsTexts = TRUE)
  # A table switched on but withheld whole keeps the entry: the caption that
  # names the classification prints above the withheld note. The entry says
  # nothing of translated names, for no group's name prints in that edition,
  # in no language.
  withheld_edition <- reference_edition(
    marks = list(list(table = "antibiotic_utilization_table")),
    params_state = state, names = translated)
  expect_identical(withheld_edition$translated[["antibiotic_groups"]], FALSE)
  atc_block <- entry_block(withheld_edition$section, "atc")
  expect_false(is.na(atc_block))
  expect_no_match(atc_block, translated_groups_note, fixed = TRUE)
  # A table switched off stands in no report at all, so the classification and
  # the claim of translated names both go with it.
  off_edition <- reference_edition(
    params_state = list(includeMethodsTexts = TRUE), names = translated)
  expect_identical(off_edition$translated[["antibiotic_groups"]], FALSE)
  expect_true(is.na(entry_block(off_edition$section, "atc")))
  figure_edition <- reference_edition(params_state = state, names = translated)
  expect_identical(figure_edition$translated[["antibiotic_groups"]], TRUE)
  expect_match(entry_block(figure_edition$section, "atc"),
               translated_groups_note, fixed = TRUE)
})

test_that("every source a methods text names stands where the text prints,
           and no other methods text names one", {
  text_named <- list(
    aware = list(marker = "AWaRe",
                 keys = c("risk_density", "risk_density_stored"),
                 place = "tbl-risk-density-rates",
                 table = "usage_density_rate_table",
                 switch = "includeRiskDensityRateTable"),
    atc = list(marker = "ATC",
               keys = c("antibiotic_utilization",
                        "antibiotic_utilization_stored",
                        "antibiotic_utilization_stored_no_risk_factors_table"),
               place = "tbl-antibiotic-utilization",
               table = "antibiotic_utilization_table",
               switch = "includeAntibioticUtilisationTable"))
  for (id in names(text_named)) {
    group <- text_named[[id]]
    for (key in group$keys) {
      expect_match(methods_strings[[key]], group$marker, fixed = TRUE,
                   info = paste(id, key))
    }
  }
  silent_keys <- setdiff(names(methods_strings), unique(unlist(
    lapply(text_named, `[[`, "keys"), use.names = FALSE)))
  for (key in silent_keys) {
    expect_no_match(methods_strings[[key]], "AWaRe", fixed = TRUE, info = key)
    expect_no_match(methods_strings[[key]], "ATC", fixed = TRUE, info = key)
  }
  factors <- withheld_base("rates")$ref$usage_density_rate_table$factor
  awa_re_rows <- any(c("a", "w", "r") %in% factors)
  for (id in names(text_named)) {
    group <- text_named[[id]]
    for (shown in c(TRUE, FALSE)) {
      for (texts in c(TRUE, FALSE)) {
        for (whole in c(TRUE, FALSE)) {
          marks <- if (whole) list(list(table = group$table)) else list()
          edition <- reference_edition(
            marks = marks,
            params_state = modifyList(
              list(includeMethodsTexts = texts),
              stats::setNames(list(shown), group$switch)))
          prints_figures <- shown && !whole &&
            (id != "aware" || awa_re_rows)
          # ATC follows the switch of its table alone: the caption that names
          # it prints above the note of a withheld table, explanation or not.
          # AWaRe follows its table's figures and its methods text, whose
          # sentence no caption repeats.
          expect_identical(
            group$place %in% edition$places[[id]],
            if (id == "atc") shown else (shown && texts) || prints_figures,
            info = paste(id, shown, texts, whole))
        }
      }
    }
  }
})

test_that("a withheld table prints its methods text and the entry it places", {
  risk_methods_fragment <- "the WHO's AWaRe categories"
  withheld_note <- "This report does not show this table."
  dataset <- withheld_marked_reference(
    withheld_base("rates"), list(list(table = "usage_density_rate_table")))
  explained <- knit_reference_report(dataset, params = modifyList(
    all_tables_off, list(includeRiskDensityRateTable = TRUE,
                         includeMethodsTexts = TRUE)))
  expect_null(explained$message)
  # Read what the reader gets: the `.show(FALSE)` methods of an edition with the
  # texts off stay in the raw knit inside a `content-hidden` div, and so does
  # any prose that prints with the figures; `visible_lines` drops those divs.
  explained_shown <- collapse_ws(paste(visible_lines(explained),
                                        collapse = "\n"))
  expect_match(explained_shown, risk_methods_fragment, fixed = TRUE)
  expect_match(explained_shown, withheld_note, fixed = TRUE)
  expect_match(explained_shown, "@tbl-risk-density-rates", fixed = TRUE)
  unexplained <- knit_reference_report(dataset, params = modifyList(
    all_tables_off, list(includeRiskDensityRateTable = TRUE,
                         includeMethodsTexts = FALSE)))
  expect_null(unexplained$message)
  unexplained_shown <- collapse_ws(paste(visible_lines(unexplained),
                                          collapse = "\n"))
  expect_no_match(unexplained_shown, risk_methods_fragment, fixed = TRUE)
  expect_match(unexplained_shown, withheld_note, fixed = TRUE)
  expect_no_match(unexplained_shown, "@tbl-risk-density-rates", fixed = TRUE)
})

test_that("an antibiotic table withheld whole keeps the ATC entry its caption names", {
  dataset <- withheld_marked_reference(
    withheld_base("rates"), list(list(table = "antibiotic_utilization_table")))
  edition <- knit_reference_report(dataset, params = modifyList(
    all_tables_off, list(includeAntibioticUtilisationTable = TRUE,
                         includeMethodsTexts = FALSE)))
  expect_null(edition$message)
  # The reader of this edition finds the ATC entry in the closing section: the
  # name of the classification stands in the table's caption, which the report
  # prints above "This report does not show this table." in the HTML and in the
  # PDF. The harness's knit holds the section's list but never a withheld
  # table's caption, so the entry is what these lines can read.
  shown <- collapse_ws(paste(visible_lines(edition), collapse = "\n"))
  expect_match(shown, "This report does not show this table.", fixed = TRUE)
  expect_match(shown, "@tbl-antibiotic-utilization", fixed = TRUE)
  # No explanation prints, so no methods text of the table does either.
  expect_no_match(shown, "grouped by their ATC 4th level", fixed = TRUE)
})
