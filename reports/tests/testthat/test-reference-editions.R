# The edition set of one whole-range import: splitting the repeated --edition
# specifications out of the raw arguments, the bounds table that turns a slug
# into the engine's edition list, and the refusals an edition set must not be
# combined with. These exercise the same file Generate-ReferenceData.R sources.

# The file lives in the reports' common layer, report_path() of
# helper-report-render.R resolves it from either working directory the suite
# runs in, and the sibling integration file loads it the same way. Sourced
# inside each test, as the other common-layer tests do, so the definitions
# land in the test block's own frame.
edition_helper_load <- function() {
  source(report_path("common", "reference-editions.R"), local = parent.frame())
}

test_that("split_edition_args lifts every repeated --edition spec and keeps the rest", {
  edition_helper_load()
  split <- split_edition_args(c(
    "--file", "out.json",
    "--edition", "overall=a.json",
    "--quiet",
    "--edition", "500-999-g=b.json",
    "--host", "example.org"
  ))
  expect_equal(split$specs, c("overall=a.json", "500-999-g=b.json"))
  expect_equal(split$kept, c("--file", "out.json", "--quiet", "--host", "example.org"))
})

test_that("split_edition_args lifts the --edition=spec form too", {
  edition_helper_load()
  split <- split_edition_args(c("--edition=24-27-weeks=g.json", "--verbose"))
  expect_equal(split$specs, "24-27-weeks=g.json")
  expect_equal(split$kept, "--verbose")
})

test_that("an --edition without a specification is refused", {
  edition_helper_load()
  expect_error(split_edition_args(c("--quiet", "--edition")), "--edition")
})

test_that("an --edition followed by an option is refused, not swallowed", {
  edition_helper_load()
  expect_error(
    split_edition_args(c("--edition", "--quiet", "overall=x.json")),
    "not the option"
  )
  expect_error(
    split_edition_args(c("--edition", "-q", "overall=x.json")),
    "not the option"
  )
})

test_that("the edition table bounds each published class and range, overall unbounded", {
  edition_helper_load()
  expect_null(reference_edition_bounds("overall"))
  expect_equal(
    reference_edition_bounds("500-999-g"),
    list(birth_weight_from = 500L, birth_weight_to = 999L)
  )
  expect_equal(
    reference_edition_bounds("1000-1499-g"),
    list(birth_weight_from = 1000L, birth_weight_to = 1499L)
  )
  expect_equal(
    reference_edition_bounds("24-27-weeks"),
    list(gestational_age_from = 24L, gestational_age_to = 27L)
  )
  expect_equal(
    reference_edition_bounds("28-31-weeks"),
    list(gestational_age_from = 28L, gestational_age_to = 31L)
  )
})

test_that("an unknown edition slug is refused and names the published editions", {
  edition_helper_load()
  msg <- conditionMessage(expect_error(reference_edition_bounds("32-35-weeks")))
  for (slug in reference_edition_slugs()) {
    expect_match(msg, slug, fixed = TRUE,
                 label = paste0("the refusal names the published edition '", slug, "'"))
  }
})

test_that("parse_edition_specs turns each spec into a slug, a path, and the engine's edition", {
  edition_helper_load()
  editions <- parse_edition_specs(c("overall=a.json", "28-31-weeks=b.json"))
  expect_length(editions, 2L)
  expect_equal(editions[[1]]$slug, "overall")
  expect_equal(editions[[1]]$path, "a.json")
  expect_null(editions[[1]]$edition)
  expect_equal(editions[[2]]$slug, "28-31-weeks")
  expect_equal(
    editions[[2]]$edition,
    list(gestational_age_from = 28L, gestational_age_to = 31L)
  )
})

test_that("the same edition named twice is refused", {
  edition_helper_load()
  expect_error(
    parse_edition_specs(c("overall=a.json", "overall=b.json")),
    "overall"
  )
})

test_that("a spec without a path is refused", {
  edition_helper_load()
  expect_error(parse_edition_specs("overall="), "names no output path")
  expect_error(parse_edition_specs("overall"), "form slug=path")
})

test_that("a spec without a slug is refused", {
  edition_helper_load()
  expect_error(parse_edition_specs("=out.json"), "form slug=path")
})

test_that("an edition set refuses an import bound at its edges", {
  edition_helper_load()
  editions <- parse_edition_specs("overall=a.json")
  expect_error(
    validate_edition_set(editions, birth_weight_from = 500),
    "whole-range import"
  )
  expect_error(
    validate_edition_set(editions, gestational_age_to = 31),
    "whole-range import"
  )
})

test_that("an edition set refuses the single --file output it would not write", {
  edition_helper_load()
  editions <- parse_edition_specs("overall=a.json")
  expect_error(
    validate_edition_set(editions, output_file = "out.json"),
    "not combined with --edition"
  )
  # The caller hands this the raw value, before as_null() spells: any value
  # given at all is one the set would not write.
  expect_error(
    validate_edition_set(editions, output_file = "none"),
    "not combined with --edition"
  )
})

test_that("an unbounded edition set without --file passes validation", {
  edition_helper_load()
  editions <- parse_edition_specs(c("overall=a.json",
                                     "500-999-g=b.json"))
  expect_null(validate_edition_set(editions))
})

test_that("an empty edition set always passes validation, the single-dataset build aside", {
  edition_helper_load()
  expect_null(validate_edition_set(list(), birth_weight_from = 500, output_file = "out.json"))
})

test_that("a misspelling of the --edition flag is refused, not absorbed", {
  edition_helper_load()
  expect_error(split_edition_args(c("--editionxyz=1", "--quiet")),
               "no such option")
  expect_error(split_edition_args(c("--editionFoo")), "no such option")
  # The accepted names are exact, but a capitalised near-miss is absorbed by
  # parse_args() as an unknown option and drops its edition just the same.
  expect_error(split_edition_args(c("--Edition", "overall=a.json")),
               "no such option")
  expect_error(split_edition_args(c("--EDITION=overall=a.json")),
               "no such option")
})

test_that("two editions naming one output path are refused, not written over", {
  edition_helper_load()
  expect_error(
    parse_edition_specs(c("overall=out.json", "24-27-weeks=out.json")),
    "one output path"
  )
})

test_that("reference_edition_slugs lists the five slugs, overall first", {
  edition_helper_load()
  expect_equal(reference_edition_slugs(),
               c("overall", "500-999-g", "1000-1499-g", "24-27-weeks",
                 "28-31-weeks"))
})
