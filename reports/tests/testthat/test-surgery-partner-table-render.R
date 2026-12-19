# Pins the Partner surgery table as it renders from the joined two-measure
# benchmark tables the generator stores in `reports/tests/fixtures/surgery-tables.rds`:
# the department's own count and pooled figure of each measure under "Your
# data", the reference's pooled figure and quartiles under "Reference data",
# both under the measure's spanner, the share carrying its intervals while the
# operations print bare, the sparse notes under each measure's own count, the
# department-only join without any reference block, and the no-data note where
# the dataset carries no slot. The outlier notes are pinned in their own tests
# on the scenarios the generator designed for them: the share scenario carries
# share outliers above and below the reference range, the operations scenario
# operations outliers above and below it and share outliers below it, so a
# note joining two names and one joining three to four occur.
#
#   Rscript reports/tests/run-report-tests.R

if (!requireNamespace("gt", quietly = TRUE)) {
  rlang::abort("gt is required to build the surgery tables these tests read")
}

# One Partner case like `render_case`, but also answering the outlier state the
# table's chunk computes beside the gt object: the callout block is a separate
# asis chunk the harness does not evaluate, so the chunk's outlier texts are
# read out of the case's environment before it is cleaned.
# `localize_procedure_groups` and `join_group_names` are read out of the
# report's _setup.qmd like the width helpers, as the chunk calls both.
render_partner_case <- function(ci, table) {
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup("Partner-Report", ci)
  setup_definition("Partner-Report", "localize_procedure_groups")
  setup_definition("Partner-Report", "join_group_names")
  # The surgery chunk classifies each measure with the outlier framework, which
  # the render's _setup.qmd sources whole at its top. The harness pulls the
  # width helpers from _setup.qmd by name but not this standalone file, so it is
  # sourced whole here too — the same code the render loads.
  source(report_path("Partner-Report", "metric-states.R"), local = FALSE)
  assign("benchmark_data", list(surgery_rate_table = table),
         envir = globalenv())
  # The chunk reads whether its table prints from `_setup.qmd`, as the
  # section's introduction does; pull that same reading for the case.
  setup_definition("Partner-Report", "surgery_table_state")
  tbl <- build_table_chunk("Partner-Report", "tbl-surgical-procedure-rates")
  list(
    tbl = tbl,
    outlier_texts = get0("surgery_outlier_texts", envir = globalenv()),
    check = get0("check_outlier_interpretation", envir = globalenv()))
}

