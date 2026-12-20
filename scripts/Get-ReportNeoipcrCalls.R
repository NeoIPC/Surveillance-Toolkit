#!/usr/bin/env Rscript
# Writes the R code of the reports as four tables a check reads: the calls qualified to one
# package, the exports a NAMESPACE declares, the called names an export pattern admits, and,
# when asked, every call head and every name the code assigns — the last is what a call
# without a namespace can reach.
#
#   Rscript --vanilla scripts/Get-ReportNeoipcrCalls.R <reports-dir> <calls.tsv> \
#       <namespace-file> <exports.tsv> [<pattern-hits.tsv> [<symbols.tsv> [<documents.tsv>]]]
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
  rlang::abort("usage: Get-ReportNeoipcrCalls.R <reports-dir> <calls.tsv> <namespace-file> <exports.tsv> [<pattern-hits.tsv> [<symbols.tsv> [<documents.tsv>]]]")
}
reports_dir <- args[[1]]
calls_out <- args[[2]]
namespace_file <- args[[3]]
exports_out <- args[[4]]
pattern_hits_out <- if (length(args) >= 5L) args[[5]] else NA_character_
symbols_out <- if (length(args) >= 6L) args[[6]] else NA_character_
documents_out <- if (length(args) >= 7L) args[[7]] else NA_character_


# The reading of knitr's chunks and of R's parse data is shared with the halt gate's
# reader, so that the two checks cannot drift apart on how a document's R code is taken
# out of it.
this_script <- sub("^--file=", "", grep("^--file=", commandArgs(trailingOnly = FALSE),
  value = TRUE)[[1]])
source(file.path(dirname(normalizePath(this_script)), "report-r-code.R"))

# A name the report binds for itself by `<-`, the arrow, or a for loop is the report's own, so the
# check leaves a later bare call of it alone; R's lexical scoping sends that call to the binding, and
# the binding reaches exactly the documents the render assembles it into — what the `documents.tsv`
# names. A bare call of it reaches that value. R's call lookup skips a binding that is not a
# function; but the reports never attach neoipcr (reports/common/load-neoipcr.R),
# every call they make is qualified `neoipcr::`, and a call that omits `neoipcr::` finds no function
# on the search path at render time, halting the render rather than silently running the package —
# so the check need not report a name the report binds.
# R's parser rewrites `value -> name` to `name <- value`, so in the parsed expressions the
# arrow binding stands as an ordinary left-assignment and is read from the target left of `<-`
# or `<<-`; the getParseData `heads` loop reads `SYMBOL_FUNCTION_CALL` and the `assigns` loop below
# reads the assignment operators, and neither catches the arrow because its raw token there is
# RIGHT_ASSIGN, which the `assigns` loop's LEFT_ASSIGN/EQ_ASSIGN filter drops. `for (name in …)` leaves its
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

all_sources <- list.files(reports_dir, pattern = "[.](qmd|Rmd|R)$", recursive = TRUE, full.names = TRUE)
root <- sub("/$", "", gsub("\\", "/", tools::file_path_as_absolute(reports_dir), fixed = TRUE))
# reports/tests/ holds testthat fixtures that call a fake neoipcr's names on purpose; they are not
# report code, so the collector skips them, or the call-surface check would read a fixture's
# `neoipcr::fake` as a report call that no release exports. The match is on the path relative to the
# reports root, not the raw path: `list.files` gives absolute paths under CI, so a raw `tests/` search
# drops every source from a checkout that merely stands under a directory named `tests`, and a report's
# own `tests/` folder with it. Relative, only the top-level reports/tests/ is skipped.
root_abs <- sub("/$", "", gsub("\\", "/", normalizePath(reports_dir, winslash = "/"), fixed = TRUE))
in_test_dir <- function(path) {
  slashed <- gsub("\\", "/", normalizePath(path, winslash = "/"), fixed = TRUE)
  startsWith(slashed, paste0(root_abs, "/")) &&
    startsWith(substring(slashed, nchar(root_abs) + 2L), "tests/")
}
sources <- all_sources[!vapply(all_sources, in_test_dir, logical(1))]

