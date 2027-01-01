# Translating Into Ukrainian

For translators, reviewers, and software agents that work on the Ukrainian texts of the NeoIPC Surveillance in
[Weblate](https://hosted.weblate.org/projects/neoipc/). Read [the general guide](../translating.md) first: it
describes the catalogues, their readers, the markup, and the checks. This guide adds what holds for Ukrainian alone.

- **Settled terms** stand in the table beside this guide, [`uk-terms.tsv`](uk-terms.tsv), each with its source.
- **The project's glossary wins over both.** Its notes name the Ukrainian source of each of its terms.
- **A text's state on Weblate says who has read it.** A machine draft counts as *translated*, just as a person's
  translation does, so *translated* does not mean that anybody has checked the text. *Approved* means that a person
  who may judge it has read it.

## Which Source Decides

A term is settled by the first of these that has it:

1. the project's glossary;
2. the texts of the DHIS2 forms, for the name of a field, an option, a stage, a form, or an infection: the protocol,
   the reports, and the app call it as the form does, and the protocol never defines an infection in other words
   than the form;
3. the table [`uk-terms.tsv`](uk-terms.tsv);
4. the documents of Ukraine's Ministry of Health and the Public Health Center below;
5. DHIS2's own Ukrainian, for the buttons, menus, and concepts of DHIS2;
6. the usual word of the field.

Take a source's wording only where it says what the English says. Where a Ukrainian order sets another limit, the
English one stays: order 905 has a capillary refill time of more than two seconds, the NeoIPC Surveillance one of more
than three.

**Where no source has the term**, write it out in plain words, build no abbreviation, and say in a comment on Weblate
that you found no source. Do the same where a source's word would change what is recorded.

| Short name | Document | What it settles |
| --- | --- | --- |
| 905 | [order No. 905 of 28 December 2015](https://zakon.cc/law/document/read/z0379-16), criteria that define a case of an infectious or parasitic disease, as amended by order No. 1447 of 15 July 2021; section III | infections and their definitions, signs and symptoms, surgical site infections, catheters |
| 1614 | [order No. 1614 of 3 August 2021](https://phc.org.ua/sites/default/files/users/user92/%D0%BD%D0%B0%D0%BA%D0%B0%D0%B7.pdf), on infection prevention and control | the names of the field: «профілактика інфекцій та інфекційний контроль», «епідеміологічний нагляд» |
| 1614 surveillance | [its procedure for epidemiological surveillance](https://phc.org.ua/sites/default/files/users/user92/%D0%9F%D0%BE%D1%80%D1%8F%D0%B4%D0%BE%D0%BA_%D0%B5%D0%BF%D1%96%D0%B4%D0%BD%D0%B0%D0%B3%D0%BB%D1%8F%D0%B4%D1%83.pdf) | healthcare-associated infections, rates; surgery: wound classes, ASA classes, urgency, follow-up |
| 1614 measures | [its measures and means for infection prevention](https://eu-jamrai.eu/wp-content/uploads/2026/07/3-Ukraine.pdf) | care of devices, frequency of infections |
| 182 protocol | [order No. 182 of 28 January 2022](https://moz.gov.ua/uploads/7/35653-dn_182_28_01_2022_dod.pdf), protocol on necrotizing enterocolitis in preterm infants | necrotizing enterocolitis, abdominal signs, very low birth weight |
| 182 guideline | [its clinical guideline (2022)](https://www.dec.gov.ua/wp-content/uploads/2022/01/2022_182_kn_nekrenter.pdf) | birth weight, protective factors, confidence interval |
| 650 guideline | [clinical guideline on the parenteral nutrition of newborn infants (2021)](https://www.dec.gov.ua/wp-content/uploads/2022/04/2022_650_kn_pex_novonarodj.pdf), with order No. 650 of 18 April 2022 | day of life, length of stay, interleukins |
| 870 | [order No. 870 of 5 May 2021](https://www.dec.gov.ua/wp-content/uploads/2021/05/2021_870_ykpmd_ehnn_dit.pdf), protocol on the enteral nutrition of preterm infants | feeding, human milk, gestational age, prematurity |
| 873 protocol | [order No. 873 of 5 May 2021](https://www.dec.gov.ua/wp-content/uploads/2021/05/2021_873_ykpmd_rds_dit.pdf), protocol on respiratory distress syndrome in preterm infants | ventilation, respiratory signs |
| 873 guideline | [its clinical guideline (2021)](https://www.dec.gov.ua/wp-content/uploads/2021/05/2021_873_kn_rds_dit.pdf) | non-invasive ventilation, donor milk |
| 1513 | [order No. 1513 of 23 August 2023](https://moz.gov.ua/uploads/9/49094-dn_1513_23082023_dod.pdf), standard on the rational use of antibacterial medicines | resistance, antibiotics and their categories, stewardship, data validation |
| 1328 | [order No. 1328 of 9 September 2026](https://www.dec.gov.ua/files/h8EAnI4jOO/dn_1328_09092026_dod_2.pdf), standard on the rational use of antimicrobial medicines in facilities that provide specialized care | hospital-acquired pneumonia, groups of bacteria, antibiotic categories |
| PPS 2021 | [Public Health Center of Ukraine, summary of the point prevalence survey, 2021](https://phc.org.ua/sites/default/files/users/user90/ORIPNMD_2021_summary.pdf) | taking blood cultures, shares |
| ДСТУ ISO 80000-1 | [ДСТУ ISO 80000-1:2016](https://www.tsatu.edu.ua/ettp/wp-content/uploads/sites/25/dstu_iso_80000-1_2016.pdf), quantities and units; ДСТУ EN ISO 80000-1:2022 supersedes this edition, whose clauses are cited here | numbers and units |
| ДСТУ 3008 | [ДСТУ 3008:2015](https://udhtu.edu.ua/wp-content/uploads/2018/03/DSTU-3008-2015.pdf), reports in science and technology | units, ranges, headings |
| ДСТУ 4163 | [ДСТУ 4163:2020](https://zakon.help/files/article/11494/%D0%94%D0%A1%D0%A2%D0%A3%204163_2020.pdf), organizational and administrative documents | dates |

## Numbers, Units, and Dates

| What | Write | Norm |
| --- | --- | --- |
| number and the symbol of its unit | a narrow no-break space: «1500 г», «10 мг/л», «38 °C» | ДСТУ ISO 80000-1, 7.1.4; ДСТУ 3008, 7.10.7 |
| percent sign | the same space: «95 %» | ДСТУ ISO 80000-1, 7.1.4, which names % and ‰ |
| number and a word | an ordinary space; a no-break space (U+00A0) where a line must not break there, as in a definition or a table: «32 тижні» | usage |
| groups of three digits | a narrow no-break space, from five digits on: «12 345»; four digits stand together: «1000» | ДСТУ ISO 80000-1, 7.3.1, which allows groups and forbids a point or comma between them |
| a year, or a number that names something | no space: «2025», «№ 965328» | ДСТУ ISO 80000-1, 7.3.1 |
| decimal sign | a comma, whatever the English has, and a zero before it where the number is below 1: «0,25», «7,8 ммоль/л» | ДСТУ ISO 80000-1, 7.3.2, which allows a comma or a point, but one of them throughout |
| relation signs | a space on both sides, even where the English has none; the one before the number is the narrow no-break space, so that no line breaks there: «> 2 см», «< 40 мг/дл» | ДСТУ ISO 80000-1, 7.3.1 |
| sign of a negative number | joined to the number: «−10 ммоль/л» | ДСТУ ISO 80000-1, 7.3.1 |
| range with a dash | an en dash without spaces, the unit once: «500–999 г», «7–10 днів» | usage |
| range in words | the symbol of a unit twice: «від 1 мм до 5 мм»; a counted word once: «від 140 до 349 днів» | ДСТУ 3008, 7.10.12.2, for units; usage for words |
| ordinal in digits | a hyphen and the ending: «3-й день», «25-й процентиль», «4-го рівня»; compounds: «17-денний» | usage |
| date in running text | the day without a leading zero, the month in the genitive and in lower case, then «року»: «2 грудня 2026 року» | ДСТУ 4163, 5.10, which asks for the leading zero only in legal and financial documents |
| date in digits | «07.12.2019» | ДСТУ 4163, 5.10 |

No norm names the width of the space. The narrow no-break space is the project's choice, and it agrees with all of
them. The Ministry's documents often print «95%» without a space; do not follow them there.

**How to type the space.** The narrow no-break space is U+202F, the ordinary no-break space U+00A0. Add both once to
*Special characters* in your Weblate profile, as the general guide says of the soft hyphen; they then stand in the row
of characters above the editing box. Both look like an ordinary space.

**What stays as the English has it:** formats such as `ww+d` and «25+4», version numbers («версія 1.2», «CC BY 4.0»),
ICHI and ATC codes, and a string that is a setting for the layout, such as `3.25`.

Units are Ukrainian: «г», «мг/дл», «ммоль/л», «с», «год», «см», as in the Ministry's documents and in the examples of
ДСТУ ISO 80000-1. Its sentence that a unit's international symbol is to be used where there is one (7.2.1) is not
followed here. Where space is short, weeks and days are «тиж.» and «дн.».

A decimal number takes the genitive singular: «{days} дня», for example «12,5 дня».

**No word follows a number that a report computes.** Ukrainian has three forms, «1 пацієнт», «2 пацієнти»,
«5 пацієнтів», and «21 пацієнт» again, while the reports choose between two strings, one for exactly 1 and one for every
other number. So both strings get the same text, which is right for every number:

| Not | But |
| --- | --- |
| «{count} пацієнтів» | «кількість пацієнтів становить {count}» |
| «із {total} пацієнтів» | «із загальної кількості пацієнтів ({total})» |
| «{days} днів» | «{days} дн.» |

An exception is a limit that the program sets, such as «щонайменше {departments} відділень»: it is the same in every
report, and its word has the form for that number.

## Punctuation and Spelling

1. **Orthography.** The Ukrainian orthography of 2019 holds: «проєкт», not «проект».
2. **Apostrophe: ʼ** (U+02BC, a letter to the computer), not `'` or `’`. A word such as «здоровʼя» then stays one
   word to a search and to hyphenation. The keyboard does not offer it, so add it to your special characters too.
3. **Quotation marks: «…»**, and **„…“** inside those, whichever marks the English has: `"…"`, `'…'`, `“…”`, or
   `‘…’`. In the reports «частка групи „Доступ“» has the inner pair, since it fills a place inside «…». Leave a `"`
   alone where it is markup: inside `` `r …` `` and `stem:[…]`, and around the value of `fig-alt="…"`; within that
   value write «…». Weblate's check *Regular expression* fires on a wrong apostrophe or quotation mark. (Where this
   guide quotes a whole string, the marks inside it stand as the string has them.)
4. **A name kept in Latin script keeps its own apostrophe:** *O'Meara*.
5. **Dash.** An en dash with a space on both sides stands where the English has an em dash, and between subject and
   predicate: «Імплантат – це стороннє тіло». The em dash is not used.
6. **Headings and labels** stand in sentence case without a full stop, although the English has title case. ДСТУ 3008
   asks for the same in the headings of subsections (7.1.21); its capitals throughout for the headings of main sections
   (7.1.20) are not used. *Device-Associated Incidence Density Rate* is «Щільність інцидентності інфекцій,
   повʼязаних із пристроями».
7. **Resistance adjectives** follow the spelling of order 1513, p. 3: «карбапенем-резистентний» and
   «ванкоміцин-резистентний» with a hyphen, but «метицилінорезистентний» as one word. «Колістин-резистентний»
   is written like «карбапенем-резистентний».
8. **Gram** loses its capital in the compounds: «грамнегативний», «грампозитивний», but «забарвлення за Грамом».
9. **The generation of cephalosporins** has a Roman numeral, typed in Latin letters: «цефалоспорини III покоління».
10. **«У вашому відділенні» and «Загалом»** at the start of a sentence take no comma, unlike *In your department,* and
    *In total,*.
11. **One space** follows a full stop, even where the English has two.

## Abbreviations

Use a Ukrainian abbreviation only where a Ministry document prints it or everybody writes it («ВООЗ», «КТ»). Never
build one from the translated words: where Ukrainian has the term but no abbreviation, write the term out. Where it
has no established form at all, the Latin stays.

| English | Ukrainian | Remark |
| --- | --- | --- |
| NEC | НЕК | 182 protocol |
| SSI | ІОХВ | 905; singular and plural alike |
| CVC, PVC | ЦВК, ПВК | 905 |
| CRP | СРБ | 182 protocol, 873 protocol; written out «С-реактивний білок», with a Cyrillic С |
| GA | ГВ | 870, which also uses it for breastfeeding; here it is always the gestational age |
| BW | МТН | 182 guideline; «маса тіла при народженні» |
| VLBW | ДММТ | 182 protocol; «дуже мала маса тіла при народженні» |
| VPT | VPT | no Ukrainian abbreviation found, so none is built; written out «значно недоношені» (870, p. 9), not «дуже недоношені», which no source has |
| HFNC | НКВП | 873 protocol; its guideline keeps «HFNC» |
| NIV | НДП | 873 guideline; «неінвазивна дихальна підтримка», which covers CPAP and НКВП |
| INV | інвазивна ШВЛ | «ШВЛ» alone also covers the non-invasive kind, so the adjective always stands |
| BSI | інфекція кровотоку | written out; «КАІК» in order 905 is the catheter-associated infection alone |
| LCBSI | лабораторно підтверджена інфекція кровотоку | written out |
| HAP | госпітальна пневмонія | written out |
| CI | ДІ | 182 guideline, p. 18; «довірчий інтервал» |
| HAI | ІПНМД | 905 and 1614 surveillance, p. 1, where it stands for «інфекційні хвороби, повʼязані з наданням медичної допомоги»; written out here «інфекції, повʼязані з наданням медичної допомоги», as in 1328, p. 84, since the NeoIPC Surveillance counts infections |
| IPC | ПІІК | 1614 surveillance, p. 3; «профілактика інфекцій та інфекційний контроль» |
| WHO | ВООЗ | «Всесвітня організація охорони здоровʼя» |
| NICU | ВІТН | 182 protocol, p. 3; «відділення інтенсивної терапії новонароджених» |
| HIV | ВІЛ | 905 |
| RCT | РКД | 873 guideline, p. 7; «рандомізоване контрольоване дослідження» |
| ECMO | ЕКМО | no source found; usage |
| CT, MRI | КТ, МРТ | 905 |
| N/A | н/д | in the cell of a table; in a sentence «немає даних» |
| e.g. | напр. | in brackets and in forms; in running text also «наприклад» |
| ASA, CPAP, MRSA, VRE, ESBL, I/T, IL, AWaRe | unchanged | the Ministry prints them in Latin |
| 3GCR, CARBR, COLR, ICHI | unchanged | no Ukrainian form found |

1. **Type each abbreviation in one script.** On a Cyrillic keyboard the letters С, Р, А, О, Е, and Т look exactly like
   the Latin C, P, A, O, E, and T. CPAP typed as «СРАР» is a different string: a search does not find it, sorting
   misplaces it, and a screen reader reads it in the wrong language. The Ministry's own documents have this mistake.
2. **The protocol's list of abbreviations** shows the Ukrainian abbreviation where the texts use one
   (`[[abbr-cvc]]ЦВК`) and otherwise keeps the English one (`[[abbr-bsi]]BSI`), so that a reader of the English
   edition finds it. The explanation beside it is Ukrainian in either case.
3. **In the names of data elements**, `NeoIPC BSI`, `NeoIPC HAP`, `NeoIPC NEC`, and `NeoIPC SSI` stay, since the
   letters are the code of the form: «NeoIPC HAP Вторинна інфекція кровотоку». This holds nowhere else.
4. **Short names in the forms** abbreviate in one way throughout: «мікроорг.», «карб.-рез.», «к-сть», «госпіт.»,
   «заверш.». «№» is a number that names something, never a count.
5. **Spaced abbreviations** such as «т. д.» and «т. ч.» have a narrow no-break space inside.

## Sentences Around Placeholders

1. **A number never governs a noun.** Ukrainian has three forms after a number («1 відділення», «2 відділення», «5
   відділень»; «1 пацієнт», «2 пацієнти», «5 пацієнтів»), and the reports have a second string for exactly 1 at
   most. Put the noun first and the number after a colon or a dash. *Pooled: {departments} departments, {patients}
   patients.* is «Зведені дані – відділень: {departments}, пацієнтів: {patients}.» Give the string for exactly 1 the
   same Ukrainian as the other. Three cases are free of this rule: a scale of 100 or 1000, which always takes the
   genitive plural («на {scale} пацієнто-днів»); a decimal, which always takes the genitive singular («{days} дня»);
   and a unit or an abbreviation, which does not change («{grams} г», «{weeks} тиж.»).
2. **Inside a sentence a bracket does the same.** *Through active monitoring of {patient_count} newborns …* is
   «Команда відділення вела активний нагляд за новонародженими … (кількість дітей: {patient_count})».
3. **A name that fills a placeholder arrives in the nominative** and cannot be inflected. A noun before it carries the
   case, and quotation marks hold the name: *The {metric_label} is above the reference range* is
   «Показник «{metric_label}» вищий за референтний діапазон». For a proper name the noun is enough:
   «неонатальне відділення лікарні {hospital}». The participle and adjective then agree with that noun.
4. **What fills such a placeholder** is translated in the nominative and in lower case: «частота пневмонії».
5. **`{units}` is the exception:** it follows «щонайменше 5» or «незалежних», so its strings stand in the genitive
   plural and in lower case: «пацієнтів з фактором», «днів терапії».
6. **Months stand in the genitive** («січня», «грудня»), since they follow the day: «{day} {month} {year} року».
7. **A value that can be missing** may arrive as «немає даних», so it follows a colon or a dash, or stands in
   brackets or quotation marks, never after a preposition.
8. **A fragment continues another string.** It begins in lower case, has no full stop, and keeps the space or the
   comma at its edge: *, consistent with the elevated {paired_label}{paired_ref}* is «, що узгоджується з підвищеним
   показником «{paired_label}»{paired_ref}». `{paired_ref}` is empty or brings its own space and bracket, so nothing
   stands before it.
9. **In the app** the same holds for `{{name}}`: *No {{singular}} uploaded.* is «Не завантажено: {{singular}}.»
10. **One English word in two places can need two Ukrainian ones.** The app's *Any* is «Без обмежень», the reports'
    *Any* in the row beneath «Дихальна підтримка» is «Будь-яка». Look at the place before you copy a translation.
11. **In the protocol, `<<id>>` prints the title of the place it points to**, in the nominative. Give it a noun that
    carries the case, and quotation marks: «див. розділ «<<sec-licence>>»». In `<<id,text>>` the text is yours and is
    inflected as the sentence needs.

## Tone, Product by Product

Everywhere: short sentences and plain verbs, impersonal rather than bureaucratic. A request addresses the reader in
the polite plural, and «ви» and «ваш» are in lower case, since the text speaks to a team and is no letter to one
person.

| Product | Register |
| --- | --- |
| Forms (DHIS2 metadata) | labels are nouns or noun phrases without a full stop; an instruction is «Виберіть …», «Використовуйте …» |
| Protocol | professional and impersonal; every condition, number, and time window exactly as in the English; the English is binding |
| Reference Report | clear, factual prose for the public |
| Partner Report | plain words before professional ones, for everyone on the ward; it suggests and never instructs |
| Validation Report | step by step, in the polite plural: «Відкрийте …», «Перегляньте …»; headings of solutions are nouns: «Видалення запису пацієнта» |
| Patient Data Report | plain and exact, for parents |
| Partner Certificate | lay language, solemn but not pompous |
| App | buttons and menu entries are infinitives («Видалити», «Вибрати файл»); requests are polite plural («Виберіть щонайменше одне відділення.»); no «будь ласка» in every message |

**The Partner Report's cautious phrases** have three strengths, and none becomes «свідчить» or «слід»:

1. *may reflect* is «може бути повʼязано з»;
2. *may suggest*, *may indicate* is «може свідчити про»;
3. *may warrant review* is «Можливо, варто переглянути», and *may be a relevant area for assessment* «Можливо, варто
   звернути увагу на».

*Consistent with* is «узгоджується з», which claims neither proof nor cause.

## Defined Terms That Must Not Blur

These pairs and groups decide what is counted or what a reader concludes.

1. **Infectious agent, organism, recognized pathogen.** *Infectious agent* is «збудник інфекції», shorter «збудник»;
   *organism* in the forms is «мікроорганізм». «Патоген» stands only in the defined term *recognized pathogen*,
   «визнаний патоген». Order 905 has «визначений патоген» there, which reads as *identified*, so it is not taken.
2. **Recognized pathogen and common commensal**, «визнаний патоген» and «типовий коменсал». They decide how many blood
   cultures a definition asks for. No source has the adjective «типовий»; «поширений» would say *widespread*.
3. **Recovered and detected.** An organism *recovered* from a specimen is «виділений», as in order 905; *detected*
   is «виявлений».
4. **Enrolment, admission, and recording.** *Enrolment* is «реєстрація» and *to enrol* «зареєструвати», as in DHIS2;
   *admission* is «госпіталізація». *To record* an infection or a value is therefore never «реєструвати», but
   «зазначити» or «внести».
5. **Surveillance, follow-up, and Watch.** *Surveillance* is «епідеміологічний нагляд»; *follow-up* after an
   operation or for a secondary infection «подальше спостереження», always with the adjective; the *follow-up* of a
   patient during the stay «спостереження за пацієнтом», without it, as in «Карта спостереження за пацієнтом»
   (*patient progress chart*); «Спостереження» with a capital and in quotation marks is the antibiotic category
   *Watch*.
6. **Incidence density, rate, share, and figure.** *Incidence density (rate)* is «щільність інцидентності», per 1000
   patient-days; *rate* in prose is «частота»; *share* and *proportion* are «частка»; *percentage of* is «відсоток»
   where a sentence says how a figure is calculated, and «частка» as the name of the figure. The heading *Rate* over
   columns that hold both kinds is «Показник».
7. **Days of therapy and antibiotic days.** *Antibiotic days* are «дні антибіотикотерапії»: a day counts once, however
   many antibiotics are given. *Days of therapy* are «дні терапії», and *substance days* «дні застосування окремих
   антибіотиків»: each antibiotic counts by itself.
8. **Patient-days** are «пацієнто-дні», not the Ministry's «ліжко-дні», which hospital statistics count differently.
   *Device days* are «дні використання пристрою».
9. **Withheld, not carried, not available.** «Не розкриває», with the genitive, says that a figure is held back to
   protect departments; «не містить» that the dataset does not have it; «Недоступно.» and «Немає даних.» keep *Not
   available.* and *No data.* apart.
10. **Removed and deleted.** «Вилучено» means left out of the analysis, while the record stays in the database;
    «видалити» is to delete in DHIS2.
11. **Contaminated wound and contaminated culture.** The wound class is «забруднена», a culture's contamination
    «контамінація».
12. **Purulent drainage and drain.** The discharge is «гнійні виділення», the device «дренаж».
13. **Superficial, deep, and organ/space infections** are «поверхнева ІОХВ», «глибока ІОХВ», and «ІОХВ
    органа/порожнини», after the Ministry's names, which have no word for *incisional*. The Ministry prints
    «органу/порожнини» (905) and «орган/порожнина» (1614 surveillance, p. 42); a part of the body has the genitive
    «органа».
14. **Date of infection.** It is «дата виникнення інфекції», the first signs, never «дата інфікування», which is the
    moment of transmission.
15. **Primary sepsis/BSI** is «первинний сепсис/первинна інфекція кровотоку», with the adjective twice, since it
    agrees with each noun. *Clinical sepsis* is «клінічно встановлений сепсис».
16. **Medical NEC and surgical NEC** are defined by findings, not by the treatment: «НЕК без хірургічних ознак» and
    «НЕК із хірургічними ознаками», never «медичний НЕК».

## Mistakes to Avoid

| Not | But | Why |
| --- | --- | --- |
| некротичний ентероколіт | некротизуючий ентероколіт | the name in 905 and 182 protocol |
| ділянка хірургічного втручання | область хірургічного втручання | 905 and 1614; the abbreviation ІОХВ rests on it |
| поступлення | госпіталізація | 1614 surveillance has «поступлення», 905 and 182 protocol have «госпіталізація» |
| нозокоміальний | госпітальний | *nosocomial* and *hospital-acquired* are one word here |
| респіраторна підтримка, респіраторний дистрес | дихальна підтримка, дихальні розлади | 182 protocol, 873 protocol; «респіраторний дистрес» suggests the syndrome. *Respiratory care*, the care itself, is «респіраторна допомога» |
| асоційований із ЦВК | повʼязаний із ЦВК | 905, «повʼязана з ЦВК» |
| кишківник | кишечник | 905 mixes the two, 182 protocol has «кишечник» |
| блювота; кал | блювання; випорожнення | 905 |
| вага при народженні | маса тіла при народженні | 182 protocol |
| немовля | дитина; новонароджений for *neonate* | *infant* also covers children past the 28th day |
| важка інфекція | тяжка інфекція | 905; «важкий» is heavy or difficult |
| стійкість, стійкий (to antibiotics) | резистентність, резистентний | one family of words throughout |
| умовно чиста, контамінована (wound) | чиста забруднена, забруднена | 1614 surveillance, p. 36 |
| представляє небезпеку | становить небезпеку | calque, also in the ASA classes of 1614 surveillance |
| обʼєднаний показник | зведений показник | *pooled*; «обʼєднаний» says that departments merged |
| грубий показник | нестандартизований показник | *crude rate*; «грубий» reads as *rough* |
| експоновані пацієнти | пацієнти з фактором | *exposed patients* |
| референсний, бенчмарк, кейс-мікс | референтний, дані для порівняння, склад пацієнтів | jargon |
| практики (догляду) | догляд; підходи до … | *practices*; the plural is a calque |
| ефективний період | фактичний період | *effective* is here what the data really span |
| бацили | палички | *bacilli* by their shape; «бацили» is the genus *Bacillus* |
| грибки; дріжджі | гриби; дріжджові гриби | *fungi*; *yeasts* |
| сімейство | родина | *family* as a rank |

## Names That Stay

1. **Names of the project and of software** stay in Latin letters and are not inflected: NeoIPC, NeoIPC
   Surveillance, NeoDeco, DHIS2, Tracker Capture, neoipcr, Weblate, Zenodo. A Ukrainian noun before the name carries
   the case where the sentence needs one: «команда NeoIPC Surveillance».
2. **Scientific names of infectious agents** stay in Latin and are not inflected; a Ukrainian adjective or noun stands
   before them: «метицилінорезистентний Staphylococcus aureus». Vernacular names are translated: «Еховірус». In the
   names of viruses and diseases *fever* is «гарячка», as a sign on the forms «лихоманка».
3. **Names of institutions, programmes, and classifications** take their usual Ukrainian form: «Світовий банк»,
   «Горизонт 2020», «Загальний регламент про захист даних (GDPR)».
4. **Categories of antibiotics** are translated, as in order 1513: *Access* «Доступ», *Watch* «Спостереження»,
   *Reserve* «Резерв». The name of the classification, AWaRe, stays.
5. **Buttons and headings of DHIS2** stand in DHIS2's own Ukrainian in quotation marks, with the English in
   parentheses at the first mention in a string, because many users see the English interface: «натисніть
   «Завершити» (Complete)». Quote the button as the interface has it, even where its grammar does not fit: «Додати
   новий» (Add new).
6. **Forms, fields, and options of the NeoIPC Surveillance** stand in quotation marks in the words of the form, and
   only the noun before them is inflected: «у формі «Завершення епідеміологічного нагляду»».
7. **DHIS2's concepts** have DHIS2's words: *event* «подія», *program stage* «етап програми», *organisation unit*
   «організаційний підрозділ». A neonatal *department*, *ward*, or *unit* in the clinical sense is «відділення».
