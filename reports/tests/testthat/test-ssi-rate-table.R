# Pins the SSI rate tables of both reports as they render from the shapes
# `helper-ssi-rate-fixtures.R` captures from neoipcr: the overall row and its
# three depths alone by default, the groups, strata, remainders, and pooled
# row on the parameter, a group that held no procedure at 0 procedures and no
# rate, the stored sparse flags choosing the footnotes and rows stored without
# an interval taking the no-interval note in their place, all four strata
# labelled by their §13.10.2 names, the department's figures beside the
# reference's in the Partner Report, its department-only and refused-join
# variants, the withheld marks of the dataset telling a blanked row from a
# group that was never operated, and the no-data note where a dataset carries
# no SSI slot at all.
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
# resistance, microbiological-testing, secondary-BSI, exposed-patients, and
# surgery table tests.
notes_text <- function(tbl) {
  paste(unlist(tbl$`_footnotes`$footnotes), collapse = "\n")
}

test_that("the Reference SSI table prints the overall row and its depths and
           the rate with its interval", {
  tbl <- render_case("Reference-Report", "all", "reference_data", list(
    ssi_rate_table = fixture_ssi_rate_reference()),
    label = "tbl-ssi-rate-per-100-procedures")

  # The default view holds rows 1 and 2 of §13.10.2 alone — the overall row
  # and the three depths — in the order the engine stored them.
  expect_equal(as.character(tbl$`_data`$ssi_row),
               c("Overall", "Superficial incisional", "Deep incisional",
                 "Organ/space"))

  expect_equal(shown_labels(tbl), c("SSIs", "Procedures", "Rate"))

  # The counts print whole; the rate prints with one decimal and its gamma
  # interval spliced beside it. The interval bounds stand closed: the SSI
  # table stores none of the open-side flags the interval engine carries.
  expect_equal(unname(body_cells(tbl, "SSIs")), c("8", "8", "0", "0"))
  expect_equal(unname(body_cells(tbl, "Procedures")), rep("30", 4L))
  expect_equal(unname(body_cells(tbl, "Rate")),
               c("26.7 (8.2–64.1)", "26.7 (8.2–64.1)", "0.0", "0.0"))

  # The stored flags choose the footnotes: every flagged row here stands at
  # or above nothing — all four rows carry the flag — but the note names an
  # interval, so it stands only where one prints: on the SSIs column of the
  # overall row and the superficial depth. The two depths the engine stored
  # without an interval stand flagged with nothing to explain and take the
  # no-interval note instead, on their Rate cells.
  text <- notes_text(tbl)
  expect_match(text, "fewer than 16 independent events", fixed = TRUE)
  fn <- cell_footnotes(tbl, "SSIs")
  expect_true(all(c("1", "2") %in% names(fn)))
  expect_false(any(c("3", "4") %in% names(fn)))
  rate_fn <- cell_footnotes(tbl, "Rate")
  expect_true(all(c("3", "4") %in% names(rate_fn)))
  expect_false("1" %in% names(rate_fn))
  expect_match(as.character(unlist(rate_fn)),
               "it has no confidence interval", fixed = TRUE)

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

test_that("the Reference SSI parameter prints the groups and the stratum in
           the stored order under their shared labels", {
  tbl <- render_case("Reference-Report", "all", "reference_data", list(
    ssi_rate_table = fixture_ssi_rate_reference()),
    "tbl-ssi-rate-per-100-procedures",
    extras = list(includeSsiRateGroupsAndStrata = TRUE))

  # All thirteen stored rows, in the engine's order: groups in the fixed
  # order of §13.9.2, the stratum of §13.10.2 item 4 beneath its group. The
  # group labels are the shared §13.9.2 names, the stratum label the stored
  # key's answer from the shared strata map.
  expect_equal(as.character(tbl$`_data`$ssi_row),
               c("Overall", "Superficial incisional", "Deep incisional",
                 "Organ/space", "Neurosurgery",
                 "Cardiac and great-vessel surgery",
                 "Non-cardiac thoracic surgery", "Abdominal surgery",
                 "Clean-contaminated", "Abdominal wall surgery",
                 "Inguinal and umbilical hernia repair",
                 "Head, neck, and upper airway surgery",
                 "Skin, soft tissue, perineal, and urogenital surgery"))

  # The sparse note stands on every row printing a rate with an interval —
  # the overall row, the superficial depth, the abdominal group, and its
  # stratum — and nowhere on the empty groups; the depths stored without an
  # interval take theirs on the Rate cells instead.
  fn <- cell_footnotes(tbl, "SSIs")
  expect_false(any(c("5", "6", "7", "10", "11", "12", "13") %in% names(fn)))
  expect_true(all(c("1", "2", "8", "9") %in% names(fn)))
  rate_fn <- cell_footnotes(tbl, "Rate")
  expect_true(all(c("3", "4") %in% names(rate_fn)))
})

test_that("the notes on the counts speak of a row's own procedures only where
           the table prints the procedure groups", {
  sides <- list(
    list(report = "Reference-Report", name = "reference_data",
         table = fixture_ssi_rate_reference(), whose = "a surgical procedure"),
    list(report = "Partner-Report", name = "benchmark_data",
         table = fixture_ssi_rate_benchmark(),
         whose = "one of your department's surgical procedures"))
  for (side in sides) {
    notes <- lapply(c(default = FALSE, groups = TRUE), function(groups) {
      column_footnotes(render_case(
        side$report, "all", side$name, list(ssi_rate_table = side$table),
        "tbl-ssi-rate-per-100-procedures",
        extras = list(includeSsiRateGroupsAndStrata = groups)))
    })
    expect_length(grep("of this row", notes$default, fixed = TRUE), 0L)
    expect_length(grep(
      paste0("SSIs: The surgical site infections of the row's type that are ",
             "attributed to ", side$whose, "."),
      notes$default, fixed = TRUE), 1L)
    expect_length(grep(
      "surgical procedures, the same for every type of SSI; the rate stands",
      notes$default, fixed = TRUE), 1L)
    expect_length(grep("of this row", notes$groups, fixed = TRUE), 2L)
    expect_length(grep(
      "procedures of this row; the row of a type counts that type alone.",
      notes$groups, fixed = TRUE), 1L)
    expect_length(grep("of the row's type|every type of SSI", notes$groups), 0L)
  }
})

test_that("the overall row and the groups stand bold, and the rows that divide
           them indented beneath", {
  beneath <- c("Superficial incisional", "Deep incisional", "Organ/space",
               "Clean", "Clean with an implant", "Clean-contaminated",
               "Contaminated or dirty", "Remaining procedures")
  bold_rows <- function(tbl, part, column = NULL) {
    styles <- tbl$`_styles`
    hit <- styles$locname == part &
      vapply(styles$styles, function(style)
        identical(style$cell_text$weight, "bold"), logical(1))
    if (!is.null(column)) hit <- hit & styles$colname == column
    sort(unique(styles$rownum[hit]))
  }
  for (groups in c(FALSE, TRUE)) {
    extras <- list(includeSsiRateGroupsAndStrata = groups)
    tables <- list(
      render_case("Reference-Report", "all", "reference_data", list(
        ssi_rate_table = fixture_ssi_rate_reference_pooled()),
        "tbl-ssi-rate-per-100-procedures", extras = extras),
      render_case("Partner-Report", "all", "benchmark_data", list(
        ssi_rate_table = fixture_ssi_rate_benchmark_pooled()),
        "tbl-ssi-rate-per-100-procedures", extras = extras))
    for (tbl in tables) {
      divides <- as.character(tbl$`_data`$ssi_row) %in% beneath
      expect_true(any(divides) && !all(divides))
      expect_identical(!is.na(tbl$`_stub_df`$indent), divides)
      expect_equal(bold_rows(tbl, "stub"), which(!divides))
      columns <- tbl$`_boxhead`$var[tbl$`_boxhead`$type == "default"]
      expect_gte(length(columns), 3L)
      for (column in columns)
        expect_equal(bold_rows(tbl, "data", column), which(!divides),
                     info = column)
    }
  }
})

