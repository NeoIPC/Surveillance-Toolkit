# The selected surveillance-end dates the build passed: a row after the
# effective analysis period in both reports' title tables — the Partner
# Report's own and reference columns, in its list and its `gt` form, and
# the Reference Report's list. The effective period's footnote is the
# plain one, and the edition one for a dataset whose record says its
# period is the span of a whole-range import — the report then presents
# one class or range of that import's patients. The stored bounds are no
# sign of it: an import narrowed at the source carries the very options
# an edition stores, so only neoipcr's record decides. These tests pin
# both texts, the bounds-without-record case included, through the
# renders and the shared builder. The tests drive the
# header chunks as the render evaluates them, with `dR` built by the
# shared builder the setups call, and the builder itself over the shapes
# a selection arrives in.

# The English resources and the helpers, read the way a render reads
# them, as `header_en` does for the table headers; the tests build their
# expectations from the same resources the reports do, and a literal pin
# here fails when a resource's English drifts unnoticed.
strings_en <- local((function() {
  old <- setwd(report_path("Reference-Report"))
  on.exit(setwd(old))
  env <- new.env(parent = parent.env(globalenv()))
  env$logDebug <- function(...) invisible(NULL)
  env$localeObj <- list(language = "en")
  source("../common/helpers.R", local = env)
  list(env = env, sR = env$get_string_resources(env$localeObj))
})())

# The same for the Partner Report, whose own `_sR.yaml` carries the
# effective period's footnote with the trailing newline its folded YAML
# block keeps; comparisons against that report's render read it there.
partner_strings_en <- local((function() {
  old <- setwd(report_path("Partner-Report"))
  on.exit(setwd(old))
  env <- new.env(parent = parent.env(globalenv()))
  env$logDebug <- function(...) invisible(NULL)
  env$localeObj <- list(language = "en")
  source("../common/helpers.R", local = env)
  list(env = env, sR = env$get_string_resources(env$localeObj))
})())

# One hand-built dataset metadata in the shape `unserializeJSON` leaves
# it: Dates as Dates, options as the list `serializable_dataset_options`
# wrote. Every bound stands open unless the case names it. The
# `whole_range_import` argument carries neoipcr's record of the period
# being a whole-range import's span: left NULL it is absent, as on any
# dataset calculated from its own patients alone.
dataset_metadata <- function(surveillance_end_from = NULL,
                             surveillance_end_to = NULL,
                             birth_weight_from = NULL,
                             birth_weight_to = NULL,
                             gestational_age_from = NULL,
                             gestational_age_to = NULL,
                             whole_range_import = NULL) {
  metadata <- list(
    data_up_to = as.POSIXct("2026-12-01 08:00:00", tz = "UTC"),
    effective_analysis_period = list(from = as.Date("2024-01-06"),
                                     to = as.Date("2024-11-29")),
    countries = data.frame(name = "Germany", stringsAsFactors = FALSE),
    calculated = as.POSIXct("2026-12-01 08:00:00", tz = "UTC"),
    dataset_options = list(
      surveillance_end_from = surveillance_end_from,
      surveillance_end_to = surveillance_end_to,
      birth_weight_from = birth_weight_from,
      birth_weight_to = birth_weight_to,
      gestational_age_from = gestational_age_from,
      gestational_age_to = gestational_age_to
    )
  )
  if (!is.null(whole_range_import)) {
    metadata$effective_analysis_period_is_whole_range_import <- whole_range_import
  }
  metadata
}

header_counts <- function() {
  list(n_departments = 3L, n_patients = 40L, n_enrollments = 42L,
       n_patient_days = 120L, n_severe_infections = 5L)
}

# The builder's own `dR` for one dataset metadata, with the timestamp the
# setups add beside the builder's fields.
build_dR <- function(metadata) {
  c(
    list(creationTimestamp = format(lubridate::now("UTC"),
                                    format = "%x %X", tz = "UTC",
                                    usetz = TRUE)),
    format_dataset_resources(metadata, header_counts(), sR)
  )
}

