# The contributors' statement beneath a pooled table:
# the table's entry of the dataset's table_contributors slot words itself
# through contributors_statement(); a withheld number of patients leaves the
# patients out of the sentence, and an absent slot — a dataset saved before
# the contributors arrived, or a Partner Report benchmarked without a
# reference dataset beside it — leaves the statement out entirely. The
# patients_withheld argument opens the departments-only sentence; a per-class
# dataset instead stores a withheld number of patients as a blank cell, so the
# table files' call, contributors_note(), reads the patients through and lets
# that blank reach the departments-only sentence on its own.

# The render cases drive the Reference table chunks over stored datasets, and
# the chunks call neoipcr's getters directly (get_incidence_density_rate_table()
# and its siblings); without the package the getter is not present to read the
# stored dataset, the render cannot run, and a skipped case would stay green
# while the render went unchecked. neoipcr is required, not skipped; the CI
# step running this suite installs the commit
# reports/tests/fixtures/neoipcr-commit records, which the fixtures were
# generated at. The guard is file-wide so the render cases fail loudly here
# rather than each skipping quietly, which would leave the file green with
# its render unchecked.
if (!requireNamespace("neoipcr", quietly = TRUE)) {
  stop("neoipcr is required to render the pooled tables these tests read; the CI step installs the commit named in reports/tests/fixtures/neoipcr-commit")
}

# The stored pools here are too small for quartiles, and a table that shows none
# names no departments that enter them. So each row without a quartile gets one
# with no interval, for the tests of what the statement then says;
# test-empty-quartile-columns.R holds the tables without any.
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

# A row's name as the statement takes it from the stub: without the dash of a
# row that belongs to the one above it.
name_in_text <- function(labels) sub("\\- ", "", labels, fixed = TRUE)

# The notes beneath a table that hold Markdown and are not read as such, so
# that its marks would print.
raw_markdown_notes <- function(gt_tbl) {
  plain <- Filter(function(note) !inherits(note, "from_markdown"),
                  gt_tbl$`_source_notes`)
  grep("[\\^*\\\\]", unlist(plain), value = TRUE)
}

# The statement beneath the table of resistant infections, which a sentence on
# the departments that a row leaves out follows.
untested_sentence <- paste(
  "A row leaves out the departments that found infectious agents of the row to",
  "which its resistance category applies, but tested none of them for this",
  "resistance.")
abr_statement <- function(gt_tbl) {
  notes <- unlist(gt_tbl$`_source_notes`)
  expect_identical(notes[length(notes)], untested_sentence)
  expect_identical(raw_markdown_notes(gt_tbl), character(0))
  notes[length(notes) - 1L]
}

# The rows' counts in a table that repeats its rows' names under the
# resistance categories: each category's name opens its rows.
counts_by_category <- function(labels, counts, abr) {
  headings <- c("3gcr" = "3^rd^ gen. cephalosporin resistance (3GCR)",
                car = "Carbapenem resistance (CARBR)",
                cor = "Colistin resistance (COLR)",
                mrsa = "Methicillin-resistant Staphylococcus aureus (MRSA)",
                vre = "Vancomycin-resistant Enterococcus (VRE)")
  abr <- as.character(abr)
  expect_gt(length(unique(abr)), 1L)
  expect_gt(anyDuplicated(labels), 0L)
  paste(vapply(unique(abr), function(category) {
    rows <- abr == category
    paste0(headings[[category]], ": ",
           paste0(labels[rows], " ", counts[rows], collapse = ", "))
  }, character(1L)), collapse = "; ")
}

test_that("the contributors' statement words the table's entry and leaves out what it lacks", {
  contrib <- data.frame(
    table = c("usage_density_rate_table", "abr_infection_rate_table",
              "abr_infection_rate_table"),
    abr = c(NA_character_, "3gcr", NA_character_),
    row = c(NA_character_, "Total", NA_character_),
    n_departments = c(6L, 5L, 7L),
    n_patients = c(210L, 190L, 205L),
    stringsAsFactors = FALSE)
  local((function() {
    install_render_setup("Reference-Report", "none")
    sR$decimal_mark <<- table_decimal_mark(locale_gt)
    cS <- sR$contributors
    expect_identical(
      contributors_statement(NULL, "usage_density_rate_table", FALSE, sR),
      character(0))
    expect_identical(
      contributors_statement(contrib, "surgery_rate_table", FALSE, sR),
      character(0))
    expect_identical(
      contributors_statement(contrib, "usage_density_rate_table", FALSE, sR),
      interpolate_translation(cS$pooledPatients, column = "Pooled",
                              departments = "6", patients = "210"))
    expect_identical(
      contributors_statement(contrib, "usage_density_rate_table", TRUE, sR),
      interpolate_translation(cS$pooledOnly, column = "Pooled",
                              departments = "6"))
    # A table whose pooled figures stand under another heading names that one.
    for (withheld in c(FALSE, TRUE)) {
      expect_match(
        contributors_statement(contrib, "usage_density_rate_table", withheld,
                               sR, column = "Rate"),
        "^Rate: 6 departments", info = withheld)
    }
    days <- list(rule = "days", units = "patient-days", departments = 5L)
    expect_identical(
      contributors_statement(contrib, "usage_density_rate_table", FALSE, sR,
                             inclusion = days),
      interpolate_translation(
        cS$pooledPatientsQuartiles,
        departments = "6", patients = "210", quartile_departments = "5",
        inclusion_rule = interpolate_translation(cS$inclusionDays,
                                                 units = "patient-days")))
    count <- list(rule = "count", units = "infections", departments = 6L)
    expect_identical(
      contributors_statement(contrib, "abr_infection_rate_table", FALSE, sR,
                             abr = "3gcr", row = "Total", inclusion = count),
      interpolate_translation(
        cS$pooledPatientsQuartiles,
        departments = "5", patients = "190", quartile_departments = "6",
        inclusion_rule = interpolate_translation(cS$inclusionCount,
                                                 units = "infections")))
    # A patient count reaching the separator thousands prints with it.
    contrib2 <- contrib
    contrib2$n_patients[1] <- 12345L
    expect_match(
      contributors_statement(contrib2, "usage_density_rate_table", FALSE, sR),
      paste0("12", sR$digit_group_separator, "345"), fixed = TRUE)
  })())
})

