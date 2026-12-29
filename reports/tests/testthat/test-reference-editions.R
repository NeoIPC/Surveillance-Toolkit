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
  # The accepted names are exact, but a capitalized near-miss is absorbed by
  # parse_args() as an unknown option and drops its edition just the same.
  expect_error(split_edition_args(c("--Edition", "overall=a.json")),
               "no such option")
  expect_error(split_edition_args(c("--EDITION=overall=a.json")),
               "no such option")
})

test_that("two editions naming one output path are refused, not written over", {
  edition_helper_load()
  # However the path is spelled, in a folder that does not exist yet.
  for (again in c("new/out.json", "new/./out.json", "other/../new/out.json",
                  "New/OUT.json", file.path(getwd(), "new/out.json"))) {
    expect_error(
      parse_edition_specs(c("overall=new/out.json",
                            paste0("24-27-weeks=", again))),
      "one output path", info = again)
  }
  expect_length(
    parse_edition_specs(c("overall=new/out.json", "24-27-weeks=other/out.json")),
    2L)
})

test_that("split_edition_args lifts the twins apart from the editions", {
  edition_helper_load()
  args <- c("--edition", "overall=a.json", "--unwithheld-twin", "overall=b.json",
            "--unwithheld-twin=24-27-weeks=c.json", "--quiet")
  editions <- split_edition_args(args)
  expect_identical(editions$specs, "overall=a.json")
  twins <- split_edition_args(editions$kept, option = "--unwithheld-twin")
  expect_identical(twins$specs, c("overall=b.json", "24-27-weeks=c.json"))
  expect_identical(twins$kept, "--quiet")
  expect_error(
    split_edition_args(c("--unwithheld-twins", "overall=b.json"),
                       option = "--unwithheld-twin"),
    "no such option")
})

test_that("a twin needs its edition, and a path that no published dataset has", {
  edition_helper_load()
  editions <- parse_edition_specs(c("overall=out/a.json", "24-27-weeks=out/b.json"))
  twins <- function(...) parse_edition_specs(c(...))
  expect_null(validate_edition_twins(
    twins("overall=audit/a.UNWITHHELD.json"), editions))
  expect_null(validate_edition_twins(list(), editions))
  expect_error(validate_edition_twins(
    twins("28-31-weeks=audit/c.UNWITHHELD.json"), editions),
    "without its edition")
  # The name says what the file holds, whoever names it.
  expect_error(validate_edition_twins(twins("overall=audit/a.json"), editions),
               "must contain UNWITHHELD")
  # Whichever published dataset the path belongs to, and however it is written:
  # a file that does not exist yet keeps the case that it is given in.
  published <- withr::local_tempdir()
  editions <- parse_edition_specs(paste0(
    "overall=", published, "/a.UNWITHHELD.json"))
  for (path in c(file.path(published, "a.UNWITHHELD.json"),
                 file.path(published, "..", basename(published), "a.UNWITHHELD.json"),
                 file.path(published, "A.UNWITHHELD.JSON"))) {
    expect_error(validate_edition_twins(twins(paste0("overall=", path)), editions),
                 "path of a published dataset", info = path)
  }
})

test_that("the bounds of a single report become the engine's edition, as they were given", {
  edition_helper_load()
  expect_null(reference_edition_from_bounds())
  expect_identical(reference_edition_from_bounds(gestational_age_from = 24),
                   list(gestational_age_from = 24))
  # Bounds of no published report are taken as well.
  expect_identical(reference_edition_from_bounds(0, 499),
                   list(birth_weight_from = 0, birth_weight_to = 499))
  for (bad in list(-1, 500.5, "many", NA, c(1, 2))) {
    expect_error(reference_edition_from_bounds(birth_weight_from = bad),
                 "is no bound of")
  }
  expect_error(reference_edition_from_bounds(birth_weight_from = 999,
                                             birth_weight_to = 500),
               "lies above the upper bound")
  expect_error(reference_edition_from_bounds(gestational_age_from = 31,
                                             gestational_age_to = 28),
               "lies above the upper bound")
  # Both bounds belong to the range, which can be of a single week.
  expect_identical(reference_edition_from_bounds(gestational_age_from = 24,
                                                 gestational_age_to = 24),
                   list(gestational_age_from = 24, gestational_age_to = 24))
})

