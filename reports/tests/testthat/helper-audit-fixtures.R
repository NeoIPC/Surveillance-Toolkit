# Fixture builders shared by the audit's test files. They provision datasets
# in the shape neoipcr's withholding leaves behind at the commit that
# reports/tests/fixtures/neoipcr-commit names: the withheld index of `cell`,
# `table`, `part`, `key_column`, `key_value` with one row per key column of a
# keyed cell; summary counts as one-row tibbles holding `total`, and the
# infections-by-type table keyed `inf_type` with its count column of that name
# (`calculate_reference_data()` in neoipcr's R/calc-api.R), each with the mean
# and the quartiles beside it that a dataset of an earlier release holds, so
# that one mark reaches several measures; scalar counts for the scalar slots;
# case-mix figures as the four pieces of density, frequency,
# location_parameters and
# scale, the first column of a density or frequency piece its x values
# (`get_birthweight_figure_data()` and `get_gestational_age_figure_data()` in
# neoipcr's R/calc-tables.R). Publishing runs each mark
# through `neoipcr::withhold_cells()`, which blanks the cell and records its
# index row in the published dataset itself, so the pair a test hands the
# audit is the pair the engine produces; only a mark the engine refuses to
# record — one keyed on columns it does not declare, a figure or count keyed
# at all,
# a key naming no row, or a part the slot holds no measure under — is
# blanked by hand, keeping the key and layout columns and the x values of a
# curve or of bars, and blanking every other column, while a part mark names
# one numeric non-layout measure. That is the shape an index of an older
# version leaves. The audit is
# the system under test and is driven as a caller drives it: no audit
# function provisions a fixture.

audit_fx_slot_keys <- list(
  n_infections = "inf_type",
  incidence_density_rate_table = "inf")
audit_fx_layout <- c("display_name", "row_type", "aware")
audit_fx_axis_pieces <- c("density", "frequency")

# The fixture's own LF writer for the files the entry-script tests provision.
# The audit is the system under test and is driven as a caller drives it, so
# its tests do not write their fixtures with `audit_write_lines_lf()` — the
# audit's writer provisioning an audit test could hide its own breakage in
# the files that test it. Same bytes as the repository's floor demands: LF,
# UTF-8, no BOM.
audit_fx_write_lines_lf <- function(lines, path) {
  text <- paste0(paste(lines, collapse = "\n"), "\n")
  con <- file(path, open = "wb")
  on.exit(close(con), add = TRUE)
  writeBin(charToRaw(enc2utf8(text)), con)
  invisible(path)
}

# The engine's declarations of its own withholding shape, read from the
# installed engine at the pinned commit: the key columns it declares per slot
# and the layout columns it never blanks. `audit_fx_publish()` routes every
# mark the engine can record through the engine itself, and that question
# turns on these declarations. This is the fixture's own reading of the
# engine, not a copy of the audit core's resolver —
# `test-audit-engine-pins.R` pins that resolver against the same
# declarations — so fixture and audit answer the engine directly and can
# never agree with each other on a stale map.
audit_fx_engine_declarations <- function() {
  list(
    slot_keys = utils::getFromNamespace(".withheld_key_columns", "neoipcr"),
    layout_columns = utils::getFromNamespace(".withheld_row_layout_columns",
                                            "neoipcr"))
}

# The index of one withheld cell, in the engine's column layout: one row per
# key column, or one row with `NA` keys for a keyless cell. `cell` sets the
# index's own cell id; a mark without one takes its position when indexed.
audit_fx_mark <- function(table, part = "", keys = character(),
                          cell = NULL) {
  n <- max(length(keys), 1L)
  out <- data.frame(
    cell = 1L,
    table = rep(table, n),
    part = rep(part, n),
    key_column = if (length(keys) == 0L) NA_character_ else names(keys),
    key_value = if (length(keys) == 0L) NA_character_ else unname(keys),
    stringsAsFactors = FALSE)
  if (!is.null(cell)) out$cell <- as.integer(cell)
  attr(out, "fx_cell") <- cell
  out
}

# One withheld cell per mark argument: each mark keeps its own cell id, so an
# index built from several marks holds several cells, carrying the id given to
# the mark or, where none was given, the mark's position.
audit_fx_index <- function(...) {
  marks <- list(...)
  if (length(marks) == 0L) {
    return(data.frame(cell = integer(), table = character(),
                      part = character(), key_column = character(),
                      key_value = character(), stringsAsFactors = FALSE))
  }
  out <- do.call(rbind, marks)
  ids <- vapply(seq_along(marks), function(pos) {
    id <- attr(marks[[pos]], "fx_cell")
    if (is.null(id)) as.integer(pos) else as.integer(id)
  }, integer(1))
  out$cell <- rep(ids, vapply(marks, nrow, integer(1)))
  out
}

# The fixture's own row matcher: the rows of `slot` the mark's `keys` name,
# an `NA` key naming the row whose key is unrecorded.
audit_fx_rows <- function(slot, keys) {
  hit <- rep(TRUE, nrow(slot))
  for (column in names(keys)) {
    if (!column %in% names(slot)) {
      return(rep(FALSE, nrow(slot)))
    }
    values <- as.character(slot[[column]])
    hit <- hit & if (is.na(keys[[column]])) is.na(values) else
      !is.na(values) & values == keys[[column]]
  }
  hit
}