test_that("the note on the SSIs says how many the rate leaves out because the
           infection was found during the procedure", {
  sentence <- c(
    "1" = "Not counted, with its procedure and every other SSI after it: 1 SSI after a procedure during which an infection of the same depth was already found.",
    "2" = "Not counted, with their procedures and every other SSI after them: 2 SSIs after procedures during which an infection of the same depth was already found.")
  note_with <- function(side, n, groups = FALSE, withheld = NULL) {
    table <- side$table
    # The groups hold some, too: the note gives the overall row's number.
    table[[side$count]] <- ifelse(table$row_kind == "overall", n, 7L)
    tbl <- render_case(
      side$report, "all", side$name,
      c(list(ssi_rate_table = table),
        if (!is.null(withheld)) list(withheld = withheld)),
      "tbl-ssi-rate-per-100-procedures",
      extras = list(includeSsiRateGroupsAndStrata = groups))
    notes <- column_footnotes(tbl)
    counted <- grep("Not counted", notes_text(tbl), fixed = TRUE)
    list(ssis = unname(notes[names(notes) == "SSIs"]), any = length(counted) > 0L)
  }
  sides <- list(
    list(report = "Reference-Report", name = "reference_data",
         table = fixture_ssi_rate_reference(), count = "n_present_at_surgery"),
    list(report = "Partner-Report", name = "benchmark_data",
         table = fixture_ssi_rate_benchmark(),
         count = "n_present_at_surgery_own"))
  for (side in sides) {
    for (groups in c(FALSE, TRUE)) {
      expect_false(note_with(side, 0L, groups)$any, info = side$report)
      for (n in 1:2) {
        note <- note_with(side, n, groups)$ssis
        expect_length(note, 1L)
        expect_true(startsWith(note, "SSIs: The surgical site infections"),
                    info = side$report)
        expect_true(endsWith(note, paste0(". ", sentence[[n]])),
                    info = paste(side$report, note))
      }
    }
  }

  # The reference prints its rate alone in the Partner Report, so its number
  # of them stands nowhere there.
  partner <- sides[[2L]]
  partner$count <- "n_present_at_surgery_ref"
  expect_false(note_with(partner, 2L)$any)

  # The number prints only where the dataset does not withhold it: neither by
  # a mark of the count, on the overall row or over every row, nor by one of
  # the whole row. A mark on another row leaves it standing.
  overall <- c(row_kind = "overall", level = NA_character_,
               parent_group = NA_character_)
  depth <- c(row_kind = "depth", level = "deep_incisional",
             parent_group = NA_character_)
  mark <- function(...)
    withheld_mark_cells(withheld_mark_cells_empty_index(), "ssi_rate_table", ...)
  for (index in list(mark(part = "n_present_at_surgery", keys = overall),
                     mark(part = "n_present_at_surgery"),
                     mark(keys = overall))) {
    expect_false(note_with(sides[[1L]], 2L, withheld = index)$any)
  }
  expect_true(note_with(
    sides[[1L]], 2L,
    withheld = mark(part = "n_present_at_surgery", keys = depth))$any)
})

# The engine gives a reference's row an interval only from a number of
# departments and procedures on, which the dataset states, and marks a row below
# in `below_interval_minimum`. The rows here are the four of the short table: two
# with an interval, one below the minimum with a rate of 0, and one from few
# departments. `ruled = FALSE` leaves the same figures as a dataset from before
# that rule holds them.
interval_minimum_case <- function(side, ruled) {
  own <- identical(side$report, "Partner-Report")
  name <- function(column) paste0(column, if (own) "_ref")
  table <- side$table[1:4, ]
  table[[name("pooled")]] <- c(6, 6, 0, 2.5)
  table[[name("ci_lower")]] <- c(2.1, 2.1, NA, NA)
  table[[name("ci_upper")]] <- c(13, 13.4, NA, NA)
  table[[name("sparse_data")]] <- c(TRUE, FALSE, TRUE, TRUE)
  table[[name("few_departments")]] <- c(FALSE, FALSE, FALSE, TRUE)
  table[[name("df_low")]] <- FALSE
  minimum <- NULL
  if (ruled) {
    table[[name("below_interval_minimum")]] <- c(FALSE, FALSE, TRUE, FALSE)
    minimum <- list(
      rate_definitions = list(ssi_rate_table = 1L),
      ssi_rate_interval_minimum = list(
        departments = 8L, procedures = 100L, infections = 20L))
  }
  list(ssi_rate_table = table,
       metadata = if (own) list(ref = minimum) else minimum)
}

# The Partner Report's note names the reference, since the department's own rate
# beside it has an interval from fewer procedures.
interval_minimum_sides <- list(
  list(report = "Reference-Report", name = "reference_data",
       table = fixture_ssi_rate_reference(), column = "Rate", nth = 1L,
       note = paste("A confidence interval needs at least 8 departments and",
                    "100 procedures.")),
  list(report = "Partner-Report", name = "benchmark_data",
       table = fixture_ssi_rate_benchmark(), column = "pooled_ref", nth = 2L,
       note = paste("The reference gives this rate a confidence interval only",
                    "from 8 departments and 100 procedures on.")))

test_that("a reference's rate below the minimum of its interval says what an
           interval needs, and nothing else on its uncertainty", {
  short <- "Fewer than 8 departments or fewer than 100 procedures contribute to this figure."
  for (side in interval_minimum_sides) {
    long <- side$note
    for (ci in c("all", "none")) {
      tbl <- render_case(side$report, ci, side$name,
                         interval_minimum_case(side, ruled = TRUE),
                         "tbl-ssi-rate-per-100-procedures")
      notes <- cell_footnotes(tbl, side$column)
      info <- paste(side$report, ci)
      # The row from few departments takes the same note, and no row two.
      expect_identical(notes[names(notes) %in% c("3", "4")],
                       c("3" = if (ci == "all") long else short,
                         "4" = if (ci == "all") long else short), info = info)
      expect_no_match(notes_text(tbl), "Fewer than 5 departments", info = info)
      if (ci == "all")
        expect_identical(unname(body_cells(tbl, "Rate", nth = side$nth)),
                         c("6.0 (2.1–13)", "6.0 (2.1–13.4)", "0.0", "2.5"),
                         info = info)
    }
  }
})

test_that("a dataset from before the minimum keeps the notes of every other
           table", {
  # NEOIPC-PERMANENT(dataset-format): see the marker at
  # `ssi_interval_minimum_note()`.
  for (side in interval_minimum_sides) {
    tbl <- render_case(side$report, "all", side$name,
                       interval_minimum_case(side, ruled = FALSE),
                       "tbl-ssi-rate-per-100-procedures")
    notes <- cell_footnotes(tbl, side$column)
    expect_match(notes[["3"]], "cannot be estimated from the data")
    expect_match(notes[["4"]], "Fewer than 5 departments")
    expect_no_match(notes_text(tbl), "needs at least|100 procedures")
  }
})

# The figures over surgical site infections of the other tables, in a network
# that has the departments for an interval but not the procedures: the rows and
# columns that the engine marks, and no other.
ssi_figure_note <- c(
  "Reference-Report" = paste(
    "A confidence interval needs at least 20 surgical site infections in the",
    "figure, and at least 8 departments and 100 procedures behind the overall",
    "rate of these infections."),
  "Partner-Report" = paste(
    "The reference gives this figure a confidence interval only from 20 surgical",
    "site infections on, with at least 8 departments and 100 procedures behind",
    "the overall rate of these infections."))
ssi_figure_note_short <- paste(
  "Fewer than 20 surgical site infections stand in this figure, or fewer than",
  "8 departments or 100 procedures stand behind the overall rate of these",
  "infections.")
# The rows whose cell in `column` carries the note `text`.
ssi_noted_rows <- function(base, report, ci, label, column, text) {
  tbl <- if (report == "Reference-Report")
    render_case(report, ci, "reference_data", base$ref, label) else
      render_case(report, ci, "benchmark_data", base$benchmark, label)
  notes <- cell_footnotes(tbl, column)
  as.integer(names(notes)[notes == text])
}

test_that("a figure over surgical site infections in another table says what
           its interval needs", {
  base <- withheld_base("bsi")
  short <- ssi_figure_note_short
  marked <- function(...) ssi_noted_rows(base, ...)
  pooled <- header_en$pooled
  # The rows of both tables by type of infection: SSI is the last.
  for (report in c("Reference-Report", "Partner-Report")) {
    for (label in c("tbl-secondary-bsi-rates",
                    "tbl-infectious-agent-detection-rate")) {
      expect_identical(
        marked(report, "all", label, pooled, ssi_figure_note[[report]]), 3L,
        info = paste(report, label))
      expect_identical(marked(report, "none", label, pooled, short), 3L,
                       info = paste(report, label))
    }
  }
  long <- ssi_figure_note[["Reference-Report"]]
  expect_identical(
    marked("Reference-Report", "all", "tbl-infectious-agent-detection-rate",
           header_en$tested, long), 3L)
  # The reference's Tested share in the Partner Report prints no interval in
  # any setting.
  expect_identical(
    marked("Partner-Report", "all", "tbl-infectious-agent-detection-rate",
           "tested_pooled_ref", short), 3L)
  # The column of the infectious agents found.
  agents <- base$ref$infectious_agent_detection_rate_per_agent_table
  expect_true(any(agents$below_interval_minimum_ssi))
  expect_identical(
    marked("Reference-Report", "all", "tbl-agent-per-infection-rate", "SSI",
           long),
    which(agents$below_interval_minimum_ssi & !is.na(agents$pooled_ssi)))
})

