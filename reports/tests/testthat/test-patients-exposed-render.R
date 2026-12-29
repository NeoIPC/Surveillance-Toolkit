# Pins the exposed-patients tables of both reports as they render from the
# dataset slots neoipcr's own builders generated (`helper-patients-exposed-
# fixtures.R`, which says how the present engine's differ): the department's
# count and share beside the reference's
# pooled share and quartiles, the department's own mean bare (the engine
# stores no interval on a mean) beside the reference's mean quartiles with
# their order-statistic intervals, the own-only variant without a reference
# block, the shares bare under the interval configurations that leave the
# intervals out, and the no-data note where a stored dataset carries no
# table slot at all or the benchmark join hands over the reference's
# table alone.
#
#   Rscript reports/tests/run-report-tests.R

if (!requireNamespace("gt", quietly = TRUE)) {
  # testthat turns a failed `library()` into a skip, and a skipped file
  # is green: the columns and notes these tests pin would silently go
  # unprotected wherever gt is absent, so its absence fails the suite instead.
  rlang::abort("gt is required to build the exposed-patients tables these tests read")
}

# The render harness — the setup, the chunk extraction, `render_case`, and
# the table readers — is `helper-report-render.R`, shared with the
# resistance, microbiological-testing, and secondary-BSI table tests.

