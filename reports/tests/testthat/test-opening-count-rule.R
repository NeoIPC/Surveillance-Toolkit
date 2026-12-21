# One rule for every count the openings print: a count the dataset does not
# carry is absent and leaves its clause out; a count it does carry must be
# one non-missing number wherever its clause prints. A standing count that
# is not one number never stops the render: the opening it backs leaves its
# figures out and says so with the shared note, which carries the hint
# pointing at the Validation Report where the dataset's validation summary
# records a finding. The tests evaluate the setups' own assignments, so a
# malformed count falls back only in a render that prints the opening, and
# an absent slot still leaves its clause out without a note.

test_that("the per-type printability rule reads the counts the clause block prints", {
  local((function() {
    leaked <- c("sR")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    # A standing tested count of NA would divide the share by it, and an
    # agent count of NA would print as a figure of NA: the block's rule
    # refuses both where the block prints.
    expect_false(agent_type_fields_printable(list(bsi = 40L), list(bsi = NA_real_),
                                             list(bsi = 100L)))
    expect_false(agent_type_fields_printable(list(bsi = NA_real_), list(bsi = 95L),
                                             list(bsi = 100L)))
    # The total of NA keeps the block too: the type stands in the table with
    # a broken count, and only a type the table does not carry is absent
    # from it.
    expect_false(agent_type_fields_printable(list(bsi = 40L), list(bsi = 95L),
                                             list(bsi = NA_real_)))
    # Two counts for one type are not one count either.
    expect_false(agent_type_fields_printable(list(bsi = c(40L, 2L)), list(bsi = 95L),
                                             list(bsi = 100L)))
    # A count the table lacks leaves the type out, its clause with it, and
    # without a check: neither count reaches a printed figure. A type whose
    # infections stand at none keeps its clause out whatever else its counts
    # hold, but only once its own total shows it is one number.
    expect_true(agent_type_fields_printable(list(bsi = NULL), list(bsi = 95L),
                                            list(bsi = 100L)))
    expect_true(agent_type_fields_printable(list(bsi = 0L), list(bsi = NA_real_),
                                            list(bsi = 0L)))
    expect_false(agent_type_fields_printable(list(bsi = 0L), list(bsi = NA_real_),
                                             list(bsi = NA_real_)))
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
    leaked <- c("dR", "params", "ref_counts", "reference_data", "sR",
                "show_section_nosocomial", "show_nosocomial_opening",
                "opening_flags_records", "nosocomial_opening_printable",
                "nosocomial_severe_infections_clause",
                "nosocomial_patients_clause")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    params <<- list(includeIntroductionTexts = TRUE,
                    includeIncidenceDensityTable = TRUE)
    reference_data <<- list()
    # Sound counts fill the clause: three of ten patients.
    ref_counts <<- list(n_patients = 10L, n_severe_infections = 5L,
                        n_patients_with_severe_infection = 3L)
    dR <<- list(numberOfSevereInfections = "5", numberOfPatients = "10",
                numberOfPatientsWithSevereInfection = "3")
    setup_definition("Reference-Report", "show_section_nosocomial")
    setup_definition("Reference-Report", "show_nosocomial_opening")
    expect_true(show_nosocomial_opening)
    setup_definition("Reference-Report", "opening_flags_records")
    expect_false(opening_flags_records)
    setup_definition("Reference-Report", "nosocomial_opening_printable")
    expect_true(nosocomial_opening_printable)
    expect_identical(setup_definition("Reference-Report",
                                      "nosocomial_patients_clause"),
                     interpolate_translation(sR$nosocomial_patients_clause,
                                             infected_count = "3",
                                             patient_count = "10"))
    # A patient count with no value to print is handled like a slot the
    # dataset lacks: the opening prints its severe figures and the patients
    # clause ends at the infections. A note under the severe sentence would
    # blame the severe-infection counts for a patient figure the opening
    # can leave out.
    ref_counts <<- list(n_patients = 10L, n_severe_infections = 5L,
                        n_patients_with_severe_infection = NA_integer_)
    dR <<- list(numberOfSevereInfections = "5", numberOfPatients = "10",
                numberOfPatientsWithSevereInfection = format_integer(NA_integer_))
    setup_definition("Reference-Report", "nosocomial_opening_printable")
    expect_true(nosocomial_opening_printable)
    expect_identical(setup_definition("Reference-Report",
                                      "nosocomial_severe_infections_clause"),
                     severe_infections_clause(5L, "5", sR))
    expect_identical(setup_definition("Reference-Report",
                                      "nosocomial_patients_clause"), "")
    # A two-element patient count is not one number either, and the
    # formatter turns it into the two figures of it.
    ref_counts <<- list(n_patients = 10L, n_severe_infections = 5L,
                        n_patients_with_severe_infection = c(3L, 2L))
    dR <<- list(numberOfSevereInfections = "5", numberOfPatients = "10",
                numberOfPatientsWithSevereInfection = format_integer(c(3L, 2L)))
    setup_definition("Reference-Report", "nosocomial_opening_printable")
    expect_true(nosocomial_opening_printable)
    expect_identical(setup_definition("Reference-Report",
                                      "nosocomial_patients_clause"), "")
    # The patient denominator follows the same rule as the patients it names.
    ref_counts <<- list(n_patients = NA_integer_, n_severe_infections = 5L,
                        n_patients_with_severe_infection = 3L)
    dR <<- list(numberOfSevereInfections = "5",
                numberOfPatients = format_integer(NA_integer_),
                numberOfPatientsWithSevereInfection = "3")
    setup_definition("Reference-Report", "nosocomial_opening_printable")
    expect_true(nosocomial_opening_printable)
    expect_identical(setup_definition("Reference-Report",
                                      "nosocomial_patients_clause"), "")
    # A standing severe-infection count that is not one number takes the
    # opening's figures out with the note, and the clause stays empty: this
    # is the figure the opening's sentence is about to count.
    ref_counts <<- list(n_patients = 10L, n_severe_infections = NA_integer_,
                        n_patients_with_severe_infection = 3L)
    dR <<- list(numberOfSevereInfections = NA_character_,
                numberOfPatients = "10",
                numberOfPatientsWithSevereInfection = "3")
    setup_definition("Reference-Report", "nosocomial_opening_printable")
    expect_false(nosocomial_opening_printable)
    expect_identical(setup_definition("Reference-Report",
                                       "nosocomial_severe_infections_clause"),
                     opening_omitted(sR, opening_flags_records, "clause"))
    # The note names the figures its sentence withholds: the severe
    # infections the opening was about to count, not another section's.
    expect_match(setup_definition("Reference-Report",
                                  "nosocomial_severe_infections_clause"),
                 "counts of severe infections", fixed = TRUE)
    expect_identical(setup_definition("Reference-Report",
                                      "nosocomial_patients_clause"), "")
    # The slot the dataset lacks leaves the clause out where the opening
    # prints, and the opening prints its figures: an absent count is no
    # disagreement to say anything about.
    ref_counts <<- list(n_patients = 10L, n_severe_infections = 5L,
                        n_patients_with_severe_infection = NULL)
    dR <<- list(numberOfSevereInfections = "5", numberOfPatients = "10")
    setup_definition("Reference-Report", "nosocomial_opening_printable")
    expect_true(nosocomial_opening_printable)
    expect_identical(setup_definition("Reference-Report",
                                      "nosocomial_severe_infections_clause"),
                     severe_infections_clause(5L, "5", sR))
    expect_identical(setup_definition("Reference-Report",
                                      "nosocomial_patients_clause"), "")
    # An absent patient denominator leaves the clause out too: the count of
    # patients with a severe infection has no patients to stand among.
    ref_counts <<- list(n_patients = NULL, n_severe_infections = 5L,
                        n_patients_with_severe_infection = 3L)
    dR <<- list(numberOfSevereInfections = "5",
                numberOfPatientsWithSevereInfection = "3")
    setup_definition("Reference-Report", "nosocomial_opening_printable")
    expect_true(nosocomial_opening_printable)
    expect_identical(setup_definition("Reference-Report",
                                      "nosocomial_patients_clause"), "")
    # A slot carrying no value at all is absent in the same way: it holds
    # nothing the clause could print, and the opening leaves it out.
    ref_counts <<- list(n_patients = 10L, n_severe_infections = 5L,
                        n_patients_with_severe_infection = integer(0))
    dR <<- list(numberOfSevereInfections = "5", numberOfPatients = "10")
    setup_definition("Reference-Report", "nosocomial_opening_printable")
    expect_true(nosocomial_opening_printable)
    expect_identical(setup_definition("Reference-Report",
                                      "nosocomial_patients_clause"), "")
    # The hint rides only where the dataset's validation summary records a
    # finding: the same broken severe-infection count gets the note with
    # the pointer to the Validation Report when a rule warned a record,
    # and the bare note for a dataset the pass did not run.
    ref_counts <<- list(n_patients = 10L, n_severe_infections = NA_integer_,
                        n_patients_with_severe_infection = 3L)
    dR <<- list(numberOfSevereInfections = NA_character_,
                numberOfPatients = "10",
                numberOfPatientsWithSevereInfection = "3")
    setup_definition("Reference-Report", "nosocomial_opening_printable")
    expect_false(nosocomial_opening_printable)
    reference_data <<- list(validationSummary = data.frame(
      rule_id = 7L, n_removed = 0L, n_exempted = 0L, n_warned = 2L,
      stringsAsFactors = FALSE))
    setup_definition("Reference-Report", "opening_flags_records")
    expect_true(opening_flags_records)
    expect_identical(setup_definition("Reference-Report",
                                      "nosocomial_severe_infections_clause"),
                     paste0(sR$severe_infection_counts_omitted, ". ",
                            sR$opening_counts_validation_hint))
    reference_data <<- list(validationSummary = data.frame(
      rule_id = integer(), n_removed = integer(), n_exempted = integer(),
      n_warned = integer(), stringsAsFactors = FALSE))
    setup_definition("Reference-Report", "opening_flags_records")
    expect_false(opening_flags_records)
    expect_identical(setup_definition("Reference-Report",
                                       "nosocomial_severe_infections_clause"),
                     sR$severe_infection_counts_omitted)
    # A render that keeps the opening out does so on that flag alone: even
    # on counts a printed opening would show, its introduction block stands
    # empty, note included.
    params <<- modifyList(params, list(includeIntroductionTexts = FALSE))
    ref_counts <<- list(n_patients = 10L, n_severe_infections = 5L,
                        n_patients_with_severe_infection = 3L)
    dR <<- list(numberOfSevereInfections = "5", numberOfPatients = "10",
                numberOfPatientsWithSevereInfection = "3")
    setup_definition("Reference-Report", "show_nosocomial_opening")
    expect_false(show_nosocomial_opening)
    expect_identical(setup_definition("Reference-Report",
                                      "nosocomial_severe_infections_clause"), "")
    expect_identical(setup_definition("Reference-Report",
                                      "nosocomial_patients_clause"), "")
  })())
})

