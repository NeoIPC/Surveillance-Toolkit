# The withheld-recovery audit of the rehearsal's datasets: the core under
# `reports/common/audit-withheld.R` reads a published dataset (its `withheld`
# index and blanked cells) beside the unwithheld twin of the same calculation,
# and reports every withheld figure the printed figures give back exactly.
# The fixtures are synthetic and in the engine's real shapes — one-row summary
# tibbles with a `total` column, the infections-by-type table keyed `inf_type`
# with its count column `total`, case-mix figures with their axis pieces, and
# scalar counts — provided by `helper-audit-fixtures.R`; the pins against the
# installed engine stand in `test-audit-engine-pins.R`, which requires the
# engine rather than skipping without it. One fixture plants a leak: a
# withheld count the declared division sum hands back to the reader, which the
# audit must catch.

audit_common <- "../../common"
if (!dir.exists(audit_common)) {
  audit_common <- "reports/common"
}
source(file.path(audit_common, "audit-withheld.R"), local = TRUE)

# The entry script and the example identity file for the command-line smoke:
# found by walking up from wherever the suite is driven (testthat runs a file
# from its own directory; a runner may stand anywhere in the repository).
audit_resolve <- function(relative) {
  dir <- normalizePath(getwd(), winslash = "/")
  repeat {
    candidate <- file.path(dir, relative)
    if (file.exists(candidate)) {
      return(candidate)
    }
    parent <- dirname(dir)
    if (identical(parent, dir)) {
      stop(sprintf("cannot find %s above %s", relative, dir))
    }
    dir <- parent
  }
}
audit_entry <- audit_resolve("scripts/Audit-WithheldRecoveries.R")
audit_example <- audit_resolve("scripts/audit-identities-example.R")

# Runs the entry script in a fresh R session: `system2` reports a zero exit
# as a `NULL` status attribute and a non-zero exit as a warning carrying the
# status; both read here as one integer exit code.
audit_run_entry <- function(args) {
  output <- withCallingHandlers(
    system2(file.path(R.home("bin"), "Rscript"),
            c("--vanilla", shQuote(audit_entry), args),
            stdout = TRUE, stderr = TRUE),
    warning = function(w) invokeRestart("muffleWarning"))
  status <- attr(output, "status")
  list(status = if (is.null(status)) 0L else as.integer(status),
       output = output)
}

# --- Fixture builders -------------------------------------------------------

# The four birth-weight parts and one gestational-age edition of the fixture
# division sum: the overall row of infections by type splits over the two
# published classes and the rest, every figure standing at the edition's own
# count, except where a mark withholds. The overall edition prints its row;
# bw500's row is withheld by a whole-row mark; bw1000 and bwrest print.
audit_fx_division <- function(overall_n, rest_prints = TRUE,
                              bw1000_withheld = FALSE, ga24_n = 21,
                              bw500_part = "") {
  bw500_marks <- list(audit_fx_mark("n_infections", bw500_part,
                                    c(inf_type = "bsi")))
  bw1000_marks <- if (bw1000_withheld)
    list(audit_fx_mark("n_infections", "", c(inf_type = "bsi")))
  else list()
  bwrest_marks <- if (!rest_prints)
    list(audit_fx_mark("n_infections", "total", c(inf_type = "bsi")))
  else list()

  editions <- list(
    list(name = "overall", count = overall_n, patients = overall_n,
         marks = list()),
    list(name = "bw500", count = 17L, patients = 17L, marks = bw500_marks),
    list(name = "bw1000", count = 8L, patients = 8L, marks = bw1000_marks),
    list(name = "bwrest", count = 0L, patients = 0L, marks = bwrest_marks),
    list(name = "ga24", count = ga24_n, patients = ga24_n, marks = list()))
  built <- lapply(editions, function(e) {
    twin <- list(n_patients = audit_fx_patients(e$patients),
                 n_infections = audit_fx_infections(e$count))
    audit_fx_edition(e$name, audit_fx_publish(twin, e$marks),
                     twin, do.call(audit_fx_index, e$marks))
  })
  names(built) <- vapply(built, function(e) e$name, character(1))
  built
}

# The division sum of the infections count: the overall row equals the two
# published classes and the rest, so the withheld class figure follows from
# what prints, once every component prints.
audit_fx_identities <- list(
  list(
    name = "bw-division-n-infections-bsi",
    target = list(table = "n_infections", part = "total",
                  keys = c(inf_type = "bsi")),
    total = list(edition = "overall", table = "n_infections", part = "total",
                 keys = c(inf_type = "bsi")),
    components = list(
      list(edition = "bw1000", table = "n_infections", part = "total",
           keys = c(inf_type = "bsi")),
      list(edition = "bwrest", table = "n_infections", part = "total",
           keys = c(inf_type = "bsi")))))

audit_fx_run <- function(editions, identities,
                         printed_equal = TRUE) {
  audit_recoveries(
    editions, identities,
    slot_keys = audit_fx_slot_keys, layout_columns = audit_fx_layout,
    figure_axis_pieces = audit_fx_axis_pieces,
    printed_equal = printed_equal)
}

audit_fx_figure_identity <- function(name, total_edition, component_editions) {
  coord <- function(edition) {
    list(edition = edition, table = "birth_weight_figure",
         part = "frequency", keys = c(birth_weight_cat = "1000"))
  }
  list(
    name = name,
    target = list(table = "birth_weight_figure", part = "frequency",
                  keys = c(birth_weight_cat = "1000")),
    total = coord(total_edition),
    components = lapply(component_editions, coord))
}

# --- The planted leak -------------------------------------------------------

test_that("the audit catches a withheld figure a printed division sum gives back exactly", {
  findings <- audit_fx_run(audit_fx_division(overall_n = 25L),
                           audit_fx_identities)
  rows <- findings[findings$status == "recovered", ]
  expect_identical(nrow(rows), 1L)
  target <- rows[rows$table == "n_infections" & rows$measure == "total" &
                   rows$edition == "bw500", ]
  expect_identical(target$true_value, 17)
  expect_identical(target$candidate, 17)
  expect_identical(target$identity, "bw-division-n-infections-bsi")
  # The engine stores every count in a one-row or keyed summary with a
  # `total` column; the identity's recovery reads that column, and the
  # findings' `cell` carries the withheld index's own identifier.
  expect_identical(target$cell, 1L)
})

test_that("the audit reports no recovery where the arithmetic misses, and records what it evaluated", {
  # The same fixture with the overall row at 27: the sum evaluates to 19, not
  # the withheld 17, and the audit must say so — while still proving the
  # identity fired, because a finding that never evaluated cannot be told
  # from a check that never ran.
  findings <- audit_fx_run(audit_fx_division(overall_n = 27L),
                           audit_fx_identities)
  target <- findings[findings$edition == "bw500" &
                       findings$table == "n_infections" &
                       findings$measure == "total", ]
  expect_identical(nrow(target), 1L)
  expect_identical(target$status, "not-given-back")
  expect_identical(target$candidate, 19)
  expect_identical(sum(findings$status == "recovered"), 0L)
})

test_that("the audit lists every measure a whole-row mark withholds, and only the one a part mark withholds", {
  findings <- audit_fx_run(audit_fx_division(overall_n = 27L),
                           audit_fx_identities)
  whole_row <- findings[findings$edition == "bw500" &
                          findings$table == "n_infections", ]
  expect_identical(sort(whole_row$measure),
                   c("pooled_mean", "q1", "q2", "q3", "total"))
  expect_identical(whole_row$true_value[whole_row$measure == "total"], 17)

  part_findings <- audit_fx_run(
    audit_fx_division(overall_n = 27L, bw500_part = "total"),
    audit_fx_identities)
  bw <- part_findings[part_findings$edition == "bw500" &
                        part_findings$table == "n_infections", ]
  expect_identical(bw$measure, "total")
})