test_that("the Partner surgery table renders both measures with the reference
           beside them and finds no outlier in a department within range", {
  case <- render_partner_case("all",
                              surgery_engine_fixtures$benchmark$with_reference$surgery_rate_table)
  tbl <- case$tbl

  # The nine rows in the engine's fixed factor order, under the shared group
  # labels and the table block's overall label.
  expect_equal(as.character(tbl$`_data`$pro_cat),
               c("Overall", "Neurosurgery", "Cardiac and great-vessel surgery",
                 "Non-cardiac thoracic surgery", "Abdominal surgery",
                 "Abdominal wall surgery", "Inguinal and umbilical hernia repair",
                 "Head, neck, and upper airway surgery",
                 "Skin, soft tissue, perineal, and urogenital surgery"))

  # Per measure: the department's No. and Pooled under "Your data", the
  # reference's Pooled and quartiles under "Reference data".
  expect_equal(shown_labels(tbl),
               c(header_en$count_no, header_en$pooled, header_en$pooled,
                 header_en$q1, header_en$q2, header_en$q3,
                 header_en$count_no, header_en$pooled, header_en$pooled,
                 header_en$q1, header_en$q2, header_en$q3))
  # The declared fixed widths must sum to 100: gt's LaTeX writer turns each
  # width into a fraction of \linewidth and never scales them up to
  # table.width, so an unused share becomes space between the columns and the
  # narrow columns overflow.
  expect_equal(sum(declared_widths(tbl)), 100, tolerance = 1e-6)
  sm <- spanner_members(tbl)
  expect_equal(sm[["Patients operated on (%)"]],
               c("count_share", "pooled", "pooled_ref", "q1", "q2", "q3"))
  expect_equal(sm[["Operations per patient operated on"]],
               c("count_operations", "pooled_operations",
                 "pooled_ref_operations", "q1_ref_operations",
                 "q2_ref_operations", "q3_ref_operations"))
  expect_equal(sm[["Your data"]], c("count_share", "pooled"))
  expect_equal(sm[["Reference data"]][1:4],
               c("pooled_ref", "q1", "q2", "q3"))

  # gt prints a spanner of the higher level above the lower one's: the two
  # measures stand over the four side spanners, as in every other benchmarked
  # table. The side spanners of the operations measure carry the same labels
  # as the share's, which the label-keyed lookup above cannot tell apart, so
  # the built table's spanner frame pins the levels and the operations sides'
  # members and labels: spanners nested the other way round, or an exchange
  # of own and reference figures there, would leave these lines.
  sp <- tbl$`_spanners`
  lab <- as.character(sp$spanner_label)
  lvl <- vapply(seq_len(nrow(sp)), function(i) sp$spanner_level[[i]], integer(1))
  measures <- which(lab %in% c("Patients operated on (%)",
                               "Operations per patient operated on"))
  expect_length(measures, 2L)
  expect_equal(lvl[measures], c(2L, 2L))
  sides <- which(lab %in% c("Your data", "Reference data"))
  expect_length(sides, 4L)
  expect_equal(lvl[sides], rep(1L, 4))
  own_ops <- sides[vapply(sides, function(i)
    "count_operations" %in% as.character(sp$vars[[i]]), logical(1))]
  expect_length(own_ops, 1L)
  expect_equal(lab[own_ops], "Your data")
  expect_equal(as.character(sp$vars[[own_ops]]),
               c("count_operations", "pooled_operations"))
  ref_ops <- sides[vapply(sides, function(i)
    "q3_ref_operations" %in% as.character(sp$vars[[i]]), logical(1))]
  expect_length(ref_ops, 1L)
  expect_equal(lab[ref_ops], "Reference data")
  expect_equal(as.character(sp$vars[[ref_ops]]),
               c("pooled_ref_operations", "q1_ref_operations",
                 "q2_ref_operations", "q3_ref_operations"))

  # Each measure's "No." is its own Counted: the patients operated on, then the
  # procedures. The department has two patients operated and three procedures,
  # both in neurosurgery and hernia repair — the procedures split two and one.
  expect_equal(unname(body_cells(tbl, header_en$count_no, nth = 1L)),
               c("2", "2", "0", "0", "0", "0", "1", "0", "0"))
  expect_equal(unname(body_cells(tbl, header_en$count_no, nth = 2L)),
               c("3", "2", "0", "0", "0", "0", "1", "0", "0"))

  # The department's share carries its interval; the reference's pooled share
  # carries its own where it stands. The share quartiles are pinned per
  # column; the operations print bare throughout, own and reference alike,
  # and their quartiles stand em-dashed on every row, since this scenario
  # shows no operations quartiles anywhere.
  expect_equal(unname(body_cells(tbl, header_en$pooled, nth = 1L)[1]),
               "33.3 (4.3–77.7)")
  expect_equal(unname(body_cells(tbl, header_en$pooled, nth = 2L)[1]),
               "31.0 (14.7–51.6)")
  expect_equal(unname(body_cells(tbl, header_en$q1, nth = 1L)[1]), "16.7")
  expect_equal(unname(body_cells(tbl, header_en$q2, nth = 1L)[7]), "16.7")
  expect_equal(unname(body_cells(tbl, header_en$q3, nth = 1L)[1]), "50.0")
  expect_equal(unname(body_cells(tbl, header_en$pooled, nth = 3L)[1]), "1.5")
  expect_equal(unname(body_cells(tbl, header_en$pooled, nth = 4L)[1]), "1.1")
  expect_equal(unname(body_cells(tbl, header_en$pooled, nth = 4L)[2]), "1.0")
  expect_equal(unname(body_cells(tbl, header_en$pooled, nth = 4L)[7]), "1.1")
  expect_equal(unname(body_cells(tbl, header_en$q1, nth = 2L)), rep("—", 9L))
  expect_equal(unname(body_cells(tbl, header_en$q2, nth = 2L)), rep("—", 9L))
  expect_equal(unname(body_cells(tbl, header_en$q3, nth = 2L)), rep("—", 9L))
  bare <- unlist(list(
    body_cells(tbl, header_en$pooled, nth = 3L),
    body_cells(tbl, header_en$pooled, nth = 4L),
    body_cells(tbl, header_en$q1, nth = 2L),
    body_cells(tbl, header_en$q3, nth = 2L)))
  expect_false(any(grepl("(", bare, fixed = TRUE)))

  # A zero share splices nothing the reference does not have: the department's
  # zero row carries its own interval, while the reference's zero pooled figure
  # prints bare because its confidence bounds are absent — merging a figure
  # into an interval whose bounds are absent would print substituted dashes
  # between the parentheses. The reference's own quartiles stand bare where the
  # display test hid them.
  expect_equal(unname(body_cells(tbl, header_en$pooled, nth = 1L)[3]),
               "0.0 (0.0–45.9)")
  expect_equal(unname(body_cells(tbl, header_en$pooled, nth = 2L)[3]), "0.0")
  expect_equal(unname(body_cells(tbl, header_en$pooled, nth = 2L)[7]),
               "21.4 (4.8–50.4)")
  expect_equal(unname(body_cells(tbl, header_en$q2, nth = 1L)[3]), "—")
  expect_equal(unname(body_cells(tbl, header_en$pooled, nth = 3L)[3]), "—")

  # The sparse note under each measure's own count where the engine's flag
  # marks a non-missing figure. The share's denominator is patients, not
  # events, so it stands on its own sentence, naming the threshold and the
  # unit and pointing at the interval it prints; it covers all nine rows,
  # since the six-patient denominator flags every share the table prints. The
  # operations' note keeps the event wording, bare of the interval sentence,
  # on the three rows that print a figure of their own.
  share_sparse <- cell_footnotes(tbl, "count_share")
  ops_sparse <- cell_footnotes(tbl, "count_operations")
  expect_setequal(names(share_sparse), as.character(1:9))
  expect_true(all(share_sparse == paste0(
    "The equivalent of fewer than 16 independent patients in the ",
    "denominator; the share is uncertain, as its confidence interval ",
    "shows.")))
  expect_setequal(names(ops_sparse), c("1", "2", "7"))
  expect_true(all(ops_sparse ==
    "The equivalent of fewer than 16 independent events; the rate is uncertain."))

  # The footnotes, each pinned by enough of its text to tell it from its
  # sibling: the two "No." definitions, the two department rate notes, the two
  # reference pooled notes, the definition and the counting rule.
  notes <- paste(unlist(tbl$`_footnotes`$footnotes), collapse = "\n")
  expect_match(notes,
               "of the row's group, of any group in the overall row",
               fixed = TRUE)
  expect_match(notes, "surgical procedures of the row's group, each counted once",
               fixed = TRUE)
  expect_match(notes,
               "share of your department's patients with at least 1 surgical",
               fixed = TRUE)
  expect_match(notes,
               "operations per patient your department operated on in the",
               fixed = TRUE)
  expect_match(notes, paste0("The share of patients with at least 1 surgical ",
                             "procedure of the row's group, calculated across ",
                             "all departments in the reference data."),
               fixed = TRUE)
  expect_match(notes, paste0("The operations per patient operated on in the ",
                             "row's group, calculated across all departments ",
                             "in the reference data."), fixed = TRUE)
  expect_match(notes, "A surgical procedure makes at least 1 incision",
               fixed = TRUE)
  expect_match(notes, "Each procedure counts once, by all its codes",
               fixed = TRUE)

  # The department sits inside the reference's share range on both measures, so
  # the interpretation runs — the reference is there to read — and no note
  # stands.
  expect_identical(case$check, TRUE)
  expect_length(case$outlier_texts, 0L)
})

