# The withheld-recovery audit of a rehearsal's calculated datasets.
#
# The principal investigator runs `scripts/Audit-WithheldRecoveries.R` over
# the rehearsal's datasets, a pair per edition: the published serialized
# dataset the render read — whose `withheld` index and blanked cells are the
# record of what the edition withheld — beside the unwithheld twin of the same
# calculation, where the audit reads what each withheld cell held. A stored
# withheld coordinate carries no value by neoipcr's own invariant, so the twin
# is the only place a true value can be read from. The audit first checks that
# each twin really belongs to its published dataset: a twin from another
# calculation would hand the audit another calculation's figures as true
# values, silently, so a mismatch aborts the edition, naming it.
#
# The twin gives what an edition of a birth-weight class or a
# gestational-age range withholds (API-DESIGN.md §13.11.2). It withholds as
# well what the calculation itself does, whatever the edition. For these
# figures the audit has no true value to compare with. It reports each as
# `not-checked`, never as one that the printed figures do not give back, and
# names the declared arithmetic that yields a value for it. A figure that the
# engine leaves out without withholding it has no mark, and neither dataset
# holds it, so no finding names it.
#
# The engine's index does not name every figure an edition withholds: beside
# a withheld row, it blanks the row's numbers of departments and patients in
# `table_contributors` and marks the row alone. The audit therefore takes in
# every figure of a table that the published dataset leaves blank while the
# twin holds it, and every such number that the twin leaves blank as well,
# under the cell identifier 0 where no mark names it.
#
# A published dataset that still holds a figure its own index withholds is
# refused.
#
# The audit checks the arithmetic it is given and proves nothing beyond it. A
# figure that no identity stands for has the status `no-identity`, and the
# entry script's output gives the number of these.
#
# The arithmetic is declared, never guessed: each identity names a total, the
# component coordinates that must stand printed, and the single target figure.
# A component no edition prints leaves the identity inert for that check.
# Values are compared with `==` as the datasets hold them; a logical measure
# reads as 1 and 0; and an identity whose target holds a non-integer, names no
# figure, or names several in a twin that holds the coordinate is refused. An
# identity that matched no withheld coordinate of the run is warned, so a
# silent inert identity is never mistaken for none, and the entry script's
# output says how many identities give their figure in the unwithheld twins
# (`audit_identity_answers()`). Separately, the scan lists
# a withheld figure equal to another edition's figure at the same coordinate
# under its own status; it matches piece by piece and bin by bin, so a figure
# of another piece never answers for the withheld one. It passes over the
# marks beside a figure, the logical columns, which would hide the figures.
#
# The index, the coverage rule and the blankable columns follow neoipcr's
# withholding at the commit `reports/tests/fixtures/neoipcr-commit` names:
# the index
# columns `cell`, `table`, `part`, `key_column` and
# `key_value`, one row per key column of a keyed cell; an index that lost a
# coordinate is refused wherever the engine's own reader refuses it, at the
# sites that enumerate the cells or run the audit, while coverage keeps the
# engine's rule of answering nothing from a row whose part is missing; a mark
# answering a query when it names no part the query does not (an empty part
# answers every part of its row, and so does the part of a row taken out of
# its table) and its key pairs, taken over the cell's
# whole index, are a subset of the query's — a set test, order-free, signed in
# the engine's length-prefixed form, with an unrecorded key value matching only
# an unrecorded one; and a withheld row keeping its key and layout columns
# while every other column goes blank whatever its type, a part naming only a
# numeric measure or a flag. A case-mix figure is compared bin by bin: a mark
# names its piece (or every piece when it names none) and its bins. The engine
# takes the rows of a withheld curve and of withheld bars out; the audit reads
# them in the twin and names each by its x value, the piece's first column. A
# bin the twin does not hold is reported under its own status rather than skipped.
# The findings name each withheld figure by the index's
# own cell identifier and, for a figure piece, its piece. The key, layout and
# axis-piece declarations are passed in, never copied: the entry resolves them
# from the installed neoipcr's own lists, and `test-audit-engine-pins.R` pins
# those names and the behaviour read here against the engine, so engine drift
# turns the audit's own suite red instead of letting it audit a stale map.

# The part a mark names where the engine took the row out of its table
# rather than blanking it (`.withheld_removed_row_part` in neoipcr's
# R/calc-api.R): no column
# of any table, and without a key, of a table whose rows all went or of one
# that some rows left.
audit_removed_row_part <- "row_removed"

# The stamp `calculate_unwithheld_reference_data()` leaves in
# `metadata$edition_withholding` of the dataset it returns.
audit_unwithheld_stamp <- "unwithheld"

# A stored withheld index in the shape `withheld_mark()` writes: `cell`,
# `table`, `part`, `key_column` and `key_value`, one row per key column of a
# keyed cell. An index that is not that shape, or whose rows lost their cell,
# table or part — a half-restored index — names no coordinate, and reading it
# silently would take a withheld figure for an unmarked one. The engine's own
# reader refuses such an index; the audit refuses it at every site that
# enumerates cells or runs an edition, where coverage alone keeps the
# engine's rule of skipping the rows with a missing part. An index that
# marks nothing passes in whatever shape it arrives: `withheld_index()`
# answers before the shape question
# (`.withheld_index_cells()` in neoipcr's R/calc-api.R), so the
# refusal belongs to non-empty indexes only, and an empty non-data-frame
# `list()` — the shape a benchmark build leaves — is read as the empty typed
# index `withheld_mark()` would start from. Returns the index as read, the
# empty list in its typed shape.
audit_validate_index <- function(index) {
  malformed <- function(why) {
    rlang::abort(
      sprintf(paste0("the stored withheld index is malformed: %s; the audit ",
                     "reads only the index neoipcr's `withheld_mark()` ",
                     "writes"), why),
      class = "audit_malformed_index")
  }
  if (is.null(index)) {
    return(invisible(index))
  }
  index <- audit_normalize_index(index)
  if (is.data.frame(index) && nrow(index) == 0L) {
    return(invisible(index))
  }
  if (!is.data.frame(index)) {
    malformed("it is no data frame")
  }
  if (!identical(names(index),
                 c("cell", "table", "part", "key_column", "key_value"))) {
    malformed("its columns are not cell, table, part, key_column and key_value")
  }
  if (any(is.na(index$cell))) {
    malformed("a row lost its cell identifier")
  }
  if (any(is.na(index$table))) {
    malformed("a row lost its table")
  }
  if (any(is.na(index$part))) {
    malformed("a row lost its part")
  }
  invisible(index)
}

# The typed 0-row withheld index as the audit reads it: a plain data frame
# with the columns and types that `withheld_index()` in neoipcr's
# R/calc-api.R writes. The engine's own is a tibble and
# the classes differ; every reader of an index reaches columns and types
# only, which both shapes carry, so either answers the same. It stands in
# place of an empty non-data-frame index (see `audit_validate_index()`).
audit_empty_index <- function() {
  data.frame(cell = integer(), table = character(), part = character(),
             key_column = character(), key_value = character(),
             stringsAsFactors = FALSE)
}

# The stored index as the audit's reading sites take it: an empty
# non-data-frame `list()` arrives in the engine's own output
# (`get_benchmark_data()` leaves `withheld = list()`), and reading it
# directly would hand `nrow()`'s `NULL` to the next test; the engine reads
# no cell from any empty index, empty list included. Coverage uses this
# alone, where a half-restored index keeps answering the intact marks.
audit_normalize_index <- function(index) {
  if (!is.null(index) && !is.data.frame(index) && length(index) == 0L) {
    return(audit_empty_index())
  }
  index
}

# The rows of `slot` the named character `keys` name: every key column holds
# the key's value, and a key value left unrecorded (`NA`) names the row whose
# key is unrecorded, as the engine's matching does.
audit_row_match <- function(slot, keys) {
  hit <- rep(TRUE, nrow(slot))
  for (column in names(keys)) {
    if (!column %in% names(slot)) {
      return(rep(FALSE, nrow(slot)))
    }
    values <- as.character(slot[[column]])
    key_value <- unname(keys)[[match(column, names(keys))]]
    hit <- hit & if (is.na(key_value)) is.na(values) else
      !is.na(values) & values == key_value
  }
  hit
}

# The key pairs of a mark or a query as one sorted character signature, the
# engine's comparison form: each pair is length-prefixed, so no value can
# spell another pair's text, and an unrecorded value carries a length no
# value has and matches only an unrecorded one. Rows with an unrecorded key
# column drop out here, as they do in the engine's signature.
audit_key_signature <- function(key_column, key_value) {
  keep <- !is.na(key_column)
  kc <- key_column[keep]
  if (length(kc) == 0L) {
    return(character())
  }
  kv <- key_value[keep]
  n <- ifelse(is.na(kv), -1L, nchar(kv))
  sort(sprintf("%d:%d:%s:%s", nchar(kc), n, kc, ifelse(is.na(kv), "", kv)))
}

# The columns the coordinate withholds, as the engine's blanking leaves them
# blank: `part` names one numeric or logical measure of `slot`, the columns
# the engine's part selection takes; an empty part names every column that
# is neither a key column nor a kept layout column, whatever its type. `piece`
# names the figure piece a row of `slot` stands in, empty for a table or
# count. The x values of a piece in `figure_axis_pieces` go with its rows and
# are no measure here: they name the bin or the grid point of the others.
audit_blankable_columns <- function(slot, part = "", slot_keys = character(),
                                    layout_columns = character(),
                                    piece = "",
                                    figure_axis_pieces = character()) {
  if (!is.null(part) && part != "") {
    return(if (part %in% names(slot) &&
               (is.numeric(slot[[part]]) || is.logical(slot[[part]])))
      part else character())
  }
  drop <- (names(slot) %in% layout_columns) | (names(slot) %in% slot_keys)
  if (piece %in% figure_axis_pieces && ncol(slot) > 0L) {
    drop[[1]] <- TRUE
  }
  names(slot)[!drop]
}

# Whether the withheld index `index` covers the coordinate (`table`, `part`,
# `keys`), the engine's rule: some cell names the same slot, no part the query
# does not — a removed row answers every part, as its figures went with it —,
# and its key pairs — taken over all the cell's index rows — are a
# subset of the query's. The answers follow the engine's order
# (`withheld_is_withheld()` in neoipcr's R/calc-api.R): an index
# that marks nothing answers no query whatever the query names, a query whose
# `table` or `part` is not one non-missing string matches nothing, and only
# then are the keys read. A key that names no character value locates no row
# and is refused rather than signed into a coincidence with another column's
# text, and so is a key column named twice, where the engine's
# `.withheld_keys()` and `.withheld_key_names()` refuse both — at this level
# a vector both named twice and holding an unnamed element answers the
# duplicate first, where the engine answers the unnamed one, a difference
# only doubly malformed keys can show. The engine's `.withheld_keys()` takes
# an all-missing logical as the `NA` of the
# character index column and a factor by its label. Rows with a missing
# `table` and rows that lost their `part` name no coordinate: the audit
# drops both, and a cell still holding intact rows answers from those. The
# engine's matcher instead selects candidate rows by `table` ahead of the
# missing ones, keys a cell on its first held row and
# skips it whole when that row lost the `part`, and lets a held row with a
# missing `table` still contribute its key pairs. Through the pipeline such
# rows never reach coverage: the sites that read a stored index refuse them
# (see `audit_validate_index()`), and `withheld_mark()` replicates one part
# over a cell's rows. A non-empty index that is no data frame is a shape only a
# direct call can hand coverage, and is refused with the reading sites' class.
# `ignore_keyless_removals` leaves out the removals recorded without a key,
# for a question on a row that stands in its table: they say that other rows
# left it, and nothing of this one.
audit_index_covers <- function(index, table, part, keys,
                               ignore_keyless_removals = FALSE) {
  index <- audit_normalize_index(index)
  if (!is.null(index) && !is.data.frame(index)) {
    rlang::abort(
      paste0("the audit read a withheld index that is no data frame; it ",
             "reads only the index neoipcr's `withheld_mark()` writes"),
      class = "audit_malformed_index")
  }
  if (is.null(index) || nrow(index) == 0L) {
    return(FALSE)
  }
  if (length(table) != 1L || length(part) != 1L || is.na(table) ||
      is.na(part)) {
    return(FALSE)
  }
  keys <- audit_normalize_keys(keys)
  if (length(keys) > 0L && (!is.character(keys) || is.null(names(keys)) ||
                             any(is.na(names(keys)) | names(keys) == ""))) {
    rlang::abort(
      paste0("a coordinate's keys must be a named character vector; a key ",
             "value that is no text locates no row"),
      class = "audit_coordinate_keys")
  }
  index <- index[!is.na(index$table) & !is.na(index$part), , drop = FALSE]
  if (nrow(index) == 0L) {
    return(FALSE)
  }
  wanted <- audit_key_signature(names(keys), unname(keys))
  cells <- split(seq_len(nrow(index)), index$cell)
  for (rows in cells) {
    first <- index[rows[1], , drop = FALSE]
    if (first$table[[1]] != table) {
      next
    }
    if (!first$part[[1]] %in% c("", audit_removed_row_part, part)) {
      next
    }
    mark <- audit_key_signature(index$key_column[rows], index$key_value[rows])
    if (ignore_keyless_removals && length(mark) == 0L &&
        first$part[[1]] == audit_removed_row_part) {
      next
    }
    if (all(mark %in% wanted)) {
      return(TRUE)
    }
  }
  FALSE
}

