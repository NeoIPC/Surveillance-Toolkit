#!/usr/bin/env Rscript
# generate-withheld-benchmark-fixtures.R
#
# Regenerates the base calculated datasets the withheld tests of the Partner
# Report's tables, figures, and reference comparison, and of the Reference
# Report's overview, read: a department's own calculated dataset, its
# reference, and the benchmark the engine joins from the pair — the exact
# objects a Partner Report render consumes. The tests mark these bases as
# they run, through the loader `reports/tests/testthat/helper-withheld-
# fixtures.R`, which calls the engine's own `withhold_cells()` and
# `get_benchmark_data()` at the pinned commit; no marked state is stored.
#
# Run from anywhere; it locates this report tree relative to itself:
#   NEOIPC_SRC=<neoipcr checkout> Rscript --vanilla \
#     reports/tests/tools/generate-withheld-benchmark-fixtures.R
#
# It needs a neoipcr checkout of the commit named in
# reports/tests/fixtures/neoipcr-commit, with a clean tree, which the guard it
# sources first requires; CI installs that same commit, so the bases and the
# reports-test step — which marks the bases with that installed engine — build
# against one tree. It reads neoipcr only to run its calculations, never to
# change it. The engine's own test-fixture builders (its
# tests/testthat/helper-fixtures.R) appear here alone, as producers of the
# imports the calculations consume; the reports' tests never read them. The
# generation path runs on the engine's public API alone; the
# NEOIPC_WITHHELD_PROBE diagnostic additionally reads the internal
# `get_birthweight_figure_data()`, `get_gestational_age_figure_data()`, and
# `get_infectious_agent_detections()` read-only, to report their shapes.
#
# Three families stand in the registry. `rates` is the import described below:
# its reference holds no primary sepsis at all, so the detection table's BSI
# row carries no reference figure and no blood-culture note — this family
# serves the quartile-standing cases, the figures, and every other case.
# `bsi` is the same import with the reference's primary sepsis forms left in:
# there the BSI row stands with a positive share and, as the engine computes
# one for no primary sepsis, no share tested, which is the shape the blood-
# culture note needs; it serves the blood-culture cases alone, which mark a
# Tested figure of the detection table while reading where that note prints
# (the Tested share of the pneumonia row, the interval of the BSI row's, and
# the Tested share of the SSI row).
# `rare` is `rates` with infectious agents and resistances that only one or two
# departments of the reference found: the rows that the engine leaves out and
# counts together, those whose resistance gives no number, and a resistance
# category that is withheld. No test marks it.
#
# The imports stand once per family, so a coordinate's row is the same row
# every test that names it marks: the marks are chosen per case by the tests
# and applied by the engine as each test runs. The engine refuses a mark that
# names no row of its own slot exactly as it would in a real dataset, and the
# loader checks a built benchmark — index against marks, and the marked
# figures blank — before any test reads it.
#
# Author: NeoIPC

if (!requireNamespace("jsonlite", quietly = TRUE)) {
  rlang::abort("jsonlite is required to serialize the withheld fixtures.",
               class = "neoipc_withheld_fixture_generator")
}

this_file <- normalizePath(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1]))
tool_dir <- dirname(this_file)
test_dir <- dirname(tool_dir)
reports_dir <- dirname(test_dir)
repo_dir <- dirname(reports_dir)

neoipcr_src <- Sys.getenv("NEOIPC_SRC")
if (!nzchar(neoipcr_src) || !dir.exists(file.path(neoipcr_src, "R"))) {
  rlang::abort(
    paste0("set NEOIPC_SRC to a neoipcr checkout with an R/ directory, ",
           "checked out at the commit named in ",
           "reports/tests/fixtures/neoipcr-commit."),
    class = "neoipc_withheld_fixture_generator")
}

source(file.path(tool_dir, "fixture-commit-check.R"))
fixture_commit <- require_fixture_commit(
  neoipcr_src, file.path(test_dir, "fixtures", "neoipcr-commit"),
  "reports/tests/fixtures")

