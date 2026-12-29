# The audit's copies of neoipcr's withheld machinery are pinned here against
# the installed engine: the three declaration lists it reads at run time, and
# the behaviour it restates — coverage, row matching, the key signature, the
# blankable rule, and the refusal of a malformed index. neoipcr is required,
# not skipped: without it no run answers these pins against the engine, the
# restatements go unvouched, and a skipped file reads green — exactly while the
# drift these pins exist to catch would stand unchecked. The CI reports-test
# step installs the neoipcr the fixtures' pointer names, and a local run puts
# a library carrying that install on the path (R_LIBS, or .libPaths() in the
# runner script), so the guard below holds the whole file and stands answered
# wherever the suite runs.

if (!requireNamespace("neoipcr", quietly = TRUE)) {
  rlang::abort(paste0("neoipcr is required to answer the audit's ",
                      "withheld-machinery pins; the CI reports-test step ",
                      "installs the pinned engine"),
               class = "audit_pin_engine_missing")
}

audit_common <- "../../common"
if (!dir.exists(audit_common)) {
  audit_common <- "reports/common"
}
source(file.path(audit_common, "audit-withheld.R"), local = TRUE)

# The version the pinned engine carries. The number cannot name the commit —
# another tree could stamp the same one — and what vouches the commit is the
# CI reports-test step installing it. An engine of a different number answers
# from its own rule, not the one these pins restate, and vouches nothing; the
# run must fail rather than read green on a skip.
audit_require_pinned_version <- function() {
  if (!identical(utils::packageVersion("neoipcr"),
                 package_version("0.0.0.9008"))) {
    rlang::abort(paste0("the audit's pins restate the withheld machinery at ",
                        "neoipcr 0.0.0.9008; the installed engine is ",
                        utils::packageVersion("neoipcr")),
                 class = "audit_pin_engine_version")
  }
}

# The shared case table both the audit's copy and the engine answer; the
# answers are compared against each other, so the table needs no hand-computed
# expectations, only coordinates that probe the rule's corners.
audit_pin_coverage_cases <- function() {
  keyless <- audit_fx_mark("n_patients")
  whole_row <- audit_fx_mark("n_infections", "", c(inf_type = "bsi"))
  part_mark <- audit_fx_mark("n_infections", "total", c(inf_type = "bsi"))
  two_key <- audit_fx_mark("n_infections", "total",
                           c(inf_type = "bsi", ward = "k"))
  na_key <- audit_fx_mark("n_infections", "total", c(inf_type = NA_character_))
  half_restored <- rbind(
    audit_fx_index(part_mark),
    data.frame(cell = 9L, table = "n_infections", part = NA_character_,
               key_column = NA_character_, key_value = NA_character_,
               stringsAsFactors = FALSE))
  lost_only <- data.frame(
    cell = 7L, table = "n_infections", part = NA_character_,
    key_column = NA_character_, key_value = NA_character_,
    stringsAsFactors = FALSE)
  # `lost_only` is the case that pins the lost-part rule against a misreading
  # that treats a row whose part and key columns are NA as a wildcard: under
  # that misreading it would answer the `bsi`/`total` query TRUE, while the
  # rule answers FALSE, and the mixed `half_restored` index above — whose
  # intact `bsi` row answers TRUE either way — would stay green throughout.
  list(
    list(label = "empty index", index = audit_fx_index(),
         table = "n_patients", part = "", keys = character()),
    list(label = "an empty index answers even a keys query that is no text",
         index = audit_fx_index(), table = "n_patients", part = "",
         keys = c(inf_type = 3L)),
    list(label = "a table that is no string matches nothing",
         index = part_mark, table = NA_character_, part = "",
         keys = character()),
    list(label = "keyless mark answers any part", index = keyless,
         table = "n_patients", part = "total", keys = character()),
    list(label = "whole-row mark answers any measure under its row",
         index = whole_row, table = "n_infections", part = "q1",
         keys = c(inf_type = "bsi")),
    list(label = "whole-row mark answers another row",
         index = whole_row, table = "n_infections", part = "",
         keys = c(inf_type = "si")),
    list(label = "whole-row mark answers a fuller key",
         index = whole_row, table = "n_infections", part = "total",
         keys = c(inf_type = "bsi", ward = "k")),
    list(label = "part mark answers its own part",
         index = part_mark, table = "n_infections", part = "total",
         keys = c(inf_type = "bsi")),
    list(label = "part mark refuses another part",
         index = part_mark, table = "n_infections", part = "q2",
         keys = c(inf_type = "bsi")),
    list(label = "part mark refuses another row",
         index = part_mark, table = "n_infections", part = "total",
         keys = c(inf_type = "si")),
    list(label = "keyless query is answered only by a keyless mark",
         index = part_mark, table = "n_infections", part = "total",
         keys = character()),
    list(label = "two-key mark refuses the narrower key",
         index = two_key, table = "n_infections", part = "total",
         keys = c(inf_type = "bsi")),
    list(label = "two-key mark answers its key in any order",
         index = two_key, table = "n_infections", part = "total",
         keys = c(ward = "k", inf_type = "bsi")),
    list(label = "NA key answers the unrecorded row",
         index = na_key, table = "n_infections", part = "total",
         keys = c(inf_type = NA_character_)),
    list(label = "NA key refuses the text NA",
         index = na_key, table = "n_infections", part = "total",
         keys = c(inf_type = "NA")),
    list(label = "a removal without a key answers any row's figure",
         index = audit_fx_mark("n_infections", "row_removed"),
         table = "n_infections", part = "total", keys = c(inf_type = "bsi")),
    list(label = "a removed row answers every figure of its row",
         index = audit_fx_mark("n_infections", "row_removed",
                               c(inf_type = "bsi")),
         table = "n_infections", part = "q1", keys = c(inf_type = "bsi")),
    list(label = "a removed row answers no other row",
         index = audit_fx_mark("n_infections", "row_removed",
                               c(inf_type = "bsi")),
         table = "n_infections", part = "", keys = c(inf_type = "si")),
    list(label = "another slot is answered by nothing",
         index = part_mark, table = "n_patients", part = "",
         keys = character()),
      list(label = "a mixed index answers its intact row's query",
           index = half_restored, table = "n_infections", part = "total",
           keys = c(inf_type = "bsi")),
     list(label = "a lone lost-part row answers no query of its own table",
          index = lost_only, table = "n_infections", part = "total",
          keys = c(inf_type = "bsi")))
}

