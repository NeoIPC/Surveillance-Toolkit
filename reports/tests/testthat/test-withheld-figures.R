# Where the reference dataset withholds a case-mix figure, the Partner
# Report's figure prints the department's own without the reference curve and
# marks and says that the reference dataset withholds it. The verdict and its
# note are setup assignments the figure files read, tested here as the render
# computes them; the loader marks its base datasets through the engine
# (`withheld_dataset_with_marks()` of `helper-withheld-fixtures.R`), so the
# index under test is the one `withhold_cells()` records. The engine can
# mark a single piece of a figure, so each verdict answers every piece the
# figure draws — one query for the density piece, one for the
# location-parameters piece, one for the scale — and the whole-figure mark
# keeps answering all three, the way the coverage rule has an empty part
# answer every part: a figure the reference withheld whole and one it
# withheld piece by piece both stand noted.

if (!requireNamespace("neoipcr", quietly = TRUE)) {
  rlang::abort(
    paste0("neoipcr is required to mark the withheld fixtures; the setup ",
           "action .github/actions/setup-r installs the commit named in ",
           "reports/tests/fixtures/neoipcr-commit"),
    class = "neoipc_test_package_missing")
}

test_that("a withheld reference birth-weight figure gets its verdict and note", {
  local((function() {
    leaked <- c("benchmark_data", "sR", "birth_weight_figure_ref_withheld",
                "bw_reference_note", "birth_weight_figure_ref_state",
                "gestational_age_figure_ref_withheld",
                "ga_reference_note", "gestational_age_figure_ref_state")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    index <- withheld_dataset_with_marks(
      list(birth_weight_figure = withheld_reference_slot(
        withheld_base(), "birth_weight_figure")),
      list(list(table = "birth_weight_figure")))$withheld
    benchmark_data <<- list(dataset_names = c("own", "ref"),
                            withheld = list(ref = index))
    setup_definition("Partner-Report", "birth_weight_figure_ref_withheld")
    expect_true(birth_weight_figure_ref_withheld)
    setup_definition("Partner-Report", "birth_weight_figure_ref_state")
    setup_definition("Partner-Report", "bw_reference_note")
    expect_identical(bw_reference_note,
                     paste0(sR$figure_reference_withheld_birth_weight, "."))
    # The other figure of the same benchmark stands untouched: a withheld
    # birth-weight figure says nothing about the gestational-age one.
    setup_definition("Partner-Report", "gestational_age_figure_ref_withheld")
    expect_false(gestational_age_figure_ref_withheld)
    setup_definition("Partner-Report", "gestational_age_figure_ref_state")
    setup_definition("Partner-Report", "ga_reference_note")
    expect_identical(ga_reference_note, "")
    # No withheld index: no verdict, no note — the figure renders as before.
    benchmark_data <<- list(dataset_names = c("own", "ref"))
    setup_definition("Partner-Report", "birth_weight_figure_ref_withheld")
    expect_false(birth_weight_figure_ref_withheld)
    setup_definition("Partner-Report", "birth_weight_figure_ref_state")
    setup_definition("Partner-Report", "bw_reference_note")
    expect_identical(bw_reference_note, "")
    # A reference-less benchmark never reads the verdict.
    benchmark_data <<- list(dataset_names = "own",
                            withheld = list(ref = index))
    setup_definition("Partner-Report", "birth_weight_figure_ref_withheld")
    expect_false(birth_weight_figure_ref_withheld)
    # The note names the reference dataset and the withholding, and is
    # report prose the code never closes beyond its own sentence.
    benchmark_data <<- list(dataset_names = c("own", "ref"),
                            withheld = list(ref = index))
    expect_match(sR$figure_reference_withheld_birth_weight, "withholds",
                 fixed = TRUE)
    expect_match(sR$figure_reference_withheld_birth_weight, "reference",
                 fixed = TRUE)
  })())
})

