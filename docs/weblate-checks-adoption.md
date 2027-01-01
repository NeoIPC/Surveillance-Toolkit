# Weblate quality checks: what to enable, and what not to

Weblate ships roughly ninety built-in checks and seven automatic fixups. This file records a decision for
every one of them against *these* catalogues, so the question is settled once rather than re-argued from
the documentation each time someone notices a check that sounds useful.

Every recommendation below was measured against the files in `po/`, and every "turn it on" row was
challenged by someone other than its author before it was written down. Where a count is given it came
from parsing the catalogue, not from reading the check's description.

Read [`weblate-component-configuration.md`](weblate-component-configuration.md) first for **how a flag
reaches a string at all** — that is a separate and counter-intuitive subject, and getting it wrong wastes
more time than choosing the wrong check.

## Two mechanics that decide everything else

**A check's identifier is not the flag that enables it.** The check called `asciidoc-markup` is switched on
by the flag `asciidoc-text`; `md-syntax`, `md-link` and `md-reflink` all come from the single flag
`md-text`. Setting the identifier does nothing. Every row below gives the flag string to type.

**"Automatically enabled for X files" never fires here.** These catalogues are gettext PO, extracted *from*
AsciiDoc, Markdown and YAML by po4a. Weblate sees PO, so every format-triggered auto-enablement is inert
and the flag must be explicit.

## Enable these

Set component flags in *Component → Translation flags*. Per-string flags are source-string extra flags,
reachable only through the web interface or the API — never the `.pot`, for the reason the configuration
reference explains.

### `asciidoc-text` — protocol documentation, then infectious agents

```
asciidoc-text
```

The highest-value check available, because it is the only thing that notices a **translated
cross-reference anchor**. Coverage: 160 of 686 documentation source strings carry an AsciiDoc token (34
`name:target[]` macros, 11 `<<xref>>`, 117 `[[anchor]]`, 2 passthrough); 13 infectious-agent
strings, all from `Output-Header.adoc` / `Output-Footer.adoc` — the taxonomy entries carry none, so
component scope is safe there.

It finds real defects — see *Defects that these checks catch* below.

Prerequisite before enabling it on infectious agents: the three Creative-Commons licence strings from
`Output-Footer.adoc` need per-string `ignore-asciidoc-markup`. Translators deliberately localised the deed
URL (`…/4.0/[` → `…/4.0/deed.de[`), and because the check normalises a macro to name-plus-target, a
deliberately different URL always fires.

Known limits, so nobody assumes more cover than exists: the check collects only macros, `<<xref>>`,
`[[anchor]]` and passthroughs — **not** bold, italic, monospace or attribute references. And its macro
pattern absorbs a preceding word, so `daysfootnote:x[]` against `Tagefootnote:x[]` fires although the
footnote is intact.

**The source is correct as written, and an earlier revision here wrongly said to fix it.** AsciiDoc
requires an inline footnote to sit immediately against the text it annotates: Asciidoctor's
`InlineFootnoteMacroRx` has no left boundary, so it matches from `footnote` onwards and leaves whatever
precedes it as ordinary text — which is why `daysfootnote:x[]` renders as *days* followed by the marker.
Inserting a space to satisfy the check would change the output. Two real remedies, in preference order:

**Externalize the footnote, which fixes the cause rather than the symptom.** Asciidoctor supports
assigning a footnote to a document attribute and referencing it, because "attribute references are
expanded before footnotes are parsed":

```asciidoc
//po4a: entry fn-ab-days
:fn-ab-days: footnote:ab-days-comment[The day of the first dose and the day of ...]

The cumulative number of days{fn-ab-days} when the infant received ...
```

**The `//po4a: entry` line is not optional and its absence fails silently.** po4a translates an attribute
entry only where one has declared it — `AsciiDoc.pm` gates the `translate()` call on that name being
registered, and its own documentation says *"This declares an attribute entry as being translatable. By
default, they are not translated."* Without the directive the value is pushed through verbatim: the
footnote's prose never reaches `po/documentation.pot`, so it ships in English in every language while
the build stays green and the check goes quiet — the loudest possible way to look like a fix. No
`//po4a: entry` exists anywhere in this repository today, so this is the first, and every externalized
footnote needs its own.

