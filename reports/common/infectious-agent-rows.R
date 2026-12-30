# Row identity for the infectious-agent tables neoipcr's engine returns.
#
# The reports' outlier texts and their overview counts name the rows of those
# tables. A printed label is no key: `group` holds the English name of a node,
# which a later release of the infectious-agent list can rename, while
# `node_id` is the key the engine keeps for the node across releases. These
# functions give every reportable row a key and give a key back the label the
# table prints.
#
# A row's identity is its `node_id`. Two kinds of row need more than that:
# a Total row carries no `node_id` at all and takes `total`; and a row of a
# resistance table repeats its `node_id` in every category's block that holds
# its node, so its identity carries the resistance category beside it,
# `<abr>:<node_id>` and `<abr>:total`. The engine builds the tables so that
# every identity is unique within a table (neoipcr's `API-DESIGN.md` §13.8.2);
# an identity that names no row or more than one is a mismatch between the
# reports and the engine, and is refused rather than resolved to a first match.

# True where the infectious-agent table the report will render comes from the
# classification engine. `slots` are the slot names the table tries, in the
# order it tries them, and the first that exists is the one it renders. Rows
# keyed by `node_id` are the engine's; rows keyed
# by their printed label come from the taxonomy that preceded it. The report
# setups compute this before including the files that print the engine's or
# the earlier definition of a measure.
ia_engine_table <- function(data, slots) {
  for (slot in slots) {
    tbl <- data[[slot]]
    if (!is.null(tbl)) return("node_id" %in% names(tbl))
  }
  FALSE
}

# The name of the slot an infectious-agent table renders from, or NULL where
# the dataset carries none of its slots: the first slot that exists is the one
# the table renders, the same reading `ia_engine_table` and the table chunks
# make. A text that speaks of one of these tables asks its slot through this
# one place, so that no text names a slot the render would not read.
ia_stored_slot <- function(data, slots) {
  for (slot in slots) {
    if (!is.null(data[[slot]])) return(slot)
  }
  NULL
}

# The headings of the resistance categories in the tables that repeat their
# rows under each, by the engine's codes. The labels are Markdown.
ia_category_labels <- function(abr, sR) {
  labels <- c("3gcr" = sR$`3gcr_label`, car = sR$carbr_label,
              cor = sR$colr_label, mrsa = sR$mrsa_label, vre = sR$vre_label)
  unname(labels[as.character(abr)])
}

# The lower-cased form of an identity. The locale-aware `tolower()` must not
# fold identifiers: its case tables are the platform's, and a Turkish casing
# would map the capital I to a dotless letter, leaving an identity like
# `NeoIPC|63` under a key no ASCII literal names. Every site that folds these
# identifiers — the label map, the lookups here, and the outlier framework's
# state map — goes through this one ASCII-only mapping, so that one identity
# keeps one key everywhere.
ia_fold_identifier <- function(x) {
  chartr("ABCDEFGHIJKLMNOPQRSTUVWXYZ", "abcdefghijklmnopqrstuvwxyz", x)
}

# The identity of every row of `table_data`, in the table's own order.
ia_row_identities <- function(table_data) {
  ids <- if ("node_id" %in% names(table_data)) {
    as.character(table_data$node_id)
  } else {
    rep(NA_character_, nrow(table_data))
  }
  ids[is.na(ids)] <- "total"
  if ("abr" %in% names(table_data)) {
    ids <- paste0(as.character(table_data$abr), ":", ids)
  }
  ids
}

# True for the table's Total, or the Total of each resistance category's
# block. The engine's tables name it by its identity.
# NEOIPC-PERMANENT(dataset-format): never drop the label branch. A dataset
# stored before the engine arrived names the row by its English label alone,
# and outlives every release.
ia_total_rows <- function(table_data) {
  if ("node_id" %in% names(table_data)) {
    return(grepl("(^|:)total$",
                 ia_fold_identifier(ia_row_identities(table_data))))
  }
  as.character(table_data$group) == "Total"
}

