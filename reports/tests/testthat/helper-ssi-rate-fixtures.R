# The SSI rate table shapes as neoipcr returns them, for the render tests of
# both reports' `_tbl-ssi-rate-per-100-procedures.qmd`. The literals are
# `dput()` output of tables the engine built for synthetic imports, kept byte
# for byte as `dput()` emitted them. They were verified against neoipcr at
# commit 158dabe963b283c455b6ace2e5823c54c6dd5afd (`upstream/main`), which
# carries `get_ssi_rate_table()`, `get_ref_ssi_rate_table()`, and the
# benchmark join of this table. The render tests read these literals and call
# no engine function, so they pass at any install; the commit
# `reports/tests/fixtures/neoipcr-commit` pins the setup action's install,
# this header's commit records where the shapes were read, and the two move
# independently.
#
# The two reference shapes come from two imports the engine's own test
# builders build. `make_ssi_rate_quartiles_test_ds()` stands behind the
# quartiles shape: six departments of five closed class II abdominal
# procedures each and 0, 1, 2, 2, 2, and 1 site infections, so every
# department reaches the five-procedure minimum and the overall row carries
# the visible quartiles over all six. `make_pool_ds()` stands behind the
# pooled shape: neurosurgery's sixteen open procedures over abdominal's ten
# and inguinal's six across three departments and five superficial site
# infections, so the two thin groups pool into the one row of §13.10.2
# item 3, the member rows stand blanked at NA figures, and §13.1.1's display
# test hides the overall row's quartiles. The department import behind the
# benchmark shapes holds six completed stays over three departments, one
# abdominal procedure per stratum — class II closed, class III closed, class
# IV closed, class I with implant, and class I closed — and one inguinal
# class I remainder, every stay carrying a deep site infection dated five
# days after its procedure and every form the pipeline reads standing.
#
# The benchmark shapes are `get_benchmark_data()` output, suffixing and all:
# the keys `row_kind`, `level`, and `parent_group` stay bare, every measure
# takes the dataset's suffix, and the rows stand over both sides' union — a
# row one side lacks leaves that side's columns NA. The not-comparable pair
# shows the join where the reference dataset's stamp of this table is
# missing, which the engine's stamp tests induce by dropping the table's row
# from the dataset's `metadata$rate_definitions`: the department's rows
# stand with every reference column NA, and the record names the table and
# the dataset. The quartiles stand for the overall row alone; every other
# row stores its quartile columns as NA, reference edition included. A pooled
# row of §13.10.2 item 3 stands on the reference side of the join alone:
# neoipcr builds pooled rows in the reference table's pass alone and the
# department's pass stores none, so the pooled row's `_own` figures stand NA.
#
# To regenerate, run a test file inside the engine package's
# `tests/testthat` at that commit: the synthetic import builders are testthat
# helpers that reach package internals, so the capture has to run under the
# package's loader, not a bare script. `dput()` the tables, replace the
# literals, and keep this header's commit with them. The rule against
# shaping a fixture by hand holds for what the engine builds: the table
# files read exactly what the engine builds, and a hand-built shape hides a
# rename the tables would trip on.

