# The closing "Sources and Attributions" section as the whole render shows
# it: the section's halves follow the tables that use their sources, and the
# section's heading leaves only where neither half prints. The chunk's own
# gates are proven in test-sources-attributions.R; these runs drive the
# reports' full knit, so what is proven here is the wiring: the flags each
# report's setup computes from its tables and parameters, the headings
# standing and falling with them, and the cover's third-party note leaving
# with the section it names. A withheld table counts as not printing, which
# only a marked dataset can show.

# One string of the whole knitted text, whitespace collapsed, as
# `helper-report-render.R` gives it for text assertions.

full_text <- function(dataset, params = list()) {
  report <- knit_reference_report(dataset, preset = "full", params = params)
  expect_null(report$message)
  collapse_ws(report$text)
}

# The third part's fixed strings: the two entries as their directory names
# them, the licence sentence the citation of WHO's International
# Classification of Health Interventions (ICHI) turns on, and the third
# part's heading as it prints once the string resource exists.
ichi_name <- "WHO International Classification of Health Interventions (ICHI)"
ichi_licence_sentence <- "Attribution-NoDerivatives 3.0 IGO licence (CC BY-ND 3.0 IGO)"
world_bank_name <- "World Bank country and lending groups"
third_part_heading <- "### Sources of Other Classifications"

# The countries without their World Bank class column: a dataset stored
# without the income classes owes the report no income-groups entry. The
# reference stores its countries at `metadata$countries`, the benchmark
# under `metadata$own` and `metadata$ref`; one helper serves both shapes.
strip_wb_class <- function(dataset) {
  if (!is.null(dataset$metadata$countries)) {
    dataset$metadata$countries <- dataset$metadata$countries[, "name", drop = FALSE]
  }
  if (!is.null(dataset$metadata$own$countries)) {
    dataset$metadata$own$countries <- dataset$metadata$own$countries[, "name", drop = FALSE]
  }
  if (!is.null(dataset$metadata$ref$countries)) {
    dataset$metadata$ref$countries <- dataset$metadata$ref$countries[, "name", drop = FALSE]
  }
  dataset
}
strip_own_wb_class <- function(dataset) {
  dataset$metadata$own$countries <- dataset$metadata$own$countries[, "name", drop = FALSE]
  dataset
}
strip_ref_wb_class <- function(dataset) {
  dataset$metadata$ref$countries <- dataset$metadata$ref$countries[, "name", drop = FALSE]
  dataset
}

# The switches that take the section's first two parts out of either report.
halves_off <- list(
  includeIncidenceDensityTable = FALSE,
  includeAgentPerInfectionRateTable = FALSE,
  includeInfectiousAgentSpeciesTable = FALSE,
  includeResistantPathogenInfectionRateTable = FALSE,
  includeOrganismResistanceRateTable = FALSE,
  includeRiskDensityRateTable = FALSE,
  includeAntibioticUtilisationTable = FALSE)

agent_slot_names <- c("infectious_agent_detection_rate_per_agent_table",
                      "infectious_agent_detection_rate_per_agent_ontology_table",
                      "abr_infection_rate_table",
                      "infectious_agent_resistance_rate_table")

test_that("a full edition prints the section's two halves whole", {
  # A control pin: with every table printed, the section's two halves and
  # the cover's third-party note all stand, which is what the tests beside
  # it take away one by one.
  text <- full_text(withheld_base()$ref)
  expect_match(text, "## Sources and Attributions", fixed = TRUE)
  expect_match(text, "### Sources of the Infectious-Agent Classification",
               fixed = TRUE)
  expect_match(text, "### Sources of the Antibiotic Classification",
               fixed = TRUE)
  expect_match(text, "MycoBank", fixed = TRUE)
  expect_match(text, "WHO AWaRe classification of antibiotics", fixed = TRUE)
  # The knit harness stands each gt table as its caption and a row count, so
  # the source note's own words are asserted at the table-chunk level in
  # test-sources-attributions.R; what the whole knit can show is that the
  # cover's note points at the section whenever the section stands.
  expect_match(
    text,
    "Third-party content is reproduced under its own terms, listed under Sources and Attributions.",
    fixed = TRUE)
})

