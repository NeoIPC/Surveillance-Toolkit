#!/usr/bin/env python3
"""Regression test for build-collection-sheets.py: it runs the generator and inspects what it wrote.

Three properties the design of record names as checks, all of which were run by hand until now — which
means each held on the last day somebody remembered to look, and says nothing about today.

**Every sheet fits one page.** This is the generator's own gate and the reason it measures text at all,
so it has to be exercised without `--allow-overflow`: that switch still reports the failure and still
exits non-zero, but a test that passes it would be asserting the escape hatch rather than the rule.
Counting pages in the compiled document cannot substitute — every element is placed out of flow, so
content past the bottom edge is clipped rather than paginated, and the page count is one either way.

**Regenerating produces identical bytes.** The reviewable property is that a maintainer can open a
generated file and read it, and that rests on the generator carrying no hidden state — no set iteration
order, no dictionary ordering, no clock. A generator that fails this has a defect whether or not anyone
would have noticed, which is why the same property is demanded of the PDF engine and why one taking its
document ID from the wall clock was disqualified.

**The house style holds.** Semantic ids, presentation in classes, integer coordinates on one grid, no
transforms, no editor namespace. These are what make the output readable rather than merely correct, and
they are exactly the things a later change makes no noise about breaking.

A localized run is covered too, and deliberately with German — the one target language whose catalogue is
committed here, so the test needs no network and no fixture of its own.
"""

from __future__ import annotations

import csv
import importlib.util
import os
import re
import shutil
import subprocess
import sys
import xml.etree.ElementTree as ET

import polib
from pathlib import Path

import pytest

REPO = Path(__file__).resolve().parent.parent
GENERATOR = REPO / "scripts" / "build-collection-sheets.py"
SVG_NS = "http://www.w3.org/2000/svg"
XML_NS = "http://www.w3.org/XML/1998/namespace"
# Six reporting sheets and the progress chart. The chart is one of the family rather than a thing beside
# it: same generator, same page furniture, same one-page rule -- turned on its side.
SHEETS = 7


def generator_module():
    """Import the generator so a function can be exercised directly rather than through the CLI.

    Needed because the file name carries hyphens, which `import` cannot spell. Used for the properties
    that no rendered file can show -- what mirroring does to a landscape page, above all, since no
    right-to-left catalogue is committed here to render one from.
    """
    spec = importlib.util.spec_from_file_location("build_collection_sheets", GENERATOR)
    module = importlib.util.module_from_spec(spec)
    # Registered BEFORE it is executed: `@dataclass` resolves a field's annotation by looking its own
    # module up in sys.modules, so a module that is not there yet fails while defining `Field`.
    sys.modules[spec.name] = module
    spec.loader.exec_module(module)
    return module


def generate(out: Path, *extra: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, str(GENERATOR), "--out", str(out), *extra],
        capture_output=True, text=True, encoding="utf-8", cwd=REPO,
    )


SKELETONS = REPO / "doc" / "protocol" / "figures"


def sheet_files(directory: Path, extension: str = "svg") -> list[Path]:
    """The forms, excluding everything else the same run writes into the same place.

    A culture's image directory holds every image the protocol needs, so a run also leaves the AWaRe
    badges and the figures that are DRAWN rather than derived there. Neither is a sheet -- no page, no
    grid, no printed form -- and matching them here would judge them against rules written for something
    else: a decision flow is arrows, so it is path soup by construction.

    Which files those are is derived rather than listed: a drawn figure is one whose skeleton is in
    doc/protocol/figures, so the title page and the watermark drop out of these tests when they arrive
    without anyone remembering to exclude them.
    """
    drawn = {path.name for path in SKELETONS.glob("*.svg")}
    return sorted(path for path in directory.glob(f"NeoIPC-Core-*.{extension}")
                  if path.with_suffix(".svg").name not in drawn)


def figure_files(directory: Path) -> list[Path]:
    """The drawn figures a run produced, matched to the skeletons they came from."""
    drawn = {path.name for path in SKELETONS.glob("*.svg")}
    return sorted(path for path in directory.glob("*.svg") if path.name in drawn)


def chrome_at(directory: Path, **localized: dict[str, str]) -> Path:
    """A copy of the figure strings, with whatever localized siblings the caller asks for beside it.

    What matters is what is NOT beside it. `common/figure-strings.<lang>.yaml` is po4a output and
    gitignored, so it is absent on a clean checkout and present on a machine where the pipeline has run --
    and the generator lays it over the source wherever it finds one. A test reading the repository's own
    copy therefore measures a different thing in the two places, and a run can be green on one and red on
    the other with nothing saying which was which. Copying into a directory the test owns pins it.
    """
    directory.mkdir(parents=True, exist_ok=True)
    source = directory / "figure-strings.yaml"
    source.write_bytes((REPO / "common" / "figure-strings.yaml").read_bytes())
    for language, overrides in localized.items():
        # newline pinned: Path.write_text translates to os.linesep otherwise, and this repository's files
        # are LF everywhere. A fixture is still a file the hygiene rules apply to.
        (directory / f"figure-strings.{language}.yaml").write_text(
            "".join(f'{key}: "{value}"\n' for key, value in overrides.items()),
            encoding="utf-8", newline="\n")
    return source


@pytest.fixture(scope="module")
def english(tmp_path_factory: pytest.TempPathFactory) -> Path:
    out = tmp_path_factory.mktemp("sheets-en")
    result = generate(out)
    assert result.returncode == 0, f"the generator failed:\n{result.stdout}\n{result.stderr}"
    return out


def test_every_sheet_fits_one_page(english: Path) -> None:
    """No --allow-overflow, so this is the real gate rather than the escape hatch."""
    assert len(sheet_files(english)) == SHEETS
    assert len(sheet_files(english, "typ")) == SHEETS


def test_a_localized_run_fits_too(tmp_path: Path) -> None:
    """German LABELS, which is the compounding language most likely to overflow.

    The chrome is pinned to the English source so this measures the same thing everywhere. That makes it
    a narrower claim than the name suggests, and deliberately so: the labels come from
    `po/metadata.de.po`, which is committed, while the German chrome is po4a output that a clean checkout
    does not carry. The localized chrome has its own gate, and it is not here -- the protocol build runs
    po4a and then generates a sheet per culture, where an overflow fails the build. What that gate rests
    on is worth knowing: po4a writes a culture's protocol only above its `--keep` threshold, so a
    language whose translation fell below it would stop being discovered, and the gate would go quiet
    rather than red.
    """
    out = tmp_path / "de"
    result = generate(out, "--language", "de", "--strings", str(chrome_at(tmp_path / "chrome")))
    assert result.returncode == 0, f"the German sheets do not fit:\n{result.stdout}\n{result.stderr}"
    assert len(sheet_files(out)) == SHEETS


def test_localized_chrome_reaches_the_page_and_is_measured(tmp_path: Path) -> None:
    """The words the FORM says must arrive on the page, and be measured when they do.

    Both halves have already failed here in the way that reads as success. An earlier version keyed this
    text with a context appearing in no catalogue of this repository, so every localized run emitted
    English chrome while reporting that it had localized; and text placed without being measured overruns
    its box with nothing to say so. Exercised through a fixture rather than a real catalogue because
    po4a's output is not committed, and this has to hold on any checkout.
    """
    out = tmp_path / "de"
    plain = chrome_at(tmp_path / "plain", de={"boolean_yes": "Jawohl"})
    result = generate(out, "--language", "de", "--strings", str(plain))
    assert result.returncode == 0, f"the fixture chrome does not fit:\n{result.stdout}\n{result.stderr}"
    assert "Jawohl" in (out / "NeoIPC-Core-BSI-Sheet.svg").read_text(encoding="utf-8"), (
        "the localized chrome never reached the page, so the run emitted English while reporting that it "
        "had built a German sheet")

    huge = chrome_at(tmp_path / "huge", de={"boolean_yes": "Ja" * 200})
    refused = generate(tmp_path / "de-huge", "--language", "de", "--strings", str(huge))
    assert refused.returncode != 0, ("a chrome string far wider than its row was accepted, so localized "
                                     "chrome is placed without being measured")
    # Named rather than merely non-zero: a build can exit 1 for reasons that have nothing to do with the
    # string under test, and that failure would read exactly like this one.
    assert "JaJa" in refused.stdout + refused.stderr, (
        f"the build failed without naming the chrome string, so this proves nothing about measurement:"
        f"\n{refused.stdout}\n{refused.stderr}")


