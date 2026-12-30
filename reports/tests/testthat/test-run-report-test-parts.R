# The partition that splits this suite into the parts a continuous-integration
# run spreads over several jobs. The parts together are the whole suite: every
# test file stands in exactly one part, no part stands empty, and the listing
# that feeds the split is the one the runner hands to testthat. The part spec on
# the runner's command line is read here too, so that a part of another form
# than `m/k` — a zero, a part beyond the count, a stray word — is refused
# before a single file runs. The CI split fails a job that ran nothing; these
# cases hold the rule that decides which file joins which part.
#
#   Rscript reports/tests/run-report-tests.R

report_test_tools <- "../tools"
if (!file.exists(file.path(report_test_tools, "report-test-parts.R"))) {
  # testthat sources test files from the test directory's working directory;
  # running the suite from the repository root is the documented way.
  report_test_tools <- "reports/tests/tools"
}

test_that("the parts together are the whole suite, each file in exactly one part", {
  source(file.path(report_test_tools, "report-test-parts.R"), local = TRUE)
  files <- .report_test_files(".")
  # The listing is testthat's own, tied here to testthat's code rather than to a
  # copy of it: were its enumeration or its name shortening to change, these two
  # assertions say so here instead of the helper and this file drifting together.
  expect_equal(files, sort(basename(testthat:::find_test_scripts(".")), method = "radix"),
               info = "the helper listing must equal testthat's enumeration")
  stems <- .report_test_stems(files)
  expect_equal(unname(vapply(files, testthat:::context_name, "")), stems,
               info = "the runner's stem must equal what testthat matches the filter against")
  expect_gt(length(files), 13L)
  for (count in c(1L, 2L, 3L, 4L, 5L, 7L, 13L)) {
    parts <- lapply(seq_len(count), function(part) .report_test_part(files, part, count))
    expect_equal(sort(unlist(parts, use.names = FALSE)), files,
                 info = paste(count, "part(s) must cover every file exactly once"))
    expect_true(all(lengths(parts) > 0L),
                info = paste(count, "part(s): none may stand empty"))
  }
})

test_that("the round-robin walks the listing in order", {
  source(file.path(report_test_tools, "report-test-parts.R"), local = TRUE)
  files <- paste0("test-", letters[1:7], ".R")
  parts <- lapply(seq_len(3L), function(part) .report_test_part(files, part, 3L))
  # Position i joins part i mod k: the first three files open the three parts,
  # and the spread is even — a part takes the floor or the ceiling of the share.
  expect_equal(parts, list(files[c(1, 4, 7)], files[c(2, 5)], files[c(3, 6)]))
  expect_equal(lengths(parts), c(3L, 2L, 2L))
})

test_that("the part spec is m/k and nothing else", {
  source(file.path(report_test_tools, "report-test-parts.R"), local = TRUE)
  expect_equal(.report_test_part_spec("2/4"), list(part = 2L, parts = 4L))
  expect_equal(.report_test_part_spec("4/4"), list(part = 4L, parts = 4L))
  expect_equal(.report_test_part_spec("1/1"), list(part = 1L, parts = 1L))
  for (bad in c("", "abc", "2", "2/", "/4", "0/4", "5/4", "2/0", "0/0", "-1/4", "1.5/4", " 2/4")) {
    expect_error(.report_test_part_spec(bad), class = "reports_test_part_spec",
                 info = paste0("\"", bad, "\" must be refused"))
  }
})

test_that("a part without a file is refused", {
  source(file.path(report_test_tools, "report-test-parts.R"), local = TRUE)
  # Two files over three parts leave the third empty; the runner must say so
  # rather than let a job that ran nothing stand green.
  expect_error(.report_test_part(paste0("test-", c("a", "b"), ".R"), 3L, 3L),
               class = "reports_test_part_empty")
  expect_error(.report_test_part(character(0), 1L, 1L), class = "reports_test_part_empty")
})

test_that("two files the filter could not tell apart are refused", {
  source(file.path(report_test_tools, "report-test-parts.R"), local = TRUE)
  # Both spellings can sit in one checkout, and testthat matches them under one
  # name; the split must refuse such a suite whole rather than let one file
  # stand in two parts' filters, and pass a suite whose names stay distinct.
  expect_error(.report_test_stems(c("test-x.R", "test-x.r")),
               class = "reports_test_part_stems_ambiguous")
  expect_equal(.report_test_stems(c("test-x.R", "test-y.R")), c("x", "y"))
})

