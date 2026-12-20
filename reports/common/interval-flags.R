# The read side of the intervals and flags neoipcr stores beside every figure
# and quartile, as §13.1 of its API-DESIGN.md gives them. The reports take
# these stored values as they are: nothing here re-derives a flag from a raw
# count, and an open quartile side prints as §13.1.4 says — the lower as the
# measure's minimum, the upper as open.
#
# `metric-states.R` reads the pooled row's flags itself, because its callout
# gates decide with them; the table files read theirs through `stored_flag`.
#
# NEOIPC-PERMANENT(dataset-format): never drop the older-shape fallbacks here
# or at the call sites that cross-reference this marker. A stored dataset
# outlives every release; one saved before the interval engine carries no
# interval, open-limit or flag columns, and both reports must still render it
# from the raw counts. Without the fallbacks such a dataset either loses its
# notes or no longer renders.

# The stored flag of a figure's column, failing flagged: a value no caller
# can read is an uncertainty no caller can rule out, so it counts as flagged.
# A column the dataset does not carry is no flag at all — the older shape
# keeps the flag off, and its rows come to no note here
# (NEOIPC-PERMANENT(dataset-format): see the marker at the head of this file).
# A rename of an
# engine column would read as this older shape and silently drop a footnote;
# the patients-exposed test fixtures are captured from the engine's own
# builders, so a rename turns red at their capture before any render trusts
# it; the other test fixtures name the engine columns as literals.
stored_flag <- function(data, column) {
  if (!column %in% names(data)) {
    return(rep(FALSE, nrow(data)))
  }
  flag <- data[[column]]
  ifelse(is.na(flag), TRUE, as.logical(flag))
}

# The sparse-data threshold the data's rows were flagged against, which the
# sparse footnotes name: `calculate_reference_data()` and
# `calculate_department_data()` store it in the dataset's metadata, and
# `get_benchmark_data()` stores the one threshold it flagged the merged
# figures against as the join's own `sparse_threshold` member
# (API-DESIGN.md §13.1.2), so the report prints the number the rows actually
# met rather than one of its own. The engine refuses a join of datasets
# calculated at different thresholds — only a dataset that contributes no
# comparable row keeps its own, and that row's block stands under the
# report's not-comparable notice, not among the merged figures — so the
# report reads one exact member in either shape and never re-derives it.
# Both shapes can reach the report as stored data: a reference dataset is
# read from its file, and a partner data file can carry the whole join —
# `Generate-PartnerData.R` writes `get_benchmark_data()`'s output and the
# Partner Report's data step reads such a join back as it stands.
# NEOIPC-PERMANENT(sparse-threshold-from-metadata): data serialized before
# the member existed — a dataset, or a join in a partner data file written
# before the join carried it — was flagged at this default of 16 and
# outlives every release; the report must name the default for it, the rule
# neoipcr's own `.dataset_threshold()` gives its benchmark join.
sparse_threshold_from <- function(dataset) {
  if ("dataset_names" %in% names(dataset)) {
    threshold <- dataset[["sparse_threshold"]]
    if (!is.null(threshold)) {
      return(as.integer(threshold[[1L]]))
    }
    return(16L)
  }
  meta <- dataset$metadata
  if (is.list(meta) && "sparse_threshold" %in% names(meta)) {
    return(as.integer(meta[["sparse_threshold"]][[1L]]))
  }
  16L
}

# The rule that gives the Partner Report its department dataset, held once
# so the report's data step and `Generate-PartnerData.R` calculate the same
# thing: the dataset rides the threshold of the reference it is benchmarked
# against. `get_benchmark_data()` flags every merged figure against the one
# threshold of the datasets that took part and refuses the pair at differing
# ones, so a department kept at the engine default could never be
# benchmarked against a reference stored at another; where no reference
# stands, the calculation's own default stands.
calculate_partner_department_data <- function(imported_data,
                                              reference_data = NULL) {
  if (is.null(reference_data)) {
    neoipcr::calculate_department_data(imported_data)
  } else {
    neoipcr::calculate_department_data(
      imported_data,
      sparse_threshold = sparse_threshold_from(reference_data))
  }
}

