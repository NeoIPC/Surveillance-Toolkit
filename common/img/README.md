# Shared images

## The NeoIPC logo

| file | lockup | provenance |
|---|---|---|
| `NeoIPC-Logo.svg` | vertical — mark above wordmark | converted from the Illustrator master, then reduced to 12 paths, two brand colours and one stylesheet |
| `NeoIPC-Logo-Horizontal.svg` | horizontal — mark left, wordmark right | converted from the page of the Illustrator master that holds this lockup, in the same form |

These two files are the source of every NeoIPC logo in this repository's documents:

1. **The collection sheets inline the horizontal one.** prawn-svg — which draws every SVG in the published
   PDF — resolves an `<image>` href relative to *the SVG file* rather than to the document embedding it, so
   a referenced logo binds each figure to the directory it happens to sit in. Inlining also keeps a
   generated sheet entirely vector, at any print size.
2. **The protocol's title page places the vertical one.** The build copies the file into each language's
   image directory.
3. **The reports place both as PDF files,** `NeoIPC-Logo.pdf` and `NeoIPC-Logo-Horizontal.pdf` in
   `reports/logos/`, since LaTeX draws no SVG by itself and the reporting service ships that directory with
   the reports. `python scripts/build-logo-pdfs.py` writes them from the files here, and a test fails while
   they differ.

Colours are the brand's two, **`#0083c1`** and **`#ff9015`**, applied through the classes `brand-blue`
and `brand-orange`. The converted artwork carried `#0083c2` / `#ff9016`, a rounding artifact of the
colour conversion, normalised to the exact brand values rather than kept.

**A consumer must define those two classes.** The inlined paths carry the class names and no fill of
their own, so a document that inlines the artwork without the rules renders the logo in the default
fill — black — and says nothing about it. That is not hypothetical; it happened the first time.

### The proportions and the free space are the master's

The spacing between the logo's elements and their proportions are not ours to alter. The horizontal file
holds the coordinates of the master's page as they are, read from its drawing operators, and a group moves
the artwork to the edge of the view box.

The master draws each letter of the wordmark twice, one copy exactly on the other. The files here hold one
copy: a second changes no shape, but paints the soft edges twice, so the wordmark looks bolder on a screen.

The master's page leaves free space around the logo. The vertical file keeps that page as its view box,
while the horizontal one ends at the artwork, since the sheets place the mark itself. For the reports,
`build-logo-pdfs.py` gives the horizontal logo its page back, so a width in a report's LaTeX is the width
of the page with the free space, not of the mark: 78 % of it is the horizontal mark, 69 % the vertical one.

### Size

Each lockup has a minimum size below which it is not legible, and generated sheets place the horizontal
one comfortably above it, at 42 mm. The minima are a brand requirement rather than a typographic
judgement — check them before changing `LOGO_W` in `scripts/build-collection-sheets.py` or the width of a
logo in a report.

## The European Union emblem

`EU-Emblem.svg` is drawn from the European Union's own description of its emblem, not converted from one
of its bitmaps: a rectangle one and one-half times its height H, twelve upright five-pointed stars
centred on the circle of radius H/3 about the centre, each star inscribed in a circle of radius H/18. The
view box is 270 by 180 units, so H is 180, the stars' circle has radius 60 and each star radius 10 —
whole numbers of the description — and the file alone, opened in any viewer, shows the emblem. The
colours are the description's two, **`#003399`** and **`#ffcc00`**, applied through the classes `eu-blue`
and `eu-yellow`, which a consumer must define as it must the brand's.

The reports place the emblem as `EU-Emblem.pdf` in `reports/logos/`, 1.01 cm high — a hair above the
centimetre, so no rounding in a PDF's numbers draws it below one — as they place the NeoIPC logos and for
the same reason; `python scripts/build-logo-pdfs.py` writes it from this file, and a test fails while it
differs. The PDF's own header carries the notice that the emblem is governed by the EU's own conditions
of use for its flag and emblem, not by this repository's licence.
