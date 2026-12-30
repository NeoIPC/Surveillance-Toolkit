# A review copy of the Reference Report goes to a circle of readers before the
# report is published. It says so in the head of every page of the PDF, once at
# the top of the text, and in its title, and it gives neither a licence, which
# would allow everybody to pass it on, nor a citation. A report that is none
# prints what it printed without the switch.

review_note <- "The final report covers *all* of 2026_27."

knit_review_copy <- function(to = "html", dataset = fixture_reference_dataset(),
                             preset = NULL, params = list()) {
  knitted <- knit_reference_report(
    dataset, preset = preset, to = to,
    params = utils::modifyList(
      list(citationTitle = "Reference Report", reviewCopy = TRUE,
           reviewCopyNote = review_note), params))
  expect_null(knitted$message)
  knitted$text
}

count_of <- function(text, what) {
  lengths(regmatches(text, gregexpr(what, text, fixed = TRUE)))
}

mark_pattern <- paste0(
  "Review copy of [0-9]{1,2} [A-Z][a-z]+ 20[0-9]{2}\\. Preliminary figures\\. ",
  "Not for distribution or citation\\.")

test_that("a review copy says so once at the top of the text, with its note, and in its title", {
  text <- knit_review_copy(params = list(reviewCopyDate = "2027-01-04"))
  mark <- regmatches(text, gregexpr(mark_pattern, text))[[1L]]
  expect_length(mark, 1L)
  expect_match(mark, "Review copy of 4 January 2027.", fixed = TRUE)
  # The note's characters stand for themselves, under the mark and above the header.
  note <- regexpr("The final report covers \\*all\\* of 2026\\_27.", text,
                  fixed = TRUE)
  expect_gt(note, regexpr(mark_pattern, text))
  expect_lt(note, regexpr("\nCreated:\n", text, fixed = TRUE))
  expect_match(text, "\ntitle: Reference Report (Review Copy)\n", fixed = TRUE)
  expect_no_match(text, "\\ohead", fixed = TRUE)
})

test_that("a render by itself names the day in UTC, wherever the computer stands", {
  # At any moment, the day differs from that in UTC in one of these two zones.
  for (zone in c("Pacific/Kiritimati", "Etc/GMT+12")) {
    withr::local_timezone(zone)
    before <- lubridate::now("UTC")
    mark <- regmatches(text <- knit_review_copy(), regexpr(mark_pattern, text))
    # The day can change while the report is knitted.
    days <- vapply(c(before, lubridate::now("UTC")), function(instant) {
      day <- as.POSIXlt(instant, tz = "UTC")
      paste(day$mday, month.name[day$mon + 1L], day$year + 1900L)
    }, character(1))
    expect_true(any(startsWith(mark, paste0("Review copy of ", days, "."))),
                label = paste(mark, "in", zone))
  }
})

test_that("the PDF of a review copy keeps a backtick of the note, which its font would change", {
  note <- "See \"Methods\" and `d`."
  expect_match(knit_review_copy(params = list(reviewCopyNote = note)),
               "See \"Methods\" and \\`d\\`.", fixed = TRUE)
  expect_match(knit_review_copy(to = "latex", params = list(reviewCopyNote = note)),
               paste0("See \"Methods\" and `\\textasciigrave{}`{=latex}d",
                      "`\\textasciigrave{}`{=latex}."), fixed = TRUE)
})

test_that("the PDF of a review copy keeps apart the signs of the note that its font would join", {
  note <- "One, two,,, <three> <<four>>."
  expect_match(knit_review_copy(params = list(reviewCopyNote = note)),
               "One\\, two\\,\\,\\, \\<three\\> \\<\\<four\\>\\>.", fixed = TRUE)
  apart <- "`\\kern0pt`{=latex}"
  expect_match(knit_review_copy(to = "latex", params = list(reviewCopyNote = note)),
               paste0("One\\, two\\,", apart, "\\,", apart, "\\, \\<three\\> \\<",
                      apart, "\\<four\\>", apart, "\\>."), fixed = TRUE)
})

