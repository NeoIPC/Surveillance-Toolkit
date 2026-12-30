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
2. The migration runs **on DHIS2 2.40.12 or a later patch of 2.40**, and the instance stays on that line until step 5 is
   finished, for two reasons. The rewrite of step 5 works on no other line: DHIS2 2.41.10, 2.42.6, 2.43.1, and the later
   releases of their lines refuse it, and the deployment, which they do take, has renamed the codes by then. And the
   deployed metadata fails on the later lines, where the canonical package replaces the rules that fail, so migrating
   first ends the exposure.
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

The audit is NeoIPC-Tools' `Find-NeoIPCUnresolvedOptionValue`, run as a superuser (`$auth` from
`Resolve-NeoIPCAuth`, `$hostname` naming production) with the codes of both lists to count:

```powershell
Find-NeoIPCUnresolvedOptionValue -Auth $auth -Hostname $hostname -CountCode 'J01AA08', 'J01XX01', 'Cefoselis',
  'Micronomicin', 'Doxycilin', 'Metacylin', 'Piperacillin', 'AEN', 'ACI'
```

It returns one record per element and distinct value that resolves to no current option, and one per element and
recorded value equal to a counted code, resolving or not; its summary on the host gives the records holding each
counted code; and it ends with the error `NeoIPCUnresolvedOptionValueFound` when any value resolves to nothing.

It covers the values recorded under the option-set data elements of `NEOIPC_CORE`'s stages and the option-set attributes
of the program. Four kinds of values stay out of it, and out of step 5:

1. those of soft-deleted records, which DHIS2 refuses to update;
2. those of a patient whose every enrolment was deleted;
3. those under an attribute that belongs to no tracked-entity type and no program, which DHIS2 does not return;
4. those under a data element that has left its stage or lost its option set, which step 6.5 checks once more for the
   five options it deletes.

A warning that DHIS2's list of the patients lacks patients of the events read means that a patient without an event may
be missing from the audit as well: find out why before going on.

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

## Step 3 — Close the forms, and apply the recorded corrections

**Close the forms first**: from now until step 6.7, the front proxy answers everyone but the operator with a maintenance
page. Check it from another computer, where neither the sign-in page nor `api/ping` may appear. An announcement alone
does not close them, and the window depends on it twice: an entry made while step 5 writes can be set back unseen, and a
form opened between steps 4 and 5 can erase recorded values (step 5). An import that DHIS2 has accepted goes on behind
the page, so wait until none is running any more.

