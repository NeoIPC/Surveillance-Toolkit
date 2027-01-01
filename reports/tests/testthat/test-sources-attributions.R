# The closing "Sources and Attributions" section, driven the way the render
# runs its chunk: the shared chunk file purl'd and evaluated over the report
# directory with the string layer the harness installs, its `cat` output
# captured. The loop over the sources reads the same YAML parser's answer to
# the same file the section reads, while the LPSN and ECDC expectations pin
# what those sources' own pages say, so they fail if an entry drifts from the
# source. The tests cover both reports the section stands in: every source's
# name and terms, the Creative Commons entries' link requirement, the sentence
# on what the report uses a source for and the tables that do, the entry of the
# NeoIPC list, the notes on the names that the report translates, and the
# refusal of a source that the section or its directory does not know.
# Beside the section, they hold where a report uses a source, read off the rows
# its tables print, the source notes under the tables of infectious agents, and
# the PDF rights statement against the page-1 sentence.

# Every source of the section in use, by the tables that a report can print it
# in, as `places_of_sources()` gives them.
all_places <- list(
  nhsn = "tbl-incidence-density-rates",
  neoipc_list = c("tbl-agent-per-infection-rate", "tbl-abr-infection-rate",
                  "tbl-organism-resistance-rate"),
  ecdc = c("tbl-agent-per-infection-rate", "tbl-abr-infection-rate",
           "tbl-organism-resistance-rate"),
  lpsn = "tbl-infectious-agent-species",
  lorn = "tbl-infectious-agent-species",
  mycobank = "tbl-infectious-agent-species",
  ictv = "tbl-infectious-agent-species",
  aware = c("tbl-risk-density-rates", "tbl-antibiotic-utilization"),
  atc = "tbl-antibiotic-utilization",
  ichi = "tbl-surgical-procedure-rates",
  world_bank = "title-page")

