# The generator's edition-set mode end to end against a stand-in engine
# package: reports/Reference-Report/Generate-ReferenceData.R runs as a child
# Rscript with a minimal neoipcr installed into a throwaway library the child
# alone reads. The mode's own contract is what this drives: one import, one
# calculation per edition carrying that edition's bounds, one dataset per
# edition written where its specification named, and refusals that end the run
# before the import — including the preflight against an engine without the
# edition argument. The stand-in engine replaces the
# external dependency the way the builder's Pester tests stub Rscript on the
# PATH; it changes nothing inside the script under test. The engine's own
# narrowing of the import to an edition is the subject of the engine-side
# tests, not of these.

fake_engine_root <- file.path(tempdir(), "neoipcr-edition-fake")
fake_engine_pkg_dir <- file.path(fake_engine_root, "neoipcr")
fake_engine_lib <- file.path(fake_engine_root, "library")
dir.create(fake_engine_pkg_dir, recursive = TRUE, showWarnings = FALSE)
dir.create(fake_engine_lib, recursive = TRUE, showWarnings = FALSE)

writeLines(
  c(
    "Package: neoipcr",
    "Version: 0.0.0.9999",
    "Title: Edition-Set Stand-In Engine",
    "Description: Test double for the engine the edition-set generator calls.",
    "License: GPL-3",
    "Encoding: UTF-8"
  ),
  file.path(fake_engine_pkg_dir, "DESCRIPTION")
)
writeLines(
  c(
    "export(dhis2_connection_options)",
    "export(dhis2_dataset_options)",
    "export(import_dhis2)",
    "export(calculate_reference_data)"
  ),
  file.path(fake_engine_pkg_dir, "NAMESPACE")
)
dir.create(file.path(fake_engine_pkg_dir, "R"), showWarnings = FALSE)
writeLines(
  c(
    "dhis2_connection_options <- function(...) {",
    "  list(...)",
    "}",
    "",
    "dhis2_dataset_options <- function(...) {",
    "  list(...)",
    "}",
    "",
    "import_dhis2 <- function(connection_options, dataset_options) {",
    "  marker <- Sys.getenv('NEOIPC_EDITION_FAKE_IMPORT_MARKER', unset = '')",
    "  if (nzchar(marker)) {",
    "    con <- file(marker, open = 'ab')",
    "    writeBin(charToRaw(paste0('import', '\\n')), con)",
    "    close(con)",
    "  }",
    "  structure(list(dataset_options = dataset_options), class = 'neoipcr_ds')",
    "}",
    "",
    "calculate_reference_data <- function(x, edition = NULL, use_cache = TRUE) {",
    "  calls <- getOption('neoipcrEditionFakeCalls', 0L) + 1L",
    "  options(neoipcrEditionFakeCalls = calls)",
    "  fail_after <- Sys.getenv('NEOIPC_EDITION_FAKE_FAIL_AFTER', unset = '')",
    "  if (nzchar(fail_after) && calls > as.integer(fail_after)) {",
    "    stop('the stand-in engine calculation failed on command')",
    "  }",
    "  dataset_options <- x$dataset_options",
    "  for (name in names(edition)) {",
    "    dataset_options[[name]] <- edition[[name]]",
    "  }",
    "  withheld <- NULL",
    "  if (!nzchar(Sys.getenv('NEOIPC_EDITION_FAKE_NO_WITHHELD', unset = ''))) {",
    "    withheld <- data.frame(",
    "      cell = integer(), table = character(), part = character(),",
    "      key_column = character(), key_value = character(),",
    "      stringsAsFactors = FALSE)",
    "  }",
    "  list(",
    "    metadata = list(dataset_options = dataset_options),",
    "    calculated_edition = edition,",
    "    withheld = withheld,",
    "    antibiotic_utilization_table = data.frame(row = 1L)",
    "  )",
    "}"
  ),
  file.path(fake_engine_pkg_dir, "R", "fake-engine.R")
)