Once the forms are closed for the window and before anything else in it, take a fresh verified backup of the live
database as [metadata-deployment.md §6](metadata-deployment.md#6-deploying-to-production) item 1 defines it: step 2's
backup predates the rehearsal and the entry that ran until the forms closed, so it is no recovery point for the
window, and every correction below must have its original behind a backup. **Back up DHIS2's home directory with it**: it
holds the files of the installed apps, which step 6.4 deletes with the legacy apps and which no backup of the database
brings back. Then, the rehearsal of step 2 behind it and before the deployment of step 4, correct or remove every value
step 1 recorded a decision for.

A value in a substance slot whose decision is another code of the set, such as `Doxycilin` recorded where the set
carries doxycycline as `J01AA02`, is corrected with the command of step 5, which works before the deployment as well,
since no option of the set carries the old code and one carries the new. It changes every value that holds the old code
in the data elements named, so it is no way to correct some of them:

```powershell
$slots = 1..9 | ForEach-Object { 'NEOIPC_SURVEILLANCE_END_AB_SUBST_{0:d2}' -f $_ }
$map = @{ 'Doxycilin' = 'J01AA02' }
Update-NeoIPCRecordedOptionCode -Auth $auth -Hostname $hostname -CodeMap $map -DataElementCode $slots -WhatIf
Update-NeoIPCRecordedOptionCode -Auth $auth -Hostname $hostname -CodeMap $map -DataElementCode $slots
```

No command removes a value, corrects some of the values that hold a code, or changes a patient's attribute. Each of
these is made by hand in Tracker Capture by a superuser, one record at a time. **Tracker Capture can erase recorded
values as it goes**, in the substance slots of the Surveillance-End form and in the infectious-agent slots of the BSI,
HAP, SSI, and NEC forms:

1. a code that no option of the set carries appears as an empty field;
2. when the form of an event that is not completed opens, the program rules hide every slot after an empty one, and
   Tracker Capture blanks each hidden field that holds a value, and saves that;
3. when an event is reopened or completed, Tracker Capture sends all its values anew, without the one it could not show,
   and DHIS2 deletes that one.

Points 1 and 2, and what point 3 says of reopening, were observed in the substance slots on 2.40.12. That completing
does the same is read in Tracker Capture's source, and the infectious-agent slots have the same rules.

So a value to remove, or to correct by hand, first gets a current code of the set, its interim code, with
`Update-NeoIPCRecordedOptionCode`, before its form is opened and before its event is reopened; `-DataElementCode` names
the data elements that hold the value, the substance slots as above or those of the infectious agents. The audit no
longer finds such a value from then on. So keep the list of these events, with the event, the slot, and the decision,
and tick each off once its form shows the decided state.

**In an infectious-agent slot, the interim code decides what else the form keeps.** The rules hide fields by the agent,
and Tracker Capture blanks those that hold a value as well:

1. the resistances recorded in the slot, unless the form asks for them with that agent;
2. the name typed in for an agent that is not listed, for every code but `0`;
3. in the BSI form, once one of the agents is no common commensal, whether an agent was recovered multiple times
   (`NEOIPC_BSI_PATHOGEN_1_MULTIPLE` to `_3_MULTIPLE`) and the antibiotic treatment (`NEOIPC_BSI_AB_TREATMENT`).

So the interim code is that of an agent of the same kind: a common commensal where the event's other agents are common
commensals, and one with which the form asks for the resistances recorded in the slot. The code that a value gets by
decision hides fields in the same way, so the decision says what becomes of the values in them. This is read in the
rules of the metadata deployed in July 2026 and in Tracker Capture's source, not observed.

**Before any form is opened, read all values of its event** through the API (`api/tracker/events/<UID>`), and compare
them once the correction is made: what Tracker Capture has blanked beyond the decision is entered again. An event that
stops the command (step 5: stored as `VISITED`, or not completed but holding a completion date or user) keeps every
value of the map from being rewritten. Correct it first, in its form, in the same way: with its values read before, and
those that opening the form blanked entered again.

No slot is emptied while a filled one follows it: it is overwritten, with everything that belongs to it, by the last
filled slot, which is emptied afterwards. To replace a value, the new one is picked without emptying the field first.

The form of a completed event, every form of a completed enrolment, and every form of a department whose closing date has
passed is locked:

1. Where the department is closed, take its closing date away, and set it again afterwards.
2. Reopen the enrolment first where it is completed, then the event, and complete both again afterwards, which stores a
   new completion date and user. DHIS2 does not reopen an enrolment while its patient has another active one, as after a
   readmission: complete the active one first, and reopen it when the correction is done.
3. **Tracker Capture refuses to complete an event while a program rule reports an error**, which a correction can bring
   about: a Surveillance-End event whose substance days add up to less than its antibiotic days once a substance is
   removed, or a BSI event whose findings do not meet the definition with the agents that are left. So the decision also
   says what the event's other values are then; without that, the event stays open.

The rehearsal makes the same corrections in the same way, so that their number and duration are known before the window.

Then re-run the audit of step 1, the same `Find-NeoIPCUnresolvedOptionValue` call with the same codes to count. It must
find no unresolved value, and must record the values carrying the codes of list 1 with their counts — entry ran until
the forms closed and those codes stay recordable until the deployment renames them, so the counts may have grown since
step 1, and step 5 rewrites every value that then still carries an old code. A value whose decision is not recorded yet
stops the deployment, to be corrected or removed on a recorded decision like any other.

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
   **`OptionSetMembership` hazards** are expected for two sets, and each line says only that the set gains options
   before existing ones: `NEOIPC_ANTIMICROBIAL_SUBSTANCES`, ordered by name, gains two, Fosfomycin (oral) and
   Minocycline (oral), and `NEOIPC_PATHOGENS` gains the list's new infectious agents, 184 against the metadata deployed
   in July 2026. An option added there moves the later ones down in the list users pick from and changes no recorded
   value. A line that says a set **loses** options, or gives some to another set, is not expected: stop, since the
   values recorded with them would resolve to nothing. **`OrphanDelete` hazards** are expected for 19 program rule
   actions that the package's rules no longer list and that DHIS2 deletes with the write of their rule: 15 of the
   retired HAP aggregate rule (item 1), 2 of `NeoIPC HAP Pathogen 1 - when empty`, 1 of its counterpart for pathogen 2,
   and 1 of `NeoIPC SSI Pathogen 1 - when empty`, by the metadata deployed in July 2026. Any other line of this kind is
   not expected: find out what the action does before going on.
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

**Until the rewrite is finished, nobody opens a Surveillance-End form in Tracker Capture, the operator included.** The
deployment has taken the old codes out of the set, so a slot that holds one appears empty. Opening the form of an event
that is not completed then erases the substance and days of the slot after it, and of further slots with every further
run of the rules; reopening an event that is completed erases the old code itself, also in the last or the only slot
(step 3).

For every value of an event that is not deleted under the substance family — `NEOIPC_SURVEILLANCE_END_AB_SUBST_nn` for
each of the nine substance slots `01` to `09` — still carrying an old code, update it to its new code:

- `J01AA08` → `J01AA08_P` (Minocycline, parenteral);
- `J01XX01` → `J01XX01_P` (Fosfomycin): the recorded fosfomycin values are parenteral, so they move to `J01XX01_P`,
  which keeps their AWaRe category — production's option groups already counted `J01XX01` as Reserve;
- `Cefoselis` → `tmp_002` and `Micronomicin` → `tmp_001`, the codes of substances without a systemic ATC code.

The data fix is NeoIPC-Tools' `Update-NeoIPCRecordedOptionCode`, run as a superuser, first with `-WhatIf`, which
returns the plan of changes after DHIS2 has validated each without writing it, then without, which asks once and
reads every event it writes back:

```powershell
$slots = 1..9 | ForEach-Object { 'NEOIPC_SURVEILLANCE_END_AB_SUBST_{0:d2}' -f $_ }
$map = @{ 'J01AA08' = 'J01AA08_P'; 'J01XX01' = 'J01XX01_P'; 'Cefoselis' = 'tmp_002'; 'Micronomicin' = 'tmp_001' }
Update-NeoIPCRecordedOptionCode -Auth $auth -Hostname $hostname -CodeMap $map -DataElementCode $slots -WhatIf
Update-NeoIPCRecordedOptionCode -Auth $auth -Hostname $hostname -CodeMap $map -DataElementCode $slots
```

It refuses to run while an old code is still a current option code of a slot's option set or a new code is not one
yet, so it cannot run before the metadata write. It is verified on 2.40.12, by a reading of DHIS2's source and by a run
against a local instance with synthetic records, and takes the later patches of the 2.40 line only: DHIS2 2.41.10,
2.42.6, 2.43.1, and the later releases of their lines refuse to update a completed event in a stage that blocks its
entry form after completion (E1326), which every `NEOIPC_CORE` stage does.

DHIS2 validates every change before any write, under `-WhatIf` too, and a refusal of any event stops the call before it
writes. The program rules take no part in this: DHIS2 2.40.12 evaluates none of `NEOIPC_CORE`'s rules in an import, and
its answer does not say so. An event that breaks a rule is therefore rewritten like any other and named nowhere, and
what it breaks stays as it was entered. The write asks DHIS2 to skip the rules as well (`skipRuleEngine`), so that no
rule can change a value.

DHIS2 writes only the changed values. An event that an update would change beyond its values stops the call before any
import request (`POST api/tracker`), so before any validation or write, naming each such event: one stored as
`VISITED`, which DHIS2 would store as `ACTIVE`, and one that is not completed but holds a completion date or user, both
of which DHIS2 would clear.

**An event that stops the call is settled in step 3**, while the old code is still one of the set's and its form shows
every value: the rehearsal's step 5 names these events, and each needs a recorded decision before the window. One that
stops the call only in the window, entered since the rehearsal, cannot be corrected in its form any more. Unless its
cause goes away without opening it, go back to the backup, as the end of this step says.

Directly before each write request the call reads that request's events again and stops, writing nothing of it, when
anything read before has changed; an edit in the moment between that read and the write is still set back, which the
read-back after the write cannot see, so the call runs only while the forms are closed. A stop after a write names how
many values were rewritten and read back, and a later run of the same command reads afresh and rewrites the rest. Before
that run, settle by hand what the stop lists, since a later run reads only events that still hold an old code. Look at
the events through the API (`api/tracker/events/<UID>`), not in their forms:

1. what a read-back found changed beside the codes, with what it was before, and a warning of DHIS2's;
2. the events that could not be read back, each with the codes it was to get: compare the rest of each with the backup of
   step 3;
3. the events that still held their old codes when the request drew no answer of DHIS2's own, since DHIS2 may still be
   writing them: restart DHIS2 (`docker compose restart dhis2-backend`), which ends the import, and run the command with
   `-WhatIf`. An event that it no longer lists was written after all; compare the rest of it with the backup of step 3.

Each rewritten event also sets its patient's (tracked entity's) `lastUpdated` and `lastUpdatedBy` to the run's time and
account, as 2.40.12 does for the patient of every event it updates, and DHIS2's change log of tracker data, which
2.40.12 keeps by default, records each changed value with the run's account.

