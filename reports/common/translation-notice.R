# What a translated report says of its translation: that it is unofficial, how
# it was made, what an expert has reviewed, that the English edition prevails,
# and where corrections go. The words stand in ../translation-notice.yaml, and
# how each language's texts were made in _translations.yaml, beside this file.
# An English report says nothing of it.

#' How a report's texts were made in a language
#'
#' @param language The language, such as "de"
#' @param report The report by the name of its folder, such as "Partner-Report"
#' @param path The file with the settings
#' @return A list with the `method` ("machine", "human", or "mixed"), whether an
#'   expert has `reviewed` the whole text, and the `url` for corrections; NULL
#'   for English, the original
translation_setting <- function(language, report,
                                path = "../common/_translations.yaml") {
  if (language == "en") return(NULL)
  settings <- yaml::read_yaml(path)
  setting <- settings$languages[[language]]
  if (is.null(setting)) {
    rlang::abort(
      c(paste0("The report cannot say how its texts were made in the language `",
               language, "`."),
        i = "Give the language an entry in reports/common/_translations.yaml."),
      class = "neoipc_translation_setting")
  }
  own <- setting$reports[[report]]
  if (!is.null(own)) setting <- utils::modifyList(setting, own)
  if (!isTRUE(setting$method %in% c("machine", "human", "mixed")) ||
      !(isTRUE(setting$reviewed) || isFALSE(setting$reviewed))) {
    rlang::abort(
      c(paste0("The entry of the language `", language,
               "` in reports/common/_translations.yaml is not complete."),
        i = "`method` is machine, human, or mixed.",
        i = "`reviewed` is true or false."),
      class = "neoipc_translation_setting")
  }
  list(method = setting$method, reviewed = setting$reviewed,
       url = settings$corrections_url)
}

#' The notice on a report's translation
#'
#' @param sR String resources
#' @inheritParams translation_setting
#' @return A list of plain texts: `long`, which the report prints, `short`, for
#'   the properties of its file, and the `url` that both hold; NULL for an
#'   English report
translation_notice <- function(sR, language, report,
                               path = "../common/_translations.yaml") {
  setting <- translation_setting(language, report, path)
  if (is.null(setting)) return(NULL)
  made <- paste0(setting$method,
                 if (setting$reviewed) "_reviewed" else "_unreviewed")
  list(
    long = paste(sR$translationNotice$unofficial,
                 sR$translationNotice$made[[made]],
                 sR$translationNotice$authoritative,
                 interpolate_translation(sR$translationNotice$corrections,
                                         url = setting$url)),
    short = as.character(interpolate_translation(
      sR$translationNotice$short[[setting$method]], url = setting$url)),
    url = setting$url)
}

#' The notice in Markdown, with its address as a link
#'
#' @param notice What [translation_notice()] returns
translation_notice_markdown <- function(notice) {
  sub(escape_markdown_translation(notice$url), paste0("<", notice$url, ">"),
      escape_markdown_translation(notice$long), fixed = TRUE)
}

#' Hand the notice to the document's metadata
#'
#' The short form becomes the document's subject, which is the description in
#' the properties of a PDF, behind the subject that the report has of its own.
#' The entry `translation-notice` tells a report's template that the document
#' has a notice. What the report's setup lets knitr do to the whole document,
#' such as giving it a title, comes first, so this call stands behind it.
#'
#' @param notice What [translation_notice()] returns; NULL changes nothing
#' @param subject The report's own subject, or NULL
#' @param latex Whether the document becomes a PDF by way of LaTeX
declare_translation_notice <- function(notice, subject = NULL,
                                       latex = knitr::is_latex_output()) {
  if (is.null(notice)) return(invisible(NULL))
  # The parts are sentences, and LaTeX takes a comma in the entry for the end of it
  # unless the whole stands in braces.
  subject <- paste(c(if (!is.null(subject)) sub("[.]?$", ".", subject),
                     escape_markdown_translation(notice$short)),
                   collapse = " ")
  if (latex) {
    subject <- paste0("`{`{=latex}", pdf_property_text(subject), "`}`{=latex}")
  }
  entries <- list(subject = subject, "translation-notice" = TRUE)
  before <- knitr::knit_hooks$get("document")
  declare <- whole_document_hook(function(text) with_front_matter(text, entries))
  knitr::knit_hooks$set(document = function(text) declare(before(text)))
  invisible(NULL)
}

#' Close a report without an imprint with the notice
#'
#' A line sets the notice off from the section above it. In a PDF, it is the line
#' that Pandoc writes for Markdown's, but no page ends between it and the notice.
#'
#' @param notice What [translation_notice()] returns; NULL prints nothing
#' @param latex Whether the document becomes a PDF by way of LaTeX
print_translation_notice <- function(notice, latex = knitr::is_latex_output()) {
  if (is.null(notice)) return(invisible(NULL))
  line <- if (latex) {
    c("```{=latex}",
      "\\begingroup\\makeatletter\\@endparpenalty\\@M",
      "\\begin{center}\\rule{0.5\\linewidth}{0.5pt}\\end{center}",
      "\\endgroup", "```")
  } else {
    "* * *"
  }
  cat("", line, "", translation_notice_markdown(notice), "", "", sep = "\n")
}