test_that("agent tables withheld whole take the infectious-agent half with them", {
  # The incidence table's kinds would hold the half on their own; switched
  # off here, nothing of the half's computation stands, while the NHSN-only
  # render in the tests below shows what the incidence table gives alone.
  dataset <- withheld_marked_reference(
    withheld_base(), lapply(agent_slot_names, function(slot) {
      list(table = slot)
    }))
  text <- full_text(dataset, params = list(
    includeIncidenceDensityTable = FALSE))
  expect_no_match(text, "### Sources of the Infectious-Agent Classification",
                  fixed = TRUE)
  expect_no_match(text, "MycoBank", fixed = TRUE)
  expect_no_match(text, "ECDC HAI-Net ICU protocol", fixed = TRUE)
  # The other half is untouched, and so is the section heading.
  expect_match(text, "## Sources and Attributions", fixed = TRUE)
  expect_match(text, "### Sources of the Antibiotic Classification",
               fixed = TRUE)
  expect_match(text, "WHO AWaRe classification of antibiotics", fixed = TRUE)
})

test_that("a report with none of the sources' tables printed leaves the section out", {
  # The incidence table's kinds rest on the NHSN list, so the list of
  # switches that empties the section includes it: the test beside it shows
  # the section standing on that table alone. The surgery table's footnote
  # names an ICHI code and the title page groups the countries by income
  # class, so this report switches that table off too, and its countries
  # stand without the class column, as a dataset stored without the classes.
  text <- full_text(strip_wb_class(withheld_base()$ref), params = c(
    halves_off, includeSurgicalProcedureRateTable = FALSE))
  # The cover's licence sentence names the licence and the non-commercial
  # condition, and the risk section's own text names the AWaRe categories in
  # words; neither points at the section, so both stand always. The cover's
  # third-party note is the one sentence that names the section, and it leaves
  # with it, so nothing on the cover or in the body still refers to it.
  expect_no_match(text, "## Sources and Attributions", fixed = TRUE)
  expect_no_match(
    text,
    "Third-party content is reproduced under its own terms, listed under Sources and Attributions.",
    fixed = TRUE)
  expect_no_match(text, "### Sources of the Infectious-Agent Classification",
                  fixed = TRUE)
  expect_no_match(text, "### Sources of the Antibiotic Classification",
                  fixed = TRUE)
  expect_no_match(text, third_part_heading, fixed = TRUE)
  expect_no_match(text, "MycoBank", fixed = TRUE)
  expect_no_match(text, "WHO AWaRe classification of antibiotics",
                  fixed = TRUE)
})

test_that("the Partner Report leaves a half out with its switches off", {
  off <- knit_partner_report(
    withheld_base()$benchmark, as.list(c(
      includeIncidenceDensityTable = FALSE,
      includeAgentPerInfectionRateTable = FALSE,
      includeResistantPathogenInfectionRateTable = FALSE,
      includeOrganismResistanceRateTable = FALSE)))
  expect_null(off$message)
  text <- collapse_ws(off$text)
  expect_no_match(text, "### Sources of the Infectious-Agent Classification",
                  fixed = TRUE)
  expect_no_match(text, "MycoBank", fixed = TRUE)
  # The antibiotic half follows its own switches, untouched.
  expect_match(text, "### Sources of the Antibiotic Classification",
               fixed = TRUE)
})

# ── The entries that follow one table ────────────────────────────

test_that("the ATC entry follows the utilization table alone", {
  # Swapping `show_atc_source` and `show_access_share_sources` in the section
  # must not survive the suite: the ATC index names the utilization table's
  # grouping, so it leaves when that table's switch is off alone, while the
  # AWaRe classification and the two Access share targets stand.
  text <- full_text(withheld_base()$ref, params = list(
    includeAntibioticUtilisationTable = FALSE))
  expect_no_match(text, "WHO ATC/DDD index", fixed = TRUE)
  expect_match(text, "WHO AWaRe classification of antibiotics", fixed = TRUE)
  expect_match(text, "Thirteenth General Programme of Work", fixed = TRUE)
  expect_match(text, "resolution 79/2", fixed = TRUE)
})

