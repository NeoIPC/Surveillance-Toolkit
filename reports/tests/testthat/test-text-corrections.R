# The text corrections of the reports: the table strings of the string layer,
# three section openings, and the dash of the range filter. What settles each
# is named at its case: the AMA Manual of Style makes a caption a title and prints a
# numeric range with an en dash and its unit once; the vocabulary guardrail
# of the instruction files calls what causes an infection an infectious
# agent, never a pathogen, outside the defined term (recognized pathogen,
# set against common commensal), which this file's scan of the table blocks
# never reaches.
report_file <- function(...) {
  rel <- file.path("..", "..", ...)
  if (!file.exists(rel))
    rel <- file.path("reports", ...)
  rel
}

common_yaml <- function() {
  rel <- file.path("..", "..", "common.yaml")
  if (!file.exists(rel))
    rel <- file.path("reports", "common.yaml")
  yaml::read_yaml(rel)
}

content_file <- function(report, name) {
  paste(readLines(report_file(report, "content", name), warn = FALSE),
        collapse = "\n")
}

# The po4a translation targets of the Validation Report's language
# directories: their English masters carry the rules below, and a target
# only changes when the pipeline regenerates it from Weblate's translations.
# The two-letter directory names are the reports' translation languages.
translation_target <- function(path) {
  grepl("(^|/)Validation-Report/(af|de|el|es|et|fr|it|ne|tr)/", path)
}

# Every string of the table blocks, the report's headings and the two
# reports' own string layers, where a caption, a footnote or a column
# header stands; the prose of the methods blocks stands outside this
# scan's reach.
table_strings <- function() {
  config <- common_yaml()
  blocks <- config[startsWith(names(config), "tbl-")]
  flatten <- character(0)
  walk <- function(node) {
    if (is.list(node)) {
      lapply(node, walk)
      invisible()
    } else if (is.character(node)) {
      flatten <<- c(flatten, as.character(node))
    }
  }
  lapply(blocks, walk)
  walk(config$headings)
  for (report in c("Reference-Report", "Partner-Report")) {
    rel <- file.path("..", "..", report, "content", "_sR.yaml")
    if (!file.exists(rel))
      rel <- file.path("reports", report, "content", "_sR.yaml")
    walk(yaml::read_yaml(rel))
  }
  flatten
}

test_that("the table strings name infectious agents and count in words", {
  strings <- table_strings()
  expect_length(grep("\\bno of\\b", strings, ignore.case = TRUE), 0L)
  # The one pathogen wording that stands is the defined term recognized
  # pathogen, set against the common commensal.
  pathogens <- grep("[Pp]athogen", strings, value = TRUE)
  expect_length(grep("[Pp]athogen",
                    gsub("recognized pathogens?", "", pathogens)), 0L)
})

test_that("every table caption is a title, in title case and without a period", {
  config <- common_yaml()
  blocks <- config[startsWith(names(config), "tbl-")]
  # A caption is what a dataset actually prints under the table: the
  # block's own tbl-cap, the engine caption of the tables the engine
  # renders today, and the section heading of the two tables whose
  # caption option names it.
  caps <- unlist(lapply(blocks, function(block) {
    c(block$`tbl-cap`, block$`tbl_cap_engine`)
  }), use.names = FALSE)
  caps <- c(caps, config$headings[c("organism_resistance", "secondary_bsi")])
  expect_gt(length(caps), 0L)
  expect_length(grep("\\.\\s*$", caps), 0L)
  # The forms the reports print, per the AMA Manual of Style's
  # title case: the first word and every noun, verb, adjective, adverb and
  # pronoun capitalized, subordinate words of three letters or fewer lower-
  # cased — a preposition of four letters or more stands capitalized — and
  # hyphenated compounds capitalized at both halves.
  expect_true(all(caps %in% c(
    "Nosocomial Infections With Resistant Infectious Agents",
    "Antibiotic Use by ATC 4th Level and Substance",
    "Infectious Agents Detected in Microbiologically Confirmed Nosocomial Infections",
    "Infectious Agents Detected in Nosocomial Infections",
    "Incidence Density Rates of Device-Associated Infections",
    "Incidence Density Rates of Nosocomial Infections",
    "Infections in Which an Infectious Agent Has Been Identified, Including Secondary BSI Following the Infection",
    "Patients Exposed to Risk and Protective Factors and Their Days of Exposure",
    "Automatic Reconciliation of the Records for This Report",
    "Antibiotic Resistance Diagnostics",
    "Factors Influencing the Infants' Risk of Developing an Infection or Acquiring Antibiotic-Resistant Infectious Agents",
    "Records Flagged by the Validation Rules",
    "Microbiological Testing of Nosocomial Infections and Its Yield by Infection Type",
    "Resistance Rates by Infectious Agent",
    "Secondary Bloodstream Infections",
    "Surgical Procedures by Procedure Group",
    "Surgical Site Infections per 100 Surgical Procedures")))
})

