# The Methods section, the sections' introduction texts, and the Partner
# Report's contrast sentence define the infectious-agent measures in prose.
# The engine's measures differ from the ones a dataset stored before the
# engine describes — the resistant-infectious-agent rate per 1000 patient-days, the
# resistance rate over the infections with a result for the infectious agent
# of the row, the positive share over the tested infections — so each text
# has an `_engine` variant, and both reports compute shape checks in their
# `_setup.qmd`, before the files printing the texts are included, that say
# which variant to print. These tests pin the shape checks against fixtures
# of both shapes, the sentences built from them, and the choice each prose
# file makes from the flags.

# The three prose measures the sections rest on, the tables behind them in
# the engine's shape and in the shape a dataset stored before the engine
# carries — and the two helpers the prose is read with (`collapse_ws` and
# `methods_text`) stand in `helper-report-render.R`, where the withheld-render
# tests read the same files.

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
# The Reference Report's checks ask the slot lists its `_setup.qmd` names
# above them — the same lists its tables' reads and its sources-section
# flags answer to — so the lists are evaluated before the checks; the
# Partner Report inlines its slots, where no name stands to be read.
read_shape_flags <- function(report, data_name, tables) {
  assign(data_name, tables, envir = globalenv())
  for (slots in c("abr_rate_slots", "infectious_agent_resistance_slots",
                  "agent_per_infection_slots")) {
    setup_definition(report, slots, optional = TRUE)
  }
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
                "abr_rate_slots", "infectious_agent_resistance_slots",
                "agent_per_infection_slots",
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

# The methods files print their text through inline R over what the setup
# left in the environment; `methods_text()` (in `helper-report-render.R`)
# knits one file's own line and so reads the choice a render makes from it.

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
      "in how many of the tested ones an infectious agent was found")
    # The primary sepsis/BSI share is over every episode, which the methods text
    # says. The engine's table has no NEC row, which a note beneath it says.
    expect_match(
      collapse_ws(methods_text("Partner-Report", methods_files$detection)),
      "every episode, clinical sepsis included")
    expect_no_match(
      collapse_ws(methods_text("Partner-Report", methods_files$detection)),
      "NEC")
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
                 "rate at which detected infectious agents fall")
    expect_match(collapse_ws(
      methods_text("Partner-Report", methods_files$organism)),
      "uses the detections of the infectious agent")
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
      "in how many of the tested ones an infectious agent was found")
    expect_match(
      collapse_ws(methods_text("Reference-Report", methods_files$detection)),
      "every episode, clinical sepsis included")
    expect_no_match(
      collapse_ws(methods_text("Reference-Report", methods_files$detection)),
      "NEC")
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
      "rate at which detected infectious agents fall")
    expect_match(
      collapse_ws(methods_text("Reference-Report", methods_files$organism)),
      "uses the detections of the infectious agent")
    expect_match(
      collapse_ws(methods_text("Reference-Report", methods_files$detection)),
      "proportion of infections in which at least one")
  })())
})

# The resistance table computes one measure for a dataset of the engine and
# another for an older one. The methods text beneath the introduction defines
# the measure at hand, so the introduction, which is one text for both, must not.
test_that("the introduction to the resistance table defines no measure", {
  introduction <- readLines(report_path(
    "Partner-Report", "content/_tbl-intro-organism-resistance.Rmd"), warn = FALSE)
  expect_match(introduction[[1]],
               "^@tbl-organism-resistance-rate presents resistance rates by infectious agent\\.")
  expect_no_match(introduction, "`r|detection|result|percentage|proportion|species")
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

# The three tables come from calculations of their own, so a dataset can hold
# one of them in the engine's shape and another in the earlier one. Each
# methods file therefore follows the flag of its own table alone, which shows
# only where the flags differ.
test_that("each methods file follows the shape of its own table", {
  local((function() {
    flags <- c(abr = "abr_rate_engine", organism = "organism_rate_engine",
               detection = "detection_rate_engine")
    engine <- c(abr = "infections per 1000 patient-days with at least one",
                organism = "counts the infections with a result for the infectious agent",
                detection = "in how many of the tested ones an infectious agent was found")
    earlier <- c(abr = "rate at which detected infectious agents fall",
                 organism = "uses the detections of the infectious agent",
                 detection = "proportion of infections in which at least one")
    on.exit(rm(list = intersect(c(flags, "params"), ls(globalenv())),
               envir = globalenv()))
    for (report in c("Partner-Report", "Reference-Report")) {
      install_render_setup(report, "none")
      params <<- list(includeAntibioticResistanceTestRateTable = FALSE)
      for (own in names(flags)) {
        for (own_is_engine in c(TRUE, FALSE)) {
          for (flag in flags) {
            assign(flag, if (flag == flags[[own]]) own_is_engine else !own_is_engine,
                   envir = globalenv())
          }
          text <- collapse_ws(methods_text(report, methods_files[[own]]))
          printed <- if (own_is_engine) engine else earlier
          other <- if (own_is_engine) earlier else engine
          expect_match(text, printed[[own]], fixed = TRUE,
                       info = paste(report, own, own_is_engine))
          expect_no_match(text, other[[own]], fixed = TRUE,
                          info = paste(report, own, own_is_engine))
        }
      }
    }
  })())
})

# The Partner Report introduces its testing table with the frequency of the
# single infectious agents where the table gives it. On engine data the table
# gives none, so the text has an `_engine` variant selected on the shape flag;
# the measures themselves stand in the paragraph after it.
test_that("the Partner testing-table introduction promises no more than its table holds", {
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
    expect_match(collapse_ws(engine_out), "the testing and positivity patterns in")
    expect_no_match(collapse_ws(engine_out),
                    "how frequently specific infectious agents")
    expect_match(collapse_ws(out), "infectious-agent profile", fixed = TRUE)
    expect_no_match(collapse_ws(engine_out), "infectious-agent profile",
                    fixed = TRUE)
    # The cross-reference anchor stands in the engine's text too.
    expect_match(collapse_ws(engine_out), "@tbl-infectious-agent-detection-rate",
                 fixed = TRUE)
    # The text promises no reference figures: the setup builds a benchmark
    # from the department's own data alone, and the table then drops the
    # reference's columns.
    expect_no_match(collapse_ws(engine_out), "reference")
  })())
})