# The header chunk, through knitr's own extraction as the harness does
# for the table files, which hold no header. Both header files give the
# chunk its label inside the fence, so knitr carries it in the separator
# heading rather than a `#| label:` option line. The chunk's body is
# evaluated in the global environment the setup stands in.
# purl evaluates every chunk's `eval: !expr` option at purl time, in
# the global environment, and the Partner header gates a later chunk on
# `has_reference`, which only the render sets: with no name standing
# there, purl prints the error it caught once per Partner header purl.
# The stand-in lets that option evaluate in silence and goes again on
# exit, as does every name the evaluated chunk adds. The chunk under
# test stands before the gated one, so the option's value cannot reach
# this extraction; it only silences the print.
build_header_chunk <- function(report, label) {
  if (!exists("has_reference", envir = globalenv(), inherits = FALSE)) {
    assign("has_reference", FALSE, envir = globalenv())
    on.exit(rm("has_reference", envir = globalenv()), add = TRUE)
  }
  purled <- knitr::purl(report_path(report, "_header.qmd"), quiet = TRUE,
                        output = tempfile(fileext = ".R"))
  lines <- readLines(purled, warn = FALSE)
  sep <- grep("^## -{4}", lines)
  ends <- c(sep[-1L], length(lines) + 1L)
  region <- which(vapply(sep, function(i) identical(
    sub("-+$", "", trimws(sub("^## -{4}", "", lines[i]))),
    label), logical(1)))
  if (length(region) != 1L || ends[region] - 1L < sep[region] + 1L) {
    rlang::abort(paste0("the header file holds no labelled chunk `", label,
                        "` with a body to read."))
  }
  suppressWarnings(suppressMessages(
    eval(parse(text = paste(lines[(sep[region] + 1L):(ends[region] - 1L)],
                            collapse = "\n")), envir = globalenv())))
}

# One header case: the harness's setup, the document's decimal-mark
# assignment that precedes every builder call in the real setups, the
# case's globals, and the header chunk through them; the definition
# lists' `cat` output comes back as lines, the `gt` form as the value.
# Every name the case added leaves the global environment again.
run_header_case <- function(report, label, build_globals, captured) {
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup(report, "none")
  # The Reference header prints the third-party reproduction note under the
  # closing sources section's two half-flags, and the chunk refuses the
  # render on a missing flag; this extraction has no `_setup.qmd` before it
  # to compute them. Both are set here, so the note prints as it does for
  # any report whose tables print — these cases assert the header's date
  # lines, not the note. The Partner header never reads them, and the name
  # sweep on exit takes them out with the other globals.
  show_infectious_agent_sources <<- TRUE
  show_antibiotic_sources <<- TRUE
  sR$decimal_mark <<- table_decimal_mark(locale_gt)
  case <- build_globals()
  for (nm in names(case)) assign(nm, case[[nm]], envir = globalenv())
  if (captured) capture.output(build_header_chunk(report, label))
  else build_header_chunk(report, label)
}

# The value lines below pin the builder's own fields, so a silently
# absent field cannot pass as an empty one.
test_that("the builder carries the selection in every shape it arrives in", {
  old <- setwd(report_path("Reference-Report"))
  on.exit(setwd(old))
  env <- strings_en$env
  sR <- strings_en$sR
  sR$decimal_mark <- env$table_decimal_mark("en")
  # `format_integer` reaches the string layer through the helpers' own
  # environment, where the render has the global `sR`.
  env$sR <- sR
  build <- function(...) env$format_dataset_resources(
    dataset_metadata(...), header_counts(), sR)
  from <- as.Date("2024-03-12")
  to <- as.Date("2024-09-05")
  expect_equal(
    build(surveillance_end_from = from, surveillance_end_to = to)$selectedSurveillanceEnds,
    paste(env$format_date_named(from, sR), env$format_date_named(to, sR),
          sep = "\u2013"))
  expect_equal(
    build(surveillance_end_from = from)$selectedSurveillanceEnds,
    paste0("from ", env$format_date_named(from, sR)))
  expect_equal(
    build(surveillance_end_to = to)$selectedSurveillanceEnds,
    paste0("up to ", env$format_date_named(to, sR)))
  expect_equal(build()$selectedSurveillanceEnds,
               "All surveillance end dates")
})

