# The Reference Report's case-mix figures against the reference figure pieces
# as the engine's builders store them: no frequency piece to draw bars from, a
# curve stored only between its trim points (so possibly no rows at all), marks
# at their bins carrying the record count, the count of an older stored figure
# falling back to its frequency table, and a gestational-age axis whose breaks
# stand at the middle of the completed week for every dataset, the figure
# drawing no bars in any stored format. A figure below the ten records that
# marks and curve need prints a two-block note, whose caption carries the
# condition and its reason.

if (!requireNamespace("ggplot2", quietly = TRUE) ||
    !requireNamespace("patchwork", quietly = TRUE)) {
  # testthat turns a failed `library()` into a skip, and a skipped file
  # is green: the figures these tests build would silently go unprotected
  # wherever either package is absent, so its absence fails the suite
  # instead.
  rlang::abort(paste0("ggplot2 and patchwork are required to build the ",
                     "case-mix figures these tests read"))
}

test_that("the birth-weight figure draws the trimmed curve at count per bin, without bars", {
  install_render_setup("Reference-Report", "none")
  fixtures <- case_mix_fixtures()
  figure <- fixtures$reference$trimmed$birth_weight_figure
  res <- run_figure_case("Reference-Report", "_fig-bw.qmd", "fig-bw",
                         "reference_data", fixtures$reference$trimmed,
                         setup_names = c("figure_record_count", "breaks_bw",
                                         "labels_bw"))
  expect_false("GeomCol" %in% layer_geoms(res$A))
  expect_identical(layer_geoms(res$A), "GeomLine")
  built <- res$built$A
  curve <- built_curve(built)
  stored_x <- figure$density$birth_weight
  spacing <- (max(stored_x) - min(stored_x)) / (length(stored_x) - 1)
  expect_equal(curve$y,
               figure$density$density *
                 figure$location_parameters$n * 50 / spacing,
               tolerance = 1e-8)
  expect_equal(coord_x_limits(res$A),
               c(figure$scale$min, figure$scale$max))
  # A curve the reference does draw, a caption that counts from the marks.
  expect_match(res$cap, "(N = 31", fixed = TRUE)
  expect_false(grepl("histogram", res$cap))
  expect_identical(res$alt, sR$`fig-alt`$`fig-bw`$reference)
  expect_equal(res$cap, paste(
    sR$`fig-cap`$`fig-bw`,
    interpolate_translation(sR$fig_sample_size, count = format_integer(31L)),
    interpolate_translation(sR$`fig-cap`$panels$reference,
                            step = sprintf("%i%s%s", 50L, sR$unit_separator,
                                           sR$gramm_abbreviation)),
    interpolate_translation(sR$`fig-cap`$markers$`no-bnch`,
                            quantile_25 = format_percent_value("25", sR),
                            quantile_50 = format_percent_value("50", sR),
                            quantile_75 = format_percent_value("75", sR))))
})

test_that("the gestational-age figure draws its trimmed curve at count per bin", {
  install_render_setup("Reference-Report", "none")
  fixtures <- case_mix_fixtures()
  figure <- fixtures$reference$trimmed$gestational_age_figure
  res <- run_figure_case("Reference-Report", "_fig-ga.qmd", "fig-ga",
                          "reference_data", fixtures$reference$trimmed,
                          setup_names = c("figure_record_count", "breaks_wk",
                                          "labels_wk"))
  expect_false("GeomCol" %in% layer_geoms(res$A))
  built <- res$built$A
  curve <- built_curve(built)
  stored_x <- figure$density$gestational_age
  spacing <- (max(stored_x) - min(stored_x)) / (length(stored_x) - 1)
  expect_equal(curve$y,
               figure$density$density *
                 figure$location_parameters$n * 7 / spacing,
               tolerance = 1e-8)
  expect_match(res$cap, "(N = 27", fixed = TRUE)
  expect_false(grepl("histogram", res$cap))
  expect_identical(res$alt, sR$`fig-alt`$`fig-ga`$reference)
  expect_equal(res$cap, paste(
    sR$`fig-cap`$`fig-ga`,
    interpolate_translation(sR$fig_sample_size, count = format_integer(27L)),
    interpolate_translation(sR$`fig-cap`$panels$reference,
                            step = sprintf("%i%s%s", 7L, sR$unit_separator,
                                           sR$day)),
    interpolate_translation(sR$`fig-cap`$markers$`no-bnch`,
                            quantile_25 = format_percent_value("25", sR),
                            quantile_50 = format_percent_value("50", sR),
                            quantile_75 = format_percent_value("75", sR))))
})

