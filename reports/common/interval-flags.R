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
# A rename of an engine column would read as this older shape and silently
# drop a footnote, so test-pooled-figure-flags.R asks the tables that the
# engine itself calculated for each flag by its name.
stored_flag <- function(data, column) {
  if (!column %in% names(data)) {
    return(rep(FALSE, nrow(data)))
  }
  flag <- data[[column]]
  ifelse(is.na(flag), TRUE, as.logical(flag))
}

# The rows of a department's own figures whose interval has an uncertain width
# itself: few infants carry the figure, or they contribute so unequally that
# its design effect rests on few degrees of freedom. The engine flags the two
# apart; for a department, whose clusters are its infants, both mean what
# `few_patients_footnote` says, while `df_low_footnote` speaks of departments
# and belongs to a pooled figure alone.
few_infants_rows <- function(data, prefix = "", suffix = "_own") {
  stored_flag(data, paste0(prefix, "few_patients", suffix)) |
    stored_flag(data, paste0(prefix, "df_low", suffix))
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
#
# A reference goes to the calculation as well: a figure of a department that
# too few of its infants carry to show how much their events cluster takes the
# design effect that the reference stores over all its patients, while a
# figure on 8 degrees of freedom or more keeps its own (API-DESIGN.md §13.1.4,
# item 4). The reference of a birth-weight class or a gestational-age range
# stores none. So `overall_reference_data` takes the overall reference of the
# same edition beside it, which lends its design effects alone: the department
# is compared with `reference_data`. A reference that holds effects itself
# gives its own, whatever stands beside it.
#
# Without the overall one, a reference that holds no such effects leaves the
# department's figures the effect of its own data. The engine refuses each of
# the two under its own class:
#   1. The reference of a class or range (`neoipcr_ref_not_whole_range`).
#   2. A dataset calculated before the reference stored the table of the
#      surgical site infection rate (`neoipcr_table_not_in_dataset`).
#      NEOIPC-PERMANENT(dataset-format): never drop this fallback. A stored
#      dataset outlives every release, and without it a Partner Report
#      against such a reference no longer renders.
# A dataset that was given as the overall reference and is one of the two is
# refused, since the caller asked for its effects.
calculate_partner_department_data <- function(imported_data,
                                              reference_data = NULL,
                                              overall_reference_data = NULL) {
  if (is.null(reference_data)) {
    if (!is.null(overall_reference_data)) {
      rlang::abort(
        paste0("The overall reference lends its design effects to a comparison ",
               "with the reference of a class or range, and no such reference ",
               "was given."),
        class = "neoipc_overall_reference_alone")
    }
    return(neoipcr::calculate_department_data(imported_data))
  }
  threshold <- sparse_threshold_from(reference_data)
  calculate <- function(ref) {
    neoipcr::calculate_department_data(
      imported_data, ref = ref, sparse_threshold = threshold)
  }
  if (!is.null(overall_reference_data)) {
    overall_threshold <- sparse_threshold_from(overall_reference_data)
    if (overall_threshold != threshold) {
      rlang::abort(
        sprintf(paste0(
          "The two references were calculated at different sparse-data ",
          "thresholds, %d for the one compared with and %d for the overall ",
          "one, so they are not of one edition."),
          threshold, overall_threshold),
        class = "neoipc_overall_reference_threshold")
    }
    period <- reference_period(reference_data)
    overall_period <- reference_period(overall_reference_data)
    if (!identical(overall_period, period)) {
      rlang::abort(
        sprintf(paste0(
          "The two references are of different periods, %s for the one ",
          "compared with and %s for the overall one, so they are not of one ",
          "edition."),
          period, overall_period),
        class = "neoipc_overall_reference_period")
    }
  }
  # Without an overall reference, this calculates without any.
  with_overall <- function(cnd) calculate(overall_reference_data)
  tryCatch(
    calculate(reference_data),
    neoipcr_ref_not_whole_range = with_overall,
    neoipcr_table_not_in_dataset = with_overall)
}

# The period a reference was asked for, by the end of the infants' surveillance,
# as "2024-01-01 to 2024-12-31"; a side without a limit reads as "open".
reference_period <- function(dataset) {
  options <- dataset$metadata$dataset_options
  limits <- lapply(c("surveillance_end_from", "surveillance_end_to"),
                   function(name) options[[name]] %||% "open")
  paste(vapply(limits, format, character(1)), collapse = " to ")
}

# Whether the metadata of a joined benchmark names the reference whose design
# effects the department's own figures took, where NULL or NA means they took
# none. The one place that condition is read, by the caution below and by the
# choice of the text on the department's own intervals.
network_effects_named <- function(benchmark) {
  effects <- benchmark$metadata$own$network_effects
  !(is.null(effects) || is.na(effects))
}

# What whoever builds a Partner Report should know where the figures of its
# department took no design effects of the network, or NULL where they did or
# where the report compares with no reference. `benchmark` is what
# `get_benchmark_data()` gave, whose metadata name the reference that lent the
# effects.
# NEOIPC-PERMANENT(dataset-format): a dataset stored before the metadata named
# it took none, and reads so here.
network_effects_caution <- function(benchmark) {
  if (!"ref" %in% benchmark$dataset_names ||
      network_effects_named(benchmark)) {
    return(NULL)
  }
  paste0(
    "The department's figures were calculated without the network's design ",
    "effects, so the confidence intervals of those that few infants carry may ",
    "be too narrow.",
    if (reference_records_range_bound(benchmark, "ref")) paste0(
      " The reference of a birth-weight class or gestational-age range holds ",
      "none; the calculation takes them from the overall reference, where it ",
      "is given that beside it."))
}

# Whether the interval engine calculated the figures of `dataset` — the
# method its texts then name — or an earlier release stored them. Only the
# engine writes a flag column beside every interval, in every kind of
# dataset: `no_interval` on the overall figures, `no_interval_own` beside a
# department's own, `no_interval_ref` beside a reference's; a figure that
# carries a measure or a test keeps the word and the side in its flag, as
# in `no_interval_share_own` or `tested_no_interval_own`. A dataset stored
# by an earlier release holds the limits of its exact Poisson, Wilson, and
# bootstrap intervals and none of these flags. The flags, not the design
# effect, are the sign that holds for every report: a class or range takes
# the overall reference's design effect and stores none of its own.
# `reports/Partner-Report/metric-states.R` tells the two shapes apart by the
# reference side's flags. `side` is "own" for the Partner Report, whose texts
# describe the department's own intervals and whose data calculated today
# always carries their flags, and "reference" for the Reference Report; a
# stored Partner join carries the reference side's flags from its stored
# reference and must still read as stored.
# NEOIPC-PERMANENT(dataset-format): a stored dataset outlives every release,
# and a rename of one of these columns, or a call that stops naming the
# department's dataset `own`, reads a new dataset as a stored one.
interval_engine_workings <- function(dataset, side) {
  flag <- if (side == "own") "no_interval.*_own$" else "no_interval"
  any(vapply(dataset, function(member) {
    is.data.frame(member) && any(grepl(flag, names(member)))
  }, logical(1)))
}

# Whether any table of a joined benchmark holds a pooled figure of the
# reference. The figures decide: a join that refuses every table of its
# reference, as of one stored under other rate definitions, still names the
# reference and leaves the columns of its figures empty.
holds_reference_figures <- function(benchmark) {
  any(vapply(benchmark, function(member) {
    is.data.frame(member) &&
      !all(is.na(member[grepl("^pooled.*_ref$", names(member))]))
  }, logical(1)))
}

# A limit formatted as the merged column's own `gt::fmt_number()` renders the
# figure beside it: the limits go through gt's own vector formatter, so the
# marks and grouping the reader sees between them are those of the figure
# they flank: the decimal mark and the group mark of the string resources
# `sR`, and no group mark at four digits. No call hands gt a locale, which
# would put the locale's own marks and grouping in their place (gt 1.4.0). gt
# itself prints the string "NA" for a missing limit, so a missing limit stays
# NA here — `interval_display()` then voids the whole text and the cell keeps
# the bare figure.
format_ci_number <- function(x, sR, decimals = 1L) {
  missing_limit <- is.na(x)
  text <- as.character(gt::vec_fmt_number(
    if (all(missing_limit)) numeric(0) else x[!missing_limit],
    decimals = decimals, dec_mark = sR$decimal_mark,
    sep_mark = sR$digit_group_separator, min_sep_threshold = 2))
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
#
# `whole` marks the rows whose limits print as whole percents, one value or
# one per row (`whole_percent_rows()`); `fmt` then takes `decimals = 0L`. A
# limit that the dataset stores with decimals is rounded outwards there, the
# lower one down and the upper one up, so that no interval prints narrower
# than it is or leaves its own figure out; the inner rounding keeps a whole
# number that a binary fraction misses by a hair from moving to the next one.
# NEOIPC-PERMANENT(dataset-format): only a dataset stored before the engine
# rounded such limits itself holds one with decimals, and it outlives every
# release.
#
# `reference_ratio` marks the rows that hold a reference's pooled rate or
# ratio, one value or one per row, as `rounded_ratios()` gives them; `fmt` then
# takes `decimals = 0L` as well.
# From 10 on, the engine stores the upper limit of such a figure with no more
# than two digits where few departments contribute or the row is sparse, and
# the lower limit of a sparse rate of surgical site infections too, and no
# column names these limits (API-DESIGN.md §13.1.4, item 2). So an upper limit
# there that is a whole number prints as one, and so does a lower one beside
# it: "120.0" would claim a precision that the limit does not have. A lower
# limit alone is one by chance, since no row has two digits there alone.
interval_display <- function(lower, upper, lower_open, upper_open, minimum,
                             open_text, fmt, whole = FALSE,
                             reference_ratio = FALSE) {
  if (length(minimum) == 1L) {
    minimum <- rep(minimum, length(lower))
  }
  if (length(whole) == 1L) {
    whole <- rep(whole, length(lower))
  }
  if (length(reference_ratio) == 1L) {
    reference_ratio <- rep(reference_ratio, length(lower))
  }
  whole_number <- function(x) isTRUE(x >= 10 && round(x, 6) == round(x))
  limit <- function(x, i, outwards) {
    if (isTRUE(whole[i])) {
      return(fmt(outwards(round(x, 6)), decimals = 0L))
    }
    if (isTRUE(reference_ratio[i]) && whole_number(upper[i]) &&
        whole_number(x)) {
      return(fmt(x, decimals = 0L))
    }
    fmt(x)
  }
  vapply(seq_along(lower), function(i) {
    lo <- limit(if (isTRUE(lower_open[i])) minimum[i] else lower[i], i, floor)
    up <- if (isTRUE(upper_open[i])) open_text else limit(upper[i], i, ceiling)
    if (is.na(lo) || is.na(up)) {
      NA_character_
    } else {
      paste0(lo, "–", up)
    }
  }, character(1))
}

# Which rows hold a figure whose limits the reference's dataset rounds to two
# digits from 10 on: its rates and ratios, `rows` with one value or one per row,
# where the dataset is one that rounds them. A share of patient-days, such as
# that of the days with a device or a single antibiotic, is none.
# NEOIPC-PERMANENT(dataset-format): a dataset of neoipcr 0.0.0.9008 names no
# versions of its rate definitions, holds every limit with its decimal, and
# outlives every release. A class's or range's dataset of today names them, but
# not what the interval of a surgical site infection rate needs.
rounded_ratios <- function(metadata, rows = TRUE) {
  rows & !is.null(metadata$rate_definitions)
}

# Whether any quartile of a table prints an interval, which decides how wide its
# columns are. `suffix` is what the table's columns carry behind the name of the
# limit, one or several. Every limit counts, since an open one is stored as
# missing: with 15 departments, the first quartile has no lower limit in any row,
# and the third no upper one.
any_quartile_interval <- function(data, suffix = "") {
  limits <- outer(
    paste0(rep(c("q1", "q2", "q3"), each = 2L), c("_ci_lower", "_ci_upper")),
    suffix, paste0)
  any(!is.na(unlist(data[intersect(limits, names(data))])))
}

# Whether any row of a table shows a quartile. `suffix` is what the columns of
# the quartiles carry behind their names, one or several.
shows_quartile <- function(data, suffix = "") {
  quartiles <- outer(c("q1", "q2", "q3"), suffix, paste0)
  any(!is.na(unlist(data[intersect(quartiles, names(data))])))
}

# How a table prints an interval with its figure: in the pattern that the report
# has for a table whose quartiles crowd it, on a line of its own beside their
# intervals, and else on the figure's line.
interval_pattern <- function(data, suffix = "") {
  if (shows_quartile(data, suffix)) ci_pattern_text_default else
    ci_pattern_text_inline
}

# How many departments enter the quartiles of each row, for the note beneath a
# table, which says so only of a measure whose quartiles show in some row: `NA`
# in every row otherwise. `rows` picks the rows of a measure that has columns of
# its own in the built table.
shown_quartile_departments <- function(data, suffix = "",
                                       rows = rep(TRUE, nrow(data))) {
  data <- data[rows, ]
  counts <- data[[paste0("quartile_departments", suffix)]]
  if (shows_quartile(data, suffix)) counts else rep(NA, length(counts))
}

# The least share of a table's width, in percent, of a column that is alone
# beneath its group's head, so that the head keeps its words whole: "Reference
# data" in English, "Referenzdaten" in German.
single_head_width <- 15

# The widths of a built table's printed columns, in percent and named by the
# columns, or NULL where a column has none, as one of the dataset that the
# table's code does not know. The widths are layout alone, so the table then
# keeps those that it has, and no dataset ends a render over them. The log names
# the column, but only here: a table whose widths nothing sets anew, such as a
# department's own or one that shows its quartiles, can print it without a word.
column_widths <- function(gt_tbl) {
  head <- gt_tbl$`_boxhead`
  visible <- head$type %in% c("default", "stub")
  percent <- vapply(head$column_width[visible], function(width) {
    width <- unlist(width)
    if (length(width) == 1L && grepl("^[0-9.]+%$", width))
      as.numeric(sub("%", "", width, fixed = TRUE)) else NA_real_
  }, numeric(1L))
  names(percent) <- head$var[visible]
  if (anyNA(percent)) {
    logWarn(logger::skip_formatter(paste0(
      "A table prints a column without a width in percent: ",
      paste(names(percent)[is.na(percent)], collapse = ", "))),
      namespace = "report-common")
    return(NULL)
  }
  percent
}

# The widths `percent` with `least` for each of the columns `narrow`. The other
# columns give up the room in proportion to their widths.
widen_columns <- function(percent, narrow, least) {
  total <- sum(percent)
  percent[narrow] <- least
  percent[!narrow] <- percent[!narrow] *
    (total - sum(percent[narrow])) / sum(percent[!narrow])
  percent
}

set_column_widths <- function(gt_tbl, percent) {
  gt::cols_width(gt_tbl, .list = Map(function(column, width) {
    rlang::new_formula(column, gt::pct(width))
  }, names(percent), unname(percent)))
}

# A built table without the quartiles that none of its rows shows: three columns
# of dashes would take their room from the intervals. The other columns share
# the room in proportion to their widths, down to `single_head_width` for one
# that this leaves alone beneath its group's head. `measures` gives the built
# columns of the three quartiles, once for each measure that the table has.
leave_out_empty_quartiles <- function(
    gt_tbl, sR,
    measures = list(unlist(sR$table_headers[c("q1", "q2", "q3")]))) {
  head <- gt_tbl$`_boxhead`
  visible <- head$type %in% c("default", "stub")
  empty <- unlist(lapply(measures, function(columns) {
    columns <- intersect(columns, head$var[visible])
    if (all(is.na(unlist(gt_tbl$`_data`[columns])))) columns
  }))
  if (length(empty) == 0L) {
    return(gt_tbl)
  }
  widths <- column_widths(gt_tbl)
  gt_tbl <- gt::cols_hide(gt_tbl, columns = tidyselect::all_of(empty))
  if (is.null(widths)) {
    return(gt_tbl)
  }
  percent <- widths[!names(widths) %in% empty]
  percent <- percent * sum(widths) / sum(percent)
  alone <- unlist(Filter(function(beneath) length(beneath) == 1L, lapply(
    gt_tbl$`_spanners`$vars, intersect, names(percent))))
  narrow <- names(percent) %in% alone & percent < single_head_width
  if (any(narrow)) {
    percent <- widen_columns(percent, narrow, single_head_width)
  }
  set_column_widths(gt_tbl, percent)
}

# The tables of both reports that print quartiles, by the parameter that shows
# each: the dataset's table, and the measures in it whose quartiles print, by
# what the names of their columns carry behind the quartile's.
tables_with_quartiles <- list(
  includeRiskDensityRateTable = list(
    usage_density_rate_table = "", patients_exposed_table = ""),
  includeAntibioticUtilisationTable = list(
    antibiotic_utilization_table = c("", "_share")),
  includeSurgicalProcedureRateTable = list(
    surgery_rate_table = c("_share", "_operations")),
  includeIncidenceDensityTable = list(incidence_density_rate_table = ""),
  includeDeviceAssociatedIncidenceDensityTable = list(
    dev_ass_incidence_density_rate_table = ""),
  includeSecondaryBsiRateTable = list(secondary_bsi_rate_table = ""),
  includeInfectiousAgentDetectionRateTable = list(
    infectious_agent_detection_rate_per_inf_type_table = ""),
  includeAntibioticResistanceTestRateTable = list(
    resistance_test_rate_table = ""),
  includeAgentPerInfectionRateTable = list(
    infectious_agent_detection_rate_per_agent_table = ""),
  includeInfectiousAgentSpeciesTable = list(
    infectious_agent_detection_rate_per_agent_ontology_table = ""),
  includeResistantPathogenInfectionRateTable = list(
    abr_infection_rate_table = ""),
  includeOrganismResistanceRateTable = list(
    infectious_agent_resistance_rate_table = ""))

# Whether the dataset holds a quartile for any table that the report's
# parameters show, which every methods text that speaks of quartiles asks first.
# The figures decide and not whether the dataset has a reference: beside a
# reference of an earlier release, the join can leave each of the reference's
# figures empty. A table that the report replaces with a line, as the Partner
# Report does without data of the department's own, counts as well. `suffix` is
# the one a join gave the reference's columns, and `rows` says which rows the
# two tables of resistances by infectious agent print, the reporting groups or
# the whole ontology.
report_shows_quartiles <- function(dataset, params, suffix = "",
                                   rows = "groups") {
  shown <- vapply(names(tables_with_quartiles),
                  function(name) isTRUE(params[[name]]), logical(1))
  tables <- unlist(unname(tables_with_quartiles[shown]), recursive = FALSE)
  any(vapply(names(tables), function(table) {
    ontology <- if (table %in% c("abr_infection_rate_table",
                                 "infectious_agent_resistance_rate_table"))
      sub("_table$", "_ontology_table", table) else ""
    held <- if (identical(rows, "ontology") && !is.null(dataset[[ontology]]))
      dataset[[ontology]] else dataset[[table]]
    # NEOIPC-PERMANENT(dataset-format): a stored dataset outlives every
    # release, and an earlier one has this table under its earlier name.
    if (is.null(held) &&
        identical(table, "infectious_agent_resistance_rate_table")) {
      held <- dataset$organism_resistance_rate_table
    }
    is.data.frame(held) && shows_quartile(held, paste0(tables[[table]], suffix))
  }, logical(1)))
}

# The rows of a reference's shares whose limits print as whole percents: those
# that its dataset flags as sparse. The engine stores the limits of such a row
# in whole percents (API-DESIGN.md §13.1.4, item 2), and "14.0" would claim a
# precision the limit does not have. The flag decides and not the value, since
# a limit stored with a decimal can be a whole number too.
# The figure itself keeps its decimal, and so do the limits of a department's
# own share, which its dataset stores in full.
#
# `share` says which rows are shares, TRUE for a table that holds nothing
# else. A share here is a figure in percent whose flag tests its denominator:
# a rate over days, a share of patient-days included, a mean, and the total of
# the infectious agents per 100 infections keep the decimal, flagged or not.
# `prefix` and `suffix` name the flag's column as the table spells it.
whole_percent_rows <- function(data, prefix = "", suffix = "", share = TRUE) {
  share & stored_flag(data, paste0(prefix, "sparse_data", suffix))
}

# The note that says what an open upper limit means, beneath a table that
# prints one. A merged cell alone shows its interval's text, so the merges
# decide and not the columns behind them, which a setting can leave unprinted.
open_limit_note <- function(gt_tbl, sR) {
  ending <- paste0("–", sR$interval_open)
  prints_open <- function(merge) {
    any(vapply(merge$vars[-1L], function(column) {
      any(endsWith(as.character(gt_tbl$`_data`[[column]][merge$rows]), ending),
          na.rm = TRUE)
    }, logical(1)))
  }
  if (!any(vapply(gt_tbl$`_col_merge`, prints_open, logical(1)))) {
    return(gt_tbl)
  }
  gt_tbl |>
    gt::tab_source_note(source_note = interpolate_translation(
      sR$interval_open_note, open = sR$interval_open))
}

# The notes of the figures a table prints without a confidence interval. The
# engine gives a pooled figure none from fewer than 5 departments
# (API-DESIGN.md §13.1.4, item 2), whatever the data would allow, and sets
# `few_departments` beside it; every other figure without one lacks it because
# its uncertainty cannot be estimated. `rows` marks the figures without an
# interval and `few_departments` those with that flag; `column` names the
# printed column the notes mark. `include_ci` says whether the table prints
# intervals at all, since the clause on the absent one drops where it prints
# none.
#
# A figure over surgical site infections needs more than 5 departments for its
# interval (`ssi_interval_minimum_note()`). `below_minimum` marks those below
# what it needs, and `minimum_note` says what that is, ready to print, in place
# of the two notes. Without that note, as in a dataset from before the engine
# had this minimum, the rows take the notes of every other figure.
no_interval_notes <- function(tbl, sR, column, rows, few_departments,
                              include_ci, below_minimum = FALSE,
                              minimum_note = NULL) {
  note <- function(tbl, rows, text) {
    if (!any(rows)) {
      return(tbl)
    }
    tbl |>
      gt::tab_footnote(
        footnote = text,
        locations = gt::cells_body(columns = tidyselect::all_of(column),
                                   rows = rows),
        placement = "right")
  }
  below <- rows & below_minimum & !is.null(minimum_note)
  tbl |>
    note(below, minimum_note) |>
    note(rows & !below & few_departments,
         if (include_ci) sR$few_departments_note
         else sR$few_departments_note_short) |>
    note(rows & !below & !few_departments,
         if (include_ci) sR$no_interval_note else sR$no_interval_note_short)
}

# The columns the interval engine stores beside the figures — the effective
# value and degrees of freedom behind each interval, the design effect, the
# flags, the open-side and zero-note marks, and the department counts behind
# them — are workings, never printed. Each table keeps them under its own
# naming: the detection table prefixes the per-testing-name columns with
# `tested_`, the agent tree and the patients-exposed table suffix theirs.
# Names a table lacks pass, so every converted table may hide the full set.
hide_engine_columns <- function(gt_tbl, prefixes = "", suffixes = "") {
  workings <- c(
    "effective_value", "ci_df", "design_effect", "no_interval",
    "few_departments", "below_interval_minimum",
    "resistant_in_few_departments", "sparse_data", "df_low",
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
# `share` names the rows that are shares, whose pooled limits print as whole
# percents where the reference flags them as sparse (`whole_percent_rows()`);
# `ratio` names those whose limits print a whole number from 10 on as one
# (`rounded_ratios()`). `fmt_ci` takes `decimals` for both.
# NEOIPC-PERMANENT(dataset-format): see the marker at the head of this file.
partner_ref_ci_texts <- function(tbl_data, sR, fmt_ci, minimum = 0,
                                 quartile_minimum = NULL, suffix = "_ref",
                                 share = FALSE, ratio = FALSE) {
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
      minimum = minimum, open_text = sR$interval_open, fmt = fmt_ci,
      whole = whole_percent_rows(tbl_data, suffix = suffix, share = share),
      reference_ratio = ratio)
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
# the rate keys while the share rows take `sparse_text`. `prefix` and `suffix`
# spell the flag and pooled-figure columns: the suffix is `"_ref"` for the
# reference's rates, the share set's `"_share_ref"` for the reference's share,
# and in the Reference Report the infection type of a share (`"_bsi"`); the
# prefix is `"tested_"` for a share tested. `column` names the display column
# the notes mark. `minimum_note` is what `no_interval_notes()` takes for a
# figure over surgical site infections.
partner_ref_notes <- function(tbl, tbl_data, sR, sparse_threshold,
                              include_pooled_ci, has_reference,
                              sparse_text = NULL, sparse_total_rows = NULL,
                              prefix = "", suffix = "_ref",
                              column = sR$table_headers$pooled,
                              minimum_note = NULL) {
  name <- function(part) paste0(prefix, part, suffix)
  if (!isTRUE(has_reference) ||
      !(name("sparse_data") %in% names(tbl_data))) {
    return(tbl)
  }
  ref_figure <- !is.na(tbl_data[[name("pooled")]])
  ref_no_interval <- stored_flag(tbl_data, name("no_interval")) & ref_figure
  ref_sparse <- stored_flag(tbl_data, name("sparse_data")) & ref_figure &
    !ref_no_interval
  ref_df_low <- stored_flag(tbl_data, name("df_low")) & ref_figure &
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
            columns = column, rows = ref_share_sparse),
          placement = "right")
    }
    if (any(ref_total_sparse, na.rm = TRUE)) {
      tbl <- tbl |>
        gt::tab_footnote(
          footnote = sparse_rate_form,
          locations = cells_body(
            columns = column, rows = ref_total_sparse),
          placement = "right")
    }
  } else if (any(ref_sparse)) {
    tbl <- tbl |>
      gt::tab_footnote(
        footnote = if (is.null(sparse_text)) sparse_rate_form else sparse_text,
        locations = cells_body(
          columns = column, rows = ref_sparse),
        placement = "right")
  }
  tbl <- tbl |>
    no_interval_notes(
      sR, column, ref_no_interval,
      few_departments = stored_flag(tbl_data, name("few_departments")),
      include_ci = include_pooled_ci,
      below_minimum = stored_flag(tbl_data, name("below_interval_minimum")),
      minimum_note = minimum_note)
  if (include_pooled_ci && any(ref_df_low)) {
    tbl <- tbl |>
      gt::tab_footnote(
        footnote = sR$df_low_footnote,
        locations = cells_body(
          columns = column, rows = ref_df_low),
        placement = "right")
  }
  tbl
}

