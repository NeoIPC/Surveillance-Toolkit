# Pins what the Partner Report's tables print, beside what they note: every
# column of the twelve tables the withheld report sides reach stands under a
# header the reader can read — never under the engine's raw column name —
# and every measure a withheld mark blanks prints under a note, so a column
# no header names can never turn into a dash the tables' note coverage says
# nothing about. The cases cover the tables by slot and chunk label, so a
# rework that changes a table's columns is read by these tests too.
#
#   Rscript reports/tests/run-report-tests.R

if (!requireNamespace("gt", quietly = TRUE)) {
  rlang::abort(
    "gt is required to build the Partner rate tables these tests read",
    class = "neoipc_test_package_missing")
}

if (!requireNamespace("neoipcr", quietly = TRUE)) {
  rlang::abort(
    paste0("neoipcr is required to mark the withheld fixtures; the setup ",
           "action .github/actions/setup-r installs the commit named in ",
           "reports/tests/fixtures/neoipcr-commit"),
    class = "neoipc_test_package_missing")
}

# The cases these tests pin, as `withhold_cells()` names the slot
# and the chunk names its label; the render reads each without intervals,
# which is where the tables print fewest columns and the guard still holds.
printed_column_cases <- list(
  list(slot = "incidence_density_rate_table",
       label = "tbl-incidence-density-rates"),
  list(slot = "usage_density_rate_table",
       label = "tbl-risk-density-rates"),
  list(slot = "dev_ass_incidence_density_rate_table",
       label = "tbl-device-associated-incidence-density-rates"),
  list(slot = "surgery_rate_table",
       label = "tbl-surgical-procedure-rates"),
  list(slot = "resistance_test_rate_table",
       label = "tbl-resistance-test-rate"),
  list(slot = "antibiotic_utilization_table",
       label = "tbl-antibiotic-utilization"),
  list(slot = "secondary_bsi_rate_table",
       label = "tbl-secondary-bsi-rates"),
  list(slot = "infectious_agent_detection_rate_per_inf_type_table",
       label = "tbl-infectious-agent-detection-rate"),
  list(slot = "patients_exposed_table",
       label = "tbl-patients-exposed"),
  list(slot = "infectious_agent_detection_rate_per_agent_table",
       label = "tbl-agent-per-infection-rate"),
  list(slot = "abr_infection_rate_table",
       label = "tbl-abr-infection-rate"),
  list(slot = "infectious_agent_resistance_rate_table",
       label = "tbl-organism-resistance-rate"))

# One table rendered from the stored base, marked by `marks` through the
# engine: the joined slot alone, as the committed withheld-table tests pass
# it, with the index the notes read beside it.
render_printed_columns <- function(case, marks) {
  merged <- withheld_base()
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(withheld_reference_slot(merged, case$slot)),
                    case$slot),
    marks)
  render_case("Partner-Report", "none", "benchmark_data",
              c(stats::setNames(list(withheld_reference_join(ds, case$slot)),
                                case$slot),
                list(dataset_names = c("own", "ref"),
                     withheld = list(ref = ds$withheld))),
              label = case$label)
}

# The visible columns as (label, which of that label, stored variable) in
# the page's order: `body_cells` picks among equal labels by position, and
# the layout does not move between an unmarked render and a marked one; the
# notes key on the stored variable, which a renamed column keeps as its
# header text and a reference column keeps as the engine's name.
visible_columns <- function(gt_tbl) {
  bh <- gt_tbl$`_boxhead`
  shown <- which(!bh$type %in% c("hidden", "row_group", "stub"))
  labels <- as.character(unlist(bh$column_label))[shown]
  nth <- stats::ave(seq_along(labels), labels, FUN = seq_along)
  data.frame(label = labels, nth = nth,
             var = as.character(bh$var)[shown], stringsAsFactors = FALSE)
}

test_that("every Partner table prints each of its columns under a header,
           never under the engine's raw column name", {
  for (case in printed_column_cases) {
    tbl <- render_printed_columns(case, list())
    labels <- shown_labels(tbl)
    # A raw engine column prints under its name: lowercase words joined by
    # underscores, which no header text is.
    raw <- labels[grepl("^[a-z][a-z0-9.]*(_[a-z0-9.]+)+$", labels)]
    expect_equal(raw, character(0), info = case$slot)
  }
})

test_that("every Reference table prints each of its columns under a header,
           never under a column name of its dataset", {
  # A name of one word, such as `total`, reads like a header, so the labels
  # are held against the dataset's own names.
  reference <- withheld_base()$ref
  for (case in printed_column_cases) {
    tbl <- render_case(
      "Reference-Report", "all", "reference_data",
      structure(reference[case$slot],
                class = c("neoipcr_ref_ds", "neoipcr_rep_ds", "list")),
      label = case$label)
    labels <- shown_labels(tbl)
    expect_equal(intersect(labels, names(reference[[case$slot]])),
                 character(0), info = case$slot)
    expect_equal(labels[grepl("^[a-z][a-z0-9.]*(_[a-z0-9.]+)+$", labels)],
                 character(0), info = case$slot)
  }
})

test_that("every column a withheld mark blanks prints under a note, in
           every Partner table", {
  # The mark is the keyless whole-table one: it reaches every measure of
  # every row, so the guard needs no fixture key and reads every printed
  # reference column of a table at once. Such a mark blanks a whole column,
  # which the chunks answer at its header, not beside each cell, so the note
  # that stands for a blanked column is its column-label note or, where the
  # chunk notes per cell, a cell note — either read by the column's stored
  # variable, which a reference column keeps as the engine's name.
  for (case in printed_column_cases) {
    plain <- render_printed_columns(case, list())
    marked <- render_printed_columns(
      case, list(list(table = case$slot)))
    columns <- visible_columns(marked)
    header_notes <- column_footnotes(marked)
    for (row in seq_len(nrow(columns))) {
      cells_plain <- body_cells(plain, columns$label[[row]],
                                columns$nth[[row]])
      cells_marked <- body_cells(marked, columns$label[[row]],
                                 columns$nth[[row]])
      # The mark's doing, not the data's: a cell the mark turned into a
      # dash stands withheld, and the column must print a note for it.
      blanked <- which(cells_marked == "\u2014" & cells_plain != "\u2014")
      if (length(blanked) == 0L) next
      variable <- columns$var[[row]]
      has_header_note <- variable %in% names(header_notes) &&
        grepl("withholds", header_notes[[variable]], fixed = TRUE)
      cell_notes <- cell_footnotes(marked, variable)
      for (position in blanked) {
        row_name <- as.character(position)
        cell_note <- if (row_name %in% names(cell_notes))
                       unname(cell_notes[[row_name]]) else NA_character_
        has_cell_note <- !is.na(cell_note) &&
          grepl("withholds", cell_note, fixed = TRUE)
        expect_true(has_header_note || has_cell_note,
                    info = paste(case$slot, variable, columns$label[[row]],
                                 position))
      }
    }
  }
})
