# The closing "Sources and Attributions" section, driven the way the render
# runs its chunk: the shared chunk file purl'd and evaluated over the report
# directory with the string layer the harness installs, its `cat` output
# captured. The loop over the sources reads the same YAML parser's answer to
# the same file the section reads, while the LPSN and ECDC expectations pin
# what those sources' own pages say, so they fail if an entry drifts from the
# source. The tests cover both reports the section stands in, every source's
# name and terms, the Creative Commons entries' link requirement, the
# translation-catalogue note's gate, the shared source note under every
# infectious-agent table and its naming of the infectious-agent list's
# release the dataset stores, the PDF rights statement against the page-1
# sentence, a source the section names that the directory does not
# carry: that must fail the render, because the section
# otherwise prints a nameless bullet a build ships silently, and the halves'
# visibility flags, their single-entry gates, and the refusal of a report that
# computes no flags at all.

# The shared chunk as one report's render runs it: the harness's setup for
# that report, the chunk purl'd and evaluated in the global environment from
# the report's own directory (where it finds ../common/_sources.yaml, the path
# the render gives it), and the whole section's output as one string. The
# `language` flag is set after the harness installs, since installing resets
# it to English; a non-English run keeps the English string resources because
# the harness builds sR while the locale is still English and the chunk reads
# sR, not the flag — the gate the run drives is the chunk's, not the
# translation's. The `flags` are the seven visibility flags the report's setup
# computes for the chunk before its chunk runs; the default stands for every
# table printing, the state the tests of the whole section describe. Names
# the chunk and the flags leave behind are removed again, as `render_case`
# does.
run_section_chunk <- function(report, language = "en", flags = list(
    show_infectious_agent_sources = TRUE,
    show_infectious_agent_name_sources = TRUE, show_antibiotic_sources = TRUE,
    show_atc_source = TRUE, show_access_share_sources = TRUE,
    show_ichi_source = TRUE, show_world_bank_source = TRUE)) {
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup(report, "none")
  list2env(flags, envir = globalenv())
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
  # The section reads the seven visibility flags the report's setup computes;
  # this fixture drives the chunk directly, so it hands in the state of a
  # report that prints every table.
  assign("show_infectious_agent_sources", TRUE, envir = globalenv())
  assign("show_infectious_agent_name_sources", TRUE, envir = globalenv())
  assign("show_antibiotic_sources", TRUE, envir = globalenv())
  assign("show_atc_source", TRUE, envir = globalenv())
  assign("show_access_share_sources", TRUE, envir = globalenv())
  assign("show_ichi_source", TRUE, envir = globalenv())
  assign("show_world_bank_source", TRUE, envir = globalenv())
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

# ── The two halves and their flags ───────────────────────────────
#
# The section closes both reports, but its two halves serve different tables:
# the infectious-agent sources are the names under the three tables that carry
# the shared source note, and the antibiotic sources those under the risk and
# antibiotic-utilization tables. A class's report without one of those still
# needs the other half, and the section's heading leaves only where neither
# prints. These runs drive the chunk with the flags the report's setup is to
# compute, and pin which entries follow the half and which follow one table
# alone.

sources_config <- yaml::read_yaml(common_yaml_path)
agent_half_heading <- sources_config$sourcesAttributions$infectiousAgentSources
antibiotic_half_heading <-
  sources_config$sourcesAttributions$antibioticSources
sources_directory <- yaml::read_yaml(sources_yaml_path)
source_names <- stats::setNames(
  vapply(sources_directory$sources, function(s) s$name, character(1)),
  vapply(sources_directory$sources, function(s) s$id, character(1)))
agent_name_half_ids <- c("lpsn", "lorn", "mycobank", "ictv", "ecdc", "bacdive")
agent_half_ids <- c("nhsn", agent_name_half_ids)
antibiotic_half_ids <- c("aware", "atc", "gpw13", "unga79_2")
# The chunk's default state with the flags of one run merged in; every
# unset-flag and malformed-flag test composes its list this way, so adding a
# flag to the chunk never silently unsets one in the other tests.
section_flags <- function(...) {
  modifyList(list(show_infectious_agent_sources = TRUE,
                  show_infectious_agent_name_sources = TRUE,
                  show_antibiotic_sources = TRUE,
                  show_atc_source = TRUE, show_access_share_sources = TRUE,
                  show_ichi_source = TRUE, show_world_bank_source = TRUE),
             list(...))
}

test_that("the infectious-agent half stands and falls with its flag", {
  off <- run_section_chunk(
    "Reference-Report",
    flags = section_flags(show_infectious_agent_sources = FALSE,
                          show_infectious_agent_name_sources = FALSE))
  expect_no_match(off, paste0("### ", agent_half_heading), fixed = TRUE,
                  label = "the half's heading leaves with the half")
  for (id in agent_half_ids) {
    expect_no_match(off, source_names[[id]], fixed = TRUE,
                    label = paste0("source `", id, "` leaves with the half"))
  }
  # The other half is untouched: the section keeps its purpose.
  expect_match(off, paste0("### ", antibiotic_half_heading), fixed = TRUE,
               label = "the antibiotic half stands on its own flag")
  on <- run_section_chunk(
    "Reference-Report",
    flags = section_flags(show_infectious_agent_sources = TRUE,
                          show_antibiotic_sources = FALSE,
                          show_atc_source = FALSE,
                          show_access_share_sources = FALSE))
  for (id in agent_half_ids) {
    expect_match(on, source_names[[id]], fixed = TRUE,
                 label = paste0("source `", id, "` prints with the half on"))
  }
})

test_that("the NHSN entry follows the half and the catalogues the names", {
  # The incidence densities classify the kinds of primary sepsis/BSI by the
  # NHSN definitions alone: with no infectious-agent table printing, the half
  # owes the NHSN entry and nothing else, and the catalogues behind the
  # names no edition of this report prints stay out.
  kinds_only <- run_section_chunk(
    "Reference-Report",
    flags = section_flags(show_infectious_agent_name_sources = FALSE))
  expect_match(kinds_only, paste0("### ", agent_half_heading), fixed = TRUE,
               label = "the half stands on the incidence table's kinds")
  expect_match(kinds_only, source_names[["nhsn"]], fixed = TRUE,
               label = "the NHSN entry prints with the half")
  for (id in agent_name_half_ids) {
    expect_no_match(kinds_only, source_names[[id]], fixed = TRUE,
                    label = paste0("catalogue `", id,
                                   "` leaves where no name prints"))
  }
})

test_that("the antibiotic half stands and falls with its flag", {
  off <- run_section_chunk(
    "Reference-Report",
    flags = section_flags(show_infectious_agent_sources = TRUE,
                          show_antibiotic_sources = FALSE,
                          show_atc_source = FALSE,
                          show_access_share_sources = FALSE))
  expect_no_match(off, paste0("### ", antibiotic_half_heading), fixed = TRUE,
                  label = "the half's heading leaves with the half")
  for (id in antibiotic_half_ids) {
    expect_no_match(off, source_names[[id]], fixed = TRUE,
                    label = paste0("source `", id, "` leaves with the half"))
  }
  expect_match(off, paste0("### ", agent_half_heading), fixed = TRUE,
               label = "the infectious-agent half stands on its own flag")
})

test_that("the ATC entry follows the antibiotic table alone", {
  # The ATC/DDD index classifies the antibiotics the utilization table groups;
  # of the two antibiotic tables it follows only that one.
  out <- run_section_chunk(
    "Reference-Report",
    flags = section_flags(show_atc_source = FALSE))
  expect_no_match(out, source_names[["atc"]], fixed = TRUE,
                  label = "the ATC entry leaves when no antibiotic table prints")
  expect_match(out, source_names[["aware"]], fixed = TRUE,
               label = "the AWaRe entry stands on the half's own flag")
})

test_that("the Access share targets follow the risk table alone", {
  # The Access-share footnote of the risk table names the programme of work
  # and the resolution; the AWaRe classification prints in the antibiotic
  # table too, so only these two entries follow the risk table alone.
  out <- run_section_chunk(
    "Reference-Report",
    flags = section_flags(show_access_share_sources = FALSE))
  expect_no_match(out, source_names[["gpw13"]], fixed = TRUE,
                  label = "the programme-of-work entry follows the risk table")
  expect_no_match(out, source_names[["unga79_2"]], fixed = TRUE,
                  label = "the resolution entry follows the risk table")
  expect_match(out, source_names[["aware"]], fixed = TRUE,
               label = "the AWaRe entry stays")
  expect_match(out, source_names[["atc"]], fixed = TRUE,
               label = "the ATC entry stays")
})

test_that("the translated-names note stands with the printed names", {
  note_resource <- sources_config$sourcesAttributions$translationCatalogue
  licence_link <- "[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)"
  note <- gsub("{licence}", licence_link, note_resource, fixed = TRUE)
  off <- run_section_chunk(
    "Reference-Report", language = "de",
    flags = section_flags(show_infectious_agent_name_sources = FALSE))
  expect_false(grepl(note, off, fixed = TRUE),
               label = paste0("the note leaves where the half prints no name, ",
                              "as with the incidence table's kinds alone"))
  on <- run_section_chunk("Reference-Report", language = "de")
  expect_true(grepl(note, on, fixed = TRUE),
              label = "a translated edition with the names prints the note")
})

test_that("the chunk refuses a report that computes no visibility flags", {
  # A render whose setup forgot the flags would print the whole section under
  # a half that no table of the report needs; a loud failure is the only
  # answer that cannot ship quietly.
  expect_error(run_section_chunk("Reference-Report", flags = list()),
               class = "neoipcr_sources_flags_unset")
})

test_that("a half flag set to anything but one logical value refuses the render", {
  # A half flag the setup computed wrong — a string, a count — says nothing
  # about the tables; taking the string TRUE for unset would print the other
  # half alone, and taking it for set the half alone: the render refuses and
  # names the flag either way.
  expect_error(
    run_section_chunk(
      "Reference-Report",
      flags = list(show_infectious_agent_sources = "TRUE",
                   show_antibiotic_sources = TRUE)),
    class = "neoipcr_sources_flag_malformed")
  expect_error(
    run_section_chunk(
      "Reference-Report",
      flags = list(show_infectious_agent_sources = TRUE,
                   show_antibiotic_sources = c(TRUE, FALSE))),
    class = "neoipcr_sources_flag_malformed")
})

test_that("a half flag of NA names its own refusal", {
  # A half flag that is NA is neither the unset case (a setup that computed
  # nothing) nor a value the chunk can read.
  expect_error(
    run_section_chunk(
      "Reference-Report",
      flags = list(show_infectious_agent_sources = NA,
                   show_antibiotic_sources = TRUE)),
    class = "neoipcr_sources_flag_malformed")
})

test_that("a malformed half refuses even when the other half is unset", {
  # An unset flag must not hide a malformed one: `show_infectious_agent_sources`
  # is absent here and `show_antibiotic_sources` is a string, and the refusal
  # has to name the malformed one, which a guard that stopped at the first
  # unset flag would never see.
  expect_error(
    run_section_chunk(
      "Reference-Report",
      flags = list(show_antibiotic_sources = "yes")),
    class = "neoipcr_sources_flag_malformed")
})

test_that("an entry flag set to anything but one logical value refuses the render", {
  # An entry flag set to a stray value says nothing about its entry: read as
  # unset it hides the entry under a table that prints, read as set it prints
  # the entry under a table that left.
  expect_error(
    run_section_chunk(
      "Reference-Report",
      flags = list(show_infectious_agent_sources = TRUE,
                   show_antibiotic_sources = TRUE,
                   show_atc_source = "yes")),
    class = "neoipcr_sources_flag_malformed")
})

test_that("an unset entry flag refuses the render like a half flag", {
  # The ATC switch decides one entry of the antibiotic half; a setup that
  # stopped computing it would print the entry under a utilization table that
  # left, so the chunk refuses rather than default it to printing.
  missing_atc <- section_flags()
  missing_atc$show_atc_source <- NULL
  expect_error(
    run_section_chunk("Reference-Report", flags = missing_atc),
    class = "neoipcr_sources_flags_unset")
})

test_that("an unset entry flag refuses the other half's entry too", {
  # The Access share entries are gated by the same rule as the ATC entry, and
  # both are read before any of the half's text is written.
  missing_access <- section_flags()
  missing_access$show_access_share_sources <- NULL
  expect_error(
    run_section_chunk("Reference-Report", flags = missing_access),
    class = "neoipcr_sources_flags_unset")
})

test_that("a malformed entry flag refuses even when its half is off", {
  # A switch no half of this render prints is still a switch the setup got
  # wrong, and the refusal that names it must not depend on the half.
  expect_error(
    run_section_chunk(
      "Reference-Report",
      flags = list(show_infectious_agent_sources = TRUE,
                   show_antibiotic_sources = FALSE,
                   show_atc_source = "yes")),
    class = "neoipcr_sources_flag_malformed")
})

# ── The third part and its two flags ─────────────────────────────
#
# The third part of the section names the sources the reports draw on
# outside the two classifications: WHO's International Classification of
# Health Interventions (ICHI), whose code the surgical-procedure table's
# footnote names, and the World Bank income groups, which the title page
# groups the countries by. Each entry follows its own flag, the heading
# stands where either does, and the refusal rules the chunk applies to
# every flag reach these too.
third_part_heading <- paste0("### ",
  sources_config$sourcesAttributions$otherClassificationSources)
ichi_note <- "Cited for the footnote of the table of surgical procedures, which names one of its codes."
world_bank_note <- paste(
  "Where a report gives the names of the groups in a language other than",
  "English, the translation is not the World Bank's.")

test_that("the third part stands on the ICHI flag alone", {
  out <- run_section_chunk(
    "Reference-Report",
    flags = section_flags(show_infectious_agent_sources = FALSE,
                          show_infectious_agent_name_sources = FALSE,
                          show_antibiotic_sources = FALSE,
                          show_atc_source = FALSE,
                          show_access_share_sources = FALSE,
                          show_world_bank_source = FALSE))
  expect_match(out, third_part_heading, fixed = TRUE,
               label = "the third part's heading stands on its own flag")
  expect_match(out, "WHO International Classification of Health Interventions (ICHI)",
               fixed = TRUE, label = "the ICHI entry prints on its own flag")
  expect_match(out, ichi_note, fixed = TRUE,
               label = "the ICHI entry carries its note")
  expect_no_match(out, "World Bank country and lending groups", fixed = TRUE,
                   label = "the income-groups entry leaves with its flag")
  expect_match(out, sources_config$sourcesAttributions$intro, fixed = TRUE,
               label = "the section's intro stands on the third part alone")
})

test_that("the third part stands on the income-groups flag alone", {
  out <- run_section_chunk(
    "Reference-Report",
    flags = section_flags(show_infectious_agent_sources = FALSE,
                          show_infectious_agent_name_sources = FALSE,
                          show_antibiotic_sources = FALSE,
                          show_atc_source = FALSE,
                          show_access_share_sources = FALSE,
                          show_ichi_source = FALSE))
  expect_match(out, third_part_heading, fixed = TRUE,
               label = "the third part's heading stands on its own flag")
  expect_match(out, "World Bank country and lending groups", fixed = TRUE,
               label = "the income-groups entry prints on its own flag")
  expect_match(out, world_bank_note, fixed = TRUE,
               label = "the income-groups entry carries its note")
  expect_no_match(out, "WHO International Classification of Health Interventions (ICHI)",
                  fixed = TRUE, label = "the ICHI entry leaves with its flag")
})

test_that("the third part falls with both of its flags off", {
  out <- run_section_chunk(
    "Reference-Report",
    flags = section_flags(show_ichi_source = FALSE,
                          show_world_bank_source = FALSE))
  expect_no_match(out, "### Sources of Other Classifications", fixed = TRUE,
                  label = "the heading leaves where neither entry prints")
  expect_no_match(out, "WHO International Classification of Health Interventions (ICHI)",
                  fixed = TRUE, label = "the ICHI entry leaves with both flags off")
  expect_no_match(out, "World Bank country and lending groups", fixed = TRUE,
                  label = "the income-groups entry leaves with both flags off")
  expect_match(out, paste0("### ", agent_half_heading), fixed = TRUE,
               label = "the halves stand untouched by their flags")
})

test_that("an unset third-part flag refuses the render like an entry flag", {
  # A setup that stopped computing one of them would print the entry under
  # material that left, so the chunk refuses rather than default it.
  missing_ichi <- section_flags()
  missing_ichi$show_ichi_source <- NULL
  expect_error(
    run_section_chunk("Reference-Report", flags = missing_ichi),
    class = "neoipcr_sources_flags_unset")
  missing_bank <- section_flags()
  missing_bank$show_world_bank_source <- NULL
  expect_error(
    run_section_chunk("Reference-Report", flags = missing_bank),
    class = "neoipcr_sources_flags_unset")
})

test_that("a malformed third-part flag refuses the render", {
  expect_error(
    run_section_chunk(
      "Reference-Report",
      flags = list(show_infectious_agent_sources = TRUE,
                   show_antibiotic_sources = TRUE,
                   show_world_bank_source = "yes")),
    class = "neoipcr_sources_flag_malformed")
})

# The seven flags the shared chunk reads, each assigned exactly once at the
# top level of a report's own _setup.qmd. The section's own tests set them by
# hand, since `run_section_chunk()` does not run a report's setup; a setup
# that lost one would only be caught by a render of the whole report. This
# reads them where they are written, so the wiring that gives the shared
# chunk its flags stands on its own.
section_setup_flags <- c("show_infectious_agent_sources",
                         "show_infectious_agent_name_sources",
                         "show_antibiotic_sources",
                         "show_atc_source",
                         "show_access_share_sources",
                         "show_ichi_source",
                         "show_world_bank_source")

test_that("each report's setup assigns every flag the shared chunk reads", {
  for (report in c("Reference-Report", "Partner-Report")) {
    src <- knitr::purl(report_path(report, "_setup.qmd"), quiet = TRUE,
                       output = tempfile(fileext = ".R"))
    assigns <- as.list(parse(src))
    for (flag in section_setup_flags) {
      e <- Filter(function(x) {
        is.call(x) && identical(as.character(x[[1]]), "<-") &&
          identical(as.character(x[[2]]), flag)
      }, assigns)
      expect_identical(length(e), 1L,
                       label = paste0(report, ": `", flag,
                                      "` is assigned exactly once"))
    }
  }
})

# The chunk that prints the section refuses a flag it cannot read, so a
# report's setup must compute each of the seven as one logical value. The
# seven assignments combine the values the setups call the prints — booleans
# over the switches and the dataset — so those prints stand in here as
# inputs, and what the run proves is that each setup's own assignments turn
# them into one logical value.
test_that("each report's setup computes the flags it hands the section", {
  local((function() {
    before <- ls(globalenv())
    on.exit({
      added <- setdiff(ls(globalenv()), before)
      if (length(added) > 0L) rm(list = added, envir = globalenv())
    }, add = TRUE)
    for (report in c("Reference-Report", "Partner-Report")) {
      install_render_setup(report, "none")
      src <- knitr::purl(report_path(report, "_setup.qmd"), quiet = TRUE,
                         output = tempfile(fileext = ".R"))
      body <- Filter(function(x) {
        is.call(x) && identical(as.character(x[[1]]), "<-") &&
          is.symbol(x[[2]]) && as.character(x[[2]]) %in% section_setup_flags
      }, as.list(parse(src)))
      expect_identical(length(body), length(section_setup_flags),
                       label = paste0(report, ": the flags are seven assignments"))
      params <<- as.list(c(
        includeRiskDensityRateTable = TRUE,
        includeAntibioticUtilisationTable = TRUE,
        includeIncidenceDensityTable = TRUE))
      risk_table_prints <- TRUE
      antibiotic_utilization_prints <- TRUE
      agent_per_infection_prints <- TRUE
      resistant_prints <- TRUE
      infectious_agent_resistance_prints <- TRUE
      show_section_infectious <- TRUE
      # The two inputs the flags read besides the prints: the Access share
      # shape of the stored utilization table and the incidence table's list
      # kinds, as booleans over what the datasets hold. The Partner
      # expressions read the stored tables directly, and a report rendered
      # without a dataset stands for the empty shape.
      access_share_prints <- TRUE
      incidence_bsi_kinds_prints <- TRUE
      # The surgery prose's fact and the stored dataset, as the ICHI and the
      # income-groups assignments read them: an empty dataset stands for the
      # shape with no countries at all, class columns included.
      surgery_prose_names_table <- TRUE
      benchmark_data <- NULL
      reference_data <- NULL
      for (assignment in body) eval(assignment, envir = environment())
      for (flag in section_setup_flags) {
        value <- get(flag, envir = environment())
        expect_true(is.logical(value) && length(value) == 1L && !is.na(value),
                    label = paste0(report, "/`", flag, "`: one logical value"))
      }
    }
  })())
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

# The expected notes are the string resources as they stand in common.yaml,
# with the closing section's own heading filled in for the placeholder — the
# same fill the tables' chunk performs, so the expectation and the installed
# note are the words a reader must see under every table that prints
# infectious-agent names. `release_note_expected` composes the naming variant
# the same way, from the driven version and the address of the release that
# number names.
note_yaml <- yaml::read_yaml(common_yaml_path)
note_expected <- gsub("{section}", note_yaml$headings$sources_and_attributions,
                      note_yaml$infectious_agents_source_note, fixed = TRUE)
release_note_expected <- function(version) {
  gsub("{release}",
       paste0("[", version,
              "](https://github.com/NeoIPC/Surveillance-Toolkit/releases/tag/infectious-agents-v",
              version, ")"),
       gsub("{section}", note_yaml$headings$sources_and_attributions,
            note_yaml$infectious_agents_source_note_release, fixed = TRUE),
       fixed = TRUE)
}
# One test per table, so a missing note fails its own table's test alone.
# Every case stores a release in its dataset's metadata, and every case
# expects the note naming it: a table chunk that stopped handing its
# dataset's metadata to the shared helper would print the sentence naming
# the list alone and fail here, which no plain-note expectation could see.
# The Partner cases name the reference's metadata NULL, the state where no
# comparison was merged and the department's own release stands.
note_cases <- list(
  list(report = "Reference-Report", ci = "all", data = "reference_data",
       slot = "infectious_agent_detection_rate_per_agent_table",
       label = "tbl-agent-per-infection-rate",
       fixture = fixture_agent_per_infection_typed(),
       metadata = list(infectious_agent_tables =
                         list(version = "9.9.9-release-test"))),
  list(report = "Partner-Report", ci = "all", data = "benchmark_data",
       slot = "infectious_agent_detection_rate_per_agent_table",
       label = "tbl-agent-per-infection-rate",
       fixture = fixture_agent_per_infection_typed_own(),
       metadata = list(own = list(infectious_agent_tables =
                                    list(version = "9.9.9-release-test")),
                       ref = NULL)),
  list(report = "Reference-Report", ci = "none", data = "reference_data",
       slot = "infectious_agent_resistance_rate_table",
       label = "tbl-organism-resistance-rate",
       fixture = fixture_resistance_ref(),
       metadata = list(infectious_agent_tables =
                         list(version = "9.9.9-release-test"))),
  list(report = "Partner-Report", ci = "all", data = "benchmark_data",
       slot = "infectious_agent_resistance_rate_table",
       label = "tbl-organism-resistance-rate",
       fixture = fixture_resistance_own(),
       metadata = list(own = list(infectious_agent_tables =
                                    list(version = "9.9.9-release-test")),
                       ref = NULL)),
  list(report = "Reference-Report", ci = "all", data = "reference_data",
       slot = "abr_infection_rate_table",
       label = "tbl-abr-infection-rate",
       fixture = abr_with_quartile_cis(fixture_abr_infection_rate_groups()),
       metadata = list(infectious_agent_tables =
                         list(version = "9.9.9-release-test"))),
  list(report = "Partner-Report", ci = "all", data = "benchmark_data",
       slot = "abr_infection_rate_table",
       label = "tbl-abr-infection-rate",
       fixture = fixture_abr_own(),
       metadata = list(own = list(infectious_agent_tables =
                                    list(version = "9.9.9-release-test")),
                       ref = NULL)))
for (case in note_cases) {
  test_that(paste0("the shared source note stands under the ", case$report,
                   " ", case$label), {
    data <- stats::setNames(list(case$fixture), case$slot)
    data$metadata <- case$metadata
    tbl <- render_case(case$report, case$ci, case$data, data,
                       label = case$label)
    expect_true(release_note_expected("9.9.9-release-test") %in%
                  source_note_texts(tbl),
                label = paste0(case$report, "/`", case$slot,
                               "`: the source note names the stored release"))
  })
}

# The note naming the release of the list: the version comes from the stored
# dataset's metadata (the engine's `metadata$infectious_agent_tables$version`)
# and never from a literal, so a case drives a synthetic version through the
# shared helper and the expected text is composed from the same string keys the
# helper fills — the word for release, the number, and the address of the
# release that number names, nothing else. The cases: one dataset stores a
# release; a dataset stores none; two datasets store the same one; two datasets
# name different ones; one of a pair stores no release, where the reader cannot
# tell which release the tables follow and the plain sentence stands; and a
# report without a comparison at all, whose own dataset names the one release
# its tables follow.
release_cases <- list(
  list(name = "names the release a dataset stores",
       metadata = list(list(infectious_agent_tables =
                              list(version = "9.9.9-release-test"))),
       expected = release_note_expected("9.9.9-release-test")),
  list(name = "stays the plain sentence where the dataset stores no release",
       metadata = list(list()),
       expected = note_expected),
  list(name = "names the release both its datasets store alike",
       metadata = list(
         list(infectious_agent_tables = list(version = "9.9.9-release-test")),
         list(infectious_agent_tables = list(version = "9.9.9-release-test"))),
       expected = release_note_expected("9.9.9-release-test")),
  list(name = "stays the plain sentence where its datasets name two different releases",
       metadata = list(
         list(infectious_agent_tables = list(version = "9.9.9-release-test")),
         list(infectious_agent_tables = list(version = "8.8.8-release-test"))),
       expected = note_expected),
  list(name = "stays the plain sentence where one of its datasets stores no release",
       metadata = list(
         list(infectious_agent_tables = list(version = "9.9.9-release-test")),
         list()),
       expected = note_expected),
  list(name = "names the release its own dataset stores where no reference was merged",
       metadata = list(
         list(infectious_agent_tables = list(version = "9.9.9-release-test")),
         NULL),
       expected = release_note_expected("9.9.9-release-test")))
for (case in release_cases) {
  test_that(paste0("the shared source note ", case$name), {
    before <- ls(globalenv())
    on.exit({
      added <- setdiff(ls(globalenv()), before)
      if (length(added) > 0L) rm(list = added, envir = globalenv())
    })
    install_render_setup("Reference-Report", "none")
    tbl <- add_infectious_agents_source_note(gt::gt(data.frame(x = 1)),
                                             case$metadata)
    texts <- source_note_texts(tbl)
    expect_length(texts, 1L)
    expect_identical(texts[[1]], case$expected)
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