def test_glossary_terms_reach_the_page_from_the_catalogue(tmp_path: Path) -> None:
    """The terms print in the language although no other tool has written a localized glossary.

    The protocol build runs po4a and not the writer of `glossary.<lang>.yaml`, so a generator that waits
    for that file draws the English terms there and the translated ones on a machine where the pipeline has
    run. The sibling this writes is stale on purpose: a file left behind by an earlier run must decide
    nothing. The catalogue is the test's own, since the committed one is Weblate's to change.
    """
    po = tmp_path / "po"
    po.mkdir()
    (po / "metadata.de.po").write_bytes((REPO / "po" / "metadata.de.po").read_bytes())
    terms = {"h2020_funding_statement": "Gefördert von der Prüfstelle.", "watch": "Überwacht", "mrsa": "XRSA"}
    catalogue = polib.pofile(str(REPO / "po" / "glossary.pot"))
    for entry in catalogue:
        entry.msgstr = terms.get(entry.msgctxt, "")
    catalogue.save(str(po / "glossary.de.po"))
    glossary = tmp_path / "glossary.yaml"
    glossary.write_bytes((REPO / "glossary.yaml").read_bytes())
    (tmp_path / "glossary.de.yaml").write_text(
        "".join(f'{key}: "stale"\n' for key in terms), encoding="utf-8", newline="\n")

    out = tmp_path / "de"
    run = ("--language", "de", "--strings", str(chrome_at(tmp_path / "chrome")),
           "--glossary", str(glossary), "--po", str(po))
    result = generate(out, *run)
    assert result.returncode == 0, f"{result.stdout}\n{result.stderr}"

    def words(name: str) -> str:
        return " ".join(" ".join(ET.parse(out / name).getroot().itertext()).split())

    assert terms["h2020_funding_statement"] in words("NeoIPC-Core-Title-Page.svg"), (
        "the title page prints the funding statement in English though its translation is in the catalogue")
    assert "Ü" in words("AWaRe-Watch.svg"), "the badge draws the initial of the English category"
    assert "XRSA/VRE" in words("NeoIPC-Core-BSI-Sheet.svg"), (
        "the resistance row must take the terms that are translated and keep the English of the others")

    # A language that nobody has translated a term into prints the English ones.
    (po / "glossary.de.po").unlink()
    result = generate(out, *run)
    assert result.returncode == 0, f"{result.stdout}\n{result.stderr}"
    assert "European Union's Horizon 2020" in words("NeoIPC-Core-Title-Page.svg")


def test_regenerating_produces_identical_bytes(english: Path, tmp_path: Path) -> None:
    again = tmp_path / "again"
    assert generate(again).returncode == 0
    first = {p.name: p.read_bytes() for p in english.iterdir() if p.is_file()}
    second = {p.name: p.read_bytes() for p in again.iterdir() if p.is_file()}
    assert first.keys() == second.keys()
    differing = sorted(name for name in first if first[name] != second[name])
    assert not differing, (f"{len(differing)} file(s) differ between two runs over unchanged inputs, so "
                           f"the generator carries hidden state: {differing}")


@pytest.mark.parametrize("pattern, what", [
    (r'transform="matrix\(', "a transform matrix"),
    (r'\sstyle="', "per-element styling instead of a class"),
    (r'xmlns:(inkscape|sodipodi|serif)', "an editor's namespace"),
    (r'<path\b', "path soup where a rect or a line is meant"),
])
def test_house_style(english: Path, pattern: str, what: str) -> None:
    """Read one sheet the way a maintainer would, and refuse what makes that impossible.

    The logo is excluded: it is real artwork inlined as a <symbol>, so its paths are drawing rather than
    a generator's laziness. Everything after it is the generator's own output.
    """
    offenders = []
    for sheet in sheet_files(english):
        body = sheet.read_text(encoding="utf-8").split("</symbol>", 1)[-1]
        if re.search(pattern, body):
            offenders.append(sheet.name)
    assert not offenders, f"{what} in {offenders}"


def test_the_logo_carries_its_fills_where_a_stylesheet_may_not_reach(english: Path) -> None:
    """The mark must not depend on a document stylesheet reaching inside a <symbol>.

    Renderers disagree about whether it does, and Inkscape does not apply it -- so a mark styled by class
    alone opens black there, with nothing to say so. prawn-svg and browsers do apply it, which is why
    every sheet rendered so far has a coloured logo and why this cannot be caught by looking at one.
    The colours come from the generator rather than being restated here, so the two cannot drift.
    """
    fills = generator_module().Logo.FILLS
    for sheet in sheet_files(english):
        symbol = ET.fromstring(sheet.read_text(encoding="utf-8")).find(f"{{{SVG_NS}}}symbol")
        assert symbol is not None, f"{sheet.name} inlines no logo"
        classed = [el for el in symbol.iter() if el.get("class") in fills]
        assert classed, f"{sheet.name}: the inlined logo carries no brand class at all"
        unpainted = [el.get("class") for el in classed if el.get("fill") != fills[el.get("class")]]
        assert not unpainted, (f"{sheet.name}: {len(unpainted)} logo path(s) state their colour only as a "
                               f"class, so they render black wherever the stylesheet is not applied")


TYPST_FONTS = ("--font-path", str(REPO / "common" / "fonts"), "--ignore-system-fonts")


def typst_binary() -> str:
    """Typst, or a skip -- except on a runner, where its absence is a failure.

    A developer who has not installed it should not be blocked; a runner without it must not report a
    green gate for a check that never ran. That asymmetry is the whole point, and it is the failure mode
    this suite has already had to write down once elsewhere: a gate that quietly stops running is
    indistinguishable, in the log, from one that passes.

    `--font-path` ADDS to whatever the machine has installed rather than replacing it, so
    `--ignore-system-fonts` is not optional -- without it a face this repository does not ship is answered
    by some other file, chosen silently and differently per machine.
    """
    found = shutil.which("typst")
    if found:
        return found
    if os.environ.get("CI"):
        pytest.fail("typst is missing on this runner, so the form a partner prints is not gated at all")
    pytest.skip("typst is not installed, so the printed form is not exercised here")


def test_the_printed_form_compiles_to_an_accessible_archival_pdf(english: Path, tmp_path: Path) -> None:
    """The half of the layout no SVG can show: what the engine actually draws.

    Three claims, and the first is what makes the others worth having. Every run the emitted document
    places carries its own measured width and checks it against `measure()`, so a compile that succeeds is
    this generator's ruler agreeing with the engine's -- the disagreement that made the generator adopt a
    shaper at all, and the one thing no rendered SVG would ever reveal.

    Then that the document is one page, taken from Typst's own refusal to export several images without a
    page-number template. It does not catch content running past the bottom edge: everything is `place`d,
    so that is clipped rather than flowing, and the generator's measurement is the gate for it. What it
    catches is a document that gained a page.

    Then that the file really declares PDF/A-2a and PDF/UA-1, read out of its own metadata rather than
    inferred from the flag having been accepted -- an assertion in a document nobody verified is the exact
    thing this project refuses to ship.
    """
    binary = typst_binary()
    sources = sheet_files(english, "typ")
    assert len(sources) == SHEETS, f"only {len(sources)} printable form(s) were emitted"
    for source in sources:
        pdf = tmp_path / f"{source.stem}.pdf"
        built = subprocess.run(
            [binary, "compile", *TYPST_FONTS, "--pdf-standard", "a-2a,ua-1", str(source), str(pdf)],
            capture_output=True, text=True, encoding="utf-8")
        assert built.returncode == 0, (f"{source.name} does not compile, so a width this generator "
                                       f"measured disagrees with what the engine draws:\n{built.stderr}")
        blob = pdf.read_bytes()
        for marker, what in ((b"pdfaid", "PDF/A at all"), (b"part>2", "PDF/A part 2"),
                             (b"conformance>A", "the accessible A conformance level"),
                             (b"pdfuaid", "PDF/UA")):
            assert marker in blob, f"{pdf.name} does not declare {what}, though the export was asked for it"

        page = tmp_path / f"{source.stem}.png"
        single = subprocess.run([binary, "compile", "--format", "png", *TYPST_FONTS, str(source), str(page)],
                                capture_output=True, text=True, encoding="utf-8")
        assert single.returncode == 0, (f"{source.name} is no longer one page:\n{single.stderr}")


