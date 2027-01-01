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
    "export(calculate_reference_data)",
    "export(calculate_unwithheld_reference_data)"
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
    "  # A disk that is full at the file of the given number: what writes the",
    "  # datasets finds this function before R's own, which writes the files.",
    "  full_at <- as.integer(Sys.getenv('NEOIPC_EDITION_FAKE_FULL_AT', '0'))",
    "  if (full_at > 0L) {",
    "    written <- 0L",
    "    assign('writeLines', function(text, con, ...) {",
    "      written <<- written + 1L",
    "      if (written < full_at) return(base::writeLines(text, con, ...))",
    "      base::writeLines(substr(text, 1L, 20L), con, ...)",
    "      stop('no space left on the stand-in disk')",
    "    }, envir = globalenv())",
    "  }",
    "  # A backup longer than a pipe holds is the subject of its own test; the",
"  # rows scale the stand-in import on command.",
"  rows <- max(1L, as.integer(Sys.getenv('NEOIPC_EDITION_FAKE_BACKUP_ROWS', '1')))",
"  surgery <- data.frame(procedure_description = rep('typed by somebody', rows))",
    "  structure(list(dataset_options = dataset_options, surgeryData = surgery),",
    "            class = 'neoipcr_ds')",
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
    "    metadata = c(",
    "      list(dataset_options = dataset_options),",
    "      if (!is.null(edition))",
    "        list(effective_analysis_period_is_whole_range_import = TRUE)),",
    "    calculated_edition = edition,",
    "    import_options = x$dataset_options,",
    "    withheld = withheld,",
    "    antibiotic_utilization_table = data.frame(row = 1L)",
    "  )",
    "}",
    "",
    "calculate_unwithheld_reference_data <- function(x, edition = NULL,",
    "                                                use_cache = TRUE) {",
    "  dataset <- calculate_reference_data(x, edition = edition)",
    "  if (!nzchar(Sys.getenv('NEOIPC_EDITION_FAKE_NO_STAMP', unset = ''))) {",
    "    dataset$metadata$edition_withholding <- 'unwithheld'",
    "  }",
    "  dataset",
    "}"
  ),
  file.path(fake_engine_pkg_dir, "R", "fake-engine.R")
)

