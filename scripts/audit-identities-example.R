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
# recovers: its edition above all, since a sum over one edition's printed
# figures recovers that edition's withheld figure and no other edition's; its
# `part` names that figure's measure, never the empty part that would stand
# for every measure the coordinate holds. Counts live in the `total` column
# of their one-row or keyed summary table (the infections table keyed by
# `inf_type`), so a count's coordinate names the part `total`. An identity
# reads one printed total less its printed components: a recovery that would
# ADD printed figures — a withheld overall count worked from the two
# published classes' printed counts, or one drawn from two divisions
# combined — cannot be declared in this form. A bin of a
# case-mix figure's frequency piece is named by the part `frequency` and a
# key on the piece's axis column, whose value is the bin's stored value —
# the centre the engine's binning rounds to, not the edge its label shows:
# the nearest multiple of seven days for gestational age, so the stored 168
# covers days 165 to 171, and the multiple of fifty grams in the middle for
# birth weight, so the stored 1000 covers 975 to 1024 g and prints the
# label "975 g - 1024 g" (R/scales.R at the engine pin). The piece holds no
# row for a bin with no infants, and a reader of the figure — and the
# audit — reads the absent bar as zero.
#
# The five published editions are the overall report and the reports of the
# birth-weight classes 500 to 999 g and 1000 to 1499 g and of the
# gestational-age ranges 24 to 27 and 28 to 31 completed weeks. Each division
# covers the overall edition's infants exactly once, but the class or range
# the reports do not publish, the rest, prints no figures of its own: what
# the withholding protects is that a reader cannot work the rest's figures
# out from the published editions. Three kinds of identity are known to
# close on these editions, numbered in their own descriptions below; the
# example carries the two identities of kind 1, the only kind these
# datasets give the audit, for the reason kind 2's description gives.
#
# Kind 1, the rest-empty sum, gives the withheld class count as the overall
# count less the other class's, with the check that the overall count less
# both published classes' counts is zero: the equation closes exactly when
# the rest stands empty, and a disagreement refutes the identity it
# disagrees with. The target names the division's smaller class, where a
# small cell is the likelier to be withheld; the check itself is symmetric,
# and a run whose withheld count sits in the other class declares the
# mirrored identity.
#
# Kind 2, the bin across the division: a class edition narrows its dataset
# by one variable yet prints BOTH case-mix figures, so its figure of the
# other variable divides only its own class by that variable: the overall
# edition's bin less the other class's bin of the same bin gives the
# withheld class's bin wherever no infant of the rest falls in that bin, and
# a withheld bin outside that condition leaves the identity refuted, not
# wrong. No identity of this kind is declared below: densities are not
# additive, and the engine's reference figures are decided to print a
# density curve, not counts per bin. The commit
# `reports/tests/fixtures/neoipcr-commit` currently names predates that
# removal, so the datasets it builds still carry the per-bin frequency
# piece, and a rehearsal of such a dataset can declare this kind.
#
# Kind 3, the class's count from the overall edition's bars: the overall
# edition's figure of one variable sums every infant by that variable, so
# the overall count less the edition's own bars outside a class's range
# gives the class's count. Like kind 2 it is beyond the reference editions,
# whose figures print no bars to subtract; it is described for a rehearsal
# whose datasets still carry them. The engine bins gestational age to the
# nearest multiple of seven days while the class cuts the days at whole
# weeks, so the bars on either edge of the range hold infants on both sides
# of the edge. The equation closes only under three conditions, numbered
# here and referred to by number wherever this file takes them up:
#   1. No infant's age crosses an edge — for weeks 24 to 27, the edition
#      holds no infant of 165 to 167 days (inside the kept bar at 168,
#      outside the class) and none of 193 to 195 days (outside the kept
#      bars, inside the class), which holds in particular when every day
#      count is a multiple of seven.
#   2. Every bar outside the kept range that the overall piece prints
#      stands among the components; bars with no row read as zero, but a
#      bar neither named nor printed would leave the sum too small.
#   3. No infant of the overall edition lacks a recorded gestational age.
#      The figure counts only infants with a recorded age while `n_patients`
#      counts every infant, so the overall total less EVERY bar of the
#      figure, the kept range's bars included, is the number of infants
#      without a recorded age — `n_unrecorded`, the witness of the
#      equation; the equation closes only where that number is zero.
# The audit checks condition 2 only through the read-back against the
# twin, and conditions 1 and 3 not at all, since nothing printed reaches
# below the bins and the audit performs no sum over the bars inside the
# kept range.
#
# No engine test pins the class sums against the overall edition; this
# audit, not the engine, is what checks that the two published classes and
# the unpublished rest partition the overall edition's infants.

audit_identities <- list(
  list(
    name = "bw-rest-empty-n-patients",
    target = list(edition = "bw500-999", table = "n_patients", part = "total",
                  keys = character()),
    total = list(edition = "overall", table = "n_patients", part = "total",
                 keys = character()),
    components = list(
      list(edition = "bw1000-1499", table = "n_patients", part = "total",
           keys = character()))),
  list(
    name = "ga-rest-empty-n-patients",
    target = list(edition = "ga24-27", table = "n_patients", part = "total",
                  keys = character()),
    total = list(edition = "overall", table = "n_patients", part = "total",
                 keys = character()),
    components = list(
      list(edition = "ga28-31", table = "n_patients", part = "total",
           keys = character()))))
  # Kinds 2 and 3 stand described in the header without instances here, for
  # the reason each description gives.