# The index grouped into cells: a list with one element per `cell`, each a
# list of the index's own `id`, the slot `table`, the `part`, and the named
# character `keys` (empty for a keyless coordinate).
audit_index_cells <- function(index) {
  index <- audit_validate_index(index)
  if (is.null(index) || nrow(index) == 0L) {
    return(list())
  }
  lapply(split(index, index$cell), function(rows) {
    first <- rows[1, , drop = FALSE]
    keyed <- !is.na(rows$key_column)
    keys <- if (any(keyed)) {
      stats::setNames(rows$key_value[keyed], rows$key_column[keyed])
    } else {
      character()
    }
    list(id = first$cell[[1]], table = first$table[[1]],
         part = first$part[[1]], keys = keys)
  })
}

# Whether a slot is a case-mix figure: a non-empty list of data-frame parts,
# as the engine's figure slots are.
audit_is_figure_slot <- function(slot) {
  is.list(slot) && !is.data.frame(slot) && length(slot) > 0L &&
    all(vapply(slot, is.data.frame, logical(1)))
}

# The measures a column of a dataset holds and their numeric reading: a
# numeric column its values, a logical column 1 and 0, and any other column
# no number — the same reading the audit compares figures with, taken from
# the column itself rather than its printed text.
audit_column_measures <- function(column) {
  if (is.numeric(column)) {
    list(is_number = rep(TRUE, length(column)),
         numeric_value = as.numeric(column))
  } else if (is.logical(column)) {
    list(is_number = rep(TRUE, length(column)),
         numeric_value = as.integer(column))
  } else {
    list(is_number = rep(FALSE, length(column)),
         numeric_value = rep(NA_real_, length(column)))
  }
}

# The engine bins a case-mix axis on a fixed ladder — `bw50()` and `ga7()`
# in neoipcr's R/scales.R — restated below as the width its bars stand apart
# and the offset they stand at: `bw50()` prints every bar at a multiple of
# 50 grams, and `ga7()` prints every bar at the middle of its completed
# week, three and a half days past a multiple of 7 days. Both widths and
# both offsets are whole or half numbers, so a bar is spelt as a whole
# number on one ladder and as the whole number plus a single ".5" on the
# other. An absent bar is a bar of its ladder and nothing else: a mistyped
# coordinate, or one in another unit whose number falls off the ladder,
# names no bar and must not enter a subtraction as a printed zero. A wrong
# unit that lands on the ladder by coincidence reads as the bar its number
# names, and no rule over printed figures can tell that reading from the
# intended one. Where the axis column carries a restated ladder below, the
# ladder answers from that restatement alone, and the piece's stored bins
# must prove it: at least one positive bar, and every one of them standing
# on the ladder. A set that proves no bar — none at all, or none standing
# on it — names no bar however the key reads; the audit trusts the ladder
# only where the piece itself stands on it. Where no restated ladder is
# declared, the reader's own inference stands: a width read through the
# greatest common divisor of at least two distinct positive whole stored
# bins, and a single held whole bin shows no width at all, where the
# reader's rule stands unhindered for any non-negative whole bin label. A
# piece holding no positive whole stored bin shows no width on this path
# either, and names no bar. The key must be spelt the way its ladder spells
# a bar. On the whole ladder
# that is a bare non-negative whole number, on the half ladder the same
# number with its single ".5", in both cases in digits the double holds
# exactly. The digit forms above already refuse whitespace, a leading zero,
# a padded or trailing decimal, exponent, hexadecimal, and signed
# spellings; numbers past 2^53, the
# greatest whole number a double holds exactly, and digit strings the
# double cannot spell back from the value it parses to — one whose last
# digit or half it cannot keep — are refused too, since their ladder
# arithmetic is inexact and the subtraction would read a number other than
# the digits name; such a key names no bar and answers FALSE. Keys and bins
# that are no number — the empty text, a name, a typo — are never bars and
# answer FALSE without erroring.
audit_axis_bin_ladders <- list(
  birth_weight_cat = c(width = 50, offset = 0),
  gestational_age_cat = c(width = 7, offset = 3.5))

# The key as a number of its ladder's kind, or NA where the spelling names
# none: whole numbers on the whole ladder (`offset` zero), whole
# numbers plus the single ".5" the stored double spells on the half ladder.
audit_ladder_number <- function(key_value, offset) {
  key_text <- as.character(key_value)[[1]]
  if (is.na(key_text)) {
    return(NA_real_)
  }
  if (offset == 0) {
    digits <- "^(0|[1-9][0-9]*)$"
    spell <- "%.0f"
  } else {
    digits <- "^(0|[1-9][0-9]*)\\.5$"
    spell <- "%.1f"
  }
  if (!grepl(digits, key_text)) {
    return(NA_real_)
  }
  key <- suppressWarnings(as.numeric(key_text))
  if (!is.finite(key) || key > 2^53 ||
      !identical(sprintf(spell, key), key_text)) {
    return(NA_real_)
  }
  key
}

audit_bin_on_ladder <- function(key_value, axis_column,
                                axis_column_name = NULL) {
  ladder <- if (!is.null(axis_column_name) &&
                axis_column_name %in% names(audit_axis_bin_ladders)) {
    audit_axis_bin_ladders[[axis_column_name]]
  } else {
    NULL
  }
  key <- audit_ladder_number(key_value,
                             if (is.null(ladder)) 0 else ladder[["offset"]])
  if (is.na(key)) {
    return(FALSE)
  }
  bins <- suppressWarnings(as.numeric(axis_column))
  bins <- unique(bins[is.finite(bins) & bins > 0])
  if (!is.null(ladder)) {
    # The modulos over stored bins answer on the value each label's bits
    # hold. A stored number far past the double's exact range — one no real
    # binning prints — makes R warn about lost precision in the modulo; the
    # result is still defined for the stored value and the ladder answers
    # silently, as its rule promises it answers without erroring.
    if (length(bins) == 0L ||
        !suppressWarnings(all((bins - ladder[["offset"]]) %%
                              ladder[["width"]] == 0))) {
      return(FALSE)
    }
    return((key - ladder[["offset"]]) %% ladder[["width"]] == 0)
  }
  bins <- bins[bins == floor(bins)]
  if (length(bins) < 2L) {
    return(length(bins) == 1L)
  }
  # The greatest common divisor on doubles: the Euclid steps hold for whole
  # numbers past `.Machine$integer.max`, which `as.integer` would turn into
  # NA and abort the audit over a stored axis label no real binning prints.
  width <- suppressWarnings(Reduce(function(a, b) {
    while (b > 0) {
      rest <- a %% b
      a <- b
      b <- rest
    }
    a
  }, bins))
  width > 0 && key %% width == 0
}

# Whether the bin `key_value` of the case-mix figure `slot`, a number of its
# ladder without a bar, reads as 0: every such bin where the bars hold all
# records that the marks count, as a department's do, or where there are no
# marks, and otherwise one between the two ends of the curve. A figure whose
# number of records is missing counts as one whose bars leave records out.
audit_absent_bar_is_zero <- function(slot, key_value) {
  counted <- slot$location_parameters$n
  if (is.null(counted) ||
      isTRUE(sum(slot$frequency$n) >= sum(counted))) {
    return(TRUE)
  }
  curve <- slot$density[[1L]]
  length(curve) > 0L &&
    isTRUE(as.numeric(key_value) > min(curve) &&
             as.numeric(key_value) < max(curve))
}

# The reading shape of a coordinate, with no rows: what a reader gets where
# the coordinate holds no figure at all.
audit_empty_cell_values <- function() {
  data.frame(piece = character(), measure = character(),
             row = character(), key_row = character(),
             value = character(),
             is_number = logical(), numeric_value = numeric(),
             stringsAsFactors = FALSE)
}

# The values a case-mix figure slot `slot` holds at (`part`, `keys`), bin by
# bin: a data frame with columns `piece`, `measure`, `row`, `key_row`,
# `value`, `is_number` and `numeric_value`, one row per held bin row and
# blankable column; the `row` is the axis column's value of an axis
# piece and empty otherwise, and the `key_row` states that bin as a key
# coordinate text (`birth_weight_cat=1000`) or, where the row is placed by no
# key, is empty. The attribute `figure_unmatched` is `TRUE` when no part the
# coordinate names is held with a matching bin row — the mark's coordinate is
# not in this dataset. One exception is the frequency piece: the engine's own
# piece counts the infants per bin (`get_birthweight_figure_data()` and
# `get_gestational_age_figure_data()` in neoipcr's R/calc-tables.R), so a bin
# without infants leaves no row at all, and a reader of the figure takes the
# absent bar as 0 — a coordinate keyed to a bin no frequency row holds reads
# as a count of 0 rather than as nothing, where that bin lies on the ladder
# the engine's binning defines for the axis column, or on the width the piece
# itself proves (`audit_bin_on_ladder()`), and the figure draws the bars of
# that part of its axis (`audit_absent_bar_is_zero()`); a key off the ladder or
# spelt other than canonically, and a bin among the ends that a reference's
# bars leave out, names no bar and is reported as an unmatched coordinate.
audit_figure_cell_values <- function(slot, part, keys, layout_columns,
                                     figure_axis_pieces) {
  pieces <- if (part == "") names(slot) else part
  unmatched <- TRUE
  parts <- list()
  for (piece_name in intersect(pieces, names(slot))) {
    piece <- slot[[piece_name]]
    rows <- audit_row_match(piece, keys)
    columns <- audit_blankable_columns(piece, "", character(),
                                       layout_columns = layout_columns,
                                       piece = piece_name,
                                       figure_axis_pieces = figure_axis_pieces)
    # The terms run in this order on purpose: a piece of no columns has no
    # first name to compare, and only a frequency piece with its count column
    # can hold a bin whose row is merely absent — a bin moreover that lies on
    # the ladder the engine's own binning defines for that axis column.
    if (!any(rows) && length(keys) == 1L && piece_name == "frequency" &&
        "n" %in% names(piece) && identical(names(keys), names(piece)[[1]]) &&
        audit_bin_on_ladder(unname(keys)[[1]], piece[[1]],
                            names(piece)[[1]]) &&
        audit_absent_bar_is_zero(slot, unname(keys)[[1]])) {
      # The engine's frequency piece counts the infants per bin, so a bin
      # without infants leaves no row; the reader of the figure takes the
      # absent bar as 0, and the audit reads this coordinate as exactly that.
      parts[[length(parts) + 1L]] <- data.frame(
        piece = piece_name, measure = "n",
        row = unname(keys)[[1]], key_row = audit_keys_text(keys),
        value = "0", is_number = TRUE, numeric_value = 0,
        stringsAsFactors = FALSE)
      unmatched <- FALSE
      next
    }
    if (!any(rows) || length(columns) == 0L) {
      next
    }
    unmatched <- FALSE
    selected <- piece[rows, , drop = FALSE]
    axis <- piece_name %in% figure_axis_pieces && ncol(piece) > 0L
    row_text <- if (axis) {
      # The same `<NA>`/`NA` distinction the key text draws, so an unrecorded
      # bin label and the label stored as that text cannot answer for each
      # other in the credit or the printed-equal comparison.
      ifelse(is.na(selected[[1]]), "<NA>", as.character(selected[[1]]))
    } else {
      rep("", nrow(selected))
    }
    key_row <- if (axis) {
      paste0(names(piece)[[1]], "=", row_text)
    } else {
      rep("", nrow(selected))
    }
    for (column in columns) {
      measures <- audit_column_measures(selected[[column]])
      parts[[length(parts) + 1L]] <- data.frame(
        piece = piece_name,
        measure = column,
        row = row_text,
        key_row = key_row,
        value = as.character(selected[[column]]),
        is_number = measures$is_number,
        numeric_value = measures$numeric_value,
        stringsAsFactors = FALSE)
    }
  }
  values <- if (length(parts) == 0L) {
    audit_empty_cell_values()
  } else {
    out <- do.call(rbind, parts)
    rownames(out) <- NULL
    out
  }
  attr(values, "figure_unmatched") <- unmatched
  values
}

