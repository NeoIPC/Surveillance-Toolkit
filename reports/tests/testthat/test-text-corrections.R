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
  # renders today, and the section heading of the three tables whose
  # caption option names it.
  caps <- unlist(lapply(blocks, function(block) {
    c(block$`tbl-cap`, block$`tbl_cap_engine`)
  }), use.names = FALSE)
  caps <- c(caps, config$headings[c("organism_resistance", "secondary_bsi",
                                     "surgical_procedures_by_category")])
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
    "Records the NeoIPC Coordinating Centre Reconciled",
    "Antibiotic Resistance Diagnostics",
    "Factors Influencing the Infants' Risk of Developing an Infection or Acquiring Antibiotic-Resistant Infectious Agents",
    "Records Flagged by the Validation Rules",
    "Microbiological Testing of Nosocomial Infections and Its Yield by Infection Type",
    "Resistance Rates by Infectious Agent",
    "Secondary Bloodstream Infections",
    "Surgical Procedures by Category")))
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
                     paste0("1500", intToUtf8(8211), "2500 g"))
    expect_identical(format_range_filter(28, 32, "wk", "All eligible"),
                     paste0("28", intToUtf8(8211), "32 wk"))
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
                     paste0(intToUtf8(8804), " 1500 g"))
    expect_identical(format_range_filter(1000, NA, "g", "All eligible"),
                     paste0(intToUtf8(8805), " 1000 g"))
    expect_identical(format_range_filter(1000, "", "g", "All eligible"),
                     paste0(intToUtf8(8805), " 1000 g"))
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
  # The three tables whose caption is the section heading read the heading
  # key; no duplicate value stands in the layer, and the caption option of
  # each table file names that heading key.
  heading_of <- c(
    "tbl-organism-resistance-rate" = "organism_resistance",
    "tbl-secondary-bsi-rates" = "secondary_bsi",
    "tbl-surgical-procedure-rates" = "surgical_procedures_by_category")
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

# The resistance table's display strings this change owns call what causes
# an infection an infectious agent: the section's heading, the rate name and
# the partner table's two introductions and contrast sentence. Other notes
# of the table and the methods prose keep their older wording for a
# coordinated rename with the translations of the whole family.
test_that("the resistance table's own strings speak of infectious agents", {
  config <- common_yaml()
  expect_identical(config$headings$organism_resistance,
                   "Resistance Rates by Infectious Agent")
  expect_identical(config$`tbl-organism-resistance-rate`$rate_name,
                   "Resistance rate by infectious agent")
  partner <- yaml::read_yaml(
    report_file("Partner-Report", "content", "_sR.yaml"))
  block <- partner$`tbl-organism-resistance-rate`
  # The cross-reference anchor "@tbl-organism-resistance-rate" is Quarto's
  # and stands untranslated; it is the surrounding words that must name the
  # infectious agent.
  for (key in c("intro", "intro_engine", "abr_table_contrast")) {
    expect_no_match(gsub("@tbl-organism-resistance-rate", "", block[[key]]),
                    "[Oo]rganism|[Pp]athogen")
    expect_match(block[[key]], "infectious agent")
  }
  expect_match(block$intro, "resistance rates by infectious agent")
  expect_match(block$intro_engine, "resistance rates by infectious agent")
  expect_match(block$abr_table_contrast,
               "detections of each infectious agent")
})

