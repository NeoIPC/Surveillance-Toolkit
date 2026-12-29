#!/usr/bin/env Rscript
# generate-dhis2-import-validation-corpus.R
#
# Regenerates the DHIS2 wire corpus under
# reports/tests/fixtures/dhis2-import-validation, which
# reports/tests/testthat/helper-validation-findings-corpus.R serves over
# mocked HTTP to the Validation Report's real import. The corpus answers the
# import's requests for one network, four departments, and a tracker cohort
# that invents one stay per validation rule whose trigger is a form record, so
# the Validation Report's own chunks flag each rule on rendered data without a
# DHIS2 instance. Three sources make the files:
#   1. Eight parts are the engine's own testthat fixtures at the pinned
#      commit, renamed and written the way
#      reports/tests/tools/generate-dhis2-import-corpus.R copies them: the
#      system info, the program with its admission and surgery stages, the
#      metadata organisation units, the surveillance-end stage, the patient
#      eligibility attributes, the reconciliation and NEC/HAP stages, and the
#      antimicrobial option sets.
#   2. The stage parts are then completed from this repository's production
#      form metadata under metadata/common: every production data element of
#      the stage's form that a copied part lacks is appended with its
#      production id, code, value type, display names, and option-set code. The
#      engine derives a form column from the element's code, so a rule whose
#      column the copied stages would not produce has it here instead of
#      skipping, which the Validation Report's rule pass refuses to accept.
#   3. The /me answer, the /organisationUnits answer, and the three tracker
#      bodies are built here. The /me and organisation-unit answers follow the
#      shapes generate-dhis2-import-corpus.R documents — one capture root above
#      every department, the departments hanging from it through their hospital
#      and country — with a fourth department `DEPT_04` for the rule cohort.
#      The cohort holds four healthy stays over the first three departments,
#      as that generator's cohort does, plus one stay per rule of the rule
#      test over `DEPT_04`, each rule's other record clean so the finding
#      names its one rule; the one cohort entry holding two stays is rule
#      47's patient, whose second stay's admission form is the record. Every
#      patient is 1200 g at 30+0 (210 days) to pass the eligibility filter
#      without bypassing it, the one exception being
#      rule 73's patient, which carries no birth weight because the rule reads
#      exactly that absence. The helper's header documents the wire properties
#      these bodies hold.
#
# Run from anywhere; it locates this report tree relative to itself and the
# production metadata from that tree:
#   NEOIPC_SRC=<neoipcr checkout> Rscript --vanilla \
#     reports/tests/tools/generate-dhis2-import-validation-corpus.R
#
# It needs a checkout of neoipcr sitting exactly at the commit
# reports/tests/fixtures/neoipcr-commit names, with a clean tree, which the
# guard below requires, for the same reason the import corpus generator gives:
# the eight copies must be the bytes the commit carries. There is no default
# for NEOIPC_SRC: it would name a path that does not exist outside one machine.
# The generator reads the checkout's fixture files and this repository's
# metadata only, installs nothing and changes nothing else.
#
# Author: NeoIPC

this_file <- normalizePath(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1]))
tool_dir <- dirname(this_file)
test_dir <- dirname(tool_dir)
fix_dir <- file.path(test_dir, "fixtures", "dhis2-import-validation")
prod_dir <- normalizePath(file.path(test_dir, "..", "..", "metadata", "common"))

neoipcr_src <- Sys.getenv("NEOIPC_SRC")
if (!nzchar(neoipcr_src) || !dir.exists(file.path(neoipcr_src, "R"))) {
  rlang::abort(paste0("set NEOIPC_SRC to a neoipcr checkout with an R/ ",
                      "directory, checked out at the commit ",
                      "reports/tests/fixtures/neoipcr-commit names."),
               class = "reports_fixture_commit")
}
source(file.path(tool_dir, "fixture-commit-check.R"))
require_fixture_commit(neoipcr_src,
                       file.path(test_dir, "fixtures", "neoipcr-commit"),
                       "reports/tests/fixtures")

if (!dir.exists(fix_dir)) dir.create(fix_dir, recursive = TRUE)

# The two writers and the engine-fixture copy are generate-dhis2-import-
# corpus.R's, kept byte-identical in behaviour: one LF-newline UTF-8 text with
# a final line feed, written over a binary connection so nothing translates
# newlines on Windows.
write_text_lf <- function(text, name) {
  con <- file(file.path(fix_dir, name), open = "wb")
  on.exit(close(con))
  writeBin(charToRaw(paste0(text, "\n")), con)
  cat(sprintf("wrote %s (%d bytes)\n", name, length(charToRaw(text)) + 1L))
}

copy_engine_fixture <- function(from, to) {
  path <- file.path(neoipcr_src, "tests", "testthat", "fixtures", from)
  if (!file.exists(path)) {
    rlang::abort(paste0("the checkout at the pinned commit carries no ",
                        path, "."), class = "reports_fixture_commit")
  }
  txt <- paste(readLines(path, warn = FALSE, encoding = "UTF-8"),
               collapse = "\n")
  write_text_lf(gsub("\r", "", txt, fixed = TRUE), to)
}

copy_engine_fixture("system.json", "metadata-system.json")
copy_engine_fixture("program.json", "metadata-program.json")
copy_engine_fixture("org-units.json", "metadata-org-units.json")
copy_engine_fixture("program-stage-surveillance-end.json",
                    "metadata-stage-surveillance-end.json")
copy_engine_fixture("patient-eligibility-attributes.json",
                    "metadata-patient-eligibility.json")
copy_engine_fixture("program-stages-reconciliation.json",
                    "metadata-stages-reconciliation.json")
copy_engine_fixture("program-stages-nec-hap.json",
                    "metadata-stages-nec-hap.json")
copy_engine_fixture("antimicrobials.json", "metadata-antimicrobials.json")

# The copied organisation-unit part groups its units; the two countries
# stand under codes `DE` and `CH`. The paths and parent links of the units
# built below, and the World Bank group set the test mock serves, must name
# them by the ids that part carries, so those ids are resolved by code
# rather than written out.
ou_part <- jsonlite::fromJSON(
  file.path(fix_dir, "metadata-org-units.json"), simplifyVector = FALSE)
group_units <- unlist(lapply(ou_part$organisationUnitGroups,
                             function(g) g$organisationUnits),
                      recursive = FALSE)
country_id_by_code <- stats::setNames(
  vapply(group_units, function(u) u$id, ""),
  vapply(group_units, function(u) if (is.null(u$code)) NA_character_ else u$code, ""))
OU_DE <- unname(country_id_by_code[["DE"]])
OU_CH <- unname(country_id_by_code[["CH"]])

