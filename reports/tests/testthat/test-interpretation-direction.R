# What the Partner Report's comparison says when a rate and its partner move
# together or apart: that the two agree or disagree, and which advice follows.
# A burden, a device's use, agrees with a rate on the same side of the
# reference; a protection, human milk or probiotics, agrees with a rate on
# the other side. The cases read the report's own strings and its own
# functions, and `advice_words` says in words what each advice has to be
# about, so a flag, a clause, or an advice turned the wrong way shows here in
# the words a department would read, two texts exchanged in the strings
# included.
#
#   Rscript reports/tests/run-report-tests.R

if (!requireNamespace("gt", quietly = TRUE)) {
  rlang::abort(
    "gt is required to build the tables whose row labels these tests read",
    class = "neoipc_test_package_missing")
}

if (!requireNamespace("neoipcr", quietly = TRUE)) {
  rlang::abort(
    paste0("neoipcr is required to join the datasets these tests read; the ",
           "setup action .github/actions/setup-r installs the commit named in ",
           "reports/tests/fixtures/neoipcr-commit"),
    class = "neoipc_test_package_missing")
}

setup_code <- knitr::purl(report_path("Partner-Report", "_setup.qmd"),
                          quiet = TRUE, output = tempfile(fileext = ".R"))

# Installs the interpretation's functions as the render does, hands the
# strings to `edit` first where a case plays another language, runs `code`,
# and leaves the global environment as it was.
with_interpretation <- function(code, edit = identity) {
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup("Partner-Report", "none")
  for (name in c("coarse_state", "classify_concordance", "select_clause",
                 "select_action", "with_low_advice", "resolve_table_refs",
                 "assemble_interpretation",
                 "is_pooled_state", "compose_opening",
                 "compose_interpretation", "compose_grouped_dev_ass",
                 "rates_in_use", "with_one_clause", "device_rate_names",
                 "speaking_catheters", "used_no_more", "used_little", "speaking_of",
                 "positions", "with_kinds_at_zero",
                 "interpret_severe_infection", "interpret_nec", "interp",
                 "interpret_antibiotic_rates",
                 "interpret_dev_ass_vascular_catheter",
                 "interpret_dev_ass_ventilatory_support",
                 "render_outlier_section", "list_entries",
                 "format_outlier_text"))
    setup_definition("Partner-Report", name, src = setup_code)
  # The render writes each pairing's table reference into the strings, empty
  # where the report leaves the table out, as it is here.
  for (name in grep("^pairing_", names(sR$outlier), value = TRUE))
    for (ref in c("paired_ref", "primary_paired_ref", "secondary_paired_ref",
                  "fallback_paired_ref"))
      sR$outlier[[name]][[ref]] <<- ""
  sR <<- edit(sR)
  code()
}

states <- function(...) factor(c(...), levels = metric_state_levels)
# A table's states: every row in the ordinary range but the ones named.
table_states <- function(rows, ...) {
  named <- c(...)
  states(c(named, setNames(rep("q2_to_q3", length(rows)), rows)[setdiff(rows, names(named))]))
}
severe_rows <- c("si", "bsi", "hap")
device_rows <- c("cvc", "pvc", "vs", "inv", "niv")
rates <- c(high = "above_q3", low = "below_q1")

# What each advice of a pairing on a high rate is about, in words that none of
# the pairing's others holds.
advice_words <- list(
  pairing_bsi = c(
    action_elevated = "catheter indication criteria and care bundle adherence",
    action_elevated_narrowed = "concentrated in non-device-associated infections"),
  pairing_dev_ass_cvc = c(
    action_elevated = "Central line indication criteria",
    action_elevated_narrowed = "insertion and maintenance practices may be warranted rather than utilization"),
  pairing_dev_ass_pvc = c(
    action_elevated = "dwell time policies",
    action_elevated_narrowed = "focused review of peripheral line management"),
  pairing_dev_ass_vs = c(
    action_elevated = "prevention measures may be relevant areas",
    action_elevated_narrowed = "may be warranted rather than utilization"),
  pairing_dev_ass_inv = c(
    action_elevated = "prevention measures may be relevant areas",
    action_elevated_narrowed = "may be warranted rather than utilization"),
  pairing_dev_ass_niv = c(
    action_elevated = "prevention measures may be relevant areas",
    action_elevated_narrowed = "may be warranted rather than utilization"),
  pairing_hap = c(
    action_elevated = "ventilator care bundles and weaning protocols",
    action_elevated_narrowed = "pneumonia not associated with ventilatory support"),
  pairing_nec = c(
    action_elevated = "Strengthening lactation support",
    action_elevated_narrowed = "Case mix, feeding advancement protocols",
    action_elevated_secondary = "probiotic administration practices"))

# The reasons for a low rate that are its own, before those that every rate can
# have; under `narrowed`, those where its device-associated part is high, and
# under `little_use`, those where the devices were used little besides.
low_reasons <- c(
  pairing_severe_infection = "prevention",
  pairing_bsi = "prevention",
  pairing_dev_ass_cvc = "central line care",
  pairing_dev_ass_pvc = "peripheral line care",
  pairing_dev_ass_vs = "ventilatory care",
  pairing_dev_ass_inv = "invasive ventilation care",
  pairing_dev_ass_niv = "non-invasive ventilation care",
  pairing_hap = "respiratory care",
  pairing_nec = "feeding, protective care")
low_reasons_narrowed <- c(
  pairing_bsi = "a low rate of non-device-associated sepsis/BSI",
  pairing_hap = "a low rate of pneumonia not associated with ventilatory support")
low_reasons_little_use <- c(
  pairing_bsi = paste("a low rate of non-device-associated sepsis/BSI,",
                      "little use of vascular catheters"),
  pairing_hap = paste("a low rate of pneumonia not associated with ventilatory",
                      "support, little use of that support"))
few_device_days <- "Chance weighs more where the low use means few device-days."

# What stands in place of every advice on a low rate where the rate is 0.
none_recorded <- "No such infection was recorded."

test_that("each advice is about what its case calls for", {
  with_interpretation(function() {
    for (pairing in names(advice_words)) {
      texts <- sR$outlier[[pairing]]
      texts <- unlist(texts[startsWith(names(texts), "action_")])
      expect_setequal(names(texts), names(advice_words[[pairing]]))
      for (key in names(texts))
        expect_identical(
          names(texts)[grepl(advice_words[[pairing]][[key]], texts, fixed = TRUE)],
          key, info = paste(pairing, key))
    }
  })
})

