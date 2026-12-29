# The parts that the reports' tables share, read in the tables that print them:
# the formula of a rate, which has to stay on the page however long a
# translation makes it; the name of the Total, which the dataset gives in
# English; the note on an open upper limit; and the note on a department's own
# figure that few infants carry.
#
#   Rscript reports/tests/run-report-tests.R

if (!requireNamespace("gt", quietly = TRUE)) {
  rlang::abort("gt is required to build the tables these tests read",
               class = "neoipc_test_package_missing")
}

data_name <- c("Partner-Report" = "benchmark_data",
               "Reference-Report" = "reference_data")

# Every table that prints quartile intervals, with a dataset that fills it.
table_data <- local({
  own <- fixture_calc_benchmark_dataset()
  ref <- fixture_reference_dataset()
  joined <- function(slot, table) {
    c(stats::setNames(list(table), slot),
      list(dataset_names = c("own", "ref"), sparse_threshold = 16))
  }
  # The benchmark's department tested no infectious agent for resistance, so
  # its table prints no figures until it has some.
  resistance_tests <- own$resistance_test_rate_table
  resistance_tests$n_own <- 20L
  resistance_tests$pooled_own <- 50
  list(
    "Partner-Report" = list(
      "tbl-incidence-density-rates" = own,
      "tbl-device-associated-incidence-density-rates" = own,
      "tbl-risk-density-rates" = own,
      "tbl-patients-exposed" = own,
      "tbl-antibiotic-utilization" = own,
      "tbl-infectious-agent-detection-rate" = own,
      "tbl-agent-per-infection-rate" = own,
      "tbl-abr-infection-rate" =
        joined("abr_infection_rate_table", fixture_abr_own()),
      "tbl-organism-resistance-rate" = joined(
        "infectious_agent_resistance_rate_table", fixture_resistance_own()),
      "tbl-resistance-test-rate" =
        joined("resistance_test_rate_table", resistance_tests),
      "tbl-secondary-bsi-rates" =
        joined("secondary_bsi_rate_table", fixture_secbsi_own())),
    "Reference-Report" = list(
      "tbl-incidence-density-rates" = ref,
      "tbl-device-associated-incidence-density-rates" = ref,
      "tbl-risk-density-rates" = ref,
      "tbl-patients-exposed" = ref,
      "tbl-antibiotic-utilization" = antibiotic_shape_reference(),
      "tbl-infectious-agent-detection-rate" = ref,
      "tbl-agent-per-infection-rate" = ref,
      # In the reference above, no department found an infectious agent, so the
      # engine withholds these two tables.
      "tbl-abr-infection-rate" = withheld_base()$ref,
      "tbl-organism-resistance-rate" =
        list(infectious_agent_resistance_rate_table = fixture_resistance_ref()),
      "tbl-resistance-test-rate" = withheld_base()$ref,
      "tbl-secondary-bsi-rates" = ref))
})

# The dataset with every third quartile's upper limit open, as the engine
# stores it where few departments enter, and with every own figure's design
# effect resting on few degrees of freedom.
marked <- function(data) {
  for (slot in names(data)) {
    table <- data[[slot]]
    if (!is.data.frame(table) || nrow(table) == 0L) next
    for (upper in grep("^q3_ci_upper(?!_open)", names(table), value = TRUE, perl = TRUE)) {
      suffix <- sub("^q3_ci_upper", "", upper)
      for (q in 1:3) table[[paste0("q", q, suffix)]] <- q
      table[[paste0("q3_ci_lower", suffix)]] <- 2.5
      table[[upper]] <- NA_real_
      table[[paste0("q3_ci_upper_open", suffix)]] <- TRUE
    }
    if ("ci_lower_own" %in% names(table)) {
      table$ci_lower_own <- 1
      table$ci_upper_own <- 5
      for (flag in c("sparse_data_own", "no_interval_own", "few_patients_own"))
        table[[flag]] <- FALSE
      table$df_low_own <- TRUE
      # The tests that read this marking speak of the department's own figure,
      # so no pooled figure may rest on few degrees of freedom beside it.
      pooled <- setdiff(grep("df_low", names(table), value = TRUE), "df_low_own")
      table[pooled] <- FALSE
    }
    data[[slot]] <- table
  }
  data
}

build <- function(report, label, data, ci = "all") {
  table <- NULL
  utils::capture.output(
    table <- render_case(report, ci, data_name[[report]], data, label))
  table
}

each_table <- function(read) {
  for (report in names(table_data))
    for (label in names(table_data[[report]]))
      read(tables[[report]][[label]], report, paste(report, label))
}
tables <- lapply(stats::setNames(nm = names(table_data)), function(report)
  lapply(stats::setNames(nm = names(table_data[[report]])), function(label)
    build(report, label, marked(table_data[[report]][[label]]))))

