# Where the reference dataset withholds a figure the Partner Report would
# compare with, the comparison says so: the opening names what is left out
# and why, and the withheld figures stay out. The distinction is the index's:
# the engine blanks a withheld cell to `NA` as it records the coordinate
# (R/calc-api.R:1514-1527 of commit dce4e0b of the neoipcr repository), so an
# `NA` whose coordinate stands in the index says "the reference withholds
# this", where one whose coordinate is absent says "its counts are incomplete
# or inconsistent" — the existing note. The cases follow the comparison's own
# tests in `test-opening-count-rule.R`; the loader marks its base datasets
# through the engine (`withheld_dataset_with_marks()` of
# `helper-withheld-fixtures.R`).

if (!requireNamespace("neoipcr", quietly = TRUE)) {
  stop("neoipcr is required to mark the withheld fixtures; the CI reports-test step installs the commit named in reports/tests/fixtures/neoipcr-commit")
}

test_that("a withheld reference severe count replaces the comparison with the withholding note", {
  local((function() {
    leaked <- c("benchmark_data", "dR", "own_counts", "params", "ref_counts",
                "reference_comparison_printable", "sR",
                "show_section_nosocomial", "show_nosocomial_opening",
                "nosocomial_reference_comparison")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    params <<- list(includeIntroductionTexts = TRUE,
                    includeIncidenceDensityTable = TRUE)
    own_counts <<- list(n_severe_infections = 2L)
    setup_definition("Partner-Report", "show_section_nosocomial")
    setup_definition("Partner-Report", "show_nosocomial_opening")
    ref_counts <<- list(n_severe_infections = NA_integer_, n_patients = 10L,
                        n_patients_with_severe_infection = 3L)
    dR <<- list(ref = list(numberOfSevereInfections = format_integer(NA_integer_),
                           numberOfPatients = "10",
                           numberOfPatientsWithSevereInfection = "3"))
    setup_definition("Partner-Report", "reference_comparison_printable")
    expect_false(reference_comparison_printable)
    base <- withheld_base()
    index <- withheld_dataset_with_marks(
      list(incidence_density_rate_table = withheld_reference_slot(
        base, "incidence_density_rate_table")),
      list(list(table = "incidence_density_rate_table",
                part = "n", keys = c(inf = "si"))))$withheld
    benchmark_data <<- list(withheld = list(ref = index))
    comparison <- setup_definition("Partner-Report",
                                   "nosocomial_reference_comparison")
    expect_identical(comparison,
                     paste0(" ", sR$nosocomial_reference_infections_withheld, "."))
    # The note names the reference dataset as the one withholding, the
    # reason the sentence was left out of.
    expect_match(comparison, "withholds", fixed = TRUE)
    expect_match(comparison, "reference", fixed = TRUE)
    # A whole-row mark over the severe row answers the same coordinate: the
    # engine may record either, and both blank the count the sentence reads.
    row_mark <- withheld_dataset_with_marks(
      list(incidence_density_rate_table = withheld_reference_slot(
        base, "incidence_density_rate_table")),
      list(list(table = "incidence_density_rate_table",
                keys = c(inf = "si"))))$withheld
    benchmark_data <<- list(withheld = list(ref = row_mark))
    expect_identical(
      setup_definition("Partner-Report", "nosocomial_reference_comparison"),
      paste0(" ", sR$nosocomial_reference_infections_withheld, "."))
    # A mark on another infection type's row does not speak for this one:
    # the blanked count then keeps the incomplete-counts note.
    other <- withheld_dataset_with_marks(
      list(incidence_density_rate_table = withheld_reference_slot(
        base, "incidence_density_rate_table")),
      list(list(table = "incidence_density_rate_table",
                part = "n", keys = c(inf = "hap"))))$withheld
    benchmark_data <<- list(withheld = list(ref = other))
    expect_identical(
      setup_definition("Partner-Report", "nosocomial_reference_comparison"),
      paste0(" ", sR$severe_infection_counts_omitted_sentence, "."))
    # No index at all: the same blanked count keeps the existing note, so
    # datasets stored before the withheld surface render unchanged.
    benchmark_data <<- list()
    expect_identical(
      setup_definition("Partner-Report", "nosocomial_reference_comparison"),
      paste0(" ", sR$severe_infection_counts_omitted_sentence, "."))
  })())
})

