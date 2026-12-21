# The reports never attach neoipcr: every call they make is qualified `neoipcr::`, so the package
# only needs to be loaded, not put on the search path. Loaded but not attached, a call that omits
# `neoipcr::` finds no function on the search path at render time — it halts the render rather
# than silently running the package. This drives the source branch on a minimal local package,
# with no network: after load_neoipcr() the package is loaded and its export resolves through `::`,
# its name is not on search(), and the value it returns is invisible, so a bare call typesets
# nothing. It is red while the loader attaches the package, or returns the namespace visibly.
# The package's files are written with `write_lf` (helper-report-common.R), which ends each line LF
# on every platform; R's own writeLines would write CRLF on Windows.

test_that("load_neoipcr() loads the source package without attaching it", {
  src <- tempfile("loaderfake")
  dir.create(file.path(src, "R"), recursive = TRUE)
  write_lf(c("Package: loaderfake", "Version: 0.0.0", "Encoding: UTF-8"),
           file.path(src, "DESCRIPTION"))
  write_lf("export(loaderfake_exported)", file.path(src, "NAMESPACE"))
  write_lf("loaderfake_exported <- function() 42", file.path(src, "R", "fun.R"))

  on.exit({
    if ("package:loaderfake" %in% search())
      try(detach("package:loaderfake", character.only = TRUE), silent = TRUE)
    try(unloadNamespace("loaderfake"), silent = TRUE)
    unlink(src, recursive = TRUE)
    # pkgload attaches its shims under the plain entry `devtools_shims`, with no `package:`
    # prefix (measured on pkgload 1.5.3: load_all(attach = FALSE) still puts that entry on
    # search()), so the name to detach is `devtools_shims` alone — named with the prefix, the
    # condition is never true and the shims mask `system.file`, `help`, and `?` for every
    # later test in this session.
    if ("devtools_shims" %in% search())
      try(detach("devtools_shims", character.only = TRUE), silent = TRUE)
  }, add = TRUE)
  if ("package:loaderfake" %in% search())
    try(detach("package:loaderfake", character.only = TRUE), silent = TRUE)

  # The loader prefers NEOIPCR_DEV_PATH over its argument; pin it to the synthetic package so the
  # test drives that package whatever the ambient environment sets, and restore it after.
  prev_env <- Sys.getenv("NEOIPCR_DEV_PATH", unset = NA)
  Sys.setenv(NEOIPCR_DEV_PATH = src)
  on.exit({
    if (is.na(prev_env)) Sys.unsetenv("NEOIPCR_DEV_PATH")
    else Sys.setenv(NEOIPCR_DEV_PATH = prev_env)
  }, add = TRUE)

  source(report_path("common", "load-neoipcr.R"))
  res <- withVisible(suppressWarnings(suppressMessages(load_neoipcr(dev_pkg_path = src))))

  # The source branch, like the installed one, must return invisibly: it is called bare at a
  # chunk's top level, so a visible namespace value would typeset the namespace into the report.
  expect_false(res$visible)
  expect_true(isNamespaceLoaded("loaderfake"))
  expect_true(is.function(loaderfake::loaderfake_exported))
  expect_false("package:loaderfake" %in% search())
})

# The installed branch, driven offline with no network: a minimal package named `neoipcr` is
# installed into a temporary library put first on .libPaths(), NEOIPCR_DEV_PATH is unset, and the
# loader's `loadNamespace("neoipcr")` branch runs. Red where the installed branch attaches the
# package, because `library(neoipcr)` puts it on search(), where the loader's loadNamespace does
# not; and red where it returns the namespace visibly, which the loader returns invisibly.
test_that("load_neoipcr() loads the installed package without attaching it or printing it", {
  pkg <- tempfile("neoipcr")
  dir.create(file.path(pkg, "R"), recursive = TRUE)
  write_lf(c("Package: neoipcr", "Version: 0.0.0", "Encoding: UTF-8"),
           file.path(pkg, "DESCRIPTION"))
  write_lf("export(neoipcr_exported)", file.path(pkg, "NAMESPACE"))
  write_lf("neoipcr_exported <- function() 42", file.path(pkg, "R", "fun.R"))
  lib <- tempfile("lib")
  dir.create(lib, recursive = TRUE)

  prev_libs <- .libPaths()
  r_bin <- file.path(R.home("bin"), if (identical(.Platform$OS.type, "windows")) "R.exe" else "R")
  # Separate streams: one path for stdout and stderr reaches the same file from two handles, which
  # on Windows lets one truncate what the other has just written.
  out <- c(tempfile("install-out"), tempfile("install-err"))
  on.exit({
    .libPaths(prev_libs)
    try(unloadNamespace("neoipcr"), silent = TRUE)
    unlink(c(pkg, lib, out), recursive = TRUE)
    if ("devtools_shims" %in% search())
      try(detach("devtools_shims", character.only = TRUE), silent = TRUE)
  }, add = TRUE)
  install <- suppressWarnings(system2(r_bin,
    c("CMD", "INSTALL", "-l", shQuote(lib), "--no-docs", "--no-byte-compile", shQuote(pkg)),
    stdout = out[1], stderr = out[2]))
  install_log <- paste(vapply(out, function(f)
    if (file.exists(f)) paste(readLines(f, warn = FALSE), collapse = "\n") else "",
    character(1)), collapse = "\n")
  # The install must not fail in silence: it is the only step that reaches the installed branch, so
  # a discarded output and a bare skip would stop checking the guard against `library(neoipcr)` and
  # the visible return without a word. Fail with the output, which says why.
  if (!dir.exists(file.path(lib, "neoipcr")))
    rlang::abort(sprintf("the minimal neoipcr could not be installed (status %s):\n%s", install, install_log))
  .libPaths(c(lib, prev_libs))
  if (isNamespaceLoaded("neoipcr")) unloadNamespace("neoipcr")

  prev_env <- Sys.getenv("NEOIPCR_DEV_PATH", unset = NA)
  Sys.unsetenv("NEOIPCR_DEV_PATH")
  on.exit({
    if (is.na(prev_env)) Sys.unsetenv("NEOIPCR_DEV_PATH")
    else Sys.setenv(NEOIPCR_DEV_PATH = prev_env)
  }, add = TRUE)

  source(report_path("common", "load-neoipcr.R"))

  # The installed branch must return invisibly: a visible namespace value at a chunk's top level
  # typesets it into the report, the defect this test pins.
  res <- withVisible(suppressWarnings(suppressMessages(load_neoipcr(dev_pkg_path = NULL))))
  expect_false(res$visible)
  expect_true(isNamespaceLoaded("neoipcr"))
  expect_true(is.function(neoipcr::neoipcr_exported))
  expect_false("package:neoipcr" %in% search())
})