# An advice as the reader sees it where no other table stands beside the text:
# the cross-references it may carry are empty then, and a low rate has the
# diagnostic practices among its reasons.
advice <- function(pairing, key) {
  reasons <- switch(key, action_low = low_reasons[[pairing]],
                    action_low_narrowed = low_reasons_narrowed[[pairing]],
                    action_low_little_use = low_reasons_little_use[[pairing]])
  if (!is.null(reasons)) return(paste0(
    "Possible reasons are ", reasons, ", case mix, diagnostic practices, and chance."))
  text <- sR$outlier[[pairing]][[key]]
  if (is.null(text)) stop(pairing, " has no ", key)
  gsub("{ref_detection_table}", "", text, fixed = TRUE)
}

test_that("a low rate names every reason it can have, and the table that tells of one", {
  # The rates whose diagnostics the table on infectious-agent detection can
  # speak to, and of which infections it does.
  tells <- c(pairing_severe_infection = "", pairing_bsi = "", pairing_dev_ass_cvc = "",
             pairing_dev_ass_vs = " for pneumonia", pairing_dev_ass_inv = " for pneumonia",
             pairing_hap = " for pneumonia")
  with_interpretation(function() {
    expect_setequal(grep("^pairing_", names(sR$outlier), value = TRUE), names(low_reasons))
    composed <- function(pairing, little_used) {
      metric <- c(pairing_severe_infection = "si")[pairing]
      if (is.na(metric)) metric <- sub("^pairing_(dev_ass_)?", "", pairing)
      with_low_advice(sR$outlier[[pairing]], table_states(unname(metric)), unname(metric), sR,
                      little_used = little_used)
    }
    # What the overall rate says beside its reasons.
    parts <- function(pairing) if (pairing == "pairing_severe_infection") paste(
      " The component rates (primary sepsis/BSI and pneumonia) may help identify",
      "where the low rate comes from.") else ""
    for (table in c(" (Table 9)", "")) {
      ref_detection_table <<- table
      for (pairing in names(low_reasons)) {
        named <- nzchar(table) && pairing %in% names(tells)
        text <- function(reasons) paste0(
          "Possible reasons are ", reasons, ", case mix, ",
          if (!named) "diagnostic practices, ", "and chance.", parts(pairing),
          if (named) paste0(
            " The figures on infectious-agent detection", tells[[pairing]], table,
            " may help show whether differences in diagnostic practices contribute."))
        for (little_used in c(FALSE, TRUE)) {
          advised <- composed(pairing, little_used)
          expect_identical(resolve_table_refs(advised$action_low),
                           text(low_reasons[[pairing]]), info = pairing)
          of_the_case <- if (little_used) low_reasons_little_use else low_reasons_narrowed
          narrowed <- if (pairing %in% names(of_the_case)) text(of_the_case[[pairing]])
          expect_identical(
            if (!is.null(advised$action_low_narrowed))
              resolve_table_refs(advised$action_low_narrowed), narrowed, info = pairing)
        }
      }
    }
    # Where the department recorded none, there is no reason to look for.
    none <- with_low_advice(sR$outlier$pairing_hap, states(hap = "zero"), "hap", sR)
    expect_identical(unlist(none[c("action_low", "action_low_narrowed")], use.names = FALSE),
                     rep(sR$outlier$composed$action_none_recorded, 2L))
  })
})

expect_reads <- function(text, clause, advice) {
  text <- paste(text, collapse = " ")
  testthat::expect_match(text, clause, fixed = TRUE)
  testthat::expect_true(endsWith(text, paste0(". ", advice)), info = text)
}

devices <- list(
  cvc = list(interpret = "interpret_dev_ass_vascular_catheter",
             use = "CVC utilization"),
  pvc = list(interpret = "interpret_dev_ass_vascular_catheter",
             use = "PVC utilization"),
  vs = list(interpret = "interpret_dev_ass_ventilatory_support",
            use = "ventilatory support utilization"),
  inv = list(interpret = "interpret_dev_ass_ventilatory_support",
             use = "INV utilization"),
  niv = list(interpret = "interpret_dev_ass_ventilatory_support",
             use = "NIV utilization"))

for (device in names(devices)) {
  test_that(paste("a device-associated rate agrees with the use of its device:",
                  device), {
    with_interpretation(function() {
      use <- devices[[device]]$use
      pairing <- paste0("pairing_dev_ass_", device)
      says <- function(rate, utilization)
        get(devices[[device]]$interpret)(
          table_states(device_rows, setNames(rates[[rate]], device)), sR,
          list(usage_density_rate_table =
                 states(setNames(rates[[utilization]], device))))

      expect_reads(says("high", "high"), paste("consistent with the elevated", use),
                   advice(pairing, "action_elevated"))
      expect_reads(says("high", "low"), paste("despite the low", use),
                   advice(pairing, "action_elevated_narrowed"))
      # The rate is one per device-day, so little use makes a low rate
      # uncertain, which the text adds to the reasons.
      expect_reads(says("low", "low"), paste("consistent with the low", use),
                   paste(advice(pairing, "action_low"), few_device_days))
      expect_reads(says("low", "high"), paste("despite the elevated", use),
                   advice(pairing, "action_low"))
    })
  })

  test_that(paste("an ordinary or unknown use neither explains nor rules out:",
                  device), {
    with_interpretation(function() {
      pairing <- paste0("pairing_dev_ass_", device)
      use <- function(state)
        list(usage_density_rate_table = states(setNames(state, device)))
      for (registry in list(use("q2_to_q3"), use("no_benchmark"),
                            use("reference_withheld"),
                            use("reference_refused"), list()))
        for (rate in names(rates))
          expect_reads(
            get(devices[[device]]$interpret)(
              table_states(device_rows, setNames(rates[[rate]], device)), sR,
              registry), "",
            advice(pairing, c(high = "action_elevated", low = "action_low")[[rate]]))
    })
  })
}

# What a sentence has to say for each state, whatever pairing it speaks of:
# where the rate stands, and how its partner stands to it. A state judged by
# the pooled rate has no reference range, and one without a figure of the
# department's own has nothing to be said of it.
rate_words <- c(
  above_q3 = "is above the reference range",
  above_pooled = "is above the pooled reference rate",
  below_q1 = "is below the reference range",
  zero = "is below the reference range",
  extreme_below_pooled = "is below the pooled reference rate")
side <- c(above_q3 = "high", above_pooled = "high", below_q1 = "low",
          zero = "low", extreme_below_pooled = "low",
          q1_to_q2 = "mid", q2_to_q3 = "mid")
# The states that the pooled rate gives, for want of quartiles.
judged_by_pooled <- c("above_pooled", "extreme_below_pooled")
reservation <- "for which the reference gives no quartiles"
reasons <- c(no_benchmark = "The reference gives no quartiles for the",
             reference_withheld = "withheld by the reference dataset",
             reference_refused = "calculated under other rate definitions")

