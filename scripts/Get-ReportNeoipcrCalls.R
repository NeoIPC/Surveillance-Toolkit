#!/usr/bin/env Rscript
# Writes the R code of the reports as three tables a check reads: the calls qualified to
# one package, the exports a NAMESPACE declares, and — when asked — every call head and
# every name the code assigns, which is what a call without a namespace can reach.
#
#   Rscript --vanilla scripts/Get-ReportNeoipcrCalls.R <reports-dir> <calls.tsv> \
#       <namespace-file> <exports.tsv> [<pattern-hits.tsv> [<symbols.tsv>]]
#
# The calls come from R's own parser rather than from a search over the text: a
# comment or a string naming `neoipcr::some_function` would otherwise count as a
# call, and a call spread over lines would be missed.
#
# The document is read into R code by scripts/report-r-code.R, shared with the halt gate,
# and each extracted line keeps the number it had in its file, so a finding names the file
# and the line a reader opens.
#
# The exports come from parseNamespaceFile(), which reads a NAMESPACE as the
# namespace loader reads it, so exportPattern() is honoured rather than guessed at.
# It takes a package directory, so the file is read from a temporary package
# directory named for the package.

args <- commandArgs(trailingOnly = TRUE)
if (length(args) < 4L) {
  stop("usage: Get-ReportNeoipcrCalls.R <reports-dir> <calls.tsv> <namespace-file> <exports.tsv> [<pattern-hits.tsv> [<symbols.tsv>]]")
}
reports_dir <- args[[1]]
calls_out <- args[[2]]
namespace_file <- args[[3]]
exports_out <- args[[4]]
pattern_hits_out <- if (length(args) >= 5L) args[[5]] else NA_character_
symbols_out <- if (length(args) >= 6L) args[[6]] else NA_character_


# The reading of knitr's chunks and of R's parse data is shared with the halt gate's
# reader, so that the two checks cannot drift apart on how a document's R code is taken
# out of it.
this_script <- sub("^--file=", "", grep("^--file=", commandArgs(trailingOnly = FALSE),
  value = TRUE)[[1]])
source(file.path(dirname(normalizePath(this_script)), "report-r-code.R"))

# A name the project binds for itself by the arrow or a for loop is its own just as one
# bound by `<-`, so a later bare call of it reaches the project's value, not the package's.
# R's parser rewrites `value -> name` to `name <- value`, so in the parsed expressions the
# arrow binding stands as an ordinary left-assignment and is read from the target left of `<-`
# or `<<-`; the getParseData scan above misses it only because the arrow's raw token there is
# RIGHT_ASSIGN, which its LEFT_ASSIGN/EQ_ASSIGN filter drops. `for (name in …)` leaves its
# name bound and is read from the loop's second slot.
binding_names_by_arrow_or_for <- function(expressions, file, line) {
  rows <- list()
  scan <- function(e) {
    force(e)
    if (!is.call(e)) return()
    callee <- e[[1]]
    if (is.symbol(callee)) {
      op <- as.character(callee)
      bound <- if (op %in% c("<-", "<<-")) e[[2]] else if (identical(op, "for")) e[[2]] else NULL
      if (!is.null(bound) && is.symbol(bound)) {
        rows[[length(rows) + 1L]] <<- data.frame(file = file, line = line, kind = "assign",
          name = as.character(bound), stringsAsFactors = FALSE)
      }
    }
    kids <- as.list(e)
    for (slot in seq_along(kids)) {
      # A call with an omitted argument, as in `df[, 2]`, holds R's empty symbol in that slot.
      # It carries no expression, so the walk steps over it rather than treating it as a
      # subexpression.
      if (identical(kids[[slot]], quote(expr=))) next
      scan(kids[[slot]])
    }
  }
  for (i in seq_along(expressions)) scan(expressions[[i]])
  rows
}

sources <- list.files(reports_dir, pattern = "[.](qmd|Rmd|R)$", recursive = TRUE, full.names = TRUE)
root <- sub("/$", "", gsub("\\", "/", tools::file_path_as_absolute(reports_dir), fixed = TRUE))