# The production form metadata: this repository's normative stage and element
# definitions, read to complete the copied stages. The element's own id, code,
# value type, and option set are what the engine's import keys its form
# columns on, so the completed stages answer as an instance running this
# repository's metadata would.
prod_csv <- function(name) {
  read.csv(file.path(prod_dir, name), stringsAsFactors = FALSE,
           encoding = "UTF-8", check.names = FALSE)
}
de_csv <- prod_csv("dataElements.csv")
ps_csv <- prod_csv("programStages.csv")
psde_csv <- prod_csv("programStageDataElements.csv")
os_csv <- prod_csv("optionSets.csv")
opt_csv <- prod_csv("options.csv")
os_code_by_id <- stats::setNames(os_csv$code, os_csv$id)
stage_code_by_id <- stats::setNames(ps_csv$code, ps_csv$id)
stage_of_de <- stage_code_by_id[match(psde_csv$programStage, ps_csv$id)]
# Which production stage each element belongs to, by element code. A copied
# stage joins its production stage through the elements it already carries:
# every copied stage holds at least one element, and no production element
# stands on two stages of the same program, so the join names one stage.
de_stage_by_code <- stats::setNames(stage_of_de, de_csv$code[match(psde_csv$dataElement, de_csv$id)])
de_row_by_code <- de_csv[match(names(de_stage_by_code), de_csv$code), ]

# The wire data element for a production row, in the shape the engine's stage
# metadata carries: display names from the production definition, and the
# option set referenced by code, which is what the engine reads it by.
mk_prod_de <- function(row) {
  form <- if (nzchar(row$formName)) row$formName else row$name
  de <- list(
    id = row$id, code = row$code, valueType = row$valueType,
    displayName = row$name, displayShortName = row$shortName,
    displayFormName = form)
  os <- match(row$optionSet, os_csv$id)
  if (!is.na(os) && nzchar(os_csv$code[os]))
    de$optionSet <- list(code = os_csv$code[os])
  list(dataElement = de)
}

complete_stage <- function(stage) {
  codes <- vapply(stage$programStageDataElements,
                  function(x) x$dataElement$code, character(1))
  stages_of_own <- de_stage_by_code[codes]
  stages_of_own <- stages_of_own[!is.na(stages_of_own)]
  if (!length(stages_of_own)) {
    rlang::abort(paste0("the copied stage ", stage$id, " carries no element ",
                        "this repository's production metadata knows."),
                 class = "reports_corpus_metadata")
  }
  stage_code <- names(sort(table(stages_of_own), decreasing = TRUE)[1])
  # A copy that carries no code of its own takes its production stage's, so
  # that the served metadata addresses every stage by code and the import
  # reads the code the way it reads the reconciliation part's two coded
  # stages, instead of falling back to the English name.
  if (is.null(stage$code)) stage$code <- stage_code
  want <- de_row_by_code[!is.na(de_row_by_code$code) &
                           de_stage_by_code[de_row_by_code$code] == stage_code &
                           !(de_row_by_code$code %in% codes), ]
  # Codes the copy carries keep the copy's ids: two data elements of one code
  # on one stage would collapse into one form column of two sources, and the
  # engine pins the pivot on declared codes.
  stage$programStageDataElements <- c(
    stage$programStageDataElements,
    lapply(seq_len(nrow(want)), function(i) mk_prod_de(want[i, ])))
  stage
}

# The metadata document the helper assembles into the /api/metadata answer:
# one document over the corpus's parts, each stage completed. The parts are
# written as the copied files are read — the program part keeps its program,
# the stage parts keep their stage lists — so the helper merges them the way
# the import corpus's helper merges its parts, with nothing added at read
# time. The stage parts' own `options` arrays stay out of that merge as they
# do there; the antimicrobials part's options are the coded rows the response
# carries, which is what lets an unknown antimicrobial substance stand out as
# unknown.
prog_doc <- jsonlite::fromJSON(file.path(fix_dir, "metadata-program.json"),
                               simplifyVector = FALSE)
prog <- prog_doc$programs[[1]]
# The engine fixture's sex attribute carries its option set by id only, with no
# code. The import reads options by the code it finds on the attribute after
# hoisting optionSet.code, so the id-only copy is completed here with the code
# from the production option-set definitions.
prog$programTrackedEntityAttributes <- lapply(
  prog$programTrackedEntityAttributes, function(tea) {
    te <- tea$trackedEntityAttribute
    if (!is.null(te$optionSet) && is.null(te$optionSet$code) &&
        !is.null(te$optionSet$id)) {
      code <- os_code_by_id[[te$optionSet$id]]
      if (!is.null(code) && nzchar(code)) {
        te$optionSet$code <- code
        tea$trackedEntityAttribute <- te
      }
    }
    tea
  })
prog$programStages <- lapply(prog$programStages, complete_stage)
# The surveillance-end part carries one stage object, the reconciliation and
# NEC/HAP parts a `programStages` list — the shapes the import corpus's helper
# reads them in — so each part is completed in its own shape.
stage_parts <- c("metadata-stage-surveillance-end.json",
                 "metadata-stages-reconciliation.json",
                 "metadata-stages-nec-hap.json")
completed_parts <- list()
for (part in stage_parts) {
  doc <- jsonlite::fromJSON(file.path(fix_dir, part), simplifyVector = FALSE)
  if (identical(part, "metadata-stage-surveillance-end.json"))
    doc <- complete_stage(doc)
  else
    doc$programStages <- lapply(doc$programStages, complete_stage)
  completed_parts[[part]] <- doc
  write_text_lf(jsonlite::toJSON(doc, auto_unbox = TRUE, null = "null",
                                 pretty = TRUE), part)
}
prog_doc$programs <- list(prog)
write_text_lf(jsonlite::toJSON(
  prog_doc, auto_unbox = TRUE, null = "null", pretty = TRUE),
  "metadata-program.json")

# The data element every tracker body below names, by code, over the completed
# metadata: the copied stages' ids where a copy carries the element, the
# production id where it was appended.
all_stages <- c(prog$programStages, unlist(lapply(stage_parts, function(part)
  if (identical(part, "metadata-stage-surveillance-end.json"))
    list(completed_parts[[part]])
  else completed_parts[[part]]$programStages), recursive = FALSE))
