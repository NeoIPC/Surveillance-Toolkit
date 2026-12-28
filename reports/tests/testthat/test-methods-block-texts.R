# The shared methods block states, in both reports: that the rates are crude,
# how a figure whose uncertainty cannot be estimated prints, and — for the
# tables — what each rate counts, over what, and per how many: the
# incidence-density, device-associated, secondary-BSI, risk-density,
# antibiotic, SSI and exposed-patients texts. The risk-density and
# secondary-BSI texts follow the shape of their own table, so each holds a
# stored variant naming neither the Not classified category nor the Access
# share nor the Followed up column of a table stored before the
# days-of-therapy shape. Three texts speak of quartiles and print only in a
# report that shows one. Both reports compute the two shape checks and that one
# in their `_setup.qmd`, before the files printing the texts are included. Two further
# prose decisions stand in content files: the validation summary's one
# sentence on the corrections of stored values, and the Reference Report's
# introduction naming what a patient record represents. These tests pin each
# text's full wording in the shared resources and, per report, that the
# methods files knit print the text their shape gives entire.

collapse_ws <- function(x) {
  gsub("[[:space:]]+", " ", paste(x, collapse = " "))
}

# The methods files print their text through inline R over what the setup
# left in the environment; knitting the file's own line reads what a render
# prints.
methods_text <- function(report, file) {
  src <- paste0(readLines(report_path(report, "content", file), warn = FALSE),
                collapse = "\n")
  knitr::knit(text = src, quiet = TRUE)
}

methods_files <- c("Partner-Report", "Reference-Report")

# The stored and days-of-therapy fixtures of the two shape checks, read as
# the reports' tables read them: the factor codes of the risk table, and the
# follow-up column of the secondary-BSI table — `followup_pooled` in the
# reference table the Reference Report reads, `followup_pooled_own` in the
# department's own table the Partner Report reads.
risk_density_table <- function(engine) {
  data.frame(factor = if (engine)
    c("cvc", "human_milk", "access_share") else
    c("cvc", "human_milk"))
}

secondary_bsi_table <- function(report, engine) {
  marker <- if (report == "Reference-Report") "followup_pooled" else "followup_pooled_own"
  table <- data.frame(event_type_key = "nec")
  if (engine) table[[marker]] <- 0.8
  table
}

shape_data <- function(report, engine) {
  list(usage_density_rate_table = risk_density_table(engine),
       secondary_bsi_rate_table = secondary_bsi_table(report, engine))
}

shape_data_name <- function(report) {
  if (report == "Reference-Report") "reference_data" else "benchmark_data"
}