# Records a text whose `holds`, a named logical, do not all hold.
broken <- function(text, holds, ...)
  if (!all(holds)) paste0(paste(...), ", ", paste(names(holds)[!holds], collapse = ", "),
                          ": ", text)

expect_states <- function(says, partner, burden, unpaired = character(0),
                          states = metric_state_levels) {
  wrong <- character(0)
  for (rate in names(rate_words)) for (state in states) {
    text <- paste(says(rate, state), collapse = " ")
    has <- function(words) grepl(words, text, fixed = TRUE)
    where <- if (state %in% names(side)) side[[state]] else "nowhere"
    agrees <- if (where %in% c("high", "low")) (where == side[[rate]]) == burden
    measure <- paste("the", c(high = "elevated", low = "low")[where], partner)
    wrong <- c(wrong, broken(text, c(
      "the rate's place" = has(rate_words[[rate]]),
      "a placeholder left" = !grepl("[{}]", text),
      "agreement" = has(paste("consistent with", measure)) == isTRUE(agrees),
      "contradiction" = has(paste("despite", measure)) == isFALSE(agrees),
      "a comparison without one" = !is.null(agrees) ||
        !grepl("(consistent with|despite) the (elevated|low)", text),
      "the reservation" = has(reservation) == (state %in% judged_by_pooled),
      "the partner within its range" =
        has(paste(partner, "within the reference range")) == (where == "mid"),
      "the partner's name" = has(partner) == !state %in% c("na", unpaired)),
      rate, "with", state))
  }
  expect_identical(wrong, character(0))
}

test_that("a device's rate and its use are described by where each stands", {
  with_interpretation(function() expect_states(
    function(rate, state) interpret_dev_ass_vascular_catheter(
      table_states(device_rows, cvc = rate), sR,
      list(usage_density_rate_table = states(cvc = state))),
    "CVC utilization", burden = TRUE))
})

# ── Necrotizing enterocolitis ───────────────────────────────────────

nec_text <- function(rate, milk, probiotic)
  paste(interpret_nec(states(nec = rate), sR, list(
    usage_density_rate_table = states(human_milk = milk, probiotic = probiotic))),
    collapse = " ")

test_that("necrotizing enterocolitis agrees with little human milk, which protects", {
  with_interpretation(function() {
    says <- function(rate, milk) nec_text(rates[[rate]], rates[[milk]], "q2_to_q3")
    expect_reads(says("high", "low"), "consistent with the low human milk exposure",
                 advice("pairing_nec", "action_elevated"))
    expect_reads(says("high", "high"), "despite the elevated human milk exposure",
                 advice("pairing_nec", "action_elevated_narrowed"))
    expect_reads(says("low", "high"), "consistent with the elevated human milk exposure",
                 advice("pairing_nec", "action_low"))
    expect_reads(says("low", "low"), "despite the low human milk exposure",
                 advice("pairing_nec", "action_low"))
  })
})

test_that("the partner that explains enterocolitis goes before the one that contradicts it", {
  with_interpretation(function() {
    opening <- c(high = "The necrotizing enterocolitis rate is above the reference range",
                 low = "The necrotizing enterocolitis rate is below the reference range")
    # Much human milk contradicts a high rate, and the little use of
    # probiotics that explains it has to be named.
    expect_identical(nec_text("above_q3", "above_q3", "below_q1"), paste0(
      opening[["high"]], ", consistent with the low probiotic exposure. ",
      "The human milk exposure is above the reference range. ",
      advice("pairing_nec", "action_elevated_secondary")))
    expect_identical(nec_text("below_q1", "below_q1", "above_q3"), paste0(
      opening[["low"]], ", consistent with the elevated probiotic exposure. ",
      "The human milk exposure is below the reference range. ",
      advice("pairing_nec", "action_low")))
    # Where both explain the rate, or both contradict it, human milk speaks.
    expect_identical(nec_text("above_q3", "below_q1", "below_q1"), paste0(
      opening[["high"]], ", consistent with the low human milk exposure. ",
      advice("pairing_nec", "action_elevated")))
    expect_identical(nec_text("above_q3", "above_q3", "above_q3"), paste0(
      opening[["high"]], " despite the elevated human milk exposure. ",
      advice("pairing_nec", "action_elevated_narrowed")))
    # A partner that does not decide has a sentence of its own.
    expect_identical(nec_text("above_q3", "q2_to_q3", "extreme_below_pooled"), paste0(
      opening[["high"]], ", consistent with the low probiotic exposure, ", reservation,
      ". The human milk exposure is within the reference range. ",
      advice("pairing_nec", "action_elevated_secondary")))
    expect_identical(nec_text("above_q3", "no_benchmark", "above_q3"), paste0(
      opening[["high"]], " despite the elevated probiotic exposure. ",
      "The reference gives no quartiles for the human milk exposure. ",
      advice("pairing_nec", "action_elevated")))
  })
})

test_that("the enterocolitis text is true of both partners in every state", {
  with_interpretation(function() {
    partners <- c(milk = "human milk exposure", probiotic = "probiotic exposure")
    word <- c(high = "elevated", low = "low")
    wrong <- character(0)
    for (rate in names(rate_words)) for (milk in metric_state_levels)
      for (probiotic in metric_state_levels) {
        text <- nec_text(rate, milk, probiotic)
        has <- function(words) grepl(words, text, fixed = TRUE)
        stands <- setNames(side[c(milk, probiotic)], names(partners))
        outside <- stands %in% c("high", "low")
        explain <- names(partners)[outside & stands != side[[rate]]]
        contradict <- names(partners)[outside & stands == side[[rate]]]
        compared <- function(how, who) has(paste0(
          how, " the ", word[[stands[[who]]]], " ", partners[[who]]))
        # Where the text places a partner, whatever the words.
        places <- function(who, where) {
          name <- partners[[who]]
          any(vapply(switch(where,
            high = c(paste("the elevated", name),
                     paste("The", name, "is above the")),
            low = c(paste("the low", name),
                    paste("The", name, "is below the")),
            mid = c(paste(name, "within the reference range"),
                    paste(name, "is within the reference range"))), has, logical(1)))
        }
        lactation <- !"milk" %in% contradict &&
          ("milk" %in% explain || !"probiotic" %in% explain)
        wrong <- c(wrong, broken(text, c(
          "a placeholder left" = !grepl("[{}]", text),
          "the explanation" = if (length(explain) > 0L)
            compared("consistent with", explain[[1]]) else !has("consistent with"),
          "the contradiction" = if (length(explain) == 0L && length(contradict) > 0L)
            compared("despite", contradict[[1]]) else !has("despite"),
          "a partner's place" = all(vapply(names(partners), function(who)
            all(vapply(setdiff(c("high", "low", "mid"), stands[[who]]),
                       function(where) !places(who, where), logical(1))), logical(1))),
          "the milk's place" = is.na(stands[["milk"]]) || places("milk", stands[["milk"]]),
          "the milk's reason" = !milk %in% names(reasons) || has(reasons[[milk]]),
          # Lactation support is passed over only where much human milk is
          # known, or little use of probiotics explains the rate.
          "lactation support" = side[[rate]] == "low" ||
            has("lactation support") == lactation,
          "the low rate's advice" =
            has("feeding, protective care") == (side[[rate]] == "low" && rate != "zero"),
          "the advice for none" = has(none_recorded) == (rate == "zero")),
          rate, "with", milk, "and", probiotic))
      }
    expect_identical(wrong, character(0))
  })
})