# The statement agrees with every count it prints. English takes the
# singular at one and the plural elsewhere, in the pooled half as in the
# Quartiles one; the shared-count sentence opens with the anchor the
# template gives the table — "for each row" where the unit names the row's
# denominator, "for each share" in the share table, plain where neither
# refers to a row — and the singular of the Quartiles half drops the
# demonstrative: "1 department with at least 50 patient-days.", where the
# plural reads "12 departments, those with …". The per-row list keeps the
# plural noun whatever a row's count is, the list standing for counts that
# differ. Every form is one the dataset's stored counts can reach: a class
# edition pools a single department, a table can pool a single patient.
test_that("the statement agrees with every count it prints", {
  counts <- function(n) if (n == 1L) {
    c("1 department", "1 patient")
  } else {
    c(paste(n, "departments"), paste(n, "patients"))
  }
  # The shared-count half keeps its number agreement under the anchor the
  # table's scope gives: "{q} departments, those with {rule}" for several
  # departments, "1 department with {rule}" for one.
  quartiles <- function(scope, q, rule) {
    anchor <- switch(scope, row = "for each row, ", share = "for each share, ",
                     "")
    tail <- if (q == 1L) {
      paste0("1 department with ", rule)
    } else {
      paste0(q, " departments, those with ", rule)
    }
    paste0("Quartiles: ", anchor, tail, ".")
  }
  pooled <- function(d, p) {
    dn <- counts(d)[1]
    paste0("Pooled: ", dn, ", ", counts(p)[2], ".")
  }
  contrib <- function(d, p) {
    data.frame(table = "usage_density_rate_table", abr = NA_character_,
               row = NA_character_, n_departments = d, n_patients = p,
               stringsAsFactors = FALSE)
  }
  local((function() {
    install_render_setup("Reference-Report", "none")
    sR$decimal_mark <<- table_decimal_mark(locale_gt)
    cS <- sR$contributors
    rule <- interpolate_translation(cS$inclusionDays, units = "patient-days")
    # The departments-only sentence: withheld and missing patient counts.
    for (d in c(1L, 2L)) {
      expect_identical(
        as.character(contributors_statement(
          contrib(d, 2L), "usage_density_rate_table", TRUE, sR)),
        paste0("Pooled: ", counts(d)[1], "."))
    }
    # The pooled half, without quartiles, in all four combinations.
    for (d in c(1L, 2L)) {
      for (p in c(1L, 2L)) {
        expect_identical(
          as.character(contributors_statement(
            contrib(d, p), "usage_density_rate_table", FALSE, sR)),
          pooled(d, p))
      }
    }
    # The shared-count sentence in all three anchors and all eight count
    # combinations.
    for (scope in c("plain", "row", "share")) {
      for (d in c(1L, 2L)) {
        for (p in c(1L, 2L)) {
          for (q in c(1L, 2L)) {
            expect_identical(
              as.character(contributors_statement(
                contrib(d, p), "usage_density_rate_table", FALSE, sR,
                inclusion = list(rule = "days", units = "patient-days",
                                 departments = q, scope = scope))),
              paste0(pooled(d, p), " ", quartiles(scope, q, rule)))
          }
        }
      }
    }
    # The per-row list: the noun of the list is plural whatever a row's
    # count is, and the anchor follows the table's own. Only the pooled
    # half agrees with its counts here.
    for (scope in c("row", "share")) {
      for (d in c(1L, 2L)) {
        for (p in c(1L, 2L)) {
          labels <- c("CVC", "PVC")
          per_row_counts <- "CVC 1, PVC 2"
          anchor <- if (identical(scope, "share")) {
            "for each share"
          } else {
            "for each row"
          }
          expect_identical(
            as.character(contributors_statement(
              contrib(d, p), "usage_density_rate_table", FALSE, sR,
              inclusion = list(rule = "days", units = "patient-days",
                               labels = labels, counts = c(1L, 2L),
                               scope = scope))),
            paste0(pooled(d, p), " Quartiles: ", anchor,
                   ", the departments with ", rule, ": ", per_row_counts,
                   "."))
        }
      }
    }
    # The two-measure sentence: the pooled half agrees, the clauses stay
    # unanchored as the template has them, and each clause agrees with its
    # own entering count, singular reading "1 department with …".
    for (d in c(1L, 2L)) {
      for (p in c(1L, 2L)) {
        expect_identical(
          as.character(contributors_statement(
            contrib(d, p), "usage_density_rate_table", FALSE, sR,
            measures = list(
              list(rule = "days", units = "patient-days", counts = 1L),
              list(measure = "the share of all days of therapy", rule = "days",
                   units = "days of therapy", counts = 2L)))),
          paste0(pooled(d, p), " Quartiles: 1 department with ", rule,
                 "; for the share of all days of therapy, 2 departments, those with ",
                 "at least 50 days of therapy", "."))
        expect_identical(
          as.character(contributors_statement(
            contrib(d, p), "usage_density_rate_table", FALSE, sR,
            measures = list(
              list(rule = "days", units = "patient-days", counts = 2L),
              list(measure = "the share of all days of therapy", rule = "days",
                   units = "days of therapy", counts = 1L)))),
          paste0(pooled(d, p), " Quartiles: 2 departments, those with ",
                 rule, "; for the share of all days of therapy, 1 department with ",
                 "at least 50 days of therapy", "."))
      }
    }
  })())
})

# A withheld number of patients leaves the statement departments-only, and a
# missing patient count reads as one not to print, the way a withheld one
# does: the sentence never names "NA patients".
test_that("a missing patient count leaves the statement departments-only", {
  contrib <- data.frame(
    table = "usage_density_rate_table",
    abr = NA_character_, row = NA_character_,
    n_departments = 6L, n_patients = NA_integer_,
    stringsAsFactors = FALSE)
  local((function() {
    install_render_setup("Reference-Report", "none")
    cS <- sR$contributors
    expect_identical(
      contributors_statement(contrib, "usage_density_rate_table", FALSE, sR),
      interpolate_translation(cS$pooledOnly, column = "Pooled",
                              departments = "6"))
  })())
})

# An entry blanked whole — as the engine leaves it where a withheld
# coordinate names no part — carries no department count either, and the
# statement a table can say nothing of stands out entirely: it never reads
# "Pooled: NA departments."
test_that("an entry blanked whole leaves the statement out", {
  blanked <- data.frame(
    table = "usage_density_rate_table",
    abr = NA_character_, row = NA_character_,
    n_departments = NA_integer_, n_patients = NA_integer_,
    stringsAsFactors = FALSE)
  local((function() {
    install_render_setup("Reference-Report", "none")
    expect_identical(
      contributors_statement(blanked, "usage_density_rate_table", FALSE, sR),
      character(0))
    # The same through the render's own reader.
    expect_identical(
      contributors_note(list(table_contributors = blanked),
                        "usage_density_rate_table", sR),
      character(0))
  })())
})

# The table files attach the statement through contributors_note(): a
# dataset without the contributors renders without the line, and an entry
# whose patients stand withheld gives the departments-only form.
test_that("the infectious-agent resistance table carries the reference's contributors", {
  contrib <- data.frame(
    table = "infectious_agent_resistance_rate_table",
    abr = NA_character_, row = NA_character_,
    n_departments = 6L, n_patients = 210L, stringsAsFactors = FALSE)
  notes_of <- function(gt_tbl)
    paste(unlist(gt_tbl$`_source_notes`), collapse = "\n")
  gt_tbl <- render_case("Reference-Report", "none", "reference_data", list(
    infectious_agent_resistance_rate_table = fixture_resistance_ref(),
    table_contributors = contrib), label = "tbl-organism-resistance-rate")
  expect_match(notes_of(gt_tbl),
               "Pooled: 6 departments, 210 patients.", fixed = TRUE)
  gt_tbl <- render_case("Reference-Report", "none", "reference_data", list(
    infectious_agent_resistance_rate_table = fixture_resistance_ref()),
    label = "tbl-organism-resistance-rate")
  expect_no_match(notes_of(gt_tbl), "Pooled:", fixed = TRUE)
})

# The exposed-patients table pools two measures whose departments differ
# between them, so its statement carries one clause per measure: the share's
# rows enter alike and name their shared count, the mean days' rows differ
# and name every row that carries a count, at nought included, so the blank
# quartiles print their reason. A row whose count is missing stands no name.
# The fixture's five departments leave quartile limits open, whose note stands
# before the statement.
test_that("the exposed-patients table gives its contributors one clause per measure", {
  notes_of <- function(gt_tbl)
    paste(unlist(gt_tbl$`_source_notes`), collapse = "\n")
  local((function() {
    install_render_setup("Reference-Report", "all")
    cS <- sR$contributors
    pe <- sR$`tbl-patients-exposed`
    open_note <- interpolate_translation(
      sR$interval_open_note, open = sR$interval_open)
    expected <- as.character(interpolate_translation(
      cS$pooledPatientsQuartilesMeasures,
      departments = "18", patients = "311",
      clauses = paste0(
        interpolate_translation(
          cS$measureShared, measure = pe$measure_exposed,
          quartile_departments = "5",
          inclusion_rule = interpolate_translation(cS$inclusionCount,
                                                   units = cS$unitsPatients)),
        "; ",
        interpolate_translation(
          cS$measurePerRow, measure = pe$measure_mean_days,
          inclusion_rule = interpolate_translation(
            cS$inclusionCount, units = cS$unitsExposedPatients),
          counts = paste(paste0(
            c(sR$cvc_sc, sR$pvc_sc, sR$inv_sc, sR$niv_sc,
              sR$`tbl-risk-density-rates`$any_antibiotic,
              sR$human_milk_sc, sR$probiotics_sc, sR$kangaroo_care_sc),
            " ", c(1, 0, 0, 0, 0, 5, 0, 0)),
            collapse = ", ")))))
    contrib <- data.frame(
      table = "patients_exposed_table",
      abr = NA_character_, row = NA_character_,
      n_departments = 18L, n_patients = 311L, stringsAsFactors = FALSE)
    gt_tbl <- render_case("Reference-Report", "all", "reference_data", list(
      patients_exposed_table = fixture_patients_exposed_reference_only(),
      table_contributors = contrib),
      label = "tbl-patients-exposed")
    expect_identical(notes_of(gt_tbl), paste0(open_note, "\n", expected))
  })())
})

