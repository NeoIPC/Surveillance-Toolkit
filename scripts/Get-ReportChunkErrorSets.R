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
# shared helper `.R` as surely as in a chunk. The forms that get past the guard are: `$set` taking an
# `error` or a whole hook table that carries one back (`$set(knitr::hooks_markdown())`); `$restore`
# (resets every hook, the guard among them); `$append` naming an `error` or handed a whole hook table
# (merging into the `error` slot turns the function hook into a list, so an erroring render fails with
# "attempt to apply non-function" instead of halting on the guard); and any knitr `render_*` — qualified,
# bare by an export name, or reached through a name bound to it — which reinstalls that output format's
# hook set, knitr's default `error` among it. A `$delete("error")` is flagged as a hook write, though it
# is no way past: the hook gone, the next error still halts the render. A write to another hook (`chunk`,
# `warning`, `message`) is legitimate report code and is not a finding.
# `reports/common/error-halt-guard.R` installs the guard and is exempt by path, named once as
# `guard_file`; every other write is flagged until reviewed. This reader cannot exhaust every form, and
# the forms it misses split two ways. A route that only sets the `error` OPTION and leaves the guard's
# hook standing — an option write inside `eval(parse(...))`, an option alias bound so deeply it cannot be
# traced — is undone by the guard, which still halts that error. A route that removes the guard's own
# hook, however, is caught nowhere: the render guard goes with it and nothing halts the error. The gate
# reads a hook write made on the table itself or on a name bound directly to a method; these two hook
# routes slip past that reading and stay uncaught: a name bound to `knit_hooks$set` handed to `do.call`
# or `rlang::exec` (`s <- knitr::knit_hooks$set; do.call(s, list(error = f))`), and an alias of an alias
# (`kh <- knitr::knit_hooks; s <- kh$set; s(error = f)`). That is why the gate flags every hook write
# it can read: each unread route that replaces the guard's hook is a render that halts nowhere.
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

# Whether an expression is one of knitr's option or hook tables — opts_chunk or knit_hooks: the
# bare symbol, or `knitr::name` / `knitr:::name`.
knitr_table <- function(expr, which = c("opts_chunk", "knit_hooks")) {
  which <- match.arg(which)
  identical(as.character(expr), which) ||
    (is.call(expr) && length(expr) == 3L && is.symbol(expr[[1]]) &&
      as.character(expr[[1]]) %in% c("::", ":::") &&
      identical(as.character(expr[[3]]), which))
}
opts_chunk_table <- function(expr) knitr_table(expr, "opts_chunk")

