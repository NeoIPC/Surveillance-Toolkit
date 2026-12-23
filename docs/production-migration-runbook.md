# Production Metadata Migration Runbook

The procedure for moving production from its deployed seed metadata to a released canonical package, closing the
gaps the deployment alone cannot close: the superseded objects it must delete, the collected values that hold option
codes the package renames, and the options no set lists. The deployment mechanics — what an import replaces, which
hazards a dry run reports, how a rule is retired in two deployments — are in
[metadata-deployment.md](metadata-deployment.md); this runbook orders them for the one migration production owes.

## Preconditions

The migration deploys the package of the first `metadata-v` release that incorporates **both** the infectious-agent
list at release `0.2.0-alpha` (the reconciled list) **and** the antibiotics on WHO's AWaRe classification of 2025,
**and** that carries the user roles, groups, and sharing of [`metadata/common/README.md`](../metadata/common/README.md).
Every earlier package lacks one of the three; production deploys exactly one package, and it is this one. In order:

1. The NeoIPC-Reporting image whose neoipcr **bundles the list release of the package being deployed** is deployed
   **before the metadata**: neoipcr classifies from the release it bundles, not from what DHIS2 has deployed, so the
   image and the package must carry the same list. Were the metadata to move to the reconciled list while the image
   still bundles the old one, the new recordable infectious-agent codes would read to that neoipcr as different,
   higher taxa — it would misclassify every value entered with one — and its join of recorded codes to taxa is an
   inner join, so it would drop the unknown codes from its detection counts silently. Check it in the deployed image:
   the `infectious_agents` element of `neoipcr_supported_versions()` names the list release the bundled
   classification is built from, and must read `0.2.0-alpha`.
2. The migration runs on a DHIS2 release the deployment is verified on — the releases its behaviour was observed on
   are listed in [metadata-deployment.md](metadata-deployment.md) — and it **precedes any upgrade to a line the
   deployed metadata fails on**. The canonical package replaces the rules that fail there, so migrating first ends
   the exposure.
3. The migration completes **before the data cut-off of the reports that read the recorded antimicrobials**, so
   their antibiotic tables read the canonical codes; such a table drops a recorded value whose code matches no
   option.

## Step 1 — Check the collected codes before anything else

Against the live instance, as the migration's first act, assert that **every distinct value recorded under a data
element or tracked-entity attribute with an option set resolves to a current option of that set** — an anti-join that
fails on any row. Record separately, with counts, the values carrying:

1. the four antibiotic codes the source reconciliation renamed in place: `J01AA08` (Minocycline, now `J01AA08_P`),
   `J01XX01` (Fosfomycin, now `J01XX01_P`), `Cefoselis` (now `tmp_002`) and `Micronomicin` (now `tmp_001`);
2. the five options that no set lists on the instance, which carry their names as codes: `Doxycilin`, `Metacylin`,
   `Piperacillin`, `AEN` and `ACI`.

A value can carry a code of list 1 only if it was entered before the deployment renames its option's code; it
resolves until then, and step 5 rewrites it. A value can carry an option of list 2 only if it was entered while a set
listed the option, which no committed export records, and the anti-join fails on it: **list 2 stops the migration**
until the maintainer has recorded a decision for each such value — to correct it or remove it. Any other unresolved
value stops the migration the same way, under a recorded decision of its own. This audit reads only: the decisions
are recorded, and step 3 applies them in the maintenance window after the backup and rehearsal of step 2, so the
backup still holds the original values and the rehearsal carries the corrections beside the data fix of step 5.
The migration proceeds once every value of list 2 has a recorded decision and the re-run of the audit in step 3 is
clean; the five options are then deleted within the migration, once step 3 has corrected or removed the last value
that carried one of them (step 6.5). The same anti-join runs again after the data fix of step 5 and must return zero
unresolved rows; the audit fails loudly on any row.

## Step 2 — Backup and rehearsal

