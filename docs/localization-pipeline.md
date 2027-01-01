# The localization pipeline

How translatable text gets out of this repository, into Weblate, and back again — and the handful of
properties that make the round trip safe. Everything here was learned by breaking it, so each rule is
stated with the failure it prevents rather than as a preference.

Companion documents: [`weblate-component-configuration.md`](weblate-component-configuration.md) holds the
canonical per-component settings and a reason for every deviation;
[`weblate-checks-adoption.md`](weblate-checks-adoption.md) holds the per-catalogue decision on quality
checks. This document is about the *process*: who writes what, and how a round trip is performed without
losing translations or wedging a component.

## Ownership: one writer per file

The repository owns the `.pot` templates. Weblate owns the `.po` translations and is their **only**
writer.

| Catalogue | Owner |
|---|---|
| `po/reports.*.po` | Weblate |
| `po/documentation.*.po` | Weblate |
| `po/infectious_agents.*.po` | Weblate |
| `po/metadata.*.po` | Weblate |
| `po/glossary.*.po` | Weblate |
| `po/antibiotics.*.po` | repository — its licence bars it from Hosted Weblate's free plan |
| `scripts/po/*.po` | repository — its mechanism is unsuitable for community translation |

Two writers on one `.po` is not a merge inconvenience; it conflicts **every language of a catalogue at
once**, because both sides rewrite adjacent header lines inside a single hunk git cannot auto-merge. That
is why `Invoke-Localization.ps1 -Update` restores every Weblate-owned catalogue from `HEAD` after po4a
runs, and refuses to start when one is already dirty.

The same rule governs the header contract: a field the repository cannot keep true is left out of the
files it writes, and a field Weblate refreshes is left alone in the files Weblate writes. See
`POT-Creation-Date` in `scripts/modules/NeoIPC-Tools/Private/PoHeader.ps1` for the worked case.

## A drain, and why it is not a batch operation

A **drain** moves translations from Weblate into `main`: commit → push to `weblate-<catalogue>` → open a
pull request → **squash**-merge it → delete the branch.

The critical property is that a pushed `weblate-<catalogue>` branch is **perishable**. Two independent
events invalidate it, and after either one the branch carries a commit Weblate no longer holds:

1. **Anything committed in that component.** The Squash add-on regroups the entire un-merged range on
   every commit cycle, so the earlier commits are rewritten rather than appended to. In practice this
   means roughly *any translated string* — a translator saving work invalidates a branch pushed minutes
   earlier.
2. **Any movement of `main` at all.** Weblate pulls and rebases its pending commits onto the new tip,
   minting new identities. The component need not be involved: a pull request touching no catalogue
   whatsoever invalidates every open `weblate-*` branch in the project.

Trigger 2 is the one with teeth, because it makes drains **strictly serial**. Merging one drain moves
`main`, which invalidates the other three. Four branches pushed together cannot be merged together, and
attempting it merges commits Weblate no longer holds — after which Weblate cannot prove `main` already
contains its work, replays it, and conflicts across every component simultaneously.

So: **push a Weblate branch only when you intend to merge it promptly**, and handle one component per
merge cycle.

### The procedure

Lock the component being drained, and only that one. Locking removes trigger 1 for it; nothing removes
trigger 2, which is why the verification sits immediately before the merge rather than in a batch
beforehand. The others need no lock, because none of them can supersede this branch: every component is
standalone and so holds its own checkout, and each push branch carries its own catalogue's files alone —
so nothing committed elsewhere is in this branch or in this component's export. Locking them as well
would freeze every translator in the project for the length of somebody else's drain.

```text
for each component, one at a time:
    lock it                     # removes trigger 1; the unlock must be guaranteed, including on abort
    force-update weblate-<catalogue> to Weblate's current tip
    wait for checks to settle
    wait for the approval                           <- under the lock, not between two invocations
    re-verify: branch tip == Weblate's tip          <- immediately before merging, not earlier
    squash-merge                                    <- refusing a branch that carries more than one commit
    confirm the head branch is gone
    let Weblate pull the new main and settle
    unlock it
```