footnotes <- function(table) {
  vapply(table$`_footnotes`$footnotes,
         function(note) paste(as.character(note), collapse = ""), character(1))
}

open_note <- "too few departments enter the quartile"

test_that("a table that prints an open upper limit says once what it means", {
  each_table(function(table, report, info) {
    expect_true(any(grepl("\u2013open)", body_cells(table, header_en$q3), fixed = TRUE)),
                info = info)
    expect_equal(sum(grepl(open_note, source_note_texts(table), fixed = TRUE)), 1,
                 info = info)
  })
})

test_that("a table that prints no open limit has no such note", {
  # Where too few departments enter for a quartile, the engine stores none and
  # marks both of its limits open.
  suppressed <- function(data) {
    data <- marked(data)
    table <- data$incidence_density_rate_table
    quartiles <- grep("^q[1-3]", names(table), value = TRUE)
    flags <- grep("_open", quartiles, value = TRUE)
    table[setdiff(quartiles, flags)] <- NA_real_
    table[flags] <- TRUE
    for (suffix in unique(sub("^q[1-3]_ci_(lower|upper)_open", "", flags)))
      table[[paste0("q3_ci_lower_open", suffix)]] <- TRUE
    data$incidence_density_rate_table <- table
    data
  }
  label <- "tbl-incidence-density-rates"
  for (report in names(table_data)) {
    data <- table_data[[report]][[label]]
    cases <- list("closed limits" = build(report, label, data),
                  "suppressed quartiles" = build(report, label, suppressed(data)),
                  "no quartile interval" = build(report, label, marked(data), ci = "pooled"))
    for (case in names(cases))
      expect_false(any(grepl(open_note, source_note_texts(cases[[case]]), fixed = TRUE)),
                   info = paste(report, case))
  }
})

test_that("a department's own figure is explained by few infants, not few departments", {
  each_table(function(table, report, info) {
    if (report != "Partner-Report") return()
    notes <- footnotes(table)
    expect_true(any(grepl("infants contributing very unequally", notes, fixed = TRUE)),
                info = info)
    expect_false(any(grepl("degrees of freedom", notes, fixed = TRUE)), info = info)
  })
})

test_that("the Total is named in the report's own words", {
  # A dataset stored before the engine knows the row by its English label.
  with_total <- function(table) dplyr::mutate(table, group = c("Total", group[-1]))
  cases <- list(
    list("Partner-Report", "tbl-agent-per-infection-rate"),
    list("Partner-Report", "tbl-abr-infection-rate"),
    list("Reference-Report", "tbl-agent-per-infection-rate"),
    list("Reference-Report", "tbl-abr-infection-rate"),
    list("Partner-Report", "tbl-agent-per-infection-rate", list(
      infectious_agent_detection_rate_per_agent_table = with_total(fixture_agent_old()))),
    list("Partner-Report", "tbl-abr-infection-rate", list(
      abr_infection_rate_table = with_total(fixture_abr_old()))))
  for (case in cases) {
    report <- case[[1]]
    before <- ls(globalenv())
    install_render_setup(report, "none")
    sR$total <<- "Insgesamt"
    assign(data_name[[report]],
           if (length(case) == 3L) case[[3]] else table_data[[report]][[case[[2]]]],
           envir = globalenv())
    setup_definition(report, "sparse_threshold")
    table <- NULL
    utils::capture.output(table <- build_table_chunk(report, case[[2]]))
    rows <- as.character(table$`_data`$group)
    rm(list = setdiff(ls(globalenv()), before), envir = globalenv())
    info <- paste(c(case[[1]], case[[2]], length(case)), collapse = " ")
    expect_true("Insgesamt" %in% rows, info = info)
    expect_false("Total" %in% rows, info = info)
  }
})

# The words of a formula, line by line: the name first, then the numerator's
# lines and the denominator's.
formula_lines <- function(formula) {
  regmatches(formula, gregexpr("(?<=text[{])[^}]*", formula, perl = TRUE))[[1]]
}
fits <- function(lines) all(nchar(lines[1]) + nchar(lines[-1]) <= 110)

