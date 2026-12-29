# The disclaimer the grant agreement fixes, on the Reference Report's title
# page: Article 29.5 asks for one sentence saying that the report reflects
# only the author's view and the Commission bears no responsibility for use
# of its information. It stands once on the title page of the overall report
# and of every class or range report, below the sources note where that
# prints and otherwise below the citation — and nowhere else: not in the
# Partner Report, not in the certificate, not in a footer. The sentence is
# the Reference Report's own string resource, so every edition prints it;
# the comment above the key holds what translators may and may not change.
# The sentence stands in these tests verbatim, meaning and wording alike,
# and its apostrophe follows the typography these resources use everywhere.

# The English resources and the helpers, read the way a render reads them, as
# the citation imprint tests do; the expectations compose from these same
# resources.
grant_disclaimer_sentence <- paste0(
  "This report reflects only the author\u2019s view; the Commission is not ",
  "responsible for any use that may be made of the information it contains.")

disclaimer_strings_en <- local((function() {
  old <- setwd(report_path("Reference-Report"))
  on.exit(setwd(old))
  env <- new.env(parent = parent.env(globalenv()))
  env$logDebug <- function(...) invisible(NULL)
  env$localeObj <- list(language = "en")
  source("../common/helpers.R", local = env)
  list(env = env, sR = env$get_string_resources(env$localeObj))
})())

# One region chunk of a file, through knitr's own extraction, as the citation
# imprint tests read theirs: the labelled region between the separator
# headings, evaluated in the global environment.
build_region_chunk <- function(file, label) {
  purled <- knitr::purl(file, quiet = TRUE, output = tempfile(fileext = ".R"))
  lines <- readLines(purled, warn = FALSE)
  sep <- grep("^## -{4}", lines)
  ends <- c(sep[-1L], length(lines) + 1L)
  region <- which(vapply(sep, function(i) identical(
    sub("-+$", "", trimws(sub("^## -{4}", "", lines[i]))),
    label), logical(1)))
  if (length(region) != 1L || ends[region] - 1L < sep[region] + 1L) {
    rlang::abort(paste0("`", basename(file),
                        "` holds no labelled chunk `", label,
                        "` with a body to read."))
  }
  suppressWarnings(suppressMessages(
    eval(parse(text = paste(lines[(sep[region] + 1L):(ends[region] - 1L)],
                            collapse = "\n")), envir = globalenv())))
}

# The header's dataset, as the citation imprint tests give it: the header
# prints these, and the citation composes its narrowed ranges from the same
# values.
title_page_dR <- function() {
  list(creationTimestamp = "2019-05-01 09:00:00",
       dataUpToTimestamp = "2019-05-01 08:00:00",
       effectiveAnalysisPeriod = "06.01.2024 - 29.11.2024",
       effectiveAnalysisPeriodFootnote = "footnote",
       selectedSurveillanceEnds = "05.09.2024",
       countriesList = "Germany",
       birthweightFilter = "from 2000 g",
       gestationalAgeFilter = "from 32+0")
}

# One title-page case: the harness's setup, the case's citation parameters,
# the Licence and citation chunk through them, and the header chunk's printed
# lines back. `third_party` stands for the flags of the sources section's three
# parts, which decide whether the reproduction note prints.
run_title_page_case <- function(citation = list(), third_party = TRUE) {
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup("Reference-Report", "none")
  show_infectious_agent_sources <<- third_party
  show_antibiotic_sources <<- third_party
  show_ichi_source <<- third_party
  show_world_bank_source <<- third_party
  sR$decimal_mark <<- table_decimal_mark(locale_gt)
  params <<- citation
  reference_data <<- list(metadata = list(
    dataset_options = list(),
    effective_analysis_period = list(from = as.Date("2024-01-06"),
                                     to = as.Date("2024-11-29")),
    countries = data.frame(name = "Germany", stringsAsFactors = FALSE)))
  dR <<- title_page_dR()
  build_region_chunk(report_path("Reference-Report", "_setup.qmd"),
                     "Licence and citation")
  capture.output(build_region_chunk(report_path("Reference-Report",
                                                "_header.qmd"),
                                     "Create header as definition list"))
}

test_that("the report's own resources hold the sentence the agreement fixes", {
  expect_identical(disclaimer_strings_en$sR$headerList$grantDisclaimer,
                   grant_disclaimer_sentence)
})

test_that("the string carries a translators' comment naming the agreement", {
  lines <- readLines(report_path("Reference-Report", "content", "_sR.yaml"),
                     warn = FALSE)
  key <- grep("^  grantDisclaimer:", lines)
  expect_length(key, 1L)
  above <- lines[seq(max(1L, key - 5L), key - 1L)]
  expect_true(any(grepl("# Translators:", above, fixed = TRUE)))
  expect_true(any(grepl("29.5", above, fixed = TRUE)))
})

test_that("the title page prints the sentence once, last, under the note", {
  out <- run_title_page_case(
    list(citationTitle = "NeoIPC Surveillance Report 2024",
         citationDoi = "10.1234/neoipc.2024"))
  hits <- which(out == grant_disclaimer_sentence)
  expect_identical(length(hits), 1L)
  note <- disclaimer_strings_en$env$interpolate_translation(
    disclaimer_strings_en$sR$headerList$thirdPartyTermsNote,
    section = disclaimer_strings_en$sR$headings$sources_and_attributions)
  note_row <- which(grepl(note, out, fixed = TRUE))
  expect_identical(length(note_row), 1L)
  expect_lt(note_row, hits)
  expect_identical(hits, length(out))
})

test_that("the sentence stands under the citation too where no note prints", {
  out <- run_title_page_case(
    list(citationTitle = "NeoIPC Surveillance Report 2024"),
    third_party = FALSE)
  hits <- which(out == grant_disclaimer_sentence)
  expect_identical(length(hits), 1L)
  term <- disclaimer_strings_en$env$term_label(
    disclaimer_strings_en$sR$headerList$citeAs, disclaimer_strings_en$sR)
  cite_row <- which(out == term)
  expect_identical(length(cite_row), 1L)
  expect_lt(cite_row, hits)
  expect_identical(hits, length(out))
})

# The whole reports, knitted as a build knits them, and the lines their
# readers get.
printed_times <- function(knitted, text) {
  sum(visible_lines(knitted) == text)
}

test_that("the overall report prints the sentence once, and so does a class's", {
  overall <- knit_reference_report(fixture_reference_dataset())
  expect_null(overall$message)
  expect_identical(printed_times(overall, grant_disclaimer_sentence), 1L)
  class_report <- knit_reference_report(fixture_class_edition(),
                                        preset = "class-range-edition")
  expect_null(class_report$message)
  expect_identical(printed_times(class_report, grant_disclaimer_sentence), 1L)
})

test_that("the Partner Report prints the sentence nowhere", {
  partner <- knit_partner_report(fixture_calc_benchmark_dataset())
  expect_null(partner$message)
  expect_identical(printed_times(partner, grant_disclaimer_sentence), 0L)
})

test_that("the sentence is a string of the Reference Report alone", {
  own <- list.files(report_path(), "^_sR[.]yaml$", recursive = TRUE)
  own <- own[basename(dirname(own)) == "content"]
  files <- c(own, "common.yaml", "common-basics.yaml")
  holds <- vapply(files, function(file) {
    strings <- unlist(yaml::read_yaml(report_path(file)))
    any(grepl("the Commission is not responsible", strings, fixed = TRUE))
  }, logical(1))
  expect_gt(length(own), 4L)
  expect_identical(files[holds], "Reference-Report/content/_sR.yaml")
})
