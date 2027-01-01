# The public page of the validation rules, docs/validation-rules.md, is written
# from the sources the Validation Report reads by
# reports/validation-rules-page/validation-rules-page.R; no text of these
# stands on the page a second time. These tests hold the page to that: they
# render it anew from the sources and compare it byte for byte, hold its
# anchors to the rule names the Partner and Reference Reports' tables link
# against, hold the shape of the section sources that lets the page find a
# section's title and anchor, and check the links and pictures of the sections
# it copies. Run them with the suite:
#
#   Rscript reports/tests/run-report-tests.R
#
# After a change to any of the sources, write the page anew with:
#
#   ./scripts/Build-ValidationRulesPage.ps1

page_root <- if (file.exists("reports/common.yaml")) "." else "../../.."
source(file.path(page_root,
                 "reports/validation-rules-page/validation-rules-page.R"))

# The committed page, read whole; the file is LF, so its lines end as the
# render joins them.
committed_page <- function()
  readr::read_file(file.path(page_root, "docs/validation-rules.md"))

test_that("the page is what the current sources render", {
  expect_true(file.exists(file.path(page_root, "docs/validation-rules.md")),
              label = "docs/validation-rules.md exists")
  committed <- committed_page()
  expected <- validation_rules_page_render(root = page_root)
  if (!identical(committed, expected)) {
    committed_lines <- strsplit(committed, "\n", fixed = TRUE)[[1L]]
    expected_lines <- strsplit(expected, "\n", fixed = TRUE)[[1L]]
    # Compared over the shorter length: past it the two files differ by one
    # file having ended, and R's recycling would put an index behind the
    # shorter one, which no loop over the lines could show.
    common <- seq_len(min(length(committed_lines), length(expected_lines)))
    first <- which(committed_lines[common] != expected_lines[common])[1L]
    if (is.na(first))
      first <- length(common) + 1L
    section <- ""
    both <- if (first <= length(committed_lines))
      seq_len(first) else seq_len(length(committed_lines))
    for (i in both)
      if (grepl("^#{2,3} ", committed_lines[[i]])) section <- committed_lines[[i]]
    fail(sprintf(paste0(
      "docs/validation-rules.md does not match its sources, first difference ",
      "on line %d (in or after: %s). Write the page anew with ",
      "./scripts/Build-ValidationRulesPage.ps1."),
      first, section))
  }
})

test_that("an anchor stands for every rule name and for no other number", {
  # The links of the reports' tables rest on these anchors:
  # helpers.R writes `docs/validation-rules.md#rule-<number>` for every rule
  # the string resources name. The page is Markdown with raw HTML anchors, of
  # which no parser is at hand here, so the pattern is the one the render
  # documents; the byte-for-byte test above holds the page to the render.
  page <- committed_page()
  anchors <- unique(gsub("<a id=\"rule-([0-9]+)\"></a>", "\\1",
                         unlist(regmatches(page, gregexpr("<a id=\"rule-[0-9]+\"></a>", page)))))
  named <- names(validation_rules_page_rule_names(root = page_root))
  expect_setequal(anchors, named)
  # A rule section carries its anchor inside its own heading, so the name,
  # the number and the anchor stand on one line. The comparison is a full
  # fixed line, so a rule name carrying a regex metacharacter cannot slip
  # through or need escaping.
  page_lines <- strsplit(page, "\n", fixed = TRUE)[[1L]]
  rule_names <- validation_rules_page_rule_names(root = page_root)
  for (id in named) {
    heading <- sprintf("### <a id=\"rule-%s\"></a>%s (%s)", id,
                       rule_names[[id]], id)
    expect_true(any(page_lines == heading),
                label = sprintf("heading of rule %s with its anchor", id))
  }
})

test_that("the section sources keep the shape the page reads", {
  # The page takes a section's title and anchor from its heading line: one
  # heading of level three carrying the bare section number as its anchor. A
  # solution may carry sub-headings, and each of those carries an anchor of
  # its own; any heading with an anchor must show it in this shape, or the
  # render refuses the file.
  files <- validation_rules_page_section_files(root = page_root)
  expect_gt(length(files), 0L)
  for (f in files) {
    lines <- strsplit(readr::read_file(f), "\n", fixed = TRUE)[[1L]]
    section <- grep("^### .+ \\{#sec-(problem-details|solution)-[0-9]+\\}$",
                    lines)
    expect_length(section, 1L)
    anchored <- grep("^#{2,6} .*\\{#", lines)
    expect_true(all(grepl("^#{2,6} .+ \\{#sec-[a-z0-9-]+\\}$", lines[anchored])),
                label = f)
  }
})

