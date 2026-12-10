# Fixture builders shared by the audit's test files. They provision datasets
# in the shape neoipcr's withholding leaves behind at the pinned commit
# (dce4e0b): the withheld index of `cell`, `table`, `part`, `key_column`,
# `key_value` with one row per key column of a keyed cell; summary counts as
# one-row tibbles holding `total`, `pooled_mean`, `q1`, `q2`, `q3`
# (R/calc-api.R:187-195 at dce4e0b); the infections-by-type table keyed
# `inf_type` with its count column named `total` (R/calc-api.R:141-169 at
# dce4e0b); scalar counts for the scalar slots (R/calc-api.R:186); case-mix
# figures as the four pieces of density, frequency, location_parameters and
# scale, the first column of a density or frequency piece the kept axis
# (R/calc-tables.R:30-50 at dce4e0b); and blanking that keeps the key, layout
# and axis columns and blanks every other column, while a part mark names one
# numeric non-layout measure (R/calc-api.R:2781-2790 and :1563-1573 at
# dce4e0b). The audit is the system under test and is driven as a caller
# drives it: no audit function provisions a fixture.

audit_fx_slot_keys <- list(
  n_infections = "inf_type",
  incidence_density_rate_table = "inf")
audit_fx_layout <- c("display_name", "row_type", "aware")
audit_fx_axis_pieces <- c("density", "frequency")
# The engine's declared key columns of the slots shared with its own matcher,
# read from the engine's declarations, not a hand list.
audit_fx_engine_slot_keys <- list(n_infections = "inf_type")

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

# The table of infections by type as the engine stores it: the count column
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

# The patient count as the engine stores it: a one-row summary tibble whose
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

# A case-mix figure's frequency piece: whole-number counts per bin.
audit_fx_figure <- function(n1000, n1500) {
  list(frequency = data.frame(
    birth_weight_cat = c(1000L, 1500L), n = c(n1000, n1500),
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

# The published dataset of `twin` under `marks`: what `withhold_cells()`
# leaves behind, provisioned by direct NA assignment at the mark's declared
# coordinate — the named rows of the named measure, where a part names one
# numeric non-layout column as the engine requires, or, for an empty part, the
# slot's own measure columns (a table's non-key non-layout columns; a figure
# piece's measures apart from its first column when it is an axis piece); a
# named-list count blanks its elements to `NA_integer_` and a scalar count
# goes to `NA_integer_`. This is the fixture's independent statement of the
# engine's documented shape; it shares nothing with the audit core but the
# shape itself.
audit_fx_publish <- function(twin, marks, slot_keys = audit_fx_slot_keys) {
  published <- twin
  for (m in marks) {
    if (!m$table %in% names(published)) {
      stop(sprintf(paste0("the dataset holds no slot '%s'; a fixture mark ",
                          "names a table the twin does not hold"), m$table))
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
  }
  published
}
