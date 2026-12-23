# The closing "Sources and Attributions" section, driven the way the render
# runs its chunk: the shared chunk file purl'd and evaluated over the report
# directory with the string layer the harness installs, its `cat` output
# captured. The loop over the sources reads the same YAML parser's answer to
# the same file the section reads, while the LPSN and ECDC expectations pin
# what those sources' own pages say, so they fail if an entry drifts from the
# source. The tests cover both reports the section stands in, every source's
# name and terms, the Creative Commons entries' link requirement, the
# translation-catalogue note's gate, the shared source note under every
# infectious-agent table, the PDF rights statement against the page-1
# sentence, and a source the section names that the directory does not
# carry: that must fail the render, because the section
# otherwise prints a nameless bullet a build ships silently.

# The shared chunk as one report's render runs it: the harness's setup for
# that report, the chunk purl'd and evaluated in the global environment from
# the report's own directory (where it finds ../common/_sources.yaml, the path
# the render gives it), and the whole section's output as one string. The
# `language` flag is set after the harness installs, since installing resets
# it to English; a non-English run keeps the English string resources because
# the harness builds sR while the locale is still English and the chunk reads
# sR, not the flag — the gate the run drives is the chunk's, not the
# translation's. Names the chunk leaves behind are removed again, as
# `render_case` does.
run_section_chunk <- function(report, language = "en") {
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup(report, "none")
  localeObj <<- list(language = language)
  old <- setwd(report_path(report))
  on.exit(setwd(old), add = TRUE)
  chunk <- knitr::purl("../common/_sources_attributions.Rmd", quiet = TRUE,
                       output = tempfile(fileext = ".R"))
  out <- capture.output(
    suppressWarnings(suppressMessages(
      eval(parse(chunk), envir = globalenv()))),
    type = "output")
  paste(out, collapse = "\n")
}

# Resolved once at sourcing time, where `report_path` reaches these files from
# either standing (the runner's root or testthat's own directory); the
# normalization pins the paths before any body changes the directory.
sources_yaml_path <- normalizePath(report_path("common", "_sources.yaml"))
common_yaml_path <- normalizePath(report_path("common.yaml"))

# The rendered bullet of one source: its "* " line and the indented lines that
# follow, up to the next bullet — or, for the section's last entry, to the
# section's end, so anything printed after the last bullet belongs to its
# block. A field is thus asserted on the entry it names, not merely somewhere
# in the section, where another entry's equal licence or the translation note
# could stand in for it. NA when the name's bullet is missing or doubled.
section_block <- function(section, name) {
  lines <- strsplit(section, "\n", fixed = TRUE)[[1]]
  starts <- which(startsWith(lines, "* ") & grepl(name, lines, fixed = TRUE))
  if (length(starts) != 1L) return(NA_character_)
  bullets <- which(startsWith(lines, "* "))
  later <- bullets[bullets > starts[1L]]
  end <- if (length(later) > 0L) later[1L] - 1L else length(lines)
  paste(lines[seq.int(starts[1L], end)], collapse = "\n")
}

test_that("each report's closing section prints every source the directory names", {
  for (report in c("Reference-Report", "Partner-Report")) {
    section <- run_section_chunk(report)
    src <- yaml::read_yaml(sources_yaml_path)
    for (s in src$sources) {
      block <- section_block(section, s$name)
      expect_false(is.na(block),
                   label = paste0(report, ": source `", s$id, "` prints by name"))
      if (!is.null(s$licence)) {
        expect_true(grepl(s$licence, block, fixed = TRUE),
                    label = paste0(report, ": source `", s$id, "` prints its licence in its own bullet"))
      }
      if (!is.null(s$licence_url)) {
        expect_true(grepl(s$licence_url, block, fixed = TRUE),
                    label = paste0(report, ": source `", s$id,
                                   "` links its licence designation to the licence text"))
      }
      if (!is.null(s$terms)) {
        expect_true(grepl(s$terms, block, fixed = TRUE),
                    label = paste0(report, ": source `", s$id, "` prints its terms verbatim in its own bullet"))
      }
      if (!is.null(s$citation)) {
        expect_true(grepl(s$citation, block, fixed = TRUE),
                    label = paste0(report, ": source `", s$id, "` prints its citation in its own bullet"))
      }
    }
  }
})

# The rule by which a `licence:` designation counts as Creative Commons, for
# the link requirement below: a CC form at the start, spaced ("CC BY 4.0") or
# hyphenated ("CC-BY 4.0") alike, "CC0" on its own, or the name spelled out. A
# bare letter pair beyond these does not.
cc_licence_pattern <- "^CC[ -]|^CC0|^Creative Commons"