test_that("the Partner exposed-patients table renders the benchmark join over
           the eight factors, the own means bare and the reference's mean
           quartiles with their intervals", {
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    patients_exposed_table = fixture_patients_exposed_benchmark_with_reference()),
    label = "tbl-patients-exposed")

  # One row per factor, in the engine's factor order, under the table's own
  # short labels for the catheters, the ventilations, and the antibiotics.
  expect_equal(as.character(tbl$`_data`$factor),
               c("CVC", "PVC", "INV", "NIV", "Any antibiotic", "Human milk",
                 "Probiotics", "Kangaroo care"))

  # The exposed block first — the department's count and share, then the
  # reference's pooled share and quartiles — then the mean-days block.
  expect_equal(shown_labels(tbl),
               c(header_en$count, "%", header_en$pooled, header_en$q1,
                 header_en$q2, header_en$q3, "Total days", "Mean",
                 header_en$pooled, header_en$q1, header_en$q2, header_en$q3))

  sm <- spanner_members(tbl)
  expect_equal(names(sm),
               c("Patients exposed (%)", "Mean days per exposed patient"))
  expect_equal(sm[[1]], c("count_exp", "rate_exp", "pooled_exp",
                          "q1_exp", "q2_exp", "q3_exp"))
  expect_equal(sm[[2]], c("count_days", "rate_days", "pooled_days",
                          "q1_days", "q2_days", "q3_days"))

  # The counts print whole; the shares and the bounds print with one
  # decimal, the intervals spliced beside their figures, but the pool's sparse
  # shares have whole percents for limits. The department's own figures stand
  # apart from the pool's: the two fixture datasets differ, so a join reading
  # the wrong side could not print matching cells.
  expect_equal(unname(body_cells(tbl, header_en$count)),
               c("7", "2", "1", "2", "3", "8", "0", "2"))
  expect_equal(unname(body_cells(tbl, "%")[1]), "43.8 (19.8–70.1)")
  expect_equal(unname(body_cells(tbl, "%")[2]), "12.5 (1.6–38.3)")
  expect_equal(unname(body_cells(tbl, "%")[6]), "50.0 (24.7–75.3)")
  expect_equal(unname(body_cells(tbl, header_en$pooled, nth = 1L)[1]),
               "50.0 (17–83)")
  expect_equal(unname(body_cells(tbl, header_en$q1, nth = 1L)[1]),
               "33.3 (0.0–66.7)")
  expect_equal(unname(body_cells(tbl, header_en$q2, nth = 1L)[1]),
               "50.0 (0.0–open)")
  expect_equal(unname(body_cells(tbl, header_en$q3, nth = 1L)[1]),
               "66.7 (33.3–open)")

  # The mean days of both sides print without an interval, which this fixture
  # does not hold, while the reference's mean quartiles print with the
  # order-statistic intervals the engine estimates for them.
  expect_equal(unname(body_cells(tbl, "Total days")),
               c("31", "5", "4", "7", "12", "55", "0", "17"))
  expect_equal(unname(body_cells(tbl, "Mean")[1]), "4.4")
  expect_equal(unname(body_cells(tbl, "Mean")[7]), "—")
  days_pooled <- unlist(list(
    body_cells(tbl, "Total days"), body_cells(tbl, "Mean"),
    body_cells(tbl, header_en$pooled, nth = 2L)))
  expect_false(any(grepl("(", days_pooled, fixed = TRUE)))
  # The pool reaches the departments behind the mean days only at human
  # milk, so only that row's three quartile cells carry an interval; the
  # CVC row's day quartiles stay hidden behind bare em dashes.
  expect_equal(unname(body_cells(tbl, header_en$q1, nth = 2L)[1]), "—")
  expect_equal(unname(body_cells(tbl, header_en$q1, nth = 2L)[6]),
               "2.0 (1.0–4.0)")
  expect_equal(unname(body_cells(tbl, header_en$q2, nth = 2L)[6]),
               "3.0 (1.0–open)")
  expect_equal(unname(body_cells(tbl, header_en$q3, nth = 2L)[6]),
               "4.0 (2.0–open)")
  quartile_days <- unlist(list(
    body_cells(tbl, header_en$q1, nth = 2L),
    body_cells(tbl, header_en$q2, nth = 2L),
    body_cells(tbl, header_en$q3, nth = 2L)))
  expect_equal(grep("(", quartile_days, fixed = TRUE), c(6L, 14L, 22L))

  notes <- paste(unlist(tbl$`_footnotes`$footnotes), collapse = "\n")
  # The note is derived at the table itself: it explains the abbreviations
  # the table prints; CI prints nowhere, so no note expands it.
  expect_match(notes, paste("Abbreviations: CVC, central venous catheter;",
                            "INV, invasive ventilation;",
                            "NIV, non-invasive ventilation;",
                            "PVC, peripheral venous catheter."),
               fixed = TRUE)
  expect_no_match(notes, "CI, confidence interval", fixed = TRUE)
  # The exposed share denominates on patients, so its sparse-data footnote
  # names them as the units of the share form.
  expect_match(notes, "16 independent patients in the denominator",
               fixed = TRUE)
  # The with-interval wording: the no-interval footnote shares the
  # threshold clause, so only this tail tells the variants apart.
  expect_match(notes, "the share is uncertain, as its confidence interval shows",
               fixed = TRUE)
  # The means of this fixture hold no interval, so each carries the note that
  # says so and no other; the reference's degrees of freedom below eight get
  # their own note.
  expect_no_match(notes, "the mean is uncertain", fixed = TRUE)
  expect_equal(unique(unname(cell_footnotes(tbl, "rate_days"))),
               paste("Its uncertainty cannot be estimated from the data, so it",
                     "has no confidence interval."))
  expect_match(notes, "fewer than 8 degrees of freedom", fixed = TRUE)
})