# The Partner Report's statement stands beneath its own table and names the
# reference the benchmark joined from, as the benchmark carries it: the
# entry under `ref`, the rows' counts in its own joined table.
test_that("the Partner exposed-patients table carries the reference's contributors", {
  notes_of <- function(gt_tbl)
    paste(unlist(gt_tbl$`_source_notes`), collapse = "\n")
  local((function() {
    install_render_setup("Partner-Report", "all")
    cS <- sR$contributors
    pe <- sR$`tbl-patients-exposed`
    open_note <- interpolate_translation(
      sR$interval_open_note, open = sR$interval_open)
    expected <- as.character(interpolate_translation(
      cS$pooledPatientsQuartilesMeasures,
      departments = "18", patients = "311",
      clauses = paste0(
        interpolate_translation(
          cS$measureShared, measure = pe$measure_exposed,
          quartile_departments = "5",
          inclusion_rule = interpolate_translation(cS$inclusionCount,
                                                   units = cS$unitsPatients)),
        "; ",
        interpolate_translation(
          cS$measurePerRow, measure = pe$measure_mean_days,
          inclusion_rule = interpolate_translation(
            cS$inclusionCount, units = cS$unitsExposedPatients),
          counts = paste(paste0(
            c(sR$cvc_sc, sR$pvc_sc, sR$inv_sc, sR$niv_sc,
              sR$`tbl-risk-density-rates`$any_antibiotic,
              sR$human_milk_sc, sR$probiotics_sc, sR$kangaroo_care_sc),
            " ", c(1, 0, 0, 0, 0, 5, 0, 0)),
            collapse = ", ")))))
    tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
      patients_exposed_table =
        fixture_patients_exposed_benchmark_with_reference(),
      table_contributors = list(ref = data.frame(
        table = "patients_exposed_table",
        abr = NA_character_, row = NA_character_,
        n_departments = 18L, n_patients = 311L, stringsAsFactors = FALSE))),
      label = "tbl-patients-exposed")
    expect_identical(notes_of(tbl), paste0(open_note, "\n", expected))
  })())
  # A benchmark saved without contributors prints none.
  tbl <- render_case("Partner-Report", "all", "benchmark_data", list(
    patients_exposed_table =
      fixture_patients_exposed_benchmark_with_reference()),
    label = "tbl-patients-exposed")
  expect_no_match(notes_of(tbl), "Pooled:", fixed = TRUE)
})

# Where a table's rows differ in their entering departments, the statement
# gives the rule and the name and count of every row that carries a count,
# at nought included.
test_that("the statement names each row where the rows enter differently", {
  contrib <- data.frame(
    table = "dev_ass_incidence_density_rate_table",
    abr = NA_character_, row = NA_character_,
    n_departments = 6L, n_patients = 210L, stringsAsFactors = FALSE)
  local((function() {
    install_render_setup("Reference-Report", "none")
    cS <- sR$contributors
    expect_identical(
      contributors_statement(
        contrib, "dev_ass_incidence_density_rate_table", FALSE, sR,
        inclusion = list(rule = "days", units = "device-days",
                         labels = c("CVC", "PVC", "INV"),
                         counts = c(12L, 15L, 0L))),
      interpolate_translation(
        cS$pooledPatientsQuartilesPerRow,
        departments = "6", patients = "210",
        inclusion_rule = interpolate_translation(cS$inclusionDays,
                                                 units = "device-days"),
        counts = "CVC 12, PVC 15, INV 0"))
    # A measure whose rows all enter on no department names its nought, so
    # the blank quartiles print their reason; a measure whose counts are all
    # missing speaks no clause, and the statement leaves the Quartiles half
    # out.
    expect_identical(
      contributors_statement(
        contrib, "dev_ass_incidence_density_rate_table", FALSE, sR,
        measures = list(list(
          measure = "the mean days", rule = "days", units = "device-days",
          labels = c("CVC", "PVC"), counts = c(0L, NA_integer_)))),
      interpolate_translation(
        cS$pooledPatientsQuartilesMeasures,
        departments = "6", patients = "210",
        clauses = interpolate_translation(
          cS$measureShared, measure = "the mean days",
          quartile_departments = "0",
          inclusion_rule = interpolate_translation(
            cS$inclusionDays, units = "device-days"))))
    expect_identical(
      contributors_statement(
        contrib, "dev_ass_incidence_density_rate_table", FALSE, sR,
        measures = list(list(
          measure = "the mean days", rule = "days", units = "device-days",
          labels = c("CVC", "PVC"),
          counts = c(NA_integer_, NA_integer_)))),
      interpolate_translation(cS$pooledPatients, column = "Pooled",
                              departments = "6", patients = "210"))
  })())
})

# The density tables of a stored dataset, driven as the render drives them:
# `reference-dataset.json` is a stored reference dataset — a classed pool of
# 15 departments from the engine's own exposure builder — so the
# getter hands the chunk the table as stored. Its incidence rows and its
# rows of infection rates with resistant infectious agents all enter on the
# same 15 departments, which gives the shared clause; its device-
# associated, resistance-test, detection, and secondary-BSI rows enter
# nowhere and name their nought.
# The pooled half counts who contributes to the table: 45 of the 90 patients
# have device-days, and none has an infection that the other three divide by.
# Its exposure rows enter on 15 departments and its Access share on none,
# so the table of risk density gives one clause per rule. A table the stored
# dataset does not carry fails in the getter, which is what the render of a
# dataset saved without that table shows.
test_that("a stored dataset hands its density tables' contributors to the report", {
  notes_of <- function(gt_tbl)
    paste(unlist(gt_tbl$`_source_notes`), collapse = "\n")
  local((function() {
    install_render_setup("Reference-Report", "all")
    cS <- sR$contributors
    rd <- showing_quartiles(fixture_reference_dataset())
    gt_tbl <- render_case("Reference-Report", "all", "reference_data", rd,
                          label = "tbl-incidence-density-rates")
    expect_identical(notes_of(gt_tbl), as.character(interpolate_translation(
      cS$pooledPatientsQuartiles, departments = "15", patients = "90",
      quartile_departments = "15",
      inclusion_rule = interpolate_translation(cS$inclusionDays,
                                               units = cS$unitsPatientDays))))
    # The shared-count sentence opens with the anchor the template gives
    # the table: "for each row" where the unit names the row's own
    # denominator, "for each share" in the share table. The expectation
    # pins the English rather than reading the strings back, so the wrong
    # anchor in a wiring fails.
    gt_tbl <- render_case("Reference-Report", "all", "reference_data", rd,
                          label = "tbl-device-associated-incidence-density-rates")
    expect_identical(notes_of(gt_tbl), paste(
      "Pooled: 15 departments, 45 patients. Quartiles: for each row,",
      "0 departments, those with at least 50 days of its device."))
    gt_tbl <- render_case("Reference-Report", "all", "reference_data", rd,
                          label = "tbl-resistance-test-rate")
    expect_identical(notes_of(gt_tbl), paste(
      "Pooled: 0 departments, 0 patients. Quartiles: for each row,",
      "0 departments, those with at least 5 applicable detections."))
    gt_tbl <- render_case("Reference-Report", "all", "reference_data", rd,
                          label = "tbl-secondary-bsi-rates")
    expect_identical(notes_of(gt_tbl), paste(
      "Pooled: 0 departments, 0 patients. Quartiles: for each row,",
      "0 departments, those with at least 5 followed-up infections of the",
      "type."))
    gt_tbl <- render_case("Reference-Report", "all", "reference_data", rd,
                          label = "tbl-infectious-agent-detection-rate")
    # The contributors note is the last source note the chunk adds.
    det_notes <- unlist(gt_tbl$`_source_notes`)
    expect_identical(det_notes[length(det_notes)], paste(
      "Pooled: 0 departments, 0 patients. Quartiles: for each share,",
      "0 departments, those with at least 5 infections in its",
      "denominator."))
    gt_tbl <- render_case("Reference-Report", "all", "reference_data", rd,
                          label = "tbl-abr-infection-rate")
    expect_identical(abr_statement(gt_tbl),
                     as.character(interpolate_translation(
                       cS$pooledPatientsQuartiles, departments = "15",
                       patients = "90", quartile_departments = "15",
                       inclusion_rule = interpolate_translation(
                         cS$inclusionDays,
                         units = cS$unitsPatientDays))))
    gt_tbl <- render_case("Reference-Report", "all", "reference_data", rd,
                          label = "tbl-risk-density-rates")
    # The table carries an explanatory source note before the contributors,
    # so the contributors is the last source note added.
    risk_notes <- unlist(gt_tbl$`_source_notes`)
    expect_identical(risk_notes[length(risk_notes)],
                     as.character(interpolate_translation(
      cS$pooledPatientsQuartilesMeasures, departments = "15", patients = "90",
      clauses = paste(c(
        interpolate_translation(
          cS$clauseShared, quartile_departments = "15",
          inclusion_rule = interpolate_translation(
            cS$inclusionDays, units = cS$unitsPatientDays)),
        interpolate_translation(
          cS$measureShared, measure = cS$measureAccessShare,
          quartile_departments = "0",
          inclusion_rule = interpolate_translation(
            cS$inclusionDays, units = cS$unitsDaysOfTherapy))),
        collapse = "; "))))
    rd_without <- rd
    rd_without$incidence_density_rate_table <- NULL
    expect_error(render_case("Reference-Report", "all", "reference_data",
                             rd_without,
                             label = "tbl-incidence-density-rates"),
                 class = "neoipcr_table_not_in_dataset")
  })())
})

