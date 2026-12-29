# The Reference Report's citation: the page-1 imprint's citation row, set in
# the AMA Manual of Style's form — no period after the DOI, the year of
# publication the build names (without one, that of the analysis period's end, or
# the current year where the dataset names no end), the
# narrowed ranges after the title in the header's own words, the edition label
# there in the overall edition — and the citation left out when the build
# handed in no usable title, a title, DOI, or edition label that is not one
# string refused as a mangled -P value. The citation's assembly sits in a
# chunk of `_setup.qmd` whose value is assigned inside an `if`, so the
# harness's reader of one top-level assignment reads only the `NULL` line;
# these cases evaluate the chunk's region as the render evaluates it, then the
# header chunk that prints the imprint, so the row order is observed rather
# than restated.

# The English resources and the helpers, read the way a render reads them, as
# the header tests do; the expectations compose from these same resources.
citation_strings_en <- local((function() {
  old <- setwd(report_path("Reference-Report"))
  on.exit(setwd(old))
  env <- new.env(parent = parent.env(globalenv()))
  env$logDebug <- function(...) invisible(NULL)
  env$localeObj <- list(language = "en")
  source("../common/helpers.R", local = env)
  list(env = env, sR = env$get_string_resources(env$localeObj))
})())

# One region chunk of a file, through knitr's own extraction, as
# `build_header_chunk` does in the header tests: the labelled region between
# the separator headings, evaluated in the global environment.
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

# The imprint's own dataset for one case: the options the citation reads for
# its narrowed ranges and the analysis period for its year, and the `dR` the
# header prints — the citation's range words are these same strings, which is
# the property one case pins by comparing the two printed lines. The creation
# stamp stands in a year that is neither the analysis period's nor the run's,
# so the year-fallback case tells the current date's year apart from an
# implementation that fell back to the creation stamp instead.
citation_dR <- function() {
  list(creationTimestamp = "2019-05-01 09:00:00",
       dataUpToTimestamp = "2019-05-01 08:00:00",
       effectiveAnalysisPeriod = "06.01.2024 - 29.11.2024",
       effectiveAnalysisPeriodFootnote = "footnote",
       selectedSurveillanceEnds = "05.09.2024",
       countriesList = "Germany",
       birthweightFilter = "from 2000 g",
       gestationalAgeFilter = "from 32+0")
}

# One citation case: the harness's setup, the case's globals, the Licence and
# citation chunk through them, and the header chunk's printed lines back.
run_citation_case <- function(citation = list(), narrowed = FALSE,
                              period_end = as.Date("2024-11-29")) {
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup("Reference-Report", "none")
  # The header prints the third-party reproduction note under the closing
  # sources section's two half-flags, and the chunk refuses the render on a
  # missing flag; this extraction has no `_setup.qmd` before it to compute
  # them. Both are set here, so the note prints as it does for any report
  # whose tables print — these cases assert the imprint's lines, not the
  # note. The name sweep on exit takes them out with the other globals.
  show_infectious_agent_sources <<- TRUE
  show_antibiotic_sources <<- TRUE
  sR$decimal_mark <<- table_decimal_mark(locale_gt)
  params <<- citation
  reference_data <<- list(metadata = list(
    dataset_options = if (narrowed) {
      list(birth_weight_from = 2000, birth_weight_to = NULL,
           gestational_age_from = 32, gestational_age_to = NULL)
    } else {
      list()
    },
    effective_analysis_period = if (is.null(period_end)) {
      list(from = as.Date("2024-01-06"))
    } else {
      list(from = as.Date("2024-01-06"), to = period_end)
    },
    countries = data.frame(name = "Germany", stringsAsFactors = FALSE)))
  dR <<- citation_dR()
  build_region_chunk(report_path("Reference-Report", "_setup.qmd"),
                     "Licence and citation")
  capture.output(build_region_chunk(report_path("Reference-Report",
                                               "_header.qmd"),
                                    "Create header as definition list"))
}

citation_title <- "NeoIPC Surveillance Report 2024"
citation_doi <- "10.1234/neoipc.2024"

test_that("a narrowed dataset with a DOI cites the report in AMA form", {
  out <- run_citation_case(list(citationTitle = citation_title,
                                citationDoi = citation_doi),
                           narrowed = TRUE)
  sR <- citation_strings_en$sR
  expected <- paste0(
    ":   NeoIPC Surveillance Network. *", citation_title, ": ",
    citation_dR()$birthweightFilter, sR$headerList$and,
    citation_dR()$gestationalAgeFilter,
    "*. Charité – Universitätsmedizin Berlin; 2024. doi:", citation_doi)
  hits <- which(out == expected)
  expect_identical(length(hits), 1L)
  # The range words are the header's own: the citation holds the very value
  # the header prints on the birth-weight filter line.
  expect_true(any(out == paste0(":   ", citation_dR()$birthweightFilter)))
  label_row <- which(out == citation_strings_en$env$term_label(
    sR$headerList$citeAs, sR))
  expect_identical(length(label_row), 1L)
  expect_identical(out[[label_row + 2L]], expected)
})