setwd(neoipcr_src)
suppressMessages(pkgload::load_all(neoipcr_src, quiet = TRUE))
source(file.path(neoipcr_src, "tests", "testthat", "helper-fixtures.R"))

# ---------------------------------------------------------------------------
# The imports. `make_rates_import()` is one import carrying every form the
# Partner Report's tables read — sepsis, pneumonia, NEC, and SSI over the
# infection-type and device grids, E. coli and S. aureus findings with
# resistance answers, substance days over several ATC codes, device, human
# milk, and kangaroo days, and one procedure per department — so every fixed
# grid row and every data-driven row a mark may name stands in the same
# position in own and reference alike. The reference spreads the import over
# five departments and holds each of them three times
# (`repeat_departments()`), which is what makes its quartiles real: a row's
# quartiles stand where at least 15 departments enter it with at least the
# smallest denominator the table asks of a department
# (`.department_quartiles()` in neoipcr's R/calc-rates.R) and the tables count
# a detection once per infection, so the reference carries at least five
# infections naming each species in every department and five stays with
# device days on every end form. The own side holds the primary sepsis forms
# the reference leaves out: where a reference dataset holds none of a type,
# that row's reference figures are blank on their own, which is what the
# report prints unnoted.
#
# Every patient of both sides carries a birth weight and a gestational age:
# the case-mix figures read the patients' own values, and five patients per
# department is also the least a department enters the patients-exposed
# table's quartiles with (`get_patients_exposed_table()` in neoipcr's
# R/calc-tables.R). The weights and days spread so that the engine's own bin
# rule answers for the scale ends the figures plot
# (`get_birthweight_figure_data()` and `get_gestational_age_figure_data()` in
# the same file): the own rule floors the least value to its bin minus one bin
# and the greatest to its bin plus two, the reference instead runs half a bin
# beyond its outermost bin centres. With the
# vectors below the two sides together open the scale 500 to 1975 grammes
# and 210 to 315 days, as the tests compare them.
# ---------------------------------------------------------------------------

# Birth weight and total gestation days per department's five patients, the
# department running down and the patient across. The reference's first
# department holds the least weight and days, its last the greatest.
OWN_BW <- c(575L, 800L, 1000L, 1200L, 1425L)
OWN_GA <- c(220L, 238L, 252L, 271L, 292L)
REF_BW <- matrix(c(
  575L,  900L, 1500L, 1800L, 1925L,
  650L,  850L, 1100L, 1400L, 1700L,
  700L,  950L, 1250L, 1500L, 1800L,
  600L, 1000L, 1300L, 1600L, 1850L,
  750L, 1050L, 1350L, 1650L, 1900L), nrow = 5L, byrow = TRUE)
REF_GA <- matrix(c(
  214L, 238L, 266L, 287L, 301L,
  224L, 240L, 260L, 280L, 300L,
  231L, 245L, 266L, 287L, 308L,
  238L, 252L, 273L, 294L, 312L,
  245L, 259L, 280L, 301L, 314L), nrow = 5L, byrow = TRUE)

