# The withheld-coordinate reader both reports share. A dataset names each cell
# it withholds by its coordinate — slot, part, and row keys — in the index the
# engine records as the dataset's `withheld` slot; a cell the dataset withholds
# and a cell it lacks are told apart only by whether the index holds the
# coordinate (the comment above `withheld_index()` and the matcher
# `withheld_is_withheld()`, both in neoipcr's R/calc-api.R). They hold
# the rule this file applies, restated for the two reports alone because
# neoipcr does not export the matcher, only the data it reads.

# The signature of a cell's key pairs, as the engine computes it
# (`.withheld_signature()` in neoipcr's R/calc-api.R): every
# pair is self-delimiting and an NA value is named apart from an empty one, so
# the pair "inf=NA" — an unrecorded category, a real coordinate
# (`.withheld_keys()` in the same file) — never matches a pair whose
# value is the string "NA", nor either a keyless coordinate.
withheld_key_signature <- function(key_column, key_value) {
  keep <- !is.na(key_column)
  kc <- key_column[keep]
  if (length(kc) == 0L) return(character())
  kv <- key_value[keep]
  n <- ifelse(is.na(kv), -1L, nchar(kv))
  sort(sprintf("%d:%d:%s:%s", nchar(kc), n, kc, ifelse(is.na(kv), "", kv)))
}

# The withheld index of one render's worth of datasets: a dataset's own slot
# `withheld`, as `calculate_reference_data()` and
# `calculate_department_data()` start it; or, for the Partner Report, the entry
# of the named list
# `benchmark_data$withheld`, which `get_benchmark_data()` records per dataset
# under the dataset's name (all three in neoipcr's R/calc-api.R) — pass
# that name as `dataset_name` to read one dataset's index out of the list. A
# slot or an entry that is absent withholds nothing.
withheld_dataset_index <- function(dataset, dataset_name = NULL) {
  if (!is.null(dataset_name)) return(dataset[[dataset_name]])
  dataset[["withheld"]]
}

# The part a mark names where the engine took rows out of a table rather than
# blanking them, since a row that stands blanked still says that something was
# counted on it (`.withheld_removed_row_part` in neoipcr's R/calc-api.R at the
# pinned commit; API-DESIGN.md §13.10.4). It is no column of any table. A
# removal is recorded without a key, or under the keys of the one row that
# left, and the reports read both alike:
#   1. Of a table that keeps rows, they say nothing of it. A note on the row of
#      a department whose counterpart the reference took out would tell the very
#      thing the removal hides: that the infections whose figures are withheld
#      grew this infectious agent, and no other infection did.
#   2. Of a table that no row is left of, they say that it is withheld.
# NEOIPC-PERMANENT(dataset-format): never drop reading 2, since a stored
# dataset outlives every release: without it, a table taken out whole reads as
# if nothing had been recorded.
withheld_removed_row_part <- "row_removed"

# Whether the index of `dataset` (resolved as in `withheld_dataset_index()`, or
# the index tibble itself) holds a withheld coordinate covering `table`, `part`,
# and the named character `keys`. A mark answers the query when it names no
# part the query does not — an empty part answers every part of its row, and so
# does a removed row, whose figures are gone with it — and
# constrains no key the query leaves open: its key pairs are a subset of the
# query's key pairs, in any order (the coverage rule, `withheld_is_withheld()`
# in neoipcr's R/calc-api.R at the pinned commit). A FALSE answers "not
# withheld", never "the dataset has the figure": a caller distinguishes
# withheld from lacking by the coordinate's standing here against the figures'
# own presence. `ignore_removals` leaves out the removals, for a query on a
# row that a report prints (`withheld_removed_row_part`).
withheld_is_withheld <- function(dataset, table, part = "",
                                 keys = character(),
                                 dataset_name = NULL,
                                 ignore_removals = FALSE) {
  index <- if (is.data.frame(dataset)) dataset else
    withheld_dataset_index(dataset, dataset_name)
  if (is.null(index) || !is.data.frame(index) || nrow(index) == 0L) {
    return(FALSE)
  }
  if (length(table) != 1L || length(part) != 1L ||
      is.na(table) || is.na(part)) {
    return(FALSE)
  }
  # The engine refuses a malformed query key before signing it
  # (`.withheld_keys()` in neoipcr's R/calc-api.R); an unnamed or repeated one
  # is a caller bug, and answering it would read a whole-table mark as the row.
  if (length(keys) > 0L &&
      (is.null(names(keys)) || anyNA(names(keys)) ||
       any(names(keys) == "") || anyDuplicated(names(keys)) > 0L)) {
    rlang::abort(
      "withheld_is_withheld() needs every query key named with its column",
      class = "neoipc_withheld_unnamed_keys")
  }
  wanted <- withheld_key_signature(names(keys), unname(keys))
  rows <- !is.na(index$table) & index$table == table
  for (cell in unique(index$cell[rows])) {
    held <- index$cell == cell
    mark_part <- index$part[held][1]
    # A restored index row with a missing part or table names no coordinate
    # and answers no query (`withheld_is_withheld()` in neoipcr's
    # R/calc-api.R).
    if (is.na(mark_part)) next
    mark_keys <- withheld_key_signature(index$key_column[held],
                                        index$key_value[held])
    removal <- identical(mark_part, withheld_removed_row_part)
    if (removal && ignore_removals) next
    if ((identical(mark_part, "") || removal || mark_part == part) &&
        all(mark_keys %in% wanted)) {
      return(TRUE)
    }
  }
  FALSE
}

