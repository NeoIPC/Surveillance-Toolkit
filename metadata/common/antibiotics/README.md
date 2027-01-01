# Antibiotics

The canonical source of the NeoIPC antimicrobial-substance domain: the DHIS2 `NEOIPC_ANTIMICROBIAL_SUBSTANCES`
option set, its `ATC5` / `WHO_AWARE` option groups & group-sets, and the printed Core-Protocol antibiotic list.

**Scope: systemic antibiotics only** — essentially the WHO ATC `J01` branch ("Antibacterials for systemic use")
plus a few deliberately-added systemic non-J01 substances (e.g. Rifampicin, Secnidazole); oral/non-absorbed,
combination and topical agents are excluded.

**Conventions for editing these files:**

- **Codes are append-only** — a stored data value *is* the option `id`, so never rename or remove one. A new
  substance takes its WHO ATC-7 code as `id`; an ATC-less substance uses a `tmp_NNN` id; an `_O` / `_P` route suffix
  is used only where the oral and parenteral forms fall in **different** AWaRe categories.
- **Names** are the clinician-facing display forms (e.g. "Amoxicillin/Clavulanic-acid", "Minocycline (i. v.)").
- **At most one group per group-set** — `atc_group` selects the substance's single ATC group and `aware_category`
  its single AWaRe group. A substance placed in two groups of the same set corrupts the downstream report
  aggregation.

## Files

| File | Contents |
|------|----------|
| `NeoIPC-Antibiotics.csv` | The substance/option table — `id, atc_code, name, atc_group, aware_category, uid`. One row per DHIS2 option (the **systemic** antibiotics — the WHO ATC `J01` branch plus a few deliberately-added systemic non-J01 substances). The WHO **AWaRe** classification is folded in as the `aware_category` column. |
| `NeoIPC-Antibiotic-Groups.csv` | The 34 WHO ATC **level-4** chemical subgroups — `code, name, shortName, uid`. A substance joins a group by its `atc_group` column; the `ATC5` option-group-set is built from these. Carries **no `description`**: only 17 of 34 groups ever had one, nothing consumed them, and being verbatim WHOCC prose they were this directory's largest block of reproduced upstream text, so the column was dropped (see [Translations](#translations)). |
| `NeoIPC-Antibiotic-AWaRe-Groups.csv` | The 3 WHO **AWaRe** groups — `code, category, name, shortName, description, uid`. A substance joins by its `aware_category`; the `WHO_AWARE` option-group-set is built from these. |
| `WHO-AWaRe-Classification-2025.csv` | A faithful extract of the classification worksheet of WHO's AWaRe classification of 2025 — `antibiotic, class, atc_code, category, listed_on_eml_2025, notes`, all 268 entries of `B09489-eng.xlsx` (doi:10.2471/B09489); faithful apart from WHO's non-breaking spaces normalized to plain ones, and without the worksheet's opening note on the classification's intended use, which stays in WHO's publication. Reproduced here under this directory's own terms; nothing generates from it — the content check `AntibioticsContent.Tests.ps1` holds every substance's `aware_category` to it, so the fold cannot drift from the edition it follows. |
| `ListElements.csv` | The printed-list UI labels (the `New-AntibioticsList` table headers). |

The DHIS2 metadata (option set + option groups + group-sets, with localized `translations[]`) is **generated** from
these sources by the NeoIPC-Tools pipeline — they are not hand-maintained DHIS2 objects.

**DHIS2 identity comes from source.** Each option's / group's `uid` column is its DHIS2 UID; a **blank** `uid` (e.g. a
not-yet-deployed substance such as an oral route-split) is minted deterministically on generation. The option set's
and the two option-group-sets' UIDs are fixed-code singletons and live in the NeoIPC-Tools module constants (a `uid`
column would be a one-row file). These `uid` values are the UIDs the deployment already assigned, so the generated
package keeps the deployed ids. When adding an object that already exists in DHIS2, set its `uid` to the deployed UID;
for a genuinely new one, leave `uid` blank (it mints). The deployment export is otherwise read only for sharing,
never for identity.

## Translations