test_that("the header labels hyphenate the unit and name the agents", {
  config <- common_yaml()
  expect_identical(config$patient_days, "Patient-days")
  vc <- unlist(lapply(config[startsWith(names(config), "tbl-")],
                      function(block) block$grp_vc), use.names = FALSE)
  expect_identical(vc,
                   "Vascular catheter-associated sepsis / bloodstream infection")
  expect_identical(config$headings$resistant_pathogens,
                   "Resistant Infectious Agents")
})

test_that("the section openings drop the trial word, the loan form, and the slash", {
  nosocomial <- content_file("Reference-Report", "_nosocomial_infections.Rmd")
  expect_no_match(nosocomial, "primary end point", fixed = TRUE)
  expect_match(nosocomial, "focus of the NeoIPC Surveillance", fixed = TRUE)
  risk <- content_file("Reference-Report", "_risk_and_protective_factors.Rmd")
  expect_no_match(risk, "\\bNext to\\b")
  expect_no_match(risk, "expositional", fixed = TRUE)
  expect_no_match(risk, "[Pp]athogen")
  expect_match(risk, "multidrug-resistant infectious agent", fixed = TRUE)
  population <- content_file("Reference-Report", "_patient_population.Rmd")
  expect_no_match(population, "and/or", fixed = TRUE)
  expect_no_match(population, "included into", fixed = TRUE)
  expect_no_match(population, "NeoIPC surveillance", fixed = TRUE)
})

test_that("the range filter joins its bounds with an en dash and one unit", {
  local((function() {
    install_render_setup("Reference-Report", "none")
    expect_identical(format_range_filter(1500, 2500, "g", "All eligible"),
                     "1500\u20132500\u202Fg")
    expect_identical(format_range_filter(28, 32, "wk", "All eligible"),
                     "28\u201332\u202Fwk")
  })())
})

test_that("the range filter reads a missing or empty bound as no bound", {
  local((function() {
    install_render_setup("Reference-Report", "none")
    # A stored bound of NA or the empty string is no bound, so the header
    # shows the whole-cohort label or the other bound's end, never the
    # placeholder ">= NA g". This is the same unset reading the introduction's
    # range edition makes.
    expect_identical(format_range_filter(NA, NULL, "g", "All eligible"),
                     "All eligible")
    expect_identical(format_range_filter("", NULL, "g", "All eligible"),
                     "All eligible")
    expect_identical(format_range_filter(NA, NA, "g", "All eligible"),
                     "All eligible")
    expect_identical(format_range_filter(NA, 1500, "g", "All eligible"),
                     "\u2264 1500\u202Fg")
    expect_identical(format_range_filter(1000, NA, "g", "All eligible"),
                     "\u2265 1000\u202Fg")
    expect_identical(format_range_filter(1000, "", "g", "All eligible"),
                     "\u2265 1000\u202Fg")
  })())
})

test_that("the week stands as wk in the table unit", {
  config <- common_yaml()
  expect_identical(config$week_abbreviation, "wk")
})

