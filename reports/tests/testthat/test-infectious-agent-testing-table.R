# Pins the table of microbiological testing: the Tested share the
# engine computes beside the positive share's measures, the three tested
# infection types of the engine's table, the BSI row's missing share tested,
# and the tables' rendering unchanged for a dataset from before the engine.
#
#   Rscript reports/tests/run-report-tests.R

if (!requireNamespace("gt", quietly = TRUE)) {
  # testthat turns a failed `library()` into a skip, and a skipped file
  # is green: the columns and notes these tests pin would silently go
  # unprotected wherever gt is absent, so its absence fails the suite instead.
  stop("gt is required to build the testing tables these tests read")
}

if (!requireNamespace("neoipcr", quietly = TRUE)) {
  # The withheld case below marks its base dataset through the engine, as
  # every withheld case does; the setup action .github/actions/setup-r installs
  # the commit named in reports/tests/fixtures/neoipcr-commit.
  stop("neoipcr is required to mark the withheld fixture this file's blood-culture case uses")
}

# The render harness — the setup, the chunk extraction, `render_case`, and
# the table readers — is `helper-report-render.R`, shared with the
# resistance and secondary-BSI table tests.

# The stub labels in row order.
stub_labels <- function(gt_tbl) {
  as.character(unlist(gt_tbl$`_data`[[1]]))
}

test_that("the Partner testing table prints the Tested share beside its
           rate over the three types the engine gives it, and leaves the BSI
           row's share tested blank", {
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    infectious_agent_detection_rate_per_inf_type_table =
      fixture_detection_own()), label = "tbl-infectious-agent-detection-rate")

  # The columns stand in the built order: the department's share between
  # its count and rate, then the reference's block, its own share last.
  expect_equal(shown_labels(tbl),
               c(header_en$count, header_en$tested, header_en$rate,
                 header_en$pooled, header_en$q1, header_en$q2,
                 header_en$q3, header_en$tested))

  # Each share stands inside the spanner that says whose data the columns
  # are: no share is left outside a spanner to split one. The spanner store
  # holds the variables the labels were set on.
  sm <- spanner_members(tbl)
  expect_equal(sm[[1]], c(header_en$count, header_en$tested, header_en$rate))
  expect_equal(sm[[2]], c(header_en$pooled, header_en$q1, header_en$q2,
                          header_en$q3, "tested_pooled_ref"))

  # Three rows, none of them NEC or all types: the engine's table of the
  # type comes with the three types that have a testing measure, and none
  # for the type without a test of its own or for the mix of all types.
  rows <- stub_labels(tbl)
  expect_equal(length(rows), 3L)
  expect_false(any(grepl("ll types|^Total$", rows)))
  expect_false(any(grepl("nterocolitis", rows)))

  # The BSI row carries no share tested: its form does not record whether
  # a blood culture was taken. The pneumonia row shows 9 of 12 with its
  # interval, and the SSI row, where nothing was cultured, a 0 of 50 —
  # the zero share carries an interval like any other.
  tested_cells <- body_cells(tbl, header_en$tested)
  expect_false(grepl("[0-9]", tested_cells[1]))
  expect_match(tested_cells[2], "75", fixed = TRUE)
  expect_match(tested_cells[3], "0.0", fixed = TRUE)
  expect_match(tested_cells[3], "7.1", fixed = TRUE)

  # The SSI row's positive share stands blank too: the engine's rule for
  # a share without a denominator.
  expect_false(grepl("[0-9]", body_cells(tbl, header_en$rate)[3]))

  # Each share flags on its own denominator: the pneumonia row falls below
  # the threshold with 12 infections of the type (the Tested share's
  # denominator) and with 9 tested infections (the positive share's), and
  # the two notes name what each counts.
  notes <- unlist(tbl$`_footnotes`$footnotes)
  joined <- paste(notes, collapse = "\n")
  expect_match(joined, "16 independent infections of this type in the denominator",
               fixed = TRUE)
  expect_match(joined, "16 independent tested infections in the denominator",
               fixed = TRUE)

  # The engine's N and Rate are the engine's measures: shares over the
  # tested infections, as the engine's own footnote texts define them.
  expect_match(joined, "tested infections of the type whose test recorded",
               fixed = TRUE)
  # And not the pre-engine N footnote, which reads the type's infections:
  # it stands in the earlier texts and must not ride along on engine data.
  expect_false(grepl("identified infectious agents in your department's infants",
                     joined, fixed = TRUE))

  # The rate formula the department's spanner carries is the engine's too:
  # the positive share over the tested infections, not the pre-engine rate
  # over all infections of the type.
  expect_match(joined, "\\text{Positive share}", fixed = TRUE)
  expect_match(joined, "\\text{Number of tested infections}", fixed = TRUE)

  # The Tested footnote defines both shares without naming a header: no
  # column on the page is called "Positive", and the positive one is said
  # to be the share in the rate columns.
  expect_false(grepl("Positive is the share", joined, fixed = TRUE))
  expect_match(joined, "The share in the rate columns", fixed = TRUE)

  # The NEC note's pointer to the secondary-BSI table stands only where
  # the parameter includes that table, and the default keeps it out.
  src <- paste(unlist(tbl$`_source_notes`), collapse = "\n")
  expect_false(grepl("table of secondary bloodstream infections", src,
                     fixed = TRUE))

  expect_equal(sum(declared_widths(tbl)), 100, tolerance = 1e-6)
})

