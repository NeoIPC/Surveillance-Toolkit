# The sum identities of a rehearsal, passed to
# `Rscript scripts/Audit-WithheldRecoveries.R --identities <this file>`.
#
# An identity states an equation a reader can perform on printed figures:
# `total` equals the target figure plus the `components`, so the withheld
# target follows as `total - sum(components)`. Every component must stand
# PRINTED in the datasets handed to the audit: a coordinate a mark covers is
# not printed, and an identity with an unprintable component never fires —
# the reader cannot subtract a blank either. The edition names must be the
# `--edition` names of the run; those below are the ones that
# `Build-ReferenceReport.ps1 -EditionSet` gives its datasets and prints in the
# audit's command. A target names the one figure the sum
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
# the middle of the completed week for gestational age, so the stored 171.5
# covers days 168 to 174, and the multiple of fifty grams in the middle for
# birth weight, so the stored 1000 covers 975 to 1024 g and prints the
# label "975 g - 1024 g" (R/scales.R at the engine pin). The piece holds no
# row for a bin with no infants, and a reader of the figure — and the
# audit — reads the absent bar as zero between the two points at which the
# figure's curve begins and ends. Beyond them the reference's bars leave the
# bins out, and a coordinate there names no figure.
#
# The five published editions are the overall report and the reports of the
# birth-weight classes 500 to 999 g and 1000 to 1499 g and of the
# gestational-age ranges 24 to 27 and 28 to 31 completed weeks. Each division
# covers the overall edition's infants exactly once, but the class or range
# the reports do not publish, the rest, prints no figures of its own: what
# the withholding protects is that a reader cannot work the rest's figures
# out from the published editions. Five kinds of identity are described
# below, each with its number; the example carries identities of kinds 1, 4,
# and 5, and the descriptions of kinds 2 and 3 say why it carries none of
# theirs.
#
# Kind 1, the rest-empty sum, gives the withheld class count as the overall
# count less the other class's, with the check that the overall count less
# both published classes' counts is zero: the equation closes exactly when
# the rest stands empty, and a disagreement refutes the identity it
# disagrees with. The target names the division's smaller class, where a
# small cell is the likelier to be withheld; the check itself is symmetric,
# and a run whose withheld count sits in the other class declares the
# mirrored identity. It is declared for the patients, and, since a report can
# withhold its surgical totals alone (neoipcr's API-DESIGN.md, §13.11.2), for
# the patients operated on and the operations, whose equation closes when
# nobody of the rest was operated on. The number of departments that operate
# is no such sum, since a department can operate in both classes.
#
# Kind 2, the bin across the division: a class edition narrows its dataset
# by one variable yet prints BOTH case-mix figures, so its figure of the
# other variable divides only its own class by that variable: the overall
# edition's bin less the other class's bin of the same bin gives the
# withheld class's bin wherever no infant of the rest falls in that bin, and
# a withheld bin outside that condition leaves the identity refuted, not
# wrong. No identity of this kind is declared below: a class withholds a
# figure so that the patient records which no report prints come from at least
# 3 departments together, and what single bins tell beyond that is accepted
# (neoipcr's API-DESIGN.md, §13.11.2), so that a finding would name no fault.
#
# Kind 3, the class's count from the overall edition's bars: the overall
# edition's figure of one variable sums every infant by that variable, so
# the overall count less the edition's own bars outside a class's range
# gives the class's count. It never closes on the reference editions, whose
# figures print no bar of their ends, so that a component there names no
# figure; it is described for a rehearsal whose datasets hold the bars of
# every bin. The engine bins gestational age at the middle of the completed
# week, and a class of whole completed weeks cuts the day axis at the same
# seven-day steps, so every bar stands wholly inside or wholly outside the
# kept range — no bar holds infants on both sides of an edge. The equation
# closes only under two conditions, numbered here and referred to by number
# wherever this file takes them up:
#   1. Every bar outside the kept range that the overall piece prints
#      stands among the components; bars with no row read as zero, but a
#      bar neither named nor printed would leave the sum too small.
#   2. No infant of the overall edition lacks a recorded gestational age.
#      The figure counts only infants with a recorded age while `n_patients`
#      counts every infant, so the overall total less EVERY bar of the
#      figure, the kept range's bars included, is the number of infants
#      without a recorded age — `n_unrecorded`, the witness of the
#      equation; the equation closes only where that number is zero.
# The audit checks condition 1 only through the read-back against the
# twin, and condition 2 not at all, since nothing printed reaches
# below the bins and the audit performs no sum over the bars inside the
# kept range.
#
# Kind 4, the count that a contributors' statement repeats: beneath each of
# the four tables that the report of a class or range prints, it states how
# many patients contribute to the table, which are all patients of the
# edition with a patient-day. The identity has no component, since nothing
# needs subtracting. An edition that withholds its number of patients
# therefore withholds the patients of these statements too (neoipcr's
# API-DESIGN.md, §13.11.2). It is declared for each class and range, once for
# each table.
#
# Kind 5, the figures of one report that give one another back, for which the
# engine withholds a further row or statement beside the one it has to
# (API-DESIGN.md, §13.11.2). It is declared for each edition in forms 1 to 4,
# and in form 5 for the overall report, which alone prints the operations:
#   1. The days with invasive and with non-invasive ventilation add up to the
#      days with any ventilatory support, so each of the two follows from the
#      other.
#   2. A factor's days stand twice, in the exposure table and as the total
#      days in the table of the patients exposed.
#   3. The patients exposed to a device are the patients whom the
#      contributors' statement of the table of device-associated infections
#      gives for that device. The patients exposed to antibiotics are likewise
#      those whom the statement of the exposure table gives for the share of
#      the Access, the Watch, and the Reserve category.
#   4. The days of therapy of the Access, the Watch, and the Reserve category
#      are the count in the row of the category's share. The other direction
#      is not declared: the shares leave together, also beside a category whose
#      row stands and prints that count.
#   5. The patients operated on and the operations stand twice, in the overview
#      and in the overall row of the table of operations.
# One more sum is not declared: the days of therapy of an AWaRe category
# follow from the other categories' and a share, but the shares stand
# rounded, and the audit recovers a count from counts alone.
#
# No engine test pins the class sums against the overall edition; this
# audit, not the engine, is what checks that the two published classes and
# the unpublished rest partition the overall edition's infants.