# True for a row that counts the infections with an infectious agent of which
# few of the reference's departments found any: the last one beneath a node, or
# at the end of the table. It holds their number and no other figure.
# NEOIPC-PERMANENT(dataset-format): a dataset of neoipcr 0.0.0.9008 has a row
# for every infectious agent instead, and outlives every release.
ia_not_shown_rows <- function(table_data) {
  if (!"node_id" %in% names(table_data)) {
    return(rep(FALSE, nrow(table_data)))
  }
  endsWith(ia_row_identities(table_data), "~not_shown")
}

# Which source of the reports' closing section each row takes its name from, by
# the ids of that section: "neoipc_list" for a reporting group of the NeoIPC list
# of infectious agents, those by Gram reaction and oxygen requirement included,
# and "lpsn", "mycobank", or "ictv" for a name of theirs at any rank. NA is a row
# without one: the Total, the row of `ia_not_shown_rows()`, and a node that the
# NeoIPC list places among the ranks itself, such as a species complex. A node's
# identity begins with its source, `LPSN|genus/serratia`; a group's is its key.
# NEOIPC-PERMANENT(dataset-format): a dataset of neoipcr 0.0.0.9008 has no such
# identities and outlives every release. Its rows go down to the species, each
# with its path from the domain, or from the resistance category, which bacteria
# alone have.
ia_row_sources <- function(table_data) {
  if (!"node_id" %in% names(table_data)) {
    path <- as.character(table_data$.ontology_path)
    if (length(path) == 0L) {
      return(rep(NA_character_, nrow(table_data)))
    }
    domain <- sub("\\|.*$", "", path)
    sources <- ifelse(
      domain == "Viruses", "ictv",
      ifelse(grepl("(^|\\|)Fungi(\\||$)", path), "mycobank",
             ifelse(domain %in% c("", "Eukaryota"), NA_character_, "lpsn")))
    sources[as.character(table_data$taxon) %in% "none"] <- NA_character_
    return(sources)
  }
  ids <- as.character(table_data$node_id)
  sources <- unname(c(LPSN = "lpsn", MycoBank = "mycobank", ICTV = "ictv")[
    sub("\\|.*$", "", ids)])
  group <- is.na(sources) & !startsWith(ids, "NeoIPC|")
  sources[which(group)] <- "neoipc_list"
  sources[ia_total_rows(table_data) | ia_not_shown_rows(table_data)] <-
    NA_character_
  sources
}

# Whether a table prints names from the sources of the NeoIPC list, and not its
# reporting groups alone.
ia_prints_names <- function(table_data) {
  !"node_id" %in% names(table_data) ||
    any(ia_row_sources(table_data) %in% c("lpsn", "mycobank", "ictv"))
}

# The names the tables print for their rows. A dataset names every row in
# English whatever the report's language is, so the Total and the rows of
# `ia_not_shown_rows()` take `total` and `not_shown`, the report's own words for
# them, and every other row its name in `translated`, the names of the
# infectious agents that `read_list_names()` gives by their English ones. A name
# that has none there stays as the dataset has it. The table's own `group` stays
# English, since a row is matched with the reference's marks by it. A table that
# the calculation took every row out of has no names.
ia_printed_names <- function(table_data, total, not_shown = NULL,
                             translated = NULL) {
  labels <- as.character(table_data$group)
  if (length(translated) > 0L) {
    named <- ia_listed_names(table_data)
    residual <- which(named != labels)
    labels <- names_in_language(named, named, translated)
    labels[residual] <- paste(labels[residual], "n.o.s.")
  }
  labels[ia_total_rows(table_data)] <- total
  if (!is.null(not_shown))
    labels[ia_not_shown_rows(table_data)] <- not_shown
  labels
}

# The printed label of every row, under the lowercased identity by which the
# state maps of the outlier framework know it, since the texts quote the table
# by these labels. `total` and `translated` are those of `ia_printed_names()`.
# NEOIPC-PERMANENT(dataset-format): a table from before the engine has no
# `node_id` and is known by its rows' English names, each behind its resistance
# category where the table has any, and it outlives every release.
ia_metric_labels <- function(table_data, total, translated = NULL) {
  identities <- if ("node_id" %in% names(table_data)) {
    ia_row_identities(table_data)
  } else if ("abr" %in% names(table_data)) {
    paste(table_data$abr, table_data$group, sep = ":")
  } else {
    as.character(table_data$group)
  }
  stats::setNames(
    ia_printed_names(table_data, total, translated = translated),
    ia_fold_identifier(identities))
}

