# The case-mix figure harness: the fixture file neoipcr's figure builders
# generated (see reports/tests/tools/generate-case-mix-fixtures.R), and one
# runner that puts a case of it before the report's labelled figure chunk
# the way the render evaluates that chunk — the report's own definitions
# read out of its _setup.qmd, the chunk body evaluated in the global
# environment, and the chunk's fig-alt and fig-cap option expressions
# evaluated as the render evaluates them. The runner hands back the plots
# and strings as they stand, before removing everything the case added.
# `report_path`, `install_render_setup`, and `setup_definition` come from
# helper-report-render.R.

case_mix_fixtures <- function() {
  rel <- file.path("..", "fixtures", "case-mix-figures.rds")
  readRDS(if (file.exists(rel)) rel else
          file.path("reports", "tests", "fixtures", "case-mix-figures.rds"))
}

# One `!expr` chunk option of a region, evaluated as the render evaluates
# it: purl carries it as `#| key: !expr '<code>'`, one YAML-tagged option
# per line. The line is located by its key; the option value is read by the
# YAML parser, which returns the `!expr` tag's scalar as the code string
# without evaluating it, and that code is then evaluated as the render
# evaluates the option.
figure_option <- function(lines, key) {
  hit <- grep(paste0("^#\\|[[:space:]]*", key,
                     ":[[:space:]]*!expr[[:space:]]"), lines, value = TRUE)
  if (length(hit) != 1L) {
    rlang::abort(paste0("the figure chunk holds no single `", key,
                        "` option expression."))
  }
  # The option line goes to the parser with its `!expr` tag, as knitr's own
  # reader does through xfun: yaml.load with eval.expr = FALSE keeps the
  # tag's scalar as the code string under the option's key without
  # evaluating it. This is the read the render's parser performs; the
  # returned string is the same either way (probed).
  code <- yaml::yaml.load(sub("^#\\|[[:space:]]*", "", hit),
                          eval.expr = FALSE)[[key]]
  eval(parse(text = code), envir = globalenv())
}