`scripts/sync-weblate.py` implements exactly that loop; `drain <component>` is one invocation and does
the whole cycle, and `status` reports where every component stands without touching anything. It covers
**every git-backed component in the Weblate project**, not only this repository's — which repository
backs each one is read from Weblate per component, so a catalogue living in another repository (the app's
`i18n/*.po`) is drained the same way and by the same command. The filter is on that backing, so the one
component it does not list is the Weblate-local terminology store, which has no repository behind it and
nothing to drain; asking it to act on that one answers `unknown component`, which reads as a typo. The account it runs as needs push rights on whichever
repository that is. Run the
drain as the **automation account** rather than as yourself: a repository that requires an approving
review will not let an account approve a pull request it opened, so a drain run as the maintainer can
only be merged by overriding branch protection, while one opened by the automation account is approved
normally. The tool prints which identity it is acting as before it writes anything.

One consequence of that account has to be handled by hand: it holds no Copilot entitlement, so a review
request is accepted and then silently dropped. The tool detects that and says so instead of claiming it
asked — when it does, request the review yourself.

Weblate's own tip is readable without fetching objects, which matters because fetching its export into a
clone that holds the superseded commits fails object negotiation:

```sh
git ls-remote https://hosted.weblate.org/git/neoipc/<component>/ refs/heads/main
```

Locking is a deliberate step here, not merely something that happens to a component on error. The unlock
must be structural rather than remembered: a component left locked is invisible to the maintainer and
silently blocks every translator, which is how a lock outlived its incident once already.

**The approval is waited for under that lock, in the same run that merges, and there is no way to split
it.** A pull request the drain opened itself needs someone else's approval, and splitting that across two
invocations — approve after the first, merge in a second — puts a person's attention span inside the
window the lock exists to close. Anything committed in that gap re-squashes the range, so the merging run finds the branch
superseded and recreates it — which deletes the head branch, closes the approved pull request, and
spends the approval on something that no longer exists. The operator learns this from the forge refusing
the merge for want of a review, which describes the symptom and not the cause. So the merging run holds
the lock and waits, and when it does have to replace an approved-but-superseded request it says so
rather than discovering it later.

## Verifying a drain

A drain must never lose a translation, and **line counts cannot show that** — Weblate re-wraps and
re-orders freely, so a diff of tens of thousands of lines routinely contains no semantic change at all.
One drain here was a net deletion of ~1,700 lines per file and changed nothing but line wrapping.

Compare entries, not lines. "Was translated before, is not now" is **not** by itself a regression: when a
source string changes, its unit ceases to exist and a new one replaces it. Three outcomes, and only two
of them are defects:

| Outcome | Meaning | Verdict |
|---|---|---|
| **gone** | the msgid is absent from the new catalogue | source string changed — expected |
| **demoted** | the msgid is still present but now needs editing | needs an explanation |
| **emptied** | the msgid is still present but its translation is empty | a real loss |

Reporting *gone* as loss is a live trap: one drain here showed 159 apparent "losses" in German and
Spanish, every one of them a msgid retired by a source-string change in the same release, with zero
demoted and zero emptied.

When reading a catalogue programmatically, exclude obsolete (`#~`) entries. `polib` iterates them, and
counting them produces defects that cannot ship — an audit here reported a live defect that turned out to
be an obsolete entry.

## Recovering a diverged component

If a component ends up unable to rebase — a stale branch was merged, a branch was force-pushed, a race
was lost — the remedy is Weblate's **Reset and reapply** (`reset-keep`). It is non-destructive: it
re-derives the checkout from `main` and re-applies pending translations on top. Nothing is lost, because
whatever was merged is already on `main` and what Weblate discards is a redundant copy of it.

Never hand-edit a catalogue to resolve this, and never reach for a plain `reset`, which is destructive.
The cost of a lost race is a locked component plus one reset — a nuisance, not damage.

## Merging: squash, and check the message

Pull requests raised from a `weblate-<catalogue>` branch are squashed like every other pull request
here. **Refuse one whose branch carries more than one commit.**

