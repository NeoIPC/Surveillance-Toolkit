# Fixtures in the shape neoipcr's infectious-agent engine returns, as
# API-DESIGN.md §13.8 and the getters' documentation give it: `level`, `rank`,
# `node_id`, `parent_id`, `group`, the measures, and `n_total_only` on a Total
# row; `abr` before them in the two resistance tables. They hold no surveillance
# data, only row structure, and they keep the engine's key formats: a node's
# `<ConceptSource>|<ConceptId>`, an ICTV virus's `ICTV|<IctvId>`, a reporting
# group's kebab-case key, a summary row's `<attribute>|<value>`, and a residual
# row's `<node_id>~n.o.s.`. Each fixture is a tibble in that shape.

# The table of the infectious agents detected, over the reporting groups: a
# Total, the summary block above the tree, the tree with a group nested in its
# top-level node, and `n_total_only` on the Total alone.
fixture_agent_per_infection_groups <- function() {
  tibble::tribble(
    ~level, ~rank, ~node_id, ~parent_id, ~group,
    0L, NA_character_, NA_character_, NA_character_, "Total",
    1L, NA_character_, "gram_reaction|positive", NA_character_, "Gram-positive",
    1L, NA_character_, "bacteria", NA_character_, "Bacteria",
    2L, NA_character_, "gram-positive-cocci", "bacteria", "Gram-positive cocci",
    2L, NA_character_, "enterobacterales", "bacteria", "Enterobacterales",
    1L, NA_character_, "fungi", NA_character_, "Fungi",
    2L, NA_character_, "yeasts", "fungi", "Yeasts",
  ) |>
    dplyr::mutate(
      n = c(12L, 6L, 11L, 5L, 4L, 1L, 1L),
      total = c(8L, 6L, 8L, 6L, 4L, 1L, 1L),
      pooled = c(150, 100, 137.5, 83.3, 100, 100, 100),
      ci_lower = c(77.2, 41.5, 69.6, 35.8, 30.0, 2.5, 2.5),
      ci_upper = c(250.4, 193.3, 227.2, 161.9, 100.0, 97.5, 97.5),
      q1 = c(100, 80, 100, 50, 50, NA_real_, NA_real_),
      q2 = c(120, 100, 110, 60, 75, NA_real_, NA_real_),
      q3 = c(140, 130, 130, 90, 90, NA_real_, NA_real_),
      quartile_departments = c(6L, 6L, 6L, 6L, 5L, 0L, 0L),
      n_total_only = c(1L, NA_integer_, NA_integer_, NA_integer_,
                       NA_integer_, NA_integer_, NA_integer_))
}

# The same groups table with the infection-type columns the engine's
# reference join carries beside the pooled share: the department's share of
# each type's confirmed infections, `NA` on the rows no type reaches.
fixture_agent_per_infection_typed <- function() {
  fixture_agent_per_infection_groups() |>
    dplyr::mutate(
      pooled_bsi = c(200, 100, 150, 100, 100, NA_real_, NA_real_),
      pooled_hap = c(100, 50, 100, 50, 60, NA_real_, NA_real_),
      pooled_nec = c(0, 0, 0, 0, 0, NA_real_, NA_real_),
      pooled_ssi = c(75, 60, 80, 50, 50, NA_real_, NA_real_),
      # The engine always returns the order-statistic interval beside each
      # quartile (`API-DESIGN.md` §13.8); the two rows with no quartile
      # (`quartile_departments` 0) carry none, so their bounds stand NA and
      # the table leaves the cell bare.
      q1_ci_lower = c(80, 62, 82, 32, 33, NA_real_, NA_real_),
      q1_ci_upper = c(98, 94, 99, 66, 68, NA_real_, NA_real_),
      q2_ci_lower = c(104, 84, 96, 42, 55, NA_real_, NA_real_),
      q2_ci_upper = c(132, 114, 122, 78, 92, NA_real_, NA_real_),
      q3_ci_lower = c(122, 112, 114, 70, 72, NA_real_, NA_real_),
      q3_ci_upper = c(155, 146, 144, 105, 108, NA_real_, NA_real_),
      # Beside each type's share the engine returns its exact interval, whose
      # limits never open; the two rows the type does not reach stand NA.
      ci_lower_bsi = c(150, 62, 108, 60, 62, NA_real_, NA_real_),
      ci_upper_bsi = c(255, 148, 200, 145, 148, NA_real_, NA_real_),
      ci_lower_hap = c(62, 22, 65, 22, 28, NA_real_, NA_real_),
      ci_upper_hap = c(148, 92, 145, 92, 105, NA_real_, NA_real_),
      ci_lower_nec = c(0, 0, 0, 0, 0, NA_real_, NA_real_),
      ci_upper_nec = c(34, 30, 25, 30, 40, NA_real_, NA_real_),
      ci_lower_ssi = c(42, 30, 50, 25, 26, NA_real_, NA_real_),
      ci_upper_ssi = c(95, 85, 98, 78, 76, NA_real_, NA_real_))
}

# The per-agent table as the Partner Report's join hands it over when the
# benchmark join was refused: the department's own measures and infection-
# type shares, no reference columns left, and the rows the table prints on.
fixture_agent_per_infection_typed_own <- function() {
  tibble::tribble(
    ~level, ~rank, ~node_id, ~parent_id, ~group,
    0L, NA_character_, NA_character_, NA_character_, "Total",
    1L, NA_character_, "bacteria", NA_character_, "Bacteria",
    2L, NA_character_, "enterobacterales", "bacteria",
    "Enterobacterales") |>
    dplyr::mutate(
      n_own = c(8L, 6L, 3L),
      total_own = c(50L, 40L, 18L),
      n_total_only_own = c(1L, NA_integer_, NA_integer_),
      pooled_own = c(20.0, 24.0, 15.0),
      ci_lower_own = c(10.2, 12.0, 5.1),
      ci_upper_own = c(37.8, 45.1, 42.9),
      pooled_bsi_own = c(30.0, 40.0, 20.0),
      pooled_hap_own = c(10.0, 12.0, 8.0),
      pooled_nec_own = c(0.0, 0.0, 0.0),
      pooled_ssi_own = c(15.0, 18.0, 12.0))
}

