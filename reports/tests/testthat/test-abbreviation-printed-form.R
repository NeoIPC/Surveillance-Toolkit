# What the abbreviations footnote explains, beyond the first-printing rule
# the abbreviation-footnote test holds: a translation that leaves the
# English abbreviation standing in its strings (a German table printing
# "CVC-associated sepsis/BSI" while the glossary writes ZVK) is searched and
# explained by the form the table prints; an entry whose expansion repeats
# its abbreviation, letter case aside, is left out; the entries join by the
# language's own clause separator; the search reads the row groups and the
# stubhead beside the column labels; and a footnote gt leaves out of the
# render explains nothing.
#
#   Rscript reports/tests/run-report-tests.R

if (!requireNamespace("gt", quietly = TRUE)) {
  rlang::abort("gt is required to build the tables these tests read")
}

notes_text <- function(gt_tbl)
  paste(unlist(gt_tbl$`_footnotes`$footnotes), collapse = "\n")

# The copy install_render_setup has just put in the global environment; the
# testthat shadow copy would carry one explanation state across these tests.
explain_now <- function() get("gt_explain_abbreviations", envir = globalenv())

# String resources of the shape gt_explain_abbreviations reads, with the
# abbreviations and terms each test names and the templates as the English
# catalogue carries them.
made_sR <- function(..., separator = "; ") {
  c(list(...), list(
    abbreviation_entry = "{abbr}, {term}",
    abbreviation_footnote = "Abbreviations: {entries}",
    contributors = list(separatorClauses = separator)))
}

# A one-column table whose single column label is the string given.
table_labeled <- function(label)
  gt::gt(data.frame(x = 1:2)) |>
    gt::cols_label(x = label)

test_that("a translation that prints the English abbreviation explains that form", {
  local((function() {
    leaked <- c("tbl")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    # The German device table's row prints the English phrase while the
    # glossary carries ZVK; the note must explain the form the table prints.
    sR <- made_sR(cvc = "ZVK", cvc_sc = "ZVK",
                  central_venous_catheter = "Zentraler Venenkatheter",
                  bloodstream_infection = "Blutstrominfektion")
    tbl <- explain_now()(table_labeled("CVC-associated sepsis/BSI"), sR)
    expect_match(notes_text(tbl), "CVC, Zentraler Venenkatheter", fixed = TRUE)
    expect_no_match(notes_text(tbl), "ZVK, Zentraler Venenkatheter",
                    fixed = TRUE)
  })())
})

test_that("an entry whose expansion repeats its abbreviation is left out", {
  local((function() {
    leaked <- c("tbl")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    # A language that writes the term where the abbreviation stands makes an
    # entry explain itself; the note carries only the entries that explain.
    for (term in c("BSI", "bsi")) {
      # A fresh render each round: the first table consumed what it explained.
      install_render_setup("Partner-Report", "none")
      sR <- made_sR(bsi = "BSI", bloodstream_infection = term,
                    cvc = "CVC", central_venous_catheter =
                      "central venous catheter")
      tbl <- explain_now()(table_labeled("CVC days and BSI rates"), sR)
      expect_match(notes_text(tbl),
                   "Abbreviations: CVC, central venous catheter", fixed = TRUE)
      expect_no_match(notes_text(tbl), "BSI, BSI", fixed = TRUE)
      expect_no_match(notes_text(tbl), "BSI, bsi", fixed = TRUE)
    }
  })())
})

test_that("a footnote gt leaves out of the render explains nothing", {
  local((function() {
    leaked <- c("tbl")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    # Beside a note at a shown place, gt 1.4.0 renders neither a note
    # anchored to a hidden column's label nor one anchored to its cells, and
    # alone the label anchor stops the render: what the reader never gets
    # explains nothing, so the table owes the reader the entry for an
    # abbreviation that stands only there.
    for (anchor in c("label", "cell")) {
      # A fresh render each round: the first table consumed what it explained.
      install_render_setup("Partner-Report", "none")
      sR <- made_sR(inv = "INV", invasive_ventilation = "invasive ventilation")
      tbl <- gt::gt(data.frame(shown = 1:2, off = 3:4)) |>
        gt::cols_hide(columns = "off") |>
        gt::tab_footnote(
          "Device days (INV)",
          locations = if (anchor == "label")
            gt::cells_column_labels(columns = "off")
          else
            gt::cells_body(columns = "off", rows = 1L)) |>
        gt::tab_footnote("Counts per department",
                         locations = gt::cells_column_labels(columns = "shown")) |>
        explain_now()(sR)
      # INV stands in no note the reader gets, so the table explains nothing.
      expect_no_match(notes_text(tbl), "Abbreviations:", fixed = TRUE)
      # And it stays unexplained: the next table that prints INV owes the
      # reader the entry.
      later <- explain_now()(table_labeled("Device days (INV)"), sR)
      expect_match(notes_text(later),
                   "Abbreviations: INV, invasive ventilation", fixed = TRUE)
    }
  })())
})

