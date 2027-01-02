# What a translated report says of its translation: which of the notice's
# sentences print for how a language's texts were made and who improved them, and
# where they stand in each report. An English report says nothing of it. The names
# here are invented.
#
#   Rscript reports/tests/run-report-tests.R

settings_path <- normalizePath(report_path("common", "_translations.yaml"))
# The list that the pipeline hands the reports one language of.
translators <- yaml::read_yaml(report_path("..", "translators.yaml"))$reports
notice_strings <- utils::modifyList(
  yaml::read_yaml(report_path("common.yaml")),
  yaml::read_yaml(report_path("translation-notice.yaml")))
corrections_url <- yaml::read_yaml(settings_path)$corrections_url

# The functions as a report has them.
notice_functions <- function() {
  env <- new.env(parent = globalenv())
  source(report_path("common", "helpers.R"), local = env)
  source(report_path("common", "translation-notice.R"), local = env)
  env
}

# A folder with the setting of one language and the pipeline's file on those who
# improved its translation: `contributors` is NULL where nobody did.
settings_with <- function(language, reviewed = FALSE, contributors = NULL,
                          envir = parent.frame()) {
  folder <- withr::local_tempdir(.local_envir = envir)
  yaml::write_yaml(
    list(corrections_url = "https://example.org/a_b/",
         languages = stats::setNames(list(list(reviewed = reviewed)), language)),
    file.path(folder, "_translations.yaml"))
  write_lf(translators_yaml(contributors),
           file.path(folder, paste0("translators.", language, ".yaml")))
  folder
}

test_that("every language that a report comes in says how its texts were made", {
  env <- notice_functions()
  reports <- list.files(report_path(), "^[A-Za-z-]+[.][a-z]{2}[.]qmd$",
                        recursive = TRUE)
  reports <- reports[basename(dirname(reports)) ==
                       sub("[.].*$", "", basename(reports))]
  languages <- unique(sub("^.*[.]([a-z]{2})[.]qmd$", "\\1", reports))
  expect_gt(length(languages), 5L)
  expect_setequal(names(translators), languages)
  for (language in languages) {
    entry <- translators[[language]]
    folder <- settings_with(language, contributors = if (entry$improved_by_people)
      as.character(unlist(entry$contributors)))
    file.copy(settings_path, folder, overwrite = TRUE)
    notice <- env$translation_notice(notice_strings, language, names = TRUE,
                                     dir = folder)
    expect_match(notice$url, "^https://", info = language)
    # The one sentence or the other, by what the list says of the language.
    expect_identical(
      grepl("corrections came from human contributors", notice$long, fixed = TRUE),
      entry$improved_by_people, info = language)
    expect_identical(
      grepl("translated from the English original by artificial", notice$long,
            fixed = TRUE),
      !entry$improved_by_people, info = language)
  }
  expect_null(env$translation_notice(notice_strings, "en", dir = folder))
})

test_that("a language without its setting or the pipeline's file ends the render", {
  env <- notice_functions()
  refusal <- function(language, folder) tryCatch(
    env$translation_setting(language, folder),
    neoipc_translation_setting = conditionMessage)
  folder <- settings_with("de")
  expect_match(refusal("fr", folder), "the language `fr`", fixed = TRUE)
  expect_match(refusal("de", settings_with("de", reviewed = "perhaps")),
               "`reviewed` is true or false", fixed = TRUE)
  file <- file.path(folder, "translators.de.yaml")
  write_lf("contributors: []", file)
  expect_match(refusal("de", folder), "translators.de.yaml", fixed = TRUE)
  unlink(file)
  expect_match(refusal("de", folder), "scripts/Invoke-Localization.ps1", fixed = TRUE)
})