# Whether the dataset took a joined table out of its own as a whole: the index
# holds a removal of it without a key, and no joined row has a figure of the
# dataset, since the join leaves every column of the dataset missing where its
# table has no row. A removal under the keys of a row takes no table. `joined`
# is the joined table as the benchmark holds it, before a chunk drops or
# renames a column, and `suffix` the one the join gave the dataset's columns.
withheld_joined_table_removed <- function(dataset, table, joined,
                                          dataset_name = NULL,
                                          suffix = "_ref") {
  index <- if (is.data.frame(dataset)) dataset else
    withheld_dataset_index(dataset, dataset_name)
  figures <- endsWith(names(joined), suffix)
  is.data.frame(index) && any(figures) &&
    any(index$table %in% table & is.na(index$key_column) &
          index$part %in% withheld_removed_row_part) &&
    all(is.na(joined[figures]))
}

# Which printed rows of one table the dataset withholds as whole rows.
# `key_values` is a list with one vector per key column of the table, each
# vector holding that key's value of one printed row in table order; the
# answer is TRUE for a row whose keys the index holds a mark over: the
# whole-table mark, or a mark whose keys each name a key column of the row
# with the row's value — the engine's coverage rule is that subset test, so
# a mark keyed by a subset of the table's key columns answers every row that
# carries its values (`withheld_is_withheld()` and `.withheld_signature()` in
# neoipcr's R/calc-api.R, at the pinned
# commit). A mark of a part withholds no row: the table prints that row,
# only without the one figure. The row note therefore stands apart from a
# blanked cell the dataset never had. The engine names each slot's key
# columns in
# `.withheld_key_columns` and blanks every non-key column of a whole-row
# mark's row (`.withheld_blank_cell()`, at the pinned commit).
# `joined` is the joined table whose rows `key_values` describes, for a table
# the engine takes rows out of: every row of it is withheld where the engine
# took it whole, and none for a removal otherwise
# (`withheld_joined_table_removed()`). Without it, a removal covers the rows
# that the engine's own reading has it cover.
withheld_reference_rows <- function(dataset, table, key_values,
                                    dataset_name = NULL, joined = NULL) {
  if (length(key_values) == 0L) {
    return(logical())
  }
  # A key column of a different length means the caller's table is not what
  # its own answer is about; answering from the first column alone would
  # leave later key columns unread.
  column_lengths <- vapply(key_values, length, integer(1))
  if (any(column_lengths != column_lengths[[1]])) {
    rlang::abort(
      "withheld_reference_rows() needs every key column as long as the others",
      class = "neoipc_withheld_ragged_keys")
  }
  if (column_lengths[[1]] == 0L) {
    return(logical())
  }
  n <- column_lengths[[1]]
  if (!is.null(joined) && nrow(joined) != n) {
    rlang::abort(
      "withheld_reference_rows() needs the joined table its keys were read from",
      class = "neoipc_withheld_ragged_keys")
  }
  covered <- vapply(seq_len(n), function(i) {
    keys <- vapply(key_values, function(column) as.character(column[[i]]),
                   character(1))
    withheld_is_withheld(dataset, table, dataset_name = dataset_name,
                         keys = keys,
                         ignore_removals = !is.null(joined))
  }, logical(1))
  if (is.null(joined)) {
    return(covered)
  }
  covered | withheld_joined_table_removed(dataset, table, joined, dataset_name)
}

