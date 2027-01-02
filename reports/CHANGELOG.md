# Changelog — NeoIPC reports

Notable changes to the render-ready report sources: the Partner Report, Reference Report, Validation
Report, Partner Certificate, and Patient Data Report, together with the shared `common/` layer and the
localized string resources they draw on.

This product is versioned independently of the others in this repository: its version lives in
[VERSION](VERSION) beside this file, and its releases carry the `reports-v` tag prefix. The format
follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

The release workflow reads the section matching the released version out of this file and publishes
it as the GitHub Release body, so a release cannot be cut for a version this file does not describe.

## [Unreleased]

### Changed

- The income groups on a report's title page and in the notes that name them stand in the World Bank's own
  order in every language: high, upper middle, lower middle, low, then a class that the reports do not know,
  and last the countries without a class. The title page followed the alphabet of the translated names before,
  and the notes that of the groups' codes. The countries within a group keep the alphabet.
- In a language whose translation people improved, the reports say so: that artificial intelligence made the
  initial translation, and that improvements and corrections came from human contributors. They said before that
  people translated the texts in part. The Reference Report and the Partner Report name those who agreed to it.
  The names stand in `translators.yaml` at the top of the repository, which begins without any.

## [0.5.0-alpha] - 2027-01-02

### Added

- All five reports come in German, Greek, Spanish, Estonian, French, Italian, Lithuanian, Dutch, Swedish,
  and Ukrainian. Nearly all of these translations are by machine, and no expert has reviewed any language in
  full yet, so check them before you give out a report in one of these languages.
- The reports name each country of the NeoIPC Surveillance in their own language, and list the countries in
  the alphabetical order of that language.
- What the reports say of their sources' terms in "Sources and Attributions" is translated. The names,
  citations, and licences of the sources stay as the sources give them.
- A printed date can give the first day of a month a form of its own, as French does in "1er mars 2027".
- The Reference Report can be built as a review copy, for readers who see it
  before it is published (`Build-ReferenceReport.ps1 -ReviewCopy`). The head of
  every page of the PDF says so, with the day of the build, that the figures are
  preliminary, and that the copy is neither to be passed on nor cited; the top of
  the text says it once in every format, with a further sentence where
  `-ReviewCopyNote` gives one. The report's title and the names of all files of
  the build name the review copy as well, and the title page and the PDF's own
  rights statement leave out the licence and the citation.
- The Validation Report lists the enrolments of its departments that the
  platform holds as cancelled: under the heading "Cancelled Enrolments", one
  entry per cancelled enrolment with the patient's NeoIPC-ID linking to the
  tracked entity instance dashboard and the date of the enrolment's admission
  event. The enrolments change no finding; the list stands behind the
  problems, also in a report without problems, and a new solution says how to
  activate an enrolment that was cancelled by mistake. The report also names
  where the request and the returned records disagree — codes the platform
  has no department for, the one department asked for that holds no patient
  record, several codes some of which stand outside the returned records, and
  a department of the report that holds no patient record — each with its own
  sentence, so none of these reads as a department without a problem. A
  cancelled stay counts as a record in the department it stands in, in a
  report that also covers the department in which its patient is registered.
  A report that reads no record never claims that no problem was detected,
  and the header keeps to what the request asked for even where no records
  stand.
- Every report in another language than English says that its translation is unofficial, whether people or
  artificial intelligence made it, that no expert has reviewed it yet, that the English edition is
  authoritative, and where corrections are welcome. The Reference Report says it in its imprint, and the Partner
  Report, the Validation Report, and the Patient Data Report at their end. A short form stands in the
  description of every PDF, where the Partner Certificate alone has it. A report that prints WHO's AWaRe
  classification in a translation has WHO's statement on translations beside its source.

### Changed

- The Validation Report explains one problem at a time. Each message leads to
  one explanation, which says in plain words what is wrong and what to do, and
  the report prints an explanation or a solution only where one of its messages
  needs it. The explanations of the antibiotic substances, the codes of a
  surgical procedure, the operations before a surgical site infection, the
  departments of a record, the secondary bloodstream infection, and the blank
  answers, which covered several problems each, are divided, and their messages
  are shorter. Missing patient days and an infectious agent without its name
  have a message and an explanation of their own. The explanations say where
  the platform can delete values as soon as a form is open for editing, so that
  they are noted first. A message on a surgical site infection names every
  operation that is in question, where it named one of them before. Three new
  solutions say how to remove an antibiotic substance entry, correct the codes
  of a surgical procedure, and enter a missing compulsory answer. The public
  page of the validation rules (`docs/validation-rules.md`) names every
  explanation of a rule.
- The text that Quarto writes itself, such as "Table 1", comes from the reports' own translations in every
  language, where Quarto's own leave some of it in English.
- The Partner Certificate places the signature, the signatory, and the date by itself in every language, so
  the string resource `signature_offset` is gone. The signatory's line wraps where it is long.
- The Patient Data Report has a title of its own: the browser's tab and the file's properties show it, where
  the tab showed the file's name.
- The localized section files of the Validation Report are no longer committed for German, as they are for no
  other language: `scripts/Invoke-Localization.ps1 -Update` writes them all.

### Fixed

- `Build-PartnerCertificate.ps1 -OutputLocale` prints the certificate's heading in the language asked for, and
  no longer in English, and so do the author and the keywords in the file's properties.
- The Partner Certificate is hyphenated by the rules of its language, and no longer by those of English.
- The Patient Data Report prints "N/A", in its own language, where a record holds no value, and no longer "NA".
- Straight quotation marks that a report's code writes come out as Dutch, French, Turkish, Hebrew, Afrikaans,
  and Nepali write them.
- In the Validation Report's PDF, no heading of a patient, a stay, or an event stands alone at the end of a page.
- The header of a Validation Report on a choice of rules names the rules that it leaves out without backslashes,
  which stood before the commas and hyphens of their summaries.
- In the Patient Data Report's PDF, no page holds the head of a table without a row beneath it, and no heading
  stands alone at the end of a page.
- A report whose title, author, or keywords are translated only in part keeps its title: what lacks a translation
  prints in English.
- In the PDFs of the Partner Report and the Reference Report, the head of a column no longer breaks inside a
  word, as "Ge-poolt" and "ε-ντεροκολίτιδα" did. The widths of the columns were set for the English heads. A
  column now takes the room for the longest word of its head from the others, in any language, and a table
  whose heads fit stays as it was. "AWaRe" never divides, and a Greek word leaves at least 3 letters on each
  line.
- In the same PDFs, a head over several columns keeps its words whole, too, as "Operations per patient operated
  on" in the English Reference Report, which divided as "op-erated".
- In the same PDFs, an interval without an upper limit that is wider than its column ends a line at its dash,
  and not inside its last word, as "(50,0–of-fen)" did.
- In the same PDFs, no landscape page holds the last one or two lines of a table's notes alone any more, as in
  the Greek and the Italian Reference Report. The page before takes them, and its foot stays in place.
- In the same PDFs, the table of the records that the validation rules flagged divides between two rules where
  it would leave more than half a page empty otherwise, as in the German Partner Report. Its head stands above
  both parts.
- The Partner Report and the Reference Report no longer print "Inf" from a dataset that neoipcr 0.0.0.9008 or
  earlier stored. An infection without a day of its device, or without a patient-day, has no rate, and a dash
  stands in its place.
- The Partner Report prints its two tables of infections over days also where the department recorded an
  infection and has no rate at all. They said "No data." in place of the count.

## [0.4.0-alpha] - 2026-12-30

### Added

- The texts of the five reports are translated in full into German, Greek, Spanish, Estonian, French, and
  Italian. They are machine translations, and no expert has reviewed any of them in full yet, so check them
  before you give out a report in one of these languages. So far, the
  Reference Report comes in German, Greek, Spanish, Estonian, and Italian, the Partner Certificate in German
  and Italian, and the other three reports in German; asked for another language, a builder writes the report
  in English.
- The reports name the antibiotics, the infectious agents, and the groups of both in the report's language: the
  Partner Report and the Reference Report in their tables and the texts on them, the Patient Data Report
  wherever it names one, and the Validation Report where it names a substance. The names are those of NeoIPC's
  lists, which `scripts/Invoke-Localization.ps1 -Update` writes for the reports. A name without a translation
  prints in English, and most scientific names are the same in every language. A translated name is not set in
  italics. In "Sources and Attributions", a report that prints translated names says that those of the groups
  of antibiotics are not the WHO Collaborating Centre's, and that those of the infectious agents were
  translated through Weblate and are published under CC BY 4.0.
- The validation rules now have a public page, `docs/validation-rules.md`:
  every rule with its name, number, and one-sentence summary, what a failing
  rule takes out of the analyses — the flagged infection alone, the whole
  patient record with its admissions and forms, or nothing — a link from each
  rule to its explanation, and, below the rules, the explanations and the
  correction steps the Validation Report carries.
  `scripts/Build-ValidationRulesPage.ps1`
  writes it, in English, from the report's own sources: the rule names in
  `common.yaml`, the summaries in `content/_sR.yaml`, which explanation
  belongs to which rule from `_mapping.qmd`, and the English explanation and
  solution files. The reports' tests fail, naming the command, while the page
  lags behind those sources, so a changed text carries its page along.
- The Reference Report's title page closes with the disclaimer that Article 29.5
  of the grant agreement asks for: the report reflects only the author's view,
  and the Commission is not responsible for any use that may be made of the
  information it contains. The reports by birth weight and gestational age carry
  it too, and no other report does.
- The birth-weight and gestational-age case-mix figures of the Partner and
  Reference Reports describe their values to a screen reader in the HTML reports,
  not just their construction. The PDFs carry no structure tags, so the
  descriptions do not reach a screen reader there. Where a figure prints, its
  description names the quartiles and mean of each dataset it draws: a
  gestational age as whole weeks and days, or as completed weeks alone where
  the data hold that mark only to its week, and a birth weight as whole
  grams. A birth weight of the reference at a multiple of 50 grams reads
  "about", as it may stand for the centre of a stored bin and nothing in the
  number tells that centre from an exact weight; a department's weights, and
  every weight beside such a multiple, stay exact. Where a reference is joined, the
  description names its patient count besides, since no caption gives that
  one. A joined reference is described by its own sentences beside
  the department's, and a reference that is withheld, refused, or absent adds
  no word, so the withheld figure and the one without a reference read alike.
  A figure too small to draw stands a note in its place, and that note states
  no values. A count of one patient reads in the singular.
- The Partner Report and the Reference Report now carry their licence. The
  Reference Report's first page names the copyright holder and states that the
  report's own text stands under CC BY 4.0 while the report as a whole, which
  reproduces third-party content licensed for non-commercial use, may be used
  only for non-commercial purposes, beside the edition's citation and its DOI
  where the render was given one. A closing section, "Sources and Attributions",
  names each source that something in the report comes from, says what the report
  uses it for and in which tables, and gives the terms of the source: the
  classifications of the infections, the infectious agents, and the antibiotics,
  the code of the operations that a note names, and the income groups of the
  countries. A source that nothing in the report comes from is not named. So the
  sources of the names of infectious agents (LPSN, MycoBank, and ICTV) stand only
  in a report whose tables go down to the species and print a name of theirs; in
  every other, the NeoIPC list of infectious agents stands for them, with its
  release and a link to the sources that it names. The
  infectious-agent tables of both reports say where their groups and names come
  from, with the release of the list and a link to its page where the dataset
  stores the release. The Reference Report's
  licence also reaches its PDF's own metadata, as a rights statement that
  declares its own language and without a licence URL.
- The text Quarto generates when a report renders — the contents
  title, figure and table captions, the equation, section, and
  appendix prefixes, the callout titles, the title-block labels, and
  the labels a screen reader announces — can now follow the report's
  language. These strings travel through the same translation
  catalogues as a report's own text and switch to the report's
  language as translations arrive; a string not yet translated prints
  in English. They stood fixed in English wherever
  Quarto carries no translation of its own.
- A note beneath each table of the Partner and Reference Reports that pools
  departments says what its pooled column pools: how many departments the
  pooled figures come from and how many patients stand behind them, and,
  where the table prints quartiles, how many enter the quartiles and which
  rule they meet. Where the rows a table shows differ in the departments
  entering their quartiles, the note gives the rule once and the count for
  each row, naming the rows as the table displays them and so that they can be
  told apart: the tables of resistant infections and of resistance rates
  repeat their rows under several resistance categories, which the note names
  too. A stored row the table
  does not print enters no clause, and where the printed rows agree the note
  gives the one count they share. The note names
  the denominator it speaks of, patient-days in the period or a device's
  days among them, so the pooled figures and their bases stay legible on a
  printed page. Beneath the table of infections with resistant infectious
  agents, it also says which departments a row leaves out: those that found
  infectious agents of the row to which its resistance category applies, but
  tested none of them for this resistance. In the Partner Report, the note
  speaks of the reference, and it stands only beneath a table that the report
  can compare with it. A dataset that an earlier release of neoipcr stored
  does not hold these numbers, so its tables print without the note.
- A new table, "Surgical Site Infections per 100 Surgical Procedures", stands
  in the Partner and Reference Reports: the overall rate per 100 procedures
  with its gamma interval, split into its three depths: superficial
  incisional, deep incisional, and organ/space. Beside the rate stand the SSIs and the
  procedures. Where an infection of the same depth was already found during
  the procedure, the rate counts neither the SSI nor the procedure, and a note
  gives the number of such SSIs. The parameter `includeSsiRateGroupsAndStrata` adds
  the eight procedure groups, the four infection-risk strata within them, and
  the remainder of procedures that stand in no stratum; the
  `class-range-edition` preset leaves the table out, which reports of a
  birth-weight class or gestational-age range do not print. In the Partner
  Report the department's figures stand beside the reference's rate; a dataset
  calculated before the engine carried the table prints a brief note in its
  place.