# --- Coverage: a withheld component makes an identity inert ------------------

test_that("an identity never fires over a component its own edition withholds", {
  # bw1000's row stands withheld as well: a reader cannot subtract a blank, so
  # the sum cannot give bw500's count back and the audit must not claim it did.
  findings <- audit_fx_run(
    audit_fx_division(overall_n = 25L, bw1000_withheld = TRUE),
    audit_fx_identities)
  expect_identical(sum(findings$status == "recovered"), 0L)
  bw <- findings[findings$edition == "bw500" & findings$measure == "total" &
                   findings$table == "n_infections", ]
  expect_true(is.na(bw$candidate))
})

test_that("a rest whose figure is withheld leaves the identity inert, as the reader is left without it", {
  findings <- audit_fx_run(
    audit_fx_division(overall_n = 25L, rest_prints = FALSE),
    audit_fx_identities)
  expect_identical(sum(findings$status == "recovered"), 0L)
})

test_that("an identity with a printed value missing evaluates to nothing, not to NA", {
  # bw1000's component stands blank without a mark of its own — the reader
  # cannot subtract a blank either, so the identity must read as inert rather
  # than hand the comparison an NA it would branch on.
  overall <- list(n_infections = audit_fx_infections(25L))
  bw1000 <- list(n_infections = audit_fx_infections(8L))
  bw1000$n_infections$total[[1]] <- NA_integer_
  bwrest <- list(n_infections = audit_fx_infections(0L))
  bw500_marks <- list(audit_fx_mark("n_infections", "total",
                                    c(inf_type = "bsi")))
  bw500 <- list(n_infections = audit_fx_infections(17L))
  editions <- list(
    overall = audit_fx_edition("overall", overall, overall, audit_fx_index()),
    bw1000 = audit_fx_edition("bw1000", bw1000, bw1000, audit_fx_index()),
    bwrest = audit_fx_edition("bwrest", bwrest, bwrest, audit_fx_index()),
    bw500 = audit_fx_edition(
      "bw500", audit_fx_publish(bw500, bw500_marks), bw500,
      do.call(audit_fx_index, bw500_marks)))

  expect_null(audit_identity_value(
    audit_fx_identities[[1]], editions,
    slot_keys = audit_fx_slot_keys, layout_columns = audit_fx_layout,
    figure_axis_pieces = audit_fx_axis_pieces))

  findings <- audit_fx_run(editions, audit_fx_identities)
  bw <- findings[findings$edition == "bw500" & findings$measure == "total", ]
  expect_identical(nrow(bw), 1L)
  expect_identical(bw$status, "not-given-back")
  expect_true(is.na(bw$candidate))
})

test_that("a whole-row or whole-table mark covers a narrower query of its coordinate", {
  # The engine's coverage rule: a mark answers a query when it names no part
  # the query does not and its key pairs are a subset of the query's. The
  # audit reads printed values under exactly this rule, so a blank it could
  # reach through a whole-row mark must never pass as printed.
  index <- audit_fx_index(audit_fx_mark("n_patients"))
  expect_true(audit_index_covers(index, "n_patients", "", character()))
  expect_true(audit_index_covers(index, "n_patients", "total", character()))
  expect_false(audit_index_covers(index, "n_infections", "",
                                  c(inf_type = "bsi")))
  # A part mark answers its part in every row its (sub)set of keys matches; it
  # names a part the query does not when the query asks for another measure.
  subset_mark <- audit_fx_index(
    audit_fx_mark("n_infections", "total", c(inf_type = "bsi")))
  expect_false(audit_index_covers(subset_mark, "n_infections", "q1",
                                  c(inf_type = "bsi")))
  expect_true(audit_index_covers(subset_mark, "n_infections", "total",
                                 c(inf_type = "bsi", other = "x")))
  expect_false(audit_index_covers(subset_mark, "n_infections", "total",
                                  c(inf_type = "si")))
  # The engine compares a mark's key pairs over ALL its index rows, as a set:
  # a two-key mark must not answer a query that leaves one key open, and it
  # answers the full key in any column order.
  two_key <- audit_fx_index(
    audit_fx_mark("n_infections", "total", c(inf_type = "bsi", ward = "k")))
  expect_false(audit_index_covers(two_key, "n_infections", "total",
                                  c(inf_type = "bsi")))
  expect_true(audit_index_covers(two_key, "n_infections", "total",
                                 c(inf_type = "bsi", ward = "k")))
  expect_true(audit_index_covers(two_key, "n_infections", "total",
                                 c(ward = "k", inf_type = "bsi")))
  # An index row whose part is missing (a row a cross-version read left
  # half-restored) names no coordinate and answers no query — where the
  # engine's own matcher skips such rows; a stored index that lost a
  # coordinate is refused wherever the engine refuses it (the test "an
  # index that lost its shape is refused where the engine refuses it, at
  # every reading site").
  half_restored <- rbind(
    audit_fx_index(audit_fx_mark("n_patients")),
    data.frame(cell = 9L, table = "n_infections", part = NA_character_,
               key_column = NA_character_, key_value = NA_character_,
               stringsAsFactors = FALSE))
  expect_false(audit_index_covers(half_restored, "n_infections", "total",
                                  c(inf_type = "bsi")))
  expect_true(audit_index_covers(half_restored, "n_patients", "",
                                 character()))
  # A key value left unrecorded names the row whose key is unrecorded; the
  # text "NA" is a different coordinate. The engine's `.withheld_keys()`
  # takes an all-missing logical — the bare `NA` left for an unrecorded
  # key — as the `NA` of the character index column, and a factor
  # by its label; it refuses any other non-character type, an integer among
  # them, before it is signed.
  na_key <- audit_fx_index(
    audit_fx_mark("n_infections", "total", c(inf_type = NA_character_)))
  expect_true(audit_index_covers(na_key, "n_infections", "total",
                                 c(inf_type = NA_character_)))
  expect_false(audit_index_covers(na_key, "n_infections", "total",
                                  c(inf_type = "NA")))
  expect_true(audit_index_covers(na_key, "n_infections", "total",
                                 c(inf_type = NA)))
  expect_true(audit_index_covers(
    audit_fx_index(audit_fx_mark("n_infections", "total",
                                 c(inf_type = "bsi"))),
    "n_infections", "total", c(inf_type = factor("bsi"))))
  expect_error(audit_index_covers(na_key, "n_infections", "total",
                                  c(inf_type = 3L)),
               class = "audit_coordinate_keys")
  # The engine's `.withheld_keys()` also refuses a query key that names no
  # column before signing it; an unnamed key must not fall through into a
  # keyless coincidence.
  expect_error(audit_index_covers(
    audit_fx_index(audit_fx_mark("n_infections", "total",
                                 c(inf_type = "bsi"))),
    "n_infections", "total", "bsi"),
    class = "audit_coordinate_keys")
})

test_that("a key column named twice is refused, not signed twice", {
  # The engine's `.withheld_key_names()` refuses a repeated key name
  # (`R/calc-api.R:2648-2651` at the pin): a name given twice locates no
  # single value, and a signature that read it twice would turn one row's
  # value into a coincidence with another row's. At coordinate level the
  # refusal carries the engine's mirror class; at identity level validation
  # answers, so the message names the identity that carries the duplicate.
  dup <- c(inf_type = "bsi", inf_type = "si")
  expect_error(audit_normalize_keys(dup),
               class = "audit_coordinate_keys_duplicate")
  expect_error(audit_index_covers(
    audit_fx_index(audit_fx_mark("n_infections", "total",
                                 c(inf_type = "bsi"))),
    "n_infections", "total", dup),
    class = "audit_coordinate_keys_duplicate")
  id <- list(
    name = "dup-key-identity",
    target = list(table = "n_infections", part = "total", keys = dup),
    total = list(edition = "overall", table = "n_infections",
                 part = "total", keys = c(inf_type = "bsi")),
    components = list())
  expect_error(audit_validate_identities(list(id)),
               class = "audit_identity_spec")
  expect_error(audit_validate_identities(list(id)),
               regexp = paste0("identity 'dup-key-identity' is malformed: ",
                               "coordinate n_infections\\$total: a key ",
                               "column named twice"))
  # The duplicate reaches validation through the entry's normalization,
  # which shapes the keys but answers nothing about them.
  expect_identical(audit_normalize_identities(list(id))[[1]]$target$keys, dup)
})