# The reference edition's table for the quartiles import above: the overall
# row and the clean-contaminated stratum row carry the figures, the quartiles
# and their order-statistic limits stand on the overall row alone, the empty
# groups stand at no rate, and the depth rows print a rate with no interval.
fixture_ssi_rate_reference <- function() {
  structure(list(row_kind = c("overall", "depth", "depth", "depth",
  "group", "group", "group", "group", "stratum", "group", "group",
  "group", "group"), level = c(NA, "superficial_incisional", "deep_incisional",
  "organ_space", "neurosurgery", "cardiac_great_vessel_surgery",
  "non_cardiac_thoracic_surgery", "abdominal_surgery", "clean_contaminated",
  "abdominal_wall_surgery", "inguinal_umbilical_hernia_repair",
  "head_neck_upper_airway_surgery", "skin_soft_tissue_urogenital_surgery"
  ), parent_group = c(NA, NA, NA, NA, NA, NA, NA, NA, "abdominal_surgery",
  NA, NA, NA, NA), n_procedures = c(30L, 30L, 30L, 30L, 0L, 0L,
  0L, 30L, 30L, 0L, 0L, 0L, 0L), n_ssi = c(8L, 8L, 0L, 0L, 0L,
  0L, 0L, 8L, 8L, 0L, 0L, 0L, 0L), n_present_at_surgery = c(0L,
  0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L), pooled = c(26.6666666666667,
  26.6666666666667, 0, 0, NA, NA, NA, 26.6666666666667, 26.6666666666667,
  NA, NA, NA, NA), ci_lower = c(8.20697767938195, 8.20697767938195,
  NA, NA, NA, NA, NA, 8.20697767938195, 8.20697767938195, NA, NA,
  NA, NA), ci_upper = c(64.0732663710708, 64.0732663710708, NA,
  NA, NA, NA, NA, 64.0732663710708, 64.0732663710708, NA, NA, NA,
  NA), sparse_data = c(TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE,
  TRUE, TRUE, TRUE, TRUE, TRUE, TRUE), design_effect = c(1.6252461478499,
  1.6252461478499, NA, NA, NA, NA, NA, 1.6252461478499, 1.6252461478499,
  NA, NA, NA, NA), q1 = c(20, NA, NA, NA, NA, NA, NA, NA, NA, NA,
  NA, NA, NA), q2 = c(30, NA, NA, NA, NA, NA, NA, NA, NA, NA, NA,
  NA, NA), q3 = c(40, NA, NA, NA, NA, NA, NA, NA, NA, NA, NA, NA,
  NA), q1_ci_lower = c(NA_real_, NA_real_, NA_real_, NA_real_,
  NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
  NA_real_, NA_real_), q1_ci_upper = c(40, NA, NA, NA, NA, NA,
  NA, NA, NA, NA, NA, NA, NA), q2_ci_lower = c(NA_real_, NA_real_,
  NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
  NA_real_, NA_real_, NA_real_, NA_real_), q2_ci_upper = c(NA_real_,
  NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
  NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_
  ), q3_ci_lower = c(20, NA, NA, NA, NA, NA, NA, NA, NA, NA, NA,
  NA, NA), q3_ci_upper = c(NA_real_, NA_real_, NA_real_, NA_real_,
  NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
  NA_real_, NA_real_, NA_real_, NA_real_), quartile_departments = c(6L,
  NA, NA, NA, NA, NA, NA, NA, NA, NA, NA, NA, NA), pooled_groups = c(NA_character_,
  NA_character_, NA_character_, NA_character_, NA_character_, NA_character_,
  NA_character_, NA_character_, NA_character_, NA_character_, NA_character_,
  NA_character_, NA_character_)), row.names = c(NA, -13L), class = c("neoipcr_tbl_ssi_ref",
  "neoipcr_tbl_ssi", "tbl_df", "tbl", "data.frame"))
}

# The reference edition's table for the pooled import above: the pooled row
# of §13.10.2 item 3 names the two pooled groups in `pooled_groups`, the
# pooled members' rows stand blanked at NA figures, the open neurosurgery
# row and the overall row carry their figures, and the overall row's
# quartiles stand hidden at NA over the three departments counted for them.
fixture_ssi_rate_reference_pooled <- function() {
  structure(list(row_kind = c("overall", "depth", "depth", "depth",
  "group", "remainder", "group", "group", "pooled", "group", "remainder",
  "group", "group", "remainder", "group", "group"), level = c(NA,
  "superficial_incisional", "deep_incisional", "organ_space", "neurosurgery",
  NA, "cardiac_great_vessel_surgery", "non_cardiac_thoracic_surgery",
  NA, "abdominal_surgery", NA, "abdominal_wall_surgery", "inguinal_umbilical_hernia_repair",
  NA, "head_neck_upper_airway_surgery", "skin_soft_tissue_urogenital_surgery"
  ), parent_group = c(NA, NA, NA, NA, NA, "neurosurgery", NA, NA,
  NA, NA, "abdominal_surgery", NA, NA, "inguinal_umbilical_hernia_repair",
  NA, NA), n_procedures = c(32L, 32L, 32L, 32L, 16L, 16L, 0L, 0L,
  16L, NA, NA, 0L, NA, NA, 0L, 0L), n_ssi = c(5L, 5L, 0L, 0L, 0L,
  0L, 0L, 0L, 5L, NA, NA, 0L, NA, NA, 0L, 0L), n_present_at_surgery = c(0L,
  0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, NA, NA, 0L, NA, NA, 0L, 0L),
    pooled = c(15.625, 15.625, 0, 0, 0, 0, NA, NA, 31.25, NA,
    NA, NA, NA, NA, NA, NA), ci_lower = c(0.310364967767569,
    0.310364967767569, NA, NA, NA, NA, NA, NA, 0.283430362724515,
    NA, NA, NA, NA, NA, NA, NA), ci_upper = c(91.6439635774605,
    91.6439635774605, NA, NA, NA, NA, NA, NA, 212.441539112128,
    NA, NA, NA, NA, NA, NA, NA), sparse_data = c(TRUE, TRUE,
    TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, NA, NA, TRUE, NA,
    NA, TRUE, TRUE), design_effect = c(1.08282173314568, 1.08282173314568,
    NA, NA, NA, NA, NA, NA, 1.18264372399183, NA, NA, NA, NA,
    NA, NA, NA), q1 = c(NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_
    ), q2 = c(NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_), q3 = c(NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_), q1_ci_lower = c(NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_), q1_ci_upper = c(NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_), q2_ci_lower = c(NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_), q2_ci_upper = c(NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_), q3_ci_lower = c(NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_), q3_ci_upper = c(NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_), quartile_departments = c(3L,
    NA, NA, NA, NA, NA, NA, NA, NA, NA, NA, NA, NA, NA, NA, NA
    ), pooled_groups = c(NA, NA, NA, NA, NA, NA, NA, NA, "abdominal_surgery,inguinal_umbilical_hernia_repair",
    NA, NA, NA, NA, NA, NA, NA)), row.names = c(NA, -16L), class = c("neoipcr_tbl_ssi_ref",
  "neoipcr_tbl_ssi", "tbl_df", "tbl", "data.frame"))
}