# The fixture's own view of the engine's figure slot shape: a non-empty list
# of data-frame parts.
audit_fx_is_figure <- function(slot) {
  is.list(slot) && !is.data.frame(slot) && length(slot) > 0L &&
    all(vapply(slot, is.data.frame, logical(1)))
}

# The table of infections by type as an earlier release stored it: the count column
# `total`, the pooled mean and quartiles of the departmental counts beside it,
# both rows standing at the given counts.
audit_fx_infections <- function(n_bsi, n_si = 3L) {
  data.frame(
    inf_type = c("bsi", "si"),
    total = c(n_bsi, n_si),
    pooled_mean = c(n_bsi, n_si),
    q1 = c(n_bsi, n_si),
    q2 = c(n_bsi, n_si),
    q3 = c(n_bsi, n_si),
    stringsAsFactors = FALSE)
}

# The patient count as an earlier release stored it: a one-row summary tibble whose
# `total` column holds the count.
audit_fx_patients <- function(n) {
  data.frame(
    total = n,
    pooled_mean = n,
    q1 = n,
    q2 = n,
    q3 = n,
    stringsAsFactors = FALSE)
}

# A case-mix figure's frequency piece: whole-number counts per bin, holding
# only the bins given — a positive `n` means the bin stands, `0` or `NA`
# leaves it out. This is the engine's shape: its frequency piece counts the
# records per bin, so a bin with no infants leaves no row at all
# (`get_birthweight_figure_data()` in neoipcr's R/calc-tables.R) and a reader
# of the figure takes an absent bar as 0. A figure of bars alone says nothing
# of records that they leave out, as a reference's do.
audit_fx_figure <- function(...) {
  counts <- c(...)
  counts <- counts[!is.na(counts) & counts > 0]
  list(frequency = data.frame(
    birth_weight_cat = as.integer(names(counts)), n = as.integer(counts),
    stringsAsFactors = FALSE))
}

# A case-mix figure's density piece: the kept axis and the density measure.
audit_fx_density_figure <- function() {
  list(density = data.frame(
    birth_weight = c(400, 800), density = c(0.5, 0.25)))
}

# One rehearsal edition: its published figures and its withheld index. The
# published dataset carries exactly what the withheld index says: the values
# the marks cover are blanked, everything else stands.
audit_fx_edition <- function(name, published, twin, index) {
  list(name = name, published = published, twin = twin, index = index)
}

audit_fx_slot_key <- function(table, slot_keys) {
  keys <- slot_keys[[table]]
  if (is.null(keys)) character() else keys
}

# One of `audit_fx_mark()`'s index rows read back as a coordinate: the
# mark's slot and part — constant over its rows — and the keys its key rows
# name, empty where the single row carries no key column.
audit_fx_mark_parts <- function(m) {
  keyed <- !is.na(m$key_column)
  list(
    table = m$table[[1]],
    part = m$part[[1]],
    keys = if (any(keyed)) {
      stats::setNames(as.character(m$key_value[keyed]),
                      as.character(m$key_column[keyed]))
    } else {
      character()
    })
}

# One rehearsal edition from its twin and marks: published through
# `audit_fx_publish()`, and indexed by the pair's own record — the engine's
# `withheld` index when the engine recorded every mark, a hand-built index
# when it refused all of them. A batch that mixes the two is refused: the
# hand-blanked cell has no row in the engine's index, so such a pair could
# only be rehearsed against an index that misses a withheld figure.
audit_fx_pair <- function(name, twin, marks,
                          slot_keys = audit_fx_slot_keys) {
  routes <- audit_fx_publish_routes(twin, marks, slot_keys = slot_keys)
  if (any(routes$hand) && !all(routes$hand)) {
    rlang::abort(paste0("audit_fx_pair() mixes marks the engine records ",
                        "with marks it refuses; build such a pair with ",
                        "audit_fx_publish() and audit_fx_edition(), ",
                        "supplying the index of the stored pair"),
                 class = "audit_fx_mixed")
  }
  index <- if (is.null(routes$published$withheld)) {
    do.call(audit_fx_index, marks)
  } else {
    routes$published$withheld
  }
  audit_fx_edition(name, routes$published, twin, index)
}

# The published dataset of `twin` under `marks`, as `audit_fx_publish_routes()`
# routes and records them.
audit_fx_publish <- function(twin, marks, slot_keys = audit_fx_slot_keys) {
  audit_fx_publish_routes(twin, marks, slot_keys = slot_keys)$published
}

