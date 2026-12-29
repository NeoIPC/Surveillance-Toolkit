# Shape and scale for the antibiotic tables, across the neoipcr release.
#
# The antibiotic utilization and risk-density tables neoipcr returns changed
# shape at the merge at `d3a3bde`: the utilization table's use rate moved from
# per 100 to per 1000 patient-days and gained the share of patients receiving
# each substance or group, and the risk-density table gained the
# Not-classified (`nc`) and Access-share (`access_share`) rows. A stored
# reference dataset predates that merge and keeps the earlier shape forever,
# so the reports read both. They detect the shape by the columns the getter
# returns, never by a version string: a serialized dataset carries no release
# it was written under, and only the columns it holds say what it has.
#
# NEOIPC-PERMANENT(dataset-format): never drop this. A stored reference
# dataset outlives every release, and one written under the earlier shape
# keeps those columns and their per-100 wording permanently, no matter how the
# reports evolve.

# A days-of-therapy-shape antibiotic table carries the share of the patients who
# received a substance beside the use rate. The table's name for that share
# depends on which getter built it: `get_benchmark_data()`'s antibiotic table
# suffixes every non-structural column with its side (`_own` or `_ref`), the
# structural keys being the only unsuffixed ones, so its share is
# `pooled_share_own` or `pooled_share_ref`; the Reference Report reads the
# reference-only `get_antibiotic_utilization_table()` output directly, whose
# columns carry no side and so name it bare `pooled_share`. A stored
# earlier-shape dataset holds the share under none of these names, so the shape
# is detected by the presence of any of them, the suffix marking which report
# built the table rather than whether the share exists.
antibiotic_share_own_column <- "pooled_share_own"
antibiotic_share_ref_column <- "pooled_share_ref"
antibiotic_share_bare_column <- "pooled_share"

# True where `table_data` is a days-of-therapy-shape antibiotic table rather than a
# stored earlier one, by the presence of a share column the newer shape adds:
# the suffixed own or ref name from a benchmark table, or the bare name the
# Reference Report's reference-only getter output carries.
abx_new_shape <- function(table_data) {
  !is.null(table_data) &&
    (antibiotic_share_own_column %in% names(table_data) ||
       antibiotic_share_ref_column %in% names(table_data) ||
       antibiotic_share_bare_column %in% names(table_data))
}

# The names classify_metrics() reads, so that the share — a second metric in
# the same benchmark table, carried under its own `_share` column names — can
# be classified by the same classifier the rate uses. A projection of the
# table over these renamed columns classifies the share exactly as the rate:
# quartile bands by the point estimate, and, where the reference's quartiles
# are withheld, the gate on the intervals and on the engine's flags beside
# the reference's pooled share, without which the classifier would fall back
# to the interval-width gate of the shape stored before those flags. No
# column of the rate stays in the projection, so the classifier meets one
# own-side column and reads the share alone. NEOIPC-PERMANENT(dataset-format):
# the share exists in no earlier-shape dataset; reading it is gated on its
# columns, never on a version.
# The rename a projection of the table feeds `rename()`: names are the new
# (classifier) names, values the benchmark's share columns they come from, the
# form `rename()`'s character vector takes.
share_classify_rename <- c(
  pooled_own = "pooled_share_own",
  ci_lower_own = "ci_lower_share_own",
  ci_upper_own = "ci_upper_share_own",
  pooled_ref = "pooled_share_ref",
  ci_lower_ref = "ci_lower_share_ref",
  ci_upper_ref = "ci_upper_share_ref",
  no_interval_ref = "no_interval_share_ref",
  df_low_ref = "df_low_share_ref",
  sparse_data_ref = "sparse_data_share_ref",
  q1_ref = "q1_share_ref",
  q2_ref = "q2_share_ref",
  q3_ref = "q3_share_ref")

# Classify the antibiotic table's share metric — the share of the patients
# given any antibiotic who received each substance or group — into the same
# states as the rate. Returns a named ordered factor keyed by row identity, or
# an empty one when the table holds no share (an earlier-shape dataset), so the
# caller adds no entry to the registry.
classify_antibiotic_share <- function(table_data) {
  if (!abx_new_shape(table_data) ||
      !all(c("pooled_share_own", "q1_share_ref", "q3_share_ref") %in%
             names(table_data))) {
    return(factor(character(0), levels = metric_state_levels, ordered = TRUE))
  }
  sources <- intersect(share_classify_rename, names(table_data))
  projection <- table_data |>
    dplyr::select("row_id", tidyselect::all_of(sources)) |>
    dplyr::rename(!!share_classify_rename[share_classify_rename %in% names(table_data)])
  classify_metrics(projection, identifier_col = "row_id")
}

