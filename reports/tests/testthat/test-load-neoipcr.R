# The reports never attach neoipcr: every call they make is qualified `neoipcr::`, so the package
# only needs to be loaded, not put on the search path. Loaded but not attached, a call that omits
# `neoipcr::` finds no function on the search path at render time — it halts the render rather
# than silently running the package. This drives the source branch on a minimal local package,
# with no network: after load_neoipcr() the package is loaded and its export resolves through `::`,
# its name is not on search(), and the value it returns is invisible, so a bare call typesets
# nothing. It is red while the loader attaches the package, or returns the namespace visibly.
# The package's files are written with `write_lf` (helper-report-common.R), which ends each line LF
# on every platform; R's own writeLines would write CRLF on Windows.
# The loader's one lever to a source checkout is NEOIPCR_DEV_PATH: it takes no path from its
# caller, so no committed default can decide the branch by where a checkout happens to sit.

test_that("load_neoipcr() takes no argument from its caller", {
  source(report_path("common", "load-neoipcr.R"), local = TRUE)
  expect_false("dev_pkg_path" %in% names(formals(load_neoipcr)))
  expect_length(formals(load_neoipcr), 0)
})

test_that("load_neoipcr() loads the source package without attaching it", {
  src <- tempfile("neoipcr")
  dir.create(file.path(src, "R"), recursive = TRUE)
  write_lf(c("Package: neoipcr", "Version: 0.0.0", "Encoding: UTF-8"),
           file.path(src, "DESCRIPTION"))
  write_lf("export(neoipcr_exported)", file.path(src, "NAMESPACE"))
  write_lf("neoipcr_exported <- function() 42", file.path(src, "R", "fun.R"))

  on.exit({
    if ("package:neoipcr" %in% search())
      try(detach("package:neoipcr", character.only = TRUE), silent = TRUE)
    try(unloadNamespace("neoipcr"), silent = TRUE)
    unlink(src, recursive = TRUE)
    # pkgload attaches its shims under the plain entry `devtools_shims`, with no `package:`
    # prefix (measured on pkgload 1.5.3: load_all(attach = FALSE) still puts that entry on
    # search()), so the name to detach is `devtools_shims` alone — named with the prefix, the
    # condition is never true and the shims mask `system.file`, `help`, and `?` for every
    # later test in this session.
    if ("devtools_shims" %in% search())
      try(detach("devtools_shims", character.only = TRUE), silent = TRUE)
  }, add = TRUE)
  if ("package:neoipcr" %in% search())
    try(detach("package:neoipcr", character.only = TRUE), silent = TRUE)

  # NEOIPCR_DEV_PATH is the loader's only lever to the source branch, and the harness may run
  # under any ambient value; pin it to the synthetic package and restore it after.
  prev_env <- Sys.getenv("NEOIPCR_DEV_PATH", unset = NA)
  Sys.setenv(NEOIPCR_DEV_PATH = src)
  on.exit({
    if (is.na(prev_env)) Sys.unsetenv("NEOIPCR_DEV_PATH")
    else Sys.setenv(NEOIPCR_DEV_PATH = prev_env)
  }, add = TRUE)

  source(report_path("common", "load-neoipcr.R"), local = TRUE)
  res <- withVisible(suppressWarnings(suppressMessages(load_neoipcr())))

  # The source branch, like the installed one, must return invisibly: it is called bare at a
  # chunk's top level, so a visible namespace value would typeset the namespace into the report.
  expect_false(res$visible)
  expect_true(isNamespaceLoaded("neoipcr"))
  expect_true(is.function(neoipcr::neoipcr_exported))
  expect_false("package:neoipcr" %in% search())

  # The source branch must say which checkout it loaded, on stderr where the build log reads it.
  # A second call exercises the same announcement after the initial load, as the installed-branch
  # test below does.
  said <- paste(capture.output(suppressWarnings(suppressMessages(
    invisible(load_neoipcr()))), type = "message"), collapse = "\n")
  expect_match(said, "Loading neoipcr from source: ", fixed = TRUE)
  expect_match(said, normalizePath(src, mustWork = FALSE), fixed = TRUE)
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

  source(report_path("common", "load-neoipcr.R"), local = TRUE)

  # The installed branch must return invisibly: a visible namespace value at a chunk's top level
  # typesets it into the report, the defect this test pins.
  res <- withVisible(suppressWarnings(suppressMessages(load_neoipcr())))
  expect_false(res$visible)
  expect_true(isNamespaceLoaded("neoipcr"))
  expect_true(is.function(neoipcr::neoipcr_exported))
  expect_false("package:neoipcr" %in% search())

  # The installed branch must say what it loads, as the source branch names its folder: the
  # version and the library the namespace came from, on stderr where the build log reads it.
  # Red while the branch loads in silence.
  said <- paste(capture.output(suppressWarnings(suppressMessages(
    invisible(load_neoipcr()))), type = "message"), collapse = "\n")
  expect_match(said, "Loading neoipcr 0.0.0 from ", fixed = TRUE)
  # The loader prints dirname(system.file(...)), which is forward-slashed on Windows, where
  # tempfile() gives a native backslash path: compare the two in the loader's form.
  expect_match(said, normalizePath(lib, winslash = "/"), fixed = TRUE)
})

