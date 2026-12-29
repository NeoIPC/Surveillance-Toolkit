#!/usr/bin/env python3
"""Write the reports' marks — the NeoIPC logo and the European Union emblem — as PDF files, from the
artwork in common/img.

LaTeX places no SVG without a converter at render time, so the reports read these marks as PDF. They read
them from reports/logos, because the reporting service ships that directory with the reports and nothing of
common/img. The files are committed, and test_build_logo_pdfs.py holds them to the artwork, so a changed
mark needs one run of this script:

    python scripts/build-logo-pdfs.py

Each file is written by hand, object by object: a page that draws the paths in the two colours of that
artwork, and nothing else. So it holds no date, no producer, and no font that a PDF/A document would
inherit, and the same artwork gives the same bytes on every machine.
"""

from __future__ import annotations

import argparse
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path
from typing import NamedTuple

ROOT = Path(__file__).resolve().parent.parent
ARTWORK = ROOT / "common" / "img"
TARGET = ROOT / "reports" / "logos"

SVG = "{http://www.w3.org/2000/svg}"

NEOIPC_NOTICE = ("The NeoIPC logo is owned by Fondazione Penta ETS and is not covered by this repository's "
                 "MIT licence. Confirm any reuse with the NeoIPC/Penta team.")

EU_EMBLEM_NOTICE = ("The European Union emblem is governed by the European Union's own conditions of use "
                    "for its flag and emblem and is not covered by this repository's MIT licence.")

# The elements of the artwork that say something about it and draw nothing.
FURNITURE = {f"{SVG}title", f"{SVG}desc", f"{SVG}metadata", f"{SVG}style"}

# The elements it draws, with the attributes it applies or that change nothing on the page.
ATTRIBUTES = {
    f"{SVG}svg": {"version", "viewBox"},
    f"{SVG}g": {"id", "transform"},
    f"{SVG}path": {"id", "class", "d"},
}


class Logo(NamedTuple):
    """An artwork, the free space around it on the page in the artwork's units, and its rights notice.

    The space belongs to the logo's own page in the master and is part of how the reports place it: they
    give the width of the page, not that of the mark. An artwork whose view box holds the space already
    needs none here. The notice stands in the file's own header, since the PDF circulates inside a report
    far away from the repository that explains whose mark it is.
    """

    source: str
    target: str
    left: float = 0.0
    top: float = 0.0
    right: float = 0.0
    bottom: float = 0.0
    notice: str = NEOIPC_NOTICE


LOGOS = (
    Logo("NeoIPC-Logo.svg", "NeoIPC-Logo.pdf"),
    # The master's page is 761.180 by 336.904 units.
    Logo("NeoIPC-Logo-Horizontal.svg", "NeoIPC-Logo-Horizontal.pdf",
         left=84.851, top=83.915, right=83.336, bottom=84.007),
    # The page holds the whole description: 180 units high, 270 wide, so the file shows on any viewer.
    Logo("EU-Emblem.svg", "EU-Emblem.pdf", notice=EU_EMBLEM_NOTICE),
)

OPERANDS = {"M": 2, "L": 2, "C": 6, "Z": 0}
OPERATORS = {"M": "m", "L": "l", "C": "c", "Z": "h"}


def number(value: float) -> str:
    """A number as PDF takes it: no exponent, no needless zero."""
    text = f"{value:.6f}".rstrip("0").rstrip(".")
    return "0" if text in ("", "-0") else text


def fills(root: ET.Element) -> dict[str, str]:
    """The fill operator of each class that the artwork's stylesheet colours."""
    style = root.findtext(f"{SVG}style") or ""
    found = {}
    for name, colour in re.findall(r"\.([\w-]+)\s*\{\s*fill:\s*#([0-9a-fA-F]{6})\s*;?\s*\}", style):
        parts = (int(colour[i:i + 2], 16) / 255 for i in (0, 2, 4))
        found[name] = " ".join(number(round(part, 4)) for part in parts) + " rg"
    return found


