# Source-side helper of reports/tests/run-report-tests.R and of its own test
# file in the suite. Lists the suite's test files in the order the split walks,
# divides them into the parts a continuous-integration run spreads over several
# jobs, and reads the `m/k` part spec off the runner's command line. The listing
# is testthat's own: the same regular expression `testthat:::find_test_scripts`
# matches the folder with, so a file the runner would hand to testthat stands in
# exactly one part, and the order is the byte order of `order(method = "radix")`
# rather than a locale's collation, so every job of a run derives one and the
# same listing from one and the same tree. The division needs no list of run
# times to keep current: the file at position i of the listing joins part
# i modulo k, which spreads the alphabetically clustered slow families over the
# parts. It defines five functions and runs nothing.

.report_test_files <- function(dir) {
  files <- dir(dir, "^test.*\\.[rR]$")
  files[order(files, method = "radix")]
}

.report_test_part <- function(files, part, parts) {
  # Position i of the listing (0-based) joins part i modulo k, so the first k
  # files open the k parts and the share per part is the floor or the ceiling
  # of the total over k.
  member <- which((seq_along(files) - 1L) %% parts == part - 1L)
  if (length(member) == 0L) {
    rlang::abort(
      paste0("part ", part, "/", parts, " holds no test file; a job that ran",
             " nothing must not report green. The suite holds ", length(files),
             " test file(s), so the part count must not exceed that."),
      class = "reports_test_part_empty")
  }
  files[member]
}

.report_test_stems <- function(files) {
  # The shortening testthat matches its filter against: the file name without
  # the test- or test_ prefix and without the extension, as its context_name
  # does. Two files of the suite reduced to one such name could stand in two
  # parts' filters at once, running one twice and reading another part's share
  # for it, so the split refuses them whole rather than guess which ran.
  stems <- sub("[.][Rr]$", "", sub("^test[-_]", "", files))
  if (anyDuplicated(stems) > 0L) {
    rlang::abort(
      paste0("two test files of the suite reduce to the same name without the",
             " test- prefix and the extension; the part filter cannot tell",
             " them apart."),
      class = "reports_test_part_stems_ambiguous")
  }
  stems
}

.report_test_filter <- function(stems) {
  # The anchored alternation testthat will match against the shortening of each
  # file name. Every character R's default POSIX-style engine, the one testthat
  # matches with, reads as syntax stands in its own bracket expression, which
  # that engine always reads as the character itself: `{` and `}` belong here as
  # much as the obvious set, since it reads a pair with content as the
  # quantifier — test-a{2}.R would otherwise reach test-aa.R — and refuses a `{`
  # without a closing one outright. A `^` inside brackets needs the backslash it
  # would elsewhere do without, and `]` stands first in its brackets, where the
  # engine reads it as itself; these forms were each found by running them.
  characters_in <- function(character) {
    if (identical(character, "]")) {
      "[]]"
    } else if (identical(character, "^")) {
      "[\\^]"
    } else if (identical(character, "\\")) {
      "[\\\\]"
    } else if (character %in% c("[", "$", ".", "|", "?", "*", "+", "(", ")", "{", "}")) {
      paste0("[", character, "]")
    } else {
      character
    }
  }
  escaped <- vapply(stems, function(stem) {
    paste(vapply(strsplit(stem, "", fixed = TRUE)[[1]], characters_in, ""),
          collapse = "")
  }, "", USE.NAMES = FALSE)
  paste0("^(", paste(escaped, collapse = "|"), ")$")
}

.report_test_part_spec <- function(spec) {
  parts <- regmatches(spec, regexec("^([0-9]+)/([0-9]+)$", spec))[[1]]
  if (length(parts) != 3L) {
    rlang::abort(
      paste0("\"", spec, "\" is not a part of the form m/k, a whole m from 1",
             " to a whole k: run without an argument for the whole suite, or",
             " name the part, as in 2/4."),
      class = "reports_test_part_spec")
  }
  part <- as.integer(parts[2])
  parts <- as.integer(parts[3])
  if (is.na(part) || is.na(parts) || part < 1L || parts < 1L || part > parts) {
    rlang::abort(
      paste0("\"", spec, "\" names no part of the form m/k with m from 1 to k;",
             " a part beyond the count would run nothing."),
      class = "reports_test_part_spec")
  }
  list(part = part, parts = parts)
}
