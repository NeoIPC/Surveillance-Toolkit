# helper-validation-findings-corpus.R
#
# The corpus the Validation Report findings tests drive: the wire files under
# `tests/fixtures/dhis2-import-validation`, which
# `tools/generate-dhis2-import-validation-corpus.R` regenerates, served to the
# report's real `neoipcr::import_dhis2()` over mocked HTTP, and the drive of
# the Validation Report's own chunks over that import.
#
# The corpus answers the import's requests for one network, four departments,
# and a tracker cohort of four healthy stays over the first three departments
# plus one stay per validation rule the corpus reaches over the fourth, each
# rule's other records clean so the finding names its one rule. The generator's
# header names its sources; the copied metadata parts are the engine fixtures
# at the pinned commit completed from `metadata/common`. Mocking rather than a
# DHIS2 instance is what lets one invented record stand per rule at all: an
# instance would refuse most of these forms, and the point is what the report
# renders over data that reaches it.
#
# The dispatcher is `new_dhis2_mock()` from `helper-dhis2-mock.R`, whose header
# states the wire properties: a request whose URL matches no fixture aborts,
# so a NULL never falls through to the network. The chunk drive follows
# `setup_chunk()` in `helper-report-render.R`, which reads one labelled chunk
# of a report's `_setup.qmd` and evaluates it as the render does; the report's
# findings surfaces stand in `_problems.qmd` and `_content.qmd` too, so this
# file's `validation_region()` reads labelled regions out of any purled report
# file and captures what the region writes.

# One corpus file's raw JSON text, served as stored, never parsed here.
validation_fixture_text <- function(name) {
  path <- report_path("tests", "fixtures", "dhis2-import-validation", name)
  paste(readLines(path, warn = FALSE), collapse = "\n")
}

# The /api/metadata response: one metadata graph over the corpus's parts, the
# merge the import corpus's helper documents — the system and program, the
# metadata organisation units, the completed stage parts, the eligibility
# attributes, the antimicrobial option sets, and the World Bank group set. The
# generator has already completed the stages from `metadata/common`, so,
# unlike the import corpus's merge, nothing is added at read time. The stage
# parts' own `options` arrays stay out of the merge; the antimicrobials part's
# options are the coded rows the response carries, which is what lets an
# unknown antimicrobial substance stand out as unknown.
validation_metadata_response <- function() {
  read_part <- function(name)
    jsonlite::fromJSON(
      report_path("tests", "fixtures", "dhis2-import-validation", name),
      simplifyVector = FALSE)
  md <- utils::modifyList(read_part("metadata-system.json"),
                          read_part("metadata-program.json"))
  md <- utils::modifyList(md, read_part("metadata-org-units.json"))
  prog <- md$programs[[1]]
  prog$programStages <- c(
    prog$programStages,
    list(read_part("metadata-stage-surveillance-end.json")),
    read_part("metadata-stages-reconciliation.json")$programStages,
    read_part("metadata-stages-nec-hap.json")$programStages)
  prog$programTrackedEntityAttributes <- c(
    prog$programTrackedEntityAttributes,
    read_part("metadata-patient-eligibility.json"))
  md$programs <- list(prog)
  am <- read_part("metadata-antimicrobials.json")
  md$options <- c(md$options, am$options)
  md$optionGroupSets <- c(md$optionGroupSets, am$optionGroupSets)
  po <- read_part("metadata-patient-options.json")
  md$options <- c(md$options, po$options)
  mk_wb <- function(code, members) list(
    code = code, displayName = code,
    organisationUnits = lapply(members, function(id) list(id = id)))
  # The group members are the two countries of the copied organisation-unit
  # part, resolved by their codes; the class a country belongs to must name
  # it by the id the served unit graph carries.
  group_units <- unlist(lapply(md$organisationUnitGroups,
                               function(g) g$organisationUnits),
                        recursive = FALSE)
  country_id_by_code <- stats::setNames(
    vapply(group_units, function(u) u$id, ""),
    vapply(group_units, function(u) u$code, ""))
  md$organisationUnitGroupSets <- list(list(
    code = "WORLD_BANK_CLASSES",
    organisationUnitGroups = list(
      mk_wb("WORLD_BANK_CLASS_L_FY_2025", character(0)),
      mk_wb("WORLD_BANK_CLASS_LM_FY_2025", character(0)),
      mk_wb("WORLD_BANK_CLASS_UM_FY_2025", character(0)),
      mk_wb("WORLD_BANK_CLASS_H_FY_2025",
            c(country_id_by_code[["DE"]], country_id_by_code[["CH"]])))))
  jsonlite::toJSON(md, auto_unbox = TRUE, null = "null")
}