# All surgical site infections stand beneath the Tested share, and only the
# tested ones beneath the Positive one, so that either can be marked alone.
test_that("each of the two shares of the testing table has the note by its own
           mark", {
  slot <- "infectious_agent_detection_rate_per_inf_type_table"
  label <- "tbl-infectious-agent-detection-rate"
  flags <- c(pooled = "below_interval_minimum",
             tested = "tested_below_interval_minimum")
  sides <- list(
    list(report = "Reference-Report", part = "ref", suffix = "",
         tested = header_en$tested,
         tested_note = ssi_figure_note[["Reference-Report"]]),
    list(report = "Partner-Report", part = "benchmark", suffix = "_ref",
         tested = "tested_pooled_ref", tested_note = ssi_figure_note_short))
  for (side in sides) {
    for (marked in names(flags)) {
      base <- withheld_base("bsi")
      for (share in names(flags)) {
        flag <- paste0(flags[[share]], side$suffix)
        stored <- base[[side$part]][[slot]][[flag]]
        expect_identical(which(stored), 3L)
        base[[side$part]][[slot]][[flag]] <- stored & share == marked
      }
      noted <- list(
        pooled = ssi_noted_rows(base, side$report, "all", label,
                                header_en$pooled,
                                ssi_figure_note[[side$report]]),
        tested = ssi_noted_rows(base, side$report, "all", label, side$tested,
                                side$tested_note))
      expect_identical(noted[[marked]], 3L, info = paste(side$report, marked))
      expect_identical(noted[[setdiff(names(flags), marked)]], integer(0),
                       info = paste(side$report, marked))
    }
  }
})

test_that("the Reference SSI table of the pooled import prints the pooled
           row naming its members, under §13.10.2 item 3", {
  tbl <- render_case("Reference-Report", "all", "reference_data", list(
    ssi_rate_table = fixture_ssi_rate_reference_pooled()),
    "tbl-ssi-rate-per-100-procedures",
    extras = list(includeSsiRateGroupsAndStrata = TRUE))

  # The stored order: every group of §13.9.2 stands, the pooled row ahead of
  # its earliest member, and the remainder rows label with their own shared
  # label.
  stubs <- as.character(tbl$`_data`$ssi_row)
  expect_equal(stubs[9L],
               "Pooled: Abdominal surgery; Inguinal and umbilical hernia repair")
  expect_equal(stubs[c(6L, 11L, 14L)], rep("Remaining procedures", 3L))

  # The pooled row carries the union's figures: sixteen procedures, five
  # SSIs, and their rate with the interval over the pooled counts. The
  # stored 31.25 prints "31.2": the one decimal rounds the exact halfway
  # value to the even digit.
  expect_equal(unname(body_cells(tbl, "SSIs")[9L]), "5")
  expect_equal(unname(body_cells(tbl, "Procedures")[9L]), "16")
  expect_equal(unname(body_cells(tbl, "Rate")[9L]), "31.2 (0.3–212.4)")

  # The remainder of a group — its procedures in none of the strata,
  # §13.10.2 item 4 — says what stands in the row, on its stub cell only.
  stub_notes <- tbl$`_footnotes`
  stub_notes <- stub_notes[stub_notes$locname == "stub", ]
  expect_equal(sort(unique(as.character(stub_notes$rownum))),
               c("11", "14", "6"))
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

  # The stored flag on the empty rows follows no printed figure and
  # footnotes nothing — rows 5 to 7 print no rate to explain; the rows that
  # do print rates carry the sparse note or the no-interval note (gt's data
  # row numbers, one-based over the printed rows).
  fn <- cell_footnotes(tbl, "SSIs")
  expect_false(any(c("5", "6", "7") %in% names(fn)))
  expect_true(all(c("8", "9") %in% names(fn)))
})

test_that("the Partner SSI table labels all four strata of §13.10.2 item 4
           by their shared names", {
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    ssi_rate_table = fixture_ssi_rate_benchmark()),
    "tbl-ssi-rate-per-100-procedures",
    extras = list(includeSsiRateGroupsAndStrata = TRUE))

  # The join's rows, in the stored order: the four stratum rows stand under
  # abdominal surgery, each keyed by the engine's stratum name — the labels
  # come from the shared strata map, whose keys answer every name the engine
  # stores.
  stubs <- as.character(tbl$`_data`$ssi_row)
  expect_equal(stubs[9L], "Clean")
  expect_equal(stubs[10L], "Clean with an implant")
  expect_equal(stubs[11L], "Clean-contaminated")
  expect_equal(stubs[12L], "Contaminated or dirty")

  # Every stratum's name answers its stored key: a key the map did not
  # answer reaches the stub as the text "NA", as.character's rendering of the
  # lookup's NA value.
  expect_false(any(stubs == "NA"))
})

test_that("the Partner SSI table footnotes no rate on the rows of empty
           groups, on the department's side as on the reference's", {
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    ssi_rate_table = fixture_ssi_rate_benchmark()),
    "tbl-ssi-rate-per-100-procedures",
    extras = list(includeSsiRateGroupsAndStrata = TRUE))

  # The stored flags are TRUE down both sides, yet the empty groups —
  # printing no rate on either side — may carry no footnote explaining a
  # figure that is not there. The rows that do print rates carry theirs on
  # the SSIs cell, all of them and only they: the sparse note where an
  # interval prints beside the figure, the no-interval note on the depths the
  # engine stored bare.
  own_fn <- cell_footnotes(tbl, "SSIs")
  expect_setequal(names(own_fn), c("1", "2", "3", "4", "8", "9", "10",
                                   "11", "12", "14", "15"))
  ref_fn <- cell_footnotes(tbl, "pooled_ref")
  expect_false(any(c("5", "6", "7", "13", "16", "17") %in% names(ref_fn)))
  expect_true(all(c("8", "11") %in% names(ref_fn)))
  ref_texts <- as.character(unlist(ref_fn))
  expect_match(paste(ref_texts, collapse = "\n"),
               "fewer than 16 independent events", fixed = TRUE)
  expect_true(all(c("3", "4") %in% names(ref_fn)))
  expect_match(ref_texts[match(c("3", "4"), names(ref_fn))],
               "it has no confidence interval", fixed = TRUE)

  # The one remainder row carries §13.10.2 item 4's note on its stub, and
  # the five data columns' widths fill the page.
  stub_notes <- tbl$`_footnotes`
  stub_notes <- stub_notes[stub_notes$locname == "stub", ]
  expect_equal(sort(unique(as.character(stub_notes$rownum))), "15")
  expect_match(as.character(unlist(stub_notes$footnotes)),
               "Procedures in its group that stand in none of its strata",
               fixed = TRUE)
  expect_equal(sum(declared_widths(tbl)), 100, tolerance = 1e-6)
})