# The benchmark join of the stratum import with the quartiles import, as
# `get_benchmark_data()` hands it over: every stratum of §13.10.2 item 4
# stands under abdominal surgery with the department's figures — the
# clean-contaminated row carries reference figures beside them, the other
# three strata stand with the reference's columns NA — the reference side's
# overall row carries its quartiles, and the inguinal remainder stands with
# no reference counterpart.
fixture_ssi_rate_benchmark <- function() {
  structure(list(row_kind = c("overall", "depth", "depth", "depth",
  "group", "group", "group", "group", "stratum", "stratum", "stratum",
  "stratum", "group", "group", "remainder", "group", "group"),
    level = c(NA, "superficial_incisional", "deep_incisional",
    "organ_space", "neurosurgery", "cardiac_great_vessel_surgery",
    "non_cardiac_thoracic_surgery", "abdominal_surgery", "clean",
    "clean_with_implant", "clean_contaminated", "contaminated_or_dirty",
    "abdominal_wall_surgery", "inguinal_umbilical_hernia_repair",
    NA, "head_neck_upper_airway_surgery", "skin_soft_tissue_urogenital_surgery"
    ), parent_group = c(NA, NA, NA, NA, NA, NA, NA, NA, "abdominal_surgery",
    "abdominal_surgery", "abdominal_surgery", "abdominal_surgery",
    NA, NA, "inguinal_umbilical_hernia_repair", NA, NA), n_procedures_own = c(6L,
    6L, 6L, 6L, 0L, 0L, 0L, 5L, 1L, 1L, 1L, 2L, 0L, 1L, 1L, 0L,
    0L), n_ssi_own = c(6L, 0L, 6L, 0L, 0L, 0L, 0L, 5L, 1L, 1L,
    1L, 2L, 0L, 1L, 1L, 0L, 0L), n_present_at_surgery_own = c(0L,
    0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L,
    0L), pooled_own = c(100, 0, 100, 0, NA, NA, NA, 100, 100,
    100, 100, 100, NA, 100, 100, NA, NA), ci_lower_own = c(24.0620830734791,
    0, 24.0620830734791, 0, NA, NA, NA, 16.5531329862853, 2.53178079842899,
    2.53178079842899, 2.53178079842899, 2.64850060132783e-31,
    NA, 2.53178079842899, 2.53178079842899, NA, NA), ci_upper_own = c(272.17938248351,
    61.4813242352323, 272.17938248351, 61.4813242352323, NA,
    NA, NA, 320.81161947723, 557.16433909389, 557.16433909389,
    557.16433909389, 7960.52321737573, NA, 557.16433909389, 557.16433909389,
    NA, NA), sparse_data_own = c(TRUE, TRUE, TRUE, TRUE, TRUE,
    TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE,
    TRUE, TRUE), n_procedures_ref = c(30L, 30L, 30L, 30L, 0L,
    0L, 0L, 30L, NA, NA, 30L, NA, 0L, 0L, NA, 0L, 0L), n_ssi_ref = c(8L,
    8L, 0L, 0L, 0L, 0L, 0L, 8L, NA, NA, 8L, NA, 0L, 0L, NA, 0L,
    0L), n_present_at_surgery_ref = c(0L, 0L, 0L, 0L, 0L, 0L,
    0L, 0L, NA, NA, 0L, NA, 0L, 0L, NA, 0L, 0L), pooled_ref = c(26.6666666666667,
    26.6666666666667, 0, 0, NA, NA, NA, 26.6666666666667, NA,
    NA, 26.6666666666667, NA, NA, NA, NA, NA, NA), ci_lower_ref = c(8.20697767938195,
    8.20697767938195, NA, NA, NA, NA, NA, 8.20697767938195, NA,
    NA, 8.20697767938195, NA, NA, NA, NA, NA, NA), ci_upper_ref = c(64.0732663710708,
    64.0732663710708, NA, NA, NA, NA, NA, 64.0732663710708, NA,
    NA, 64.0732663710708, NA, NA, NA, NA, NA, NA), sparse_data_ref = c(TRUE,
    TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, NA, NA, TRUE, NA,
    TRUE, TRUE, NA, TRUE, TRUE), design_effect_ref = c(1.6252461478499,
    1.6252461478499, NA, NA, NA, NA, NA, 1.6252461478499, NA,
    NA, 1.6252461478499, NA, NA, NA, NA, NA, NA), q1_ref = c(20,
    NA, NA, NA, NA, NA, NA, NA, NA, NA, NA, NA, NA, NA, NA, NA,
    NA), q2_ref = c(30, NA, NA, NA, NA, NA, NA, NA, NA, NA, NA,
    NA, NA, NA, NA, NA, NA), q3_ref = c(40, NA, NA, NA, NA, NA,
    NA, NA, NA, NA, NA, NA, NA, NA, NA, NA, NA), q1_ci_lower_ref = c(NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_), q1_ci_upper_ref = c(40,
    NA, NA, NA, NA, NA, NA, NA, NA, NA, NA, NA, NA, NA, NA, NA,
    NA), q2_ci_lower_ref = c(NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_), q2_ci_upper_ref = c(NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_), q3_ci_lower_ref = c(20, NA, NA, NA,
    NA, NA, NA, NA, NA, NA, NA, NA, NA, NA, NA, NA, NA), q3_ci_upper_ref = c(NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_), quartile_departments_ref = c(6L,
    NA, NA, NA, NA, NA, NA, NA, NA, NA, NA, NA, NA, NA, NA, NA,
    NA), pooled_groups_ref = c(NA_character_, NA_character_,
    NA_character_, NA_character_, NA_character_, NA_character_,
    NA_character_, NA_character_, NA_character_, NA_character_,
    NA_character_, NA_character_, NA_character_, NA_character_,
    NA_character_, NA_character_, NA_character_)), row.names = c(NA,
  -17L), class = c("neoipcr_tbl_ssi", "tbl_df", "tbl", "data.frame"
  ))
}