test_that("a self-explaining abbreviation is still consumed", {
  local((function() {
    leaked <- c("tbl")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    sR <- made_sR(bsi = "BSI", bloodstream_infection = "BSI",
                  cvc = "CVC", central_venous_catheter =
                    "central venous catheter")
    tbl <- explain_now()(table_labeled("BSI rates"), sR)
    expect_equal(nrow(tbl$`_footnotes`), 0L)
    # The next table on a layer that carries the term must stay quiet too:
    # the abbreviation was consumed even though no entry ever explained it.
    sR_full <- made_sR(bsi = "BSI",
                       bloodstream_infection = "bloodstream infection")
    later <- explain_now()(table_labeled("BSI again"), sR_full)
    expect_equal(nrow(later$`_footnotes`), 0L)
  })())
})

test_that("the entries join by the language's clause separator", {
  local((function() {
    leaked <- c("tbl")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    sR <- made_sR(
      bsi = "BSI", bloodstream_infection = "bloodstream infection",
      cvc = "CVC", central_venous_catheter = "central venous catheter",
      separator = " · ")
    tbl <- explain_now()(table_labeled("CVC days and BSI rates"), sR)
    expect_match(notes_text(tbl), paste(
      "Abbreviations: BSI, bloodstream infection ·",
      "CVC, central venous catheter"), fixed = TRUE)
  })())
})

test_that("a footnote on a spanner that shows no column explains nothing", {
  local((function() {
    leaked <- c("tbl")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    # gt 1.4.0 renders neither the label nor the note of a spanner whose
    # every column stands hidden: the note explains nothing, and the next
    # table that prints the abbreviation visibly still owes the entry.
    install_render_setup("Partner-Report", "none")
    sR <- made_sR(inv = "INV", invasive_ventilation = "invasive ventilation")
    tbl <- gt::gt(data.frame(shown = 1:2, off = 3:4)) |>
      gt::tab_spanner(label = "Device days", columns = "off") |>
      gt::cols_hide(columns = "off") |>
      gt::tab_footnote("Device days (INV)",
                       locations = gt::cells_column_spanners(spanners = "Device days")) |>
      gt::tab_footnote("Counts per department",
                       locations = gt::cells_column_labels(columns = "shown")) |>
      explain_now()(sR)
    expect_no_match(notes_text(tbl), "Abbreviations:", fixed = TRUE)
    later <- explain_now()(table_labeled("Device days (INV)"), sR)
    expect_match(notes_text(later),
                 "Abbreviations: INV, invasive ventilation", fixed = TRUE)
  })())
})

test_that("an abbreviation on a spanner that shows no column is not consumed", {
  local((function() {
    leaked <- c("tbl")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    # gt 1.4.0 renders no spanner label whose every column stands hidden:
    # the label shows no abbreviation to the reader, so this table explains
    # nothing and the abbreviation stays for the next visible one.
    install_render_setup("Partner-Report", "none")
    sR <- made_sR(inv = "INV", invasive_ventilation = "invasive ventilation")
    tbl <- gt::gt(data.frame(shown = 1:2, off = 3:4)) |>
      gt::tab_spanner(label = "Device days (INV)", columns = "off") |>
      gt::cols_hide(columns = "off") |>
      gt::tab_footnote("Counts per department",
                       locations = gt::cells_column_labels(columns = "shown")) |>
      explain_now()(sR)
    expect_no_match(notes_text(tbl), "Abbreviations:", fixed = TRUE)
    later <- explain_now()(table_labeled("Device days (INV)"), sR)
    expect_match(notes_text(later),
                 "Abbreviations: INV, invasive ventilation", fixed = TRUE)
  })())
})

test_that("a translation printing only its short form explains that form", {
  local((function() {
    leaked <- c("tbl")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    # The catalogue's primary form prints nowhere, nor does the English one; the
    # table prints the short form, and the entry must name the form the reader
    # sees.
    sR <- made_sR(cvc = "Zentraler VK", cvc_sc = "ZVK",
                  central_venous_catheter = "Zentraler Venenkatheter")
    tbl <- explain_now()(table_labeled("ZVK-Tage"), sR)
    expect_equal(notes_text(tbl), "Abbreviations: ZVK, Zentraler Venenkatheter")
  })())
})

test_that("each form of an abbreviation is explained at the first table that prints it", {
  sR <- made_sR(cvc = "ZVK", central_venous_catheter = "Zentraler Venenkatheter",
                ssi = "WI", surgical_site_infection = "Postoperative Wundinfektion")
  install_render_setup("Partner-Report", "none")
  # The English form first, as in the German table of device-associated
  # infections, whose reader does not know the later ZVK by it.
  first <- explain_now()(table_labeled("CVC-associated"), sR)
  second <- explain_now()(table_labeled("ZVK-Tage"), sR)
  expect_equal(notes_text(first), "Abbreviations: CVC, Zentraler Venenkatheter")
  expect_equal(notes_text(second), "Abbreviations: ZVK, Zentraler Venenkatheter")
  # The translated form first, and the English one after it.
  first <- explain_now()(table_labeled("WI"), sR)
  second <- explain_now()(table_labeled("SSI"), sR)
  expect_equal(notes_text(first), "Abbreviations: WI, Postoperative Wundinfektion")
  expect_equal(notes_text(second), "Abbreviations: SSI, Postoperative Wundinfektion")
  # Neither is explained a second time.
  for (label in c("CVC und ZVK", "WI, SSIs"))
    expect_equal(nrow(explain_now()(table_labeled(label), sR)$`_footnotes`), 0L,
                 label = label)

  # Both in one table.
  install_render_setup("Partner-Report", "none")
  both <- explain_now()(table_labeled("CVC-associated (ZVK)"), sR)
  expect_equal(notes_text(both), paste0(
    "Abbreviations: CVC, Zentraler Venenkatheter; ",
    "ZVK, Zentraler Venenkatheter"))
})

