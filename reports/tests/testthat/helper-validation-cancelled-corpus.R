# helper-validation-cancelled-corpus.R
#
# The corpus the Validation Report's cancelled-enrolment tests drive: the
# wire files under `tests/fixtures/dhis2-import-cancelled`, which
# `tools/generate-dhis2-import-cancelled-corpus.R` regenerates, served to the
# report's real `neoipcr::import_dhis2()` over mocked HTTP, and the drive of
# the Validation Report's own chunks over that import.
#
# The corpus answers the import's requests for two departments with clean
# stays — one of them holding cancelled enrolments and two patients whose
# only enrolment is cancelled — and a third department no record touches. The
# `/me` answer and the metadata parts are the findings corpus's, read from
# `tests/fixtures/dhis2-import-validation`: the generator of this corpus
# names the parts it reads and builds its organisation-unit answer and tracker
# bodies on them, so the two corpora present one metadata graph. Mocking
# rather than a DHIS2 instance is what lets one invented cancelled record
# stand at all, as `helper-validation-findings-corpus.R` states for its own
# corpus.
#
# The dispatcher, the metadata merge, and the region drive are that helper's:
# `new_dhis2_mock()`, `validation_metadata_response()`, and
# `validation_region()`, whose stated properties (a request matching no
# fixture aborts; a read region must emit through `cat()`) hold here too.

# One file of the cancelled corpus's own fixtures, raw JSON text, served as
# stored, never parsed here.
validation_cancelled_fixture_text <- function(name) {
  path <- report_path("tests", "fixtures", "dhis2-import-cancelled", name)
  paste(readLines(path, warn = FALSE), collapse = "\n")
}

# The mock that serves the cancelled corpus: this corpus's organisation-unit
# answer and tracker trio, the findings corpus's `/me` answer and merged
# metadata behind them. `corpus` picks the trio with the cancelled
# enrolments, which is what the report itself renders, the clean trio
# without them — the same departments before the cancellations — or the
# empty trio, whose three tracker answers hold no record at all while the
# same metadata graph stands. Every body is forced at construction, for the
# reason `new_validation_import_mock()` states.
new_validation_cancelled_mock <- function(
    corpus = c("full", "clean", "empty")) {
  suffix <- switch(match.arg(corpus), clean = ".clean", empty = ".empty", "")
  spec <- list(
    me = validation_fixture_text("me.json"),
    metadata = validation_metadata_response(),
    organisationUnits = validation_cancelled_fixture_text("organisation-units.json"),
    # A ceiling above the corpus's tracked entities, as the other corpora's
    # mocks set it.
    systemSettings = "50000",
    trackedEntities = validation_cancelled_fixture_text(
      paste0("tracker-tracked-entities", suffix, ".json")),
    enrollments = validation_cancelled_fixture_text(
      paste0("tracker-enrollments", suffix, ".json")),
    events = validation_cancelled_fixture_text(
      paste0("tracker-events", suffix, ".json")))
  spec <- lapply(spec, function(body) paste(body, collapse = "\n"))
  new_dhis2_mock(spec)
}