test_that("the Access share entries follow the risk table alone", {
  text <- full_text(withheld_base()$ref, params = list(
    includeRiskDensityRateTable = FALSE))
  expect_no_match(text, "Thirteenth General Programme of Work", fixed = TRUE)
  expect_no_match(text, "resolution 79/2", fixed = TRUE)
  expect_match(text, "WHO ATC/DDD index", fixed = TRUE)
  expect_match(text, "WHO AWaRe classification of antibiotics", fixed = TRUE)
})

# ── The Partner Report's own gates ───────────────────────────────

test_that("the Partner Report leaves the antibiotic half out with its switches off", {
  off <- knit_partner_report(
    withheld_base()$benchmark, as.list(c(
      includeRiskDensityRateTable = FALSE,
      includeAntibioticUtilisationTable = FALSE)))
  expect_null(off$message)
  text <- collapse_ws(off$text)
  expect_no_match(text, "### Sources of the Antibiotic Classification",
                  fixed = TRUE)
  expect_no_match(text, "WHO AWaRe classification of antibiotics",
                  fixed = TRUE)
  expect_no_match(text, "WHO ATC/DDD index", fixed = TRUE)
  # The infectious-agent half follows its own switches, untouched, and the
  # section heading stands on it.
  expect_match(text, "### Sources of the Infectious-Agent Classification",
               fixed = TRUE)
  expect_match(text, "## Sources and Attributions", fixed = TRUE)
})

test_that("the Partner Report leaves the section out with both halves off", {
  # The third part stands and falls on its own flags, so this report takes
  # the surgery table's switch off too and its countries stand without the
  # income classes, as a dataset stored without them.
  off <- knit_partner_report(
    strip_wb_class(withheld_base()$benchmark), as.list(c(
      includeIncidenceDensityTable = FALSE,
      includeAgentPerInfectionRateTable = FALSE,
      includeResistantPathogenInfectionRateTable = FALSE,
      includeOrganismResistanceRateTable = FALSE,
      includeRiskDensityRateTable = FALSE,
      includeAntibioticUtilisationTable = FALSE,
      includeSurgicalProcedureRateTable = FALSE)))
  expect_null(off$message)
  text <- collapse_ws(off$text)
  expect_no_match(text, "## Sources and Attributions", fixed = TRUE)
  expect_no_match(text, "MycoBank", fixed = TRUE)
  expect_no_match(text, "WHO AWaRe classification of antibiotics",
                  fixed = TRUE)
})

# ── The gates a whole-render mutation must not survive ───────────
#
# Each test here drives one table or one dataset shape alone, so that each
# flag its setup computes carries a witness of its own: dropping a term from
# a flag's expression turns exactly the renders that term was computed for
# red. The chunk's own reading of the flags stands in
# test-sources-attributions.R; these runs prove what the setups compute from
# the dataset and the parameters.

nhsn_entry <- "National Healthcare Safety Network (NHSN) Organism List (2024)"
cover_note <- paste0("Third-party content is reproduced under its own terms, ",
                     "listed under Sources and Attributions.")

test_that("the incidence table's kinds pull the NHSN entry without the catalogues", {
  # A report of a class or range, and any edition without the three
  # infectious-agent tables, still prints the kinds of primary sepsis/BSI,
  # whose recognized pathogens and common commensals are the NHSN list's
  # classification: the half and its NHSN entry stand, while the catalogues
  # behind names no edition here prints stay out.
  text <- full_text(withheld_base()$ref, params = list(
    includeAgentPerInfectionRateTable = FALSE,
    includeInfectiousAgentSpeciesTable = FALSE,
    includeResistantPathogenInfectionRateTable = FALSE,
    includeOrganismResistanceRateTable = FALSE,
    includeRiskDensityRateTable = FALSE,
    includeAntibioticUtilisationTable = FALSE))
  expect_match(text, "## Sources and Attributions", fixed = TRUE)
  expect_match(text, "### Sources of the Infectious-Agent Classification",
               fixed = TRUE)
  expect_match(text, nhsn_entry, fixed = TRUE)
  expect_no_match(text, "MycoBank", fixed = TRUE)
  expect_no_match(text, "### Sources of the Antibiotic Classification",
                  fixed = TRUE)
  # The cover's note names the section the report contains.
  expect_match(text, cover_note, fixed = TRUE)
})