test_that("a withheld reference gestational-age figure gets its verdict and note", {
  local((function() {
    leaked <- c("benchmark_data", "sR", "birth_weight_figure_ref_withheld",
                "bw_reference_note", "birth_weight_figure_ref_state",
                "gestational_age_figure_ref_withheld",
                "ga_reference_note", "gestational_age_figure_ref_state")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    index <- withheld_dataset_with_marks(
      list(gestational_age_figure = withheld_reference_slot(
        withheld_base(), "gestational_age_figure")),
      list(list(table = "gestational_age_figure")))$withheld
    benchmark_data <<- list(dataset_names = c("own", "ref"),
                            withheld = list(ref = index))
    setup_definition("Partner-Report", "gestational_age_figure_ref_withheld")
    expect_true(gestational_age_figure_ref_withheld)
    setup_definition("Partner-Report", "gestational_age_figure_ref_state")
    setup_definition("Partner-Report", "ga_reference_note")
    expect_identical(ga_reference_note,
                     paste0(sR$figure_reference_withheld_gestational_age, "."))
    expect_match(sR$figure_reference_withheld_gestational_age, "withholds",
                 fixed = TRUE)
    expect_match(sR$figure_reference_withheld_gestational_age, "reference",
                 fixed = TRUE)
    setup_definition("Partner-Report", "birth_weight_figure_ref_withheld")
    expect_false(birth_weight_figure_ref_withheld)
    setup_definition("Partner-Report", "birth_weight_figure_ref_state")
    setup_definition("Partner-Report", "bw_reference_note")
    expect_identical(bw_reference_note, "")
  })())
})

test_that("the withheld reference figure chunk prints the department's own without the reference", {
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
    # The chunk ends by composing its two panels with `/`, whose method
    # patchwork registers. The harness loads patchwork as the report's
    # setup does, so the composition runs here as the render runs it and a
    # failure of it fails this test.
    run_fig_bw <- function() build_figure_chunk("Partner-Report", "fig-bw")
    # The render defines the palette in its own later setup chunk; the figure
    # chunk reads it as data.
    pal <<- c("#E0D3DE", "#0083C1", "#1F271B")
    bw_figure_benchmark <- function(reference_withheld) {
      # The benchmark is the engine's own `get_benchmark_data()`
      # output, figure parts joined with the `dataset` column included; the
      # marked state carries the whole-figure mark the engine records as the
      # case runs, so the render reads the engine's verdict on the engine's
      # own parts.
      base <- withheld_base()
      if (!reference_withheld) {
        return(withheld_benchmark_figures_at(base$benchmark))
      }
      ds <- withheld_dataset_with_marks(
        list(birth_weight_figure = withheld_reference_slot(
          base, "birth_weight_figure")),
        list(list(table = "birth_weight_figure")))
      ds$withheld <- list(ref = ds$withheld)
      withheld_benchmark_figures_at(ds)
    }
    benchmark_data <<- bw_figure_benchmark(TRUE)
    # The engine leaves no point of the withheld curve and bars, so nothing
    # of the reference can set the axis or a bar's width.
    for (piece in c("density", "frequency"))
      expect_false(any(
        benchmark_data$birth_weight_figure[[piece]]$dataset == "ref"),
        info = piece)
    setup_definition("Partner-Report", "birth_weight_figure_ref_withheld")
    setup_definition("Partner-Report", "birth_weight_figure_ref_state")
    expect_s3_class(run_fig_bw(), "patchwork")
    expect_true(birth_weight_figure_ref_withheld)
    # The marks of panel B are the department's own: the withheld reference
    # leaves even though its blanked row still stands in the join.
    expect_false(any(B_plot$data$dataset == sR$reference_data))
    expect_true(any(B_plot$data$dataset == sR$own_unit))
    # The axis range is the department's own scale: the blanked reference
    # ends must not turn it into NA. The case pins the axis range the
    # figure draws and compares it by value: how the scale ends are
    # computed and their numeric type are the engine's own detail, which
    # the report never reads — since neoipcr commit 0349e55 a reference's
    # ends come from its bin centres and are double, while a department's
    # follow the floor rule (`get_birthweight_figure_data()` in neoipcr's
    # R/calc-tables.R).
    expect_equal(bw_scale_min, 500)
    expect_equal(bw_scale_max, 1500)
    # Nothing withheld: the same chunk keeps the reference curve and marks,
    # and the scale spans both datasets as before.
    benchmark_data <<- bw_figure_benchmark(FALSE)
    setup_definition("Partner-Report", "birth_weight_figure_ref_withheld")
    setup_definition("Partner-Report", "birth_weight_figure_ref_state")
    run_fig_bw()
    expect_false(birth_weight_figure_ref_withheld)
    expect_true(any(B_plot$data$dataset == sR$reference_data))
    # Compared by value, as the comment above the marked render says.
    expect_equal(bw_scale_min, 500)
    expect_equal(bw_scale_max, 1975)
  })())
})

