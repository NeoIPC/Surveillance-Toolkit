# The generators' guard reads the pointer file
# reports/tests/fixtures/neoipcr-commit and refuses a checkout that is not
# the commit it names, so a regeneration and the CI test step build from one
# tree. The file names exactly one commit: two named commits would let the
# guard check out one tree while a reader took the other, so the guard
# refuses the file itself before touching git.

source(file.path("..", "tools", "fixture-commit-check.R"))

# system2 reports a non-zero exit through the status attribute; both forms of
# a zero exit, the attribute absent or reading 0, count as success here, so
# neither reporting style can leave the temporary-repository tests below
# skipping while the suite reads green.
.git_ok <- function(res) is.null(attr(res, "status")) ||
  identical(attr(res, "status"), 0L)

# git's object files stand read-only on Windows and R's unlink skips them, so
# the modes are cleared before a temporary repository is removed.
.remove_tree <- function(path) {
  Sys.chmod(list.files(path, all.files = TRUE, recursive = TRUE, full.names = TRUE),
            mode = "0666")
  unlink(path, recursive = TRUE)
}

test_that("the fixture-commit guard reads the pointer file as exactly one commit", {
  temp <- tempfile(pattern = "pin-")
  dir.create(temp)
  # A directory that is no git checkout: reaching the commit lookup means the
  # file itself passed the guard, which is what the third case pins.
  not_a_checkout <- tempfile(pattern = "src-")
  dir.create(not_a_checkout)
  on.exit(unlink(c(temp, not_a_checkout), recursive = TRUE))
  pin <- function(lines) {
    file <- file.path(temp, "neoipcr-commit")
    writeLines(lines, file)
    file
  }
  fix_dir <- "reports/tests/fixtures"
  expect_error(
    require_fixture_commit(not_a_checkout,
                           pin(c("# comment", "aaaaaaaaaaaaaaaa",
                                 "bbbbbbbbbbbbbbbb")), fix_dir),
    class = "reports_fixture_commit")
  expect_error(
    require_fixture_commit(not_a_checkout,
                           pin(c("# comment", "")), fix_dir),
    class = "reports_fixture_commit")
  # A pointer naming one commit of a plausible shape passes the reader, and
  # the guard then asks git — which, over this directory that is no checkout,
  # answers with a fatal notice that rides the wrapper's `stderr = ""` to the
  # error stream. That stream is the process's own descriptor: in the suite's
  # process the notice cannot be caught, so the case runs in a fresh R
  # session whose streams the test holds. The case then pins all three of
  # the guard's answers: the classed abort, the message naming the commit it
  # cannot resolve, and — what `stderr = ""` promises — git's notice reaching
  # the log rather than the wrapper's return value.
  # The pinned notice is git's own answer, so the case needs a git that
  # answers; the other cases of this file that run git declare the same
  # prerequisite skippable, and so does this one.
  guard <- tempfile(pattern = "git-ok-")
  dir.create(guard)
  on.exit(.remove_tree(guard), add = TRUE)
  probe <- suppressWarnings(system2(
    "git", c("init", "-q", shQuote(guard)), stdout = TRUE, stderr = ""))
  skip_if_not(.git_ok(probe), "git cannot initialize a test repository here")
  child <- c(
    'tool <- commandArgs(TRUE)[1]',
    'pointer <- commandArgs(TRUE)[2]',
    'source_dir <- commandArgs(TRUE)[3]',
    'source(tool)',
    'abort <- tryCatch({',
    '  require_fixture_commit(source_dir, pointer, "reports/tests/fixtures")',
    '  stop("require_fixture_commit returned where it must abort")',
    '}, reports_fixture_commit = function(e) e,',
    '   error = function(e) {',
    '     cat("wrong abort: ", conditionMessage(e), "\\n", sep = "")',
    '     quit(status = 1)',
    '   })',
    'cat("abort classes: ", paste(class(abort), collapse = " "), "\\n", sep = "")',
    'cat("abort message: ", conditionMessage(abort), "\\n", sep = "")'
  )
  child_file <- tempfile(fileext = ".R")
  write_lf(child, child_file)
  on.exit(unlink(child_file), add = TRUE)
  out <- withCallingHandlers(
    system2(file.path(R.home("bin"), "Rscript"),
            c("--vanilla", shQuote(child_file),
              shQuote(normalizePath(file.path("..", "tools",
                                              "fixture-commit-check.R"))),
              shQuote(pin("deadbeefdeadbeefdeadbeefdeadbeefdeadbeef")),
              shQuote(not_a_checkout)),
            stdout = TRUE, stderr = TRUE),
    warning = function(w) invokeRestart("muffleWarning"))
  transcript <- paste(out, collapse = "\n")
  expect_true(.git_ok(out), label = "the child session ended cleanly")
  expect_match(transcript, "abort classes: reports_fixture_commit", fixed = TRUE)
  expect_match(transcript, "cannot resolve commit", fixed = TRUE)
  expect_match(transcript, "fatal: not a git repository", fixed = TRUE)
})

