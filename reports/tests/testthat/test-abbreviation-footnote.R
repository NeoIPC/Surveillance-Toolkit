# The tables' abbreviations footnote is derived, not static: the first table
# of a render that shows an abbreviation explains it there, in the order of
# the alphabet, and every later table stays quiet about it. A table that is
# switched off marks nothing, so the next table shown takes the explanation
# over. The search reads the translated abbreviation as one word: letters and
# digits from any script glue it to the word, a hyphen or a slash opens an
# edge, and another letter glued to it makes another abbreviation — only an s
# directly behind it counts as the abbreviation itself, the plural ("SSIs"
# explains SSI). CI is no abbreviation these tables print, so the note
# explains it nowhere.
#
#   Rscript reports/tests/run-report-tests.R

if (!requireNamespace("gt", quietly = TRUE)) {
  rlang::abort("gt is required to build the tables these tests read")
}

# The footnote text of a built table, every note on its own line.
notes_text <- function(gt_tbl)
  paste(unlist(gt_tbl$`_footnotes`$footnotes), collapse = "\n")

# The copy install_render_setup has just put in the global environment: a
# testthat helper sources helpers.R into the test environment once per file,
# and that shadowed copy would carry one explanation state across every
# test here, while the render reads the fresh global one at every install.
explain_now <- function() get("gt_explain_abbreviations", envir = globalenv())

# The English note these fixtures must yield, in the order of the alphabet.
the_note <- function(sR, ...) {
  entries <- vapply(c(...), function(key) {
    as.character(interpolate_translation(
      sR$abbreviation_entry,
      abbr = as.character(sR[[key]]),
      term = as.character(sR[[abbreviation_expansion[[key]]]])))
  }, character(1))
  as.character(interpolate_translation(
    sR$abbreviation_footnote,
    entries = paste(entries, collapse = "; ")))
}

# One entry of that note, as the note joins them.
the_entry <- function(sR, key) {
  as.character(interpolate_translation(
    sR$abbreviation_entry,
    abbr = as.character(sR[[key]]),
    term = as.character(sR[[abbreviation_expansion[[key]]]])))
}

test_that("an abbreviation printed only in a source note is explained too", {
  local((function() {
    leaked <- c("sR", "tbl")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    tbl <- gt::gt(data.frame(x = 1:2)) |>
      gt::tab_source_note(source_note = "Days with CVC stand below the mean")
    tbl <- explain_now()(tbl, sR)
    expect_match(notes_text(tbl), the_note(sR, "cvc"), fixed = TRUE)
  })())
})

test_that("the first table showing abbreviations explains them, once, unmarked", {
  local((function() {
    leaked <- c("sR", "tbl")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    df <- data.frame(kind = c("Medical NEC", "Surgical NEC"),
                     cvc = c(1.5, 2.5), bsi = c(3.5, 4.5))
    tbl <- gt::gt(df, rowname_col = "kind") |>
      gt::cols_label(cvc = as.character(sR$cvc_sc), bsi = "sepsis/BSI") |>
      gt::tab_spanner(label = "Devices (INV, NIV)", columns = "cvc")
    tbl <- explain_now()(tbl, sR)
    expect_match(notes_text(tbl), the_note(sR, "bsi", "cvc", "inv", "nec",
                                           "niv"),
                 fixed = TRUE)
    # The note stands unlocated: that is what puts it before the marked
    # footnotes of the same table, as the AMA order of a table's notes is.
    expect_equal(unique(tbl$`_footnotes`$locname), "none")
  })())
})

