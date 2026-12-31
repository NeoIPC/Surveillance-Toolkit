# Changelog — NeoIPC DHIS2 metadata

Notable changes to the DHIS2 metadata package: the `NEOIPC_CORE` program and everything it is
assembled from — data elements, tracked-entity attributes, program stages and sections, option sets,
program rules and validation rules — together with the data dictionary rendered from it.

This product is versioned independently of the others in this repository: its version lives in
[VERSION](VERSION) beside this file, and its releases carry the `metadata-v` tag prefix. The format
follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

The release workflow reads the section matching the released version out of this file and publishes
it as the GitHub Release body, so a release cannot be cut for a version this file does not describe.

## [Unreleased]

## [0.5.1-alpha] - 2026-12-31

### Fixed

- The lists that users pick an infectious agent from are alphabetical: "Unidentifiable" and "Not listed" first, then every
  agent by its name, a genus before its species. They followed the taxonomy, which put the viruses first. Nothing but the
  order changes, and no recorded value is affected.

## [0.5.0-alpha] - 2026-12-30

### Added

- Eleven languages beside English, each complete: Dutch, Estonian, French, German, Greek, Italian, Lithuanian, Nepali,
  Spanish, Swedish, and Ukrainian, with the texts of the forms, their help texts and messages, the antimicrobial
  substances, and the infectious agents. A user sees one after choosing it as the database language in the DHIS2 user
  settings. Most of it is machine translation, for the most part not reviewed by an expert yet; the English text is the
  authoritative one. Corrections are welcome on [Weblate](https://hosted.weblate.org/projects/neoipc/), those of the
  antimicrobial substances in this repository.

### Changed

- The packages carry the translations of the languages that `package-languages.yml` lists, and of no other. A listed
  language brings the texts of the forms too, which no earlier package translated, beside the names of the antimicrobial
  substances and the infectious agents, and in a release all of these are translated.
- The list gives each language the DHIS2 locale under which its translations are written, since DHIS2 up to 2.41 can
  offer a language that it does not bring along only with a country. An administrator adds these five once on an
  instance, in the Maintenance app: Estonian (`et_EE`), Greek (`el_GR`), Lithuanian (`lt_LT`), Swedish (`sv_SE`), and
  Ukrainian (`uk_UA`). The other six DHIS2 offers from the start.
- The package incorporates the antibiotics list at `0.3.0-alpha`. The option group `J01CA` has the short name
  "Extended-spectrum penicillins", without the space at its end, and the description of the option group set
  `WHO_AWARE` gives the target of 70% of human antibiotic use from the Access group as the aim of the United Nations
  General Assembly's political declaration of 2024, not as a target of WHO.
- The descriptions of `NEOIPC_SURGERY_PROCEDURE_DESCRIPTION` and `NEOIPC_SURGERY_INFECTION_SIGNS`, which the forms show
  as help text, say what to leave out of these free-text fields, as the Core Protocol's definitions do: anything that
  could identify the patient or another person, such as a name, a date, a bed or a room, or a hospital record number.
  The procedure description takes the name or description of the procedure only, and the signs of infection are entered
  on their own, not as the passage of the operation note they come from.
- The forms state which rule attributes a secondary BSI to a pneumonia, NEC, or SSI: an infectious agent was identified
  from a blood specimen collected from 3 days before to 13 days after the infection date of the primary infection, and
  matches one identified at the primary site where one was. Where none was, as always for NEC, whose form records none,
  the finding from the blood meets one of the definitions of a laboratory-confirmed bloodstream infection instead. The
  help texts gave the window alone, counted it from the first symptoms, and admitted any secondary sepsis. The sections
  of the pneumonia and NEC forms are named "Secondary bloodstream infection (BSI)", as the SSI form's is, without
  "/Sepsis", and the help texts of the infectious agents name the blood specimen of the secondary BSI.
- The help texts on device association and secondary BSI count from the infection date, the label the forms give that
  day. Each form explains it once, as the protocol defines it for that infection, where the explanations differed: the
  day of the first symptoms or, without symptoms, the day the specimen of the first positive test was collected, and for
  NEC and SSI the day of the imaging, operation, or pathological examination that showed the infection.
- The help text on the device association of a pneumonia counts invasive and non-invasive ventilation separately and
  records the pneumonia as INV-associated where it meets the criteria for both, where it asked for that whenever the two
  were used intermittently.
- The field `NEOIPC_BSI_AB_TREATMENT` asks for systemic antibiotic therapy, in its label and its help text, as was
  always meant, where it said intravenous: a course by any systemic route counts, a topical one does not.
- The help text on beginning or increase in respiratory support says what counts as one, as the protocol's note does.
- The messages on an unmet definition of clinical sepsis and of LCBSI caused by common commensals can be translated in
  full: the sentence stood in the rule's expression, which DHIS2 does not translate, and the expression now adds only
  the number of findings. The messages on clinical sepsis and on a common commensal recovered once now also name the
  antibiotic treatment, which the rules check, and those that count the features say that all laboratory findings
  together count as 1. No rule's condition changes.

### Removed

- `NEOIPC_BSI_IRRITABILITY`, `NEOIPC_BSI_INTERLEUKIN`, `NEOIPC_HAP_PURULENT_TRACHEAL_ASPIRATE`, and
  `NEOIPC_NEC_ABDOMINAL_DISTENSION` have no description any more, and so no help text in the forms: it only repeated the
  field's label.

### Fixed

- The message on an admission date that differs from the enrolment's shows the admission date recorded with the
  enrolment, with which the rule compares it, where it showed the enrolment date.
- The help text on respiratory support asks for at least 2 days of stability or improvement, as the protocol does, where
  it asked for stability alone.
- The help text on an infection present at the time of surgery loses a doubled "seen" and a capital in mid-sentence.
- The description of `NEOIPC_SURGERY_PROCEDURE_DESCRIPTION` reads "as it is typically called", where it doubled "it".
- "e.g." takes a comma, where it had a semicolon, in the descriptions of `NEOIPC_SURGERY_PROCEDURE_DESCRIPTION`,
  `NEOIPC_SURGERY_IMPLANT`, and the section `NEOIPC_NEC_STG_SECT_SEC_BSI`, which also reads "its complications", where
  it had "it's".
- The descriptions of `NEOIPC_SURGERY_MAIN_PROCEDURE_CODE`, `NEOIPC_SURGERY_SIDE_PROCEDURE_CODE_1`, and
  `NEOIPC_SURGERY_SIDE_PROCEDURE_CODE_2` read "the one causing the highest risk", where they had "the on"; that of
  `NEOIPC_SURGERY_REVISION_PROCEDURE` reads "follow-up", where it had "follwo-up"; and that of
  `NEOIPC_SURGERY_EMERGENCY_PROCEDURE` ends its "No" answer with a full stop before "Unknown".
- Two messages that the forms show are spelled correctly: the one on the day of life of an admission after the day of
  birth ("happened"), and the one on an unmet pneumonia definition, which doubled "the".
- Misspellings are corrected in the descriptions of the nine `NEOIPC_SURVEILLANCE_END_AB_SUBST_01_DAYS` to `_09_DAYS`
  ("antibiotic"), `NEOIPC_SURVEILLANCE_END_AB_DAYS` ("means"), `NEOIPC_HAP_INCREASED_RESPIRATORY_SECRETION`
  ("endotracheal"), `NEOIPC_HAP_DEVICE_ASSOCIATION` ("Ventilation", and a doubled "is"), the program stage
  `NEOIPC_STG_BSI` ("primary bloodstream infection"), and the program rule `NEOIPC_ADM_DOL_VAL_150_PLUS` ("or more").

## [0.4.0-alpha] - 2026-12-20

### Changed

- The user roles are redesigned around the apps NeoIPC's users work in (Tracker Capture, Capture, the Dashboard, and
  NeoIPC-App), as [common/README.md](common/README.md) describes. Every role has a `NEOIPC_` code, and there are
  seven: `NEOIPC_DATA_ENTRY` (the former Data entry), `NEOIPC_REPORTS` (the former ReportViewer), `NEOIPC_REOPEN`
  (new), `NEOIPC_DELETE` (the former Update Delete User), `NEOIPC_REPORTING_ADMIN` (the former NeoIPC Admin),
  `NEOIPC_INFECTIOUS_AGENT_CURATOR` (new, which opens the Messaging app to the curators of the infectious-agent list),
  and `NEOIPC_USER_MANAGER` (the former User Manager); each successor keeps its predecessor's UID. Regular users no
  longer hold authorities that only the legacy NeoIPC apps used, nor `F_USER_VIEW`; the reopen and delete rights are
  roles of their own, so that a site can keep them with a few of its users; and the user manager holds every authority
  of the roles it grants. Base, Metadata export, NeoDecoExport, Nothing, Organisation Unit Manager, Self-registered,
  StandardUserRole, and UserReader leave the package. The play package adds a reporting administrator, a user manager,
  and a curator, each scoped to the NeoIPC root.