# The mock that serves the findings corpus whole. Every body is forced at
# construction: a list element is a promise the dispatcher would otherwise
# force on the first request, after the render's directory change, and the
# fixture reader resolves its path by the working directory.
new_validation_import_mock <- function() {
  spec <- list(
    me = validation_fixture_text("me.json"),
    metadata = validation_metadata_response(),
    organisationUnits = validation_fixture_text("organisation-units.json"),
    # A ceiling above the corpus's tracked entities, as the import corpus's
    # mock sets it: `check_tracked_entity_limit` reads a whole number, finds
    # it unequal to the rows read, and returns without probing further.
    systemSettings = "50000",
    trackedEntities = validation_fixture_text("tracker-tracked-entities.json"),
    enrollments = validation_fixture_text("tracker-enrollments.json"),
    events = validation_fixture_text("tracker-events.json"))
  spec <- lapply(spec, function(body) paste(body, collapse = "\n"))
  new_dhis2_mock(spec)
}

# One labelled region of a purled report file, evaluated in the global
# environment as the render evaluates it, and its written text returned. The
# mechanism is `setup_chunk()`'s, from `helper-report-render.R`: purl turns
# each chunk's label into the `## ----` separator that opens its region, and a
# label that turns up other than exactly once, or opens a region without code,
# refuses loudly. Two properties of the stand-in hold where the render's own
# evaluation would differ, and the read regions hold to them: `eval(parse())`
# prints only its last visible expression while knitr prints every visible
# top-level expression, and the region text here is read by `capture.output`
# of that evaluation — so a read region must emit through `cat()`, as every
# findings surface of the Validation Report does, never rely on a printed
# value.
validation_region <- function(src, label) {
  lines <- readLines(src, warn = FALSE)
  seps <- which(startsWith(lines, "## ----"))
  starts <- which(startsWith(lines, paste0("## ----", label, "----")))
  if (length(starts) != 1L) {
    rlang::abort(c(
      paste0("`", label, "` does not open exactly one region of the purled file"),
      i = "the report file must hold the labelled chunk once, for the drive to read it."))
  }
  end <- min(c(seps[seps > starts], length(lines) + 1L)) - 1L
  body_lines <- if (end >= starts + 1L) lines[(starts + 1L):end] else character()
  body <- parse(text = paste(body_lines, collapse = "\n"))
  if (length(body) == 0L) {
    rlang::abort(c(
      paste0("the region of `", label, "` holds no code"),
      i = "an emptied chunk would leave its names unassigned; the test would fail on 'object not found'."))
  }
  paste(capture.output(eval(body, envir = globalenv())), collapse = "\n")
}

# The Validation Report's findings surfaces driven chunk by chunk over the
# corpus, as the render drives them: the string layer and the parameters
# stand in by assignment as the render harness always stands in for the
# locale chunk, the mapping and problem-text files evaluate whole as the
# render evaluates them, and the setup, problems, and content regions run
# through `validation_region()`. The whole drive stands in the report
# directory, where its chunks read their string resources by relative paths.
# Returns the rendered listing (the per-stay problem list), the problem
# details (explanations and solutions per rule), the exceptions entry, the
# findings table the run itself recorded, the skipped-rule attribute the
# Validate region read, and the addresses of the import's requests. `locale_name`
# is the locale of the render, whose texts stay English whatever it is, and
# `list_names` the names of the lists in its language.
validation_findings_render <- function(locale_name = "en", list_names = list()) {
  # The mock is built before the directory change below: the fixture reader
  # resolves `tests/fixtures` by the caller's directory, and a path built
  # inside the report directory would resolve against the wrong level.
  mock <- new_validation_import_mock()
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
  localeObj <<- list(language = "en")
  sR <<- get_string_resources(localeObj)
  list_names <<- list_names
  locale <<- locale_name
  localeObj <<- parse_locales(locale_name)[[1]]
  language <<- localeObj$language
  departmentFilter <<- NULL
  support_email_address <<- "NeoIPC-Support@charite.de"
  params <<- list(departmentFilter = NULL,
                  dhis2Scheme = "https",
                  dhis2Hostname = "dhis2.example.org",
                  dhis2Port = NULL, dhis2Path = NULL,
                  dhis2PublicBaseUrl = "https://dhis2.example.org",
                  includeTestData = FALSE,
                  applyValidationExceptions = NULL,
                  validationExceptionFile = NULL,
                  validationExceptionFileUploadedAt = NULL,
                  rules = NULL)
  # A render in production takes its credentials the same way the Partner
  # Report's test reads them: the mock answers regardless of what the request
  # carries; what the parameter pins is the path the connection options take.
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
  # The Aggregating region emits nothing of its own: it computes the
  # `problem_results` the listing and the details render from.
  invisible(validation_region(src_problems, "Aggregating problems"))
  # The intro region is driven for its definitions, not its text: it defines
  # the localized-text reader the details and solutions regions read their
  # shared introductions through.
  invisible(validation_region(src_content, "Write problems intro"))
  list(
    problems_listing = validation_region(src_problems, "Write problems"),
    exceptions_entry = validation_region(
      src_content, "Write the validation exceptions entry"),
    problem_details = validation_region(src_content, "Write problem details"),
    findings = problem_results,
    rules_skipped = attr(problems, "rules_skipped"),
    requests = mock$urls())
}