test_that("the Partner surgery table drops the intervals the configuration
           leaves out", {
  case <- render_partner_case("none",
                              surgery_engine_fixtures$benchmark$with_reference$surgery_rate_table)
  tbl <- case$tbl
  expect_equal(shown_labels(tbl),
               c(header_en$count_no, header_en$pooled, header_en$pooled,
                 header_en$q1, header_en$q2, header_en$q3,
                 header_en$count_no, header_en$pooled, header_en$pooled,
                 header_en$q1, header_en$q2, header_en$q3))
  bare <- unlist(list(
    body_cells(tbl, header_en$pooled, nth = 1L),
    body_cells(tbl, header_en$pooled, nth = 2L),
    body_cells(tbl, header_en$q1, nth = 1L)))
  expect_false(any(grepl("(", bare, fixed = TRUE)))
  expect_equal(unname(body_cells(tbl, header_en$pooled, nth = 1L)[1]), "33.3")
  expect_equal(unname(body_cells(tbl, header_en$q3, nth = 1L)[7]), "41.7")
  # The share's sparse note takes the no-interval variant once its interval
  # leaves the table, dropping the clause that points at it.
  share_sparse <- cell_footnotes(tbl, "count_share")
  expect_setequal(names(share_sparse), as.character(1:9))
  expect_true(all(share_sparse ==
    "The equivalent of fewer than 16 independent patients in the denominator; the share is uncertain."))
})