test_that("the Partner patients clause follows the opening-count rule", {
  local((function() {
    leaked <- c("dR", "params", "benchmark_data", "own_counts", "sR",
                "show_section_nosocomial", "show_nosocomial_opening",
                "opening_flags_records_own", "nosocomial_opening_printable",
                "nosocomial_severe_infections_clause",
                "nosocomial_patients_clause")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    params <<- list(includeIntroductionTexts = TRUE,
                    includeIncidenceDensityTable = TRUE)
    benchmark_data <<- list()
    # Sound counts fill the clause: three of ten patients.
    own_counts <<- list(n_patients = 10L, n_severe_infections = 5L,
                        n_patients_with_severe_infection = 3L)
    dR <<- list(own = list(numberOfSevereInfections = "5",
                           numberOfPatients = "10",
                           numberOfPatientsWithSevereInfection = "3"))
    setup_definition("Partner-Report", "show_section_nosocomial")
    setup_definition("Partner-Report", "show_nosocomial_opening")
    expect_true(show_nosocomial_opening)
    setup_definition("Partner-Report", "opening_flags_records_own")
    expect_false(opening_flags_records_own)
    setup_definition("Partner-Report", "nosocomial_opening_printable")
    expect_true(nosocomial_opening_printable)
    expect_identical(setup_definition("Partner-Report",
                                      "nosocomial_patients_clause"),
                     interpolate_translation(sR$nosocomial_patients_clause,
                                             infected_count = "3",
                                             patient_count = "10"))
    # A patient count with no value to print is handled like a slot the
    # dataset lacks: the opening prints its severe figures and the patients
    # clause ends at the infections.
    own_counts <<- list(n_patients = 10L, n_severe_infections = 5L,
                        n_patients_with_severe_infection = NA_integer_)
    dR <<- list(own = list(numberOfSevereInfections = "5",
                           numberOfPatients = "10",
                           numberOfPatientsWithSevereInfection = format_integer(NA_integer_)))
    setup_definition("Partner-Report", "nosocomial_opening_printable")
    expect_true(nosocomial_opening_printable)
    expect_identical(setup_definition("Partner-Report",
                                      "nosocomial_severe_infections_clause"),
                     severe_infections_clause(5L, "5", sR))
    expect_identical(setup_definition("Partner-Report",
                                      "nosocomial_patients_clause"), "")
    # A two-element patient count is not one number either, and the
    # formatter turns it into the two figures of it.
    own_counts <<- list(n_patients = 10L, n_severe_infections = 5L,
                        n_patients_with_severe_infection = c(3L, 2L))
    dR <<- list(own = list(numberOfSevereInfections = "5",
                           numberOfPatients = "10",
                           numberOfPatientsWithSevereInfection = format_integer(c(3L, 2L))))
    setup_definition("Partner-Report", "nosocomial_opening_printable")
    expect_true(nosocomial_opening_printable)
    expect_identical(setup_definition("Partner-Report",
                                      "nosocomial_patients_clause"), "")
    # The patient denominator follows the same rule as the patients it
    # names: the opening and its severe figures stand, the clause ends at
    # the infections.
    own_counts <<- list(n_patients = NA_integer_, n_severe_infections = 5L,
                        n_patients_with_severe_infection = 3L)
    dR <<- list(own = list(numberOfSevereInfections = "5",
                           numberOfPatients = format_integer(NA_integer_),
                           numberOfPatientsWithSevereInfection = "3"))
    setup_definition("Partner-Report", "nosocomial_opening_printable")
    expect_true(nosocomial_opening_printable)
    expect_identical(setup_definition("Partner-Report",
                                      "nosocomial_severe_infections_clause"),
                     severe_infections_clause(5L, "5", sR))
    expect_identical(setup_definition("Partner-Report",
                                      "nosocomial_patients_clause"), "")
    # A standing severe-infection count that is not one number takes the
    # opening's figures out with the note.
    own_counts <<- list(n_patients = 10L, n_severe_infections = NA_integer_,
                        n_patients_with_severe_infection = 3L)
    dR <<- list(own = list(numberOfSevereInfections = NA_character_,
                           numberOfPatients = "10",
                           numberOfPatientsWithSevereInfection = "3"))
    setup_definition("Partner-Report", "nosocomial_opening_printable")
    expect_false(nosocomial_opening_printable)
    expect_identical(setup_definition("Partner-Report",
                                       "nosocomial_severe_infections_clause"),
                      opening_omitted(sR, opening_flags_records_own, "clause"))
    # The note names the department's severe infections, the figures its
    # own sentence withholds.
    expect_match(setup_definition("Partner-Report",
                                  "nosocomial_severe_infections_clause"),
                 "counts of severe infections", fixed = TRUE)
    expect_identical(setup_definition("Partner-Report",
                                      "nosocomial_patients_clause"), "")
    # The slot the dataset lacks leaves the clause out where the opening
    # prints, without the note.
    own_counts <<- list(n_patients = 10L, n_severe_infections = 5L,
                        n_patients_with_severe_infection = NULL)
    dR <<- list(own = list(numberOfSevereInfections = "5",
                           numberOfPatients = "10"))
    setup_definition("Partner-Report", "nosocomial_opening_printable")
    expect_true(nosocomial_opening_printable)
    expect_identical(setup_definition("Partner-Report",
                                      "nosocomial_severe_infections_clause"),
                     severe_infections_clause(5L, "5", sR))
    expect_identical(setup_definition("Partner-Report",
                                      "nosocomial_patients_clause"), "")
    # An absent patient denominator leaves the clause out too.
    own_counts <<- list(n_patients = NULL, n_severe_infections = 5L,
                        n_patients_with_severe_infection = 3L)
    dR <<- list(own = list(numberOfSevereInfections = "5",
                           numberOfPatientsWithSevereInfection = "3"))
    setup_definition("Partner-Report", "nosocomial_opening_printable")
    expect_true(nosocomial_opening_printable)
    expect_identical(setup_definition("Partner-Report",
                                      "nosocomial_patients_clause"), "")
    # A slot carrying no value at all is absent in the same way.
    own_counts <<- list(n_patients = 10L, n_severe_infections = 5L,
                        n_patients_with_severe_infection = integer(0))
    dR <<- list(own = list(numberOfSevereInfections = "5",
                           numberOfPatients = "10"))
    setup_definition("Partner-Report", "nosocomial_opening_printable")
    expect_true(nosocomial_opening_printable)
    expect_identical(setup_definition("Partner-Report",
                                      "nosocomial_patients_clause"), "")
    # The department's own summary decides the hint: a removed record of
    # its dataset rides the hint, and the reference dataset's findings do
    # not reach the department's opening.
    own_counts <<- list(n_patients = 10L, n_severe_infections = NA_integer_,
                        n_patients_with_severe_infection = 3L)
    dR <<- list(own = list(numberOfSevereInfections = NA_character_,
                           numberOfPatients = "10",
                           numberOfPatientsWithSevereInfection = "3"))
    setup_definition("Partner-Report", "nosocomial_opening_printable")
    expect_false(nosocomial_opening_printable)
    benchmark_data <<- list(validationSummary = list(
      own = data.frame(rule_id = 7L, n_removed = 1L, n_exempted = 0L,
                       n_warned = 0L, stringsAsFactors = FALSE),
      ref = data.frame(rule_id = 7L, n_removed = 4L, n_exempted = 0L,
                       n_warned = 0L, stringsAsFactors = FALSE)))
    setup_definition("Partner-Report", "opening_flags_records_own")
    expect_true(opening_flags_records_own)
    expect_identical(setup_definition("Partner-Report",
                                       "nosocomial_severe_infections_clause"),
                     paste0(sR$severe_infection_counts_omitted, ". ",
                            sR$opening_counts_validation_hint))
    benchmark_data <<- list(validationSummary = list(
      own = data.frame(rule_id = integer(), n_removed = integer(),
                       n_exempted = integer(), n_warned = integer(),
                       stringsAsFactors = FALSE),
      ref = data.frame(rule_id = 7L, n_removed = 4L, n_exempted = 0L,
                       n_warned = 0L, stringsAsFactors = FALSE)))
    setup_definition("Partner-Report", "opening_flags_records_own")
    expect_false(opening_flags_records_own)
    expect_identical(setup_definition("Partner-Report",
                                       "nosocomial_severe_infections_clause"),
                     sR$severe_infection_counts_omitted)
    # A render that keeps the opening out falls back on none of these
    # counts; sound counts stand here so the opening is the only cause.
    params <<- modifyList(params, list(includeIntroductionTexts = FALSE))
    own_counts <<- list(n_patients = 10L, n_severe_infections = 5L,
                        n_patients_with_severe_infection = 3L)
    dR <<- list(own = list(numberOfSevereInfections = "5",
                           numberOfPatients = "10",
                           numberOfPatientsWithSevereInfection = "3"))
    setup_definition("Partner-Report", "show_nosocomial_opening")
    expect_false(show_nosocomial_opening)
    expect_identical(setup_definition("Partner-Report",
                                      "nosocomial_severe_infections_clause"), "")
    expect_identical(setup_definition("Partner-Report",
                                      "nosocomial_patients_clause"), "")
  })())
})

