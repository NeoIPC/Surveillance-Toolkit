# NeoIPC-Tools PowerShell Module

PowerShell tools for the NeoIPC Surveillance project: DHIS2 admin operations,
report-generation helpers, and pipeline-composable data inspection.

Requires **PowerShell 7.6+**.

## Installation

The module is not published to a gallery. Import it directly from the
repository:

```powershell
Import-Module ./scripts/modules/NeoIPC-Tools
```

Report-generation scripts (`Build-PartnerReport.ps1`, etc.) import the module
automatically.

## Architecture & Subsystems

The module spans two broad areas:

1. **Live DHIS2 admin & inspection + report helpers** — talk to a running DHIS2
   server (auth, org-unit / tracker / user inspection, PAT lifecycle) and drive
   the Quarto/R report builds. This is the usage cookbook below.
2. **The metadata pipeline + ontology-driven generation** — a **file-only**
   subsystem (no API calls) that moves the DHIS2 metadata between an importable
   `metadata.json` export, a reviewable per-type `metadata/` directory, and an
   assembled play / production package, and generates the pathogen / substance /
   field-gating objects from the infectious-agent ontology + a capability matrix.

This section is the architecture map for area 2. The **design rationale** behind it —
the locked decisions (canonical directory, opaque UIDs, the two variants, the
export→prune→normalize→reconcile reverse path, Node-free expressions), the diffability
principles, the capability matrix, and the verification gates — lives in
[`docs/metadata-pipeline-design.md`](../../../docs/metadata-pipeline-design.md).

### Files at a Glance

`Public/` holds the exported surface; `Private/` the implementation. Each
`.ps1` is one cohesive subsystem:

