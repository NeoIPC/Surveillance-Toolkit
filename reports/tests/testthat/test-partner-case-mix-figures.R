# The Partner Report's case-mix figures against the engine's benchmark join:
# the department's bars and curve stay as they are, the reference
# curve is scaled by count per bin (its stored span no longer matches the
# department's), an empty reference curve draws no line while the box plots
# still show both datasets, and the gestational-age axis breaks stand at the
# weeks' middles. A dataset's curve and marks print only from ten patient
# records with the measurement; the department's bars print wherever the
# figure prints, a figure without a single department record prints a note,
# and the caption says which panels stand while the screen-reader name says
# them, the quartiles and mean of every drawn dataset and the reference's
# own patient count. A
# reference whose box plot prints without a curve names its panels of its
# own, a figure joined from both dataset formats counts each dataset from
# the piece its own format carries, the bars stand at their bin's width
# however far the stored bins lie, and the note that stands in for a figure
# keeps a two-block shape whose caption carries the condition.

if (!requireNamespace("ggplot2", quietly = TRUE) ||
    !requireNamespace("patchwork", quietly = TRUE)) {
  # testthat turns a failed `library()` into a skip, and a skipped file
  # is green: the figures these tests build would silently go unprotected
  # wherever either package is absent, so its absence fails the suite
  # instead.
  rlang::abort(paste0("ggplot2 and patchwork are required to build the ",
                     "case-mix figures these tests read"))
}

# The report's own definitions the figure chunks read beyond the packages
# the runner attaches and what install_render_setup gives. Each reference-side
# verdict stands before the state that reads it, and both after the data: the
# states compute from the case's joined data and ask the verdicts (the
# comment above the state definitions in _setup.qmd says the harness must
# read the verdicts first).
figure_setup_names <- c("NeoIPC_pallette", "pal", "figure_record_count",
                        "case_mix_figure_marks", "case_mix_figure_panels",
                        "case_mix_figure_description", "label_bw",
                        "week_labels", "gestational_age_words",
                        "birth_weight_words",
                        "birth_weight_figure_ref_withheld",
                        "gestational_age_figure_ref_withheld",
                        "birth_weight_figure_ref_state",
                        "gestational_age_figure_ref_state")

# One case of the benchmark join, as the engine would have delivered it with
# so many department records: the department's frequency rows cut down to
# exactly `count` records, some rows of two records included — so the last
# kept row is capped rather than the row count trusted — and the marks
# carrying that count. The reference rows stand untouched.
with_own_records <- function(dataset, metric, count) {
  fig <- dataset[[metric]]
  own_fr <- dplyr::filter(fig$frequency, dataset == "own")
  if (count <= 0L) {
    kept <- own_fr[0L, , drop = FALSE]
  } else {
    ends <- cumsum(own_fr$n)
    j <- which(ends >= count)[1L]
    if (is.na(j)) {
      kept <- own_fr
    } else {
      kept <- own_fr[seq_len(j), , drop = FALSE]
      prior <- if (j > 1L) ends[j - 1L] else 0L
      kept$n[j] <- as.integer(count - prior)
    }
  }
  fig$frequency <- rbind(kept, dplyr::filter(fig$frequency, dataset != "own"))
  lp <- fig$location_parameters
  lp$n[lp$dataset == "own"] <- as.integer(count)
  fig$location_parameters <- lp
  dataset[[metric]] <- fig
  dataset
}

# The same with the reference's record count set, its data standing as
# stored: only the marks' n says how many records it has.
with_reference_records <- function(dataset, metric, count) {
  fig <- dataset[[metric]]
  lp <- fig$location_parameters
  lp$n[lp$dataset == "ref"] <- as.integer(count)
  fig$location_parameters <- lp
  dataset[[metric]] <- fig
  dataset
}

# The same joined to no reference data at all: the reference leaves every
# piece of the figure and the join's dataset names.
without_reference <- function(dataset, metric) {
  fig <- dataset[[metric]]
  fig$frequency <- dplyr::filter(fig$frequency, dataset == "own")
  fig$density <- dplyr::filter(fig$density, dataset == "own")
  fig$location_parameters <-
    fig$location_parameters[fig$location_parameters$dataset == "own", ,
                            drop = FALSE]
  fig$scale <- dplyr::filter(fig$scale, dataset == "own")
  dataset[[metric]] <- fig
  dataset$dataset_names <- "own"
  dataset
}

