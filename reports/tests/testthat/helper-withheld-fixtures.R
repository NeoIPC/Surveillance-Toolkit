# Withheld fixtures for the reports' tests. The fixtures directory carries
# the base calculated datasets alone: per family, the department's own
# `calculate_department_data()` output, its reference
# `calculate_reference_data()` output, and the benchmark `
# get_benchmark_data()` joins from the pair — all real engine objects at the
# pinned commit, written by the generator
# `reports/tests/tools/generate-withheld-benchmark-fixtures.R`. A test's
# marked state stands no stored file: the loader applies the test's marks to
# the base reference with neoipcr's own `withhold_cells()` and joins with the
# engine's own `get_benchmark_data()`, so a test reads what the engine
# produces, produced as the test runs — against the pinned engine the CI
# reports-test step installs and every reading file requires up front. No
# fixture builds a slot, merges a benchmark table by hand, or reconstructs a
# withheld index: the tests supply coordinates, and everything else about a
# withheld cell is what the engine itself records and blanks at that moment.
# reports/tests/fixtures/neoipcr-commit names the commit the bases stand at;
# the loader refuses a base generated at another one.

# The index-row builder of the shared rule table of
# `helper-withheld-rule.R`, in the shape neoipcr's `withheld_mark()` records
# (neoipcr's R/calc-api.R): one row per key column of each
# withheld cell, cells numbered in mark order, a cell with no row key one row
# carrying an `NA` `key_column`, and a key with a missing value keeping its
# `key_column` under an `NA` `key_value`. Those case rows are coordinates the
# two matchers answer directly — the reports' matcher in
# `test-withheld-matcher.R`, the engine's own in
# `test-withheld-engine-oracle.R`, which is what vouches them — not cells
# withheld from a dataset, so they stand as recorded rows without a dataset.
# The marks whose rows the engine's own grid holds stand on marked
# datasets; the rule table below is the home of the cases the grid holds no
# row for (an `NA` key among real ones), which no `withhold_cells()` call can
# record.
withheld_mark_cells <- function(index, table, part = "", keys = character()) {
  if (is.null(index)) index <- withheld_mark_cells_empty_index()
  if (is.null(part)) part <- ""
  if (is.null(keys)) keys <- character()
  key_column <- names(keys)
  n <- length(key_column)
  cell <- if (nrow(index) == 0L) 1L else max(index$cell) + 1L
  rbind(index, data.frame(
    cell = rep(cell, max(n, 1L)),
    table = rep(table, max(n, 1L)),
    part = rep(part, max(n, 1L)),
    key_column = if (n == 0L) NA_character_ else key_column,
    key_value = if (n == 0L) NA_character_ else unname(keys),
    stringsAsFactors = FALSE))
}

withheld_mark_cells_empty_index <- function() {
  data.frame(cell = integer(), table = character(), part = character(),
             key_column = character(), key_value = character(),
             stringsAsFactors = FALSE)
}

withheld_fixtures_dir <- function() {
  file.path(testthat::test_path(), "..", "fixtures", "withheld")
}

withheld_fixture_commit <- local({
  pointer <- file.path(testthat::test_path(), "..", "fixtures",
                       "neoipcr-commit")
  lines <- trimws(readLines(pointer))
  named <- lines[nzchar(lines) & !grepl("^#", lines)]
  if (length(named) == 0L) {
    rlang::abort(paste0("no commit named in ", pointer, "."),
                 class = "neoipc_withheld_fixture")
  }
  named[1]
})

# The base pair of a family, read once per suite run and held here: every
# marked dataset the loader builds starts from these objects, and the
# fixture's JSON would otherwise be parsed again for every mark. Marked
# datasets themselves stand no cache — each request runs the engine anew.
withheld_base_cache <- new.env()

withheld_base <- function(family = "rates") {
  if (!exists(family, envir = withheld_base_cache, inherits = FALSE)) {
    path <- file.path(withheld_fixtures_dir(),
                      paste0("withheld-base-", family, ".json"))
    if (!file.exists(path)) {
      rlang::abort(
        paste0("no withheld base fixture at ", path, "; regenerate it with ",
               "reports/tests/tools/",
               "generate-withheld-benchmark-fixtures.R."),
        class = "neoipc_withheld_fixture")
    }
    fixture <- jsonlite::unserializeJSON(
      rawToChar(readBin(path, raw(), file.size(path))))
    if (!identical(fixture$fixture_commit, withheld_fixture_commit)) {
      rlang::abort(
        paste0(basename(path), " was generated at commit ",
               fixture$fixture_commit, ", not the pointer's ",
               withheld_fixture_commit,
               "; regenerate the bases at the pointer's commit."),
        class = "neoipc_withheld_fixture")
    }
    assign(family, structure(
      list(family = fixture$family, own = fixture$own, ref = fixture$ref,
           benchmark = fixture$benchmark),
      class = c("withheld_base", "list")), envir = withheld_base_cache)
  }
  get(family, envir = withheld_base_cache, inherits = FALSE)
}