test_that("a key vector with two problems answers the engine's first refusal", {
  # The engine's `.withheld_keys()` runs its name checks before the
  # non-character type refusal (`.withheld_key_names()` at `R/calc-api.R:2664`
  # at the pin, the type refusal at 2673-2677): a key vector both
  # non-character and named twice is refused as a duplicate, and an unnamed
  # non-character vector as unnamed.
  dup_typed <- list(
    name = "dup-typed-identity",
    target = list(table = "n_infections", part = "total",
                  keys = c(inf_type = 1L, inf_type = 2L)),
    total = list(edition = "overall", table = "n_infections",
                 part = "total", keys = c(inf_type = "bsi")),
    components = list())
  expect_error(audit_validate_identities(list(dup_typed)),
               class = "audit_identity_spec")
  expect_error(audit_validate_identities(list(dup_typed)),
               paste0("identity 'dup-typed-identity' is malformed: ",
                      "coordinate n_infections\\$total: a key column ",
                      "named twice"))
  unnamed_typed <- dup_typed
  unnamed_typed$name <- "unnamed-typed-identity"
  unnamed_typed$target$keys <- c(1L, 2L)
  expect_error(audit_validate_identities(list(unnamed_typed)),
               paste0("identity 'unnamed-typed-identity' is malformed: ",
                      "coordinate n_infections\\$total: a key names ",
                      "no column"))
})

test_that("a factor key column labels its coordinate as the engine matches it", {
  # The engine's declared key columns include factors (`abr` of the
  # resistance-rate slots, `factor` of `usage_density_rate_table`), which
  # serializeJSON preserves as factors; the engine reads a factor key by its
  # label (`.withheld_keys()`) and matches rows with `as.character`
  # (`.withheld_row_matches()`), so the audit labels rows the same way.
  expect_identical(audit_keys_text(c(abr = factor("vanco"))), "abr=vanco")
  slot <- data.frame(abr = factor(c("vanco", "coli")), total = c(4L, 7L),
                     stringsAsFactors = TRUE)
  values <- audit_cell_values(
    list(resistance_slot = slot), "resistance_slot", "", character(),
    slot_keys = list(resistance_slot = "abr"),
    layout_columns = audit_fx_layout,
    figure_axis_pieces = audit_fx_axis_pieces)
  expect_identical(sort(unique(values$row)), c("abr=coli", "abr=vanco"))
})

test_that("publishing a mark on a slot the dataset does not hold is refused", {
  # A fixture mark on a table the twin lacks would otherwise invent that
  # slot in the published side and trip the twin pairing guard, blaming the
  # fixture's shape for a wrong mark.
  twin <- list(n_patients = audit_fx_patients(25L))
  expect_error(audit_fx_publish(twin, list(audit_fx_mark("no_such_slot"))),
               "no slot", fixed = TRUE)
})

test_that("an index that lost its shape is refused where the engine refuses it, at every reading site", {
  # The engine reads a stored index through `.withheld_index_cells()`, which
  # refuses an index that is not the one it writes, or whose rows lost
  # `cell`, `table`, or `part`; splitting silently would drop such a row and
  # read it as marking nothing, letting a withheld figure stand unchecked.
  valid <- audit_fx_index(
    audit_fx_mark("n_infections", "total", c(inf_type = "bsi")))
  lost_table <- rbind(valid, data.frame(
    cell = 9L, table = NA_character_, part = NA_character_,
    key_column = NA_character_, key_value = NA_character_,
    stringsAsFactors = FALSE))
  wrong_names <- valid
  names(wrong_names) <- c("cell", "slot", "part", "key_column", "key_value")
  missing_column <- valid[, c("cell", "table", "part")]
  lost_cell <- valid
  lost_cell$cell[[1]] <- NA_integer_
  for (bad in list(lost_table, wrong_names, missing_column, lost_cell)) {
    expect_error(audit_index_cells(bad), class = "audit_malformed_index")
  }
  twin <- list(n_patients = audit_fx_patients(25L),
               n_infections = audit_fx_infections(17L))
  edition <- audit_fx_edition("bw500",
                              audit_fx_publish(twin, list(
                                audit_fx_mark("n_infections", "total",
                                              c(inf_type = "bsi")))),
                              twin, lost_table)
  expect_error(
    audit_fx_run(list(bw500 = edition), list()),
    class = "audit_malformed_index")
  # Coverage of a half-restored index keeps answering the intact marks, where
  # the engine's matcher skips such rows rather than refusing: the refusal
  # sits at the reading sites that enumerate or run the index.
  expect_true(audit_index_covers(lost_table, "n_infections", "total",
                                 c(inf_type = "bsi")))
})

test_that("the empty index reads as the engine's empty typed index, at both reading sites", {
  # `get_benchmark_data()` leaves `withheld = list()`; the engine answers no
  # cell for any empty index before the shape question
  # (`.withheld_index_cells()`, and `withheld_mark()` starts from the empty
  # typed index written by `withheld_index()`), so the audit reads such a
  # list as that 0-row index instead of handing `nrow()`'s `NULL` to the
  # next test.
  expect_identical(audit_validate_index(list()), audit_fx_index())
  expect_identical(audit_index_cells(list()), list())
  expect_false(audit_index_covers(list(), "n_patients", "", character()))
  empty_twin <- list(n_patients = audit_fx_patients(25L))
  expect_identical(
    audit_recoveries(
      list(overall = audit_fx_edition("overall", empty_twin, empty_twin,
                                      list())),
      list(), slot_keys = audit_fx_slot_keys,
      layout_columns = audit_fx_layout,
      figure_axis_pieces = audit_fx_axis_pieces),
    audit_empty_findings())
  # The engine's early return answers before the shape question: an index
  # that marks nothing marks nothing whatever its columns, so the wrong-
  # shape refusal belongs to non-empty indexes only.
  wrong_names_empty <- data.frame(nothing = character())
  expect_identical(audit_validate_index(wrong_names_empty),
                   wrong_names_empty)
  expect_identical(audit_index_cells(wrong_names_empty), list())
})

test_that("the coverage question answers in the engine's order", {
  # The engine answers an index that marks nothing and a query whose
  # `table` or `part` is not one non-missing string before it reads any
  # keys (`withheld_is_withheld()`, `R/calc-api.R:2590-2593` at the pin),
  # and the audit stands its own keys gate behind both answers. A
  # non-empty index that is no data frame is a shape only a direct call
  # can hand coverage, and is refused with the reading sites' class.
  expect_false(audit_index_covers(audit_fx_index(), "n_patients", "",
                                  c(inf_type = 3L)))
  expect_false(audit_index_covers(list(), "n_patients", "", "bsi"))
  part_mark <- audit_fx_index(
    audit_fx_mark("n_infections", "total", c(inf_type = "bsi")))
  expect_false(audit_index_covers(part_mark, NA_character_, "", character()))
  expect_false(audit_index_covers(part_mark, "n_infections",
                                  NA_character_, character()))
  expect_false(audit_index_covers(part_mark, c("n_infections", "n_patients"),
                                  "", character()))
  expect_false(audit_index_covers(part_mark, "n_infections",
                                  c("total", "q1"), character()))
  expect_error(audit_index_covers(list(1), "n_patients", "", character()),
               class = "audit_malformed_index")
})