# NEOIPC-PERMANENT(dataset-format): a figure serialized before the record
# count moved into the marks exists in stored data and must keep counting
# from its frequency table — see the marker on figure_record_count() in
# reports/Partner-Report/_setup.qmd.
test_that("a figure joined from both dataset formats counts each from its own piece", {
  install_render_setup("Partner-Report", "none")
  setup_definition("Partner-Report", "figure_record_count")
  fixtures <- case_mix_fixtures()
  fig <- fixtures$benchmark$ref_trimmed$birth_weight_figure
  own_lp <- dplyr::filter(fig$location_parameters, dataset == "own")
  old_lp <- dplyr::filter(fig$location_parameters, dataset == "ref")
  old_lp$n <- NULL
  own_fr <- dplyr::filter(fig$frequency, dataset == "own")
  old_fr <- own_fr
  old_fr$dataset <- "ref"
  joined <- list(
    scale = fig$scale,
    frequency = dplyr::bind_rows(own_fr, old_fr),
    density = fig$density,
    location_parameters = dplyr::bind_rows(own_lp, old_lp))
  # The join of a figure that predates the record count in the marks: the
  # marks table carries one n column for both datasets, NA wherever the old
  # rows stand, while those rows' frequency table still holds their counts.
  expect_true(any(is.na(joined$location_parameters$n)))
  expect_equal(figure_record_count(joined, "own"), sum(own_lp$n))
  expect_equal(figure_record_count(joined, "ref"), sum(old_fr$n))
})

test_that("the trimmed reference curve stands over the department's bars by count per bin", {
  install_render_setup("Partner-Report", "none")
  fixtures <- case_mix_fixtures()
  res <- run_figure_case("Partner-Report", "_fig-bw.qmd", "fig-bw",
                         "benchmark_data", fixtures$benchmark$ref_trimmed,
                         setup_names = figure_setup_names)
  expect_true("GeomCol" %in% layer_geoms(res$A))
  density_own <- dplyr::filter(
    fixtures$benchmark$ref_trimmed$birth_weight_figure$density,
    dataset == "own")
  density_ref <- dplyr::filter(
    fixtures$benchmark$ref_trimmed$birth_weight_figure$density,
    dataset == "ref")
  own_n <- fixtures$benchmark$ref_trimmed$birth_weight_figure$
    location_parameters$n[1L]
  built <- res$built$A
  spacing_ref <- (max(density_ref$birth_weight) -
                    min(density_ref$birth_weight)) /
    (nrow(density_ref) - 1)
  expect_equal(built$data[[2]]$y,
               density_ref$density * own_n * 50 / spacing_ref,
               tolerance = 1e-8)
  # The department's own curve scales by the very rule the reference's
  # follows: the record count per bin over the spacing of its stored
  # points. The engine computes it from the department's recorded values
  # and trims it nowhere; a curve is trimmed on the reference side only.
  spacing_own <- (max(density_own$birth_weight) -
                    min(density_own$birth_weight)) / (nrow(density_own) - 1)
  expect_equal(built$data[[3]]$y,
               density_own$density * own_n * 50 / spacing_own,
               tolerance = 1e-8)
  expect_true(res$check)
})

test_that("the reference curve's weeks stand at their middles, bars and box plot alike", {
  install_render_setup("Partner-Report", "none")
  fixtures <- case_mix_fixtures()
  res <- run_figure_case("Partner-Report", "_fig-ga.qmd", "fig-ga",
                         "benchmark_data", fixtures$benchmark$ref_trimmed,
                         setup_names = figure_setup_names)
  built_a <- res$built$A
  # The breaks as the built panels drew them: the harness builds the plots
  # before it clears the names the chunk created, so the test reads the
  # figure rather than re-running its breaks function.
  x_breaks <- na.omit(res$built$A$layout$panel_params[[1]]$x$get_breaks())
  x_breaks_b <- na.omit(res$built$B$layout$panel_params[[1]]$x$get_breaks())
  expect_gt(length(x_breaks), 0L)
  expect_true(all(x_breaks %% 7 == 3.5))
  expect_true(all(x_breaks_b %% 7 == 3.5))
  # The visible week labels are panel B's — panel A blanks its axis text, so
  # its scale's default labels never reach the page. The renderer draws the
  # text the figure's own scale-labels function returns for the breaks the
  # panel drew (the built panel_params keeps only the raw breaks), so the
  # read is the figure's function across those breaks. This fixture's grid
  # is even weeks only, where every half-week label truncates and rounds
  # alike; the odd-week middle is pinned below, where the two readings part.
  x_scale <- res$B$scales$scales[[which(vapply(
    res$B$scales$scales, function(s) "x" %in% s$aesthetics,
    logical(1)))[1L]]]
  expect_true(is.function(x_scale$labels))
  brk_b <- na.omit(res$built$B$layout$panel_params[[1]]$x$get_breaks())
  expect_gt(length(brk_b), 0L)
  expect_equal(x_scale$labels(brk_b),
               paste(format(as.integer((brk_b - 3.5) / 7),
                            big.mark = sR$digit_group_separator),
                     sR$week_abbreviation, sep = sR$unit_separator))
  # 178.5 days is the middle of the 25th completed week. A label function
  # rounding its quotient (25.5 to 26) names the wrong week, and stays
  # invisible on this figure's even-week grid — the middle odd weeks are
  # what denser grids draw.
  expect_equal(x_scale$labels(178.5),
               paste(format(25L, big.mark = sR$digit_group_separator),
                     sR$week_abbreviation, sep = sR$unit_separator))
  density_ref <- dplyr::filter(
    fixtures$benchmark$ref_trimmed$gestational_age_figure$density,
    dataset == "ref")
  own_n <- fixtures$benchmark$ref_trimmed$gestational_age_figure$
    location_parameters$n[1L]
  spacing_ref <- (max(density_ref$gestational_age) -
                    min(density_ref$gestational_age)) /
    (nrow(density_ref) - 1)
  expect_equal(built_a$data[[2]]$y,
               density_ref$density * own_n * 7 / spacing_ref,
               tolerance = 1e-8)
})