- A new table, "Patients Exposed to Risk and Protective Factors and Their
  Days of Exposure", stands beside the risk-factor table in the Partner and
  Reference Reports: for each of the eight factors, the share of infants with
  at least one day of it and the mean days among the infants exposed to it,
  each with its confidence interval, the quartiles of the reference beside it
  in the Partner Report and the reference's own in the Reference Report.
- `Build-ReferenceReport.ps1` takes `-EditionSet`: one run builds the whole edition
  set, the overall report beside the four birth-weight-class and gestational-age-range
  editions. One whole-range import stands behind all five datasets:
  `Generate-ReferenceData.R` calculates each edition from that one import
  (`--edition <slug>=<path>`; each bounded calculation narrows the import to its
  edition's bounds, the overall calculation takes none; a neoipcr that takes no
  edition, or withholds nothing in it for the published reports' sake, is refused
  before the import) and the build renders
  every edition from its own dataset, the four class and range editions with the
  `class-range-edition` preset and the overall edition without it; a class or range
  render carries its slug in the output file name, the overall render keeps the plain
  name a single build writes. The floor of
  contributing departments stays a hard stop for the overall edition. A class or range
  edition of the set below the floor renders, but is not for publication: the build warns
  with its count, and its report and dataset have `NOT-FOR-PUBLICATION` in their names.
  Every edition dataset stands beside the reports as an output: none of them is
  intermediate. What `-EnableElements` or a named preset switches on stays with the overall
  report, since the dataset of a class or range holds no further table. `-EditionCitationDoi`
  gives each report the DOI its citation prints; `-CitationDoi`, whose one DOI all five
  would print, is refused. `-UnwithheldTwinDir` writes the unwithheld twin of each dataset,
  which only the audit of the withheld figures reads, into a folder outside the output
  directory, and the build ends with the audit's command for these files. No report is
  rendered from a twin.
- A Reference Report that `Build-ReferenceReport.ps1` writes gives its citation on the first
  page: the author, the report's title, the publisher, and the year. Three parameters add what
  the dataset does not hold. `-CitationYear` is the year of publication; without it, the
  citation prints the year in which the analysis period ends, which is wrong for an edition
  that appears in the year after. `-CitationDoi` is the DOI. `-CitationEdition` is a label
  behind the title, such as "January 2027", which the overall report alone prints, since the
  title of a report of a birth-weight class or gestational-age range names that.
- `Build-ReferenceReport.ps1` takes `-Preset`: a named preset of the report's
  `presets.json`, applied beneath the parameters named on the command line, so an explicit
  parameter wins over the preset's value for it. The file adds `class-range-edition`, the
  preset that leaves out the parts a report of a birth-weight class or gestational-age
  range does not print.
- Both report builders take `SurgicalSiteInfectionRates` in `-EnableElements` and
  `-DisableElements`, forcing the SSI rate table's visibility flag, and a new
  `-IncludeSsiRateGroupsAndStrata` switch asks for the groups, strata and remainder rows
  of that table. In `Build-ReferenceReport.ps1` the `Surgery` element covers both surgery
  tables, so a build that turns the section off hides the rate table with the
  procedure-rates table.
- The three infectious-agent tables — the infections per detected infectious agent, the infection
  rate with resistant infectious agents, and the infectious-agent resistance rate — render the
  classification tables of the released infectious-agent list as neoipcr's engine returns them.
  Rows are keyed by the identities the engine keeps for each node across releases rather than by
  the printed labels, so the outlier texts follow a release's renames instead of going silent on a
  renamed row. The rate footnotes, the residual notes and the Total-only note speak of the measures
  the engine computes, including the resistance-category rate per 1000 patient-days the protocol
  defines; a stored dataset that predates the engine renders as before, with its earlier wording,
  intervals and rows.
- The resistance tables of both reports print a Tested column beside the count: the share of the
  row's infections with an infectious agent to which the resistance category applies that have a
  result for it, which shows how far the rate rests on the testing. The interval rides folded into
  the cell as wide as the rate's, a footnote defines the measure, and the sparse-data mark on the
  share counts the share's own denominator and carries a note of its own. A neoipcr that predates
  the engine renders without the column.
- The table of microbiological testing of both reports prints a Tested column beside the count: the
  share of the type's infections whose microbiological test, and whose culture at the depth the
  infection type records, is recorded positive or negative — the ground the positive share of the
  same row rests on. The department's share folds in its interval with the rate's interval setting,
  and the Reference Report's share with the pooled interval setting; the reference column of a
  partner's own report stands bare. Primary sepsis/BSI keeps no share tested, because its form cannot
  tell a blood culture never taken from a negative one, and a note on the row's cell says what
  stands in its place. The table has no row for all types together, whose figure would depend on
  each department's mix of infection types, and none for NEC; a source note says that NEC's
  infectious agents are recorded only for a secondary BSI. Each share's sparse mark counts its own
  denominator and carries a note of its own. A stored dataset that predates the testing measure
  renders the earlier table, with its rows and wording.
- The secondary-BSI table of both reports prints a Followed up column beside the count: the share
  of the type's infections that were followed up for a secondary bloodstream infection, which
  shows how far the rate rests on the follow-up. The share carries no interval of its own, a
  footnote defines the measure, and its sparse mark counts the type's infections rather than the
  secondary infections the rate counts. A stored dataset without the follow-up measure renders
  without the column.
- `infectiousAgentRows`, a parameter of both reports and of their builders, chooses the version of
  the two tables of resistances by infectious agent: `"groups"`, the reporting groups of the
  released classification, or `"ontology"`, the full infectious-agent ontology. A dataset that an
  earlier neoipcr stored has one version alone, which goes down to the species.
- A new table, "Infectious Agents Detected in Microbiologically Confirmed Nosocomial Infections, Down
  to the Species", gives the infectious agents of both reports at every rank of their classification.
  In 0.3.0-alpha, the default table itself went down to the species (see "Changed"). The new one is
  left out by default: the parameter `includeInfectiousAgentSpeciesTable`, the element
  `InfectiousAgentSpecies` of both builders' `-EnableElements`, or the preset "full" adds it. A dataset
  from before neoipcr classified the infectious agents has no such table, and the report then has none.
- What few departments of a reference found stands without a number of its own, since its dataset holds
  none. The Reference Report counts the infections with an infectious agent that fewer than 3
  departments found in the row "Further infectious agents, not shown", and the Partner Report says so at
  the empty figure beside the department's own. A resistance that only 1 or 2 departments found says "In
  1 or 2 departments" in place of its rate, in the two tables of resistances by infectious agent and in
  that of the completeness of testing. A resistance that no department found has its 0.
- A unit-test suite under `reports/tests/`, run by CI, exercises the outlier framework and the
  row-identity helpers the tables render with, builds each report's resistance table and reads the
  printed columns, footnotes and widths, and resolves every identity the Partner Report's outlier
  texts name against tables in the engine's shape.
- The Validation Report lists four surgical warnings of the procedure form: a procedure recorded
  with wound class I although one of its own codes opens a tract (rule 66), a procedure placed by
  its approach codes alone, with no code placing the operation done (rule 67), a procedure holding a
  code NeoIPC cannot group from the procedure's codes (rule 68), and a procedure carrying a
  percutaneous abdominal drainage, which is no surgical procedure (rule 69). A new problem detail
  explains the four together and points at the existing solutions for the procedure form.
- The Validation Report lists two further findings: the entries of one antibiotic substance
  together recording more days than the patient days of the surveillance end form (rule 63), which
  removes the patient record from the analyses, and a patient record holding no birth weight
  although its gestational age is recorded (rule 73), which is only a warning. The problem detail
  on the antibiotic substance entries explains rule 63 beside the sum above the total antibiotic
  days, and a new problem detail explains the missing birth weight.
- The Validation Report lists two department warnings: an event recorded under a department other
  than its stay's (rule 64), and a patient record standing under a department none of the patient's
  stays stands under (rule 65). A new problem detail explains the two together and says why the
  record, not the figures, is what these warnings ask the team to look at.
- The Validation Report lists three attribution warnings of the surgical site infection: an infection
  a second surgical procedure's follow-up window also holds (rule 70), an infection that two or more
  procedures of one date hold together (rule 71), and an infection that a surgical procedure form's
  window holds although no counted procedure takes it (rule 72). A new problem detail explains the
  attribution by date once and then says what each warning asks the team to look at.
- The Validation Report warns of each day count that a completed surveillance end form leaves blank
  (rule 74), such as the CVC days or the antibiotic days. A new problem detail says why a blank does
  not mean 0 and how to complete the form, and the note on warnings now covers a missing value that
  only some of the analyses need.
- The Validation Report warns of each other compulsory answer that a completed form leaves blank and
  that the analyses use (rule 75), such as the main procedure code or the wound class of a surgical
  procedure, the device association of a sepsis or pneumonia, or the type of a surgical site infection.
  It names the field as the form does, and a new problem detail says what the analyses do with a blank
  and how to complete the form.
- The Validation Report's instructions for reopening a completed form say which recorded values the
  team notes first. Once the form is open for editing, the platform can delete the infectious agents
  or antibiotic substances that depend on an answer while that answer is blank.
- The reports say what a reference dataset leaves out. A withheld reference figure of the
  Partner Report's tables prints as an em dash footnoted as withheld, and a withheld quartile
  keeps the bounds of its interval hidden while the intervals of the quartiles that stand go on
  printing; a withheld reference row, column or table is said where it would have stood, and a
  lacking table says that the reference dataset holds no such table. Asked for a table that its
  dataset lacks, the Reference Report either says so in the table's place or stops with a message
  that names the table and the reason. Where the reference data were
  calculated under other rate definitions, a callout under the table says the two cannot be
  compared there. The case-mix figures of birth weight and gestational age print the department's
  own alone when the reference withholds them, holds no such figure, or is refused for them, and a
  sentence under the figure names which of the three it is; caption, alt text, legend and the
  interpretation callout speak of the figure that prints. The Partner Report's opening says the same
  of its nosocomial comparison when the reference withholds the patient or the severe-infection
  figures. The Reference Report's opening and the note under its overview list name the counts its
  dataset withholds. In the SSI rate table, the Partner Report
  notes its withheld reference rows on every figure they blank, a withheld reference column at its
  label and a single withheld figure on its cell, and says beneath the table when a reference dataset
  that took part in the benchmark does not carry this table at all, as its sibling benchmarked tables
  do; the Reference Report notes a row, a column, and a single figure that its own dataset withholds
  in the same way, there and in its tables of incidence densities, device-associated rates, exposures,
  patients exposed, secondary bloodstream infections, and infectious agents. Where its dataset
  withholds every figure of a table, or a case-mix figure, a sentence says so in its place, and the
  texts beside a withheld resistance table no longer call it empty. A confidence bound the index withholds
  stands withheld, never explained away as an interval the data cannot estimate; where that interval
  prints, the bound's own withheld note, at the cell, row, or column the mark reaches, speaks for it
  and the sparse-figure note steps aside, and where the table prints no interval a sparse row keeps
  its own sparse note.
- The Partner and Reference Report headers state the selected surveillance end dates, the range of
  surveillance-end dates the build bounded its dataset to, joined by an en dash, both ends included. The Partner Report
  shows what its caller selects and "All surveillance end dates" where its caller selects none; a
  Reference Report bounds its dataset at both ends by its own defaults and shows the range that
  holds. The date bounds reach data acquisition and the report as ISO `yyyy-MM-dd`, and a build
  refuses a reversed range rather than quietly selecting no record.
- The Patient Data Report shows every stay of a person, cancelled stays
  included, which its standalone generator asks the import for as well. In the
  sections on admission and on the end of surveillance, each stay stands under
  a heading of its own, in the same order; stays of the same admission date
  carry a number, and a cancelled stay says that it was cancelled. An
  antibiotic substance stored without its number of days is named, too.
- Where po4a has never written a locale's Quarto profile, `Build-ReferenceReport.ps1` now renders
  that locale from the English profile's title: it writes the title into a metadata file for the
  render, asks before the write under `-Confirm`, and skips the locale with its reason recorded
  where the write is declined, rather than print the report without its document title. A render
  declined at the prompt is recorded the same way. The build report carries `skippedLocales`,
  which lists every render the build skipped together with its format and the reason, an entry
  whose format is empty standing for every format of its locale, and stands empty when the
  build skipped nothing, so a reader can tell why fewer files exist than the build was asked to
  write.
- The Reference Report's overview list gives the number of patient records without a recorded
  birth weight, which belong to no birth-weight class. The reports of the birth-weight classes
  and gestational-age ranges do not give it, and a dataset stored without this count prints no
  entry for it.

### Changed

