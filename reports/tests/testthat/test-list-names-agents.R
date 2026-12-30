# The names of the infectious agents and their groups print in the report's
# language. The dataset has them in English, and the report looks each up by
# that name in the file that the localization pipeline writes for the language.
# The tests of whole reports put marks about the names in place of a
# translation, so that the report must be the one without a translation, line by
# line, once the marks are gone.

source(report_path("common", "list-names.R"), local = TRUE)
source(report_path("common", "infectious-agent-rows.R"), local = TRUE)
source(report_path("common", "legacy-dataset.R"), local = TRUE)

group_tables <- c(
  "tbl-agent-per-infection-rate" =
    "infectious_agent_detection_rate_per_agent_table",
  "tbl-abr-infection-rate" = "abr_infection_rate_table",
  "tbl-organism-resistance-rate" = "infectious_agent_resistance_rate_table")
species_tables <- c(
  "tbl-infectious-agent-species" =
    "infectious_agent_detection_rate_per_agent_ontology_table",
  "tbl-abr-infection-rate" = "abr_infection_rate_ontology_table",
  "tbl-organism-resistance-rate" =
    "infectious_agent_resistance_rate_ontology_table")

every_agent_table <- list(
  includeAgentPerInfectionRateTable = TRUE,
  includeInfectiousAgentSpeciesTable = TRUE,
  includeResistantPathogenInfectionRateTable = TRUE,
  includeOrganismResistanceRateTable = TRUE)

not_shown <- "Further infectious agents, not shown"

marked <- function(text) paste0("\u00ab", text, "\u00bb")
marks <- "[\u00ab\u00bb]"

# The names of a dataset's rows, but for those of the two that the report has
# words of its own for.
stored_names <- function(dataset, slots) {
  names <- unlist(lapply(slots, \(slot) as.character(dataset[[slot]]$group)))
  setdiff(unique(names), c("Total", not_shown, NA))
}

# Holds a report with marked names against the same without a translation, whose
# names are the dataset's, and gives the marked one. `knit` makes the report and
# hands its arguments on to the harness.
expect_marked_names <- function(knit, dataset, slots) {
  names <- stored_names(dataset, slots)
  translated <- stats::setNames(marked(names), names)
  with_names <- function(names) knit(language = "de", reports = localized_reports(
    list(infectious_agents = names)))
  plain <- with_names(character(0))
  german <- with_names(translated)
  expect_null(plain$message)
  expect_null(german$message)
  # The deeper rows stand behind spaces, for their indent.
  rows <- function(report, label) gsub("^\u2002+", "", knitted_rows(report, label))
  for (label in names(slots)) {
    stored <- as.character(dataset[[slots[[label]]]]$group)
    expect_gt(length(intersect(stored, names)), 0L)
    expect_identical(rows(plain, label), stored, info = label)
    expect_identical(rows(german, label), names_in_language(stored, stored, translated),
                     info = label)
  }
  # A report that translates the names says so in one sentence more. The minute
  # in which it was made and the folder of its figures are its own.
  sentence <- "translated from English through Weblate"
  lines <- function(report) {
    lines <- strsplit(report$text, "\n", fixed = TRUE)[[1]]
    lines <- gsub("Rtmp[[:alnum:]]+", "Rtmp", lines)
    grep("^:   .* [0-9]{4} [0-9]{2}:[0-9]{2}", lines, value = TRUE, invert = TRUE)
  }
  expected <- lines(plain)
  found <- lines(german)
  added <- grep(sentence, found, fixed = TRUE)
  expect_length(added, 1L)
  expect_no_match(expected, marks)
  expect_no_match(expected, sentence, fixed = TRUE)
  if (length(added) == 1L)
    expect_identical(gsub(marks, "", found[-c(added, added + 1L)]), expected)
  invisible(german)
}

test_that("a translation of the names changes nothing else in a Reference Report", {
  reference <- withheld_base("rare")$ref
  for (rows in c("groups", "ontology")) {
    slots <- if (rows == "groups") group_tables else species_tables
    expect_marked_names(
      \(...) knit_reference_report(
        reference, params = c(every_agent_table, infectiousAgentRows = rows),
        emit_notes = TRUE, emit_rows = TRUE, ...),
      reference, slots)
  }
})

test_that("it changes nothing else in a Partner Report, whose texts name the rows as its tables do", {
  benchmark <- withheld_base("rates")$benchmark
  # A department far above the reference, so that the box beneath each table
  # names its rows.
  for (slot in c(group_tables, species_tables)) {
    table <- benchmark[[slot]]
    given <- !is.na(table$pooled_own) & !is.na(table$q3_ref)
    table$pooled_own[given] <- table$q3_ref[given] * 3 + 10
    benchmark[[slot]] <- table
  }
  for (rows in c("groups", "ontology")) {
    slots <- if (rows == "groups") group_tables else species_tables
    german <- expect_marked_names(
      \(...) knit_partner_report(
        benchmark, c(every_agent_table, infectiousAgentRows = rows,
                     includeOutlierInterpretation = TRUE),
        emit_notes = TRUE, emit_rows = TRUE, ...),
      benchmark, slots)
    # Beside the rows and the notes, the text names them.
    text <- grep("^\\[(row|note) ", visible_lines(german), value = TRUE,
                 invert = TRUE)
    expect_match(paste(text, collapse = "\n"), marked("Enterobacterales"),
                 fixed = TRUE)
  }
})