test_that("the per-agent methods paragraph says what a row of the engine's table gives", {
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
      # The Total gives infectious agents per 100 infections, so the sentence
      # on the shares leaves it out.
      expect_match(
        collapse_ws(engine_out),
        paste("Each row below the Total gives the share of infections with an",
              "infectious agent of that row, among all infections with an",
              "identified infectious agent. The rows do not add up to 100%,",
              "since an infection can have several infectious agents, and each",
              "counts in every group it belongs to."),
        fixed = TRUE)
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
    definitions <- c("coarse_state", "interp", "is_pooled_state", "positions",
                     "speaking_of",
                     "interpret_agent_detection_per_inf_type")
    leaked <- c("detection_rate_engine", definitions)
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    for (definition in definitions)
      setup_definition("Partner-Report", definition)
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
                 "Higher positive shares may reflect which infections are tested")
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
                "show_infectious_opening", "infectious_opening_printable",
                "infectious_agents_recorded", "agents_invariant_holds")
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
    setup_definition("Reference-Report", "infectious_opening_printable")
    expect_true(infectious_opening_printable)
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
      out, "bloodstream infection following it. Of the 100 bloodstream ",
      fixed = TRUE)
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
                "show_infectious_opening", "infectious_opening_printable",
                "infectious_agents_recorded", "agents_invariant_holds")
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
    setup_definition("Partner-Report", "infectious_opening_printable")
    expect_true(infectious_opening_printable)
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

# A fallback note is half prose: what it reads between the content file's
# lead-in, the full stop that closes it, and the leading space of the Partner
# comparison stand in no value the setup assigns. Each case below drives the
# setup into the fallback state and knits the section's own file, so the
# rendered sentence — lead-in, note, hint, closing — is pinned as a reader
# meets it.
test_that("the nosocomial openings render the omission note beside the lead-in", {
  local((function() {
    leaked <- c("benchmark_data", "dR", "nosocomial_opening_printable",
                "nosocomial_overall_sentence", "nosocomial_patients_clause",
                "nosocomial_reference_comparison",
                "nosocomial_severe_infections_clause", "not_comparable_tables",
                "opening_flags_records",
                "opening_flags_records_own", "own_counts", "params",
                "reference_comparison_printable", "reference_data",
                "ref_counts", "sR", "show_nosocomial_opening",
                "show_section_nosocomial")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    params <<- list(includeIntroductionTexts = TRUE,
                    includeIncidenceDensityTable = TRUE)
    reference_data <<- list()
    ref_counts <<- list(n_patients = 10L, n_severe_infections = NA_integer_,
                        n_patients_with_severe_infection = 3L)
    dR <<- list(numberOfSevereInfections = NA_character_,
                numberOfPatients = "10",
                numberOfPatientsWithSevereInfection = "3")
    setup_definition("Reference-Report", "show_section_nosocomial")
    setup_definition("Reference-Report", "show_nosocomial_opening")
    setup_definition("Reference-Report", "opening_flags_records")
    setup_definition("Reference-Report", "nosocomial_opening_printable")
    expect_false(nosocomial_opening_printable)
    setup_definition("Reference-Report", "nosocomial_severe_infections_clause")
    setup_definition("Reference-Report", "nosocomial_patients_clause")
    setup_definition("Reference-Report", "nosocomial_overall_sentence")
    # The clause-form note reads as the sentence the lead-in opens, and the
    # opening's wrapper string closes it.
    out <- collapse_ws(methods_text("Reference-Report",
                                    "_nosocomial_infections.Rmd"))
    expect_match(
      out,
      "Overall, no figures can be given, because the dataset's counts of ",
      fixed = TRUE)
    expect_match(
      out,
      "severe infections are incomplete or inconsistent\\.\\s*$")
    # Without a finding in the validation summary the note stands bare.
    expect_no_match(out, "Validation Report")
    # The same render under a flagged dataset: the code writes the note's
    # full stop, appends the hint after it, and the opening's wrapper
    # string closes the sentence.
    reference_data <<- list(validationSummary = data.frame(
      rule_id = 7L, n_removed = 0L, n_exempted = 0L, n_warned = 2L,
      stringsAsFactors = FALSE))
    setup_definition("Reference-Report", "opening_flags_records")
    setup_definition("Reference-Report", "nosocomial_severe_infections_clause")
    setup_definition("Reference-Report", "nosocomial_overall_sentence")
    out <- collapse_ws(methods_text("Reference-Report",
                                    "_nosocomial_infections.Rmd"))
    expect_match(
      out,
      "inconsistent. A Validation Report names the records behind the ",
      fixed = TRUE)
    expect_match(
      out,
      "correcting what it reports restores these figures\\.\\s*$")
    # The Partner Report's own opening composes the same sentence under its
    # lead-in, its static prose closing the hint.
    install_render_setup("Partner-Report", "none")
    params <<- list(includeIntroductionTexts = TRUE,
                    includeIncidenceDensityTable = TRUE)
    benchmark_data <<- list(validationSummary = list(
      own = data.frame(rule_id = 7L, n_removed = 1L, n_exempted = 0L,
                       n_warned = 0L, stringsAsFactors = FALSE),
      ref = data.frame(rule_id = integer(), n_removed = integer(),
                       n_exempted = integer(), n_warned = integer(),
                       stringsAsFactors = FALSE)))
    own_counts <<- list(n_patients = 10L, n_severe_infections = NA_integer_,
                        n_patients_with_severe_infection = 3L)
    dR <<- list(own = list(numberOfSevereInfections = NA_character_,
                           numberOfPatients = "10",
                           numberOfPatientsWithSevereInfection = "3"))
    setup_definition("Partner-Report", "show_section_nosocomial")
    setup_definition("Partner-Report", "show_nosocomial_opening")
    setup_definition("Partner-Report", "opening_flags_records_own")
    setup_definition("Partner-Report", "nosocomial_opening_printable")
    expect_false(nosocomial_opening_printable)
    setup_definition("Partner-Report", "nosocomial_severe_infections_clause")
    setup_definition("Partner-Report", "nosocomial_patients_clause")
    # The render still reads the comparison's slot: without reference data
    # it stands empty, and the opening's sentence ends at the full stop.
    ref_counts <<- NULL
    setup_definition("Partner-Report", "nosocomial_reference_comparison")
    out <- collapse_ws(methods_text("Partner-Report",
                                    "_nosocomial_infections.Rmd"))
    expect_match(
      out,
      "In your department, no figures can be given, because the dataset's ",
      fixed = TRUE)
    expect_match(
      out,
      "inconsistent. A Validation Report names the records behind the ",
      fixed = TRUE)
    expect_match(
      out,
      "correcting what it reports restores these figures. The following ",
      fixed = TRUE)
    # The same opening with nothing flagged in the department's own summary
    # stands bare.
    benchmark_data <<- list(validationSummary = list(
      own = data.frame(rule_id = integer(), n_removed = integer(),
                       n_exempted = integer(), n_warned = integer(),
                       stringsAsFactors = FALSE),
      ref = data.frame(rule_id = integer(), n_removed = integer(),
                       n_exempted = integer(), n_warned = integer(),
                       stringsAsFactors = FALSE)))
    setup_definition("Partner-Report", "opening_flags_records_own")
    setup_definition("Partner-Report", "nosocomial_severe_infections_clause")
    out <- collapse_ws(methods_text("Partner-Report",
                                    "_nosocomial_infections.Rmd"))
    expect_match(
      out,
      "In your department, no figures can be given, because the dataset's ",
      fixed = TRUE)
    expect_match(
      out,
      "severe infections are incomplete or inconsistent. The following ",
      fixed = TRUE)
    expect_no_match(out, "Validation Report")
    # The comparison with the reference dataset prints the sentence-form
    # note naming the reference data, bare: a partner can build a Validation
    # Report over their own departments only, so the reference dataset's
    # findings never add the hint there — the department's own opening
    # prints its figures, and the sentence after it falls back alone.
    setup_definition("Partner-Report", "opening_flags_records_own")
    own_counts <<- list(n_patients = 10L, n_severe_infections = 5L,
                        n_patients_with_severe_infection = 3L)
    dR <<- list(own = list(numberOfSevereInfections = "5",
                           numberOfPatients = "10",
                           numberOfPatientsWithSevereInfection = "3"))
    benchmark_data <<- list(validationSummary = list(
      own = data.frame(rule_id = integer(), n_removed = integer(),
                       n_exempted = integer(), n_warned = integer(),
                       stringsAsFactors = FALSE),
      ref = data.frame(rule_id = 7L, n_removed = 0L, n_exempted = 0L,
                       n_warned = 3L, stringsAsFactors = FALSE)))
    ref_counts <<- list(n_severe_infections = NA_integer_, n_patients = 200L,
                        n_patients_with_severe_infection = 40L)
    dR$ref <<- list(numberOfSevereInfections = NA_character_,
                    numberOfPatients = "200",
                    numberOfPatientsWithSevereInfection = "40")
    setup_definition("Partner-Report", "nosocomial_opening_printable")
    expect_true(nosocomial_opening_printable)
    setup_definition("Partner-Report", "reference_comparison_printable")
    expect_false(reference_comparison_printable)
    setup_definition("Partner-Report", "nosocomial_severe_infections_clause")
    setup_definition("Partner-Report", "nosocomial_patients_clause")
    setup_definition("Partner-Report", "not_comparable_tables")
    setup_definition("Partner-Report", "nosocomial_reference_comparison")
    out <- collapse_ws(methods_text("Partner-Report",
                                    "_nosocomial_infections.Rmd"))
    expect_match(out, "5 severe infections were recorded", fixed = TRUE)
    expect_match(
      out,
      ". No figures can be given for the reference data, because its counts ",
      fixed = TRUE)
    expect_match(
      out,
      "of severe infections are incomplete or inconsistent. The following ",
      fixed = TRUE)
    expect_no_match(out, "Validation Report")
  })())
})

