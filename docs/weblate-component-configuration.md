# Weblate component configuration

The `neoipc` project on Hosted Weblate hosts **six** gettext catalogues, plus a TBX terminology store,
which is a different kind of object and is out of scope here. **Five of the six are backed by this
repository and are what this document governs**; the sixth, `neoipc-app`, is the app's own interface
catalogue from a different repository, and it appears here only where it is an exception to something
stated below. Every other count in this file means those five.

| Component | Catalogue | Source template |
|---|---|---|
| `neoipc-reports` | `po/reports.*.po` | `po/reports.pot` |
| `neoipc-core-surveillance-protocol` | `po/documentation.*.po` | `po/documentation.pot` |
| `neoipc-infectious-agents` | `po/infectious_agents.*.po` | `po/infectious_agents.pot` |
| `neoipc-dhis2-metadata` | `po/metadata.*.po` | `po/metadata.pot` |
| `neoipc-glossary` | `po/glossary.*.po` | `po/glossary.pot` |

`neoipc-glossary` carries two deviations the others do not, both deliberate. **`is_glossary: true`**, so
its 41 curated terms are simultaneously translatable *and* the terminology source surfacing in every
other component's sidebar — the reason it is a component rather than terms seeded into the TBX store, one
artifact serving both purposes with no one-way copy to drift. And a component-level
**`variant_regex`** of `_(tc|sc|plural|plural_tc|plural_sc)$`, because this is the only catalogue whose
keys carry casing and number variants of one concept; the regex groups them in the translator's view so
a term and its title-case form are edited together instead of appearing as unrelated strings.

Its keys are an API contract with the R report code (`sR$surveillance_end` and friends), which is why
the template stays repository-owned while the translations are Weblate's: exactly the `.pot`/`.po` seam,
and the reason the catalogue is generated rather than hand-written.

### Creating a component: three settings the creation branch decides for you

`neoipc-glossary` was created through the API on 2026-07-30 — `vcs: git`, `repo`/`push`/`branch` and the
uniform settings below, `push_branch: weblate-glossary`, `filemask: po/glossary.*.po`,
`new_base: po/glossary.pot`, `template:` **empty** (bilingual — see above), `file_format: po`,
`is_glossary: true`, `variant_regex: _(tc|sc|plural|plural_tc|plural_sc)$`, `priority: 60`. Three of the
values that came back were not the values sent, and none of them announced.

**They are not universal, so do not treat them as a checklist.** An earlier revision of this paragraph
said "the next component created here will meet the same three"; the next component — `neoipc-app`, from
a different repository — met **none** of them, and came back exactly as sent. Each of the three has a
specific trigger, which is what to check for: `manage_units` is forced for a **glossary** component,
linking happens when the `repo` URL **matches an existing component**, and the `new_lang` reset travelled
with the linking rather than standing on its own. Read the response back and compare it to what you sent;
that habit generalises, and a list of three remembered symptoms does not.

**`manage_units` is forced to `true`** for a glossary component, whatever the request said — so patch it
back to `false` afterwards and verify. Left `true`, a translator can add or remove terms, and these
msgids are an API contract with the R report code.

**Weblate silently *links* a component whose `repo` matches an existing one.** The request carried a
plain repository URL and no link field; the response carried
`linked_component: …/neoipc-dhis2-metadata/`. A linked component cannot own a push branch — operations
route through the parent — so `push_branch` came back as **`weblate-metadata`**, and glossary
translations would have been pushed onto the metadata catalogue's branch, mixing two catalogues into
whichever drain reached it first. That is the failure the one-component-per-catalogue topology exists to
prevent, arrived at by accident. `PATCH`ing `repo` with the same URL it already showed cleared
`linked_component`; `push_branch` then had to be set again, since the linked component had never really
held it. **Read `linked_component` back after any create**, and do not trust `repo` to tell you: it
displayed the real URL throughout, while the component was linked.

**`new_lang` came back `none`** where `contact` was sent, which would silently drop a translator's
request for a new language instead of mailing it. Patched.