# The import's forms and findings. `own` keeps the primary sepsis forms;
# the reference leaves them out unless `keep_bsi` stands, and its rows
# answer the same coordinates the tests mark: the table rows are the
# engine's fixed grids, which hold a row for a type the dataset never saw.
make_forms <- function(own, keep_bsi = FALSE) {
  forms <- tibble::tibble(
    event_type_key = c("bsi", "bsi", "hap", "hap", "nec", "nec", "ssi", "ssi",
                       "bsi", "hap", "nec", "ssi", "bsi", "hap"),
    dev_ass = c("1", "0", "1", "0", "0", "0", "0", "0",
                "1", "1", "0", "0", "0", "0"),
    sec_bsi = c("0", "0", "1", "0", "1", "0", "1", "0",
                "0", "0", "1", "1", "0", "0"),
    microbiological_test_result = c(rep("1", 13L), "0"))
  if (own) {
    forms$department_key <- 1L
    return(forms)
  }
  if (!keep_bsi) forms <- forms[!forms$event_type_key == "bsi", ]
  # The infectious-agent tables count a detection once per infection
  # (`get_infectious_agent_detections()` in neoipcr's R/calc-rates.R) and no
  # NEC infection's own slot counts a primary detection at all
  # (`.infectious_agent_recording()` in the same
  # file), so a department enters a species' quartiles only with five
  # pneumonia or SSI infections naming it: ten forms per department beyond
  # the base forms, five pneumonia and five SSI. No sepsis stands among
  # these, since `keep_bsi` alone decides on a family's sepsis.
  base_n <- nrow(forms)
  extra <- tibble::tibble(
    event_type_key = rep(c("hap", "hap", "hap", "hap", "hap",
                           "ssi", "ssi", "ssi", "ssi", "ssi"), times = 5L),
    dev_ass = rep("0", 50L),
    sec_bsi = rep("0", 50L),
    microbiological_test_result = rep("1", 50L))
  forms <- dplyr::bind_rows(forms, extra)
  forms$department_key <- c(rep(seq_len(5L), length.out = base_n),
                            rep(seq_len(5L), each = 10L))
  # The base forms put a primary sepsis into the first four departments. The
  # fifth takes one behind all the others, whose numbers the findings name,
  # since a pooled figure has an interval from 5 departments on.
  if (keep_bsi) {
    forms <- dplyr::bind_rows(forms, tibble::tibble(
      event_type_key = "bsi", dev_ass = "0", sec_bsi = "0",
      microbiological_test_result = "1", department_key = 5L))
  }
  forms
}

# `enterococci` gives the reference the infectious agent without which the
# engine withholds the category of vancomycin resistance.
make_findings <- function(own, keep_bsi = FALSE, enterococci = TRUE) {
  findings <- tibble::tibble(
    form = c(1L, 2L, 3L, 4L, 5L, 6L, 7L, 8L, 9L, 10L, 11L, 12L),
    pathogen_key = c(1807L, 1807L, 1807L, 934L, 1807L, 934L, 1807L, 934L,
                     1807L, 934L, 1807L, 934L),
    `3gcr` = factor(c("yes", "no", "yes", NA, "yes", NA, "no", "yes",
                      "yes", NA, "yes", NA),
                    levels = c("no", "yes", "not_tested")),
    mrsa = factor(c(NA, NA, NA, "yes", NA, "no", NA, "yes",
                    NA, "yes", NA, "no"),
                  levels = c("no", "yes", "not_tested")))
  if (own) return(findings)
  # The reference keeps the findings its remaining forms hold — the bsi
  # forms' findings fall away with their forms unless `keep_bsi` stands,
  # whose form column the row numbers index — and adds five E. coli and
  # five S. aureus findings per department, one on each extra form of
  # `make_forms()` so that they stand on five infections each: a department
  # enters a resistance row's quartiles with at least five detections the
  # category applies to, and the row shows them only where some are tested.
  base_n <- if (keep_bsi) 14L else 10L
  if (keep_bsi) {
    kept <- findings
  } else {
    kept <- findings[!findings$form %in% c(1L, 2L, 9L), ]
    kept$form <- match(kept$form,
                       c(3L, 4L, 5L, 6L, 7L, 8L, 10L, 11L, 12L, 14L))
  }
  # Department d's extra forms are the rows base_n + 1 + 10(d - 1) ..
  # base_n + 10 + 10(d - 1) of the bound table; the E. coli stand on its
  # first five, the S. aureus on its last five — except that departments
  # 2 and 4 give their last SSI form to E. coli as well, which keeps the
  # reference Gram-negative ahead of Gram-positive: the agent tables order
  # each identity's group rows by the share, and the tests read the
  # position the Enterobacterales row and the species rows of the ontology
  # table print in.
  dept_first_extra <- base_n + 1L + (seq_len(5L) - 1L) * 10L
  ec_form <- c(as.vector(outer(dept_first_extra, 0:4, `+`)),
               dept_first_extra[c(2L, 4L)] + 9L)
  sa_form <- c(as.vector(outer(dept_first_extra[-c(2L, 4L)], 5:9, `+`)),
               as.vector(outer(dept_first_extra[c(2L, 4L)], 5:8, `+`)))
  found <- tibble::tibble(
    form = c(kept$form, ec_form, sa_form),
    index = 1L,
    pathogen_key = c(kept$pathogen_key, rep(1807L, 27L), rep(934L, 23L)),
    `3gcr` = factor(c(as.character(kept$`3gcr`),
                      rep_len(c("yes", "no"), 27L),
                      rep(NA_character_, 23L)),
                    levels = c("no", "yes", "not_tested")),
    mrsa = factor(c(as.character(kept$mrsa),
                    rep(NA_character_, 27L),
                    rep_len(c("no", "yes"), 23L)),
                  levels = c("no", "yes", "not_tested")))
  if (!enterococci) return(found)
  # Enterococcus faecium as the second infectious agent of a pneumonia with
  # S. aureus, which leaves every row above the two at its number. The
  # repetition of the departments (`repeat_departments()`) gives it to three,
  # the fewest with which a reference shows an infectious agent and the
  # category that applies to it alone (neoipcr's API-DESIGN.md, §13.8.2).
  dplyr::bind_rows(found, tibble::tibble(
    form = kept$form[match(934L, kept$pathogen_key)], index = 2L,
    pathogen_key = 1865L))
}