# The reference dataset's own slot table, as a mark's `slots` argument wants
# it: the stored reference's slot, keys unsuffixed and measures unsuffixed,
# with the family and the slot name carried on it so
# `withheld_dataset_with_marks()` knows which base the marks belong to.
# Every row a mark may name is an engine grid row, since the slot is the
# engine's own.
withheld_reference_slot <- function(base, table) {
  if (!inherits(base, "withheld_base")) {
    rlang::abort(
      "withheld_reference_slot() takes a base from withheld_base().",
      class = "neoipc_withheld_fixture")
  }
  slot <- base$ref[[table]]
  if (is.null(slot)) {
    rlang::abort(
      paste0("the stored reference dataset holds no slot ", table, "."),
      class = "neoipc_withheld_fixture")
  }
  attr(slot, "withheld_family") <- base$family
  attr(slot, "withheld_table") <- table
  slot
}

# One mark as the engine takes it: a mark list may leave out `part` and
# `keys`, which stand for the whole slot and no row key as they do in the
# rule table.
withheld_mark_defaults <- function(m) {
  list(table = m$table,
       part = if (is.null(m$part)) "" else m$part,
       keys = if (is.null(m$keys)) character() else m$keys)
}

# The base's stored reference dataset with `marks` applied through the
# engine's own `withhold_cells()`, unjoined: the shape the Reference Report
# loads as its `reference_data` (its `Importing data` chunk reads one stored
# dataset, not a benchmark). A test that derives the report's counts over a
# marked dataset binds this; a test that renders a joined comparison binds
# `withheld_dataset_with_marks()`.
withheld_marked_reference <- function(base, marks) {
  if (!inherits(base, "withheld_base")) {
    rlang::abort(
      "withheld_marked_reference() takes a base from withheld_base().",
      class = "neoipc_withheld_fixture")
  }
  ref <- base$ref
  for (m in marks) {
    m <- withheld_mark_defaults(m)
    ref <- neoipcr::withhold_cells(ref, m$table, part = m$part,
                                   keys = m$keys)
  }
  ref
}

# The engine's index, read back as marks: one entry per cell, its table,
# part, and keys — the shape the tests hand to the marking call.
withheld_index_marks <- function(index) {
  if (is.null(index) || nrow(index) == 0L) return(list())
  cells <- split(seq_len(nrow(index)), factor(index$cell,
                                              levels = unique(index$cell)))
  lapply(cells, function(rows) {
    keys <- rows[!is.na(index$key_column[rows])]
    list(table = index$table[rows[1]], part = index$part[rows[1]],
         keys = stats::setNames(index$key_value[keys],
                                index$key_column[keys]))
  })
}

# The marks the engine records for `marks`: these, and behind a mark that
# covers the number of patient records in the birth-weight figure one of the
# count of records without a birth weight, which would give that number back,
# unless the index holds one already.
withheld_marks_recorded <- function(marks) {
  count <- withheld_mark_defaults(
    list(table = "n_patients_without_birth_weight"))
  recorded <- list()
  for (m in lapply(marks, withheld_mark_defaults)) {
    recorded <- c(recorded, list(m))
    if (m$table == "birth_weight_figure" &&
        m$part %in% c("", "location_parameters") &&
        !any(vapply(recorded, identical, logical(1), count))) {
      recorded <- c(recorded, list(count))
    }
  }
  recorded
}

