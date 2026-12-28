# What a "Comparison with reference data" callout holds as a whole. Every metric
# outside the reference stands once in the list of its direction, a total among
# them, under the name its own table gives it, and is then spoken of by a text
# of its group or by the general sentence, so that no excess passes without a
# word. A text says "reference range" only of metrics that the range judges, and
# nothing of a metric whose place is unknown. The cases read the report's own
# strings, functions, and grouping registry.
#
#   Rscript reports/tests/run-report-tests.R

if (!requireNamespace("gt", quietly = TRUE)) {
  rlang::abort(
    "gt is required to build the tables these tests read",
    class = "neoipc_test_package_missing")
}

setup_code <- knitr::purl(report_path("Partner-Report", "_setup.qmd"),
                          quiet = TRUE, output = tempfile(fileext = ".R"))
setup_functions <- local({
  assigned <- Filter(function(x) is.call(x) && identical(x[[1]], as.name("<-")) &&
                       is.name(x[[2]]) && is.call(x[[3]]) &&
                       identical(x[[3]][[1]], as.name("function")),
                     as.list(parse(setup_code)))
  vapply(assigned, function(x) as.character(x[[2]]), character(1))
})

# Installs every function of the report's setup with the grouping registry, runs
# `code`, and leaves the global environment as it was.
with_callouts <- function(code) {
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup("Partner-Report", "none")
  for (name in c(setup_functions, "outlier_groupings"))
    setup_definition("Partner-Report", name, src = setup_code)
  detection_rate_engine <<- TRUE
  for (name in grep("^pairing_", names(sR$outlier), value = TRUE))
    for (ref in c("paired_ref", "primary_paired_ref", "secondary_paired_ref",
                  "fallback_paired_ref"))
      sR$outlier[[name]][[ref]] <<- ""
  code()
}

states <- function(...) factor(c(...), levels = metric_state_levels)
# `state_map` with the metrics whose own figure is 0, as classify_metrics()
# hands them over.
with_zeros <- function(state_map, metrics)
  structure(state_map, at_zero = metrics)
callout <- function(table, ..., at_zero = NULL) format_outlier_text(
  group_outliers(with_zeros(states(...), at_zero), table, sR, list()), sR)
usage <- "usage_density_rate_table"

# The lines of `text` that are bullets, without their dash.
bullets <- function(text)
  sub("^- ", "", grep("^- ", strsplit(text, "\n", fixed = TRUE)[[1]], value = TRUE))
general <- function(...) paste0(
  "The values for ", paste0('"', c(...), '"', collapse = " and "),
  " differ from the reference population and should be reviewed")

# ── Lists and the general sentence ──────────────────────────────────

test_that("an excess in a total stands in the callout beside whatever its parts do", {
  with_callouts(function() {
    text <- callout(usage, vs = "above_q3", inv = "below_q1", niv = "q1_to_q2")
    expect_setequal(bullets(text), c("Any ventilatory support", "INV"))
    expect_match(text, general("Any ventilatory support", "INV"), fixed = TRUE)
    # A text on the parts does not speak of the total.
    text <- callout(usage, ab = "above_q3", a = "below_q1", w = "q1_to_q2",
                    r = "q1_to_q2")
    expect_setequal(bullets(text), c("Any antibiotic", "Access"))
    expect_match(text, sR$outlier$antibiotic_rate_interpretation_gradient_ascending,
                 fixed = TRUE)
    expect_match(text, general("Any antibiotic"), fixed = TRUE)
  })
})

test_that("each table names its metrics itself", {
  with_callouts(function() {
    # The names of the rows that the callout can list, as each table prints
    # them, "Any" under "Ventilatory support" written out, and the rows under
    # "Antibiotics, share of all days of therapy (%)" too, whose names would
    # stand there twice.
    printed <- list(
      usage_density_rate_table = c(
        cvc = "CVC", pvc = "PVC", vs = "Any ventilatory support", inv = "INV",
        niv = "NIV", human_milk = "Human milk", probiotic = "Probiotics",
        kangaroo_care = "Kangaroo care", ab = "Any antibiotic", a = "Access",
        w = "Watch", r = "Reserve", nc = "Not classified",
        access_share = "Access, share of all days of therapy",
        watch_share = "Watch, share of all days of therapy",
        reserve_share = "Reserve, share of all days of therapy"),
      dev_ass_incidence_density_rate_table = c(
        cvc = "CVC-associated sepsis/BSI", pvc = "PVC-associated sepsis/BSI",
        vs = "Any ventilatory support-associated pneumonia",
        inv = "INV-associated pneumonia", niv = "NIV-associated pneumonia"))
    for (table in names(printed)) {
      rows <- names(printed[[table]])
      expect_setequal(
        bullets(callout(table, stats::setNames(rep("above_q3", length(rows)), rows))),
        printed[[table]])
    }
    # A name that only another table gives is no name of this one's row.
    expect_identical(
      localize_metric_name("vs", list(`tbl-risk-density-rates` = list(vs = "use")),
                           "dev_ass_incidence_density_rate_table"), "vs")
  })
})