**`repo` must be the repository's *exact* canonical clone URL — casing and `.git` suffix included.** It is
not merely an address to clone from: the incoming webhook is matched against it, so a URL that clones
perfectly can still fail to match. Weblate then falls back to a fuzzy match and raises *"The repository hook
does not match exactly"*, and that fallback is going away: upstream issue
[WeblateOrg/weblate#19855](https://github.com/WeblateOrg/weblate/issues/19855), *"Remove fallback matching
from webhooks"*, targets **2026.9** — *"Drop fallback matching code two releases later, so if #19854 lands
in 2026.7, remove it in 2026.9."* After that an inexact URL means the hook silently stops updating the
component, and translations sit unnoticed until the next scheduled pull. Take the value from the forge
rather than typing it: `gh api repos/<owner>/<repo> --jq .clone_url` returns exactly what the payload
carries, and an unauthenticated `curl https://api.github.com/repos/<owner>/<repo>` gives the same field
where `gh` is not to hand — it is not otherwise a dependency of this repository's tooling. Two ways this went
wrong here on one day, neither visible until Weblate complained: a component created against
`…/NeoIPC/neoipc-app.git` where the repository is canonically `NeoIPC/NeoIPC-App` — GitHub clones
case-insensitively, so nothing looked wrong — and two of the components in this file carrying the URL
**without** its `.git` suffix while their three siblings had it, which is also the uniformity deviation the
table below says should not exist. All six now match; a `PATCH` of `repo` fixes it and does not re-link.

Two method notes, both learned the same way. Read the uniform settings **from a sibling component over
the API** and post those values, rather than transcribing them from this document — uniformity then holds
by construction, and the field names are the API's own. And do **not** send `license` or any of the six
`*_message` fields: storing a value unticks the corresponding `inherit_*` flag and strands the component
on a frozen copy, whereas leaving them unsent inherits the project's — which is where the canonical text
lives. `effective_license` confirms the result (`CC-BY-4.0` here, with `license: ''`).

**Expect one churn commit on its first drain — about 28 changed lines per language, 35 for German.**
Roughly six of those are the header and flags: the retired repository-side merge copied the template's
flags into every catalogue, and `msgmerge --previous --no-wrap` — the arguments Weblate uses, because
this document mandates `po_line_wrap: 65535` — discards **all** of them. That is gettext modelling no
custom flags, not Weblate stripping *source* flags; a `fuzzy` injected alongside survives the same merge
while `ignore-same` does not. The remaining ~22 lines are the three translator-comment blocks re-flowing
and one long entry unwrapping, which follows from the `po_line_wrap` contract meeting catalogues polib
wrote at 78 and would happen against the previous template too.

**The `ignore-same` flags needed action, and got it.** Only a flag in the *template* survives a merge, so
`nec` and `surveillance_sc` — whose suppressions existed in `po/glossary.de.po` alone, kept alive by the
per-language flag-merging code this change deletes — would have been destroyed on the first drain and
been unrestorable, since the ownership gate now rejects a repository-side edit to a catalogue. Both are
source-equals-target, so *Unchanged translation* would then have started firing on them with nothing
recording that the suppression was deliberate. They are now declared in `glossary.yaml`, which puts them
in the template where every language inherits them durably.

Those five are configured **identically except where this document gives a reason.** That rule is the
point of the file: the components were created at different times against different Weblate defaults,
and the resulting drift was invisible until someone compared them by hand. A difference with no reason
recorded here is drift, and should be removed rather than explained after the fact.

For which *quality checks* to switch on rather than how a flag is delivered, see
[`weblate-checks-adoption.md`](weblate-checks-adoption.md), which carries a decision for every built-in
check and fixup measured against these catalogues.

## Where each kind of fact lives

Several settings only make sense against this split, and getting it wrong wastes hours — a source
property was twice looked for in the wrong file and the wrong language.

| Fact | Lives in | Survives a repository reset? |
|---|---|---|
| Translated text, fuzzy state | `po/<catalogue>.<lang>.po` | yes |
| Source string flags, including `priority:N` | `po/<catalogue>.pot` | yes |
| Explanation, labels, screenshots | Weblate's database only | yes (reset does not clear them) |
| Approval state, comments, suggestions, votes | Weblate's database only | not represented in gettext at all |
| Which languages a component has | Weblate's database only | yes, but nothing here can restore or assert it |

**The language set is the one of those with no representation in this repository at all, so it can drift
unseen.** Every component carries the same fourteen target languages: `af`, `de`, `el`, `es`, `et`, `fr`,
`he`, `it`, `lt`, `ne`, `nl`, `sv`, `tr`, and `uk`. The **Add missing languages** add-on
([`weblate.consistency.languages`](https://docs.weblate.org/en/latest/admin/addons.html#addon-weblate-consistency-languages))
keeps the sets together: it is installed for the whole project, it runs daily and whenever a language is added,
and it brings a language of one component to the others. It only ever **adds**, so a language deliberately
withheld from one component is not expressible, and a language that disappears from a component comes back.
Its own stated limit is that components shared *from another project* are outside its reach; none of NeoIPC's
are.

**A priority reaches a translator by one of two routes, and only one of them serves every language.**
`priority:N` says how early Weblate offers a string: the higher number comes first, and 100 is the default.
What counts is the *target* unit's `priority` field, which Weblate derives from the flags of the source string:

| Route | Which languages it reaches |
|---|---|
| Source unit's **file** flags, i.e. what the `.pot` carries | **only a language that is added after the flag is there** |
| Source unit's **`extra_flags`** (web interface, API, `wlc edit-unit --extra-flags`) | **every language**, and it outweighs the file's flag |
| Target unit's `extra_flags` | a priority there is not used: a string's rank is the same in every language |

Measured on `neoipc-dhis2-metadata`, whose template carries a priority for most of its strings: Swedish, added
when the flags had long been there, has the template's 10, 150, and 200 on its strings, while German, which is
older than the flags, has 100 on the same strings. An extra flag on the source string gives both the new value.
So the template is the place where an order is written down and reviewed, and extra flags carry it to the
languages that exist already. The extra flags live in Weblate's database: they are invisible in git, and a
component created anew does not have them, but then every one of its languages is added after the template's flags.

Three traps when checking whether a flag is in effect. Read the **target's** `priority` field, or the order that
the translate view offers, **not** the target's `flags` or `extra_flags`, which stay empty even where a priority
orders the queue. The `.po` files carry no such flag either way, since Weblate strips source flags when it writes
a language. And `read-only` on a source unit is Weblate's own marker, which its flag panel merges with the file's
flags, and nothing to look for in the `.pot`.

Why the `.pot` is the right home for source metadata: for a bilingual gettext component
Weblate treats it as the **source translation** (`is_source: true`, `filename: po/<catalogue>.pot`), so
source-string flags are read from there onto the source units — and Weblate deliberately **strips them
when writing each `.po`**, because a source property has no business being duplicated per language. Write
such flags into the `.pot` only; a generator that also writes them into every `.po` produces thousands of
lines of churn that Weblate removes again on the next write.

## Settings that must not diverge

These are uniform across all six bilingual components. Changing one on a single component is drift unless a
reason is added below.

| Setting | Value | Why it is load-bearing |
|---|---|---|
| `vcs` | `git` | Weblate pushes a branch and never calls the forge API; pull requests are opened by this repository's own tooling, so Weblate's credentials need push rights and nothing else |
| `merge_style` | `rebase` | Keeps Weblate's history linear, which with the Squash add-on is what leaves the single commit a squash merge needs to stay patch-identical. Merging upstream instead would put merge commits into every translation pull request |
| `push_on_commit` | `false` | **Load-bearing.** The Squash add-on rewrites the un-merged commit range after each commit cycle, so a branch tip that was already pushed is orphaned and the next push is rejected as non-fast-forward. With `auto_lock_error` on, that rejection locks the component against translators. Pushing once per drain, immediately before opening the pull request, avoids the window entirely |
| `auto_lock_error` | `true` | Fail-closed. A component that cannot push accumulates work that cannot reach git; locking makes that visible instead of letting it pile up silently. It clears itself once a push succeeds |
| `commit_pending_age` | `24` | A safety net only. The drain commits explicitly rather than waiting for it |
| `file_format_params.dos_eol` | `false` | The repository is LF-only. Weblate is one of the writers of these files, so this is the same contract as pinning newlines in every other tool that touches them |
| `file_format_params.po_line_wrap` | `65535` | Must match the repository side. All four po4a configs — `reports`, `documentation`, `infectious_agents` and `scripts/po4a.cfg` — pass `--wrap-po newlines`; the last of those passed `--wrap-po no` until the catalogue headers were unified, so a `no` found in older text is stale rather than a different behaviour. `metadata` has no po4a config at all — it is written by `Write-NeoIPCMetadataPoText`, which emits one line per field and never wraps; and `glossary` is written by `update-glossary-po.py`, which pins polib's `wrapwidth` to 65535 because polib's default of 78 had made it the only wrapped template here (longest line 91, against 1830 in the po4a-generated ones). All five therefore expect an unwrapped file — **five components**, per this document's convention, not five writers: `scripts/po4a.cfg` is a *writer* but backs no component, because `scripts/po/*.po` is repository-owned and not on Weblate. The instruction-file guardrail counts the same things as **six writers**; the two numerals are correct and mean different things, three lines apart in subject matter, so check which is meant before reconciling them. A mismatch means each writer re-flows what the other wrote: one component sitting at the xgettext default of 77 produced an 18,000-line diff of pure re-wrapping |
| `file_format_params.po_keep_previous` | `true` | Keeps `#| msgid` so translators can see what a changed source string used to say |
| `file_format_params.po_remove_obsolete` | `false` | Obsolete entries are cheap and let a reverted source change recover its translation |
| `file_format_params.po_no_location` | `false` | Keep `#:` source references wherever line numbers *might* be real — stripping them is lossy and hard to reverse. Measured. The protocol documentation is fully informative (10 files, lines 1–1032). Reports is mixed: of 67 `.Rmd` files referenced, **45 carry real line numbers and 22 carry only `:1`**, as do all 10 YAML/YML files (six string-resource files and four `_quarto-en.yml` configs) — so roughly a quarter of its references are informative and the rest are dead weight. The infectious-agent list is 99.4 % `:1` but still carries 23 real AsciiDoc references. The metadata catalogue emits no location comments at all, so the setting is moot there. Since the repository-browser URL is configured, these become clickable links to the surrounding context |
| `enable_suggestions` | `true` | The editorial model is peers advise, editor decides; suggestions are how peers advise |
| `suggestion_voting` / `suggestion_autoaccept` | `false` / `0` | Voting needs at least two active contributors in a language before it reads as anything but a second obstacle |
| `manage_units` | `false` | Source strings come from this repository. Translators must not add or remove them |
| `license` | `CC-BY-4.0`, **inherited** | Set at project level; `effective_license` reads `CC-BY-4.0` on all five, which is what every catalogue's own PO header declares. **Do not put this field in a component-creation payload:** supplying it there unticks `inherit_license`, freezing a copy of what should follow the project — the same trap as [Message templates](#message-templates). Measured 2026-07-30, the state is not uniform and does not need to be: `neoipc-glossary`, created without the field, holds `license: ''`; the four older components hold a stored `CC-BY-4.0` **with `inherit_license` still true**, so that value is inert and they are *not* frozen — worth knowing before "correcting" them, since a stored value alone is not the defect. The `neoipc-app` component (other repository, out of scope above) is the one deliberate divergence: it stores `MIT` with `inherit_license` false, because its catalogues are licensed with the code rather than with the surveillance content. **The PO headers agree with this field today, and two of them once did not:** `reports` declared MIT and `infectious_agents` declared CC BY-NC-ND 4.0. The headers were the wrong side of that disagreement — a NoDerivatives term cannot govern a translation catalogue, since a translation is the paradigm derivative work — and they were corrected. Keep them in step: the header and this field are two statements of one fact, and a reader who finds only one of them must not be misled |
| `report_source_bugs` | `NeoIPC-Support@charite.de` | Gives translators a route for source-string problems that is not a pull request comment |
| `language_regex` | `^[^.]+$` | The filemask contains dots, so the language code must not swallow them |
| `new_lang` | `contact` | Anyone signed in could otherwise create a new language file, and for the infectious-agent list that is over four thousand empty strings. Requesting contact keeps the door open while putting an administrator in the loop |
| `secondary_language` | German | Shows translators a second reference rendering beside English, in the one language the maintainer can personally vet |
| `file_format_params.po_set_last_translator` | `false` | Would write a contributor's e-mail address into the `Last-Translator` header. The contributor list maintained by the *Contributors in comment* add-on already records authorship, and the most recent single contributor is not interesting on its own |
| `agreement` (project level) | set | **Carries a promise this repository has to keep** — see [What the agreement commits us to](#what-the-agreement-commits-us-to). Contribution is gated on an explicit, recorded acceptance: the CC BY 4.0 licence, a right-to-contribute statement, and — because the add-ons publish it — plain notice that the contributor's name and e-mail address enter the public git history through the PO header contributor list and `Co-authored-by:` commit trailers. Informed consent rather than suppression; see [Message templates](#message-templates) for where those addresses land |

## Every remaining difference, and why

Five settings differ: four deliberate, one inert. Everything else is uniform. The four deliberate ones are
`allow_translation_propagation` and the component `priority` below, and the glossary's `is_glossary` and
`variant_regex`, both explained where the component is introduced at the top of this file.

### Deliberate

**`allow_translation_propagation` — off for the reports and for the app, on for the other components.** Weblate
copies a translation, whenever it changes, into every string of the project's other components that has the same
English text and the same context in the same language and whose component has this setting on (`UnitQuerySet.same()` in
`weblate/trans/models/unit.py`, read 2027-01-01). It decides what a component *receives*, not what it gives away. The
reports, the protocol, and the infectious-agent list have no contexts, and the app hardly any, so a word that means two
things there ends with one translation: *Rate* and *Any* are labels of a table in a report and choices of a form in the
app, and an upload to one of the two overwrote the other, finished translations included. So the two components that hold
such labels receive nothing. The setting works from the next change on and copies nothing for strings that stand already.
After an upload, compare the other components as well.

Every string of the DHIS2 metadata and of the glossary has a context, so nothing is copied between them and the other
components. The protocol and the metadata share clinical definitions, which the form repeats as help texts and which
have to read alike. Weblate does not keep them alike: compare the two catalogues after a change to either.

**`priority` — 60 glossary, 80 reports, 100 documentation, 120 metadata, 140 infectious-agents.**
Component priority is meant to order the translation queue across the whole project.

**The field cannot be raised, only the others lowered.** `priority` is a five-value *choice* field —
60 "Very high", 80, 100, 120, 140 "Very low", lower being offered earlier — so 60 is the ceiling and
there is no way to lift one component above another already sitting there. Giving the glossary the top
slot alone therefore meant demoting the other four by one step each, which is what the values above are.
That exhausts the scale exactly, so the next component added here cannot be slotted between two existing
ones; it can only join one of them.

**The glossary alone at the top.** It is 41 terms, so it is cheap to finish, and its renderings are
reused across every other catalogue — it feeds both the controlled vocabulary the reports render and the
terminology sidebar every other component sees. Settling it first makes every later decision cheaper and
more consistent, and settling it *late* means terminology decisions arrive after the strings that needed
them. It previously shared 60 with reports; a tie is not what "first" means, which is why the cascade
was applied.

**Then the reports.** They are essentially what generates the impact of the whole NeoIPC Surveillance
project, and they have the greatest audience reach.

> **Unverified: that any of this orders anything.** The field accepts the values and reads them back, and
> its own help text says *"Components with higher priority are offered first to translators"* — but that
> is the claim, not evidence for it. The only
> observable is the rendered project page, and that is a **human** interface: Hosted Weblate deliberately
> keeps automated clients out of its HTML, and the API — which is the machine interface, and is where every
> other finding in this document came from — returns components in creation order, so it cannot show the
> effect. Confirming this is therefore a person opening the project page and reading the order off it.
> Until someone has, treat the ordering as intended rather than established.

**Then the protocol documentation.** The surveillance protocol and the definitions are the heart of
the work and the reference for everyone working within the project.

**Then the DHIS2 metadata**, which is required for data entry and maintenance only. Strings displayed
during data entry and in reporting clearly matter more than the metadata names and descriptions, which
are invisible to anyone who is not an administrator.

**Then the infectious-agent list**, which is mostly untranslatable taxonomy in any case.

Note the scale runs opposite to the `priority:N` *string* flag: here a **lower number means higher
priority**, which is why the catalogue that matters most carries 60 rather than 120. Two fields named
"priority", pointing in opposite directions, is a genuine trap — confirm against the wording in the
component settings UI, which labels the values ("Very high" … "Very low") rather than showing numbers.

### Priority within a component

Component priority orders the catalogues; what comes first *inside* one needs a priority on each string. The
principle is the same in all of them: **a text that states an infection definition comes first**, since a wrong
translation there changes which infections are recorded, then what a user sees, and last what only
administrators see or what stays the same in every language. The two routes, and why both are used, are
above under *Where each kind of fact lives*.

| Catalogue | 300 | 200 | 150 | 100 | 10 |
|---|---|---|---|---|---|
| **metadata** | texts that state a definition: criteria, their help texts, and the messages that go with them | what always stands on the screen: names of fields, options, sections, stages, attributes, and the program, labels of dates | help texts, descriptions, messages of the rules, notifications | names in lists and analyses | internal names |
| **documentation** | the infection definitions, who is included, and what makes an infection device-associated or a secondary bloodstream infection | the data dictionary on infections and surgical procedures | — | everything else | — |
| **infectious agents** | ranks and basic options (*Species*, *Unknown*) | every other text that a language translates: groups and their definitions, common names, labels, licence lines | — | the scientific names | — |

**Metadata** writes its order into the template: `$NeoIPCMetadataTranslationPriorities` and
`$NeoIPCMetadataDefinitionTexts` in `scripts/modules/NeoIPC-Tools/Private/`. po4a writes the templates of the
other catalogues and can carry no flag, so their order stands in Weblate's extra flags alone and is recorded
here. In all three, extra flags carry the order to the languages.

**Reports** have no order of their own yet; their strings are offered as they stand in the template. The
intended one: the Partner Report, the Patient-Data Report and the Partner Certificate rank
highest: they are meant to reach non-academic team members, patients and the general public, who have
no English fallback. The Validation Report is for people entering data — important, but most of them
**currently** have to get along with an untranslated DHIS2 user interface and, for now, untranslated
metadata in any case. The Reference Report probably has the greatest reach of all, but most of its
audience can read it in English.

That "currently" is load-bearing rather than hedging: the metadata catalogue exists to remove exactly
that condition, so this particular justification expires as that catalogue fills. Revisit the
Validation Report's standing then — do not read it as a permanent property of its audience.

### Inert

**`edit_template` — `false` on metadata, `true` elsewhere. Inert; the difference does not matter.**
The setting governs whether users may edit the *monolingual base file*, which is the `template` field
— and `template` is empty on all six bilingual components, because they are bilingual. There is nothing for it
to act on, whatever its value.

Worth recording because the opposite conclusion is easy to reach: the source translation *is* backed
by a repository-owned file (`po/<catalogue>.pot`), so it looks as though enabling this could make
Weblate a second writer of the `.pot` and reintroduce the hazard that declining Weblate's "Update POT
file (xgettext)" add-on exists to prevent. It cannot, because `edit_template` governs `template`, not
`new_base`. Two different fields, and only the empty one is in scope.

## What the agreement commits us to

The contributor agreement is stored on Weblate, but one clause is an obligation on **this
repository**, so it is recorded here where the code that must honour it lives.

Translators are told they may opt out of being named in the acknowledgements of published NeoIPC
reports, by writing to the support address. This repository asks for more: **a document names nobody
who has not agreed to it.** The names stand in [`translators.yaml`](../translators.yaml), by product and
language, the maintainer puts each one in by hand once its bearer has agreed, and the head of the file says
what they are told before. The reports print the names from there, and every further product that names
people takes them from there as well.

**Never gather names from the catalogues or from Weblate instead**, neither from the contributor list in a
PO header nor from `Co-authored-by:` trailers or Weblate's own credits:

- They hold people who were told that they can decline, and not that they have agreed.
- They credit an account and not an act. The machine translations of every language were uploaded under the
  maintainer's account, which therefore stands in every catalogue, while a correction that reached the
  maintainer another way stands under no name but theirs.

Nobody who declines is listed anywhere, since nobody comes in without having agreed.

What the agreement says of the limits holds for a name in `translators.yaml` too: taking it out does not
take it out of this repository's history, nor out of a document that is printed or passed on, and neither
does it remove a contributor's name or address from the PO header contributor list or from
`Co-authored-by:` commit trailers, which are permanent once merged. Do not let anyone promise more.

## Message templates

`commit_message`, `add_message`, `delete_message`, `merge_message`, `addon_message` and
`pull_message` were each stored separately per component — metadata in a conventional-commit style
(`chore(l10n): …`), the other three then-existing components as near-copies of an older Weblate default.
All six are now identical everywhere and inherited from the project, which is also what a newly created
component gets by default, so a fifth one needs nothing done to it here.

Unifying them mattered for more than tidiness: **the stored value is what takes effect the moment
anyone unticks "inherit from project"**, so divergent copies are a latent surprise rather than dead
weight. Three traps came out of doing it, all worth knowing before touching these fields again.

**Writing a stored value silently unticks inheritance.** Setting an explicit template turns the
corresponding `inherit_*` flag off, because that is exactly what the checkbox means. Normalising the
values therefore *creates* drift in the inherit flags unless they are re-ticked afterwards.

**A stored template cannot be blanked.** The API rejects an empty value with
`{"code":"blank","detail":"This field may not be blank."}`, so a component can never fall back to
having no stored copy at all; it can only hold the same text as everyone else.

**Two of them carried CRLF, and it did not reach git.** The project-level `commit_message` and
`addon_message` held literal `\r\n`; they are now LF. Weblate evidently normalises newlines when it
creates the commit, because **no commit message in this repository contains a carriage return** —
checked byte-accurately across every commit reachable from every ref. Normalising the templates was
therefore tidiness rather than a fix, and is recorded here so nobody re-derives the alarming version:
a first attempt to measure this counted 23 carriage returns in a commit, which was an artefact of
PowerShell's `Out-String` joining lines with `\r\n`, not a property of the commit. Measure git objects
with `git cat-file`, never through a shell string conversion.

### One commit per drain, a fixed subject, and trailers as the record

The *Squash* add-on runs with `squash: all`, so each drain produces **exactly one commit**, spanning
every language and contributor — within one component, since the add-on's scope is per component. That
single commit is what makes the pull request safe to squash-merge, so the setting is load-bearing
rather than cosmetic.

Nothing in that commit summarises what changed, and nothing is meant to. The subject is the static
`commit_message` set below, identical on every drain of every component, and the body carries only what
`append_trailers` adds — `Co-authored-by:` plus one `Translate-URL:` per language. So the **file list is
what says which catalogues moved** and the trailers say who moved them. Do not read the subject as a
summary; there is none to read.

Those trailers are the record of who translated what, since squashing everything into one commit means
the author field can no longer name them. They also include Weblate's own service account, which the
add-on cannot be told to omit — so the squash message is where it gets removed. See
`po/non-human-identities.yaml`.

The add-on's `commit_message` is therefore set to the static text
`Translations update from Weblate`.

**It was first set to `Translations update from Weblate ({{ component_name }})`, and that did not
work.** The markup documentation lists add-on *messages* among the templated fields, which reads as
though the component name would interpolate — but the Squash add-on's own `commit_message` key is not
one of them. Four commits landed on the `weblate-reports` branch carrying the literal braces in their
subject. They never reached `main`: the placeholder was replaced with static text and a *Reset and
reapply* re-derived the branch, which is exactly the containment the check below was written for.
Do not restore the templated form on the strength of the documentation; it has been tried.

One deliberate trade remains, and it was made knowingly: the field is used *"instead of the combined
commit messages from the squashed commits"*, so the per-language `Currently translated at …%` lines
are lost. The `Translate-URL:` trailers still name every language touched, and those percentages are a
point-in-time snapshot that is stale the moment it is written.

**The general lesson is worth more than the setting.** Any templated value here is a claim about
Weblate's behaviour that the documentation may not actually support for the specific field being set.
Squashed commits land on a `weblate-<catalogue>` branch and are visible in the pull request before
they reach `main`, so read the rendered subject there rather than assuming it interpolated.

The stored copies were also fossils in their own right: one still referenced
`component_linked_childs`, a Weblate template variable since renamed to `component_linked_children`.
Dormant, but further evidence that the components were built at different times against different
defaults.
