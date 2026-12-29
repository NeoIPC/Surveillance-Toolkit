# The joined validation summary table prints a rule one stored dataset does
# not list as 0 only where that dataset's own stamp names a release at or
# after the one that first held the rule: the stamp reads the neoipcr that
# calculated the dataset, and that release's registry held the rule. An
# older, missing, or unparseable stamp, a rule no counted registry lists,
# and rule 45 on a side whose import left it out keep the blank. The stamp
# each dataset carries in its metadata travels to the table on its summary.
# The Reference Report shows one dataset and never has the case; its table
# is not driven here.

if (!requireNamespace("gt", quietly = TRUE)) {
  rlang::abort("gt is required to build the Partner tables these tests read")
}

# The table's blank cell (`sub_missing` with the empty text) reads out of
# the HTML extraction as `<br />`; the tests that pin the blank say so.

# One dataset's summary: rows for the named rules and the totals row, every
# record of the "patient" kind.
validation_summary <- function(rule_ids, removed, exempted, warned, totals) {
  tibble::tibble(
    rule_id = c(as.integer(rule_ids), NA_integer_),
    record_kind = rep("patient", length(rule_ids) + 1L),
    n_removed = c(as.integer(removed), as.integer(totals)[1L]),
    n_exempted = c(as.integer(exempted), as.integer(totals)[2L]),
    n_warned = c(as.integer(warned), as.integer(totals)[3L]))
}

# A dataset's metadata as the dataset stores it, with the stamp where one is
# given and the eligibility option only where it stands TRUE.
ds_metadata <- function(version = NULL, ineligible = FALSE) {
  metadata <- list()
  if (!is.null(version))
    metadata$neoipcr_version <- version
  if (isTRUE(ineligible))
    metadata$dataset_options <- list(include_ineligible_patients = TRUE)
  metadata
}

# The department's summary holds rules 12 and 13 with their totals, the
# reference's rule 13 with its totals — rule 12 is the row the reference
# does not list. Row order in a column: rule 12, rule 13, the totals.
case_summaries <- function() {
  list(
    own = validation_summary(c(12L, 13L), c(3L, 1L), c(1L, 0L), c(0L, 0L),
                             c(4L, 1L, 0L)),
    ref = validation_summary(13L, 2L, 0L, 0L, c(2L, 0L, 0L)))
}

joined_summary_case <- function(own, ref, own_metadata = list(),
                                ref_metadata = list()) {
  # The chunk reads the summary tables' shared font size, a top-level
  # assignment of the setup the render runs before any chunk; the read
  # computes it, so the setup has to stand first.
  install_render_setup("Partner-Report", "none")
  setup_definition("Partner-Report", "summary_table_font_size")
  # The headers of the two shared count columns, read the way the report
  # reads them; read before the case runs, since the case leaves the
  # environment it found.
  if (!exists("sR", envir = globalenv()))
    setup_definition("Partner-Report", "sR")
  removed_header <- sR$`tbl-validation-summary`$removed
  exempted_header <- sR$`tbl-validation-summary`$exempted
  warned_header <- sR$`tbl-validation-summary`$warned
  benchmark_data <- list(
    validationSummary = list(own = own, ref = ref),
    dataset_names = c("own", "ref"),
    metadata = list(own = own_metadata, ref = ref_metadata))
  tbl <- render_case("Partner-Report", "none", "benchmark_data", benchmark_data,
                    label = "tbl-validation-summary")
  list(tbl = tbl, removed = removed_header, exempted = exempted_header,
       warned = warned_header)
}

test_that("a rule the reference does not list prints 0 when both stamps hold it", {
  s <- case_summaries()
  case <- joined_summary_case(s$own, s$ref, ds_metadata("0.0.0.9009"),
                              ds_metadata("0.0.0.9009"))
  # The reference group is the second column under each shared header; rule
  # 12's cells print 0 across the counts, and rule 13's and the totals'
  # stand as the reference's own summary has them.
  expect_identical(body_cells(case$tbl, case$removed, nth = 2L),
                   c("0", "2", "2"))
  expect_identical(body_cells(case$tbl, case$exempted, nth = 2L),
                   c("0", "0", "0"))
})

test_that("a proven rule's warned count fills with 0 like its removed count", {
  s <- case_summaries()
  case <- joined_summary_case(s$own, s$ref, ds_metadata("0.0.0.9009"),
                              ds_metadata("0.0.0.9009"))
  expect_identical(body_cells(case$tbl, case$warned, nth = 2L),
                   c("0", "0", "0"))
})