# The second stored pool — neoipcr's complete calc import, its reference
# and one joined department alike computed from that one import — drives
# what the exposure builder's pool cannot: the antibiotic table, whose rows
# only the import's substance days fill, and the Partner Report's incidence
# table, which renders only where its department carries episodes of its
# own. Nothing enters either table's quartiles in this small pool, so the
# clauses all name their nought.
test_that("the calc-import pool carries the measures' clauses and the Partner's statement", {
  notes_of <- function(gt_tbl)
    paste(unlist(gt_tbl$`_source_notes`), collapse = "\n")
  local((function() {
    install_render_setup("Reference-Report", "all")
    cS <- sR$contributors
    gt_tbl <- render_case("Reference-Report", "all", "reference_data",
                          showing_quartiles(fixture_calc_reference_dataset()),
                          label = "tbl-antibiotic-utilization")
    # As with the risk-density table, the contributors stand after the
    # table's own explanatory note.
    ab_notes <- unlist(gt_tbl$`_source_notes`)
    expect_identical(ab_notes[length(ab_notes)],
                     as.character(interpolate_translation(
      cS$pooledPatientsQuartilesMeasures, departments = "2", patients = "3",
      clauses = paste(c(
        interpolate_translation(
          cS$clauseShared, quartile_departments = "0",
          inclusion_rule = interpolate_translation(
            cS$inclusionDays, units = cS$unitsPatientDays)),
        interpolate_translation(
          cS$measureShared, measure = cS$measureReceiving,
          quartile_departments = "0",
          inclusion_rule = interpolate_translation(
            cS$inclusionCount, units = cS$unitsPatientsGivenAntibiotic))),
        collapse = "; "))))
    # The table carries its group and substance note; the note on days with
    # any antibiotic belongs to the risk-density table alone, which prints
    # that row.
    expect_no_match(paste(ab_notes, collapse = " "),
                    "Days with any antibiotic", fixed = TRUE)
  })())
  # The Partner Report's statement is the joined reference's, read from the
  # benchmark: the entry the file carries under `ref`, the counts the
  # joined incidence table's own `_ref` column. The benchmark file already
  # carries that entry; the case restates the same reference's contributors
  # in memory, so the assertion ties them to the calc reference it was
  # joined from rather than to the file's stored bytes.
  local((function() {
    install_render_setup("Partner-Report", "all")
    cS <- sR$contributors
    bench <- fixture_calc_benchmark_dataset()
    bench$table_contributors <- list(
      ref = fixture_calc_reference_dataset()$table_contributors)
    gt_tbl <- render_case("Partner-Report", "all", "benchmark_data",
                          showing_quartiles(bench),
                          label = "tbl-incidence-density-rates")
    expect_identical(notes_of(gt_tbl), as.character(interpolate_translation(
      cS$pooledPatientsQuartiles, departments = "2", patients = "3",
      quartile_departments = "0",
      inclusion_rule = interpolate_translation(cS$inclusionDays,
                                               units = cS$unitsPatientDays))))
  })())
})

# The Partner Report's statement answers the reference its benchmark was
# joined from, carried inside the benchmark dataset, not a reference file
# passed beside it: where the two differ the pooled column and the
# statement both come from the benchmark, and a benchmark-only render
# states its reference's contributors like any other.
test_that("the Partner statement answers the reference the benchmark joined from", {
  notes_of <- function(gt_tbl)
    paste(unlist(gt_tbl$`_source_notes`), collapse = "\n")
  # The benchmark's contributors slot stands in the shape the engine
  # carries it: keyed by the joined reference's name, the reference side
  # the only entry. Its counts differ from the calc reference file's, so
  # the two origins cannot be confused.
  embedded_slot <- function() {
    contrib <- fixture_calc_reference_dataset()$table_contributors
    contrib$n_departments <- contrib$n_departments + 5L
    contrib$n_patients <- contrib$n_patients + 100L
    list(ref = contrib)
  }
  local((function() {
    install_render_setup("Partner-Report", "all")
    bench <- fixture_calc_benchmark_dataset()
    bench$table_contributors <- embedded_slot()
    assign("reference_data", fixture_calc_reference_dataset(),
           envir = globalenv())
    on.exit(if (exists("reference_data", envir = globalenv()))
      rm(list = "reference_data", envir = globalenv()))
    gt_tbl <- render_case("Partner-Report", "all", "benchmark_data", bench,
                          label = "tbl-incidence-density-rates")
    expect_match(notes_of(gt_tbl), "Pooled: 7 departments, 103 patients",
                 fixed = TRUE)
    expect_no_match(notes_of(gt_tbl), "Pooled: 2 departments, 3 patients",
                    fixed = TRUE)
  })())
  # The same benchmark rendered beside no reference file at all — the
  # render's own reference dataset stands NULL — states its reference's
  # contributors from the slot inside the file.
  local((function() {
    install_render_setup("Partner-Report", "all")
    bench <- fixture_calc_benchmark_dataset()
    bench$table_contributors <- embedded_slot()
    gt_tbl <- render_case("Partner-Report", "all", "benchmark_data", bench,
                          label = "tbl-incidence-density-rates")
    expect_match(notes_of(gt_tbl), "Pooled: 7 departments, 103 patients",
                 fixed = TRUE)
  })())
})

# The benchmark file itself carries the slot in the engine's shape: with no
# reference file and no slot standing in from the test, the rendered
# incidence table still states the contributors the file stores, the 2
# departments and 3 patients of the reference it was joined from. Remove the
# slot from the file and no note stands — which is why the file, not a test,
# holds it.
test_that("the benchmark file carries its reference's contributors", {
  notes_of <- function(gt_tbl)
    paste(unlist(gt_tbl$`_source_notes`), collapse = "\n")
  local((function() {
    install_render_setup("Partner-Report", "all")
    gt_tbl <- render_case("Partner-Report", "all", "benchmark_data",
                          fixture_calc_benchmark_dataset(),
                          label = "tbl-incidence-density-rates")
    expect_match(notes_of(gt_tbl), "Pooled: 2 departments, 3 patients",
                 fixed = TRUE)
  })())
})