test_that("a form that differs from a printed one in its letter case alone has no entry of its own", {
  install_render_setup("Partner-Report", "none")
  sR <- made_sR(inv = "інвазивна ШВЛ", inv_sc = "Інвазивна ШВЛ",
                invasive_ventilation = "інвазивна вентиляція")
  tbl <- explain_now()(table_labeled("Інвазивна ШВЛ; інвазивна ШВЛ"), sR)
  expect_equal(notes_text(tbl), "Abbreviations: інвазивна ШВЛ, інвазивна вентиляція")
  later <- explain_now()(table_labeled("Інвазивна ШВЛ"), sR)
  expect_equal(nrow(later$`_footnotes`), 0L)
})

test_that("a term that the glossary writes out in place of an abbreviation explains nothing and uses nothing up", {
  install_render_setup("Partner-Report", "none")
  # The Ukrainian glossary has no abbreviation for BSI, and its tables print
  # the English one beside the term.
  sR <- made_sR(bsi = "інфекція кровотоку", bsi_sc = "Інфекція кровотоку",
                bloodstream_infection = "bloodstream infection")
  tbl <- explain_now()(table_labeled("Інфекція кровотоку"), sR)
  expect_equal(nrow(tbl$`_footnotes`), 0L)
  later <- explain_now()(table_labeled("Лабораторно підтверджена BSI (інфекція кровотоку)"), sR)
  expect_equal(notes_text(later), "Abbreviations: BSI, bloodstream infection")
  # A no-break space parts two words as well. A phrase that holds an abbreviation
  # is one, and so are a single word in small letters and whatever a script
  # without letter case writes.
  expect_equal(get("spelled_out", envir = globalenv())(
    c("інфекція кровотоку", "infekcja\u00a0krwi", "інвазивна ШВЛ", "BSI", "ВІТ",
      "sepsa", "זיהום בדם")),
    c(TRUE, TRUE, FALSE, FALSE, FALSE, FALSE, FALSE))
})

test_that("a missing expansion stops the render", {
  install_render_setup("Partner-Report", "none")
  expect_error(explain_now()(table_labeled("CVC days"), made_sR(cvc = "CVC")))
})

test_that("an abbreviation carried only by a shown spanner is explained", {
  for (anchor in c("label", "note")) {
    # A fresh render each round: the first table consumed what it explained.
    install_render_setup("Partner-Report", "none")
    sR <- made_sR(inv = "INV", invasive_ventilation = "invasive ventilation")
    # The over-exclusion direction: shown_spanners must keep a spanner whose
    # columns all show, whatever carries the abbreviation.
    spanned <- gt::gt(data.frame(dev = 1:2)) |>
      gt::tab_spanner(label = if (anchor == "label") "Device days (INV)" else "Device days",
                      columns = "dev")
    if (anchor == "note")
      spanned <- spanned |>
        gt::tab_footnote("Device days (INV)",
                         locations = gt::cells_column_spanners(spanners = "Device days"))
    tbl <- explain_now()(spanned, sR)
    expect_match(notes_text(tbl),
                 "Abbreviations: INV, invasive ventilation", fixed = TRUE)
  }
})

test_that("an abbreviation carried only by a row group is explained", {
  local((function() {
    leaked <- c("tbl")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    sR <- made_sR(cvc = "CVC",
                  central_venous_catheter = "central venous catheter")
    tbl <- gt::gt(data.frame(row = c("a", "b"), x = 1:2),
                  rowname_col = "row") |>
      gt::tab_row_group("Device days (CVC)", rows = 1L) |>
      explain_now()(sR)
    expect_match(notes_text(tbl),
                 "Abbreviations: CVC, central venous catheter", fixed = TRUE)
  })())
})

test_that("an abbreviation carried only by the stubhead is explained", {
  local((function() {
    leaked <- c("tbl")
    on.exit(rm(list = intersect(leaked, ls(globalenv())), envir = globalenv()))
    install_render_setup("Partner-Report", "none")
    sR <- made_sR(inv = "INV", invasive_ventilation = "invasive ventilation")
    tbl <- gt::gt(data.frame(x = 1:2)) |>
      gt::tab_stubhead(label = "Device days (INV)") |>
      explain_now()(sR)
    expect_match(notes_text(tbl),
                 "Abbreviations: INV, invasive ventilation", fixed = TRUE)
  })())
})