- No role carries an authority DHIS2 2.41 no longer keeps. Tracker Capture still reads `F_PROGRAM_DASHBOARD_CONFIG_ADMIN`
  from a user's authorities, so no regular user saves or locks the program's dashboard layout, nor removes a widget
  under a locked one; superusers keep these through `ALL`. When a deployment changes a role's authorities, DHIS2 marks
  its members' sessions as expired, which takes effect at a member's next page request; an app already open goes on
  with the old authorities until then, and restarting DHIS2 ends every session.
- The package no longer defines DHIS2's own Superuser role, which DHIS2 creates on a database's first start; the play
  administrator refers to it by its identifier.
- The user groups follow the WHO package exporter's convention: `NEOIPC_ACCESS` (the former `NEOIPC`, data read),
  `NEOIPC_DATA_CAPTURE` (the former `NEOIPC_DATA_EDITORS`, data write), and a new `NEOIPC_ADMIN` (metadata write), with
  `NEOIPC_INFECTIOUS_AGENT_CURATORS` the former `NEOIPC_PATHOGEN_LIST_ADMINS`; each keeps its UID. `NEOIPC_SPAIN`,
  `NEOIPC_TESTERS`, and `NEOIPC_USER_MANAGERS` leave the package.
- Every object gives the public metadata read and no more, but for the groups `NEOIPC_ADMIN` and
  `NEOIPC_INFECTIOUS_AGENT_CURATORS` and the placeholder validation rule, which only superusers read: the sharing
  profiles are `PUBLIC_READ`, `PROGRAM_DATA`, and `SUPERUSERS_ONLY`, the generated option sets and groups included.
  The org-unit group `TEST_UNITS` becomes readable by every user, so that a report rendered by any account leaves the
  test departments out.