# Four further completed stays per department: patient, enrolment, admission
# and surveillance end, the end form carrying device days. With the stay the
# import's builder makes per department, every department then holds five
# patients with peroneal- and central-venous catheter days each: the least
# number of exposed patients a department enters the mean-days quartiles
# with, and the least patients it enters the exposure shares' with.
extend_stays <- function(ds, n_dep, own) {
  dep_keys <- seq_len(n_dep)
  extra_n <- 4L * n_dep
  extra_keys <- n_dep + seq_len(extra_n)
  extra_dep <- rep(dep_keys, each = 4L)
  # The import's builder made one patient per department, which stands as
  # that department's first patient; the four new ones fill slots 2 to 5.
  # The reference's matrices run the department down and the patient across,
  # so its values sit at row `extra_dep`, column `slot`.
  slot <- rep(2:5, times = n_dep)
  ga <- if (own) {
    OWN_GA[slot]
  } else {
    as.vector(t(REF_GA))[(extra_dep - 1L) * 5L + slot]
  }
  bw <- if (own) {
    OWN_BW[slot]
  } else {
    as.vector(t(REF_BW))[(extra_dep - 1L) * 5L + slot]
  }
  extra_patients <- make_test_patients(
    extra_n, department_key = extra_dep,
    birth_weight = bw,
    gest_age = paste(floor(ga / 7L), "+", ga %% 7L, sep = ""),
    total_gestation_days = ga)
  extra_patients$patient_key <- extra_keys
  extra_patients$trackedEntity <- paste0("TE_", extra_keys)
  extra_patients$patient_id <- paste0("PAT_", extra_keys)
  ds$patients <- dplyr::bind_rows(ds$patients,
                                  as.data.frame(extra_patients))
  # The patients the import's builder made carry their side's values too:
  # the builder's department runs one patient per department, and each is
  # that department's first patient.
  dep_first <- seq_len(n_dep)
  ga_first <- if (own) OWN_GA[1L] else REF_GA[cbind(dep_keys, 1L)]
  bw_first <- if (own) OWN_BW[1L] else REF_BW[cbind(dep_keys, 1L)]
  ds$patients$birth_weight[dep_first] <- bw_first
  ds$patients$gest_age[dep_first] <-
    paste(floor(ga_first / 7L), "+", ga_first %% 7L, sep = "")
  ds$patients$total_gestation_days[dep_first] <- ga_first

  enrollments <- make_test_enrollments(extra_n, patient_keys = extra_keys,
                                       department_key = extra_dep)
  enrollments$enrollment_key <- n_dep + seq_len(extra_n)
  ds$enrollments <- dplyr::bind_rows(ds$enrollments,
                                     as.data.frame(enrollments))

  ev0 <- max(ds$events$event_key)
  ev_keys <- ev0 + seq_len(2L * extra_n)
  adm_keys <- ev_keys[seq_len(extra_n)]
  end_keys <- ev_keys[extra_n + seq_len(extra_n)]
  first <- ds$events[ds$events$event_type_key == "adm", ][1, ]
  stay <- function(keys, type, patient, enrollment) {
    e <- first[rep(1L, length(keys)), ]
    e$event_key <- keys
    e$event_type_key <- factor(type, levels = levels(ds$events$event_type_key))
    e$patient_key <- patient
    e$enrollment_key <- enrollment
    e$department_key <- extra_dep
    e$event_department_key <- extra_dep
    e$enrollment_department_key <- extra_dep
    e
  }
  ds$events <- dplyr::bind_rows(
    ds$events,
    as.data.frame(stay(adm_keys, "adm", extra_keys, enrollments$enrollment_key)),
    as.data.frame(stay(end_keys, "end", extra_keys, enrollments$enrollment_key)))
  ds$admissionData <- dplyr::bind_rows(ds$admissionData,
                                       make_test_admission_data(adm_keys))
  ds$surveillanceEndData <- dplyr::bind_rows(
    ds$surveillanceEndData,
    make_test_surveillance_end_data(
      end_keys, patient_days = rep(100L, extra_n),
      cvc_days = rep(2L, extra_n), pvc_days = rep(1L, extra_n),
      vs_days = rep(1L, extra_n), inv_days = rep(0L, extra_n),
      niv_days = rep(0L, extra_n), ab_days = rep(0L, extra_n),
      human_milk_days = rep(0L, extra_n),
      kangaroo_care_days = rep(0L, extra_n),
      probiotic_days = rep(0L, extra_n)))
  ds
}

