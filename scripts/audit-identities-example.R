# Example identities for the audit of the withheld figures, which checks
# whether withheld figures follow from printed ones:
#
#   Rscript --vanilla scripts/Audit-WithheldRecoveries.R \
#     --edition <name>=<published.json>,<twin.json> --identities <this file>
#
# `Build-ReferenceReport.ps1 -EditionSet` with `-UnwithheldTwinDir` prints the
# whole command for its datasets.
#
# The file assigns `audit_identities`, a list with an entry for each identity:
#   name        The name under which the findings give it, which no other has.
#   target      The one figure that the entry stands for.
#   total       The printed figure that the audit starts from.
#   components  The printed figures that it takes off the total, as a list that
#               can be empty.
# The audit compares the result with what the unwithheld twin holds at the
# target. Where the total or a component is not printed, there is no result,
# except that a bin without a bar can count as 0 (`audit_absent_bar_is_zero()`
# in reports/common/audit-withheld.R).
#
# Each of these figures is a list of four:
#   edition  The name that the figure's dataset has in `--edition`. Those below
#            are the names that the build gives.
#   table    The slot of the dataset.
#   part     The column that holds the figure: `total` for a count of the
#            overview, but `n` for one that the dataset holds as a single
#            number, such as `n_departments`; and `frequency` for a bin of a
#            case-mix figure.
#   keys     A named character vector of the key columns that locate the row,
#            and `character()` for a slot without any. A bin is named by the
#            value that the dataset stores for it, its centre, such as 171.5
#            for the week of the days 168 to 174 and 1000 for 975 to 1024 g.
#
# To add an identity, append its entry to the list. The audit refuses an entry
# that names no figure or several, and warns of one whose target is no withheld
# figure of the run.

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