# The Partner Report's two measure-pooling tables read their clauses from
# the counts the join carries of the embedded reference under `_ref`, the
# days of therapy and the patients receiving a substance alike; nothing
# enters this small pool's quartiles, so both measures name their nought.
test_that("the Partner measure tables read their clauses from the joined counts", {
  last_note <- function(gt_tbl) {
    notes <- unlist(gt_tbl$`_source_notes`)
    notes[length(notes)]
  }
  local((function() {
    install_render_setup("Partner-Report", "all")
    cS <- sR$contributors
    bench <- showing_quartiles(fixture_calc_benchmark_dataset())
    bench$table_contributors <- list(
      ref = fixture_calc_reference_dataset()$table_contributors)
    gt_tbl <- render_case("Partner-Report", "all", "benchmark_data", bench,
                          label = "tbl-antibiotic-utilization")
    expect_identical(last_note(gt_tbl), as.character(interpolate_translation(
      cS$pooledPatientsQuartilesMeasures, departments = "2", patients = "3",
      clauses = paste(c(
        interpolate_translation(
          cS$clauseShared, quartile_departments = "0",
          inclusion_rule = interpolate_translation(
            cS$inclusionDays, units = cS$unitsPatientDays)),
        interpolate_translation(
          cS$measureShared, measure = cS$measureReceiving,
          quartile_departments = "0",
          inclusion_rule = interpolate_translation(
            cS$inclusionCount, units = cS$unitsPatientsGivenAntibiotic))),
        collapse = "; "))))
    gt_tbl <- render_case("Partner-Report", "all", "benchmark_data", bench,
                          label = "tbl-risk-density-rates")
    expect_identical(last_note(gt_tbl), as.character(interpolate_translation(
      cS$pooledPatientsQuartilesMeasures, departments = "2", patients = "3",
      clauses = paste(c(
        interpolate_translation(
          cS$clauseShared, quartile_departments = "0",
          inclusion_rule = interpolate_translation(
            cS$inclusionDays, units = cS$unitsPatientDays)),
        interpolate_translation(
          cS$measureShared, measure = cS$measureAccessShare,
          quartile_departments = "0",
          inclusion_rule = interpolate_translation(
            cS$inclusionDays, units = cS$unitsDaysOfTherapy))),
        collapse = "; "))))
  })())
})

# In the table, the row of any ventilatory support is "Any" beneath its
# heading; a statement beneath the table has no headings.
test_that("the exposure rates' statement names any ventilatory support in full", {
  statement <- function(report, object, dataset) {
    install_render_setup(report, "all")
    notes <- unlist(render_case(report, "all", object, dataset,
                                label = "tbl-risk-density-rates")$
                      `_source_notes`)
    notes[length(notes)]
  }
  local((function() {
    rd <- showing_quartiles(fixture_calc_reference_dataset())
    rows <- seq_len(nrow(rd$usage_density_rate_table))
    rd$usage_density_rate_table$quartile_departments <- rows + 2L
    any_support <- which(rd$usage_density_rate_table$factor == "vs")
    expect_match(statement("Reference-Report", "reference_data", rd),
                 paste0(", Any ventilatory support ", any_support + 2L, ", "),
                 fixed = TRUE)
  })())
  local((function() {
    bench <- showing_quartiles(fixture_calc_benchmark_dataset())
    bench$table_contributors <- list(
      ref = fixture_calc_reference_dataset()$table_contributors)
    rows <- seq_len(nrow(bench$usage_density_rate_table))
    bench$usage_density_rate_table$quartile_departments_ref <- rows + 2L
    any_support <- which(bench$usage_density_rate_table$factor == "vs")
    expect_match(statement("Partner-Report", "benchmark_data", bench),
                 paste0(", Any ventilatory support ", any_support + 2L, ", "),
                 fixed = TRUE)
  })())
})

# The table of surgical site infections prints no quartiles, so its statement
# gives the pooled figure's contributors alone, under that column's heading. In
# the Partner Report, two columns have it, so the statement names the block of
# the reference's.
test_that("the table of surgical site infections states its contributors", {
  statement <- "15 departments, 60 patients."
  local((function() {
    install_render_setup("Reference-Report", "all")
    gt_tbl <- render_case("Reference-Report", "all", "reference_data",
                          withheld_base()$ref,
                          label = "tbl-ssi-rate-per-100-procedures")
    expect_identical(unlist(gt_tbl$`_source_notes`),
                     paste("Rate:", statement))
  })())
  local((function() {
    install_render_setup("Partner-Report", "all")
    gt_tbl <- render_case("Partner-Report", "all", "benchmark_data",
                          withheld_base()$benchmark,
                          label = "tbl-ssi-rate-per-100-procedures")
    expect_identical(unlist(gt_tbl$`_source_notes`),
                     paste("Reference data:", statement))
  })())
})

# The calc pool's antibiotic rows enter on the same number of departments
# under both measures — nought everywhere — so its note's two clauses
# carry equal counts there and cannot show which column worded which. The
# two tests below give each measure its own count on the column that
# stores it: the days of therapy on the table's quartile-department
# column, the patients receiving a substance on that column's share
# counterpart. The note must then name each clause's own number; a clause
# worded from the other measure's column names the wrong one, and a clause
# whose column is absent drops out of the note.
test_that("the antibiotic note names each measure's own department count", {
  last_note <- function(gt_tbl) {
    notes <- unlist(gt_tbl$`_source_notes`)
    notes[length(notes)]
  }
  local((function() {
    install_render_setup("Reference-Report", "all")
    cS <- sR$contributors
    rd <- showing_quartiles(fixture_calc_reference_dataset())
    rd$antibiotic_utilization_table$quartile_departments <- 3L
    rd$antibiotic_utilization_table$quartile_departments_share <- 5L
    gt_tbl <- render_case("Reference-Report", "all", "reference_data", rd,
                          label = "tbl-antibiotic-utilization")
    expect_identical(last_note(gt_tbl), as.character(interpolate_translation(
      cS$pooledPatientsQuartilesMeasures, departments = "2", patients = "3",
      clauses = paste(c(
        interpolate_translation(
          cS$clauseShared, quartile_departments = "3",
          inclusion_rule = interpolate_translation(
            cS$inclusionDays, units = cS$unitsPatientDays)),
        interpolate_translation(
          cS$measureShared, measure = cS$measureReceiving,
          quartile_departments = "5",
          inclusion_rule = interpolate_translation(
            cS$inclusionCount, units = cS$unitsPatientsGivenAntibiotic))),
        collapse = "; "))))
  })())
})

test_that("the Partner antibiotic note names each measure's own joined count", {
  last_note <- function(gt_tbl) {
    notes <- unlist(gt_tbl$`_source_notes`)
    notes[length(notes)]
  }
  local((function() {
    install_render_setup("Partner-Report", "all")
    cS <- sR$contributors
    bench <- showing_quartiles(fixture_calc_benchmark_dataset())
    bench$table_contributors <- list(
      ref = fixture_calc_reference_dataset()$table_contributors)
    bench$antibiotic_utilization_table$quartile_departments_ref <- 3L
    bench$antibiotic_utilization_table$quartile_departments_share_ref <- 5L
    gt_tbl <- render_case("Partner-Report", "all", "benchmark_data", bench,
                          label = "tbl-antibiotic-utilization")
    expect_identical(last_note(gt_tbl), as.character(interpolate_translation(
      cS$pooledPatientsQuartilesMeasures, departments = "2", patients = "3",
      clauses = paste(c(
        interpolate_translation(
          cS$clauseShared, quartile_departments = "3",
          inclusion_rule = interpolate_translation(
            cS$inclusionDays, units = cS$unitsPatientDays)),
        interpolate_translation(
          cS$measureShared, measure = cS$measureReceiving,
          quartile_departments = "5",
          inclusion_rule = interpolate_translation(
            cS$inclusionCount, units = cS$unitsPatientsGivenAntibiotic))),
        collapse = "; "))))
  })())
})

