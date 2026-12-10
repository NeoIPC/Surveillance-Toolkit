# The SSI rate table slot as neoipcr's `get_ssi_rate_table()` returns it, for
# the render tests of both reports' `_tbl-ssi-rate-per-100-procedures.qmd`.
# The literals are `dput()` output of tables the function built for synthetic
# imports, kept byte for byte as `dput()` emitted them: the department's table
# from one record of five procedures and four SSIs — four abdominal procedures
# whose three SSIs are two superficial incisional in the clean-contaminated
# stratum and one organ/space on the class I procedure not closed primarily
# that stands as the group's remainder, one inguinal procedure with its deep
# SSI as that group's remainder, and six procedure groups standing empty at no
# procedures and no rate; the reference's table from twenty-four patients of
# one procedure and one SSI each — sixteen abdominal with a superficial SSI
# and eight inguinal with a deep SSI. One SSI per patient holds the design
# effect near 1. The captured flags flag every department row, and every
# reference row but the overall one.
#
# The literals were captured on a local build of neoipcr that merges the heads
# of pull requests 67 and 81: `get_ssi_rate_table()` stands in 81's head,
# while `neoipcr-commit` beside this directory stands at 67's head — a pin
# that names no commit these fixtures came from. The render tests read the
# literals and call no engine function, so they pass at any pin; the getter
# matters where the literals are captured, not where they are read. The two
# benchmark shapes below are not join output: `get_benchmark_data()` carries
# no case for this table even in 81's head, so they apply the engine's
# suffixing convention by hand — the keys `row_kind`, `level`, and
# `parent_group` stay bare, every measure takes the dataset's suffix, and the
# two tables join on the keys. To regenerate, check out neoipcr at a commit
# that carries `get_ssi_rate_table()`, rebuild the two imports through the
# function in the package's `tests/testthat` directory — the synthetic import
# builders are testthat helpers, so a test file has to run inside the package,
# not a bare script — replace the literals with `dput()` of the tables, and
# rewrite `neoipcr-commit` to that commit in the same commit, as the pin file
# directs. The rule against shaping a fixture by hand holds for what the
# engine builds: the table files read exactly what the engine builds, and a
# hand-built shape hides a rename the tables would trip on.

fixture_ssi_rate_reference <- function() {
  structure(list(row_kind = c("overall", "depth", "depth", "depth",
  "group", "group", "group", "group", "stratum", "remainder", "group",
  "group", "remainder", "group", "group"), level = c(NA, "superficial_incisional",
  "deep_incisional", "organ_space", "neurosurgery", "cardiac_great_vessel_surgery",
  "non_cardiac_thoracic_surgery", "abdominal_surgery", "clean_contaminated",
  NA, "abdominal_wall_surgery", "inguinal_umbilical_hernia_repair",
  NA, "head_neck_upper_airway_surgery", "skin_soft_tissue_urogenital_surgery"
  ), parent_group = c(NA, NA, NA, NA, NA, NA, NA, NA, "abdominal_surgery",
  "abdominal_surgery", NA, NA, "inguinal_umbilical_hernia_repair",
  NA, NA), n_procedures = c(24L, 24L, 24L, 24L, 0L, 0L, 0L, 16L,
  15L, 1L, 0L, 8L, 8L, 0L, 0L), n_ssi = c(24L, 16L, 8L, 0L, 0L,
  0L, 0L, 16L, 15L, 1L, 0L, 8L, 8L, 0L, 0L), n_present_at_surgery = c(0L,
  0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L), pooled = c(100,
  66.6666666666667, 33.3333333333333, 0, NA, NA, NA, 100, 100,
  100, NA, 100, 100, NA, NA), ci_lower = c(62.3254452279418, 36.7703907954332,
  13.5930963878984, 0, NA, NA, NA, 54.0167520901663, 52.5200363615305,
  2.53178079842899, NA, 34.6725544152801, 34.6725544152801, NA,
  NA), ci_upper = c(152.052293200676, 111.140317857753, 68.0805259081552,
  15.3703310588081, NA, NA, NA, 169.248656093233, 172.682019155581,
  557.16433909389, NA, 224.928568574558, 224.928568574558, NA,
  NA), sparse_data = c(FALSE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE,
  TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE)), row.names = c(NA,
  -15L), class = c("neoipcr_tbl_ssi", "tbl_df", "tbl", "data.frame"
  ))
}