rel_of <- function(path) {
  slashed <- gsub("\\", "/", normalizePath(path, winslash = "/"), fixed = TRUE)
  if (startsWith(slashed, root)) substring(slashed, nchar(root) + 2L) else slashed
}

# The documents a render assembles each file into, as root-member pairs: a partial's code runs in
# the session of exactly the documents that include it, which is the reach a name bound there has.
# A rendered document is one Quarto renders on its own: a leading underscore marks a partial that
# only enters a document through an include. The pairs are the gate's own assembled reading
# (`document_chunks`, shared with the halt gate), so the two checks cannot disagree on membership.
documents <- list()
if (!is.na(documents_out) && nzchar(documents_out)) {
  rendered <- sources[!startsWith(basename(sources), "_")]
  for (doc in rendered) {
    seq <- document_chunks(doc, dirname(doc), project_root_of(doc, root_abs), character(), FALSE)
    if (!is.data.frame(seq) || nrow(seq) == 0L) next
    for (member in unique(seq$file)) {
      documents[[length(documents) + 1L]] <- data.frame(
        document = rel_of(doc), member = rel_of(member), stringsAsFactors = FALSE
      )
    }
  }
}

rows <- list()
symbols <- list()

for (path in sources) {
  rel <- rel_of(path)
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
    # A bare call carries no namespace operator. The reports never attach neoipcr, so a bare call
    # of one of its exports finds no function on the search path and halts at render time rather
    # than silently reaching the package; the check lists the bare call so a use written without
    # `neoipcr::` is caught. It stays silent on a bare name the project itself binds, which R's
    # lexical scoping resolves to that binding rather than the package, and on a call qualified to
    # another namespace: `::` and `:::` reach the named namespace, not the project's binding, so
    # such a call names a package the reader already sees and is no unqualified use of neoipcr.
    # The parser marks a call position with SYMBOL_FUNCTION_CALL, which the head of a qualified
    # call also is — its node holds the namespace operator beside it, so those are left out. Names
    # the project assigns are reported as assignments of the same name; R's own scoping decides
    # which function a given call reaches, and the check stays silent on a name the project binds.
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
    # The arrow and the for loop bind a name the project owns in forms the getParseData `assigns`
    # loop above misses; the walker below reads them from the parsed tree, where `value -> name`
    # stands as `name <- value`. Without it a later bare call would be wrongly blamed on the package.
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
  rlang::abort(sprintf("no R call was read under %s, which holds %d source file(s).",
    reports_dir, length(sources)))
}
# Both outputs are written through a binary connection with the line feed pinned,
# since R's text-mode writer ends lines with CR LF on Windows.
calls_connection <- file(calls_out, open = "wb")
on.exit(close(calls_connection), add = TRUE)
utils::write.table(calls, calls_connection, sep = "\t", eol = "\n", quote = FALSE, row.names = FALSE)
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
  utils::write.table(symbols_table, symbols_connection, sep = "\t", eol = "\n",
    quote = FALSE, row.names = FALSE)
  close(symbols_connection)
  on.exit()
}

# The rendered-document membership of every assembled file, so a check can tell a binding that
# reaches a call (they share a rendered document) from one that cannot (a sibling report). Written
# even when empty: a missing file cannot be told from one the collector forgot to write.
if (!is.na(documents_out) && nzchar(documents_out)) {
  documents_table <- if (length(documents) == 0L) {
    data.frame(document = character(), member = character(), stringsAsFactors = FALSE)
  } else {
    do.call(rbind, documents)
  }
  documents_connection <- file(documents_out, open = "wb")
  on.exit(close(documents_connection), add = TRUE)
  utils::write.table(documents_table, documents_connection, sep = "\t", eol = "\n",
    quote = FALSE, row.names = FALSE)
  close(documents_connection)
  on.exit()
}

cat(sprintf("%d calls, %d exports\n", nrow(calls), length(exports)))
