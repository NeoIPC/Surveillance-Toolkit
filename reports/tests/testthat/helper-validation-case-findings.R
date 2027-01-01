# One invented finding for every validation rule and, where a rule's findings
# can be different problems, for every value that tells them apart, as
# `neoipcr::validate()` hands them to the Validation Report: a rule's id and a
# `context` with the fields the rule records, of one row but where the finding
# names several operations. The fields come from neoipcr, so a rule or a field
# that it gains fails here until it has a value.

# A value for each field that a rule records, by its name.
invented_context_values <- function() {
  day <- function(text) as.Date(text)
  list(
    enrolledAt = day("2026-02-01"), occurredAt = day("2026-02-02"),
    admOccurredAt = day("2026-02-01"), endOccurredAt = day("2026-03-10"),
    status = "ACTIVE", enrollment_status = "COMPLETED", end_status = "COMPLETED",
    bsi_status = "ACTIVE", nec_status = "ACTIVE", hap_status = "ACTIVE",
    pro_status = "ACTIVE", ssi_status = "ACTIVE",
    bsiOccurredAt = day("2026-01-20"), necOccurredAt = day("2026-01-20"),
    hapOccurredAt = day("2026-01-20"), proOccurredAt = day("2026-01-20"),
    enrolledAt_this = day("2026-02-01"), endOccurredAt_this = day("2026-03-10"),
    enrolledAt_other = day("2026-03-01"), endOccurredAt_other = day("2026-04-02"),
    patient_days = 30L, patient_days_calculated = 31L, infection_type = "1",
    index = 1L, secondary_bsi = FALSE, name = "Aspergillus impossibilis",
    ab_substance_days = 4L, ab_days = 6L,
    procedure_description = "Invented procedure", procedure_code = "KBF.JK.AA",
    dol = 3L, dol_calc = 4L, los = 3L, los_calc = 4L, dos = 2L,
    days_open = 150L, type = "1", enrolledAt_previous = day("2026-01-02"),
    death_date = day("2026-01-31"), occurredAt_previous = day("2026-01-25"),
    days_between = 8L, device = "cvc", device_days = 0L, count = "cvc_days",
    days = 8L, substance_code = "J01CA04", substance = "Amoxicillin",
    index_other = 2L, days_other = 3L, substance_days = 11L, sec_bsi = "1",
    organisms = 0L, siblings = 1L, gest_age = "25 weeks", findings = 1L,
    imaging_count = 0L, clinical_count = 1L, surgical_count = 0L,
    event_department_key = 1L, enrollment_department_key = 2L,
    department_key = 1L, wound_class = "1", item = "pro_wound_class")
}

# The values that decide which problem a finding of the rule is, one entry for
# each finding. Rule 53's are an entry above the antibiotic days, one above the
# patient days alone, one above both, one on a form without an answer for the
# antibiotic days, and two on a form with 0 of them, one of these above the
# patient days as well. Rules 70 and 72 have one operation and several, rule 71
# several alone, since it reports the operations of one day together.
invented_case_values <- function() {
  operations <- list(
    list(procedure_description = "First operation", procedure_code = "KBF.JK.AA"),
    list(procedure_description = c("First operation", "Second operation", NA),
         procedure_code = c("KBF.JK.AA", "PAM.MK.AA", NA)))
  e <- new.env()
  knitr::purl(report_path("Validation-Report", "_mapping.qmd"), quiet = TRUE,
              output = mapping <- tempfile(fileext = ".R"))
  source(mapping, local = e)
  labels <- e$label_maps(list(
    day_counts = yaml::read_yaml(
      report_path("Validation-Report", "content", "_sR.yaml"))$day_counts))
  counts <- setdiff(names(labels$day_counts), "vs_days")
  list(
    "18" = list(list(patient_days = 30L), list(patient_days = NA_integer_)),
    "20" = list(
      list(secondary_bsi = FALSE, name = "Aspergillus impossibilis"),
      list(secondary_bsi = TRUE, name = "Aspergillus impossibilis"),
      list(secondary_bsi = FALSE, name = NA_character_),
      list(secondary_bsi = TRUE, name = NA_character_),
      list(secondary_bsi = FALSE, name = " ")),
    "52" = list(
      list(substance_code = "J01CA04", substance = "Amoxicillin", days = NA_integer_),
      list(substance_code = "J01CA04", substance = "Amoxicillin", days = 0L),
      list(substance_code = NA_character_, substance = NA_character_, days = 5L)),
    "53" = list(
      list(days = 8L, ab_days = 6L, patient_days = 30L),
      list(days = 32L, ab_days = 35L, patient_days = 30L),
      list(days = 32L, ab_days = 6L, patient_days = 30L),
      list(days = 32L, ab_days = NA_integer_, patient_days = 30L),
      list(days = 8L, ab_days = 0L, patient_days = 30L),
      list(days = 32L, ab_days = 0L, patient_days = 30L)),
    "54" = list(
      list(days = 3L, days_other = 4L, substance_days = 7L),
      list(days = 3L, days_other = 3L, substance_days = 6L),
      list(days = NA_integer_, days_other = 3L, substance_days = 3L)),
    "55" = list(
      list(sec_bsi = "1", organisms = 0L), list(sec_bsi = "0", organisms = 2L),
      list(sec_bsi = "-1", organisms = 1L),
      list(sec_bsi = NA_character_, organisms = 1L)),
    "62" = list(list(ab_days = 6L), list(ab_days = 0L)),
    "70" = operations, "71" = operations[2], "72" = operations,
    "74" = lapply(counts, \(count) list(count = count)),
    "75" = lapply(names(labels$compulsory_answers), \(item) list(item = item)))
}

# The findings themselves: `rule_id`, `context`, and the deciding values as
# one text, for the label of an expectation.
invented_findings <- function() {
  fields <- neoipcr::validation_rule_context_fields()
  values <- invented_context_values()
  cases <- invented_case_values()
  purrr::imap(fields, function(recorded, rule_id) {
    unknown <- setdiff(recorded, names(values))
    if (length(unknown) > 0L)
      rlang::abort(sprintf("rule %s records fields without an invented value: %s",
                           rule_id, paste(unknown, collapse = ", ")))
    of_case <- function(deciding) tibble::tibble(
      rule_id = as.integer(rule_id),
      decided_by = paste(names(deciding), deciding, sep = " = ", collapse = ", "),
      context = list(tibble::as_tibble(
        utils::modifyList(values[recorded], deciding, keep.null = TRUE))))
    dplyr::bind_rows(lapply(cases[[rule_id]] %||% list(list()), of_case))
  }) |>
    dplyr::bind_rows()
}
