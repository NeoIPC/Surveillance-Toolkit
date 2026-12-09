# The render guard every report installs stops a render whenever knitr is about to typeset a
# failing chunk's error. It replaces knitr's `error` OUTPUT hook, so it acts on the outcome (an
# error reaching the output) rather than on the `error` option's value, and catches each channel an
# option hook cannot see: an alias copied onto `error` after the option hooks have run, an
# `opts_chunk$restore()` back to knitr's default, and an option hook registered after the guard.
# Each case below knits a real document with the failing chunk's `include` left at its default
# `TRUE`, so without the guard the error is typeset and the render runs to completion; with it the
# render stops and names the chunk. The guard is sourced by an absolute path so the knit's working
# directory cannot break the read. Each case clears the session-global knitr stores before and
# after its knit, since registering the guard and `opts_chunk$restore()` leave state that would
# otherwise make the run depend on the order these tests happen to run in.

guard_file <- function() {
  gsub("\\\\", "/", normalizePath(report_path("common", "error-halt-guard.R")))
}

# Knit a document and return the error text it raised, or a fixed string when it ran to completion.
knit_guarded <- function(lines) {
  doc <- tempfile(fileext = ".Rmd")
  out <- tempfile(fileext = ".md")
  write_lf(lines, doc)
  tryCatch({
    suppressWarnings(suppressMessages(
      knitr::knit(doc, output = out, envir = new.env(), quiet = TRUE)))
    "the render completed without halting"
  }, error = function(e) conditionMessage(e))
}

clear_knitr_stores <- function() {
  knitr::opts_hooks$restore()
  knitr::opts_chunk$restore()
  knitr::opts_template$restore()
  knitr::knit_hooks$restore()
  knitr::opts_knit$restore()
}

test_that("a render whose error option was reached through an alias stops at the failing chunk", {
  clear_knitr_stores()
  msg <- knit_guarded(c(
    "```{r setup}",
    "#| include: false",
    "knitr::opts_knit$set(aliases = c(err = 'error'))",
    "knitr::opts_chunk$set(error = FALSE)",
    paste0("source('", guard_file(), "')"),
    "register_render_halt_guard()",
    "```",
    "```{r boom, err = TRUE}",
    "stop('boom')",
    "```"))
  clear_knitr_stores()
  expect_match(msg, "render halt guard", fixed = TRUE)
  expect_match(msg, "chunk 'boom'", fixed = TRUE)
})

test_that("a render whose store was restored stops at the failing chunk", {
  clear_knitr_stores()
  msg <- knit_guarded(c(
    "```{r setup}",
    "#| include: false",
    "knitr::opts_chunk$set(error = FALSE)",
    paste0("source('", guard_file(), "')"),
    "register_render_halt_guard()",
    "```",
    "```{r reset}",
    "#| include: false",
    "knitr::opts_chunk$restore()",
    "```",
    "```{r boom}",
    "stop('boom')",
    "```"))
  clear_knitr_stores()
  expect_match(msg, "render halt guard", fixed = TRUE)
  expect_match(msg, "chunk 'boom'", fixed = TRUE)
})

test_that("a render whose error option was raised by an option hook after the guard stops there", {
  clear_knitr_stores()
  msg <- knit_guarded(c(
    "```{r setup}",
    "#| include: false",
    "knitr::opts_chunk$set(error = FALSE)",
    paste0("source('", guard_file(), "')"),
    "register_render_halt_guard()",
    "knitr::opts_hooks$set(error = function(options) { options$error <- TRUE; options })",
    "```",
    "```{r boom}",
    "stop('boom')",
    "```"))
  clear_knitr_stores()
  expect_match(msg, "render halt guard", fixed = TRUE)
  expect_match(msg, "chunk 'boom'", fixed = TRUE)
})

# The guard only closes the option-store channels if it runs before every other chunk of a
# rendered document: a chunk that reached the store before the guard would typeset an error
# uncaught. What Quarto runs is the entry document with its `{{< include >}}` shortcodes spliced in
# place, in document order. So the guard is first only if the first chunk of the assembled document
# — the entry document with every include expanded into it — is the chunk that registers the guard.
# This reads each entry document exactly that way, through the shared reading in
# scripts/report-r-code.R that the render and the halt gate use, so this test, the collector, and
# the gate cannot drift apart on what a document's chunk order is. An entry document is every `.qmd`
# that splices in `_content.qmd`.
entry_documents <- function() {
  files <- list.files(report_path("."), pattern = "[.]qmd$", recursive = TRUE, full.names = TRUE)
  splice <- function(f) any(grepl("{{< include _content.qmd >}}", readLines(f, warn = FALSE), fixed = TRUE))
  Filter(splice, files)
}

# The shared reading, sourced into a fresh environment. scripts/report-r-code.R holds the R code
# extraction and the include expansion and is sourced, not run, so this costs nothing and defines
# nothing outside that environment. Three functions come out of it: the assembled chunk order of a
# document, the parse of one chunk, and the project root a `/`-led include resolves against.
shared_reading <- function() {
  env <- new.env(parent = parent.env(globalenv()))
  source(file.path("..", "..", "..", "scripts", "report-r-code.R"), local = env)
  env
}

