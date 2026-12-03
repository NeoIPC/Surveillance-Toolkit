# The Methods section, the sections' introduction texts, and the Partner
# Report's contrast sentence define the infectious-agent measures in prose.
# The engine's measures differ from the ones a dataset stored before the
# engine describes — the resistant-pathogen rate per 1000 patient-days, the
# resistance rate over the infections with a result for the infectious agent
# of the row, the positive share over the tested infections — so each text
# has an `_engine` variant, and both reports compute shape checks in their
# `_setup.qmd`, before the files printing the texts are included, that say
# which variant to print. These tests pin the shape checks against fixtures
# of both shapes, the sentences built from them, and the choice each prose
# file makes from the flags.

collapse_ws <- function(x) {
  gsub("[[:space:]]+", " ", paste(x, collapse = " "))
}

# The tables the three prose measures rest on, in the engine's shape and in
# the shape a dataset stored before the engine carries. The names are the
# slots the tables pick by default — the groups version of each table.
engine_tables <- function() {
  list(
    abr_infection_rate_table = fixture_abr_infection_rate_groups(),
    infectious_agent_resistance_rate_table = fixture_resistance_own(),
    infectious_agent_detection_rate_per_inf_type_table = fixture_detection_own())
}

legacy_tables <- function() {
  list(
    organism_resistance_rate_table = fixture_resistance_old(),
    infectious_agent_detection_rate_per_inf_type_table = fixture_detection_old())
}

# The three shape flags of one report, read through the harness and
# evaluated in the global environment over `data_name` bound to `tables`.
read_shape_flags <- function(report, data_name, tables) {
  assign(data_name, tables, envir = globalenv())
  for (flag in c("abr_rate_engine", "organism_rate_engine",
                 "detection_rate_engine")) {
    setup_definition(report, flag)
  }
}

test_that("the Partner Report's shape checks tell the engine's tables", {
  local((function() {
    leaked <- c("abr_rate_engine", "organism_rate_engine",
                "detection_rate_engine", "benchmark_data",
                "infectious_agent_rows")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    infectious_agent_rows <<- "groups"
    read_shape_flags("Partner-Report", "benchmark_data", engine_tables())
    expect_true(abr_rate_engine)
    expect_true(organism_rate_engine)
    expect_true(detection_rate_engine)
    rm(list = leaked[1:3], envir = globalenv())
    read_shape_flags("Partner-Report", "benchmark_data", legacy_tables())
    expect_false(abr_rate_engine)
    expect_false(organism_rate_engine)
    expect_false(detection_rate_engine)
  })())
})

test_that("the Reference Report's shape checks tell the engine's tables", {
  local((function() {
    leaked <- c("abr_rate_engine", "organism_rate_engine",
                "detection_rate_engine", "reference_data",
                "infectious_agent_rows")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    infectious_agent_rows <<- "groups"
    engine <- engine_tables()
    engine$infectious_agent_detection_rate_per_inf_type_table <-
      fixture_detection_ref()
    read_shape_flags("Reference-Report", "reference_data", engine)
    expect_true(abr_rate_engine)
    expect_true(organism_rate_engine)
    expect_true(detection_rate_engine)
    rm(list = leaked[1:3], envir = globalenv())
    read_shape_flags("Reference-Report", "reference_data", legacy_tables())
    expect_false(abr_rate_engine)
    expect_false(organism_rate_engine)
    expect_false(detection_rate_engine)
  })())
})

test_that("the contrast sentence names the measures the tables compute", {
  local((function() {
    leaked <- c("abr_rate_engine", "organism_rate_engine",
                "abr_table_contrast", "table_note",
                "benchmark_data", "infectious_agent_rows", "params")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    infectious_agent_rows <<- "groups"
    params <<- modifyList(params,
                          list(includeResistantPathogenInfectionRateTable =
                                 TRUE))
    benchmark_data <<- engine_tables()
    setup_definition("Partner-Report", "table_note")
    setup_definition("Partner-Report", "abr_rate_engine")
    setup_definition("Partner-Report", "organism_rate_engine")
    setup_definition("Partner-Report", "abr_table_contrast")
    expect_match(collapse_ws(abr_table_contrast),
                 "reports the infections per 1000 patient-days with a resistant")
    expect_match(collapse_ws(abr_table_contrast),
                 "counts the infections with a result for the infectious agent")
    rm(list = c("abr_table_contrast", "abr_rate_engine",
                "organism_rate_engine"), envir = globalenv())
    benchmark_data <<- legacy_tables()
    setup_definition("Partner-Report", "abr_rate_engine")
    setup_definition("Partner-Report", "organism_rate_engine")
    setup_definition("Partner-Report", "abr_table_contrast")
    expect_match(collapse_ws(abr_table_contrast), "organism-level detections")
    expect_no_match(collapse_ws(abr_table_contrast), "1000 patient-days")
  })())
})