# One case through one figure file: `file` the file under the report's
# `figures/` directory, `label` the chunk's label, the data under
# `data_name` (reference_data or benchmark_data, as the report names it),
# and `setup_names` the report's own top-level definitions the chunk reads
# beyond what install_render_setup gives. ggplot2, dplyr, and patchwork
# stand attached while the chunk runs, for the packages the chunk's own
# code calls (the render's _setup.qmd attaches more; these figure chunks
# use none of the rest). The return holds the plots by value, so they
# survive the runner leaving the environment as it found it.
run_figure_case <- function(report, file, label, data_name, data_value,
                            setup_names = character()) {
  before <- ls(globalenv())
  attached <- c("ggplot2", "dplyr", "patchwork")
  on.exit({
    for (pkg in rev(attached)) {
      if (paste0("package:", pkg) %in% search()) {
        suppressMessages(detach(paste0("package:", pkg), character.only = TRUE))
      }
    }
    added <- setdiff(ls(globalenv()), before)
    if (length(added) > 0L) rm(list = added, envir = globalenv())
  })
  install_render_setup(report, "none")
  suppressMessages(for (pkg in attached) library(pkg, character.only = TRUE))
  for (name in setup_names) setup_definition(report, name)
  assign(data_name, data_value, envir = globalenv())
  purled <- knitr::purl(report_path(report, "figures", file), quiet = TRUE,
                        output = tempfile(fileext = ".R"))
  lines <- readLines(purled, warn = FALSE)
  sep <- grep("^## -{4}", lines)
  ends <- c(sep[-1L], length(lines) + 1L)
  region <- which(vapply(seq_along(sep), function(i) any(grepl(
    paste0("^#\\|[[:space:]]*label:[[:space:]]*", label, "[[:space:]]*$"),
    lines[(sep[i] + 1L):(ends[i] - 1L)])), logical(1)))
  if (length(region) != 1L || ends[region] - 1L < sep[region] + 1L) {
    rlang::abort(paste0("the figure file holds no labelled chunk `", label,
                        "` with a body to read."))
  }
  # A preceding chunk of localized prose is no dependency of the figure, as
  # helper-report-render.R reasons for the tables; a plain one runs first,
  # as the render runs it.
  eval_from <- sep[region] + 1L
  if (region > 1L) {
    prev <- lines[(sep[region - 1L] + 1L):(ends[region - 1L] - 1L)]
    if (!any(grepl("#\\|[[:space:]]*output:[[:space:]]*asis", prev)) &&
        !any(grepl("include_localised", prev)))
      eval_from <- sep[region - 1L] + 1L
  }
  body <- lines[eval_from:(ends[region] - 1L)]
  # The text the body prints — the note that stands in a figure too small to
  # draw — is captured as the body runs; a figure that draws prints nothing.
  # The body's last value, the plot, is hidden from the sink: printing it
  # into the capture would render it on the default device and leave a
  # Rplots.pdf in the test directory.
  text <- paste(capture.output(suppressWarnings(suppressMessages(
    invisible(eval(parse(text = paste(body, collapse = "\n")),
                   envir = globalenv()))))), collapse = "\n")
  region_lines <- lines[(sep[region] + 1L):(ends[region] - 1L)]
  # The built panels are read here, while the names the aesthetics
  # captured (the density factors the chunks compute) still stand: a build
  # after the cleanup would look those names up in a cleaned environment.
  # The render keeps its names for the whole document, where they stand
  # through the figure's build.
  build_plot <- function(name) {
    plot <- get0(name, envir = globalenv())
    if (is.null(plot)) NULL else ggplot2::ggplot_build(plot)
  }
  built <- list(A = build_plot("A_plot"), B = build_plot("B_plot"))
  list(
    A = get0("A_plot", envir = globalenv()),
    B = get0("B_plot", envir = globalenv()),
    built = built,
    text = text,
    check = get0("check_figure_interpretation", envir = globalenv()),
    alt = figure_option(region_lines, "fig-alt"),
    cap = figure_option(region_lines, "fig-cap"))
}

# Whether a built panel draws a legend: the table keeps all five guide-box
# slots whether or not a legend is drawn, so the test is the slot having
# grown to a positive height. ggplot2::ggplot_gtable() sizes the guides on
# R's default device — probed: dev.cur() goes from the null device (1) to a
# pdf device (2) across the call — which under Rscript opens and writes an
# Rplots.pdf in the working directory. The table is built on a null device
# opened here and closed on exit, so it draws nowhere.
built_has_legend <- function(built_plot) {
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  gt <- ggplot2::ggplot_gtable(built_plot)
  rows <- unique(gt$layout$t[grepl("guide-box", gt$layout$name)])
  any(vapply(rows, function(row)
    grid::convertUnit(gt$heights[[row]], "cm", valueOnly = TRUE) > 0,
    logical(1)))
}

# The classes of a ggplot's layers' geoms, in layer order.
layer_geoms <- function(plot) {
  vapply(plot$layers, function(layer) class(layer$geom)[1L], character(1),
         USE.NAMES = FALSE)
}

# The x limits the coord holds, read from whichever of the differently named
# fields the installed ggplot2 keeps them in.
coord_x_limits <- function(plot) {
  coord <- plot$coordinates
  if (!is.null(coord$limits$x)) coord$limits$x else coord$x.lim
}

# The one curve's built coordinates: the built plot's data for the single
# GeomLine layer. A figure drawing no line, or two, is not this shape.
built_curve <- function(built_plot) {
  line_layers <- which(vapply(built_plot$plot$layers,
    function(layer) inherits(layer$geom, "GeomLine"), logical(1)))
  if (length(line_layers) != 1L) {
    rlang::abort(paste0("expected exactly one line layer, found ",
                        length(line_layers)))
  }
  built_plot$data[[line_layers]]
}