test_that("the citation row stands after the copyright row and before the note", {
  out <- run_citation_case(list(citationTitle = citation_title,
                                citationDoi = citation_doi),
                           narrowed = TRUE)
  sR <- citation_strings_en$sR
  term <- function(name) citation_strings_en$env$term_label(sR$headerList[[name]], sR)
  licence <- which(out == term("licenceLabel"))
  holder <- which(out == term("copyrightHolderLabel"))
  cite <- which(out == term("citeAs"))
  note <- which(grepl(citation_strings_en$env$interpolate_translation(
    sR$headerList$thirdPartyTermsNote,
    section = sR$headings$sources_and_attributions), out, fixed = TRUE))
  expect_identical(length(licence), 1L)
  expect_identical(length(holder), 1L)
  expect_identical(length(cite), 1L)
  expect_identical(length(note), 1L)
  expect_lt(licence, holder)
  expect_lt(holder, cite)
  expect_lt(cite, note)
  # The holder names the institution, since the network is no legal entity.
  expect_identical(out[[holder + 2L]], paste0(
    ":   © The NeoIPC Surveillance Network at ",
    "Charité – Universitätsmedizin Berlin"))
})

test_that("the narrowed ranges follow the dataset's options, not the printed filter", {
  # The dataset options call this edition overall while the fixture's filter
  # strings stay narrowed; no render can print that pair, and that is the
  # point — it is the one input that separates a citation reading the options
  # from one reading the header's filter words. An implementation that inferred
  # the narrowing from the printed strings would carry ranges into this
  # citation and go red here.
  out <- run_citation_case(list(citationTitle = citation_title,
                                citationDoi = citation_doi))
  expected <- paste0(":   NeoIPC Surveillance Network. *", citation_title,
                     "*. Charité – Universitätsmedizin Berlin; 2024. doi:",
                     citation_doi)
  expect_identical(sum(out == expected), 1L)
})

test_that("a citation without a DOI ends at the year's period", {
  out <- run_citation_case(list(citationTitle = citation_title),
                           narrowed = TRUE)
  expected <- paste0(":   NeoIPC Surveillance Network. *", citation_title,
                     ": ", citation_dR()$birthweightFilter,
                     citation_strings_en$sR$headerList$and,
                     citation_dR()$gestationalAgeFilter,
                     "*. Charité – Universitätsmedizin Berlin; 2024.")
  expect_identical(sum(out == expected), 1L)
  expect_false(any(grepl("doi:", out, fixed = TRUE)))
})

test_that("the citation falls back to the current year without a period end", {
  out <- run_citation_case(list(citationTitle = citation_title,
                                citationDoi = citation_doi),
                           period_end = NULL)
  expected <- paste0(":   NeoIPC Surveillance Network. *", citation_title,
                     "*. Charité – Universitätsmedizin Berlin; ",
                     format(Sys.Date(), "%Y"), ". doi:", citation_doi)
  expect_identical(sum(out == expected), 1L)
})

test_that("the citation prints the year of publication that the build names", {
  # The analysis period ends in 2024 and the edition appears in January 2025. A
  # number arrives from Quarto as an integer or a double, and both print alike.
  for (year in list(2025L, 2025)) {
    out <- run_citation_case(list(citationTitle = citation_title,
                                  citationDoi = citation_doi,
                                  citationEdition = "January 2025",
                                  citationYear = year))
    expected <- paste0(":   NeoIPC Surveillance Network. *", citation_title,
                       ": January 2025*. Charité – Universitätsmedizin Berlin; 2025. doi:",
                       citation_doi)
    expect_identical(sum(out == expected), 1L)
  }
  # A class or range prints no label, so the year alone dates its citation.
  out <- run_citation_case(list(citationTitle = citation_title,
                                citationYear = 2025L),
                           narrowed = TRUE)
  expect_identical(
    sum(endsWith(out, "*. Charité – Universitätsmedizin Berlin; 2025.")), 1L)
  # The year in which the period ends is a year of publication like any other.
  out <- run_citation_case(list(citationTitle = citation_title,
                                citationYear = 2024L))
  expect_identical(
    sum(endsWith(out, "*. Charité – Universitätsmedizin Berlin; 2024.")), 1L)
  # A dataset without a period end has nothing to hold the year against.
  out <- run_citation_case(list(citationTitle = citation_title,
                                citationYear = 2023L),
                           period_end = NULL)
  expect_identical(
    sum(endsWith(out, "*. Charité – Universitätsmedizin Berlin; 2023.")), 1L)
})