# One render per infectious-agent table with all the others' switches off:
# each table stands in the half's computation on its own, and each of these
# renders goes red when its table's term leaves that computation.
alone_cases <- list(
  list(label = "per-agent detection-rate", off = c(
         includeInfectiousAgentSpeciesTable = FALSE,
         includeResistantPathogenInfectionRateTable = FALSE,
         includeOrganismResistanceRateTable = FALSE)),
  list(label = "infectious agents down to the species", off = c(
         includeAgentPerInfectionRateTable = FALSE,
         includeResistantPathogenInfectionRateTable = FALSE,
         includeOrganismResistanceRateTable = FALSE)),
  list(label = "resistant-infectious-agent rate", off = c(
         includeAgentPerInfectionRateTable = FALSE,
         includeInfectiousAgentSpeciesTable = FALSE,
         includeOrganismResistanceRateTable = FALSE)),
  list(label = "infectious-agent resistance rate", off = c(
         includeAgentPerInfectionRateTable = FALSE,
         includeInfectiousAgentSpeciesTable = FALSE,
         includeResistantPathogenInfectionRateTable = FALSE)))
for (case in alone_cases) {
  test_that(paste0("the ", case$label, " table alone keeps the half and the catalogues"), {
    # The incidence table rides along printing its kinds; the point is the
    # name catalogues, which only the printing table's term pulls in — with
    # that term dropped, the catalogues leave and the table's own note
    # points at entries that are gone.
    text <- full_text(withheld_base()$ref, params = as.list(c(
      case$off,
      includeRiskDensityRateTable = FALSE,
      includeAntibioticUtilisationTable = FALSE)))
    expect_match(text, "### Sources of the Infectious-Agent Classification",
                 fixed = TRUE)
    expect_match(text, "MycoBank", fixed = TRUE)
    expect_no_match(text, "### Sources of the Antibiotic Classification",
                    fixed = TRUE)
    expect_match(text, cover_note, fixed = TRUE)
  })
}

test_that("a wholly withheld utilization table keeps the ATC entry out", {
  # The flags read a table whose every figure is withheld as not printing;
  # the utilization table's methods text may still name the ATC grouping,
  # but the entry behind it stands only where the table prints figures.
  dataset <- withheld_marked_reference(
    withheld_base(), list(list(table = "antibiotic_utilization_table")))
  text <- full_text(dataset)
  expect_no_match(text, "WHO ATC/DDD index", fixed = TRUE)
  expect_match(text, "WHO AWaRe classification of antibiotics", fixed = TRUE)
  expect_match(text, "Thirteenth General Programme of Work", fixed = TRUE)
})

test_that("the section and its cover note stand on the infectious half alone", {
  # The section's and the cover's conditions read both halves; dropping the
  # infectious one from either would leave this render without the section
  # its printed names still point at.
  text <- full_text(withheld_base()$ref, params = list(
    includeRiskDensityRateTable = FALSE,
    includeAntibioticUtilisationTable = FALSE))
  expect_match(text, "## Sources and Attributions", fixed = TRUE)
  expect_match(text, cover_note, fixed = TRUE)
  expect_match(text, "### Sources of the Infectious-Agent Classification",
               fixed = TRUE)
  expect_no_match(text, "### Sources of the Antibiotic Classification",
                  fixed = TRUE)
})

# The same for the Partner Report, whose setup computes the flag from the
# department's own counts. Three of the four tables are off by default there,
# so each case switches its own table on.
partner_agent_switches <- c("includeAgentPerInfectionRateTable",
                            "includeInfectiousAgentSpeciesTable",
                            "includeResistantPathogenInfectionRateTable",
                            "includeOrganismResistanceRateTable")
