# The Partner Report's metric-state framework: every benchmarked table is
# classified into a state relative to the reference quartiles, and the outlier
# texts name those states back to the reader. The report's `_setup.qmd`
# sources this file; the tests in `reports/tests/` exercise the same code.
#
# A row's key in the state map is the caller's `identifiers` when it gives
# them — for the infectious-agent tables that is the row identity of
# `infectious-agent-rows.R`, not the printed label, so a row the engine
# labels or places otherwise cannot leave the texts without a word — and an
# identifier column of the table otherwise.
#
# NEOIPC-PERMANENT(dataset-format): never drop the width gate in
# `classify_metrics`. A stored dataset outlives every release; one saved
# before the interval engine carries no flag columns, and its wide pooled
# interval must keep suppressing the callout of a row without quartiles.
# Without the gate such a row gains a verdict its interval cannot carry.

# ── Metric state levels (ordered) ──────────────────────────────────
# `reference_withheld` and `reference_refused` name a comparison the dataset
# made impossible — a row whose reference figures the withheld index covers,
# or a table whose join the engine refused. The `_setup.qmd` registry applies
# them over `classify_metrics()`'s answer, where it reads the index and the
# refusal record; `classify_metrics()` itself never emits them, and no text
# may describe such a quartile as one the reference has not yet reached.
# `above_pooled` and `extreme_below_pooled` name a figure that the pooled one
# judges, for want of quartiles. They are no mirror images: an excess is a
# reason to look as soon as the figure lies above the pooled interval, while a
# low figure is spoken of only far below it.
metric_state_levels <- c("na", "no_benchmark",
                          "reference_withheld", "reference_refused",
                          "extreme_below_pooled", "above_pooled",
                          "zero", "below_q1",
                          "q1_to_q2", "q2_to_q3", "above_q3")