# The introduction list prints the dataset resources' formatted counts as
# they stand and never compares one it cannot read: a count that is not one
# printable value prints as it is, and neither the department-count heading
# nor the admissions footnote compares on such a count. The mean
# surveillance time per admission keeps its days wording only where both
# counts behind it stand at one printable number each and the admissions
# count is above zero; the Reference list prints a mean with no value as
# NA, while the Partner list prints the standing not-available wording
# where the admissions count prints exactly zero. Where a count behind the
# mean cannot be read, both lists keep the entry and print the mean as it
# stands.
test_that("the introduction list renders on a count it cannot format", {
  local((function() {
    leaked <- c("dR", "sR")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    # Knitting the content file wraps the chunk's output in the harness's
    # own markup, "## " comment prefixes and, depending on the chunk hooks
    # in effect, fence lines; the shape reader drops that markup, collapses
    # the whitespace, and reads the adjacency of the labels and the list's
    # close.
    list_shape <- function(report, file) {
      lines <- strsplit(methods_text(report, file), "\n")[[1]]
      lines <- lines[!grepl("^```", lines)]
      trimws(collapse_ws(gsub("^## ", "", lines)))
    }
    # The counts as a render carries them, through format_dataset_resources:
    # the mean reads patient-days over admissions, so an NA patients count
    # takes no value from it — the mean prints worded, and only the
    # patients count stands as NA like every other NA count.
    install_render_setup("Reference-Report", "none")
    sR$decimal_mark <<- table_decimal_mark(locale_gt)
    days_figure <- function(x) sub(".", sR$decimal_mark,
                                   format(x, digits = 2, nsmall = 1,
                                          scientific = FALSE,
                                          decimal.mark = "."),
                                   fixed = TRUE)
    dR <<- format_dataset_resources(
      list(), list(n_departments = 3L, n_patients = NA_integer_,
                   n_enrollments = 50L, n_patient_days = 300L), sR)
    out <- list_shape("Reference-Report", "_introduction-list.qmd")
    expect_match(out, paste0(term_label(sR$headerList$numberOfPatients, sR),
                             " : NA"), fixed = TRUE)
    expect_true(endsWith(out, paste0(
      term_label(sR$headerList$meanSurveillanceTime, sR), " : ",
      interpolate_translation(sR$headerList$meanSurveillanceTimeValue,
                              days = days_figure(300 / 50)))))
    expect_no_match(out, "NA days", fixed = TRUE)
    expect_no_match(out, sR$headerList$admissionsExceedRecordsNote,
                    fixed = TRUE)
    # Two printable counts that differ bring the footnote back; equal ones
    # keep it out.
    dR <<- format_dataset_resources(
      list(), list(n_departments = 3L, n_patients = 50L,
                   n_enrollments = 50L, n_patient_days = 300L), sR)
    out <- methods_text("Reference-Report", "_introduction-list.qmd")
    expect_no_match(out, sR$headerList$admissionsExceedRecordsNote,
                    fixed = TRUE)
    dR <<- format_dataset_resources(
      list(), list(n_departments = 3L, n_patients = 47L,
                   n_enrollments = 50L, n_patient_days = 300L), sR)
    out <- methods_text("Reference-Report", "_introduction-list.qmd")
    expect_match(out, sR$headerList$admissionsExceedRecordsNote,
                 fixed = TRUE)
    # The Partner Report's list stands on the department's own counts under
    # `own`; an unprintable department count neither hides the departments
    # line nor stops the render, and the mean over admissions prints worded
    # here too where only the patients and departments counts are missing.
    install_render_setup("Partner-Report", "none")
    sR$decimal_mark <<- table_decimal_mark(locale_gt)
    dR <<- list(own = format_dataset_resources(
      list(), list(n_departments = NA_integer_, n_patients = NA_integer_,
                   n_enrollments = 50L, n_patient_days = 300L), sR))
    out <- list_shape("Partner-Report", "_introduction-list.qmd")
    expect_match(out, paste0(term_label(sR$headerList$numberOfDepartments, sR),
                             " : NA"), fixed = TRUE)
    expect_match(out, paste0(term_label(sR$headerList$numberOfPatients, sR),
                             " : NA"), fixed = TRUE)
    expect_true(endsWith(out, paste0(
      term_label(sR$headerList$meanSurveillanceTime, sR), " : ",
      interpolate_translation(sR$headerList$meanSurveillanceTimeValue,
                              days = days_figure(300 / 50)))))
    expect_no_match(out, "NA days", fixed = TRUE)
    expect_no_match(out, sR$headerList$admissionsExceedRecordsNote,
                    fixed = TRUE)
    dR <<- list(own = format_dataset_resources(
      list(), list(n_departments = 1L, n_patients = 47L,
                   n_enrollments = 50L, n_patient_days = 300L), sR))
    out <- methods_text("Partner-Report", "_introduction-list.qmd")
    expect_no_match(out, term_label(sR$headerList$numberOfDepartments, sR),
                    fixed = TRUE)
    expect_match(out, sR$headerList$admissionsExceedRecordsNote,
                 fixed = TRUE)
    # Equal admissions and patients keep the footnote out here too, with the
    # departments line back where its count is more than one.
    dR <<- list(own = format_dataset_resources(
      list(), list(n_departments = 3L, n_patients = 50L,
                   n_enrollments = 50L, n_patient_days = 300L), sR))
    out <- methods_text("Partner-Report", "_introduction-list.qmd")
    expect_match(out, term_label(sR$headerList$numberOfDepartments, sR),
                 fixed = TRUE)
    expect_no_match(out, sR$headerList$admissionsExceedRecordsNote,
                    fixed = TRUE)
    # The absent patients count, the state the clause fallbacks are wired
    # for: format_dataset_resources() gives nothing for the patients, the
    # list prints it as a bare value line, and the mean over the
    # admissions it does carry prints worded — no footnote, which compares
    # nothing on such counts. The absent admissions count is the mean's own
    # empty state: it gives nothing for the mean and for the admissions, so
    # the list closes with the mean line's colon.
    install_render_setup("Reference-Report", "none")
    sR$decimal_mark <<- table_decimal_mark(locale_gt)
    dR <<- format_dataset_resources(
      list(), list(n_departments = 3L, n_enrollments = 50L,
                   n_patient_days = 300L), sR)
    out <- list_shape("Reference-Report", "_introduction-list.qmd")
    expect_match(out, paste0(term_label(sR$headerList$numberOfPatients, sR),
                             " : ",
                             term_label(sR$headerList$numberOfAdmissions, sR)),
                 fixed = TRUE)
    expect_true(endsWith(out, paste0(
      term_label(sR$headerList$meanSurveillanceTime, sR), " : ",
      interpolate_translation(sR$headerList$meanSurveillanceTimeValue,
                              days = days_figure(300 / 50)))))
    expect_no_match(out, sR$headerList$admissionsExceedRecordsNote,
                    fixed = TRUE)
    dR <<- format_dataset_resources(
      list(), list(n_departments = 3L, n_patients = 50L,
                   n_patient_days = 300L), sR)
    out <- list_shape("Reference-Report", "_introduction-list.qmd")
    expect_match(out, paste0(term_label(sR$headerList$numberOfAdmissions, sR),
                             " : ",
                             term_label(sR$headerList$sumOfPatientDays, sR)),
                 fixed = TRUE)
    expect_true(endsWith(out, paste0(
      term_label(sR$headerList$meanSurveillanceTime, sR), " :")))
    install_render_setup("Partner-Report", "none")
    sR$decimal_mark <<- table_decimal_mark(locale_gt)
    dR <<- list(own = format_dataset_resources(
      list(), list(n_departments = 3L, n_enrollments = 50L,
                   n_patient_days = 300L), sR))
    out <- list_shape("Partner-Report", "_introduction-list.qmd")
    expect_match(out, paste0(term_label(sR$headerList$numberOfPatients, sR),
                             " : ",
                             term_label(sR$headerList$numberOfAdmissions, sR)),
                 fixed = TRUE)
    expect_true(endsWith(out, paste0(
      term_label(sR$headerList$meanSurveillanceTime, sR), " : ",
      interpolate_translation(sR$headerList$meanSurveillanceTimeValue,
                              days = days_figure(300 / 50)))))
    expect_no_match(out, sR$headerList$admissionsExceedRecordsNote,
                    fixed = TRUE)
    dR <<- list(own = format_dataset_resources(
      list(), list(n_departments = 3L, n_patients = 50L,
                   n_patient_days = 300L), sR))
    out <- list_shape("Partner-Report", "_introduction-list.qmd")
    expect_true(endsWith(out, paste0(
      term_label(sR$headerList$meanSurveillanceTime, sR), " :")))
    # An admissions count of zero gives the mean no value, whether the
    # patient-days are counted over it or are themselves zero: the list
    # never reads "Inf days" or "NaN days", and the admissions footnote
    # returns over the printed zero. Both reports' lists print the
    # standing not-available wording for the valueless mean, since a
    # mean over no admissions is neither zero nor a dash.
    install_render_setup("Reference-Report", "none")
    sR$decimal_mark <<- table_decimal_mark(locale_gt)
    for (zero_days in list(300L, 0L)) {
      dR <<- format_dataset_resources(
        list(), list(n_departments = 3L, n_patients = 50L,
                     n_enrollments = 0L, n_patient_days = zero_days), sR)
      out <- list_shape("Reference-Report", "_introduction-list.qmd")
      expect_match(out, paste0(term_label(sR$headerList$numberOfAdmissions, sR),
                               " : 0"), fixed = TRUE)
      expect_true(endsWith(out, paste0(
        term_label(sR$headerList$meanSurveillanceTime, sR), " : ",
        sR$not_available)))
      expect_no_match(out, "Inf days", fixed = TRUE)
      expect_no_match(out, "NaN days", fixed = TRUE)
      expect_match(out, sR$headerList$admissionsExceedRecordsNote,
                   fixed = TRUE)
    }
    install_render_setup("Partner-Report", "none")
    sR$decimal_mark <<- table_decimal_mark(locale_gt)
    for (zero_days in list(300L, 0L)) {
      dR <<- list(own = format_dataset_resources(
        list(), list(n_departments = 3L, n_patients = 50L,
                     n_enrollments = 0L, n_patient_days = zero_days), sR))
      out <- list_shape("Partner-Report", "_introduction-list.qmd")
      expect_match(out, paste0(term_label(sR$headerList$numberOfAdmissions, sR),
                               " : 0"), fixed = TRUE)
      expect_true(endsWith(out, paste0(
        term_label(sR$headerList$meanSurveillanceTime, sR), " : ",
        sR$not_available)))
      expect_no_match(out, "Inf days", fixed = TRUE)
      expect_no_match(out, "NaN days", fixed = TRUE)
      expect_match(out, sR$headerList$admissionsExceedRecordsNote,
                   fixed = TRUE)
    }
    # A broken admissions count keeps the mean entry standing on its value
    # as it is: the not-available wording stands exactly where the admissions
    # count prints exactly zero, as both reports' lists do alike, and a count
    # that is not one printable value stands as NA like every other broken
    # count in the list.
    dR <<- list(own = format_dataset_resources(
      list(), list(n_departments = 3L, n_patients = 50L,
                   n_enrollments = NA_integer_, n_patient_days = 300L), sR))
    out <- list_shape("Partner-Report", "_introduction-list.qmd")
    expect_match(out, paste0(term_label(sR$headerList$numberOfAdmissions, sR),
                             " : NA"), fixed = TRUE)
    expect_true(endsWith(out, paste0(
      term_label(sR$headerList$meanSurveillanceTime, sR), " : NA")))
  })())
})