test_that("enterocolitis and human milk are described by where each stands", {
  with_interpretation(function() expect_states(
    function(rate, state) nec_text(rate, state, "q2_to_q3"),
    "human milk exposure", burden = FALSE))
})

test_that("enterocolitis and probiotics are described by where each stands", {
  # The text speaks of probiotics where human milk does not decide and where
  # they stand outside their range.
  with_interpretation(function() expect_states(
    function(rate, state) nec_text(rate, "na", state),
    "probiotic exposure", burden = FALSE,
    states = names(side)[side != "mid"]))
})

# ── Pneumonia ───────────────────────────────────────────────────────

# The rate associated with ventilatory support and the use of that support,
# each left out where it is NULL. The rates of the two kinds of support are
# ordinary ones unless a case says otherwise.
hap_text <- function(rate, vs = NULL, use = NULL, inv = "q2_to_q3", niv = "q1_to_q2")
  paste(interpret_severe_infection(table_states(severe_rows, hap = rate), sR, list(
    dev_ass_incidence_density_rate_table =
      if (!is.null(vs)) table_states(device_rows, vs = vs, inv = inv, niv = niv),
    usage_density_rate_table = if (!is.null(use)) states(vs = use))),
    collapse = " ")

test_that("pneumonia is compared with the rate under ventilatory support, not with its use", {
  with_interpretation(function() {
    vs_rate <- "the %s ventilatory support-associated pneumonia rate. "
    says <- function(rate, how, word, key) paste0(
      "The pneumonia rate is ", c(high = "above", low = "below")[[rate]],
      " the reference range", how, sprintf(vs_rate, word),
      advice("pairing_hap", key))
    # Where the use stands says nothing of the comparison.
    expect_identical(hap_text("above_q3", "above_q3", "below_q1"),
                     says("high", ", consistent with ", "elevated", "action_elevated"))
    expect_identical(hap_text("above_q3", "below_q1", "q2_to_q3"),
                     says("high", " despite ", "low", "action_elevated_narrowed"))
    expect_identical(hap_text("below_q1", "below_q1", "above_q3"),
                     says("low", ", consistent with ", "low", "action_low"))
    expect_identical(hap_text("below_q1", "above_q3", "below_q1"),
                     says("low", " despite ", "elevated", "action_low_narrowed"))
    for (vs in setdiff(metric_state_levels, c("na", "no_benchmark")))
      for (use in metric_state_levels)
        expect_no_match(hap_text("above_q3", vs, use), "utilization is", fixed = TRUE)
  })
})

test_that("a kind of support above its range speaks before the rate of any support", {
  with_interpretation(function() {
    below <- "The pneumonia rate is below the reference range despite the elevated "
    names <- c(inv = "INV-associated pneumonia rate", niv = "NIV-associated pneumonia rate")
    expect_identical(hap_text("below_q1", "below_q1", "q2_to_q3", inv = "above_q3"), paste0(
      below, names[["inv"]], ". ", advice("pairing_hap", "action_low_narrowed")))
    expect_identical(hap_text("below_q1", "q1_to_q2", niv = "above_q3", inv = "above_q3"),
      paste0(below, names[["inv"]], " and ", names[["niv"]], ". ",
             advice("pairing_hap", "action_low_narrowed")))
    # One judged by the reference range speaks before one judged by the
    # pooled rate.
    expect_identical(
      hap_text("below_q1", "below_q1", inv = "above_pooled", niv = "above_q3"),
      paste0(below, names[["niv"]], ". ", advice("pairing_hap", "action_low_narrowed")))
    # Beside a high rate, a low rate of any support does not lay the excess to
    # pneumonia without support where one kind stands above its range. The rate
    # of any support speaks for its kinds where it is above its range itself.
    above <- "The pneumonia rate is above the reference range, consistent with the elevated "
    expect_identical(hap_text("above_q3", "below_q1", "q2_to_q3", inv = "above_q3"), paste0(
      above, names[["inv"]], ". ", advice("pairing_hap", "action_elevated")))
    expect_identical(hap_text("above_q3", "above_q3", "q2_to_q3", inv = "above_q3"), paste0(
      above, "ventilatory support-associated pneumonia rate. ",
      advice("pairing_hap", "action_elevated")))
    wrong <- character(0)
    kinds <- c("above_q3", "above_pooled", "zero", "q1_to_q2", "reference_withheld", "na")
    for (rate in names(rate_words))
      for (vs in c("above_q3", "below_q1", "q2_to_q3", "no_benchmark", "na"))
        for (inv in kinds) for (niv in kinds) {
          text <- hap_text(rate, vs, "q2_to_q3", inv, niv)
          raised <- c(inv = inv, niv = niv)
          raised <- raised[raised %in% c("above_q3", "above_pooled")]
          if ("above_q3" %in% raised) raised <- raised[raised == "above_q3"]
          high <- side[[rate]] == "high"
          if (high && vs == "above_q3") raised <- character(0)
          named <- names(names)[vapply(names, grepl, logical(1), text, fixed = TRUE)]
          wrong <- c(wrong, broken(text, c(
            "a placeholder left" = !grepl("[{}]", text),
            "whom it names" = setequal(named, names(raised)),
            "an excess" = length(raised) == 0L || grepl(
              if (high) "consistent with the elevated" else "despite the elevated",
              text, fixed = TRUE),
            "no all-clear over an excess" = !(length(raised) > 0L && grepl(
              "reasons are respiratory care|concentrated in pneumonia not", text))),
            rate, "with", vs, inv, niv))
        }
    expect_identical(wrong, character(0))
  })
})