test_that("the Partner exposed-patients table keeps only the intervals its
           interval configuration includes, and its notes follow the stored
           flags out of the configuration", {
  rate <- render_case("Partner-Report", "rate", "benchmark_data", list(
    patients_exposed_table = fixture_patients_exposed_benchmark_with_reference()),
    label = "tbl-patients-exposed")

  # The drop of the unused interval columns keeps the visible layout:
  # the same twelve columns, under the same labels, in the same order.
  expect_equal(shown_labels(rate),
               c(header_en$count, "%", header_en$pooled, header_en$q1,
                 header_en$q2, header_en$q3, "Total days", "Mean",
                 header_en$pooled, header_en$q1, header_en$q2, header_en$q3))

  # The department's own interval stays; the pool's and the quartiles'
  # leave their cells bare of parentheses, on the day block too.
  expect_equal(unname(body_cells(rate, "%")[1]), "43.8 (19.8–70.1)")
  expect_equal(unname(body_cells(rate, header_en$pooled, nth = 1L)[1]), "50.0")
  expect_equal(unname(body_cells(rate, header_en$q2, nth = 1L)[1]), "50.0")
  expect_equal(unname(body_cells(rate, header_en$q1, nth = 2L)[6]), "2.0")
  expect_false(any(grepl("(", unlist(list(
    body_cells(rate, header_en$q1, nth = 2L),
    body_cells(rate, header_en$q2, nth = 2L),
    body_cells(rate, header_en$q3, nth = 2L))), fixed = TRUE)))

  # The department's own share clears the threshold on its effective
  # patients, so no share note is due on its own columns. The pool's rows
  # stand below theirs, so the reference block's pooled column carries the
  # short-form note: the configuration leaves the pool's interval out, and
  # the note then names no interval. Only the stored flags decide. The means,
  # which hold no interval in this fixture, say so on the department's side,
  # whose intervals print, and in the short form on the reference's.
  expect_equal(unique(unname(cell_footnotes(rate, "rate_days"))),
               paste("Its uncertainty cannot be estimated from the data, so it",
                     "has no confidence interval."))
  expect_equal(unique(unname(cell_footnotes(rate, "pooled_days"))),
               "Its uncertainty cannot be estimated from the data.")
  rate_fns <- rate$`_footnotes`
  own_notes <- paste(unlist(
    rate_fns$footnotes[rate_fns$colname %in% c("count_exp", "rate_exp")]),
    collapse = "\n")
  expect_false(grepl("share is uncertain", own_notes, fixed = TRUE))
  pool_notes <- paste(unlist(
    rate_fns$footnotes[rate_fns$colname == "pooled_exp"]), collapse = "\n")
  expect_match(pool_notes,
               "The equivalent of fewer than 16 independent patients in the denominator; the share is uncertain.",
               fixed = TRUE)

  none <- render_case("Partner-Report", "none", "benchmark_data", list(
    patients_exposed_table = fixture_patients_exposed_benchmark_with_reference()),
    label = "tbl-patients-exposed")
  expect_equal(shown_labels(none),
               c(header_en$count, "%", header_en$pooled, header_en$q1,
                 header_en$q2, header_en$q3, "Total days", "Mean",
                 header_en$pooled, header_en$q1, header_en$q2, header_en$q3))
  expect_equal(unname(body_cells(none, "%")[1]), "43.8")
  bare <- unlist(list(
    body_cells(none, "%"),
    body_cells(none, header_en$pooled, nth = 1L),
    body_cells(none, header_en$q1, nth = 1L),
    body_cells(none, header_en$q2, nth = 1L),
    body_cells(none, header_en$q3, nth = 1L)))
  expect_false(any(grepl("(", bare, fixed = TRUE)))
  # The same division in the bare configuration: the own columns keep no
  # share note, and the pool's sparse rows keep the short-form note on the
  # reference block's pooled column.
  expect_equal(unique(unname(cell_footnotes(none, "rate_days"))),
               "Its uncertainty cannot be estimated from the data.")
  none_fns <- none$`_footnotes`
  own_notes <- paste(unlist(
    none_fns$footnotes[none_fns$colname %in% c("count_exp", "rate_exp")]),
    collapse = "\n")
  expect_false(grepl("share is uncertain", own_notes, fixed = TRUE))
  pool_notes <- paste(unlist(
    none_fns$footnotes[none_fns$colname == "pooled_exp"]), collapse = "\n")
  expect_match(pool_notes,
               "The equivalent of fewer than 16 independent patients in the denominator; the share is uncertain.",
               fixed = TRUE)
})

test_that("the Partner exposed-patients table drops the reference block for a
           benchmark built without reference data", {
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    patients_exposed_table = fixture_patients_exposed_benchmark_own_only()),
    label = "tbl-patients-exposed")

  # No pooled share, no quartiles — nothing to compare against: four
  # columns, two blocks, and the department's own figures stand alone.
  expect_equal(shown_labels(tbl),
               c(header_en$count, "%", "Total days", "Mean"))
  expect_equal(unname(body_cells(tbl, header_en$count)[1]), "7")
  expect_equal(unname(body_cells(tbl, "%")[1]), "43.8 (19.8–70.1)")
  expect_equal(unname(body_cells(tbl, "Total days")[1]), "31")
  expect_equal(unname(body_cells(tbl, "Mean")[1]), "4.4")

  expect_equal(unname(declared_widths(tbl)), c(30, 15, 20, 15, 20),
               tolerance = 1e-6)
})