test_that("the gestational-age breaks stand at the weeks' middles", {
  install_render_setup("Reference-Report", "none")
  breaks_wk <- setup_definition("Reference-Report", "breaks_wk")
  labels_wk <- setup_definition("Reference-Report", "labels_wk")
  # A trimmed gestational-age scale and a full one, both spanning weeks.
  for (span in list(c(133, 322), c(238, 259))) {
    b <- breaks_wk(span)
    expect_gt(length(b), 0L)
    expect_true(all(b %% 7 == 3.5),
                label = paste("breaks at week middles for span",
                              paste(span, collapse = "..")))
    # "25 wk" then stands under the 25th completed week.
    weeks <- (b - 3.5) / 7
    expect_identical(labels_wk(b),
                     paste(format(as.integer(weeks),
                                  big.mark = sR$digit_group_separator),
                           sR$week_abbreviation, sep = sR$unit_separator))
  }
})

test_that("the current reference figure keeps its week labels at the weeks' middles", {
  install_render_setup("Reference-Report", "none")
  fixtures <- case_mix_fixtures()
  # The reference figure draws no bars: its curve comes from the scale's
  # bounds and its marks stand on the records' days, in every stored format,
  # so nothing on it sits half a week off the completed weeks' middles and
  # the labels stay there whatever dataset the figure shows.
  dataset <- fixtures$reference$trimmed
  fig <- dataset$gestational_age_figure
  res <- run_figure_case("Reference-Report", "_fig-ga.qmd", "fig-ga",
                         "reference_data", dataset,
                         setup_names = c("figure_record_count", "breaks_wk",
                                         "labels_wk"))
  ga_limits <- c(min(fig$scale$min), max(fig$scale$max))
  x_breaks <- res$A$scales$get_scales("x")$breaks(ga_limits)
  expect_gt(length(x_breaks), 0L)
  expect_true(all(x_breaks %% 7 == 3.5),
              label = paste("A-panel breaks at week middles, got",
                            paste(x_breaks, collapse = " ")))
  x_breaks_b <- res$B$scales$get_scales("x")$breaks(ga_limits)
  expect_true(all(x_breaks_b %% 7 == 3.5),
              label = paste("B-panel breaks at week middles, got",
                            paste(x_breaks_b, collapse = " ")))
})

test_that("a reference figure with an empty curve draws its marks and no curve", {
  install_render_setup("Reference-Report", "none")
  fixtures <- case_mix_fixtures()
  figure <- fixtures$reference$empty_curve$birth_weight_figure
  res <- run_figure_case("Reference-Report", "_fig-bw.qmd", "fig-bw",
                          "reference_data", fixtures$reference$empty_curve,
                          setup_names = c("figure_record_count", "breaks_bw",
                                          "labels_bw"))
  expect_length(res$A$layers, 0L)
  built_b <- res$built$B
  expect_gte(nrow(built_b$data[[1]]), 1L)
  expect_match(res$cap, "(N = 20", fixed = TRUE)
  expect_identical(res$alt, sR$`fig-alt`$`fig-bw`$`reference-no-curve`)
  expect_equal(res$cap, paste(
    sR$`fig-cap`$`fig-bw`,
    interpolate_translation(sR$fig_sample_size, count = format_integer(20L)),
    sR$`fig-cap`$panels$`reference-no-curve`,
    interpolate_translation(sR$`fig-cap`$markers$`no-bnch`,
                            quantile_25 = format_percent_value("25", sR),
                            quantile_50 = format_percent_value("50", sR),
                            quantile_75 = format_percent_value("75", sR))))
  # The marks stand where neoipcr stored them, at their bins' centres.
  box_data <- built_b$data[[1]]
  expect_equal(unname(box_data$xlower), figure$location_parameters$q1)
  expect_equal(unname(box_data$xmiddle), figure$location_parameters$q2)
})

test_that("a gestational-age figure with an empty curve draws its marks and no curve", {
  install_render_setup("Reference-Report", "none")
  fixtures <- case_mix_fixtures()
  res <- run_figure_case("Reference-Report", "_fig-ga.qmd", "fig-ga",
                          "reference_data", fixtures$reference$empty_curve,
                          setup_names = c("figure_record_count", "breaks_wk",
                                          "labels_wk"))
  expect_length(res$A$layers, 0L)
  built_b <- res$built$B
  expect_gte(nrow(built_b$data[[1]]), 1L)
  expect_match(res$cap, "(N = 18", fixed = TRUE)
  expect_identical(res$alt, sR$`fig-alt`$`fig-ga`$`reference-no-curve`)
  expect_equal(res$cap, paste(
    sR$`fig-cap`$`fig-ga`,
    interpolate_translation(sR$fig_sample_size, count = format_integer(18L)),
    sR$`fig-cap`$panels$`reference-no-curve`,
    interpolate_translation(sR$`fig-cap`$markers$`no-bnch`,
                            quantile_25 = format_percent_value("25", sR),
                            quantile_50 = format_percent_value("50", sR),
                            quantile_75 = format_percent_value("75", sR))))
})

