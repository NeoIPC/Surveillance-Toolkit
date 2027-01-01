# The reference's pooled figures that the reports' tables print, for the tests
# that hold one rule over all of them: each table's slot in a dataset, the
# label of its chunk, and its figures. A figure names
#
# * the variable that the built table prints it under in each report, `NULL`
#   where the Partner Report does not print it,
# * the prefix or suffix of its columns in the dataset (`tested_pooled`,
#   `pooled_share`) and, in a slot that holds two measures in rows of their
#   own, the `measure` of its rows,
# * the reports that print an interval with it: both, or the Reference Report
#   alone, and
# * which of its rows are shares, as `whole_percent_rows()` takes the word:
#   `TRUE`, `FALSE`, or a function of the slot's table that answers one value
#   per row, and
# * by `ratio`, in the same form, which of the others are rates and ratios,
#   whose limits a reference rounds (`rounded_ratios()`): all of them, but for
#   the shares of patient-days.

both_reports <- c("Reference-Report", "Partner-Report")

pooled_figure <- function(reference, partner = reference, prefix = "",
                          suffix = "", interval = both_reports, share = FALSE,
                          ratio = TRUE, measure = NULL) {
  list(columns = list("Reference-Report" = reference,
                      "Partner-Report" = partner),
       prefix = prefix, suffix = suffix, interval = interval, share = share,
       ratio = ratio, measure = measure)
}

# The infectious agents' shares among the infections of one type, which the
# Reference Report prints beside the share among all infections.
type_share_figures <- function() {
  types <- c(bsi = "Primary sepsis/BSI", hap = "Pneumonia",
             nec = "Necrotizing enterocolitis", ssi = "SSI")
  lapply(names(types), function(type) {
    pooled_figure(types[[type]], partner = NULL, suffix = paste0("_", type),
                  share = \(table) table$level != 0)
  })
}

# A function and no list, since testthat sources the helpers by name and
# `header_en` stands in a later one.
pooled_figure_cases <- function() {
  pooled <- header_en$pooled
  list(
    list(slot = "incidence_density_rate_table",
         label = "tbl-incidence-density-rates",
         figures = list(pooled_figure(pooled))),
    list(slot = "dev_ass_incidence_density_rate_table",
         label = "tbl-device-associated-incidence-density-rates",
         figures = list(pooled_figure(pooled))),
    list(slot = "usage_density_rate_table",
         label = "tbl-risk-density-rates",
         figures = list(pooled_figure(
           pooled, share = \(table) table$factor %in%
             c("access_share", "watch_share", "reserve_share"),
           ratio = \(table) table$factor %in% c("a", "w", "r", "nc")))),
    list(slot = "patients_exposed_table",
         label = "tbl-patients-exposed",
         figures = list(
           pooled_figure("pooled_exp", share = TRUE,
                         measure = "patients_exposed"),
           pooled_figure("pooled_days", measure = "mean_days"))),
    list(slot = "antibiotic_utilization_table",
         label = "tbl-antibiotic-utilization",
         figures = list(
           pooled_figure(pooled, ratio = \(table) table$row_type == "atc5"),
           pooled_figure("share_pooled", suffix = "_share", share = TRUE))),
    list(slot = "surgery_rate_table",
         label = "tbl-surgical-procedure-rates",
         figures = list(
           pooled_figure("pooled", "pooled_ref", suffix = "_share",
                         share = TRUE),
           pooled_figure("pooled_operations", "pooled_ref_operations",
                         suffix = "_operations"))),
    list(slot = "ssi_rate_table",
         label = "tbl-ssi-rate-per-100-procedures",
         figures = list(pooled_figure(header_en$rate, "pooled_ref"))),
    list(slot = "infectious_agent_detection_rate_per_inf_type_table",
         label = "tbl-infectious-agent-detection-rate",
         figures = list(
           pooled_figure(pooled, share = TRUE),
           pooled_figure(header_en$tested, "tested_pooled_ref",
                         prefix = "tested_", interval = "Reference-Report",
                         share = TRUE))),
    list(slot = "infectious_agent_detection_rate_per_agent_table",
         label = "tbl-agent-per-infection-rate",
         figures = c(
           list(pooled_figure(pooled, share = \(table) table$level != 0)),
           type_share_figures())),
    list(slot = "abr_infection_rate_table",
         label = "tbl-abr-infection-rate",
         figures = list(pooled_figure(pooled))),
    list(slot = "infectious_agent_resistance_rate_table",
         label = "tbl-organism-resistance-rate",
         figures = list(
           pooled_figure(pooled, share = TRUE),
           pooled_figure(header_en$tested, partner = NULL, prefix = "tested_",
                         share = TRUE))),
    list(slot = "resistance_test_rate_table",
         label = "tbl-resistance-test-rate",
         figures = list(pooled_figure(pooled, share = TRUE))),
    list(slot = "secondary_bsi_rate_table",
         label = "tbl-secondary-bsi-rates",
         figures = list(pooled_figure(pooled, share = TRUE))))
}