rows <- list()
symbols <- list()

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
    pd <- parse_chunk(part$code, sprintf("%s, chunk %d", rel, id))
    if (is.null(pd)) next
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
    # A call of the attached package carries no namespace operator: the reports attach
    # it through the loader their `_setup.qmd` sources, and R then resolves the bare
    # name. The parser marks a call position with SYMBOL_FUNCTION_CALL, which the head
    # of a qualified call also is — its node holds the namespace operator beside it, so
    # those are left out. Names the project assigns are reported as assignments of the
    # same name; R's own scoping decides which function a given call reaches, and the
    # check stays silent on a name the project binds itself.
    heads <- pd[pd$token == "SYMBOL_FUNCTION_CALL", , drop = FALSE]
    for (j in seq_len(nrow(heads))) {
      head <- heads[j, ]
      sibs <- pd[pd$parent == head$parent, , drop = FALSE]
      if (any(sibs$token %in% c("NS_GET", "NS_GET_INT"))) next
      # The wrapper report-r-code.R puts around a chunk header's options is no document's
      # call; only its qualified calls matter, and those come through the namespace branch.
      if (identical(unquote_name(head$text), ".chunk_options")) next
      symbols[[length(symbols) + 1L]] <- data.frame(
        file = rel, line = part$line[[head$line1]], kind = "call",
        name = unquote_name(head$text), stringsAsFactors = FALSE
      )
    }
    assigns <- pd[pd$token %in% c("LEFT_ASSIGN", "EQ_ASSIGN"), , drop = FALSE]
    for (j in seq_len(nrow(assigns))) {
      op <- assigns[j, ]
      # getParseData's ids are not in text order — the node left of `<-` can carry a
      # larger id than the operator — so what stands left of it is chosen by position.
      left <- pd[pd$parent == op$parent & pd$token == "expr" &
        (pd$line1 < op$line1 | (pd$line1 == op$line1 & pd$col1 < op$col1)), , drop = FALSE]
      if (nrow(left) == 0L) next
      left <- left[order(left$line1, left$col1), , drop = FALSE]
      bound <- sub_terminals(pd, left$id[[nrow(left)]])
      bound <- bound[bound$token %in% c("SYMBOL", "SYMBOL_Q", "STR_CONST"), , drop = FALSE]
      # `df$a <- 1` and `env$x <- 1` bind a slot, not a name in the scope a later call
      # resolves against, so only a single plain symbol is reported.
      if (nrow(bound) != 1L) next
      symbols[[length(symbols) + 1L]] <- data.frame(
        file = rel, line = part$line[[op$line1]], kind = "assign",
        name = unquote_name(bound$text[[1L]]), stringsAsFactors = FALSE
      )
    }
    # The arrow and the for loop bind a name the project owns in forms the scan above misses;
    # without them a later bare call would be wrongly blamed on the package.
    tree <- parse_chunk_trees(part$code, sprintf("%s, chunk %d", rel, id))
    for (row in binding_names_by_arrow_or_for(tree$expressions, rel, part$line[[1]])) {
      symbols[[length(symbols) + 1L]] <- row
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
symbols_table <- if (length(symbols) == 0L) {
  data.frame(file = character(), line = integer(), kind = character(),
    name = character(), stringsAsFactors = FALSE)
} else {
  do.call(rbind, symbols)
}
symbols_table <- symbols_table[order(symbols_table$file, symbols_table$line), ]
# No call at all is a failure of this script's own reading, not a clean report: a
# source that holds no R chunk would yield the same empty result.
if (nrow(calls) == 0L && nrow(symbols_table) == 0L) {
  stop(sprintf("no R call was read under %s, which holds %d source file(s).",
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

# Which of the called names an export pattern admits is R's question, not one for another
# engine: exportPattern() holds a regular expression of R's own, matched by the namespace
# loader with R, and R's classes (`[[:alpha:]]`) have no meaning to a .NET expression.
if (!is.na(pattern_hits_out) && nzchar(pattern_hits_out)) {
  patterns <- sub("^pattern:", "", exports[grepl("^pattern:", exports)])
  called <- unique(c(calls$called, symbols_table$name[symbols_table$kind == "call"]))
  admitted <- character(0)
  for (pattern in patterns) {
    admitted <- c(admitted, called[grepl(pattern, called)])
  }
  hits_connection <- file(pattern_hits_out, open = "wb")
  on.exit(close(hits_connection), add = TRUE)
  writeLines(sort(unique(admitted)), hits_connection, sep = "\n")
  close(hits_connection)
  on.exit()
}

if (!is.na(symbols_out) && nzchar(symbols_out)) {
  symbols_connection <- file(symbols_out, open = "wb")
  on.exit(close(symbols_connection), add = TRUE)
  write.table(symbols_table, symbols_connection, sep = "\t", eol = "\n",
    quote = FALSE, row.names = FALSE)
  close(symbols_connection)
  on.exit()
}

cat(sprintf("%d calls, %d exports\n", nrow(calls), length(exports)))
