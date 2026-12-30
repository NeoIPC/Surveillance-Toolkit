# A table of either report prints the quartiles of a measure only where one of
# its rows shows one. Without them, the other columns fill the page, and the
# note on the departments behind the table names none that enter quartiles.
#
#   Rscript reports/tests/run-report-tests.R

if (!requireNamespace("gt", quietly = TRUE)) {
  rlang::abort("gt is required to build the tables these tests read",
               class = "neoipc_test_package_missing")
}

# The columns that a reader sees, and the share of the page each takes.
visible_columns <- function(tbl) {
  head <- tbl$`_boxhead`
  shown <- head$type %in% c("default", "stub")
  stats::setNames(
    as.numeric(sub("%$", "", unlist(head$column_width[shown]))),
    head$var[shown])
}

# A table of the dataset without any quartile of a figure's measure, but for
# those of the row `kept`.
without_quartiles <- function(table, figure, name, kept = integer(0)) {
  rows <- rep(TRUE, nrow(table))
  if (!is.null(figure$spec$measure)) {
    rows <- as.character(table$measure) == figure$spec$measure
  }
  rows[kept] <- FALSE
  for (quartile in c("q1", "q2", "q3")) {
    for (part in c("", "_ci_lower", "_ci_upper")) {
      table[[name(paste0(quartile, part))]][rows] <- NA_real_
    }
    for (part in c("_ci_lower_open", "_ci_upper_open")) {
      table[[name(paste0(quartile, part))]][rows] <- FALSE
    }
  }
  table[[name("q1_zero_note")]] <- rep(FALSE, nrow(table))
  table
}

for (figure in printed_pooled_figures()) {
  columns <- printed_quartiles(figure)
  if (is.null(columns)) next

  test_that(paste("the quartiles print where a row shows one:", figure$name), {
    one_row <- visible_columns(render_pooled_figure(
      figure, "all", function(table, standing, name) {
        for (quartile in c("q1", "q2", "q3")) {
          table[[name(quartile)]][standing[[1L]]] <- 50
        }
        without_quartiles(table, figure, name, kept = standing[[1L]])
      }))
    no_row <- visible_columns(render_pooled_figure(
      figure, "all", function(table, standing, name) {
        without_quartiles(table, figure, name)
      }))
    expect_true(all(columns %in% names(one_row)))
    expect_identical(setdiff(names(one_row), names(no_row)), unname(columns))
    # The others take the room that the quartiles leave. The table of infectious
    # agents is wider than its page with them and without.
    expect_gte(sum(no_row), 100 - 1e-6)
  })

  # The table of operations sets the widths itself for its view without the
  # quartiles of this measure, since it keeps those of the other.
  if (figure$spec$suffix == "_operations") next

  test_that(paste("a column alone beneath its group's head holds that head:",
                  figure$name), {
    # Without its interval as well, the pooled figure asks for the least room.
    bare <- render_pooled_figure(
      figure, "all", function(table, standing, name) {
        table[c(name("ci_lower"), name("ci_upper"))] <- NA_real_
        without_quartiles(table, figure, name)
      })
    widths <- visible_columns(bare)
    beneath <- lapply(bare$`_spanners`$vars, intersect, names(widths))
    alone <- unlist(beneath[lengths(beneath) == 1L])
    expect_true(all(widths[alone] >= single_head_width - 1e-6),
                info = paste(alone, round(widths[alone]), collapse = ", "))
    expect_gte(sum(widths), 100 - 1e-6)
  })
}

test_that("the note beneath a table names the departments that enter quartiles
           only where it shows one", {
  base <- withheld_base()
  datasets <- list("Reference-Report" = base$ref,
                   "Partner-Report" = base$benchmark)
  for (case in pooled_figure_cases()) {
    # The table of surgical site infections never prints a quartile.
    if (case$slot == "ssi_rate_table") next
    for (report in names(datasets)) {
      dataset <- datasets[[report]]
      side <- if (report == "Partner-Report") "_ref" else ""
      quartiles <- grep(paste0("^q[1-3]_?(share|operations)?", side, "$"),
                        names(dataset[[case$slot]]), value = TRUE)
      notes <- function(value, first = value) {
        for (quartile in quartiles) {
          dataset[[case$slot]][[quartile]] <-
            rep(if (startsWith(quartile, "q1")) first else value,
                nrow(dataset[[case$slot]]))
        }
        tbl <- render_case(
          report, "none",
          if (report == "Partner-Report") "benchmark_data" else "reference_data",
          dataset, case$label)
        grep("^Pooled: ", source_note_texts(tbl), value = TRUE)
      }
      info <- paste(report, case$slot)
      expect_match(notes(50), "Quartiles: ", fixed = TRUE, info = info)
      # Any one of the three keeps the columns, and the note with them: a
      # dataset can withhold the first quartile alone.
      expect_identical(notes(50, first = NA_real_), notes(50), info = info)
      expect_no_match(notes(NA_real_), "Quartiles: ", fixed = TRUE, info = info)
      expect_length(notes(NA_real_), 1L)
    }
  }
})