de_id <- function(code) {
  for (st in all_stages)
    for (psde in st$programStageDataElements)
      if (identical(psde$dataElement$code, code)) return(psde$dataElement$id)
  rlang::abort(paste0("no stage carries ", code, "."),
               class = "reports_corpus_metadata")
}
stage_id_by_code <- function(code) {
  for (st in all_stages)
    if (identical(st$code, code)) return(st$id)
  rlang::abort(paste0("no stage has code ", code, "."),
               class = "reports_corpus_metadata")
}
de_codes <- c("NEOIPC_ADMISSION_DOL", "NEOIPC_ADMISSION_TYPE",
               "NEOIPC_BSI_DOL", "NEOIPC_BSI_LOS",
               "NEOIPC_BSI_PATHOGEN_1",
               "NEOIPC_BSI_PATHOGEN_1_NAME", "NEOIPC_BSI_DEV_ASS",
               "NEOIPC_BSI_NO_POS_CULTURE", "NEOIPC_BSI_AB_TREATMENT",
               "NEOIPC_BSI_TEMPERATURE",
               "NEOIPC_NEC_DOL", "NEOIPC_NEC_LOS",
               "NEOIPC_NEC_SECONDARY_BSI",
               "NEOIPC_NEC_ABDOMINAL_DISTENSION",
               "NEOIPC_NEC_PNEUMATOSIS_INTESTINALIS_IMG",
               "NEOIPC_NEC_SEC_BSI_PATHOGEN_1",
               "NEOIPC_HAP_DOL", "NEOIPC_HAP_LOS",
               "NEOIPC_HAP_DEVICE_ASSOCIATION",
               "NEOIPC_HAP_SECONDARY_BSI",
               "NEOIPC_HAP_MICROBIOLOGICAL_TEST_RESULT",
               "NEOIPC_SURGERY_MAIN_PROCEDURE_CODE",
              "NEOIPC_SURGERY_PROCEDURE_DESCRIPTION",
              "NEOIPC_SURGERY_ASA_SCORE", "NEOIPC_SURGERY_WOUND_CLASS",
              "NEOIPC_SURGERY_DURATION",
              "NEOIPC_SURGERY_ENDOSCOPIC_PROCEDURE",
              "NEOIPC_SURGERY_IMPLANT", "NEOIPC_SURGERY_PRIMARY_CLOSURE",
              "NEOIPC_SURGERY_REVISION_PROCEDURE",
              "NEOIPC_SURVEILLANCE_END_REASON",
              "NEOIPC_SURVEILLANCE_END_PATIENT_DAYS",
              "NEOIPC_SURVEILLANCE_END_CVC_DAYS",
              "NEOIPC_SURVEILLANCE_END_PVC_DAYS",
              "NEOIPC_SURVEILLANCE_END_INV_DAYS",
              "NEOIPC_SURVEILLANCE_END_NIV_DAYS",
              "NEOIPC_SURVEILLANCE_END_AB_DAYS",
              "NEOIPC_SURVEILLANCE_END_AB_SUBST_01",
              "NEOIPC_SURVEILLANCE_END_AB_SUBST_01_DAYS",
              "NEOIPC_SURVEILLANCE_END_AB_SUBST_02",
              "NEOIPC_SURVEILLANCE_END_AB_SUBST_02_DAYS",
              "NEOIPC_SURVEILLANCE_END_HUMAN_MILK_DAYS",
              "NEOIPC_SURVEILLANCE_END_KANGAROO_CARE_DAYS",
              "NEOIPC_SURVEILLANCE_END_PROBIOTIC_DAYS")
DE <- stats::setNames(vapply(de_codes, de_id, character(1)), de_codes)

# Form values addressed by element code, named by the element id on the way
# into the event body. A later value of one code — a stay's `end_extra` over
# the clean stay builder's default — replaces the earlier one: one data value
# per element on the wire.
vals <- function(values) {
  values <- values[!duplicated(names(values), fromLast = TRUE)]
  stats::setNames(as.list(values), DE[names(values)])
}

# The capture root and the reading account: generate-dhis2-import-corpus.R's
# construction, kept as it builds it. The account captures at the network above
# every department, which is what lets one corpus span departments in two
# countries; the departments' paths hang from that root.
OU_NETWORK <- "OU_NETWORK"
me <- jsonlite::fromJSON(
  file.path(neoipcr_src, "tests", "testthat", "fixtures", "me-nested.json"),
  simplifyVector = FALSE)
capture_root <- list(id = OU_NETWORK, name = "NeoIPC",
                     path = paste0("/", OU_NETWORK))
for (unit_list in c("organisationUnits", "dataViewOrganisationUnits",
                    "teiSearchOrganisationUnits"))
  me[[unit_list]] <- list(capture_root)
write_text_lf(as.character(
  jsonlite::toJSON(me, auto_unbox = TRUE, null = "null")), "me.json")

# The /organisationUnits answer, the import corpus generator's construction
# with the rule cohort's fourth department added under the first hospital: the
# departments the tracker bodies name, each with its full path and parents.
ou <- function(id, code, name, parent, path = NULL, opening_date = NULL) {
  unit <- list(
    id = id, code = code,
    displayName = name, displayShortName = name,
    displayDescription = paste("NeoIPC test unit", code))
  if (!is.null(opening_date)) unit$openingDate <- opening_date
  if (!is.null(path)) unit$path <- path
  c(unit, list(comment = "test unit", parent = parent))
}
hosp <- function(id, code, name, country) ou(id, code, name, list(id = country))
dept <- function(id, code, name, h, country)
  ou(id, code, name, h, opening_date = "2020-01-01T00:00:00.000",
     path = paste0("/", OU_NETWORK, "/", country, "/", h$id, "/", id))
hosp_1 <- hosp("OU_HOSP_1", "HOSP_01", "Hospital 1", OU_DE)
hosp_2 <- hosp("OU_HOSP_2", "HOSP_02", "Hospital 2", OU_CH)
write_text_lf(jsonlite::toJSON(list(organisationUnits = list(
  dept("OU_DEPT_1", "DEPT_01", "Department 1", hosp_1, OU_DE),
  dept("OU_DEPT_2", "DEPT_02", "Department 2", hosp_1, OU_DE),
  dept("OU_DEPT_3", "DEPT_03", "Department 3", hosp_2, OU_CH),
  dept("OU_DEPT_4", "DEPT_04", "Department 4", hosp_1, OU_DE))),
  auto_unbox = TRUE, null = "null", pretty = TRUE),
  "organisation-units.json")

# The tracker cohort. The stage and attribute ids are the copied fixtures' —
# the admission stage and the tracked entity attributes stand where the import
# corpus generator names them — and the form element ids resolve through the
# completed metadata above, so the bodies address the metadata the report
# reads without naming an object it does not carry.
STG_ADM <- "YGowWPumDia"; STG_END <- "DDLi3OGC5Yh"
TEA <- c(id = "yQwpowV0o08", sex = "E5OMg8BC8be", siblings = "RWgBBhSiu5U",
         bw = "ZbL9VmLRB6D", ga = "qLGOhTzMVyY", gd = "Qyu9KOWyazL")
iso <- function(d, hour = 12) format(
  as.POSIXct(paste(d, sprintf("%02d:00:00", hour)), tz = "UTC"),
  "%Y-%m-%dT%H:%M:%S.000")

tes <- list(); enrs <- list(); evs <- list()
n_te <- 0L; n_enr <- 0L; n_evt <- 0L

