# The Validation Report includes, for the rules that fired, each detail those
# rules cite and the solutions those details draw on, closed over the
# solutions the included solutions cite in turn. `selected_details()` (with
# `close_solutions()`) in `_mapping.qmd` gives the selection the render prints
# in `_content.qmd`, and this file holds it against the cross-references the
# texts themselves carry, read from the abstract syntax tree (AST) that
# `pandoc -t json` writes: a reference to a detail or solution the report
# leaves out would stand in the PDF as `?@sec-…`, and only these checks and a
# render can catch it before one. The AST is exact where a pattern also
# matches a reference inside a code span. Case 7 refuses two such forms both
# collectors read past — the Quarto shortcode `{{< ref ... >}}` and the plain
# Markdown link `](#sec-…)` — and case 8 holds the two collections against
# each other, file by file.
#
# Pandoc comes from `NEOIPC_PANDOC`, the `pandoc` on the path, or the one a
# Quarto installation bundles; a run without it fails rather than skips, since
# a skipped file is green.
#
#   Rscript reports/tests/run-report-tests.R

# The render runs each chunk with the report directory as its working
# directory, and `_mapping.qmd`'s readers resolve the texts' paths from there.
in_report_dir <- function(expr) {
  old <- setwd(report_path("Validation-Report"))
  on.exit(setwd(old))
  expr
}

pandoc_exec <- function() {
  from_env <- Sys.getenv("NEOIPC_PANDOC", "")
  if (nzchar(from_env) && file.exists(from_env))
    return(normalizePath(from_env, winslash = "/"))
  on_path <- unname(Sys.which("pandoc"))
  if (nzchar(on_path))
    return(on_path)
  quarto <- unname(Sys.which("quarto"))
  if (nzchar(quarto)) {
    bundled <- normalizePath(
      file.path(dirname(normalizePath(quarto)), "tools", "pandoc"),
      winslash = "/", mustWork = FALSE)
    for (candidate in c(bundled, paste0(bundled, ".exe")))
      if (file.exists(candidate))
        return(candidate)
  }
  rlang::abort(paste(
    "no pandoc found: install it, or Quarto (whose bin/tools holds one), or",
    "point NEOIPC_PANDOC at the binary. This check reads each text's",
    "cross-references from Pandoc's JSON AST and does not skip without it."),
    class = "neoipc_pandoc_missing")
}

pandoc_json <- function(file) {
  out <- tempfile(fileext = ".json")
  args <- c("-r", "markdown", "-t", "json", "-o", shQuote(out), shQuote(file))
  # The run answers through the system2 status, and the reader refuses a
  # missing or empty answer, so a pandoc that fails on one file cannot pass
  # silently.
  status <- suppressWarnings(system2(
    pandoc_exec(), args, stdout = FALSE, stderr = FALSE))
  if (!identical(as.integer(status), 0L))
    rlang::abort(sprintf("pandoc failed on %s with status %d", file, status))
  out
}

# Each text is put through Pandoc once per run of this file: the cases below
# read the same texts over and over, and a Pandoc run costs about a second and
# a half. The cache holds what the reader read, never what a case did with it.
ast_ref_cache <- new.env(parent = emptyenv())