test_that("a table that shows nothing explains nothing and marks nothing", {
  local((function() {
    leaked <- c("sR", "tbl_a", "tbl_b", "withheld", "tbl_c")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    tbl_a <- gt::gt(data.frame(x = 1:2)) |>
      gt::cols_label(x = "Patients")
    tbl_a <- explain_now()(tbl_a, sR)
    expect_equal(nrow(tbl_a$`_footnotes`), 0L)
    tbl_b <- gt::gt(data.frame(x = 1:2)) |>
      gt::cols_label(x = as.character(sR$pvc_sc))
    tbl_b <- explain_now()(tbl_b, sR)
    expect_match(notes_text(tbl_b), the_note(sR, "pvc"), fixed = TRUE)
    # A table the withheld decision keeps from the page prints no caption
    # either, so a caption naming an abbreviation is not printed there: the
    # withheld result passes through and the next table shown still explains.
    withheld <- explain_now()(
      NULL, sR,
      extra = paste(
        "Infections in Which an Infectious Agent Has Been Identified,",
        "Including Secondary BSI Following the Infection"))
    expect_null(withheld)
    tbl_c <- gt::gt(data.frame(x = 1:2)) |>
      gt::cols_label(x = "sepsis/BSI")
    tbl_c <- explain_now()(tbl_c, sR)
    expect_match(notes_text(tbl_c), the_note(sR, "bsi"), fixed = TRUE)
  })())
})

test_that("the search reads the word edges in every script of the catalogues", {
  local((function() {
    leaked <- c("sR", "tbl")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    # Greek and Cyrillic letters bind the abbreviation to the word (no
    # explanation); a hyphen or a slash is an edge (explained); a letter
    # glued in front makes another abbreviation (LCBSI is no BSI); and CI,
    # printed as it stands, is no abbreviation the note explains.
    df <- data.frame(kind = c("λόγοςBSI", "кісткаNEC", "LCBSI"),
                     cvc = c(1, 2, 3), b = c(4, 5, 6), c = c(7, 8, 9))
    tbl <- gt::gt(df, rowname_col = "kind") |>
      gt::cols_label(cvc = "CVC-associated", b = "sepsis/BSI", c = "CI")
    tbl <- explain_now()(tbl, sR)
    expect_equal(notes_text(tbl), the_note(sR, "bsi", "cvc"))
  })())
})

test_that("the table's own footnotes and the caption enter the search", {
  local((function() {
    leaked <- c("sR", "tbl")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    tbl <- gt::gt(data.frame(x = 1:2)) |>
      gt::cols_label(x = "Patients") |>
      gt::tab_footnote(
        "How often a pneumonia or SSI was followed by a secondary bloodstream infection")
    tbl <- explain_now()(
      tbl, sR,
      extra = paste(
        "Infections in Which an Infectious Agent Has Been Identified,",
        "Including Secondary BSI Following the Infection"))
    expect_match(notes_text(tbl), the_note(sR, "bsi", "ssi"), fixed = TRUE)
  })())
})

test_that("each render begins with nothing explained", {
  local((function() {
    leaked <- c("sR", "tbl")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    one <- function() {
      install_render_setup("Partner-Report", "none")
      tbl <- gt::gt(data.frame(x = 1:2)) |>
        gt::cols_label(x = as.character(sR$inv_sc))
      explain_now()(tbl, sR)
    }
    expect_match(notes_text(one()), the_note(sR, "inv"), fixed = TRUE)
    expect_match(notes_text(one()), the_note(sR, "inv"), fixed = TRUE)
  })())
})

# The joined benchmark list in the shape the Partner Report's data step
# returns it, as `test-interval-display-render-partner.R` builds it.
join_benchmark <- function(name, tbl) {
  c(stats::setNames(list(tbl), name),
    list(dataset_names = c("own", "ref"), sparse_threshold = 16))
}