audit_identities <- list(
  list(
    name = "bw-rest-empty-n-patients",
    target = list(edition = "500-999-g", table = "n_patients", part = "total",
                  keys = character()),
    total = list(edition = "overall", table = "n_patients", part = "total",
                 keys = character()),
    components = list(
      list(edition = "1000-1499-g", table = "n_patients", part = "total",
           keys = character()))),
  list(
    name = "ga-rest-empty-n-patients",
    target = list(edition = "24-27-weeks", table = "n_patients", part = "total",
                  keys = character()),
    total = list(edition = "overall", table = "n_patients", part = "total",
                 keys = character()),
    components = list(
      list(edition = "28-31-weeks", table = "n_patients", part = "total",
           keys = character()))))
  # Kinds 2 and 3 stand described in the header without instances here, for
  # the reason each description gives.

audit_identities <- c(audit_identities, unlist(
  lapply(list(
    list(name = "bw", target = "500-999-g", other = "1000-1499-g"),
    list(name = "ga", target = "24-27-weeks", other = "28-31-weeks")),
    function(division) {
      lapply(c("n_surgical_patients", "n_surgical_procedures"),
             function(table) {
               count <- function(edition) {
                 list(edition = edition, table = table, part = "total",
                      keys = character())
               }
               list(
                 name = paste(division$name, "rest-empty",
                              gsub("_", "-", table), sep = "-"),
                 target = count(division$target), total = count("overall"),
                 components = list(count(division$other)))
             })
    }), recursive = FALSE))