# The decided wording of each text, held once here; the resources hold it
# under `methods:`, and each report's methods file prints it entire.
expected_texts <- list(
  crude_rates = paste(
    "The rates of this report are crude: they carry no adjustment for",
    "differences in case mix between departments."),
  pooled_rate = paste(
    "The pooled rate divides the events of all departments by their combined",
    "denominator, such as all their patient-days, so that a department counts",
    "in proportion to its size."),
  ci_rates = paste(
    "Confidence intervals are 95% intervals. They allow for events and days",
    "that cluster in the same patients and, in pooled figures, in the same",
    "departments (gamma intervals for rates and ratios, Clopper-Pearson",
    "intervals for shares, on counts divided by a design effect)."),
  ci_quartiles = paste(
    "The confidence interval of a quartile runs between the rates of two",
    "departments, chosen by their rank (order-statistic interval)."),
  ci_rates_own_network = paste(
    "Where a department's own patients say too little about this clustering,",
    "its intervals take the clustering found in the whole network."),
  ci_rates_own_alone = paste(
    "Where few of the department's patients carry a figure, they say little",
    "about this clustering, and its interval may be too narrow."),
  ci_rates_stored = paste(
    "Confidence intervals are 95% intervals that treat every event as",
    "independent (exact Poisson or Wilson score intervals, depending on the",
    "figure)."),
  ci_quartiles_stored = paste(
    "The confidence intervals of the quartiles come from a parametric",
    "bootstrap of the departments' rates."),
  surgical_procedures = paste(
    "The table gives the share of patients operated on and the operations per",
    "patient operated on, for all surgical procedures together and for each",
    "procedure group."),
  incidence_density = paste(
    "Incidence density rates count the episodes of the infection type of",
    "the row per 1000 patient-days, allowing comparison between departments",
    "with different patient volumes and lengths of stay. The primary",
    "sepsis/BSI category includes both clinical sepsis and",
    "laboratory-confirmed bloodstream infections. The patient-days include",
    "days on which a new infection normally does not count: days of life 1",
    "to 3, days 1 and 2 of a stay, and the 13 days after an infection of",
    "the same type. A department with many short stays therefore tends to",
    "have lower rates, even where its infants' risk is the same."),
  device_associated = paste(
    "Device-associated infections are defined by a time-based association",
    "according to the NeoIPC Core Protocol: an infection is associated with",
    "a device if the device was in place on the day of infection (the",
    "infection date) or on the day before, and on that day it was at least",
    "the device's day 3, the day of placement counting as day 1",
    "(version 1.2, p. 20). This represents a",
    "temporal rather than a proven causal relationship. The denominator is",
    "device-days — only days on which the device was present, the device's",
    "first two days included, which cannot carry an associated infection —",
    "and the rate is given per 1000 device-days. The rates of CVC-associated",
    "and PVC-associated sepsis/BSI include clinical sepsis."),
  secondary_bsi = paste(
    "For each infection type, the table gives the infections with a",
    "recorded secondary BSI that names an infectious agent as a percentage",
    "of the infections that were followed up for one, and, beside it, the",
    "share of all infections of the type that were followed up. A secondary bloodstream infection is a laboratory-confirmed",
    "bloodstream infection whose blood specimen was collected from 3 days",
    "before to 13 days after the day of the primary infection; where an",
    "infectious agent was identified at the primary site, it has to hold a",
    "matching one, and where none was — always so for NEC — any",
    "laboratory-confirmed bloodstream infection of that window counts.",
    "Catheter-associated infections are excluded."),
  secondary_bsi_quartile_suppression = paste(
    "Secondary BSI rates tend to have small event counts, which frequently",
    "leads to quartile suppression."),
  secondary_bsi_stored = paste(
    "For each infection type, the table gives the infections with a",
    "recorded secondary BSI that names an infectious agent as a percentage",
    "of the infections of the type that were followed up for one. A",
    "secondary bloodstream infection is a",
    "laboratory-confirmed bloodstream infection whose blood specimen was",
    "collected from 3 days before to 13 days after the day of the primary",
    "infection; where an infectious agent was identified at the primary",
    "site, it has to hold a matching one, and where none was — always so",
    "for NEC — any laboratory-confirmed bloodstream infection of that",
    "window counts. Catheter-associated infections are excluded."),
  risk_density = paste(
    "Exposure density rates measure the number of days a risk or protective",
    "factor was present per 100 patient-days. A catheter day or a day of",
    "ventilatory support requires the device or the support for at least 12",
    "hours on that calendar day. A human milk day requires that the",
    "patient's enteral feeding exclusively consists of human milk",
    "(including donor milk and fortified breast milk). Probiotic days",
    "require an oral probiotic containing Lactobacillus spp. or",
    "Bifidobacterium spp. A kangaroo care day is recorded when the patient",
    "received intensive skin-to-skin contact for at least 2 hours on a",
    "given calendar day. Antibiotic days are counted from the first dose to",
    "the last dose of a therapy inclusive, including days where doses were",
    "skipped, but not days after the last dose. Antibiotics are counted in",
    "two ways. The patient-days with treatment count a day once, however many",
    "antibiotics were given. The days of therapy count each antibiotic by",
    "itself, so that a day with two antibiotics counts twice. They are given",
    "for the WHO's AWaRe categories of 2025, per 100 patient-days and, for",
    "Access, Watch, and Reserve, as a share of all days of therapy."),
  risk_density_stored = paste(
    "Exposure density rates measure the number of days a risk or protective",
    "factor was present per 100 patient-days. A catheter day or a day of",
    "ventilatory support requires the device or the support for at least 12",
    "hours on that calendar day. A human milk day requires that the",
    "patient's enteral feeding exclusively consists of human milk",
    "(including donor milk and fortified breast milk). Probiotic days",
    "require an oral probiotic containing Lactobacillus spp. or",
    "Bifidobacterium spp. A kangaroo care day is recorded when the patient",
    "received intensive skin-to-skin contact for at least 2 hours on a",
    "given calendar day. Antibiotic days are counted from the first dose to",
    "the last dose of a therapy inclusive, including days where doses were",
    "skipped, but not days after the last dose. Antibiotic exposure is",
    "recorded per individual substance. For reporting, substance-days are",
    "aggregated into the 2025 WHO AWaRe categories (Access, Watch, and",
    "Reserve); the row of each category counts its substance-days per 100",
    "patient-days; combination therapy means a single patient-day may",
    "contribute substance-days to multiple categories."),
  antibiotic_utilization = paste(
    "Antibiotic utilization is reported per individual substance, the",
    "substances grouped by their ATC 4th level. Days of therapy are counted",
    "per {scale} patient-days, and the patients receiving a substance or",
    "group are given as a share of the patients given any antibiotic",
    "(NeoIPC Core Protocol version 1.2, p. 44). Antibiotic days are counted",
    "from the first dose to the last dose of a therapy inclusive."),
  ssi_rate = paste(
    "The table gives the surgical site infections (SSIs) per 100 surgical",
    "procedures, for all SSIs together and for each type: superficial",
    "incisional, deep incisional, and organ/space. Each of these rows counts",
    "the same surgical procedures."),
  ssi_rate_groups = paste(
    "Below them, the row of a procedure group gives all SSIs of that group",
    "per 100 of its procedures. The rows beneath a group divide its procedures",
    "by infection risk."),
  ssi_rate_attribution = paste(
    "An SSI is attributed by date to the most recent surgical procedure whose",
    "follow-up window holds it. Where signs of infection were already found",
    "during that procedure, at the depth of the later SSI, the rate counts",
    "neither the procedure nor any SSI attributed to it. Nor does it count a",
    "procedure on the day of the patient's death. The rate counts only",
    "infections recorded during the stay of the procedure or a later stay in",
    "the same department."),
  patients_exposed = paste(
    "For each factor, the table gives the share of all patients with at",
    "least one day of the factor and the mean days of the factor per",
    "patient exposed to it. Exposures are skewed, so a few long ones raise",
    "the mean above the typical exposed patient's days.")
)