# NEOIPC-PERMANENT(dataset-format): a figure serialized before the record
# count moved into the marks exists in stored data and must keep counting
# from its frequency table — see the marker on figure_record_count() in
# reports/Reference-Report/_setup.qmd.
test_that("a figure stored before the count moved into the marks counts from its frequency", {
  install_render_setup("Reference-Report", "none")
  fixtures <- case_mix_fixtures()
  figure <- fixtures$reference$trimmed$birth_weight_figure
  marks <- figure$location_parameters
  marks$n <- NULL
  # The stored shape this stands for: no n in the marks, the reference's
  # counts per bin in the frequency table alone — the same 31 records.
  bins <- seq(from = marks$q2 - 475, to = marks$q2 + 475, by = 50)
  figure$location_parameters <- marks
  figure$frequency <- tibble::tibble(
    birth_weight_cat = bins,
    n = c(rep(2L, 11), rep(1L, 9)))
  dataset <- utils::modifyList(fixtures$reference$trimmed,
                               list(birth_weight_figure = figure))
  res <- run_figure_case("Reference-Report", "_fig-bw.qmd", "fig-bw",
                         "reference_data", dataset,
                         setup_names = c("figure_record_count", "breaks_bw",
                                         "labels_bw"))
  expect_match(res$cap, "(N = 31", fixed = TRUE)
  curve <- built_curve(res$built$A)
  stored_x <- figure$density$birth_weight
  spacing <- (max(stored_x) - min(stored_x)) / (length(stored_x) - 1)
  expect_equal(curve$y, figure$density$density * 31 * 50 / spacing,
               tolerance = 1e-8)
})

test_that("a birth-weight figure of nine records prints the note, the tenth draws", {
  install_render_setup("Reference-Report", "none")
  fixtures <- case_mix_fixtures()
  nine <- fixtures$reference$empty_curve
  marks <- nine$birth_weight_figure$location_parameters
  marks$n <- 9L
  nine$birth_weight_figure$location_parameters <- marks
  res <- run_figure_case("Reference-Report", "_fig-bw.qmd", "fig-bw",
                         "reference_data", nine,
                         setup_names = c("figure_record_count", "breaks_bw",
                                         "labels_bw"))
  expect_null(res$A)
  expect_null(res$B)
  expect_match(res$text, "{#fig-bw}", fixed = TRUE)
  expect_match(res$text, sR$fig_ten_records_needed, fixed = TRUE)
  # The finding and its reason stand as two blocks: Quarto reads the
  # figure's caption from a div of more than one paragraph, so a one-block
  # note would leave the numbered figure without one.
  expect_match(res$text, paste0(sR$fig_not_enough_data, "\n\n"),
               fixed = TRUE)
  ten <- fixtures$reference$empty_curve
  marks <- ten$birth_weight_figure$location_parameters
  marks$n <- 10L
  ten$birth_weight_figure$location_parameters <- marks
  res <- run_figure_case("Reference-Report", "_fig-bw.qmd", "fig-bw",
                         "reference_data", ten,
                         setup_names = c("figure_record_count", "breaks_bw",
                                         "labels_bw"))
  expect_length(res$A$layers, 0L)
  expect_gte(nrow(res$built$B$data[[1]]), 1L)
  expect_match(res$cap, "(N = 10", fixed = TRUE)
})

test_that("a gestational-age figure of nine records prints the note", {
  install_render_setup("Reference-Report", "none")
  fixtures <- case_mix_fixtures()
  dataset <- fixtures$reference$empty_curve
  marks <- dataset$gestational_age_figure$location_parameters
  marks$n <- 9L
  dataset$gestational_age_figure$location_parameters <- marks
  res <- run_figure_case("Reference-Report", "_fig-ga.qmd", "fig-ga",
                         "reference_data", dataset,
                         setup_names = c("figure_record_count", "breaks_wk",
                                         "labels_wk"))
  expect_null(res$A)
  expect_null(res$B)
  expect_match(res$text, "{#fig-ga}", fixed = TRUE)
  expect_match(res$text, sR$fig_ten_records_needed, fixed = TRUE)
  # Two blocks, so the note keeps the caption the base's note had.
  expect_match(res$text, paste0(sR$fig_not_enough_data, "\n\n"),
               fixed = TRUE)
})