# Classify each metric in a table into a state relative to reference quartiles.
# Returns a named ordered factor (metric_id → state) with two attributes.
# `at_zero` names the metrics that the department's own figure puts at exactly
# 0; the state `zero` says so only of one below a first quartile above 0.
# `figures` holds, metric for metric, the department's figure and the upper
# limit of the pooled figure's interval as the tables print them (`own` and
# `upper`), which beside_upper_limits() puts next to a metric's name.
classify_metrics <- function(table_data, identifier_col = NULL,
                             combine_cols = NULL, identifiers = NULL) {
  if (is.null(table_data) || nrow(table_data) == 0) {
    return(factor(character(0), levels = metric_state_levels, ordered = TRUE))
  }

  col_names <- names(table_data)
  own_col_name_candidates <- c("pooled_own", "rate_own")
  own_col_name <- own_col_name_candidates[own_col_name_candidates %in% col_names]

  if (!(length(own_col_name) == 1 && all(c("q1_ref", "q3_ref") %in% col_names))) {
    return(factor(character(0), levels = metric_state_levels, ordered = TRUE))
  }

  # Get row identifiers
  if (!is.null(identifiers)) {
    if (length(identifiers) != nrow(table_data)) {
      rlang::abort(
        c(
          "`identifiers` must have one value per row of `table_data`.",
          i = paste0(
            "The engine keys every row of its infectious-agent tables; the ",
            "caller passes one identity per row.")
        ),
        class = "reports_bad_identifiers")
    }
  } else if (!is.null(combine_cols) && all(combine_cols %in% names(table_data))) {
    identifiers <- apply(table_data[, combine_cols, drop = FALSE], 1, function(row) {
      paste(row, collapse = ":")
    })
  } else if (!is.null(identifier_col) && identifier_col %in% names(table_data)) {
    identifiers <- as.character(table_data[[identifier_col]])
  } else if (!is.null(rownames(table_data)) && !all(rownames(table_data) == as.character(seq_len(nrow(table_data))))) {
    identifiers <- rownames(table_data)
  } else {
    # The table has at least the quartile columns checked above.
    identifiers <- as.character(table_data[[1]])
  }

  # A figure is compared with the reference as the tables print both, at 1
  # decimal: a reference stores its quartiles and limits at that precision
  # (neoipcr's API-DESIGN.md, §13.1.4, item 2), and a department's 5.04 would
  # otherwise stand above a third quartile that prints as the same 5.0. A
  # reference that stores them in full compares alike. `sprintf()` rounds as
  # gt's number formatter does, while `round()` takes 13 of 2,000, in per cent,
  # to 0.7 where the table prints 0.6.
  printed <- function(x) {
    standing <- !is.na(x)
    x[standing] <- as.numeric(sprintf("%.1f", x[standing]))
    x
  }
  own_values <- table_data[[own_col_name]]
  own_printed <- printed(own_values)
  q1 <- printed(table_data$q1_ref)
  q3 <- printed(table_data$q3_ref)
  q2 <- if ("q2_ref" %in% col_names) printed(table_data$q2_ref) else
    q1 + (q3 - q1) / 2

  # The intervals that judge a figure whose reference gives no quartiles.
  pooled_ref <- if ("pooled_ref" %in% col_names) table_data$pooled_ref else NULL
  ci_lower_ref <- if ("ci_lower_ref" %in% col_names) table_data$ci_lower_ref else NULL
  ci_upper_ref <- if ("ci_upper_ref" %in% col_names) table_data$ci_upper_ref else NULL
  ci_lower_own <- if ("ci_lower_own" %in% col_names) table_data$ci_lower_own else NULL
  ci_upper_own <- if ("ci_upper_own" %in% col_names) table_data$ci_upper_own else NULL
  has_pooled_ci <- !is.null(pooled_ref) && !is.null(ci_lower_ref) && !is.null(ci_upper_ref)
  has_own_ci <- !is.null(ci_lower_own) && !is.null(ci_upper_own)
  upper_printed <- printed(ci_upper_ref %||% rep(NA_real_, nrow(table_data)))

  # The engine's flags beside the reference's pooled figure, as the caller's
  # benchmark join hands them over with the `_ref` suffix. A caller without
  # any of these columns — a dataset stored before the engine — keeps the
  # width gate of that older shape.
  has_engine_flags <- any(c("no_interval_ref", "df_low_ref",
                            "sparse_data_ref") %in% col_names)
  flag_column <- function(name) {
    if (name %in% col_names) table_data[[name]] else
      rep(FALSE, nrow(table_data))
  }
  no_interval_ref <- flag_column("no_interval_ref")
  df_low_ref <- flag_column("df_low_ref")
  sparse_data_ref <- flag_column("sparse_data_ref")
  pooled_flagged <- function(i) {
    # TRUE and an unreadable flag both suppress: a pooled figure that is
    # uncertain in its width, or whose uncertainty no caller can even show,
    # cannot judge another.
    !identical(no_interval_ref[i], FALSE) ||
      !identical(df_low_ref[i], FALSE) ||
      !identical(sparse_data_ref[i], FALSE)
  }

  # Classify states (check order matters)
  states <- character(length(identifiers))
  for (i in seq_along(identifiers)) {
    own <- own_values[i]
    # A reference gives all quartiles of a row or none, but its analyst can
    # withhold one of them. One that stands still judges its own side: a figure
    # above Q3 is high and one below Q1 is low, whatever else is missing.
    if (is.na(own)) {
      states[i] <- "na"
    } else if (!is.na(q3[i]) && own_printed[i] > q3[i]) {
      states[i] <- "above_q3"
    } else if (!is.na(q1[i]) && own == 0 && q1[i] > 0) {
      # A figure is below the reference range only where it falls below Q1:
      # a rare row's Q1 is itself 0, and the engine's 0 for a row nobody
      # recorded then stands within the range, not below it. The figure is
      # read in full here, since one that merely prints as 0.0 has an event,
      # which the text on a department without one would deny.
      states[i] <- "zero"
    } else if (!is.na(q1[i]) && own_printed[i] < q1[i]) {
      states[i] <- "below_q1"
    } else if (is.na(q1[i]) || is.na(q3[i])) {
      # Without any quartile the pooled figure judges, and only then: the texts
      # on a figure that it judges say that the reference gives no quartiles.
      # That its interval can carry the verdict is said by the engine's flags
      # on the row, not by the width of the interval: a design-effect interval
      # is legitimately wide where few departments enter the row, while a
      # pooled figure without an interval, one resting on fewer than 8 degrees
      # of freedom, and one flagged as sparse cannot carry it. A table stored
      # before the engine carries none of those flags, and there the width of
      # the pooled interval still gates the callout on its own
      # (NEOIPC-PERMANENT(dataset-format): see the marker at the head of this
      # file).
      states[i] <- "no_benchmark"
      if (is.na(q1[i]) && is.na(q2[i]) && is.na(q3[i]) &&
          has_pooled_ci && !is.na(pooled_ref[i]) &&
          !is.na(ci_lower_ref[i]) && !is.na(ci_upper_ref[i]) &&
          pooled_ref[i] > 0 && !pooled_flagged(i) &&
          (has_engine_flags ||
             (ci_upper_ref[i] - ci_lower_ref[i]) / pooled_ref[i] < 2.0)) {
        # A figure above the upper limit is high, whatever the department's own
        # interval: one department's counts rarely set the two intervals apart,
        # and an excess is a reason to look before it is a certain one. A low
        # figure gives no such reason. It is spoken of only below a tenth of the
        # pooled figure and with the two intervals apart, or, where the
        # department's own is missing, with the figure outside the pooled one.
        below <- if (has_own_ci && !is.na(ci_lower_own[i]) &&
                       !is.na(ci_upper_own[i]))
          printed(ci_upper_own[i]) else own_printed[i]
        if (own_printed[i] > upper_printed[i]) {
          states[i] <- "above_pooled"
        } else if (own / pooled_ref[i] < 0.1 &&
                     below < printed(ci_lower_ref[i])) {
          states[i] <- "extreme_below_pooled"
        }
      }
    } else if (!is.na(q2[i]) && own_printed[i] <= q2[i]) {
      states[i] <- "q1_to_q2"
    } else {
      states[i] <- "q2_to_q3"
    }
  }

  states <- stats::setNames(
    factor(states, levels = metric_state_levels, ordered = TRUE),
    ia_fold_identifier(identifiers)
  )
  attr(states, "at_zero") <- names(states)[own_values %in% 0]
  attr(states, "figures") <- list(own = own_printed, upper = upper_printed)
  states
}

