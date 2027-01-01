# The reports' outlier texts and the lookups of the overview counts name the
# rows of the infectious-agent tables. They must do it by the engine's row
# identity, not by the printed label, so that a row the engine labels or places
# otherwise stays in the texts and no silent drop remains.

test_that("a row's identity is its node_id, and the Total's is total", {
  tbl <- fixture_agent_per_infection_groups()
  expect_identical(
    ia_row_identities(tbl),
    c("total", "gram_reaction|positive", "bacteria",
      "gram-positive-cocci", "enterobacterales", "fungi", "yeasts"))

  onto <- fixture_agent_per_infection_ontology()
  expect_identical(
    ia_row_identities(onto),
    c("total", "NeoIPC|1", "LPSN|genus/staphylococcus", "NeoIPC|63",
      "LPSN|species/staphylococcus-epidermidis",
      "LPSN|genus/staphylococcus~n.o.s.", "NeoIPC|63~n.o.s.",
      "ICTV|191161", "NeoIPC|100"))
})

test_that("an identity is unique in every table, a resistance table's included", {
  for (tbl in list(
      fixture_agent_per_infection_groups(),
      fixture_agent_per_infection_ontology(),
      fixture_abr_infection_rate_groups())) {
    ids <- ia_row_identities(tbl)
    expect_false(anyDuplicated(ids) > 0)
  }

  abr <- fixture_abr_infection_rate_groups()
  expect_identical(
    ia_row_identities(abr)[c(1L, 2L, 4L, 5L, 7L)],
    c("3gcr:total", "3gcr:bacteria", "3gcr:enterobacterales",
      "car:total", "car:enterobacterales"))
})

test_that("ia_row_index finds the one row an identity names", {
  abr <- fixture_abr_infection_rate_groups()
  expect_identical(
    abr$n[ia_row_index(abr, "car:enterobacterales")], 1L)
  expect_identical(
    abr$n[ia_row_index(abr, "3gcr:enterobacterales")], 2L)
  expect_identical(
    abr$pooled[ia_row_index(abr, "mrsa:total")], 2.9)

  onto <- fixture_agent_per_infection_ontology()
  expect_identical(
    onto$n[ia_row_index(onto, "NeoIPC|63")], 4L)
  expect_identical(
    onto$group[ia_row_index(onto, "LPSN|genus/staphylococcus~n.o.s.")],
    "Staphylococcus n.o.s.")
})

test_that("ia_row_index refuses an identity no row carries", {
  tbl <- fixture_agent_per_infection_groups()
  expect_error(ia_row_index(tbl, "staphylococcus"), "no row")
})

test_that("ia_row_index refuses an identity more than one row carries", {
  broken <- fixture_agent_per_infection_groups()
  broken$node_id[6] <- "bacteria"
  expect_error(ia_row_index(broken, "bacteria"), "more than one")
})

test_that("ia_metric_labels maps every identity to the label the table prints", {
  # The Total takes the report's own word, every other row the dataset's name.
  labels <- ia_metric_labels(fixture_agent_per_infection_groups(), "Insgesamt")
  expect_identical(labels[["total"]], "Insgesamt")
  expect_identical(labels[["gram-positive-cocci"]], "Gram-positive cocci")
  expect_identical(labels[["gram_reaction|positive"]], "Gram-positive")

  abr_labels <- ia_metric_labels(
    fixture_abr_infection_rate_groups(), "Insgesamt")
  expect_identical(abr_labels[["3gcr:total"]], "Insgesamt")
  expect_identical(
    abr_labels[["3gcr:gram-negative-bacilli"]], "Gram-negative bacilli")

  onto_labels <- ia_metric_labels(
    fixture_agent_per_infection_ontology(), "Insgesamt")
  expect_identical(
    onto_labels[["lpsn|genus/staphylococcus~n.o.s."]], "Staphylococcus n.o.s.")
})