# Every `@sec-…` reference of one file, from its Pandoc JSON AST. A Quarto
# cross-reference arrives as a `Cite` inline whose citation record names the
# target; a literal mention inside a code span stays text of a `Code` node,
# and a raw Markdown or LaTeX block carries its own text. The citation record
# is read by name where it is keyed and by position where it is a plain list;
# every text here arrives under the keyed shape (Pandoc 3.10, API 1.23), and a
# record neither branch knows fails naming the API version. Both this reader
# and `pattern_refs()` read the file as it stands on disk, before knitr
# evaluates inline R.
ast_refs_uncached <- function(file) {
  json <- suppressWarnings(jsonlite::read_json(
    pandoc_json(file), simplifyVector = FALSE))
  api_version <- json[["pandoc-api-version"]]
  cites <- character(0)
  literals <- character(0)
  citation_id <- function(record) {
    if (is.list(record) && !is.null(record[["citationId"]]))
      return(record[["citationId"]])
    if (is.list(record) && length(record) >= 1L &&
        is.character(record[[1L]]) && length(record[[1L]]) == 1L)
      return(record[[1L]])
    rlang::abort(sprintf(
      "cannot read a citation record of the shape Pandoc API %s writes",
      paste(api_version, collapse = ".")))
  }
  visit <- function(node) {
    if (!is.list(node))
      return(invisible(NULL))
    if (identical(node[["t"]], "Cite")) {
      for (record in node[["c"]][[1L]])
        cites <<- c(cites, citation_id(record))
      visit(node[["c"]][[2L]])
    } else if (identical(node[["t"]], "Code") ||
               identical(node[["t"]], "RawInline") ||
               identical(node[["t"]], "RawBlock")) {
      for (part in node[["c"]])
        if (is.character(part) && any(grepl("sec-", part, fixed = TRUE)))
          literals <<- c(literals, part)
      for (child in node)
        visit(child)
    } else {
      for (child in node)
        visit(child)
    }
  }
  visit(json[["blocks"]])
  # One regex per kind: a file citing @sec-solution-9 must not count as
  # citing detail 9.
  numbers_after <- function(names, prefix)
    unique(as.integer(unlist(regmatches(
      names, gregexpr(
        sprintf("(?<=sec-%s-)[0-9]+", prefix), names, perl = TRUE)))))
  list(
    solution = numbers_after(cites, "solution"),
    detail = numbers_after(cites, "problem-details"),
    literal_solution = numbers_after(literals, "solution"),
    literal_detail = numbers_after(literals, "problem-details"))
}

ast_refs <- function(file) {
  # mustWork = FALSE: a missing file must reach the reader and fail naming
  # the file there, not in path resolution; existing files resolve to one
  # canonical key whatever form the caller passed.
  key <- normalizePath(file, winslash = "/", mustWork = FALSE)
  if (!exists(key, envir = ast_ref_cache, inherits = FALSE))
    assign(key, ast_refs_uncached(file), envir = ast_ref_cache)
  get(key, envir = ast_ref_cache, inherits = FALSE)
}

# The render's own collector, `solution_references()` in `_mapping.qmd`, scans
# the whole raw text on disk for `@sec-solution-…`; this applies that pattern
# to the details as well, so the solution side of case 8 is what the render
# gathers — for details the render gathers no pattern at all, the mapping's
# table stands — and the AST shows no front matter, so a reference standing
# there would reach the render unseen.
pattern_refs <- function(file) {
  # base:: by name: testthat's namespace imports brio's compatibility shim of
  # readLines, and a test body whose environment chain reaches that namespace —
  # what a driver passing package = "testthat" hands it — gets the shim, which
  # reports that warn and encoding are ignored by brio::readLines(). The
  # qualification keeps the run warning-free.
  text <- paste(base::readLines(file, warn = FALSE, encoding = "UTF-8"),
                collapse = "\n")
  hits <- function(kind)
    unique(as.integer(gsub(
      paste0("@sec-", kind, "-"), "",
      unlist(regmatches(text, gregexpr(paste0("@sec-", kind, "-[0-9]+"), text))),
      fixed = TRUE)))
  list(solution = hits("solution"), detail = hits("problem-details"))
}

detail_file <- function(ids)
  vapply(as.integer(ids), function(id)
    report_path("Validation-Report", sprintf("en/_problem_detail_%04d.Rmd", id)),
    character(1))
solution_file <- function(ids)
  vapply(as.integer(ids), function(id)
    report_path("Validation-Report", sprintf("en/_solution_%04d.Rmd", id)),
    character(1))

# The tables and closers of `_mapping.qmd`, purled — a render reads the same
# chunk.
install_validation_mapping <- function() {
  e <- new.env(parent = globalenv())
  mapping_qmd <- normalizePath(
    report_path("Validation-Report", "_mapping.qmd"), winslash = "/")
  in_report_dir({
    mapping <- tempfile(fileext = ".R")
    knitr::purl(mapping_qmd, output = mapping, quiet = TRUE)
    source(mapping, local = e)
  })
  e
}

