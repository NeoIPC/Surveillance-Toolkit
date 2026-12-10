# The sum identities of a rehearsal, passed to
# `Rscript scripts/Audit-WithheldRecoveries.R --identities <this file>`.
#
# An identity states an equation a reader can perform on printed figures:
# `total` equals the target figure plus the `components`, so the withheld
# target follows as `total - sum(components)`. Every component must stand
# PRINTED in the datasets handed to the audit: a coordinate a mark covers is
# not printed, and an identity with an unprintable component never fires —
# the reader cannot subtract a blank either. The edition names must be the
# `--edition` names of the run. A target names the one figure the sum
# recovers: its `part` names that figure's measure, never the empty part that
# would stand for every measure the coordinate holds.
#
# The divisions of the example's editions (the birth-weight classes 500 to
# 999 g and 1000 to 1499 g with their rest, and the gestational-age ranges 24
# to 27 and 28 to 31 completed weeks with theirs) divide the overall
# edition's infants, each division exactly: the overall figure of a count is
# the two published classes and the rest. A rest prints no figures of its
# own, so a division sum only closes once the audit's inputs print the rest's
# figure too — the overall edition states the number of infants without a
# recorded birth weight, which is one component of the birth-weight
# division's rest. The entries below state their coordinates for the editions
# this example names; a run uses them wherever its `--edition` names match.
# Counts live in the `total` column of their one-row or keyed summary table
# (the infections table keyed by `inf_type`), so a count's coordinate names
# the part `total`. An identity over a case-mix figure states the same
# equation per bin: its `table` is the figure slot, its `part` names the piece
# — `frequency` holds the whole-number counts per bin — and its `keys` name
# the bin row.

audit_identities <- list(
  list(
    name = "bw-division-n-patients",
    target = list(table = "n_patients", part = "total", keys = character()),
    total = list(edition = "overall", table = "n_patients", part = "total",
                 keys = character()),
    components = list(
      list(edition = "bw1000-1499", table = "n_patients", part = "total",
           keys = character()),
      list(edition = "bw-rest", table = "n_patients", part = "total",
           keys = character()))),
  list(
    name = "bw-division-n-infections-by-type",
    target = list(table = "n_infections", part = "total",
                  keys = c(inf_type = "bsi")),
    total = list(edition = "overall", table = "n_infections", part = "total",
                 keys = c(inf_type = "bsi")),
    components = list(
      list(edition = "bw1000-1499", table = "n_infections", part = "total",
           keys = c(inf_type = "bsi")),
      list(edition = "bw-rest", table = "n_infections", part = "total",
           keys = c(inf_type = "bsi")))),
  list(
    name = "ga-division-n-patients",
    target = list(table = "n_patients", part = "total", keys = character()),
    total = list(edition = "overall", table = "n_patients", part = "total",
                 keys = character()),
    components = list(
      list(edition = "ga28-31", table = "n_patients", part = "total",
           keys = character()),
      list(edition = "ga-rest", table = "n_patients", part = "total",
           keys = character()))),
  list(
    name = "ga-division-n-infections-by-type",
    target = list(table = "n_infections", part = "total",
                  keys = c(inf_type = "bsi")),
    total = list(edition = "overall", table = "n_infections", part = "total",
                 keys = c(inf_type = "bsi")),
    components = list(
      list(edition = "ga28-31", table = "n_infections", part = "total",
           keys = c(inf_type = "bsi")),
      list(edition = "ga-rest", table = "n_infections", part = "total",
           keys = c(inf_type = "bsi")))))