# Which methods file prints each unbranched text, that on the surgical
# procedures where the table of them prints; the risk-density and
# secondary-BSI files branch on their shape and stand in their own test, and
# so do the SSI file, which has a sentence for the view with the procedure
# groups, and the interval texts of `_methods.Rmd`, which branch on the CI
# flags, the reference, and the shape of the data — they stand in the tests
# below.
methods_printed_in <- list(
  "_methods-patient-population.Rmd" = "crude_rates",
  "_methods-surgical-procedures.Rmd" = "surgical_procedures",
  "_methods-incidence-density.Rmd" = "incidence_density",
  "_methods-device-associated.Rmd" = "device_associated",
  "_methods-patients-exposed.Rmd" = "patients_exposed"
)

test_that("the shared resources hold the decided wording of every methods text here", {
  for (report in methods_files) {
    local((function() {
      install_render_setup(report, "none")
      for (key in names(expected_texts)) {
        expect_identical(sR$methods[[key]], expected_texts[[key]], info = key)
      }
    })())
  }
})

test_that("both reports print every methods text entire", {
  for (report in methods_files) {
    local((function() {
      on.exit(rm(list = "surgery_prose_names_table", envir = globalenv()))
      install_render_setup(report, "none")
      surgery_prose_names_table <<- TRUE
      for (file in names(methods_printed_in)) {
        out <- collapse_ws(methods_text(report, file))
        for (key in methods_printed_in[[file]]) {
          expect_match(out, expected_texts[[key]], fixed = TRUE,
                       info = paste(report, file, key))
        }
      }
      # The retired wording of the single rate per 100 patients must not
      # stand beside the two measures.
      surgery <- collapse_ws(
        methods_text(report, "_methods-surgical-procedures.Rmd"))
      expect_no_match(surgery, "calculated per 100 patients", fixed = TRUE)
    })())
  }
})

test_that("the SSI text speaks of the procedure groups only where the table prints them", {
  for (report in methods_files) {
    local((function() {
      install_render_setup(report, "none")
      printed <- function(value) {
        params <<- list(includeSsiRateGroupsAndStrata = value)
        trimws(collapse_ws(methods_text(report, "_methods-ssi-rate.Rmd")))
      }
      expect_identical(
        printed(FALSE),
        paste(expected_texts$ssi_rate, expected_texts$ssi_rate_attribution),
        info = report)
      expect_identical(
        printed(TRUE),
        paste(expected_texts$ssi_rate, expected_texts$ssi_rate_groups,
              expected_texts$ssi_rate_attribution),
        info = report)
    })())
  }
})

test_that("the shape checks tell the days-of-therapy tables", {
  for (report in methods_files) {
    local((function() {
      data_name <- shape_data_name(report)
      install_render_setup(report, "none")
      leaked <- c("risk_density_rate_engine", "secondary_bsi_rate_engine",
                  "sR", data_name)
      on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
      assign(data_name, shape_data(report, TRUE), envir = globalenv())
      setup_definition(report, "risk_density_rate_engine")
      setup_definition(report, "secondary_bsi_rate_engine")
      expect_true(risk_density_rate_engine)
      expect_true(secondary_bsi_rate_engine)
      rm(list = c("risk_density_rate_engine", "secondary_bsi_rate_engine"),
         envir = globalenv())
      assign(data_name, shape_data(report, FALSE), envir = globalenv())
      setup_definition(report, "risk_density_rate_engine")
      setup_definition(report, "secondary_bsi_rate_engine")
      expect_false(risk_density_rate_engine)
      expect_false(secondary_bsi_rate_engine)
    })())
  }
})