test_that("the Reference exposed-patients table renders the reference table
           with quartiles, the mean's quartiles with their intervals, and no
           department counts", {
  tbl <- render_case("Reference-Report", "all", "reference_data", list(
    patients_exposed_table = fixture_patients_exposed_reference_only()),
    label = "tbl-patients-exposed")

  # No department-rate column stands in the Reference Report: the pooled
  # share opens each block, with the quartiles behind it. The count of
  # departments behind the quartiles is dropped — no table text explains it.
  labels <- shown_labels(tbl)
  expect_equal(labels,
               c(header_en$count, header_en$pooled, header_en$q1,
                 header_en$q2, header_en$q3, "Total days", header_en$pooled,
                 header_en$q1, header_en$q2, header_en$q3))
  expect_false(any(grepl("quartile", tolower(labels))))

  expect_equal(as.character(tbl$`_data`$factor),
               c("CVC", "PVC", "INV", "NIV", "Any antibiotic", "Human milk",
                 "Probiotics", "Kangaroo care"))
  expect_equal(unname(body_cells(tbl, header_en$count)),
               c("15", "0", "0", "0", "0", "27", "0", "0"))
  expect_equal(unname(body_cells(tbl, header_en$pooled, nth = 1L)[1]),
               "50.0 (17–83)")
  expect_equal(unname(body_cells(tbl, header_en$pooled, nth = 1L)[2]),
               "0.0")
  expect_equal(unname(body_cells(tbl, header_en$q1, nth = 1L)[1]),
               "33.3 (0.0–66.7)")
  # The quartiles the engine left without bounds print bare, em-dashed
  # where the dataset carries no quartile at all.
  expect_equal(unname(body_cells(tbl, header_en$q1, nth = 1L)[2]), "—")
  # Each median and upper quartile by name: swapping two of the rename
  # sources would otherwise permute the block invisibly.
  expect_equal(unname(body_cells(tbl, header_en$q2, nth = 1L)[1]),
               "50.0 (0.0–open)")
  expect_equal(unname(body_cells(tbl, header_en$q3, nth = 1L)[1]),
               "66.7 (33.3–open)")

  expect_equal(unname(body_cells(tbl, "Total days")[1]), "56")
  expect_equal(unname(body_cells(tbl, header_en$pooled, nth = 2L)[1]), "3.7")
  days_pooled <- unlist(list(
    body_cells(tbl, "Total days"),
    body_cells(tbl, header_en$pooled, nth = 2L)))
  expect_false(any(grepl("(", days_pooled, fixed = TRUE)))
  # The human milk day row pins each quartile by name, with the
  # order-statistic interval the engine estimates for each of them.
  expect_equal(unname(body_cells(tbl, header_en$q1, nth = 2L)[6]),
               "2.0 (1.0–4.0)")
  expect_equal(unname(body_cells(tbl, header_en$q2, nth = 2L)[6]),
               "3.0 (1.0–open)")
  expect_equal(unname(body_cells(tbl, header_en$q3, nth = 2L)[6]),
               "4.0 (2.0–open)")
  quartile_days <- unlist(list(
    body_cells(tbl, header_en$q1, nth = 2L),
    body_cells(tbl, header_en$q2, nth = 2L),
    body_cells(tbl, header_en$q3, nth = 2L)))
  expect_equal(grep("(", quartile_days, fixed = TRUE), c(6L, 14L, 22L))

  notes <- paste(unlist(tbl$`_footnotes`$footnotes), collapse = "\n")
  # The note is derived at the table itself: it explains the abbreviations
  # the table prints; CI prints nowhere, so no note expands it.
  expect_match(notes, paste("Abbreviations: CVC, central venous catheter;",
                            "INV, invasive ventilation;",
                            "NIV, non-invasive ventilation;",
                            "PVC, peripheral venous catheter."),
               fixed = TRUE)
  expect_no_match(notes, "CI, confidence interval", fixed = TRUE)
  expect_match(notes, "16 independent patients in the denominator",
               fixed = TRUE)
  expect_match(notes, "the share is uncertain, as its confidence interval shows",
               fixed = TRUE)
  # Every row of this five-department pool sits below the threshold; the
  # figures without an interval, all means of this fixture among them, carry
  # the no-interval note alone, and the reference degrees of freedom below
  # eight have a note of their own.
  no_interval <- paste("Its uncertainty cannot be estimated from the data, so",
                       "it has no confidence interval.")
  expect_equal(unique(unname(cell_footnotes(tbl, "pooled_days"))), no_interval)
  expect_true(no_interval %in% cell_footnotes(tbl, "pooled_exp"))
  expect_no_match(notes, "the mean is uncertain", fixed = TRUE)
  expect_match(notes, "fewer than 8 degrees of freedom", fixed = TRUE)
})