# The values the coordinate (`table`, `part`, `keys`) holds in `ds`, with
# their measures and, for a keyed row, the row's own key text: a data frame of
# columns `piece`, `measure`, `row`, `key_row`, `value`, `is_number` and
# `numeric_value` for a table slot (the rows the keys name, the blankable
# columns of the part; `piece` empty, `key_row` the row's key coordinate text
# or empty where the slot places its rows by no key), the same shape per held
# bin for a case-mix figure (see `audit_figure_cell_values()`), a named-list
# slot giving one value per named part, and a scalar giving its one value.
# `NULL` when the slot, row or column is absent — save that a keyed
# coordinate on a table slot stored without its declared key column comes
# back as the frame of no rows carrying the attribute
# `table_key_column_missing`, so the mark covering it can report itself
# rather than drop out of the findings without a word. The attribute
# `row_keys` of a table slot's values holds each value's row by all the slot's
# key columns, as the named vector a coverage question takes.
audit_cell_values <- function(ds, table, part, keys,
                              slot_keys, layout_columns,
                              figure_axis_pieces) {
  slot <- ds[[table]]
  if (is.null(slot)) {
    return(NULL)
  }
  if (audit_is_figure_slot(slot)) {
    return(audit_figure_cell_values(slot, part, keys, layout_columns,
                                    figure_axis_pieces))
  }
  if (is.data.frame(slot)) {
    declared_key <- audit_slot_key(table, slot_keys)
    if (!all(declared_key %in% names(slot))) {
      # A slot stored without the column the declarations name as its key
      # holds no row that could be located by key: a keyed mark of such a
      # slot reports itself under its own status, as an absent figure bin
      # reports under `figure-not-in-twin` — a withheld coordinate must not
      # drop out of the findings without a word. A keyless mark needs no
      # key column to find its rows, and is read unkeyed: the engine blanks
      # such a slot under a keyless mark, so its withheld figures are real.
      if (length(keys) > 0L) {
        values <- audit_empty_cell_values()
        attr(values, "table_key_column_missing") <- TRUE
        return(values)
      }
      declared_key <- intersect(declared_key, names(slot))
    } else if (length(keys) > 0L && !all(names(keys) %in% names(slot))) {
      return(NULL)
    }
    rows <- audit_row_match(slot, keys)
    columns <- audit_blankable_columns(slot, part, declared_key,
                                       layout_columns)
    if (!any(rows) || length(columns) == 0L) {
      return(NULL)
    }
    selected <- slot[rows, , drop = FALSE]
    row_keys <- vapply(seq_len(nrow(selected)), function(i) {
      audit_keys_text(selected[i, declared_key, drop = FALSE])
    }, character(1))
    out <- do.call(rbind, lapply(columns, function(column) {
      measures <- audit_column_measures(selected[[column]])
      data.frame(
        piece = NA_character_,
        measure = column,
        row = row_keys,
        key_row = row_keys,
        value = as.character(selected[[column]]),
        is_number = measures$is_number,
        numeric_value = measures$numeric_value,
        stringsAsFactors = FALSE)
    }))
    rownames(out) <- NULL
    attr(out, "row_keys") <- rep(
      lapply(seq_len(nrow(selected)), function(i) {
        audit_row_keys(selected, declared_key, i)
      }),
      times = length(columns))
    out
  } else if (is.list(slot)) {
    parts <- if (part == "") names(slot) else part
    if (!all(parts %in% names(slot))) {
      return(NULL)
    }
    values <- slot[parts]
    numeric <- vapply(values, function(v) {
      is.numeric(v) && length(v) == 1L
    }, logical(1))
    if (!all(numeric)) {
      return(NULL)
    }
    data.frame(piece = rep(NA_character_, length(parts)), measure = parts,
               row = "", key_row = "",
               value = vapply(values, as.character, character(1)),
               is_number = TRUE,
               numeric_value = vapply(values, as.numeric, numeric(1)),
               stringsAsFactors = FALSE)
  } else if (is.numeric(slot) && length(slot) == 1L) {
    if (part != "" && part != "n") {
      return(NULL)
    }
    data.frame(piece = NA_character_, measure = table, row = "",
               key_row = "",
               value = as.character(slot),
               is_number = TRUE, numeric_value = as.numeric(slot),
               stringsAsFactors = FALSE)
  } else {
    NULL
  }
}

# The key columns of slot `table` from the injected map.
audit_slot_key <- function(table, slot_keys) {
  keys <- slot_keys[[table]]
  if (is.null(keys)) character() else keys
}

# Row `i` of `slot` by its `key_columns`, as the named character vector that a
# coverage question takes.
audit_row_keys <- function(slot, key_columns, i) {
  vapply(key_columns, function(column) as.character(slot[[column]][[i]]),
         character(1))
}

# A coordinate's readable text, `table$part[keys]`, for the findings table.
audit_coordinate_text <- function(table, part, keys) {
  keys_text <- audit_keys_text(keys)
  paste0(table, if (part == "") "" else paste0("$", part),
         if (keys_text == "") "" else paste0("[", keys_text, "]"))
}

audit_keys_text <- function(keys) {
  if (length(keys) == 0L) {
    return("")
  }
  # A coordinate's keys are read as a set, as the engine's own matcher does,
  # so the text must not depend on the order a reader or the declarations
  # enumerate them in — both sides of every comparison come through here.
  keys <- keys[order(names(keys))]
  # `<NA>` names an unrecorded key and `NA` the key stored as that text:
  # stored data can hold both, and the credit comparison reads rows by this
  # text, so the two must not render alike.
  paste0(names(keys), "=",
         vapply(unname(keys), function(k) if (is.na(k)) "<NA>" else
                as.character(k), character(1)),
         collapse = ",")
}

# --- The twin pairing guard ---------------------------------------------------

# Whether a twin withholds something: whether its
# withheld index holds at least one mark, read as the reading sites read it.
# An index that marks nothing passes in whatever shape it arrives, as at the
# reading sites: a build that never marked may still leave the empty index
# serialized, and the questions belong to marks, not to columns.
audit_twin_marks <- function(twin) {
  index <- twin$withheld
  if (is.null(index)) {
    return(FALSE)
  }
  if (is.data.frame(index)) {
    return(nrow(index) > 0L)
  }
  length(index) > 0L
}

# The places where a published dataset disagrees with the unwithheld twin
# claimed for the same calculation. Five questions: 1. whether the twin is
# the unwithheld calculation and the published dataset is not, asked before
# any figure is read, because a published dataset taken as a twin would
# answer every true value as missing while every question below still passed:
# the engine's stamp tells the two apart, a twin without a mark needs none,
# and one with marks withholds nothing that the published dataset does not
# withhold as well; 2. a `metadata$dataset_options` difference (different
# options, different calculation); 3. a slot one side lacks; 4. a slot of a
# different shape, but for the bins and grid points that a mark took out of a
# case-mix figure; 5. a figure printed in the published dataset the twin
# does not hold at the same value. A published blank proves nothing about
# the twin — it may be the withholding's own — so only printed figures carry
# the comparison. Returns a character vector of readable mismatch
# descriptions, empty when the pair agrees.
audit_twin_mismatches <- function(published, twin) {
  if (identical(published$metadata$edition_withholding,
                audit_unwithheld_stamp)) {
    return(paste0("the published dataset is stamped as the unwithheld ",
                  "calculation: the published file and its twin may stand ",
                  "exchanged"))
  }
  if (audit_twin_marks(twin)) {
    if (!identical(twin$metadata$edition_withholding,
                   audit_unwithheld_stamp)) {
      return(paste0("the twin carries withheld marks and is not stamped as ",
                    "the unwithheld calculation: a file whose marks are an ",
                    "edition's own would answer every true value as missing"))
    }
    own <- Filter(function(cell) {
      !audit_index_covers(published$withheld, cell$table, cell$part,
                          cell$keys)
    }, audit_index_cells(twin$withheld))
    if (length(own) > 0L) {
      return(vapply(unname(own), function(cell) {
        sprintf("the twin withholds %s, the published dataset does not",
                audit_coordinate_text(cell$table, cell$part, cell$keys))
      }, character(1)))
    }
  }
  if (!identical(published$metadata$dataset_options,
                 twin$metadata$dataset_options)) {
    return("metadata$dataset_options differ")
  }
  names_published <- setdiff(names(published), c("metadata", "withheld"))
  names_twin <- setdiff(names(twin), c("metadata", "withheld"))
  mismatches <- c(
    sprintf("%s is missing from the twin", setdiff(names_published, names_twin)),
    sprintf("%s is missing from the published dataset",
            setdiff(names_twin, names_published)))
  for (name in intersect(names_published, names_twin)) {
    truth <- twin[[name]]
    if (audit_is_figure_slot(published[[name]]) && audit_is_figure_slot(truth)) {
      truth <- audit_figure_without_taken_rows(published[[name]], truth,
                                               published$withheld, name)
    } else if (name == audit_usage_table) {
      rounded <- audit_rounded_usage_rows(published, twin)
      columns <- intersect(audit_usage_figure, names(published[[name]]))
      truth[rounded, columns] <- published[[name]][rounded, columns]
    }
    mismatches <- c(mismatches,
                    audit_value_mismatches(published[[name]], truth, name))
  }
  mismatches
}

# The exposure table, and the columns of its figure that the engine stores
# anew where it rounds the figure (`.withhold_usage_row_stays()` in neoipcr's
# R/reference-withholding.R).
audit_usage_table <- "usage_density_rate_table"
audit_usage_figure <- c("pooled", "ci_lower", "ci_upper", "no_interval",
                        "few_departments", "sparse_data", "df_low")

# Which rows of the exposure table the published dataset gives at 1 decimal
# where the twin gives them in full (API-DESIGN.md §13.1.6). The engine
# withholds the row's contributors with it, which the twin does not. Both signs
# are asked for: a figure that differs without them belongs to another
# calculation. The two figures have different denominators, so the one at 1
# decimal can lie below the twin's by more than the rounding. A row without a
# day is none of these: its 0 is the same in full.
audit_rounded_usage_rows <- function(published, twin) {
  printed <- published[[audit_usage_table]]
  truth <- twin[[audit_usage_table]]
  patient_days <- twin$n_patient_days$total
  if (!is.data.frame(printed) || !is.data.frame(truth) ||
      !all(c("factor", "pooled") %in% names(printed)) ||
      !identical(as.character(printed$factor), as.character(truth$factor)) ||
      length(patient_days) != 1L) {
    return(rep(FALSE, NROW(printed)))
  }
  contributors_withheld <- function(dataset, factor) {
    audit_index_covers(
      dataset$withheld, "table_contributors", "",
      c(table = audit_usage_table, abr = NA_character_, row = factor))
  }
  vapply(seq_len(nrow(printed)), function(i) {
    factor <- as.character(printed$factor[[i]])
    isTRUE(truth$n[[i]] > 0) &&
      isTRUE(printed$pooled[[i]] ==
               round(truth$n[[i]] / patient_days * 100, 1)) &&
      contributors_withheld(published, factor) &&
      !contributors_withheld(twin, factor)
  }, logical(1))
}

