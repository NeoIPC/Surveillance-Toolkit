# A standing count that is not one number must never stop the render: the
# ratio or share it stands in leaves its figures out, like a missing count,
# and the report keeps printing. Four length-1 counts that are not numbers
# break that in an arithmetic guard, where the count reaches a division or a
# zero comparison:
#   shape 1 a POSIXct, whose division is undefined (an abort);
#   shape 2 a factor, which warns to NA wherever it stands: as the denominator
#     its `> 0` comparison yields NA and trips the guard's `if` ("missing value
#     where TRUE/FALSE needed", an abort), and as the numerator its division
#     warns to NA and prints the figure "NA";
#   shape 3 a length-1 list, whose division is undefined (an abort);
#   shape 4 a character scalar, whose division is undefined (an abort).
# Each is caught by a numeric test on the raw count at the guard, before the
# division and before the zero comparison; `opening_count_printable()` itself
# still admits a formatted figure, which the introduction lists read and
# compare as strings and never divide. Below only pins that a formatted figure
# stays printable through `opening_count_printable()`; the introduction lists'
# own path is pinned unchanged by the introduction-list render in
# test-methods-engine-texts.R, so the numeric test cannot leak into it.

# The shapes, and the guard field each is injected into, one helper per
# report figure the arithmetic guards back.
arithmetic_guard_shapes <- list(
  posixct = as.POSIXct("2026-01-01", tz = "UTC"),
  factor = factor(5L),
  list = list(5L),
  character = "5")

# Read one field the report builds, catching a render that stops. On the
# unfixed helpers a date, a list, or a text count aborts at the division, and
# a factor aborts at the `if` when it is the denominator; the sentinel names
# that, so the assertion below fails on the shape rather than halting the
# block. A factor as the numerator is the one shape that does not stop: its
# division warns to NA and the figure formats to "NA", so that case fails on
# the stray value rather than the sentinel.
read_guard_field <- function(counts, field, sR) {
  tryCatch(suppressWarnings(format_dataset_resources(list(), counts, sR)[[field]]),
           error = function(e) "<render-aborted>")
}

# A sound count list to carry the figure the guard does not inject, so the
# only value a shape disturbs is the one the case aims at.
sound_counts <- function() {
  list(n_departments = 5L, n_patients = 50L, n_enrollments = 50L,
       n_patient_days = 500L, n_surgical_departments = 2L,
       n_surgical_procedures = 3L, n_surgical_patients = 2L)
}

test_that("arithmetic_count_printable reads a raw count that enters arithmetic", {
  local((function() {
    leaked <- c("sR")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    # A number enters arithmetic and passes; one that is not a number, a
    # missing one, a count of two, and the absence of one do not.
    expect_true(arithmetic_count_printable(5L))
    expect_true(arithmetic_count_printable(2.5))
    expect_false(arithmetic_count_printable(NA_integer_))
    expect_false(arithmetic_count_printable(c(1L, 2L)))
    expect_false(arithmetic_count_printable(NULL))
    expect_false(arithmetic_count_printable(integer(0)))
    # The four shapes are not one number, so each fails the numeric test.
    for (shape in names(arithmetic_guard_shapes)) {
      expect_false(arithmetic_count_printable(arithmetic_guard_shapes[[shape]]),
                   info = shape)
    }
    # A formatted figure is printable but is not a raw count to divide: the
    # introduction lists read it as a string, and it never enters arithmetic.
    expect_true(opening_count_printable("12,800"))
    expect_false(arithmetic_count_printable("12,800"))
  })())
})

test_that("the surveillance-period ratio leaves its figure out for every shape", {
  local((function() {
    leaked <- c("sR")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    sR$decimal_mark <<- table_decimal_mark(locale_gt)
    for (shape in names(arithmetic_guard_shapes)) {
      numerator <- modifyList(sound_counts(), list(n_patient_days = arithmetic_guard_shapes[[shape]]))
      denominator <- modifyList(sound_counts(), list(n_patients = arithmetic_guard_shapes[[shape]]))
      expect_identical(read_guard_field(numerator, "averageSurveillancePeriod", sR),
                       NA_character_, info = paste(shape, "as days"))
      expect_identical(read_guard_field(denominator, "averageSurveillancePeriod", sR),
                       NA_character_, info = paste(shape, "as patients"))
    }
    # A sound ratio still prints.
    expect_identical(read_guard_field(sound_counts(), "averageSurveillancePeriod", sR),
                     "10.0", info = "sound ratio")
  })())
})