# The overview states the mean surveillance time per admission, the mean
# length of stay over which exposure accrues: patient-days divided by
# admissions, never by patient records. The mean stands at NA only where
# printable counts give no ratio — a missing one or zero admissions — and
# at character(0) where either count is absent altogether.
test_that("the overview states the mean surveillance time per admission", {
  local((function() {
    install_render_setup("Reference-Report", "none")
    sR$decimal_mark <<- table_decimal_mark(locale_gt)
    dR <- format_dataset_resources(
      list(), list(n_departments = 5L, n_patients = 60L,
                   n_enrollments = 50L, n_patient_days = 300L), sR)
    expect_identical(dR$meanSurveillanceTime,
                     sub(".", sR$decimal_mark,
                         format(6, digits = 2, nsmall = 1,
                                scientific = FALSE, decimal.mark = "."),
                         fixed = TRUE))
    expect_null(dR$averageSurveillancePeriod)
    dR <- format_dataset_resources(
      list(), list(n_departments = 5L, n_patients = 60L,
                   n_enrollments = 0L, n_patient_days = 300L), sR)
    expect_identical(dR$meanSurveillanceTime, NA_character_)
    dR <- format_dataset_resources(
      list(), list(n_departments = 5L, n_patients = 60L,
                   n_enrollments = NA_integer_, n_patient_days = 300L), sR)
    expect_identical(dR$meanSurveillanceTime, NA_character_)
    dR <- format_dataset_resources(
      list(), list(n_departments = 5L, n_patients = 60L,
                   n_patient_days = 300L), sR)
    expect_identical(dR$meanSurveillanceTime, character(0))
    dR <- format_dataset_resources(
      list(), list(n_departments = 5L, n_patients = 60L,
                   n_enrollments = 50L), sR)
    expect_identical(dR$meanSurveillanceTime, character(0))
  })())
})