test_that("the notice has the sentences for how the texts were made, who improved them, and what is reviewed", {
  env <- notice_functions()
  by_machine <- c(
    "FALSE" = paste(
      "This edition was translated from the English original by artificial",
      "intelligence (machine translation), and no expert has reviewed it yet."),
    "TRUE" = paste(
      "This edition was translated from the English original by artificial",
      "intelligence (machine translation). An expert has reviewed the whole text."))
  by_people <- paste(
    "The initial translation was made by artificial intelligence (machine",
    "translation). Improvements and corrections came from human contributors")
  review <- c("FALSE" = "No expert has reviewed the whole text yet.",
              "TRUE" = "An expert has reviewed the whole text.")
  # The notice as a reader has it, without the signs that keep it from being
  # Markdown.
  read <- function(notice) gsub("\\\\(.)", "\\1",
                                gsub("<(https[^>]*)>", "\\1", notice$long))
  long <- function(made) paste(
    "Unofficial translation.", made,
    "Only the English edition is authoritative; where the two differ, the",
    "English edition applies. Corrections and suggestions are welcome at",
    "https://example.org/a_b/.")
  short <- function(made) paste(
    made, "The English edition is authoritative. Corrections:",
    "https://example.org/a_b/")
  # Names as the notice joins them. Behind one that ends in a full stop, the
  # sentence has none of its own.
  joined <- list(
    "A Name." = "A Name",
    "Анна Приклад and B." = c("Анна Приклад", "B"),
    "A, B, and C." = c("A", "B", "C"),
    "Sam Doe Jr. and A." = c("Sam Doe Jr.", "A"),
    "A and Sam Doe Jr." = c("A", "Sam Doe Jr."))
  for (reviewed in c(FALSE, TRUE)) {
    key <- as.character(reviewed)
    of <- function(contributors, ...) env$translation_notice(
      notice_strings, "de", ..., dir = settings_with("de", reviewed, contributors))
    nobody <- of(NULL, names = TRUE)
    expect_identical(read(nobody), long(by_machine[[key]]))
    expect_identical(nobody$short,
                     short("Unofficial translation by artificial intelligence."))
    unnamed <- long(paste0(by_people, ". ", review[[key]]))
    expect_identical(read(of(character(0), names = TRUE)), unnamed)
    for (names in names(joined)) {
      named <- of(joined[[names]], names = TRUE)
      expect_identical(read(named),
                       long(paste0(by_people, ": ", names, " ", review[[key]])))
      # A report that does not ask for the names has none, and neither has the
      # description in the properties of any.
      expect_identical(read(of(joined[[names]])), unnamed)
      expect_identical(named$short, short(paste(
        "Unofficial translation by artificial intelligence, improved by human",
        "contributors.")))
    }
  }
  # The address is a link, and nothing else in the text is Markdown. What
  # Markdown's typography sets, such as an apostrophe, is the text's own in the
  # sentences, and stands as it is in a name, whatever signs the name has.
  strings <- notice_strings
  strings$translationNotice$made$improved_named <- "L'*aide* de {names}."
  with_signs <- env$translation_notice(
    strings, "de", names = TRUE,
    dir = settings_with("de", contributors = c("a_b* {url} $1", "D'Arc--Lee")))
  expect_match(with_signs$long, "welcome at <https://example.org/a_b/>\\.$")
  expect_match(
    with_signs$long,
    "L'\\*aide\\* de a\\_b\\* \\{url\\} \\$1 and D\\'Arc\\-\\-Lee. No expert",
    fixed = TRUE)
  # In a PDF, the font would make other signs of some of them.
  expect_identical(env$escape_markdown_literal("B \"o\" `,a,,b", latex = TRUE), paste0(
    "B `\\textquotedbl{}`{=latex}o`\\textquotedbl{}`{=latex} ",
    "`\\textasciigrave{}`{=latex}\\,a\\,`\\/`{=latex}\\,b"))
  # The words that join the names are the notice's own, which is in one language.
  strings$headerList$and <- " und "
  expect_match(env$translation_notice(
    strings, "de", names = TRUE,
    dir = settings_with("de", contributors = c("A", "B")))$long, "A and B.",
    fixed = TRUE)
})

# Pandoc and the reports' filter for quotation marks would set some of these signs
# as the typography of a text has them. ReportTranslationNotice.Tests.ps1 reads
# the same names in a PDF.
test_that("a name prints in HTML as its bearer writes it", {
  env <- notice_functions()
  names <- c(
    "Bo \"Bob\" O'Neil--Lee", "J. R. Smith...", "D'Arc-'t",
    "*a_b* [c] #1 $2 {names} \\x ~y^ `z`", "Анна Приклад",
    "Bo ,,Bob'' <<Lee>> ``Al`` !`a? ?`b!",
    "M.\u00AA \u0186b\u025B D\u00B4Arc Ann\u2011Lee Jo\u2013Ann\u2014Al",
    "Bo \u201CBob\u201D \u2018Al\u2019 \u201ELee\u201C \u00ABJo\u00BB \u2026 D\u2019Arc",
    "Bo \u2018\u2018Bob\u2019\u2019")
  notices <- vapply(names, function(name) env$translation_notice(
    notice_strings, "de", names = TRUE,
    dir = settings_with("de", contributors = name))$long, "")
  file <- withr::local_tempfile(fileext = ".md")
  write_lf(paste0(notices, "\n"), file)
  html <- pandoc_convert(file, "html", c(
    "--wrap=none", "--metadata", "lang=de",
    "--lua-filter", report_path("filters", "pandoc-quotes.lua")))
  withr::defer(unlink(html))
  printed <- xml2::xml_text(xml2::xml_find_all(
    xml2::read_html(html, encoding = "UTF-8"), "//p"))
  expect_length(printed, length(names))
  for (i in seq_along(names)) {
    stop <- if (endsWith(names[[i]], ".")) "" else "."
    expect_match(printed[[i]], paste0("from human contributors: ", names[[i]],
                                      stop, " No expert"), fixed = TRUE)
  }
})

