# The report of a class or range names it in its title: the reports of an edition
# set lie beside one another, and their covers and files would else read alike.
# The title stands in the knitted front matter, which Quarto prefers to that of
# the report's profile.

source(report_path("common", "helpers.R"), local = TRUE)

front_matter <- function(text) {
  lines <- strsplit(text, "\n", fixed = TRUE)[[1L]]
  if (!identical(lines[[1L]], "---")) return(NULL)
  yaml::yaml.load(paste(lines[seq(2L, which(lines == "---")[[2L]] - 1L)],
                        collapse = "\n"))
}

test_that("a document takes its title whole, and keeps its text and settings", {
  title <- "Report: \"24\u201327 wk\" # of 100%"
  text <- c("---", "params:", "  a: 1", "---", "", "Text", "---", "end")
  titled <- with_document_title(text, title, latex = FALSE)
  expect_identical(front_matter(titled),
                   list(title = title, params = list(a = 1L)))
  expect_true(endsWith(titled, "\n---\n\nText\n---\nend"))
  bare <- with_document_title("Text", title, latex = FALSE)
  expect_identical(front_matter(bare), list(title = title))
  expect_true(endsWith(bare, "\n---\n\nText"))
})

test_that("a PDF's own title has a dash where Pandoc would write two hyphens", {
  matter <- front_matter(
    with_document_title("Text", "Report: 24\u201327 wk", latex = TRUE))
  expect_identical(matter[["title"]], "Report: 24\u201327 wk")
  expect_identical(matter[["title-meta"]],
                   "Report: 24`\u2013`{=latex}27 wk")
})

test_that("a range open on one side has its sign on a PDF's cover in the font of
           the text, since that of the title has none", {
  for (sign in c("\u2264", "\u2265")) {
    title <- paste("Report:", sign, "1500 g")
    matter <- front_matter(with_document_title("Text", title, latex = TRUE))
    expect_identical(
      matter[["title"]],
      paste0("Report: `{\\rmfamily ", sign, "}`{=latex} 1500 g"))
    expect_identical(matter[["title-meta"]], title)
    expect_identical(
      front_matter(with_document_title("Text", title, latex = FALSE)),
      list(title = title))
  }
})

test_that("the report of a class or range has the title of its citation, and
           the overall report that of its profile", {
  citation <- list(citationTitle = "Reference Report",
                   citationEdition = "January 2027")
  class_report <- knit_reference_report(
    fixture_class_edition(), preset = "class-range-edition", params = citation)
  expect_null(class_report$message)
  title <- front_matter(class_report$text)[["title"]]
  expect_match(title, "^Reference Report: .*[0-9]")
  # Once, and not in front of each text that the report includes as well.
  expect_length(grep("^title: ", strsplit(class_report$text, "\n")[[1L]]), 1L)
  expect_match(class_report$text, paste0("*", title, "*"), fixed = TRUE)
  expect_no_match(title, "January 2027", fixed = TRUE)
  overall <- knit_reference_report(fixture_reference_dataset(),
                                   params = citation)
  expect_null(overall$message)
  expect_null(front_matter(overall$text))
})

test_that("the report of a class or range names it without a citation as well", {
  # As the reporting service makes it, which hands in no title.
  own_title <- yaml::read_yaml(
    report_path("Reference-Report", "_quarto-en.yml"))$title
  class_report <- knit_reference_report(fixture_class_edition(),
                                        preset = "class-range-edition")
  expect_null(class_report$message)
  title <- front_matter(class_report$text)[["title"]]
  expect_true(startsWith(title, paste0(own_title, ": ")))
  expect_match(title, "[0-9]")
  expect_no_match(class_report$text, paste0("*", title, "*"), fixed = TRUE)
  expect_no_match(class_report$text, "NeoIPC Surveillance Network\\. \\*")
  overall <- knit_reference_report(fixture_reference_dataset())
  expect_null(overall$message)
  expect_null(front_matter(overall$text))
})

test_that("a report takes its title from the profile of its language, or else from
           the English one", {
  dir <- withr::local_tempdir()
  profile <- function(language, title) {
    writeBin(charToRaw(enc2utf8(paste0("title: \"", title, "\"\n"))),
             file.path(dir, sprintf("_quarto-%s.yml", language)))
  }
  expect_error(profile_title("de", dir), class = "neoipc_report_profile_missing")
  profile("en", "Reference Report")
  expect_identical(profile_title("de", dir), "Reference Report")
  profile("de", "Referenzbericht f\u00fcr 2026")
  expect_identical(profile_title("de", dir), "Referenzbericht f\u00fcr 2026")
})
