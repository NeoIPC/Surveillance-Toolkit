# One rule for every count the openings print: a count the dataset does not
# carry is absent and leaves its clause out; a count it does carry must be
# one non-missing number wherever its clause prints, and the render stops
# where a figure the opening names would have no value. The tests evaluate
# the setups' own assignments, so a malformed count stops only in a render
# that prints the opening, and an absent slot still leaves its clause out.

test_that("the per-type fields stop on a present count that is not one number", {
  local((function() {
    leaked <- c("sR")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    # The tested count of NA would divide the share by it.
    expect_error(
      format_agent_type_fields(list(bsi = 40L), list(bsi = NA_real_),
                               list(bsi = 100L), sR),
      "no single count")
    # The agent count of NA would print as a figure of NA.
    expect_error(
      format_agent_type_fields(list(bsi = NA_real_), list(bsi = 95L),
                               list(bsi = 100L), sR),
      "no single count")
    # The total of NA stops too: the type stands in the table with a broken
    # count, and only a type the table does not carry is absent from it.
    expect_error(
      format_agent_type_fields(list(bsi = 40L), list(bsi = 95L),
                               list(bsi = NA_real_), sR),
      "no single count")
    # Two counts for one type are not one count either.
    expect_error(
      format_agent_type_fields(list(bsi = c(40L, 2L)), list(bsi = 95L),
                               list(bsi = 100L), sR),
      "no single count")
    # A count the table lacks leaves the type out, its clause with it, and
    # a type without any infection keeps its clause out whatever the other
    # counts hold: neither count reaches a printed figure.
    expect_null(format_agent_type_fields(list(bsi = NULL), list(bsi = 95L),
                                         list(bsi = 100L), sR)$bsi)
    expect_null(format_agent_type_fields(list(bsi = 0L), list(bsi = NA_real_),
                                         list(bsi = 0L), sR)$bsi)
    # Sound counts still format: 40 of 95 tested infections, 95 of 100.
    # English closes the percent sign up: the spacing is the language's,
    # held in the percent resource rather than assembled at the number.
    fields <- format_agent_type_fields(list(bsi = 40L), list(bsi = 95L),
                                       list(bsi = 100L), sR)
    expect_match(fields$bsi$share, "42.1%", fixed = TRUE)
    expect_match(fields$bsi$tested_share, "95.0%", fixed = TRUE)
  })())
})

test_that("the Reference patients clause follows the opening-count rule", {
  local((function() {
    leaked <- c("dR", "params", "ref_counts", "sR", "show_section_nosocomial",
                "show_nosocomial_opening", "nosocomial_patients_clause")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    params <<- list(includeIntroductionTexts = TRUE,
                    includeIncidenceDensityTable = TRUE)
    # Sound counts fill the clause: three of ten patients.
    ref_counts <<- list(n_patients = 10L, n_severe_infections = 5L,
                        n_patients_with_severe_infection = 3L)
    dR <<- list(numberOfPatients = "10",
                numberOfPatientsWithSevereInfection = "3")
    setup_definition("Reference-Report", "show_section_nosocomial")
    setup_definition("Reference-Report", "show_nosocomial_opening")
    expect_true(show_nosocomial_opening)
    expect_identical(setup_definition("Reference-Report",
                                      "nosocomial_patients_clause"),
                     interpolate_translation(sR$nosocomial_patients_clause,
                                             infected_count = "3",
                                             patient_count = "10"))
    ref_counts <<- list(n_patients = 10L, n_severe_infections = 5L,
                        n_patients_with_severe_infection = NA_integer_)
    dR <<- list(numberOfPatients = "10",
                numberOfPatientsWithSevereInfection = "NA")
    expect_error(setup_definition("Reference-Report",
                                 "nosocomial_patients_clause"),
                 "no single count")
    # A two-element count is not one number either.
    ref_counts <<- list(n_patients = 10L, n_severe_infections = 5L,
                        n_patients_with_severe_infection = c(3L, 2L))
    dR <<- list(numberOfPatients = "10",
                numberOfPatientsWithSevereInfection = "3 2")
    expect_error(setup_definition("Reference-Report",
                                 "nosocomial_patients_clause"),
                 "no single count")
    # The patient count follows the same rule as the patients it names.
    ref_counts <<- list(n_patients = NA_integer_, n_severe_infections = 5L,
                        n_patients_with_severe_infection = 3L)
    dR <<- list(numberOfPatients = "NA",
                numberOfPatientsWithSevereInfection = "3")
    expect_error(setup_definition("Reference-Report",
                                 "nosocomial_patients_clause"),
                 "no single count")
    # The slot the dataset lacks leaves the clause out where the opening
    # prints.
    ref_counts <<- list(n_patients = 10L, n_severe_infections = 5L,
                        n_patients_with_severe_infection = NULL)
    expect_identical(setup_definition("Reference-Report",
                                      "nosocomial_patients_clause"), "")
    # An absent patient denominator leaves the clause out too: the count of
    # patients with a severe infection has no patients to stand among.
    ref_counts <<- list(n_patients = NULL, n_severe_infections = 5L,
                        n_patients_with_severe_infection = 3L)
    expect_identical(setup_definition("Reference-Report",
                                      "nosocomial_patients_clause"), "")
    # A slot carrying no value at all is absent in the same way: it holds
    # nothing the clause could print, and the opening leaves it out.
    ref_counts <<- list(n_patients = 10L, n_severe_infections = 5L,
                        n_patients_with_severe_infection = integer(0))
    expect_identical(setup_definition("Reference-Report",
                                      "nosocomial_patients_clause"), "")
    # A render that keeps the opening out stops on none of these counts.
    params <<- modifyList(params, list(includeIntroductionTexts = FALSE))
    ref_counts <<- list(n_patients = NA_integer_, n_severe_infections = 5L,
                        n_patients_with_severe_infection = NA_integer_)
    setup_definition("Reference-Report", "show_nosocomial_opening")
    expect_false(show_nosocomial_opening)
    expect_identical(setup_definition("Reference-Report",
                                      "nosocomial_patients_clause"), "")
  })())
})

