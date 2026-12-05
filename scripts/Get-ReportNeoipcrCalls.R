#!/usr/bin/env Rscript
# Writes the neoipcr-qualified calls of the reports' R code, and the exports a
# NAMESPACE declares, as two tab-separated files.
#
#   Rscript --vanilla scripts/Get-ReportNeoipcrCalls.R <reports-dir> <calls.tsv> \
#       <namespace-file> <exports.tsv>
#
# The calls come from R's own parser rather than from a search over the text: a
# comment or a string naming `neoipcr::some_function` would otherwise count as a
# call, and a call spread over lines would be missed.
#
# The chunks come from knitr's own patterns, all_patterns$md$chunk.begin and
# $chunk.end, whose first group is the engine name; only R chunks are read, and a
# chunk is closed by a fence of the run length it opened with, as knitr binds them.
# Inline R (all_patterns$md$inline.code) is read too, since a render runs it. Reading
# every R chunk a document defines is wider than the render's own set: a chunk whose
# pipe options name another engine or ask for eval: false is never run, and is read
# here anyway, which can name a call no render executes. That is the safe direction
# for a check. Each extracted line keeps the number it had in its file, so a finding
# names the file and the line a reader opens.
#
# knitr::purl() is what one reaches for here, and it does not serve: its chunk
# options are evaluated as it extracts, so a report's `eval: !expr` guard fails on
# the objects it names (`patient_found`, `has_reference`), which only a render with a
# dataset would bind, and its output renumbers the code, so the lines it reports are
# lines of the purled file.
#
# The exports come from parseNamespaceFile(), which reads a NAMESPACE as the
# namespace loader reads it, so exportPattern() is honoured rather than guessed at.
# It takes a package directory, so the file is read from a temporary package
# directory named for the package.

args <- commandArgs(trailingOnly = TRUE)
if (length(args) != 4L) {
  stop("usage: Get-ReportNeoipcrCalls.R <reports-dir> <calls.tsv> <namespace-file> <exports.tsv>")
}
reports_dir <- args[[1]]
calls_out <- args[[2]]
namespace_file <- args[[3]]
exports_out <- args[[4]]

# knitr's own patterns for a fenced code block, so that the checker takes exactly the
# chunks a render runs rather than a rule of this script's that drifts from knitr's.
# The first group of chunk.begin is the engine name with whatever follows it; the
# closing brace ends the header line.
md_patterns <- knitr::all_patterns$md
fence_open <- md_patterns$chunk.begin
fence_close <- md_patterns$chunk.end
inline_code <- md_patterns$inline.code

# getParseData keeps the quoting characters of a name written `neoipcr::"get_x"()`
# or with backticks, while a NAMESPACE lists the bare name; the comparison is on the
# bare name either way.
unquote_name <- function(text) sub("^([\"`])(.*)\\1$", "\\2", text)

# The R code of one document, as lines paired with their line in the document.
r_code_of <- function(path) {
  lines <- readLines(path, warn = FALSE)
  ext <- tolower(sub(".*[.]", "", path))
  if (identical(ext, "r")) {
    return(data.frame(code = lines, line = seq_along(lines), chunk = rep(1L, length(lines)),
      stringsAsFactors = FALSE))
  }
  code <- character()
  line <- integer()
  chunk_id <- integer()
  this_chunk <- 0L
  inside <- NA_character_
  in_r <- FALSE
  # A chunk is closed by a fence of the same run length it opened with, which is how
  # knitr binds the close to the opening line; a shorter fence inside a longer one is
  # content, not the end.
  close_pattern <- fence_close
  for (i in seq_along(lines)) {
    text <- lines[[i]]
    if (!is.na(inside)) {
      if (grepl(close_pattern, text)) {
        inside <- NA_character_
        in_r <- FALSE
        close_pattern <- fence_close
      } else if (in_r) {
        code <- c(code, text)
        line <- c(line, i)
        chunk_id <- c(chunk_id, this_chunk)
      }
      next
    }
    # Inline R outside any chunk is a render's own code path, so a qualified call
    # there counts: a span `r neoipcr::foo()` runs as surely as one in a chunk. Each
    # span is read from the line it starts on; one written across lines is not taken,
    # which is the one place this differs from the engine.
    if (!grepl(fence_open, text)) {
      for (span in regmatches(text, gregexpr(inline_code, text, perl = TRUE))[[1]]) {
        expression_text <- sub("^`r[ #]", "", span)
        expression_text <- sub("`$", "", expression_text)
        if (!nzchar(trimws(expression_text))) next
        this_chunk <- this_chunk + 1L
        code <- c(code, expression_text)
        line <- c(line, i)
        chunk_id <- c(chunk_id, this_chunk)
      }
    }
    opened <- regmatches(text, regexec(fence_open, text))[[1]]
    if (length(opened) >= 2L) {
      engine <- tolower(sub("[ ,].*$", "", opened[[2]]))
      opened_close <- sub("(^[ \t>]*`{3,}).*", "^\\1[ \t]*$", text)
      close_pattern <- if (startsWith(opened_close, "^")) opened_close else fence_close
      inside <- engine
      if (engine %in% c("r", "rsetup")) {
        this_chunk <- this_chunk + 1L
        in_r <- TRUE
      }
    }
  }
  data.frame(code = code, line = line, chunk = chunk_id, stringsAsFactors = FALSE)
}

