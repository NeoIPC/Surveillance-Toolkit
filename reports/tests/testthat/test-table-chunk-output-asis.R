# A labelled table chunk whose no-data branch prints a sentence through
# `no_data_table()` cat()s raw Pandoc div markers and a LaTeX longtable —
# text that renders right only when knitr passes it through verbatim, which
# the chunk option `output: asis` does. Without it a real render shows the
# reader fenced markup instead of the sentence; the render harness cannot
# see that because it parses the purled region as plain code, where `#|`
# options are inert comments. The case below enumerates every labelled
# chunk of the reports'
# `tables/` files whose body calls `no_data_table()` and pins the option on
# each one.

# The labelled chunks of one report's `tables/` files whose bodies call
# `no_data_table()`: a chunk is its leading run of `#|` option lines plus the
# code that follows.
no_data_chunks <- function(files) {
  chunks <- list()
  for (file in files) {
    for (region in written_chunks(file)) {
      first_code <- which(!grepl("^#\\|", region))
      block <- if (length(first_code)) head(region, first_code[1L] - 1L) else region
      body <- if (length(first_code)) region[first_code[1L]:length(region)] else character(0)
      label <- grep("^#\\|[[:space:]]*label:", block, value = TRUE)
      if (!length(label) || !length(body)) next
      if (any(grepl("no_data_table(", body, fixed = TRUE))) {
        chunks[[length(chunks) + 1L]] <- list(
          file = basename(file),
          label = trimws(sub("^#\\|[[:space:]]*label:[[:space:]]*", "",
                             label[1L])),
          block = block)
      }
    }
  }
  chunks
}

test_that("every labelled chunk printing a no-data sentence carries output: asis", {
  for (report in c("Reference-Report", "Partner-Report")) {
    files <- list.files(report_path(report, "tables"), pattern = "\\.qmd$",
                        full.names = TRUE)
    chunks <- no_data_chunks(files)
    # Every file that calls for such a sentence is among them, so that an
    # extraction that loses a chunk cannot read as a clean pass.
    calling <- Filter(function(file) {
      any(grepl("no_data_table(", readLines(file, warn = FALSE), fixed = TRUE))
    }, files)
    expect_gt(length(calling), 5L)
    expect_setequal(vapply(chunks, `[[`, character(1), "file"),
                    basename(calling))
    for (chunk in chunks) {
      expect_true(
        any(grepl("^#\\|[[:space:]]*output:[[:space:]]*asis[[:space:]]*$",
                  chunk$block)),
        label = paste0(report, "/", chunk$file, " `", chunk$label,
                       "` chunk carries output: asis")
      )
    }
  }
})
