# The render harness the report table tests share: the string resources and
# helpers a report's chunk needs, the labelled chunk of a table's file read
# through knitr's own extraction, one case run at a time, and the readers
# that take the built table apart — the labels its columns show in built
# order, which columns a spanner covers, one body column's rendered text,
# the footnotes on a column's cells and at its label, and the widths
# `cols_width()` declared. The tests that use it are the resistance,
# microbiological-testing, secondary-BSI, exposed-patients, surgery, and SSI
# rate table tests, and the printed-columns and withheld-notes tests that
# read the footnotes at labels; each keeps only its own assertions and the
# readers specific to its table.

report_path <- function(...) {
  rel <- file.path("..", "..", ...)
  if (file.exists(rel) || dir.exists(rel)) rel
  else file.path("reports", ...)
}

# The render evaluates its chunks in the document's global environment and
# gt reads the width formulas' variables along the search path — so the
# setup the harness supplies stands in the global environment too, which is
# also what the chunk's own assignments add to; `render_case` removes
# everything an added case leaves. The string layer reads its files relative
# to the report directory, as the render does. The report's own definitions
# are read out of its _setup.qmd one top-level assignment at a time by target
# name — _setup.qmd is render machinery and is not sourced whole.
# `ci_pattern_wrap` keeps its `knitr::is_latex_output()` branch, read when
# this setup is installed: under testthat it stands for the non-LaTeX
# format, and a test of the landscape branch drives
# `opts_knit$rmarkdown.pandoc.to` to "latex" itself before installing.
# `logging.R` is sourced as the render sources it, and it is what gives the
# harness's global environment the logging functions: a test that drives a
# data step reaches the real `logWarn`, whose line then rides the test's
# output, and the real `logDebug` answers logger's default threshold, which
# discards debug lines as the stand-ins of `helper-report-common.R` and
# `render_case` do.
install_render_setup <- function(report, ci) {
  before <- ls(globalenv())
  suppressMessages(library(gt))
  # The Partner Report's setup loads patchwork for the `/` composition that
  # ends its case-mix figure chunks; the harness loads it the same way, so
  # a figure chunk composes here as the render composes it.
  suppressMessages(library(patchwork, warn.conflicts = FALSE, quietly = TRUE))
  old <- setwd(report_path(report))
  on.exit(setwd(old))
  source("../common/parse-args.R")
  source("../common/helpers.R")
  source("../common/logging.R")
  source("../common/infectious-agent-rows.R")
  source("../common/interval-flags.R")
  source("../common/withheld.R")
  source("../common/antibiotic-table-shape.R")
  source("../common/legacy-dataset.R")
  source("../common/list-names.R")
  # The Partner Report's setup sources its outlier framework whole at the top,
  # so every table chunk can classify measures with `classify_metrics()`; the
  # harness sources it the same way the render does, standing in the global
  # environment like the files above. The Reference Report has no such file.
  if (identical(report, "Partner-Report"))
    source("metric-states.R")
  # Only the Reference Report has editions.
  if (identical(report, "Reference-Report"))
    source("../common/reference-editions.R")
  localeObj <<- list(language = "en")
  list_names <<- list()
  # An English report has no notice on its translation.
  report_translation <<- NULL
  locale_gt <<- "en"
  ci_config <<- ci
  include_rate_ci <<- ci %in% c("all", "rate")
  include_pooled_ci <<- ci %in% c("all", "pooled")
  include_quartile_ci <<- ci %in% c("all", "quartiles")
  ci_pattern_inline <<- "{1} ({2}–{3})"
  ci_pattern_text_inline <<- "{1} ({2})"
  sparse_threshold <<- 16L
  params <<- list()
  # The overview list reads the terms its withheld counts leave out; an
  # installed render context starts at nothing withheld, computed through
  # the reader the report's own setup calls so the default cannot drift
  # from that computation. A case withholds by naming a marked
  # `reference_data` and recomputing the assignment.
  overview_withheld_terms <<- withheld_overview_counts(list())
  # The nosocomial opening reads its severe-infections verdict beside the
  # flags it already read; the installed context starts at nothing
  # withheld, computed through the same reader the report's own setup
  # calls. A case withholds by naming a marked `reference_data` and
  # recomputing the assignment through `setup_definition()`.
  nosocomial_severe_withheld <<- withheld_is_withheld(
    list(), "incidence_density_rate_table", part = "n", keys = c(inf = "si"))
  # So do the opening on infectious agents and the methods text on the
  # resistance rates, which name a withheld count and a withheld table.
  infectious_agent_counts_withheld <<- FALSE
  # Its text above the table of infectious agents keeps the headings on the
  # page before the table's.
  show_infectious_opening <<- TRUE
  abr_table_withheld <<- FALSE
  refer_to_ast_table <<- FALSE
  infectious_agent_rows <<- "groups"
  # The Partner Report's _setup.qmd always defines the reference dataset the
  # tables read their comparison columns from, NULL where no reference file
  # stands beside the partner's; a test that renders against a real reference
  # assigns one itself before the case runs.
  if (identical(report, "Partner-Report") &&
      !exists("reference_data", envir = globalenv()))
    reference_data <<- NULL
  setup_src <- knitr::purl("_setup.qmd", quiet = TRUE,
                           output = tempfile(fileext = ".R"))
  setup_def <- function(name, optional = FALSE) {
    setup_definition(report, name, src = setup_src, optional = optional)
  }
  setup_def("compute_col_widths")
  # The Partner Report alone prints a department's second share.
  setup_def("share_col_widths", optional = TRUE)
  setup_def("wrap_ci_default")
  setup_def("ci_pattern_wrap")
  setup_def("ci_pattern_default")
  setup_def("summary_table_font_size")
  # The Reference header's licence imprint reads the copyright holder, the
  # citation, and whether the report is a review copy, as its _setup.qmd
  # defines them; the Partner setup defines none, so these three reads install
  # where the report's file has them and pass over where it has none.
  setup_def("copyright_holder", optional = TRUE)
  setup_def("citation_text", optional = TRUE)
  setup_def("review_copy", optional = TRUE)
  # The Reference Report's three infectious-agent table chunks read the slots
  # they try from the slot lists its `_setup.qmd` assigns; the Partner setup
  # names none of these, so these reads install where the report's file
  # assigns them and pass over where it does not.
  setup_def("abr_rate_slots", optional = TRUE)
  setup_def("infectious_agent_resistance_slots", optional = TRUE)
  setup_def("agent_per_infection_slots", optional = TRUE)
  setup_def("agent_species_slots", optional = TRUE)
  setup_def("agent_table_slots", optional = TRUE)
  setup_def("ci_pattern_text_wrap")
  setup_def("ci_pattern_text_default")
  setup_def("ci_pattern_text")
  sR <<- get_string_resources(localeObj)
  sR$decimal_mark <<- table_decimal_mark(locale_gt)
  # The names one install puts in the global environment are that file's
  # business and no other's: left standing, they let a later file read one
  # report's string layer, locale or slot list for its own. Each install
  # removes what it itself added, at the end of the file whose test called
  # it, so nothing a test binds afterwards is touched and the second install
  # of a file, adding nothing new, defers nothing.
  added <- setdiff(ls(globalenv()), before)
  if (length(added) > 0L) {
    withr::defer({
      present <- intersect(added, ls(globalenv()))
      if (length(present) > 0L) rm(list = present, envir = globalenv())
    }, envir = testthat::teardown_env())
  }
  invisible(TRUE)
}

