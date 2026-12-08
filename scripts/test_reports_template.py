#!/usr/bin/env python3
"""Regression test for po/reports.pot: the template carries the strings translators must reach.

po4a regenerates the template and Weblate offers what the template carries, so a key named in
po/reports.po4a.cfg's keys list but missing from the generation reaches no translator: the report
renders that opening in English however well the catalogue is configured, and every other gate
stays green over it — the keys list, the report code and the committed catalogues can all name a
form the template lacks.

The check reads the catalogue with gettext's own parser, as the other catalogue tests under
scripts/ do, not with regular expressions over its text. Each opening is pinned to the key po4a
writes into the unit's extracted comment, which is what ties a form to its key: matching on
text alone is fragile, as several of the forms share their wording and differ only in number.
The keys and forms stand as reports/common.yaml has them,
the four the selector in reports/common/helpers.R chooses among by agent and infection count.
"""

from pathlib import Path

import polib

REPO = Path(__file__).resolve().parent.parent

# The four openings of reports/common.yaml, by the keys the selector reads.
# Each closes its own sentence, secondary-infection tail included, so the
# omission note can replace the whole sentence.
OPENINGS = {
    "infectious_agents_recorded": (
        "{agent_count} infectious agents were recorded in {infection_count} microbiologically confirmed infections, in the primary infection or a secondary bloodstream infection following it."
    ),
    "infectious_agents_recorded_agents_one": (
        "{agent_count} infectious agent was recorded in {infection_count} microbiologically confirmed infections, in the primary infection or a secondary bloodstream infection following it."
    ),
    "infectious_agents_recorded_infections_one": (
        "{agent_count} infectious agents were recorded in {infection_count} microbiologically confirmed infection, in the primary infection or a secondary bloodstream infection following it."
    ),
    "infectious_agents_recorded_infections_one_agents_one": (
        "{agent_count} infectious agent was recorded in {infection_count} microbiologically confirmed infection, in the primary infection or a secondary bloodstream infection following it."
    ),
}


def test_reports_template_carries_the_infectious_agent_openings():
    catalogue = polib.pofile(str(REPO / "po" / "reports.pot"))
    # polib keeps po4a's extracted comment (`#.`) as `comment`; it names the key the
    # unit was extracted under. Several sources can share a leaf key, so units are
    # collected, not overwritten: a second unit would leave the first unasserted.
    units = {}
    marker = "type: Hash Value: "
    for entry in catalogue:
        if entry.comment and marker in entry.comment:
            units.setdefault(entry.comment.split(marker, 1)[1], []).append(entry)

    for key, form in OPENINGS.items():
        found = units.get(key, [])
        assert len(found) == 1, (
            f"po/reports.pot carries {len(found)} units for {key}; regenerate it with "
            "scripts/Invoke-Localization.ps1 -Update -Config reports"
        )
        assert found[0].msgid == form, f"the unit for {key} carries a different form"