make_rates_import <- function(own, keep_bsi = FALSE, enterococci = TRUE) {
  n_dep <- if (own) 1L else 5L
  forms <- make_forms(own, keep_bsi)
  findings <- make_findings(own, keep_bsi, enterococci)
  ds <- make_infection_calc_test_ds(forms = forms, findings = findings,
                                    patient_days = 100L * seq_len(n_dep))
  end_keys <- ds$events$event_key[ds$events$event_type_key == "end"]
  n_end <- length(end_keys)
  cvc <- rep(1L, n_end); cvc[seq_len(min(2L, n_end))] <- 5L
  pvc <- rep(1L, n_end)
  vs <- rep(1L, n_end);  vs[seq_len(min(1L, n_end))] <- 3L
  ab <- rep(0L, n_end);  ab[seq_len(min(2L, n_end))] <- 4L
  hm <- rep(0L, n_end);  hm[seq_len(min(2L, n_end))] <- 20L
  kc <- rep(0L, n_end);  kc[seq_len(min(1L, n_end))] <- 12L
  ds$surveillanceEndData <- make_test_surveillance_end_data(
    end_keys, patient_days = 100L * seq_len(n_dep),
    cvc_days = cvc, pvc_days = pvc, vs_days = vs, ab_days = ab,
    human_milk_days = hm, kangaroo_care_days = kc)
  ds <- extend_stays(ds, n_dep, own)
  # A substance whose ATC5 group the metadata names (J01CF04 under J01CF)
  # and two it groups under none: the antibiotic table's group row, its
  # substance row, and the ungrouped block the no-group mark names.
  ds$substanceDays <- make_test_substance_days(
    rep(end_keys, each = 3L),
    index = seq_len(3L * n_end),
    substance_code = rep(c("J01CF04", "J01CA04", "J01MA09"), times = n_end),
    days = rep(10L, 3L * n_end))
  # One procedure in each department's first four stays. The engine publishes
  # a surgical site infection rate from 16 procedures of 3 departments, none
  # holding more than half (its API-DESIGN.md, §13.10.4), and a reference
  # below that withholds the resistance tables and every row that counts the
  # surgical site infections apart: the bases would then arrive marked, and
  # the tests' own marks would find no row to stand on.
  stays <- ds$events[ds$events$event_type_key == "adm", ]
  pro <- dplyr::slice_head(
    dplyr::group_by(stays, .data$enrollment_department_key), n = 4L) |>
    dplyr::ungroup()
  pro$event_key <- max(ds$events$event_key) + seq_len(nrow(pro))
  pro$event_type_key <- factor("pro", levels = levels(ds$events$event_type_key))
  ds$events <- dplyr::bind_rows(ds$events, as.data.frame(pro))
  ds$surgeryData <- make_test_surgery_data(pro$event_key)
  if (own) ds else repeat_departments(ds, 3L)
}