test_that("the Partner SSI table of the pooled join prints the pooled row
           naming its members on the reference's side", {
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    ssi_rate_table = fixture_ssi_rate_benchmark_pooled()),
    "tbl-ssi-rate-per-100-procedures",
    extras = list(includeSsiRateGroupsAndStrata = TRUE))

  # The dataset edition forms no pool row, so the pooled row stands with
  # the department's columns bare and names the pooled groups from the
  # reference's stored string.
  stubs <- as.character(tbl$`_data`$ssi_row)
  expect_equal(stubs[9L],
               "Pooled: Abdominal surgery; Inguinal and umbilical hernia repair")
  expect_equal(unname(body_cells(tbl, "Rate")[9L]), "—")
  expect_equal(unname(body_cells(tbl, "Rate", nth = 2L)[9L]),
               "31.2 (0.3–212.4)")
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
               c("100.0 (24.1–272.2)", "0.0 (0.0–61.5)",
                 "100.0 (24.1–272.2)", "0.0 (0.0–61.5)"))
  expect_equal(unname(body_cells(tbl, "Rate", nth = 2L)),
               c("26.7", "26.7", "0.0", "0.0"))

  # Each side's sparse footnote names the interval only when its own
  # setting prints one, read side by side so a swap between the columns
  # cannot hide in one joined text: the department's note on its count
  # column carries the interval clause, the reference's on its rate
  # column keeps the bare wording. The reference's no-interval depths take
  # the short form of their note, which states no interval either.
  own_notes <- paste(unname(cell_footnotes(tbl, "SSIs")), collapse = "\n")
  ref_fn <- cell_footnotes(tbl, "pooled_ref")
  ref_notes <- paste(as.character(unlist(ref_fn)), collapse = "\n")
  ref_sparse <- as.character(unlist(
    ref_fn[setdiff(names(ref_fn), c("3", "4"))]))
  expect_match(own_notes, "the rate is uncertain, as its confidence interval",
               fixed = TRUE)
  expect_match(paste(ref_sparse, collapse = "\n"),
               "the rate is uncertain.", fixed = TRUE)
  expect_false(grepl("as its confidence interval", ref_notes, fixed = TRUE))
  expect_match(
    as.character(unlist(ref_fn[c("3", "4")]))
    , "cannot be estimated from the data.", fixed = TRUE)

  # The pooled setting is the mirror: the reference's rate keeps its
  # interval and the department's stands bare.
  tbl <- render_case("Partner-Report", "pooled", "benchmark_data", list(
    ssi_rate_table = fixture_ssi_rate_benchmark()),
    "tbl-ssi-rate-per-100-procedures")
  expect_equal(unname(body_cells(tbl, "Rate", nth = 1L)),
               c("100.0", "0.0", "100.0", "0.0"))
  expect_equal(unname(body_cells(tbl, "Rate", nth = 2L)),
               c("26.7 (8.2–64.1)", "26.7 (8.2–64.1)", "0.0", "0.0"))
})

test_that("the Reference SSI table takes its interval from the pooled
           setting, whose name the table's own column answers to", {
  tbl <- render_case("Reference-Report", "pooled", "reference_data", list(
    ssi_rate_table = fixture_ssi_rate_reference()),
    "tbl-ssi-rate-per-100-procedures")
  expect_equal(unname(body_cells(tbl, "Rate")),
               c("26.7 (8.2–64.1)", "26.7 (8.2–64.1)", "0.0", "0.0"))

  # The footnote names the interval too, since this setting prints one.
  expect_match(notes_text(tbl), "as its confidence interval shows",
               fixed = TRUE)

  tbl <- render_case("Reference-Report", "rate", "reference_data", list(
    ssi_rate_table = fixture_ssi_rate_reference()),
    "tbl-ssi-rate-per-100-procedures")
  expect_equal(unname(body_cells(tbl, "Rate")),
               c("26.7", "26.7", "0.0", "0.0"))

  # Without the pooled interval printed, the footnote keeps the bare
  # wording: the setting names the table's own interval, and the table
  # stores only that one. The depths the engine stored bare keep the short
  # form of the no-interval note.
  notes <- notes_text(tbl)
  expect_match(notes, "the rate is uncertain.", fixed = TRUE)
  expect_false(grepl("as its confidence interval", notes, fixed = TRUE))
  expect_match(notes, "cannot be estimated from the data.", fixed = TRUE)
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
               c("SSIs", "Procedures", "Rate"))
  expect_equal(spanner_members(tbl)[["Reference data"]], "pooled_ref")
  expect_equal(shown_labels(tbl), c("SSIs", "Procedures", "Rate", "Rate"))

  # The two sides' fixture figures differ, so a table reading the wrong
  # side of the join could not print both cells below.
  expect_equal(unname(body_cells(tbl, "SSIs")), c("6", "0", "6", "0"))
  expect_equal(unname(body_cells(tbl, "Procedures")), rep("6", 4L))
  expect_equal(unname(body_cells(tbl, "Rate", nth = 1L)),
               c("100.0 (24.1–272.2)", "0.0 (0.0–61.5)",
                 "100.0 (24.1–272.2)", "0.0 (0.0–61.5)"))
  expect_equal(unname(body_cells(tbl, "Rate", nth = 2L)),
               c("26.7 (8.2–64.1)", "26.7 (8.2–64.1)", "0.0", "0.0"))

  # Every row of both sides rests on fewer events than the threshold; the
  # notes name it once over all the flagged rows.
  expect_match(notes_text(tbl), "fewer than 16 independent events",
               fixed = TRUE)

  # The formula footnote names the rate and its parts on this side too,
  # and the widths over the four data columns fill the page.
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
  expect_equal(shown_labels(tbl), c("SSIs", "Procedures", "Rate"))
  expect_equal(unname(body_cells(tbl, "Rate")),
               c("100.0 (24.1–272.2)", "0.0 (0.0–61.5)",
                 "100.0 (24.1–272.2)", "0.0 (0.0–61.5)"))

  # Three data columns now: the widths still fill the page.
  expect_equal(sum(declared_widths(tbl)), 100, tolerance = 1e-6)

  # The benchmark holds no reference dataset at all: nothing says a
  # reference lacks the table.
  expect_equal(length(unlist(tbl$`_source_notes`)), 0L)
})

test_that("the Partner SSI table stands own-only and calls out a join the
           stamps refused", {
  # The join the reference dataset's missing stamp of this table produced:
  # the department's rows stand, every reference column is NA, and the
  # record names the table. The table prints the department without a
  # reference block — a column of bare dashes over every row would read as
  # a reference of nothing, where the truth is that this reference was
  # never compared.
  bm <- list(
    ssi_rate_table = fixture_ssi_rate_not_comparable(),
    not_comparable = fixture_ssi_rate_not_comparable_record(),
    dataset_names = c("own", "ref"),
    withheld = list(ref = fixture_ssi_rate_withheld_index()))
  tbl <- render_case("Partner-Report", "all", "benchmark_data", bm,
                     label = "tbl-ssi-rate-per-100-procedures")
  expect_equal(names(spanner_members(tbl)), "Your data")
  expect_equal(shown_labels(tbl), c("SSIs", "Procedures", "Rate"))
  expect_equal(unname(body_cells(tbl, "Rate")),
               c("100.0 (24.1–272.2)", "0.0 (0.0–61.5)",
                 "100.0 (24.1–272.2)", "0.0 (0.0–61.5)"))
  expect_equal(sum(declared_widths(tbl)), 100, tolerance = 1e-6)
  expect_equal(length(grep("withholds", tbl$`_footnotes`$footnotes,
                           fixed = TRUE)), 0L)
  expect_equal(length(unlist(tbl$`_source_notes`)), 0L)

  # The same refused join over the full view, where the withheld index's
  # keyed marks name rows this view prints: the refusal speaks alone, and
  # no withheld reading reaches the reference columns this table never
  # carries. A gate dropped from the withheld-row reading places its note
  # on an absent column and the render breaks on this case. The reference
  # dataset does hold the table, so its absence is the callout's to tell,
  # not a source note's.
  tbl <- render_case("Partner-Report", "all", "benchmark_data", bm,
                     label = "tbl-ssi-rate-per-100-procedures",
                     extras = list(includeSsiRateGroupsAndStrata = TRUE))
  expect_equal(names(spanner_members(tbl)), "Your data")
  expect_equal(shown_labels(tbl), c("SSIs", "Procedures", "Rate"))
  expect_equal(length(grep("withholds", tbl$`_footnotes`$footnotes,
                           fixed = TRUE)), 0L)
  expect_equal(length(unlist(tbl$`_source_notes`)), 0L)

  # The callout chunk beneath the table names what happened, the same note
  # the other benchmarked tables print on their own refused joins.
  printed <- capture.output(
    render_case("Partner-Report", "all", "benchmark_data", bm,
                label = "not_comparable_ssi_rate",
                table = "tbl-ssi-rate-per-100-procedures",
                preceding = FALSE))
  joined <- paste(printed, collapse = "\n")
  expect_match(joined, "{.callout-warning}", fixed = TRUE)
  expect_match(joined, "calculated under other rate definitions",
               fixed = TRUE)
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

test_that("the Partner SSI table names that the reference dataset lacks the
           table when the reference took part in the benchmark", {
  # The join of a benchmark whose reference dataset was stored before the
  # table existed: `get_benchmark_data()` in neoipcr's R/calc-api.R joins the
  # slot only from a dataset that holds it, so the table stands own-only and
  # says why, the way the other benchmarked Partner tables do.
  own_only <- fixture_ssi_rate_benchmark_without_reference()
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    ssi_rate_table = own_only,
    dataset_names = c("own", "ref")),
    "tbl-ssi-rate-per-100-procedures")

  notes <- paste(unlist(tbl$`_source_notes`), collapse = "\n")
  # The dataset records no range, so the note names the absence alone;
  # the edition's reason would be a claim of its own.
  expect_match(notes, "does not carry this table", fixed = TRUE)
  expect_equal(length(grep("carries only the tables", notes, fixed = TRUE)),
               0L)
  # One note, in its exact words. The sibling tables' case also renders the
  # note to HTML; this table's rate-formula footnote cannot render there
  # without the katex package the reports' machines do not carry, as
  # `helper-report-render.R` records, so the note is pinned where gt keeps
  # it instead.
  expect_length(unlist(tbl$`_source_notes`), 1L)

  # A reference that records a birth-weight or gestational-age range of
  # its own gets the edition's reason for the absence.
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    ssi_rate_table = own_only,
    dataset_names = c("own", "ref"),
    metadata = list(ref = list(dataset_options = list(
      birth_weight_from = 1500)))),
    "tbl-ssi-rate-per-100-procedures")
  notes <- paste(unlist(tbl$`_source_notes`), collapse = "\n")
  expect_match(notes, "carries only the tables", fixed = TRUE)
  expect_length(unlist(tbl$`_source_notes`), 1L)

  # A benchmark that holds no reference dataset says nothing of the kind.
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    ssi_rate_table = own_only,
    dataset_names = "own"),
    "tbl-ssi-rate-per-100-procedures")
  expect_equal(length(unlist(tbl$`_source_notes`)), 0L)
})

