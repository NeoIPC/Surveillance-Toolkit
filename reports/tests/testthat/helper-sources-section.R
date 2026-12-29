# What the tests of the closing section "Sources and Attributions" read off a
# whole knitted report, and the parameters that take its tables out: shared by
# test-sources-section-render.R and test-sources-section-render-partner.R.

# The id of each source by the name that its entry has. A function, since
# testthat sources the helpers by name and `report_path()` stands in another one.
source_ids <- function() {
  sources <- yaml::read_yaml(report_path("common", "_sources.yaml"))$sources
  ids <- vapply(sources, \(s) s$id, character(1))
  names(ids) <- vapply(sources, \(s) s$name, character(1))
  c(ids, "NeoIPC list of infectious agents" = "neoipc_list")
}

# The sources that the section of a knitted report names, in their order, each
# with the tables that it says use the source, without "tbl-". The title page is
# no table, so its source has none.
section_places <- function(report) {
  expect_null(report$message)
  lines <- unlist(strsplit(paste(report$text, collapse = "\n"), "\n",
                           fixed = TRUE))
  start <- which(trimws(lines) == "## Sources and Attributions")
  if (length(start) == 0L) return(NULL)
  lines <- lines[seq(start, length(lines))]
  entries <- grep("^[*] \\[", lines)
  names <- sub(", release [^],]+$", "",
               sub("^[*] \\[([^]]*)\\].*$", "\\1", lines[entries]))
  tables <- regmatches(lines[entries + 1L],
                       gregexpr("(?<=@tbl-)[a-z0-9-]+", lines[entries + 1L],
                                perl = TRUE))
  stats::setNames(tables, unname(source_ids()[names]))
}
cover_note <- paste0("Third-party content is reproduced under its own terms, ",
                     "listed under Sources and Attributions.")
has_cover_note <- function(report) {
  grepl(cover_note, collapse_ws(report$text), fixed = TRUE)
}
none <- character(0)

groups_tables <- c("agent-per-infection-rate", "abr-infection-rate",
                   "organism-resistance-rate")
antibiotic_places <- list(
  aware = c("risk-density-rates", "antibiotic-utilization"),
  atc = "antibiotic-utilization")
other_places <- list(ichi = "surgical-procedure-rates", world_bank = none)
kinds_place <- list(nhsn = "incidence-density-rates")
groups_place <- function(tables = groups_tables) {
  list(neoipc_list = tables, ecdc = tables)
}
bacteria_place <- function(tables = "infectious-agent-species") {
  list(lpsn = tables, lorn = tables)
}

# The parameters that take all tables of infectious agents, and those of the
# antibiotics, out of either report.
no_agents <- list(
  includeAgentPerInfectionRateTable = FALSE,
  includeInfectiousAgentSpeciesTable = FALSE,
  includeResistantPathogenInfectionRateTable = FALSE,
  includeOrganismResistanceRateTable = FALSE)
no_antibiotics <- list(
  includeRiskDensityRateTable = FALSE,
  includeAntibioticUtilisationTable = FALSE)
no_incidence <- list(includeIncidenceDensityTable = FALSE)
no_surgery <- list(includeSurgicalProcedureRateTable = FALSE)

# The countries of one side of a dataset without the column of their World Bank
# class, as a dataset stored without the income classes holds them.
strip_wb_class <- function(dataset, sides = c("own", "ref")) {
  strip <- function(metadata) {
    if (!is.null(metadata$countries))
      metadata$countries <- metadata$countries[, "name", drop = FALSE]
    metadata
  }
  if (!is.null(dataset$metadata$countries)) {
    dataset$metadata <- strip(dataset$metadata)
  }
  for (side in intersect(sides, names(dataset$metadata))) {
    dataset$metadata[[side]] <- strip(dataset$metadata[[side]])
  }
  dataset
}