# The `rare` family: `rates`, in which single departments of the reference found
# what the others did not. Each entry gives the infectious agent of one finding
# in the department, in place of E. coli or S. aureus, and the resistances that
# it was found with. The department itself found two of the agents, one with a
# resistance that the reference's two departments share.
RARE_REF <- list(
  # Klebsiella pneumoniae in four departments, resistant in two of them.
  list(department = 1L, agent = 390L, yes = "3gcr"),
  list(department = 2L, agent = 390L, yes = "3gcr"),
  list(department = 3L, agent = 390L),
  list(department = 4L, agent = 390L),
  # Agents of one or two departments: beneath a group that others fill
  # (Serratia marcescens), of a group of their own (Pseudomonas aeruginosa),
  # and beside the bacteria (Candida albicans).
  list(department = 5L, agent = 1827L),
  list(department = 6L, agent = 1827L),
  list(department = 7L, agent = 1958L),
  list(department = 8L, agent = 2273L),
  list(department = 9L, agent = 2273L),
  # The only agents to which vancomycin resistance applies (Enterococcus
  # faecium).
  list(department = 10L, agent = 1865L, yes = "vre"),
  list(department = 11L, agent = 1865L),
  # E. coli with a carbapenem resistance beside the third-generation one.
  list(department = 12L, agent = 1807L, yes = c("3gcr", "car")),
  list(department = 13L, agent = 1807L, yes = c("3gcr", "car")))
RARE_OWN <- list(
  list(department = 1L, agent = 2273L),
  list(department = 1L, agent = 1807L, yes = c("3gcr", "car")))

make_rare_import <- function(own) {
  ds <- make_rates_import(own, enterococci = FALSE)
  findings <- ds$infectiousAgentFindings
  department <- ds$events$event_department_key[
    match(findings$event_key, ds$events$event_key)]
  taken <- integer()
  for (rare in if (own) RARE_OWN else RARE_REF) {
    # A finding of E. coli in the department that no earlier entry took: of the
    # reference's the last, on one of the extra forms, and of the department's
    # own the first, since its last stand on forms of a NEC, whose own agents
    # the tables do not count.
    row <- setdiff(which(department == rare$department &
                           findings$pathogen_key == 1807L), taken)
    if (length(row) == 0L) {
      rlang::abort(paste0("department ", rare$department, " holds no finding ",
                          "left to change."),
                   class = "neoipc_withheld_fixture_generator")
    }
    row <- if (own) min(row) else max(row)
    taken <- c(taken, row)
    findings$pathogen_key[row] <- rare$agent
    for (resistance in c("3gcr", "car", "cor", "mrsa", "vre"))
      findings[[resistance]][row] <-
        if (resistance %in% rare$yes) "yes" else "no"
  }
  ds$infectiousAgentFindings <- findings
  neoipcr:::new_cache(ds)
}

FAMILIES <- list(
  rates = make_rates_import,
  bsi = function(own) make_rates_import(own, keep_bsi = TRUE),
  rare = make_rare_import)