With the directive in place the translatable surface is unchanged in size but better shaped: the prose
becomes a unit of its own and the sentence carries `{fn-ab-days}` instead of `footnote:ab-days-comment[]`
— this project's own principle applied, since markup does not belong in a string a translator has to
carry through unchanged, and there is no decision for them to make about a footnote id. It also reads
better in the source, which is why the technique exists. Two further things to know: formatting inside an
externalized footnote needs `pass:c,q[…]`, and this check does **not** inspect attribute references, so
the false positive disappears and so does the (nonexistent) protection — cover it with a `placeholders:`
alternative if that matters.

**Otherwise suppress per string** with `ignore-asciidoc-markup`, the same treatment the Creative Commons
licence strings get and for the same reason: the source is right and the check cannot see it.

### `md-text` — reports

```
md-text
```

Enables `md-link`, `md-syntax` and `md-reflink` (the last is inert — no referents). Coverage: 27 of 774
strings carry a Markdown link (31 instances), 16 carry syntax tokens (37 instances, 15 of them inline R
spans).

Also repairs something invisible: `reports.pot` tags 190 entries `markdown-text`, but that is **po4a's**
flag, not Weblate's. Weblate applies no Markdown awareness anywhere today, including the markdown-link
exclusion inside `punctuation_spacing`, which tests `'md-text' in unit.all_flags`.

Do **not** set it on the protocol documentation: 34 entries, no findings, it misses AsciiDoc's own
constructs, and it switches the translator's editor into Markdown mode for AsciiDoc text.

Limits: `md-syntax` compares *sets* of delimiters, so a translation keeping one backtick pair and dropping
six others passes — entries here carry 4, 5 and 7 spans. `md-link` only inspects targets beginning `.`,
`#` or `{`, none of ours, so it degrades to link-count parity and a silently rewritten URL passes. Neither
replaces the repository's own placeholder gate.

### `placeholders` — reports, one flag with four alternatives