add_patient <- function(dept, sex = NULL, bw = "1200", ga = "30+0", gd = "210") {
  n_te <<- n_te + 1L
  # The sex option set carries the codes `f`, `m`, and `u`; the import reads
  # a coded attribute's value against those codes, so an invented patient
  # must carry one of them to survive the conversion at all.
  if (is.null(sex)) sex <- if (n_te %% 2 == 0L) "m" else "f"
  te <- paste0("TEV_", sprintf("%03d", n_te))
  attrs <- list(
    list(attribute = TEA[["id"]], value = paste0("PAT_VR", sprintf("%03d", n_te))),
    list(attribute = TEA[["sex"]], value = sex),
    list(attribute = TEA[["siblings"]], value = "1"))
  if (!is.null(bw)) attrs <- c(attrs, list(list(attribute = TEA[["bw"]], value = bw)))
  if (!is.null(ga)) attrs <- c(attrs, list(list(attribute = TEA[["ga"]], value = ga)))
  if (!is.null(gd)) attrs <- c(attrs, list(list(attribute = TEA[["gd"]], value = gd)))
  tes[[length(tes) + 1L]] <<- list(
    trackedEntity = te, orgUnit = dept, inactive = FALSE,
    potentialDuplicate = FALSE, attributes = attrs)
  te
}

add_enrollment <- function(te, dept, enrolled_at, status = "COMPLETED") {
  n_enr <<- n_enr + 1L
  enr <- paste0("ENV_", sprintf("%03d", n_enr))
  enrs[[length(enrs) + 1L]] <<- list(
    enrollment = enr, trackedEntity = te,
    enrolledAt = format(enrolled_at, "%Y-%m-%dT12:00:00.000"),
    followUp = FALSE, orgUnit = dept, status = status)
  enr
}

add_event <- function(enr, te, stage, dept, at, values,
                      status = "COMPLETED") {
  n_evt <<- n_evt + 1L
  evs[[length(evs) + 1L]] <<- list(
    event = paste0("EVV_", sprintf("%03d", n_evt)), programStage = stage,
    enrollment = enr, trackedEntity = te, occurredAt = iso(at),
    followup = FALSE, orgUnit = dept, status = status,
    dataValues = lapply(names(values), function(de)
      list(dataElement = de, value = values[[de]])))
  invisible(NULL)
}

# A stay as clean as the import corpus's completed stays: admitted from the
# delivery room on day of life 1, an admission form of day and type, and a
# surveillance-end form whose stored days stand on the stay it describes, the
# end event falling on the admission date plus the patient days minus one as
# doc/protocol/NeoIPC-Core-Protocol.adoc counts patient days under
# [[dd-patient-days]].
add_stay <- function(dept, adm_date, stay_days, cvc = 0L, hm = 0L, kc = 0L,
                     enr_status = "COMPLETED", bw = "1200", ga = "30+0",
                     end_extra = character(0), te = NULL,
                     adm_type = "1", adm_dol = "1",
                     end_without = character(0)) {
  # A caller building a second stay of one patient passes its tracked entity;
  # the birth weight and gestational age then stand on the patient already.
  if (is.null(te)) te <- add_patient(dept, bw = bw, ga = ga)
  enr <- add_enrollment(te, dept, adm_date, status = enr_status)
  add_event(enr, te, STG_ADM, dept, adm_date, vals(c(
    NEOIPC_ADMISSION_DOL = adm_dol,
    NEOIPC_ADMISSION_TYPE = adm_type)))
  # A code in end_without drops that element from the form entirely. The
  # engine's pivot reads a form that omits an element the other
  # surveillance-end forms carry as a missing value, which is the blank on a
  # completed form that rule 74 reads.
  end_values <- c(
    NEOIPC_SURVEILLANCE_END_REASON = "1",
    NEOIPC_SURVEILLANCE_END_PATIENT_DAYS = as.character(stay_days),
    NEOIPC_SURVEILLANCE_END_CVC_DAYS = as.character(cvc),
    NEOIPC_SURVEILLANCE_END_PVC_DAYS = "0",
    NEOIPC_SURVEILLANCE_END_INV_DAYS = "0",
    NEOIPC_SURVEILLANCE_END_NIV_DAYS = "0",
    NEOIPC_SURVEILLANCE_END_AB_DAYS = "0",
    NEOIPC_SURVEILLANCE_END_HUMAN_MILK_DAYS = as.character(hm),
    NEOIPC_SURVEILLANCE_END_KANGAROO_CARE_DAYS = as.character(kc),
    NEOIPC_SURVEILLANCE_END_PROBIOTIC_DAYS = "0",
    end_extra)
  end_values <- end_values[!names(end_values) %in% end_without]
  add_event(enr, te, STG_END, dept, adm_date + (stay_days - 1L),
            vals(end_values))
  list(te = te, enr = enr, dept = dept, adm_date = adm_date,
       stay_days = stay_days)
}

# One stay's admission event read back from the bodies just written, for the
# two rules whose trigger is an event state rather than a form value: the
# corpus edits that event in place instead of building the stay twice.
adm_event_of <- function(stay) {
  idx <- which(vapply(evs, function(e)
    identical(e$enrollment, stay$enr) && identical(e$programStage, STG_ADM),
    logical(1)))
  if (length(idx) != 1L) {
    rlang::abort("rule cohort: an admission event was not found.",
                 class = "reports_corpus_cohort")
  }
  idx
}

DEPT <- c("OU_DEPT_1", "OU_DEPT_1", "OU_DEPT_2", "OU_DEPT_3", "OU_DEPT_4")

# The four healthy stays over the first three departments, the import
# corpus's cohort without its cancelled fourth stay: they keep the report's
# denominator and listing surfaces non-empty so a rule's finding is read among
# ordinary data, and none of them is meant to raise one.
invisible(add_stay(DEPT[1], as.Date("2024-01-01"), 10L, cvc = 3L, hm = 8L))
invisible(add_stay(DEPT[1], as.Date("2024-01-03"), 8L,  hm = 2L))
invisible(add_stay(DEPT[2], as.Date("2024-01-05"), 12L, cvc = 2L, kc = 5L))
invisible(add_stay(DEPT[3], as.Date("2024-01-08"), 6L,  cvc = 1L, hm = 3L))

# The rule cohort over the fourth department, one stay per rule the corpus
# reaches. Rule 1's patient carries no enrolment at all: with a birth weight
# and a gestational age on record it cannot raise rule 57's double absence,
# so its only finding is the rule of the patient without a stay.
te1 <- add_patient(DEPT[5], bw = "900", ga = "28+0")

# Rule 3 compares the enrolment date with the admission event's. The stay
# stands on its dates; the enrolment is a day before them, so the admission
# event, the surveillance-end form, and the stored days keep the span the
# protocol counts and rule 3 stands alone on the date pair.
s3 <- add_stay(DEPT[5], as.Date("2024-02-01"), 9L)
enr_3 <- which(vapply(enrs, function(e) identical(e$enrollment, s3$enr),
                      logical(1)))
enrs[[enr_3]]$enrolledAt <- format(as.Date(s3$adm_date) - 1L,
                                   "%Y-%m-%dT12:00:00.000")

# Rule 5 reads the admission event's own completion: an enrolment completed
# over an admission event still open.
s5 <- add_stay(DEPT[5], as.Date("2024-02-05"), 9L)
evs[[adm_event_of(s5)]]$status <- "ACTIVE"

