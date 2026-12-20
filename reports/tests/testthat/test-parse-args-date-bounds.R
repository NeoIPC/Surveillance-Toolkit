# The surveillance-end and reporting-period bounds the title tables
# print arrive through as_date_or_null, which takes ISO yyyy-MM-dd
# only: a missing value, a value outside the pattern, and a pattern
# that names no real day are all refused naming the argument, since
# each would otherwise reach the report as a wrong date or a printed
# "NA". refuse_reversed_dates then refuses a pair whose start is
# later than its end, which would build an empty dataset in silence.

test_that("a missing value in a date argument is refused, naming argument and value", {
  expect_error(as_date_or_null(NA, "surveillance_end_from"),
               'surveillance_end_from" must be a date')
  expect_error(as_date_or_null(NA, "surveillance_end_from"), "NA")
})

test_that("a date string arrives as the date the report prints", {
  expect_identical(as_date_or_null("2024-01-15", "surveillance_end_from"),
                   as.Date("2024-01-15"))
})

test_that("empty and null-like values stay open bounds", {
  expect_null(as_date_or_null(NULL, "surveillance_end_from"))
  expect_null(as_date_or_null(character(0), "surveillance_end_from"))
  expect_null(as_date_or_null("", "surveillance_end_from"))
  expect_null(as_date_or_null("na", "surveillance_end_from"))
})

test_that("a pattern that names no real day is refused with its full message", {
  expect_error(as_date_or_null("2024-02-30", "surveillance_end_from"),
               'surveillance_end_from" must be a date or empty, not "2024-02-30"')
})

test_that("only the ISO yyyy-MM-dd pattern is a date", {
  expect_error(as_date_or_null("15-01-2024", "surveillance_end_from"),
               'surveillance_end_from" must be a date')
  expect_error(as_date_or_null("2024-01-15 extra", "surveillance_end_from"),
               'surveillance_end_from" must be a date')
  expect_error(as_date_or_null("2024-1-5", "surveillance_end_from"),
               'surveillance_end_from" must be a date')
})

test_that("a start date later than its end date is refused naming both", {
  expect_error(
    refuse_reversed_dates(as.Date("2024-09-05"), as.Date("2024-03-12"),
                          "reportingPeriodFrom", "reportingPeriodTo"),
    'reportingPeriodFrom.*reportingPeriodTo.*2024-09-05.*2024-03-12')
})

test_that("an NA bound is refused naming its argument", {
  expect_error(
    refuse_reversed_dates(as.Date(NA), as.Date("2024-09-05"),
                          "reportingPeriodFrom", "reportingPeriodTo"),
    'reportingPeriodFrom" must be a date or empty')
  expect_error(
    refuse_reversed_dates(as.Date("2024-03-12"), as.Date(NA),
                          "reportingPeriodFrom", "reportingPeriodTo"),
    'reportingPeriodTo" must be a date or empty')
})

test_that("a date pair in order, equal, or open on either side stands", {
  expect_null(refuse_reversed_dates(as.Date("2024-03-12"), as.Date("2024-09-05"),
                                    "reportingPeriodFrom", "reportingPeriodTo"))
  expect_null(refuse_reversed_dates(as.Date("2024-03-12"), as.Date("2024-03-12"),
                                    "reportingPeriodFrom", "reportingPeriodTo"))
  expect_null(refuse_reversed_dates(as.Date("2024-03-12"), NULL,
                                    "reportingPeriodFrom", "reportingPeriodTo"))
  expect_null(refuse_reversed_dates(NULL, as.Date("2024-09-05"),
                                    "reportingPeriodFrom", "reportingPeriodTo"))
  expect_null(refuse_reversed_dates(NULL, NULL,
                                    "reportingPeriodFrom", "reportingPeriodTo"))
})