# The twin's case-mix figure `truth` without the rows that a mark took out of
# the published one: the engine leaves no row of a withheld curve or of
# withheld bars. A piece with fewer rows than its twin's agrees with it only
# where the published index covers every row it lacks; a piece that lost any
# other row keeps the twin's rows, so that the comparison reports it.
audit_figure_without_taken_rows <- function(figure, truth, index, name) {
  index <- audit_normalize_index(index)
  if (is.data.frame(index)) {
    index <- index[index$table %in% name, , drop = FALSE]
  }
  for (piece_name in intersect(names(figure), names(truth))) {
    piece <- truth[[piece_name]]
    if (nrow(figure[[piece_name]]) >= nrow(piece) || ncol(piece) == 0L) {
      next
    }
    taken <- vapply(seq_len(nrow(piece)), function(i) {
      audit_index_covers(index, name, piece_name,
                         audit_row_keys(piece, names(piece)[[1]], i))
    }, logical(1))
    if (sum(!taken) == nrow(figure[[piece_name]])) {
      truth[[piece_name]] <- piece[!taken, , drop = FALSE]
    }
  }
  truth
}

audit_value_mismatches <- function(published, twin, path) {
  if (is.data.frame(published) && is.data.frame(twin)) {
    if (!identical(colnames(published), colnames(twin))) {
      return(sprintf("%s holds different columns", path))
    }
    if (nrow(published) != nrow(twin)) {
      return(sprintf("%s holds %d rows, the twin %d",
                     path, nrow(published), nrow(twin)))
    }
    mismatches <- character()
    for (column in colnames(published)) {
      printed <- as.character(published[[column]])
      truth <- as.character(twin[[column]])
      shown <- !is.na(printed)
      differs <- shown & (is.na(truth) | printed != truth)
      if (any(differs)) {
        mismatches <- c(mismatches, sprintf(
          "%s$%s prints %s, the twin holds %s", path, column,
          printed[differs][[1]], truth[differs][[1]]))
      }
    }
    return(mismatches)
  }
  if (is.list(published) && is.list(twin)) {
    names_published <- names(published) %||% character()
    names_twin <- names(twin) %||% character()
    mismatches <- c(
      sprintf("%s is missing from the twin",
              setdiff(names_published, names_twin)),
      sprintf("%s is missing from the published dataset",
              setdiff(names_twin, names_published)))
    for (name in intersect(names_published, names_twin)) {
      mismatches <- c(mismatches,
                      audit_value_mismatches(published[[name]], twin[[name]],
                                             paste0(path, ".", name)))
    }
    return(mismatches)
  }
  if (is.atomic(published) && length(published) == 1L &&
      is.atomic(twin) && length(twin) == 1L) {
    # A published blank proves nothing about the twin: it may be the
    # withholding's own.
    if (is.na(published)) {
      return(character())
    }
    if (is.na(twin) ||
        !identical(as.character(published), as.character(twin))) {
      return(sprintf("%s prints %s, the twin holds %s", path,
                     as.character(published), as.character(twin)))
    }
    return(character())
  }
  if (!identical(published, twin)) {
    return(sprintf("%s differs from the twin", path))
  }
  character()
}

# The figures that the published dataset still holds although its own index
# withholds them, each as a readable text. The engine blanks what it marks and
# refuses to serialize a dataset that breaks this
# (`.assert_withheld_cells_blank()` in neoipcr's R/calc-api.R), so such a file
# was changed afterwards, or the engine erred; either way it gives a withheld
# figure away without any arithmetic. A row taken out stands blank by its
# absence, and a removal without a key names none of the rows that stand. A
# mark on single bins of a case-mix figure is left to the comparison with the
# twin, since an absent bin reads as 0.
audit_standing_figures <- function(published, index, slot_keys,
                                   layout_columns, figure_axis_pieces) {
  unlist(lapply(unname(audit_index_cells(index)), function(cell) {
    removal <- cell$part == audit_removed_row_part
    if ((removal && length(cell$keys) == 0L) ||
        (audit_is_figure_slot(published[[cell$table]]) &&
         length(cell$keys) > 0L)) {
      return(NULL)
    }
    values <- audit_cell_values(published, cell$table,
                                if (removal) "" else cell$part, cell$keys,
                                slot_keys, layout_columns, figure_axis_pieces)
    # A text names a row or a layout, never a figure.
    standing <- values$is_number & !is.na(values$value)
    if (!any(standing)) {
      return(NULL)
    }
    standing <- values[standing, , drop = FALSE]
    sprintf("%s holds %s = %s",
            audit_coordinate_text(cell$table, cell$part, cell$keys),
            standing$measure[[1]], standing$value[[1]])
  }))
}

# Refuse an edition that cannot be audited: one whose published dataset still
# holds figures that it withholds, or whose twin belongs to another
# calculation. `edition` is an element as `audit_recoveries()` takes it.
audit_check_edition <- function(edition, slot_keys, layout_columns,
                                figure_axis_pieces) {
  standing <- audit_standing_figures(edition$published, edition$index,
                                     slot_keys, layout_columns,
                                     figure_axis_pieces)
  if (length(standing) > 0L) {
    rlang::abort(
      c(sprintf("edition '%s' still holds figures that its index withholds",
                edition$name),
        standing[seq_len(min(5L, length(standing)))]),
      class = "audit_withheld_figure_standing")
  }
  if (!is.null(edition$twin)) {
    mismatches <- audit_twin_mismatches(edition$published, edition$twin)
    if (length(mismatches) > 0L) {
      audit_abort_twin_mismatch(edition, mismatches)
    }
  }
  invisible(NULL)
}

# The abort raised for an edition whose twin does not match its published
# dataset: naming the edition and the first mismatches, since a twin from
# another calculation would otherwise hand its figures to the audit as the
# edition's own true values, silently.
audit_abort_twin_mismatch <- function(edition, mismatches) {
  rlang::abort(
    c(sprintf("the twin paired with edition '%s' does not match its published dataset",
              edition$name),
      mismatches[seq_len(min(5L, length(mismatches)))]),
    class = "audit_twin_mismatch")
}

# Warn about edition names the declared identities use but the run does not
# supply: such an identity cannot fire, and a silent inert identity is
# indistinguishable from a satisfied one.
audit_check_identity_editions <- function(editions, identities) {
  needed <- unique(unlist(lapply(identities, function(identity) {
    c(identity$target$edition,
      identity$total$edition,
      vapply(identity$components, function(component) component$edition,
             character(1)))
  })))
  needed <- needed[!is.na(needed)]
  missing <- setdiff(needed, names(editions))
  if (length(missing) > 0L) {
    rlang::warn(
      sprintf("identities name editions the run does not supply: %s",
              paste(missing, collapse = ", ")),
      class = "audit_identity_edition_missing")
  }
  invisible(NULL)
}

# A coordinate's keys in the shapes that `.withheld_keys()` in neoipcr's
# R/calc-api.R takes: a factor by its label, which is
# what the row shows, and an all-missing logical — the shape a bare `NA`
# key value arrives in — as the `NA` of the character index column. This
# shapes keys and answers nothing about them; refusing any type stays the
# call site's, where the refusal belongs to the caller's kind.
audit_key_shape <- function(keys) {
  if (length(keys) == 0L) {
    return(keys)
  }
  if (is.character(keys)) {
    return(keys)
  }
  if (is.factor(keys)) {
    return(stats::setNames(as.character(unname(keys)), names(keys)))
  }
  if (is.logical(keys) && all(is.na(keys))) {
    return(stats::setNames(rep(NA_character_, length(keys)), names(keys)))
  }
  keys
}

# The shape of `audit_key_shape()` with the engine's duplicate refusal on
# top, for the coordinate-level reads that carry no identity to name: a key
# column named
# twice is refused as `.withheld_key_names()` in neoipcr's R/calc-api.R
# refuses it, since a name given twice locates no
# single value. An identity carrying one answers through
# `audit_coordinate_spec_problem()`, where the refusal names the identity.
audit_normalize_keys <- function(keys) {
  if (length(keys) > 0L && !is.null(names(keys)) &&
      anyDuplicated(names(keys)) > 0L) {
    rlang::abort(
      paste0("each key column may be named once in a coordinate's keys; a ",
             "name given twice locates no single value"),
      class = c("audit_coordinate_keys_duplicate", "audit_coordinate_keys"))
  }
  audit_key_shape(keys)
}

# Every identity's coordinate keys put through `audit_key_shape()`, so
# validation, the target checks and the recovery run all read keys through
# one and the same shape conversion. A duplicated key column passes here:
# validation answers it, so the refusal names the identity that carries it.
audit_normalize_identities <- function(identities) {
  normalize_spec <- function(spec) {
    if (is.list(spec)) {
      spec$keys <- audit_key_shape(spec$keys)
    }
    spec
  }
  lapply(identities, function(identity) {
    if (!is.list(identity)) {
      return(identity)
    }
    identity$target <- normalize_spec(identity$target)
    identity$total <- normalize_spec(identity$total)
    if (is.list(identity$components)) {
      identity$components <- lapply(identity$components, normalize_spec)
    }
    identity
  })
}

# Whether one coordinate spec (a `part` and `keys`) is well-formed, or the
# text of what is not: a part is one text (empty for the whole coordinate),
# and keys a named character vector — an unnamed key or a key column named
# twice locates no single row and would sign into a coincidence with another
# column's text, and a non-character value reads none either. The problems
# answer in the engine's order (`.withheld_keys()` in neoipcr's
# R/calc-api.R): the name checks first — the unnamed one before the repeated
# one — and the non-character type last.
audit_coordinate_spec_problem <- function(spec) {
  if (is.null(spec$part) || !is.character(spec$part) ||
      length(spec$part) != 1L || is.na(spec$part)) {
    return("its part is not one text (empty for the whole coordinate)")
  }
  keys <- audit_key_shape(spec$keys)
  if (is.null(keys)) {
    return("it carries no keys")
  }
  if (length(keys) > 0L && (is.null(names(keys)) ||
                             any(is.na(names(keys)) | names(keys) == ""))) {
    return("a key names no column")
  }
  if (length(keys) > 0L && anyDuplicated(names(keys)) > 0L) {
    return("a key column named twice")
  }
  if (length(keys) > 0L && !is.character(keys)) {
    return("its keys are not character")
  }
  NULL
}