test_that("the Partner testing table marks the BSI row's missing share tested
           with the note on the form's silence", {
  tbl <- render_case("Partner-Report", "rate", "benchmark_data", list(
    infectious_agent_detection_rate_per_inf_type_table =
      fixture_detection_own()), label = "tbl-infectious-agent-detection-rate")

  # The note rides the BSI row (row 1), not a column: every BSI is in the
  # positive share's denominator precisely because the share tested cannot
  # be given, and the other two rows carry a share tested and no such note.
  # The pneumonia row carries the Tested share's own sparse flag on the same
  # column, so the row is named rather than the whole column.
  notes <- cell_footnotes(tbl, header_en$tested)
  expect_true("1" %in% names(notes))
  expect_match(notes[["1"]], "blood culture", fixed = TRUE)
  expect_setequal(names(notes)[grepl("blood culture", notes)], "1")

  # The engine's reference share tested is blank on the BSI row for the same
  # reason, so the same note marks the reference column's cell there too.
  ref_notes <- tbl$`_footnotes`
  ref_notes <- ref_notes[ref_notes$locname == "data" &
                           ref_notes$colname == "tested_pooled_ref", ]
  expect_match(paste(ref_notes$footnotes, collapse = "\n"),
               "blood culture", fixed = TRUE)
})

test_that("the Reference testing table prints both shares' measures and
           carries the note that NEC has no row", {
  gt_tbl <- render_case("Reference-Report", "all", "reference_data", list(
    infectious_agent_detection_rate_per_inf_type_table =
      fixture_detection_ref()), label = "tbl-infectious-agent-detection-rate")

  # One Tested column for the one version the Reference Report prints,
  # beside the count, and the positive share's Pooled and quartiles
  # beside it under their spanner.
  labels <- shown_labels(gt_tbl)
  expect_equal(labels, c(header_en$count, header_en$tested,
                         header_en$pooled, header_en$q1, header_en$q2,
                         header_en$q3))

  # The spanner crowns the positive share's pooled figure and quartiles,
  # and its label is the engine's name of the measure: the positive share,
  # not the pre-engine Infectious Agent Detection Rate.
  sm <- spanner_members(gt_tbl)
  expect_equal(names(sm), "Positive share")
  expect_equal(sm[[1]], c(header_en$pooled, header_en$q1, header_en$q2,
                          header_en$q3))

  rows <- stub_labels(gt_tbl)
  expect_equal(length(rows), 3L)
  expect_false(any(grepl("nterocolitis", rows)))

  # NEC has no row because its infectious agents are recorded only for a
  # secondary BSI; the source note says so and points at the table that
  # gives them.
  notes <- paste(unlist(gt_tbl$`_footnotes`$footnotes), collapse = "\n")
  src <- paste(unlist(gt_tbl$`_source_notes`), collapse = "\n")
  expect_match(src, "NEC has no row", fixed = TRUE)

  # The spanner's rate formula is the engine's measure too.
  expect_match(notes, "\\text{Positive share}", fixed = TRUE)
  expect_match(notes, "\\text{Number of tested infections}", fixed = TRUE)

  # The NEC note's pointer to the secondary-BSI table stands only where the
  # parameter includes that table, and the default keeps it out here too.
  expect_false(grepl("table of secondary bloodstream infections", src,
                     fixed = TRUE))

  # The BSI row's missing share tested carries the note on the form's
  # silence here too, as in the Partner Report.
  expect_match(notes, "blood culture", fixed = TRUE)

  # The share flag names the share's own denominator.
  expect_match(notes, "16 independent infections of this type in the denominator",
               fixed = TRUE)

  expect_equal(sum(declared_widths(gt_tbl)), 100, tolerance = 1e-6)
})