# The header states the reporting period the build passed beside the instant
# of the import. The period arrives as the two dates the caller gave; a
# build that passed none has no period to state.
test_that("the header's reporting period joins the two dates the build passed", {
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

# The assignment that sets a value in the setup: the statement beginning at
# the line that opens with the given text, taken up to the parentheses that
# close it, so that a test can run the setup's own line rather than a copy.
setup_assignment <- function(report, opening) {
  lines <- readLines(report_file(report, "_setup.qmd"), warn = FALSE)
  start <- grep(opening, lines, fixed = TRUE)
  expect_length(start, 1L)
  text <- lines[start]
  count <- function(s, ch) nchar(gsub(ch, "", s, fixed = TRUE))
  # A statement taken so far stands complete when no openings wait and it
  # ends where a line may end a whole expression: as a list item on the
  # comma, or where R's own parser accepts the text.
  complete <- function(s) {
    if (count(s, ")") - count(s, "(") > 0) {
      return(FALSE)
    }
    trimmed <- trimws(s)
    identical(substring(trimmed, nchar(trimmed)), ",") ||
      !is.null(tryCatch(parse(text = s), error = function(e) NULL))
  }
  i <- start
  while (!complete(text)) {
    i <- i + 1L
    text <- paste(text, lines[i], sep = "\n")
  }
  text
}

# The setups read the caller's reporting period, which arrives as text and
# may state none in any of its shapes: absent, empty, a zero-length value,
# or missing. Each shape gives no period, and none may abort the build.
test_that("the setups read the period parameter in every shape a caller can pass", {
  local((function() {
    install_render_setup("Reference-Report", "none")
    run_reference <- function(from, to) {
      stmt <- setup_assignment("Reference-Report", "dR$reportingPeriod <-")
      env <- new.env(parent = environment())
      env$params <- list(reportingPeriodFrom = from, reportingPeriodTo = to)
      env$dR <- list()
      eval(parse(text = stmt), envir = env)
      env$dR$reportingPeriod
    }
    expect_null(run_reference(NULL, NULL))
    expect_null(run_reference("", ""))
    expect_null(run_reference(character(0), character(0)))
    expect_null(run_reference(NA_character_, NA_character_))
    expect_identical(
      run_reference("2026-01-05", "2026-06-30"),
      paste(format_date_named(as.Date("2026-01-05"), sR),
            format_date_named(as.Date("2026-06-30"), sR),
            sep = "\u2013"))
    run_partner <- function(field, value) {
      stmt <- setup_assignment("Partner-Report", paste0(field, " = if ("))
      stmt <- sub(paste0("^\\s*", field, "\\s*=\\s*"), "", stmt)
      stmt <- sub(",\\s*$", "", stmt)
      env <- new.env(parent = environment())
      env$params <- stats::setNames(list(value), field)
      eval(parse(text = stmt), envir = env)
    }
    # The two period guards must answer alike; the To guard reads the same
    # shapes and would otherwise stand untested.
    for (field in c("reportingPeriodFrom", "reportingPeriodTo")) {
      expect_null(run_partner(field, NULL))
      expect_null(run_partner(field, ""))
      expect_null(run_partner(field, character(0)))
      expect_null(run_partner(field, NA_character_))
      expect_identical(run_partner(field, "2026-01-05"), as.Date("2026-01-05"))
    }
  })())
})

# Both headers print the period the setup answered: the Reference header
# above its definition list, the Partner header in its own title block and
# again in the comparison branch.
test_that("the headers print the reporting period the setup answered", {
  reference <- readLines(report_file("Reference-Report", "_header.qmd"),
                         warn = FALSE)
  partner <- readLines(report_file("Partner-Report", "_header.qmd"),
                       warn = FALSE)
  expect_gte(length(grep("if (!is.null(dR$reportingPeriod))", reference,
                         fixed = TRUE)), 1L)
  expect_gte(length(grep("paste0(\":   \", dR$reportingPeriod)", reference,
                         fixed = TRUE)), 1L)
  expect_gte(length(grep("if (!is.null(dR$reportingPeriod))", partner,
                         fixed = TRUE)), 2L)
  expect_gte(length(grep("sR$headerList$reportingPeriod", partner,
                         fixed = TRUE)), 2L)
})

# The certificate and the patient data report print their dates through the
# named helpers rather than the machine's locale: the certificate's date
# line once, the patient data report at every instant it states.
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
               count_calls(patients, "format_timestamp_named("), 10L)
})
