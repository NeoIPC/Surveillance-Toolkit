# What a translated report says of its translation: which of the notice's
# sentences print for how a language's texts were made, and where they stand in
# each report. An English report says nothing of it.
#
#   Rscript reports/tests/run-report-tests.R

settings_path <- normalizePath(report_path("common", "_translations.yaml"))
notice_strings <- yaml::read_yaml(report_path("translation-notice.yaml"))
corrections_url <- yaml::read_yaml(settings_path)$corrections_url

# The functions as a report has them.
notice_functions <- function() {
  env <- new.env(parent = globalenv())
  source(report_path("common", "helpers.R"), local = env)
  source(report_path("common", "translation-notice.R"), local = env)
  env
}

# A file of settings with these entries for the languages.
settings_with <- function(..., envir = parent.frame()) {
  path <- withr::local_tempfile(fileext = ".yaml", .local_envir = envir)
  yaml::write_yaml(
    list(corrections_url = "https://example.org/a_b/", languages = list(...)), path)
  path
}

test_that("every language that a report comes in says how its texts were made", {
  env <- notice_functions()
  reports <- list.files(report_path(), "^[A-Za-z-]+[.][a-z]{2}[.]qmd$",
                        recursive = TRUE)
  reports <- reports[basename(dirname(reports)) ==
                       sub("[.].*$", "", basename(reports))]
  expect_gt(length(reports), 5L)
  for (report in reports) {
    language <- sub("^.*[.]([a-z]{2})[.]qmd$", "\\1", report)
    setting <- env$translation_setting(language, dirname(report), settings_path)
    expect_match(setting$url, "^https://", info = report)
  }
  expect_null(env$translation_setting("en", "Partner-Report", settings_path))
})

test_that("a report's own entry goes before its language's, and an incomplete one ends the render", {
  env <- notice_functions()
  path <- settings_with(
    de = list(method = "mixed", reviewed = FALSE, reports = list(
      "Partner-Certificate" = list(reviewed = TRUE))),
    it = list(method = "machine"), nl = list(method = "robot", reviewed = FALSE))
  expect_identical(
    env$translation_setting("de", "Partner-Report", path),
    list(method = "mixed", reviewed = FALSE, url = "https://example.org/a_b/"))
  expect_identical(
    env$translation_setting("de", "Partner-Certificate", path),
    list(method = "mixed", reviewed = TRUE, url = "https://example.org/a_b/"))
  for (language in c("it", "nl", "fr")) {
    expect_error(env$translation_setting(language, "Partner-Report", path),
                 class = "neoipc_translation_setting")
  }
})

test_that("the notice has the sentences for how the texts were made and what is reviewed", {
  env <- notice_functions()
  agreed <- c(
    machine_FALSE = paste(
      "This edition was translated from the English original by artificial",
      "intelligence (machine translation), and no expert has reviewed it yet."),
    machine_TRUE = paste(
      "This edition was translated from the English original by artificial",
      "intelligence (machine translation). An expert has reviewed the whole text."),
    human_FALSE = paste(
      "This edition was translated from the English original by human translators,",
      "and no expert has reviewed it yet."),
    human_TRUE = paste(
      "This edition was translated from the English original by human translators.",
      "An expert has reviewed the whole text."),
    mixed_FALSE = paste(
      "This edition was translated from the English original partly by human",
      "translators and partly by artificial intelligence (machine translation),",
      "and no expert has reviewed it yet."),
    mixed_TRUE = paste(
      "This edition was translated from the English original partly by human",
      "translators and partly by artificial intelligence (machine translation).",
      "An expert has reviewed the whole text."))
  short <- c(machine = "Unofficial translation by artificial intelligence.",
             human = "Unofficial translation.",
             mixed = "Unofficial translation, partly by artificial intelligence.")
  for (method in names(short)) for (reviewed in c(FALSE, TRUE)) {
    path <- settings_with(de = list(method = method, reviewed = reviewed))
    notice <- env$translation_notice(notice_strings, "de", "Partner-Report", path)
    expect_identical(notice$long, paste(
      "Unofficial translation.", agreed[[paste0(method, "_", reviewed)]],
      "Only the English edition is authoritative; where the two differ, the",
      "English edition applies. Corrections and suggestions are welcome at",
      "https://example.org/a_b/."))
    expect_identical(notice$short, paste(
      short[[method]], "The English edition is authoritative. Corrections:",
      "https://example.org/a_b/"))
  }
  expect_null(env$translation_notice(notice_strings, "en", "Partner-Report", path))
  # The address is a link, and nothing else in the text is Markdown.
  expect_match(env$translation_notice_markdown(notice),
               "welcome at <https://example.org/a_b/>\\.$")
  notice$long <- "Eine *halbe* Zeile: https://example.org/a_b/"
  expect_identical(env$translation_notice_markdown(notice),
                   "Eine \\*halbe\\* Zeile\\: <https://example.org/a_b/>")
})

