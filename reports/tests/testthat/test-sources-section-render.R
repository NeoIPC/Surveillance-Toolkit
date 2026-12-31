# The closing "Sources and Attributions" section as the whole Reference Report
# shows it: which sources it names, and for which of its tables. How the section
# words an entry is proven in test-sources-attributions.R; these runs drive the
# report's full knit, so what is proven here is what its setup reads off its
# dataset, its parameters, and the rows that print: the entries, the headings
# that stand and fall with them, and the cover's third-party note, which leaves
# with the section it names. A withheld table counts as not printing, which only
# a marked dataset can show. The Partner Report's runs stand in a file of their
# own, test-sources-section-render-partner.R.

knit_full <- function(dataset, params = list()) {
  knit_reference_report(dataset, preset = "full", params = params)
}

test_that("a full Reference Report names each source with the tables that use it", {
  report <- knit_full(withheld_base("rare")$ref)
  expect_identical(
    section_places(report),
    c(kinds_place, groups_place(), bacteria_place(), antibiotic_places,
      other_places))
  expect_true(has_cover_note(report))
})

test_that("a Reference Report of the groups alone names the NeoIPC list, and none
           of the sources of names", {
  places <- section_places(knit_full(
    withheld_base("rare")$ref, list(includeInfectiousAgentSpeciesTable = FALSE)))
  expect_identical(places, c(kinds_place, groups_place(), antibiotic_places,
                             other_places))
})

test_that("the two tables of resistances down to the species name their sources", {
  places <- section_places(knit_full(
    withheld_base("rare")$ref, list(infectiousAgentRows = "ontology")))
  expect_identical(
    places[c("neoipc_list", "ecdc", "lpsn", "lorn")],
    c(groups_place("agent-per-infection-rate"),
      bacteria_place(c("infectious-agent-species", "abr-infection-rate",
                       "organism-resistance-rate"))))
})

test_that("a table that prints a fungus or a virus by name has its source", {
  dataset <- withheld_base("rare")$ref
  slot <- "infectious_agent_detection_rate_per_agent_ontology_table"
  ids <- as.character(dataset[[slot]]$node_id)
  last <- utils::tail(which(startsWith(ids, "LPSN|")), 2L)
  dataset[[slot]]$node_id[last] <- c("MycoBank|56219", "ICTV|ICTV19990862")
  places <- section_places(knit_full(dataset, c(no_antibiotics, no_surgery)))
  species <- "infectious-agent-species"
  expect_identical(
    places, c(kinds_place, groups_place(), bacteria_place(),
              list(mycobank = species, ictv = species),
              other_places["world_bank"]))
})

test_that("tables of infectious agents withheld whole take their sources with them", {
  dataset <- withheld_marked_reference(
    withheld_base(), lapply(
      c("infectious_agent_detection_rate_per_agent_table",
        "infectious_agent_detection_rate_per_agent_ontology_table",
        "abr_infection_rate_table", "infectious_agent_resistance_rate_table"),
      \(slot) list(table = slot)))
  report <- knit_full(dataset, no_incidence)
  expect_identical(section_places(report), c(antibiotic_places, other_places))
  expect_no_match(collapse_ws(report$text),
                  "### Sources of the Infectious-Agent Classification",
                  fixed = TRUE)
})

test_that("a Reference Report with nothing of any source has no section", {
  report <- knit_full(strip_wb_class(withheld_base()$ref),
                      c(no_agents, no_antibiotics, no_incidence, no_surgery))
  expect_null(section_places(report))
  expect_false(has_cover_note(report))
  expect_no_match(collapse_ws(report$text), "### Sources of", fixed = TRUE)
})

test_that("the section and the cover's note stand on any one source", {
  # A report of a class or range prints the kinds of primary sepsis/BSI without a
  # table of infectious agents.
  base <- withheld_base()$ref
  bare <- strip_wb_class(base)
  cases <- list(
    list(bare, c(no_agents, no_antibiotics, no_surgery), kinds_place),
    list(bare, c(no_agents, no_antibiotics, no_incidence), other_places["ichi"]),
    list(base, c(no_agents, no_antibiotics, no_incidence, no_surgery),
         other_places["world_bank"]))
  for (case in cases) {
    report <- knit_full(case[[1L]], case[[2L]])
    expect_identical(section_places(report), case[[3L]])
    expect_true(has_cover_note(report))
  }
})

test_that("the sources of the antibiotics follow the two tables", {
  base <- withheld_base()$ref
  antibiotics <- function(dataset, params = list()) {
    places <- section_places(knit_full(
      dataset, c(params, no_agents, no_incidence, no_surgery)))
    places[names(places) != "world_bank"]
  }
  expect_identical(
    antibiotics(base, list(includeAntibioticUtilisationTable = FALSE)),
    list(aware = "risk-density-rates"))
  expect_identical(
    antibiotics(base, list(includeRiskDensityRateTable = FALSE)),
    list(aware = "antibiotic-utilization", atc = "antibiotic-utilization"))
  # A table withheld whole prints no antibiotic figures, but its caption names
  # ATC and prints above the note that stands in for it, so ATC stays listed;
  # no caption of the table of risk factors names AWaRe, so it stands under
  # that table alone.
  expect_identical(
    antibiotics(withheld_marked_reference(
      withheld_base(), list(list(table = "antibiotic_utilization_table")))),
    list(aware = "risk-density-rates", atc = "antibiotic-utilization"))
})

test_that("the source of the code in a note leaves with the table of operations", {
  dataset <- withheld_marked_reference(
    withheld_base(), list(list(table = "surgery_rate_table")))
  expect_identical(
    section_places(knit_full(dataset, c(no_agents, no_antibiotics, no_incidence))),
    other_places["world_bank"])
})

test_that("the World Bank's groups need a country with a class", {
  base <- withheld_base()$ref
  # A stored list without a single country row can carry the class column
  # (neoipcr's filter leaves the schema behind) yet groups nothing.
  empty <- base
  empty$metadata$countries <- empty$metadata$countries[0, ]
  # A metadata import without the class groups leaves the column with missing
  # values alone.
  unknown <- base
  unknown$metadata$countries$wb_class <- NA_character_
  for (dataset in list(strip_wb_class(base), empty, unknown)) {
    expect_identical(
      section_places(knit_full(
        dataset, c(no_agents, no_antibiotics, no_incidence))),
      other_places["ichi"])
  }
})

test_that("a reference stored by neoipcr 0.0.0.9008 names the sources of the names
           that it prints", {
  # NEOIPC-PERMANENT(dataset-format): see the markers at `ia_row_sources()` and
  # `places_of_sources()`. Its tables hold names and no groups, and its names do
  # not follow the List of Recommended Names. Six departments, since a smaller
  # reference is not published and its setup prints no tables.
  dataset <- antibiotic_shape_reference_stored()
  dataset$n_departments <- 6L
  places <- section_places(knit_full(dataset))
  expect_identical(
    places[setdiff(names(places), names(other_places))],
    c(list(lpsn = groups_tables), antibiotic_places))
})
