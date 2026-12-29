# In every language the tables print their figures at the string resources'
# group mark from five digits and no mark at four, as the text formats them,
# and at the language's own decimal mark; a limit of the merged interval takes
# the marks of the figure beside it. A number and its unit stand one narrow
# no-break space apart.

if (!requireNamespace("gt", quietly = TRUE)) {
  rlang::abort("gt is required to build the Partner tables these tests read")
}

thin_mark <- "\u202F"

# The languages stand for the ways in which gt would mark a long number if it
# were told the locale: with a comma, a dot, or a no-break space, from four
# digits (German) or from five (Spanish, Estonian).
decimal_marks <- c(en = ".", de = ",", uk = ",", et = ",", es = ",")

# The device table carries the shape the benchmark join hands the Partner
# Report; its first row's own figures stand large enough to cross the
# grouping's border, the second's print bare under the stored no-interval
# flag, and the reference keeps its open upper quartile.
device_table <- function() {
  tibble::tibble(
    dev = c("cvc", "pvc", "inv"),
    n_own = c(30000L, 1234L, 60L),
    pooled_own = c(50531.3, 9999.5, 2.0),
    ci_lower_own = c(1234.5, NA_real_, 1.4),
    ci_upper_own = c(60000.7, NA_real_, 2.8),
    n_ref = c(90000L, 40L, 200L),
    pooled_ref = c(3.5, 1.2, 2.4),
    ci_lower_ref = c(3.0, 0.6, 1.9),
    ci_upper_ref = c(4.1, 2.2, 3.0),
    q1_ref = c(2.8, 0.8, 1.6),
    q2_ref = c(3.4, 1.1, 2.3),
    q3_ref = c(4.2, 1.8, 3.1),
    q1_ci_lower_ref = c(2.2, 0.4, 1.1),
    q1_ci_upper_ref = c(3.3, 1.2, 2.0),
    q2_ci_lower_ref = c(2.8, 0.7, 1.8),
    q2_ci_upper_ref = c(4.0, 1.6, 2.8),
    q3_ci_lower_ref = c(3.5, 1.2, 2.4),
    q3_ci_upper_ref = c(NA_real_, 2.6, 4.0),
    q3_ci_upper_open_ref = c(TRUE, FALSE, FALSE)) |>
    cbind(flag_cols(list(sparse_data = c(FALSE, FALSE, TRUE),
                         no_interval = c(FALSE, TRUE, FALSE)), 3L))
}

test_that("the Partner device table prints one group mark in every language, and the language's decimal mark", {
  for (language in names(decimal_marks)) {
    local({
      before <- ls(globalenv())
      withr::defer(rm(list = setdiff(ls(globalenv()), before),
                      envir = globalenv()))
      install_render_setup("Partner-Report", "all")
      locale_gt <<- language
      sR$decimal_mark <<- table_decimal_mark(locale_gt)
      benchmark_data <<- c(
        list(dev_ass_incidence_density_rate_table = device_table()),
        list(dataset_names = c("own", "ref"), sparse_threshold = 16))
      setup_definition("Partner-Report", "sparse_threshold")
      tbl <- build_table_chunk("Partner-Report",
                               "tbl-device-associated-incidence-density-rates")
      mark <- decimal_marks[[language]]
      # gt extracts the cells without footnote marks, so the texts compare as
      # the page prints them.
      rates <- body_cells(tbl, header_en$rate)
      expect_identical(
        rates[[1]],
        paste0("50", thin_mark, "531", mark, "3 (1234", mark, "5\u201360",
               thin_mark, "000", mark, "7)"),
        info = language)
      expect_identical(rates[[2]], paste0("9999", mark, "5"), info = language)
      counts <- body_cells(tbl, sR$table_headers$count)
      expect_identical(counts[[1]], paste0("30", thin_mark, "000"),
                       info = language)
      expect_identical(counts[[2]], "1234", info = language)
    })
  }
})

test_that("format_ci_number takes both marks from the string resources", {
  source(report_path("common", "interval-flags.R"), local = TRUE)
  marks <- function(decimal_mark)
    list(decimal_mark = decimal_mark, digit_group_separator = thin_mark)
  # 999.96 rounds to 1000.0, four digits that stand together.
  limits <- c(999.96, 1234.5, 9999.5, 12345.6)
  expect_identical(
    format_ci_number(limits, marks(".")),
    c("1000.0", "1234.5", "9999.5", paste0("12", thin_mark, "345.6")))
  expect_identical(
    format_ci_number(limits, marks(",")),
    c("1000,0", "1234,5", "9999,5", paste0("12", thin_mark, "345,6")))
})