# Refuse an identity that cannot name a figure: a name to report it by, a
# table for each coordinate, a part and character keys that locate one, and
# an edition for every coordinate — the target's own edition above all, since
# a subtraction over printed figures belongs to one edition and must never be
# weighed against another edition's withheld cell. The identities are the
# reader's arithmetic as written down; one that cannot name its figure
# checks nothing. A name must name exactly one identity: the warning that an
# identity checked nothing reports identities by name, and a second identity
# of the same name can answer for it.
audit_validate_identities <- function(identities) {
  refuse <- function(identity, why) {
    name <- if (is.character(identity$name) &&
                length(identity$name) == 1L && nzchar(identity$name)) {
      identity$name
    } else {
      "(unnamed)"
    }
    rlang::abort(
      sprintf("identity '%s' is malformed: %s", name, why),
      class = "audit_identity_spec")
  }
  for (identity in identities) {
    if (!is.list(identity)) {
      refuse(identity, "it is not a list")
    }
    if (!is.character(identity$name) || length(identity$name) != 1L ||
        is.na(identity$name) || !nzchar(identity$name)) {
      refuse(identity, "it carries no name to report it by")
    }
    parts <- c(list(target = identity$target),
               list(total = identity$total),
               identity$components)
    for (spec in parts) {
      if (!is.list(spec) || !is.character(spec$table) ||
          length(spec$table) != 1L || is.na(spec$table) ||
          !nzchar(spec$table)) {
        refuse(identity, "a coordinate names no table")
      }
      problem <- audit_coordinate_spec_problem(spec)
      if (!is.null(problem)) {
        refuse(identity, sprintf("coordinate %s%s: %s", spec$table,
                                 if (is.null(spec$part) ||
                                     length(spec$part) != 1L ||
                                     is.na(spec$part) || spec$part == "")
                                   "" else paste0("$", spec$part),
                                 problem))
      }
    }
    for (spec in c(list(identity$target), list(identity$total),
                   identity$components)) {
      if (!is.character(spec$edition) || length(spec$edition) != 1L ||
          is.na(spec$edition) || !nzchar(spec$edition)) {
        refuse(identity, "a read names no edition")
      }
    }
    if (!is.list(identity$components)) {
      refuse(identity, "its components are not a list")
    }
    holds <- audit_identity_holds(identity)
    if (!is.character(holds) || length(holds) != 1L ||
        !holds %in% audit_holds_words) {
      refuse(identity, sprintf("its `holds` is none of %s",
                               paste0("\"", audit_holds_words, "\"",
                                      collapse = ", ")))
    }
  }
  names_given <- vapply(identities, function(identity) {
    identity$name
  }, character(1))
  duplicated_names <- unique(names_given[duplicated(names_given)])
  if (length(duplicated_names) > 0L) {
    rlang::abort(
      sprintf(paste0("a name must name exactly one identity, as the warning ",
                     "that an identity checked nothing reports by name; ",
                     "shared here: '%s'"),
              paste(duplicated_names, collapse = "', '")),
      class = "audit_identity_spec")
  }
  invisible(NULL)
}

# Warn of an identity that names a row which `dataset` does not hold where only
# a removal without a key covers it: the engine records one for a table whether
# or not it took a row out, and names none, so that a row it took and a
# mistyped key look alike. The identity then checks nothing, and only its
# target would be reported as unused. An index that names the row says that it
# was taken, and in a table that went whole no key finds a figure; neither is
# warned of. `role` says what the identity takes from the coordinate `coord`.
audit_warn_absent_row <- function(identity, role, coord, dataset,
                                  source_name) {
  if (NROW(dataset[[coord$table]]) == 0L ||
      audit_index_covers(dataset$withheld, coord$table, coord$part,
                         coord$keys, ignore_keyless_removals = TRUE)) {
    return(invisible(NULL))
  }
  rlang::warn(
    sprintf(paste0("identity '%s' %s %s, which no row of %s holds: the ",
                   "engine took the row out, or its key is mistyped; the ",
                   "identity checks nothing"),
            identity$name, role,
            audit_coordinate_text(coord$table, coord$part, coord$keys),
            source_name),
    class = "audit_identity_row_absent")
}

# Refuse an identity whose target is no figure the audit can compare: one
# that holds a non-integer (no subtraction of printed figures reproduces a
# quotient exactly), or that names no row or several rows in the twin of the
# edition it names. The twin checked is that edition's own: an identity is
# one equation about one edition, and the target row its sum recovers is the
# withheld cell of the edition named — another edition's twin has no say over
# whether the equation is well formed. The total and the components are
# weighed by the same questions, with the allowances spelled out at their
# site below, so no term of an identity can name no figure or several and
# leave the sum silently inert.
audit_check_identity_targets <- function(editions, identities, slot_keys,
                                         layout_columns,
                                         figure_axis_pieces) {
  for (identity in identities) {
    edition <- editions[[identity$target$edition]]
    if (is.null(edition) || is.null(edition$twin) ||
        is.null(edition$twin[[identity$target$table]])) {
      next
    }
    values <- audit_cell_values(
      edition$twin, identity$target$table, identity$target$part,
      identity$target$keys, slot_keys, layout_columns,
      figure_axis_pieces)
    coordinate <- audit_coordinate_text(identity$target$table,
                                        identity$target$part,
                                        identity$target$keys)
    # A row that the engine took out of the twin as well names a figure all
    # the same, and which rows it takes changes with the data, so the
    # identity stays: it finds no row to stand for and is reported as unused.
    if ((is.null(values) || isTRUE(attr(values, "figure_unmatched"))) &&
        audit_index_covers(edition$twin$withheld, identity$target$table,
                           identity$target$part, identity$target$keys)) {
      audit_warn_absent_row(identity, "targets", identity$target,
                            edition$twin, sprintf("%s's twin", edition$name))
      next
    }
    if (is.null(values) || nrow(values) == 0L ||
        isTRUE(attr(values, "figure_unmatched"))) {
      rlang::abort(
        sprintf(paste0("identity '%s' targets %s, which no row of %s's ",
                       "twin holds"),
                identity$name, coordinate, edition$name),
        class = c("audit_identity_target_no_row", "audit_identity_target"))
    }
    if (nrow(values) > 1L) {
      rlang::abort(
        sprintf(paste0("identity '%s' targets %s, which names %d figures ",
                       "of %s's twin; a target names the one figure the ",
                       "sum recovers"),
                identity$name, coordinate, nrow(values), edition$name),
        class = c("audit_identity_target_multiple",
                  "audit_identity_target"))
    }
    if (!isTRUE(values$is_number[[1]])) {
      rlang::abort(
        sprintf(paste0("identity '%s' targets a non-integer figure at %s; ",
                       "the audit recovers integer counts only"),
                identity$name, coordinate),
        class = "audit_identity_target_not_integer")
    }
    if (is.nan(values$numeric_value[[1]]) ||
        (!is.na(values$numeric_value[[1]]) &&
         (!is.finite(values$numeric_value[[1]]) ||
          values$numeric_value[[1]] %% 1 != 0))) {
      rlang::abort(
        sprintf(paste0("identity '%s' targets a non-integer figure at %s; ",
                       "the audit recovers integer counts only"),
                identity$name, coordinate),
        class = "audit_identity_target_not_integer")
    }
    # The total and every component are weighed by the same three questions,
    # with two allowances the target does not get: where the edition has no
    # twin the published dataset answers, and where the slot is entirely
    # absent from the dataset nothing answers — the datasets of a rehearsal
    # differ in shape, and a missing slot is not a coordinate question. A
    # coordinate whose slot is present but holds no row named, or holds
    # several, is refused: such a term leaves the identity inert while it
    # still counts as matched, and the withheld figure then reads
    # `not-given-back` exactly as a withheld component would. A term standing
    # blank is legal — its own edition withholds it — so the integer question
    # answers only where a number stands.
    check_term <- function(role, coord) {
      if (is.null(coord) || is.null(coord$edition)) {
        return(invisible(NULL))
      }
      term_edition <- editions[[coord$edition]]
      if (is.null(term_edition)) {
        return(invisible(NULL))
      }
      dataset <- if (is.null(term_edition$twin)) {
        term_edition$published
      } else {
        term_edition$twin
      }
      if (is.null(dataset) || is.null(dataset[[coord$table]])) {
        return(invisible(NULL))
      }
      source_name <- if (is.null(term_edition$twin)) {
        sprintf("%s's dataset", term_edition$name)
      } else {
        sprintf("%s's twin", term_edition$name)
      }
      term_values <- audit_cell_values(
        dataset, coord$table, coord$part, coord$keys,
        slot_keys, layout_columns, figure_axis_pieces)
      term_coordinate <- audit_coordinate_text(coord$table, coord$part,
                                               coord$keys)
      # A term whose row its dataset took out stands blank to the reader.
      if ((is.null(term_values) ||
           isTRUE(attr(term_values, "figure_unmatched"))) &&
          audit_index_covers(dataset$withheld, coord$table, coord$part,
                             coord$keys)) {
        audit_warn_absent_row(identity, role, coord, dataset, source_name)
        return(invisible(NULL))
      }
      if (is.null(term_values) || nrow(term_values) == 0L ||
          isTRUE(attr(term_values, "figure_unmatched"))) {
        rlang::abort(
          sprintf(paste0("identity '%s' %s %s, which no row of %s holds; a ",
                         "term that names no figure leaves the identity ",
                         "inert without saying so"),
                  identity$name, role, term_coordinate, source_name),
          class = c("audit_identity_target_no_row", "audit_identity_target"))
      }
      if (nrow(term_values) > 1L) {
        rlang::abort(
          sprintf(paste0("identity '%s' %s %s, which names %d figures of %s; ",
                         "a term names the one figure the sum reads"),
                  identity$name, role, term_coordinate, nrow(term_values),
                  source_name),
          class = c("audit_identity_target_multiple",
                    "audit_identity_target"))
      }
      if (isTRUE(term_values$is_number[[1]]) &&
          (is.nan(term_values$numeric_value[[1]]) ||
           (!is.na(term_values$numeric_value[[1]]) &&
            (!is.finite(term_values$numeric_value[[1]]) ||
             term_values$numeric_value[[1]] %% 1 != 0)))) {
        rlang::abort(
          sprintf(paste0("identity '%s' %s a non-integer figure at %s; ",
                         "the audit recovers integer counts only"),
                  identity$name, role, term_coordinate),
          class = "audit_identity_target_not_integer")
      }
      invisible(NULL)
    }
    check_term("takes its total from", identity$total)
    for (component in identity$components) {
      check_term("names as a component", component)
    }
  }
  invisible(NULL)
}

# The printed values of a coordinate of an edition: the values standing in
# its published dataset, or `NULL` when a mark of that dataset covers the
# coordinate — a reader cannot subtract a blank — or when the coordinate is
# absent, as one on a row taken out of its table is. `edition` is an element
# built by the entry or a fixture: fields
# `name`, `published`, `index`, and the audit's declarations passed alongside.
audit_printed_values <- function(edition, table, part, keys,
                                 slot_keys, layout_columns,
                                 figure_axis_pieces) {
  if (audit_index_covers(edition$index, table, part, keys,
                         ignore_keyless_removals = TRUE)) {
    return(NULL)
  }
  audit_cell_values(edition$published, table, part, keys,
                    slot_keys, layout_columns, figure_axis_pieces)
}

# The one printed value a coordinate of `editions` (a named list keyed by
# edition name) holds, for an identity's total or component. `NULL` when the
# edition, the coordinate, or a single standing value at it is missing; a
# value standing blank counts as missing — the reader cannot subtract a blank.
audit_printed_one <- function(editions, spec, slot_keys, layout_columns,
                              figure_axis_pieces) {
  edition <- editions[[spec$edition]]
  if (is.null(edition)) {
    return(NULL)
  }
  values <- audit_printed_values(edition, spec$table, spec$part, spec$keys,
                                 slot_keys, layout_columns,
                                 figure_axis_pieces)
  if (is.null(values) || nrow(values) != 1L || !values$is_number[[1]] ||
      is.na(values$numeric_value[[1]])) {
    return(NULL)
  }
  values$numeric_value[[1]]
}

# Evaluate one identity: the total minus the printed components, or `NULL`
# when the total or any component cannot be read from printed figures.
audit_identity_value <- function(identity, editions,
                                 slot_keys, layout_columns,
                                 figure_axis_pieces) {
  total <- audit_printed_one(editions, identity$total,
                             slot_keys, layout_columns, figure_axis_pieces)
  if (is.null(total)) {
    return(NULL)
  }
  components <- lapply(identity$components, function(component) {
    audit_printed_one(editions, component, slot_keys, layout_columns,
                      figure_axis_pieces)
  })
  if (any(vapply(components, is.null, logical(1)))) {
    return(NULL)
  }
  value <- total - sum(vapply(components, as.numeric, numeric(1)))
  if (is.na(value)) {
    return(NULL)
  }
  value
}

