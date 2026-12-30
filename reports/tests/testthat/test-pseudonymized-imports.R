# The Partner Report, the Reference Report, and the Partner Certificate print
# figures and name no record, so each imports at neoipcr's pseudonymized tier.
# The full tier adds only identifiers and belongs to the Validation Report and
# the Patient Data Report, which name records.
#
# The tests read the import options out of the reports' own sources and hand
# them to `neoipcr::import_dhis2()` itself, over the instance that
# helper-dhis2-mock.R stands in. Its three completed stays are those of `PAT_1`
# and `PAT_2` in `DEPT_01` and of `PAT_3` in `DEPT_02`, all of January 2024.

suppressPackageStartupMessages(library(neoipcr))

# The parsed code of one source of a report.
source_code <- function(path) {
  if (grepl("[.][qR]md$", path)) {
    path <- knitr::purl(path, quiet = TRUE, output = tempfile(fileext = ".R"))
    on.exit(unlink(path))
  }
  as.list(parse(path, keep.source = FALSE))
}

# Every call of a function of neoipcr's in one source, wherever it stands.
calls_in <- function(path, name) {
  found <- list()
  walk <- function(e) {
    if (is.call(e)) {
      fn <- e[[1L]]
      if (is.call(fn) && identical(fn[[1L]], quote(`::`))) fn <- fn[[3L]]
      if (identical(fn, as.name(name))) found[[length(found) + 1L]] <<- e
    }
    if (is.recursive(e)) {
      for (i in seq_along(e)) {
        if (!rlang::is_missing(e[[i]])) walk(e[[i]])
      }
    }
  }
  for (e in source_code(path)) walk(e)
  found
}

record_tiers <- c("include_patient", "include_enrollment", "include_event")

# Every source of the reports with its calls of one function of neoipcr's.
sources_calling <- function(name) {
  root <- report_path()
  sources <- list.files(root, "[.](R|qmd|Rmd)$", recursive = TRUE)
  sources <- sources[!startsWith(sources, "tests/")]
  sources <- Filter(function(source) {
    any(grepl(paste0(name, "("), fixed = TRUE,
              readLines(file.path(root, source), warn = FALSE)))
  }, sources)
  calls <- lapply(stats::setNames(nm = sources), function(source)
    calls_in(file.path(root, source), name))
  calls[lengths(calls) > 0L]
}

test_that("no report asks for the full tier but the two that name records", {
  asked <- lapply(sources_calling("dhis2_dataset_options"), function(calls)
    unlist(lapply(calls, function(call) as.list(call)[record_tiers])))
  names_records <- grepl("^(Patient-Data|Validation)-Report/", names(asked))
  expect_setequal(names(asked)[!names_records],
                  c("common/helpers.R",
                    "Partner-Certificate/_setup.qmd",
                    "Partner-Report/_setup.qmd",
                    "Partner-Report/Generate-PartnerData.R",
                    "Reference-Report/Generate-ReferenceData.R"))
  tiers <- stats::setNames(rep("pseudo", 3L), record_tiers)
  for (source in names(asked)[!names_records]) {
    expect_identical(asked[[source]], tiers, label = source)
  }
  tiers[] <- "full"
  for (source in names(asked)[names_records]) {
    expect_identical(asked[[source]], tiers, label = source)
  }
  # The others import through the one function that names the neoipcr they need.
  importing <- names(sources_calling("import_dhis2"))
  expect_identical(importing[!grepl("^(Patient-Data|Validation)-Report/", importing)],
                   "common/helpers.R")
})

# The helpers as a data step has them, without the reports' logger.
import_helpers <- local((function() {
  old <- setwd(report_path("Reference-Report"))
  on.exit(setwd(old))
  env <- new.env(parent = parent.env(globalenv()))
  env$logDebug <- function(...) invisible(NULL)
  env$logInfo <- function(...) invisible(NULL)
  env$logWarn <- function(...) invisible(NULL)
  source("../common/parse-args.R", local = env)
  source("../common/helpers.R", local = env)
  env
})())