# A limit formatted as the merged column's own `gt::fmt_number()` renders the
# figure beside it: the limits go through gt's own vector formatter behind the
# report's locale, so gt's rules — rounding, decimal mark, grouping, and the
# grouping threshold — are the interval text's rules. gt's locale path takes
# that threshold from the locale's CLDR `minimum_grouping_digits`, grouping
# from 10^(that + 2) of the rounded value — 1,000 for en, de, it, and el but
# 10,000 for es and et, two of the Reference Report's languages — and ignores
# the caller's `min_sep_threshold` and `sep_mark` (gt 1.4.0); a grouping the
# reports re-implemented printed a group mark the figure beside it lacks in
# every locale whose marks differ from the string resource's. `locale` is the
# report's `locale_gt`, which every interval-bearing table has in scope. gt
# itself prints the string "NA" for a missing limit, so a missing limit stays
# NA here — `interval_display()` then voids the whole text and the cell keeps
# the bare figure.
format_ci_number <- function(x, decimals = 1L, locale) {
  missing_limit <- is.na(x)
  text <- as.character(gt::vec_fmt_number(
    if (all(missing_limit)) numeric(0) else x[!missing_limit],
    decimals = decimals, locale = locale))
  if (all(missing_limit)) {
    return(rep(NA_character_, length(x)))
  }
  out <- rep(NA_character_, length(x))
  out[!missing_limit] <- text
  out
}

# The text of the interval a merged cell prints between its parentheses, one
# entry per row: the two limits through `fmt`, the table's own number
# formatter, joined by the en dash of the CI convention. `fmt(minimum)` prints
# an open lower limit, and `open_text` an open upper one. `minimum` is one
# measure minimum or one per row — a measure whose every denominator unit
# holds a numerator has a minimum above zero, so a table mixing such rows
# passes the minimum of the row's own measure. A limit that is missing without
# its open flag — the older shape — leaves the whole text `NA`, so the caller
# merges nothing and the bare figure stands
# (NEOIPC-PERMANENT(dataset-format): see the marker at the head of this file).
interval_display <- function(lower, upper, lower_open, upper_open, minimum,
                             open_text, fmt) {
  if (length(minimum) == 1L) {
    minimum <- rep(minimum, length(lower))
  }
  vapply(seq_along(lower), function(i) {
    lo <- if (isTRUE(lower_open[i])) fmt(minimum[i]) else fmt(lower[i])
    up <- if (isTRUE(upper_open[i])) open_text else fmt(upper[i])
    if (is.na(lo) || is.na(up)) {
      NA_character_
    } else {
      paste0(lo, "–", up)
    }
  }, character(1))
}

# The columns the interval engine stores beside the figures — the effective
# value and degrees of freedom behind each interval, the flags, the open-side
# and zero-note marks, and the department counts behind them — are workings,
# never printed. Each table keeps them under its own naming: the detection
# table prefixes the per-testing-name columns with `tested_`, the agent tree
# and the patients-exposed table suffix theirs. Names a table lacks pass, so
# every converted table may hide the full set.
hide_engine_columns <- function(gt_tbl, prefixes = "", suffixes = "") {
  workings <- c(
    "effective_value", "ci_df", "no_interval", "sparse_data", "df_low",
    "few_patients", "n_contributing_patients", "q1_zero_note",
    "zero_departments", "entering_departments", "quartile_departments",
    outer(paste0("q", 1:3, "_ci_"), c("lower", "upper"),
          paste0, sep = "") |> as.vector() |>
      paste0("_open"))
  named <- as.vector(outer(prefixes, workings, function(p, w) paste0(p, w)))
  names <- as.vector(outer(named, suffixes, paste0))
  gt_tbl |> gt::cols_hide(columns = tidyselect::any_of(names))
}

# Partner-report interval helpers. Every Partner table shows the department's
# own figure and its interval beside a reference block: a pooled interval,
# three order-statistic quartiles with their own intervals, and the flags the
# interval engine stores for each dataset under its `*_own`/`*_ref` suffix.
# The reference half is identical across the rate tables, so it stands here
# once; the own half differs only in the figure, the raw-count fallback, and
# the two columns a note marks, which the table passes.
#
# These helpers answer rows by position, and gt resolves a `rows` mask
# against the data the table object carries. The `tbl_data` and figure masks
# a table hands in therefore stand in its PRINTED row order: a table that
# arranges its rows for printing arranges its data before calling here, so
# every mask marks the row it names.

# The department's own interval text, an interval that never opens a side,
# stored beside the figure under `out`. Absent bounds leave no column, and the
# cell then stands with its bare figure.
partner_own_ci_text <- function(tbl_data, sR, fmt_ci, out,
                                lower = "ci_lower_own", upper = "ci_upper_own",
                                minimum = 0) {
  if (lower %in% names(tbl_data)) {
    tbl_data[[out]] <- interval_display(
      tbl_data[[lower]], tbl_data[[upper]], FALSE, FALSE,
      minimum = minimum, open_text = sR$interval_open, fmt = fmt_ci)
  }
  tbl_data
}