# A suite must never stand green over a dead mark: the engine's index must
# carry exactly the marks that were asked for and those that it adds to them,
# the marked reference figures must stand blank in the joined tables, and no
# marker column may survive the engine's own stripping. The marked state is
# built as the tests run, so these checks run on every build.
withheld_marked_benchmark_check <- function(bnch, marks) {
  recorded <- withheld_index_marks(bnch$withheld$ref)
  wanted <- withheld_marks_recorded(marks)
  if (!identical(length(recorded), length(wanted)) ||
      !all(vapply(seq_along(wanted), function(i) {
        identical(recorded[[i]]$table, wanted[[i]]$table) &&
          identical(recorded[[i]]$part, wanted[[i]]$part) &&
        identical(recorded[[i]]$keys,
                  stats::setNames(if (length(wanted[[i]]$keys))
                                    as.character(wanted[[i]]$keys)
                                  else character(),
                                  if (length(wanted[[i]]$keys))
                                    names(wanted[[i]]$keys)
                                  else character()))
      }, logical(1)))) {
    rlang::abort(
      paste0("the recorded withheld index does not match the marks the test ",
             "asked for; withhold_cells() altered or dropped a coordinate."),
      class = "neoipc_withheld_fixture")
  }
  for (m in wanted) {
    slot <- bnch[[m$table]]
    if (is.null(slot)) {
      rlang::abort(
        paste0("the withheld benchmark holds no slot ", m$table, "."),
        class = "neoipc_withheld_fixture")
    }
    if (any(grepl("neoipcr_", names(slot)))) {
      rlang::abort(
        paste0("slot ", m$table, " still carries a marker column."),
        class = "neoipc_withheld_fixture")
    }
    if (is.list(slot) && !is.data.frame(slot) && length(slot) > 0L &&
        all(vapply(slot, is.data.frame, logical(1)))) {
      # A figure slot holds a list of pieces, the shape the engine's
      # blanking and the benchmark join leave each figure in for the
      # reference comparison: `withhold_cells()` takes the rows of a covered
      # density or frequency piece out and blanks the measures of the other
      # pieces, and the join stamps a `dataset` column in front of each
      # piece, named for the argument its side was passed under, the same
      # home as `bnch$withheld$ref` above. Every column a reference row
      # still holds must therefore be missing, the x values of a curve or of
      # bars among them. A table's `_ref` selection would answer empty here
      # and let a withheld figure stand.
      pieces <- if (nzchar(m$part)) intersect(m$part, names(slot)) else
        names(slot)
      for (piece_name in pieces) {
        piece <- slot[[piece_name]]
        if (is.null(piece$dataset))
          rlang::abort(
            paste0("the marked figure piece ", m$table, "$", piece_name,
                   " carries no dataset column for the check to read."),
            class = "neoipc_withheld_fixture")
        rows <- !is.na(piece$dataset) & as.character(piece$dataset) == "ref"
        for (kc in names(m$keys))
          rows <- rows &
            (is.na(piece[[kc]]) & is.na(m$keys[[kc]]) |
             !is.na(piece[[kc]]) & as.character(piece[[kc]]) == m$keys[[kc]])
        measures <- setdiff(names(piece), "dataset")
        if (!all(vapply(measures,
                        function(col) all(is.na(piece[[col]][rows])),
                        logical(1)))) {
          rlang::abort(
            paste0("the withheld mark of ", m$table, " left its ",
                   piece_name, " piece holding measures on the reference rows."),
            class = "neoipc_withheld_fixture")
        }
      }
      next
    }
    if (length(m$keys) > 0L) {
      rows <- rep(TRUE, nrow(slot))
      for (kc in names(m$keys))
        rows <- rows &
          (is.na(slot[[kc]]) & is.na(m$keys[[kc]]) |
           !is.na(slot[[kc]]) & as.character(slot[[kc]]) == m$keys[[kc]])
      if (nzchar(m$part)) {
        column <- paste0(m$part, "_ref")
        if (column %in% names(slot) && !all(is.na(slot[[column]][rows]))) {
          rlang::abort(
            paste0(column, " of ", m$table,
                   " is not blank on the marked row."),
            class = "neoipc_withheld_fixture")
        }
      } else {
        measures <- names(slot)[endsWith(names(slot), "_ref")]
        if (!all(vapply(measures,
                        function(col) all(is.na(slot[[col]][rows])),
                        logical(1)))) {
          rlang::abort(
            paste0("the whole-row mark of ", m$table,
                   " left a reference figure standing."),
            class = "neoipc_withheld_fixture")
        }
      }
    } else if (nzchar(m$part)) {
      column <- paste0(m$part, "_ref")
      if (column %in% names(slot) && !all(is.na(slot[[column]]))) {
        rlang::abort(
          paste0("the keyless mark did not blank ", column, " of ",
                 m$table, "."),
          class = "neoipc_withheld_fixture")
      }
    } else {
      measures <- names(slot)[endsWith(names(slot), "_ref")]
      if (length(measures) &&
          !all(vapply(measures,
                      function(col) all(is.na(slot[[col]])), logical(1)))) {
        rlang::abort(
          paste0("the whole-table mark of ", m$table,
                 " left a reference figure standing."),
          class = "neoipc_withheld_fixture")
      }
    }
  }
}