test_that("the selection holds every rule at once, as the render's expression did", {
  local((function() {
    e <- install_validation_mapping()
    # The detail table last-to-first, so the ordering selected_details()
    # applies is load-bearing: the mirror below arranges by sortOrder from the
    # same reversed table, and a selection that skipped the ordering could no
    # longer pass by coincidence with a source table that already stands in
    # section order.
    e$problem_detail_info <-
      e$problem_detail_info[rev(seq_len(nrow(e$problem_detail_info))), ]
    all_rules <- e$problem_info$id
    moved <- in_report_dir(e$selected_details(all_rules))
    kept <- e$problem_detail_info |>
      dplyr::semi_join(
        e$problem_info |>
          dplyr::filter(id %in% all_rules) |>
          dplyr::select(usedDetails) |>
          tidyr::unnest_longer(usedDetails),
        dplyr::join_by(id == usedDetails)) |>
      dplyr::arrange(sortOrder) |>
      dplyr::mutate(filePath = paste0(
        "en", "/_problem_detail_", sprintf("%04d", id), ".Rmd")) |>
      dplyr::select(filePath, usedSolutions) |>
      dplyr::distinct()
    expect_identical(
      moved[, c("filePath", "usedSolutions")],
      kept[, c("filePath", "usedSolutions")])
    # A single rule's report lists its details in the order their sections
    # take, with none listed twice. The expectation pulls the ids through
    # `sortOrder` from the reversed table, so a selection that skipped the
    # ordering would come back last-to-first.
    for (rule in all_rules) {
      one <- in_report_dir(e$selected_details(rule))
      used <- e$problem_info$usedDetails[[match(rule, e$problem_info$id)]]
      expect_identical(
        one$id,
        e$problem_detail_info |>
          dplyr::filter(id %in% used) |>
          dplyr::arrange(sortOrder) |>
          dplyr::pull(id))
      expect_false(anyDuplicated(one$id) > 0L)
    }
  })())
})

test_that("a rule's report includes the detail its finding refers the reader to", {
  local((function() {
    e <- install_validation_mapping()
    for (i in seq_len(nrow(e$problem_info))) {
      rule <- e$problem_info$id[[i]]
      included <- in_report_dir(e$selected_details(rule))$id
      expect_true(e$problem_info$primaryDetail[[i]] %in% included,
                  label = sprintf("rule %d cites a detail it excludes", rule))
    }
  })())
})

test_that("every detail in a rule's report cites only details that report includes", {
  local((function() {
    e <- install_validation_mapping()
    refs <- lapply(detail_file(e$problem_detail_info$id), ast_refs)
    names(refs) <- as.character(e$problem_detail_info$id)
    for (i in seq_len(nrow(e$problem_info))) {
      rule <- e$problem_info$id[[i]]
      included <- in_report_dir(e$selected_details(rule))$id
      # An id missing from the AST map would read as NULL below, and a NULL
      # reference set passes every set-equality beside it.
      expect_true(all(as.character(included) %in% names(refs)),
                  label = sprintf("rule %d selects a detail the AST reads lack", rule))
      for (id in included) {
        stray <- setdiff(refs[[as.character(id)]]$detail, included)
        expect_identical(
          stray, integer(0),
          label = sprintf(
            "rule %d's report holds %s, which cites details that report excludes: %s",
            rule, basename(detail_file(id)), paste(stray, collapse = ", ")))
      }
    }
  })())
})

test_that("the solution closure holds every solution an included detail cites", {
  local((function() {
    e <- install_validation_mapping()
    refs <- lapply(detail_file(e$problem_detail_info$id), ast_refs)
    names(refs) <- as.character(e$problem_detail_info$id)
    for (i in seq_len(nrow(e$problem_info))) {
      rule <- e$problem_info$id[[i]]
      selection <- in_report_dir(e$selected_details(rule))
      expect_true(all(as.character(selection$id) %in% names(refs)),
                  label = sprintf("rule %d selects a detail the AST reads lack", rule))
      closure <- in_report_dir(
        e$close_solutions(unlist(selection$usedSolutions)))
      for (id in as.list(selection$id)) {
        stray <- setdiff(refs[[as.character(id)]]$solution, closure)
        expect_identical(
          stray, integer(0),
          label = sprintf(
            "rule %d's report holds %s, which cites solutions the rule's closure lacks: %s",
            rule, basename(detail_file(id)), paste(stray, collapse = ", ")))
      }
    }
  })())
})