# Which printed rows of one table the dataset withholds one printed measure
# of: `part` names that measure by the column of the dataset's own slot
# table, and `key_values` is as in `withheld_reference_rows()`. The answer
# is TRUE for a row whose coordinate the index holds, each row read by ONE
# query to `withheld_is_withheld()` at `part` and the row's keys, never by
# another reading: a mark of `part` answers only its own part, an
# empty-part mark answers every part of its coordinate, and a mark reaches
# the row whose keys carry its own, so a keyed part mark, a whole-row
# mark, a keyless part mark over every row, and a whole-table mark all
# answer their part here (the coverage rule of `withheld_is_withheld()` and
# the slot key columns of `.withheld_key_columns`, in neoipcr's R/calc-api.R
# at the pinned commit). A removal answers no part, whatever row it names
# (`withheld_removed_row_part`). The chunks note a cell by
# this reading only where the standing row or column note does not already
# cover it.
withheld_reference_measure <- function(dataset, table, part, key_values,
                                       dataset_name = NULL) {
  if (length(key_values) == 0L) {
    return(logical())
  }
  # A key column of a different length is the caller's bug, as in
  # `withheld_reference_rows()`.
  column_lengths <- vapply(key_values, length, integer(1))
  if (any(column_lengths != column_lengths[[1]])) {
    rlang::abort(
      paste0("withheld_reference_measure() needs every key column as long ",
             "as the others"),
      class = "neoipc_withheld_ragged_keys")
  }
  if (column_lengths[[1]] == 0L) {
    return(logical())
  }
  n <- column_lengths[[1]]
  vapply(seq_len(n), function(i) {
    keys <- vapply(key_values, function(column) as.character(column[[i]]),
                   character(1))
    withheld_is_withheld(dataset, table, part = part, keys = keys,
                         dataset_name = dataset_name, ignore_removals = TRUE)
  }, logical(1))
}

# The engine's key columns of each table slot, named for the slot at
# `.withheld_key_columns` (in neoipcr's R/calc-api.R, at the pinned commit):
# the columns whose values locate a mark's rows. A slot absent here has no
# row key, and only marks over no row can cover its figures.
withheld_slot_key_columns <- list(
  n_infections = "inf_type",
  usage_density_rate_table = "factor",
  surgery_rate_table = "pro_cat",
  ssi_rate_table = c("row_kind", "level", "parent_group"),
  incidence_density_rate_table = "inf",
  infectious_agent_detection_rate_per_inf_type_table = "inf",
  dev_ass_incidence_density_rate_table = "dev",
  secondary_bsi_rate_table = "event_type_key",
  antibiotic_utilization_table = c("row_id", "atc5_group"),
  infectious_agent_detection_rate_per_agent_table = c("node_id", "group"),
  infectious_agent_detection_rate_per_agent_ontology_table =
    c("node_id", "group"),
  abr_infection_rate_table = c("abr", "node_id", "group"),
  abr_infection_rate_ontology_table = c("abr", "node_id", "group"),
  infectious_agent_resistance_rate_table = c("abr", "node_id", "group"),
  infectious_agent_resistance_rate_ontology_table = c("abr", "node_id", "group"),
  patients_exposed_table = c("factor", "measure"),
  resistance_test_rate_table = c("cond", "abr"),
  table_contributors = c("table", "abr", "row")
)

# The values that name the rows of a dataset's table to the readings below, by
# the engine's key columns, as far as the table carries them: a table from
# before the classification engine has no node id, and no mark either.
withheld_key_values <- function(table_data, table) {
  lapply(
    table_data[intersect(withheld_slot_key_columns[[table]],
                         names(table_data))],
    as.character)
}