# The options that one source asks for, or, for a comparison, the same at the
# full tier. `at_hand` is what the source has at hand where they stand.
source_options <- function(path, at_hand, full = FALSE) {
  calls <- calls_in(path, "dhis2_dataset_options")
  expect_length(calls, 1L)
  if (full) calls[[1L]][record_tiers] <- "full"
  eval(calls[[1L]], list2env(at_hand, parent = import_helpers))
}

period <- list(from = as.Date("2023-01-01"), to = as.Date("2026-12-31"))

reference_options <- function(exceptions = NULL, full = FALSE) {
  source_options(
    report_path("Reference-Report", "Generate-ReferenceData.R"), full = full,
    at_hand = list(
      surveillance_end_from = period$from, surveillance_end_to = period$to,
      reportingCountries = NULL, departmentFilter = NULL,
      includeTestUnits = FALSE, includeNonCorePatients = FALSE,
      validationExceptionFile = exceptions))
}

partner_options <- function(exceptions = NULL, full = FALSE) {
  source_options(
    report_path("Partner-Report", "Generate-PartnerData.R"), full = full,
    at_hand = list(
      unitCodes = "DEPT_01",
      reportingPeriodFrom = period$from, reportingPeriodTo = period$to,
      birthWeightFrom = NULL, birthWeightTo = NULL,
      gestationWeeksFrom = NULL, gestationWeeksTo = NULL,
      includeNonCorePatients = FALSE, includeTestData = FALSE,
      validationExceptionFile = exceptions))
}

# The same where each of the two reports imports in its render.
reference_render_options <- function(exceptions = NULL) {
  source_options(report_path("common", "helpers.R"), list(
    surveillance_end_from = period$from, surveillance_end_to = period$to,
    reportingCountries = NULL, departmentFilter = NULL,
    testUnitFilter = TRUE, defaultPatientFilter = TRUE,
    validationExceptionFile = exceptions))
}

partner_render_options <- function(exceptions = NULL) {
  source_options(report_path("Partner-Report", "_setup.qmd"), list(
    params = list(includeTestData = FALSE),
    typedParams = list(
      unitCodes = "DEPT_01",
      reportingPeriodFrom = period$from, reportingPeriodTo = period$to,
      includeNonCorePatients = FALSE,
      includeInvalidPatients = if (is.null(exceptions)) FALSE else
        neoipcr::read_validation_exceptions(exceptions))))
}

# A list of exceptions with one entry, by default one that keeps `PAT_2` despite
# rule 57, in one department.
exception_file <- function(department, entry = "PAT_2,,,", rule = 57L) {
  path <- tempfile(fileext = ".csv")
  writeBin(charToRaw(paste0(
    "RULE_ID,DEPARTMENT_CODE,NEOIPC_PATIENT_ID,ENROLMENT_DATE,EVENT_TYPE,EVENT_DATE\n",
    rule, ",", department, ",", entry, "\n")), path)
  path
}

test_that("a report that imports in its render asks for what its data step asks for", {
  file <- exception_file("DEPT_01")
  on.exit(unlink(file))
  expect_equal(reference_render_options(file), reference_options(file))
  expect_equal(partner_render_options(file), partner_options(file))
})

test_that("a neoipcr that refuses the pseudonymized import is named with the version needed", {
  said <- "Import both with \"full\"."
  testthat::local_mocked_bindings(
    import_dhis2 = function(connection_options, dataset_options)
      rlang::abort(said, class = "neoipcr_validation_needs_facts"),
    .package = "neoipcr")
  import <- function() import_helpers$import_pseudonymized(NULL, reference_options())
  # neoipcr 0.0.0.9008 raises this class before its first request, and advises
  # the full tier.
  takes <- import_helpers$neoipcr_takes_pseudonymized
  on.exit(import_helpers$neoipcr_takes_pseudonymized <- takes, add = TRUE)
  import_helpers$neoipcr_takes_pseudonymized <- function() FALSE
  refusal <- expect_error(import(), "needs neoipcr 0.0.0.9009 or later", fixed = TRUE)
  expect_no_match(conditionMessage(refusal), "full", fixed = TRUE)
  # A later one raises it for data that a rule cannot judge, which is no
  # question of the version.
  import_helpers$neoipcr_takes_pseudonymized <- takes
  said <- "The age of an open enrolment is measured against a date."
  expect_error(import(), said, fixed = TRUE, class = "neoipcr_validation_needs_facts")
})

