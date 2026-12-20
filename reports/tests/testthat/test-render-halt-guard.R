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

# The property that separates this guard from one that reads the `error` OPTION: evaluate's
# stop_on_error scale (measured: 0 continues over the error, 1 stops without signalling, 2 halts)
# is not truthiness, and a chunk reaches the output hook with a numeric `error` however the option
# got there. A guard that halted only when isTRUE(options$error) and otherwise handed knitr's
# default hook back lets `error: 1` and `error: 0` typeset the error into the report; these two
# knits are red under that option-reading guard (measured on knitr 1.52). The same mutant also goes
# red on the alias and option-hook cases above — those two exist to catch exactly that design on
# their channels — so what these two add is the numeric channel, a third one no reading of the
# option can close, and `error: 2`, which halts in evaluate before the hook is ever reached, needs
# no guard of its own.
test_that("a render whose error is the numeric 1 stops at the failing chunk", {
  clear_knitr_stores()
  msg <- knit_guarded(c(
    "```{r setup}",
    "#| include: false",
    "knitr::opts_chunk$set(error = FALSE)",
    paste0("source('", guard_file(), "')"),
    "register_render_halt_guard()",
    "```",
    "```{r boom}",
    "#| error: 1",
    "stop('boom')",
    "```"))
  clear_knitr_stores()
  expect_match(msg, "render halt guard", fixed = TRUE)
  expect_match(msg, "chunk 'boom'", fixed = TRUE)
})

