# What the readers of stored datasets share. First, the rename: both reports
# and the Partner Report's data generator call it on the object they
# deserialize, and test-legacy-dataset-call-sites.R keeps each of those call
# sites calling it. Then, what a join does to the columns of an older dataset.
# Last, the rates over no days at all that such a dataset can hold.

# NEOIPC-PERMANENT(dataset-format): never remove this. A dataset serialized
# before neoipcr renamed its antibiotic table to the -ize spelling carries
# `antibiotic_utilisation_table`, and nothing errors on the old name — the
# field is simply absent under the new one, so the table is dropped as "no
# data" and the metric registry never classifies it. Silently.
#
# This is not a transitional shim and must not be grouped with one. A file on
# disk outlives every deployment of this code, and no one can establish that
# the last dataset predating the rename has been read for the last time — so
# there is no condition that retires this, and deleting it would break reports
# that render correctly today. Both reports' setups and the Partner
# Report's data generator each call this on the object they deserialize,
# before anything looks at that object: the setups on their file
# parameters, the generator on the reference file it joins into a
# benchmark. A reader that skips it loses the renamed half silently — the
# benchmark keeps a table from its own side and lists nothing in
# `not_comparable`.
rename_legacy_antibiotic_table <- function(ds) {
  if (is.null(ds) || is.null(ds$antibiotic_utilisation_table)) return(ds)
  if (is.null(ds$antibiotic_utilization_table))
    ds$antibiotic_utilization_table <- ds$antibiotic_utilisation_table
  ds$antibiotic_utilisation_table <- NULL
  logInfo("Dataset predates the antibiotic-table rename; reading it as ",
          "'antibiotic_utilization_table'.", namespace = "report-common")
  ds
}

# NEOIPC-PERMANENT(dataset-format): never remove this. A dataset of neoipcr
# 0.0.0.9008 or earlier describes the rows of its tables of infectious agents by
# `taxon` and `.ontology_path`, where a later one has `rank` and `node_id`. The
# tables take the type of a row's name from `taxon` and its source from the
# path. `get_benchmark_data()` joins the tables by the later columns, so it
# takes the two for measures and gives them the suffix of their dataset, also
# where a department's dataset stands alone. The tables do not know a column
# `taxon_own`: they would set no name in bold or italics by it, and print it. An
# older dataset outlives every release.
#
# In a table of the older shape, the two get their own names back, each row
# with the value of the first dataset that has the row. A table that has
# `node_id` describes its rows by that, so an older dataset beside it, which
# neoipcr joins with none, leaves nothing to keep.
#
# The versions of these tables down to the species came with the later shape.
# Beside an older department's dataset, the reference alone holds them, and a
# report that took one would say that the department found nothing. Without
# them, it takes the table that holds the department's infections.
restore_legacy_agent_tables <- function(benchmark) {
  for (slot in grep("_ontology_table$", names(benchmark), value = TRUE)) {
    if (!"n_own" %in% names(benchmark[[slot]])) benchmark[[slot]] <- NULL
  }
  for (slot in c("infectious_agent_detection_rate_per_agent_table",
                 "abr_infection_rate_table",
                 "infectious_agent_resistance_rate_table",
                 "organism_resistance_rate_table")) {
    for (column in c("taxon", ".ontology_path")) {
      suffixed <- intersect(paste0(column, c("_own", "_ref")),
                            names(benchmark[[slot]]))
      if (length(suffixed) == 0L) next
      if (!"node_id" %in% names(benchmark[[slot]])) {
        benchmark[[slot]][[column]] <- dplyr::coalesce(
          !!!lapply(suffixed, \(name) as.character(benchmark[[slot]][[name]])))
      }
      benchmark[[slot]][suffixed] <- NULL
    }
  }
  benchmark
}

# NEOIPC-PERMANENT(dataset-format): never remove this. neoipcr 0.0.0.9008 and
# earlier divided by the days of a row without asking whether there are any. So
# an infection without a patient-day, or without a day of its device, which an
# import without the validation keeps, has the rate `Inf` in a dataset that they
# stored, and the quartiles of a reference can take it over. The tables would
# print it by that name. A later release gives such a row no rate, and so does
# this: the count stays, and the rate prints as every other one that does not
# exist. An older dataset outlives every release.
drop_infinite_rates <- function(ds) {
  for (slot in names(ds)) {
    if (!is.data.frame(ds[[slot]])) next
    for (column in names(ds[[slot]])) {
      values <- ds[[slot]][[column]]
      if (!is.numeric(values) || !any(is.infinite(values))) next
      ds[[slot]][[column]][is.infinite(values)] <- NA
    }
  }
  ds
}
