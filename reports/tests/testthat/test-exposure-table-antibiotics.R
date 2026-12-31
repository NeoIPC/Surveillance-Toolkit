# The antibiotic rows of the table of risk and protective factors, in both
# reports: three headings, of which each names what its rows count and in what
# unit, and beside the shares the number of days that they are shares of.

if (!requireNamespace("neoipcr", quietly = TRUE)) {
  rlang::abort("neoipcr is required to read and to withhold the stored datasets")
}

categories <- c("a", "w", "r", "nc")
antibiotic_headings <- list(
  "Antibiotics, patient-days with treatment (per 100 patient-days)" =
    "Any antibiotic",
  "Antibiotics, days of therapy by AWaRe category (per 100 patient-days)" =
    c("Access", "Watch", "Reserve", "Not classified"),
  "Antibiotics, share of all days of therapy (%)" =
    c("Access", "Watch", "Reserve"))
share_heading <- names(antibiotic_headings)[[3L]]

# The dataset a report builds the table from, with `change` applied to the
# table, and the name of the column that the table prints as its count.
exposure_dataset <- function(report, change = identity) {
  base <- withheld_base()
  dataset <- if (report == "Partner-Report") base$benchmark else base$ref
  dataset$usage_density_rate_table <- change(dataset$usage_density_rate_table)
  dataset
}
count_column <- function(report) {
  if (report == "Partner-Report") "days_own" else "n"
}
exposure_table <- function(report, dataset = exposure_dataset(report),
                           ci = "none") {
  render_case(
    report, ci,
    if (report == "Partner-Report") "benchmark_data" else "reference_data",
    dataset, "tbl-risk-density-rates")
}
both_reports <- c("Reference-Report", "Partner-Report")

# The rows under each heading, in the order in which the page has them.
rows_by_heading <- function(tbl) {
  stub <- tbl$`_stub_df`
  labels <- as.character(tbl$`_data`$factor)
  headings <- vapply(tbl$`_row_groups`, function(id)
    as.character(unlist(stub$group_label[match(id, stub$group_id)])), "")
  stats::setNames(
    lapply(tbl$`_row_groups`, function(id) labels[stub$group_id == id]),
    headings)
}
# The rows of the shares, by the category of each.
shares <- c(a = "access_share", w = "watch_share", r = "reserve_share")
share_rows_of <- function(dataset) {
  match(shares, dataset$usage_density_rate_table$factor)
}
notes_at <- function(tbl, location) {
  notes <- tbl$`_footnotes`
  as.character(unlist(notes$footnotes[notes$locname == location]))
}

test_that("each heading of the antibiotics says what its rows count and per what", {
  for (report in both_reports) {
    shown <- rows_by_heading(exposure_table(report))
    expect_identical(
      names(shown),
      c("Vascular catheter", "Ventilatory support", names(antibiotic_headings),
        "Other"), info = report)
    expect_identical(shown[names(antibiotic_headings)], antibiotic_headings,
                     info = report)
  }
})

test_that("the shares' count is all days of therapy, what they are taken of", {
  for (report in both_reports) {
    dataset <- exposure_dataset(report)
    stored <- dataset$usage_density_rate_table
    counts <- stats::setNames(stored[[count_column(report)]],
                              as.character(stored$factor))
    printed <- body_cells(exposure_table(report), header_en$count)
    total <- sum(counts[categories])
    expect_identical(
      as.numeric(gsub(",", "", printed[share_rows_of(dataset)])),
      rep(as.numeric(total), 3L), info = report)
    # The other rows keep their own counts, those of the categories among them.
    expect_identical(
      as.numeric(gsub(",", "", printed[-share_rows_of(dataset)])),
      as.numeric(unname(counts[!names(counts) %in% shares])),
      info = report)
    # A share that the dataset stores is its category's count over it.
    share <- if (report == "Partner-Report") stored$rate_own else stored$pooled
    expect_equal(share[share_rows_of(dataset)],
                 unname(100 * counts[names(shares)] / total),
                 tolerance = 0.002, info = report)
  }
})