test_that("the Partner surgery table renders the department-only join without
           any reference block or outlier note", {
  case <- render_partner_case("all",
                              surgery_engine_fixtures$benchmark$without_reference$surgery_rate_table)
  tbl <- case$tbl
  expect_equal(shown_labels(tbl),
               c(header_en$count_no, header_en$pooled,
                 header_en$count_no, header_en$pooled))
  expect_equal(sum(declared_widths(tbl)), 100, tolerance = 1e-6)
  sm <- spanner_members(tbl)
  expect_equal(names(sm),
               c("Patients operated on (%)", "Operations per patient operated on"))
  expect_equal(sm[["Patients operated on (%)"]], c("count_share", "pooled"))
  expect_equal(unname(body_cells(tbl, header_en$pooled, nth = 1L)[1]),
               "33.3 (4.3–77.7)")
  expect_equal(unname(body_cells(tbl, header_en$pooled, nth = 2L)[1]), "1.5")
  expect_length(case$outlier_texts, 0L)
  expect_identical(case$check, FALSE)
})

test_that("the Partner surgery table prints its no-data note for a stored
           dataset it cannot read a table from", {
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup("Partner-Report", "all")
  assign("benchmark_data", list(), envir = globalenv())
  setup_definition("Partner-Report", "surgery_table_state")
  tbl <- NULL
  printed <- capture.output(
    tbl <- build_table_chunk("Partner-Report", "tbl-surgical-procedure-rates"))
  expect_null(tbl)
  expect_match(paste(printed, collapse = "\n"),
               "No surgical procedure data available for this report.",
               fixed = TRUE)
})

test_that("the Partner surgery table names the older release for a stored
           dataset whose slot holds the single-rate table", {
  # NEOIPC-PERMANENT(dataset-format): see the reading in the table chunk.
  # The engine that stored this shape filled the slot with its one measure
  # of rate over procedures, the columns neoipcr's table held before the two
  # measures, down to the last commit of that era; the department's own share
  # columns the reading needs are absent. The department did have operations,
  # so the reading says which form the data stand in instead of claiming
  # there are none.
  old_shape <- tibble::tibble(
    pro_cat = c("overall", "neurosurgery"),
    n_own = c(30L, 4L),
    rate_own = c(12.5, 8.3),
    ci_lower_own = c(8.0, 1.1), ci_upper_own = c(14.7, 25.5),
    q1_own = c(9.0, 9.0), q2_own = c(11.0, 11.0), q3_own = c(14.0, 14.0))
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup("Partner-Report", "all")
  assign("benchmark_data", list(surgery_rate_table = old_shape),
         envir = globalenv())
  setup_definition("Partner-Report", "surgery_table_state")
  tbl <- NULL
  printed <- capture.output(
    tbl <- build_table_chunk("Partner-Report", "tbl-surgical-procedure-rates"))
  expect_null(tbl)
  expect_match(paste(printed, collapse = "\n"),
               paste0("The surgical procedure data were saved by an earlier ",
                      "release in a form this report cannot show."),
               fixed = TRUE)
})

test_that("the Partner surgery table names the older release for a stored
           dataset whose slot holds the released single-rate table", {
  # Coverage pin, green on the current code: the case above builds the older
  # table neoipcr's tests used, while the release stored the pooled figure
  # under `pooled_own`; the reading accepts either name, and this pins the
  # released one.
  released_shape <- tibble::tibble(
    pro_cat = c("overall", "neurosurgery"),
    n_own = c(30L, 4L),
    pooled_own = c(12.5, 8.3),
    ci_lower_own = c(8.0, 1.1), ci_upper_own = c(14.7, 25.5),
    q1_own = c(9.0, 9.0), q2_own = c(11.0, 11.0), q3_own = c(14.0, 14.0))
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup("Partner-Report", "all")
  assign("benchmark_data", list(surgery_rate_table = released_shape),
         envir = globalenv())
  setup_definition("Partner-Report", "surgery_table_state")
  tbl <- NULL
  printed <- capture.output(
    tbl <- build_table_chunk("Partner-Report", "tbl-surgical-procedure-rates"))
  expect_null(tbl)
  expect_match(paste(printed, collapse = "\n"),
               paste0("The surgical procedure data were saved by an earlier ",
                      "release in a form this report cannot show."),
               fixed = TRUE)
})

