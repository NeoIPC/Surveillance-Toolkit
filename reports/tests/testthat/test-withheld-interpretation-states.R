# The outlier texts tell a withheld comparison and a refused comparison from
# a quartile that the reference does not give. A row whose reference quartiles the
# reference dataset withholds, and every row of a table whose join the engine
# refused, stand in no comparison; the classification gives each its own state,
# read from the same withheld index the table's notes read and from the refusal
# record the table's callout reads, and the interpretation prints a clause that
# says so. No text may say of such a quartile that the reference gives none, as
# of a row with too few departments or events, and no text may place a withheld
# figure inside or outside a range it cannot see.
#
#   Rscript reports/tests/run-report-tests.R
#
# The render harness is `helper-report-render.R`, the marked joined benchmark
# is `helper-withheld-fixtures.R`: the engine marks, blanks, and records the
# coordinates as a dataset would, and the checks of the fixture helper run on
# every build.

if (!requireNamespace("gt", quietly = TRUE)) {
  rlang::abort(
    "gt is required to build the Partner rate tables these tests read",
    class = "neoipc_test_package_missing")
}

if (!requireNamespace("neoipcr", quietly = TRUE)) {
  rlang::abort(
    paste0("neoipcr is required to mark the withheld fixtures these tests ",
           "drive; the setup action .github/actions/setup-r installs the ",
           "commit named in ",
           "reports/tests/fixtures/neoipcr-commit"),
    class = "neoipc_test_package_missing")
}

# Runs `code` with the global environment returned to its previous names
# afterwards: the cases below install the setup's definitions there, the way
# a render installs them.
with_installed_globals <- function(code) {
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  code()
}

# The classification of the marked benchmark, built through the setup's own
# statements so a change to them reaches these cases: the identification
# arguments, the refusals read out of the benchmark, and the registry itself.
# The shared helper keeps the framework out of the global environment; the
# registry statement resolves `classify_metrics()` from there, so the case
# installs it as the render's setup sources it.
setup_registry <- function(bm) {
  install_render_setup("Partner-Report", "none")
  source(report_path("Partner-Report", "metric-states.R"))
  benchmark_data <<- bm
  setup_definition("Partner-Report", "metric_classify_args")
  setup_definition("Partner-Report", "not_comparable_tables")
  setup_definition("Partner-Report", "metric_registry")
}

# A fresh empty withheld index in the benchmark's dataset-name home.
empty_ref_index <- function() {
  list(ref = withheld_mark_cells_empty_index())
}

test_that("a row whose reference quartiles the index withholds takes the withheld state", with_installed_globals(function() {
  marked <- withheld_marked_benchmark(
    "rates",
    list(list(table = "usage_density_rate_table", part = "",
              keys = c(factor = "cvc"))))
  states <- setup_registry(marked)$usage_density_rate_table
  # The marked row loses its comparison because the dataset withholds it —
  # the reason the table's own note carries, not a later delivery.
  expect_identical(as.character(states[["cvc"]]), "reference_withheld")
  # Rows with nothing marked keep the reason they had: no reference figure
  # for these quartiles, and the outlier states wherever they stood.
  expect_identical(as.character(states[["inv"]]), "no_benchmark")
  expect_identical(as.character(states[["vs"]]), "above_q3")
  # The same row of an unmarked benchmark classifies as before.
  plain <- withheld_marked_benchmark("rates", list())
  plain$withheld <- empty_ref_index()
  expect_identical(
    as.character(setup_registry(plain)$usage_density_rate_table[["cvc"]]),
    "above_q3")
}))

test_that("a mark of one quartile withholds the comparison on its side alone", with_installed_globals(function() {
  marks <- function(factor, parts) lapply(parts, function(part)
    list(table = "usage_density_rate_table", part = part,
         keys = c(factor = factor)))
  # Each department's figure lies above the third quartile and above the
  # pooled interval of its row.
  marked <- withheld_marked_benchmark("rates", c(
    marks("vs", "q1"), marks("probiotic", "q3"),
    marks("cvc", c("q1", "q2", "q3"))))
  states <- setup_registry(marked)$usage_density_rate_table
  # The third quartile stands and still shows the excess.
  expect_identical(as.character(states[["vs"]]), "above_q3")
  # Without it, the two that stand tell nothing of a figure above them.
  expect_identical(as.character(states[["probiotic"]]), "reference_withheld")
  # Without all three, the pooled figure, which is not withheld, judges.
  expect_identical(as.character(states[["cvc"]]), "above_pooled")
}))