test_that("a printed date gives the day, the month's name and the full year", {
  local((function() {
    install_render_setup("Reference-Report", "none")
    expect_identical(format_date_named(as.Date("2026-12-02"), sR),
                     "2 December 2026")
    expect_identical(format_date_named(as.Date("2026-01-05"), sR),
                     "5 January 2026")
    expect_identical(sR$months$december, "December")
    expect_length(names(sR$months), 12L)
    expect_identical(sR$date_format, "{day} {month} {year}")
    # Every month number must reach its own name: a swapped pair in the
    # formatter or a misspelled name in the string resources otherwise can
    # leave all sampled months untouched.
    for (month_number in seq_along(month.name)) {
      expect_identical(
        format_date_named(
          as.Date(sprintf("2026-%02d-01", month_number)), sR),
        paste("1", month.name[month_number], "2026"),
        info = month.name[month_number]
      )
    }
    # A timestamp reads both of its halves in UTC: a morning instant tagged
    # to a zone east of UTC must not print the day before its UTC time, and
    # a missing instant prints NA rather than a joined "NA NA UTC".
    east <- as.POSIXct("2026-12-02 07:30:00", tz = "Asia/Tokyo")
    expect_identical(format_timestamp_named(east, sR),
                     "1 December 2026 22:30 UTC")
    utc <- as.POSIXct("2026-12-02 07:30:00", tz = "UTC")
    expect_identical(format_timestamp_named(utc, sR),
                     "2 December 2026 07:30 UTC")
    expect_identical(format_timestamp_named(as.POSIXct(NA), sR),
                     NA_character_)
    # The effective analysis period joins its two named dates with an en
    # dash, and no locale's %x prints a date anywhere in the reports.
    sR$decimal_mark <<- table_decimal_mark(locale_gt)
    period <- format_dataset_resources(
      list(data_up_to = NULL,
           effective_analysis_period =
             list(from = as.Date("2026-01-02"), to = as.Date("2026-12-02")),
           countries = tibble::tibble(name = character(0)),
           dataset_options = list()),
      list(n_departments = 1L, n_patients = 1L, n_enrollments = 1L,
           n_patient_days = 1L, n_severe_infections = 0L), sR)
    expect_identical(period$effectiveAnalysisPeriod,
                     paste0("2 January 2026", intToUtf8(8211),
                            "2 December 2026"))
    reports_dir <- normalizePath(file.path("..", ".."))
    sources <- list.files(reports_dir, recursive = TRUE,
                          pattern = "\\.(R|qmd|Rmd|yaml)$")
    sources <- sources[!startsWith(sources, "tests")]
    # The translation targets are regenerated from their masters, where the
    # rule stands; a target's own text answers to the pipeline, not here.
    sources <- sources[!translation_target(sources)]
    offenders <- Filter(function(p) {
      text <- readLines(p, warn = FALSE)
      any(grepl('"%x', text, fixed = TRUE)) ||
        any(grepl("'%x", text, fixed = TRUE))
    }, file.path(reports_dir, sources))
    expect_length(offenders, 0L)
  })())
})

test_that("a title a section heads and a table captions stands once", {
  config <- common_yaml()
  # The two tables whose caption is the section heading read the heading
  # key; no duplicate value stands in the layer, and the caption option of
  # each table file names that heading key. The surgery table's section
  # heading and its caption differ, so its caption stands in its own block
  # and in no heading.
  heading_of <- c(
    "tbl-organism-resistance-rate" = "organism_resistance",
    "tbl-secondary-bsi-rates" = "secondary_bsi")
  expect_false(config$`tbl-surgical-procedure-rates`$`tbl-cap` %in%
                 unlist(config$headings, use.names = FALSE))
  for (block in names(heading_of)) {
    expect_null(config[[block]]$`tbl-cap`)
    for (report in c("Reference-Report", "Partner-Report")) {
      table_file <- paste0("_", block, ".qmd")
      text <- paste(readLines(report_file(report, "tables", table_file),
                              warn = FALSE), collapse = "\n")
      expect_true(grepl(
        paste0("#| tbl-cap: !expr 'sR$headings$", heading_of[[block]], "'"),
        text, fixed = TRUE))
    }
  }
})

test_that("the introduction speaks of the dataset and hyphenates the unit", {
  introduction <- content_file("Reference-Report", "_introduction.Rmd")
  expect_no_match(introduction, "data set", fixed = TRUE)
  expect_no_match(introduction, "\\bPatient days\\b")
})