# One top-level assignment out of a report's _setup.qmd, evaluated in the
# global environment: what `install_render_setup` uses for the helpers a
# table chunk needs, offered to the tests that pin the shape flags and the
# introductory sentences _setup.qmd computes for the prose files. The name
# must be assigned exactly once at the file's top level, or the read refuses.
# Where `optional` is set and the file assigns the name not at all, the read
# returns nothing instead; more than one top-level assignment still refuses.
# `src` is an already-purled _setup.qmd; without one the function purls the
# report's own, resolved from the test working directory.
setup_definition <- function(report, name, src = NULL, optional = FALSE) {
  if (is.null(src)) {
    src <- knitr::purl(report_path(report, "_setup.qmd"), quiet = TRUE,
                       output = tempfile(fileext = ".R"))
  }
  e <- Filter(function(x) {
    is.call(x) && identical(as.character(x[[1]]), "<-") &&
      identical(as.character(x[[2]]), name)
  }, as.list(parse(src)))
  if (length(e) == 0L && optional) {
    return(invisible(NULL))
  }
  if (length(e) != 1L) {
    rlang::abort(c(
      paste0("`", name, "` is not assigned exactly once at the top level"),
      i = "_setup.qmd must assign the name read once, for the harness to read it."))
  }
  eval(e[[1]], envir = globalenv())
}

