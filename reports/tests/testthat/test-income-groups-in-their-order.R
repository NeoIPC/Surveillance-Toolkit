# The World Bank income groups on a report's title page and in the notes that
# name them. The groups stand in the World Bank's own order — high, upper
# middle, lower middle, low, then the classes the reports do not know, and last
# the countries without a class — in every language, while the countries
# within a group keep the collation of the report's language. The cases lay out
# a toolkit of their own, as the string cascade test does, and read the two
# notes' definitions out of the reports' `_setup.qmd` — render machinery that
# is not sourced whole — evaluating each in the case's own environment, so a
# note and the title-page list of one language are compared over one string
# layer.
#
#   Rscript reports/tests/run-report-tests.R

# The case toolkit, modelled on `with_localized` of the string cascade test and
# holding the purled `_setup.qmd` files too, so a case can evaluate a note's
# definition beside the helpers and the string resources it reads. The locale's
# territory stands in every case, as the renders set one: the string resources
# read a layer of the language in its territory only while `localeObj` carries
# a territory, so a toolkit without the element would never read the French
# layer and would silently name everything in English.
with_income_toolkit <- function(files, language, territory, code) {
  root <- withr::local_tempdir()
  place <- function(path) {
    target <- file.path(root, path)
    dir.create(dirname(target), recursive = TRUE, showWarnings = FALSE)
    target
  }
  for (path in c("common.yaml", "common-basics.yaml", "translation-notice.yaml",
                 "Validation-Report/content/_sR.yaml"))
    file.copy(report_path(path), place(file.path("reports", path)))
  file.copy(report_path("..", "glossary.yaml"), place("glossary.yaml"))
  for (path in names(files)) yaml::write_yaml(files[[path]], place(path))
  purled <- vapply(c("Partner-Report", "Reference-Report"), function(report) {
    knitr::purl(report_path(report, "_setup.qmd"), quiet = TRUE,
                output = tempfile(fileext = ".R"))
  }, character(1))
  env <- new.env(parent = globalenv())
  env$logDebug <- function(...) invisible(NULL)
  env$localeObj <- list(language = language, territory = territory)
  source(report_path("common", "helpers.R"), local = env)
  env$.setup_src <- purled
  env$eval_setup_definition <- function(report, name) {
    e <- Filter(function(x) {
      is.call(x) && identical(as.character(x[[1]]), "<-") &&
        identical(as.character(x[[2]]), name)
    }, as.list(parse(env$.setup_src[[report]])))
    if (length(e) != 1L)
      rlang::abort(
        paste0("`", name, "` is not assigned exactly once at the top level"))
    eval(e[[1]], envir = env)
    invisible(NULL)
  }
  withr::local_dir(file.path(root, "reports", "Validation-Report"))
  env$sR <- env$get_string_resources(env$localeObj)
  code(env)
}

french_classes <- list(
  not_available = "Non disponible.",
  worldBankClassNames = list(
    high_income = "Revenu \u00e9lev\u00e9",
    low_income = "Faible revenu",
    lower_middle_income = "Revenu interm\u00e9diaire, tranche inf\u00e9rieure",
    upper_middle_income = "Revenu interm\u00e9diaire, tranche sup\u00e9rieure"))

# One country per class and one without a class. `class` stands for the values
# a report's dataset carries, as text or as the factor with the protocol's
# levels that neoipcr delivers.
income_countries <- function(class = c("H", "UM", "LM", "L", NA)) {
  tibble::tibble(
    name = c("Germany", "Austria", "Albania", "Freedonia", "Zzzzz Land"),
    wb_class = class)
}

# The class each group of the printed list names, before its countries. The
# separator "; " stands only between groups: no class's name holds it.
group_labels <- function(formatted) {
  groups <- strsplit(formatted, "; ", fixed = TRUE)[[1]]
  sub(": \\*.*$", "", groups)
}

