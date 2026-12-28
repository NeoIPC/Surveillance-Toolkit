# The "Comparison with reference data" boxes as a reader of the Partner Report
# gets them: which table each stands beneath, and that it speaks of that table's
# rows. The whole report is knitted over one department that departs from the
# reference in every table, in other rows of each, so a box that reads another
# table's states, takes another measure's heading, or does not print at all
# shows here. What the texts say in each state is the concern of
# `test-callout-composition.R` and `test-interpretation-direction.R`.
#
#   Rscript reports/tests/run-report-tests.R

# `rows` of a benchmark's table at one side of a reference that runs from 1 to 3
# around 2, or, for "far_high" and "far_zero", of one without quartiles.
# `measure` names the columns' measure where the table holds several.
place_rows <- function(benchmark, table, rows, side, measure = "") {
  data <- benchmark[[table]]
  stopifnot(any(rows))
  own <- c(zero = 0, far_zero = 0, low = 0.5, inside = 2, high = 9,
           far_high = 60)[[side]]
  quartiles <- if (startsWith(side, "far_")) rep(NA_real_, 3) else c(1, 2, 3)
  values <- c(pooled_own = own, rate_own = own, ci_lower_own = own / 1.5,
              ci_upper_own = own * 1.5 + 0.1, pooled_ref = 2,
              ci_lower_ref = 1.8, ci_upper_ref = 2.2, q1_ref = quartiles[[1]],
              q2_ref = quartiles[[2]], q3_ref = quartiles[[3]])
  names(values) <- sub("_(own|ref)$", paste0(measure, "_\\1"), names(values))
  for (column in intersect(names(values), names(data)))
    data[[column]][rows] <- values[[column]]
  # The engine's flags for a pooled figure too uncertain to judge by.
  for (flag in intersect(paste0(c("no_interval", "df_low", "sparse_data"),
                                measure, "_ref"), names(data)))
    data[[flag]][rows] <- FALSE
  for (count in intersect(c("n_own", "days_own"), names(data)))
    data[[count]][rows] <- if (own == 0) 0L else 5L
  for (total in intersect(c("total_own", "tested_own", "followup_n_own",
                            "total_n_own"), names(data)))
    data[[total]][rows] <- 10L
  benchmark[[table]] <- data
  benchmark
}

# A department outside the reference in every table, in the rows named here
# alone.
outlying_department <- function() {
  inside <- function(benchmark, table, measure = "") {
    place_rows(benchmark, table, rep(TRUE, nrow(benchmark[[table]])),
               "inside", measure)
  }
  at <- function(benchmark, table, column, sides) {
    for (key in names(sides))
      benchmark <- place_rows(benchmark, table,
                              as.character(benchmark[[table]][[column]]) %in% key,
                              sides[[key]])
    benchmark
  }
  benchmark <- withheld_base()$benchmark |>
    inside("infectious_agent_detection_rate_per_agent_table") |>
    inside("abr_infection_rate_table") |>
    inside("usage_density_rate_table") |>
    inside("antibiotic_utilization_table") |>
    inside("antibiotic_utilization_table", measure = "_share") |>
    at("incidence_density_rate_table", "inf",
       c(si = "zero", bsi = "zero", hap = "zero", nec = "high")) |>
    at("dev_ass_incidence_density_rate_table", "dev",
       c(pvc = "far_high", cvc = "far_zero")) |>
    at("secondary_bsi_rate_table", "event_type_key", c(nec = "high", ssi = "high")) |>
    at("infectious_agent_detection_rate_per_agent_table", "node_id",
       c("gram-positive-cocci" = "low")) |>
    at("infectious_agent_detection_rate_per_inf_type_table", "inf", c(hap = "high")) |>
    at("resistance_test_rate_table", "abr", c(mrsa = "low")) |>
    at("usage_density_rate_table", "factor", c(kangaroo_care = "low"))
  resistance <- benchmark$abr_infection_rate_table
  benchmark <- place_rows(benchmark, "abr_infection_rate_table",
                          resistance$level == 0L & resistance$abr == "cor", "high")
  # The row of the substances without a group of the classification.
  groups <- benchmark$antibiotic_utilization_table$row_type == "atc5" &
    is.na(benchmark$antibiotic_utilization_table$atc5_group)
  # The two measures of this table stand apart, so that neither can be listed
  # by the states of the other.
  benchmark <- benchmark |>
    place_rows("antibiotic_utilization_table", groups, "high") |>
    place_rows("antibiotic_utilization_table", groups, "far_high", measure = "_share")
  benchmark$surgery_rate_table <- readRDS(file.path(
    testthat::test_path(), "..", "fixtures", "surgery-tables.rds"
  ))$benchmark$with_share_outliers$surgery_rate_table
  benchmark
}