test_that("the engine carries the declarations the audit's pins restate", {
  audit_require_pinned_version()
  declarations <- audit_engine_declarations()
  # The complete slot-key list, the kept layout columns, and the figure pieces
  # with a row per point as the pinned engine (neoipcr Version 0.0.0.9008)
  # declares them:
  # any added, removed or renamed entry turns this file red instead of leaving
  # the audit reading a stale map.
  expect_identical(declarations$slot_keys, list(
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
    infectious_agent_resistance_rate_ontology_table =
      c("abr", "node_id", "group"),
    patients_exposed_table = c("factor", "measure"),
    resistance_test_rate_table = c("cond", "abr"),
    table_contributors = c("table", "abr", "row")))
  expect_identical(
    audit_removed_row_part,
    utils::getFromNamespace(".withheld_removed_row_part", "neoipcr"))
  expect_identical(sort(declarations$layout_columns), sort(c(
    "abr", "level", "rank", "node_id", "parent_id", "group", "row_id",
    "aware", "atc5_group", "row_type", "display_name")))
  expect_identical(declarations$figure_axis_pieces, c("density", "frequency"))
})

test_that("the audit's ladder restates the engine's binning", {
  audit_require_pinned_version()
  # The fixed ladders the audit's ladder rule reads for the two case-mix
  # axis columns: each restates a width and the phase that width stands at.
  # The engine's binning answers every bar on them, and its bars fill the
  # ladder at exactly that pitch. A wider step or a moved phase in one line
  # of `scales.R` turns this file red instead of letting the audit read a
  # real bar as absent — the rule's own inference cannot see the ladder,
  # since bins standing on a ladder share every finer step of its offset
  # too, and the week-centre bars of `ga7()` share one half.
  bw50 <- utils::getFromNamespace("bw50", "neoipcr")
  ga7 <- utils::getFromNamespace("ga7", "neoipcr")
  expect_identical(audit_axis_bin_ladders, list(
    birth_weight_cat = c(width = 50, offset = 0),
    gestational_age_cat = c(width = 7, offset = 3.5)))
  bw_bins <- unique(as.numeric(bw50(seq.int(1L, 4000L), as_factor = FALSE)))
  expect_true(all(bw_bins %% 50 == 0))
  expect_identical(min(diff(sort(bw_bins))), 50)
  ga_bins <- unique(as.numeric(ga7(seq.int(0L, 420L))))
  expect_true(all((ga_bins - 3.5) %% 7 == 0))
  expect_identical(min(diff(sort(ga_bins))), 7)
})

test_that("the audit's coverage answers the shared case table as the engine does", {
  audit_require_pinned_version()
  matcher <- utils::getFromNamespace("withheld_is_withheld", "neoipcr")
  for (case in audit_pin_coverage_cases()) {
    expect_equal(
      audit_index_covers(case$index, case$table, case$part, case$keys),
      matcher(case$index, case$table, part = case$part, keys = case$keys),
      info = case$label)
  }
})