# One labelled chunk of a report .qmd, whole, evaluated in the global
# environment as the render evaluates it. The label is sought two ways, as
# purl renders each: a chunk labelled in its fence header opens a `## ----`
# separator of that name — the way `_setup.qmd` holds its chunks, which the
# stored-path tests read, because `setup_definition` reads assignments
# assigned exactly once at the top level and a stored path assigns its name
# on two branches — while a chunk labelled with a `#|` line carries it as a
# comment inside its region, the way `build_labelled_chunk` finds its table
# chunk. A label matched other than exactly once, or opening a region
# without code, refuses loudly.
qmd_chunk <- function(path, label) {
  src <- knitr::purl(path, quiet = TRUE, output = tempfile(fileext = ".R"))
  lines <- readLines(src, warn = FALSE)
  sep <- grep("^## -{4}", lines)
  ends <- c(sep[-1L], length(lines) + 1L)
  region <- which(vapply(seq_along(sep), function(i) {
    starts <- startsWith(lines[sep[i]], paste0("## ----", label, "----"))
    any(starts || any(grepl(
      paste0("^#\\|[[:space:]]*label:[[:space:]]*", label, "[[:space:]]*$"),
      lines[(sep[i] + 1L):(ends[i] - 1L)])))
  }, logical(1)))
  if (length(region) != 1L || ends[region] - 1L < sep[region] + 1L) {
    rlang::abort(c(
      paste0("`", label, "` does not open exactly one region of the purled file"),
      i = paste0(
        "the .qmd file must hold the labelled chunk once, ",
        "for the harness to read it.")))
  }
  body <- parse(text = paste(
    lines[(sep[region] + 1L):(ends[region] - 1L)], collapse = "\n"))
  if (length(body) == 0L) {
    rlang::abort(c(
      paste0("the region of `", label, "` holds no code"),
      i = "an emptied chunk would leave its names unassigned; the test would fail on 'object not found'."))
  }
  eval(body, envir = globalenv())
}

setup_chunk <- function(report, label) {
  qmd_chunk(report_path(report, "_setup.qmd"), label)
}

# The English table headers, read the way a render reads them: the shared
# helpers in a fresh environment over the report directory. The zero-argument
# function supplies the call frame `on.exit` needs — inside a bare `local()`
# block it would register on nothing and leave the working directory in the
# report directory — and it restores even when the string layer throws.
header_en <- local((function() {
  old <- setwd(report_path("Partner-Report"))
  on.exit(setwd(old))
  env <- new.env(parent = parent.env(globalenv()))
  env$logDebug <- function(...) invisible(NULL)
  env$localeObj <- list(language = "en")
  source("../common/helpers.R", local = env)
  env$get_string_resources(env$localeObj)$table_headers
})())