# The gate is the decision recorded by the merge; the note the reader sees is
# a separate callout chunk after the table, as in every other benchmarked
# table whose reference the merge refused. Driving that chunk asserts the note
# prints: dropping the chunk's cat() turns this red while the gate stays green.
test_that("the Partner surgery table prints the not-comparable callout when the merge refused its reference", {
  bm <- surgery_engine_fixtures$benchmark$without_reference
  bm$not_comparable <- data.frame(table = "surgery_rate_table",
                                  stringsAsFactors = FALSE)
  printed <- capture.output(
    render_case("Partner-Report", "all", "benchmark_data", bm,
                label = "not_comparable_surgical_procedures",
                table = "tbl-surgical-procedure-rates", preceding = FALSE))
  joined <- paste(printed, collapse = "\n")
  expect_match(joined, "{.callout-warning}", fixed = TRUE)
  expect_match(joined, "calculated under other rate definitions", fixed = TRUE)
})

test_that("the Partner surgery table prints its no-data note for a dataset
           whose two-measure slot records no operations", {
  # The two-measure shape, so the sentence naming an older release is wrong
  # here: the department simply has no surgical procedures.
  stored <-
    surgery_engine_fixtures$benchmark$without_reference$surgery_rate_table
  expect_true(all(c("n_patients_operated_own", "n_operations_own") %in%
                    names(stored)))
  no_operations <- dplyr::mutate(
    stored, n_patients_operated_own = 0L, n_operations_own = 0L)
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup("Partner-Report", "all")
  assign("benchmark_data", list(surgery_rate_table = no_operations),
         envir = globalenv())
  setup_definition("Partner-Report", "surgery_table_state")
  tbl <- NULL
  printed <- capture.output(
    tbl <- build_table_chunk("Partner-Report", "tbl-surgical-procedure-rates"))
  expect_null(tbl)
  expect_match(paste(printed, collapse = "\n"),
               "No surgical procedure data available for this report.",
               fixed = TRUE)
})

test_that("the Partner surgery table names the older release for a stored
           dataset whose slot holds the two-measure table without the
           sparse-data flags", {
  # NEOIPC-PERMANENT(dataset-format): see the reading in the table chunk.
  # The Reference Report's shape check names the sparse-data flags among the
  # columns of the current two-measure table; a stored side that lacks them
  # is an older form, and reading it as a current table loses the sparse
  # footnotes silently.
  stored <-
    surgery_engine_fixtures$benchmark$without_reference$surgery_rate_table
  expect_true(all(c("sparse_data_share_own", "sparse_data_operations_own") %in%
                    names(stored)))
  no_flags <- dplyr::select(
    stored, -dplyr::any_of(c("sparse_data_share_own",
                             "sparse_data_operations_own")))
  expect_false("sparse_data_share_own" %in% names(no_flags))
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup("Partner-Report", "all")
  # The chunk's table path classifies through the outlier framework, which the
  # render's _setup.qmd sources whole; loaded here so an older shape wrongly
  # read as current fails on the rendering, not on a missing helper.
  source(report_path("Partner-Report", "metric-states.R"), local = FALSE)
  assign("benchmark_data", list(surgery_rate_table = no_flags),
         envir = globalenv())
  setup_definition("Partner-Report", "surgery_table_state")
  tbl <- NULL
  printed <- capture.output(
    tbl <- build_table_chunk("Partner-Report", "tbl-surgical-procedure-rates"))
  expect_null(tbl)
  expect_match(paste(printed, collapse = "\n"),
               paste0("The surgical procedure data were saved by an earlier ",
                      "release in a form this report cannot show."),
               fixed = TRUE)
})

