# The shared methods block states, in both reports: what the reports of the
# birth-weight classes and gestational-age ranges keep private and what the
# edition accepts of a read-back of them, the price of comparing a department
# with patients like its own, the classes that hold no reference of their own,
# the floor of five departments under which no report appears, that the rates
# are crude and the NeoIPC Core Protocol's stratified comparison and
# standardized infection rate are not yet implemented, how a figure whose
# uncertainty cannot be estimated prints, and the two measures the surgery
# table gives. Every text stands in `reports/common.yaml` under `methods:`;
# these tests pin each text's full wording in the shared resources and, per
# report, that the methods files knit print it entire.

collapse_ws <- function(x) {
  gsub("[[:space:]]+", " ", paste(x, collapse = " "))
}

# The methods files print their text through inline R over what the setup
# left in the environment; knitting the file's own line reads what a render
# prints.
methods_text <- function(report, file) {
  src <- paste0(readLines(report_path(report, "content", file), warn = FALSE),
                collapse = "\n")
  knitr::knit(text = src, quiet = TRUE)
}

methods_files <- c("Partner-Report", "Reference-Report")

# The decided wording of each text, held once here; the resources hold it
# under `methods:`, and each report's methods file prints it entire.
expected_texts <- list(
  crude_rates = paste(
    "The rates of this edition are crude: they carry no adjustment for the",
    "differences in case mix between the departments they compare. The",
    "NeoIPC Core Protocol's stratified comparison and its standardized",
    "infection rate (version 1.2, pp. 43 and 46) are not yet implemented."),
  class_reports_protection = paste(
    "The reports of the birth-weight classes and gestational-age ranges,",
    "the overall report among them, protect this: no reader, a",
    "participating department included with its own figures subtracted, can",
    "work out from the edition's reports together a single department's",
    "events, days, or patients in a class or range, or attribute a row's",
    "events there to one department. Two limits belong to the edition:",
    "where only two departments contribute to a span of birth weights or",
    "gestational ages, either can work out from the case-mix figures how",
    "many of the other's infants fall in each bin of it, and where one",
    "alone contributes, anyone can work out how many of its infants do. In",
    "neither case can a reader tell, from the reports alone, which",
    "department it is. The overall report protects only how its own rows",
    "divide among the classes and ranges: the SSI rate's minimum cell",
    "aside, it prints its rows in every case, a row that every report of a",
    "division withholds included, flagged where the figure is small."),
  class_reports_read_back = paste(
    "Where only one or two departments contribute to a case-mix figure,",
    "the overall report's figures give that figure's counts per bin back,",
    "and a report of a range gives its patient records back as the overall",
    "sum. The edition accepts this, because no figure singles out the",
    "individual infant closer than its bin."),
  class_reference_price = paste(
    "Comparing a department with patients like its own comes at a price in",
    "statistical power: with fewer departments and patients, its intervals",
    "widen, more quartiles fail the display test, and more rows carry a",
    "flag or are withheld."),
  classes_without_report = paste(
    "The protocol's birth-weight classes below 500 g and of 1500 g or more",
    "hold too few patients for a reference of their own, so no report is",
    "published for them. A department in one of these classes compares",
    "with the overall reference."),
  report_floor_departments = paste(
    "No Reference Report is published unless at least five actively",
    "participating departments contribute patient records with a stay",
    "ending in the period to what it covers; where a report is not",
    "published, its reference dataset is not uploaded either."),
  no_interval_rule = paste(
    "Where the uncertainty of a figure cannot be estimated from the data,",
    "the figure prints without a confidence interval and its row carries a",
    "note that says so. Where a table prints no interval, the flags on",
    "small counts call the figure uncertain without reference to an",
    "interval."),
  surgical_procedures = paste(
    "The table gives the share of patients with at least one surgical",
    "procedure of the group and the operations per patient operated on, by",
    "procedure group.")
)

# Which methods file prints each text.
methods_printed_in <- list(
  "_methods-patient-population.Rmd" = c(
    "crude_rates", "class_reports_protection", "class_reports_read_back",
    "class_reference_price", "classes_without_report",
    "report_floor_departments"),
  "_methods.Rmd" = "no_interval_rule",
  "_methods-surgical-procedures.Rmd" = "surgical_procedures"
)

test_that("the shared resources hold the decided wording of every methods text here", {
  for (report in methods_files) {
    local((function() {
      leaked <- "sR"
      on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
      install_render_setup(report, "none")
      for (key in names(expected_texts)) {
        expect_identical(sR$methods[[key]], expected_texts[[key]], info = key)
      }
    })())
  }
})

test_that("both reports print every methods text entire", {
  for (report in methods_files) {
    local((function() {
      leaked <- "sR"
      on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
      install_render_setup(report, "none")
      for (file in names(methods_printed_in)) {
        out <- collapse_ws(methods_text(report, file))
        for (key in methods_printed_in[[file]]) {
          expect_match(out, expected_texts[[key]], fixed = TRUE,
                       info = paste(report, file, key))
        }
      }
      # The retired wording of the single rate per 100 patients must not
      # stand beside the two measures.
      surgery <- collapse_ws(
        methods_text(report, "_methods-surgical-procedures.Rmd"))
      expect_no_match(surgery, "calculated per 100 patients", fixed = TRUE)
    })())
  }
})

test_that("both reports' risk-factor methods name the AWaRe classification's 2025 edition", {
  for (report in methods_files) {
    local((function() {
      leaked <- "sR"
      on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
      install_render_setup(report, "none")
      out <- collapse_ws(methods_text(report, "_methods-risk-density.Rmd"))
      expect_match(
        out,
        paste("For reporting, substance-days are aggregated into the 2025",
              "WHO AWaRe categories (Access, Watch, and Reserve);",
              "combination therapy means a single patient-day may",
              "contribute substance-days to multiple categories."),
        fixed = TRUE)
      # The methods name the classification and print nothing more of it:
      # no digital object identifier, no licence terms.
      expect_no_match(out, "10.2471", fixed = TRUE)
      expect_no_match(out, "licen[cs]e|CC BY|ShareAlike|Creative Commons")
    })())
  }
})
