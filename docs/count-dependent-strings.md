# Count-dependent strings in the reports

Which translatable strings need a plural family, which are labels that must be left alone, and why each
was decided that way. This is the input the monolingual catalogue generator's schema is built against:
a family emits `msgid`/`msgid_plural` and *n* `msgstr[i]`, so the set has to be known before the schema
is designed rather than discovered afterwards.

## The rule

**Write what the context calls for and let the schema express it.** A plural family exists so that *prose*
can read naturally in a language whose grammar varies with the count — not so that every string carrying a
number becomes one.

Both directions are mistakes, and this project has now made each:

- An earlier convention told authors to **avoid** count-dependent grammar — "prefer `Number of patients: {n}`
  over `{n} patients`". That bent the writing to work around a schema limitation.
- The correction is **not** to convert every such string back. `Number of patients: 5` is simply right for a
  table label, where a label takes a value and no grammar varies.

So each string is judged in its context, and the labels are recorded here alongside the families. A list
containing only families would be evidence that the pass converted rather than judged.

## Why this matters now

The reports currently express **no** count-dependence at all: there is not one `msgid_plural` in the
project. That is the gap, not a reassurance. In most languages with two forms nobody notices it, but French
takes the singular at 0. Ukrainian and Lithuanian, whose report catalogues are complete, have three forms, as
Polish has; Hebrew has more than two and Arabic six, and this project's own rule is to prefer the official
WHO rendering, of which Arabic and Russian are official languages. Such a language avoids the question: its
texts let no word follow the number ([`translating.md`](translating.md), "Style"). That is right for every
number and stiffer than prose, so these texts are to be written anew once the schema can hold every form.

## Four kinds of count-bearing string, not two

Kinds 3 and 4 are the ones every search of the catalogue misses.

| kind | how it is spotted | example |
|---|---|---|
| 1. Count printed in the string | a placeholder receiving a number | `(N = {n} patients)` |
| 2. Count printed, but the noun does not agree | reading the sentence | `{column}: The aggregated number of infections…` — `{column}` is a column symbol |
| 3. **Count not printed at all, and R picks the form** | only by finding the *selection* in code | `if (length(countries) > 1) sR$countries else sR$country` |
| 4. **Count printed beside the string, joined in R** | only by finding the *join* in code | `paste0(n, sR$unit_separator, sR$days)` |

Kind 3 carries no number in the rendered text, so no inspection of the catalogue can find it — the count
never enters the string. It is nonetheless count-dependent grammar, and gettext handles it exactly:
`ngettext` takes *n* whether or not *n* is displayed. Kind 4 prints its count, but outside the string: the
resource is a bare noun with no placeholder, and only the R that joins the two shows that it follows a
number.

**Detecting these mechanically is harder than it looks.** A sweep for sibling keys differing by a trailing
`s` finds none of them: `countries` less `s` is `countrie`, not `country`. English irregular plurals defeat
the obvious heuristic, which is why the list below was built by reading the selection sites in R.

## Families — these need `msgid_plural`