# The shared chunk as one report's render runs it: the harness's setup for
# that report, the chunk purl'd and evaluated in the global environment from
# the report's own directory (where it finds ../common/_sources.yaml, the path
# the render gives it), and the whole section's output as one string. The
# language is set after the harness installs, since installing resets it to
# English; a non-English run keeps the English string resources because the
# harness builds sR while the locale is still English and the chunk reads sR,
# not the language — what the run shows is what the chunk makes of the language,
# not a translation. `places` and `release` are what the report's setup hands the
# chunk; `places = NULL` leaves them out. `strings` changes the string resources,
# as a translation does, and `translated` says of which names, "antibiotic_groups",
# "antibiotics", or "infectious_agents", the report prints translated ones. Names
# the chunk leaves behind are removed again, as `render_case` does.
run_section_chunk <- function(report = "Reference-Report", language = "en",
                              places = all_places, release = "9.9.9-test",
                              from = report_path(report), strings = identity,
                              translated = character(0)) {
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup(report, "none")
  assign("sR", strings(sR), envir = globalenv())
  names_translated <<- c(
    antibiotic_groups = "antibiotic_groups" %in% translated,
    antibiotics = "antibiotics" %in% translated,
    infectious_agents = "infectious_agents" %in% translated)
  if (!is.null(places)) assign("source_places", places, envir = globalenv())
  assign("infectious_agents_release", release, envir = globalenv())
  localeObj <<- list(language = language)
  chunk <- knitr::purl(report_path("common", "_sources_attributions.Rmd"),
                       quiet = TRUE, output = tempfile(fileext = ".R"))
  old <- setwd(from)
  on.exit(setwd(old), add = TRUE)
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
sources_directory <- yaml::read_yaml(sources_yaml_path)$sources
names(sources_directory) <- vapply(sources_directory, \(s) s$id, character(1))
section_strings <- yaml::read_yaml(common_yaml_path)$sourcesAttributions

# The rendered bullet of one source: its "* " line and the indented lines that
# follow, up to the next bullet or heading — or, for the section's last entry, to
# the section's end, so anything printed after the last bullet belongs to its
# block. A field is thus asserted on the entry it names, not merely somewhere
# in the section, where another entry's equal licence or the note on the
# translated names could stand in for it. NA when the name's bullet is missing
# or doubled.
section_block <- function(section, name) {
  lines <- strsplit(section, "\n", fixed = TRUE)[[1]]
  starts <- which(startsWith(lines, "* ") & grepl(name, lines, fixed = TRUE))
  if (length(starts) != 1L) return(NA_character_)
  ends <- which(startsWith(lines, "* ") | startsWith(lines, "### "))
  later <- ends[ends > starts[1L]]
  end <- if (length(later) > 0L) later[1L] - 1L else length(lines)
  paste(lines[seq.int(starts[1L], end)], collapse = "\n")
}

test_that("each report's closing section prints every source the directory names", {
  # No entry stands in the directory that no report can print.
  expect_setequal(names(sources_directory), setdiff(names(all_places), "neoipc_list"))
  for (report in both_reports) {
    section <- run_section_chunk(report)
    for (s in sources_directory) {
      block <- section_block(section, s$name)
      expect_false(is.na(block),
                   label = paste0(report, ": source `", s$id, "` prints by name"))
      fields <- c("url", "licence", "licence_url", "terms", "note", "disclaimer",
                  "copyright_url", "citation")
      for (field in intersect(fields, names(s))) {
        expect_match(block, s[[field]], fixed = TRUE,
                     info = paste(report, s$id, field))
      }
    }
  }
})

test_that("what the report says of a source in its own words prints in its language", {
  english <- run_section_chunk()
  other <- run_section_chunk(language = "de", strings = \(strings) {
    for (part in c("remarks", "termsPage")) {
      strings$sourcesAttributions[[part]] <- lapply(
        strings$sourcesAttributions[[part]], \(text) paste("\u00dc", text))
    }
    strings
  })
  # Every entry with a page of its terms has the text of the link to it.
  expect_setequal(
    names(section_strings$termsPage),
    names(Filter(\(s) !is.null(s$copyright_url), sources_directory)))
  for (part in c("remarks", "termsPage")) {
    for (id in names(section_strings[[part]])) {
      name <- sources_directory[[id]]$name
      text <- section_strings[[part]][[id]]
      line <- if (part == "remarks") text else
        paste0("[", text, "](", sources_directory[[id]]$copyright_url, ")")
      expect_match(section_block(english, name), paste0("\n  - ", line),
                   fixed = TRUE, info = id)
      expect_match(section_block(other, name), paste("\u00dc", text),
                   fixed = TRUE, info = id)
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
  for (s in sources_directory) {
    if (!is.null(s$licence) && grepl(cc_licence_pattern, s$licence, ignore.case = TRUE)) {
      expect_false(is.null(s$licence_url),
                   label = paste0("source `", s$id, "` names a Creative Commons licence and must carry its link"))
    }
  }
})

test_that("the LPSN entry states its licence and its current reference", {
  block <- section_block(run_section_chunk(), sources_directory$lpsn$name)
  # LPSN's copyright page licenses its data CC BY-SA 4.0, asks that a use cite
  # the most recent of its references — Freese et al. (2026) — and name
  # the date of access; the catalogue's names come from its export of
  # 2 November 2026, and the entry links the page that states the terms.
  for (text in c("CC BY-SA 4.0", "doi:10.1093/nar/gkaf1110", "2 November 2026",
                 "https://lpsn.dsmz.de/text/copyright")) {
    expect_match(block, text, fixed = TRUE)
  }
})

test_that("the ECDC entry reproduces the protocol's sentence verbatim", {
  expect_match(
    section_block(run_section_chunk(), sources_directory$ecdc$name),
    "Reproduction is authorised, provided the source is acknowledged.",
    fixed = TRUE)
})

# ── What the report uses each source for ─────────────────────────

test_that("each entry says first what the report uses it for, and in which tables", {
  section <- run_section_chunk()
  second_line <- function(name) {
    strsplit(section_block(section, name), "\n", fixed = TRUE)[[1L]][[2L]]
  }
  used <- c(
    nhsn = paste("Used to tell recognized pathogens from common commensals in",
                 "@tbl-incidence-density-rates."),
    ecdc = paste("The groups of infectious agents in",
                 "@tbl-agent-per-infection-rate, @tbl-abr-infection-rate, and",
                 "@tbl-organism-resistance-rate follow its categories."),
    lpsn = paste("The bacteria in @tbl-infectious-agent-species take their names",
                 "and ranks from it."),
    lorn = paste("The bacteria in @tbl-infectious-agent-species take the name that",
                 "it recommends, where it recommends one."),
    mycobank = paste("The fungi in @tbl-infectious-agent-species take their names",
                     "and ranks from it."),
    ictv = paste("The viruses in @tbl-infectious-agent-species take their names",
                 "and ranks from it."),
    aware = paste("The categories Access, Watch, and Reserve in",
                  "@tbl-risk-density-rates and @tbl-antibiotic-utilization come",
                  "from it."),
    atc = paste("The groups of antibiotics in @tbl-antibiotic-utilization are",
                "those of its 4th level."),
    ichi = "A note beneath @tbl-surgical-procedure-rates names one of its codes.",
    world_bank = paste("The countries of this report are listed under these",
                       "income groups."))
  expect_setequal(names(used), names(sources_directory))
  for (id in names(used)) {
    expect_identical(second_line(sources_directory[[id]]$name),
                     paste0("  - ", used[[id]]), info = id)
  }
  # Every table is one of the report's, so that each reference leads somewhere.
  labels <- grep("^tbl-", unlist(all_places), value = TRUE)
  for (report in both_reports) {
    files <- list.files(report_path(report, "tables"), full.names = TRUE,
                        pattern = "[.]qmd$")
    chunks <- unlist(lapply(files, readLines, encoding = "UTF-8"))
    for (label in unique(labels)) {
      expect_true(any(grepl(paste0("^#[|] label: ", label, "$"), chunks)) ||
                    any(grepl(paste0("^```[{]r ", label, "[ ,}]"), chunks)),
                  info = paste(report, label))
    }
  }
})

test_that("the NeoIPC list has an entry that leads to the sources it names", {
  readme <- "metadata/common/infectious-agents/README.md"
  block <- section_block(run_section_chunk(), "NeoIPC list")
  expect_identical(
    strsplit(block, "\n", fixed = TRUE)[[1L]][1:2],
    c(paste0("* [NeoIPC list of infectious agents, release 9.9.9-test](",
             "https://github.com/NeoIPC/Surveillance-Toolkit/blob/",
             "infectious-agents-v9.9.9-test/", readme, "#data-sources)"),
      paste("  - The infectious agents in @tbl-agent-per-infection-rate,",
            "@tbl-abr-infection-rate, and @tbl-organism-resistance-rate are",
            "grouped by this list, which names its sources.")))
  # The list of today where the datasets name no one release.
  expect_match(
    section_block(run_section_chunk(release = NULL), "NeoIPC list"),
    paste0("* [NeoIPC list of infectious agents](",
           "https://github.com/NeoIPC/Surveillance-Toolkit/blob/main/", readme,
           "#data-sources)"),
    fixed = TRUE)
  # The heading that the link leads to, and what the list takes from a source
  # that has no entry of its own.
  text <- readLines(report_path("..", readme), encoding = "UTF-8")
  expect_true("## Data Sources" %in% text)
  expect_true(any(grepl("^### BacDive", text)))
})

test_that("an entry prints only where the report uses its source, and a heading
           only above an entry", {
  headings <- c(
    agents = paste0("### ", section_strings$infectiousAgentSources),
    antibiotics = paste0("### ", section_strings$antibioticSources),
    others = paste0("### ", section_strings$otherClassificationSources))
  parts <- list(
    agents = c("nhsn", "neoipc_list", "ecdc", "lpsn", "lorn", "mycobank", "ictv"),
    antibiotics = c("aware", "atc"),
    others = c("ichi", "world_bank"))
  name_of <- function(id) {
    if (id == "neoipc_list") "NeoIPC list of infectious agents, release" else
      sources_directory[[id]]$name
  }
  for (id in names(all_places)) {
    alone <- run_section_chunk(places = all_places[id])
    expect_match(alone, section_strings$intro, fixed = TRUE, info = id)
    lines <- strsplit(alone, "\n", fixed = TRUE)[[1L]]
    expect_length(grep("^[*] ", lines), 1L)
    expect_false(is.na(section_block(alone, name_of(id))), info = id)
    part <- names(parts)[vapply(parts, \(ids) id %in% ids, logical(1))]
    expect_identical(grep("^### ", lines, value = TRUE), headings[[part]],
                     info = id)
  }
  # A report that uses none has no section.
  expect_identical(run_section_chunk(places = list()), "")
})

test_that("the section refuses what it cannot print", {
  # A setup that hands nothing over: the section would leave without a word.
  expect_error(run_section_chunk(places = NULL),
               class = "neoipcr_source_places_missing")
  expect_error(run_section_chunk(places = list("tbl-antibiotic-utilization")),
               class = "neoipcr_source_places_missing")
  expect_error(run_section_chunk(places = "nhsn"),
               class = "neoipcr_source_places_missing")
  # A source that no part of the section holds.
  expect_error(run_section_chunk(places = c(all_places, list(bacdive = "tbl-x"))),
               "bacdive", class = "neoipcr_source_not_in_section")
  # One that the directory does not carry.
  dir <- withr::local_tempdir()
  dir.create(file.path(dir, "report"))
  dir.create(file.path(dir, "common"))
  yaml::write_yaml(
    list(sources = unname(sources_directory[names(sources_directory) != "nhsn"])),
    file.path(dir, "common", "_sources.yaml"))
  expect_error(run_section_chunk(from = file.path(dir, "report")), "nhsn",
               class = "neoipcr_source_not_in_directory")
})

test_that("only an edition that prints translated names of infectious agents says whose they are", {
  # The note's resource carries a {licence} placeholder; the section's chunk
  # fills it with the licence designation linked to the licence text, so the
  # translatable string holds no markdown. The expectation composes the same
  # fill the chunk performs.
  licence_link <- "[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)"
  expect_no_match(section_strings$translationCatalogue, licence_link, fixed = TRUE)
  note <- gsub("{licence}", licence_link, section_strings$translationCatalogue,
               fixed = TRUE)
  # It closes the part on the infectious agents.
  expect_match(run_section_chunk(language = "de", translated = "infectious_agents"),
               paste0(note, "\n\n### ", section_strings$antibioticSources),
               fixed = TRUE)
  expect_no_match(run_section_chunk(language = "de", translated = "antibiotic_groups"),
                  note, fixed = TRUE)
  # An edition that prints no translated name reads as the English one does.
  for (places in c(list(all_places), lapply(names(all_places), \(id) all_places[id]))) {
    expect_identical(run_section_chunk(language = "de", places = places),
                     run_section_chunk(places = places),
                     info = paste(names(places), collapse = " "))
  }
  expect_no_match(run_section_chunk(), note, fixed = TRUE)
})

test_that("the World Bank's entry speaks of a translation where one prints", {
  note <- section_strings$incomeGroupsTranslated
  expect_match(note, "the translation is not the World Bank's", fixed = TRUE)
  # A language whose catalogue does not translate the names prints them in English.
  expect_no_match(run_section_chunk(), note, fixed = TRUE)
  expect_no_match(run_section_chunk(language = "de"), note, fixed = TRUE)
  section <- run_section_chunk(language = "de", strings = \(strings) {
    strings$worldBankClassNames$high_income <- "Hohes Einkommen"
    strings
  })
  expect_match(section_block(section, sources_directory$world_bank$name), note,
               fixed = TRUE)
})

test_that("the entry of the ATC/DDD index speaks of a translation where a group's name is one", {
  note <- section_strings$antibioticGroupsTranslated
  expect_match(note, "the translation is not the WHO Collaborating Centre's",
               fixed = TRUE)
  atc <- sources_directory$atc
  section <- section_block(
    run_section_chunk(language = "de", translated = "antibiotic_groups"), atc$name)
  # It stands beneath the terms, of whose material the names are none.
  expect_match(section, paste0(section_strings$remarks$atc, "\n  - ", note), fixed = TRUE)
  expect_no_match(run_section_chunk(), note, fixed = TRUE)
  expect_no_match(run_section_chunk(language = "de", translated = "infectious_agents"),
                  note, fixed = TRUE)
  # The names of substances are no part of the index, and a group without a
  # translation, or without a name in an older dataset, prints none.
  source(report_path("common", "list-names.R"), local = TRUE)
  names <- list(antibiotics = c(J01DH = "Carbapeneme", J01DH02 = "Meropenem-Trihydrat"))
  prints <- function(codes) antibiotic_names_translated(
    data.frame(row_id = codes), names)
  told <- function(groups, substances) {
    c(antibiotic_groups = groups, antibiotics = substances)
  }
  expect_identical(prints(c("J01CF", "J01DH", "J01DH02")), told(TRUE, TRUE))
  expect_identical(prints(c("J01CF", "J01DH02", NA)), told(FALSE, TRUE))
  expect_identical(prints(c("J01CF", "J01DH")), told(TRUE, FALSE))
  expect_identical(prints(character(0)), told(FALSE, FALSE))
  expect_identical(antibiotic_names_translated(NULL, names), told(FALSE, FALSE))
  expect_identical(
    antibiotic_names_translated(data.frame(row_id = "J01DH"), list()),
    told(FALSE, FALSE))
})

test_that("the AWaRe entry has WHO's statement where the report prints the classification in a translation", {
  english <- yaml::read_yaml(
    report_path("translation-notice.yaml"))$translationNotice$whoDisclaimer
  # WHO's words, which no edit may change.
  expect_identical(english, paste(
    "This translation was not created by the World Health Organization (WHO).",
    "WHO is not responsible for the content or accuracy of this translation. The",
    "original English edition shall be the binding and authentic edition."))
  german <- "Diese Übersetzung wurde nicht von der WHO erstellt."
  in_german <- function(strings) {
    strings$translationNotice$whoDisclaimer <- german
    strings
  }
  aware <- function(...) section_block(
    run_section_chunk(language = "de", ...), sources_directory$aware$name)
  only <- function(table) list(aware = table)
  use <- "tbl-antibiotic-utilization"
  risk <- "tbl-risk-density-rates"
  # The English words, and the report's language beneath them.
  expect_match(
    aware(places = only(use), translated = "antibiotics", strings = in_german),
    paste0("\n  - ", english, "\n  - ", german, "\n"), fixed = TRUE)
  # Once where the language has no translation of them.
  once <- aware(places = only(use), translated = "antibiotics")
  expect_length(gregexpr(english, once, fixed = TRUE)[[1L]], 1L)
  expect_match(once, english, fixed = TRUE)
  # The categories, too, in the table of risk factors or beneath the table of
  # antibiotic use, also where no substance in it has a translated name.
  spanish <- function(strings) {
    strings$watch <- "Precaución"
    in_german(strings)
  }
  for (table in c(risk, use)) {
    expect_match(aware(places = only(table), strings = spanish),
                 paste0("\n  - ", english, "\n  - ", german, "\n"), fixed = TRUE,
                 info = table)
  }
  # Nothing where the report prints the classification in English: a language that
  # keeps the categories' names, and a substance's name in a table that is not there.
  for (section in list(
    aware(places = only(risk), strings = in_german),
    aware(places = only(use), strings = in_german),
    aware(places = only(c(risk, use)), strings = in_german),
    aware(places = only(risk), translated = "antibiotics", strings = in_german),
    aware(places = only(use), translated = "antibiotic_groups", strings = in_german))) {
    expect_no_match(section, english, fixed = TRUE)
    expect_no_match(section, german, fixed = TRUE)
  }
})

# ── Where a report uses a source ─────────────────────────────────

# Rows of the engine's tables by their identity, and those of a dataset that
# neoipcr 0.0.0.9008 calculated by their path and their taxon.
engine_rows <- function(...) {
  ids <- c(NA, ...)
  data.frame(node_id = ids, group = ifelse(is.na(ids), "Total", "x"))
}
earlier_rows <- function(...) {
  paths <- c("", ...)
  data.frame(.ontology_path = paths, group = "x",
             taxon = ifelse(paths == "", "none", "genus"))
}

test_that("a row tells which source gives it its name", {
  rows <- engine_rows(
    "bacteria", "gram_reaction|positive", "bacteria~not_shown",
    "LPSN|genus/serratia", "LPSN|genus/serratia~n.o.s.",
    "LPSN|genus/serratia~not_shown", "MycoBank|56219", "ICTV|ICTV19990862",
    "NeoIPC|63")
  expect_identical(
    ia_row_sources(rows),
    c(NA, "neoipc_list", "neoipc_list", NA, "lpsn", "lpsn", NA, "mycobank",
      "ictv", NA))
  # The rows beneath a resistance category.
  rows <- cbind(abr = "3gcr", engine_rows("enterobacterales", "~not_shown"))
  expect_identical(ia_row_sources(rows), c(NA, "neoipc_list", NA))
  expect_false(ia_prints_names(rows))
  expect_true(ia_prints_names(engine_rows("bacteria", "MycoBank|56219")))
  expect_false(ia_prints_names(engine_rows("NeoIPC|63")))
  # NEOIPC-PERMANENT(dataset-format): see the marker at `ia_row_sources()`.
  rows <- earlier_rows("Bacteria", "Bacteria|Lactobacillales|Enterococcus",
                       "Eukaryota|Fungi|Candida", "Eukaryota|NA",
                       "Viruses|Riboviria", "3gcr|Enterococcus|~")
  expect_identical(
    ia_row_sources(rows),
    c(NA, "lpsn", "lpsn", "mycobank", NA, "ictv", "lpsn"))
  expect_true(ia_prints_names(rows))
  # One of its own: the rows as that release stored them.
  stored <- antibiotic_shape_reference_stored()
  expect_identical(
    ia_row_sources(stored$infectious_agent_detection_rate_per_agent_table),
    c(NA, rep("lpsn", 4L)))
})

test_that("a report uses a source where a table prints something of it", {
  places <- function(...) {
    given <- list(...)
    do.call(places_of_sources, utils::modifyList(
      list(agent_tables = list(), bsi_kinds = FALSE, risk_factors = character(0),
           antibiotic_use = FALSE, surgical_procedures = FALSE,
           income_groups = FALSE), given))
  }
  expect_length(places(), 0L)
  groups <- engine_rows("bacteria", "fungi")
  # The groups of the list, which follow ECDC's categories: no source of names.
  expect_identical(
    places(agent_tables = list("tbl-a" = groups, "tbl-b" = NULL, "tbl-c" = groups)),
    list(neoipc_list = c("tbl-a", "tbl-c"), ecdc = c("tbl-a", "tbl-c")))
  # Names, each from its own source: no fungus or virus prints, so neither of
  # their sources stands.
  bacteria <- engine_rows("LPSN|genus/serratia")
  expect_identical(
    places(agent_tables = list("tbl-a" = groups, "tbl-b" = bacteria)),
    list(neoipc_list = "tbl-a", ecdc = "tbl-a", lpsn = "tbl-b", lorn = "tbl-b"))
  # NEOIPC-PERMANENT(dataset-format): see the marker at `places_of_sources()`.
  expect_identical(
    places(agent_tables = list("tbl-a" = earlier_rows("Bacteria"),
                               "tbl-b" = bacteria)),
    list(lpsn = c("tbl-a", "tbl-b"), lorn = "tbl-b"))
  expect_identical(
    places(agent_tables = list("tbl-b" = engine_rows("MycoBank|56219"))),
    list(mycobank = "tbl-b"))
  expect_identical(
    places(agent_tables = list("tbl-b" = engine_rows("ICTV|ICTV19990862"))),
    list(ictv = "tbl-b"))
  expect_identical(places(bsi_kinds = TRUE),
                   list(nhsn = "tbl-incidence-density-rates"))
  # The AWaRe categories print in both tables of antibiotics, and the ATC groups
  # in one of them.
  expect_identical(places(risk_factors = c("cvc", "w")),
                   list(aware = "tbl-risk-density-rates"))
  expect_length(places(risk_factors = c("cvc", "ab")), 0L)
  expect_identical(
    places(risk_factors = "a", antibiotic_use = TRUE),
    list(aware = c("tbl-risk-density-rates", "tbl-antibiotic-utilization"),
         atc = "tbl-antibiotic-utilization"))
  expect_identical(places(surgical_procedures = TRUE, income_groups = TRUE),
                   list(ichi = "tbl-surgical-procedure-rates",
                        world_bank = "title-page"))
})

# ── The notes under the tables of infectious agents ──────────────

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

# The notes as a reader has to see them, by whether the table prints `names` and
# by the release that its datasets store alike, NULL where they store none.
expected_note <- function(names, version) {
  release <- paste0(
    "[", version, "](https://github.com/NeoIPC/Surveillance-Toolkit/releases/tag/",
    "infectious-agents-v", version, ")")
  if (names && is.null(version)) {
    paste("The infectious agents' names and groups come from the NeoIPC list of",
          "infectious agents; the sources of the names and their terms are listed",
          "under Sources and Attributions.")
  } else if (names) {
    paste("The infectious agents' names and groups come from release", release,
          "of the NeoIPC list of infectious agents, which defines the groups; the",
          "sources of the names and their terms are listed under Sources and",
          "Attributions.")
  } else if (is.null(version)) {
    paste("The groups come from the NeoIPC list of infectious agents, which",
          "defines them and names its sources.")
  } else {
    paste("The groups come from release", release, "of the NeoIPC list of",
          "infectious agents, which defines them and names its sources.")
  }
}
# One test per table, so a missing note fails its own table's test alone.
# Every case stores a release in its dataset's metadata, and every case
# expects the note naming it: a table chunk that stopped handing its
# dataset's metadata to the shared helper would print the sentence naming
# the list alone and fail here, which no plain-note expectation could see.
# The Partner cases name the reference's metadata NULL, the state where no
# comparison was merged and the department's own release stands.
stores_release <- list(infectious_agent_tables = list(version = "9.9.9-release-test"))
note_cases <- list(
  list(report = "Reference-Report", ci = "all", names = FALSE,
       slot = "infectious_agent_detection_rate_per_agent_table",
       label = "tbl-agent-per-infection-rate",
       fixture = fixture_agent_per_infection_typed()),
  list(report = "Partner-Report", ci = "all", names = FALSE,
       slot = "infectious_agent_detection_rate_per_agent_table",
       label = "tbl-agent-per-infection-rate",
       fixture = fixture_agent_per_infection_typed_own()),
  list(report = "Reference-Report", ci = "none", names = TRUE,
       slot = "infectious_agent_resistance_rate_table",
       label = "tbl-organism-resistance-rate",
       fixture = fixture_resistance_ref()),
  list(report = "Partner-Report", ci = "all", names = TRUE,
       slot = "infectious_agent_resistance_rate_table",
       label = "tbl-organism-resistance-rate",
       fixture = fixture_resistance_own()),
  list(report = "Reference-Report", ci = "all", names = FALSE,
       slot = "abr_infection_rate_table",
       label = "tbl-abr-infection-rate",
       fixture = abr_with_quartile_cis(fixture_abr_infection_rate_groups())),
  list(report = "Partner-Report", ci = "all", names = TRUE,
       slot = "abr_infection_rate_table",
       label = "tbl-abr-infection-rate",
       fixture = fixture_abr_own()))
for (case in note_cases) {
  test_that(paste0("the shared source note stands under the ", case$report,
                   " ", case$label), {
    partner <- case$report == "Partner-Report"
    data <- stats::setNames(list(case$fixture), case$slot)
    data$metadata <- if (partner) list(own = stores_release, ref = NULL) else
      stores_release
    tbl <- render_case(case$report, case$ci,
                       if (partner) "benchmark_data" else "reference_data",
                       data, label = case$label)
    expect_identical(
      intersect(c(expected_note(TRUE, "9.9.9-release-test"),
                  expected_note(FALSE, "9.9.9-release-test")),
                source_note_texts(tbl)),
      expected_note(case$names, "9.9.9-release-test"))
  })
}

# The note naming the release of the list: the version comes from the stored
# dataset's metadata (the engine's `metadata$infectious_agent_tables$version`)
# and never from a literal. The cases: one dataset stores a release; a dataset
# stores none; two datasets store the same one; two datasets name different ones;
# one of a pair stores no release, where the reader cannot tell which release the
# tables follow and the plain sentence stands; and a report without a comparison
# at all, whose own dataset names the one release its tables follow.
other_release <- list(infectious_agent_tables = list(version = "8.8.8-release-test"))
release_cases <- list(
  list(name = "names the release a dataset stores",
       metadata = list(stores_release), version = "9.9.9-release-test"),
  list(name = "stays the plain sentence where the dataset stores no release",
       metadata = list(list()), version = NULL),
  list(name = "names the release both its datasets store alike",
       metadata = list(stores_release, stores_release),
       version = "9.9.9-release-test"),
  list(name = "stays the plain sentence where its datasets name two different releases",
       metadata = list(stores_release, other_release), version = NULL),
  list(name = "stays the plain sentence where one of its datasets stores no release",
       metadata = list(stores_release, list()), version = NULL),
  list(name = "names the release its own dataset stores where no reference was merged",
       metadata = list(stores_release, NULL), version = "9.9.9-release-test"))
for (case in release_cases) {
  test_that(paste0("the shared source note ", case$name), {
    before <- ls(globalenv())
    on.exit({
      added <- setdiff(ls(globalenv()), before)
      if (length(added) > 0L) rm(list = added, envir = globalenv())
    })
    install_render_setup("Reference-Report", "none")
    expect_identical(stored_infectious_agents_release(case$metadata),
                     case$version)
    for (names in c(TRUE, FALSE)) {
      rows <- engine_rows(if (names) "LPSN|genus/serratia" else "bacteria")
      tbl <- add_infectious_agents_source_note(gt::gt(data.frame(x = 1)),
                                               case$metadata, rows)
      expect_identical(source_note_texts(tbl), expected_note(names, case$version))
    }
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