# The mean days as the present engine stores them, with an interval of their
# own: from the calculated datasets of `fixtures/`.

test_that("the Reference exposed-patients table prints the mean days with their
           interval and the notes on it", {
  stored <- fixture_reference_dataset()
  tbl <- render_case("Reference-Report", "all", "reference_data", stored,
                     label = "tbl-patients-exposed")
  means <- body_cells(tbl, header_en$pooled, nth = 2L)
  expect_equal(unname(means[c(1, 6)]), c("3.7 (2.8–5.0)", "3.0 (2.2–4.1)"))
  # A mean that nobody was exposed for prints a dash and carries no note.
  expect_equal(unique(unname(means[-c(1, 6)])), "—")
  sparse <- paste("The equivalent of fewer than 16 independent exposed",
                  "patients; the mean is uncertain, as its confidence",
                  "interval shows.")
  expect_equal(cell_footnotes(tbl, "count_days"), c("1" = sparse, "6" = sparse))
  expect_length(cell_footnotes(tbl, "pooled_days"), 0L)

  # Without the pooled intervals, the means stand bare, and the note does not
  # speak of one.
  bare <- render_case("Reference-Report", "none", "reference_data", stored,
                      label = "tbl-patients-exposed")
  expect_equal(unname(body_cells(bare, header_en$pooled, nth = 2L)[c(1, 6)]),
               c("3.7", "3.0"))
  sparse <- paste("The equivalent of fewer than 16 independent exposed",
                  "patients; the mean is uncertain.")
  expect_equal(cell_footnotes(bare, "count_days"), c("1" = sparse, "6" = sparse))

  # A limit from 10 on that the engine rounded to two digits claims no decimal,
  # and the flag of few degrees of freedom has its note on the mean's own cell.
  means <- which(stored$patients_exposed_table$measure == "mean_days")
  stored$patients_exposed_table$ci_upper[means[1]] <- 12
  stored$patients_exposed_table$df_low[means[1]] <- TRUE
  tbl <- render_case("Reference-Report", "all", "reference_data", stored,
                     label = "tbl-patients-exposed")
  expect_equal(unname(body_cells(tbl, header_en$pooled, nth = 2L)[1]),
               "3.7 (2.8–12)")
  expect_match(cell_footnotes(tbl, "pooled_days")[["1"]],
               "fewer than 8 degrees of freedom", fixed = TRUE)
})

test_that("the Reference exposed-patients table gives a mean from few
           departments the note on their number", {
  tbl <- render_case("Reference-Report", "all", "reference_data",
                     fixture_calc_reference_dataset(),
                     label = "tbl-patients-exposed")
  expect_equal(unname(body_cells(tbl, header_en$pooled, nth = 2L)[1]), "3.0")
  expect_equal(unique(unname(cell_footnotes(tbl, "pooled_days"))),
               paste("Fewer than 5 departments contribute to this figure, so it",
                     "is given without a confidence interval."))
  expect_length(cell_footnotes(tbl, "count_days"), 0L)
})