# The two tables in the shape the benchmark join hands them over: the
# department's measures under `_own`, the reference's under `_ref`, joined on
# the keys, with the suffixing convention applied by hand as the header says.
# The two sides' figures differ on purpose, so a join reading the wrong one
# could not hide behind equal columns.
fixture_ssi_rate_benchmark <- function() {
  structure(list(row_kind = c("overall", "depth", "depth", "depth",
  "group", "group", "group", "group", "stratum", "remainder", "group",
  "group", "remainder", "group", "group"), level = c(NA, "superficial_incisional",
  "deep_incisional", "organ_space", "neurosurgery", "cardiac_great_vessel_surgery",
  "non_cardiac_thoracic_surgery", "abdominal_surgery", "clean_contaminated",
  NA, "abdominal_wall_surgery", "inguinal_umbilical_hernia_repair",
  NA, "head_neck_upper_airway_surgery", "skin_soft_tissue_urogenital_surgery"
  ), parent_group = c(NA, NA, NA, NA, NA, NA, NA, NA, "abdominal_surgery",
  "abdominal_surgery", NA, NA, "inguinal_umbilical_hernia_repair",
  NA, NA), n_procedures_own = c(5L, 5L, 5L, 5L, 0L, 0L, 0L, 4L,
  3L, 1L, 0L, 1L, 1L, 0L, 0L), n_ssi_own = c(4L, 2L, 1L, 1L, 0L,
  0L, 0L, 3L, 2L, 1L, 0L, 1L, 1L, 0L, 0L), n_present_at_surgery_own = c(0L,
  0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L), pooled_own = c(80,
  40, 20, 20, NA, NA, NA, 75, 66.6666666666667, 100, NA, 100, 100,
  NA, NA), ci_lower_own = c(21.7973074725265, 4.8441855708793,
  0.506356159685798, 0.506356159685798, NA, NA, NA, 15.46680307239,
  8.07364261813217, 2.53178079842899, NA, 2.53178079842899, 2.53178079842899,
  NA, NA), ci_upper_own = c(204.831773508074, 144.493753354479,
  111.432867818778, 111.432867818778, NA, NA, NA, 219.181826743558,
  240.822922257465, 557.16433909389, NA, 557.16433909389, 557.16433909389,
  NA, NA), sparse_data_own = c(TRUE, TRUE, TRUE, TRUE, TRUE, TRUE,
  TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE), n_procedures_ref = c(24L,
  24L, 24L, 24L, 0L, 0L, 0L, 16L, 15L, 1L, 0L, 8L, 8L, 0L, 0L),
    n_ssi_ref = c(24L, 16L, 8L, 0L, 0L, 0L, 0L, 16L, 15L, 1L,
    0L, 8L, 8L, 0L, 0L), n_present_at_surgery_ref = c(0L, 0L,
    0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L), pooled_ref = c(100,
    66.6666666666667, 33.3333333333333, 0, NA, NA, NA, 100, 100,
    100, NA, 100, 100, NA, NA), ci_lower_ref = c(62.3254452279418,
    36.7703907954332, 13.5930963878984, 0, NA, NA, NA, 54.0167520901663,
    52.5200363615305, 2.53178079842899, NA, 34.6725544152801,
    34.6725544152801, NA, NA), ci_upper_ref = c(152.052293200676,
    111.140317857753, 68.0805259081552, 15.3703310588081, NA,
    NA, NA, 169.248656093233, 172.682019155581, 557.16433909389,
    NA, 224.928568574558, 224.928568574558, NA, NA), sparse_data_ref = c(FALSE,
    TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE,
    TRUE, TRUE, TRUE, TRUE)), row.names = c(NA, -15L), class = c("neoipcr_tbl_ssi",
  "tbl_df", "tbl", "data.frame"))
}

# The join of the department's dataset alone, as `get_benchmark_data(own = …)`
# hands it over where no reference stood beside it: the department's measures
# under `_own` and no reference columns at all.
fixture_ssi_rate_benchmark_without_reference <- function() {
  structure(list(row_kind = c("overall", "depth", "depth", "depth",
  "group", "group", "group", "group", "stratum", "remainder", "group",
  "group", "remainder", "group", "group"), level = c(NA, "superficial_incisional",
  "deep_incisional", "organ_space", "neurosurgery", "cardiac_great_vessel_surgery",
  "non_cardiac_thoracic_surgery", "abdominal_surgery", "clean_contaminated",
  NA, "abdominal_wall_surgery", "inguinal_umbilical_hernia_repair",
  NA, "head_neck_upper_airway_surgery", "skin_soft_tissue_urogenital_surgery"
  ), parent_group = c(NA, NA, NA, NA, NA, NA, NA, NA, "abdominal_surgery",
  "abdominal_surgery", NA, NA, "inguinal_umbilical_hernia_repair",
  NA, NA), n_procedures_own = c(5L, 5L, 5L, 5L, 0L, 0L, 0L, 4L,
  3L, 1L, 0L, 1L, 1L, 0L, 0L), n_ssi_own = c(4L, 2L, 1L, 1L, 0L,
  0L, 0L, 3L, 2L, 1L, 0L, 1L, 1L, 0L, 0L), n_present_at_surgery_own = c(0L,
  0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L), pooled_own = c(80,
  40, 20, 20, NA, NA, NA, 75, 66.6666666666667, 100, NA, 100, 100,
  NA, NA), ci_lower_own = c(21.7973074725265, 4.8441855708793,
  0.506356159685798, 0.506356159685798, NA, NA, NA, 15.46680307239,
  8.07364261813217, 2.53178079842899, NA, 2.53178079842899, 2.53178079842899,
  NA, NA), ci_upper_own = c(204.831773508074, 144.493753354479,
  111.432867818778, 111.432867818778, NA, NA, NA, 219.181826743558,
  240.822922257465, 557.16433909389, NA, 557.16433909389, 557.16433909389,
  NA, NA), sparse_data_own = c(TRUE, TRUE, TRUE, TRUE, TRUE, TRUE,
  TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE)), row.names = c(NA,
  -15L), class = c("neoipcr_tbl_ssi", "tbl_df", "tbl", "data.frame"
  ))
}