test_that("the builder gives a dataset without the whole-range record the plain footnote, bound included", {
  env <- strings_en$env
  sR <- strings_en$sR
  sR$decimal_mark <- env$table_decimal_mark("en")
  env$sR <- sR
  note <- function(...) env$format_dataset_resources(
    dataset_metadata(...), header_counts(), sR)$effectiveAnalysisPeriodFootnote
  plain <- sR$headerList$effectiveAnalysisPeriodFootnote
  expect_equal(note(), plain)
  expect_equal(note(birth_weight_from = 2000), plain)
  expect_equal(note(gestational_age_to = 32), plain)
  expect_equal(note(birth_weight_from = 2000, gestational_age_to = 32), plain)
})

test_that("the builder gives a dataset with the whole-range record the edition footnote", {
  # The record alone decides: the bounds an edition stores look exactly
  # like an import narrowed at the source, and only what neoipcr records
  # tells the edition's whole-range span from the narrowed import's own.
  env <- strings_en$env
  sR <- strings_en$sR
  sR$decimal_mark <- env$table_decimal_mark("en")
  env$sR <- sR
  note <- function(...) env$format_dataset_resources(
    dataset_metadata(...), header_counts(), sR)$effectiveAnalysisPeriodFootnote
  plain <- sR$headerList$effectiveAnalysisPeriodFootnote
  edition <- sR$headerList$effectiveAnalysisPeriodFootnoteEdition
  expect_equal(note(whole_range_import = TRUE), edition)
  expect_equal(
    note(birth_weight_from = 1000, birth_weight_to = 1499,
         whole_range_import = TRUE),
    edition)
  expect_equal(note(whole_range_import = FALSE), plain)
  # An edition's stored bounds are no sign of the record: a class's
  # bounds without neoipcr's record keep the plain footnote, because
  # only the record separates an edition from an import narrowed at the
  # source.
  expect_equal(note(birth_weight_from = 1000, birth_weight_to = 1499), plain)
})

test_that("the edition footnote carries the agreed English in both reports", {
  agreed <- paste(
    "The effective analysis period is the time span between the",
    "surveillance end date of the earliest patient and the surveillance",
    "end date of the latest patient in the whole dataset. This report",
    "presents one class or range of the patients in that dataset.")
  # No trimws: the value carries its newline shape, and the string
  # layer must deliver exactly the one paragraph — a fold that kept a
  # trailing newline would print one after the footnote.
  expect_identical(strings_en$sR$headerList$
                     effectiveAnalysisPeriodFootnoteEdition, agreed)
  expect_identical(partner_strings_en$sR$headerList$
                     effectiveAnalysisPeriodFootnoteEdition, agreed)
})

test_that("the selected-dates resources carry the agreed English", {
  sR <- strings_en$sR
  env <- strings_en$env
  expect_equal(sR$headerList$selectedSurveillanceEnds,
               "Selected surveillance end dates")
  expect_equal(sR$headerList$allSurveillanceEnds,
               "All surveillance end dates")
  expect_equal(as.character(env$interpolate_translation(
    sR$headerList$surveillanceEndFrom, date = "12.03.2024")),
    "from 12.03.2024")
  expect_equal(as.character(env$interpolate_translation(
    sR$headerList$surveillanceEndUpTo, date = "05.09.2024")),
    "up to 05.09.2024")
})

