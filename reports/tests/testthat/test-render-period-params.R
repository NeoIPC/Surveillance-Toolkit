# A render receives the reporting-period bounds as text from Quarto's
# `-P`, and both render paths refuse anything but ISO yyyy-MM-dd naming
# the parameter: the Partner Report's `_setup.qmd`, which converts
# `params$reportingPeriodFrom` and `params$reportingPeriodTo` through
# `reporting_period_params()`, and `get_dataset_options()`, which the
# Reference Report's setup feeds the parameter text to. The setup
# conversion is driven exactly as the harness reads a setup
# definition — `setup_definition()` evaluates the one top-level
# assignment in the global environment — so these tests pin the wiring
# and not only the helper: replacing the setup's call with a bare
# `as.Date(params$reportingPeriodFrom)` removes the assignment they
# evaluate and turns them red, and a bypass keeping the name but
# skipping the conversion answers without the refusal. The bounds the
# built options go on to read are pinned too, by the empty bound that
# must stand for an open span there rather than arrive as an empty
# Date vector.

test_that("reporting_period_params takes the ISO pair and refuses the rest, naming the parameter", {
  pair <- reporting_period_params(list(reportingPeriodFrom = "2024-01-15",
                                       reportingPeriodTo = "2024-06-30"))
  expect_equal(pair$reportingPeriodFrom, as.Date("2024-01-15"))
  expect_equal(pair$reportingPeriodTo, as.Date("2024-06-30"))
  empty <- reporting_period_params(list())
  expect_null(empty$reportingPeriodFrom)
  expect_null(empty$reportingPeriodTo)
  expect_error(reporting_period_params(list(reportingPeriodFrom = "15-01-2024")),
               'reportingPeriodFrom" must be a date or empty, not "15-01-2024"')
  expect_error(reporting_period_params(list(reportingPeriodTo = "2024.06.30")),
               'reportingPeriodTo" must be a date or empty, not "2024.06.30"')
  expect_error(reporting_period_params(list(reportingPeriodFrom = "2024-05-01",
                                            reportingPeriodTo = "2024-01-15")),
               'reportingPeriodFrom" must name a date no later than "reportingPeriodTo"')
})

# One run of the Partner setup's own assignments: `install_render_setup`
# stands the common files and the string layer in the global environment
# the way the render's setup leaves them, the silent loggers and a
# `params` carrying only the case's bounds go on top, and every name the
# case adds goes again, as `render_case` does for a table chunk.
# `typedParams` runs after `periodParams`, as the setup builds it; its
# validation-file reader warns without a file in reach, which the silent
# loggers keep out of the run.
setup_period_case <- function(from, to) {
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup("Partner-Report", "none")
  for (logger in c("logDebug", "logInfo", "logWarn", "logError")) {
    assign(logger, function(...) invisible(NULL), envir = globalenv())
  }
  assign("params", list(reportingPeriodFrom = from, reportingPeriodTo = to),
         envir = globalenv())
  period <- setup_definition("Partner-Report", "periodParams")
  typed <- setup_definition("Partner-Report", "typedParams")
  list(period = period, typed = typed)
}

test_that("the Partner setup converts its bounds and hands the same pair to the options", {
  case <- setup_period_case("2024-01-15", "2024-06-30")
  expect_equal(case$period$reportingPeriodFrom, as.Date("2024-01-15"))
  expect_equal(case$period$reportingPeriodTo, as.Date("2024-06-30"))
  expect_equal(case$typed$reportingPeriodFrom, as.Date("2024-01-15"))
  expect_equal(case$typed$reportingPeriodTo, as.Date("2024-06-30"))
  empty <- setup_period_case(NULL, NULL)
  expect_null(empty$period$reportingPeriodTo)
  expect_null(empty$typed$reportingPeriodFrom)
  expect_null(empty$typed$reportingPeriodTo)
})

test_that("the Partner setup refuses a malformed bound and a reversed pair, naming the parameters", {
  expect_error(setup_period_case("15-01-2024", NULL),
               'reportingPeriodFrom" must be a date or empty, not "15-01-2024"')
  expect_error(setup_period_case(NULL, "2024.06.30"),
               'reportingPeriodTo" must be a date or empty, not "2024.06.30"')
  expect_error(setup_period_case("2024-05-01", "2024-01-15"),
               'reportingPeriodFrom" must name a date no later than "reportingPeriodTo"')
})

# `get_dataset_options()` on its own, in the environment a Reference
# render's setup would have it: the shared helpers and the coercions,
# over the report directory the string layer reads from. The refusals
# fire before the dataset options are built.
ds_options_env <- local((function() {
  old <- setwd(report_path("Reference-Report"))
  on.exit(setwd(old))
  env <- new.env(parent = parent.env(globalenv()))
  env$logDebug <- function(...) invisible(NULL)
  # Sourced here for both the parser and the helpers: lookups start in
  # this environment, whose parent is the global environment's own parent,
  # the attached packages, so they never pass the global environment that
  # `install_render_setup`'s source lands in nor the helpers environment
  # that `helper-report-common.R`'s load-time source lands in.
  source("../common/parse-args.R", local = env)
  source("../common/helpers.R", local = env)
  env
})())

test_that("get_dataset_options refuses a malformed bound and a reversed pair, naming the parameters", {
  expect_error(
    ds_options_env$get_dataset_options(reportingPeriodFrom = "15-01-2024"),
    'reportingPeriodFrom" must be a date or empty, not "15-01-2024"')
  expect_error(
    ds_options_env$get_dataset_options(reportingPeriodFrom = "2024-01-15",
                                       reportingPeriodTo = "2024-06-30x"),
    'reportingPeriodTo" must be a date or empty')
  expect_error(
    ds_options_env$get_dataset_options(reportingPeriodFrom = "2024-05-01",
                                       reportingPeriodTo = "2024-01-15"),
    'reportingPeriodFrom" must name a date no later than "reportingPeriodTo"')
})