- The registration form's warning about an implausible gestational age groups its range explicitly, as
  `days != 0 && (days < 161 || days >= 310)`; it warns exactly as before, and its description says "at least 310".

### Removed

- The org-unit attributes `OPERATIONAL_CONTACT` and `REPRESENTATIVE`: DHIS2 returns an org unit's attribute values to
  every user whatever the attribute's sharing, and NeoIPC's tools keep contact details outside DHIS2.
- The org-unit attributes of the NeoDeco trial's dates, `NEODECO_BASELINE_START`, `NEODECO_INTERVENTION_START`,
  `NEODECO_INTERVENTION_END`, and `NEODECO_RR_SURVEILLANCE_END`: the trial has concluded. The trial-site group
  `NEOIPC_NEODECO_TRIAL_SITES` stays, since the registration form's rules for birth weight and gestational age
  read it.

## [0.3.0-alpha] - 2026-12-03

### Changed

- The package incorporates the antibiotics list at 0.2.0-alpha, so the antibiotics metadata follows
  WHO's AWaRe classification of 2025: the option `J01CR03` (ticarcillin/clavulanic acid) moves to
  Watch, and the three AWaRe groups' and the `WHO_AWARE` group-set's descriptions re-summarize the
  2025 definitions.
- The ATC option groups `J04AB` and `P01AB` take the ATC/DDD index's own level-4 names,
  "Antibiotics" and "Nitroimidazole derivatives".