test_that("a year that cannot be the year of publication is refused, naming the value", {
  for (year in list(2023L, 2024.5, NA_integer_, "2025", c(2025L, 2026L))) {
    err <- expect_error(
      run_citation_case(list(citationTitle = citation_title,
                             citationYear = year)),
      class = "neoipcr_citation_year_refused")
    msg <- conditionMessage(err)
    expect_match(msg, "citationYear", fixed = TRUE)
    expect_match(msg, "2024-11-29", fixed = TRUE)
    expect_match(msg, trimws(utils::capture.output(str(year))), fixed = TRUE)
  }
})

test_that("no title from the build leaves the citation out of the imprint", {
  out <- run_citation_case(list())
  sR <- citation_strings_en$sR
  expect_false(any(out == citation_strings_en$env$term_label(
    sR$headerList$citeAs, sR)))
  expect_false(any(grepl("NeoIPC Surveillance Network.", out, fixed = TRUE)))
})

test_that("a title that is not one string is refused, naming the value", {
  # A Quarto -P value is YAML-parsed, so a translated title containing ": "
  # arrives as a mapping rather than one string; the builder hands string values
  # as single-quoted YAML scalars so this cannot reach a real render, and what
  # arrives here anyway is a mangled value the render must refuse, not one it
  # prints around.
  err <- expect_error(
    run_citation_case(list(citationTitle = c(citation_title, "second"),
                           citationDoi = citation_doi)),
    class = "neoipcr_citation_param_not_a_string")
  msg <- conditionMessage(err)
  expect_match(msg, "citationTitle", fixed = TRUE,
               label = "the refusal names the parameter it refuses")
  expect_match(msg, '"second"', fixed = TRUE,
               label = "the refusal prints what arrived")
  err <- expect_error(
    run_citation_case(list(citationTitle = list(a = citation_title),
                           citationDoi = citation_doi)),
    class = "neoipcr_citation_param_not_a_string")
  expect_match(conditionMessage(err), "List of 1", fixed = TRUE,
               label = "the refusal prints the mapping that arrived")
  err <- expect_error(
    run_citation_case(list(citationTitle = NA_character_,
                           citationDoi = citation_doi)),
    class = "neoipcr_citation_param_not_a_string")
  expect_match(conditionMessage(err), " chr NA", fixed = TRUE,
               label = "the refusal prints the character NA that arrived")
})

test_that("a DOI that is not one string is refused, and an empty one reads as no DOI", {
  # The DOI carries the same guard as the title: a mapping or a bracketed list
  # is a mangled value and the render refuses it, while an empty string is the
  # deliberate absence of a DOI and prints the very imprint the absent DOI
  # prints.
  baseline <- run_citation_case(list(citationTitle = citation_title),
                                narrowed = TRUE)
  expect_error(
    run_citation_case(list(citationTitle = citation_title,
                           citationDoi = c(citation_doi, "second")),
                      narrowed = TRUE),
    class = "neoipcr_citation_param_not_a_string")
  expect_error(
    run_citation_case(list(citationTitle = citation_title,
                           citationDoi = list(a = citation_doi)),
                      narrowed = TRUE),
    class = "neoipcr_citation_param_not_a_string")
  out_empty <- run_citation_case(list(citationTitle = citation_title,
                                       citationDoi = ""),
                                  narrowed = TRUE)
  expect_identical(out_empty, baseline)
})

test_that("an edition label that is not one string is refused, naming the value", {
  # The edition label reaches the same guard as the title and the DOI, so a
  # bracketed list, a mapping, or an NA (which nzchar lets through) is a
  # mangled value the render refuses rather than prints around.
  err <- expect_error(
    run_citation_case(list(citationTitle = citation_title,
                           citationDoi = citation_doi,
                           citationEdition = c("December 2026", "second"))),
    class = "neoipcr_citation_param_not_a_string")
  msg <- conditionMessage(err)
  expect_match(msg, "citationEdition", fixed = TRUE,
               label = "the refusal names the parameter it refuses")
  expect_match(msg, '"second"', fixed = TRUE,
               label = "the refusal prints what arrived")
  err <- expect_error(
    run_citation_case(list(citationTitle = citation_title,
                           citationDoi = citation_doi,
                           citationEdition = list(a = "December 2026"))),
    class = "neoipcr_citation_param_not_a_string")
  expect_match(conditionMessage(err), "List of 1", fixed = TRUE,
               label = "the refusal prints the mapping that arrived")
  err <- expect_error(
    run_citation_case(list(citationTitle = citation_title,
                           citationDoi = citation_doi,
                           citationEdition = NA_character_)),
    class = "neoipcr_citation_param_not_a_string")
  expect_match(conditionMessage(err), " chr NA", fixed = TRUE,
               label = "the refusal prints the character NA that arrived")
})