test_that("the income groups stand in their own order, in every language", {
  expected_en <- paste(
    "High income: *Germany*",
    "Upper middle income: *Austria*",
    "Lower middle income: *Albania*",
    "Low income: *Freedonia*",
    "Not available.: *Zzzzz Land*",
    sep = "; ")
  expected_fr <- paste(
    "Revenu \u00e9lev\u00e9: *Germany*",
    "Revenu interm\u00e9diaire, tranche sup\u00e9rieure: *Austria*",
    "Revenu interm\u00e9diaire, tranche inf\u00e9rieure: *Albania*",
    "Faible revenu: *Freedonia*",
    "Non disponible.: *Zzzzz Land*",
    sep = "; ")
  protocol_levels <- c("L", "LM", "UM", "H")
  factor_classes <- factor(income_countries()$wb_class,
                           levels = protocol_levels)
  with_income_toolkit(list(), "en", "GB", function(env) {
    expect_identical(env$format_countries(income_countries()), expected_en)
    # The order is the classes' own, so the column's type and its levels'
    # order change nothing.
    expect_identical(
      env$format_countries(income_countries(factor_classes)),
      expected_en)
    # The countries within a group keep the collation of the language, which
    # the expectation takes from `country_names()`: the case holds that the
    # title-page list keeps that function's order, not the collation itself,
    # which is `country_names()`'s own contract.
    many <- tibble::tibble(
      name = c("Germany", "Ghana", "Austria", "Albania"),
      wb_class = c("H", "H", "UM", "UM"))
    expect_identical(
      env$format_countries(many),
      paste0("High income: *",
             paste(env$country_names(c("Germany", "Ghana"), env$sR),
                   collapse = "*, *"),
             "*; Upper middle income: *",
             paste(env$country_names(c("Austria", "Albania"), env$sR),
                   collapse = "*, *"), "*"))
  })
  with_income_toolkit(list("reports/common.fr_FR.yaml" = french_classes),
                      "fr", "FR", function(env) {
    expect_identical(env$format_countries(income_countries()), expected_fr)
    expect_identical(env$format_countries(
      income_countries(factor_classes)), expected_fr)
  })
})

test_that("an unknown class stands on its own behind the known, the missing last", {
  countries <- income_countries()
  countries$wb_class[[5]] <- "VH"
  with_income_toolkit(list("reports/common.fr_FR.yaml" = french_classes),
                      "fr", "FR", function(env) {
    # A class code the reports do not know keeps a group of its own, named by
    # the code itself, behind the four known classes and before the countries
    # without a class.
    expect_identical(
      group_labels(env$format_countries(countries)),
      c("Revenu \u00e9lev\u00e9",
        "Revenu interm\u00e9diaire, tranche sup\u00e9rieure",
        "Revenu interm\u00e9diaire, tranche inf\u00e9rieure",
        "Faible revenu", "VH"))
    # A class whose translated name equals another group's label stays a group
    # of its own: the label is printed twice, the countries never merge.
    merged <- env$sR
    merged$worldBankClassNames$high_income <- "Faible revenu"
    env$sR <- merged
    expect_identical(
      group_labels(env$format_countries(income_countries())),
      c("Faible revenu",
        "Revenu interm\u00e9diaire, tranche sup\u00e9rieure",
        "Revenu interm\u00e9diaire, tranche inf\u00e9rieure",
        "Faible revenu", "Non disponible."))
  })
  with_income_toolkit(list(), "en", "GB", function(env) {
    # Two unknown classes keep two groups named by their codes, behind the
    # known classes, in the order the dataset carries them.
    two_unknown <- countries
    two_unknown$wb_class[[2]] <- "VL"
    expect_identical(
      group_labels(env$format_countries(two_unknown)),
      c("High income", "Lower middle income", "Low income", "VL", "VH"))
    # Countries whose class is missing stand in one group however the dataset
    # spells the missing: an absent value and blank text never split it.
    blanked <- tibble::tibble(
      name = c("Alpha Land", "Beta Land", "Gamma Land", "Delta Land"),
      wb_class = c("H", NA, " ", ""))
    expect_identical(
      group_labels(env$format_countries(blanked)),
      c("High income", "Not available."))
    # A known class whose translated name the string resources do not carry is
    # named by the word for a missing class, and stays a group of its own
    # beside the countries that really have no class.
    broken <- env$sR
    broken$worldBankClassNames$upper_middle_income <- NULL
    env$sR <- broken
    expect_identical(
      group_labels(env$format_countries(income_countries())),
      c("High income", "Not available.", "Lower middle income", "Low income",
        "Not available."))
  })
})