# The gestational-age figure, built the way the birth-weight case above
# builds its figure: a reference dataset marked through the engine, the
# joined parts assembled from the (then blanked) values. The withheld
# reference leaves panel A's reference curve, panel B's reference box and
# both scale ends of the reference; the birth-weight case above pins the
# same leaving for panel B and the scale, this one pins panel A's curve
# beside them.
test_that("the withheld reference gestational-age figure loses its reference
           curve, box and scale", {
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
    # The composition of the panels runs as the render runs it, patchwork
    # loaded by the harness as the report's setup loads it.
    run_fig_ga <- function() build_figure_chunk("Partner-Report", "fig-ga")
    pal <<- c("#E0D3DE", "#0083C1", "#1F271B")
    ga_figure_benchmark <- function(reference_withheld) {
      # The benchmark as the birth-weight case above builds it, under
      # the whole-figure mark of the gestational-age figure.
      base <- withheld_base()
      if (!reference_withheld) {
        return(withheld_benchmark_figures_at(base$benchmark))
      }
      ds <- withheld_dataset_with_marks(
        list(gestational_age_figure = withheld_reference_slot(
          base, "gestational_age_figure")),
        list(list(table = "gestational_age_figure")))
      ds$withheld <- list(ref = ds$withheld)
      withheld_benchmark_figures_at(ds)
    }
    ref_layer_present <- function(plot) {
      any(vapply(plot$layers, function(layer) {
        d <- layer$data
        !is.null(d) && nrow(d) > 0L && "dataset" %in% names(d) &&
          any(as.character(d$dataset) == "ref")
      }, logical(1)))
    }
    benchmark_data <<- ga_figure_benchmark(TRUE)
    setup_definition("Partner-Report", "gestational_age_figure_ref_withheld")
    setup_definition("Partner-Report", "gestational_age_figure_ref_state")
    expect_s3_class(run_fig_ga(), "patchwork")
    expect_true(gestational_age_figure_ref_withheld)
    expect_false(any(B_plot$data$dataset == sR$reference_data))
    expect_true(any(B_plot$data$dataset == sR$own_unit))
    expect_false(ref_layer_present(A_plot))
    # The case pins the axis range the figure draws and compares it by
    # value: how the scale ends are computed and their numeric type are
    # the engine's own detail, which the report never reads — since
    # neoipcr commit 0349e55 a reference's ends come from its bin
    # centres and are double, while a department's follow the floor rule
    # (`get_gestational_age_figure_data()` in neoipcr's R/calc-tables.R).
    expect_equal(ga_scale_min, 210)
    expect_equal(ga_scale_max, 301)
    benchmark_data <<- ga_figure_benchmark(FALSE)
    setup_definition("Partner-Report", "gestational_age_figure_ref_withheld")
    setup_definition("Partner-Report", "gestational_age_figure_ref_state")
    run_fig_ga()
    expect_false(gestational_age_figure_ref_withheld)
    expect_true(any(B_plot$data$dataset == sR$reference_data))
    expect_true(ref_layer_present(A_plot))
    # Compared by value, as the comment above the marked render says.
    expect_equal(ga_scale_min, 210)
    expect_equal(ga_scale_max, 315)
  })())
})