test_that("the document's properties name the notice behind the report's own subject and title", {
  env <- notice_functions()
  hooks <- knitr::knit_hooks$get()
  withr::defer(knitr::knit_hooks$restore(hooks))
  strings <- notice_strings
  strings$translationNotice$short$machine <- "Переклад \u2013 {url}"
  notice <- env$translation_notice(strings, "uk", dir = settings_with("uk"))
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
expect_long_form_once <- function(lines, made) {
  notice <- notice_lines(lines)
  expect_length(notice, 1L)
  expect_match(notice, made, fixed = TRUE)
  expect_match(notice, paste0("<", corrections_url, ">"), fixed = TRUE)
}

# Two people, and how a report prints that they improved its translation, by name
# or not.
improved_by <- c("Name *A*", "Анна Приклад")
with_names <- "from human contributors\\: Name \\*A\\* and Анна Приклад. No expert"
without_names <- "from human contributors. No expert"

test_that("the Reference Report has the notice in its imprint, and none in English", {
  reports <- localized_reports(list(antibiotics = character(0)),
                               contributors = improved_by)
  dataset <- withheld_base("bsi")$ref
  knit <- function(...) knit_reference_report(dataset, reports = reports, ...)
  for (to in c("html", "latex")) {
    page <- knit(language = "de", to = to)
    expect_null(page$message)
    parts <- report_parts(page)
    expect_true(parts$front_matter$`translation-notice`)
    expect_match(parts$front_matter$subject, "improved by human contributors",
                 fixed = TRUE)
    expect_no_match(parts$front_matter$subject, "Name|Анна")
    expect_long_form_once(parts$lines, with_names)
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
  knit <- function(contributors, ...) knit_partner_report(
    withheld_base()$benchmark, reports = localized_reports(
      list(antibiotics = character(0)), contributors = contributors), ...)
  # As nobody has improved the translation, and as two people have.
  expected <- list("and no expert has reviewed it yet" = NULL)
  expected[[with_names]] <- improved_by
  for (made in c(names(expected), with_names)) {
    page <- knit(expected[[made]], language = "de")
    expect_null(page$message)
    parts <- report_parts(page)
    expect_no_match(parts$front_matter$subject, "Name|Анна")
    expect_long_form_once(parts$lines, made)
    # Beneath a line that sets it off.
    expect_identical(utils::tail(parts$lines, 2L),
                     c("* * *", notice_lines(parts$lines)))
  }
  expect_no_match(knit(improved_by)$text, "Unofficial translation|translation-notice")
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
test_that("every report declares the notice, three of them end with it, and two name people in it", {
  reports <- dirname(list.files(report_path(), "^_setup[.]qmd$", recursive = TRUE))
  ending <- c("Partner-Report", "Patient-Data-Report", "Validation-Report")
  expect_setequal(reports, c(ending, "Partner-Certificate", "Reference-Report"))
  naming <- c("Partner-Report", "Reference-Report")
  folder <- settings_with("de", contributors = improved_by)
  file.copy(settings_path, folder, overwrite = TRUE)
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
    made <- list()
    make <- env$translation_notice
    env$translation_notice <- function(...) {
      made <<- c(made, list(make(..., dir = folder)))
      made[[length(made)]]
    }
    withr::with_dir(report_path(report), for (call in setup) eval(call, env))
    expect_length(made, 1L)
    form <- if (report %in% naming) with_names else without_names
    expect_match(made[[1L]]$long, form, fixed = TRUE,
                 info = report)
    knitted <- list(text = knitr::knit_hooks$get("document")("Text"))
    matter <- report_parts(knitted)$front_matter
    expect_match(matter$subject, "improved by human contributors", fixed = TRUE,
                 info = report)
    expect_no_match(matter$subject, "Name|Анна", info = report)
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
    expect_long_form_once(printed, form)
  }
})