# NEOIPC-PERMANENT(dataset-format): a figure serialized before neoipcr
# 0349e55 has its gestational-age bars on whole weeks and must keep its
# labels there — see the marker on the bars' grid read in
# reports/Partner-Report/figures/_fig-ga.qmd.
test_that("a figure whose bars stand on whole weeks puts its week labels there too", {
  install_render_setup("Partner-Report", "none")
  fixtures <- case_mix_fixtures()
  # The earlier dataset format: neoipcr's ga7 once returned 7 times the
  # nearest week, so a figure stored before 0349e55 has its bars on whole
  # weeks, not the middles. The week labels must follow the bars, or each
  # stands half a week off its bar.
  dataset <- fixtures$benchmark$ref_trimmed
  fig <- dataset$gestational_age_figure
  fig$frequency$gestational_age_cat <-
    fig$frequency$gestational_age_cat - 3.5
  dataset$gestational_age_figure <- fig
  res <- run_figure_case("Partner-Report", "_fig-ga.qmd", "fig-ga",
                         "benchmark_data", dataset,
                         setup_names = figure_setup_names)
  x_breaks <- na.omit(res$built$A$layout$panel_params[[1]]$x$get_breaks())
  expect_gt(length(x_breaks), 0L)
  expect_true(all(x_breaks %% 7 == 0))
  x_breaks_b <- na.omit(res$built$B$layout$panel_params[[1]]$x$get_breaks())
  expect_gt(length(x_breaks_b), 0L)
  expect_true(all(x_breaks_b %% 7 == 0))
  # The labels follow the bars here too: panel B's scale-labels function,
  # read as the renderer calls it, names the whole week each break stands
  # on. (Only whole-week breaks can arise on this grid, so no half-week
  # quotient reaches the label function here.)
  f_scale <- res$B$scales$scales[[which(vapply(
    res$B$scales$scales, function(s) "x" %in% s$aesthetics,
    logical(1)))[1L]]]
  expect_true(is.function(f_scale$labels))
  expect_equal(f_scale$labels(x_breaks_b),
               paste(format(as.integer(x_breaks_b / 7),
                            big.mark = sR$digit_group_separator),
                     sR$week_abbreviation, sep = sR$unit_separator))
})

test_that("the gestational-age figure draws its legend only where both box plots stand", {
  install_render_setup("Partner-Report", "none")
  fixtures <- case_mix_fixtures()
  # Both datasets reach ten records: two box plots, so the figure draws a
  # legend and puts it under the panel.
  res <- run_figure_case("Partner-Report", "_fig-ga.qmd", "fig-ga",
                         "benchmark_data", fixtures$benchmark$ref_trimmed,
                         setup_names = figure_setup_names)
  expect_gte(nrow(res$built$B$data[[1]]), 2L)
  expect_true(built_has_legend(res$built$B))
  expect_identical(res$B$theme[["legend.position"]], "bottom")
  # Below the reference's tenth record only the department's box plot
  # stands: the figure has nothing left for a legend to name.
  nine_ref <- with_reference_records(fixtures$benchmark$ref_trimmed,
                                     "gestational_age_figure", 9L)
  res <- run_figure_case("Partner-Report", "_fig-ga.qmd", "fig-ga",
                         "benchmark_data", nine_ref,
                         setup_names = figure_setup_names)
  expect_equal(nrow(res$built$B$data[[1]]), 1L)
  expect_false(built_has_legend(res$built$B))
  expect_identical(res$B$theme[["legend.position"]], "none")
})

