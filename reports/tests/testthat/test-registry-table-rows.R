# The Partner Report's outlier-grouping registry must name exactly the rows the
# report groups and writes outlier texts for, three tables keyed by a flat metric
# identity: the resistance-test rate table, the agent-detection table by
# infection type, and the secondary-BSI rate table. A metric the registry names
# but no rendered format writes is dead — group_outliers() keeps only metrics
# present in the
# state map, so its outlier text drops without a word; a row a format writes but
# the registry omits leaves its outliers to the generic fallback. The report
# renders a stored dataset no matter how far compatibility moves on, so a slot's
# rows are the union over the formats the report can meet, taken from the suite's
# own format fixtures. The test keeps the registry in step with that record, not
# with neoipcr: the fixtures are literals in a suite that never loads it, so a
# neoipcr change to these tables' rows leaves fixture, registry and test all
# unchanged. The per-infection-type slot reads fixture_detection_old() for the
# format before neoipcr e7108e7 (2026-11-11), whose row set carries NEC, and
# fixture_detection_own() for the engine's own types. The format between them
# (e7108e7 to the engine, with tested shares) drops NEC and adds no row beyond
# the engine's types but the pooled "all" row, which group_outliers() removes;
# it therefore needs no fixture here, and NEC enters the union only through the
# pre-e7108e7 format. The secondary-BSI slot reads fixture_secbsi_own() and
# fixture_secbsi_old(). The resistance-test table has no format fixture, so its
# rows stay a labelled copy of the seven of neoipcr's
# get_resistance_test_rate_table(), which the report's own resistance-test table
# chunk lists. Like test-registry-resolves.R, the registry is read from the
# report's own setup source, never a copy kept here; the suite is hermetic and
# never loads neoipcr.

setup_exprs <- as.list(parse(knitr::purl(
  normalizePath("../../Partner-Report/_setup.qmd"),
  quiet = TRUE, output = tempfile(fileext = ".R"))))

grab_rhs <- function(name) {
  hits <- Filter(function(e) {
    is.call(e) && identical(as.character(e[[1]]), "<-") &&
      identical(as.character(e[[2]]), name)
  }, setup_exprs)
  if (length(hits) != 1L)
    rlang::abort(paste0(
      "expected exactly one assignment to `", name, "` in _setup.qmd, found ",
      length(hits)))
  hits[[1]][[3]]
}

# The registry, evaluated with its free symbols stubbed (the interpret_*
# functions); only the metric vectors matter here.
og_expr <- grab_rhs("outlier_groupings")
stub_env <- new.env()
for (sym in all.vars(og_expr))
  assign(sym, function(...) NULL, envir = stub_env)
og <- eval(og_expr, stub_env)

# The metric identities a slot's grouping entries name, across every entry of
# the slot.
slot_metrics <- function(slot) {
  if (!(slot %in% names(og)))
    rlang::abort(paste0("no slot named `", slot, "` in the outlier registry"))
  unlist(lapply(og[[slot]], `[[`, "metrics"), use.names = FALSE)
}

# The rows the report groups, read from the suite's format fixtures: the row
# identifiers of the fixture tables over every format, unioned. A fixture's
# identifier column is the column the report keys the table by.
fixture_rows <- function(id_col, ...) {
  unique(unlist(lapply(list(...), function(tbl) as.character(tbl[[id_col]]))))
}
# The "all" pooled row of the older per-infection-type format is removed by
# group_outliers() itself (_setup.qmd), so it is not a registry metric.
detection_rows <- setdiff(
  fixture_rows("inf", fixture_detection_own(), fixture_detection_old()), "all")
secbsi_rows <- fixture_rows(
  "event_type_key", fixture_secbsi_own(), fixture_secbsi_old())

# The resistance-test table has no format fixture in the suite, so its rows stay
# a copy of the seven get_resistance_test_rate_table() writes: the five resistance
# categories with an `if_3gcr` variant of `car` and an `if_3gcr&car` variant of
# `cor`, the rows the report's own resistance-test table chunk lists.
resistance_rows <- local({
  abr <- c("3gcr", "car", "car", "cor", "cor", "mrsa", "vre")
  cond <- c("routine", "routine", "if_3gcr", "routine", "if_3gcr&car",
            "routine", "routine")
  paste0(abr, ":", cond)
})

test_that("the resistance-test registry names exactly the rows the engine writes", {
  # A metric no resistance-test row carries drops its text silently; a row the
  # engine writes but the registry omits leaves that row's outliers ungrouped.
  # Both directions are checked.
  expect_setequal(slot_metrics("resistance_test_rate_table"), resistance_rows)
})

test_that("the agent-detection-by-infection-type registry names the rows of every format its fixtures stand for", {
  # The union of the two stored formats: NEC is a real row only of a dataset
  # stored before neoipcr e7108e7 (2026-11-11), the old fixture, and dropping
  # it would leave an NEC outlier to the generic fallback.
  # NEOIPC-PERMANENT(dataset-format): the registry must keep naming "nec".
  expect_setequal(
    slot_metrics("infectious_agent_detection_rate_per_inf_type_table"),
    detection_rows)
})

test_that("the secondary-BSI registry names the rows the engine follows up", {
  expect_setequal(slot_metrics("secondary_bsi_rate_table"), secbsi_rows)
})

test_that("each table's registry has at least one named metric", {
  # Guards the extraction from degrading to nothing: a slot whose metrics all
  # vanish would satisfy the setequal above only if the format fixtures wrote no
  # rows.
  expect_gt(length(slot_metrics("resistance_test_rate_table")), 0L)
  expect_gt(length(slot_metrics("infectious_agent_detection_rate_per_inf_type_table")), 0L)
  expect_gt(length(slot_metrics("secondary_bsi_rate_table")), 0L)
})