# The benchmark join of the pooled import against itself: the dataset
# edition forms no pool row, so the pooled row stands with the reference's
# figures only and names its members through `pooled_groups_ref`, and the
# pooled members' rows carry the department's figures beside blanked
# reference figures.
fixture_ssi_rate_benchmark_pooled <- function() {
  structure(list(row_kind = c("overall", "depth", "depth", "depth",
  "group", "remainder", "group", "group", "pooled", "group", "remainder",
  "group", "group", "remainder", "group", "group"), level = c(NA,
  "superficial_incisional", "deep_incisional", "organ_space", "neurosurgery",
  NA, "cardiac_great_vessel_surgery", "non_cardiac_thoracic_surgery",
  NA, "abdominal_surgery", NA, "abdominal_wall_surgery", "inguinal_umbilical_hernia_repair",
  NA, "head_neck_upper_airway_surgery", "skin_soft_tissue_urogenital_surgery"
  ), parent_group = c(NA, NA, NA, NA, NA, "neurosurgery", NA, NA,
  NA, NA, "abdominal_surgery", NA, NA, "inguinal_umbilical_hernia_repair",
  NA, NA), n_procedures_own = c(32L, 32L, 32L, 32L, 16L, 16L, 0L,
  0L, NA, 10L, 10L, 0L, 6L, 6L, 0L, 0L), n_ssi_own = c(5L, 5L,
  0L, 0L, 0L, 0L, 0L, 0L, NA, 3L, 3L, 0L, 2L, 2L, 0L, 0L), n_present_at_surgery_own = c(0L,
  0L, 0L, 0L, 0L, 0L, 0L, 0L, NA, 0L, 0L, 0L, 0L, 0L, 0L, 0L),
    pooled_own = c(15.625, 15.625, 0, 0, 0, 0, NA, NA, NA, 30,
    30, NA, 33.3333333333333, 33.3333333333333, NA, NA), ci_lower_own = c(4.78257077039393,
    4.78257077039393, 0, 0, 0, 0, NA, NA, NA, 4.33469890280812,
    4.33469890280812, NA, 1.31053338173854, 1.31053338173854,
    NA, NA), ci_upper_own = c(37.6531882161338, 37.6531882161338,
    11.527748294106, 11.527748294106, 23.0554965882121, 23.0554965882121,
    NA, NA, NA, 101.530303240079, 101.530303240079, NA, 167.750178884406,
    167.750178884406, NA, NA), sparse_data_own = c(TRUE, TRUE,
    TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, NA, TRUE, TRUE, TRUE,
    TRUE, TRUE, TRUE, TRUE), n_procedures_ref = c(32L, 32L, 32L,
    32L, 16L, 16L, 0L, 0L, 16L, NA, NA, 0L, NA, NA, 0L, 0L),
    n_ssi_ref = c(5L, 5L, 0L, 0L, 0L, 0L, 0L, 0L, 5L, NA, NA,
    0L, NA, NA, 0L, 0L), n_present_at_surgery_ref = c(0L, 0L,
    0L, 0L, 0L, 0L, 0L, 0L, 0L, NA, NA, 0L, NA, NA, 0L, 0L),
    pooled_ref = c(15.625, 15.625, 0, 0, 0, 0, NA, NA, 31.25,
    NA, NA, NA, NA, NA, NA, NA), ci_lower_ref = c(0.310364967767569,
    0.310364967767569, NA, NA, NA, NA, NA, NA, 0.283430362724515,
    NA, NA, NA, NA, NA, NA, NA), ci_upper_ref = c(91.6439635774605,
    91.6439635774605, NA, NA, NA, NA, NA, NA, 212.441539112128,
    NA, NA, NA, NA, NA, NA, NA), sparse_data_ref = c(TRUE, TRUE,
    TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, NA, NA, TRUE, NA,
    NA, TRUE, TRUE), design_effect_ref = c(1.08282173314568,
    1.08282173314568, NA, NA, NA, NA, NA, NA, 1.18264372399183,
    NA, NA, NA, NA, NA, NA, NA), q1_ref = c(NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_), q2_ref = c(NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_), q3_ref = c(NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_
    ), q1_ci_lower_ref = c(NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_
    ), q1_ci_upper_ref = c(NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_
    ), q2_ci_lower_ref = c(NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_
    ), q2_ci_upper_ref = c(NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_
    ), q3_ci_lower_ref = c(NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_
    ), q3_ci_upper_ref = c(NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_
    ), quartile_departments_ref = c(3L, NA, NA, NA, NA, NA, NA,
    NA, NA, NA, NA, NA, NA, NA, NA, NA), pooled_groups_ref = c(NA,
    NA, NA, NA, NA, NA, NA, NA, "abdominal_surgery,inguinal_umbilical_hernia_repair",
    NA, NA, NA, NA, NA, NA, NA)), row.names = c(NA, -16L), class = c("neoipcr_tbl_ssi",
  "tbl_df", "tbl", "data.frame"))
}