test_that("the Partner exposed-patients table prints both sides' mean days with
           their intervals and the notes on them", {
  stored <- antibiotic_shape_benchmark()
  tbl <- render_case("Partner-Report", "all", "benchmark_data", stored,
                     label = "tbl-patients-exposed")
  # The department's limits stand in full.
  expect_equal(unname(body_cells(tbl, "Mean")[c(1, 5)]),
               c("3.0 (1.0–8.8)", "5.0 (1.6–15.2)"))
  expect_equal(unname(body_cells(tbl, header_en$pooled, nth = 2L)[c(1, 5)]),
               c("3.0 (2.6–3.4)", "5.0 (4.5–5.5)"))
  expect_equal(unique(unname(cell_footnotes(tbl, "count_days"))),
               paste("The equivalent of fewer than 16 independent exposed",
                     "patients; the mean is uncertain, as its confidence",
                     "interval shows."))
  expect_match(cell_footnotes(tbl, "rate_days")[["1"]],
               "Fewer than 9 infants", fixed = TRUE)
  expect_length(cell_footnotes(tbl, "pooled_days"), 0L)

  # Each side's interval prints with its own setting.
  own <- render_case("Partner-Report", "rate", "benchmark_data", stored,
                     label = "tbl-patients-exposed")
  expect_equal(unname(body_cells(own, "Mean")[1]), "3.0 (1.0–8.8)")
  expect_equal(unname(body_cells(own, header_en$pooled, nth = 2L)[1]), "3.0")
  none <- render_case("Partner-Report", "none", "benchmark_data", stored,
                      label = "tbl-patients-exposed")
  expect_equal(unname(body_cells(none, "Mean")[1]), "3.0")
  expect_equal(unique(unname(cell_footnotes(none, "count_days"))),
               paste("The equivalent of fewer than 16 independent exposed",
                     "patients; the mean is uncertain."))
  expect_length(cell_footnotes(none, "rate_days"), 0L)

  # The reference's notes stand on its own mean, and a rounded limit from 10 on
  # claims no decimal there, while the department's keeps it.
  means <- which(stored$patients_exposed_table$measure == "mean_days")
  stored$patients_exposed_table$ci_upper_ref[means[1:2]] <- 12
  stored$patients_exposed_table$ci_upper_own[means[1]] <- 12
  stored$patients_exposed_table$sparse_data_ref[means[2]] <- TRUE
  tbl <- render_case("Partner-Report", "all", "benchmark_data", stored,
                     label = "tbl-patients-exposed")
  expect_equal(unname(body_cells(tbl, "Mean")[1]), "3.0 (1.0–12.0)")
  expect_equal(unname(body_cells(tbl, header_en$pooled, nth = 2L)[1]),
               "3.0 (2.6–12)")
  expect_equal(names(cell_footnotes(tbl, "pooled_days")), "2")
  expect_match(cell_footnotes(tbl, "pooled_days")[["2"]],
               "exposed patients; the mean is uncertain, as its", fixed = TRUE)
})

test_that("the Partner exposed-patients table gives a reference's mean from few
           departments the note on their number", {
  tbl <- render_case("Partner-Report", "all", "benchmark_data",
                     fixture_calc_benchmark_dataset(),
                     label = "tbl-patients-exposed")
  expect_equal(unname(body_cells(tbl, header_en$pooled, nth = 2L)[1]), "3.0")
  expect_equal(unique(unname(cell_footnotes(tbl, "pooled_days"))),
               paste("Fewer than 5 departments contribute to this figure, so it",
                     "is given without a confidence interval."))
})