test_that("the introduction list prints no quartiles of the departments, though a stored dataset holds them", {
  local((function() {
    leaked <- c("dR", "sR", "ref_counts", "reference_data", "ia_agent_table")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    sR$decimal_mark <<- table_decimal_mark(locale_gt)
    count <- function(total, q1, q2, q3) {
      tibble::tibble(total = total, pooled_mean = total / 20, q1 = q1, q2 = q2,
                     q3 = q3, quartile_departments = 20L)
    }
    reference_data <<- list(
      n_departments = 20L,
      n_patients = count(2107L, 41L, 73L, 157L),
      n_enrollments = count(2207L, 43L, 79L, 163L),
      n_patient_days = count(42013L, 811L, 1453L, 3109L),
      n_patients_with_severe_infection = 3L,
      incidence_density_rate_table = tibble::tibble(inf = "si", n = 4L),
      n_surgical_patients = tibble::tibble(total = 0L),
      n_surgical_procedures = tibble::tibble(total = 0L))
    setup_definition("Reference-Report", "ia_agent_table")
    setup_definition("Reference-Report", "ref_counts")
    dR <<- format_dataset_resources(list(), ref_counts, sR)
    out <- methods_text("Reference-Report", "_introduction-list.qmd")
    expect_match(out, "2107", fixed = TRUE)
    expect_no_match(
      out, "Q₁|\\b(41|73|157|43|79|163|811|1453|3109)\\b", perl = TRUE)
  })())
})

test_that("the overview gives the patient records without a birth weight where the dataset counts them", {
  local((function() {
    leaked <- c("dR", "sR", "ref_counts", "reference_data", "ia_agent_table")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    sR$decimal_mark <<- table_decimal_mark(locale_gt)
    # The list as a render builds it, from the dataset's own slot through the
    # setup's counts; the harness's markup and the line breaks are dropped.
    overview <- function(...) {
      reference_data <<- list(
        n_departments = 20L,
        n_patients = tibble::tibble(total = 21070L),
        ...,
        n_enrollments = tibble::tibble(total = 22070L),
        n_patient_days = tibble::tibble(total = 42013L),
        incidence_density_rate_table = tibble::tibble(inf = "si", n = 4L),
        n_surgical_patients = tibble::tibble(total = 0L),
        n_surgical_procedures = tibble::tibble(total = 0L))
      setup_definition("Reference-Report", "ia_agent_table")
      setup_definition("Reference-Report", "ref_counts")
      dR <<- format_dataset_resources(list(), ref_counts, sR)
      lines <- strsplit(
        methods_text("Reference-Report", "_introduction-list.qmd"), "\n")[[1]]
      lines <- lines[!grepl("^```", lines)]
      trimws(collapse_ws(gsub("^## ", "", lines)))
    }
    label <- "Number of patient records without a recorded birth weight:"
    # The report's digit groups, which a number has from 10,000 on.
    grouped <- function(...) {
      collapse_ws(paste(..., sep = sR$digit_group_separator))
    }
    patients <- grouped("21", "070")
    # A 0 says that every birth weight was recorded, so it prints like any
    # other count, right after the patient records it is a part of.
    counts <- stats::setNames(c(0L, 31L, 10431L),
                              c("0", "31", grouped("10", "431")))
    for (printed in names(counts)) {
      expect_match(
        overview(n_patients_without_birth_weight = counts[[printed]]),
        paste0(term_label(sR$headerList$numberOfPatients, sR), " : ", patients,
               " ", label, " : ", printed, " ",
               term_label(sR$headerList$numberOfAdmissions, sR)),
        fixed = TRUE)
    }
    # A dataset over a birth-weight class or gestational-age range has no such
    # count, and neither has one stored before the count existed; one whose
    # birth-weight figure is withheld holds it without a value. The list then
    # has no entry for it, rather than one without a value.
    for (out in c(overview(),
                  overview(n_patients_without_birth_weight = NA_integer_))) {
      expect_no_match(out, "birth weight", fixed = TRUE)
      expect_match(
        out,
        paste0(term_label(sR$headerList$numberOfPatients, sR), " : ", patients,
               " ", term_label(sR$headerList$numberOfAdmissions, sR)),
        fixed = TRUE)
    }
  })())
})