# The same table over the full ontology: the domain row, an LPSN genus, the
# ontology's own group under it, a species, the residual rows of the genus
# and of that group — a group within the genus, not above it — a virus
# keyed by its ICTV identifier, and the ontology's Viruses top as the
# released list holds it: a tree top with no parent and no rank.
fixture_agent_per_infection_ontology <- function() {
  tibble::tribble(
    ~level, ~rank, ~node_id, ~parent_id, ~group,
    0L, NA_character_, NA_character_, NA_character_, "Total",
    1L, "Domain", "NeoIPC|1", NA_character_, "Bacteria",
    2L, "Genus", "LPSN|genus/staphylococcus", "NeoIPC|1", "Staphylococcus",
    3L, "Group", "NeoIPC|63", "LPSN|genus/staphylococcus",
    "Coagulase-negative staphylococci",
    3L, "Species", "LPSN|species/staphylococcus-epidermidis",
    "NeoIPC|63", "Staphylococcus epidermidis",
    3L, NA_character_, "LPSN|genus/staphylococcus~n.o.s.",
    "LPSN|genus/staphylococcus", "Staphylococcus n.o.s.",
    4L, NA_character_, "NeoIPC|63~n.o.s.", "NeoIPC|63",
    "Coagulase-negative staphylococci n.o.s.",
    1L, "Species", "ICTV|191161", NA_character_, "Human respiratory syncytial virus",
    1L, NA_character_, "NeoIPC|100", NA_character_, "Viruses",
  ) |>
    dplyr::mutate(
      n = c(12L, 11L, 6L, 4L, 2L, 2L, 2L, 1L, 3L),
      total = c(8L, 8L, 6L, 4L, 2L, 2L, 2L, 1L, 2L),
      pooled = c(150, 137.5, 100, 100, 100, 100, 100, 100, 150),
      ci_lower = c(77.2, 69.6, 41.5, 15.8, 1.5, 1.5, 1.5, 2.5, 3.2),
      ci_upper = c(250.4, 227.2, 193.3, 84.1, 64.6, 64.6, 64.6, 97.5, 99.8),
      q1 = c(100, 100, 50, NA_real_, NA_real_, NA_real_, NA_real_,
             NA_real_, NA_real_),
      q2 = c(120, 110, 60, NA_real_, NA_real_, NA_real_, NA_real_,
             NA_real_, NA_real_),
      q3 = c(140, 130, 90, NA_real_, NA_real_, NA_real_, NA_real_,
             NA_real_, NA_real_),
      quartile_departments = c(6L, 6L, 6L, 0L, 0L, 0L, 0L, 0L, 0L),
      n_total_only = c(1L, NA_integer_, NA_integer_, NA_integer_,
                       NA_integer_, NA_integer_, NA_integer_, NA_integer_,
                       NA_integer_))
}

# A resistance table's blocks: the same genus row in two categories' blocks,
# so the bare `node_id` names two rows and only `abr` with it is a key, and a
# Total per block.
fixture_abr_infection_rate_groups <- function() {
  tibble::tribble(
    ~abr, ~level, ~rank, ~node_id, ~parent_id, ~group,
    "3gcr", 0L, NA_character_, NA_character_, NA_character_, "Total",
    "3gcr", 1L, NA_character_, "bacteria", NA_character_, "Bacteria",
    "3gcr", 2L, NA_character_, "gram-negative-bacilli", "bacteria",
    "Gram-negative bacilli",
    "3gcr", 2L, NA_character_, "enterobacterales", "bacteria",
    "Enterobacterales",
    "car", 0L, NA_character_, NA_character_, NA_character_, "Total",
    "car", 1L, NA_character_, "bacteria", NA_character_, "Bacteria",
    "car", 2L, NA_character_, "enterobacterales", "bacteria",
    "Enterobacterales",
    "mrsa", 0L, NA_character_, NA_character_, NA_character_, "Total",
    "mrsa", 1L, NA_character_, "gram-positive-cocci", NA_character_,
    "Gram-positive cocci",
  ) |>
    dplyr::mutate(
      n = c(3L, 3L, 2L, 2L, 1L, 1L, 1L, 2L, 2L),
      total = c(1200, 1200, 800, 600, 900, 900, 400, 700, 700),
      pooled = c(2.5, 2.5, 2.5, 3.3, 1.1, 1.1, 2.5, 2.9, 2.5),
      ci_lower = c(0.5, 0.5, 0.3, 0.4, 0.0, 0.0, 0.1, 0.4, 0.3),
      ci_upper = c(7.3, 7.3, 9.1, 11.9, 6.2, 6.2, 13.0, 10.4, 9.1),
      q1 = c(0, 0, 0, 0, 0, 0, 0, 0, 0),
      q2 = c(2, 2, 2, 2, 1, 1, 2, 2, 2),
      q3 = c(3, 3, 3, 4, 2, 2, 3, 3, 3),
      quartile_departments = c(8L, 8L, 8L, 8L, 8L, 8L, 5L, 5L, 5L),
      n_total_only = c(0L, NA_integer_, NA_integer_, NA_integer_,
                       0L, NA_integer_, NA_integer_,
                       0L, NA_integer_))
}