# The device table's rows: its labels print CVC, PVC, INV and NIV, the two
# catheter labels carrying sepsis/BSI too.
device_fixture <- function() {
  n <- 4L
  tibble::tibble(
    dev = c("cvc", "pvc", "inv", "niv"),
    n_own = c(300L, 12L, 60L, 40L),
    pooled_own = c(4.5, 1.0, 2.0, 1.5),
    ci_lower_own = c(3.8, NA_real_, 1.4, 0.9),
    ci_upper_own = c(5.3, NA_real_, 2.8, 2.1),
    n_ref = c(900L, 40L, 200L, 150L),
    pooled_ref = c(3.5, 1.2, 2.4, 1.8),
    ci_lower_ref = c(3.0, 0.6, 1.9, 1.2),
    ci_upper_ref = c(4.1, 2.2, 3.0, 2.4),
    q1_ref = c(2.8, 0.8, 1.6, 1.2),
    q2_ref = c(3.4, 1.1, 2.3, 1.6),
    q3_ref = c(4.2, 1.8, 3.1, 2.2),
    q1_ci_lower_ref = c(2.2, 0.4, 1.1, 0.8),
    q1_ci_upper_ref = c(3.3, 1.2, 2.0, 1.5),
    q2_ci_lower_ref = c(2.8, 0.7, 1.8, 1.2),
    q2_ci_upper_ref = c(4.0, 1.6, 2.8, 1.9),
    q3_ci_lower_ref = c(3.5, 1.2, 2.4, 1.7),
    q3_ci_upper_ref = c(NA_real_, 2.6, 4.0, 2.7),
    q3_ci_upper_open_ref = c(TRUE, FALSE, FALSE, FALSE)) |>
    cbind(flag_cols(list(sparse_data = rep(FALSE, n),
                         no_interval = c(FALSE, TRUE, FALSE, FALSE)), n))
}

test_that("the device table explains its abbreviations once per render", {
  local((function() {
    before <- ls(globalenv())
    on.exit({
      added <- setdiff(ls(globalenv()), before)
      if (length(added) > 0L) rm(list = added, envir = globalenv())
    })
    install_render_setup("Partner-Report", "all")
    benchmark_data <<- join_benchmark(
      "dev_ass_incidence_density_rate_table", device_fixture())
    setup_definition("Partner-Report", "sparse_threshold")
    tbl_first <- build_table_chunk(
      "Partner-Report", "tbl-device-associated-incidence-density-rates")
    expect_match(
      notes_text(tbl_first),
      the_note(sR, "bsi", "cvc", "inv", "niv", "pvc"), fixed = TRUE)
    # A second table meeting the same abbreviations in the same render stays
    # quiet: the device chunk run again stands for it, as what stays quiet is
    # the table, not the file.
    tbl_second <- build_table_chunk(
      "Partner-Report", "tbl-device-associated-incidence-density-rates")
    expect_no_match(notes_text(tbl_second), "Abbreviations:", fixed = TRUE)
  })())
})

# The two later tables print abbreviations the earlier tables show only where
# their own figures stand: a render can switch every table before them off,
# and they then explain those abbreviations themselves. The device chunk
# prints nothing at all when its incidence columns are all missing, while the
# device days and the agents below it still print.
test_that("the infectious-agent and risk-density tables explain what they print", {
  local((function() {
    before <- ls(globalenv())
    on.exit({
      added <- setdiff(ls(globalenv()), before)
      if (length(added) > 0L) rm(list = added, envir = globalenv())
    })
    own <- fixture_calc_benchmark_dataset()
    ia_own <- render_case("Partner-Report", "all", "benchmark_data", own,
                          "tbl-agent-per-infection-rate")
    rd_own <- render_case("Partner-Report", "all", "benchmark_data", own,
                          "tbl-risk-density-rates")
    ref <- fixture_reference_dataset()
    ia_ref <- render_case("Reference-Report", "all", "reference_data", ref,
                          "tbl-agent-per-infection-rate")
    rd_ref <- render_case("Reference-Report", "all", "reference_data", ref,
                          "tbl-risk-density-rates")
    install_render_setup("Partner-Report", "all")
    expect_match(notes_text(ia_own), the_entry(sR, "bsi"), fixed = TRUE)
    expect_match(notes_text(rd_own), the_entry(sR, "cvc"), fixed = TRUE)
    expect_match(notes_text(rd_own), the_entry(sR, "niv"), fixed = TRUE)
    expect_match(notes_text(ia_ref), the_entry(sR, "bsi"), fixed = TRUE)
    expect_match(notes_text(rd_ref), the_entry(sR, "pvc"), fixed = TRUE)
  })())
})