test_that("the notes of both reports name the groups in the list's order", {
  # A class's translated name can hold a comma, so the notes' lists are
  # compared whole, against the words of the list's labels joined by hand.
  # The partner's note names the classes of a side only where the two sides
  # differ at all, so its own and its reference dataset hold different classes.
  own <- income_countries()
  ref <- income_countries(c("UM", NA, "L", NA, NA))
  with_income_toolkit(list(), "en", "GB", function(env) {
    env$eval_setup_definition("Partner-Report", "detect_wb_class_mismatch")
    env$eval_setup_definition("Reference-Report", "detect_mixed_wb_classes")
    mismatch <- env$detect_wb_class_mismatch(own, ref, "full")
    # The mismatch note names the classes a side holds, not the missing one,
    # and names those in the order the list gives them.
    expect_identical(mismatch$own_classes,
                     paste("High income", "Upper middle income",
                           "Lower middle income", "Low income", sep = ", "))
    expect_identical(mismatch$ref_classes,
                     paste("Upper middle income", "Low income", sep = ", "))
    mixed <- env$detect_mixed_wb_classes(income_countries(), "full")
    # The reference note reads its classes through `sort()`, which drops the
    # missing one before any name is read: it names the known classes only,
    # in the order the list gives them.
    expect_identical(mixed$class_names,
                     paste("High income", "Upper middle income",
                           "Lower middle income", "Low income", sep = ", "))
    # A reference dataset of one known class and countries without one stays
    # one class to the note: the note's `sort()` drops the missing class.
    single <- income_countries()
    single$wb_class <- c("H", NA, NA, NA, NA)
    expect_identical(env$detect_mixed_wb_classes(single, "full")$has_mixed,
                     FALSE)
    # The classes' own order holds whatever the column's type: the note reads
    # a factor as neoipcr delivers it.
    factor_own <- own
    factor_own$wb_class <- factor(own$wb_class,
                                  levels = c("L", "LM", "UM", "H"))
    expect_identical(
      env$detect_wb_class_mismatch(factor_own, ref, "full")$own_classes,
      mismatch$own_classes)
    # A class the reports do not know reaches both notes: the Partner's filter
    # and the Reference's `sort()` drop the missing class only, so the unknown
    # one keeps a name of its own, its code, behind the known classes.
    vh_own <- income_countries()
    vh_own$wb_class[[5]] <- "VH"
    expect_identical(
      env$detect_wb_class_mismatch(vh_own, ref, "full")$own_classes,
      paste("High income", "Upper middle income", "Lower middle income",
            "Low income", "VH", sep = ", "))
    expect_identical(
      env$detect_mixed_wb_classes(vh_own, "full")$class_names,
      paste("High income", "Upper middle income", "Lower middle income",
            "Low income", "VH", sep = ", "))
  })
  with_income_toolkit(list("reports/common.fr_FR.yaml" = french_classes),
                      "fr", "FR", function(env) {
    env$eval_setup_definition("Partner-Report", "detect_wb_class_mismatch")
    env$eval_setup_definition("Reference-Report", "detect_mixed_wb_classes")
    mismatch <- env$detect_wb_class_mismatch(own, ref, "full")
    expect_identical(
      mismatch$own_classes,
      paste("Revenu \u00e9lev\u00e9",
            "Revenu interm\u00e9diaire, tranche sup\u00e9rieure",
            "Revenu interm\u00e9diaire, tranche inf\u00e9rieure",
            "Faible revenu", sep = ", "))
    expect_identical(
      mismatch$ref_classes,
      paste("Revenu interm\u00e9diaire, tranche sup\u00e9rieure",
            "Faible revenu", sep = ", "))
    mixed <- env$detect_mixed_wb_classes(income_countries(), "full")
    expect_identical(
      mixed$class_names,
      paste("Revenu \u00e9lev\u00e9",
            "Revenu interm\u00e9diaire, tranche sup\u00e9rieure",
            "Revenu interm\u00e9diaire, tranche inf\u00e9rieure",
            "Faible revenu", sep = ", "))
  })
})