# The resistant-infectious-agent table in the shape the engine returns to the Partner
# Report: the department's own columns and the reference's joined under `_own`
# and `_ref`, without the Tested columns the resistance table alone carries.
# No count sits below the sparse-data threshold, so a test reads the Pooled
# column's footnote with no sparse mark in the way.
fixture_abr_own <- function() {
  tibble::tribble(
    ~abr, ~level, ~rank, ~node_id, ~parent_id, ~group,
    "3gcr", 0L, NA_character_, NA_character_, NA_character_, "Total",
    "3gcr", 1L, "Genus", "LPSN|genus/klebsiella", NA_character_,
    "Klebsiella",
    "mrsa", 1L, "Genus", "LPSN|genus/staphylococcus", NA_character_,
    "Staphylococcus",
    "3gcr", 1L, "Genus", "LPSN|genus/escherichia", NA_character_,
    "Escherichia",
  ) |>
    dplyr::mutate(
      abr = factor(.data$abr,
                   levels = c("3gcr", "car", "cor", "mrsa", "vre")),
      n_own = c(40L, 30L, 20L, 18L),
      total_own = c(12000, 9000, 5000, 4000),
      pooled_own = c(3.3, 3.3, 4.0, 4.5),
      ci_lower_own = c(2.4, 2.2, 2.4, 2.7),
      ci_upper_own = c(4.6, 4.9, 6.5, 7.4),
      n_total_only_own = c(0L, NA_integer_, NA_integer_, NA_integer_),
      n_ref = c(400L, 300L, 200L, 150L),
      pooled_ref = c(2.2, 2.4, 2.6, 2.1),
      ci_lower_ref = c(2.0, 2.1, 2.3, 1.8),
      ci_upper_ref = c(2.4, 2.7, 2.9, 2.4),
      q1_ref = c(1.5, 1.7, 1.9, 1.6),
      q2_ref = c(2.2, 2.4, 2.6, 2.1),
      q3_ref = c(2.9, 3.1, 3.3, 2.5),
      q1_ci_lower_ref = c(1.4, 1.6, 1.8, 1.5),
      q1_ci_upper_ref = c(1.6, 1.8, 2.0, 1.7),
      q2_ci_lower_ref = c(2.1, 2.3, 2.5, 2.0),
      q2_ci_upper_ref = c(2.3, 2.5, 2.7, 2.2),
      q3_ci_lower_ref = c(2.8, 3.0, 3.2, 2.4),
      q3_ci_upper_ref = c(3.0, 3.2, 3.4, 2.6),
      quartile_departments_ref = c(20L, 20L, 20L, 20L),
      n_total_only_ref = c(0L, NA_integer_, NA_integer_, NA_integer_),
      total_ref = c(180000, 125000, 76923, 71429))
}

# A resistance table in the shape the engine returns to the Partner Report:
# the department's own columns and the reference's joined under `_own` and
# `_ref`, the five Tested columns of each beside the rate's. The second
# row's `tested_total_own` sits below the sparse-data threshold while its
# `n_own` stands well above it, and the fourth row's `n_own` sits below the
# threshold while its `tested_total_own` stands well above it, so a test can
# tell the Tested share's own flag from the rate's, and pin each mark to
# its own cell. `test-resistance-tested-share.R` builds the table from this.
fixture_resistance_own <- function() {
  tibble::tribble(
    ~abr, ~level, ~rank, ~node_id, ~parent_id, ~group,
    "3gcr", 0L, NA_character_, NA_character_, NA_character_, "Total",
    "3gcr", 1L, "Genus", "LPSN|genus/klebsiella", NA_character_,
    "Klebsiella",
    "mrsa", 1L, "Genus", "LPSN|genus/staphylococcus", NA_character_,
    "Staphylococcus",
    "3gcr", 1L, "Genus", "LPSN|genus/escherichia", NA_character_,
    "Escherichia",
  ) |>
    dplyr::mutate(
      abr = factor(.data$abr,
                   levels = c("3gcr", "car", "cor", "mrsa", "vre")),
      n_own = c(40L, 30L, 20L, 12L),
      total_own = c(1200, 900, 500, 400),
      pooled_own = c(20.0, 23.3, 25.0, 18.0),
      ci_lower_own = c(16.4, 19.2, 20.4, 16.2),
      ci_upper_own = c(23.9, 27.9, 30.1, 19.9),
      n_ref = c(400L, 300L, 200L, 150L),
      pooled_ref = c(22.0, 24.0, 26.0, 21.0),
      ci_lower_ref = c(21.0, 23.0, 25.0, 20.1),
      ci_upper_ref = c(23.1, 25.1, 27.1, 22.0),
      q1_ref = c(15.0, 17.0, 19.0, 16.0),
      q2_ref = c(22.0, 24.0, 26.0, 21.0),
      q3_ref = c(29.0, 31.0, 33.0, 25.0),
      q1_ci_lower_ref = c(14.0, 16.0, 18.0, 15.0),
      q1_ci_upper_ref = c(16.0, 18.0, 20.0, 17.0),
      q2_ci_lower_ref = c(21.0, 23.0, 25.0, 20.0),
      q2_ci_upper_ref = c(23.0, 25.0, 27.0, 22.0),
      q3_ci_lower_ref = c(28.0, 30.0, 32.0, 24.0),
      q3_ci_upper_ref = c(30.0, 32.0, 34.0, 26.0),
      quartile_departments_ref = c(20L, 20L, 20L, 20L),
      tested_n_own = c(28L, 6L, 18L, 30L),
      tested_total_own = c(40L, 8L, 20L, 95L),
      tested_pooled_own = c(70.0, 75.0, 90.0, 72.0),
      tested_ci_lower_own = c(55.9, 44.3, 71.0, 65.1),
      tested_ci_upper_own = c(81.7, 93.7, 98.5, 78.6),
      tested_n_ref = c(280L, 210L, 150L, 100L),
      tested_total_ref = c(400L, 300L, 200L, 150L),
      tested_pooled_ref = c(70.0, 70.0, 75.0, 71.0),
      tested_ci_lower_ref = c(65.1, 63.8, 68.6, 66.4),
      tested_ci_upper_ref = c(74.6, 75.9, 80.7, 76.5))
}

# The same shape as the Reference Report reads it: the reference's own
# columns, unsuffixed. Its second row's `tested_total` and its fourth row's
# `n` are the sparse ones, each sound on the other's denominator.
fixture_resistance_ref <- function() {
  tibble::tribble(
    ~abr, ~level, ~rank, ~node_id, ~parent_id, ~group,
    "3gcr", 0L, NA_character_, NA_character_, NA_character_, "Total",
    "3gcr", 1L, "Genus", "LPSN|genus/klebsiella", NA_character_,
    "Klebsiella",
    "mrsa", 1L, "Genus", "LPSN|genus/staphylococcus", NA_character_,
    "Staphylococcus",
    "3gcr", 1L, "Genus", "LPSN|genus/escherichia", NA_character_,
    "Escherichia",
  ) |>
    dplyr::mutate(
      abr = factor(.data$abr,
                   levels = c("3gcr", "car", "cor", "mrsa", "vre")),
      n = c(400L, 300L, 200L, 12L),
      total = c(12000, 9000, 5000, 400),
      pooled = c(20.0, 23.3, 25.0, 18.0),
      ci_lower = c(19.0, 22.0, 23.5, 16.2),
      ci_upper = c(21.1, 24.7, 26.6, 19.9),
      q1 = c(15.0, 17.0, 19.0, 16.0),
      q2 = c(22.0, 24.0, 26.0, 21.0),
      q3 = c(29.0, 31.0, 33.0, 25.0),
      q1_ci_lower = c(14.0, 16.0, 18.0, 15.0),
      q1_ci_upper = c(16.0, 18.0, 20.0, 17.0),
      q2_ci_lower = c(21.0, 23.0, 25.0, 20.0),
      q2_ci_upper = c(23.0, 25.0, 27.0, 22.0),
      q3_ci_lower = c(28.0, 30.0, 32.0, 24.0),
      q3_ci_upper = c(30.0, 32.0, 34.0, 26.0),
      quartile_departments = c(20L, 20L, 20L, 20L),
      tested_n = c(280L, 9L, 150L, 100L),
      tested_total = c(400L, 12L, 200L, 120L),
      tested_pooled = c(70.0, 75.0, 75.0, 83.3),
      tested_ci_lower = c(65.1, 63.8, 68.6, 79.9),
      tested_ci_upper = c(74.6, 75.9, 80.7, 87.6))
}

