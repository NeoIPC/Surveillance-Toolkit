# Changelog — NeoIPC Core Protocol

Notable changes to the surveillance protocol document and the reference lists printed with it.

This product is versioned independently of the others in this repository: its version lives in
[VERSION](VERSION) beside this file, and its releases carry the `protocol-v` tag prefix. The format
follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

The release workflow reads the section matching the released version out of this file and publishes
it as the GitHub Release body, so a release cannot be cut for a version this file does not describe.

## [Unreleased]

### Added

- The definitions of the procedure description and of the signs of infection at time of surgery say what
  to leave out of these free-text fields: anything that could identify the patient or another person,
  such as a name, a date, a bed or a room, or a hospital record number. The procedure description takes
  the name or description of the procedure only, and the signs of infection are entered on their own,
  not as the passage of the operation note they come from.
- The List of Infectious Agents is followed by the reporting groups into which the reports sort the
  infectious agents, each with its definition, the ECDC category its figures are compared with, its
  members, and the evidence, and by the Gram reaction and the oxygen requirement of the bacteria with
  theirs. The names of groups, taxa, and values print in the document's language where the list's
  catalogue translates them, and in English otherwise. The colophon and the appendix attribute every
  source of the list, now with the List of Recommended Names for bacteria of medical importance (LoRN),
  ECDC's HAI-Net ICU protocol, and BacDive.
- The protocol is built in Lithuanian, Dutch, Swedish, and Ukrainian as well. Their translations are
  complete machine drafts that wait for review.
- A release of the protocol publishes, besides English, only the languages listed in
  `release-languages.yml`, each with the day an expert approved its infection definitions and a digest
  of the texts that approval covered. A language whose definitions or translations changed since its
  approval is withheld and named; one the list carries without translated sources fails the release.
  Builds of `main` and of pull requests keep rendering every language the translation pipeline wrote,
  so drafts stay readable.

### Changed

- A secondary BSI is attributed to a pneumonia, NEC, or SSI by one set of criteria, to which the data
  dictionary refers: an infectious agent was identified from a blood specimen, the specimen was
  collected in the 17-day period around the infection date, and the infectious agent matches one from
  the primary infection site where one was identified there. Where none was, as always for NEC, the
  finding from the blood meets one of the definitions of a laboratory-confirmed bloodstream infection
  instead. The criteria asked for a match in every case, which NEC can never meet, while the data
  dictionary gave the period alone and admitted any secondary sepsis.
- One rule on device association holds for every device: the device was in place on the day of infection
  or the day before, and on that day it was at least the device's day 3, the day of placement counting
  as day 1. The two notes that asked for at least 4 calendar days of ventilation for a
  device-associated pneumonia, and contradicted the definitions, now follow this rule.
- A pneumonia that meets the criteria for both INV and NIV association is recorded as INV-associated, as a
  BSI that meets those for both CVC and PVC is recorded as CVC-associated. The protocol asked for this
  whenever the two kinds of ventilation were used intermittently, even where neither had reached its
  day 3.
- The protocol states what "consecutive days" of a device means where the device is removed and placed
  again: the count starts anew after a full calendar day without it, and a shorter gap does not
  interrupt it, nor does the exchange of one catheter for another of the same kind. This clarifies the
  rule and does not change it.
- The definitions of clinical sepsis and of LCBSI caused by common commensals ask for systemic
  antibiotic treatment, as was always meant, where they said intravenous.
- An infection without symptoms is dated by the first positive culture or other microbiological test at
  the primary infection site, where the infection date named the culture alone: the definitions of
  pneumonia and SSI also accept other tests. The day the specimen was collected counts, not that of the
  result. The definition of the infection date also covers an infection found by imaging, operation, or
  pathology alone, and names the exception that the section on surgical site infections already made for
  an SSI that reaches a deeper level. The definitions of device association refer to the
  infection date, where each explained the day of infection in words of its own.
- An INV day and an NIV day are days with more than 12 hours of the respective ventilation, where the
  definitions read "at least 12 hours": at exactly 12 hours of each a day counted as both, so the two
  counts could together exceed the patient days. A CVC day and a PVC day keep "at least 12 hours",
  since both lines can be in place on one day.
