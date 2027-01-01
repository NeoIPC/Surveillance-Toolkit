# Hyphenation Patterns

Where the words of a language may divide: the pattern files with which TeX, and its package babel, hyphenate it.
`scripts/build-collection-sheets.py` reads them for the collection sheets and the protocol's drawn figures, where a word
that is wider than its box has to divide. [How it uses them](../../docs/data-collection-sheet-generation.md) stands with
the generator's design: a translator's own mark comes first, then the join of a compound, then these patterns.

| file | language | licence |
| --- | --- | --- |
| `hyph-af.tex` | Afrikaans | MIT |
| `hyph-de-1996.tex` | German, in the spelling of 1996 | MIT |
| `hyph-el-monoton.tex` | Greek, with the single accent | MIT or LPPL |
| `hyph-es.tex` | Spanish | MIT |
| `hyph-et.tex` | Estonian | MIT or LPPL |
| `hyph-fr.tex` | French | MIT |
| `hyph-it.tex` | Italian | MIT or LPPL |
| `hyph-lt.tex` | Lithuanian | MIT |
| `hyph-nl.tex` | Dutch | MIT |
| `hyph-sv.tex` | Swedish | LPPL 1.2 or later |
| `hyph-tr.tex` | Turkish | LPPL 1 or later |
| `hyph-uk.tex` | Ukrainian | MIT or LPPL |

They are copies, byte for byte, of the files of [hyph-utf8](https://github.com/hyphenation/tex-hyphen)
(`hyph-utf8/tex/generic/hyph-utf8/patterns/tex/`), taken on 2026-12-30. Each names its authors and its licence in its
head. **Do not edit one:** the LaTeX Project Public License (LPPL) asks that a changed file says so, and an edit would be
lost with the next copy. A word that comes out wrong is marked by its translator, with a soft hyphen in the string.

The project has no patterns for Nepali and none that divide a Hebrew word, so a word of theirs divides only where its
translator has marked it. A language that joins the protocol brings its file along, which a test asks for; one whose file
is named after more than the language, as the German one is, also gets a line in `HYPHENATION` in the generator.