# What causes an infection is an infectious agent: in the resistance table's
# heading and rate name, in every introduction of the Partner Report, and in
# every string of the two layers that prints for a dataset of the current
# release. The strings for a dataset of an older release keep the words of the
# measures that they define, and "recognized pathogen" is a defined term.
test_that("the headings, introductions, and strings speak of infectious agents", {
  config <- common_yaml()
  expect_identical(config$headings$organism_resistance,
                   "Resistance Rates by Infectious Agent")
  expect_identical(config$`tbl-organism-resistance-rate`$rate_name,
                   "Resistance rate by infectious agent")
  files <- list.files(report_file("Partner-Report", "content"), "[.]Rmd$",
                      full.names = TRUE)
  expect_gt(length(files), 20L)
  # Quarto's anchors and the names within inline R are no words of the text.
  prose <- vapply(files, function(file) gsub(
    "@tbl-[a-z-]+|`r [^`]*`", "", paste(readLines(file, warn = FALSE),
                                        collapse = " ")), "")
  older_words <- function(texts) grepl(
    "organism|pathogen", gsub("recognized\\s+pathogens?", "", texts),
    ignore.case = TRUE)
  expect_identical(names(prose)[older_words(prose)], character(0))
  strings <- unlist(c(config, yaml::read_yaml(
    report_file("Partner-Report", "content", "_sR.yaml"))))
  kept <- c(paste0("tbl-organism-resistance-rate.",
                   c("n_footnote", "pooled_footnote", "rate_denominator",
                     "rate_numerator", "rate_footnote")),
            paste0("methods.", c("agent_per_infection", "resistant_pathogens",
                                 "organism_resistance",
                                 "infectious_agent_detection")))
  expect_identical(setdiff(names(strings)[older_words(strings)], kept),
                   character(0))
})

# The Validation Report's reader has the forms beside it, whose fields for the
# infectious agents are named Organism: the report keeps that word only where
# it quotes such a field, so that the reader finds it.
test_that("the Validation Report speaks of infectious agents, but for a field's name", {
  files <- list.files(report_file("Validation-Report", "en"), "[.]Rmd$",
                      full.names = TRUE)
  expect_gt(length(files), 60L)
  texts <- c(
    vapply(stats::setNames(files, basename(files)), function(file)
      paste(readLines(file, warn = FALSE, encoding = "UTF-8"),
            collapse = " "), ""),
    unlist(yaml::read_yaml(
      report_file("Validation-Report", "content", "_sR.yaml"))))
  own_words <- gsub("{organisms}", "", texts, fixed = TRUE)
  for (quoted in c("'Organism(s) identified from...'", "'Organism 1'", "'Organism 3'")) {
    expect_true(any(grepl(quoted, texts, fixed = TRUE)), info = quoted)
    own_words <- gsub(quoted, "", own_words, fixed = TRUE)
  }
  expect_identical(
    names(texts)[grepl("organism|pathogen", own_words, ignore.case = TRUE)],
    character(0))
})

# A positive culture whose infectious agent the released list cannot classify
# is rare: the note on the kinds of primary sepsis/BSI counts such infections
# where there were some, and gives the rule alone where there were none or the
# dataset gives no count.
test_that("the note on the kinds of sepsis/BSI counts only what there was", {
  local((function() {
    for (report in c("Partner-Report", "Reference-Report")) {
      partner <- report == "Partner-Report"
      data <- if (partner) fixture_calc_benchmark_dataset() else
        fixture_calc_reference_dataset()
      column <- if (partner) "n_agent_unclassified_own" else "n_agent_unclassified"
      rows <- data$incidence_density_rate_table
      expect_true("bsi_recognized" %in% rows$inf, info = report)
      note_for <- function(count) {
        rows[[column]][rows$inf == "bsi"] <- count
        data$incidence_density_rate_table <- rows
        install_render_setup(report, "none")
        table <- render_case(report, "none",
                             if (partner) "benchmark_data" else "reference_data",
                             data, label = "tbl-incidence-density-rates")
        notes <- unlist(table$`_footnotes`$footnotes)
        unique(notes[startsWith(notes, "The 3 kinds of primary sepsis/BSI")])
      }
      texts <- sR$`tbl-incidence-density-rates`
      expect_match(note_for(2L), "the last in 2 BSIs;", fixed = TRUE, info = report)
      expect_identical(note_for(0L), texts$bsi_kinds_footnote_no_count, info = report)
      expect_identical(note_for(NA_integer_), texts$bsi_kinds_footnote_no_count,
                       info = report)
    }
  })())
})