test_that("a row that two names of the registry reach is listed once", {
  with_callouts(function() {
    expect_identical(
      bullets(callout("infectious_agent_detection_rate_per_agent_table",
                      enterobacterales = "above_q3")), "Enterobacterales")
  })
})

# NEOIPC-PERMANENT(dataset-format): a stored dataset can hold the share over
# all infection types; see group_outliers().
test_that("a stored share over all infection types is in no list, whatever its direction", {
  with_callouts(function() {
    table <- "infectious_agent_detection_rate_per_inf_type_table"
    for (state in unlist(outlier_directions)) {
      expect_identical(callout(table, all = state), "", info = state)
      text <- callout(table, all = state, bsi = state)
      expect_identical(bullets(text), "Primary sepsis/BSI", info = state)
      expect_identical(text, callout(table, bsi = state), info = state)
    }
  })
})

test_that("the lists stand in the order of the directions, each under its own text", {
  with_callouts(function() {
    text <- callout("incidence_density_rate_table", nec = "extreme_below_pooled",
                    si = "below_q1", hap = "above_pooled", bsi = "above_q3")
    heads <- unlist(sR$outlier[paste0("framing_", names(outlier_directions))])
    expect_length(heads, 4L)
    at <- vapply(heads, function(head) regexpr(head, text, fixed = TRUE)[1L], 1)
    expect_true(all(at > 0) && !is.unsorted(at))
    expect_identical(bullets(text), c("Primary sepsis/BSI", "Pneumonia",
                                      "Severe infection", "NEC"))
    # A rate judged by the pooled rate has a callout even where it is alone.
    expect_true(has_outliers(states(hap = "above_pooled")))
  })
})

test_that("a metric above the pooled interval stands with its figure and the limit", {
  with_callouts(function() {
    # One metric of a group, one that no group claims, and one that the
    # quartiles judge, whose list needs no limit.
    map <- structure(
      states(bsi = "above_pooled", nec = "above_q3", other = "above_pooled"),
      figures = list(own = c(4.2, 9, 1234.5), upper = c(2.9, 3, 1000)))
    text <- format_outlier_text(
      group_outliers(map, "incidence_density_rate_table", sR, list()), sR)
    expect_identical(bullets(text), c(
      "NEC", "Primary sepsis/BSI: 4.2, upper limit 2.9",
      "Other: 1234.5, upper limit 1000.0"))
    # Only the list carries the numbers, not the sentences beneath it.
    expect_identical(lengths(gregexpr("upper limit", text, fixed = TRUE)), 2L)
  })
})

test_that("a total of zero is told as the fact and what it depends on", {
  with_callouts(function() {
    text <- callout("incidence_density_rate_table", si = "zero", bsi = "zero",
                    hap = "zero", nec = "q1_to_q2")
    expect_identical(text, paste(
      "No severe infections (primary sepsis/BSI or pneumonia) were recorded",
      "during the surveillance period. How much this says depends on how",
      "completely infections were recorded, on the number of patients, and on",
      "how long surveillance has run."))
    text <- callout("dev_ass_incidence_density_rate_table", vs = "zero",
                    inv = "zero", niv = "zero")
    expect_identical(text, paste(
      "No infections associated with ventilatory support were recorded during",
      "the surveillance period. How much this says depends on how completely",
      "infections were recorded and on the number of days of ventilatory",
      "support."))
    for (use in list(c("ab", "antibiotic exposure", "antibiotics were"),
                     c("vs", "ventilatory support", "ventilatory support was")))
      expect_identical(
        callout(usage, stats::setNames("zero", use[[1]])), paste0(
          "No ", use[[2]], " was recorded during the surveillance period. How ",
          "much this says depends on how completely ", use[[3]],
          " recorded, on the number of patients, and on how long ",
          "surveillance has run."))
  })
})