test_that("the filter holds its own names and no others", {
  source(file.path(report_test_tools, "report-test-parts.R"), local = TRUE)
  # A name is matched as a word, not as a pattern: every character a reader of
  # regular expressions would read as syntax must stand for itself, or one file's
  # filter reaches another file's tests. The set covers what R's default
  # POSIX-style engine, the one testthat matches with, reads as syntax.
  awkward <- c("a+b", "c(d", "e$f", "g|h", "i*j", "k?l", "m(n", "o.p", "q{2}r",
               "s{t", "u}v", "w]x", "y^z", "a}b", "p-q", "0-1", "a[b",
               "back\\slash")
  filter <- .report_test_filter(awkward)
  for (name in awkward) {
    expect_true(grepl(filter, name), info = paste0("\"", name, "\" must select itself"))
  }
  # The interval form must not read as the quantifier: unescaped, q{2}r would
  # reach the name qqr the way a+b reaches aab and i*j reaches ij; the
  # quantifier and alternation forms of the other metacharacters stand here too.
  for (other in c("aab", "qqr", "qq2r", "cd", "ef", "gh", "ij", "kl", "mn",
                  "op", "st", "uv", "wx", "yz", "a b", "backslash", "p-q2")) {
    expect_false(grepl(filter, other), info = paste0("\"", other, "\" must stand outside"))
  }
  # The end anchors are load-bearing: a name that is the prefix of another —
  # test-interval-display-render before test-interval-display-render-partner,
  # as the suite really holds — must not reach into the longer file's tests.
  prefix <- .report_test_filter("interval-display-render")
  expect_true(grepl(prefix, "interval-display-render"))
  expect_false(grepl(prefix, "interval-display-render-partner"))
})

test_that("each part's filter selects exactly its files, as testthat applies it", {
  source(file.path(report_test_tools, "report-test-parts.R"), local = TRUE)
  # Not a copy of testthat's matching but testthat's own: the filter this helper
  # builds, handed to the function testthat selects files with, must answer with
  # exactly the part's files. A filter that missed a file or took another's
  # would leave the parts short of the whole suite in a way the split alone
  # cannot see.
  files <- .report_test_files(".")
  for (count in c(2L, 4L)) {
    for (part in seq_len(count)) {
      group <- .report_test_part(files, part, count)
      group_stems <- .report_test_stems(group)
      selected <- basename(testthat:::find_test_scripts(
        ".", filter = .report_test_filter(group_stems), full.names = FALSE))
      expect_equal(sort(selected, method = "radix"),
                   sort(group, method = "radix"),
                   info = paste0("part ", part, "/", count,
                                  " must select exactly its own files"))
    }
  }
})

test_that("the runner refuses a bad command line before anything runs", {
  # The refusals must reach the exit code, which is all a continuous-integration
  # step sees: two arguments and a part beyond the count abort before a test
  # file runs. The child starts in the repository root, as the runner's header
  # requires; the walk up from wherever this file runs locates it either way.
  # When no parent holds the runner, reports/ is missing from the checkout and
  # this test cannot prove anything, so it fails rather than skipping silently.
  repo_root <- normalizePath(".", mustWork = TRUE)
  while (!file.exists(file.path(repo_root, "reports/tests/run-report-tests.R"))) {
    parent <- dirname(repo_root)
    if (identical(parent, repo_root)) {
      fail("no reports/tests/run-report-tests.R above the test folder")
    }
    repo_root <- parent
  }
  logged <- file.path(tempdir(), c("refusal-out.txt", "refusal-err.txt"))
  withr::defer(unlink(logged))
  withr::local_dir(repo_root)
  refusals <- list(
    list(args = c("2/4", "extra"), message = "takes at most one argument"),
    list(args = "5/4", message = "names no part"))
  for (refusal in refusals) {
    status <- system2(
      file.path(R.home("bin"), "Rscript"),
      c("reports/tests/run-report-tests.R", refusal$args),
      stdout = logged[[1]], stderr = logged[[2]])
    text <- paste(readLines(logged[[1]], warn = FALSE),
                  readLines(logged[[2]], warn = FALSE), collapse = "\n")
    expect_true(status != 0L,
                info = paste0("\"", paste(refusal$args, collapse = " "),
                              "\" must leave a nonzero exit code"))
    expect_match(text, refusal$message, fixed = TRUE,
                 info = paste0("\"", paste(refusal$args, collapse = " "),
                               "\" must be refused by name"))
  }
})