# The join of the department's dataset alone, as `get_benchmark_data(own =
# …)` hands it over where no reference stood beside it: the department's
# measures under `_own` and no reference columns at all.
fixture_ssi_rate_benchmark_without_reference <- function() {
  structure(list(row_kind = c("overall", "depth", "depth", "depth",
  "group", "group", "group", "group", "stratum", "stratum", "stratum",
  "stratum", "group", "group", "remainder", "group", "group"),
    level = c(NA, "superficial_incisional", "deep_incisional",
    "organ_space", "neurosurgery", "cardiac_great_vessel_surgery",
    "non_cardiac_thoracic_surgery", "abdominal_surgery", "clean",
    "clean_with_implant", "clean_contaminated", "contaminated_or_dirty",
    "abdominal_wall_surgery", "inguinal_umbilical_hernia_repair",
    NA, "head_neck_upper_airway_surgery", "skin_soft_tissue_urogenital_surgery"
    ), parent_group = c(NA, NA, NA, NA, NA, NA, NA, NA, "abdominal_surgery",
    "abdominal_surgery", "abdominal_surgery", "abdominal_surgery",
    NA, NA, "inguinal_umbilical_hernia_repair", NA, NA), n_procedures_own = c(6L,
    6L, 6L, 6L, 0L, 0L, 0L, 5L, 1L, 1L, 1L, 2L, 0L, 1L, 1L, 0L,
    0L), n_ssi_own = c(6L, 0L, 6L, 0L, 0L, 0L, 0L, 5L, 1L, 1L,
    1L, 2L, 0L, 1L, 1L, 0L, 0L), n_present_at_surgery_own = c(0L,
    0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L,
    0L), pooled_own = c(100, 0, 100, 0, NA, NA, NA, 100, 100,
    100, 100, 100, NA, 100, 100, NA, NA), ci_lower_own = c(24.0620830734791,
    0, 24.0620830734791, 0, NA, NA, NA, 16.5531329862853, 2.53178079842899,
    2.53178079842899, 2.53178079842899, 2.64850060132783e-31,
    NA, 2.53178079842899, 2.53178079842899, NA, NA), ci_upper_own = c(272.17938248351,
    61.4813242352323, 272.17938248351, 61.4813242352323, NA,
    NA, NA, 320.81161947723, 557.16433909389, 557.16433909389,
    557.16433909389, 7960.52321737573, NA, 557.16433909389, 557.16433909389,
    NA, NA), sparse_data_own = c(TRUE, TRUE, TRUE, TRUE, TRUE,
    TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE,
    TRUE, TRUE)), row.names = c(NA, -17L), class = c("neoipcr_tbl_ssi",
  "tbl_df", "tbl", "data.frame"))
}