# A second throwaway package, installed into a library of its own: the same
# engine surface, but a calculate_reference_data() without the edition argument.
# The generator's check before the import is the only thing that tells this
# engine from the one above.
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
                          engine_lib = fake_engine_lib, timeout = 60) {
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
  # Without NEOIPCR_DEV_PATH, load_neoipcr() loads the installed package, so
  # the child finds the stand-in in the library that R_LIBS puts first; a
  # checkout that the caller's variable names would win over it. R_LIBS leaves
  # the rest of the child's library search (jsonlite, glue, logger) untouched;
  # the flags mirror --vanilla, whose --no-environ keeps a user .Renviron from
  # overwriting that library while still honouring R_LIBS.
  Sys.unsetenv("NEOIPCR_DEV_PATH")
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
  # assert on; the warning would only repeat it in every refusal test. A run
  # that waits for 7-Zip, which an archive's bad path makes it do, ends as a
  # failure of its test and not of the whole suite.
  out <- suppressWarnings(system2(
    file.path(R.home("bin"), "Rscript"),
    args = c("--no-restore", "--no-save", "--no-init-file",
             "--no-environ", "--no-site-file",
             shQuote(generator_script), shQuote(spec_args)),
    stdout = TRUE, stderr = TRUE, timeout = timeout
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

# The specifications of `option` for `slugs`, each naming `<slug>.json` in `dir`,
# or `<slug>.UNWITHHELD.json` for a twin.
edition_spec_args <- function(option, slugs, dir) {
  ending <- if (option == "--unwithheld-twin") ".UNWITHHELD.json" else ".json"
  unlist(lapply(slugs, function(slug) {
    c(option, paste0(slug, "=", file.path(dir, paste0(slug, ending))))
  }))
}

test_that("an unwithheld twin is written beside its edition, on the same
           import, and stamped as what it is", {
  edition_helper_load()
  slugs <- c("overall", "500-999-g")
  run_dir <- withr::local_tempdir()
  published <- file.path(run_dir, "published")
  audit <- file.path(run_dir, "audit")
  marker <- file.path(run_dir, "imports.log")
  run <- run_generator(
    c(edition_spec_args("--edition", slugs, published),
      edition_spec_args("--unwithheld-twin", slugs, audit)),
    import_marker = marker)
  expect_identical(run$status, 0L, info = paste(run$output, collapse = "\n"))
  expect_length(readLines(marker, warn = FALSE), 1L)
  expect_match(paste(run$output, collapse = "\n"),
               "Never publish or upload it", fixed = TRUE)
  # The build shows these lines, and knows them by how they begin.
  expect_identical(
    grep("Calculating", run$output, value = TRUE),
    paste("INFO [reference-report] Calculating dataset",
          c("1 of 4: overall", "2 of 4: 500-999-g",
            "3 of 4: overall, unwithheld", "4 of 4: 500-999-g, unwithheld")))
  for (slug in slugs) {
    twin <- read_serialized_dataset(
      file.path(audit, paste0(slug, ".UNWITHHELD.json")))
    expect_identical(twin$metadata$edition_withholding, "unwithheld")
    expect_equal(twin$calculated_edition, reference_edition_bounds(slug))
    dataset <- read_serialized_dataset(file.path(published, paste0(slug, ".json")))
    expect_null(dataset$metadata$edition_withholding)
  }
})

test_that("a twin without the stamp is not written, and neither is the set", {
  withr::local_envvar(NEOIPC_EDITION_FAKE_NO_STAMP = "1")
  run_dir <- withr::local_tempdir()
  run <- run_generator(
    c(edition_spec_args("--edition", "overall", file.path(run_dir, "published")),
      edition_spec_args("--unwithheld-twin", "overall",
                        file.path(run_dir, "audit"))))
  expect_false(identical(run$status, 0L))
  expect_match(paste(run$output, collapse = "\n"), "carries no stamp",
               fixed = TRUE)
  expect_length(list.files(run_dir, recursive = TRUE), 0L)
})

test_that("a twin that no edition stands beside, and a neoipcr that does not
           withhold in a class or range, are refused before the import", {
  run_dir <- withr::local_tempdir()
  marker <- file.path(run_dir, "imports.log")
  specs <- edition_spec_args("--edition", "overall",
                             file.path(run_dir, "published"))
  run <- run_generator(
    c(specs, edition_spec_args("--unwithheld-twin", "500-999-g", run_dir)),
    import_marker = marker)
  expect_false(identical(run$status, 0L))
  expect_match(paste(run$output, collapse = "\n"), "without its", fixed = TRUE)
  expect_false(file.exists(marker))

  # The stand-in engine again, without the export of the twin's calculation: a
  # neoipcr that takes the edition argument but does not withhold yet. Its
  # dataset has the bounds of a published class and an index like any other.
  no_twin <- file.path(run_dir, "no-twin", "neoipcr")
  no_twin_lib <- file.path(run_dir, "no-twin", "library")
  dir.create(file.path(no_twin, "R"), recursive = TRUE)
  dir.create(no_twin_lib)
  file.copy(file.path(fake_engine_pkg_dir, "DESCRIPTION"), no_twin)
  file.copy(file.path(fake_engine_pkg_dir, "R", "fake-engine.R"),
            file.path(no_twin, "R"))
  exports <- readLines(file.path(fake_engine_pkg_dir, "NAMESPACE"))
  writeLines(grep("unwithheld", exports, invert = TRUE, value = TRUE),
             file.path(no_twin, "NAMESPACE"))
  system2(file.path(R.home("bin"), "R"),
          args = c("CMD", "INSTALL", "--no-docs", "--no-byte-compile",
                   "-l", paste0('"', no_twin_lib, '"'),
                   paste0('"', no_twin, '"')),
          stdout = TRUE, stderr = TRUE)
  calls <- list(
    set = specs,
    twins = c(specs, edition_spec_args("--unwithheld-twin", "overall",
                                       file.path(run_dir, "audit"))),
    single = c("--file", file.path(run_dir, "single.json"),
               "--birthWeightFrom", "500", "--birthWeightTo", "999"))
  for (call in names(calls)) {
    run <- run_generator(calls[[call]], import_marker = marker,
                         engine_lib = no_twin_lib)
    expect_false(identical(run$status, 0L), info = call)
    expect_match(paste(run$output, collapse = "\n"),
                 "calculate_unwithheld_reference_data()", fixed = TRUE,
                 info = call)
    expect_false(file.exists(marker), info = call)
  }
  # The overall report on its own needs none of it.
  run <- run_generator(c("--file", file.path(run_dir, "overall.json")),
                       engine_lib = no_twin_lib)
  expect_identical(run$status, 0L, info = paste(run$output, collapse = "\n"))
})

test_that("a set whose writing breaks off in the middle of a file leaves none", {
  slugs <- c("overall", "500-999-g")
  for (file in c("second dataset" = 2L, "last twin" = 4L)) {
    run_dir <- withr::local_tempdir()
    withr::local_envvar(NEOIPC_EDITION_FAKE_FULL_AT = file)
    run <- run_generator(
      c(edition_spec_args("--edition", slugs, file.path(run_dir, "published")),
        edition_spec_args("--unwithheld-twin", slugs, file.path(run_dir, "audit"))))
    expect_false(identical(run$status, 0L), info = file)
    output <- paste(run$output, collapse = "\n")
    expect_match(output, "no space left on the stand-in disk", fixed = TRUE)
    expect_match(output, "none is", fixed = TRUE)
    expect_length(list.files(run_dir, recursive = TRUE), 0L)
  }
})

test_that("a set that breaks off removes its files as they are named, and no
           other", {
  run_dir <- withr::local_tempdir()
  slugs <- c("overall", "500-999-g")
  # Read as a pattern, the first folder's name is that of the second.
  folders <- file.path(run_dir, c("out[1]", "out1"))
  lapply(folders, dir.create)
  own <- file.path(folders[[2L]], paste0(slugs, ".json"))
  lapply(own, function(path) writeLines("a file of the user", path))
  withr::local_envvar(NEOIPC_EDITION_FAKE_FULL_AT = 2L)
  run <- run_generator(edition_spec_args("--edition", slugs, folders[[1L]]))
  expect_match(paste(run$output, collapse = "\n"),
               "no space left on the stand-in disk", fixed = TRUE)
  expect_length(list.files(folders[[1L]]), 0L)
  expect_identical(list.files(folders[[2L]], full.names = TRUE), sort(own))
})