# Publishing `twin` under `marks`, reporting which marks the pinned engine
# recorded (`$hand` is FALSE there) and which it refused. Every mark the
# pinned engine can record is recorded by the engine itself: `withhold_cells()`
# blanks the cell and appends its index row, so the published dataset carries
# the engine's own `withheld` index beside the blanked figures and reaches the
# reader exactly as a real one does. Only a mark the engine refuses to record
# — one keyed on columns it does not declare for the slot, a figure or count
# keyed at all, a key naming no row, or a part the slot holds no measure
# under — is blanked by `audit_fx_publish_hand()`, so the tests still reach
# the shapes only a stored index of another version carries. The dataset
# carries the engine's own class throughout, which is what `withhold_cells()`
# accepts.
audit_fx_publish_routes <- function(twin, marks,
                                    slot_keys = audit_fx_slot_keys) {
  published <- structure(twin, class = "neoipcr_rep_ds")
  hand <- logical(length(marks))
  for (i in seq_along(marks)) {
    m <- audit_fx_mark_parts(marks[[i]])
    if (audit_fx_engine_markable(m, published)) {
      published <- neoipcr::withhold_cells(published, m$table, part = m$part,
                                           keys = m$keys)
    } else {
      published <- audit_fx_publish_hand(published, m, slot_keys)
      hand[[i]] <- TRUE
    }
  }
  list(published = published, hand = hand)
}

# Whether the pinned engine records `mark` itself, by its own acceptance
# rules in `withhold_cells()` in neoipcr's R/calc-api.R: a table
# mark whose keys name its declared key columns and at least one row and
# whose part, if any, names a numeric non-layout column; a figure or count
# mark, which the engine keys on nothing, with an empty part or one naming a
# piece or element; a scalar mark with an empty part or the part `"n"`.
# `mark` is the coordinate as `audit_fx_mark_parts()` reads it.
audit_fx_engine_markable <- function(mark, published) {
  slot <- published[[mark$table]]
  if (is.null(slot)) {
    return(FALSE)
  }
  engine <- audit_fx_engine_declarations()
  if (is.data.frame(slot)) {
    declared <- engine$slot_keys[[mark$table]]
    declared <- if (is.null(declared)) character() else declared
    keys_ok <- length(mark$keys) == 0L ||
      (all(names(mark$keys) %in% declared) &&
         any(audit_fx_rows(slot, mark$keys)))
    part_ok <- !nzchar(mark$part) ||
      (mark$part %in% names(slot) && is.numeric(slot[[mark$part]]) &&
         !(mark$part %in% engine$layout_columns))
    return(keys_ok && part_ok)
  }
  if (length(mark$keys) > 0L) {
    return(FALSE)
  }
  if (is.list(slot)) {
    return(!nzchar(mark$part) || mark$part %in% names(slot))
  }
  !nzchar(mark$part) || mark$part == "n"
}

# The published dataset of `twin` with one mark the engine refuses to record
# blanked by hand, at the mark's declared coordinate: the named rows of the
# named measure, where a part names one numeric non-layout column as the
# engine requires, or, for an empty part, the slot's own measure columns (a
# table's non-key non-layout columns; a figure piece's measures apart from its
# first column when it is an axis piece); a named-list count blanks its
# elements to `NA_integer_` and a scalar count goes to `NA_integer_`. This is
# the fixture's independent statement of the engine's documented shape; it
# shares nothing with the audit core but the shape itself, and it records no
# index row — a test reaching here supplies the index of the stored pair it
# rehearses.
audit_fx_publish_hand <- function(published, m, slot_keys) {
  if (!m$table %in% names(published)) {
    rlang::abort(sprintf(paste0("the dataset holds no slot '%s'; a fixture ",
                                "mark names a table the twin does not hold"),
                         m$table),
                 class = "audit_fixture_no_slot")
  }
  slot <- published[[m$table]]
  if (is.data.frame(slot)) {
    rows <- audit_fx_rows(slot, m$keys)
    cols <- if (nzchar(m$part)) {
      if (m$part %in% names(slot) && is.numeric(slot[[m$part]]) &&
          !(m$part %in% audit_fx_layout)) m$part else character()
    } else {
      setdiff(names(slot), c(audit_fx_slot_key(m$table, slot_keys),
                             audit_fx_layout))
    }
    if (any(rows) && length(cols) > 0L) {
      slot[rows, cols] <- NA
      published[[m$table]] <- slot
    }
  } else if (audit_fx_is_figure(slot)) {
    pieces <- if (nzchar(m$part)) m$part else names(slot)
    for (piece_name in intersect(pieces, names(slot))) {
      piece <- slot[[piece_name]]
      rows <- audit_fx_rows(piece, m$keys)
      keep <- !(names(piece) %in% c(audit_fx_slot_key(m$table, slot_keys),
                                     audit_fx_layout))
      if (piece_name %in% audit_fx_axis_pieces && ncol(piece) > 0L) {
        keep[[1]] <- FALSE
      }
      piece[rows, keep] <- NA
      slot[[piece_name]] <- piece
    }
    published[[m$table]] <- slot
  } else if (is.list(slot)) {
    parts <- if (nzchar(m$part)) m$part else names(slot)
    for (element in intersect(parts, names(slot))) {
      slot[[element]] <- NA_integer_
    }
    published[[m$table]] <- slot
  } else {
    published[[m$table]] <- NA_integer_
  }
  published
}
