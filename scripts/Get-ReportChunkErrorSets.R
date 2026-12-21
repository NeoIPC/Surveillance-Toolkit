#!/usr/bin/env Rscript
# Writes the places a report's R code sets the chunk option `error` from within R that this
# reader reads, as a tab-separated file: the document, the line the statement starts on, the
# value as R prints it, whether that value keeps the render's halt, and the kind of finding —
# `chunk-option` or `knit-hooks`. R can reach the knitr option store by forms no static reader
# exhausts (an alias of an alias, `eval(parse(...))`, a `get("opts_chunk")`); every report
# replaces knitr's `error` output hook in its first rendered chunk (reports/common/error-halt-guard.R),
# which stops the render whenever an error would be typeset, whatever the route the option
# reached. This static gate is CI's early warning, so a fix reaches the author before the render
# guard would.
# The `knit-hooks` kind is a write to that guard's own `error` hook. The gate flags each form it can
# read as it reads opts_chunk — bare, as `knitr::knit_hooks`, through a name bound to the table
# or handed to do.call (bare, or qualified as `base::do.call` / `base:::do.call`) or rlang::exec, in a
# shared helper `.R` as surely as in a chunk. The hook method is read reached by `$` — its name spelled
# out or abbreviated, as R's `$` matching on the plain list resolves it at run time — or by the `[[`
# index R reads as `$` (`knit_hooks[["set"]]`, further arguments beside the index included, and the
# position in the store's pinned method order read as the name it stands for), a grouping
# parenthesis around the access, its receiver, a method alias's source, or a `do.call` `what` unwrapped
# (`(knit_hooks$set)(error = f)`), or a bare method name under `with`, whose two arguments are matched
# by their names (`with(expr = set(error = f), data = knit_hooks)`) as by position; a chained binding
# `a <- b <- knitr::knit_hooks`
# binds both names, as `knitr_aliases` reads a binding whose right side is itself an assignment. The
# forms that get past the guard are: `$set` taking an `error` or an `evaluate` or a whole hook table
# that carries one back (`$set(knitr::hooks_markdown())`); `$restore` (resets every hook, the guard
# among them); `$append` naming an `error` or an `evaluate` or handed a whole hook table (merging into
# the `error` slot turns the function hook into a list, so an erroring render fails with "attempt to
# apply non-function" instead of halting on the guard); and any knitr `render_*` or `stitch` route —
# qualified, bare by an export name, or reached through a name bound to it — which reinstalls that
# output format's hook set, knitr's default `error` among it; the stitch routes additionally run the
# option store's and the hook store's `restore()` on their way out, the guard's hook among what they
# reset. A `$delete` naming the `error` or the `evaluate` hook is flagged as a hook write, though it
# is no way past: with `error` gone the next error halts the render on "attempt to apply
# non-function", and with `evaluate` gone the engine's own call fails on the next chunk (measured
# "could not find function \"evaluate\"") — the render dies either way, and the write is what a reader
# wants to see. A write to another hook
# (`chunk`, `warning`, `message`) is legitimate report code and is not a finding.
# `reports/common/error-halt-guard.R` installs the guard and is exempt by path, named once as
# `guard_file`; every other write is flagged until reviewed. This reader cannot exhaust every form, and
# the forms it misses split two ways. A route that only sets the `error` OPTION and leaves the guard's
# hook standing — an option write inside `eval(parse(...))`, an option alias bound so deeply it cannot be
# traced — is undone by the guard, which still halts that error. A route that removes the guard's own
# hook, however, is caught nowhere: the render guard goes with it and nothing halts the error. The gate
# reads a hook write reached on the table itself, on a name bound directly to it or to a method, or
# through the `[[` index by its string, exactly or under a named `exact = FALSE`, or by its position
# in the store's pinned method order
# (`knitr::knit_hooks[[2]]` is `$set`, on the order the settings test pins against knitr), a
# parenthesized head, `with` read by its argument names, or a chained binding; four routes slip past
# that reading and stay uncaught: (1) a name bound to `knit_hooks$set` handed to `do.call` or `rlang::exec`
# (`s <- knitr::knit_hooks$set; do.call(s, list(error = f))`), (2) a method reached through another bound name
# (`kh <- knitr::knit_hooks; s <- kh$set; s(error = f)`), (3) a table alias copied by a later plain binding
# (`kh <- knitr::knit_hooks; a <- kh; a$set(error = f)`, whose right side is a name, not a nested
# assignment), (4) a hook table bound as a function's default argument and used in its body
# (`f <- function(tbl = knitr::knit_hooks) tbl$set(error = f)`); reading route 4 would take a
# function's formals as bindings in its body and flag a defaulted table set to some other hook.
# That is
# why the gate flags every hook write it can read: each unread route that replaces the guard's hook is a
# render that halts nowhere.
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
# the one call it is. The documents, and the order a render runs their chunks once a document's
# `{{< include >}}` shortcodes are expanded, come from scripts/report-r-code.R, shared with the
# call-surface collector and the guard-order test, so all three take the same R code and the same
# chunk order out of a document.

args <- commandArgs(trailingOnly = TRUE)
if (length(args) < 2L) {
  rlang::abort("usage: Rscript --vanilla scripts/Get-ReportChunkErrorSets.R <reports-dir> <sets.tsv>")
}
# Normalized once, forward-slashed, so a relative reports directory given at the call site resolves
# against the working directory into the same absolute path every source carries back: the guard-file
# exemption below compares a source's path relative to this root, and a relative root left unnormalized
# would make no source match that root, flagging the guard file the path exempts.
reports_dir <- sub("/$", "", gsub("\\", "/", normalizePath(args[[1]], winslash = "/", mustWork = FALSE), fixed = TRUE))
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
  text <- trimws(paste(deparse(value), collapse = ""))
  # R's own false, read case-sensitively: the constant `FALSE` and the name `F` base R binds to it. A name
  # such as `f` is a name, not R's false: base R binds `F` but never `f`, so a
  # chunk can write `f <- TRUE` and set `error = f`, and mistaking the name for false here
  # would hide the opt-out. Any name the render resolves is left to the safe default below.
  if (text %in% c("FALSE", "F")) {
    return(TRUE)
  }
  # A bare number, with or without R's integer suffix, is evaluate's stop_on_error. Only the
  # suffix is read case-insensitively, so `2L` and `2l` both give the number 2.
  if (grepl("^[0-9]+[lL]?$", text)) {
    return(as.numeric(sub("[lL]$", "", text)) == 2)
  }
  FALSE
}

# The expression inside a grouping parenthesis: R parses `(x)` as a call to `(` holding `x`, and
# evaluation strips that parenthesis, so a receiver, an alias's source, or a `do.call` `what` held
# in one reaches exactly what the unwrapped expression reaches. The reader takes what a parenthesis
# holds before it reads the shape around it.
unwrap_parens <- function(expr) {
  while (is.call(expr) && length(expr) == 2L && is.symbol(expr[[1]]) &&
    identical(as.character(expr[[1]]), "(")) {
    expr <- expr[[2]]
  }
  expr
}

# Whether an expression is one of knitr's option or hook tables — opts_chunk or knit_hooks: the
# bare symbol, or `knitr::name` / `knitr:::name`, a grouping parenthesis around either included.
knitr_table <- function(expr, which = c("opts_chunk", "knit_hooks")) {
  which <- match.arg(which)
  expr <- unwrap_parens(expr)
  identical(as.character(expr), which) ||
    (is.call(expr) && length(expr) == 3L && is.symbol(expr[[1]]) &&
      as.character(expr[[1]]) %in% c("::", ":::") &&
      identical(as.character(expr[[3]]), which))
}
opts_chunk_table <- function(expr) knitr_table(expr, "opts_chunk")