test_that("the document's properties name the notice behind the report's own subject and title", {
  env <- notice_functions()
  hooks <- knitr::knit_hooks$get()
  withr::defer(knitr::knit_hooks$restore(hooks))
  path <- settings_with(uk = list(method = "machine", reviewed = FALSE))
  strings <- notice_strings
  strings$translationNotice$short$machine <- "Переклад \u2013 {url}"
  notice <- env$translation_notice(strings, "uk", "Validation-Report", path)
  front_matter <- function(text) yaml::yaml.load(strsplit(text, "---\n")[[1L]][[2L]])
  # In the properties of a PDF, a dash stands as it is, not as two hyphens, and the
  # braces keep a comma from ending the entry.
  subjects <- c(
    html = "Стан даних. Переклад \u2013 https://example.org/a_b/",
    latex = paste0("`{`{=latex}Стан даних. Переклад `\u2013`{=latex} ",
                   "https://example.org/a_b/`}`{=latex}"))
  for (format in names(subjects)) {
    knitr::knit_hooks$set(document = function(text) env$with_front_matter(
      text, list(title = "Звіт")))
    env$declare_translation_notice(notice, subject = "Стан даних",
                                   latex = format == "latex")
    matter <- front_matter(knitr::knit_hooks$get("document")("Text"))
    expect_identical(matter$title, "Звіт")
    # The backslashes are Markdown's escapes.
    expect_identical(gsub("\\", "", matter$subject, fixed = TRUE),
                     subjects[[format]])
    expect_true(matter$`translation-notice`)
  }
  # An English report's document stays as it is.
  knitr::knit_hooks$restore(hooks)
  env$declare_translation_notice(NULL)
  expect_identical(knitr::knit_hooks$get("document")("Text"), "Text")
})

# A knitted report in its front matter, which the notice declares, and the lines
# beneath it. The entries stand once, and not in a text that the report includes.
report_parts <- function(report) {
  parts <- strsplit(report$text, "---\n", fixed = TRUE)[[1L]]
  expect_identical(parts[[1L]], "")
  body <- paste(parts[-(1:2)], collapse = "---\n")
  expect_no_match(body, "translation-notice:", fixed = TRUE)
  list(front_matter = yaml::yaml.load(parts[[2L]]),
       lines = Filter(nzchar, visible_lines(list(text = body))))
}

# The paragraphs that hold a form of the notice, of which there is one.
notice_lines <- function(lines) {
  grep("Unofficial translation", lines, fixed = TRUE, value = TRUE)
}
expect_long_form_once <- function(lines) {
  notice <- notice_lines(lines)
  expect_length(notice, 1L)
  expect_match(notice, "and no expert has reviewed it yet", fixed = TRUE)
  expect_match(notice, paste0("<", corrections_url, ">"), fixed = TRUE)
}