- The List of Infectious Agents is built from the infectious-agent list that the DHIS2 forms and the
  reports follow, where it printed frozen tables that had fallen behind it:
  - it has 184 more entries and gives the current names, with 148 names it gave as current now entered
    as synonyms;
  - the common-commensal status follows the NHSN Organism List (2024), but for NeoIPC's departures from
    it. Now recognized pathogens are the departures (the Streptococcus bovis group with its species and
    subspecies, Paenibacillus thiaminolyticus, Rhodococcus equi with Rhodococcus hoagii, and
    Corynebacterium ulcerans, C. pseudotuberculosis, C. belfantii, and C. rouxii) and Streptococcus
    gallinaceus, S. minor, and S. thoraltensis; now common commensals are Staphylococcus schleiferi,
    Streptococcus massiliensis, and Parageobacillus thermoglucosidasius;
  - 3GCR and carbapenem resistance are now recorded for Vibrio, Photobacterium, Grimontia, and
    Listonella, colistin resistance for Raoultella and no longer for Vibrio, all three for Chryseomonas
    and no longer for Pseudomonas beteli, VRE for Enterococcus casseliflavus and E. gallinarum, and MRSA
    for Staphylococcus argenteus, a member of the S. aureus complex;
  - a new column gives each infectious agent's reporting group, the Type column gives the rank alone, and
    a synonym's says what it is a synonym for.
- The symptom-based definition of NEC asks for clinical signs with no other recognized cause, as the
  data collection form has asked since 2023. An intestinal perforation that was diagnosed without
  surgery is no NEC if it has another recognized cause, such as a spontaneous perforation or an
  iatrogenic injury, and there is no evidence of pneumatosis intestinalis. The protocol excluded a perforation only on surgical evidence, so that free air
  and a distended abdomen alone met the definition.
- The definition of pneumonia says that the new or increased respiratory support lasts at least 2 days:
  it persists, or escalates further, until the end of the calendar day after the one it began on, as the
  example in its section shows. The notes said "does not improve within less than two days" and "should
  not improve within two days". Where the infant died, was discharged, or was transferred before the end
  of the second day, the condition is met if the support had not improved until then, which the
  protocol left open.
- Any infection that is clearly hospital-acquired can be recorded although it begins within the first 72
  hours. Signs of infection at the catheter entry site are named as an example, where "i.e." made them
  the only reason.
- An absence of up to two days does not end a stay, whether it is for surgery or, for example, for an
  examination elsewhere, where "i.e." made surgery the only reason. A discharge home always ends the
  stay.
- The printed antibiotics list follows WHO's AWaRe classification of 2025 — ticarcillin/clavulanic
  acid prints under Watch — and the colophon cites that edition with WHO's suggested citation.
- The NeoIPC logo on the title page is vector artwork in the brand's exact colours, and the one on the
  collection sheets is the original horizontal logo, where it was a reconstruction from the vertical
  one.
- In a translation, a word that is wider than its box on a collection sheet or in a figure is divided at
  the join of the compound, or else by the language's hyphenation patterns. Before, the sheets and figures
  of a language could not be made until its translator had marked where such a word may divide; a mark
  still decides where there is one.

### Removed

- The protocol is no longer published as a Word document. Word printed the text of every figure, every
  collection sheet, and the badges of the AWaRe categories as wrong letters. The PDF and the HTML version
  hold the whole protocol.

### Fixed

- An infant of exactly 1500 g has a birth-weight class: the heaviest one reads "≥ 1500 g", where it read
  "> 1500 g". The section on the standardized infection rate speaks of 4 birth-weight classes, where it
  counted 3, and the introduction sends infants of 1500 g or more and 32 weeks or more to the separate
  protocols, where it left out those of exactly 1500 g or 32 weeks.
- Two formulas agree with their text: the use rate of a substance or group is multiplied by 1000, where
  the formula had 100, and the proportion of patients receiving one divides these patients by the
  patients receiving any antibiotic, where the formula divided therapy days by patient days.
- The formulas of the device-associated infection rates count the infections associated with the device,
  where they counted every infection of a patient with it.
- The definition of an increase in respiratory support reads "increase in the need for FiO₂ by ≥ 0.25"
  and "start of", where it could be read as reaching an FiO₂ of 0.25 and had "begin of".
- Criterion c of the superficial incisional SSI names the superficial incision and the subcutaneous
  tissue in its sentence on a test with a negative finding, which named the deep soft tissues, as the
  definition of the deep incisional SSI does. The note on the term physician in that definition speaks
  of the NeoIPC SSI criteria, where it named the NHSN criteria.
- The wound classes I and III give the words of the CDC guideline they quote, "nonpenetrating (blunt)
  trauma" and "acute, nonpurulent inflammation", where they had "no penetrating (blunt) trauma" and
  "acute or no purulent inflammation".
- For a readmission after more than 48 hours, the text names the options that the data collection form
  offers, "Discharge/Transfer" and "Transferred/readmitted to your hospital the day after birth or
  later". The data dictionary gives the first in the same words.