# The operations-per-patient ratio follows the same rule as the mean
# surveillance time's: an operated-patient count of zero turns the division
# into "Inf" or "NaN" — strings the list's printability guard lets through as
# printed figures. The ratio without a divisor stands as NA, printed unworded
# like every other NA count; a divisor that is absent leaves the field out, as
# an absent admissions count leaves the mean's line empty; and a stored slot that
# carries no value leaves the ratio itself without one, empty as an absent
# figure.
test_that("the dataset resources print no operations-per-patient figure without operated patients", {
  local((function() {
    leaked <- "sR"
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    sR$decimal_mark <<- table_decimal_mark(locale_gt)
    for (zero_procedures in list(42L, 0L)) {
      resources <- format_dataset_resources(
        list(), list(n_departments = 3L, n_patients = 6L,
                     n_enrollments = 50L, n_patient_days = 300L,
                     n_surgical_departments = 1L, n_surgical_patients = 0L,
                     n_surgical_procedures = zero_procedures), sR)
      expect_identical(resources$numberOfSurgicalProceduresPerPatient,
                       NA_character_)
    }
    resources <- format_dataset_resources(
      list(), list(n_departments = 3L, n_patients = 6L,
                   n_enrollments = 50L, n_patient_days = 300L,
                   n_surgical_departments = 1L,
                   n_surgical_procedures = 42L), sR)
    expect_false("numberOfSurgicalProceduresPerPatient" %in% names(resources))
    resources <- format_dataset_resources(
      list(), list(n_departments = 3L, n_patients = 6L,
                   n_enrollments = 50L, n_patient_days = 300L,
                   n_surgical_departments = 1L, n_surgical_patients = integer(0),
                   n_surgical_procedures = integer(0)), sR)
    expect_identical(resources$numberOfSurgicalProceduresPerPatient, character(0))
    expect_identical(resources$proportionOfOperatedPatients, character(0))
    # The same for an operated count that carries a value it cannot print:
    # the share of the patients operated on stands as NA, never as a
    # formatted "NA%" naming no value.
    resources <- format_dataset_resources(
      list(), list(n_departments = 3L, n_patients = 8L,
                   n_enrollments = 50L, n_patient_days = 300L,
                   n_surgical_departments = 1L, n_surgical_patients = NA_integer_,
                   n_surgical_procedures = 42L), sR)
    expect_identical(resources$proportionOfOperatedPatients, NA_character_)
    resources <- format_dataset_resources(
      list(), list(n_departments = 3L, n_patients = 6L,
                   n_enrollments = 50L, n_patient_days = 300L,
                   n_surgical_departments = 1L, n_surgical_patients = 4L,
                   n_surgical_procedures = 42L), sR)
    expect_identical(resources$numberOfSurgicalProceduresPerPatient, "10.5")
    # The share of the patients operated on, the field the rewritten surgery
    # paragraph prints: the worded percentage over a printable patient count,
    # and the same NA the period's ratio takes over an unprintable one.
    resources <- format_dataset_resources(
      list(), list(n_departments = 3L, n_patients = 8L,
                   n_enrollments = 50L, n_patient_days = 300L,
                   n_surgical_departments = 1L, n_surgical_patients = 2L,
                   n_surgical_procedures = 42L), sR)
    expect_identical(resources$proportionOfOperatedPatients, "25.0%")
    resources <- format_dataset_resources(
      list(), list(n_departments = 3L, n_patients = NA_integer_,
                   n_enrollments = 50L, n_patient_days = 300L,
                   n_surgical_departments = 1L, n_surgical_patients = 2L,
                   n_surgical_procedures = 42L), sR)
    expect_identical(resources$proportionOfOperatedPatients, NA_character_)
  })())
})