# Runs an import, the package's own, over a stand-in for the instance.
over_instance <- function(instance, code) {
  httr2::local_mocked_responses(instance$mock)
  withr::local_envvar(NEOIPC_DHIS2_SESSION_ID = "test-session")
  said <- logger::log_threshold(namespace = "neoipcr")
  on.exit(logger::log_threshold(said, namespace = "neoipcr"), add = TRUE)
  logger::log_threshold(logger::ERROR, namespace = "neoipcr")
  code
}

imported <- function(options, instance = new_report_import_mock()) {
  over_instance(instance, import_helpers$import_pseudonymized(
    neoipcr::dhis2_connection_options(hostname = "dhis2.example.org"), options))
}

test_that("the Partner and the Reference Report ask DHIS2 for the names in English, whatever the account's language", {
  # A request that names no language is answered in that of the account, and from
  # DHIS2 2.42 on, one with `translate=false` is so too.
  asked <- list(
    "Reference Report's data step" = reference_options,
    "Reference Report's render" = reference_render_options,
    "Partner Report's data step" = partner_options,
    "Partner Report's render" = partner_render_options)
  for (import in names(asked)) {
    instance <- new_report_import_mock()
    imported(asked[[import]](), instance)
    queries <- lapply(instance$urls(), function(url) httr2::url_parse(url)$query)
    named <- Filter(function(query) "translate" %in% names(query), queries)
    # The metadata and the organisation units.
    expect_length(named, 2L)
    for (query in named) {
      expect_identical(query[["translate"]], "true", info = import)
      expect_identical(query[["locale"]], "en", info = import)
    }
  }
})

# An instance whose answers are changed on the way: `change` names collections of
# the tracker, each with a function of its records and of the request's query.
changed_instance <- function(whole, change) {
  list(urls = whole$urls, mock = function(req) {
    answer <- whole$mock(req)
    asked <- httr2::url_parse(req$url)
    collection <- basename(asked$path)
    if (!collection %in% names(change)) return(answer)
    body <- httr2::resp_body_json(answer, simplifyVector = FALSE)
    body[[collection]] <- change[[collection]](body[[collection]], asked$query)
    mock_json_response(req$url, body)
  })
}

# The instance whose patients lack some attributes, each patient those that
# `lacking` gives for the patient's id.
instance_without <- function(lacking) {
  changed_instance(new_report_import_mock(), list(
    trackedEntities = function(entities, query) {
      left <- lapply(entities, function(entity) {
        of <- vapply(entity$attributes, function(a) a$attribute, character(1))
        id <- entity$attributes[[match("yQwpowV0o08", of)]]$value
        entity$attributes <- entity$attributes[!of %in% lacking(id)]
        entity
      })
      expect_false(identical(left, entities))
      left
    }))
}

# The instance with a record that the validation removes: `PAT_2` has neither a
# birth weight nor a gestational age, which is rule 57.
instance_with_rule_57 <- function() {
  instance_without(function(id)
    if (id == "PAT_2") c("ZbL9VmLRB6D", "qLGOhTzMVyY", "Qyu9KOWyazL"))
}

test_that("a pseudonymized import gives the figures of a full one", {
  # The dataset without what the tier itself changes in its metadata: the
  # options, and the names of the organisation units.
  figures <- function(calculate, options) {
    out <- suppressMessages(calculate(imported(options)))
    out$metadata[c("calculated", "dataset_options", "departments", "hospitals")] <- NULL
    out
  }
  reference <- figures(neoipcr::calculate_reference_data, reference_options())
  expect_identical(reference$n_patients$total, 3L)
  expect_equal(reference, figures(neoipcr::calculate_reference_data,
                                  reference_options(full = TRUE)))
  partner <- figures(neoipcr::calculate_department_data, partner_options())
  expect_identical(partner$n_patients$total, 2L)
  expect_equal(partner, figures(neoipcr::calculate_department_data,
                                partner_options(full = TRUE)))
})