test_that("a total of zero is told so without reference quartiles as well", {
  with_callouts(function() {
    # Judged by the pooled rate, or not judged at all beside a part that is.
    for (total in c("extreme_below_pooled", "no_benchmark")) {
      rows <- c(si = total, bsi = "extreme_below_pooled", hap = "extreme_below_pooled")
      expect_identical(
        callout("incidence_density_rate_table", rows, at_zero = names(rows)),
        sR$outlier$severe_infection_si_zero, info = total)
    }
    # A low rate that is not 0 has recorded infections and no such sentence.
    expect_no_match(callout("incidence_density_rate_table", si = "extreme_below_pooled"),
                    "No severe infections", fixed = TRUE)
  })
})

test_that("an excess stands before the sentence on a total of zero", {
  with_callouts(function() {
    # The parts of the total are 0 with it and need no list of their own.
    text <- callout("incidence_density_rate_table", si = "zero", bsi = "zero",
                    bsi_recognized = "zero", bsi_commensal = "zero",
                    bsi_clinical = "zero", hap = "zero", nec = "above_q3")
    expect_identical(bullets(text), "NEC")
    expect_true(startsWith(text, sR$outlier$framing_above_q3))
    expect_match(text, sR$outlier$severe_infection_si_zero, fixed = TRUE)
    text <- callout("dev_ass_incidence_density_rate_table", vs = "zero",
                    inv = "zero", niv = "zero", cvc = "above_pooled",
                    pvc = "below_q1")
    at <- vapply(c("framing_above_pooled", "dev_ass_ventilatory_support_vs_zero",
                   "framing_below_q1"), function(key)
                     regexpr(sR$outlier[[key]], text, fixed = TRUE)[1L], 1)
    expect_true(all(at > 0) && !is.unsorted(at))
    text <- callout(usage, ab = "zero", a = "zero", w = "zero", nc = "zero")
    expect_identical(text, sR$outlier$antibiotic_rate_ab_zero)
  })
})

test_that("the kinds of an infection are named only where one was recorded", {
  with_callouts(function() {
    text <- callout("incidence_density_rate_table", si = "above_q3",
                    bsi = "above_q3", bsi_clinical = "above_q3", hap = "q1_to_q2",
                    nec = "above_q3", nec_medical = "above_q3")
    expect_identical(bullets(text), c("Severe infection", "Primary sepsis/BSI",
                                      "Clinical sepsis", "NEC", "Medical NEC"))
    expect_match(text, general("Clinical sepsis", "Medical NEC"), fixed = TRUE)
    # The text on an infection that was not recorded holds for its kinds.
    text <- callout("incidence_density_rate_table", si = "q1_to_q2",
                    bsi = "zero", bsi_clinical = "zero", hap = "q1_to_q2",
                    nec = "zero", nec_medical = "zero")
    expect_identical(bullets(text), c("Primary sepsis/BSI", "Clinical sepsis",
                                      "NEC", "Medical NEC"))
    expect_no_match(text, "The values for", fixed = TRUE)
  })
})

test_that("a rate of zero is not credited to prevention or sent to an empty table", {
  with_callouts(function() {
    ref_detection_table <<- " (DETECTION)"
    ref_dev_ass_table <<- " (DEVICES)"
    alone <- function(table, row, state, at_zero = NULL) callout(
      table, stats::setNames(state, row), at_zero = at_zero)
    tables <- list(incidence_density_rate_table = c("bsi", "hap", "nec"),
                   dev_ass_incidence_density_rate_table =
                     c("cvc", "pvc", "vs", "inv", "niv"))
    sober <- sR$outlier$composed$action_none_recorded
    for (table in names(tables)) for (row in tables[[table]]) {
      if (row != "vs") for (case in list(
        alone(table, row, "zero"),
        alone(table, row, "extreme_below_pooled", at_zero = row))) {
        expect_match(case, sober, fixed = TRUE, info = row)
        expect_no_match(case, "Possible reasons|DETECTION|chance", info = row)
      }
      # A low rate above 0 keeps its reasons.
      low <- alone(table, row, "below_q1")
      expect_no_match(low, sober, fixed = TRUE, info = row)
      expect_match(low, "Possible reasons are ", fixed = TRUE, info = row)
    }
    # Two catheters share a text only where neither or both are at 0.
    both <- function(...) callout("dev_ass_incidence_density_rate_table", ...)
    expect_identical(lengths(gregexpr(sober, both(cvc = "zero", pvc = "zero"),
                                      fixed = TRUE)), 1L)
    text <- both(cvc = "zero", pvc = "below_q1")
    expect_no_match(text, "similar pattern", fixed = TRUE)
    expect_match(text, sober, fixed = TRUE)
  })
})