# NEOIPC-PERMANENT(dataset-format): the stored variants of these texts, their
# shape checks and their knit tests stay, because a stored dataset outlives
# every release.
test_that("the risk-density and secondary-BSI texts follow their table's shape", {
  for (report in methods_files) {
    for (engine in c(TRUE, FALSE)) {
      local((function() {
        data_name <- shape_data_name(report)
        leaked <- c("sR", "risk_density_rate_engine",
                    "secondary_bsi_rate_engine", "quartiles_shown", data_name)
        on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
        install_render_setup(report, "none")
        assign(data_name, shape_data(report, engine), envir = globalenv())
        setup_definition(report, "risk_density_rate_engine")
        setup_definition(report, "secondary_bsi_rate_engine")
        quartiles_shown <<- FALSE
        rd <- collapse_ws(methods_text(report, "_methods-risk-density.Rmd"))
        sb <- collapse_ws(methods_text(report, "_methods-secondary-bsi.Rmd"))
        engine_rd <- expected_texts$risk_density
        stored_rd <- expected_texts$risk_density_stored
        engine_sb <- expected_texts$secondary_bsi
        stored_sb <- expected_texts$secondary_bsi_stored
        if (engine) {
          expect_match(rd, engine_rd, fixed = TRUE,
                       info = paste(report, "risk_density_engine"))
          expect_match(sb, engine_sb, fixed = TRUE,
                       info = paste(report, "secondary_bsi_engine"))
        } else {
          expect_match(rd, stored_rd, fixed = TRUE,
                       info = paste(report, "risk_density_stored"))
          expect_match(sb, stored_sb, fixed = TRUE,
                       info = paste(report, "secondary_bsi_stored"))
          # The stored tables carry neither the Not classified category nor
          # the share of Access nor a Followed up column; the texts name none,
          # and the stored secondary-BSI text gives the rate's follow-up
          # denominator without the share beside it.
          expect_no_match(rd, "Not classified", fixed = TRUE)
          expect_no_match(rd, "days of therapy", fixed = TRUE)
          expect_no_match(sb, "beside it, the share", fixed = TRUE)
        }
        # Each variant stands on its own: the other variant's text is
        # nowhere in the knit.
        expect_no_match(rd, if (engine) stored_rd else engine_rd,
                        fixed = TRUE, info = paste(report, "rd variant"))
        expect_no_match(sb, if (engine) stored_sb else engine_sb,
                        fixed = TRUE, info = paste(report, "sb variant"))
      })())
    }
  }
})

test_that("the text on the quartiles names the minimum of the dataset it stands beside,
           and no methods text speaks of them in a report without quartiles", {
  # NEOIPC-PERMANENT(dataset-format): a dataset stored by an earlier release
  # prints quartiles of 5 departments or more; see `quartiles_text()` in
  # reports/common/interval-flags.R.
  present <- "displayed only where at least 15 departments enter"
  earlier <- "displayed only when at least five departments contribute"
  # The cases' tables carry no engine workings, so their methods print the
  # stored pair; the marker is that pair's quartile text, standing for
  # whichever of the pair the report prints beside quartiles.
  intervals <- expected_texts$ci_quartiles_stored
  rows <- function(q1, departments = NULL) {
    table <- data.frame(pooled = c(3, 4), q1 = q1)
    table$quartile_departments <- departments
    table
  }
  cases <- list(
    list(table = rows(c(1, 2), c(15L, 20L)), text = present),
    # A row that prints no quartile says nothing.
    list(table = rows(c(NA, 2), c(5L, 20L)), text = present),
    list(table = rows(c(1, 2), c(14L, 20L)), text = earlier),
    # The earliest datasets do not say how many departments enter.
    list(table = rows(c(NA, 2)), text = earlier),
    list(table = rows(c(NA, NA), c(5L, 7L)), text = "none"),
    # Beside a department calculated today, the join leaves the figures of a
    # reference of an earlier release empty.
    list(table = rows(c(NA_real_, NA_real_), c(NA_integer_, NA_integer_)),
         text = "none"),
    list(table = rows(c(1, 2), c(15L, 20L)), shown = FALSE, text = "none"))
  # The overview's counts of an earlier release hold quartiles that no report
  # prints.
  counts <- data.frame(total = 60L, q1 = 4)
  for (report in methods_files) {
    local((function() {
      partner <- report == "Partner-Report"
      leaked <- c("reference_data", "benchmark_data", "has_reference",
                  "quartiles_shown", "secondary_bsi_rate_engine")
      on.exit(rm(list = intersect(leaked, ls(globalenv())),
                 envir = globalenv()))
      install_render_setup(report, "all")
      setup_definition(report, "infectious_agent_rows")
      setup_code <- knitr::purl(report_path(report, "_setup.qmd"), quiet = TRUE,
                                output = withr::local_tempfile(fileext = ".R"))
      for (case in cases) {
        params <<- list(includeIncidenceDensityTable = !isFALSE(case$shown),
                        includeSsiRateTable = TRUE)
        table <- case$table
        if (partner) {
          names(table) <- paste0(names(table), "_ref")
          table$pooled_own <- 1
          has_reference <<- TRUE
          benchmark_data <<- list(dataset_names = c("own", "ref"),
                                  incidence_density_rate_table = table)
        } else {
          reference_data <<- list(n_patients = counts,
                                  incidence_density_rate_table = table)
        }
        setup_definition(report, "quartiles_shown", src = setup_code)
        out <- collapse_ws(methods_text(report, "_methods.Rmd"))
        expect_identical(grepl(intervals, out, fixed = TRUE),
                         case$text != "none", info = report)
        for (text in c(present, earlier)) {
          expect_identical(grepl(text, out, fixed = TRUE), text == case$text,
                           info = paste(report, text))
        }
        for (form in c("secondary_bsi", "secondary_bsi_stored")) {
          secondary_bsi_rate_engine <<- form == "secondary_bsi"
          expect_identical(
            trimws(collapse_ws(
              methods_text(report, "_methods-secondary-bsi.Rmd"))),
            paste(c(expected_texts[[form]],
                    if (case$text != "none")
                      expected_texts$secondary_bsi_quartile_suppression),
                  collapse = " "),
            info = paste(report, form))
        }
      }
      # A department on its own has no reference to give quartiles.
      if (partner) {
        params$includeIncidenceDensityTable <<- TRUE
        benchmark_data <<- list(
          dataset_names = "own",
          incidence_density_rate_table = data.frame(pooled_own = 1))
        setup_definition(report, "quartiles_shown", src = setup_code)
        expect_false(quartiles_shown)
      }
    })())
  }
})