# The methods text on the quartiles, by the least number of departments behind
# the quartiles that `dataset` holds: 15, or 5 where a table still holds a
# quartile that fewer than 15 departments enter, or one of which it does not
# say how many do. `suffix` is the one a join gave the reference's columns.
# NEOIPC-PERMANENT(dataset-format): never drop the text of the lower minimum. A
# stored dataset outlives every release, and the present text would deny the
# quartiles that the tables print from it.
quartiles_text <- function(dataset, sR, suffix = "") {
  of_fewer <- function(table) {
    if (!is.data.frame(table)) {
      return(FALSE)
    }
    quartiles <- grep(paste0("^q1(_[a-z]+)?", suffix, "$"), names(table),
                      value = TRUE)
    any(vapply(quartiles, function(column) {
      beside <- function(name) sub("q1", name, column, fixed = TRUE)
      # The overview's counts of earlier releases hold quartiles that no
      # report prints, and no pooled figure beside them.
      if (!beside("pooled") %in% names(table)) {
        return(FALSE)
      }
      entering <- table[[beside("quartile_departments")]]
      if (is.null(entering)) entering <- rep(NA_integer_, nrow(table))
      any(!is.na(table[[column]]) & (is.na(entering) | entering < 15L))
    }, logical(1)))
  }
  if (any(vapply(dataset, of_fewer, logical(1)))) {
    sR$methods$quartiles_stored
  } else {
    sR$methods$quartiles
  }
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
        # gt reads a name in `rows` as a column of the table before it looks
        # for a variable, and the table of resistance testing has a column `i`.
        locations = cells_body(
          columns = column, rows = !!i),
        placement = "right")
  }
  tbl
}

