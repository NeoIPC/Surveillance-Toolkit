# Translating the NeoIPC Surveillance Toolkit

For translators and reviewers working in
[Weblate](https://hosted.weblate.org/projects/neoipc/). If you only want to know *where* to work, the
short answer is in [`../CONTRIBUTING.md`](../CONTRIBUTING.md); this is the longer answer about the
material itself.

**Read the project's own translation instructions in Weblate before you start.** They are shown on the
project page and cover terminology, placeholder integrity, and the policy on the scientific names of
infectious agents.
They are not repeated here, deliberately — a second copy is the one that goes stale. The same applies to
the contributor agreement Weblate shows you before your first contribution: it explains what becomes a
permanent part of the public git history, and it is worth reading rather than clicking through.

**Some languages have a guide of their own**, which comes after this one. It says which sources settle a
term, how the language writes numbers, units, dates, quotation marks, and abbreviations, and which mistakes
are common. Beside it stands a table of the settled terms with the source of each.

| language | guide | settled terms |
| --- | --- | --- |
| German | [`translating/de.md`](translating/de.md) | [`translating/de-terms.tsv`](translating/de-terms.tsv) |
| Ukrainian | [`translating/uk.md`](translating/uk.md) | [`translating/uk-terms.tsv`](translating/uk-terms.tsv) |

If your language has none, what you would want the next translator to know is the beginning of one: send it
to **NeoIPC-Support@charite.de** or open a pull request.

## What Each Catalogue Is, and Who Reads It

They do not resemble each other, and the right instinct in one is the wrong instinct in another.

**Glossary** — around fifty controlled terms: `BSI`, `CVC`, *necrotizing enterocolitis*, the WHO
antibiotic categories. Small, and it is the highest-priority component for a reason that is mechanical
rather than symbolic: a term translated here becomes the agreed rendering everywhere else, and a term
*not* translated here cannot be enforced anywhere else. Clearing it is an afternoon and it makes every
other catalogue easier to review.

**Two different things are called "glossary" here, and only one of them is yours to translate.**
`neoipc-glossary` is the component described above — real strings, translated like any other catalogue.
The *glossary* that appears in the sidebar while you work on some other string is Weblate's own
terminology store, which shows you the agreed term for a word in the string you are looking at. Terms
land in the sidebar because they were translated in the component; the sidebar is a view, not a place to
work.

**Each term appears once**, in the form it takes in running text — `necrotizing enterocolitis`, lower
case. Where a report needs it capitalized for a label or a heading, the capital is applied when the report
is built, not translated as a second entry. So translate the term as you would write it mid-sentence, and
if your language capitalizes differently from English that is handled for you. (Terms that are capitals
anyway — `BSI`, `MRSA`, `NeoIPC Surveillance` — are unaffected.)

**Reports** — five separate documents in one catalogue, and they are **not** written for the same reader.
The location line under each string tells you which one you are in, and it changes the register more than
anything else in this guide does:

| document | who reads it |
|---|---|
| **Partner-Certificate** | possibly the general public — a department may display it, may keep it in a folder and produce it on request, or may not use it at all. Write it for a lay reader either way |
| **Reference-Report** | published on the NeoIPC website — the general public, including political stakeholders |
| **Patient-Data-Report** | parents, and possibly legal teams acting for them |
| **Partner-Report** | everyone on the ward whose work can affect infection rates — investigators, but just as much the nursing staff, and in some settings the cleaning staff |
| **Validation-Report** | data collectors and team leads, checking their own data |

Two consequences. **"Clinical register" is the wrong default** — the Partner-Report is read by people who
are not clinicians and whose work matters just as much, so plain language beats professional shorthand
wherever both are accurate. And a large shared layer (`reports/common.yaml`) is used by **all five**, so a
string there has to work on a wall, in a parent's hands, and in a data collector's checklist at once. If
one of those readings makes a shared string impossible in your language, say so in a comment rather than
choosing which reader to serve — that is a problem with the English, and it is fixable.

**Core surveillance protocol** — the reference document describing the surveillance itself: definitions,
inclusion criteria, data collection. Read by clinicians and infection-control staff setting up a
department. Formal register; precision beats fluency.

**DHIS2 metadata** — the labels on the data-entry forms. Someone reads these while typing a patient's
data at a keyboard, so they are short by necessity and often cannot be lengthened without breaking a form
layout. Terse is correct here.

**App** — the web interface for requesting reports. Ordinary interface language: buttons, headings,
messages.

**Infectious agents** — the names of several thousand infectious agents, scientific and vernacular (*Group A
streptococcus*, *SARS-CoV-2*), their synonyms, rank labels such as *Species* and *Genus*, the introduction and
source notices of the standalone list of infectious agents, and the groups that infectious agents are reported in
(*Non-fermenting Gram-negative bacilli*), each with a one-sentence definition, beside two properties of bacteria,
the Gram reaction and the oxygen requirement, and their values. Read the project instructions about this one
before touching it; the short version is that if your language uses the names of infectious agents unchanged, do
not confirm thousands of entries by hand — tell us and we will fill them in for your language in one batch. The
groups, their definitions, and the two properties with their values are ordinary language and need translating
in every language.

## The Markup You Will Meet, and What Must Survive

Every catalogue is extracted from a source document, and some of that document's syntax comes with it.
Anything in the list below is machinery: it must appear in your translation exactly as it does in the
source, even where it looks like a word.

**In the protocol** — AsciiDoc. Cross-references look like `<<sec-eligibility>>`, anchors like
`[[abbr-cvc]]`, and macros like `footnote:note-1[]` or `xref:target[]`.

- **The identifier inside is not translatable.** `<<sec-eligibility>>` stays `<<sec-eligibility>>`. It is
  the name of a place in the document; renaming it points the reference at nothing, and the rendered
  protocol then carries a broken link that no reader can follow back.
- **The macro name is not translatable either.** `footnote:` stays `footnote:` — it has been rendered as
  *Fußnote:* and as *nota:* here, and in both cases the footnote silently disappeared from the output.
- Text *after* the identifier usually is translatable: in `xref:patient-chart[the patient chart]`, the
  part in square brackets is what a reader sees.

**In the reports** — Markdown, plus two things that are not Markdown.

- Links: `[text](https://example.org/)`. Translate the text, leave the target alone.
- **Inline R spans**: `` `r some_expression` ``. Everything between the backticks is computed when the
  report is rendered — a number, a date, a department name. It is code, not text. Translating anything
  inside it either breaks the render or silently produces the wrong figure.
- **Quarto cross-references**: `@tbl-resistance`, `@fig-rates`, `@sec-methods`, and heading anchors like
  `{#sec-methods}`. Same rule as the protocol's: the identifier is a name, not a word.
- **Named placeholders**: `{count}`, `{department}`. Keep every one, spelled exactly. Their *order* may
  change freely to suit your language — that is precisely why they are named rather than numbered. No
  report string carries a positional `%s` any more; where an earlier translation still has one, put the
  name the English source uses in its place.

**In the DHIS2 metadata** — tokens like `V{program_name}`, `A{yQwpowV0o08}` and `#{S7Dulo4dt8O}`, in the
messages that DHIS2 sends. All three are identifiers, for which DHIS2 puts in a name, a date, or a value when
it sends the message; keep them verbatim, braces included. The words inside `V{…}` look translatable and are
not.

**In the glossary** — nothing. Plain terms.

**Add none of your own, in any catalogue**: no link, address, macro, tag, or placeholder, no code, and no line break
that the English does not have. The repository refuses a translation that adds one, and the whole catalogue waits until
it is taken out. Take care with text that you paste from another program: it can bring characters that nobody sees, and
the repository refuses those too.

A remark in parentheses is always fine. One in square brackets, as in *früh auftretende [early-onset] Infektionen*, is
fine inside a sentence, as long as every bracket has its partner. Use parentheses where a line would begin and end with
a square bracket, since the whole line can then vanish, and where a colon, another bracket, or a mark of emphasis would
follow directly, since the brackets are then read as markup.

## The Checks, and What They Are Telling You

Weblate will flag some translations as *failing checks*. They are advisory — nothing stops you saving —
but each one exists because the corresponding mistake has shipped here at least once.

| Check | Fires when | What to do |
|---|---|---|
| **Does not follow glossary** | Your translation of a string does not use the agreed term for something in the glossary | Use the glossary term, or say in a comment why it does not fit |
| **AsciiDoc markup** | An anchor, cross-reference or macro differs from the source | Restore the identifier exactly; translate only the visible text |
| **Markdown** | A link or formatting delimiter was dropped or added | Restore it. Dropping one link out of two passes silently, so check them all |
| **Placeholders** | A `{name}`, `@ref` or inline R span is missing or invented | Restore it exactly. An invented one fires too, which is intentional |
| **Regular expression** | A Ukrainian translation has an apostrophe or a quotation mark that Ukrainian does not write | Type the right one; the [Ukrainian guide](translating/uk.md) shows which |
| **Unchanged translation** | Your translation is identical to the English | Often correct here — an initialism or a scientific name may be right unchanged. Ignore it in that case |

**One check rewrites your text rather than warning you, and it is on for French.** Weblate inserts a
space before `: ; ! ?` automatically, which is correct French typography and is applied on save. It is
not a mistake in your work and it is not something this project configured; mention it if it ever gets
in the way.

## Style

**Use the glossary term.** Where a term has an agreed rendering it is in the glossary, and the glossary
wins — even where you would have chosen differently. If an entry is wrong, say so in a comment rather
than translating around it; the entry is what the next translator will follow, and a disagreement settled
in one string is a disagreement that recurs in the next fifty.

**Where the glossary has no entry, a source settles the term**, in this order: the official translation by the
World Health Organization, where the term is the organization's; the laws, orders, and guidelines of your
country's health authorities; the professional societies of the field; the usage of hospitals. Where your
language has a table of settled terms, look there first. Say in a comment on the string which source you
followed, so that the next translator need not search again, and say so as well where you found none.

**Follow the AMA Manual of Style** where your language has no stronger convention of its own. The one
that catches people: disease names are common nouns and stay lowercase in running text — *necrotizing
enterocolitis*, *pneumonia* — unless they contain a proper noun.

**Do not make report prose imperative.** Where the English says *"this may warrant attention"* it
deliberately does not say *"review this patient"*. A report cannot know a department's clinical context,
so it suggests rather than instructs. Translations that sharpen the tone into an instruction change what
the document is claiming, and this is the single most common thing corrected in review here.

**Numbers and units are written as your language writes them**, whatever the English does. Two cases differ:

1. **A number that stands in the text** is yours: its decimal mark, its groups of digits, and the space before
   its unit or percent sign.
2. **A number that a report computes** is put together by the program. The mark between its groups of digits and
   the space before its unit are one string that every language copies from the English, the narrow no-break
   space. The form of a percentage is yours to set, once for every report: `{value}%`, or with the space that your
   language puts before the sign.

Where a space belongs inside a number, before the symbol of a unit, before a percent sign, or inside an
abbreviation of several words (German *z. B.*), use the **narrow no-break space**, U+202F: a line never breaks
there, and the parts stand close together. Add it to *Special characters* in your Weblate profile, or paste one.
Inside inline code and inside `stem:[…]` keep an ordinary space, since the fonts there have no sign for the narrow
one and the PDF would print a box.

**A word after a computed number has to be right for every number.** The reports choose between two strings at most:
one for exactly 1 and one for every other number, as English needs it (*{count} patient*, *{count} patients*). If your
language needs no more, translate each as it stands. If it has more forms, as Ukrainian has (*1 пацієнт*,
*2 пацієнти*, *5 пацієнтів*), or draws the line elsewhere, as French does with its singular at 0, let no word follow
the number, and give both strings the same text:

1. Put the number after the verb or in parentheses: *the number of patients is {count}*, *of all patients ({count})*.
2. Or use an abbreviation that never changes, such as the one for days.

Read your sentence with 0, 1, 2, 5, 11, 21, and 22 in it. *{count} patients*, translated word for word, is right for
some of them and wrong for others, and no check on Weblate notices. Only where a string's explanation says that its
number always has a digit after the decimal mark, use the form of the word that your language takes after such a number.

**Borrowed abbreviations — three answers, and the right one is a fact about your language.** MRSA, CRP,
CVC and the rest reach you in Latin, and what to do with them differs by language rather than by taste:

1. **Your language has its own abbreviation.** Use it. Ukrainian writes *СРБ* for CRP, *НЕК* for NEC,
   *ЦВК* for CVC, *НКВП* for HFNC, *ІОХВ* for a surgical site infection — those are in ministry documents,
   not coined.
2. **Your language writes the Latin one.** Keep it. The same Ukrainian sources print *MRSA*, *CPAP* and
   *ASA* untranslated, and Israeli clinical documentation keeps almost all of them.
3. **Your language spells it out letter by letter.** Nepali does this: *सीआरपी*, *एमआरएसए*.

**What none of them is: an abbreviation you build yourself from a translated expansion.** A form printed
with a plausible-looking abbreviation nobody recognizes is worse than one printed in English, because the
reader cannot tell it is wrong. Where your language has the term but no abbreviation, write the term out:
Ukrainian writes *інфекція кровотоку* for BSI. Where it has no established form at all, as Ukrainian has none
for *3GCR* or *VPT*, say so in a comment and leave the Latin.

**One trap, and it is invisible.** On a Cyrillic or Greek keyboard the Latin letters cost a layout switch
while *С Р А О Е Т* sit under your fingers and are pixel-identical to *C P A O E T*. Typing CPAP as
*СРАР* looks exactly right and is a different string: search will not find it, sorting misplaces it, and
a screen reader reads it in the wrong language. If an abbreviation stays in Latin, type it in Latin.
`scripts/check-mixed-script.py` catches this, but it is much easier not to do.

**Quotation marks and apostrophes are your language's own**, whichever marks the English has: German writes
*„…“*, Ukrainian *«…»*. Leave a `"` alone where it is markup: inside `` `r …` `` and `stem:[…]`, and around the
value of `fig-alt="…"`. A name kept in Latin script keeps its own apostrophe (*O'Meara*).

## Long Words, and How to Tell Us Where They May Break

Some of what you translate is not prose on a page: field labels and option names from the **DHIS2
metadata** catalogue are printed onto the data collection sheets — the paper forms filled in at a cot
side — where each has a box of a fixed width. The protocol's drawn figures have such boxes too. The layout
measures your text in the real font and wraps it between words. A language that builds compounds produces
words no box will hold: *Gestationsalter* is already a single token wider than several of the boxes it
appears in.

**Such a word is divided for you, and only where it fits in no other way.** It breaks at the join of a
compound where the second part is a word of your language's texts by itself, *Infektions-datum*, and
otherwise where your language's hyphenation patterns allow a break. These are the patterns that TeX uses;
Nepali and Hebrew have none, so their words are divided only where you say so. The build prints each word
it has divided in this way.

**Where that division is wrong, you say where the word may divide, by putting a soft hyphen at each
point.** The patterns know letters and not the parts of a word, so for a rare compound they can suggest a
break in the middle of a part. A soft hyphen is the invisible character U+00AD, and it is a hint rather
than a hyphen: nothing is drawn where you put it. If the word fits, it is simply not used. If the word has
to break, it breaks at one of the points you marked and a real hyphen appears there — never anywhere else.

- **Type it** by adding it once to *Special characters* in your Weblate profile — the row of characters
  above the editing box is built from that setting plus per-language punctuation, so a soft hyphen is
  there only if you put it there. Otherwise paste one. It is invisible wherever you type it, which is
  expected; Weblate will show the string as changed although it looks identical.
- **Mark every plausible point**, not just one: `Gestations­alter`, `Antibiotika­kategorie`. The
  layout picks whichever fits and ignores the rest, so more points give it more room and cost nothing.
- **If a word must not be divided at all, say so in a comment on the string.** A clinical term split
  across a line can be misread, and that judgement is yours. The text then has to become shorter, or its
  box wider.
- **They are never wrong in a string that does not need them.** A marked word that always fits behaves
  exactly as an unmarked one.

If a word cannot be made to fit even with a break in it, the build stops and says which string
and which box — it does not quietly print text running off the edge of the form, which is what the
previous generation of this tooling did for years. So an over-long label comes back to you as a question
rather than shipping as a defect.

Two things this is **not**. It is not hyphenation of the running text — the protocol and the reports set
their own text and need nothing from you. And it is not a way to force a line break: it only ever offers
one.

## Review

Review is enabled on this project. A string you save is *translated*; a reviewer then marks it
*approved*. Both states are visible in the sidebar, and `state:translated` as a search is exactly the
queue of work awaiting review in your language — worth bookmarking if you review.

**Every language has a reviewer team, and some of them have no members yet** — the project page shows
which, and it is the only place that can tell you, because it changes. Where yours is empty your
translations land and are used without a second reader. That is a reason to flag anything you were unsure
about in a comment rather than to hesitate over saving it — an uncertain translation with a comment is far
more useful than a confident one without.

**To reach the reviewer for your language**, comment on the string and `@`-mention them; the *Editors —
&lt;Language&gt;* team on the project page is who that is. For anything not about a particular string,
**NeoIPC-Support@charite.de** reaches the maintainers.

### If You Review

**Do not approve your own translation.** Saving it is your contribution; approving it is a second
person's judgement, and one person cannot be both. Weblate will let you — no permission expresses "not
your own work" — so it is a convention rather than a control, in the way editorial recusal works in
journals.

Where you are the only editor for your language, your own translations stay *translated* and wait. That
is the honest state: it says nobody has read this yet, which is true, and it is more useful than an
approval meaning only that you approved of yourself. If a second reader appears later, the queue is
exactly the strings still sitting in that state.

The same applies upwards. Someone holding project administration can approve any language, including ones
they cannot read; the convention is that they do not, except for mechanical corrections.

**Comments are the channel for anything that needs a person.** They support `@username` mentions, they
notify, and they stay attached to the string. Do not send translation feedback through a pull request on
GitHub: those are opened by an automation account and the translator who wrote the string will never see
the comment.

**Leave soft hyphens alone.** A metadata string may carry invisible U+00AD marks saying where a long
compound is allowed to divide on the printed collection sheets (see *Long words* above). They render as
nothing, so a translation carrying them looks identical to one that does not — and retyping the word to
"clean it up" removes information the layout depends on, with no visible sign that anything changed.
Judge the wording; the marks are the translator's answer to a layout question, not a typo.

**Strings marked "needs editing" that look like untouched English** are not translations anyone made.
They come from an earlier bulk import and mean nothing has been decided for that string yet. Treat them
as untranslated.

## What Your Translation Is Published Under

**Everything you translate in this project's Weblate components is published under
[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)** — the protocol, the reports, the glossary, the
DHIS2 metadata, and the infectious agents alike. Weblate shows you the contributor agreement before your
first contribution; please read it rather than clicking through, because it says plainly that the name and
e-mail address on your Weblate account become a permanent part of the public git history.

**If you would like to be named in the documents that you improved, tell us**, at
**NeoIPC-Support@charite.de**, and say how your name is to be written; a pseudonym is fine. Artificial
intelligence made the initial translations, and a report in a language that people improved says that they
did. The Reference Report and the Partner Report name them as well. Nobody is named who has not agreed to it,
and no address is ever printed.

- **You may withdraw at any time**, by writing to the same address. We then take your name out of the list, and
  the documents that we make after the next run of the localization and with the next release of the reporting
  image are without it.
- **Some things keep your name all the same:** a document that is printed or passed on, and the history of
  this repository. The list, [`translators.yaml`](../translators.yaml), is as public as the documents.
- **The reports can print names in Latin, Greek, and Cyrillic letters.** If you write yours in another script,
  such as Arabic, Hebrew, or Chinese, please also send us a spelling in one of these, since the reports have
  no fonts for other scripts yet.

Two things that look like exceptions and are worth understanding, because they say something about how
this project thinks:

- **The infectious-agents catalogue is CC BY 4.0 even though the directory it comes from is not.** That
  directory is CC BY-NC-ND 4.0, because it compiles content from LPSN, MycoBank, ICTV, and NHSN under their
  terms, beside ECDC's surveillance protocol and BacDive's strain records, whose terms are no stricter. The
  catalogue is not, and the reason is what the catalogue actually contains: the extraction is limited to the
  names of infectious agents, rank labels such as *Species* and *Genus*, controlled values such as *Unknown*,
  the names and definitions of the reporting groups and the names of the two bacterial properties and their
  values, all in NeoIPC's own words, and the standalone list's header and footer, NeoIPC's own introduction
  and the citations and notices that attribute the sources. None of the upstream descriptions, authorities, or
  per-name references — the material those licences exist to protect — is carried across, and names and
  short phrases are not subject to copyright in any case. (A NoDerivatives term could not have governed it
  regardless: a translation *is* a derivative work, so such a catalogue could not lawfully be translated at
  all, which is its only purpose.)
- **The App catalogue is MIT**, not CC BY 4.0, because it is part of a software interface and is licensed
  with the code it ships in rather than with the surveillance content. It belongs to a different
  repository; the component is in the same Weblate project, so you may well meet it.

One catalogue in this repository is **not** on Weblate at all and is not covered by the above:
`po/antibiotics.<lang>.po`. Its source content carries a NonCommercial term, which is not a free licence
and which Weblate's free hosting does not accept, so it stays here and is translated through a pull
request instead. `CONTRIBUTING.md` says how.

## When Something Is Wrong in the English

Say so — comment on the string, or write to **NeoIPC-Support@charite.de**. Source strings here have been
ambiguous, have contained typos, and in a few cases have been impossible to translate well because they
were assembled from fragments. All of those were found by translators, and fixing the source is better
than every language working around it.