test_that("both reports' risk-factor methods name the AWaRe classification's 2025 edition", {
  for (report in methods_files) {
    for (engine in c(TRUE, FALSE)) {
      local((function() {
        data_name <- shape_data_name(report)
        leaked <- c("sR", "risk_density_rate_engine",
                    "secondary_bsi_rate_engine", data_name)
        on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
        install_render_setup(report, "none")
        assign(data_name, shape_data(report, engine), envir = globalenv())
        setup_definition(report, "risk_density_rate_engine")
        setup_definition(report, "secondary_bsi_rate_engine")
        out <- collapse_ws(methods_text(report, "_methods-risk-density.Rmd"))
        expect_match(out, if (engine) "the WHO's AWaRe categories of 2025" else
          "aggregated into the 2025 WHO AWaRe categories",
          fixed = TRUE, info = paste(report, engine))
        # The methods name the classification and print nothing more of it:
        # no digital object identifier, no licence terms.
        expect_no_match(out, "10.2471", fixed = TRUE)
        expect_no_match(out, "licen[cs]e|CC BY|ShareAlike|Creative Commons")
      })())
    }
  }
})

test_that("the day of ventilatory support has one definition, and the migration date stands nowhere", {
  for (report in methods_files) {
    local((function() {
      data_name <- shape_data_name(report)
      leaked <- c("sR", "risk_density_rate_engine",
                  "secondary_bsi_rate_engine", data_name)
      on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
      install_render_setup(report, "none")
      assign(data_name, shape_data(report, TRUE), envir = globalenv())
      setup_definition(report, "risk_density_rate_engine")
      out <- collapse_ws(methods_text(report, "_methods-risk-density.Rmd"))
      expect_match(
        out,
        paste("A catheter day or a day of ventilatory support requires the",
              "device or the support for at least 12 hours on that calendar",
              "day."),
        fixed = TRUE, info = report)
      expect_no_match(out, "{migration}", fixed = TRUE, info = report)
      expect_no_match(out, "canonical metadata", fixed = TRUE, info = report)
      # One definition needs no migration date: no document of the report
      # and no setup of it carries a migration-date parameter.
      expect_no_match(
        paste(readLines(report_path(report, "_setup.qmd"), warn = FALSE),
              collapse = "\n"),
        "risk_density_methods", fixed = TRUE, info = report)
      for (doc in c(
        paste0(report, ".qmd"),
        paste0(report, ".de.qmd"),
        if (report == "Reference-Report")
          paste0(report, c(".el", ".es", ".et", ".it"), ".qmd"))) {
        expect_no_match(
          paste(readLines(report_path(report, doc), warn = FALSE),
                collapse = "\n"),
          "metadataMigrationDate", fixed = TRUE,
          info = paste(report, doc))
      }
    })())
  }
})