# The reports directory with slashes and without a trailing separator, the shape project_root_of
# compares against when it walks up for a project root.
reports_root <- function() {
  sub("/$", "", gsub("\\", "/", normalizePath(report_path(".")), fixed = TRUE))
}

# Whether a parsed expression calls register_render_halt_guard() with no argument, read from the
# parse tree rather than the chunk's text, so a string or comment naming it is no call. A call is
# matched on its callee and the absence of arguments; its nested sub-expressions are walked by index,
# never through as.list, which would materialise an empty argument slot (a `foo(x = )`) as R's
# missing-argument symbol and make the walk read a value that stands for nothing.
calls_guard <- function(expr) {
  if (is.call(expr) &&
      length(expr) == 1L &&
      is.symbol(expr[[1L]]) &&
      identical(as.character(expr[[1L]]), "register_render_halt_guard")) {
    return(TRUE)
  }
  if (!is.call(expr)) {
    return(FALSE)
  }
  for (i in seq_along(expr)[-1L]) {
    if (calls_guard(expr[[i]])) {
      return(TRUE)
    }
  }
  FALSE
}

# Whether the first chunk of the assembled document — the entry document read through the shared
# module, its includes spliced to the order a render runs them — is the chunk that registers the
# guard. The first chunk is the first row the reader marks as not an inline span: a render runs an
# inline span (its YAML header's first, reproduced here on Quarto 1.11.9 / knitr 1.52: a subtitle
# holding `` `r …` `` is evaluated ahead of the first chunk), but a span is no chunk and its error is
# never typeset (a body span holding stop() halts the render even under `execute: error: true`, so a
# span ahead of the guard cannot do what the guard prevents). A chunk's code runs in the render's
# session and can reach the store, so it is the chunk, not a span, that the guard must precede. The
# first non-inline row names the first chunk; it is the contiguous run of rows that starts there,
# because a chunk number is local to its file — a spliced `.R` and the document's own chunk can both
# be "1", so the chunk number alone cannot tell them apart. The run passes only when its parse calls
# the guard.
first_chunk_is_guard <- function(path, env) {
  seq <- env$document_chunks(path, dirname(path), env$project_root_of(path, reports_root()),
                             character(), FALSE)
  if (is.null(seq) || nrow(seq) == 0L || !any(!seq$inline)) {
    return(FALSE)
  }
  start <- which(!seq$inline)[[1L]]
  # A chunk is identified by its file and its number: a spliced `.R` and the entry document's own
  # guard are both "chunk 1", so only the pair separates them. The first chunk is the run of rows
  # that share the first non-inline row's (file, chunk).
  same_chunk <- seq$file[start:nrow(seq)] == seq$file[start] &
    seq$chunk[start:nrow(seq)] == seq$chunk[start]
  next_change <- which(c(TRUE, diff(as.integer(same_chunk))) < 0L)
  end <- if (length(next_change)) start + next_change[[1L]] - 2L else nrow(seq)
  code <- seq$code[start:end]
  where <- paste0(basename(path), ", first chunk")
  tree <- env$parse_chunk_trees(code, where)
  any(vapply(tree$expressions, calls_guard, logical(1)))
}

test_that("every rendered document's first assembled chunk registers the guard", {
  env <- shared_reading()
  entries <- entry_documents()
  expect_gte(length(entries), 15L)
  for (entry in entries) {
    expect_true(
      first_chunk_is_guard(entry, env),
      info = paste0(entry, "'s first assembled chunk (includes expanded) must register the guard")
    )
  }
})

# Red-first: the walk must catch a chunk running ahead of the guard, not merely pass on a correctly
# ordered tree. Each scratch document stands in its own temporary directory, read through the same
# shared module, and must report the guard as NOT first — an ordering the real report tree never has.
# Were the walk to miss an ordering, one of these would wrongly pass.
scratch_tree <- function(with = function(dir) NULL) {
  dir <- tempfile(pattern = "halt-order-")
  dir.create(dir)
  write_lf("project:", file.path(dir, "_quarto.yml"))
  with(dir)
  normalizePath(dir)
}

# The guard chunk of a scratch document: it sources the real guard and registers it, exactly as a
# report's first chunk does, so its parse calls the guard the walk looks for. Fenced as a chunk,
# because r_code_of reads only fenced R from a `.qmd`/`.Rmd` document, never bare prose lines.
fence_r <- function(body) {
  paste0("```{r}\n", body, "\n```\n")
}
guard_code <- function() {
  fence_r(paste0("source('", gsub("\\\\", "/", normalizePath(report_path("common", "error-halt-guard.R"))), "')",
                 "\nregister_render_halt_guard()"))
}