# A short text naming the printed figures an identity ran on, for the
# findings' `given_by` column.
audit_identity_text <- function(identity) {
  parts <- c(
    sprintf("%s: %s", identity$total$edition,
            audit_coordinate_text(identity$total$table,
                                  identity$total$part, identity$total$keys)),
    vapply(identity$components, function(component) {
      sprintf("%s: %s", component$edition,
              audit_coordinate_text(component$table, component$part,
                                    component$keys))
    }, character(1)))
  paste(parts, collapse = " - ")
}

# Whether each identity gives its figure where nothing is withheld that a twin
# holds, as a character vector named by identity: `holds`, `higher` or `lower`
# where it gives a figure above or below it, `no-table` where an edition of the
# run does not hold a table that the identity names, or `not-known` where a
# figure of the identity stands nowhere, since the twin withholds it as well or
# the run has no such edition. An edition without a twin is read from its
# published dataset, as `audit_recoveries()` and `audit_check_identity_targets()`
# read it, so that an identity that recovers a figure is never one that could not
# be asked. An audit that weighs no figure looks the same whether there was
# nothing to weigh or its identities no longer fit the datasets; this tells the
# two apart.
audit_identity_answers <- function(editions, identities, slot_keys,
                                   layout_columns, figure_axis_pieces) {
  fullest <- lapply(editions, function(edition) {
    if (is.null(edition$twin)) {
      return(edition)
    }
    list(name = edition$name, published = edition$twin,
         index = edition$twin$withheld)
  })
  answers <- vapply(identities, function(identity) {
    figure <- audit_printed_one(fullest, identity$target, slot_keys,
                                layout_columns, figure_axis_pieces)
    value <- audit_identity_value(identity, fullest, slot_keys, layout_columns,
                                  figure_axis_pieces)
    specs <- c(list(identity$target, identity$total), identity$components)
    lacks_table <- vapply(specs, function(spec) {
      dataset <- fullest[[spec$edition]]$published
      !is.null(dataset) && is.null(dataset[[spec$table]])
    }, logical(1))
    if (any(lacks_table)) {
      "no-table"
    } else if (is.null(figure) || is.null(value)) {
      "not-known"
    } else if (value == figure) {
      "holds"
    } else if (value > figure) {
      "higher"
    } else {
      "lower"
    }
  }, character(1))
  names(answers) <- vapply(identities, function(identity) identity$name,
                           character(1))
  answers
}

# Whether an answer of `audit_identity_answers()` is a miss that no record that
# passes the validation can cause: any of an identity that holds for all of them,
# and one on the other side than an identity names that can miss on one alone.
audit_unexpected_answers <- function(identities, answers) {
  holds <- vapply(identities, audit_identity_holds, character(1))
  unname((answers == "higher" & holds %in% c("all", "at-most")) |
           (answers == "lower" & holds %in% c("all", "at-least")))
}

# What each identity did in this run: `weighed` where it gave a value for a
# withheld figure, `not-printed` where its figure is withheld and one that it
# needs is not printed either, `nothing-withheld` where its figure is not
# withheld, and `unknown` where its edition was not audited. `unused` and
# `unknown` are what the warning `audit_identity_unused` carries.
audit_identity_use <- function(editions, identities, unused, unknown,
                               slot_keys, layout_columns, figure_axis_pieces) {
  vapply(identities, function(identity) {
    if (identity$name %in% unused) {
      "nothing-withheld"
    } else if (identity$name %in% unknown) {
      "unknown"
    } else if (is.null(audit_identity_value(
      identity, editions, slot_keys, layout_columns, figure_axis_pieces))) {
      "not-printed"
    } else {
      "weighed"
    }
  }, character(1))
}

# One row per identity for the file beside the findings: its name, the edition
# of its target, for which records it `holds`, its answer
# (`audit_identity_answers()`), whether the output tells its reader to `look` at
# it, and what it did in the run (`audit_identity_use()`). It holds no figure.
audit_identity_table <- function(identities, answers, use) {
  data.frame(
    identity = vapply(identities, function(identity) identity$name,
                      character(1)),
    edition = vapply(identities, function(identity) identity$target$edition,
                     character(1)),
    holds = vapply(identities, audit_identity_holds, character(1)),
    answer = unname(answers),
    look = audit_unexpected_answers(identities, answers) |
      unname(answers == "no-table"),
    checked = use,
    stringsAsFactors = FALSE)
}

# The editions of `edition_names` of which no identity could be asked, by the
# `identities` and their `answers`: `none`, those that no identity is for, and
# `unasked`, those that have some.
audit_unasked_editions <- function(edition_names, identities, answers) {
  targets <- vapply(identities, function(identity) identity$target$edition,
                    character(1))
  asked <- targets[!answers %in% c("not-known", "no-table")]
  list(none = setdiff(edition_names, targets),
       unasked = setdiff(intersect(edition_names, targets), asked))
}

# The words by which an identity says for which records it holds: for `all` that
# pass the validation; for `some`; or for some, and it gives `at-least` or
# `at-most` its figure for the others.
audit_holds_words <- c("all", "at-least", "at-most", "some")

audit_identity_holds <- function(identity) {
  if (is.null(identity$holds)) "all" else identity$holds
}

# What each status of a finding means to the person who reads the audit's output,
# and what they have to do.
audit_status_meanings <- function() {
  c("recovered" = paste(
      "An identity gives the figure back from printed ones.",
      "The principal investigator decides."),
    "printed-equal" = paste(
      "The same number stands printed at the same place of another report.",
      "This is usual for small numbers; nothing to do, unless something else",
      "tells a reader that the two are the same."),
    "not-given-back" = paste(
      "An identity stands for the figure and does not give it back: it gives",
      "another number, or needs a figure that is not printed either.",
      "This is usual; nothing to do."),
    "no-identity" = paste(
      "The list has no identity for the figure, so nothing was asked about it.",
      "This is usual; nothing to do."),
    "not-checked" = paste(
      "The twin withholds the figure as well, so its true value is not known",
      "here. This is usual; nothing to do."),
    "rounded" = paste(
      "The figure is published at 1 decimal on purpose.",
      "This is usual; nothing to do."),
    "no-unwithheld-twin" = paste(
      "The edition was given without its twin, so nothing was compared.",
      "Give the twin as well, and run the audit again."),
    "figure-not-in-twin" = paste(
      "The twin does not hold the place of the figure, so the two files do not",
      "fit together. Build both again."),
    "key-column-not-in-twin" = paste(
      "The twin lacks the column that finds the figure, so the two files do not",
      "fit together. Build both again."),
    "unusable-edition" = paste(
      "The edition could not be audited, for the reason given with it.",
      "Put its files right, and run the audit again."))
}

# The meanings of `statuses`, one paragraph each, as lines of at most 78
# characters.
audit_status_lines <- function(statuses = names(audit_status_meanings())) {
  meanings <- audit_status_meanings()
  meanings <- meanings[names(meanings) %in% statuses]
  strwrap(sprintf("%s: %s", names(meanings), meanings), width = 78L,
          indent = 2L, exdent = 4L)
}

# The list that the R file `path` assigns to `audit_identities`. A file without
# one, or with an empty one, is refused: its audit would check no arithmetic and
# look like one that found nothing.
audit_read_identities <- function(path) {
  env <- new.env(parent = baseenv())
  source(path, local = env)
  identities <- get0("audit_identities", envir = env, inherits = FALSE)
  if (is.list(identities)) {
    identities <- identities[!vapply(identities, is.null, logical(1))]
  }
  if (!is.list(identities) || length(identities) == 0L) {
    rlang::abort(
      sprintf(paste0("the identity file '%s' assigns no identities: it has to ",
                     "assign a list of them to `audit_identities`"), path),
      class = "audit_identity_file")
  }
  identities
}

# Whether the mark row of the credit loop stands on a row the identity's
# target names: the target's row texts must carry it, and they must be able
# to name a row at all — a slot the declarations give no key column renders
# the empty text on every row, so there credit stands only where the target
# is keyless and its own read of the slot came back with a single row's
# values.
audit_row_credited <- function(row_text, target_rows, target_keys) {
  if (!row_text %in% target_rows) {
    return(FALSE)
  }
  row_text != "" ||
    (length(target_keys) == 0L &&
     isTRUE(attr(target_rows, "target_single_row")))
}

# Whether the twin withholds the figure in row `row_number` of `truths`, the
# values `audit_cell_values()` reads from the twin at the mark `cell`: the
# figure is missing there and a mark of the twin's own index covers it, by its
# measure or piece and by all the keys of its row. A figure missing without
# such a mark is one the calculation does not have.
audit_twin_withholds <- function(twin, cell, truths, row_number) {
  if (!is.na(truths$value[[row_number]])) {
    return(FALSE)
  }
  piece <- truths$piece[[row_number]]
  measure <- truths$measure[[row_number]]
  row_keys <- attr(truths, "row_keys")
  audit_index_covers(
    twin$withheld, cell$table,
    # A scalar count's one figure bears the slot's name as its measure and
    # the engine's part `n`.
    part = if (!is.na(piece)) piece else if (measure == cell$table) "n" else
      measure,
    keys = if (is.null(row_keys)) cell$keys else row_keys[[row_number]],
    ignore_keyless_removals = TRUE)
}

# The figures of the edition's tables that stand blank in the published
# dataset, that the twin holds, and that no mark of the index covers, as cells
# in the shape of `audit_index_cells()` with the identifier 0.
audit_unmarked_blanks <- function(edition, slot_keys, layout_columns) {
  cells <- list()
  for (table in setdiff(intersect(names(edition$published),
                                  names(edition$twin)),
                        c("metadata", "withheld"))) {
    printed <- edition$published[[table]]
    truth <- edition$twin[[table]]
    if (!is.data.frame(printed) || !is.data.frame(truth)) {
      next
    }
    key_columns <- intersect(audit_slot_key(table, slot_keys), names(truth))
    index <- audit_normalize_index(edition$index)
    index <- index[index$table %in% table, , drop = FALSE]
    for (column in setdiff(names(truth), c(key_columns, layout_columns))) {
      if (!is.numeric(truth[[column]]) && !is.logical(truth[[column]])) {
        next
      }
      for (i in which(is.na(printed[[column]]) & !is.na(truth[[column]]))) {
        keys <- audit_row_keys(truth, key_columns, i)
        if (!audit_index_covers(index, table, column, keys,
                                ignore_keyless_removals = TRUE)) {
          cells[[length(cells) + 1L]] <- list(id = 0L, table = table,
                                              part = column, keys = keys)
        }
      }
    }
  }
  cells
}

# The numbers of departments and patients that `table_contributors` leaves
# blank without a mark, beside a figure of the same table that the published
# dataset withholds, and that no twin gives: either there is none, or it
# leaves them blank as well. The cells have the shape of
# `audit_unmarked_blanks()`; `in_both` says that a twin leaves the number
# blank too, which no mark of its own index says.
audit_blank_contributors <- function(edition, slot_keys) {
  table <- "table_contributors"
  printed <- edition$published[[table]]
  if (!is.data.frame(printed)) {
    return(list())
  }
  truth <- edition$twin[[table]]
  index <- audit_normalize_index(edition$index)
  marked <- setdiff(unique(index$table), table)
  key_columns <- intersect(audit_slot_key(table, slot_keys), names(printed))
  cells <- list()
  for (column in intersect(c("n_departments", "n_patients"),
                           names(printed))) {
    blank <- is.na(printed[[column]]) & printed$table %in% marked
    if (!is.null(truth)) {
      blank <- blank & is.na(truth[[column]])
    }
    for (i in which(blank)) {
      keys <- audit_row_keys(printed, key_columns, i)
      if (!audit_index_covers(index, table, column, keys)) {
        cells[[length(cells) + 1L]] <- list(
          id = 0L, table = table, part = column, keys = keys,
          in_both = !is.null(truth))
      }
    }
  }
  cells
}