run_loader_child <- function(expr) {
  # Runs the loader's source followed by the given lines in a fresh Rscript, returning its
  # exit status and its stderr text: the loader refuses with an error and announces on stderr,
  # where no in-process capture of R's output or message stream reaches a halted session.
  # Forward slashes keep the Windows paths valid inside the child's R string literals.
  loader_fwd <- normalizePath(report_path("common", "load-neoipcr.R"),
                              winslash = "/", mustWork = TRUE)
  child <- paste(c(sprintf('source("%s")', loader_fwd), expr), collapse = "; ")
  r_bin <- file.path(R.home("bin"),
    if (identical(.Platform$OS.type, "windows")) "Rscript.exe" else "Rscript")
  err <- tempfile("loader-child-stderr")
  status <- suppressWarnings(system2(r_bin, c("--vanilla", "-e", shQuote(child)),
    stdout = FALSE, stderr = err))
  said <- paste(readLines(err, warn = FALSE), collapse = "\n")
  unlink(err)
  list(status = as.integer(status), stderr = said)
}

# A NEOIPCR_DEV_PATH that names no neoipcr checkout must stop the render. Its error names the
# variable, the path as supplied, and the folder read from. The builders start the generator in
# one folder and Quarto in another, so accepting such a path would let one build calculate from
# a checkout while its render silently used the installed package. Red where the loader accepts
# the path and falls back.
test_that("a NEOIPCR_DEV_PATH that names no package stops the render", {
  not_a_package <- tempfile("not-a-checkout")
  dir.create(not_a_package, recursive = TRUE)
  on.exit(unlink(not_a_package, recursive = TRUE), add = TRUE)

  given <- normalizePath(not_a_package, winslash = "/", mustWork = TRUE)
  res <- run_loader_child(c(
    sprintf('Sys.setenv(NEOIPCR_DEV_PATH = "%s")', given),
    "load_neoipcr()"
  ))
  expect_identical(res$status, 1L)
  expect_match(res$stderr, "NEOIPCR_DEV_PATH", fixed = TRUE)
  expect_match(res$stderr, given, fixed = TRUE)
  expect_match(res$stderr, "names no package", fixed = TRUE)
  # The missing DESCRIPTION is the refusal that this case exercises; another refusal also
  # names NEOIPCR_DEV_PATH but reports a DESCRIPTION whose declared package differs.
  expect_match(res$stderr, "no DESCRIPTION there", fixed = TRUE)
})

# A path to a real checkout of another package names a folder that exists and carries a
# DESCRIPTION, so it is refused by the Package field, not by the missing file: the render must
# not load some other package's source under the loader's name.
test_that("a checkout of another package is refused by name", {
  other <- tempfile("other-checkout")
  dir.create(file.path(other, "R"), recursive = TRUE)
  write_lf(c("Package: notneoipcr", "Version: 9.9.9", "Encoding: UTF-8"),
           file.path(other, "DESCRIPTION"))
  write_lf("export(unrelated)", file.path(other, "NAMESPACE"))
  write_lf("unrelated <- function() 1", file.path(other, "R", "fun.R"))
  on.exit(unlink(other, recursive = TRUE), add = TRUE)

  given <- normalizePath(other, winslash = "/", mustWork = TRUE)
  res <- run_loader_child(c(
    sprintf('Sys.setenv(NEOIPCR_DEV_PATH = "%s")', given),
    "load_neoipcr()"
  ))
  expect_identical(res$status, 1L)
  expect_match(res$stderr, "Package: notneoipcr", fixed = TRUE)
  expect_match(res$stderr, "not neoipcr", fixed = TRUE)
})

