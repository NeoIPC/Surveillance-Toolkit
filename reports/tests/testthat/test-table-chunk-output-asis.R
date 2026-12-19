# A labelled table chunk whose no-data branch prints a sentence through
# `no_data_table()` cat()s raw Pandoc div markers and a LaTeX longtable —
# text that renders right only when knitr passes it through verbatim, which
# the chunk option `output: asis` does. Without it a real render shows the
# reader fenced markup instead of the sentence; the render harness cannot
# see that because it parses the purled region as plain code, where `#|`
# options are inert comments. The case below enumerates every labelled
# chunk of the reports'
# `tables/` files whose body calls `no_data_table()` and pins the option on
# each one, read from knitr's own extraction.

# The labelled chunks of one report's `tables/` files whose bodies call
# `no_data_table()`: purl carries each chunk's options as `#|` comment
# lines at the head of its region, so a chunk is its region's leading `#|`
# run plus the code that follows.
no_data_chunks <- function(report) {
  files <- list.files(report_path(report, "tables"), pattern = "\\.qmd$",
                      full.names = TRUE)
  chunks <- list()
  for (file in files) {
    purled <- knitr::purl(file, quiet = TRUE, output = tempfile(fileext = ".R"))
    lines <- readLines(purled, warn = FALSE)
    unlink(purled)
    sep <- grep("^## -{4}", lines)
    ends <- c(sep[-1L], length(lines) + 1L)
    for (i in seq_along(sep)) {
      region <- lines[(sep[i] + 1L):(ends[i] - 1L)]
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
  checked <- 0L
  for (report in c("Reference-Report", "Partner-Report")) {
    for (chunk in no_data_chunks(report)) {
      checked <- checked + 1L
      expect_true(
        any(grepl("^#\\|[[:space:]]*output:[[:space:]]*asis[[:space:]]*$",
                  chunk$block)),
        label = paste0(report, "/", chunk$file, " `", chunk$label,
                       "` chunk carries output: asis")
      )
    }
  }
  # A floor, so an enumeration that finds almost nothing cannot read as a
  # clean pass over the whole tree.
  expect_gt(checked, 10L)
})