test_that("a list of exceptions takes effect as at the full tier, by its department", {
  # Without the list, the validation removes PAT_2; with it, the patient stays;
  # and a list that names the patient in another department exempts nothing.
  for (case in c("none", "right", "wrong")) {
    file <- switch(case, none = NULL, right = exception_file("DEPT_01"),
                   wrong = exception_file("DEPT_02"))
    for (report in c("reference", "partner")) {
      at <- paste(report, case)
      options <- switch(report, reference = reference_options, partner = partner_options)
      pseudo <- imported(options(file), instance_with_rule_57())
      full <- imported(options(file, full = TRUE), instance_with_rule_57())
      expect_identical(
        nrow(pseudo$patients),
        switch(report, reference = 2L, partner = 1L) + as.integer(case == "right"),
        label = at)
      expect_identical(nrow(full$patients), nrow(pseudo$patients), label = at)
      expect_equal(pseudo$validationSummary, full$validationSummary, label = at)
    }
    if (!is.null(file)) unlink(file)
  }
})

# The marks that a dataset holds as the archive would write it.
held_in <- function(data, marks) {
  json <- as.character(jsonlite::serializeJSON(data))
  marks[vapply(marks, grepl, logical(1), x = json, fixed = TRUE)]
}

# The function of the data step through which the import goes to the archive.
archived <- local({
  code <- source_code(report_path("Reference-Report", "Generate-ReferenceData.R"))
  is_it <- vapply(code, function(e) is.call(e) && identical(e[[1L]], quote(`<-`)) &&
                    identical(e[[2L]], quote(withoutFreeText)), logical(1))
  eval(code[[which(is_it)]][[3L]], import_helpers)
})

test_that("the archive names no patient and no department", {
  file <- exception_file("DEPT_01")
  on.exit(unlink(file))
  marks <- c("PAT_1", "PAT_2", "PAT_3", "DEPT_01", "DEPT_02", "TE_1", "ENR_1")
  expect_identical(
    held_in(archived(imported(reference_options(file), instance_with_rule_57())), marks),
    character(0))
  # At the full tier of the patients, the dataset holds every patient's id. The
  # department that the list names stays out, since the departments' own tier is
  # the pseudonymized one.
  expect_identical(
    held_in(imported(reference_options(file, full = TRUE), instance_with_rule_57()), marks),
    c("PAT_1", "PAT_2", "PAT_3"))
})