test_that("pneumonia falls back to the use of ventilatory support and says where it stands", {
  with_interpretation(function() {
    says <- function(rate, state) hap_text(rates[[rate]], use = state)
    use <- "while the ventilatory support utilization is"
    range <- "the reference range"
    expect_reads(says("high", "above_q3"), paste(use, "above", range),
                 advice("pairing_hap", "action_elevated"))
    expect_reads(says("high", "below_q1"), paste(use, "below", range),
                 advice("pairing_hap", "action_elevated_narrowed"))
    expect_reads(says("high", "q1_to_q2"), paste(use, "within", range),
                 advice("pairing_hap", "action_elevated"))
    expect_reads(says("low", "below_q1"), paste(use, "below", range),
                 advice("pairing_hap", "action_low"))
    expect_reads(says("low", "above_q3"), paste(use, "above", range),
                 advice("pairing_hap", "action_low"))
    # No high rate under the support is known here, so wherever its use stands,
    # a low rate has the reasons of any low rate.
    for (state in metric_state_levels) for (rate in c("below_q1", "extreme_below_pooled"))
      for (vs in c("no_benchmark", "na"))
        expect_true(endsWith(hap_text(rate, vs, state), advice("pairing_hap", "action_low")),
                    info = paste(rate, vs, state))
  })
})

test_that("a low rate is laid to little use of the devices only where that is known", {
  with_interpretation(function() {
    wrong <- character(0)
    # The text on a low rate beside a high one of the device `raised`, and what
    # it has to end with; `use` names where the use of each device stands.
    check <- function(infection, raised, use, little) {
      text <- paste(interpret_severe_infection(
        table_states(severe_rows, setNames("below_q1", infection)), sR, list(
          dev_ass_incidence_density_rate_table =
            table_states(device_rows, setNames("above_q3", raised)),
          usage_density_rate_table = if (!is.null(use)) states(use))), collapse = " ")
      key <- if (little) "action_low_little_use" else "action_low_narrowed"
      wrong <<- c(wrong, broken(text, c(
        "the reasons of the case" = endsWith(text, advice(paste0("pairing_", infection), key))),
        infection, "with a high rate of", raised, "and the use of",
        paste(names(use), use, collapse = ", ")))
    }
    stands <- function(state, sides) side[state] %in% sides
    # Every place of both catheters: each has to be used little. One that the
    # reference gives no quartiles for can stand far above the pooled figure.
    for (raised in c("cvc", "pvc")) for (cvc in metric_state_levels) for (pvc in metric_state_levels)
      check("bsi", raised, c(cvc = cvc, pvc = pvc), stands(cvc, "low") && stands(pvc, "low"))
    # Ventilatory support as a whole has to be used little, and neither kind of
    # it much, as far as is known.
    kinds <- c("below_q1", "q2_to_q3", "above_q3", "above_pooled", "no_benchmark",
               "reference_withheld")
    for (raised in c("vs", "inv", "niv")) for (vs in metric_state_levels)
      for (inv in kinds) for (niv in kinds)
        check("hap", raised, c(vs = vs, inv = inv, niv = niv),
              stands(vs, "low") && stands(inv, c("low", "mid")) && stands(niv, c("low", "mid")))
    # Without the table on the use, nothing is known of it.
    check("bsi", "cvc", NULL, FALSE)
    check("hap", "vs", NULL, FALSE)
    expect_identical(wrong, character(0))
  })
})

test_that("pneumonia and its ventilated part are described by where each stands", {
  with_interpretation(function() expect_states(
    function(rate, state) hap_text(rate, vs = state),
    "ventilatory support-associated pneumonia rate", burden = TRUE,
    # Without quartiles for the partner, and without the use of ventilatory
    # support to stand in for it, the text speaks of the rate alone.
    unpaired = "no_benchmark"))
})

test_that("pneumonia without a ventilated infant is compared with the use itself", {
  with_interpretation(function() {
    text <- hap_text("above_q3", vs = "na", use = "zero")
    expect_reads(text, "despite the low ventilatory support utilization",
                 advice("pairing_hap", "action_elevated_narrowed"))
    expect_no_match(text, "gives no quartiles", fixed = TRUE)
    # Whatever the reference holds of the use, nothing advises a department
    # that supported nobody's breathing on its support.
    for (use in metric_state_levels)
      expect_true(endsWith(hap_text("above_q3", "na", use, "na", "na"),
                           advice("pairing_hap", "action_elevated_narrowed")),
                  info = use)
  })
})

test_that("a use judged by the pooled rate is set against no reference range", {
  with_interpretation(function() {
    text <- hap_text("above_pooled", use = "above_pooled")
    expect_match(text, "is above the pooled reference rate", fixed = TRUE)
    expect_match(text, paste0("consistent with the elevated ventilatory support ",
                              "utilization, ", reservation), fixed = TRUE)
    expect_no_match(text, "reference range", fixed = TRUE)
  })
})

# ── Primary sepsis/BSI and its two catheters ────────────────────────

catheter_names <- c(cvc = "CVC-associated sepsis/BSI rate",
                    pvc = "PVC-associated sepsis/BSI rate")
both_catheters <- "device-associated sepsis/BSI rates"
# The use of both catheters is an ordinary one unless a case says otherwise.
bsi_text <- function(rate, cvc, pvc, cvc_use = "q2_to_q3", pvc_use = "q1_to_q2")
  paste(interpret_severe_infection(table_states(severe_rows, bsi = rate), sR, list(
    dev_ass_incidence_density_rate_table =
      table_states(device_rows, cvc = cvc, pvc = pvc),
    usage_density_rate_table = table_states(device_rows, cvc = cvc_use, pvc = pvc_use))),
    collapse = " ")

test_that("sepsis/BSI and its catheter-associated part are described by where each stands", {
  with_interpretation(function() expect_states(
    function(rate, state) bsi_text(rate, state, state),
    both_catheters, burden = TRUE))
})

