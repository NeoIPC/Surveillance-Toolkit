# Translating into German

For everyone who translates into German in [Weblate](https://hosted.weblate.org/projects/neoipc/), reviews
German there, or has software draft it. Read [the general guide](../translating.md) first: it explains the
catalogues, their readers, the markup, and the checks. This guide adds what holds for German alone.

The settled terms stand in the table beside it, [`de-terms.tsv`](de-terms.tsv), each with its source. The
project's glossary wins over the table and over this guide.

**What a text's state on Weblate means:** *Translated* says only that there is a text. A draft that a machine
wrote counts as *translated*, just as a person's does, so the state is no evidence that anybody has read it.
*Approved* means that a person who may judge the text has read it. Take an approved text as a model before a
translated one, and compare a translated one with the English before you copy from it.

## Which Source Decides

The English is binding. For the German wording, the first source in this list that has the term decides:

1. the project's glossary;
2. the texts of the DHIS2 forms: a field, an option, a form, or a message is called what the form calls it, in
   every other product as well; the one exception is the three types of surgical site infection, which are named
   under *Defined Terms That Must Not Blur*;
3. the German of the Core Protocol;
4. the German of the reports;
5. for antibiotics and their groups, the official German version of the ATC index;
6. for spelling, the official rules and word list of the Rat für deutsche Rechtschreibung;
7. for spaces, percent signs, and dates, DIN 5008.

| Short name | Document | What it settles | Where |
| --- | --- | --- | --- |
| glossary | the project's glossary | its controlled terms and abbreviations | [Weblate](https://hosted.weblate.org/projects/neoipc/neoipc-glossary/de/) |
| form | the texts of the DHIS2 forms | fields, options, forms, criteria of the definitions | [Weblate](https://hosted.weblate.org/projects/neoipc/neoipc-dhis2-metadata/de/) |
| protocol | NeoIPC Core Protocol | definitions, procedures of the surveillance, formulas | [Weblate](https://hosted.weblate.org/projects/neoipc/neoipc-core-surveillance-protocol/de/) |
| reports | the five reports | statistics, names of tables and measures, interpretation | [Weblate](https://hosted.weblate.org/projects/neoipc/neoipc-reports/de/) |
| list of infectious agents | the NeoIPC list of infectious agents | names, ranks, reporting groups, „Nicht aufgeführt“ and „Nicht identifizierbar“ | [Weblate](https://hosted.weblate.org/projects/neoipc/neoipc-infectious-agents/de/) |
| app | the NeoIPC app | its buttons, options, and messages | [Weblate](https://hosted.weblate.org/projects/neoipc/neoipc-app/de/) |
| ATC index | Bundesinstitut für Arzneimittel und Medizinprodukte (BfArM), *Anatomisch-therapeutisch-chemische Klassifikation mit Tagesdosen. Amtliche Fassung des ATC-Index mit DDD-Angaben für Deutschland im Jahr 2026* | names of antibiotics and of their groups, such as „Cephalosporine der 3. Generation“ and „Carbapeneme“ | [bfarm.de](https://www.bfarm.de/DE/Kodiersysteme/Klassifikationen/ATC/_node.html) |
| official spelling | Rat für deutsche Rechtschreibung, *Amtliches Regelwerk der deutschen Rechtschreibung*, 2024 | spelling, hyphens, punctuation | [rechtschreibrat.com](https://www.rechtschreibrat.com/) |
| DIN 5008 | DIN 5008, rules for writing and layout in text processing | spaces, percent signs, dates | not freely available |

**Where no source has the term,** choose the word that a German neonatologist or infection-prevention nurse
would say, use it throughout, and say in a comment that it rests on usage. Do not coin an abbreviation, and do
not translate word for word to be on the safe side. The same English gets the same German, except where the
grammar of the place asks for another form.

**The end of surveillance has two forms.** In a sentence it is the glossary's „Ende der Surveillance“ („Grund für das
Ende der Surveillance“). The names of forms and fields have „Surveillance-Ende“: „Surveillance-Ende-Formular“,
„Datum des Surveillance-Endes“. Write such a name as the form has it, even where Weblate's glossary check objects.

## Numbers, Units, and Dates

DIN 5008 asks for a space in the places where rules 1, 2, and 7 have one. Its text is not freely available, so
no clause is given here. That the space is the narrow no-break space (U+202F) is the project's choice.

| No. | What | Write | Remark |
| --- | --- | --- | --- |
| 1 | Percent sign | „62,7 %“, „{value} %“ | a narrow no-break space before the sign, although the English has none; also „Patienten mit dem Faktor (%)“, where the sign stands alone |
| 2 | Unit | „1500 g“, „38 °C“, „3 s“ | a narrow no-break space before the unit, also where the English forgets it ("> 3s") |
| 3 | Groups of digits | „163 106“, but „1298“ | groups of three from five digits on; four digits stand together: „pro 1000 Device-Tage“, never „1.000“ or „1,000“ |
| 4 | Decimal sign | „36,5 °C“, „0,25“ | a comma; an English point left standing in a German text („1.00“) is a mistake |
| 5 | Range | „7–10 Tagen“, „im Bereich von 20–49“ | an en dash without spaces, never a hyphen; or the word „bis“ |
| 6 | Relation sign | „< 1500 g“, „≥ 0,25“, „> 38 °C“ | a space on both sides, also where the English has none; the one before the number is the narrow no-break space, so that no line breaks there; in a sentence for lay readers write „unter“, „über“, „mindestens“, „höchstens“ |
| 7 | Date | „15.03.2024“, „15. März 2024“ | in digits, day and month with two digits; with the month as a word, the day without a leading zero, a full stop after it, and a space |
| 8 | Negative number | „−10 mmol/l“ | the minus sign (U+2212) as in the English protocol, not a hyphen |
| 9 | Litre | „mmol/l“, „mg/dl“ | the small l, where the English has „mmol/L“ |
| 10 | Ordinal number | „75. Perzentil“, „3. Generation“ | a full stop and a space, in place of "75th" and "3rd" |

**A string that is a setting stays one.** The date format is the string `{day} {month} {year}`; its German is
`{day}. {month} {year}`. The strings that format a computed number are a narrow no-break space between the groups
of digits and before a unit, and `{value} %` for a percentage. A bare number such as `3.25` in the certificate is a
measure of the layout: it keeps its point and changes only where the page needs it.

**„mindestens“, „höchstens“, „vor dem“, „ab dem“** decide what a user corrects. "At least" is „mindestens“,
"less than" is „weniger als“ or „unter“, and "on or after" is „ab“. Check each against the English.

**Typing the narrow no-break space:** add the character U+202F once to *Special characters* in your Weblate
profile, as [the general guide](../translating.md) says of the soft hyphen. It then stands in the row above the
editing box. Otherwise copy it from a text that has it, such as this one. It looks like a thin gap and never
breaks at the end of a line.

## Punctuation and Spelling

1. **Quotation marks** are „…“ (U+201E and U+201C), and ‚…‘ (U+201A and U+2018) inside them, whichever marks the
   English has. A value in quotation marks is quoted in the same way: `'{patient_id}'` becomes
   `„{patient_id}“`. A `"` stays only where it is markup, as around the value of `fig-alt="…"`; inside that value
   write „…“.
2. **The apostrophe** has little to do in German. A genitive takes none („die Daten Ihrer Abteilung“, „des
   Surveillance-Endes“). The English apostrophe in a scientific name stays.
3. **The dash** is the en dash (U+2013) with a space on both sides – like this –, never the long dash of the
   English. A dash that ends a string of the app keeps its place: „Die Organisationseinheiten konnten nicht
   geladen werden –“.
4. **The ellipsis** is one character (U+2026), with a space before it where it stands for whole words: „Bericht
   wird erstellt …“.
5. **Commas** follow German rules, not the English sentence. Set one before a relative clause, before a clause
   with „wenn“, and before „um … zu“: „30 Tage bzw. 90 Tage, wenn ein Implantat eingesetzt wurde“. There is no
   comma before „und“ in a list, so `{rest}, and {last}` is `{rest} und {last}`, and none after an opening
   phrase: "In your department," is „In Ihrer Abteilung“, followed by the verb.
6. **Headings** have ordinary German capitals, as in a sentence, and no full stop: „Inzidenzdichten
   nosokomialer Infektionen“. English title case is not carried over.
7. **Spelling** follows the official rules of 2024, so „Basenüberschuss“, „dass“, „muss“. The generic masculine
   stands throughout: „Patient“, „Arzt“, „Administratoren“; no colon, asterisk, or capital I.
8. **„Sie“, „Ihr“, „Ihnen“** have a capital wherever they address the reader. The possessive of the department
   („ihre Daten“) is small.

### Compounds and Hyphens

1. **With a proper name or an abbreviation, hyphens run through the whole compound:**
   „NeoIPC-Surveillance-Plattform“, „NeoIPC-Surveillance-Netzwerk“, „NeoIPC-Projekt“, „NeoIPC-SSI-Kriterien“,
   „ZVK-Tage“, „Watch-Gruppe“. By itself the name has none: „die NeoIPC Surveillance“, always with its article.
   Two kinds of name keep the space: the titles of the reports („NeoIPC Surveillance Partner-Auswertung“) and the
   names in the forms that begin with „NeoIPC“ („NeoIPC Core Modul“, „NeoIPC Nosokomiale Pneumonie“).
2. **With "device", a hyphen and a capital, also inside a sentence:** „Device-Tage“, „Device-Anwendungsrate“,
   „Device-assoziierte Infektionen“, not „Devicetage“ or „deviceassoziiert“.
3. **The fields that count days** are written as the forms have them: „Antibiotika-Tage“, „Frauenmilch-Tage“,
   „Känguru-Pflege-Tage“, „Probiotika-Tage“, but „Patiententage“.
4. **Ordinary German compounds** are one word: „Nachbeobachtungszeitraum“, „Eingriffsdatum“, „Dichtekurve“,
   „beatmungsassoziiert“. With „Surveillance“ as the first part there is a hyphen: „Surveillance-Zeitraum“,
   „Surveillance-Ende“.
5. **„nicht“ before an adjective:** „nicht-invasiv“ and „nicht-chirurgische NEC“ have a hyphen, „nichtkardial“ is one
   word, and before a compound adjective „nicht“ stands alone: „nicht beatmungsassoziiert“, „nicht
   Device-assoziiert“. The option „Non-Invasive Beatmung“ of the form keeps its spelling where it is quoted.
6. **No compound out of a number and a noun phrase:** „Resistenz gegen Cephalosporine der dritten Generation“,
   not „3. Generation-Cephalosporin-Resistenz“.

A long compound in the DHIS2 metadata may carry soft hyphens, which are described in
[the general guide](../translating.md): „Gestations­alter“, „Infektions­datum“.

## Abbreviations

An abbreviation that German does not have stays in its English form or is written out.

| English | German | Remark |
| --- | --- | --- |
| e.g. | z. B. | narrow no-break space inside |
| i.e. | d. h. | "i.e." says exactly what is meant, so never „z. B.“ |
| or … respectively | bzw. | |
| if applicable | ggf. | „gegebenenfalls“ in running text |
| incl. | inkl. | only where space is short; else „einschließlich“ with the genitive |
| No. | Nr.; Anzahl | „Nr.“ for a serial number, „Anzahl“ for a column that counts |
| CVC | ZVK | zentraler Venenkatheter |
| PVC | PVK | peripherer Venenkatheter |
| INV, NIV | INV, NIV | „invasive Beatmung“, „nicht-invasive Beatmung“ |
| BSI | BSI | Blutstrominfektion; in the names of the forms' fields on primary sepsis/BSI „Sepsis“, short „Sep.“: „NeoIPC Sepsis Erreger 1 Nachweisort“ |
| LCBSI | LCBSI | written out „im Labor bestätigte Blutstrominfektion“ |
| HAP | Pneumonie | written out; in the short names of the forms' fields „Pn.“ |
| DOL (day of life) | LT | only in the short names of the forms' fields; else „Lebenstag“ |
| NEC | NEC | feminine: „die NEC“, „einer NEC“; not „NEK“ and not „der“ or „einem NEC“ |
| SSI | WI | in the names of the forms' fields and in narrow headings; in a sentence „postoperative Wundinfektion“; the protocol keeps „SSI“ and introduces both |
| BW | GG | only in short names; else „Geburtsgewicht“ |
| GA | GA | only in short names; else „Gestationsalter“; not „SSW“, which counts otherwise |
| w (weeks) | Wo. | in the app's narrow fields |
| CSF | Liquor | a word, not an abbreviation |
| HIS | KIS | Krankenhausinformationssystem |
| MDRO | MRE | multiresistente Erreger |
| SIR | SIR | feminine: „eine standardisierte Infektionsrate (SIR)“ |
| 3GCR, CARBR, COLR, MRSA, VRE, ESBL | unchanged | German wording beside them: „Carbapenem-Resistenz (CARBR)“, „Colistin-Resistenz (COLR)“ |
| CRP, CPAP, HFNC, ASA, ICHI, I/T, IL | unchanged | |
| GDPR Art. 15(3) | Art. 15 Abs. 3 DSGVO | the German way of citing an article |

## Sentences Around Placeholders

A program puts a number, a name, or a whole phrase in the place of `{name}`. The sentence has to be right for
every value it can take. Order may change freely; spelling may not.

1. **A number must not have to govern what follows, unless there is a string for one and a string for many.**
   Where the English has two strings, one of them for exactly 1, write the singular there and the plural in the
   other, which also serves 0. `{agent_count} infectious agents were recorded in …` is „wurden {agent_count}
   Erreger bei {infection_count} mikrobiologisch bestätigten Infektionen erfasst“, and its twin for one agent
   begins with „wurde“. Weblate's own plural strings have two forms in German: for 1, and for all other numbers.
2. **Where there is only one string, avoid the verb and the article that would have to agree.** "Of the {total}
   episodes of primary sepsis/BSI, {count} ({share}) had an infectious agent recorded" is „Bei {count} von
   {total} Episoden primärer Sepsis/BSI ({share}) wurde ein Erreger erfasst“: the verb belongs to „ein Erreger“
   and is right for every count. „die“ before `{total}` would need „der“ for 1, so there is none.
3. **A name that fills a placeholder never takes an ending.** Give the name the form that the sentence needs, or
   build the sentence so that the bare name fits. „Die {metric_label} liegt über dem Referenzbereich“ takes
   names such as „Rate der primären Sepsis/BSI“, „ZVK-Anwendungsrate“, and „Pneumonie-Rate“. It works because
   every one of these names is a feminine singular without an article, which reads the same in all four cases.
   Whoever translates one of them as a neuter, a plural, or with an adjective in front breaks every sentence
   that uses it.
4. **Where names of any gender can come, put them where nothing agrees with them:** after a colon, as in „… liegt
   unter dem Referenzbereich bei folgenden Eingriffen: {groups}.“ and „Nicht hochgeladen: {{singular}}.“; or in
   a list of nominatives, as in „Mögliche Gründe sind {reasons}, Patientenzusammensetzung und Zufall.“
5. **After `{column}:` stands a noun without an article:** „{column}: Gesamtzahl der …“, not „{column}: Die
   Gesamtzahl der …“.
6. **Fragments.** A string that begins with a small letter, a comma, or a space is continued or joined by the
   program. Keep that beginning, add no full stop, and look at the string it is joined to. "consistent with the
   elevated {paired_label}{paired_ref}" is „, passend zur erhöhten {paired_label}{paired_ref}“:
   `{paired_ref}` is empty or brings its own space and bracket, so nothing stands before it.
7. **German puts the verb second.** A fragment that follows „Insgesamt“, „In Ihrer Abteilung“, or „In den
   Referenzdaten“ begins with its verb („wurden {agent_count} Erreger …“). In a relative clause the verb goes to
   the end: "includes test departments", joined with „die“, is „Test-Abteilungen mit einschließt“.
8. **„pro“ takes the accusative:** „pro {scale} Patiententage“, „pro 1000 Device-Tage“, „pro operierten
   Patienten“. Write „pro“ for "per" in the reports, not „je“.

If no wording fits every value, say so in a comment on the string. That is a fault of the English.

## Tone, Product by Product

Good German before literal German everywhere: verbs before nouns, short sentences, no officialese.

| Product | How it speaks |
| --- | --- |
| DHIS2 forms | Fields and options are nouns without an article („Aufnahmeart“, „Beginn oder Steigerung der Atemunterstützung“). Help texts and messages are short whole sentences. They address the user with „Sie“: „Bitte geben Sie das Geburtsgewicht immer ein, wenn es verfügbar ist.“ A field that another text quotes stands in „…“. |
| Core Protocol | Formal and exact, „Sie“ for the reader. The same criterion has the same words each time and the words of the form. Precision comes before elegance: „oder“, „und“, „mindestens eines“ are part of a definition. |
| Partner Report (Partner-Auswertung) | Read by everybody on the ward, nurses and cleaning staff included: plain words before technical ones, „Ihre Abteilung“. It suggests and never instructs; see below. |
| Reference Report (Referenz-Auswertung) | Clear, factual prose for the public. |
| Validation Report (Validierungsbericht) | Says exactly what is wrong in a record and what to do, politely and with „Sie“: „Bitte öffnen Sie …“, „Wählen Sie …“. Instructions are right here. |
| Partner Certificate (Zertifikat) | Lay language that can hang on a wall; units may be written out („1500 Gramm“). |
| Patient Data Report (Datenexport nach Art. 15 Abs. 3 DSGVO) | Plain and exact, for parents and perhaps their lawyers; no shorthand, no comforting additions. |
| Texts that all reports share | Must suit each of these readers at once. |
| App | Buttons, menu entries, and actions are infinitives („Erstellen“, „Als PDF herunterladen“). Requests take „Sie“ as short whole sentences, without „bitte“ in each: „Wählen Sie mindestens eine Validierungsregel aus.“ Messages say what happened: „Die Datei wurde hochgeladen.“ An option is called what the report's heading calls the thing. |

**How the reports hedge.** They describe and offer reasons; they do not judge a result or prove a cause. Each
English phrase has one German one:

| English | German |
| --- | --- |
| may reflect X | kann mit X zusammenhängen |
| may indicate, may suggest X | kann auf X hindeuten |
| suggesting X | was auf X hindeutet |
| may be a relevant area for assessment | kann ein Ansatzpunkt für eine nähere Betrachtung sein |
| may warrant review of X | kann Anlass sein, X näher zu betrachten |
| consistent with | passend zu |
| should be interpreted with caution | sollte vorsichtig interpretiert werden |
| elevated; low | erhöht; niedrig (no word that judges) |

## Defined Terms That Must Not Blur

Each pair decides what is counted or what a reader concludes.

| No. | Keep apart | German | Why |
| --- | --- | --- | --- |
| 1 | infectious agent; recognized pathogen; common commensal | Erreger; anerkannter Erreger (protocol), anerkannter Krankheitserreger (reports); gewöhnlicher Kommensale | One finding of a recognized pathogen can suffice for a laboratory-confirmed bloodstream infection; a common commensal has further conditions. Plain „Erreger“ covers both, so the adjective must never be dropped. |
| 2 | enrolment; admission | Patientenregistrierung, in the forms „Registrierung“; Aufnahme | A „Registrierung“ is an entry in DHIS2, an „Aufnahme“ the infant's arrival; each has its own date. "Enrolled" is „registriert“, never „aufgenommen“. |
| 3 | department; ward | Abteilung; Station | The department is the unit that is counted; it can have several wards. |
| 4 | transferred to your hospital; transferred to another hospital | Verlegung in Ihr Krankenhaus; Verlegung in ein anderes Krankenhaus | „verlegt“ alone leaves the direction open. "Transferred from another hospital" is „aus einem anderen Krankenhaus verlegt“. |
| 5 | antibiotic days; days of therapy, substance days | Antibiotika-Tage; Therapietage, Substanz-Tage | With two antibiotics on one day there is one „Antibiotika-Tag“, but there are two „Therapietage“ or „Substanz-Tage“. |
| 6 | rate; share | Rate; Anteil | A rate has days or infections in its denominator as the report defines it; an „Anteil“ is a part of a whole. „Prozentsatz“ only for "percentage of". |
| 7 | median; mean | Median; Mittelwert, „durchschnittlich“ | „mittleres Geburtsgewicht“ is read as the mean, so never use „mittlere(r)“ for the median. |
| 8 | ventilation; ventilatory support | Beatmung (invasiv, nicht-invasiv); Atemunterstützung | The support covers both kinds. In the adjective, „beatmungsassoziiert“ covers both; one kind alone is „INV-assoziiert“ or „NIV-assoziiert“. The criteria for apnoea and pneumonia in the forms and the protocol have „Beatmungsunterstützung“; keep it there. |
| 9 | human milk; breast milk | Frauenmilch; Muttermilch | A day with donor milk counts too, and „Muttermilch“ leaves it out. „Stillen“ is something else again. |
| 10 | laboratory-confirmed; microbiologically confirmed | im Labor bestätigt; mikrobiologisch bestätigt | „Im Labor bestätigt“ belongs to the bloodstream infection as defined, „mikrobiologisch bestätigt“ to any type of infection. |
| 11 | agents of a secondary BSI | Erreger der sekundären BSI | „Sekundäre BSI-Erreger“ makes the agents secondary. |
| 12 | withholds; does not carry; gives no | hält … zurück; enthält … nicht; gibt … nicht an | Withheld: the figure exists and is not told. Not carried: the dataset has none. Not given: too few data stand behind it. |
| 13 | removed from the analysis; removed from a form; deleted | ausgeschlossen; entfernt; gelöscht | An excluded record stays in the database. |
| 14 | record; dataset; patient record | Eintrag; Datensatz; Patientenakte | „Datensatz“ is the whole collection, not one row. Beside the entries of the exception list, which are „Einträge“ too, the texts have „Datensatz“ for the record that an entry matches. |
| 15 | follow-up, which is done; follow-up period, follow-up window | Nachverfolgung; Nachbeobachtungszeitraum | „Nachverfolgung“ serves operations and secondary BSI alike; the option of the form is „Keine Nachverfolgung“. For the time until a patient's discharge the protocol also has „Nachbeobachtung“. Neither is „Nachsorge“, which is medical care. |
| 16 | signs; symptoms | Zeichen („klinische Zeichen“, „radiologische Zeichen“); Symptome | "Signs of infection" is „Infektionszeichen“ in the name of a field and „Anzeichen einer Infektion“ in a sentence. A list of criteria can hold findings that are neither; "one of the following" is then „eines der folgenden Kriterien“. |
| 17 | physician; physician designee | Arzt; eine von einem Arzt beauftragte Person | The person need not be a physician; „ein von ihm benannter Arzt“ would leave cases out. |
| 18 | if; whether | wenn; ob | "Select if" is „Wählen Sie …, wenn“, not „ob“. |

**The three types of surgical site infection** are the options „Oberflächliche Wundinfektion“, „Tiefe Wundinfektion“,
and „Infektion von Organen und Körperhöhlen“ in the forms. In a sentence the forms and the protocol also write
„oberflächliche postoperative Wundinfektion“ and „tiefe postoperative Wundinfektion“. In the reports they are
„oberflächliche Inzisionsinfektion“, „tiefe Inzisionsinfektion“, and „Organ-/Körperhöhleninfektion“. Use the set of
the product you are in. „oberflächlich“ and „tief“ are easily swapped among strings that otherwise read alike, so
look twice.

## Mistakes to Avoid

Wrong words that lie close at hand, and the right ones.

| English | Wrong | Right | Why |
| --- | --- | --- | --- |
| infectious agent, organism, pathogen | Organismus, Pathogen | Erreger | one word for all three, except in term 1 above |
| infant | Säugling, Neugeborenes | Kind | the surveillance admits infants up to 120 days of age; "newborn" and "neonate" are „Neugeborene“ |
| surgical site infection | Infektion an der Operationsstelle, Schnittwunden-SSI | postoperative Wundinfektion | the term of the forms |
| organ/space | Organ/Raum | Organe und Körperhöhlen | nobody reads „Raum“ as a body cavity |
| purulent drainage | eitrige Drainage | eitrige Sekretion | „Drainage“ is the tube or the draining |
| surgical procedure | Verfahren | chirurgischer Eingriff, Eingriff | „Eingriffsdatum“, „Revisionseingriff“, „Haupteingriffs-Code (ICHI)“ |
| incision; stab wound | OP-Wunde; Einstichstelle | Inzision; Stichwunde | an „Einstichstelle“ is a needle's; some options of the forms have „OP-Wunde“ („…tiefes Weichgewebe der OP-Wunde“), and a text that quotes them keeps it |
| appendix (organ) | Blinddarm | Appendix | the „Blinddarm“ is the caecum; at the end of a report "Appendix" is „Anhang“ |
| phlegmon | Phlegma | Phlegmone | |
| nasal flaring | Nasenflügel | Nasenflügeln | the noun is the part of the body, the verb the sign |
| tenderness | Spannungsgefühl | Druckempfindlichkeit | |
| gross anatomical exam | körperliche Untersuchung | makroskopisch-anatomische Untersuchung | an examination at the bedside would then suffice |
| recovered from | wiedergewonnen aus | gewonnen aus, nachgewiesen | word for word |
| source (of an infectious agent) | Quelle | Nachweisort | „Quelle“ is read as the source of the infection |
| detection rate | Erkennungsrate | Nachweisrate | |
| incidence density rate | Inzidenzdichterate | Inzidenzdichte | the density is the rate |
| utilization rate, exposure density rate | Einsatzrate, Verbrauchsrate, Konsumrate, Expositionsdichterate | Anwendungsrate | one measure, one name; „Verbrauch“ is counted in packs or daily doses |
| level (ATC) | ATC-Stufe | ATC-Ebene | the ATC index has „Ebene“ |
| substance | Stoff | Substanz | |
| case mix | Behandlungsspektrum, Case-Mix | Patientenzusammensetzung | it is about the patients, not the treatment |
| exposed patients | exponierte Patienten | Patienten mit dem Faktor | plain for the ward |
| protective factors | protektive Faktoren | Schutzfaktoren | |
| eligible | gültig; geeignet; berechtigt | einzuschließend; „kann in das Kernmodul eingeschlossen werden“ | „gültig“ is "valid" |
| consent; legal guardians | Zustimmung; Erziehungsberechtigte | Einwilligung; gesetzliche Vertreter | the words of data protection and of the law |
| reporting system | Meldesystem | Erfassungssystem | „Melden“ is the notification that the law demands |
| control measures | Kontrollmaßnahmen | Maßnahmen zum Infektionsschutz | „Kontrolle“ is read as checking |
| surveillance end data | Enddaten der Surveillance | Daten zum Surveillance-Ende | reads as calendar dates |
| reference report | Referenzdaten | Referenz-Auswertung | the data are not the report |
| practices | Praktiken | Vorgehen bei … | or leave it to the noun |
| any antibiotic | alle Arten von Antibiotika | irgendein Antibiotikum | "any" in a denominator means at least one |
| diamond (in a figure) | Diamant | Raute | |
| day of life | Tag des Lebens | Lebenstag | |
| very preterm infants | Sehr Frühgeborene | sehr frühgeborene Kinder | „sehr“ cannot stand before a noun |

## Names That Stay

1. **Not translated:** NeoIPC, NeoIPC Surveillance, NeoDeco, DHIS2, Weblate, Zenodo, neoipcr, AWaRe with its
   categories Access, Watch, and Reserve, ICHI, ATC, and „Device“.
2. **The names of the reports** are „Partner-Auswertung“, „Referenz-Auswertung“, „Validierungsbericht“, „Zertifikat“,
   and „Patientendatenbericht“, whose title is „Datenexport nach Art. 15 Abs. 3 DSGVO“. A report speaks of itself as
   „dieser Bericht“; "analysis" is „Auswertung“.
3. **Scientific names of infectious agents** stay, and so does their spelling. Vernacular names are German and
   are written as the list of infectious agents has them: „Koagulase-negative Staphylokokken“; the protocol's running
   text has „koagulasenegativ“.
4. **The interface of DHIS2.** The Tracker Capture app is named in English, as its buttons and headings are in
   the instructions: „Complete“, „Reopen“, „Complete event and enrollment“, always in „…“. „Tracked Entity
   Instance Dashboard“ stays too, without quotation marks. Where a user meets the English word on the screen, it
   may follow the German one once, in parentheses: „Patientenregistrierung (Enrollment)“. Everything that the
   NeoIPC Surveillance brings into DHIS2 (forms, fields, options) has its German name.
5. **The app's own controls** are quoted as the app shows them in German, for example „Weitere Optionen“ and
   „Testdaten einbeziehen“.
6. **Titles of publications and licences.** A cited work keeps its title. A licence has its official German
   name: „Creative Commons Namensnennung 4.0 International“.