# Which printed rows of one table the index withholds the reference quartiles
# of: the answer is TRUE where it covers the row's `q1` or its `q3` — either
# one blanked leaves no interquartile range for a figure to stand in, though
# the other still tells what lies outside it — read through
# `withheld_reference_measure()` at exactly those parts, so a keyed part mark,
# a whole-row mark, a keyless part mark, and a whole-table mark each answer
# the rows they cover, and so does the removal of the whole table every row.
# `table_data` is the joined slot table; the query names
# the engine's key columns for the slot as far as the printed table carries
# them, because a mark naming a column the table lacks cannot single out a
# printed row, and a slot the engine keys by none answers by its keyless
# marks alone, the same reading the printed rows of such a table take.
withheld_reference_quartile_rows <- function(dataset, table, table_data,
                                             dataset_name = NULL) {
  n <- nrow(table_data)
  if (is.null(n) || n == 0L) {
    return(logical())
  }
  key_cols <- intersect(withheld_slot_key_columns[[table]] %||% character(),
                        names(table_data))
  if (length(key_cols) == 0L) {
    covered <- withheld_is_withheld(dataset, table, part = "q1",
                                    dataset_name = dataset_name) ||
      withheld_is_withheld(dataset, table, part = "q3",
                           dataset_name = dataset_name)
    return(rep(covered, n))
  }
  key_values <- stats::setNames(
    lapply(key_cols, function(col) as.character(table_data[[col]])),
    key_cols)
  withheld_reference_measure(dataset, table, "q1", key_values,
                             dataset_name = dataset_name) |
    withheld_reference_measure(dataset, table, "q3", key_values,
                               dataset_name = dataset_name) |
    withheld_joined_table_removed(dataset, table, table_data, dataset_name)
}

# Which printed reference measures a dataset withholds in whole columns.
# `parts` names the measures, by the column names of the dataset's own slot
# table; the answer is a named logical over them, TRUE where the index holds
# a mark of that part with no row keys — the mark that blanks the measure of
# every row at once (`.withheld_blank_cell()` in neoipcr's R/calc-api.R, at
# the pinned commit). A whole-table mark, which names no part and no row,
# answers every part; a mark with row keys withholds single rows and no
# whole column, and a whole-row mark — no part, but row keys — likewise, as
# does a removal, whose rows `withheld_reference_rows()` tells. The
# readings stand apart from `withheld_reference_rows()`: a keyless part mark
# answers only this function and a whole-row mark only that one, so a blank
# figure carries one note; a whole-table mark answers both and reads as every
# cell withheld. A whole-table mark names no part, so unlike a part mark it
# is not confined to columns of the reading's own dataset; the chunks
# therefore filter the labels the answer yields against the built table
# before placing their notes, and a withheld measure a table does not print
# stands unnoted rather than aborting the build.
withheld_reference_columns <- function(dataset, table, parts,
                                       dataset_name = NULL) {
  hit <- stats::setNames(rep(FALSE, length(parts)), parts)
  index <- if (is.data.frame(dataset)) dataset else
    withheld_dataset_index(dataset, dataset_name)
  if (is.null(index) || !is.data.frame(index) || nrow(index) == 0L) {
    return(hit)
  }
  if (length(table) != 1L || is.na(table)) {
    return(hit)
  }
  rows <- !is.na(index$table) & index$table == table
  for (cell in unique(index$cell[rows])) {
    held <- index$cell == cell
    mark_part <- index$part[held][1]
    # A restored index row with a missing part names no coordinate (as in
    # `withheld_is_withheld()`); keys name the mark's rows, and their absence
    # is what spreads the mark over every row of the measure.
    if (is.na(mark_part) || any(!is.na(index$key_column[held]))) next
    if (identical(mark_part, "")) {
      hit[] <- TRUE
      break
    }
    hit[parts == mark_part] <- TRUE
  }
  hit
}

# Which parts of a group the CURRENT table prints: a mark of a part the
# report does not print withholds a figure no cell shows, so it stands
# unnoted — the coordinate the readings must not answer. An interval part (a
# name carrying `ci_lower` or `ci_upper` as a token: `ci_lower`,
# `q1_ci_lower_share`) prints only where its bounds print: under a display
# that keeps the interval of the figure it belongs to, and where the joined
# table carries the column the reading would name. The display flags are the
# Partner Report's own (`include_pooled_ci`, `include_quartile_ci`, from
# `params$includeConfidenceIntervals`); the chunk names the joined table by
# `suffix`, or builds each part's joined name through `column_name` when the
# table's pivot names it beyond the suffix (the patients-exposed chunk).
# Bounds the table never carries in any configuration pass no display flag:
# the Tested share's interval, which the detection table drops under every
# setting, names no column and answers no query. A non-interval part prints
# wherever the table carries it.
withheld_printed_parts <- function(parts, joined, suffix = "_ref",
                                    column_name = NULL,
                                    pooled_ci = TRUE, quartile_ci = TRUE) {
  stats::setNames(vapply(parts, function(part) {
    column <- if (is.null(column_name)) paste0(part, suffix) else
      column_name(part)
    if (!(column %in% names(joined))) return(FALSE)
    interval <- grepl("(^|_)ci_(lower|upper)(_|$)", part)
    if (!interval) return(TRUE)
    if (grepl("^q[123]_", part)) quartile_ci else pooled_ci
  }, logical(1)), parts)
}