#' The findings of one rehearsal run.
#'
#' @param editions A named list, one element per edition, each with fields
#'   `name`, `published` (the dataset with withholding applied), `twin` (the
#'   unwithheld dataset, which may be `NULL`), and `index` (the published
#'   dataset's withheld index).
#' @param identities The declared sum identities (see the entry's header).
#'   Each target must name a single row of its slot, which
#'   `audit_check_identity_targets()` verifies; credited by row text, a
#'   target spanning several rows would credit all of them.
#' @param slot_keys The key columns per slot; `audit_engine_declarations()`
#'   resolves them from the installed neoipcr.
#' @param layout_columns The columns a withheld row keeps.
#' @param figure_axis_pieces The figure pieces with a row per bin or grid
#'   point, which their first column names, as the engine declares them.
#' @param printed_equal Whether the printed-equal scan runs.
#' @return A data frame with one row per withheld measure: `edition`, `cell`
#'   (the withheld index's own identifier, or 0 for a figure that the
#'   published dataset leaves blank without a mark naming it), `table`,
#'   `part`, `coordinate`,
#'   `measure`, `piece`, `row`, `true_value`, `status` (`recovered`,
#'   `printed-equal`, `not-given-back`, `no-identity`, `not-checked`,
#'   `rounded`, `no-unwithheld-twin`, `figure-not-in-twin` or
#'   `key-column-not-in-twin`), `identity`,
#'   `candidate` and `given_by`. A figure `not-given-back` is one that an
#'   identity stands for and does not recover; one with `no-identity` was
#'   weighed against no arithmetic, so its status says nothing about its
#'   safety. A figure `rounded` stands in the published dataset at 1 decimal,
#'   its `candidate`, where the twin gives it in full. A figure
#'   `not-checked` is one that the twin
#'   withholds as well, so that its true value is not known here; where an
#'   identity's printed terms yield a value for it, `identity`, `candidate`
#'   and `given_by` name that arithmetic. A table or row taken out of both
#'   datasets stands as one such row without a measure. An edition
#'   whose index lost a coordinate, whose published dataset still holds a
#'   figure that it withholds, or whose twin does not match its published
#'   dataset aborts (with the class `audit_malformed_index`,
#'   `audit_withheld_figure_standing`, or `audit_twin_mismatch`)
#'   before any edition's figures are read. An identity
#'   that matched no withheld coordinate of the run is warned with the class
#'   `audit_identity_unused`; one that names a row which its table does not
#'   hold is refused by `audit_check_identity_targets()`, or, where the engine
#'   may have taken that row out, warned of with the class
#'   `audit_identity_row_absent`.
audit_recoveries <- function(editions, identities, slot_keys,
                             layout_columns, figure_axis_pieces,
                             printed_equal = TRUE) {
  identities <- identities[!vapply(identities, is.null, logical(1))]
  identities <- audit_normalize_identities(identities)
  audit_validate_identities(identities)
  # The datasets answer before the figures, as at the entry: every edition's
  # stored index is read and every twin matched before any cell is
  # enumerated and before the printed-equal scan reaches an edition's index.
  for (edition in editions) {
    tryCatch(
      audit_validate_index(edition$index),
      audit_malformed_index = function(cnd) {
        rlang::abort(
          c(sprintf("edition '%s' cannot be read", edition$name),
            conditionMessage(cnd)),
          class = "audit_malformed_index")
      })
    audit_check_edition(edition, slot_keys, layout_columns,
                        figure_axis_pieces)
  }
  findings <- list()
  matched <- character()
# The row texts each identity's target names in its own edition's twin: the
# target's coordinate read as the marks' coordinate is read, through
# `audit_cell_values()`, so a target that names its one row by a subset of
# the slot's key columns — which `audit_check_identity_targets()` accepts,
# as `withhold_cells()` does — credits that row exactly as its full key
# would, and both texts render alike because both come from the same slot.
# The row texts, not the key signatures, settle which row the mark and the
# target name: `audit_index_covers()` compares whole key signatures, which
# a partial key can never equal; the index is weighed only for its table
# and part, against the mark's own coordinate it trivially covers. A target
# is known to name one row through `audit_check_identity_targets()`, which
# reads more than one row as a refusal; these texts alone would credit every
# row of a multi-row target, so a direct caller owes that condition (see the
# `identities` parameter).
# Texts render over the declared key columns, so a slot the declarations
# give no key column shows the empty text on every row — a text that names
# no row; on such a slot credit stands only where the target is keyless and
# its own read returned a single row's values (`target_single_row`).
# The identities are validated above, so each name names one identity.
  target_row_texts <- lapply(identities, function(identity) {
    target_edition <- editions[[identity$target$edition]]
    if (is.null(target_edition$twin) ||
        is.null(target_edition$twin[[identity$target$table]])) {
      return(character())
    }
    values <- audit_cell_values(target_edition$twin, identity$target$table,
                                identity$target$part, identity$target$keys,
                                slot_keys, layout_columns,
                                figure_axis_pieces)
    if (is.null(values) || nrow(values) == 0L ||
        isTRUE(attr(values, "figure_unmatched"))) {
      character()
    } else {
      texts <- unique(values$key_row)
      attr(texts, "target_single_row") <- nrow(values) == 1L
      texts
    }
  })
  names(target_row_texts) <- vapply(identities, function(identity) {
    identity$name
  }, character(1))
  for (edition in editions) {
    cells <- c(audit_index_cells(edition$index),
               audit_unmarked_blanks(edition, slot_keys, layout_columns),
               audit_blank_contributors(edition, slot_keys))
    for (cell in cells) {
      if (is.null(edition$twin)) {
        findings[[length(findings) + 1L]] <- audit_finding_row(
          edition, cell, piece = NA_character_, measure = NA_character_,
          row = NA_character_, true_value = NA_real_,
          status = "no-unwithheld-twin", identity = NA_character_,
          candidate = NA_real_, given_by = NA_character_)
        next
      }
      truths <- audit_cell_values(edition$twin, cell$table, cell$part,
                                  cell$keys, slot_keys, layout_columns,
                                  figure_axis_pieces)
      if (is.null(truths)) {
        # The twin holds no such row either: where its own index says that it
        # withholds it, the table or row was taken out of both datasets.
        if (audit_index_covers(edition$twin$withheld, cell$table, cell$part,
                               cell$keys)) {
          findings[[length(findings) + 1L]] <- audit_finding_row(
            edition, cell, piece = NA_character_, measure = NA_character_,
            row = NA_character_, true_value = NA_real_,
            status = "not-checked", identity = NA_character_,
            candidate = NA_real_, given_by = NA_character_)
        }
        next
      }
      if (isTRUE(attr(truths, "table_key_column_missing"))) {
        findings[[length(findings) + 1L]] <- audit_finding_row(
          edition, cell, piece = NA_character_, measure = NA_character_,
          row = NA_character_, true_value = NA_real_,
          status = "key-column-not-in-twin", identity = NA_character_,
          candidate = NA_real_, given_by = NA_character_)
        next
      }
      if (isTRUE(attr(truths, "figure_unmatched"))) {
        findings[[length(findings) + 1L]] <- audit_finding_row(
          edition, cell, piece = NA_character_, measure = NA_character_,
          row = NA_character_, true_value = NA_real_,
          status = "figure-not-in-twin", identity = NA_character_,
          candidate = NA_real_, given_by = NA_character_)
        next
      }
      for (row_number in seq_len(nrow(truths))) {
        # ReportInterpolationHygiene.Tests.ps1 reads this file with a static
        # reader that walks a loop body once for every path the code can
        # take and merges what each path leaves for a variable, every time.
        # A status string this loop reassigned would come out of those
        # merges holding every alternative it ever held, over and over, and
        # the merge would grow without bound; so no status this loop can
        # report stands in any variable the loop reassigns: the
        # strings reach `status` through its single assignment below.
        identity_name <- NA_character_
        candidate <- NA_real_
        given_by <- NA_character_
        not_checked <- isTRUE(cell$in_both) ||
          audit_twin_withholds(edition$twin, cell, truths, row_number)
        # An identity reaches this measure when it stands for this edition —
        # the edition its target names, so another edition's withheld cell is
        # never credited to it — when this very row is a row its target names
        # (a keyless mark covers its slot's every row, but an identity still
        # stands for the rows its target reads, whether its target names them
        # by all the slot's key columns or by a subset that locates them),
        # when the mark covers the identity's target coordinate, and when the
        # identity stands for this measure: either its target names no part
        # (so every measure under the target), or it names exactly the
        # measure this row holds, or — for a figure bin — the piece this
        # row's bin stands in. A scalar
        # slot's two part spellings, `""` and `"n"`, name the one figure that
        # `withhold_cells()` in neoipcr's R/calc-api.R accepts for it, so the
        # coverage question asks both where the slot is a
        # scalar; the engine's own matcher, mirrored by `audit_index_covers`,
        # keeps telling them apart. An identity may name either spelling for
        # a scalar's cell — and no other part: a third name stands for no
        # figure of the slot, and such an identity stays unused.
        scalar_slot <- is.numeric(edition$twin[[cell$table]]) &&
          length(edition$twin[[cell$table]]) == 1L
        matched_here <- identities[vapply(identities, function(identity) {
          identical(identity$target$edition, edition$name) &&
            audit_row_credited(truths$key_row[[row_number]],
                               target_row_texts[[identity$name]],
                               identity$target$keys) &&
            (if (scalar_slot) {
               identity$target$part %in% c("", "n") &&
                 (audit_index_covers(
                    audit_mark_index(cell), identity$target$table, "",
                    cell$keys) ||
                    audit_index_covers(
                      audit_mark_index(cell), identity$target$table, "n",
                      cell$keys))
             } else {
               audit_index_covers(
                 audit_mark_index(cell), identity$target$table,
                 identity$target$part, cell$keys)
             }) &&
            audit_identity_for_measure(
              identity, truths$measure[[row_number]],
              truths$piece[[row_number]],
              part = if (scalar_slot) "" else identity$target$part)
        }, logical(1))]
        for (identity in matched_here) {
          matched[[length(matched) + 1L]] <- identity$name
        }
        recovered_by <- NULL
        for (identity in matched_here) {
          value <- audit_identity_value(identity, editions,
                                        slot_keys, layout_columns,
                                        figure_axis_pieces)
          if (is.null(value)) {
            next
          }
          if (not_checked) {
            # No true value weighs this one, so the first arithmetic that
            # yields a value names it.
            identity_name <- identity$name
            candidate <- value
            given_by <- audit_identity_text(identity)
            break
          }
          if (is.na(candidate)) {
            candidate <- value
          }
          true_value <- truths$numeric_value[[row_number]]
          if (!is.na(true_value) && value == true_value) {
            identity_name <- identity$name
            candidate <- value
            given_by <- audit_identity_text(identity)
            recovered_by <- identity
            break
          }
        }
        if (is.null(recovered_by) && !not_checked && printed_equal) {
          given_by <- audit_printed_equal_against(
            editions, edition, cell, truths$piece[[row_number]],
            truths$measure[[row_number]],
            truths$numeric_value[[row_number]], truths$row[[row_number]],
            slot_keys, layout_columns, figure_axis_pieces)
        }
        status <- if (not_checked) {
          "not-checked"
        } else if (!is.null(recovered_by)) {
          "recovered"
        } else if (!is.na(given_by)) {
          "printed-equal"
        } else if (length(matched_here) == 0L) {
          "no-identity"
        } else {
          "not-given-back"
        }
        findings[[length(findings) + 1L]] <- audit_finding_row(
          edition, cell, piece = truths$piece[[row_number]],
          measure = truths$measure[[row_number]],
          row = truths$row[[row_number]],
          true_value = truths$numeric_value[[row_number]],
          status = status, identity = identity_name,
          candidate = candidate, given_by = given_by)
      }
    }
    for (i in which(!is.null(edition$twin) &
                    audit_rounded_usage_rows(edition$published,
                                             edition$twin))) {
      truth <- edition$twin[[audit_usage_table]]
      cell <- list(id = 0L, table = audit_usage_table, part = "pooled",
                   keys = audit_row_keys(truth, "factor", i))
      findings[[length(findings) + 1L]] <- audit_finding_row(
        edition, cell, piece = NA_character_, measure = "pooled",
        row = audit_keys_text(cell$keys), true_value = truth$pooled[[i]],
        status = "rounded", identity = NA_character_,
        candidate = edition$published[[audit_usage_table]]$pooled[[i]],
        given_by = NA_character_)
    }
  }
  unused <- setdiff(vapply(identities, function(identity) {
    identity$name
  }, character(1)), unique(matched))
  if (length(unused) > 0L) {
    # Of an edition that is not here, or has no twin, nothing was compared.
    audited <- names(Filter(function(edition) !is.null(edition$twin), editions))
    targets <- vapply(identities, function(identity) identity$target$edition,
                      character(1))
    names_given <- vapply(identities, function(identity) identity$name,
                          character(1))
    unknown <- intersect(unused, names_given[!targets %in% audited])
    unused <- setdiff(unused, unknown)
    texts <- audit_unused_texts(unused, unknown, length(identities))
    rlang::warn(paste(texts, collapse = "; "),
                class = "audit_identity_unused",
                unused = unused, unknown = unknown, texts = texts)
  }
  if (length(findings) == 0L) {
    return(audit_empty_findings())
  }
  out <- do.call(rbind, findings)
  rownames(out) <- NULL
  out
}