# A second throwaway package, installed into a library of its own: the same
# engine surface without the edition argument, the shape calculate_reference_data
# had before the stratification work. The set mode's preflight is the only
# thing that tells this engine from the one above, and only before the import.
fake_legacy_pkg_dir <- file.path(fake_engine_root, "legacy", "neoipcr")
fake_legacy_lib <- file.path(fake_engine_root, "legacy", "library")
dir.create(fake_legacy_pkg_dir, recursive = TRUE, showWarnings = FALSE)
dir.create(fake_legacy_lib, recursive = TRUE, showWarnings = FALSE)
file.copy(
  file.path(fake_engine_pkg_dir, "DESCRIPTION"),
  file.path(fake_legacy_pkg_dir, "DESCRIPTION")
)
writeLines(
  c(
    "export(dhis2_connection_options)",
    "export(dhis2_dataset_options)",
    "export(import_dhis2)",
    "export(calculate_reference_data)"
  ),
  file.path(fake_legacy_pkg_dir, "NAMESPACE")
)
dir.create(file.path(fake_legacy_pkg_dir, "R"), showWarnings = FALSE)
writeLines(
  c(
    "dhis2_connection_options <- function(...) {",
    "  list(...)",
    "}",
    "",
    "dhis2_dataset_options <- function(...) {",
    "  list(...)",
    "}",
    "",
    "import_dhis2 <- function(connection_options, dataset_options) {",
    "  marker <- Sys.getenv('NEOIPC_EDITION_FAKE_IMPORT_MARKER', unset = '')",
    "  if (nzchar(marker)) {",
    "    con <- file(marker, open = 'ab')",
    "    writeBin(charToRaw(paste0('import', '\\n')), con)",
    "    close(con)",
    "  }",
    "  structure(list(dataset_options = dataset_options), class = 'neoipcr_ds')",
    "}",
    "",
    "calculate_reference_data <- function(x, use_cache = TRUE) {",
    "  list(metadata = list(dataset_options = x$dataset_options))",
    "}"
  ),
  file.path(fake_legacy_pkg_dir, "R", "fake-engine.R")
)

# system2 joins the command and its arguments into one command line it hands
# to the child without quoting the arguments, and the child's own command-line
# parsing splits that line again at the spaces; a tempdir path carries a space
# whenever the profile name does. Every path this file hands to system2 is
# quoted, by the embedded quotes here and by shQuote() in run_generator below,
# so that parsing consumes the quotes and the child sees one argument per path.
install_out <- system2(
  file.path(R.home("bin"), "R"),
  args = c("CMD", "INSTALL", "--no-docs", "--no-byte-compile",
           "-l", paste0('"', fake_engine_lib, '"'),
           paste0('"', fake_engine_pkg_dir, '"')),
  stdout = TRUE, stderr = TRUE
)
install_status <- attr(install_out, "status")
if (!is.null(install_status) && install_status != 0) {
  stop("the stand-in engine package could not be installed:\n",
       paste(install_out, collapse = "\n"))
}

legacy_install_out <- system2(
  file.path(R.home("bin"), "R"),
  args = c("CMD", "INSTALL", "--no-docs", "--no-byte-compile",
           "-l", paste0('"', fake_legacy_lib, '"'),
           paste0('"', fake_legacy_pkg_dir, '"')),
  stdout = TRUE, stderr = TRUE
)
legacy_install_status <- attr(legacy_install_out, "status")
if (!is.null(legacy_install_status) && legacy_install_status != 0) {
  stop("the legacy stand-in engine package could not be installed:\n",
       paste(legacy_install_out, collapse = "\n"))
}

generator_script <- report_path("Reference-Report", "Generate-ReferenceData.R")