test_that("a later edition's malformed index is refused before any figure is read", {
  # The core answers each edition's dataset question — the stored index and
  # the twin pairing — before any figure is read, as the entry does: the
  # first edition's cells must not let the printed-equal scan read a later
  # edition's malformed index into an error of its own.
  twin <- list(n_patients = audit_fx_patients(25L))
  mark <- audit_fx_mark("n_patients")
  err <- expect_error(
    audit_recoveries(
      list(good = audit_fx_edition(
             "good", audit_fx_publish(twin, list(mark)), twin,
             audit_fx_index(mark)),
           broken = audit_fx_edition("broken", twin, NULL, list(1))),
      list(), slot_keys = audit_fx_slot_keys,
      layout_columns = audit_fx_layout,
      figure_axis_pieces = audit_fx_axis_pieces),
    class = "audit_malformed_index")
  expect_match(conditionMessage(err), "broken", fixed = TRUE)
})

test_that("an edition with two withheld cells is enumerated under both", {
  twin <- list(n_departments = 4L,
               n_infections = audit_fx_infections(17L))
  marks <- list(audit_fx_mark("n_departments"),
                audit_fx_mark("n_infections", "total", c(inf_type = "bsi")))
  edition <- audit_fx_edition("bw500", audit_fx_publish(twin, marks), twin,
                              do.call(audit_fx_index, marks))
  findings <- audit_fx_run(list(bw500 = edition), list())
  expect_identical(findings$cell, c(1L, 2L))
  expect_identical(findings$measure, c("n_departments", "total"))
})

test_that("the findings carry the index's own cell identifier, not an enumeration position", {
  # A stored index numbers its cells as `withheld_mark()` recorded them; the
  # findings name a cell by that identifier, so a report line points back at
  # the index row it was read from — whatever numbers the index carries and
  # whether an earlier cell produced findings at all.
  twin <- list(n_infections = audit_fx_infections(17L))
  marks <- list(
    audit_fx_mark("n_cases", cell = 4L),
    audit_fx_mark("n_infections", "total", c(inf_type = "bsi"), cell = 7L))
  # The cell 4 mark sits in the index beside cell 7; the published dataset
  # blanks only what the twin holds, so the enumeration must still read cell
  # 7's own identifier, not its position behind a skipped cell.
  edition <- audit_fx_edition("bw500", audit_fx_publish(twin, list(marks[[2]])),
                              twin, do.call(audit_fx_index, marks))
  findings <- audit_fx_run(list(bw500 = edition), list())
  expect_identical(nrow(findings), 1L)
  expect_identical(findings$cell, 7L)
})

# --- The twin pairing guard --------------------------------------------------

test_that("a twin from another calculation aborts the edition it was paired with", {
  # The published dataset of one edition standing beside the twin of another
  # would fabricate true values silently; the guard names the edition and the
  # first mismatches instead.
  a <- list(n_patients = audit_fx_patients(17L),
            n_infections = audit_fx_infections(17L))
  b <- list(n_patients = audit_fx_patients(17L),
            n_infections = audit_fx_infections(17L, n_si = 999L))
  marks <- list(audit_fx_mark("n_patients"))
  edition <- audit_fx_edition(
    "bw500", audit_fx_publish(a, marks), b,
    do.call(audit_fx_index, marks))
  err <- expect_error(
    audit_fx_run(list(bw500 = edition), list()),
    class = "audit_twin_mismatch")
  expect_match(conditionMessage(err), "bw500")
  expect_match(conditionMessage(err), "n_infections", fixed = TRUE)
})

test_that("a twin with different dataset options aborts even where every value agrees", {
  published <- list(n_patients = audit_fx_patients(5L),
                    metadata = list(dataset_options = list(period = "q1")))
  twin <- list(n_patients = audit_fx_patients(5L),
               metadata = list(dataset_options = list(period = "q2")))
  edition <- audit_fx_edition("bw500", published, twin, audit_fx_index())
  expect_error(
    audit_fx_run(list(bw500 = edition), list()),
    class = "audit_twin_mismatch")
})

# --- The declared identities against the run ----------------------------------

test_that("identity edition names the run does not supply are warned, naming every one", {
  identities <- list(
    list(name = "one", total = list(edition = "overall"),
         components = list(list(edition = "bw1000"),
                           list(edition = "ga-rest"))),
    list(name = "two", total = list(edition = "ga28"), components = list()))
  supplied <- list(overall = list(name = "overall"),
                   bw1000 = list(name = "bw1000"))
  warn <- NULL
  withCallingHandlers(
    audit_check_identity_editions(supplied, identities),
    warning = function(w) {
      warn <<- w
      invokeRestart("muffleWarning")
    })
  expect_s3_class(warn, "audit_identity_edition_missing")
  warning_text <- conditionMessage(warn)
  expect_match(warning_text, "ga-rest", fixed = TRUE)
  expect_match(warning_text, "ga28", fixed = TRUE)
  expect_silent(audit_check_identity_editions(
    c(supplied, list("ga-rest" = list(name = "ga-rest"),
                     "ga28" = list(name = "ga28"))), identities))
})

test_that("an identity that names no concrete coordinate is refused before any figure is read", {
  # An identity is a statement about one figure at a time: a part or table
  # that stands for nothing, or a key that names no column, cannot name a
  # figure, and the audit refuses it by name rather than crash mid-run or
  # read a different coordinate than the identity means.
  bad_part <- list(
    name = "null-part",
    target = list(table = "n_infections", part = NULL,
                  keys = c(inf_type = "bsi")),
    total = list(edition = "overall", table = "n_infections", part = "total",
                 keys = c(inf_type = "bsi")),
    components = list())
  unnamed_key <- list(
    name = "unnamed-key",
    target = list(table = "n_infections", part = "total", keys = "bsi"),
    total = list(edition = "overall", table = "n_infections", part = "total",
                 keys = c(inf_type = "bsi")),
    components = list())
  integer_key <- list(
    name = "integer-key",
    target = list(table = "n_infections", part = "total",
                  keys = c(inf_type = 3L)),
    total = list(edition = "overall", table = "n_infections", part = "total",
                 keys = c(inf_type = "bsi")),
    components = list())
  for (identity in list(bad_part, unnamed_key, integer_key)) {
    err <- expect_error(audit_validate_identities(list(identity)),
                        class = "audit_identity_spec")
    expect_match(conditionMessage(err), identity$name, fixed = TRUE)
  }
  expect_error(
    audit_fx_run(audit_fx_division(overall_n = 25L), list(bad_part)),
    class = "audit_identity_spec")
  expect_null(audit_validate_identities(audit_fx_identities))
})

test_that("a coordinate spec holding a missing text is refused, not crashed on", {
  # `nzchar(NA_character_)` answers TRUE on R 4.6, so a missing name, table,
  # part or edition passes the emptiness checks and reaches the next reading
  # site unclassified; a missing text names no figure, and the malformed
  # identity's refusal is its own.
  base <- list(
    name = "na-shape",
    target = list(table = "n_infections", part = "total",
                  keys = c(inf_type = "bsi")),
    total = list(edition = "overall", table = "n_infections", part = "total",
                 keys = c(inf_type = "bsi")),
    components = list())
  na_name <- base
  na_name$name <- NA_character_
  na_part <- base
  na_part$target$part <- NA_character_
  na_table <- base
  na_table$target$table <- NA_character_
  na_edition <- base
  na_edition$total$edition <- NA_character_
  for (bad in list(na_name, na_part, na_table, na_edition)) {
    expect_error(audit_validate_identities(list(bad)),
                 class = "audit_identity_spec")
  }
})