# The Partner Report's header states the reporting period beside the instant of
# the import: the two dates its build passed. One date alone, or none, is no
# period.
test_that("the header's reporting period joins its two dates", {
  local((function() {
    install_render_setup("Reference-Report", "all")
    expect_identical(
      format_reporting_period(as.Date("2026-01-05"), as.Date("2026-06-30"), sR),
      paste(format_date_named(as.Date("2026-01-05"), sR),
            format_date_named(as.Date("2026-06-30"), sR),
            sep = "\u2013"))
    expect_null(format_reporting_period(as.Date("2026-01-05"), NULL, sR))
    expect_null(format_reporting_period(NULL, as.Date("2026-06-30"), sR))
    expect_null(format_reporting_period(NA, NA, sR))
    # A parameter a caller passed as an empty vector reaches the setup as a
    # zero-length value; it states no period either, and must not abort.
    expect_null(format_reporting_period(character(0), character(0), sR))
    expect_null(format_reporting_period(character(0),
                                        as.Date("2026-06-30"), sR))
  })())
})

# The Partner header prints the period the setup answered: in its own title
# block and again in the comparison branch. The Reference Report has no such
# line: its selected surveillance end dates give the same bounds.
test_that("the Partner header prints the reporting period, the Reference header not", {
  reference <- readLines(report_file("Reference-Report", "_header.qmd"),
                         warn = FALSE)
  setup <- readLines(report_file("Reference-Report", "_setup.qmd"),
                     warn = FALSE)
  partner <- readLines(report_file("Partner-Report", "_header.qmd"),
                       warn = FALSE)
  expect_identical(length(grep("dR$reportingPeriod", reference,
                               fixed = TRUE)), 0L)
  expect_identical(length(grep("dR$reportingPeriod", setup,
                               fixed = TRUE)), 0L)
  expect_gte(length(grep("if (!is.null(dR$reportingPeriod))", partner,
                         fixed = TRUE)), 2L)
  expect_gte(length(grep("sR$headerList$reportingPeriod", partner,
                         fixed = TRUE)), 2L)
})

# And the whole report prints no reporting-period line even over a dataset
# that stores both dates: the resources still hold the label, for the Partner
# Report's line, but the Reference Report's header reads none of it.
test_that("the reference report prints no reporting-period line", {
  local((function() {
    install_render_setup("Reference-Report", "none")
    term <- term_label(sR$headerList$reportingPeriod, sR)
    expect_true(nzchar(term))
    dataset <- fixture_reference_dataset()
    dataset$metadata$dataset_options$surveillance_end_from <-
      as.Date("2024-01-01")
    dataset$metadata$dataset_options$surveillance_end_to <-
      as.Date("2026-10-31")
    report <- knit_reference_report(dataset)
    expect_null(report$message)
    expect_identical(sum(visible_lines(report) == term), 0L)
  })())
})

# The certificate and the patient data report print their dates through the
# named helpers rather than the machine's locale: the certificate's date
# line once, the patient data report at every instant it states. The floor
# is the number of named calls the report file holds: a place that starts
# printing a date in another way has to turn this test red.
test_that("the certificate and the patient data report print named dates", {
  count_calls <- function(txt, pat) {
    m <- gregexpr(pat, txt, fixed = TRUE)[[1]]
    if (m[[1]] == -1L) 0L else length(m)
  }
  certificate <- paste(
    readLines(report_file("Partner-Certificate", "_content.qmd"),
              warn = FALSE), collapse = "\n")
  expect_identical(count_calls(certificate, "format_date_named("), 1L)
  patients <- paste(
    readLines(report_file("Patient-Data-Report", "_content.qmd"),
              warn = FALSE), collapse = "\n")
  expect_gte(count_calls(patients, "format_date_named(") +
               count_calls(patients, "format_timestamp_named(") +
               count_calls(patients, "date_or_not_recorded("), 14L)
})
