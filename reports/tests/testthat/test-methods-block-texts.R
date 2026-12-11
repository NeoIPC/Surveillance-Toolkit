# The shared methods block states, in both reports: what the reports of the
# birth-weight classes and gestational-age ranges keep private and what the
# edition accepts of a read-back of them, the price of comparing a department
# with patients like its own, the classes that hold no reference of their own,
# the floor of five departments under which no report appears, that the rates
# are crude and the NeoIPC Core Protocol's stratified comparison and
# standardized infection rate are not yet implemented, how a figure whose
# uncertainty cannot be estimated prints, and the two measures the surgery
# table gives. Every text stands in `reports/common.yaml` under `methods:`,
# and the reports' own content files print it; these tests pin the keys and
# what each report's methods files knit from them.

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

test_that("the methods block holds the case-mix and measure keys", {
  for (report in methods_files) {
    local((function() {
      leaked <- "sR"
      on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
      install_render_setup(report, "none")
      for (key in c("crude_rates", "class_reports_protection",
                    "class_reports_read_back", "class_reference_price",
                    "classes_without_report", "report_floor_departments",
                    "no_interval_rule")) {
        expect_true(is.character(sR$methods[[key]]), info = key)
        expect_true(nchar(trimws(sR$methods[[key]])) > 0L, info = key)
      }
    })())
  }
})

test_that("both reports' case-mix methods state the protection, the read-back, the price, the classes without a report, the floor, and the crude rates", {
  for (report in methods_files) {
    local((function() {
      leaked <- c("sR")
      on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
      install_render_setup(report, "none")
      out <- collapse_ws(methods_text(report, "_methods-patient-population.Rmd"))
      expect_match(
        out,
        "protect this: no reader, a participating department included with its ",
        fixed = TRUE)
      expect_match(
        out,
        "The edition accepts this, because no figure singles out the individual ",
        fixed = TRUE)
      expect_match(
        out, "comes at a price in statistical power", fixed = TRUE)
      expect_match(
        out,
        "The protocol's birth-weight classes below 500 g and of 1500 g or more ",
        fixed = TRUE)
      expect_match(
        out,
        "No Reference Report is published unless at least five actively ",
        fixed = TRUE)
      expect_match(
        out, "The rates of this edition are crude", fixed = TRUE)
      expect_match(
        out,
        "stratified comparison and its standardized infection rate (version 1.2, ",
        fixed = TRUE)
      expect_match(
        out, "pp. 43 and 46) are not yet implemented", fixed = TRUE)
    })())
  }
})

test_that("both reports' surgery methods give the table's two measures", {
  for (report in methods_files) {
    local((function() {
      leaked <- "sR"
      on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
      install_render_setup(report, "none")
      out <- collapse_ws(
        methods_text(report, "_methods-surgical-procedures.Rmd"))
      expect_match(
        out,
        "the share of patients with at least one surgical procedure of the group",
        fixed = TRUE)
      expect_match(
        out,
        "the operations per patient operated on, by procedure group",
        fixed = TRUE)
      # The retired wording of the single rate per 100 patients must not
      # stand beside the two measures.
      expect_no_match(out, "calculated per 100 patients", fixed = TRUE)
    })())
  }
})

test_that("both reports' methods describe the figure whose uncertainty cannot be estimated", {
  for (report in methods_files) {
    local((function() {
      leaked <- "sR"
      on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
      install_render_setup(report, "none")
      out <- collapse_ws(methods_text(report, "_methods.Rmd"))
      expect_match(
        out, "Where the uncertainty of a figure cannot be estimated from the ",
        fixed = TRUE)
      expect_match(
        out,
        "the flags on small counts call the figure uncertain without reference ",
        fixed = TRUE)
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
      expect_match(out, "aggregated into the 2025 WHO AWaRe categories",
                   fixed = TRUE)
      # The methods name the classification and print nothing more of it:
      # no digital object identifier, no licence terms.
      expect_no_match(out, "10.2471", fixed = TRUE)
      expect_no_match(out, "licen[cs]e|CC BY|ShareAlike|Creative Commons")
    })())
  }
})