test_that("identity keys the engine's `.withheld_keys()` takes are normalized, not refused", {
  # A key value left unrecorded arrives as a bare `NA`, hence logical, and
  # a sourced identity may carry factor keys; the engine takes both, so the
  # audit normalizes them before its gates read them. An integer key stays
  # refused, and the refusal names the identity and the coordinate.
  id <- list(
    name = "na-key-identity",
    target = list(table = "n_infections", part = "total",
                  keys = c(inf_type = NA)),
    total = list(edition = "overall", table = "n_infections", part = "total",
                 keys = c(inf_type = factor("bsi"))),
    components = list())
  expect_null(audit_validate_identities(list(id)))
  normalized <- audit_normalize_identities(list(id))
  expect_identical(normalized[[1]]$target$keys, c(inf_type = NA_character_))
  expect_identical(normalized[[1]]$total$keys, c(inf_type = "bsi"))
  integer_id <- id
  integer_id$target$keys <- c(inf_type = 3L)
  expect_error(audit_validate_identities(list(integer_id)),
               class = "audit_identity_spec")
  expect_error(audit_validate_identities(list(integer_id)),
               paste0("identity 'na-key-identity' is malformed: coordinate ",
                      "n_infections\\$total: its keys are not character"))
})

test_that("an identity that matched no withheld cell in the run is reported, not silent", {
  divisions <- audit_fx_division(overall_n = 25L)
  inert <- list(
    name = "ga-rest-n-patients",
    target = list(table = "n_departments", part = "", keys = character()),
    total = list(edition = "overall", table = "n_patients", part = "total",
                 keys = character()),
    components = list())
  warn <- NULL
  withCallingHandlers(
    audit_fx_run(divisions, list(inert)),
    warning = function(w) {
      if (inherits(w, "audit_identity_unused")) {
        warn <<- w
      }
      invokeRestart("muffleWarning")
    })
  expect_s3_class(warn, "audit_identity_unused")
  expect_match(conditionMessage(warn), "ga-rest-n-patients", fixed = TRUE)
  expect_silent(audit_fx_run(divisions, audit_fx_identities))
})

test_that("an identity targeting a non-integer figure is refused; a whole count passes", {
  density_twin <- list(birth_weight_figure = audit_fx_density_figure())
  density_edition <- audit_fx_edition(
    "overall", density_twin, density_twin, audit_fx_index())
  density_identity <- list(
    name = "density-bin-400",
    target = list(table = "birth_weight_figure", part = "density",
                  keys = c(birth_weight = "400")),
    total = list(edition = "overall", table = "birth_weight_figure",
                 part = "density", keys = c(birth_weight = "400")),
    components = list())
  expect_error(
    audit_check_identity_targets(
      list(overall = density_edition), list(density_identity),
      slot_keys = audit_fx_slot_keys, layout_columns = audit_fx_layout,
      figure_axis_pieces = audit_fx_axis_pieces),
    class = "audit_identity_target_not_integer")

  count_twin <- list(n_patients = audit_fx_patients(25L))
  count_edition <- audit_fx_edition(
    "overall", count_twin, count_twin, audit_fx_index())
  count_identity <- list(
    name = "division-n-patients",
    target = list(table = "n_patients", part = "total", keys = character()),
    total = list(edition = "overall", table = "n_patients", part = "total",
                 keys = character()),
    components = list())
  expect_silent(audit_check_identity_targets(
    list(overall = count_edition), list(count_identity),
    slot_keys = audit_fx_slot_keys, layout_columns = audit_fx_layout,
    figure_axis_pieces = audit_fx_axis_pieces))

  # A target column that is no number at all is refused by the same rule,
  # in the same check: skipping it would leave the identity silently inert,
  # `%% 1` never reached, and an inert identity indistinguishable from a
  # satisfied one. The one text measure stands where the whole-cell target
  # reads it: part marks on non-numeric columns already enumerate nothing.
  label_slot <- data.frame(abr = "vanco", label = "Alpha",
                           stringsAsFactors = FALSE)
  label_twin <- list(resistance_share_table = label_slot)
  label_edition <- audit_fx_edition("overall", label_twin, label_twin,
                                    audit_fx_index())
  label_identity <- list(
    name = "agent-label",
    target = list(table = "resistance_share_table", part = "",
                  keys = character()),
    total = list(edition = "overall", table = "resistance_share_table",
                 part = "", keys = character()),
    components = list())
  err <- expect_error(
    audit_check_identity_targets(
      list(overall = label_edition), list(label_identity),
      slot_keys = c(audit_fx_slot_keys,
                    list(resistance_share_table = "abr")),
      layout_columns = audit_fx_layout,
      figure_axis_pieces = audit_fx_axis_pieces),
    class = "audit_identity_target_not_integer")
  expect_match(conditionMessage(err), "agent-label", fixed = TRUE)
})

test_that("a non-integer target in a later edition than the first holding it is refused too", {
  # The check reads the target from every edition's twin that holds the
  # coordinate: stopping at the first would let an identity whose figure is
  # a quotient in one edition pass because another edition prints an integer
  # at the same coordinate.
  count_twin <- list(n_departments = 3L)
  fraction_twin <- list(n_departments = 0.5)
  identity <- list(
    name = "division-n-departments",
    target = list(table = "n_departments", part = "", keys = character()),
    total = list(edition = "count", table = "n_departments", part = "",
                 keys = character()),
    components = list())
  err <- expect_error(
    audit_check_identity_targets(
      list(
        count = audit_fx_edition("count", count_twin, count_twin,
                                 audit_fx_index()),
        fraction = audit_fx_edition("fraction", fraction_twin, fraction_twin,
                                    audit_fx_index())),
      list(identity),
      slot_keys = audit_fx_slot_keys, layout_columns = audit_fx_layout,
      figure_axis_pieces = audit_fx_axis_pieces),
    class = "audit_identity_target_not_integer")
  expect_match(conditionMessage(err), "division-n-departments", fixed = TRUE)
})

test_that("an identity whose target names no row, or several rows, is refused by name", {
  # A target must name the one figure the sum recovers: an identity reading
  # no figure or several compares a sum against the wrong coordinate, and a
  # silent inert or arbitrary-row identity is indistinguishable from a
  # satisfied one.
  twin <- list(n_infections = audit_fx_infections(17L))
  edition <- audit_fx_edition("overall", twin, twin, audit_fx_index())
  no_row <- list(
    name = "absent-row",
    target = list(table = "n_infections", part = "total",
                  keys = c(inf_type = "absent")),
    total = list(edition = "overall", table = "n_infections", part = "total",
                 keys = c(inf_type = "bsi")),
    components = list())
  several <- list(
    name = "several-rows",
    target = list(table = "n_infections", part = "total", keys = character()),
    total = list(edition = "overall", table = "n_infections", part = "total",
                 keys = c(inf_type = "bsi")),
    components = list())
  for (identity in list(no_row, several)) {
    err <- expect_error(
      audit_check_identity_targets(
        list(overall = edition), list(identity),
        slot_keys = audit_fx_slot_keys, layout_columns = audit_fx_layout,
        figure_axis_pieces = audit_fx_axis_pieces),
      class = "audit_identity_target")
    expect_match(conditionMessage(err), identity$name, fixed = TRUE)
  }
  expect_error(
    audit_check_identity_targets(
      list(overall = edition), list(no_row),
      slot_keys = audit_fx_slot_keys, layout_columns = audit_fx_layout,
      figure_axis_pieces = audit_fx_axis_pieces),
    class = "audit_identity_target_no_row")
  expect_error(
    audit_check_identity_targets(
      list(overall = edition), list(several),
      slot_keys = audit_fx_slot_keys, layout_columns = audit_fx_layout,
      figure_axis_pieces = audit_fx_axis_pieces),
    class = "audit_identity_target_multiple")
})

# --- Case-mix figures --------------------------------------------------------