def test_coordinates_are_integers_on_one_grid(english: Path) -> None:
    """A fractional coordinate means something bypassed the grid the whole layout is expressed in."""
    fractional: list[str] = []
    for sheet in sheet_files(english):
        body = sheet.read_text(encoding="utf-8").split("</symbol>", 1)[-1]
        fractional += [f"{sheet.name}: {m.group(0)}"
                       for m in re.finditer(r'\b(?:x|y|x1|y1|x2|y2|cx|cy|width|height)="\d+\.\d+"', body)]
    assert not fractional, f"coordinates off the grid: {fractional[:5]}"


# ── The progress chart ──────────────────────────────────────────────────────────────────────────────


def chart(directory: Path) -> str:
    return (directory / "NeoIPC-Core-Patient-Progress-Chart.svg").read_text(encoding="utf-8")


def test_the_patient_band_grows_for_a_long_title_and_the_comments_label_is_refused(tmp_path: Path) -> None:
    """Two runs that recorded glyph coverage and measured nothing.

    The patient block's section title is the same construct as every other section band and sat on the one
    code path that never fitted it, so a longer translation ran out of its band while its siblings wrapped.
    The comments label was gated on height alone. It is refused rather than wrapped, because a comments
    label taking a second line eats the writing space the box exists to provide.
    """
    long_title = ("Angaben zur Patientin oder zum Patienten sowie zur aufnehmenden Abteilung und zu "
                  "den Kennzeichen, die dieses Blatt eindeutig einer Person zuordnen")
    out = tmp_path / "de"
    strings = chrome_at(tmp_path / "chrome", de={"section_patient": long_title})
    result = generate(out, "--language", "de", "--strings", str(strings))
    assert result.returncode == 0, f"the wrapped patient band does not fit:\n{result.stderr}"
    band = ET.fromstring((out / "NeoIPC-Core-BSI-Sheet.svg").read_text(encoding="utf-8"))
    titled = [el for el in band.iter(f"{{{SVG_NS}}}text")
              if (el.text or "").strip() and (el.text or "").strip() in long_title]
    assert len(titled) > 1, "the title did not wrap, so this is no longer exercising the band"
    assert len({el.get("y") for el in titled}) == len(titled), "the wrapped band lines share a baseline"

    wide = chrome_at(tmp_path / "wide", de={"comments": "Bemerkungen " * 30})
    refused = generate(tmp_path / "de-wide", "--language", "de", "--strings", str(wide))
    assert refused.returncode != 0, "a comments label wider than its own box was accepted"
    assert "comments label" in refused.stdout + refused.stderr, (
        f"the build failed without naming the label:\n{refused.stdout}\n{refused.stderr}")


def test_a_layout_naming_metadata_that_does_not_exist_is_refused(tmp_path: Path) -> None:
    """Every one of these resolves by dict lookup or set membership, so a wrong name never raises.

    It stops matching, and the sheet is generated with a boolean drawn the wrong way, a field that should
    have been omitted printed, or a group quietly short of a member. The design reference states that this
    file may not name a field the metadata does not define; nothing enforced it.
    """
    layout = tmp_path / "sheet-layout.yaml"
    layout.write_text(
        (REPO / "common" / "sheet-layout.yaml").read_text(encoding="utf-8")
        .replace("NEOIPC_BSI_AB_TREATMENT", "NEOIPC_BSI_AB_TREATMENTX", 1),
        encoding="utf-8", newline="\n")
    refused = generate(tmp_path / "out", "--layout", str(layout))
    assert refused.returncode != 0, "a layout naming a field the metadata does not define was accepted"
    assert "NEOIPC_BSI_AB_TREATMENTX" in refused.stdout + refused.stderr, (
        f"the build failed without naming the offending code:\n{refused.stdout}\n{refused.stderr}")


def test_every_hand_maintained_svg_is_well_formed_xml() -> None:
    """The artwork is XML, and for as long as nothing parsed it, nothing could say it was not.

    The horizontal logo carried `--` inside a comment, which XML forbids, and shipped that way because
    its one consumer matched it with regexes — a text scan cannot fail on malformed markup. The generator
    now parses the logo it inlines and the skeletons it localizes, so those are enforced by being used;
    this covers the artwork no generator reads, which is where such a defect can sit indefinitely.
    """
    sources = sorted((REPO / "common" / "img").glob("*.svg"))
    sources += sorted((REPO / "doc" / "protocol" / "figures").glob("*.svg"))
    assert sources, "no artwork was found to check, so this asserts nothing"
    for source in sources:
        try:
            ET.parse(source)
        except ET.ParseError as broken:
            raise AssertionError(f"{source.relative_to(REPO)} is not well-formed XML: {broken}") from broken


def test_a_group_whose_slot_is_short_of_a_member_is_refused(tmp_path: Path) -> None:
    """The collapsed row's label names every declared member, whatever the slot actually carried.

    It is one translated sentence with a placeholder per suffix, so it cannot narrow itself to a shorter
    run — dropping a placeholder from a translator's sentence does not leave it grammatical. A slot that
    loses a member would therefore go on printing a question about a resistance category nobody collects
    any more, and the sheet would look right, diff clean and exit 0. Declaring a suffix no field carries
    is the same state seen from the generator's side.
    """
    layout = tmp_path / "sheet-layout.yaml"
    layout.write_text(
        (REPO / "common" / "sheet-layout.yaml").read_text(encoding="utf-8")
        .replace("suffixes: [3GCR, MRSA, VRE]", "suffixes: [3GCR, COLR, MRSA, VRE]", 1),
        encoding="utf-8", newline="\n")
    refused = generate(tmp_path / "out", "--layout", str(layout))
    assert refused.returncode != 0, "a group printing a label for a member the slot does not carry was accepted"
    assert "COLR" in refused.stdout + refused.stderr, (
        f"the build failed without naming the unmatched member:\n{refused.stdout}\n{refused.stderr}")


def test_a_totals_heading_that_spells_the_word_is_refused(tmp_path: Path) -> None:
    """It heads one column of a grid sized for handwriting, and it was the one heading never measured.

    The row-label header is measured into the label column's width; this one was placed centred in a
    column floored at what a person can write a day count in. English `T` and the summation sign fit; a
    language spelling the word does not — and this project's own notes record a German rendering of it as
    the English initial, so lengthening it is a translation waiting to happen rather than a hypothetical.
    """
    strings = chrome_at(tmp_path / "chrome", de={"chart_total": "Gesamt"})
    refused = generate(tmp_path / "de", "--language", "de", "--strings", str(strings))
    assert refused.returncode != 0, "a totals heading wider than its own column was accepted"
    assert "totals heading" in refused.stdout + refused.stderr, (
        f"the build failed without naming the heading:\n{refused.stdout}\n{refused.stderr}")


def test_a_field_the_platform_computes_is_not_printed_as_a_blank(english: Path) -> None:
    """A program rule ASSIGNs total gestation days from the gestational age printed beside it.

    Printing both asks whoever holds the form to multiply weeks by seven and add the days — work the
    platform does, offered as a blank to get wrong, immediately below the field it derives from. The stage
    fields were already excluded this way; the enrolment block was not, so the one computed ATTRIBUTE in
    the model reached the paper.
    """
    labels = re.findall(r'<text[^>]*class="label"[^>]*>([^<]*)</text>',
                        (english / "NeoIPC-Core-Master-Sheet.svg").read_text(encoding="utf-8"))
    gestation = [text for text in labels if "estation" in text]
    assert any("weeks and days" in text for text in gestation), (
        "the authored gestational age field is missing, so this test is measuring the wrong thing")
    assert not [text for text in gestation if "otal" in text], (
        f"a computed field is printed for someone to fill in: {gestation}")


def test_a_field_a_rule_assigns_only_for_some_records_is_printed(english: Path) -> None:
    """The day of life at admission is assigned by a rule for the first two admission types only.

    For a patient transferred in later only a person knows it, so `keep_calculated` keeps it on the sheet
    although a rule computes it for everyone else. Dropping it from that list regenerates the fixture
    without it, so nothing but this assertion would notice the question gone from the paper.
    """
    labels = re.findall(r'<text[^>]*class="label"[^>]*>([^<]*)</text>',
                        (english / "NeoIPC-Core-Master-Sheet.svg").read_text(encoding="utf-8"))
    assert "Admission on day of life" in labels, (
        "the day of life at admission is missing from the sheet, although a person enters it for a "
        "patient transferred in after the day of birth")