- **Datasets stored with 0.3.0-alpha have to be imported and calculated again.** neoipcr 0.0.0.9009 has
  redefined the rates, so it joins no table of a reference or a department's dataset that an earlier version
  calculated with one that it calculates now. Beside a reference kept from then, the Partner Report shows the
  department's figures alone and says so beneath each table that the old reference also holds. By itself, such
  a dataset still renders, with the figures that it holds. What else existing datasets need stands in
  [neoipcr's release notes](https://github.com/NeoIPC/neoipcr/releases/tag/v0.0.0.9009) under "What Existing
  Code and Stored Datasets Need".
- The same records can give other figures than with 0.3.0-alpha. Among the reasons are these: 8 validation rules
  (19, 29, 30, 33, 34, 37, 38, and 49) now take only the infection that they flag out of the analyses and keep
  the patient, whose whole record they removed; the new rule 63 removes the patient record; and a stay without
  an antibiotic entry counts in the patient-days, in which it was missing. The release notes of neoipcr describe
  every rate as it is now calculated.
- The table of the infectious agents found in infections and the two tables of resistances by infectious agent
  went down to the species. Without a further setting, they now give the reporting groups of the released
  classification, such as Enterobacterales or yeasts. `includeInfectiousAgentSpeciesTable` adds a table of the
  infectious agents found that goes down to the species, and `infectiousAgentRows` with the value `"ontology"`
  brings the species back into the two tables of resistances.
- The reports' builder scripts and the localization driver leave the caller's
  environment as they found it. A value that a build sets for one step, such
  as the locale, reaches the processes of that step alone, and the caller's
  environment stays as it was.
- The reports' tables now explain their abbreviations where they first print
  them. The first table a render prints that shows BSI, CVC, INV, NEC, NIV, PVC,
  or SSI adds an abbreviations footnote to itself, in the order of the alphabet, and
  every later table stays quiet about an abbreviation already explained; a
  table switched off marks nothing, so a later table takes its explanation
  over. An s directly behind the abbreviation is the abbreviation's own
  plural: a table that prints only "SSIs", as the SSI rate table's own
  strings do, explains SSI itself when it is the first table to print it.
  A translation that leaves the English abbreviation standing in some of its
  strings — a German table printing "CVC-associated" while the glossary
  writes ZVK — has each form explained at the first table that prints it. A
  glossary entry that writes the term out as a phrase in place of an
  abbreviation needs no explanation, and an entry whose expansion repeats its
  abbreviation, letter case aside, is left out. The
  entries join by the language's own clause separator. The expansions join
  the glossary. CI, printed as it stands, is explained nowhere.
- In the Partner Report's validation summary table, a rule one stored
  dataset's summary does not list now prints 0 for that dataset where the
  version stored in its metadata stands at or after the release of neoipcr
  that first held the rule: the 0 rests on the version that calculated the
  dataset, whose registry held the rule; it does not say the rules ran on
  the import behind the file. It stays blank where the stored version is
  older, missing, or unreadable, where no release from 0.0.0.9009 up lists
  the rule — rule 16 stood in the registry up to 0.0.0.9001 and is gone
  with 0.0.0.9002 — and for rule 45 on a
  dataset that kept its ineligible patients. So a dataset that neoipcr
  0.0.0.9008 or earlier calculated keeps its blanks.
- A build whose DHIS2 personal access token does not work says what is wrong
  with it and asks for a username and a password: where the value is neither a
  token nor a file with one, and where the server refuses the token, because it
  has expired or been deleted, for example. It ended with an error, a refused
  token's only once the build had begun. Where nobody can answer, as on a build
  server, it still does.
- The Reference Report's whole list of report details stands on the first
  page, the longest report's included, since the empty space below the
  title-page logo is smaller.
- Beside the effective analysis period in the report of a birth-weight class or
  a gestational-age range, the footnote says that the period is the one of the
  whole dataset, of which the report presents one class or range. It gave the
  period as that of the patients in the report. A Partner Report against such a
  reference gives each of its two columns the footnote that is true of it.
- The EU emblem in the footer of the Reference Report, the Partner Report, and
  the Partner Certificate is a vector drawing, made from the European Union's
  description of the emblem, and just over one centimetre high, where it was a
  coarse and smaller bitmap. The funding statement stands beside its middle.
- In the PDFs of both reports, a table that fits on a page stands on one: it begins on the next page where
  the current one has not enough room for it. Where that would leave more than half a page empty, a table with
  groups of rows, such as those of resistances, is divided between two of its groups instead, and one whose
  rows stand as a tree, such as that of the infectious agents down to the species, between two branches. A
  table directly beneath a heading, in a report that hides its texts, stays there; it divides at such a place,
  too, and else as before. A table longer than a page ends each of its pages at such a place, unless more than
  half of the page would stay empty. By the same measure, a section begins on the current page where more than
  half of that is empty, and otherwise on a new one, as every section did.
- The title page of the Partner Report holds the table of the reports' data also where that names many
  countries, about 40 of them. The table stood on the next page then and left the title page almost empty,
  as one with still more names does.
- The table of the records that the validation rules flagged names each rule and gives its number in
  parentheses, such as "Infection repeated within 14 days (49)". It gave the number alone. Each name links to
  the rule's section on the public page of the validation rules, in a released report to the page as it stood
  at the release.
- The table of the infectious agents found in infections explains itself in plain words: what a row's share
  counts among which infections, why the rows do not add up to 100%, what the Total gives, and what an
  identified infectious agent is. A dataset stored in the older form keeps its texts, since its rows count
  infectious agents and not infections.
- The texts and notes at the tables of both reports are shorter and say what their table shows. Among them,
  the notes on the validation rules' records say what the totals count and what another rule can still have
  removed, the table of the patients exposed explains its two counts, that of microbiological testing its
  column of tested infections, and the introduction of the Reference Report points to each table for its
  denominators. The Partner Report's introductions speak of the reference only where their table shows it.
- In the PDF, the infectious-agent table of the Partner and Reference Reports
  takes a landscape page of its own, which opens with the table's caption and
  holds its notes too. The section's heading and its texts stand on the portrait
  page before it; in a report that hides its texts, the headings stand on the
  landscape page. On this page and on every other landscape one, the header
  stands at the top and the footer at the bottom, both upright.
- The Patient Data Report names each infectious agent by its concept name. Its
  Surgical Procedures table names its group column "Procedure group", takes the
  body-site group of a procedure from all three of its ICHI codes, and lists
  every ICHI code the procedure records, not only the one that matched its
  group.
- In every language, the tables print their figures and interval limits with a
  thin space between groups of three digits from five digits on and with none
  at four, the way the text already formats the same numbers. They followed
  gt's locale, which grouped with a comma in English and with a dot in German.
  The decimal mark stays the language's own.
- The space between a number and the symbol of its unit, as in 1500 g, is the
  same thin space in the texts, the figures, and the title of a report by birth
  weight or gestational age, and no line breaks there. So is the one between a
  number of days and its "days" in the Patient Data Report.
- What a table's figures count, over what, and per how many now stands in the
  optional methods text of that table: the texts of the incidence-density,
  device-associated, secondary-BSI, risk-factor, and antibiotic tables gained
  their measures' denominators and scales, the device text following the
  NeoIPC Core Protocol's one rule of association for every device (version
  1.2, p. 20); the risk-factor text gives the catheter day and the day of
  ventilatory support their one definition of at least 12 hours on the
  calendar day; the incidence-density, device-associated, and SSI texts state
  the counting rules a reader needs for their figures — the days on which no
  new infection counts, clinical sepsis within the catheter- and
  peripheral-line rates, and the stays whose infections the SSI rate counts;
  the SSI-rate and exposed-patients tables gained methods texts of their own;
  the risk-factor and secondary-BSI texts follow the shape of their own
  table, as the infectious-agent texts do; the Reference Report's
  introduction says a patient record stands for a patient of one department;
  and the Validation Summary says in a single sentence that values in the
  records used for the report were corrected automatically, without changing
  the stored records. It prints only above a table that counts such a
  correction. The text and the table's caption named the coordinating centre
  as the one who made the corrections, which the import makes by itself.
- The Partner Report prints the tables of nosocomial and of device-associated infections for a
  department that recorded no such infection, with its zeros beside the reference, where it printed
  "No data.": no infection over the department's patient-days or device-days is a result to compare.
  Only a department without such days gets no table.
- The Partner Report's comparison with the reference shows an excess where the reference gives no
  quartiles, too. A rate is called high there as soon as it lies above the upper limit of the
  confidence interval of the pooled rate, whatever the department's own interval; it had to be more than
  ten times the pooled rate, with the two intervals apart. A low rate still has to lie below a tenth
  of the pooled rate, with the intervals apart. Such a rate raises the callout by itself and stands in
  a list of its own; it was mentioned only where another metric raised the callout, and in no list.
  The list of what is high gives the department's figure and the limit beside each name, since the
  table prints no interval of the pooled rate unless a setting asks for it. The lists of the
  antibiotic groups and the sentences on surgical procedures follow the same rule. The general
  sentence on the listed values says that they differ from the reference population, no longer
  "notably", since a rate can lie just above the limit. Where a reference dataset withholds a single
  quartile of a row, one that stands still tells what lies above or below it.
- The Partner Report's comparison texts name possible reasons for a result and judge no result as good
  or bad. High uptake of kangaroo mother care is no longer called "a positive finding", little use of
  the Watch group no longer "appropriate", and colistin resistance no longer "a critical concern". A
  low rate is no longer laid to "effective" care or prevention alone: beside them, every text on one
  names case mix, diagnostic practices, and chance as possible reasons, and beside a high
  device-associated rate also few infections without a device and, where the department used the
  devices less than the reference, little use of them. No text says any more which antibiotics work:
  where third-generation cephalosporin resistance alone is high, it points to the susceptibility
  results of each infection. The texts name the table on infectious-agent detection only where the
  report prints it with rows. The Partner Report's introductions, and the methods texts of both
  reports on the detection of infectious agents and on resistance testing, judge no result either: low
  device-associated rates no longer show a "successful implementation" of care bundles, high rates of
  secondary bloodstream infections no "delayed diagnosis" or "inadequate source control", and little
  resistance testing no "gaps". A high rate is a reason to look, and what is named is a possible reason.
- Where a department recorded no infection of a kind, no antibiotic, or no ventilatory support, the
  Partner Report's comparison says so and what the meaning of that depends on. It suspected incomplete
  data, or credited prevention and referred to a table that is empty for such a department. The
  sentence follows the lists of what is high, which it preceded.
- The Validation Report's message on a sepsis form without an infectious agent that does not meet the
  definition of clinical sepsis names systemic antibiotic therapy, as the protocol's definition does,
  where it said intravenous. Its messages on a manually entered name that cannot be assigned and their
  explanation speak of an infectious agent, where they said pathogen, and of a secondary bloodstream
  infection, where one said secondary sepsis. So do the message on a secondary bloodstream infection item
  that disagrees with what was recorded, and its explanation, where they said organisms. The explanation
  now quotes the names of the forms' fields, which keep that word, and no longer asks to clear them: with
  any answer but 'Yes', the form hides and clears the fields for the infectious agents of the secondary
  bloodstream infection by itself, so a reader who looked for fields to clear found only those for the
  infectious agents of the pneumonia or the surgical site infection. The report's own words spell enrolment
  and email alike throughout; only quotations of the screen say enrollment.
- The Partner Report's introductions say what a table or figure is for and when to look closer, and
  leave to the methods text that follows what a figure is and how it is counted; both said much of it.
  The introduction to the secondary bloodstream infections thus no longer gives the protocol's
  criteria, of which it asked for a match of the infectious agents in every case. A report built
  without its methods texts carries no such definitions.
- A report now loads neoipcr from a source checkout only when the environment variable
  `NEOIPCR_DEV_PATH` names one, and otherwise from the installed package; the reports no longer
  carry a path into a sibling `neoipcr` checkout of their own. Rendering the sources straight
  from a shell against a checkout therefore needs `NEOIPCR_DEV_PATH` set to that checkout, as
  the reporting image's service already sets it in its workspace mode; a standalone install
  renders unchanged. Before, the checkout beside the Surveillance-Toolkit was the default where
  it existed, and the dataset export's default named `Surveillance-Toolkit/neoipcr`, one
  directory short of that sibling checkout, so on a machine without an installed neoipcr the
  Patient Data Report's JSON export failed while its own PDF path loaded the checkout. A value
  naming a folder that holds no neoipcr, or a checkout of another package, now stops the render
  rather than going on with the installed package, naming the variable, the path as given and
  the folder the path was read from: the builders start the generator in the caller's folder and
  Quarto in the report's, so a build that fell back midway would calculate with a checkout and
  render with the installed package. Every load names the neoipcr it brought — the source load
  its folder, the installed load its version and its library — and the builders show that line
  in the build log at normal verbosity.
- The builders now quote every string value they hand to Quarto as a `-P` parameter, so the value reaches
  the report as the text it was given: a name or path holding `: ` once read as a nested key, one ending
  in ` #` once lost its tail, one starting with a space once lost it, and an identifier like `2024` once
  arrived as a number rather than as text. A value Quarto cannot read at all — one with a line break, or
  with a control character its reader refuses — is now refused by the builder before the render, naming
  the parameter, instead of dropping the parameter without a warning or failing with the value printed.
  A value that is empty or only whitespace counts as not given: the data step is called without it and
  no pair reaches the render.
- The case-mix distribution figures read the case-mix figures as the engine now returns them.
  The Reference Report draws the reference's counts per bin as a histogram beneath their
  density curve and counts its records from the marks; its marks may stand
  at the centres of the bins the engine rounds them to. The reference's bars and curve may
  leave out the lowest values, the highest, or both ends, so that single departments'
  numbers stay protected. Where the Reference Report draws bars, it
  hatches what is left out, from the panel's border to the end of the curve; its caption
  then says what the hatching means, and the alternative text names which ends, since no
  screen reader can show hatching. Whatever is left out counts in the box plot and in the
  figure's number of patients. The curve stands on the scale of a count per bin, in the
  Partner Report of the department's own. A reference dataset without counts per bin
  and curve renders with its box plot alone, one stored without counts
  per bin with its curve alone, and one stored before the marks carried the record count
  draws none of its counts, which cover the lowest and the highest values as well; the
  alternative text and the caption then name only what is drawn, while the box
  plots still show both datasets. The Partner Report's gestational-age axis breaks follow
  the department's bars: the middles of the completed weeks in a dataset the engine stores
  now, whole weeks in one that an earlier release of neoipcr stored. Its comparison of the median birth
  weight and of the median gestational age now weighs the department's
  median against the bin the reference median stands in, since a reference median may stand
  at its bin's centre rather than at the exact quantile. The sentence comparing the spread of
  the two distributions now speaks only where the interquartile ranges differ by more than
  one bin and by more than a fifth of the reference's, the most that rounding can move the
  reference's stored range, and two stored zero ranges no longer stop the render. A dataset's
  marks and density curve print only where its figure counts at least ten patient records
  with the measurement, and
  the department's bars print wherever the figure prints; the caption and the alternative
  text name the panels that stand, a Partner figure without a single department record and a
  Reference figure below ten records print a note in place of the figure, and both reports
  read the record count from the marks, falling back to an older stored figure's frequency
  table wherever the marks carry no count — including in a figure that joins an older
  dataset's rows beside a newer one's. The Methods section no longer describes these figures,
  whose captions say what each one draws.