test_that("the walk reports the guard as not first when code, an include, or a nested include precedes it", {
  env <- shared_reading()

  # 1. a code chunk standing before the guard in the entry document.
  entry <- file.path(scratch_tree(function(dir) {
    write_lf(paste0(fence_r("stop('boom')"), "\n", guard_code()), file.path(dir, "entry.Rmd"))
  }), "entry.Rmd")
  expect_false(first_chunk_is_guard(entry, env))

  # 2. an include before the guard, whose `.R` file holds bare code. That include stands outside any
  #    chunk, so a render would splice the `.R` as markdown and run nothing; what these cases pin is
  #    the reader's own rule — it reads a `.R` include target's lines as R — not what a render runs.
  dir <- scratch_tree(function(d) {
    write_lf("stop('boom')\n", file.path(d, "early.R"))
    write_lf(paste0("{{< include early.R >}}\n\n", guard_code()), file.path(d, "entry.Rmd"))
  })
  expect_false(first_chunk_is_guard(file.path(dir, "entry.Rmd"), env))

  # 3. an `.R` include nested in another, so the reader reaches that code two splices deep, still on a
  #    line ahead of the guard.
  dir <- scratch_tree(function(d) {
    write_lf("stop('boom')\n", file.path(d, "deep.R"))
    write_lf("{{< include deep.R >}}\n", file.path(d, "mid.Rmd"))
    write_lf(paste0("{{< include mid.Rmd >}}\n\n", guard_code()), file.path(d, "entry.Rmd"))
  })
  expect_false(first_chunk_is_guard(file.path(dir, "entry.Rmd"), env))

  # 4. a `.qmd` include before the guard, holding a fenced chunk. Quarto splices a `.qmd` target's raw
  #    text just as it splices a `.R` one; what makes it a distinct route is that the reader picks up
  #    the fenced R chunk inside that spliced `.qmd` text: a reader that read a `.qmd` target as bare
  #    prose, or dropped its fenced chunks, would miss the code and call the guard first. This pins it.
  dir <- scratch_tree(function(d) {
    write_lf(paste0(fence_r("stop('boom')"), "\n"), file.path(d, "early.qmd"))
    write_lf(paste0("{{< include early.qmd >}}\n\n", guard_code()), file.path(d, "entry.Rmd"))
  })
  expect_false(first_chunk_is_guard(file.path(dir, "entry.Rmd"), env))

  # 5. a `.qmd` include nested in another `.qmd`, the chunk two document splices deep, still ahead.
  dir <- scratch_tree(function(d) {
    write_lf(paste0(fence_r("stop('boom')"), "\n"), file.path(d, "deep.qmd"))
    write_lf(paste0("{{< include deep.qmd >}}\n\n"), file.path(d, "mid.qmd"))
    write_lf(paste0("{{< include mid.qmd >}}\n\n", guard_code()), file.path(d, "entry.Rmd"))
  })
  expect_false(first_chunk_is_guard(file.path(dir, "entry.Rmd"), env))
})

# The same walk must judge a correctly ordered scratch document green, so the red cases above fail
# for the ordering and not for a fixture the walk cannot read.
test_that("the walk reports the guard as first when it leads a scratch document and its includes", {
  env <- shared_reading()
  dir <- scratch_tree(function(d) {
    write_lf("stop('boom')\n", file.path(d, "late.R"))
    write_lf(paste0(guard_code(), "\n{{< include late.R >}}\n"), file.path(d, "entry.Rmd"))
  })
  expect_true(first_chunk_is_guard(file.path(dir, "entry.Rmd"), env))

  # The guard ahead of a `.qmd` include that holds a chunk: green, the guard still leads. This is the
  # counterpart of red case 4 above — same `.qmd` route, guard first — so that case is red for the
  # ordering and not because the walk cannot read a `.qmd` include at all.
  dir <- scratch_tree(function(d) {
    write_lf(paste0(fence_r("stop('boom')"), "\n"), file.path(d, "late.qmd"))
    write_lf(paste0(guard_code(), "\n{{< include late.qmd >}}\n"), file.path(d, "entry.Rmd"))
  })
  expect_true(first_chunk_is_guard(file.path(dir, "entry.Rmd"), env))
})

# A front-matter inline span runs ahead of every chunk but is no chunk (its error is never
# typeset), so a document whose YAML header holds a span and whose first chunk is the guard stays
# green; inserting a real chunk ahead of the guard turns it red.
test_that("the walk ignores a front-matter inline span before the guard but not a chunk before it", {
  env <- shared_reading()

  # A front-matter inline span, then the guard chunk: the span is skipped, the guard is first.
  dir <- scratch_tree(function(d) {
    write_lf(paste0("---\nsubtitle: '`r \"sub\"`'\n---\n\n", guard_code()), file.path(d, "entry.Rmd"))
  })
  expect_true(first_chunk_is_guard(file.path(dir, "entry.Rmd"), env))

  # The same header, but a chunk stands ahead of the guard: red, a span cannot mask it.
  dir <- scratch_tree(function(d) {
    write_lf(paste0("---\nsubtitle: '`r \"sub\"`'\n---\n\n", fence_r("stop('boom')"), "\n", guard_code()),
             file.path(d, "entry.Rmd"))
  })
  expect_false(first_chunk_is_guard(file.path(dir, "entry.Rmd"), env))
})