test_that("a testing table with the intervals switched off keeps its share
           and its notes free of any mention of one", {
  tbl <- render_case("Partner-Report", "none", "benchmark_data", list(
    infectious_agent_detection_rate_per_inf_type_table =
      fixture_detection_own()), label = "tbl-infectious-agent-detection-rate")

  # The Tested share stands bare beside the bare rate, and each sparse note
  # names only its share — nothing promises an interval the setting withheld.
  # The zero share of the row without a culture is bare as well.
  expect_match(body_cells(tbl, header_en$tested)[2], "75")
  expect_match(body_cells(tbl, header_en$tested)[3], "0.0", fixed = TRUE)
  expect_equal(grep("(", body_cells(tbl, header_en$tested),
                    fixed = TRUE), integer(0))
  notes <- paste(unlist(tbl$`_footnotes`$footnotes), collapse = "\n")
  expect_match(notes, "16 independent infections of this type in the denominator; the share is uncertain.",
               fixed = TRUE)
  expect_match(notes, "16 independent tested infections in the denominator; the share is uncertain.",
               fixed = TRUE)
  expect_false(grepl("confidence interval", notes, fixed = TRUE))

  expect_equal(sum(declared_widths(tbl)), 100, tolerance = 1e-6)
})

test_that("a testing table from before the engine keeps its rows and prints
           no Tested column", {
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    infectious_agent_detection_rate_per_inf_type_table =
      fixture_detection_old()), label = "tbl-infectious-agent-detection-rate")

  # The header carries the pre-engine columns exactly: the count, the rate,
  # and the reference's block, and nothing else — no Tested column, and no
  # left-over denominator column of the engine data either.
  expect_equal(shown_labels(tbl),
               c(header_en$count, header_en$rate, header_en$pooled,
                 header_en$q1, header_en$q2, header_en$q3))
  rows <- stub_labels(tbl)
  expect_equal(length(rows), 5L)

  # The footnotes keep the pre-engine wording: the rate is the share of
  # the type's infections with an identified agent, not the engine's share
  # of its tested ones.
  notes <- paste(unlist(tbl$`_footnotes`$footnotes), collapse = "\n")
  expect_match(notes, "percentage of infections with identified agent",
               fixed = TRUE)
  expect_false(grepl("tested infections", notes, fixed = TRUE))

  # The rate formula keeps the pre-engine measure too: the rate over all
  # the type's infections, under its old name.
  expect_match(
    notes,
    "Infectious Agent Detection Rate} = \\frac{\\text{Number of infections with agent}}{\\text{Number of infections}}",
    fixed = TRUE)

  expect_equal(sum(declared_widths(tbl)), 100, tolerance = 1e-6)
})

test_that("the Partner testing table stands on infections alone: a
           department whose tested infections all read negative still
           prints its shares", {
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    infectious_agent_detection_rate_per_inf_type_table =
      fixture_detection_own_no_positives()),
    label = "tbl-infectious-agent-detection-rate")

  # The no-data guard now tests the tested share's denominator: the
  # department had infections and had them tested, so it prints. Its Tested
  # shares stand as they are — 9 of 12 on the pneumonia row — while every
  # positive share is a zero.
  expect_equal(shown_labels(tbl),
               c(header_en$count, header_en$tested, header_en$rate,
                 header_en$pooled, header_en$q1, header_en$q2,
                 header_en$q3, header_en$tested))
  expect_match(body_cells(tbl, header_en$tested)[2], "75.0", fixed = TRUE)
  # A zero positive share over nine tested infections carries the exact
  # interval of that count, not a degenerate zero — the upper bound the
  # fixture stores for 0 of 9. The rendered cell is folded to the harness's
  # inline interval form for the comparison.
  expected_ci <- local((function() {
    before <- ls(globalenv())
    on.exit(rm(list = setdiff(ls(globalenv()), before), envir = globalenv()))
    install_render_setup("Partner-Report", "all")
    sub("\\{1\\}", "0.0",
        sub("\\{2\\}", "0.0", sub("\\{3\\}", "33.6", ci_pattern_inline)))
  })())
  expect_match(gsub("[[:space:]]+|<br>", " ", body_cells(tbl, header_en$rate)[2]),
               expected_ci, fixed = TRUE)

  expect_equal(sum(declared_widths(tbl)), 100, tolerance = 1e-6)
})