- The package carries the retired HAP aggregate rule `NeoIPC HAP - set pathogen attribute
  variables` inert under its deployed UID — condition `false`, no actions — so a deployment turns
  the deployed rule inert and clients reload it inert; a later release deletes the rule
  ([metadata-deployment.md §5](../docs/metadata-deployment.md#5-retiring-a-rule)).

## [0.2.0-alpha] - 2026-11-09

### Added

- Each package says how to deploy it: its manifest's `deployment` entry names NeoIPC-Tools' `Deploy-NeoIPCMetadata`
  and says why a plain metadata import is no substitute, and every metadata release's notes end with the same
  advice.

### Changed

- The 113 infectious-agent options that production has not deployed take new, random UIDs in place of the ones
  earlier packages derived from their codes, and every option now takes its UID from the infectious-agent list's
  UID sidecar, deriving none. An instance that imported an earlier package holds those options under their old
  UIDs, and DHIS2 refuses an option whose code or name another option of its set holds (error E4028), so
  `Deploy-NeoIPCMetadata` stops there before writing anything until the old options are gone from the
  `NEOIPC_PATHOGENS` option set. The Maintenance app's option-set editor deletes each of them; through the API,
  each is removed from the set's `options` before its own `DELETE`, which DHIS2 2.40.12 refuses while the set
  lists it.
- The package incorporates the infectious-agent list at 0.2.0-alpha, so its infectious-agent options and the program
  rules generated from the list follow the list's reconciliation with LPSN, ICTV, MycoBank, and the NHSN Organism List
  (2024), which the list's CHANGELOG describes. The
  `NEOIPC_PATHOGENS` option set gains the options of the list's 71 new `Id`s, 3570 to 3640, and an option whose node
  changes its rank or turns from a concept into a synonym, or back, takes its new label. The BSI form's
  recognized-pathogen rules enumerate the list's common commensals, among them the coagulase-negative staphylococci
  group (2776), Staphylococcus schleiferi (741), Streptococcus massiliensis (2789), and Parageobacillus
  thermoglucosidasius (3174) with its synonyms (2437 and 1997), which earlier packages counted as recognized pathogens,
  and no longer the Streptococcus bovis group (2801) and the other infectious agents for which the list departs from
  NHSN, nor Streptococcus gallinaceus (2785), Streptococcus minor (2791), and Streptococcus thoraltensis (2793), which
  earlier packages counted as common commensals and the NHSN Organism List (2024) counts as recognized pathogens through
  its genus row Streptococcus. The resistance rules and the pneumonia form's virus rule enumerate the new `Id`s that
  their categories apply to.
- `NEOIPC_SURVEILLANCE_END_INV_DAYS` and `NEOIPC_SURVEILLANCE_END_NIV_DAYS` describe a day of the
  respective ventilation as more than 12 hours of it, where they said at least 12 hours, following
  the protocol's corrected definitions: at exactly 12 hours of each, a day counted as both, so the
  two counts could together exceed the patient days. The CVC and PVC day counts keep "at least",
  since both lines can be in place on one day. The NIV description also names CPAP beside high-flow
  nasal cannulae, as the protocol does.
- `dist/README.md` deploys the package with NeoIPC-Tools' `Deploy-NeoIPCMetadata`, which writes only
  what differs, links in a second request what DHIS2 leaves unlinked in one, and verifies the result,
  where it had the package imported twice. It names the DHIS2 lines the package is verified on: 2.40.12,
  2.41.10, 2.42.6 and 2.43.1. On an earlier patch of those lines, or on another line, the deployment
  stops before writing anything unless told to accept the release.

### Fixed

- Each option set lists its options in their authored order, which DHIS2 keeps as the order users
  pick from. The package listed them by UID, so a set whose UIDs sort differently reached users
  scrambled.
- `NEOIPC_BSI_WBC` describes the white-blood-cell criterion as the protocol defines it: a count
  below 4 ×10⁹/L or above 20 ×10⁹/L. Its form label had named only an increased count, and its
  description had stated a single threshold, more than 4 ×10⁹/L, which is neither arm of the
  definition. The corrected text reaches the tracker form, the data dictionary and the collection
  sheets, which are all rendered from the same row.
- `NEOIPC_TEA_BIRTH_WEIGHT` carries its unit in its form label, `Birth weight (g)`, where only its
  description named it; the description no longer repeats it. The collection sheets print the label
  alone, so a birth weight written on paper said nothing about whether it was in grams or kilograms.

## [0.1.0-alpha] - 2026-09-07

### Added

- `NEOIPC_HAP_IT_RATIO`, the I/T ratio (immature to total granulocytes) above 0.2, as its own
  clinical/laboratory criterion of the Pneumonia stage — a data element, its rule variables and the
  rule that counts it — so the deployed definition counts at least 4 of 9 criteria, as the protocol
  does.
- An authored `code` on every first-class object — program rules and rule variables, program stages,
  stage sections, program sections, program indicators, organisation-unit levels and the tracked-entity
  type — as the stable identity the externalized expression files and the translation keys are keyed
  by. Program-rule actions deliberately stay code-less.
- A `shortName` on the tracked-entity type, which DHIS2 2.42 and later require; without it the import
  dropped the type together with its attributes and the program link.

### Changed

- The package incorporates the infectious-agent and antibiotics lists at `0.1.0-alpha`. Two of their
  changes reach the generated metadata: the recognized-pathogen column is relabelled in the house
  spelling, and the generated ATC option groups no longer carry a description, because the column that
  supplied it is gone from the antibiotics group table.
- The generated organism-membership rules — the resistance categories, the recognized-pathogen and the
  virus rules — build their `||` chains as balanced trees, so the DHIS2 2.41 engine, which evaluates
  them by recursion, no longer overflows its stack. The Pneumonia "set virus" rule is generated from
  the ontology's `Viruses` subtree rather than hand-authored; the hand-authored rule had drifted to 155
  of the ontology's 212 virus codes.
- The two gestational-age conditions use escape-free character classes, so they match identically on
  the 2.40 legacy engine and on the 2.41 expression parser, which reads a `d2:validatePattern` pattern
  raw.
- Names and descriptions follow the house spelling (Oxford British, `-ize`).
- `NEOIPC_USER_MANAGERS` no longer lists itself among its `managedGroups`: DHIS2 2.42 and later do not
  persist the self-reference, and self-management is not an intended capability.
- The generated translations omit an entry identical to the object's base value, which DHIS2 falls
  back to anyway.
- The manifest declares DHIS2 `2.40.12.0`, and `dist/README.md` states what is verified: the package
  is checked against 2.40.12.0 and 2.41.9.0; it must be imported twice, because DHIS2 does not link an
  object's owned reference collections to objects created in the same payload and reports `status=OK`
  either way; and on 2.42 and 2.43 an import intermittently drops the members of owned ordered
  collections while reporting success.

### Removed

- The inert "NeoIPC BSI Debug rule".

## [0.0.1-alpha] - 2026-07-07

First published version. The canonical source is this directory's `common/` tree — the CSVs and the
externalized expression files they reference — not any exported snapshot of a deployed instance: a
snapshot mirrors what is deployed; this is what deployments are built from.

### Added

- The assembled metadata package, importable into a DHIS2 instance, and the data dictionary rendered
  from the same source so the documentation cannot describe a different configuration than the one
  that imports.
- `compatibility.yml`, recording the versions of the two shared lists this package incorporates. The
  release build verifies that record byte-for-byte against the released lists, so a metadata release
  cannot claim a list version whose content it does not actually carry.