# The one source of the antibiotic rate's scale: 1000 for the days-of-therapy table,
# whose `pooled` the getter already bakes per 1000 patient-days, and 100 for the
# stored earlier one. The number the table prints is the getter's; this names
# the scale everywhere the reports state it — the {scale} placeholder of the
# days-of-therapy translation strings and the substance-days shape's footnote
# formula alike.
# The risk-density table's per-100 Exposure Density Rate is a different measure
# and does not use this.
abx_rate_scale <- function(table_data) {
  if (abx_new_shape(table_data)) 1000L else 100L
}

# The columns of the days-of-therapy table in the PDF, where its two sets, the
# days of therapy and the share of patients, stand side by side: their widths,
# the type, and whether the table needs a landscape page. NULL leaves the table
# to the report's usual widths: in HTML, where the browser sizes the columns by
# what they hold, for the earlier shape with its single set, and where `prints`
# is FALSE because a sentence takes the table's place.
#
# `own` and `reference` say whose columns the table prints, `intervals` which of
# its figures (`own`, `pooled`, `quartile`) print a confidence interval. In
# per cent of a portrait page's text, a column holds its head with a mark, or
# its interval on a line of its own, with days of therapy below 1,000 and the
# marks that can stand behind it: two behind a pooled figure's, one behind the
# others. The names of the substances take the rest up to 26. Where fewer than
# 18 are left for them, the table takes a landscape page, whose text is half as
# wide again; the report files read this list's `landscape` in the guarded
# chunks that `cat()` the fences of `ia_landscape_open()` and
# `ia_landscape_close()` in infectious-agent-rows.R.
#
# `quartiles` says which of the two sets shows quartiles. The columns of one that
# shows none leave the table (`leave_out_empty_quartiles()`) and take no room.
abx_pdf_layout <- function(table_data, prints, own, reference, intervals,
                           quartiles = c(rate = TRUE, share = TRUE)) {
  if (!knitr::is_latex_output() || !prints || !abx_new_shape(table_data)) {
    return(NULL)
  }
  figures <- c("own", "pooled", "quartile")
  set <- function(count, bare, with_interval) {
    c(count = count, ifelse(intervals[figures], with_interval, bare))
  }
  aware <- 7
  rate <- set(5, c(6.3, 7.2, 4.7), c(12.4, 13.6, 11.6))
  share <- set(4.5, c(6, 6.6, 4.5), c(11.5, 11.5, 10.4))
  rate[["quartile"]] <- rate[["quartile"]] * quartiles[["rate"]]
  share[["quartile"]] <- share[["quartile"]] * quartiles[["share"]]
  columns <- aware + sum((rate + share) * c(1, own, reference, 3 * reference))
  landscape <- 100 - columns < 18
  page <- if (landscape) 150 else 100
  stub <- min(page - columns, 26)
  scale <- ia_landscape_scale(page)
  column_scale <- scale * (page - stub) / columns
  list(landscape = landscape, font_size = 10L, stub = stub * scale,
       aware = aware * column_scale, rate = as.list(rate * column_scale),
       share = as.list(share * column_scale))
}

# The antibiotic table with names that break behind a slash in the PDF. LaTeX
# breaks a combination such as "Piperacillin/Tazobactam" there no more than it
# hyphenates its first part, and a narrow column then lets it run over the next
# one. A browser breaks it by itself.
abx_break_names <- function(gt_tbl) {
  if (!knitr::is_latex_output()) {
    return(gt_tbl)
  }
  gt::text_transform(
    gt_tbl, locations = gt::cells_stub(),
    fn = function(name) gsub("/", "/\\hspace{0pt}", name, fixed = TRUE))
}

# Whether any row of the table carries the interval whose lower limit stands in
# `column`.
abx_has_interval <- function(table_data, column) {
  any(!is.na(table_data[[column]]))
}

# The AWaRe badge letters, in column order, with their codes as names.
abx_aware_badges <- c(
  WHO_AWARE_ACCESS = "A",
  WHO_AWARE_WATCH = "W",
  WHO_AWARE_RESERVE = "R")

# The badge circle's fill and the letter's colour, keyed by the badge letter.
abx_aware_badge_colors <- c(A = "#6eb43d", W = "#fddf01", R = "#ee2d24")
abx_aware_badge_text_colors <- c(A = "white", W = "black", R = "white")

# The days-of-therapy table's literal for a substance its AWaRe metadata gives no
# category; the earlier table's factor has no such level.
abx_aware_not_classified <- "nc"

