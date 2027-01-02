# What a translated report says of its translation: that it is unofficial, how
# it was made and who improved it, what an expert has reviewed, that the English
# edition prevails, and where corrections go. The words stand in
# ../translation-notice.yaml. What an expert has reviewed stands in
# _translations.yaml, beside this file, and who improved a language's texts in
# translators.<language>.yaml, which scripts/Invoke-Localization.ps1 writes here
# from translators.yaml, the list at the top of the repository. An English report
# says nothing of it.

#' How a language's texts were made
#'
#' @param language The language, such as "de"
#' @param dir The folder of the two files
#' @return A list: whether people `improved` the translation, the names of the
#'   `contributors` who agreed to be named, whether an expert has `reviewed` the
#'   whole text, and the `url` for corrections; NULL for English, the original
translation_setting <- function(language, dir = "../common") {
  if (language == "en") return(NULL)
  refuse <- function(...) rlang::abort(
    c(paste0("The report cannot say how its texts were made in the language `",
             language, "`."), ...),
    class = "neoipc_translation_setting")
  settings <- yaml::read_yaml(file.path(dir, "_translations.yaml"))
  reviewed <- settings$languages[[language]]$reviewed
  if (!(isTRUE(reviewed) || isFALSE(reviewed))) {
    refuse(i = paste("Give it an entry in reports/common/_translations.yaml,",
                     "where `reviewed` is true or false."))
  }
  file <- paste0("translators.", language, ".yaml")
  path <- file.path(dir, file)
  people <- if (file.exists(path)) yaml::read_yaml(path)
  improved <- people$improved_by_people
  if (!(isTRUE(improved) || isFALSE(improved))) {
    refuse(x = paste0("reports/common/", file,
                      if (is.null(people)) " is missing." else
                        " does not say whether people improved them."),
           i = "`scripts/Invoke-Localization.ps1 -Update` writes it from translators.yaml.")
  }
  list(improved = improved, contributors = as.character(unlist(people$contributors)),
       reviewed = reviewed, url = settings$corrections_url)
}

#' The notice on a report's translation
#'
#' @param sR String resources
#' @param names Whether the report names those who improved the translation. A
#'   report that does not says all the same that people did. The short form has
#'   no name in any report.
#' @inheritParams translation_setting
#' @return A list: `long`, which the report prints, in Markdown with its address
#'   as a link, `short`, a plain text for the properties of its file, and the
#'   `url` that both hold; NULL for an English report
translation_notice <- function(sR, language, names = FALSE, dir = "../common") {
  setting <- translation_setting(language, dir)
  if (is.null(setting)) return(NULL)
  # A private character, which no name has, holds the place of the names until the
  # rest is Markdown, since they print as they stand and the rest as Markdown's
  # typography sets a text.
  place <- "\uE000"
  people <- if (names) join_names(setting$contributors, sR,
                                  words = sR$translationNotice$names)
  if (setting$improved) {
    improved <- sR$translationNotice$made$improved
    if (length(people) > 0L) {
      improved <- interpolate_translation(
        sR$translationNotice$made$improved_named, names = place)
      # One full stop is enough behind a name that ends in its own.
      if (endsWith(people, "."))
        improved <- sub(paste0(place, "."), place, improved, fixed = TRUE)
    }
    made <- paste(
      sR$translationNotice$made$initial, improved,
      if (setting$reviewed) sR$translationNotice$made$reviewed else
        sR$translationNotice$made$unreviewed)
    short <- interpolate_translation(sR$translationNotice$short$improved,
                                     url = setting$url)
  } else {
    made <- if (setting$reviewed) sR$translationNotice$made$machine_reviewed else
      sR$translationNotice$made$machine_unreviewed
    short <- interpolate_translation(sR$translationNotice$short$machine,
                                     url = setting$url)
  }
  long <- escape_markdown_translation(paste(
    sR$translationNotice$unofficial, made, sR$translationNotice$authoritative,
    interpolate_translation(sR$translationNotice$corrections, url = setting$url)))
  long <- sub(escape_markdown_translation(setting$url),
              paste0("<", setting$url, ">"), long, fixed = TRUE)
  if (length(people) > 0L)
    long <- sub(place, escape_markdown_literal(people), long, fixed = TRUE)
  list(long = long, short = as.character(short), url = setting$url)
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
  cat("", line, "", notice$long, "", "", sep = "\n")
}
