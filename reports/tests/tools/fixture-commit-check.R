# Source-side helper of the fixture generators, those in this directory and
# generate-datasets.R beside the fixtures. Reads the one
# pointer file reports/tests/fixtures/neoipcr-commit, refuses a file that does
# not name exactly one commit, and refuses a source checkout that is not exactly
# at the commit it names with a clean tree, so a regeneration and the setup
# action .github/actions/setup-r (which installs that same commit) build against one tree and
# cannot drift from it. A checkout that merely carries the commit passes a fetch
# check yet builds from a different one, older or newer. The generators source
# this by path; it defines two functions and runs nothing. The setup action
# sources it too and reads the pointer file by `.named_fixture_commit()`, so it
# enforces this reader's own rule instead of a second copy of it.
# A generator whose fixture stands at a commit the pointer file does not name
# passes that commit itself as `commit`, and the same checks run on its
# checkout.

.named_fixture_commit <- function(pointer_file, fix_dir) {
  pointer_lines <- trimws(readLines(pointer_file))
  # Indexing [1] of an empty selection yields NA_character_, and nzchar(NA) is
  # TRUE, so the count is checked before the element is taken. A file naming
  # several commits is refused whole: taking one would verify one tree while a
  # reader of the same file took another.
  named <- pointer_lines[nzchar(pointer_lines) & !grepl("^#", pointer_lines)]
  if (length(named) == 0L) {
    rlang::abort(paste0("no commit named in ", fix_dir, "/neoipcr-commit."),
                 class = "reports_fixture_commit")
  }
  if (length(named) > 1L) {
    rlang::abort(paste0(length(named), " commits named in ", fix_dir,
                        "/neoipcr-commit; the file names exactly one."),
                 class = "reports_fixture_commit")
  }
  named[1]
}

require_fixture_commit <- function(neoipcr_src, pointer_file = NULL, fix_dir = NULL,
                                   commit = NULL) {
  # The two sources of the required commit are exclusive: a call naming both
  # would be checked against one while a reader assumed the other, and a call
  # naming neither has no commit to enforce.
  if (is.null(pointer_file) == is.null(commit)) {
    rlang::abort(paste0("require_fixture_commit takes either a pointer file ",
                        "or a commit, not both and not neither."),
                 class = "reports_fixture_commit")
  }
  fixture_commit <- if (is.null(commit)) .named_fixture_commit(pointer_file, fix_dir) else commit
  git <- function(args) {
    # The return value carries stdout only. `stderr = ""` sends git's stderr to R's
    # error stream rather than into `out`, so a stray advisory (an unsafe-directory
    # notice, a config warning) cannot read there as a dirty tree or break the HEAD
    # comparison, yet still reaches the run's log. A real git failure is caught by
    # the exit status.
    # R pastes the arguments of system2 into one command line and quotes none
    # of them, so a checkout path with a space must be quoted here or git
    # changes into the path's first word and every command fails outside the
    # tree, refusing a checkout that stands at its commit.
    res <- suppressWarnings(system2("git", c("-C", shQuote(neoipcr_src), args),
                                    stdout = TRUE, stderr = ""))
    list(status = attr(res, "status"), out = trimws(res))
  }
  # system2 sets the status attribute only on a non-zero exit, leaving it NULL
  # on success, so a command is clean when the attribute is absent or zero.
  ok <- function(res) is.null(res$status) || identical(res$status, 0L)
  want <- git(c("rev-parse", "--verify", "--quiet", paste0(fixture_commit, "^{commit}")))
  if (!ok(want) || !nzchar(paste0(want$out, collapse = ""))) {
    rlang::abort(paste0("the checkout ", neoipcr_src, " cannot resolve commit ",
                        fixture_commit, " (named in ",
                        if (is.null(commit)) paste0(fix_dir, "/neoipcr-commit")
                        else "the calling generator",
                        "); fetch it before regenerating."),
                 class = "reports_fixture_commit")
  }
  head <- git(c("rev-parse", "HEAD"))
  if (!ok(head) || !identical(head$out, want$out)) {
    rlang::abort(paste0("the checkout ", neoipcr_src, " is not at commit ",
                        fixture_commit, " (its HEAD is ",
                        if (length(head$out)) head$out[1] else "unknown",
                        "); check it out before regenerating the fixtures."),
                 class = "reports_fixture_commit")
  }
  dirty <- git(c("status", "--porcelain"))
  if (!ok(dirty) || length(dirty$out)) {
    rlang::abort(paste0("the checkout ", neoipcr_src, " has a dirty tree; ",
                        "regenerate only from the clean commit ",
                        fixture_commit, "."),
                 class = "reports_fixture_commit")
  }
  invisible(fixture_commit)
}
