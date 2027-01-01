# The withheld-recovery audit of the rehearsal's datasets: the core under
# `reports/common/audit-withheld.R` reads a published dataset (its `withheld`
# index and blanked cells) beside the unwithheld twin of the same calculation,
# and reports every withheld figure the printed figures give back exactly.
# The fixtures are synthetic and in the engine's real shapes — one-row summary
# tibbles with a `total` column, the infections-by-type table keyed `inf_type`
# with its count column `total`, case-mix figures with their axis pieces, and
# scalar counts — provided by `helper-audit-fixtures.R`; the pins against the
# installed engine stand in `test-audit-engine-pins.R`, which requires the
# engine rather than skipping without it. One fixture plants a leak, which the
# audit must catch.

audit_common <- "../../common"
if (!dir.exists(audit_common)) {
  audit_common <- "reports/common"
}
source(file.path(audit_common, "audit-withheld.R"), local = TRUE)

# The entry script and the Reference Reports' list of identities:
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
      rlang::abort(sprintf("cannot find %s above %s", relative, dir),
                   class = "audit_fixture_path")
    }
    dir <- parent
  }
}
audit_entry <- audit_resolve("scripts/Audit-WithheldRecoveries.R")
audit_list <- audit_resolve("scripts/audit-identities.R")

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

# The five editions of the fixture, four by birth weight and one by gestational
# age, every figure standing at the edition's own count, except where a mark
# withholds. The overall edition prints its row; bw500's row is withheld by a
# whole-row mark; bw1000 and bwrest print.
audit_fx_division <- function(overall_n, rest_prints = TRUE,
                              bw1000_withheld = FALSE, ga24_n = 21,
                              bw500_part = "", ga24_withheld = FALSE) {
  bw500_marks <- list(audit_fx_mark("n_infections", bw500_part,
                                    c(inf_type = "bsi")))
  bw1000_marks <- if (bw1000_withheld)
    list(audit_fx_mark("n_infections", "", c(inf_type = "bsi")))
  else list()
  bwrest_marks <- if (!rest_prints)
    list(audit_fx_mark("n_infections", "total", c(inf_type = "bsi")))
  else list()
  ga24_marks <- if (ga24_withheld)
    list(audit_fx_mark("n_infections", "", c(inf_type = "bsi")))
  else list()

  editions <- list(
    list(name = "overall", count = overall_n, patients = overall_n,
         marks = list()),
    list(name = "bw500", count = 17L, patients = 17L, marks = bw500_marks),
    list(name = "bw1000", count = 8L, patients = 8L, marks = bw1000_marks),
    list(name = "bwrest", count = 0L, patients = 0L, marks = bwrest_marks),
    list(name = "ga24", count = ga24_n, patients = ga24_n,
         marks = ga24_marks))
  built <- lapply(editions, function(e) {
    twin <- list(n_patients = audit_fx_patients(e$patients),
                 n_infections = audit_fx_infections(e$count))
    audit_fx_pair(e$name, twin, e$marks)
  })
  names(built) <- vapply(built, function(e) e$name, character(1))
  built
}

# The identity that most tests give the audit over these editions.
audit_fx_identities <- list(
  list(
    name = "bw-division-n-infections-bsi",
    target = list(edition = "bw500", table = "n_infections", part = "total",
                  keys = c(inf_type = "bsi")),
    total = list(edition = "overall", table = "n_infections", part = "total",
                 keys = c(inf_type = "bsi")),
    components = list(
      list(edition = "bw1000", table = "n_infections", part = "total",
           keys = c(inf_type = "bsi")),
      list(edition = "bwrest", table = "n_infections", part = "total",
           keys = c(inf_type = "bsi")))))

audit_fx_run <- function(editions, identities,
                         printed_equal = TRUE,
                         slot_keys = audit_fx_slot_keys) {
  audit_recoveries(
    editions, identities,
    slot_keys = slot_keys, layout_columns = audit_fx_layout,
    figure_axis_pieces = audit_fx_axis_pieces,
    printed_equal = printed_equal)
}

