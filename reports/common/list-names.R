# The names of the entries of NeoIPC's lists in the report's language.
#
# A calculated dataset names the antibiotics, the infectious agents, and the
# groups of both in English, and one dataset is printed in several languages, so
# the report translates the names as it prints them. The translations are those
# of each list's own catalogue, which scripts/Invoke-Localization.ps1 writes to
# `list-names.<language>.yaml` beside this file, with a mapping for each list from
# an entry's key to its name. An antibiotic's key is its code, and an infectious
# agent's its English name.

#' Read the lists' names in the report's language
#'
#' A name that the file does not hold is the same in the language or not
#' translated yet, and the report prints the dataset's. So it does with every
#' name where the language has no file, or its file holds none, and the log says
#' so.
#' @param locale The report's locale, as `parse_locales()` gives one. The file of
#'   the language in its territory, where there is one, goes before that of the
#'   language, as with the string resources.
#' @param dir The folder of the files.
#' @return A list by the names of the lists, each a named character vector from
#'   the keys to the names, without a list that has no translation; an empty list
#'   for an English report.
read_list_names <- function(locale, dir = "../common") {
  if (identical(locale$language, "en")) {
    return(list())
  }
  tags <- c(locale$language,
            if (!is.null(locale$territory))
              paste0(locale$language, "_", locale$territory))
  paths <- file.path(dir, paste0("list-names.", tags, ".yaml"))
  paths <- paths[file.exists(paths)]
  read <- list()
  for (path in paths) {
    read <- utils::modifyList(
      read, yaml::read_yaml(path, handlers = string_resource_handlers()))
  }
  read <- Filter(length, lapply(read, unlist))
  lists <- c(antibiotics = "the antibiotics",
             infectious_agents = "the infectious agents")
  untranslated <- lists[setdiff(names(lists), names(read))]
  if (length(untranslated) > 0L) {
    logWarn(logger::skip_formatter(paste0(
      "The names of ", paste(untranslated, collapse = " and "),
      " print in English: ",
      if (length(paths) == 0L) paste0(
        "there is no file reports/common/list-names.", locale$language,
        ".yaml, which scripts/Invoke-Localization.ps1 -Update writes.") else
          paste0("reports/common/", basename(paths[[1L]]),
                 " holds no translation of them."))),
      namespace = "report-common")
  }
  read
}

#' Names in the report's language
#' @param names The names as the dataset has them.
#' @param keys The key of each in the list, `NA` for one that is no entry.
#' @param translated One element of what `read_list_names()` gives, or NULL.
#' @return `names`, with the translation of each that has one.
names_in_language <- function(names, keys, translated) {
  names <- as.character(names)
  found <- match(as.character(keys), names(translated))
  names[!is.na(found)] <- unname(translated[found[!is.na(found)]])
  names
}

#' What the table of antibiotic use names in a translation
#'
#' A group's code is that of the ATC classification's 4th level, of five
#' characters; a substance's is longer.
#' @param table The rows of the table, or NULL where the dataset has none.
#' @param list_names What `read_list_names()` gives.
#' @return A named logical vector: whether it names one of the
#'   `antibiotic_groups` so, and whether one of the `antibiotics`.
antibiotic_names_translated <- function(table, list_names) {
  translated <- intersect(as.character(table$row_id),
                          names(list_names$antibiotics))
  c(antibiotic_groups = any(nchar(translated) == 5L),
    antibiotics = any(nchar(translated) > 5L))
}

#' A dataset whose antibiotics have their names in the report's language
#'
#' The report calls it once, where it takes its dataset in, so that the table and
#' every text that quotes a row of it read the same name. Nothing looks a row up
#' by its name: each has the code of the substance or of the ATC group in
#' `row_id`. The row of the substances without a group has none and keeps its
#' name.
#' @param dataset A calculated dataset, or a comparison of two.
#' @param list_names What `read_list_names()` gives.
#' @return The dataset.
name_antibiotics <- function(dataset, list_names) {
  table <- dataset$antibiotic_utilization_table
  if (!is.null(table) && nrow(table) > 0L) {
    table$display_name <- names_in_language(
      table$display_name, table$row_id, list_names$antibiotics)
    dataset$antibiotic_utilization_table <- table
  }
  dataset
}