test_that("a title carrying a colon and a DOI carrying a space-hash print whole in the citation", {
  # The render's side of the quoting the builder applies: Format-QmdParamValue
  # hands each -P string value as a single-quoted YAML scalar so Quarto's YAML
  # parse hands back one string (pinned by the builder tests' ConvertFrom-Yaml
  # cases). Given that one string, the citation prints a
  # title holding a colon and a space and a DOI holding " #" whole.
  out <- run_citation_case(
    list(citationTitle = "NeoIPC Surveillance Report: high-risk neonates",
         citationDoi = "10.5281/neoipc.2026 #41"))
  expected <- paste0(":   NeoIPC Surveillance Network. *",
                     "NeoIPC Surveillance Report: high-risk neonates",
                     "*. Charité – Universitätsmedizin Berlin; 2024. doi:",
                     "10.5281/neoipc.2026 #41")
  expect_identical(sum(out == expected), 1L)
})

test_that("the overall edition's citation carries its edition label", {
  # The build knows the edition and hands the label it gives the citation; the
  # overall edition's citation reads "<title>: <edition label>" with the DOI
  # behind the year.
  out <- run_citation_case(list(citationTitle = citation_title,
                                citationDoi = citation_doi,
                                citationEdition = "December 2026"))
  expected <- paste0(":   NeoIPC Surveillance Network. *", citation_title,
                     ": December 2026*. Charité – Universitätsmedizin Berlin; 2024. doi:",
                     citation_doi)
  expect_identical(sum(out == expected), 1L)
})

test_that("a whitespace-only title, DOI, or edition label stands as absent", {
  # A value of nothing but spaces prints nothing; standing it beside the real
  # values would hang a dangling ": " edition label or "doi:" clause off the
  # citation, so the guard treats it as the empty value it stands for.
  out <- run_citation_case(list(citationTitle = citation_title,
                                citationDoi = citation_doi,
                                citationEdition = " "))
  expected <- paste0(":   NeoIPC Surveillance Network. *", citation_title,
                     "*. Charité – Universitätsmedizin Berlin; 2024. doi:",
                     citation_doi)
  expect_identical(sum(out == expected), 1L,
                   label = "a blank edition label stands where none was given")
  out <- run_citation_case(list(citationTitle = citation_title,
                                citationDoi = " "))
  expect_identical(sum(out == paste0(":   NeoIPC Surveillance Network. *",
                                     citation_title,
                                     "*. Charité – Universitätsmedizin Berlin; 2024.")),
                   1L,
                   label = "a blank DOI leaves the citation at the year")
  out <- run_citation_case(list(citationTitle = " ",
                                citationDoi = citation_doi))
  sR <- citation_strings_en$sR
  expect_false(any(out == citation_strings_en$env$term_label(
    sR$headerList$citeAs, sR)),
    label = "a blank title keeps the citation out of the header")
})

test_that("a narrowed edition keeps its ranges where the edition label would stand", {
  # The narrowed ranges already stand after the title in a narrowed edition;
  # the label joins the citation only in the overall edition.
  out <- run_citation_case(list(citationTitle = citation_title,
                                citationDoi = citation_doi,
                                citationEdition = "December 2026"),
                           narrowed = TRUE)
  expected <- paste0(
    ":   NeoIPC Surveillance Network. *", citation_title, ": ",
    citation_dR()$birthweightFilter, citation_strings_en$sR$headerList$and,
    citation_dR()$gestationalAgeFilter,
    "*. Charité – Universitätsmedizin Berlin; 2024. doi:", citation_doi)
  expect_identical(sum(out == expected), 1L)
})

test_that("an empty title is the deliberate absence of a title, and the citation stays out", {
  out <- run_citation_case(list(citationTitle = "",
                                citationDoi = citation_doi),
                           narrowed = TRUE)
  sR <- citation_strings_en$sR
  expect_false(any(out == citation_strings_en$env$term_label(
    sR$headerList$citeAs, sR)))
})