The rewrite is not optional and cannot be deferred past the window: neoipcr and the reports join recorded codes to
options with an inner join, so a value under an old code drops out of every antibiotic table **without a warning**,
under-counting antibiotic exposure at every level; and the next user who opens such an event erases values with it.
Finish with the anti-join of step 1 (`Find-NeoIPCUnresolvedOptionValue`), at zero unresolved. No report and no reference
dataset is made from the instance between the deployment of step 4 and that audit.

**Going back.** The forms open again only with that audit at zero. When the window ends before it is, restore the backup
of step 3 and open the forms on the state before the migration. No entry is lost by it, since nobody has entered
anything in between. The corrections of step 3 were made after that backup and are undone with the rest, so the new
window, which the migration gets once the cause is settled, makes them again.

A failure in items 1 to 6 of step 6, after the rewrite, is settled first, with the forms still closed. When it is not
settled by the end of the window, the same backup is restored and the forms open on the state before the migration.

What the database's backup alone does not bring back begins with step 6.4. Once it has uninstalled a legacy app, restore
the home directory's backup of step 3 too, since DHIS2 keeps the apps' files there; and once it has stopped the legacy
reporting service, start that service's containers again. From step 6.7 on, a restore discards what has been entered
since the forms opened.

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
   5. Stop the legacy reporting service, which only the uninstalled apps called (at `/reporting`): the three services
      `reporting`, `jasperapp`, and `jasper_db`, with `docker compose stop`, keeping their volumes until its end of
      life in January 2027. The service `neoipc-reporting` renders today's reports and keeps running. A later
      `docker compose up` starts the three again until the stack's compose file drops them, so check after every
      restart of the stack that they stay stopped.