audit_fx_figure_identity <- function(name, total_edition, component_editions,
                                      bin = "1000") {
  coord <- function(edition) {
    list(edition = edition, table = "birth_weight_figure",
         part = "frequency", keys = c(birth_weight_cat = bin))
  }
  list(
    name = name,
    target = list(edition = "bw500", table = "birth_weight_figure",
                  part = "frequency", keys = c(birth_weight_cat = bin)),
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

test_that("a multi-key identity reaches its row whichever order it names the keys in", {
  # The engine reads a coordinate's keys as a set (the coverage rule of the
  # test above) and declares multi-key slots of its own, so a reader who
  # lists a two-key coordinate in another order than the declarations
  # enumerate it must reach the same row, not silently check nothing. The
  # pair is stored-shape here — the engine declares no two-key table this
  # file's fixtures hold, so the marks stay hand-built as for every stored
  # shape — and the caller injects the slot-key map as it does in every run.
  profile <- data.frame(
    inf_type = c("bsi", "bsi", "si"),
    abr = c("MEM", "NONE", "CAZ"),
    total = c(17L, 0L, 5L),
    stringsAsFactors = FALSE)
  slot_keys <- c(audit_fx_slot_keys,
                 list(resistance_profile = c("inf_type", "abr")))
  all_twin <- list(resistance_profile = profile)
  marks <- list(
    audit_fx_mark("resistance_profile", "total",
                  c(inf_type = "bsi", abr = "MEM")),
    audit_fx_mark("resistance_profile", "total",
                  c(abr = "CAZ", inf_type = "si"), cell = 2L))
  editions <- list(
    overall = audit_fx_pair("overall", all_twin, marks, slot_keys = slot_keys),
    all = audit_fx_edition("all", all_twin, all_twin, audit_fx_index()))
  withheld_coord <- function(keys) {
    list(edition = "overall", table = "resistance_profile", part = "total",
         keys = keys)
  }
  printed_coord <- function(keys) {
    list(edition = "all", table = "resistance_profile", part = "total",
         keys = keys)
  }
  identities <- list(
    list(name = "forward",
         target = withheld_coord(c(inf_type = "bsi", abr = "MEM")),
         total = printed_coord(c(inf_type = "bsi", abr = "MEM")),
         components = list(printed_coord(c(inf_type = "bsi", abr = "NONE")))),
    list(name = "reversed",
         target = withheld_coord(c(abr = "CAZ", inf_type = "si")),
         total = printed_coord(c(abr = "CAZ", inf_type = "si")),
         components = list(printed_coord(c(abr = "NONE", inf_type = "bsi")))))
  findings <- audit_recoveries(
    editions, identities, slot_keys = slot_keys,
    layout_columns = audit_fx_layout,
    figure_axis_pieces = audit_fx_axis_pieces, printed_equal = TRUE)
  recovered <- findings[findings$status == "recovered", ]
  expect_identical(sort(recovered$identity), c("forward", "reversed"))
  expect_identical(recovered$candidate[recovered$identity == "forward"], 17)
  expect_identical(recovered$candidate[recovered$identity == "reversed"], 5)
})

test_that("an identity naming its row by part of the key is credited like one naming it in full", {
  # `audit_check_identity_targets()` accepts a target that names its one row
  # by a subset of the slot's key columns, as `withhold_cells()` does; the
  # credit must reach the same row through that subset. Compared against the
  # key text over every declared key column, a partial key never equals the
  # row's full text: the withheld figure stands reported `not-given-back`
  # and the identity is warned away as having checked nothing.
  profile <- data.frame(
    inf_type = c("bsi", "bsi", "si"),
    abr = c("MEM", "NONE", "CAZ"),
    total = c(17L, 0L, 5L),
    stringsAsFactors = FALSE)
  slot_keys <- c(audit_fx_slot_keys,
                 list(resistance_profile = c("inf_type", "abr")))
  all_twin <- list(resistance_profile = profile)
  marks <- list(audit_fx_mark("resistance_profile", "total",
                              c(inf_type = "si", abr = "CAZ")))
  editions <- list(
    overall = audit_fx_pair("overall", all_twin, marks, slot_keys = slot_keys),
    all = audit_fx_edition("all", all_twin, all_twin, audit_fx_index()))
  partial <- list(
    name = "partial-abr",
    target = list(edition = "overall", table = "resistance_profile",
                  part = "total", keys = c(abr = "CAZ")),
    total = list(edition = "all", table = "resistance_profile",
                 part = "total", keys = c(abr = "CAZ")),
    components = list())
  findings <- NULL
  warn <- NULL
  withCallingHandlers(
    findings <- audit_recoveries(
      editions, list(partial), slot_keys = slot_keys,
      layout_columns = audit_fx_layout,
      figure_axis_pieces = audit_fx_axis_pieces, printed_equal = TRUE),
    warning = function(w) {
      if (inherits(w, "audit_identity_unused")) {
        warn <<- w
        invokeRestart("muffleWarning")
      }
    })
  expect_null(warn)
  expect_identical(nrow(findings), 1L)
  expect_identical(findings$status, "recovered")
  expect_identical(findings$identity, "partial-abr")
  expect_identical(findings$true_value, 5)
})

test_that("a key column named twice is refused, not signed twice", {
  # `.withheld_key_names()` in neoipcr's R/calc-api.R refuses a repeated key
  # name: a name given twice locates no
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
  # `.withheld_keys()` in neoipcr's R/calc-api.R runs its name checks
  # (`.withheld_key_names()`) before the non-character type refusal: a key
  # vector both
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

# A pair as neoipcr calculates it, from the reference of the withheld bases:
# `calculate_unwithheld_reference_data()` leaves out what an edition of a
# birth-weight class or gestational-age range withholds, and keeps what the
# calculation withholds whatever the edition (API-DESIGN.md §13.10.4). So the
# twin withholds the overall rate of surgical site infections here, and the
# published dataset one incidence row more.
audit_fx_control_pair <- function() {
  twin <- neoipcr::withhold_cells(
    withheld_base()$ref, "ssi_rate_table",
    keys = c(row_kind = "overall", level = NA, parent_group = NA))
  published <- neoipcr::withhold_cells(
    twin, "incidence_density_rate_table", keys = c(inf = "nec"))
  twin$metadata$edition_withholding <- "unwithheld"
  audit_fx_edition("overall", published, twin, published$withheld)
}

audit_fx_run_engine <- function(editions, identities = list()) {
  do.call(audit_recoveries,
          c(list(editions, identities), audit_engine_declarations()))
}

test_that("a figure the twin withholds too is reported as not checked, never as not given back", {
  edition <- audit_fx_control_pair()
  expect_length(audit_twin_mismatches(edition$published, edition$twin), 0L)
  findings <- audit_fx_run_engine(list(overall = edition))
  # The incidence row is withheld in the published dataset alone, so the twin
  # holds its true values.
  own <- findings[findings$table == "incidence_density_rate_table", ]
  expect_identical(own$true_value[own$measure == "n"],
                   as.numeric(withheld_base()$ref$incidence_density_rate_table$n[
                     withheld_base()$ref$incidence_density_rate_table$inf ==
                       "nec"]))
  expect_false("not-checked" %in% own$status)
  # Every cell the twin's index names is one whose true value the audit does
  # not have, each of them reported.
  shared <- findings[
    findings$cell %in% unique(edition$twin$withheld$cell), ]
  expect_setequal(shared$cell, unique(edition$twin$withheld$cell))
  expect_identical(unique(shared$status), "not-checked")
  expect_true(all(is.na(shared$true_value)))
})

test_that("what the calculation withholds of few departments is reported as not checked", {
  # This reference withholds the category of vancomycin resistance by itself.
  # The operations are withheld with their totals, as the calculation does.
  dataset <- withheld_base("rare")$ref
  expect_identical(unique(dataset$withheld$key_value), "vre")
  dataset <- neoipcr::withhold_cells(dataset, "surgery_rate_table",
                                     keys = c(pro_cat = "overall"))
  for (slot in c("n_surgical_departments", "n_surgical_patients",
                 "n_surgical_procedures")) {
    dataset <- neoipcr::withhold_cells(dataset, slot)
  }
  twin <- dataset
  twin$metadata$edition_withholding <- "unwithheld"
  findings <- audit_fx_run_engine(list(
    overall = audit_fx_edition("overall", dataset, twin, dataset$withheld)))
  expect_setequal(setdiff(findings$cell, 0L), unique(dataset$withheld$cell))
  expect_identical(unique(findings$status), "not-checked")
})

test_that("an identity on a row that its table does not hold beside a removal without a key is warned of", {
  # The engine records without a key that it may have taken rows out of a
  # table, so that the index does not name them. A row that is missing there
  # was taken, or its key is mistyped, and nothing tells the two apart.
  dataset <- function(marks, rows = 1:2) {
    twin <- list(n_infections = data.frame(
      inf_type = c("bsi", "hap"), total = c(5L, 3L))[rows, ])
    twin$withheld <- do.call(audit_fx_index, marks)
    list(overall = audit_fx_edition("overall", twin, twin, twin$withheld))
  }
  at <- function(type) {
    list(edition = "overall", table = "n_infections", part = "total",
         keys = c(inf_type = type))
  }
  check <- function(editions, target = "bsi", total = "hap", component = "bsi") {
    audit_check_identity_targets(
      editions, list(list(name = "sum", target = at(target), total = at(total),
                          components = list(at(component)))),
      audit_fx_slot_keys, audit_fx_layout, audit_fx_axis_pieces)
  }
  removal <- list(audit_fx_mark("n_infections", "row_removed"))
  editions <- dataset(removal)
  expect_silent(check(editions))
  for (role in c("target", "total", "component")) {
    said <- tryCatch({
      do.call(check, c(list(editions), stats::setNames(list("nec"), role)))
      "no warning"
    }, audit_identity_row_absent = conditionMessage)
    expect_match(said, "identity 'sum'", fixed = TRUE, label = role)
    expect_match(said, "n_infections$total[inf_type=nec]", fixed = TRUE,
                 label = role)
  }
  # An index that names the row says that it was taken.
  expect_silent(check(dataset(list(
    audit_fx_mark("n_infections", "row_removed", c(inf_type = "nec")))),
    total = "nec"))
  # A table taken whole holds nothing that a key could have found.
  expect_silent(check(dataset(removal, rows = 0L), total = "nec"))
  # Without a removal, the key names no figure, which is refused.
  expect_error(check(dataset(list()), total = "nec"),
               class = "audit_identity_target_no_row")
})

test_that("each removal that the engine records is reported, and an identity may name its rows", {
  edition <- audit_fx_control_pair()
  target <- list(edition = "overall", table = "resistance_test_rate_table",
                 part = "n", keys = c(cond = "routine", abr = "mrsa"))
  identity <- list(
    name = "removed-row", target = target,
    total = list(edition = "overall", table = "incidence_density_rate_table",
                 part = "n", keys = c(inf = "hap")),
    components = list())
  expect_no_error(do.call(
    audit_check_identity_targets,
    c(list(list(overall = edition), list(identity)),
      audit_engine_declarations())))
  findings <- audit_fx_run_engine(list(overall = edition))
  removed <- findings[findings$part == "row_removed", ]
  # The first five go whole. For the two detection tables, the engine records a
  # removal whether or not a row went.
  expect_setequal(
    removed$table,
    c("abr_infection_rate_table", "abr_infection_rate_ontology_table",
      "infectious_agent_resistance_rate_table",
      "infectious_agent_resistance_rate_ontology_table",
      "resistance_test_rate_table",
      "infectious_agent_detection_rate_per_agent_table",
      "infectious_agent_detection_rate_per_agent_ontology_table"))
  expect_identical(unique(removed$status), "not-checked")
})

test_that("arithmetic that reaches a figure the twin withholds too is named beside it", {
  # The audit cannot weigh the value, and says that there is one.
  edition <- audit_fx_control_pair()
  reference <- withheld_base()$ref$incidence_density_rate_table
  identity <- list(
    name = "ssi-from-printed-counts",
    target = list(edition = "overall", table = "ssi_rate_table",
                  part = "n_ssi",
                  keys = c(row_kind = "overall", level = NA_character_,
                           parent_group = NA_character_)),
    total = list(edition = "overall", table = "incidence_density_rate_table",
                 part = "n", keys = c(inf = "hap")),
    components = list())
  findings <- audit_fx_run_engine(list(overall = edition), list(identity))
  hit <- findings[findings$table == "ssi_rate_table" &
                    findings$measure %in% "n_ssi" &
                    grepl("row_kind=overall", findings$row, fixed = TRUE), ]
  expect_identical(hit$status, "not-checked")
  expect_identical(hit$identity, "ssi-from-printed-counts")
  expect_identical(hit$candidate, as.numeric(reference$n[reference$inf == "hap"]))
  expect_match(hit$given_by, "incidence_density_rate_table$n", fixed = TRUE)
})

test_that("a removal without a key leaves the rows that stand printed and audited", {
  # neoipcr records under no key that rows left a table which keeps others.
  # The counts of the rows that stay are printed, and one of them that stands
  # blank without a mark is as withheld as any.
  slot <- "infectious_agent_detection_rate_per_agent_table"
  twin <- withheld_base()$ref[c(slot, "incidence_density_rate_table")]
  published <- twin
  agents <- published[[slot]]
  agents$n_hap[[2]] <- NA
  published[[slot]] <- agents
  published$withheld <- audit_fx_index(
    audit_fx_mark(slot, "row_removed"),
    audit_fx_mark("incidence_density_rate_table", "n", c(inf = "nec")))
  incidence <- published$incidence_density_rate_table
  incidence$n[incidence$inf == "nec"] <- NA
  published$incidence_density_rate_table <- incidence
  row_keys <- function(i) c(node_id = as.character(agents$node_id[[i]]),
                            group = as.character(agents$group[[i]]))
  identity <- list(
    name = "over-a-standing-row",
    target = list(edition = "overall", part = "n", keys = c(inf = "nec"),
                  table = "incidence_density_rate_table"),
    total = list(edition = "overall", table = slot, part = "n_hap",
                 keys = row_keys(1L)),
    components = list())
  findings <- audit_fx_run_engine(
    list(overall = audit_fx_edition("overall", published, twin,
                                    published$withheld)),
    list(identity))
  expect_identical(
    findings$candidate[findings$table == "incidence_density_rate_table"],
    as.numeric(agents$n_hap[[1]]))
  blank <- findings[findings$cell == 0L, ]
  expect_identical(blank$measure, "n_hap")
  expect_identical(blank$true_value, as.numeric(twin[[slot]]$n_hap[[2]]))
})

test_that("a figure the published dataset blanks without a mark of its own is audited", {
  # The engine blanks a withheld row's numbers of departments and patients in
  # the contributors' slot with the row, and its index names the row alone.
  edition <- audit_fx_control_pair()
  contributors <- edition$twin$table_contributors
  row <- which(contributors$table == "incidence_density_rate_table" &
                 contributors$row %in% "nec")
  expect_length(row, 1L)
  expect_true(is.na(edition$published$table_contributors$n_patients[row]))
  findings <- audit_fx_run_engine(list(overall = edition))
  beside <- findings[findings$cell == 0L & findings$status != "not-checked", ]
  expect_setequal(beside$measure, c("n_departments", "n_patients"))
  expect_identical(unique(beside$table), "table_contributors")
  expect_identical(
    beside$true_value[beside$measure == "n_patients"],
    as.numeric(contributors$n_patients[row]))
  expect_match(beside$coordinate, "row=nec", fixed = TRUE)
})

test_that("the contributors blank beside the minimum cell are reported as not checked", {
  # The engine leaves them blank in the twin too, and marks them in neither.
  edition <- audit_fx_control_pair()
  contributors <- edition$twin$table_contributors
  blank <- contributors[contributors$table == "ssi_rate_table" &
                          is.na(contributors$n_patients), ]
  expect_gt(nrow(blank), 0L)
  found <- function(findings) {
    findings[findings$cell == 0L & findings$measure == "n_patients" &
               grepl("table=ssi_rate_table", findings$coordinate,
                     fixed = TRUE), ]
  }
  target <- list(edition = "overall", table = "table_contributors",
                 part = "n_patients",
                 keys = c(table = "ssi_rate_table", abr = NA, row = NA))
  identity <- list(
    name = "surgical-patients", target = target,
    total = list(edition = "overall", table = "n_surgical_patients",
                 part = "total", keys = character()),
    components = list())
  findings <- found(audit_fx_run_engine(list(overall = edition),
                                        list(identity)))
  expect_identical(nrow(findings), nrow(blank))
  expect_identical(unique(findings$status), "not-checked")
  # Arithmetic that yields a value for one of them is named.
  reached <- findings[!is.na(findings$identity), ]
  expect_identical(
    reached$candidate,
    as.numeric(edition$published$n_surgical_patients$total))
  # Without a twin, the blanks are reported as every other withheld figure.
  edition["twin"] <- list(NULL)
  findings <- audit_fx_run_engine(list(overall = edition))
  blanks <- findings[findings$cell == 0L, ]
  expect_true(all(c("row=nec", "table=ssi_rate_table") %in%
                    unlist(strsplit(gsub("^.*\\[|\\]$", "",
                                         blanks$coordinate), ","))))
  expect_identical(unique(findings$status), "no-unwithheld-twin")
})

test_that("a flag blanked without a mark is audited like a figure", {
  edition <- audit_fx_control_pair()
  usage <- edition$twin$usage_density_rate_table
  expect_type(usage$df_low, "logical")
  edition$published$usage_density_rate_table$df_low[usage$factor == "cvc"] <- NA
  findings <- audit_fx_run_engine(list(overall = edition))
  flag <- findings[findings$cell == 0L &
                     findings$table == "usage_density_rate_table", ]
  expect_identical(flag$measure, "df_low")
  expect_identical(flag$true_value,
                   as.numeric(usage$df_low[usage$factor == "cvc"]))
})

test_that("a scalar count that the twin withholds too is not checked", {
  # A mark names the one figure of a scalar by the part `n` or by none.
  twin <- withheld_base()$ref
  expect_length(twin$n_departments, 1L)
  twin <- neoipcr::withhold_cells(twin, "n_departments", part = "n")
  published <- twin
  twin$metadata$edition_withholding <- "unwithheld"
  findings <- audit_fx_run_engine(list(overall = audit_fx_edition(
    "overall", published, twin, published$withheld)))
  expect_identical(findings$measure, "n_departments")
  expect_identical(findings$status, "not-checked")
})

test_that("a published figure that lost more rows than its marks cover is refused", {
  twin <- list(birth_weight_figure = audit_fx_figure("1000" = 9, "1050" = 4,
                                                     "1100" = 2))
  published <- twin
  published$birth_weight_figure$frequency <-
    twin$birth_weight_figure$frequency[1, ]
  mark <- function(bin) {
    audit_fx_mark("birth_weight_figure", "frequency",
                  c(birth_weight_cat = bin))
  }
  published$withheld <- audit_fx_index(mark("1050"), mark("1100"))
  expect_length(audit_twin_mismatches(published, twin), 0L)
  published$withheld <- audit_fx_index(mark("1050"))
  expect_match(audit_twin_mismatches(published, twin), "holds 1 rows",
               fixed = TRUE)
})

test_that("a published dataset that still holds a withheld figure is refused", {
  edition <- audit_fx_control_pair()
  nec <- edition$twin$incidence_density_rate_table$inf == "nec"
  edition$published$incidence_density_rate_table$n[nec] <-
    edition$twin$incidence_density_rate_table$n[nec]
  # The figure is the twin's own, so the comparison with it finds nothing.
  expect_length(audit_twin_mismatches(edition$published, edition$twin), 0L)
  error <- expect_error(audit_fx_run_engine(list(overall = edition)),
                        class = "audit_withheld_figure_standing")
  expect_match(conditionMessage(error), "overall", fixed = TRUE)
  expect_match(conditionMessage(error),
               "incidence_density_rate_table[inf=nec] holds n = ",
               fixed = TRUE)
  # A leak needs no twin to be one.
  edition["twin"] <- list(NULL)
  expect_error(audit_fx_run_engine(list(overall = edition)),
               class = "audit_withheld_figure_standing")
})

test_that("a published dataset in which a row stands that its index records as taken out is refused", {
  edition <- audit_fx_control_pair()
  removed <- function(keys) {
    edition$published$withheld <- withheld_mark_cells(
      edition$published$withheld, "incidence_density_rate_table",
      part = "row_removed", keys = keys)
    edition$index <- edition$published$withheld
    list(overall = edition)
  }
  # The row is the twin's own, so the comparison with it finds nothing.
  error <- expect_error(audit_fx_run_engine(removed(c(inf = "hap"))),
                        class = "audit_withheld_figure_standing")
  expect_match(conditionMessage(error), "overall", fixed = TRUE)
  expect_match(conditionMessage(error),
               "incidence_density_rate_table$row_removed[inf=hap] holds n = ",
               fixed = TRUE)
  # Neither the record of a row that is gone nor one that names no row says
  # that a figure stands.
  expect_no_error(audit_fx_run_engine(removed(c(inf = "gone"))),
                  class = "audit_withheld_figure_standing")
  expect_no_error(audit_fx_run_engine(removed(NULL)),
                  class = "audit_withheld_figure_standing")
})

test_that("a usage figure published at 1 decimal is reported, and its edition audited", {
  # The engine withholds the contributors of a row whose figure it rounds. The
  # two sides have different denominators, here by a fourth.
  edition <- audit_fx_control_pair()
  row <- which(edition$twin$usage_density_rate_table$factor == "cvc")
  over_all <- edition$twin$usage_density_rate_table$n[row] /
    edition$twin$n_patient_days$total * 100
  edition$twin$usage_density_rate_table$pooled[row] <- over_all / 0.75
  usage <- edition$twin$usage_density_rate_table
  expect_lt(round(over_all, 1), round(usage$pooled[row], 1))
  published <- edition$published
  published$usage_density_rate_table$pooled[row] <- round(over_all, 1)
  published$usage_density_rate_table$ci_lower[row] <- 0
  # Without the mark, the figure belongs to another calculation.
  expect_match(audit_twin_mismatches(published, edition$twin),
               "usage_density_rate_table$pooled", fixed = TRUE, all = FALSE)
  published <- neoipcr::withhold_cells(
    published, "table_contributors",
    keys = c(table = "usage_density_rate_table", row = "cvc"))
  edition$published <- published
  edition$index <- published$withheld
  expect_length(audit_twin_mismatches(published, edition$twin), 0L)
  findings <- audit_fx_run_engine(list(overall = edition))
  rounded <- findings[findings$status == "rounded", ]
  expect_identical(rounded$row, "factor=cvc")
  expect_identical(rounded$true_value, usage$pooled[row])
  expect_identical(rounded$candidate, round(over_all, 1))
  # Any other figure stays refused, the row's own at 1 decimal with it.
  for (other in c(usage$pooled[row] + 1, round(usage$pooled[row], 1))) {
    published$usage_density_rate_table$pooled[row] <- other
    expect_match(audit_twin_mismatches(published, edition$twin),
                 "usage_density_rate_table$pooled", fixed = TRUE, all = FALSE)
  }
})

test_that("a usage figure of 0 is none that was published at 1 decimal", {
  # The engine withholds the contributors of a row without a single day as of
  # any other, and leaves its 0 as it is.
  edition <- audit_fx_control_pair()
  row <- which(edition$twin$usage_density_rate_table$factor == "cvc")
  for (side in c("twin", "published")) {
    for (column in c("n", "pooled", "ci_lower")) {
      edition[[side]]$usage_density_rate_table[[column]][row] <- 0
    }
  }
  edition$published <- neoipcr::withhold_cells(
    edition$published, "table_contributors",
    keys = c(table = "usage_density_rate_table", row = "cvc"))
  edition$index <- edition$published$withheld
  findings <- audit_fx_run_engine(list(overall = edition))
  expect_false("rounded" %in% findings$status)
})

test_that("a twin that withholds what its published dataset prints is refused", {
  edition <- audit_fx_control_pair()
  # The engine marks no cell of a stamped dataset, so the stamp follows.
  twin <- edition$twin
  twin$metadata$edition_withholding <- NULL
  twin <- neoipcr::withhold_cells(
    twin, "usage_density_rate_table", keys = c(factor = "cvc"))
  twin$metadata$edition_withholding <- "unwithheld"
  mismatches <- audit_twin_mismatches(edition$published, twin)
  expect_match(mismatches, "usage_density_rate_table", fixed = TRUE)
  # The engine's stamp tells the unwithheld calculation from a published
  # dataset: a published file standing on both sides, or the two files
  # exchanged, would leave nothing to check.
  unstamped <- edition$twin
  unstamped$metadata$edition_withholding <- NULL
  expect_match(audit_twin_mismatches(edition$published, unstamped),
               "unwithheld", fixed = TRUE)
  expect_match(audit_twin_mismatches(edition$twin, edition$twin),
               "unwithheld", fixed = TRUE)
})

test_that("a twin that is itself withheld is refused as the unwithheld twin", {
  # The twin is the unwithheld calculation, which the engine stamps as such: a
  # file that carries withheld marks without that stamp is not one. Handed in
  # as its own twin, the published file would leave every true value missing.
  # The guard answers before the value comparison, which exempts published
  # blanks: a marked index without the stamp on the twin side names a
  # withheld file, whatever the figures do.
  twin <- list(n_patients = audit_fx_patients(25L),
               n_infections = audit_fx_infections(17L))
  published <- audit_fx_publish(twin, list(audit_fx_mark("n_patients")))
  expect_true(any(grepl("withheld", audit_twin_mismatches(published, published),
                        fixed = TRUE)))
  editions <- list(overall = audit_fx_edition("overall", published, published,
                                              published$withheld))
  expect_error(audit_fx_run(editions, list()),
               class = "audit_twin_mismatch")
  # An empty index — the shape a build that never marked leaves in a
  # serialized dataset — still pairs: the guard refuses marks, not columns.
  clean <- audit_fx_publish(twin, list())
  twin_with_empty <- c(twin, list(withheld = audit_fx_index()))
  expect_length(audit_twin_mismatches(clean, twin_with_empty), 0L)
})

test_that("a figure the published dataset prints where the twin holds a missing value is a mismatch", {
  # The guard compares printed figures only, and a published blank proves
  # nothing about the twin — but a printed figure the twin does not hold at
  # any value does: no withholding produces a figure the unwithheld
  # calculation lacks. Dropping this term of the comparison leaves a twin of
  # another calculation, blank where this one prints, pairing clean.
  twin <- list(n_patients = audit_fx_patients(25L),
               n_infections = audit_fx_infections(17L))
  published <- audit_fx_publish(twin, list())
  twin_missing <- twin
  twin_missing$n_infections$total[[1]] <- NA_integer_
  expect_true(any(grepl("n_infections$total prints 17, the twin holds NA",
                        audit_twin_mismatches(published, twin_missing),
                        fixed = TRUE)))
})

# --- The ladder of the case-mix bins -------------------------------------------

test_that("the ladder follows the engine's fixed binning, not the piece's own divisors", {
  # The engine bins a case-mix axis on a fixed ladder — `bw50()` and `ga7()`
  # in neoipcr's R/scales.R — so every bar stands on that ladder whatever
  # the piece's held bins happen to divide by: 1000 and 1200 share 200, yet
  # 1050 is a printed bar on the 50 g ladder, and 185.5 on the week-centre
  # ladder whose bars hold the middle of each completed week, among
  # gestational-age bars 171.5 to 199.5. A declared axis column answers from
  # the restated ladder alone: the piece's stored bins must prove it, and a
  # set that proves no bar — none at all, or bins standing off the ladder —
  # names no bar there either, however the width would divide the key. And a
  # column name no restated ladder carries — any axis name from serialized
  # data — falls through to the width the piece's own bins infer.
  expect_true(audit_bin_on_ladder("1050", c(1000, 1200), "birth_weight_cat"))
  expect_true(audit_bin_on_ladder("185.5", c(171.5, 178.5, 192.5, 199.5),
                                  "gestational_age_cat"))
  expect_true(audit_bin_on_ladder("1050", 1000, "birth_weight_cat"))
  expect_false(audit_bin_on_ladder("175", 1000, "birth_weight_cat"))
  expect_false(audit_bin_on_ladder("1050", c(1000, 1200),
                                   "gestational_age_cat"))
  # And bins standing off the ladder prove no bar even when their own
  # divisors would admit the key: a piece of 75 and 100 grams shares a
  # greatest common divisor of 25 that 1050 divides by, yet neither bin is
  # one of the engine's bars.
  expect_false(audit_bin_on_ladder("1050", c(75, 100),
                                   "birth_weight_cat"))
  expect_true(audit_bin_on_ladder("1050", 1000))
  expect_false(audit_bin_on_ladder("180", numeric(0), "birth_weight_cat"))
  expect_false(audit_bin_on_ladder("1050", numeric(0), "birth_weight_cat"))
  expect_false(audit_bin_on_ladder("1050", numeric(0)))
  # A single non-whole bin shows no whole-bin width at all: the inference
  # path reads whole stored bins alone.
  expect_false(audit_bin_on_ladder("700", 178.5))
  expect_true(audit_bin_on_ladder("700", c(500, 550), "ward"))
})

test_that("the gestational-age ladder is the week-centre bars the engine prints", {
  # The engine's `ga7()` answers each bar at the middle of its completed
  # week, `7 * (x %/% 7) + 3.5` (neoipcr's R/scales.R): the bars the engine
  # prints are the whole number plus one half, never the whole number, and
  # never any other decimal. So only that spelling can name a bar, a piece
  # whose stored bins stand off the ladder proves none, and the half ladder
  # holds no bar for the spellings of the whole one.
  expect_true(audit_bin_on_ladder("178.5", c(171.5, 178.5, 185.5),
                                  "gestational_age_cat"))
  expect_true(audit_bin_on_ladder("3.5", c(171.5, 178.5, 185.5),
                                  "gestational_age_cat"))
  expect_false(audit_bin_on_ladder("182", c(171.5, 178.5, 185.5),
                                   "gestational_age_cat"))
  expect_false(audit_bin_on_ladder("182", c(182, 196, 210, 224),
                                   "gestational_age_cat"))
  expect_false(audit_bin_on_ladder("185.5", numeric(0),
                                   "gestational_age_cat"))
  # Canonical spelling on this ladder too: one half written as the stored
  # double spells it, with no padded digit, no leading zero, and no decimal
  # the double cannot hold exactly.
  expect_false(audit_bin_on_ladder("178.50", c(171.5, 178.5, 185.5),
                                   "gestational_age_cat"))
  expect_false(audit_bin_on_ladder("0178.5", c(171.5, 178.5, 185.5),
                                   "gestational_age_cat"))
  expect_false(audit_bin_on_ladder("185.4", c(171.5, 178.5, 185.5),
                                   "gestational_age_cat"))
  expect_false(audit_bin_on_ladder("9007199254740992.5",
                                   c(171.5, 178.5, 185.5),
                                   "gestational_age_cat"))
  # And the whole ladder holds no half bar: a birth weight is a whole
  # multiple of 50 g, and an `.5` spelling names none.
  expect_false(audit_bin_on_ladder("1050.5", c(1000, 1200),
                                   "birth_weight_cat"))
  expect_false(audit_bin_on_ladder("178.5", c(1000, 1200),
                                   "birth_weight_cat"))
})

test_that("a key that spells its bin other than canonically names no bar", {
  # `as.numeric()` accepts spellings the stored axis labels never produce —
  # whitespace, a leading zero, a trailing ".0", exponent and hexadecimal
  # forms, a sign — and such a key matches no row of the piece while reading
  # as its number on the ladder: each would enter a subtraction as a printed
  # zero. The on-ladder spellings below are what makes this test bite: off
  # the 50 g ladder, the width rule alone already answers FALSE to every
  # variant, and only a spelling that lands on a real bar tests the canonical
  # form apart from the width. Digit strings beyond what a double holds
  # exactly — past 2^53, or one whose last digit the double cannot keep —
  # parse to finite numbers whose ladder arithmetic is inexact, and the
  # ladder refuses them; canonical digit strings inside that bound stand on
  # the ladder, however the double itself happens to print.
  for (key in c("175.0", " 175", "0175", "1.75e2", "0xAF", "1e3", "", "cat",
                "+70", "-70", "700.0", " 700", "0700",
                "1000000000000000000000", "9007199254740993")) {
    expect_false(audit_bin_on_ladder(key, c(500, 550), "birth_weight_cat"),
                 info = key)
  }
  expect_true(audit_bin_on_ladder("700", c(500, 550), "birth_weight_cat"))
  expect_true(audit_bin_on_ladder(700, c(500, 550), "birth_weight_cat"))
  expect_true(audit_bin_on_ladder("100000", c(500, 550), "birth_weight_cat"))
  expect_true(audit_bin_on_ladder("9007199254740950", c(500, 550),
                                  "birth_weight_cat"))
  # A stored bin far past the double's exact range answers the ladder on the
  # value its bits hold; R's modulo would warn about lost precision on the
  # way, and the ladder answers without that noise, as it answers without
  # erroring.
  expect_silent(audit_bin_on_ladder("700.5", c(56, 1e20),
                                    "gestational_age_cat"))
  expect_false(audit_bin_on_ladder("700.5", c(56, 1e20),
                                   "gestational_age_cat"))
})

test_that("a component bin absent from its piece on the real ladder reads as a printed zero", {
  # The declared width must be consulted over the piece's own shared divisor,
  # not the other way round: a piece of bins like 1000 and 1200 shares 200, but
  # the engine's 50 g ladder still prints 1050, and a width inferred from the
  # piece would refuse that real bar and leave the identity inert, with the
  # status `not-given-back` and candidate NA.
  twin500 <- list(birth_weight_figure = audit_fx_figure("1050" = 3, "1000" = 10))
  mark500 <- audit_fx_mark("birth_weight_figure", "frequency",
                           c(birth_weight_cat = "1050"))
  editions <- list(
    bw500 = audit_fx_pair("bw500", twin500, list(mark500)),
    overall = audit_fx_edition(
      "overall",
      list(birth_weight_figure = audit_fx_figure("1050" = 3, "1000" = 10)),
      list(birth_weight_figure = audit_fx_figure("1050" = 3, "1000" = 10)),
      audit_fx_index()),
    bw1000 = audit_fx_edition(
      "bw1000",
      list(birth_weight_figure = audit_fx_figure("1000" = 10, "1200" = 5)),
      list(birth_weight_figure = audit_fx_figure("1000" = 10, "1200" = 5)),
      audit_fx_index()))
  identity <- list(
    name = "absent-bar-on-the-real-ladder",
    target = list(edition = "bw500", table = "birth_weight_figure",
                  part = "frequency", keys = c(birth_weight_cat = "1050")),
    total = list(edition = "overall", table = "birth_weight_figure",
                 part = "frequency", keys = c(birth_weight_cat = "1050")),
    components = list(list(edition = "bw1000", table = "birth_weight_figure",
                           part = "frequency",
                           keys = c(birth_weight_cat = "1050"))))
  findings <- audit_fx_run(editions, list(identity))
  row <- findings[findings$edition == "bw500" &
                    findings$status == "recovered", ]
  expect_identical(nrow(row), 1L)
  expect_identical(row$candidate[[1]], 3)
  expect_identical(row$identity[[1]], "absent-bar-on-the-real-ladder")
})

test_that("a component key spelt other than canonically is refused, not read as a printed zero", {
  # The audit must refuse a component naming a bar its piece prints,
  # spelt "1000.0": such a key matches no row of the piece, and its number
  # stands on the ladder, so a rule reading keys by number alone would take
  # it for the printed zero of an absent bar and hand the audit a candidate
  # no reader can make. A coordinate whose text no stored bin label ever
  # carries names no figure, and the totals-and-components rule refuses it
  # at once rather than let the identity run on a fabricated zero.
  twin500 <- list(birth_weight_figure = audit_fx_figure("1050" = 3, "1000" = 10))
  mark500 <- audit_fx_mark("birth_weight_figure", "frequency",
                           c(birth_weight_cat = "1050"))
  editions <- list(
    bw500 = audit_fx_pair("bw500", twin500, list(mark500)),
    overall = audit_fx_edition(
      "overall",
      list(birth_weight_figure = audit_fx_figure("1050" = 13, "1000" = 10)),
      list(birth_weight_figure = audit_fx_figure("1050" = 13, "1000" = 10)),
      audit_fx_index()),
    bw1000 = audit_fx_edition(
      "bw1000",
      list(birth_weight_figure = audit_fx_figure("1000" = 10)),
      list(birth_weight_figure = audit_fx_figure("1000" = 10)),
      audit_fx_index()))
  identity <- list(
    name = "misspelt-component-key",
    target = list(edition = "bw500", table = "birth_weight_figure",
                  part = "frequency", keys = c(birth_weight_cat = "1050")),
    total = list(edition = "overall", table = "birth_weight_figure",
                 part = "frequency", keys = c(birth_weight_cat = "1050")),
    components = list(list(edition = "bw1000", table = "birth_weight_figure",
                           part = "frequency",
                           keys = c(birth_weight_cat = "1000.0"))))
  # The entry weighs the identities through `audit_check_identity_targets()`
  # before it audits, and that is where the named refusal comes from: taken
  # on its own, the recovery path reads the misspelt component as a term
  # with no printed figure, lets the identity lapse inert, and leaves only
  # the unused-identity warning behind.
  expect_error(
    audit_check_identity_targets(editions, list(identity), audit_fx_slot_keys,
                                 audit_fx_layout, audit_fx_axis_pieces),
    class = "audit_identity_target_no_row")
})

test_that("a component bar its own edition withholds never enters the sum, even restored", {
  # The coverage check in `audit_printed_values()` is what keeps a marked
  # coordinate out of the subtraction: a reader cannot subtract a blank, so
  # the value a half-restored published file shows again at a marked
  # coordinate is not a printed figure. Without the check this run reports a
  # false `recovered` — 13 minus the restored 10 lands on the withheld 3 —
  # which is what this test pins.
  twin500 <- list(birth_weight_figure = audit_fx_figure("1050" = 3, "1000" = 10))
  mark500 <- audit_fx_mark("birth_weight_figure", "frequency",
                           c(birth_weight_cat = "1050"))
  twin1000 <- list(birth_weight_figure = audit_fx_figure("1000" = 10))
  mark1000 <- audit_fx_mark("birth_weight_figure", "frequency",
                            c(birth_weight_cat = "1000"))
  published1000 <- audit_fx_publish(twin1000, list(mark1000))
  restored1000 <- published1000
  restored1000$birth_weight_figure$frequency$n[[1]] <- 10L
  editions <- list(
    bw500 = audit_fx_pair("bw500", twin500, list(mark500)),
    overall = audit_fx_edition(
      "overall",
      list(birth_weight_figure = audit_fx_figure("1050" = 13, "1000" = 10)),
      list(birth_weight_figure = audit_fx_figure("1050" = 13, "1000" = 10)),
      audit_fx_index()),
    bw1000 = audit_fx_edition("bw1000", restored1000, twin1000,
                              audit_fx_index(mark1000)))
  identity <- list(
    name = "restored-marked-component",
    target = list(edition = "bw500", table = "birth_weight_figure",
                  part = "frequency", keys = c(birth_weight_cat = "1050")),
    total = list(edition = "overall", table = "birth_weight_figure",
                 part = "frequency", keys = c(birth_weight_cat = "1050")),
    components = list(list(edition = "bw1000", table = "birth_weight_figure",
                           part = "frequency",
                           keys = c(birth_weight_cat = "1000"))))
  findings <- audit_fx_run(editions, list(identity))
  target_row <- findings[findings$edition == "bw500" &
                           findings$row == "1050", ]
  expect_identical(nrow(target_row), 1L)
  expect_identical(target_row$status, "not-given-back")
  expect_true(is.na(target_row$candidate))
  expect_identical(sum(findings$status == "recovered"), 0L)
})

test_that("an identity's total or component naming no figure or several is refused", {
  # The target check below must weigh the total and every component, not the
  # target alone: a total or component with a mistyped part, table or key,
  # or a key matching several rows, would otherwise leave the identity inert
  # and matched — the withheld figure reads `not-given-back`, exactly as a
  # withheld component would, and the unused-identity warning never fires
  # because the identity did match its target.
  editions <- audit_fx_division(overall_n = 25L)
  check <- function(identity) {
    audit_check_identity_targets(editions, list(identity), audit_fx_slot_keys,
                                 audit_fx_layout, audit_fx_axis_pieces)
  }
  base <- audit_fx_identities[[1]]
  # `modifyList` merges a list-valued element by name rather than assigning
  # it, so replacing the whole `components` list takes an assignment.
  no_row <- modifyList(base, list(name = "component-no-row"))
  no_row$components <- list(list(edition = "bw1000", table = "n_infections",
                                 part = "total", keys = c(inf_type = "nope")))
  err <- expect_error(check(no_row), class = "audit_identity_target_no_row")
  expect_match(conditionMessage(err), "component-no-row", fixed = TRUE)
  several <- modifyList(base, list(name = "component-several-rows"))
  several$components <- list(list(edition = "bw1000", table = "n_infections",
                                  part = "total", keys = character()))
  expect_error(check(several), class = "audit_identity_target_multiple")
  total_no_row <- modifyList(base, list(
    name = "total-no-row",
    total = list(edition = "overall", table = "n_infections", part = "total",
                 keys = c(inf_type = "si", ward = "no-such-ward"))))
  expect_error(check(total_no_row), class = "audit_identity_target_no_row")
  # A slot the edition's datasets do not hold at all answers nothing: the
  # fixture datasets differ in shape, and absence of the slot is not a
  # coordinate question. A component its own edition withholds stays legal —
  # its twin holds the figure, and the check reads the twin where there is
  # one.
  absent_slot <- modifyList(base, list(
    name = "total-absent-slot",
    total = list(edition = "overall", table = "n_enrollments", part = "total",
                 keys = character())))
  expect_no_error(check(absent_slot))
  withheld_component <- modifyList(base, list(name = "withheld-component"))
  withheld_component$components <- list(
    list(edition = "bw1000", table = "n_infections", part = "total",
         keys = c(inf_type = "bsi")),
    list(edition = "bwrest", table = "n_infections", part = "total",
         keys = c(inf_type = "bsi")))
  withheld_editions <- audit_fx_division(overall_n = 25L, rest_prints = FALSE)
  expect_no_error(audit_check_identity_targets(
    withheld_editions, list(withheld_component), audit_fx_slot_keys,
    audit_fx_layout, audit_fx_axis_pieces))
  # A component whose standing number is no whole number is refused where a
  # number stands, as the target rule already refuses it. An infinite value
  # belongs to the same refusal: `Inf %% 1` is NaN, whose comparison answers
  # NA, and a guard weighing only the missing value and that comparison ends
  # the audit in an unclassified error at the `if` instead of refusing by
  # name — which matters because a serialized dataset round-trips an
  # infinite value through jsonlite intact. `NaN` itself belongs there too:
  # `is.na(NaN)` is TRUE, so a guard that weighs only the missing value
  # waves it through to the same crash, and jsonlite round-trips `NaN` as
  # faithfully as it round-trips `Inf`.
  weird_twin <- list(n_patients = data.frame(
    total = 25L, pooled_mean = 0.5, infinite = Inf, not_a_number = NaN,
    q1 = 1L, q2 = 2L, q3 = 3L,
    stringsAsFactors = FALSE))
  editions2 <- c(editions, list(
    meaned = audit_fx_edition("meaned", weird_twin, weird_twin,
                              audit_fx_index())))
  not_integer <- modifyList(base, list(name = "component-not-integer"))
  not_integer$components <- list(list(edition = "meaned", table = "n_patients",
                                      part = "pooled_mean",
                                      keys = character()))
  expect_error(
    audit_check_identity_targets(editions2, list(not_integer),
                                 audit_fx_slot_keys, audit_fx_layout,
                                 audit_fx_axis_pieces),
    class = "audit_identity_target_not_integer")
  not_finite <- modifyList(base, list(name = "component-not-finite"))
  not_finite$components <- list(list(edition = "meaned", table = "n_patients",
                                     part = "infinite", keys = character()))
  err <- expect_error(
    audit_check_identity_targets(editions2, list(not_finite),
                                 audit_fx_slot_keys, audit_fx_layout,
                                 audit_fx_axis_pieces),
    class = "audit_identity_target_not_integer")
  expect_match(conditionMessage(err), "component-not-finite", fixed = TRUE)
  not_a_number <- modifyList(base, list(name = "component-not-a-number"))
  not_a_number$components <- list(list(edition = "meaned",
                                       table = "n_patients",
                                       part = "not_a_number",
                                       keys = character()))
  err <- expect_error(
    audit_check_identity_targets(editions2, list(not_a_number),
                                 audit_fx_slot_keys, audit_fx_layout,
                                 audit_fx_axis_pieces),
    class = "audit_identity_target_not_integer")
  expect_match(conditionMessage(err), "component-not-a-number", fixed = TRUE)
})

test_that("the coverage question answers in the engine's order", {
  # The engine answers an index that marks nothing and a query whose
  # `table` or `part` is not one non-missing string before it reads any
  # keys (`withheld_is_withheld()` in neoipcr's R/calc-api.R),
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

test_that("a pair mixing marks the engine records with marks it refuses is refused", {
  # The pair indexes its edition by one record for the whole batch: the
  # engine's index when the engine recorded every mark, a hand-built index
  # when it refused all of them. A batch that mixes the two would carry a
  # hand-blanked cell no row of the engine index names, so it is refused
  # rather than rehearsed against an index that misses a withheld figure.
  twin <- list(n_infections = audit_fx_infections(17L),
               birth_weight_figure = audit_fx_figure("1000" = 9))
  marks <- list(audit_fx_mark("n_infections", "total", c(inf_type = "bsi")),
                audit_fx_mark("birth_weight_figure", "frequency",
                              c(birth_weight_cat = "2000")))
  expect_error(audit_fx_pair("bw500", twin, marks),
               class = "audit_fx_mixed")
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

test_that("a target naming an edition the run does not supply is warned too", {
  # The target is one of the identity's three reads: an identity whose
  # target names an edition no `--edition` supplies can never fire, exactly
  # like one whose total or component does, and must be named by the same
  # warning rather than fall through to the generic unused-identity one.
  identities <- list(
    list(name = "one",
         target = list(edition = "nope", table = "n_patients",
                       part = "total", keys = character()),
         total = list(edition = "overall", table = "n_patients",
                      part = "total", keys = character()),
         components = list()))
  warn <- NULL
  withCallingHandlers(
    audit_check_identity_editions(list(overall = list(name = "overall")),
                                  identities),
    warning = function(w) {
      warn <<- w
      invokeRestart("muffleWarning")
    })
  expect_s3_class(warn, "audit_identity_edition_missing")
  expect_match(conditionMessage(warn), "nope", fixed = TRUE)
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
    target = list(edition = "bw500", table = "n_infections",
                  part = "total", keys = c(inf_type = "bsi")),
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
    target = list(edition = "bw500", table = "n_infections",
                  part = "total", keys = c(inf_type = NA)),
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
    target = list(edition = "bw500", table = "n_departments", part = "",
                  keys = character()),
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
  # Most of a long list has nothing to check in a run, and its names would hide
  # what the run found: beyond 10, the warning counts them, and carries the
  # names for a caller.
  many <- lapply(1:11, function(i) {
    inert$name <- paste0("inert-", i)
    inert
  })
  warned <- function(identities) {
    tryCatch(audit_fx_run(divisions, c(audit_fx_identities, identities)),
             audit_identity_unused = function(cnd) cnd)
  }
  ten <- warned(many[1:10])
  expect_s3_class(ten, "audit_identity_unused")
  expect_match(conditionMessage(ten), "^10 of the 11 identities")
  expect_match(conditionMessage(ten), "inert-1, .*inert-10$")
  eleven <- warned(many)
  expect_match(conditionMessage(eleven), "^11 of the 12 identities")
  expect_no_match(conditionMessage(eleven), "inert")
  expect_identical(eleven$unused, paste0("inert-", 1:11))
})

test_that("the run claims no withheld figure absent where it could not look", {
  # Of these identities' editions, one is audited and prints the figure, one has
  # no twin although it withholds the figure, and one is not in the run.
  divisions <- audit_fx_division(overall_n = 25L, bw1000_withheld = TRUE)
  divisions$bw1000["twin"] <- list(NULL)
  at <- function(edition) {
    list(edition = edition, table = "n_infections", part = "total",
         keys = c(inf_type = "bsi"))
  }
  identities <- lapply(c("bwrest", "bw1000", "ga32"), function(edition) {
    list(name = paste0("of-", edition), target = at(edition),
         total = at("overall"), components = list())
  })
  cnd <- tryCatch(audit_fx_run(divisions, identities),
                  audit_identity_unused = function(cnd) cnd)
  expect_identical(cnd$unused, "of-bwrest")
  expect_identical(cnd$unknown, c("of-bw1000", "of-ga32"))
  expect_length(cnd$texts, 2L)
  expect_match(cnd$texts[[1]],
               "^1 of the 3 .* withholds no figure of theirs: of-bwrest$")
  expect_match(cnd$texts[[2]], "^2 of the 3 .* unknown.*: of-bw1000, of-ga32$")
  # Either group alone is said alone.
  alone <- tryCatch(audit_fx_run(divisions, identities[2:3]),
                    audit_identity_unused = function(cnd) cnd)
  expect_length(alone$texts, 1L)
  expect_match(alone$texts, "unknown", fixed = TRUE)
})

test_that("an identity is asked whether it gives its figure in the twins, whatever the run withholds", {
  answers <- function(editions, identities = audit_fx_identities) {
    unname(audit_identity_answers(
      editions, identities, slot_keys = audit_fx_slot_keys,
      layout_columns = audit_fx_layout,
      figure_axis_pieces = audit_fx_axis_pieces))
  }
  # The published datasets withhold a component as well here, so that no figure
  # is recovered; the twins hold all of them.
  divisions <- audit_fx_division(overall_n = 25L, bw1000_withheld = TRUE)
  expect_false("recovered" %in%
                 audit_fx_run(divisions, audit_fx_identities)$status)
  expect_identical(answers(divisions), "holds")
  expect_identical(
    names(audit_identity_answers(divisions, audit_fx_identities,
                                 audit_fx_slot_keys, audit_fx_layout,
                                 audit_fx_axis_pieces)),
    audit_fx_identities[[1]]$name)
  expect_identical(answers(audit_fx_division(overall_n = 26L)), "higher")
  expect_identical(answers(audit_fx_division(overall_n = 24L)), "lower")

  # A figure that stands nowhere leaves the question open: the run lacks the
  # edition or its table, the twin withholds the figure too, or the edition has
  # no twin and withholds it.
  expect_identical(answers(divisions[names(divisions) != "bwrest"]),
                   "not-known")
  without_twin <- divisions
  without_twin$bw1000["twin"] <- list(NULL)
  expect_identical(answers(without_twin), "not-known")
  # An edition without a twin is read from its published dataset, as the audit
  # reads it, so that none of its answers contradicts a recovery.
  recovering <- audit_fx_division(overall_n = 25L)
  for (edition in c("overall", "bw1000", "bwrest"))
    recovering[[edition]]["twin"] <- list(NULL)
  expect_true("recovered" %in%
                audit_fx_run(recovering, audit_fx_identities)$status)
  expect_identical(answers(recovering), "holds")
  # A table that an edition of the run does not hold is the list's fault, or the
  # dataset's, whichever of the identity's figures it is.
  for (edition in c("bw500", "overall", "bw1000")) {
    without_table <- divisions
    without_table[[edition]]$twin$n_infections <- NULL
    expect_identical(answers(without_table), "no-table", info = edition)
  }
  withheld_twice <- divisions
  withheld_twice$overall$twin <- audit_fx_publish(
    divisions$overall$twin,
    list(audit_fx_mark("n_infections", "", c(inf_type = "bsi"))))
  expect_identical(answers(withheld_twice), "not-known")
  expect_length(answers(divisions, list()), 0L)
})

test_that("two identities carrying one name are refused, where the unused warning could hide", {
  # The warning that an identity checked nothing names it; a second identity
  # of the same name can answer for it, so a name must name exactly one
  # identity and the refusal comes before the run.
  first <- audit_fx_identities[[1]]
  second <- first
  err <- expect_error(audit_validate_identities(list(first, second)),
                      class = "audit_identity_spec")
  expect_match(conditionMessage(err), first$name, fixed = TRUE)
  renamed <- second
  renamed$name <- paste0(second$name, "-other")
  expect_null(audit_validate_identities(list(first, renamed)))
})

test_that("an identity says for which records it holds in one of four words", {
  for (holds in list(NULL, "all", "at-least", "at-most", "some")) {
    identity <- audit_fx_identities[[1]]
    identity$holds <- holds
    expect_null(audit_validate_identities(list(identity)))
  }
  for (holds in list("always", NA_character_, TRUE, c("all", "some"))) {
    identity <- audit_fx_identities[[1]]
    identity$holds <- holds
    err <- expect_error(audit_validate_identities(list(identity)),
                        class = "audit_identity_spec")
    expect_match(conditionMessage(err), "its `holds` is none of", fixed = TRUE)
  }
})

test_that("a miss is unexpected on the side on which no valid record puts it", {
  identities <- lapply(c("all", "at-least", "at-most", "some"), function(holds) {
    c(audit_fx_identities[[1]], list(holds = holds))
  })
  unexpected <- function(answer) {
    audit_unexpected_answers(identities, rep(answer, 4L))
  }
  expect_identical(unexpected("holds"), rep(FALSE, 4L))
  expect_identical(unexpected("higher"), c(TRUE, FALSE, TRUE, FALSE))
  expect_identical(unexpected("lower"), c(TRUE, TRUE, FALSE, FALSE))
  expect_identical(unexpected("no-table"), rep(FALSE, 4L))
  expect_identical(unexpected("not-known"), rep(FALSE, 4L))
})

test_that("a break of the list's ventilation entries that no record causes is unexpected", {
  env <- new.env(parent = baseenv())
  source(audit_list, local = env)
  identities <- Filter(\(i) grepl("^overall-days-(inv|niv)-from-vs$", i$name),
                       env$audit_identities)
  expect_length(identities, 2L)
  base <- withheld_base()$ref
  usage <- base$usage_density_rate_table
  parts <- sum(usage$n[usage$factor %in% c("inv", "niv")])
  # The days of any ventilatory support above those of its two kinds, which no
  # record gives, and below them, which a blank answer does.
  for (case in list(list(by = 1L, answer = "higher", look = TRUE),
                    list(by = 0L, answer = "holds", look = FALSE),
                    list(by = -1L, answer = "lower", look = FALSE))) {
    dataset <- base
    dataset$usage_density_rate_table$n[usage$factor == "vs"] <- parts + case$by
    answers <- do.call(audit_identity_answers, c(
      list(list(overall = audit_fx_edition("overall", dataset, dataset,
                                           dataset$withheld)),
           identities), audit_engine_declarations()))
    expect_identical(unname(answers), rep(case$answer, 2L))
    expect_identical(audit_unexpected_answers(identities, answers),
                     rep(case$look, 2L))
  }
})

test_that("every status that a finding can have is explained", {
  code <- readLines(file.path(audit_common, "audit-withheld.R"))
  entry <- readLines(audit_entry)
  meanings <- audit_status_meanings()
  expect_identical(anyDuplicated(names(meanings)), 0L)
  for (status in names(meanings)) {
    expect_true(any(grepl(sprintf("\"%s\"", status), c(code, entry),
                          fixed = TRUE)), info = status)
  }
  # The statuses as the findings give them, from the documentation of
  # `audit_recoveries()` and the entry's own.
  listed <- unique(unlist(regmatches(code, gregexpr(
    "(?<=status = \")[a-z-]+(?=\")", code, perl = TRUE))))
  expect_gt(length(listed), 4L)
  expect_true(all(c(listed, "recovered", "printed-equal", "no-identity",
                    "not-given-back", "unusable-edition") %in% names(meanings)))
})

test_that("an identity targeting a non-integer figure is refused; a whole count passes", {
  density_twin <- list(birth_weight_figure = audit_fx_density_figure())
  density_edition <- audit_fx_edition(
    "overall", density_twin, density_twin, audit_fx_index())
  density_identity <- list(
    name = "density-bin-400",
    target = list(edition = "overall", table = "birth_weight_figure",
                  part = "density", keys = c(birth_weight = "400")),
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
    target = list(edition = "overall", table = "n_patients", part = "total",
                  keys = character()),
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
    target = list(edition = "overall", table = "resistance_share_table",
                  part = "", keys = character()),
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

  # An infinite standing number is refused by the same rule, by name.
  # `Inf %% 1` is NaN and its comparison answers NA, so a check weighing
  # only the missing value and that comparison ends the audit in an
  # unclassified error at the `if`; a serialized dataset carries the
  # infinite value through a jsonlite round trip unharmed. `NaN` standing
  # on its own is refused for the same reason: `is.na(NaN)` is TRUE, so a
  # check weighing only the missing value waves it through to that same
  # comparison and the same crash.
  infinite_twin <- list(n_departments = Inf)
  infinite_edition <- audit_fx_edition("overall", infinite_twin, infinite_twin,
                                       audit_fx_index())
  infinite_identity <- list(
    name = "infinite-n-departments",
    target = list(edition = "overall", table = "n_departments", part = "",
                  keys = character()),
    total = list(edition = "overall", table = "n_departments", part = "",
                 keys = character()),
    components = list())
  err <- expect_error(
    audit_check_identity_targets(
      list(overall = infinite_edition), list(infinite_identity),
      slot_keys = audit_fx_slot_keys, layout_columns = audit_fx_layout,
      figure_axis_pieces = audit_fx_axis_pieces),
    class = "audit_identity_target_not_integer")
  expect_match(conditionMessage(err), "infinite-n-departments", fixed = TRUE)
  nan_twin <- list(n_departments = NaN)
  nan_edition <- audit_fx_edition("overall", nan_twin, nan_twin,
                                  audit_fx_index())
  nan_identity <- list(
    name = "nan-n-departments",
    target = list(edition = "overall", table = "n_departments", part = "",
                  keys = character()),
    total = list(edition = "overall", table = "n_departments", part = "",
                 keys = character()),
    components = list())
  err <- expect_error(
    audit_check_identity_targets(
      list(overall = nan_edition), list(nan_identity),
      slot_keys = audit_fx_slot_keys, layout_columns = audit_fx_layout,
      figure_axis_pieces = audit_fx_axis_pieces),
    class = "audit_identity_target_not_integer")
  expect_match(conditionMessage(err), "nan-n-departments", fixed = TRUE)
})

test_that("the target's integer rule answers the edition the identity names, that one only", {
  # An identity is one equation about one edition: the target is weighed
  # against the named edition's twin. An integer at the coordinate of
  # another edition neither rescues a quotient in the named one nor is it
  # itself refused for what a different edition holds.
  count_twin <- list(n_departments = 3L)
  fraction_twin <- list(n_departments = 0.5)
  editions <- list(
    count = audit_fx_edition("count", count_twin, count_twin,
                             audit_fx_index()),
    fraction = audit_fx_edition("fraction", fraction_twin, fraction_twin,
                                audit_fx_index()))
  named_fraction <- list(
    name = "division-n-departments",
    target = list(edition = "fraction", table = "n_departments", part = "",
                  keys = character()),
    total = list(edition = "count", table = "n_departments", part = "",
                 keys = character()),
    components = list())
  err <- expect_error(
    audit_check_identity_targets(
      editions, list(named_fraction),
      slot_keys = audit_fx_slot_keys, layout_columns = audit_fx_layout,
      figure_axis_pieces = audit_fx_axis_pieces),
    class = "audit_identity_target_not_integer")
  expect_match(conditionMessage(err), "division-n-departments", fixed = TRUE)
  named_count <- named_fraction
  named_count$name <- "division-n-departments-count"
  named_count$target$edition <- "count"
  expect_silent(audit_check_identity_targets(
    editions, list(named_count),
    slot_keys = audit_fx_slot_keys, layout_columns = audit_fx_layout,
    figure_axis_pieces = audit_fx_axis_pieces))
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
    target = list(edition = "overall", table = "n_infections", part = "total",
                  keys = c(inf_type = "absent")),
    total = list(edition = "overall", table = "n_infections", part = "total",
                 keys = c(inf_type = "bsi")),
    components = list())
  several <- list(
    name = "several-rows",
    target = list(edition = "overall", table = "n_infections", part = "total",
                  keys = character()),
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
  overall <- list(birth_weight_figure = audit_fx_figure("1000" = 9,
                                                        "1500" = 2))
  bw1000 <- list(birth_weight_figure = audit_fx_figure("1000" = 2))
  bwrest <- list(birth_weight_figure = audit_fx_figure("1000" = 3))
  bw500 <- list(birth_weight_figure = audit_fx_figure("1000" = 4,
                                                      "1500" = 2))
  ga24 <- list(birth_weight_figure = audit_fx_figure("1000" = 4, "1500" = 1))
  marks <- list(audit_fx_mark("birth_weight_figure", "frequency"))
  editions <- list(
    overall = audit_fx_edition("overall", overall, overall, audit_fx_index()),
    bw1000 = audit_fx_edition("bw1000", bw1000, bw1000, audit_fx_index()),
    bwrest = audit_fx_edition("bwrest", bwrest, bwrest, audit_fx_index()),
    bw500 = audit_fx_pair("bw500", bw500, marks),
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

test_that("a withheld bin is recovered although the component editions hold no row for it", {
  # The engine's frequency piece holds no row for a bin without infants, and
  # neither the target check nor the component reading may treat the row's
  # absence as an unknown.
  fx <- audit_fx_figure_division()
  bin_1500 <- audit_fx_figure_identity(
    "bw-division-frequency-bin-1500", "overall", c("bw1000", "bwrest"),
    bin = "1500")
  findings <- audit_fx_run(fx$editions, list(fx$identity, bin_1500))
  recovered <- findings[findings$status == "recovered", ]
  expect_identical(nrow(recovered), 2L)
  row <- recovered[recovered$row == "1500", ]
  expect_identical(row$identity, "bw-division-frequency-bin-1500")
  expect_identical(row$true_value, 2)
  expect_identical(row$candidate, 2)
})

test_that("a bar that another edition withholds is no bar of 0 in a division sum", {
  # The engine leaves no row of withheld bars, which looks like a bin without
  # infants. The audit has to tell the two apart, whether the identity names
  # the piece or the whole figure.
  fx <- audit_fx_figure_division()
  twin <- fx$editions$bwrest$twin
  fx$editions$bwrest <- audit_fx_pair(
    "bwrest", twin, list(audit_fx_mark("birth_weight_figure", "frequency")))
  expect_identical(
    nrow(fx$editions$bwrest$published$birth_weight_figure$frequency), 0L)
  whole <- fx$identity
  whole$name <- "bw-division-bin-1000"
  whole$components[[2L]]$part <- ""
  expect_nothing_subtracted <- function(identities) {
    findings <- audit_fx_run(fx$editions, identities)
    target <- findings[findings$edition == "bw500" &
                         findings$row %in% "1000", ]
    expect_identical(nrow(target), 1L)
    expect_false(target$status == "recovered")
    expect_true(is.na(target$candidate))
  }
  expect_nothing_subtracted(list(fx$identity, whole))
  # Without its twin, the edition's own index says why the bin has no row, so
  # the entry's check of the identities does not refuse the one that names it.
  fx$editions$bwrest["twin"] <- list(NULL)
  expect_no_error(audit_check_identity_targets(
    fx$editions, list(fx$identity), slot_keys = audit_fx_slot_keys,
    layout_columns = audit_fx_layout,
    figure_axis_pieces = audit_fx_axis_pieces))
  expect_nothing_subtracted(list(fx$identity))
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

test_that("a withheld coordinate a figure piece holds no row for is reported, not skipped", {
  # The keyed figure mark is a shape the engine itself never records — its
  # figure slots declare no key columns — so a pair like this arrives only as
  # a stored index of an older version; both sides stay hand-built. A density
  # piece holds no bar at x 999 and the audit cannot read one: unlike a
  # frequency bin, whose absence reads 0, a missing density bar is unknown.
  twin <- list(birth_weight_figure = list(
    density = data.frame(birth_weight = c(400, 800), density = c(0.5, 0.25))))
  marks <- list(audit_fx_mark("birth_weight_figure", "density",
                              c(birth_weight = "999")))
  edition <- audit_fx_pair("bw500", twin, marks)
  findings <- audit_fx_run(list(bw500 = edition), list())
  expect_identical(nrow(findings), 1L)
  expect_identical(findings$status, "figure-not-in-twin")
  expect_identical(
    findings$coordinate,
    "birth_weight_figure$density[birth_weight=999]")
})

test_that("a stored frequency mark on a bin the edition holds no row for reads as the zero it withheld", {
  # A pair of this shape cannot come from the engine, which refuses to mark a
  # figure row that is not there; a stored index of an older version may
  # carry it, and the reader's rule answers it: the bin had no infants.
  twin <- list(birth_weight_figure = audit_fx_figure("1000" = 9,
                                                     "1500" = 1))
  marks <- list(audit_fx_mark("birth_weight_figure", "frequency",
                              c(birth_weight_cat = "2000")))
  edition <- audit_fx_pair("bw500", twin, marks)
  findings <- audit_fx_run(list(bw500 = edition), list())
  expect_identical(nrow(findings), 1L)
  expect_identical(findings$status, "no-identity")
  expect_identical(findings$true_value, 0)
  expect_identical(findings$row, "2000")
  expect_identical(
    findings$coordinate,
    "birth_weight_figure$frequency[birth_weight_cat=2000]")
})

test_that("a bin beyond the points at which a reference's bars end is reported, not read as a zero", {
  # A reference's bars can leave out its ends, so that a bin there has no bar
  # whatever it holds (`audit_absent_bar_is_zero()`).
  reading_of <- function(bin, n, curve = c(925, 1125)) {
    twin <- list(birth_weight_figure = c(
      list(density = data.frame(birth_weight = curve,
                                density = rep(0.1, length(curve)))),
      audit_fx_figure("950" = 4, "1050" = 3, "1100" = 2),
      list(location_parameters = data.frame(n = n))))
    findings <- audit_fx_run(
      list(bw500 = audit_fx_pair("bw500", twin, list(
        audit_fx_mark("birth_weight_figure", "frequency",
                      c(birth_weight_cat = bin))))),
      list())
    expect_identical(nrow(findings), 1L)
    findings[c("status", "true_value")]
  }
  zero <- function(finding) {
    expect_identical(finding$status, "no-identity")
    expect_identical(finding$true_value, 0)
  }
  zero(reading_of("1000", n = 20L))
  for (bin in c("900", "1150", "1500"))
    expect_identical(reading_of(bin, n = 20L)$status, "figure-not-in-twin",
                     label = bin)
  # Where the bars hold every record that the marks count, as a department's
  # do, no bin holds more.
  zero(reading_of("1500", n = 9L))
  # Bars that leave records out beside no curve say nothing of any other bin.
  expect_identical(reading_of("1000", n = 20L, curve = numeric())$status,
                   "figure-not-in-twin")
  # A number of records that is itself withheld does not say that the bars hold
  # them all.
  expect_identical(reading_of("1500", n = NA_integer_)$status,
                   "figure-not-in-twin")
})

test_that("a stored frequency mark keyed on a column other than the axis is reported, not read as a zero", {
  # The zero reading belongs to the figure's axis: the engine's frequency
  # piece holds one row per bin its first column names, so an absent bar
  # reads 0 only at a bin coordinate. A stored mark whose keys name another
  # column names no bin a reader could see as absent, and the audit must
  # report it as it reports any coordinate the piece holds no row for —
  # never invent a zero at a coordinate no real row carries.
  twin <- list(birth_weight_figure = audit_fx_figure("1000" = 9,
                                                     "1500" = 1))
  marks <- list(audit_fx_mark("birth_weight_figure", "frequency",
                              c(n = "5")))
  edition <- audit_fx_pair("bw500", twin, marks)
  findings <- audit_fx_run(list(bw500 = edition), list())
  expect_identical(nrow(findings), 1L)
  expect_identical(findings$status, "figure-not-in-twin")
  expect_identical(
    findings$coordinate,
    "birth_weight_figure$frequency[n=5]")
})

test_that("a stored frequency mark on a bin off the observed ladder is reported, not read as a zero", {
  # The absent bar reads 0 only at a bin the engine's ladder could print:
  # the engine bins the axis at a fixed width (`bw50()` and `ga7()`,
  # neoipcr's R/scales.R), so the bins the piece holds stand on a ladder
  # and a coordinate off it names no bar — a week written where the engine
  # counts days, or a typo. Reading such a key as 0 enters a wrong zero into
  # the subtraction without a word.
  twin <- list(birth_weight_figure = audit_fx_figure("1000" = 9,
                                                     "1500" = 1))
  marks <- list(audit_fx_mark("birth_weight_figure", "frequency",
                              c(birth_weight_cat = "2025")))
  edition <- audit_fx_pair("bw500", twin, marks)
  findings <- audit_fx_run(list(bw500 = edition), list())
  expect_identical(nrow(findings), 1L)
  expect_identical(findings$status, "figure-not-in-twin")
  expect_identical(
    findings$coordinate,
    "birth_weight_figure$frequency[birth_weight_cat=2025]")
})

test_that("a stored frequency mark on a negative bin is reported, not read as a zero", {
  # No bin of a case-mix axis lies below zero, however it sits on the ladder.
  twin <- list(birth_weight_figure = audit_fx_figure("1000" = 9,
                                                     "1500" = 1))
  marks <- list(audit_fx_mark("birth_weight_figure", "frequency",
                              c(birth_weight_cat = "-500")))
  edition <- audit_fx_pair("bw500", twin, marks)
  findings <- audit_fx_run(list(bw500 = edition), list())
  expect_identical(nrow(findings), 1L)
  expect_identical(findings$status, "figure-not-in-twin")
  expect_identical(
    findings$coordinate,
    "birth_weight_figure$frequency[birth_weight_cat=-500]")
})

test_that("a stored frequency mark keyed by no number is reported, not read as a zero", {
  # A typo — the column's name where its value belongs, or any other text
  # that coerces to no number — names no bar of the axis. It must report
  # like every other key off the ladder, and must not stop the audit.
  twin <- list(birth_weight_figure = audit_fx_figure("1000" = 9,
                                                     "1500" = 1))
  marks <- list(audit_fx_mark("birth_weight_figure", "frequency",
                              c(birth_weight_cat = "birth_weight_cat")))
  edition <- audit_fx_pair("bw500", twin, marks)
  findings <- audit_fx_run(list(bw500 = edition), list())
  expect_identical(nrow(findings), 1L)
  expect_identical(findings$status, "figure-not-in-twin")
  expect_identical(
    findings$coordinate,
    "birth_weight_figure$frequency[birth_weight_cat=birth_weight_cat]")
})

test_that("a stored frequency mark keyed by an infinite value is reported, not read as a zero", {
  # A key that coerces to an infinite value passes no whole-number test on
  # its own: `Inf == floor(Inf)` holds. `Inf %% width` is `NaN`; comparing
  # that answers FALSE in silence and truth-testing it aborts the whole
  # audit, so the ladder rule must refuse infinity as no bar before any
  # arithmetic reads it.
  twin <- list(birth_weight_figure = audit_fx_figure("1000" = 9,
                                                     "1500" = 1))
  marks <- list(audit_fx_mark("birth_weight_figure", "frequency",
                              c(birth_weight_cat = "Inf")))
  edition <- audit_fx_pair("bw500", twin, marks)
  findings <- audit_fx_run(list(bw500 = edition), list())
  expect_identical(nrow(findings), 1L)
  expect_identical(findings$status, "figure-not-in-twin")
  expect_identical(
    findings$coordinate,
    "birth_weight_figure$frequency[birth_weight_cat=Inf]")
})

test_that("axis labels beyond the integer range answer the ladder rule without aborting it", {
  # The audit reads stored datasets as they stand: an axis column can carry
  # whole labels past `.Machine$integer.max`, which no real binning prints
  # but nothing forbids in a stored frame. The ladder rule answers them as
  # the labels they are and must not abort the run over their coercion.
  twin <- list(birth_weight_figure = list(frequency = data.frame(
    birth_weight_cat = c("1000", "3000000000"),
    n = c(9L, 1L), stringsAsFactors = FALSE)))
  marks <- list(audit_fx_mark("birth_weight_figure", "frequency",
                              c(birth_weight_cat = "7")))
  edition <- audit_fx_pair("bw500", twin, marks)
  findings <- audit_fx_run(list(bw500 = edition), list())
  expect_identical(nrow(findings), 1L)
  expect_identical(findings$status, "figure-not-in-twin")
  expect_identical(
    findings$coordinate,
    "birth_weight_figure$frequency[birth_weight_cat=7]")
})

test_that("the target check reads a frequency bin on the ladder as the zero it is, and refuses one off it", {
  # The zero reading is the reader's rule for a coordinate, and the target
  # check reads the target through the same rule: a bin the twin holds no
  # row for is a well formed target exactly where its ladder admits it.
  freq_twin <- list(birth_weight_figure = audit_fx_figure("1000" = 9,
                                                          "1500" = 1))
  freq_edition <- audit_fx_edition("overall", freq_twin, freq_twin,
                                   audit_fx_index())
  on_ladder <- list(
    name = "bin-2000",
    target = list(edition = "overall", table = "birth_weight_figure",
                  part = "frequency", keys = c(birth_weight_cat = "2000")),
    total = list(edition = "overall", table = "birth_weight_figure",
                 part = "frequency", keys = c(birth_weight_cat = "2000")),
    components = list())
  expect_silent(audit_check_identity_targets(
    list(overall = freq_edition), list(on_ladder),
    slot_keys = audit_fx_slot_keys, layout_columns = audit_fx_layout,
    figure_axis_pieces = audit_fx_axis_pieces))
  off_ladder <- on_ladder
  off_ladder$name <- "bin-2025"
  off_ladder$target$keys <- c(birth_weight_cat = "2025")
  off_ladder$total$keys <- c(birth_weight_cat = "2025")
  err <- expect_error(audit_check_identity_targets(
    list(overall = freq_edition), list(off_ladder),
    slot_keys = audit_fx_slot_keys, layout_columns = audit_fx_layout,
    figure_axis_pieces = audit_fx_axis_pieces),
    class = "audit_identity_target_no_row")
  expect_match(conditionMessage(err), "2025", fixed = TRUE)
})

test_that("a withheld coordinate on a table the twin does not hold produces no finding", {
  twin <- list(n_patients = audit_fx_patients(17L))
  marks <- list(audit_fx_mark("n_cases"))
  edition <- audit_fx_edition("bw500", twin, twin,
                              do.call(audit_fx_index, marks))
  findings <- audit_fx_run(list(bw500 = edition), list())
  expect_identical(nrow(findings), 0L)
})

test_that("a stored frequency piece of no columns reports its coordinate, and no invented zero", {
  # A piece without columns holds no axis and no counts at all: there is no
  # bin for the zero reading to belong to. The audit reads such a coordinate
  # as it reads any other the piece holds no row for.
  twin <- list(birth_weight_figure = list(frequency = data.frame()))
  marks <- list(audit_fx_mark("birth_weight_figure", "frequency",
                              c(birth_weight_cat = "2000")))
  edition <- audit_fx_edition("bw500", twin, twin,
                              do.call(audit_fx_index, marks))
  findings <- audit_fx_run(list(bw500 = edition), list())
  expect_identical(nrow(findings), 1L)
  expect_identical(findings$status, "figure-not-in-twin")
  expect_identical(
    findings$coordinate,
    "birth_weight_figure$frequency[birth_weight_cat=2000]")
})

test_that("a keyless mark on a table slot without its declared key column is read unkeyed", {
  # The declarations name a key column the stored slot does not hold. A
  # keyless mark needs no key column to find its rows, and the engine blanks
  # such a slot under a keyless mark: the published file withholds a figure
  # the twin holds, and the audit must list it as it lists any cell not
  # given back.
  published <- list(n_orphan = data.frame(count = NA_integer_))
  twin <- list(n_orphan = data.frame(count = 5L))
  marks <- list(audit_fx_mark("n_orphan"))
  edition <- audit_fx_edition("bw500", published, twin,
                              do.call(audit_fx_index, marks))
  findings <- audit_fx_run(list(bw500 = edition), list(),
                           slot_keys = c(audit_fx_slot_keys,
                                         list(n_orphan = "cat")))
  expect_identical(nrow(findings), 1L)
  expect_identical(findings$status, "no-identity")
  expect_identical(findings$true_value, 5)
})

test_that("a keyed mark on a table slot without its declared key column is reported under its own status", {
  # A keyed mark cannot be located in a slot that holds no such column: the
  # coordinate's row is beyond reach, and the audit says so under its own
  # status, as it reports an absent figure bin under `figure-not-in-twin`,
  # rather than dropping the withheld cell without a word.
  twin <- list(n_orphan = data.frame(count = 5L))
  marks <- list(audit_fx_mark("n_orphan", keys = c(cat = "x")))
  edition <- audit_fx_edition("bw500", twin, twin,
                              do.call(audit_fx_index, marks))
  findings <- audit_fx_run(list(bw500 = edition), list(),
                           slot_keys = c(audit_fx_slot_keys,
                                         list(n_orphan = "cat")))
  expect_identical(nrow(findings), 1L)
  expect_identical(findings$status, "key-column-not-in-twin")
  expect_identical(findings$coordinate, "n_orphan[cat=x]")
})

test_that("a target on a slot without declared key columns credits nothing by row text", {
  # The row texts render over the declared key columns; on a slot the
  # declarations give no key column every row renders the empty text, which
  # names no row. An identity whose target names one row of such a slot by
  # a plain column key must therefore credit no row at all — the coincident
  # figures below would otherwise credit it at both rows of the keyless
  # mark, naming the row its target does not — and the identity must report
  # as unused, exactly as it does when its target names no mark at all.
  slot <- data.frame(inf_type = c("bsi", "si"), count = c(5L, 5L),
                     stringsAsFactors = FALSE)
  marks <- list(audit_fx_mark("type_counts"))
  published <- list(type_counts = data.frame(
    inf_type = c("bsi", "si"), count = c(NA_integer_, NA_integer_),
    stringsAsFactors = FALSE))
  editions <- list(
    bw500 = audit_fx_edition("bw500", published, list(type_counts = slot),
                              do.call(audit_fx_index, marks)),
    overall = audit_fx_edition(
      "overall", list(n_patients = audit_fx_patients(5)),
      list(n_patients = audit_fx_patients(5)), audit_fx_index()))
  identity <- list(
    name = "bsi-only-count",
    target = list(edition = "bw500", table = "type_counts", part = "",
                  keys = c(inf_type = "bsi")),
    total = list(edition = "overall", table = "n_patients", part = "total",
                 keys = character()),
    components = list())
  cnd <- NULL
  findings <- NULL
  withCallingHandlers(
    findings <- audit_fx_run(editions, list(identity)),
    warning = function(w) {
      if (inherits(w, "audit_identity_unused")) {
        cnd <<- w
        invokeRestart("muffleWarning")
      }
    })
  expect_false(is.null(cnd))
  expect_identical(nrow(findings[findings$status == "recovered", ]), 0L)
  # With no key column declared the slot offers no row identity at all, so
  # the whole table's withheld cells report: both columns as measures over
  # the mark's two rows.
  expect_identical(nrow(findings), 4L)
  expect_identical(unique(findings$status), "no-identity")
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
  edition <- audit_fx_pair("bw500", bw500, marks)
  findings <- audit_fx_run(list(
    bw500 = edition,
    ga24 = audit_fx_edition("ga24", ga24, ga24, audit_fx_index())), list())
  mean_rows <- findings[findings$measure == "mean", ]
  loc <- mean_rows[mean_rows$piece == "location_parameters", ]
  extra <- mean_rows[mean_rows$piece == "extra", ]
  expect_identical(loc$status, "no-identity")
  expect_identical(extra$status, "printed-equal")
  expect_identical(extra$given_by, "ga24: birth_weight_figure$extra")
})

# --- Printed-equal exactness --------------------------------------------------

test_that("a withheld figure standing equal to another edition's printed figure is named at its full coordinate", {
  # Without an identity to recover it, bw500's withheld bsi row still stands
  # equal to the gestational edition's printed row at 17, which is reported
  # under its own status and named at the mark's own coordinate, not a composed
  # measure path.
  findings <- audit_fx_run(
    audit_fx_division(overall_n = 25L, ga24_n = 17L), list())
  rows <- findings[findings$edition == "bw500" & findings$table == "n_infections", ]
  expect_identical(nrow(rows), 5L)
  expect_identical(rows$status, rep("printed-equal", 5L))
  expect_identical(rows$given_by, rep("ga24: n_infections[inf_type=bsi]", 5L))
})

# --- The identity belongs to one edition and one row ------------------------

test_that("an identity is never credited with another edition's withheld cell", {
  # The gestational edition's withheld bsi row happens to stand at exactly the
  # value that the identity gives. The identity names bw500, so only bw500's
  # row may be given back under it; the gestational row keeps its own status.
  editions <- audit_fx_division(overall_n = 25L, ga24_n = 17L,
                                ga24_withheld = TRUE)
  findings <- audit_fx_run(editions, audit_fx_identities)
  recovered <- findings[findings$status == "recovered", ]
  expect_identical(nrow(recovered), 1L)
  expect_identical(recovered$edition, "bw500")
  expect_identical(recovered$identity, "bw-division-n-infections-bsi")
  ga_row <- findings[findings$edition == "ga24", ]
  expect_identical(nrow(ga_row), 5L)
  expect_identical(ga_row$status, rep("no-identity", 5L))
})

test_that("a keyless figure mark yields an identity to the bin its target names alone", {
  # A whole-piece mark covers both bins of the withheld figure, and both
  # happen to stand at 4, the value that the identity gives; it names bin 1000
  # and must not be credited with the bin 1500 row it happens to equal.
  overall <- list(birth_weight_figure = audit_fx_figure("1000" = 9,
                                                       "1500" = 2))
  bw1000 <- list(birth_weight_figure = audit_fx_figure("1000" = 2))
  bwrest <- list(birth_weight_figure = audit_fx_figure("1000" = 3))
  bw500 <- list(birth_weight_figure = audit_fx_figure("1000" = 4,
                                                      "1500" = 4))
  marks <- list(audit_fx_mark("birth_weight_figure", "frequency"))
  findings <- audit_fx_run(list(
    overall = audit_fx_edition("overall", overall, overall,
                               audit_fx_index()),
    bw1000 = audit_fx_edition("bw1000", bw1000, bw1000, audit_fx_index()),
    bwrest = audit_fx_edition("bwrest", bwrest, bwrest, audit_fx_index()),
    bw500 = audit_fx_pair("bw500", bw500, marks)),
    list(audit_fx_figure_identity(
      "bw-division-frequency-bin-1000", "overall",
      c("bw1000", "bwrest"))))
  recovered <- findings[findings$status == "recovered", ]
  expect_identical(nrow(recovered), 1L)
  expect_identical(recovered$row, "1000")
  bin_1500 <- findings[findings$row == "1500", ]
  expect_identical(nrow(bin_1500), 1L)
  expect_identical(bin_1500$status, "no-identity")
})

test_that("the text NA and an unrecorded key credit their own rows, not each other's", {
  # `cat=<NA>` names a key stored as a missing value; `cat=NA` names the key
  # stored as the text "NA". The credit comparison reads rows by their key
  # text, so the two must not render alike: an identity for the text row
  # would otherwise be credited with the unrecorded row it renders like.
  na_rows <- function(count) {
    data.frame(cat = c(NA_character_, "NA"), count = count,
               stringsAsFactors = FALSE)
  }
  na_slot_keys <- c(audit_fx_slot_keys, list(n_na = "cat"))
  marks <- list(audit_fx_mark("n_na"))
  identity <- list(
    name = "na-text-row-n-count",
    target = list(edition = "bw500", table = "n_na", part = "",
                  keys = c(cat = "NA")),
    total = list(edition = "overall", table = "n_na", part = "",
                 keys = c(cat = "NA")),
    components = list())
  # The published side must carry the blanking under exactly the
  # declarations this run injects: the key column those declarations name
  # stays printed, the count blanks — the fixture's hand-blanking gives
  # that under those same declarations, and the index rows come from the
  # same keyless mark the stored pair carries.
  editions <- list(
    bw500 = audit_fx_edition(
      "bw500",
      audit_fx_publish_hand(list(n_na = na_rows(c(7L, 5L))),
                            audit_fx_mark_parts(marks[[1]]), na_slot_keys),
      list(n_na = na_rows(c(7L, 5L))), do.call(audit_fx_index, marks)),
    overall = audit_fx_edition(
      "overall", list(n_na = na_rows(c(NA_integer_, 5L))),
      list(n_na = na_rows(c(NA_integer_, 5L))), audit_fx_index()))
  findings <- audit_fx_run(editions, list(identity),
                           slot_keys = na_slot_keys)
  expect_identical(sort(findings$row), c("cat=<NA>", "cat=NA"))
  recovered <- findings[findings$status == "recovered", ]
  expect_identical(nrow(recovered), 1L)
  expect_identical(recovered$row, "cat=NA")
  expect_identical(recovered$true_value, 5)
  expect_identical(recovered$identity, "na-text-row-n-count")
})

test_that("a printed-equal reading does not cross the text NA and an unrecorded key", {
  # The printed-equal comparison names the row by the same key text; an
  # unrecorded key in the withheld edition must not find its value printed
  # at the row another edition keys by the text "NA".
  marks <- list(audit_fx_mark("n_na"))
  na_slot_keys <- c(audit_fx_slot_keys, list(n_na = "cat"))
  na_twin <- list(n_na = data.frame(cat = c(NA_character_, "NA"),
                                    count = c(7L, 4L),
                                    stringsAsFactors = FALSE))
  editions <- list(
    bw500 = audit_fx_edition(
      "bw500",
      audit_fx_publish_hand(na_twin, audit_fx_mark_parts(marks[[1]]),
                            na_slot_keys),
      na_twin, do.call(audit_fx_index, marks)),
    overall = audit_fx_edition(
      "overall",
      list(n_na = data.frame(cat = "NA", count = 7L)),
      list(n_na = data.frame(cat = "NA", count = 7L)),
      audit_fx_index()))
  findings <- audit_fx_run(editions, list(), slot_keys = na_slot_keys)
  expect_identical(nrow(findings), 2L)
  expect_identical(findings$status, rep("no-identity", 2L))
})

test_that("a scalar cell marked under the engine's part n answers the identity reading the slot whole", {
  # The engine writes either spelling for a scalar's single count
  # (`withhold_cells()` in neoipcr's R/calc-api.R); the identity reads the slot
  # whole
  # under an empty part and the mark was recorded as part n, and the audit
  # must know they name the one figure.
  editions <- list(
    overall = audit_fx_edition("overall", list(n_departments = 4L),
                               list(n_departments = 4L), audit_fx_index()),
    bw1000 = audit_fx_edition("bw1000", list(n_departments = 2L),
                               list(n_departments = 2L), audit_fx_index()),
    bwrest = audit_fx_edition("bwrest", list(n_departments = 1L),
                               list(n_departments = 1L), audit_fx_index()),
    bw500 = audit_fx_pair(
      "bw500", list(n_departments = 1L),
      list(audit_fx_mark("n_departments", "n"))))
  identity <- list(
    name = "bw-division-n-departments",
    target = list(edition = "bw500", table = "n_departments", part = "",
                  keys = character()),
    total = list(edition = "overall", table = "n_departments", part = "",
                 keys = character()),
    components = list(
      list(edition = "bw1000", table = "n_departments", part = "",
           keys = character()),
      list(edition = "bwrest", table = "n_departments", part = "",
           keys = character())))
  findings <- audit_fx_run(editions, list(identity))
  recovered <- findings[findings$status == "recovered", ]
  expect_identical(nrow(recovered), 1L)
  expect_identical(recovered$edition, "bw500")
  expect_identical(recovered$true_value, 1)
  expect_identical(recovered$candidate, 1)
  expect_identical(recovered$identity, "bw-division-n-departments")
})

test_that("a scalar identity naming the part n over a mark recorded under n recovers", {
  # The engine writes a scalar's single count under either spelling; an
  # identity may name the one its mark was recorded under.
  editions <- list(
    overall = audit_fx_edition("overall", list(n_departments = 4L),
                               list(n_departments = 4L), audit_fx_index()),
    bw1000 = audit_fx_edition("bw1000", list(n_departments = 2L),
                               list(n_departments = 2L), audit_fx_index()),
    bwrest = audit_fx_edition("bwrest", list(n_departments = 1L),
                               list(n_departments = 1L), audit_fx_index()),
    bw500 = audit_fx_pair(
      "bw500", list(n_departments = 1L),
      list(audit_fx_mark("n_departments", "n"))))
  identity <- list(
    name = "bw-division-n-departments-n",
    target = list(edition = "bw500", table = "n_departments", part = "n",
                  keys = character()),
    total = list(edition = "overall", table = "n_departments", part = "",
                 keys = character()),
    components = list(
      list(edition = "bw1000", table = "n_departments", part = "",
           keys = character()),
      list(edition = "bwrest", table = "n_departments", part = "",
           keys = character())))
  findings <- audit_fx_run(editions, list(identity))
  recovered <- findings[findings$status == "recovered", ]
  expect_identical(nrow(recovered), 1L)
  expect_identical(recovered$identity, "bw-division-n-departments-n")
})

test_that("a scalar identity naming another part stays unused, not credited through the slot", {
  # A scalar slot is marked whole or under `n`, and those are the two
  # spellings the engine accepts for its single count; `total` names a table
  # column, never a figure of a scalar. An identity naming any other part
  # for a scalar's cell stands for no figure the audit could read, and falls
  # to the unused-identity warning like any identity that matches nothing.
  editions <- list(
    overall = audit_fx_edition("overall", list(n_departments = 4L),
                               list(n_departments = 4L), audit_fx_index()),
    bw1000 = audit_fx_edition("bw1000", list(n_departments = 2L),
                               list(n_departments = 2L), audit_fx_index()),
    bwrest = audit_fx_edition("bwrest", list(n_departments = 1L),
                               list(n_departments = 1L), audit_fx_index()),
    bw500 = audit_fx_pair(
      "bw500", list(n_departments = 1L),
      list(audit_fx_mark("n_departments", "n"))))
  identity <- list(
    name = "bw-division-n-departments-total",
    target = list(edition = "bw500", table = "n_departments", part = "total",
                  keys = character()),
    total = list(edition = "overall", table = "n_departments", part = "",
                 keys = character()),
    components = list(
      list(edition = "bw1000", table = "n_departments", part = "",
           keys = character()),
      list(edition = "bwrest", table = "n_departments", part = "",
           keys = character())))
  warn <- NULL
  findings <- withCallingHandlers(
    audit_fx_run(editions, list(identity)),
    warning = function(w) {
      if (inherits(w, "audit_identity_unused")) warn <<- w
      invokeRestart("muffleWarning")
    })
  expect_s3_class(warn, "audit_identity_unused")
  expect_false("recovered" %in% findings$status)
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
  # Both stand alike in the overall edition, which is worth a look for the
  # count alone.
  expect_identical(rows$status[rows$measure == "total"], "printed-equal")
  expect_identical(rows$status[rows$measure == "flag"], "no-identity")
  # The text measure stands withheld too, but no number was taken from it.
  expect_identical(rows$status[rows$measure == "notes"], "no-identity")
  expect_true(is.na(rows$true_value[rows$measure == "notes"]))
})

test_that("a part mark naming a text withholds nothing and enumerates nothing", {
  # The engine refuses a part that names neither a numeric nor a logical
  # non-layout column, so no published dataset can carry such a mark; where
  # the audit is handed one anyway, it must find no blank and enumerate no
  # figure — never read a text column as a withheld measure. A flag is a
  # measure that a part names.
  keys <- c(audit_fx_slot_keys, list(n_flags = "inf_type"))
  twin <- list(n_flags = audit_fx_flags(17L, TRUE))
  expect_identical(
    audit_blankable_columns(
      twin$n_flags, part = "flag", slot_keys = "inf_type",
      layout_columns = audit_fx_layout),
    "flag")
  part_text <- audit_blankable_columns(
    twin$n_flags, part = "notes", slot_keys = "inf_type",
    layout_columns = audit_fx_layout)
  expect_identical(part_text, character())
  marks <- list(audit_fx_mark("n_flags", "notes", c(inf_type = "bsi")))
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

# --- The CSV -------------------------------------------------------------------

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

test_that("the findings CSV carries a decimal value back at full precision", {
  # A row-wise format would coerce the row to one common text and round the
  # computed figures to seven significant digits; each column is written on
  # its own, so a value read back from the file equals what the audit held.
  findings <- audit_fx_run(audit_fx_division(overall_n = 25L),
                           audit_fx_identities)
  findings$true_value[[1]] <- 0.1 + 0.2
  findings$candidate[[1]] <- 1 / 3
  path <- withr::local_tempfile(fileext = ".csv")
  audit_write_csv(findings, path)
  read_back <- utils::read.csv(path, stringsAsFactors = FALSE,
                               check.names = FALSE)
  expect_identical(read_back$true_value[[1]], 0.1 + 0.2)
  expect_identical(read_back$candidate[[1]], 1 / 3)
})

# --- The Reference Reports' list of identities ----------------------------------

test_that("the list declares the identities that close on the five published editions", {
  # The list's entries by name, each naming editions that are published.
  env <- new.env(parent = baseenv())
  source(audit_list, local = env)
  identities <- get("audit_identities", envir = env)
  class_tables <- c("incidence_density_rate_table",
                    "dev_ass_incidence_density_rate_table",
                    "usage_density_rate_table", "patients_exposed_table")
  # The names are those that the build gives its datasets, so that the command
  # it prints for the audit finds these identities.
  source(report_path("common", "reference-editions.R"), local = env)
  published <- env$reference_edition_slugs()
  factors <- c("cvc", "pvc", "inv", "niv", "ab", "human_milk", "probiotic",
               "kangaroo_care")
  within <- c("days-inv-from-vs", "days-niv-from-vs",
              paste0("days-", factors), paste0("total-days-", factors),
              paste0("patients-exposed-", c("cvc", "pvc", "inv", "niv")),
              paste0("patients-exposed-ab-from-",
                     c("access", "watch", "reserve"), "-share"),
              paste0("days-", c("a", "w", "r"), "-from-share"))
  counts <- c("n_patients", "n_surgical_patients", "n_surgical_procedures")
  count_names <- paste(rep(published[-1], each = length(counts)), "count",
                       gsub("_", "-", counts), sep = "-")
  expect_identical(
    vapply(identities, function(identity) identity$name, character(1)),
    c(count_names,
      paste(rep(published[-1], each = length(class_tables)), "contributors",
            class_tables, sep = "-"),
      paste(rep(published, each = length(within)), within, sep = "-"),
      paste("overall", c("surgical", "operations"),
            rep(c("patients", "procedures"), each = 2L), sep = "-")))
  # Those that can give another figure for valid records, by the side on which
  # it lies. Any other miss is one that the audit tells its reader to look at.
  of_kind <- function(holds) {
    vapply(Filter(\(i) audit_identity_holds(i) == holds, identities),
           `[[`, "", "name")
  }
  expect_identical(of_kind("at-least"), count_names)
  expect_identical(
    of_kind("at-most"),
    c(paste0(published[-1], "-contributors-dev_ass_incidence_density_rate_table"),
      paste(rep(published, each = 2L), c("days-inv-from-vs", "days-niv-from-vs"),
            sep = "-")))
  expect_identical(
    of_kind("some"),
    paste(rep(published, each = 3L), "patients-exposed-ab-from",
          c("access", "watch", "reserve"), "share", sep = "-"))
  expect_length(of_kind("all"), 131L)
  others <- identities[-seq_along(count_names)]
  subtracting <- lengths(lapply(others, `[[`, "components")) > 0L
  expect_match(vapply(others[subtracting], `[[`, "", "name"), "from-vs$")
  cited <- unlist(lapply(identities, function(identity) {
    vapply(c(list(identity$target), list(identity$total),
             identity$components),
           function(spec) spec$edition, character(1))
  }))
  expect_true(all(cited %in% published))
  other_part <- c("500-999-g" = "1000-1499-g", "1000-1499-g" = "500-999-g",
                  "24-27-weeks" = "28-31-weeks", "28-31-weeks" = "24-27-weeks")
  expect_setequal(names(other_part), published[-1])
  for (identity in identities[seq_along(count_names)]) {
    slot <- gsub("-", "_", sub("^.*-count-", "", identity$name))
    part <- sub("-count-.*$", "", identity$name)
    count <- function(edition) {
      list(edition = edition, table = slot, part = "total", keys = character())
    }
    expect_identical(identity$total, count("overall"))
    expect_identical(identity$target, count(part))
    expect_identical(identity$components, list(count(other_part[[part]])))
  }
})

test_that("each identity of the counts recovers its figure where it holds", {
  env <- new.env(parent = baseenv())
  source(audit_list, local = env)
  identities <- Filter(\(i) grepl("-count-", i$name, fixed = TRUE),
                       env$audit_identities)
  expect_length(identities, 12L)
  sizes <- c(overall = 25, "500-999-g" = 17, "1000-1499-g" = 8,
             "24-27-weeks" = 6, "28-31-weeks" = 19)
  for (identity in identities) {
    editions <- Map(function(name, size) {
      audit_fx_pair(
        name,
        stats::setNames(list(audit_fx_patients(size)), identity$target$table),
        if (name == identity$target$edition)
          list(audit_fx_mark(identity$target$table)) else list())
    }, names(sizes), sizes)
    findings <- audit_fx_run(editions, list(identity), printed_equal = FALSE)
    found <- findings[findings$status == "recovered", ]
    expect_identical(found$edition, identity$target$edition,
                     info = identity$name)
    expect_identical(found$candidate, sizes[[identity$target$edition]],
                     info = identity$name)
  }
})

test_that("each identity of the overall report is asked in the audit", {
  # Each figure is withheld by itself here, and the audit has to say that it is
  # given back.
  env <- new.env(parent = baseenv())
  source(audit_list, local = env)
  identities <- get("audit_identities", envir = env)
  within <- identities[vapply(identities, function(identity) {
    identity$target$edition == "overall"
  }, logical(1))]
  expect_length(within, 32L)
  twin <- withheld_base()$ref
  # The invented import gives each column days of its own, where a real one is
  # consistent.
  usage <- twin$usage_density_rate_table
  twin$usage_density_rate_table$n[usage$factor == "vs"] <-
    sum(usage$n[usage$factor %in% c("inv", "niv")])
  # So are its numbers of patients.
  statement <- twin$table_contributors
  exposed <- twin$patients_exposed_table
  twin$patients_exposed_table$n[
    exposed$factor == "ab" & exposed$measure == "patients_exposed"] <-
    statement$n_patients[statement$table == "usage_density_rate_table" &
                           statement$row %in% "access_share"]
  for (identity in within) {
    published <- neoipcr::withhold_cells(
      twin, identity$target$table, part = identity$target$part,
      keys = identity$target$keys)
    findings <- audit_fx_run_engine(
      list(overall = audit_fx_edition("overall", published, twin,
                                      published$withheld)),
      list(identity))
    expect_identical(findings$status, "recovered", info = identity$name)
    expect_identical(findings$identity, identity$name)
  }
})

test_that("the list's identities give the withheld figures back from the five editions", {
  env <- new.env(parent = baseenv())
  source(audit_list, local = env)
  # Those that stand for the two counts the editions below withhold; the
  # warning on identities that check nothing would name the others.
  identities <- Filter(function(identity) {
    identity$target$table == "n_patients" &&
      identity$target$edition %in% c("500-999-g", "24-27-weeks")
  }, get("audit_identities", envir = env))
  ga_fx <- function(...) {
    counts <- c(...)
    counts <- counts[!is.na(counts) & counts > 0]
    list(frequency = data.frame(
      gestational_age_cat = as.numeric(names(counts)),
      n = as.integer(counts), stringsAsFactors = FALSE))
  }
  fx_built <- function(name, patients, marks = list(), ga_figure = NULL) {
    twin <- list(n_patients = audit_fx_patients(patients))
    if (!is.null(ga_figure)) {
      twin$gestational_age_figure <- ga_figure
    }
    audit_fx_pair(name, twin, marks)
  }
  # Two editions withhold their number of patients, which the list has
  # identities for. The 500 to 999 g edition's figure withholds its bar at
  # 178.5 as well, which no identity of the list covers.
  bw_twin <- list(n_patients = audit_fx_patients(17),
                  gestational_age_figure =
                    ga_fx("171.5" = 1, "178.5" = 3, "185.5" = 1))
  bw_marks <- list(audit_fx_mark("n_patients", cell = 1L),
                   audit_fx_mark("gestational_age_figure", "frequency",
                                 c(gestational_age_cat = "178.5"),
                                 cell = 2L))
  bw_routes <- audit_fx_publish_routes(bw_twin, bw_marks)
  expect_identical(bw_routes$hand, c(FALSE, TRUE))
  editions <- list(
    overall = fx_built("overall", 25,
                       ga_figure = ga_fx("164.5" = 9, "171.5" = 2,
                                         "178.5" = 4, "185.5" = 2,
                                         "199.5" = 2, "206.5" = 6)),
    "500-999-g" = audit_fx_edition(
      "500-999-g", bw_routes$published, bw_twin,
      rbind(bw_routes$published$withheld, audit_fx_index(bw_marks[[2]]))),
    "1000-1499-g" = fx_built("1000-1499-g", 8,
                             ga_figure = ga_fx("171.5" = 2, "178.5" = 1)),
    "24-27-weeks" = fx_built("24-27-weeks", 8,
                         list(audit_fx_mark("n_patients", cell = 1L))),
    "28-31-weeks" = fx_built("28-31-weeks", 17))
  cnd <- NULL
  findings <- withCallingHandlers(
    audit_fx_run(editions, identities),
    warning = function(w) {
      if (inherits(w, "audit_identity_unused")) {
        cnd <<- w
        invokeRestart("muffleWarning")
      } else {
        # The run over the list must give no other warning either: only the
        # identity-unused warning is held aside for the assertion below, and
        # any other ends the test.
        rlang::abort(
          paste0("unexpected warning while the audit ran over the list of ",
                 "identities: ", conditionMessage(w)),
          parent = w)
      }
    })
  expect_null(cnd)
  recovered <- findings[findings$status == "recovered", ]
  expect_identical(nrow(recovered), 2L)
  expect_identical(
    sort(recovered$identity),
    c("24-27-weeks-count-n-patients", "500-999-g-count-n-patients"))
  bw <- recovered[recovered$edition == "500-999-g" &
                    recovered$table == "n_patients", ]
  expect_identical(bw$true_value, 17)
  expect_identical(
    bw$given_by,
    paste("overall: n_patients$total", "1000-1499-g: n_patients$total",
          sep = " - "))
  ga <- recovered[recovered$edition == "24-27-weeks", ]
  expect_identical(ga$true_value, 8)
  expect_identical(
    ga$given_by,
    paste("overall: n_patients$total", "28-31-weeks: n_patients$total",
          sep = " - "))
  # The withheld bar at 178.5 days stands outside every declared identity and
  # equals no other edition's printed bar there, so it answers `no-identity`.
  bin_row <- findings[findings$table == "gestational_age_figure", ]
  expect_identical(bin_row$status, "no-identity")
  # Each withheld slot prints its four measures other than `total` unchanged
  # in the editions whose counts stand equal, so those measures report as
  # printed-equal; the identities recover the two counts alone.
  expect_identical(sum(findings$status == "printed-equal"), 8L)
  expect_identical(nrow(findings), 11L)
})

test_that("a class's withheld number of patients is recovered from any contributors' statement that keeps it", {
  env <- new.env(parent = baseenv())
  source(audit_list, local = env)
  identities <- get("audit_identities", envir = env)
  # The run holds this one edition, so the identities of the others are left
  # out, which the run would only name as unsupplied.
  identities <- Filter(\(i) startsWith(i$name, "500-999-g-contributors-"),
                       identities)
  slot_keys <- c(audit_fx_slot_keys,
                 list(table_contributors = c("table", "abr", "row")))
  tables <- vapply(identities, \(i) i$total$keys[["table"]], character(1))
  twin <- list(
    n_patients = audit_fx_patients(17),
    table_contributors = data.frame(
      table = tables, abr = NA_character_, row = NA_character_,
      n_departments = 5L, n_patients = 17L, stringsAsFactors = FALSE))
  total <- audit_fx_mark("n_patients", cell = 1L)
  # `silent` names the tables whose statement leaves its patients out.
  found <- function(silent) {
    marks <- c(list(total), Map(
      \(table, cell) audit_fx_mark("table_contributors", "n_patients",
                                   c(table = table), cell = cell),
      silent, seq_along(silent) + 1L, USE.NAMES = FALSE))
    findings <- audit_recoveries(
      list("500-999-g" = audit_fx_edition(
        "500-999-g", audit_fx_publish(twin, marks, slot_keys = slot_keys),
        twin, do.call(audit_fx_index, marks))),
      identities, slot_keys = slot_keys, layout_columns = audit_fx_layout,
      figure_axis_pieces = audit_fx_axis_pieces)
    findings[findings$table == "n_patients" & findings$measure == "total", ]
  }
  expect_identical(length(tables), 4L)
  for (kept in tables) {
    row <- found(setdiff(tables, kept))
    expect_identical(row$status, "recovered", info = kept)
    expect_identical(row$identity, paste0("500-999-g-contributors-", kept))
  }
  expect_identical(found(tables)$status, "not-given-back")
})

test_that("the class count from the overall bars answers on its own, and only on its conditions", {
  # An identity over the bins of a figure, declared as a caller declares it:
  # the audit reads the held bars as printed and the absent ones as the zero of
  # a bar that their ladder admits. Where the value that it gives is not the
  # withheld one, the run must report the count as not given back rather than
  # name a wrong one.
  bars <- list(
    name = "24-27-weeks-n-patients-from-bars",
    target = list(edition = "24-27-weeks", table = "n_patients",
                  part = "total", keys = character()),
    total = list(edition = "overall", table = "n_patients",
                 part = "total", keys = character()),
    components = lapply(
      c(101.5, 108.5, 115.5, 122.5, 129.5, 136.5, 143.5, 150.5, 157.5,
        164.5,
        199.5, 206.5, 213.5, 220.5, 227.5, 234.5, 241.5, 248.5, 255.5,
        262.5, 269.5, 276.5, 283.5, 290.5),
      function(bin) {
        list(edition = "overall", table = "gestational_age_figure",
             part = "frequency",
             keys = c(gestational_age_cat = as.character(bin)))
      }))
  ga_fx <- function(...) {
    counts <- c(...)
    counts <- counts[!is.na(counts) & counts > 0]
    list(frequency = data.frame(
      gestational_age_cat = as.numeric(names(counts)),
      n = as.integer(counts), stringsAsFactors = FALSE))
  }
  overall_twin <- list(
    n_patients = audit_fx_patients(25),
    gestational_age_figure = ga_fx("164.5" = 9, "171.5" = 2, "178.5" = 4,
                                   "185.5" = 2, "199.5" = 2, "206.5" = 6))
  editions <- list(
    overall = audit_fx_edition("overall", overall_twin, overall_twin,
                               audit_fx_index()),
    "24-27-weeks" = audit_fx_pair(
      "24-27-weeks", list(n_patients = audit_fx_patients(8)),
      list(audit_fx_mark("n_patients", cell = 1L))))
  findings <- audit_fx_run(editions, list(bars))
  recovered <- findings[findings$status == "recovered", ]
  expect_identical(nrow(recovered), 1L)
  expect_identical(recovered$identity, "24-27-weeks-n-patients-from-bars")
  expect_identical(recovered$true_value, 8)
  expect_identical(recovered$candidate, 8)
  # The citation names the bars as read: the held ones from their rows, and
  # bars 101.5 and 290.5 from the zero reading the ladder admits — the piece
  # holds no row at either.
  expect_match(recovered$given_by, "gestational_age_cat=101.5]", fixed = TRUE)
  expect_match(recovered$given_by, "gestational_age_cat=290.5]", fixed = TRUE)
  editions[["24-27-weeks"]] <- audit_fx_pair(
    "24-27-weeks", list(n_patients = audit_fx_patients(9)),
    list(audit_fx_mark("n_patients", cell = 1L)))
  findings <- audit_fx_run(editions, list(bars))
  expect_identical(nrow(findings[findings$status == "recovered", ]), 0L)
  total_row <- findings[findings$measure == "total", ]
  expect_identical(total_row$status, "not-given-back")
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
  # `--long=value` is the form the shared `parse_args()` documents and
  # accepts, and `--edition` is not special: the collector takes the glued
  # form too, or the edition passes through to `parse_args()` unused and a
  # partial audit reads as a clean one.
  glued <- audit_split_edition_args(
    c("--edition=overall=a.json,b.json", "--output", "findings.csv"))
  expect_identical(glued$editions, "overall=a.json,b.json")
  expect_identical(glued$rest, c("--output", "findings.csv"))
  expect_error(audit_split_edition_args("--edition="),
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
  write_pair <- function(pub, tw) {
    published_path <- withr::local_tempfile(fileext = ".json",
                                            .local_envir = parent.frame())
    twin_path <- withr::local_tempfile(fileext = ".json",
                                       .local_envir = parent.frame())
    audit_fx_write_lines_lf(jsonlite::serializeJSON(pub, pretty = FALSE),
                         published_path)
    audit_fx_write_lines_lf(jsonlite::serializeJSON(tw, pretty = FALSE),
                         twin_path)
    c(published_path, twin_path)
  }
  write_identities <- function(body) {
    path <- withr::local_tempfile(fileext = ".R",
                                  .local_envir = parent.frame())
    audit_fx_write_lines_lf(c("audit_identities <- list(", body, ")"), path)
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
    "target = list(edition = 'overall', table = 'n_patients', ",
    "part = 'total', keys = c(ward = 'no-such-ward')), ",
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
    "target = list(edition = 'overall', table = 'n_patients', ",
    "part = 'total', keys = character()), ",
    "total = list(edition = 'overall', table = 'n_patients', ",
    "part = 'total', keys = character()), components = 'not a list')"))
  run <- audit_run_entry(c("--edition",
                           shQuote(paste0("overall=", paths[[1]], ",",
                                          paths[[2]])),
                           "--identities", shQuote(malformed)))
  expect_identical(run$status, 1L)
  expect_true(any(grepl("malformed", run$output, fixed = TRUE)))
})

test_that("the entry counts the figures it could not check and those no identity stands for", {
  edition <- audit_fx_control_pair()
  paths <- c(withr::local_tempfile(fileext = ".json"),
             withr::local_tempfile(fileext = ".json"))
  audit_fx_write_lines_lf(jsonlite::serializeJSON(edition$published), paths[1])
  audit_fx_write_lines_lf(jsonlite::serializeJSON(edition$twin), paths[2])
  csv <- withr::local_tempfile(fileext = ".csv")
  run <- audit_run_entry(c(
    "--edition", shQuote(paste0("overall=", paths[1], ",", paths[2])),
    "--output", shQuote(csv)))
  expect_identical(run$status, 0L)
  findings <- utils::read.csv(csv, encoding = "UTF-8")
  count <- sum(findings$status == "not-checked")
  expect_gt(count, 0L)
  expect_match(paste(run$output, collapse = "\n"),
               sprintf("Not checked: %d withheld figures", count),
               fixed = TRUE)
  expect_match(paste(run$output, collapse = "\n"),
               sprintf("no-identity %d", sum(findings$status == "no-identity")),
               fixed = TRUE)
  # No identity was given, so the audit says that it weighed nothing.
  expect_match(paste(run$output, collapse = "\n"),
               sprintf(paste("It weighed 0 of the %d withheld figures against",
                             "an identity, and %d not."),
                       nrow(findings), nrow(findings)),
               fixed = TRUE)
  # An identity weighs the figure that it gives a value for. One whose own
  # figures are withheld gives none, and so weighs nothing, although the
  # figure is reported as not given back.
  cell <- function(table, keys) {
    sprintf(paste0("list(edition = 'overall', table = '%s', part = '%s', ",
                   "keys = c(%s))"), table,
            if (table == "ssi_rate_table") "n_ssi" else "n", keys)
  }
  printed <- cell("incidence_density_rate_table", "inf = 'hap'")
  withheld <- cell("ssi_rate_table", paste("row_kind = 'overall', level = NA,",
                                           "parent_group = NA"))
  for (total in list(list(text = printed, weighed = 1L),
                     list(text = withheld, weighed = 0L))) {
    identities <- withr::local_tempfile(fileext = ".R")
    audit_fx_write_lines_lf(c(
      "audit_identities <- list(list(name = 'invented',",
      paste0("target = ",
             cell("incidence_density_rate_table", "inf = 'nec'"), ","),
      paste0("total = ", total$text, ", components = list(", printed, ")))")),
      identities)
    run <- audit_run_entry(c(
      "--edition", shQuote(paste0("overall=", paths[1], ",", paths[2])),
      "--identities", shQuote(identities)))
    text <- paste(run$output, collapse = "\n")
    expect_match(text, "not-given-back 1[^0-9]", info = total$text)
    expect_match(text, sprintf("It weighed %d of the ", total$weighed),
                 fixed = TRUE, info = total$text)
  }
})

# The files of an entry run on the control pair, in the folder `dir`: a class or
# range of its own withholds a row that its twin holds; the overall dataset
# withholds what its twin does and nothing else. `change` is applied to every
# dataset before it is written. Returns the `--edition` arguments.
audit_fx_entry_editions <- function(dir, change = function(dataset) dataset,
                                    twinless = character()) {
  pair <- audit_fx_control_pair()
  overall <- pair$twin
  overall$metadata$edition_withholding <- NULL
  files <- list(overall = list(overall, pair$twin),
                "500-999-g" = list(pair$published, pair$twin))
  unlist(lapply(names(files), function(name) {
    datasets <- files[[name]][if (name %in% twinless) 1L else 1:2]
    paths <- vapply(seq_along(datasets), function(i) {
      path <- file.path(dir, sprintf("%s-%d.json", name, i))
      audit_fx_write_lines_lf(
        jsonlite::serializeJSON(change(datasets[[i]])), path)
      path
    }, character(1))
    c("--edition", shQuote(paste0(name, "=", paste(paths, collapse = ","))))
  }))
}

# A list of identities in the folder `dir`, each given as `c(name, edition and
# row of its target, row of the overall dataset that is its total)`, the last
# also as the code of another coordinate, and the further fields `extra` by the
# name of an identity. Returns the `--identities` arguments.
audit_fx_entry_list <- function(dir, ..., extra = character()) {
  term <- function(edition, inf) {
    sprintf(paste0("list(edition = '%s', ",
                   "table = 'incidence_density_rate_table', part = 'n', ",
                   "keys = c(inf = '%s'))"), edition, inf)
  }
  entries <- vapply(list(...), function(entry) {
    further <- if (entry[[1]] %in% names(extra)) extra[[entry[[1]]]] else ""
    sprintf("list(name = '%s', target = %s, total = %s, components = list()%s)",
            entry[[1]], term(entry[[2]], entry[[3]]),
            if (startsWith(entry[[4]], "list(")) entry[[4]] else
              term("overall", entry[[4]]), further)
  }, character(1))
  path <- file.path(dir, "identities.R")
  audit_fx_write_lines_lf(
    c("audit_identities <- list(", paste(entries, collapse = ",\n"), ")"),
    path)
  c("--identities", shQuote(path))
}

test_that("the entry says whether the identities fit the datasets, and for which edition it has no true value", {
  dir <- withr::local_tempdir()
  csv <- file.path(dir, "findings.csv")
  run <- audit_run_entry(c(
    audit_fx_entry_editions(dir),
    audit_fx_entry_list(
      dir, c("same-figure", "500-999-g", "nec", "nec"),
      c("other-figure", "500-999-g", "nec", "hap"),
      c("usual-other-figure", "500-999-g", "nec", "hap"),
      # Its total is a figure that both datasets of the overall edition withhold.
      c("no-total", "500-999-g", "nec", paste0(
        "list(edition = 'overall', table = 'ssi_rate_table', part = 'n_ssi', ",
        "keys = c(row_kind = 'overall', level = NA, parent_group = NA))")),
      c("printed-figure", "500-999-g", "hap", "hap"),
      c("overall-figure", "overall", "hap", "hap"),
      c("absent-edition", "24-27-weeks", "nec", "nec"),
      extra = c("usual-other-figure" = ", holds = 'some'")),
    "--output", shQuote(csv)))
  expect_identical(run$status, 0L)
  text <- paste(run$output, collapse = "\n")
  expect_match(text, "Recovered figures", fixed = TRUE)
  expect_match(text, "\nFor overall, the twin withholds all", fixed = TRUE)
  expect_match(text, "\nThe identities: 3 of 7 give their figure", fixed = TRUE)
  # A miss that a valid record can cause needs nothing done; any other says what
  # to do next.
  expect_match(text, paste0("\n1 give another figure[^:]* This is usual; ",
                            "nothing to do[^:]*:\n  usual-other-figure\n"))
  expect_match(text, paste0("\nLOOK: 1 give another figure[^:]*list of ",
                            "validation exceptions[^:]*correct the list[^:]*:",
                            "\n  other-figure\n"))
  expect_match(text, paste0("\n1 could not be asked[^:]* This is usual; ",
                            "nothing to do[^:]*:\n  no-total\n"))
  expect_match(text, paste0("\n1 could not be asked[^:]* does not have[^:]* ",
                            "Give all[^:]*:\n  absent-edition\n"))
  # What the identities did in this run, each in one group alone.
  expect_match(text, "\n3 of the 7 identities weighed a withheld figure",
               fixed = TRUE)
  expect_match(text, paste0("\n1 of the 7 identities stand for a withheld ",
                            "figure and weighed nothing[^:]* This is usual; ",
                            "nothing to do\\.\n"))
  expect_match(text, paste0("\n2 of the 7 identities checked nothing, since ",
                            "the run withholds no figure of theirs: ",
                            "printed-figure, overall-figure\\. This is usual; ",
                            "nothing to do\\.\n"))
  expect_match(text, "1 of the 7 identities [^:]*unknown[^:]*: absent-edition\\.")
  expect_length(gregexpr("since the run withholds", text, fixed = TRUE)[[1]], 1L)
  # Each status of the run is explained once, where it is counted.
  for (status in c("recovered", "no-identity", "not-checked")) {
    expect_match(text, sprintf("\n  %s: [A-Z]", status), info = status)
  }
  expect_no_match(text, "\n  no-unwithheld-twin: ", fixed = TRUE)
  # The answers stand in a file beside the findings, without any figure.
  answers <- utils::read.csv(file.path(dir, "findings.identities.csv"))
  expect_identical(
    answers,
    data.frame(
      identity = c("same-figure", "other-figure", "usual-other-figure",
                   "no-total", "printed-figure", "overall-figure",
                   "absent-edition"),
      edition = c(rep("500-999-g", 5L), "overall", "24-27-weeks"),
      holds = c("all", "all", "some", rep("all", 4L)),
      answer = c("holds", answers$answer[2:3], "not-known", "holds", "holds",
                 "not-known"),
      look = c(FALSE, TRUE, rep(FALSE, 5L)),
      checked = c(rep("weighed", 3L), "not-printed",
                  rep("nothing-withheld", 2L), "unknown")))
  expect_true(all(answers$answer[2:3] %in% c("higher", "lower")))
})

test_that("an edition that no identity is for is named, and the run does not end as a clean one", {
  dir <- withr::local_tempdir()
  # The names of the editions as given do not include the list's.
  run <- audit_run_entry(c(
    gsub("500-999-g=", "500-999g=", audit_fx_entry_editions(dir), fixed = TRUE),
    audit_fx_entry_list(dir, c("class", "500-999-g", "nec", "nec"),
                        c("whole", "overall", "hap", "hap"))))
  expect_identical(run$status, 3L)
  text <- paste(run$output, collapse = "\n")
  expect_match(text, paste0("\nLOOK: No identity of the list is for 500-999g[^\n]*",
                            "\n?[^\n]*--edition"))
  expect_no_match(text, "No identity of the list is for overall", fixed = TRUE)
})

test_that("the entry reads an edition without a twin from its published dataset", {
  dir <- withr::local_tempdir()
  run <- audit_run_entry(c(
    audit_fx_entry_editions(dir, twinless = "overall"),
    audit_fx_entry_list(dir, c("same-figure", "500-999-g", "nec", "nec"),
                        c("overall-figure", "overall", "hap", "hap"))))
  expect_identical(run$status, 0L)
  text <- paste(run$output, collapse = "\n")
  expect_match(text, "\nRecovered figures [^(]*\\(same-figure\\)")
  expect_match(text, "\nThe identities: 2 of 2 give their figure", fixed = TRUE)
  expect_no_match(text, "could not be asked", fixed = TRUE)
})

test_that("a file that assigns no identities is refused, and a run without one says so", {
  dir <- withr::local_tempdir()
  editions <- audit_fx_entry_editions(dir)
  path <- file.path(dir, "identities.R")
  for (body in c("audit_identitys <- list(1)", "audit_identities <- list()",
                 "audit_identities <- NULL", "audit_identities <- list(NULL)",
                 "audit_identities <- 'sums'")) {
    audit_fx_write_lines_lf(body, path)
    run <- audit_run_entry(c(editions, "--identities", shQuote(path)))
    expect_identical(run$status, 1L, info = body)
    text <- paste(run$output, collapse = "\n")
    expect_match(text, "assigns no identities", fixed = TRUE, info = body)
    expect_no_match(text, "withheld figures;", fixed = TRUE, info = body)
  }
  run <- audit_run_entry(editions)
  expect_identical(run$status, 0L)
  expect_match(paste(run$output, collapse = "\n"),
               "No identities were given, so no arithmetic was checked.",
               fixed = TRUE)
})

test_that("a run whose identities could not be asked ends with a code of its own", {
  dir <- withr::local_tempdir()
  # The total stands in no edition of the run, so that the identity of the one
  # edition cannot be asked, while that of the other can.
  list_file <- file.path(dir, "one.R")
  write_list <- function(total_edition, table = "incidence_density_rate_table") {
    audit_fx_write_lines_lf(c(
      "term <- function(edition, table) list(edition = edition, table = table,",
      "  part = 'n', keys = c(inf = 'hap'))",
      "table <- 'incidence_density_rate_table'",
      "audit_identities <- list(",
      "  list(name = 'asked', target = term('overall', table),",
      "       total = term('500-999-g', table), components = list()),",
      "  list(name = 'not-asked', target = term('500-999-g', table),",
      sprintf("       total = term('%s', '%s'), components = list()))",
              total_edition, table)), list_file)
    c("--identities", shQuote(list_file))
  }
  editions <- audit_fx_entry_editions(dir)
  run <- audit_run_entry(c(editions, write_list("24-27-weeks")))
  expect_identical(run$status, 3L)
  text <- paste(run$output, collapse = "\n")
  expect_match(text, "\nThe identities: 1 of 2 give their figure", fixed = TRUE)
  expect_match(text, "\nLOOK: None of the identities of 500-999-g could be",
               fixed = TRUE)
  expect_no_match(text, "No identity of the list", fixed = TRUE)
  # A table that a dataset does not hold is enough by itself, although every
  # edition has an identity that can be asked.
  audit_fx_write_lines_lf(c(
    "term <- function(table, edition = 'overall') list(edition = edition,",
    "  table = table, part = 'n', keys = c(inf = 'hap'))",
    "table <- 'incidence_density_rate_table'",
    "audit_identities <- lapply(list(c('first', 'overall', table),",
    "  c('second', '500-999-g', table), c('gone', 'overall', 'gone')),",
    "  function(entry) list(name = entry[[1]],",
    "    target = term(entry[[3]], entry[[2]]), total = term(table),",
    "    components = list()))"), list_file)
  run <- audit_run_entry(c(editions, "--identities", shQuote(list_file)))
  expect_identical(run$status, 3L)
  text <- paste(run$output, collapse = "\n")
  expect_match(text, "\nLOOK: 1 name a table that the dataset [^:]*:\n  gone\n")
  expect_no_match(text, "None of the identities", fixed = TRUE)
  expect_no_match(text, "No identity of the list", fixed = TRUE)
  # The help names the codes.
  help <- paste(audit_run_entry("--help")$output, collapse = "\n")
  expect_match(help, "Exit codes:", fixed = TRUE)
  for (code in 0:3) expect_match(help, sprintf("\n  %d  ", code), fixed = TRUE)
  # So does what a run that ends with 0 can still ask of its reader, and what
  # the statuses mean.
  expect_match(help, "\n  0  [^\n]*(\n     [^\n]*)*LOOK")
  for (status in names(audit_status_meanings())) {
    expect_match(help, sprintf("\n  %s: ", status), fixed = TRUE)
  }
})

test_that("the entry prints every warning of an identity on a missing row", {
  dir <- withr::local_tempdir()
  taken <- function(dataset) {
    rows <- dataset$incidence_density_rate_table$inf == "nec"
    dataset$incidence_density_rate_table <-
      dataset$incidence_density_rate_table[!rows, ]
    dataset$withheld <- rbind(
      dataset$withheld[
        dataset$withheld$table != "incidence_density_rate_table", ],
      audit_fx_mark("incidence_density_rate_table", "row_removed",
                    cell = 900L))
    dataset
  }
  entries <- lapply(1:12, function(i) {
    c(sprintf("missing-%02d", i), "500-999-g", "nec", "hap")
  })
  run <- audit_run_entry(c(
    audit_fx_entry_editions(dir, taken),
    do.call(audit_fx_entry_list, c(list(dir), entries))))
  for (i in 1:12) {
    expect_true(any(grepl(sprintf("identity 'missing-%02d' targets", i),
                          run$output, fixed = TRUE)), info = paste(i))
  }
})

test_that("one unusable edition reports itself by name and file while the others are audited", {
  # An edition whose twin does not match its published dataset ends its own
  # audit alone: it stands in the findings as one `unusable-edition` row
  # naming the refusal, the other editions keep every finding the reading
  # gives them, and the run ends non-zero so the partial audit never reads
  # as a clean one.
  skip_if_not_installed("neoipcr")
  twin <- list(n_patients = audit_fx_patients(25L),
               n_infections = audit_fx_infections(17L))
  published <- audit_fx_publish(twin, list(audit_fx_mark("n_patients")))
  tampered <- published
  tampered$n_infections$total[[1]] <- tampered$n_infections$total[[1]] + 7L
  pair_path <- function(obj) {
    path <- withr::local_tempfile(fileext = ".json",
                                  .local_envir = parent.frame())
    audit_fx_write_lines_lf(jsonlite::serializeJSON(obj, pretty = FALSE), path)
    path
  }
  published_path <- pair_path(published)
  twin_path <- pair_path(twin)
  tampered_path <- pair_path(tampered)
  out_csv <- withr::local_tempfile(fileext = ".csv")
  run <- audit_run_entry(c(
    "--edition", shQuote(paste0("bwrest=", published_path, ",", twin_path)),
    "--edition", shQuote(paste0("ga24=", published_path)),
    "--edition", shQuote(paste0("bw500=", tampered_path, ",", twin_path)),
    "--output", shQuote(out_csv)))
  expect_identical(run$status, 1L)
  expect_true(any(grepl("edition 'bw500'", run$output, fixed = TRUE)))
  expect_true(any(grepl("does not match its published", run$output,
                        fixed = TRUE)))
  rows <- utils::read.csv(out_csv, stringsAsFactors = FALSE,
                          check.names = FALSE)
  bad <- rows[rows$edition == "bw500", ]
  expect_identical(bad$status, "unusable-edition")
  expect_true(grepl("does not match its published", bad$given_by[[1]],
                    fixed = TRUE))
  expect_true(any(rows$edition == "bwrest" &
                  rows$status == "no-identity"))
  expect_true(any(rows$edition == "ga24" &
                  rows$status == "no-unwithheld-twin"))
})

test_that("a malformed withheld index names its edition and its file", {
  # The refusal comes from the edition's own reading, not from a later
  # check that leaves the reader guessing which file was refused; and, like
  # the mismatched twin, it ends that edition's audit alone.
  skip_if_not_installed("neoipcr")
  twin <- list(n_patients = audit_fx_patients(25L),
               n_infections = audit_fx_infections(17L))
  published <- audit_fx_publish(twin, list(audit_fx_mark("n_patients")))
  pair_path <- function(obj) {
    path <- withr::local_tempfile(fileext = ".json",
                                  .local_envir = parent.frame())
    audit_fx_write_lines_lf(jsonlite::serializeJSON(obj, pretty = FALSE), path)
    path
  }
  published_path <- pair_path(published)
  twin_path <- pair_path(twin)
  bad_published <- list(
    n_patients = audit_fx_patients(25L),
    withheld = data.frame(cell = 1L, slot = "n_patients",
                          stringsAsFactors = FALSE))
  bad_path <- pair_path(bad_published)
  run <- audit_run_entry(c(
    "--edition", shQuote(paste0("overall=", published_path, ",", twin_path)),
    "--edition", shQuote(paste0("ga24=", bad_path))))
  expect_identical(run$status, 1L)
  expect_true(any(grepl("edition 'ga24'", run$output, fixed = TRUE)))
  expect_true(any(grepl(bad_path, run$output, fixed = TRUE)))
  expect_true(any(grepl("malformed", run$output, fixed = TRUE)))
  expect_true(any(grepl("overall:", run$output, fixed = TRUE)))
})

test_that("a twin that cannot be parsed is reported against the twin file", {
  # The help names the refused file; jsonlite's parse errors name no file
  # themselves, so the entry must not wrap every failure of the reading
  # block with the published file's name — a broken twin read as a broken
  # published file sends the reader to the wrong file.
  skip_if_not_installed("neoipcr")
  twin <- list(n_patients = audit_fx_patients(25L),
               n_infections = audit_fx_infections(17L))
  published <- audit_fx_publish(twin, list(audit_fx_mark("n_patients")))
  pair_path <- function(obj, text = NULL) {
    path <- withr::local_tempfile(fileext = ".json",
                                  .local_envir = parent.frame())
    audit_fx_write_lines_lf(
      if (is.null(text)) jsonlite::serializeJSON(obj, pretty = FALSE) else text,
      path)
    path
  }
  published_path <- pair_path(published)
  twin_path <- pair_path(twin, text = "{ this is no dataset json")
  run <- audit_run_entry(c(
    "--edition",
    shQuote(paste0("overall=", published_path, ",", twin_path))))
  expect_identical(run$status, 1L)
  expect_true(any(grepl("edition 'overall'", run$output, fixed = TRUE)))
  expect_true(any(grepl(twin_path, run$output, fixed = TRUE)))
  expect_false(any(grepl(paste0("published file '", twin_path), run$output,
                         fixed = TRUE)))
})

test_that("the entry takes the glued `--edition=<spec>` form and audits that edition", {
  # The shared `parse_args()` accepts `--long=value`, so a glued `--edition`
  # must reach the audit rather than be stored unused: were the glued form
  # left unread, the run would collect no edition, print the usage and exit
  # 2 — a partial audit the exit-status rule exists to make loud. Here the
  # glued spec is read: the missing file ends the audit non-zero naming the
  # edition, the way every other unusable edition does.
  run <- audit_run_entry("--edition=overall=missing-published.json")
  expect_identical(run$status, 1L)
  expect_false(any(grepl("Usage:", run$output, fixed = TRUE)))
  expect_true(any(grepl("edition 'overall'", run$output, fixed = TRUE)))
})