# The resistance table's rows are written in the order the dataset was
# built, while the table arranges them by its printed order. The per-row
# clause names each row's count under the label the table prints for it,
# so a stored order that differs from the printed one must not misname a
# single count.
test_that("the resistance table names the per-row counts under the printed labels", {
  notes_of <- function(gt_tbl)
    paste(unlist(gt_tbl$`_source_notes`), collapse = "\n")
  local((function() {
    install_render_setup("Reference-Report", "all")
    cS <- sR$contributors
    rd <- showing_quartiles(fixture_reference_dataset())
    # The dataset as the engine might have written it: rows in an order of
    # its own, not the printed one.
    stored <- rd$resistance_test_rate_table[c(6, 1, 3, 2, 4, 7, 5), ]
    rd$resistance_test_rate_table <- stored
    counts <- seq_len(nrow(stored)) + 2L
    rd$resistance_test_rate_table$quartile_departments <- counts
    gt_tbl <- render_case("Reference-Report", "all", "reference_data", rd,
                          label = "tbl-resistance-test-rate")
    # The labels as the table prints them, read off the rendered table, and
    # each stored count matched to the printed row it stands on, the counts
    # being distinct. The clause names them in the slot's stored order.
    labels_printed <- as.character(gt_tbl$`_data`$abr)
    counts_printed <- as.integer(as.character(
      gt_tbl$`_data`$quartile_departments))
    expected <- as.character(interpolate_translation(
      cS$pooledPatientsQuartilesPerRow, departments = "0", patients = "0",
      inclusion_rule = interpolate_translation(
        cS$inclusionCount, units = "applicable detections"),
      counts = paste0(
        name_in_text(labels_printed[match(counts, counts_printed)]), " ",
        counts, collapse = ", ")))
    expect_identical(notes_of(gt_tbl), expected)
    expect_match(expected, "3^rd^ gen. cephalosporin", fixed = TRUE)
    expect_identical(raw_markdown_notes(gt_tbl), character(0))
  })())
  # The same misnaming test for the Partner Report's four remaining
  # wirings. The wiring reads the counts from the benchmark's stored frame
  # and pairs them with the labels the built table prints, which stand in
  # that same frame order; reversing the stored rows and giving each a
  # distinct count makes the old label-keyed pairing misname the counts, so
  # the statement must name each count beside the row it is stored on.
  # The resistance-test and resistance-rate wirings read a joined frame the
  # fixture pool does not carry with an own side, so both stand in joined
  # from the calc reference's tables, suffixed as the join suffixes them;
  # the resistance-rate table asks for its own counts to be there at all, so
  # the synthesis gives them.
  local((function() {
    install_render_setup("Partner-Report", "all")
    cS <- sR$contributors
    bench <- showing_quartiles(fixture_calc_benchmark_dataset())
    bench$table_contributors <- list(
      ref = fixture_calc_reference_dataset()$table_contributors)
    ref <- showing_quartiles(fixture_calc_reference_dataset())
    # Of the calc import's 3 patients in 2 departments, 2 have an infection
    # with an infectious agent and 1 has one that a resistance category
    # applies to, so the tables' pooled halves differ.
    per_row_partner <- function(labels, counts, rule, units,
                                departments = "2", patients = "3",
                                form = cS$pooledPatientsQuartilesPerRow,
                                abr = NULL) {
      as.character(interpolate_translation(
        form, departments = departments, patients = patients,
        inclusion_rule = interpolate_translation(
          if (identical(rule, "days")) cS$inclusionDays else cS$inclusionCount,
          units = units),
        counts = if (is.null(abr)) {
          paste(paste0(labels, " ", counts), collapse = ", ")
        } else {
          counts_by_category(labels, counts, abr)
        }))
    }
    joined <- function(slot, key_cols) {
      slot <- slot[rev(seq_len(nrow(slot))), ]
      slot$quartile_departments <- NULL
      cols <- setdiff(names(slot), key_cols)
      own <- slot
      names(own)[names(own) %in% cols] <- paste0(cols, "_own")
      refs <- slot
      names(refs)[names(refs) %in% cols] <- paste0(cols, "_ref")
      frame <- cbind(own, refs[, setdiff(names(refs), key_cols)])
      frame$quartile_departments_ref <- seq_len(nrow(frame)) + 2L
      frame
    }
    counts_of <- function(slot) slot$quartile_departments_ref
    # The statement is the last source note these tables add; footnotes of
    # the table itself may stand before it.
    last_note <- function(gt_tbl) {
      notes <- unlist(gt_tbl$`_source_notes`)
      notes[length(notes)]
    }
    slot <- bench$incidence_density_rate_table
    slot <- slot[rev(seq_len(nrow(slot))), ]
    slot$quartile_departments_ref <- seq_len(nrow(slot)) + 2L
    bench$incidence_density_rate_table <- slot
    gt_tbl <- render_case("Partner-Report", "all", "benchmark_data", bench,
                          label = "tbl-incidence-density-rates")
    expect_identical(
      notes_of(gt_tbl),
      per_row_partner(as.character(gt_tbl$`_data`$inf), counts_of(slot),
                      "days", cS$unitsPatientDays))
    slot <- bench$infectious_agent_detection_rate_per_agent_table
    slot <- slot[rev(seq_len(nrow(slot))), ]
    slot$quartile_departments_ref <- seq_len(nrow(slot)) + 2L
    bench$infectious_agent_detection_rate_per_agent_table <- slot
    gt_tbl <- render_case("Partner-Report", "all", "benchmark_data", bench,
                          label = "tbl-agent-per-infection-rate")
    # The Total counts by other infections than the rows below it.
    labels <- as.character(gt_tbl$`_data`$group)
    total <- labels == "Total"
    expect_identical(
      last_note(gt_tbl),
      sub("\\.$", paste0(
        "; for Total, ", counts_of(slot)[total], " departments, those with at ",
        "least 5 confirmed infections."),
        per_row_partner(labels[!total], counts_of(slot)[!total], "count",
                        "infections with an identified infectious agent",
                        patients = "2")))
    bench$resistance_test_rate_table <- joined(
      ref$resistance_test_rate_table, c("abr", "cond"))
    gt_tbl <- render_case("Partner-Report", "all", "benchmark_data", bench,
                          label = "tbl-resistance-test-rate")
    # The printed labels stand in the categories' arranged order, keyed by
    # the category and condition; the stored row's label answers through its
    # own key, so the key order is read off the printed table and indexed
    # per stored row.
    rtr_keys <- c("3gcr_routine", "car_routine", "car_if_3gcr", "cor_routine",
                  "cor_if_3gcr&car", "mrsa_routine", "vre_routine")
    printed_labels <- as.character(gt_tbl$`_data`$abr)
    stored <- bench$resistance_test_rate_table
    expect_identical(
      notes_of(gt_tbl),
      per_row_partner(
        name_in_text(printed_labels[
          match(paste0(stored$abr, "_", stored$cond), rtr_keys)]),
        counts_of(stored), "count", cS$unitsApplicableDetections,
        departments = "1", patients = "1",
        form =
          cS$pooledPatientsQuartilesPerRow_departments_one_patients_one))
    expect_identical(raw_markdown_notes(gt_tbl), character(0))
    bench$infectious_agent_resistance_rate_table <- joined(
      ref$infectious_agent_resistance_rate_table,
      c("node_id", "parent_id", "rank", "group", "abr", "level"))
    bench$infectious_agent_resistance_rate_table$n_own <-
      seq_len(nrow(bench$infectious_agent_resistance_rate_table)) %% 5L + 1L
    # The chunk prefers the ontology slot and only falls back to the
    # groups-shaped one; the synthesis is groups-shaped, so the ontology
    # slot stands aside.
    bench$infectious_agent_resistance_rate_ontology_table <- NULL
    gt_tbl <- render_case("Partner-Report", "all", "benchmark_data", bench,
                          label = "tbl-organism-resistance-rate")
    expect_identical(
      last_note(gt_tbl),
      per_row_partner(as.character(gt_tbl$`_data`$group),
                      counts_of(bench$infectious_agent_resistance_rate_table),
                      "count", cS$unitsTestedInfectionsWithAgent,
                      patients = "2",
                      abr = bench$infectious_agent_resistance_rate_table$abr))
  })())
})

# The Partner Report's device-associated and secondary-BSI tables state the
# contributors their benchmark's joined reference carries, read from
# `benchmark_data` like the other wirings. Both print a per-row clause: the
# statement names each row's count under the label the table shows for that
# row — the device and per-infection-type names the chunk recodes from the
# stored keys — so a count read for the wrong row, or a reference file read
# beside the benchmark, reads wrong here. The strings the assertions give are
# the English the report renders; the localized templates they come from are
# pinned by the string-resource suite.
test_that("the Partner device and secondary-BSI tables state their benchmark's contributors", {
  last_note <- function(gt_tbl) {
    notes <- unlist(gt_tbl$`_source_notes`)
    notes[length(notes)]
  }
  # The device table the calc import carries, with each row's own count of
  # departments past the device-days rule: the statement names every count
  # under the device label the table shows for its row, so a count read for
  # the wrong device, or a second reference file, reads wrong here.
  local((function() {
    install_render_setup("Partner-Report", "all")
    bench <- showing_quartiles(fixture_calc_benchmark_dataset())
    dev <- as.data.frame(bench$dev_ass_incidence_density_rate_table)
    dev$quartile_departments_ref <- seq_len(nrow(dev)) + 2L
    bench$dev_ass_incidence_density_rate_table <- dev
    gt_tbl <- render_case("Partner-Report", "all", "benchmark_data", bench,
                          label = "tbl-device-associated-incidence-density-rates")
    expect_identical(
      last_note(gt_tbl),
      paste("Pooled: 2 departments, 3 patients. Quartiles: for each row,",
            "the departments with at least 50 days of its device:",
            "CVC-associated sepsis/BSI 3, PVC-associated sepsis/BSI 4,",
            "Any ventilatory support-associated pneumonia 5,",
            "INV-associated pneumonia 6, NIV-associated pneumonia 7."))
  })())
  # The secondary-BSI case supplies the department's own rows and a distinct
  # count of followed-up infections for each; the statement names every count
  # under the type label the table prints for it.
  local((function() {
    install_render_setup("Partner-Report", "all")
    bench <- fixture_calc_benchmark_dataset()
    sec <- as.data.frame(fixture_secbsi_own())
    sec$quartile_departments_ref <- c(3L, 5L, 7L)
    bench$secondary_bsi_rate_table <- sec
    gt_tbl <- render_case("Partner-Report", "all", "benchmark_data",
                          showing_quartiles(bench),
                          label = "tbl-secondary-bsi-rates")
    expect_identical(
      last_note(gt_tbl),
      paste("Pooled: 0 departments, 0 patients. Quartiles: for each row,",
            "the departments with at least 5 followed-up infections of the",
            "type: Necrotizing enterocolitis 3, Pneumonia 5,",
            "Surgical site infection 7."))
  })())
})