One commit is what makes a squash safe. Squashing it reproduces its patch exactly, so Weblate still
recognizes its own work as merged and drops it on the next rebase. Several commits fuse into a patch
matching none of them, and Weblate replays work it can no longer prove had landed — conflicting across
every component, not just the one merged. That is what squash-merging three translation pull requests
did on 2026-07-27, and it is why the count is checked rather than assumed: the Squash add-on collapses
each push to one commit, but that is a setting, not a law.

**Read the pre-filled message before confirming.** On a single-commit branch it is that commit's own
message, so it needs no rewriting — but `append_trailers` credits Weblate's own service account as a
co-author, and the squash is the only point at which that trailer can be dropped. A tool is not a
contributor. Which identities those are is recorded in `po/non-human-identities.yaml`, matched on
address rather than display name, because one address appears there under several names.

**Delete the head branch on merge.** A squash merge rewrites SHAs, so the pushed tip stops being an
ancestor of `main`, Weblate's next push is rejected as non-fast-forward, and with *Lock on error* enabled
that rejection locks the component against translators.

## Uploading a catalogue

Two things reach Weblate as a file: a mechanical correction that no translator should have to make by hand,
such as an identifier embedded in translated text that a source change renamed, and the machine drafts of a
language that has no translators yet. Upload them to Weblate rather than committing them; committing is what
the ownership rule forbids, and Weblate would overwrite it regardless.

Choose the method by what is being asserted:

- **`--method translate`** marks the entries translated, so every output renders them. Two uses are right:
  1. a prior human decision being carried across a mechanical change, with nothing new about the wording;
  2. a machine draft made against recorded sources, for a language whose outputs say on their face that
     they are unofficial machine translations.
- **`--method fuzzy`** updates the text and leaves the entry needing review, so no output renders it. Use it
  wherever the correction is mechanical but the language has not been reviewed, and nothing its outputs print
  says so — for example correcting a catalogue in a language nobody available can vouch for. It changes
  nothing about the review state, so it asserts nothing.
- **`--method approve`** is never right for a file. An approval records that a person has read the string.

Then choose what happens to what is already there:

- **`--conflicts ignore`** keeps every translated and every approved entry. It does **not** keep an entry that
  needs editing: that one is replaced. Download the catalogue first where such drafts may be worth keeping.
- **`--conflicts replace-translated`** replaces translated entries but not approved ones. Prefer it to a
  blanket overwrite.

**`wlc` exits silently on success and on having matched nothing.** A zero exit is not evidence the upload
landed. Verify by downloading the catalogue back and comparing entries, and by reading the per-language
statistics before and after — the counts should move by exactly the number of entries sent.

An upload matches an entry on its `msgctxt` and `msgid`, and failing that on the `msgid` alone. So an entry
whose source string has since changed goes one of two ways, and `wlc` mentions neither:

1. it matches nothing and is dropped. Two entries in one 73-entry upload here targeted msgids that a spelling
   fix had already retired, and would have vanished without a word. Weblate's own answer counts such entries,
   as `not_found`, but `wlc` does not print it;
2. it lands on another string that has the same text, which nothing reports. The DHIS2 metadata catalogue
   repeats many of its texts under several contexts, so an entry whose context is gone can overwrite a
   different field.

Check a prepared file against the live catalogue before sending it, by `msgctxt` and `msgid` together, and hold it
to its English, so that no code, markup, or address comes in that the English does not hold:

```sh
python scripts/check-translated-code.py draft.po --template po/metadata.pot
```

Read what it lists as well as what it refuses: it only lists a finding in an entry that the file marks as needing
editing. An upload leaves such an entry out, without a word, unless `--fuzzy process` takes it as needing editing or
`--fuzzy approve` as translated.

## Having an expert review a translation

An expert who does not work in Weblate, such as a physician who checks the infection definitions, gets a document:

```shell
python scripts/build-review-document.py review.yaml --out review.pdf
```

It prints one numbered row per text, with the English, the translation, and an empty column, and is compiled like the
collection sheets, as PDF/A-2a and PDF/UA-1. The YAML file names the catalogues and says which of their entries the
document holds; `--help` describes it. Download the catalogues from Weblate first, since the committed ones hold only
what has been drained. An entry that is untranslated or needs editing is refused, not left out.