test_that("a catheter speaks under its own name, one above its range first", {
  with_interpretation(function() {
    above <- "The primary sepsis/BSI rate is above the reference range"
    below <- "The primary sepsis/BSI rate is below the reference range"
    reads <- function(text, opening, clause, key)
      expect_identical(text, paste0(opening, clause, ". ", advice("pairing_bsi", key)))
    # A low sepsis/BSI rate beside an elevated catheter-associated rate is not
    # laid to prevention, whatever the other catheter does.
    for (other in c("below_q1", "q2_to_q3", "no_benchmark", "reference_withheld", "na"))
      reads(bsi_text("below_q1", "above_q3", other), below,
            " despite the elevated CVC-associated sepsis/BSI rate", "action_low_narrowed")
    for (other in c("below_q1", "q2_to_q3", "no_benchmark", "reference_withheld", "na"))
      reads(bsi_text("above_q3", other, "above_q3"), above,
            ", consistent with the elevated PVC-associated sepsis/BSI rate",
            "action_elevated")
    # Then the one on the sepsis/BSI rate's side, then the one in its range.
    reads(bsi_text("below_q1", "q2_to_q3", "zero"), below,
          ", consistent with the low PVC-associated sepsis/BSI rate", "action_low")
    reads(bsi_text("above_q3", "below_q1", "q1_to_q2"), above,
          ", with the PVC-associated sepsis/BSI rate within the reference range",
          "action_elevated")
    # Infections without a device account for a high rate only where every
    # catheter in use is known to contradict it.
    reads(bsi_text("above_q3", "below_q1", "zero"), above,
          paste(" despite the low", both_catheters), "action_elevated_narrowed")
    reads(bsi_text("above_q3", "na", "below_q1"), above,
          " despite the low PVC-associated sepsis/BSI rate", "action_elevated_narrowed")
    reads(bsi_text("above_q3", "below_q1", "no_benchmark"), above,
          " despite the low CVC-associated sepsis/BSI rate", "action_elevated")
    # A department that used no catheter reads no advice on catheters.
    reads(bsi_text("above_q3", "na", "na", "zero", "zero"), above, "",
          "action_elevated_narrowed")
    reads(bsi_text("below_q1", "na", "na", "zero", "zero"), below, "", "action_low")
    reads(bsi_text("below_q1", "above_q3", "above_q3"), below,
          paste(" despite the elevated", both_catheters), "action_low_narrowed")
    # What keeps a rate from its comparison, where neither has one: the
    # refusal before the withholding, and that before the missing quartiles.
    reads(bsi_text("above_q3", "no_benchmark", "reference_withheld"), above,
          paste(". Reference quartiles for the PVC-associated sepsis/BSI rate are",
                "withheld by the reference dataset"), "action_elevated")
    expect_match(bsi_text("above_q3", "reference_refused", "reference_withheld"),
                 "The reference quartiles for the CVC-associated sepsis/BSI rate were calculated",
                 fixed = TRUE)
    # Where one of two on a side is judged by the pooled rate, the other
    # speaks, without the reservation.
    reads(bsi_text("above_q3", "above_pooled", "above_q3"), above,
          ", consistent with the elevated PVC-associated sepsis/BSI rate",
          "action_elevated")
  })
})

test_that("the sepsis/BSI text is true of every catheter it names and passes over no excess", {
  with_interpretation(function() {
    wrong <- character(0)
    for (rate in names(rate_words)) for (cvc in metric_state_levels)
      for (pvc in metric_state_levels) {
        text <- bsi_text(rate, cvc, pvc)
        has <- function(words) grepl(words, text, fixed = TRUE)
        used <- c(cvc = cvc, pvc = pvc)
        used <- used[used != "na"]
        stands <- setNames(side[used], names(used))
        named <- if (has(both_catheters)) names(catheter_names) else
          names(catheter_names)[vapply(catheter_names, has, logical(1))]
        said <- if (grepl("(consistent with|despite) the elevated ", text)) "high" else
          if (grepl("(consistent with|despite) the low ", text)) "low" else
            if (has("within the reference range")) "mid" else "nothing"
        first <- c("high", if (side[[rate]] == "high") c("mid", "low") else c("low", "mid"))
        first <- first[first %in% stands]
        alike <- used[stands %in% said]
        pooled <- alike %in% judged_by_pooled
        if (!all(pooled)) alike <- alike[!pooled]
        reason <- intersect(c("reference_refused", "reference_withheld", "no_benchmark"),
                            used)
        wrong <- c(wrong, broken(text, c(
          "a placeholder left" = !grepl("[{}]", text),
          "what it says first" = identical(said, c(first, "nothing")[[1]]),
          "whom it names" = setequal(named, if (length(first) > 0L) names(alike) else
            if (length(reason) > 0L) names(used)[used == reason[[1]]]),
          "the reservation" = has(reservation) ==
            (length(first) > 0L && all(alike %in% judged_by_pooled)),
          "a reason" = if (length(first) > 0L || length(reason) == 0L)
            !grepl("Reference quartiles|reference quartiles for the", text) else
              has(reasons[[reason[[1]]]]),
          "no all-clear over an excess" =
            !("high" %in% stands && has("reasons are prevention")),
          "the devices ruled out" = has("concentrated in non-device-associated") ==
            (side[[rate]] == "high" && all(stands %in% "low")),
          "a low rate's advice" = side[[rate]] == "high" || rate == "zero" ||
            has("reasons are prevention") != ("high" %in% stands),
          "the advice for none" = has(none_recorded) == (rate == "zero")),
          rate, "with", cvc, "and", pvc))
      }
    expect_identical(wrong, character(0))
  })
})

test_that("much use of a device keeps it in the explanation of a high rate per patient-day", {
  # A rate per device-day below its range can carry an excess per patient-day
  # where the device was used much: at 60 device-days per 100 patient-days, 6
  # infections per 1000 device-days are 3.6 per 1000 patient-days, against 2.0
  # for 10 per 1000 at 20 per 100.
  with_interpretation(function() {
    expect_advice <- function(text, pairing, ruled_out, info)
      expect_true(endsWith(text, advice(pairing, if (ruled_out)
        "action_elevated_narrowed" else "action_elevated")), info = paste(info, text))
    no_more <- function(use) isTRUE(side[use] %in% c("low", "mid"))
    for (use in metric_state_levels) {
      expect_advice(hap_text("above_q3", "below_q1", use), "pairing_hap",
                    no_more(use), use)
      # The use of a catheter without a rate of its own does not matter.
      expect_advice(bsi_text("above_q3", "na", "below_q1", use, "q1_to_q2"),
                    "pairing_bsi", TRUE, use)
      for (other in metric_state_levels)
        expect_advice(bsi_text("above_q3", "below_q1", "zero", use, other),
                      "pairing_bsi", no_more(use) && no_more(other), paste(use, other))
    }
    # A report without the use of its devices cannot rule them out.
    expect_advice(hap_text("above_q3", "below_q1"), "pairing_hap", FALSE, "no use")
    expect_advice(paste(interpret_severe_infection(
      table_states(severe_rows, bsi = "above_q3"), sR,
      list(dev_ass_incidence_density_rate_table =
             table_states(device_rows, cvc = "below_q1", pvc = "below_q1"))),
      collapse = " "), "pairing_bsi", FALSE, "no use")
  })
})

# ── Devices that share a text ───────────────────────────────────────