# The withheld readings' keys of this slot are the row's public triple, as
# `.withheld_key_columns` in neoipcr's R/calc-api.R registers them. The
# whole-row cases below stand on the index
# the engine recorded for the pooled import, beside the table it blanked.

test_that("the Reference SSI table notes the rows its dataset withholds,
           and leaves the groups it never operated unnoted", {
  tbl <- render_case("Reference-Report", "all", "reference_data", list(
    ssi_rate_table = fixture_ssi_rate_reference_pooled(),
    withheld = fixture_ssi_rate_withheld_index()),
    "tbl-ssi-rate-per-100-procedures",
    extras = list(includeSsiRateGroupsAndStrata = TRUE))

  # The four marked rows stand blanked and noted: the two thin procedure
  # groups of §13.10.2 item 3 and their remainders. The engine blanks the
  # row's counts together with its rate (`.withheld_blank_cell()` in neoipcr's
  # R/calc-api.R), so the note stands on each figure
  # the row blanks — in all three columns the table prints.
  note <- "This report withholds this row."
  columns <- c("SSIs", "Procedures", "Rate")
  for (column in columns) {
    fn <- cell_footnotes(tbl, column)
    expect_equal(names(fn[fn == note]), c("10", "11", "13", "14"),
                 info = column)
    expect_equal(unname(body_cells(tbl, column)[c(10, 11, 13, 14)]),
                 rep("\u2014", 4L), info = column)
    # Each noted column carries the note on these four rows and no other.
    expect_equal(sum(cell_footnotes(tbl, column) == note), 4L,
                 info = column)
  }

  # No figure note stands anywhere: the cell reading skips the rows a row
  # note already speaks for, and the fixture marks no other row.
  expect_equal(length(grep("withholds this figure",
                           tbl$`_footnotes`$footnotes, fixed = TRUE)), 0L)

  # The cardiac, abdominal-wall, head-and-neck, and skin groups stand blank
  # too, but were never marked: the network does not operate them, and their
  # dashes carry no withheld note — the index alone tells the two states
  # apart. The neurosurgery group prints its figures, unnoted as well.

  # The default view prints the overall row and the depths alone: none of
  # the marked rows stands there, and nothing claims a withheld row.
  plain <- render_case("Reference-Report", "all", "reference_data", list(
    ssi_rate_table = fixture_ssi_rate_reference_pooled(),
    withheld = fixture_ssi_rate_withheld_index()),
    label = "tbl-ssi-rate-per-100-procedures")
  expect_equal(length(grep("withholds this row",
                           plain$`_footnotes`$footnotes, fixed = TRUE)), 0L)
})

test_that("the Reference SSI table notes a wholly withheld rate column at
           its label, keeps the interval marks to the display, and gives way
           to a sentence under a whole-table mark", {
  # The engine's reference builder withholds whole rows of this slot alone
  # (`calculate_reference_data()` in neoipcr's R/calc-api.R); the
  # keyless part marks here are matcher cases vouched by
  # `test-withheld-matcher.R`, coordinates the format allows rather than
  # cells withheld from a captured dataset.
  note <- "This report withholds this column."
  index <- withheld_mark_cells(withheld_mark_cells_empty_index(),
                               "ssi_rate_table", part = "pooled")
  tbl <- render_case("Reference-Report", "all", "reference_data", list(
    ssi_rate_table = fixture_ssi_rate_reference_pooled(),
    withheld = index),
    "tbl-ssi-rate-per-100-procedures",
    extras = list(includeSsiRateGroupsAndStrata = TRUE))
  fn <- column_footnotes(tbl)
  expect_true(note %in% fn[names(fn) == "Rate"])
  expect_equal(length(grep("withholds this column", fn, fixed = TRUE)), 1L)
  # A keyless part mark answers no row: no row note stands anywhere.
  expect_equal(length(grep("withholds this row", tbl$`_footnotes`$footnotes,
                           fixed = TRUE)), 0L)

  # The bounds the display drops: the mark withholds no figure the reader
  # sees, and the column prints unnoted.
  ci_index <- withheld_mark_cells(withheld_mark_cells_empty_index(),
                                  "ssi_rate_table", part = "ci_lower")
  tbl <- render_case("Reference-Report", "none", "reference_data", list(
    ssi_rate_table = fixture_ssi_rate_reference_pooled(),
    withheld = ci_index),
    "tbl-ssi-rate-per-100-procedures",
    extras = list(includeSsiRateGroupsAndStrata = TRUE))
  expect_equal(length(grep("withholds this column",
                           column_footnotes(tbl), fixed = TRUE)), 0L)

  # A whole-table mark withholds every figure: the sentence that says so
  # stands in place of the table.
  table_index <- withheld_mark_cells(withheld_mark_cells_empty_index(),
                                     "ssi_rate_table")
  expect_output(
    expect_null(render_case("Reference-Report", "all", "reference_data", list(
      ssi_rate_table = fixture_ssi_rate_reference_pooled(),
      withheld = table_index),
      "tbl-ssi-rate-per-100-procedures",
      extras = list(includeSsiRateGroupsAndStrata = TRUE))),
    "This report does not show this table.", fixed = TRUE)
})

test_that("the Reference SSI table notes a single withheld figure, not the
           row it stands in", {
  index <- withheld_mark_cells(
    withheld_mark_cells_empty_index(), "ssi_rate_table", part = "pooled",
    keys = c(row_kind = "group",
             level = "cardiac_great_vessel_surgery",
             parent_group = NA_character_))
  tbl <- render_case("Reference-Report", "all", "reference_data", list(
    ssi_rate_table = fixture_ssi_rate_reference_pooled(),
    withheld = index),
    "tbl-ssi-rate-per-100-procedures",
    extras = list(includeSsiRateGroupsAndStrata = TRUE))

  note <- "This report withholds this figure."
  fn <- cell_footnotes(tbl, "Rate")
  expect_equal(names(fn[fn == note]), "7")
  expect_equal(sum(fn == note), 1L)
  expect_equal(length(grep("withholds this row", tbl$`_footnotes`$footnotes,
                           fixed = TRUE)), 0L)
  expect_equal(length(grep("withholds this column",
                           column_footnotes(tbl), fixed = TRUE)), 0L)
})