test_that("a calculation that fails leaves the file at its output path as it
           was", {
  run_dir <- withr::local_tempdir()
  path <- file.path(run_dir, "a.json")
  writeLines("an earlier file", path)
  withr::local_envvar(NEOIPC_EDITION_FAKE_FAIL_AFTER = 0L)
  run <- run_generator(c("--file", path))
  expect_match(paste(run$output, collapse = "\n"),
               "the stand-in engine calculation failed on command", fixed = TRUE)
  expect_identical(readLines(path), "an earlier file")
})

# A 7-Zip that writes what it is given where the archive would stand: its
# arguments, one to a line, and its input, which is one line.
local_seven_zip <- function(env = parent.frame()) {
  folder <- withr::local_tempdir(.local_envir = env)
  script <- file.path(folder, "stand-in.R")
  writeLines(c(
    "args <- commandArgs(trailingOnly = TRUE)",
    "input <- readLines(file('stdin'), warn = FALSE)",
    "path <- grep('[.]7z$', args, value = TRUE)",
    "# 7-Zip knows no home folder, but R's own functions would take one.",
    "if (startsWith(path, '~')) path <- file.path('.', path)",
    "writeLines(c(args, input), path)"
  ), script)
  rscript <- file.path(R.home("bin"), "Rscript")
  if (.Platform$OS.type == "windows") {
    writeLines(paste0("@\"", rscript, "\" --vanilla \"", script, "\" %*"),
               file.path(folder, "7z.cmd"))
  } else {
    writeLines(c("#!/bin/sh", paste("exec", shQuote(rscript), "--vanilla",
                                    shQuote(script), "\"$@\"")),
               file.path(folder, "7z"))
    Sys.chmod(file.path(folder, "7z"), "755")
  }
  withr::local_path(folder, action = "prefix", .local_envir = env)
}