# The English names under which the NeoIPC list has the rows. neoipcr names a
# residual row by the row above it (`paste(name, "n.o.s.")` in its
# `.infectious_agent_layout()`), and the notes beneath the tables explain the
# letters, which every language keeps.
ia_listed_names <- function(table_data) {
  sub(" n[.]o[.]s[.]$", "", as.character(table_data$group))
}

# Which rows stand under a name that the report translates. A scientific name is
# set in italics, and its translation, as "Bakterien" for the domain Bacteria, is
# none.
ia_translated_rows <- function(table_data, translated) {
  ia_listed_names(table_data) %in% names(translated)
}

# Whether any of `tables` prints such a name, each the rows of a table, or NULL
# for one that does not print.
ia_any_translated <- function(tables, translated) {
  any(vapply(Filter(Negate(is.null), tables),
             \(rows) any(ia_translated_rows(rows, translated)), logical(1)))
}

# The index of the one row of `table_data` whose identity is `identity`,
# matched without regard to case. An identity no row carries, or one more than
# one row carries, aborts: the outlier texts would otherwise drop a metric
# without a word, which is the defect this mechanism replaces.
ia_row_index <- function(table_data, identity, table_label = "table") {
  hits <- which(ia_fold_identifier(ia_row_identities(table_data)) ==
                  ia_fold_identifier(identity))
  if (length(hits) == 0L) {
    rlang::abort(c(
      paste0(
        "no row of the ", table_label,
        " carries the identity '", identity, "'."),
      i = paste0(
        "The engine builds every row of the released infectious-agent list's ",
        "classification; an identity the reports name must be a node of it.")))
  }
  if (length(hits) > 1L) {
    rlang::abort(c(
      paste0(
        "more than one row of the ", table_label,
        " carries the identity '", identity, "'."),
      i = paste0(
        "The engine gives every row of a table a unique identity ",
        "(neoipcr's API-DESIGN.md §13.8.2); a repeat is a broken table.")))
  }
  hits
}

# True where the table rendered under the given slot must carry the Partner
# Report's callout for rate definitions that differ: `get_benchmark_data()`
# stamps every infectious-agent table slot with its own rate-definition
# digest, and records under `not_comparable` exactly the slots it refused —
# the two versions of a table are refused separately, because a list release
# that only grew the full tree leaves the groups version comparable.
# NEOIPC-PERMANENT(dataset-format): never drop this. A stored reference
# dataset outlives every release, and one calculated under other definitions
# — including one old enough to carry no rate-definition stamps at all —
# cannot be compared with the department's, no matter how the reports evolve.
not_comparable_here <- function(slot, not_comparable) {
  slot %in% not_comparable
}

# The state of the first of `keys` the state map carries, or NULL. An
# infectious-agent metric is named by its engine identity, and by the printed
# label the reports keyed it by before the engine tables arrived: whichever of
# the two the table was built with is present, the other is not, and the
# interpretation reads the one that is. The state map folds its keys with
# `ia_fold_identifier()`, so the lookup folds the candidate keys alike. A
# table that the reference dataset lacks has an empty state map, which holds
# none of its rows.
first_state <- function(state_map, keys) {
  folded <- ia_fold_identifier(keys)
  hit <- folded[folded %in% names(state_map)]
  if (length(hit) == 0L) NULL else state_map[[hit[1]]]
}

# The engine's summary rows: the attribute value's `<attribute>|<key>`,
# which the released engine builds from exactly the Gram reaction and the
# oxygen requirement (its own `.is_summary_row` reads the attribute list
# bundled with the infectious-agent list). The shape test — level 1, no
# parent, no rank — stands beside the attribute so a node shaped like a
# summary row still has to be keyed as one. The case of the identifier
# tells nothing: the ontology holds a rankless tree top, `NeoIPC|100`
# "Viruses", which a pipe in the identifier or a lower-case letter would
# misjudge for a summary row. The two attributes are pinned to the
# released list; a list release that adds a third summary attribute widens
# this pair in the same change.
ia_summary_attributes <- c("gram_reaction", "oxygen_requirement")
ia_summary_rows <- function(table_data) {
  attribute <- sub("\\|.*$", "", as.character(table_data$node_id))
  attribute %in% ia_summary_attributes &
    table_data$level == 1L & is.na(table_data$parent_id) &
    is.na(table_data$rank)
}