# Rule 20 keeps the infectious-agent name no option set carries: the BSI form
# whose agent slot stands at the not-listed option and whose free-text name
# holds an agent the catalogue does not know. The BSI's stored day of life is
# the admission's day 1 plus the four days between the enrolment and the
# form; its device association, compulsory on the stage, is not
# catheter-associated, so rule 50 keeps clear of the form.
s20 <- add_stay(DEPT[5], as.Date("2024-02-10"), 9L)
add_event(s20$enr, s20$te, stage_id_by_code("NEOIPC_STG_BSI"), DEPT[5],
          as.Date("2024-02-14"), vals(c(
            NEOIPC_BSI_DOL = "5",
            NEOIPC_BSI_DEV_ASS = "0",
            NEOIPC_BSI_PATHOGEN_1 = "0",
            NEOIPC_BSI_PATHOGEN_1_NAME = "Aspergillus impossibilis")))

# Rule 22 reads the ICHI code of the main procedure: a surgery form whose code
# no ICHI release holds. The surgery stage id is the engine fixture's own,
# the copy carries no code on it. Every other answer the stage marks
# compulsory in metadata/common/programStageDataElements.csv stands filled:
# the form's only defect is its code.
STG_PRO <- "BHWwaviIFvy"
s22 <- add_stay(DEPT[5], as.Date("2024-02-15"), 9L)
add_event(s22$enr, s22$te, STG_PRO, DEPT[5], as.Date("2024-02-17"), vals(c(
  NEOIPC_SURGERY_MAIN_PROCEDURE_CODE = "NOT-AN-ICHI-CODE",
  NEOIPC_SURGERY_PROCEDURE_DESCRIPTION = "Invented procedure",
  NEOIPC_SURGERY_ASA_SCORE = "2",
  NEOIPC_SURGERY_WOUND_CLASS = "1",
  NEOIPC_SURGERY_DURATION = "60",
  NEOIPC_SURGERY_ENDOSCOPIC_PROCEDURE = "false",
  NEOIPC_SURGERY_IMPLANT = "false",
  NEOIPC_SURGERY_PRIMARY_CLOSURE = "true",
  NEOIPC_SURGERY_REVISION_PROCEDURE = "false")))

# Rule 49 counts the infection of the same type that follows its previous one
# within fourteen days: two BSI forms a week apart, the second standing for
# the finding. The two days of life are the admission's day 1 plus the offset
# from the enrolment date, so neither form also raises rule 27. Both forms'
# compulsory device associations stay not catheter-associated, as on the
# rule 20 form; only the rule 50 form claims one.
s49 <- add_stay(DEPT[5], as.Date("2024-02-20"), 20L)
add_event(s49$enr, s49$te, stage_id_by_code("NEOIPC_STG_BSI"), DEPT[5],
          as.Date("2024-02-24"), vals(c(
            NEOIPC_BSI_DOL = "5",
            NEOIPC_BSI_DEV_ASS = "0",
            NEOIPC_BSI_PATHOGEN_1 = "1")))
add_event(s49$enr, s49$te, stage_id_by_code("NEOIPC_STG_BSI"), DEPT[5],
          as.Date("2024-03-02"), vals(c(
            NEOIPC_BSI_DOL = "12",
            NEOIPC_BSI_DEV_ASS = "0",
            NEOIPC_BSI_PATHOGEN_1 = "2")))

# Rule 50 checks the device association the infection form entered against the
# device days the surveillance-end form stored: a CVC-associated BSI over an
# end form that stores no CVC day. The BSI's stored day of life matches its
# date offset so rule 27 stays off.
s50 <- add_stay(DEPT[5], as.Date("2024-03-05"), 9L, cvc = 0L)
add_event(s50$enr, s50$te, stage_id_by_code("NEOIPC_STG_BSI"), DEPT[5],
          as.Date("2024-03-09"), vals(c(
            NEOIPC_BSI_DOL = "5",
            NEOIPC_BSI_DEV_ASS = "1",
            NEOIPC_BSI_PATHOGEN_1 = "1")))

# Rule 52 reads the substance slots of the surveillance-end form against the
# option set the metadata serves: a slot holds a substance without its days,
# which is the half-filled form rule 52 flags. The stored total of three
# antibiotic days over that slot's empty day count also raises rule 21 on the
# same stay; the test names this co-fire.
invisible(add_stay(DEPT[5], as.Date("2024-03-15"), 9L, end_extra = c(
  NEOIPC_SURVEILLANCE_END_AB_DAYS = "3",
  NEOIPC_SURVEILLANCE_END_AB_SUBST_01 = "ZZZ999")))

# Rule 64 compares the event's department with its stay's: an admission event
# entered under a different department than the one holding the enrolment.
te64 <- add_patient(DEPT[5])
enr64 <- add_enrollment(te64, DEPT[5], as.Date("2024-04-01"))
add_event(enr64, te64, STG_ADM, "OU_DEPT_2", as.Date("2024-04-01"), vals(c(
  NEOIPC_ADMISSION_DOL = "1",
  NEOIPC_ADMISSION_TYPE = "1")))
add_event(enr64, te64, STG_END, DEPT[5], as.Date("2024-04-09"), vals(c(
  NEOIPC_SURVEILLANCE_END_REASON = "1",
  NEOIPC_SURVEILLANCE_END_PATIENT_DAYS = "9",
  NEOIPC_SURVEILLANCE_END_CVC_DAYS = "0",
  NEOIPC_SURVEILLANCE_END_PVC_DAYS = "0",
  NEOIPC_SURVEILLANCE_END_INV_DAYS = "0",
  NEOIPC_SURVEILLANCE_END_NIV_DAYS = "0",
  NEOIPC_SURVEILLANCE_END_AB_DAYS = "0",
  NEOIPC_SURVEILLANCE_END_HUMAN_MILK_DAYS = "0",
  NEOIPC_SURVEILLANCE_END_KANGAROO_CARE_DAYS = "0",
  NEOIPC_SURVEILLANCE_END_PROBIOTIC_DAYS = "0")))

# Rule 73 reads the patient record's birth weight: a patient with a
# gestational age and no birth weight, which keeps rule 57's double absence
# off the record. The enrolment keeps rule 1 off the patient; rule 73 is a
# patient-level check and fires regardless.
te73 <- add_patient(DEPT[5], bw = NULL)
invisible(add_enrollment(te73, DEPT[5], as.Date("2024-04-01")))

# Rule 45 reads the admission form's day of life against the eligibility
# window: a transfer or readmission the day after birth or later (type 3)
# admitted on day of life 150, past the 120 the surveillance ends at. The
# stay is ineligible on this form alone, and the report's own setup imports
# with include_ineligible_patients, which is what lets the rule be reached.
invisible(add_stay(DEPT[5], as.Date("2024-05-06"), 8L,
                   adm_type = "3", adm_dol = "150"))

# Rule 46 reads that same type against its own day of life: an infant
# transferred the day after birth or later cannot be on day 1, which the
# client assigns to the other two types alone. The stay is eligible, so the
# finding stands alone.
invisible(add_stay(DEPT[5], as.Date("2024-05-14"), 8L,
                   adm_type = "3", adm_dol = "1"))