test_that("the Reference SSI table keeps the column note alone where the
           measure stands withheld wholly and on one row", {
  # The two marks are matcher cases the format allows, as in the two tests
  # above. Their combination is where the reading that skips the cell
  # reading of a wholly withheld column decides: the keyed mark names a
  # printed row, and without that skip its cell would take a figure note
  # into a column the label note already speaks for.
  index <- withheld_mark_cells(
    withheld_mark_cells_empty_index(), "ssi_rate_table", part = "pooled",
    keys = c(row_kind = "group",
             level = "cardiac_great_vessel_surgery",
             parent_group = NA_character_))
  index <- withheld_mark_cells(index, "ssi_rate_table", part = "pooled")
  tbl <- render_case("Reference-Report", "all", "reference_data", list(
    ssi_rate_table = fixture_ssi_rate_reference_pooled(),
    withheld = index),
    "tbl-ssi-rate-per-100-procedures",
    extras = list(includeSsiRateGroupsAndStrata = TRUE))

  fn <- column_footnotes(tbl)
  expect_true("This report withholds this column." %in% fn[names(fn) == "Rate"])
  expect_equal(sum(cell_footnotes(tbl, "Rate") ==
                     "This report withholds this figure."), 0L)
  expect_equal(length(grep("withholds this row", tbl$`_footnotes`$footnotes,
                           fixed = TRUE)), 0L)

  # A wholly withheld part does not silence the cell reading of the other
  # parts in the same column: the keyless bound mark speaks at the Rate
  # label, and the keyed rate mark on one row stands noted at its cell —
  # without that note, nothing tells the withheld dash from the dash of
  # "no procedures" on the groups never operated.
  index <- withheld_mark_cells(
    withheld_mark_cells_empty_index(), "ssi_rate_table", part = "pooled",
    keys = c(row_kind = "group", level = "neurosurgery",
             parent_group = NA_character_))
  index <- withheld_mark_cells(index, "ssi_rate_table", part = "ci_lower")
  tbl <- render_case("Reference-Report", "all", "reference_data", list(
    ssi_rate_table = fixture_ssi_rate_reference_pooled(),
    withheld = index),
    "tbl-ssi-rate-per-100-procedures",
    extras = list(includeSsiRateGroupsAndStrata = TRUE))
  tfn <- column_footnotes(tbl)
  expect_true("This report withholds this column." %in%
                tfn[names(tfn) == "Rate"])
  fn <- cell_footnotes(tbl, "Rate")
  expect_identical(as.character(fn[names(fn) == "5"]),
                   "This report withholds this figure.")
  expect_equal(names(fn[fn == "This report withholds this figure."]), "5")
})

test_that("the Reference SSI table notes a withheld count on its own column",
           {
  # `withhold_cells()` in neoipcr's R/calc-api.R takes the counts as parts of
  # this slot — a withholdable part is any numeric column that is not
  # the row's key — and a keyed part mark is a matcher case the format allows, as
  # in the tests above: the engine's builder writes whole-row marks only.
  part_cases <- list(
    list(part = "n_ssi", column = "SSIs",
         keys = c(row_kind = "overall", level = NA_character_,
                  parent_group = NA_character_), at = "1"),
    list(part = "n_procedures", column = "Procedures",
         keys = c(row_kind = "depth", level = "superficial_incisional",
                  parent_group = NA_character_), at = "2"))
  note <- "This report withholds this figure."
  for (case in part_cases) {
    index <- withheld_mark_cells(
      withheld_mark_cells_empty_index(), "ssi_rate_table",
      part = case$part, keys = case$keys)
    tbl <- render_case("Reference-Report", "all", "reference_data", list(
      ssi_rate_table = fixture_ssi_rate_reference_pooled(),
      withheld = index),
      "tbl-ssi-rate-per-100-procedures",
      extras = list(includeSsiRateGroupsAndStrata = TRUE))
    fn <- cell_footnotes(tbl, case$column)
    expect_equal(names(fn[fn == note]), case$at, info = case$part)
    # The mark names one part: no other column carries a withheld note.
    for (other in setdiff(c("SSIs", "Procedures", "Rate"), case$column)) {
      expect_equal(length(grep("withholds", cell_footnotes(tbl, other),
                               fixed = TRUE)), 0L, info = other)
    }
    expect_equal(length(grep("withholds", column_footnotes(tbl),
                             fixed = TRUE)), 0L)
    expect_equal(length(grep("withholds this row", tbl$`_footnotes`$footnotes,
                             fixed = TRUE)), 0L)
  }
})

test_that("the Reference SSI table notes a wholly withheld count column at
           its label", {
  note <- "This report withholds this column."
  for (case in list(
      list(part = "n_ssi", column = "SSIs"),
      list(part = "n_procedures", column = "Procedures"))) {
    index <- withheld_mark_cells(withheld_mark_cells_empty_index(),
                                 "ssi_rate_table", part = case$part)
    tbl <- render_case("Reference-Report", "all", "reference_data", list(
      ssi_rate_table = fixture_ssi_rate_reference_pooled(),
      withheld = index),
      "tbl-ssi-rate-per-100-procedures",
      extras = list(includeSsiRateGroupsAndStrata = TRUE))
    fn <- column_footnotes(tbl)
    expect_true(note %in% fn[names(fn) == case$column], info = case$part)
    # Only the withheld count's own label stands noted: the rate column
    # says nothing about a mark of another part.
    expect_equal(length(grep("withholds this column", fn, fixed = TRUE)),
                 1L)
    expect_equal(length(grep("withholds this figure",
                             tbl$`_footnotes`$footnotes, fixed = TRUE)), 0L)
  }
})

test_that("the Reference SSI table does not explain a withheld bound as an
           interval that cannot be estimated", {
  no_interval <- paste0("Its uncertainty cannot be estimated from the ",
                        "data, so it has no confidence interval.")
  # A keyed mark of the lower bound on a row that prints its rate, with
  # the intervals shown: the bound stands withheld, not unestimable.
  index <- withheld_mark_cells(
    withheld_mark_cells_empty_index(), "ssi_rate_table", part = "ci_lower",
    keys = c(row_kind = "group", level = "neurosurgery",
             parent_group = NA_character_))
  tbl <- render_case("Reference-Report", "all", "reference_data", list(
    ssi_rate_table = fixture_ssi_rate_reference_pooled(),
    withheld = index),
    "tbl-ssi-rate-per-100-procedures",
    extras = list(includeSsiRateGroupsAndStrata = TRUE))
  fn <- cell_footnotes(tbl, "Rate")
  expect_identical(as.character(fn[names(fn) == "5"]),
                   "This report withholds this figure.")
  # The rows whose interval really cannot be estimated keep their note.
  expect_equal(names(fn[fn == no_interval]), c("3", "4", "6"))

  # The row whose bounds are absent of their own and whose one bound the
  # index marks is read wholly under the index: its Rate cell carries the
  # withheld note alone, and the sparse note, whose wording explains an
  # interval the reader does not see, does not reach its SSIs cell either.
  index <- withheld_mark_cells(
    withheld_mark_cells_empty_index(), "ssi_rate_table", part = "ci_lower",
    keys = c(row_kind = "depth", level = "deep_incisional",
             parent_group = NA_character_))
  tbl <- render_case("Reference-Report", "all", "reference_data", list(
    ssi_rate_table = fixture_ssi_rate_reference_pooled(),
    withheld = index),
    "tbl-ssi-rate-per-100-procedures",
    extras = list(includeSsiRateGroupsAndStrata = TRUE))
  fn <- cell_footnotes(tbl, "Rate")
  expect_identical(as.character(fn[names(fn) == "3"]),
                   "This report withholds this figure.")
  ssi_notes <- cell_footnotes(tbl, "SSIs")
  expect_equal(length(grep("equivalent of fewer than",
                           as.character(ssi_notes[names(ssi_notes) == "3"]),
                           fixed = TRUE)), 0L)

  # A keyless bound mark with the intervals shown withholds the bounds of
  # every row: the column note speaks for them, and no row is called
  # unestimable.
  index <- withheld_mark_cells(withheld_mark_cells_empty_index(),
                               "ssi_rate_table", part = "ci_lower")
  tbl <- render_case("Reference-Report", "all", "reference_data", list(
    ssi_rate_table = fixture_ssi_rate_reference_pooled(),
    withheld = index),
    "tbl-ssi-rate-per-100-procedures",
    extras = list(includeSsiRateGroupsAndStrata = TRUE))
  fn <- column_footnotes(tbl)
  expect_true("This report withholds this column." %in%
                fn[names(fn) == "Rate"])
  expect_equal(length(grep("cannot be estimated", tbl$`_footnotes`$footnotes,
                           fixed = TRUE)), 0L)
})