# The reference comparison sentence stands inside the nosocomial section's
# introduction block, which the content file prints under the opening's
# flag; a severe-infection count of it that stands but cannot be printed
# falls the sentence back to the sentence-form note. A patient count that
# is not one number ends the sentence at the infections, like a slot the
# dataset lacks. The note stands bare whatever the validation summaries
# record: a partner can build a Validation Report over their own
# departments only, and the reference summary covers the whole network.
test_that("the reference comparison follows the opening-count rule", {
  local((function() {
    leaked <- c("benchmark_data", "dR", "own_counts",
                "params", "ref_counts", "reference_comparison_printable", "sR",
                "show_section_nosocomial", "show_nosocomial_opening",
                "nosocomial_reference_comparison", "not_comparable_tables")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    params <<- list(includeIntroductionTexts = TRUE,
                    includeIncidenceDensityTable = TRUE)
    benchmark_data <<- list()
    setup_definition("Partner-Report", "not_comparable_tables")
    own_counts <<- list(n_severe_infections = 2L)
    setup_definition("Partner-Report", "show_section_nosocomial")
    setup_definition("Partner-Report", "show_nosocomial_opening")
    expect_true(show_nosocomial_opening)
    # A standing severe-infection count that is not one number puts the
    # note in the whole sentence's place, figures of the clause included.
    ref_counts <<- list(n_severe_infections = NA_integer_, n_patients = 10L,
                        n_patients_with_severe_infection = 3L)
    dR <<- list(ref = list(numberOfSevereInfections = NA_character_,
                           numberOfPatients = "10",
                           numberOfPatientsWithSevereInfection = "3"))
    setup_definition("Partner-Report", "reference_comparison_printable")
    expect_false(reference_comparison_printable)
    expect_identical(
      setup_definition("Partner-Report", "nosocomial_reference_comparison"),
      paste0(" ", sR$severe_infection_counts_omitted_sentence, "."))
    # The sentence names the reference dataset's severe infections, not
    # the infectious agents of the other section's note.
    expect_match(setup_definition("Partner-Report",
                                  "nosocomial_reference_comparison"),
                 "counts of severe infections", fixed = TRUE)
    # Findings in the reference dataset's summary, in the department's own,
    # or in both never add the hint: the hint promises a fix the reader
    # cannot carry out, since a Validation Report stands over their own
    # departments only.
    ref_counts <<- list(n_severe_infections = c(5L, 6L), n_patients = 10L,
                        n_patients_with_severe_infection = 3L)
    dR <<- list(ref = list(numberOfSevereInfections = format_integer(c(5L, 6L)),
                           numberOfPatients = "10",
                           numberOfPatientsWithSevereInfection = "3"))
    benchmark_data <<- list(validationSummary = list(
      own = data.frame(rule_id = 7L, n_removed = 1L, n_exempted = 0L,
                       n_warned = 0L, stringsAsFactors = FALSE),
      ref = data.frame(rule_id = 7L, n_removed = 0L, n_exempted = 0L,
                       n_warned = 1L, stringsAsFactors = FALSE)))
    setup_definition("Partner-Report", "not_comparable_tables")
    setup_definition("Partner-Report", "reference_comparison_printable")
    expect_false(reference_comparison_printable)
    expect_identical(
      setup_definition("Partner-Report", "nosocomial_reference_comparison"),
      paste0(" ", sR$severe_infection_counts_omitted_sentence, "."))
    benchmark_data <<- list()
    setup_definition("Partner-Report", "not_comparable_tables")
    # A patient count the reference dataset does not have ends the sentence
    # at the recorded infections, like a slot the dataset lacks: the severe
    # figure stands whole and no note speaks of it.
    ref_counts <<- list(n_severe_infections = 5L, n_patients = 10L,
                        n_patients_with_severe_infection = NA_integer_)
    dR <<- list(ref = list(numberOfSevereInfections = "5",
                           numberOfPatients = "10",
                           numberOfPatientsWithSevereInfection = format_integer(NA_integer_)))
    setup_definition("Partner-Report", "reference_comparison_printable")
    expect_true(reference_comparison_printable)
    expect_identical(
      setup_definition("Partner-Report", "nosocomial_reference_comparison"),
      paste0(" ", interpolate_translation(sR$nosocomial_reference_infections,
                                          infection_count = "5"), "."))
    # A two-element patient count is not one number either, and the
    # formatter turns it into the two figures of it.
    ref_counts <<- list(n_severe_infections = 5L, n_patients = 10L,
                        n_patients_with_severe_infection = c(3L, 2L))
    dR <<- list(ref = list(numberOfSevereInfections = "5",
                           numberOfPatients = "10",
                           numberOfPatientsWithSevereInfection = format_integer(c(3L, 2L))))
    setup_definition("Partner-Report", "reference_comparison_printable")
    expect_true(reference_comparison_printable)
    expect_identical(
      setup_definition("Partner-Report", "nosocomial_reference_comparison"),
      paste0(" ", interpolate_translation(sR$nosocomial_reference_infections,
                                          infection_count = "5"), "."))
    # The reference patient denominator follows the same rule as the
    # patients it names: the sentence ends at the infections on its own.
    ref_counts <<- list(n_severe_infections = 5L, n_patients = NA_integer_,
                        n_patients_with_severe_infection = 3L)
    dR <<- list(ref = list(numberOfSevereInfections = "5",
                           numberOfPatients = format_integer(NA_integer_),
                           numberOfPatientsWithSevereInfection = "3"))
    setup_definition("Partner-Report", "reference_comparison_printable")
    expect_true(reference_comparison_printable)
    expect_identical(
      setup_definition("Partner-Report", "nosocomial_reference_comparison"),
      paste0(" ", interpolate_translation(sR$nosocomial_reference_infections,
                                          infection_count = "5"), "."))
    # The reference infection count follows the same rule as the rest of
    # the sentence: a count that stands must be one number.
    ref_counts <<- list(n_severe_infections = NA_integer_, n_patients = 10L,
                        n_patients_with_severe_infection = 3L)
    dR <<- list(ref = list(numberOfSevereInfections = format_integer(NA_integer_),
                           numberOfPatients = "10",
                           numberOfPatientsWithSevereInfection = "3"))
    setup_definition("Partner-Report", "reference_comparison_printable")
    expect_false(reference_comparison_printable)
    # A sound patients count completes the sentence in full.
    ref_counts <<- list(n_severe_infections = 5L, n_patients = 10L,
                        n_patients_with_severe_infection = 3L)
    dR <<- list(ref = list(numberOfSevereInfections = "5",
                           numberOfPatients = "10",
                           numberOfPatientsWithSevereInfection = "3"))
    setup_definition("Partner-Report", "reference_comparison_printable")
    expect_true(reference_comparison_printable)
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
    # sentence out: there is no figure left to state, and nothing to note
    # the omission of.
    ref_counts <<- list(n_severe_infections = integer(0), n_patients = 10L,
                        n_patients_with_severe_infection = 3L)
    dR <<- list(ref = list(
      numberOfSevereInfections = format_integer(integer(0)),
      numberOfPatients = "10",
      numberOfPatientsWithSevereInfection = "3"))
    expect_identical(
      setup_definition("Partner-Report", "nosocomial_reference_comparison"),
      "")
    # The slot the reference dataset lacks ends the comparison at the
    # recorded infections: the infection count stands whole, without a
    # note.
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
    # A render that keeps the nosocomial opening out falls back on nothing;
    # sound counts stand here so the opening is the only cause.
    params <<- modifyList(params, list(includeIntroductionTexts = FALSE))
    ref_counts <<- list(n_severe_infections = 5L, n_patients = 10L,
                        n_patients_with_severe_infection = 3L)
    dR <<- list(ref = list(numberOfSevereInfections = "5",
                           numberOfPatients = "10",
                           numberOfPatientsWithSevereInfection = "3"))
    setup_definition("Partner-Report", "show_nosocomial_opening")
    expect_false(show_nosocomial_opening)
    expect_identical(
      setup_definition("Partner-Report", "nosocomial_reference_comparison"),
      "")
  })())
})