# The engine computes the infectious-agent tables' department counts row by
# row over each row's own set, so a stored table can carry counts that
# differ from row to row. Where they differ, the statement gives the rule
# and each row's count, naming the rows as the table prints them, as for the
# resistance table. Both reports read the counts from the very table whose
# rows they print — the reference dataset, the benchmark of the Partner
# Report — so the stored order of that table answers the clause directly.
# A row whose count the wiring could not name enters no clause, and where
# the printed rows agree the statement gives the rule and the one count
# they share.
test_that("the statement leaves out what sets a name back in the stub", {
  local((function() {
    install_render_setup("Reference-Report", "none")
    expect_identical(
      contributors_row_counts(
        sR, c("Bacteria", ia_indent_labels("Escherichia coli", 7L),
              "\\- in case of 3GCR", "Non-fermenting"), 3:6),
      "Bacteria 3, Escherichia coli 4, in case of 3GCR 5, Non-fermenting 6")
  })())
})

# A row that the department alone has takes no count from the reference.
test_that("a row without a count leaves the others under their own category", {
  local((function() {
    install_render_setup("Partner-Report", "none")
    expect_identical(
      contributors_row_counts(
        sR, labels = c("Total", "Gram-negative", "Total", "Gram-positive"),
        counts = c(NA, 20L, 18L, 15L),
        groups = c("CARBR", "CARBR", "MRSA", "MRSA")),
      "CARBR: Gram-negative 20; MRSA: Total 18, Gram-positive 15")
    # Nor does a category stand without any row.
    expect_identical(
      contributors_row_counts(
        sR, labels = c("Total", "Total"), counts = c(NA, 18L),
        groups = c("CARBR", "MRSA")),
      "MRSA: Total 18")
  })())
})

test_that("the infectious-agent tables name each row's count when the stored counts differ", {
  last_note <- function(gt_tbl) {
    expect_identical(raw_markdown_notes(gt_tbl), character(0))
    notes <- unlist(gt_tbl$`_source_notes`)
    notes[length(notes)]
  }
  # Of the calc import's 3 patients in 2 departments, 2 have an infection
  # with an infectious agent, whom the tables over infections count, while
  # the one over patient-days counts all 3.
  per_row <- function(labels, counts, rule, units, share = FALSE,
                      patients = "2", abr = NULL) {
    cS <- sR$contributors
    inclusion <- interpolate_translation(
      if (identical(rule, "days")) cS$inclusionDays else cS$inclusionCount,
      units = units)
    body <- if (is.null(abr)) {
      paste0(labels, " ", counts, collapse = ", ")
    } else {
      counts_by_category(labels, counts, abr)
    }
    if (share) {
      # The share table's sentence opens "for each share", as the template
      # has it; the expectation pins the English for that family.
      return(as.character(interpolate_translation(
        paste0("Pooled: 2 departments, {patients} patients. Quartiles: for ",
               "each share, the departments with {inclusion_rule}: {counts}."),
        patients = patients, inclusion_rule = inclusion, counts = body)))
    }
    as.character(interpolate_translation(
      cS$pooledPatientsQuartilesPerRow, departments = "2", patients = patients,
      inclusion_rule = inclusion,
      counts = body))
  }
  local((function() {
    install_render_setup("Reference-Report", "all")
    cS <- sR$contributors
    rd <- showing_quartiles(fixture_calc_reference_dataset())
    vary <- function(dataset, slot) {
      dataset[[slot]]$quartile_departments <-
        seq_len(nrow(dataset[[slot]])) + 2L
      dataset
    }
    printed <- function(label, dataset, column) {
      gt0 <- render_case("Reference-Report", "all", "reference_data", dataset,
                         label = label)
      as.character(gt0$`_data`[[column]])
    }
    counts_of <- function(slot) seq_len(nrow(rd[[slot]])) + 2L
    gt_tbl <- render_case("Reference-Report", "all", "reference_data",
                          vary(rd, "abr_infection_rate_table"),
                          label = "tbl-abr-infection-rate")
    expect_identical(abr_statement(gt_tbl), per_row(
      printed("tbl-abr-infection-rate", rd, "group"),
      counts_of("abr_infection_rate_table"), "days", cS$unitsPatientDays,
      patients = "3", abr = rd$abr_infection_rate_table$abr))
    gt_tbl <- render_case("Reference-Report", "all", "reference_data",
                          vary(rd, "infectious_agent_resistance_rate_table"),
                          label = "tbl-organism-resistance-rate")
    expect_identical(last_note(gt_tbl), per_row(
      printed("tbl-organism-resistance-rate", rd, "group"),
      counts_of("infectious_agent_resistance_rate_table"), "count",
      "tested infections with the infectious agent",
      abr = rd$infectious_agent_resistance_rate_table$abr))
    gt_tbl <- render_case("Reference-Report", "all", "reference_data",
                          vary(rd, "infectious_agent_detection_rate_per_agent_table"),
                          label = "tbl-agent-per-infection-rate")
    labels <- printed("tbl-agent-per-infection-rate", rd, "group")
    entered <- counts_of("infectious_agent_detection_rate_per_agent_table")
    total <- labels == "Total"
    expect_identical(last_note(gt_tbl), sub("\\.$", paste0(
      "; for Total, ", entered[total], " departments, those with at least 5 ",
      "confirmed infections."),
      per_row(labels[!total], entered[!total], "count",
              "infections with an identified infectious agent")))
    # Where the same number of departments enters every row, one sentence
    # speaks for all.
    alike <- rd
    alike$infectious_agent_detection_rate_per_agent_table$quartile_departments <-
      9L
    gt_tbl <- render_case("Reference-Report", "all", "reference_data", alike,
                          label = "tbl-agent-per-infection-rate")
    expect_identical(last_note(gt_tbl), paste(
      "Pooled: 2 departments, 2 patients. Quartiles: 9 departments, those with",
      "at least 5 infections with an identified infectious agent."))
    gt_tbl <- render_case("Reference-Report", "all", "reference_data",
                          vary(rd, "infectious_agent_detection_rate_per_inf_type_table"),
                          label = "tbl-infectious-agent-detection-rate")
    expect_identical(last_note(gt_tbl), per_row(
      printed("tbl-infectious-agent-detection-rate", rd, "inf"),
      counts_of("infectious_agent_detection_rate_per_inf_type_table"),
      "count", cS$unitsDenominatorInfections, share = TRUE))
    # A stored order of the engine's own: the clause must still name every
    # count for the row the count stands on, with the rows reversed here and
    # the counts assigned in that reversed order.
    reversed <- vary(rd, "infectious_agent_resistance_rate_table")
    rows <- nrow(reversed$infectious_agent_resistance_rate_table)
    reversed$infectious_agent_resistance_rate_table <-
      reversed$infectious_agent_resistance_rate_table[rev(seq_len(rows)), ]
    reversed$infectious_agent_resistance_rate_table$quartile_departments <-
      seq_len(rows) + 2L
    gt_tbl <- render_case("Reference-Report", "all", "reference_data",
                          reversed, label = "tbl-organism-resistance-rate")
    expect_identical(last_note(gt_tbl), per_row(
      printed("tbl-organism-resistance-rate", reversed, "group"),
      seq_len(rows) + 2L, "count",
      "tested infections with the infectious agent",
      abr = reversed$infectious_agent_resistance_rate_table$abr))
  })())
  # The Partner Report's statement reads its own benchmark table — the
  # entry under `ref`, rows and counts alike — so a stored order of the
  # benchmark's own must not misname a single count, and the category
  # totals print as rows like any other: their counts enter the clause
  # under the labels the table shows for them.
  local((function() {
    install_render_setup("Partner-Report", "all")
    cS <- sR$contributors
    bench <- fixture_calc_benchmark_dataset()
    bench$table_contributors <- list(
      ref = fixture_calc_reference_dataset()$table_contributors)
    # The partner pool of the calc import carries no resistance table of
    # its own; the reference's rows stand in on both sides, suffixed as a
    # joined benchmark table keeps them and with the counts the table's own
    # guard asks for. The statement reads its joined counts under the `_ref`
    # name the join gives them.
    bench_slot <- showing_quartiles(
      fixture_calc_reference_dataset())$abr_infection_rate_table
    bench_slot$quartile_departments <- NULL
    own_keys <- c("node_id", "parent_id", "rank", "group", "abr", "level")
    suffixed <- setdiff(names(bench_slot), own_keys)
    bench_slot[paste0(suffixed, "_ref")] <- bench_slot[suffixed]
    names(bench_slot)[names(bench_slot) %in% suffixed] <-
      paste0(suffixed, "_own")
    bench_slot$n_own <- seq_len(nrow(bench_slot)) %% 5L + 1L
    rows <- nrow(bench_slot)
    # A stored order reversed against the printed one, with each row's
    # count assigned in that order: the clause must name every count for
    # the row it stands on.
    bench_slot <- bench_slot[rev(seq_len(rows)), ]
    bench_slot$quartile_departments_ref <- seq_len(rows) + 2L
    bench$abr_infection_rate_table <- bench_slot
    gt_tbl <- render_case("Partner-Report", "all", "benchmark_data", bench,
                          label = "tbl-abr-infection-rate")
    labels <- as.character(gt_tbl$`_data`$group)
    expect_identical(abr_statement(gt_tbl), per_row(
      labels, seq_len(rows) + 2L, "days", cS$unitsPatientDays,
      patients = "3", abr = bench_slot$abr))
    # Where every printed row enters alike, the statement gives the rule
    # and the one count, the totals' counts included.
    bench$abr_infection_rate_table$quartile_departments_ref <- 5L
    gt_tbl <- render_case("Partner-Report", "all", "benchmark_data", bench,
                          label = "tbl-abr-infection-rate")
    expect_identical(abr_statement(gt_tbl), as.character(
      interpolate_translation(
        cS$pooledPatientsQuartiles, departments = "2", patients = "3",
        quartile_departments = "5",
        inclusion_rule = interpolate_translation(
          cS$inclusionDays, units = cS$unitsPatientDays))))
  })())
})