test_that("withheld reference patient figures end the sentence with a note", {
  local((function() {
    leaked <- c("benchmark_data", "dR", "own_counts", "params", "ref_counts",
                "reference_comparison_printable", "sR",
                "show_section_nosocomial", "show_nosocomial_opening",
                "nosocomial_reference_comparison")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    params <<- list(includeIntroductionTexts = TRUE,
                    includeIncidenceDensityTable = TRUE)
    own_counts <<- list(n_severe_infections = 2L)
    setup_definition("Partner-Report", "show_section_nosocomial")
    setup_definition("Partner-Report", "show_nosocomial_opening")
    ref_counts <<- list(n_severe_infections = 5L, n_patients = 10L,
                        n_patients_with_severe_infection = NA_integer_)
    dR <<- list(ref = list(numberOfSevereInfections = "5",
                           numberOfPatients = "10",
                           numberOfPatientsWithSevereInfection = format_integer(NA_integer_)))
    setup_definition("Partner-Report", "reference_comparison_printable")
    expect_true(reference_comparison_printable)
    # The severe figure stands; the patients figure the clause would print
    # is withheld: the sentence ends at the infections and says the
    # reference dataset withholds the patient figures.
    base <- withheld_base()
    index <- withheld_dataset_with_marks(
      list(n_patients_with_severe_infection = withheld_reference_slot(
        base, "n_patients_with_severe_infection")),
      list(list(table = "n_patients_with_severe_infection",
                part = "n")))$withheld
    benchmark_data <<- list(withheld = list(ref = index))
    comparison <- setup_definition("Partner-Report",
                                   "nosocomial_reference_comparison")
    expect_match(comparison, "withholds", fixed = TRUE)
    expect_match(
      comparison,
      interpolate_translation(sR$nosocomial_reference_infections,
                              infection_count = "5"),
      fixed = TRUE)
    expect_identical(
      comparison,
      paste0(" ",
             interpolate_translation(sR$nosocomial_reference_infections,
                                     infection_count = "5"),
             sR$nosocomial_patients_withheld_clause, "."))
    # The patients count withheld by its own coordinate reaches the same
    # verdict.
    denominator <- withheld_dataset_with_marks(
      list(n_patients = withheld_reference_slot(base, "n_patients")),
      list(list(table = "n_patients", part = "total")))$withheld
    benchmark_data <<- list(withheld = list(ref = denominator))
    expect_match(setup_definition("Partner-Report",
                                  "nosocomial_reference_comparison"),
                 "withholds", fixed = TRUE)
    # A blanked patients count whose coordinate is absent ends the sentence
    # silently, as before: incomplete, not withheld.
    benchmark_data <<- list()
    expect_identical(
      setup_definition("Partner-Report", "nosocomial_reference_comparison"),
      paste0(" ", interpolate_translation(sR$nosocomial_reference_infections,
                                          infection_count = "5"), "."))
    # Sound counts with an untouched index still print the full sentence.
    ref_counts <<- list(n_severe_infections = 5L, n_patients = 10L,
                        n_patients_with_severe_infection = 3L)
    dR <<- list(ref = list(numberOfSevereInfections = "5",
                           numberOfPatients = "10",
                           numberOfPatientsWithSevereInfection = "3"))
    expect_identical(
      setup_definition("Partner-Report", "nosocomial_reference_comparison"),
      paste0(" ",
             interpolate_translation(sR$nosocomial_reference_infections,
                                     infection_count = "5"),
             interpolate_translation(sR$nosocomial_patients_clause,
                                     infected_count = "3",
                                     patient_count = "10"),
             "."))
  })())
})