| File | Role |
|------|------|
| `Public/Auth.ps1` + `Private/Auth.ps1`, `Private/DHIS2Http.ps1`, `Private/Dhis2Version.ps1` | DHIS2 auth (a personal access token of either version, or a username and password), the instance's DHIS2 version, and the REST GET/POST/PUT/PATCH/DELETE layer every live call goes through, whose errors carry DHIS2's own message |
| `Public/OrgUnits.ps1`, `Tracker.ps1`, `UserInfo.ps1`, `DataElements.ps1`, `PAT.ps1` | Live, pipeline-composable inspection of org units, patients/enrolments/events, users, data-element codes, and personal-access-token lifecycle; `Private/OrgUnits.ps1`, `Private/TrackerRead.ps1`, and `Private/UserInfo.ps1` hold what each needs beside the requests |
| `Private/OrgUnitHierarchy.ps1` | The org units of the caller's hierarchy (its data-capture org units and those below them), read per capture unit, and org units looked up by code or UID within it |
| `Public/Onboarding.ps1` + `Private/Onboarding.ps1`, `Public/OnboardingCoordinates.ps1` + `Private/OnboardingCoordinates.ps1`, `Public/OnboardingOrgUnits.ps1` | **Onboard a partner site**: the NeoIPC hospital code from the UN/LOCODE and an acronym (`New-NeoIPCHospitalCode`, `Resolve-NeoIPCHospitalCode`), the coordinates looked up on a map (`Get-NeoIPCMapCoordinates`), and the hospital and department org units with their groups and the department's program assignment, after which the program's version is raised so that clients reload its departments (`Add-NeoIPCPartnerSite`), found by code within the caller's hierarchy, after a country the instance lacks, created from the org-unit scaffold with the scaffold's UID and added to the scaffold first when the scaffold lacks it too |
| `Public/MetadataCountry.ps1` + `Private/MetadataCountry.ps1` | **Add a country to the org-unit scaffold** (`Add-NeoIPCMetadataCountry`): a random UID, the English name .NET gives the region, a World Bank income-class membership for each fiscal year the groups cover (the World Bank's API, and its historical classification workbook, read with `DocumentFormat.OpenXml`), and the country's test units in the play package |
| `Public/UserRoleMigration.ps1` | **Move users to the current roles** (`Update-NeoIPCUserRoleAssignment`): after a deployment that carries the roles of `metadata/common/README.md`, take the retired roles from every user in one update of the user, which marks its sessions as expired, adding the reopen role to the delete role's holders when asked to, disable instead an account they would leave without a role, and delete the retired roles and groups, asking once, after DHIS2 has validated each role change without writing it ([Moving Users to the Current Roles](#moving-users-to-the-current-roles)) |
| `Public/PatientRemoval.ps1` + `Private/PatientRemoval.ps1` | **Remove patients** entered in error (`Remove-NeoIPCPatient`): select them by department and patient ID or by UID, refuse what a deletion would take with it unseen, preview with DHIS2's own dry run, confirm once, delete one patient per request, and prove each deletion by reading it back; the planning half is free of I/O ([Removing Patients](#removing-patients)) |
| `Public/RecordedOptionCodes.ps1` + `Private/RecordedOptionCodes.ps1` + `NeoIPC-Tools.format.ps1xml` | **Check and correct recorded option codes** (`Find-NeoIPCUnresolvedOptionValue`, `Update-NeoIPCRecordedOptionCode`, `Remove-NeoIPCUnlistedOption`): every value recorded under an option-set data element or attribute of `NEOIPC_CORE` that resolves to no current option of its set, read as a superuser in every org unit, in pages or by UID, and checked against an inventory of the records' UIDs; the rewrite of event values from old codes to new ones, validated by DHIS2 before one confirmation, written in requests of 100 events, and read back; and the delete of options no set lists, refused while a set, an option group, a program rule action, or a recorded value names them, and read back; the reader, the metadata scope, the tally of recorded values, the event-update payload, the reading of DHIS2's import report, and the reads of options and what names them live in the private half ([Checking and Correcting Recorded Option Codes](#checking-and-correcting-recorded-option-codes)) |
| `Public/EnvironmentScoping.ps1` | The one place the module writes the process environment (`Use-ScopedEnvironment`): it applies the given variables for a script block and restores the caller's own in a `finally`, a `$null` value removing the variable rather than leaving it present and empty |
| `Public/ReportHelpers.ps1` | Report-build helpers — scoped auth env vars, Quarto/Rscript invocation, locale resolution, build summaries |
| `Public/BuildReport.ps1` | The build report every report wrapper writes (`Write-NeoIPCBuildReport`), its steps, and the parameters it records, with the report's JSON schema owned in one place |
| `Public/ReportEdition.ps1` + `Private/DatasetText.ps1` | The report edition surface: the render parameters of one preset in a report's `presets.json` (`Get-NeoIPCReportPreset`), the preset parameters an edition-set build cannot forward (`Get-NeoIPCReferenceEditionPresetConflict`, which `Build-ReferenceReport.ps1 -EditionSet` refuses on), the DOI given for each report of an edition set (`Resolve-NeoIPCReferenceEditionDoi`), the number of departments a serialized reference dataset was built from (`Get-NeoIPCReferenceDatasetDepartmentCount`), which R decodes with `jsonlite::unserializeJSON` and which `Build-ReferenceReport.ps1` gates its floor of contributing departments on, the published report that such a dataset is, if any (`Get-NeoIPCReferenceDatasetEdition`), the class or range that a Partner Report's file name gives for its reference (`Get-NeoIPCComparedReferenceName`), and whether a path lies in a directory, links followed (`Test-NeoIPCPathWithin`), or a folder that exists in another, in whatever spelling (`Test-NeoIPCFolderWithin`) |
| `Public/CallSurface.ps1` + `NeoIPC-Tools.format.ps1xml` | The neoipcr call-surface check (`Get-ReportNeoipcrCallSurface`): every call the reports make into neoipcr read from the R parse trees and told against a NAMESPACE at a tag, each finding returned as a `NeoIPC.ReportCallSurfaceFinding` object whose default view — a wrapped table, one row per finding — the module's format file registers |
| `Private/TextFile.ps1` | The module's one write point for generated text files (`Write-NeoIPCTextFile`): UTF-8 without a BOM, with LF line endings, on every platform; the reader of the files a caller hashes (`Read-NeoIPCTextFile`), which returns a file's bytes and text from one read and refuses a byte order mark or invalid UTF-8; the resolution of a path to the file-system path both hand to .NET, refusing a path on a drive of another provider or one that cannot be resolved, and never handing on a path it refused (`Resolve-NeoIPCFileSystemPath`); the refusal of an output path that is one of the files read, or holds the bytes of one (`Confirm-NeoIPCOutputPath`); and the refusal of a text that is not valid YAML, naming the line and the column where the parser stopped, or the end of the file (`Get-NeoIPCYamlRefusalMessage`) |
| `Public/InfectiousAgents.ps1` + `Private/InfectiousAgentValidation.ps1` | Infectious-agent ontology helpers (the next free `Id`, a random UID in the sidecar for each `Id` without one, and the option codes and the code sets the generated rules enumerate, with each `Id`'s reporting group and attribute values from the reporting classification, returned or written as JSON with the SHA-256 of the list and of the classification) and the list's checks: its keys, structure, and value forms, its nodes, the option labels, the UID sidecar, append-only releases against the `infectious-agents-v*` tags, the frozen CSVs, the identity of its nodes, and where its common-commensal flags sit, with the reasons for them, all of which `MetadataContent.Tests.ps1` applies to the committed list |
| `Private/InfectiousAgentReportingGroupValidation.ps1` | The reporting classification's checks: its keys and structure, its groups' keys, names, and ECDC categories, the evidence of every group, member, and attribute assignment, and that every `Id`-bearing node of the ontology but the `Id`s 0 and 3561 takes one leaf group, and every bacterium one value of each attribute, through placements that each name one node, give a reason where they override or where their group shares its ECDC category with another, and serve some `Id`; that the po4a configuration offers the translation catalogue the classification's labels and the list's names, ranks, and terms, by path; and that a localized classification differs from the canonical one only in its labels. `MetadataContent.Tests.ps1` applies all but the last to the committed files, and CI applies the last to the localized classifications po4a writes. It also finds the classification `Get-NeoIPCInfectiousAgentCodeSet` reads, the one beside the list or the one `-ClassificationPath` names (`Resolve-NeoIPCReportingClassificationPath`), and hands on each `Id`'s group and attribute values from the one resolution the member and attribute checks judge (`Resolve-NeoIPCReportingGroupMember`, `Resolve-NeoIPCReportingGroupAttribute`, `Get-NeoIPCInfectiousAgentClassificationRow`) |
| `Public/InfectiousAgentList.ps1`, `Public/ReportingGroupDefinition.ps1` + `Private/InfectiousAgentPrint.ps1`, `Private/AsciiDoc.ps1` | What the Core Protocol prints of the infectious agents, as AsciiDoc tables for one culture: the list, a row for every `Id` with its type, reporting group, common-commensal status, and resistance categories (`Build-NeoIPCInfectiousAgentList`), and the reporting classification, the groups with their definitions, their members, and the assignments of each attribute, with links to the evidence (`Build-NeoIPCReportingGroupDefinition`). Both link to the taxa's records, print the translations of the list's catalogue, and report the labels no catalogue translates to the caller. The private files hold what the two share, and the writing of a text or a link as AsciiDoc that prints it as it is (`ConvertTo-NeoIPCAsciiDocText`, `ConvertTo-NeoIPCAsciiDocLink`) |
| `Private/YamlPortability.ps1` | The check that a YAML text keeps to YAML 1.2.2's portable subset (`Get-NeoIPCYamlPortabilityFinding`): plain scalars typed alike under YAML 1.1 and 1.2.2 and by powershell-yaml, R's yaml, yaml12, and ruamel.yaml, plain keys that read as strings, block scalars that R's yaml reads as strings, none ending the text but one that strips its final line break, and no anchor, alias, tag, directive, second document, key that is a collection, or repeated or case-variant key. `YamlPortability.Tests.ps1` holds every committed YAML file to it and each reader's model to the reader, and the sharing-profile writer checks its output with it |
| `Public/AntibioticGeneration.ps1` + `Private/AntibioticGeneration.ps1` | The antibiotic-domain generators — the `NEOIPC_ANTIMICROBIAL_SUBSTANCES` option set, its option groups, and the group set — built from the reconciled sources in `metadata/common/antibiotics/` |
| `Public/AntibioticTranslation.ps1` + `Private/AntibioticTranslation.ps1` | The antibiotic translation catalogue (`Export-NeoIPCAntibioticTranslation`): `po/antibiotics.pot` from the canonical sources, and the per-locale catalogues merged up to it |
| `Public/Metadata.ps1` | The metadata-pipeline public surface — convert, compare, round-trip, closure, lint, update, **assemble** (`New-NeoIPCMetadataPackage`), translation export/import |
| `Public/MetadataDeploy.ps1` + `Private/MetadataDeploy.ps1` | **Deploy** a package to a DHIS2 instance (`Deploy-NeoIPCMetadata`): compare with the live objects, write only what differs in the order DHIS2 needs, gate the hazardous changes, verify; the planning half is free of I/O ([`docs/metadata-deployment.md`](../../../docs/metadata-deployment.md)) |
| `Public/MetadataVerify.ps1` + `Private/MetadataLive.ps1` | Read a package's objects back from DHIS2 and report what did not land (`Test-NeoIPCMetadataImport`), check that every rule action is served (`Test-NeoIPCProgramRuleActionServed`); the batched live read and the schema index the deployment shares |
| `Private/TrackerDialect.ps1` | The tracker read parameters and response key per DHIS2 version, the attribute-filter escaping and whether a version reads an escaped value back exactly, the list read that throws when the key is missing, and the tracked-entity read that throws on any entity it did not ask for |
| `Public/MetadataReconcile.ps1` | **Reconcile** the canonical directory against a fresh export (`Update-NeoIPCMetadataDirectory`) — classify drift, auto-write CSV-owned config + PO, report-only for authored / generated / domain |
| `Public/Generation.ps1` | The ontology/matrix-driven object generators (pathogen + substance + field-gating + virus-classification) |
| `Public/GenerationDiff.ps1` | The classified diff of the generated families against a deployed export (`Compare-NeoIPCGeneratedMetadata`), which fails on a delta outside its known buckets |
| `Public/Regeneration.ps1` | Re-materialize the generated families into `metadata/common/` (`Update-NeoIPCGeneratedMetadataDirectory`) — the generators are the source of truth; this writes their current output back so drift shows as a git diff |
| `Public/PlayData.ps1` + `Private/PlayData.ps1` | The play demo-tracker pipeline: a `/api/tracker` payload from the committed demo CSVs, with codes resolved to an instance's UIDs (`New-NeoIPCPlayDataPackage`, `Import-NeoIPCPlayData`), and a generator's payload written back as those CSVs (`Export-NeoIPCPlayDataCsv`) |
| `Private/Metadata.ps1` | Pipeline **core** — JSON parse, deterministic and random UID mints, row↔object cell coercion, sharing-profile registry, noise-strip, canonicalize, CSV I/O, package↔directory, semantic compare |
| `Private/MetadataTypeMaps.ps1` | Per-type field classification (translatable vs technical vs nested), the normalization strip-list, and the non-closure type list — the data the core consults |
| `Private/MetadataClosure.ps1` | The dependency-closure prune from `NEOIPC_CORE` (structured + expression ref-walk) + the whole-type base⊕supplement merge |
| `Private/MetadataExpression.ps1` | Program-rule expression handling — canonicalizer, issue linter, embedded-UID scanner, UID-regeneration rewrite |
| `Private/MetadataExpressionFile.ps1` | The expression fields kept as one text file each under the directory's `expressions/`, rather than in a CSV cell, which the directory converter writes and reads back |
| `Private/MetadataAuthoring.ps1` | Read the UID-keyed directory's authored content — org units, users (+ role/org-unit assignments), org-unit-group + user-group memberships |
| `Private/MetadataAssembly.ps1` | Stitch closure config + authored content into the final package (`Join-NeoIPCMetadataPackage`) |
| `Private/MetadataTranslation.ps1` | The gettext-PO subsystem — translation-unit extraction, PO emit/parse/merge, inject `translations[]` |
| `Private/MetadataPackageLanguage.ps1` | The languages a package carries — the list in `metadata/package-languages.yml`, the catalogues each needs, and the texts without a finished translation |
| `Private/PoHeader.ps1` | The one definition of a NeoIPC gettext catalogue's header (`Write-NeoIPCPoHeader`), its languages' names, and the check that a credit names no non-human identity |
| `Private/MetadataGeneration.ps1` | The generation **plans** — pathogen/substance/field-gating DE+PRV+rule plans, resistance + common-commensal + **virus** effective-flag/code-set computation, the per-slot capability matrix |
| `Public/DataDictionary.ps1` + `Private/DataDictionary.ps1` | The **data-dictionary** generator (`Export-NeoIPCDataDictionary`) — flattens the assembled package into a technology-agnostic spreadsheet (patient attributes, per-stage data elements, the event dates, and every code list in full) as CSV + a multi-tab `.xlsx` (via `DocumentFormat.OpenXml`, provisioned under `lib/`) |

### Metadata Pipeline — Data Flow

Everything here is file-only (no DHIS2 API calls). The **canonical source** is the
`metadata/` directory plus the infectious-agent ontology — not the export, which is
only the dependency-closure seed and the round-trip oracle.

```
   metadata/  (per-type CSV + YAML + sharing.yaml)          <- canonical config
   metadata/common/infectious-agents/...-Agents.yaml        <- canonical pathogen ontology
   metadata/common/antibiotics/NeoIPC-Antibiotics.csv       <- canonical substances (ATC)
   metadata.json export  (PII-cleaned: closure seed + round-trip oracle)
        |
        v
   +------------------------------------------------------------------------+
   | ConvertFrom / ConvertTo-NeoIPCMetadataJson   export <-> directory       |
   | Select-NeoIPCMetadataClosure                 prune to NEOIPC_CORE       |
   | Update-NeoIPCMetadata / Test-...Expression   lint . canonicalize .      |
   |                                              regenerate UIDs            |
   | New-NeoIPCPathogen* / New-NeoIPCSubstance*   ontology + matrix -> objs  |
   | New-NeoIPCMetadataPackage                    assemble play / production |
   | Export-NeoIPCMetadataTranslation             -> po/metadata.pot         |
   | Import-NeoIPCMetadataTranslation             <- po/metadata.<lang>.po   |
   +------------------------------------------------------------------------+
        |
        v
   importable metadata.json (play / production)  +  Weblate PO component
```

`New-NeoIPCMetadataPackage` is the assembly entry point: it prunes the export to the
`NEOIPC_CORE` closure, adds the non-closure definitions (org-unit groups, roles),
noise-strips, then overlays the authored org units / users / memberships read from the
`metadata/` directory and emits importable JSON. The generators produce the pathogen /
substance / field-gating objects from the ontology + capability matrix. Each
infectious-agent option takes its UID from the list's UID sidecar, which holds the
deployed options' UIDs and a random one for every other option; the antimicrobial
options and the antibiotic option groups take theirs from their CSVs' `uid` columns,
and the option sets and option-group sets from captured constants. The generated data
elements, program-rule variables, rules, and actions keep the UID of their deployed
counterpart of the same key. Any other object new to the deployment gets a UID minted
deterministically from its key, and a regenerated object replaces its deployed
counterpart cleanly.

`Update-NeoIPCMetadataDirectory` is the reverse path: it ingests a fresh export and brings the
directory into line with it (report-only unless `-Apply`), auto-writing only the CSV-owned config
it can faithfully reconcile — and reporting the rest by owner. Authored org units / users (the
export carries only anonymized instances), the ontology-generated families, and the domain YAML are
never reverse-written; an unexpected change surfaces as `Unclassified` for investigation.

### Materialized Generation, Drift Detection & the No-Hand-Authored-Enumeration Rule

The ontology- and capability-matrix-driven families — the per-slot pathogen / substance data
elements, and the resistance / field-gating / **virus** / substance program-rule variables, rules and
actions — are **materialized (committed)** under `metadata/common/` as CSV rows plus externalized
`.dhis2` expression files. Their **source of truth is the generators** (`New-NeoIPCPathogen*` /
`New-NeoIPCSubstance*`, spliced by `Add-NeoIPCGeneratedMetadata`), **not** the committed files:
`New-NeoIPCMetadataPackage` **reads** the materialized files when it assembles a package (it regenerates
only the option-domain families at assembly), so a change to a generator, the infectious-agent ontology,
or the antibiotic sources is **inert** until the directory is re-materialized.

`Update-NeoIPCGeneratedMetadataDirectory` (in `Public/Regeneration.ps1`) is that re-materialize step. It
regenerates every generated-class object and writes it back into `common/` through the faithful
directory writer (`ConvertFrom-NeoIPCMetadataJson`: LF / UTF-8-no-BOM CSVs, one file per expression with
trailing whitespace trimmed and one closing newline). Two design points make it correct and safe:

- **The UID-preservation Export is the assembled install base, not `common/` alone.** The option-domain
  families (`NEOIPC_PATHOGENS` / `NEOIPC_ANTIMICROBIAL_SUBSTANCES` option sets + options + groups) are
  deliberately **not** materialized into `common/` (a richer source — the ontology YAML + a UID sidecar +
  the antibiotic CSVs — owns them), yet the generators reconcile every reproduced object against the
  deployed option set. `New-NeoIPCMetadataPackage` assembles exactly that base, so it is the Export; the
  committed `common/` tree is the Config. Reversing the two fails the generation, since the
  option-domain generators refuse an Export without the deployed option sets.
- **It is idempotent.** The writer rewrites every CSV of `common/` in one canonical form (fixed column
  order, sorted rows and lists, minimal quoting), so a drift-free tree comes out byte-identical and
  running it twice produces the same result. A hand edit in another form is rewritten too.

`Build-NeoIPCMetadataDistribution.ps1` runs `Update-NeoIPCGeneratedMetadataDirectory` on **every build**,
before rendering the packages, so any divergence between the generators and the committed
`metadata/common/` tree surfaces as a **reviewable git diff** (a dirty tree after a build means the
committed metadata is stale, or was hand-edited in another form, and must be committed). CI's
`build-metadata` job fails when the build changed anything under `metadata/`.
`Compare-NeoIPCGeneratedMetadata` reports the generator drift without writing.

> **Removals and renames.** `ConvertFrom-NeoIPCMetadataJson` itself only writes the files its own rows name — a partial
> caller never deletes a file it was not given. `Update-NeoIPCGeneratedMetadataDirectory` closes that gap for the full
> re-materialize: after the tables are written it sweeps `expressions/` against them, deleting every `.dhis2` no cell
> names and pruning the directories that then stand empty. So a generated object that regeneration **drops or renames**
> (lowering the slot count, or an ontology change that removes/renames a rule) leaves no orphan, and the automatic
> drift-as-git-diff guarantee covers **additions, content changes, and removals/renames alike** — except a whole family
> that drops to zero rows: its `.csv` is not rewritten, its stale references keep their expression files in place, and
> retiring it is a hand decision.

**The rule this enforces: a program-rule expression that _enumerates an externally-sourced set_ is
GENERATED from that source, never hand-authored.** The membership sets — the ontology's viruses
(the subtree of its top-level `Viruses` node), the common-commensal set, the per-category resistance sets, the antibiotic domain
— all live in canonical external sources, and any rule that lists their codes must be derived from them.
A hand-authored enumeration is a defect on two axes: it **silently drifts** from its source as the source
grows (the `set virus` rule had drifted to 155 of the ontology's 212 virus codes before it was made
generated), and a long flat `||` chain **overflows the DHIS2 2.41 expression-parser's recursive
evaluator** (a `StackOverflowError` at tracker import). The generators avoid both — they read the current
source, and `Join-NeoIPCBalancedBooleanChain` emits the chain as fixed-size flat blocks joined into a
**balanced** binary tree (parse-tree depth `(BlockSize-1) + ceil(log2 blockCount)`, bounded as the set
grows), pretty-printed one code per line so the committed expression is human-readable and line-diffable.
Genuine clinical logic that *consumes* generated booleans (e.g. the LCBSI validation conditions reading
`#{… is recognized pathogen}`) is correctly hand-authored — the rule targets *enumerations of external
data*, not all operator-rich expressions.

## Authentication

Every cmdlet that talks to DHIS2 takes `-Auth`, the hashtable
`Resolve-NeoIPCAuth` returns. Resolve the credentials once and pass them on. A
cmdlet given no `-Auth` resolves them itself, from its `-Token` and, where it
has one, its `-UserName`:

1. `-Token`: a personal access token, or the path of a file whose first line
   is one;
2. without `-Token`, the environment variable `NEOIPC_DHIS2_TOKEN`, read the
   same way;
3. with neither, a prompt for a username and password.

A token that does not work leads to the same prompt, after a warning that says
what is wrong with it:

1. The value is neither a token nor the path of an existing file, or the file
   is empty or holds no token in its first line. The warning names where the
   value came from, never the value itself.
2. The server refuses the token, because it has expired or been deleted, for
   example. One request to the server finds that out, sent by the cmdlets and
   the report builders, which know the server, and by `Resolve-NeoIPCAuth` when
   you name it with `-Hostname`. An answer that says nothing of the token, or
   none at all, leaves the token in use.

Where nobody can answer, nothing is asked, no such request is sent, and a
missing token or a value of case 1 ends the call with an error: on a build
server (the environment variable `CI` is set), in a service, with redirected
input or output, and in a PowerShell started with `-NonInteractive`.

DHIS2 issues personal access tokens in two versions, and the module accepts
both:

| Version | Shape | Issued by |
|---------|-------|-----------|
| 1 | `d2pat_`, 32 letters or digits, and a 10-digit checksum (48 characters) | DHIS2 2.40 and earlier |
| 2 | `d2p_`, 44 letters or digits, and a 6-character checksum (54 characters) | DHIS2 2.41 and later |

The module checks a token's shape; DHIS2 checks its checksum. DHIS2 2.41 and
later refuse every version-1 token that 2.40 issued, with HTTP 400 "Checksum
validation failed", and the module's error, or `Import-NeoIPCMetadata`'s
summary, then says so: after an upgrade to 2.41 or later, create a new token on
the upgraded instance (in your profile, under Personal access tokens).

Without `-Hostname`, a cmdlet takes its host from the `NEOIPC_DHIS2_HOST`
environment variable, and with neither it stops: the module has no built-in
host, so nothing reaches an instance by omission. A `-Hostname` of white space
only is an error too, never a reason to take the variable's host. The cmdlets
that write or delete (`Import-NeoIPCMetadata`, `Deploy-NeoIPCMetadata`,
`Import-NeoIPCPlayData`, `Add-NeoIPCPartnerSite`, `Remove-NeoIPCPatient`,
`Remove-DHIS2PersonalAccessToken`, and `Clear-DHIS2PersonalAccessTokens`)
require `-Hostname` itself, so that each call names its target, and name that
host when they ask for confirmation. The report
builders (`scripts/Build-*.ps1`) and `scripts/Update-NeoIPCCache.ps1`, which
fills their tab-completion cache, are the exception: like the reports' R
scripts, they fall back to the NeoIPC production instance when neither names a
host, while a host of white space only stops them as well. Their `-Dhis2Path`
reaches only the reports' R code and the key of the
tab-completion cache; the department list is read from the instance's `/api`
root, as every read of the module is.

```powershell
# Host and token file from environment variables, set once for all commands
$env:NEOIPC_DHIS2_HOST = 'dhis2.example.org'
$env:NEOIPC_DHIS2_TOKEN = './my-token.txt'
$auth = Resolve-NeoIPCAuth

# The token file given directly
$auth = Resolve-NeoIPCAuth -Token ./my-token.txt

# The token checked against the server it is for
$auth = Resolve-NeoIPCAuth -Hostname dhis2.example.org

# A username and password: asks for the password
$auth = Resolve-NeoIPCAuth -UserName admin
```

## DHIS2 Versions

The cmdlets that talk to DHIS2 read the instance's version
(`/api/system/info`) and speak each release's request dialect. They are
verified against DHIS2 2.40.12, 2.41.10, 2.42.6, and 2.43.2. The three cmdlets
for recorded option codes are verified against other releases, which
[their section](#checking-and-correcting-recorded-option-codes) names, and stop
on the rest. What you see differs between releases in these ways:

1. **Links.** `DashboardUrl` (`Read-EnrolmentInfo`) opens Tracker Capture's
   dashboard on 2.41 and earlier, and the Capture app's enrolment page
   (`/apps/capture#/enrollment?…`) on 2.42 and later, which have no Tracker
   Capture. `EditUrl` (`Read-UserInfo`) opens the Users app at
   `dhis-web-user/index.html` on 2.41 and earlier, and at `apps/user` from
   2.42.
2. **Two-factor state.** Where `Read-UserInfo`'s `TwoFactorEnabled` comes from:

   | DHIS2 release | Source | What it says |
   |---------------|--------|--------------|
   | 2.41 and earlier | the user's `twoFactorEnabled` field | enabled from the moment the user asks for the QR code that sets up an authenticator app, before the user confirms the enrolment |
   | 2.42.0 to 2.42.5 and 2.43.0, their hotfix releases included | none | empty, with a warning naming 2.42.6 and 2.43.1 |
   | 2.42.6 and later, 2.43.1 and later | `api/users/twoFactor` | true for a confirmed authenticator app or email, false otherwise; empty for a disabled account or an invitation, which DHIS2 does not list there. Needs the authority ALL, and lists at most 10,000 accounts; a warning says when either leaves the column empty |

3. **Who sees which users.** On 2.41 and earlier, an account without the
   authority ALL does not see the accounts that hold any of its own user
   roles, itself included, unless the system setting that lets users grant
   their own roles (`keyCanGrantOwnUserAuthorityGroups`) is on, and
   `Read-UserInfo` warns such an account, whatever the setting, that its list
   may lack them; from 2.42 it sees them.
4. **Attribute values.** DHIS2 2.43.2 and later leave out the values of the
   patient attributes your account may not read through their sharing.
   `Read-PatientInfo` then warns, naming the attributes whose columns may be
   empty although a value exists.
5. **Patient IDs with slashes.** Before 2.42.1, DHIS2's filter parser may read
   a patient ID that holds more than one `/` as another one, so
   `Read-PatientInfo -NeoIpcId` refuses such an ID there; select the patient
   by its UID instead.
6. **Org units of an account with several data-capture org units.** DHIS2
   2.42 and later match with `withinUserHierarchy=true` only the org units
   whose path holds every one of such an account's capture units: none unless
   they lie on one line of descent, and then only the deepest one's subtree.
   The module reads the org units below each capture unit itself.
7. **Widened reads.** DHIS2 ignores a request parameter it does not know, on
   every release, and widens the read instead of refusing it; from 2.42 the
   2.40 names are among those it does not know. Every tracker read checks the
   records DHIS2 returns against its request, and a record it did not ask for
   ends the read with an error.
8. **Codes holding `,` or `]`.** DHIS2 2.42 and later cut an org-unit read's
   filter value that starts with `[` at its first `]`, and any other at its
   first `,` or line break, and read every filter value without its trailing
   `:` characters. The module looks an org-unit code holding `,` or `]` up
   within your hierarchy by a case-sensitive `like` read of the longest of its
   parts free of `,`, `%`, `\`, `[`, and line breaks, each taken without
   trailing `:`, or, where no part is left, among all the org units there, and
   compares the whole code itself. Every other code goes into a bracketed
   list, which those releases cut only at a `]`, so a code holding a line
   break is listed too. `Read-EventInfo -DataElementCode` reads data elements
   through `api/metadata`, which takes each filter whole, but whose `in` lists
   split on `,` on every release, so it looks a data-element code holding `,`
   up by the same `like` value, among all data elements where no part is left.
   `Read-UserInfo` reads the users of org units by the org units' UIDs.
9. **Enrolments and events on early 2.42 patches.** DHIS2 2.42.0 and 2.42.1
   select enrolments, and 2.42.0 to 2.42.2 select events, by the org unit they
   were entered in rather than by the owner of the patient's NEOIPC_CORE
   record: for `-OrgUnitCode` and `-OrgUnitId`, and for events also within the
   data-capture org units. The later patches and the other releases select by
   the owner.

On 2.40, the tracker reads apply the filters DHIS2 ignores when it reads
enrolments by UID themselves, and read such enrolments one at a time when DHIS2
refuses the whole read because your account may not read one of them, with an
error naming each one it refuses. They fill `EventIds` with a second read,
since DHIS2 2.40 returns no events with enrolments it reads by query, and
`Read-EnrolmentInfo` checks that an account without ALL has data-capture org
units before a read without org units, which DHIS2 2.40 answers such an account
with nothing, or by UID with a refusal per enrolment, rather than one refusal.

## Access and Scope

What the cmdlets show an account is what DHIS2 lets that account read. Where a
missing privilege empties a column or shortens a list, the cmdlet says so with
a warning or an error rather than return less in silence:

- **Org units.** Every lookup (`-OrgUnitCode`, `-OrgUnitId`,
  `Read-OrgUnitInfo`, `Get-NeoIPCDepartments`) stays within your hierarchy:
  your account's data-capture org units and the org units below them. A code
  or UID outside it is an error naming it, even where DHIS2 would let your
  account read the org unit's metadata.
- **Patients, enrolments, and events.** DHIS2 lets only an account with
  data-capture org units and data read access to NEOIPC_CORE read its
  records; without either, the read ends with an error that says which. The
  exception is DHIS2 2.40's answer to an account with ALL that has data-view
  but no data-capture org units: it reads that account's enrolments (those
  owned within its search org units, or every enrolment where it has none) and
  returns no patients rather than a refusal. Which
  records a read without an org-unit filter reaches depends on the account and
  the release (see the table below); where it reaches beyond your data-capture
  org units, it can return records of org units that the org-unit lookups
  above do not find. On DHIS2 2.43.2 and later, a patient attribute's values
  also need read access to the attribute.
- **Users.** `Read-UserInfo` needs the authority F_USER_VIEW, which ALL
  includes. On 2.41 and earlier the two-factor state comes with the user list;
  from 2.42.6 and 2.43.1 it needs ALL itself (see
  [DHIS2 Versions](#dhis2-versions)).
- **Tokens.** The token cmdlets work on your own tokens. With `-AllUsers` they
  reach every user's with ALL, and otherwise only those shared with your
  account, with a warning.

The records a tracker read without an org-unit filter reaches, NEOIPC_CORE
being a closed program, where *owned within* means that the patient's
NEOIPC_CORE record is owned within those org units or below them:

| Read | Account without ALL | Account with ALL |
|------|---------------------|------------------|
| Patients | owned within its data-capture org units, on 2.40 and 2.41 also within its search org units where it has any | as an account without ALL on 2.40 and 2.41; owned within its data-capture or search org units on 2.42; every patient from 2.43 |
| Enrolments | as patients | owned within its search org units, or within its data-capture org units where it has none, on 2.40 and 2.41 (on 2.40 without data-capture org units, see above); owned within either on 2.42; every enrolment from 2.43 |
| Events | owned within its data-capture org units | as an account without ALL up to 2.42; every event from 2.43 |

On 2.42.0 and 2.42.1 for enrolments, and on 2.42.0 to 2.42.2 for events, read
*entered within* for *owned within* (see [DHIS2 Versions](#dhis2-versions)).

So on 2.40 to 2.42, an account with ALL whose search org units reach beyond
its data-capture org units can read enrolments there, and on 2.42 patients,
whose events it cannot read; `Read-EventInfo -TrackedEntityId` names such a
patient as one whose events it cannot read. On 2.40 and 2.41,
`Read-EnrolmentInfo -TrackedEntityId` names such a patient as one it cannot
read, too, although the account's enrolment read returns the patient's
enrolments: the cmdlet looks the given patients up with a patient read, which
those releases limit to the data-capture org units for every account.

## OrgUnit Inspection

`Get-NeoIPCDepartments` lists the codes of the departments (org-unit group
NEO_DEPARTMENT) in your hierarchy. `Read-OrgUnitInfo` returns one record per
department: its hospital, country, and World Bank class, told by org-unit
group code (HOSPITAL, COUNTRY, WORLD_BANK_CLASSES) however many levels lie
between them, its trials, and whether it is a test unit. Codes and UIDs compare
exactly, case included, and come in ordinal order.

```powershell
# The codes of the departments in your hierarchy, test units left out
Get-NeoIPCDepartments -Auth $auth -ExcludeTestUnits

# Every department in your hierarchy, with its hospital, country, trials, and World Bank class
Read-OrgUnitInfo -Auth $auth

# The departments of one country
Read-OrgUnitInfo -Auth $auth -CountryCode DE

# Departments by code
Read-OrgUnitInfo -Auth $auth -OrgUnitCode NEO_DE_01, NEO_DE_02
```

## User Inspection

`Read-UserInfo` lists the user accounts DHIS2 lets you list, all of them or
those whose data-capture org units include one of the given org units, which
must lie in your hierarchy. Each comes with its org units, roles, and groups as
sorted lists, its state, its two-factor state (see
[DHIS2 Versions](#dhis2-versions)), and a link to its page in the Users app.

```powershell
# Every user account DHIS2 lets you list
Read-UserInfo -Auth $auth

# The users of the Austrian departments in your hierarchy
Read-OrgUnitInfo -Auth $auth -CountryCode AT | Read-UserInfo -Auth $auth

# The accounts DHIS2 reports without two-factor authentication, with links to their pages
Read-UserInfo -Auth $auth | Where-Object TwoFactorEnabled -eq $false |
    Select-Object Username, LastLogin, EditUrl
```

## Moving Users to the Current Roles

`Update-NeoIPCUserRoleAssignment` completes, on an instance whose users still hold the roles of earlier packages, a
deployment of the package's current roles and groups ([`metadata/common/README.md`](../../../metadata/common/README.md)).
It runs as a superuser, and stops before writing anything when the package's roles `NEOIPC_DELETE` and
`NEOIPC_REOPEN` are missing or the system setting that lets an account grant its own roles is on. Before it asks,
and under `-WhatIf` too, it has DHIS2 validate each role change without writing it: DHIS2 changes a user's roles by
importing the whole user again, so it refuses the change for a user whose stored record fails its checks (an e-mail
address or a WhatsApp number it rejects, or an OIDC mapping that another user holds). When DHIS2 would refuse any
change, the call writes nothing and names each such user with DHIS2's reasons, listing no plan; the operator corrects
each by hand, for example in the Users app, and runs it again, with `-WhatIf` first to read the plan. A validation
that gets no answer, or an answer that is not DHIS2's own, stops the call before any write as well, naming the refusals
found before it. Validating a disabled account's role change ends that account's sessions, as the change itself does,
and stores nothing. It then:

1. changes the roles of every user who holds a role it takes, in one update of the user, which makes DHIS2 mark that
   user's sessions as expired, taking effect at the user's next page request (restart DHIS2 after the call to end
   every session at once): it takes the retired roles, and `NEOIPC_USER_MANAGER` too on a DHIS2 release not known to check
   the roles a user manager grants (the check is in 2.41.10.1, 2.42.7.1, and 2.43.2.1 and the later patches of their
   lines, and in no 2.40 release up to 2.40.12; advisory GHSA-358v-xm7h-p6h3); with `-AddReopenToDeleteHolders` it
   also adds `NEOIPC_REOPEN` to every holder of `NEOIPC_DELETE`, whose predecessor carried the reopen right too;
2. disables, with its roles kept, every account that holds no role but those it takes, since DHIS2 refuses to leave
   a user without a role;
3. clears the self-registration role where it names a retired role, which DHIS2 would otherwise keep from being
   deleted;
4. deletes the retired roles no user holds any more, and the retired groups.

A retired role has no successor, so an account loses the rights of the retired roles it holds; the `-WhatIf` plan
lists every such account, and the operator gives each the current roles it needs before the run. The switch
`-AddReopenToDeleteHolders` belongs to the migration's runs alone, since a site may give `NEOIPC_DELETE` without
`NEOIPC_REOPEN` later. It asks once, listing every write, and a run stopped by a failure is completed by running it
again with the same switches.

```powershell
# What the migration's run would write, without writing
Update-NeoIPCUserRoleAssignment -Auth $auth -Hostname dhis2.example.org -AddReopenToDeleteHolders -WhatIf

# Write it, after one confirmation
Update-NeoIPCUserRoleAssignment -Auth $auth -Hostname dhis2.example.org -AddReopenToDeleteHolders
```

## Patient, Enrolment, and Event Inspection (Pipeline-Composable)

`Read-PatientInfo`, `Read-EnrolmentInfo`, and `Read-EventInfo` read the
patients, enrolments, and events of the program NEOIPC_CORE that DHIS2 lets
you read (see [Access and Scope](#access-and-scope)). Without a filter, a
cmdlet reads all of them; the filters of different parameters combine, so that
a record must pass each of them. `-OrgUnitCode` and `-OrgUnitId` form one set
of org units, and `-EventType` and `-ProgramStageId` one set of stages. A
record lies in an org unit when its patient's NEOIPC_CORE record is owned
there, which is how DHIS2 selects it, but for enrolments and events on early
2.42 patches (see [DHIS2 Versions](#dhis2-versions)). The owner is the org unit
of the patient's first NEOIPC_CORE enrolment until a transfer moves the
record; on 2.40 and 2.41, a later enrolment entered through the legacy
enrolment API, as Tracker Capture enters them, moves it too, to that
enrolment's org unit. A record's `OrgUnitId` is where it was registered or
entered.

Each code or UID that names no org unit in your hierarchy, each value that is
no DHIS2 UID, each stage or data element that does not exist, and each tracked
entity that is no NEOIPC_CORE patient you can read is an error naming it. When
none of the values given to a filter names anything, the cmdlet returns
nothing rather than read without that filter; an empty pipeline returns
nothing, whatever the arguments, and a filter given without a value is an
error.

Each cmdlet emits parent IDs and child ID lists on its output objects, and
takes pipeline-bound filter parameters with matching property names, so the
reads compose by exact property-name match, with no `[Alias]` indirection and
no `Select-Object` renames. Two kinds of filter take no pipeline input:
`-OrgUnitId`, since a record's `OrgUnitId` need not be the org unit that owns
it, so a patient piped on whose record another org unit owns would drop out;
and `Read-EventInfo`'s
`-CreatedBy`, `-UpdatedBy`, and `-StoredBy`, which compare exactly, so that
the events of piped enrolments are read whoever created or changed the
enrolments. `Read-OrgUnitInfo`'s records select through `-OrgUnitCode`.

`-NeoIpcId` compares patient IDs ignoring case, as DHIS2 does: `de-01` also
finds `DE-01`. DHIS2's event read takes one org unit, one tracked entity, and
one program stage, so with several values of one of them `Read-EventInfo` sends
one request per value and compares the others itself. Dates are `[datetime]`
in the server's time, and `EnrollmentIds`, `EventIds`, and `Notes` are string
arrays.

```powershell
# The enrolments of two departments
Read-EnrolmentInfo -Auth $auth -OrgUnitCode NEO_AT_01, NEO_AT_02

# Pipe from org units (OrgUnitCode binds to -OrgUnitCode)
Read-OrgUnitInfo -Auth $auth -CountryCode AT | Read-EnrolmentInfo -Auth $auth

# Admissions in the first half of 2025
Read-EnrolmentInfo -Auth $auth -AdmissionDateFrom 2025-01-01 -AdmissionDateTo 2025-06-30

# A patient by its NeoIPC patient ID, and its enrolments
Read-PatientInfo -Auth $auth -NeoIpcId 'NEO_AT_01-0042' | Read-EnrolmentInfo -Auth $auth

# From enrolments to their patients (TrackedEntityId binds)
Read-EnrolmentInfo -Auth $auth -OrgUnitCode NEO_DE_01 | Read-PatientInfo -Auth $auth

# Primary sepsis events of the last 90 days
Read-EventInfo -Auth $auth -OrgUnitCode NEO_DE_01 -EventType 'Primary Sepsis/BSI' `
  -OccurredAfter (Get-Date).AddDays(-90)

# Who entered infectious-agent names as free text recently? -DataElementCode
# keeps the events with a value for any of the codes.
$codes = @(
    'NEOIPC_BSI_PATHOGEN_1_NAME','NEOIPC_BSI_PATHOGEN_2_NAME','NEOIPC_BSI_PATHOGEN_3_NAME',
    'NEOIPC_HAP_PATHOGEN_1_NAME','NEOIPC_HAP_PATHOGEN_2_NAME','NEOIPC_HAP_PATHOGEN_3_NAME'
    # …add more codes as needed (use Tab completion: -DataElementCode NEOIPC_<Tab>)
)
Read-EventInfo -Auth $auth -DataElementCode $codes -UpdatedAfter (Get-Date).AddDays(-30) `
  | Group-Object OrgUnitId, CreatedBy `
  | Sort-Object Count -Descending `
  | Select-Object `
      @{ Name = 'OrgUnitCode'; Expression = { (Read-OrgUnitInfo -Auth $auth -OrgUnitId ($_.Name -split ', ')[0]).OrgUnitCode } }, `
      @{ Name = 'CreatedBy';   Expression = { ($_.Name -split ', ')[1] } }, `
      Count

# The pneumonia events of a country's departments (no -DataElementCode, so no DataValues)
Read-OrgUnitInfo -Auth $auth -CountryCode DE | Read-EventInfo -Auth $auth -EventType Pneumonia

# From events to their enrolments, with the link that opens each (DashboardUrl)
Read-EventInfo -Auth $auth -OrgUnitCode NEO_DE_01 -EventType Pneumonia `
  | Read-EnrolmentInfo -Auth $auth
```

## Working With Event dataValues

With `-DataElementCode`, `Read-EventInfo` adds `DataValues`, a
PSCustomObject with a property per code you passed, in the order you passed
them: `$null` where the event has no value for it, else the value with its
`StoredBy`, `CreatedAt`, `UpdatedAt`, `CreatedByUsername`, and
`UpdatedByUsername`. Without the parameter, `DataValues` is left out, since
DHIS2 names data values by UID and decoding them takes another metadata read.

```powershell
$events = Read-EventInfo -Auth $auth -DataElementCode 'NEOIPC_BSI_PATHOGEN_1_NAME' `
  -OccurredAfter (Get-Date).AddDays(-30)

# Direct access by code
$events[0].DataValues.NEOIPC_BSI_PATHOGEN_1_NAME.Value
$events[0].DataValues.NEOIPC_BSI_PATHOGEN_1_NAME.StoredBy

# Flatten into a tabular form with one column per DE code
$events | Select-Object EventId, OccurredAt, CreatedBy -ExpandProperty DataValues
```

## Removing Patients

`Remove-NeoIPCPatient` deletes patients entered in error, each with all its
enrolments and events. Before it deletes anything it shows a preview with
DHIS2's own dry run, and it asks once; it then deletes one patient per request
and proves each deletion by reading the patient back.

```powershell
$auth = Resolve-NeoIPCAuth

# Preview, including DHIS2's own refusals; nothing is deleted.
Remove-NeoIPCPatient -OrgUnitCode NEO_DE_01 -NeoIpcId 'NEO-0042', 'NEO-0043' `
  -Auth $auth -Hostname neoipc.example.org -WhatIf

# Delete, after one confirmation.
Remove-NeoIPCPatient -OrgUnitCode NEO_DE_01 -NeoIpcId 'NEO-0042', 'NEO-0043' `
  -Auth $auth -Hostname neoipc.example.org

# Write the plan to a file, review it, then delete exactly the reviewed patients.
Remove-NeoIPCPatient -OrgUnitCode NEO_DE_01 -NeoIpcId (Get-Content ./ids.txt) `
  -Auth $auth -Hostname neoipc.example.org -WhatIf |
  Where-Object Outcome -eq 'WouldDelete' |
  Select-Object TrackedEntityId, OrgUnitId, OrgUnitCode, NeoIpcId | Export-Csv ./plan.csv
Import-Csv ./plan.csv | Remove-NeoIPCPatient -Auth $auth -Hostname neoipc.example.org
```

**Selection.** Every selection names the department its patients belong to,
since a NeoIPC patient ID is unique only within its department:

1. `-OrgUnitCode` with `-NeoIpcId`, matched exactly (DHIS2 itself compares
   patient IDs ignoring case);
2. `-OrgUnitCode` with `-TrackedEntityId`;
3. piped patient records carrying `TrackedEntityId` and `OrgUnitId`, and
   optionally `NeoIpcId`, which must then be the patient's.

Enrolment and event records carry `TrackedEntityId` too; piped as they come,
they are refused, so that a list of events piped by mistake does not select
their patients.
`-MaximumCount` (default 25) caps a run before any request.

**What is refused.** DHIS2 deletes every live enrolment and event of a patient
with it, in every program, without checking them. A run therefore sends no
deletion for:

1. selectors that differ only in case, contradict each other, or are
   malformed;
2. a piped `OrgUnitId` that names no department, or another one than
   `-OrgUnitCode`;
3. before DHIS2 2.42.1, a patient ID holding more than one `/`, which those
   releases may look up as another patient ID: select such a patient by its
   UID;
4. a patient ID that matches more than one patient, and a piped `NeoIpcId`
   that is not the patient's;
5. a patient registered or owned outside the department, enrolled in another
   program, or with an enrolment or event in another org unit, and one whose
   read lacks what these rules check;
6. a patient that DHIS2's own dry run (`importMode=VALIDATE`, which `-WhatIf`
   runs too) refuses.

A dry run whose answer reports any patient as deleted ends the run at once
(`DryRunDeleted`).

**Outcomes.** One object per selected patient:

| Outcome | Meaning |
|---------|---------|
| `WouldDelete` | `-WhatIf`: the patient would be deleted |
| `Declined` | the confirmation was declined |
| `Deleted` | the read-back shows the patient, and every enrolment and event the preview showed live, deleted, and the patient's own read answers 404; a `Reason` says why the run stopped there |
| `AlreadyDeleted` | deleted before this run |
| `NotFound` | no such patient where DHIS2 looks, by program owner: by patient ID, in the department; by UID, within your data-capture org units, and on 2.43 for a superuser anywhere |
| `Refused` | by rules 1 to 6 (`Reason`, `ErrorCodes`) |
| `Failed` | DHIS2 answered, and the patient is still there |
| `Unverified` | neither the deletion nor its failure can be proven |
| `NotAttempted` | the run stopped before this patient |

DHIS2 looks a patient up by program owner, so where `NEOIPC_CORE` is the
patient type's only program, a patient the department registered whose
`NEOIPC_CORE` owner is another org unit comes back `NotFound` by its patient
ID. By its UID it comes back `Refused` (rule 5) when that owner lies within
your data-capture org units, or you are a superuser on 2.43, and `NotFound`
otherwise.

A run carries on after a failure that concerns one patient. It stops, naming
the cause in the `Reason` of the patient it stopped at, when DHIS2 denies
access, queues the deletion as a job, or gives an answer that contradicts the
request or the read-back; when DHIS2's answer is lost and the read-back does
not prove the deletion; when the read-back fails or finds the patient's data
deleted in part; and when the deletion took data the preview did not show, or
showed elsewhere, which DHIS2 deletes with the patient unchecked (`Deleted`,
with the `Reason` `UnpreviewedData`): an enrolment or event added, or moved to
another org unit, after the preview read the patient; its registration moved;
or its program ownership changed. The read-back sees the enrolments and events
you can read, and the program owners of every program, so an enrolment added in
a program you cannot read shows through its owner.
Running it again is safe: a deleted patient comes back `AlreadyDeleted` by UID
and `NotFound` by patient ID.
`-WhatIf` writes no errors; otherwise every result but `WouldDelete`,
`Declined`, `Deleted`, and `AlreadyDeleted` writes one, the refusals before the
first deletion, so that `-ErrorAction Stop` deletes nothing while any selected
patient is refused or not found.

**Who may delete.**

1. A patient with a live enrolment needs `F_TEI_CASCADE_DELETE` (the role
   `NEOIPC_DELETE` carries it, and `ALL` includes it), or DHIS2 refuses it
   with `E1100`.
2. The patient's registration org unit must lie within your data-capture org
   units, on DHIS2 2.40 to 2.42 even for a superuser (`E1000`).
3. Without `ALL`, a deletion also needs data-write access to the NeoIPC Patient
   type and to one of its programs, and ownership: the owner of the CLOSED
   program `NEOIPC_CORE` must lie within your data-capture org units (`E1003`;
   on 2.43 `E1001`, `E1323`, or `E1324`).

The preview counts only the enrolments and events you can read, while DHIS2
deletes every live one.

DHIS2 2.40 and 2.41 refuse to delete a patient whose enrolment or event has a
scheduled program notification, which a "schedule message" program-rule action
creates; such a patient ends `Failed`. From 2.42 DHIS2 deletes the notifications
with the patient. With `http.security.csrf.enabled` on (2.42 and later), DHIS2
refuses every deletion.

**What DHIS2 keeps.** The deletion is logical:

1. The patient, its enrolments (set to `CANCELLED`), and its events stay in the
   database, flagged as deleted; the events keep all their data values.
2. Its attribute values, the patient ID among them, are removed. DHIS2 2.40 and
   2.41 keep each removed value in the attribute-value audit while
   `changelog.tracker` is on (the default); 2.42 and later clear the patient's
   attribute change log, though rows an upgrade did not migrate can remain in
   the older audit table.
3. Its notes and program-ownership records stay, and so do the files of
   file-type attributes; analytics tables keep the data until they are next
   generated.
4. The messages the program notifications of `NEOIPC_CORE` sent about the
   patient name its patient ID and stay as they are. Removing one in the
   Messaging app removes it for that user only, while
   `DELETE /api/messageConversations/{id}` deletes it for everyone, which needs
   `ALL`, or `F_METADATA_IMPORT` and, from 2.41, being one of the
   conversation's participants, such as a recipient.

**Removing the records for good** is DHIS2's maintenance task for soft-deleted
tracker data, a separate decision this cmdlet never takes. It removes every
soft-deleted patient on the instance, not only these, and needs `ALL` or
`F_PERFORM_MAINTENANCE`. Run it from the Data Administration app, or as
`POST /api/maintenance` with `softDeletedRelationshipRemoval`,
`softDeletedEventRemoval`, `softDeletedEnrollmentRemoval`, and
`softDeletedTrackedEntityRemoval` (on 2.40:
`softDeletedTrackedEntityInstanceRemoval`, which 2.42 and later ignore without
an error) set to `true` together, since the tracked-entity removal alone can
fail on records the others remove first.

**Verified releases.** The cmdlet relies on DHIS2 behaviour read in the source
of 2.40.12, 2.41.10, 2.42.6, and 2.43.2, and confirmed by a removal run against
a synthetic instance of each. A later patch of one of these lines counts as
verified; any other release is refused before a patient is read, unless
`-AllowUnverifiedVersion` is given. On such a release DHIS2's dry run is
unverified as well: should its answer report any patient as deleted, the run
ends at once, though what the dry run did cannot be undone.

## Checking and Correcting Recorded Option Codes

The reports join a recorded value to its option by the option's code, exactly,
so a value that no current option of its element's option set carries drops out
of their tables. Such a value is left behind when an option's code changes, and
DHIS2's import lets one in that matches a code only ignoring case.

`Find-NeoIPCUnresolvedOptionValue` lists them. It reads every value recorded
under an option-set data element of `NEOIPC_CORE`'s stages and under an
option-set attribute of the program, and returns one
`NeoIPC.RecordedOptionValue` per element and distinct value that resolves to
no current option, with the number of records holding it under that element.
It writes nothing.

```powershell
$auth = Resolve-NeoIPCAuth

# Every recorded value that resolves to no current option; one error at the end when there is any.
Find-NeoIPCUnresolvedOptionValue -Auth $auth -Hostname neoipc.example.org

# Count the records holding given codes as well, and end a script when any value resolves to nothing.
Find-NeoIPCUnresolvedOptionValue -Auth $auth -Hostname neoipc.example.org `
  -CountCode 'Doxycilin', 'Metacylin' -ErrorAction Stop
```

**What it returns.** A record carries `Source` (`Event` or `Attribute`),
`Element` and `OptionSet` (codes), `Value`, `Count` (records holding it under
the element), `Resolves`, `IgnoringCase`, and `Counted`:

1. a value that is no current option code of the set, compared exactly, does
   not resolve; one that matches a code only ignoring case names that code in
   `IgnoringCase`;
2. with `-CountCode`, every element and recorded value equal to a code given
   is returned too, with `Counted` set, whether it resolves or not.

After the records it writes a summary to the host (the records read, the values
checked, the distinct values resolving to nothing and the records holding one
or more of them, and the records holding each counted code, none included) and,
when any value resolves to nothing, one error,
`NeoIPCUnresolvedOptionValueFound`, so that `-ErrorAction Stop` ends a script
there. A value counts once however many elements record it, and a record once
however many of its values count, so these figures are not the sums of the
records' `Count`.

**What it reads.** The account must be a superuser (`ALL`): the run stops
before any other read otherwise. The reads take the org-unit mode `ALL`, since
DHIS2 2.40 to 2.42 read a `CLOSED` program's events under `ACCESSIBLE` only
within the account's data-capture org units, even for a superuser. They read
every event of each stage that holds an option-set data element, and every
patient with a `NEOIPC_CORE` record, in pages or by UID, so that no response
holds the whole instance, and check each read:

1. against an inventory of the records' UIDs, reading any inventoried record a
   page missed by its UID;
2. for the patients, against the patients of the events read as well, which are
   read whether the inventory holds them or not. When it lacks any, a warning
   gives their number: the inventory then has a gap, and a patient it lacks who
   has no event is not read.

A record that cannot be read again, one DHIS2 returns although the read did
not ask for it, and one that lacks the list of its values (an event's
`dataValues`, a patient's `attributes`) or, being an event or an enrolment, its
patient, all of which DHIS2 writes for every such record, stop the run.
Soft-deleted records are not read, nor is a patient whose every `NEOIPC_CORE`
enrolment was deleted, although DHIS2 keeps the patient and the patient's
attributes. From 2.41 a read of `NEOIPC_CORE`'s records
reaches only patients with a program-owner record for it, which DHIS2 writes
with each enrolment; on 2.40 the patients are found through their enrolments,
which need one too. From 2.41, a read of the patients outside the account's
data-capture org units stops with DHIS2's `maxteicountreached` when
`NEOIPC_CORE`'s `maxTeiCountToReturn` is above zero and the patients outnumber
it, and with "At least N attributes should be mentioned in the search
criteria." when its `minAttributesRequiredToSearch` is above zero; and the
paged read of the patients' inventory stops with "Invalid page size: 5000. It
must not exceed the system limit of KeyTrackedEntityMaxLimit N." when that
system setting is above zero and below the inventory's page size of 5000. On
2.40 none of these applies, since the patients are inventoried through their
enrolments and read by UID without the program.

**Verified releases.** The reads rely on DHIS2 behaviour read in the source of
2.40.12, 2.41.11, 2.42.7, and 2.43.3. On 2.40.12 and 2.41.11, runs against local
instances with synthetic records also returned exactly the values planted there;
2.42.7 and 2.43.3 had no such run. A later patch of one of these lines counts as
verified; any other release stops the run before a record is read, unless
`-AllowUnverifiedVersion` is given.

### Rewriting Old Codes in the Events

`Update-NeoIPCRecordedOptionCode` corrects such values after a deployment that
changed option codes in place: every value of the data elements given, in every
non-deleted `NEOIPC_CORE` event, that equals an old code of `-CodeMap`, compared
exactly, is set to its new code. A value that matches an old code only ignoring
case is left as it is, for the audit to report. It corrects a recorded code that
no option of the set carries, such as that of an option its set has dropped, in
the same way and at any time. It changes no patient's attribute, and removes no
value.

```powershell
$auth = Resolve-NeoIPCAuth
$slots = 1..9 | ForEach-Object { 'NEOIPC_SURVEILLANCE_END_AB_SUBST_{0:d2}' -f $_ }
$map = @{ 'J01AA08' = 'J01AA08_P'; 'J01XX01' = 'J01XX01_P'; 'Cefoselis' = 'tmp_002'; 'Micronomicin' = 'tmp_001' }

# The plan, which DHIS2 has validated, without writing.
Update-NeoIPCRecordedOptionCode -Auth $auth -Hostname neoipc.example.org -CodeMap $map -DataElementCode $slots -WhatIf

# The rewrite, after one confirmation; then the audit, which must find nothing.
Update-NeoIPCRecordedOptionCode -Auth $auth -Hostname neoipc.example.org -CodeMap $map -DataElementCode $slots
Find-NeoIPCUnresolvedOptionValue -Auth $auth -Hostname neoipc.example.org -ErrorAction Stop
```

**What is refused before any write.** The run stops, naming every problem:

1. before any request, when the map is empty, holds a blank code, maps a code
   to itself, or maps a code to one that is an old code as well;
2. before any other read, when the account is no superuser (`ALL`);
3. on a release it is not verified on (below);
4. when a data element given is no data element with an option set in
   `NEOIPC_CORE`'s stages, a new code is no current option code of its set, or
   an old code still is one: the deployment has then not changed it yet;
5. before any import request (`POST api/tracker`), so before any validation or
   write, under `-WhatIf` too, naming each event but no account, when an event
   to rewrite
   1. is stored as `VISITED`, which DHIS2 turns into `ACTIVE` on any update,
   2. is not completed but holds a completion date (`completedAt`) or user
      (`completedBy`), both of which DHIS2 clears on any update of an event that
      is not completed,
   3. holds in `storedBy` another account than that of its creator
      (`createdBy`), unless `-AcceptClearedStoredBy` is given,
   4. holds a `storedBy` and no username of its creator to compare it with, or
   5. has an assigned user (`assignedUser`), since DHIS2 clears `storedBy` and
      the assigned user on any update;
6. when DHIS2's validation (`importMode=VALIDATE`) refuses any change, under
   `-WhatIf` too, or answers without an import report of its own.

**Program rules.** DHIS2 2.40.12 evaluates none of `NEOIPC_CORE`'s program rules
in an import, and its answer does not say so. So the validation finds no event
that breaks a rule, and such an event is rewritten like any other; what it
breaks stays as it was entered. The entry forms, which evaluate the rules
themselves, are not affected.

The validation leaves the rules on all the same. By DHIS2's source, a release
whose import evaluates them checks the whole event, its stored data values
merged with the changed ones, and a rule's error then refuses the event before
any write. Such a release also adds the value an `ASSIGN` rule computes to the
event and validates it against its data element, so a refusal such as E1302 may
name a data element the rewrite does not send. An example is a Surveillance-End
event dated before its enrolment, whose computed patient days are negative; it
needs a correction by hand.

The writes skip the rules (`skipRuleEngine`), so that no rule can change a
value: where DHIS2 evaluates them, it would write the values its `ASSIGN` rules
compute, such as the patient days of a completed Surveillance-End event, each
without the user who stored it.

**How it writes.** It reads the events as the audit does, then each event that
holds an old code by itself, with every field that DHIS2's API shows of it,
except the times and users that every update sets, and except what an update
leaves as it is by DHIS2's source: the users it holds as the creator and last
editor of each value, the event's notes, and its relationships. DHIS2 then
validates every change before any write. A warning of the validation is shown as
a PowerShell warning naming the event, its code, and DHIS2's message, under
`-WhatIf` too, and the run goes on; E1308, which announces a value a program
rule would assign, is passed over, since the writes run no program rule.
DHIS2 then writes only the changed values. Each request carries 100 events at
most, as an atomic update (`atomicMode=ALL`) that also skips DHIS2's side
effects of an import (`skipSideEffects`), such as the notifications of its
program rules. An event's update sends the fields DHIS2 2.40.12 overwrites on
an update whatever the request holds, as read, and only the values that
change, each with the user it was stored by; DHIS2 keeps every value a request
leaves out. Beyond the event's values and its own last update, each rewrite
sets the `lastUpdated` and `lastUpdatedBy` of the event's patient (tracked
entity) to the run's time and account, as 2.40.12 does for the patient of every
event it updates, whatever `skipSideEffects` says; and DHIS2's change log of
tracker data, which 2.40.12 keeps by default, records each changed value with
the run's account. It asks once, listing the number of values per old and new
code. Directly before each request it reads the request's events again and
stops, writing nothing of that request, when any field or value read before
has changed; after each request it reads its events back and checks that every
changed value holds its new code and that everything else read before is
unchanged, except for the event's `storedBy`.

**What a rewrite costs.** DHIS2 2.40.12 clears an event's `storedBy` on every
update through its tracker import, whatever the request holds. Who created the
event stays known, since `createdBy` stays. `storedBy` holds the account of the
event's last full save: Tracker Capture sets it when somebody completes or
reopens the event or saves its due date, but not when somebody enters a value.
So it differs from `createdBy` in every event that one person created and another
completed, and the rewrite loses that account; `completedBy`, which stays,
usually names it as well. A run therefore refuses such an event unless
`-AcceptClearedStoredBy` is given, and where `completedBy` names another
account, only a backup from before the run then keeps it. The command neither
makes nor checks one, so make sure first that it exists and can be restored.
Before the question, a line says how many events hold a `storedBy`, and in how
many it is not the creator's. By DHIS2's source the same update clears two more
fields, which its API does not show: the date of a synchronization between
servers, and the messages linked to the event. Neither holds anything in an
event of `NEOIPC_CORE`: the synchronization marks events of programs without
registration alone, and no release from 2.31 to 2.40 links a message to an
event.

**Outcomes.** One `NeoIPC.RecordedOptionCodeChange` per value: `Event`,
`OrgUnit`, `DataElement`, `OldCode`, `NewCode`, and `Done`, which `-WhatIf` and
a No answer leave false. A request that fails, a write whose report carries any
warning, or a read-back that differs stops the run, naming how many values were
rewritten and read back; a later run reads the instance afresh and rewrites only
what still carries an old code. Unless DHIS2's error report proves that it wrote
nothing, each event of the request is read back whatever DHIS2 answered. What
the stop then lists needs a look by hand before the next run, which reads only
events that still hold an old code:

1. what a read-back found changed beside the codes, with what it was before, but
   for an account (`storedBy`, `createdBy`, `assignedUser`, `completedBy`), of
   which it says only that it changed or is gone, since it mostly names a
   person, and the backup holds what it was; and a warning of the report;
2. the events that could not be read back, each with the codes it was to get, to
   be compared with the backup;
3. the events that still held their old codes when the request drew no answer of
   DHIS2's own. DHIS2 may still be writing them, since it carries an import to
   its end even when its answer reaches no one. Once the import has ended, at
   the latest after a restart of DHIS2, a run with `-WhatIf` no longer lists
   those that were written after all, to be compared with the backup too.

Run it while no one enters data: an edit since the first read of an event stops
the run before the event's request, but an edit in the moment between the read
before a request and the write is still set back to what the first read found,
and the read-back, which compares with that read, cannot see it. A host that
cannot ask ends the run with `NeoIPCConfirmationUnavailable` before any write;
`-Confirm:$false` writes without asking.

**Verified releases.** The update relies on DHIS2 behaviour read in the source
of 2.40.12; a run against a local instance of it with synthetic records also
rewrote every old code and changed nothing else of the events but `storedBy` and
the marks of the update. A later patch of
the 2.40 line counts as verified; any other release stops the run before an
event is read, unless `-AllowUnverifiedVersion` is given. DHIS2 2.41.10,
2.42.6, 2.43.1, and the later releases of their lines refuse to update an event
that is completed and stays completed in a stage that blocks its entry form
after completion (E1326), which every `NEOIPC_CORE` stage does; their
validation names every such event, as it did in a run on 2.41.11, which wrote
nothing.

### Deleting Options No Set Lists

`Remove-NeoIPCUnlistedOption` deletes options by their codes, each an option
that no option set lists any more: a deployment does not delete single options
(`Deploy-NeoIPCMetadata` refuses them in `-Delete`), and an option its set drops
stays behind. It deletes an option only when nothing would change with it but
the option itself.

```powershell
$auth = Resolve-NeoIPCAuth
$codes = 'Doxycilin', 'Metacylin', 'Piperacillin', 'AEN', 'ACI'

# Every check, and the options it would delete, without deleting one.
Remove-NeoIPCUnlistedOption -Auth $auth -Hostname neoipc.example.org -Code $codes -WhatIf

# The deletes, after one confirmation, each read back as gone.
Remove-NeoIPCUnlistedOption -Auth $auth -Hostname neoipc.example.org -Code $codes
```

**What is refused before any delete.** The run stops, naming every problem:

1. before any other read, when the account is no superuser (`ALL`);
2. on a release it is not verified on (below);
3. when a code is the code of no option, compared exactly, or of more than one;
4. when an option belongs to an option set, by its own reference to the set or
   in the set's list of options;
5. when a program rule action names an option: DHIS2's database refuses the
   delete then (`fk_programruleaction_option`);
6. when an option group lists an option: DHIS2 would drop the option from the
   group without a word, changing a group a deployment may own;
7. when a value recorded in an event of any `NEOIPC_CORE` stage or for a patient
   of the program carries a code, compared ignoring case, since DHIS2's import
   took such a value for the option while a set listed it. The records are read as
   the audit reads them, and every value counts, whatever its data element or
   attribute: one that has left its stage or lost its option set keeps the codes
   recorded under it. So does a value that equals the code by chance, such as a
   number under a data element that never had an option set. Only of an attribute
   that belongs to no tracked-entity type and no program does DHIS2 return no
   value;
8. when DHIS2's list of the patients has a gap, of which the audit only warns.
   An enrolment deleted while the run read is one cause, and the next run then
   goes through. An enrolment without a program owner is another, and stops
   every run; the options can stay, which does no harm.

**How it deletes.** It writes the options to the host, asks once, and deletes
them one by one (`DELETE api/options/{id}`), reading each back, which must
answer HTTP 404: DHIS2 runs the delete as a metadata import and answers HTTP 200
also when the import deleted nothing.

**Outcomes.** One `NeoIPC.UnlistedOptionRemoval` per code: `Code`, `Option`
(its UID), `Name`, and `Outcome`, which is `Deleted`, `WouldDelete` under
`-WhatIf`, or `Declined` after a No answer. A delete that fails, or that the
read-back does not show as gone, stops the run, naming the options deleted
before it; a code whose option is gone is the code of no option and stops a
later run, so run it again with the codes it names as not deleted yet. The
read-back decides also when the delete itself failed or drew no answer; a 404
then counts only if DHIS2's list of the options lacks the option too, since a
proxy can answer 404 as well. Where it tells nothing either, the code is left
out of them, and the error says where to look. A host that cannot ask ends the
run with `NeoIPCConfirmationUnavailable` before any delete; `-Confirm:$false`
deletes without asking.

**Verified releases.** The checks and the delete rely on DHIS2 behaviour read
in the source of 2.40.12 and 2.41.11. On both, runs against local instances with
synthetic records also deleted an option, and refused one that a set lists, one
that a group lists, and one whose code a record carries. A later patch of one of
these lines counts as verified; any other release stops the run before an option
is read, unless `-AllowUnverifiedVersion` is given.

## Personal Access Token Lifecycle Management

`Read-DHIS2PersonalAccessToken` lists your own tokens: DHIS2 lists every
user's tokens to an account with the authority ALL, so the cmdlet compares
their creator with your account itself. `-AllUsers` lists every token DHIS2
lets your account read: every user's with ALL, otherwise only those shared
with your account, with a warning. `-Id` reads exactly the tokens it names. The
output is `Id`, `Expire` (UTC), `Created`, `CreatedBy`, and `AllowedMethods`;
DHIS2 never returns a token's key.

`Remove-DHIS2PersonalAccessToken` asks before each token it deletes; `-Force`
skips the question, and `-WhatIf` deletes nothing. It reports `Deleted`,
`WouldDelete`, `Declined`, or `Failed` for each token, and HTTP 401 ends the
run. That happens once the run has deleted the token it authenticates with: at
once on DHIS2 2.41 and later, and on 2.40, whose token cache keeps a deleted
token working, up to an hour later; before any deletion, a 401 means that DHIS2
refused the credentials, and the error gives DHIS2's reason. A value given as an
id that holds a token's prefix (`d2p_` or `d2pat_`) is never shown, and a value
that is no DHIS2 UID is never sent. `Clear-DHIS2PersonalAccessTokens` deletes
your expired tokens through it, `-All` all of your tokens, the one you
authenticate with included, and `-AllUsers` extends either to every token your
account may read. Both require `-Hostname`.

```powershell
# Your own tokens
Read-DHIS2PersonalAccessToken -Auth $auth -Hostname dhis2.example.org
# Alias: Read-PAT

# Two tokens by UID, whoever created them
Read-DHIS2PersonalAccessToken -Id 'aBcDeFgHiJ1', 'kLmNoPqRsT2' -Auth $auth -Hostname dhis2.example.org

# Delete one token, after asking
Remove-DHIS2PersonalAccessToken -Id 'aBcDeFgHiJ1' -Auth $auth -Hostname dhis2.example.org
# Alias: Remove-PAT

# Which of your expired tokens a clean-up would delete; nothing is deleted
Clear-DHIS2PersonalAccessTokens -Auth $auth -Hostname dhis2.example.org -WhatIf
# Alias: Clear-PATs
```

## Report Generation Helpers

These functions are used by the report scripts (`Build-PartnerReport.ps1`,
`Build-ReferenceReport.ps1`, etc.) but can also be called directly.

### Scoped Auth Environment Variables

```powershell
# Run a script block with DHIS2 auth env vars set (and securely cleared after)
$auth = Resolve-NeoIPCAuth -Token $Token
Invoke-WithNeoIPCAuth -Auth $auth -ScriptBlock {
    # $env:NEOIPC_DHIS2_TOKEN (or USER/PASSWORD) is set here
    # R/Quarto child processes pick it up via neoipcr::get_auth_data()
    quarto render Partner-Report.qmd
}
# env vars are restored to their original values here, even on error
```

### Quarto & Rscript Rendering

```powershell
# Render with error/warning parsing
$result = Invoke-QuartoRender -Arguments @('render', 'Report.qmd', '--to', 'pdf')
$result.Status   # 'Success' or 'Error'

# Rscript with rlang error handling
$result = Invoke-Rscript -Arguments @('--vanilla', 'Generate-Data.R', '--output', 'data.json')
$result.Status   # 'Success' or 'Error'
```

### Locale Handling

```powershell
# Split locale code. The accepted tag is a two- or three-letter language with an optional
# two-letter territory, behind an underscore or a hyphen; any other tag is refused. LcAll is
# the POSIX name for the tag's children (language_Territory.UTF-8), null for a bare language.
Split-NeoIPCLocale -Locale 'de_AT'
# @{ Language = 'de'; Territory = 'AT'; Code = 'de_AT'; LcAll = 'de_AT.UTF-8' }

# Resolve localized QMD file. A language the report has no source for is refused, never
# answered with the English source; the error names the languages the report builds in and,
# where sources still lack their texts, the run that writes them. A language whose texts
# scripts/Invoke-Localization.ps1 -Update writes do not stand is refused alike.
Resolve-NeoIPCLocaleQmd -ReportDirPath ./reports/Partner-Report -BaseName 'Partner-Report' -Locale 'de'
# Returns Partner-Report.de.qmd; -Locale 'de-AT' returns it too, the tag's language deciding

# The languages a report builds in: English while its unsuffixed source stands, and every
# further language whose source and generated texts both stand. The builders' tab-completion
# offers these and the refusal above refuses every other language to them.
Get-NeoIPCReportLanguages -ReportDirPath ./reports/Partner-Report -BaseName 'Partner-Report'
# @('de', 'en', ...) — on a checkout without any localization run, @('en')

# Read a builder's locale request as one list: split commas, trim, lower-case, spell every tag's
# separator an underscore, and drop repeats, so one tag spelled any way, or several joined in one
# entry, yields one report each; a list in which no language is left is refused, not built into a
# success of nothing.
Resolve-NeoIPCLocaleList -Locale @('DE_AT', 'de-at', 'en,de')
# @('de_at', 'en', 'de')
```

### Build Reports

```powershell
# Write a build summary to console and optionally to JSON. Common fields (site codes,
# locales/formats, per-step log, parameter snapshot, ...) are first-class parameters;
# the module owns the JSON schema so every report wrapper stays consistent by construction.
$status = Write-NeoIPCBuildReport -Name 'Partner Report Build' -StartedAt $startedAt `
    -Errors $errors -OutputFilePaths $outputFiles -BuildCompleted $true `
    -BuildReportFilePath './build-report.json' `
    -SiteCodes $siteCodes -OutputLocales @('en', 'de') -OutputFormats @('pdf')

# Per-step logging: build a step, then record its outcome from an
# Invoke-Rscript / Invoke-QuartoRender result ('Success' -> success, 'Error' -> error).
$step = New-NeoIPCBuildStep -SiteCode 'NEO_DE_01' -OutputLocale 'de' -OutputFormat 'pdf'
$step = $step | Complete-NeoIPCBuildStep -Result $renderResult
```

### Quarto Parameter Pairs

```powershell
# Convert a hashtable to -P key:value pairs for quarto render. Strings are
# quoted as single-quoted YAML scalars, so a value with a colon, a hash sign, or
# a leading space reaches the render as the text given; booleans and numbers go
# plain, so they arrive as a boolean and a number rather than as text. A value
# that is null, empty, or only whitespace is skipped: no pair is emitted for it.
$pairs = Build-QmdParamPairs -Values @{
    unitCodes = 'NEO_DE_01'
    reportingPeriodFrom = '2025-01-01'
}
# @('-P', "unitCodes:'NEO_DE_01'", '-P', "reportingPeriodFrom:'2025-01-01'")

# The quoting Build-QmdParamPairs applies to every string value, on its own for
# a pair a wrapper builds by hand
Format-QmdParamValue -Name hospitalName -Value 'St Mary: neonatal intensive care unit'   # 'St Mary: neonatal intensive care unit'
```

### Report Editions and the Department Floor

```powershell
# The render parameters one preset of a report's presets.json sets,
# to seed a build with (Build-ReferenceReport.ps1 -Preset does this itself)
$preset = Get-NeoIPCReportPreset -PresetsFilePath ./reports/Reference-Report/presets.json -Name 'class-range-edition'

# How many departments a serialized reference dataset was built from. R does
# the decoding, so Rscript must be on PATH and its R must carry jsonlite.
$departments = Get-NeoIPCReferenceDatasetDepartmentCount -DatasetFilePath ./reference-data.json
```

## Tab Completion

`-OrgUnitCode` (on `Read-OrgUnitInfo`, `Read-UserInfo`, `Read-PatientInfo`,
`Read-EnrolmentInfo`, `Read-EventInfo`, `Remove-NeoIPCPatient`) and `-DataElementCode` (on
`Read-EventInfo`) complete from local caches, one per DHIS2 instance. Populate
them with the unified cache-refresh script, which takes its host as the report
builders do: `-Dhis2Hostname`, else `NEOIPC_DHIS2_HOST`, else the production
instance.

```powershell
./scripts/Update-NeoIPCCache.ps1 -Dhis2Hostname dhis2.example.org  # refresh everything
./scripts/Update-NeoIPCCache.ps1 -Dhis2Hostname dhis2.example.org -Sites         # only the site codes
./scripts/Update-NeoIPCCache.ps1 -Dhis2Hostname dhis2.example.org -DataElements  # only the data-element codes
```

After that, `-OrgUnitCode NEO_<Tab>` and `-DataElementCode NEOIPC_<Tab>`
complete from the cache of the cmdlet's own host: its `-Hostname`, typed before
the code, or `NEOIPC_DHIS2_HOST`. With neither they offer nothing, since the
module has no built-in host; the cache the script fills for the production
instance when no host is given serves only the report builders' completion.

## Metadata Translations (gettext PO)

The metadata pipeline keeps DHIS2 object i18n in a translator-facing gettext PO
component (one `po/metadata.pot` template + one `po/metadata.<lang>.po` per
language), separate from the structural per-type CSV directory. Each object's
`translations[]` (`{ property, locale, value }`, where `property` is the DHIS2
ObjectTranslation token — `NAME`, `SHORT_NAME`, `DESCRIPTION`, `FORM_NAME`,
`SUBJECT_TEMPLATE`, …) maps to a PO entry keyed by a stable msgctxt:

```
msgctxt = "<type>/<key>/<TOKEN>"   # key = optionSetCode/optionCode for options; else code; else a stable semantic key for the generated families; else the object UID
msgid   = the English/default base value (e.g. the object's name)
msgstr  = the translated value (empty in the .pot)
```

The msgctxt is code-based where a code exists (so it survives UID regeneration and
never orphans a translation in Weblate). The actions of the ontology/matrix-**generated**
program rules (resistance / field-gating / substance), which carry no code, key on a
**stable semantic key** `<ruleKey>/<TYPE>[/<targetDEcode>]` mirroring the DE code scheme
(`NEOIPC_SURV_END_AB_SUBST_DAYS_VR/SHOWERROR/NEOIPC_SURVEILLANCE_END_AB_DAYS`), derived
from the generator plans and independent of both the UID and the display name — so a
generator reword or slot-add yields a *local* `.pot` diff. Any **other** code-less object
(the action of a hand-authored rule, a validation rule) falls back to the object UID, so
its msgctxt is not regeneration-stable and the
English msgid carries the readable meaning. The two
domain-authored option sets
(`NEOIPC_PATHOGENS`, `NEOIPC_ANTIMICROBIAL_SUBSTANCES`) are excluded — their
translations belong with the option generation from the canonical YAML /
antibiotics CSV.

**Program rules and program rule variables are not translated**
(`$NeoIPCMetadataUntranslatedTypes`). Only administrators see their names and
descriptions, in DHIS2's maintenance app, while the messages of a rule, which the person
entering data sees, are its actions' `content` and are translated. A variable's name must
stay as it is in any case: a rule's expression refers to it in English, but Capture and
Tracker Capture look it up by its `displayName`, the translated name, and do not find it.
A rule that needs the variable's value then has no effect, and one that asks whether the
variable is empty (`!d2:hasValue`) always has: it hides its fields, and Tracker Capture
clears what was entered in them. For the same reason, an action that assigns
a value is left out: its `content` is the name of the variable it writes to. Putting a
catalogue onto a package removes any translation that the package carries of these.

DHIS2 marks `name` translatable on every object, so the surface is large even so, and
much of it is internal labels. Each string gets a Weblate
**priority** (`#, priority:NNN`), and Weblate offers the higher number first: the texts
that state an infection definition (`300`, named in `$NeoIPCMetadataDefinitionTexts`) >
what always stands on the screen, the names of fields, options, sections, and stages
(`200`) > help texts, messages of the rules, and notifications (`150`) > names in lists
and analyses (`100`, the default) > the internal remainder (such as data-element names,
`10`), the bands below the first by `$NeoIPCMetadataTranslationPriorities`. Org units are
not in the catalogue at all: the excluded types (`$NeoIPCMetadataExcludedTypes`) never
reach it. Retune that table as needs change, and name a new field of a definition in the
list. The flag goes in the template and nowhere else: Weblate treats `po/metadata.pot` as
this bilingual component's source translation, reads the flag there, and strips it when
writing each language. It reaches only a language that is added to Weblate afterwards; for
the others the same priorities are set on Weblate
([`docs/weblate-component-configuration.md`](../../../docs/weblate-component-configuration.md)).

**Direction matters, and it is not symmetric.** This module **writes** `po/metadata.pot`
and reads it back nowhere; it **reads** `po/metadata.<lang>.po` and writes them never.
Those language catalogues are Weblate's — Weblate brings each one up to a changed
template through its own msgmerge add-on, and creates the catalogue for a newly added
language from the template — and two writers on one of them conflicts every language of
the catalogue at once. So `Export-NeoIPCMetadataTranslation` has no parameter that could
name a language, and neither does any helper beneath it.

**Source = the assembled package, not the directory.** `Export-NeoIPCMetadataTranslation`
takes either `-Package` (a parsed package) or `-Path` (a raw export). The committed
component must be regenerated from **`New-NeoIPCMetadataPackage`'s output**, because the
`metadata/` directory is *not* a complete translation source on its own: the
ontology/matrix-generated families (the per-slot pathogen / substance data elements and
the messages of their rules) and the antibiotic domain are deliberately absent from it (the
generators and `po/antibiotics.*` own them). The assembler regenerates those families
with their corrected names, so feeding its package is what carries the fixed strings into
the `.pot`; a raw `-Path ./metadata.json` extract would instead capture the *stale deployed*
family names and the deployed antibiotic domain. Either variant serves, since what the
variants add, org units and users, are excluded types, so no hospital, department, or country
name reaches the catalogue. Units are emitted in a **deterministic, locale-independent order** (type-map order,
then object key ordinal, then token order — independent of how the package orders its
objects), so re-running the refresh produces a minimal, reviewable diff.

```powershell
# Canonical refresh of the committed component, from the assembled package (the install base; -Play serves as well).
# The template holds English alone, so the package needs no language.
$pkg = (New-NeoIPCMetadataPackage -MetadataDirectory ./metadata -Language @{} -PassThru).Package
Export-NeoIPCMetadataTranslation -Package $pkg -PoDirectory ./po -Validate   # regenerates po/metadata.pot only

# Quick ad-hoc extract from a raw export (NOT for the committed component — stale family names):
Export-NeoIPCMetadataTranslation -Path ./metadata.json -PoDirectory ./po

# Apply: every language catalogue present under -PoDirectory back onto a package as
# translations[], emitting the importable JSON. Fuzzy and empty entries are skipped, and so
# is one that translates an earlier English than the package's. Which
# languages exist is Weblate's decision, so they are discovered rather than listed; pass
# -Locale to narrow to a subset. Each is written under its catalogue's own name (uk), which
# DHIS2 may be unable to offer; a package build writes the locale it is given (uk_UA).
Import-NeoIPCMetadataTranslation -Path ./metadata.json -PoDirectory ./po -OutputPath ./metadata.translated.json
```

**A package names its languages.** `New-NeoIPCMetadataPackage` does not take every language
that has a catalogue but those that `metadata/package-languages.yml` lists (or `-Language`
names), and for them all three catalogues: `metadata`, `antibiotics`, and `infectious_agents`.
It writes each language under the DHIS2 locale the list gives it, and refuses a locale that no
DHIS2 release up to 2.41 can register: `uk` is one, `uk_UA` is not.

Two things in a package's translations draw a warning, and with `-RequireCompleteTranslation`,
with which CI builds a release, stop the build:

1. A text without a finished translation, which stays English. The finding counts these texts by
   reason (absent, empty, in need of editing, or made for another English text) and names the
   first of each catalogue. What counts are the package's texts, not the templates' entries: a
   text that no template has taken in yet counts too, and an entry that no package shows, such as
   a column heading of the printed antibiotic list, does not. A translation that reads like its
   English, such as a Latin name, is finished.
2. Two options of one option set that show the same name in a language. Tracker Capture finds an
   option by the name it shows and takes the first, so it would store one for the other.

The names of the two generated option sets and of the org units have no catalogue and stay
English.

PO emit, parse and inject are pure PowerShell (Pester-tested), mirroring how
the reports' glossary PO is managed in `scripts/update-glossary-po.py`. `-Validate`
runs `msgfmt -c` (via WSL on Windows) when gettext is available.

## Exported Functions

| Category | Functions |
|----------|-----------|
| Auth | `Resolve-NeoIPCAuth`, `Get-NeoIPCAuthPassword`, `Test-DHIS2PersonalAccessToken` |
| OrgUnits | `Get-NeoIPCDepartments`, `Get-NeoIPCServerKey`, `Read-OrgUnitInfo` |
| Onboarding | `New-NeoIPCHospitalCode`, `Resolve-NeoIPCHospitalCode`, `Get-NeoIPCMapCoordinates`, `Add-NeoIPCPartnerSite`, `Add-NeoIPCMetadataCountry` |
| Tracker | `Read-PatientInfo`, `Read-EnrolmentInfo`, `Read-EventInfo`, `Remove-NeoIPCPatient` |
| Recorded option codes | `Find-NeoIPCUnresolvedOptionValue`, `Update-NeoIPCRecordedOptionCode`, `Remove-NeoIPCUnlistedOption` |
| DataElements | `Get-NeoIPCDataElementCodes` |
| PAT | `Read-DHIS2PersonalAccessToken`, `Remove-DHIS2PersonalAccessToken`, `Clear-DHIS2PersonalAccessTokens` |
| User | `Read-UserInfo`, `Update-NeoIPCUserRoleAssignment` |
| Environment | `Use-ScopedEnvironment` |
| Quarto | `Resolve-NeoIPCReportHostname`, `Invoke-WithNeoIPCAuth`, `Invoke-QuartoRender`, `Invoke-Rscript`, `Build-QmdParamPairs`, `Format-QmdParamValue`, `Write-NeoIPCBuildReport`, `New-NeoIPCBuildStep`, `Complete-NeoIPCBuildStep`, `Get-NeoIPCParameterSnapshot`, `Get-NeoIPCRenderLogLevel`, `Test-NeoIPCRenderAnnouncement`, `Test-NeoIPCRenderWarningHead`, `Test-QuartoInstallation`, `Split-NeoIPCLocale`, `Resolve-NeoIPCLocaleQmd`, `Resolve-NeoIPCLocaleList`, `Get-NeoIPCReportLanguages`, `Resolve-NeoIPCReportFolder`, `Initialize-NeoIPCReportFolder` |
| InfectiousAgents | `Find-NextFreeInfectiousAgentId`, `Add-NeoIPCInfectiousAgentUid`, `Get-NeoIPCInfectiousAgentCodeSet`, `Export-NeoIPCInfectiousAgentCodeSet`, `Build-NeoIPCInfectiousAgentList`, `Build-NeoIPCReportingGroupDefinition` |
| Metadata pipeline | `ConvertFrom-NeoIPCMetadataJson`, `ConvertTo-NeoIPCMetadataJson`, `Compare-NeoIPCMetadata`, `Test-NeoIPCMetadataRoundTrip`, `Merge-NeoIPCMetadataJson`, `Select-NeoIPCMetadataClosure`, `Test-NeoIPCMetadataExpression`, `Update-NeoIPCMetadata`, `New-NeoIPCMetadataPackage`, `Export-NeoIPCMetadataTranslation`, `Import-NeoIPCMetadataTranslation`, `Update-NeoIPCMetadataDirectory` |
| Metadata deployment | `Deploy-NeoIPCMetadata`, `Import-NeoIPCMetadata`, `Test-NeoIPCMetadataImport`, `Test-NeoIPCProgramRuleActionServed` |
| Play data | `New-NeoIPCPlayDataPackage`, `Import-NeoIPCPlayData`, `Export-NeoIPCPlayDataCsv` |
| Metadata generation | `New-NeoIPCPathogenOptionSet`, `New-NeoIPCPathogenDataElement`, `New-NeoIPCPathogenVariable`, `New-NeoIPCPathogenRule`, `New-NeoIPCPathogenFieldGatingVariable`, `New-NeoIPCPathogenFieldGatingRule`, `New-NeoIPCPathogenVirusVariable`, `New-NeoIPCPathogenVirusRule`, `New-NeoIPCSubstanceDataElement`, `New-NeoIPCSubstanceVariable`, `New-NeoIPCSubstanceRule`, `New-NeoIPCAntimicrobialOptionSet`, `New-NeoIPCAntibioticOptionGroup`, `New-NeoIPCAntibioticOptionGroupSet`, `Export-NeoIPCAntibioticTranslation`, `Compare-NeoIPCGeneratedMetadata`, `Update-NeoIPCGeneratedMetadataDirectory` |
| Data dictionary | `Export-NeoIPCDataDictionary` |
| Report editions | `Get-NeoIPCReportPreset`, `Get-NeoIPCReferenceEditionPresetConflict`, `Resolve-NeoIPCReferenceEditionDoi`, `Get-NeoIPCReferenceDatasetDepartmentCount`, `Get-NeoIPCReferenceDatasetEdition`, `Get-NeoIPCComparedReferenceName`, `Test-NeoIPCPathWithin`, `Test-NeoIPCFolderWithin` |