# A resistance table as a neoipcr from before the engine returns it: rows
# keyed by the printed label under `taxon`, no `node_id`, and the Tested
# columns absent — the reports render those tables without the column. The
# ontology path stands unsuffixed, as that version's benchmark keeps it.
fixture_resistance_old <- function() {
  tibble::tribble(
    ~abr, ~level, ~taxon, ~group,
    "3gcr", 1L, "order", "Enterobacterales",
    "mrsa", 1L, "genus", "Staphylococcus",
  ) |>
    dplyr::mutate(
      abr = factor(.data$abr,
                   levels = c("3gcr", "car", "cor", "mrsa", "vre")),
      n_own = c(10L, 8L),
      ia_tst_tot_own = c(300L, 200L),
      pooled_own = c(15.0, 18.0),
      ci_lower_own = c(12.0, 14.5),
      ci_upper_own = c(18.4, 22.1),
      n_ref = c(100L, 80L),
      ia_tst_tot_ref = c(3000L, 2000L),
      pooled_ref = c(16.0, 19.0),
      ci_lower_ref = c(15.0, 18.0),
      ci_upper_ref = c(17.1, 20.1),
      q1_ref = c(12.0, 15.0),
      q2_ref = c(16.0, 19.0),
      q3_ref = c(20.0, 23.0),
      # The pre-engine table carries its own Tested columns; the reports drop
      # them, since only the engine's are the measure of neoipcr's
      # `API-DESIGN.md` §13.8.6 that the column's footnotes define.
      tested_n_own = c(7L, 6L),
      tested_total_own = c(10L, 8L),
      tested_pooled_own = c(70.0, 75.0),
      tested_ci_lower_own = c(41.2, 44.3),
      tested_ci_upper_own = c(90.9, 93.7),
      .ontology_path = c("Gram-negative enteric bacteria",
                         "Low-G+C gram-positive bacteria"))
}

# The resistant-infectious-agent infection table as 0.0.0.9008's benchmark returns
# it: rows keyed by their printed label, no `node_id`, and the node's path
# under the unsuffixed `.ontology_path` the chunk's exclusion names.
fixture_abr_old <- function() {
  tibble::tribble(
    ~abr, ~level, ~taxon, ~group,
    "3gcr", 1L, "order", "Enterobacterales",
    "mrsa", 1L, "genus", "Staphylococcus",
  ) |>
    dplyr::mutate(
      abr = factor(.data$abr,
                   levels = c("3gcr", "car", "cor", "mrsa", "vre")),
      n_own = c(10L, 8L),
      pooled_own = c(15.0, 18.0),
      ci_lower_own = c(12.0, 14.5),
      ci_upper_own = c(18.4, 22.1),
      n_ref = c(100L, 80L),
      pooled_ref = c(16.0, 19.0),
      ci_lower_ref = c(15.0, 18.0),
      ci_upper_ref = c(17.1, 20.1),
      q1_ref = c(12.0, 15.0),
      q2_ref = c(16.0, 19.0),
      q3_ref = c(20.0, 23.0),
      .ontology_path = c("Gram-negative enteric bacteria",
                         "Low-G+C gram-positive bacteria"))
}

# The per-agent table in the same pre-engine shape.
fixture_agent_old <- function() {
  tibble::tribble(
    ~level, ~taxon, ~group,
    1L, "order", "Enterobacterales",
    1L, "genus", "Staphylococcus",
  ) |>
    dplyr::mutate(
      n_own = c(30L, 20L),
      pooled_own = c(15.0, 18.0),
      ci_lower_own = c(12.0, 14.5),
      ci_upper_own = c(18.4, 22.1),
      n_ref = c(300L, 200L),
      pooled_ref = c(16.0, 19.0),
      ci_lower_ref = c(15.0, 18.0),
      ci_upper_ref = c(17.1, 20.1),
      q1_ref = c(12.0, 15.0),
      q2_ref = c(16.0, 19.0),
      q3_ref = c(20.0, 23.0),
      .ontology_path = c("Gram-negative enteric bacteria",
                         "Low-G+C gram-positive bacteria"))
}

