#!/usr/bin/env Rscript
# Writes every place a report's R code sets the chunk option `error` from within R, as a
# tab-separated file: the document, the line the setting's statement starts on, the value
# as R prints it, and whether that value keeps the render's halt.
#
#   Rscript --vanilla scripts/Get-ReportChunkErrorSets.R <reports-dir> <sets.tsv>
#
# The renderer asks of each chunk whether `error` is false, so a setting that gives it
# anything else lets a later failing chunk be typeset into the report. Quarto applies
# `execute: error: false` once, into the session's default chunk options; knitr merges
# each chunk's own options over whatever that store holds at the moment the chunk runs, so
# a setting made in one chunk carries to every chunk after it in the same render. A render
# reads one document at a time, splicing its `{{< include >}}` shortcodes before the engine
# runs, so an `opts_chunk` alias bound in one file of a document reaches a set made in a
# later file of that same document, and nowhere across documents.
#
# The calls come from R's parser rather than from a search over the text: a comment or a
# string naming the call is no call, and a call written across several lines is read as
# the one call it is. The documents are read by scripts/report-r-code.R, shared with the
# call-surface collector, so both checks take the same R code out of a document.

args <- commandArgs(trailingOnly = TRUE)
if (length(args) < 2L) {
  stop("usage: Rscript --vanilla scripts/Get-ReportChunkErrorSets.R <reports-dir> <sets.tsv>")
}
reports_dir <- args[[1]]
sets_out <- args[[2]]

this_script <- sub("^--file=", "", grep("^--file=", commandArgs(trailingOnly = FALSE),
  value = TRUE)[[1]])
source(file.path(dirname(normalizePath(this_script)), "report-r-code.R"))

# Whether the value a setting gives `error` keeps the halt. The renderer reads it two ways:
# a logical value is a truth value, so only R's false keeps the halt; a number is handed to
# evaluate as stop_on_error, whose scale is not truthiness — measured on evaluate, 0
# continues over the error and 1 stops without signalling, so a number keeps the halt only
# at 2. TRUE, a name the render would resolve, a call, and a string of any content are read
# as discarding it, the safe direction: a false alarm costs one look at a line, a miss
# publishes an error.
chunk_error_keeps_halt <- function(value) {
  text <- tolower(trimws(paste(deparse(value), collapse = "")))
  # R's own false: the literal `FALSE` and the constant `F`. Nothing else here — a name the
  # render resolves, however it reads, is left to the safe default below.
  if (text %in% c("false", "f")) {
    return(TRUE)
  }
  # A bare number, with or without R's integer suffix, is evaluate's stop_on_error.
  if (grepl("^[0-9]+(l)?$", text)) {
    return(as.numeric(sub("l$", "", text)) == 2)
  }
  FALSE
}

# Whether an expression is the opts_chunk option table: the bare symbol `opts_chunk`, or
# `knitr::opts_chunk` / `knitr:::opts_chunk`.
opts_chunk_table <- function(expr) {
  identical(as.character(expr), "opts_chunk") ||
    (is.call(expr) && length(expr) == 3L && is.symbol(expr[[1]]) &&
      as.character(expr[[1]]) %in% c("::", ":::") &&
      identical(as.character(expr[[3]]), "opts_chunk"))
}