test_that("the Reference exposed-patients table prints its shares bare when
           the configuration leaves the intervals out, and picks the footnote
           variant the pool's interval decides", {
  rate <- render_case("Reference-Report", "rate", "reference_data", list(
    patients_exposed_table = fixture_patients_exposed_reference_only()),
    label = "tbl-patients-exposed")

  # The hidden interval columns leave the visible layout untouched.
  expect_equal(shown_labels(rate),
               c(header_en$count, header_en$pooled, header_en$q1,
                 header_en$q2, header_en$q3, "Total days", header_en$pooled,
                 header_en$q1, header_en$q2, header_en$q3))

  # This report's footnote variant keys on the pool's interval: the
  # rate-only configuration leaves it out, so the shares go bare and the
  # no-interval wording stands.
  expect_equal(unname(body_cells(rate, header_en$pooled, nth = 1L)[1]), "50.0")
  expect_equal(unname(body_cells(rate, header_en$q1, nth = 1L)[1]), "33.3")
  expect_equal(unname(body_cells(rate, header_en$q1, nth = 2L)[6]), "2.0")
  expect_false(any(grepl("(", unlist(list(
    body_cells(rate, header_en$q1, nth = 2L),
    body_cells(rate, header_en$q2, nth = 2L),
    body_cells(rate, header_en$q3, nth = 2L))), fixed = TRUE)))
  rate_notes <- paste(unlist(rate$`_footnotes`$footnotes), collapse = "\n")
  expect_match(rate_notes,
               "The equivalent of fewer than 16 independent patients in the denominator; the share is uncertain.",
               fixed = TRUE)
  expect_false(grepl("as its confidence interval shows", rate_notes,
                     fixed = TRUE))

  none <- render_case("Reference-Report", "none", "reference_data", list(
    patients_exposed_table = fixture_patients_exposed_reference_only()),
    label = "tbl-patients-exposed")
  expect_equal(shown_labels(none),
               c(header_en$count, header_en$pooled, header_en$q1,
                 header_en$q2, header_en$q3, "Total days", header_en$pooled,
                 header_en$q1, header_en$q2, header_en$q3))
  bare <- unlist(list(
    body_cells(none, header_en$pooled, nth = 1L),
    body_cells(none, header_en$q1, nth = 1L),
    body_cells(none, header_en$q2, nth = 1L),
    body_cells(none, header_en$q3, nth = 1L),
    body_cells(none, header_en$pooled, nth = 2L),
    body_cells(none, header_en$q1, nth = 2L),
    body_cells(none, header_en$q2, nth = 2L),
    body_cells(none, header_en$q3, nth = 2L)))
  expect_false(any(grepl("(", bare, fixed = TRUE)))
  none_notes <- paste(unlist(none$`_footnotes`$footnotes), collapse = "\n")
  expect_match(none_notes,
               "The equivalent of fewer than 16 independent patients in the denominator; the share is uncertain.",
               fixed = TRUE)
})

test_that("the Partner exposed-patients table prints its no-data note for a
           stored dataset without the slot", {
  tbl <- NULL
  printed <- capture.output(
    tbl <- render_case("Partner-Report", "all", "benchmark_data", list(),
                       label = "tbl-patients-exposed"))
  expect_null(tbl)
  expect_match(paste(printed, collapse = "\n"),
               "No exposure data available for these report settings.",
               fixed = TRUE)
})

test_that("the Partner exposed-patients table prints its no-data note when a
           stored department dataset meets a reference that carries the
           table, so the join hands over the reference's table alone", {
  tbl <- NULL
  printed <- capture.output(
    tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
      patients_exposed_table = fixture_patients_exposed_benchmark_without_own()),
      label = "tbl-patients-exposed"))
  expect_null(tbl)
  expect_match(paste(printed, collapse = "\n"),
               "No exposure data available for these report settings.",
               fixed = TRUE)
})

test_that("the Reference exposed-patients table prints its no-data note for a
           stored dataset it cannot read a table from", {
  # Where neoipcr is not installed, the table file's tryCatch catches the
  # missing-package error and the note reads the same: this case pins the
  # note, not the getter's rebuilding an older stored dataset.
  tbl <- NULL
  printed <- capture.output(
    tbl <- render_case("Reference-Report", "all", "reference_data", list(),
                       label = "tbl-patients-exposed"))
  expect_null(tbl)
  expect_match(paste(printed, collapse = "\n"),
               "No exposure data available for these report settings.",
               fixed = TRUE)
})

# The engine's first-quartile-at-zero note is stored per measure, beside the
# department counts of its own measure. The captured fixtures carry the flag
# FALSE everywhere, so these two cases flip it on the captured human milk
# rows and give the two measures different department counts: a note reading
# the other measure's counts, or reaching only one measure's rows, could not
# print both texts.

