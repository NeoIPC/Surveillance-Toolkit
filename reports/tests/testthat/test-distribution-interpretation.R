# The Partner Report's `interpret_distribution()` against the engine's
# reference marks: a reference mark may stand at its bin's centre or at the
# exact median, so the median verdict is the department's median against the
# bin the reference median stands in — a 50 g bin for birth weight, one
# completed week for gestational age.

lp <- function(own, ref) {
  tibble::tibble(
    dataset = c("own", "ref"),
    q1 = c(own$q1, ref$q1),
    q2 = c(own$q2, ref$q2),
    q3 = c(own$q3, ref$q3),
    mean = c(own$mean, ref$mean),
    n = c(own$n, ref$n),
    n_unrecorded = c(0L, 0L))
}

interpret <- function(own, ref, metric) {
  interpret_distribution(list(location_parameters = lp(own, ref)), metric, sR)
}

similar_template <- function(metric) trimws(sR$figure_interpretation[[paste0(metric, "_similar_median")]])
higher_template <- function(metric) trimws(sR$figure_interpretation[[paste0(metric, "_higher_median")]])
lower_template <- function(metric) trimws(sR$figure_interpretation[[paste0(metric, "_lower_median")]])

test_that("a birth-weight median above the reference mark's bin reads higher", {
  install_render_setup("Partner-Report", "none")
  setup_definition("Partner-Report", "interpret_distribution")
  # The reference median at 2500 marks the bin 2475 through 2524 g; 2620
  # stands two bins above it, outside the bin the mark stands in.
  text <- interpret(list(q1 = 2500, q2 = 2620, q3 = 2700, mean = 2610, n = 30L),
                    list(q1 = 2500, q2 = 2500, q3 = 2700, mean = 2570, n = 500L),
                    "birth_weight")
  expect_match(text, higher_template("birth_weight"), fixed = TRUE)
  expect_false(grepl(similar_template("birth_weight"), text, fixed = TRUE))
})

test_that("a birth-weight median below the reference mark's bin reads lower", {
  install_render_setup("Partner-Report", "none")
  setup_definition("Partner-Report", "interpret_distribution")
  # 2390 lies below the bin the reference median at 2500 marks, 2475
  # through 2524 g.
  text <- interpret(list(q1 = 2300, q2 = 2390, q3 = 2500, mean = 2400, n = 30L),
                    list(q1 = 2500, q2 = 2500, q3 = 2700, mean = 2570, n = 500L),
                    "birth_weight")
  expect_match(text, lower_template("birth_weight"), fixed = TRUE)
  expect_false(grepl(similar_template("birth_weight"), text, fixed = TRUE))
})

test_that("a birth-weight median inside the reference mark's bin reads similar", {
  install_render_setup("Partner-Report", "none")
  setup_definition("Partner-Report", "interpret_distribution")
  # 2510 stands in the bin the reference median 2500 marks: 2475 through 2524 g.
  text <- interpret(list(q1 = 2400, q2 = 2510, q3 = 2600, mean = 2510, n = 30L),
                    list(q1 = 2500, q2 = 2500, q3 = 2700, mean = 2570, n = 500L),
                    "birth_weight")
  expect_match(text, similar_template("birth_weight"), fixed = TRUE)
})

test_that("a birth-weight median on the upper edge of the reference mark's bin reads higher", {
  install_render_setup("Partner-Report", "none")
  setup_definition("Partner-Report", "interpret_distribution")
  # The bin the reference median 2500 marks runs 2475 through 2524 g; 2525
  # stands on the edge line, outside the bin, so the verdict says higher.
  text <- interpret(list(q1 = 2450, q2 = 2525, q3 = 2600, mean = 2525, n = 30L),
                    list(q1 = 2400, q2 = 2500, q3 = 2600, mean = 2500, n = 500L),
                    "birth_weight")
  expect_match(text, higher_template("birth_weight"), fixed = TRUE)
  expect_false(grepl(similar_template("birth_weight"), text, fixed = TRUE))
})