test_that("the shares' count stays empty where a category's row is missing or has none", {
  for (report in both_reports) {
    count <- count_column(report)
    for (category in categories) {
      for (change in list(
        \(table) table[table$factor != category, ],
        \(table) {
          table[[count]][table$factor == category] <- NA
          table
        })) {
        dataset <- exposure_dataset(report, change)
        tbl <- exposure_table(report, dataset)
        expect_identical(
          body_cells(tbl, header_en$count)[share_rows_of(dataset)],
          rep("\u2014", 3L), info = paste(report, category))
        # Nothing is withheld here, so no note says so.
        expect_no_match(paste(cell_footnotes(tbl, header_en$count),
                              collapse = " "), "withholds", fixed = TRUE)
      }
    }
    # A share without a count of its own gets none from the other rows.
    dataset <- exposure_dataset(report, \(table) {
      table[[count]][table$factor == "access_share"] <- NA
      table
    })
    expect_identical(
      body_cells(exposure_table(report, dataset),
                 header_en$count)[share_rows_of(dataset)] == "\u2014",
      c(TRUE, FALSE, FALSE), info = report)
  }
})

test_that("the Reference Report says that it withholds the shares' count with a category", {
  withheld <- "This report withholds this figure."
  notes_of_share <- function(marks, share = "access_share") {
    dataset <- withheld_marked_reference(withheld_base(), marks)
    tbl <- exposure_table("Reference-Report", dataset)
    row <- which(dataset$usage_density_rate_table$factor == share)
    notes <- cell_footnotes(tbl, header_en$count)
    list(cell = body_cells(tbl, header_en$count)[row],
         notes = unname(notes[names(notes) == row]))
  }
  table <- "usage_density_rate_table"
  for (part in c("", "n")) {
    expect_identical(
      notes_of_share(list(list(table = table, part = part,
                               keys = c(factor = "w")))),
      list(cell = "\u2014", notes = withheld), info = part)
  }
  # A category whose rate alone is withheld keeps its count, and the share its.
  shown <- notes_of_share(list(list(table = table, part = "pooled",
                                    keys = c(factor = "w"))))
  expect_no_match(shown$cell, "\u2014", fixed = TRUE)
  expect_length(shown$notes, 0L)
  # A share withheld itself, or its count, has the one note of its own mark, and
  # so has each share beside it.
  for (part in c("", "n")) for (also in list(list(), list(
    list(table = table, keys = c(factor = "w"))))) {
    marks <- c(also, list(list(table = table, part = part,
                               keys = c(factor = "watch_share"))))
    expect_length(notes_of_share(marks, "watch_share")$notes, 1L)
    expect_identical(notes_of_share(marks)$notes,
                     if (length(also)) withheld else character(0))
  }
})

test_that("the notes on the rate and on the count say what each heading's rows count", {
  strings <- yaml::read_yaml(report_path("common.yaml"))$`tbl-risk-density-rates`
  for (report in both_reports) {
    tbl <- exposure_table(report)
    rate <- notes_at(tbl, "columns_groups")
    formula <- grepl("\\frac", rate, fixed = TRUE)
    expect_identical(sum(formula), 1L)
    expect_match(rate[formula], "{\\text{Days with the factor, or days of therapy}}",
                 fixed = TRUE, info = report)
    expect_identical(
      rate[!formula],
      gsub("{heading}", share_heading, strings$share_footnote, fixed = TRUE),
      info = report)
    expect_identical(
      column_footnotes(tbl)[[header_en$count]],
      paste0("N: The days with the factor",
             if (report == "Partner-Report") " in your department",
             "; for the AWaRe categories, their days of therapy; for the ",
             "share, all days of therapy."), info = report)
    # The headings say it, so no sentence beneath the table does.
    expect_no_match(paste(source_note_texts(tbl), collapse = " "),
                    "Days with any antibiotic", fixed = TRUE, info = report)
    # The note on the days of therapy stands at the rows of the categories, and
    # the rows of their shares have none.
    notes <- tbl$`_footnotes`
    marked <- function(text) notes$rownum[
      notes$locname == "stub" & grepl(text, notes$footnotes, fixed = TRUE)]
    table <- exposure_dataset(report)$usage_density_rate_table
    expect_false(any(risk_density_shares %in% table$factor[marked("")]),
                 info = report)
    expect_setequal(
      as.character(table$factor[marked("each substance counted on each")]),
      categories)
  }
})

