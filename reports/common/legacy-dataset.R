# The stored-dataset rename the reports and the Partner Report's data
# generator share: the three production readers of stored datasets call it
# on the object they deserialize, and test-legacy-dataset-call-sites.R
# keeps each of those call sites calling it.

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