# The withheld reading of the sentence under the figure: it prints where the
# figure printed and the reference withholds the figure, and stands nowhere
# else in this file — neither beside a complete figure nor where the figure
# printed no more than a "Not enough data", nor beside an own-only render.
# The absent and refused readings of the same sentence belong to
# test-figure-join-states.R. Removing the note from the chunk's condition
# turns the withheld case red nowhere else than its absence; the two
# negative states turn red under any condition that no longer asks both
# questions.
test_that("the sentence under each case-mix figure prints exactly when the
           figure printed and the reference withholds it", {
  local((function() {
    before <- ls(globalenv())
    on.exit({
      added <- setdiff(ls(globalenv()), before)
      if (length(added) > 0L) rm(list = added, envir = globalenv())
    })
    install_render_setup("Partner-Report", "none")
    sentence_cases <- list(
      list(file = "_fig-bw.qmd", slot = "birth_weight_figure",
           verdict = "birth_weight_figure_ref_withheld",
           state = "birth_weight_figure_ref_state",
           note = "bw_reference_note"),
      list(file = "_fig-ga.qmd", slot = "gestational_age_figure",
           verdict = "gestational_age_figure_ref_withheld",
           state = "gestational_age_figure_ref_state",
           note = "ga_reference_note"))
    base <- withheld_base()
    for (case in sentence_cases) {
      for (state in c("withheld", "kept", "own-only")) {
        index <- if (state == "withheld") {
          withheld_dataset_with_marks(
            stats::setNames(list(withheld_reference_slot(base, case$slot)),
                            case$slot),
            list(list(table = case$slot)))$withheld
        } else {
          withheld_mark_cells_empty_index()
        }
        benchmark_data <<- list(
          dataset_names = if (state == "own-only") "own" else c("own", "ref"),
          withheld = list(ref = index))
        setup_definition("Partner-Report", case$verdict)
        setup_definition("Partner-Report", case$state)
        setup_definition("Partner-Report", case$note)
        printed <- run_figure_sentence(case$file, case$note, TRUE)
        if (state == "withheld") {
          expect_match(printed, get(case$note), fixed = TRUE,
                       info = paste(case$slot, state))
        } else {
          # Empty to the byte: a chunk that catted an empty note would leave
          # its newlines, which no trimming may hide.
          expect_equal(printed, "", info = paste(case$slot, state))
        }
        printed <- run_figure_sentence(case$file, case$note, FALSE)
        expect_equal(printed, "", info = paste(case$slot, "figure absent"))
      }
    }
  })())
})

