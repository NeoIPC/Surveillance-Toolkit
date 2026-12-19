# Pins the SSI rate tables of both reports as they render from the slot
# `helper-ssi-rate-fixtures.R` captures from neoipcr's `get_ssi_rate_table()`:
# the overall row and its three depths alone by default, the groups, strata,
# and remainders on the parameter, a group that held no procedure at 0
# procedures and no rate, the stored sparse-data flags choosing the footnotes,
# the department's figures beside the reference's in the Partner Report, its
# department-only variant without a reference block, and the no-data note
# where a dataset carries no SSI slot at all.
#
#   Rscript reports/tests/run-report-tests.R

if (!requireNamespace("gt", quietly = TRUE)) {
  # testthat turns a failed `library()` into a skip, and a skipped file
  # is green: the columns and notes these tests pin would silently go
  # unprotected wherever gt is absent, so its absence fails the suite instead.
  rlang::abort("gt is required to build the SSI rate tables these tests read")
}

# The render harness — the setup, the chunk extraction, `render_case`, and
# the table readers — is `helper-report-render.R`, shared with the
# resistance, microbiological-testing, secondary-BSI, and exposed-patients
# table tests.
notes_text <- function(tbl) {
  paste(unlist(tbl$`_footnotes`$footnotes), collapse = "\n")
}

test_that("the Reference SSI table prints the overall row and its depths,
           the rate with its interval and the SSIs present at surgery", {
  tbl <- render_case("Reference-Report", "all", "reference_data", list(
    ssi_rate_table = fixture_ssi_rate_reference()),
    label = "tbl-ssi-rate-per-100-procedures")

  # The default view holds rows 1 and 2 of §13.10.2 alone — the overall row
  # and the three depths — in the order the engine stored them.
  expect_equal(as.character(tbl$`_data`$ssi_row),
               c("Overall", "Superficial incisional", "Deep incisional",
                 "Organ/space"))

  expect_equal(shown_labels(tbl),
               c("SSIs", "Procedures", "Rate", "SSIs present at surgery"))

  # The counts print whole; the rate prints with one decimal and its gamma
  # interval spliced beside it. The interval bounds stand closed: the SSI
  # table stores none of the open-side flags the interval engine carries.
  expect_equal(unname(body_cells(tbl, "SSIs")), c("24", "16", "8", "0"))
  expect_equal(unname(body_cells(tbl, "Procedures")),
               rep("24", 4L))
  expect_equal(unname(body_cells(tbl, "Rate")),
               c("100.0 (62.3–152.1)", "66.7 (36.8–111.1)",
                 "33.3 (13.6–68.1)", "0.0 (0.0–15.4)"))
  expect_equal(unname(body_cells(tbl, "SSIs present at surgery")),
               rep("0", 4L))

  # The stored flags choose the footnotes: the overall row, whose effective
  # count of SSIs stands at or above the threshold, carries no note, while
  # the depth rows below it, every one flagged, are footnoted once. The
  # note stands on the SSIs column of the flagged rows, nowhere else.
  text <- notes_text(tbl)
  expect_match(text, "fewer than 16 independent events", fixed = TRUE)
  fn <- cell_footnotes(tbl, "SSIs")
  expect_false("1" %in% names(fn))
  expect_true(all(c("2", "3", "4") %in% names(fn)))

  # The formula footnote names the rate and its parts, the denominator
  # read from the shared surgical-procedures heading.
  expect_match(text,
               "\\frac{\\text{SSIs}}{\\text{Surgical Procedures}}",
               fixed = TRUE)
  expect_match(text, "text{Surgical Site Infection Rate", fixed = TRUE)

  # The declared widths fill the page.
  expect_equal(sum(declared_widths(tbl)), 100, tolerance = 1e-6)

  # Neither the row keys nor the stored flag reaches the page.
  expect_equal(engine_workings_shown(tbl), character(0))
  expect_false(any(c("row_kind", "level", "parent_group", "sparse_data")
                   %in% names(tbl$`_data`)))
})

