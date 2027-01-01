# Sources the reports' shared helper files so the tests exercise the same
# code the renders do. Besides the functions they hold, sourcing hands over
# the landscape fences of `infectious-agent-rows.R`, which the report files'
# own guarded chunks `cat()`. `logging.R` itself stays out —
# its `logger` setup is render machinery — so the tests carry a quiet
# `logDebug` under the name the render
# provides, and a helper that logs more than that would fail here unseen.

report_common <- "../../common"
if (!dir.exists(report_common)) {
  # testthat sources helpers from the test directory's working directory;
  # running the suite from the repository root is the documented way.
  report_common <- "reports/common"
}

# Writes fixture files with LF regardless of platform: R's writeLines ends each line with the native
# newline, which is CRLF on Windows. The reader strips the newline with readLines, so a CRLF fixture
# would not change what it parses, and these fixtures stand under tempfile(), outside the working tree a
# hygiene scan reads; the reason is the repository's own rule that any code writing a text file pins LF
# on every platform, which this helper obeys whatever the fixture's destination. `x` is the lines,
# `path` the file, mirroring writeLines(x, path).
write_lf <- function(x, path) {
  con <- file(path, open = "wb")
  on.exit(close(con))
  writeBin(charToRaw(paste0(paste(x, collapse = "\n"), "\n")), con)
}

logDebug <- function(...) invisible(NULL)

# The suite runs at WARN. The INFO lines the sourced files log narrate a
# render to whoever watches it; a test run watches its expectations. A test
# that wants to see an INFO line sets the level itself. Where this line sits
# is part of the mechanism: a package registers a logger namespace of its
# own when it loads, and neoipcr pins it then to NEOIPC_LOG_LEVEL where that
# variable speaks and otherwise to the level the root has at that moment;
# the suite lets the variable stand silent, so this line silences the
# engine's lines only because the helpers run before any test loads neoipcr
# — set after that load, the engine's INFO lines would stand. The reports'
# own namespaces register nowhere in the suite, so they answer this root
# level at every log call.
logger::log_threshold(logger::WARN)

source(file.path(report_common, "parse-args.R"), local = TRUE)
source(file.path(report_common, "infectious-agent-rows.R"), local = TRUE)
source(file.path(report_common, "interval-flags.R"), local = TRUE)
source(file.path(report_common, "helpers.R"), local = TRUE)
source(file.path(report_common, "withheld.R"), local = TRUE)
source(file.path(report_common, "..", "Partner-Report", "metric-states.R"),
     local = TRUE)
source(file.path(report_common, "antibiotic-table-shape.R"), local = TRUE)