- Every report now halts its render when a chunk fails, rather than typeset the R error into the body and let the
  chunks after it run on without what that chunk bound. The shared `common/error-halt-guard.R` replaces knitr's
  `error` output hook, so a failing chunk stops the render wherever it runs and the halt names the chunk that
  failed; the guard catches even a numeric `error` (evaluate's `stop_on_error`) that a chunk option sets and hides.
  No chunk carries `#| error: true` or calls `knitr::opts_chunk$set(error = TRUE)`. Halting is Quarto's own
  default (`execute.error: false`); the Partner Report and the Reference Report, which had set it to `true` in
  their `_quarto.yml` and so typeset the failing chunk's error, set it to `false` explicitly now, so a failing
  chunk there halts the render while its error is still evaluate's, before any hook formats it.
- `common/load-neoipcr.R` no longer attaches neoipcr. The source branch loads it with
  `pkgload::load_all(attach = FALSE, attach_testthat = FALSE)` in place of `devtools::load_all`, and the installed
  branch with `loadNamespace("neoipcr")` in place of `library(neoipcr)`; neither leaves neoipcr on the search path,
  and `attach_testthat = FALSE` keeps testthat off it too. Since the reports qualify every call `neoipcr::`, a bare
  call now finds no function and halts the render rather than silently running the package.
- The surgical sections name the surgical procedure rate table only where that
  table prints, so no page sends the reader to a table that was not printed.
  Where the stored dataset carries no surgical slot or a shape the report
  cannot read, the reports print a short sentence in the table's place, and the
  Partner Report's introduction to the table opens directly on the case-mix
  prose. There, and where the surgical procedure rate table is switched off and
  the surgical site infection rate table keeps the section, the Reference
  Report's opening sentence closes without the reference.
- The report builders read their switches by the value bound to them, not by
  their presence: an explicit `-Switch:$false` now turns the switch off rather
  than reading as an omission, and the value the switch holds is what reaches
  the render. The two patient-selection switches of `Generate-PartnerData.R`,
  `-n`/`--includeNonCorePatients` and `-t`/`--includeTestData`, take a
  `<true|false>` value and stand true when the flag is given alone.
- The Partner Report's header states the reporting period the build passed, its
  two dates joined by an en dash, beside the instant the import finished; a
  report without two such dates states none.
- The reports print a date as the day, the month's name and the year from
  each report language's own strings, no longer leaving the layout to the
  rendering machine's locale, and timestamps as the time of day in UTC; the
  report headers, the validation problems, the partner certificate and the
  patient data report all follow this.
- The captions, notes and headings of the tables of both the Partner Report
  and the Reference Report, and the string layers the reports read for them,
  now speak of infectious agents where they spoke of pathogens, as do the
  Partner Report's introductions and comparison texts, and the resistance
  table's name, heading, and introduction where they spoke of organisms; the
  defined term "recognized pathogen" stands, as it marks the contrast with the
  common commensals. The texts that print only for a dataset of an older
  release still carry the older words.
- The introductory list's "Average surveillance period per patient" is now
  "Mean surveillance time per admission" and divides the patient-days by
  the admissions instead of the patient records: the figure answers how long
  an admission stood under surveillance, which is what its name says. Where
  the admissions count prints exactly zero, it says "Not available", since a
  mean over no admissions is neither zero nor a dash; where a count behind
  the mean cannot be read, it prints that count as it stands, like every
  other count in the list.
- Table captions are set in title case and lose their trailing period, and two
  captions now read the section heading's own string instead of a near-duplicate
  of their own in the string layer.
- Labels read "Number of" where they read "No of", patient-days is hyphenated
  where a label names the unit while "Sum of patient days" stands unchanged, a
  numeric range and a joined period take the en dash ("1500–2500 g"), and weeks
  print "wk" in tables and figures while running text spells the word out.
- The two antibiotic-use tables no longer carry the source note describing the
  "Days with any antibiotic" measure, which is not the measure they print. The
  Reference Report's table of risk and protective factors has it for a dataset of
  the earlier shape alone, since its headings say what each row counts.
- The Partner and Reference Reports now print the confidence intervals and the flags their
  calculation engine stores, instead of deciding sparseness from raw counts again at render
  time. Every merged interval reads its bounds and its open sides from the data: an open upper
  limit prints as `open`, an open lower limit as the measure's minimum, and a figure the engine
  could not draw an interval for stays bare with a note that its uncertainty cannot be
  estimated from the data. Where a quartile's interval prints `open`, as in "3.2 (2.5–open)", a
  note says that too few departments enter the quartile to give a limit. The footnotes on the
  interval columns of every table follow the stored flags —
  sparse data, degrees of freedom, few patients, no interval — the department's own figures and
  the benchmark reference's independently of one another: an interval of uncertain width is laid
  to few departments at a pooled figure, and at a department's own one to its infants, who are few
  or contribute very unequally. Where the quartiles' intervals print, a first quartile of 0 that
  rests on departments without an event has a note that gives their number. Where the reference gives no
  quartiles, the Partner Report compares a rate with the pooled figure only where that carries
  none of the engine's flags; a set or unreadable flag suppresses the comparison. The old
  relative-width test stands only for datasets stored before the engine, which keep their
  rendering, their raw-count rule and that test.
- Where a stored department dataset was calculated at another sparse-data threshold than the chosen
  reference, the Partner Report shows the department's own figures, without the comparison, under a
  note that names both thresholds.
- Both reports print the sparse-data threshold of the data they render, which the calculation
  stores with the figures — in the dataset, or in the comparison join it builds over two
  datasets: the footnotes on rows flagged as resting on too few events now name the threshold
  those rows were tested against. Where the Partner Report calculates its department data
  beside a reference, it calculates it at the reference's stored threshold, which is the one
  the benchmark's merged figures are flagged against.
- The surgery tables of both reports are rebuilt on neoipcr's two-measure
  surgery table: each procedure group's row, replacing the old categories,
  gives the share of patients with at least one surgical procedure of that
  group and the operations per patient operated on, the reference quartiles
  beside the department's own figures in the Partner Report and the
  reference's own in the Reference Report. "No." replaces "N", standing for
  each measure's Counted, and every interval of both measures merges into the
  cell it qualifies. The department's own columns are headed "Rate", since
  they hold no pooled figure. A department that departs from the reference is
  called out per measure, against that measure's reference. The groups that a reference
  dataset gives together stand in a row "Other procedures", named in a note,
  and in the Partner Report the row of each of them points to it in place of
  the reference's figures. The Reference Report's surgery
  paragraph now quotes the figures the engine records beside the table; the
  average it gave is reworded, not removed, and stands as the operations per
  patient operated on, while the sentence that surgical site infection rates
  are not calculated has gone. The paragraph reads in the singular at one
  patient operated on, and where one of its figures is missing, the section
  opens with its table or the table's note.
  Both reports read the engine's table; a dataset without surgical
  procedure data prints the table's no-data note. A dataset storing its
  surgical procedure data in an older release's form prints a sentence in
  the Partner Report saying this report cannot show it, and the table's
  no-data note in the Reference Report.
- The Validation Report's summary of rule 54 now names both rules that report a repeated
  substance's entries instead of that rule, one for each bound the entries' sum exceeds.
- The Validation Report's problem detail on the missing birth weight now asks for the infant's
  weight immediately after birth, from the birth register or the delivery or transfer records, and
  for the estimate the NeoIPC Surveillance Protocol allows the treating physician where that weight
  is unknown; the first weight taken in the department can be a later one, which the Protocol's
  definition of the birth weight excludes.
- The Validation Report's message of rule 49 now gives the days between the infection and the one it
  is measured against, the patient's last infection of the same type that itself stands as a new
  infection, and the detail on the 14-day rule walks the validation's own steps: on one date the
  infection no microbiological test confirmed is the one reported, and a reported form opens no new
  interval.
- The Validation Report's note on warnings no longer says that warnings alone keep the patient record
  out of removal. It says what holds: warnings remove nothing, the messages that report an infection
  the analyses leave out on its own remove that infection while the patient record stays, and the
  other messages remove the patient record.
- The Partner Certificate reads its certified period from the department's stays: the two
  year values now join the events by the stay's department (`enrollment_department_key`)
  instead of the plain `department_key` neoipcr retired from the events table. A form
  of the department's stay recorded under another organisation unit now counts in the
  department's certified period.
- The Partner Report now defaults the secondary bloodstream infection table
  and the antibiotic utilization table on, where both needed a parameter.
- The antibiotic utilization table is captioned "Antibiotic Use by ATC 4th
  Level and Substance", naming what its rows stand for; its footnote and the
  texts that introduce the table say the substances are grouped by their ATC
  4th level, which the WHO classification describes as a chemical,
  pharmacological, or therapeutic subgroup.
- The antibiotic-utilization and risk-density tables of both reports render
  the days-of-therapy shape of the calculated datasets: the substance use rate
  stands as days of therapy per 1000 patient-days, a second common-header column
  set gives the share of the patients given any antibiotic who received each
  substance or group (its own "N" counting patients, and, in the Partner Report
  alone, an outlier callout), with the notes of the use rate on sparse data,
  few degrees of freedom, and an uncertainty that cannot be estimated, the
  AWaRe column prints "Not classified" on a substance its metadata give no
  category, and the table of risk and protective
  factors gives the antibiotics under three headings, each of which says what
  its rows count and in what unit: the patient-days with any antibiotic, the
  days of therapy by AWaRe category, those of substances without one among them,
  and the shares of Access, Watch, and Reserve in all days of therapy, whose
  count is all days of therapy. A stored dataset of the earlier shape renders the
  earlier table, with its per-100 rate, its substance-days wording, and its
  rows.
- The nosocomial infections section of both reports opens with the counts the
  methods define, the severe infections recorded and the infants among all
  infants with at least one among them; each count's sentence agrees with it,
  so one infection and one patient read in the singular. The patients with at
  least one stand in a slot of the calculated datasets; a count of that slot
  the dataset lacks or that is not a single number ends the opening's
  patients clause at the severe infections, whose figures stand. The
  opening's introduction prints only where the dataset carries a
  severe-infection count; where the count is there but is not a single
  number, the opening leaves its figures out and says so rather than the
  render stopping, and where the dataset's validation summary records a
  finding the note also points at the Validation Report, which names the
  flagged records and how to correct them. The Partner Report's comparison
  with the reference dataset falls back the same way, to its own note; that
  one stands bare, since a partner can build a Validation Report over their
  own departments only.
- The infectious-agent section of both reports opens with the recorded agents
  and the confirmed infections they stand in, agreeing with both counts, and
  gives, per infection type, the infections with an infectious agent recorded
  and the share of the tested infections they are, and for pneumonia and
  surgical site infection how many of the type's infections were tested; the
  pooled detection share, which followed each department's mix of infection
  types, is gone, and a type the dataset lacks or that has no infections
  leaves its clause out. The section's introduction prints only where the
  dataset carries its counts, so a dataset calculated before the
  infectious-agent columns keeps rendering with that introduction left out;
  where the introduction prints but a count is not a single number, or two
  counts contradict each other on a dataset calculated by neoipcr
  0.0.0.9009 or later whose count contract rules that out, the introduction
  leaves its figures out and a note naming the counts it withholds stands in
  their place; where the dataset's validation summary records a finding, the
  note carries the pointer to the Validation Report too. An older dataset
  prints the counts it holds. The opening closes its own sentence now,
  secondary-infection tail included, so the note can replace the sentence
  whole. The per-infection-type sentences stand and fall with that opening:
  where it leaves its figures out they print nothing, and where it prints
  but the type figures cannot, a sentence of its own says so, the Validation
  Report hint riding on either where the dataset's validation summary
  records a finding.
- The prose of both reports takes its decimal mark from gt's own formatter for
  the report language and territory, the mark the tables print: the comma
  that French, Turkish, Afrikaans, and Ukrainian take and the dot that
  Spanish (Mexico) takes arrive where a fixed language list had missed them.
  The mark is read where the report locale is built, and the formatted
  decimals of the dataset resources — the mean surveillance time and the
  surgery measures — print at the same mark.
- Where the calculated datasets carry them, the incidence density table grows
  the kinds rows beneath primary sepsis/bloodstream infection and beneath
  necrotizing enterocolitis: laboratory-confirmed bloodstream infection with
  a recognized pathogen or a common commensal, clinical sepsis, and surgical
  and medical NEC. Where there were some, the footnote of the
  recognized-pathogen row gives the bloodstream infections whose positive
  culture names an infectious agent the list cannot classify, and the surgical NEC footnote gives the criterion of
  the NeoIPC Core Protocol, extensive bowel necrosis over 2 cm of bowel.
- `Build-ReferenceReport.ps1` reads from the dataset it renders how many departments
  contribute to it: an online build acquires its dataset through R before rendering even
  when it asks for no json output, and a `-DataFile` build counts the file it names, so
  both modes need Rscript now. A build whose dataset has fewer than 5 warns with the count
  it found, renders nothing, keeps the dataset for inspection, and reports itself cancelled
  with exit code 1; the dataset of a build that completed stays removed as before.
- `Build-ValidationReport.ps1` whose filter matches no department warns, reports the build
  cancelled in its build report, and ends with exit code 1, where it ended with 0 and no report;
  a batch calling it can now tell an empty scope from a build that ran.
- The build report writer the 5 report builders share delivers a JSON report to the path a build
  asked for even when the build cancels before its first output: a parent directory missing on
  the way is created, which no render had created for the default `_output` directory.
- `-Quiet` on the 5 report builders silences everything that is not at least a warning: the
  builders' generating notices and the build summary of the shared report writer are gone, where
  both stayed before, and the render helpers write a failed child's error lines to the error
  stream instead of the console. A build that fails now gives its reason on the error stream,
  quiet or not: each error the build collects, once, and the failed status with it.
- The Validation Report's early-onset and stay rules 29, 30, 33, 34, 37, and 38 tell the reader how
  the report arrives at the day it judged: the rule descriptions say the day of life and the day of
  the stay are derived from the dates, the day of life taking its base from the admission form,
  rather than read off the infection form; the stay summaries name the third-day boundary the rules
  apply; and problem details 19 and 20 name the cut-off each finding rests on — the Protocol's
  72-hour window after birth, and the Protocol's day-3 cut-off for transferred or readmitted
  infants, which the report applies to every admission. Problem detail 19 states the window the
  rules flag (days 1 to 3 of life), and solution 18 now also leads through a wrong day of life
  recorded on a transfer or readmission after the day of birth.
- `Build-PartnerReport.ps1` and `Build-ReferenceReport.ps1` format the reporting-period bounds they
  forward to data generation and the render, and the timestamps in the file names they write, with
  the invariant culture: under a culture of the Buddhist calendar, such as th-TH, a bound reached
  the report 543 years off and a file name was written with that calendar's year. The Reference
  Report wrapper now takes the bounds as dates, as its Partner counterpart already does, and
  accepts them as ISO dates whatever the session's culture.
- The surgery methods give the table's two measures, the share of patients with at least one
  surgical procedure of the group and the operations per patient operated on, in place of the
  earlier single rate per 100 patients; the risk-factor methods name the 2025 edition of the
  WHO AWaRe classification.
- Unknown interval-setting values now stop the render with a message naming the part
  and the accepted values: an unknown part, an empty value, and an empty part left by a
  doubled, leading, or trailing comma. Before, a part a report did not know fell away in
  silence and the report printed fewer intervals than the reader asked for. The convenience
  values "all" and "none" stand alone: beside another value they are refused, by the build
  scripts at the start of the build and by the reports in the render. A value is trimmed
  before it is compared, so " all " with its spaces selects everything. Every value in
  use stands: the reports' own defaults, the presets, and the values the build scripts
  and the NeoIPC apps pass.
- The Partner Report places a department's rate in the reference range by the figures its tables
  print, at 1 decimal, since a reference dataset stores its quartiles and confidence limits at that
  precision. A rate that prints as the third quartile does is no longer called above it, and one
  that prints as 0.0 but has an event behind it is still told apart from none recorded.
- Both reports say of a pooled figure to which fewer than 5 departments contribute that this is why it
  has no confidence interval. A reference dataset leaves the interval out there whatever the data
  would allow, so that single departments' numbers stay protected.
- Both reports say of a reference's figure over surgical site infections that has no confidence interval
  what its interval needs: in the table of the infections' rate, a number of departments and procedures
  in the row; in the tables of secondary bloodstream infections, of microbiological testing, and of the
  infectious agents, a number of infections in the figure, and of departments and procedures behind the
  overall rate of these infections. The reference dataset states the numbers, and the
  Partner Report names the reference, since a department's own figure has an interval from fewer.
- Where a department has too few infants to show how much their events cluster, the confidence interval
  of its own figure in the Partner Report follows the clustering of the same events over all patients
  of the reference dataset. Those intervals were often too narrow. A figure that enough infants carry
  keeps the interval of its own data. The reference of a birth-weight class or a gestational-age range
  holds no such information, so `Build-PartnerReport.ps1` takes the overall one of the same period
  beside it, with `-OverallReferenceDataFile`, for these intervals alone; without it, every figure keeps
  the interval of its own data, and the build warns.
- Both reports print the confidence limits of a reference's share from sparse data as whole percents,
  "33.3 (14–57)", since its dataset stores them so, to protect single departments' numbers. A dataset
  that holds such limits with decimals prints them rounded outwards. A department's own share keeps
  its limits at 1 decimal.
- Both reports print a limit of a reference's pooled rate that is a whole number from 10 on without a
  decimal, "8.3 (4.1–17)", since the dataset of the reference rounds many of them to two digits. The
  limits that no dataset rounds so keep their decimal: a department's own, those of a share of
  patient-days, such as that of the days with a device, and all of a dataset that the release 0.0.0.9008
  of neoipcr calculated.
- In the PDF, the table of antibiotic use of both reports stands on a landscape page of its own where
  it prints the confidence intervals of its quartiles, or in the Partner Report those of both the
  department's and the reference's pooled figures; its heading opens that page. On the portrait page,
  it has new column widths. Its intervals and the heads "AWaRe" and "Pooled" printed over the columns
  beside them.
- In the PDF, every table of both reports repeats its column heads on each page it runs over. In most of
  them, rows on a further page stood without heads, or the heads alone at the foot of a page.
- The methods of both reports say that a reference shows a row's quartiles from 15 departments on,
  where it took 5, and why, and what a department needs to enter them. Beside a dataset of an earlier
  release that holds quartiles of fewer, they keep the earlier text.
- A table of either report in which no row shows a quartile prints none of the three columns, and the others
  take their room. In a table of two measures, this holds for each of them. The note beneath the table then
  names no departments that enter quartiles. Where the reference gives no quartile for any table that a report
  is to show, the methods no longer explain them or say that few infections often leave them out. The columns
  stood there with a dash in every row.
- `Build-ReferenceReport.ps1` with `-BirthWeightFrom`, `-BirthWeightTo`, `-GestationWeeksFrom`, or
  `-GestationWeeksTo` imports the patients of every birth weight and gestational age and narrows the
  calculation to the bounds. The import of a class's report therefore takes as long as the overall
  report's, where it read the class's patients alone. The bounds of a published class or range give the
  report that `-EditionSet` builds for them, with the same figures withheld, and its slug stands in the
  file names. Any other bounds withhold nothing for the published reports' sake, so neither such a report
  nor its dataset is for publication: the build, the data generation, and the report's own import warn, and
  the file names contain `NOT-FOR-PUBLICATION`. So do those of a report rendered with `-DataFile` from the
  dataset of a class that an earlier neoipcr calculated without withholding anything. Every report with
  bounds takes the `class-range-edition` preset, since its dataset holds only the tables that this preset
  leaves, also with `-DataFile`.
- `Build-ReferenceReport.ps1` writes the archive of `-BackupDataset`, which holds the records of every
  patient of the import, to a folder outside the output directory: that of the new parameter `-BackupDir`
  or, without one, of `-UnwithheldTwinDir`. A build with neither is refused, and so is one on Windows whose
  path of this folder has two percent signs, between which `cmd` can put an environment variable's value. The
  archive stood beside the reports, in the directory from which they are published. The build and `Generate-ReferenceData.R` refuse
  an empty password, or one of blanks alone, before the import, where they wrote the archive without one and
  reported a success. On Windows, they also refuse a password with a quotation mark, a percent sign, a line
  break, or a backslash at its end, since the archive then took another one than the password typed. A missing
  7-Zip ends the run before the import too.
- `Generate-ReferenceData.R` takes for `--backup-dataset` only the path of a new file that ends in `.7z`, and
  otherwise ends before the import. It wrote no archive, and did not say so, where the path was empty; lost the
  import's result where 7-Zip could not add to the file that stood there, or gave the archive another name; and
  kept in the archive what such a file already held.
- `Build-ReferenceReport.ps1` writes each dataset under a name that contains `NOT-FOR-PUBLICATION`, and gives
  it the name of its report only once it has read that at least 5 departments contribute to it. A dataset that
  a failed or cancelled build leaves behind had the name of a published one. The build names the files that it
  leaves behind at its end, and in the field `leftBehind` of the report that `-JsonReport` writes.
- `Build-ReferenceReport.ps1` and `Generate-ReferenceData.R` end before the import where one of their files
  cannot be written: in a folder that cannot be made or takes no file, or in an output directory that lets no
  file be renamed. They lost the import's result there. When the writing of a set breaks off,
  `Generate-ReferenceData.R` removes its own files also in a folder with brackets in its name. It took the name
  for a pattern, and could remove files of the same name in another folder.
- The build scripts of all five reports stop at each of their refusals, also for a caller who runs them with
  `-ErrorAction SilentlyContinue` or in a session that silences errors. They went on there, and built the
  reports with other settings than those asked for, such as without the preset whose name was mistyped.
- A build of any of the five reports that fails says the same whatever its caller's session does with errors:
  what failed, the build's status, the files it wrote, and its warnings on files that it leaves behind. A
  session that stops at errors lost what came after the first line of the error, and one that silences them
  the error itself. In a session that stops at errors too, a build of several departments now goes on with the
  next one after a failed one, and a failed build no longer stops the script that called it: that script has to
  look at `$LASTEXITCODE`, which is 1 then. A refusal, such as of a file that does not exist, still stops it.
- The builds of the Partner, Validation, and Patient Data Reports and of the Partner Certificate refuse an
  `-OutputDir` that is a file or cannot be made, and the last one a `-SignatureImagePath` that is missing or no
  file. They showed an error and went on. They refuse before they ask for the user's name and password.
- `Build-PartnerCertificate.ps1` takes a relative `-SignatureImagePath` from the caller's location. It took it
  from the folder of the certificate's sources.
- A file that the caller of a build names on a drive of PowerShell's own reaches the report. R and Quarto were
  given a path that they could not follow. `Build-ReferenceReport.ps1` refuses a missing file of validation
  exceptions itself, before it starts R.
- The build scripts of all five reports take a tilde at the start of `-OutputDir` for the home folder, and a
  path on a drive of PowerShell's own for the folder it stands for. They made a folder named `~` in the
  caller's location, so the records in a Validation Report or a Patient Data Report could land in a checkout.
  From a location that is no folder, such as the registry, a relative path is refused.
- The NeoIPC logo on the title pages and in the page headers of the PDFs is vector artwork in the
  brand's exact colours, sharp at any size, at the place and in the size of the picture it replaces.
- The methods of both reports describe the confidence intervals that the figures beside them have, which
  allow for events that cluster in the same patients and departments; for a dataset that an earlier release
  stored, they name that release's methods. The Partner Report adds whether the department's own intervals
  take the clustering found in the network. The methods also state how a figure whose uncertainty cannot be
  estimated prints, without an interval and with a note that says so, and that the report's rates are crude.
- The Reference Report of a birth-weight class or a gestational-age range names it on its cover and in the
  title of the PDF or HTML file, as its citation does, and also where the report carries no citation. The
  title was that of the overall report.
- Only a list of validation exceptions that the caller names counts, by `-ValidationExceptionFile` or the
  report's `validationExceptionFile` parameter. A render of the Partner or the Reference Report applied a file
  `validation-exceptions_ref.csv` in the folder of its sources without a word, and warned where there was none.
  Whoever relied on that file has to name it now.
- `Build-PartnerReport.ps1` names the class or range of the reference that it was given in the names of its files,
  such as `…_Partner-Report_<department>.500-999-g.en.pdf`. The reports of one department against several
  references differed there in their time alone.
- The files of one build of the Partner Report, the Partner Certificate, or the Validation Report all begin with
  the time at which the build started, in UTC and with its `Z`, as the build's JSON report does. The reports of
  single departments had the local time of each render, without a zone.
- `Build-ReferenceReport.ps1` names each dataset as it begins to calculate it. Up to ten calculations, each of
  minutes, followed the import without a word.
- The builds show the rules that a PDF breaks beneath Quarto's warning "PDF validation failed", where veraPDF
  gives any. They showed the first line alone.
- `-Verbose` and `-Debug` show the lines of the renders and of the data steps in the builds of all five reports,
  and not only in that of the Partner Report. `-Verbose:$false` and `-Debug:$false` no longer count as asking for
  them.
- The Partner Report, the Reference Report, and the Partner Certificate import patients, stays, and events at
  neoipcr's pseudonymized tier, without the id of a patient. Their figures are those of a full import, which
  adds identifiers alone and stays with the Validation Report and the Patient Data Report. The Partner Report
  imports no name of its department or hospital either. Of a patient's attributes, the Partner and the
  Reference Report import the birth weight and the gestational age alone; they took the sex, the delivery mode,
  and the number of siblings as well, which nothing in either report reads. All three need neoipcr 0.0.0.9009 or later, and name it
  where an older one refuses such an import.
- The archive that `Build-ReferenceReport.ps1 -BackupDataset` writes holds no id of a patient, no name or code
  of a department, and no free text, but each patient's birth weight, gestational age, and exact dates. It held
  the id of every patient, the descriptions of the procedures and the signs of infection as they were typed,
  and where the build had a list of validation exceptions, the departments of that list. The figures can be
  calculated from it again, but neoipcr's `validate()` cannot run on it.
- The Partner Certificate says that a department has no completed stay in the period asked for, or that the
  code may be wrong. It said that it could not find the department.
- The signatory's name and the date print over the signature on the Partner Certificate, so that an image
  without a transparent background hides neither.
- The footer of the Partner Certificate stands half a centimetre higher, and the signature, the name, and the
  date with it. An office printer, which leaves the paper's edge blank, could cut off a strip of the EU emblem.
- `compatibility.yml` declares neoipcr `v0.0.0.9009`, the release these reports were validated against and the
  first that all five run with: it validates an import without any identifier of a patient, as the Partner Report,
  the Reference Report, and the Partner Certificate make it, and holds functions and validation rules that the
  Patient Data Report and the Validation Report need. neoipc-app stays at `v0.3.0-alpha`, whose field for the
  sparse-data threshold has no effect any more.

### Removed

- `reports/common/getDataset.R`, a script that wrote a full import, with the patients' ids, to a JSON file. No
  report used it, and it failed before its import unless it was told to skip the validation.
- The `sparseDataThreshold` parameter of both reports, their language wrappers, and both build
  scripts: a threshold is set where the figures are calculated (neoipcr's
  `calculate_reference_data()`, `calculate_department_data()`, and `get_benchmark_data()`), not
  on the page that prints them.

### Fixed

- A calculated dataset holds the names of the antibiotics in English, whoever imported it. DHIS2 gave them in
  the database language of the account that imports, so where the instance holds translations, the tables of
  antibiotic use could print German names in an English report.
- In a Partner Report from a comparison that neoipcr 0.0.0.9008 or earlier stored, the texts on the tables of
  infectious agents name a row as the table does. They printed "enterococcus spp." or "Enterococcus Spp.".
- The PDFs of the Partner and Reference Reports no longer give an included
  figure a transparency group twice. LaTeX's graphics driver wrapped every
  PDF it includes in a group of its own, and the figures from Cairo bring one
  of their own, so the object of each case-mix figure carried the `/Group` key
  twice, which a PDF dictionary may not have. The reports turn the driver's
  group off, so that each figure keeps its own.
- The HTML reports no longer offer "PDF" and "MS Word" as other formats. Both links led back to the page itself,
  since each format's file has a name of its own.
- The Partner Certificate renders on Windows with a signature image that lies outside the folder of its
  sources. The path lost its backslashes, so that LaTeX did not find the image.
- The builds of the Partner Certificate and of the Validation Report leave no images beside the PDF, which
  holds them. The certificate's left a copy of the signature where its image lay in the folder of the sources,
  and the Validation Report's its screenshots.
- The Partner Report's table of secondary bloodstream infections gives the formula of its rate also in a
  report without reference data. It stood only in the layout with a reference.
- A render with neoipcr from a local source no longer installs the package that loads it, which was
  `devtools`. Without `pkgload`, it stops and names the command that installs it.
- In the PDFs of both reports, a table with group headings ends at the text's right margin like every
  other table. It stood 4 mm beyond it.
- The notes under a table in a Partner or Reference Report no longer stand as one block the page
  cannot divide: a block that does not fit under the table now continues on the next page where it
  left off, instead of jumping whole and leaving the space under the table empty. A note of up to
  three lines stays whole, and a longer one divides with at least two lines on each side. The LaTeX
  log no longer warns of an overfull line beneath every table with notes either — the notes were
  never too wide, it was the block that could not break.
- A row label of a Partner or Reference Report table that wraps keeps its indent on every line of
  itself, the bold italic name of an order or a genus included, and each further line begins exactly
  under the text of the first. The indent stood on the first line alone, so the continuation of a
  long infectious-agent name began at the cell margin and the row's level in the tree read away on
  the wrap.
- The Reference Report recommends the departments' median for a comparison only where a table prints
  one, and points to a table only where that table prints figures.
- The introduction of the Reference Report names a denominator only where the report prints a rate over it,
  and speaks of infectious agents only where the report has a table on them. The report of a birth-weight
  class or gestational-age range has none on infectious agents or surgery, yet gave the denominators of
  three such rates, two of them as an earlier release defined them, and patient-days as that of the
  device-associated incidence densities.
- The introductions of both reports no longer say that every table has a formula that gives its
  denominator. The table of the patients exposed has none.
- The Partner Report prints the opening texts on diagnostics, on risk and protective factors, and on
  surgical procedures only where a table of the section prints. They stood without their headings
  otherwise. The Reference Report prints its text on risk and protective factors only with the table that
  the text points to.
- The methods of both reports say that the pooled rate divides the events of all departments by their
  combined denominator. They called it a mean over the patients, which it is not.
- In the PDF, the Partner Report's tables of secondary bloodstream infections and of microbiological
  testing have new column widths, so that the intervals of the reference's pooled rate and of its
  quartiles stand apart.
- Every HTML report that `Build-PartnerReport.ps1` and `Build-ReferenceReport.ps1` write holds its own
  figures of birth weight and gestational age in one file. The figures stood in files beside
  the report, named alike for every report in a folder, so that after a build of several departments, or
  a further build into the same folder, all HTML reports there showed the figures of the last one.
  Reports in languages without a source file of their own shared them with the English report too. PDF
  and DOCX files always held their own figures. The single HTML file is not wholly self-contained: its
  display-math formulas load MathJax from the web when the report is opened.
- The sentence that stands in place of a table without data prints as a sentence in the Reference
  Report's tables of antibiotic use and of resistance rates. It stood in a block of code there, with
  its markup around it.
- The formula under a rate table stays on its page. A formula does not wrap by itself, so the one
  under the table of infectious agents ran over the edge of the page in English, and further in a
  language with longer words; a long numerator or denominator now stands in several lines.
- The Total of the infectious-agent tables, and of the outlier texts that quote them, takes the
  name the report's own language gives it, where every edition printed the English word.
- Footnotes and texts that said something wrong or unclear: the count of the resistance-test table
  is of the infectious agents tested, not of the resistant ones among them; "n.o.s." is explained
  for a genus and for a group within it, such as the coagulase-negative staphylococci; and a
  single-country report speaks of its country, not of "the individual countries".
- The Validation Report's instructions lead where they should. A completed enrolment without a
  Surveillance End form is opened, reopened, and completed again; the text sent the reader to the
  instructions for deleting a patient record. The instructions for adding a form say that a
  completed enrolment has to be reopened first. The red button that deletes a patient record is told
  from the red button of the enrolment, and the buttons and dates are named as Tracker Capture and
  the forms show them, the admission date among them, which the list of unused exceptions called
  the enrolment date. The note on warnings names the rules that remove an infection alone, and the
  five reasons of rule 72 and the five messages on antibiotic substances are numbered.
- The Partner Report's interpretation texts compare a department's rates with their partners the
  right way round. Every release through `reports-v0.3.0-alpha` took much use of a device for a
  protection and much human milk or probiotics for a burden, so a high rate of necrotizing
  enterocolitis with little human milk read "despite low human milk exposure", a high rate of
  CVC-associated sepsis/BSI with much CVC use read "despite elevated CVC utilization", and the
  advice that followed belonged to the opposite case. Now a high device-associated rate is
  "consistent with" much use of the device and stands "despite" little of it, and a high rate of
  necrotizing enterocolitis is "consistent with" little use of human milk or probiotics; the advice
  follows the comparison. Devices share one text only where the use of each tells the same about its
  rate, the total of ventilatory support and its two kinds included.
- The Partner Report no longer lays a low device-associated rate to little use of the device: the
  rate is one per 1000 device-days, which has the use in its denominator already. Where the
  department used the device little, the text now adds to the possible reasons that chance weighs
  more where the low use means few device-days; where its use is ordinary, much, or unknown, it adds
  nothing of the kind.
- The Partner Report's text on primary sepsis/BSI names the catheter whose rate it compares with,
  and both together only where they stand alike. One stood for the other before: beside a low
  sepsis/BSI rate, a CVC-associated rate above the reference range and a PVC-associated one below it
  read "low device-associated sepsis/BSI rates", followed by a sentence on effective prevention. A
  rate above its range now speaks first, and no such sentence follows it. Rates that contradict the
  sepsis/BSI rate are said to do so, where the text called them "within the reference range", and
  that a high sepsis/BSI rate may come from infections without a device is said only where the rate
  of every catheter in use is known and contradicts it, and where the department used none, which
  read the advice on catheters before. In the same way, a rate associated with invasive or
  non-invasive ventilation that is above its range speaks before the rate for any ventilatory
  support where that one is not, and a department that supported nobody's breathing is no longer
  advised on ventilator care.
- Every row that the Partner Report compares with the reference is listed where it stands outside. A
  total, such as any ventilatory support or any antibiotic, was left out as soon as one of its parts
  was listed or spoken of, so that an excess in it stood nowhere; it is listed with its parts now, and
  every metric that no text of its group speaks of is named in the general sentence. The overall row
  of the surgical procedures and the single substances of the antibiotic table have no comparison
  text, as before. In the list the use of any ventilatory support carried the name of the pneumonia
  associated with it, and any antibiotic the bare code "ab"; by reporting group, Enterobacterales
  stood twice.
- The Partner Report's comparison texts claim only what the reference shows. They say "reference
  range" of no metric that was judged by the pooled rate for want of quartiles, "across infection
  types" of no single type, and nothing of the Access or Watch group, or of carbapenem resistance,
  where the reference gives nothing to compare it with. A missing quartile is no longer "not yet
  available", since a row of rare events may never have one, and the note under the table of secondary
  bloodstream infections no longer lays it to fewer than 5 contributing departments, which it said
  whatever their number. The note that resistant infectious agents can explain an antibiotic rate
  prints only where the Watch or the Reserve group is high. A high positive share is laid to the
  choice of the infections tested and to sampling, where the text named thorough workup, which for
  pneumonia and surgical site infections tends to lower that share.
- The Partner Report's texts on the AWaRe groups no longer contradict each other. Little use of the
  Watch group is not called conservative beside much use of the Reserve group, a Reserve group that is
  high alone is not followed by a shift towards broader spectrum, nor three high groups by a signal of
  the Watch group, and a group that the department did not give is not said to stand higher than
  another.
- Where the rates of both catheters, or of both kinds of ventilation beside an ordinary rate for any
  ventilatory support, compare alike in the Partner Report, the text gives the advice on each. It gave
  that on the first alone.
- The Partner Report leaves the devices out of the explanation of a high sepsis/BSI or pneumonia rate
  only where the department is known to have used them no more than the reference does. These rates
  are per patient-day and the device-associated ones per device-day, so much use can carry the whole
  excess although each rate per device-day is low.
- The Partner Report's text on necrotizing enterocolitis names the partner that explains the rate
  before one that contradicts it, so little use of probiotics no longer goes unmentioned beside much
  human milk, and it passes over lactation support only where the human milk is known to be given
  much, or where little use of probiotics explains the rate.
- A reference dataset without the table of device use, or without the one of device-associated
  infections, no longer stops the Partner Report where a rate that is compared with it stands
  outside its range.
- The Partner Report's texts on necrotizing enterocolitis and pneumonia no longer say of a measure
  for which the department has no figure of its own, such as the rate of a device it did not use,
  that it lacks reference quartiles.
- The Partner Report's text on pneumonia names the rate it reads, the one associated with any
  ventilatory support, where it spoke of "ventilator-associated pneumonia". The texts on a gradient
  between the AWaRe groups say what they compare, where each group stands against its own reference
  range, and print only where the Watch and Reserve groups both stand higher, or both lower, than
  the Access group. Little use of the Watch group is no longer said to favour the Access group where
  that one is used little as well. The text on the shares of the antibiotic groups can no longer be
  read as speaking of infants given every group, and much human milk or kangaroo care "may reflect"
  strong implementation rather than proving it.
- The Partner Report's composed interpretation texts hold no English words of the code's own any
  more, which every translation printed as they were: the position of the measure that stands in
  for one without quartiles, the words that name a measure's parts or a second device, and the
  "and" of a list. The sentence on the partner that lies within the reference range is part of the
  sentence before it unless that one compares another partner, and a listed measure begins with a
  capital in every script that has one.
- The rows of the two risk-factor tables in the Partner and Reference Reports begin with a
  capital in a language that writes a device's name out instead of abbreviating it.
- The Reference Report now prints the antibiotic utilization table of a dataset
  serialized before neoipcr renamed that field to the -ize spelling: its stored
  mode read the dataset as saved, without the rename, so a table held under the
  old name was silently absent and the report printed its "no data" text over a
  dataset that holds one. Both reports and the Partner Report's data generator
  now read their stored datasets through the rename in
  `common/legacy-dataset.R`, where the permanent-compatibility reasoning
  stands for all three.
- A Reference Report ordered with the interval setting "rate" — what the NeoIPC apps send
  for the rate interval — now prints the interval of the pooled rate, the report's only
  rate column: "rate" named no component the report knew, so the report printed no interval
  at all, exactly as with "none", and nothing said so.
- The Partner Report's note standing in a case-mix figure without records no longer asks for
  "at least two birthweight measurements" in the birth-weight figure or "at least two gestational
  age measurements" in the gestational-age one: it states the condition that holds, that the
  filter settings include at least one patient with the measurement, since one record already
  lets the department's bars print. The note leads with its finding and carries the condition as
  the figure's caption, as it did before. The reports' case-mix figures now take this note,
  like everything else they say, from the string resource, so it reaches the translations.
- `Build-PatientDataReport.ps1`, `Build-PartnerCertificate.ps1`, and
  `Build-ValidationReport.ps1` format the timestamps they write — in the file
  names and in the build-report JSON — with the invariant culture, the same defect
  the wrapper entry under *Changed* describes for the two report wrappers: under a culture of the
  Buddhist calendar, a file name was written with that calendar's year.
- The Validation Report leaves the Solutions section out when nothing stands under it:
  some problem details cite no solution, and a report raised on nothing but those ended
  with the Solutions heading and its lead-in over an empty section.
- The Partner Report now groups a resistance-test outlier for every category its rate
  table shows. Through `reports-v0.3.0-alpha` it left a colistin outlier of the
  `cor:if_3gcr&car` category ungrouped, so that row drew the generic outlier sentence
  beside its own: the report's outlier registry named two resistance rows neoipcr's
  table never writes and omitted that category's row.
- The reports' titles, headings, and other sans-serif text are now set in Noto Sans, so that they
  render in Greek and Cyrillic: the reports configured no sans-serif font of their own, where the
  default Latin Modern Sans printed neither script in the reports' PDFs, and the missing glyph
  failed the PDF/A-4 conformance the reports declare.
- The share of departments that operate in the Reference Report's surgery section could print
  `Inf%` or `NaN%` where the total department count was zero or missing, and a length-0 count slot
  on either side of the division aborted the render at the glue call. The share now follows the
  three-branch guard its sibling ratios use: a length-0 slot stands as absent, a printable pair
  with a positive denominator prints the worded share, and every other shape prints as NA.
- A standing count behind a report's ratio or share that is not a number — a date, a factor, a
  list, or a text count — no longer stops the render or prints a stray figure. Such a count in a
  division or a zero comparison aborted the render, or turned the figure into `NA`, wherever it
  reached one. The arithmetic guards now read the raw count for one number before dividing, so a
  count that is not one leaves that figure out as a missing count does; the introduction lists,
  which compare the printed figures as text rather than divide them, keep reading a formatted
  figure.
- Where a department used no antibiotics, the Partner Report's comparison beneath the table of antibiotic use
  goes with the table. Switched on, it stood alone and listed the reference's groups as below its 25th
  percentile.

## [0.3.0-alpha] - 2026-10-09

### Added

- The Validation Report's header says what became of the validation-exception list: applied, with the
  records it exempted from each rule; no list; switched off by an administrator
  (`applyValidationExceptions: false`); or unusable, in which case the report renders without it rather
  than failing. Where a list is stored, the header gives the day it was uploaded. A report with problems
  adds a note on requesting an exception from the NeoIPC support team, and each problem shows its rule
  number, so a request can name it.
- An administrator can add an appendix to the Validation Report (`includeUnusedValidationExceptions`)
  listing the exception list's records for the departments in scope that match no record or exempt
  nothing.
- The Validation Report labels a problem a warning found as one, and where such a problem is listed, a
  note says that a warning may concern data correct as recorded, so the validation does not remove the
  patient record from the analyses for it, while an enrolment still open stays out of them until its
  surveillance has ended. Rules 43 and 44, an enrolment open for more than 120 days, and rule 54, a
  substance in two antibiotic substance entries, are warnings (neoipcr 0.0.0.9008).
- The Validation Report lists rule 62's findings: a substance whose antibiotic substance entries
  together record more days than the total antibiotic days, which separate treatment courses cannot
  (neoipcr 0.0.0.9008).
- The Partner and Reference Reports' table of the records the validation rules flagged counts the
  records a warning flagged in a column of their own, since the analyses keep them. For data built
  before warnings were counted apart, the table shows no such column, and a note on the removed records
  says they include them.

### Changed

- Rule 54's finding says what the two entries' days suggest: different days, most likely one entry per
  treatment course, which the analyses add up correctly; or the same days, which may be a course
  entered twice. The explanation of the antibiotic substance entries asks for one entry per substance
  holding the days of all its courses, rather than for keeping one entry and clearing the other, which
  lost a course's days, and gives the order in which to remove an entry, since Tracker Capture blanks
  out the entries after one it clears.
- The caption of the Partner and Reference Reports' table of the records the validation rules flagged
  names all of its columns.
- `compatibility.yml` declares neoipcr `v0.0.0.9008`, whose severities, exempted findings, and record
  of each exception's use the Validation Report reads, and neoipc-app `v0.3.0-alpha`, whose Validation
  Report form offers administrators the switch and the appendix; both are the releases these reports
  were validated against.

### Fixed

- The labels in the reports' headers and in the Partner and Reference Reports' overview lists take the
  punctuation after them from the translation, where the code set a colon, so a French translation can
  write the no-break space before it. The average surveillance period per patient is given with a
  translated unit, where it read "days" in every language.
- The Validation Report's note on a patient record with more than one problem carries a title of its
  own, where the HTML fragment the NeoIPC app shows gave it an English one in every language.
- The Validation Report falls back to an English introduction where po4a withheld the translation for
  falling below its completeness threshold, as it already did for the problem details and solutions;
  such a render failed before.
- The explanation of an admission date that differs from the enrolment's names the admission form, where
  it said "exception form".
- The Validation Report sets the apostrophes and quotation marks of its translated labels like those
  of the sentences around them — the rule summaries in the header, the support link, the labels inside
  a finding's sentence, and the wording for a missing value — where they stayed straight. The tooltip
  of a patient's dashboard link, which Pandoc never sets, carries a typographic apostrophe in its text,
  and so do the rule summaries, which the NeoIPC app shows as they are typed.

## [0.2.0-alpha] - 2026-10-01

### Added

- The Validation Report takes a `rules` parameter (`integer[]`) naming the validation rules to apply,
  and its header states which rules the document rests on — all of them, or the count applied with the
  rules left out and a summary of each. `Build-ValidationReport.ps1` passes it as `-Rules`.
- A Validation Report with no findings renders a document saying so, instead of aborting the render.
  A per-site batch of `Build-ValidationReport.ps1` therefore writes one file per site, clean sites
  included; a missing file no longer means a clean site, and the `NoData` render status the module and
  wrappers carried for that case is gone.
- Every validation rule carries a placeholder-free `summary` of what it checks in the string
  resources, for the report header and for any consumer that lists the rules.
- The Validation Report renders neoipcr's rules 43 and 44, which question an enrolment still active
  more than 120 days after its admission — without a surveillance end form, or with one that is not
  completed. Their sentences and explanations say that the infant may still be in the department and
  the message can then be ignored, and the explanations tell the two cases apart: the form has to be
  added before the enrolment is completed in the one, and completed rather than added in the other.
  A new solution shows how Tracker Capture's list filter shows every patient record of a department
  with an active enrolment, so a site can find the open ones the report does not list yet.
- The Validation Report renders neoipcr's rules 45 to 56, twelve rules for constraints of the Core
  Protocol the partner team can see and correct in Tracker Capture: an admission beyond day of life
  120; a transferred or readmitted infant without a plausible day of life at admission; a later
  enrolment typed as an admission from the delivery room or on the day of birth; an enrolment dated on
  or after the patient's recorded death; the same infection type recorded again within 14 days; a
  device-associated sepsis or pneumonia on an enrolment without days of that device; a cumulative count
  above the patient days; inconsistent antibiotic substance entries, each naming the substance, or its
  stored code where the option set carries no name for it; a secondary bloodstream infection item that
  disagrees with the organisms recorded with it; and a multiple birth recorded with fewer than two
  infants. Each has its sentence, summary and explanation, and a new solution shows how to change the
  data in a patient record's profile. A sentence that shows a coded value (an admission type, a device,
  a count, the secondary-BSI item) shows its localized label, from label maps in the string resources
  that the formatter reads through one table; the counts and the secondary-BSI item are worded as the
  form labels them.