# The note beneath the table of the infectious agents in infections on the
# summary rows, whose infections the groups' rows count again. It names them by
# the first and the last, as the table prints them, where rows of both
# attributes stand there. `summary` marks them among the rows of `table_data`,
# whose order is the table's, and `translated` is that of `ia_printed_names()`.
ia_summary_note <- function(table_data, summary, sR, translated = NULL) {
  rows <- which(summary)
  attributes <- sub("\\|.*$", "", as.character(table_data$node_id[rows]))
  if (!all(ia_summary_attributes %in% attributes))
    return(sR$summary_block_note_unnamed)
  labels <- ia_printed_names(table_data, sR$total,
                             translated = translated)[rows]
  interpolate_translation(sR$summary_block_note,
                          first = labels[[1L]],
                          last = labels[[length(labels)]])
}

# Which rows of a Partner Report's table of infectious agents the reference
# lacks, so that they hold no figure of it: fewer of its departments than its
# metadata ask for found an infectious agent of the row, or, in a table of
# resistances, one that the row's category applies to. `withheld_rows` and
# `withheld_columns` say what the reference withholds instead. Where that is the
# pooled figure of every row, no row counts as lacking: the reference has then
# taken rows out of the table as well, and many departments may have found an
# infectious agent of such a row (neoipcr's API-DESIGN.md, §13.10.4).
# NEOIPC-PERMANENT(dataset-format): a dataset of neoipcr 0.0.0.9008 states no
# such number of departments and lacks a row only where none found one, and it
# outlives every release.
reference_lacks_rows <- function(table_data, metadata, withheld_rows,
                                 withheld_columns) {
  if (is.null(metadata$infectious_agent_minimum_departments) ||
      withheld_columns[["pooled"]]) {
    return(rep(FALSE, nrow(table_data)))
  }
  few_resistant <- table_data[["resistant_in_few_departments_ref"]]
  lacking <- is.na(table_data$n_ref) & is.na(table_data$no_interval_ref) &
    !withheld_rows
  if (is.null(few_resistant)) lacking else lacking & !few_resistant %in% TRUE
}

# A built table with words in place of a reference's figure where only 1 or 2
# of its departments found the resistance of the row: the dataset gives no
# number of it there, and marks the row in `resistant_in_few_departments`. A
# resistance that no department found has its 0. `suffix` is what a join gave
# the reference's columns, and a row that the reference lacks there has no mark.
# `column` holds the figure. A dataset of neoipcr 0.0.0.9008 has no such column,
# and every number (NEOIPC-PERMANENT(dataset-format): it outlives every
# release).
few_departments_resistance <- function(gt_tbl, sR, suffix = "",
                                       column = sR$table_headers$pooled) {
  rows <- gt_tbl$`_data`[[paste0("resistant_in_few_departments", suffix)]]
  if (!any(rows %in% TRUE)) {
    return(gt_tbl)
  }
  gt_tbl |>
    gt::sub_missing(columns = tidyselect::all_of(column),
                    rows = rows %in% TRUE,
                    missing_text = sR$resistant_in_few_departments)
}

# The built table with the column of those words wide enough for them on one
# line, where any row has them: on two, they would make most rows of such a
# table twice as high. In the type of these tables, a character takes up to
# 0.72% of a portrait page's text width, and the space beside a column 3%.
room_for_few_departments <- function(gt_tbl, sR, suffix = "",
                                     column = sR$table_headers$pooled) {
  rows <- gt_tbl$`_data`[[paste0("resistant_in_few_departments", suffix)]]
  if (!any(rows %in% TRUE)) {
    return(gt_tbl)
  }
  widths <- column_widths(gt_tbl)
  least <- 3 + 0.72 * nchar(sR$resistant_in_few_departments)
  if (is.null(widths) || widths[[column]] >= least) {
    return(gt_tbl)
  }
  set_column_widths(
    gt_tbl, widen_columns(widths, names(widths) == column, least))
}

