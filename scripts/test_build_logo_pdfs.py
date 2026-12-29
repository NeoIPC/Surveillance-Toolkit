#!/usr/bin/env python3
"""Regression test for build-logo-pdfs.py: the reports' logos are the artwork in common/img, and stay it.

The PDF files under reports/logos are committed, since the reports are rendered where nobody runs the script,
so nothing but this comparison notices artwork that was changed without them. A script that skipped an element
it does not know would write a logo that lacks a part and say nothing, so what it refuses is tested as well.
"""

from __future__ import annotations

import importlib.util
import re
from pathlib import Path

import pytest

REPO = Path(__file__).resolve().parent.parent
_spec = importlib.util.spec_from_file_location("build_logo_pdfs", REPO / "scripts" / "build-logo-pdfs.py")
logos = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(logos)

ARTWORK = """<svg version="1.1" viewBox="0 0 100 50" xmlns="http://www.w3.org/2000/svg">
  <title>NeoIPC</title>
  <style>.brand-blue {{ fill: #0083c1; }} .brand-orange {{ fill: #ff9015; }}</style>
  {body}
</svg>
"""
SQUARE = '<path class="brand-blue" d="M 10 5 L 20 5 C 20 6 20 7 20 15 Z"/>'

# The two colours of each artwork, in the form the PDF colour operator writes them. They stand here as
# text on purpose: read from the artwork, the comparison below would only check the script against
# itself, and a wrong colour in the artwork would pass. An artwork in LOGOS with no entry here fails.
ARTWORK_COLOURS = {
    "NeoIPC-Logo-Horizontal.pdf": {"0 0.5137 0.7569", "1 0.5647 0.0824"},
    "NeoIPC-Logo.pdf": {"0 0.5137 0.7569", "1 0.5647 0.0824"},
    "EU-Emblem.pdf": {"0 0.2 0.6", "1 0.8 0"},
}


def built(tmp_path: Path, body: str, **space: float) -> str:
    (tmp_path / "artwork.svg").write_text(ARTWORK.format(body=body), encoding="utf-8")
    return logos.pdf(logos.Logo("artwork.svg", "artwork.pdf", **space), tmp_path).decode("ascii")


@pytest.mark.parametrize("logo", logos.LOGOS, ids=lambda logo: logo.target)
def test_the_committed_file_is_what_the_artwork_gives(logo):
    committed = (REPO / "reports" / "logos" / logo.target).read_bytes()
    assert committed == logos.pdf(logo), (
        f"reports/logos/{logo.target} differs from common/img/{logo.source}: "
        "run python scripts/build-logo-pdfs.py")


@pytest.mark.parametrize(("target", "page"), [
    ("NeoIPC-Logo.pdf", "[0 0 710.028 616.284]"),
    ("NeoIPC-Logo-Horizontal.pdf", "[0 0 761.18 336.904]"),
    # The whole units of the emblem's description, so that the file alone opens on any viewer as
    # the emblem.
    ("EU-Emblem.pdf", "[0 0 270 180]"),
])
def test_a_logo_stands_on_its_expected_page(target, page):
    text = (REPO / "reports" / "logos" / target).read_text(encoding="ascii")
    assert f"/MediaBox {page}" in text


@pytest.mark.parametrize("logo", logos.LOGOS, ids=lambda logo: logo.target)
def test_every_path_is_drawn_in_one_of_the_colours_of_its_own_artwork(logo):
    paths = (REPO / "common" / "img" / logo.source).read_text(encoding="utf-8").count("<path ")
    text = logos.pdf(logo).decode("ascii")
    colours = re.findall(r"^(.*) rg$", text, re.MULTILINE)
    assert len(colours) == paths == len(re.findall(r"^f$", text, re.MULTILINE))
    assert set(colours) == ARTWORK_COLOURS[logo.target]


def test_the_emblem_bears_twelve_upright_stars():
    svg = (REPO / "common" / "img" / "EU-Emblem.svg").read_text(encoding="utf-8")
    d = re.search(r'<path class="eu-yellow" d="([^"]+)"', svg).group(1)
    stars = [re.findall(r"-?[\d.]+", body) for body in d.split("M ")[1:]]
    assert len(stars) == 12
    for star in stars:
        assert len(star) == 20
        points = [float(value) for value in star]
        # The star is upright: the tip of the first point stands on the vertical axis through the
        # inner vertex opposite it, and above that vertex. A star turned along the circle breaks
        # the first property, one turned upside down the second.
        assert points[0] == points[10]
        assert points[1] < points[11]


@pytest.mark.parametrize("logo", logos.LOGOS, ids=lambda logo: logo.target)
def test_a_logo_carries_the_notice_of_what_it_may_be_used_for(logo):
    assert logo.notice.encode("ascii") in logos.pdf(logo)


def test_the_cross_reference_table_finds_every_object(tmp_path):
    text = built(tmp_path, SQUARE)
    start = int(re.search(r"startxref\n(\d+)\n%%EOF\n$", text).group(1))
    assert text[start:].startswith("xref\n0 5\n")
    offsets = [int(entry) for entry in re.findall(r"^(\d{10}) 00000 n $", text[start:], re.MULTILINE)]
    assert [text[offset:offset + 7] for offset in offsets] == [f"{n} 0 obj" for n in range(1, 5)]
    length = int(re.search(r"/Length (\d+)", text).group(1))
    assert len(text.split("stream\n", 1)[1].split("\nendstream", 1)[0]) == length


def test_the_free_space_surrounds_the_artwork(tmp_path):
    text = built(tmp_path, SQUARE, left=1, top=2, right=3, bottom=4)
    assert "/MediaBox [0 0 104 56]" in text
    # Turned upright from the top edge: 56 less the 2 units above the artwork.
    assert "1 0 0 -1 1 54 cm" in text
    assert "10 5 m\n20 5 l\n20 6 20 7 20 15 c\nh\nf" in text


def test_a_group_moves_what_it_holds(tmp_path):
    text = built(tmp_path, f'<g transform="translate(-1.5 2)">{SQUARE}</g>')
    assert "q\n1 0 0 1 -1.5 2 cm\n0 0.5137 0.7569 rg\n10 5 m" in text
    assert text.count("\nq\n") == text.count("\nQ\n") == 1


@pytest.mark.parametrize("body", [
    pytest.param('<rect class="brand-blue" width="3" height="4"/>', id="an element it does not draw"),
    pytest.param(SQUARE.replace("brand-blue", "brand-green"), id="a class without a colour"),
    pytest.param(SQUARE.replace("L 20 5", "l 10 0"), id="a relative path command"),
    pytest.param(SQUARE.replace("L 20 5", "L 20"), id="a command that lacks a number"),
    pytest.param(SQUARE.replace("L 20 5", "L 20 5 30 5"), id="a repeated command left out"),
    pytest.param(SQUARE.replace("L 20 5", "L 20 5 #"), id="a character that is no path data"),
    pytest.param('<path class="brand-blue" d=""/>', id="a path without data"),
    pytest.param(f'<g transform="scale(2)">{SQUARE}</g>', id="a transform it does not apply"),
    pytest.param(SQUARE.replace("<path ", '<path transform="translate(5 0)" '), id="a transform on a path"),
    pytest.param(SQUARE.replace("<path ", '<path fill-rule="evenodd" '), id="a fill rule"),
    pytest.param(f'<g opacity="0.5">{SQUARE}</g>', id="a styled group"),
])
def test_artwork_it_cannot_draw_whole_is_refused(tmp_path, body):
    with pytest.raises(ValueError):
        built(tmp_path, body)