audit_fx_figure_division <- function() {
  overall <- list(birth_weight_figure = audit_fx_figure(9, 1))
  bw1000 <- list(birth_weight_figure = audit_fx_figure(2, 0))
  bwrest <- list(birth_weight_figure = audit_fx_figure(3, 0))
  bw500 <- list(birth_weight_figure = audit_fx_figure(4, 0))
  ga24 <- list(birth_weight_figure = audit_fx_figure(4, 1))
  marks <- list(audit_fx_mark("birth_weight_figure", "frequency",
                              c(birth_weight_cat = "1000")))
  editions <- list(
    overall = audit_fx_edition("overall", overall, overall, audit_fx_index()),
    bw1000 = audit_fx_edition("bw1000", bw1000, bw1000, audit_fx_index()),
    bwrest = audit_fx_edition("bwrest", bwrest, bwrest, audit_fx_index()),
    bw500 = audit_fx_edition(
      "bw500", audit_fx_publish(bw500, marks), bw500,
      do.call(audit_fx_index, marks)),
    ga24 = audit_fx_edition("ga24", ga24, ga24, audit_fx_index()))
  list(
    editions = editions,
    identity = audit_fx_figure_identity(
      "bw-division-frequency-bin-1000", "overall", c("bw1000", "bwrest")))
}

test_that("a withheld figure bin is recovered by a per-bin division sum", {
  fx <- audit_fx_figure_division()
  findings <- audit_fx_run(fx$editions, list(fx$identity))
  recovered <- findings[findings$status == "recovered", ]
  expect_identical(nrow(recovered), 1L)
  expect_identical(recovered$identity, "bw-division-frequency-bin-1000")
  expect_identical(recovered$measure, "n")
  expect_identical(recovered$row, "1000")
  expect_identical(recovered$cell, 1L)
  expect_identical(recovered$true_value, 4)
  expect_identical(recovered$candidate, 4)
})

test_that("a withheld bin standing equal to another edition's printed bin is named at its full piece coordinate", {
  fx <- audit_fx_figure_division()
  findings <- audit_fx_run(fx$editions, list())
  row <- findings[findings$edition == "bw500" & findings$row == "1000", ]
  expect_identical(row$status, "printed-equal")
  expect_identical(
    row$given_by,
    "ga24: birth_weight_figure$frequency[birth_weight_cat=1000]")
})

test_that("a withheld figure bin the twin does not hold is reported, not skipped", {
  twin <- list(birth_weight_figure = audit_fx_figure(9, 1))
  marks <- list(audit_fx_mark("birth_weight_figure", "frequency",
                              c(birth_weight_cat = "2000")))
  edition <- audit_fx_edition("bw500", audit_fx_publish(twin, marks), twin,
                              do.call(audit_fx_index, marks))
  findings <- audit_fx_run(list(bw500 = edition), list())
  expect_identical(nrow(findings), 1L)
  expect_identical(findings$status, "figure-not-in-twin")
  expect_identical(
    findings$coordinate,
    "birth_weight_figure$frequency[birth_weight_cat=2000]")
})

test_that("a withheld coordinate on a table the twin does not hold produces no finding", {
  twin <- list(n_patients = audit_fx_patients(17L))
  marks <- list(audit_fx_mark("n_cases"))
  edition <- audit_fx_edition("bw500", twin, twin,
                              do.call(audit_fx_index, marks))
  findings <- audit_fx_run(list(bw500 = edition), list())
  expect_identical(nrow(findings), 0L)
})

test_that("two figure pieces sharing a measure name are matched piece by piece", {
  # A whole-figure mark's withheld rows are read per piece; a printed figure
  # from another piece of the same name must not answer for it.
  bw500 <- list(birth_weight_figure = list(
    location_parameters = data.frame(mean = 4, q1 = 2),
    extra = data.frame(mean = 4)))
  ga24 <- list(birth_weight_figure = list(
    location_parameters = data.frame(mean = 5, q1 = 2),
    extra = data.frame(mean = 4)))
  marks <- list(audit_fx_mark("birth_weight_figure"))
  edition <- audit_fx_edition("bw500", audit_fx_publish(bw500, marks), bw500,
                              do.call(audit_fx_index, marks))
  findings <- audit_fx_run(list(
    bw500 = edition,
    ga24 = audit_fx_edition("ga24", ga24, ga24, audit_fx_index())), list())
  mean_rows <- findings[findings$measure == "mean", ]
  loc <- mean_rows[mean_rows$piece == "location_parameters", ]
  extra <- mean_rows[mean_rows$piece == "extra", ]
  expect_identical(loc$status, "not-given-back")
  expect_identical(extra$status, "printed-equal")
  expect_identical(extra$given_by, "ga24: birth_weight_figure$extra")
})

# --- Printed-equal exactness --------------------------------------------------

test_that("a withheld figure standing equal to another edition's printed figure is named at its full coordinate", {
  # Without an identity to recover it, bw500's withheld bsi row still stands
  # equal to the gestational edition's printed row at 17 — the coincidence a
  # rest of zero turns into an exact recovery, reported under its own status
  # and named at the mark's own coordinate, not a composed measure path.
  findings <- audit_fx_run(
    audit_fx_division(overall_n = 25L, ga24_n = 17L), list())
  rows <- findings[findings$edition == "bw500" & findings$table == "n_infections", ]
  expect_identical(nrow(rows), 5L)
  expect_identical(rows$status, rep("printed-equal", 5L))
  expect_identical(rows$given_by, rep("ga24: n_infections[inf_type=bsi]", 5L))
})

test_that("an edition without a twin is reported under its own status, per cell", {
  twin <- list(n_patients = audit_fx_patients(17L),
               n_infections = audit_fx_infections(17L))
  marks <- list(audit_fx_mark("n_patients"),
                audit_fx_mark("n_infections", "total", c(inf_type = "bsi")))
  edition <- audit_fx_edition("bw500", audit_fx_publish(twin, marks), NULL,
                              do.call(audit_fx_index, marks))
  findings <- audit_fx_run(list(bw500 = edition), list())
  expect_identical(findings$status, rep("no-unwithheld-twin", 2L))
  expect_identical(findings$cell, c(1L, 2L))
  expect_true(all(is.na(findings$candidate)))
})

# --- Measure types the blanking keeps ------------------------------------------

# A table with the engine's shape plus a logical and a text measure: the
# engine blanks a whole row whatever the column's type, reads a logical
# measure as 1 and 0, and takes a part mark only for a numeric measure.
audit_fx_flags <- function(n_bsi, flagged) {
  data.frame(inf_type = c("bsi", "si"),
             total = c(n_bsi, 3L),
             flag = c(flagged, FALSE),
             notes = c("first", "second"),
             stringsAsFactors = FALSE)
}

test_that("a whole-row mark withholds a logical and a text measure; the logical reads as 1 and 0", {
  keys <- c(audit_fx_slot_keys, list(n_flags = "inf_type"))
  overall <- list(n_flags = audit_fx_flags(17L, TRUE))
  bw1000 <- list(n_flags = audit_fx_flags(8L, FALSE))
  bw500 <- list(n_flags = audit_fx_flags(17L, TRUE))
  marks <- list(audit_fx_mark("n_flags", "", c(inf_type = "bsi")))
  editions <- list(
    overall = audit_fx_edition(
      "overall", audit_fx_publish(overall, list(), slot_keys = keys),
      overall, audit_fx_index()),
    bw1000 = audit_fx_edition(
      "bw1000", audit_fx_publish(bw1000, list(), slot_keys = keys), bw1000,
      audit_fx_index()),
    bw500 = audit_fx_edition(
      "bw500", audit_fx_publish(bw500, marks, slot_keys = keys), bw500,
      do.call(audit_fx_index, marks)))
  findings <- audit_recoveries(
    editions, list(), slot_keys = keys, layout_columns = audit_fx_layout,
    figure_axis_pieces = audit_fx_axis_pieces)
  rows <- findings[findings$edition == "bw500", ]
  expect_identical(sort(rows$measure), c("flag", "notes", "total"))
  expect_identical(rows$true_value[rows$measure == "flag"], 1)
  expect_identical(rows$status[rows$measure == "flag"], "printed-equal")
  # The text measure stands withheld too, but no number was taken from it.
  expect_identical(rows$status[rows$measure == "notes"], "not-given-back")
  expect_true(is.na(rows$true_value[rows$measure == "notes"]))
})