- The Validation Report renders neoipcr's rule 57, a patient record with neither a birth weight nor a
  gestational age, although the registration requires one of the two; its explanation asks for one of
  them in the patient's profile, or, in a department that includes only infants meeting the eligibility
  criteria, for the record's deletion if neither is known.
- The Validation Report renders neoipcr's rules 58 to 61. Rule 58 reports a gestational-age text in a
  format other than the one the registration form requires, and its explanation leads to the patient's
  profile. Rules 59 to 61 report a completed sepsis, necrotizing enterocolitis, or surgical site
  infection form that does not meet the case definition Tracker Capture checks when the form is
  completed: clinical sepsis for a sepsis form that records no infectious agent, and for a surgical
  site infection the definition of the type of infection the form records, which the sentence names.
  Their explanations ask for the form to be reopened, checked against the definitions, and completed
  again, so that Tracker Capture checks it once more, or deleted where the infection meets no
  definition. The report requires neoipcr `v0.0.0.9007`.
- A new solution in the Validation Report shows how to correct the day of life at admission, and the
  explanations of the rules on a day of life that does not match the calculated value and on an
  infection within the first three days of life cite it: the infection and procedure forms of an
  enrolment take their day of life from the day of life at admission on its admission form, and for
  an infant admitted from the delivery room or on the day of birth Tracker Capture sets that value to
  1 only while the admission form is open for editing. A completed admission form holding another
  value is therefore reopened, which makes Tracker Capture set the value to 1 at once, and completed
  again; each infection and procedure form of the enrolment is then refreshed so that Tracker Capture
  derives its day of life again, and a completed one is reopened first and completed again
  afterwards. An enrolment reopened to edit its forms is completed again as well. The solution also
  says that the Validation Report already uses day of life 1 at admission for such an infant in its
  calculations, so its values can differ from the forms' until the forms are corrected. Until the new
  text is translated, the German Validation Report shows the solution and the sentences citing it in
  English.