test_that("the Partner patients clause follows the opening-count rule", {
  local((function() {
    leaked <- c("dR", "params", "own_counts", "sR", "show_section_nosocomial",
                "show_nosocomial_opening", "nosocomial_patients_clause")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    params <<- list(includeIntroductionTexts = TRUE,
                    includeIncidenceDensityTable = TRUE)
    # Sound counts fill the clause: three of ten patients.
    own_counts <<- list(n_patients = 10L, n_severe_infections = 5L,
                        n_patients_with_severe_infection = 3L)
    dR <<- list(own = list(numberOfPatients = "10",
                           numberOfPatientsWithSevereInfection = "3"))
    setup_definition("Partner-Report", "show_section_nosocomial")
    setup_definition("Partner-Report", "show_nosocomial_opening")
    expect_true(show_nosocomial_opening)
    expect_identical(setup_definition("Partner-Report",
                                      "nosocomial_patients_clause"),
                     interpolate_translation(sR$nosocomial_patients_clause,
                                             infected_count = "3",
                                             patient_count = "10"))
    own_counts <<- list(n_patients = 10L, n_severe_infections = 5L,
                        n_patients_with_severe_infection = NA_integer_)
    dR <<- list(own = list(numberOfPatients = "10",
                           numberOfPatientsWithSevereInfection = "NA"))
    expect_error(setup_definition("Partner-Report",
                                 "nosocomial_patients_clause"),
                 "no single count")
    # A two-element count is not one number either.
    own_counts <<- list(n_patients = 10L, n_severe_infections = 5L,
                        n_patients_with_severe_infection = c(3L, 2L))
    dR <<- list(own = list(numberOfPatients = "10",
                           numberOfPatientsWithSevereInfection = "3 2"))
    expect_error(setup_definition("Partner-Report",
                                 "nosocomial_patients_clause"),
                 "no single count")
    # The slot the dataset lacks leaves the clause out where the opening
    # prints.
    own_counts <<- list(n_patients = 10L, n_severe_infections = 5L,
                        n_patients_with_severe_infection = NULL)
    expect_identical(setup_definition("Partner-Report",
                                      "nosocomial_patients_clause"), "")
    # An absent patient denominator leaves the clause out too: the count of
    # patients with a severe infection has no patients to stand among.
    own_counts <<- list(n_patients = NULL, n_severe_infections = 5L,
                        n_patients_with_severe_infection = 3L)
    expect_identical(setup_definition("Partner-Report",
                                      "nosocomial_patients_clause"), "")
    # A slot carrying no value at all is absent in the same way.
    own_counts <<- list(n_patients = 10L, n_severe_infections = 5L,
                        n_patients_with_severe_infection = integer(0))
    expect_identical(setup_definition("Partner-Report",
                                      "nosocomial_patients_clause"), "")
    # A render that keeps the opening out stops on none of these counts.
    params <<- modifyList(params, list(includeIntroductionTexts = FALSE))
    own_counts <<- list(n_patients = NA_integer_, n_severe_infections = 5L,
                        n_patients_with_severe_infection = NA_integer_)
    setup_definition("Partner-Report", "show_nosocomial_opening")
    expect_false(show_nosocomial_opening)
    expect_identical(setup_definition("Partner-Report",
                                      "nosocomial_patients_clause"), "")
  })())
})

