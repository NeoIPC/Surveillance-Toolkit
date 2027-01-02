#!/usr/bin/env python3
"""Tests for protocol-release-digest.py.

Five things are held here:

1. what the digest covers: the pairs of each English text of the set with its translation, so that a
   changed translation, a changed English text, and a changed width of the set each move the digest, and
   a reordering of the catalogue does not;
2. which entries count: those of the named sections of the master and of the whole definition files,
   none of the rest of the master, and none that the catalogue marks obsolete;
3. what makes a language incomplete: a translation that is empty or marked as needing editing, listed by
   the script and refused by its caller, while the digest still covers them;
4. what the script refuses: a master without one of the named sections, a definitions directory
   without any file, a catalogue it cannot read, a catalogue whose bytes are no UTF-8, and a plural
   entry inside the set, whose translations the digest model does not reach;
5. that the report arrives over a pipe whose encoding cannot print the characters of a msgid, and that
    the line count of the master follows newlines alone, as po4a counts the lines its references name.

The script is run as a subprocess, the way its callers run it.
"""

import json
import os
import subprocess
import sys
import textwrap
from pathlib import Path

import polib

REPO = Path(__file__).resolve().parent.parent
SCRIPT = REPO / "scripts" / "protocol-release-digest.py"

MASTER = textwrap.dedent("""\
    = A Protocol

    [#sec-out]
    == Out of Scope
    This text belongs to no section of the set.

    [#sec-collect-device-associated-infection]
    ==== Device-associated Infection
    Body A

    [#sec-collect-secondary-bloodstream-infection]
    ==== Secondary Bloodstream Infection
    Body B

    [#sec-def]
    == Infection Definitions
    === The First
    include::{locale-dir}/definitions/Definition-One.adoc[]

    === The Second
    Body D

    [#sec-dd]
    == Data Dictionary
    Also out.
""")

DEFINITION_ONE = textwrap.dedent("""\
    .. Definition One
    Definition body one

    NOTE: A note of the definition.
""")


def write_file(path: Path, text: str) -> None:
    """A text as LF, UTF-8, no BOM: the way every file of this repository stands, whatever the
    platform and whatever a writer's own defaults would make of the newlines."""
    with path.open("w", encoding="utf-8", newline="\n") as handle:
        handle.write(text)


def make_tree(tmp_path: Path, master: str = MASTER, definitions: dict[str, str] | None = None) -> Path:
    """A repository shape for the script: the master, the definitions directory, and po/ beside them."""
    tmp_path.mkdir(parents=True, exist_ok=True)
    (tmp_path / "doc").mkdir()
    write_file(tmp_path / "doc" / "master.adoc", master)
    definitions_dir = tmp_path / "doc" / "definitions"
    definitions_dir.mkdir()
    for name, text in (definitions or {"Definition-One.adoc": DEFINITION_ONE}).items():
        write_file(definitions_dir / name, text)
    (tmp_path / "po").mkdir()
    return tmp_path


def fixture_entries(fuzzy: bool = False, empty: bool = False) -> list[tuple[str, str, list[tuple[str, int]]]]:
    """One entry per text of the fixture tree, as po4a would write them, plus one of the out-of-set
    section. A fuzzy entry names itself in its refs, which is how the fixtures mark the flag."""
    master = "doc/master.adoc"
    definition = "doc/definitions/Definition-One.adoc"
    entries = [
        ("Body A", "Text A", [(master, 9)]),
        ("Body B", "Text B", [(master, 13)]),
        ("Definition body one", "Text C", [(definition, 2)]),
        ("A note of the definition.", "Text C2", [(definition, 4)]),
        ("Body D", "Text D", [(master, 19)]),
        ("This text belongs to no section of the set.", "Aussen", [(master, 5)]),
    ]
    if fuzzy:
        entries = [(m, t, [("fuzzy:0", 0)] + r) if m == "Body B" else (m, t, r) for m, t, r in entries]
    if empty:
        entries = [(m, "", r) if m == "Body D" else (m, t, r) for m, t, r in entries]
    return entries


def run_script(tmp_path: Path, extra: list[str] | None = None,
               env: dict[str, str] | None = None) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [
            sys.executable, str(SCRIPT),
            str(tmp_path / "po" / "documentation.de.po"),
            "--master", str(tmp_path / "doc" / "master.adoc"),
            "--definitions", str(tmp_path / "doc" / "definitions"),
            *(extra or []),
        ],
        capture_output=True, text=True, encoding="utf-8", env=env,
    )


def digest_of(tmp_path: Path, entries: list[tuple[str, str, list[tuple[str, int]]]],
              obsolete: list[tuple[str, str, list[tuple[str, int]]]] | None = None) -> str:
    write_catalogue(tmp_path, entries, obsolete)
    result = run_script(tmp_path)
    assert result.returncode == 0, result.stderr
    return json.loads(result.stdout)["digest"]