test_that("the Reference SSI table keeps a sparse row's own note where the
           display drops the withheld bound's interval", {
  # The overall row is sparse and holds a real interval; a keyed mark of
  # its lower bound withholds that bound. With the interval shown, the
  # withheld note notes its Rate cell alone and the sparse note steps
  # aside; with no interval shown, the marked bound withholds a figure the
  # reader never sees, so the row keeps its own sparse note on its SSIs
  # cell — the one note it would otherwise carry.
  index <- withheld_mark_cells(
    withheld_mark_cells_empty_index(), "ssi_rate_table", part = "ci_lower",
    keys = c(row_kind = "overall", level = NA_character_,
             parent_group = NA_character_))
  tbl <- render_case("Reference-Report", "rate", "reference_data", list(
    ssi_rate_table = fixture_ssi_rate_reference_pooled(), withheld = index),
    "tbl-ssi-rate-per-100-procedures",
    extras = list(includeSsiRateGroupsAndStrata = TRUE))
  ssi_notes <- cell_footnotes(tbl, "SSIs")
  ssi1 <- paste(as.character(ssi_notes[names(ssi_notes) == "1"]),
                collapse = " | ")
  expect_match(ssi1, "the rate is uncertain.", fixed = TRUE)
  rate_notes <- cell_footnotes(tbl, "Rate")
  expect_equal(length(grep("withholds this figure",
                           as.character(rate_notes[names(rate_notes) == "1"]),
                           fixed = TRUE)), 0L)

  tbl <- render_case("Reference-Report", "all", "reference_data", list(
    ssi_rate_table = fixture_ssi_rate_reference_pooled(), withheld = index),
    "tbl-ssi-rate-per-100-procedures",
    extras = list(includeSsiRateGroupsAndStrata = TRUE))
  rate_notes <- cell_footnotes(tbl, "Rate")
  expect_identical(as.character(rate_notes[names(rate_notes) == "1"]),
                   "This report withholds this figure.")
  ssi_notes <- cell_footnotes(tbl, "SSIs")
  expect_equal(length(grep("equivalent of fewer than",
                           as.character(ssi_notes[names(ssi_notes) == "1"]),
                           fixed = TRUE)), 0L)

  # The rate view of the row whose bounds are absent of their own and whose
  # one bound the index marks: there the marked bound must not read as
  # unestimable either. Its SSIs cell keeps the single sparse note and its
  # Rate cell claims nothing. A narrower exclusion, dropping the marked
  # bound from the no-interval reading only where the interval prints, would
  # print the unestimable note on this row instead.
  index <- withheld_mark_cells(
    withheld_mark_cells_empty_index(), "ssi_rate_table", part = "ci_lower",
    keys = c(row_kind = "depth", level = "deep_incisional",
             parent_group = NA_character_))
  tbl <- render_case("Reference-Report", "rate", "reference_data", list(
    ssi_rate_table = fixture_ssi_rate_reference_pooled(), withheld = index),
    "tbl-ssi-rate-per-100-procedures",
    extras = list(includeSsiRateGroupsAndStrata = TRUE))
  ssi_notes <- cell_footnotes(tbl, "SSIs")
  expect_match(as.character(ssi_notes[names(ssi_notes) == "3"]),
               "the rate is uncertain.", fixed = TRUE)
  rate_notes <- cell_footnotes(tbl, "Rate")
  expect_equal(length(grep("cannot be estimated",
                           as.character(rate_notes[names(rate_notes) == "3"]),
                           fixed = TRUE)), 0L)
})

test_that("the Partner SSI table notes the reference rows the benchmark
           withholds, on the reference's rate alone", {
  bm <- list(
    ssi_rate_table = fixture_ssi_rate_benchmark_pooled(),
    withheld = list(ref = fixture_ssi_rate_withheld_index()))
  tbl <- render_case("Partner-Report", "all", "benchmark_data", bm,
                     "tbl-ssi-rate-per-100-procedures",
                     extras = list(includeSsiRateGroupsAndStrata = TRUE))

  note <- "The reference dataset withholds this row."
  fn <- cell_footnotes(tbl, "pooled_ref")
  expect_equal(names(fn[fn == note]), c("10", "11", "13", "14"))
  expect_equal(unname(body_cells(tbl, "Rate", nth = 2L)[c(10, 11, 13, 14)]),
               rep("\u2014", 4L))
  expect_equal(sum(fn == note), 4L)

  # No figure note stands in this column: the cell reading skips the rows
  # a row note already speaks for, and the fixture marks no other row.
  expect_equal(sum(cell_footnotes(tbl, "pooled_ref") ==
                     "The reference dataset withholds this figure."), 0L)

  # The department's own block stands unnoted in every column of it: the
  # reference withheld, not the department. The groups the reference simply
  # does not operate print their dashes without this note.
  for (own_column in c(header_en$rate, "SSIs", "Procedures")) {
    expect_equal(length(grep("withholds", cell_footnotes(tbl, own_column),
                             fixed = TRUE)), 0L, info = own_column)
  }

  # The default view prints none of the marked rows, and the reading covers
  # the printed rows only: no note claims a row that is not there.
  plain <- render_case("Partner-Report", "all", "benchmark_data", bm,
                       label = "tbl-ssi-rate-per-100-procedures")
  expect_equal(length(grep("withholds this row",
                           plain$`_footnotes`$footnotes, fixed = TRUE)), 0L)
})

test_that("the Partner SSI table notes a wholly withheld reference column
           at its label, keeps the interval marks to the display, and
           answers a whole-table mark over every printed row", {
  note <- "The reference dataset withholds this column."

  # Keyless part marks, as in the Reference case above: matcher cases the
  # format allows, vouched by `test-withheld-matcher.R`.
  index <- withheld_mark_cells(withheld_mark_cells_empty_index(),
                               "ssi_rate_table", part = "pooled")
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    ssi_rate_table = fixture_ssi_rate_benchmark_pooled(),
    withheld = list(ref = index)),
    "tbl-ssi-rate-per-100-procedures",
    extras = list(includeSsiRateGroupsAndStrata = TRUE))
  fn <- column_footnotes(tbl)
  expect_true(note %in% fn[names(fn) == "pooled_ref"])
  expect_equal(length(grep("withholds this column", fn, fixed = TRUE)), 1L)
  expect_equal(length(grep("withholds this row", tbl$`_footnotes`$footnotes,
                           fixed = TRUE)), 0L)

  # The dropped pooled interval: a mark of it withholds bounds no cell
  # shows, and the column prints unnoted.
  ci_index <- withheld_mark_cells(withheld_mark_cells_empty_index(),
                                  "ssi_rate_table", part = "ci_lower")
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    ssi_rate_table = fixture_ssi_rate_benchmark_pooled(),
    withheld = list(ref = ci_index)),
    "tbl-ssi-rate-per-100-procedures",
    extras = list(includeSsiRateGroupsAndStrata = TRUE))
  expect_equal(length(grep("withholds this column",
                           column_footnotes(tbl), fixed = TRUE)), 0L)

  # A whole-table mark reads as every cell withheld: the note stands at the
  # column and on every printed row, each row once — no cell adds a second
  # note where the row note already speaks.
  table_index <- withheld_mark_cells(withheld_mark_cells_empty_index(),
                                     "ssi_rate_table")
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    ssi_rate_table = fixture_ssi_rate_benchmark_pooled(),
    withheld = list(ref = table_index)),
    "tbl-ssi-rate-per-100-procedures",
    extras = list(includeSsiRateGroupsAndStrata = TRUE))
  row_note <- "The reference dataset withholds this row."
  fn <- cell_footnotes(tbl, "pooled_ref")
  expect_equal(names(fn[fn == row_note]),
               as.character(seq_len(nrow(tbl$`_data`))))
  tfn <- column_footnotes(tbl)
  expect_true(note %in% tfn[names(tfn) == "pooled_ref"])
  expect_equal(sum(cell_footnotes(tbl, "pooled_ref") ==
                     "The reference dataset withholds this figure."), 0L)
})

test_that("the Partner SSI table notes a single withheld reference figure,
           not the row it stands in", {
  index <- withheld_mark_cells(
    withheld_mark_cells_empty_index(), "ssi_rate_table", part = "pooled",
    keys = c(row_kind = "group",
             level = "cardiac_great_vessel_surgery",
             parent_group = NA_character_))
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    ssi_rate_table = fixture_ssi_rate_benchmark_pooled(),
    withheld = list(ref = index)),
    "tbl-ssi-rate-per-100-procedures",
    extras = list(includeSsiRateGroupsAndStrata = TRUE))

  note <- "The reference dataset withholds this figure."
  fn <- cell_footnotes(tbl, "pooled_ref")
  expect_equal(names(fn[fn == note]), "7")
  expect_equal(sum(fn == note), 1L)
  expect_equal(length(grep("withholds this row", tbl$`_footnotes`$footnotes,
                           fixed = TRUE)), 0L)
  expect_equal(length(grep("withholds this column",
                           column_footnotes(tbl), fixed = TRUE)), 0L)
})

