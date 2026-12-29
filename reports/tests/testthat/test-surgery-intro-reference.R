# The surgical section opens by leading the reader to the surgery table
# through a cross-reference, but the table prints only when the stored dataset
# carries a shape the report renders — otherwise the slot prints the no-data
# or the older-release sentence and the reference would point at nothing.
# Each report therefore computes whether its surgery table prints in its
# _setup.qmd, beside the shape checks the engine texts follow, and derives
# from it and the table's own switch whether its prose may name the table
# (`surgery_prose_names_table`) — the section opens on either surgery
# table's switch, so the dataset gate alone would let the prose name a table
# its switch hides. These tests pin the state against the stored shapes, the
# derivation against the switches, and the choice each prose file makes.
#
#   Rscript reports/tests/run-report-tests.R

collapse_ws <- function(x) {
  gsub("[[:space:]]+", " ", paste(x, collapse = " "))
}

# The prose files print their text through inline R over what the setup left
# in the environment; knitting the file's own lines reads the choice a render
# makes from it.
prose_text <- function(report, file) {
  src <- paste0(readLines(report_path(report, "content", file), warn = FALSE),
                collapse = "\n")
  knitr::knit(text = src, quiet = TRUE)
}

test_that("the Partner Report tells from the stored slot whether its surgery
           table prints", {
  local((function() {
    leaked <- c("benchmark_data", "surgery_table_state")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    # The two-measure shape with patients: the table prints.
    fixture <-
      surgery_engine_fixtures$benchmark$with_reference$surgery_rate_table
    assign("benchmark_data", list(surgery_rate_table = fixture),
           envir = globalenv())
    setup_definition("Partner-Report", "surgery_table_state")
    expect_true(surgery_table_state$printed)
    expect_false(surgery_table_state$older_stored)
    # The same shape recording no operations: a table of empty rows says
    # nothing, so the no-data sentence prints instead.
    no_operations <- dplyr::mutate(
      fixture, n_patients_operated_own = 0L, n_operations_own = 0L)
    assign("benchmark_data", list(surgery_rate_table = no_operations),
           envir = globalenv())
    setup_definition("Partner-Report", "surgery_table_state")
    expect_false(surgery_table_state$printed)
    expect_false(surgery_table_state$older_stored)
    # The single-rate table of an older engine release: the reading names the
    # older release, it neither prints the table nor claims there are none.
    old_shape <- tibble::tibble(
      pro_cat = c("overall", "neurosurgery"),
      n_own = c(30L, 4L),
      rate_own = c(12.5, 8.3),
      ci_lower_own = c(8.0, 1.1), ci_upper_own = c(14.7, 25.5),
      q1_own = c(9.0, 9.0), q2_own = c(11.0, 11.0), q3_own = c(14.0, 14.0))
    assign("benchmark_data", list(surgery_rate_table = old_shape),
           envir = globalenv())
    setup_definition("Partner-Report", "surgery_table_state")
    expect_false(surgery_table_state$printed)
    expect_true(surgery_table_state$older_stored)
    # A dataset stored without the slot at all: the no-data sentence prints.
    assign("benchmark_data", list(), envir = globalenv())
    setup_definition("Partner-Report", "surgery_table_state")
    expect_false(surgery_table_state$printed)
    expect_false(surgery_table_state$older_stored)
  })())
})

test_that("the Reference Report tells from the stored slot whether its surgery
           table prints", {
  local((function() {
    leaked <- c("reference_data", "surgery_table_printed")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    fixture <-
      surgery_engine_fixtures$reference$mixed_quartiles$surgery_rate_table
    assign("reference_data", list(surgery_rate_table = fixture),
           envir = globalenv())
    setup_definition("Reference-Report", "surgery_table_printed")
    expect_true(surgery_table_printed)
    # A slot of any other shape — here the department edition missing the
    # quartile contributors' count — prints the note, as the table's reading
    # has always decided.
    assign("reference_data",
           list(surgery_rate_table =
                  dplyr::select(fixture, -dplyr::any_of(
                    "quartile_departments_share"))),
           envir = globalenv())
    setup_definition("Reference-Report", "surgery_table_printed")
    expect_false(surgery_table_printed)
    assign("reference_data", list(), envir = globalenv())
    setup_definition("Reference-Report", "surgery_table_printed")
    expect_false(surgery_table_printed)
  })())
})

