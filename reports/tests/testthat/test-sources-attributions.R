# The closing "Sources and Attributions" section, driven the way the render
# runs its chunk: the shared chunk file purl'd and evaluated over the report
# directory with the string layer the harness installs, its `cat` output
# captured. The loop over the sources reads the same YAML parser's answer to
# the same file the section reads, while the LPSN and ECDC expectations pin
# what those sources' own pages say, so they fail if an entry drifts from the
# source. The tests cover both reports the section stands in, every source's
# name and terms, the translation-catalogue note's gate, the PDF rights
# statement against the page-1 sentence, and a source the section names that
# the directory does not carry: that must fail the render, because the section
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
# follow, up to the next bullet — so a field is asserted on the entry it names,
# not merely somewhere in the section, where another entry's equal licence or
# the translation note could stand in for it. NA when the name's bullet is
# missing or doubled.
section_block <- function(section, name) {
  lines <- strsplit(section, "\n", fixed = TRUE)[[1]]
  starts <- which(startsWith(lines, "* ") & grepl(name, lines, fixed = TRUE))
  if (length(starts) != 1L) return(NA_character_)
  later <- starts[starts > starts[1L]]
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
  note <- yaml::read_yaml(common_yaml_path)$
    sourcesAttributions$translationCatalogue
  expect_false(grepl(note, section_en, fixed = TRUE),
               label = "the English section carries no translation-catalogue note")
  expect_true(grepl(note, section_de, fixed = TRUE),
              label = "a non-English edition prints the translation-catalogue note")
})

test_that("a source the section names that the directory does not carry fails the render", {
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup("Reference-Report", "none")
  dir <- tempfile("sources-attribution-fixture-")
  stopifnot(dir.create(dir, recursive = TRUE),
            dir.create(file.path(dir, "report")), dir.create(file.path(dir, "common")))
  src <- yaml::read_yaml(sources_yaml_path)
  src$sources <- Filter(function(s) !identical(s$id, "nhsn"), src$sources)
  yaml::write_yaml(src, file.path(dir, "common", "_sources.yaml"))
  chunk <- knitr::purl(report_path("common", "_sources_attributions.Rmd"),
                       quiet = TRUE, output = tempfile(fileext = ".R"))
  old <- setwd(file.path(dir, "report"))
  on.exit(setwd(old), add = TRUE)
  expect_error(eval(parse(chunk), envir = globalenv()), "nhsn")
})

test_that("both reports put the page-1 licence sentence into the PDF metadata", {
  expected <- yaml::read_yaml(common_yaml_path)$headerList$licenceText
  for (report in c("Reference-Report", "Partner-Report")) {
    cfg <- yaml::read_yaml(report_path(report, "_quarto.yml"))
    header_text <- cfg$format$pdf$`include-in-header`$text
    hit <- regmatches(header_text, regexpr("pdfcopyright=\\{.*\\}\\}", header_text))
    expect_length(hit, 1L)
    sentence <- sub("^pdfcopyright=\\{", "", sub("\\}\\}$", "", hit))
    expect_identical(
      gsub("\\{,\\}", ",", sentence, fixed = FALSE),
      expected,
      info = paste0(report, ": the PDF rights statement and the page-1 licence sentence are one sentence")
    )
  }
})