Antibiotic translations live in a single bilingual gettext catalogue **`po/antibiotics.pot` + `po/antibiotics.<lang>.po`**,
keyed by the English string. It covers the substance names, all antibiotic group / group-set names and shortNames, the
AWaRe group and group-set descriptions, and the printed-list UI labels. The **ATC group descriptions are deliberately
not carried**: only 17 of 34 groups ever had one, nothing consumed them and none had been translated, and being
WHOCC prose they were the sharpest edge of this directory's licensing question. The column is gone from
`NeoIPC-Antibiotic-Groups.csv`, so the generated DHIS2 option groups carry no description either — nothing consumed
them, and none had been translated. Regenerate the catalogue with `./scripts/Invoke-Localization.ps1 -Update -Config antibiotics`
(or as part of `-Config all`). The previous `NeoIPC-Antibiotics.<lang>.csv` / `ListElements.<lang>.csv` translation
sidecars and the standalone `WHO-AWaRe-Classification-2021.csv` are **retired** (folded into the files above + the PO).

### This Catalogue Is Not on Weblate, and Cannot Be

Most NeoIPC catalogues are hosted on [Hosted Weblate](https://hosted.weblate.org/projects/neoipc/) for community
translation — reports, protocol documentation, infectious agents, DHIS2 metadata, and the glossary. This one is not,
and unlike the PowerShell message strings, which are simply not registered yet, it cannot be. Hosted Weblate's free
plan requires every component to carry a **free (libre) licence**, and a **NonCommercial** term is not one — so the
component was rejected as *"does not meet the Libre hosting conditions"* and has been removed.

The sibling infectious-agent catalogue **was** relicensed from CC BY-NC-ND to CC BY 4.0, on the reasoning that po4a
extracts only taxonomic names and synonyms, rank labels, controlled values and list labels, and the standalone list's
header and footer from it, NeoIPC's introduction and the sources' citations and notices — none of the upstream
material the licence exists to protect, and names are not copyrightable in any case — and the same reasoning puts
that list's factual extracts, such as the Core Protocol's list of infectious agents, outside its directory's terms.
Neither argument simply transfers here. Dropping the ATC
group descriptions removed the clearest block of reproduced prose, but two things still carry upstream expression: the
**AWaRe group and group-set descriptions**, which define the three categories and are retained because they are
clinically meaningful to anyone reading a report; and, less obviously but more substantially, the **classification
itself** — which substance sits in which ATC group and which AWaRe category is WHO's editorial work, and a selection
and arrangement of that kind is what a database right protects even where the individual names are not copyrightable.
The infectious-agent list's lineage, which its factual extracts carry, is a classification too: apart from NeoIPC's own
nodes (its infectious-agent groups and the top-level `Viruses` and `Eukaryota`) and the few nodes whose
`Comments.Background` says the list places them otherwise, it is each name's place in the classification its source
publishes, for prokaryotes the arrangement LPSN chooses among those the taxonomic literature
publishes, for fungi MycoBank's, and for viruses the taxonomy ICTV ratifies. That list's terms rest on what such a
classification records, how the infectious agents are related, whereas an ATC group and an AWaRe category sort
substances by schemes made for a purpose: the ATC, developed in Norway from the European Pharmaceutical Market Research
Association's classification and recommended by WHO since 1981 for drug-utilization studies, and AWaRe, which WHO
devised for antibiotic stewardship.

So the licence question is a legal judgement, not a mechanical one, and it has not been settled — the CC BY-NC-SA
3.0 IGO declaration stands until it is. Anyone tempted to relicense this catalogue on the strength of the
infectious-agent precedent should read that paragraph again first.

Two consequences follow, both deliberate:

- **The `.po` files are repository-owned.** The catalogue-ownership rule that makes Weblate the sole writer of a `.po`
  does not apply to them: `Export-NeoIPCAntibioticTranslation` writes both the `.pot` and each `.po`, and the
  continuous-integration gate that rejects hand-written changes to Weblate-owned catalogues deliberately excludes them.
- **Translations are contributed through this repository** — a pull request against `po/antibiotics.<lang>.po` — rather
  than through Weblate. There is no bot to overwrite them.

If the licence question is ever resolved in favour of a free licence, the component can be registered on Weblate and
both consequences above reversed.

### WHO's Disclaimer

The catalogues translate the descriptions of the AWaRe categories, so this section carries the disclaimer that WHO asks
of a translation of its classification, whose citation is under [Attribution](#attribution). It holds for every language:

> This translation was not created by the World Health Organization (WHO). WHO is not responsible for the content or
> accuracy of this translation. The original English edition shall be the binding and authentic edition.
>
> Diese Übersetzung wurde nicht von der Weltgesundheitsorganisation (WHO) erstellt. Die WHO ist nicht für den Inhalt oder
> die Richtigkeit dieser Übersetzung verantwortlich. Verbindlich und maßgeblich ist die englische Originalausgabe.
>
> Цей переклад не створений Всесвітньою організацією охорони здоровʼя (ВООЗ). ВООЗ не несе відповідальності за зміст або
> точність цього перекладу. Обовʼязковим і автентичним є оригінальне видання англійською мовою.

### The German Names

Artificial intelligence (machine translation) wrote most of `po/antibiotics.de.po`: the names of the ATC groups, the AWaRe
descriptions, and 184 of the 244 substances, whose names were compared with those in the official German ATC index of
2026. Only the English text is authoritative.

The substances have their German International Nonproprietary Names, an ester's in one word, and combinations take a
solidus as in the English list. The names of the ATC groups are chosen by NeoIPC and not taken from the official German
ATC index, which forbids reprinting any part of it without permission. Where a class has only one usual German name, such
as "Carbapeneme", the two are the same. The AWaRe categories keep their English names, Access, Watch, and Reserve.

### The Ukrainian Names and Their Sources

`po/antibiotics.uk.po` is an unofficial translation by artificial intelligence (machine translation), and no expert has
reviewed it yet. Only the English text is authoritative.

**Substances** take the names that the Ministry of Health of Ukraine uses in its lists by AWaRe category, from the first
of these two orders that names the substance:

1. Order No. 1328 of 2026-09-09, standard «Раціональне застосування протимікробних лікарських засобів з лікувальною та
   профілактичною метою у закладах охорони здоровʼя, що надають спеціалізовану медичну допомогу», annex 5
   ([PDF](https://www.dec.gov.ua/files/h8EAnI4jOO/dn_1328_09092026_dod_2.pdf)), which adapts the 2025 classification.
2. Order No. 1513 of 2023-08-23, standard «Раціональне застосування антибактеріальних і антифунгальних препаратів з
   лікувальною та профілактичною метою», annex 3
   ([PDF](https://moz.gov.ua/uploads/9/49094-dn_1513_23082023_dod.pdf)), which follows the 2021 classification.

A route is written as the orders write it, «(в/в)» for "(i. v.)" and «(per os)» for "(oral)", and only where the English
name has one. The catalogue departs from the orders' text in these names:

| Substance | Ukrainian | Reason |
|-----------|-----------|--------|
| Rolitetracycline | Ролітетрациклін | misprinted «Політетрациклін» in order No. 1513 |
| Phenoxymethylpenicillin | Феноксиметилпеніцилін | misprinted «Феноксіметилпеніцилін» in order No. 1513 |
| Sulfamethoxypyridazine | Сульфаметоксипіридазин | misprinted «Сульфаметоксипіридзин» in order No. 1513 |
| Rosoxacin | Розоксацин | misprinted «Разоксацин» in order No. 1513 |
| Dalfopristin/Quinupristin | Дальфопристин/хінупристин | «Дальфопрістин-хінупристин» in order No. 1513, two spellings of one ending |
| Pristinamycin | Пристинаміцин | «Прістінаміцин» in order No. 1513; spelled as the two names above it |
| Piromidic-acid | Піромідова кислота | «Піромидієва кислота» in order No. 1513; the ending of «Піпемідова кислота» in order No. 1328 |
| Ceftolozane/Tazobactam | Цефтолозан/тазобактам | «/» between the parts of a combination, as in the orders' other names |
| Procaine-benzylpenicillin | Прокаїн-бензилпеніцилін | hyphen, as in the orders' other names of its kind |
| Cefcapene-pivoxil | Цефкапену-півоксил | hyphen, as in the orders' other names of its kind |
| Cefpodoxime-proxetil | Цефподоксиму-проксетил | order No. 1513's name of the ester, since order No. 1328 names cefpodoxime alone |
| Cefditoren-pivoxil | Цефдиторену-півоксил | the ester, as in order No. 1513, spelled as in order No. 1328 |
| Ticarcillin/clavulanic acid | Тикарцилін/клавуланова кислота | in neither order's lists; put together from its parts as order No. 1513's lists spell them |

**ATC groups** take the wording of the pharmacotherapeutic group in the product information that the Ministry approved for
the medicines registered under the group's code, as the
[State Register of Medicinal Products](http://www.drlz.com.ua/ibp/zvity.nsf/all/zvit/$file/reestr.csv) gives it (read
2026-12-23), and of several wordings one that names the group itself, the most frequent where one leads. The generations
of the cephalosporins, which the product information gives in words or in numerals, are in words, and `J01CR` takes the most
frequent wording that keeps the "incl." of the ATC name, since the commonest one leaves out the combinations without a
beta-lactamase inhibitor. For nine groups no registered medicine names the group, seven of them having none, and their
names are NeoIPC's own, formed as the others are.

| Group | Ukrainian | Source |
|-------|-----------|--------|
| J01AA | Тетрацикліни | product information |
| J01BA | Амфеніколи | product information |
| J01CA | Пеніциліни широкого спектра дії | product information |
| J01CE | Пеніциліни, чутливі до дії бета-лактамаз | product information |
| J01CF | Пеніциліни, стійкі до дії бета-лактамаз | NeoIPC |
| J01CG | Інгібітори бета-лактамаз | NeoIPC |
| J01CR | Комбінації пеніцилінів, у тому числі з інгібіторами бета-лактамаз | product information |
| J01DB | Цефалоспорини першого покоління | product information |
| J01DC | Цефалоспорини другого покоління | product information |
| J01DD | Цефалоспорини третього покоління | product information |
| J01DE | Цефалоспорини четвертого покоління | product information |
| J01DF | Монобактами | product information |
| J01DH | Карбапенеми | product information |
| J01DI | Інші цефалоспорини та пенеми | NeoIPC |
| J01EA | Триметоприм та його похідні | NeoIPC |
| J01EB | Сульфаніламіди короткої дії | product information |
| J01EC | Сульфаніламіди середньої тривалості дії | NeoIPC |
| J01ED | Сульфаніламіди тривалої дії | product information |
| J01EE | Комбінації сульфаніламідів і триметоприму, включаючи похідні | product information |
| J01FA | Макроліди | product information |
| J01FF | Лінкозаміди | product information |
| J01FG | Стрептограміни | NeoIPC |
| J01GA | Стрептоміцини | NeoIPC |
| J01GB | Інші аміноглікозиди | product information |
| J01MA | Фторхінолони | product information |
| J01MB | Інші хінолони | NeoIPC |
| J01XA | Глікопептидні антибіотики | product information |
| J01XB | Поліміксини | product information |
| J01XC | Стероїдні антибактеріальні засоби | NeoIPC |
| J01XD | Похідні імідазолу | product information |
| J01XE | Похідні нітрофурану | product information |
| J01XX | Інші антибактеріальні засоби | product information |
| J04AB | Антибіотики | product information |
| P01AB | Похідні нітроімідазолу | product information |

The names of the AWaRe categories, «Доступ», «Спостереження», and «Резерв», are both orders'. The groups' short names, the
descriptions, and the labels are NeoIPC's own.

### The Names in the Other Languages

The Afrikaans, Dutch, Estonian, French, Greek, Hebrew, Italian, Lithuanian, Nepali, Spanish, Swedish, and Turkish
catalogues are unofficial translations by artificial intelligence (machine translation), but for 158 of the 304 Spanish
texts, which are older. No expert has reviewed them yet. Only the English text is authoritative.

**Substances** have their International Nonproprietary Names in the language. Where a source below names a substance, the
catalogue follows it; the other names are formed like their relatives in the same source. An ester or a salt is named
where the English names it, a combination takes a solidus as in the English list, and each of its parts has the name that
it has alone.

| Language | Source of the substances' names (read 2026-12-29 and 2026-12-30) |
| --- | --- |
| Afrikaans | South African package inserts in Afrikaans, such as those of [Zinacef](https://www.sahpra.org.za/wp-content/uploads/2020/02/Zinacef_PI_GSK_MCC-format-9-March-2018.pdf), [Augmentin](https://www.sahpra.org.za/wp-content/uploads/2020/02/Augmentin-Tablets_PI_GSK_MCC-format-02-February-2016.pdf), and [Ranclav](https://sunpharma.com/wp-content/uploads/2026/05/AFR-pil-ranclav-1g_april-2025.pdf). They write the cephalosporins with "kef-" or "sef-"; the catalogue has "kef-" throughout |
| Dutch | no list found; the manner of the Dutch and Belgian authorities' texts |
| Estonian | State Agency of Medicines, *Eesti ravimistatistika 2025* ([PDF](https://www.ravimiamet.ee/sites/default/files/documents/2026-03/DPD%202025%20EST.pdf)) and *Statistika aastaraamat 2023* ([PDF](https://www.ravimiamet.ee/sites/default/files/documents/2023-12/Ravimiamet_aastaraamat_2023_0.pdf)) |
| French | Santé publique France, report on antibiotics of 2022 ([PDF](https://www.santepubliquefrance.fr/sites/default/files/rdd/document/733211_spf00005323.pdf)); beyond it no authority's list consulted, Wikipedia's [list by ATC code](https://fr.wikipedia.org/wiki/Classe_ATC_J01) as evidence |
| Greek | the drug database Galinos, [ATC group J01](https://www.galinos.gr/web/drugs/main/atccodes/J01C) and its siblings |
| Hebrew | no list in Hebrew letters found; the Ministry of Health's circulars on antibiotics before operations ([2001](https://www.gov.il/BlobFolder/policy/mr24-2001/he/files_circulars_mr_mr24_2001.pdf)) and on resistant bacteria ([2022](https://www.gov.il/BlobFolder/policy/mr15-2022/he/files_circulars_mr_mr15_2022.pdf)) and Wikidata for the common substances. The rare ones are spelled by their sound |
| Italian | Italian Medicines Agency (AIFA), [list of the ATC codes](https://drive.aifa.gov.it/farmaci/atc.csv) |
| Lithuanian | State Medicines Control Agency, orders on the Lithuanian names of the European Pharmacopoeia's substances ([TAIS.274221](https://e-seimas.lrs.lt/rs/legalact/TAD/TAIS.274221/), [TAIS.345822](https://e-seimas.lrs.lt/rs/legalact/TAD/TAIS.345822/)) |
| Nepali | none: the substances keep their English names |
| Spanish | no authority's list consulted; Wikipedia's [list by ATC code](https://es.wikipedia.org/wiki/Anexo:C%C3%B3digo_ATC_J01) as evidence, and for the quinolones' ending WHO's correction of "garenoxacina" to "garenoxacino" (*Recommended INN: List 59*, [PDF](https://cdn.who.int/media/docs/default-source/international-nonproprietary-names-(inn)/rl59.pdf)) |
| Swedish | the ATC register of [Fass](https://fass.se/health/atc/j01aa), the Swedish pharmaceutical industry's drug information |
| Turkish | Ministry of Health, guide on the surveillance of antibiotics in intensive care of 2025 ([PDF](https://www.hider.org.tr/kilavuzlar-pdf/ulusal/sb/Yo%C4%9Fun%20Bak%C4%B1m%20%C3%9Cnitelerinde%20Antibiyotik%20Kullan%C4%B1m%20S%C3%BCrveyans%C4%B1%202025.pdf)); beyond it Wikipedia's [list by ATC code](https://tr.wikipedia.org/wiki/ATC_kodu_J01) as evidence |

**ATC groups** have the usual class names of each language, chosen by NeoIPC; where a class has only one usual name, it
is the same as in the ATC index's edition in that language. **The AWaRe categories** are "Acceso", "Precaución", and
"Reserva" in Spanish and "Erişim", "İzleme", and "Rezerv" in Turkish, after the Ministry of Health's national plan on
antimicrobial resistance, and keep their English names in the other ten languages.

## Attribution

- **WHO ATC/DDD** — the ATC codes, the substance names and the ATC group names are based on
  information from the [WHO Collaborating Centre for Drug Statistics Methodology, Oslo](https://www.whocc.no/),
  edition **2026** (WHO Collaborating Centre for Drug Statistics Methodology, ATC classification index with DDDs,
  2026. Oslo, Norway 2026)
  ([ATC/DDD copyright & disclaimer](https://atcddd.fhi.no/copyright_disclaimer/)). Reproduced here for NeoIPC's
  **non-commercial** infection-surveillance use, with attribution; the ATC classification is reproduced unchanged
  (translations are added localizations, not alterations of the classification): every ATC code carried here exists
  in the 2026 index under the group recorded beside it, and all 34 group names are that index's level-4 names
  verbatim — including the index's own terse `J04AB` "Antibiotics" and `P01AB` "Nitroimidazole derivatives". To keep
  WHO ATC *codes* out of the public translation files, the translation catalogue is
  keyed by the English **name**, never the ATC code.
- **WHO AWaRe** — The selection and use of essential medicines, 2025: WHO AWaRe (access, watch, reserve)
  classification of antibiotics for evaluation and monitoring of use. Geneva: World Health
  Organization; 2025. <https://doi.org/10.2471/B09489>. Licence:
  [CC BY-NC-SA 3.0 IGO](https://creativecommons.org/licenses/by-nc-sa/3.0/igo/).

## Licensing

The repository as a whole is MIT-licensed, but this directory is a **derivative** of the WHO AWaRe classification (CC BY-NC-SA 3.0 IGO). ShareAlike requires the derivative to keep the same licence, so the effective licence is **CC BY-NC-SA 3.0 IGO**; the ATC codes and the English group names it also carries are reproduced unchanged from the WHOCC ATC/DDD index, not adapted, with unofficial names in other languages beside them, and its substance names are display forms of International Nonproprietary Names (the ATC group *descriptions* are no longer carried at all — see [Translations](#translations)). See [`LICENSE.md`](LICENSE.md) for the full reasoning.