# A DESCRIPTION that declares no Package field must be refused as declaring nothing, not as
# declaring a package named NA: read.dcf answers NA_character_ for the absent field and
# nzchar(NA) is TRUE, so an unguarded message prints "Package: NA". Red while the loader
# printed the NA.
test_that("a DESCRIPTION without a Package field is refused as declaring nothing", {
  src <- tempfile("no-package-field")
  dir.create(src, recursive = TRUE)
  write_lf(c("Version: 0.0.0", "Encoding: UTF-8"), file.path(src, "DESCRIPTION"))
  on.exit(unlink(src, recursive = TRUE), add = TRUE)

  given <- normalizePath(src, winslash = "/", mustWork = TRUE)
  res <- run_loader_child(c(
    sprintf('Sys.setenv(NEOIPCR_DEV_PATH = "%s")', given),
    "load_neoipcr()"
  ))
  expect_identical(res$status, 1L)
  expect_match(res$stderr, "Package: <none>", fixed = TRUE)
})

# A DESCRIPTION the parser cannot read must be named as unreadable, not as declaring nothing.
# read.dcf errors on a malformed line, and the loader collapsed every read failure into the
# declaring-nothing message, so a syntax error in a real checkout's DESCRIPTION was reported as
# "Package: <none>" - sending the developer hunting for a Package field their file actually has.
# Red while every read.dcf failure took the declaring-nothing path.
test_that("an unreadable DESCRIPTION is refused as unreadable, not as declaring nothing", {
  src <- tempfile("malformed-desc")
  dir.create(src, recursive = TRUE)
  write_lf(c("Package: neoipcr", "this line has no colon and breaks the parser"),
           file.path(src, "DESCRIPTION"))
  on.exit(unlink(src, recursive = TRUE), add = TRUE)

  given <- normalizePath(src, winslash = "/", mustWork = TRUE)
  res <- run_loader_child(c(
    sprintf('Sys.setenv(NEOIPCR_DEV_PATH = "%s")', given),
    "load_neoipcr()"
  ))
  expect_identical(res$status, 1L)
  expect_match(res$stderr, "cannot be read", fixed = TRUE)
})

# The path handed to the DESCRIPTION file itself, not to its folder, names no folder with a
# DESCRIPTION inside it: the same hard stop answers it, with the folder clause carrying the
# diagnosis. Red against the loader that only warned and fell back to the installed package.
test_that("a path to a DESCRIPTION file is refused", {
  src <- tempfile("desc-as-checkout")
  dir.create(src, recursive = TRUE)
  write_lf(c("Package: neoipcr", "Version: 0.0.0", "Encoding: UTF-8"),
           file.path(src, "DESCRIPTION"))
  on.exit(unlink(src, recursive = TRUE), add = TRUE)

  given <- normalizePath(file.path(src, "DESCRIPTION"), winslash = "/", mustWork = TRUE)
  res <- run_loader_child(c(
    sprintf('Sys.setenv(NEOIPCR_DEV_PATH = "%s")', given),
    "load_neoipcr()"
  ))
  expect_identical(res$status, 1L)
  expect_match(res$stderr, "no DESCRIPTION there", fixed = TRUE)
})

