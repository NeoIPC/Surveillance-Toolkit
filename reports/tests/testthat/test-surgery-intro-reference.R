# The surgical section opens by leading the reader to the surgery table
# through a cross-reference, but the table prints only when the stored dataset
# carries a shape the report renders — otherwise the slot prints the no-data
# or the older-release sentence and the reference would point at nothing.
# Each report therefore computes whether its surgery table prints in its
# _setup.qmd, beside the shape checks the engine texts follow, and the prose
# files print the reference from that state alone. These tests pin the state
# against the stored shapes and the choice each prose file makes from it.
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

test_that("the Partner surgery introduction names the table only where it
           prints", {
  local((function() {
    leaked <- c("surgery_table_state")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    surgery_table_state <<- list(printed = TRUE, older_stored = FALSE)
    shown <- prose_text("Partner-Report",
                        "_tbl-intro-surgical-procedure.Rmd")
    surgery_table_state <<- list(printed = FALSE, older_stored = FALSE)
    note <- prose_text("Partner-Report",
                       "_tbl-intro-surgical-procedure.Rmd")
    expect_match(collapse_ws(shown), "@tbl-surgical-procedure-rates",
                 fixed = TRUE)
    expect_match(collapse_ws(shown), "share of patients operated on",
                 fixed = TRUE)
    # The reference is the only difference between the states: the case-mix
    # prose stands whether or not the table prints.
    expect_match(collapse_ws(note), "surgical case mix", fixed = TRUE)
    expect_match(collapse_ws(shown), "surgical case mix", fixed = TRUE)
    expect_no_match(collapse_ws(note), "@tbl-surgical-procedure-rates",
                    fixed = TRUE)
    # Neither state leaks the gate's own words or a null into the text: the
    # inline expression evaluated, it did not pass through.
    expect_no_match(collapse_ws(note), "surgery_table_state", fixed = TRUE)
    expect_no_match(collapse_ws(note), "NULL", fixed = TRUE)
    expect_no_match(collapse_ws(shown), "surgery_table_state", fixed = TRUE)
  })())
})

test_that("the Partner surgery section announces its measures only where the
           table prints", {
  local((function() {
    leaked <- c("surgery_table_state")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    surgery_table_state <<- list(printed = TRUE, older_stored = FALSE)
    shown <- prose_text("Partner-Report", "_surgery.Rmd")
    surgery_table_state <<- list(printed = FALSE, older_stored = FALSE)
    note <- prose_text("Partner-Report", "_surgery.Rmd")
    # The announcement of the two measures stands only where the subsection
    # can carry them: where the table does not print, the section must not
    # promise a presentation its note replaces.
    expect_match(collapse_ws(shown), "following subsection presents",
                 fixed = TRUE)
    expect_no_match(collapse_ws(note), "following subsection presents",
                    fixed = TRUE)
    # The general risk sentence is no promise about the table and stays in
    # both states.
    expect_match(collapse_ws(note), "carry inherent infection risks",
                 fixed = TRUE)
    expect_match(collapse_ws(shown), "carry inherent infection risks",
                 fixed = TRUE)
    # The gate's own words stay out of the text in both states.
    expect_no_match(collapse_ws(note), "surgery_table_state", fixed = TRUE)
    expect_no_match(collapse_ws(note), "NULL", fixed = TRUE)
    expect_no_match(collapse_ws(shown), "surgery_table_state", fixed = TRUE)
  })())
})

test_that("the Reference surgery opening names the table only where it prints", {
  local((function() {
    leaked <- c("dR", "surgery_table_printed")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    # Placeholders only: the opening's choice of the cross-reference depends
    # on the print state alone, and these are the figures its own sentence
    # carries around it.
    dR <<- list(numberOfDepartments = 40L, numberOfPatients = 1000L,
                numberOfSurgicalDepartments = 12L,
                proportionOfSurgicalDepartments = "30%",
                numberOfSurgicalPatients = 250L,
                proportionOfOperatedPatients = "25%",
                numberOfSurgicalProceduresPerPatient = 1.4)
    surgery_table_printed <<- TRUE
    shown <- prose_text("Reference-Report", "_surgery.Rmd")
    surgery_table_printed <<- FALSE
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
    expect_no_match(collapse_ws(note), "surgery_table_printed", fixed = TRUE)
    expect_no_match(collapse_ws(note), "NULL", fixed = TRUE)
    expect_no_match(collapse_ws(shown), "surgery_table_printed", fixed = TRUE)
  })())
})