test_that("the Partner exposed-patients table notes a zero first quartile per
           measure, on the share row and the days row", {
  stored <- fixture_patients_exposed_benchmark_with_reference()
  stored$q1_zero_note_ref[11:12] <- TRUE
  stored$zero_departments_ref[11] <- 2L
  stored$zero_departments_ref[12] <- 1L
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    patients_exposed_table = stored),
    label = "tbl-patients-exposed")

  share_notes <- cell_footnotes(tbl, "q1_exp")
  days_notes <- cell_footnotes(tbl, "q1_days")
  expect_equal(names(share_notes), "6")
  expect_equal(unname(share_notes[["6"]]),
               "None recorded in 2 of 5 departments.")
  expect_equal(names(days_notes), "6")
  expect_equal(unname(days_notes[["6"]]),
               "None recorded in 1 of 5 departments.")
})

test_that("the Reference exposed-patients table notes a zero first quartile
           per measure, on the share row and the days row", {
  stored <- fixture_patients_exposed_reference_only()
  stored$q1_zero_note[11:12] <- TRUE
  stored$zero_departments[11] <- 2L
  stored$zero_departments[12] <- 1L
  tbl <- render_case("Reference-Report", "all", "reference_data", list(
    patients_exposed_table = stored),
    label = "tbl-patients-exposed")

  share_notes <- cell_footnotes(tbl, "q1_exp")
  days_notes <- cell_footnotes(tbl, "q1_days")
  expect_equal(names(share_notes), "6")
  expect_equal(unname(share_notes[["6"]]),
               "None recorded in 2 of 5 departments.")
  expect_equal(names(days_notes), "6")
  expect_equal(unname(days_notes[["6"]]),
               "None recorded in 1 of 5 departments.")
})

test_that("the columns that print an interval are wide enough for it", {
  # The widths, in per cent of the text's, from which on "(100.0-100.0)" and,
  # for the mean days, "(10.2-14.1)" stand clear of the next column's in the PDF:
  # 9 and 7.5 in the Reference Report's type, 8.4 and 6.7 in the smaller one of
  # the Partner Report, whose more columns lose more to the space between them.
  widths <- function(tbl) {
    by_column <- stats::setNames(tbl$`_boxhead`$column_width,
                                 tbl$`_boxhead`$var)
    all_widths <- declared_widths(tbl)
    expect_equal(sum(all_widths), 100)
    function(columns) {
      as.numeric(sub("%$", "", unlist(by_column[columns])))
    }
  }
  shares <- c("q1_exp", "q2_exp", "q3_exp")
  means <- c("pooled_days", "q1_days", "q2_days", "q3_days")

  reference <- widths(render_case("Reference-Report", "all", "reference_data", list(
    patients_exposed_table = fixture_patients_exposed_reference_only()),
    label = "tbl-patients-exposed"))
  expect_true(all(reference(c("pooled_exp", shares)) >= 9))
  expect_true(all(reference(means) >= 7.5))

  joined <- list(
    patients_exposed_table = fixture_patients_exposed_benchmark_with_reference())
  partner <- widths(render_case("Partner-Report", "all", "benchmark_data", joined,
                                label = "tbl-patients-exposed"))
  expect_true(all(partner(c("rate_exp", "pooled_exp", shares)) >= 8.4))
  expect_true(all(partner(c("rate_days", means)) >= 6.7))
  # Without the quartiles' intervals, the figures have the room: 15 for
  # "100.0 (99.9-100.0)" on one line, where the figure beside it prints none.
  own <- c("rate_exp", "rate_days")
  pooled <- c("pooled_exp", "pooled_days")
  bare <- function(ci) {
    widths(render_case("Partner-Report", ci, "benchmark_data", joined,
                       label = "tbl-patients-exposed"))
  }
  expect_true(all(bare("rate")(own) >= 15))
  expect_true(all(bare("rate")(pooled) >= 9))
  expect_true(all(bare("pooled")(pooled) >= 15))
  expect_true(all(bare("pooled")(own) >= 9))
  expect_true(all(bare("rate,pooled")(c(own, pooled)) > 10))
})