test_that("reading a built legend leaves no Rplots.pdf in the test directory", {
  install_render_setup("Partner-Report", "none")
  fixtures <- case_mix_fixtures()
  res <- run_figure_case("Partner-Report", "_fig-bw.qmd", "fig-bw",
                         "benchmark_data", fixtures$benchmark$ref_trimmed,
                         setup_names = figure_setup_names)
  stray <- file.path(getwd(), "Rplots.pdf")
  if (file.exists(stray)) file.remove(stray)
  on.exit(if (file.exists(stray)) file.remove(stray), add = TRUE)
  # ggplot_gtable(), which built_has_legend() calls, opens R's default
  # device on its own: built directly, it writes the stray file. The null
  # device the helper builds on must swallow it. A device still current
  # from an earlier test would absorb the write, so the assertion needs
  # the null device to be the one in place.
  expect_identical(unname(dev.cur()), 1L)
  expect_true(built_has_legend(res$built$B))
  expect_false(file.exists(stray))
})

test_that("the bars take their bin's width however far the stored bins stand apart", {
  install_render_setup("Partner-Report", "none")
  fixtures <- case_mix_fixtures()
  # Only the two outermost bins of the department carry a record: where a
  # bar takes its width from the gap between the bars present, these two
  # draw wide and cover every empty bin between them.
  dataset <- fixtures$benchmark$ref_trimmed
  fig <- dataset$gestational_age_figure
  own_fr <- dplyr::filter(fig$frequency, dataset == "own")
  two <- own_fr[c(1L, nrow(own_fr)), ]
  two$n <- 1L
  fig$frequency <- rbind(two, dplyr::filter(fig$frequency, dataset != "own"))
  lp <- fig$location_parameters
  lp$n[lp$dataset == "own"] <- 2L
  fig$location_parameters <- lp
  dataset$gestational_age_figure <- fig
  res <- run_figure_case("Partner-Report", "_fig-ga.qmd", "fig-ga",
                         "benchmark_data", dataset,
                         setup_names = figure_setup_names)
  col <- res$built$A$data[[1]]
  expect_equal(unique(col$xmax - col$xmin), 7)
  expect_equal(nrow(col), 2L)
})

test_that("an empty reference curve draws no line, and only what is drawn is named", {
  install_render_setup("Partner-Report", "none")
  fixtures <- case_mix_fixtures()
  res <- run_figure_case("Partner-Report", "_fig-bw.qmd", "fig-bw",
                         "benchmark_data", fixtures$benchmark$ref_empty_curve,
                         setup_names = figure_setup_names)
  expect_false("ref" %in% as.character(
    res$built$A$plot$scales$get_scales("colour")$get_breaks()))
  expect_equal(sum(layer_geoms(res$A) == "GeomLine"), 1L)
  expect_true("GeomCol" %in% layer_geoms(res$A))
  # Both datasets still stand in the box plots, so the legend keeps them.
  expect_true(built_has_legend(res$built$B))
  expect_identical(res$B$theme[["legend.position"]], "bottom")
  expect_identical(res$alt, paste(
    sR$`fig-alt`$`fig-bw`$`bnch-no-curve`,
    interp_alt("values-department",
               q1 = alt_birth_weight_words(2212), q2 = alt_birth_weight_words(2525),
               q3 = alt_birth_weight_words(2837),
               mean = alt_birth_weight_words(2490)),
    interp_alt("count-reference", count = format_integer(20L)),
    interp_alt("values-reference",
               q1 = alt_birth_weight_words(2550, reference = TRUE),
               q2 = alt_birth_weight_words(2800, reference = TRUE),
               q3 = alt_birth_weight_words(3000, reference = TRUE),
               mean = alt_birth_weight_words(2800, reference = TRUE))))
  expect_match(res$cap, "(N = 26", fixed = TRUE)
  expect_equal(res$cap, paste(
    sR$`fig-cap`$`fig-bw`,
    interpolate_translation(sR$fig_sample_size, count = format_integer(26L)),
    interpolate_translation(sR$`fig-cap`$panels$`bnch-no-curve`,
                            step = sprintf("%i%s%s", 50L, sR$unit_separator,
                                           sR$gramm_abbreviation)),
    interpolate_translation(sR$`fig-cap`$markers$bnch,
                            quantile_25 = format_percent_value("25", sR),
                            quantile_50 = format_percent_value("50", sR),
                            quantile_75 = format_percent_value("75", sR))))
  # Both box plots build, so the interpretation still has its reference marks.
  built_b <- res$built$B
  expect_gte(nrow(built_b$data[[1]]), 2L)
  expect_true(res$check)
})