test_that("the methods texts that changed leave their retired wording behind", {
  for (report in methods_files) {
    local((function() {
      install_render_setup(report, "none")
      device <- collapse_ws(methods_text(report, "_methods-device-associated.Rmd"))
      expect_no_match(device, "three consecutive days", fixed = TRUE)
      expect_no_match(device, "four calendar days", fixed = TRUE)
      incidence <- collapse_ws(methods_text(report, "_methods-incidence-density.Rmd"))
      expect_no_match(incidence, "are calculated per", fixed = TRUE)
      # The class reports' privacy note, their read-back note, the price of
      # a like-for-like comparison, the classes without a reference and the
      # floor of departments are no part of the methods; the reports print
      # none of them.
      population <- collapse_ws(
        methods_text(report, "_methods-patient-population.Rmd"))
      expect_no_match(population, "singles out the individual infant",
                      fixed = TRUE)
      expect_no_match(population, "patients like its own", fixed = TRUE)
      expect_no_match(population, "below 500 g", fixed = TRUE)
      expect_no_match(population, "No Reference Report is published",
                      fixed = TRUE)
      expect_no_match(population, "not yet implemented", fixed = TRUE)
      # No methods text states what the reports of the classes protect, or that
      # a report prints the rows of a withheld class. Both phrases stay out of
      # the catalogue itself, where a reintroduction would land.
      catalogue <- paste(readLines(report_path("common.yaml"), warn = FALSE),
                         collapse = "\n")
      expect_no_match(catalogue, "keep a department's figures private",
                      fixed = TRUE)
      expect_no_match(catalogue, "prints its rows in every case",
                      fixed = TRUE)
    })())
  }
})

# A dataset's record of two reconciliations: `repaired` counts the records the
# first corrected, `repaired_last` those the sixth corrected, and `reported`
# those the sixth kept as stored and only reported.
reconciliation_record <- function(repaired = 0L, repaired_last = 0L,
                                  reported = 0L) {
  data.frame(reconciliation_id = c(1L, 6L),
             record_kind = c("enrollments", "events"),
             n_repaired = c(repaired, repaired_last),
             n_reported = c(0L, reported))
}

test_that("a reconciliation corrected a record only where a dataset counts a repaired one", {
  none <- reconciliation_record()
  unread <- reconciliation_record(repaired = NA_integer_)
  expect_true(reconciliation_corrected_records(
    list(reconciliation_record(repaired = 1L))))
  expect_true(reconciliation_corrected_records(
    list(reconciliation_record(repaired_last = 1L))))
  expect_true(reconciliation_corrected_records(
    list(reconciliation_record(repaired = 1L, reported = 2L))))
  expect_true(reconciliation_corrected_records(
    list(own = reconciliation_record(repaired = 1L), ref = none)))
  expect_true(reconciliation_corrected_records(
    list(own = none, ref = reconciliation_record(repaired = 1L))))
  expect_true(reconciliation_corrected_records(
    list(own = unread, ref = reconciliation_record(repaired = 1L))))
  expect_true(reconciliation_corrected_records(
    list(own = NULL, ref = reconciliation_record(repaired = 1L))))

  expect_false(reconciliation_corrected_records(list(none)))
  expect_false(reconciliation_corrected_records(
    list(reconciliation_record(reported = 2L))))
  expect_false(reconciliation_corrected_records(list(unread)))
  expect_false(reconciliation_corrected_records(list(own = none, ref = unread)))
  expect_false(reconciliation_corrected_records(list(data.frame())))
  expect_false(reconciliation_corrected_records(list(NULL)))
  expect_false(reconciliation_corrected_records(NULL))
})

test_that("the sentence on the corrected values prints only above a table that counts some", {
  decided <- paste(
    "Some values in the records used for this report were corrected",
    "automatically, without changing the stored records;",
    "@tbl-reconciliation-summary shows what was corrected, and in how many",
    "records.")
  prints <- function(knitted, text = decided) {
    expect_null(knitted$message)
    any(grepl(text, visible_lines(knitted), fixed = TRUE))
  }
  reference <- function(value, params = list()) {
    dataset <- fixture_reference_dataset()
    dataset["reconciliationSummary"] <- list(value)
    knit_reference_report(dataset, params = params)
  }
  partner <- function(own, ref, params = list()) {
    benchmark <- withheld_base()$benchmark
    benchmark$reconciliationSummary <- list(own = own, ref = ref)
    knit_partner_report(benchmark, params = params)
  }
  none <- reconciliation_record()
  corrected <- reconciliation_record(repaired = 3L)
  reported <- reconciliation_record(reported = 2L)

  expect_true(prints(reference(corrected)))
  # In each of these states a sentence of its own stands in the table's place:
  # no value needed a correction, the corrections were switched off, or the
  # dataset is older than their record.
  expect_false(prints(reference(none)))
  expect_false(prints(reference(data.frame())))
  expect_false(prints(reference(NULL)))
  expect_true(prints(partner(none, corrected)))
  expect_true(prints(partner(corrected, none)))
  expect_false(prints(partner(none, none)))

  # Here the table prints, and every record it counts was kept as stored, so
  # nothing was corrected.
  for (knitted in list(reference(reported), partner(reported, none))) {
    expect_true(prints(knitted, "[table tbl-reconciliation-summary: 2 rows]"))
    expect_false(prints(knitted))
  }

  # A report without the section, or without its texts, prints no sentence.
  for (hidden in c("includeValidationSummaryTable", "includeIntroductionTexts")) {
    off <- stats::setNames(list(FALSE), hidden)
    expect_false(prints(reference(corrected, off)), label = hidden)
    expect_false(prints(partner(corrected, none, off)), label = hidden)
  }
})