# The refusal must name the folder the relative path was read from, the one piece of
# information a mistyped relative path needs: the builders start the generator in the
# caller's folder and Quarto in the report's, so the folder differs between steps of one
# build. R's getwd() prints forward slashes even on Windows (observed in this suite's
# child sessions), so the assertion compares in that form.
test_that("the refusal names the folder the path was read from", {
  wd <- file.path(tempdir(), "loader-read-from")
  dir.create(wd, recursive = TRUE)
  on.exit(unlink(wd, recursive = TRUE), add = TRUE)

  wd_fwd <- normalizePath(wd, winslash = "/", mustWork = TRUE)
  res <- run_loader_child(c(
    sprintf('setwd("%s")', wd_fwd),
    'Sys.setenv(NEOIPCR_DEV_PATH = "no-such-checkout")',
    "load_neoipcr()"
  ))
  expect_identical(res$status, 1L)
  expect_match(res$stderr, sprintf('(read from "%s")', wd_fwd), fixed = TRUE)
})

# With no source checkout named and no installed neoipcr to load, the bare loadNamespace error
# ("there is no package called 'neoipcr'") told the operator neither way out. The refusal must
# name both: installing the package, or setting the variable. The child empties its library
# paths and checks they hold no neoipcr before loading — exit status 3 means the ambient R
# hides a neoipcr from no path the child can empty, and the test fails as the environment
# problem it is rather than passing for the wrong reason.
test_that("a missing installed neoipcr names both ways out", {
  empty <- tempfile("empty-library")
  dir.create(empty, recursive = TRUE)
  on.exit(unlink(empty, recursive = TRUE), add = TRUE)

  empty_fwd <- normalizePath(empty, winslash = "/", mustWork = TRUE)
  res <- run_loader_child(c(
    sprintf('.libPaths(c("%s"))', empty_fwd),
    'if (requireNamespace("neoipcr", quietly = TRUE)) quit(status = 3)',
    'Sys.unsetenv("NEOIPCR_DEV_PATH")',
    "load_neoipcr()"
  ))
  expect_identical(res$status, 1L)
  expect_match(res$stderr, "neoipcr", fixed = TRUE)
  expect_match(res$stderr, "Install", fixed = TRUE)
  expect_match(res$stderr, "NEOIPCR_DEV_PATH", fixed = TRUE)
})

# The source branch must also leave testthat off the search path. pkgload 1.5.3's load_all attaches
# testthat when the package uses the testthat harness and testthat is installed (attach_testthat
# defaults to uses_testthat(), which needs both, and is TRUE for neoipcr), and a testthat on the
# search path is the bare name the render relies on not finding — the loader's whole point. The assertion
# runs in a fresh Rscript session because testthat is already on the search path inside this testthat run,
# so only a clean child shows what the load itself adds. The fake package holds a tests/testthat/ directory,
# which with testthat installed is the shape uses_testthat() tests (pkgload 1.5.3: a tests/testthat or
# inst/tests directory, with testthat installed), the same shape neoipcr has. The assertion is false unless
# the loader passes attach_testthat = FALSE, without which load_all attaches testthat; and false where the
# load takes the installed branch rather than the source one, which loads no synthetic package.
test_that("load_neoipcr() leaves testthat off the search path in a fresh session", {
  src <- tempfile("neoipcr")
  dir.create(file.path(src, "R"), recursive = TRUE)
  dir.create(file.path(src, "tests", "testthat"), recursive = TRUE)
  write_lf(c("Package: neoipcr", "Version: 0.0.0", "Encoding: UTF-8"),
           file.path(src, "DESCRIPTION"))
  write_lf("export(neoipcr_exported)", file.path(src, "NAMESPACE"))
  write_lf("neoipcr_exported <- function() 42", file.path(src, "R", "fun.R"))
  write_lf(c("library(testthat)", 'test_check("neoipcr")'),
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
    # Require that the source branch ran: load_all puts its shims on the search path even with
    # attach = FALSE, where the installed branch's loadNamespace adds nothing. An installed
    # `neoipcr` on the ambient library would load without attaching testthat and pass for the
    # wrong reason without this.
    'if (!("devtools_shims" %in% search())) quit(status = 2)',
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

# A machine that runs these tests has pkgload, so the refusal without it cannot be observed. The
# loader's code is read instead: `all.names()` lists what it calls and leaves out the text of its
# messages, one of which names the command.
test_that("the loader installs no package", {
  loader <- parse(report_path("common", "load-neoipcr.R"), keep.source = FALSE)
  expect_false("install.packages" %in% all.names(loader))
})
