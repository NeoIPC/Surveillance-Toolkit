# The Reference opening's surgery counts come from the dataset's count
# slots, not from the surgery table: the two-measure table carries no `n`
# column, so a setup that still pulled `n` from the table's overall row
# aborted every render of a dataset stored with that table.

test_that("the Reference setup reads the surgery counts from the dataset's count slots", {
  local((function() {
    leaked <- c("ia_agent_table", "ref_counts", "reference_data", "sR")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    base <- list(
      n_departments = 5L,
      n_patients = list(total = 100L),
      n_enrollments = list(total = 100L),
      n_patient_days = list(total = 2000L),
      n_patients_with_severe_infection = 3L,
      incidence_density_rate_table = data.frame(
        inf = c("si", "bsi"), n = c(4L, 2L), stringsAsFactors = FALSE),
      n_surgical_departments = 5L,
      n_surgical_patients = data.frame(total = 90L),
      n_surgical_procedures = data.frame(total = 42L),
      n_infections = data.frame(
        inf_type = c("ssi", "bsi"), total = c(7L, 2L),
        stringsAsFactors = FALSE))
    # A dataset stored with the two-measure surgery table: the slot carries
    # the table the report renders, and the count slots stand beside it.
    reference_data <<- modifyList(base, list(
      surgery_rate_table = surgery_engine_fixtures$reference$mixed_quartiles$surgery_rate_table))
    setup_definition("Reference-Report", "ia_agent_table")
    setup_definition("Reference-Report", "ref_counts")
    expect_identical(ref_counts$n_surgical_procedures, 42L)
    expect_identical(ref_counts$n_surgical_patients, 90L)
    # A dataset stored before the two-measure table: the slot holds the
    # single-rate table with its own `n` column, and the count still comes
    # from the count slot the engine stored beside it.
    reference_data <<- modifyList(base, list(
      surgery_rate_table = tibble::tibble(
        pro_cat = factor(c("overall", "neurosurgery")),
        n = c(35L, 7L))))
    setup_definition("Reference-Report", "ia_agent_table")
    setup_definition("Reference-Report", "ref_counts")
    expect_identical(ref_counts$n_surgical_procedures, 42L)
    # A dataset without the table at all still gives its counts from the
    # slots: the opening reads the slots, not the table.
    reference_data <<- modifyList(base, list(surgery_rate_table = NULL))
    setup_definition("Reference-Report", "ia_agent_table")
    setup_definition("Reference-Report", "ref_counts")
    expect_identical(ref_counts$n_surgical_procedures, 42L)
  })())
})