test_that("the archive holds nothing that someone typed, and gives the same figures", {
  # The corpus of the validation's findings, with typed texts: the surgery form
  # of PAT_VR009, whose second side code is none, which is rule 24, and the
  # gestational age of PAT_VR001, which is rule 58 and removes the patient. The
  # form's two other codes have the form of one, whatever stands behind it. The
  # patient's stay names a substance that the option set lacks, which no form of
  # DHIS2 takes, but its API does.
  typed <- c(description = "typed as a description", signs = "typed as signs",
             code = "typed as a code", age = "typed as an age",
             suffix = "typed as a suffix", line = "typed after a line break",
             extension = "XTYPED.EXTENSION", substance = "typed as a substance")
  codes <- c(paste0("KCF.JK.AA#", typed[["suffix"]], "\n", typed[["line"]]),
             paste0("KBA.JJ.AA&", typed[["extension"]], "/KBF.LI.AA#", typed[["suffix"]]),
             typed[["code"]])
  expect_identical(neoipcr::is_valid_ichi_code(codes), c(TRUE, TRUE, FALSE))
  forms <- list(
    # The surgery form: description, signs of infection, and the three codes.
    EVV_018 = c(ki0ykiLotTO = typed[["description"]], pojfTuJ4RlC = typed[["signs"]],
                VaJLazkIZ5E = codes[[1L]], zPmHnqnPgpf = codes[[2L]],
                aFchS2IgTuh = codes[[3L]]),
    # The surveillance end: antibiotic days, and two substances with theirs.
    EVV_017 = c(huoQuMzJwgw = "5", qVSSgJGFF4D = typed[["substance"]], b8MqWU4ekHD = "3",
                XifsJyPuYfi = "J01CA04", FKxg1geQ63L = "4"))
  instance <- function() changed_instance(new_validation_import_mock(), list(
    events = function(events, query) lapply(events, function(event) {
      form <- forms[[event$event]]
      event$dataValues <- c(
        Filter(function(v) !v$dataElement %in% names(form), event$dataValues),
        lapply(names(form), function(id) list(dataElement = id, value = form[[id]])))
      event
    }),
    trackedEntities = function(entities, query) lapply(entities, function(entity) {
      if (identical(entity$trackedEntity, "TEV_001")) {
        entity$attributes <- lapply(entity$attributes, function(a) {
          if (identical(a$attribute, "qLGOhTzMVyY")) a$value <- typed[["age"]]
          a
        })
      }
      entity
    })))
  # With the exception, the form stays in its table; without it, the finding
  # quotes the form of the patient whom the validation removed.
  file <- exception_file("DEPT_04", "PAT_VR009,2024-02-15,pro,2024-02-17", rule = 24L)
  on.exit(unlink(file))
  kept <- imported(reference_options(file), instance())
  removed <- imported(reference_options(), instance())
  expect_identical(nrow(kept$surgeryData), 1L)
  expect_identical(nrow(removed$surgeryData), 0L)
  expect_identical(held_in(kept, typed), typed)
  expect_identical(held_in(removed, typed), typed[c("description", "code", "age")])
  # The stems of a procedure's code stay, and so do a substance of the option set
  # and a gestational age in its form, which no figure would miss.
  expect_match(kept$patients$gest_age, "^[2-4][0-9][+][0-6]$")
  expect_identical(archived(kept)$patients$gest_age, kept$patients$gest_age)
  expect_identical(
    unlist(archived(kept)$surgeryData[c("main_procedure_code", "side_procedure_code_1",
                                        "side_procedure_code_2")], use.names = FALSE),
    c("KCF.JK.AA", "KBA.JJ.AA/KBF.LI.AA", "no ICHI code"))
  expect_setequal(archived(kept)$substanceDays$substance_code,
                  c("no substance code", "J01CA04"))
  for (raw in list(kept, removed)) {
    expect_identical(unname(held_in(archived(raw), typed)), character(0))
    # Every column of the records that can hold text, a list of texts among them,
    # filled here or not. The first nine are emptied of what was typed; the last
    # holds codes of neoipcr's own. Another column has to be judged before it goes
    # into the archive.
    tables <- Filter(is.data.frame, unclass(raw))
    texts <- unlist(lapply(names(tables), function(name) {
      can <- vapply(tables[[name]], function(column)
        is.character(column) || (is.list(column) &&
          !all(vapply(column, function(cell) is.numeric(cell) || is.logical(cell), logical(1)))),
        logical(1))
      if (any(can)) paste0(name, "$", names(tables[[name]])[can])
    }))
    expect_setequal(texts, c(
      "surgeryData$procedure_description", "surgeryData$infection_signs",
      "surgeryData$main_procedure_code", "surgeryData$side_procedure_code_1",
      "surgeryData$side_procedure_code_2", "patients$gest_age",
      "editionClassValues$gest_age", "validationResults$context",
      "substanceDays$substance_code", "reconciliationLog$action"))
  }
  figures <- function(raw) {
    out <- suppressMessages(neoipcr::calculate_reference_data(raw))
    out$metadata$calculated <- NULL
    out
  }
  expect_equal(
    figures(jsonlite::unserializeJSON(jsonlite::serializeJSON(archived(kept)))),
    figures(kept))
})

