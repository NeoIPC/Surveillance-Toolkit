# What a reference's tables print of infectious agents and resistances that only
# 1 or 2 of its departments found: the engine gives such a resistance no number,
# marked in `resistant_in_few_departments`, and leaves such an infectious agent
# without a row of its own. The datasets are the family `rare` of
# `fixtures/withheld/`, in which single departments found what the others did
# not, as its generator describes.
#
#   Rscript reports/tests/run-report-tests.R

if (!requireNamespace("gt", quietly = TRUE)) {
  rlang::abort("gt is required to build the tables these tests read",
               class = "neoipc_test_package_missing")
}

few_words <- "In 1 or 2 departments"

rare_table <- function(report, label, ci = "all", change = identity) {
  base <- withheld_base("rare")
  if (report == "Reference-Report")
    render_case(report, ci, "reference_data", change(base$ref), label) else
      render_case(report, ci, "benchmark_data", change(base$benchmark), label)
}

resistance_slots <- c(
  "tbl-abr-infection-rate" = "abr_infection_rate_table",
  "tbl-organism-resistance-rate" = "infectious_agent_resistance_rate_table",
  "tbl-resistance-test-rate" = "resistance_test_rate_table")

test_that("a resistance that 1 or 2 departments found prints words in place of
           its rate, and a resistance that none found its 0", {
  base <- withheld_base("rare")
  for (label in names(resistance_slots)) {
    stored <- base$ref[[resistance_slots[[label]]]]
    few <- stored$resistant_in_few_departments %in% TRUE
    expect_true(any(few), info = label)
    tbl <- rare_table("Reference-Report", label)
    pooled <- unname(body_cells(tbl, header_en$pooled))
    expect_identical(which(pooled == few_words), which(few), info = label)
    # The row's count is empty, and no note says more.
    expect_true(all(unname(body_cells(tbl, header_en$count))[few] == "—"),
                info = label)
    notes <- cell_footnotes(tbl, header_en$pooled)
    expect_false(any(which(few) %in% as.integer(names(notes))), info = label)
    expect_identical(engine_workings_shown(tbl), character(0), info = label)
  }
  # Nobody found colistin resistance.
  stored <- base$ref$infectious_agent_resistance_rate_table
  tbl <- rare_table("Reference-Report", "tbl-organism-resistance-rate")
  none <- stored$abr %in% "cor"
  expect_identical(unique(stored$n[none]), 0L)
  expect_match(unname(body_cells(tbl, header_en$pooled))[none], "^0\\.0")
  # The denominator's share of tested agents stands beside the words.
  few <- stored$resistant_in_few_departments %in% TRUE
  expect_match(unname(body_cells(tbl, header_en$tested))[few], "^[0-9]")
})

test_that("the words stand beside the department's own number in the Partner
           Report", {
  base <- withheld_base("rare")
  for (label in names(resistance_slots)) {
    joined <- base$benchmark[[resistance_slots[[label]]]]
    few <- joined$resistant_in_few_departments_ref %in% TRUE
    expect_true(any(few), info = label)
    tbl <- rare_table("Partner-Report", label)
    pooled <- unname(body_cells(tbl, header_en$pooled))
    expect_identical(which(pooled == few_words), which(few), info = label)
    own <- unname(body_cells(tbl, header_en$rate))
    expect_match(own[few & !is.na(joined$pooled_own)], "^[0-9]", info = label)
    expect_false(any(own == few_words), info = label)
  }
})

agent_slots <- c(
  "tbl-agent-per-infection-rate" =
    "infectious_agent_detection_rate_per_agent_table",
  "tbl-infectious-agent-species" =
    "infectious_agent_detection_rate_per_agent_ontology_table")

test_that("the infections with an infectious agent that few departments found
           stand in rows of their own, with their number alone", {
  base <- withheld_base("rare")
  words <- "Further infectious agents, not shown"
  for (label in names(agent_slots)) {
    stored <- base$ref[[agent_slots[[label]]]]
    rows <- which(endsWith(stored$node_id, "~not_shown"))
    expect_gt(length(rows), 1L)
    tbl <- rare_table("Reference-Report", label)
    labels <- trimws(as.character(tbl$`_data`$group), whitespace = "[\\s\u2002]")
    expect_identical(which(labels == words), rows, info = label)
    expect_identical(unname(body_cells(tbl, header_en$count))[rows],
                     as.character(stored$n[rows]), info = label)
    expect_identical(unique(unname(body_cells(tbl, header_en$pooled))[rows]),
                     "—", info = label)
    notes <- stub_footnotes(tbl)
    expect_identical(unname(notes[as.character(rows)]), rep(paste(
      "Further infectious agents, not shown: The infections with an",
      "infectious agent that fewer than 3 departments found."),
      length(rows)), info = label)
    # The table of the groups sets its top level in bold, but for that row.
    bold <- unlist(lapply(tbl$`_styles`$styles, \(style) {
      identical(style$cell_text$weight, "bold")
    }))
    styled <- tbl$`_styles`[tbl$`_styles`$locname == "stub" & bold, ]
    expect_false(any(rows %in% styled$rownum), info = label)
    expect_true(1L %in% styled$rownum, info = label)
  }
})