test_that("every row of a refused table takes the refused state", with_installed_globals(function() {
  refused <- withheld_marked_benchmark("rates", list())
  refused$withheld <- empty_ref_index()
  refused$usage_density_rate_table <-
    refused$usage_density_rate_table |>
    dplyr::mutate(dplyr::across(dplyr::ends_with("_ref"), ~ NA_real_))
  refused$not_comparable <- data.frame(
    table = "usage_density_rate_table", dataset = "ref")
  registry <- setup_registry(refused)
  states <- registry$usage_density_rate_table
  expect_identical(as.character(states[["cvc"]]), "reference_refused")
  expect_identical(as.character(states[["inv"]]), "reference_refused")
  # A table the refusal does not name keeps its states beside it.
  expect_identical(
    as.character(registry$incidence_density_rate_table[["si"]]), "above_q3")
}))

# The interpretation pieces, installed through the setup's own statements.
setup_interpretation <- function() {
  install_render_setup("Partner-Report", "none")
  for (name in c("coarse_state", "classify_concordance", "select_clause",
                 "select_action", "with_low_advice", "resolve_table_refs",
                 "assemble_interpretation",
                 "is_pooled_state", "compose_opening", "speaking_of",
                 "compose_interpretation", "rates_in_use", "with_one_clause",
                 "device_rate_names", "speaking_catheters", "used_no_more",
                 "positions", "used_little", "with_kinds_at_zero",
                 "interpret_severe_infection", "interpret_nec")) {
    setup_definition("Partner-Report", name)
  }
}

test_that("the concordance names the withheld and refused quartiles apart", with_installed_globals(function() {
  setup_interpretation()
  expect_identical(
    classify_concordance("above_q3", "reference_withheld", TRUE),
    "reference_withheld")
  expect_identical(
    classify_concordance("above_q3", "reference_refused", TRUE),
    "reference_refused")
  # A quartile that the reference does not give keeps its own clause.
  expect_identical(classify_concordance("above_q3", "no_benchmark", TRUE),
                   "no_quartiles")
}))

test_that("the composed interpretation says withheld, not that there are no quartiles",with_installed_globals(function() {
  setup_interpretation()
  pairing <- sR$outlier$pairing_bsi
  text <- compose_interpretation("above_q3", pairing, "reference_withheld", sR)
  expect_match(text, "withheld", fixed = TRUE)
  expect_no_match(text, "gives no quartiles", fixed = TRUE)
  text <- compose_interpretation("above_q3", pairing, "reference_refused", sR)
  expect_match(text, "other rate definitions", fixed = TRUE)
  expect_no_match(text, "gives no quartiles", fixed = TRUE)
}))

test_that("a withheld device-associated pair never reads as within the range", with_installed_globals(function() {
  setup_interpretation()
  # Every definition row the interpreter reads: the severe-infection and
  # pneumonia totals stand within the interquartile range, silent, so only
  # the BSI definition's pair decides the text.
  state_map <- factor(c(si = "q2_to_q3", bsi = "above_q3", hap = "q2_to_q3"),
                      levels = metric_state_levels)
  registry <- list(
    dev_ass_incidence_density_rate_table =
      factor(c(cvc = "reference_withheld", pvc = "reference_withheld"),
             levels = metric_state_levels))
  text <- paste(interpret_severe_infection(state_map, sR, registry),
                collapse = " ")
  expect_match(text, "withheld", fixed = TRUE)
  expect_no_match(text, "within the reference range", fixed = TRUE)
}))

test_that("a withheld fallback metric is not placed inside the reference range", with_installed_globals(function() {
  setup_interpretation()
  state_map <- factor(c(si = "q2_to_q3", bsi = "q2_to_q3", hap = "above_q3"),
                      levels = metric_state_levels)
  registry <- list(
    usage_density_rate_table = factor(c(vs = "reference_withheld"),
                                      levels = metric_state_levels))
  text <- paste(interpret_severe_infection(state_map, sR, registry),
                collapse = " ")
  # The ventilator utilisation figure is withheld: no text may say where it
  # stands against the reference range.
  expect_no_match(text, "within the reference range", fixed = TRUE)
  expect_no_match(text, "gives no quartiles", fixed = TRUE)
}))

test_that("the NEC text names withheld human milk beside the secondary clause", with_installed_globals(function() {
  setup_interpretation()
  state_map <- factor(c(nec = "above_q3"), levels = metric_state_levels)
  registry <- list(
    usage_density_rate_table =
      factor(c(human_milk = "reference_withheld", probiotic = "above_q3"),
             levels = metric_state_levels))
  text <- paste(interpret_nec(state_map, sR, registry), collapse = " ")
  expect_match(text, "withheld", fixed = TRUE)
  expect_no_match(text, "gives no quartiles", fixed = TRUE)
}))
