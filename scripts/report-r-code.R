# The R code of the reports' documents, read the way a render reads it.
#
# Sourced, not run. Two checks need exactly this: the call-surface collector in
# scripts/Get-ReportNeoipcrCalls.R, and the halt gate's reader of chunk options set from
# within R. One reading of knitr's chunk rules and of R's parse data keeps the two from
# drifting apart.
#
# The chunks come from knitr's own patterns, all_patterns$md$chunk.begin and $chunk.end,
# whose first group is the engine name; only R chunks are read, and a chunk is closed by a
# fence of the run length it opened with, as knitr binds them. Inline R
# (all_patterns$md$inline.code) is read too, since a render runs it. Reading every R chunk
# a document defines is wider than the render's own set: a chunk whose pipe options name
# another engine or ask for eval: false is never run, and is read here anyway, which can
# name something no render executes. That is the safe direction for a check, and the one
# place it reads too little is a malformed document where a non-R chunk's header is followed
# by another chunk header with no closing fence between them: this reader folds them into one
# chunk and reads neither, where knitr ends the first chunk at the second header. No report
# reaches it, since each closes every fence and defines no non-R chunk. Each
# extracted line keeps the number it had in its file, so a finding names the file and the
# line a reader opens.
#
# knitr::purl() is what one reaches for here, and it does not serve: its chunk options are
# evaluated as it extracts, so a report's `eval: !expr` guard fails on the objects it names
# (`patient_found`, `has_reference`), which only a render with a dataset would bind, and
# its output renumbers the code, so the lines it reports are lines of the purled file.

# knitr's own patterns for a fenced code block, so that the checker takes exactly the
# chunks a render runs rather than a rule of this script's that drifts from knitr's.
# The first group of chunk.begin is the engine name with whatever follows it; the
# closing brace ends the header line.
md_patterns <- knitr::all_patterns$md
fence_open <- md_patterns$chunk.begin
fence_close <- md_patterns$chunk.end
inline_code <- md_patterns$inline.code

# Quarto rewrites its own inline form, a language between the opening backticks and a
# space (`{r} expr`), into knitr's before the document reaches knitr, so the engine runs
# it. The expression runs to the next backtick and may not hold one.
quarto_inline <- "(^|[^`])`[{]r}([ \\t][^`]+)`"

# A chunk header's options and a block option written with `!expr` are read as R, at the
# header's line and the option's line. knitr recognizes a block option only on a chunk's first
# body line, at column 1 and followed by a space (xfun's divide_chunk), so a `#|` line written
# elsewhere is R the engine reads as a comment; this reader reads those too, which can name a
# call no render evaluates — the safe over-read. The one form it does not read is knitr's
# multi-line block option, `key: !expr |` with the expression on the lines below.
block_option <- "^[ \t]*#[ \t]*\\|"

# getParseData keeps the quoting characters of a name written `neoipcr::"get_x"()`
# or with backticks, while a NAMESPACE lists the bare name; the comparison is on the
# bare name either way.
unquote_name <- function(text) sub("^([\"`])(.*)\\1$", "\\2", text)

# The R code a block option carries behind its `!expr` tag, on the one line it is written
# on. knitr's multi-line form ends the tag with a bar and holds the expression below; the
# bar alone is no expression to read.
block_expression_of <- function(text) {
  found <- regmatches(text, regexec("!expr[ \t]*(.*)$", text))[[1]]
  if (length(found) < 2L) return("")
  value <- trimws(found[[2]])
  if (!nzchar(value) || identical(value, "|")) return("")
  value
}

# Whether a piece of text is R the engine could evaluate. knitr parses a chunk header's
# options as R and reads text that is not R as the chunk's label, which is what a label
# holding a space is; only text that parses is code a call can stand in.
is_r_text <- function(text) {
  !inherits(try(parse(text = text, keep.source = FALSE), silent = TRUE), "try-error")
}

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
  # A chunk is closed only by a fence of the run length it opened with, which is how knitr
  # binds the close to the opening line; a shorter fence is not the close. knitr then demands
  # an exact-match close before the next chunk header and fails the render without one, so
  # this reader keeps scanning a malformed document where a render would already have stopped.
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
        if (grepl(block_option, text)) {
          expression_text <- block_expression_of(text)
          if (nzchar(expression_text) && is_r_text(expression_text)) {
            code <- c(code, expression_text)
            line <- c(line, i)
            chunk_id <- c(chunk_id, this_chunk)
          }
        }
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
      for (found in regmatches(text, gregexpr(quarto_inline, text, perl = TRUE))[[1]]) {
        expression_text <- trimws(sub("`$", "", sub("^.*`[{]r}[ \t]*", "", found)))
        if (!nzchar(expression_text)) next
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
        # The header's own options, which the engine evaluates as R: knitr's first group
        # is the engine name with what follows it, and a leading comma or space is the
        # separator between the name and the options rather than part of them.
        option_text <- trimws(sub("^[, ]+", "", trimws(sub("^[a-zA-Z0-9_]+", "", opened[[2]]))))
        candidate <- paste0(".chunk_options(", option_text, ")")
        if (nzchar(option_text) && is_r_text(candidate)) {
          code <- c(code, candidate)
          line <- c(line, i)
          chunk_id <- c(chunk_id, this_chunk)
        }
      }
    }
  }
  data.frame(code = code, line = line, chunk = chunk_id, stringsAsFactors = FALSE)
}

# The parse data of one chunk's code, with R's own error text when it does not parse.
# `where` names the document and the chunk, which is what a reader needs to open the
# place; NULL when the chunk holds nothing parseable.
parse_chunk <- function(code, where) {
  parsed <- tryCatch(
    parse(text = code, keep.source = TRUE),
    error = function(e) stop(sprintf("%s: %s", where, conditionMessage(e)))
  )
  pd <- utils::getParseData(parsed)
  if (is.null(pd) || nrow(pd) == 0L) {
    return(NULL)
  }
  pd
}

# The parsed expressions of one chunk's code, with the line in the chunk each statement's
# source starts on. A call written across lines is one statement and reports the line it
# starts on, which is the line a reader opens; an error text names the document and chunk.
parse_chunk_trees <- function(code, where) {
  parsed <- tryCatch(
    parse(text = code, keep.source = TRUE),
    error = function(e) stop(sprintf("%s: %s", where, conditionMessage(e)))
  )
  list(expressions = parsed, references = attr(parsed, "srcref"))
}

# The terminals under one parse node, so that the left side of an assignment can be
# read wherever the parser nests it (`helper <- …` keeps `helper` one level below the
# operator's own node).
sub_terminals <- function(pd, id) {
  taken <- integer()
  frontier <- id
  while (length(frontier) > 0L) {
    kids <- pd[pd$parent %in% frontier, , drop = FALSE]
    if (nrow(kids) == 0L) break
    taken <- c(taken, kids$id[kids$terminal])
    frontier <- kids$id[!kids$terminal]
  }
  pd[pd$id %in% taken, , drop = FALSE]
}