# The labelled table chunk, through knitr's own extraction, evaluated as the
# render evaluates it: purl normalizes the document to R, fences every chunk
# with a `## ----` comment, and carries the chunk's options along as `#|`
# comment lines, which parse as they stand. The labelled chunk is the region
# between the separator heading its label and the next separator, so a
# chunk's end never depends on its options. The chunk that immediately
# precedes it runs too when it is plain R code: the table's shape-detection
# chunk stands apart because knitr evaluates a `!expr` chunk option before
# the chunk's own code, and the render runs it before the labelled chunk
# anyway. A preceding chunk that includes localized prose is not a
# dependency and needs helpers the harness does not supply. `preceding = FALSE`
# leaves the preceding chunk out, for a chunk that needs only the setup and not
# the chunk before it.
build_labelled_chunk <- function(path, label, preceding = TRUE) {
  purled <- knitr::purl(path, quiet = TRUE,
    output = tempfile(fileext = ".R"))
  lines <- readLines(purled, warn = FALSE)
  sep <- grep("^## -{4}", lines)
  ends <- c(sep[-1L], length(lines) + 1L)
  region <- which(vapply(seq_along(sep), function(i) any(grepl(
    paste0("^#\\|[[:space:]]*label:[[:space:]]*", label, "[[:space:]]*$"),
    lines[(sep[i] + 1L):(ends[i] - 1L)])), logical(1)))
  if (length(region) != 1L || ends[region] - 1L < sep[region] + 1L) {
    rlang::abort(paste0("the file holds no labelled chunk `", label,
                        "` with a body to read."))
  }
  from <- sep[region] + 1L
  to <- ends[region] - 1L
  eval_from <- from
  if (preceding && region > 1L) {
    prev_from <- sep[region - 1L] + 1L
    prev_to <- ends[region - 1L] - 1L
    prev <- lines[prev_from:prev_to]
    if (!any(grepl("#\\|[[:space:]]*output:[[:space:]]*asis", prev)) &&
        !any(grepl("include_localised", prev)))
      eval_from <- prev_from
  }
  suppressWarnings(suppressMessages(
    eval(parse(text = paste(lines[eval_from:to], collapse = "\n")),
         envir = globalenv())))
}

# The table's labelled chunk, through the shared region reader. `table` names
# the file's stem when the chunk's own label differs from it, as a callout chunk
# set inside a table file does; `preceding = FALSE` leaves that fold off, for a
# chunk that needs only the setup and not the preceding table chunk.
build_table_chunk <- function(report, label, table = NULL, preceding = TRUE) {
  # Every Partner table chunk reads the render's refusal list, which
  # `_setup.qmd` derives in one top-level assignment before any table chunk
  # runs; the harness evaluates that same assignment when the driven
  # environment carries the join, so a driven chunk sees the value the
  # report computes rather than a copy the harness keeps.
  if (identical(report, "Partner-Report") &&
      exists("benchmark_data", envir = globalenv(), inherits = FALSE)) {
    src <- knitr::purl(report_path(report, "_setup.qmd"), quiet = TRUE,
                       output = tempfile(fileext = ".R"))
    setup_definition(report, "not_comparable_tables", src = src)
    # The surgery chunk reads whether its table prints from `_setup.qmd`
    # (the section's prose reads the derived `surgery_prose_names_table`
    # there), as does the chunk on infectious-agent detection, which the
    # comparison texts name; the harness pulls the same readings so a case
    # built through it sees the state the render would.
    setup_definition(report, "surgery_table_state", src = src)
    setup_definition(report, "detection_table_printed", src = src)
  }
  stem <- if (is.null(table)) label else table
  # The infectious-agent table's state and the antibiotic table's layout now
  # stand before their sections' headings, which the landscape page carries;
  # the fold cannot reach them across the localized heading chunks, so the
  # driven chunk reads them through their own labelled chunks, as the render
  # has them.
  stem_key <- sub("^tbl-", "", stem)
  # The table of every rank runs the chunks of the table of the reporting
  # groups over the other slot, by a reference of knitr that the purled form of
  # its file alone cannot resolve; `test-reference-report-knit.R` and
  # `test-partner-report-knit.R` see it resolved.
  if (identical(stem_key, "infectious-agent-species")) {
    assign("agent_table_slots", get("agent_species_slots", envir = globalenv()),
           envir = globalenv())
    return(build_table_chunk(report, "tbl-agent-per-infection-rate",
                             preceding = preceding))
  }
  if (identical(stem_key, "agent-per-infection-rate"))
    qmd_chunk(report_path(report, "_content.qmd"), "agent_table_state")
  if (identical(stem_key, "antibiotic-utilization"))
    qmd_chunk(
      report_path(report, "tables", "_tbl-antibiotic-utilization.qmd"),
      "abx_table_state")
  build_labelled_chunk(
    report_path(report, "tables",
                paste0("_tbl-", sub("^tbl-", "", stem), ".qmd")),
    label, preceding = preceding)
}

