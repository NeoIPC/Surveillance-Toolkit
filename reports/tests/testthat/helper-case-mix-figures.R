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
# evaluates the option. Named beyond the plain `figure_option` because
# helper-report-render.R defines a `figure_option` of its own, over a figure
# file's name: testthat runs the helpers in file-name order, and the later
# file's definition would silently replace this one.
case_mix_figure_option <- function(lines, key) {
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
  assign(data_name, data_value, envir = globalenv())
  # The data stands before the definitions are read: the reference-side
  # verdicts and states the merged figure chunks request compute from the
  # joined data, and the render reads those definitions the same way, after
  # its join has built the data.
  for (name in setup_names) setup_definition(report, name)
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
    alt = case_mix_figure_option(region_lines, "fig-alt"),
    cap = case_mix_figure_option(region_lines, "fig-cap"))
}

# One reference dataset through the Reference Report's figure of birth weights
# (`which` "bw") or gestational ages ("ga"), with the report's own definitions
# that its chunk and options read.
run_reference_figure <- function(which, dataset) {
  run_figure_case(
    "Reference-Report", sprintf("_fig-%s.qmd", which), paste0("fig-", which),
    "reference_data", dataset,
    setup_names = c(
      "figure_record_count", "figure_bars", "case_mix_figure_panel",
      "case_mix_figure_trim", "case_mix_figure_hatch", "hatched",
      "case_mix_figure_description",
      if (which == "bw") c("breaks_bw", "labels_bw", "birth_weight_words") else
        c("breaks_wk", "labels_wk", "gestational_age_words")))
}

# The figure helpers the Partner Report's figure chunks and their `!expr`
# options call, read out of its own _setup.qmd: a test that runs a figure
# chunk or evaluates one of its options installs these, as
# install_render_setup gives the prose helpers but not the figures'.
install_case_mix_figure_definitions <- function() {
  for (name in c("figure_record_count", "case_mix_figure_marks",
                 "case_mix_figure_panels", "case_mix_figure_description",
                 "label_bw", "week_labels", "gestational_age_words",
                 "birth_weight_words")) {
    setup_definition("Partner-Report", name)
  }
}

# One value of a case-mix figure as its screen-reader description states it:
# a gestational age stored at its week's middle as completed weeks alone,
# every other one rounded to whole days first and then divided into whole
# weeks and the days left, as its formatter does; a birth weight as
# spelled-out grams, a reference's at a multiple of 50 of them about. These
# build the description's value strings from the catalogue's value keys.
# Where a test states a reference side's values, it passes `reference`.
alt_gestational_age_words <- function(days) {
  if (days %% 7 == 3.5) {
    return(interp_alt("weeks_completed",
                      weeks = format_integer((days - 3.5) %/% 7)))
  }
  days <- round(days)
  rest <- days %% 7L
  interp_alt(
    if (rest == 1L) "weeks-days_day_one" else if (rest == 0L) "weeks"
    else "weeks-days",
    weeks = format_integer(days %/% 7L), days = format_integer(rest))
}

alt_birth_weight_words <- function(grams, reference = FALSE) {
  grams <- round(grams)
  interp_alt(if (reference && !is.na(grams) && grams %% 50 == 0) "about_grams" else "grams",
             grams = format_integer(grams))
}

# One value sentence of a case-mix description, by its catalogue key.
interp_alt <- function(key, ...) {
  interpolate_translation(sR$`fig-alt`$data[[key]], ...)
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

# The one bars layer's built coordinates, read by the geom's class: hatched
# ends stand as annotation layers before the bars, so the bars are no fixed
# position in the built data. A figure drawing no bars, or two, is not this
# shape.
built_bars <- function(built_plot) {
  col_layers <- which(vapply(built_plot$plot$layers,
    function(layer) inherits(layer$geom, "GeomCol"), logical(1)))
  if (length(col_layers) != 1L) {
    rlang::abort(paste0("expected exactly one column layer, found ",
                        length(col_layers)))
  }
  built_plot$data[[col_layers]]
}

# The hatched bands of a drawn panel, in layer order: a hatched end is one
# custom annotation layer, whose band its geom's parameters carry as the x
# range, infinite where it runs to the panel's border. A panel hatching nothing holds no such layer; a panel not drawn at
# all hands back an empty list like an unhatched one.
hatched_bands <- function(plot) {
  if (is.null(plot)) {
    return(list())
  }
  ann <- Filter(function(layer) inherits(layer$geom, "GeomCustomAnn"),
                plot$layers)
  unname(lapply(ann, function(layer) {
    c(layer$geom_params$xmin, layer$geom_params$xmax)
  }))
}

# The same built panel without its hatched bands.
without_hatching <- function(built_plot) {
  drawn <- !vapply(built_plot$plot$layers,
    function(layer) inherits(layer$geom, "GeomCustomAnn"), logical(1))
  built_plot$plot$layers <- built_plot$plot$layers[drawn]
  built_plot$data <- built_plot$data[drawn]
  built_plot
}

# A built panel as a reader sees it: the brightness of each pixel of its
# picture, 0 to 255, a row of the matrix for each column of pixels from the
# left, and a column for each row of pixels from the bottom. A Windows bitmap
# holds its pixels uncompressed, so base R reads it back; a picture of up to
# 256 colours holds an index into a palette. All of the panel is grey, so one
# colour channel tells its brightness.
drawn_panel <- function(built_plot) {
  file <- withr::local_tempfile(fileext = ".bmp")
  grDevices::bmp(file, width = 600, height = 300, type = "cairo")
  grid::grid.draw(ggplot2::ggplot_gtable(built_plot))
  grDevices::dev.off()
  raw <- readBin(file, "raw", file.size(file))
  number <- function(at, size) {
    readBin(raw[at + seq_len(size)], "integer", 1L, size, endian = "little")
  }
  bytes <- number(28L, 2L) / 8L
  width <- number(18L, 4L)
  height <- number(22L, 4L)
  line <- ceiling(width * bytes / 4) * 4
  pixels <- matrix(
    as.integer(raw[number(10L, 4L) + seq_len(line * height)]), nrow = line)
  channel <- pixels[(seq_len(width) - 1L) * bytes + 1L, , drop = FALSE]
  if (bytes == 1L) {
    palette <- as.integer(raw[14L + number(14L, 4L) + 4L * (0:255) + 1L])
    channel[] <- palette[channel + 1L]
  }
  channel
}