test_that("the Reference Report has the notice in its imprint, and none in English", {
  reports <- localized_reports(list(antibiotics = character(0)))
  dataset <- withheld_base("bsi")$ref
  knit <- function(...) knit_reference_report(dataset, reports = reports, ...)
  for (to in c("html", "latex")) {
    page <- knit(language = "de", to = to)
    expect_null(page$message)
    parts <- report_parts(page)
    expect_true(parts$front_matter$`translation-notice`)
    expect_long_form_once(parts$lines)
    # Behind the copyright holder and before the note on the content of others.
    at <- match(notice_lines(parts$lines), parts$lines)
    expect_gt(at, grep("The NeoIPC Surveillance Network at Charit",
                       parts$lines)[[1L]])
    expect_lt(at, grep("Third-party content is reproduced", parts$lines)[[1L]])
    english <- knit(to = to)
    expect_null(english$message)
    expect_no_match(english$text, "Unofficial translation|translation-notice")
  }
})

test_that("the Partner Report ends with the notice, and has none in English", {
  reports <- localized_reports(list(antibiotics = character(0)))
  knit <- function(...) knit_partner_report(
    withheld_base()$benchmark, reports = reports, ...)
  page <- knit(language = "de")
  expect_null(page$message)
  lines <- report_parts(page)$lines
  expect_long_form_once(lines)
  # Beneath a line that sets it off.
  expect_identical(utils::tail(lines, 2L), c("* * *", notice_lines(lines)))
  expect_no_match(knit()$text, "Unofficial translation|translation-notice")
})

# The calls of a report's file, in the order in which the render makes them. The
# options of a chunk that need what the render has are no matter here.
calls_of <- function(report, file) {
  withr::local_options(show.error.messages = FALSE)
  code <- withr::local_tempfile(fileext = ".R")
  knitr::purl(report_path(report, file), output = code, quiet = TRUE)
  as.list(parse(code, keep.source = FALSE, encoding = "UTF-8"))
}
names_any <- function(call, names) any(names %in% all.names(call))

# Three of the reports read DHIS2 and cannot be knitted here, so these are the
# calls of each report's own files that make its notice, declare it, and print it.
test_that("every report declares the notice under its own name, and three of them end with it", {
  reports <- dirname(list.files(report_path(), "^_setup[.]qmd$", recursive = TRUE))
  ending <- c("Partner-Report", "Patient-Data-Report", "Validation-Report")
  expect_setequal(reports, c(ending, "Partner-Certificate", "Reference-Report"))
  hooks <- knitr::knit_hooks$get()
  withr::defer(knitr::knit_hooks$restore(hooks))
  for (report in reports) {
    knitr::knit_hooks$restore(hooks)
    setup <- Filter(
      function(call) names_any(call, c("translation_notice",
                                       "declare_translation_notice")),
      calls_of(report, "_setup.qmd"))
    content <- calls_of(report, "_content.qmd")
    prints <- vapply(content, names_any, logical(1), "print_translation_notice")
    env <- notice_functions()
    env$sR <- notice_strings
    env$language <- "de"
    env$localeObj <- list(language = "de")
    made_for <- character(0)
    make <- env$translation_notice
    env$translation_notice <- function(sR, language, report) {
      made_for <<- c(made_for, report)
      make(sR, language, report, settings_path)
    }
    withr::with_dir(report_path(report), for (call in setup) eval(call, env))
    expect_identical(made_for, report)
    knitted <- list(text = knitr::knit_hooks$get("document")("Text"))
    matter <- report_parts(knitted)$front_matter
    expect_match(matter$subject, "Unofficial translation", fixed = TRUE,
                 info = report)
    expect_true(matter$`translation-notice`, info = report)
    if (!report %in% ending) {
      expect_false(any(prints), info = report)
      next
    }
    # Nothing of the report stands behind it, neither a call nor a text, and its
    # chunk prints it as text and not as the output of code.
    expect_identical(which(prints), length(content), info = report)
    lines <- Filter(nzchar, readLines(report_path(report, "_content.qmd"),
                                      encoding = "UTF-8"))
    expect_identical(
      utils::tail(lines, 3L),
      c("#| output: asis", "print_translation_notice(report_translation)", "```"),
      info = report)
    printed <- utils::capture.output(eval(content[[length(content)]], env))
    expect_long_form_once(printed)
  }
})