test_that("the Reference introduction says a patient record stands for one department's patient", {
  reference <- collapse_ws(
    readLines(report_path("Reference-Report", "content",
                          "_introduction.Rmd"), warn = FALSE))
  expect_match(
    reference,
    paste("A patient record represents a patient of one department, so an",
          "infant treated in two participating departments counts twice"),
    fixed = TRUE)
  expect_no_match(reference, "represents an individual patient",
                  fixed = TRUE)
  # The Partner Report keeps its own sentence: a department's data hold each
  # of its patients once.
  partner <- collapse_ws(
    readLines(report_path("Partner-Report", "content",
                          "_introduction.Rmd"), warn = FALSE))
  expect_match(partner, "A patient record represents an individual patient",
               fixed = TRUE)
})

test_that("touched methods texts write their thousands without a comma", {
  for (report in methods_files) {
    local((function() {
      data_name <- shape_data_name(report)
      leaked <- c("sR", "risk_density_rate_engine",
                  "secondary_bsi_rate_engine", "quartiles_shown", data_name)
      on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
      install_render_setup(report, "none")
      assign(data_name, shape_data(report, TRUE), envir = globalenv())
      setup_definition(report, "risk_density_rate_engine")
      setup_definition(report, "secondary_bsi_rate_engine")
      quartiles_shown <<- TRUE
      for (file in c("_methods-incidence-density.Rmd",
                     "_methods-device-associated.Rmd",
                     "_methods-secondary-bsi.Rmd",
                     "_methods-risk-density.Rmd",
                     "_methods-ssi-rate.Rmd",
                     "_methods-patients-exposed.Rmd")) {
        out <- collapse_ws(methods_text(report, file))
        expect_no_match(out, "1,000", fixed = TRUE,
                        info = paste(report, file))
      }
    })())
  }
})

test_that("both reports' SSI-rate and exposed-patients tables include their methods texts", {
  for (report in methods_files) {
    for (pair in list(c("_tbl-ssi-rate-per-100-procedures.qmd",
                        "_methods-ssi-rate.Rmd"),
                      c("_tbl-patients-exposed.qmd",
                        "_methods-patients-exposed.Rmd"))) {
      src <- paste(readLines(report_path(report, "tables", pair[[1]]),
                             warn = FALSE), collapse = "\n")
      expect_match(src, ".show(params$includeMethodsTexts)", fixed = TRUE,
                   info = paste(report, pair[[1]]))
      include_pos <- regexpr(paste0("include_localised(\"", pair[[2]], "\")"),
                             src, fixed = TRUE)
      expect_gt(include_pos, 0, label = paste(report, pair[[1]], "include"))
      # The .show() opener starts a fenced div that only .end() closes, and
      # pandoc keeps a div with no matching close swallowing every following
      # block; the closer must therefore stand after the include.
      expect_gt(regexpr(".end()", src, fixed = TRUE), include_pos,
                label = paste(report, pair[[1]], "closer"))
    }
  }
})

# The interval texts state how to read the intervals on the tables: a pair for
# the engine's method, chosen where the printed dataset carries the workings
# of the interval engine, and a pair for the stored method, chosen where it
# carries none because an earlier release stored the figures; the text on the
# department's own intervals names the clustering its figures took.
# NEOIPC-PERMANENT(dataset-format): see `interval_engine_workings()` in
# reports/common/interval-flags.R.
interval_engine_join <- function(reference = TRUE) {
  raw <- fixture_import_exposure_patients()
  if (!reference) {
    own <- calculate_partner_department_data(raw)
    return(list(data = neoipcr::get_benchmark_data(own = own),
                has_reference = FALSE))
  }
  ref <- neoipcr::calculate_reference_data(raw)
  own <- calculate_partner_department_data(raw, ref)
  list(data = neoipcr::get_benchmark_data(own = own, ref = ref),
       has_reference = TRUE)
}

partner_interval_text <- function(data, has_reference, ci) {
  local((function() {
    install_render_setup("Partner-Report", ci)
    leaked <- c("sR", "benchmark_data", "has_reference", "quartiles_shown")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    assign("benchmark_data", data, envir = globalenv())
    assign("has_reference", has_reference, envir = globalenv())
    # The fixture join prints quartiles in its tables, as the case at
    # `report_shows_quartiles()`'s own test reads them from such data.
    quartiles_shown <<- TRUE
    collapse_ws(methods_text("Partner-Report", "_methods.Rmd"))
  })())
}

reference_interval_text <- function(data, ci) {
  local((function() {
    install_render_setup("Reference-Report", ci)
    leaked <- c("sR", "reference_data", "quartiles_shown")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    assign("reference_data", data, envir = globalenv())
    quartiles_shown <<- TRUE
    collapse_ws(methods_text("Reference-Report", "_methods.Rmd"))
  })())
}