The expert answers by number. `review.pdf.rows.tsv`, written beside the document, leads from each number to the entries it
stands for, which can be several, since a text that a section holds more than once with the same translation is one row.
Enter the corrections in Weblate, and approve the strings that the expert has read, naming the review in a comment. The
catalogues change afterwards and the numbers with them, so keep the row map with the document that was sent.

## What a change of renderer, or of source format, would do to all this

Two different questions that are easy to run together, and they become available at very different times.
Recorded here because the first is being acted on and the second is not, and the difference matters.

**A change of renderer changes nothing in this document.** Typst drawing a page instead of asciidoctor-pdf
leaves AsciiDoc, po4a, every catalogue and every rule above exactly as they are. That is the whole appeal:
the shaping, bidirectional text, tagged-PDF and PDF/A properties are won without touching translation.

**A change of source format would delete most of this document**, and replace it with something markedly
smaller. Typst reads `yaml()`, `json()`, `toml()`, `csv()` and `xml()` at compile time, and Weblate speaks
YAML and JSON directly as **monolingual** formats — with plurals and with developer comments, which it
takes from the closest comment above the key. So the chain becomes:

> `strings.yaml` ↔ **Weblate** ↔ `strings.<lang>.yaml` → the renderer reads it

Weblate writes the file the renderer reads. No `.pot` to regenerate, no `msgmerge`, no generation step
producing a localized source — and, most consequentially, **no second writer**. The ownership rule at the
top of this document, `Invoke-Localization.ps1`'s restore-from-`HEAD`, its refusal to start on a dirty
catalogue, and the `Test-GitWorkingTree` reasoning behind that refusal all exist because po4a and Weblate
both write the same `.po`. If Weblate is the only writer of a file nothing else generates, the conflict
cannot occur and the machinery guarding against it is not ported — it is unnecessary.

**Two things to verify before betting on that**, because both would change the size of the prize: that
Weblate's YAML plural support and comment extraction behave as documented on a real component, and whether
the same is true of nested keys. If they hold, much of the work planned around gettext plural forms and
`#.` comment emission is solving a problem the format would no longer have.

**What it costs is segmentation, and the cost lands on authors rather than translators.** po4a's real
value is that it cuts a document into translatable units automatically. A keyed data file needs a human to
key every paragraph — 686 of them for the protocol — and that burden is the author's. The translator's
experience is much the same either way: strings without much document context, which is exactly why
screenshots matter here.

So the answer differs **by content type**, along a line this project has already drawn:

| content | under a data-file pipeline |
|---|---|
| keyed strings — form labels, figure text, glossary, DHIS2 metadata, app interface | strictly better; they are already keyed, and po4a is overhead |
| document prose — the protocol | worse, unless something segments it: a po4a module for the format, prose kept in a format po4a already reads, or a conversion step |

One incidental gain worth recording: Typst ships translations of its own generated text for **af, el, et,
lt, and tr**, and for **he and ar** — five of the six target languages for which upstream Asciidoctor has no
`attributes-<lang>.adoc` at all. Of the captions that this repository writes itself, described below, at
most the Nepali ones would remain.

## Rendering a translated document

po4a writes a translated source into `doc/protocol/<language>/`, so a localized build renders a document
that sits **one directory below** the untranslated one. Everything the document reaches by a relative path
therefore means something different, and the references split into two classes that do not share a root:

| class | lives at | reached by |
|---|---|---|
| **localized** — the protocol, its definitions, the generated antibiotic and infectious-agent lists | `doc/protocol/<language>/` | `{locale-dir}`, which the build sets to the language, or `.` for the untranslated source |
| **shared** — the header, `img/`, the PDF theme | `doc/protocol/` | plain relative paths, kept working by asciidoctor's `--base-dir` |

Picking one root breaks the other class, and it breaks it *quietly*: with only `--base-dir`, a German
build reads the **English** definitions and the English appendix lists and renders perfectly; with only
the culture directory, it finds no images and no header. Both roots are passed on every render.