# The table of the microbiological testing of nosocomial infections, as the
# classification engine returns it joined for the Partner Report: rows for the
# three infection types with a testing measure (`bsi`, `hap`, `ssi`), the
# positive share's measures (`n` over `tested`) and the tested share's
# (`tested` over `total`), the department's columns and the reference's under
# `_own` and `_ref`. Primary sepsis/BSI is the one row without a tested
# share — its form does not record whether a blood culture was taken — so
# every `tested_*` column is `NA` on that row while `tested_own` counts the
# episodes; the engine's reference share is blank there for the same reason.
# The pneumonia row is sparse on both denominators: 12 infections of the type
# and 9 tested, so each of the share flags can be pinned to its own cell. The
# SSI row had nothing cultured at all: 50 infections of the type, none tested.
# The positive share then has no denominator and the engine stores it as `NA`
# like any share without one, while the tested share is a 0 over 50 with its
# interval. `test-infectious-agent-testing-table.R` builds both reports'
# tables from this.
fixture_detection_own <- function() {
  tibble::tribble(
    ~inf, ~n_own, ~tested_own, ~total_own,
    "bsi", 40L, 60L, 60L,
    "hap", 7L, 9L, 12L,
    "ssi", 0L, 0L, 50L) |>
    dplyr::mutate(
      inf = factor(.data$inf, levels = c("bsi", "hap", "ssi")),
      pooled_own = c(66.7, 77.8, NA_real_),
      ci_lower_own = c(53.6, 45.3, NA_real_),
      ci_upper_own = c(78.2, 90.5, NA_real_),
      q1_ref = c(55.0, 60.0, 50.0),
      q2_ref = c(65.0, 70.0, 60.0),
      q3_ref = c(75.0, 80.0, 70.0),
      q1_ci_lower_ref = c(50.0, 55.0, 45.0),
      q1_ci_upper_ref = c(60.0, 65.0, 55.0),
      q2_ci_lower_ref = c(60.0, 65.0, 55.0),
      q2_ci_upper_ref = c(70.0, 75.0, 65.0),
      q3_ci_lower_ref = c(70.0, 75.0, 65.0),
      q3_ci_upper_ref = c(80.0, 85.0, 75.0),
      quartile_departments_ref = c(20L, 20L, 20L),
      n_ref = c(120L, 91L, 66L),
      tested_ref = c(200L, 130L, 120L),
      total_ref = c(200L, 200L, 200L),
      pooled_ref = c(60.0, 70.0, 55.0),
      ci_lower_ref = c(57.0, 68.0, 52.0),
      ci_upper_ref = c(63.0, 72.0, 58.0),
      tested_pooled_own = c(NA_real_, 75.0, 0.0),
      tested_ci_lower_own = c(NA_real_, 42.8, 0.0),
      tested_ci_upper_own = c(NA_real_, 94.7, 7.1),
      tested_pooled_ref = c(NA_real_, 65.0, 60.0),
      tested_ci_lower_ref = c(NA_real_, 63.0, 58.0),
      tested_ci_upper_ref = c(NA_real_, 67.0, 62.0),
      tested_q1_ref = c(NA_real_, 55.0, 50.0),
      tested_q2_ref = c(NA_real_, 65.0, 60.0),
      tested_q3_ref = c(NA_real_, 75.0, 70.0),
      tested_q1_ci_lower_ref = c(NA_real_, 50.0, 45.0),
      tested_q1_ci_upper_ref = c(NA_real_, 60.0, 55.0),
      tested_q2_ci_lower_ref = c(NA_real_, 60.0, 55.0),
      tested_q2_ci_upper_ref = c(NA_real_, 70.0, 65.0),
      tested_q3_ci_lower_ref = c(NA_real_, 70.0, 65.0),
      tested_q3_ci_upper_ref = c(NA_real_, 80.0, 75.0),
      tested_quartile_departments_ref = c(NA_integer_, 20L, 20L))
}

# The same department with every tested infection negative: the positive
# counts are all 0 while its infections of the types and tested infections
# stand, so the table must still print — each positive share is a zero or
# stands without a denominator, never an absent department, and the tested
# shares stand as the department's, the pneumonia row's among them. A zero
# over n tested infections carries the zero-count interval's upper bound,
# 1 − 0.025^(1/n) of the exact method these fixtures follow throughout (as
# the base fixture's 9 of 12 at 42.8 to 94.7 and 0 of 50 at 7.1 show):
# 6.0 over the sepsis/BSI row's 60 and 33.6 over the pneumonia row's 9.
fixture_detection_own_no_positives <- function() {
  fixture_detection_own() |>
    dplyr::mutate(
      n_own = c(0L, 0L, 0L),
      pooled_own = c(0.0, 0.0, NA_real_),
      ci_lower_own = c(0.0, 0.0, NA_real_),
      ci_upper_own = c(6.0, 33.6, NA_real_))
}

# The same department once more, with the reference's share tested lost on
# the SSI row — no department reported tested episodes for that type — while
# the reference's positive share stands there. The department has nothing to
# lose on the row's tested share at all, so only the reference's cell may
# carry the blood-culture note.
fixture_detection_own_missing_ref_share <- function() {
  fixture_detection_own() |>
    dplyr::mutate(
      tested_pooled_ref = c(NA_real_, 65.0, NA_real_),
      tested_ci_lower_ref = c(NA_real_, 63.0, NA_real_),
      tested_ci_upper_ref = c(NA_real_, 67.0, NA_real_))
}

# The same table as the Reference Report reads it: one version, unsuffixed,
# with both shares' quartiles. The SSI row is the sparse one on both
# denominators (12 infections of the type, 9 tested).
fixture_detection_ref <- function() {
  tibble::tribble(
    ~inf, ~n, ~tested, ~total,
    "bsi", 400L, 600L, 600L,
    "hap", 675L, 900L, 1200L,
    "ssi", 7L, 9L, 12L) |>
    dplyr::mutate(
      inf = factor(.data$inf, levels = c("bsi", "hap", "ssi")),
      pooled = c(66.7, 75.0, 77.8),
      ci_lower = c(62.8, 72.4, 45.3),
      ci_upper = c(70.4, 77.4, 94.7),
      q1 = c(55.0, 65.0, 60.0),
      q2 = c(65.0, 75.0, 70.0),
      q3 = c(75.0, 85.0, 80.0),
      q1_ci_lower = c(50.0, 60.0, 55.0),
      q1_ci_upper = c(60.0, 70.0, 65.0),
      q2_ci_lower = c(60.0, 70.0, 65.0),
      q2_ci_upper = c(70.0, 80.0, 75.0),
      q3_ci_lower = c(70.0, 80.0, 75.0),
      q3_ci_upper = c(80.0, 90.0, 85.0),
      quartile_departments = c(20L, 20L, 20L),
      tested_pooled = c(NA_real_, 75.0, 75.0),
      tested_ci_lower = c(NA_real_, 72.4, 42.8),
      tested_ci_upper = c(NA_real_, 77.4, 94.7),
      tested_q1 = c(NA_real_, 65.0, 60.0),
      tested_q2 = c(NA_real_, 75.0, 70.0),
      tested_q3 = c(NA_real_, 85.0, 80.0),
      tested_q1_ci_lower = c(NA_real_, 60.0, 55.0),
      tested_q1_ci_upper = c(NA_real_, 70.0, 65.0),
      tested_q2_ci_lower = c(NA_real_, 70.0, 65.0),
      tested_q2_ci_upper = c(NA_real_, 80.0, 75.0),
      tested_q3_ci_lower = c(NA_real_, 80.0, 75.0),
      tested_q3_ci_upper = c(NA_real_, 90.0, 85.0),
      tested_quartile_departments = c(NA_integer_, 20L, 20L))
}