test_that("a dataset is recognized as its report's by the bounds it stores", {
  edition_helper_load()
  slug_of <- function(...) {
    reference_edition_slug_of(
      list(metadata = list(
        dataset_options = list(...),
        effective_analysis_period_is_whole_range_import = TRUE),
        withheld = data.frame(cell = integer())))
  }
  for (slug in reference_edition_slugs()) {
    bounds <- lapply(reference_edition_bounds(slug), as.numeric)
    expect_identical(do.call(slug_of, c(rev(bounds), include_test_data = FALSE)),
                     slug)
  }
  expect_identical(slug_of(birth_weight_from = 500L), "other")
  expect_identical(slug_of(birth_weight_from = 500L, birth_weight_to = 998L),
                   "other")
  expect_identical(slug_of(birth_weight_from = 500L, birth_weight_to = 999L,
                           gestational_age_from = 24L), "other")
})

test_that("bounds alone make no published report of a dataset", {
  edition_helper_load()
  stored <- function(bounds, ...) {
    list(metadata = list(dataset_options = bounds, ...))
  }
  class_bounds <- reference_edition_bounds("500-999-g")
  # Calculated from an import of the class's patients alone, by a release that
  # stored no index of withheld cells and by one that did.
  whole_range <- stored(class_bounds,
                        effective_analysis_period_is_whole_range_import = TRUE)
  index <- list(withheld = data.frame(cell = integer()))
  expect_identical(reference_edition_slug_of(whole_range), "other")
  expect_identical(
    reference_edition_slug_of(c(stored(class_bounds), index)), "other")
  expect_identical(
    reference_edition_slug_of(c(whole_range, index)), "500-999-g")
  # The overall report of such a release stays what it is.
  expect_identical(reference_edition_slug_of(stored(list())), "overall")
  for (bounds in list(class_bounds, list())) {
    twin <- c(stored(bounds, edition_withholding = "unwithheld"),
              list(withheld = data.frame(cell = integer())))
    expect_identical(reference_edition_slug_of(twin), "unwithheld")
    expect_error(refuse_unwithheld_dataset(twin),
                 class = "neoipc_unwithheld_dataset")
  }
  expect_null(refuse_unwithheld_dataset(stored(class_bounds)))
})

test_that("the report's own import hands the bounds to the calculation alone", {
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup("Reference-Report", "none")
  given <- params
  seen <- new.env()
  testthat::local_mocked_bindings(
    import_dhis2 = function(connection_options, dataset_options) {
      seen$options <- dataset_options
      "the import"
    },
    calculate_reference_data = function(x, edition = NULL, ...) {
      seen$import <- x
      seen$edition <- edition
      list(metadata = list(
        dataset_options = edition,
        effective_analysis_period_is_whole_range_import = TRUE),
        withheld = data.frame(cell = integer()))
    },
    .package = "neoipcr")
  render_import <- function(...) {
    params <<- modifyList(given, list(...))
    setup_chunk("Reference-Report", "Importing data")
  }
  render_import(gestationWeeksFrom = 24, gestationWeeksTo = 27)
  expect_identical(seen$import, "the import")
  expect_equal(seen$edition, reference_edition_bounds("24-27-weeks"))
  bounded <- unlist(seen$options[grepl("birth_weight|gestational_age",
                                       names(seen$options))])
  expect_true(all(is.na(bounded)))
  expect_no_warning(render_import(birthWeightFrom = 500, birthWeightTo = 999))
  expect_equal(seen$edition, reference_edition_bounds("500-999-g"))
  render_import()
  expect_null(seen$edition)
  expect_warning(render_import(birthWeightFrom = 500, birthWeightTo = 1099),
                 "Do not publish it or its report", fixed = TRUE)

  # A neoipcr that does not withhold in a class: the import, which such a run
  # would pay for, does not start. The overall report needs no such neoipcr.
  testthat::local_mocked_bindings(
    calculate_reference_data = function(x, ...) {
      force(x)
      list(metadata = list(dataset_options = list()))
    },
    .package = "neoipcr")
  seen$options <- NULL
  expect_error(render_import(birthWeightFrom = 500, birthWeightTo = 999),
               "The one loaded does not")
  expect_null(seen$options)
  render_import()
  expect_false(is.null(seen$options))
})