# The section opens on either of the surgery tables' switches
# (`show_section_surgical`), and the Reference Report's opening is included
# outside the `.show()` div that hides the procedure table's file; with that
# switch off and the SSI rate table on, the section stands and the dataset
# still carries the table, so an opening reading the dataset alone would name
# a table the render never prints. Each `_setup.qmd` therefore derives, beside
# its dataset gate, whether the prose may name the procedure table — the
# switch and the dataset read together — and the Reference Report's opening and
# both reports' text on what the table gives choose from that one fact. These
# cases drive the derivation and the prose from it, as a render does, params and
# dataset alike.
test_that("the Partner surgery prose stays silent when its switch leaves the
           table out and the SSI rate table opens the section", {
  local((function() {
    leaked <- c("params", "benchmark_data", "surgery_table_state",
                "surgery_prose_names_table")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    params <<- list(includeSurgicalProcedureRateTable = FALSE,
                    includeSsiRateTable = TRUE)
    assign("benchmark_data",
           list(surgery_rate_table =
                  surgery_engine_fixtures$benchmark$with_reference$surgery_rate_table),
           envir = globalenv())
    # The derivation reads the dataset state as `_setup.qmd` computes it
    # above it, so the harness pulls that first; the switch comes from the
    # params the render feeds.
    setup_definition("Partner-Report", "surgery_table_state")
    setup_definition("Partner-Report", "surgery_prose_names_table")
    expect_false(surgery_prose_names_table)
    # The section's opening says nothing about the table, whatever the switch.
    expect_identical(
      collapse_ws(prose_text("Partner-Report", "_surgery.Rmd")),
      "Surgical interventions in neonates carry inherent infection risks.")
    expect_identical(
      collapse_ws(prose_text("Partner-Report",
                             "_methods-surgical-procedures.Rmd")), "")
    # The switches on, as the report's QMD default has them: the same drive
    # speaks of the table again.
    params <<- list(includeSurgicalProcedureRateTable = TRUE,
                    includeSsiRateTable = TRUE)
    setup_definition("Partner-Report", "surgery_table_state")
    setup_definition("Partner-Report", "surgery_prose_names_table")
    expect_true(surgery_prose_names_table)
    expect_match(
      collapse_ws(prose_text("Partner-Report",
                             "_methods-surgical-procedures.Rmd")),
      "The table gives the share of patients operated on", fixed = TRUE)
  })())
})