# The AWaRe display value for each value of the utilization table's `aware`
# column. `html` is whether the report is rendering HTML or PDF (the tables pass
# `knitr::is_html_output()`). A WHO option code shows its badge letter — in HTML
# wrapped in the coloured circle, in PDF as the bare letter; the days-of-therapy
# "nc"
# shows `not_classified`, the translated label, in both, never a circle; `NA`
# (the earlier table's unset factor level) and an unmapped code show "". Built as
# a vectorized match, not a per-row `[[` lookup, which throws out of bounds on an
# absent name.
abx_aware_badge <- function(aware, html, not_classified) {
  code <- as.character(aware)
  letter <- unname(abx_aware_badges[code])
  out <- ifelse(is.na(letter), "", letter)
  out[code == abx_aware_not_classified] <- not_classified
  shown <- !is.na(letter)
  if (html) {
    out[shown] <- paste0(
      '<span style="display:inline-block;width:18px;height:18px;',
      'border-radius:50%;background:',
      unname(abx_aware_badge_colors[letter[shown]]),
      ';color:', unname(abx_aware_badge_text_colors[letter[shown]]),
      ';text-align:center;line-height:18px;font-weight:bold;',
      'font-size:11px">', letter[shown], '</span>')
  }
  out
}

# The risk-density factor keys, as the getter's row names read. The
# days-of-therapy table appends the shares of Access, Watch, and Reserve in all
# days of therapy and the Not-classified days of therapy; the substance-days
# table holds the AWaRe rows alone.
risk_density_access_share <- "access_share"
risk_density_shares <- c(risk_density_access_share, "watch_share",
                         "reserve_share")
risk_density_not_classified <- "nc"
risk_density_categories <- c("a", "w", "r", risk_density_not_classified)

# The risk-density table `table` with the count that a report prints for the
# shares, in the column `count`. The dataset stores a share's numerator there,
# the days of therapy of its category, which the category's row prints already;
# the reports give what the share is taken of, all days of therapy, as the sum of
# the categories' rows. The sum is missing where a category has no row or no
# count, as where the dataset withholds it, and so is that of a share without a
# count of its own. A table of the earlier shape has no share and stays as it is.
count_share_by_total <- function(table, count) {
  factors <- as.character(table$factor)
  share <- factors %in% risk_density_shares & !is.na(table[[count]])
  table[[count]][share] <-
    sum(table[[count]][match(risk_density_categories, factors)])
  table
}

# The outlier callout text for one antibiotic metric. `states` is the metric's
# state map from `classify_metrics()`, keyed by the folded row identity;
# `group_rows` are the ATC5-group rows of the same table. `framings` holds the
# text above the list of each of `outlier_directions`, by the direction's name.
# `entries` words the entries of a list, as the Partner Report's list_entries()
# does, from the groups' names, their keys, the direction, and the state map.
# Returns one framing + bullets string per direction the groups fall outside the
# reference, or `character(0)` when no group is an outlier.
antibiotic_outlier_sections <- function(
    states, group_rows, framings,
    entries = function(labels, metrics, direction, state_map) labels) {
  if (is.null(states) || !has_outliers(states)) return(character(0))
  # `classify_metrics()` keys its state map by `ia_fold_identifier(row_id)`,
  # which folds to lower case; match the group rows on the same fold. The group
  # of no ATC5 code carries an `NA` row_id, and indexing a named vector by an
  # `NA` name yields `NA` rather than the element named `NA`, so the no-code
  # group stands under one stable key on the state map and the display-name
  # lookup alike. NEOIPC-PERMANENT(dataset-format): the `NA` row_id is a value
  # neoipcr's antibiotic table carries; reading it is owed to the stored dataset
  # and never removed.
  fold_id <- function(id) {
    f <- ia_fold_identifier(as.character(id))
    f[is.na(f)] <- ".no-atc5-group"
    f
  }
  group_id <- fold_id(group_rows$row_id)
  name_lookup <- stats::setNames(as.character(group_rows$display_name), group_id)
  state_id <- fold_id(names(states))
  keep <- state_id %in% group_id
  sub_states <- states[keep]
  names(sub_states) <- state_id[keep]
  # Taking a part of a factor drops the figures that stand beside it.
  if (!is.null(attr(states, "figures")))
    attr(sub_states, "figures") <- lapply(attr(states, "figures"), `[`, keep)
  listed <- get_outliers(sub_states)
  listed <- listed[lengths(listed) > 0L]
  unlist(lapply(names(listed), function(direction) {
    groups <- listed[[direction]]
    paste(framings[[direction]],
          paste("-", entries(unname(name_lookup[groups]), groups, direction,
                             sub_states), collapse = "\n"),
          sep = "\n\n")
  })) %||% character(0)
}