test_that("the comparison texts name the testing table where it prints, and only there", {
  local((function() {
    before <- ls(globalenv())
    on.exit(rm(list = setdiff(ls(globalenv()), before), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    src <- knitr::purl(report_path("Partner-Report", "_setup.qmd"), quiet = TRUE,
                       output = tempfile(fileext = ".R"))
    named <- function(table, include = TRUE) {
      params <<- list(includeInfectiousAgentDetectionRateTable = include)
      benchmark_data <<- list(infectious_agent_detection_rate_per_inf_type_table = table)
      for (name in c("detection_table_printed", "ref_detection_table"))
        setup_definition("Partner-Report", name, src = src)
      ref_detection_table
    }
    # The sentence that stands in the table's place is caught, not printed.
    prints <- function(table) {
      utils::capture.output(built <- render_case(
        "Partner-Report", "none", "benchmark_data",
        list(infectious_agent_detection_rate_per_inf_type_table = table),
        label = "tbl-infectious-agent-detection-rate"))
      inherits(built, "gt_tbl")
    }
    without <- function(table, column, rows = TRUE, count = 0L) {
      table[[column]][rows] <- count
      table
    }
    reference <- " (@tbl-infectious-agent-detection-rate)"
    # A dataset from before the engine counts the infections with an agent alone.
    cases <- list(
      "with positives" = list(fixture_detection_own(), TRUE),
      "all tests negative" = list(fixture_detection_own_no_positives(), TRUE),
      "no infection" = list(without(fixture_detection_own(), "total_own"), FALSE),
      # A type without a count takes nothing from the others.
      "one count missing" = list(without(
        fixture_detection_own(), "total_own", 3L, NA_integer_), TRUE),
      "every count missing" = list(without(
        fixture_detection_own(), "total_own", count = NA_integer_), FALSE),
      "before the engine" = list(fixture_detection_old(), TRUE),
      "before the engine, no agent" = list(without(fixture_detection_old(), "n_own"), FALSE),
      "no table" = list(NULL, FALSE))
    for (case in names(cases)) {
      table <- cases[[case]][[1L]]
      expect_identical(named(table), if (cases[[case]][[2L]]) reference else "", info = case)
      expect_identical(prints(table), cases[[case]][[2L]], info = case)
      expect_identical(named(table, include = FALSE), "", info = case)
    }
  })())
})

test_that("the blood-culture note marks the reference's Tested cell on the
           BSI row alone, and a mark blanking another row's Tested cell
           stands under the withheld-cell note", {
  slot <- "infectious_agent_detection_rate_per_inf_type_table"
  # The blood-culture note needs a reference BSI row with a standing share,
  # so the case reads the family whose reference holds primary sepsis.
  base <- withheld_base("bsi")
  # The engine's mark on the SSI row is what blanks the Tested cell for the
  # withheld-cell note; the marked benchmark hands the joined table in the
  # grid order the engine builds it.
  ref_slot <- withheld_reference_slot(base, slot)
  ds <- withheld_dataset_with_marks(
    stats::setNames(list(ref_slot), slot),
    list(list(table = slot, part = "tested_pooled", keys = c(inf = "ssi"))))
  merged <- withheld_reference_join(ds, slot)

  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    infectious_agent_detection_rate_per_inf_type_table = merged,
    dataset_names = c("own", "ref"),
    withheld = list(ref = ds$withheld)),
    label = "tbl-infectious-agent-detection-rate")

  # Each Tested column's note reads its own share's pair: the reference
  # lost its share tested on the SSI row, where the department never had a
  # share to lose, and the blood-culture explanation belongs to the BSI
  # row alone — the engine computes a Tested share only for the types
  # beside it (`get_infectious_agent_detection_rate_per_inf_type_table()` in
  # neoipcr's R/calc-tables.R), so on any other row a blank Tested cell has another cause to
  # speak for it.
  ref_notes <- tbl$`_footnotes`
  ref_notes <- ref_notes[ref_notes$locname == "data" &
                           ref_notes$colname == "tested_pooled_ref", ]
  ref_blood <- ref_notes[grepl("blood culture", ref_notes$footnotes), ]
  expect_setequal(as.character(ref_blood$rownum), "1")

  # The SSI row's blanked Tested cell stands under the withheld-cell note:
  # the mark caused the blank, and only the mark may explain it.
  ref_cell <- ref_notes[ref_notes$rownum == "3", ]
  expect_true(
    "The reference dataset withholds this figure." %in% ref_cell$footnotes)

  # The department's Tested column still marks only its own BSI row.
  own_notes <- cell_footnotes(tbl, header_en$tested)
  expect_setequal(names(own_notes)[grepl("blood culture", own_notes)], "1")
})