test_that("the audit's row matcher names the rows the engine's names", {
  audit_require_pinned_version()
  engine_match <- utils::getFromNamespace(".withheld_row_matches", "neoipcr")
  slot <- data.frame(
    inf_type = c("bsi", "si", NA_character_),
    q1 = c(17L, 3L, 5L),
    stringsAsFactors = FALSE)
  queries <- list(
    c(inf_type = "bsi"),
    c(inf_type = "si"),
    c(inf_type = NA_character_),
    c(inf_type = "NA"),
    c(inf_type = "bsi", q1 = "17"),
    c(inf_type = "si", q1 = "17"))
  for (keys in queries) {
    expect_identical(audit_row_match(slot, keys),
                     engine_match(slot, keys),
                     info = audit_keys_text(keys))
  }
})

test_that("the audit's signature encodes each pair as the engine's does", {
  audit_require_pinned_version()
  engine_signature <- utils::getFromNamespace(".withheld_signature", "neoipcr")
  pairs <- list(
    list(columns = character(), values = character()),
    list(columns = "inf_type", values = "bsi"),
    list(columns = "inf_type", values = NA_character_),
    list(columns = "inf_type", values = "NA"),
    list(columns = "inf_type", values = ""),
    list(columns = "inf_type", values = "a:b:c"),
    list(columns = "inf_type", values = "3:x"),
    list(columns = c("inf_type", "ward"), values = c("bsi", "k")),
    list(columns = c("ward", "inf_type"), values = c("k", "bsi")),
    list(columns = c("inf_type", NA_character_), values = c("bsi", "x")),
    list(columns = "col,1", values = "v,2"))
  for (pair in pairs) {
    expect_identical(audit_key_signature(pair$columns, pair$values),
                     engine_signature(pair$columns, pair$values))
  }
})

test_that("the audit's blankable rule blanks what the engine's blanks", {
  audit_require_pinned_version()
  engine_blankable <- utils::getFromNamespace(".withheld_blankable_columns", "neoipcr")
  engine_slot_keys <- utils::getFromNamespace(".withheld_key_columns", "neoipcr")
  slot <- data.frame(
    inf_type = "bsi", display_name = "Bloodstream infection",
    total = 17L, pooled_mean = 5L, flag = TRUE, note = "x",
    stringsAsFactors = FALSE)
  parameter <- data.frame(q1 = 1, q2 = 2, q3 = 3, mean = 1.5)
  # Whole-row and part coordinates of a table, and a figure's marks: the
  # engine answers a named logical over the columns; the audit answers their
  # names.
  cases <- list(
    list(what = "whole row", slot = slot, part = "", piece = NA_character_,
         table = "n_infections",
          audit = audit_blankable_columns(
            slot, "", engine_slot_keys$n_infections,
            audit_engine_declarations()$layout_columns),
          engine = engine_blankable(slot, "", "n_infections")),
    list(what = "part", slot = slot, part = "total", piece = NA_character_,
         table = "n_infections",
          audit = audit_blankable_columns(
            slot, "total", engine_slot_keys$n_infections,
           audit_engine_declarations()$layout_columns),
         engine = engine_blankable(slot, "total", "n_infections")),
    list(what = "part naming a flag", slot = slot, part = "flag",
         piece = NA_character_, table = "n_infections",
         audit = audit_blankable_columns(
           slot, "flag", engine_slot_keys$n_infections,
           audit_engine_declarations()$layout_columns),
         engine = engine_blankable(slot, "flag", "n_infections")),
    list(what = "part naming a text", slot = slot, part = "note",
         piece = NA_character_, table = "n_infections",
         audit = audit_blankable_columns(
           slot, "note", engine_slot_keys$n_infections,
           audit_engine_declarations()$layout_columns),
         engine = engine_blankable(slot, "note", "n_infections")),
    list(what = "part naming a key column", slot = slot, part = "inf_type",
         piece = NA_character_, table = "n_infections",
          audit = audit_blankable_columns(
            slot, "inf_type", engine_slot_keys$n_infections,
           audit_engine_declarations()$layout_columns),
         engine = engine_blankable(slot, "inf_type", "n_infections")),
    list(what = "parameter piece", slot = parameter, part = "",
         piece = "location_parameters", table = "birth_weight_figure",
         audit = audit_blankable_columns(
           parameter, "", character(),
           audit_engine_declarations()$layout_columns,
           piece = "location_parameters",
           figure_axis_pieces = audit_engine_declarations()$figure_axis_pieces),
         engine = engine_blankable(parameter, "", "birth_weight_figure")))
  for (case in cases) {
    expect_identical(case$audit, names(case$slot)[case$engine],
                     info = case$what)
  }
})