test_that("the archive takes the import, less its free text, under the password as given", {
  local_seven_zip()
  run_dir <- withr::local_tempdir()
  archive <- file.path(run_dir, "a.7z")
  passwords <- c("a password", "a&b|c<d>e!g'h,i;j=k\\l")
  if (.Platform$OS.type == "unix") {
    passwords <- c(passwords, "a\"b", "50%HOME%", "end\\")
  }
  for (password in passwords) {
    withr::local_envvar(NEOIPC_BACKUP_PASSWORD = password)
    run <- run_generator(
      c("--file", file.path(run_dir, "a.json"), "--backup-dataset", archive))
    expect_identical(run$status, 0L, info = paste(run$output, collapse = "\n"))
    received <- readLines(archive)
    expect_true(paste0("-p", password) %in% received, info = password)
    expect_true("-mhe=on" %in% received)
    held <- jsonlite::unserializeJSON(received[[length(received)]])
    expect_setequal(names(held), c("dataset_options", "surgeryData"))
    expect_identical(held$surgeryData$procedure_description, NA_character_)
    unlink(archive)
  }
})

# A stand-in for a 7-Zip that fails on the way: it writes the signature and
# some bytes where the archive would stand, says what it cannot do, and ends
# with status 2 before it reads its input.
local_dying_seven_zip <- function(env = parent.frame()) {
  folder <- withr::local_tempdir(.local_envir = env)
  script <- file.path(folder, "stand-in.R")
  writeLines(c(
    "args <- commandArgs(trailingOnly = TRUE)",
    "path <- grep('[.]7z$', args, value = TRUE)[[1]]",
    "# 7-Zip knows no home folder, but R's own functions would take one.",
    "if (startsWith(path, '~')) path <- file.path('.', path)",
    "writeBin(c(as.raw(c(55, 122, 188, 175, 39, 28)), as.raw(rep(0, 26))), path)",
    "message('cannot open the archive: the folder cannot be found')",
    "quit(status = 2)"
  ), script)
  rscript <- file.path(R.home("bin"), "Rscript")
  if (.Platform$OS.type == "windows") {
    writeLines(paste0("@\"", rscript, "\" --vanilla \"", script, "\" %*"),
               file.path(folder, "7z.cmd"))
  } else {
    writeLines(c("#!/bin/sh", paste("exec", shQuote(rscript), "--vanilla",
                                    shQuote(script), "\"$@\"")),
               file.path(folder, "7z"))
    Sys.chmod(file.path(folder, "7z"), "755")
  }
  withr::local_path(folder, action = "prefix", .local_envir = env)
}

# The real program, not a test's stand-in: what reaches 7-Zip's own parser is
# the question these tests ask. The stand-ins are batch files, which Windows
# starts through cmd; these tests are for the program started directly, and
# cmd is nothing they ask about.
real_seven_zip <- function() {
  if (.Platform$OS.type == "windows") {
    found <- Sys.which("7z")
    if (nzchar(found) && grepl("[.]exe$", found, ignore.case = TRUE)) {
      return(normalizePath(found))
    }
    for (root in c(Sys.getenv("ProgramW6432"), Sys.getenv("ProgramFiles"),
                   Sys.getenv("ProgramFiles(x86)"))) {
      candidate <- file.path(root, "7-Zip", "7z.exe")
      if (nzchar(root) && file.exists(candidate)) {
        return(normalizePath(candidate))
      }
    }
  } else {
    found <- Sys.which("7z")
    if (nzchar(found)) {
      return(found)
    }
  }
  NULL
}

test_that("a 7-Zip that ends with an error ends the backup, and says what its
           half-written archive is", {
  local_dying_seven_zip()
  run_dir <- withr::local_tempdir()
  # The import stands far above what a pipe holds: a 7-Zip that stops reading
  # leaves a writer sitting mid-archive, so the child and its status are what
  # the step must hold on to.
  withr::local_envvar(NEOIPC_BACKUP_PASSWORD = "a password",
                      NEOIPC_EDITION_FAKE_BACKUP_ROWS = 12000L)
  run <- run_generator(
    c("--file", file.path(run_dir, "a.json"),
      "--backup-dataset", file.path(run_dir, "a.7z")),
    timeout = 25)
  expect_false(identical(run$status, 0L))
  output <- paste(run$output, collapse = "\n")
  expect_match(output, "cannot open the archive", fixed = TRUE)
  expect_match(output, "7z backup failed with exit code: 2", fixed = TRUE)
  expect_match(output, "not a whole archive", fixed = TRUE)
})