test_that("ia_above_genus keys on the parent node's rank, not the id shape", {
  tbl <- tibble::tribble(
    ~rank, ~node_id, ~parent_id,
    NA_character_, NA_character_, NA_character_,
    "Order", "LPSN|order/enterobacterales", NA_character_,
    NA_character_, "LPSN|order/enterobacterales~n.o.s.",
    "LPSN|order/enterobacterales",
    "Genus", "MycoBank|455206", NA_character_,
    NA_character_, "MycoBank|455206~n.o.s.", "MycoBank|455206",
    NA_character_, "enterobacterales", NA_character_)
  ids <- c(NA, "LPSN|order/enterobacterales",
           "LPSN|order/enterobacterales~n.o.s.", "MycoBank|455206",
           "MycoBank|455206~n.o.s.", "enterobacterales")
  residual <- c(FALSE, FALSE, TRUE, FALSE, TRUE, FALSE)
  expect_equal(ia_above_genus(tbl, ids, residual),
               c(FALSE, FALSE, TRUE, FALSE, FALSE, FALSE))
})

test_that("ia_above_genus judges a group's residual by the group's path", {
  # The rank "Group" says nothing of depth: the list places groups within a
  # genus and above it alike, so the walk up the parent chain decides.
  tbl <- tibble::tribble(
    ~rank, ~node_id, ~parent_id,
    NA_character_, NA_character_, NA_character_,
    "Genus", "LPSN|genus/staphylococcus", NA_character_,
    "Group", "NeoIPC|63", "LPSN|genus/staphylococcus",
    NA_character_, "NeoIPC|63~n.o.s.", "NeoIPC|63",
    "Order", "LPSN|order/enterobacterales", NA_character_,
    "Group", "NeoIPC|65", "LPSN|order/enterobacterales",
    NA_character_, "NeoIPC|65~n.o.s.", "NeoIPC|65")
  ids <- c(NA, "LPSN|genus/staphylococcus", "NeoIPC|63",
           "NeoIPC|63~n.o.s.", "LPSN|order/enterobacterales",
           "NeoIPC|65", "NeoIPC|65~n.o.s.")
  residual <- c(FALSE, FALSE, FALSE, TRUE, FALSE, FALSE, TRUE)
  expect_equal(ia_above_genus(tbl, ids, residual),
               c(FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, TRUE))

  # The fixture table holds the same shape: the coagulase-negative
  # staphylococci residual gathers the group's agents within the genus.
  onto <- fixture_agent_per_infection_ontology()
  onto_ids <- as.character(onto$node_id)
  onto_residual <- !is.na(onto_ids) & grepl("~n\\.o\\.s\\.$", onto_ids)
  # Neither residual earns the note: the genus' own and the group's within
  # the genus both gather agents of a node at or below the genus.
  expect_equal(ia_above_genus(onto, onto_ids, onto_residual),
               rep(FALSE, nrow(onto)))
})

test_that("ia_above_genus falls back to the id word without the parent row", {
  tbl <- tibble::tribble(
    ~rank, ~node_id, ~parent_id,
    NA_character_, NA_character_, NA_character_,
    NA_character_, "LPSN|order/enterobacterales~n.o.s.",
    "LPSN|order/enterobacterales",
    NA_character_, "enterobacterales~n.o.s.", "enterobacterales")
  ids <- c(NA, "LPSN|order/enterobacterales~n.o.s.",
           "enterobacterales~n.o.s.")
  residual <- c(FALSE, TRUE, TRUE)
  # Parent rows absent: an id that carries no genus word still earns the
  # note, as a residual of a node at or under the genus is the rarer case.
  expect_equal(ia_above_genus(tbl, ids, residual),
               c(FALSE, TRUE, TRUE))
})

test_that("ia_summary_rows names the summary block, not a rankless tree top", {
  groups <- fixture_agent_per_infection_groups()
  # The Gram-reaction row of the summary block, and no other row: not the
  # Total, not a groups tree top keyed without a pipe.
  expect_equal(which(ia_summary_rows(groups)), 2L)
  onto <- fixture_agent_per_infection_ontology()
  # The ontology holds no summary row, and its Viruses top — level 1, no
  # parent, no rank, a pipe in its key — is no summary row for it.
  expect_equal(which(ia_summary_rows(onto)), integer(0))
  other <- tibble::tribble(
    ~node_id, ~level, ~parent_id, ~rank,
    "oxygen_requirement|microaerophilic", 1L, NA_character_, NA_character_,
    "bacteria", 1L, NA_character_, NA_character_,
    NA_character_, 0L, NA_character_, NA_character_)
  expect_equal(ia_summary_rows(other), c(TRUE, FALSE, FALSE))
})