def path_operators(data: str) -> str:
    """Path data as PDF operators. The artwork uses absolute moves, lines, curves, and closes alone."""
    token = r"[A-Za-z]|[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?"
    tokens = re.findall(token, data)
    if not tokens or re.sub(token, "", data).strip(" ,\t\r\n"):
        raise ValueError(f"the path data is empty or holds what this script cannot read: {data[:60]!r}")
    lines, at = [], 0
    while at < len(tokens):
        command = tokens[at]
        if command not in OPERANDS:
            raise ValueError(f"the path command or number {command!r} is none this script draws")
        operands = tokens[at + 1:at + 1 + OPERANDS[command]]
        if len(operands) != OPERANDS[command] or any(token.isalpha() for token in operands):
            raise ValueError(f"the path command {command} lacks some of its {OPERANDS[command]} numbers")
        lines.append(" ".join([*(number(float(token)) for token in operands), OPERATORS[command]]))
        at += 1 + OPERANDS[command]
    return "\n".join(lines)


def drawing(element: ET.Element, colours: dict[str, str]) -> list[str]:
    """The operators that draw an element of the artwork and what it holds."""
    if element.tag in FURNITURE:
        return []
    if element.tag not in ATTRIBUTES:
        raise ValueError(f"the artwork holds an element this script does not draw: {element.tag}")
    unknown = set(element.attrib) - ATTRIBUTES[element.tag]
    if unknown:
        raise ValueError(f"{element.tag} has attributes this script does not apply: {', '.join(sorted(unknown))}")
    if element.tag == f"{SVG}path":
        name = element.get("class") or ""
        if name not in colours:
            raise ValueError(f"a path has the class {name!r}, which the stylesheet gives no fill")
        return [colours[name], path_operators(element.get("d") or ""), "f"]
    inside = [line for child in element for line in drawing(child, colours)]
    transform = element.get("transform")
    if transform is None:
        return inside
    move = re.fullmatch(r"translate\((-?[\d.]+)[ ,]+(-?[\d.]+)\)", transform)
    if not move:
        raise ValueError(f"the transform {transform!r} is none this script applies")
    x, y = (number(float(value)) for value in move.groups())
    return ["q", f"1 0 0 1 {x} {y} cm", *inside, "Q"]


def pdf(logo: Logo, artwork: Path = ARTWORK) -> bytes:
    """The logo as the bytes of a PDF file of one page."""
    root = ET.parse(artwork / logo.source).getroot()
    left, top, width, height = (float(value) for value in (root.get("viewBox") or "").split())
    page_width = width + logo.left + logo.right
    page_height = height + logo.top + logo.bottom
    # PDF counts from the bottom of the page and SVG from its top.
    content = "\n".join([
        f"1 0 0 -1 {number(logo.left - left)} {number(page_height - logo.top + top)} cm",
        *drawing(root, fills(root)),
    ])
    objects = [
        "<< /Type /Catalog /Pages 2 0 R >>",
        "<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
        f"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 {number(page_width)} {number(page_height)}]"
        " /Resources << >> /Contents 4 0 R >>",
        f"<< /Length {len(content)} >>\nstream\n{content}\nendstream",
    ]
    text = f"%PDF-1.7\n% {logo.notice}\n"
    offsets = []
    for index, body in enumerate(objects, start=1):
        offsets.append(len(text))
        text += f"{index} 0 obj\n{body}\nendobj\n"
    start = len(text)
    text += f"xref\n0 {len(objects) + 1}\n0000000000 65535 f \n"
    text += "".join(f"{offset:010d} 00000 n \n" for offset in offsets)
    text += f"trailer\n<< /Size {len(objects) + 1} /Root 1 0 R >>\nstartxref\n{start}\n%%EOF\n"
    return text.encode("ascii")


def main(arguments: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=(__doc__ or "").splitlines()[0])
    parser.add_argument("--output", type=Path, default=TARGET,
                        help="the directory to write to (default: reports/logos)")
    options = parser.parse_args(arguments)
    options.output.mkdir(parents=True, exist_ok=True)
    for logo in LOGOS:
        (options.output / logo.target).write_bytes(pdf(logo))
        print(f"wrote {logo.target}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