test_that("a part mark naming a non-numeric measure withholds nothing and enumerates nothing", {
  # The engine refuses a part that names no numeric non-layout column, so no
  # published dataset can carry such a mark; where the audit is handed one
  # anyway, it must find no blank and enumerate no figure — never read a
  # text or logical column as a withheld measure.
  keys <- c(audit_fx_slot_keys, list(n_flags = "inf_type"))
  twin <- list(n_flags = audit_fx_flags(17L, TRUE))
  part_mark <- audit_blankable_columns(
    twin$n_flags, part = "flag", slot_keys = "inf_type",
    layout_columns = audit_fx_layout)
  expect_identical(part_mark, character())
  part_text <- audit_blankable_columns(
    twin$n_flags, part = "notes", slot_keys = "inf_type",
    layout_columns = audit_fx_layout)
  expect_identical(part_text, character())
  marks <- list(audit_fx_mark("n_flags", "flag", c(inf_type = "bsi")))
  edition <- audit_fx_edition(
    "bw500", audit_fx_publish(twin, marks, slot_keys = keys), twin,
    do.call(audit_fx_index, marks))
  findings <- audit_recoveries(
    list(bw500 = edition), list(), slot_keys = keys,
    layout_columns = audit_fx_layout,
    figure_axis_pieces = audit_fx_axis_pieces)
  expect_identical(nrow(findings), 0L)
})

# --- The structural key-column guard -------------------------------------------

# The key columns a coordinate text names, taken from the `[...]` bracket of
# `table$part[col=value,...]`.
audit_fx_coordinate_key_columns <- function(coordinate) {
  open <- regexpr("[", coordinate, fixed = TRUE)
  if (open < 0) {
    return(character())
  }
  pairs <- strsplit(substr(coordinate, open + 1, nchar(coordinate) - 1), ",",
                    fixed = TRUE)[[1]]
  sub("=.*$", "", pairs)
}

test_that("no finding names a coordinate keyed by a column the engine does not withhold that table by", {
  # A coordinate may name key columns only from the engine's declared key
  # columns of its table; a figure's axis piece is keyed by its first column,
  # which the axis-piece declaration pins. A key column invented by a measure
  # name or a fixture slip would check the wrong coordinate.
  keys <- c(audit_fx_slot_keys, list(n_flags = "inf_type"))
  allowed_key_columns <- function(table, piece, editions) {
    if (!is.null(keys[[table]]) && length(keys[[table]]) > 0L) {
      return(keys[[table]])
    }
    if (!is.na(piece) && piece %in% audit_fx_axis_pieces) {
      for (edition in editions) {
        slot <- edition$twin[[table]]
        if (!is.null(slot) && audit_fx_is_figure(slot) &&
            piece %in% names(slot)) {
          return(names(slot[[piece]])[[1]])
        }
      }
    }
    character()
  }
  division <- audit_fx_division(overall_n = 25L)
  figure <- audit_fx_figure_division()
  flags_twin <- list(n_flags = audit_fx_flags(17L, TRUE))
  flags_marks <- list(audit_fx_mark("n_flags", "", c(inf_type = "bsi")))
  flags_editions <- list(
    overall = audit_fx_edition("overall", flags_twin, flags_twin,
                               audit_fx_index()),
    bw500 = audit_fx_edition(
      "bw500", audit_fx_publish(flags_twin, flags_marks, slot_keys = keys),
      flags_twin, do.call(audit_fx_index, flags_marks)))
  runs <- list(
    list(editions = division,
         findings = audit_fx_run(division, audit_fx_identities)),
    list(editions = figure$editions,
         findings = audit_fx_run(figure$editions, list())),
    list(editions = flags_editions,
         findings = audit_recoveries(
           flags_editions, list(), slot_keys = keys,
           layout_columns = audit_fx_layout,
           figure_axis_pieces = audit_fx_axis_pieces)))
  checked <- 0L
  for (run in runs) {
    for (row_number in seq_len(nrow(run$findings))) {
      finding <- run$findings[row_number, ]
      allowed <- allowed_key_columns(finding$table, finding$piece,
                                     run$editions)
      named <- audit_fx_coordinate_key_columns(finding$coordinate)
      expect_true(all(named %in% allowed),
                  info = finding$coordinate)
      checked <- checked + 1L
    }
  }
  expect_true(checked > 0L)
  # The infections table is keyed by `inf_type` only: a finding on it names
  # that column and no measure's name stands in its place.
  infections <- runs[[1]]$findings[runs[[1]]$findings$table == "n_infections", ]
  expect_true(nrow(infections) > 0L)
  expect_true(all(vapply(
    infections$coordinate,
    function(coordinate) {
      all(audit_fx_coordinate_key_columns(coordinate) == "inf_type")
    },
    logical(1))))
})

# --- The summary and the CSV ---------------------------------------------------

test_that("the summary counts each status per edition, the numbers the rehearsal record cites", {
  findings <- audit_fx_run(audit_fx_division(overall_n = 25L),
                           audit_fx_identities)
  summary <- audit_summary(findings)
  expect_identical(nrow(summary), 2L)
  expect_identical(summary$count[summary$status == "recovered"], 1L)
  expect_identical(summary$count[summary$status == "not-given-back"], 4L)
  expect_true(all(summary$edition == "bw500"))
})

test_that("the findings CSV is written LF, UTF-8 without a byte-order mark", {
  findings <- audit_fx_run(audit_fx_division(overall_n = 25L),
                           audit_fx_identities)
  path <- withr::local_tempfile(fileext = ".csv")
  audit_write_csv(findings, path)
  bytes <- readBin(path, what = "raw", n = file.info(path)$size)
  expect_false(identical(bytes[1:3], as.raw(c(0xef, 0xbb, 0xbf))))
  expect_false(13L %in% as.integer(bytes))
  lines <- readLines(path)
  expect_identical(lines[[1]], paste(
    "edition", "cell", "table", "part", "coordinate", "measure", "piece",
    "row", "true_value", "status", "identity", "candidate", "given_by",
    sep = ","))
  expect_identical(length(lines), nrow(findings) + 1L)
})

# --- The example identity file over the example's editions ----------------------