# The same table as neoipcr before the engine returns it to the Reference
# Report: one version's positive share over the type's infections, its
# quartiles with their intervals, and no tested share anywhere.
fixture_detection_ref_old <- function() {
  tibble::tribble(
    ~inf, ~n,
    "bsi", 400L,
    "hap", 900L,
    "ssi", 12L) |>
    dplyr::mutate(
      inf = factor(.data$inf, levels = c("bsi", "hap", "ssi")),
      pooled = c(66.7, 75.0, 77.8),
      ci_lower = c(62.8, 72.4, 45.3),
      ci_upper = c(70.4, 77.4, 94.7),
      q1 = c(55.0, 65.0, 60.0),
      q2 = c(65.0, 75.0, 70.0),
      q3 = c(75.0, 85.0, 80.0),
      q1_ci_lower = c(50.0, 60.0, 55.0),
      q1_ci_upper = c(60.0, 70.0, 65.0),
      q2_ci_lower = c(60.0, 70.0, 65.0),
      q2_ci_upper = c(70.0, 80.0, 75.0),
      q3_ci_lower = c(70.0, 80.0, 75.0),
      q3_ci_upper = c(80.0, 90.0, 85.0),
      quartile_departments = c(20L, 20L, 20L))
}

# The same table as neoipcr before the classification engine returns it: a row
# for all types together and a row for NEC beside the types', the positive
# share's measures, and no tested share anywhere — the engine added the
# testing measure and the tested share's denominator column alike.
fixture_detection_old <- function() {
  tibble::tribble(
    ~inf, ~n_own,
    "all", 85L,
    "bsi", 40L,
    "hap", 28L,
    "nec", 30L,
    "ssi", 25L) |>
    dplyr::mutate(
      inf = factor(.data$inf, levels = c("all", "bsi", "hap", "nec", "ssi")),
      pooled_own = c(70.8, 66.7, 80.0, 66.7, 62.5),
      ci_lower_own = c(61.9, 53.6, 64.4, 51.7, 46.1),
      ci_upper_own = c(78.8, 78.2, 90.5, 79.6, 77.0),
      q1_ref = c(60.0, 55.0, 70.0, 55.0, 50.0),
      q2_ref = c(70.0, 65.0, 80.0, 65.0, 60.0),
      q3_ref = c(80.0, 75.0, 90.0, 75.0, 70.0),
      q1_ci_lower_ref = c(55.0, 50.0, 65.0, 50.0, 45.0),
      q1_ci_upper_ref = c(65.0, 60.0, 75.0, 60.0, 55.0),
      q2_ci_lower_ref = c(65.0, 60.0, 75.0, 60.0, 55.0),
      q2_ci_upper_ref = c(75.0, 70.0, 85.0, 70.0, 65.0),
      q3_ci_lower_ref = c(75.0, 70.0, 85.0, 70.0, 65.0),
      q3_ci_upper_ref = c(85.0, 80.0, 95.0, 80.0, 75.0),
      pooled_ref = c(65.0, 60.0, 75.0, 60.0, 55.0),
      ci_lower_ref = c(62.0, 57.0, 72.0, 57.0, 52.0),
      ci_upper_ref = c(68.0, 63.0, 78.0, 63.0, 58.0))
}

# The table of secondary bloodstream infections as the engine returns it
# joined for the Partner Report: the rate over the followed-up infections, and
# the share of the type's infections that were followed up (`followup_pooled`)
# with no interval of its own. No infection of the NEC type was followed up,
# so its share is a bare 0 of 14 infections — below the sparse-data
# threshold, which flags its cell — while the pneumonia row's 50 infections
# stand well above it; the rate over followed-up infections has no value
# there, as the engine divides by the followed-up count.
fixture_secbsi_own <- function() {
  tibble::tribble(
    ~event_type_key, ~n_own, ~followup_n_own, ~total_n_own,
    "nec", 0L, 0L, 14L,
    "hap", 30L, 40L, 50L,
    "ssi", 5L, 8L, 30L) |>
    dplyr::mutate(
      event_type_key = factor(.data$event_type_key,
                              levels = c("nec", "hap", "ssi")),
      pooled_own = c(NA_real_, 75.0, 62.5),
      ci_lower_own = c(NA_real_, 59.1, 24.5),
      ci_upper_own = c(NA_real_, 86.1, 91.5),
      followup_pooled_own = c(0.0, 80.0, 26.7),
      q1_ref = c(0.0, 60.0, 50.0),
      q2_ref = c(0.0, 70.0, 60.0),
      q3_ref = c(0.0, 80.0, 70.0),
      q1_ci_lower_ref = c(NA_real_, 55.0, 45.0),
      q1_ci_upper_ref = c(NA_real_, 65.0, 55.0),
      q2_ci_lower_ref = c(NA_real_, 65.0, 55.0),
      q2_ci_upper_ref = c(NA_real_, 75.0, 65.0),
      q3_ci_lower_ref = c(NA_real_, 75.0, 65.0),
      q3_ci_upper_ref = c(NA_real_, 85.0, 75.0),
      pooled_ref = c(5.0, 65.0, 55.0),
      ci_lower_ref = c(3.0, 63.0, 52.0),
      ci_upper_ref = c(8.0, 67.0, 58.0),
      followup_n_ref = c(500L, 900L, 700L),
      total_n_ref = c(560L, 1200L, 900L),
      followup_pooled_ref = c(89.3, 75.0, 77.8),
      followup_q1_ref = c(80.0, 65.0, 68.0),
      followup_q2_ref = c(90.0, 75.0, 78.0),
      followup_q3_ref = c(95.0, 85.0, 85.0))
}

# The same department with nothing found on follow-up: no secondary BSI and
# no followed-up secondary BSI anywhere, while its infections of the types
# stand, so the table must still print — the shares are zeros, not an absent
# department.
fixture_secbsi_own_no_positives <- function() {
  fixture_secbsi_own() |>
    dplyr::mutate(
      n_own = c(0L, 0L, 0L),
      followup_n_own = c(0L, 0L, 0L),
      pooled_own = c(NA_real_, NA_real_, NA_real_),
      ci_lower_own = c(NA_real_, NA_real_, NA_real_),
      ci_upper_own = c(NA_real_, NA_real_, NA_real_),
      followup_pooled_own = c(0.0, 0.0, 0.0))
}