test_that("a render whose error is the numeric 0 and include false stops at the failing chunk", {
  clear_knitr_stores()
  msg <- knit_guarded(c(
    "```{r setup}",
    "#| include: false",
    "knitr::opts_chunk$set(error = FALSE)",
    paste0("source('", guard_file(), "')"),
    "register_render_halt_guard()",
    "```",
    "```{r boom}",
    "#| include: false",
    "#| error: 0",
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
# the gate cannot drift apart on what a document's chunk order is.
#
# Which documents a render runs is what Quarto itself decides, so this derives the set from
# Quarto's own walk. Each report is its own Quarto project and none sets `project: render:`,
# so Quarto (quarto-cli 1.11.9 src/project/project-context.ts:1016-1136; its ignore globs at
# :953-961) walks the project directory and renders every file an engine handles, skipping any
# path with a `_`- or `.`-prefixed segment, a `README.Rmd`, `README.rmd`, `README.qmd`, or
# `README.md`, the agent and companion globs it names (`CLAUDE.md` and `CLAUDE.local.md`,
# `AGENTS.md` and `AGENTS.local.md`, `*.llms.md`), and the engines' ignored directories — the
# notebook engine's `venv` and `env` (quarto-cli 1.11.9 src/execute/jupyter/jupyter.ts:120-122)
# and the Rmd engine's `renv`, `packrat`, and `rsconnect` beside the base `node_modules`
# (src/execute/rmd.ts:87-89; src/execute/engine.ts:397-408). Quarto's walk reads none of these from
# a project's own `.gitignore`; the `.md`
# files the project `.gitignore` files name are untracked and so absent from a checkout, so
# `list.files` never sees them either way. An engine here handles the
# executable documents whose chunks a render runs: the markdown engine takes `.qmd`, `.md`, and
# `.markdown` (quarto-cli 1.11.9 src/execute/markdown.ts:23,39), the notebook engine `.ipynb`, and
# the Rmd engine `.rmd` and `.rmarkdown` (src/execute/rmd.ts:52), the reports' entry documents. Two
# inputs Quarto renders are left out of this walk: a knitr spin script, a plain `.R` file whose
# `#'` lines form a `#' ---` header block, and a percent script, a `.r` file holding `# %%` cells;
# no report holds either today, and a document of either kind stands outside the guard this walk
# provides. The shared
# `reports/common/` holds no `_quarto.yml`, so it is no project and nothing there renders:
# `reports/common/font-comparison.qmd` in particular is referenced by nothing and holds no R
# chunk, so no report renders it and it is rightly absent from this set.
report_root <- function() normalizePath(report_path("."), winslash = "/", mustWork = FALSE)

project_dirs <- function(root = report_root()) {
  # Quarto recognizes a project by `_quarto.yml` or `_quarto.yaml` (quarto-cli 1.11.9
  # src/project/project-shared.ts:120-124), so both spellings mark a project here.
  Filter(function(d) any(file.exists(file.path(d, c("_quarto.yml", "_quarto.yaml")))),
         list.dirs(root, recursive = FALSE, full.names = TRUE))
}

entry_documents <- function(root = report_root()) {
  skip <- function(rel) {
    seg <- strsplit(rel, "/", fixed = TRUE)[[1]]
    base <- seg[[length(seg)]]
    any(startsWith(seg, "_") | startsWith(seg, ".")) ||
      any(seg %in% c("node_modules", "renv", "packrat", "rsconnect", "venv", "env")) ||
      grepl("^README\\.[Rrq]?md$", base) ||
      base %in% c("CLAUDE.md", "CLAUDE.local.md", "AGENTS.md", "AGENTS.local.md") ||
      grepl("[.]llms[.]md$", base)
  }
  docs <- character()
  for (p in project_dirs(root)) {
    fs <- list.files(p, recursive = TRUE, full.names = TRUE)
    rel <- substring(fs, nchar(p) + 2L)
    keep <- !vapply(rel, skip, logical(1)) &
      tolower(tools::file_ext(fs)) %in% c("qmd", "rmd", "rmarkdown", "ipynb", "md", "markdown")
    docs <- c(docs, fs[keep])
  }
  docs
}

# The set a render runs must hold every document that splices `_content.qmd`, so the
# derivation cannot quietly drop one the render runs. This is the cross-check, not the
# definition; entry documents are chosen by Quarto's input walk, not by the splice.
splices_content <- function(files) {
  Filter(function(f) any(grepl("{{< include _content.qmd >}}", readLines(f, warn = FALSE), fixed = TRUE)),
         files)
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
# never through as.list, which would materialize an empty argument slot (a `foo(x = )`) as R's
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
# The first chunk is the guard only if it runs. knitr runs a chunk only when its `eval` option
# resolves to TRUE, so a guard chunk whose `eval` keeps it from running registers the hook in its
# parse but never at run time — what a parse-only check misses. Both forms the shared reader keeps
# are read: a header option as `.chunk_options(<label>, eval = ...)`, and a `#| eval: ...` block
# option in the run of leading `#|` lines before the chunk's first statement, which the render reads
# as one YAML map. This is a conservative static rule, not knitr's full evaluation: the chunk runs
# only when `eval` is absent or clearly TRUE (`TRUE`/`T` in a header, a YAML `true`/`yes`/`on` in a
# block option). A value this rule cannot confirm as TRUE — a false word; a number (knitr treats a
# numeric `eval` as a line selector, so a later `register_render_halt_guard()` is skipped); or a
# block map it cannot turn into a logical `eval` (a duplicated key, which aborts the render; an
# `!expr` tag, which the render evaluates and runs but the yaml package leaves as a character string
# under its default) — is treated as keeping the guard from running.
first_chunk_disables_eval <- function(code) {
  exprs <- tryCatch(parse(text = paste(code, collapse = "\n")), error = function(e) NULL)
  for (ex in exprs) {
    if (is.call(ex) && identical(as.character(ex[[1L]]), ".chunk_options")) {
      arg_names <- names(ex)
      if (!is.null(arg_names) && any(arg_names == "eval")) {
        v <- ex[[which(arg_names == "eval")[[1L]]]]
        if (!(identical(v, TRUE) || (is.symbol(v) && identical(as.character(v), "T")))) {
          return(TRUE)
        }
      }
    }
  }
  # Block options are the contiguous run of leading `#|` lines before the first statement. xfun
  # passes that run to the yaml package only when its first line opens with a `key:` pair — the
  # colon followed by a space or the line's end — then reads the
  # whole run as one map; a run whose first line opens otherwise xfun hands to `csv_options()`,
  # which parses the lines as R `key = value` pairs, commas carrying further options (measured on
  # xfun 0.62, whose routing predicate the branch below mirrors). Mirroring both makes a quoted
  # `"eval":` key, a trailing comment, and a boolean
  # resolve as the render reads them, where a per-line match on `eval` would miss a quoted key and
  # let a chunk the render never runs be counted as running, and makes `#| eval = FALSE` skip its
  # chunk as surely as `#| eval: false` does. A map this cannot turn into a logical `eval` — a
  # duplicated key, which aborts the render, or an `!expr` value the yaml package leaves a character
  # string without `eval.expr` (a warning this read raises but the render's own does not) — keeps the
  # guard from running; a run that parses with no `eval` key keeps knitr's default TRUE and runs.
  body_rows <- code[!grepl("^\\.chunk_options[(]", code, perl = TRUE)]
  lead <- character()
  i <- 1L
  while (i <= length(body_rows) && grepl("^#[|]", body_rows[[i]])) {
    lead <- c(lead, sub("^#[|][ \t]*", "", body_rows[[i]]))
    i <- i + 1L
  }
  if (length(lead) == 0L) {
    return(FALSE)
  }
  opts <- if (grepl("^[^ :]+:($|\\s)", lead[[1L]])) {
    tryCatch(suppressWarnings(yaml::yaml.load(paste(lead, collapse = "\n"))), error = function(e) NULL)
  } else {
    tryCatch(xfun::csv_options(lead), error = function(e) NULL)
  }
  if (!is.list(opts)) {
    return(TRUE)
  }
  # A run with no `eval` key keeps knitr's default TRUE and runs; only a value that is not the TRUE the
  # render keeps — a FALSE, a `0`, or an `!expr` string the yaml package leaves unevaluated — disables
  # it. Index by name exactly, since `$` would partial-match an `eval`-prefixed key such as
  # `eval-strict` and read it as the chunk's `eval`.
  if (!"eval" %in% names(opts)) {
    return(FALSE)
  }
  !isTRUE(opts[["eval"]])
}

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
  # The chunk must run, not merely call the guard in its parse: an `eval: false` first chunk is
  # never evaluated, so it registers nothing and cannot be the guard running first.
  if (first_chunk_disables_eval(code)) {
    return(FALSE)
  }
  where <- paste0(basename(path), ", first chunk")
  tree <- env$parse_chunk_trees(code, where)
  any(vapply(tree$expressions, calls_guard, logical(1)))
}

test_that("every rendered document's first assembled chunk registers the guard", {
  env <- shared_reading()
  projects <- project_dirs()
  entries <- entry_documents()
  # Not a hard-coded count, but the set must not be empty: a derivation that finds no project, or
  # no rendered document, would otherwise pass every per-project loop below by iterating nothing.
  expect_true(length(projects) > 0L,
    info = "no report project was found, so the render set cannot be guarded at all")
  expect_true(length(entries) > 0L,
    info = "the derivation found no rendered document to check")
  # Each report project must contribute a rendered document, so a derivation that stops reaching a
  # project fails here on that project's name rather than hiding behind a count.
  for (p in projects) {
    contributed <- entries[startsWith(entries, paste0(p, "/"))]
    expect_true(length(contributed) > 0L,
      info = paste0(basename(p), " must contribute at least one rendered document"))
  }
  # The derived set must hold every document that splices `_content.qmd`, so the derivation
  # cannot drop one the render runs and leave its chunk order unguarded.
  all_qmd <- list.files(report_root(), pattern = "[.]qmd$", recursive = TRUE, full.names = TRUE)
  for (s in splices_content(all_qmd)) {
    expect_true(s %in% entries,
      info = paste0(s, " splices _content.qmd but the derived render set dropped it"))
  }
  for (entry in entries) {
    expect_true(
      first_chunk_is_guard(entry, env),
      info = paste0(entry, "'s first assembled chunk (includes expanded) must register the guard")
    )
  }
})

test_that("the derived render set follows Quarto's walk, not content splicing", {
  # A project input Quarto renders need not splice any content: a page that only runs its own
  # chunks is a render input exactly as a splicing one is, and its chunk order stands under this
  # guard. This scratch project holds such a page, and the derivation, following Quarto's walk,
  # must include it — a set taken from which documents splice content would leave it unguarded.
  root <- normalizePath(tempfile(pattern = "derive-"), winslash = "/", mustWork = FALSE)
  dir.create(root)
  withr::defer(unlink(root, recursive = TRUE), teardown_env())
  proj <- file.path(root, "Proj")
  dir.create(proj)
  write_lf("project:\n", file.path(proj, "_quarto.yml"))
  page <- file.path(proj, "page.qmd")
  write_lf("```{r}\n1 + 1\n```\n", page)
  write_lf("text\n", file.path(proj, "_partial.qmd"))
  write_lf("text\n", file.path(proj, "README.qmd"))
  dir.create(file.path(proj, "sub"))
  write_lf("text\n", file.path(proj, "sub", ".hidden.qmd"))

  docs <- entry_documents(root)
  expect_true(normalizePath(page, winslash = "/", mustWork = FALSE) %in% docs,
    info = "a rendered project input that splices no content is in the derived set")
  expect_false(any(grepl("_partial", docs, fixed = TRUE)), info = "an underscore-prefixed name is no render input")
  expect_false(any(grepl("README", docs, fixed = TRUE)), info = "a README is no render input")
  expect_false(any(grepl(".hidden", docs, fixed = TRUE)), info = "a dot-prefixed segment is no render input")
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

# The walk judges whether the first chunk CALLS the guard in its parse; a chunk whose `eval` option
# is not TRUE never runs, so it registers nothing while its parse still names the guard. A non-TRUE
# `eval` is rejected in either form the shared reader keeps — a header option (read as
# `.chunk_options(..., eval = FALSE)`) or a `#| eval: ...` block option in the chunk's leading
# options (knitr merges the whole run of leading block options) — while an `eval` left at its default
# or set to TRUE still runs. The controls, the same guard chunk with `eval` absent or TRUE, stay
# green, so the red cases fail for the skipped chunk and not for a fixture the walk cannot read.
test_that("the walk reports the guard as not first when an eval option that is not TRUE skips it", {
  env <- shared_reading()
  guard_body <- paste0("source('", gsub("\\\\", "/", normalizePath(report_path("common", "error-halt-guard.R"))), "')",
                       "\nregister_render_halt_guard()")

  # A `#| eval: false` block option on the chunk's first body line.
  dir <- scratch_tree(function(d) {
    write_lf(paste0("```{r guard}\n#| eval: false\n", guard_body, "\n```\n"), file.path(d, "entry.Rmd"))
  })
  expect_false(first_chunk_is_guard(file.path(dir, "entry.Rmd"), env))

  # A header `eval=FALSE`, read as `.chunk_options(..., eval = FALSE)`.
  dir <- scratch_tree(function(d) {
    write_lf(paste0("```{r guard, eval=FALSE}\n", guard_body, "\n```\n"), file.path(d, "entry.Rmd"))
  })
  expect_false(first_chunk_is_guard(file.path(dir, "entry.Rmd"), env))

  # A run whose first line is no `key:` pair, xfun hands to csv_options, which parses the lines
  # as R `key = value` pairs (measured on xfun 0.62): `#| eval = FALSE` skips the chunk exactly
  # as `#| eval: false` does, on a route the yaml reader never sees.
  dir <- scratch_tree(function(d) {
    write_lf(paste0("```{r guard}\n#| eval = FALSE\n", guard_body, "\n```\n"), file.path(d, "entry.Rmd"))
  })
  expect_false(first_chunk_is_guard(file.path(dir, "entry.Rmd"), env))

  # A numeric `0` keeps the chunk from running too, in both forms (YAML `0` and R `eval = 0`).
  dir <- scratch_tree(function(d) {
    write_lf(paste0("```{r guard}\n#| eval: 0\n", guard_body, "\n```\n"), file.path(d, "entry.Rmd"))
  })
  expect_false(first_chunk_is_guard(file.path(dir, "entry.Rmd"), env))

  dir <- scratch_tree(function(d) {
    write_lf(paste0("```{r guard, eval = 0}\n", guard_body, "\n```\n"), file.path(d, "entry.Rmd"))
  })
  expect_false(first_chunk_is_guard(file.path(dir, "entry.Rmd"), env))

  # knitr merges the whole run of leading block options, so an `eval: false` on a LATER block line —
  # the layout the real guard chunks use (`#| include: false` first) — still skips the chunk.
  dir <- scratch_tree(function(d) {
    write_lf(paste0("```{r guard}\n#| include: false\n#| eval: false\n", guard_body, "\n```\n"),
             file.path(d, "entry.Rmd"))
  })
  expect_false(first_chunk_is_guard(file.path(dir, "entry.Rmd"), env))

  # Controls: `eval` absent, and `eval` TRUE in each form (incl. a later block line), all run green.
  dir <- scratch_tree(function(d) {
    write_lf(guard_code(), file.path(d, "entry.Rmd"))
  })
  expect_true(first_chunk_is_guard(file.path(dir, "entry.Rmd"), env))

  dir <- scratch_tree(function(d) {
    write_lf(paste0("```{r guard}\n#| include: false\n#| eval: true\n", guard_body, "\n```\n"),
             file.path(d, "entry.Rmd"))
  })
  expect_true(first_chunk_is_guard(file.path(dir, "entry.Rmd"), env))

  dir <- scratch_tree(function(d) {
    write_lf(paste0("```{r guard}\n#| eval: true\n", guard_body, "\n```\n"), file.path(d, "entry.Rmd"))
  })
  expect_true(first_chunk_is_guard(file.path(dir, "entry.Rmd"), env))

  # The csv_options TRUE, the control of the skipped csv run above: `#| eval = TRUE` runs.
  dir <- scratch_tree(function(d) {
    write_lf(paste0("```{r guard}\n#| eval = TRUE\n", guard_body, "\n```\n"), file.path(d, "entry.Rmd"))
  })
  expect_true(first_chunk_is_guard(file.path(dir, "entry.Rmd"), env))

  # A csv line whose value carries a colon: xfun routes on a `key:` followed by a space or the
  # line end, so `label=fig:guard` is no `key:` pair and the line goes to csv_options, which
  # yields label and eval = TRUE and the render runs the chunk (measured on xfun 0.62). The
  # mirror must route by the same predicate.
  dir <- scratch_tree(function(d) {
    write_lf(paste0("```{r guard}\n#| label=fig:guard, eval = TRUE\n", guard_body, "\n```\n"),
             file.path(d, "entry.Rmd"))
  })
  expect_true(first_chunk_is_guard(file.path(dir, "entry.Rmd"), env))

  dir <- scratch_tree(function(d) {
    write_lf(paste0("```{r guard, eval=TRUE}\n", guard_body, "\n```\n"), file.path(d, "entry.Rmd"))
  })
  expect_true(first_chunk_is_guard(file.path(dir, "entry.Rmd"), env))

  # The same TRUE with the spaced form and a second option: knitr reads `eval = TRUE, echo = FALSE`
  # into the same option, so the guard still runs.
  dir <- scratch_tree(function(d) {
    write_lf(paste0("```{r guard, eval = TRUE, echo = FALSE}\n", guard_body, "\n```\n"),
             file.path(d, "entry.Rmd"))
  })
  expect_true(first_chunk_is_guard(file.path(dir, "entry.Rmd"), env))

  # A trailing comment on the TRUE block option: the render reads the value through the yaml package,
  # which drops the comment, so the guard runs — a plain-text scan that read the raw line would not.
  dir <- scratch_tree(function(d) {
    write_lf(paste0("```{r guard}\n#| eval: true # keep the guard live\n", guard_body, "\n```\n"),
             file.path(d, "entry.Rmd"))
  })
  expect_true(first_chunk_is_guard(file.path(dir, "entry.Rmd"), env))

  # A block-option run the yaml package cannot parse into an `eval` (here a duplicated `eval`, which
  # it rejects and the render aborts on) is not confirmed to run, so the walk refuses to report the
  # guard as running first.
  dir <- scratch_tree(function(d) {
    write_lf(paste0("```{r guard}\n#| eval: true\n#| eval: false\n", guard_body, "\n```\n"),
             file.path(d, "entry.Rmd"))
  })
  expect_false(first_chunk_is_guard(file.path(dir, "entry.Rmd"), env))

  # A quoted block-option key `#| "eval": false`: the render's map read sees the key and skips the
  # chunk, so a guard written this way never runs. A per-line match on `eval` misses the quotes and
  # would wrongly report the guard as running first.
  dir <- scratch_tree(function(d) {
    write_lf(paste0("```{r guard}\n#| \"eval\": false\n", guard_body, "\n```\n"),
             file.path(d, "entry.Rmd"))
  })
  expect_false(first_chunk_is_guard(file.path(dir, "entry.Rmd"), env))

  # An `eval`-prefixed option (`eval-strict`) with no exact `eval` key: the render reads no `eval`
  # option and runs the guard. `$` on the parsed map partial-matches the prefixed key and would read
  # it as the chunk's `eval`, wrongly reporting the guard as skipped; the map is indexed by exact name.
  dir <- scratch_tree(function(d) {
    write_lf(paste0("```{r guard}\n#| label: g\n#| eval-strict: false\n#| include: false\n",
                    guard_body, "\n```\n"),
             file.path(d, "entry.Rmd"))
  })
  expect_true(first_chunk_is_guard(file.path(dir, "entry.Rmd"), env))
})

# The skipped-chunk consequence, observed in knitr itself rather than inferred from the parse: a
# guard chunk whose option disables evaluation never executes, so the output hook is never replaced
# and a later failing chunk's error is typeset and the render runs to completion. The identical
# chunk with evaluation left at its default registers the guard and stops that same render. This is
# what the parse-only order check cannot see, and it pins that the guard chunk must run.
test_that("a guard chunk skipped by eval:false never registers the hook, so the render does not halt", {
  clear_knitr_stores()
  guard_src <- paste0("source('", guard_file(), "')")
  halted <- knit_guarded(c(
    "```{r setup}", "#| include: false", guard_src, "register_render_halt_guard()", "```",
    "```{r boom}", "stop('boom')", "```"))
  clear_knitr_stores()
  expect_match(halted, "render halt guard", fixed = TRUE)

  clear_knitr_stores()
  skipped <- knit_guarded(c(
    "```{r setup}", "#| include: false", "#| eval: false",
    guard_src, "register_render_halt_guard()", "```",
    "```{r boom}", "stop('boom')", "```"))
  clear_knitr_stores()
  expect_equal(skipped, "the render completed without halting")
})