# ── Every state of every group ──────────────────────────────────────

# The groups with the rows that decide their texts. Severe infections, NEC, and
# the devices read other tables too; `test-interpretation-direction.R` plays
# those.
group_rows <- list(
  usage_density_rate_table = list(
    c("cvc", "pvc"), c("vs", "inv", "niv"), c("human_milk", "probiotic"),
    c("ab", "a", "w", "r"), "kangaroo_care"),
  secondary_bsi_rate_table = list(c("nec", "hap", "ssi")),
  infectious_agent_detection_rate_per_inf_type_table = list(c("bsi", "hap", "ssi")),
  infectious_agent_detection_rate_per_agent_ontology_table = list(
    c("neoipc|63", "neoipc|64", "lpsn|species/staphylococcus-aureus"),
    c("lpsn|order/enterobacterales", "lpsn|genus/klebsiella")),
  abr_infection_rate_table = list(
    c("3gcr:total", "car:total", "cor:total"),
    c("mrsa:gram-positive-cocci", "vre:gram-positive-cocci")),
  resistance_test_rate_table = list(c("3gcr:routine", "car:routine", "car:if_3gcr")))

# What each text speaks of, read off its words: the results it explains, each
# with the side on which it does, or the state where its words fit no other.
# "any" stands for a text that says where the metric is whatever the side. The
# report's functions say the same of themselves, and a wrong claim there would
# let a result pass without a word.
speaks_of <- local({
  aware <- c("a", "w", "r")
  types <- c("bsi", "hap", "ssi")
  tests <- c("3gcr:routine", "car:routine", "car:if_3gcr")
  side <- function(side, rows) stats::setNames(rep(side, length(rows)), rows)
  abx <- "antibiotic_rate_interpretation_"
  agent <- "agent_detection_per_inf_type_interpretation_"
  milk <- "intestinal_microbiome_interpretation_"
  texts <- list(
    side("high", aware), side("low", aware), side("any", aware),
    side("any", aware), side("high", "r"), side("high", c("w", "r")),
    side("high", "w"), side("low", "w"),
    side("high", types), side("low", types), side("high", types),
    side("low", types),
    side("high", c("human_milk", "probiotic")),
    side("low", c("human_milk", "probiotic")),
    c(human_milk = "high", probiotic = "low"),
    c(human_milk = "low", probiotic = "high"),
    side("high", "human_milk"), side("low", "human_milk"),
    side("high", "probiotic"), side("low", "probiotic"),
    side("high", "kangaroo_care"), side("low", "kangaroo_care"),
    side("high", tests), side("low", tests),
    side("above_q3", c("nec", "hap", "ssi")),
    side("low", "neoipc|63"), side("high", "neoipc|63"),
    side("high", "neoipc|64"),
    side("high", "lpsn|order/enterobacterales"),
    side("low", "lpsn|order/enterobacterales"),
    side("high", "3gcr:total"), side("high", "3gcr:total"),
    side("high", "3gcr:total"), side("high", c("3gcr:total", "car:total")),
    side("high", "cor:total"), side("high", "mrsa:gram-positive-cocci"),
    side("high", "vre:gram-positive-cocci"))
  names(texts) <- c(
    paste0(abx, c("all_above", "all_below", "gradient_ascending",
                  "gradient_descending", "reserve_isolated_high",
                  "review_resistance", "watch_high", "watch_low")),
    paste0(agent, c("all_above", "all_below", "some_above", "some_below"),
           "_engine"),
    paste0(milk, c("both_above", "both_below", "hm_high_pro_low",
                   "hm_low_pro_high", "hm_high", "hm_low", "pro_high",
                   "pro_low")),
    paste0("kangaroo_care_interpretation_", c("high", "low")),
    paste0("resistance_test_interpretation_routine_", c("high", "low")),
    "secondary_bsi_interpretation_multiple_above",
    paste0("agent_staphylococci_", c("cns_low", "cns_high", "cops_high")),
    paste0("agent_enterobacterales_", c("high", "low")),
    paste0("abr_gram_negative_", c("3gcr_high_only", "3gcr_high_car_unknown",
                                   "3gcr_high_car_no_quartiles",
                                   "3gcr_and_car_high", "cor_high")),
    paste0("abr_gram_positive_", c("mrsa_high", "vre_high")))
  for (key in c("both_above", "both_below", "cvc_high_pvc_low",
                "pvc_high_cvc_low"))
    texts[[paste0("vascular_catheter_interpretation_", key)]] <-
      side("any", c("cvc", "pvc"))
  for (key in c("all_above", "all_below", "inv_high_niv_low",
                "inv_high_niv_mid", "niv_high_inv_low", "niv_high_inv_mid"))
    texts[[paste0("ventilatory_support_interpretation_", key)]] <-
      side("any", c("inv", "niv"))
  texts
})