run_generator <- function(spec_args, import_marker = NULL,
                          engine_lib = fake_engine_lib) {
  old_libs <- Sys.getenv("R_LIBS", unset = NA_character_)
  old_dev <- Sys.getenv("NEOIPCR_DEV_PATH", unset = NA_character_)
  old_marker <- Sys.getenv("NEOIPC_EDITION_FAKE_IMPORT_MARKER",
                           unset = NA_character_)
  old_host <- Sys.getenv("NEOIPC_DHIS2_HOST", unset = NA_character_)
  on.exit({
    restore_envvar("R_LIBS", old_libs)
    restore_envvar("NEOIPCR_DEV_PATH", old_dev)
    restore_envvar("NEOIPC_EDITION_FAKE_IMPORT_MARKER", old_marker)
    restore_envvar("NEOIPC_DHIS2_HOST", old_host)
  })
  # load_neoipcr() reads NEOIPCR_DEV_PATH only when it is non-empty, and an
  # empty value is indistinguishable from unset: the child would then consult
  # the sibling checkout Generate-ReferenceData.R names, which the main
  # checkout has and a worktree lacks. Pointing the variable at the throwaway
  # library, whose top level holds no DESCRIPTION, forces the library route
  # where the stand-in is installed; the fallback notice that route prints on
  # stderr is harmless for the substring assertions here. R_LIBS goes first
  # and leaves the rest of the child's library search (jsonlite, glue,
  # logger) untouched; the flags mirror --vanilla, whose --no-environ keeps a
  # user .Renviron from overwriting that library while still honouring R_LIBS.
  Sys.setenv(NEOIPCR_DEV_PATH = engine_lib)
  # helpers.R's get_connection_options() names the production host when
  # NEOIPC_DHIS2_HOST stands unset, and the child only reaches the stand-in
  # through the library search below. Were another neoipcr to win that
  # search, a happy-path run would import from production before its
  # assertions failed; this reserved name never resolves, so a lost search
  # could reach nothing. The stand-in never reads the value.
  Sys.setenv(NEOIPC_DHIS2_HOST = "invalid.invalid")
  Sys.setenv(R_LIBS = if (is.na(old_libs)) {
    engine_lib
  } else {
    paste(engine_lib, old_libs, sep = .Platform$path.sep)
  })
  if (is.null(import_marker)) {
    Sys.unsetenv("NEOIPC_EDITION_FAKE_IMPORT_MARKER")
  } else {
    Sys.setenv(NEOIPC_EDITION_FAKE_IMPORT_MARKER = import_marker)
  }
  # A non-zero exit makes system2 warn with the command and its status, and
  # that status is exactly what run_generator returns for the caller to
  # assert on; the warning would only repeat it in every refusal test.
  out <- suppressWarnings(system2(
    file.path(R.home("bin"), "Rscript"),
    args = c("--no-restore", "--no-save", "--no-init-file",
             "--no-environ", "--no-site-file",
             shQuote(generator_script), shQuote(spec_args)),
    stdout = TRUE, stderr = TRUE
  ))
  # A non-zero exit always arrives as the status attribute; a success carries
  # no attribute at all, on every platform, so read that as zero.
  run_status <- attr(out, "status")
  list(status = if (is.null(run_status)) 0L else run_status, output = out)
}

restore_envvar <- function(name, old) {
  if (is.na(old)) {
    Sys.unsetenv(name)
  } else {
    # Sys.setenv takes the variable names from the argument tags, so the name
    # has to arrive as a tag: a parameter literally called name would set a
    # variable called NAME and leave the intended one modified.
    do.call("Sys.setenv", stats::setNames(list(old), name))
  }
}

read_serialized_dataset <- function(path) {
  jsonlite::unserializeJSON(paste(readLines(path, warn = FALSE), collapse = "\n"))
}

edition_file_stems <- function(slugs) {
  vapply(slugs, function(slug) {
    if (identical(slug, "overall")) "report" else paste0("report.", slug)
  }, character(1))
}

# Sourced from its own function, as test-reference-editions.R does: called
# straight from the test block, parent.frame() is testthat's internal eval
# frame and the definitions land where the block cannot read them back.
edition_helper_load <- function() {
  source(report_path("common", "reference-editions.R"), local = parent.frame())
}

test_that("the edition-set mode calculates five editions on one import and
           writes one dataset per edition where its specification named", {
  edition_helper_load()
  slugs <- reference_edition_slugs()
  expect_equal(slugs, c("overall", "500-999-g", "1000-1499-g",
                        "24-27-weeks", "28-31-weeks"))
  run_dir <- file.path(tempdir(), "edition-set-run")
  dir.create(run_dir, recursive = TRUE, showWarnings = FALSE)
  marker <- file.path(run_dir, "imports.log")
  if (file.exists(marker)) file.remove(marker)
  dataset_paths <- vapply(edition_file_stems(slugs), function(stem) {
    file.path(run_dir, paste0(stem, ".json"))
  }, character(1))
  spec_args <- character(0)
  for (slug in slugs) {
    spec_args <- c(spec_args, "--edition",
                   paste0(slug, "=", dataset_paths[[slug]]))
  }

  # An output left by an earlier run would satisfy the existence assertions
  # of a run that writes nothing.
  unlink(dataset_paths, force = TRUE)

  run <- run_generator(spec_args, import_marker = marker)

  expect_identical(run$status, 0L,
    info = paste(run$output, collapse = "\n"))
  expect_equal(length(readLines(marker, warn = FALSE)), 1L,
    label = "import_dhis2() calls — the five editions share one import")
  for (slug in slugs) {
    dataset_path <- dataset_paths[[slug]]
    expect_true(file.exists(dataset_path),
      label = paste("the dataset of", slug))
    dataset <- read_serialized_dataset(dataset_path)
    bounds <- reference_edition_bounds(slug)
    for (name in names(bounds)) {
      # The engine's dataset options carry each edition's own bounds: the
      # header words the class or range from them. The value is pinned
      # numerically because the JSON round-trip carries its own types. The
      # bounds themselves come from the same reference_edition_bounds() table
      # that test-reference-editions.R pins numerically, edition by edition.
      expect_equal(as.numeric(dataset$metadata$dataset_options[[name]]),
                   as.numeric(bounds[[name]]),
                   info = paste(slug, name))
    }
    if (identical(slug, "overall")) {
      for (name in c("birth_weight_from", "birth_weight_to",
                     "gestational_age_from", "gestational_age_to")) {
        expect_null(dataset$metadata$dataset_options[[name]],
          info = paste("the overall edition bounds nothing on", name))
      }
    }
    expect_true(is.data.frame(dataset$withheld),
      label = paste("the dataset of", slug, "carries its index"))
    expect_equal(nrow(dataset$withheld), 0L,
      info = paste(slug, "withholds nothing on this engine"))
  }
})