test_that("a gestational-age figure with an empty reference curve draws no line", {
  install_render_setup("Partner-Report", "none")
  fixtures <- case_mix_fixtures()
  res <- run_figure_case("Partner-Report", "_fig-ga.qmd", "fig-ga",
                         "benchmark_data", fixtures$benchmark$ref_empty_curve,
                         setup_names = figure_setup_names)
  expect_false("ref" %in% as.character(
    res$built$A$plot$scales$get_scales("colour")$get_breaks()))
  expect_equal(sum(layer_geoms(res$A) == "GeomLine"), 1L)
  expect_identical(res$alt, paste(
    sR$`fig-alt`$`fig-ga`$`bnch-no-curve`,
    interp_alt("values-department",
               q1 = alt_gestational_age_words(204),
               q2 = alt_gestational_age_words(236),
               q3 = alt_gestational_age_words(258),
               mean = alt_gestational_age_words(230)),
    interp_alt("count-reference", count = format_integer(18L)),
    interp_alt("values-reference",
               q1 = alt_gestational_age_words(234.5),
               q2 = alt_gestational_age_words(262.5),
               q3 = alt_gestational_age_words(290.5),
               mean = alt_gestational_age_words(262.5))))
  expect_match(res$cap, "(N = 26", fixed = TRUE)
  expect_equal(res$cap, paste(
    sR$`fig-cap`$`fig-ga`,
    interpolate_translation(sR$fig_sample_size, count = format_integer(26L)),
    interpolate_translation(sR$`fig-cap`$panels$`bnch-no-curve`,
                            step = sprintf("%i%s%s", 7L, sR$unit_separator,
                                           sR$day)),
    interpolate_translation(sR$`fig-cap`$markers$bnch,
                            quantile_25 = format_percent_value("25", sR),
                            quantile_50 = format_percent_value("50", sR),
                            quantile_75 = format_percent_value("75", sR))))
})

test_that("nine department records print the bars alone, captioned and named as such", {
  install_render_setup("Partner-Report", "none")
  setup_definition("Partner-Report", "NeoIPC_pallette")
  setup_definition("Partner-Report", "pal")
  fixtures <- case_mix_fixtures()
  dataset <- with_own_records(
    without_reference(fixtures$benchmark$ref_trimmed, "birth_weight_figure"),
    "birth_weight_figure", 9L)
  res <- run_figure_case("Partner-Report", "_fig-bw.qmd", "fig-bw",
                         "benchmark_data", dataset,
                         setup_names = figure_setup_names)
  expect_identical(layer_geoms(res$A), "GeomCol")
  # The single level of the bars' colour scale stands at the department's
  # colour.
  expect_identical(as.character(unique(res$built$A$data[[1]]$colour)),
                   pal[3])
  expect_null(res$B)
  expect_false(res$check)
  # The dataset's count stands in the caption alone.
  expect_identical(res$alt, sR$`fig-alt`$`fig-bw`$`bars-only`)
  expect_equal(res$cap, paste(
    sR$`fig-cap`$`fig-bw`,
    interpolate_translation(sR$fig_sample_size, count = format_integer(9L)),
    interpolate_translation(sR$`fig-cap`$panels$`bars-only`,
                            step = sprintf("%i%s%s", 50L, sR$unit_separator,
                                           sR$gramm_abbreviation))))
})

test_that("a single department record prints its bars with no note beside them", {
  install_render_setup("Partner-Report", "none")
  setup_definition("Partner-Report", "NeoIPC_pallette")
  setup_definition("Partner-Report", "pal")
  fixtures <- case_mix_fixtures()
  dataset <- with_own_records(
    without_reference(fixtures$benchmark$ref_trimmed, "birth_weight_figure"),
    "birth_weight_figure", 1L)
  res <- run_figure_case("Partner-Report", "_fig-bw.qmd", "fig-bw",
                         "benchmark_data", dataset,
                         setup_names = figure_setup_names)
  expect_identical(layer_geoms(res$A), "GeomCol")
  expect_identical(as.character(unique(res$built$A$data[[1]]$colour)),
                   pal[3])
  # The one bar takes the 50 g bin's width: width derived from the bars
  # present draws this bar 0.9 g wide.
  expect_equal(unique(res$built$A$data[[1]]$xmax -
                        res$built$A$data[[1]]$xmin), 50)
  expect_null(res$B)
  expect_false(res$check)
  expect_false(grepl(sR$fig_no_records, res$text, fixed = TRUE))
  expect_identical(res$alt, sR$`fig-alt`$`fig-bw`$`bars-only`)
  expect_equal(res$cap, paste(
    sR$`fig-cap`$`fig-bw`,
    interpolate_translation(sR$fig_sample_size_one, count = format_integer(1L)),
    interpolate_translation(sR$`fig-cap`$panels$`bars-only`,
                            step = sprintf("%i%s%s", 50L, sR$unit_separator,
                                           sR$gramm_abbreviation))))
})