# The join where the reference dataset carries no stamp of this table — its
# `metadata$rate_definitions` row dropped, as the engine's stamp tests do:
# the department's rows stand and every reference column is NA, though the
# reference dataset holds the figures.
fixture_ssi_rate_not_comparable <- function() {
  structure(list(row_kind = c("overall", "depth", "depth", "depth",
  "group", "group", "group", "group", "stratum", "stratum", "stratum",
  "stratum", "group", "group", "remainder", "group", "group"),
    level = c(NA, "superficial_incisional", "deep_incisional",
    "organ_space", "neurosurgery", "cardiac_great_vessel_surgery",
    "non_cardiac_thoracic_surgery", "abdominal_surgery", "clean",
    "clean_with_implant", "clean_contaminated", "contaminated_or_dirty",
    "abdominal_wall_surgery", "inguinal_umbilical_hernia_repair",
    NA, "head_neck_upper_airway_surgery", "skin_soft_tissue_urogenital_surgery"
    ), parent_group = c(NA, NA, NA, NA, NA, NA, NA, NA, "abdominal_surgery",
    "abdominal_surgery", "abdominal_surgery", "abdominal_surgery",
    NA, NA, "inguinal_umbilical_hernia_repair", NA, NA), n_procedures_own = c(6L,
    6L, 6L, 6L, 0L, 0L, 0L, 5L, 1L, 1L, 1L, 2L, 0L, 1L, 1L, 0L,
    0L), n_ssi_own = c(6L, 0L, 6L, 0L, 0L, 0L, 0L, 5L, 1L, 1L,
    1L, 2L, 0L, 1L, 1L, 0L, 0L), n_present_at_surgery_own = c(0L,
    0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L, 0L,
    0L), pooled_own = c(100, 0, 100, 0, NA, NA, NA, 100, 100,
    100, 100, 100, NA, 100, 100, NA, NA), ci_lower_own = c(24.0620830734791,
    0, 24.0620830734791, 0, NA, NA, NA, 16.5531329862853, 2.53178079842899,
    2.53178079842899, 2.53178079842899, 2.64850060132783e-31,
    NA, 2.53178079842899, 2.53178079842899, NA, NA), ci_upper_own = c(272.17938248351,
    61.4813242352323, 272.17938248351, 61.4813242352323, NA,
    NA, NA, 320.81161947723, 557.16433909389, 557.16433909389,
    557.16433909389, 7960.52321737573, NA, 557.16433909389, 557.16433909389,
    NA, NA), sparse_data_own = c(TRUE, TRUE, TRUE, TRUE, TRUE,
    TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE, TRUE,
    TRUE, TRUE), n_procedures_ref = c(NA_integer_, NA_integer_,
    NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_,
    NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_,
    NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_
    ), n_ssi_ref = c(NA_integer_, NA_integer_, NA_integer_, NA_integer_,
    NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_,
    NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_,
    NA_integer_, NA_integer_, NA_integer_), n_present_at_surgery_ref = c(NA_integer_,
    NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_,
    NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_,
    NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_,
    NA_integer_), pooled_ref = c(NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_), ci_lower_ref = c(NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_), ci_upper_ref = c(NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_), sparse_data_ref = c(NA,
    NA, NA, NA, NA, NA, NA, NA, NA, NA, NA, NA, NA, NA, NA, NA,
    NA), design_effect_ref = c(NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_), q1_ref = c(NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_), q2_ref = c(NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_), q3_ref = c(NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_), q1_ci_lower_ref = c(NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_), q1_ci_upper_ref = c(NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_), q2_ci_lower_ref = c(NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_), q2_ci_upper_ref = c(NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_), q3_ci_lower_ref = c(NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_), q3_ci_upper_ref = c(NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, NA_real_,
    NA_real_, NA_real_, NA_real_, NA_real_), quartile_departments_ref = c(NA_integer_,
    NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_,
    NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_,
    NA_integer_, NA_integer_, NA_integer_, NA_integer_, NA_integer_,
    NA_integer_), pooled_groups_ref = c(NA_character_, NA_character_,
    NA_character_, NA_character_, NA_character_, NA_character_,
    NA_character_, NA_character_, NA_character_, NA_character_,
    NA_character_, NA_character_, NA_character_, NA_character_,
    NA_character_, NA_character_, NA_character_)), row.names = c(NA,
  -17L), class = c("neoipcr_tbl_ssi", "tbl_df", "tbl", "data.frame"
  ))
}

