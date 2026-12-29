# The case-mix figures' reference side has three readings besides the
# comparison and the withheld case the withheld-figures tests pin: the
# reference dataset holds no case-mix figure, the engine refused the figure's
# join over differing rate definitions, and the benchmark holds no reference
# dataset at all. A refusal records the figure slot in the
# benchmark's `not_comparable` and takes the dataset none of the figure's
# rows (`get_benchmark_data()` in neoipcr's R/calc-api.R); an absent figure
# records nothing and
# likewise joins no rows. Both states print the department's own figure
# alone, so the caption, the alt text, the legend, the sentence under the
# figure, and the interpretation callout must all speak of a comparison that
# stands, and each state names its own reason.

# `benchmark` joined whole; the reference's rows of `slot` removed part by
# part, as the engine joins a figure the reference lacks or refused: every
# part or none, never one part alone.
drop_reference_figure <- function(benchmark, slot) {
  benchmark[[slot]] <- lapply(benchmark[[slot]], function(part)
    part[part$dataset != "ref", , drop = FALSE])
  benchmark
}

# One figure's reading, in both states: the joined benchmark with the
# reference rows taken out, the refusal recorded for the refused state.
join_state_benchmark <- function(base, slot, state) {
  benchmark <- drop_reference_figure(base$benchmark, slot)
  if (state == "refused") {
    refused <- tibble::tibble(table = slot, dataset = "ref")
    benchmark$not_comparable <- if (is.data.frame(benchmark$not_comparable))
      dplyr::bind_rows(benchmark$not_comparable, refused) else
      refused
  }
  benchmark
}

# The chunk ends composing its panels with `/`, whose method patchwork
# registers; the harness loads patchwork as the report's setup does, so the
# composition runs here as the render runs it and a failure of it fails the
# test.
run_case_mix_figure <- function(label) {
  build_figure_chunk("Partner-Report", label)
}

ref_layer_present <- function(plot) {
  any(vapply(plot$layers, function(layer) {
    d <- layer$data
    !is.null(d) && nrow(d) > 0L && "dataset" %in% names(d) &&
      any(as.character(d$dataset) == "ref")
  }, logical(1)))
}

join_state_cases <- list(
  list(file = "_fig-bw.qmd", label = "fig-bw", figure = "fig-bw",
       slot = "birth_weight_figure",
       verdict = "birth_weight_figure_ref_withheld",
       state = "birth_weight_figure_ref_state",
       note = "bw_reference_note", step_n = 50L,
       unit_key = "gramm_abbreviation",
       absent_string = "figure_reference_absent_birth_weight"),
  list(file = "_fig-ga.qmd", label = "fig-ga", figure = "fig-ga",
       slot = "gestational_age_figure",
       verdict = "gestational_age_figure_ref_withheld",
       state = "gestational_age_figure_ref_state",
       note = "ga_reference_note", step_n = 7L,
       unit_key = "day",
       absent_string = "figure_reference_absent_gestational_age"))