def test_the_birth_weight_is_printed_with_its_unit(english: Path) -> None:
    """The sheets print a field's label and nothing else, so the birth weight's unit has to be in it.

    A weight written on paper without its unit does not say whether it is in grams or kilograms.
    """
    labels = re.findall(r'<text[^>]*class="label"[^>]*>([^<]*)</text>',
                        (english / "NeoIPC-Core-Master-Sheet.svg").read_text(encoding="utf-8"))
    assert "Birth weight (g)" in labels, (
        f"the birth weight is printed without its unit: {[t for t in labels if 'eight' in t]}")


def test_the_chart_holds_every_day_count_the_stage_has(english: Path) -> None:
    """The rows must be exactly the stage's day counts -- not a subset that happens to look complete.

    This is the chart's sharpest failure mode and the reason it is derived rather than drawn: a MISSING
    row on a grid looks exactly like a grid. There is no gap, no stray label, no failed measurement and
    nothing for a proof-reader to catch, so a day count added to the stage would simply stop being
    tallied, on paper, silently.

    Compared against the metadata rather than against a list kept here, because a list kept here is the
    same defect one level up. If this goes red because a field was added, that is the test working: put
    the new row on the chart, or record deliberately why a day count is not tallied.
    """
    with (REPO / "metadata" / "common" / "dataElements.csv").open(encoding="utf-8", newline="") as handle:
        expected = {row["code"] for row in csv.DictReader(handle)
                    if row["code"].startswith("NEOIPC_SURVEILLANCE_END_") and row["code"].endswith("_DAYS")}
    module = generator_module()
    # Ids are qualified by the form, because these figures are inlined into one HTML document and an id
    # has to be unique there rather than in its own file.
    ids = set(re.findall(r'<text id="patient-progress-chart-(neoipc-surveillance-end-[a-z0-9-]*-days)"',
                         chart(english)))
    assert {module._slug(code) for code in expected} == ids


def test_the_chart_is_landscape_and_the_sheets_are_not(english: Path) -> None:
    """A month of columns does not fit a portrait page, which is why the page size travels per form."""
    assert 'viewBox="0 0 29700 21000"' in chart(english)
    sheet = (english / "NeoIPC-Core-BSI-Sheet.svg").read_text(encoding="utf-8")
    assert 'viewBox="0 0 21000 29700"' in sheet


def test_the_chart_carries_no_legend(english: Path) -> None:
    """The legend explains a circle and a square. This page has neither, so it would explain nothing.

    Read off the emitted marks rather than declared per form, so a sheet that lost its options would drop
    its legend too instead of printing a key to shapes it no longer has.
    """
    legend = "You can select only one option."
    assert legend not in chart(english)
    assert legend in (english / "NeoIPC-Core-BSI-Sheet.svg").read_text(encoding="utf-8")


def test_the_chart_grid_does_not_grow_with_the_script(english: Path, tmp_path: Path) -> None:
    """Its rows are sized for a HAND, and a hand is taller than the type in any script shipped here.

    That is what makes the grid's height independent of the language -- the 0.68 mm per row a Devanagari
    translation costs every reporting sheet costs the chart nothing. Measured, not assumed: at a label
    size of 300, Noto Sans and Noto Sans Hebrew both want 526 for a row and Noto Sans Devanagari 594, so
    the property holds for any floor at or above 594 and breaks below it. A face for a script with deeper
    marks than Devanagari would turn this red, which is the point of asserting it rather than trusting the
    arithmetic to stay true as fonts are added.
    """
    # A SYNTHETIC Devanagari catalogue, because the committed one carries none. `po/metadata.ne.po` holds
    # 2820 entries and translates none of them, so a run at `--language ne` produces a chart with no
    # Devanagari in it — and this test then compared the English page with itself and passed on any
    # arithmetic at all, including a floor removed entirely. The property is real; the measurement was not.
    po = tmp_path / "po"
    po.mkdir()
    catalogue = polib.pofile(str(REPO / "po" / "metadata.pot"))
    for entry in catalogue:
        # Short on purpose. Every label becomes this, so a long one would overflow the reporting sheets
        # and fail the run for a reason that has nothing to do with what the chart is being asked here.
        entry.msgstr = "सेवा"
    catalogue.save(str(po / "metadata.ne.po"))

    # The chart alone, because this fixture is degenerate in a way no catalogue is: every label becomes
    # the SAME short string, which collapses the answer-column search to its 50 mm minimum on every sheet
    # (a real Nepali run settles the surgical-site sheet at 87.5 mm). A narrow answer column leaves option
    # runs too little width to sit on their label's line, so they take rows of their own and the sheet
    # grows -- the surgical-site sheet then runs 23.5 mm past its margin.
    #
    # That is an artefact of uniform labels and not of the script: a real fully-Devanagari sheet fits.
    # Naming the cause matters, because "Devanagari overflows a sheet" is the wrong lesson to leave here.
    assert generate(tmp_path / "ne", "--language", "ne", "--format", "svg",
                    "--po", str(po), "--sheet", "NEOIPC_STG_SURV_END").returncode == 0
    devanagari = sum(1 for ch in chart(tmp_path / "ne") if "ऀ" <= ch <= "ॿ")
    assert devanagari > 0, "the fixture produced no Devanagari, so the scripts are not being compared"
    pitches = {lang: _grid_pitches(text) for lang, text in
               (("en", chart(english)), ("ne", chart(tmp_path / "ne")))}
    assert pitches["en"] == pitches["ne"], f"the grid changed height with the script: {pitches}"
    assert len(set(pitches["en"])) == 1, f"the grid has more than one row pitch: {sorted(set(pitches['en']))}"


def _grid_pitches(svg: str) -> list[int]:
    """The gaps between the full-width rules, less the four above the grid and the comments box below.

    The left edge comes from the generator rather than being written here: hard-coded, it silently matches
    nothing when the margin changes, and every comparison built on it then passes on two empty lists.
    """
    left = generator_module().MARGIN_X
    ys = sorted({int(m) for m in re.findall(rf'<line class="rule" x1="{left}" y1="(\d+)"', svg)})
    pitches = [b - a for a, b in zip(ys, ys[1:])][4:-1]
    assert pitches, "no grid rows found; the rule that finds them no longer matches the generator's output"
    return pitches


def test_a_heading_that_would_reach_the_logo_is_refused(tmp_path: Path) -> None:
    """The heading and the logo share a horizontal band, and nothing on that path measures.

    A longer translation is drawn straight under the mark. It cannot wrap — a second line would move
    every row on the form down and the one-page rule would then fail somewhere that is not the cause — so
    the build has to refuse it and say which run and by how much.
    """
    strings = chrome_at(tmp_path / "chrome",
                        de={"sheet_heading": "NeoIPC – Kernmodul für sehr untergewichtige "
                                             "und sehr unreife Fruehgeborene"})
    refused = generate(tmp_path / "de", "--language", "de", "--strings", str(strings))
    assert refused.returncode != 0, "a heading long enough to reach the logo was accepted"
    assert "logo" in refused.stdout + refused.stderr, (
        f"the build failed without naming what it collided with:\n{refused.stdout}\n{refused.stderr}")


def test_a_filing_label_that_wraps_gets_a_line_of_its_own(tmp_path: Path) -> None:
    """Two runs at the same baseline print on top of each other, and nothing reports it.

    The chart's filing cells are the one place a wrapped label used to be drawn at a single measured
    baseline inside a row sized for one line. English fits on one line everywhere, so the defect could
    only ever appear in a translation — and it appears as an illegible smear rather than as a build
    failure, which is the combination the fit gate exists to prevent.
    """
    out = tmp_path / "de"
    label = "Monat und Jahr der Erfassung dieses Blattes sowie der Name der Abteilung"
    strings = chrome_at(tmp_path / "chrome", de={"chart_month_year": label})
    result = generate(out, "--language", "de", "--strings", str(strings))
    assert result.returncode == 0, f"the wrapped filing label does not fit:\n{result.stderr}"

    chart = ET.fromstring((out / "NeoIPC-Core-Patient-Progress-Chart.svg").read_text(encoding="utf-8"))
    # Selected by membership rather than by first word: which word a wrapped line begins with is the
    # wrapper's decision, so matching on one would make this test depend on the very thing it measures.
    runs = [el for el in chart.iter(f"{{{SVG_NS}}}text")
            if (el.text or "").strip() and (el.text or "").strip() in label]
    assert len(runs) > 1, "the label did not wrap, so this test is no longer exercising anything"
    baselines = {el.get("y") for el in runs}
    assert len(baselines) == len(runs), (
        f"{len(runs)} lines of the filing label share {len(baselines)} baseline(s), so they overprint")