# Whether the dataset withholds a piece of a case-mix figure that the report
# draws, the whole figure among them, whose mark names no piece. The bars, the
# curve, and the marks stand on one axis and show one distribution, so without
# one of them no figure is drawn.
withheld_figure <- function(dataset, figure) {
  any(vapply(c("density", "frequency", "location_parameters", "scale"), function(piece) {
    withheld_is_withheld(dataset, figure, part = piece)
  }, logical(1)))
}

# Whether the dataset withholds a table as a whole, which it does in two ways:
#   1. It took every row out: a table without rows that the index names at all
#      had figures to withhold, while one that it does not name had no rows.
#      Of a table whose columns are withheld, a mark or removal alike answers,
#      so that the sentence does not tell whether a row had stood there.
#   2. It left the rows standing blanked, which the marks over them say.
#      `key_values` names the rows that the report prints of the table, as in
#      `withheld_reference_measure()`; without it, every row is asked about.
withheld_table_whole <- function(
    dataset, table, key_values = withheld_key_values(dataset[[table]], table)) {
  held <- dataset[[table]]
  if (!is.data.frame(held)) {
    return(FALSE)
  }
  if (nrow(held) == 0L) {
    index <- withheld_dataset_index(dataset)
    return(is.data.frame(index) && any(index$table %in% table))
  }
  rows <- withheld_reference_measure(dataset, table, "", key_values)
  length(rows) > 0L && all(rows)
}

# Whether a report prints figures in a table, which a text that speaks of the
# table asks first: the report shows the table, and the dataset has rows for it
# and does not withhold all of them.
table_prints_figures <- function(shown, dataset, table) {
  isTRUE(shown) && NROW(dataset[[table]]) > 0L &&
    !withheld_table_whole(dataset, table)
}

# The notes of a table of the Reference Report on what its dataset withholds,
# each figure under one of them alone: a row noted on every figure it prints,
# a column at its label, and a single figure at its cell. `key_values` names
# the printed rows, in their order, by the key columns of the dataset's table
# (`withheld_slot_key_columns`). `columns` gives each printed column, by its
# name in the built table, the parts of the dataset's table that it prints: a
# figure and the bounds of its interval, which print in one cell. The display
# flags say which bounds print at all. A removal is none of these: the rows it
# took stand in no table.
withheld_notes <- function(gt_tbl, dataset, table, key_values, columns, sR,
                           pooled_ci = TRUE, quartile_ci = TRUE) {
  note <- function(gt_tbl, text, location) {
    gt::tab_footnote(gt_tbl, footnote = text, locations = location,
                     placement = "right")
  }
  cells <- function(columns, rows) {
    gt::cells_body(columns = tidyselect::all_of(columns), rows = rows)
  }
  columns <- columns[names(columns) %in% names(gt_tbl$`_data`)]
  rows <- withheld_reference_measure(dataset, table, "", key_values)
  if (any(rows)) {
    gt_tbl <- note(gt_tbl, sR$withheld_row_note, cells(names(columns), rows))
  }
  if (all(rows)) {
    return(gt_tbl)
  }
  for (column in names(columns)) {
    parts <- columns[[column]]
    parts <- parts[withheld_printed_parts(
      parts, dataset[[table]], suffix = "",
      pooled_ci = pooled_ci, quartile_ci = quartile_ci)]
    whole <- withheld_reference_columns(dataset, table, parts)
    if (any(whole)) {
      gt_tbl <- note(
        gt_tbl, sR$withheld_column_note,
        gt::cells_column_labels(columns = tidyselect::all_of(column)))
    }
    single <- Reduce(`|`, lapply(parts[!whole], function(part) {
      withheld_reference_measure(dataset, table, part, key_values)
    }), init = rep(FALSE, length(rows))) & !rows
    if (any(single)) {
      gt_tbl <- note(gt_tbl, sR$withheld_cell_note, cells(column, single))
    }
  }
  gt_tbl
}