# The Total counts all confirmed infections and every other row those with an
# identified infectious agent, so the departments that enter their quartiles
# can differ where the rows agree among themselves.
test_that("the table of the infectious agents names the departments of its Total apart where they differ", {
  base <- withheld_base()
  slot <- "infectious_agent_detection_rate_per_agent_table"
  printed <- function(report, rows, total) {
    partner <- report == "Partner-Report"
    dataset <- showing_quartiles(if (partner) base$benchmark else base$ref)
    if (partner) {
      dataset$table_contributors <- list(ref = base$ref$table_contributors)
    }
    column <- if (partner) "quartile_departments_ref" else "quartile_departments"
    dataset[[slot]][[column]] <- ifelse(ia_total_rows(dataset[[slot]]),
                                        total, rows)
    install_render_setup(report, "all")
    notes <- unlist(render_case(
      report, "all", if (partner) "benchmark_data" else "reference_data",
      dataset, label = "tbl-agent-per-infection-rate")$`_source_notes`)
    sub("^Pooled: 15 departments, 15 patients\\. ", "", notes[length(notes)])
  }
  for (report in c("Reference-Report", "Partner-Report")) {
    expect_identical(printed(report, 27L, 28L), paste(
      "Quartiles: 27 departments, those with at least 5 infections with an",
      "identified infectious agent; for Total, 28 departments, those with at",
      "least 5 confirmed infections."), info = report)
    expect_identical(printed(report, 27L, 27L), paste(
      "Quartiles: 27 departments, those with at least 5 infections with an",
      "identified infectious agent."), info = report)
  }
})

# The sentence explains the statement's numbers, so it stands with them alone.
test_that("the table of resistant infections says which departments a row leaves out, with its statement alone", {
  notes <- function(report, object, dataset) {
    install_render_setup(report, "all")
    unlist(render_case(report, "all", object, dataset,
                       label = "tbl-abr-infection-rate")$`_source_notes`)
  }
  base <- withheld_base()
  without_contributors <- function(dataset) {
    dataset$table_contributors <- NULL
    dataset
  }
  local({
    printed <- notes("Reference-Report", "reference_data", base$ref)
    at <- match(untested_sentence, printed)
    expect_match(printed[at - 1L], "^Pooled: 15 departments, 75 patients\\.")
    expect_false(untested_sentence %in% notes(
      "Reference-Report", "reference_data", without_contributors(base$ref)))
  })
  local({
    printed <- notes("Partner-Report", "benchmark_data", base$benchmark)
    at <- match(untested_sentence, printed)
    expect_match(printed[at - 1L], "^Pooled: 15 departments, 75 patients\\.")
    # A reference that withholds the table whole has nothing to state of it,
    # nor has a report that compares with none.
    withheld <- neoipcr::get_benchmark_data(
      own = base$own, ref = withheld_marked_reference(
        base, list(list(table = "ssi_rate_table",
                        keys = c(row_kind = "overall", level = NA,
                                 parent_group = NA)))))
    for (dataset in list(without_contributors(base$benchmark), withheld,
                         neoipcr::get_benchmark_data(own = base$own))) {
      expect_false(untested_sentence %in% notes(
        "Partner-Report", "benchmark_data", dataset))
    }
  })
})

# The clause answers the rows the table prints: a count the wiring could not
# name enters no clause, and where the named rows all enter alike the
# statement gives the rule and the one count they share, even where a row
# the table does not print differs.
test_that("the inclusion clause answers the rows the table prints", {
  local((function() {
    install_render_setup("Reference-Report", "none")
    cS <- sR$contributors
    contrib <- data.frame(table = "some_table", abr = NA_character_,
                          row = NA_character_, n_departments = 6L,
                          n_patients = 210L, stringsAsFactors = FALSE)
    labels <- c("Alpha", "Beta", NA)
    agreed <- list(some_table = data.frame(
      q1 = 1, quartile_departments = c(9L, 9L, 4L)))
    expect_identical(
      contributors_inclusion(agreed, "some_table", "days", "patient-days",
                             labels),
      list(rule = "days", units = "patient-days", departments = 9L,
           scope = "plain"))
    differing <- list(some_table = data.frame(
      q1 = 1, quartile_departments = c(9L, 8L, 4L)))
    inc <- contributors_inclusion(differing, "some_table", "days",
                                  "patient-days", labels)
    expect_identical(
      as.character(contributors_statement(contrib, "some_table", FALSE, sR,
                                          inclusion = inc)),
      as.character(interpolate_translation(
        cS$pooledPatientsQuartilesPerRow, departments = "6", patients = "210",
        inclusion_rule = interpolate_translation(cS$inclusionDays,
                                                 units = "patient-days"),
        counts = "Alpha 9, Beta 8")))
    # A measure's clause takes the same account of its named rows.
    expect_identical(
      contributors_measure_clauses(list(list(
        measure = "the mean days", rule = "days", units = "device-days",
        labels = labels, counts = c(7L, 7L, 3L))), sR),
      as.character(interpolate_translation(
        cS$measureShared, measure = "the mean days",
        quartile_departments = "7",
        inclusion_rule = interpolate_translation(cS$inclusionDays,
                                                 units = "device-days"))))
  })())
})