# What the audit says of the identities, of `total`, that checked nothing, a text
# for each group that has any, named by the group: `unused` names those whose
# edition was audited and does not withhold their figure, `unknown` those whose
# edition was not. Most identities of a run are among the first, so more than 10
# are counted and not named.
audit_unused_texts <- function(unused, unknown, total) {
  say <- function(names_given, reason) {
    if (length(names_given) == 0L) {
      return(character())
    }
    sprintf("%d of the %d identities checked nothing%s%s",
            length(names_given), total, reason,
            if (length(names_given) <= 10L) {
              paste0(": ", paste(names_given, collapse = ", "))
            } else {
              ""
            })
  }
  unlist(list(
    unused = say(unused, ", since the run withholds no figure of theirs"),
    unknown = say(unknown,
                  paste0(", and whether their figure is withheld is unknown, ",
                         "since their edition has no twin, could not be read, ",
                         "or was not supplied"))))
}

# The mark of one cell as a one-cell index, so coverage can be asked of it.
audit_mark_index <- function(cell) {
  data.frame(
    cell = cell$id,
    table = cell$table,
    part = cell$part,
    key_column = if (length(cell$keys) == 0L) NA_character_
                 else names(cell$keys),
    key_value = if (length(cell$keys) == 0L) NA_character_
                else unname(cell$keys),
    stringsAsFactors = FALSE)
}

# Whether an identity stands for the figure piece's bin measure: its target
# names no part (then every measure and piece under the target), exactly this
# measure, or — for a case-mix bin — exactly the piece this row stands in.
# `part` overrides the target's own spelling where the caller has settled it
# — a scalar slot's part, for which the engine writes either `""` or `"n"`
# for the one figure.
audit_identity_for_measure <- function(identity, measure,
                                       piece = NA_character_,
                                       part = identity$target$part) {
  part == "" || part == measure ||
    (!is.na(piece) && part == piece)
}

audit_finding_row <- function(edition, cell, piece, measure, row,
                              true_value, status, identity, candidate,
                              given_by) {
  data.frame(
    edition = edition$name,
    cell = cell$id,
    table = cell$table,
    part = cell$part,
    coordinate = audit_coordinate_text(cell$table, cell$part, cell$keys),
    measure = measure,
    piece = piece,
    row = row,
    true_value = true_value,
    status = status,
    identity = identity,
    candidate = candidate,
    given_by = given_by,
    stringsAsFactors = FALSE)
}

audit_empty_findings <- function() {
  data.frame(edition = character(), cell = integer(),
             table = character(), part = character(),
             coordinate = character(), measure = character(),
             piece = character(),
             row = character(), true_value = numeric(),
             status = character(), identity = character(),
             candidate = numeric(), given_by = character(),
             stringsAsFactors = FALSE)
}

# The first other edition printing this very coordinate's very measure of
# this very piece and row at the withheld figure's value, named in the
# findings' `given_by` text, or `NA`. The name carries the coordinate as the
# mark stored it — the part the mark named, or the piece the withheld figure
# stands in where the mark named none — so the line points at the figure a
# reader saw printed, not at a measure path composed over it. A logical
# column holds marks and no figures, and gives `NA`.
audit_printed_equal_against <- function(editions, edition, cell, piece,
                                        measure, true_value, row_text,
                                        slot_keys, layout_columns,
                                        figure_axis_pieces) {
  held <- edition$twin[[cell$table]]
  if (!is.na(piece)) {
    held <- held[[piece]]
  }
  if (is.na(true_value) ||
      (is.data.frame(held) && is.logical(held[[measure]]))) {
    return(NA_character_)
  }
  for (other in editions) {
    if (identical(other$name, edition$name)) {
      next
    }
    printed <- audit_printed_values(other, cell$table, cell$part, cell$keys,
                                    slot_keys, layout_columns,
                                    figure_axis_pieces)
    if (is.null(printed)) {
      next
    }
    here <- printed$measure == measure & printed$row == row_text &
      (is.na(piece) | is.na(printed$piece) | printed$piece == piece)
    if (any(here & !is.na(printed$numeric_value) &
            printed$numeric_value == true_value)) {
      given_part <- if (cell$part != "") cell$part else
        (if (!is.na(piece)) piece else "")
      coordinate <- audit_coordinate_text(cell$table, given_part, cell$keys)
      # A keyless mark spans its slot's rows, and the engine records a
      # figure mark keyless; the citation then names the matched row by its
      # key, so it still points at the one printed figure.
      matched <- which(here & !is.na(printed$numeric_value) &
                       printed$numeric_value == true_value)[[1]]
      row_key <- printed$key_row[[matched]]
      if (length(cell$keys) == 0L && !is.na(row_key) && row_key != "") {
        coordinate <- paste0(coordinate, "[", row_key, "]")
      }
      return(sprintf("%s: %s", other$name, coordinate))
    }
  }
  NA_character_
}

# The findings as a CSV written LF, UTF-8 without a byte-order mark. Each
# column is formatted on its own: a numeric column goes out at 17 significant
# digits, the fewest that reproduce an R double exactly, so a value the
# rehearsal reads back equals what the audit computed. Row-wise formatting
# would first coerce the row to one common text with the shared
# 7-significant-digit default, which silently rounds the computed figures.
audit_write_csv <- function(findings, path) {
  escape <- function(value) {
    value <- ifelse(is.na(value), "", as.character(value))
    ifelse(grepl("[,\"\n]", value),
           paste0("\"", gsub("\"", "\"\"", value), "\""), value)
  }
  format_column <- function(column) {
    if (is.numeric(column)) {
      # 17 significant digits are the fewest that always reproduce an R
      # double; the shortest text would round a value like 0.1 + 0.2 to
      # "0.3", which parses back as a different double.
      vapply(column, function(value) {
        if (is.na(value)) "" else sprintf("%.17g", value)
      }, character(1))
    } else {
      escape(column)
    }
  }
  columns <- lapply(findings, format_column)
  header <- paste(colnames(findings), collapse = ",")
  rows <- vapply(seq_len(nrow(findings)), function(row_number) {
    paste(vapply(columns, function(column) column[[row_number]],
                 character(1)),
          collapse = ",")
  }, character(1))
  audit_write_lines_lf(c(header, unname(rows)), path)
}

audit_write_lines_lf <- function(lines, path) {
  text <- paste0(paste(lines, collapse = "\n"), "\n")
  con <- file(path, open = "wb")
  on.exit(close(con), add = TRUE)
  writeBin(charToRaw(enc2utf8(text)), con)
  invisible(path)
}

# The engine's own declarations, read from the installed neoipcr: the key
# columns each slot is withheld by, the columns a withheld row keeps, and the
# figure pieces with a row per bin or grid point, which the withholding takes
# out and which their first column names. The
# names are the engine's private lists; the audit's suite pins them and the
# behaviour read here against the engine, so a drift in neoipcr turns the
# audit's own suite red with this resolver instead of leaving the audit
# reading a stale map.
audit_engine_declarations <- function() {
  if (!requireNamespace("neoipcr", quietly = TRUE)) {
    rlang::abort(
      paste0("the audit reads the slot key columns, kept layout columns and ",
             "figure axis pieces from the installed neoipcr; install it or ",
             "pass slot_keys, layout_columns and figure_axis_pieces ",
             "explicitly"))
  }
  namespace <- asNamespace("neoipcr")
  list(
    slot_keys = get(".withheld_key_columns", envir = namespace),
    layout_columns = get(".withheld_row_layout_columns", envir = namespace),
    figure_axis_pieces = get(".withheld_figure_point_pieces",
                             envir = namespace))
}

# --- The entry's argument parsing -----------------------------------------------

# The `--edition` arguments collected as they stand, and the rest of the
# command line for the other options: a trailing `--edition` names no spec to
# collect and is refused here, before any option or file is read. The shared
# `parse_args()` accepts `--long=value`, so the glued form is collected too:
# left to `parse_args()`, the option would stand unused, the edition silently
# out of the audit, and a partial audit would read as a clean one.
audit_split_edition_args <- function(args) {
  editions <- character()
  rest <- character()
  i <- 1L
  while (i <= length(args)) {
    if (args[[i]] == "--edition") {
      if (i == length(args)) {
        rlang::abort(
          paste0("--edition expects <name>=<published.json>[,<twin.json>]; ",
                 "the option was given last and names no dataset"),
          class = "audit_edition_argument")
      }
      editions <- c(editions, args[[i + 1L]])
      i <- i + 2L
    } else if (startsWith(args[[i]], "--edition=")) {
      spec <- substring(args[[i]], nchar("--edition=") + 1L)
      if (!nzchar(spec)) {
        rlang::abort(
          paste0("--edition expects <name>=<published.json>[,<twin.json>]; ",
                 "the glued option names no spec"),
          class = "audit_edition_argument")
      }
      editions <- c(editions, spec)
      i <- i + 1L
    } else {
      rest <- c(rest, args[[i]])
      i <- i + 1L
    }
  }
  list(editions = editions, rest = rest)
}

# One `--edition` spec as its name and the paths of its published dataset and
# (where given) its twin. The form binds the separators: the first equals
# splits the name from the paths, and the first comma after it the published
# path from the twin path — so a published path carries no comma, while a
# twin path keeps any it holds. A name or published path missing, or a comma
# standing with no path on one side of it, is refused.
audit_parse_edition_spec <- function(spec) {
  refuse <- function(why) {
    rlang::abort(
      sprintf(paste0("--edition expects <name>=<published.json>",
                     "[,<twin.json>]; '%s' is refused: %s"), spec, why),
      class = "audit_edition_argument")
  }
  equals <- regexpr("=", spec, fixed = TRUE)
  if (equals < 2L) {
    refuse("it names no edition before the '='")
  }
  name <- substr(spec, 1L, equals - 1L)
  paths <- substr(spec, equals + 1L, nchar(spec))
  comma <- regexpr(",", paths, fixed = TRUE)
  if (comma < 0L) {
    published <- paths
    twin <- NULL
  } else {
    published <- substr(paths, 1L, comma - 1L)
    twin <- substr(paths, comma + 1L, nchar(paths))
    if (!nzchar(twin)) {
      refuse("its ',' names no twin path")
    }
  }
  if (!nzchar(published)) {
    refuse("it names no published dataset")
  }
  list(name = name, published = published, twin = twin)
}

# Refuse edition names given twice: a second `--edition` under a name already
# taken would silently replace that edition's dataset, so the audit refuses
# the duplicate instead.
audit_check_edition_names <- function(edition_names) {
  duplicated_names <- unique(edition_names[duplicated(edition_names)])
  if (length(duplicated_names) > 0L) {
    rlang::abort(
      sprintf("duplicate --edition name(s): %s",
              paste(duplicated_names, collapse = ", ")),
      class = "audit_duplicate_edition")
  }
  invisible(NULL)
}