- The section on the pseudonymization table calls the data stored in the system pseudonymized, where it
  called them anonymous: with that table a department can tell whose they are.
- PVC is a peripheral venous catheter throughout, where the data dictionary had "vascular", and the
  example of a device-associated pneumonia heads its FiO₂ values as fractions, which they are.
- "Birth weight" is written as two words throughout.
- The protocol document built for the default locale prints its revision date in the Gregorian
  year: `Build-NeoIPCCoreProtocol.ps1` formatted that date with the session's culture, so under a
  culture of the Buddhist calendar it carried that calendar's year. The revision date of a
  document built for a named locale prints, as before, in that locale's own format.
- The lists of antibiotics and of infectious agents in the document built for the default locale are in
  English alphabetical order whatever the culture of the session that builds it; they followed that
  session's order, which in Estonian, for one, puts Z before T.
- The Master Data Collection Sheet asks the day of life at admission. The sheet left it out as a value
  a program rule computes, but the rule assigns it only to an infant delivered in the hospital or
  admitted on the day of birth, where it is 1; for an infant transferred in later only the person
  filling in the sheet knows it. The sheet asks it unconditionally, since paper cannot reveal a field
  once an option above it is ticked.
- The Master Data Collection Sheet prints the birth weight with its unit, `Birth weight (g)`, which the
  metadata's form label now carries.
- The example in the definition of the procedure description puts a comma after "e.g.", where it had a
  semicolon.
- The PDF prints the characters that its text font lacks, where it printed empty boxes: the "⋮" that
  ends the example of a pseudonymization list, the "∑" over the totals of the Patient Progress Chart,
  and in German the raised nine of the platelet and leukocyte counts. The build of the PDF stops at a
  character of the text that no font has.
- A translated protocol prints its glossary terms in its own language, where it had the English ones
  though they were translated: the funding statement on the title page in every language, the letters of
  the AWaRe badges in Spanish and Ukrainian, and the resistance terms on four of the data collection
  sheets in Spanish and French (SARM, and in French ERV).

## [1.3.0-preview2] - 2026-09-07

### Added

- The printed data-collection forms, derived from the DHIS2 metadata in this repository rather than
  drawn by hand: section structure, field order, printed labels and choice lists all come from that
  source, so a form cannot drift from the model it depicts, and the forms are localized by the
  catalogue that already translates those labels. One layout produces both the figure the protocol
  embeds and the printable form, which compiles to PDF/A-2a and PDF/UA-1. A release attaches the forms
  as one archive per culture (`NeoIPC-Core-Collection-Forms[-<culture>].zip`).
- An explicit, short, stable anchor on every block a cross-reference can point at, so references
  resolve identically in every language; the build fails on a reference whose target does not exist.

### Changed

- The document incorporates the infectious-agent and antibiotics lists at `0.1.0-alpha`, which
  relabels the recognized-pathogen column of the printed pathogen table in the house spelling.
- The drawn figures — decision flow, title page and preview watermark — take their strings from the
  gettext catalogue like the rest of the document, replacing the per-figure `.resx` string tables and
  the XSLT that assembled them.
- The text follows the house spelling — Oxford British, taking the `-ize` form where it is also valid
  American English — and the definitions of necrotizing enterocolitis and laboratory-confirmed BSI with
  a recognized pathogen are renamed to match.

### Removed

- The English-only raster screenshots of the collection instruments, replaced by the derived forms
  above.

## [1.3.0-preview1] - 2026-07-07

First version published through this repository's release workflow. It carries a `-preview1` suffix,
so the workflow publishes it as a pre-release and the document renders with a preview watermark.

### Added

- The Core Protocol document, built from AsciiDoc and published as PDF and DOCX, with the printed
  antibiotic and infectious-agent reference lists. The antibiotic list is rendered from the same
  `NeoIPC-Antibiotics.csv` the DHIS2 option set is generated from, so the printed list and the
  collected data describe one vocabulary. The infectious-agent list is rendered from the legacy
  pathogen CSVs kept beside `NeoIPC-Infectious-Agents.yaml`, the canonical ontology the option set is
  generated from.
- `compatibility.yml`, recording the versions of the two shared lists this document incorporates. The
  release build verifies that record byte-for-byte against the released lists — for the infectious-agent
  list, the ontology and the legacy CSVs together — so the protocol cannot claim a list version whose
  content it does not actually print.
- German and Spanish translations of both reference lists: the antibiotic list through the gettext
  catalogues `po/antibiotics.<lang>.po`, the infectious-agent list through the `.<lang>.csv`
  translation sidecars beside the legacy CSVs. The document itself shipped in English.