audit_identities <- c(audit_identities, unlist(
  lapply(c("500-999-g", "1000-1499-g", "24-27-weeks", "28-31-weeks"),
         function(edition) {
    lapply(c("incidence_density_rate_table",
             "dev_ass_incidence_density_rate_table",
             "usage_density_rate_table", "patients_exposed_table"),
           function(table) {
             list(
               name = paste(edition, "contributors", table, sep = "-"),
               target = list(edition = edition, table = "n_patients",
                             part = "total", keys = character()),
               total = list(edition = edition, table = "table_contributors",
                            part = "n_patients",
                            keys = c(table = table, abr = NA, row = NA)),
               components = list())
           })
  }), recursive = FALSE))

audit_identities <- c(audit_identities, unlist(
  lapply(c("overall", "500-999-g", "1000-1499-g", "24-27-weeks", "28-31-weeks"),
         function(edition) {
    days <- function(factor) {
      list(edition = edition, table = "usage_density_rate_table", part = "n",
           keys = c(factor = factor))
    }
    exposed <- function(factor, measure) {
      list(edition = edition, table = "patients_exposed_table", part = "n",
           keys = c(factor = factor, measure = measure))
    }
    contributors <- function(table, row) {
      list(edition = edition, table = "table_contributors",
           part = "n_patients", keys = c(table = table, abr = NA, row = row))
    }
    identity <- function(name, target, total, components = list()) {
      list(name = paste(edition, name, sep = "-"), target = target,
           total = total, components = components)
    }
    factors <- c("cvc", "pvc", "inv", "niv", "ab", "human_milk", "probiotic",
                 "kangaroo_care")
    c(
      list(
        identity("days-inv-from-vs", days("inv"), days("vs"),
                 list(days("niv"))),
        identity("days-niv-from-vs", days("niv"), days("vs"),
                 list(days("inv")))),
      lapply(factors, function(factor) {
        identity(paste("days", factor, sep = "-"), days(factor),
                 exposed(factor, "mean_days"))
      }),
      lapply(factors, function(factor) {
        identity(paste("total-days", factor, sep = "-"),
                 exposed(factor, "mean_days"), days(factor))
      }),
      lapply(c("cvc", "pvc", "inv", "niv"), function(device) {
        identity(
          paste("patients-exposed", device, sep = "-"),
          exposed(device, "patients_exposed"),
          contributors("dev_ass_incidence_density_rate_table", device))
      }),
      lapply(c("access_share", "watch_share", "reserve_share"),
             function(share) {
        identity(
          paste("patients-exposed-ab-from", gsub("_", "-", share), sep = "-"),
          exposed("ab", "patients_exposed"),
          contributors("usage_density_rate_table", share))
      }),
      Map(function(category, share) {
        identity(paste("days", category, "from-share", sep = "-"),
                 days(category), days(share))
      }, c("a", "w", "r"), c("access_share", "watch_share", "reserve_share"),
      USE.NAMES = FALSE))
  }), recursive = FALSE))

audit_identities <- c(audit_identities, unlist(
  lapply(list(
    list(name = "patients", slot = "n_surgical_patients",
         part = "n_patients_operated"),
    list(name = "procedures", slot = "n_surgical_procedures",
         part = "n_operations")),
    function(figure) {
      overview <- list(edition = "overall", table = figure$slot,
                       part = "total", keys = character())
      row <- list(edition = "overall", table = "surgery_rate_table",
                  part = figure$part, keys = c(pro_cat = "overall"))
      list(
        list(name = paste0("overall-surgical-", figure$name),
             target = overview, total = row, components = list()),
        list(name = paste0("overall-operations-", figure$name),
             target = row, total = overview, components = list()))
    }), recursive = FALSE))