# The joined benchmark for one family's coordinates, fresh from the engine:
# the base's stored reference marked by `withhold_cells()` at exactly the
# marks the test names, joined with the base's own side by
# `get_benchmark_data()` and checked above. `withheld` stands here as the
# benchmark's dataset-name home, the shape the join stores the index in.
withheld_marked_benchmark <- function(family, marks) {
  base <- withheld_base(family)
  ref <- withheld_marked_reference(base, marks)
  bnch <- neoipcr::get_benchmark_data(own = base$own, ref = ref)
  withheld_marked_benchmark_check(bnch, marks)
  bnch
}

# The benchmark for a coordinate: the engine marked the reference with
# exactly these marks before joining, so the returned object carries the
# engine's index in `withheld`, the blanked figures in its joined slot
# tables, and the dataset names. A test hands it to the render as its
# `benchmark_data` and reads `ds$withheld` for the index. Empty `slots` and
# `marks` answer with nothing withheld — an empty index, as a dataset stored
# before the withheld surface reads.
withheld_dataset_with_marks <- function(slots = list(), marks = list()) {
  if (length(marks) == 0L && length(slots) == 0L) {
    return(structure(list(withheld = withheld_mark_cells_empty_index()),
                     class = "withheld_empty_dataset"))
  }
  first <- slots[[1]]
  family <- attr(first, "withheld_family")
  if (is.null(family)) {
    rlang::abort(
      paste0("withheld_dataset_with_marks() needs its slots from ",
             "withheld_reference_slot(), which stamps the family the marks ",
             "build on."),
      class = "neoipc_withheld_fixture")
  }
  ds <- withheld_marked_benchmark(family, marks)
  # `withheld` reads back as the reference's own index — the tibble
  # `withhold_cells()` recorded — as a marked dataset's slot does; the tests
  # name it into their benchmark list exactly as they named a dataset's.
  ds$withheld <- if (length(ds$withheld)) ds$withheld$ref else
    withheld_mark_cells_empty_index()
  ds
}

# The benchmark's joined table of one slot: the engine joined and suffixed it
# with the marks the test asked for, and the withheld figures stand blank in
# it exactly as the mark left them. `ds` is the benchmark from
# `withheld_dataset_with_marks()`.
withheld_reference_join <- function(ds, table) {
  joined <- ds[[table]]
  if (is.null(joined)) {
    rlang::abort(
      paste0("the withheld benchmark holds no slot ", table, "."),
      class = "neoipc_withheld_fixture")
  }
  joined
}

# Standing reference quartiles for the joined table a test hands the chunk,
# on the slots whose stored fixtures hold no reference quartiles at all:
# the test's own copy gains figures with bounds on every row, as the slots
# that store their quartiles hold them, so the withheld quartile's hidden
# interval has standing intervals beside it to stand apart from. `skip_part`
# names the marked quartile (`"q1"`, `"q2"` or `"q3"`) and `skip_row` the
# marked row's position in the frame: that one cell keeps its blanked figure
# while its row's bounds stand, the state the per-quartile gate reads. Only
# the reference side is filled, by `suffix` (`"_ref"`, or `"_share_ref"`
# where the slot's measures name their family); a slot whose fixture stores
# its own quartiles does not come through here. Every column the suffix
# names must already stand in the joined table: the helper overwrites, and
# a name the engine never emits for the slot's family aborts rather than
# stands a column no report ever sees.
withheld_stand_quartiles <- function(joined, suffix, skip_part = NULL,
                                     skip_row = NULL) {
  for (part in c("q1", "q2", "q3")) {
    values <- rep(4.0, nrow(joined))
    if (identical(part, skip_part) && !is.null(skip_row)) {
      values[[skip_row]] <- NA_real_
    }
    stood <- paste0(c(part, paste0(part, "_ci_lower"),
                      paste0(part, "_ci_upper")), suffix)
    if (!all(stood %in% names(joined)))
      stop("the joined table carries no ",
           paste(setdiff(stood, names(joined)), collapse = ", "),
           " — this suffix does not name the slot's measure family",
           call. = FALSE)
    joined[[paste0(part, suffix)]] <- values
    joined[[paste0(part, "_ci_lower", suffix)]] <- rep(1.5, nrow(joined))
    joined[[paste0(part, "_ci_upper", suffix)]] <- rep(8.5, nrow(joined))
    # The engine's order-statistic bounds arrive with open-side flags, and
    # the display pre-empts a bound the flag marks open; the synthetic
    # standing bounds are closed, so the flags go with the base's bounds.
    for (bound in c("lower", "upper")) {
      flag <- paste0(part, "_ci_", bound, "_open", suffix)
      if (flag %in% names(joined)) {
        joined[[flag]] <- rep(FALSE, nrow(joined))
      }
    }
  }
  joined
}