| string | where | why |
|---|---|---|
| `fig_sample_size` / `_one` | `reports/common.yaml` | `(N = {count} patients)`. Receives a figure's patient-record count; the noun follows the numeral directly and must agree. The Partner Report's case-mix captions select the sibling by `is_count_one()` on the department's record count, so a one-record figure whose bars stand alone reads "(N = 1 patient)"; the Reference Report's captions read the plain form only, since its figures draw from ten records. |
| `sparse_data_footnote` | `reports/common.yaml` | `Fewer than {threshold} events; …`. Receives the sparse-data threshold. |
| `sparse_data_footnote_no_ci` | `reports/common.yaml` | As above, the variant rendered when confidence intervals are off. |
| `total_only_footnote` | `reports/common.yaml` | `{count} infectious agents are “Unidentifiable”… They count in the Total only.` Receives an infectious-agent count; the noun, both verbs, and the pronoun agree with it. |
| `block_total_only_footnote` / `_one` | `reports/common.yaml` | `{count} of the infections in this Total have no row in this block…`. Receives an infection count; "have" agrees with it. |
| `bsi_kinds_footnote` / `_one` | `reports/common.yaml` | `…count as recognized pathogens, the last in {count} BSIs…`. Receives a count of BSIs; the abbreviation agrees with it. |
| `content[5]` | `reports/Partner-Certificate/content/_sR.yaml` | `…monitoring of {patient_count} newborns with birth weights…`. Receives a newborn count. |
| `headerList.country` / `.countries` | Partner-Report, Reference-Report | Selected in R by `length(countries) > 1`. No count is printed; the noun still agrees with one. |
| `header.department` / `.departments` | Validation-Report | Selected in R by `nrow(departments) > 1`. Same shape. |
| `days` | `reports/Patient-Data-Report/content/_sR.yaml` | `format_days_value()` in `_content.qmd` joins a count of days to the noun with `sR$unit_separator`, so one day reads "1 days". |
| `agent-type-clauses` variants (`*_total_one`, `*_tested_one`, `*_total_one_tested_one`, `*_not_tested`, `*_total_one_not_tested`) | `reports/common.yaml` | `agent_type_clauses()` in `reports/common/helpers.R` selects the clause of each infection type by its raw totals and tested counts. The untested forms leave no figure to disagree with; the singular forms carry the agreement. No clause stands for one infection with several tested ones, because one infection is tested none or one times. |
| `nosocomial_patients_clause` / `_one` | `reports/common.yaml` | Selected in both setups by the raw count of patients, on the kind 3 shape. The clause prints only where every figure it gives is print-ready: a slot the dataset lacks, a count that is not one number, and a figure the dataset resources cannot format all end it at the infections, leaving the opening's severe figures standing. |
| `nosocomial_severe_infections_clause` / `_one` | `reports/common.yaml` | Selected in both setups by the raw count of severe infections; the setups print the opening's introduction block only where the dataset carries a count, and there a severe-infection count that is not a single number — and is not a mark withholding the severe row, whose readings the withheld clauses beside this row take — takes the opening's figures out and stands in their place with `severe_infection_counts_omitted`, the note naming the severe-infection counts the opening withholds (`opening_omitted()` composes it with the hint `opening_counts_validation_hint` where the dataset's validation summary records a finding); the content files keep only the prefix that cannot vary ("In your department," / "Overall,") and print the selected clause. |
| `nosocomial_severe_infections_withheld_clause` / `_one` | `reports/Reference-Report/content/_sR.yaml` | Selected in `Reference-Report/_setup.qmd` by the raw count of patients; the sentence stands in the severe figures' place only where an edition withheld the severe row and the patients' own count still prints, reading in the singular at one patient. Where the patients' count has gone with the overview's counts the opening falls silent and the overview's withheld note names the counts that left the list, composed in `_introduction-list.qmd` from `overview_withheld_lead` with the names of the `overview_withheld_names` block and its join strings. |
| `infectious_agents_recorded` / `_agents_one` / `_infections_one` / `_infections_one_agents_one` | `reports/common.yaml` | Selected in both setups by the raw counts of confirmed infections and of agents; the setups print the opening's introduction block only where both counts are carried, and there counts that are not each a single count, or counts that contradict each other on a dataset of neoipcr 0.0.0.9009 or later whose count contract rules them out (`dataset_agents_invariant_holds()` reads that from the dataset's stamp), take the opening's figures out and stand in their place with the lower-case note `opening_counts_omitted`, closed by the code since the content file's lead-in comma stands before the slot; the hint `opening_counts_validation_hint` rides the note only where the dataset's validation summary records a finding; the per-infection-type clause block then prints nothing, and where only its own counts fail under a printed opening, `infection_type_figures_omitted` stands in the block's place; an older stored dataset prints the counts it holds. The four forms read each count in the singular exactly where it is one, so the opening agrees even on an older dataset whose agent count is the smaller, where one agent stands against several infections. The agents count records each confirmed infection under each of the agents it names, so on a dataset under the newer contract the agent count is never the smaller of the two, and only the form of one agent against several infections cannot arise there. The keys close their own sentence, tail of the secondary bloodstream infection included, since the note must be able to replace the sentence whole; the content files print the opening and the per-type clauses as one pair of slots. |
| `nosocomial_reference_infections` / `_one` | `reports/Partner-Report/content/_sR.yaml` | Selected in `Partner-Report/_setup.qmd` by the reference dataset's raw severe-infection count; there a severe-infection count that is not a single number takes the whole sentence out and stands in its place with `severe_infection_counts_omitted_sentence` from `reports/common.yaml`, unless the reference dataset marks those figures withheld, where `nosocomial_reference_infections_withheld` replaces the sentence whole. The note stands bare: the hint never rides it, since a partner can build a Validation Report over their own departments only and the reference dataset's summary covers the whole network. The patients' counts belong to the clause inside the sentence: an absent or unprintable one ends the sentence at the infections, leaving the severe figure standing, and one the reference dataset marks withheld ends it there with `nosocomial_patients_withheld_clause`. The sentence is the comparison the section adds after the department's own opening. |
| contributors' statements (`pooledOnly`, `pooledPatients`, `pooledPatientsQuartiles` and its `Row`, `Share`, `Measures`, `PerRow` and `PerRowShare` shapes, `clauseShared`, `measureShared`, each carrying suffixes that list in placeholder order the counts standing in the singular, e.g. `_departments_one_patients_one`) | `reports/common.yaml` | `contributors_statement()` in `reports/common/helpers.R` selects the form by the pooled counts of departments and patients and, where the sentence names them, of quartile departments; the call site declares which sentence it prints through `contributors_note()`'s `scope`, since the reworked template anchors some tables' quartile sentence on the rows ("for each row", as in the device table) and one on the shares ("for each share", the detection-rate table) while the rest read plainly. The shape that prints no quartile-department count (the `PerRow` and `PerRowShare` forms, which list each row's label with the row's own number, and the `Measures` form's pooled part) keeps that count's noun plural and agrees only in the halves whose counts it gives. The two measure clauses of the `Measures` form agree each in its own quartile-department count through `clauseShared` / `measureShared`. The joining of a label to its number and the separators within the statement are themselves strings (`joinLabelCount`, `separatorList`, `separatorClauses`), since languages separate lists and clauses differently. |
| `surgical_procedures_recorded` / `_patients_one` | `reports/Reference-Report/content/_sR.yaml` | `surgical_section_opening()` in `reports/common/helpers.R` selects the form by the raw count of the operated patients; the verb agrees with that count and stands singular exactly where it is one, English taking the plural at zero — a count whose own sentence never in fact prints, since zero operated patients leave the operations-per-patient ratio without a value and the whole sentence falls silent with it. The sentence gives a departments count too, and a language whose partitive noun follows that count cannot be served: the catalogue holds one entry for one English text, and the English text does not change with the departments count, so no entry exists for a translator to give their singular to. The closing reference to the surgical procedure rates table is no part of the agreement: the code fills `{table_reference}` with the table's `opening_cross_reference` string where that table prints and with nothing where it does not. A figure the dataset resources left without a value — an absent slot, a share whose denominator carried none, a ratio standing at NA — takes the whole sentence: the helper answers the empty string, so a public report never prints a sentence with holes and the section opens with its table or the table's note; the assignment itself stands empty where the section closes with both surgical tables' switches off or the introduction texts are off, the content file still evaluating its inline expression under `.show(FALSE)`'s inclusion. |
| `count-reference` | `reports/common.yaml` | The reference dataset's count sentence in a case-mix figure's screen-reader description; the noun follows the count directly and must agree. `case_mix_figure_description()` in `Partner-Report/_setup.qmd` reads it where the reference reading is shown — a withheld, refused, or absent reference reaches no count sentence at all. No `_one` sibling stands: the sentence reads only where the reference box plot draws, and a figure's box plot draws from ten records. The department's own count belongs to the caption (`fig_sample_size` above), and the Reference Report gives its drawn dataset's count there too — the same reason rules its copy of the description function, which reads no count sentence at all. |
| `weeks-days` / `_day_one` / `weeks` / `weeks_completed` | `reports/common.yaml` | The gestational-age value forms in the same descriptions: `gestational_age_words()` in each report's `_setup.qmd` first reads a value standing at its week's middle, the placeholder the engine keeps for some reference quartiles and means so that single departments' numbers stay protected, as the completed week and no day; every other value it rounds to whole days and selects the weeks-and-days form, its `_day_one` where one day stands besides the weeks, and the weeks alone where no day is left. No form for one week or one completed week stands, because no infant's gestational age is one week; the repository's `_one` stands for the number 1 alone in every language, so a further form would help no translator. |
| `grams` | `reports/common.yaml` | The birth-weight value form in the same descriptions: `birth_weight_words()` in each report's `_setup.qmd` interpolates the value, rounded to whole grams by the calling site's rounding. No `_one` sibling stands, for a kindred reason: none of the quartiles and means these sentences print rounds to one gram. |