test_that("the edition-set mode refuses --file beside the set before the
           import", {
  run_dir <- file.path(tempdir(), "edition-set-refusals")
  dir.create(run_dir, recursive = TRUE, showWarnings = FALSE)
  marker <- file.path(run_dir, "imports-file.log")
  if (file.exists(marker)) file.remove(marker)
  edition_out <- file.path(run_dir, "report.json")

  run <- run_generator(
    c("--edition", paste0("overall=", edition_out),
      "--file", file.path(run_dir, "single.json")),
    import_marker = marker
  )

  expect_false(identical(run$status, 0L))
  expect_match(paste(run$output, collapse = "\n"),
               "not combined with --edition", fixed = TRUE)
  expect_false(file.exists(marker))

  # The refusal reads the raw value: as_null() would turn this spelling into
  # no value at all, and the set would run on without having refused.
  run_none <- run_generator(
    c("--edition", paste0("overall=", edition_out), "--file", "none"),
    import_marker = marker
  )
  expect_false(identical(run_none$status, 0L))
  expect_match(paste(run_none$output, collapse = "\n"),
               "not combined with --edition", fixed = TRUE)
  expect_false(file.exists(marker))
})

test_that("the edition-set mode refuses a neoipcr without the edition
           argument before the import", {
  run_dir <- file.path(tempdir(), "edition-set-refusals")
  dir.create(run_dir, recursive = TRUE, showWarnings = FALSE)
  marker <- file.path(run_dir, "imports-legacy.log")
  if (file.exists(marker)) file.remove(marker)

  run <- run_generator(
    c("--edition", paste0("overall=", file.path(run_dir, "report.json"))),
    import_marker = marker,
    engine_lib = fake_legacy_lib
  )

  expect_false(identical(run$status, 0L))
  expect_match(paste(run$output, collapse = "\n"),
               "edition argument", fixed = TRUE)
  expect_false(file.exists(marker))
})

test_that("the edition-set mode refuses a calculated edition that carries no
           withheld index", {
  run_dir <- file.path(tempdir(), "edition-set-refusals")
  dir.create(run_dir, recursive = TRUE, showWarnings = FALSE)
  marker <- file.path(run_dir, "imports-nowithheld.log")
  if (file.exists(marker)) file.remove(marker)
  dataset_path <- file.path(run_dir, "report-nowithheld.json")
  if (file.exists(dataset_path)) file.remove(dataset_path)

  # The child inherits this: the stand-in then calculates without ever
  # mounting a withheld index, the shape of an engine that gained the edition
  # argument before the withholding.
  Sys.setenv(NEOIPC_EDITION_FAKE_NO_WITHHELD = "1")
  on.exit(Sys.unsetenv("NEOIPC_EDITION_FAKE_NO_WITHHELD"), add = TRUE)
  run <- run_generator(
    c("--edition", paste0("overall=", dataset_path)),
    import_marker = marker
  )

  expect_false(identical(run$status, 0L))
  expect_match(paste(run$output, collapse = "\n"),
               "no withheld index", fixed = TRUE)
  expect_true(file.exists(marker))
  expect_false(file.exists(dataset_path))
})