test_that("the Reference infectious opening reads the raw counts and the dataset's count contract", {
  local((function() {
    leaked <- c("agents_invariant_holds", "dR", "infectious_opening_printable",
                "params", "reference_data", "ref_counts", "sR",
                "show_infectious_opening", "show_section_infectious")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    params <<- list(includeIntroductionTexts = TRUE,
                    includeAgentPerInfectionRateTable = TRUE)
    ref_counts <<- list(n_infectious_agents = 120L,
                        n_infections_with_agent = 100L)
    dR <<- list(numberOfInfectiousAgents = format_integer(120L),
                numberOfInfectionsWithAgent = "100")
    reference_data <<- list(metadata = list(neoipcr_version = "0.0.0.9009"))
    setup_definition("Reference-Report", "show_section_infectious")
    setup_definition("Reference-Report", "show_infectious_opening")
    expect_true(show_infectious_opening)
    setup_definition("Reference-Report", "agents_invariant_holds")
    setup_definition("Reference-Report", "infectious_opening_printable")
    expect_true(infectious_opening_printable)
    # The infections count decides with the agents count: a count that is
    # not one number keeps the opening's figures out too.
    ref_counts <<- list(n_infectious_agents = 120L,
                        n_infections_with_agent = NA_integer_)
    setup_definition("Reference-Report", "infectious_opening_printable")
    expect_false(infectious_opening_printable)
    ref_counts <<- list(n_infectious_agents = 120L,
                        n_infections_with_agent = 100L)
    # The contradiction the newer count contract rules out falls back: an
    # agents count below the infections standing under it cannot print on a
    # dataset stamped 0.0.0.9009, and the same counts print on a dataset
    # from before that contract.
    ref_counts <<- list(n_infectious_agents = 2L,
                        n_infections_with_agent = 3L)
    dR <<- list(numberOfInfectiousAgents = "2",
                numberOfInfectionsWithAgent = "3")
    setup_definition("Reference-Report", "infectious_opening_printable")
    expect_false(infectious_opening_printable)
    reference_data <<- list(metadata = list(neoipcr_version = "0.0.0.9008"))
    setup_definition("Reference-Report", "agents_invariant_holds")
    setup_definition("Reference-Report", "infectious_opening_printable")
    expect_true(infectious_opening_printable)
  })())
})