for (case in alone_cases) {
  test_that(paste0("the Partner Report's ", case$label, " table alone keeps the catalogues"), {
    out <- knit_partner_report(
      withheld_base()$benchmark, as.list(c(
        stats::setNames(!partner_agent_switches %in% names(case$off),
                        partner_agent_switches),
        includeIncidenceDensityTable = FALSE,
        includeRiskDensityRateTable = FALSE,
        includeAntibioticUtilisationTable = FALSE)))
    expect_null(out$message)
    text <- collapse_ws(out$text)
    expect_match(text, "### Sources of the Infectious-Agent Classification",
                 fixed = TRUE)
    expect_match(text, "MycoBank", fixed = TRUE)
  })
}

# A department's own figures print whatever the reference withholds, and a
# table in which the department has nothing to count prints that there are no
# data in its place. The next three tests take the counts away with the
# tables' switches on.
with_own_counts_at_zero <- function(slots, count = "n_own") {
  benchmark <- withheld_base()$benchmark
  for (slot in intersect(slots, names(benchmark))) {
    benchmark[[slot]][[count]][] <- 0L
  }
  benchmark
}
agent_slots <- c("infectious_agent_detection_rate_per_agent_ontology_table",
                 "infectious_agent_detection_rate_per_agent_table",
                 "abr_infection_rate_ontology_table",
                 "abr_infection_rate_table",
                 "infectious_agent_resistance_rate_ontology_table",
                 "infectious_agent_resistance_rate_table")

test_that("a department without an infectious agent leaves the catalogues out", {
  out <- knit_partner_report(
    with_own_counts_at_zero(agent_slots),
    as.list(stats::setNames(rep(TRUE, 4L), partner_agent_switches)))
  expect_null(out$message)
  text <- collapse_ws(out$text)
  expect_match(text, "No data.", fixed = TRUE)
  expect_no_match(text, "MycoBank", fixed = TRUE)
  expect_no_match(text, "ECDC HAI-Net ICU protocol", fixed = TRUE)
  # The incidence table's kinds of primary sepsis/BSI hold the half and its
  # one entry; the antibiotic half is untouched.
  expect_match(text, nhsn_entry, fixed = TRUE)
  expect_match(text, "WHO ATC/DDD index", fixed = TRUE)
})

test_that("a resistance table stored under its earlier name keeps the catalogues", {
  # NEOIPC-PERMANENT(dataset-format): see the slot lists in the Partner
  # Report's `_setup.qmd`.
  benchmark <- withheld_base()$benchmark
  benchmark$organism_resistance_rate_table <-
    benchmark$infectious_agent_resistance_rate_table
  benchmark$infectious_agent_resistance_rate_table <- NULL
  benchmark$infectious_agent_resistance_rate_ontology_table <- NULL
  out <- knit_partner_report(
    benchmark, as.list(c(
      stats::setNames(partner_agent_switches ==
                        "includeOrganismResistanceRateTable",
                      partner_agent_switches),
      includeIncidenceDensityTable = FALSE,
      includeRiskDensityRateTable = FALSE,
      includeAntibioticUtilisationTable = FALSE)))
  expect_null(out$message)
  expect_match(collapse_ws(out$text), "MycoBank", fixed = TRUE)
})

test_that("a department without antibiotics leaves the ATC entry and the groups' names out", {
  benchmark <- with_own_counts_at_zero("antibiotic_utilization_table")
  benchmark$antibiotic_utilization_table$pooled_own[] <- 0
  out <- knit_partner_report(
    benchmark, list(includeOutlierInterpretation = TRUE))
  expect_null(out$message)
  text <- collapse_ws(out$text)
  expect_no_match(text, "WHO ATC/DDD index", fixed = TRUE)
  # The comparison beneath the table would name the groups of the reference
  # that the department did not use.
  rows <- benchmark$antibiotic_utilization_table
  groups <- rows$display_name[rows$row_type == "atc5"]
  expect_gt(length(groups), 0L)
  for (group in groups) expect_no_match(text, group, fixed = TRUE, info = group)
  # The table of risk and protective factors still prints the categories of
  # the AWaRe classification, as shares of 0.
  expect_match(text, "WHO AWaRe classification of antibiotics", fixed = TRUE)
  expect_match(text, "Thirteenth General Programme of Work", fixed = TRUE)
})

