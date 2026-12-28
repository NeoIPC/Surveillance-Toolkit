# The R code of the reports' documents, read the way a render reads it.
#
# Sourced, not run. Three readers need exactly this: the call-surface collector in
# scripts/Get-ReportNeoipcrCalls.R, the halt gate's reader of chunk options set from within R
# (scripts/Get-ReportChunkErrorSets.R), and the test that asserts a report's guard chunk runs
# first. One reading of knitr's chunk rules and of R's parse data keeps the three from
# drifting apart. Besides the R code of one document, this module expands a rendered document's
# `{{< include >}}` shortcodes into the order a render runs its chunks, which a check reading
# chunk order needs; the halt gate's own detection of a chunk option that discards the halt, and
# of a knitr output-hook removal, stay in that gate's reader, where only it needs them.
#
# The chunks come from knitr's own patterns, all_patterns$md$chunk.begin and $chunk.end,
# whose first group is the engine name; only R chunks are read, and a chunk is closed by a
# fence of the run length it opened with, as knitr binds them. Inline R
# (all_patterns$md$inline.code) is read too, since a render runs it. Reading every R chunk
# a document defines is wider than the render's own set: a chunk whose pipe options name
# another engine or ask for eval: false is never run, and is read here anyway, which can
# name something no render executes. That is the safe direction for a check. Against the
# engine the reader takes too little in three places, named once here and referred to by
# number below:
#   1. a malformed document where a non-R chunk's header is followed by another chunk header
#      with no closing fence between them — this reader folds them into one chunk and reads
#      neither, where knitr ends the first chunk at the second header; no report reaches it,
#      since each closes every fence and defines no non-R chunk;
#   2. knitr's multi-line block option, `key: !expr |` with the expression on the lines below,
#      which is not read as an expression;
#   3. an inline `r` span written across lines, which is read from neither line.
# Each extracted line keeps the number it had in its file, so a finding names the file and the
# line a reader opens. Every row carries an `inline` column, TRUE where one of the two inline-span
# branches added it and FALSE for a chunk's own code, a chunk header's options, and a `.R` file's
# lines. The over-read of point 1 and the inline read include an inline span standing in prose or
# the YAML header, and a render does run those, its header's spans first: knitr reads the header as
# text like any other and evaluates its spans in document order. An inline span, though, is no
# chunk — its error is never typeset (it halts the render even under `execute: error: true`), so it
# cannot reach the chunk store the halt guard protects; `inline` lets a consumer take the first
# chunk row without dropping these spans, which would narrow the over-read.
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
# A line that names another chunk (`<<label>>`), in whose place knitr runs that chunk's code. The
# line itself is no R, and the code it stands for is read where that chunk is written, so the line
# is read as empty.
chunk_reference <- md_patterns$ref.chunk

# Quarto rewrites its own inline form, a language between the opening backticks and a
# space (`{r} expr`), into knitr's before the document reaches knitr, so the engine runs
# it. The expression runs to the next backtick and may not hold one.
quarto_inline <- "(^|[^`])`[{]r}([ \\t][^`]+)`"

# A chunk header's options and a block option written with `!expr` are read as R, at the
# header's line and the option's line. knitr recognizes a block option only on a chunk's first
# body line, at column 1 and followed by a space (xfun's divide_chunk), so a `#|` line written
# elsewhere is R the engine reads as a comment; this reader reads those too, which can name a
# call no render evaluates — the safe over-read. The block-option form it does not read is
# under-read 2 of the header: knitr's multi-line `key: !expr |` with the expression below.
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
      inline = rep(FALSE, length(lines)), stringsAsFactors = FALSE))
  }
  code <- character()
  line <- integer()
  chunk_id <- integer()
  inline_row <- logical()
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
        code <- c(code, if (grepl(chunk_reference, text)) "" else text)
        line <- c(line, i)
        chunk_id <- c(chunk_id, this_chunk)
        inline_row <- c(inline_row, FALSE)
        if (grepl(block_option, text)) {
          expression_text <- block_expression_of(text)
          if (nzchar(expression_text) && is_r_text(expression_text)) {
            code <- c(code, expression_text)
            line <- c(line, i)
            chunk_id <- c(chunk_id, this_chunk)
            inline_row <- c(inline_row, FALSE)
          }
        }
      }
      next
    }
    # Inline R outside any chunk is a render's own code path, so a qualified call
    # there counts: a span `r neoipcr::foo()` runs as surely as one in a chunk. Each
    # span is read from the line it starts on; one written across lines is not taken,
    # under-read 3 of the header.
    if (!grepl(fence_open, text)) {
      for (span in regmatches(text, gregexpr(inline_code, text, perl = TRUE))[[1]]) {
        expression_text <- sub("^`r[ #]", "", span)
        expression_text <- sub("`$", "", expression_text)
        if (!nzchar(trimws(expression_text))) next
        this_chunk <- this_chunk + 1L
        code <- c(code, expression_text)
        line <- c(line, i)
        chunk_id <- c(chunk_id, this_chunk)
        inline_row <- c(inline_row, TRUE)
      }
      for (found in regmatches(text, gregexpr(quarto_inline, text, perl = TRUE))[[1]]) {
        expression_text <- trimws(sub("`$", "", sub("^.*`[{]r}[ \t]*", "", found)))
        if (!nzchar(expression_text)) next
        this_chunk <- this_chunk + 1L
        code <- c(code, expression_text)
        line <- c(line, i)
        chunk_id <- c(chunk_id, this_chunk)
        inline_row <- c(inline_row, TRUE)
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
          inline_row <- c(inline_row, FALSE)
        }
      }
    }
  }
  data.frame(code = code, line = line, chunk = chunk_id, inline = inline_row,
    stringsAsFactors = FALSE)
}