# The columns of `withheld_notes()` for a table of rates or shares: the count,
# the pooled figure with its interval, and the quartiles with theirs, each
# under its header. A table of two measures has them once for each: `count`
# names the measure's count and `suffix` ends its other parts, and `columns`
# gives the five columns of the built table.
withheld_rate_columns <- function(
    sR, count = "n", suffix = "",
    columns = unlist(sR$table_headers[c("count", "pooled", "q1", "q2",
                                        "q3")])) {
  with_bounds <- function(figure, prefix = paste0(figure, "_")) {
    paste0(c(figure, paste0(prefix, c("ci_lower", "ci_upper"))), suffix)
  }
  stats::setNames(
    list(count, with_bounds("pooled", ""), with_bounds("q1"),
         with_bounds("q2"), with_bounds("q3")),
    columns)
}

# What a chunk of the Reference Report prints for a table: the built table, or
# in its place the sentence that the report withholds it, since dashes alone,
# or no rows at all, read as if nothing had been recorded. The caption stays,
# so that a text may refer to the table all the same.
table_unless_withheld <- function(
    gt_tbl, dataset, table, sR,
    key_values = withheld_key_values(dataset[[table]], table)) {
  if (!withheld_table_whole(dataset, table, key_values)) {
    return(gt_tbl)
  }
  no_data_table(sR$withheld_table_note)
  invisible(NULL)
}

# The overview counts of a calculated dataset and the part each is printed
# from: in the reference dataset the patients, admissions, and patient-days
# are one-row tables whose overview figure is the `total` column (the same
# slots are lists with a `total` element in a department dataset, and the
# query reads `total` in either shape), and the departments count is a
# single count. The coordinate table is the slot itself, whatever shape it
# has (`withhold_cells()` takes all three shapes); a single count's mark
# stands at part `""` or at `n`, and the query at `n` answers both, since a
# mark naming no part answers every part of its coordinate.
withheld_overview_slots <- list(
  n_patients = "total",
  n_enrollments = "total",
  n_patient_days = "total",
  n_departments = "n")

# The names of the overview slots `dataset` withholds, in the order of
# `withheld_overview_slots`: a slot is withheld when the index holds the
# mark of its printed part — which the whole-slot mark answers as well,
# since a mark naming no part covers every part of the coordinate, and
# each slot is thus read by ONE query at the part the list prints.
withheld_overview_counts <- function(dataset, dataset_name = NULL) {
  hit <- vapply(names(withheld_overview_slots), function(slot) {
    withheld_is_withheld(dataset, slot,
                         part = withheld_overview_slots[[slot]],
                         dataset_name = dataset_name)
  }, logical(1))
  names(hit)[hit]
}

# Whether a dataset in a joined benchmark records a birth-weight or
# gestational-age range of its own: the class or range edition's import stores
# its range bounds in `metadata$dataset_options` (the options
# `calculate_reference_data()` serializes), which `get_benchmark_data()` copies
# under the dataset's name (both in neoipcr's
# R/calc-api.R). A whole-range import leaves the bounds empty and a
# dataset stored without metadata or dataset options carries none at all; both
# record no range. Any of the four bounds, set to a value that is neither
# missing nor empty, is a recorded range. The Partner Report's table chunks
# give a reference that records one the lacking table the edition's reason and
# name the absence alone otherwise. Without a name, `dataset` is the reference
# dataset itself, whose options stand in its metadata directly.
reference_records_range_bound <- function(dataset, dataset_name = NULL) {
  metadata <- dataset$metadata
  if (!is.null(dataset_name)) metadata <- metadata[[dataset_name]]
  options <- metadata$dataset_options
  if (is.null(options)) return(FALSE)
  bounds <- c("birth_weight_from", "birth_weight_to",
              "gestational_age_from", "gestational_age_to")
  any(vapply(bounds, function(bound) {
    value <- options[[bound]]
    !is.null(value) && !is.na(value) && length(value) > 0L
  }, logical(1)))
}

# Stops the Reference Report at a table that its parameters show and its
# dataset does not hold, naming the table and why the dataset lacks it. The
# condition class is the one with which neoipcr refuses such a table.
abort_table_not_stored <- function(dataset, table) {
  rlang::abort(
    c(gettextf("The reference dataset has no table %s.",
               paste0("`", table, "`")),
      "i" = if (reference_records_range_bound(dataset))
        gettext("The dataset of a birth-weight class or a gestational-age range holds only the tables that its report prints. The preset \"class-range-edition\" shows no other.") else
        gettext("It was calculated by a version of neoipcr that did not compute this table; calculate it again from its raw dataset.")),
    class = "neoipcr_table_not_in_dataset")
}
