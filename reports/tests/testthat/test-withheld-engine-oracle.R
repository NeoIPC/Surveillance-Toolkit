# The engine's own `withheld_is_withheld()` answers the shared case table of
# `helper-withheld-rule.R`, so the reports' matcher cannot drift from the rule
# it restates. neoipcr is required, not skipped: without it no run answers the
# table against the engine, the restatement goes unvouched, and a skipped file
# reads green — exactly while the drift this file exists to catch would stand
# unchecked. The suite needs neoipcr at the commit
# reports/tests/fixtures/neoipcr-commit names: the setup action
# .github/actions/setup-r installs that commit, and a local run installs it into any library R sees,
# pointing R_LIBS at one of its own if need be, so the guard below holds the
# whole file and stands answered wherever the suite runs.

if (!requireNamespace("neoipcr", quietly = TRUE)) {
  rlang::abort(
    paste0("neoipcr is required to answer the withheld rule table; the setup ",
           "action .github/actions/setup-r installs the commit named in ",
           "reports/tests/fixtures/neoipcr-commit"),
    class = "neoipc_test_package_missing")
}

test_that("the engine answers the shared rule's cases as the table gives them", {
  # The version the pinned commit's DESCRIPTION stamps is the version a
  # correct install carries. The number cannot name the commit — another
  # tree could stamp the same one — and what vouches the commit here is the
  # setup action .github/actions/setup-r installing the pointer's commit by SHA. An engine
  # of a different number answers from its own rule, not the one this table
  # restates, and vouches nothing; the run must fail rather than read green
  # on a skip.
  if (!identical(packageVersion("neoipcr"), package_version("0.0.0.9009"))) {
    rlang::abort(
      paste0("the case table restates the matcher at neoipcr 0.0.0.9009 ",
             "(the commit reports/tests/fixtures/neoipcr-commit names); ",
             "the installed engine is ", packageVersion("neoipcr")),
      class = "neoipc_withheld_oracle")
  }
  matcher <- getFromNamespace("withheld_is_withheld", "neoipcr")
  for (case in withheld_rule_cases()) {
    index <- withheld_rule_case_index(case)
    expect_equal(
      matcher(index, case$table, part = case$part, keys = case$keys),
      case$expect,
      info = case$label)
  }
})