test_that("the audit reads the pieces of a withheld figure as the engine leaves them", {
  audit_require_pinned_version()
  # Bars of the test's own, whatever the base's reference holds.
  twin <- list(birth_weight_figure = withheld_base()$ref$birth_weight_figure)
  twin$birth_weight_figure$frequency <-
    audit_fx_figure("1000" = 9, "1500" = 2)$frequency
  published <- audit_fx_publish(twin, list(audit_fx_mark("birth_weight_figure")))
  figure <- published$birth_weight_figure
  # The engine leaves no row of the pieces it declares, whose x values and
  # whose number would tell where the records lie, and blanks the others.
  point_pieces <- audit_engine_declarations()$figure_axis_pieces
  for (piece in names(figure)) {
    expect_gt(nrow(twin$birth_weight_figure[[piece]]), 0L)
    if (piece %in% point_pieces) {
      expect_identical(nrow(figure[[piece]]), 0L, info = piece)
    } else {
      expect_true(all(is.na(unlist(figure[[piece]]))), info = piece)
    }
  }
  # The twin still belongs to that dataset, and gives a true value for each
  # bin and grid point that went.
  expect_length(audit_twin_mismatches(published, twin), 0L)
  findings <- audit_recoveries(
    list(class = list(name = "class", published = published, twin = twin,
                      index = published$withheld)),
    list(), slot_keys = audit_engine_declarations()$slot_keys,
    layout_columns = audit_engine_declarations()$layout_columns,
    figure_axis_pieces = point_pieces)
  expect_identical(sum(findings$piece == "frequency"),
                   nrow(twin$birth_weight_figure$frequency))
  expect_false(anyNA(findings$true_value))
  # A dataset that lost bars without a mark over them belongs to no twin.
  unmarked <- published
  unmarked$withheld <- unmarked$withheld[0, ]
  expect_match(audit_twin_mismatches(unmarked, twin),
               "birth_weight_figure.frequency holds 0 rows", fixed = TRUE,
               all = FALSE)
})

test_that("the audit refuses the indexes the engine refuses, and only those", {
  audit_require_pinned_version()
  engine_cells <- utils::getFromNamespace(".withheld_index_cells", "neoipcr")
  valid <- audit_fx_index(
    audit_fx_mark("n_infections", "total", c(inf_type = "bsi")))
  wrong_names <- valid
  names(wrong_names) <- c("cell", "slot", "part", "key_column", "key_value")
  lost_part <- rbind(valid, data.frame(
    cell = 7L, table = "n_patients", part = NA_character_,
    key_column = NA_character_, key_value = NA_character_,
    stringsAsFactors = FALSE))
  lost_cell <- valid
  lost_cell$cell[[1]] <- NA_integer_
  malformed <- list(wrong_names = wrong_names, lost_part = lost_part,
                    lost_cell = lost_cell, not_a_frame = list(1))
  # The validator answers with the index as read; an index that marks
  # nothing passes whatever its shape, because the engine's reader answers
  # before the shape question.
  expect_identical(audit_validate_index(valid), valid)
  expect_identical(audit_validate_index(audit_fx_index()),
                   audit_fx_index())
  expect_identical(audit_validate_index(NULL), NULL)
  expect_identical(audit_validate_index(list()), audit_fx_index())
  expect_no_error(engine_cells(valid))
  expect_null(engine_cells(list()))
  expect_null(engine_cells(data.frame(nothing = character())))
  # `.withheld_keys()` answers with a named character vector: an
  # all-missing logical — the bare `NA` left for an unrecorded key —
  # arrives as the `NA` of the character index column, a factor as its
  # labels, and a nameless or otherwise non-character key is refused. The
  # audit's gates mirror the same readings and refusals.
  engine_keys <- utils::getFromNamespace(".withheld_keys", "neoipcr")
  expect_identical(engine_keys(c(inf_type = NA)), c(inf_type = NA_character_))
  expect_identical(engine_keys(c(inf_type = factor("bsi"))),
                   c(inf_type = "bsi"))
  expect_identical(audit_normalize_keys(c(inf_type = NA)),
                   c(inf_type = NA_character_))
  expect_identical(audit_normalize_keys(c(inf_type = factor("bsi"))),
                   c(inf_type = "bsi"))
  expect_error(engine_keys("bsi"), class = "neoipcr_withheld_keys")
  expect_error(engine_keys(c(inf_type = 3L)),
               class = "neoipcr_withheld_keys")
  # A key column named twice is refused by `.withheld_key_names()` before
  # any value is read; the audit's `audit_normalize_keys()` mirrors it.
  expect_error(engine_keys(c(inf_type = "bsi", inf_type = "si")),
               class = "neoipcr_withheld_keys_duplicate")
  expect_error(audit_normalize_keys(c(inf_type = "bsi", inf_type = "si")),
               class = "audit_coordinate_keys_duplicate")
  for (label in names(malformed)) {
    expect_error(audit_validate_index(malformed[[label]]),
                 class = "audit_malformed_index", info = label)
    expect_error(engine_cells(malformed[[label]]),
                 class = "neoipcr_malformed_withheld_index", info = label)
  }
})