test_that("a gestational-age median above the reference mark's week reads higher", {
  install_render_setup("Partner-Report", "none")
  setup_definition("Partner-Report", "interpret_distribution")
  # The reference median at 178.5 marks the 25th completed week, 175
  # through 181 days; 182 begins the next week.
  text <- interpret(list(q1 = 170, q2 = 182, q3 = 195, mean = 183, n = 30L),
                    list(q1 = 168, q2 = 178.5, q3 = 190, mean = 179, n = 500L),
                    "gestational_age")
  expect_match(text, higher_template("gestational_age"), fixed = TRUE)
  expect_false(grepl(similar_template("gestational_age"), text, fixed = TRUE))
})

test_that("a gestational-age median inside the reference mark's week reads similar", {
  install_render_setup("Partner-Report", "none")
  setup_definition("Partner-Report", "interpret_distribution")
  # 175 lies in the 25th completed week, the first day of the week the
  # reference median at 178.5 marks.
  text <- interpret(list(q1 = 170, q2 = 175, q3 = 190, mean = 178, n = 30L),
                    list(q1 = 168, q2 = 178.5, q3 = 190, mean = 179, n = 500L),
                    "gestational_age")
  expect_match(text, similar_template("gestational_age"), fixed = TRUE)
})

test_that("the spread comparison reads narrower and wider than the reference's", {
  install_render_setup("Partner-Report", "none")
  setup_definition("Partner-Report", "interpret_distribution")
  text <- interpret(list(q1 = 2490, q2 = 2500, q3 = 2510, mean = 2500, n = 30L),
                    list(q1 = 2400, q2 = 2500, q3 = 2600, mean = 2500, n = 500L),
                    "birth_weight")
  expect_match(text, similar_template("birth_weight"), fixed = TRUE)
  expect_match(text, trimws(sR$figure_interpretation$narrower_distribution),
               fixed = TRUE)
  text <- interpret(list(q1 = 2300, q2 = 2500, q3 = 2800, mean = 2550, n = 30L),
                    list(q1 = 2450, q2 = 2500, q3 = 2550, mean = 2500, n = 500L),
                    "birth_weight")
  expect_match(text, trimws(sR$figure_interpretation$wider_distribution),
               fixed = TRUE)
})

test_that("a spread difference of at most one bin gives no spread sentence", {
  install_render_setup("Partner-Report", "none")
  setup_definition("Partner-Report", "interpret_distribution")
  # One bin (7 days here) is the most rounding moves the reference's range:
  # a mark moves by at most half a bin when neoipcr rounds it, and the two
  # marks bound the range. So a 3-day difference is within the reach of
  # rounding and carries no verdict — neither on the exact reference range
  # of 13 days nor on the same range as rounded, 7 days.
  narrower <- trimws(sR$figure_interpretation$narrower_distribution)
  wider <- trimws(sR$figure_interpretation$wider_distribution)
  text <- interpret(list(q1 = 177, q2 = 182, q3 = 187, mean = 182, n = 30L),
                    list(q1 = 175, q2 = 181, q3 = 188, mean = 181, n = 500L),
                    "gestational_age")
  expect_false(grepl(narrower, text, fixed = TRUE))
  expect_false(grepl(wider, text, fixed = TRUE))
  text <- interpret(list(q1 = 177, q2 = 182, q3 = 187, mean = 182, n = 30L),
                    list(q1 = 178.5, q2 = 181.5, q3 = 185.5, mean = 181, n = 500L),
                    "gestational_age")
  expect_false(grepl(narrower, text, fixed = TRUE))
  expect_false(grepl(wider, text, fixed = TRUE))
})