test_that("the Reference Report list shows the selection after the effective period", {
  out <- run_header_case(
    "Reference-Report", "Create header as definition list",
    function() {
      reference_data <- list(metadata = dataset_metadata(
        surveillance_end_from = as.Date("2024-03-12"),
        surveillance_end_to = as.Date("2024-09-05")))
      list(reference_data = reference_data,
           dR = build_dR(reference_data$metadata))
    },
    captured = TRUE)
  sR <- strings_en$sR
  value <- paste0(":   ", paste(
    strings_en$env$format_date_named(as.Date("2024-03-12"), sR),
    strings_en$env$format_date_named(as.Date("2024-09-05"), sR),
    sep = "\u2013"))
  label_row <- which(out == strings_en$env$term_label(
    sR$headerList$selectedSurveillanceEnds, sR))
  period_row <- which(out == strings_en$env$term_label(
    sR$headerList$effectiveAnalysisPeriod, sR))
  expect_identical(length(label_row), 1L)
  expect_identical(label_row, period_row + 4L)
  expect_identical(out[[label_row + 2L]], value)
})

test_that("the Reference Report prints the plain footnote for a bounded dataset", {
  plain_out <- run_header_case(
    "Reference-Report", "Create header as definition list",
    function() {
      reference_data <- list(metadata = dataset_metadata())
      list(reference_data = reference_data,
           dR = build_dR(reference_data$metadata))
    },
    captured = TRUE)
  bound_out <- run_header_case(
    "Reference-Report", "Create header as definition list",
    function() {
      reference_data <- list(metadata = dataset_metadata(
        birth_weight_from = 2000))
      list(reference_data = reference_data,
           dR = build_dR(reference_data$metadata))
    },
    captured = TRUE)
  plain <- strings_en$sR$headerList$effectiveAnalysisPeriodFootnote
  expect_true(any(grepl(plain, plain_out, fixed = TRUE)))
  expect_true(any(grepl(plain, bound_out, fixed = TRUE)))
})

partner_gt_case <- function(own = dataset_metadata(
                              surveillance_end_from = as.Date("2024-03-12"),
                              surveillance_end_to = as.Date("2024-09-05")),
                            ref = dataset_metadata(
                              surveillance_end_from = as.Date("2024-01-01"),
                              surveillance_end_to = as.Date("2024-12-31"))) {
  run_header_case(
    "Partner-Report",
    paste("Create header as definition list or as comparative table",
          "depending on reference data availability"),
    function() {
      benchmark_data <- list(dataset_names = c("own", "ref"),
                             metadata = list(own = own, ref = ref))
      list(benchmark_data = benchmark_data,
           reference_overridden = FALSE,
           metadata_diff = list(birthweight_differs = FALSE,
                                gestational_age_differs = FALSE,
                                countries_differ = FALSE),
           dR = list(own = build_dR(own), ref = build_dR(ref)))
    },
    captured = FALSE)
}

test_that("the Partner Report gt table shows the selection in both columns", {
  tbl <- partner_gt_case()
  env <- partner_strings_en$env
  sR <- partner_strings_en$sR
  row <- tbl$`_data`$parameter == sR$headerList$selectedSurveillanceEnds
  expect_identical(sum(row), 1L)
  expect_identical(tbl$`_data`$own_value[row],
                   paste(env$format_date_named(as.Date("2024-03-12"), sR),
                         env$format_date_named(as.Date("2024-09-05"), sR),
                         sep = "\u2013"))
  expect_identical(tbl$`_data`$ref_value[row],
                   paste(env$format_date_named(as.Date("2024-01-01"), sR),
                         env$format_date_named(as.Date("2024-12-31"), sR),
                         sep = "\u2013"))
  # The Markdown formatting of the value columns belongs to the
  # countries row, addressed by name so that rows added above it
  # cannot move it.
  fmt <- Filter(function(f)
    identical(as.character(f$cols), c("own_value", "ref_value")),
    tbl$`_formats`)
  expect_identical(length(fmt), 1L)
  expect_identical(fmt[[1]]$rows, which(tbl$`_data`$parameter %in%
    c(sR$headerList$country, sR$headerList$countries)))
})