# ── Metric state query helpers ────────────────────────────────────

# Get metric IDs in a specific state (or set of states)
get_metrics_in_state <- function(state_map, states) {
  names(state_map[state_map %in% states])
}

# Whether the department's own figure of each of `metrics` is 0: nothing was
# recorded, whatever the reference gives to compare it with.
is_at_zero <- function(state_map, metrics) {
  metrics %in% c(attr(state_map, "at_zero"),
                 get_metrics_in_state(state_map, "zero"))
}

# The directions in which a metric can stand outside the reference, with the
# states of each: outside its quartiles or, where it gives none, above the
# interval of its pooled rate or far below it. A callout lists the metrics of
# each direction in this order, so that every excess comes before what is low.
outlier_directions <- list(
  above_q3 = "above_q3",
  above_pooled = "above_pooled",
  below_q1 = c("zero", "below_q1"),
  below_pooled = "extreme_below_pooled")

# Does this state_map contain any outliers? One judged by the pooled rate
# counts: without quartiles, it is the only sign of an excess that there is.
has_outliers <- function(state_map) {
  any(state_map %in% unlist(outlier_directions))
}

# The outlier metric IDs of every direction, under the direction's name.
get_outliers <- function(state_map) {
  lapply(outlier_directions,
         function(states) get_metrics_in_state(state_map, states))
}

# The names of metrics above the pooled interval, each with the department's
# figure and the upper limit that it lies above, since no table prints that
# limit unless a setting asks for the pooled intervals: "Pneumonia: 4.2, upper
# limit 2.9". `metrics` are the names' metrics in `state_map`, whose attribute
# `figures` classify_metrics() sets. `form` is where the names stand: each as an
# "entry" of a list, or in the sentence on the "share" of patients operated on
# or on the "operations" per patient. A state map without figures has nothing to
# put beside the names.
beside_upper_limits <- function(names, metrics, state_map, sR,
                                form = "entry") {
  figures <- attr(state_map, "figures")
  if (length(names) == 0L || is.null(figures)) return(names)
  at <- match(metrics, names(state_map))
  as.character(interpolate_translation(
    switch(form,
      entry = sR$outlier$above_pooled_entry,
      share = sR$outlier$surgery_share_above_pooled_group,
      operations = sR$outlier$surgery_operations_above_pooled_group),
    .open = "{", .close = "}", name = names,
    figure = format_ci_number(figures$own[at], sR),
    limit = format_ci_number(figures$upper[at], sR)))
}

# The display label of a resistance category key, as the resistance tables
# print it. The mapping is not the identity, and it is the one the resistance
# tables apply to their row labels — which the outlier prose has to match. The
# dataset abbreviates carbapenem and colistin resistance as `car`/`cor` while
# the categories are CARBR and COLR; and the descriptive label lives under a
# `_label` key, because the bare glossary term is carried separately as
# terminology.
localize_resistance_category <- function(abr_key, sR) {
  abr_label_key <- list(
    "3gcr" = "3gcr_label",
    car = "carbr_label",
    cor = "colr_label",
    mrsa = "mrsa_label",
    vre = "vre_label"
  )[[abr_key]]
  if (!is.null(abr_label_key) && !is.null(sR[[abr_label_key]])) {
    return(sR[[abr_label_key]])
  }
  logDebug(paste0(
    "localize_metric_name: no display label found for resistance ",
    "category '{abr_key}'. Using raw identifier as fallback."))
  abr_key
}