def test_the_totals_marker_centres_on_the_day_numbers(english: Path) -> None:
    """A symbol among numbers is aligned to their optical centre, not dropped on their baseline.

    U+2211 shares the digits' cap height and reaches 240 thousandths of an em BELOW the baseline, because
    an n-ary operator is drawn about the maths axis. Set on the numbers' own baseline it sags by that
    much. Asserted on the ink rather than on the placement, so it stays true if the marker, the face or
    the size changes -- and it is measurably false without the lift, which is the point of having it.
    """
    module = generator_module()
    svg = chart(english)
    placed = {text: int(y) for y, text in
              re.findall(r'<text class="day(?: [\w-]+)?" x="-?\d+" y="(\d+)">([^<]*)</text>', svg)}
    marker = next(t for t in placed if not t.isdigit())
    # REPO-relative like every other test here. A bare "common/fonts" resolves against the working
    # directory, so this one test errored when pytest was run from scripts/ — and errored rather than
    # failed, which reads as a broken environment instead of a broken test.
    faces = [module.Face(REPO / "common" / "fonts" / f"{stem}-Regular.ttf")
             for stem in ("NotoSans", module.MATH_FONT)]
    typeface = module.Typeface(faces)
    size = module.STYLES["day"].size

    def centre(text: str) -> float:
        top = placed[text]
        return top - max(face.ink_centre(run) for face, run in typeface._runs(text)) * size

    assert abs(centre(marker) - centre("31")) <= 1, (
        f"{marker!r} sits {centre(marker) - centre('31'):.1f} units off the day numbers' optical centre")


def test_the_first_font_named_for_a_text_draws_all_of_it(english: Path) -> None:
    """prawn-svg, which draws the figures in the protocol's PDF, takes the first family and no other.

    A character that this family lacks is an empty box there, whatever the rest of the list holds, and
    nothing reports it: the browser and Typst fall back per character, so the HTML and the printed form
    of the same figure are right. The summation sign on the progress chart is the case in the source.
    """
    module = generator_module()
    fonts = REPO / "common" / "fonts"
    regular = {face.family: face for face in
               (module.Face(fonts / f"{stem}-Regular.ttf") for stem in ("NotoSans", module.MATH_FONT))}
    texts = 0
    for path in sheet_files(english):
        root = ET.fromstring(path.read_text(encoding="utf-8"))
        rules = dict(re.findall(r"^\s*(text|\.[\w-]+) \{ font-family: '([^']+)'",
                                root.find(f"{{{SVG_NS}}}style").text, re.M))
        for element in root.iter(f"{{{SVG_NS}}}text"):
            family = next((rules[f".{name}"] for name in element.get("class", "").split()
                           if f".{name}" in rules), rules["text"])
            lacking = {ch for ch in element.text or "" if not ch.isspace() and not regular[family].has(ch)}
            assert not lacking, f"{path.name}: {element.text!r} is drawn from {family}, which lacks {lacking}"
            texts += 1
    assert texts > 300, f"only {texts} texts were looked at, so the figures were not read"


def test_only_a_text_that_one_later_face_draws_whole_names_it_first() -> None:
    """No order of the families serves a text that mixes faces, and the first one needs no word."""
    module = generator_module()
    fonts = REPO / "common" / "fonts"
    latin, devanagari = (module.Face(fonts / f"{stem}-Regular.ttf") for stem in ("NotoSans", "NotoSansDevanagari"))
    typeface = module.Typeface([latin, devanagari], "ne")
    assert typeface.sole_face("जन्म तौल") is devanagari
    assert typeface.sole_face("जन्म तौल (g)") is None, "a text that mixes both faces was given to one of them"
    assert typeface.sole_face("MRSA") is None
    assert typeface.sole_face("12") is None, "digits are in both faces and belong to the first"
    assert typeface.sole_face(" ") is None
    assert module._css_families(typeface, first=devanagari.family) == "'Noto Sans Devanagari', 'Noto Sans'"
    assert module._css_families(typeface) == "'Noto Sans', 'Noto Sans Devanagari'"


# ── Dividing a word ─────────────────────────────────────────────────────────────────────────────────


def hyphenator_for(language: str, *texts: str):
    module = generator_module()
    stem = module.HYPHENATION.get(language, language)
    return module.Hyphenator(REPO / "common" / "hyphenation" / f"hyph-{stem}.tex", texts)


def divisions(text: str) -> str:
    return text.replace("\u00ad", "-")


@pytest.mark.parametrize("language, word, expected", [
    # What the same files give TeX, less the pieces of fewer than four letters: förloss-nings-rum-met,
    # Da-ten-er-fas-sungs-bo-gen, мер-тво-на-ро-дже-ння, and so on.
    ("sv", "förlossningsrummet", "förloss-nings-rummet"),
    ("de", "Datenerfassungsbogen", "Daten-er-fas-sungs-bogen"),
    ("nl", "Registratieformulier", "Regi-stra-tie-for-mu-lier"),
    ("uk", "мертвонародження", "мертво-на-ро-дження"),
    ("el", "παρακολούθησης", "παρα-κο-λού-θησης"),
    ("lt", "mikroorganizmui", "mikro-or-ga-nizmui"),
])
def test_the_patterns_divide_a_word_as_tex_does(language: str, word: str, expected: str) -> None:
    assert divisions(hyphenator_for(language).mark(word)) == expected


def test_every_language_of_the_protocol_that_has_patterns_ships_them() -> None:
    """TeX has none for Nepali, and a language that joins the protocol should bring its file along."""
    module = generator_module()
    first = (REPO / "po" / "documentation.po4a.cfg").read_text(encoding="utf-8").splitlines()[0]
    assert first.startswith("[po4a_langs]")
    for language in set(first.split()[1:]) - {"ne"}:
        assert hyphenator_for(language).patterns, language
    for path in (REPO / "common" / "hyphenation").glob("hyph-*.tex"):
        assert re.search(r"^% licence:\n%.*(?:MIT|LPPL|any of the following|both these)", path.read_text(encoding="utf-8"), re.M), (
            f"{path.name} does not state a licence that this repository takes")


def test_a_compound_divides_between_its_parts() -> None:
    """The patterns alone would write resistenska-tegori and мертвонаро-дження."""
    swedish = hyphenator_for("sv", "Resistens mot kolistin", "kategori", "ingen avdelning")
    assert divisions(swedish.mark("resistenskategori", joins_only=True)) == "resistens-kategori"
    assert divisions(swedish.mark("avdelningen", joins_only=True)) == "avdelningen", (
        "an ending that is also a word was taken for a part, though neither the front part is a word nor "
        "the patterns divide there")
    ukrainian = hyphenator_for("uk", "живонародження та народження")
    assert divisions(ukrainian.mark("мертвонародження", joins_only=True)) == "мертво-народження", (
        "the patterns permit this division, so the front part need not be a word")


def test_a_word_is_divided_by_hint_then_join_then_pattern_and_only_if_it_must_be() -> None:
    module = generator_module()
    face = module.Face(REPO / "common" / "fonts" / "NotoSans-Regular.ttf")
    typeface = module.Typeface([face], "sv", hyphenator_for("sv", "resistens", "kategori"))
    plain = module.Typeface([face], "sv")
    word, size = "resistenskategori", 300
    whole = round(typeface.width(word, size)) + 1
    parts = round(typeface.width("resistens-", size)) + 1

    assert typeface.wrap(f"en {word}", size, whole) == ["en", word], "a word that fits a line was divided"
    assert not typeface.hyphenated
    assert typeface.wrap(word, size, parts) == ["resistens-", "kategori"]
    assert typeface.hyphenated == {word}
    assert plain.wrap(word, size, parts) == [word], "a word was divided without patterns or a mark"

    marked = "resi\u00adstenskategori"
    assert typeface.wrap(marked, size, whole - 2)[0] == "resi-", "the translator's mark was not the only place"

    room = module.Typeface([face], "sv", hyphenator_for("sv", "förlossnings", "rummet"))
    narrow = round(room.width("förlossnings-", size))
    assert room.wrap("förlossningsrummet", size, narrow + 1) == ["förlossnings-", "rummet"]
    assert room.wrap("förlossningsrummet", size, narrow - 1)[0] == "förloss-", (
        "a part wider than the line was not divided by the patterns")