test_that("the Creative Commons recognition covers the designations that exist", {
  # Catalogue entries spell the licences with a space, with a hyphen, or with
  # the name out; every such form must fall under the link requirement, and a
  # licence that is not Creative Commons must stay out of it.
  expect_true(all(grepl(cc_licence_pattern,
                        c("CC BY 4.0", "CC-BY 4.0", "CC-BY-SA 4.0",
                          "CC0 1.0", "Creative Commons Zero 1.0"),
                        ignore.case = TRUE)))
  expect_false(any(grepl(cc_licence_pattern,
                         c("MIT", "Apache 2.0", "ODbL 1.0"),
                         ignore.case = TRUE)))
})

test_that("every source with a Creative Commons licence carries the link to the licence text", {
  # The directory's header states the rule: a `licence:` naming a Creative
  # Commons licence carries a `licence_url:` beside it, because the licence
  # asks for its own text to be linked.
  src <- yaml::read_yaml(sources_yaml_path)
  for (s in src$sources) {
    if (!is.null(s$licence) && grepl(cc_licence_pattern, s$licence, ignore.case = TRUE)) {
      expect_false(is.null(s$licence_url),
                   label = paste0("source `", s$id, "` names a Creative Commons licence and must carry its link"))
    }
  }
})

test_that("the LPSN entry states its licence and its current reference", {
  section <- run_section_chunk("Reference-Report")
  # LPSN's copyright page licenses its data CC BY-SA 4.0, asks that a use cite
  # the most recent of its references — Freese et al. (2026) — and name
  # the date of access; the catalogue's names come from its export of
  # 2 November 2026, and the entry links the page that states the terms.
  expect_true(grepl("CC BY-SA 4.0", section, fixed = TRUE),
              label = "the LPSN entry prints CC BY-SA 4.0")
  expect_true(grepl("doi:10.1093/nar/gkaf1110", section, fixed = TRUE),
              label = "the LPSN entry cites Freese et al. (2026)")
  expect_true(grepl("2 November 2026", section, fixed = TRUE),
              label = "the LPSN entry names the date of access")
  expect_true(grepl("https://lpsn.dsmz.de/text/copyright", section, fixed = TRUE),
              label = "the LPSN entry links LPSN's copyright page")
})

test_that("the closing section cites the two sources of the Access share targets", {
  # The Access share footnote names target 4 b of the impact framework of WHO's
  # Thirteenth General Programme of Work 2019–2023 and paragraph 64 of United
  # Nations General Assembly resolution 79/2, and cites them through this
  # section; the entries are printed here, not merely somewhere in the section.
  section <- run_section_chunk("Reference-Report")
  block <- section_block(section, "Thirteenth General Programme of Work 2019–2023")
  expect_false(is.na(block),
               label = "the section cites the Thirteenth General Programme of Work by its title")
  expect_match(block, "https://creativecommons.org/licenses/by-nc-sa/3.0/igo/", fixed = TRUE,
               label = "the Programme of Work entry links its licence")
  block <- section_block(section, "United Nations General Assembly resolution 79/2")
  expect_false(is.na(block),
               label = "the section cites United Nations General Assembly resolution 79/2")
  expect_match(block, "https://undocs.org/A/RES/79/2", fixed = TRUE,
               label = "the resolution entry links the official document symbol page")
})

test_that("the ECDC entry reproduces the protocol's sentence verbatim", {
  section <- run_section_chunk("Reference-Report")
  expect_true(
    grepl("Reproduction is authorised, provided the source is acknowledged.",
          section, fixed = TRUE),
    label = "the ECDC entry quotes the protocol's sentence verbatim")
})

test_that("only a translated edition prints the translation-catalogue note", {
  section_en <- run_section_chunk("Reference-Report")
  section_de <- run_section_chunk("Reference-Report", language = "de")
  # The note's resource carries a {licence} placeholder; the section's chunk
  # fills it with the licence designation linked to the licence text, so the
  # translatable string holds no markdown. The expectation composes the same
  # fill the chunk performs.
  note_resource <- yaml::read_yaml(common_yaml_path)$
    sourcesAttributions$translationCatalogue
  licence_link <- "[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)"
  note <- gsub("{licence}", licence_link, note_resource, fixed = TRUE)
  expect_false(grepl(licence_link, note_resource, fixed = TRUE),
               label = "the translation-catalogue resource carries no markdown link itself")
  expect_false(grepl(note, section_en, fixed = TRUE),
               label = "the English section carries no translation-catalogue note")
  expect_true(grepl(note, section_de, fixed = TRUE),
              label = "a non-English edition prints the translation-catalogue note with the licence linked")
})

test_that("a source the section names that the directory does not carry fails the render", {
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup("Reference-Report", "none")
  dir <- tempfile("sources-attribution-fixture-")
  if (!dir.create(dir, recursive = TRUE) ||
      !dir.create(file.path(dir, "report")) ||
      !dir.create(file.path(dir, "common"))) {
    rlang::abort("the fixture directories of this test could not be created")
  }
  src <- yaml::read_yaml(sources_yaml_path)
  src$sources <- Filter(function(s) !identical(s$id, "nhsn"), src$sources)
  yaml::write_yaml(src, file.path(dir, "common", "_sources.yaml"))
  chunk <- knitr::purl(report_path("common", "_sources_attributions.Rmd"),
                       quiet = TRUE, output = tempfile(fileext = ".R"))
  old <- setwd(file.path(dir, "report"))
  on.exit(setwd(old), add = TRUE)
  err <- expect_error(eval(parse(chunk), envir = globalenv()),
                      class = "neoipcr_source_not_in_directory")
  expect_true(grepl("nhsn", conditionMessage(err), fixed = TRUE),
              label = "the refusal names the source the directory lacks")
})

