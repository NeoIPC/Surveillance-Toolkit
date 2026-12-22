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

### Changed

- An INV day and an NIV day are days with more than 12 hours of the respective ventilation, where the
  definitions read "at least 12 hours": at exactly 12 hours of each a day counted as both, so the two
  counts could together exceed the patient days. A CVC day and a PVC day keep "at least 12 hours",
  since both lines can be in place on one day.
- The list of infectious agents still prints the common-commensal status recorded in the frozen CSVs it
  is built from, while the infectious-agent list it incorporates, which the DHIS2 forms follow, now
  takes that status from the NHSN Organism List (2024), but for NeoIPC's departures from it. Where the
  two disagree, the infectious-agent list holds:
  - the forms count as recognized pathogens, where the printed list gives common commensals, the
    departures (the Streptococcus bovis group with its species and subspecies, Paenibacillus
    thiaminolyticus, Rhodococcus equi with Rhodococcus hoagii, and Corynebacterium ulcerans,
    C. pseudotuberculosis, C. belfantii, and C. rouxii) and Streptococcus gallinaceus, S. minor, and
    S. thoraltensis;
  - they count as common commensals, where the printed list gives recognized pathogens, Staphylococcus
    schleiferi, Streptococcus massiliensis, and Parageobacillus thermoglucosidasius.
- The printed antibiotics list follows WHO's AWaRe classification of 2025 — ticarcillin/clavulanic
  acid prints under Watch — and the colophon cites that edition with WHO's suggested citation.

### Fixed

- The protocol document built for the default locale prints its revision date in the Gregorian
  year: `Build-NeoIPCCoreProtocol.ps1` formatted that date with the session's culture, so under a
  culture of the Buddhist calendar it carried that calendar's year. The revision date of a
  document built for a named locale prints, as before, in that locale's own format.
- The Master Data Collection Sheet asks the day of life at admission. The sheet left it out as a value
  a program rule computes, but the rule assigns it only to an infant delivered in the hospital or
  admitted on the day of birth, where it is 1; for an infant transferred in later only the person
  filling in the sheet knows it. The sheet asks it unconditionally, since paper cannot reveal a field
  once an option above it is ticked.
- The Master Data Collection Sheet prints the birth weight with its unit, `Birth weight (g)`, which the
  metadata's form label now carries.
- The example in the definition of the procedure description puts a comma after "e.g.", where it had a
  semicolon.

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