# The source branch must also leave testthat off the search path. pkgload 1.5.3's load_all attaches
# testthat whenever the package uses the testthat harness (attach_testthat defaults to uses_testthat(),
# which is TRUE for a package that has a tests/testthat/ directory, as neoipcr has), and a testthat on the
# search path is the bare name the render relies on not finding — the loader's whole point. The assertion
# runs in a fresh Rscript session because testthat is already on the search path inside this testthat run,
# so only a clean child shows what the load itself adds. The fake package holds a tests/testthat/ directory,
# which with testthat installed is the shape uses_testthat() tests (pkgload 1.5.3: a tests/testthat or
# inst/tests directory, with testthat installed), the same shape neoipcr has. The assertion is false unless
# the loader passes attach_testthat = FALSE, without which load_all attaches testthat; and false where the
# load takes the installed branch rather than the source one, which loads no synthetic package.
test_that("load_neoipcr() leaves testthat off the search path in a fresh session", {
  src <- tempfile("loaderfake")
  dir.create(file.path(src, "R"), recursive = TRUE)
  dir.create(file.path(src, "tests", "testthat"), recursive = TRUE)
  write_lf(c("Package: loaderfake", "Version: 0.0.0", "Encoding: UTF-8"),
           file.path(src, "DESCRIPTION"))
  write_lf("export(loaderfake_exported)", file.path(src, "NAMESPACE"))
  write_lf("loaderfake_exported <- function() 42", file.path(src, "R", "fun.R"))
  write_lf(c("library(testthat)", 'test_check("loaderfake")'),
           file.path(src, "tests", "testthat.R"))

  on.exit(unlink(src, recursive = TRUE), add = TRUE)

  # Forward slashes keep the Windows paths valid inside the child's R string literals.
  src_fwd <- normalizePath(src, winslash = "/", mustWork = TRUE)
  loader_fwd <- normalizePath(report_path("common", "load-neoipcr.R"),
                              winslash = "/", mustWork = TRUE)
  child <- paste(c(
    sprintf('Sys.setenv(NEOIPCR_DEV_PATH = "%s")', src_fwd),
    sprintf('source("%s")', loader_fwd),
    "suppressWarnings(suppressMessages(load_neoipcr()))",
    # Require that the source branch ran: it loads the synthetic `loaderfake`. An installed `neoipcr`
    # on the ambient library would load without attaching testthat and pass for the wrong reason.
    'if (!isNamespaceLoaded("loaderfake")) quit(status = 2)',
    'if ("package:testthat" %in% search()) quit(status = 1)',
    "quit(status = 0)"
  ), collapse = "; ")
  r_bin <- file.path(R.home("bin"),
    if (identical(.Platform$OS.type, "windows")) "Rscript.exe" else "Rscript")
  # A clean --vanilla session: the load's own search-path effect, with the harness's testthat absent.
  status <- suppressWarnings(system2(r_bin, c("--vanilla", "-e", shQuote(child)),
    stdout = FALSE, stderr = FALSE))
  expect_identical(as.integer(status), 0L)
})

# The source-branch test above must leave the session as it found it: pkgload's shims are only
# gone when the cleanup names the entry pkgload actually attached (`devtools_shims`, no
# `package:` prefix — see the cleanup comment there). Left on the path they mask `system.file`,
# `help`, and `?` for every later test of the run, so the mask is a cross-test leak this file's
# own discipline forbids. It reads the search path after that test's cleanup has run: red while
# the cleanup detaches a name pkgload never puts on it.
test_that("the source-branch load leaves no pkgload shims on the search path", {
  expect_false("devtools_shims" %in% search())
})