- The Partner and Reference Reports open with a data-validation summary: for each validation rule that
  removed or exempted a record, the number and kind of records it concerned, and the totals across all
  rules — the Partner Report's department beside the reference data where the report compares the two.
  The `includeValidationSummaryTable` parameter (`ValidationSummary` in the build wrappers' element
  lists) switches it off like any other table. A dataset written before neoipcr recorded the summary,
  or built with the validation pass switched off, is described by a sentence saying so, as is a
  summary in which no rule removed or exempted a record; in the Partner Report each sentence names the
  data it describes: the department's data, the reference data, or both. The reference data's counts
  are shown whenever they carry a summary, including when the department's data carry none. The
  summary relies on neoipcr's reporting period selecting the enrolments before the validation pass,
  which it does from `v0.0.0.9004` on — before that, it would count every out-of-period patient as
  removed by rule 25.
- The data-validation section of the Partner and Reference Reports shows, after the validation
  summary, what the NeoIPC coordinating centre reconciled before the validation rules were applied:
  for each of neoipcr's reconciliations, the kind of record it acts on and the number of records it
  repaired and, where there are any, of the records it reported and kept as stored — the Partner
  Report's department beside the reference data where the report compares the two. A count the
  import could not establish, since it did not read the records the reconciliation acts on, shows as
  a dash, which a note under the table explains. A dataset written before neoipcr recorded the
  reconciliations, one built with them switched off, and one in which nothing needed reconciling are
  each described by a sentence saying so; as for the validation summary, each of the Partner Report's
  sentences names the data it describes, and the reference data's counts are shown whenever they
  carry a summary. The table follows `includeValidationSummaryTable`, and its introduction says that
  the Validation Report checks the reconciled values and does not list the reconciliations. A render
  logs a warning when the loaded neoipcr applies a reconciliation the reports have no label for,
  which the table then labels by its number, or the reports label one it does not apply.
