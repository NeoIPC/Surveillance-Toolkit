# Stops a render on any chunk whose error would reach the report's output. When Quarto starts a
# render it hands knitr an `error` output hook (its `delegating_output_hook`, over knitr's default);
# this replaces that hook, from the first chunk every rendered document runs, with one that stops
# the render and names the chunk whenever knitr is about to typeset a failing chunk's error.
#
# Acting on the output hook is what makes the guard reach every channel an option hook cannot.
# Knitr calls the `error` output hook as it formats a failing chunk's error, just before the
# `include` option decides whether that output stands, so the guard looks at that outcome rather
# than at the `error` option's value, which a chunk reaches by routes no option hook sees: an alias
# copied onto `error` after the option hooks have run, or an `opts_chunk$restore()` back to knitr's
# default. Whatever the route, an error that would be typeset stops the render here. The guard errs
# towards halting: a chunk that sets a numeric `error` (evaluate's `stop_on_error`) with
# `include: false` still reaches the hook and is halted, though knitr would print nothing. A render
# with no failing chunk is never touched, because no error ever reaches the hook. A chunk that halts
# on its own — `error = FALSE`, the value the reports set — halts before the hook is reached. The
# one way past the guard is code that puts knitr's default `error` output hook back. The static gate
# (scripts/Get-ReportChunkErrorSets.R) flags the forms it can read that do so: a `knit_hooks$set`
# taking an `error` or a whole hook table that carries one back (`knitr::hooks_markdown()`), a
# `knit_hooks$restore()` (resets every hook, this one among them), and a knitr render (a
# `knitr::render_*`, or one of knitr's `render_*` exports called by name), which reinstalls that output
# format's hook set with knitr's default `error`. It follows these bare, through an alias, qualified,
# and handed to `do.call` or `rlang::exec`, in a shared helper `.R` as in a chunk, this file excepted as
# the installer. It also flags a `knit_hooks$delete("error")`, which is no way past the guard — with the
# hook gone the next error still halts the render, on "attempt to apply non-function" — so a reader
# sees the removal. What the gate cannot read splits two ways. A route that only sets the `error`
# OPTION (an `eval(parse(...))`, an alias of an alias) still reaches this hook, so the guard halts it
# — it stops any error knitr reaches for typesetting, however the option got there. A route that
# instead hands a hook table to `set` by a form the gate misses takes this hook away, and the guard
# with it, so nothing halts that error. That second way is why the gate flags every hook write it can
# read.

# Registers the guard, from the first chunk every rendered document runs, so the hook stands in
# place before any later chunk can reach the option store by another way.
register_render_halt_guard <- function() {
  knitr::knit_hooks$set(error = function(x, options) {
    rlang::abort(sprintf(
      "render halt guard: chunk '%s' raised an error that would be typeset into the report; no report lets a chunk error reach the output, so this is the failure to fix.",
      options$label))
  })
}