Follow [metadata-deployment.md §6](metadata-deployment.md#6-deploying-to-production): verified database backup, then
a rehearsal on a restore of that backup, on the same DHIS2 version, with the same package and arguments. The
rehearsal exercises the whole window, including the corrections of step 3, the data fix of step 5, and their
assertions.

## Step 3 — Apply the recorded corrections

Once the forms are closed for the window and before anything else in it, take a fresh verified backup of the live
database as [metadata-deployment.md §6](metadata-deployment.md#6-deploying-to-production) item 1 defines it: step 2's
backup predates the rehearsal and the entry that ran until the forms closed, so it is no recovery point for the
window, and every correction below must have its original behind a backup. Then, the rehearsal of step 2 behind it
and before the deployment of step 4, correct or remove every value step 1 recorded a decision for. Then re-run the
audit of step 1. It must find no unresolved value, and must record the values carrying the codes of list 1 with their
counts — entry ran until the forms closed and those codes stay recordable until the deployment renames them, so the
counts may have grown since step 1, and step 5 rewrites every value that then still carries an old code. A value
whose decision is not recorded yet stops the deployment, to be corrected or removed on a recorded decision like any
other.

## Step 4 — Deploy, with the delete-list

In the maintenance window, the dry run's plan, hazards and live-only objects decide the arguments:

1. **The retired HAP aggregate rule** `NeoIPC HAP - set pathogen attribute variables` **ships inert in the release
   package** — condition `false`, no actions, under the UID of the deployed rule — exactly as
   [metadata-deployment.md §5](metadata-deployment.md#5-retiring-a-rule) requires: Tracker Capture keeps running a
   rule it has cached after the server deletes it, and the inert write moves the program version so clients reload
   it. The dry run's plan therefore lists the rule as **changed**, not among the objects present only on the
   instance. Its deletion is **not** in this deployment; it goes in the later one of step 7, once clients have
   synchronized.
 2. **Other objects present only on the instance** go on `-Delete` per type — those not in a still-generated family,
    and only where the deployment can delete the type: `Deploy-NeoIPCMetadata`'s `-Delete` states the types it
    accepts, and refuses any other before its first write. The deployment lists these objects by type and count, not
    by ownership, so name in `-Delete` only objects confirmed one by one as seed-lineage objects this release
    supersedes: absence from the package is not in itself authority to delete, and an object whose supersession is
    not established stays on the instance. Objects of a refused type are deleted outside the deployment on the same
    confirmation, once nothing refers to them.
3. **`OptionNameChange` hazards** are acknowledged only after each listed option is known to keep its meaning under
   its new name — the comparison is against **the package actually deployed**, code by code, checking that each
   renamed option is the same substance or taxon under its new display name (expect the bracketed concept type, rank
   markers such as "subsp.", spelling, and the nine diagnostic complexes' `[group]` rank where production says
   `[species complex]`), that no option takes a code or name another option of its set holds there, and that the
   package drops no option a production set lists. Also expect the regenerated rules to classify some options
   differently — the BSI form's recognized-pathogen and resistance-category rule actions are regenerated from the
   list — and record, option by option, how a reopened form will read under them.
4. **`OptionCodeChange` hazards** are the four antibiotic codes of step 1; the deployment proceeds knowing step 5's
   data fix follows in the same window, before forms reopen for entry against the renamed options.
5. **The ATC option-group renames and the AWaRe description rewrites carry no hazard line**: the hazard table knows
   renames of *options*, not of option *groups* or group *sets*, so the groups whose names the 2026 ATC/DDD index now
   supplies (`J04AB` "Antibiotics", `P01AB` "Nitroimidazole derivatives") and the three AWaRe groups and the
   `WHO_AWARE` group set with their re-summarized descriptions deploy as ordinary changed writes. Nothing refers to
    them by name — every consumer filters on their codes — and the deployment drops live translations of the changed
    properties, which these strings never had; read the plan's `optionGroups changed` count against the package,
    confirm no other option group on the instance already carries either new name, and read the
    `DroppedTranslations` list against this expectation.
 6. **The list's moving of option `J01CR03` into the `Watch` group likewise carries no hazard line**: the hazard
    table knows renames of *options*, not changes of a group's membership, so the option group that adds
    `J01CR03` to `Watch` deploys as an ordinary changed write. The plan counts option groups by type and names none,
    so verify the membership change by comparing the instance's live `Watch` group with the package's directly,
    beside the live export check of step 6.6; recorded `J01CR03` values reclassify to `Watch` in the antibiotic
    tables from the deployment on.
 7. **The roles, groups, and sharing** deploy by UID: each successor role and each renamed group is written in place,
    its members kept, and the new ones are added. DHIS2 marks the sessions of the members of every role whose
    authorities change as expired, which takes effect at a member's next page request, while an app already open goes
    on with the old authorities until then; the restart after the migration of users (step 6, item 3) ends every
    session. The package gives its objects public metadata read and no more, and
    the rest to the groups `NEOIPC_ACCESS`, `NEOIPC_DATA_CAPTURE`, and `NEOIPC_ADMIN`; the deployment compares the
    sharing grant by grant, so every object that loses a permission is a `SharingGrantRemoval` hazard line. Against
    the earlier package's sharing, each line is one of four losses: (1) public write; (2) the read grant of
    `NEOIPC_ACCESS` (formerly `NEOIPC`) on an object that now grants public read instead (the patient attributes, the
    organisation-unit attributes and groups, and four program indicators); (3) `NEOIPC_TESTERS`' read on `TEST_UNITS`,
    which public read replaces as well; and (4) every grant on the group `NEOIPC_INFECTIOUS_AGENT_CURATORS` and on the
    placeholder validation rule, which only superusers read from then on. Read them, confirm that each is one of the
    four and that no grant of `NEOIPC_DATA_CAPTURE` is among them, compare their count with the rehearsal's, and only
    then pass `-AllowHazard SharingGrantRemoval`. The retired roles and groups appear among
    the objects present only on the instance and stay off `-Delete`, which refuses their types; step 6.3 removes them.
    DHIS2's own Superuser role is not reported there. Run the deployment as a superuser: once the public write is
    narrowed, another account can no longer write the objects it does not own.

## Step 5 — Rewrite the four antibiotic codes in the collected data

Run as a DHIS2 data fix through the tracker API, separate from the metadata deployment, **after** the metadata write
— the deployment creates none of the four options but renames the codes of the existing ones on their deployed UIDs,
so the new codes exist only once that write is done — and before the maintenance window closes.
For every event value under the substance family — `NEOIPC_SURVEILLANCE_END_AB_SUBST_nn` for each of the nine
substance slots `01` to `09` — still carrying an old code, update it to its new code:

- `J01AA08` → `J01AA08_P` (Minocycline, parenteral);
- `J01XX01` → `J01XX01_P` (Fosfomycin): the recorded fosfomycin values are parenteral, so they move to `J01XX01_P`,
  which keeps their AWaRe category — production's option groups already counted `J01XX01` as Reserve;
- `Cefoselis` → `tmp_002` and `Micronomicin` → `tmp_001`, the codes of substances without a systemic ATC code.

The rewrite is not optional and cannot be deferred past the window: neoipcr and the reports join recorded codes to
options with an inner join, so a value under an old code drops out of every antibiotic table **without a warning**,
under-counting antibiotic exposure at every level. Finish with the anti-join of step 1, at zero unresolved.

## Step 6 — Verify and reopen

1. The deployment summary's verification, and the forms in the data-entry app. Then the languages: DHIS2 offers a user
   only the database locales registered on the instance (`GET /api/locales/dbLocales`), so add each locale of the
   released `metadata/package-languages.yml` that is not among them, in the Maintenance app under *Locale*, such as
   Ukrainian with the country Ukraine for `uk_UA`; and with a user on that locale, see that a form is translated.
2. **The deployed HAP definition gains the `NEOIPC_HAP_IT_RATIO` criterion**: the deployed canonical definition is
   ≥4 of 9 criteria, matching the protocol. That is the fix the open bug report on the pneumonia form asks for: close
   that report, and the other data-entry bug reports whose canonical fixes this package carries, each against its own
   deployed state.
3. **Move the users to the current roles** with `Update-NeoIPCUserRoleAssignment -AddReopenToDeleteHolders`, as a
   superuser: run it with `-WhatIf`, read the plan, give the accounts it names the current roles they need, then run
   it. The `-WhatIf` run has DHIS2 validate each role change without writing it: DHIS2 changes a user's roles by
   importing the whole user again, so it refuses the change for a user whose stored record fails its checks (an
   e-mail address or a WhatsApp number it rejects, or an OIDC mapping that another user holds), and the call then
   stops, writing nothing, and names each such user with DHIS2's reasons, listing no plan. Correct each of them by
   hand, in the Users app, and run it with `-WhatIf` again to read the plan; the run validates again before it asks,
   and writes nothing while DHIS2 would refuse any change. A validation that gets no answer, or an answer that is
   not DHIS2's own, stops the call before any write as well, naming the refusals found before it. Validating a
   disabled account's role change ends that account's sessions, as the change itself does, and stores nothing. The
   switch adds `NEOIPC_REOPEN` to every holder of `NEOIPC_DELETE`, since the role `NEOIPC_DELETE` succeeds
   also carried the reopen right; pass it in this run and in every re-run after a stop in the window, and never
   later, when a site may give `NEOIPC_DELETE` alone. The call takes the retired roles from every user, and on DHIS2
   2.40.12 takes `NEOIPC_USER_MANAGER` too (the successor of User Manager, whose holders it inherits), since no 2.40
   release up to 2.40.12 checks the roles a user manager grants. A retired role has no successor: an account that
   holds one loses its rights, keeping only those of its current roles, and one that holds no current role is
   disabled instead, keeping its roles, since DHIS2 refuses to leave a user without a role. The `-WhatIf` plan lists
   each such account, by the roles taken from it or as one to disable; before the run, give each account that still
   needs to work the current roles it needs by hand. Each user's roles change in one update of that user, so DHIS2
   marks the sessions of every user whose roles change, and of every account it disables, as expired; that takes
   effect at the user's next page request, and an app already open goes on with the old roles until then. So once
   the call has finished, restart DHIS2 (`docker compose restart dhis2-backend`): DHIS2 keeps its sessions in
   memory, so the restart ends every session, and every user signs in again with their current roles. The call
   clears the self-registration role where it names a retired role, since DHIS2 keeps that role from being deleted
   and self-registration is off, and deletes the retired roles no user holds any more and the retired groups. A
   retired role that a disabled account still holds stays, and the call warns of it; a later run takes it from such
   an account once the account holds a current role, and deletes it once no account holds it. Its listing is the
   record of who now holds which role.
4. **Retire the contact and NeoDeco attributes and the legacy apps.**
   1. Count the org units holding a value for one of the six attributes the package no longer carries: the contact
      details `OPERATIONAL_CONTACT` and `REPRESENTATIVE`, and the concluded NeoDeco trial's dates
      `NEODECO_BASELINE_START`, `NEODECO_INTERVENTION_START`, `NEODECO_INTERVENTION_END`, and
      `NEODECO_RR_SURVEILLANCE_END`. Keep every value outside DHIS2, the contact details with the site's onboarding
      records and the dates with the trial's, then remove the values and delete the six attributes. The NeoDeco dates
      go only once no analysis of the trial reads them from DHIS2 any more.
   2. Uninstall the NeoIPC Unit Report, the NeoIPC Reference Report, and the NeoIPC NeoDeco Export, and any app
      installed under the key `neoipc-app`, the key of NeoIPC-App before its rename; check that the current NeoIPC-App
      release is installed under the key `NeoIPC`, since the package's roles grant `M_NeoIPC` alone.
   3. Delete the data store namespaces of the uninstalled apps (`referenzdata`, `referenzdataset`, `exportdata`):
      uninstalling an app lifts the protection of its namespace and leaves the entries behind.
   4. Delete the personal access tokens the legacy apps created for their users.
   5. Stop the legacy reporting service, which only the uninstalled apps called (at `/reporting`): its three containers,
      `neoreporting`, `jasperapp`, and `jasper_db`, with `docker compose stop`, keeping their volumes until the
      service's end of life in January 2027. A later `docker compose up` starts them again until the stack's compose
      file drops them, so check after every restart of the stack that they stay stopped.
5. **Delete the five options no set lists** — `Doxycilin`, `Metacylin`, `Piperacillin`, `AEN` and `ACI` — outside
   any deployment, since the deployment refuses single options in `-Delete`. The clean re-run of step 3 is the
   precondition: this runs only after step 3 has corrected or removed the last value that carried one of them.
6. **After item 5, read a fresh production export against the released package** in the sense the deployment uses
   to prove its result — the properties and nested fields the type maps describe, under the normalizations of
   [metadata-deployment.md §2.10](metadata-deployment.md#210-what-reads-back-differently), not literal equality —
   and read the still-generated families against what the generators build for the list. Instance-owned state is
   not in the package and is no difference against it: properties the deployment preserved across writes, and the
   objects retained under step 4.2, are confirmed one by one against the dry run, before the forms reopen for entry.

## Step 7 — Later deployments

1. **Delete the retired HAP aggregate rule** once clients have synchronized: the deployment of a later release, whose
   package no longer carries the rule, lists it in `-Delete` (a deployment refuses an entry its package still
   carries), after it reads inert on the instance (an `ActiveRuleDelete` hazard otherwise). That deployment, having
   deleted a rule, carries the deployment doc's cache-clearing check for Tracker Capture.
2. Re-run the stored-code anti-join after it, still zero unresolved.
3. **Give `NEOIPC_USER_MANAGER` to no one before the instance runs DHIS2 2.41.10.1 or a later 2.41 release**
   (2.42.7.1 or later in the 2.42 line, 2.43.2.1 or later in the 2.43 line): earlier releases let a user manager grant
   roles beyond its own authorities (advisory GHSA-358v-xm7h-p6h3).