# Each call that formats a table's figures. gt puts a locale's own marks and
# grouping over those a call names, whether the locale stands in the call, in
# the table's own `gt()`, or in gt's option, and a call without the group mark,
# the grouping from five digits, or, with decimals, the decimal mark prints
# gt's own. So every call names what it prints, and no locale stands anywhere.
test_that("no table of the two reports hands gt a locale, and each names its marks", {
  formatters <- c("fmt_number", "fmt_integer", "fmt_percent", "vec_fmt_number",
                  "gt")
  files <- c(
    list.files(report_path("Partner-Report"), "\\.(R|qmd)$", recursive = TRUE,
               full.names = TRUE),
    list.files(report_path("Reference-Report"), "\\.(R|qmd)$",
               recursive = TRUE, full.names = TRUE),
    report_path("common", "helpers.R"),
    report_path("common", "interval-flags.R"))
  calls_in <- function(x) {
    if (!is.recursive(x)) return(list())
    name <- if (is.call(x)) x[[1]] else NULL
    if (is.call(name)) name <- name[[length(name)]]
    c(if (is.symbol(name) && as.character(name) %in% formatters) list(x),
      unlist(lapply(as.list(x), calls_in), recursive = FALSE))
  }
  # The code of every chunk, whether the render evaluates it or not.
  code_of <- function(file) {
    lines <- readLines(file, encoding = "UTF-8", warn = FALSE)
    if (!grepl("qmd$", file)) return(lines)
    inside <- FALSE
    keep <- logical(length(lines))
    for (i in seq_along(lines)) {
      if (inside && grepl("^\\s*```\\s*$", lines[i])) inside <- FALSE
      keep[i] <- inside
      if (grepl("^\\s*```\\{r", lines[i])) inside <- TRUE
    }
    # A reference to another chunk (`<<label>>`) is knitr's, and that chunk
    # stands in a file of its own.
    lines[keep & !grepl("^<<.*>>$", lines)]
  }
  found <- 0L
  for (file in files) {
    code <- parse(text = code_of(file), keep.source = FALSE, encoding = "UTF-8")
    expect_false(any(grepl("gt.locale", unlist(lapply(code, deparse)),
                           fixed = TRUE)), info = file)
    for (call in calls_in(as.list(code))) {
      # The one call that reads the language's decimal mark out of gt.
      if (identical(call$locale, quote(gt_locale))) next
      shown <- paste(basename(file), paste(deparse(call), collapse = " "))
      expect_null(call$locale, info = shown)
      name <- as.character(
        if (is.call(call[[1]])) call[[1]][[3]] else call[[1]])
      if (name == "gt") next
      found <- found + 1L
      expect_false(is.null(call$sep_mark), info = shown)
      expect_identical(call$min_sep_threshold, 2, info = shown)
      if (name != "fmt_integer")
        expect_false(is.null(call$dec_mark), info = shown)
    }
  }
  # Two calls for each of the 26 rate tables, the two counts of the
  # validation tables, and the interval's own.
  expect_gte(found, 55L)
})

test_that("a number and the symbol of its unit stand one narrow no-break space apart", {
  sR <- yaml::read_yaml(report_path("common.yaml"))
  expect_identical(sR$unit_separator, thin_mark)
  expect_identical(sR$digit_group_separator, thin_mark)
  texts <- c(
    list.files(report_path(), "\\.yaml$", full.names = TRUE),
    unlist(lapply(
      c("Partner-Report", "Reference-Report", "Partner-Certificate",
        "Patient-Data-Report"),
      function(report) list.files(report_path(report, "content"),
                                  "\\.(yaml|Rmd|qmd)$", full.names = TRUE))))
  expect_gt(length(texts), 5L)
  for (file in texts) {
    lines <- readLines(file, encoding = "UTF-8", warn = FALSE)
    lines <- lines[!grepl("^\\s*#", lines)]
    wide <- grep("[0-9}][ \u00a0](g|kg|mg|cm|mm|m[lL]|\u00b0C)(?![[:alnum:]_])",
                 lines, perl = TRUE, value = TRUE)
    expect_identical(wide, character(0), info = file)
  }
})