# Rule 47 compares the admission type with the patient's other stays: a
# second stay booked as a day-of-birth admission cannot be one. The first
# stay is complete and clean; the second is dated a month after the first
# one ends, so the two stays share no days and no overlapping stays of one
# patient, and no rule comparing two stays can fire beside rule 47. Its own
# day of life 1 suits type 2, so rule 46 keeps clear of it.
te47 <- add_patient(DEPT[5])
invisible(add_stay(DEPT[5], as.Date("2024-05-02"), 8L, te = te47))
invisible(add_stay(DEPT[5], as.Date("2024-06-03"), 7L, te = te47,
                   adm_type = "2"))

# Rule 51 reads every cumulative count against the patient days: a form of
# eight patient days counting twelve CVC days. All eight counts are stated,
# the other seven at zero, so the form's only defect is the CVC count.
invisible(add_stay(DEPT[5], as.Date("2024-05-08"), 8L, cvc = 12L))

# Rule 53 reads one substance entry's days against the form's own bounds:
# eight days of Amoxicillin over five antibiotic days and ten patient days.
# The entry's days stand above the total too, so rule 21's sum comparison
# stays off, and one entry alone cannot raise rules 54, 62 or 63.
invisible(add_stay(DEPT[5], as.Date("2024-05-16"), 10L, end_extra = c(
  NEOIPC_SURVEILLANCE_END_AB_DAYS = "5",
  NEOIPC_SURVEILLANCE_END_AB_SUBST_01 = "J01CA04",
  NEOIPC_SURVEILLANCE_END_AB_SUBST_01_DAYS = "8")))

# Rule 54 finds one substance in two entries whose days the analyses can
# still add up: Amoxicillin in entries 1 and 2 with 3 and 4 days, on a form
# of 7 antibiotic and 9 patient days. The sum reaches neither bound, so the
# pair is this rule's and not rule 62's or 63's, and it reaches the
# antibiotic days exactly, so rule 21 stays off.
invisible(add_stay(DEPT[5], as.Date("2024-05-20"), 9L, end_extra = c(
  NEOIPC_SURVEILLANCE_END_AB_DAYS = "7",
  NEOIPC_SURVEILLANCE_END_AB_SUBST_01 = "J01CA04",
  NEOIPC_SURVEILLANCE_END_AB_SUBST_01_DAYS = "3",
  NEOIPC_SURVEILLANCE_END_AB_SUBST_02 = "J01CA04",
  NEOIPC_SURVEILLANCE_END_AB_SUBST_02_DAYS = "4")))

# Rule 62 owns the pair whose entries exceed the antibiotic days:
# Talampicillin in entries 1 and 2 with 3 and 4 days over five antibiotic
# days, on twelve patient days that keep rule 63 off. Each entry alone stays
# within both bounds, so rule 53 keeps clear.
invisible(add_stay(DEPT[5], as.Date("2024-05-24"), 12L, end_extra = c(
  NEOIPC_SURVEILLANCE_END_AB_DAYS = "5",
  NEOIPC_SURVEILLANCE_END_AB_SUBST_01 = "J01CA15",
  NEOIPC_SURVEILLANCE_END_AB_SUBST_01_DAYS = "3",
  NEOIPC_SURVEILLANCE_END_AB_SUBST_02 = "J01CA15",
  NEOIPC_SURVEILLANCE_END_AB_SUBST_02_DAYS = "4")))

# Rule 63 reads a pair's sum against the patient days: Amoxicillin in
# entries 1 and 2 with 3 and 5 days, eight days on a stay of six, within the
# eight antibiotic days that keep rule 62 off. Those antibiotic days then
# exceed the patient days themselves, and rule 51 reports that on the same
# form: the antibiotic days cannot stay within the patient days and still
# hold the sum above them, and a blank antibiotic-days count on a completed
# form would be a rule 74 finding of its own.
invisible(add_stay(DEPT[5], as.Date("2024-05-28"), 6L, end_extra = c(
  NEOIPC_SURVEILLANCE_END_AB_DAYS = "8",
  NEOIPC_SURVEILLANCE_END_AB_SUBST_01 = "J01CA04",
  NEOIPC_SURVEILLANCE_END_AB_SUBST_01_DAYS = "3",
  NEOIPC_SURVEILLANCE_END_AB_SUBST_02 = "J01CA04",
  NEOIPC_SURVEILLANCE_END_AB_SUBST_02_DAYS = "5")))

# Rule 74 reads the completed form's blanks: a stay whose end form carries
# no probiotic-days value at all, as a form completed before it asked for
# that count left it. The other seven counts stand at zero, which is a
# stated count.
invisible(add_stay(DEPT[5], as.Date("2024-06-02"), 9L,
                   end_without = "NEOIPC_SURVEILLANCE_END_PROBIOTIC_DAYS"))

# Rule 75 reads the compulsory answers of the completed forms: a BSI form that
# holds everything the other forms of the cohort do but its device association.
# Without that answer the form also gives rule 50 nothing to compare.
s75 <- add_stay(DEPT[5], as.Date("2024-04-10"), 9L)
add_event(s75$enr, s75$te, stage_id_by_code("NEOIPC_STG_BSI"), DEPT[5],
          as.Date("2024-04-14"), vals(c(
            NEOIPC_BSI_DOL = "5",
            NEOIPC_BSI_PATHOGEN_1 = "1")))

# Rules 7 to 9 read the three infection forms' completion: one form per rule
# left open on a completed record. Each open event carries no value and is
# dated inside its stay, which holds the rules judging form values clear of
# it, while rule 12 to 14 judge only events dated outside the stay. The
# surveillance end form closes each record, which is what makes the open form
# a finding while the enrolment itself may stand completed.
s7 <- add_stay(DEPT[5], as.Date("2024-07-01"), 9L)
add_event(s7$enr, s7$te, stage_id_by_code("NEOIPC_STG_BSI"), DEPT[5],
          as.Date("2024-07-05"), vals(character(0)), status = "ACTIVE")
s8 <- add_stay(DEPT[5], as.Date("2024-07-02"), 9L)
add_event(s8$enr, s8$te, stage_id_by_code("NEOIPC_STG_NEC"), DEPT[5],
          as.Date("2024-07-06"), vals(character(0)), status = "ACTIVE")
s9 <- add_stay(DEPT[5], as.Date("2024-07-03"), 9L)
add_event(s9$enr, s9$te, stage_id_by_code("NEOIPC_STG_HAP"), DEPT[5],
          as.Date("2024-07-07"), vals(character(0)), status = "ACTIVE")