# The quartile interval columns the engine stores beside each quartile: the
# whole ABR table chunk reads them on every render, while the shared helper
# fixture predates them. The zero-width intervals are enough here — this test
# reads the source note under the table, not the interval cells.
abr_with_quartile_cis <- function(tbl) {
  dplyr::mutate(
    tbl,
    q1_ci_lower = .data$q1, q1_ci_upper = .data$q1,
    q2_ci_lower = .data$q2, q2_ci_upper = .data$q2,
    q3_ci_lower = .data$q3, q3_ci_upper = .data$q3)
}

# The expected note is the string resource as it stands in common.yaml, with
# the closing section's own heading filled in for the placeholder — the same
# fill the tables' chunk performs, so the expectation and the installed note
# are the words a reader must see under every table that prints
# infectious-agent names. One test per table, so a missing note fails its own
# table's test alone.
note_cases <- list(
  list(report = "Reference-Report", ci = "all", data = "reference_data",
       slot = "infectious_agent_detection_rate_per_agent_table",
       label = "tbl-agent-per-infection-rate",
       fixture = fixture_agent_per_infection_typed()),
  list(report = "Partner-Report", ci = "all", data = "benchmark_data",
       slot = "infectious_agent_detection_rate_per_agent_table",
       label = "tbl-agent-per-infection-rate",
       fixture = fixture_agent_per_infection_typed_own()),
  list(report = "Reference-Report", ci = "none", data = "reference_data",
       slot = "infectious_agent_resistance_rate_table",
       label = "tbl-organism-resistance-rate",
       fixture = fixture_resistance_ref()),
  list(report = "Partner-Report", ci = "all", data = "benchmark_data",
       slot = "infectious_agent_resistance_rate_table",
       label = "tbl-organism-resistance-rate",
       fixture = fixture_resistance_own()),
  list(report = "Reference-Report", ci = "all", data = "reference_data",
       slot = "abr_infection_rate_table",
       label = "tbl-abr-infection-rate",
       fixture = abr_with_quartile_cis(fixture_abr_infection_rate_groups())),
  list(report = "Partner-Report", ci = "all", data = "benchmark_data",
       slot = "abr_infection_rate_table",
       label = "tbl-abr-infection-rate",
       fixture = fixture_abr_own()))
note_yaml <- yaml::read_yaml(common_yaml_path)
note_expected <- gsub("{section}", note_yaml$headings$sources_and_attributions,
                      note_yaml$infectious_agents_source_note, fixed = TRUE)
for (case in note_cases) {
  test_that(paste0("the shared source note stands under the ", case$report,
                   " ", case$label), {
    tbl <- render_case(case$report, case$ci, case$data,
                       stats::setNames(list(case$fixture), case$slot),
                       label = case$label)
    expect_true(note_expected %in% source_note_texts(tbl),
                label = paste0(case$report, "/`", case$slot,
                               "`: the source note stands under the table"))
  })
}

test_that("the Reference Report configures the PDF rights statement from the licence sentence, and the Partner Report configures none", {
  # This inspects the render configuration's include-in-header text; the
  # produced XMP carries the value as a single English-language item in either
  # render language, as a probe with \DocumentMetadata{debug={xmp-export}}
  # shows.
  expected <- yaml::read_yaml(common_yaml_path)$headerList$licenceText
  header_text <- yaml::read_yaml(report_path("Reference-Report", "_quarto.yml"))$
    format$pdf$`include-in-header`$text
  hit <- regmatches(header_text, regexpr("pdfcopyright=\\{.*\\}\\}\\}", header_text))
  expect_length(hit, 1L)
  entry <- sub("^pdfcopyright=\\{\\{", "", sub("\\}\\}\\}$", "", hit))
  # The metadata layer reads the value as a comma list, and an entry without a
  # language of its own takes the render's: a translated render would label this
  # English sentence with its own language, so it declares English.
  expect_match(entry, "[en]", fixed = TRUE,
               label = "the rights entry declares its own language")
  sentence <- sub("^\\[en\\]", "", entry)
  expect_identical(
    sentence, expected,
    info = "the PDF rights statement and the page-1 licence sentence are one sentence"
  )
  partner_text <- yaml::read_yaml(report_path("Partner-Report", "_quarto.yml"))$
    format$pdf$`include-in-header`$text
  expect_no_match(partner_text, "pdfcopyright", fixed = TRUE)
})