# Whether an expression stands as one of the tables — the table itself, a parenthesis around it, or
# a name bound to it — which is what the receiver of a hook or option write must be for the write to
# reach the render.
receiver_is <- function(expr, aliases, which) {
  expr <- unwrap_parens(expr)
  knitr_table(expr, which) ||
    (is.symbol(expr) && as.character(expr) %in% aliases)
}

# The names a chunk's code binds to one of knitr's tables with `<-`, `<<-`, or `=`, so that a set
# made through one is read as surely as one written on the table itself: `opts_chunk` and
# `knit_hooks` are bundles of closures over one environment, which no binding operator severs,
# so an alias reaches the very store or hook set the render reads.
knitr_aliases <- function(expressions, which = c("opts_chunk", "knit_hooks")) {
  found <- character()
  scan <- function(e) {
    force(e)
    if (!is.call(e)) return()
    callee <- e[[1]]
    # An assignment reaches here as a call; `=` and `<-` are ordinary names, so a document can hold a
    # call to them on fewer arguments than an assignment's two — `` `<-`(y) ``, `` `=`() `` — which parses
    # though R refuses it when run ("incorrect number of arguments to \"<-\""), leaving no right-hand side
    # for the reader. A binding to a table needs all three slots, so the walk steps over anything shorter
    # rather than indexing a slot the call does not have.
    if (is.symbol(callee) && as.character(callee) %in% c("<-", "<<-", "=") && length(e) == 3L) {
      lhs <- e[[2]]
      if (is.symbol(lhs) && knitr_table(assigned_value(e[[3]]), which)) {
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
opts_chunk_aliases <- function(expressions) knitr_aliases(expressions, "opts_chunk")

# The value a binding operator assigns, following a chained binding written in one statement: R parses
# `a <- b <- knitr::knit_hooks` as `a <- (b <- knitr::knit_hooks)`, so the right side of the outer
# binding is itself an assignment whose value is the table, and both `a` and `b` bind to it. A later
# `a <- b` on a line of its own, where the right side is a plain name rather than a nested assignment,
# is an alias of an alias — the wider route the file header names as uncaught — and is deliberately not
# followed here.
assigned_value <- function(rhs) {
  while (is.call(rhs) && length(rhs) == 3L && is.symbol(rhs[[1]])) {
    op <- as.character(rhs[[1]])
    if (op %in% c("<-", "<<-", "=")) {
      rhs <- rhs[[3]]
    } else {
      break
    }
  }
  rhs
}

# Whether a call's head is `do.call`: a bare `do.call`, or qualified as `base::do.call` or
# `base:::do.call`, so a call spelled with its namespace is read as surely as the bare one. `exec` is read
# bare and as `rlang::exec`; `rlang:::exec` is not a route the reader follows.
do_call_head <- function(callee) {
  (is.symbol(callee) && identical(as.character(callee), "do.call")) ||
    (is.call(callee) && length(callee) == 3L && is.symbol(callee[[1]]) &&
      as.character(callee[[1]]) %in% c("::", ":::") &&
      identical(as.character(callee[[2]]), "base") &&
      identical(as.character(callee[[3]]), "do.call"))
}

# Whether a call's head is `with`: bare, or qualified as `base::with` or `base:::with`.
with_head_is <- function(callee) {
  (is.symbol(callee) && identical(as.character(callee), "with")) ||
    (is.call(callee) && length(callee) == 3L && is.symbol(callee[[1]]) &&
      as.character(callee[[1]]) %in% c("::", ":::") &&
      identical(as.character(callee[[2]]), "base") &&
      identical(as.character(callee[[3]]), "with"))
}

# The slots of a `with` call that hold its `data` and `expr` arguments. R fills a call's formals
# with the unnamed arguments in order and matches the named ones by name, uniquely abbreviated
# names included, so `with(expr = set(error = f), data = knitr::knit_hooks)` passes the table in
# the third slot and the body in the second, and `with(knitr::knit_hooks, e = set(...))` fills
# `data` from the first positional. Each label is resolved to a slot number or NA when the call
# leaves it out; slot 1, the head itself, never counts as an argument.
with_arg_slots <- function(call, labels = c("data", "expr")) {
  nm <- names(call)
  if (is.null(nm)) {
    nm <- rep(NA_character_, length(call))
  }
  named <- which(!is.na(nm) & nzchar(nm))
  out <- rep(NA_integer_, length(labels))
  claimed <- integer()
  # An exact name claims its label before any abbreviation, so one name cannot answer to two
  # labels through the partial pass.
  for (i in seq_along(labels)) {
    exact <- setdiff(named[!is.na(match(nm[named], labels[[i]]))], claimed)
    if (length(exact)) {
      out[[i]] <- exact[[1L]]
      claimed <- c(claimed, out[[i]])
    }
  }
  for (i in seq_along(labels)) {
    if (!is.na(out[[i]])) {
      next
    }
    cand <- setdiff(named, claimed)
    pref <- cand[vapply(cand, function(n) {
      # R matches an abbreviated name only when it prefixes exactly one formal; one prefixing
      # several is refused at run time, so the reader leaves it unresolved too.
      identical(substr(labels[[i]], 1L, nchar(n)), n) &&
        sum(startsWith(labels, n)) == 1L
    }, logical(1))]
    if (length(pref)) {
      out[[i]] <- pref[[1L]]
      claimed <- c(claimed, out[[i]])
    }
  }
  unnamed <- setdiff(which(is.na(nm) | !nzchar(nm)), 1L)
  next_unnamed <- 1L
  for (i in seq_along(labels)) {
    if (is.na(out[[i]]) && next_unnamed <= length(unnamed)) {
      out[[i]] <- unnamed[[next_unnamed]]
      next_unnamed <- next_unnamed + 1L
    }
  }
  names(out) <- labels
  as.list(out)
}

# knitr's `render_*` and `stitch` namespace exports, the set on the knitr release this pins (1.52, whose
# exports the settings test compares against the live `getNamespaceExports("knitr")`). The `render_*`
# names are matched by exact name: a bare `render_markdown()` reinstalls knitr's hooks, but a report's
# own helper that shares the prefix, `render_outlier_section`, is no such call and must stay unflagged.
# The `stitch` exports belong here for the same reason and one more of their own: they render a report
# through a temporary file and, on their way out, run `opts_chunk$restore()` and `knit_hooks$restore()`
# (measured on knitr 1.52, the function bodies as `deparse` prints them) — the guard's hook gone, the
# report's chunk options reset, for every chunk the caller renders afterwards.
knitr_render_names <- c(
  "render_asciidoc", "render_html", "render_jekyll", "render_latex", "render_listings",
  "render_markdown", "render_rst", "render_sweave", "render_textile", "render_typst",
  "stitch", "stitch_rhtml", "stitch_rmd"
)

# Whether an expression names a knitr render route, which reinstalls the whole hook set of its output
# format, the guard's `error` among them: qualified as `knitr::render_*` / `knitr:::render_*` or the
# `knitr::stitch` family (the namespace scopes the prefix, so any name under it is knitr's), a bare
# symbol that is one of knitr's export names, or a name in `aliases` bound to such a route. The export
# names need the exact list because, unlike the qualified form, a bare name carries no namespace to say
# whose it is.
knitr_render_call <- function(expr, aliases = character()) {
  if (is.symbol(expr)) {
    return(as.character(expr) %in% c(knitr_render_names, aliases))
  }
  is.call(expr) && length(expr) == 3L && is.symbol(expr[[1]]) &&
    as.character(expr[[1]]) %in% c("::", ":::") &&
    identical(as.character(expr[[2]]), "knitr") &&
    (isTRUE(grepl("^render_", as.character(expr[[3]]))) ||
      startsWith(as.character(expr[[3]]), "stitch"))
}

# The names a chunk binds to a render route with `<-`, `<<-`, or `=`, so `r <- knitr::render_markdown`
# followed by `r()` is read as the render it is; a name bound to a bare export name is captured too.
knitr_render_aliases <- function(expressions) {
  found <- character()
  scan <- function(e) {
    if (!is.call(e)) return()
    callee <- e[[1]]
    # As in `knitr_aliases`: a `<-`/`=`/`<<-` shorter than a real assignment has no right-hand side to
    # read, so it steps over rather than indexing a slot the call does not have.
    if (is.symbol(callee) && as.character(callee) %in% c("<-", "<<-", "=") && length(e) == 3L) {
      lhs <- e[[2]]
      if (is.symbol(lhs) && knitr_render_call(assigned_value(e[[3]]))) {
        found[[length(found) + 1L]] <<- as.character(lhs)
      }
    }
    kids <- as.list(e)
    for (slot in seq_along(kids)) {
      if (identical(kids[[slot]], quote(expr=))) next
      scan(kids[[slot]])
    }
  }
  for (i in seq_along(expressions)) scan(expressions[[i]])
  unique(found)
}

# The names a chunk binds to one of knitr's hook methods with `<-`, `<<-`, or `=`, so that a method
# called through such a name — `s <- knitr::knit_hooks$set` then `s(error = ...)`, or
# `r <- knit_hooks$restore` then `r()` — is read as surely as a write on the table itself. Each
# method is a closure over the store the render reads, so calling it reaches that store. The result is
# keyed "<store>:<method>" and each key holds the names bound to that method, so several names bound to
# one method are all kept. Only a name bound to the method reached on the table itself
# (`knit_hooks$set`, an alias of it) is captured; a name bound to a method reached through another bound
# name (`kh <- knitr::knit_hooks; s <- kh$set; s(error = f)`) or handed to `do.call`/`rlang::exec` under
# such a name (`s <- knitr::knit_hooks$set; do.call(s, list(error = f))`) is a hook route the header names
# as caught nowhere.
knitr_method_aliases <- function(expressions) {
  found <- list()
  mark <- function(name, store, method) {
    key <- paste0(store, ":", method)
    current <- if (is.character(found[[key]])) found[[key]] else character()
    found[[key]] <<- unique(c(current, name))
  }
  method_access <- function(e, store) {
    # The method name the right side reaches on the given table — `$set`, `[["set"]]` with further
    # arguments beside the index, the numeric `[[2]]`, a grouping parenthesis around the access — or
    # NA when it reaches no method on that table. A computed index names no method, and neither does
    # a name matching none or an index the run rejects. The receiver is read on the unwrapped node,
    # as the parenthesis stands outside the access.
    e <- unwrap_parens(e)
    reached <- hook_method_of(e)
    if (is.na(reached)) {
      return(NA_character_)
    }
    if (receiver_is(e[[2L]], character(), store)) reached else NA_character_
  }
  scan <- function(e) {
    force(e)
    if (!is.call(e)) return()
    callee <- e[[1]]
    if (is.symbol(callee) && as.character(callee) %in% c("<-", "<<-", "=") && length(e) == 3L) {
      lhs <- e[[2]]
      rhs <- assigned_value(e[[3]])
      if (is.symbol(lhs)) {
        for (store in c("opts_chunk", "knit_hooks")) {
          reached <- method_access(rhs, store)
          if (!is.na(reached)) {
            mark(as.character(lhs), store, reached)
          }
        }
      }
    }
    kids <- as.list(e)
    for (slot in seq_along(kids)) {
      if (identical(kids[[slot]], quote(expr=))) next
      scan(kids[[slot]])
    }
  }
  for (i in seq_along(expressions)) scan(expressions[[i]])
  found
}

# Whether a callee symbol is a name bound to the given method on the given knitr table.
method_alias_call <- function(method_aliases, symbol_name, store, method) {
  key <- paste0(store, ":", method)
  !is.null(method_aliases[[key]]) && symbol_name %in% method_aliases[[key]]
}

# Whether an expression is one of knitr's tables reached by the `$method` or `[["method"]]` access, on
# the table itself or a name bound to it, a grouping parenthesis around the access or the receiver
# included, so it can be read whether called directly or handed to do.call or rlang::exec. `method` is
# the slot name the gate reads: `$set` and `$restore` on opts_chunk, `$set`, `$restore`, `$append`, and
# `$delete` on knit_hooks. In knitr 1.52 both tables expose the same methods (get, set, delete, append,
# merge, restore, lock), so opts_chunk is not limited to `$set`; `opts_chunk_restore_of` reads the
# opts_chunk `$restore` route, and the knit_hooks `$append` is read in `knit_hooks_bypass_of`.
knitr_receiver <- function(node, aliases, method, which = c("opts_chunk", "knit_hooks")) {
  node <- unwrap_parens(node)
  reached <- hook_method_of(node)
  !is.na(reached) && identical(reached, method) &&
    receiver_is(node[[2L]], aliases, which)
}
opts_chunk_set_receiver <- function(node, aliases) knitr_receiver(node, aliases, "set", "opts_chunk")

# The values one statement gives to `error`, whether the table is reached bare, as
# knitr::opts_chunk, through a name bound to it, or handed to do.call or rlang::exec. A
# literal list is read through to its `error`; a single unnamed argument that is not a
# literal is read as the store's value, since the reader cannot tell which options it holds
# and a miss publishes an error.
error_values_of <- function(expr, aliases = character(), opts_m = list()) {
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
  # The values a `with` body hands to the store's own `set`: a call on the bare method name —
  # `set(error = TRUE)`, grouped as `(set)(error = TRUE)` — whose `error` reads exactly as on the
  # direct call. A qualified or aliased `set` in the body is the ordinary walk's to find.
  body_set_values <- function(body) {
    inner <- list()
    scan <- function(b) {
      if (!is.call(b)) {
        return()
      }
      hd <- unwrap_parens(b[[1L]])
      if (is.symbol(hd) && identical(as.character(hd), "set")) {
        inner <<- c(inner, named_error(b), single_unnamed(b))
      }
      kids <- as.list(b)
      for (slot in seq_along(kids)) {
        if (identical(kids[[slot]], quote(expr =))) {
          next
        }
        scan(kids[[slot]])
      }
    }
    scan(body)
    inner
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
    callee <- unwrap_parens(e[[1]])
    # A direct call: the receiver stands in the head at a `set`, reached by `$set`, the string
    # index `[["set"]]`, and possibly grouped in parentheses.
    reached_method <- hook_method_of(callee)
    if (!is.na(reached_method) && identical(reached_method, "set") &&
        receiver_is(callee[[2L]], aliases, "opts_chunk")) {
      out <- c(out, named_error(e), single_unnamed(e))
    }
    # `with(knitr::opts_chunk, <body>)` binds the store as the enclosing environment, so a bare
    # `set(...)` in the body calls the store's own method, the same write the direct call is; the
    # two arguments may also arrive under their names, in either order.
    if (with_head_is(callee)) {
      slots <- with_arg_slots(e)
      if (!is.na(slots$data) && !is.na(slots$expr) &&
          receiver_is(e[[slots$data]], aliases, "opts_chunk")) {
        out <- c(out, body_set_values(e[[slots$expr]]))
      }
    }
    # A name bound to the opts_chunk `$set` method, called directly: `oc <- knitr::opts_chunk$set`
    # then `oc(error = ...)`, read as the same setting on the store the render reads.
    if (is.symbol(callee) &&
        method_alias_call(opts_m, as.character(callee), "opts_chunk", "set")) {
      out <- c(out, named_error(e), single_unnamed(e))
    }
    # The receiver handed to do.call, the first positional argument or the one named `what`;
    # its arguments are the second positional, or the one named `args`. `quote` and `envir`
    # name other parameters and are not arguments of the call being made.
    if (do_call_head(callee)) {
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
      (is.call(callee) && length(callee) == 3L && identical(as.character(callee[[1]]), "::") &&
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

# Whether one statement calls knitr's `opts_chunk$restore()`, which resets the stored chunk options to
# knitr's defaults — `error` back to TRUE, undoing an option-level `error = FALSE`, the same option change
# as `opts_chunk$set(error = TRUE)` — and so is a chunk-option opt-out the gate flags. The halt stands in
# knitr's `error` output hook, which `opts_chunk$restore()` does not touch, so a guarded render still halts
# a later failing chunk; the gate flags the restore because it drops that option-level protection and, were
# the guard's hook absent, would leave a failing chunk's error to be typeset. It reads the method
# reached bare, `knitr::`/`knitr:::`-qualified, through a name bound to the table, through a name bound to
# the `restore` method, and handed to `do.call` or `rlang::exec`, as the `set` route is read above. Of
# opts_chunk's other methods, `merge` returns a merged list without reassigning the store the render reads
# and `lock` changes no value of its own; on knitr 1.52 it does not refuse later changes either — a locked
# store warns and applies them — so neither does it discard the halt nor hide a later write, and neither is
# read here; `delete` and
# `append` do not opt out either — they break the render (`delete("error")` leaves `options$error` NULL, and
# `append(error = TRUE)` makes a length-2 vector that the `&&` refuses), so a render with them never passes
# and no row is needed. Observed on knitr 1.52.
opts_chunk_restore_of <- function(expr, aliases, opts_m) {
  slot_names <- function(call) {
    nm <- names(call)
    if (is.null(nm)) rep(NA_character_, length(call)) else nm
  }
  is_unnamed <- function(nm) is.na(nm) || !nzchar(nm)
  walk <- function(e) {
    force(e)
    if (!is.call(e)) {
      return(FALSE)
    }
    callee <- e[[1]]
    # A direct `opts_chunk$restore(...)` call, on the table or a name bound to it.
    if (is.call(callee) && knitr_receiver(callee, aliases, "restore", "opts_chunk")) {
      return(TRUE)
    }
    # A name bound to the `opts_chunk$restore` method, called directly.
    if (is.symbol(callee) &&
      method_alias_call(opts_m, as.character(callee), "opts_chunk", "restore")) {
      return(TRUE)
    }
    # A restore handed to do.call: the receiver is the `what` argument, named or positional.
    if (do_call_head(callee)) {
      given <- slot_names(e)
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
      if (!is.na(what_slot) && knitr_receiver(e[[what_slot]], aliases, "restore", "opts_chunk")) {
        return(TRUE)
      }
    }
    # A restore handed to exec / rlang::exec: its function argument.
    exec_head <- (is.symbol(callee) && identical(as.character(callee), "exec")) ||
      (is.call(callee) && length(callee) == 3L && identical(as.character(callee[[1]]), "::") &&
        identical(as.character(callee[[2]]), "rlang") &&
        identical(as.character(callee[[3]]), "exec"))
    if (exec_head && length(e) >= 2L &&
      knitr_receiver(e[[2]], aliases, "restore", "opts_chunk")) {
      return(TRUE)
    }
    for (child in Filter(is.recursive, as.list(e))) {
      if (walk(child)) {
        return(TRUE)
      }
    }
    FALSE
  }
  walk(expr)
}

# The file that installs the render guard, exempted by path from the knit_hooks detector below.
# It writes the guard with `knit_hooks$set(error = ...)` on purpose; the gate exempts it alone,
# so any other write — a future helper's included — is flagged until someone reviews it and adds
# its own exemption. Named once, here; the file is read by its path relative to the reports root.
guard_file <- "common/error-halt-guard.R"

# The hook names a write to the store can reach the guard through. `error` is the guard's own output
# hook. `evaluate` belongs beside it because knitr's R chunk engine runs every chunk through the
# `evaluate` hook (`eng_r` on knitr 1.52 evaluates through `knit_hooks$get("evaluate")`): an evaluator
# that drops the failing chunk's error from its result leaves knitr nothing to send to the guard, and
# the document typesets without the guard's hook ever being called (measured on knitr 1.52, guard
# installed). Removing the hook instead halts the render on the next chunk, at the engine's own call
# (measured "could not find function \"evaluate\""); the write is flagged so a reader sees it either
# way.
guard_hook_keys <- c("error", "evaluate")

# A flagged hook name of a literal `list(...)`, as the opts_chunk reader reads it.
hooks_list_guard_key <- function(node) {
  nm <- names(node)
  if (is.null(nm)) {
    return(FALSE)
  }
  any(!is.na(nm) & nm %in% guard_hook_keys)
}
# Whether a call hands a flagged hook to the hooks table by a reading that can name it: a named
# `error` or `evaluate` argument, or a single unnamed literal list with such an element. A single
# unnamed non-literal argument is not proven to carry one here and this predicate does not name it, so
# it is not a way past on this reading alone; it is flagged instead by `hooks_args_reinstate`, which
# reads such a lone unnamed argument for the shape of a whole hook table. A literal list naming no
# flagged hook writes other hooks and is not a bypass either.
hooks_args_reach_guard_key <- function(node) {
  nm <- names(node)
  if (!is.null(nm) && any(!is.na(nm) & nm %in% guard_hook_keys)) {
    return(TRUE)
  }
  if (length(node) == 2L && (is.null(nm) || is.na(nm[[1L]]))) {
    arg <- node[[2]]
    return(is.call(arg) && identical(as.character(arg[[1]]), "list") && hooks_list_guard_key(arg))
  }
  FALSE
}
# Whether a `$delete` call names a flagged hook. `delete` takes one argument, `keys`; the call names
# the hook when that argument is the string "error" or "evaluate", or a literal vector or list naming
# one among them, as `c("plot", "error")` (which removes `error` alongside the others). The same
# argument reaches `delete` bare, `knit_hooks$delete("error")`, in `do.call`'s `args` (where a real
# removal takes `list("error")`, since `do.call` rejects a bare string as its second argument), and as
# `exec` / `rlang::exec`'s positional argument after the function. A name the reader cannot read as a
# literal string — a symbol, a computed vector — is left to the render guard, never flagged on a guess.
# Whether the keys argument is a literal c(...) or list(...) naming a flagged hook among its elements;
# the form `delete` reaches through do.call, whose args must be a list (a bare string is what R
# rejects).
# The head name of a call, read bare (`c`) or through a namespace qualifier (`base::c`, `base:::c`),
# or NA when the head is neither. `as.character` on a qualified call like `base::c` gives three strings,
# and an `&&` over that crashes R with "length = 3 in coercion to logical(1)"; reducing the head to one
# name first keeps the read single-valued. Only a `::` or `:::` whose operand is a plain name yields a
# name; anything else is no container the reader can read. A computed head like `fns[[1]](x, y)("error")`
# is itself a call whose head is a call, and a symbol check there keeps the read on NA instead of
# handing `&&` the three strings `as.character` gives such a head.
delete_container_name <- function(node) {
  head <- node[[1L]]
  if (is.symbol(head)) {
    return(as.character(head))
  }
  if (is.call(head) && length(head) == 3L && is.symbol(head[[1L]]) &&
    as.character(head[[1L]]) %in% c("::", ":::") && is.symbol(head[[3L]])) {
    return(as.character(head[[3L]]))
  }
  NA_character_
}
hooks_delete_vector_names_guard_key <- function(keys) {
  if (!is.call(keys) || length(keys) <= 1L) {
    return(FALSE)
  }
  if (!delete_container_name(keys) %in% c("c", "list")) {
    return(FALSE)
  }
  any(vapply(as.list(keys)[-1L],
    function(a) is.character(a) && length(a) == 1L && a %in% guard_hook_keys, logical(1)))
}
hooks_delete_reaches_guard_key <- function(keys) {
  if (is.character(keys) && length(keys) == 1L && keys %in% guard_hook_keys) {
    return(TRUE)
  }
  hooks_delete_vector_names_guard_key(keys)
}

# The arguments an exec / rlang::exec call passes positionally to the function it calls: the
# unnamed elements after the function itself, which stands in slot 2. A named element (a `quote` or
# `envir` argument to exec, or an R 4.9 named-pair) is not a positional argument to that function,
# so it is left out — `exec(knit_hooks$delete, envir = "error")` names no key and R rejects it.
exec_positional_args <- function(call) {
  if (length(call) <= 2L) {
    return(list())
  }
  slots <- seq_len(length(call))[-1L][-1L]
  nm <- names(call)
  unnamed <- if (is.null(nm)) slots else slots[vapply(slots, function(i) {
    n <- nm[[i]]
    is.na(n) || !nzchar(n)
  }, logical(1))]
  lapply(unnamed, function(i) call[[i]])
}

# Whether `set` is handed a single argument that is not a literal list — a whole hook table such as
# `knitr::hooks_markdown()`, whose default `error` drops the guard. A wholesale table puts that
# default back only when it reaches `set` as one UNNAMED argument: a named argument sets only the
# slot it names, so `$set(chunk = tbl)` writes `chunk`, never `error`. `set(tbl)` hands the table as
# slot 2 of the two-element call; `do.call(set, list(tbl))` hands the same argument as the lone
# element of a `list(...)`, itself a two-element call read the same way. A named argument is not a
# reinstating table whatever its value, so the argument's name is checked, not only its shape. The
# candidate is a bare name bound to a table (`tbl`), or a non-list, non-function call
# (`knitr::hooks_markdown()`), flagged on shape (a false alarm costs one look).
reinstating_hook_table <- function(x) {
  if (is.symbol(x)) {
    return(TRUE)
  }
  is.call(x) && !identical(as.character(x[[1L]]), "list") && !identical(as.character(x[[1L]]), "function")
}
hooks_args_reinstate <- function(node) {
  if (length(node) != 2L) {
    return(FALSE)
  }
  nm <- names(node)
  if (!is.null(nm) && length(nm) >= 2L && !is.na(nm[[2L]]) && nzchar(nm[[2L]])) {
    return(FALSE)
  }
  reinstating_hook_table(node[[2L]])
}

# Whether an argument a hook method is handed through `do.call` or `rlang::exec` reinstalls hooks the
# guard depends on. A literal `list(...)` is read element by element as elsewhere: only a named
# flagged hook or a lone unnamed wholesale table installs one (a named `error` or `evaluate` is
# `hooks_args_reach_guard_key`'s
# reading). Anything that is NOT a literal list — a bare `knitr::hooks_markdown()`, or a name bound to
# one, spliced straight into `set` as its arguments — carries hooks the reader cannot see, so it is
# flagged for the same reason `$set(<non-list>)` is. An empty argument (`do.call(set)` with none) is
# not.
wholesale_hook_arg <- function(arg) {
  if (identical(arg, quote(expr =))) {
    return(FALSE)
  }
  if (is.call(arg) && identical(as.character(arg[[1L]]), "list")) {
    return(hooks_args_reinstate(arg))
  }
  is.call(arg) || is.symbol(arg)
}

# The methods knitr's stores carry, in the order knitr's `new_defaults()` gives them. The settings test
# pins this vector against the live `names(knitr::knit_hooks)` and `names(knitr::opts_chunk)`, order
# included, so an access that names a method by position or by an abbreviation can be read here: the
# stores are plain lists built by that one function, and their order is its source, not some accident
# of the document. R's `$` on a plain list matches an abbreviation at run time where the abbreviation
# is unique; its `[[` is positional matching: a string names an exact method, or, under
# `exact = FALSE`, the one method that begins with it; a whole number names the method at that
# position. An index with no reading here — a variable, a non-method string, a number off the end —
# selects no method this vector knows; R's own answer there is a subscript error or NULL, and either
# way the render says so.
knitr_store_methods <- c("get", "set", "delete", "append", "merge", "restore", "lock")
resolve_store_method <- function(index, exact = TRUE) {
  if (is.character(index) && length(index) == 1L && !is.na(index)) {
    if (index %in% knitr_store_methods) {
      return(index)
    }
    if (exact) {
      return(NA_character_)
    }
    hits <- knitr_store_methods[startsWith(knitr_store_methods, index)]
    if (length(hits) == 1L) {
      return(hits)
    }
    return(NA_character_)
  }
  if (is.numeric(index) && length(index) == 1L && !is.na(index) && index == round(index) &&
      index >= 1L && index <= length(knitr_store_methods)) {
    return(knitr_store_methods[[as.integer(index)]])
  }
  NA_character_
}

# The method name a knitr hook-table access node denotes, whether the method is reached by `$method` or
# by the `[[`/`[["method"]]` form, or NA when the node is neither. R reads `hooks[["set"]]` as `hooks$set`
# at run time, so the index route is a hook write exactly as the `$` route, and a grouping parenthesis
# around the access changes nothing it reaches. `[[` is read by its first positional argument. The store
# is a dim-less list, so a further *positional* subscript — the second positional argument is `j` — makes
# the call error at run time ("incorrect number of subscripts") and reach no method; only a named `exact`
# decides whether a string index may resolve to a name it only prefixes, and an abbreviation gets there
# by partial matching only through that argument: measured on knitr 1.52, `knit_hooks[["se", FALSE]]`
# errors where `knit_hooks[["se", exact = FALSE]]` reaches `set`. With `exact` absent R defaults to exact
# matching, so `[["se"]]` selects nothing; an `exact` argument the reader cannot resolve to a literal
# logical is taken as the partial matching it may yet hold — the safe side, where a false alarm costs one
# look at a line. A call that errors at run time is no way past the guard, so the dead form is not
# flagged, the same reading as an index off the end. The receiver stands in slot 2 of the access in both
# forms.
hook_method_of <- function(node) {
  node <- unwrap_parens(node)
  if (!is.call(node) || !is.symbol(node[[1L]])) {
    return(NA_character_)
  }
  head <- as.character(node[[1L]])
  if (identical(head, "$")) {
    if (length(node) != 3L) {
      return(NA_character_)
    }
    name <- if (is.symbol(node[[3L]])) {
      as.character(node[[3L]])
    } else if (is.character(node[[3L]])) {
      node[[3L]]
    } else {
      NA_character_
    }
    return(resolve_store_method(name, exact = FALSE))
  }
  if (identical(head, "[[") && length(node) >= 3L &&
      !identical(node[[3L]], quote(expr =))) {
    exact <- TRUE
    dead <- FALSE
    tags <- names(node)
    if (is.null(tags)) {
      tags <- rep("", length(node))
    }
    if (length(node) >= 4L) {
      for (slot in 4L:length(node)) {
        tag <- tags[[slot]]
        if (!nzchar(tag) || !identical(tag, "exact")) {
          # A further positional subscript, or any tag besides the literal `exact`: measured on
          # R 4.6.2, `[[` recognises no other argument on a list, an abbreviation of `exact`
          # included, and counts each as a subscript the dim-less store rejects.
          dead <- TRUE
        } else {
          value <- node[[slot]]
          exact <- is.logical(value) && length(value) == 1L && !is.na(value) && value
        }
      }
    }
    if (dead) {
      return(NA_character_)
    }
    return(resolve_store_method(node[[3L]], exact = exact))
  }
  NA_character_
}

# Whether a `with(knit_hooks, <body>)` body writes a flagged hook. `with` binds the hook table as the
# enclosing environment, so a bare `set`, `restore`, `append`, or `delete` in the body calls the table's
# own method — there is no `knit_hooks$` to read, the name alone names it, and a grouping parenthesis
# around the name changes nothing. The body decides exactly as the direct call does: `set` naming
# `error` or `evaluate` or handed a whole hook table, a bare `restore()` that resets every hook, an
# `append` naming one of them or handed a table, or a `delete` naming one; a `do.call` in the body
# reaches the same methods, its bare `what` name resolved through the enclosing table. A body that
# writes another hook, or none, is no finding.
hooks_body_write_defeats <- function(body) {
  found <- FALSE
  scan <- function(b) {
    if (found || !is.call(b)) {
      return()
    }
    hd <- unwrap_parens(b[[1L]])
    if (do_call_head(hd)) {
      # `with(knit_hooks, do.call(set, list(error = f)))`: in the body a bare name in `what` is the
      # table's own method and the list in `args` carries the write, the same pair the direct
      # `do.call(knit_hooks$set, list(error = f))` is read on.
      slots <- with_arg_slots(b, labels = c("what", "args"))
      if (!is.na(slots$what) && !is.na(slots$args)) {
        wm <- unwrap_parens(b[[slots$what]])
        if (is.symbol(wm)) {
          method <- as.character(wm)
          args <- b[[slots$args]]
          if (identical(method, "restore")) {
            found <<- TRUE
          } else if (identical(method, "set") &&
            (hooks_args_reach_guard_key(args) || wholesale_hook_arg(args))) {
            found <<- TRUE
          } else if (identical(method, "append") &&
            (hooks_args_reach_guard_key(args) || wholesale_hook_arg(args))) {
            found <<- TRUE
          } else if (identical(method, "delete") && hooks_delete_vector_names_guard_key(args)) {
            found <<- TRUE
          }
        }
      }
    }
    if (is.symbol(hd)) {
      m <- as.character(hd)
      if (identical(m, "set") && (hooks_args_reach_guard_key(b) || hooks_args_reinstate(b))) {
        found <<- TRUE
      } else if (identical(m, "restore")) {
        found <<- TRUE
      } else if (identical(m, "append") && (hooks_args_reach_guard_key(b) || hooks_args_reinstate(b))) {
        found <<- TRUE
      } else if (identical(m, "delete") && length(b) >= 2L && hooks_delete_reaches_guard_key(b[[2L]])) {
        found <<- TRUE
      }
    }
    kids <- as.list(b)
    for (slot in seq_along(kids)) {
      if (identical(kids[[slot]], quote(expr =))) {
        next
      }
      scan(kids[[slot]])
    }
  }
  scan(body)
  found
}

# Whether one statement defeats the render guard. The ways past it are code that puts knitr's default
# `error` output hook back or removes the guard's, and code that replaces or removes the `evaluate`
# hook the R chunk engine takes its evaluator from: a replaced `evaluate` keeps the failing chunk's
# error from ever reaching the guard's output hook. `$set` taking a flagged hook or a whole hook table
# that carries one back, `$restore` (resets every hook, the guard among them), and any knitr
# `render_*` or `stitch` export — qualified, or bare or aliased under one of knitr's export names —
# which reinstalls that output format's hook set, carrying knitr's default `error` back, `stitch`
# restoring the whole store on its way out. A
# `$delete("error")` is flagged as a hook write too: not a way past (with the hook gone the next error
# halts the render with "attempt to apply non-function"), but the write is what a reader wants to see.
# A `$append` naming a flagged hook or handed a whole hook table is a way past: merging into the
# `error` slot turns the function hook into a list, so an erroring render fails with "attempt to apply
# non-function" in place of the guard's halt (observed on knitr 1.52: `get("error")` is a list after an
# `append` that names `error`).
# `$merge` is no way past and is not flagged: `knit_hooks$merge(values)` returns `merge_list(defaults,
# values)` without reassigning the store the render reads, so the installed `error` hook stands after it
# (observed on the live `knit_hooks`: `get("error")` is unchanged by a `merge` that names `error`).
# Each route is followed bare, as `knitr::knit_hooks`, through a name bound to the table or to a method
# (`knit_hooks$set`/`$restore` reached by its own name), or handed to a bare or `base::`-qualified
# do.call or to rlang::exec — a literal `list(...)`, a bare hook table, or a name bound to one. What
# this reader cannot exhaust (a hook write inside `eval(parse(...))`, an alias of an alias) splits as
# the file header gives: an unread option route the render guard still halts, an unread hook route
# that removes the guard and is caught nowhere.
knit_hooks_bypass_of <- function(expr, aliases = character(), render_aliases = character(),
                                 method_aliases = list()) {
  slot_names <- function(call) {
    nm <- names(call)
    if (is.null(nm)) rep(NA_character_, length(call)) else nm
  }
  is_unnamed <- function(nm) is.na(nm) || !nzchar(nm)
  # do.call's formals and the slot an argument of a given name lands on: named ones by exact name, or
  # by R's partial match to a formal when the name is a unique prefix of it (`do.call(fn, arg = ...)`
  # to `args`, `env = ...` to `envir`), unnamed ones by the remaining formal order after the formals
  # the named arguments claimed. A name that matches no single formal is left to the render guard, as
  # one the reader did not resolve, rather than guessed at.
  do_call_slot <- function(call) {
    given <- slot_names(call)
    formals <- c("what", "args", "quote", "envir")
    # the formal a named slot lands on: exact name, else R's partial match among do.call's formals
    formal_of <- function(i) {
      nm <- given[[i]]
      if (is.na(nm) || !nzchar(nm)) {
        return(NA_character_)
      }
      exact <- match(nm, formals)
      if (!is.na(exact)) {
        return(formals[[exact]])
      }
      p <- pmatch(nm, formals, nomatch = 0L)
      if (p == 0L) NA_character_ else formals[[p]]
    }
    named_idx <- which(!is.na(given) & nzchar(given))
    lands <- vapply(named_idx, formal_of, character(1))
    slot_for_formal <- function(label) {
      hit <- named_idx[!is.na(lands) & lands == label]
      if (length(hit) >= 1L) hit[[1L]] else NA_integer_
    }
    slot_of <- function(label) {
      by_name <- slot_for_formal(label)
      if (!is.na(by_name)) return(by_name)
      unnamed <- setdiff(which(vapply(given, is_unnamed, logical(1))), 1L)
      rank <- 1L + sum(vapply(formals[seq_len(match(label, formals)) - 1L],
        function(earlier) is.na(slot_for_formal(earlier)), logical(1)))
      if (length(unnamed) >= rank) unnamed[[rank]] else NA_integer_
    }
    list(given = given, slot_of = slot_of)
  }
  walk <- function(e) {
    force(e)
    if (!is.call(e)) {
      return(FALSE)
    }
    given <- slot_names(e)
    callee <- e[[1]]
    # A call head wrapped in parentheses, `(knit_hooks$set)(error = f)`, only groups the receiver; R
    # parses `(x)` as a call to `(`, so the head is unwrapped to the access it wraps, and every route
    # below reads a grouped access as surely as the bare one.
    while (is.call(callee) && identical(as.character(callee[[1]]), "(") && length(callee) == 2L) {
      callee <- callee[[2]]
    }
    # A direct `$method` call, or the `[[` index R reads as `$`: the callee is the access `table$method`
    # or `table[["method"]]`.
    hook_head <- hook_method_of(callee)
    if (!is.na(hook_head)) {
      method <- hook_head
      receiver_ok <- function(m) {
        receiver_is(callee[[2L]], aliases, "knit_hooks")
      }
      if (receiver_ok(method) && identical(method, "set") && hooks_args_reach_guard_key(e)) {
        return(TRUE)
      }
      if (receiver_ok(method) && identical(method, "set") && hooks_args_reinstate(e)) {
        return(TRUE)
      }
      if (receiver_ok(method) && identical(method, "restore")) {
        return(TRUE)
      }
      # `append` merges its value into the slot, turning a function hook into a list; the hook can
      # then no longer be applied as a function, and an erroring render fails with "attempt to apply
      # non-function" rather than halting on the guard, or never reaches the guard at all when what
      # broke is `evaluate`. Naming `error` or `evaluate` (or handing a whole table) breaks it.
      if (receiver_ok(method) && identical(method, "append") &&
          (hooks_args_reach_guard_key(e) || hooks_args_reinstate(e))) {
        return(TRUE)
      }
      if (receiver_ok(method) && identical(method, "delete") && length(e) >= 2L &&
          hooks_delete_reaches_guard_key(e[[2L]])) {
        return(TRUE)
      }
    }
    # `with(knit_hooks, <body>)` reaches a hook method through its `data` argument, which binds the
    # table as the enclosing environment so a bare `set`/`restore`/`append`/`delete` in the body is the
    # table's own method; the two arguments may also arrive under their names, in either order. Only a
    # `with` whose `data` is the hook table, or a name bound to it, is read this way; a `set` on any
    # other data frame is ordinary report code and never a finding here.
    if (with_head_is(callee)) {
      slots <- with_arg_slots(e)
      if (!is.na(slots$data) && !is.na(slots$expr) &&
        receiver_is(e[[slots$data]], aliases, "knit_hooks")) {
        if (hooks_body_write_defeats(e[[slots$expr]])) {
          return(TRUE)
        }
      }
    }
    # A name bound to a knit_hooks `$method`, called directly: `s <- knitr::knit_hooks$set` then
    # `s(error = ...)`/`s(tbl)`, `r <- knit_hooks$restore` then `r()`, `a <- knit_hooks$append` then
    # `a(error = ...)`, or `d <- knit_hooks$delete` then `d("error")`. A direct `set(error = ...)` or
    # `set(<non-list table>)`, a bare `restore()`, and an `append(error = ...)` defeat the guard; a
    # `set(chunk = ...)` leaves it and is not flagged; a `delete` naming `error` is flagged
    # as a hook write exactly as the direct call is. A method handed to do.call or exec under such a
    # name (`s <- knit_hooks$set; do.call(s, list(error = f))`) is a hook route the header names as caught
    # nowhere: the guard's own hook is replaced, and nothing halts the error.
    if (is.symbol(callee) && method_alias_call(method_aliases, as.character(callee), "knit_hooks", "set") &&
        (hooks_args_reach_guard_key(e) || hooks_args_reinstate(e))) {
      return(TRUE)
    }
    if (is.symbol(callee) && method_alias_call(method_aliases, as.character(callee), "knit_hooks", "restore")) {
      return(TRUE)
    }
    if (is.symbol(callee) && method_alias_call(method_aliases, as.character(callee), "knit_hooks", "append") &&
        (hooks_args_reach_guard_key(e) || hooks_args_reinstate(e))) {
      return(TRUE)
    }
    if (is.symbol(callee) && method_alias_call(method_aliases, as.character(callee), "knit_hooks", "delete") &&
        length(e) >= 2L && hooks_delete_reaches_guard_key(e[[2L]])) {
      return(TRUE)
    }
    # The receiver, or a direct call, reached through do.call.
    if (do_call_head(callee)) {
      s <- do_call_slot(e)
      what_slot <- s$slot_of("what")
      if (!is.na(what_slot)) {
        what <- unwrap_parens(e[[what_slot]])
        # A render handed to do.call reinstalls its format's hook set: `what` is a qualified call, a
        # bare or aliased name, or the function's name written as a string.
        if (knitr_render_call(what, render_aliases) ||
            (is.character(what) && what %in% c(knitr_render_names, render_aliases))) {
          return(TRUE)
        }
        what_head <- hook_method_of(what)
        if (!is.na(what_head)) {
          method <- what_head
          ok <- receiver_is(what[[2L]], aliases, "knit_hooks")
          if (ok && identical(method, "set")) {
            args_slot <- s$slot_of("args")
            if (!is.na(args_slot) && !identical(e[[args_slot]], quote(expr =)) &&
                (hooks_args_reach_guard_key(e[[args_slot]]) ||
                  wholesale_hook_arg(e[[args_slot]]))) {
              return(TRUE)
            }
          }
          if (ok && identical(method, "restore")) {
            return(TRUE)
          }
          if (ok && identical(method, "append")) {
            args_slot <- s$slot_of("args")
            if (!is.na(args_slot) && !identical(e[[args_slot]], quote(expr =)) &&
                (hooks_args_reach_guard_key(e[[args_slot]]) ||
                  wholesale_hook_arg(e[[args_slot]]))) {
              return(TRUE)
            }
          }
          if (ok && identical(method, "delete")) {
            args_slot <- s$slot_of("args")
            if (!is.na(args_slot) && !identical(e[[args_slot]], quote(expr =)) &&
                hooks_delete_vector_names_guard_key(e[[args_slot]])) {
              return(TRUE)
            }
          }
        }
      }
    }
    # The receiver reached through exec / rlang::exec: its named arguments and unnamed ones.
    exec_head <- (is.symbol(callee) && identical(as.character(callee), "exec")) ||
      (is.call(callee) && length(callee) == 3L && identical(as.character(callee[[1]]), "::") &&
        identical(as.character(callee[[2]]), "rlang") &&
        identical(as.character(callee[[3]]), "exec"))
    if (exec_head && length(e) >= 2L) {
      fn <- unwrap_parens(e[[2]])
      fn_head <- hook_method_of(fn)
      if (!is.na(fn_head)) {
        method <- fn_head
        ok <- receiver_is(fn[[2L]], aliases, "knit_hooks")
        if (ok && identical(method, "set") &&
            (hooks_args_reach_guard_key(e) ||
              any(vapply(exec_positional_args(e), hooks_args_reach_guard_key, logical(1))) ||
              any(vapply(exec_positional_args(e), wholesale_hook_arg, logical(1))))) {
          return(TRUE)
        }
        if (ok && identical(method, "restore")) {
          return(TRUE)
        }
        if (ok && identical(method, "append") &&
            (hooks_args_reach_guard_key(e) ||
              any(vapply(exec_positional_args(e), hooks_args_reach_guard_key, logical(1))) ||
              any(vapply(exec_positional_args(e), wholesale_hook_arg, logical(1))))) {
          return(TRUE)
        }
        if (ok && identical(method, "delete") &&
            any(vapply(exec_positional_args(e), hooks_delete_reaches_guard_key, logical(1)))) {
          return(TRUE)
        }
      }
      # A render reached through exec / rlang::exec, qualified, bare, aliased, or named as a string,
      # reinstalls the format's hook set just as in a direct call.
      if (knitr_render_call(fn, render_aliases) ||
          (is.character(fn) && fn %in% c(knitr_render_names, render_aliases))) {
        return(TRUE)
      }
    }
    # A knitr render call reinstalls the whole hook set of its output format, the guard's `error`
    # among them: qualified as `knitr::render_*` / `knitr:::render_*`, bare by its export name
    # (`render_markdown()` after `library(knitr)`), or through a name bound to one. A report's own
    # render helper shares the `render_` prefix but is no knitr export and never a qualified call,
    # so only these routes are flagged.
    if (knitr_render_call(callee, render_aliases)) {
      return(TRUE)
    }
    for (child in Filter(is.recursive, as.list(e))) {
      if (walk(child)) {
        return(TRUE)
      }
    }
    FALSE
  }
  walk(expr)
}

all_sources <- list.files(reports_dir, pattern = "[.](qmd|Rmd|R)$", recursive = TRUE, full.names = TRUE)
norm <- function(path) normalizePath(path)
rel_of <- function(path) {
  slashed <- gsub("\\", "/", path, fixed = TRUE)
  # the separator is required after the root, so a sibling whose name merely starts with
  # the root's (`../reports2/…`) is not relabelled into the reports tree
  if (startsWith(slashed, paste0(reports_dir, "/"))) {
    substring(slashed, nchar(reports_dir) + 2L)
  } else {
    slashed
  }
}

# reports/tests/ holds testthat fixtures that write hooks and exercise every removal form on purpose;
# they are the tests, not the rendered reports, so a gate pointed at the whole reports/ tree skips
# them (an exclusion no individual source can carry). The match is on the path relative to the reports
# root, not the raw path: `list.files` gives paths prefixed by the root it was called on, so a raw
# `tests/` search would drop every source from a checkout that merely stands under a directory named
# `tests`, and a report's own `tests/` folder with them. Relative, only the top-level reports/tests/ is
# skipped.
in_test_dir <- function(path) {
  slashed <- gsub("\\", "/", normalizePath(path, winslash = "/"), fixed = TRUE)
  startsWith(slashed, paste0(reports_dir, "/")) &&
    startsWith(substring(slashed, nchar(reports_dir) + 2L), "tests/")
}
sources <- all_sources[!vapply(all_sources, in_test_dir, logical(1))]

# A rendered document is a source Quarto would render on its own: a leading underscore marks a
# partial that only enters a document through an include. Each rendered document carries the
# aliases of its chunks through that document alone; a document that includes no source with a
# binding cannot see one another document binds.
rendered <- sources[!startsWith(basename(sources), "_")]

rows <- list()
seen <- character()
for (doc in c(rendered, setdiff(sources, rendered))) {
  # A file already reached through another root is read within that root, where its setting sits
  # in a real chunk order; only a source no root reaches is read on its own.
  if (norm(doc) %in% seen) next
  seq <- document_chunks(doc, dirname(doc), project_root_of(doc, reports_dir), character(), FALSE)
  if (is.data.frame(seq) && nrow(seq) > 0L) seen <- c(seen, norm(unique(seq$file)))
  if (!is.data.frame(seq) || nrow(seq) == 0L) next
  # Chunks run in assembled order; each keeps the aliases bound up to and including itself.
  key <- paste(seq$file, seq$chunk)
  rl <- rle(key)
  starts <- cumsum(c(1L, utils::head(rl$lengths, -1L)))
  aliases <- character()
  hooks_aliases <- character()
  render_aliases <- character()
  opts_method_aliases <- list()
  hooks_method_aliases <- list()
  merge_method_aliases <- function(into, more) {
    for (key in names(more)) {
      into[[key]] <- unique(c(into[[key]], more[[key]]))
    }
    into
  }
  for (b in seq_along(rl$lengths)) {
    block <- seq[starts[[b]]:(starts[[b]] + rl$lengths[[b]] - 1L), , drop = FALSE]
    rel <- rel_of(block$file[[1L]])
    code <- block$code
    fileline <- block$line
    tree <- parse_chunk_trees(code, sprintf("%s, chunk %d", rel, block$chunk[[1L]]))
    aliases <- union(aliases, opts_chunk_aliases(tree$expressions))
    hooks_aliases <- union(hooks_aliases, knitr_aliases(tree$expressions, "knit_hooks"))
    render_aliases <- union(render_aliases, knitr_render_aliases(tree$expressions))
    doc_method_aliases <- knitr_method_aliases(tree$expressions)
    opts_method_aliases <- merge_method_aliases(opts_method_aliases, doc_method_aliases)
    hooks_method_aliases <- merge_method_aliases(hooks_method_aliases, doc_method_aliases)
    exempt <- identical(rel, guard_file)
    for (i in seq_along(tree$expressions)) {
      ref <- tree$references[[i]]
      if (is.null(ref)) next
      line <- fileline[[ref[1]]]
      values <- error_values_of(tree$expressions[[i]], aliases, opts_method_aliases)
      for (value in values) {
        rows[[length(rows) + 1L]] <- data.frame(
          file = rel,
          line = line,
          value = paste(deparse(value), collapse = " "),
          keeps_halt = chunk_error_keeps_halt(value),
          kind = "chunk-option",
          stringsAsFactors = FALSE
        )
      }
      # The guard file installs the error hook on purpose and is exempt; every other source's
      # write that can remove it is flagged, in a helper as surely as in a chunk.
      if (!exempt && knit_hooks_bypass_of(tree$expressions[[i]], hooks_aliases, render_aliases,
                                          hooks_method_aliases)) {
        rows[[length(rows) + 1L]] <- data.frame(
          file = rel, line = line, value = "<hook removal>",
          keeps_halt = FALSE, kind = "knit-hooks", stringsAsFactors = FALSE
        )
      }
      # opts_chunk$restore() resets error to knitr's TRUE, discarding the halt exactly as
      # set(error = TRUE) does; it is a chunk-option opt-out, flagged whether it stands in a chunk or
      # a shared helper. The guard file that installs the hook sets no opts_chunk option, so it carries
      # no row either way.
      if (opts_chunk_restore_of(tree$expressions[[i]], aliases, opts_method_aliases)) {
        rows[[length(rows) + 1L]] <- data.frame(
          file = rel, line = line, value = "<restore>",
          keeps_halt = FALSE, kind = "chunk-option", stringsAsFactors = FALSE
        )
      }
    }
  }
}

sets <- if (length(rows) == 0L) {
  data.frame(file = character(), line = integer(), value = character(),
    keeps_halt = logical(), kind = character(), stringsAsFactors = FALSE)
} else {
  do.call(rbind, rows)
}
# One setting can stand in several rendered documents through a shared include; a single row
# names it, since a reader opens one file and line whichever render reads it.
if (nrow(sets) > 0L) {
  sets <- sets[!duplicated(sets[, c("file", "line", "value", "kind")]), , drop = FALSE]
}
sets <- sets[order(sets$file, sets$line), ]

# Written through a binary connection with the line feed pinned, since R's text-mode
# writer ends lines with CR LF on Windows.
connection <- file(sets_out, open = "wb")
on.exit(close(connection), add = TRUE)
utils::write.table(sets, connection, sep = "\t", eol = "\n", quote = FALSE, row.names = FALSE)
close(connection)
on.exit()

chunk_option <- sets$kind == "chunk-option"
knit_hooks <- sets$kind == "knit-hooks"
cat(sprintf("%d chunk-option error setting(s), %d of them discarding the halt; %d knit_hooks error-hook removal(s)\n",
  sum(chunk_option), sum(chunk_option & !sets$keeps_halt), sum(knit_hooks)))