test_that("the Partner infectious opening reads the raw counts and the department dataset's count contract", {
  local((function() {
    leaked <- c("agents_invariant_holds", "benchmark_data", "dR",
                "infectious_opening_printable", "own_counts", "params", "sR",
                "show_infectious_opening", "show_section_infectious")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    params <<- list(includeIntroductionTexts = TRUE,
                    includeAgentPerInfectionRateTable = TRUE)
    own_counts <<- list(n_infectious_agents = 2L,
                        n_infections_with_agent = 3L)
    dR <<- list(own = list(numberOfInfectiousAgents = "2",
                           numberOfInfectionsWithAgent = "3"))
    benchmark_data <<- list(
      metadata = list(own = list(neoipcr_version = "0.0.0.9009")))
    setup_definition("Partner-Report", "show_section_infectious")
    setup_definition("Partner-Report", "show_infectious_opening")
    expect_true(show_infectious_opening)
    setup_definition("Partner-Report", "agents_invariant_holds")
    setup_definition("Partner-Report", "infectious_opening_printable")
    # The infections count decides with the agents count: a count that is
    # not one number keeps the opening's figures out too.
    own_counts <<- list(n_infectious_agents = 2L,
                        n_infections_with_agent = NA_integer_)
    setup_definition("Partner-Report", "infectious_opening_printable")
    expect_false(infectious_opening_printable)
    own_counts <<- list(n_infectious_agents = 2L,
                        n_infections_with_agent = 3L)
    setup_definition("Partner-Report", "infectious_opening_printable")
    # An agents count below the infections standing under it contradicts the
    # 0.0.0.9009 count contract, and the opening falls back; the same counts
    # print on a department dataset stored before that contract.
    expect_false(infectious_opening_printable)
    benchmark_data <<- list(
      metadata = list(own = list(neoipcr_version = "0.0.0.9008")))
    setup_definition("Partner-Report", "agents_invariant_holds")
    setup_definition("Partner-Report", "infectious_opening_printable")
    expect_true(infectious_opening_printable)
  })())
})