# The caption and the alt text of both figures follow the same reading of
# the reference side: with the reference withheld they describe the figure
# that prints, the one-panel figure, exactly as they do without a reference
# dataset. The reading alone switches them, so dropping the non-shown test
# from either option turns the withheld case red on the benchmark wording;
# test-figure-join-states.R pins the same for the absent and refused
# readings.
test_that("the captions and alt texts of the case-mix figures describe the
           figure that prints, withheld or without a reference", {
  local((function() {
    before <- ls(globalenv())
    on.exit({
      added <- setdiff(ls(globalenv()), before)
      if (length(added) > 0L) rm(list = added, envir = globalenv())
    })
    install_render_setup("Partner-Report", "none")
    install_case_mix_figure_definitions()
    cap_cases <- list(
      list(file = "_fig-bw.qmd", figure = "fig-bw", slot = "birth_weight_figure",
           verdict = "birth_weight_figure_ref_withheld",
           state_name = "birth_weight_figure_ref_state",
           step = sprintf("%i%s%s", 50L, sR$unit_separator,
                         sR$gramm_abbreviation)),
      list(file = "_fig-ga.qmd", figure = "fig-ga",
           slot = "gestational_age_figure",
           verdict = "gestational_age_figure_ref_withheld",
           state_name = "gestational_age_figure_ref_state",
           step = sprintf("%i%s%s", 7L, sR$unit_separator, sR$day)))
    base <- withheld_base()
    # The options below read the record count, whose drawn-piece floor the
    # stored base's five own records do not reach.
    base$benchmark <- withheld_benchmark_figures_at(base$benchmark)
    for (case in cap_cases) {
      # The raised base's stored numbers as the description states them:
      # the department's own, and the reference's as they stand unwithheld.
      if (case$slot == "birth_weight_figure") {
        own_alt <- list(q1 = alt_birth_weight_words(800),
                        q2 = alt_birth_weight_words(1000),
                        q3 = alt_birth_weight_words(1200),
                        mean = alt_birth_weight_words(1000))
        ref_alt <- list(q1 = alt_birth_weight_words(900, reference = TRUE),
                        q2 = alt_birth_weight_words(1300, reference = TRUE),
                        q3 = alt_birth_weight_words(1650, reference = TRUE),
                        mean = alt_birth_weight_words(1266, reference = TRUE))
      } else {
        own_alt <- list(q1 = alt_gestational_age_words(238),
                        q2 = alt_gestational_age_words(252),
                        q3 = alt_gestational_age_words(271),
                        mean = alt_gestational_age_words(254))
        ref_alt <- list(q1 = alt_gestational_age_words(245),
                        q2 = alt_gestational_age_words(266),
                        q3 = alt_gestational_age_words(294),
                        mean = alt_gestational_age_words(268))
      }
      for (state in c("withheld", "no-reference")) {
        index <- if (state == "withheld") {
          withheld_dataset_with_marks(
            stats::setNames(list(withheld_reference_slot(base, case$slot)),
                            case$slot),
            list(list(table = case$slot)))$withheld
        } else {
          withheld_mark_cells_empty_index()
        }
        # Assigned in one `<<-`: a `benchmark_data[[slot]] <-` here would
        # bind the copy to this function's frame and leave the global
        # without the figure.
        bd <- list(
          dataset_names = if (state == "withheld") c("own", "ref") else "own",
          withheld = list(ref = index))
        bd[[case$slot]] <- base$benchmark[[case$slot]]
        benchmark_data <<- bd
        setup_definition("Partner-Report", case$verdict)
        setup_definition("Partner-Report", case$state_name)
        alt <- figure_option(case$file, "fig-alt")
        expect_identical(
          alt,
          paste(
            sR$`fig-alt`[[case$figure]]$`no-bnch`,
            interp_alt("values-department", q1 = own_alt$q1,
                       q2 = own_alt$q2, q3 = own_alt$q3,
                       mean = own_alt$mean)),
          info = paste(case$figure, state))
        # Neither of the two readings lets a word of the reference into the
        # screen-reader description.
        expect_false(grepl("reference", alt, fixed = TRUE),
                     info = paste(case$figure, state))
        cap <- figure_option(case$file, "fig-cap")
        expect_true(startsWith(cap, sR$`fig-cap`[[case$figure]]),
                    info = paste(case$figure, state))
        expect_match(
          cap,
          interpolate_translation(sR$`fig-cap`$panels$`no-bnch`,
                                  step = case$step),
          fixed = TRUE, info = paste(case$figure, state))
      }
      # Both datasets and nothing withheld: the benchmark wording stands.
      bd <- list(
        dataset_names = c("own", "ref"),
        withheld = list(ref = withheld_mark_cells_empty_index()))
      bd[[case$slot]] <- base$benchmark[[case$slot]]
      benchmark_data <<- bd
      setup_definition("Partner-Report", case$verdict)
      setup_definition("Partner-Report", case$state_name)
      expect_identical(
        figure_option(case$file, "fig-alt"),
        paste(
          sR$`fig-alt`[[case$figure]]$bnch,
          interp_alt("values-department", q1 = own_alt$q1, q2 = own_alt$q2,
                     q3 = own_alt$q3, mean = own_alt$mean),
          interp_alt("count-reference", count = format_integer(75L)),
          interp_alt("values-reference", q1 = ref_alt$q1, q2 = ref_alt$q2,
                     q3 = ref_alt$q3, mean = ref_alt$mean)),
        info = paste(case$figure, "complete"))
      expect_match(
        figure_option(case$file, "fig-cap"),
        interpolate_translation(sR$`fig-cap`$panels$bnch, step = case$step),
        fixed = TRUE, info = paste(case$figure, "complete"))
    }
  })())
})