test_that("a spread difference beyond one bin on a zero range of one side still reads", {
  install_render_setup("Partner-Report", "none")
  setup_definition("Partner-Report", "interpret_distribution")
  # A reference range of zero means both its marks fell into one bin, so
  # its exact range is under one bin and a department range of 10 days is
  # wider by more than the rounding can move. A department's own quartiles
  # are never rounded, so its zero range is exact against a reference
  # range of 200 g.
  text <- interpret(list(q1 = 177, q2 = 182, q3 = 187, mean = 182, n = 30L),
                    list(q1 = 178.5, q2 = 178.5, q3 = 178.5, mean = 181, n = 500L),
                    "gestational_age")
  expect_match(text, trimws(sR$figure_interpretation$wider_distribution),
               fixed = TRUE)
  text <- interpret(list(q1 = 2500, q2 = 2500, q3 = 2500, mean = 2500, n = 30L),
                    list(q1 = 2400, q2 = 2500, q3 = 2600, mean = 2500, n = 500L),
                    "birth_weight")
  expect_match(text, trimws(sR$figure_interpretation$narrower_distribution),
               fixed = TRUE)
})

test_that("two zero ranges give no spread sentence and the render goes on", {
  install_render_setup("Partner-Report", "none")
  setup_definition("Partner-Report", "interpret_distribution")
  # Two ranges of zero differ by zero, below both thresholds: where both
  # sides' marks stand at a single value, the verdict must stay silent and
  # the interpretation keep going.
  text <- interpret(list(q1 = 2500, q2 = 2500, q3 = 2500, mean = 2500, n = 30L),
                    list(q1 = 2500, q2 = 2500, q3 = 2500, mean = 2500, n = 500L),
                    "birth_weight")
  expect_false(grepl(trimws(sR$figure_interpretation$narrower_distribution),
                     text, fixed = TRUE))
  expect_false(grepl(trimws(sR$figure_interpretation$wider_distribution),
                     text, fixed = TRUE))
})

test_that("a spread difference beyond one bin and a fifth of the reference's reads each way", {
  install_render_setup("Partner-Report", "none")
  setup_definition("Partner-Report", "interpret_distribution")
  # 24 days against 7 differ by 17, more than the week and more than a
  # fifth of the reference's 7; 13 against 30 differ by the same 17, again
  # beyond both the week and the fifth of the reference's 30.
  text <- interpret(list(q1 = 170, q2 = 182, q3 = 194, mean = 182, n = 30L),
                    list(q1 = 178.5, q2 = 181.5, q3 = 185.5, mean = 181, n = 500L),
                    "gestational_age")
  expect_match(text, trimws(sR$figure_interpretation$wider_distribution),
               fixed = TRUE)
  text <- interpret(list(q1 = 177, q2 = 182, q3 = 190, mean = 183, n = 30L),
                    list(q1 = 166, q2 = 181, q3 = 196, mean = 181, n = 500L),
                    "gestational_age")
  expect_match(text, trimws(sR$figure_interpretation$narrower_distribution),
               fixed = TRUE)
})