# Rules 12 to 14 read the event date against the stay's window: one completed
# form per rule dated a few days before its admission. The device associations
# stay not associated, the secondary-BSI items say No, and the pneumonia
# microbiological test says No, so the rules reading those answers keep clear
# of the date finding.
s12 <- add_stay(DEPT[5], as.Date("2024-07-01"), 9L)
add_event(s12$enr, s12$te, stage_id_by_code("NEOIPC_STG_BSI"), DEPT[5],
          as.Date("2024-06-28"), vals(c(
            NEOIPC_BSI_DEV_ASS = "0",
            NEOIPC_BSI_PATHOGEN_1 = "1")))
s13 <- add_stay(DEPT[5], as.Date("2024-07-02"), 9L)
add_event(s13$enr, s13$te, stage_id_by_code("NEOIPC_STG_NEC"), DEPT[5],
          as.Date("2024-06-29"), vals(c(
            NEOIPC_NEC_SECONDARY_BSI = "0",
            NEOIPC_NEC_ABDOMINAL_DISTENSION = "true",
            NEOIPC_NEC_PNEUMATOSIS_INTESTINALIS_IMG = "true")))
s14 <- add_stay(DEPT[5], as.Date("2024-07-03"), 9L)
add_event(s14$enr, s14$te, stage_id_by_code("NEOIPC_STG_HAP"), DEPT[5],
          as.Date("2024-06-30"), vals(c(
            NEOIPC_HAP_DEVICE_ASSOCIATION = "0",
            NEOIPC_HAP_SECONDARY_BSI = "0",
            NEOIPC_HAP_MICROBIOLOGICAL_TEST_RESULT = "0")))

# Rules 27 to 38 compare each infection form's stored days with the days the
# dates give, and rules 29, 30, 33, 34, 37, and 38 read the days the dates
# give instead of the stored ones; the records here stand in the registry's
# order. The comparison rules come in pairs per form, 27 with 28, 31 with 32,
# and 35 with 36: the wrong day is four days off, five for rule 36, and the
# form's other stored day is what the dates give, so the pair's other rule
# stays off; the day of life the dates give then reads 7 or 8, past every
# early-onset bound. The early-onset records carry the two derived
# days, so the comparison family stands off, and an open event whose stored
# day is right gives the completeness rules nothing. Rules 29, 33, and 37 take
# a delivery-room admission whose infection falls on day of life 3, the
# infection of the first three days these rules attribute to the beginning of
# life rather than to the hospital; rules 30, 34, and 38 take a stay whose
# admission is a transfer on day of life 10, so the infection on the stay's
# second day is one of the first days of this stay while the infant's own day
# of life is 11, above rules 29, 33, and 37's bound.
s27 <- add_stay(DEPT[5], as.Date("2024-07-05"), 9L)
add_event(s27$enr, s27$te, stage_id_by_code("NEOIPC_STG_BSI"), DEPT[5],
          as.Date("2024-07-11"), vals(c(
            NEOIPC_BSI_DOL = "3",
            NEOIPC_BSI_LOS = "6",
            NEOIPC_BSI_DEV_ASS = "0",
            NEOIPC_BSI_PATHOGEN_1 = "1")))
s28 <- add_stay(DEPT[5], as.Date("2024-07-10"), 9L)
add_event(s28$enr, s28$te, stage_id_by_code("NEOIPC_STG_BSI"), DEPT[5],
          as.Date("2024-07-16"), vals(c(
            NEOIPC_BSI_DOL = "7",
            NEOIPC_BSI_LOS = "2",
            NEOIPC_BSI_DEV_ASS = "0",
            NEOIPC_BSI_PATHOGEN_1 = "1")))
s29 <- add_stay(DEPT[5], as.Date("2024-07-09"), 9L)
add_event(s29$enr, s29$te, stage_id_by_code("NEOIPC_STG_BSI"), DEPT[5],
          as.Date("2024-07-11"), vals(c(
            NEOIPC_BSI_DOL = "3",
            NEOIPC_BSI_LOS = "2",
            NEOIPC_BSI_DEV_ASS = "0",
            NEOIPC_BSI_PATHOGEN_1 = "1")))
s30 <- add_stay(DEPT[5], as.Date("2024-07-12"), 9L,
                adm_type = "3", adm_dol = "10")
add_event(s30$enr, s30$te, stage_id_by_code("NEOIPC_STG_BSI"), DEPT[5],
          as.Date("2024-07-13"), vals(c(
            NEOIPC_BSI_DOL = "11",
            NEOIPC_BSI_LOS = "1",
            NEOIPC_BSI_DEV_ASS = "0",
            NEOIPC_BSI_PATHOGEN_1 = "1")))
s31 <- add_stay(DEPT[5], as.Date("2024-07-05"), 9L)
add_event(s31$enr, s31$te, stage_id_by_code("NEOIPC_STG_HAP"), DEPT[5],
          as.Date("2024-07-11"), vals(c(
            NEOIPC_HAP_DOL = "3",
            NEOIPC_HAP_LOS = "6",
            NEOIPC_HAP_DEVICE_ASSOCIATION = "0",
            NEOIPC_HAP_SECONDARY_BSI = "0",
            NEOIPC_HAP_MICROBIOLOGICAL_TEST_RESULT = "0")))
s32 <- add_stay(DEPT[5], as.Date("2024-07-11"), 9L)
add_event(s32$enr, s32$te, stage_id_by_code("NEOIPC_STG_HAP"), DEPT[5],
          as.Date("2024-07-17"), vals(c(
            NEOIPC_HAP_DOL = "7",
            NEOIPC_HAP_LOS = "2",
            NEOIPC_HAP_DEVICE_ASSOCIATION = "0",
            NEOIPC_HAP_SECONDARY_BSI = "0",
            NEOIPC_HAP_MICROBIOLOGICAL_TEST_RESULT = "0")))
s33 <- add_stay(DEPT[5], as.Date("2024-07-09"), 9L)
add_event(s33$enr, s33$te, stage_id_by_code("NEOIPC_STG_HAP"), DEPT[5],
          as.Date("2024-07-11"), vals(c(
            NEOIPC_HAP_DOL = "3",
            NEOIPC_HAP_LOS = "2",
            NEOIPC_HAP_DEVICE_ASSOCIATION = "0",
            NEOIPC_HAP_SECONDARY_BSI = "0",
            NEOIPC_HAP_MICROBIOLOGICAL_TEST_RESULT = "0")))
s34 <- add_stay(DEPT[5], as.Date("2024-07-12"), 9L,
                adm_type = "3", adm_dol = "10")
add_event(s34$enr, s34$te, stage_id_by_code("NEOIPC_STG_HAP"), DEPT[5],
          as.Date("2024-07-13"), vals(c(
            NEOIPC_HAP_DOL = "11",
            NEOIPC_HAP_LOS = "1",
            NEOIPC_HAP_DEVICE_ASSOCIATION = "0",
            NEOIPC_HAP_SECONDARY_BSI = "0",
            NEOIPC_HAP_MICROBIOLOGICAL_TEST_RESULT = "0")))
