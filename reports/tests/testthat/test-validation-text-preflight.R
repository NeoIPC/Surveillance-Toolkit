# The Validation Report's rule sentences, its decoration and fallback tables,
# and the neoipcr rules they render stand on each other: a placeholder must be
# a field the rule records or a label the formatter adds, a decoration must
# read a recorded field, name a label map, and fill a placeholder a sentence
# names, a fallback must pair two recorded fields, and a finding's case must be
# read from recorded fields. `check_validation_rule_contexts()` in
# `reports/common/helpers.R` holds these, and the report's `_setup.qmd` calls
# it before the import, so a mismatch fails every render — and this file, so it
# fails the suite without a render. Cases 2 to 10 stand where a later edit of
# the tables or the catalogue could go wrong, the last two where `_setup.qmd`
# could stop making the call at all, and case 1 holds today's sources through
# the same call.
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
# the tables of `_mapping.qmd` purled (a render reads the same chunk), and the
# English string resources the cascade resolves.
# `get_string_resources()` takes the free `localeObj` from the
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
      e$label_maps(e$sR), e$case_fields, e$context_lists(e$sR))))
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
        e$context_fallbacks, e$label_maps(e$sR), e$case_fields,
        e$context_lists(e$sR))),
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
        e$context_fallbacks, e$label_maps(e$sR), e$case_fields,
        e$context_lists(e$sR))),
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
        e$context_fallbacks, maps, e$case_fields,
        e$context_lists(e$sR))),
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
        e$context_fallbacks, e$label_maps(e$sR), e$case_fields,
        e$context_lists(e$sR))),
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
        broken, e$label_maps(e$sR), e$case_fields,
        e$context_lists(e$sR))),
      class = "rlang_error",
      regexp = "The fallback of validation rule 52 reads field")
  })())
})

test_that("a case read from a field the rule does not record fails", {
  local((function() {
    e <- install_validation_preflight()
    broken <- e$case_fields
    broken[["74"]] <- "not_recorded"
    expect_error(
      in_report_dir(e$check_validation_rule_contexts(
        e$sR$problems, e$rule_ids, e$context_decorations,
        e$context_fallbacks, e$label_maps(e$sR), broken,
        e$context_lists(e$sR))),
      class = "rlang_error",
      regexp = "The cases of validation rule 74 are read from field")
  })())
})

test_that("a list whose items name a field the rule does not record, or that has no string, fails", {
  local((function() {
    e <- install_validation_preflight()
    with_item <- function(item) {
      broken <- e$sR
      broken["procedure_in_sentence"] <- list(item)
      in_report_dir(e$check_validation_rule_contexts(
        e$sR$problems, e$rule_ids, e$context_decorations, e$context_fallbacks,
        e$label_maps(e$sR), e$case_fields, e$context_lists(broken)))
    }
    expect_error(with_item("{procedure_code} on {not_recorded}"), class = "rlang_error",
                 regexp = "The items of the list `procedures` name field\\(s\\) validation rule 70")
    expect_error(with_item(NULL), class = "rlang_error",
                 regexp = "The list `procedures` has no string for its items")
  })())
})

# The fields that an English sentence leaves out on purpose, by rule and
# sentence: what the sentence says in words of its own (1), a value that is
# missing in the very case (2), what belongs to another case of the rule (3),
# and a key or a sum that means nothing to the reader (4).
fields_left_out <- list(
  "18" = list(description_missing = c("patient_days", "patient_days_calculated")),       # 2, 3
  "20" = list(
    description = "secondary_bsi",                                                       # 1
    description_name_missing = c("secondary_bsi", "name"),                               # 1, 2
    description_secondary_bsi = "secondary_bsi",                                         # 1
    description_secondary_bsi_name_missing = c("secondary_bsi", "name")),                # 1, 2
  "52" = list(
    description = "days",                                                                # 1
    description_substance_missing = c("substance_code", "substance")),                   # 2
  "53" = list(description = "patient_days", description_patient_days = "ab_days"),       # 3
  "54" = list(description = c("ab_days", "substance_days")),                             # 4
  "55" = list(
    description = c("sec_bsi", "organisms"),                                             # 1
    description_unexpected = "organisms",                                                # 1
    description_unanswered = c("sec_bsi", "organisms")),                                 # 1
  "64" = list(description = c("event_department_key", "enrollment_department_key")),     # 4
  "65" = list(description = c("department_key", "enrollment_department_key")),           # 4
  "66" = list(description = "wound_class"))                                              # 1