test_that("the Reference per-type clause block falls back with the opening that prints it", {
  local((function() {
    leaked <- c("params", "reference_data", "ref_counts", "sR",
                "show_section_infectious", "show_infectious_opening",
                "opening_flags_records", "agent_type_pick", "agent_types",
                "agent_type_table", "agent_type_list", "agent_type_raw_counts",
                "agents_invariant_holds", "dR", "infectious_agents_recorded",
                "infectious_opening_printable",
                "infectious_opening_type_counts",
                "infectious_opening_types_printable",
                "infectious_opening_types", "infectious_opening_clauses")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    params <<- list(includeIntroductionTexts = TRUE,
                    includeAgentPerInfectionRateTable = TRUE)
    reference_data <<- list(
      infectious_agent_detection_rate_per_inf_type_table = data.frame(
        inf = "bsi", n = 40L, tested = NA_real_, total = 100L,
        stringsAsFactors = FALSE))
    ref_counts <<- list(n_infectious_agents = 120L,
                        n_infections_with_agent = 100L)
    dR <<- list(numberOfInfectiousAgents = "120",
                numberOfInfectionsWithAgent = "100")
    setup_definition("Reference-Report", "show_section_infectious")
    setup_definition("Reference-Report", "show_infectious_opening")
    setup_definition("Reference-Report", "opening_flags_records")
    expect_true(show_infectious_opening)
    setup_definition("Reference-Report", "agents_invariant_holds")
    setup_definition("Reference-Report", "infectious_opening_printable")
    expect_true(infectious_opening_printable)
    setup_definition("Reference-Report", "agent_type_pick")
    setup_definition("Reference-Report", "agent_types")
    setup_definition("Reference-Report", "agent_type_table")
    setup_definition("Reference-Report", "agent_type_list")
    setup_definition("Reference-Report", "agent_type_raw_counts")
    # The picks hand on the raw column, malformed or not, so the rule can
    # reach the broken count; the rule then keeps the whole clause block
    # from printing while the opening above it stands, and the block says
    # with a sentence of its own which of the section's figures are missing.
    setup_definition("Reference-Report", "infectious_opening_type_counts")
    expect_identical(infectious_opening_type_counts$tested$bsi, NA_real_)
    setup_definition("Reference-Report", "infectious_opening_types_printable")
    expect_false(infectious_opening_types_printable)
    expect_null(setup_definition("Reference-Report",
                                "infectious_opening_types"))
    expect_identical(setup_definition("Reference-Report",
                                      "infectious_opening_clauses"),
                     opening_omitted(sR, opening_flags_records, "types"))
    expect_identical(setup_definition("Reference-Report",
                                      "infectious_opening_clauses"),
                     paste0(sR$infection_type_figures_omitted, "."))
    # A finding of the reference dataset rides the hint on its own block.
    reference_data <<- modifyList(reference_data, list(
      validationSummary = data.frame(
        rule_id = 7L, n_removed = 2L, n_exempted = 0L, n_warned = 0L,
        stringsAsFactors = FALSE)))
    setup_definition("Reference-Report", "opening_flags_records")
    expect_true(opening_flags_records)
    expect_identical(setup_definition("Reference-Report",
                                      "infectious_opening_clauses"),
                     paste0(sR$infection_type_figures_omitted, ". ",
                            sR$opening_counts_validation_hint, "."))
    reference_data <<- modifyList(reference_data,
                                 list(validationSummary = NULL))
    setup_definition("Reference-Report", "opening_flags_records")
    expect_false(opening_flags_records)
    # Where the opening itself leaves its figures out, the block prints
    # nothing: the note already says the section's figures are missing, and
    # a second one in the same lead-in sentence would repeat it. The opening
    # takes the lower-case note the code closes, since the content file's
    # lead-in stands before its slot.
    ref_counts <<- modifyList(ref_counts, list(n_infectious_agents = c(1L, 2L)))
    setup_definition("Reference-Report", "infectious_opening_printable")
    expect_false(infectious_opening_printable)
    expect_identical(setup_definition("Reference-Report",
                                      "infectious_agents_recorded"),
                     opening_omitted(sR, opening_flags_records, "opening"))
    expect_identical(setup_definition("Reference-Report",
                                      "infectious_agents_recorded"),
                     paste0(sR$opening_counts_omitted, "."))
    expect_identical(setup_definition("Reference-Report",
                                      "infectious_opening_clauses"), "")
    ref_counts <<- modifyList(ref_counts, list(n_infectious_agents = 120L))
    setup_definition("Reference-Report", "infectious_opening_printable")
    expect_true(infectious_opening_printable)
    # Sound counts print the block again: the figures format as before.
    reference_data <<- modifyList(reference_data, list(
      infectious_agent_detection_rate_per_inf_type_table = data.frame(
        inf = "bsi", n = 40L, tested = 95L, total = 100L,
        stringsAsFactors = FALSE)))
    setup_definition("Reference-Report", "agent_type_table")
    setup_definition("Reference-Report", "infectious_opening_type_counts")
    setup_definition("Reference-Report", "infectious_opening_types_printable")
    expect_true(infectious_opening_types_printable)
    expect_match(setup_definition("Reference-Report",
                                  "infectious_opening_types")$bsi$share,
                 "42.1%", fixed = TRUE)
    expect_match(setup_definition("Reference-Report",
                                  "infectious_opening_clauses"),
                 "42.1%", fixed = TRUE)
    # The mixed state this coupling exists for: the opening leaves its
    # figures out while every per-type count is printable. The type counts
    # stand; the block still prints nothing, because the note above it
    # already speaks for the section — the block's guard is the opening,
    # not its own counts.
    ref_counts <<- modifyList(ref_counts, list(n_infectious_agents = c(1L, 2L)))
    setup_definition("Reference-Report", "infectious_opening_printable")
    expect_false(infectious_opening_printable)
    setup_definition("Reference-Report", "infectious_opening_types_printable")
    expect_true(infectious_opening_types_printable)
    expect_identical(setup_definition("Reference-Report",
                                      "infectious_opening_clauses"), "")
    ref_counts <<- modifyList(ref_counts, list(n_infectious_agents = 120L))
    setup_definition("Reference-Report", "infectious_opening_printable")
    expect_true(infectious_opening_printable)
    expect_match(setup_definition("Reference-Report",
                                  "infectious_opening_clauses"),
                 "42.1%", fixed = TRUE)
    # The opening prints its figures again once its counts stand: the
    # fallback leaves nothing behind that would keep the note standing.
    expect_identical(setup_definition("Reference-Report",
                                      "infectious_agents_recorded"),
                     infectious_agents_opening(120L, 100L, "120", "100", sR))
    # A render that keeps the opening out never reads the table's counts.
    params <<- modifyList(params, list(includeIntroductionTexts = FALSE))
    setup_definition("Reference-Report", "show_infectious_opening")
    expect_false(show_infectious_opening)
    setup_definition("Reference-Report", "infectious_opening_type_counts")
    expect_null(infectious_opening_type_counts)
    setup_definition("Reference-Report", "infectious_opening_types_printable")
    expect_false(infectious_opening_types_printable)
    expect_null(setup_definition("Reference-Report",
                                "infectious_opening_types"))
    expect_identical(setup_definition("Reference-Report",
                                      "infectious_opening_clauses"), "")
  })())
})