test_that("the edition-set mode writes none of its datasets when a later
           calculation fails", {
  run_dir <- file.path(tempdir(), "edition-set-failure")
  dir.create(run_dir, recursive = TRUE, showWarnings = FALSE)
  marker <- file.path(run_dir, "imports-failure.log")
  if (file.exists(marker)) file.remove(marker)
  overall_path <- file.path(run_dir, "report.json")
  class_path <- file.path(run_dir, "report.500-999-g.json")
  unlink(c(overall_path, class_path), force = TRUE)

  # The child inherits this: the stand-in calculates the first edition and
  # fails the second, so the run ends after one calculation has succeeded.
  # Every edition is then calculated before any dataset is written, and the
  # failed run leaves none of them behind.
  Sys.setenv(NEOIPC_EDITION_FAKE_FAIL_AFTER = "1")
  on.exit(Sys.unsetenv("NEOIPC_EDITION_FAKE_FAIL_AFTER"), add = TRUE)
  run <- run_generator(
    c("--edition", paste0("overall=", overall_path),
      "--edition", paste0("500-999-g=", class_path)),
    import_marker = marker
  )

  expect_false(identical(run$status, 0L))
  expect_true(file.exists(marker))
  expect_false(file.exists(overall_path))
  expect_false(file.exists(class_path))
})

test_that("the single-dataset mode still writes the dataset --file names", {
  run_dir <- file.path(tempdir(), "edition-set-single")
  dir.create(run_dir, recursive = TRUE, showWarnings = FALSE)
  marker <- file.path(run_dir, "imports-single.log")
  if (file.exists(marker)) file.remove(marker)
  dataset_path <- file.path(run_dir, "report.json")
  if (file.exists(dataset_path)) file.remove(dataset_path)

  run <- run_generator(
    c("--file", dataset_path),
    import_marker = marker
  )

  expect_identical(run$status, 0L,
    info = paste(run$output, collapse = "\n"))
  expect_true(file.exists(dataset_path))
  dataset <- read_serialized_dataset(dataset_path)
  expect_true(is.data.frame(dataset$withheld),
    label = "the single dataset carries its withheld index")
  expect_equal(length(readLines(marker, warn = FALSE)), 1L,
    label = "import_dhis2() calls — one import for one dataset")
})

test_that("the edition-set mode refuses an unknown edition slug before the
           import", {
  run_dir <- file.path(tempdir(), "edition-set-refusals")
  dir.create(run_dir, recursive = TRUE, showWarnings = FALSE)
  marker <- file.path(run_dir, "imports-unknown.log")
  if (file.exists(marker)) file.remove(marker)

  run <- run_generator(
    c("--edition", paste0("22-23-weeks=",
                          file.path(run_dir, "unknown.json"))),
    import_marker = marker
  )

  expect_false(identical(run$status, 0L))
  expect_match(paste(run$output, collapse = "\n"),
               "Unknown edition", fixed = TRUE)
  expect_false(file.exists(marker))
})

test_that("--help prints the usage before any edition is parsed, naming every
           edition slug", {
  run_dir <- file.path(tempdir(), "edition-set-help")
  dir.create(run_dir, recursive = TRUE, showWarnings = FALSE)
  marker <- file.path(run_dir, "imports-help.log")
  if (file.exists(marker)) file.remove(marker)

  # The unusable spec stands beside --help: asking for help is never an
  # argument error, whatever else the command line holds.
  run <- run_generator(
    c("--edition", "not-a-slug=x.json", "--help"),
    import_marker = marker
  )

  expect_identical(run$status, 0L, info = paste(run$output, collapse = "\n"))
  usage <- paste(run$output, collapse = "\n")
  for (slug in c("overall", "500-999-g", "1000-1499-g", "24-27-weeks",
                 "28-31-weeks")) {
    expect_match(usage, slug, fixed = TRUE,
      info = paste("the usage names the", slug, "edition"))
  }
  expect_false(file.exists(marker))
})

test_that("the edition-set mode refuses import bounds beside the set before
           the import", {
  run_dir <- file.path(tempdir(), "edition-set-refusals")
  dir.create(run_dir, recursive = TRUE, showWarnings = FALSE)
  marker <- file.path(run_dir, "imports-bounds.log")
  if (file.exists(marker)) file.remove(marker)

  run <- run_generator(
    c("--edition",
      paste0("overall=", file.path(run_dir, "report.json")),
      "--birthWeightFrom", "200"),
    import_marker = marker
  )

  expect_false(identical(run$status, 0L))
  expect_match(paste(run$output, collapse = "\n"),
               "whole-range", fixed = TRUE)
  expect_false(file.exists(marker))
})