# The record `get_benchmark_data()` writes into `not_comparable` for the
# join above, naming the table and the dataset whose stamp was missing.
fixture_ssi_rate_not_comparable_record <- function() {
  structure(list(table = "ssi_rate_table", dataset = "ref"), row.names = c(NA,
  -1L), class = c("tbl_df", "tbl", "data.frame"))
}

# The withheld index the reference builder recorded for the pooled import
# above, `dput()`ed in the same capture run as its table: four whole-row
# marks naming the abdominal and inguinal procedure groups and their
# remainders by the row's public triple, the figures of exactly those rows
# blanked in the table. It is the shape both reports' withheld readings
# consume: as the reference dataset's own `withheld` slot, and under the
# joined benchmark's `withheld` entry for its reference side.
fixture_ssi_rate_withheld_index <- function() {
  structure(list(cell = c(1L, 1L, 1L, 2L, 2L, 2L, 3L, 3L, 3L, 4L,
  4L, 4L), table = c("ssi_rate_table", "ssi_rate_table", "ssi_rate_table",
  "ssi_rate_table", "ssi_rate_table", "ssi_rate_table", "ssi_rate_table",
  "ssi_rate_table", "ssi_rate_table", "ssi_rate_table", "ssi_rate_table",
  "ssi_rate_table"), part = c("", "", "", "", "", "", "", "", "",
  "", "", ""), key_column = c("row_kind", "level", "parent_group",
  "row_kind", "level", "parent_group", "row_kind", "level", "parent_group",
  "row_kind", "level", "parent_group"), key_value = c("group",
  "abdominal_surgery", NA, "remainder", NA, "abdominal_surgery",
  "group", "inguinal_umbilical_hernia_repair", NA, "remainder",
  NA, "inguinal_umbilical_hernia_repair")), row.names = c(NA, -12L
  ), class = c("tbl_df", "tbl", "data.frame"))
}