# The benchmark's table of one slot as it stands when the reference dataset
# lacks that table, derived from the engine itself with the slot taken out of
# the reference: `get_benchmark_data()` joins a side it finds without the
# slot's stamp by emitting the own side suffixed `_own` alone
# (neoipcr's R/calc-api.R) — never an unsuffixed dataset table.
# The fixed engine grids hold every table in a complete reference, so no mark
# coordinate can produce this shape; the derived join is the state a chunk
# really meets where the table lacks a reference. On the fixtures at the
# pinned commit the derivation answers identical, slot for slot, to stripping
# the `_ref` columns from the stored joined slot; it stays the source so the
# state matches what the join emits for slots no test covers either.
withheld_reference_lacking <- function(base, table) {
  if (!inherits(base, "withheld_base")) {
    rlang::abort(
      "withheld_reference_lacking() takes a base from withheld_base().",
      class = "neoipc_withheld_fixture")
  }
  if (is.null(base$ref[[table]])) {
    rlang::abort(
      paste0("the stored reference dataset holds no slot ", table, "."),
      class = "neoipc_withheld_fixture")
  }
  ref <- base$ref
  ref[[table]] <- NULL
  lacking <- neoipcr::get_benchmark_data(own = base$own, ref = ref)[[table]]
  if (is.null(lacking)) {
    rlang::abort(
      paste0("the engine's join left no slot ", table,
             " for a benchmark whose reference lacks it."),
      class = "neoipc_withheld_fixture")
  }
  lacking
}

# One case-mix figure with the department's own records raised to at least
# `count`: the last of the department's frequency rows carries the
# difference and its location-parameter row is raised to `count`, never
# lowered, the counterpart of the cut in
# test-partner-case-mix-figures.R's `with_own_records()`. A figure whose own
# frequency counts a missing number is refused: its total is unknown. The
# reference rows and the scale parts stand as stored, so the figure keeps
# the reference's curve, box, and axis bounds and only answers the ten-record
# floor the drawn pieces ask: the stored bases hold five own records, too few
# to draw the comparison a withheld or join-state case renders. A figure with
# no own records is returned unchanged — it must still draw the no-figure
# note.
withheld_figure_own_records_at <- function(figure, count = 10L) {
  fr <- figure$frequency
  own_fr <- if (is.null(fr)) NULL else which(fr$dataset == "own")
  lp <- figure$location_parameters
  own_lp <- if (is.null(lp)) integer() else which(lp$dataset == "own")
  if (length(own_fr) == 0L && length(own_lp) == 0L) {
    return(figure)
  }
  if (length(own_fr) > 0L) {
    if (anyNA(fr$n[own_fr])) {
      rlang::abort(
        paste0("cannot raise a figure's own records while its frequency ",
               "counts a missing number."),
        class = "neoipc_withheld_fixture")
    }
    total <- sum(fr$n[own_fr])
    if (total < count) {
      last_own <- own_fr[length(own_fr)]
      fr$n[last_own] <- as.integer(fr$n[last_own] + (count - total))
      figure$frequency <- fr
    }
  }
  if (length(own_lp) > 0L) {
    raise <- own_lp[is.na(lp$n[own_lp]) | lp$n[own_lp] < count]
    lp$n[raise] <- as.integer(count)
    figure$location_parameters <- lp
  }
  figure
}

# Both case-mix figure slots of a joined benchmark, each raised as above; a
# benchmark standing in for the marked join of one slot carries the other
# figure too, and a figure it does not carry is skipped.
withheld_benchmark_figures_at <- function(benchmark, count = 10L) {
  for (slot in c("birth_weight_figure", "gestational_age_figure")) {
    if (!is.null(benchmark[[slot]])) {
      benchmark[[slot]] <- withheld_figure_own_records_at(benchmark[[slot]],
                                                          count)
    }
  }
  benchmark
}