```
placeholders:r"`r [^`]+`":r"@(fig|tbl|eq|sec|lst|thm|lem|cor|prp|cnj|def|exm|exr)-[a-zA-Z0-9_-]+":r"\{[a-zA-Z_][a-zA-Z0-9_]*\}":r"\{#[A-Za-z0-9._-]+\}"
```

`placeholders:` is a **single** flag whose value is a colon-separated list, so a second line replaces the
first rather than adding to it — hence one flag covering inline R spans, Quarto cross-references, glue
`{named}` placeholders and Quarto heading anchors. Colons inside a member would break the quoting; none of
these four contains one.

It puts every inline-R span, cross-reference, glue placeholder and heading anchor in the reports catalogue
under enforcement; count them in `po/reports.pot` rather than quoting a figure that moves with every
string. A mangled `{#sec-…}` silently breaks every `@sec-` reference to that section and nothing else
catches it.

**An inline-R span is opaque.** No report prose keeps sentence text inside an `` `r …` `` span: a span
carries a value the report's setup computes, and a sentence that varies is written out whole for each case
or takes only its variable part from a span. So a translation keeps every span exactly as the source has
it, which is what the inline-R alternative holds it to.

Caveat: it is *not* a no-op on token-free sources. A placeholder the target invents always fires, which is
a feature (a translation that adds a cross-reference is a defect) but it means every unit is in scope.

### `placeholders` — DHIS2 metadata

```
placeholders:r"[#AV]\{[^}]+\}"
```

A different regex from the reports one, so this cannot be a project-level flag. It covers the notification
messages, the only strings of the catalogue that hold such tokens. The character class is minimal by
measurement rather than guesswork: a census of the character before every `{` in the catalogue returns
exactly `#`, `V` and `A`.

### `c-format` — not on the reports, whose `placeholders` flag covers it

No reports source string carries a C-printf placeholder: every placeholder is named, and
`ReportInterpolationHygiene.Tests.ps1` fails the build on a printf placeholder in the string resources and
on `sprintf()` over one. A translation can still carry a `%s` against a source that names the value, and the
glue alternative of the `placeholders` flag reports it, by the `{name}` it lacks.

What `c-format` would report beyond those units is noise: tokens that are not placeholders, such as the `% a`
inside "Values above 100% are expected", which would teach translators that the check cries wolf.

### `regex` — the whole project, for Ukrainian's apostrophe and quotation marks

```
regex:r"\A(?:[^\u0400-\u04FF]*|(?![\s\S]*[\u0400-\u04FF]\xAD?[\x27\x60\xB4\u2018\u2019\u201B\u2032]\xAD?[\u0400-\u04FF])(?![^\u201E]*\u201C|[\s\S]*\u201C[^\u201E]*\u201C)(?:[^\x22\x27\x60=s\u2018\u2019\u201D]|\x60r [^\x60]*\x60|\x60(?!r )|(?<=[^\W\d_])[\x27\u2018\u2019](?=[^\W\d_])|stem:\[[^\]]*\]|s(?!tem:\[)|=(?!\x22)|=\x22(?:[^\x22\x27\x60\u2018\u2019\u201D]|\x60r [^\x60]*\x60|\x60(?!r )|(?<=[^\W\d_])[\x27\u2018\u2019](?=[^\W\d_]))*\x22(?=\}))*)\Z"
```

Ukrainian writes its apostrophe as U+02BC, a letter, and quotes with «…», and with „…“ inside those. A keyboard
offers `'` and `"`, and they print as typed. This flag tells the translator while they type;
`scripts/check-catalogue-typography.py` checks the same on a prepared file and on the committed catalogues.

**Set it on the project**, under *Project → Settings*. Weblate has no setting that gives a flag to one whole
language, so the pattern does the scoping: it passes every string without a Cyrillic letter, and no other target
language here writes one. A component's own flags are merged with the project's, and none of ours uses `regex`.

**It describes the whole string, because the check fails a string in which the pattern finds *nothing*.** So it
finds a string with Cyrillic letters only if all of these hold:

1. nothing stands in for the apostrophe between two of them, with a soft hyphen beside it or without;
2. every `“` closes a `„`;
3. there is no `”`, and a `'`, `‘`, or `’` stands only between two letters, as in a name kept in Latin script;
4. a `"` stands only in markup: in an inline R span, in a formula (`stem:["…"]`), and around the value of a
   figure's `fig-alt="…"`.

What it lets through is left to the script:

1. a string without a Cyrillic letter, such as a quoted Latin name and nothing else;
2. the glossary, where Weblate runs only the checks written for glossaries.

Neither checks that « and » come in pairs, or that „…“ stands inside «…».

`scripts/test_check_catalogue_typography.py` reads the flag from this file and holds it to the script's answer, on
cases of its own and on every source string of the reports, the protocol, and the DHIS2 metadata with a Ukrainian
word put in front. So change the flag here first.

**The same test checks the committed catalogues, and it blocks**, since none of them breaks the rules. A string that
does therefore stops the drain that would bring it into the repository, and every language of its component with it,
until it is corrected in Weblate. Run the script on a download of the component's Ukrainian catalogue before a drain.

### `xml-text` — no longer applicable, and worth knowing why

It was adopted for three decision-flow strings whose msgids carried escaped entities — the two `&lt;`
thresholds and the one `&gt;` — extracted from a `.NET` resource file that has since been retired. The
same three now come from `common/figure-strings.yaml`, where `<` and `>` are ordinary characters, so
there is nothing left for the check to protect and nothing to flag per string.

The lesson generalises past this one check: **an escaped msgid is a property of the format a string was
extracted FROM, not of the string.** Moving a source between extractors changes what a translator sees
and therefore which checks apply, which is the sort of thing that is invisible until a check either fires
on everything or silently stops firing at all.

*(This said six until the units were counted at enablement. Measure from the current template rather than
quoting the number, as with the anchor counts further down.)*

Per-string **only**: `documentation.pot` is regenerated by po4a on every pipeline run and po4a cannot emit
custom per-string flags, so a flag written into the template is destroyed on the next run.

### `url` — one string

One msgid in the whole project is nothing but a URL (`https://neoipc.org/`). Worth the per-string `url`
flag; must **not** be set at component level, where it would demand every target validate as a URL.

### `check-glossary` — every component carrying prose or labels

```
check-glossary
```

Turns *Does not follow glossary* on, which is what makes the terminology decisions recorded in
`glossary.yaml` enforced rather than merely displayed in the sidebar. Set on reports, the protocol,
metadata and the app. **Not** on infectious agents: those entries are nomenclature, so a
terminology check has nothing there to enforce and any match would be coincidental.

Measured at enablement: **zero findings on all four**, and again once German's glossary was completed the
same day. That reading was wrong, and the way it was wrong is the useful part: all seven device and
infection abbreviations carried a German rendering but **no `terminology` flag**, so they were not in
the glossary the check consults and could not be enforced at all. Adding the flag produced a real finding
within hours. A quiet check is evidence of nothing until you know its terms are actually reaching it.

#### What it actually compares, and the limitation that follows

From `weblate/checks/glossary.py`: for each glossary term matching the source, it searches the **target**
for the expected rendering — `term.target` normally, or the *source* term where the entry is `read-only` —
case-insensitively, bounded by `\b` in languages that use whitespace and unbounded in those that do not.
Present once anywhere: satisfied. Absent: flagged.

**So it cannot detect an untranslated term. It can only detect the absence of the translated one.** The
distinction is not academic. A German protocol string carried **three** occurrences of `PVC` where the
glossary says `PVK` — one inside an AsciiDoc cross-reference, two in prose. The check fired; correcting a
**single** occurrence introduced `PVK`, which satisfied the term and cleared the check while two `PVC`
remained in the shipped text.

Markup has nothing to do with it — the target is searched as plain text, and a term inside `<<…>>` counts
exactly like one in prose. What makes the leftovers invisible is that `PVC` is never searched for at any
point.

Read the check accordingly: **it finds strings worth looking at, not strings that are finished.** It sits
alongside the `md-syntax` and `md-link` limits below, which degrade to set and count comparisons for the
same practical reason.

#### It is blind to a term inside a compound, which matters most in German

The search is bounded: `boundary = r"\b" if unit.translation.language.uses_whitespace() else ""`. For
German that means it looks for `\bAufnahme\b` — and in *Aufnahmedaten* the term is followed by another
word character, so there is no boundary and the match fails. The check then reports the term as not
followed, on a translation that follows it perfectly.

**In a compounding language this is not an edge case, it is how nouns are built**, so expect it wherever a
glossary term appears only as a compound element. It has already fired on *Admission → Aufnahme* against a
correct *Aufnahmedaten*. The boundary exists so a term does not match inside an unrelated word; in German
it instead makes the check blind to the commonest correct usage. The same applies to Dutch, Finnish,
Hungarian and Turkish.

The inverse is worth knowing before a CJK language joins: `uses_whitespace()` is false for Chinese and
Japanese, so there the boundary is empty and matching is plain substring — the opposite trade, and it will
behave differently rather than merely less well.

Dismiss such a finding on the string rather than adjusting the glossary. Adding compound forms as terms
would be unbounded — German composes freely — and each one added would then have to be maintained as
terminology it is not.

Three further behaviours from the same function, each load-bearing:

- **Variants are excluded** (`include_variants=False`), so the casing variants that duplicate in the
  translator's *sidebar* do not duplicate in the *check*. The sidebar duplication is display-only — and it
  compounds with the project holding **two** glossary stores, so one concept can return three sidebar
  entries: the TBX store's, and both casing variants from `neoipc-glossary`. Terms from every glossary in
  a project are merged into one list with no way to select between them, which is why there is one
  curated vocabulary rather than several.
- **`read-only` inverts the test** to demand the source term verbatim, which is what makes an entry like
  `aware: "AWaRe"` behave as intended.
- **`forbidden` inverts it the other way**: the check fires when the forbidden rendering *is* present.
  That is the mechanism for recording a wrong rendering — *Watch → Vigilancia* — as a rule rather than a
  note, and it is confirmed in the code rather than assumed from the documentation.

**The dependency worth knowing: the check can only bite in a language once that language's glossary is
translated.** Spanish and Italian carry a handful of terms between them, so almost nothing is enforceable
in either yet, however much report prose they accumulate. This is what makes the glossary component's
*Very high* priority operational rather than decorative — translating that component first is what
converts terminology agreement into enforcement across every other catalogue, and it is a few dozen
strings rather than a project. Read the component's own statistics for where each language stands; these
figures move whenever anyone translates a term.

### `python-brace-format` — the end state, blocked on a source change

```
python-brace-format
```

**Not enabled, and not rejected either.** It is the standard gettext flag for exactly the `{named}` syntax
the reports' strings use, so it is where the reports catalogue should end up: a standard flag instead of a
hand-written regex, with the same coverage.

One thing blocks it, and it is in the strings rather than in the check. **A brace here is not always a
placeholder.** In `po/reports.pot`, source strings carry Quarto heading anchors such as `{#sec-problems}`
beside the glue placeholders. `#sec-problems` is not a valid format field, so the check would report a
syntax error on every string with an anchor — and a check that is wrong that often teaches translators to
dismiss it, which costs more than the check is worth.
That is why `placeholders:` carries an explicit alternative per construct: distinguishing them is the
whole job.

**The unblocking is a source change, not a re-measurement.** Those anchors are markup inside translatable
text, which the source-string migration's own first principle says should not be there — a translator has
no decision to make about `{#sec-problems}` and cannot safely alter it. Move them out and the collision
disappears; enable this and drop the corresponding `placeholders:` alternative in the same step, since the
two would then overlap.

*(It was once proposed as a replacement for `placeholders:` on the grounds that that flag could not take a
regex. It can, and the reports flag uses that form, so ignore that argument if it resurfaces — the anchors
are the real reason and the only one that has to change.)*

### `discard:<flag>` — the escape hatch

```
discard:<flag-name>
```

What makes the component-level recommendations reversible per string: `discard:asciidoc-text` on a
documentation unit that is a bare word rather than markup, `discard:md-text` on any YAML-sourced reports
unit that misbehaves,
`discard:placeholders` where needed. Like every per-string flag it is a source-string extra flag, so it is
invisible in git — the trade-off the configuration reference records.

### `max-size` — the metadata labels a generated form has to fit, once the generator emits the flags

```
max-size:<width>[:<lines>], font-family:<name>, font-size:<points>
```

**Adopted in principle, not yet wired**, and it replaces `max-length` rather than joining it. The two are
not variants of one idea: `max-length:100` counts *characters*, which is the same proxy the XSLT wrapper
used and the reason it failed — `IIIII` and `WWWWW` are the same length to a counter and nothing like the
same width on paper. `max-size` renders the translation and measures **pixels**, wrapping it across the
number of lines allowed. Verified against the upstream documentation, whose own example is
`max-size:500:2, font-family:ubuntu, font-size:22`.

What makes it worth doing here rather than merely correct: the repository now ships the very font files
the build embeds, in `common/fonts/`. Upload those to the Weblate project and one file governs all three
places a width is decided — the check a translator sees while typing, the measurement the sheet generator
lays out with, and the face the PDF embeds. Today only the last two agree, and the translator finds out
by having their work rejected by a build they never see.

Two things to settle before enabling it, neither of which the checks documentation answers:

- **How a font becomes available.** `font-family` names something the project already holds; the check
  page does not say how it gets there, so the font-management side has to be read before this is
  configured, not after.
- **The flags are per string, not per component.** A label's real budget is the width of *its* cell, and
  the cells differ per field, so a single component-level `max-size` would be wrong almost everywhere. It
  therefore has to be emitted per entry, by whatever writes the metadata catalogue, from the same layout
  the generator uses. That makes this a downstream consequence of the sheet generator rather than a
  configuration change that can be made on its own.

The generator's own measurement stays regardless. Weblate cannot know a cell's width, so the check is
feed-forward for the translator and the build gate remains the backstop — the one that actually refuses
to publish a sheet whose text does not fit.

## Defects that these checks catch

Each of these has stood in the catalogues, and each breaks the document without a word. No finished translation
in `po/` holds one of them. A new one is corrected **on Weblate**, because the catalogues are Weblate's.

- **A translated cross-reference target.** An id is the same in every language, so `<<bsi-spezifischen Daten_cvc>>`
  points at nothing, as does an `xref:` whose target was translated; `footnote:` rendered as `Fußnote:` prints as
  text. `asciidoc-text` catches them.
- **Merge-conflict text in a translation**, which po4a and `msgcat` leave where they join two catalogues, such as
  `#-#-#-#-#  NeoIPC-Core-Protocol.de.adoc:169 (type Block title)  #-#-#-#-#`.
- **A dropped inline R span.** The report then lacks the number or the name that the span computes.
  `scripts/Test-PoPlaceholders.ps1` refuses it.
- **A dropped Markdown link.** `md-link` reports it on Weblate, and nothing in the repository refuses it.

## What stays in the repository's own gate

Weblate cannot express these, so `scripts/Test-PoPlaceholders.ps1` remains necessary rather than redundant:

- **Content** equality of an inline R span. A translation that rewrites a variable name inside `` `r …` ``
  keeps the token count and passes every Weblate check — and that is arbitrary code reaching the renderer,
  not a formatting slip.
- **Count** parity where Weblate compares sets: both `md-syntax` and `md-link` degrade to set or count
  comparisons that a partial drop survives.
- Anything requiring real logic. Custom checks need a Python class registered server-side, which a hosted
  instance cannot accept.

It runs in CI as the `po-placeholders` job, which refuses a pull request in whose tree a translation violates
one of these rules, Weblate's own pull requests included, so a drain does not bring such a translation to `main`.
Every catalogue but the antibiotics' and the PowerShell messages' is Weblate's, and the ownership gate forbids
changing it in another pull request, so a violation is corrected on Weblate. For a run by hand, `-ReportOnly`
waives the count of violations and nothing else: a run that matched no files, or a catalogue it could not parse,
still fails.

`scripts/check-translated-code.py` asks the narrower question that has to block: whether a translation holds
**code, markup, or an address that its English does not hold**. It runs in CI as the `translated-code` job, on
Weblate's pull requests as on any other, and refuses the pull request that brings such a translation, so a drain
does not merge it. Weblate's checks do not answer this: each compares one kind of markup, a translator can dismiss
it, and a string that fails it is pushed all the same.

- What it lets differ is what a reader reads: the label of a link or of a footnote, the terms of a formula, the
  description of a figure, and emphasis. A dropped link or placeholder is no finding here; that is
  `Test-PoPlaceholders.ps1`'s.
- It counts the characters that begin or end code and markup, and line breaks, wherever no piece of the English
  explains them, so that it does not depend on knowing every form that a renderer reads.
- A pull request answers only for what it brings: a finding that the base branch already holds is listed and does
  not refuse, since most of them only Weblate can correct.
- A string that needs editing is listed too, since nothing published holds it. It is checked again when somebody
  marks it as translated, by the drain that brings it.

## Fixups: no decision to make, but you must know

Fixups **mutate a translation on save**. They are a server-level list, not configurable per project, so
these are facts to work around rather than choices.

- **Punctuation spacing** inserts a space character before `: ; ! ?` in **French**, and we have French
  catalogues. Any rule banning non-ASCII characters must be scoped to hyphens alone or it will fight this
  on every French string.
- **Trailing ellipsis** rewrites `...` to `…`.
- Zero-width-space removal, control-character removal, Devanagari danda, unsafe-HTML cleanup and the
  leading/trailing whitespace fixer complete the list.

## Rejected, so it is not re-litigated

The entire per-language format-string family is **not applicable**: PHP, Java (printf and MessageFormat),
JavaScript, ECMAScript templates, i18next, Qt, Ruby, Scheme, Lua, Objective-C, Object Pascal, AngularJS,
Automattic, Vue, Laravel, Perl (both), C#, percent-placeholders. Several are exact behavioural aliases of
`c-format` under another name; several actively misparse our content — Laravel's pattern *is* AsciiDoc
macro syntax, Scheme's is AsciiDoc subscript, and `python_format` would accept `%(name)s`, which R's
`sprintf` does not.

`safe-html` is rejected on measurement: no source string contains HTML, while its attached fixup would
strip the Markdown links that *are* there.

`ignore-all-checks` is rejected explicitly because it is the obvious shortcut for bulk-suppressing the
nomenclature strings and it would discard the checks that still matter on them.

The Fluent family is inapplicable, and its two syntax checks are actively wrong here — they validate
rather than compare.

## The five string-information fields, and who owns each

A translator's sidebar carries five things beside the string. They divide cleanly by **where the truth
lives**, and that division decides everything about how they are maintained.

| field | source of truth | reaches Weblate by | survives a component reset |
|---|---|---|---|
| Source string description | the `.pot` `#.` comment | generated, committed | yes — it is re-read from the template |
| Flags (source) | the `.pot` `#,` line | generated, committed | yes |
| Flags (per-string extra) | Weblate database | web interface or API | yes, but invisible to git |
| Explanation | Weblate database; for a YAML string resource of `reports`, the `Translators:` comment above its key | web interface or API | yes; the database copy is invisible to git |
| Labels | Weblate database | web interface, API or bulk edit | yes, but invisible to git |
| Screenshots | Weblate database plus an uploaded image | API | yes, but invisible to git |

**Anything derivable from the authored source belongs in the template.** It is then reviewable in a diff,
survives every `msgmerge`, and cannot drift from the string it describes. po4a already does this much: the
`type: Title ==` a translator sees on a protocol heading is a `#.` comment it extracted.

**Everything else lives only in Weblate's database, and that is a durability problem rather than a
preference.** This project has already reset components to recover from a diverged checkout; a reset
preserves the database, but a *recreate* does not, and neither route is covered by any backup this
repository controls.

**Size the remedy to the failure, though.** A committed manifest with a script that applies it is keyed to
the source string, so it restores what a *component recreate* destroyed — msgids are unchanged there. It
does nothing about the likelier destroyer: editing a source string retires its unit and takes the
explanation with it, and invalidates the manifest entry for that msgid in the same stroke. The
source-string migration does exactly that, wholesale. So a manifest guards the rare accident and not the
scheduled one, and it should be built when something actually needs it rather than as a precondition for
writing any explanation at all.

Two consequences follow, and consequence 2 is **per catalogue rather than blanket**: one po4a module
carries translator comments, the one for the catalogue where they matter most, and the others do not.

**Consequence 1: where guidance is derivable from the authored source, put it in the description and no
manifest arises.** The glossary does this already, its generator carrying YAML comments through into the template.
Measure the proportion from the current template rather than quoting one here; this branch alone moved it.

**Consequence 2, catalogue by catalogue: `documentation` can do the same, from the AsciiDoc source.** `AsciiDoc.pm` collects `//` line comments
and `////` comment blocks and passes them to every `translate()` call as the `comment` option, which
`TransTractor.pm` maps to the PO `automatic` field — the `#.` line this document's own table names as the
source of truth for a source-string description. So a note written above a protocol paragraph reaches the
translator, is reviewable in a pull request, and survives a recreate, a reset and the source-string
migration alike. Prefer it to an explanation wherever the guidance belongs to the document.

**`reports` and `infectious_agents` genuinely cannot**: `Text.pm` declares a comments list and never
fills it, and `Yaml.pm` has no comment handling at all. What reaches a translator there is an
explanation, which is database-only and dies with its unit, and the migration that rewrites msgids
retires every unit. Two routes follow from that:

- **A YAML string resource carries its explanation as a comment block directly above its key that
  begins with a `# Translators:` line**, and the explanation is entered in Weblate from the lines after
  that marker. The marker tells it apart from a maintainer's note, which these files also put above
  keys, as gettext's own `TRANSLATORS:` tag does for source code. po4a drops the comment, so the
  template does not change, while the guidance stays reviewable and versioned with the string it
  describes; a generator that replaces po4a has to carry the marked comment into the template's
  description, and the migration then loses nothing. `reports/Validation-Report/content/_sR.yaml`
  holds the explanations of the Validation Report's strings this way, and `reports/common.yaml` those
  of the validation and reconciliation tables' labels.
- **Markdown prose has no such home**, so an explanation on it — a heading's cross-reference anchor, a
  figure's identifier and attributes, a cross-reference, a link's target, or R code inside a
  paragraph — lives in Weblate alone, and goes with its unit whenever that unit's text changes. What
  stands in for a source is that the explanation is assembled from standard wordings, one for each
  thing a unit exposes, so a unit whose text has changed gets the same explanation again:
  1. a heading's anchor: "`{#sec-…}` at the end of this heading is its identifier, which the links
     elsewhere in the report point to. Keep it exactly as written, after your translation. The English
     headings use title case; use your language's own capitalization for headings." A heading inside a
     unit without an anchor gets: "A line beginning with `#` is a heading: keep the `#` characters and
     the space after them", followed by the sentences on capitalization;
  2. a figure: "A figure. Translate the caption between the square brackets and the alternative text
     between the quotation marks after `fig-alt=`, which a screen reader reads out in place of the
     image. Keep the image path in parentheses, `#fig-…`, `fig-alt=`, and the braces and quotation
     marks around them exactly as written. A straight double quotation mark inside the alternative
     text has to be written with a backslash, `\"`, or it ends the text; your language's own quotation
     marks need none.";
  3. a cross-reference: "`@sec-…` is a cross-reference: the report replaces it with a link to that
     section, shown as the word for "Section" in the report's language and the section's number, such
     as "Section 3.2". Keep it exactly as written, where your sentence refers to what it names." A
     `@fig-…` reference names the figure and "Figure 1" instead, and several references are listed
     together;
  4. R code: "Each span from `` `r `` to the next backtick is R code the report runs when it is built,
     and what it produces stands in its place; keep each span exactly as written, character for
     character.";
  5. a link: "In a link, `[text](target)`, translate the text between the square brackets and keep the
     target in parentheses exactly as written.";
  6. a paragraph inside a list item: "Keep the four spaces at the start of each line: they keep the
     paragraph inside its list item.";
  7. a name in quotation marks: "Where a name in quotation marks is one Tracker Capture shows on a
     button, a field, a link, or a dialogue, use the name Tracker Capture shows when DHIS2 is set to
     your language, which is the English one where Tracker Capture has no translation for your
     language."

Editorial approval has no source to be re-entered from, so it keeps the sequencing constraint: it is
given **after** the migration that rewrites msgids, not before it.

### What fills each field is per catalogue, not uniform

The discipline is the same everywhere; the content is not, because the catalogues do not resemble each
other. Filling them uniformly would be worse than filling them well.

| catalogue | description | source flags | explanation earns its place when |
|---|---|---|---|
| `documentation` | po4a's block type | `asciidoc-text` | an anchor id or macro name must survive unchanged |
| `reports` | the YAML key path, once `msgctxt` exists | `md-text`, `placeholders` | a string carries a placeholder, an anchor, a cross-reference, or R code, or is shown somewhere the string does not reveal — a rule summary the NeoIPC app shows too, a table's row label: it says what each stands for and where the string appears |
| `glossary` | the authored YAML comment | `terminology`, `read-only` | a term collides with another this project uses — `Watch` against *surveillance* |
| `metadata` | the DHIS2 object and field | `placeholders` | the string is a data-entry label whose length is constrained |
| `infectious_agents` | rank and concept type | `ignore-same` | the language's own convention for nomenclature is the question |

Screenshots are worth the effort only where the msgid cannot carry the context — a composed callout
clause, a table cell whose meaning depends on its column. A heading does not need one.

## Traps worth keeping

- A check identifier is not its enabling flag.
- "Automatic for X files" does not fire for gettext PO extracted from X.
- **Fuzzy units are checked.** Any measurement taken over non-fuzzy units alone understates the benefit —
  most live findings here sit on fuzzy units.
- `md-syntax`, `asciidoc-markup` and `placeholders` have **no source-side early return**, so a
  component-level flag puts every unit in scope and a token the *target* invents fires on its own.
- `po_line_wrap`, `check_flags` and per-string flags are three different delivery routes with three
  different persistence properties. See the configuration reference.
- **The source string description says which format a string came from, and where.** po4a writes its
  extraction type into the note, so the sidebar answers "is this Markdown or AsciiDoc or a YAML value?"
  without opening anything: `type: Hash Value: <key>` is a YAML mapping value under that key,
  `type: #sec-<id>` is the AsciiDoc section the string sits in. Worth knowing before judging whether a
  component-level flag suits a particular string — a YAML value looks like plain text and frequently is
  not, since the report string resources carry Markdown, links and inline R spans. Reading the note beats
  querying the API for the same fact.