sources <- list.files(reports_dir, pattern = "[.](qmd|Rmd|R)$", recursive = TRUE, full.names = TRUE)
root <- sub("/$", "", gsub("\\", "/", tools::file_path_as_absolute(reports_dir), fixed = TRUE))

rows <- list()
for (path in sources) {
  slashed <- gsub("\\", "/", path, fixed = TRUE)
  rel <- if (startsWith(slashed, root)) {
    substring(slashed, nchar(root) + 2L)
  } else {
    slashed
  }
  chunk <- r_code_of(path)
  if (nrow(chunk) == 0L) next
  # One chunk at a time, so that an unbalanced brace in one cannot hide a call in
  # the next, and so that getParseData's line numbers index this chunk's lines.
  for (id in unique(chunk$chunk)) {
    part <- chunk[chunk$chunk == id, , drop = FALSE]
    parsed <- tryCatch(
      parse(text = part$code, keep.source = TRUE),
      error = function(e) stop(sprintf("%s, chunk %d: %s", rel, id, conditionMessage(e)))
    )
    pd <- utils::getParseData(parsed)
    if (is.null(pd) || nrow(pd) == 0L) next
    operators <- pd[pd$token %in% c("NS_GET", "NS_GET_INT"), , drop = FALSE]
    for (j in seq_len(nrow(operators))) {
      op <- operators[j, ]
      siblings <- pd[pd$parent == op$parent, , drop = FALSE]
      # R's parser labels the left side of a qualified call SYMBOL_PACKAGE, the right
      # side SYMBOL_FUNCTION_CALL, and either side a STR_CONST when it is written with
      # quotes — `"neoipcr"::foo()` is a call R makes just fine.
      package_tokens <- siblings[siblings$id < op$id &
        siblings$token %in% c("SYMBOL_PACKAGE", "SYMBOL", "SYMBOL_Q", "STR_CONST"), , drop = FALSE]
      called_tokens <- siblings[siblings$id > op$id &
        siblings$token %in% c("SYMBOL", "SYMBOL_FUNCTION_CALL", "STR_CONST"), , drop = FALSE]
      if (nrow(package_tokens) == 0L || nrow(called_tokens) == 0L) next
      if (!identical(unquote_name(package_tokens$text[[nrow(package_tokens)]]), "neoipcr")) next
      rows[[length(rows) + 1L]] <- data.frame(
        file = rel,
        line = part$line[[op$line1]],
        called = unquote_name(called_tokens$text[[1L]]),
        operator = op$text,
        stringsAsFactors = FALSE
      )
    }
  }
}
calls <- if (length(rows) == 0L) {
  data.frame(file = character(), line = integer(), called = character(),
    operator = character(), stringsAsFactors = FALSE)
} else {
  do.call(rbind, rows)
}
calls <- calls[order(calls$file, calls$line), ]
# No call at all is a failure of this script's own reading, not a clean report: a
# source that holds no R chunk would yield the same empty result.
if (nrow(calls) == 0L) {
  stop(sprintf("no call into neoipcr was read under %s, which holds %d source file(s).",
    reports_dir, length(sources)))
}
# Both outputs are written through a binary connection with the line feed pinned,
# since R's text-mode writer ends lines with CR LF on Windows.
calls_connection <- file(calls_out, open = "wb")
on.exit(close(calls_connection), add = TRUE)
write.table(calls, calls_connection, sep = "\t", eol = "\n", quote = FALSE, row.names = FALSE)
close(calls_connection)
on.exit()

staged <- file.path(tempdir(), "namespace-package", "neoipcr")
dir.create(staged, recursive = TRUE, showWarnings = FALSE)
invisible(file.copy(namespace_file, file.path(staged, "NAMESPACE"), overwrite = TRUE))
spec <- parseNamespaceFile("neoipcr", dirname(staged))
exports <- unique(c(
  spec$exports, spec$exportClasses, spec$exportMethods,
  if (length(spec$exportPatterns)) paste0("pattern:", spec$exportPatterns) else character(),
  if (length(spec$exportClassPatterns)) paste0("pattern:", spec$exportClassPatterns) else character()
))
exports_connection <- file(exports_out, open = "wb")
on.exit(close(exports_connection), add = TRUE)
writeLines(sort(exports), exports_connection, sep = "\n")
close(exports_connection)
on.exit()

cat(sprintf("%d calls, %d exports\n", nrow(calls), length(exports)))