# The infectious-agent section's two slots in their fallback states, as each
# report's own file composes them: the lower-case note the code closes in
# the opening's place with the clause block adding nothing, and the types
# sentence standing in the clause block's place under a printed opening.
test_that("the infectious-agent files render the fallback in each slot", {
  local((function() {
    leaked <- c("agent_type_list", "agent_type_pick", "agent_type_raw_counts",
                "agent_type_raw_fields", "agent_type_table", "agent_types",
                "agents_invariant_holds", "benchmark_data", "dR",
                "infectious_agents_recorded", "infectious_opening_clauses",
                "infectious_opening_printable",
                "infectious_opening_type_counts",
                "infectious_opening_types", "infectious_opening_types_printable",
                "opening_flags_records", "opening_flags_records_own",
                "own_counts", "params", "reference_data", "ref_counts", "sR",
                "show_infectious_opening", "show_section_infectious")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    params <<- list(includeIntroductionTexts = TRUE,
                    includeAgentPerInfectionRateTable = TRUE)
    reference_data <<- list(metadata = list(neoipcr_version = "0.0.0.9009"))
    ref_counts <<- list(n_infectious_agents = c(1L, 2L),
                        n_infections_with_agent = 100L)
    dR <<- list(numberOfInfectiousAgents = format_integer(c(1L, 2L)),
                numberOfInfectionsWithAgent = "100")
    setup_definition("Reference-Report", "show_section_infectious")
    setup_definition("Reference-Report", "show_infectious_opening")
    setup_definition("Reference-Report", "opening_flags_records")
    setup_definition("Reference-Report", "agents_invariant_holds")
    setup_definition("Reference-Report", "infectious_opening_printable")
    expect_false(infectious_opening_printable)
    setup_definition("Reference-Report", "infectious_agents_recorded")
    setup_definition("Reference-Report", "infectious_opening_clauses")
    expect_identical(infectious_opening_clauses, "")
    # What the setup wires into the dataset resources stands here as in the
    # render; the passthrough itself is pinned by the ReworkInfectionReads
    # gate, and the harness reads no assignment into a field.
    dR <<- modifyList(dR, list(agentTypeClauses = infectious_opening_clauses))
    # The setup's lead-in stands before the lower-case note and the code's full
    # stop closes it; the clause block adds nothing beside it.
    out <- collapse_ws(methods_text("Reference-Report",
                                    "_infectious_agents.Rmd"))
    expect_match(
      out,
      "In total, no figures can be given, because the dataset's counts of ",
      fixed = TRUE)
    expect_match(
      out,
      "infectious agents are incomplete or inconsistent\\.\\s*$")
    expect_no_match(out, "figures by infection type")
    expect_no_match(out, "Validation Report")
    # The types sentence stands in the clause block's place under a printed
    # opening, closed by the code: the opening's own sentence and the
    # block's note read as two sentences of one paragraph.
    ref_counts <<- list(n_infectious_agents = 120L,
                        n_infections_with_agent = 100L)
    dR <<- list(numberOfInfectiousAgents = "120",
                numberOfInfectionsWithAgent = "100")
    reference_data <<- modifyList(
      reference_data,
      list(infectious_agent_detection_rate_per_inf_type_table = data.frame(
        inf = "bsi", n = 40L, tested = NA_real_, total = 100L,
        stringsAsFactors = FALSE)))
    setup_definition("Reference-Report", "infectious_opening_printable")
    expect_true(infectious_opening_printable)
    setup_definition("Reference-Report", "agent_type_pick")
    setup_definition("Reference-Report", "agent_types")
    setup_definition("Reference-Report", "agent_type_table")
    setup_definition("Reference-Report", "agent_type_list")
    setup_definition("Reference-Report", "agent_type_raw_counts")
    setup_definition("Reference-Report", "infectious_opening_type_counts")
    setup_definition("Reference-Report", "infectious_opening_types_printable")
    expect_false(infectious_opening_types_printable)
    setup_definition("Reference-Report", "infectious_agents_recorded")
    setup_definition("Reference-Report", "infectious_opening_clauses")
    dR <<- modifyList(dR, list(agentTypeClauses = infectious_opening_clauses))
    out <- collapse_ws(methods_text("Reference-Report",
                                    "_infectious_agents.Rmd"))
    expect_match(
      out,
      "in the primary infection or a secondary bloodstream infection ",
      fixed = TRUE)
    expect_match(
      out,
      "The figures by infection type cannot be given, because the dataset's ",
      fixed = TRUE)
    expect_match(
      out,
      "infectious agents are incomplete or inconsistent\\.\\s*$")
    expect_no_match(out, "Validation Report")
    # The Partner Report composes both states under its own lead-in.
    install_render_setup("Partner-Report", "none")
    params <<- list(includeIntroductionTexts = TRUE,
                    includeAgentPerInfectionRateTable = TRUE)
    benchmark_data <<- list(
      metadata = list(own = list(neoipcr_version = "0.0.0.9009")))
    own_counts <<- list(n_infectious_agents = c(1L, 2L),
                        n_infections_with_agent = 100L)
    dR <<- list(own = list(numberOfInfectiousAgents = format_integer(c(1L, 2L)),
                           numberOfInfectionsWithAgent = "100"))
    setup_definition("Partner-Report", "show_section_infectious")
    setup_definition("Partner-Report", "show_infectious_opening")
    setup_definition("Partner-Report", "opening_flags_records_own")
    setup_definition("Partner-Report", "agents_invariant_holds")
    setup_definition("Partner-Report", "infectious_opening_printable")
    expect_false(infectious_opening_printable)
    setup_definition("Partner-Report", "infectious_agents_recorded")
    setup_definition("Partner-Report", "infectious_opening_clauses")
    expect_identical(infectious_opening_clauses, "")
    dR <<- list(own = modifyList(dR$own,
                                 list(agentTypeClauses =
                                        infectious_opening_clauses)))
    out <- collapse_ws(methods_text("Partner-Report",
                                    "_infectious-agents.Rmd"))
    expect_match(
      out,
      "In your department, no figures can be given, because the dataset's ",
      fixed = TRUE)
    expect_match(
      out,
      "infectious agents are incomplete or inconsistent\\.\\s*$")
    expect_no_match(out, "figures by infection type")
    expect_no_match(out, "Validation Report")
    own_counts <<- list(n_infectious_agents = 120L,
                        n_infections_with_agent = 100L)
    dR <<- list(own = list(numberOfInfectiousAgents = "120",
                           numberOfInfectionsWithAgent = "100"))
    benchmark_data <<- modifyList(
      benchmark_data,
      list(infectious_agent_detection_rate_per_inf_type_table = data.frame(
        inf = "bsi", n_own = 40L, tested_own = NA_real_, total_own = 100L,
        stringsAsFactors = FALSE)))
    setup_definition("Partner-Report", "infectious_opening_printable")
    expect_true(infectious_opening_printable)
    setup_definition("Partner-Report", "agent_type_raw_fields")
    setup_definition("Partner-Report", "infectious_opening_type_counts")
    setup_definition("Partner-Report", "infectious_opening_types_printable")
    expect_false(infectious_opening_types_printable)
    setup_definition("Partner-Report", "infectious_agents_recorded")
    setup_definition("Partner-Report", "infectious_opening_clauses")
    dR <<- list(own = modifyList(dR$own,
                                 list(agentTypeClauses =
                                        infectious_opening_clauses)))
    out <- collapse_ws(methods_text("Partner-Report",
                                    "_infectious-agents.Rmd"))
    expect_match(
      out,
      "In your department, 120 infectious agents were recorded in 100 ",
      fixed = TRUE)
    expect_match(
      out,
      "The figures by infection type cannot be given, because the dataset's ",
      fixed = TRUE)
    expect_match(
      out,
      "infectious agents are incomplete or inconsistent\\.\\s*$")
    expect_no_match(out, "Validation Report")
  })())
})