test_that("the whole import reaches a 7-Zip that reads as usual, far above
           what one pipe holds", {
  local_seven_zip()
  run_dir <- withr::local_tempdir()
  archive <- file.path(run_dir, "a.7z")
  # Far above what a pipe holds: on Linux one write of a few hundred thousand
  # bytes leaves a rest there, so only the whole import in the stand-in's
  # file proves the write repeated with what was left. On Windows the single
  # write takes all, and this test guards the repetition from losing or
  # repeating bytes of its own.
  rows <- 57000L
  withr::local_envvar(NEOIPC_BACKUP_PASSWORD = "a password",
                      NEOIPC_EDITION_FAKE_BACKUP_ROWS = rows)
  run <- run_generator(
    c("--file", file.path(run_dir, "a.json"), "--backup-dataset", archive),
    timeout = 60)
  expect_identical(run$status, 0L, info = paste(run$output, collapse = "\n"))
  received <- readLines(archive)
  held <- jsonlite::unserializeJSON(received[[length(received)]])
  expect_identical(nrow(held$surgeryData), rows)
})

test_that("the archive opens with every kind of password that reaches 7-Zip as
           typed", {
  sevenZip <- real_seven_zip()
  skip_if(is.null(sevenZip), "no real 7-Zip stands on this computer")
  run_dir <- withr::local_tempdir()
  passwords <- c(
    "a password", "50%OS%NOW%", "end\\", "with\nfeed", "with\rcarriage",
    "a&b|c<d>e^f!g'h,i;j=k", "Ü", "ł", "й", "\U0001F600",
    "Üłй\U0001F600 mixed 50%OS% end\\ with\r\n"
  )
  for (index in seq_along(passwords)) {
    password <- passwords[[index]]
    archive <- file.path(run_dir, paste0("a", index, ".7z"))
    withr::local_envvar(NEOIPC_BACKUP_PASSWORD = password)
    run <- run_generator(c("--file", file.path(run_dir, paste0("a", index, ".json")),
                           "--backup-dataset", archive))
    expect_identical(run$status, 0L,
                     info = paste(password, paste(run$output, collapse = "\n"),
                                  sep = "\n"))
    expect_true(file.exists(archive), info = password)
    # It opens with the password as typed, and with no other.
    opened <- processx::run(sevenZip,
                            c("t", "-y", paste0("-p", password), archive),
                            error_on_status = FALSE)
    expect_identical(opened$status, 0L, info = password)
    refused <- processx::run(sevenZip,
                             c("t", "-y", "-pNotTheTypedPassword1!", archive),
                             error_on_status = FALSE)
    expect_identical(refused$status, 2L, info = password)
  }
})

test_that("an archive path with two percent signs stands where it was named", {
  sevenZip <- real_seven_zip()
  skip_if(is.null(sevenZip), "no real 7-Zip stands on this computer")
  skip_if_not(.Platform$OS.type == "windows",
              "only Windows handed such a path to cmd, which expands it")
  run_dir <- withr::local_tempdir()
  folder <- file.path(run_dir, "%OS%NOW%")
  dir.create(folder)
  archive <- file.path(folder, "a.7z")
  withr::local_envvar(NEOIPC_BACKUP_PASSWORD = "a password")
  run <- run_generator(c("--file", file.path(run_dir, "a.json"),
                         "--backup-dataset", archive))
  expect_identical(run$status, 0L, info = paste(run$output, collapse = "\n"))
  expect_true(file.exists(archive))
  expect_false(dir.exists(file.path(run_dir, "Windows_NT")))
})

test_that("a quotation mark in the password stays refused for the real 7-Zip
           too", {
  skip_if_not(.Platform$OS.type == "windows")
  skip_if(is.null(real_seven_zip()), "no real 7-Zip stands on this computer")
  run_dir <- withr::local_tempdir()
  withr::local_envvar(NEOIPC_BACKUP_PASSWORD = "typed\"here")
  run <- run_generator(
    c("--file", file.path(run_dir, "a.json"),
      "--backup-dataset", file.path(run_dir, "a.7z")),
    import_marker = file.path(run_dir, "imports.log"))
  expect_false(identical(run$status, 0L))
  output <- paste(run$output, collapse = "\n")
  # The sentence of the direct start, not the batch file's: a real 7-Zip
  # stands in front of these runs.
  expect_match(output, "reads a quotation mark", fixed = TRUE)
  expect_no_match(output, "typed", fixed = TRUE)
  expect_length(list.files(run_dir, recursive = TRUE), 0L)
})