test_that("the row's words are the report's own, whatever the dataset's are", {
  rows <- withheld_base("rare")$ref$infectious_agent_detection_rate_per_agent_table
  printed <- ia_printed_names(rows, "Insgesamt", "Weitere")
  expect_identical(which(printed == "Weitere"),
                   which(endsWith(rows$node_id, "~not_shown")))
  expect_identical(printed[[1L]], "Insgesamt")
  # A dataset from before the engine keys no row.
  expect_identical(ia_not_shown_rows(data.frame(group = c("a", "b"))),
                   c(FALSE, FALSE))
})

test_that("the Partner Report leaves these rows out, and says of its own that the
           reference lacks why it has no figure", {
  base <- withheld_base("rare")
  note <- paste("Fewer than 3 departments in the reference found an infectious",
                "agent of the row.")
  found <- 0L
  for (label in names(agent_slots)) {
    joined <- base$benchmark[[agent_slots[[label]]]]
    joined <- joined[!endsWith(joined$node_id, "~not_shown") |
                       is.na(joined$node_id), ]
    tbl <- rare_table("Partner-Report", label)
    expect_identical(nrow(tbl$`_data`), nrow(joined), info = label)
    expect_no_match(as.character(tbl$`_data`$group), "not shown", info = label)
    lacking <- which(is.na(joined$pooled_ref) & !is.na(joined$pooled_own))
    notes <- cell_footnotes(tbl, header_en$pooled)
    expect_identical(as.integer(names(notes)[notes == note]), lacking,
                     info = label)
    found <- found + length(lacking)
  }
  expect_gt(found, 0L)
})

test_that("the two tables of resistances say of a row that the reference lacks why
           it has no figure", {
  base <- withheld_base("rare")
  note <- paste("Fewer than 3 departments in the reference found an infectious",
                "agent of the row to which its resistance category applies.")
  noted_rows <- function(label, benchmark) {
    notes <- cell_footnotes(
      render_case("Partner-Report", "all", "benchmark_data", benchmark, label),
      header_en$pooled)
    as.integer(names(notes)[notes == note])
  }
  for (label in names(resistance_slots)[1:2]) {
    slot <- resistance_slots[[label]]
    benchmark <- base$benchmark
    # A category that the reference withholds whole has its own note.
    marks <- benchmark$withheld$ref
    withheld <- marks$key_value[marks$table == slot]
    lacking <- is.na(benchmark[[slot]]$n_ref) &
      is.na(benchmark[[slot]]$resistant_in_few_departments_ref) &
      !benchmark[[slot]]$abr %in% withheld
    expect_identical(noted_rows(label, benchmark), which(lacking), info = label)
    # A row with a figure, that of a resistance that nobody found included.
    row <- which(benchmark[[slot]]$n_ref %in% 0L)[[1L]]
    of_reference <- endsWith(names(benchmark[[slot]]), "_ref")
    benchmark[[slot]][row, of_reference] <- NA
    lacking[row] <- TRUE
    expect_identical(noted_rows(label, benchmark), which(lacking), info = label)
    # NEOIPC-PERMANENT(dataset-format): see the marker at
    # `reference_lacks_rows()`.
    benchmark$metadata$ref$infectious_agent_minimum_departments <- NULL
    expect_identical(noted_rows(label, benchmark), integer(0), info = label)
  }
})

test_that("the words have a column that holds them on one line", {
  width <- function(tbl) {
    column_widths(tbl)[[header_en$pooled]]
  }
  without_words <- function(dataset, slot, suffix) {
    dataset[[slot]][[paste0("resistant_in_few_departments", suffix)]] <- FALSE
    dataset
  }
  for (label in names(resistance_slots)) {
    slot <- resistance_slots[[label]]
    for (report in both_reports) {
      suffix <- if (report == "Partner-Report") "_ref" else ""
      for (ci in c("none", "all")) {
        info <- paste(report, label, ci)
        tbl <- rare_table(report, label, ci)
        plain <- rare_table(report, label, ci,
                            \(x) without_words(x, slot, suffix))
        # 21 characters and the space beside the column.
        expect_gte(width(tbl), 18, label = info)
        expect_gte(width(tbl), width(plain), label = info)
        expect_equal(sum(column_widths(tbl)), sum(column_widths(plain)),
                     info = info)
      }
    }
  }
})

test_that("a dataset without the mark prints every number that it holds", {
  # NEOIPC-PERMANENT(dataset-format): see the marker at
  # `few_departments_resistance()`.
  base <- withheld_base("rates")
  for (label in names(resistance_slots)) {
    slot <- resistance_slots[[label]]
    ref <- base$ref
    ref[[slot]]$resistant_in_few_departments <- NULL
    tbl <- render_case("Reference-Report", "all", "reference_data", ref, label)
    expect_false(any(body_cells(tbl, header_en$pooled) == few_words),
                 info = label)
  }
})