# The figure's labelled chunk, read the same way out of the figures file the
# label belongs to, as `fig-bw` stands in `_fig-bw.qmd`. The chunk's ggplot
# object comes back and the names it assigns stand in the global environment,
# which is what the render does with them; the caller removes them.
build_figure_chunk <- function(report, label) {
  build_labelled_chunk(
    report_path(report, "figures",
                paste0("_fig-", sub("^fig-", "", label), ".qmd")), label)
}

# The region of a figure file's purled form that cats the sentence under the
# figure: the plain chunk whose condition tests the reference-side note,
# evaluated as the render evaluates it after the figure chunk. The harness
# stands in for the data reading above the sentence with the one marks field
# the sentence chunk reads, `marks$bars`; the marks a real figure chunk
# assigns hold more fields. The printed sentence comes back.
run_figure_sentence <- function(file, note_name, figure_printed) {
  purled <- knitr::purl(report_path("Partner-Report", "figures", file),
                        quiet = TRUE, output = tempfile(fileext = ".R"))
  lines <- readLines(purled, warn = FALSE)
  sep <- grep("^## -{4}", lines)
  ends <- c(sep[-1L], length(lines) + 1L)
  region <- which(vapply(seq_along(sep), function(i) any(grepl(
    paste0("nzchar(", note_name, ")"),
    lines[(sep[i] + 1L):(ends[i] - 1L)], fixed = TRUE)), logical(1)))
  expect_length(region, 1L)
  assign("marks", list(bars = figure_printed), envir = globalenv())
  paste(capture.output(suppressWarnings(suppressMessages(
    eval(parse(text = paste(lines[(sep[region] + 1L):(ends[region] - 1L)],
                            collapse = "\n")), envir = globalenv())))),
    collapse = "\n")
}

# The evaluated `!expr` of one figure chunk option, as knitr evaluates it:
# the option line of the purled form holds the code as a quoted string,
# which knitr parses and evaluates for the option's value.
figure_option <- function(file, option) {
  purled <- knitr::purl(report_path("Partner-Report", "figures", file),
                        quiet = TRUE, output = tempfile(fileext = ".R"))
  lines <- readLines(purled, warn = FALSE)
  line <- grep(paste0("^#\\|[[:space:]]*", option, ":[[:space:]]*!expr"),
               lines, value = TRUE)
  expect_length(line, 1L)
  code <- eval(parse(text = sub(
    paste0("^#\\|[[:space:]]*", option, ":[[:space:]]*!expr[[:space:]]*"),
    "", line[[1]])))
  eval(parse(text = code))
}