test_that("the example identity file recovers the birth-weight divisions in the engine's shapes", {
  env <- new.env(parent = baseenv())
  source(audit_example, local = env)
  identities <- get("audit_identities", envir = env)
  fx_built <- function(name, patients, bsi, marks = list()) {
    twin <- list(n_patients = audit_fx_patients(patients),
                 n_infections = audit_fx_infections(bsi))
    audit_fx_edition(name, audit_fx_publish(twin, marks), twin,
                     do.call(audit_fx_index, marks))
  }
  editions <- list(
    overall = fx_built("overall", 25, 25),
    "bw1000-1499" = fx_built("bw1000-1499", 8, 8),
    "bw-rest" = fx_built("bw-rest", 0, 0),
    "ga28-31" = fx_built("ga28-31", 17, 20),
    "ga-rest" = fx_built("ga-rest", 8, 5),
    "bw500-999" = fx_built(
      "bw500-999", 17, 17,
      list(audit_fx_mark("n_patients", cell = 1L),
           audit_fx_mark("n_infections", "total", c(inf_type = "bsi"),
                        cell = 2L))))
  findings <- expect_silent(audit_fx_run(editions, identities))
  recovered <- findings[findings$status == "recovered", ]
  expect_identical(nrow(recovered), 2L)
  expect_setequal(recovered$identity,
                  c("bw-division-n-patients",
                    "bw-division-n-infections-by-type"))
  expect_identical(sort(recovered$cell), c(1L, 2L))
  expect_true(all(recovered$edition == "bw500-999"))
  patients <- recovered[recovered$table == "n_patients", ]
  expect_identical(
    patients$given_by,
    paste("overall: n_patients$total",
          "bw1000-1499: n_patients$total",
          "bw-rest: n_patients$total", sep = " - "))
  expect_identical(patients$true_value, 17)
  infections <- recovered[recovered$table == "n_infections", ]
  expect_identical(
    infections$given_by,
    paste("overall: n_infections$total[inf_type=bsi]",
          "bw1000-1499: n_infections$total[inf_type=bsi]",
          "bw-rest: n_infections$total[inf_type=bsi]", sep = " - "))
  # The quartiles and pooled mean of the withheld patient count stand equal
  # to the gestational edition's printed row — printed-equal, not recovered.
  expect_identical(sum(findings$status == "printed-equal"), 4L)
  expect_identical(nrow(findings), 6L)
})

# --- The engine declarations resolver ----------------------------------------------

test_that("the resolver refuses to invent the declarations without an installed engine", {
  skip_if(requireNamespace("neoipcr", quietly = TRUE),
          "the declarations path only arises without an installed engine")
  expect_error(audit_engine_declarations(), "neoipcr")
})

# --- The entry's argument parsing --------------------------------------------------

test_that("edition arguments are collected as they stand, and a trailing one is refused", {
  split <- audit_split_edition_args(
    c("--edition", "overall=p.json,t.json", "--output", "findings.csv"))
  expect_identical(split$editions, "overall=p.json,t.json")
  expect_identical(split$rest, c("--output", "findings.csv"))
  expect_identical(audit_split_edition_args(character())$editions,
                   character())
  expect_error(audit_split_edition_args(c("--edition")),
               class = "audit_edition_argument")
  expect_error(audit_split_edition_args(c("--output", "x.csv", "--edition")),
               class = "audit_edition_argument")
})

test_that("an edition spec splits at its first comma; the published path may not contain one", {
  # The principal investigator's form is `name=published,twin`: the first
  # comma after the name separates the published path, so a published path
  # cannot carry a comma; a twin path keeps any later commas.
  one <- audit_parse_edition_spec("overall=published.json")
  expect_identical(one$name, "overall")
  expect_identical(one$published, "published.json")
  expect_null(one$twin)
  pair <- audit_parse_edition_spec("bw-500=/a/published.json,/a/twin.json")
  expect_identical(pair$name, "bw-500")
  expect_identical(pair$published, "/a/published.json")
  expect_identical(pair$twin, "/a/twin.json")
  twin_comma <- audit_parse_edition_spec("bw=p.json,/a/b,c/twin.json")
  expect_identical(twin_comma$twin, "/a/b,c/twin.json")
  expect_error(audit_parse_edition_spec("overall"),
               class = "audit_edition_argument")
  expect_error(audit_parse_edition_spec("=published.json"),
               class = "audit_edition_argument")
  expect_error(audit_parse_edition_spec("overall="),
               class = "audit_edition_argument")
  expect_error(audit_parse_edition_spec("overall=,twin.json"),
               class = "audit_edition_argument")
  expect_error(audit_parse_edition_spec("overall=published.json,"),
               class = "audit_edition_argument")
})

test_that("a duplicated edition name is refused at collection, naming it", {
  expect_null(audit_check_edition_names(c("overall", "bw-500")))
  err <- expect_error(audit_check_edition_names(c("overall", "bw-500",
                                                  "overall")),
                      class = "audit_duplicate_edition")
  expect_match(conditionMessage(err), "overall", fixed = TRUE)
})

test_that("the entry refuses bad arguments before reading a single dataset", {
  help <- audit_run_entry("--help")
  expect_identical(help$status, 0L)
  expect_true(any(grepl("Usage:", help$output, fixed = TRUE)))
  no_editions <- audit_run_entry(character())
  expect_identical(no_editions$status, 2L)
  expect_true(any(grepl("Usage:", no_editions$output, fixed = TRUE)))
  # The trailing bare `--edition` and the duplicate name abort before any
  # file is read, so paths that do not exist still reach them.
  bare <- audit_run_entry("--edition")
  expect_identical(bare$status, 1L)
  duplicate <- audit_run_entry(c("--edition", "a=missing-published.json",
                                 "--edition", "a=also-missing.json"))
  expect_identical(duplicate$status, 1L)
  expect_true(any(grepl("duplicate", duplicate$output, ignore.case = TRUE)))
})

test_that("the entry reads twins and identities in the order that blames rightly", {
  skip_if_not_installed("neoipcr")
  twin <- list(n_patients = audit_fx_patients(25L),
               n_infections = audit_fx_infections(17L))
  marks <- list(audit_fx_mark("n_patients"))
  published <- audit_fx_publish(twin, marks)
  published$withheld <- do.call(audit_fx_index, marks)
  write_pair <- function(pub, tw) {
    published_path <- tempfile(fileext = ".json")
    twin_path <- tempfile(fileext = ".json")
    writeLines(jsonlite::serializeJSON(pub, pretty = FALSE), published_path)
    writeLines(jsonlite::serializeJSON(tw, pretty = FALSE), twin_path)
    c(published_path, twin_path)
  }
  write_identities <- function(body) {
    path <- tempfile(fileext = ".R")
    writeLines(c("audit_identities <- list(", body, ")"), path)
    path
  }
  # A twin whose printed figures disagree with its published side is blamed
  # before any identity is weighed against it: the pairing guard answers the
  # datasets, and only then do the identity checks read them.
  mismatched <- published
  tampered <- mismatched$n_infections
  tampered$total[[1]] <- tampered$total[[1]] + 7L
  mismatched$n_infections <- tampered
  paths <- write_pair(mismatched, twin)
  blame <- write_identities(paste0(
    "  list(name = 'blame-test', ",
    "target = list(table = 'n_patients', part = 'total', ",
    "keys = c(ward = 'no-such-ward')), ",
    "total = list(edition = 'overall', table = 'n_patients', ",
    "part = 'total', keys = character()), components = list())"))
  run <- audit_run_entry(c("--edition",
                           shQuote(paste0("overall=", paths[[1]], ",",
                                          paths[[2]])),
                           "--identities", shQuote(blame)))
  expect_identical(run$status, 1L)
  expect_true(any(grepl("does not match its published", run$output,
                        fixed = TRUE)))
  expect_false(any(grepl("no row of", run$output, fixed = TRUE)))
  # A malformed identity is refused with the malformed identity's refusal
  # through the entry too: the entry reads its datasets first, then runs
  # the identities through the same reading `audit_recoveries()` applies —
  # the NULL filter, the normalization, and the validation — before the
  # edition and target checks, so a broken identity never reaches a figure
  # check.
  paths <- write_pair(published, twin)
  malformed <- write_identities(paste0(
    "  list(name = 'malformed-component', ",
    "target = list(table = 'n_patients', part = 'total', ",
    "keys = character()), ",
    "total = list(edition = 'overall', table = 'n_patients', ",
    "part = 'total', keys = character()), components = 'not a list')"))
  run <- audit_run_entry(c("--edition",
                           shQuote(paste0("overall=", paths[[1]], ",",
                                          paths[[2]])),
                           "--identities", shQuote(malformed)))
  expect_identical(run$status, 1L)
  expect_true(any(grepl("malformed", run$output, fixed = TRUE)))
})