# Those of the metrics of `state` that one of `texts` explains.
explained_by <- function(texts, state) {
  keys <- names(speaks_of)[match(texts, unlist(sR$outlier[names(speaks_of)]))]
  stopifnot(!anyNA(keys))
  Filter(function(metric) any(vapply(speaks_of[keys], function(sides)
    metric %in% names(sides) &&
      sides[[metric]] %in% c("any", state[[metric]], coarse_state(state[[metric]])),
    logical(1))), names(state))
}

test_that("the table of what each text speaks of holds every text", {
  with_callouts(function() {
    keys <- grep("_interpretation_|^agent_(staph|entero)|^abr_gram_",
                 names(sR$outlier), value = TRUE)
    # The texts on the measure that datasets stored before the engine carry
    # stand beside the engine's, for the same results.
    older <- sub("_engine$", "", grep("_engine$", keys, value = TRUE))
    expect_setequal(setdiff(keys, older), names(speaks_of))
  })
})

test_that("a text begins with the result it speaks of", {
  with_callouts(function() {
    begins <- c(
      agent_staphylococci_cns_low = "Low coagulase-negative staphylococci",
      agent_staphylococci_cns_high = "Elevated coagulase-negative staphylococci",
      agent_staphylococci_cops_high = "Elevated coagulase-positive staphylococci",
      agent_enterobacterales_low = "Low Enterobacterales",
      agent_enterobacterales_high = "Elevated Enterobacterales",
      abr_gram_negative_3gcr_high_only =
        "Elevated third-generation cephalosporin resistance (3GCR) without",
      abr_gram_negative_3gcr_and_car_high =
        "Both third-generation cephalosporin resistance (3GCR) and carbapenem",
      abr_gram_negative_cor_high = "Elevated colistin resistance",
      abr_gram_positive_mrsa_high = "Elevated methicillin-resistant",
      abr_gram_positive_vre_high = "Elevated vancomycin-resistant",
      kangaroo_care_interpretation_low = "Low kangaroo mother care",
      kangaroo_care_interpretation_high = "High uptake of kangaroo mother care",
      resistance_test_interpretation_routine_low = "Low resistance testing rates",
      resistance_test_interpretation_routine_high = "High resistance testing rates",
      intestinal_microbiome_interpretation_hm_low = "Low human milk feeding",
      intestinal_microbiome_interpretation_hm_high = "High human milk feeding",
      intestinal_microbiome_interpretation_pro_low = "Low probiotic use",
      intestinal_microbiome_interpretation_pro_high = "High probiotic use",
      agent_detection_per_inf_type_interpretation_some_below_engine =
        "Lower positive shares",
      agent_detection_per_inf_type_interpretation_some_above_engine =
        "Higher positive shares",
      agent_detection_per_inf_type_interpretation_all_below_engine =
        "Positive shares are below",
      agent_detection_per_inf_type_interpretation_all_above_engine =
        "Positive shares are above",
      antibiotic_rate_interpretation_all_below = "All AWaRe components are below",
      antibiotic_rate_interpretation_all_above = "All AWaRe components are above",
      antibiotic_rate_interpretation_watch_low = "Low Watch-group exposure",
      antibiotic_rate_interpretation_watch_high = "Elevated Watch-group exposure",
      antibiotic_rate_interpretation_reserve_isolated_high =
        "AWaRe Reserve-group exposure is elevated")
    for (key in names(begins))
      expect_true(startsWith(sR$outlier[[key]], begins[[key]]), info = key)
  })
})