# The reference comparison sentence stands inside the nosocomial section's
# introduction block, which the content file prints under the opening's
# flag; its own patients clause follows the same rule as the department's.
test_that("the reference comparison follows the opening-count rule", {
  local((function() {
    leaked <- c("dR", "params", "ref_counts", "own_counts", "sR",
                "show_section_nosocomial", "show_nosocomial_opening",
                "nosocomial_reference_comparison")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    params <<- list(includeIntroductionTexts = TRUE,
                    includeIncidenceDensityTable = TRUE)
    own_counts <<- list(n_severe_infections = 2L)
    ref_counts <<- list(n_severe_infections = 5L, n_patients = 10L,
                        n_patients_with_severe_infection = NA_integer_)
    dR <<- list(ref = list(numberOfSevereInfections = "5",
                           numberOfPatients = "10",
                           numberOfPatientsWithSevereInfection = "NA"))
    setup_definition("Partner-Report", "show_section_nosocomial")
    setup_definition("Partner-Report", "show_nosocomial_opening")
    expect_true(show_nosocomial_opening)
    expect_error(setup_definition("Partner-Report",
                                  "nosocomial_reference_comparison"),
                 "no single count")
    # A two-element count is not one number either.
    ref_counts <<- list(n_severe_infections = 5L, n_patients = 10L,
                        n_patients_with_severe_infection = c(3L, 2L))
    dR <<- list(ref = list(numberOfSevereInfections = "5",
                           numberOfPatients = "10",
                           numberOfPatientsWithSevereInfection = "3 2"))
    expect_error(setup_definition("Partner-Report",
                                  "nosocomial_reference_comparison"),
                 "no single count")
    # The reference infection count follows the same rule as the rest of
    # the opening: a count that stands must be one number.
    ref_counts <<- list(n_severe_infections = NA_integer_, n_patients = 10L,
                        n_patients_with_severe_infection = 3L)
    dR <<- list(ref = list(numberOfSevereInfections = "NA",
                           numberOfPatients = "10",
                           numberOfPatientsWithSevereInfection = "3"))
    expect_error(setup_definition("Partner-Report",
                                  "nosocomial_reference_comparison"),
                 "no single count")
    # A sound patients count completes the sentence in full.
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
    # The infection count the reference dataset lacks takes the whole
    # sentence out: there is no figure left to state.
    ref_counts <<- list(n_severe_infections = integer(0), n_patients = 10L,
                        n_patients_with_severe_infection = 3L)
    dR <<- list(ref = list(numberOfSevereInfections = "",
                           numberOfPatients = "10",
                           numberOfPatientsWithSevereInfection = "3"))
    expect_identical(
      setup_definition("Partner-Report", "nosocomial_reference_comparison"),
      "")
    # The slot the reference dataset lacks ends the comparison at the
    # recorded infections, without a stop: the infection count stands whole.
    ref_counts <<- list(n_severe_infections = 5L, n_patients = 10L,
                        n_patients_with_severe_infection = NULL)
    dR <<- list(ref = list(numberOfSevereInfections = "5",
                           numberOfPatients = "10"))
    expect_identical(
      setup_definition("Partner-Report", "nosocomial_reference_comparison"),
      paste0(" ", interpolate_translation(sR$nosocomial_reference_infections,
                                          infection_count = "5"), "."))
    # The absent patient denominator ends it there too, wherever the
    # patients count stands.
    ref_counts <<- list(n_severe_infections = 5L, n_patients = NULL,
                        n_patients_with_severe_infection = 3L)
    dR <<- list(ref = list(numberOfSevereInfections = "5",
                           numberOfPatientsWithSevereInfection = "3"))
    expect_identical(
      setup_definition("Partner-Report", "nosocomial_reference_comparison"),
      paste0(" ", interpolate_translation(sR$nosocomial_reference_infections,
                                          infection_count = "5"), "."))
    # A render that keeps the nosocomial opening out stops on nothing.
    params <<- modifyList(params, list(includeIntroductionTexts = FALSE))
    ref_counts <<- list(n_severe_infections = 5L, n_patients = NA_integer_,
                        n_patients_with_severe_infection = NA_integer_)
    setup_definition("Partner-Report", "show_nosocomial_opening")
    expect_false(show_nosocomial_opening)
    expect_identical(
      setup_definition("Partner-Report", "nosocomial_reference_comparison"),
      "")
  })())
})