test_that("identifier folding maps ASCII letters only, so every fold agrees", {
  expect_identical(ia_fold_identifier("NeoIPC|63"), "neoipc|63")
  expect_identical(ia_fold_identifier("MRSA:NeoIPC|63"), "mrsa:neoipc|63")
  # The ASCII-only mapping is what the ASCII inputs above cannot tell from
  # `tolower()`, whose case tables a Turkish locale replaces; the non-ASCII
  # capitals stand untouched where `tolower()` would change them in any
  # UTF-8 locale, Turkish casing in effect or not.
  expect_identical(ia_fold_identifier("NeoIPC|Äİ"), "neoipc|Äİ")
  lab <- ia_metric_labels(fixture_agent_per_infection_ontology(), "Total")
  expect_true("neoipc|63" %in% names(lab))
})

test_that("state lookups reach a key stored under its ASCII fold", {
  # The map is keyed as classify_metrics() keys it, by the fold of the
  # identity; the lookup arrives with the identity's own spelling and must
  # still reach the literal lower-case key.
  state_map <- list("above_q3")
  names(state_map) <- "neoipc|63"
  expect_identical(first_state(state_map, c("neoipc|64", "NeoIPC|63")),
                   "above_q3")
})

test_that("folding keeps an identity ASCII where Turkish casing is in effect", {
  # A locale whose case tables map the capital I to the dotless letter would
  # fold `NeoIPC|63` to a key no literal ever matches. Whether such casing is
  # in effect is decided by the casing itself, not by the setlocale return
  # value, which Windows answers with the requested name; where it is not, the
  # ASCII mapping is pinned by the tests above.
  old <- Sys.getlocale("LC_CTYPE")
  on.exit(Sys.setlocale("LC_CTYPE", old), add = TRUE)
  # A platform without the locale answers the request with a warning of its
  # own ("cannot be honored") and an empty string; the skip below is this
  # case's own decision on that answer, so the duplicate warning stays
  # unheard. GitHub Actions runs the suite on runners whose R setup,
  # .github/actions/setup-r, generates this locale, so there its absence is
  # a fault, not the platform difference the skip is for.
  ok <- nzchar(suppressWarnings(Sys.setlocale("LC_CTYPE", "tr_TR.UTF-8")))
  in_effect <- ok && identical(tolower("I"), "\u0131")
  if (!in_effect) {
    if (identical(Sys.getenv("GITHUB_ACTIONS"), "true")) {
      fail(paste("the Turkish locale is not in effect although GitHub Actions",
                 "runs this suite on runners where .github/actions/setup-r",
                 "generates the locale"))
    } else {
      skip("Turkish casing is not in effect on this platform")
    }
    # testthat's fail() records and continues; the case must not assert past
    # the premise its own branch just denied.
    return()
  }
  expect_identical(ia_fold_identifier("NeoIPC|63"), "neoipc|63")
  state_map <- list("above_q3")
  names(state_map) <- "neoipc|63"
  expect_identical(first_state(state_map, "NeoIPC|63"), "above_q3")
})

test_that("no document shows the table down to the species unless it is asked for", {
  for (report in both_reports) {
    documents <- list.files(
      report_path(report), full.names = TRUE,
      pattern = paste0("^", report, "([.][A-Za-z-]+)?[.]qmd$"))
    expect_true(paste0(report, ".qmd") %in% basename(documents))
    for (document in documents) {
      lines <- readLines(document, encoding = "UTF-8")
      front <- lines[seq(2L, which(lines == "---")[[2L]] - 1L)]
      params <- yaml::yaml.load(paste(front, collapse = "\n"))$params
      expect_false(params$includeInfectiousAgentSpeciesTable,
                   info = basename(document))
    }
  }
})