test_that("the Partner surgery table names the older release for a stored
           dataset whose two-measure own side lacks the operations pooled
           figure", {
  # NEOIPC-PERMANENT(dataset-format): see the reading in the table chunk.
  # A side missing one column the table path reads would otherwise render
  # with that measure's sparse marks silently dropped; the shape check
  # names it, as the Reference Report's check names every column it reads.
  stored <-
    surgery_engine_fixtures$benchmark$without_reference$surgery_rate_table
  expect_true("pooled_operations_own" %in% names(stored))
  no_pooled_ops <- dplyr::select(
    stored, -dplyr::any_of("pooled_operations_own"))
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup("Partner-Report", "all")
  source(report_path("Partner-Report", "metric-states.R"), local = FALSE)
  assign("benchmark_data", list(surgery_rate_table = no_pooled_ops),
         envir = globalenv())
  setup_definition("Partner-Report", "surgery_table_state")
  tbl <- NULL
  printed <- capture.output(
    tbl <- build_table_chunk("Partner-Report", "tbl-surgical-procedure-rates"))
  expect_null(tbl)
  expect_match(paste(printed, collapse = "\n"),
               paste0("The surgical procedure data were saved by an earlier ",
                      "release in a form this report cannot show."),
               fixed = TRUE)
})

test_that("the Partner surgery table names the older release for a stored
           dataset whose own side holds the operations measure without the
           share measure", {
  # NEOIPC-PERMANENT(dataset-format): see the reading in the table chunk.
  # Such a side records operations, so the no-data sentence would claim the
  # department had none; the reading names the older release instead.
  stored <-
    surgery_engine_fixtures$benchmark$without_reference$surgery_rate_table
  expect_true(all(c("pooled_share_own", "pooled_operations_own") %in%
                    names(stored)))
  operations_only <- dplyr::select(
    stored, -dplyr::any_of(c("pooled_share_own", "ci_lower_share_own",
                             "ci_upper_share_own", "sparse_data_share_own")))
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup("Partner-Report", "all")
  source(report_path("Partner-Report", "metric-states.R"), local = FALSE)
  assign("benchmark_data", list(surgery_rate_table = operations_only),
         envir = globalenv())
  setup_definition("Partner-Report", "surgery_table_state")
  tbl <- NULL
  printed <- capture.output(
    tbl <- build_table_chunk("Partner-Report", "tbl-surgical-procedure-rates"))
  expect_null(tbl)
  expect_match(paste(printed, collapse = "\n"),
               paste0("The surgical procedure data were saved by an earlier ",
                      "release in a form this report cannot show."),
               fixed = TRUE)
})

test_that("localize_procedure_groups names the groups the shared block holds
           and leaves a code it has not caught up with standing", {
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup("Partner-Report", "all")
  setup_definition("Partner-Report", "localize_procedure_groups")
  expect_equal(
    unname(localize_procedure_groups(
      c("abdominal_surgery", "retina_procedures"), sR)),
    c(sR$procedure_groups$abdominal_surgery, "retina_procedures"))
})

test_that("join_group_names joins the names with the string layer's own
           conjunction and list pattern, not English ones", {
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup("Partner-Report", "all")
  setup_definition("Partner-Report", "join_group_names")
  names_three <- c("Allogeneic transplant", "Cardiac surgery", "Neurosurgery")

  # English: the shared conjunction for two names, the serial comma of a
  # longer list.
  expect_identical(join_group_names(names_three[1:2], sR),
                   "Allogeneic transplant and Cardiac surgery")
  expect_identical(join_group_names(names_three, sR),
                   "Allogeneic transplant, Cardiac surgery, and Neurosurgery")
  expect_identical(join_group_names("Neurosurgery", sR), "Neurosurgery")

  # A translated layer decides both the conjunction and the pattern a list of
  # three or more follows; the join carries neither English "and" nor
  # English-only list punctuation through it.
  sR_de <- modifyList(sR, list(headerList = modifyList(
    sR$headerList,
    list(and = " und ", listJoin = "{rest} sowie {last}"))))
  expect_identical(join_group_names(names_three[1:2], sR_de),
                   "Allogeneic transplant und Cardiac surgery")
  expect_identical(join_group_names(names_three, sR_de),
                   "Allogeneic transplant, Cardiac surgery sowie Neurosurgery")

  # The separator among the names before the last is a string of its own: a
  # layer that lists with the ideographic comma prints it between them and
  # no English comma.
  sR_zh <- modifyList(sR, list(headerList = modifyList(
    sR$headerList,
    list(listJoin = "{rest}及{last}", listSeparator = "、"))))
  expect_identical(join_group_names(names_three, sR_zh),
                   "Allogeneic transplant、Cardiac surgery及Neurosurgery")
})