test_that("the department's tenth record draws its curve and marks", {
  install_render_setup("Partner-Report", "none")
  fixtures <- case_mix_fixtures()
  dataset <- with_own_records(
    without_reference(fixtures$benchmark$ref_trimmed, "birth_weight_figure"),
    "birth_weight_figure", 10L)
  res <- run_figure_case("Partner-Report", "_fig-bw.qmd", "fig-bw",
                         "benchmark_data", dataset,
                         setup_names = figure_setup_names)
  expect_identical(layer_geoms(res$A), c("GeomCol", "GeomLine"))
  expect_false(is.null(res$B))
  expect_false(built_has_legend(res$built$B))
  expect_identical(res$B$theme[["legend.position"]], "none")
  expect_false(res$check)
  expect_identical(res$alt, paste(
    sR$`fig-alt`$`fig-bw`$`no-bnch`,
    interp_alt("values-department",
               q1 = alt_birth_weight_words(2212), q2 = alt_birth_weight_words(2525),
               q3 = alt_birth_weight_words(2837),
               mean = alt_birth_weight_words(2490))))
  expect_equal(res$cap, paste(
    sR$`fig-cap`$`fig-bw`,
    interpolate_translation(sR$fig_sample_size, count = format_integer(10L)),
    interpolate_translation(sR$`fig-cap`$panels$`no-bnch`,
                            step = sprintf("%i%s%s", 50L, sR$unit_separator,
                                           sR$gramm_abbreviation)),
    interpolate_translation(sR$`fig-cap`$markers$`no-bnch`,
                            quantile_25 = format_percent_value("25", sR),
                            quantile_50 = format_percent_value("50", sR),
                            quantile_75 = format_percent_value("75", sR))))
})

test_that("nine department records print the bars together with the reference panel", {
  install_render_setup("Partner-Report", "none")
  setup_definition("Partner-Report", "NeoIPC_pallette")
  setup_definition("Partner-Report", "pal")
  fixtures <- case_mix_fixtures()
  dataset <- with_own_records(fixtures$benchmark$ref_trimmed,
                              "birth_weight_figure", 9L)
  res <- run_figure_case("Partner-Report", "_fig-bw.qmd", "fig-bw",
                         "benchmark_data", dataset,
                         setup_names = figure_setup_names)
  # The reference curve and box plot print; the department's bars stand
  # without a curve of their own.
  expect_true("ref" %in% as.character(
    res$built$A$plot$scales$get_scales("colour")$get_breaks()))
  expect_equal(sum(layer_geoms(res$A) == "GeomLine"), 1L)
  expect_true("GeomCol" %in% layer_geoms(res$A))
  expect_equal(nrow(res$built$B$data[[1]]), 1L)
  # The box plot stands alone on the colour scale and keeps the reference's
  # colour, not the first of the palette pair.
  expect_identical(as.character(unique(res$built$B$data[[1]]$colour)),
                   pal[2])
  expect_false(built_has_legend(res$built$B))
  expect_identical(res$B$theme[["legend.position"]], "none")
  expect_false(res$check)
  expect_identical(res$alt, paste(
    sR$`fig-alt`$`fig-bw`$`bars-and-bnch`,
    interp_alt("count-reference", count = format_integer(31L)),
    interp_alt("values-reference",
               q1 = alt_birth_weight_words(2450, reference = TRUE),
               q2 = alt_birth_weight_words(2650, reference = TRUE),
               q3 = alt_birth_weight_words(2850, reference = TRUE),
               mean = alt_birth_weight_words(2650, reference = TRUE))))
  expect_equal(res$cap, paste(
    sR$`fig-cap`$`fig-bw`,
    interpolate_translation(sR$fig_sample_size, count = format_integer(9L)),
    interpolate_translation(sR$`fig-cap`$panels$`bars-and-bnch`,
                            step = sprintf("%i%s%s", 50L, sR$unit_separator,
                                           sR$gramm_abbreviation)),
    interpolate_translation(sR$`fig-cap`$markers$`no-bnch`,
                            quantile_25 = format_percent_value("25", sR),
                            quantile_50 = format_percent_value("50", sR),
                            quantile_75 = format_percent_value("75", sR))))
})