test_that("every reference and picture on the page lands inside the repository", {
  page <- committed_page()
  # No cross-reference may reach the page unresolved, no picture may keep the
  # path a render of the report uses, and no inline R may reach the page
  # unevaluated.
  expect_false(grepl("@sec-", page, fixed = TRUE))
  expect_false(grepl("@fig-", page, fixed = TRUE))
  expect_false(grepl("](img/", page, fixed = TRUE))
  expect_false(grepl("{#sec-", page, fixed = TRUE))
  expect_false(grepl("::: {", page, fixed = TRUE))
  expect_false(grepl("`r ", page, fixed = TRUE))
  images <- gsub("^!\\[.*\\]\\((.*)\\)$", "\\1",
                 grep("^!\\[.*\\]\\(", strsplit(page, "\n", fixed = TRUE)[[1L]], value = TRUE))
  expect_gt(length(images), 0L)
  for (image in images) {
    expect_match(image, "^\\.\\./reports/Validation-Report/img/", useBytes = TRUE)
    # The page's own location: a relative path on it resolves from docs/.
    expect_true(file.exists(file.path(page_root, "docs", image)),
                label = image)
  }
  # Every link to a place on the page must find its anchor: GitHub renames the
  # anchors of headings made from their words, so the page carries its own.
  hrefs <- unique(unlist(regmatches(
    page, gregexpr("]\\(#[a-z0-9-]+\\)", page))))
  expect_gt(length(hrefs), 0L)
  for (href in hrefs) {
    anchor <- sub("^]\\(#", "", sub("\\)$", "", href))
    expect_true(grepl(sprintf("<a id=\"%s\"></a>", anchor), page, fixed = TRUE),
                label = anchor)
  }
})

test_that("the page says what each rule does with what it flags", {
  # The severity sentences follow the words the Partner and Reference Reports
  # use above the table of flagged records; which rules warn, and which of
  # the error rules remove only the flagged infection, are neoipcr's.
  page <- committed_page()
  severities <- neoipcr::validation_rule_severities()
  # The section of a rule ends where the next heading of the page begins: the
  # last rule's section would otherwise reach through the explanations and
  # carry their words into its own check.
  sections <- strsplit(page, "\n### <a id=\"rule-", fixed = TRUE)[[1L]][-1L]
  sections <- vapply(sections, function(s)
    strsplit(s, "\n## ", fixed = TRUE)[[1L]][[1L]], character(1))
  ids <- vapply(sections, function(s)
    as.integer(sub("\".*", "", s)), integer(1))
  expect_setequal(as.character(ids), names(severities))
  by <- split(sections, ids)
  # A rule's severity line is the third block of its section — the heading,
  # the rule's own sentence, the severity line, the explanation link — and it
  # is compared as a whole: read over the section as a whole, the warning
  # words could be matched by a rule's own sentence, and a whole line leaves
  # no room for a partial match. The test reads the warning line from the
  # reports' paragraph itself and holds its own words for the two kinds of
  # removing rule, so it holds the page to its sources rather than to the
  # render. Which error rules remove only the flagged infection the test
  # takes from neoipcr the way the import does; the vector is an internal
  # name of the package, and the page reads that same vector.
  effect <- validation_rules_page_effect_sentence(root = page_root)
  sentences <- strsplit(effect, "(?<=\\.) ", perl = TRUE)[[1L]]
  warning_sentence <- sentences[[length(sentences)]]
  expect_match(warning_sentence, "only a warning", fixed = TRUE)
  expect_true(all(severities %in% c("error", "warning")),
              label = "every rule's severity is one the page can write")
  infection_removal <- utils::getFromNamespace(".infection_removal_rules",
                                               "neoipcr")
  expect_true(length(infection_removal) > 0L &&
                all(infection_removal %in%
                      as.integer(names(severities[severities == "error"]))),
              label = paste0("the rules that remove only the flagged ",
                             "infection are a known subset of the errors"))
  infection_sentence <- "This rule removes the flagged infection alone."
  patient_sentence <- paste0("This rule removes the whole patient record, ",
                             "with its admissions and forms.")
  problem_info <- validation_rules_page_mapping(root = page_root)$problem_info
  for (id in names(severities)) {
    blocks <- strsplit(by[[id]][[1L]], "\n\n", fixed = TRUE)[[1L]]
    # Several explanations stand as a list beneath a line of their own.
    details <- unique(problem_info$detail[problem_info$id == as.integer(id)])
    expect_length(blocks, if (length(details) == 1L) 4L else 5L)
    last <- blocks[[length(blocks)]]
    expect_setequal(
      as.integer(unlist(regmatches(last, gregexpr(
        "(?<=\\(#sec-problem-details-)[0-9]+(?=\\))", last, perl = TRUE)))),
      details)
    expected_line <-
      if (identical(severities[[id]], "warning")) warning_sentence
      else if (as.integer(id) %in% infection_removal) infection_sentence
      else patient_sentence
    expect_identical(blocks[[3L]], expected_line,
                     label = sprintf("severity line of rule %s", id))
  }
})