# A reference dataset may withhold a single piece of a figure: the engine
# records a mark naming that piece (`withhold_cells()` in neoipcr's
# R/calc-api.R), and the figure then draws
# a reference it cannot draw whole. Each drawn piece — the density curve,
# the location-parameter box, and the shared scale ends — is one query of
# the verdict, so a mark on any of them stands the verdict, the note, and
# the non-benchmark caption and alt text; the whole-figure mark of the cases
# above keeps answering all three queries the way the coverage rule has an
# empty part answer every part.
test_that("a reference mark on one drawn piece of a case-mix figure gets the figure's verdict, note, and non-benchmark text", {
  local((function() {
    before <- ls(globalenv())
    on.exit({
      added <- setdiff(ls(globalenv()), before)
      if (length(added) > 0L) rm(list = added, envir = globalenv())
    })
    install_render_setup("Partner-Report", "none")
    install_case_mix_figure_definitions()
    piece_cases <- list(
      list(file = "_fig-bw.qmd", figure = "fig-bw", slot = "birth_weight_figure",
           verdict = "birth_weight_figure_ref_withheld",
           state = "birth_weight_figure_ref_state",
           note = "bw_reference_note",
           note_string = "figure_reference_withheld_birth_weight",
           step = sprintf("%i%s%s", 50L, sR$unit_separator,
                         sR$gramm_abbreviation)),
      list(file = "_fig-ga.qmd", figure = "fig-ga", slot = "gestational_age_figure",
           verdict = "gestational_age_figure_ref_withheld",
           state = "gestational_age_figure_ref_state",
           note = "ga_reference_note",
           note_string = "figure_reference_withheld_gestational_age",
           step = sprintf("%i%s%s", 7L, sR$unit_separator, sR$day)))
    base <- withheld_base()
    for (case in piece_cases) {
      if (case$slot == "birth_weight_figure") {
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
      for (piece in c("density", "location_parameters")) {
        ds <- withheld_dataset_with_marks(
          stats::setNames(list(withheld_reference_slot(base, case$slot)),
                          case$slot),
          list(list(table = case$slot, part = piece)))
        # The whole benchmark is assigned in one `<<-`: the figure files'
        # chunk reads `benchmark_data` from the global environment, and a
        # `benchmark_data[[slot]] <-` inside this function would shadow it.
        bd <- list(dataset_names = c("own", "ref"),
                   withheld = list(ref = ds$withheld))
        bd[[case$slot]] <- withheld_figure_own_records_at(ds[[case$slot]])
        benchmark_data <<- bd
        setup_definition("Partner-Report", case$verdict)
        expect_true(get(case$verdict),
                    info = paste(case$slot, "piece", piece))
        setup_definition("Partner-Report", case$state)
        setup_definition("Partner-Report", case$note)
        expect_identical(get(case$note),
                         paste0(sR[[case$note_string]], "."),
                         info = paste(case$slot, "piece", piece))
        expect_identical(
          figure_option(case$file, "fig-alt"),
          paste(
            sR$`fig-alt`[[case$figure]]$`no-bnch`,
            interp_alt("values-department", q1 = own_alt$q1,
                       q2 = own_alt$q2, q3 = own_alt$q3,
                       mean = own_alt$mean)),
          info = paste(case$slot, "piece", piece))
        cap <- figure_option(case$file, "fig-cap")
        expect_true(startsWith(cap, sR$`fig-cap`[[case$figure]]),
                    info = paste(case$slot, "piece", piece))
        expect_match(
          cap,
          interpolate_translation(sR$`fig-cap`$panels$`no-bnch`,
                                  step = case$step),
          fixed = TRUE, info = paste(case$slot, "piece", piece))
      }
    }
  })())
})

# The scale piece withheld is the drawn piece whose absence reaches furthest:
# the axis bounds themselves. The figure still prints — the engine blanks
# only the reference row of the scale, so the na.rm bounds fall to the
# department's own ends, the same range the whole-figure cases above pin —
# and it prints as the withheld state: own marks only, the note, and no
# benchmark claim.
test_that("a withheld reference scale prints the figure on the department's own axis bounds", {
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
    # The composition of the panels runs as the render runs it, patchwork
    # loaded by the harness as the report's setup loads it.
    run_fig <- function(name) build_figure_chunk("Partner-Report", name)
    pal <<- c("#E0D3DE", "#0083C1", "#1F271B")
    ref_layer_present <- function(plot) {
      any(vapply(plot$layers, function(layer) {
        d <- layer$data
        !is.null(d) && nrow(d) > 0L && "dataset" %in% names(d) &&
          any(as.character(d$dataset) == "ref")
      }, logical(1)))
    }
    base <- withheld_base()
    scale_cases <- list(
      list(name = "fig-bw", slot = "birth_weight_figure",
           verdict = "birth_weight_figure_ref_withheld",
           state = "birth_weight_figure_ref_state",
           note = "bw_reference_note",
           note_string = "figure_reference_withheld_birth_weight",
           scale_min = "bw_scale_min", scale_max = "bw_scale_max",
           own_min = 500, own_max = 1500),
      list(name = "fig-ga", slot = "gestational_age_figure",
           verdict = "gestational_age_figure_ref_withheld",
           state = "gestational_age_figure_ref_state",
           note = "ga_reference_note",
           note_string = "figure_reference_withheld_gestational_age",
           scale_min = "ga_scale_min", scale_max = "ga_scale_max",
           own_min = 210, own_max = 301))
    for (case in scale_cases) {
      ds <- withheld_dataset_with_marks(
        stats::setNames(list(withheld_reference_slot(base, case$slot)),
                        case$slot),
        list(list(table = case$slot, part = "scale")))
      # Assigned in one `<<-`, as in the piece case above: the figure
      # chunk reads the global `benchmark_data`, which must hold the
      # marked figure.
      bd <- list(dataset_names = c("own", "ref"),
                 withheld = list(ref = ds$withheld))
      bd[[case$slot]] <- withheld_figure_own_records_at(ds[[case$slot]])
      benchmark_data <<- bd
      setup_definition("Partner-Report", case$verdict)
      expect_true(get(case$verdict), info = case$slot)
      setup_definition("Partner-Report", case$state)
      setup_definition("Partner-Report", case$note)
      expect_identical(get(case$note),
                       paste0(sR[[case$note_string]], "."),
                       info = case$slot)
      expect_true(inherits(run_fig(case$name), "patchwork"),
                  info = case$name)
      expect_true(get("marks")$bars,
                  info = paste(case$slot, "figure still prints"))
      # The bounds stand at the department's own ends — the range the
      # whole-figure case of each file pins — with the reference row blank.
      expect_equal(get(case$scale_min), case$own_min, info = case$slot)
      expect_equal(get(case$scale_max), case$own_max, info = case$slot)
      expect_false(any(B_plot$data$dataset == sR$reference_data),
                   info = case$slot)
      expect_false(ref_layer_present(A_plot), info = case$slot)
    }
  })())
})