test_that("an s directly behind the abbreviation counts as the abbreviation", {
  local((function() {
    leaked <- c("sR", "tbl", "tbl_x", "tbl_a")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    # Text printing the abbreviation's own plural explains it: the plural is
    # the abbreviation catalogue string with an s behind it, not any table's
    # column heading; any other letter glued behind makes another word, as a
    # letter glued in front does.
    tbl <- gt::gt(data.frame(x = 1:2)) |>
      gt::cols_label(x = paste0(as.character(sR$ssi), "s"))
    tbl <- explain_now()(tbl, sR)
    expect_equal(notes_text(tbl), the_note(sR, "ssi"))
    # Each negative stands in a render of its own: an explained
    # abbreviation is quiet anyway, so only a fresh render proves the
    # glued letter kept the word unmatched.
    install_render_setup("Partner-Report", "none")
    tbl_x <- gt::gt(data.frame(x = 1:2)) |>
      gt::cols_label(x = "SSIx")
    tbl_x <- explain_now()(tbl_x, sR)
    expect_equal(notes_text(tbl_x), "")
    install_render_setup("Partner-Report", "none")
    tbl_a <- gt::gt(data.frame(x = 1:2)) |>
      gt::cols_label(x = "ASSI")
    tbl_a <- explain_now()(tbl_a, sR)
    expect_equal(notes_text(tbl_a), "")
  })())
})

test_that("the plural rule is the Latin s in every script of the catalogues", {
  local((function() {
    leaked <- c("sR", "sR_cyr", "tbl", "tbl_pin")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    # A render whose catalogue writes the abbreviation in Cyrillic: the
    # Latin s glued behind it still counts, while any Cyrillic letter binds
    # the abbreviation to the word, as the Cyrillic letter "я" here.
    sR_cyr <- sR
    sR_cyr$bsi <- "ДСІ"
    sR_cyr$bsi_sc <- "ДСІ"
    tbl <- gt::gt(data.frame(x = 1:2)) |>
      gt::cols_label(x = "ДСІs з кровотоком")
    tbl <- explain_now()(tbl, sR_cyr)
    expect_match(notes_text(tbl), the_entry(sR_cyr, "bsi"), fixed = TRUE)
    # The negative stands in a render of its own, so a fresh render is what
    # proves the Cyrillic letter kept the word unmatched.
    install_render_setup("Partner-Report", "none")
    sR_cyr <- sR
    sR_cyr$bsi <- "ДСІ"
    sR_cyr$bsi_sc <- "ДСІ"
    tbl_pin <- gt::gt(data.frame(x = 1:2)) |>
      gt::cols_label(x = "ДСІя")
    tbl_pin <- explain_now()(tbl_pin, sR_cyr)
    expect_equal(notes_text(tbl_pin), "")
  })())
})

# A render that switches the infectious-agent table off — and every earlier
# table with it — owes SSI where the SSI rate table first prints it: the
# plural it prints is then the first sight of the abbreviation. These render
# cases stand for that render, each beginning with nothing explained and
# building the one chunk, so the table's own note must carry the
# explanation. The assertion reads that note, never a column: which text of
# the table first carries the abbreviation is the table's own business.
test_that("the SSI rate tables of both reports explain the SSIs they print", {
  local((function() {
    before <- ls(globalenv())
    on.exit({
      added <- setdiff(ls(globalenv()), before)
      if (length(added) > 0L) rm(list = added, envir = globalenv())
    })
    ref <- render_case("Reference-Report", "all", "reference_data", list(
      ssi_rate_table = fixture_ssi_rate_reference()),
      "tbl-ssi-rate-per-100-procedures")
    own <- render_case("Partner-Report", "all", "benchmark_data", list(
      ssi_rate_table = fixture_ssi_rate_benchmark()),
      "tbl-ssi-rate-per-100-procedures")
    install_render_setup("Partner-Report", "all")
    expect_match(notes_text(ref), the_entry(sR, "ssi"), fixed = TRUE)
    expect_match(notes_text(own), the_entry(sR, "ssi"), fixed = TRUE)
  })())
})