test_that("the Access share keeps its departments beside columns of quartiles", {
  base <- withheld_base()
  strings <- yaml::read_yaml(report_path("common.yaml"))
  cases <- list(c(days = 50, share = 50), c(days = 50, share = NA),
                c(days = NA, share = 50), c(days = NA, share = NA))
  for (report in both_reports) {
    partner <- report == "Partner-Report"
    for (case in cases) {
      dataset <- if (partner) base$benchmark else base$ref
      table <- dataset$usage_density_rate_table
      for (quartile in c("q1", "q2", "q3")) {
        table[[paste0(quartile, if (partner) "_ref")]] <- unname(ifelse(
          table$factor %in% "access_share", case[["share"]], case[["days"]]))
      }
      dataset$usage_density_rate_table <- table
      tbl <- render_case(
        report, "none", if (partner) "benchmark_data" else "reference_data",
        dataset, "tbl-risk-density-rates")
      info <- paste(report, case[["days"]], case[["share"]])
      # All rows share the columns, so the note names each row's departments
      # where any row shows a quartile.
      note <- grep("^Pooled: ", source_note_texts(tbl), value = TRUE)
      for (clause in c("unitsPatientDays", "measureAccessShare")) {
        expect_identical(
          grepl(strings$contributors[[clause]], note, fixed = TRUE),
          !all(is.na(case)), info = paste(info, clause))
      }
    }
  }
})

test_that("the methods texts know each figure that prints quartiles, by the
           parameter that shows its table", {
  parameters <- unique(report_tables)
  for (figure in printed_pooled_figures()) {
    side <- if (figure$report == "Partner-Report") "_ref" else ""
    held <- stats::setNames(
      data.frame(50),
      paste0(figure$spec$prefix, "q2", figure$spec$suffix, side))
    dataset <- stats::setNames(list(held), figure$case$slot)
    own <- parameters == report_tables[[figure$case$label]]
    shown <- function(on) {
      report_shows_quartiles(dataset, as.list(stats::setNames(on, parameters)),
                             suffix = side)
    }
    expect_identical(shown(own), !is.null(printed_quartiles(figure)),
                     info = figure$name)
    expect_false(shown(!own), info = figure$name)
  }
  # The two tables of resistances by infectious agent print the reporting
  # groups or the whole ontology, each from a table of its own.
  on <- as.list(stats::setNames(rep(TRUE, length(parameters)), parameters))
  for (stem in c("abr_infection_rate", "infectious_agent_resistance_rate")) {
    dataset <- stats::setNames(
      list(data.frame(q2 = NA_real_), data.frame(q2 = 50)),
      paste0(stem, c("_table", "_ontology_table")))
    expect_false(report_shows_quartiles(dataset, on), info = stem)
    expect_true(report_shows_quartiles(dataset, on, rows = "ontology"),
                info = stem)
  }
  # NEOIPC-PERMANENT(dataset-format): the table of resistance under the name
  # that a dataset of an earlier release has for it; see
  # `report_shows_quartiles()` in reports/common/interval-flags.R.
  expect_true(report_shows_quartiles(
    list(organism_resistance_rate_table = data.frame(q2 = 50)), on))
})

test_that("a column without a width ends no render: the table keeps the widths it
           has, and the log names the column", {
  # The functions with a log that this test reads.
  said <- character(0)
  read <- new.env(parent = environment(column_widths))
  read$logWarn <- function(message, ...) said <<- c(said, message)
  for (name in c("column_widths", "leave_out_empty_quartiles",
                 "room_for_few_departments")) {
    logged <- get(name)
    environment(logged) <- read
    assign(name, logged, envir = read)
  }
  tbl <- gt::gt(data.frame(name = "a", pooled = 1, taxon_own = "species",
                           q1 = NA_real_, q2 = NA_real_, q3 = NA_real_,
                           resistant_in_few_departments = TRUE)) |>
    gt::cols_hide("resistant_in_few_departments") |>
    gt::cols_width(name ~ gt::pct(40), pooled ~ gt::pct(12),
                   q1 ~ gt::pct(16), q2 ~ gt::pct(16), q3 ~ gt::pct(16))
  names_taxon <- "A table prints a column without a width in percent: taxon_own"
  without <- read$leave_out_empty_quartiles(tbl, list(), list(c("q1", "q2", "q3")))
  expect_identical(as.character(said), names_taxon)
  # The empty quartiles are gone all the same.
  head <- without$`_boxhead`
  expect_identical(head$var[head$type == "default"],
                   c("name", "pooled", "taxon_own"))
  expect_identical(
    unlist(head$column_width[head$var %in% c("name", "pooled")]),
    c("40%", "12%"))
  said <- character(0)
  sR <- list(resistant_in_few_departments = "In 1 or 2 departments")
  expect_identical(
    read$room_for_few_departments(tbl, sR, column = "pooled"), tbl)
  expect_identical(as.character(said), names_taxon)
  # A table without such a row is not asked for its widths.
  said <- character(0)
  unmarked <- tbl
  unmarked$`_data`$resistant_in_few_departments <- FALSE
  expect_identical(
    read$room_for_few_departments(unmarked, sR, column = "pooled"), unmarked)
  expect_length(said, 0L)
})