test_that("the PDF of a review copy repeats the mark in the page head and states no licence", {
  text <- knit_review_copy(to = "latex")
  expect_length(regmatches(text, gregexpr(mark_pattern, text))[[1L]], 2L)
  expect_match(text, paste0("\\\\ohead\\*\\{[^\n]* ", mark_pattern, "\\}\\}\n"))
  rights <- regmatches(text, regexpr("\\\\hypersetup\\{pdfcopyright=[^\n]*",
                                     text))
  expect_length(rights, 1L)
  expect_match(rights, "not for distribution or citation", fixed = TRUE)
  expect_no_match(rights, "CC BY", fixed = TRUE)
  # What replaces the rights statement of the preamble stands behind it.
  preamble <- yaml::read_yaml(report_path("Reference-Report", "_quarto.yml"))
  expect_equal(count_of(preamble$format$pdf[["include-in-header"]]$text,
                        "pdfcopyright="), 1L)
})

test_that("a review copy leaves out the licence and the citation, and keeps the rest", {
  text <- knit_review_copy(params = list(citationDoi = "10.1234/neoipc.2026"))
  for (left_out in c("\nLicence:\n", "\nCite as:\n", "10.1234/neoipc.2026")) {
    expect_no_match(text, left_out, fixed = TRUE)
  }
  for (kept in c("\nCopyright holder:\n", "Third-party content is reproduced",
                 "the Commission is not responsible")) {
    expect_equal(count_of(text, kept), 1L, label = kept)
  }
})

test_that("the review copy of a class or range names it in its title", {
  text <- knit_review_copy(dataset = fixture_class_edition(),
                           preset = "class-range-edition")
  expect_match(text, "\ntitle: 'Reference Report: [^\n]*[0-9][^\n]* \\(Review Copy\\)'\n")
})

test_that("a review copy without a citation's title takes that of the report", {
  # As the reporting service makes a report, which hands in no title.
  own_title <- yaml::read_yaml(
    report_path("Reference-Report", "_quarto-en.yml"))$title
  untitled <- list(citationTitle = NULL)
  expect_match(knit_review_copy(params = untitled),
               paste0("\ntitle: ", own_title, " (Review Copy)\n"), fixed = TRUE)
  text <- knit_review_copy(dataset = fixture_class_edition(),
                           preset = "class-range-edition", params = untitled)
  expect_match(text, paste0("\ntitle: '", own_title,
                            ": [^\n]*[0-9][^\n]* \\(Review Copy\\)'\n"))
})

test_that("a review copy in another language without a citation's title takes that of its language", {
  # The localization pipeline writes the profile, so the checkout may have none.
  reports <- localized_reports(list(antibiotics = character(0)))
  write_lf("title: Referenzbericht der Probe",
           file.path(reports, "Reference-Report", "_quarto-de.yml"))
  knitted <- knit_reference_report(
    fixture_reference_dataset(), params = list(reviewCopy = TRUE),
    language = "de", reports = reports)
  expect_null(knitted$message)
  expect_match(knitted$text, "\ntitle: Referenzbericht der Probe (Review Copy)\n",
               fixed = TRUE)
})

test_that("a report that is no review copy has no trace of one", {
  knitted <- knit_reference_report(
    fixture_reference_dataset(), to = "latex",
    params = list(citationTitle = "Reference Report",
                  reviewCopyNote = review_note))
  expect_null(knitted$message)
  for (trace in c("Review copy", "Review Copy", "The final report covers",
                  "\\ohead", "pdfcopyright")) {
    expect_no_match(knitted$text, trace, fixed = TRUE)
  }
  expect_match(knitted$text, "\nLicence:\n", fixed = TRUE)
  expect_match(knitted$text, "\nCite as:\n", fixed = TRUE)
})