# The reference's pooled interval text and the three quartile texts, the
# quartiles open on either side as the engine flags. Built only where those
# columns are present: a reference stored before the engine carries none, and
# a benchmark built without one carries nothing. `minimum` is one measure
# minimum or one per row, used on an open lower quartile limit
# (`quartile_minimum`); the pooled design-effect interval never opens a side.
# NEOIPC-PERMANENT(dataset-format): see the marker at the head of this file.
partner_ref_ci_texts <- function(tbl_data, sR, fmt_ci, minimum = 0,
                                 quartile_minimum = NULL, suffix = "_ref") {
  if (is.null(quartile_minimum)) {
    quartile_minimum <- minimum
  }
  # Every name is built from the same suffix the join gave the columns, so one
  # call words the reference's own columns (`"_ref"`) and one its share's
  # (`"_share_ref"`).
  if (paste0("ci_lower", suffix) %in% names(tbl_data)) {
    tbl_data[[paste0("pooled", suffix, "_ci_text")]] <- interval_display(
      tbl_data[[paste0("ci_lower", suffix)]],
      tbl_data[[paste0("ci_upper", suffix)]],
      FALSE, FALSE,
      minimum = minimum, open_text = sR$interval_open, fmt = fmt_ci)
  }
  if (paste0("q1_ci_lower", suffix) %in% names(tbl_data)) {
    for (q in 1:3) {
      tbl_data[[paste0("q", q, "_ci_text", suffix)]] <- interval_display(
        tbl_data[[paste0("q", q, "_ci_lower", suffix)]],
        tbl_data[[paste0("q", q, "_ci_upper", suffix)]],
        stored_flag(tbl_data, paste0("q", q, "_ci_lower_open", suffix)),
        stored_flag(tbl_data, paste0("q", q, "_ci_upper_open", suffix)),
        minimum = quartile_minimum, open_text = sR$interval_open,
        fmt = fmt_ci)
    }
  }
  tbl_data
}

# Merge the reference's pooled interval and its quartile intervals into the
# reference cells, then hide the bounds and the texts alike. A row without a
# usable interval keeps its cell bare. The setting that prints no interval
# leaves the merge out but still hides the workings columns.
partner_ref_ci_merge <- function(tbl, tbl_data, sR, ci_pattern_text,
                                 include_pooled_ci, include_quartile_ci,
                                 suffix = "_ref",
                                 pooled_column = sR$table_headers$pooled,
                                 q_columns = c(sR$table_headers$q1,
                                               sR$table_headers$q2,
                                               sR$table_headers$q3)) {
  if (paste0("ci_lower", suffix) %in% colnames(tbl$`_data`)) {
    pooled_text <- paste0("pooled", suffix, "_ci_text")
    if (include_pooled_ci) {
      tbl <- tbl |>
        gt::cols_merge(
          columns = tidyselect::all_of(c(pooled_column, pooled_text)),
          pattern = ci_pattern_text,
          rows = !is.na(tbl_data[[paste0("pooled", suffix)]]) &
            !is.na(tbl$`_data`[[pooled_text]]))
    }
    tbl <- tbl |> gt::cols_hide(columns = tidyselect::any_of(
      paste0(c("ci_lower", "ci_upper"), suffix)))
  }
  if (paste0("q1_ci_lower", suffix) %in% colnames(tbl$`_data`)) {
    if (include_quartile_ci) {
      for (q in 1:3) {
        q_text <- paste0("q", q, "_ci_text", suffix)
        tbl <- tbl |>
          gt::cols_merge(
            columns = tidyselect::all_of(c(q_columns[[q]], q_text)),
            pattern = ci_pattern_text,
            rows = !is.na(tbl_data[[paste0("q", q, suffix)]]) &
              !is.na(tbl$`_data`[[q_text]]))
      }
    }
    tbl <- tbl |> gt::cols_hide(columns = tidyselect::any_of(
      paste0("q", rep(1:3, each = 2), "_ci_",
             rep(c("lower", "upper"), 3), suffix)))
  }
  tbl <- tbl |> gt::cols_hide(columns = tidyselect::any_of(c(
    paste0("pooled", suffix, "_ci_text"),
    paste0("q", 1:3, "_ci_text", suffix))))
  tbl
}