test_that("the loader self-check refuses a marked figure whose measures stand", {
  # The loader's check is what keeps a dead mark from leaving the suite
  # green. A figure slot of the joined benchmark is a list of per-piece
  # tibbles the join stamps with a `dataset` column, so the check's
  # `_ref`-suffix measure selection sees nothing there: hand it a marked
  # figure whose reference measures were restored from the unmarked base
  # and it must refuse it, whole-figure mark and piece mark alike.
  local((function() {
    base <- withheld_base()
    marks <- list(list(table = "birth_weight_figure"))
    bnch <- withheld_marked_benchmark("rates", marks)
    unmarked_fig <- base$benchmark$birth_weight_figure
    for (piece_name in names(base$ref$birth_weight_figure)) {
      restored <- bnch
      restored$birth_weight_figure[[piece_name]] <- unmarked_fig[[piece_name]]
      expect_error(withheld_marked_benchmark_check(restored, marks),
                   paste(piece_name, "piece holding measures"))
    }
    # The count that the engine withholds with the figure must not stand
    # either.
    restored <- bnch
    restored$n_patients_without_birth_weight$n_ref <- 0L
    expect_error(withheld_marked_benchmark_check(restored, marks),
                 "n_patients_without_birth_weight left a reference figure")
    # The same tampering under a piece mark: the piece the mark names must
    # not stand with values either.
    piece_marks <- list(list(table = "birth_weight_figure",
                             part = "density"))
    bnch2 <- withheld_marked_benchmark("rates", piece_marks)
    bnch2$birth_weight_figure$density <- unmarked_fig$density
    expect_error(withheld_marked_benchmark_check(bnch2, piece_marks),
                 "piece holding measures")
    # Its x values alone, without the curve, still tell where the records lie.
    bnch2$birth_weight_figure$density$density <- NA_real_
    expect_error(withheld_marked_benchmark_check(bnch2, piece_marks),
                 "piece holding measures")
    # The engine-built marked figure passes its own check.
    expect_no_error(withheld_marked_benchmark(
      "rates", list(list(table = "birth_weight_figure"))))
  })())
})