# The methods files print their text through inline R over what the setup
# left in the environment; knitting the file's own line reads the choice a
# render makes from it.
methods_text <- function(report, file) {
  src <- paste0(readLines(report_path(report, "content", file), warn = FALSE),
                collapse = "\n")
  knitr::knit(text = src, quiet = TRUE)
}

methods_files <- list(
  abr = "_methods-abr-infection.Rmd",
  organism = "_methods-organism-resistance.Rmd",
  detection = "_methods-infectious-agent-detection.Rmd")

test_that("the Partner Report prints the engine's texts on engine data", {
  local((function() {
    leaked <- c("abr_rate_engine", "organism_rate_engine",
                "detection_rate_engine", "params")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    params <<- list(includeAntibioticResistanceTestRateTable = FALSE)
    abr_rate_engine <<- TRUE
    organism_rate_engine <<- TRUE
    detection_rate_engine <<- TRUE
    expect_match(collapse_ws(methods_text("Partner-Report", methods_files$abr)),
                 "infections per 1000 patient-days with at least one")
    expect_match(collapse_ws(
      methods_text("Partner-Report", methods_files$organism)),
      "counts the infections with a result for the infectious agent")
    # The resistance rates are of the row's own infectious agent: an
    # infection with another agent's resistance may not count for the row.
    expect_match(collapse_ws(
      methods_text("Partner-Report", methods_files$organism)),
      "carbapenems in which it was recorded carbapenem-resistant")
    expect_match(
      collapse_ws(methods_text("Partner-Report", methods_files$detection)),
      "positive share measures the proportion of the tested infections")
    # The engine's table has no NEC row, and the primary sepsis/BSI share is
    # over every episode; the methods text says both.
    expect_match(
      collapse_ws(methods_text("Partner-Report", methods_files$detection)),
      "every episode, clinical sepsis included")
    expect_match(
      collapse_ws(methods_text("Partner-Report", methods_files$detection)),
      "recorded only for a secondary bloodstream infection")
    expect_no_match(
      collapse_ws(methods_text("Partner-Report", methods_files$detection)),
      "Lower detection rates for NEC")
  })())
})

test_that("the Partner Report keeps the earlier texts on pre-engine data", {
  local((function() {
    leaked <- c("abr_rate_engine", "organism_rate_engine",
                "detection_rate_engine", "params")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    params <<- list(includeAntibioticResistanceTestRateTable = FALSE)
    abr_rate_engine <<- FALSE
    organism_rate_engine <<- FALSE
    detection_rate_engine <<- FALSE
    expect_match(collapse_ws(methods_text("Partner-Report", methods_files$abr)),
                 "rate at which detected pathogens fall")
    expect_match(collapse_ws(
      methods_text("Partner-Report", methods_files$organism)),
      "organism-level detections")
    expect_match(
      collapse_ws(methods_text("Partner-Report", methods_files$detection)),
      "proportion of infections in which at least one")
  })())
})

