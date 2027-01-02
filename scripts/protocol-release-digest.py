#!/usr/bin/env python3
"""Print the digest of a protocol catalogue: the whole set of texts a release approval answers for.

doc/protocol/release-languages.yml lists, per language, the day an expert approved its infection
definitions and a digest of the texts that approval covered. This script prints the digest of a
catalogue as it stands, so that its caller can tell whether the approval still covers what is there:
the digest moves when a text of the set, a translation, or the width of the set changes.

The set ("All rules for infections") is the whole "Infection Definitions" chapter of the master plus
the two sections that state which infections are counted, with every definition file the master
include::s inside them and every definition file of the definitions directory:

1. the section [#sec-collect-device-associated-infection] of the master;
2. the section [#sec-collect-secondary-bloodstream-infection] of the master;
3. the chapter [#sec-def] of the master, up to its next heading of the same level.

A catalogue entry belongs to the set when one of its source references stands inside such a section of
the master or anywhere inside a definition file. The sections are found by their anchors rather than by
line numbers, so a text keeps its place in the set as the document grows around it; a master without
one of the three anchors is refused, since the set would silently be narrower than it is named. A
definitions directory that holds no file, a catalogue whose text or bytes cannot be read, and a plural
entry inside the set are refused the same way.

The digest is the SHA-256 of the pairs in document order (the order of the sections above and of the
files within them), each pair written as its English text and its translation, each of the two
preceded by its length in characters, so that no text of either can be read as a part of another. Obsolete entries are excluded: they hold English the master no
longer has. A translation that is empty, or marked as needing editing, still joins the digest (it is
what the catalogue holds, and the digest is read beside its list), and is reported under "incomplete"
so that a caller that publishes can leave the language out and say why. The set's one attribute,
{locale-dir}, names where files are read, not a text, and carries no text of its own for the pairs.

The JSON on standard output is {"digest": ..., "count": ..., "incomplete": [{"msgid": ..., "reason": ...}]}.
Exits with 0 when it read everything, 2 when it could not check.

    python scripts/protocol-release-digest.py po/documentation.de.po
"""

from __future__ import annotations

import argparse
import hashlib
import json
import re
import sys
from pathlib import Path

import polib

REPO = Path(__file__).resolve().parent.parent

# The three sections of the master whose texts the approval answers for, in document order.
SECTION_ANCHORS = [
    "sec-collect-device-associated-infection",
    "sec-collect-secondary-bloodstream-infection",
    "sec-def",
]

# A level heading of the master, which ends a section of the same level; `==` is a chapter, `===` a
# section, `====` a subsection. An anchor line, in its two forms.
HEADING = re.compile(r"^(?P<level>=+)[^=]")
ANCHOR = re.compile(r"^\[#(?P<id>[\w-]+)\]$|^\[\[(?P<old>[\w-]+)\]\]$")


def section_ranges(master: Path, anchors: list[str]) -> list[tuple[str, int, int]]:
    """(file, first line, last line) of each named section, as its references are written: the anchor
    line up to the line before the next heading of the anchor's own level or a higher one. A section
    of one level reaches to the next heading of that level or above, and so holds its subsections."""
    # po4a's own line model (Locale::Po4a::TransTractor's read): newlines alone count lines, and one
    # carriage return at most comes off a line's end. A reader that split on every kind of line break
    # would move every reference below one, silently shifting which texts stand in the set.
    lines = [line.removesuffix("\r") for line in master.read_bytes().decode("utf-8").split("\n")]
    positions: dict[str, int] = {}
    for number, line in enumerate(lines, start=1):
        anchor = ANCHOR.match(line)
        if anchor and (anchor["old"] or anchor["id"]) in anchors and (anchor["old"] or anchor["id"]) not in positions:
            positions[anchor["old"] or anchor["id"]] = number
    missing = [a for a in anchors if a not in positions]
    if missing:
        print(f"{master.name} has no section anchored {', '.join(missing)}; the release set would not hold what its name says.", file=sys.stderr)
        raise SystemExit(2)

    ranges = []
    for anchor in anchors:
        start = positions[anchor]
        level, heading_line = section_heading(lines, start)
        end = len(lines)
        for number in range(heading_line + 1, len(lines) + 1):
            heading = HEADING.match(lines[number - 1])
            if heading and len(heading["level"]) <= level:
                end = number - 1
                break
        ranges.append((master.name, start, end))
    return ranges


