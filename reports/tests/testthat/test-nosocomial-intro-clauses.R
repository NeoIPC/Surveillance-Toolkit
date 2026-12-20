# The Partner Report's opening of the nosocomial infections section: the
# clause chain its inline expressions evaluate to, in English and in German.
# The paragraph msgid carries no prose inside its inline expressions — the
# words of every part live in the string layer with named placeholders — so a
# translation fills the templates and the composition stands unchanged. What
# the paragraph itself joins is the msgid's own text and stays unasserted
# here; these pins hold the chain behind the inline expressions. The German
# case provisions German templates, as a translator's catalogue will once the
# refactored keys reach it; no catalogue carries them yet.

leaked_clause_defs <- c("dR", "own_counts", "params", "ref_counts",
                        "reference_comparison_printable", "sR",
                        "show_section_nosocomial", "show_nosocomial_opening",
                        "nosocomial_opening_printable",
                        "nosocomial_severe_infections_clause",
                        "nosocomial_patients_clause",
                        "nosocomial_reference_comparison")

provision_clause_counts <- function() {
  # The incidence-density flag short-circuits show_section_nosocomial's ||
  # chain in _setup.qmd; the other section flags would then need installing.
  params <<- list(includeIntroductionTexts = TRUE,
                  includeIncidenceDensityTable = TRUE)
  own_counts <<- list(n_severe_infections = 12L,
                      n_patients_with_severe_infection = 7L,
                      n_patients = 20L)
  ref_counts <<- list(n_severe_infections = 45L,
                      n_patients_with_severe_infection = 30L,
                      n_patients = 12800L)
  # One dR figure differs from the bare count so the assertions tell the
  # dataset's formatted figures from the raw counts the gates read.
  dR <<- list(own = list(numberOfSevereInfections = "12",
                         numberOfPatientsWithSevereInfection = "7",
                         numberOfPatients = "20"),
              ref = list(numberOfSevereInfections = "45",
                         numberOfPatients = "12,800",
                         numberOfPatientsWithSevereInfection = "30"))
}

install_clause_chain <- function() {
  setup_definition("Partner-Report", "show_section_nosocomial")
  setup_definition("Partner-Report", "show_nosocomial_opening")
  setup_definition("Partner-Report", "nosocomial_opening_printable")
  setup_definition("Partner-Report", "nosocomial_severe_infections_clause")
  setup_definition("Partner-Report", "nosocomial_patients_clause")
  setup_definition("Partner-Report", "reference_comparison_printable")
  setup_definition("Partner-Report", "nosocomial_reference_comparison")
}

test_that("the Partner Report's nosocomial opening composes one sentence in English", {
  local((function() {
    on.exit(rm(list = intersect(leaked_clause_defs, ls(globalenv())), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    provision_clause_counts()
    install_clause_chain()
    expect_true(show_nosocomial_opening)
    expect_true(nosocomial_opening_printable)
    expect_identical(
      paste0(nosocomial_severe_infections_clause, nosocomial_patients_clause,
             ".", nosocomial_reference_comparison),
      paste0("12 severe infections were recorded, and 7 of 20 patients had ",
             "at least one. In the reference data, 45 severe infections were ",
             "recorded, and 30 of 12,800 patients had at least one."))
  })())
})

test_that("the Partner Report's nosocomial opening composes the clause chain in German", {
  local((function() {
    on.exit(rm(list = intersect(leaked_clause_defs, ls(globalenv())), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    # The templates a German catalogue fills them with, in the shape the named
    # placeholders require: the composition must place every figure where the
    # language's own word order puts it.
    sR <<- modifyList(sR, list(
      nosocomial_severe_infections_clause =
        "{count} schwere Infektionen wurden verzeichnet",
      nosocomial_patients_clause =
        ", und {infected_count} von {patient_count} Patienten hatten mindestens eine",
      nosocomial_reference_infections =
        "In den Referenzdaten wurden {infection_count} schwere Infektionen verzeichnet"))
    provision_clause_counts()
    install_clause_chain()
    expect_true(show_nosocomial_opening)
    expect_true(nosocomial_opening_printable)
    # The inline parts of the paragraph, joined as its msgid joins them: the
    # paragraph's own prefix is the translation's, not the templates' here.
    expect_identical(
      paste0(nosocomial_severe_infections_clause, nosocomial_patients_clause,
             ".", nosocomial_reference_comparison),
      paste0("12 schwere Infektionen wurden verzeichnet, und 7 von 20 ",
             "Patienten hatten mindestens eine. In den Referenzdaten wurden ",
             "45 schwere Infektionen verzeichnet, und 30 von 12,800 ",
             "Patienten hatten mindestens eine."))
  })())
})
