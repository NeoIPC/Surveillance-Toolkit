# Common Metadata

This directory contains the common metadata to populate the NeoIPC metadata package and the play database.

## Organisation units

`organisationUnits.csv` is the UID-keyed scaffold: the `NEOIPC` project root and one unit per country. The units
that exist in the production system (the root, the participating countries, and the `TEST_UNITS` explore
container) carry their **real production UIDs**; the other countries of the set seeded from the eurostat country
list are eligible but not yet participating and carry deterministically minted UIDs. Country codes are
**ISO 3166-1 alpha-2** (`GR`, `GB`, …) and names are English. There is **no region level** (production has none) —
the `play` variant adds one test hospital + department per country. Org units carry no name translations: the
gettext PO component leaves them out, and the scaffold has no column for them.

`Add-NeoIPCMetadataCountry -Code <ISO code>` (NeoIPC-Tools) adds a country: its row here, its World Bank
income-class memberships in `organisationUnitGroupMemberships.csv`, and its test hospital and department in
`../play/organisationUnits.csv`. Its UID is **random**, drawn once and kept: an onboarding that finds the country
missing from a DHIS2 instance creates it from this row with this UID (`Add-NeoIPCPartnerSite`), so the scaffold and
production agree, and adds the country here first, as the command does, when the scaffold lacks it too. Its name is
the English name .NET gives the region unless one is given; NeoIPC names countries as the WHO style guide does, so
where .NET's name differs from the WHO one, give the WHO one.

