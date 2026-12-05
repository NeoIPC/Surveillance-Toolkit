# Fixtures in the two shapes the reports actually hold: get_benchmark_data()'s
# antibiotic table, where every non-structural column carries its dataset's side
# (`_own` for the department, `_ref` for the reference) and only the structural
# keys stay bare. The reports read this benchmark table, not a getter's
# unsuffixed output, so a fixture in the unsuffixed shape would test a shape no
# render ever holds. They carry no surveillance data, only the row and column
# structure that tells the reports which shape to render and lets the share
# classifier read its quartiles.

# The stored antibiotic benchmark table (the shape a serialized reference
# dataset keeps): the use rate at per 100 patient-days, the AWaRe column a
# factor of the three WHO option codes, and no share columns at all. Its rate
# side names itself `rate_own` rather than `pooled_own`, the other name
# classify_metrics() accepts.
fixture_antibiotic_old <- function() {
  tibble::tribble(
    ~row_id, ~atc5_group, ~row_type, ~display_name, ~aware,
    ~n_own, ~rate_own, ~n_ref, ~rate_ref, ~pooled_ref,
    ~q1_ref, ~q2_ref, ~q3_ref,
    "atc5:J01CA", "J01CA", "atc5", "J01CA", "WHO_AWARE_ACCESS",
    40, 2.5, 900, 2.0, 2.0, 1.5, 2.0, 2.6,
    "sub:J01CA01", "J01CA", "substance", "ampicillin", "WHO_AWARE_ACCESS",
    30, 1.9, 700, 1.6, 1.6, 1.2, 1.6, 2.1,
    "sub:J01XX99", "J01XX", "substance", "ticarcillin and beta-lactamase inhibitor",
    NA, 12, 0.6, 200, 0.5, 0.5, 0.3, 0.5, 0.8,
  ) |>
    dplyr::mutate(aware = factor(
      .data$aware,
      levels = c("WHO_AWARE_ACCESS", "WHO_AWARE_WATCH", "WHO_AWARE_RESERVE")))
}

# The stored earlier-shape benchmark table the reports render, with a reference:
# the rate set with a reference beside it (`pooled_ref` and the quartiles), the
# department's own rate named `pooled_own` so the chunk renames it to its "Rate"
# header, and no share columns at all — the shape `abx_new_shape()` reports as
# the earlier one, with the reference left in. `fixture_antibiotic_old` above is
# a `classify_metrics()` fixture: it names its own rate `rate_own` (a column the
# report chunk never renames) and carries a separate `rate_ref` the reference
# side of any render never holds (the chunk names that side's aggregate
# `pooled_ref` and would collide with its own "Reference data" spanner id).
# Renaming the one column and dropping the other makes this a shape the render
# holds. NEOIPC-PERMANENT(dataset-format): a stored dataset holds it forever.
fixture_antibiotic_old_render <- function() {
  fixture_antibiotic_old() |>
    dplyr::rename(pooled_own = "rate_own") |>
    dplyr::select(-tidyselect::any_of("rate_ref"))
}

# The December antibiotic benchmark table: the use rate baked per 1000
# patient-days (`pooled_own`), a substance the AWaRe metadata gives no category
# carrying the literal "nc", and the share of patients receiving each group
# standing beside the rate, own and reference alike. The reference quartiles of
# the share place its rows above Q3, between Q1 and Q2, below Q1, and at zero.
fixture_antibiotic_new <- function() {
  tibble::tribble(
    ~row_id, ~atc5_group, ~row_type, ~display_name, ~aware,
    ~n_own, ~pooled_own, ~n_receiving_own, ~n_any_antibiotic_own, ~pooled_share_own,
    ~q1_share_ref, ~q2_share_ref, ~q3_share_ref,
    "atc5:J01CA", "J01CA", "atc5", "J01CA", "WHO_AWARE_ACCESS",
    40, 25.0, 18L, 20L, 90.0, 30, 50, 70,
    "atc5:J01CE", "J01CE", "atc5", "J01CE", "WHO_AWARE_ACCESS",
    22, 14.0, 10L, 20L, 50.0, 30, 50, 70,
    "atc5:J01XY", "J01XY", "atc5", "J01XY", "WHO_AWARE_WATCH",
    5, 3.0, 2L, 20L, 10.0, 30, 50, 70,
    "atc5:J01XX", "J01XX", "atc5", "J01XX", "WHO_AWARE_RESERVE",
    0, 0.0, 0L, 20L, 0.0, 30, 50, 70,
    "sub:J01CA01", "J01CA", "substance", "ampicillin", "WHO_AWARE_ACCESS",
    30, 18.8, 12L, 20L, 60.0, 30, 50, 70,
    "sub:J01XX99", "J01XX", "substance", "ticarcillin and beta-lactamase inhibitor",
    "nc", 12, 7.5, 4L, 20L, 20.0, 30, 50, 70,
  )
}

# The December antibiotic benchmark table for a department that has NO network
# reference beside it: the benchmark's own columns (`_own`) alone, every
# reference column (`_ref`) removed. `get_benchmark_data()` suffixes the
# department's columns `_own` and adds a `_ref` column only where a network
# aggregate stands beside it, so a department outside the benchmark yields this
# shape. `abx_new_shape()` is true on it (it holds `pooled_share_own`) and
# `has_reference` is false (it holds no `pooled_ref`): the own-only December
# table. Dropping `_ref` from the real December benchmark keeps the own columns
# exactly as neoipcr returns them, rather than hand-drawing a shape no getter
# emits.
fixture_antibiotic_new_own_render <- function() {
  antibiotic_shape_benchmark()$antibiotic_utilization_table |>
    dplyr::select(-tidyselect::ends_with("_ref"))
}

# The December antibiotic benchmark table without the department's own receiving
# count: the real benchmark's `n_receiving_own` column dropped and its share
# columns left in, so the shape still reports December (`pooled_share_own`
# stands) yet has no denominator for the share. `get_benchmark_data()` always
# carries `n_receiving_own` beside a December department's share columns, so this
# is a malformed December table, and the report's strict `share_count =
# "n_receiving_own"` rename must fail on it. Like the own-only fixture above, it
# drops one column from the benchmark as a caller would, rather than hand-drawing
# a shape no getter emits.
fixture_antibiotic_new_without_own_receiving <- function() {
  antibiotic_shape_benchmark()$antibiotic_utilization_table |>
    dplyr::select(-dplyr::all_of("n_receiving_own"))
}

# The stored earlier-shape risk-density (usage density rate) table the reports
# render: the factor carries only the pre-December codes, with no `nc` and no
# `access_share`, so the Access, Watch, and Reserve rows have no days-of-therapy
# split to fall into and stay under the single "Antibiotics" row group with the
# aware footnote. Own side only, no reference. NEOIPC-PERMANENT(dataset-format):
# a stored dataset holds this shape forever.
fixture_risk_density_old_render <- function() {
  tibble::tribble(
    ~factor, ~days_own, ~rate_own,
    "cvc",        120, 1.8,
    "vs",          90, 1.4,
    "human_milk",  30, 0.9,
    "ab",          70, 2.6,
    "a",           45, 1.6,
    "w",           18, 0.7,
    "r",            6, 0.2,
  )
}