# The same table as the Reference Report reads it: the rate with its quartiles
# and the follow-up share with the departments' quartiles of their shares
# (`followup_q1` to `followup_q3`), which the display does not print. The SSI
# row's 12 infections stand below the sparse-data threshold and its rate is a
# 0 of eight followed-up infections; the other rows' 560, 1200 and 900
# infections of the type stand well above it.
fixture_secbsi_ref <- function() {
  tibble::tribble(
    ~event_type_key, ~n, ~followup_n, ~total_n,
    "nec", 25L, 500L, 560L,
    "hap", 600L, 900L, 1200L,
    "ssi", 0L, 8L, 12L) |>
    dplyr::mutate(
      event_type_key = factor(.data$event_type_key,
                              levels = c("nec", "hap", "ssi")),
      pooled = c(5.0, 66.7, 0.0),
      ci_lower = c(3.3, 63.5, 0.0),
      ci_upper = c(7.4, 69.7, 48.0),
      q1 = c(0.0, 55.0, 3.0),
      q2 = c(4.0, 65.0, 5.0),
      q3 = c(8.0, 75.0, 8.0),
      q1_ci_lower = c(NA_real_, 50.0, 2.0),
      q1_ci_upper = c(NA_real_, 60.0, 4.0),
      q2_ci_lower = c(NA_real_, 60.0, 4.0),
      q2_ci_upper = c(NA_real_, 70.0, 6.0),
      q3_ci_lower = c(NA_real_, 70.0, 6.0),
      q3_ci_upper = c(NA_real_, 80.0, 10.0),
      followup_pooled = c(89.3, 75.0, 66.7),
      followup_q1 = c(80.0, 65.0, 68.0),
      followup_q2 = c(90.0, 75.0, 78.0),
      followup_q3 = c(95.0, 85.0, 85.0))
}

# The same table as neoipcr before the follow-up share arrived, as the
# Reference Report reads it: one version's rate and its quartiles, and no
# `followup_*` column.
fixture_secbsi_ref_old <- function() {
  tibble::tribble(
    ~event_type_key, ~n,
    "nec", 25L,
    "hap", 600L,
    "ssi", 0L) |>
    dplyr::mutate(
      event_type_key = factor(.data$event_type_key,
                              levels = c("nec", "hap", "ssi")),
      pooled = c(5.0, 66.7, 0.0),
      ci_lower = c(3.3, 63.5, 0.0),
      ci_upper = c(7.4, 69.7, 48.0),
      q1 = c(0.0, 55.0, 3.0),
      q2 = c(4.0, 65.0, 5.0),
      q3 = c(8.0, 75.0, 8.0),
      q1_ci_lower = c(NA_real_, 50.0, 2.0),
      q1_ci_upper = c(NA_real_, 60.0, 4.0),
      q2_ci_lower = c(NA_real_, 60.0, 4.0),
      q2_ci_upper = c(NA_real_, 70.0, 6.0),
      q3_ci_lower = c(NA_real_, 70.0, 6.0),
      q3_ci_upper = c(NA_real_, 80.0, 10.0))
}

# The same table as neoipcr before the follow-up share arrived: the rate and
# its quartiles, and no `followup_*` column — the reports print no follow-up
# share for such a table.
fixture_secbsi_old <- function() {
  tibble::tribble(
    ~event_type_key, ~n_own,
    "nec", 2L,
    "hap", 30L,
    "ssi", 5L) |>
    dplyr::mutate(
      event_type_key = factor(.data$event_type_key,
                              levels = c("nec", "hap", "ssi")),
      pooled_own = c(4.0, 75.0, 62.5),
      ci_lower_own = c(0.5, 59.1, 24.5),
      ci_upper_own = c(13.7, 86.1, 91.5),
      pooled_ref = c(5.0, 65.0, 55.0),
      ci_lower_ref = c(3.0, 63.0, 52.0),
      ci_upper_ref = c(8.0, 67.0, 58.0),
      q1_ref = c(0.0, 60.0, 50.0),
      q2_ref = c(0.0, 70.0, 60.0),
      q3_ref = c(0.0, 80.0, 70.0),
      q1_ci_lower_ref = c(NA_real_, 55.0, 45.0),
      q1_ci_upper_ref = c(NA_real_, 65.0, 55.0),
      q2_ci_lower_ref = c(NA_real_, 65.0, 55.0),
      q2_ci_upper_ref = c(NA_real_, 75.0, 65.0),
      q3_ci_lower_ref = c(NA_real_, 75.0, 65.0),
      q3_ci_upper_ref = c(NA_real_, 85.0, 75.0))
}

# The rows the Partner Report's outlier texts name for the two grouped
# infectious-agent tables, per version, as `outlier_groupings` and the
# `first_state()` candidate lists name them: `test-registry-resolves.R`
# extracts those keys from the report's own setup source and resolves each
# against these rows. They carry only what identity needs — `node_id`, `group`,
# and the `abr` block key in the resistance tables.
fixture_registry_agent_groups <- function() {
  tibble::tribble(
    ~node_id, ~group,
    NA_character_, "Total",
    "bacteria", "Bacteria",
    "gram-positive-cocci", "Gram-positive cocci",
    "enterobacterales", "Enterobacterales",
  )
}

fixture_registry_agent_ontology <- function() {
  tibble::tribble(
    ~node_id, ~group,
    NA_character_, "Total",
    "LPSN|genus/staphylococcus", "Staphylococcus",
    "NeoIPC|63", "Coagulase-negative staphylococci",
    "NeoIPC|64", "Coagulase-positive staphylococci",
    "LPSN|species/staphylococcus-epidermidis", "Staphylococcus epidermidis",
    "LPSN|species/staphylococcus-aureus", "Staphylococcus aureus",
    "LPSN|order/enterobacterales", "Enterobacterales",
    "LPSN|genus/klebsiella", "Klebsiella",
    "LPSN|genus/escherichia", "Escherichia",
    "LPSN|genus/enterobacter", "Enterobacter",
    "LPSN|genus/serratia", "Serratia",
  )
}