`--base-dir` is what makes the shared half work, because it sets `{docdir}`, and `{docdir}` is what a
relative include and `imagesdir` resolve against. That is worth knowing precisely, since the
documentation does not say it and the behaviour is easy to get backwards: rendering `root/sub/doc.adoc`
with `--base-dir root` reports `docdir=<…>/root` and resolves `include::header.adoc` to `root/header.adoc`.
It governs output paths too, so `-D` and `-o` are passed absolute — a relative output directory would
land under `doc/protocol/`.

Two consequences that are not obvious from the switches:

- **`lang` must be passed to the renderer**, not merely computed. The document keys two things on it —
  asciidoctor's own caption translations in `doc/locale/attributes-<lang>.adoc`, and the localized title
  page and watermark — and a build that omits it produces a document in the target language with English
  captions and an English cover, with no diagnostic anywhere.
- **A fragment that a document `include`s carries `--keep 0`**, while the document itself keeps the
  threshold. The threshold decides whether a translation is fit to publish, and that is a judgement about
  the document, not about each fragment it assembles. In a language that clears it, two untranslated strings
  can take a short definition below it; at the shared threshold po4a would withhold that file, and the whole
  build of that language would fail on a missing include. Withholding a fragment protects nobody — it only
  decides whether the reader gets that paragraph in English or gets no document at all.
- **The strings of the reports' dates and headers carry `--keep 100`** (`reports/common-basics.yaml`). A date
  takes its order from one of them and its month from another, so a file that lacks a month prints dates in
  two languages. They stand apart from `reports/common.yaml`, whose shared threshold would keep a report's
  dates in English until most of its hundreds of strings are translated, however complete the report's own are.

### The captions are translated outside this pipeline

`doc/locale/attributes-<lang>.adoc` holds the 19 attributes Asciidoctor emits as generated text — *Figure*,
*Table*, *Note*, *Caution*, *Appendix*, *Table of Contents* and the rest. Asciidoctor's own documentation is
explicit that these do **not** follow `lang` automatically: it "works automatically with the DocBook toolchain
but requires manual configuration for HTML/PDF output", which is why the selector above exists.

Two things about that set are worth knowing before a language is switched on.

**Where Asciidoctor has a file of its own, ours is a copy of it**, byte for byte: `de`, `en`, `es`, `fr`, `it`,
`nl`, `sv`, `tr`, and `uk`. `af`, `el`, `et`, `lt`, and `ne` do not exist upstream, so theirs are written here, each
marked as such in its first line. These texts are in no catalogue and on no Weblate component, so a correction to one
is an ordinary change to its file. The Greek, Estonian, and Lithuanian ones take the words that the reports' catalogue
has for the same captions.

**A missing file fails the build rather than falling back.** The selector is
`ifdef::lang[include::attributes-{lang}.adoc[]]`, and an unresolved include is an error, on which the protocol build
stops. A language reaches the renderer as soon as its catalogue clears po4a's threshold, so a drain of translations
alone could stop the build. `ProtocolCaptions.Tests.ps1` therefore asks for the file for every language that
`po/documentation.po4a.cfg` names, however little of it is translated: a language that joins the configuration
brings its captions along.

**Ukrainian has a PDF theme of its own**, `doc/NeoIPC.uk.theme.yml`, which the document's header selects by `lang`.
Its words contain an apostrophe (U+02BC) that the PDF's text font lacks, and a word that takes a letter from a fallback
font can be torn at the end of a line. A language whose words need a letter that this font lacks needs such a theme too;
one that merely uses a single sign from elsewhere does not.

**The set of rendered cultures is asserted, not observed.** `Build-NeoIPCCoreProtocol.ps1` compares what
it discovered against `po/documentation.po4a.cfg`, the one witness to where a translated source lives that
is independent of the build's own convention — comparing discovery against the filesystem it just read
would establish nothing. It fails when the config declares a translated protocol that exists and discovery
did not find it, and it names the languages held below the threshold on every run. Both halves exist
because this failed silently for seven months: po4a moved its output into subdirectories, the builder kept
globbing the flat name nothing writes any more, and a build that renders one culture exits exactly like
one that renders ten.