More families than the three the design note that preceded this named. The three it named were found by
inspecting `reports/common.yaml`; four more live in a report's own `_sR.yaml` or in R code, which is
why inspecting one file could not have found them, and two are the infectious-agent Total-only
footnotes. The openings reworked then introduced each family together with the selection that reads its
forms; the surgery section's opening of the Reference Report and the case-mix figures' screen-reader
descriptions entered last.

### The hand-rolled selections are already slightly wrong

`if (n > 1) plural else singular` encodes English's rule in code — and not quite. English takes the plural
at **zero** ("0 countries"), so the correct English predicate is `n != 1`, not `n > 1`. The current form
renders the singular for an empty set. Whether zero is reachable here is a separate question; the point is
that the rule is hard-coded, invisible to translators, and cannot be right for more than one language at a
time. French happens to agree with `> 1` (zero takes the singular there); Polish, Ukrainian and Arabic
cannot be expressed by any two-branch test.

Replacing these with a family is therefore a correctness fix as well as a localization one.

## Labels — deliberately not families

Recorded so the question is not reopened.

| string family | why it stays |
|---|---|
| every `*_footnote` carrying `{column}` (`n_`, `pooled_`, `rate_`, `removed_`, `exempted_`) | The `{column}` is a **column header** — `N`, `Pooled`, `Rate`, `Removed`, `Exempted` — not a count. Nothing agrees with anything. |
| `fig-cap` bin-width and quantile captions | `{step}` receives a formatted quantity with a unit (`50 g`, `7 day`), and `{quantile_25}`, `{quantile_50}` and `{quantile_75}` a percentage. "steps" and "quantiles" are fixed plurals describing the construct, not agreeing with the value. |
| `gestational_age_format` (`{weeks}+{days}`) | A numeric format with no words at all. |
| `generated_on`, `patient_not_found` | Placeholders receive a date and identifiers. |
| `outlier.composed.*`, `outlier.generic_summary` | Placeholders receive metric labels and cross-references. |
| `headerList.*` income-class addenda | Placeholders receive classification names. |
| `problems.*.description` (Validation-Report) | Placeholders receive dates, statuses, codes and identifiers. `problems.18` mentions a number in parentheses — `The number of patient days ({patient_days}) does not match…` — where the noun phrase is fixed and the value is parenthetical. |

## Method

Every translatable string across `reports/common.yaml`, `glossary.yaml`, and the five reports'
`content/_sR.yaml` is surveyed, and each one that carries a placeholder is judged by what the placeholder
actually receives at the call site, not by its shape. The count-selected strings (kind 3) need a search
of their own, of R for a conditional on a length or row count that chooses between two string resources,
and the joined ones (kind 4) a third, of R for a count pasted onto a string resource with neither a
placeholder nor a conditional. Since the reworked openings moved their agreement into selected strings,
the survey also reads the reports' `content/` files: a sentence whose grammar varies with a count an
inline `` `r ` `` expression prints directly belongs to this register even though no string resource
holds it, and earns a family or a justified exemption at its call site.

Weblate's **Unpluralised** check should be enabled to cover the same ground mechanically. Expect it to
disagree with this list in both directions — it will flag label-shaped strings it cannot know are fine, and
it cannot see kinds 3 and 4 at all, since their strings carry no number. Exact agreement would mean it was not
actually enabled on the right component.