fixture_registry_abr_groups <- function() {
  tibble::tribble(
    ~abr, ~node_id, ~group,
    "3gcr", NA_character_, "Total",
    "car", NA_character_, "Total",
    "cor", NA_character_, "Total",
    "mrsa", NA_character_, "Total",
    "mrsa", "gram-positive-cocci", "Gram-positive cocci",
    "vre", NA_character_, "Total",
    "vre", "gram-positive-cocci", "Gram-positive cocci",
  )
}

fixture_registry_abr_ontology <- function() {
  tibble::tribble(
    ~abr, ~node_id, ~group,
    "3gcr", NA_character_, "Total",
    "car", NA_character_, "Total",
    "cor", NA_character_, "Total",
    "mrsa", NA_character_, "Total",
    "mrsa", "LPSN|genus/staphylococcus", "Staphylococcus",
    "mrsa", "LPSN|species/staphylococcus-aureus", "Staphylococcus aureus",
    "vre", NA_character_, "Total",
    "vre", "LPSN|genus/enterococcus", "Enterococcus",
  )
}

# The shape a dataset stored before the interval engine carries: the engine's
# own columns — effective values, degrees of freedom, flags, open interval
# sides, quartile-zero counts — gone, every interval, quartile and raw count
# it stored before the engine standing. `test-interval-display-render.R` and
# its Partner twin take an engine-shape table through this to pin the
# tables' raw-count renderings.
old_shape <- function(t) {
  drop <- grep(
    paste("effective_value", "ci_df", "no_interval", "sparse_data", "df_low",
          "few_patients", "n_contributing", "_open", "zero_note",
          "zero_departments", "entering_departments", "quartile_departments",
          sep = "|"),
    names(t))
  if (length(drop) == 0L) {
    rlang::abort(paste0(
      "old_shape() dropped no engine column from a table naming: ",
      paste(names(t), collapse = ", ")))
  }
  t |> dplyr::select(-tidyselect::all_of(names(t)[drop]))
}

# The stored interval flags, prefixed and suffixed as the join names them:
# `flags = list(sparse_data = c(FALSE, TRUE))` over `n` rows becomes
# `sparse_data_own` (or `_ref`, or `tested_…_own`).
flag_cols <- function(flags, n, suffix = "_own", prefix = "") {
  tibble::as_tibble(stats::setNames(
    lapply(flags, function(v) rep_len(v, n)),
    paste0(prefix, names(flags), suffix)))
}

# The vascular-catheter table as the engine joins it for the Partner Report:
# the department's density with its interval, the reference's figures and
# quartile intervals with one open side. Row group ids aside, row 2 carries
# the department's sparse flag, row 3 the no-interval figure, row 5 the
# reference's degrees-of-freedom flag and row 4 the reference's Q1 zero note.
# Its rendering on the engine's terms is pinned in
# `test-interval-display-render-partner.R`; `old_shape()` of it is the same
# table without the engine's columns.
fixture_risk_own <- function() {
  n <- 7L
  tibble::tibble(
    factor = c("cvc", "pvc", "inv", "vs", "ab", "human_milk", "w"),
    days_own = c(1200, 90, 300, 1000, 700, 300, 500),
    rate_own = c(1.5, 0.5, 0.3, 4.0, 1.5, 1.2, 0.9),
    ci_lower_own = c(0.9, 0.2, NA_real_, 2.0, 0.2, 0.8, 0.6),
    ci_upper_own = c(2.3, 0.9, NA_real_, 6.0, 12.0, 1.9, 1.4),
    n_ref = c(1200L, 110L, 800L, 1400L, 900L, 300L, 500L),
    pooled_ref = c(2.5, 0.6, 4.0, 3.2, 1.8, 1.1, 0.8),
    ci_lower_ref = c(1.2, 0.3, 2.0, 2.4, 0.5, 0.7, 0.5),
    ci_upper_ref = c(3.4, 1.0, 6.5, NA_real_, 12.0, 1.9, 1.4),
    q1_ref = c(1.0, 0.4, 2.0, 2.0, 1.0, 0.7, 0.6),
    q2_ref = c(2.0, 0.5, 3.0, 3.0, 2.2, 1.6, 1.4),
    q3_ref = c(3.0, 0.9, 4.5, 4.5, 3.3, 2.4, 2.0),
    q1_ci_lower_ref = c(0.5, 0.2, 1.4, 1.0, 0.6, 0.4, 0.3),
    q1_ci_upper_ref = c(1.5, 0.7, 2.6, 2.5, 1.4, 1.2, 1.1),
    q2_ci_lower_ref = c(1.4, 0.3, 2.2, 2.2, 1.7, 1.2, 1.0),
    q2_ci_upper_ref = c(2.6, 0.8, 3.8, 3.8, 2.8, 2.2, 1.9),
    q3_ci_lower_ref = c(2.0, 0.6, 3.2, 3.2, 2.5, 1.9, 1.6),
    q3_ci_upper_ref = c(4.1, 1.2, 5.8, NA_real_, 4.4, 3.3, 2.9),
    q3_ci_upper_open_ref = c(FALSE, FALSE, FALSE, TRUE, FALSE, FALSE, FALSE),
    q1_zero_note_ref = c(FALSE, FALSE, FALSE, TRUE, FALSE, FALSE, FALSE),
    zero_departments_ref = c(0L, 0L, 0L, 3L, 0L, 0L, 0L),
    entering_departments_ref = rep(10L, n),
    quartile_departments_ref = rep(10L, n)) |>
    # The engine forces the sparse-data flag on a row it stores without an
    # interval, so the no-interval third row carries it, as a stored dataset
    # would.
    cbind(flag_cols(list(sparse_data = c(FALSE, TRUE, TRUE, FALSE, FALSE,
                                         FALSE, FALSE),
                         no_interval = c(FALSE, FALSE, TRUE, FALSE, FALSE,
                                         FALSE, FALSE),
                         df_low = FALSE, few_patients = FALSE),
                    n, suffix = "_own")) |>
    cbind(flag_cols(list(sparse_data = c(FALSE, TRUE, FALSE, FALSE, FALSE,
                                         FALSE, FALSE),
                         no_interval = FALSE,
                         df_low = c(FALSE, FALSE, FALSE, FALSE, TRUE, FALSE,
                                    FALSE),
                         few_patients = FALSE),
                    n, suffix = "_ref"))
}