test_that("every solution in the closure cites only solutions the closure holds, and details the report includes", {
  local((function() {
    e <- install_validation_mapping()
    refs <- lapply(solution_file(e$solution_info$id), ast_refs)
    names(refs) <- as.character(e$solution_info$id)
    for (i in seq_len(nrow(e$problem_info))) {
      rule <- e$problem_info$id[[i]]
      selection <- in_report_dir(e$selected_details(rule))
      closure <- in_report_dir(
        e$close_solutions(unlist(selection$usedSolutions)))
      expect_true(all(as.character(closure) %in% names(refs)),
                  label = sprintf("rule %d's closure holds a solution the AST reads lack", rule))
      for (id in closure) {
        stray <- setdiff(refs[[as.character(id)]]$solution, closure)
        expect_identical(
          stray, integer(0),
          label = sprintf(
            "rule %d's closure holds %s, which cites solutions the closure lacks: %s",
            rule, basename(solution_file(id)), paste(stray, collapse = ", ")))
        stray_details <- setdiff(refs[[as.character(id)]]$detail, selection$id)
        expect_identical(
          stray_details, integer(0),
          label = sprintf(
            "rule %d's closure holds %s, which cites details the report leaves out: %s",
            rule, basename(solution_file(id)),
            paste(stray_details, collapse = ", ")))
      }
    }
  })())
})

test_that("no text cites a detail or solution the catalogue does not have", {
  local((function() {
    e <- install_validation_mapping()
    for (id in e$problem_detail_info$id) {
      refs <- ast_refs(detail_file(id))
      stray <- setdiff(refs$detail, e$problem_detail_info$id)
      expect_identical(
        stray, integer(0),
        label = sprintf("%s cites details the catalogue lacks: %s",
                        basename(detail_file(id)),
                        paste(stray, collapse = ", ")))
      stray <- setdiff(refs$solution, e$solution_info$id)
      expect_identical(
        stray, integer(0),
        label = sprintf("%s cites solutions the catalogue lacks: %s",
                        basename(detail_file(id)),
                        paste(stray, collapse = ", ")))
    }
    for (id in e$solution_info$id) {
      refs <- ast_refs(solution_file(id))
      stray <- setdiff(refs$solution, e$solution_info$id)
      expect_identical(
        stray, integer(0),
        label = sprintf("%s cites solutions the catalogue lacks: %s",
                        basename(solution_file(id)),
                        paste(stray, collapse = ", ")))
      stray <- setdiff(refs$detail, e$problem_detail_info$id)
      expect_identical(
        stray, integer(0),
        label = sprintf("%s cites details the catalogue lacks: %s",
                        basename(solution_file(id)),
                        paste(stray, collapse = ", ")))
    }
  })())
})

test_that("no catalogued text carries a shortcode or a bare anchor link, which both collectors read past", {
  local((function() {
    e <- install_validation_mapping()
    # A `{{< ref sec-solution-9 >}}` renders as a numbered cross-reference but
    # arrives in the AST as neither a Cite nor readable text and carries no @
    # for the pattern; a `](#sec-solution-9)` renders as a plain link the
    # pattern likewise does not see. Either would cite what no check compares,
    # so both are refused here.
    files <- c(
      detail_file(as.integer(e$problem_detail_info$id)),
      solution_file(as.integer(e$solution_info$id)))
    for (file in files) {
      text <- paste(base::readLines(file, warn = FALSE, encoding = "UTF-8"),
                    collapse = "\n")
      expect_no_match(text, "{{<", fixed = TRUE, info = file)
      expect_no_match(text, "](#sec-", fixed = TRUE, info = file)
    }
  })())
})

test_that("the AST and the pattern collect the same references from every catalogued text", {
  local((function() {
    e <- install_validation_mapping()
    files <- c(
      detail_file(as.integer(e$problem_detail_info$id)),
      solution_file(as.integer(e$solution_info$id)))
    for (file in files) {
      from_ast <- ast_refs(file)
      from_pattern <- pattern_refs(file)
      expect_identical(
        sort(unique(c(from_ast$solution, from_ast$literal_solution))),
        sort(from_pattern$solution),
        label = sprintf("%s: AST and pattern disagree on solutions",
                        basename(file)))
      expect_identical(
        sort(unique(c(from_ast$detail, from_ast$literal_detail))),
        sort(from_pattern$detail),
        label = sprintf("%s: AST and pattern disagree on details",
                        basename(file)))
    }
  })())
})

test_that("every catalogued text stands where the render looks for it", {
  local((function() {
    e <- install_validation_mapping()
    expect_true(all(file.exists(detail_file(e$problem_detail_info$id))))
    expect_true(all(file.exists(solution_file(e$solution_info$id))))
  })())
})