test_that("the share outlier notes join their groups with the string layer's
           conjunction", {
  # The share scenario's department departs from the reference on the share
  # alone: above the range in abdominal wall surgery and hernia repair, a pair
  # joined by the conjunction resource, and below it in three groups, a list
  # the English layer's serial-comma pattern joins. No group shows the
  # reference's operations quartiles in this scenario, so no operations note
  # can stand.
  case <- render_partner_case(
    "all",
    surgery_engine_fixtures$benchmark$with_share_outliers$surgery_rate_table)
  expect_identical(case$check, TRUE)
  expect_length(case$outlier_texts, 2L)
  expect_match(case$outlier_texts[1], paste0(
    "The share of patients operated on is above the reference range in ",
    "Abdominal wall surgery and Inguinal and umbilical hernia repair. ",
    "This may reflect a higher-acuity case mix or a surgical referral ",
    "centre profile."), fixed = TRUE)
  expect_match(case$outlier_texts[2], paste0(
    "The share of patients operated on is below the reference range in ",
    "Cardiac and great-vessel surgery, Head, neck, and upper airway ",
    "surgery, and Skin, soft tissue, perineal, and urogenital surgery. ",
    "This may reflect patients transferred elsewhere for surgery."),
    fixed = TRUE)
  expect_false(any(grepl("Operations per patient", case$outlier_texts,
                         fixed = TRUE)))
})

test_that("the operations outlier notes carry their own departing groups and
           the overall row never joins one", {
  # The operations scenario's department departs on both measures: every one
  # of its four procedure groups with patients sits below the reference's
  # share range — a four-name list — while its operations stand above it in
  # abdominal wall surgery and hernia repair and below it in cardiac and
  # head-and-neck surgery. The department's overall share is below the
  # reference range too, but the overall row is no procedure group, so the
  # notes name four groups without it.
  case <- render_partner_case(
    "all",
    surgery_engine_fixtures$benchmark$with_operations_outliers$surgery_rate_table)
  expect_length(case$outlier_texts, 3L)
  expect_match(case$outlier_texts[1], paste0(
    "The share of patients operated on is below the reference range in ",
    "Cardiac and great-vessel surgery, Abdominal wall surgery, Inguinal and ",
    "umbilical hernia repair, and Head, neck, and upper airway surgery. ",
    "This may reflect patients transferred elsewhere for surgery."),
    fixed = TRUE)
  expect_match(case$outlier_texts[2], paste0(
    "Operations per patient operated on are above the reference range in ",
    "Abdominal wall surgery and Inguinal and umbilical hernia repair. ",
    "This may reflect complex cases or staged and repeated procedures."),
    fixed = TRUE)
  expect_match(case$outlier_texts[3], paste0(
    "Operations per patient operated on are below the reference range in ",
    "Cardiac and great-vessel surgery and Head, neck, and upper airway ",
    "surgery. This may reflect fewer staged or repeated procedures."),
    fixed = TRUE)
  expect_false(any(grepl("Overall", case$outlier_texts, fixed = TRUE)))

  # The reference's operations quartiles stand bare where this scenario shows
  # them; the operations measure prints no intervals. The cardiac row pins
  # three distinct quartile points — an exchange of the quartile columns
  # breaks one of the three — and the abdominal wall row, uniform across the
  # reference departments, stands 3.0 on all three.
  tbl <- case$tbl
  expect_equal(unname(body_cells(tbl, header_en$q1, nth = 2L)[3]), "2.5")
  expect_equal(unname(body_cells(tbl, header_en$q2, nth = 2L)[3]), "3.0")
  expect_equal(unname(body_cells(tbl, header_en$q3, nth = 2L)[3]), "3.5")
  expect_equal(unname(body_cells(tbl, header_en$q3, nth = 2L)[7]), "3.5")
  expect_equal(unname(body_cells(tbl, header_en$q1, nth = 2L)[6]), "3.0")
  expect_equal(unname(body_cells(tbl, header_en$q2, nth = 2L)[6]), "3.0")
  expect_equal(unname(body_cells(tbl, header_en$q3, nth = 2L)[6]), "3.0")
  ops_quartiles <- unlist(list(
    body_cells(tbl, header_en$q1, nth = 2L),
    body_cells(tbl, header_en$q2, nth = 2L),
    body_cells(tbl, header_en$q3, nth = 2L)))
  expect_false(any(grepl("(", ops_quartiles, fixed = TRUE)))
})