test_that("a dataset stored before the rows had an identity has the names, too", {
  # NEOIPC-PERMANENT(dataset-format): a stored dataset outlives every release.
  reference <- antibiotic_shape_reference_stored()
  reference$n_departments <- 6L
  slots <- group_tables[1L]
  names <- c(Bacteria = "Bakterien", Lactobacillales = "Milchs\u00e4urebakterien")
  report <- knit_reference_report(
    reference, params = every_agent_table["includeAgentPerInfectionRateTable"],
    emit_rows = TRUE, language = "de",
    reports = localized_reports(list(infectious_agents = names)))
  expect_null(report$message)
  # A genus has "spp." behind its name, which the table sets in italics.
  expect_identical(
    knitted_rows(report, names(slots)),
    c("Total", "Bakterien", "Milchs\u00e4urebakterien", "*Enterococcus* spp.",
      "*Enterococcus* spp. n.o.s."))
})

test_that("a residual row has the translated name of the row above it", {
  names <- c(Bacteria = "Bakterien",
             "Coagulase-negative staphylococci" = "Koagulase-negative Staphylokokken",
             Viruses = "Viren", Total = "Summe")
  onto <- fixture_agent_per_infection_ontology()
  onto <- dplyr::add_row(onto, level = 1L, node_id = "~not_shown", group = not_shown)
  expect_identical(
    ia_printed_names(onto, "Insgesamt", "Weitere", translated = names),
    c("Insgesamt", "Bakterien", "Staphylococcus",
      "Koagulase-negative Staphylokokken", "Staphylococcus epidermidis",
      "Staphylococcus n.o.s.", "Koagulase-negative Staphylokokken n.o.s.",
      "Human respiratory syncytial virus", "Viren", "Weitere"))
  # Without a translation, every row but the report's own two keeps its name,
  # and a name that the dataset lacks stays missing.
  expect_identical(ia_printed_names(onto, "Insgesamt", "Weitere"),
                   c("Insgesamt", onto$group[2:9], "Weitere"))
  onto$group[2L] <- NA
  expect_identical(ia_printed_names(onto, "Insgesamt", translated = names)[1:3],
                   c("Insgesamt", NA, "Staphylococcus"))
})

test_that("a residual row counts as translated where the row above it does", {
  names <- c("Coagulase-negative staphylococci" = "Koagulase-negative Staphylokokken")
  onto <- fixture_agent_per_infection_ontology()
  expect_identical(which(ia_translated_rows(onto, names)), c(4L, 7L))
  expect_false(any(ia_translated_rows(onto, NULL)))
  # One table with such a row is enough, and a table that does not print has none.
  expect_true(ia_any_translated(list(a = NULL, b = onto[1:2, ], c = onto[7L, ]), names))
  expect_false(ia_any_translated(list(a = NULL, b = onto[1:3, ]), names))
  expect_false(ia_any_translated(list(a = NULL), names))
})

test_that("a translated name is not set in italics, as the scientific one is", {
  italic_rows <- function(tbl) {
    styled <- vapply(tbl$`_styles`$styles, function(set) {
      identical(set$cell_text$style, "italic")
    }, logical(1L))
    rows <- tbl$`_styles`$rownum[tbl$`_styles`$locname == "stub" & styled]
    gsub("^\u2002+", "", as.character(tbl$`_data`$group)[sort(unique(rows))])
  }
  base <- withheld_base("rates")
  datasets <- list("Reference-Report" = base$ref, "Partner-Report" = base$benchmark)
  for (report in names(datasets)) {
    name <- if (report == "Reference-Report") "reference_data" else "benchmark_data"
    for (label in names(group_tables)) {
      # The names stand in the tables that go down to the species.
      dataset <- datasets[[report]]
      slot <- group_tables[[label]]
      dataset[[slot]] <- dataset[[sub("_table$", "_ontology_table", slot)]]
      drawn <- function(names) italic_rows(render_case(
        report, "none", name, dataset, label,
        list_names = list(infectious_agents = names)))
      info <- paste(report, label)
      expect_true(all(c("Bacteria", "Escherichia coli") %in% drawn(NULL)),
                  info = info)
      german <- drawn(c(Bacteria = "Bakterien"))
      expect_true("Escherichia coli" %in% german, info = info)
      expect_false(any(c("Bacteria", "Bakterien") %in% german), info = info)
    }
  }
})

test_that("the texts on a table without identities name its rows as the table does", {
  # NEOIPC-PERMANENT(dataset-format): a stored dataset outlives every release,
  # and the outlier texts know the rows of an earlier one by their English names.
  names <- c(Enterobacterales = "Enterobakterien")
  source(report_path("Partner-Report", "metric-states.R"), local = TRUE)
  agent <- ia_metric_labels(fixture_agent_old(), "Insgesamt", names)
  expect_identical(agent, c(enterobacterales = "Enterobakterien",
                            staphylococcus = "Staphylococcus"))
  resistance <- ia_metric_labels(fixture_abr_old(), "Insgesamt", names)
  expect_identical(resistance, c("3gcr:enterobacterales" = "Enterobakterien",
                                 "mrsa:staphylococcus" = "Staphylococcus"))
  # The names are those under which the texts look for them.
  expect_identical(
    names(resistance),
    ia_fold_identifier(names(classify_metrics(
      fixture_abr_old(), combine_cols = c("abr", "group")))))
  expect_identical(
    localize_metric_name("3gcr:enterobacterales", list("3gcr_label" = "3GCR"),
                         labels = resistance),
    "3GCR: Enterobakterien")
})