test_that("the Reference per-type figures stop with the opening that prints them", {
  local((function() {
    leaked <- c("dR", "params", "reference_data", "ref_counts",
                "show_section_infectious", "show_infectious_opening",
                "agent_type_pick", "agent_types", "agent_type_table",
                "agent_type_list", "infectious_opening_types",
                "infectious_opening_clauses")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    params <<- list(includeIntroductionTexts = TRUE,
                    includeAgentPerInfectionRateTable = TRUE)
    reference_data <<- list(
      metadata = list(neoipcr_version = "0.0.0.9009"),
      infectious_agent_detection_rate_per_inf_type_table = data.frame(
        inf = "bsi", n = 40L, tested = NA_real_, total = 100L,
        stringsAsFactors = FALSE))
    ref_counts <<- list(n_infectious_agents = 120L,
                        n_infections_with_agent = 100L)
    setup_definition("Reference-Report", "show_section_infectious")
    setup_definition("Reference-Report", "show_infectious_opening")
    setup_definition("Reference-Report", "agent_type_pick")
    setup_definition("Reference-Report", "agent_types")
    setup_definition("Reference-Report", "agent_type_table")
    setup_definition("Reference-Report", "agent_type_list")
    expect_true(show_infectious_opening)
    expect_error(setup_definition("Reference-Report",
                                 "infectious_opening_types"),
                 "no single count")
    # A render that keeps the opening out never reads the table's counts.
    params <<- modifyList(params, list(includeIntroductionTexts = FALSE))
    setup_definition("Reference-Report", "show_infectious_opening")
    expect_false(show_infectious_opening)
    expect_null(setup_definition("Reference-Report",
                                "infectious_opening_types"))
    expect_identical(setup_definition("Reference-Report",
                                      "infectious_opening_clauses"), "")
  })())
})

test_that("the Partner per-type figures stop with the opening that prints them", {
  local((function() {
    leaked <- c("dR", "params", "benchmark_data", "own_counts",
                "show_section_infectious", "show_infectious_opening",
                "agent_type_fields", "infectious_opening_types",
                "infectious_opening_clauses")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    params <<- list(includeIntroductionTexts = TRUE,
                    includeAgentPerInfectionRateTable = TRUE)
    benchmark_data <<- list(
      metadata = list(own = list(neoipcr_version = "0.0.0.9009")),
      infectious_agent_detection_rate_per_inf_type_table = data.frame(
        inf = "bsi", n_own = 40L, tested_own = NA_real_,
        total_own = 100L, stringsAsFactors = FALSE))
    own_counts <<- list(n_infectious_agents = 120L,
                        n_infections_with_agent = 100L)
    setup_definition("Partner-Report", "show_section_infectious")
    setup_definition("Partner-Report", "show_infectious_opening")
    setup_definition("Partner-Report", "agent_type_fields")
    expect_true(show_infectious_opening)
    expect_error(setup_definition("Partner-Report",
                                 "infectious_opening_types"),
                 "no single count")
    # A render that keeps the opening out never reads the table's counts.
    params <<- modifyList(params, list(includeIntroductionTexts = FALSE))
    setup_definition("Partner-Report", "show_infectious_opening")
    expect_false(show_infectious_opening)
    expect_null(setup_definition("Partner-Report",
                                "infectious_opening_types"))
    expect_identical(setup_definition("Partner-Report",
                                      "infectious_opening_clauses"), "")
  })())
})