# Every figure in every report that prints it, one element each: its `report`,
# its `case`, its `spec`, the `column` it prints under, whether it prints an
# `interval` there, and a `name` for the tests' titles.
printed_pooled_figures <- function() {
  figures <- list()
  for (case in pooled_figure_cases()) {
    for (spec in case$figures) {
      for (report in both_reports) {
        column <- spec$columns[[report]]
        if (is.null(column)) next
        figures[[length(figures) + 1L]] <- list(
          report = report, case = case, spec = spec, column = column,
          interval = report %in% spec$interval,
          name = trimws(paste(report, case$label, spec$prefix, spec$suffix,
                              spec$measure)))
      }
    }
  }
  figures
}

# The variables under which the built table prints the quartiles of a figure of
# `printed_pooled_figures()`, or NULL where it prints none beside the figure.
printed_quartiles <- function(figure) {
  if (figure$column %in% header_en$pooled) {
    return(unlist(header_en[c("q1", "q2", "q3")]))
  }
  if (!grepl("pooled", figure$column, fixed = TRUE) ||
      nzchar(figure$spec$prefix) || figure$case$slot == "ssi_rate_table") {
    return(NULL)
  }
  # The department's own share of patients operated on has the plain name.
  column <- if (figure$column == "pooled_ref") "pooled" else figure$column
  quartiles <- c("q1", "q2", "q3")
  stats::setNames(
    vapply(quartiles, sub, character(1), pattern = "pooled", x = column),
    quartiles)
}

# A dataset, or a benchmark, with a quartile in each row that has none, without
# an interval. The stored pools are too small for quartiles in some tables, and
# a table without any leaves their columns out and names no departments that
# enter them; test-empty-quartile-columns.R holds such tables.
showing_quartiles <- function(dataset) {
  for (slot in names(dataset)) {
    if (!is.data.frame(dataset[[slot]])) next
    columns <- names(dataset[[slot]])
    for (column in grep("^q[1-3](_share|_operations)?(_ref)?$", columns,
                        value = TRUE)) {
      missing <- is.na(dataset[[slot]][[column]])
      dataset[[slot]][[column]][missing] <- 1
    }
    # An open limit prints without a number.
    for (column in grep("^q[1-3]_ci_(lower|upper)_open", columns,
                        value = TRUE)) {
      dataset[[slot]][[column]][] <- FALSE
    }
  }
  dataset
}

# Which rows of a slot's table are shares under a figure's `spec`, and which are
# rates or ratios.
pooled_share_rows <- function(table, spec) {
  if (is.function(spec$share)) spec$share(table)
  else rep(spec$share, nrow(table))
}
pooled_ratio_rows <- function(table, spec) {
  ratio <- if (is.function(spec$ratio)) spec$ratio(table)
  else rep(spec$ratio, nrow(table))
  ratio & !pooled_share_rows(table, spec)
}

# The table of one printed figure over the unwithheld base of the withheld
# fixtures, its slot rewritten by `rewrite`, a function of
#
# * the slot's table, in which no figure keeps a flag,
# * the rows in which the figure stands, and
# * a function that gives the figure's column of a name.
#
# `metadata` is what the reference states of itself: of the base's, the versions
# of the rate definitions alone, as in a class's or range's reference, which
# states no number that an interval or a row needs.
render_pooled_figure <- function(
    figure, ci, rewrite,
    metadata = withheld_base()$ref$metadata["rate_definitions"]) {
  partner <- identical(figure$report, "Partner-Report")
  slot <- figure$case$slot
  spec <- figure$spec
  side <- if (partner) "_ref" else ""
  base <- withheld_base()
  dataset <- if (partner) {
    c(base$benchmark[slot], list(dataset_names = c("own", "ref"),
                                 metadata = list(ref = metadata)))
  } else {
    structure(c(base$ref[slot], list(metadata = metadata)),
              class = c("neoipcr_ref_ds", "neoipcr_rep_ds", "list"))
  }
  table <- dataset[[slot]]
  flags <- grep(paste0("^(tested_)?(no_interval|few_departments|sparse_data|",
                       "df_low|few_patients)(_|$)"),
                names(table), value = TRUE)
  table[flags] <- FALSE
  name <- function(column) paste0(spec$prefix, column, spec$suffix, side)
  standing <- !is.na(table[[name("pooled")]])
  if (!is.null(spec$measure)) {
    standing <- standing & as.character(table$measure) == spec$measure
  }
  # The base holds no infection of some types, and so none of their shares.
  if (!any(standing)) {
    table[[name("pooled")]] <- 50
    standing <- rep(TRUE, nrow(table))
  }
  dataset[[slot]] <- rewrite(table, which(standing), name)
  render_case(figure$report, ci,
              if (partner) "benchmark_data" else "reference_data",
              dataset, figure$case$label)
}