test_that("an archive in the home folder stands where its path was checked", {
  local_seven_zip()
  run_dir <- withr::local_tempdir()
  # R takes the home folder from the second on Windows.
  withr::local_envvar(HOME = run_dir, R_USER = run_dir,
                      NEOIPC_BACKUP_PASSWORD = "a password")
  run <- run_generator(c("--file", file.path(run_dir, "a.json"),
                         "--backup-dataset=~/a.7z"))
  expect_identical(run$status, 0L, info = paste(run$output, collapse = "\n"))
  expect_setequal(list.files(run_dir), c("a.7z", "a.json"))
})

test_that("an archive whose name begins with a dash is no option of 7-Zip", {
  local_seven_zip()
  withr::local_envvar(NEOIPC_BACKUP_PASSWORD = "a password")
  withr::defer(unlink("./-a.7z"))
  run <- run_generator(c("--file", withr::local_tempfile(fileext = ".json"),
                         "--backup-dataset=-a.7z"))
  expect_identical(run$status, 0L, info = paste(run$output, collapse = "\n"))
  expect_true("./-a.7z" %in% readLines("./-a.7z"))
})

test_that("a path that 7-Zip would not take for a new archive ends the run
           before the import", {
  local_seven_zip()
  withr::local_envvar(NEOIPC_BACKUP_PASSWORD = "a password")
  run_dir <- withr::local_tempdir()
  marker <- file.path(run_dir, "imports.log")
  earlier <- file.path(run_dir, "earlier.7z")
  writeLines("an earlier archive", earlier)
  paths <- list(
    "ends in .7z" = c("", "none", "null", "NA", file.path(run_dir, "a")),
    "exists already" = earlier)
  if (.Platform$OS.type == "windows") {
    paths[["two percent signs"]] <- file.path(run_dir, "%OS%", "a.7z")
  }
  for (message in names(paths)) {
    for (path in paths[[message]]) {
      run <- run_generator(
        c("--file", file.path(run_dir, "a.json"),
          paste0("--backup-dataset=", path)),
        import_marker = marker)
      expect_false(identical(run$status, 0L), info = path)
      expect_match(paste(run$output, collapse = "\n"), message, fixed = TRUE,
                   info = path)
      expect_identical(list.files(run_dir, recursive = TRUE), "earlier.7z")
    }
  }
  expect_identical(readLines(earlier), "an earlier archive")
})

test_that("a password that the archive would not have ends the run before the
           import", {
  local_seven_zip()
  run_dir <- withr::local_tempdir()
  marker <- file.path(run_dir, "imports.log")
  passwords <- list("needs a password" = c(NA, "", " \t "))
  if (.Platform$OS.type == "windows") {
    passwords[["quotation mark"]] <- c(
      "typed\"here", "typed%here", "typed\\", "typed\rhere", "typed\nhere",
      "typed\r\n")
    passwords[["caret"]] <- "typed^here"
  }
  for (message in names(passwords)) {
    for (password in passwords[[message]]) {
      withr::local_envvar(NEOIPC_BACKUP_PASSWORD = password)
      run <- run_generator(
        c("--file", file.path(run_dir, "a.json"),
          "--backup-dataset", file.path(run_dir, "a.7z")),
        import_marker = marker)
      expect_false(identical(run$status, 0L), info = password)
      output <- paste(run$output, collapse = "\n")
      expect_match(output, message, info = password)
      expect_no_match(output, "typed", info = password)
      expect_length(list.files(run_dir, recursive = TRUE), 0L)
    }
  }
})

test_that("a computer without 7-Zip ends the run before the import", {
  folders <- strsplit(Sys.getenv("PATH"), .Platform$path.sep)[[1L]]
  with_seven_zip <- vapply(folders, function(folder) {
    any(file.exists(file.path(folder, c("7z", "7z.exe", "7z.cmd", "7z.bat"))))
  }, logical(1L))
  withr::local_envvar(
    PATH = paste(folders[!with_seven_zip], collapse = .Platform$path.sep),
    NEOIPC_BACKUP_PASSWORD = "a password")
  nowhere <- withr::local_tempdir()
  if (.Platform$OS.type == "windows") {
    # Windows gives a 64-bit child the third as its first.
    withr::local_envvar(c("ProgramFiles" = nowhere,
                          "ProgramFiles(x86)" = nowhere,
                          "ProgramW6432" = nowhere))
  } else {
    skip_if_not(nzchar(Sys.which("sed")),
                "7-Zip lies apart from the system's own programs")
  }
  marker <- file.path(nowhere, "imports.log")
  run <- run_generator(
    c("--file", file.path(nowhere, "a.json"),
      "--backup-dataset", file.path(nowhere, "a.7z")),
    import_marker = marker)
  expect_false(identical(run$status, 0L))
  expect_match(paste(run$output, collapse = "\n"), "7z is required",
               fixed = TRUE)
  expect_false(file.exists(marker))
})