## Translating the text Quarto generates itself

The reports have a second generator of boilerplate: **Quarto itself**. The cross-reference prefixes
("Table 1"), the table-of-contents title and the callout titles are not strings in any report file and
never reach the entries above; Quarto embeds them at render time from its own bundled language files,
picked by the document's `lang`. It ships these files for most languages it supports but nothing usable
for Afrikaans, Estonian, Nepali or Ukrainian, and its Ukrainian strings sit in `_language-ua.yml`, which a
`lang: uk` document never applies — a variation is merged only where its name follows a `lang` subtag,
and `ua` is a country, not a language. Those four languages therefore print English interface text while
declaring another
language.

The repository holds the English source of the strings of this kind **a report can print** in
`reports/common/_language.yml`, values as Quarto's own base file has them, and an entry in
`po/reports.po4a.cfg` runs them through the same pipeline: po4a writes one generated sibling
`_language-<lang>.yml` per language that `[po4a_langs]` names, dash-suffixed because
that is how Quarto resolves siblings of the file named by a `language:` key. `Build-LocaleReportSources.ps1`
wires the wrapper front matter to `../common/_language.yml` — for the languages in its `$QuartoLanguageGap`
and **only** for those. Any other key of Quarto's base file is left out of the master on purpose, since no
report prints it and Quarto's own English stands where one appears; the gate names every omission, so a key
Quarto adds must be triaged rather than pass unremarked.

Wiring only the languages Quarto lacks is not conservatism, it is the merge order. Quarto merges the named
file's values **over its own translations** for the document's language, and the file's top-level values
are English: a key the catalogue has not translated comes back as English, po4a falling back to the master.
Wiring German today would therefore trade Quarto's existing translation for English on every key the German
catalogue does not yet carry. The entry carries `--keep 0`, so po4a writes the sibling even at zero
percent — an entirely untranslated sibling prints what no sibling would print, and a report of a gap
language must not hinge on how far its translation has come. So `de`, `el`, `es`, `fr`, `it`, and `tr` keep
Quarto's strings, and a language joins the wiring when its catalogue carries these keys complete, which is
the point at which wiring stops losing anything. German, Spanish, French, and Italian already carry Quarto's
own translations of `skip-to-content` and the two scrollable-region labels.

The gap list and reality are asserted, not observed. `QuartoInterfaceTexts.Tests.ps1` compares the file's
keys and values against the base language file of the installed Quarto — every omission by name, so a key
Quarto adds or rewords fails until the file or the omissions list triages it — and compares
`$QuartoLanguageGap` against the language files of the installed Quarto, so a language Quarto adds later
must leave the list, where a kept wiring would beat Quarto's new translation with English, and a language
Quarto drops must enter it. Every check that needs Quarto skips, visibly, without one — the toolkit's
build ships no Quarto, so there they always skip. The same gate compares the po4a
entry's key list with the file's own keys, which is what po4a's YAML module extracts, since
`Update-Po4aYamlKeys.ps1` keeps that list for `[type: yaml]` masters and nothing else would for this
entry. And one check builds for real rather than comparing files: it generates a sibling through the pinned
po4a from this tracked master with an invented stub catalogue, and renders a small document through a real
Quarto with it, because a generated file Quarto refuses stops every language — one bad file named by
`language:` is read before any document builds, and po4a's YAML module writes an empty master value as a
key without one. A wired wrapper whose sibling po4a has not yet written stays renderable — the file whose
absence breaks a render is the one named by `language:`, and that one is tracked; the wrapper simply
renders English until its sibling exists, which needs the language in `[po4a_langs]`.
Ukrainian is named in the entry as the wiring for its future edition but stands outside `[po4a_langs]`,
so po4a never attempts its sibling; a wired Ukrainian wrapper renders English until its edition joins the
translated languages, which is why the gate fails only if a **committed** wrapper wires a language
`[po4a_langs]` omits — a gap language with no wrapper, like Ukrainian today, is the entry's pre-wiring
and is inert, not broken.
