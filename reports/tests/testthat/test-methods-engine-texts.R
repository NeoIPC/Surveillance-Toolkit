# The Methods section and the Partner Report's contrast sentence define the
# infectious-agent measures in prose. The engine's measures differ from the
# ones a dataset stored before the engine describes — the resistant-pathogen
# rate per 1000 patient-days, the resistance rate over the infections with a
# result for the infectious agent of the row, the detection rate over the
# tested infections — so each text has an `_engine` variant, and both reports
# compute shape checks in their `_setup.qmd`, before the files printing the
# texts are included, that say which variant to print. These tests pin the
# shape checks against fixtures of both shapes, the contrast sentence built
# from them, and the choice each methods file makes from the flags.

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
    expect_match(
      collapse_ws(methods_text("Partner-Report", methods_files$detection)),
      "proportion of the tested infections in which")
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
      collapse_ws(methods_text("Reference-Report", methods_files$detection)),
      "proportion of the tested infections in which")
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