test_that("a path that cannot take its file ends the run before the import", {
  withr::local_envvar(NEOIPC_BACKUP_PASSWORD = "a password for the test")
  run_dir <- withr::local_tempdir()
  marker <- file.path(run_dir, "imports.log")
  blocked <- file.path(run_dir, "blocked")
  writeLines("a file, no folder", blocked)
  free <- file.path(run_dir, "free")
  taken <- file.path(run_dir, "taken")
  dir.create(file.path(taken, "overall.json"), recursive = TRUE)
  dir.create(file.path(taken, "a.7z"))
  locked <- file.path(run_dir, "locked.json")
  writeLines("an earlier file", locked)
  Sys.chmod(locked, "444")
  single <- c("--file", file.path(free, "a.json"))
  calls <- list(
    "the folder of a dataset" = edition_spec_args("--edition", "overall", blocked),
    "the folder of a twin" = c(
      edition_spec_args("--edition", "overall", free),
      edition_spec_args("--unwithheld-twin", "overall", blocked)),
    "the folder of a single dataset" = c("--file", file.path(blocked, "a.json")),
    "the path of a dataset" = edition_spec_args("--edition", "overall", taken),
    "the folder of the archive" = c(
      single, "--backup-dataset", file.path(blocked, "a.7z")),
    "the path of the archive" = c(
      single, "--backup-dataset", file.path(taken, "a.7z")),
    "an archive without a path" = c(single, "--backup-dataset"),
    "a dataset without a path" = "--file")
  # The administrator of a Unix system writes to both.
  if (file.access(locked, 2L) != 0L) {
    calls[["a file that is not to be written"]] <- c("--file", locked)
  }
  if (.Platform$OS.type == "unix" && file.access(locked, 2L) != 0L) {
    closed <- file.path(run_dir, "closed")
    dir.create(closed)
    Sys.chmod(closed, "555")
    withr::defer(Sys.chmod(closed, "755"))
    calls[["a folder that takes no file"]] <-
      c("--file", file.path(closed, "a.json"))
  }
  for (call in names(calls)) {
    run <- run_generator(calls[[call]], import_marker = marker)
    expect_false(identical(run$status, 0L), info = call)
    expect_match(
      paste(run$output, collapse = "\n"),
      "cannot be created|is a folder|cannot be written|requires a file path",
      info = call)
    expect_false(file.exists(marker), info = call)
  }
  expect_length(
    list.files(run_dir, "probe", recursive = TRUE, all.files = TRUE), 0L)
})

test_that("a file that stands at an output path already is written anew", {
  path <- withr::local_tempfile(lines = "an earlier file")
  run <- run_generator(c("--file", path))
  expect_identical(run$status, 0L, info = paste(run$output, collapse = "\n"))
  expect_true(is.list(read_serialized_dataset(path)))
})

