# The generators' guard reads the pointer file
# reports/tests/fixtures/neoipcr-commit and refuses a checkout that is not
# the commit it names, so a regeneration and the CI test step build from one
# tree. The file names exactly one commit: two named commits would let the
# guard check out one tree while a reader took the other, so the guard
# refuses the file itself before touching git.

source(file.path("..", "tools", "fixture-commit-check.R"))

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
    "commits named in", fixed = TRUE)
  expect_error(
    require_fixture_commit(not_a_checkout,
                           pin(c("# comment", "")), fix_dir),
    "no commit named in", fixed = TRUE)
  expect_error(
    require_fixture_commit(
      not_a_checkout,
      pin("deadbeefdeadbeefdeadbeefdeadbeefdeadbeef"), fix_dir),
    "cannot resolve commit", fixed = TRUE)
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
  git <- function(args) suppressWarnings(system2(
    "git", c("-C", shQuote(spaced), args), stdout = TRUE, stderr = ""))
  setup <- suppressWarnings(system2(
    "git", c("init", "-q", shQuote(spaced)), stdout = TRUE, stderr = ""))
  on.exit(unlink(temp, recursive = TRUE))
  skip_if_not(identical(attr(setup, "status"), NULL) ||
                identical(attr(setup, "status"), 0L),
              "git cannot initialize a test repository here")
  seed <- git(c("-c", "user.name=NeoIPCTests",
                "-c", "user.email=tests@example.invalid",
                "commit", "--allow-empty", "-q", "-m", "seed"))
  skip_if_not(is.null(attr(seed, "status")),
              "git cannot commit in a test repository here")
  head_commit <- trimws(git("rev-parse HEAD"))
  pointer <- file.path(temp, "neoipcr-commit")
  writeLines(head_commit, pointer)
  expect_identical(
    require_fixture_commit(spaced, pointer, "reports/tests/fixtures"),
    head_commit)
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
    "no commit named in reports/tests/fixtures/neoipcr-commit", fixed = TRUE)
  expect_error(
    .named_fixture_commit(pin("   "), "reports/tests/fixtures"),
    "no commit named in reports/tests/fixtures/neoipcr-commit", fixed = TRUE)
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
