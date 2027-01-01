# The closing "Sources and Attributions" section as the whole Partner Report
# shows it, like test-sources-section-render.R for the Reference Report.
#
# A department's own figures print whatever the reference withholds, and a
# table in which the department has nothing to count prints that there are no
# data in its place.
with_own_counts_at_zero <- function(slots, count = "n_own",
                                    benchmark = withheld_base("rare")$benchmark) {
  for (slot in intersect(slots, names(benchmark))) {
    benchmark[[slot]][[count]][] <- 0L
  }
  benchmark
}
all_agents <- lapply(no_agents, `!`)
partner_agent_slots <- c(
  "infectious_agent_detection_rate_per_agent_ontology_table",
  "infectious_agent_detection_rate_per_agent_table",
  "abr_infection_rate_ontology_table", "abr_infection_rate_table",
  "infectious_agent_resistance_rate_ontology_table",
  "infectious_agent_resistance_rate_table")

test_that("a Partner Report names each source with the tables that use it", {
  places <- section_places(knit_partner_report(
    withheld_base("rare")$benchmark, all_agents))
  # The department found a fungus that the reference gives no row, so its table
  # prints the name, and MycoBank stands here though not in the reference's report.
  expect_identical(
    places, c(kinds_place, groups_place(), bacteria_place(),
              list(mycobank = "infectious-agent-species"), antibiotic_places,
              other_places))
})

test_that("a Partner Report names none of the sources of names by default", {
  places <- section_places(knit_partner_report(withheld_base("rare")$benchmark))
  expect_true(all(c("nhsn", "neoipc_list", "ecdc", "aware", "atc", "ichi",
                    "world_bank") %in% names(places)))
  expect_length(intersect(names(places), c("lpsn", "lorn", "mycobank", "ictv")), 0L)
})

test_that("a department without an infectious agent leaves their sources out", {
  report <- knit_partner_report(
    with_own_counts_at_zero(partner_agent_slots), all_agents)
  expect_match(collapse_ws(report$text), "No data.", fixed = TRUE)
  expect_identical(section_places(report),
                   c(kinds_place, antibiotic_places, other_places))
})

test_that("a resistance table stored under its earlier name keeps its sources", {
  # NEOIPC-PERMANENT(dataset-format): see the slot lists in the Partner
  # Report's `_setup.qmd`.
  benchmark <- withheld_base()$benchmark
  benchmark$organism_resistance_rate_table <-
    benchmark$infectious_agent_resistance_rate_table
  benchmark$infectious_agent_resistance_rate_table <- NULL
  benchmark$infectious_agent_resistance_rate_ontology_table <- NULL
  params <- utils::modifyList(
    no_agents, list(includeOrganismResistanceRateTable = TRUE))
  places <- section_places(knit_partner_report(
    benchmark, c(params, no_incidence, no_antibiotics, no_surgery)))
  expect_identical(places, c(groups_place("organism-resistance-rate"),
                             other_places["world_bank"]))
})

test_that("a department without antibiotics names no ATC group", {
  benchmark <- with_own_counts_at_zero("antibiotic_utilization_table")
  benchmark$antibiotic_utilization_table$pooled_own[] <- 0
  report <- knit_partner_report(
    benchmark, c(no_agents, list(includeOutlierInterpretation = TRUE)))
  # The table of risk and protective factors still prints the categories of
  # the AWaRe classification, as shares of 0.
  expect_identical(
    section_places(report),
    c(kinds_place, list(aware = "risk-density-rates"), other_places))
  # The comparison beneath the table would name the groups of the reference
  # that the department did not use.
  text <- collapse_ws(report$text)
  rows <- benchmark$antibiotic_utilization_table
  groups <- rows$display_name[rows$row_type == "atc5"]
  expect_gt(length(groups), 0L)
  for (group in groups) expect_no_match(text, group, fixed = TRUE, info = group)
})

test_that("a department without a day of any factor prints no category there", {
  places <- section_places(knit_partner_report(
    with_own_counts_at_zero("usage_density_rate_table", count = "days_own"),
    no_agents))
  expect_identical(places$aware, "antibiotic-utilization")
})

# The Partner incidence table prints where the department has a rate or a count.
# One without patient-days has no infection to count either, as a rule, and then
# the table stays away.
test_that("a department without patient-days prints no kinds of sepsis/BSI", {
  benchmark <- with_own_counts_at_zero("incidence_density_rate_table",
                                       benchmark = withheld_base()$benchmark)
  benchmark$incidence_density_rate_table$pooled_own <- NA_real_
  report <- knit_partner_report(
    strip_wb_class(benchmark), c(no_agents, no_antibiotics, no_surgery))
  expect_null(section_places(report))
})

test_that("a department earlier than the network names the sources of its tables", {
  # The fixture is the real merge result for a department earlier than the
  # network (`helper-antibiotic-fixture.R`): its own antibiotic figures hold
  # the earlier shape and the reference columns are refused.
  places <- section_places(knit_partner_report(antibiotic_shape_benchmark_earlier()))
  expect_identical(places$atc, "antibiotic-utilization")
})

test_that("the Partner Report's other sources follow the department's operations and
           the countries of either side", {
  bare <- c(no_agents, no_antibiotics, no_incidence)
  base <- withheld_base()$benchmark
  places <- function(benchmark, params = bare) {
    section_places(knit_partner_report(benchmark, params))
  }
  expect_identical(
    places(with_own_counts_at_zero("surgery_rate_table",
                                   count = "n_patients_operated_own",
                                   benchmark = base)),
    other_places["world_bank"])
  expect_identical(places(strip_wb_class(base)), other_places["ichi"])
  # The title page groups the department's own countries and the reference's.
  for (side in c("own", "ref")) {
    expect_identical(places(strip_wb_class(base, side), c(bare, no_surgery)),
                     other_places["world_bank"], info = side)
  }
})