# The stored import stamp. `calculate_department_data()` and
# `calculate_reference_data()` write `metadata$calculated` with
# `lubridate::now("UTC")`, and `get_benchmark_data()` copies each dataset's
# metadata into the benchmark (all three in neoipcr's
# R/calc-api.R), so a regeneration that let the wall
# clock through would rewrite every fixture with changed epoch values
# beside the change that caused it — and the diff of a regeneration is what
# the fixture guard's readers and a reviewer read. The stamp is overwritten
# with one fixed instant, on each calculated dataset after the calculation
# and before any benchmark is joined, so fixtures regenerate byte for byte;
# neoipcr is not changed for it. No test reads the stamp as a time of
# generation: the one reader of `metadata$calculated` in the reports is the
# Partner Report's displayed reference-dataset timestamp, which no test
# asserts on. The instant stands one day after the synthetic import's own
# dates, whose records run from 2024-01-01 in `tests/testthat/
# helper-fixtures.R` of the same checkout.
FIXTURE_IMPORT_TIME <- as.POSIXct("2024-01-03 12:00:00", tz = "UTC")

family_cache <- new.env()
family <- function(name) {
  if (!exists(name, envir = family_cache, inherits = FALSE)) {
    build <- FAMILIES[[name]]
    own <- calculate_department_data(build(own = TRUE), use_cache = FALSE)
    ref <- calculate_reference_data(build(own = FALSE), use_cache = FALSE)
    own$metadata$calculated <- FIXTURE_IMPORT_TIME
    ref$metadata$calculated <- FIXTURE_IMPORT_TIME
    assign(name, list(own = own, ref = ref), envir = family_cache)
    cat("family computed:", name, "\n")
  }
  get(name, envir = family_cache, inherits = FALSE)
}

# The detection table's slot name, which the probe's blood-culture reading
# of the `bsi` family needs.
DET <- "infectious_agent_detection_rate_per_inf_type_table"

# ---------------------------------------------------------------------------
# Probe mode: print what the base pair already gives the withheld tests —
# the figure scales and the standing reference figures per slot row — so a
# seed change is checked against these facts before any fixture is written.
# Writes nothing.
# ---------------------------------------------------------------------------