test_that("every dataset ends its lines alike on every platform", {
  run_dir <- withr::local_tempdir()
  single <- file.path(run_dir, "single.json")
  expect_identical(run_generator(c("--file", single))$status, 0L)
  expect_identical(run_generator(c(
    edition_spec_args("--edition", "overall", run_dir),
    edition_spec_args("--unwithheld-twin", "overall", run_dir)))$status, 0L)
  paths <- c(single, file.path(run_dir, c("overall.json",
                                          "overall.UNWITHHELD.json")))
  for (path in paths) {
    bytes <- readBin(path, "raw", file.size(path))
    expect_gt(sum(bytes == charToRaw("\n")), 1L)
    expect_false(any(bytes == charToRaw("\r")), info = basename(path))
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

  # A single report with bounds needs the argument as a set does.
  calls <- list(
    set = c("--edition", paste0("overall=", file.path(run_dir, "report.json"))),
    single = c("--file", file.path(run_dir, "report.json"),
               "--gestationWeeksFrom", "24", "--gestationWeeksTo", "27"))
  for (call in names(calls)) {
    run <- run_generator(calls[[call]], import_marker = marker,
                         engine_lib = fake_legacy_lib)
    expect_false(identical(run$status, 0L), info = call)
    expect_match(paste(run$output, collapse = "\n"),
                 "edition argument", fixed = TRUE, info = call)
    expect_false(file.exists(marker), info = call)
  }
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
  # mounting a withheld index.
  Sys.setenv(NEOIPC_EDITION_FAKE_NO_WITHHELD = "1")
  on.exit(Sys.unsetenv("NEOIPC_EDITION_FAKE_NO_WITHHELD"), add = TRUE)
  calls <- list(
    set = c("--edition", paste0("overall=", dataset_path)),
    single = c("--file", dataset_path, "--birthWeightFrom", "500",
               "--birthWeightTo", "999"))
  for (call in names(calls)) {
    run <- run_generator(calls[[call]], import_marker = marker)
    expect_false(identical(run$status, 0L), info = call)
    expect_match(paste(run$output, collapse = "\n"),
                 "no withheld index", fixed = TRUE, info = call)
    expect_true(file.exists(marker), info = call)
    expect_false(file.exists(dataset_path), info = call)
  }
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

test_that("a single dataset with bounds is the same as its edition out of the set", {
  edition_helper_load()
  run_dir <- withr::local_tempdir()
  range_args <- list(
    "500-999-g" = c("--birthWeightFrom", "500", "--birthWeightTo", "999"),
    "28-31-weeks" = c("--gestationWeeksFrom", "28", "--gestationWeeksTo", "31"))
  set <- run_generator(edition_spec_args("--edition", names(range_args), run_dir))
  expect_identical(set$status, 0L, info = paste(set$output, collapse = "\n"))
  for (slug in names(range_args)) {
    path <- file.path(run_dir, "single.json")
    run <- run_generator(c("--file", path, range_args[[slug]]))
    expect_identical(run$status, 0L, info = paste(run$output, collapse = "\n"))
    single <- read_serialized_dataset(path)
    expect_equal(single,
                 read_serialized_dataset(file.path(run_dir, paste0(slug, ".json"))),
                 info = slug)
    # The bounds narrow the calculation alone: the engine takes no import that
    # is bound already.
    expect_equal(single$calculated_edition, reference_edition_bounds(slug))
    expect_false(any(grepl("birth_weight|gestational_age",
                           names(single$import_options))), info = slug)
    expect_false(any(grepl("Do not publish", run$output, fixed = TRUE)),
                 info = slug)
  }
})

test_that("a dataset with bounds of no published report is written with a caution", {
  run_dir <- withr::local_tempdir()
  path <- file.path(run_dir, "single.json")
  run <- run_generator(c("--file", path, "--birthWeightFrom", "500",
                         "--birthWeightTo", "1099"))
  expect_identical(run$status, 0L, info = paste(run$output, collapse = "\n"))
  expect_true(file.exists(path))
  # The log wraps no line, but the engine's own notices stand between them.
  expect_match(paste(run$output, collapse = " "), "Do not publish it or its report",
               fixed = TRUE)
})

test_that("bounds that bound nobody are refused before the import", {
  run_dir <- withr::local_tempdir()
  marker <- file.path(run_dir, "imports.log")
  for (bounds in list(c("--birthWeightFrom", "999", "--birthWeightTo", "500"),
                      c("--gestationWeeksFrom", "27.5"))) {
    run <- run_generator(c("--file", file.path(run_dir, "x.json"), bounds),
                         import_marker = marker)
    expect_false(identical(run$status, 0L), info = bounds[[2]])
    expect_match(paste(run$output, collapse = "\n"),
                 "lies above the upper bound|is no bound of", info = bounds[[2]])
  }
  expect_false(file.exists(marker))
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

  for (bound in c("--birthWeightFrom", "--birthWeightTo",
                  "--gestationWeeksFrom", "--gestationWeeksTo")) {
    run <- run_generator(
      c("--edition",
        paste0("overall=", file.path(run_dir, "report.json")),
        bound, "25"),
      import_marker = marker
    )

    expect_false(identical(run$status, 0L), info = bound)
    expect_match(paste(run$output, collapse = "\n"),
                 "whole-range", fixed = TRUE, info = bound)
    expect_false(file.exists(marker), info = bound)
  }
})