def section_heading(lines: list[str], anchor_line: int) -> tuple[int, int]:
    """The level and the line of the heading an anchor stands above, which is the section's own: its
    texts are referenced at that heading line as well, so the range reaches past it."""
    for number in range(anchor_line + 1, len(lines) + 1):
        line = lines[number - 1]
        if ANCHOR.match(line):
            break
        heading = HEADING.match(line)
        if heading:
            return len(heading["level"]), number
    print(f"The section anchored at line {anchor_line} has no heading below it.", file=sys.stderr)
    raise SystemExit(2)


def references(entry: polib.POEntry) -> list[tuple[str, int]]:
    """The source references of an entry, as po4a wrote them: (file, line) pairs. polib keeps them
    beside the entry (`occurrences`); obsolete entries carry theirs too but are never read here."""
    return [(path, int(line)) for path, line in entry.occurrences if line]


def digest_catalogue(catalogue: Path, master: Path, definitions: Path) -> dict:
    """The report for one catalogue: the digest of the set's pairs in document order, their count, and
    the translations that stand empty or marked as needing editing. It refuses with exit 2 a definitions
    directory without a file, a master without a named section, and a plural entry inside the set; an
    unreadable catalogue leaves through main."""
    if not any(definitions.glob("*.adoc")):
        print(f"{definitions} holds no definition file, so the release set would not hold the definitions.", file=sys.stderr)
        raise SystemExit(2)
    ranges = section_ranges(master, SECTION_ANCHORS)
    po = polib.pofile(str(catalogue))

    # Entries in document order: by file and line of the smallest of their references, and by the
    # English text where two stand at one line. po4a writes the master's entries in document order;
    # sorting keeps the digest stable however the catalogue is ordered.
    pairs = []
    incomplete = []
    for entry in po:
        # polib yields a `#~` entry of a read catalogue to the plain iteration with no flags of its
        # own: only the entry's `obsolete` attribute names it, and gettext tools may keep a
        # reference on it, so neither an empty reference list nor a flag alone may be trusted here.
        if not entry.msgid or getattr(entry, "obsolete", False) or "obsolete" in entry.flags:
            continue
        refs = references(entry)
        if not refs or not any(in_set(path, line, master.name, ranges) for path, line in refs):
            continue
        if entry.msgid_plural:
            print(f"{catalogue.name} holds the plural entry {json.dumps(entry.msgid)} inside the set; the digest of one translation per text does not reach its msgstr[n] forms.", file=sys.stderr)
            raise SystemExit(2)
        pairs.append((min(refs), entry))
    pairs.sort(key=lambda pair: (pair[0][0], pair[0][1], pair[1].msgid))

    body = []
    for _, entry in pairs:
        body.append(f"{len(entry.msgid)}\n{entry.msgid}\n{len(entry.msgstr)}\n{entry.msgstr}\n")
        if not entry.msgstr.strip():
            incomplete.append({"msgid": entry.msgid, "reason": "empty"})
        elif "fuzzy" in entry.flags:
            incomplete.append({"msgid": entry.msgid, "reason": "in need of editing"})
    digest = hashlib.sha256("".join(body).encode("utf-8")).hexdigest()
    return {"digest": digest, "count": len(pairs), "incomplete": incomplete}


def in_set(path: str, line: int, master_name: str, ranges: list[tuple[str, int, int]]) -> bool:
    """Whether a reference stands inside the set: a name here is a file's own, which is what a
    reference carries, and a definition is known by the directory it lives in, on the forward slashes
    gettext writes in its references."""
    if Path(path).name == master_name:
        return any(first <= line <= last for _, first, last in ranges)
    return path.endswith(".adoc") and "/definitions/" in path


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("catalogue", type=Path, help="the language's catalogue of the documentation, po/documentation.<language>.po")
    parser.add_argument("--master", type=Path, default=REPO / "doc" / "protocol" / "NeoIPC-Core-Protocol.adoc")
    parser.add_argument("--definitions", type=Path, default=REPO / "doc" / "protocol" / "definitions")
    args = parser.parse_args()
    try:
        report = digest_catalogue(args.catalogue, args.master, args.definitions)
    except (OSError, ValueError) as error:
        # polib reports an unreadable catalogue and one of a syntax it cannot parse as an OS error, and
        # a file whose bytes are no UTF-8 fails in polib's text-mode read as a UnicodeDecodeError.
        print(f"cannot read: {error}", file=sys.stderr)
        return 2
    # ASCII alone, so the JSON arrives intact over a pipe whose encoding is narrower than UTF-8; the
    # msgids of the incomplete list are escapes there, and a caller reads them back from the JSON.
    print(json.dumps(report))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