test_that("the department's own counts are untouched by the fill", {
  s <- case_summaries()
  case <- joined_summary_case(s$own, s$ref, ds_metadata("0.0.0.9009"),
                              ds_metadata("0.0.0.9009"))
  expect_identical(body_cells(case$tbl, case$removed, nth = 1L),
                   c("3", "1", "4"))
})

test_that("the older side's missing rule prints 0 while the other side's stamp is later", {
  # The department's later release is no reason to keep the reference's
  # blank: rule 5 stands in the release the reference itself is stamped at.
  own <- validation_summary(c(5L, 13L), c(5L, 1L), c(2L, 0L), c(0L, 0L),
                            c(6L, 2L, 0L))
  ref <- validation_summary(13L, 2L, 0L, 0L, c(2L, 0L, 0L))
  case <- joined_summary_case(own, ref, ds_metadata("0.0.0.9010"),
                              ds_metadata("0.0.0.9009"))
  expect_identical(body_cells(case$tbl, case$removed, nth = 2L),
                   c("0", "2", "2"))
})

test_that("a rule no counted registry lists stays blank on equal stamps", {
  # Rule 16 stood in the registry of neoipcr 0.0.0.9001 and is gone with
  # 0.0.0.9002; the count map begins where the stamp begins, at 0.0.0.9009,
  # and lists rule 16 nowhere, so the reference's blank cannot be read as a
  # finding of zero there.
  own <- validation_summary(c(12L, 13L, 16L), c(3L, 1L, 2L), c(1L, 0L, 1L),
                            c(0L, 0L, 0L), c(6L, 2L, 0L))
  s <- case_summaries()
  case <- joined_summary_case(own, s$ref, ds_metadata("0.0.0.9009"),
                              ds_metadata("0.0.0.9009"))
  expect_identical(body_cells(case$tbl, case$removed, nth = 2L),
                   c("0", "2", "<br />", "2"))
})

test_that("a stamp below the first stamped release keeps the blank", {
  # The fixture's 0.0.0.9008 is the release below 0.0.0.9009, the first
  # release whose stored datasets carry a stamp; a stamp older than the
  # rule's release proves nothing, so these datasets keep their blanks.
  s <- case_summaries()
  case <- joined_summary_case(s$own, s$ref, ds_metadata("0.0.0.9008"),
                              ds_metadata("0.0.0.9008"))
  expect_equal(body_cells(case$tbl, case$removed, nth = 2L)[[1]], "<br />")
})

test_that("a missing or unparseable stamp keeps the blank", {
  s <- case_summaries()
  case <- joined_summary_case(s$own, s$ref)
  expect_equal(body_cells(case$tbl, case$removed, nth = 2L)[[1]], "<br />")
  case <- joined_summary_case(s$own, s$ref, ds_metadata("n/a"),
                              ds_metadata("n/a"))
  expect_equal(body_cells(case$tbl, case$removed, nth = 2L)[[1]], "<br />")
})

test_that("rule 45 stays blank on a side whose import left it out", {
  # The import's own eligibility filter is why rule 45 exists, and it skips
  # the rule where the option keeps the ineligible patients: a missing rule
  # 45 row there is no finding of zero, though a missing rule 12 row on the
  # same side is.
  own <- validation_summary(c(12L, 45L), c(3L, 2L), c(1L, 0L), c(0L, 0L),
                            c(5L, 1L, 0L))
  ref <- validation_summary(integer(), integer(), integer(), integer(),
                            c(2L, 0L, 0L))
  case <- joined_summary_case(own, ref, ds_metadata("0.0.0.9009"),
                              ds_metadata("0.0.0.9009", ineligible = TRUE))
  # Rule order in the column: rule 12, rule 45, the totals.
  expect_identical(body_cells(case$tbl, case$removed, nth = 2L),
                   c("0", "<br />", "2"))
})

test_that("the rule map names exactly the rules of the pinned package", {
  # The map says which release first holds each rule; a pin that moves to a
  # neoipcr with new rules must add its entry, which this test catches.
  install_render_setup("Partner-Report", "none")
  ids <- sort(unique(unlist(validation_rule_releases, use.names = FALSE)))
  expect_identical(ids, sort(as.integer(neoipcr::validation_rule_ids())))
})
