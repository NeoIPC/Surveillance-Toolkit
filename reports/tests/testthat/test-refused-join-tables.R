# Pins what the Partner Report's tables print when `get_benchmark_data()`
# refuses their slot's join because the rate definitions differ: the
# department's own columns stand under the table's department-only layout, no
# reference column stands anywhere in the built table, no note of a reference
# dataset lacking the table stands — the reference holds the table, the join
# was refused — and the not-comparable callout prints under the table. A
# refused join is the join's own case, not a withheld figure's: no mark of the
# withheld index stands in these fixtures, and the reference columns stand
# empty as the refusal leaves them, so the column names alone cannot tell the
# refusal from a join that ran.
#
#   Rscript reports/tests/run-report-tests.R
#
# The render harness and the readers are `helper-report-render.R`. Its
# `render_case` stops at the table chunk while the render runs the callout
# chunk beneath it along with the table, so these cases run both through the
# shared chunk reader, in one case that leaves nothing behind for the next.

if (!requireNamespace("gt", quietly = TRUE)) {
  rlang::abort(
    "gt is required to build the Partner rate tables these tests read",
    class = "neoipc_test_package_missing")
}

# The region of a table's file that cats the not-comparable callout: the chunk
# carrying the warning fence, read through knitr's own extraction as
# `build_labelled_chunk` reads the labelled chunk. A table whose file carries
# no such chunk answers with no output at all.
build_refusal_callout <- function(report, table_file) {
  purled <- knitr::purl(report_path(report, "tables", table_file),
                        quiet = TRUE, output = tempfile(fileext = ".R"))
  lines <- readLines(purled, warn = FALSE)
  sep <- grep("^## -{4}", lines)
  if (length(sep) == 0L) return(invisible(TRUE))
  ends <- c(sep[-1L], length(lines) + 1L)
  for (hit in unique(vapply(grep(".callout-warning", lines, fixed = TRUE),
                            function(l) max(which(sep <= l)), integer(1))))
    suppressWarnings(suppressMessages(
      eval(parse(text = paste(lines[(sep[hit] + 1L):(ends[hit] - 1L)],
                              collapse = "\n")), envir = globalenv())))
  invisible(TRUE)
}

# One refused-join case: `render_case`'s flow — the setup, the data, and the
# refusals read out of the benchmark as `_setup.qmd` reads them — then the
# table chunk and the callout chunk beneath it, the table returned and the
# callout's printed text returned with it.
render_refusal_case <- function(slot, data, label, table_file) {
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup("Partner-Report", "none")
  benchmark_data <<- c(
    stats::setNames(list(data), slot),
    list(dataset_names = c("own", "ref"),
         not_comparable = data.frame(table = slot, dataset = "ref"),
         # The benchmark carries the reference's contributors whatever became
         # of the join.
         table_contributors = list(ref = data.frame(
           table = slot, abr = NA_character_, row = NA_character_,
           n_departments = 15L, n_patients = 500L))))
  # The refusals come out of the benchmark through the setup's own
  # statement, so the render's single derivation is what the case reads; a
  # change to that statement reaches these tests.
  setup_definition("Partner-Report", "not_comparable_tables")
  tbl <- build_table_chunk("Partner-Report", label)
  callout <- paste(capture.output(
    build_refusal_callout("Partner-Report", table_file)), collapse = "\n")
  list(tbl = tbl, callout = callout)
}

# A joined table in which the reference's columns stand empty: the refusal
# adds the refused dataset's columns beyond the join keys and leaves them
# empty (`.benchmark_empty_columns()` in neoipcr's R/calc-api.R), keeping
# them.
refused_join <- function(data)
  data |> dplyr::mutate(dplyr::across(dplyr::ends_with("_ref"), ~ NA_real_))