test_that("the Reference SSI parameter prints the groups, strata, and
           remainders in the stored order under their shared labels", {
  tbl <- render_case("Reference-Report", "all", "reference_data", list(
    ssi_rate_table = fixture_ssi_rate_reference()),
    "tbl-ssi-rate-per-100-procedures",
    extras = list(includeSsiRateGroupsAndStrata = TRUE))

  # All fifteen stored rows, in the engine's order: groups in the fixed
  # order of §13.9.2, each group's strata and remainder beneath it, the
  # remainder labelled with its own standing label. The group labels are the
  # shared §13.9.2 names, the strata labels the four of §13.10.2 item 4.
  expect_equal(as.character(tbl$`_data`$ssi_row),
               c("Overall", "Superficial incisional", "Deep incisional",
                 "Organ/space", "Neurosurgery",
                 "Cardiac and great-vessel surgery",
                 "Non-cardiac thoracic surgery", "Abdominal surgery",
                 "Clean-contaminated", "Remaining procedures",
                 "Abdominal wall surgery",
                 "Inguinal and umbilical hernia repair",
                 "Remaining procedures",
                 "Head, neck, and upper airway surgery",
                 "Skin, soft tissue, perineal, and urogenital surgery"))

  # The remainder carries the note §13.10.2 item 4 gives it, naming what
  # stands in the row — on its stub cell only, the rows 10 and 13, not on
  # the groups or strata beside them.
  stub_notes <- tbl$`_footnotes`
  stub_notes <- stub_notes[stub_notes$locname == "stub", ]
  expect_equal(sort(unique(as.character(stub_notes$rownum))), c("10", "13"))
  expect_match(as.character(unlist(stub_notes$footnotes)),
               "Procedures in its group that stand in none of its strata",
               fixed = TRUE)
})

test_that("an empty group row prints 0 procedures and no rate", {
  tbl <- render_case("Reference-Report", "all", "reference_data", list(
    ssi_rate_table = fixture_ssi_rate_reference()),
    "tbl-ssi-rate-per-100-procedures",
    extras = list(includeSsiRateGroupsAndStrata = TRUE))

  # Neurosurgery held no procedure: the counts print 0 and the rate cell
  # stands empty, per §13.10.4's "an empty cell needs no protection".
  expect_equal(unname(body_cells(tbl, "SSIs")[5L]), "0")
  expect_equal(unname(body_cells(tbl, "Procedures")[5L]), "0")
  expect_equal(unname(body_cells(tbl, "Rate")[5L]), "—")
  expect_equal(unname(body_cells(tbl, "SSIs present at surgery")[5L]), "0")

  # The stored flag on the empty rows follows no printed figure and
  # footnotes nothing — rows 5 to 7 print no rate to explain; the group,
  # stratum, and remainder rows that do print rates carry the note (gt's
  # data row numbers, one-based over the printed rows).
  fn <- cell_footnotes(tbl, "SSIs")
  expect_false(any(c("5", "6", "7") %in% names(fn)))
  expect_true(all(c("8", "9", "10") %in% names(fn)))
})

test_that("the Partner SSI table footnotes no rate on the rows of empty
           groups, on the department's side as on the reference's", {
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    ssi_rate_table = fixture_ssi_rate_benchmark()),
    "tbl-ssi-rate-per-100-procedures",
    extras = list(includeSsiRateGroupsAndStrata = TRUE))

  # The stored flags are TRUE down the whole table, yet rows 5 to 7 —
  # the empty groups — print no rate on either side: no footnote may
  # explain a figure that is not there. The rows that do print rates, on
  # either side, carry theirs.
  own_fn <- cell_footnotes(tbl, "SSIs")
  expect_false(any(c("5", "6", "7") %in% names(own_fn)))
  expect_true(all(c("8", "9", "10") %in% names(own_fn)))
  ref_fn <- cell_footnotes(tbl, "pooled_ref")
  expect_false(any(c("5", "6", "7") %in% names(ref_fn)))
  expect_true(all(c("8", "9", "10") %in% names(ref_fn)))

  # The two remainder rows carry §13.10.2 item 4's note on their stub,
  # and the five data columns' widths fill the page.
  stub_notes <- tbl$`_footnotes`
  stub_notes <- stub_notes[stub_notes$locname == "stub", ]
  expect_equal(sort(unique(as.character(stub_notes$rownum))), c("10", "13"))
  expect_match(as.character(unlist(stub_notes$footnotes)),
               "Procedures in its group that stand in none of its strata",
               fixed = TRUE)
  expect_equal(sum(declared_widths(tbl)), 100, tolerance = 1e-6)
})