# What the certificate's setup makes of its own data where these lack something:
# its fetch branch, over the stand-in for the instance.
certificate_data <- function(data, instance) {
  code <- source_code(report_path("Partner-Certificate", "_setup.qmd"))
  env <- list2env(list(data = data, params = list(dhis2Hostname = "dhis2.example.org"),
                       with_error_trace = function(expr) expr),
                  parent = import_helpers)
  read <- 0L
  for (e in code) {
    if (!is.call(e)) next
    helper <- identical(e[[1L]], quote(`<-`)) &&
      identical(as.character(e[[2L]]), "stay_end_form_years")
    fetch <- identical(e[[1L]], quote(`if`)) &&
      grepl("is.null(data$nPatients)", paste(deparse(e[[2L]]), collapse = " "), fixed = TRUE)
    if (helper || fetch) {
      read <- read + 1L
      over_instance(instance, eval(e, env))
    }
  }
  expect_identical(read, 2L)
  env$data
}

# The certificate selects no attribute of a patient, and the validation pass
# then reads each one. The stand-in's metadata lack the options of the sex, so
# its patients go without it here.
certificate_instance <- function() instance_without(function(id) "E5OMg8BC8be")

test_that("the certificate counts the patients of its department and gives their years", {
  data <- certificate_data(list(departmentCode = "DEPT_01"), certificate_instance())
  expect_identical(data$nPatients, 2L)
  expect_equal(data[c("startYear", "endYear")], list(startYear = 2024, endYear = 2024))
  expect_identical(data$hospitalName, "Hospital 1")
})

test_that("the certificate of each department counts a patient with stays in both", {
  # A patient record with stays in two departments, which NeoIPC is to have and
  # does not have yet: PAT_1 goes on from DEPT_01 to DEPT_02. Asked for one
  # department, DHIS2 answers with the patients whose record the department owns
  # in the program, and a record has one owner.
  owner <- c(TE_1 = "OU_DEPT_1", TE_2 = "OU_DEPT_1", TE_3 = "OU_DEPT_2", TE_4 = "OU_DEPT_3")
  owned <- function(records, query) {
    if (!identical(query$ouMode, "SELECTED")) return(records)
    Filter(function(record) owner[[record$trackedEntity]] == query$orgUnit, records)
  }
  second_stay <- function(record, ...) {
    record[c("enrollment", "orgUnit", ...names())] <- list("ENR_5", "OU_DEPT_2", ...)
    record
  }
  # The records of the first stay, its admission and its surveillance end, give
  # those of the second: a transfer from another hospital on day of life 32.
  transferred <- function() changed_instance(certificate_instance(), list(
    trackedEntities = owned,
    enrollments = function(records, query) owned(c(records, list(
      second_stay(records[[1L]], enrolledAt = "2024-02-01T12:00:00.000"))), query),
    events = function(records, query) c(records, list(
      second_stay(records[[1L]], event = "EVT_9", occurredAt = "2024-02-01T12:00:00.000",
                  dataValues = list(list(dataElement = "rvq4L9wWbwW", value = "3"),
                                    list(dataElement = "AgBqfnnsUzd", value = "32"))),
      second_stay(records[[2L]], event = "EVT_10", occurredAt = "2024-02-10T12:00:00.000")))))
  for (code in c("DEPT_01", "DEPT_02")) {
    data <- certificate_data(list(departmentCode = code), transferred())
    expect_identical(data$nPatients, 2L, label = code)
  }
})

test_that("the certificate says where a department has no completed stay in the period", {
  # The one stay of DEPT_03 is cancelled, and no department has the code DEPT_99.
  none <- function(...) certificate_data(list(...), certificate_instance())
  for (code in c("DEPT_03", "DEPT_99")) {
    refusal <- expect_error(
      none(departmentCode = code),
      paste0("No stay with a completed surveillance end was found for the department '",
             code, "' in the period asked for (all years)"), fixed = TRUE)
    expect_match(conditionMessage(refusal), "The code may also be wrong", fixed = TRUE)
  }
  expect_error(none(departmentCode = "DEPT_01", startYear = 2025),
               "'DEPT_01' in the period asked for (from 2025)", fixed = TRUE)
  # A number of 0 patients is nothing to certify either.
  expect_error(none(departmentCode = "DEPT_01", startYear = 2020, endYear = 2021),
               "(from 2020 to 2021)", fixed = TRUE)
})