test_that("the Partner per-type clause block falls back with the opening that prints it", {
  local((function() {
    leaked <- c("benchmark_data", "own_counts", "params", "sR",
                "show_section_infectious", "show_infectious_opening",
                "opening_flags_records_own", "agent_type_raw_fields",
                "agents_invariant_holds", "dR", "infectious_agents_recorded",
                "infectious_opening_printable",
                "infectious_opening_type_counts",
                "infectious_opening_types_printable",
                "infectious_opening_types", "infectious_opening_clauses")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    params <<- list(includeIntroductionTexts = TRUE,
                    includeAgentPerInfectionRateTable = TRUE)
    benchmark_data <<- list(
      infectious_agent_detection_rate_per_inf_type_table = data.frame(
        inf = "bsi", n_own = 40L, tested_own = NA_real_,
        total_own = 100L, stringsAsFactors = FALSE))
    own_counts <<- list(n_infectious_agents = 120L,
                        n_infections_with_agent = 100L)
    dR <<- list(own = list(numberOfInfectiousAgents = "120",
                           numberOfInfectionsWithAgent = "100"))
    setup_definition("Partner-Report", "show_section_infectious")
    setup_definition("Partner-Report", "show_infectious_opening")
    setup_definition("Partner-Report", "opening_flags_records_own")
    expect_true(show_infectious_opening)
    setup_definition("Partner-Report", "agents_invariant_holds")
    setup_definition("Partner-Report", "infectious_opening_printable")
    expect_true(infectious_opening_printable)
    setup_definition("Partner-Report", "agent_type_raw_fields")
    setup_definition("Partner-Report", "infectious_opening_type_counts")
    expect_identical(infectious_opening_type_counts$tested$bsi, NA_real_)
    setup_definition("Partner-Report", "infectious_opening_types_printable")
    expect_false(infectious_opening_types_printable)
    expect_null(setup_definition("Partner-Report",
                                "infectious_opening_types"))
    # The opening stands and the block says with a sentence of its own
    # which of the section's figures are missing.
    expect_identical(setup_definition("Partner-Report",
                                      "infectious_opening_clauses"),
                     opening_omitted(sR, opening_flags_records_own, "types"))
    expect_identical(setup_definition("Partner-Report",
                                      "infectious_opening_clauses"),
                     paste0(sR$infection_type_figures_omitted, "."))
    # A removed record of the department's dataset rides the hint on its
    # own clause block.
    benchmark_data <<- modifyList(benchmark_data, list(
      validationSummary = list(own = data.frame(
        rule_id = 7L, n_removed = 2L, n_exempted = 0L, n_warned = 0L,
        stringsAsFactors = FALSE))))
    setup_definition("Partner-Report", "opening_flags_records_own")
    expect_true(opening_flags_records_own)
    expect_identical(setup_definition("Partner-Report",
                                      "infectious_opening_clauses"),
                     paste0(sR$infection_type_figures_omitted, ". ",
                            sR$opening_counts_validation_hint, "."))
    benchmark_data <<- modifyList(benchmark_data,
                                 list(validationSummary = NULL))
    setup_definition("Partner-Report", "opening_flags_records_own")
    expect_false(opening_flags_records_own)
    # Where the opening itself leaves its figures out, the block prints
    # nothing: the note already says the section's figures are missing, and
    # a second one in the same lead-in sentence would repeat it. The opening
    # takes the lower-case note the code closes, since the content file's
    # lead-in stands before its slot.
    own_counts <<- modifyList(own_counts, list(n_infectious_agents = c(1L, 2L)))
    setup_definition("Partner-Report", "infectious_opening_printable")
    expect_false(infectious_opening_printable)
    expect_identical(setup_definition("Partner-Report",
                                      "infectious_agents_recorded"),
                     opening_omitted(sR, opening_flags_records_own, "opening"))
    expect_identical(setup_definition("Partner-Report",
                                      "infectious_agents_recorded"),
                     paste0(sR$opening_counts_omitted, "."))
    expect_identical(setup_definition("Partner-Report",
                                      "infectious_opening_clauses"), "")
    # Counts standing again: the opening prints its figures and the clause
    # block prints with it, so nothing a fallback left keeps either down.
    own_counts <<- modifyList(own_counts, list(n_infectious_agents = 120L))
    setup_definition("Partner-Report", "infectious_opening_printable")
    expect_true(infectious_opening_printable)
    benchmark_data <<- modifyList(benchmark_data, list(
      infectious_agent_detection_rate_per_inf_type_table = data.frame(
        inf = "bsi", n_own = 40L, tested_own = 95L,
        total_own = 100L, stringsAsFactors = FALSE)))
    setup_definition("Partner-Report", "infectious_opening_type_counts")
    setup_definition("Partner-Report", "infectious_opening_types_printable")
    expect_true(infectious_opening_types_printable)
    setup_definition("Partner-Report", "infectious_opening_types")
    expect_match(setup_definition("Partner-Report",
                                  "infectious_opening_clauses"),
                 "42.1%", fixed = TRUE)
    expect_identical(setup_definition("Partner-Report",
                                      "infectious_agents_recorded"),
                     infectious_agents_opening(120L, 100L, "120", "100", sR))
    # The mixed state this coupling exists for: the opening leaves its
    # figures out while every per-type count is printable. The type counts
    # stand; the block still prints nothing, because the note above it
    # already speaks for the section — the block's guard is the opening,
    # not its own counts.
    own_counts <<- modifyList(own_counts, list(n_infectious_agents = c(1L, 2L)))
    setup_definition("Partner-Report", "infectious_opening_printable")
    expect_false(infectious_opening_printable)
    setup_definition("Partner-Report", "infectious_opening_types_printable")
    expect_true(infectious_opening_types_printable)
    expect_identical(setup_definition("Partner-Report",
                                      "infectious_opening_clauses"), "")
    own_counts <<- modifyList(own_counts, list(n_infectious_agents = 120L))
    setup_definition("Partner-Report", "infectious_opening_printable")
    expect_true(infectious_opening_printable)
    expect_match(setup_definition("Partner-Report",
                                  "infectious_opening_clauses"),
                 "42.1%", fixed = TRUE)
    # A render that keeps the opening out never reads the table's counts.
    params <<- modifyList(params, list(includeIntroductionTexts = FALSE))
    setup_definition("Partner-Report", "show_infectious_opening")
    expect_false(show_infectious_opening)
    setup_definition("Partner-Report", "infectious_opening_type_counts")
    expect_null(infectious_opening_type_counts)
    setup_definition("Partner-Report", "infectious_opening_types_printable")
    expect_false(infectious_opening_types_printable)
    expect_null(setup_definition("Partner-Report",
                                "infectious_opening_types"))
    expect_identical(setup_definition("Partner-Report",
                                      "infectious_opening_clauses"), "")
  })())
})