# The names a chunk's code binds to one of knitr's tables with `<-`, `<<-` or `=`, so that a set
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
      if (is.symbol(lhs) && knitr_table(e[[3]], which)) {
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

# knitr's `render_*` namespace exports, the set on the knitr release this pins (1.52, whose exports the
# settings test compares against the live `getNamespaceExports("knitr")`). They are matched by exact
# name: a bare `render_markdown()` reinstalls knitr's hooks, but a report's own helper that shares the
# prefix, `render_outlier_section`, is no such call and must stay unflagged.
knitr_render_names <- c(
  "render_asciidoc", "render_html", "render_jekyll", "render_latex", "render_listings",
  "render_markdown", "render_rst", "render_sweave", "render_textile", "render_typst"
)

# Whether an expression names a knitr render route, which reinstalls the whole hook set of its output
# format, the guard's `error` among them: qualified as `knitr::render_*` / `knitr:::render_*` (the
# namespace scopes the prefix, so any name under it is knitr's), a bare symbol that is one of knitr's
# export names, or a name in `aliases` bound to such a route. The export names need the exact list
# because, unlike the qualified form, a bare name carries no namespace to say whose it is.
knitr_render_call <- function(expr, aliases = character()) {
  if (is.symbol(expr)) {
    return(as.character(expr) %in% c(knitr_render_names, aliases))
  }
  is.call(expr) && length(expr) == 3L && is.symbol(expr[[1]]) &&
    as.character(expr[[1]]) %in% c("::", ":::") &&
    identical(as.character(expr[[2]]), "knitr") &&
    isTRUE(grepl("^render_", as.character(expr[[3]])))
}

# The names a chunk binds to a render route with `<-`, `<<-` or `=`, so `r <- knitr::render_markdown`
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
      if (is.symbol(lhs) && knitr_render_call(e[[3]])) {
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

# The names a chunk binds to one of knitr's hook methods with `<-`, `<<-` or `=`, so that a method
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
    is.call(e) && identical(as.character(e[[1]]), "$") && length(e) == 3L &&
      knitr_table(e[[2]], store)
  }
  scan <- function(e) {
    force(e)
    if (!is.call(e)) return()
    callee <- e[[1]]
    if (is.symbol(callee) && as.character(callee) %in% c("<-", "<<-", "=") && length(e) == 3L) {
      lhs <- e[[2]]
      rhs <- e[[3]]
      if (is.symbol(lhs)) {
        for (store in c("opts_chunk", "knit_hooks")) {
          if (method_access(rhs, store)) {
            mark(as.character(lhs), store, as.character(rhs[[3]]))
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

# Whether an expression is one of knitr's tables reached by `$method`, on the table itself or
# through a name bound to it, so it can be read whether called directly or handed to do.call or
# rlang::exec. `method` is the slot name: opts_chunk only exposes `$set`, knit_hooks `$set`,
# `$merge`, `$append`, `$restore` and `$delete` as well.
knitr_receiver <- function(node, aliases, method, which = c("opts_chunk", "knit_hooks")) {
  is.call(node) && identical(as.character(node[[1]]), "$") && length(node) == 3L &&
    identical(as.character(node[[3]]), method) &&
    (knitr_table(node[[2]], which) ||
      (is.symbol(node[[2]]) && as.character(node[[2]]) %in% aliases))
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

# The file that installs the render guard, exempted by path from the knit_hooks detector below.
# It writes the guard with `knit_hooks$set(error = ...)` on purpose; the gate exempts it alone,
# so any other write — a future helper's included — is flagged until someone reviews it and adds
# its own exemption. Named once, here; the file is read by its path relative to the reports root.
guard_file <- "common/error-halt-guard.R"

# The `error` of a literal `list(...)`, as opts_chunk's reader reads it.
hooks_list_error <- function(node) {
  nm <- names(node)
  if (is.null(nm)) {
    return(FALSE)
  }
  any(!is.na(nm) & nm == "error")
}
# Whether a call hands `error` to the hooks table by a reading that can name it: a named `error`
# argument, or a single unnamed literal list with an `error` element. A single unnamed non-literal
# argument is not proven to carry `error` here and this predicate does not name it, so it is not a
# way past on this reading alone; it is flagged instead by `hooks_args_reinstate`, which reads such a
# lone unnamed argument for the shape of a whole hook table. A literal list naming no `error` writes
# other hooks and is not a bypass either.
hooks_args_reach_error <- function(node) {
  nm <- names(node)
  if (!is.null(nm) && any(!is.na(nm) & nm == "error")) {
    return(TRUE)
  }
  if (length(node) == 2L && (is.null(nm) || is.na(nm[[1L]]))) {
    arg <- node[[2]]
    return(is.call(arg) && identical(as.character(arg[[1]]), "list") && hooks_list_error(arg))
  }
  FALSE
}
# Whether a `$delete` call names the `error` hook. `delete` takes one argument, `keys`; the call
# names the hook when that argument is the string "error", or a literal vector or list naming it, as
# `c("plot", "error")` (which removes `error` alongside the others). The same argument reaches
# `delete` bare, `knit_hooks$delete("error")`, in `do.call`'s `args` (where a real removal takes
# `list("error")`, since `do.call` rejects a bare string as its second argument), and as `exec` /
# `rlang::exec`'s positional argument after the function. A name the reader cannot read as a literal
# string — a symbol, a computed vector — is left to the render guard, never flagged on a guess.
# Whether the keys argument is a literal c(...) or list(...) naming "error" among its elements; the
# form `delete` reaches through do.call, whose args must be a list (a bare string is what R rejects).
hooks_delete_vector_names_error <- function(keys) {
  is.call(keys) && length(keys) > 1L &&
    as.character(keys[[1L]]) %in% c("c", "list") &&
    any(vapply(as.list(keys)[-1L], function(a) identical(a, quote("error")), logical(1)))
}
hooks_delete_reaches_error <- function(keys) {
  if (identical(keys, quote("error"))) {
    return(TRUE)
  }
  hooks_delete_vector_names_error(keys)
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

# Whether an argument a hook method is handed through `do.call` or `rlang::exec` reinstalls the
# default `error` hook. A literal `list(...)` is read element by element as elsewhere: only a named
# `error` or a lone unnamed wholesale table installs it (the named `error` is `hooks_args_reach_error`'s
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

# Whether one statement defeats the render guard, the one way past it being code that puts knitr's
# default `error` output hook back, or removes the guard's: `$set` taking an `error` or a whole hook
# table that carries one back, `$restore` (resets every hook, the guard among them), and any knitr
# `render_*` — qualified, or bare or aliased under one of knitr's `render_*` export names — which
# reinstalls that output format's hook set, carrying knitr's default `error` back. A
# `$delete("error")` is flagged as a hook write too: not a way past (with the hook gone the next error
# halts the render with "attempt to apply non-function"), but the write is what a reader wants to see.
# A `$append` naming an `error` or handed a whole hook table is a way past: merging into the `error`
# slot turns the function hook into a list, so an erroring render fails with "attempt to apply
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
    # A direct `$method` call: the callee is the receiver `table$method`.
    if (is.call(callee) && identical(as.character(callee[[1]]), "$") && length(callee) == 3L) {
      method <- as.character(callee[[3]])
      receiver_ok <- function(m) {
        rec <- callee[[2]]
        knitr_table(rec, "knit_hooks") ||
          (is.symbol(rec) && as.character(rec) %in% aliases)
      }
      if (receiver_ok(method) && identical(method, "set") && hooks_args_reach_error(e)) {
        return(TRUE)
      }
      if (receiver_ok(method) && identical(method, "set") && hooks_args_reinstate(e)) {
        return(TRUE)
      }
      if (receiver_ok(method) && identical(method, "restore")) {
        return(TRUE)
      }
      # `append` merges its value into the slot, turning a function hook into a list; the error hook can
      # then no longer be applied as a function, and an erroring render fails with "attempt to apply
      # non-function" rather than halting on the guard. Naming `error` (or handing a whole table) breaks it.
      if (receiver_ok(method) && identical(method, "append") &&
          (hooks_args_reach_error(e) || hooks_args_reinstate(e))) {
        return(TRUE)
      }
      if (receiver_ok(method) && identical(method, "delete") && length(e) >= 2L &&
          hooks_delete_reaches_error(e[[2L]])) {
        return(TRUE)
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
        (hooks_args_reach_error(e) || hooks_args_reinstate(e))) {
      return(TRUE)
    }
    if (is.symbol(callee) && method_alias_call(method_aliases, as.character(callee), "knit_hooks", "restore")) {
      return(TRUE)
    }
    if (is.symbol(callee) && method_alias_call(method_aliases, as.character(callee), "knit_hooks", "append") &&
        (hooks_args_reach_error(e) || hooks_args_reinstate(e))) {
      return(TRUE)
    }
    if (is.symbol(callee) && method_alias_call(method_aliases, as.character(callee), "knit_hooks", "delete") &&
        length(e) >= 2L && hooks_delete_reaches_error(e[[2L]])) {
      return(TRUE)
    }
    # The receiver, or a direct call, reached through do.call.
    if (do_call_head(callee)) {
      s <- do_call_slot(e)
      what_slot <- s$slot_of("what")
      if (!is.na(what_slot)) {
        what <- e[[what_slot]]
        # A render handed to do.call reinstalls its format's hook set: `what` is a qualified call, a
        # bare or aliased name, or the function's name written as a string.
        if (knitr_render_call(what, render_aliases) ||
            (is.character(what) && what %in% c(knitr_render_names, render_aliases))) {
          return(TRUE)
        }
        if (is.call(what) && identical(as.character(what[[1]]), "$") && length(what) == 3L) {
          method <- as.character(what[[3]])
          rec <- what[[2]]
          ok <- knitr_table(rec, "knit_hooks") ||
            (is.symbol(rec) && as.character(rec) %in% aliases)
          if (ok && identical(method, "set")) {
            args_slot <- s$slot_of("args")
            if (!is.na(args_slot) && !identical(e[[args_slot]], quote(expr =)) &&
                (hooks_args_reach_error(e[[args_slot]]) ||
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
                (hooks_args_reach_error(e[[args_slot]]) ||
                  wholesale_hook_arg(e[[args_slot]]))) {
              return(TRUE)
            }
          }
          if (ok && identical(method, "delete")) {
            args_slot <- s$slot_of("args")
            if (!is.na(args_slot) && !identical(e[[args_slot]], quote(expr =)) &&
                hooks_delete_vector_names_error(e[[args_slot]])) {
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
      fn <- e[[2]]
      if (is.call(fn) && identical(as.character(fn[[1]]), "$") && length(fn) == 3L) {
        method <- as.character(fn[[3]])
        rec <- fn[[2]]
        ok <- knitr_table(rec, "knit_hooks") ||
          (is.symbol(rec) && as.character(rec) %in% aliases)
        if (ok && identical(method, "set") &&
            (hooks_args_reach_error(e) ||
              any(vapply(exec_positional_args(e), hooks_args_reach_error, logical(1))) ||
              any(vapply(exec_positional_args(e), wholesale_hook_arg, logical(1))))) {
          return(TRUE)
        }
        if (ok && identical(method, "restore")) {
          return(TRUE)
        }
        if (ok && identical(method, "append") &&
            (hooks_args_reach_error(e) ||
              any(vapply(exec_positional_args(e), hooks_args_reach_error, logical(1))) ||
              any(vapply(exec_positional_args(e), wholesale_hook_arg, logical(1))))) {
          return(TRUE)
        }
        if (ok && identical(method, "delete") &&
            any(vapply(exec_positional_args(e), hooks_delete_reaches_error, logical(1)))) {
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