# In both states the figure holds its department's own alone: the verdict
# says the reference is not withheld, the state names the reason, the figure
# draws no reference curve, no reference box, and no legend, the caption and
# the alt text use the non-benchmark wording, the sentence under the figure
# gives the state's own reason, and the interpretation callout is not asked.
test_that("an absent or refused reference case-mix figure prints its department's own alone, texted for what it shows", {
  local((function() {
    before <- ls(globalenv())
    on.exit({
      added <- setdiff(ls(globalenv()), before)
      if (length(added) > 0L) rm(list = added, envir = globalenv())
    })
    suppressMessages(library(ggplot2))
    suppressMessages(library(dplyr))
    install_render_setup("Partner-Report", "none")
    install_case_mix_figure_definitions()
    pal <<- c("#E0D3DE", "#0083C1", "#1F271B")
    base <- withheld_base()
    # The figures below draw, and the stored base's five own records do not
    # reach the floor the drawn pieces ask.
    base$benchmark <- withheld_benchmark_figures_at(base$benchmark)
    for (case in join_state_cases) {
      if (case$figure == "fig-bw") {
        own_alt <- list(q1 = alt_birth_weight_words(800),
                        q2 = alt_birth_weight_words(1000),
                        q3 = alt_birth_weight_words(1200),
                        mean = alt_birth_weight_words(1000))
      } else {
        own_alt <- list(q1 = alt_gestational_age_words(238),
                        q2 = alt_gestational_age_words(252),
                        q3 = alt_gestational_age_words(271),
                        mean = alt_gestational_age_words(254))
      }
      for (state in c("absent", "refused")) {
        benchmark_data <<- join_state_benchmark(base, case$slot, state)
        setup_definition("Partner-Report", case$verdict)
        setup_definition("Partner-Report", case$state)
        setup_definition("Partner-Report", case$note)
        expect_false(get(case$verdict), info = paste(case$figure, state))
        expect_equal(get(case$state), state,
                     info = paste(case$figure, state))
        expect_true(inherits(run_case_mix_figure(case$label), "patchwork"),
                    info = paste(case$figure, state))
        expect_equal(legend_position, "none",
                     info = paste(case$figure, state))
        expect_false(any(B_plot$data$dataset == sR$reference_data),
                     info = paste(case$figure, state))
        expect_false(ref_layer_present(A_plot),
                     info = paste(case$figure, state))
        expect_false(check_figure_interpretation,
                     info = paste(case$figure, state))
        expect_identical(
          figure_option(case$file, "fig-alt"),
          paste(
            sR$`fig-alt`[[case$figure]]$`no-bnch`,
            interp_alt("values-department", q1 = own_alt$q1,
                       q2 = own_alt$q2, q3 = own_alt$q3,
                       mean = own_alt$mean)),
          info = paste(case$figure, state))
        expect_match(
          figure_option(case$file, "fig-cap"),
          interpolate_translation(sR$`fig-cap`$panels$`no-bnch`,
                                  step = sprintf("%i%s%s", case$step_n,
                                                 sR$unit_separator,
                                                 sR[[case$unit_key]])),
          fixed = TRUE, info = paste(case$figure, state))
        sentence <- run_figure_sentence(case$file, case$note, TRUE)
        expected <- if (state == "absent") {
          paste0(sR[[case$absent_string]], ".")
        } else {
          paste0(sR$figure_reference_not_comparable, ".")
        }
        expect_match(sentence, expected, fixed = TRUE,
                     info = paste(case$figure, state))
      }
      # The same benchmark with the reference rows standing: the comparison
      # reads back as shown, the legend stands, and no sentence prints.
      benchmark_data <<- base$benchmark
      setup_definition("Partner-Report", case$verdict)
      setup_definition("Partner-Report", case$state)
      setup_definition("Partner-Report", case$note)
      expect_equal(get(case$state), "shown",
                   info = paste(case$figure, "shown"))
      expect_true(inherits(run_case_mix_figure(case$label), "patchwork"),
                  info = paste(case$figure, "shown"))
      expect_equal(legend_position, "bottom",
                   info = paste(case$figure, "shown"))
      expect_true(check_figure_interpretation,
                  info = paste(case$figure, "shown"))
      expect_equal(
        run_figure_sentence(case$file, case$note, TRUE), "",
        info = paste(case$figure, "shown"))
    }
  })())
})

# The states are read apart, not merged: a refusal names the refusal and an
# absent reference names its absence, so the reader learns whether the
# comparison was refused or had nothing to compare with. The own-only render
# stands shown no sentence, as the withheld-figures tests already pin for
# the withheld reading; the refusal of a figure the reference holds does not
# withhold the reference's other tables.
test_that("the two join readings name their own reason under the figure", {
  local((function() {
    before <- ls(globalenv())
    on.exit({
      added <- setdiff(ls(globalenv()), before)
      if (length(added) > 0L) rm(list = added, envir = globalenv())
    })
    install_render_setup("Partner-Report", "none")
    base <- withheld_base()
    for (case in join_state_cases) {
      benchmark_data <<- join_state_benchmark(base, case$slot, "absent")
      setup_definition("Partner-Report", case$verdict)
      setup_definition("Partner-Report", case$state)
      setup_definition("Partner-Report", case$note)
      absent_sentence <- run_figure_sentence(case$file, case$note, TRUE)
      benchmark_data <<- join_state_benchmark(base, case$slot, "refused")
      setup_definition("Partner-Report", case$verdict)
      setup_definition("Partner-Report", case$state)
      setup_definition("Partner-Report", case$note)
      refused_sentence <- run_figure_sentence(case$file, case$note, TRUE)
      expect_match(absent_sentence, paste0(sR[[case$absent_string]], "."),
                   fixed = TRUE, info = case$figure)
      expect_match(refused_sentence,
                   paste0(sR$figure_reference_not_comparable, "."),
                   fixed = TRUE, info = case$figure)
      expect_false(grepl(sR$figure_reference_not_comparable, absent_sentence,
                         fixed = TRUE),
                   info = paste(case$figure, "absent not refusal"))
      expect_false(grepl(sR[[case$absent_string]], refused_sentence,
                         fixed = TRUE),
                   info = paste(case$figure, "refusal not absence"))
    }
  })())
})