def test_a_run_names_the_words_it_divided(tmp_path: Path) -> None:
    """Nobody has marked them, so somebody who reads the language should look at them."""
    long = "Säuglingsintensivstationsaufnahmebesprechung"
    strings = chrome_at(tmp_path / "chrome", de={"decision_not_admitted": f"{long} und Besprechung"})
    result = generate(tmp_path / "de", "--language", "de", "--strings", str(strings))
    figure = (tmp_path / "de" / "NeoIPC-Core-Decision-Flow.svg")
    assert result.returncode == 0, result.stderr
    notes = [line for line in result.stdout.splitlines() if line.startswith("note: divided by")]
    assert notes and all("NeoIPC-Core-Decision-Flow.svg: Säuglings" in line for line in notes), result.stdout
    assert long not in figure.read_text(encoding="utf-8"), "the word is still whole in the figure"

    none = generate(tmp_path / "none", "--language", "de", "--strings", str(strings),
                    "--hyphenation", str(tmp_path / "nowhere"))
    assert none.returncode != 0 and "decision-flow-not-admitted" in none.stderr, (
        "the same text fitted without patterns, so the first half of this test shows nothing")


# ── The AWaRe badges ────────────────────────────────────────────────────────────────────────────────
#
# Exercised through the functions rather than through rendered files, and deliberately: what the committed
# glossaries say is their translators' business, and in most languages the letters come out as A, W and R,
# so a test reading the output could pass whether or not the derivation worked at all.


def badge_rules(letters: dict | None = None):
    """The real layout rules, with an optional per-language letter override written in."""
    module = generator_module()
    rules = module.LayoutRules(REPO / "common" / "sheet-layout.yaml")
    if letters is not None:
        rules.badge_letters = letters
    return rules


@pytest.mark.parametrize("term, language, expected, why", [
    ("Precaución", "es", "P", "WHO's own Spanish for Watch, whose badge reads P and not W"),
    ("Access", "en", "A", "the untranslated case"),
    ("ihtiyat", "tr", "İ", "Turkish capitalises i with its dot; the Unicode default gives a plain I"),
    ("ihtiyat", "en", "I", "and the same word in a language without that rule keeps the plain capital"),
    ("पहुँच", "ne", "प", "Devanagari is caseless, so the initial comes back exactly as written"),
    ("किताब", "ne", "कि", "a vowel sign belongs to the consonant it is written on, so both come"),
])
def test_a_badge_letter_is_the_category_initial(term, language, expected, why) -> None:
    """The letter is derived from the glossary term, upper-cased in that language's own rules."""
    module = generator_module()
    # The other categories carry a DECOY whose initial is none of the expected answers. With the same term
    # under every key, the derivation of the key from the category was unexercised: hard-coding `watch`
    # left all six cases green while emitting W for Access and Reserve against the real glossary.
    glossary = {"watch": term, "access": "Zugang", "reserve": "Zurückhaltung"}
    letter = module.badge_letter("Watch", glossary, badge_rules(), language)
    assert letter == expected, f"{why}: {term!r} in {language} gave {letter!r}, not {expected!r}"
    assert module.badge_letter("Access", glossary, badge_rules(), language) == "Z", (
        "the category did not decide which glossary term was read")


def test_a_recorded_letter_overrides_the_derived_one() -> None:
    """The escape hatch for a language whose badge letter is not its category's initial.

    The term and the override deliberately begin with different letters, so the two branches cannot both
    be satisfied by the same answer -- which is what a `Gwylio`/`G` pair would have done, passing whether
    the override was consulted or not.
    """
    module = generator_module()
    glossary = {"watch": "Ychwanegol"}
    rules = badge_rules({"cy": {"Watch": "G"}})
    assert module.badge_letter("Watch", glossary, rules, "cy") == "G", "the recorded letter must win"
    assert module.badge_letter("Watch", glossary, rules, "en") == "Y", "and reach no other language"


def test_a_category_with_no_glossary_term_fails() -> None:
    """Falling back to the English word would hide a terminology gap behind a plausible badge."""
    module = generator_module()
    with pytest.raises(LookupError, match="glossary term"):
        module.badge_letter("Watch", {}, badge_rules(), "de")


def test_a_letter_too_wide_for_its_circle_is_refused() -> None:
    """The failure a derived initial can actually produce, and the reason the fit is measured.

    `Ш` is nearly twice the width of `W`, and a badge printed 20 units across has nothing to absorb that
    with. Asserted against a real face rather than a nominal width, so it stays true as fonts change --
    and paired with a letter that must PASS, since a check that refuses everything would also be green.
    """
    module = generator_module()
    face = module.Typeface([module.Face(REPO / "common" / "fonts" / "NotoSans-Bold.ttf")])
    fits = module.Badge("Watch", "W", "#fff", "#000", "AWaRe Watch")
    assert module.badge_overflow(fits, face) is None, "a Latin capital must fit its own badge"
    wide = module.Badge("Watch", "MMMM", "#fff", "#000", "AWaRe Watch")
    assert module.badge_overflow(wide, face) is not None, "a letter wider than the disc must be refused"


def test_the_badge_set_comes_from_the_metadata(english: Path) -> None:
    """One badge per AWaRe category the metadata defines -- so WHO's fourth costs no code change."""
    with (REPO / "metadata" / "common" / "antibiotics" / "NeoIPC-Antibiotic-AWaRe-Groups.csv").open(
            encoding="utf-8", newline="") as handle:
        categories = {row["category"] for row in csv.DictReader(handle)}
    written = {p.stem.removeprefix("AWaRe-").replace("-", " ") for p in english.glob("AWaRe-*.svg")}
    assert written == categories, f"badges {written} do not match the categories {categories}"


def test_a_badge_names_no_font_the_repository_does_not_ship(english: Path) -> None:
    """A family the renderer cannot resolve does not fail: prawn-svg draws the text in the document's
    fallback face instead, so a badge naming one comes out in the protocol's serif and nothing says so."""
    for badge in sorted(english.glob("AWaRe-*.svg")):
        body = badge.read_text(encoding="utf-8")
        assert "Arial" not in body and "sans-serif" not in body, f"{badge.name} names a font we do not ship"
        assert "Noto Sans" in body, f"{badge.name} does not name the family it was measured in"


def test_mirroring_reflects_a_page_about_its_own_width() -> None:
    """A landscape page must be mirrored about 29700, not about whatever the portrait sheets use.

    The whole point of the page size travelling with the form. Mirroring the chart about the portrait
    width would put most of it at a negative coordinate -- off the page, clipped, and reported by nothing,
    since `place` neither reflows nor complains. Exercised directly because no right-to-left catalogue is
    committed here, so no rendered file can reach this path.
    """
    module = generator_module()
    page_w = module.LANDSCAPE[0]
    shapes = [module.Text(28000, 500, "x", "label"), module.Box(28000, 500, 900, 100, "band"),
              module.Line(1000, 500, 28700, 500, "rule"), module.Dot(28000, 500, 130)]
    mirrored = module.mirror(shapes, page_w)

    # The exact reflected coordinates, not a range. Asserting only that everything stayed on the page and
    # that mirroring twice is the identity looks like two independent checks and is neither: every input
    # here is already on the page, and the identity holds for any involution including doing nothing at
    # all. Both survive `mirror` returning its argument unchanged, and both survive dropping the width
    # subtraction that makes a box reflect about its far edge rather than its near one.
    text, box, line, dot = mirrored
    assert text.x == page_w - 28000, "a run's anchor is its other end after mirroring"
    assert box.x == page_w - 28000 - 900, "a box reflects about its far edge, so its width comes off too"
    assert (line.x1, line.x2) == (page_w - 1000, page_w - 28700), "both ends of a rule move"
    assert dot.cx == page_w - 28000, "a mark's centre is a point, so no width is subtracted from it"

    assert module.mirror(mirrored, page_w) == shapes, "mirroring twice is not the identity"


# ── The figures that are drawn rather than derived ──────────────────────────────────────────────────
#
# A sheet's layout is computed from the metadata; the decision flow's is a design somebody settled and
# checked in. So what is gated here is the other half: that each label is resolved for the culture, that
# it is MEASURED into the box its own group declares, and that the two ways this can go wrong are build
# failures rather than a figure that quietly prints a placeholder or overruns a box.