test_that("the NEC note points at the secondary-BSI table when the
           parameter includes it", {
  gt_tbl <- render_case("Reference-Report", "all", "reference_data", list(
    infectious_agent_detection_rate_per_inf_type_table =
      fixture_detection_ref()),
    label = "tbl-infectious-agent-detection-rate",
    extras = list(includeSecondaryBsiRateTable = TRUE))

  src <- paste(unlist(gt_tbl$`_source_notes`), collapse = "\n")
  expect_match(src, "NEC has no row", fixed = TRUE)
  expect_match(src, "given in the table of secondary bloodstream infections",
               fixed = TRUE)
  # The note promises what that table holds — the follow-up per primary
  # infection type — not agent findings, which it gives nowhere.
  expect_match(src, "How often a pneumonia, NEC, or SSI was followed by a secondary bloodstream infection",
               fixed = TRUE)
})

test_that("the engine's Reference testing table footnotes its count and pooled columns as the engine's measures", {
  gt_tbl <- render_case("Reference-Report", "all", "reference_data", list(
    infectious_agent_detection_rate_per_inf_type_table =
      fixture_detection_ref()),
    label = "tbl-infectious-agent-detection-rate")

  notes <- paste(unlist(gt_tbl$`_footnotes`$footnotes), collapse = "\n")
  expect_match(notes, "tested infections whose test recorded", fixed = TRUE)
  expect_match(
    notes,
    "positive share calculated across the tested infections of all departments",
    fixed = TRUE)
  expect_no_match(notes, "Infectious Agent Detection Rate calculated across",
                  fixed = TRUE)
})

test_that("the engine's Partner testing table footnotes the pooled column with the positive share", {
  gt_tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    infectious_agent_detection_rate_per_inf_type_table =
      fixture_detection_own()),
    label = "tbl-infectious-agent-detection-rate")

  notes <- paste(unlist(gt_tbl$`_footnotes`$footnotes), collapse = "\n")
  expect_match(
    notes,
    "infections of the type whose test recorded an infectious agent",
    fixed = TRUE)
  expect_match(
    notes,
    "positive share calculated across the tested infections of all departments",
    fixed = TRUE)
  expect_no_match(notes, "Infectious Agent Detection Rate calculated across",
                  fixed = TRUE)
})

test_that("a Reference testing table from before the engine prints no
           Tested column and keeps the earlier measure's formula", {
  gt_tbl <- render_case("Reference-Report", "all", "reference_data", list(
    infectious_agent_detection_rate_per_inf_type_table =
      fixture_detection_ref_old()),
    label = "tbl-infectious-agent-detection-rate")

  expect_equal(shown_labels(gt_tbl),
               c(header_en$count, header_en$pooled, header_en$q1,
                 header_en$q2, header_en$q3))

  # The spanner and its formula keep the pre-engine name and denominator —
  # the same selection the Partner table makes, on this side of the pair.
  expect_equal(names(spanner_members(gt_tbl)),
               "Infectious Agent Detection Rate")
  notes <- paste(unlist(gt_tbl$`_footnotes`$footnotes), collapse = "\n")
  expect_match(notes, "\\text{Number of infections}}", fixed = TRUE)
  expect_match(notes, "aggregated number of infections where at least one",
               fixed = TRUE)
  expect_match(notes, "Infectious Agent Detection Rate calculated across all infants",
               fixed = TRUE)

  expect_equal(sum(declared_widths(gt_tbl)), 100, tolerance = 1e-6)
})

test_that("a Partner table with a second share leaves the reference's columns their room", {
  tables <- list(
    `tbl-infectious-agent-detection-rate` = list(
      infectious_agent_detection_rate_per_inf_type_table = fixture_detection_own()),
    `tbl-secondary-bsi-rates` = list(
      secondary_bsi_rate_table = fixture_secbsi_own()))
  # In per cent of the text's width, a column holds the head "Pooled" in bold
  # with its mark from 6.5 on, and "(100.0-100.0)" on a line of its own from 10
  # on in the smaller type of the table with every interval.
  needs <- c(none = 6.5, rate = 6.5, all = 10)
  for (label in names(tables)) for (ci in names(needs)) {
    tbl <- render_case("Partner-Report", ci, "benchmark_data", tables[[label]],
                       label = label)
    info <- paste(label, ci)
    widths <- declared_widths(tbl)
    expect_equal(sum(widths), 100, tolerance = 1e-6, info = info)
    reference <- c(header_en$pooled, header_en$q1, header_en$q2, header_en$q3)
    expect_true(all(widths[reference] >= needs[[ci]]), info = info)
  }
})