# The departments behind the quartiles of the table of the infectious agents in
# infections, as `contributors_statement()` takes them. A department enters the
# quartiles of a row by its infections with an identified infectious agent, and
# those of the Total by all its confirmed infections, so the Total has a clause
# of its own where its departments are not those of every other row. `labels`
# are the rows' as the table prints them, and `suffix` is what a join gave the
# reference's columns.
agent_quartile_measures <- function(table_data, labels, sR, suffix = "") {
  counts <- shown_quartile_departments(table_data, suffix)
  if (is.null(counts)) counts <- rep(NA_integer_, nrow(table_data))
  total <- ia_total_rows(table_data)
  entered <- unique(counts[!total & !is.na(counts)])
  rows <- list(rule = "count",
               units = sR$`tbl-agent-per-infection-rate`$sparse_units_engine,
               labels = labels[!total], counts = counts[!total])
  if (length(entered) == 1L && all(counts[total] %in% c(entered, NA))) {
    return(list(rows))
  }
  list(rows, list(measure = sR$total, rule = "count",
                  units = sR$contributors$unitsConfirmedInfections,
                  counts = counts[total]))
}

# The ranks whose rows the infectious-agent tables set in italics. A genus
# name is a Latin binomial's first word like a species' and stands italic
# beside it, and a subgenus no less.
ia_italic_ranks <- c(
  "Realm", "Domain", "Subkingdom", "Kingdom", "Phylum", "Subphylum",
  "Class", "Subclass", "Order", "Suborder", "Family", "Subfamily",
  "Genus", "Subgenus", "Species", "Subspecies", "Serotype", "Variety")

# The per-infection-agent table beside its infection-type columns is wider
# than the portrait page. In the PDF it takes a landscape page of its own,
# where its column widths fill the landscape text width together instead of
# running over the text block as their sum past 100 per cent does. Two parts
# of this stand here: the factor scaling a wide table's column widths to that
# width in the ratios the portrait page gave them, and the two fences that
# take whatever stands between them — the agent table with its notes, or the
# antibiotic table with the heading riding along — onto landscape pages of
# their own, which two macros of the PDF preamble set up.
# A page that is landscape itself keeps the running header and footer upright
# with it, which a page the viewer turns does not. The report files hand
# `cat()` the fences and read them from a guarded chunk of their own, so a
# section that renders portrait emits neither.

ia_landscape_scale <- function(...) {
  100 / sum(c(...))
}

# The fences stand as raw LaTeX blocks fenced for LaTeX alone, which pandoc
# passes to the LaTeX writer and drops for every other format; a portrait
# render never sees them. An open backtick stands built here rather than
# written out, so the string can stand inside a report's own R chunk of the
# very fence it carries.
ia_landscape_open <- function() {
  fence <- strrep("`", 3L)
  paste0("\n\n", fence, "{=latex}\n\\IAlandscapeBegin\n", fence, "\n\n")
}

ia_landscape_close <- function() {
  fence <- strrep("`", 3L)
  paste0("\n\n", fence, "{=latex}\n\\IAlandscapeEnd\n", fence, "\n\n")
}

# The guard of the fence chunks: whether the section's layout or flag, under
# the name it stands for in the report, calls for the landscape page. An
# absent one stands for portrait: the Reference state chunks stand behind a
# parameter, so a knit that takes the section out of the report never
# computes their layout or flag, and a knit of single chunks stops short of
# either report's; both must simply keep the page as it is. A guard may not
# raise an error: knitr evaluates the option expression before the chunk and
# aborts the whole render on an error there. The two fences of one section
# must answer this guard alike as well: open and close guards that differ let
# a render emit one fence without its pair, and an unmatched close fence
# would close a landscape page the render never opened.
ia_landscape_calls <- function(name) {
  if (!exists(name, envir = parent.frame(), inherits = TRUE)) {
    return(FALSE)
  }
  value <- get(name, envir = parent.frame(), inherits = TRUE)
  if (is.list(value)) isTRUE(value$landscape) else isTRUE(value)
}