every_table <- list(includeResistantPathogenInfectionRateTable = TRUE,
                    includeOrganismResistanceRateTable = TRUE,
                    includeAntibioticResistanceTestRateTable = TRUE)

test_that("each box stands beneath its table and speaks of that table's rows", {
  report <- knit_partner_report(
    outlying_department(), c(every_table, includeOutlierInterpretation = TRUE))
  expect_null(report$message)
  boxes <- knitted_comparisons(report)
  # The heading, each list's opening words, its rows, and how the texts begin.
  above <- "The following metrics are above the 75th percentile"
  below <- "The following metrics are below the 25th percentile"
  expected <- list(
    "tbl-incidence-density-rates" = c(
      above, "- NEC", "No severe infections", "The necrotizing enterocolitis rate"),
    "tbl-device-associated-incidence-density-rates" = c(
      "The following metrics are above the confidence interval of the pooled rate",
      "- PVC-associated sepsis/BSI: 60.0, upper limit 2.2",
      "The following metrics are below a tenth of the pooled rate",
      "- CVC-associated sepsis/BSI", "The CVC-associated sepsis/BSI rate"),
    "tbl-secondary-bsi-rates" = c(
      above, "- NEC", "- SSI", "Secondary bloodstream infection rates"),
    "tbl-agent-per-infection-rate" = c(
      below, "- Gram-positive cocci", "The values for \"Gram-positive cocci\""),
    "tbl-abr-infection-rate" = c(
      above, "- Colistin resistance (COLR): Total", "Elevated colistin resistance"),
    "tbl-infectious-agent-detection-rate" = c(
      above, "- Pneumonia", "Higher positive shares"),
    "tbl-resistance-test-rate" = c(
      below, "- Methicillin-resistant Staphylococcus aureus (MRSA)",
      "Low resistance testing rates"),
    "tbl-risk-density-rates" = c(
      below, "- Kangaroo care", "Low kangaroo mother care"),
    "tbl-antibiotic-utilization" = c(
      above, "- No ATC group", paste(
        "For each of the following groups, the share of the patients given any",
        "antibiotic who were given one of the group is above the confidence",
        "interval of the pooled share"),
      "- No ATC group: 60.0, upper limit 2.2"),
    "tbl-surgical-procedure-rates" = c(
      "The share of patients operated on is above the reference range",
      "The share of patients operated on is below the reference range"))
  expect_setequal(names(boxes), names(expected))
  for (table in intersect(names(expected), names(boxes))) {
    box <- boxes[[table]]
    expect_identical(box[[1]], "##  Comparison with reference data", info = table)
    expect_length(box[-1], length(expected[[table]]))
    expect_true(all(startsWith(box[-1], expected[[table]])),
                info = paste(c(table, box), collapse = "\n"))
  }
  # A figure of 0 reaches its text without reference quartiles as well.
  devices <- boxes[["tbl-device-associated-incidence-density-rates"]]
  expect_match(utils::tail(devices, 1L), paste0(
    "No such infection was recorded\\..+",
    "The PVC-associated sepsis/BSI rate is above the pooled reference rate"))
})

test_that("a box says that there are no quartiles only of a row that prints none", {
  # The reference withholds one quartile of two rows and all three of a third.
  # Each of the department's figures lies above its row's third quartile and
  # above its pooled interval.
  marks <- function(factor, parts) lapply(parts, function(part)
    list(table = "usage_density_rate_table", part = part,
         keys = c(factor = factor)))
  report <- knit_partner_report(
    withheld_marked_benchmark("rates", c(
      marks("vs", "q1"), marks("probiotic", "q3"),
      marks("cvc", c("q1", "q2", "q3")))),
    list(includeOutlierInterpretation = TRUE))
  expect_null(report$message)
  box <- knitted_comparisons(report)[["tbl-risk-density-rates"]]
  framed <- grep("^The following metrics", box)
  expect_length(framed, 2L)
  expect_match(box[framed], "above the 75th percentile|gives no quartiles for them")
  # The bullets beneath each of the two.
  beneath <- function(at) {
    after <- box[-seq_len(at)]
    after[cumsum(!startsWith(after, "- ")) == 0L]
  }
  expect_true("- Any ventilatory support" %in% beneath(framed[[1L]]))
  expect_identical(beneath(framed[[2L]]), "- CVC: 2.6, upper limit 2.0")
  expect_no_match(box, "robiotic")
})

test_that("a report without the comparison texts prints no box", {
  report <- knit_partner_report(outlying_department(), every_table)
  expect_null(report$message)
  expect_true("tbl-surgical-procedure-rates" %in% knitted_tables(report))
  expect_length(knitted_comparisons(report), 0L)
})