test_that("the surgical-departments share leaves its figure out for every shape", {
  local((function() {
    leaked <- c("sR")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    sR$decimal_mark <<- table_decimal_mark(locale_gt)
    for (shape in names(arithmetic_guard_shapes)) {
      numerator <- modifyList(sound_counts(), list(n_surgical_departments = arithmetic_guard_shapes[[shape]]))
      denominator <- modifyList(sound_counts(), list(n_departments = arithmetic_guard_shapes[[shape]]))
      expect_identical(read_guard_field(numerator, "proportionOfSurgicalDepartments", sR),
                       NA_character_, info = paste(shape, "as numerator"))
      expect_identical(read_guard_field(denominator, "proportionOfSurgicalDepartments", sR),
                       NA_character_, info = paste(shape, "as denominator"))
    }
    expect_identical(read_guard_field(sound_counts(), "proportionOfSurgicalDepartments", sR),
                     "40.0%", info = "sound share")
  })())
})

test_that("the operated-patients share leaves its figure out for every shape", {
  local((function() {
    leaked <- c("sR")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    sR$decimal_mark <<- table_decimal_mark(locale_gt)
    for (shape in names(arithmetic_guard_shapes)) {
      numerator <- modifyList(sound_counts(), list(n_surgical_patients = arithmetic_guard_shapes[[shape]]))
      denominator <- modifyList(sound_counts(), list(n_patients = arithmetic_guard_shapes[[shape]]))
      expect_identical(read_guard_field(numerator, "proportionOfOperatedPatients", sR),
                       NA_character_, info = paste(shape, "as numerator"))
      expect_identical(read_guard_field(denominator, "proportionOfOperatedPatients", sR),
                       NA_character_, info = paste(shape, "as denominator"))
    }
    expect_identical(read_guard_field(sound_counts(), "proportionOfOperatedPatients", sR),
                     "4.0%", info = "sound share")
  })())
})

test_that("the procedures-per-patient ratio leaves its figure out for every shape", {
  local((function() {
    leaked <- c("sR")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    sR$decimal_mark <<- table_decimal_mark(locale_gt)
    for (shape in names(arithmetic_guard_shapes)) {
      numerator <- modifyList(sound_counts(), list(n_surgical_procedures = arithmetic_guard_shapes[[shape]]))
      denominator <- modifyList(sound_counts(), list(n_surgical_patients = arithmetic_guard_shapes[[shape]]))
      expect_identical(read_guard_field(numerator, "numberOfSurgicalProceduresPerPatient", sR),
                       NA_character_, info = paste(shape, "as numerator"))
      expect_identical(read_guard_field(denominator, "numberOfSurgicalProceduresPerPatient", sR),
                       NA_character_, info = paste(shape, "as denominator"))
    }
    expect_identical(read_guard_field(sound_counts(), "numberOfSurgicalProceduresPerPatient", sR),
                     "1.5", info = "sound ratio")
  })())
})

test_that("the per-infection-type clause block leaves its figures out for every shape", {
  local((function() {
    leaked <- c("sR")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Reference-Report", "none")
    # A shape in any of the three per-type count lists, with the other two
    # sound, keeps the whole clause block out: the totals' zero test and the
    # tested and agent counts' share both divide, so each is the raw count a
    # numeric guard must clear first.
    for (shape in names(arithmetic_guard_shapes)) {
      x <- arithmetic_guard_shapes[[shape]]
      expect_false(agent_type_fields_printable(list(bsi = 40L), list(bsi = 95L),
                                               list(bsi = x)),
                   info = paste(shape, "as total"))
      expect_false(agent_type_fields_printable(list(bsi = 40L), list(bsi = x),
                                               list(bsi = 100L)),
                   info = paste(shape, "as tested"))
      expect_false(agent_type_fields_printable(list(bsi = x), list(bsi = 95L),
                                               list(bsi = 100L)),
                   info = paste(shape, "as with-agent"))
    }
    # Sound counts keep the block.
    expect_true(agent_type_fields_printable(list(bsi = 40L), list(bsi = 95L),
                                            list(bsi = 100L)))
  })())
})