def write_catalogue(tmp_path: Path, entries: list[tuple[str, str, list[tuple[str, int]]]],
                    obsolete: list[tuple[str, str, list[tuple[str, int]]]] | None = None) -> None:
    """The catalogue the script reads, with each entry's source references as po4a writes them.

    Written as text, because polib keeps the `#:` comments of a file it read but writes none for an
    entry that was built in memory. Obsolete entries stand below a `#~` mark, with their last known
    reference above it, the way msgmerge leaves them.
    """
    blocks = []
    for msgid, msgstr, refs in entries:
        lines = [f"#: {path}:{line}" for path, line in refs if not str(path).startswith("fuzzy:")]
        if any(str(path).startswith("fuzzy:") for path, _ in refs):
            lines.append("#, fuzzy")
        lines += [f'msgid "{polib.escape(msgid)}"', f'msgstr "{polib.escape(msgstr)}"']
        blocks.append("\n".join(lines))
    text = 'msgid ""\nmsgstr ""\n"MIME-Version: 1.0\\n"\n"Content-Type: text/plain; charset=UTF-8\\n"\n\n'
    text += "\n\n".join(blocks)
    for msgid, msgstr, refs in obsolete or []:
        lines = [f"#: {path}:{line}" for path, line in refs]
        lines += [f'#~ msgid "{polib.escape(msgid)}"', f'#~ msgstr "{polib.escape(msgstr)}"']
        text += "\n\n" + "\n".join(lines)
    write_file(tmp_path / "po" / "documentation.de.po", text + "\n")


class TestDigest:
    def test_stable_under_a_reordering_of_the_catalogue(self, tmp_path):
        # Weblate may write the entries in another order; the digest covers the same pairs either way.
        tree = make_tree(tmp_path)
        entries = fixture_entries()
        first = digest_of(tree, entries)
        reordered = [entries[0]] + entries[:0] + entries[1:][::-1]
        assert digest_of(tree, reordered) == first

    def test_two_entries_on_one_line_survive_a_reordering(self, tmp_path):
        # Two texts referenced at one line tie in file and line; the msgid breaks that tie, so the
        # digest stands whichever order the catalogue holds them in.
        tree = make_tree(tmp_path)
        master = "doc/master.adoc"
        a = ("Body A", "Text A", [(master, 9)])
        b = ("Another body at the same line", "Text A2", [(master, 9)])
        rest = [entry for entry in fixture_entries() if entry[0] != "Body A"]
        assert digest_of(tree, [a, b] + rest) == digest_of(tree, [b, a] + rest)

    def test_moves_when_a_translation_changes(self, tmp_path):
        tree = make_tree(tmp_path)
        entries = fixture_entries()
        first = digest_of(tree, entries)
        changed = [(m, t + "!" if m == "Body D" else t, r) for m, t, r in entries]
        assert digest_of(tree, changed) != first

    def test_moves_when_the_english_of_a_text_changes(self, tmp_path):
        tree = make_tree(tmp_path)
        entries = fixture_entries()
        first = digest_of(tree, entries)
        write_file(tree / "doc" / "master.adoc", MASTER.replace("Body D", "Body D reworded"))
        changed = [(m, t, r) if m != "Body D" else ("Body D reworded", t, r) for m, t, r in entries]
        assert digest_of(tree, changed) != first

    def test_moves_when_a_text_joins_the_set(self, tmp_path):
        tree = make_tree(tmp_path)
        entries = fixture_entries()
        first = digest_of(tree, entries)
        wider = MASTER.replace("=== The Second", "=== The Second\nA sentence added to the chapter.")
        write_file(tree / "doc" / "master.adoc", wider)
        master = "doc/master.adoc"
        grown = entries + [("A sentence added to the chapter.", "Satz", [(master, 18)])]
        assert digest_of(tree, grown) != first

    def test_excludes_the_rest_of_the_master(self, tmp_path):
        tree = make_tree(tmp_path)
        base = fixture_entries()
        first = digest_of(tree, base)
        with_other = base + [("Also out.", "Aussen 2", [("doc/master.adoc", 25)])]
        # The out-of-set entry does not move the digest: it is not part of the set.
        assert digest_of(tree, with_other) == first

    def test_an_exotic_line_break_in_the_master_does_not_move_the_set(self, tmp_path):
        # po4a counts the lines its references name as newlines alone, so a form feed inside a line
        # must not split it into two: a reader that splits on every line break would push the
        # sections below it down a line and quietly widen the set at its last line.
        dirty = make_tree(tmp_path / "dirty", master=MASTER.replace("Body B", "\x0cBody B"))
        clean = make_tree(tmp_path / "clean")
        master = "doc/master.adoc"
        entries = fixture_entries() + [("A heading of the chapter after the set.", "Text X", [(master, 24)])]
        assert digest_of(dirty, entries) == digest_of(clean, entries)

    def test_excludes_obsolete_entries(self, tmp_path):
        tree = make_tree(tmp_path)
        entries = fixture_entries()
        first = digest_of(tree, entries)
        # An obsolete twin of a set text, kept with its last reference as msgmerge leaves it, and one
        # of its own: neither may be counted. The twin is what catches a reader that forgets the
        # `obsolete` mark, since its reference lies inside the set.
        assert digest_of(tree, entries, obsolete=[
            ("Body A", "Veraltet", [("doc/master.adoc", 9)]),
            ("Old wording gone.", "Alt", []),
        ]) == first

    def test_covers_the_definition_files_whole(self, tmp_path):
        # A second definition file joins the set on its own, without the master naming it.
        tree = make_tree(tmp_path)
        entries = fixture_entries()
        first = digest_of(tree, entries)
        wider = make_tree(tmp_path / "wider", definitions={
            "Definition-One.adoc": DEFINITION_ONE,
            "Definition-Two.adoc": ".. Definition Two\nDefinition body two\n",
        })
        grown = entries + [("Definition body two", "Text E", [("doc/definitions/Definition-Two.adoc", 2)])]
        assert digest_of(wider, grown) != first