test_that("the fixture-commit guard passes a clean checkout whose path has a space", {
  # R pastes the arguments of system2 into one command line and quotes none of
  # them, so an unquoted path splits at a space and git then works outside the
  # checkout, making the guard refuse a tree that stands at its commit. The
  # spaced directory below reproduces that on every machine, however the
  # temporary root itself is named.
  temp <- tempfile(pattern = "pin spaces-")
  dir.create(temp)
  spaced <- file.path(temp, "check out")
  on.exit(.remove_tree(temp))
  git <- function(args) suppressWarnings(system2(
    "git", c("-C", shQuote(spaced), args), stdout = TRUE, stderr = ""))
  setup <- suppressWarnings(system2(
    "git", c("init", "-q", shQuote(spaced)), stdout = TRUE, stderr = ""))
  skip_if_not(.git_ok(setup), "git cannot initialize a test repository here")
  seed <- git(c("-c", "user.name=NeoIPCTests",
                "-c", "user.email=tests@example.invalid",
                "-c", "commit.gpgsign=false",
                "commit", "--no-verify", "--allow-empty", "-q", "-m", "seed"))
  skip_if_not(.git_ok(seed), "git cannot commit in a test repository here")
  head_commit <- trimws(git("rev-parse HEAD"))
  pointer <- file.path(temp, "neoipcr-commit")
  writeLines(head_commit, pointer)
  expect_identical(
    require_fixture_commit(spaced, pointer, "reports/tests/fixtures"),
    head_commit)
})

test_that("the fixture-commit guard requires a commit a generator names directly", {
  # A generator whose fixture stands at a commit the pointer file does not
  # name passes that commit itself; the guard's three checks then run on the
  # checkout, so such a generator cannot drift from the tree its fixture was
  # built at either. The commits disable hooks and signing, so a machine-level
  # core.hooksPath or commit.gpgsign setting cannot silence this test by
  # failing the seeding.
  temp <- tempfile(pattern = "direct-")
  dir.create(temp)
  on.exit(.remove_tree(temp))
  git <- function(args) suppressWarnings(system2(
    "git", c("-C", shQuote(temp), args), stdout = TRUE, stderr = ""))
  setup <- suppressWarnings(system2(
    "git", c("init", "-q", shQuote(temp)), stdout = TRUE, stderr = ""))
  skip_if_not(.git_ok(setup), "git cannot initialize a test repository here")
  seed <- function(message) suppressWarnings(system2(
    "git", c("-C", shQuote(temp), "-c", "user.name=NeoIPCTests",
             "-c", "user.email=tests@example.invalid",
             "-c", "commit.gpgsign=false",
             "commit", "--no-verify", "--allow-empty", "-q", "-m", message),
    stdout = TRUE, stderr = ""))
  first <- seed("first")
  skip_if_not(.git_ok(first), "git cannot commit in a test repository here")
  head_commit <- trimws(git("rev-parse HEAD"))
  expect_identical(require_fixture_commit(temp, commit = head_commit),
                   head_commit)
  expect_error(require_fixture_commit(temp),
               class = "reports_fixture_commit")
  expect_error(require_fixture_commit(temp, pointer_file = "neoipcr-commit",
                                      commit = head_commit),
               class = "reports_fixture_commit")
  expect_error(
    require_fixture_commit(temp,
                           commit = "f00dfeedf00dfeedf00dfeedf00dfeedf00dfeed"),
    class = "reports_fixture_commit")
  skip_if_not(.git_ok(seed("second")),
              "git cannot commit in a test repository here")
  expect_error(require_fixture_commit(temp, commit = head_commit),
               class = "reports_fixture_commit")
  # The clean-tree check on this path: with HEAD back at the required commit,
  # an untracked file is the dirty tree the guard refuses.
  git(c("checkout", "-q", head_commit))
  writeLines("dirty", file.path(temp, "untracked-note"))
  expect_error(require_fixture_commit(temp, commit = head_commit),
               class = "reports_fixture_commit")
})

# The CI reports-test step reads the pointer file through the guard's own
# reader, so the rule below is the rule CI enforces; a file CI must refuse
# would otherwise reach `git checkout` as folded comment or commit text.

test_that("the pointer reader refuses a file naming no commit, with the file in the message", {
  temp <- tempfile(pattern = "pin-")
  dir.create(temp)
  on.exit(unlink(temp, recursive = TRUE))
  pin <- function(lines) {
    file <- file.path(temp, "neoipcr-commit")
    writeLines(lines, file)
    file
  }
  expect_error(
    .named_fixture_commit(pin(c("# comment", "")), "reports/tests/fixtures"),
    class = "reports_fixture_commit")
  expect_error(
    .named_fixture_commit(pin("   "), "reports/tests/fixtures"),
    class = "reports_fixture_commit")
})

test_that("the pointer reader counts an indented comment as a comment, not a commit", {
  temp <- tempfile(pattern = "pin-")
  dir.create(temp)
  on.exit(unlink(temp, recursive = TRUE))
  pin <- function(lines) {
    file <- file.path(temp, "neoipcr-commit")
    writeLines(lines, file)
    file
  }
  expect_identical(
    .named_fixture_commit(pin(c("# header", "  # indented note",
                                "aaaaaaaaaaaaaaaa", "")),
                          "reports/tests/fixtures"),
    "aaaaaaaaaaaaaaaa")
})