test_that("a report from a stored dataset of no published report says so", {
  before <- ls(globalenv())
  path <- withr::local_tempfile(fileext = ".json")
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup("Reference-Report", "none")
  given <- params
  render_stored <- function(birth_weight_to) {
    writeLines(jsonlite::serializeJSON(list(
      metadata = list(
        dataset_options = list(birth_weight_from = 500,
                               birth_weight_to = birth_weight_to),
        effective_analysis_period_is_whole_range_import = TRUE),
      withheld = data.frame(cell = integer()))), path)
    params <<- modifyList(given, list(referenceDataFile = path))
    setup_chunk("Reference-Report", "Importing data")
  }
  expect_no_warning(render_stored(999))
  expect_warning(render_stored(1099), "Do not publish it or its report",
                 fixed = TRUE)
})

test_that("the report refuses an unwithheld twin before it reads a figure from it", {
  before <- ls(globalenv())
  path <- withr::local_tempfile(fileext = ".json")
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  writeLines(jsonlite::serializeJSON(list(
    metadata = list(edition_withholding = "unwithheld", dataset_options = list()))),
    path)
  install_render_setup("Reference-Report", "none")
  params <<- modifyList(params, list(referenceDataFile = path))
  expect_error(setup_chunk("Reference-Report", "Importing data"),
               "unwithheld twin of a published one")
})

test_that("neoipcr calculates the same dataset from a report's bounds as from its published edition", {
  edition_helper_load()
  import <- fixture_import_repeated_network()
  calculated <- function(edition) {
    dataset <- neoipcr::calculate_reference_data(import, edition = edition,
                                                 use_cache = FALSE)
    dataset$metadata$calculated <- NULL
    dataset
  }
  # One of each division: each calculation takes its time.
  for (slug in c("500-999-g", "28-31-weeks")) {
    bounds <- reference_edition_bounds(slug)
    # As the command line and Quarto hand them over.
    given <- lapply(bounds, as.numeric)
    single <- calculated(do.call(reference_edition_from_bounds, given))
    expect_equal(single, calculated(bounds), info = slug)
    # Both kinds of figures are compared, withheld ones and printed ones.
    expect_gt(nrow(single$withheld), 0L)
    expect_false(all(is.na(single$dev_ass_incidence_density_rate_table$pooled)))
    # A dataset that neoipcr really makes is taken for the report it is.
    expect_identical(reference_edition_slug_of(single), slug)
  }
})

test_that("a Partner Report's file is named by the bounds of its reference", {
  edition_helper_load()
  reference <- function(...) {
    structure(list(metadata = list(dataset_options = list(...))),
              class = c("neoipcr_ref_ds", "neoipcr_rep_ds"))
  }
  # A published report's bounds give its slug.
  for (slug in reference_edition_slugs()) {
    expect_identical(
      compared_reference_name(
        do.call(reference, as.list(reference_edition_bounds(slug)))), slug)
  }
  expect_identical(compared_reference_name(reference(birth_weight_from = 1500)),
                   "from-1500-g")
  expect_identical(compared_reference_name(reference(birth_weight_to = 499L)),
                   "to-499-g")
  expect_identical(
    compared_reference_name(reference(
      birth_weight_from = 500, birth_weight_to = 999,
      gestational_age_from = 24, gestational_age_to = 27)),
    "500-999-g.24-27-weeks")
  # A department's own bounds are none of its reference.
  own <- reference(birth_weight_from = 500, birth_weight_to = 999)
  compared <- structure(
    list(metadata = list(own = own$metadata, ref = reference()$metadata)),
    class = "neoipcr_bnch_ds")
  expect_identical(compared_reference_name(compared), "overall")
  compared$metadata$ref <- own$metadata
  expect_identical(compared_reference_name(compared), "500-999-g")
  class(own) <- "neoipcr_rep_ds"
  expect_identical(compared_reference_name(own), "none")
})

test_that("reference_edition_slugs lists the five slugs, overall first", {
  edition_helper_load()
  expect_equal(reference_edition_slugs(),
               c("overall", "500-999-g", "1000-1499-g", "24-27-weeks",
                 "28-31-weeks"))
})