test_that("a spread difference of exactly one bin gives no spread sentence", {
  install_render_setup("Partner-Report", "none")
  setup_definition("Partner-Report", "interpret_distribution")
  # Ranges 37 and 30 differ by the week exactly: rounding can have moved
  # the reference's range by that whole bin, so the verdict stands at the
  # threshold and stays silent. The fifth is cleared (35 days against 30),
  # so only the bin's own comparison holds the verdict back; five days on
  # the department side speaks.
  text <- interpret(list(q1 = 170, q2 = 182, q3 = 207, mean = 182, n = 30L),
                    list(q1 = 178, q2 = 181, q3 = 208, mean = 193, n = 500L),
                    "gestational_age")
  expect_false(grepl(trimws(sR$figure_interpretation$narrower_distribution),
                     text, fixed = TRUE))
  expect_false(grepl(trimws(sR$figure_interpretation$wider_distribution),
                     text, fixed = TRUE))
  # The boundary is sharp: a range of 42 days, twelve over the reference's
  # 30, clears both thresholds and reads wider.
  text <- interpret(list(q1 = 170, q2 = 182, q3 = 212, mean = 182, n = 30L),
                    list(q1 = 178, q2 = 181, q3 = 208, mean = 193, n = 500L),
                    "gestational_age")
  expect_match(text, trimws(sR$figure_interpretation$wider_distribution),
               fixed = TRUE)
  # The birth-weight twin: 80 against 30 differ by the 50 g bin exactly,
  # and the fifth is again cleared (250 against 30).
  text <- interpret(list(q1 = 2460, q2 = 2500, q3 = 2540, mean = 2500, n = 30L),
                    list(q1 = 2485, q2 = 2500, q3 = 2515, mean = 2500, n = 500L),
                    "birth_weight")
  expect_false(grepl(trimws(sR$figure_interpretation$narrower_distribution),
                     text, fixed = TRUE))
  expect_false(grepl(trimws(sR$figure_interpretation$wider_distribution),
                     text, fixed = TRUE))
  # The boundary is sharp: 90 against 30, a difference of 60 g, clears both
  # thresholds and reads wider.
  text <- interpret(list(q1 = 2460, q2 = 2500, q3 = 2550, mean = 2500, n = 30L),
                    list(q1 = 2485, q2 = 2500, q3 = 2515, mean = 2500, n = 500L),
                    "birth_weight")
  expect_match(text, trimws(sR$figure_interpretation$wider_distribution),
               fixed = TRUE)
})

test_that("a spread difference of exactly a fifth of the reference's range gives no spread sentence", {
  install_render_setup("Partner-Report", "none")
  setup_definition("Partner-Report", "interpret_distribution")
  # 60 against 50 differ by 10 days, beyond the week, but five times the
  # difference is exactly the reference's 50: the verdict stands at the
  # fifth's threshold and stays silent. Ten days more on the department
  # side, against a reference range that clears both thresholds, speaks.
  text <- interpret(list(q1 = 170, q2 = 182, q3 = 230, mean = 195, n = 30L),
                    list(q1 = 178, q2 = 181, q3 = 228, mean = 193, n = 500L),
                    "gestational_age")
  expect_false(grepl(trimws(sR$figure_interpretation$narrower_distribution),
                     text, fixed = TRUE))
  expect_false(grepl(trimws(sR$figure_interpretation$wider_distribution),
                     text, fixed = TRUE))
  # The boundary is sharp: a range of 70 days, twenty over the reference's
  # 50, has five times its difference at 100 against that 50 and reads
  # wider.
  text <- interpret(list(q1 = 170, q2 = 182, q3 = 240, mean = 195, n = 30L),
                    list(q1 = 178, q2 = 181, q3 = 228, mean = 193, n = 500L),
                    "gestational_age")
  expect_match(text, trimws(sR$figure_interpretation$wider_distribution),
               fixed = TRUE)
  # The birth-weight twin: 360 against 300 differ by 60 g, beyond the bin,
  # and five times 60 is exactly the reference's 300.
  text <- interpret(list(q1 = 2320, q2 = 2500, q3 = 2680, mean = 2500, n = 30L),
                    list(q1 = 2350, q2 = 2500, q3 = 2650, mean = 2500, n = 500L),
                    "birth_weight")
  expect_false(grepl(trimws(sR$figure_interpretation$narrower_distribution),
                     text, fixed = TRUE))
  expect_false(grepl(trimws(sR$figure_interpretation$wider_distribution),
                     text, fixed = TRUE))
  # And sharp here too: 370 against 300, a difference of 70 g, stands five
  # times 70 against the reference's 300 and reads wider.
  text <- interpret(list(q1 = 2320, q2 = 2500, q3 = 2690, mean = 2500, n = 30L),
                    list(q1 = 2350, q2 = 2500, q3 = 2650, mean = 2500, n = 500L),
                    "birth_weight")
  expect_match(text, trimws(sR$figure_interpretation$wider_distribution),
               fixed = TRUE)
})