test_that("the Partner Report gt footnote stays plain for a bound dataset", {
  # A bound narrows the data the build reads, so the period is the span
  # of what the report presents: the department's dataset bounded, the
  # reference one bounded, and both bounded all print the plain footnote.
  cases <- list(
    plain = partner_gt_case(),
    own_bound = partner_gt_case(own = dataset_metadata(birth_weight_from = 2000)),
    reference_bound = partner_gt_case(ref = dataset_metadata(birth_weight_from = 2000)),
    both_bound = partner_gt_case(
      own = dataset_metadata(birth_weight_from = 2000),
      ref = dataset_metadata(gestational_age_to = 32)))
  sR <- partner_strings_en$sR
  footnote_texts <- function(tbl)
    as.character(unlist(tbl$`_footnotes`$footnotes))
  for (case in cases) {
    expect_identical(footnote_texts(case),
                     sR$headerList$effectiveAnalysisPeriodFootnote)
  }
})

test_that("the Reference Report prints the edition footnote for a dataset with the record", {
  out <- run_header_case(
    "Reference-Report", "Create header as definition list",
    function() {
      reference_data <- list(metadata = dataset_metadata(
        birth_weight_from = 1000, birth_weight_to = 1499,
        whole_range_import = TRUE))
      list(reference_data = reference_data,
           dR = build_dR(reference_data$metadata))
    },
    captured = TRUE)
  sR <- strings_en$sR
  expect_true(any(grepl(sR$headerList$effectiveAnalysisPeriodFootnoteEdition,
                        out, fixed = TRUE)))
  # The plain text speaks of the dataset's own patients; beside a
  # whole-range period it is the untrue one and must not print.
  expect_false(any(grepl(sR$headerList$effectiveAnalysisPeriodFootnote,
                         out, fixed = TRUE)))
})

test_that("the Partner comparative table gives the recorded reference its own footnote", {
  # The reference column's dataset holds the record: the department read
  # its own patients' span, the reference figure its whole import's.
  # Both sides carry the same class bounds, as the two datasets of such
  # a report do — the record is their only difference — so the
  # department keeps the plain footnote. Each column's print then
  # carries its own footnote, and the reader whose table shows both
  # gets both texts, each at its column.
  tbl <- partner_gt_case(
    own = dataset_metadata(
      surveillance_end_from = as.Date("2024-03-12"),
      surveillance_end_to = as.Date("2024-09-05"),
      birth_weight_from = 1000, birth_weight_to = 1499),
    ref = dataset_metadata(
      birth_weight_from = 1000, birth_weight_to = 1499,
      whole_range_import = TRUE))
  sR <- partner_strings_en$sR
  texts <- as.character(unlist(tbl$`_footnotes`$footnotes))
  expect_identical(sort(texts), sort(c(
    sR$headerList$effectiveAnalysisPeriodFootnote,
    sR$headerList$effectiveAnalysisPeriodFootnoteEdition)))
  # The edition text belongs to the reference column, the plain one to
  # the department's: which cell each footnote stands under is the
  # reader's whole cue to whose span is whose.
  fn <- tbl$`_footnotes`
  edition_row <- which(as.character(fn$footnotes) ==
                         sR$headerList$effectiveAnalysisPeriodFootnoteEdition)
  plain_row <- which(as.character(fn$footnotes) ==
                       sR$headerList$effectiveAnalysisPeriodFootnote)
  expect_identical(as.character(fn$colname[[edition_row]]), "ref_value")
  expect_identical(as.character(fn$colname[[plain_row]]), "own_value")
  period_row <- which(tbl$`_data`$parameter == sR$headerList$effectiveAnalysisPeriod)
  expect_equal(fn$rownum, rep(period_row, 2L))
})