# Runs one case: the setup and the data in the global environment, the chunk
# through it, the built table back, and every name the case added removed
# again, so one case leaves nothing the next could read by mistake.
# `extras` stands in for the report parameters a case needs beyond the
# defaults the setup gives, which is what the document's YAML front would
# feed `params` in a render. `table` and `preceding` reach `build_table_chunk`
# unchanged, to drive a chunk whose label differs from its file or that stands
# apart from the chunk before it. `list_names` gives the names of NeoIPC's lists
# in the report's language.
render_case <- function(report, ci, data_name, data_value, label,
                        extras = list(), table = NULL, preceding = TRUE,
                        list_names = list()) {
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup(report, ci)
  if (length(extras) > 0L) params <<- modifyList(params, extras)
  list_names <<- list_names
  assign(data_name, data_value, envir = globalenv())
  # The report's own read of the threshold, the top-level _setup.qmd
  # assignment evaluated as the render runs it once the data stands in the
  # environment; `data_name` is the name that assignment reads, which every
  # render case gives it.
  setup_definition(report, "sparse_threshold")
  # The Reference Report's surgery chunk reads whether its table prints from
  # `_setup.qmd` (the section's prose reads the derived
  # `surgery_prose_names_table` there); the harness pulls that same reading so
  # a surgery case built through it sees the state the render would. The
  # Partner Report's reading sits beside the `not_comparable_tables`
  # derivation in `build_table_chunk`, which evaluates it for every Partner
  # chunk.
  if (identical(report, "Reference-Report") &&
      exists("reference_data", envir = globalenv(), inherits = FALSE)) {
    setup_definition(report, "surgery_table_printed")
  }
  build_table_chunk(report, label, table = table, preceding = preceding)
}

# The labels a reader sees, in the order the built table's columns stand.
# The boxhead's rows carry that order, which is the page's: gt's
# `tab_spanner()` gathers its columns beside one another there while it
# crowns them from a row above. Three boxhead entries are no column of the
# header: the row-group key, the hidden helper columns, and the stub column,
# which holds the row labels and shows no column heading — all three stay
# out of the list.
shown_labels <- function(gt_tbl) {
  bh <- gt_tbl$`_boxhead`
  as.character(unlist(bh$column_label[
    !bh$type %in% c("hidden", "row_group", "stub")]))
}

# The columns `tab_spanner()` gave its label: each spanner label of the
# built table with the variables it covers, as its spanner store recorded
# them. These are the variables, not the labels: the department's share is
# renamed to its header text, and the reference's keeps the engine's name.
spanner_members <- function(gt_tbl) {
  sp <- gt_tbl$`_spanners`
  stats::setNames(lapply(sp$vars, as.character), sp$spanner_label)
}

# The workings the interval engine stores beside the figures — effective
# values, degrees of freedom, design effects, flags, open-side marks, zero-note marks,
# department counts, and the utilization table's unconsumed share columns —
# and the interval text columns the merges consume are never printed, under
# whatever prefix or suffix the table's naming gives them.
engine_workings_shown <- function(gt_tbl) {
  shown <- shown_labels(gt_tbl)
  shown[grepl(
    "effective_value|ci_df|design_effect|no_interval|few_departments|sparse_data|df_low|few_patients|n_contributing_patients|zero_departments|entering_departments|quartile_departments|q1_zero_note|_ci_lower_open|_ci_upper_open|_share|n_receiving|n_any_antibiotic|ci_text|_open$",
    shown)]
}

# The rendered text of one body column, in row order, out of the built
# table's body — not the rendered HTML: a rate formula's footnote holds
# `$$…$$`, which gt renders to HTML only through the katex package, and a
# report's build machine has neither katex nor a reason to install one.
# `column` names the header text, which may stand for two columns, and
# `nth` picks which of them: the nth column of that label in the boxhead's
# order names the variable to read. `extract_cells()` builds the body it
# reads and returns its cells without footnote marks, as they render — the
# replacement of the tables' `sub_missing()` among them, which gt 1.4.0's
# own rendering carries into the extracted text (probed on the installed
# package). Where gt still reports a cell missing, the reader stands the
# em dash of gt's HTML context in its place, as the page does.
body_cells <- function(gt_tbl, column, nth = 1L) {
  bh <- gt_tbl$`_boxhead`
  visible <- !bh$type %in% c("hidden", "row_group", "stub")
  pos <- which(visible & as.character(unlist(bh$column_label)) == column)
  if (length(pos) < nth) {
    rlang::abort(paste0("the built table shows too few columns headed `",
                        column, "`."))
  }
  var <- as.character(bh$var[[pos[[nth]]]])
  cells <- gt::extract_cells(gt_tbl, columns = var, output = "html")
  if (length(cells) != nrow(gt_tbl$`_data`)) {
    rlang::abort("extract_cells did not answer one cell per body row.")
  }
  cells[is.na(cells)] <- "\u2014"
  as.character(cells)
}