# The reference's pooled-flag footnotes on the pooled cell: sparse data, no
# interval, and an interval resting on few degrees of freedom. They stand only
# where the engine stored the flags. `sparse_text` replaces the sparse wording
# where the measure's denominator counts units and the share form applies;
# `sparse_total_rows` names the rows that are a ratio flagged on a count, not
# a share — a table whose Total mixes the two passes them so those rows take
# the rate keys while the share rows take `sparse_text`.
partner_ref_notes <- function(tbl, tbl_data, sR, sparse_threshold,
                              include_pooled_ci, has_reference,
                              sparse_text = NULL, sparse_total_rows = NULL) {
  if (!isTRUE(has_reference) || !("sparse_data_ref" %in% names(tbl_data))) {
    return(tbl)
  }
  ref_figure <- !is.na(tbl_data$pooled_ref)
  ref_no_interval <- stored_flag(tbl_data, "no_interval_ref") & ref_figure
  ref_sparse <- stored_flag(tbl_data, "sparse_data_ref") & ref_figure &
    !ref_no_interval
  ref_df_low <- stored_flag(tbl_data, "df_low_ref") & ref_figure &
    !ref_no_interval
  sparse_rate_form <- interpolate_translation(
    if (include_pooled_ci) sR$sparse_data_footnote
    else sR$sparse_data_footnote_no_ci,
    threshold = sparse_threshold)
  if (!is.null(sparse_total_rows)) {
    # A Total row flagged sparse takes the rate keys even where the share
    # rows take the share form; the two calls mark their own rows.
    ref_total_sparse <- ref_sparse & as.logical(sparse_total_rows)
    ref_share_sparse <- ref_sparse & !as.logical(sparse_total_rows)
    if (any(ref_share_sparse, na.rm = TRUE)) {
      tbl <- tbl |>
        gt::tab_footnote(
          footnote = if (is.null(sparse_text)) sparse_rate_form else sparse_text,
          locations = cells_body(
            columns = sR$table_headers$pooled, rows = ref_share_sparse),
          placement = "right")
    }
    if (any(ref_total_sparse, na.rm = TRUE)) {
      tbl <- tbl |>
        gt::tab_footnote(
          footnote = sparse_rate_form,
          locations = cells_body(
            columns = sR$table_headers$pooled, rows = ref_total_sparse),
          placement = "right")
    }
  } else if (any(ref_sparse)) {
    tbl <- tbl |>
      gt::tab_footnote(
        footnote = if (is.null(sparse_text)) sparse_rate_form else sparse_text,
        locations = cells_body(
          columns = sR$table_headers$pooled, rows = ref_sparse),
        placement = "right")
  }
  if (any(ref_no_interval)) {
    tbl <- tbl |>
      gt::tab_footnote(
        footnote = if (include_pooled_ci) sR$no_interval_note
                   else sR$no_interval_note_short,
        locations = cells_body(
          columns = sR$table_headers$pooled, rows = ref_no_interval),
        placement = "right")
  }
  if (include_pooled_ci && any(ref_df_low)) {
    tbl <- tbl |>
      gt::tab_footnote(
        footnote = sR$df_low_footnote,
        locations = cells_body(
          columns = sR$table_headers$pooled, rows = ref_df_low),
        placement = "right")
  }
  tbl
}

# The zero note under a Q1, on the rows the engine marks, from the row's own
# zero- and entering-department counts. `suffix` is the measure and join the
# data names its columns with: `"_ref"` for a Partner table's reference
# quartiles, `""` for a reference table's own, and the share set's spellings
# of both; `column` names the display column the note marks. The
# patients-exposed pair keeps its own copy of this note: its columns name the
# join inside the measure suffix (`q1_zero_note_ref_patients_exposed`), which
# no single `suffix` spells.
q1_zero_notes <- function(tbl, tbl_data, sR, include_quartile_ci,
                          has_reference = TRUE, suffix = "_ref",
                          column = sR$table_headers$q1) {
  flag <- paste0("q1_zero_note", suffix)
  if (!isTRUE(include_quartile_ci) || !isTRUE(has_reference) ||
      !isTRUE(any(stored_flag(tbl_data, flag)))) {
    return(tbl)
  }
  zero_rows <- which(stored_flag(tbl_data, flag) &
                       !is.na(tbl_data[[paste0("q1", suffix)]]))
  for (i in zero_rows) {
    tbl <- tbl |>
      gt::tab_footnote(
        footnote = interpolate_translation(
          sR$q1_zero_note,
          zeros = format(tbl_data[[paste0("zero_departments", suffix)]][i]),
          departments = format(
            tbl_data[[paste0("entering_departments", suffix)]][i])),
        locations = cells_body(
          columns = column, rows = i),
        placement = "right")
  }
  tbl
}

