# A copy of the reports' sources with the names of NeoIPC's lists in a language,
# as scripts/Invoke-Localization.ps1 leaves them beside the sources. `names` has
# a named vector for each list, from the keys to the names, and `contributors` the
# names of those who improved the translation, NULL where nobody did. The report's
# texts stay English in it, so that nothing but the names tells the language. The
# copy lies in a folder of its own until the calling test ends, since the
# pipeline's output may or may not stand in the checkout that the tests run in.
localized_reports <- function(names, language = "de", contributors = NULL,
                              envir = parent.frame()) {
  root <- withr::local_tempdir(.local_envir = envir)
  from <- report_path()
  reports <- file.path(root, "reports")
  files <- list.files(from, recursive = TRUE)
  files <- files[grepl(
    "^((Partner|Reference|Patient-Data|Validation)-Report|common|filters|logos)/|^[^/]+[.]yaml$",
    files)]
  files <- files[!grepl(paste0(
    "(^|/)(common|common-basics|translation-notice|list-names|translators)",
    "[.][^./]+[.]yaml$|(^|/)content[.][^/]+/|(^|/)_output/"), files)]
  for (folder in unique(dirname(file.path(reports, files))))
    dir.create(folder, recursive = TRUE, showWarnings = FALSE)
  stopifnot(all(file.copy(file.path(from, files), file.path(reports, files))))
  stopifnot(file.copy(file.path(from, "..", "glossary.yaml"), root))
  write_lf(list_names_yaml(names),
           file.path(reports, "common", paste0("list-names.", language, ".yaml")))
  write_lf(translators_yaml(contributors),
           file.path(reports, "common", paste0("translators.", language, ".yaml")))
  reports
}

# The file on those who improved a translation as the pipeline writes it.
translators_yaml <- function(contributors) {
  c(paste("improved_by_people:", if (is.null(contributors)) "false" else "true"),
    if (length(contributors) == 0L) "contributors: []" else
      c("contributors:",
        paste0("  - \"", gsub("([\\\\\"])", "\\\\\\1", contributors), "\"")))
}

# The file of names as the pipeline writes it.
list_names_yaml <- function(names) {
  quoted <- function(text) paste0("\"", text, "\"")
  unlist(lapply(names(names), function(list) {
    entries <- names[[list]]
    if (length(entries) == 0L) return(paste0(quoted(list), ": {}"))
    c(paste0(quoted(list), ":"),
      paste0("  ", quoted(names(entries)), ": ", quoted(entries)))
  }))
}