test_that("nine department records and a reference with no curve name the bars and the box plot alone", {
  install_render_setup("Partner-Report", "none")
  setup_definition("Partner-Report", "NeoIPC_pallette")
  setup_definition("Partner-Report", "pal")
  fixtures <- case_mix_fixtures()
  dataset <- with_own_records(fixtures$benchmark$ref_empty_curve,
                              "birth_weight_figure", 9L)
  res <- run_figure_case("Partner-Report", "_fig-bw.qmd", "fig-bw",
                         "benchmark_data", dataset,
                         setup_names = figure_setup_names)
  # No curve draws from either dataset, and only the reference's box plot
  # stands, so neither the bars-and-bnch panel text, which names the
  # reference curve, nor the bars-only text, which names no box plot, fits.
  expect_equal(sum(layer_geoms(res$A) == "GeomLine"), 0L)
  expect_true("GeomCol" %in% layer_geoms(res$A))
  expect_equal(nrow(res$built$B$data[[1]]), 1L)
  expect_identical(as.character(unique(res$built$B$data[[1]]$colour)),
                   pal[2])
  expect_false(built_has_legend(res$built$B))
  expect_identical(res$B$theme[["legend.position"]], "none")
  expect_false(res$check)
  expect_identical(res$alt, paste(
    sR$`fig-alt`$`fig-bw`$`bars-and-bnch-no-curve`,
    interp_alt("count-reference", count = format_integer(20L)),
    interp_alt("values-reference",
               q1 = alt_birth_weight_words(2550, reference = TRUE),
               q2 = alt_birth_weight_words(2800, reference = TRUE),
               q3 = alt_birth_weight_words(3000, reference = TRUE),
               mean = alt_birth_weight_words(2800, reference = TRUE))))
  expect_equal(res$cap, paste(
    sR$`fig-cap`$`fig-bw`,
    interpolate_translation(sR$fig_sample_size, count = format_integer(9L)),
    interpolate_translation(sR$`fig-cap`$panels$`bars-and-bnch-no-curve`,
                            step = sprintf("%i%s%s", 50L, sR$unit_separator,
                                           sR$gramm_abbreviation)),
    interpolate_translation(sR$`fig-cap`$markers$`no-bnch`,
                            quantile_25 = format_percent_value("25", sR),
                            quantile_50 = format_percent_value("50", sR),
                            quantile_75 = format_percent_value("75", sR))))
})

test_that("the reference's tenth record draws its panel, the ninth does not", {
  install_render_setup("Partner-Report", "none")
  fixtures <- case_mix_fixtures()
  ten <- with_reference_records(fixtures$benchmark$ref_trimmed,
                                "birth_weight_figure", 10L)
  res <- run_figure_case("Partner-Report", "_fig-bw.qmd", "fig-bw",
                         "benchmark_data", ten,
                         setup_names = figure_setup_names)
  expect_gte(nrow(res$built$B$data[[1]]), 2L)
  expect_true(built_has_legend(res$built$B))
  expect_identical(res$B$theme[["legend.position"]], "bottom")
  expect_identical(res$alt, paste(
    sR$`fig-alt`$`fig-bw`$bnch,
    interp_alt("values-department",
               q1 = alt_birth_weight_words(2212), q2 = alt_birth_weight_words(2525),
               q3 = alt_birth_weight_words(2837),
               mean = alt_birth_weight_words(2490)),
    interp_alt("count-reference", count = format_integer(10L)),
    interp_alt("values-reference",
               q1 = alt_birth_weight_words(2450, reference = TRUE),
               q2 = alt_birth_weight_words(2650, reference = TRUE),
               q3 = alt_birth_weight_words(2850, reference = TRUE),
               mean = alt_birth_weight_words(2650, reference = TRUE))))
  expect_true(res$check)
  nine <- with_reference_records(fixtures$benchmark$ref_trimmed,
                                 "birth_weight_figure", 9L)
  res <- run_figure_case("Partner-Report", "_fig-bw.qmd", "fig-bw",
                         "benchmark_data", nine,
                         setup_names = figure_setup_names)
  # Below the tenth record the reference draws nothing: no curve, no box.
  expect_false("ref" %in% as.character(
    res$built$A$plot$scales$get_scales("colour")$get_breaks()))
  expect_equal(nrow(res$built$B$data[[1]]), 1L)
  expect_false(built_has_legend(res$built$B))
  expect_identical(res$B$theme[["legend.position"]], "none")
  expect_false(res$check)
  expect_identical(res$alt, paste(
    sR$`fig-alt`$`fig-bw`$`no-bnch`,
    interp_alt("values-department",
               q1 = alt_birth_weight_words(2212), q2 = alt_birth_weight_words(2525),
               q3 = alt_birth_weight_words(2837),
               mean = alt_birth_weight_words(2490))))
  expect_equal(res$cap, paste(
    sR$`fig-cap`$`fig-bw`,
    interpolate_translation(sR$fig_sample_size, count = format_integer(26L)),
    interpolate_translation(sR$`fig-cap`$panels$`no-bnch`,
                            step = sprintf("%i%s%s", 50L, sR$unit_separator,
                                           sR$gramm_abbreviation)),
    interpolate_translation(sR$`fig-cap`$markers$`no-bnch`,
                            quantile_25 = format_percent_value("25", sR),
                            quantile_50 = format_percent_value("50", sR),
                            quantile_75 = format_percent_value("75", sR))))
})