# The names a chunk's code binds to the opts_chunk table with `<-`, `<<-` or `=`, so that a
# set made through one is read as surely as one written on the table itself: `opts_chunk` is a
# bundle of closures over one environment, which no binding operator severs, so an alias
# reaches the very store the render reads.
opts_chunk_aliases <- function(expressions) {
  found <- character()
  scan <- function(e) {
    force(e)
    if (!is.call(e)) return()
    callee <- e[[1]]
    if (is.symbol(callee) && as.character(callee) %in% c("<-", "<<-", "=")) {
      lhs <- e[[2]]
      if (is.symbol(lhs) && opts_chunk_table(e[[3]])) {
        found[[length(found) + 1L]] <<- as.character(lhs)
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
  unique(found)
}

# Whether an expression is the option table's `$set`, on the table itself or through a name
# bound to it, so it can be read whether called directly or handed to do.call or rlang::exec.
opts_chunk_set_receiver <- function(node, aliases) {
  is.call(node) && identical(as.character(node[[1]]), "$") && length(node) == 3L &&
    identical(as.character(node[[3]]), "set") &&
    (opts_chunk_table(node[[2]]) ||
      (is.symbol(node[[2]]) && as.character(node[[2]]) %in% aliases))
}

# The values one statement gives to `error`, whether the table is reached bare, as
# knitr::opts_chunk, through a name bound to it, or handed to do.call or rlang::exec. A
# literal list is read through to its `error`; a single unnamed argument that is not a
# literal is read as the store's value, since the reader cannot tell which options it holds
# and a miss publishes an error.
error_values_of <- function(expr, aliases = character()) {
  # The `error` of a literal `list(...)`: the option named `error` within it.
  list_error <- function(node) {
    nm <- names(node)
    if (is.null(nm)) {
      return(list())
    }
    lapply(which(!is.na(nm) & nm == "error"), function(slot) node[[slot]])
  }
  # The named `error` arguments standing directly on a call, as in opts_chunk$set(error = ...)
  # or rlang::exec(..., error = ...).
  named_error <- function(node) {
    nm <- names(node)
    if (is.null(nm)) {
      return(list())
    }
    lapply(which(!is.na(nm) & nm == "error"), function(slot) node[[slot]])
  }
  # A single unnamed argument is what knitr's resolve() unwraps when it evaluates to a list;
  # a literal list is read to its error, and anything else is read as the store's value.
  single_unnamed <- function(node) {
    if (length(node) != 2L || !is.null(names(node))) {
      return(list())
    }
    arg <- node[[2]]
    if (is.call(arg) && identical(as.character(arg[[1]]), "list")) {
      list_error(arg)
    } else {
      list(arg)
    }
  }
  walk <- function(e) {
    force(e)
    if (!is.call(e)) {
      return(list())
    }
    # R gives a call with no named argument a NULL `names()`, and a partially named one an
    # empty string on every unnamed slot; both mean positional here. Reading only `is.na`
    # would drop every positional argument of a call that names any argument.
    slot_names <- function(call) {
      nm <- names(call)
      if (is.null(nm)) {
        rep(NA_character_, length(call))
      } else {
        nm
      }
    }
    is_unnamed <- function(nm) is.na(nm) || !nzchar(nm)
    out <- list()
    callee <- e[[1]]
    # A direct call: the receiver is the head, `<receiver>$set`.
    if (is.call(callee) && identical(as.character(callee[[1]]), "$") &&
        length(callee) == 3L && identical(as.character(callee[[3]]), "set")) {
      table <- callee[[2]]
      if (opts_chunk_table(table) || (is.symbol(table) && as.character(table) %in% aliases)) {
        out <- c(out, named_error(e), single_unnamed(e))
      }
    }
    # The receiver handed to do.call, the first positional argument or the one named `what`;
    # its arguments are the second positional, or the one named `args`. `quote` and `envir`
    # name other parameters and are not arguments of the call being made.
    if (is.symbol(callee) && identical(as.character(callee), "do.call")) {
      given <- slot_names(e)
      # R fills do.call's formals in this order with the unnamed arguments and matches the
      # named ones by name, so an unnamed argument's formal is the one it reaches after the
      # name-supplied formals are taken out of that order.
      formals <- c("what", "args", "quote", "envir")
      named_slot <- function(label) {
        hit <- which(!is.na(given) & given == label)
        if (length(hit) >= 1L) hit[[1L]] else NA_integer_
      }
      slot_of <- function(label) {
        by_name <- named_slot(label)
        if (!is.na(by_name)) {
          return(by_name)
        }
        unnamed <- setdiff(which(vapply(given, is_unnamed, logical(1))), 1L)
        rank <- 1L + sum(vapply(formals[seq_len(match(label, formals)) - 1L],
          function(earlier) is.na(named_slot(earlier)), logical(1)))
        if (length(unnamed) >= rank) unnamed[[rank]] else NA_integer_
      }
      what_slot <- slot_of("what")
      if (!is.na(what_slot) && opts_chunk_set_receiver(e[[what_slot]], aliases)) {
        args_slot <- slot_of("args")
        if (!is.na(args_slot) && !identical(e[[args_slot]], quote(expr=))) {
          args <- e[[args_slot]]
          out <- c(out, if (is.call(args) && identical(as.character(args[[1]]), "list")) {
            list_error(args)
          } else {
            list(args)
          })
        }
      }
    }
    # The receiver handed to exec or rlang::exec (formals .fn, ..., .env): its named
    # arguments, and each unnamed one, read as the store's value — a spliced
    # `!!!list(error = ...)` reaches the call, and a single unnamed list reaches the store
    # through knitr's own unwrapping of the one argument; more than one unnamed argument
    # no-ops at run time, and reading them too is over-flagging, the safe side.
    exec_head <- (is.symbol(callee) && identical(as.character(callee), "exec")) ||
      (is.call(callee) && identical(as.character(callee[[1]]), "::") &&
        identical(as.character(callee[[2]]), "rlang") &&
        identical(as.character(callee[[3]]), "exec"))
    if (exec_head && length(e) >= 2L && opts_chunk_set_receiver(e[[2]], aliases)) {
      out <- c(out, named_error(e))
      given <- slot_names(e)
      for (slot in setdiff(which(vapply(given, is_unnamed, logical(1))), c(1L, 2L))) {
        arg <- e[[slot]]
        # R parses rlang's splice operator `!!!` as `!` applied three times and its unquote
        # `!!` twice, so the spliced `list(...)` sits under that many `!` layers; peeling them
        # reaches the list whose `error` reaches the store.
        while (is.call(arg) && length(arg) == 2L &&
          identical(as.character(arg[[1]]), "!")) {
          arg <- arg[[2]]
        }
        out <- c(out, if (is.call(arg) && identical(as.character(arg[[1]]), "list")) {
          list_error(arg)
        } else {
          list(arg)
        })
      }
    }
    for (child in Filter(is.recursive, as.list(e))) {
      out <- c(out, walk(child))
    }
    out
  }
  walk(expr)
}

# Quarto reads a document's `{{< include >}}` shortcodes before the R engine runs, so the
# chunks they splice run in the render's one session. Quarto has no R parser for shortcodes,
# so they are read here by these rules, each taken from the source at quarto-cli v1.11.9:
#   - a line is an include only where Quarto's block test matches it
#     (parse-shortcode.ts:23 `^\\s*{{< (?!/\\*)(.+?)(?<!\\*/) >}}\\s*$`): a single space after
#     `{{<` and before `>}}`, and nothing else on the line;
#   - the name is `include` exactly on the document's own lines (the handler dispatches by the
#     exact name, base.ts:368) and in any letter case on an included file's lines
#     (include-standalone.ts:69 `toLocaleLowerCase()`);
#   - the file is the first unnamed parameter, its quotes stripped as the parser strips them
#     (parse-shortcode.ts:73-91);
#   - the path resolves against the rendered document's directory, and one starting with `/`
#     against the project root, never against the file holding the shortcode
#     (base.ts:224-235 resolvePath);
#   - the target is whatever file the path names, whatever its extension
#     (include-standalone.ts:47-52), and a non-R file simply yields no chunks;
#   - a cell that declares `shortcodes = false` is skipped (base.ts:358-361);
#   - the expansion runs before the R engine reads the document, so a shortcode standing inside
#     a code cell never reaches the engine as code, and its line is dropped from the chunk.
# A circular include makes Quarto fail the render (include-standalone.ts:41-45); the reader
# keeps reading instead, since its task is to flag settings, so it stops at a file already on
# the current include stack.
include_block_regex <- "^\\s*\\{\\{< (?!/\\*)(.+?)(?<!\\*/) >\\}\\}\\s*$"
named_param_regex <- "^[a-zA-Z0-9_-]+=(\"[^\"]*\"|'[^']*'|[^\"'\\s]+)"
bare_param_regex <- "^[^\"'\\s]+"
quoted_param_regex <- "^(\"[^\"]*\"|'[^']*')"

# The first unnamed parameter of a block shortcode on a line, or NA where the line is no
# block shortcode. `insensitive` decides how the name `include` is matched, per Quarto level.
include_param <- function(line, insensitive) {
  block <- regmatches(line, regexec(include_block_regex, line, perl = TRUE))[[1]]
  if (length(block) < 2L) {
    return(NA_character_)
  }
  capture <- block[[2]]
  name <- regmatches(capture, regexec("^/?[a-zA-Z0-9_]+", capture))[[1]]
  if (length(name) < 1L) {
    return(NA_character_)
  }
  name <- name[[1]]
  if (if (insensitive) tolower(name) != "include" else !identical(name, "include")) {
    return(NA_character_)
  }
  rest <- trimws(substring(capture, nchar(name) + 1L))
  while (nzchar(rest)) {
    # A named parameter is skipped; the file is the first unnamed one.
    if (grepl(named_param_regex, rest, perl = TRUE)) {
      matched <- regmatches(rest, regexec(named_param_regex, rest, perl = TRUE))[[1]]
      rest <- trimws(substring(rest, nchar(matched[[1]]) + 1L))
      next
    }
    if (grepl(bare_param_regex, rest, perl = TRUE)) {
      return(regmatches(rest, regexec(bare_param_regex, rest, perl = TRUE))[[1]][[1]])
    }
    if (grepl(quoted_param_regex, rest, perl = TRUE)) {
      matched <- regmatches(rest, regexec(quoted_param_regex, rest, perl = TRUE))[[1]][[1]]
      return(substring(matched, 2L, nchar(matched) - 1L))
    }
    # An unparseable parameter makes Quarto fail the render; here it is no include.
    return(NA_character_)
  }
  NA_character_
}

# A line a standalone block shortcode fills. Quarto expands an `include` shortcode standing in a
# code cell before the engine reads it (base.ts:367-368, :543); another block shortcode is left
# in the cell but is no R either, and a chunk holding one fails the render — so no line carrying
# a setting is ever dropped here, and dropping it keeps the chunk parseable.
spliced_line <- function(text) {
  grepl(include_block_regex, text, perl = TRUE)
}

# Lines eligible to be read as a root document's include shortcodes. Quarto skips the scan for
# the cell whose opening fence is exactly ` ```{shortcodes = false} ` (base.ts:358-361); the
# pattern needs the `{` directly before the word, so a cell carrying the option after its
# engine — ` ```{r, shortcodes = false} ` — is processed like any other, and the
# `#| shortcodes: false` form of the cell option is not this pattern's text at all. The same
# fence with another value is an ordinary cell to Quarto, so the word `false` is matched whole.
# The document is walked as cells: a fence of three or more backticks opens one only where the
# previous cell has closed, and closes it only as a bare fence of at least its length; a
# shorter literal fence inside a longer-fence cell is text, and neither opens nor closes a
# cell. A line inside the skipped cell loses its eligibility; every other line keeps it.
non_open_regex <- "^[ \t]*(`{3,})(.*)$"
non_close_regex <- "^[ \t]*(`{3,})[ \t]*$"
non_skip_header_regex <- "^[ \t]*\\{[ \t]*shortcodes[ \t]*=[ \t]*false[ \t]*\\}[ \t]*$"
non_include_mask <- function(lines) {
  eligible <- rep(TRUE, length(lines))
  open_len <- 0L
  skip <- FALSE
  for (i in seq_along(lines)) {
    text <- lines[[i]]
    if (open_len == 0L) {
      opened <- regmatches(text, regexec(non_open_regex, text))[[1]]
      if (length(opened) >= 3L) {
        open_len <- nchar(opened[[2]])
        skip <- grepl(non_skip_header_regex, opened[[3]])
        if (skip) {
          eligible[[i]] <- FALSE
        }
      }
      next
    }
    if (skip) {
      eligible[[i]] <- FALSE
    }
    closed <- regmatches(text, regexec(non_close_regex, text))[[1]]
    if (length(closed) >= 2L && nchar(closed[[2]]) >= open_len) {
      open_len <- 0L
      skip <- FALSE
    }
  }
  eligible
}

# The R chunks of one rendered document, in the order the assembled document runs them: the
# file's own chunks with each include's chunks spliced where its shortcode stands. Every path
# resolves against the rendered document's directory or the project root, matching resolvePath;
# `active` holds the files on the current include stack, so a cyclic include cannot spin;
# `insensitive` is FALSE for the document's own lines and TRUE once inside any include.
document_chunks <- function(path, entry_dir, project_root, active, insensitive) {
  lines <- readLines(path, warn = FALSE)
  eligible <- if (insensitive) rep(TRUE, length(lines)) else non_include_mask(lines)
  own <- r_code_of(path)
  own$file <- rep_len(path, nrow(own))
  if (nrow(own) > 0L) {
    first <- stats::aggregate(list(line = own$line), list(chunk = own$chunk), min)
  } else {
    first <- data.frame(chunk = integer(), line = integer(), stringsAsFactors = FALSE)
  }
  includes <- list()
  for (i in seq_along(lines)) {
    if (!eligible[[i]]) next
    token <- include_param(lines[[i]], insensitive)
    if (is.na(token)) next
    target <- if (startsWith(token, "/")) {
      file.path(project_root, substring(token, 2L))
    } else {
      file.path(entry_dir, token)
    }
    if (file.exists(target)) {
      includes[[length(includes) + 1L]] <- list(line = i, target = normalizePath(target))
    }
  }
  events <- c(
    lapply(seq_len(nrow(first)), function(k)
      list(line = first$line[[k]], rank = 0L, chunk = first$chunk[[k]], target = NA_character_)),
    lapply(includes, function(e)
      list(line = e$line, rank = 1L, chunk = NA_integer_, target = e$target))
  )
  if (length(events) == 0L) {
    return(own[0, , drop = FALSE])
  }
  events <- events[order(vapply(events, function(e) e$line, integer(1)),
                         vapply(events, function(e) e$rank, integer(1)))]
  out <- list()
  for (e in events) {
    if (is.na(e$target)) {
      rows <- own[own$chunk == e$chunk, , drop = FALSE]
      # Quarto expands a shortcode inside the cell before the engine reads the chunk; keeping
      # its line would hand the parser text the engine never sees.
      rows <- rows[!vapply(rows$code, spliced_line, logical(1)), , drop = FALSE]
      out[[length(out) + 1L]] <- rows
    } else if (!e$target %in% active) {
      out[[length(out) + 1L]] <- document_chunks(
        e$target, entry_dir, project_root, c(active, normalizePath(path)), TRUE)
    }
  }
  do.call(rbind, out)
}

sources <- list.files(reports_dir, pattern = "[.](qmd|Rmd|R)$", recursive = TRUE, full.names = TRUE)
root <- sub("/$", "", gsub("\\", "/", tools::file_path_as_absolute(reports_dir), fixed = TRUE))
norm <- function(path) normalizePath(path)
rel_of <- function(path) {
  slashed <- gsub("\\", "/", path, fixed = TRUE)
  # the separator is required after the root, so a sibling whose name merely starts with
  # the root's (`../reports2/…`) is not relabelled into the reports tree
  if (startsWith(slashed, paste0(root, "/"))) {
    substring(slashed, nchar(root) + 2L)
  } else {
    slashed
  }
}

# A rendered document is a source Quarto would render on its own: a leading underscore marks a
# partial that only enters a document through an include. Each rendered document carries the
# aliases of its chunks through that document alone; a document that includes no source with a
# binding cannot see one another document binds.
rendered <- sources[!startsWith(basename(sources), "_")]

# A `/`-led include resolves against the Quarto project's directory, which is the directory
# holding the document's `_quarto.yml` — each report family is its own project — not the
# directory the gate was pointed at, which can span families (base.ts:224-235 rootDir). The
# nearest `_quarto.yml` at or above the document is that directory; the gate's own root is the
# fallback when none is found between the document and it.
project_root_of <- function(doc) {
  slashed <- gsub("\\", "/", normalizePath(dirname(doc)), fixed = TRUE)
  repeat {
    if (file.exists(file.path(slashed, "_quarto.yml"))) {
      return(slashed)
    }
    parent <- dirname(slashed)
    if (identical(parent, slashed) || !startsWith(parent, root)) {
      return(root)
    }
    slashed <- parent
  }
}

rows <- list()
seen <- character()
for (doc in c(rendered, setdiff(sources, rendered))) {
  # A file already reached through another root is read within that root, where its setting sits
  # in a real chunk order; only a source no root reaches is read on its own.
  if (norm(doc) %in% seen) next
  seq <- document_chunks(doc, dirname(doc), project_root_of(doc), character(), FALSE)
  if (is.data.frame(seq) && nrow(seq) > 0L) seen <- c(seen, norm(unique(seq$file)))
  if (!is.data.frame(seq) || nrow(seq) == 0L) next
  # Chunks run in assembled order; each keeps the aliases bound up to and including itself.
  key <- paste(seq$file, seq$chunk)
  rl <- rle(key)
  starts <- cumsum(c(1L, head(rl$lengths, -1L)))
  aliases <- character()
  for (b in seq_along(rl$lengths)) {
    block <- seq[starts[[b]]:(starts[[b]] + rl$lengths[[b]] - 1L), , drop = FALSE]
    rel <- rel_of(block$file[[1L]])
    code <- block$code
    fileline <- block$line
    tree <- parse_chunk_trees(code, sprintf("%s, chunk %d", rel, block$chunk[[1L]]))
    aliases <- union(aliases, opts_chunk_aliases(tree$expressions))
    for (i in seq_along(tree$expressions)) {
      ref <- tree$references[[i]]
      if (is.null(ref)) next
      values <- error_values_of(tree$expressions[[i]], aliases)
      for (value in values) {
        rows[[length(rows) + 1L]] <- data.frame(
          file = rel,
          line = fileline[[ref[1]]],
          value = paste(deparse(value), collapse = " "),
          keeps_halt = chunk_error_keeps_halt(value),
          stringsAsFactors = FALSE
        )
      }
    }
  }
}

sets <- if (length(rows) == 0L) {
  data.frame(file = character(), line = integer(), value = character(),
    keeps_halt = logical(), stringsAsFactors = FALSE)
} else {
  do.call(rbind, rows)
}
# One setting can stand in several rendered documents through a shared include; a single row
# names it, since a reader opens one file and line whichever render reads it.
if (nrow(sets) > 0L) {
  sets <- sets[!duplicated(sets[, c("file", "line", "value")]), , drop = FALSE]
}
sets <- sets[order(sets$file, sets$line), ]

# Written through a binary connection with the line feed pinned, since R's text-mode
# writer ends lines with CR LF on Windows.
connection <- file(sets_out, open = "wb")
on.exit(close(connection), add = TRUE)
write.table(sets, connection, sep = "\t", eol = "\n", quote = FALSE, row.names = FALSE)
close(connection)
on.exit()

cat(sprintf("%d chunk-option error setting(s), %d of them discarding the halt\n",
  nrow(sets), sum(!sets$keeps_halt)))