test_that("no metric outside the reference passes unlisted or without a word", {
  with_callouts(function() {
    outside <- unlist(outlier_directions)
    played <- c("above_q3", "below_q1", "q1_to_q2", "above_pooled",
                "extreme_below_pooled", "no_benchmark")
    wrong <- character(0)
    for (table in names(group_rows)) for (rows in group_rows[[table]]) {
      cases <- expand.grid(rep(list(played), length(rows)), stringsAsFactors = FALSE)
      groups <- Filter(function(g) any(rows %in% ia_fold_identifier(g$metrics)),
                       outlier_groupings[[table]])
      expect_length(groups, 1L)
      names_of <- vapply(rows, localize_metric_name, "", sR = sR, table_name = table)
      for (i in seq_len(nrow(cases))) {
        state <- stats::setNames(unlist(cases[i, ]), rows)
        out <- names(state)[state %in% outside]
        composed <- compose_group_text(groups[[1L]], states(state), sR, list(), table)
        texts <- groups[[1L]]$interpret(states(state), sR, list())
        spoken <- explained_by(texts, state)
        holds <- c(
          "listed" = setequal(unlist(composed$listed), names_of[out]),
          "listed once" = !anyDuplicated(unlist(composed$listed)),
          "explained or named" =
            setequal(composed$unexplained, names_of[setdiff(out, spoken)]),
          "a range only where one judges" =
            !any(grepl("reference range", texts, fixed = TRUE)) ||
            all(state[intersect(spoken, rows)] %in%
                  c("above_q3", "below_q1", "q1_to_q2")))
        if (!all(holds))
          wrong <- c(wrong, paste(table, paste(rows, state, collapse = ", "), ":",
                                  paste(names(holds)[!holds], collapse = ", ")))
      }
    }
    expect_identical(wrong, character(0))
  })
})

# ── What a text may claim ───────────────────────────────────────────

test_that("no text calls care or prevention effective", {
  with_callouts(function() {
    texts <- unlist(sR$outlier)
    # The one text left with the word speaks of antibiotics, and says where to
    # read which of them work.
    expect_identical(names(texts)[grepl("effective", texts, ignore.case = TRUE)],
                     "abr_gram_negative_3gcr_high_only")
  })
})

test_that("a low rate is laid to no reason alone, whatever stands beside it", {
  with_callouts(function() {
    # Every infection's rate low beside every place of the other rates and of
    # the use of the devices: wherever a text says that a rate is low, the
    # reasons that every rate can have follow before the next one is spoken of.
    ref_detection_table <<- " (DETECTION)"
    places <- c("above_q3", "below_q1", "q1_to_q2", "extreme_below_pooled", "no_benchmark")
    devices <- c("cvc", "pvc", "vs", "inv", "niv")
    wrong <- character(0)
    for (rate in places) for (use in places) {
      registry <- list(
        dev_ass_incidence_density_rate_table = states(stats::setNames(rep(rate, 5), devices)),
        usage_density_rate_table = states(stats::setNames(rep(use, 7), c(
          devices, "human_milk", "probiotic"))))
      low <- function(rows) states(stats::setNames(rep("below_q1", length(rows)), rows))
      texts <- c(
        interpret_severe_infection(low(c("si", "bsi", "hap")), sR, registry),
        interpret_nec(low("nec"), sR, registry),
        interpret_dev_ass_vascular_catheter(low(devices), sR, registry),
        interpret_dev_ass_ventilatory_support(low(devices), sR, registry))
      expect_length(texts, 6L)
      whole <- grepl(paste0("Possible reasons are [^.]+, case mix, (diagnostic practices, )?",
                            "and chance\\."), texts) &
        grepl("diagnostic practices", texts, fixed = TRUE)
      wrong <- c(wrong, texts[!whole])
    }
    expect_identical(unique(wrong), character(0))
    expect_no_match(unlist(sR$outlier), "\\bconfirm\\b", ignore.case = TRUE)
    # The texts on a low share of one infectious agent stand as a whole. Such a
    # share is low where other infectious agents are frequent as well.
    for (agent in c("staphylococci_cns", "enterobacterales"))
      expect_match(
        sR$outlier[[paste0("agent_", agent, "_low")]], paste0(
          "may reflect [^.]*fewer [^.,]+ infections, ",
          "more infections with other infectious agents, ",
          "case mix[^.]*, or chance\\."), info = agent)
  })
})