# Wordings no current text carries: the two pre-engine method descriptions
# and the sentence that deferred to the small-count flags. Their absence on
# the printed methods says the interval texts printed are the current ones.
retired_interval_wordings <- c(
  "use exact Poisson methods when the denominator",
  "propagates both within-department sampling uncertainty",
  "the flags on small counts call the figure uncertain")

# `text` prints the interval texts named in `keys` and no other, the retired
# ones included.
expect_interval_texts <- function(text, keys, case) {
  for (key in c("ci_rates", "ci_rates_own_network", "ci_rates_own_alone",
                "ci_rates_stored", "ci_quartiles", "ci_quartiles_stored")) {
    info <- paste0(case, ": ", key)
    if (key %in% keys) {
      expect_match(text, expected_texts[[key]], fixed = TRUE, info = info)
    } else {
      expect_no_match(text, expected_texts[[key]], fixed = TRUE, info = info)
    }
  }
  for (wording in retired_interval_wordings) {
    expect_no_match(text, wording, fixed = TRUE, info = paste0(case, ": ", wording))
  }
}

test_that("the Partner methods texts on intervals follow the confidence-interval flags", {
  join <- interval_engine_join()
  # The texts that each setting prints; it prints none of the others.
  printed <- list(
    all = c("ci_rates", "ci_rates_own_network", "ci_quartiles"),
    rate = c("ci_rates", "ci_rates_own_network"),
    pooled = "ci_rates",
    quartiles = "ci_quartiles",
    none = character(0))
  for (ci in names(printed)) {
    expect_interval_texts(partner_interval_text(join$data, TRUE, ci),
                          printed[[ci]], ci)
  }
})

test_that("the setting on the reference's intervals prints no text where no table holds its figures", {
  # Without a reference, and beside one whose every table the join refused,
  # because an earlier release stored it.
  alone <- interval_engine_join(reference = FALSE)
  expect_interval_texts(partner_interval_text(alone$data, FALSE, "pooled"),
                        character(0), "without a reference")
  stored <- antibiotic_shape_reference_stored()
  refused <- suppressWarnings(neoipcr::get_benchmark_data(
    own = calculate_partner_department_data(
      fixture_import_exposure_patients(), stored),
    ref = stored))
  expect_true("ref" %in% refused$dataset_names)
  expect_interval_texts(partner_interval_text(refused, TRUE, "pooled"),
                        character(0), "beside a refused reference")
  expect_interval_texts(partner_interval_text(refused, TRUE, "rate"),
                        c("ci_rates", "ci_rates_own_alone"),
                        "beside a refused reference")
})

test_that("the own-interval text names the clustering the department's figures carry", {
  with <- interval_engine_join()
  expect_interval_texts(partner_interval_text(with$data, TRUE, "rate"),
                        c("ci_rates", "ci_rates_own_network"), "with a reference")
  alone <- interval_engine_join(reference = FALSE)
  expect_interval_texts(partner_interval_text(alone$data, FALSE, "rate"),
                        c("ci_rates", "ci_rates_own_alone"), "without a reference")
})

test_that("the stored interval texts stand where the data carries none of the engine's workings", {
  stored_join <- partner_interval_text(antibiotic_shape_benchmark_earlier(),
                                       TRUE, "all")
  expect_interval_texts(stored_join, c("ci_rates_stored", "ci_quartiles_stored"),
                        "a stored join")
  stored_ref <- reference_interval_text(antibiotic_shape_reference_stored(),
                                        "all")
  expect_interval_texts(stored_ref, c("ci_rates_stored", "ci_quartiles_stored"),
                        "a stored reference")
})

test_that("the Reference methods texts on intervals follow its confidence-interval flags on engine data", {
  engine_ref <- neoipcr::calculate_reference_data(
    fixture_import_exposure_patients())
  printed <- list(all = c("ci_rates", "ci_quartiles"), pooled = "ci_rates",
                  quartiles = "ci_quartiles", none = character(0))
  for (ci in names(printed)) {
    expect_interval_texts(reference_interval_text(engine_ref, ci),
                          printed[[ci]], ci)
  }
})

# A class or range takes the overall reference's design effect and stores
# none of its own, so engine data of this shape carries no design-effect
# column at all; only the interval flags tell its method (the marker in
# reports/common/interval-flags.R).
test_that("the Reference interval texts hold on engine data without any design effect", {
  class_data <- lapply(antibiotic_shape_reference(), function(member) {
    if (is.data.frame(member)) {
      member[, !grepl("design_effect", names(member)), drop = FALSE]
    } else {
      member
    }
  })
  expect_false(any(vapply(class_data, function(member) {
    is.data.frame(member) && any(grepl("design_effect", names(member)))
  }, logical(1))))
  expect_interval_texts(reference_interval_text(class_data, "all"),
                        c("ci_rates", "ci_quartiles"), "without a design effect")
})
