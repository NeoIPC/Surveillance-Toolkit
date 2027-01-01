# The string resource cascade as get_string_resources() reads it from disk: the
# order in which the languages' files override the English ones, and the
# strings that a date and a report's header need, which stand in a file of
# their own so that a language can have them before it has the rest of the
# shared strings. The cases lay out a toolkit of their own from the repository's
# English files and the localized files that po4a would write beside them.
#
#   Rscript reports/tests/run-report-tests.R

# Runs `code` in the report directory of a toolkit that holds the repository's
# English strings of the Validation Report and `files`, a list of localized
# files by their path from the toolkit's root, for the locale `language` and
# `territory`. The strings are read as the report's setup reads them.
with_localized <- function(files, language, territory = NULL, code) {
  root <- withr::local_tempdir()
  place <- function(path) {
    target <- file.path(root, path)
    dir.create(dirname(target), recursive = TRUE, showWarnings = FALSE)
    target
  }
  for (path in c("common.yaml", "common-basics.yaml", "translation-notice.yaml",
                 "Validation-Report/content/_sR.yaml"))
    file.copy(report_path(path), place(file.path("reports", path)))
  file.copy(report_path("..", "glossary.yaml"), place("glossary.yaml"))
  for (path in names(files)) yaml::write_yaml(files[[path]], place(path))
  env <- new.env(parent = globalenv())
  env$logDebug <- function(...) invisible(NULL)
  env$localeObj <- c(list(language = language),
                     if (!is.null(territory)) list(territory = territory))
  source(report_path("common", "helpers.R"), local = env)
  withr::local_dir(file.path(root, "reports", "Validation-Report"))
  env$sR <- env$get_string_resources(env$localeObj)
  code(env)
}

german_basics <- list(
  date_format = "{day}. {month} {year}",
  header = list(department = "Abteilung"),
  headerList = list(created = "Erstellt"),
  months = list(january = "Januar", february = "Februar", march = "März",
                april = "April", may = "Mai", june = "Juni", july = "Juli",
                august = "August", september = "September",
                october = "Oktober", november = "November",
                december = "Dezember"),
  term_label = "{term}:")

test_that("a language prints its own dates before the rest of the shared strings", {
  with_localized(
    list("reports/common-basics.de.yaml" = german_basics), "de", "DE",
    function(env) {
      # A no-break space follows the day's full stop: with an ordinary one, a
      # title page that gives the date alone would print a numbered list.
      expect_identical(env$format_date_named(as.Date("2027-03-04"), env$sR),
                       "4.\u00a0März 2027")
      expect_identical(
        env$format_timestamp_named(as.POSIXct("2027-01-05 09:30", tz = "UTC"),
                                   env$sR),
        "5.\u00a0Januar 2027 09:30 UTC")
      expect_identical(
        env$format_reporting_period(as.Date("2026-01-01"),
                                    as.Date("2026-10-31"), env$sR),
        "1.\u00a0Januar 2026\u201331.\u00a0Oktober 2026")
      expect_identical(env$term_label(env$sR$headerList$created, env$sR),
                       "Erstellt:")
      expect_identical(env$term_label(env$sR$header$department, env$sR),
                       "Abteilung:")
      # What the file does not hold stays English beside it, in the blocks that
      # the file shares with others too.
      expect_identical(env$sR$headerList$country, "Country")
      expect_identical(env$sR$header$validation_rules, "Validation rules")
      expect_identical(env$sR$no_data, "No data.")
    })
})

test_that("a language without the file prints its dates in English", {
  for (language in c("en", "de"))
    with_localized(list(), language, code = function(env) {
      expect_identical(env$format_date_named(as.Date("2027-03-04"), env$sR),
                       "4 March 2027", info = language)
      expect_identical(env$term_label(env$sR$headerList$created, env$sR),
                       "Created:", info = language)
    })
})

test_that("the localized files override each other in the order of the layers", {
  # From the weakest to the strongest: with the strongest n files left out, the
  # next one decides, and without any of them the English does.
  files <- c("glossary.de.yaml", "glossary.de_AT.yaml",
             "reports/common.de.yaml", "reports/common.de_AT.yaml",
             "reports/common-basics.de.yaml", "reports/common-basics.de_AT.yaml",
             "reports/translation-notice.de.yaml",
             "reports/translation-notice.de_AT.yaml",
             "reports/Validation-Report/content.de/_sR.yaml",
             "reports/Validation-Report/content.de_AT/_sR.yaml")
  for (n in seq_along(files)) {
    present <- stats::setNames(
      lapply(files[seq_len(n)], function(path)
        list(months = list(january = path))), files[seq_len(n)])
    with_localized(present, "de", "AT", function(env)
      expect_identical(env$sR$months$january, files[[n]]))
  }
  # A territory's file is no other territory's.
  with_localized(
    list("reports/common-basics.de_AT.yaml" = list(months = list(january = "Jänner"))),
    "de", "DE", function(env)
      expect_identical(env$sR$months$january, "January"))
})

test_that("the first day of a month has the form that its language gives it", {
  french <- list(date_format = "{day} {month} {year}",
                 months = list(january = "janvier", march = "mars"))
  ordinal <- list(first_day_of_month = "1er")
  dates <- as.Date(c("2027-03-01", "2027-03-11", "2027-01-31", NA))
  with_localized(
    list("reports/common-basics.fr.yaml" = french,
         "reports/common.fr.yaml" = ordinal), "fr", "FR",
    function(env)
      expect_identical(env$format_date_named(dates, env$sR),
                       c("1er mars 2027", "11 mars 2027", "31 janvier 2027", NA)))
  # A language that has its dates before the rest writes the day as English does.
  with_localized(
    list("reports/common-basics.fr.yaml" = french), "fr", "FR",
    function(env)
      expect_identical(env$format_date_named(dates[1L], env$sR), "1 mars 2027"))
})

test_that("a country prints under its name in the report's language, and the list in
           the order of these names", {
  german <- list(countryNames = list(
    Austria = "\u00d6sterreich", SouthAfrica = "S\u00fcdafrika",
    NorthMacedonia = "Nordmazedonien", "T\u00fcrkiye" = "T\u00fcrkei"))
  # As an answer of DHIS2 gives them. One key has a letter beyond ASCII.
  dhis2 <- jsonlite::fromJSON(
    '["South Africa", "Austria", "Freedonia", "North Macedonia", "T\\u00fcrkiye"]')
  with_localized(
    list("reports/common.de.yaml" = german), "de", "DE", function(env) {
      expect_identical(
        env$country_names("North Macedonia", env$sR), "Nordmazedonien")
      names <- env$country_names(dhis2, env$sR)
      # A country that the string resources lack keeps the name it has in DHIS2.
      expect_setequal(names, c(unlist(german, use.names = FALSE), "Freedonia"))
      expect_identical(names, sort(names))
      # Where the translation of one country is missing, the English name stands.
      expect_identical(env$country_names("Greece", env$sR), "Greece")
    })
  with_localized(list(), "en", "GB", function(env) {
    expect_identical(
      env$country_names(dhis2, env$sR),
      c("Austria", "Freedonia", "North Macedonia", "South Africa", "T\u00fcrkiye"))
    # The list that a report's header prints.
    countries <- data.frame(name = c("South Africa", "Austria"))
    expect_identical(env$format_countries(countries), "Austria, South Africa")
  })
})
