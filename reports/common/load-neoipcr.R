# Load neoipcr for a render. The variable NEOIPCR_DEV_PATH is the one lever to a source
# checkout: the reporting image's service sets it for its R processes in workspace mode, a
# workspace render must set it on purpose, and a standalone checkout leaves it unset and loads the
# installed package. A value naming a folder that holds no neoipcr stops the render rather than
# going on with the installed package: the builders start the generator in the caller's folder
# and Quarto in the report's, so a relative path that fits one step need not fit the other, and a
# build that fell back midway would calculate with a checkout and render with the installed
# package. Callers pass no path — a committed default reaching a sibling repository would decide
# the branch by where a checkout happens to sit, and the Pester gate
# scripts/modules/NeoIPC-Tools/Tests/ReportNeoipcrSourcePaths.Tests.ps1 holds that rule over the
# reports' sources.
load_neoipcr <- function() {
  dev_path <- Sys.getenv("NEOIPCR_DEV_PATH", unset = "")
  # The reports never attach neoipcr: every call the reports make is qualified `neoipcr::`, so
  # the package needs only to be loaded, not put on the search path. Loaded but not attached, a
  # call that omits `neoipcr::` finds no function on the search path at render time — not even
  # one R would reach by skipping a non-function binding of the same name — so it halts the
  # render instead of silently running the package. This is the render's own guard; the static
  # checker of the same rule (scripts/Test-ReportNeoipcrCallSurface.ps1) is exercised on fixtures in
  # the NeoIPC-Tools test suite, and run over the reports in the tree by hand.
  if (nzchar(dev_path)) {
    description <- file.path(dev_path, "DESCRIPTION")
    if (!file.exists(description)) {
      stop(sprintf(
        paste0('NEOIPCR_DEV_PATH is "%s", which names no package: no DESCRIPTION there ',
               '(read from "%s"). Set it to a neoipcr checkout, or unset it to load the ',
               'installed package.'),
        dev_path, getwd()), call. = FALSE)
    }
    # The DESCRIPTION is read with R's own parser, and a checkout of another package is refused
    # by its Package field: the folder exists and holds a DESCRIPTION, so only that field tells
    # this path from a neoipcr checkout.
    # unname: a one-row read.dcf subset keeps its column as an element name, so the raw value
    # would be c(Package = "neoipcr") and never identical to the bare "neoipcr". NA to "": a
    # DESCRIPTION without the field reads as NA_character_ and nzchar(NA) is TRUE, which would
    # put "Package: NA" in the refusal of a package that declares nothing. read.dcf trims the
    # spaces around the value, so `Package:neoipcr` reads identical too.
    parsed <- tryCatch(unname(read.dcf(description, fields = "Package")[1, "Package"]),
      error = function(e) e)
    if (inherits(parsed, "error")) {
      # A DESCRIPTION the parser cannot read is named as unreadable, not as declaring nothing:
      # a syntax error in a real checkout would otherwise send its developer looking for a
      # Package field the file does have.
      stop(sprintf(
        paste0('NEOIPCR_DEV_PATH is "%s", whose DESCRIPTION cannot be read: %s ',
               '(read from "%s"). Point it at a readable neoipcr checkout, or unset it to ',
               'load the installed package.'),
        dev_path, conditionMessage(parsed), getwd()), call. = FALSE)
    }
    declared <- if (is.na(parsed)) "" else parsed
    if (!identical(declared, "neoipcr")) {
      stop(sprintf(
        paste0('NEOIPCR_DEV_PATH is "%s", whose DESCRIPTION declares Package: %s, not ',
               'neoipcr (read from "%s"). Point it at a neoipcr checkout, or unset it to ',
               'load the installed package.'),
        dev_path, if (nzchar(declared)) declared else "<none>", getwd()),
        call. = FALSE)
    }
    resolved <- normalizePath(dev_path, mustWork = FALSE)
    # Announced before the load: the folder is known here, and a failing load_all never names it.
    cat(sprintf("Loading neoipcr from source: %s\n", resolved), file = stderr())
    if (!requireNamespace("pkgload", quietly = TRUE)) {
      # A render installs nothing: the developer decides when and where a package goes. Base R's
      # stop(), since a machine that lacks pkgload may lack rlang as well.
      stop(paste0(
        "Loading neoipcr from local source needs pkgload, but it is not installed. ",
        'Install it with install.packages("pkgload"), or unset NEOIPCR_DEV_PATH to ',
        "load the installed package."),
        call. = FALSE)
    }
    # pkgload::load_all is where `attach` is defined (devtools wraps this and forwards it).
    # attach = FALSE loads the namespace and registers it for `neoipcr::` without putting
    # neoipcr on the search path. attach_testthat = FALSE is needed too: pkgload 1.5.3's load_all
    # attaches testthat when the package uses the testthat harness and testthat is installed (its
    # attach_testthat defaults to uses_testthat(), which needs both, and is TRUE for neoipcr with
    # testthat present), which loadNamespace below never does, and a testthat on
    # the search path is the bare name the render relies on staying clear of. What still differs from
    # loadNamespace below: load_all builds the namespace from the source tree, where loadNamespace loads
    # the installed one, and load_all still puts the pkgload compatibility shims (`devtools_shims`) on
    # the search path even with both flags set, where loadNamespace attaches nothing. Neither leaves
    # neoipcr itself on the search path.
    pkgload::load_all(resolved, attach = FALSE, attach_testthat = FALSE)
  } else {
    ns <- tryCatch(loadNamespace("neoipcr"), error = function(e) e)
    if (inherits(ns, "error")) {
      stop(sprintf(
        paste0("The installed neoipcr could not be loaded (%s). Install the package, or ",
               "set NEOIPCR_DEV_PATH to a neoipcr checkout."),
        conditionMessage(ns)), call. = FALSE)
    }
    # The load says what it brought, as the source branch names its folder: which version, from
    # which library. Every report line the builders classify goes to the build log at normal
    # verbosity when it starts this way (Test-NeoIPCRenderAnnouncement).
    cat(sprintf("Loading neoipcr %s from %s\n",
      utils::packageVersion("neoipcr"),
      dirname(system.file(package = "neoipcr"))), file = stderr())
    # loadNamespace loads neoipcr and registers it for `neoipcr::` without attaching it to the
    # search path, matching the source branch. It returns the namespace visibly, where the source
    # branch's load_all(attach = FALSE) returns invisibly; a bare `load_neoipcr()` at a chunk's top
    # level would then typeset the namespace, so this branch returns the value invisibly too.
    invisible(ns)
  }
}