The income-class memberships, one group `WORLD_BANK_CLASS_<class>_FY_<year>` per country and fiscal year, record the
World Bank's classification of economies by income ("Historical classification by income", in its
[World Development Indicators](https://datacatalog.worldbank.org/search/dataset/0037712)), which the World Bank
publishes under the [Creative Commons Attribution 4.0](https://creativecommons.org/licenses/by/4.0/) licence. Source:
The World Bank.

## Row order

Rows in the per-type CSVs are sorted deterministically (ordinal, locale-independent) so diffs stay stable and
reviewable: the converter (`ConvertFrom-NeoIPCMetadataJson`) emits each type ordered by its natural key —
`code` (else `name`), with `optionSet`+`sortOrder` grouping for options and the parent + `sortOrder` for the
nested-only types. Row order is purely cosmetic: the round-trip matches objects by `id` and the comparator
sorts ref-collections, so re-ordering never changes the package. The authored junction files are ordered by
their member/subject first — `organisationUnitGroupMemberships` by `organisationUnit` then group, the user
files by `username`.

## Sharing

DHIS2 attaches a `sharing` object (a `public` access string plus optional per-user and per-user-group
grants) to most metadata objects, but across the package only a handful of distinct shapes actually occur. They are named
once in [`sharing.yaml`](sharing.yaml) and every per-type CSV's `sharing` column carries just the **profile
key** (e.g. `PUBLIC_READ`, `PROGRAM_DATA`) instead of a JSON blob repeated on hundreds of rows. The
converter expands the key into the DHIS2 sharing object on assembly and maps a captured sharing object back
to its key on round-trip; an unrecognized shape fails loud so a human names it in `sharing.yaml` rather than
it being silently absorbed.

Grants are keyed by the user-group **code** (falling back to its unique name for a codeless group) so the
file stays human-editable — the converter resolves the handle to the group UID against `userGroups.csv`, and
an unknown code/name fails loud. The grant's `displayName` is deliberately not stored (it is server-derived
from the id, and carrying it duplicates a name that drifts — the same reason the rest of the pipeline strips
the `display*` family). The directory is self-contained: when no `sharing.yaml` is present (a throwaway work
directory, e.g. the round-trip gate) the converter derives the profiles from the package and writes one out.

The profiles follow the convention of the WHO package exporter: the public may read metadata and nothing more, and
the groups `NEOIPC_ACCESS`, `NEOIPC_DATA_CAPTURE`, and `NEOIPC_ADMIN`, which the exporter finds by the words `ACCESS`,
`DATA`, and `ADMIN` in their codes, carry the rest.

| Profile | Public | Grants | Used by |
| --- | --- | --- | --- |
| `PUBLIC_READ` | metadata read | `NEOIPC_ADMIN` metadata write | every object that needs nothing else: the roles, the groups `NEOIPC_ACCESS` and `NEOIPC_DATA_CAPTURE`, and the org-unit groups, `TEST_UNITS` among them |
| `PROGRAM_DATA` | metadata read | `NEOIPC_ACCESS` data read, `NEOIPC_DATA_CAPTURE` data write, `NEOIPC_ADMIN` metadata write | the program, its stages, and the tracked entity type |
| `SUPERUSERS_ONLY` | none | none | the groups `NEOIPC_ADMIN` and `NEOIPC_INFECTIOUS_AGENT_CURATORS`, and the placeholder validation rule |

The two groups under `SUPERUSERS_ONLY` depart from public read on purpose: DHIS2 lets an account that may add members
to groups add them to any group it can read, and membership of these two is a privilege that only a superuser hands
out. Public read on the other two groups and on the roles lets every user list their members, which DHIS2 treats as
information every user may see.

## User roles and groups

The model separates three questions, each answered in one place:

1. **Whose data a user works with** is decided by the user's organisation units: the program is closed, so a user
   enters and reads the data of the units in their capture scope. A user's data-view and search units are the same as
   their capture units, since the data-view units are also what bounds the analytics a user may run.
2. **Whether a user reads or also writes patient data** is decided by the groups: `NEOIPC_ACCESS` gives data read and
   `NEOIPC_DATA_CAPTURE` data write, through the sharing of the program, its stages, and the tracked entity type
   (`PROGRAM_DATA`).
3. **What a user can do in the apps** is decided by the roles: each opens apps (the `M_` authorities) and grants the
   few rights DHIS2 lets a role withhold, and roles add up.

### Groups

| Code | Name | Membership gives |
| --- | --- | --- |
| `NEOIPC_ACCESS` | NeoIPC access | data read on the program; every user who works with NeoIPC data |
| `NEOIPC_DATA_CAPTURE` | NeoIPC data capture | data write on the program; every user who enters data |
| `NEOIPC_ADMIN` | NeoIPC metadata administrators | metadata write on the package's objects, as far as a member's authorities reach; it has no members |
| `NEOIPC_INFECTIOUS_AGENT_CURATORS` | NeoIPC infectious-agent list curators | the messages that an infectious agent was recorded |

DHIS2 sends a curator these messages only if the curator's first capture unit is the event's unit or above it, so a
curator's only capture unit is the NeoIPC root. Curators read the messages in the Messaging app, which opens only to
the holders of `M_dhis-web-messaging`: a curator who is no superuser holds the role
`NEOIPC_INFECTIOUS_AGENT_CURATOR`. DHIS2 also sends them by e-mail where the instance can send e-mail.

### Roles

| Code | Name | Authorities | For |
| --- | --- | --- | --- |
| `NEOIPC_DATA_ENTRY` | NeoIPC data entry | Tracker Capture, Capture, Dashboard, Browser Cache Cleaner | everyone who enters data |
| `NEOIPC_REPORTS` | NeoIPC reports | NeoIPC-App, `F_NEOIPC_REPORT`, Dashboard | everyone who reads the reports |
| `NEOIPC_REOPEN` | NeoIPC reopen completed events | `F_UNCOMPLETE_EVENT` | whoever may correct a completed form |
| `NEOIPC_DELETE` | NeoIPC delete enrollments and patients | `F_ENROLLMENT_CASCADE_DELETE`, `F_TEI_CASCADE_DELETE` | whoever may delete an enrollment with its events, or a patient with their enrollments |
| `NEOIPC_REPORTING_ADMIN` | NeoIPC reporting administrator | NeoIPC-App, `F_NEOIPC_ADMIN`, Dashboard | the maintainers of the reference data and the validation exceptions |
| `NEOIPC_INFECTIOUS_AGENT_CURATOR` | NeoIPC infectious-agent list curator | Messaging, Dashboard | the curators of the infectious-agent list who are no superusers |
| `NEOIPC_USER_MANAGER` | NeoIPC user manager | Users, `F_USER_VIEW`, `F_USER_ADD`, `F_USER_GROUPS_READ_ONLY_ADD_MEMBERS`, and every authority of the regular roles and the curator's role | the central staff who manage every site's users |

The regular roles are `NEOIPC_DATA_ENTRY`, `NEOIPC_REPORTS`, `NEOIPC_REOPEN`, and `NEOIPC_DELETE`. Every stage of the
program locks a completed form, so a user without
`NEOIPC_REOPEN` cannot correct a completed form in the apps, and a site that keeps reopening or deleting with a few of
its users gives the two roles to those alone. DHIS2 has no authority that withholds deleting an event not yet
completed, deleting an enrollment without events, reopening an enrollment, or changing a patient's details: whoever may
write the data may do these, and Capture from v107 also deletes a completed event for whoever may write it. On DHIS2
2.40 completed forms are reopened in Tracker Capture, since the Capture release for 2.40 (v106) wants
`F_EDIT_EXPIRED` besides `F_UNCOMPLETE_EVENT`, which no role grants. A user who follows the Validation Report's links
into patient records also holds `NEOIPC_DATA_ENTRY`.

The reporting administrator also holds `NEOIPC_REPORTS`, since NeoIPC-App shows its report pages only to holders of
`F_NEOIPC_REPORT`. Its live preview of the Reference Report reads every site's data in the administrator's own
session, so the administrator's capture unit is the NeoIPC root, and the administrator is in `NEOIPC_ACCESS`.

DHIS2 lets an account grant a role only if it holds every authority of the role, and edit a user only if it holds every
authority the user holds; while the system setting that allows it is off, as it is by default, an account cannot grant
a role it holds itself either, and does not see that role's holders in the Users app. So the user manager's role holds
every authority of the regular roles and the curator's role, the user manager holds none of those roles, and an
authority added to one of them is added to the user manager's in the same change, which a test of the package checks.
A user manager may give others only organisation units under its own capture units, so its capture unit is the NeoIPC
root; with it, and with the right to add users to the two data groups, the role reaches every site's data, so it is for
trusted central staff. DHIS2 checks a role's grant this way only from 2.41.10.1, 2.42.7.1, and 2.43.2.1 in their
lines (advisory GHSA-358v-xm7h-p6h3), and in no 2.40 release up to 2.40.12; on any other release the role is given to
no one, and `Update-NeoIPCUserRoleAssignment` takes it from its holders. A user manager disables users and never
deletes them, which keeps a user's records attributed.

Superusers grant the reporting administrator's and the user manager's roles, manage the users who hold them, add
curators to their group, and onboard sites with `Add-NeoIPCPartnerSite`, which creates a site's organisation units,
adds them to the groups NeoIPC identifies sites by (`COUNTRY`, `HOSPITAL`, `NEO_DEPARTMENT`), assigns them to the
program, and raises the program's version, without which Capture keeps showing users who cached the program the old
list of departments.
Users whose units span several sites, or lie at country level, are managed by the user managers like any other. The
package does not define DHIS2's own Superuser role, which DHIS2 creates on a database's first start: a deployment
would otherwise rewrite another instance's role, and the play administrator refers to it by the identifier DHIS2 gives
it.

The roles carry none of DHIS2's own authorities that a release has dropped. DHIS2 stores a role's authorities as
strings it never checks against its own, so an authority a release dropped would stay in a role, where the server
ignores it, and each deployment would write it back. A client can still read such an authority from a user's
authorities: Tracker Capture reads `F_PROGRAM_DASHBOARD_CONFIG_ADMIN`, which DHIS2 2.41 no longer lists.

## Expressions

The expression-heavy fields are kept as one text file per expression under [`expressions/`](expressions/), not packed
into a (often multi-line) CSV cell — so they get editor support (multi-line editing, no CSV quoting, syntax
highlighting). The externalised fields are the program-rule `condition`, the program-rule-action `data` (only for the
action types that evaluate it as an authored expression — `ASSIGN` / `DISPLAYTEXT` / `DISPLAYKEYVALUEPAIR` /
`SHOWERROR` / `SHOWWARNING` / `ERRORONCOMPLETE` / `WARNINGONCOMPLETE`; the field/section/option togglers and the
template-driven notification types keep their rare/short data inline), the program-indicator `expression` / `filter`,
and the validation-rule left/right-side expressions.

A program rule and its actions are one unit, so they co-locate in a **per-rule folder named by the rule `code`** —
`expressions/programRules/<RULE_CODE>/condition.dhis2` and `…/<actionId>.data.dhis2` (the action file keeps its UID
inside the code-named folder — program rule actions carry no code); program indicators and validation rules (few)
stay flat per type, keyed by `code` — `expressions/<type>/<CODE>.<column>.dhis2` (a code-less object, e.g. the
placeholder validation rule, falls back to its UID). The CSV cell carries the relative file path; the converter
writes the file + reference on emit and re-inlines it on read (an inline, non-reference value is left untouched, so a
hand-authored inline expression still reads, and a referenced-but-missing file fails loud). Codes match
`^[A-Z][A-Z0-9_]*$` and UIDs are alphanumeric, so both are path-safe and unique — a defensive path-safety assertion
replaces the former name sanitiser + collision check; the `.dhis2` files are LF (see `.gitattributes`).

## Generated families — do not hand-edit; edit the source and regenerate

Most rows here are hand-authored, but several **families are GENERATED** and materialized into the per-type CSVs
(+ `expressions/`) for review, reconciliation and comprehension — **not** as the place to change them:

- **per-slot pathogen / substance data elements** — codes `NEOIPC_<STAGE>_PATHOGEN_<N>[_…]`,
  `NEOIPC_<STAGE>_SEC_BSI_PATHOGEN_<N>[_…]`, `NEOIPC_SURVEILLANCE_END_AB_SUBST_<NN>[_DAYS]`;
- **resistance / field-gating / substance program-rule variables, rules and their actions** — names beginning
  `NeoIPC <STAGE> Pathogen <N> …`, `NeoIPC <STAGE> Secondary BSI pathogen <N> …`,
  `NeoIPC Antimicrobial substance <NN> …` (the same identity `Get-NeoIPCMetadataGeneratedKeys` derives from the
  generator plans — there is no marker column; the family is identified by the naming convention, not stored).

These are produced from their **source**: the capability matrix in `scripts/modules/NeoIPC-Tools/Private/MetadataGeneration.ps1`
and the infectious-agent ontology `infectious-agents/NeoIPC-Infectious-Agents.yaml` (resistance code-sets). A direct
edit to a generated row or its `expressions/` file is **silently overwritten the next time the family is refreshed**.
To change a generated object, edit the source (the matrix / the YAML) and regenerate.

The **option-domain** stays generated and is therefore **not** materialized here at all — the `NEOIPC_PATHOGENS`
options (from the YAML + `infectious-agents/NeoIPC-Infectious-Agents.uids.csv`) and the
`NEOIPC_ANTIMICROBIAL_SUBSTANCES` option set / options / ATC + AWaRe option groups / group-sets (from
`antibiotics/`). Those are emitted into the importable package at build time; edit their source files, never expect
them as rows here.