# Localize metric name by looking up in string resources.
# `labels` is the printed label of every row identity, as the rendered table
# holds it (`ia_metric_labels()` of `infectious-agent-rows.R`): an identity in
# it takes that label, since the outlier prose must name the row as the table
# shows it. A resistance table's identity names its category beside its node,
# and the text names the category too — the table prints the same row in every
# category's block, so the bare label would name one row of a block as any
# other's. `labels` wins over the glossary, whose English keys cannot name an
# identity. For glossary identifiers, when table_name is provided, that table's
# section is checked first so that table-specific labels (e.g.,
# "CVC-associated sepsis/BSI" in the table of device-associated infections vs
# plain "CVC" in that of the risk factors) take precedence over the generic
# glossary entry. No other table's section is searched: the same identifier
# names another measure there.
localize_metric_name <- function(metric_id, sR, table_name = NULL,
                                 labels = NULL) {
  if (!is.null(labels) && metric_id %in% names(labels)) {
    if (grepl(":", metric_id, fixed = TRUE)) {
      abr_key <- strsplit(metric_id, ":", fixed = TRUE)[[1]][1]
      return(paste0(localize_resistance_category(abr_key, sR), ": ",
                    labels[[metric_id]]))
    }
    return(labels[[metric_id]])
  }

  # Check for combined identifiers (e.g., "3gcr:Enterobacteriaceae")
  if (grepl(":", metric_id)) {
    parts <- strsplit(metric_id, ":", fixed = TRUE)[[1]]
    if (length(parts) == 2) {
      abr_key <- parts[1]
      condition_key <- parts[2]
      localized_abr <- localize_resistance_category(abr_key, sR)
      # Routine is the default — omit the suffix. Only show the condition
      # for non-routine cases (e.g., "in case of 3GCR").
      if (condition_key == "routine") {
        return(localized_abr)
      }
      # Known testing conditions → parenthesized qualifier
      condition_map <- list(
        if_3gcr = "carbr_if_3gcr",
        "if_3gcr&car" = "colr_if_3gcr_and_carbr"
      )
      cond_sR_key <- condition_map[[condition_key]]
      if (!is.null(cond_sR_key) &&
          !is.null(sR[["tbl-resistance-test-rate"]][[cond_sR_key]])) {
        localized_cond <- sR[["tbl-resistance-test-rate"]][[cond_sR_key]]
        return(paste0(localized_abr, " (", localized_cond, ")"))
      }
      # Other composite IDs (e.g., infectious-agent rows of a resistance
      # table) → colon separator. The Total takes the name the table prints.
      return(paste0(localized_abr, ": ", if (condition_key == "total")
        sR$total else tools::toTitleCase(condition_key)))
    }
  }

  # Explicit metric identifier mappings for identifiers that don't match their
  # display label key directly. Uses sR keys that the table rendering code uses.
  metric_key_map <- list(
    bsi = "primary_sepsis_bsi_sc",
    hap = "pneumonia_sc",
    probiotic = "probiotics",
    ab = "any_antibiotic",
    a = "access",
    w = "watch",
    r = "reserve",
    nc = "not_classified"
  )

  # Apply key mapping (e.g., "a" → "access", "bsi" → "primary_sepsis_bsi_sc")
  folded_id <- ia_fold_identifier(metric_id)
  mapped_key <- metric_key_map[[folded_id]]
  lookup_key <- if (!is.null(mapped_key)) mapped_key else folded_id

  # Map R internal table names to sR YAML keys
  table_name_map <- list(
    incidence_density_rate_table = "tbl-incidence-density-rates",
    dev_ass_incidence_density_rate_table = "tbl-device-associated-incidence-density-rates",
    usage_density_rate_table = "tbl-risk-density-rates",
    infectious_agent_detection_rate_per_inf_type_table = "tbl-infectious-agent-detection-rate",
    resistance_test_rate_table = "tbl-resistance-test-rate",
    secondary_bsi_rate_table = "tbl-secondary-bsi-rates"
  )
  sR_table_key <- table_name_map[[table_name]] %||% table_name

  # When a table_name is provided, check that table's section first so that
  # table-specific overrides take precedence over the generic glossary.
  if (!is.null(sR_table_key) && !is.null(sR[[sR_table_key]][[lookup_key]])) {
    return(sR[[sR_table_key]][[lookup_key]])
  }

  # Try top-level keys
  if (!is.null(sR[[lookup_key]])) {
    return(sR[[lookup_key]])
  }

  # Fall back to the raw identifier; record the gap in the log channel only (it
  # never surfaces in the rendered report body).
  logDebug(paste0(
    "localize_metric_name: no display label found for metric ",
    "identifier '{metric_id}'. Using raw identifier as fallback."))
  return(metric_id)
}
