# A render whose caller names no list of validation exceptions applies none:
# `get_validation_exceptions()` in `common/helpers.R`, called in the report's
# folder as the render calls it.

test_that("a render without a named list applies none, whatever lies beside its sources", {
  said <- character(0)
  read <- get_validation_exceptions
  # Without `logWarn`, a warning would end the call.
  environment(read) <- list2env(
    list(logInfo = function(text, ...) said <<- c(said, text), logWarn = NULL),
    parent = environment(get_validation_exceptions))
  folder <- withr::local_tempdir()
  list <- c("RULE_ID,NEOIPC_PATIENT_ID,ENROLMENT_DATE,EVENT_TYPE,EVENT_DATE", "57,PAT_2,,,")
  for (name in c("validation-exceptions_ref.csv", "validation-exceptions.csv"))
    write_lf(list, file.path(folder, name))
  expect_false(withr::with_dir(folder, read(NULL)))
  expect_match(said, "nothing that the validation finds is exempted", fixed = TRUE)
  # The same file counts once it is named.
  named <- withr::with_dir(folder, read("validation-exceptions_ref.csv"))
  expect_identical(named$NEOIPC_PATIENT_ID, "PAT_2")
})
