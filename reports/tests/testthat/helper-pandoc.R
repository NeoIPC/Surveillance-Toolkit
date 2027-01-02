# Pandoc for the tests that read what it makes of a report's text. It comes from
# `NEOIPC_PANDOC`, the `pandoc` on the path, or the one a Quarto installation
# bundles; a run without it fails rather than skips, since a skipped file is
# green.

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
    "point NEOIPC_PANDOC at the binary. A check that reads what Pandoc makes",
    "of a text does not skip without it."),
    class = "neoipc_pandoc_missing")
}

# A file of Markdown as Pandoc writes it in the format `to`: the path of the
# result. `options` are further arguments, each a word of its own.
pandoc_convert <- function(file, to, options = character(0)) {
  out <- tempfile(fileext = paste0(".", to))
  args <- c("-r", "markdown", "-t", to, options, "-o", out, file)
  # The run answers through the system2 status, and the reader refuses a
  # missing or empty answer, so a pandoc that fails on one file cannot pass
  # silently.
  status <- suppressWarnings(system2(
    pandoc_exec(), shQuote(args), stdout = FALSE, stderr = FALSE))
  if (!identical(as.integer(status), 0L))
    rlang::abort(sprintf("pandoc failed on %s with status %d", file, status))
  out
}
