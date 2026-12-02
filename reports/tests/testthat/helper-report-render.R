# The render harness the report table tests share: the string resources and
# helpers a report's chunk needs, the labelled chunk of a table's file read
# through knitr's own extraction, one case run at a time, and the readers
# that take the built table apart — its header as a reader sees it, one body
# column's rendered text, the footnotes on a column's cells, and the widths
# `cols_width()` declared. The tests that use it are the resistance,
# microbiological-testing, and secondary-BSI table tests; they keep only
# their own assertions and the readers specific to one table.

report_path <- function(...) {
  rel <- file.path("..", "..", ...)
  if (file.exists(rel) || dir.exists(rel)) rel
  else file.path("reports", ...)
}

# The render evaluates its chunks in the document's global environment and
# gt reads the width formulas' variables along the search path — so the
# setup the harness supplies stands in the global environment too, which is
# also what the chunk's own assignments add to; `render_case` removes
# everything an added case leaves. The `<<-` assignments land in the global
# environment except where the shared helper files already bind the name —
# `logDebug` is rebound in the helpers' own environment — and none of the
# sourced common helpers reads `logDebug`, so both homes behave the same.
# The string layer reads its files relative
# to the report directory, as the render does. The report's own definitions
# are read out of its _setup.qmd one top-level assignment at a time by target
# name — _setup.qmd is render machinery and is not sourced whole.
# `ci_pattern_wrap` keeps its `knitr::is_latex_output()` branch; under
# testthat that is FALSE, so the non-LaTeX branch stands.
install_render_setup <- function(report, ci) {
  suppressMessages(library(gt))
  old <- setwd(report_path(report))
  on.exit(setwd(old))
  logDebug <<- function(...) invisible(NULL)
  source("../common/helpers.R")
  source("../common/infectious-agent-rows.R")
  localeObj <<- list(language = "en")
  locale_gt <<- "en"
  ci_config <<- ci
  include_rate_ci <<- ci %in% c("all", "rate")
  include_pooled_ci <<- ci %in% c("all", "pooled")
  include_quartile_ci <<- ci %in% c("all", "quartiles")
  ci_pattern_inline <<- "{1} ({2}–{3})"
  sparse_threshold <<- 16L
  params <<- list()
  infectious_agent_rows <<- "groups"
  setup_src <- knitr::purl("_setup.qmd", quiet = TRUE,
                           output = tempfile(fileext = ".R"))
  setup_def <- function(name) {
    e <- Filter(function(x) {
      is.call(x) && identical(as.character(x[[1]]), "<-") &&
        identical(as.character(x[[2]]), name)
    }, as.list(parse(setup_src)))
    stopifnot(length(e) == 1L)
    eval(e[[1]], envir = globalenv())
  }
  setup_def("compute_col_widths")
  setup_def("wrap_ci_default")
  setup_def("ci_pattern_wrap")
  setup_def("ci_pattern_default")
  sR <<- get_string_resources(localeObj)
  invisible(TRUE)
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
# dependency and needs helpers the harness does not supply.
build_table_chunk <- function(report, label) {
  purled <- knitr::purl(report_path(report, "tables",
    paste0("_tbl-", sub("^tbl-", "", label), ".qmd")), quiet = TRUE,
    output = tempfile(fileext = ".R"))
  lines <- readLines(purled, warn = FALSE)
  sep <- grep("^## -{4}", lines)
  ends <- c(sep[-1L], length(lines) + 1L)
  region <- which(vapply(seq_along(sep), function(i) any(grepl(
    paste0("^#\\|[[:space:]]*label:[[:space:]]*", label, "[[:space:]]*$"),
    lines[(sep[i] + 1L):(ends[i] - 1L)])), logical(1)))
  stopifnot(length(region) == 1L, ends[region] - 1L >= sep[region] + 1L)
  from <- sep[region] + 1L
  to <- ends[region] - 1L
  eval_from <- from
  if (region > 1L) {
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

# Runs one case: the setup and the data in the global environment, the chunk
# through it, the built table back, and every name the case added removed
# again, so one case leaves nothing the next could read by mistake.
render_case <- function(report, ci, data_name, data_value, label) {
  before <- ls(globalenv())
  on.exit({
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup(report, ci)
  assign(data_name, data_value, envir = globalenv())
  build_table_chunk(report, label)
}

# The header a reader sees, in visible column order, out of the rendered
# HTML. `tab_spanner()` groups its columns into one block when it renders,
# so the order of the built table is not the order that stands on the page,
# and the order of the page is what these tests pin. The rows are taken
# apart as an HTML table grid: a column label stands where its `<th>`
# stands, one with a `rowspan` spans the header rows below it, and a
# spanner only lends its label to the columns it covers, which a lower row
# labels first. The stub's empty label leads the list; the footnote marks
# gt appends to a label are cut. `as_raw_html()` returns the HTML itself —
# `render_gt()` returns a Shiny render function, and gt fills nothing of
# the formatted table before it renders.
html_header <- function(gt_tbl) {
  html <- gt::as_raw_html(gt_tbl)
  start <- regexpr("<thead", html, fixed = TRUE)[1L]
  stop <- regexpr("</thead>", html, fixed = TRUE)[1L] + 7
  rows <- strsplit(substring(html, start, stop), "<tr", fixed = TRUE)[[1L]][-1L]
  # gt renders a `tab_header()` title inside the same `<thead>`; those
  # rows carry no column labels.
  rows <- rows[!vapply(rows, function(r) grepl("gt_heading", r, fixed = TRUE),
                       logical(1))]
  to_text <- function(body) {
    marks <- strsplit(body, "<span", fixed = TRUE)[[1L]]
    text <- trimws(gsub("<[^>]*>", "", if (length(marks)) marks[[1L]] else ""))
    text <- gsub("&thinsp;", "\u2009", text)
    gsub("&nbsp;", " ", text)
  }
  cells <- function(row) {
    ths <- strsplit(row, "<th", fixed = TRUE)[[1L]][-1L]
    lapply(ths, function(th) {
      open <- sub(">.*$", "", th)
      attr_num <- function(attr) {
        hit <- regexpr(paste0(attr, '="[0-9]+"'), open, perl = TRUE)
        if (hit[1L] < 0L) 1L else
          as.integer(sub('.*="([0-9]+)".*', "\\1",
                        regmatches(open, hit)[[1L]]))
      }
      list(
        text = to_text(sub("</th>.*$", "", sub("^[^>]*>", "", th))),
        colspan = attr_num("colspan"),
        rowspan = attr_num("rowspan"),
        label = grepl("gt_col_heading", open, fixed = TRUE))
    })
  }
  grid <- character(0)
  remaining <- integer(0)
  spanned <- list()
  for (row in rows) {
    cursor <- 1L
    for (cell in cells(row)) {
      while (cursor <= length(remaining) && remaining[[cursor]] > 0L)
        cursor <- cursor + 1L
      last <- cursor + cell$colspan - 1L
      if (last > length(grid)) {
        grid[(length(grid) + 1L):last] <- NA_character_
        remaining[(length(remaining) + 1L):last] <- 0L
      }
      if (cell$label || cell$rowspan > 1L) {
        grid[[cursor]] <- cell$text
        if (cell$rowspan > 1L) remaining[[cursor]] <- cell$rowspan
      } else if (cell$colspan > 1L) {
        spanned[[length(spanned) + 1L]] <-
          list(cols = cursor:last, text = cell$text)
      }
      cursor <- cursor + cell$colspan
    }
    remaining[remaining > 0L] <- remaining[remaining > 0L] - 1L
  }
  for (sp in rev(spanned))
    for (cc in sp$cols)
      if (is.na(grid[[cc]])) grid[[cc]] <- sp$text
  as.character(unname(grid))
}

# The rendered text of one body column, in row order, out of the rendered
# HTML; `column` names the header text, which may stand for two columns,
# and `nth` picks which of them. The stub's column is the rendered row's
# leading cell, not a `<td>`, so the data columns start one later. The
# reader cuts a cell at its first `<span`, which holds where gt puts a
# cell's footnote mark on the right — the placement every table here uses.
# A mark placed left of the text, or text gt itself wraps in a span, would
# read as empty; no table read here does either.
body_cells <- function(gt_tbl, column, nth = 1L) {
  html <- gt::as_raw_html(gt_tbl)
  labels <- html_header(gt_tbl)
  pos <- which(labels == column)
  stopifnot(length(pos) >= nth)
  td_index <- pos[[nth]] - 1L
  start <- regexpr("<tbody", html, fixed = TRUE)[1L]
  stop <- regexpr("</tbody>", html, fixed = TRUE)[1L] + 8
  rows <- strsplit(substring(html, start, stop), "<tr", fixed = TRUE)[[1L]]
  data_rows <- rows[vapply(rows, function(r) grepl("<td", r, fixed = TRUE),
                           logical(1))]
  to_text <- function(body) {
    marks <- strsplit(body, "<span", fixed = TRUE)[[1L]]
    text <- trimws(gsub("<[^>]*>", "", if (length(marks)) marks[[1L]] else ""))
    text <- gsub("&thinsp;", "\u2009", text)
    gsub("&nbsp;", " ", text)
  }
  vapply(data_rows, function(r) {
    tds <- strsplit(r, "<td", fixed = TRUE)[[1L]]
    to_text(sub("</td>.*$", "", sub("^[^>]*>", "", tds[[td_index + 1L]])))
  }, character(1))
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
  stopifnot(length(widths) > 0L)
  stats::setNames(widths, labels)
}