test_that("a spread difference beyond one bin but within a fifth of the reference's gives no spread sentence", {
  install_render_setup("Partner-Report", "none")
  setup_definition("Partner-Report", "interpret_distribution")
  # Ranges 900 and 1000 differ by 100, beyond the bin of 50 — but five
  # times the difference is 500, not beyond the reference's 1000, so the
  # reference's share holds the verdict back and it stays silent. This is
  # the case that turns on the second threshold alone: a rule comparing
  # only against the bin would read narrower here.
  text <- interpret(list(q1 = 2000, q2 = 2500, q3 = 2900, mean = 2500, n = 30L),
                    list(q1 = 2000, q2 = 2500, q3 = 3000, mean = 2500, n = 500L),
                    "birth_weight")
  expect_false(grepl(trimws(sR$figure_interpretation$narrower_distribution),
                     text, fixed = TRUE))
  expect_false(grepl(trimws(sR$figure_interpretation$wider_distribution),
                     text, fixed = TRUE))
})

test_that("the trimmed fixture's medians read outside the reference marks' bins", {
  install_render_setup("Partner-Report", "none")
  setup_definition("Partner-Report", "interpret_distribution")
  fixtures <- case_mix_fixtures()
  figure <- fixtures$benchmark$ref_trimmed$birth_weight_figure
  text <- interpret_distribution(figure, "birth_weight", sR)
  # The department's median 2525 lies in no part of the reference median
  # 2650's bin 2625 through 2674 g, so the verdict says lower.
  expect_match(text, lower_template("birth_weight"), fixed = TRUE)
  figure <- fixtures$benchmark$ref_trimmed$gestational_age_figure
  text <- interpret_distribution(figure, "gestational_age", sR)
  # The department's median 236 lies below the 35th completed week, 245
  # through 251 days, in which the reference median 249 stands, so the
  # verdict says lower.
  expect_match(text, lower_template("gestational_age"), fixed = TRUE)
})

test_that("a reference median stored off its bin's centre verdicts against the bin that holds it", {
  install_render_setup("Partner-Report", "none")
  setup_definition("Partner-Report", "interpret_distribution")
  # The engine rounds a reference mark to its bin's centre unless that bin
  # holds records of at least three departments, so a stored median may be
  # the exact one: 2620 g stands in the bin 2575 through 2624 g, so 2600
  # reads similar and 2630 higher, against the bin and not the value.
  text <- interpret(list(q1 = 2500, q2 = 2600, q3 = 2700, mean = 2610, n = 30L),
                    list(q1 = 2550, q2 = 2620, q3 = 2700, mean = 2620, n = 15L),
                    "birth_weight")
  expect_match(text, similar_template("birth_weight"), fixed = TRUE)
  text <- interpret(list(q1 = 2500, q2 = 2630, q3 = 2700, mean = 2610, n = 30L),
                    list(q1 = 2550, q2 = 2620, q3 = 2700, mean = 2620, n = 15L),
                    "birth_weight")
  expect_match(text, higher_template("birth_weight"), fixed = TRUE)
  expect_false(grepl(similar_template("birth_weight"), text, fixed = TRUE))
  # The gestational-age median 182 days stands in the 26th completed week,
  # 182 through 188 days: 185 reads similar, 181 below the week reads lower.
  text <- interpret(list(q1 = 170, q2 = 185, q3 = 195, mean = 184, n = 30L),
                    list(q1 = 178, q2 = 182, q3 = 190, mean = 183, n = 15L),
                    "gestational_age")
  expect_match(text, similar_template("gestational_age"), fixed = TRUE)
  text <- interpret(list(q1 = 170, q2 = 181, q3 = 190, mean = 180, n = 30L),
                    list(q1 = 178, q2 = 182, q3 = 190, mean = 183, n = 15L),
                    "gestational_age")
  expect_match(text, lower_template("gestational_age"), fixed = TRUE)
  expect_false(grepl(similar_template("gestational_age"), text, fixed = TRUE))
})