test_that("the text on 3GCR draws no conclusion on carbapenems", {
  with_callouts(function() {
    says <- function(car) paste(interpret_abr_gram_negative(
      states("3gcr:total" = "above_q3", "car:total" = car), sR), collapse = " ")
    for (car in metric_state_levels) {
      coarse <- coarse_state(car)
      expect_identical(
        grepl("without a corresponding elevation of carbapenem resistance",
              says(car), fixed = TRUE), coarse %in% c("low", "mid"), info = car)
      # Without quartiles the table still prints the pooled rate to compare with.
      expect_identical(
        grepl("The reference gives no quartiles for carbapenem resistance.",
              says(car), fixed = TRUE), car == "no_benchmark", info = car)
      expect_identical(
        grepl("could not be compared with the reference", says(car), fixed = TRUE),
        is.na(coarse) && car != "no_benchmark", info = car)
    }
    expect_match(paste(interpret_abr_gram_negative(
      states("3gcr:total" = "above_q3"), sR), collapse = " "),
      "could not be compared with the reference", fixed = TRUE)
    expect_no_match(unlist(sR$outlier), "remain effective for", fixed = TRUE)
  })
})

test_that("the texts on antibiotics speak of groups whose place they know", {
  with_callouts(function() {
    text <- function(key) sR$outlier[[paste0("antibiotic_rate_interpretation_", key)]]
    # "unused" is a group that was not given, whose range begins at 0.
    played <- c("above_q3", "below_q1", "q1_to_q2", "no_benchmark", "unused")
    cases <- expand.grid(a = played, w = played, r = played, stringsAsFactors = FALSE)
    for (i in seq_len(nrow(cases))) {
      case <- unlist(cases[i, ])
      unused <- case == "unused"
      info <- paste(case, collapse = " ")
      case[unused] <- "q1_to_q2"
      says <- interpret_antibiotic_rates(
        with_zeros(states(case), names(case)[unused]), sR)
      place <- stats::setNames(coarse_state(case), names(case))
      ord <- stats::setNames(match(place, c("low", "mid", "high")), names(case))
      isolated <- place[["r"]] %in% "high" &&
        all(place[c("a", "w")] %in% c("low", "mid"))
      expect_identical(text("reserve_isolated_high") %in% says, isolated, info = info)
      # The reason that the note gives is one for the Watch and Reserve groups,
      # and the text on all three groups gives it itself.
      all_high <- all(place %in% "high")
      expect_identical(
        text("review_resistance") %in% says,
        any(place[c("w", "r")] %in% "high") && !all_high, info = info)
      # A shift towards two groups is told only where both were given, and not
      # beside the text on a Reserve group that is high alone.
      ascending <- !anyNA(ord) && ord[["a"]] < ord[["w"]] &&
        ord[["w"]] <= ord[["r"]] && !any(unused[c("w", "r")]) && !isolated
      descending <- !anyNA(ord) && ord[["a"]] > ord[["w"]] &&
        ord[["w"]] >= ord[["r"]] && !unused[["a"]]
      expect_identical(text("gradient_ascending") %in% says, ascending, info = info)
      expect_identical(text("gradient_descending") %in% says, descending, info = info)
      # A gradient between the groups has said already what the texts on the
      # Watch group say; much use of Reserve speaks against conservative
      # prescribing, and the text on all three groups against one of them.
      expect_identical(
        text("watch_low") %in% says,
        place[["w"]] %in% "low" && place[["a"]] %in% c("mid", "high") &&
          !unused[["a"]] && !place[["r"]] %in% "high" && !descending, info = info)
      expect_identical(
        text("watch_high") %in% says,
        place[["w"]] %in% "high" && !ascending && !all_high, info = info)
      # Any of the texts can stand first, so none refers to one before it.
      expect_no_match(says, "^(This|That|These|It) ", info = info)
    }
  })
})