test_that("a department without a day of any factor leaves the Access share documents out", {
  out <- knit_partner_report(
    with_own_counts_at_zero("usage_density_rate_table", count = "days_own"))
  expect_null(out$message)
  text <- collapse_ws(out$text)
  expect_no_match(text, "Thirteenth General Programme of Work", fixed = TRUE)
  expect_no_match(text, "resolution 79/2", fixed = TRUE)
  expect_match(text, "WHO ATC/DDD index", fixed = TRUE)
})

# Switching the three tables of infectious agents off leaves the incidence
# table's kinds, which come from the stored join, as the only reason the half
# can stand.
test_that("the Partner Report holds the NHSN entry on the incidence kinds alone", {
  out <- knit_partner_report(
    withheld_base()$benchmark, as.list(c(
      includeAgentPerInfectionRateTable = FALSE,
      includeResistantPathogenInfectionRateTable = FALSE,
      includeOrganismResistanceRateTable = FALSE)))
  expect_null(out$message)
  text <- collapse_ws(out$text)
  expect_match(text, "### Sources of the Infectious-Agent Classification",
               fixed = TRUE)
  expect_match(text, nhsn_entry, fixed = TRUE)
  expect_no_match(text, "MycoBank", fixed = TRUE)
})

# The Partner incidence table prints only where the department has a rate;
# without patient-days its stored rows carry no rate and the chunk prints
# nothing. Kinds stored under such rows owe the report no entry, as the
# Reference Report's withheld and empty shapes already owe none.
test_that("a department without patient-days keeps the incidence kinds out of the half", {
  benchmark <- withheld_base()$benchmark
  benchmark$incidence_density_rate_table$pooled_own <- NA_real_
  # The third part stands on its own flags here: the surgery table's switch
  # is off and the countries stand without the income classes, so nothing
  # any of the section's three parts reads prints.
  out <- knit_partner_report(
    strip_wb_class(benchmark), as.list(c(
      includeAgentPerInfectionRateTable = FALSE,
      includeResistantPathogenInfectionRateTable = FALSE,
      includeOrganismResistanceRateTable = FALSE,
      includeRiskDensityRateTable = FALSE,
      includeAntibioticUtilisationTable = FALSE,
      includeSurgicalProcedureRateTable = FALSE)))
  expect_null(out$message)
  text <- collapse_ws(out$text)
  expect_no_match(text, "## Sources and Attributions", fixed = TRUE)
  expect_no_match(text, nhsn_entry, fixed = TRUE)
})

test_that("a stored risk table without the Access share row leaves its documents out", {
  # A dataset stored before the Access share row prints no share footnote,
  # so the programme of work and the resolution it cites stand down with it.
  # The fixture is a reference as the release v0.0.0.9008 stored it, not a
  # trimmed one (`helper-antibiotic-fixture.R`); six departments, since a
  # smaller reference is not published and its setup prints no tables.
  dataset <- antibiotic_shape_reference_stored()
  dataset$n_departments <- 6L
  text <- full_text(dataset)
  expect_no_match(text, "Thirteenth General Programme of Work", fixed = TRUE)
  expect_no_match(text, "resolution 79/2", fixed = TRUE)
  expect_match(text, "WHO AWaRe classification of antibiotics", fixed = TRUE)
  expect_match(text, "WHO ATC/DDD index", fixed = TRUE)
})

test_that("the Partner Report's ATC entry follows its own switch under the Access share's off", {
  # Exchanging the two switches in the Partner setup leaves the ATC entry
  # with the risk table and the Access share documents with the utilization
  # table; this render asks for the two answers apart.
  off <- knit_partner_report(
    withheld_base()$benchmark, as.list(c(includeRiskDensityRateTable = FALSE)))
  expect_null(off$message)
  text <- collapse_ws(off$text)
  expect_match(text, "WHO ATC/DDD index", fixed = TRUE)
  expect_no_match(text, "Thirteenth General Programme of Work", fixed = TRUE)
  expect_no_match(text, "resolution 79/2", fixed = TRUE)
})

