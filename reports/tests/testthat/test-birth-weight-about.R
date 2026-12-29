# The reference birth weights of a case-mix figure's screen-reader
# description. Where a reference quartile's or mean's 50 g bin holds too few
# departments to publish, the engine stores the centre of the bin, and
# nothing in the number tells that centre from an exact weight: both read
# truly as "about". The department's own marks come of its own records and
# read exactly, whatever they stand on. The tests here drive both reports'
# figure chunks with the same four marks on each side — three multiples of
# 50 grams for the first quartile, median, and mean, and one gram beside a
# multiple for the third quartile — so every difference falls on the
# reference side alone.

test_that("a reference birth weight at a multiple of 50 grams reads about, one beside it exactly", {
  install_render_setup("Partner-Report", "none")
  fixtures <- case_mix_fixtures()
  dataset <- fixtures$benchmark$ref_empty_curve
  fig <- dataset$birth_weight_figure
  marks <- fig$location_parameters
  both <- marks$dataset %in% c("own", "ref")
  marks$q1[both] <- 1050
  marks$q2[both] <- 1100
  marks$q3[both] <- 1049
  marks$mean[both] <- 1150
  fig$location_parameters <- marks
  dataset$birth_weight_figure <- fig
  res <- run_figure_case(
    "Partner-Report", "_fig-bw.qmd", "fig-bw", "benchmark_data", dataset,
    setup_names = c("NeoIPC_pallette", "pal", "figure_record_count",
                    "case_mix_figure_marks", "case_mix_figure_panels",
                    "case_mix_figure_description", "label_bw", "week_labels",
                    "gestational_age_words", "birth_weight_words",
                    "birth_weight_figure_ref_withheld",
                    "birth_weight_figure_ref_state"))
  expect_match(res$alt, interp_alt("values-reference",
                                   q1 = "about 1050 grams",
                                   q2 = "about 1100 grams",
                                   q3 = "1049 grams",
                                   mean = "about 1150 grams"), fixed = TRUE)
  expect_match(res$alt, interp_alt("values-department",
                                   q1 = "1050 grams",
                                   q2 = "1100 grams",
                                   q3 = "1049 grams",
                                   mean = "1150 grams"), fixed = TRUE)
  # The one-gram neighbour of a multiple stands exact on the reference side
  # too; the department's four values stand exact sentence-wide above.
  expect_false(grepl("about 1049 grams", res$alt, fixed = TRUE))
})

test_that("the Reference Report reads its reference birth weights at a multiple of 50 about", {
  install_render_setup("Reference-Report", "none")
  dataset <- case_mix_fixtures()$reference$trimmed
  fig <- dataset$birth_weight_figure
  marks <- fig$location_parameters
  marks$q1[] <- 1050
  marks$q2[] <- 1100
  marks$q3[] <- 1049
  marks$mean[] <- 1150
  fig$location_parameters <- marks
  dataset$birth_weight_figure <- fig
  res <- run_reference_figure("bw", dataset)
  expect_match(res$alt, interp_alt("values-reference",
                                   q1 = "about 1050 grams",
                                   q2 = "about 1100 grams",
                                   q3 = "1049 grams",
                                   mean = "about 1150 grams"), fixed = TRUE)
  expect_false(grepl("about 1049 grams", res$alt, fixed = TRUE))
})