test_that("a text on two uses says where each of them stands", {
  with_callouts(function() {
    # How the text begins by where the first and the second use stand; any other
    # pair of places has no text on both.
    pairs <- list(
      list(c("cvc", "pvc"), interpret_vascular_catheter, c(
        "high high" = "Both CVC and PVC utilization are above the reference range",
        "low low" = "Both CVC and PVC utilization are below the reference range",
        "high low" = "CVC utilization is above the reference range while PVC utilization is below it",
        "low high" = "PVC utilization is above the reference range while CVC utilization is below it")),
      list(c("inv", "niv"), interpret_ventilatory_support, c(
        "high high" = "Both non-invasive and invasive ventilation are above the reference range",
        "low low" = "Both non-invasive and invasive ventilation are below the reference range",
        "high low" = "Invasive ventilation is above the reference range while non-invasive ventilation is below it",
        "high mid" = "Invasive ventilation is above the reference range while non-invasive ventilation is within it",
        "low high" = "Non-invasive ventilation is above the reference range while invasive ventilation is below it",
        "mid high" = "Non-invasive ventilation is above the reference range while invasive ventilation is within it")),
      list(c("human_milk", "probiotic"), interpret_intestinal_microbiome, c(
        "high high" = "Human milk feeding and probiotic use are both above the reference range",
        "low low" = "Human milk feeding and probiotic use are both below the reference range",
        "high low" = "Human milk feeding is above the reference range while probiotic use is below it",
        "low high" = "Human milk feeding is below the reference range while probiotic use is above it")))
    for (pair in pairs) for (first in metric_state_levels) for (second in metric_state_levels) {
      state <- stats::setNames(c(first, second), pair[[1]])
      place <- ifelse(state %in% c("above_pooled", "extreme_below_pooled"), NA,
                      coarse_state(state))
      expected <- pair[[3]][paste(place, collapse = " ")]
      says <- paste(pair[[2]](states(state), sR), collapse = " ")
      info <- paste(pair[[1]], state, collapse = ", ")
      if (is.na(expected))
        expect_no_match(says, "reference range", fixed = TRUE, info = info)
      else expect_true(startsWith(says, expected), info = info)
    }
  })
})

test_that("the text on several primary infection types needs more than one", {
  with_callouts(function() {
    rows <- c("nec", "hap", "ssi")
    cases <- expand.grid(rep(list(c("above_q3", "q1_to_q2", "above_pooled")), 3),
                         stringsAsFactors = FALSE)
    for (i in seq_len(nrow(cases))) {
      state <- stats::setNames(unlist(cases[i, ]), rows)
      expect_identical(length(interpret_secondary_bsi(states(state), sR)) > 0L,
                       sum(state == "above_q3") >= 2L,
                       info = paste(rows, state, collapse = ", "))
    }
  })
})

test_that("one infection type is not all of them", {
  with_callouts(function() {
    says <- function(...) interpret_agent_detection_per_inf_type(states(...), sR)
    across <- "across infection types"
    expect_no_match(says(bsi = "above_q3", hap = "no_benchmark"), across, fixed = TRUE)
    expect_no_match(says(bsi = "below_q1"), across, fixed = TRUE)
    expect_match(says(bsi = "above_q3", hap = "above_q3", ssi = "no_benchmark"),
                 across, fixed = TRUE)
  })
})

# ── A department without a recorded infection ───────────────────────

# The benchmark of the calc fixtures with no infection recorded in the
# department, as neoipcr gives it: a count and a rate of 0 over its days.
without_infections <- function(table) {
  benchmark <- fixture_calc_benchmark_dataset()
  rows <- benchmark[[table]]
  recorded <- !is.na(rows$pooled_own)
  rows$n_own[recorded] <- 0L
  rows$pooled_own[recorded] <- 0
  benchmark[[table]] <- rows
  benchmark
}

test_that("a department without a recorded infection gets the table with its zeros", {
  for (case in list(
    c("tbl-incidence-density-rates", "incidence_density_rate_table"),
    c("tbl-device-associated-incidence-density-rates",
      "dev_ass_incidence_density_rate_table"))) {
    benchmark <- without_infections(case[[2]])
    expect_gt(sum(benchmark[[case[[2]]]]$pooled_own == 0, na.rm = TRUE), 0L)
    built <- render_case("Partner-Report", "rate", "benchmark_data", benchmark,
                         label = case[[1]])
    expect_s3_class(built, "gt_tbl")
    expect_true(all(c("Q\u2081", "Q\u2083") %in% names(built$`_data`)), info = case[[1]])
    # Without days there is no rate, and the table stays away.
    benchmark[[case[[2]]]]$pooled_own <- NA_real_
    output <- utils::capture.output(built <- render_case(
      "Partner-Report", "rate", "benchmark_data", benchmark, label = case[[1]]))
    expect_match(paste(output, collapse = " "), "No data.", fixed = TRUE)
  }
})