test_that("the Partner Report leaves the Access share documents out with the earlier shape", {
  # The fixture is the real merge result for a department earlier than the
  # network (`helper-antibiotic-fixture.R`): its own antibiotic figures hold
  # the earlier shape and the reference columns are refused, so this is what
  # such a report reads, not a trimmed table. The utilization table of its
  # own substance-days keeps the ATC entry; the share footnote and its two
  # documents are nowhere in this shape.
  out <- knit_partner_report(antibiotic_shape_benchmark_earlier())
  expect_null(out$message)
  text <- collapse_ws(out$text)
  expect_no_match(text, "Thirteenth General Programme of Work", fixed = TRUE)
  expect_no_match(text, "resolution 79/2", fixed = TRUE)
  expect_match(text, "WHO ATC/DDD index", fixed = TRUE)
})

# ── The third part: ICHI and the income groups ───────────────────
#
# The third part of the section names the two sources the reports draw on
# outside the infectious-agent and antibiotic classifications: WHO's ICHI,
# whose code the surgical-procedure table's footnote names, and the World
# Bank income groups, which the title page groups the countries by. Each
# entry stands where its own material prints and nowhere else.

test_that("a full edition prints the third part with both entries", {
  # A control pin beside the test that empties the section: the full
  # edition prints the surgery table with its footnote and groups the
  # countries by class, so both entries stand under their own heading.
  text <- full_text(withheld_base()$ref)
  expect_match(text, third_part_heading, fixed = TRUE)
  expect_match(text, ichi_name, fixed = TRUE)
  expect_match(text, ichi_licence_sentence, fixed = TRUE)
  expect_match(text, world_bank_name, fixed = TRUE)
})

test_that("the ICHI entry leaves with the surgery table's switch", {
  text <- full_text(withheld_base()$ref, params = list(
    includeSurgicalProcedureRateTable = FALSE))
  expect_no_match(text, ichi_name, fixed = TRUE)
  expect_match(text, third_part_heading, fixed = TRUE)
  expect_match(text, world_bank_name, fixed = TRUE)
})

test_that("a withheld surgery table keeps the ICHI entry out", {
  # The footnote of a wholly withheld table prints no code, as the
  # utilization table above shows for its own entry.
  dataset <- withheld_marked_reference(
    withheld_base(), list(list(table = "surgery_rate_table")))
  text <- full_text(dataset)
  expect_no_match(text, ichi_name, fixed = TRUE)
  expect_match(text, third_part_heading, fixed = TRUE)
  expect_match(text, world_bank_name, fixed = TRUE)
})

test_that("a dataset without the income classes keeps the World Bank entry out", {
  text <- full_text(strip_wb_class(withheld_base()$ref))
  expect_no_match(text, world_bank_name, fixed = TRUE)
  expect_match(text, third_part_heading, fixed = TRUE)
  expect_match(text, ichi_name, fixed = TRUE)
})

test_that("a dataset with empty countries keeps the World Bank entry out", {
  # A stored list without a single country row can carry the class column
  # (neoipcr's filter leaves the schema behind) yet groups nothing: the
  # title page says it has no countries, and the entry follows that read,
  # which `format_countries()` takes before the column.
  dataset <- withheld_base()$ref
  dataset$metadata$countries <- dataset$metadata$countries[0, ]
  text <- full_text(dataset)
  expect_no_match(text, world_bank_name, fixed = TRUE)
  expect_match(text, ichi_name, fixed = TRUE)
})

test_that("a dataset whose countries have no known class keeps the World Bank entry out", {
  # A metadata import without the class groups leaves the column with missing
  # values alone, and the title page then says "Not available." in place of a
  # group's name.
  dataset <- withheld_base()$ref
  dataset$metadata$countries$wb_class <- NA_character_
  text <- full_text(dataset)
  expect_no_match(text, world_bank_name, fixed = TRUE)
  expect_match(text, ichi_name, fixed = TRUE)
})

