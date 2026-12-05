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
    infectious_agent_detection_rate_per_inf_type_table = fixture_detection_own(),
    infectious_agent_detection_rate_per_agent_table =
      fixture_agent_per_infection_groups())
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
                 "detection_rate_engine", "agent_per_infection_engine")) {
    setup_definition(report, flag)
  }
}

test_that("the Partner Report's shape checks tell the engine's tables", {
  local((function() {
    leaked <- c("abr_rate_engine", "organism_rate_engine",
                "detection_rate_engine", "agent_per_infection_engine",
                "benchmark_data", "infectious_agent_rows")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    infectious_agent_rows <<- "groups"
    read_shape_flags("Partner-Report", "benchmark_data", engine_tables())
    expect_true(abr_rate_engine)
    expect_true(organism_rate_engine)
    expect_true(detection_rate_engine)
    expect_true(agent_per_infection_engine)
    rm(list = leaked[1:4], envir = globalenv())
    read_shape_flags("Partner-Report", "benchmark_data", legacy_tables())
    expect_false(abr_rate_engine)
    expect_false(organism_rate_engine)
    expect_false(detection_rate_engine)
    expect_false(agent_per_infection_engine)
  })())
})

test_that("the Reference Report's shape checks tell the engine's tables", {
  local((function() {
    leaked <- c("abr_rate_engine", "organism_rate_engine",
                "detection_rate_engine", "agent_per_infection_engine",
                "reference_data", "infectious_agent_rows")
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
    expect_true(agent_per_infection_engine)
    rm(list = leaked[1:4], envir = globalenv())
    read_shape_flags("Reference-Report", "reference_data", legacy_tables())
    expect_false(abr_rate_engine)
    expect_false(organism_rate_engine)
    expect_false(detection_rate_engine)
    expect_false(agent_per_infection_engine)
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
# opening's words may not be built inside one: the two files select
# string-resource keys and interpolate values, and no inline span — from knitr's
# `r` opener to its closing backtick — carries prose as a string literal. The
# double-quoted key in sR[["…"]] names a resource and stays; the openings'
# words appear only as translated values.
test_that("the infectious-agent openings keep their words out of inline R", {
  opening_files <- list(
    partner = report_path("Partner-Report", "content/_infectious-agents.Rmd"),
    reference = report_path("Reference-Report", "content/_infectious_agents.Rmd"))
  for (path in opening_files) {
    text <- paste(readLines(path, warn = FALSE), collapse = "\n")
    expect_no_match(text, "`r [^`]*'")
  }
})

# The Reference Report's overview paragraph states the measures' denominators
# for the whole report, and the Partner Report introduces its testing table
# with the measures that table computes. On engine data both say otherwise:
# the detection figures are positive shares over the tested infections, the
# resistant-agent rate runs per 1000 patient-days, and the testing table
# gives no agent-specific frequency at all. Each text therefore has an
# `_engine` variant selected on the shape flags.
test_that("the Reference introduction states the denominators the data's tables compute", {
  local((function() {
    leaked <- c("detection_rate_engine", "abr_rate_engine")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    detection_rate_engine <<- FALSE
    abr_rate_engine <<- FALSE
    out <- methods_text("Reference-Report", "_introduction.Rmd")
    detection_rate_engine <<- TRUE
    abr_rate_engine <<- TRUE
    engine_out <- methods_text("Reference-Report", "_introduction.Rmd")
    expect_match(collapse_ws(out),
                 "per infections in which a pathogen was detected")
    expect_match(collapse_ws(engine_out),
                 "share of the tested infections whose test recorded at least one infectious agent")
    expect_match(collapse_ws(engine_out), "per 1000 patient-days")
    expect_no_match(collapse_ws(engine_out),
                    "in which a pathogen was detected")
    # The paragraph's other denominators stand on both shapes.
    expect_match(collapse_ws(engine_out), "per patient days")
    expect_match(collapse_ws(engine_out), "per patients")
    # The engine's sentence names the testing measure by its engine name.
    expect_match(collapse_ws(engine_out),
                 "the positive share: the share of the tested infections")
    # The engine's sentence waits for both tables: where only the testing
    # table is the engine's, the ABR table still counts per detected
    # infections and the overview names that denominator.
    detection_rate_engine <<- TRUE
    abr_rate_engine <<- FALSE
    mixed_out <- methods_text("Reference-Report", "_introduction.Rmd")
    expect_match(collapse_ws(mixed_out),
                 "per infections in which a pathogen was detected")
  })())
})

test_that("the Partner testing-table introduction names the measures its table holds", {
  local((function() {
    leaked <- c("detection_rate_engine")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    detection_rate_engine <<- FALSE
    out <- methods_text("Partner-Report",
                        "_tbl-intro-infectious-agent-detection.Rmd")
    detection_rate_engine <<- TRUE
    engine_out <- methods_text("Partner-Report",
                               "_tbl-intro-infectious-agent-detection.Rmd")
    expect_match(collapse_ws(out),
                 "how frequently specific infectious agents are identified")
    expect_match(collapse_ws(engine_out),
                 "the share of that type's infections that were tested")
    expect_match(collapse_ws(engine_out),
                 "positive share of those tested infections")
    expect_no_match(collapse_ws(engine_out),
                    "how frequently specific infectious agents")
    expect_no_match(collapse_ws(engine_out), "pathogen profile")
    # The cross-reference anchor stands in the engine's text too.
    expect_match(collapse_ws(engine_out), "@tbl-infectious-agent-detection-rate",
                 fixed = TRUE)
    # The text promises no reference figures: the setup builds a benchmark
    # from the department's own data alone, and the table then drops the
    # reference's columns.
    expect_no_match(collapse_ws(engine_out), "reference")
  })())
})

test_that("the per-agent methods paragraph names the engine's row and Total denominators", {
  for (report in c("Partner-Report", "Reference-Report")) {
    local((function() {
      leaked <- c("agent_per_infection_engine")
      on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
      install_render_setup(report, "none")
      agent_per_infection_engine <<- FALSE
      out <- methods_text(report, "_methods-agent-per-infection.Rmd")
      agent_per_infection_engine <<- TRUE
      engine_out <- methods_text(report, "_methods-agent-per-infection.Rmd")
      expect_match(collapse_ws(out),
                   "relative to the number of infections in which any infectious agent was identified")
      expect_match(collapse_ws(engine_out),
                   "other than Unidentifiable, Not listed, or a code the released list lacks")
      expect_match(collapse_ws(engine_out),
                   "every microbiologically confirmed infection")
      # A row other than the Total is a share and cannot pass 100%; only
      # the Total, agents per 100 confirmed infections, can.
      expect_match(collapse_ws(engine_out),
                   "Only the Total can exceed 100%, where infections are polymicrobial")
      expect_no_match(collapse_ws(engine_out),
                      "Values above 100% are expected")
      expect_no_match(collapse_ws(engine_out),
                      "relative to the number of infections in which any infectious agent")
    })())
  }
})

# The callouts the outlier framework prints beneath the testing table speak
# of the measure that table computes: the Infectious Agent Detection Rate on
# pre-engine data, the positive share on the engine's.
test_that("the outlier callout under the testing table names the engine's measure", {
  local((function() {
    leaked <- c("detection_rate_engine", "coarse_state", "interp",
                "interpret_agent_detection_per_inf_type")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    setup_definition("Partner-Report", "coarse_state")
    setup_definition("Partner-Report", "interp")
    setup_definition("Partner-Report", "interpret_agent_detection_per_inf_type")
    state_map <- c(bsi = "above_q3", hap = "above_q3")
    detection_rate_engine <<- FALSE
    expect_match(
      collapse_ws(interpret_agent_detection_per_inf_type(state_map, sR)),
      "Shares of infections with an infectious agent recorded are above the reference range")
    detection_rate_engine <<- TRUE
    expect_match(
      collapse_ws(interpret_agent_detection_per_inf_type(state_map, sR)),
      "Positive shares are above the reference range")
    state_map <- c(bsi = "below_q1", hap = "below_q1")
    expect_match(
      collapse_ws(interpret_agent_detection_per_inf_type(state_map, sR)),
      "Positive shares are below the reference range")
    state_map <- c(bsi = "above_q3", hap = "below_q1")
    mixed <- collapse_ws(interpret_agent_detection_per_inf_type(state_map, sR))
    expect_match(mixed,
                 "Higher positive shares may reflect thorough microbiological workup practices")
    expect_match(mixed,
                 "Lower positive shares may reflect differences in microbiological sampling practices")
    detection_rate_engine <<- FALSE
    legacy_mixed <- collapse_ws(
      interpret_agent_detection_per_inf_type(state_map, sR))
    expect_match(legacy_mixed,
                 "Higher shares of infections with an infectious agent recorded may reflect")
    expect_match(legacy_mixed,
                 "Lower shares of infections with an infectious agent recorded may reflect")
  })())
})

# The openings give the recorded agents and the confirmed infections they
# stand in, with the per-type shares beside them. The opening is selected by
# `infectious_agents_opening()` to agree with its counts, and neither content
# file branches the opening on whether the dataset came from the
# classification engine, so the opening renders identically on both flag
# settings; where the counts themselves come from on each table shape is the
# setups' read, pinned by the ReworkInfectionReads gate. The pooled
# sentences that stood before the opening return on neither shape.
section_files <- list(
  reference = "_infectious_agents.Rmd",
  partner = "_infectious-agents.Rmd")

test_that("the Reference opening renders its counts and clauses on both shapes", {
  local((function() {
    leaked <- c("dR", "detection_rate_engine", "params", "reference_data",
                "ref_counts", "show_section_infectious",
                "show_infectious_opening", "infectious_agents_recorded",
                "agents_invariant_holds")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    params <<- list(includeIntroductionTexts = TRUE,
                    includeAgentPerInfectionRateTable = TRUE)
    reference_data <<- list(metadata = list(neoipcr_version = "0.0.0.9009"))
    setup_definition("Reference-Report", "agents_invariant_holds")
    ref_counts <<- list(n_infectious_agents = 120L,
                        n_infections_with_agent = 100L)
    show_section_infectious <<- TRUE
    dR <<- list(numberOfInfectiousAgents = "120",
                numberOfInfectionsWithAgent = "100",
                agentTypeClauses = paste0(
                  "Of the 100 bloodstream infections, 95 (95.0%) were tested ",
                  "microbiologically; of these, 40 (42.1%) had an infectious ",
                  "agent recorded (@tbl-infectious-agent-detection-rate)."))
    setup_definition("Reference-Report", "show_infectious_opening")
    setup_definition("Reference-Report", "infectious_agents_recorded")
    expect_true(show_infectious_opening)
    detection_rate_engine <<- FALSE
    out <- collapse_ws(methods_text("Reference-Report", section_files$reference))
    detection_rate_engine <<- TRUE
    engine_out <- collapse_ws(
      methods_text("Reference-Report", section_files$reference))
    # Neither content file branches the opening on the engine flag.
    expect_identical(out, engine_out)
    expect_match(
      out,
      "In total, 120 infectious agents were recorded in 100 microbiologically ",
      fixed = TRUE)
    expect_match(
      out, "confirmed infections, in the primary infection or a secondary ",
      fixed = TRUE)
    expect_match(
      out, "bloodstream infection following it.", fixed = TRUE)
    # The opening passes the clauses through unchanged, closing table
    # reference included; the setup's own wiring of that tail is pinned
    # textually by the ReworkInfectionReads gate.
    expect_match(
      out, "had an infectious agent recorded (@tbl-infectious-agent-detection-rate).",
      fixed = TRUE)
    # The pooled sentences that stood before are gone from both shapes.
    expect_no_match(out, "share of all infections with at least one infectious agent")
    expect_no_match(out, "out of")
    expect_no_match(out, "Infectious Agent Detection Rate")
  })())
})

test_that("the Partner opening renders its counts and clauses on both shapes", {
  local((function() {
    leaked <- c("dR", "detection_rate_engine", "params", "benchmark_data",
                "own_counts", "show_section_infectious",
                "show_infectious_opening", "infectious_agents_recorded",
                "agents_invariant_holds")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    params <<- list(includeIntroductionTexts = TRUE,
                    includeAgentPerInfectionRateTable = TRUE)
    benchmark_data <<- list(
      metadata = list(own = list(neoipcr_version = "0.0.0.9009")))
    setup_definition("Partner-Report", "agents_invariant_holds")
    own_counts <<- list(n_infectious_agents = 120L,
                        n_infections_with_agent = 100L)
    show_section_infectious <<- TRUE
    dR <<- list(own = list(
      numberOfInfectiousAgents = "120",
      numberOfInfectionsWithAgent = "100",
      agentTypeClauses = paste0(
        "Of the 10 bloodstream infections, 9 (90.0%) were tested ",
        "microbiologically; of these, 4 (44.4%) had an infectious agent ",
        "recorded.")))
    setup_definition("Partner-Report", "show_infectious_opening")
    setup_definition("Partner-Report", "infectious_agents_recorded")
    expect_true(show_infectious_opening)
    detection_rate_engine <<- FALSE
    out <- collapse_ws(methods_text("Partner-Report", section_files$partner))
    detection_rate_engine <<- TRUE
    engine_out <- collapse_ws(
      methods_text("Partner-Report", section_files$partner))
    # Neither content file branches the opening on the engine flag.
    expect_identical(out, engine_out)
    expect_match(
      out,
      "In your department, 120 infectious agents were recorded in 100 ",
      fixed = TRUE)
    expect_match(
      out, "microbiologically confirmed infections, in the primary infection ",
      fixed = TRUE)
    expect_match(
      out, "or a secondary bloodstream infection following it.", fixed = TRUE)
    expect_match(
      out, "had an infectious agent recorded.", fixed = TRUE)
    # The pooled sentences that stood before are gone from both shapes.
    expect_no_match(out, "share of all infections with at least one infectious agent")
    expect_no_match(out, "out of")
    expect_no_match(out, "infectious agent detection rate")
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
