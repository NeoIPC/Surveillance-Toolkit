# The share of departments that operate must not print Inf or NaN over a zero
# or NA denominator, nor abort over a length-0 slot. The sibling ratios guard
# their denominators; this one does too, and each branch is pinned by a shape
# that goes red without it — positive numerator over zero denominator for the
# `Inf` half, zero over zero for the `NaN` half, each length-0 slot on its own
# for the disjuncts of the absent-shape branch.

test_that("the surgical-departments share is absent when the slot is absent", {
  local((function() {
    leaked <- c("sR")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    sR$decimal_mark <<- table_decimal_mark(locale_gt)
    result <- format_dataset_resources(
      list(),
      list(n_departments = 5L, n_patients = 50L,
           n_enrollments = 50L, n_patient_days = 500L), sR)
    expect_null(result$proportionOfSurgicalDepartments)
  })())
})

test_that("the surgical-departments share prints the share over a positive denominator", {
  local((function() {
    leaked <- c("sR")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    sR$decimal_mark <<- table_decimal_mark(locale_gt)
    result <- format_dataset_resources(
      list(),
      list(n_departments = 5L, n_patients = 50L,
           n_enrollments = 50L, n_patient_days = 500L,
           n_surgical_departments = 2L), sR)
    expect_identical(result$proportionOfSurgicalDepartments, "40.0%")
  })())
})

test_that("the surgical-departments share stands as NA when the department count is zero", {
  local((function() {
    leaked <- c("sR")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    sR$decimal_mark <<- table_decimal_mark(locale_gt)
    result <- format_dataset_resources(
      list(),
      list(n_departments = 0L, n_patients = 0L,
           n_enrollments = 0L, n_patient_days = 0L,
           n_surgical_departments = 0L), sR)
    expect_identical(result$proportionOfSurgicalDepartments, NA_character_)
  })())
})

test_that("the surgical-departments share stands as NA over a zero denominator", {
  local((function() {
    leaked <- c("sR")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    sR$decimal_mark <<- table_decimal_mark(locale_gt)
    result <- format_dataset_resources(
      list(),
      list(n_departments = 0L, n_patients = 50L,
           n_enrollments = 50L, n_patient_days = 500L,
           n_surgical_departments = 2L), sR)
    expect_identical(result$proportionOfSurgicalDepartments, NA_character_)
  })())
})

test_that("the surgical-departments share stands as NA over an NA denominator", {
  local((function() {
    leaked <- c("sR")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    sR$decimal_mark <<- table_decimal_mark(locale_gt)
    result <- format_dataset_resources(
      list(),
      list(n_departments = NA_integer_, n_patients = 50L,
           n_enrollments = 50L, n_patient_days = 500L,
           n_surgical_departments = 2L), sR)
    expect_identical(result$proportionOfSurgicalDepartments, NA_character_)
  })())
})

test_that("the surgical-departments share stands as NA over an NA numerator", {
  local((function() {
    leaked <- c("sR")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    sR$decimal_mark <<- table_decimal_mark(locale_gt)
    result <- format_dataset_resources(
      list(),
      list(n_departments = 5L, n_patients = 50L,
           n_enrollments = 50L, n_patient_days = 500L,
           n_surgical_departments = NA_integer_), sR)
    expect_identical(result$proportionOfSurgicalDepartments, NA_character_)
  })())
})

test_that("the surgical-departments share is the absent shape when the numerator slot is integer(0)", {
  local((function() {
    leaked <- c("sR")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    sR$decimal_mark <<- table_decimal_mark(locale_gt)
    result <- format_dataset_resources(
      list(),
      list(n_departments = 5L, n_patients = 50L,
           n_enrollments = 50L, n_patient_days = 500L,
           n_surgical_departments = integer(0)), sR)
    expect_identical(result$proportionOfSurgicalDepartments, character(0))
  })())
})

test_that("the surgical-departments share is the absent shape when the denominator slot is integer(0)", {
  local((function() {
    leaked <- c("sR")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    sR$decimal_mark <<- table_decimal_mark(locale_gt)
    result <- format_dataset_resources(
      list(),
      list(n_departments = integer(0), n_patients = 50L,
           n_enrollments = 50L, n_patient_days = 500L,
           n_surgical_departments = 2L), sR)
    expect_identical(result$proportionOfSurgicalDepartments, character(0))
  })())
})