# The scale sentence of the days-of-therapy footnote names the table of
# antibiotic use; it stands where that table prints figures, not where one
# switched on withholds whole — the reader then gets the withheld note, not the
# days of therapy the sentence speaks of.
test_that("the days-of-therapy footnote names the table of antibiotic use only where it prints figures", {
  names_sentence <- "The table of antibiotic use gives the days of therapy"
  shown <- render_case("Reference-Report", "none", "reference_data",
                       exposure_dataset("Reference-Report"),
                       "tbl-risk-density-rates",
                       extras = list(includeAntibioticUtilisationTable = TRUE))
  expect_match(paste(notes_at(shown, "stub"), collapse = " "),
               names_sentence, fixed = TRUE)
  withheld <- render_case(
    "Reference-Report", "none", "reference_data",
    withheld_marked_reference(withheld_base(),
      list(list(table = "antibiotic_utilization_table"))),
    "tbl-risk-density-rates",
    extras = list(includeAntibioticUtilisationTable = TRUE))
  expect_no_match(paste(notes_at(withheld, "stub"), collapse = " "),
                  names_sentence, fixed = TRUE)
})

# NEOIPC-PERMANENT(dataset-format): a stored dataset holds the earlier shape.
test_that("a dataset of the earlier shape keeps its one heading and its notes", {
  datasets <- list(
    "Reference-Report" = antibiotic_shape_reference_stored(),
    "Partner-Report" = list(
      usage_density_rate_table = fixture_risk_density_old_render()))
  for (report in names(datasets)) {
    tbl <- exposure_table(report, datasets[[report]])
    shown <- rows_by_heading(tbl)
    expect_identical(grep("ntibiotic", names(shown), value = TRUE),
                     "Antibiotics", info = report)
    expect_identical(shown$Antibiotics,
                     c("Any antibiotic", "Access", "Watch", "Reserve"),
                     info = report)
    rate <- notes_at(tbl, "columns_groups")
    expect_length(rate, 1L)
    expect_match(rate, "{\\text{Days with risk/protective factor}}",
                 fixed = TRUE, info = report)
    expect_match(column_footnotes(tbl)[[header_en$count]],
                 "The aggregated number of days the risk/protective factor was",
                 fixed = TRUE, info = report)
    # Its one heading does not say what its rows count, so the Reference
    # Report's sentences do.
    expect_identical(
      any(grepl("Days with any antibiotic represents", source_note_texts(tbl),
                fixed = TRUE)),
      report == "Reference-Report", info = report)
  }
})

# NEOIPC-PERMANENT(dataset-format): a dataset stored before the flags leaves
# the counts alone to decide.
test_that("without flags, the shares are called sparse by what they are shares of", {
  notes_of_share <- function(report, days) {
    count <- count_column(report)
    dataset <- exposure_dataset(report, \(table) {
      table$sparse_data <- table$sparse_data_own <- NULL
      table[[count]][match(categories, table$factor)] <- days
      table[[count]][match(shares, table$factor)] <- days[1:3]
      table
    })
    notes <- cell_footnotes(exposure_table(report, dataset), header_en$count)
    unname(notes[names(notes) %in% share_rows_of(dataset)])
  }
  for (report in both_reports) {
    sparse <- notes_of_share(report, c(4, 3, 2, 1))
    expect_length(sparse, 3L)
    expect_match(sparse, "independent days of therapy in the denominator",
                 fixed = TRUE, info = report)
    expect_length(notes_of_share(report, c(4, 30, 0, 0)), 0L)
    expect_length(notes_of_share(report, c(4, NA, 0, 0)), 0L)
  }
})