# The Validation Report driven over the cancelled corpus, chunk by chunk as
# `validation_findings_render()` drives the findings corpus, with six
# parameters of its own: the department filter the render's parameter would
# carry, the corpus trio to serve (the report always reads the cancelled
# enrolments, so the comparison a test wants is between the full trio and
# the clean one, or against the empty trio with no record at all), a
# validation-exception file the render's upload parameter would name, the
# `rules` parameter as a render would carry it, whether the render asks for
# the appendix of unused exceptions, and whether the exception list is to be
# applied, which an administrator can switch off. Returns the rendered listing, the
# exceptions entry, the problem details, the problems intro (whose region the
# findings drive reads only for its definitions — its text is read here), the
# cancelled-enrolments list, the text of the solution section that prints
# with the list where the problem details print none, the header's department
# line, the findings table the run itself recorded, the header's text of the
# rules applied, and — where the appendix was asked for — the appendix text.
validation_cancelled_render <- function(
    department_filter = NULL,
    corpus = c("full", "clean", "empty"),
    validation_exception_file = NULL,
    rules = NULL,
    include_unused_exceptions = FALSE,
    apply_validation_exceptions = !is.null(validation_exception_file)) {
  # The mock is built before the directory change below, for the reason the
  # findings helper states: the fixture reader resolves its paths by the
  # caller's directory.
  mock <- new_validation_cancelled_mock(match.arg(corpus))
  before <- ls(globalenv())
  old <- setwd(report_path("Validation-Report"))
  on.exit({
    setwd(old)
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  source("../common/helpers.R")
  source("../common/logging.R")
  source("../common/list-names.R")
  locale <<- "en"
  localeObj <<- list(language = "en")
  language <<- "en"
  sR <<- get_string_resources(localeObj)
  # The problem text reads this global when it names a substance; the English
  # render has no names to translate, as `read_list_names()` states.
  list_names <<- read_list_names(localeObj)
  departmentFilter <<- department_filter
  support_email_address <<- "NeoIPC-Support@charite.de"
  params <<- list(departmentFilter = department_filter,
                  dhis2Scheme = "https",
                  dhis2Hostname = "dhis2.example.org",
                  dhis2Port = NULL, dhis2Path = NULL,
                  dhis2PublicBaseUrl = "https://dhis2.example.org",
                  includeTestData = FALSE,
                  applyValidationExceptions = apply_validation_exceptions,
                  validationExceptionFile = validation_exception_file,
                  validationExceptionFileUploadedAt = NULL,
                  includeUnusedValidationExceptions = include_unused_exceptions,
                  rules = rules)
  withr::local_envvar(NEOIPC_DHIS2_SESSION_ID = "test-session")
  httr2::local_mocked_responses(mock$mock)
  src_setup <- knitr::purl("_setup.qmd", quiet = TRUE,
                           output = tempfile(fileext = ".R"))
  src_problems <- knitr::purl("_problems.qmd", quiet = TRUE,
                              output = tempfile(fileext = ".R"))
  src_content <- knitr::purl("_content.qmd", quiet = TRUE,
                             output = tempfile(fileext = ".R"))
  for (file in c("_mapping.qmd", "_problem_text.qmd")) {
    purled <- knitr::purl(file, quiet = TRUE,
                          output = tempfile(fileext = ".R"))
    eval(parse(text = paste(readLines(purled, warn = FALSE),
                            collapse = "\n")), envir = globalenv())
  }
  validation_region(src_setup, "Check the rule sentences")
  validation_region(src_setup, "Data Import")
  validation_region(src_setup, "Filter metadata to in-scope departments")
  validation_region(src_setup, "Validate")
  invisible(validation_region(src_problems, "Aggregating problems"))
  # The intro text stands first: it names the departments without a patient
  # record, which comes before the list of cancelled enrolments.
  intro <- validation_region(src_content, "Write problems intro")
  listing <- validation_region(src_problems, "Write problems")
  # The cancelled-enrolments list follows the problems and precedes their
  # explanations, as the render reads the chunks.
  cancelled <- validation_region(src_content, "Write cancelled enrolments")
  # The solution the list points at prints with the problem details where
  # those carry a solutions section, and on its own where they carry none;
  # the drive reads the two regions apart, since the test asserts on where
  # the solution appears in the report.
  details <- validation_region(src_content, "Write problem details")
  cancelled_solution <- validation_region(
    src_content, "Write the cancelled enrolment solution")
  list(
    data = data,
    # The Aggregating region defines the findings table only where the report
    # has problems, as the render's chunk does; where there are none, the
    # findings are the empty list `problems` itself.
    findings = if (exists("problem_results")) problem_results else problems,
    problems_listing = listing,
    exceptions_entry = validation_region(
      src_content, "Write the validation exceptions entry"),
    intro = intro,
    cancelled_enrolments = cancelled,
    cancelled_solution = cancelled_solution,
    header_departments = header_department_text(header_departments),
    problem_details = details,
    # The header's line naming the rules applied, read from the global the
    # Validate region assigns, so a test can pin what the header claims where
    # only some rules were asked for.
    rules_text = if (exists("rules_applied_text")) rules_applied_text else NULL,
    # The two address components the list's links carry, read back from the
    # run, so a test can compare a whole line without second-guessing them.
    link_base = if (exists("tracker_capture_base")) tracker_capture_base else NULL,
    program_id = if (exists("NeoIPC_ProgramId")) NeoIPC_ProgramId else NULL,
    # The appendix prints only where the render asked for it, so the region
    # is read only then.
    unused_exceptions = if (include_unused_exceptions) {
      validation_region(src_content, "Write the unused validation exceptions")
    } else {
      NULL
    })
}