# The department's own flags, on its count cell (sparse data) and its figure
# cell (no interval, few infants). `figure` is the non-null own figure; `raw`
# is the raw count that chose the sparse note before the engine stored flags,
# or NULL for a table whose own figure never carried a sparse note.
# `count_column` and `value_column` name the two columns the notes mark.
# `prefix` names a second share's flags, as the tested share's `tested_*`;
# `suffix` spells the flag columns, `"_own"` for the measure's own flags and
# `"_share_own"` for a share's own; `sparse_text_flag` replaces the sparse
# wording where the flags decide, for a table whose denominator is named by
# its own footnote; `sparse_text_fallback` is the wording where the raw count
# decides, on a table stored with the tested columns but before the engine flags
# (NEOIPC-PERMANENT(dataset-format): see the marker at the head of this file).
partner_own_notes <- function(tbl, tbl_data, sR, sparse_threshold,
                              include_rate_ci, figure, count_column,
                              value_column, raw = NULL, prefix = "",
                              suffix = "_own",
                              sparse_text_flag = NULL,
                              sparse_text_fallback = NULL) {
  use_flags <- paste0(prefix, "sparse_data", suffix) %in% names(tbl_data)
  own_no_interval <- if (use_flags &&
                         paste0(prefix, "no_interval", suffix) %in%
                           names(tbl_data)) {
    stored_flag(tbl_data, paste0(prefix, "no_interval", suffix)) & figure
  } else {
    rep(FALSE, nrow(tbl_data))
  }
  # The note speaks of the width of the interval, so a row the engine stored
  # without one carries the no-interval note alone.
  own_few_infants <- few_infants_rows(tbl_data, prefix, suffix) & figure &
    !own_no_interval
  own_sparse <- if (use_flags) {
    stored_flag(tbl_data, paste0(prefix, "sparse_data", suffix)) & figure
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
  if (include_rate_ci && any(own_few_infants)) {
    tbl <- tbl |>
      gt::tab_footnote(
        footnote = sR$few_patients_footnote,
        locations = cells_body(
          columns = value_column, rows = own_few_infants),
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