# The printed labels of the engine's deeper tree rows, with one en space
# (U+2002) added per level before them. `gt::tab_stub_indent()` caps its
# per-level indent at five levels, so a row of level 6 or deeper would
# otherwise print at level 5's indent alike; the en space rides along with the
# label through `fmt_markdown()`, which passes it to the rendered text in both
# the HTML and the LaTeX output. gt's own per-level step is five pixels
# (`stub.indent_length`, 3.75 points in the LaTeX output); an en space is half
# the cell's font size, so at the rendered fonts of these tables — ten to
# twelve pixels in HTML, eight to nine points in LaTeX, as
# `compute_col_widths()` sizes them — it steps within about a pixel of gt's,
# close enough that the indent past the cap reads continuous with the levels
# below it.
ia_indent_labels <- function(labels, levels) {
  extra <- ifelse(is.na(levels), 0L, as.integer(pmax(levels - 5L, 0L)))
  paste0(strrep("\u2002", extra), labels)
}

# The table with the rows of `ia_not_shown_rows()`, which `rows` marks, held to
# the row above each in the PDF: the name of such a row does not say which
# infectious agents it counts, so that nobody could read it at the head of a
# page. reports/filters/keep-tables-whole.lua finds the word that this puts
# behind the name, and divides no table above it; LaTeX prints nothing for it.
ia_hold_to_row_above <- function(gt_tbl, rows) {
  if (!knitr::is_latex_output() || !any(rows)) {
    return(gt_tbl)
  }
  gt::text_transform(
    gt_tbl, locations = gt::cells_stub(rows = which(rows)),
    fn = function(name) paste0(name, "\\neoipcwithabove{}"))
}

# True for the residual (`~n.o.s.`) rows that stand above the genus: the
# engine gives a residual row no rank of its own, and its `parent_id` names
# the node it gathers the unlisted agents of. A node at or below the genus is
# what the `nos_footnote` explains, so only a node above the genus earns the
# `residual_above_genus_footnote`. Rank alone does not tell: the
# classification's groups carry the rank "Group" wherever the list places
# them, a group within the genus *Staphylococcus* among them, so a parent of
# that rank is judged by its own
# parent, and the walk up the chain reads the node's path. Where the table
# carries no row for a node, the path word of its own identifier decides,
# which only some identifier sources carry.
ia_above_genus <- function(table_data, node_ids, residual) {
  at_or_below_genus <- c("Genus", "Subgenus", "Species", "Subspecies",
                         "Serotype", "Variety")
  known <- !is.na(node_ids)
  rank_by_node <- stats::setNames(
    as.character(table_data$rank)[known], node_ids[known])
  parent_by_node <- stats::setNames(
    as.character(table_data$parent_id)[known], node_ids[known])
  above <- rep(FALSE, nrow(table_data))
  rows <- which(!is.na(residual) & residual)
  for (row in rows) {
    node <- as.character(table_data$parent_id[row])
    verdict <- NA
    steps <- 0L
    while (is.na(verdict) && !is.na(node) && nzchar(node) &&
           steps <= nrow(table_data)) {
      rank <- unname(rank_by_node[node])
      if (!(node %in% names(rank_by_node))) {
        # No row of this table carries the node; its identifier's own path
        # word, where the source gives one, is all that is left to read.
        verdict <- !grepl("\\|(genus|subgenus|species|subspecies|serotype|variety)/",
                          node)
      } else if (!is.na(rank) && nzchar(rank)) {
        if (rank %in% at_or_below_genus) {
          verdict <- FALSE
        } else if (!identical(rank, "Group")) {
          verdict <- TRUE
        }
      }
      if (is.na(verdict)) {
        parent <- unname(parent_by_node[node])
        if (is.na(parent) || !nzchar(parent)) {
          verdict <- !grepl(
            "\\|(genus|subgenus|species|subspecies|serotype|variety)/", node)
        } else {
          node <- parent
        }
      }
      steps <- steps + 1L
    }
    if (is.na(verdict)) {
      # The chain ran out without a rank: the residual's own identifier
      # repeats its node's path, which settles it where the source gives one.
      verdict <- !grepl("\\|(genus|subgenus|species|subspecies|serotype|variety)/",
                        node_ids[row])
    }
    above[row] <- verdict
  }
  above
}
