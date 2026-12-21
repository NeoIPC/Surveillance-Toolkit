# The overall reference's per-department quartiles of patient records and
# of patient-days: overview_quartiles() stands them from 5 departments —
# below 5, a quartile can be one named department's count — and only where
# the dataset stores the triple. The engine computes the triple for every
# reference dataset, whatever its division; a class or range edition prints
# neither line, so the edition decides, not what the dataset stores. The
# introduction list words both lines where the fields ride and prints
# neither without them; that rendering stands with the list's other states
# in `test-methods-engine-texts.R`.
#
# The helpers reach these direct calls from the common directory, the way
# the render's own setup loads them; the block takes them out again so the
# file never leaves them standing for the files that run after it.
with_overview_helpers <- function(code) {
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  suppressMessages(source("../../common/helpers.R"))
  code
}

test_that("the overview quartiles stand from 5 departments and where the dataset stores them", {
  with_overview_helpers(local((function() {
    store <- list(total = 210L, q1 = 2L, q2 = 7L, q3 = 15L)
    expect_identical(overview_quartiles(store, 5L), store[c("q1", "q2", "q3")])
    expect_identical(overview_quartiles(store, 9L), store[c("q1", "q2", "q3")])
    expect_null(overview_quartiles(store, 4L))
    expect_null(overview_quartiles(store, NA_integer_))
    expect_null(overview_quartiles(store, character(0)))
    expect_null(overview_quartiles(list(total = 210L), 9L))
    expect_null(overview_quartiles(NULL, 9L))
  })()))
})

# A range edition keeps both lines out whatever the dataset holds: the
# engine stores the quartile triple in every reference dataset — the entry
# of a five-department pool, one row, standing here in the tibble the
# engine returns — so a "1000–1499 g" edition of 5 departments must print
# no quartile line either.
test_that("a range edition keeps the overview quartiles out whatever the dataset stores", {
  with_overview_helpers(local((function() {
    engine_store <- tibble::tibble(
      total = 210L, pooled_mean = 84L, q1 = 2L, q2 = 7L, q3 = 15L,
      quartile_departments = 5L)
    expect_identical(
      overview_quartiles(engine_store, 5L, range_edition = FALSE),
      engine_store[c("q1", "q2", "q3")])
    expect_null(overview_quartiles(engine_store, 5L, range_edition = TRUE))
    expect_null(overview_quartiles(engine_store, 9L, range_edition = TRUE))
  })()))
})

# The edition the dataset carries, not what a caller passes: the reference
# setup decides overview_range_edition from the birth-weight and gestation
# bounds stored in the dataset's own metadata options — the source that
# answers in both render modes, since a stored referenceDataFile arrives
# without the caller's bounds — and only that flag keeps a class or range
# edition's stored quartiles out of the introduction. The harness reads the
# one setup assignment the way the render's setup computes it, over each
# shape a stored bound takes; a flag that read the invocation's params
# instead, or the wrong gestation key, or flattened the bounds so a
# length-one guard could never fire, reads a wrong flag here rather than
# printing no quartile line in a stored range edition.
test_that("the reference setup reads the range edition from the dataset's own bounds", {
  local((function() {
    had_ref <- exists("reference_data", envir = globalenv())
    old_ref <- if (had_ref) get("reference_data", envir = globalenv())
    on.exit({
      if (had_ref) assign("reference_data", old_ref, envir = globalenv())
      else suppressWarnings(rm("reference_data", envir = globalenv()))
      if (exists("overview_range_edition", envir = globalenv()))
        rm("overview_range_edition", envir = globalenv())
    })
    edition <- function(opts) {
      assign("reference_data",
             list(metadata = list(dataset_options = opts)),
             envir = globalenv())
      setup_definition("Reference-Report", "overview_range_edition")
    }
    expect_false(edition(list()))
    expect_true(edition(list(birth_weight_from = 1000L)))
    expect_true(edition(list(birth_weight_to = 1500L)))
    expect_true(edition(list(gestational_age_from = 28L)))
    expect_true(edition(list(gestational_age_to = 32L)))
    expect_false(edition(list(birth_weight_from = NULL)))
    expect_false(edition(list(birth_weight_from = NA)))
    expect_false(edition(list(birth_weight_from = "")))
    expect_false(edition(list(birth_weight_from = character(0))))
    # A bound that is not a single value — a two-element range in one field —
    # is no single bound and answers unset, the way the period guards read it.
    expect_false(edition(list(birth_weight_from = c("1000", "1500"))))
  })())
})