test_that("the Partner SSI interval settings separate the department's
           interval from the reference's", {
  tbl <- render_case("Partner-Report", "rate", "benchmark_data", list(
    ssi_rate_table = fixture_ssi_rate_benchmark()),
    "tbl-ssi-rate-per-100-procedures")

  # The rate setting prints the department's own interval but no pooled
  # one: the department's rate keeps its interval and the reference's
  # figure stands bare, which is what tells a wrong-side setting apart
  # from one that prints both columns with an interval.
  expect_equal(unname(body_cells(tbl, "Rate", nth = 1L)),
               c("80.0 (21.8–204.8)", "40.0 (4.8–144.5)",
                 "20.0 (0.5–111.4)", "20.0 (0.5–111.4)"))
  expect_equal(unname(body_cells(tbl, "Rate", nth = 2L)),
               c("100.0", "66.7", "33.3", "0.0"))

  # Each side's sparse footnote names the interval only when its own
  # setting prints one, read side by side so a swap between the columns
  # cannot hide in one joined text: the department's note on its count
  # column carries the interval clause, the reference's on its rate
  # column keeps the bare wording.
  own_notes <- paste(unname(cell_footnotes(tbl, "SSIs")), collapse = "\n")
  ref_notes <- paste(unname(cell_footnotes(tbl, "pooled_ref")),
                     collapse = "\n")
  expect_match(own_notes, "the rate is uncertain, as its confidence interval",
               fixed = TRUE)
  expect_match(ref_notes, "the rate is uncertain.", fixed = TRUE)
  expect_false(grepl("as its confidence interval", ref_notes, fixed = TRUE))

  # The pooled setting is the mirror: the reference's rate keeps its
  # interval and the department's stands bare.
  tbl <- render_case("Partner-Report", "pooled", "benchmark_data", list(
    ssi_rate_table = fixture_ssi_rate_benchmark()),
    "tbl-ssi-rate-per-100-procedures")
  expect_equal(unname(body_cells(tbl, "Rate", nth = 1L)),
               c("80.0", "40.0", "20.0", "20.0"))
  expect_equal(unname(body_cells(tbl, "Rate", nth = 2L)),
               c("100.0 (62.3–152.1)", "66.7 (36.8–111.1)",
                 "33.3 (13.6–68.1)", "0.0 (0.0–15.4)"))
})

test_that("the Reference SSI table takes its interval from the pooled
           setting, whose name the table's own column answers to", {
  tbl <- render_case("Reference-Report", "pooled", "reference_data", list(
    ssi_rate_table = fixture_ssi_rate_reference()),
    "tbl-ssi-rate-per-100-procedures")
  expect_equal(unname(body_cells(tbl, "Rate")),
               c("100.0 (62.3–152.1)", "66.7 (36.8–111.1)",
                 "33.3 (13.6–68.1)", "0.0 (0.0–15.4)"))

  # The footnote names the interval too, since this setting prints one.
  expect_match(notes_text(tbl), "as its confidence interval shows",
               fixed = TRUE)

  tbl <- render_case("Reference-Report", "rate", "reference_data", list(
    ssi_rate_table = fixture_ssi_rate_reference()),
    "tbl-ssi-rate-per-100-procedures")
  expect_equal(unname(body_cells(tbl, "Rate")),
               c("100.0", "66.7", "33.3", "0.0"))

  # Without the pooled interval printed, the footnote keeps the bare
  # wording: the setting names the table's own interval, and the table
  # stores only that one.
  notes <- notes_text(tbl)
  expect_match(notes, "the rate is uncertain.", fixed = TRUE)
  expect_false(grepl("as its confidence interval", notes, fixed = TRUE))
})

test_that("the Partner SSI table prints the department beside the reference", {
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    ssi_rate_table = fixture_ssi_rate_benchmark()),
    "tbl-ssi-rate-per-100-procedures")

  expect_equal(as.character(tbl$`_data`$ssi_row),
               c("Overall", "Superficial incisional", "Deep incisional",
                 "Organ/space"))

  # The department's block first, the reference's rate beside it — the
  # department's own counts and interval against the reference's, as the
  # Partner Report's other rate tables compare them. `spanner_members()`
  # names variables, not labels: the department's columns carry their header
  # text as their name, while the reference's keeps the engine's join name
  # and only takes the Rate heading through `cols_label()` — two columns
  # cannot share a variable name.
  expect_equal(names(spanner_members(tbl)), c("Your data", "Reference data"))
  expect_equal(spanner_members(tbl)[["Your data"]],
               c("SSIs", "Procedures", "Rate", "SSIs present at surgery"))
  expect_equal(spanner_members(tbl)[["Reference data"]], "pooled_ref")
  expect_equal(shown_labels(tbl),
               c("SSIs", "Procedures", "Rate", "SSIs present at surgery",
                 "Rate"))

  # The two sides' fixture figures differ, so a table reading the wrong
  # side of the join could not print both cells below.
  expect_equal(unname(body_cells(tbl, "SSIs")), c("4", "2", "1", "1"))
  expect_equal(unname(body_cells(tbl, "Procedures")), rep("5", 4L))
  expect_equal(unname(body_cells(tbl, "Rate", nth = 1L)),
               c("80.0 (21.8–204.8)", "40.0 (4.8–144.5)",
                 "20.0 (0.5–111.4)", "20.0 (0.5–111.4)"))
  expect_equal(unname(body_cells(tbl, "SSIs present at surgery")),
               rep("0", 4L))
  expect_equal(unname(body_cells(tbl, "Rate", nth = 2L)),
               c("100.0 (62.3–152.1)", "66.7 (36.8–111.1)",
                 "33.3 (13.6–68.1)", "0.0 (0.0–15.4)"))

  # Every one of the department's rows rests on fewer events than the
  # threshold; the reference's overall row does not, and the notes name the
  # threshold once over all the flagged rows.
  expect_match(notes_text(tbl), "fewer than 16 independent events",
               fixed = TRUE)

  # The formula footnote names the rate and its parts on this side too,
  # and the widths over the five data columns fill the page.
  expect_match(notes_text(tbl),
               "\\frac{\\text{SSIs}}{\\text{Surgical Procedures}}",
               fixed = TRUE)
  expect_equal(sum(declared_widths(tbl)), 100, tolerance = 1e-6)
  expect_equal(engine_workings_shown(tbl), character(0))
})

