# The Validation Report's rule sentences, its decoration and fallback tables,
# and the neoipcr rules they render stand on each other: a placeholder must be
# a field the rule records or a label the formatter adds, a decoration must
# read a recorded field, name a label map, and fill a placeholder a sentence
# names, and a fallback must pair two recorded fields. `check_validation_rule_
# contexts()` in `reports/common/helpers.R` holds these, and the report's
# `_setup.qmd` calls it before the import, so a mismatch fails every render —
# and this file, so it fails the suite without a render. Cases 2 to 7 stand
# where a later edit of the tables or the catalogue could go wrong; case 1
# holds today's sources through the same call.
#
#   Rscript reports/tests/run-report-tests.R

# The render runs each chunk with the report directory as its working
# directory, and the string layer and `_mapping.qmd`'s readers resolve their
# paths from there.
in_report_dir <- function(expr) {
  old <- setwd(report_path("Validation-Report"))
  on.exit(setwd(old))
  expr
}

# The render's scope for the Validation Report's preflight: the shared helpers,
# the tables of `_mapping.qmd` purled as the workspace's string check does (a
# render reads the same chunk), and the English string resources the cascade
# resolves. `get_string_resources()` takes the free `localeObj` from the
# environment its file was sourced into — for the render, the chunk environment
# holding the setup — so the preflight sources into `e`, sets `e$localeObj`,
# and calls through `e`.
install_validation_preflight <- function() {
  e <- new.env(parent = globalenv())
  helpers <- normalizePath(report_path("common", "helpers.R"), winslash = "/")
  mapping_qmd <- normalizePath(
    report_path("Validation-Report", "_mapping.qmd"), winslash = "/")
  in_report_dir({
    source(helpers, local = e)
    mapping <- tempfile(fileext = ".R")
    knitr::purl(mapping_qmd, output = mapping, quiet = TRUE)
    source(mapping, local = e)
    e$localeObj <- list(language = "en", territory = "GB", codeset = "UTF-8")
    e$sR <- e$get_string_resources(e$localeObj)
  })
  e$rule_ids <- neoipcr::validation_rule_ids()
  e
}

test_that("today's sentences, decorations, and fallbacks stand on the rules of the pin", {
  local((function() {
    e <- install_validation_preflight()
    expect_no_error(in_report_dir(e$check_validation_rule_contexts(
      e$sR$problems, e$rule_ids, e$context_decorations, e$context_fallbacks,
      e$label_maps(e$sR))))
  })())
})

test_that("a decoration reading a field the rule does not record fails", {
  local((function() {
    e <- install_validation_preflight()
    broken <- e$context_decorations
    broken$field[broken$rule_id == 19L] <- "not_recorded"
    expect_error(
      in_report_dir(e$check_validation_rule_contexts(
        e$sR$problems, e$rule_ids, broken,
        e$context_fallbacks, e$label_maps(e$sR))),
      class = "rlang_error",
      regexp = "The decoration of validation rule 19 reads the field")
  })())
})

test_that("a decoration naming no label map fails", {
  local((function() {
    e <- install_validation_preflight()
    broken <- e$context_decorations
    broken$labels[broken$rule_id == 50L] <- "not_a_map"
    expect_error(
      in_report_dir(e$check_validation_rule_contexts(
        e$sR$problems, e$rule_ids, broken,
        e$context_fallbacks, e$label_maps(e$sR))),
      class = "rlang_error",
      regexp = "looks its labels up in `not_a_map`")
  })())
})

test_that("a label map left without a string for one of its values fails", {
  local((function() {
    e <- install_validation_preflight()
    maps <- e$label_maps(e$sR)
    # One value of the devices map behind nothing: exactly what a mistyped
    # key in label_maps() reads as, name and all.
    maps$devices[names(maps$devices) == "cvc"] <- list(NULL)
    expect_error(
      in_report_dir(e$check_validation_rule_contexts(
        e$sR$problems, e$rule_ids, e$context_decorations,
        e$context_fallbacks, maps)),
      class = "rlang_error",
      regexp = "The label map `devices` carries no label for the value")
  })())
})

test_that("a decoration filling a placeholder no sentence names fails", {
  local((function() {
    e <- install_validation_preflight()
    broken <- e$context_decorations
    # A second decoration for rule 19 on a field the rule does record, so the
    # failure is the placeholder's and not the field's.
    broken <- dplyr::bind_rows(broken, data.frame(
      rule_id = 19L, field = "infection_type",
      placeholder = "sec_bsi_label_other", labels = "ssi_types"))
    expect_error(
      in_report_dir(e$check_validation_rule_contexts(
        e$sR$problems, e$rule_ids, broken,
        e$context_fallbacks, e$label_maps(e$sR))),
      class = "rlang_error",
      regexp = "fills the placeholder `sec_bsi_label_other`")
  })())
})

test_that("a fallback naming a field the rule does not record fails", {
  local((function() {
    e <- install_validation_preflight()
    broken <- e$context_fallbacks
    broken$field[broken$rule_id == 52L] <- "not_recorded"
    expect_error(
      in_report_dir(e$check_validation_rule_contexts(
        e$sR$problems, e$rule_ids, e$context_decorations,
        broken, e$label_maps(e$sR))),
      class = "rlang_error",
      regexp = "The fallback of validation rule 52 reads field")
  })())
})

test_that("a sentence naming a placeholder the rule neither records nor decorates fails", {
  local((function() {
    e <- install_validation_preflight()
    broken <- e$sR
    broken$problems[["19"]]$description <- paste(
      broken$problems[["19"]]$description, "and {not_recorded}")
    expect_error(
      in_report_dir(e$check_validation_rule_contexts(
        broken$problems, e$rule_ids, e$context_decorations,
        e$context_fallbacks, e$label_maps(broken))),
      class = "rlang_error",
      regexp = "The sentence\\(s\\) of validation rule 19 name placeholder")
  })())
})