test_that("the Partner Report list form shows the selection under the effective period", {
  out <- run_header_case(
    "Partner-Report",
    paste("Create header as definition list or as comparative table",
          "depending on reference data availability"),
    function() {
      own <- dataset_metadata(
        surveillance_end_from = as.Date("2024-03-12"),
        gestational_age_to = 32)
      list(benchmark_data = list(dataset_names = "own",
                                 metadata = list(own = own)),
           reference_overridden = FALSE,
           dR = list(own = build_dR(own), ref = NULL))
    },
    captured = TRUE)
  sR <- partner_strings_en$sR
  env <- partner_strings_en$env
  label_row <- which(out == env$term_label(
    sR$headerList$selectedSurveillanceEnds, sR))
  period_row <- which(out == env$term_label(
    sR$headerList$effectiveAnalysisPeriod, sR))
  expect_identical(length(label_row), 1L)
  # The Partner footnote resource keeps the trailing newline its folded
  # YAML block gives it and the render carries it in, so the closing
  # bracket of the period's value stands on a line of its own: every
  # newline in the footnote is one line more between the two labels.
  footnote_newlines <- sum(
    gregexpr("\n", sR$headerList$effectiveAnalysisPeriodFootnote,
             fixed = TRUE)[[1]] > 0L)
  expect_identical(label_row, period_row + 4L + footnote_newlines)
  expect_identical(out[[label_row + 2L]], paste0(":   ", paste0(
    "from ", env$format_date_named(as.Date("2024-03-12"), sR))))
  # The dataset carries a gestational-age bound; the footnote stands
  # plain. The resource keeps a trailing newline, which the rendered
  # line carries away into the next.
  expect_true(any(grepl(trimws(sR$headerList$effectiveAnalysisPeriodFootnote),
                        out, fixed = TRUE)))
})

# The threshold-mismatch callout: a stored department dataset and the chosen
# reference at different sparse-data thresholds leave the report without a
# comparison (_setup.qmd catches the engine's refusal and benchmarks against
# the department's own data), and only this callout tells the reader of the
# finished document why. The English is pinned as the other cases here pin
# theirs, so a rewording cannot slip through on the string's own authority.
test_that("the threshold-mismatch note names both thresholds and agrees with the agreed English", {
  sR <- partner_strings_en$sR
  env <- partner_strings_en$env
  expect_equal(sR$headerList$thresholdMismatchTitle,
               "Benchmark comparison omitted")
  note <- as.character(env$interpolate_translation(
    sR$headerList$thresholdMismatch,
    own_threshold = "16", reference_threshold = "20"))
  expect_equal(
    note,
    paste("The department's data were calculated at a sparse-data threshold",
          "of 16, the chosen reference at 20. This report therefore carries",
          "no comparison with the reference and shows the department's",
          "figures on their own."))
  out <- run_header_case(
    "Partner-Report", "Show benchmark threshold mismatch",
    function() list(benchmark_threshold_mismatch = list(own = 16,
                                                        reference = 20)),
    captured = TRUE)
  expect_true(any(grepl("::: {.callout-important}", out, fixed = TRUE)))
  expect_true(any(grepl(paste0("## ", sR$headerList$thresholdMismatchTitle),
                        out, fixed = TRUE)))
  # The callout block closes on its own line; an unbalanced fence renders
  # the notice broken.
  expect_true(any(grepl("^:::\\s*$", out)))
  expect_true(any(grepl(note, paste(out, collapse = " "), fixed = TRUE)))
  none <- run_header_case(
    "Partner-Report", "Show benchmark threshold mismatch",
    function() list(benchmark_threshold_mismatch = NULL),
    captured = TRUE)
  expect_identical(paste(trimws(none), collapse = ""), "")
})