test_that("every English sentence names what its finding records, but for what it leaves out on purpose", {
  # A sentence that loses a placeholder still renders, and the department no
  # longer reads which code, which operation, or how many days are meant.
  local((function() {
    e <- install_validation_preflight()
    placeholders <- function(text)
      unique(gsub("[{}]", "", unlist(regmatches(text, gregexpr("\\{[^{}]+\\}", text)))))
    recorded <- neoipcr::validation_rule_context_fields()
    lists <- e$context_lists(e$sR)
    for (rule in names(recorded)) for (key in e$validation_rule_template_keys(as.integer(rule))) {
      named <- placeholders(e$sR$problems[[rule]][[key]])
      # A label stands for the field it is looked up by, a name for the code
      # that is shown in its place where it is missing, and a list for the
      # fields of its items.
      labels <- e$context_decorations[e$context_decorations$rule_id == as.integer(rule), ]
      codes <- e$context_fallbacks[e$context_fallbacks$rule_id == as.integer(rule), ]
      said <- c(named, labels$field[labels$placeholder %in% named],
                codes$fallback[codes$field %in% named],
                unlist(lapply(lists[intersect(names(lists), named)], \(list) placeholders(list$item))))
      expect_identical(
        sort(setdiff(recorded[[rule]], said)),
        sort(fields_left_out[[rule]][[key]] %||% character(0)),
        label = sprintf("what the %s of rule %s leaves out", key, rule))
    }
  })())
})

test_that("the cases are read from the fields that the setup checks", {
  # A finding_case() that read another field would get past the check above.
  local((function() {
    e <- install_validation_preflight()
    for (rule in unique(e$problem_info$id)) {
      fields <- neoipcr::validation_rule_context_fields()[[as.character(rule)]]
      read <- character(0)
      context <- new.env()
      for (field in fields) local({
        name <- field
        makeActiveBinding(name, function() {
          read <<- c(read, name)
          invented_context_values()[[name]]
        }, context)
      })
      e$finding_case(rule, context)
      expect_true(all(read %in% e$case_fields[[as.character(rule)]]),
                  label = sprintf("rule %d reads %s", rule, toString(unique(read))))
    }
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
        e$context_fallbacks, e$label_maps(broken), e$case_fields,
        e$context_lists(e$sR))),
      class = "rlang_error",
      regexp = "The sentence\\(s\\) of validation rule 19 name placeholder")
  })())
})

# The two cases below run the chunk `_setup.qmd` writes the calls into, as a
# render evaluates it, in the preflight's scope: what they test is each call,
# which the cases above exercise through a direct one of their own. The chunk is
# matched on the call form rather than the function name, since the chunk's
# comments name both checks too, and the `.chunk_options(` row a parseable
# chunk label would make the written reader add is dropped before the
# evaluation — knitr never runs such a row.

test_that("the setup chunk's sentence check refuses an incomplete rule description", {
  local((function() {
    e <- install_validation_preflight()
    chunks <- written_chunks(report_path("Validation-Report", "_setup.qmd"))
    chunk <- Filter(
      function(lines) any(grepl("check_validation_rule_texts(sR", lines,
                                fixed = TRUE)), chunks)
    expect_length(chunk, 1L)
    # An empty description is what the sentence check alone refuses: the
    # context check reads placeholders, and an empty sentence names none.
    e$sR$problems[["19"]]$description <- ""
    lines <- unlist(chunk)
    lines <- lines[!grepl(".chunk_options(", lines, fixed = TRUE)]
    expect_error(
      in_report_dir(eval(parse(text = lines, encoding = "UTF-8"), envir = e)),
      class = "rlang_error",
      regexp = "carry no complete description and summary for validation rule\\(s\\) 19")
  })())
})

test_that("the setup chunk's context check refuses a broken decoration", {
  local((function() {
    e <- install_validation_preflight()
    chunks <- written_chunks(report_path("Validation-Report", "_setup.qmd"))
    chunk <- Filter(
      function(lines) any(grepl("check_validation_rule_contexts(sR", lines,
                                fixed = TRUE)), chunks)
    expect_length(chunk, 1L)
    # A decoration the sentence check never reads: only the context check
    # compares the decoration table to the rules.
    e$context_decorations$field[e$context_decorations$rule_id == 19L] <-
      "not_recorded"
    lines <- unlist(chunk)
    lines <- lines[!grepl(".chunk_options(", lines, fixed = TRUE)]
    expect_error(
      in_report_dir(eval(parse(text = lines, encoding = "UTF-8"), envir = e)),
      class = "rlang_error",
      regexp = "The decoration of validation rule 19 reads the field")
  })())
})