# The parse data of one chunk's code, with R's own error text when it does not parse.
# `where` names the document and the chunk, which is what a reader needs to open the
# place; NULL when the chunk holds nothing parseable.
parse_chunk <- function(code, where) {
  parsed <- tryCatch(
    parse(text = code, keep.source = TRUE),
    error = function(e) rlang::abort(sprintf("%s: %s", where, conditionMessage(e)))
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
    error = function(e) rlang::abort(sprintf("%s: %s", where, conditionMessage(e)))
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
#     (include-standalone.ts:47-52). Quarto splices a target's RAW text verbatim, recursing only
#     into `{{< include >}}` shortcodes within it: it parses no `.qmd` target into cells here, so an
#     `.R`, `.qmd`, or `.md` target contributes its bare lines to the spliced text, and a bare line
#     that lands inside a code cell is code to the engine. The reader reads only a top-level `.R`
#     file's every line as code (its own stricter rule, not a Quarto behaviour) and a `.qmd` target's
#     fenced R chunks, so an `opts_chunk` alias bound on a spliced bare line that is neither — a `.qmd`
#     target's prose line, a top-level `.md` target's line — binds no alias the reader sees. That gap
#     is left to the render guard;
#   - a cell whose whole verbatim carries the marker fence ` ```{shortcodes = false} ` is skipped
#     for the include scan, wherever the marker sits in the cell (base.ts:356-361);
#   - the expansion runs before the R engine reads the document, and Quarto looks for a shortcode
#     in every cell, an ordinary code cell among them (base.ts:356-396 `processMarkdownIncludes`),
#     so one standing inside a code cell is expanded into that cell's own code and the engine runs
#     the target's lines there. The reader splices them after all of the cell's own lines, so an alias
#     the target binds cannot reach a setting that already stands earlier in that cell. That gap is
#     left to the render guard, as is the one above. The reader drops the raw shortcode line, since
#     keeping it would hand the parser text the engine never sees.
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

# Lines eligible to be read as a root document's include shortcodes. Quarto walks the document
# into cells and skips the include scan for a cell whose whole verbatim carries the marker fence
# ` ```{shortcodes = false} ` — an unanchored `\s*` search over the cell, not its opening fence
# (base.ts:356-361). So a line is ineligible exactly when the cell it falls in carries that
# marker somewhere. Quarto's match needs `shortcodes` to follow the fence and `{` with nothing but
# whitespace between, so ` ```{r, shortcodes = false} ` is NOT skipped — the engine name sits where the
# match needs `shortcodes` — and neither ` ```{r, shortcodes = FALSE} ` (case is significant, `FALSE`
# is not `false`) nor a `#| shortcodes: false` chunk option (the marker matches `=`, not `:`).
# The cells are Quarto's own, walked by breakQuartoMd's rules (break-quarto-md.ts:44-249): YAML
# front matter, a block-shortcode directive, a `{lang}` code cell, and the markdown between them.
# A plain or ` ```markdown ` fence does NOT open a cell of its own — it only toggles the code
# state INSIDE the surrounding markdown cell, so the fence and everything up to its matching
# close stay one cell with the prose around them. A code cell opens only on a `{lang}` fence and,
# like a region, closes only on a bare fence of the SAME run length; a bare longer fence standing
# inside a shorter one's region is text, not a close. A reader that opened a cell on any backtick
# fence and closed on a longer one would split one markdown cell at a 4-backtick line inside a
# 3-backtick region and expand an include the marker should have skipped with it. A region fence
# opens with no leading space (`/^```/`) while every close tolerates it (`/^\s*(```+)\s*$/`), as in
# the source.
non_marker_regex <- "\\s*```\\s*\\{\\s*shortcodes\\s*=\\s*false\\s*\\}"
non_cell_open_regex <- "^\\s*(`{3,})\\s*\\{[=A-Za-z][=A-Za-z0-9._]*( *[ ,].*)?\\}\\s*$"
non_region_open_regex <- "^```"
non_fence_close_regex <- "^\\s*(`{3,})\\s*$"
non_yaml_regex <- "^---\\s*$"
non_run_ticks <- function(line) {
  token <- sub(" .*", "", line, perl = TRUE)
  if (is.na(token)) token <- ""
  nchar(gsub("[^`]", "", token, perl = TRUE))
}
non_fence_len <- function(line, fence_regex) {
  hit <- regmatches(line, regexec(fence_regex, line, perl = TRUE))[[1]]
  if (length(hit) < 2L) 0L else nchar(hit[[2]])
}
# Give every line the Quarto cell it falls in, following breakQuartoMd's state machine. The
# current markdown cell, the front-matter cell while in it, and the code cell while in it are
# each one cell id; a directive and a front-matter span are cells of their own.
quarto_cell_of <- function(lines) {
  cell <- integer(length(lines))
  cid <- 0L
  markdown <- NA_integer_
  front_matter <- NA_integer_
  code_cell <- NA_integer_
  in_yaml <- FALSE
  in_code_cell <- FALSE
  fence <- 0L
  next_id <- function() { cid <<- cid + 1L; cid }
  close_markdown <- function() markdown <<- NA_integer_
  current <- function(i) {
    if (in_code_cell) {
      code_cell
    } else if (in_yaml) {
      front_matter
    } else {
      if (is.na(markdown)) markdown <<- next_id()
      markdown
    }
  }
  for (i in seq_along(lines)) {
    line <- lines[[i]]
    plain <- !in_code_cell && fence == 0L && !in_yaml
    # A `---` fenced by whitespace-only lines on both sides is a horizontal rule, not the start
    # of front matter; inside front matter a bare `---` always closes it (skipHRs is off).
    front_matter_delim <- grepl(non_yaml_regex, line, perl = TRUE) && !in_code_cell && fence == 0L
    front_matter_delim <- front_matter_delim &&
      (!plain || !(i > 1L && i < length(lines) &&
        !nzchar(trimws(lines[[i - 1L]])) && !nzchar(trimws(lines[[i + 1L]]))))
    if (front_matter_delim) {
      if (in_yaml) {
        cell[[i]] <- front_matter
        in_yaml <- FALSE
      } else {
        close_markdown()
        front_matter <- next_id()
        cell[[i]] <- front_matter
        in_yaml <- TRUE
      }
      next
    }
    if (plain && grepl(include_block_regex, line, perl = TRUE)) {
      close_markdown()
      cell[[i]] <- next_id()
      next
    }
    cell_open <- non_fence_len(line, non_cell_open_regex)
    if (plain && cell_open > 0L) {
      close_markdown()
      code_cell <- next_id()
      cell[[i]] <- code_cell
      in_code_cell <- TRUE
      fence <- cell_open
      next
    }
    closed <- non_fence_len(line, non_fence_close_regex)
    if (fence > 0L && closed == fence) {
      cell[[i]] <- if (in_code_cell) code_cell else current(i)
      if (in_code_cell) in_code_cell <- FALSE
      fence <- 0L
      next
    }
    if (fence == 0L && grepl(non_region_open_regex, line)) {
      fence <- non_run_ticks(line)
      cell[[i]] <- current(i)
      next
    }
    cell[[i]] <- current(i)
  }
  cell
}
non_include_mask <- function(lines) {
  eligible <- rep(TRUE, length(lines))
  cell <- quarto_cell_of(lines)
  for (id in unique(cell[cell > 0L])) {
    idx <- which(cell == id)
    if (grepl(non_marker_regex, paste(lines[idx], collapse = "\n"), perl = TRUE)) {
      eligible[idx] <- FALSE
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

# A `/`-led include resolves against the Quarto project's directory — each report family is its
# own project — not the directory the gate was pointed at, which can span families
# (base.ts:224-235 rootDir). That directory is the nearest one at or above the document holding a
# `_quarto.yml`, and no higher than the gate's root: absent such a directory in that range the
# gate's root is used, so a `/`-led include is never resolved above the tree the gate was pointed at.
project_root_of <- function(doc, root) {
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