def test_a_drawn_figure_is_written_and_holds_no_placeholder(english: Path) -> None:
    """Every `{key}` has become a string, including in the title and description a screen reader reads."""
    figures = figure_files(english)
    assert figures, "the run produced no drawn figure at all"
    for figure in figures:
        body = figure.read_text(encoding="utf-8")
        assert not re.search(r"\{\w+\}", body), f"{figure.name} still carries an unresolved placeholder"
        tree = ET.parse(figure)
        for tag in ("title", "desc"):
            element = tree.getroot().find(f"{{{SVG_NS}}}{tag}")
            assert element is not None and (element.text or "").strip(), \
                f"{figure.name} has no <{tag}>, so an inlined copy of it is an unlabelled graphic"


def test_every_label_fits_the_box_its_own_group_declares(english: Path) -> None:
    """The property the template trades a layout engine for.

    Re-measured here rather than trusted: the generator asserts it while writing, so a test that only
    re-read the file would be asking the same code the same question. This asks the geometry instead --
    every line's width against the region the group's own shape gives it, and the block's height against
    what is left of that region under any mark.
    """
    module = generator_module()
    fonts = REPO / "common" / "fonts"
    faces = {(bold, italic): module.Typeface(
        [module.Face(fonts / f"NotoSans-{module._variant('NotoSans', bold, italic)}.ttf")], "en")
        for bold in (False, True) for italic in (False, True)}
    for figure in figure_files(english):
        root = ET.parse(figure).getroot()
        sheet = module.Stylesheet(root.find(f"{{{SVG_NS}}}style").text)
        for group in root.iter(f"{{{SVG_NS}}}g"):
            label = group.find(f"{{{SVG_NS}}}text")
            if label is None:
                continue
            style = sheet.style_of(label)
            fit = module.region_of(group)
            face = faces[style.face]
            lines = [span.text or "" for span in label]
            assert lines, f"{group.get('id')} has no line in it at all"
            for line in lines:
                width = face.width(line, style.size)
                assert width <= fit.width, (
                    f"{group.get('id')}: {line!r} draws {width:.0f} in a box of {fit.width}")
            assert len(lines) <= fit.capacity(style), (
                f"{group.get('id')}: {len(lines)} lines in a box holding {fit.capacity(style)}")


def test_a_drawn_figure_names_the_faces_the_culture_is_measured_in(english: Path) -> None:
    """The one thing a skeleton cannot state for itself, because it does not know the culture.

    A figure that kept the skeleton's single family would draw a Nepali label in a face carrying no
    Devanagari -- and prawn-svg answers an unresolvable family with the document's own fallback, so the
    result is a readable line in the wrong script rather than anything that reports itself.
    """
    for figure in figure_files(english):
        css = ET.parse(figure).getroot().find(f"{{{SVG_NS}}}style").text
        assert "Noto Sans" in css
        assert "sans-serif" not in css, f"{figure.name} names a generic family, which resolves to Helvetica"


def test_a_line_is_not_separated_from_the_next_by_rendered_whitespace(english: Path) -> None:
    """Indenting inside a <text> is not cosmetic: whitespace between tspans is drawn content in SVG, so
    it puts a stray space into the text a screen reader reads and anything extracting the figure gets."""
    for figure in figure_files(english):
        for label in ET.parse(figure).getroot().iter(f"{{{SVG_NS}}}text"):
            if len(label) == 0:
                continue        # its own words, which the pass-through test checks instead
            assert not (label.text or "").strip(), \
                f"{figure.name}: a wrapped label carries character data of its own beside its tspans"
            for span in label:
                assert not (span.tail or ""), f"{figure.name}: a tspan is followed by rendered whitespace"


def test_a_label_that_will_not_fit_fails_the_build(tmp_path: Path) -> None:
    """Red without the guard. The failure this replaces was silent: the wrapper counted characters, so a
    long word was emitted whole and drew straight out of its box with nothing reporting it."""
    module = generator_module()
    skeleton = (SKELETONS / "NeoIPC-Core-Decision-Flow.svg").read_text(encoding="utf-8")
    chrome = module.load_localized(REPO / "common" / "figure-strings.yaml", None)
    chrome = dict(chrome, decision_eligible="Eligible " * 40)
    fonts = REPO / "common" / "fonts"
    faces = {(bold, italic): module.Typeface(
        [module.Face(fonts / f"NotoSans-{module._variant('NotoSans', bold, italic)}.ttf")], "en")
        for bold in (False, True) for italic in (False, True)}
    with pytest.raises(module.Overflow) as raised:
        module.localize_figure(skeleton, chrome, {}, faces, None, [], unapproved=False)
    assert "decision-flow-eligible" in str(raised.value)


def test_a_mark_that_clips_its_region_away_fails_the_build(tmp_path: Path) -> None:
    """Moving a mark down the region is exactly the edit the skeleton invites, and it used to go silent.

    The template's own header says a labelled node's shape decides where its text goes and that text
    which will not fit fails the build. A `<use>` counts against the region wherever it sits, so a mark
    dragged toward the foot leaves nothing underneath it — and a region clipped to nothing once produced
    a negative height that placed the label outside the shape rather than refusing it, because the
    capacity of any region was reported as at least one line.
    """
    module = generator_module()
    fit = module.Fit(x=0, y=0, width=5400, height=-400)
    style = module.TextStyle(size=400, pitch=500, bold=False, italic=False)
    assert fit.capacity(style) == 0, "a region with no room reports space for a line"

    skeleton = f"""<svg xmlns="{SVG_NS}" viewBox="0 0 10000 10000"><style>
      text {{ font-family: "Noto Sans"; font-size: 400px; line-height: 500px; }}
    </style>
      <g id="clipped"><rect x="1000" y="1000" width="6000" height="3000"/>
        <use href="#mark" x="1200" y="3600" width="600" height="600"/>
        <text>{{decision_eligible}}</text>
      </g>
    </svg>"""
    chrome = module.load_localized(REPO / "common" / "figure-strings.yaml", None)
    fonts = REPO / "common" / "fonts"
    faces = {(bold, italic): module.Typeface(
        [module.Face(fonts / f"NotoSans-{module._variant('NotoSans', bold, italic)}.ttf")], "en")
        for bold in (False, True) for italic in (False, True)}
    with pytest.raises(module.Overflow) as raised:
        module.localize_figure(skeleton, chrome, {}, faces, None, [], unapproved=False)
    assert "clipped" in str(raised.value)


def test_a_placeholder_no_string_answers_fails_the_build(tmp_path: Path) -> None:
    """Also red without the guard, and the more insidious of the two: a figure printing `{decision_x}` to
    a partner looks like a rendering bug rather than a missing translation, so it is refused instead."""
    module = generator_module()
    skeleton = (SKELETONS / "NeoIPC-Core-Decision-Flow.svg").read_text(encoding="utf-8")
    chrome = module.load_localized(REPO / "common" / "figure-strings.yaml", None)
    del chrome["decision_birthweight"]
    fonts = REPO / "common" / "fonts"
    faces = {(bold, italic): module.Typeface(
        [module.Face(fonts / f"NotoSans-{module._variant('NotoSans', bold, italic)}.ttf")], "en")
        for bold in (False, True) for italic in (False, True)}
    with pytest.raises(module.Overflow) as raised:
        module.localize_figure(skeleton, chrome, {}, faces, None, [], unapproved=False)
    assert "decision_birthweight" in str(raised.value)


def test_a_localized_figure_is_well_formed_and_declares_its_language(tmp_path: Path) -> None:
    """Red without the expanded-name fix, and only on a LOCALIZED run.

    The untranslated build never sets the language, so it never meets this: setting `xml:lang` by its
    literal string adds a SECOND attribute beside the one the skeleton already carries under its expanded
    name, both serialize alike, and the result is a duplicate attribute that no parser will accept. What
    the reader gets is not a broken figure but no figure -- asciidoctor drops it and substitutes the alt
    text -- so nothing about the page says the build produced rubbish.
    """
    result = generate(tmp_path / "de", "--language", "de")
    assert result.returncode == 0, f"{result.stdout}\n{result.stderr}"
    figures = figure_files(tmp_path / "de")
    assert figures, "the localized run produced no drawn figure"
    for figure in figures:
        body = figure.read_text(encoding="utf-8")
        assert body.count("xml:lang") == 1, f"{figure.name} declares its language more than once"
        root = ET.fromstring(body)          # raises on a duplicate attribute
        assert root.get(f"{{{XML_NS}}}lang") == "de", f"{figure.name} does not declare the culture built"


