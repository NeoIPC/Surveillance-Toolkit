# The Partner Report's outlier-grouping registry must name exactly the rows
# the report groups and writes outlier texts for, three tables keyed by a flat
# metric identity: the resistance-test rate table, the agent-detection table
# by infection type, and the secondary-BSI rate table. A metric the registry
# names but no rendered format writes has no state, so it has no outlier and
# no text: a dead entry, since group_outliers() keeps only metrics present in
# the state map. The comparisons below guard omission: a row a format
# writes but the registry omits leaves its outliers to the generic fallback.
# The report renders a stored dataset no matter how far
# compatibility moves on, so a slot's rows are the union over the formats the
# report can meet, taken from the suite's own format fixtures. The test keeps
# the registry in step with that record, not with neoipcr: the fixtures are
# literals in a suite that never loads it, so a neoipcr change to these
# tables' rows leaves fixture, registry, and test all unchanged. The
# per-infection-type slot reads fixture_detection_old() for the format before
# neoipcr e7108e7 (2026-11-11), whose row set carries NEC, and
# fixture_detection_own() for the engine's own types. The format between them
# (e7108e7 to the engine, with tested shares) drops NEC and adds no row beyond
# the engine's types but the pooled "all" row, which group_outliers() removes;
# it therefore needs no fixture here, and NEC enters the union only through
# the pre-e7108e7 format. The secondary-BSI slot reads fixture_secbsi_own()
# and fixture_secbsi_old(). The resistance-test table has no format fixture,
# so its rows stay a labelled copy of the seven of neoipcr's
# get_resistance_test_rate_table(), which the report's own resistance-test
# table chunk lists. Like test-registry-resolves.R, the registry is read from
# the report's own setup source, never a copy kept here; the suite is hermetic
# and never loads neoipcr.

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
# `cor`, the rows the report's own resistance-test table chunk lists. The stored
# metric key joins the category and the condition with `:`, the chunk's factor
# level with `_`, so each row exists in both forms below and neither side splits
# the other.
resistance_abr <- c("3gcr", "car", "car", "cor", "cor", "mrsa", "vre")
resistance_cond <- c("routine", "routine", "if_3gcr", "routine", "if_3gcr&car",
                    "routine", "routine")
resistance_rows <- paste0(resistance_abr, ":", resistance_cond)
resistance_levels <- paste0(resistance_abr, "_", resistance_cond)

# The chunk's own ordered factor levels, read from
# `Partner-Report/tables/_tbl-resistance-test-rate.qmd` with the same
# purl-and-parse this file uses for `_setup.qmd`; the tie test compares them to
# the underscore form above. The levels stand either as a `c(...)` or as a name
# the chunk also reads through `order(match(...))` when it labels its rows; a
# name is followed to its single `<-` assignment to a `c(...)` in the same purl,
# and that is evaluated with only base in scope, so a `c(...)` reaching past
# literals stops here rather than silently resolving against the test file's
# own names.
chunk_resistance_levels <- local({
  exprs <- as.list(parse(knitr::purl(
    normalizePath("../../Partner-Report/tables/_tbl-resistance-test-rate.qmd"),
    quiet = TRUE, output = tempfile(fileext = ".R"))))
  collect <- function(e) {
    if (!is.call(e)) return(list())
    nms <- names(e)
    sites <- list()
    if (!is.null(nms) && any(nms == "levels") &&
        identical(as.character(e[[1]]), "ordered"))
      sites <- list(e[[which(nms == "levels")[1L]]])
    c(sites, unlist(lapply(e, collect), recursive = FALSE, use.names = FALSE))
  }
  lvs <- unlist(lapply(exprs, collect), recursive = FALSE, use.names = FALSE)
  if (length(lvs) != 1L)
    rlang::abort(paste0(
      "expected exactly one `ordered(levels = ...)` in ",
      "`_tbl-resistance-test-rate.qmd`, found ", length(lvs)))
  site <- lvs[[1L]]
  if (is.name(site)) {
    lv_name <- as.character(site)
    collect_assign <- function(e, name) {
      if (!is.call(e)) return(list())
      hits <- list()
      if (identical(as.character(e[[1]]), "<-") && is.name(e[[2]]) &&
          identical(as.character(e[[2]]), name))
        hits <- list(e)
      c(hits, unlist(lapply(as.list(e), collect_assign, name = name),
                     recursive = FALSE, use.names = FALSE))
    }
    assigns <- unlist(lapply(exprs, collect_assign, name = lv_name),
                      recursive = FALSE, use.names = FALSE)
    if (length(assigns) != 1L)
      rlang::abort(paste0(
        "expected exactly one `<-` assignment to `", lv_name, "` in ",
        "`_tbl-resistance-test-rate.qmd`, found ", length(assigns)))
    site <- assigns[[1L]][[3]]
  }
  if (!is.call(site) || !identical(as.character(site[[1]]), "c"))
    rlang::abort(paste0(
      "expected the resistance-test table's levels to stand as `c(...)` or a ",
      "name assigned `c(...)` with `<-` in the same purl"))
  eval(site, new.env(parent = baseenv()))
})

test_that("the resistance-test registry names exactly the rows the engine writes", {
  # A metric no resistance-test row carries is a dead entry: it has no state, so
  # it has neither an outlier nor a text. A row the engine writes but the
  # registry omits leaves that row's outliers to the generic fallback, and that
  # omission is what this comparison buys. Both directions are checked.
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

test_that("the resistance-test copy names the rows the report's own table chunk lists", {
  # The copy above stands in for the chunk's rows because the suite has no
  # format fixture for that table; this test is the tie between them, comparing
  # the chunk's levels to the underscore form built from the copy's own
  # literals. Without it, a row added to the chunk and missed in the copy would
  # go unnoticed here while the rendered report left that row's outliers to the
  # generic sentence.
  expect_equal(sort(chunk_resistance_levels), sort(resistance_levels))
})

test_that("no registry slot names a row twice", {
  # The set comparisons pass with a row named twice, in one grouping's metrics
  # or across two of the slot's groupings; compose_group_text() would then list
  # that row's label twice beneath the table.
  for (slot in c("resistance_test_rate_table",
                 "infectious_agent_detection_rate_per_inf_type_table",
                 "secondary_bsi_rate_table")) {
    expect_identical(anyDuplicated(slot_metrics(slot)), 0L,
                     info = paste0("slot `", slot, "` names a row twice"))
  }
})

test_that("each table's registry has at least one named metric", {
  # Guards the extraction from degrading to nothing: a slot whose metrics all
  # vanish would satisfy the setequal above only if the format fixtures wrote no
  # rows.
  expect_gt(length(slot_metrics("resistance_test_rate_table")), 0L)
  expect_gt(length(slot_metrics("infectious_agent_detection_rate_per_inf_type_table")), 0L)
  expect_gt(length(slot_metrics("secondary_bsi_rate_table")), 0L)
})