test_that("the Partner SSI table keeps the column note alone where the
           reference measure stands withheld wholly and on one row", {
  # The combination that decides the skip of the cell reading for a wholly
  # withheld reference column: without that skip, the keyed mark's row would
  # take a figure note into a column its label note already speaks for.
  index <- withheld_mark_cells(
    withheld_mark_cells_empty_index(), "ssi_rate_table", part = "pooled",
    keys = c(row_kind = "group",
             level = "cardiac_great_vessel_surgery",
             parent_group = NA_character_))
  index <- withheld_mark_cells(index, "ssi_rate_table", part = "pooled")
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    ssi_rate_table = fixture_ssi_rate_benchmark_pooled(),
    withheld = list(ref = index)),
    "tbl-ssi-rate-per-100-procedures",
    extras = list(includeSsiRateGroupsAndStrata = TRUE))

  fn <- column_footnotes(tbl)
  expect_true("The reference dataset withholds this column." %in%
                fn[names(fn) == "pooled_ref"])
  expect_equal(sum(cell_footnotes(tbl, "pooled_ref") ==
                     "The reference dataset withholds this figure."), 0L)
  expect_equal(length(grep("withholds this row", tbl$`_footnotes`$footnotes,
                           fixed = TRUE)), 0L)

  # A wholly withheld bound does not silence the cell reading of the other
  # parts: the keyless bound mark speaks at the column label, and the keyed
  # rate mark on one row stands noted at its cell.
  index <- withheld_mark_cells(
    withheld_mark_cells_empty_index(), "ssi_rate_table", part = "pooled",
    keys = c(row_kind = "group",
             level = "cardiac_great_vessel_surgery",
             parent_group = NA_character_))
  index <- withheld_mark_cells(index, "ssi_rate_table", part = "ci_lower")
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    ssi_rate_table = fixture_ssi_rate_benchmark_pooled(),
    withheld = list(ref = index)),
    "tbl-ssi-rate-per-100-procedures",
    extras = list(includeSsiRateGroupsAndStrata = TRUE))
  tfn <- column_footnotes(tbl)
  expect_true("The reference dataset withholds this column." %in%
                tfn[names(tfn) == "pooled_ref"])
  fn <- cell_footnotes(tbl, "pooled_ref")
  expect_equal(names(fn[fn == "The reference dataset withholds this figure."]),
               "7")
})

test_that("the Partner SSI table does not explain a withheld reference bound
           as an interval that cannot be estimated", {
  # A keyed mark of the reference's lower bound on a row whose reference
  # rate prints without bounds, with the intervals shown: the bound stands
  # withheld, not unestimable. Keyed part marks are matcher cases the
  # format allows, as in the Reference case beside this test.
  index <- withheld_mark_cells(
    withheld_mark_cells_empty_index(), "ssi_rate_table", part = "ci_lower",
    keys = c(row_kind = "depth", level = "deep_incisional",
             parent_group = NA_character_))
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    ssi_rate_table = fixture_ssi_rate_benchmark_pooled(),
    withheld = list(ref = index)),
    "tbl-ssi-rate-per-100-procedures")
  # The row's cell stands noted as withheld and not as unestimable, and it
  # stands noted once: the sparse note accompanies only rows whose interval
  # prints, and this row prints none — its bounds are absent of their own,
  # and the index withholds one of them.
  fn <- cell_footnotes(tbl, "pooled_ref")
  fn3 <- as.character(fn[names(fn) == "3"])
  expect_equal(fn3, "The reference dataset withholds this figure.")
  # The depth row whose reference interval really cannot be estimated
  # keeps its note.
  fn4 <- fn[names(fn) == "4"]
  expect_match(as.character(fn4), "cannot be estimated", fixed = TRUE)

  # A keyless bound mark with the intervals shown withholds the bounds of
  # every reference row: the column note speaks for them, and no row is
  # called unestimable.
  index <- withheld_mark_cells(withheld_mark_cells_empty_index(),
                               "ssi_rate_table", part = "ci_lower")
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    ssi_rate_table = fixture_ssi_rate_benchmark_pooled(),
    withheld = list(ref = index)),
    "tbl-ssi-rate-per-100-procedures",
    extras = list(includeSsiRateGroupsAndStrata = TRUE))
  fn <- column_footnotes(tbl)
  expect_true("The reference dataset withholds this column." %in%
                fn[names(fn) == "pooled_ref"])
  expect_equal(length(grep("cannot be estimated", tbl$`_footnotes`$footnotes,
                           fixed = TRUE)), 0L)
})

test_that("the Partner SSI table keeps a sparse reference row's own note
           where the display drops the withheld bound's interval", {
  # The overall reference row is sparse and holds a real interval; a keyed
  # mark of its lower bound withholds that bound. With the reference
  # interval shown, the withheld note notes its cell alone and the sparse
  # note steps aside; with no reference interval shown, the marked bound
  # withholds a figure the reader never sees, so the row keeps its own
  # sparse note — the one note it would otherwise carry.
  index <- withheld_mark_cells(
    withheld_mark_cells_empty_index(), "ssi_rate_table", part = "ci_lower",
    keys = c(row_kind = "overall", level = NA_character_,
             parent_group = NA_character_))
  tbl <- render_case("Partner-Report", "rate", "benchmark_data", list(
    ssi_rate_table = fixture_ssi_rate_benchmark_pooled(),
    withheld = list(ref = index)),
    "tbl-ssi-rate-per-100-procedures")
  ref_notes <- cell_footnotes(tbl, "pooled_ref")
  ref1 <- paste(as.character(ref_notes[names(ref_notes) == "1"]),
                collapse = " | ")
  expect_match(ref1, "the rate is uncertain.", fixed = TRUE)
  expect_equal(length(grep("withholds this figure",
                           as.character(ref_notes[names(ref_notes) == "1"]),
                           fixed = TRUE)), 0L)

  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    ssi_rate_table = fixture_ssi_rate_benchmark_pooled(),
    withheld = list(ref = index)),
    "tbl-ssi-rate-per-100-procedures")
  ref_notes <- cell_footnotes(tbl, "pooled_ref")
  expect_identical(as.character(ref_notes[names(ref_notes) == "1"]),
                   "The reference dataset withholds this figure.")
  expect_equal(length(grep("equivalent of fewer than",
                           as.character(ref_notes[names(ref_notes) == "1"]),
                           fixed = TRUE)), 0L)

  # The rate view of the row whose reference bounds are absent of their own
  # and whose one bound the index marks: there the marked bound must not
  # read as unestimable either. Its cell keeps the single sparse note and
  # claims nothing. A narrower exclusion, dropping the marked bound from the
  # no-interval reading only where the interval prints, would print the
  # unestimable note on this row instead.
  index <- withheld_mark_cells(
    withheld_mark_cells_empty_index(), "ssi_rate_table", part = "ci_lower",
    keys = c(row_kind = "depth", level = "deep_incisional",
             parent_group = NA_character_))
  tbl <- render_case("Partner-Report", "rate", "benchmark_data", list(
    ssi_rate_table = fixture_ssi_rate_benchmark_pooled(),
    withheld = list(ref = index)),
    "tbl-ssi-rate-per-100-procedures")
  ref_notes <- cell_footnotes(tbl, "pooled_ref")
  ref3 <- as.character(ref_notes[names(ref_notes) == "3"])
  expect_match(ref3, "the rate is uncertain.", fixed = TRUE)
  expect_equal(length(grep("cannot be estimated", ref3, fixed = TRUE)), 0L)
})

test_that("a department's infection rate takes the notes of its own flags", {
  table <- fixture_ssi_rate_benchmark()
  rows <- which(!is.na(table$pooled_own))[1:3]
  flags <- c("sparse_data_own", "no_interval_own", "few_patients_own",
             "df_low_own")
  table[flags] <- FALSE
  table$no_interval_own[rows[1]] <- TRUE
  table$few_patients_own[rows[2]] <- TRUE
  table$df_low_own[rows[3]] <- TRUE
  notes <- function(ci) {
    tbl <- render_case("Partner-Report", ci, "benchmark_data",
                       list(ssi_rate_table = table),
                       "tbl-ssi-rate-per-100-procedures")
    found <- cell_footnotes(tbl, header_en$rate)
    vapply(as.character(rows), function(row) {
      paste(found[names(found) == row], collapse = " ")
    }, character(1), USE.NAMES = FALSE)
  }
  with_interval <- notes("all")
  expect_match(with_interval[1], "so it has no confidence interval",
               fixed = TRUE)
  # For a department, whose clusters are its infants, both flags say that few
  # of them carry the figure.
  expect_match(with_interval[2:3], "Fewer than 9 infants", fixed = TRUE)
  without <- notes("none")
  expect_match(without[1], "cannot be estimated from the data.", fixed = TRUE)
  expect_identical(without[2:3], c("", ""))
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