def test_the_preview_stamp_is_off_by_default_and_on_when_asked(english: Path, tmp_path: Path) -> None:
    """Both directions, because either one alone is wrong in a way that matters.

    A form that says it is provisional when it is not undermines every published one; a form that stays
    silent when it IS provisional gets filled in at a cot side against definitions that may still move.
    Only the build knows which it is making, so the generator is told rather than guessing.
    """
    for sheet in sheet_files(english):
        assert "preview-watermark" not in sheet.read_text(encoding="utf-8"), \
            f"{sheet.name} carries a preview stamp on an ordinary run"

    preview = tmp_path / "preview"
    assert generate(preview, "--preview").returncode == 0
    stamped = sheet_files(preview)
    assert stamped, "the preview run produced no sheet"
    for sheet in stamped:
        body = sheet.read_text(encoding="utf-8")
        assert "preview-watermark" in body, f"{sheet.name} has no preview stamp"
        assert 'transform="rotate(-45' in body, f"{sheet.name}'s stamp is not on the diagonal"
    for source in sheet_files(preview, "typ"):
        assert "#turned(" in source.read_text(encoding="utf-8"), \
            f"{source.name} does not stamp the printed form, only the figure"


def test_mirroring_a_page_reflects_the_angle_of_what_is_on_it() -> None:
    """A run rising to the right rises to the left once the page is turned over. Exercised directly:
    no right-to-left catalogue is committed here, so no rendered file can reach this."""
    module = generator_module()
    turned = module.Text(10500, 14850, "x", "watermark", "preview-watermark", angle=-45)
    mirrored = module.mirror([turned], module.PORTRAIT[0])[0]
    assert mirrored.angle == 45, "the stamp kept its lean when the page was mirrored"
    assert module.mirror([mirrored], module.PORTRAIT[0])[0] == turned, "mirroring twice is not identity"


def test_a_text_outside_a_labelled_group_is_passed_through_untouched(english: Path) -> None:
    """How a skeleton says a string is NOT translated, and it has to survive being said.

    Only a <text> inside a <g> is resolved, measured and re-placed; anything else is the skeleton's own
    words. The whitespace-cleanup that follows indenting has to skip those, because for a text element
    carrying character data rather than tspans, clearing it is not tidying -- it is the content.
    """
    seen = 0
    for figure in figure_files(english):
        root = ET.parse(figure).getroot()
        in_group = {id(label) for group in root.iter(f"{{{SVG_NS}}}g")
                    for label in group.iter(f"{{{SVG_NS}}}text")}
        for label in root.iter(f"{{{SVG_NS}}}text"):
            if id(label) in in_group:
                continue
            seen += 1
            assert (label.text or "").strip(), (
                f"{figure.name}: a standalone text element came out empty, so its content was thrown away")
    assert seen, "no figure exercises the pass-through path, so this asserts nothing"


def test_the_title_page_carries_the_notice_only_for_a_language_without_approval(tmp_path: Path,
                                                                               english: Path) -> None:
    """Red without the switch -- and red in the wrong direction without its default.

    A language whose infection definitions no expert has approved says so at the foot of its own title
    page. English and a language the release list names carry neither the sentence nor the empty space
    one would stand in, so one skeleton is the whole difference between the two pages, which is what
    these runs compare. The fit of the sentence is not asserted here: a label that will not fit inside
    its group's extent fails the drawing of the figure, and the run asked for the notice has to come out
    green for the group to be drawn at all.
    """
    plain = next(f for f in figure_files(english) if f.name == "NeoIPC-Core-Title-Page.svg")
    body = plain.read_text(encoding="utf-8")
    assert "title-page-disclaimer" not in body, "an ordinary run drew the notice"
    assert "notice" not in ET.fromstring(body).find(f"{{{SVG_NS}}}desc").text, \
        "a page that draws no notice says it does to a reader who cannot see it"

    unapproved = tmp_path / "unapproved"
    result = generate(unapproved, "--unapproved")
    assert result.returncode == 0, f"{result.stdout}\n{result.stderr}"
    page = next(f for f in figure_files(unapproved) if f.name == "NeoIPC-Core-Title-Page.svg")
    root = ET.fromstring(page.read_text(encoding="utf-8"))
    group = root.find(f".//{{{SVG_NS}}}g[@id='title-page-disclaimer']")
    assert group is not None, "the run asked for the notice did not draw it"
    drawn = " ".join(" ".join(span.text or "" for span in label)
                     for label in group.iter(f"{{{SVG_NS}}}text"))
    assert "No expert has approved it yet" in drawn, f"the notice reads {drawn!r}"
    assert "notice" in root.find(f"{{{SVG_NS}}}desc").text, \
        "the page that draws the notice does not say so to a reader who cannot see it"


def test_a_longer_translation_of_the_disclaimer_fits_the_page(tmp_path: Path) -> None:
    """Red against a one-line extent. The sentence is printed for translations alone, and English is the
    shortest of them, so a translation decides how much room the page keeps: at twice the English length it
    must come out on two lines with nothing shrunken. A notice beyond that is refused by
    test_a_disclaimer_that_will_not_fit_fails_the_build.
    """
    module = generator_module()
    skeleton = (SKELETONS / "NeoIPC-Core-Title-Page.svg").read_text(encoding="utf-8")
    chrome = module.load_localized(REPO / "common" / "figure-strings.yaml", None)
    glossary = module.load_localized(REPO / "glossary.yaml", None)
    sentence = chrome["draft_disclaimer"]
    chrome = dict(chrome, draft_disclaimer=f"{sentence} {sentence}")
    fonts = REPO / "common" / "fonts"
    faces = {(bold, italic): module.Typeface(
        [module.Face(fonts / f"NotoSans-{module._variant('NotoSans', bold, italic)}.ttf")], "en")
        for bold in (False, True) for italic in (False, True)}
    drawn = module.localize_figure(skeleton, chrome, glossary, faces, None, [], unapproved=True)
    group = ET.fromstring(drawn).find(f".//{{{SVG_NS}}}g[@id='title-page-disclaimer']")
    label = group.find(f"{{{SVG_NS}}}text")
    assert len(label) == 2, f"the notice came out on {len(label)} lines; the page foot leaves room for two"


def test_a_disclaimer_that_will_not_fit_fails_the_build(tmp_path: Path) -> None:
    """The skeleton's own refusal, kept for the notice: a title page must not draw a sentence over its own
    bottom edge, and a build must not ship one silently -- the same refusal every other label earns.
    """
    module = generator_module()
    skeleton = (SKELETONS / "NeoIPC-Core-Title-Page.svg").read_text(encoding="utf-8")
    chrome = module.load_localized(REPO / "common" / "figure-strings.yaml", None)
    glossary = module.load_localized(REPO / "glossary.yaml", None)
    chrome = dict(chrome, draft_disclaimer=" ".join([chrome["draft_disclaimer"]] * 5))
    fonts = REPO / "common" / "fonts"
    faces = {(bold, italic): module.Typeface(
        [module.Face(fonts / f"NotoSans-{module._variant('NotoSans', bold, italic)}.ttf")], "en")
        for bold in (False, True) for italic in (False, True)}
    with pytest.raises(module.Overflow) as raised:
        module.localize_figure(skeleton, chrome, glossary, faces, None, [], unapproved=True)
    assert "title-page-disclaimer" in str(raised.value)


def test_the_panel_stays_clear_of_the_document_title_block() -> None:
    """The page's own title block decides where the panel may start. It is set by asciidoctor above the
    drawing: title, subtitle, seven authors, and the version line, growing downward. Rendering the title
    page with asciidoctor-pdf in every language that has a localized source puts the block's last line at
    237.3 mm from the page edge in the longest four -- French, Lithuanian, Dutch, and Ukrainian -- and at
    216.8 mm in the shortest, English and Estonian; a panel edge above 242 mm would draw over the version
    line in those four. The skeleton keeps the edge at 242 mm exactly.
    """
    skeleton = (SKELETONS / "NeoIPC-Core-Title-Page.svg").read_text(encoding="utf-8")
    root = ET.fromstring(skeleton)
    panel = root.find(f".//{{{SVG_NS}}}rect[@class='panel']")
    assert panel is not None
    assert int(panel.get("y")) >= 24200, "the panel's border would stand on the title block's version line"