# The engine's per-agent table counts the rows over the confirmed infections
# with a listed infectious agent; the Total alone gives infectious agents, over
# every confirmed infection. So a note on the rate says which infections are
# "identified" ones, and a note on the Total's own name says what it gives.
test_that("the per-agent table's notes explain the rate, the Total, and the columns", {
  cases <- list(
    list(report = "Partner-Report", name = "benchmark_data",
         data = fixture_calc_benchmark_dataset(),
         columns = c(
           "N: The infections in your department with an infectious agent of the row; in the Total, the number of infectious agents.",
           "Rate: The Agent-per-Infection Rate for your department.")),
    list(report = "Reference-Report", name = "reference_data",
         data = fixture_reference_dataset(),
         columns = "N: The infections with an infectious agent of the row; in the Total, the number of infectious agents."))
  for (case in cases) {
    tbl <- render_case(case$report, "all", case$name, case$data,
                       "tbl-agent-per-infection-rate")
    notes <- tbl$`_footnotes`
    text <- vapply(
      notes$footnotes, function(note) collapse_ws(as.character(note)), "")
    at_rate <- notes$locname == "columns_groups" &
      notes$grpname %in% "infectious_agent_detection_rate"
    expect_identical(sum(at_rate), 2L, info = case$report)
    expect_true(any(grepl(
      "\\text{Infections with an identified infectious agent}",
      text[at_rate], fixed = TRUE)), info = case$report)
    expect_true(
      "Identified: Named in the NeoIPC list of infectious agents, so not “Unidentifiable” or “Not listed”."
        %in% text[at_rate], info = case$report)
    expect_true(
      "By infection type: The Agent-per-Infection Rate for each infection type alone."
        %in% text[notes$locname == "columns_groups" & !at_rate],
      info = case$report)
    at_total <- notes$locname == "stub"
    expect_identical(as.integer(notes$rownum[at_total]), 1L, info = case$report)
    expect_identical(
      unname(text[at_total]),
      "Total: The number of infectious agents per 100 microbiologically confirmed infections, so it can exceed 100.",
      info = case$report)
    expect_in(case$columns, text[notes$locname == "columns_columns"])
  }
})

# The antibiotic utilization methods text states the use rate's scale, so the
# setup chooses it on the department's own shape: days of therapy per 1000 on the
# days-of-therapy table, substance-days per 100 on a stored earlier one. The choice is
# the same own-side decision the antibiotic table chunk makes.
test_that("the antibiotic methods text follows the department's own shape", {
  local((function() {
    leaked <- c("antibiotic_rate_engine", "antibiotic_methods",
                "benchmark_data", "infectious_agent_rows", "params")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    infectious_agent_rows <<- "groups"
    benchmark_data <<- list(antibiotic_utilization_table =
                              antibiotic_shape_benchmark()$antibiotic_utilization_table)
    setup_definition("Partner-Report", "antibiotic_rate_engine")
    setup_definition("Partner-Report", "antibiotic_methods")
    expect_true(antibiotic_rate_engine)
    expect_match(collapse_ws(antibiotic_methods),
                 "Days of therapy are counted per 1000 patient-days",
                 fixed = TRUE)
    expect_no_match(collapse_ws(antibiotic_methods), "substance-days",
                    fixed = TRUE)
    # The days-of-therapy text names its own scale and no more: the substance rates
    # count per 1000 patient-days while the risk-density table's exposure rate
    # counts per 100, so comparing the two would compare unlike scales.
    expect_no_match(collapse_ws(antibiotic_methods),
                    "Because of combination therapy", fixed = TRUE)
    benchmark_data <<- list(antibiotic_utilization_table =
                              fixture_antibiotic_old_render())
    setup_definition("Partner-Report", "antibiotic_rate_engine")
    setup_definition("Partner-Report", "antibiotic_methods")
    expect_false(antibiotic_rate_engine)
    expect_match(collapse_ws(antibiotic_methods), "substance-days", fixed = TRUE)
    expect_match(collapse_ws(antibiotic_methods), "per 100 patient-days",
                 fixed = TRUE)
    # The stored per-100 text keeps its combination-therapy sentence, which
    # holds when both figures stand on one scale. The sentence names the table
    # of risk and protective factors only where that table is in the report.
    expect_match(collapse_ws(antibiotic_methods),
                 "Because of combination therapy", fixed = TRUE)
    expect_match(collapse_ws(antibiotic_methods),
                 "can exceed the total antibiotic exposure rate", fixed = TRUE)
    expect_no_match(collapse_ws(antibiotic_methods),
                    "risk and protective factors table", fixed = TRUE)
    params <<- modifyList(params, list(includeRiskDensityRateTable = TRUE))
    setup_definition("Partner-Report", "antibiotic_methods")
    expect_match(collapse_ws(antibiotic_methods),
                 "shown in the risk and protective factors table", fixed = TRUE)
  })())
})

# The Reference Report's methods choice reads the reference table's bare
# `pooled_share` beside the department's own `pooled_share_own` on the Partner
# side; a selector pointed at the wrong column passes every Partner test. The
# same two texts follow the reference dataset's shape here.
test_that("the Reference antibiotic methods text follows the reference dataset's shape", {
  local((function() {
    leaked <- c("antibiotic_rate_engine", "antibiotic_methods", "reference_data",
                "params")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    reference_data <<- antibiotic_shape_reference()
    setup_definition("Reference-Report", "antibiotic_rate_engine")
    setup_definition("Reference-Report", "antibiotic_methods")
    expect_true(antibiotic_rate_engine)
    expect_match(collapse_ws(antibiotic_methods),
                 "Days of therapy are counted per 1000 patient-days",
                 fixed = TRUE)
    expect_no_match(collapse_ws(antibiotic_methods), "substance-days",
                    fixed = TRUE)
    expect_no_match(collapse_ws(antibiotic_methods),
                    "Because of combination therapy", fixed = TRUE)
    reference_data <<- antibiotic_shape_reference_stored()
    setup_definition("Reference-Report", "antibiotic_rate_engine")
    setup_definition("Reference-Report", "antibiotic_methods")
    expect_false(antibiotic_rate_engine)
    expect_match(collapse_ws(antibiotic_methods), "substance-days", fixed = TRUE)
    expect_match(collapse_ws(antibiotic_methods), "per 100 patient-days",
                 fixed = TRUE)
    expect_match(collapse_ws(antibiotic_methods),
                 "Because of combination therapy", fixed = TRUE)
    expect_no_match(collapse_ws(antibiotic_methods),
                    "risk and protective factors table", fixed = TRUE)
    params <<- modifyList(params, list(includeRiskDensityRateTable = TRUE))
    setup_definition("Reference-Report", "antibiotic_methods")
    expect_match(collapse_ws(antibiotic_methods),
                 "shown in the risk and protective factors table", fixed = TRUE)
  })())
})