- The Validation Report fails the render when a rule's sentence names a placeholder the rule does not
  record, as `neoipcr::validation_rule_context_fields()` declares the fields, instead of failing
  inside the interpolation on the first finding that reaches it.
- The Validation Report fails the render, naming the rule, when its string resources carry sentences
  for a validation rule the loaded neoipcr does not define, as it does for a rule neoipcr defines
  without sentences. The reporting service offers its callers the rules the string resources list, so
  such a rule would otherwise fail inside `neoipcr::validate()`, and only in a render that selects it.
  Both checks, and the check of the sentences' placeholders, run before the report reads any data.

### Changed

- The Validation Report renders the findings of `neoipcr::validate()` instead of running its own copy
  of the 42 rules: the rule files and their per-rule formatters are gone, and one function interpolates
  each finding's context into the rule's sentence. The problem descriptions use `{named}` placeholders
  equal to the context field names neoipcr documents on `validate()`, and the cross-reference to a
  problem's explanation is composed in code from a `primaryDetail` mapping rather than written into every
  sentence. The exception list is read by `neoipcr::read_validation_exceptions()` — in the Validation
  Report and, through `get_validation_exceptions()`, in the Partner and Reference Reports' data scripts.
  An exception file named explicitly but missing now aborts the render like any other invalid list,
  instead of being ignored with a warning while every flagged record is removed.
- The patient dashboard links of the Validation Report take the program the import resolved by its
  code instead of a fixed UID, and point at `dhis2PublicBaseUrl`, the base URL at which the report's
  readers reach DHIS2, instead of a fixed host. A caller that reads the data over an address its
  readers cannot open passes it, as the reporting service does and as `Build-ValidationReport.ps1`
  does with `-Dhis2PublicBaseUrl`; without it the links point at the DHIS2 instance the data came
  from. Before it reads any data, the report checks the address the links start from: `http://` or
  `https://`, a host name or IPv4 address in ASCII, an optional port from 1 to 65535, and a path of
  ASCII letters, digits, `-`, `.`, `_`, `~`, and percent-encoded bytes. It refuses anything else —
  whitespace, a user name or password, a query or a fragment (an empty `?` or `#` included), a
  bracketed host such as an IPv6 literal, a parenthesis — and when the address the data is read from
  fails, it asks for `dhis2PublicBaseUrl` instead. `Build-ValidationReport.ps1` itself refuses a
  `-Dhis2PublicBaseUrl` with an `@`, a `?` or `#`, whitespace, or a control character before it
  authenticates: the parts of a URL that can carry a secret never reach its build report or debug
  output, and Quarto would drop a parameter value with a line break without a warning. A refusal never
  repeats the address.
- The German Validation Report wrapper is generated by `Build-LocaleReportSources.ps1` from the
  annotated master, like the Partner and Reference wrappers.
- The reports raise their errors with `rlang::abort()` and their warnings with `rlang::warn()`, so an
  error appears in the log in rlang's format, with its message on a `! ` line.
