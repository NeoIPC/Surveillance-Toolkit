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
# A withheld figure is given back exactly when arithmetic a reader can perform
# on printed figures yields its true value. The reader's arithmetic is
# declared, never guessed: each identity names a total coordinate, the
# component coordinates that must stand printed, and the single target figure
# the sum recovers. A component no edition prints leaves the identity inert
# for that check — the reader cannot subtract a blank either. Exactness is
# exact: the identities recover integer counts, compared with `==` on the
# values as the datasets hold them; a logical measure reads as 1 and 0; and an
# identity whose target holds a non-integer, names no figure, or names several
# in a twin that holds the coordinate is refused, since no subtraction of
# printed figures reproduces a quotient exactly. An identity that matched no
# withheld coordinate of the run is warned, so a silent inert identity is
# indistinguishable from none. Separately, the scan lists a withheld figure
# equal to another edition's figure at the same coordinate under its own
# status, since that coincidence is what a rest of zero silently turns into an
# exact recovery; the scan matches piece by piece and bin by bin, so a figure
# of another piece never answers for the withheld one.
#
# The index, the coverage rule and the blankable columns follow neoipcr's
# withholding: the index columns `cell`, `table`, `part`, `key_column` and
# `key_value`, one row per key column of a keyed cell; an index that lost a
# coordinate is refused wherever the engine's own reader refuses it, at the
# sites that enumerate the cells or run the audit, while coverage keeps the
# engine's rule of answering nothing from a row whose part is missing; a mark
# answering a query when it names no part the query does not (an empty part
# answers every part of its row) and its key pairs, taken over the cell's
# whole index, are a subset of the query's — a set test, order-free, signed in
# the engine's length-prefixed form, with an unrecorded key value matching only
# an unrecorded one; and a withheld row keeping its key, layout and axis
# columns while every other column goes blank whatever its type, a part naming
# only a numeric measure. A case-mix figure is compared bin by bin: a mark
# names its piece (or every piece when it names none) and its bins, the piece's
# first column is the kept axis of an axis piece while its other columns go
# blank, and a bin the twin does not hold is reported under its own status
# rather than skipped. The findings name each withheld figure by the index's
# own cell identifier and, for a figure piece, its piece. The key, layout and
# axis-piece declarations are passed in, never copied: the entry resolves them
# from the installed neoipcr's own lists, and `test-audit-engine-pins.R` pins
# those names and the behaviour read here against the engine, so engine drift
# turns the audit's own suite red instead of letting it audit a stale map.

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
# (`.withheld_index_cells()` at the pin, `R/calc-api.R:2871-2879`), so the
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
# with the columns and types `withheld_index()` writes
# (`R/calc-api.R:2529-2537` at the pin). The engine's own is a tibble and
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
# blank: `part` names one numeric measure of `slot`, as the engine's part
# selection takes only a numeric column; an empty part names every column that
# is neither a key column nor a kept layout column nor the axis of an axis
# piece, whatever its type. `piece` names the figure piece a row of `slot`
# stands in, empty for a table or count.
audit_blankable_columns <- function(slot, part = "", slot_keys = character(),
                                    layout_columns = character(),
                                    piece = "",
                                    figure_axis_pieces = character()) {
  if (!is.null(part) && part != "") {
    return(if (part %in% names(slot) && is.numeric(slot[[part]]))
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
# does not, and its key pairs — taken over all the cell's index rows — are a
# subset of the query's. The answers follow the engine's order
# (`withheld_is_withheld()`, `R/calc-api.R:2588-2619` at the pin): an index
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
# missing ones (2596 at the pin), keys a cell on its first held row and
# skips it whole when that row lost the `part`, and lets a held row with a
# missing `table` still contribute its key pairs. Through the pipeline such
# rows never reach coverage: the sites that read a stored index refuse them
# (see `audit_validate_index()`), and `withheld_mark()` replicates one part
# over a cell's rows. A non-empty index that is no data frame is a shape only a
# direct call can hand coverage, and is refused with the reading sites' class.
audit_index_covers <- function(index, table, part, keys) {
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
    if (first$part[[1]] != "" && first$part[[1]] != part) {
      next
    }
    mark <- audit_key_signature(index$key_column[rows], index$key_value[rows])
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

# The values a case-mix figure slot `slot` holds at (`part`, `keys`), bin by
# bin: a data frame with columns `piece`, `measure`, `row`, `value`,
# `is_number` and `numeric_value`, one row per held bin row and blankable
# column; the `row` is the kept axis column's value of an axis piece and empty
# otherwise. The attribute `figure_unmatched` is `TRUE` when no part the
# coordinate names is held with a matching bin row — the mark's coordinate is
# not in this dataset.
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
    if (!any(rows) || length(columns) == 0L) {
      next
    }
    unmatched <- FALSE
    selected <- piece[rows, , drop = FALSE]
    axis <- piece_name %in% figure_axis_pieces && ncol(piece) > 0L
    row_text <- if (axis) as.character(selected[[1]]) else rep("", nrow(selected))
    for (column in columns) {
      measures <- audit_column_measures(selected[[column]])
      parts[[length(parts) + 1L]] <- data.frame(
        piece = piece_name,
        measure = column,
        row = row_text,
        value = as.character(selected[[column]]),
        is_number = measures$is_number,
        numeric_value = measures$numeric_value,
        stringsAsFactors = FALSE)
    }
  }
  values <- if (length(parts) == 0L) {
    data.frame(piece = character(), measure = character(),
               row = character(), value = character(),
               is_number = logical(), numeric_value = numeric(),
               stringsAsFactors = FALSE)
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
# columns `piece`, `measure`, `row`, `value`, `is_number` and `numeric_value`
# for a table slot (the rows the keys name, the blankable columns of the
# part; `piece` empty), the same shape per held bin for a case-mix figure
# (see `audit_figure_cell_values()`), a named-list slot giving one value per
# named part, and a scalar giving its one value. `NULL` when the slot, row or
# column is absent.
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
    if (length(keys) > 0L && !all(names(keys) %in% names(slot))) {
      return(NULL)
    }
    rows <- audit_row_match(slot, keys)
    columns <- audit_blankable_columns(
      slot, part, audit_slot_key(table, slot_keys), layout_columns)
    if (!any(rows) || length(columns) == 0L) {
      return(NULL)
    }
    selected <- slot[rows, , drop = FALSE]
    row_keys <- vapply(seq_len(nrow(selected)), function(i) {
      audit_keys_text(selected[i, audit_slot_key(table, slot_keys),
                              drop = FALSE])
    }, character(1))
    out <- do.call(rbind, lapply(columns, function(column) {
      measures <- audit_column_measures(selected[[column]])
      data.frame(
        piece = NA_character_,
        measure = column,
        row = row_keys,
        value = as.character(selected[[column]]),
        is_number = measures$is_number,
        numeric_value = measures$numeric_value,
        stringsAsFactors = FALSE)
    }))
    rownames(out) <- NULL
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
               row = "",
               value = vapply(values, as.character, character(1)),
               is_number = TRUE,
               numeric_value = vapply(values, as.numeric, numeric(1)),
               stringsAsFactors = FALSE)
  } else if (is.numeric(slot) && length(slot) == 1L) {
    if (part != "" && part != "n") {
      return(NULL)
    }
    data.frame(piece = NA_character_, measure = table, row = "",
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
  paste0(names(keys), "=",
         vapply(unname(keys), function(k) if (is.na(k)) "NA" else
                as.character(k), character(1)),
         collapse = ",")
}

# --- The twin pairing guard ---------------------------------------------------

# The places where a published dataset disagrees with the unwithheld twin
# claimed for the same calculation: a `metadata$dataset_options` difference
# (different options, different calculation), a slot one side lacks, a slot
# of a different shape, or a figure printed in the published dataset the twin
# does not hold at the same value. A published blank proves nothing about the
# twin — it may be the withholding's own — so only printed figures carry the
# comparison. Returns a character vector of readable mismatch descriptions,
# empty when the pair agrees.
audit_twin_mismatches <- function(published, twin) {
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
    mismatches <- c(mismatches,
                    audit_value_mismatches(published[[name]], twin[[name]],
                                           name))
  }
  mismatches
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
    c(identity$total$edition,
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

# A coordinate's keys in the shapes the engine's `.withheld_keys()` takes
# (`R/calc-api.R:2661-2679` at the pin): a factor by its label, which is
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
# twice is refused as the engine's `.withheld_key_names()` refuses it
# (`R/calc-api.R:2648-2651` at the pin), since a name given twice locates no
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
# answer in the engine's order (`.withheld_keys()`, `R/calc-api.R:2661-2679`
# at the pin): the name checks first — the unnamed one before the repeated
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
# table for each coordinate, a part and character keys that locate one, and an
# edition for everything but the target. The identities are the reader's
# arithmetic as written down; one that cannot name its figure checks nothing.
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
    for (spec in c(list(identity$total), identity$components)) {
      if (!is.character(spec$edition) || length(spec$edition) != 1L ||
          is.na(spec$edition) || !nzchar(spec$edition)) {
        refuse(identity, "a read names no edition")
      }
    }
    if (!is.list(identity$components)) {
      refuse(identity, "its components are not a list")
    }
  }
  invisible(NULL)
}

# Refuse an identity whose target is no figure the audit can compare: one
# that holds a non-integer (no subtraction of printed figures reproduces a
# quotient exactly), or that names no row or several rows in a twin that
# holds the coordinate. The target is read from every edition's twin that
# holds the coordinate, not only the first: an identity is one equation, and
# a figure that is an integer in one edition and a quotient in another is a
# quotient.
audit_check_identity_targets <- function(editions, identities, slot_keys,
                                         layout_columns,
                                         figure_axis_pieces) {
  for (identity in identities) {
    for (edition in editions) {
      if (is.null(edition$twin) || is.null(edition$twin[[identity$target$table]])) {
        next
      }
      values <- audit_cell_values(
        edition$twin, identity$target$table, identity$target$part,
        identity$target$keys, slot_keys, layout_columns,
        figure_axis_pieces)
      coordinate <- audit_coordinate_text(identity$target$table,
                                          identity$target$part,
                                          identity$target$keys)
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
      if (is.na(values$numeric_value[[1]])) {
        next
      }
      if (values$numeric_value[[1]] %% 1 != 0) {
        rlang::abort(
          sprintf(paste0("identity '%s' targets a non-integer figure at %s; ",
                         "the audit recovers integer counts only"),
                  identity$name, coordinate),
          class = "audit_identity_target_not_integer")
      }
    }
  }
  invisible(NULL)
}

# The printed values of a coordinate of an edition: the values standing in
# its published dataset, or `NULL` when a mark of that dataset covers the
# coordinate — a reader cannot subtract a blank — or when the coordinate is
# absent. `edition` is an element built by the entry or a fixture: fields
# `name`, `published`, `index`, and the audit's declarations passed alongside.
audit_printed_values <- function(edition, table, part, keys,
                                 slot_keys, layout_columns,
                                 figure_axis_pieces) {
  if (audit_index_covers(edition$index, table, part, keys)) {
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
audit_identity_text <- function(identity, editions,
                                slot_keys, layout_columns) {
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

# The findings of one rehearsal run.
#
# @param editions A named list, one element per edition, each with fields
#   `name`, `published` (the dataset with withholding applied), `twin` (the
#   unwithheld dataset, which may be `NULL`), and `index` (the published
#   dataset's withheld index).
# @param identities The declared sum identities (see the entry's header).
# @param slot_keys The key columns per slot; `audit_engine_declarations()`
#   resolves them from the installed neoipcr.
# @param layout_columns The columns a withheld row keeps.
# @param figure_axis_pieces The figure pieces whose first column is the kept
#   axis, as the engine declares them.
# @param printed_equal Whether the printed-equal scan runs.
# @returns A data frame with one row per withheld measure: `edition`, `cell`
#   (the withheld index's own identifier), `table`, `part`, `coordinate`,
#   `measure`, `piece`, `row`, `true_value`, `status` (`recovered`,
#   `printed-equal`, `not-given-back`, `no-unwithheld-twin` or
#   `figure-not-in-twin`), `identity`, `candidate` and `given_by`. An edition
#   whose index lost a coordinate, or whose twin does not match its published
#   dataset, aborts (with the class `audit_malformed_index` or
#   `audit_twin_mismatch`) before any edition's figures are read. An identity
#   that matched no withheld coordinate of the run is warned with the class
#   `audit_identity_unused`.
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
    if (!is.null(edition$twin)) {
      mismatches <- audit_twin_mismatches(edition$published, edition$twin)
      if (length(mismatches) > 0L) {
        audit_abort_twin_mismatch(edition, mismatches)
      }
    }
  }
  findings <- list()
  matched <- character()
  for (edition in editions) {
    cells <- audit_index_cells(edition$index)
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
        status <- "not-given-back"
        identity_name <- NA_character_
        candidate <- NA_real_
        given_by <- NA_character_
        # An identity reaches this measure when the mark covers the identity's
        # target coordinate and the identity stands for this measure: either
        # its target names no part (so every measure under the target), or it
        # names exactly the measure this row holds, or — for a figure bin — the
        # piece this row's bin stands in.
        matched_here <- identities[vapply(identities, function(identity) {
          audit_index_covers(
            audit_mark_index(cell), identity$target$table,
            identity$target$part, identity$target$keys) &&
            audit_identity_for_measure(
              identity, truths$measure[[row_number]],
              truths$piece[[row_number]])
        }, logical(1))]
        matched <- c(matched, vapply(matched_here, function(identity) {
          identity$name
        }, character(1)))
        for (identity in matched_here) {
          value <- audit_identity_value(identity, editions,
                                        slot_keys, layout_columns,
                                        figure_axis_pieces)
          if (is.null(value)) {
            next
          }
          if (is.na(candidate)) {
            candidate <- value
          }
          true_value <- truths$numeric_value[[row_number]]
          if (!is.na(true_value) && value == true_value) {
            status <- "recovered"
            identity_name <- identity$name
            candidate <- value
            given_by <- audit_identity_text(identity, editions,
                                            slot_keys, layout_columns)
            break
          }
        }
        if (status != "recovered" && printed_equal) {
          given_by <- audit_printed_equal_against(
            editions, edition, cell, truths$piece[[row_number]],
            truths$measure[[row_number]],
            truths$numeric_value[[row_number]], truths$row[[row_number]],
            slot_keys, layout_columns, figure_axis_pieces)
          if (!is.na(given_by)) {
            status <- "printed-equal"
          }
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
  }
  unused <- setdiff(vapply(identities, function(identity) {
    identity$name
  }, character(1)), unique(matched))
  if (length(unused) > 0L) {
    rlang::warn(
      sprintf(paste0("identities matched no withheld coordinate of the run ",
                     "and checked nothing: %s"),
              paste(unused, collapse = ", ")),
      class = "audit_identity_unused")
  }
  if (length(findings) == 0L) {
    return(audit_empty_findings())
  }
  out <- do.call(rbind, findings)
  rownames(out) <- NULL
  out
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
audit_identity_for_measure <- function(identity, measure,
                                       piece = NA_character_) {
  identity$target$part == "" || identity$target$part == measure ||
    (!is.na(piece) && identity$target$part == piece)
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
# reader saw printed, not at a measure path composed over it.
audit_printed_equal_against <- function(editions, edition, cell, piece,
                                        measure, true_value, row_text,
                                        slot_keys, layout_columns,
                                        figure_axis_pieces) {
  if (is.na(true_value)) {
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
      return(sprintf("%s: %s", other$name,
                     audit_coordinate_text(cell$table, given_part,
                                           cell$keys)))
    }
  }
  NA_character_
}

# Counts of each status per edition, the numbers the rehearsal record cites.
audit_summary <- function(findings) {
  if (nrow(findings) == 0L) {
    return(data.frame(edition = character(), status = character(),
                      count = integer(), stringsAsFactors = FALSE))
  }
  grouped <- aggregate(list(count = findings$cell),
                       list(edition = findings$edition,
                            status = findings$status),
                       FUN = length)
  rownames(grouped) <- NULL
  grouped
}

# The findings as a CSV written LF, UTF-8 without a byte-order mark.
audit_write_csv <- function(findings, path) {
  escape <- function(value) {
    value <- ifelse(is.na(value), "", as.character(value))
    ifelse(grepl("[,\"\n]", value),
           paste0("\"", gsub("\"", "\"\"", value), "\""), value)
  }
  header <- paste(colnames(findings), collapse = ",")
  rows <- apply(findings, 1, function(r) paste(vapply(
    r, escape, character(1)), collapse = ","))
  audit_write_lines_lf(c(header, as.character(rows)), path)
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
# figure pieces whose first column the withholding keeps as the bin axis. The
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
    figure_axis_pieces = get(".withheld_figure_axis_pieces",
                             envir = namespace))
}

# --- The entry's argument parsing -----------------------------------------------

# The `--edition` arguments collected as they stand, and the rest of the
# command line for the other options: a trailing `--edition` names no spec to
# collect and is refused here, before any option or file is read.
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
