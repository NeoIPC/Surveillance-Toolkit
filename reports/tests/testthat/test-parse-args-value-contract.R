# The shared coercion helpers back every argument that reaches the
# report layer. An empty value is taken as absent: the coercions
# return NULL for it, an open bound; a missing value is instead
# refused naming the argument it came from, rather than dying in a
# base comparison. A numeric argument is refused naming it when what
# stands there is no number, a flag stands only for a boolean — never
# for a date, a number or text — and a CLI value is single-valued:
# one of more than one element is refused naming its argument.

long_map <- list("date-from" = "surveillance_end_from")
short_map <- list(d = "surveillance_end_from")

test_that("an empty right-hand side parses as an empty value in the long form", {
  long <- parse_args(c("--date-from="), long_map)
  expect_identical(long$surveillance_end_from, "")
})

test_that("an empty right-hand side parses as an empty value in the short form", {
  short <- parse_args(c("-d="), list(), short_map)
  expect_identical(short$surveillance_end_from, "")
})

test_that("a value keeps everything after its first equal sign", {
  long <- parse_args(c("--file=a=b.json"), list(), short_map)
  expect_identical(long$file, "a=b.json")
})

test_that("an empty right-hand side reaches the coercions as an open bound", {
  long <- parse_args(c("--date-from="), long_map)
  expect_null(as_date_or_null(long$surveillance_end_from, "surveillance_end_from"))
})

test_that("an empty short-form right-hand side reaches the coercions as an open bound", {
  short <- parse_args(c("-d="), list(), short_map)
  expect_null(as_date_or_null(short$surveillance_end_from, "surveillance_end_from"))
})

test_that("a character missing value is refused naming the argument", {
  expect_error(as_null(NA_character_, "patientId"), 'patientId" must be text')
  expect_error(as_date_or_null(NA_character_, "surveillance_end_from"),
               'surveillance_end_from" must be a date')
  expect_error(as_bool(NA_character_, FALSE, "includeTestData"),
               'includeTestData" must be a boolean')
  expect_error(as_number_or_null(NA_character_, "birthWeightFrom"),
               'birthWeightFrom" must be a number')
  expect_error(as_vector_or_null(NA_character_, "unitCodes"),
               'unitCodes" must be text')
})

test_that("a logical missing value is refused by every coercion", {
  expect_error(as_null(NA, "file"), 'file" must be text')
  expect_error(as_bool(NA, FALSE, "includeTestData"),
               'includeTestData" must be a boolean')
  expect_error(as_number_or_null(NA, "birthWeightFrom"),
               'birthWeightFrom" must be a number')
  expect_error(as_vector_or_null(NA, "unitCodes"), 'unitCodes" must be text')
})

test_that("empty values are absent for every coercion", {
  expect_null(as_null("", "file"))
  expect_identical(as_bool("", FALSE, "includeTestData"), FALSE)
  expect_null(as_number_or_null("", "birthWeightFrom"))
  expect_null(as_vector_or_null("", "unitCodes"))
})

test_that("a boolean flag passes the coercions unchanged", {
  expect_true(as_bool(TRUE, FALSE, "includeTestData"))
})

test_that("a flag is refused where a date, a number or text is expected", {
  expect_error(as_date_or_null(TRUE, "surveillance_end_from"),
               'surveillance_end_from" must be a date')
  expect_error(as_number_or_null(TRUE, "birthWeightFrom"),
               'birthWeightFrom" must be a number')
  expect_error(as_vector_or_null(TRUE, "unitCodes"), 'unitCodes" must be text')
})

test_that("a value that is no number is refused naming the argument", {
  expect_error(as_number_or_null("abc", "birthWeightFrom"),
               'birthWeightFrom" must be a number')
})

test_that("a value of more than one element is refused naming the argument", {
  expect_error(as_null(c("a", "b"), "file"), 'file" must be a single value')
  expect_error(as_bool(c(TRUE, TRUE), FALSE, "includeTestData"),
               'includeTestData" must be a single value')
  expect_error(as_date_or_null(c("2024-03-12", "2024-09-05"),
                               "surveillance_end_from"),
               'surveillance_end_from" must be a single value')
  expect_error(as_number_or_null(c(2000, 2500), "birthWeightFrom"),
               'birthWeightFrom" must be a single value')
  expect_error(as_vector_or_null(c("KE", "NA"), "countries"),
               'countries" must be a single value')
})

test_that("a word that is no boolean is refused, not defaulted", {
  expect_error(as_bool("yesx", FALSE, "includeTestData"),
               'includeTestData" must be a boolean')
  expect_error(as_bool("2", FALSE, "includeTestData"),
               'includeTestData" must be a boolean')
})

test_that("a boolean word is told from a file path", {
  expect_true(is_bool_word("yes"))
  expect_true(is_bool_word("0"))
  expect_true(is_bool_word(TRUE))
  expect_false(is_bool_word("exceptions.csv"))
  expect_false(is_bool_word("NA"))
  expect_false(is_bool_word(NULL))
  expect_false(is_bool_word(NA))
})

test_that("a country list reads NA as the code it is", {
  expect_identical(as_vector_or_null("NA", "countries"), "NA")
  expect_identical(as_vector_or_null("KE,NA", "countries"), c("KE", "NA"))
})

test_that("a list of separators alone is refused naming the argument", {
  expect_error(as_vector_or_null(",", "countries"),
               'countries" must be a comma-separated list')
  expect_error(as_vector_or_null(" , ", "countries"),
               'countries" must be a comma-separated list')
})
