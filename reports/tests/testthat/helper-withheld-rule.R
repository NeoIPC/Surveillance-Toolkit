# The coverage rule both the toolkit's matcher and neoipcr's own answer one
# shared table of cases: a mark answers the query when it names no part the
# query does not and constrains no key the query leaves open
# (R/calc-api.R:3032-3040 of the commit named in
# reports/tests/fixtures/neoipcr-commit). The
# oracle test `test-withheld-engine-oracle.R` asserts these cases against the
# engine's internal `withheld_is_withheld()` itself, run through a pinned
# install of that commit; this file asserts them against the reports' own
# `withheld_is_withheld()`. One table, so the two sides cannot drift quietly.
withheld_rule_cases <- function() {
  list(
    list(label = "an empty index answers nothing",
         marks = list(),
         table = "incidence_density_rate_table", part = "",
         keys = c(inf = "bsi"), expect = FALSE),
    list(label = "a whole-table mark answers any part of any row",
         marks = list(list(table = "incidence_density_rate_table")),
         table = "incidence_density_rate_table", part = "n",
         keys = c(inf = "bsi", department_key = "DEP_3"), expect = TRUE),
    list(label = "a whole-table mark reaches no other table",
         marks = list(list(table = "incidence_density_rate_table")),
         table = "device_associated_rate_table", part = "",
         keys = character(), expect = FALSE),
    list(label = "a whole-row mark answers every part of its row",
         marks = list(list(table = "incidence_density_rate_table",
                           keys = c(inf = "bsi"))),
         table = "incidence_density_rate_table", part = "rate",
         keys = c(inf = "bsi"), expect = TRUE),
    list(label = "a whole-row mark reaches no other row",
         marks = list(list(table = "incidence_density_rate_table",
                           keys = c(inf = "bsi"))),
         table = "incidence_density_rate_table", part = "",
         keys = c(inf = "hap"), expect = FALSE),
    list(label = "a part mark answers only its part",
         marks = list(list(table = "incidence_density_rate_table",
                           part = "n", keys = c(inf = "bsi"))),
         table = "incidence_density_rate_table", part = "rate",
         keys = c(inf = "bsi"), expect = FALSE),
    list(label = "a part mark answers its part in its row",
         marks = list(list(table = "incidence_density_rate_table",
                           part = "n", keys = c(inf = "bsi"))),
         table = "incidence_density_rate_table", part = "n",
         keys = c(inf = "bsi"), expect = TRUE),
    list(label = "a subset-key mark answers a fuller key of the row",
         marks = list(list(table = "incidence_density_rate_table",
                           keys = c(inf = "bsi"))),
         table = "incidence_density_rate_table", part = "",
         keys = c(inf = "bsi", department_key = "DEP_3"), expect = TRUE),
    list(label = "a fuller-key mark answers no keyless query",
         marks = list(list(table = "incidence_density_rate_table",
                           keys = c(inf = "bsi", department_key = "DEP_3"))),
         table = "incidence_density_rate_table", part = "",
         keys = c(inf = "bsi"), expect = FALSE),
    list(label = "a keyless part mark answers its keyless query",
         marks = list(list(table = "n_patients", part = "total")),
         table = "n_patients", part = "total",
         keys = character(), expect = TRUE),
    list(label = "a keyless part mark answers a keyed query of its part",
         marks = list(list(table = "incidence_density_rate_table",
                           part = "n")),
         table = "incidence_density_rate_table", part = "n",
         keys = c(inf = "bsi"), expect = TRUE),
    list(label = "a keyless part mark answers no other part",
         marks = list(list(table = "n_patients", part = "total")),
         table = "n_patients", part = "severe_infection",
         keys = character(), expect = FALSE),
    list(label = "key order names the same cell",
         marks = list(list(table = "incidence_density_rate_table",
                           keys = c(inf = "bsi", department_key = "DEP_3"))),
         table = "incidence_density_rate_table", part = "",
         keys = c(department_key = "DEP_3", inf = "bsi"), expect = TRUE),
    list(label = "a mark on an unrecorded value answers its query",
         marks = list(list(table = "incidence_density_rate_table",
                           keys = c(inf = NA_character_))),
         table = "incidence_density_rate_table", part = "",
         keys = c(inf = NA_character_), expect = TRUE),
    list(label = "a mark on an unrecorded value answers no literal NA string",
         marks = list(list(table = "incidence_density_rate_table",
                           keys = c(inf = NA_character_))),
         table = "incidence_density_rate_table", part = "",
         keys = c(inf = "NA"), expect = FALSE),
    list(label = "a mark on the literal NA string answers no missing key",
         marks = list(list(table = "incidence_density_rate_table",
                           keys = c(inf = "NA"))),
         table = "incidence_density_rate_table", part = "",
         keys = c(inf = NA_character_), expect = FALSE),
    list(label = "a cell of two key columns answers a query on both",
         marks = list(list(table = "antibiotic_utilization_table",
                           keys = c(aware = "access",
                                    atc5_group = "J01CR"))),
         table = "antibiotic_utilization_table", part = "",
         keys = c(aware = "access", atc5_group = "J01CR"), expect = TRUE),
    list(label = "a cell of two key columns answers no single-key query",
         marks = list(list(table = "antibiotic_utilization_table",
                           keys = c(aware = "access",
                                    atc5_group = "J01CR"))),
         table = "antibiotic_utilization_table", part = "",
         keys = c(aware = "access"), expect = FALSE),
    list(label = "a second cell under a whole-row mark stands under it",
         marks = list(list(table = "incidence_density_rate_table",
                           keys = c(inf = "bsi")),
                      list(table = "incidence_density_rate_table",
                           part = "rate", keys = c(inf = "bsi"))),
         table = "incidence_density_rate_table", part = "rate",
         keys = c(inf = "bsi"), expect = TRUE),
    list(label = "a restored row with a missing part answers nothing",
         index = data.frame(
           cell = 1L, table = "n_patients", part = NA_character_,
           key_column = NA_character_, key_value = NA_character_,
           stringsAsFactors = FALSE),
         table = "n_patients", part = "total", keys = character(),
         expect = FALSE),
    list(label = "a restored row with a missing table answers nothing",
         index = data.frame(
           cell = 1L, table = NA_character_, part = "",
           key_column = NA_character_, key_value = NA_character_,
           stringsAsFactors = FALSE),
         table = "n_patients", part = "total", keys = character(),
         expect = FALSE),
    list(label = "a query without a table name answers nothing",
         marks = list(list(table = "n_patients", part = "total")),
         table = NA_character_, part = "total", keys = character(),
         expect = FALSE))
}

# Marks in the shape the engine records (helper-withheld-fixtures.R): the
# case's `marks` list, or its `index` where the case restores a malformed
# index directly.
withheld_rule_case_index <- function(case) {
  if (!is.null(case$index)) return(case$index)
  index <- withheld_mark_cells_empty_index()
  for (mark in case$marks) {
    index <- withheld_mark_cells(index, mark$table,
                                 part = if (is.null(mark$part)) "" else mark$part,
                                 keys = if (is.null(mark$keys)) character() else mark$keys)
  }
  index
}