test_that("the Reference surgery prose stays silent when its switch leaves the
           table out and the SSI rate table opens the section", {
  local((function() {
    leaked <- c("params", "reference_data", "ref_counts", "dR",
                "show_section_surgical", "surgery_table_printed",
                "surgery_prose_names_table", "surgical_procedures_recorded")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    params <<- list(includeIntroductionTexts = TRUE,
                    includeSurgicalProcedureRateTable = FALSE,
                    includeSsiRateTable = TRUE)
    assign("reference_data",
           list(surgery_rate_table =
                  surgery_engine_fixtures$reference$mixed_quartiles$surgery_rate_table),
           envir = globalenv())
    dR <<- list(numberOfDepartments = 40L, numberOfPatients = 1000L,
                numberOfSurgicalDepartments = 12L,
                proportionOfSurgicalDepartments = "30%",
                numberOfSurgicalPatients = 250L,
                proportionOfOperatedPatients = "25%",
                numberOfSurgicalProceduresPerPatient = 1.4)
    # The prose file prints the sentence the setup assigns, so the harness
    # assembles the sentence as a render does; the render's raw patient count
    # stands beside the formatted figures, as format_dataset_resources leaves
    # them.
    ref_counts <<- list(n_surgical_patients = 250L)
    # The derivation reads the print state as `_setup.qmd` computes it above
    # it, so the harness pulls that first; the switch comes from the params
    # the render feeds.
    setup_definition("Reference-Report", "surgery_table_printed")
    setup_definition("Reference-Report", "surgery_prose_names_table")
    expect_false(surgery_prose_names_table)
    setup_definition("Reference-Report", "show_section_surgical")
    setup_definition("Reference-Report", "surgical_procedures_recorded")
    note <- prose_text("Reference-Report", "_surgery.Rmd")
    expect_no_match(collapse_ws(note), "@tbl-surgical-procedure-rates",
                    fixed = TRUE)
    expect_match(collapse_ws(note), "12 of the 40 departments", fixed = TRUE)
    expect_match(collapse_ws(note), "operated on.", fixed = TRUE)
    expect_no_match(collapse_ws(note), "surgery_prose_names_table",
                    fixed = TRUE)
    params <<- list(includeIntroductionTexts = TRUE,
                    includeSurgicalProcedureRateTable = TRUE,
                    includeSsiRateTable = TRUE)
    setup_definition("Reference-Report", "surgery_table_printed")
    setup_definition("Reference-Report", "surgery_prose_names_table")
    expect_true(surgery_prose_names_table)
    setup_definition("Reference-Report", "show_section_surgical")
    setup_definition("Reference-Report", "surgical_procedures_recorded")
    shown <- prose_text("Reference-Report", "_surgery.Rmd")
    expect_match(collapse_ws(shown), "operated on (@tbl-surgical-procedure-rates).",
                 fixed = TRUE)
  })())
})

test_that("both reports say what the surgery table gives only where it prints", {
  for (report in c("Partner-Report", "Reference-Report")) {
    local((function() {
      leaked <- c("surgery_prose_names_table")
      on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
      install_render_setup(report, "none")
      surgery_prose_names_table <<- TRUE
      expect_identical(
        collapse_ws(prose_text(report, "_methods-surgical-procedures.Rmd")),
        collapse_ws(sR$methods$surgical_procedures), info = report)
      # Neither the gate's own words nor a null come into the text: the inline
      # expression evaluated, it did not pass through.
      surgery_prose_names_table <<- FALSE
      expect_identical(
        collapse_ws(prose_text(report, "_methods-surgical-procedures.Rmd")),
        "", info = report)
    })())
  }
})