test_that("the Reference Report prints the engine's texts on engine data", {
  local((function() {
    leaked <- c("abr_rate_engine", "organism_rate_engine",
                "detection_rate_engine", "params")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    params <<- list(includeAntibioticResistanceTestRateTable = FALSE)
    abr_rate_engine <<- TRUE
    organism_rate_engine <<- TRUE
    detection_rate_engine <<- TRUE
    expect_match(
      collapse_ws(methods_text("Reference-Report", methods_files$abr)),
      "infections per 1000 patient-days with at least one")
    expect_match(
      collapse_ws(methods_text("Reference-Report", methods_files$organism)),
      "counts the infections with a result for the infectious agent")
    expect_match(
      collapse_ws(methods_text("Reference-Report", methods_files$organism)),
      "carbapenems in which it was recorded carbapenem-resistant")
    expect_match(
      collapse_ws(methods_text("Reference-Report", methods_files$detection)),
      "positive share measures the proportion of the tested infections")
    expect_match(
      collapse_ws(methods_text("Reference-Report", methods_files$detection)),
      "every episode, clinical sepsis included")
    expect_match(
      collapse_ws(methods_text("Reference-Report", methods_files$detection)),
      "recorded only for a secondary bloodstream infection")
    expect_no_match(
      collapse_ws(methods_text("Reference-Report", methods_files$detection)),
      "Lower detection rates for NEC")
  })())
})

test_that("the Reference Report keeps the earlier texts on pre-engine data", {
  local((function() {
    leaked <- c("abr_rate_engine", "organism_rate_engine",
                "detection_rate_engine", "params")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    params <<- list(includeAntibioticResistanceTestRateTable = FALSE)
    abr_rate_engine <<- FALSE
    organism_rate_engine <<- FALSE
    detection_rate_engine <<- FALSE
    expect_match(
      collapse_ws(methods_text("Reference-Report", methods_files$abr)),
      "rate at which detected pathogens fall")
    expect_match(
      collapse_ws(methods_text("Reference-Report", methods_files$organism)),
      "organism-level detections")
    expect_match(
      collapse_ws(methods_text("Reference-Report", methods_files$detection)),
      "proportion of infections in which at least one")
  })())
})

# The resistance table's introduction and its closing sentence both speak of
# the measure that table computes, so the setup computes them beside the
# contrast sentence, from the same shape check, and the introduction file
# only prints the results.
test_that("the introduction to the resistance table names the measure its table computes", {
  local((function() {
    leaked <- c("organism_rate_engine", "organism_resistance_intro",
                "organism_resistance_closing",
                "benchmark_data", "infectious_agent_rows", "params")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    infectious_agent_rows <<- "groups"
    benchmark_data <<- engine_tables()
    setup_definition("Partner-Report", "organism_rate_engine")
    setup_definition("Partner-Report", "organism_resistance_intro")
    setup_definition("Partner-Report", "organism_resistance_closing")
    expect_match(collapse_ws(organism_resistance_intro),
                 "percentage of the infections with a result for it")
    expect_no_match(collapse_ws(organism_resistance_intro),
                    "proportion of detections")
    # A row of the engine's table can be a group, never a species, so the
    # closing sentence names the row's agent, not a species.
    expect_match(collapse_ws(organism_resistance_closing),
                 "targeting that agent", fixed = TRUE)
    expect_no_match(collapse_ws(organism_resistance_closing), "species",
                    fixed = TRUE)
    rm(list = c("organism_resistance_intro", "organism_resistance_closing",
                "organism_rate_engine"),
       envir = globalenv())
    benchmark_data <<- legacy_tables()
    setup_definition("Partner-Report", "organism_rate_engine")
    setup_definition("Partner-Report", "organism_resistance_intro")
    setup_definition("Partner-Report", "organism_resistance_closing")
    expect_match(collapse_ws(organism_resistance_intro),
                 "proportion of detections that fall into a given")
    expect_match(collapse_ws(organism_resistance_closing),
                 "organism-specific resistance rate for a particular species",
                 fixed = TRUE)
  })())
})

# An inline R span is preserved verbatim by the translation pipeline, so the
# lead-in sentence's words may not be built inside one: the two files select
# string-resource keys and interpolate values, and no inline span — from knitr's
# `r` opener to its closing backtick — carries prose as a string literal. The
# double-quoted key in sR[["…"]] names a resource and stays; the sentence's
# words appear only as translated values.
test_that("the infectious-agent lead-ins keep their words out of inline R", {
  lead_in_files <- list(
    partner = report_path("Partner-Report", "content/_infectious-agents.Rmd"),
    reference = report_path("Reference-Report", "content/_infectious_agents.Rmd"))
  for (path in lead_in_files) {
    text <- paste(readLines(path, warn = FALSE), collapse = "\n")
    expect_no_match(text, "`r [^`]*'")
  }
})