test_that("the section and its cover note stand on either entry of the third part alone", {
  # Every switch-backed table off but the one of the entry in question: the two
  # halves leave, and the section, its heading, and the cover's note stand on
  # the one entry.
  only_ichi <- full_text(strip_wb_class(withheld_base()$ref), params = halves_off)
  only_world_bank <- full_text(
    withheld_base()$ref,
    params = c(halves_off, includeSurgicalProcedureRateTable = FALSE))
  for (text in c(only_ichi, only_world_bank)) {
    expect_match(text, "## Sources and Attributions", fixed = TRUE)
    expect_match(text, cover_note, fixed = TRUE)
    expect_match(text, third_part_heading, fixed = TRUE)
    expect_no_match(text, "### Sources of the Infectious-Agent Classification",
                    fixed = TRUE)
    expect_no_match(text, "### Sources of the Antibiotic Classification",
                    fixed = TRUE)
  }
  expect_match(only_ichi, ichi_name, fixed = TRUE)
  expect_no_match(only_ichi, world_bank_name, fixed = TRUE)
  expect_match(only_world_bank, world_bank_name, fixed = TRUE)
  expect_no_match(only_world_bank, ichi_name, fixed = TRUE)
})

test_that("the Partner Report prints the third part by default", {
  out <- knit_partner_report(withheld_base()$benchmark)
  expect_null(out$message)
  text <- collapse_ws(out$text)
  expect_match(text, third_part_heading, fixed = TRUE)
  expect_match(text, ichi_name, fixed = TRUE)
  expect_match(text, world_bank_name, fixed = TRUE)
})

test_that("the Partner Report's ICHI entry leaves without the department's operations", {
  # A department with no operation of its own reads "No data." in the
  # table's place, and its footnote's code is nowhere in the report.
  out <- knit_partner_report(
    with_own_counts_at_zero("surgery_rate_table",
                            count = "n_patients_operated_own"))
  expect_null(out$message)
  text <- collapse_ws(out$text)
  expect_no_match(text, ichi_name, fixed = TRUE)
  expect_match(text, third_part_heading, fixed = TRUE)
  expect_match(text, world_bank_name, fixed = TRUE)
})

test_that("the Partner Report keeps the World Bank entry out with the classes gone", {
  out <- knit_partner_report(strip_wb_class(withheld_base()$benchmark))
  expect_null(out$message)
  text <- collapse_ws(out$text)
  expect_no_match(text, world_bank_name, fixed = TRUE)
  expect_match(text, third_part_heading, fixed = TRUE)
  expect_match(text, ichi_name, fixed = TRUE)
})

test_that("the Partner Report's World Bank entry stands on one side's classes alone", {
  # The title page groups the department's own countries and the reference's,
  # so either list that names a group keeps the entry.
  for (strip in list(strip_own_wb_class, strip_ref_wb_class)) {
    out <- knit_partner_report(strip(withheld_base()$benchmark))
    expect_null(out$message)
    expect_match(collapse_ws(out$text), world_bank_name, fixed = TRUE)
  }
})

test_that("the Partner Report's section stands on either entry of the third part alone", {
  texts <- list(
    ichi = list(strip_wb_class(withheld_base()$benchmark), halves_off),
    world_bank = list(
      withheld_base()$benchmark,
      c(halves_off, includeSurgicalProcedureRateTable = FALSE)))
  for (entry in names(texts)) {
    out <- knit_partner_report(texts[[entry]][[1L]], texts[[entry]][[2L]])
    expect_null(out$message)
    text <- collapse_ws(out$text)
    expect_match(text, "## Sources and Attributions", fixed = TRUE, info = entry)
    expect_match(text, third_part_heading, fixed = TRUE, info = entry)
    expect_identical(grepl(ichi_name, text, fixed = TRUE), entry == "ichi",
                     info = entry)
    expect_identical(grepl(world_bank_name, text, fixed = TRUE),
                     entry == "world_bank", info = entry)
  }
})
