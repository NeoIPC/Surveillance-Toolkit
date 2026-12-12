# Source-side helper of a fixture regeneration in this repository. Reads the
# one pointer file reports/tests/fixtures/neoipcr-commit and refuses a source
# checkout that is not exactly at the commit it names with a clean tree, so a
# regeneration and the CI reports-test step (which installs that same commit)
# build against one tree and cannot drift from it. A checkout that merely
# carries the commit passes a fetch check yet builds from a different one,
# older or newer. The withheld tests mark their base fixtures, under
# reports/tests/fixtures/withheld/, through the installed engine rather than
# from stored marked copies:
# the CI reports-test step is the pointer's reader on every run of the
# reports' tests, and this guard is what a regeneration from a neoipcr
# checkout runs first, sourced by path. It defines one function and runs
# nothing.

require_fixture_commit <- function(neoipcr_src, pointer_file, fix_dir) {
  pointer_lines <- trimws(readLines(pointer_file))
  # Indexing [1] of an empty selection yields NA_character_, and nzchar(NA) is
  # TRUE, so the count is checked before the element is taken: a pointer file
  # naming no commit is exactly what this guard is for.
  named <- pointer_lines[nzchar(pointer_lines) & !grepl("^#", pointer_lines)]
  if (length(named) == 0L) {
    stop("no commit named in ", fix_dir, "/neoipcr-commit.")
  }
  fixture_commit <- named[1]
  git <- function(args) {
    # The return value carries stdout only. `stderr = ""` sends git's stderr to R's
    # error stream rather than into `out`, so a stray advisory (an unsafe-directory
    # notice, a config warning) cannot read there as a dirty tree or break the HEAD
    # comparison, yet still reaches the run's log. A real git failure is caught by
    # the exit status.
    res <- suppressWarnings(system2("git", c("-C", neoipcr_src, args),
                                    stdout = TRUE, stderr = ""))
    list(status = attr(res, "status"), out = trimws(res))
  }
  # system2 sets the status attribute only on a non-zero exit, leaving it NULL
  # on success, so a command is clean when the attribute is absent or zero.
  ok <- function(res) is.null(res$status) || identical(res$status, 0L)
  want <- git(c("rev-parse", "--verify", "--quiet", paste0(fixture_commit, "^{commit}")))
  if (!ok(want) || !nzchar(paste0(want$out, collapse = ""))) {
    stop("the checkout ", neoipcr_src, " cannot resolve commit ", fixture_commit,
         " (named in ", fix_dir, "/neoipcr-commit); fetch it before regenerating.")
  }
  head <- git(c("rev-parse", "HEAD"))
  if (!ok(head) || !identical(head$out, want$out)) {
    stop("the checkout ", neoipcr_src, " is not at commit ", fixture_commit,
         " (its HEAD is ", if (length(head$out)) head$out[1] else "unknown",
         "); check it out before regenerating the fixtures.")
  }
  dirty <- git(c("status", "--porcelain"))
  if (!ok(dirty) || length(dirty$out)) {
    stop("the checkout ", neoipcr_src, " has a dirty tree; regenerate only from the",
         " clean commit ", fixture_commit, ".")
  }
  invisible(fixture_commit)
}
