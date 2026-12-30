# The R chunks of a report's document as they are written, whether or not a
# render would run them.
#
# A test that looks for a call or an option in a document has to see every
# chunk. knitr::purl() does not show them all: it evaluates each chunk's `eval`
# option, prints the error where the option names an object that only a render
# binds, and goes on without that chunk, so that what the test looks for can
# stand in a chunk the test never saw. Which objects are bound depends on the
# test files that ran before. scripts/report-r-code.R, with which the gates of
# the build read the reports, evaluates nothing.

# The chunks of one document in their order, each the character vector of its
# lines, its `#|` options first. A line that names another chunk (`<<label>>`)
# stands as an empty one.
written_chunks <- function(path) {
  reader <- new.env(parent = parent.env(globalenv()))
  source(file.path("..", "..", "..", "scripts", "report-r-code.R"),
         local = reader)
  rows <- reader$r_code_of(path)
  # The reader adds the expression of an `!expr` option as a row of its own,
  # under the number of the option's line, and gives the spans of the prose.
  rows <- rows[!rows$inline & !duplicated(rows$line), ]
  unname(split(rows$code, rows$chunk))
}

# The parsed code of every chunk of one document.
written_code <- function(path) {
  parse(text = unlist(written_chunks(path)), encoding = "UTF-8",
        keep.source = FALSE)
}
