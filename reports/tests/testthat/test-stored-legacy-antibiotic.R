# A dataset serialized before neoipcr renamed its antibiotic table from
# `antibiotic_utilisation_table` to `antibiotic_utilization_table` keeps
# the old name, and nothing errors on it: the table is simply absent under
# the new one, and the report prints its "no data" text for a dataset that
# holds a table. Both reports' stored reads apply the shared rename in
# `common/legacy-dataset.R`; these cases evaluate the reports' own
# stored-read chunks against a serialized file in the pre-rename shape —
# the stored fixtures with the antibiotic slot under the old name — so a
# report's stored read without the rename, or the shared source missing
# from the harness mirror, turns them red. NEOIPC-PERMANENT(dataset-format):
# a dataset serialized before the rename is read forever.

# The serialized file as a neoipcr before the rename wrote it: the dataset
# object with the antibiotic table under the old name and nothing under
# the new one, in the stored bytes a report reads.
write_legacy_stored_file <- function(ds, path) {
  if (!is.null(ds$antibiotic_utilization_table)) {
    ds$antibiotic_utilisation_table <- ds$antibiotic_utilization_table
    ds$antibiotic_utilization_table <- NULL
  }
  text <- paste0(as.character(jsonlite::serializeJSON(ds, pretty = TRUE)), "\n")
  writeBin(charToRaw(enc2utf8(text)), path)
  path
}

# The silent loggers under the names the render's setup leaves in the
# global environment, as `setup_period_case` stands them: the shared
# rename logs the substitution once through `logInfo`, and the chunk
# evaluated below runs in the global environment, which never reaches the
# helpers environment the tests stand a quiet `logDebug` in. Returns the
# means to put back what stood before: these names are overwritten, not
# added, so the setdiff teardown alone would leave the no-op stubs behind.
quiet_stored_loggers <- function() {
  loggers <- c("logDebug", "logInfo", "logWarn", "logError")
  stood <- loggers[loggers %in% ls(globalenv())]
  old <- mget(stood, envir = globalenv())
  for (logger in loggers) {
    assign(logger, function(...) invisible(NULL), envir = globalenv())
  }
  function() {
    for (logger in stood) assign(logger, old[[logger]], envir = globalenv())
  }
}

test_that("the Reference Report's stored read finds a pre-rename dataset's antibiotic table", {
  before <- ls(globalenv())
  restore_loggers <- function() invisible(NULL)
  path <- tempfile(fileext = ".json")
  on.exit({
    restore_loggers()
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
    unlink(path)
  })
  write_legacy_stored_file(antibiotic_shape_reference_stored(), path)
  install_render_setup("Reference-Report", "none")
  restore_loggers <- quiet_stored_loggers()
  params <<- modifyList(params, list(referenceDataFile = path))
  setup_chunk("Reference-Report", "Importing data")
  expect_true(inherits(reference_data, "neoipcr_ref_ds"))
  expect_false(is.null(reference_data$antibiotic_utilization_table))
  expect_null(reference_data$antibiotic_utilisation_table)
})

test_that("the Partner Report's stored read finds a pre-rename dataset's antibiotic table", {
  before <- ls(globalenv())
  restore_loggers <- function() invisible(NULL)
  reference_path <- tempfile(fileext = ".json")
  partner_path <- tempfile(fileext = ".json")
  on.exit({
    restore_loggers()
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
    unlink(c(reference_path, partner_path))
  })
  write_legacy_stored_file(antibiotic_shape_reference_stored(), reference_path)
  write_legacy_stored_file(antibiotic_shape_benchmark(), partner_path)
  install_render_setup("Partner-Report", "none")
  restore_loggers <- quiet_stored_loggers()
  params <<- modifyList(params, list(referenceDataFile = reference_path,
                                     partnerDataFile = partner_path))
  setup_chunk("Partner-Report", "General setup and parameter preparation")
  expect_false(is.null(partner_data$antibiotic_utilization_table))
  expect_null(partner_data$antibiotic_utilisation_table)
  expect_false(is.null(reference_data$antibiotic_utilization_table))
})