class TestCompleteness:
    def test_lists_a_translation_marked_as_needing_editing(self, tmp_path):
        tree = make_tree(tmp_path)
        write_catalogue(tree, fixture_entries(fuzzy=True))
        result = run_script(tree)
        assert result.returncode == 0, result.stderr
        report = json.loads(result.stdout)
        assert report["incomplete"] == [{"msgid": "Body B", "reason": "in need of editing"}]

    def test_lists_an_empty_translation(self, tmp_path):
        tree = make_tree(tmp_path)
        write_catalogue(tree, fixture_entries(empty=True))
        result = run_script(tree)
        assert result.returncode == 0, result.stderr
        report = json.loads(result.stdout)
        assert report["incomplete"] == [{"msgid": "Body D", "reason": "empty"}]

    def test_reports_over_a_pipe_whose_encoding_cannot_print_a_msgid(self, tmp_path):
        # The report is read by a program, and a pipe may carry it through an encoding narrower than
        # UTF-8: the JSON holds ASCII alone, so a msgid in any script arrives intact over such a pipe.
        tree = make_tree(tmp_path)
        entries = [("Σώμα", "", r) if m == "Body A" else (m, t, r) for m, t, r in fixture_entries()]
        write_catalogue(tree, entries)
        result = run_script(tree, env={**os.environ, "PYTHONIOENCODING": "ascii"})
        assert result.returncode == 0, result.stderr
        assert json.loads(result.stdout)["incomplete"] == [{"msgid": "Σώμα", "reason": "empty"}]

    def test_reports_complete_when_every_translation_is_finished(self, tmp_path):
        tree = make_tree(tmp_path)
        write_catalogue(tree, fixture_entries())
        result = run_script(tree)
        assert result.returncode == 0, result.stderr
        assert json.loads(result.stdout)["incomplete"] == []


class TestRefusals:
    def test_refuses_a_master_without_a_named_section(self, tmp_path):
        tree = make_tree(tmp_path)
        narrowed = MASTER.replace("[#sec-def]\n", "[#sec-other]\n")
        write_file(tree / "doc" / "master.adoc", narrowed)
        write_catalogue(tree, fixture_entries())
        result = run_script(tree)
        assert result.returncode == 2
        assert "sec-def" in result.stderr

    def test_refuses_a_definitions_directory_without_files(self, tmp_path):
        tree = make_tree(tmp_path)
        for file in (tree / "doc" / "definitions").iterdir():
            file.unlink()
        write_catalogue(tree, fixture_entries())
        result = run_script(tree)
        assert result.returncode == 2
        assert "holds no definition file" in result.stderr

    def test_refuses_a_catalogue_it_cannot_read(self, tmp_path):
        tree = make_tree(tmp_path)
        write_file(tree / "po" / "documentation.de.po", "not a catalogue at all\n")
        result = run_script(tree)
        assert result.returncode == 2
        assert "cannot read" in result.stderr

    def test_refuses_a_catalogue_whose_bytes_are_no_utf8(self, tmp_path):
        tree = make_tree(tmp_path)
        write_catalogue(tree, fixture_entries())
        catalogue = tree / "po" / "documentation.de.po"
        catalogue.write_bytes(catalogue.read_bytes() + b"\xff\xfe\n")
        result = run_script(tree)
        assert result.returncode == 2
        assert "cannot read" in result.stderr

    def test_refuses_a_plural_entry_inside_the_set(self, tmp_path):
        # A text with plurals holds its translated forms in msgstr[n] lines, which the digest of one
        # translation per text does not reach: such an entry would pass as its empty singular, so a
        # catalogue that holds one inside the set is refused rather than digested wrong. The header
        # names the two forms, so the file is a catalogue gettext would accept.
        tree = make_tree(tmp_path)
        write_file(tree / "po" / "documentation.de.po",
                   'msgid ""\nmsgstr ""\n"MIME-Version: 1.0\\n"\n'
                   '"Content-Type: text/plain; charset=UTF-8\\n"\n'
                   '"Plural-Forms: nplurals=2; plural=(n != 1);\\n"\n\n'
                   '#: doc/master.adoc:9\nmsgid "A text with more than one form"\n'
                   'msgid_plural "Forms of it"\nmsgstr[0] "Text A"\nmsgstr[1] "Text As"\n')
        result = run_script(tree)
        assert result.returncode == 2
        assert "plural" in result.stderr