test_that("a formula stands on one line where it fits and breaks its parts where not", {
  expect_identical(
    as.character(rate_formula("Rate", "Number of infections", "Patient-days", "1000")),
    paste0("$$\\text{Rate} = \\frac{\\text{Number of infections}}",
           "{\\text{Patient-days}} \\times 1000$$"))

  numerator <- paste(rep("Кількість інфекцій", 12), collapse = " ")
  long <- as.character(rate_formula("Частота", numerator, "Пацієнто-дні", "1000"))
  lines <- formula_lines(long)
  expect_gt(length(lines), 3L)
  expect_identical(paste(lines[2:(length(lines) - 1L)], collapse = " "), numerator)
  expect_true(fits(lines))
  expect_match(long, "\\frac{\\begin{gathered}\\text{", fixed = TRUE)
  expect_match(long, "\\end{gathered}}{\\text{Пацієнто-дні}} \\times 1000$$",
               fixed = TRUE)
})

# What the numerator and the denominator of each table's formula begin with.
formula_parts <- list(
  "tbl-incidence-density-rates" = c("Number of infections", "Patient-days"),
  "tbl-device-associated-incidence-density-rates" =
    c("Number of device-associated infections", "Device-days"),
  "tbl-risk-density-rates" =
    c("Days with the factor, or days of therapy", "Patient-days"),
  "tbl-antibiotic-utilization" = c("Substance-days", "Patient-days"),
  "tbl-infectious-agent-detection-rate" =
    c("Number of tested infections with agent", "Number of tested infections"),
  "tbl-agent-per-infection-rate" =
    c("Infections with an infectious agent of the row",
      "Infections with an identified infectious agent"),
  "tbl-abr-infection-rate" =
    c("Infections with at least one infectious agent recorded resistant", "Patient-days"),
  "tbl-organism-resistance-rate" =
    c("Infections with at least one infectious agent at or beneath the row",
      "Infections with a result for an infectious agent"),
  "tbl-resistance-test-rate" =
    c("Number of infectious agents with recorded test",
      "Number of infectious agents eligible"),
  "tbl-secondary-bsi-rates" =
    c("Number of infections with secondary BSI", "Number of infections with follow-up"))

test_that("each table's formula divides what it counts by what it counts it in", {
  read <- function(table, info, label) {
    formula <- grep("\\frac", footnotes(table), fixed = TRUE, value = TRUE)
    expect_length(formula, 1L)
    halves <- strsplit(sub("^.*\\\\frac[{]", "", formula[[1L]]), "}}{", fixed = TRUE)[[1L]]
    parts <- vapply(paste0(halves, "}"), function(half)
      paste(formula_lines(half), collapse = " "), character(1), USE.NAMES = FALSE)
    expect_identical(startsWith(parts, formula_parts[[label]]), c(TRUE, TRUE),
                     info = paste(info, paste(parts, collapse = " / ")))
  }
  for (report in names(tables))
    for (label in setdiff(names(formula_parts), "tbl-antibiotic-utilization"))
      read(tables[[report]][[label]], paste(report, label), label)
  # Days of therapy are explained in words, so only a dataset stored before
  # them prints a formula there.
  for (stored in list(
    list("Partner-Report", list(
      antibiotic_utilization_table = fixture_antibiotic_old_render())),
    list("Reference-Report", antibiotic_shape_reference_stored())))
    read(build(stored[[1L]], "tbl-antibiotic-utilization", stored[[2L]]),
         paste(stored[[1L]], "stored"), "tbl-antibiotic-utilization")
})

test_that("a second share is explained by its own flags", {
  few <- "infants contributing very unequally"
  for (case in list(
    list("tbl-infectious-agent-detection-rate",
         "infectious_agent_detection_rate_per_inf_type_table"),
    list("tbl-organism-resistance-rate", "infectious_agent_resistance_rate_table"))) {
    data <- marked(table_data[["Partner-Report"]][[case[[1L]]]])
    # The table's own share carries the flag, the Tested share does not, and
    # then the other way round.
    for (own in c(TRUE, FALSE)) {
      table <- data[[case[[2L]]]]
      table$tested_pooled_own <- 50
      table$tested_ci_lower_own <- 40
      table$tested_ci_upper_own <- 60
      for (flag in c("sparse_data_own", "no_interval_own", "few_patients_own"))
        table[[paste0("tested_", flag)]] <- FALSE
      table$df_low_own <- own
      table$tested_df_low_own <- !own
      data[[case[[2L]]]] <- table
      built <- build("Partner-Report", case[[1L]], data)
      has <- function(column) any(grepl(few, cell_footnotes(built, column), fixed = TRUE))
      expect_identical(c(has(header_en$rate), has(header_en$tested)), c(own, !own),
                       info = paste(case[[1L]], own))
    }
  }
})

test_that("no table prints a formula that is wider than its page", {
  each_table(function(table, report, info) {
    for (formula in grep("\\frac", footnotes(table), fixed = TRUE, value = TRUE))
      expect_true(fits(formula_lines(formula)), info = info)
  })
})