# Every table that gates its reference block on the joined slot, with the
# headers its department's own columns print, and — for the patients-exposed
# table, whose reference block the pivot renames away from the `_ref` suffix —
# the variables the reference's columns would leave behind. Each case renders
# the stored benchmark's joined slot with the reference columns emptied; the
# testing case keeps its Tested column, the secondary-BSI case its Followed up
# share.
refused_join_cases <- list(
  list(label = "tbl-incidence-density-rates",
       file = "_tbl-incidence-density-rates.qmd",
       slot = "incidence_density_rate_table",
       own_headers = c(header_en$count, header_en$rate),
       own_vars = character(0), absent_vars = character(0)),
  list(label = "tbl-risk-density-rates",
       file = "_tbl-risk-density-rates.qmd",
       slot = "usage_density_rate_table",
       own_headers = c(header_en$count, header_en$rate),
       own_vars = character(0), absent_vars = character(0)),
  list(label = "tbl-device-associated-incidence-density-rates",
       file = "_tbl-device-associated-incidence-density-rates.qmd",
       slot = "dev_ass_incidence_density_rate_table",
       own_headers = c(header_en$count, header_en$rate),
       own_vars = character(0), absent_vars = character(0)),
  list(label = "tbl-surgical-procedure-rates",
       file = "_tbl-surgical-procedure-rates.qmd",
       slot = "surgery_rate_table",
        # The surgery table's two measures print their department's count and
        # Rate for both, under internal names; the reference columns print
        # under internal names too, so they are named as absent variables
        # rather than through the `_ref` suffix.
        own_headers = c(header_en$count_no, header_en$rate),
       own_vars = c("count_share", "pooled", "count_operations",
                    "pooled_operations"),
       absent_vars = c("pooled_ref", "q1", "q2", "q3",
                       "pooled_ref_operations", "q1_ref_operations",
                       "q2_ref_operations", "q3_ref_operations")),
  list(label = "tbl-resistance-test-rate",
       file = "_tbl-resistance-test-rate.qmd",
       slot = "resistance_test_rate_table",
       own_headers = c(header_en$count, header_en$rate),
       own_vars = character(0), absent_vars = character(0)),
  list(label = "tbl-antibiotic-utilization",
       file = "_tbl-antibiotic-utilization.qmd",
       slot = "antibiotic_utilization_table",
       own_headers = c(header_en$count, header_en$rate),
       own_vars = character(0), absent_vars = character(0)),
  list(label = "tbl-ssi-rate-per-100-procedures",
       file = "_tbl-ssi-rate-per-100-procedures.qmd",
       slot = "ssi_rate_table",
       own_headers = c("SSIs", header_en$rate),
       own_vars = character(0), absent_vars = character(0)),
  list(label = "tbl-secondary-bsi-rates",
       file = "_tbl-secondary-bsi-rates.qmd",
       slot = "secondary_bsi_rate_table",
       own_headers = c(header_en$count, header_en$rate,
                       header_en$followed_up),
       own_vars = character(0), absent_vars = character(0)),
  list(label = "tbl-infectious-agent-detection-rate",
       file = "_tbl-infectious-agent-detection-rate.qmd",
       slot = "infectious_agent_detection_rate_per_inf_type_table",
       own_headers = c(header_en$count, header_en$rate, header_en$tested),
       own_vars = character(0), absent_vars = character(0)),
  list(label = "tbl-patients-exposed",
       file = "_tbl-patients-exposed.qmd",
       slot = "patients_exposed_table",
       own_headers = header_en$count,
       own_vars = c("count_exp", "rate_exp", "count_days", "rate_days"),
       absent_vars = c("pooled_exp", "pooled_days", "q1_exp", "q1_days",
                       "q2_exp", "q2_days", "q3_exp", "q3_days")),
  list(label = "tbl-agent-per-infection-rate",
       file = "_tbl-agent-per-infection-rate.qmd",
       slot = "infectious_agent_detection_rate_per_agent_table",
       own_headers = c(header_en$count, header_en$rate),
       own_vars = character(0), absent_vars = character(0)),
  list(label = "tbl-abr-infection-rate",
       file = "_tbl-abr-infection-rate.qmd",
       slot = "abr_infection_rate_table",
       own_headers = c(header_en$count, header_en$rate),
       own_vars = character(0), absent_vars = character(0)),
  list(label = "tbl-organism-resistance-rate",
       file = "_tbl-organism-resistance-rate.qmd",
       slot = "infectious_agent_resistance_rate_table",
       own_headers = c(header_en$count, header_en$rate, header_en$tested),
       own_vars = character(0), absent_vars = character(0)))

test_that("each Partner table with a refused join prints its department's rows
           alone, not the reference's columns, with neither the lacking-table
           note nor a reference block, and the callout beneath it", {
  for (case in refused_join_cases) {
    res <- render_refusal_case(
      case$slot,
      withheld_base()$benchmark[[case$slot]] |> refused_join(),
      case$label, case$file)
    shown <- shown_labels(res$tbl)
    vars <- as.character(res$tbl$`_boxhead`$var)

    # The department's own columns print.
    expect_true(all(case$own_headers %in% shown), info = case$slot)
    expect_true(all(case$own_vars %in% vars), info = case$slot)

    # No reference column prints, nor stands in the built table under any
    # name: no header prints that the department's own block does not
    # legitimately carry — the surgery table's own measures print Rate
    # themselves, like every other Partner table's — and no variable carries
    # the `_ref` suffix the join gave
    # it; the testing table's Tested share and the secondary-BSI follow-up
    # share keep their engine names under the shared header, and the exposed
    # table's pivot renames them.
    expect_false(any(setdiff(c(header_en$pooled, header_en$q1, header_en$q2,
                               header_en$q3),
                            case$own_headers) %in% shown), info = case$slot)
    expect_false(any(grepl("_ref", vars, fixed = TRUE)), info = case$slot)
    expect_false(any(case$absent_vars %in% vars), info = case$slot)

    # The refusal is not a lacking table: neither the edition's reason nor
    # the plain absence stands anywhere.
    notes <- paste(unlist(res$tbl$`_source_notes`), collapse = "\n")
    expect_equal(length(grep("carries only the tables|does not carry this table",
                             notes)), 0L, info = case$slot)

    # Who contributed to the reference says nothing of a table that shows none
    # of its figures.
    expect_no_match(notes, "departments", fixed = TRUE, info = case$slot)

    # The callout the setup promises stands under the table, naming the
    # refusal in words.
    expect_match(res$callout, "{.callout-warning}", fixed = TRUE,
                 info = case$slot)
    expect_match(res$callout, "calculated under other rate definitions",
                 fixed = TRUE, info = case$slot)
  }
})