- The Partner and Reference Reports' description of exposure densities states that a ventilation day
  requires more than 12 hours of the respective support, following the protocol, while a catheter day
  keeps at least 12 hours.
- The move to neoipcr `v0.0.0.9006` changes the data of the Partner Report, the Reference Report, and
  the Partner Certificate as well: the import's validation pass, which these
  reports run by default, also applies rules 46 to 57 and removes the patients they flag — a
  duplicated antibiotic substance entry, the same infection type recorded again within 14 days, a
  day count above the patient days, or a patient with neither birth weight nor gestational age, for
  example. The eligibility filter keeps an admission on day of life 120, which it used to drop, and no
  longer reads a missing value as ineligible: an admission from the delivery room or on the day of
  birth without a day of life now stays, and an infant transferred or readmitted after the day of birth
  without one, like a
  patient without birth weight and gestational age, is removed by the pass and counted in the
  validation summary, where the filter used to drop it unreported. Rates, the validation summary tables,
  and the certificate's patient count can therefore change with this release. Rule 45 removes nothing there: under the
  default the eligibility filter has already dropped such an admission, and with non-core patients
  requested the pass leaves rule 45 out.
- Every report now runs on neoipcr `v0.0.0.9007`, which changes the data of the Partner Report, the
  Reference Report, and the Partner Certificate further. Its import reconciles, before its eligibility
  and range filters and its validation pass, the stored values Tracker Capture derives itself or keeps
  in a section it hides, so the filters and the pass judge the reconciled values: a first admission
  from the delivery room or on the day of birth stored with a day of life above 120 is given day of
  life 1 and stays, where the eligibility filter used to drop it; total gestation days computed again
  from the gestational-age text can move a patient across the eligibility bound of 32 weeks, in either
  direction, or across a requested gestational-age range; total gestation days outside 140 to 349
  without a text in the required format, a stored 0 among them, are removed: a patient whose total is
  removed passes no requested gestational-age range, a patient with such a total below 140 days and a
  birth weight of 1500 g or more is no longer eligible, and a patient with such a total and no birth
  weight is removed by the pass under rule 57, or rule 58 where the text is in the wrong format; a
  surgical site infection whose secondary-BSI item is not Yes no longer counts as one with a secondary
  BSI; and a culture-negative sepsis whose infectious agents are removed counts as an infection
  without an infectious agent. The pass also applies rules 58 to 61 and removes the patients they
  flag: a gestational-age text in the wrong format, a completed sepsis form without an infectious
  agent that does not meet the clinical-sepsis definition, or a completed necrotizing enterocolitis or
  surgical site infection form that does not meet its case definition. Rates, the validation summary
  tables, and the certificate's patient count can therefore change with this release. The Patient
  Data Report keeps every value as stored: it passes
  `reconcile = FALSE`, since a copy of the stored record under Article 15 of the GDPR shows the values
  as they are stored.
- Every translatable report string names its placeholders (`{column}`, `{count}`, `{hospital}` and
  the like) where it used a positional `%s`, and the reports fill them with `interpolate_translation()`.
  Pester tests keep printf placeholders out of the string resources and `sprintf()` away from them, and
  hold every interpolation of a string resource to the placeholders of its English template: exactly
  those, or for the outlier composer, which fills whichever template it picked from one set of values,
  no others; the Validation Report's rule sentences are held to neoipcr's context fields when it renders.
  The Partner and Reference Reports' prose no longer keeps sentence text inside inline R: a sentence
  that varies is written out in full for each case, as the Partner Report's introduction is with and
  without reference data, or takes only its variable part from the report's setup. The Partner
  Certificate's funding statement carries no line break: the footer wraps it beside the EU emblem where
  the layout needs, instead of where a placeholder in the translation put the break. Translators see new
  source text for these strings; until it is translated again, the German and Italian certificates and
  the German Partner Report's nosocomial-infection introduction fall below the 80 % po4a requires and
  render in English.
- The Partner Report's organism-resistance introduction and the resistance methods paragraphs of the
  Partner and Reference Reports call the phenotypes they count resistance categories, where they said
  resistance markers.
- `compatibility.yml` declares neoipc-app `v0.2.0-alpha`, the release these reports were validated
  against, whose forms offer the Validation Report with its rule selection and the Partner and
  Reference Reports' validation summary toggle.

### Removed

- Validation rule 16, which reported a surgical site infection form dated outside the time frame of
  its enrolment. A surgical site infection belongs to the follow-up period of its surgical procedure,
  which may extend beyond the discharge and into a readmission, so an infection date outside the
  admission it is recorded in is legitimate as long as a recorded procedure covers it, which rule 19
  checks. The explanation of the time-frame rules says so.
- The eleven `quartile_footnote` strings, which no table used; the shared secondary-BSI
  `rate_footnote`, which the Partner Report overrides and the Reference Report does not read; and the two
  `_methods-antibiotic-utilization.Rmd` prose files, which held nothing but an inline R span; the
  antibiotic-utilization tables write that sentence themselves.

### Fixed

- The Partner and Reference Reports' PDFs did not conform to the PDF/A-4 they declare: the birth-weight
  and gestational-age figures set their text in the standard Helvetica without embedding it. The
  figures are drawn with the Cairo device now, in Noto Sans, which is embedded. Rendered on a host, the
  PDF conforms only with Noto Sans, and the Noto Sans families it falls back to for ≥ and for other
  scripts, installed as the Noto project's static OTFs, which are Compact Font Format (CFF) fonts, and
  only with fontconfig set to leave out the TrueType builds of those families and DejaVu, and to fall
  back from Noto Sans to Noto Sans Math, Noto Sans Symbols, and Noto Sans Symbols 2 before any other
  font: Cairo embeds a TrueType font's glyphs outside WinAnsi without the `CIDToGIDMap` entry PDF/A-4
  requires, and without those rules Noto Sans falls back to DejaVu Sans, a TrueType font, for ≥.
- The Partner and Reference Reports' PDF showed no page number on the first page, whose footer set the
  EU emblem and the funding statement but not the number. Every page is numbered now.
- The Patient Data Report's labels mixed three casings: most capitalized word by word ("Patient Days",
  "Central Venous Catheter (CVC)"), the human milk and kangaroo care days and the antibiotics heading
  in lower case, and the day counts' unit capitalized ("58 Days"). Its table labels are in sentence case
  now, as the Partner and Reference Reports' row labels are, its antibiotics heading is capitalized, and
  the unit reads "58 days"; its patient-days label is the one the other reports use. German keeps its
  noun capitalization.
- In the Partner Report's notes on outlying values, the risk-density table's probiotics appeared as the
  raw identifier "Probiotic" in every language rather than by the term the table uses, and the note for
  a table without outliers misspelled "similar".
- The Patient Data Report failed at its import on every render: neoipcr before `v0.0.0.9006` failed
  on the events' timestamps and on enrolment notes read without the DHIS2 enrolment ids, both of which
  the report requests, and on records without a creator: events created before the instance's upgrade
  to DHIS2 2.36, and enrolments and tracked entities created before its upgrade to 2.37. neoipcr
  `v0.0.0.9006` fixes all three, and the reports now require `v0.0.0.9007`.
- Once past its import, the Patient Data Report still failed for every patient it found, in the
  rendered report and in the JSON export alike: it looked up the hospital through the patient record's
  hospital key, which the import leaves off the patient record when it imports the department in full,
  as the report does, since the department then carries the key. It now takes the hospital from the
  patient's department; for a department without a hospital, the report leaves the hospital field empty
  and the JSON export's `hospital` is an empty array.
- The Patient Data Report's PDF footer showed the page number twice, in the centre and at the outer
  edge. It now shows it once, at the outer edge, on every page.
- A bare `yes` or `on` in a report's string resources stays text, as `no` and `off` already did,
  where YAML reads it as a logical: a translated label such as `Yes`, which po4a writes unquoted, no
  longer turns into `TRUE`. In the other direction, a bare `false` is now read as a logical where it
  used to stay text, so only `true` and `false` are logicals, and the Partner Report's concordance
  flags are consistently logical.
- An antibiotic-utilization table with no data failed the render with an "unused argument" error, since
  its no-data branch passed the table's own sentence to a helper that took none; the helper takes the
  sentence now, and the table renders it.
- A sentence the Partner or Reference Report's PDF shows in a table's place wraps within the text
  block, where it used to be set on one line that a longer sentence, or its translation, ran into the
  right margin.
- A sentence the Partner or Reference Report shows in a table's place was missing from Word output,
  which kept only the table's caption: every format but HTML received it as raw LaTeX, which Pandoc's
  Word writer drops. Only the PDF receives it as LaTeX now, escaped for it, and every other format
  receives it as a paragraph escaped for Markdown, so a translation containing a character either
  reserves, such as `&`, `%`, `_`, or a backslash, renders as written instead of breaking the document
  or cutting the sentence short.
- A solution that another included solution cited, but no included explanation did, was left out of
  the Validation Report, and the reference to it rendered unresolved. The report now includes every
  solution the included ones cite, and a solution po4a withheld for want of translation falls back to
  English, as an explanation does, instead of vanishing with its references.
- The Validation Report's page break between the problem details and the solutions rendered as the
  literal text `:::` whenever the last detail file ended without a final newline, since its fence then
  sat on the line after that file's closing paragraph and Pandoc read it as part of the paragraph. The
  report now ends every included prose file with a blank line of its own.
- `Invoke-QuartoRender`, the render helper every build wrapper renders through, forwards the whole
  message of a Quarto filter warning — the `WARNING (<file>:<line>)` kind — up to the blank line
  that ends it, where before only the head line reached the build log and any line after it, such as
  the text of the stray-fence diagnostic, went to the module's verbose stream. Pandoc's own warnings
  and the reports' logger records were single lines already and are unchanged, as is `Invoke-Rscript`.
- A line of the Partner Certificate's funding statement that wrapped on its own started under the EU
  emblem in the footer, not beside it: only the lines the translation's own break began were indented,
  so a translation whose text before that break ran longer than the line put its continuation under the
  emblem, and the German one came within half a millimetre of it. The statement is now set as one block
  indented past the emblem, wherever it wraps.
- The Reference Report's nosocomial-infection introduction read "In the incidence densities … are
  displayed" when the incidence-density table was left out, which the section is shown without
  whenever one of its other tables is included. The sentences pointing at the incidence-density and
  device-associated tables are now written only when the report includes the table.
- A translated figure caption could never replace the English one in the Partner or Reference Report:
  the captions were a list of entries, and the string cascade overlays a translation only onto named
  entries. They are keyed by name now. A language's captions appear once its translation of the
  shared report strings passes the 80 % po4a requires, which none has yet.

## [0.1.0-alpha] - 2026-09-07

### Added

- Every PDF is rendered with LuaLaTeX and declares archival PDF/A-4. PDF/UA is deliberately not
  declared: it requires tagged structure, which the KOMA-Script document class cannot emit, and a
  conformance the file does not have is worse than none. The two distribution figures and the
  certificate's signature carry alt text from the localized string cascade; the title-page logos
  carry the fixed alt text `NeoIPC`.
- An opt-in `audit` profile (`quarto render --profile audit`) that overlays axe-core WCAG 2.1 AA checks
  on the four reports that produce HTML; it never composes into a default render, so partner-facing
  and service HTML never carry the bundle.
- A render failure inside neoipcr is logged with a full R backtrace on the report's log channel instead
  of an opaque one-line error.
- The Partner Report says above its comparison when an uploaded dataset's embedded benchmark superseded
  the reference named in the request, since everything below then describes the benchmark that was
  used rather than the one asked for.

### Changed

- The distribution figures' sample-size captions count the patients the figure covers — those with a
  recorded birth weight or gestational age, as neoipcr's figure data now supplies them — rather than
  all patients.
- The Reference Report takes a `departmentFilter` parameter, and `Generate-ReferenceData.R` a
  `--departmentFilter` option, in place of the `hospitalFilter` parameter, which nothing consumed:
  surveillance is observed at department level.
- The report text follows the house spelling — Oxford British, taking the `-ize` form where it is also
  valid American English — so "Antibiotic Utilization" and the table and methods sources named after
  it are renamed accordingly.
- `compatibility.yml` declares neoipcr `v0.0.0.9001`, the first release carrying the exported
  `get_antibiotic_utilization_table()` these reports call, so the declared floor is the one the
  sources actually need.
- A dataset serialized before the antibiotic table was renamed is still read, under the name it was
  written with. The rename is a source-level change only, and a saved dataset is not migrated by it.

### Fixed

- Translated text that interpolates a value rendered an R error in place of the sentence, immediately
  before a table, and every following table lost its footnote while the render reported success. The
  values are now forced before interpolation, and an unnamed or zero-length argument is refused.
- A table footnote that is display math no longer leaves LaTeX a line break with no line to end — a
  construct untagged LaTeX tolerates and the `\DocumentMetadata` tagging that PDF/UA requires rejects.

## [0.0.1-alpha] - 2026-07-07

First published version. The reports render English only: `reports/.gitignore` ignores the
po4a-generated `_quarto-<lang>.yml` language profiles and keeps only `_quarto-en.yml`, and the
NeoIPC-Reporting service's `RenderReadyLanguages` option lists the languages it offers. That set is a
deliberate declaration rather than the set of catalogues that exist, so a language appears when its
output is correct rather than when its translation begins.

### Added

- The five report sources and the shared `common/` layer they build on: locale resolution, the string
  resource cascade, the formatters, and the argument parsing the wrappers hand them.
- `compatibility.yml`, declaring the neoipcr and neoipc-app versions these reports are tested against
  and require. The reporting image pins this product by release tag and matches the two records
  against each other, so an image cannot bake in a neoipcr the reports were never rendered with.