# The department's own flags, on its count cell (sparse data) and its figure
# cell (no interval, few degrees of freedom, few infants). `figure` is the
# non-null own figure; `raw` is the raw count that chose the sparse note
# before the engine stored flags, or NULL for a table whose own figure never
# carried a sparse note. `count_column` and `value_column` name the two
# columns the notes mark. `prefix` names a second share's flags, as the
# tested share's `tested_*`; `sparse_text_flag` replaces the sparse wording
# where the flags decide, for a table whose denominator is named by its own
# footnote; `sparse_text_fallback` is the wording where the raw count decides,
# on a table stored with the tested columns but before the engine flags
# (NEOIPC-PERMANENT(dataset-format): see the marker at the head of this file).
partner_own_notes <- function(tbl, tbl_data, sR, sparse_threshold,
                              include_rate_ci, figure, count_column,
                              value_column, raw = NULL, prefix = "",
                              sparse_text_flag = NULL,
                              sparse_text_fallback = NULL) {
  use_flags <- paste0(prefix, "sparse_data_own") %in% names(tbl_data)
  own_no_interval <- if (use_flags &&
                         paste0(prefix, "no_interval_own") %in%
                           names(tbl_data)) {
    stored_flag(tbl_data, paste0(prefix, "no_interval_own")) & figure
  } else {
    rep(FALSE, nrow(tbl_data))
  }
  own_df_low <- if (use_flags &&
                    paste0(prefix, "df_low_own") %in% names(tbl_data)) {
    stored_flag(tbl_data, paste0(prefix, "df_low_own")) & figure &
      !own_no_interval
  } else {
    rep(FALSE, nrow(tbl_data))
  }
  own_few_patients <- if (use_flags &&
                          paste0(prefix, "few_patients_own") %in%
                            names(tbl_data)) {
    # The note speaks of the width of the interval, so a row the engine
    # stored without one carries the no-interval note alone.
    stored_flag(tbl_data, paste0(prefix, "few_patients_own")) & figure &
      !own_no_interval
  } else {
    rep(FALSE, nrow(tbl_data))
  }
  own_sparse <- if (use_flags) {
    stored_flag(tbl_data, paste0(prefix, "sparse_data_own")) & figure
  } else if (!is.null(raw)) {
    figure & raw < sparse_threshold
  } else {
    rep(FALSE, nrow(tbl_data))
  }
  if (any(own_sparse & !own_no_interval, na.rm = TRUE)) {
    own_sparse_text <- if (use_flags && !is.null(sparse_text_flag)) {
      sparse_text_flag
    } else if (!use_flags && !is.null(sparse_text_fallback)) {
      sparse_text_fallback
    } else {
      interpolate_translation(
        if (include_rate_ci) sR$sparse_data_footnote
        else sR$sparse_data_footnote_no_ci,
        threshold = sparse_threshold)
    }
    tbl <- tbl |>
      gt::tab_footnote(
        footnote = own_sparse_text,
        locations = cells_body(
          columns = count_column, rows = own_sparse & !own_no_interval),
        placement = "right")
  }
  if (any(own_no_interval)) {
    tbl <- tbl |>
      gt::tab_footnote(
        footnote = if (include_rate_ci) sR$no_interval_note
                   else sR$no_interval_note_short,
        locations = cells_body(
          columns = value_column, rows = own_no_interval),
        placement = "right")
  }
  if (include_rate_ci && any(own_df_low)) {
    tbl <- tbl |>
      gt::tab_footnote(
        footnote = sR$df_low_footnote,
        locations = cells_body(
          columns = value_column, rows = own_df_low),
        placement = "right")
  }
  if (include_rate_ci && any(own_few_patients)) {
    tbl <- tbl |>
      gt::tab_footnote(
        footnote = sR$few_patients_footnote,
        locations = cells_body(
          columns = value_column, rows = own_few_patients),
        placement = "right")
  }
  tbl
}

# Merge the department's own interval text into its figure cell and hide the
# bounds and the text. `figure` is the non-null own figure. The bounds stand
# under their own names only when the setting prints an own interval.
partner_own_ci_merge <- function(tbl, tbl_data, sR, ci_pattern_text, figure,
                                 value_column, text_column,
                                lower = "ci_lower_own",
                                upper = "ci_upper_own") {
  if (lower %in% colnames(tbl$`_data`)) {
    if (text_column %in% colnames(tbl$`_data`)) {
      tbl <- tbl |>
        gt::cols_merge(
          columns = tidyselect::all_of(c(value_column, text_column)),
          pattern = ci_pattern_text,
          rows = figure & !is.na(tbl$`_data`[[text_column]]))
    }
    tbl <- tbl |> gt::cols_hide(
      columns = tidyselect::any_of(c(lower, upper)))
  }
  tbl <- tbl |> gt::cols_hide(
    columns = tidyselect::any_of(text_column))
  tbl
}