if (nzchar(Sys.getenv("NEOIPC_WITHHELD_PROBE"))) {
  own_import <- make_rates_import(own = TRUE)
  ref_import <- make_rates_import(own = FALSE)
  both_imports <- list(
    patients = dplyr::bind_rows(as.data.frame(own_import$patients),
                                as.data.frame(ref_import$patients)))
  show_fig <- function(label, fig) {
    cat("==", label, ": scale", fig$scale$min, "/", fig$scale$max,
        "density n", nrow(fig$density),
        "q1/q2/q3", fig$location_parameters$q1,
        fig$location_parameters$q2, fig$location_parameters$q3, "\n")
  }
  show_fig("bw own  ", neoipcr:::get_birthweight_figure_data(own_import))
  show_fig("bw joint", neoipcr:::get_birthweight_figure_data(both_imports))
  show_fig("ga own  ", neoipcr:::get_gestational_age_figure_data(own_import))
  show_fig("ga joint", neoipcr:::get_gestational_age_figure_data(both_imports))
  fam <- family("rates")
  bnch <- get_benchmark_data(own = fam$own, ref = fam$ref)
  show_slot <- function(name, key_cols) {
    slot <- bnch[[name]]
    if (is.null(slot)) {
      cat("==", name, ": absent from the benchmark\n")
      return(invisible(NULL))
    }
    ref_cols <- grep("q[123]_ref|q[123]_share_ref|pooled_ref|pooled_share_ref|quartile_departments",
                     names(slot), value = TRUE)
    cols <- c(intersect(key_cols, names(slot)), ref_cols)
    cat("==", name, "(", nrow(slot), "rows )\n")
    print(as.data.frame(slot[cols]), max = 200, digits = 3)
  }
  show_slot("resistance_test_rate_table", c("cond", "abr"))
  show_slot("incidence_density_rate_table", "inf")
  show_slot("infectious_agent_detection_rate_per_inf_type_table", "inf")
  show_slot("infectious_agent_detection_rate_per_agent_table",
            c("node_id", "group"))
  show_slot("infectious_agent_resistance_rate_table",
            c("abr", "node_id", "group"))
  show_slot("patients_exposed_table", c("factor", "measure"))
  show_slot("dev_ass_incidence_density_rate_table", "dev")
  show_slot("surgery_rate_table", "pro_cat")
  det <- neoipcr:::get_infectious_agent_detections(ref_import,
                                                   use_cache = FALSE)
  cat("== detections per department x concept\n")
  print(as.data.frame(det |>
    dplyr::group_by(.data$department_key, .data$concept_key) |>
    dplyr::summarise(detections = dplyr::n(),
                     tested_3gcr = sum(.data$tested_3gcr),
                     tested_mrsa = sum(.data$tested_mrsa),
                     .groups = "drop")), max = 60)
  iaf <- as.data.frame(ref_import$infectiousAgentFindings)
  ev <- ref_import$events
  ev_type <- as.character(ev$event_type_key[match(iaf$event_key, ev$event_key)])
  ev_dep <- ev$department_key[match(iaf$event_key, ev$event_key)]
  cat("== ref findings (event, form-row type, department, species, answers)\n")
  print(data.frame(event_key = iaf$event_key, type = ev_type, dep = ev_dep,
                   species = ifelse(iaf$pathogen_key == 1807L, "EC", "SA"),
                   three_gcr = as.character(iaf$`3gcr`),
                   mrsa = as.character(iaf$mrsa)),
        max = 120)
  # The `bsi` family's detection table: the four columns the blood-culture
  # cases read — the reference BSI row's standing share and absent share
  # tested, and the pneumonia and SSI rows' shares the marks blank.
  fam_b <- family("bsi")
  bnch_b <- get_benchmark_data(own = fam_b$own, ref = fam_b$ref)
  cat("== bsi family: detection table (full)\n")
  print(as.data.frame(bnch_b[[DET]]), digits = 3)
  quit(status = 0L)
}

# ---------------------------------------------------------------------------
# Generation and writing. Each family's base pair stands as one fixture: the
# two calculated datasets and the benchmark joined from them, which the
# slot extraction and the own-only cases read in their own shape. A marked
# benchmark is no stored file — the loader marks the stored reference with
# the test's own coordinates and joins it again as the test runs.
# ---------------------------------------------------------------------------

fixtures_dir <- Sys.getenv("NEOIPC_WITHHELD_FIXTURES_DIR")
if (!nzchar(fixtures_dir)) {
  fixtures_dir <- file.path(test_dir, "fixtures", "withheld")
}
dir.create(fixtures_dir, showWarnings = FALSE, recursive = TRUE)

write_json <- function(obj, name) {
  path <- file.path(fixtures_dir, name)
  # serializeJSON returns one UTF-8 string whose newlines are LF; writeLines
  # would translate them to CRLF on Windows, so the bytes go to a binary
  # connection, which leaves them LF on every platform.
  text <- paste0(as.character(jsonlite::serializeJSON(obj, pretty = TRUE)), "\n")
  writeBin(charToRaw(enc2utf8(text)), path)
  path
}

written <- character()
for (name in names(FAMILIES)) {
  fam <- family(name)
  bnch <- get_benchmark_data(own = fam$own, ref = fam$ref)
  path <- write_json(list(fixture_commit = fixture_commit, family = name,
                          own = fam$own, ref = fam$ref, benchmark = bnch),
                     paste0("withheld-base-", name, ".json"))
  written <- c(written, path)
  cat("wrote base", name, "->", basename(path), "\n")
}

cat("wrote", length(written), "withheld base fixtures at commit",
    fixture_commit, "into", fixtures_dir, "\n")