test_that("the Reference surgery opening names the table only where it prints", {
  local((function() {
    leaked <- c("params", "reference_data", "ref_counts", "dR",
                "show_section_surgical", "surgery_table_printed",
                "surgery_prose_names_table", "surgical_procedures_recorded")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    # Placeholders only: the opening's choice of the cross-reference depends
    # on the print state alone, and these are the figures its own sentence
    # carries around it. The prose prints the sentence the setup assigns, so
    # the harness assembles it as a render does: the print gate and the
    # prose derivation read from the stored table.
    params <<- list(includeIntroductionTexts = TRUE,
                    includeSurgicalProcedureRateTable = TRUE,
                    includeSsiRateTable = TRUE)
    setup_definition("Reference-Report", "show_section_surgical")
    ref_counts <<- list(n_surgical_patients = 250L)
    dR <<- list(numberOfDepartments = 40L, numberOfPatients = 1000L,
                numberOfSurgicalDepartments = 12L,
                proportionOfSurgicalDepartments = "30%",
                numberOfSurgicalPatients = 250L,
                proportionOfOperatedPatients = "25%",
                numberOfSurgicalProceduresPerPatient = 1.4)
    # The engine's two-measure table stands in the dataset: the print gate
    # reads its shape, and the prose derives the reference from gate and
    # switch together.
    assign("reference_data", list(
      surgery_rate_table =
        surgery_engine_fixtures$reference$mixed_quartiles$surgery_rate_table),
      envir = globalenv())
    setup_definition("Reference-Report", "surgery_table_printed")
    expect_true(surgery_table_printed)
    setup_definition("Reference-Report", "surgery_prose_names_table")
    expect_true(surgery_prose_names_table)
    setup_definition("Reference-Report", "surgical_procedures_recorded")
    shown <- prose_text("Reference-Report", "_surgery.Rmd")
    # The table stands absent from the stored dataset: the same switches and
    # the same section, and no reference in the sentence.
    assign("reference_data", list(), envir = globalenv())
    setup_definition("Reference-Report", "surgery_table_printed")
    expect_false(surgery_table_printed)
    setup_definition("Reference-Report", "surgery_prose_names_table")
    expect_false(surgery_prose_names_table)
    setup_definition("Reference-Report", "surgical_procedures_recorded")
    note <- prose_text("Reference-Report", "_surgery.Rmd")
    # The clause that carries the reference is the catalogue's, so a
    # translator owns its space and parentheses; its shape is pinned here.
    clause <- sR[["tbl-surgical-procedure-rates"]]$opening_cross_reference
    expect_match(clause, "^ \\(@tbl-surgical-procedure-rates\\)$")
    # And the printed sentence carries it detached from the word before it,
    # closing on the period — not merely somewhere in the sentence.
    expect_match(collapse_ws(shown), "operated on (@tbl-surgical-procedure-rates).",
                 fixed = TRUE)
    expect_no_match(collapse_ws(note), "@tbl-surgical-procedure-rates",
                    fixed = TRUE)
    # The sentence closes on its period where the reference stood: the
    # omission leaves no gap behind.
    expect_match(collapse_ws(note), "operated on.", fixed = TRUE)
    # The counts the sentence carries stand in both states.
    expect_match(collapse_ws(note), "12 of the 40 departments", fixed = TRUE)
    # The gate's own words stay out of the text in both states: the inline
    # expression evaluated, it did not pass through.
    expect_no_match(collapse_ws(note), "surgery_prose_names_table",
                    fixed = TRUE)
    expect_no_match(collapse_ws(note), "NULL", fixed = TRUE)
    expect_no_match(collapse_ws(shown), "surgery_prose_names_table",
                    fixed = TRUE)
  })())
})

test_that("the Reference surgery opening leaves its sentence out when the
           dataset carries no surgery", {
  local((function() {
    leaked <- c("params", "reference_data", "ref_counts", "dR",
                "show_section_surgical", "surgery_table_printed",
                "surgery_prose_names_table", "surgical_procedures_recorded")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    # The switches ask for the section and its texts, but the dataset holds
    # no surgery table and its resources no surgery counts: the opening
    # leaves its sentence out whole — the section opens with the note the
    # table's place carries, and no "NA" stands where a figure was. The
    # summary's count slot is seeded at NA, the shape a stored slot with no
    # value reads as, so the assignment's own reads resolve: the sentence
    # falls silent on the helper's guard over the missing figures.
    params <<- list(includeIntroductionTexts = TRUE,
                    includeSurgicalProcedureRateTable = TRUE,
                    includeSsiRateTable = FALSE)
    assign("reference_data", list(), envir = globalenv())
    ref_counts <<- list(n_surgical_patients = NA_integer_)
    dR <<- list(numberOfDepartments = "5", numberOfPatients = "40")
    setup_definition("Reference-Report", "surgery_table_printed")
    setup_definition("Reference-Report", "surgery_prose_names_table")
    expect_false(surgery_prose_names_table)
    setup_definition("Reference-Report", "show_section_surgical")
    expect_true(show_section_surgical)
    expect_identical(as.character(
      setup_definition("Reference-Report", "surgical_procedures_recorded")),
      "")
    silence <- prose_text("Reference-Report", "_surgery.Rmd")
    expect_equal(trimws(silence), "")
    expect_no_match(silence, "NA", fixed = TRUE)
  })())
})