# The infectious-agent sections quote the overall figure of all infections
# with at least one agent recorded. The engine's testing table defines its
# share over the tested infections and has no row of all the types, so the
# figure on engine data is named as a share, not as the rate that table
# lacks, and the Reference Report cites no table for it.
section_files <- list(
  reference = "_infectious_agents.Rmd",
  partner = "_infectious-agents.Rmd")

test_that("the Reference section names the figure as a share where the engine's table holds", {
  local((function() {
    leaked <- c("dR", "detection_rate_engine", "params")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    params <<- list(includeInfectiousAgentDetectionRateTable = TRUE,
                    includeAgentPerInfectionRateTable = TRUE)
    dR <<- list(numberOfInfectiousAgents = 42L,
                numberOfInfectionsWithAgent = 100L,
                overallNumberOfInfections = 250L,
                infectiousAgentDetectionRate = 40.0,
                refAgentPerInfTable = " (@tbl-agent-per-infection-rate)",
                refDetectionTable = " (@tbl-infectious-agent-detection-rate)")
    detection_rate_engine <<- FALSE
    out <- methods_text("Reference-Report", section_files$reference)
    detection_rate_engine <<- TRUE
    engine_out <- methods_text("Reference-Report", section_files$reference)
    detection_rate_engine <<- FALSE
    expect_match(collapse_ws(out), "Infectious Agent Detection Rate")
    expect_match(collapse_ws(out),
                 "infections (@tbl-infectious-agent-detection-rate)",
                 fixed = TRUE)
    expect_no_match(collapse_ws(engine_out),
                    "Infectious Agent Detection Rate")
    expect_match(collapse_ws(engine_out), "40", fixed = TRUE)
    expect_match(collapse_ws(engine_out),
                 "share of all infections with at least one infectious agent")
    expect_no_match(collapse_ws(engine_out),
                    "infections (@tbl-infectious-agent-detection-rate)",
                    fixed = TRUE)
    # The agent-per-infection citation is the other sentence's and stands.
    expect_match(collapse_ws(engine_out), "@tbl-agent-per-infection-rate",
                 fixed = TRUE)
  })())
})

test_that("the Partner section names the figure as a share where the engine's table holds", {
  local((function() {
    leaked <- c("dR", "detection_rate_engine", "params")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    dR <<- list(own = list(numberOfInfectiousAgents = 42L,
                           numberOfInfectionsWithAgent = 100L,
                           overallNumberOfInfections = 250L,
                           infectiousAgentDetectionRate = 40.0))
    detection_rate_engine <<- FALSE
    out <- methods_text("Partner-Report", section_files$partner)
    detection_rate_engine <<- TRUE
    engine_out <- methods_text("Partner-Report", section_files$partner)
    detection_rate_engine <<- FALSE
    expect_match(collapse_ws(out), "infectious agent detection rate")
    expect_no_match(collapse_ws(engine_out), "infectious agent detection rate")
    expect_match(collapse_ws(engine_out), "40", fixed = TRUE)
    expect_match(
      collapse_ws(engine_out),
      "so the share of all infections with at least one infectious agent recorded is")
    expect_no_match(collapse_ws(engine_out), "are the share", fixed = TRUE)
  })())
})

# The engine's per-agent table counts the rows over the confirmed infections
# with a listed infectious agent — the Total alone is over every confirmed
# infection, as its own note of the agents that count there only says. The
# formula's denominator, the type columns' note, and the Partner column's
# note all name the two denominators apart.
test_that("the per-agent table's texts keep the rows' denominator apart from the Total's", {
  local((function() {
    leaked <- c("params")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    section <- sR$`tbl-agent-per-infection-rate`
    for (key in c("rate_denominator_engine", "type_share_footnote",
                  "rate_footnote_engine")) {
      text <- collapse_ws(section[[key]])
      expect_match(text,
                   "other than Unidentifiable, Not listed, or a code")
      expect_match(text, "Total")
    }
  })())
})