test_that("the Partner SSI table of a benchmark without a reference prints
           the department's block alone", {
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    ssi_rate_table = fixture_ssi_rate_benchmark_without_reference()),
    "tbl-ssi-rate-per-100-procedures")

  expect_equal(names(spanner_members(tbl)), "Your data")
  expect_equal(shown_labels(tbl),
               c("SSIs", "Procedures", "Rate", "SSIs present at surgery"))
  expect_equal(unname(body_cells(tbl, "Rate")),
               c("80.0 (21.8–204.8)", "40.0 (4.8–144.5)",
                 "20.0 (0.5–111.4)", "20.0 (0.5–111.4)"))

  # Four data columns now: the widths still fill the page.
  expect_equal(sum(declared_widths(tbl)), 100, tolerance = 1e-6)
})

test_that("the Partner SSI table prints its no-data note for a join that
           carries the reference's table alone", {
  # The department's side of the slot missing, the reference's stored:
  # the name check is what turns this into the brief note — the figures
  # the table would print are not there to print.
  partial <- fixture_ssi_rate_benchmark()
  partial$pooled_own <- NULL
  tbl <- NULL
  printed <- capture.output(
    tbl <- render_case("Partner-Report", "all", "benchmark_data",
                       list(ssi_rate_table = partial),
                       label = "tbl-ssi-rate-per-100-procedures"))
  expect_null(tbl)
  expect_match(paste(printed, collapse = "\n"),
               "No surgical site infection data available for these report settings.",
               fixed = TRUE)
})

test_that("the Partner SSI table prints its no-data note for a stored
           dataset without the slot", {
  tbl <- NULL
  printed <- capture.output(
    tbl <- render_case("Partner-Report", "all", "benchmark_data", list(),
                       label = "tbl-ssi-rate-per-100-procedures"))
  expect_null(tbl)
  expect_match(paste(printed, collapse = "\n"),
               "No surgical site infection data available for these report settings.",
               fixed = TRUE)
})

test_that("the Reference SSI table prints its no-data note for a stored
           dataset without the slot", {
  tbl <- NULL
  printed <- capture.output(
    tbl <- render_case("Reference-Report", "all", "reference_data", list(),
                       label = "tbl-ssi-rate-per-100-procedures"))
  expect_null(tbl)
  expect_match(paste(printed, collapse = "\n"),
               "No surgical site infection data available for these report settings.",
               fixed = TRUE)
})

test_that("the surgical section shows when either of its tables prints", {
  local((function() {
    leaked <- c("params", "show_section_surgical")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    params <<- list(includeSurgicalProcedureRateTable = FALSE,
                    includeSsiRateTable = TRUE)
    setup_definition("Reference-Report", "show_section_surgical")
    expect_true(show_section_surgical)
    params <<- list(includeSurgicalProcedureRateTable = TRUE,
                    includeSsiRateTable = FALSE)
    setup_definition("Reference-Report", "show_section_surgical")
    expect_true(show_section_surgical)
    params <<- list(includeSurgicalProcedureRateTable = FALSE,
                    includeSsiRateTable = FALSE)
    setup_definition("Reference-Report", "show_section_surgical")
    expect_false(show_section_surgical)
    install_render_setup("Partner-Report", "none")
    params <<- list(includeSurgicalProcedureRateTable = FALSE,
                    includeSsiRateTable = TRUE)
    setup_definition("Partner-Report", "show_section_surgical")
    expect_true(show_section_surgical)
  })())
})