test_that("a birth-weight figure without a single department record prints the localized note", {
  install_render_setup("Partner-Report", "none")
  fixtures <- case_mix_fixtures()
  dataset <- with_own_records(fixtures$benchmark$ref_trimmed,
                              "birth_weight_figure", 0L)
  res <- run_figure_case("Partner-Report", "_fig-bw.qmd", "fig-bw",
                         "benchmark_data", dataset,
                         setup_names = figure_setup_names)
  expect_null(res$A)
  expect_null(res$B)
  expect_match(res$text, "{#fig-bw}", fixed = TRUE)
  expect_match(res$text, sR$fig_no_records, fixed = TRUE)
  # The finding and its reason stand as two blocks: Quarto reads the
  # figure's caption from a div of more than one paragraph, so a one-block
  # note would leave the numbered figure without one.
  expect_match(res$text, paste0(sR$fig_not_enough_data, "\n\n"),
               fixed = TRUE)
})

test_that("the gestational-age figure gates its marks the same way", {
  install_render_setup("Partner-Report", "none")
  fixtures <- case_mix_fixtures()
  dataset <- with_own_records(fixtures$benchmark$ref_trimmed,
                              "gestational_age_figure", 9L)
  res <- run_figure_case("Partner-Report", "_fig-ga.qmd", "fig-ga",
                         "benchmark_data", dataset,
                         setup_names = figure_setup_names)
  expect_true("ref" %in% as.character(
    res$built$A$plot$scales$get_scales("colour")$get_breaks()))
  expect_equal(sum(layer_geoms(res$A) == "GeomLine"), 1L)
  expect_equal(nrow(res$built$B$data[[1]]), 1L)
  expect_identical(res$alt, paste(
    sR$`fig-alt`$`fig-ga`$`bars-and-bnch`,
    interp_alt("count-reference", count = format_integer(27L)),
    interp_alt("values-reference",
               q1 = alt_gestational_age_words(239),
               q2 = alt_gestational_age_words(249),
               q3 = alt_gestational_age_words(259),
               mean = alt_gestational_age_words(245))))
  dataset <- with_reference_records(fixtures$benchmark$ref_trimmed,
                                    "gestational_age_figure", 9L)
  res <- run_figure_case("Partner-Report", "_fig-ga.qmd", "fig-ga",
                         "benchmark_data", dataset,
                         setup_names = figure_setup_names)
  expect_false("ref" %in% as.character(
    res$built$A$plot$scales$get_scales("colour")$get_breaks()))
  expect_equal(nrow(res$built$B$data[[1]]), 1L)
  expect_identical(res$alt, paste(
    sR$`fig-alt`$`fig-ga`$`no-bnch`,
    interp_alt("values-department",
               q1 = alt_gestational_age_words(204),
               q2 = alt_gestational_age_words(236),
               q3 = alt_gestational_age_words(258),
               mean = alt_gestational_age_words(230))))
})

test_that("a gestational-age figure without a single department record prints the localized note", {
  install_render_setup("Partner-Report", "none")
  fixtures <- case_mix_fixtures()
  dataset <- with_own_records(fixtures$benchmark$ref_trimmed,
                              "gestational_age_figure", 0L)
  res <- run_figure_case("Partner-Report", "_fig-ga.qmd", "fig-ga",
                         "benchmark_data", dataset,
                         setup_names = figure_setup_names)
  expect_null(res$A)
  expect_null(res$B)
  expect_match(res$text, "{#fig-ga}", fixed = TRUE)
  expect_match(res$text, sR$fig_no_records, fixed = TRUE)
  # Two blocks, so the note keeps the caption the base's note had.
  expect_match(res$text, paste0(sR$fig_not_enough_data, "\n\n"),
               fixed = TRUE)
})