s35 <- add_stay(DEPT[5], as.Date("2024-07-05"), 9L)
add_event(s35$enr, s35$te, stage_id_by_code("NEOIPC_STG_NEC"), DEPT[5],
          as.Date("2024-07-11"), vals(c(
            NEOIPC_NEC_DOL = "3",
            NEOIPC_NEC_LOS = "6",
            NEOIPC_NEC_SECONDARY_BSI = "0",
            NEOIPC_NEC_ABDOMINAL_DISTENSION = "true",
            NEOIPC_NEC_PNEUMATOSIS_INTESTINALIS_IMG = "true")))
s36 <- add_stay(DEPT[5], as.Date("2024-07-06"), 9L)
add_event(s36$enr, s36$te, stage_id_by_code("NEOIPC_STG_NEC"), DEPT[5],
          as.Date("2024-07-13"), vals(c(
            NEOIPC_NEC_DOL = "8",
            NEOIPC_NEC_LOS = "2",
            NEOIPC_NEC_SECONDARY_BSI = "0",
            NEOIPC_NEC_ABDOMINAL_DISTENSION = "true",
            NEOIPC_NEC_PNEUMATOSIS_INTESTINALIS_IMG = "true")))
s37 <- add_stay(DEPT[5], as.Date("2024-07-09"), 9L)
add_event(s37$enr, s37$te, stage_id_by_code("NEOIPC_STG_NEC"), DEPT[5],
          as.Date("2024-07-11"), vals(c(
            NEOIPC_NEC_DOL = "3",
            NEOIPC_NEC_LOS = "2",
            NEOIPC_NEC_SECONDARY_BSI = "0",
            NEOIPC_NEC_ABDOMINAL_DISTENSION = "true",
            NEOIPC_NEC_PNEUMATOSIS_INTESTINALIS_IMG = "true")))
s38 <- add_stay(DEPT[5], as.Date("2024-07-12"), 9L,
                adm_type = "3", adm_dol = "10")
add_event(s38$enr, s38$te, stage_id_by_code("NEOIPC_STG_NEC"), DEPT[5],
          as.Date("2024-07-13"), vals(c(
            NEOIPC_NEC_DOL = "11",
            NEOIPC_NEC_LOS = "1",
            NEOIPC_NEC_SECONDARY_BSI = "0",
            NEOIPC_NEC_ABDOMINAL_DISTENSION = "true",
            NEOIPC_NEC_PNEUMATOSIS_INTESTINALIS_IMG = "true")))

# Rule 60 holds the completed NEC form to its definitions: no radiological
# sign, no clinical sign, no surgical finding, which meets neither the
# symptom-based definition nor the surgical one. The other completed NEC
# forms of this cohort carry their findings, which gives the rule's reading
# the finding columns of the NEC form.
s60 <- add_stay(DEPT[5], as.Date("2024-07-06"), 9L)
add_event(s60$enr, s60$te, stage_id_by_code("NEOIPC_STG_NEC"), DEPT[5],
          as.Date("2024-07-10"), vals(c(
            NEOIPC_NEC_DOL = "5",
            NEOIPC_NEC_LOS = "4",
            NEOIPC_NEC_SECONDARY_BSI = "0")))

# Rule 55 reads the secondary-BSI item against the infectious agents recorded
# under it: a NEC form that says No and still carries a secondary bloodstream
# infection agent, and a pneumonia form that says Yes and carries none. The
# item's options are 1 Yes, 0 No, and minus 1 no follow-up; an agent stored
# under the No is what a completed form shows the team, since the client
# clears such a field only once the form is reopened for editing.
s55 <- add_stay(DEPT[5], as.Date("2024-07-13"), 9L)
add_event(s55$enr, s55$te, stage_id_by_code("NEOIPC_STG_NEC"), DEPT[5],
          as.Date("2024-07-19"), vals(c(
            NEOIPC_NEC_DOL = "7",
            NEOIPC_NEC_LOS = "6",
            NEOIPC_NEC_SECONDARY_BSI = "0",
            NEOIPC_NEC_ABDOMINAL_DISTENSION = "true",
            NEOIPC_NEC_PNEUMATOSIS_INTESTINALIS_IMG = "true",
            NEOIPC_NEC_SEC_BSI_PATHOGEN_1 = "1")))
s55b <- add_stay(DEPT[5], as.Date("2024-07-13"), 9L)
add_event(s55b$enr, s55b$te, stage_id_by_code("NEOIPC_STG_HAP"), DEPT[5],
          as.Date("2024-07-20"), vals(c(
            NEOIPC_HAP_DOL = "8",
            NEOIPC_HAP_LOS = "7",
            NEOIPC_HAP_DEVICE_ASSOCIATION = "0",
            NEOIPC_HAP_SECONDARY_BSI = "1",
            NEOIPC_HAP_MICROBIOLOGICAL_TEST_RESULT = "0")))

# Rule 59 holds the completed sepsis form without an infectious agent to the
# clinical-sepsis definition: the culture recorded negative and the antibiotic
# therapy recorded initiated, but one generalized-infection feature instead
# of the two the definition needs. The import leaves the stage COMPLETED
# although the client's completion check would refuse a culture-negative
# form whose findings miss the definition; the stored days match the dates,
# so the timing rules keep clear.
s59 <- add_stay(DEPT[5], as.Date("2024-07-09"), 9L)
add_event(s59$enr, s59$te, stage_id_by_code("NEOIPC_STG_BSI"), DEPT[5],
          as.Date("2024-07-13"), vals(c(
            NEOIPC_BSI_DOL = "5",
            NEOIPC_BSI_LOS = "4",
            NEOIPC_BSI_DEV_ASS = "0",
            NEOIPC_BSI_NO_POS_CULTURE = "true",
            NEOIPC_BSI_AB_TREATMENT = "true",
            NEOIPC_BSI_TEMPERATURE = "true")))

write_lf_json <- function(body, name) {
  write_text_lf(as.character(
    jsonlite::toJSON(body, auto_unbox = TRUE, null = "null")), name)
}
write_lf_json(list(trackedEntities = tes), "tracker-tracked-entities.json")
write_lf_json(list(enrollments = enrs), "tracker-enrollments.json")
write_lf_json(list(events = evs), "tracker-events.json")

# The option rows the import needs to convert the sex tracked entity attribute
# to a factor. The engine reads sex as a factor by joining the attribute's
# option-set code onto the option rows in the metadata response; without the
# rows the attribute stays a character and the schema check fails. The import
# corpus's helper names the option rows the antimicrobials part contributes;
# the patient option rows are this file's contribution: the sex option set from
# production, written in the shape the engine's option reader expects.
sex_rows <- opt_csv[opt_csv$optionSet == "R2yCnsqxamL", ]
sex_options <- lapply(seq_len(nrow(sex_rows)), function(i) list(
  code = sex_rows$code[i],
  displayName = sex_rows$name[i],
  displayFormName = sex_rows$name[i],
  sortOrder = sex_rows$sortOrder[i],
  optionSet = list(code = os_code_by_id[["R2yCnsqxamL"]])))
write_lf_json(list(options = sex_options), "metadata-patient-options.json")