5. **Delete the five options no set lists** — `Doxycilin`, `Metacylin`, `Piperacillin`, `AEN` and `ACI` — outside
   any deployment, since the deployment refuses single options in `-Delete`. The clean re-run of step 3 is the
   precondition: this runs only after step 3 has corrected or removed the last value that carried one of them. Run
   NeoIPC-Tools' `Remove-NeoIPCUnlistedOption` as a superuser, first with `-WhatIf`, then without:

   ```powershell
   Remove-NeoIPCUnlistedOption -Auth $auth -Hostname $hostname -Code 'Doxycilin', 'Metacylin', 'Piperacillin', 'AEN', 'ACI' -WhatIf
   Remove-NeoIPCUnlistedOption -Auth $auth -Hostname $hostname -Code 'Doxycilin', 'Metacylin', 'Piperacillin', 'AEN', 'ACI'
   ```

   Before any delete it refuses, naming each, a code that is the code of no option or of more than one, and an option
   that an option set, an option group, or a program rule action names or whose code a recorded value carries,
   compared ignoring case, so it checks the precondition again; then it asks once, deletes the options one by one,
   and reads each back as gone. It checks every recorded value, also those the audit leaves out for their data element.
   An option it refuses on such a value stays, which does no harm: note why, and run the call with the other codes. The
   call also stops, deleting nothing, when DHIS2's list of the patients has a gap (step 1). If it stops so in every run,
   all five options stay, which holds up nothing after it.
6. **After item 5, read a fresh production export against the released package** in the sense the deployment uses
   to prove its result — the properties and nested fields the type maps describe, under the normalizations of
   [metadata-deployment.md §2.10](metadata-deployment.md#210-what-reads-back-differently), not literal equality —
   and read the still-generated families against what the generators build for the list. Instance-owned state is
   not in the package and is no difference against it: properties the deployment preserved across writes, and the
   objects retained under step 4.2, are confirmed one by one against the dry run, before the forms reopen for entry.
7. **Open the forms again**, once items 1 to 6 are done: take the maintenance page away, and check from another computer
   that a user without administrative rights signs in and opens a form.
8. **Calculate the stored reference datasets again**, directly after item 7. neoipcr sets a department's exposure rates
   and antibiotic use beside those of a reference dataset only where both were calculated from metadata that give every
   antimicrobial substance the same code, AWaRe category, and ATC group. The migration renames four of these codes and
   adds two substances, so a dataset calculated before it no longer matches: by neoipcr's source, both tables of the
   Partner Report then show the department alone, and `get_benchmark_data()` warns (`neoipcr_tables_not_comparable`).
   For every dataset in use, run `scripts/Build-ReferenceReport.ps1` with `-OutputFormats json` and the filters the
   dataset was made with, under the neoipcr version of precondition 1's image, and replace the dataset with the result
   under "Reference data" in the NeoIPC app.

## Step 7 — Later deployments

1. **Delete the retired HAP aggregate rule** once clients have synchronized: the deployment of a later release, whose
   package no longer carries the rule, lists it in `-Delete` (a deployment refuses an entry its package still
   carries), after it reads inert on the instance (an `ActiveRuleDelete` hazard otherwise). That deployment, having
   deleted a rule, carries the deployment doc's cache-clearing check for Tracker Capture.
2. Re-run the stored-code anti-join after it (`Find-NeoIPCUnresolvedOptionValue`, as in step 1), still zero
   unresolved.
3. **Give `NEOIPC_USER_MANAGER` to no one before the instance runs DHIS2 2.41.10.1 or a later 2.41 release**
   (2.42.7.1 or later in the 2.42 line, 2.43.2.1 or later in the 2.43 line): earlier releases let a user manager grant
   roles beyond its own authorities (advisory GHSA-358v-xm7h-p6h3).