test_that("the text on any ventilatory support speaks only for the kinds that compare alike", {
  with_interpretation(function() {
    says <- function(rate, vs, inv, niv) interpret_dev_ass_ventilatory_support(
      table_states(device_rows, vs = rate, inv = rate, niv = rate), sR,
      list(usage_density_rate_table = states(vs = vs, inv = inv, niv = niv)))
    alike <- says("above_q3", "above_q3", "above_q3", "above_q3")
    expect_length(alike, 1L)
    expect_match(alike, paste("(including the INV-associated pneumonia rate and",
                              "NIV-associated pneumonia rate)"), fixed = TRUE)

    apart <- says("above_q3", "above_q3", "below_q1", "above_q3")
    expect_length(apart, 2L)
    expect_match(apart[[1]], "(including the NIV-associated pneumonia rate)", fixed = TRUE)
    expect_reads(apart[[2]], "despite the low INV utilization",
                 advice("pairing_dev_ass_inv", "action_elevated_narrowed"))

    # What little use does to a low rate is said of the kind that was used
    # little, be it the total or a kind with a text of its own.
    apart <- says("below_q1", "below_q1", "below_q1", "above_q3")
    expect_length(apart, 2L)
    expect_reads(apart[[1]], "consistent with the low ventilatory support utilization",
                 paste(advice("pairing_dev_ass_vs", "action_low"), few_device_days))
    expect_reads(apart[[2]], "despite the elevated NIV utilization",
                 advice("pairing_dev_ass_niv", "action_low"))
    expect_no_match(apart[[2]], few_device_days, fixed = TRUE)

    apart <- says("below_q1", "above_q3", "above_q3", "below_q1")
    expect_length(apart, 2L)
    expect_no_match(apart[[1]], few_device_days, fixed = TRUE)
    expect_reads(apart[[2]], "consistent with the low NIV utilization",
                 paste(advice("pairing_dev_ass_niv", "action_low"), few_device_days))
  })
})

test_that("two catheters share one text only where their use tells the same", {
  with_interpretation(function() {
    says <- function(cvc_use, pvc_use)
      interpret_dev_ass_vascular_catheter(
        table_states(device_rows, cvc = "above_q3", pvc = "above_q3"), sR,
        list(usage_density_rate_table = states(cvc = cvc_use, pvc = pvc_use)))
    alike <- says("above_q3", "above_q3")
    expect_length(alike, 1L)
    # The first text's advice is for the central line alone, so that for the
    # peripheral one follows.
    expect_true(endsWith(alike, paste(
      advice("pairing_dev_ass_cvc", "action_elevated"),
      "A similar pattern is observed for the PVC-associated sepsis/BSI rate.",
      advice("pairing_dev_ass_pvc", "action_elevated"))), info = alike)
    apart <- says("above_q3", "below_q1")
    expect_length(apart, 2L)
    expect_match(apart[[1L]], "consistent with the elevated CVC utilization", fixed = TRUE)
    expect_match(apart[[2L]], "despite the low PVC utilization", fixed = TRUE)
    # A use judged by the pooled rate carries a reservation of its own.
    expect_length(says("above_q3", "above_pooled"), 2L)
    # What little use does to a low rate is said once for both, at the end.
    both <- function(state) interpret_dev_ass_vascular_catheter(
      table_states(device_rows, cvc = state, pvc = state), sR,
      list(usage_density_rate_table = states(cvc = "below_q1", pvc = "below_q1")))
    low <- both("below_q1")
    expect_length(gregexpr(few_device_days, low, fixed = TRUE)[[1L]], 1L)
    expect_true(endsWith(low, paste(
      advice("pairing_dev_ass_cvc", "action_low"),
      "A similar pattern is observed for the PVC-associated sepsis/BSI rate.",
      advice("pairing_dev_ass_pvc", "action_low"), few_device_days)), info = low)
    # A department that recorded none has no low rate to explain.
    expect_no_match(both("zero"), "Chance|Possible reasons")
  })
})

test_that("devices share no text where their rates stand apart or are judged apart", {
  with_interpretation(function() {
    # Each use explains its rate, so only the rates tell the two apart.
    for (devices in list(
      list(interpret = interpret_dev_ass_vascular_catheter, first = "cvc", second = "pvc",
           name = catheter_names[["pvc"]]),
      list(interpret = interpret_dev_ass_ventilatory_support, first = "vs", second = "inv",
           name = "INV-associated pneumonia rate"))) {
      says <- function(first, second, use_first, use_second) devices$interpret(
        table_states(device_rows, setNames(c(first, second), c(devices$first, devices$second))),
        sR, list(usage_density_rate_table = table_states(device_rows, setNames(
          c(use_first, use_second), c(devices$first, devices$second)))))
      apart <- says("above_q3", "below_q1", "above_q3", "below_q1")
      expect_length(apart, 2L)
      expect_match(apart[[2L]], paste("The", devices$name, "is below the reference range"),
                   fixed = TRUE)
      apart <- says("above_q3", "above_pooled", "above_q3", "above_q3")
      expect_length(apart, 2L)
      expect_match(apart[[2L]], paste("The", devices$name, "is above the pooled reference rate"),
                   fixed = TRUE)
    }
  })
})

# ── A table the reference lacks ─────────────────────────────────────

test_that("a reference without a table of devices leaves each rate to speak alone", {
  with_interpretation(function() {
    base <- withheld_base("rates")
    states_without <- function(table, ...) {
      ref <- base$ref
      ref[[table]] <- NULL
      joined <- neoipcr::get_benchmark_data(own = base$own, ref = ref)[[table]]
      # The table stands with the department's figures alone, without states.
      expect_gt(nrow(joined), 0L)
      states <- classify_metrics(joined, ...)
      expect_length(states, 0L)
      states
    }
    without_use <- list(usage_density_rate_table =
      states_without("usage_density_rate_table", identifier_col = "factor"))
    without_devices <- list(dev_ass_incidence_density_rate_table =
      states_without("dev_ass_incidence_density_rate_table"))
    for (device in names(devices)) {
      text <- get(devices[[device]]$interpret)(
        table_states(device_rows, setNames("above_q3", device)), sR, without_use)
      expect_reads(text, "is above the reference range.",
                   advice(paste0("pairing_dev_ass_", device), "action_elevated"))
    }
    severe <- function(row, registry) interpret_severe_infection(
      table_states(severe_rows, setNames("above_q3", row)), sR, registry)
    expect_reads(severe("bsi", without_devices), "is above the reference range.",
                 advice("pairing_bsi", "action_elevated"))
    for (registry in list(without_devices, without_use, c(without_devices, without_use)))
      expect_reads(severe("hap", registry), "is above the reference range.",
                   advice("pairing_hap", "action_elevated"))
    expect_reads(interpret_nec(states(nec = "above_q3"), sR, without_use),
                 "The reference gives no quartiles for the human milk exposure",
                 advice("pairing_nec", "action_elevated"))
  })
})

