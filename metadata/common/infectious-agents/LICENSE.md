# Licensing

The content in this directory is compiled from multiple upstream data sources, each with its own copyright and licence terms. Full citations and source URLs are in [`README.md`](README.md).

While the repository as a whole is licensed under the [MIT License](https://spdx.org/licenses/MIT.html), we cannot relicense the upstream content under terms that conflict with the licences chosen by its authors. The effective licence for this directory is therefore the strictest of the applicable upstream licences: the Creative Commons [Attribution-NonCommercial-NoDerivatives 4.0 International (CC BY-NC-ND 4.0)](https://creativecommons.org/licenses/by-nc-nd/4.0/) licence.

Because the MycoBank licence includes a "NoDerivatives" clause, we asked the MycoBank curators in January 2023 whether NeoIPC may use MycoBank's taxon names, with their MycoBank identifiers as links to the source, in its compiled list of infectious agents, which could be seen as an adaptation of theirs. They replied that this use is fine as long as the source is credited. We take that approval to cover the list as compiled, each MycoBank name's place in the classification included.

In addition, NHSN-derived content carries the CDC [requirements](https://www.cdc.gov/other/agencymaterials.html) for use of agency materials, which apply on top of the CC BY-NC-ND 4.0 terms above.

## Scope: This Directory, Not the Translation Catalogue or Factual Extracts

The terms above govern **the content of this directory** — `NeoIPC-Infectious-Agents.yaml` and its reporting classification, `NeoIPC-Infectious-Agent-Reporting-Groups.yaml`, the per-locale overlays generated from them, and the AsciiDoc output built from them.

### The Translation Catalogue

The terms above do **not** determine the licence of the gettext translation catalogue (`po/infectious_agents.pot` and `po/infectious_agents.<lang>.po`), which is published under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). The licence of a source directory is not automatically the licence of the strings extracted from it; what governs a catalogue is what the catalogue actually contains. Here the extraction is limited to the ontology's `Name`, `ConceptType`, and `Value` keys, to the names and definitions of the reporting classification's groups and the names of its attributes and their values, and to the standalone list's `Output-Header` and `Output-Footer`, so every entry is a taxonomic name or synonym, a rank label (`Species`, `Genus`, `Subfamily`), a controlled value or list label (`Unknown`, `Not listed`, `Recorded Resistances`), NeoIPC's own name or definition of a reporting group or name of an attribute or value (`Moulds`, `Gram reaction`, `Aerobic`), or the text of that header and footer: NeoIPC's own introduction, and the citations, licence notices, and CDC disclaimer that attribute the sources. None of the upstream descriptions, authorities, per-name references, or verification apparatus — the material these licences exist to protect — is carried across, and individual taxonomic names and rank labels are not subject to copyright in any case, being names and short phrases.

A NoDerivatives term could not apply to a translation catalogue in any event: a translation **is** a derivative work, so a catalogue published under CC BY-NC-ND could not lawfully be translated at all, which is the catalogue's only purpose.

### Factual Extracts

Nor do the terms above govern an output that carries, for each infectious agent, nothing but

1. its `Id`;
2. its name and synonyms, and which name is a synonym of which;
3. its rank (`ConceptType`) and its lineage: the names and ranks of the nodes above it, NeoIPC's own among them;
4. the source its name is taken from and the identifier of its record there, which the output may render as a link to that record;
5. the common-commensal status and the resistance categories (`MRSA`, `VRE`, `3GCR`, `Carbapenems`, `Colistin`) that NeoIPC assigns to it, in the ontology or in its frozen CSVs;
6. the reporting group that NeoIPC assigns to it in the reporting classification, with the groups above that group and the ECDC category each carries, and, for a bacterium, its Gram reaction and oxygen requirement;

nor an output that carries, with or without these, the definitions of the reporting groups themselves, that is, nothing but

7. each group's name, its `Definition`, the group above it, and its ECDC category;
8. the members of each group and the assignments of the Gram reaction and the oxygen requirement, each member and assignment with items 2 to 4 for the node it names;
9. the `Evidence` of each group, member, and assignment: identifiers (DOI or PMID), which the output may render as links to the works they identify;

with NeoIPC's own labels for these, and an attribution of the sources, which the last paragraph of this section requires of the outputs NeoIPC publishes. Such an output falls outside the CC BY-NC-ND 4.0 terms above and is licensed with the work that carries it. The *List of Infectious Agents* appendix of the NeoIPC Core Surveillance Protocol, whether built from this directory's CSV files or from its ontology, with the definitions of the reporting groups printed there, the infectious-agent tables bundled with the neoipcr R package, and the infectious-agent tables of the NeoIPC reports are such outputs. The standalone list of infectious agents built from this directory is not: it is the directory's own publication, carried by no other work, and stays under the terms above in every form, its CSV form, which carries the items above alone, included.

The reasoning is the catalogue's. The `Id`s, the infectious-agent groups, the resistance categories, and the labels are NeoIPC's own, and so is the common-commensal status where the NHSN Organism List is silent or where a node's `Comments.CommonCommensal` says NeoIPC departs from it; elsewhere NeoIPC takes the status from that list, whose CDC requirements the next paragraph keeps. The reporting classification is NeoIPC's own too, its definitions included, which the CC BY 4.0 catalogue carries as well: its groups follow the categories of ECDC's protocol for the surveillance of healthcare-associated infections in intensive care units, whose reproduction ECDC authorizes provided the source is acknowledged, and its Gram reactions and oxygen requirements state, like the names, biological knowledge that the literature establishes, cited by DOI or PMID, or that culture collections record, cited by the DOI of the strain's record in BacDive, whose content is licensed CC BY 4.0. Names and rank labels are not subject to copyright. Apart from NeoIPC's own nodes (its infectious-agent groups and the top-level `Viruses` and `Eukaryota`) and the few nodes whose `Comments.Background` says the list places them otherwise, the lineage is each name's place in the classification its source publishes, for the infectious agents NeoIPC selected. Like the names, it states biological knowledge, how the taxa are related, which the taxonomic literature establishes and the sources record, and NeoIPC carries it only for a small selection of each source's names. None of the upstream descriptions, authorities, per-name references, or verification apparatus is carried across. An identifier of a work is a fact about it, and citing it reproduces nothing of the work. An output that adds anything else from this directory, such as the `Output-Header`'s introduction or the `Reason` of a member or an assignment, is governed by the terms above.

This concerns the CC BY-NC-ND 4.0 terms only. The CDC requirements for the use of agency materials still apply wherever NHSN-derived content is reproduced, and names translated through the catalogue keep the catalogue's CC BY 4.0 terms. An output NeoIPC publishes this way must attribute the sources that [`README.md`](README.md) lists; where it prints none of a source's own names or terms, naming this list with a link to that README does so.