# The text of a table's footnotes on one column's cells, in row order,
# named by the rendered row. Where two columns share a header text because
# a reference is shown, the department's column carries that text as its
# name and the reference's keeps the engine's column name.
cell_footnotes <- function(gt_tbl, column) {
  notes <- gt_tbl$`_footnotes`
  data_notes <- notes[notes$locname == "data" & notes$colname == column, ]
  stats::setNames(as.character(data_notes$footnotes),
                  data_notes$rownum)
}

# The footnotes gt placed at the labels of rows, keyed by the row. gt records
# these under its `stub` location.
stub_footnotes <- function(gt_tbl) {
  notes <- gt_tbl$`_footnotes`
  notes <- notes[notes$locname == "stub", ]
  stats::setNames(as.character(notes$footnotes), notes$rownum)
}

# The footnotes gt placed at column labels, keyed by the column's stored
# variable name — the display text where the chunk renamed the column before
# building the table. gt records these under its `columns_columns` location,
# probed on gt 1.4.0.
column_footnotes <- function(gt_tbl) {
  fn <- gt_tbl$`_footnotes`
  cols <- fn[fn$locname == "columns_columns", ]
  stats::setNames(as.character(cols$footnotes), cols$colname)
}

# The declared column widths in percent, named by their column, as
# `cols_width()` recorded them in the boxhead; the columns it left
# unlisted carry no width. gt stores what it was given in full — `pct()`
# is `paste0(x, "%")` — so a comparison to 100 needs no slack beyond
# floating-point noise.
declared_widths <- function(gt_tbl) {
  bh <- gt_tbl$`_boxhead`
  w <- unlist(unname(bh$column_width))
  pct <- endsWith(w, "%")
  widths <- as.numeric(sub("%$", "", w[pct]))
  labels <- as.character(unlist(bh$column_label))[pct]
  if (length(widths) == 0L) {
    rlang::abort("the built table declares no column width at all.")
  }
  stats::setNames(widths, labels)
}

# Whitespace collapsed to single spaces: the prose a render assembles across
# chunk boundaries is read as one line, since the seam's line break is the
# harness's, not the page's.
collapse_ws <- function(x) {
  gsub("[[:space:]]+", " ", paste(x, collapse = " "))
}

# A content file's prose, through the inline R over what the setup left in the
# environment: knitting the file's own line reads the choice a render makes
# from it, so the lead-in a static sentence shares with the sentence assembled
# beside it is observed at the seam the render leaves.
methods_text <- function(report, file) {
  src <- paste0(readLines(report_path(report, "content", file), warn = FALSE),
                collapse = "\n")
  knitr::knit(text = src, quiet = TRUE)
}

# The reader-facing note texts under a built table, in gt's order: the text of
# each `tab_source_note()`. gt stores them as a list in `_source_notes`, and a
# note added with `source_note = NULL` lands there as a NULL element, which gt
# leaves out of the rendered page; this helper returns the real texts, and a test
# tells an absent note from a real one by counting the NULLs against
# `length(gt_tbl$`_source_notes`)`.
source_note_texts <- function(gt_tbl) {
  notes <- gt_tbl$`_source_notes`
  as.character(unlist(Filter(Negate(is.null), notes)))
}