# ── AWaRe groups ────────────────────────────────────────────────────

test_that("the AWaRe gradient sets the Access group apart from both others", {
  with_interpretation(function() {
    text <- function(key) sR$outlier[[paste0("antibiotic_rate_interpretation_", key)]]
    position <- c(low = 1, mid = 2, high = 3)
    state <- c(low = "below_q1", mid = "q2_to_q3", high = "above_q3")
    for (a in names(state)) for (w in names(state)) for (r in names(state)) {
      says <- interpret_antibiotic_rates(
        states(a = state[[a]], w = state[[w]], r = state[[r]]), sR)
      info <- paste(a, w, r)
      others <- position[c(w, r)]
      if (text("gradient_ascending") %in% says)
        expect_true(all(others > position[[a]]), info = info)
      if (text("gradient_descending") %in% says)
        expect_true(all(others < position[[a]]), info = info)
      # Little use of the Watch group favours an Access group that is not
      # used little itself, which the gradient says where it stands, unless
      # the Reserve group is used much.
      expect_identical(
        text("watch_low") %in% says || text("gradient_descending") %in% says,
        (w == "low" && a != "low" && r != "high") || all(others < position[[a]]),
        info = info)
    }
    expect_true(text("gradient_ascending") %in% interpret_antibiotic_rates(
      states(a = "below_q1", w = "above_q3", r = "above_q3"), sR))
    expect_true(text("gradient_descending") %in% interpret_antibiotic_rates(
      states(a = "above_q3", w = "q2_to_q3", r = "q2_to_q3"), sR))
  })
})

# ── Other languages ─────────────────────────────────────────────────

test_that("a comparison holds no English word that the strings do not carry", {
  # A language that keeps none of the English words: whatever Latin word then
  # stands in the text comes from the code.
  foreign <- function(node) {
    if (is.list(node)) return(lapply(node, foreign))
    if (!is.character(node)) return(node)
    # The words go, the placeholders stay.
    kept <- gregexpr("[{][^}]*[}]", node)
    placeholders <- regmatches(node, kept)
    regmatches(node, kept) <- lapply(placeholders, function(p) rep("□", length(p)))
    node <- gsub("[A-Za-z]+", "Ж", node)
    regmatches(node, gregexpr("□", node)) <- placeholders
    node
  }
  with_interpretation(edit = function(x) {
    x$outlier <- foreign(x$outlier)
    x$headerList[c("and", "listJoin", "listSeparator")] <-
      foreign(x$headerList[c("and", "listJoin", "listSeparator")])
    x
  }, code = function() {
    all_high <- function(...) states(setNames(rep("above_q3", ...length()), c(...)))
    registry <- function(state) list(
      usage_density_rate_table =
        states(c(cvc = state, pvc = state, vs = state, inv = state, niv = state,
                 human_milk = state, probiotic = "above_q3")),
      dev_ass_incidence_density_rate_table =
        states(c(cvc = state, pvc = "q1_to_q2", vs = state)))
    for (state in c("above_q3", "below_q1", "q1_to_q2", "no_benchmark")) {
      texts <- c(
        interpret_dev_ass_vascular_catheter(all_high("cvc", "pvc"), sR, registry(state)),
        interpret_dev_ass_ventilatory_support(all_high("vs", "inv", "niv"), sR, registry(state)),
        interpret_nec(all_high("nec"), sR, registry(state)),
        interpret_nec(states(nec = "below_q1"), sR, registry(state)),
        interpret_severe_infection(all_high("si", "bsi", "hap"), sR, registry(state)),
        interpret_severe_infection(all_high("si", "bsi", "hap"), sR, registry(state)[1]))
      expect_true(all(nzchar(texts)))
      expect_no_match(texts, "[A-Za-z]")
    }
    text <- format_outlier_text(list(
      grouped_text = list(), table_name = NULL,
      labels = c(x1 = "Ж1", x2 = "Ж2", x3 = "Ж3"),
      ungrouped = list(below_q1 = character(0), above_q3 = c("x1", "x2", "x3"))), sR)
    expect_match(text, "\"Ж1\"", fixed = TRUE)
    expect_no_match(text, "[A-Za-z]")
    # The figure and the limit beside a name come with words of their own.
    text <- format_outlier_text(list(
      grouped_text = list(), table_name = NULL, labels = c(x1 = "Ж1"),
      state_map = structure(states(c(x1 = "above_pooled")),
                            figures = list(own = 4.2, upper = 2.9)),
      ungrouped = list(above_pooled = "x1")), sR)
    expect_match(text, "4.2", fixed = TRUE)
    expect_no_match(text, "[A-Za-z]")
  })
})

test_that("a listed measure begins with a capital in every script that has one", {
  with_interpretation(function() {
    localeObj <<- list(language = "uk")
    expect_match(render_outlier_section("Ж:", c("інвазивна ШВЛ", "ЦВК")),
                 "- Інвазивна ШВЛ\n- ЦВК", fixed = TRUE)
    localeObj <<- list(language = "tr")
    expect_match(render_outlier_section("Ж:", "invaziv ventilasyon"),
                 "- İnvaziv ventilasyon", fixed = TRUE)
  })
})

# A language that writes a device out instead of abbreviating it: the term
# stands in the glossary in lower case and heads a table row with a capital.
row_labels <- function(report, name, value, label) {
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup(report, "none")
  sR$inv <<- "invasive Beatmung"
  sR$inv_sc <<- "Invasive Beatmung"
  assign(name, value, envir = globalenv())
  setup_definition(report, "sparse_threshold")
  as.character(build_table_chunk(report, label)$`_data`$factor)
}

test_that("a device written out heads its table row with a capital", {
  for (case in list(
    list("Reference-Report", "reference_data", fixture_reference_dataset(),
         "tbl-risk-density-rates"),
    list("Reference-Report", "reference_data", list(
      patients_exposed_table = fixture_patients_exposed_reference_only()),
      "tbl-patients-exposed"),
    list("Partner-Report", "benchmark_data", fixture_calc_benchmark_dataset(),
         "tbl-risk-density-rates"),
    list("Partner-Report", "benchmark_data", list(
      patients_exposed_table = fixture_patients_exposed_benchmark_with_reference()),
      "tbl-patients-exposed"))) {
    labels <- do.call(row_labels, case)
    expect_true("Invasive Beatmung" %in% labels, info = paste(case[[1]], case[[4]]))
    expect_false("invasive Beatmung" %in% labels, info = paste(case[[1]], case[[4]]))
  }
})
