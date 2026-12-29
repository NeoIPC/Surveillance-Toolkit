#!/usr/bin/env python3
"""The page facts of a PDF, as JSON, for the report layout tests.

The PowerShell tests of the reports' landscape pages read this to hold
that a landscape page stands upright with its footer at the bottom: the
rotation and the size of each page, the box, direction, and text of each
text line, and the internal links with the page each leads to. The test
of a review copy reads the PDF's metadata as well.
"""

import json
import sys

import pymupdf

sys.stdout.reconfigure(encoding="utf-8")


def line_facts(line):
    text = "".join(span["text"] for span in line["spans"]).strip()
    return {
        "text": text,
        "dir": [round(line["dir"][0], 3), round(line["dir"][1], 3)],
        "x0": round(line["bbox"][0], 2),
        "y0": round(line["bbox"][1], 2),
        "x1": round(line["bbox"][2], 2),
        "y1": round(line["bbox"][3], 2),
    }


def page_facts(page, number):
    lines = [
        line_facts(line)
        for block in page.get_text("dict")["blocks"]
        if block["type"] == 0
        for line in block["lines"]
        if "".join(span["text"] for span in line["spans"]).strip()
    ]
    links = [
        {"to": link["page"]}
        for link in page.get_links()
        if link.get("page", -1) >= 0
    ]
    return {
        "number": number,
        "width": round(page.rect.width, 2),
        "height": round(page.rect.height, 2),
        "rotation": page.rotation,
        "lines": lines,
        "links": links,
    }


def main():
    document = pymupdf.open(sys.argv[1])
    facts = {
        "pages": [
            page_facts(page, number)
            for number, page in enumerate(document, start=1)
        ],
        "metadata": document.get_xml_metadata(),
    }
    json.dump(facts, sys.stdout)


if __name__ == "__main__":
    main()
