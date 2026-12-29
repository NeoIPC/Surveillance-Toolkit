# The Validation Rules of the NeoIPC Surveillance

The tables of flagged records in the Partner Report and the Reference Report name the rule that flagged a record and link its name to its section here.

## The Rules

A validation rule checks one property of a surveillance record against the protocol. The sentence under each rule here says what the rule checks.

A rule removes the whole patient record, with its admissions and forms. Where it flags an infection that came too early, too soon after another of its type, or outside the follow-up of a surgical procedure, it removes that infection alone. A rule that is only a warning removes nothing, and an exception list can keep a record.

### <a id="rule-1"></a>Patient without an admission (1)

The patient record has no enrolment.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [The Patient Record Does Not Have an Enrolment](#sec-problem-details-1)

### <a id="rule-2"></a>Surveillance ended, admission still active (2)

The surveillance end form is completed while the enrolment is still active.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [The Patient Record Has a Completed Surveillance End Form but the Enrolment Is Still Active](#sec-problem-details-2)

### <a id="rule-3"></a>Two different admission dates (3)

The admission date in the admission form differs from the admission date in the enrolment.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [The Admission Date in the Admission Form Differs From the Admission Date in the Enrolment](#sec-problem-details-3)

### <a id="rule-4"></a>Surveillance end before admission (4)

The surveillance end date is earlier than the admission date on the admission form.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [The Date of the End of the Surveillance Is Earlier Than the Date of Admission in the Admission Form](#sec-problem-details-4)

### <a id="rule-5"></a>Admission form not completed (5)

The admission form is not completed.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [The Patient Record’s Admission Form Is Not Completed](#sec-problem-details-5)

### <a id="rule-6"></a>Surveillance end form not completed (6)

The enrolment is completed but the surveillance end form is not.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [The Patient Record Has a Completed Enrolment but the Surveillance End Form Is Not Completed](#sec-problem-details-6)

### <a id="rule-7"></a>Sepsis form not completed (7)

The enrolment or the surveillance end form is completed but a sepsis form is not.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [The Patient Record Contains a Completed Patient Enrolment or Surveillance End Form, but an Event Form Is Not Completed](#sec-problem-details-7)

### <a id="rule-8"></a>NEC form not completed (8)

The enrolment or the surveillance end form is completed but a necrotizing enterocolitis form is not.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [The Patient Record Contains a Completed Patient Enrolment or Surveillance End Form, but an Event Form Is Not Completed](#sec-problem-details-7)

### <a id="rule-9"></a>Pneumonia form not completed (9)

The enrolment or the surveillance end form is completed but a pneumonia form is not.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [The Patient Record Contains a Completed Patient Enrolment or Surveillance End Form, but an Event Form Is Not Completed](#sec-problem-details-7)

### <a id="rule-10"></a>Surgical procedure form not completed (10)

The enrolment or the surveillance end form is completed but a surgical procedure form is not.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [The Patient Record Contains a Completed Patient Enrolment or Surveillance End Form, but an Event Form Is Not Completed](#sec-problem-details-7)

### <a id="rule-11"></a>SSI form not completed (11)

The enrolment or the surveillance end form is completed but a surgical site infection form is not.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [The Patient Record Contains a Completed Patient Enrolment or Surveillance End Form, but an Event Form Is Not Completed](#sec-problem-details-7)

### <a id="rule-12"></a>Sepsis dated outside the stay (12)

A sepsis form is dated outside the time frame of its enrolment.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [The Patient Record Contains an Event Form With a Date That Is Not Within the Time Frame of a Documented Admission](#sec-problem-details-8)

### <a id="rule-13"></a>NEC dated outside the stay (13)

A necrotizing enterocolitis form is dated outside the time frame of its enrolment.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [The Patient Record Contains an Event Form With a Date That Is Not Within the Time Frame of a Documented Admission](#sec-problem-details-8)

### <a id="rule-14"></a>Pneumonia dated outside the stay (14)

A pneumonia form is dated outside the time frame of its enrolment.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [The Patient Record Contains an Event Form With a Date That Is Not Within the Time Frame of a Documented Admission](#sec-problem-details-8)

### <a id="rule-15"></a>Operation dated outside the stay (15)

A surgical procedure form is dated outside the time frame of its enrolment.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [The Patient Record Contains an Event Form With a Date That Is Not Within the Time Frame of a Documented Admission](#sec-problem-details-8)

### <a id="rule-17"></a>Overlapping admissions of one patient (17)

The time interval of an enrolment overlaps with that of another enrolment of the same patient.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [The Patient Record Contains an Enrolment Whose Time Interval Overlaps With That of Another Enrolment](#sec-problem-details-9)

### <a id="rule-18"></a>Patient days contradict the dates (18)

The number of patient days does not match the value calculated from the admission and surveillance end dates.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [The Number of Patient Days Does Not Match the Calculated Value](#sec-problem-details-10)

### <a id="rule-19"></a>SSI outside the follow-up (19)

A surgical site infection did not occur during the follow-up period of a recorded surgical procedure.

This rule removes the flagged infection alone.

Explanation: [The Surgical Site Infection Did Not Occur During the Follow-Up Period of a Surgical Procedure](#sec-problem-details-11)

### <a id="rule-20"></a>Infectious agent name not recognized (20)

A manually entered infectious agent cannot be assigned to a catalogued one.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [The Manually Entered Infectious Agent Cannot Be Assigned](#sec-problem-details-12)

### <a id="rule-21"></a>Too few antibiotic substance days (21)

The antibiotic substance days sum to less than the total number of antibiotic days.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [The Sum of All Antibiotic Substance Days Is Less Than the Total Number of Antibiotic Days](#sec-problem-details-13)

### <a id="rule-22"></a>Invalid main procedure code (22)

A surgical procedure has an invalid ICHI code as its main procedure code.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [The Surgical Procedure Has an Invalid ICHI Code](#sec-problem-details-14)

### <a id="rule-23"></a>Invalid first side procedure code (23)

A surgical procedure has an invalid ICHI code as its first side procedure code.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [The Surgical Procedure Has an Invalid ICHI Code](#sec-problem-details-14)

### <a id="rule-24"></a>Invalid second side procedure code (24)

A surgical procedure has an invalid ICHI code as its second side procedure code.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [The Surgical Procedure Has an Invalid ICHI Code](#sec-problem-details-14)

### <a id="rule-25"></a>Surveillance end form missing (25)

The enrolment is completed but has no surveillance end form.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [The Patient Record Has a Completed Enrolment but no Surveillance End Form](#sec-problem-details-15)

### <a id="rule-26"></a>Admission form missing (26)

The enrolment is completed but has no admission form.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [The Patient Record Has a Completed Enrolment but no Admission Form](#sec-problem-details-16)

### <a id="rule-27"></a>Day of life mismatch, sepsis (27)

The day of life stored in the sepsis form does not match the value calculated from the dates.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [The Day of Life Stored in the Form Does Not Match the Calculated Value](#sec-problem-details-17)

### <a id="rule-28"></a>Day after admission mismatch, sepsis (28)

The day of occurrence after admission stored in the sepsis form does not match the value calculated from the dates.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [The Day of Occurrence After Admission Stored in the Form Does Not Match the Calculated Value](#sec-problem-details-18)

### <a id="rule-29"></a>Sepsis too early in life (29)

A sepsis occurred within the first three days of life.

This rule removes the flagged infection alone.

Explanation: [The Infection Occurred Within the First Three Days of Life](#sec-problem-details-19)

### <a id="rule-30"></a>Sepsis too early in stay (30)

A sepsis occurred before the third day of the stay.

This rule removes the flagged infection alone.

Explanation: [The Infection Occurred Before the Third Day of the Stay](#sec-problem-details-20)

### <a id="rule-31"></a>Day of life mismatch, pneumonia (31)

The day of life stored in the pneumonia form does not match the value calculated from the dates.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [The Day of Life Stored in the Form Does Not Match the Calculated Value](#sec-problem-details-17)

### <a id="rule-32"></a>Day after admission mismatch, pneumonia (32)

The day of occurrence after admission stored in the pneumonia form does not match the value calculated from the dates.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [The Day of Occurrence After Admission Stored in the Form Does Not Match the Calculated Value](#sec-problem-details-18)

### <a id="rule-33"></a>Pneumonia too early in life (33)

A pneumonia occurred within the first three days of life.

This rule removes the flagged infection alone.

Explanation: [The Infection Occurred Within the First Three Days of Life](#sec-problem-details-19)

### <a id="rule-34"></a>Pneumonia too early in stay (34)

A pneumonia occurred before the third day of the stay.

This rule removes the flagged infection alone.

Explanation: [The Infection Occurred Before the Third Day of the Stay](#sec-problem-details-20)

### <a id="rule-35"></a>Day of life mismatch, NEC (35)

The day of life stored in the necrotizing enterocolitis form does not match the value calculated from the dates.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [The Day of Life Stored in the Form Does Not Match the Calculated Value](#sec-problem-details-17)

### <a id="rule-36"></a>Day after admission mismatch, NEC (36)

The day of occurrence after admission stored in the necrotizing enterocolitis form does not match the value calculated from the dates.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [The Day of Occurrence After Admission Stored in the Form Does Not Match the Calculated Value](#sec-problem-details-18)

### <a id="rule-37"></a>NEC too early in life (37)

A necrotizing enterocolitis occurred within the first three days of life.

This rule removes the flagged infection alone.

Explanation: [The Infection Occurred Within the First Three Days of Life](#sec-problem-details-19)

### <a id="rule-38"></a>NEC too early in stay (38)

A necrotizing enterocolitis occurred before the third day of the stay.

This rule removes the flagged infection alone.

Explanation: [The Infection Occurred Before the Third Day of the Stay](#sec-problem-details-20)

### <a id="rule-39"></a>Day of life mismatch, operation (39)

The day of life stored in the surgical procedure form does not match the value calculated from the dates.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [The Day of Life Stored in the Form Does Not Match the Calculated Value](#sec-problem-details-17)

### <a id="rule-40"></a>Day after admission mismatch, operation (40)

The day of occurrence after admission stored in the surgical procedure form does not match the value calculated from the dates.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [The Day of Occurrence After Admission Stored in the Form Does Not Match the Calculated Value](#sec-problem-details-18)

### <a id="rule-41"></a>Day of life mismatch, SSI (41)

The day of life stored in the surgical site infection form does not match the value calculated from the dates.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [The Day of Life Stored in the Form Does Not Match the Calculated Value](#sec-problem-details-17)

### <a id="rule-42"></a>Day after admission mismatch, SSI (42)

The day of occurrence after admission stored in the surgical site infection form does not match the value calculated from the dates.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [The Day of Occurrence After Admission Stored in the Form Does Not Match the Calculated Value](#sec-problem-details-18)

### <a id="rule-43"></a>Long-open stay, end form missing (43)

The enrolment is still active more than 120 days after the admission and has no surveillance end form.

A rule that is only a warning removes nothing, and an exception list can keep a record.

Explanation: [The Enrolment Has Been Active for More Than 120 Days and Has No Surveillance End Form](#sec-problem-details-21)

### <a id="rule-44"></a>Long-open stay, end form incomplete (44)

The enrolment is still active more than 120 days after the admission and its surveillance end form is not completed.

A rule that is only a warning removes nothing, and an exception list can keep a record.

Explanation: [The Enrolment Has Been Active for More Than 120 Days and Its Surveillance End Form Is Not Completed](#sec-problem-details-22)

### <a id="rule-45"></a>Infant too old at admission (45)

The day of life at admission is above 120, the last eligible day.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [The Admission Occurred After Day of Life 120](#sec-problem-details-23)

### <a id="rule-46"></a>Day of life at admission implausible (46)

The day of life at admission of an infant transferred or readmitted after the day of birth is missing or below 2.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [The Day of Life at Admission Is Missing or Implausible for a Transferred or Readmitted Infant](#sec-problem-details-24)

### <a id="rule-47"></a>Readmission recorded as first admission (47)

A later enrolment of the patient is recorded as an admission from the delivery room or on the day of birth.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [A Later Enrolment Is Recorded as an Admission From the Delivery Room or on the Day of Birth](#sec-problem-details-25)

### <a id="rule-48"></a>Admission on or after death (48)

The enrolment is dated on or after the patient’s recorded death.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [The Enrolment Is Dated on or after the Patient's Recorded Death](#sec-problem-details-26)

### <a id="rule-49"></a>Infection repeated within 14 days (49)

The same type of infection was recorded again fewer than 14 days from the patient's last infection of the type that stood as a new one.

This rule removes the flagged infection alone.

Explanation: [The Same Type of Infection Was Recorded Again Within 14 Days](#sec-problem-details-27)

### <a id="rule-50"></a>Device-associated infection without device days (50)

A device-associated infection’s enrolment counts no days of that device on its surveillance end form.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [The Infection Is Recorded as Device-Associated but the Enrolment Has No Days of That Device](#sec-problem-details-28)

### <a id="rule-51"></a>Day count exceeds patient days (51)

A cumulative day count on the surveillance end form exceeds the number of patient days.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [A Cumulative Day Count Exceeds the Number of Patient Days](#sec-problem-details-29)

### <a id="rule-52"></a>Incomplete antibiotic substance entry (52)

An antibiotic substance entry holds a substance without its days or days without a substance.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [The Antibiotic Substance Entries Are Inconsistent](#sec-problem-details-30)

### <a id="rule-53"></a>Antibiotic entry with excess days (53)

An antibiotic substance’s days exceed the total antibiotic days or the patient days.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [The Antibiotic Substance Entries Are Inconsistent](#sec-problem-details-30)

### <a id="rule-54"></a>Antibiotic substance entered twice (54)

The same antibiotic substance is recorded in two substance entries; where its entries together record more days than the total antibiotic days or the patient days, rule 62 or 63 reports them instead.

A rule that is only a warning removes nothing, and an exception list can keep a record.

Explanation: [The Antibiotic Substance Entries Are Inconsistent](#sec-problem-details-30)

### <a id="rule-55"></a>Contradictory secondary bloodstream infection (55)

The secondary bloodstream infection item disagrees with the infectious agents recorded for the secondary bloodstream infection.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [The Secondary Bloodstream Infection Item Disagrees With the Infectious Agents Recorded](#sec-problem-details-31)

### <a id="rule-56"></a>Multiple birth, fewer than two infants (56)

A patient recorded as part of a multiple birth has fewer than two infants at birth.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [Fewer Than Two Infants Recorded for a Multiple Birth](#sec-problem-details-32)

### <a id="rule-57"></a>Weight and gestational age missing (57)

A patient record holds neither a birth weight nor a gestational age.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [The Patient Record Holds Neither a Birth Weight Nor a Gestational Age](#sec-problem-details-33)

### <a id="rule-58"></a>Malformed gestational age (58)

A patient record’s gestational age is recorded in a format other than the one the registration form requires.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [The Gestational Age Is Recorded in a Format the Registration Form Does Not Accept](#sec-problem-details-34)

### <a id="rule-59"></a>Sepsis definition not met (59)

A completed sepsis form without an infectious agent does not meet the definition of clinical sepsis.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [A Sepsis Form Without an Infectious Agent Does Not Meet the Definition of Clinical Sepsis](#sec-problem-details-35)

### <a id="rule-60"></a>NEC definition not met (60)

A completed necrotizing enterocolitis form meets neither the symptom-based nor the surgical definition.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [A Necrotizing Enterocolitis Form Meets Neither Definition](#sec-problem-details-36)

### <a id="rule-61"></a>SSI definition not met (61)

A completed surgical site infection form does not meet the definition of the type of infection it records.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [A Surgical Site Infection Form Does Not Meet the Definition of the Type It Records](#sec-problem-details-37)

### <a id="rule-62"></a>Days of one antibiotic exceed antibiotic days (62)

The entries of one antibiotic substance together record more days than the total antibiotic days.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [The Antibiotic Substance Entries Are Inconsistent](#sec-problem-details-30)

### <a id="rule-63"></a>Days of one antibiotic exceed patient days (63)

The entries of one antibiotic substance together record more days than the patient days.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [The Antibiotic Substance Entries Are Inconsistent](#sec-problem-details-30)

### <a id="rule-64"></a>Form under another department (64)

An event is recorded under a department other than the one its stay stands under.

A rule that is only a warning removes nothing, and an exception list can keep a record.

Explanation: [A Record Stands Under a Department Other Than Its Stay's](#sec-problem-details-40)

### <a id="rule-65"></a>Patient under another department (65)

A patient record stands under a department none of the patient's stays stands under.

A rule that is only a warning removes nothing, and an exception list can keep a record.

Explanation: [A Record Stands Under a Department Other Than Its Stay's](#sec-problem-details-40)

### <a id="rule-66"></a>Doubtful wound class I (66)

A surgical procedure is recorded with wound class I although one of its codes opens a tract.

A rule that is only a warning removes nothing, and an exception list can keep a record.

Explanation: [The Codes of a Surgical Procedure Leave a Question Open](#sec-problem-details-38)

### <a id="rule-67"></a>Surgical approach without operation (67)

A surgical procedure is placed by its approach codes alone, with no code placing the operation done through them.

A rule that is only a warning removes nothing, and an exception list can keep a record.

Explanation: [The Codes of a Surgical Procedure Leave a Question Open](#sec-problem-details-38)

### <a id="rule-68"></a>Procedure that cannot be grouped (68)

A surgical procedure holds a code NeoIPC cannot group from the procedure's codes.

A rule that is only a warning removes nothing, and an exception list can keep a record.

Explanation: [The Codes of a Surgical Procedure Leave a Question Open](#sec-problem-details-38)

### <a id="rule-69"></a>Percutaneous abdominal drainage as operation (69)

A surgical procedure carries a percutaneous abdominal drainage, which is no surgical procedure.

A rule that is only a warning removes nothing, and an exception list can keep a record.

Explanation: [The Codes of a Surgical Procedure Leave a Question Open](#sec-problem-details-38)

### <a id="rule-70"></a>SSI with two possible operations (70)

A second surgical procedure holds a surgical site infection in its follow-up window beside the one the infection is attributed to, so the record cannot say which operation opened the infected site.

A rule that is only a warning removes nothing, and an exception list can keep a record.

Explanation: [The Record Cannot Say Which Operation Opened the Infected Site](#sec-problem-details-41)

### <a id="rule-71"></a>SSI after same-day operations (71)

Two or more surgical procedures of one date hold a surgical site infection in their follow-up windows together, so the surgical site infection rate counts it once.

A rule that is only a warning removes nothing, and an exception list can keep a record.

Explanation: [The Record Cannot Say Which Operation Opened the Infected Site](#sec-problem-details-41)

### <a id="rule-72"></a>SSI without an attributable operation (72)

A surgical procedure form holds a surgical site infection in its follow-up window although no surgical procedure takes it.

A rule that is only a warning removes nothing, and an exception list can keep a record.

Explanation: [The Record Cannot Say Which Operation Opened the Infected Site](#sec-problem-details-41)

### <a id="rule-73"></a>Birth weight missing (73)

A patient record holds no birth weight although its gestational age is recorded.

A rule that is only a warning removes nothing, and an exception list can keep a record.

Explanation: [The Patient Record Lacks the Birth Weight](#sec-problem-details-39)

### <a id="rule-74"></a>Day count left blank (74)

A completed surveillance end form leaves a day count blank.

A rule that is only a warning removes nothing, and an exception list can keep a record.

Explanation: [A Day Count Is Missing From the Surveillance End Form](#sec-problem-details-42)

### <a id="rule-75"></a>Compulsory answer left blank (75)

A completed form leaves a compulsory answer blank that the analyses use.

A rule that is only a warning removes nothing, and an exception list can keep a record.

Explanation: [A Compulsory Answer Is Missing From a Completed Form](#sec-problem-details-43)

## Explanations

The sections below explain what a flagged record of a rule means; each rule above links to its explanation.

### <a id="sec-problem-details-1"></a>The Patient Record Does Not Have an Enrolment

This problem typically occurs when someone has tried to delete a patient's data (a patient record) but has only deleted the patient enrolment instead.

What remains is a patient record without patient enrolment, which exists in the system as a data orphan.
These patient records will not appear in the list of registered patients and their data cannot be listed in any reports, as most of the information required for analysis is missing.
However, if you try to enter a new patient with the same NeoIPC Patient ID, the system will recognize that this ID is already being used by a different patient and will reject the entry.

Depending on whether you want to continue using the data entered in the patient record or not, you have different options for resolving this situation. However, for both, you first have to open the Tracked Entity Instance Dashboard of the patient record, which is not so easy for patient records without registration using the standard DHIS2 tools.
If you do not yet know how this works, please read [Opening the Tracked Entity Instance Dashboard of a Patient Record](#sec-solution-1).

If you have opened the Tracked Entity Instance Dashboard of the patient record and do not want to keep the data, you can delete the patient record completely (see [Deleting a Patient Record](#sec-solution-2)).
If you want to keep the data and include the patient in NeoIPC Surveillance, you can instead create a patient enrolment for the patient record (see [Adding an Enrolment to a Patient Record](#sec-solution-3)).

### <a id="sec-problem-details-2"></a>The Patient Record Has a Completed Surveillance End Form but the Enrolment Is Still Active

When you complete the surveillance end form, you should normally also complete the enrolment to mark the case as complete and ready for analysis and to protect it from accidental changes.
If you do not do this, the data for the patient in question will not be included in your analyses.
The easiest way to do this is to click 'Complete event and enrollment' in the dialogue box that appears after clicking 'Complete' in the surveillance end form. If you want to complete an enrolment afterwards and don't know how to do it, please follow the instructions in [Completing an Enrolment](#sec-solution-4).

### <a id="sec-problem-details-3"></a>The Admission Date in the Admission Form Differs From the Admission Date in the Enrolment

The NeoIPC Surveillance Platform requires a patient's admission date for internal calculations. The date must be present twice, once in the patient enrolment and once in the admission form (see [The two input fields for the admission date must match](#fig-the-two-admission-dates)).
Normally, the admission form automatically takes the admission date from the patient registration.
There is also an input validation that prevents you from completing an admission form if the admission date does not match the admission date in the patient registration.
But you can change the admission date in the patient registration and confirm the change in the warning dialogue that appears (see [If you subsequently change an admission date in the patient registration, a warning dialogue appears](#fig-warning-enrolment-admission-date)).
The system can make erroneous calculations if it has two different admission dates for the same patient registration. Therefore, this must be prevented.

Please ensure that the correct admission date for the patient in question is entered in both the 'Admission date' field of the enrolment form and the 'Admission date' field of the admission form (see [Changing the Admission Date](#sec-solution-6)).

<a id="fig-the-two-admission-dates"></a>
![The two input fields for the admission date must match](../reports/Validation-Report/img/fig-the-two-admission-dates.png)

<a id="fig-warning-enrolment-admission-date"></a>
![If you subsequently change an admission date in the patient registration, a warning dialogue appears](../reports/Validation-Report/img/fig-warning-enrolment-admission-date.png)

### <a id="sec-problem-details-4"></a>The Date of the End of the Surveillance Is Earlier Than the Date of Admission in the Admission Form

When a patient's surveillance has ended, the date on which this happened must be entered on the Surveillance End form. Naturally, the earliest the surveillance can end is on the day it started, but not before.
In order for the system to calculate the denominator data and determine the patient's risk of infection, both the admission date and the surveillance end date must be entered correctly.
If this error occurs, you have either entered an incorrect admission date or an incorrect end of surveillance date.
To correct the admission date, please refer to [Changing the Admission Date](#sec-solution-6). To correct the surveillance end date, see [Changing the Date of an Event in an Event Form](#sec-solution-7).

### <a id="sec-problem-details-5"></a>The Patient Record’s Admission Form Is Not Completed

For each inpatient stay of a patient to be included in NeoIPC Surveillance, an enrolment must be created on the NeoIPC Surveillance platform.
This must always include a completed admission form in addition to the patient information.
This form is automatically created and opened when a patient is enrolled and should be completed and closed immediately (see [Completing an Event Form](#sec-solution-8)) so that the data is available for internal calculations and analysis.

### <a id="sec-problem-details-6"></a>The Patient Record Has a Completed Enrolment but the Surveillance End Form Is Not Completed

The surveillance end form is a mandatory form that must always be completed and closed before the patient enrolment is completed so that the data can be analysed later.
The data of a patient record without a surveillance end form cannot be included in analyses because the most important denominator data for calculating the rates is missing.

Please reopen the enrolment (see [Reopening a Closed Enrolment to Make Changes](#sec-solution-5)), fill in the surveillance end form, complete it (see [Completing an Event Form](#sec-solution-8)) and then complete the enrolment again (see [Completing an Enrolment](#sec-solution-4)).

### <a id="sec-problem-details-7"></a>The Patient Record Contains a Completed Patient Enrolment or Surveillance End Form, but an Event Form Is Not Completed

When you have ended surveillance for a patient and completed enrolment, you should have all the information you need to apply the NeoIPC Surveillance definitions and to fill out and complete event forms that you have started, or to delete them if the definitions are not met.
Since input validation only occurs when forms are completed, data from incomplete forms cannot be included in analyses.

Please complete the form (see [Completing an Event Form](#sec-solution-8)).

### <a id="sec-problem-details-8"></a>The Patient Record Contains an Event Form With a Date That Is Not Within the Time Frame of a Documented Admission

The surveillance period for a patient enrolled in the NeoIPC Surveillance begins on admission and ends when the patient is discharged or dies.
Risk factors and infections are only recorded and documented in the NeoIPC Surveillance platform during this period.
This approach naturally means that all documented bloodstream infections, cases of necrotizing enterocolitis, pneumonias and surgical procedures must have occurred between the date of admission and the date on which surveillance ends.
A surgical site infection is the exception: it belongs to the follow-up period of its surgical procedure, which may extend beyond the discharge, so its date may lie outside the admission during which it is recorded, for example when the patient is readmitted because of it.
Any other event form with a date that does not fall within this time interval indicates either an input error or a misunderstanding of the intended procedure. The error is not necessarily in the form itself. An incorrect admission date or an incorrect date in the Surveillance-End form can also cause this error.

Please check the relevant data and correct the incorrect date (see [Changing the Admission Date](#sec-solution-6) and [Changing the Date of an Event in an Event Form](#sec-solution-7)).
If you have started an event form and at the end of the surveillance you find that the criteria of the NeoIPC Surveillance Definitions are not met, please delete the form (see [Deleting an Event Form](#sec-solution-12)).

### <a id="sec-problem-details-9"></a>The Patient Record Contains an Enrolment Whose Time Interval Overlaps With That of Another Enrolment

The majority of patients included in NeoIPC have only one hospital stay during the observation period, which starts with the first admission (usually at birth) and ends with discharge.
Only in a few cases are patients readmitted to hospital after discharge.
For this situation, the NeoIPC surveillance platform has the concept of enrolments, which allows patients who are readmitted after discharge to be included in the surveillance for a second (and third, fourth, etc.) time.
Naturally, the time intervals in which a patient is treated as an inpatient cannot overlap, and it follows that a new enrolment in the NeoIPC Surveillance platform can only start on the day after the last discharge at the earliest (in case a patient is discharged and readmitted on the same day, we ignore the discharge).

In the case mentioned in the error message, there are multiple enrolments with overlapping surveillance periods (the period between the admission date and the surveillance end date). This may be due to either an input error in one of the date values or a misunderstanding of the purpose of the enrolment.

Please correct any incorrect dates (see [Changing the Admission Date](#sec-solution-6)) or delete any redundant enrolments (see [Deleting an Enrolment](#sec-solution-13)) so that there is exactly one enrolment for each of the patient's hospital stays.

### <a id="sec-problem-details-10"></a>The Number of Patient Days Does Not Match the Calculated Value

The patient days value entered in the End of Surveillance form is automatically calculated from the end of surveillance date and the admission date of the enrolment.
The number of patient days is one of the most important pieces of information for calculating rates in various analyses, and is also used to validate entries in several other fields. For example, the number of device days (CVC, PVC, ventilation, ...) cannot be greater than the number of patient days, which is checked during entry.
For these reasons, it is very important that the value for patient days is correct.

If this error message appears in the validation report, we have found that the stored value for patient days is not correct.
There can be two reasons for this:

1. an error in our automatic calculation prior to 21 August 2024 has caused the patient days value to be one day too low.
2. the admission date of the enrolment was changed after the end of surveillance form was completed.

As for the first reason, we are truly sorry, because it is a problem that we have caused and that is creating work for you.
Normally we would do everything possible to avoid this, and in the case of automatically calculated values this would be possible in principle - despite our basic policy of never changing the values entered by our partners without consultation - but unfortunately in this case the validation of the entries sometimes leads to an additional problem that we cannot solve ourselves with the information available to us.
For example, in some cases you may want to enter the same number of days ('device days') as the number of patient days for certain risk or protective factors (e.g. there are regular cases where the number of human milk days is the same as the number of patient days). In these cases, the value for the corresponding device days would also have to be adjusted, which we cannot do because we do not know the true value.

The second reason described above also has the input validation problem described in the previous paragraph, which explains why the NeoIPC Surveillance Platform does not simply recalculate the value automatically when the admission date of the enrolment is changed.

Regardless of the cause of the problem, please update the patient days value in the Surveillance End form (see [Updating Calculated Values in Event Forms](#sec-solution-11)) and then check if other values need to be updated and adjust them if necessary.

### <a id="sec-problem-details-11"></a>The Surgical Site Infection Did Not Occur During the Follow-Up Period of a Surgical Procedure

After surgery, patients are followed up as part of NeoIPC Surveillance for surgical site infections.
The follow-up period is defined as follows (the day of surgery is day 1):

* Superficial incisional infection: 30 days
* Deep incisional infection: 30 days or 90 days if an implant was inserted
* Organ/space infection: 30 days or 90 days if an implant was inserted

If this message appears in the validation report, the specified patient record contains a form for a surgical site infection, but not for a surgical procedure in the 30 or 90 days prior to that, as defined above.

There may be different reasons for this:

1. A form was created for the surgical procedure, but the period of time between the procedure and the infection is too long.

    It is very unlikely that the infection is still related to the procedure after such a long time.
    Please check the documented findings again carefully and, if necessary, consult with the treating neonatologist and/or surgeon.
    If you still believe that this is a surgical site infection, please contact us (e.g. via our [support email address](mailto:NeoIPC-Support@charite.de)).
    If you have verified that it is not a surgical site infection, please delete the event form (see [Deleting an Event Form](#sec-solution-12)).

2. No form has been created for the surgical procedure.

    Please create an event form for the surgical procedure in the NeoIPC Surveillance platform (see [Adding an Event Form](#sec-solution-14)), fill it out and complete it (see [Completing an Event Form](#sec-solution-8)).

3. The date for the surgical procedure or surgical site infection was entered incorrectly.

    Please correct the erroneous date in the corresponding event form (see [Changing the Date of an Event in an Event Form](#sec-solution-7)).

### <a id="sec-problem-details-12"></a>The Manually Entered Infectious Agent Cannot Be Assigned

Since the NeoIPC Surveillance Platform's list of infectious agents cannot contain all those occurring worldwide, we have created the option of adding infectious agents that are not in the database as free text.
When this happens, we try to find out which infectious agent it is, add it to the database, and then assign the entered text to this new entry so that it can be grouped and analysed in the future.

If this message appears in the validation report, we were unable to find out which infectious agent (species, genus, family) is involved for the free text entered and were therefore unable to make a meaningful assignment.
As a result, the infectious agent entered cannot appear in analyses or the reference data report.

If in doubt, please consult your microbiological laboratory or try to find the correct infectious agent using taxonomic databases such as [LPSN](https://www.bacterio.net/), [MycoBank](https://www.mycobank.org/), or [ICTV](https://ictv.global/taxonomy) and inform us so that we can include it in the database.

### <a id="sec-problem-details-13"></a>The Sum of All Antibiotic Substance Days Is Less Than the Total Number of Antibiotic Days

In the Surveillance End form, the number of days on which a patient received (any) antibiotic treatment (antibiotic days) and the number of days on which each antibiotic substance was used (substance days) are recorded.
By nature, the number of antibiotic days must be less than or equal to the value obtained by adding all substance days.
Unfortunately, the input validation that checks this does not work reliably and can be bypassed, which leads to this error message in the validation report.

Please reopen the Surveillance End form (see [Incompleting a Completed Event Form to Make Changes](#sec-solution-9)) and enter the correct values for the individual substance days or the correct value for the antibiotic days.

### <a id="sec-problem-details-14"></a>The Surgical Procedure Has an Invalid ICHI Code

The stratification of surgical procedures in NeoIPC Surveillance is complicated by the lack of an internationally used coding system for surgical and other medical procedures.
Although many countries use variants of the WHO's ‘International Classification Of Procedures In Medicine’ (ICPM), almost all of them have national variants, making international comparisons difficult.
For this reason, when developing the NeoIPC Surveillance methods, we have decided to use the International Classification of Health Interventions (ICHI), which is currently being developed by the WHO in connection with ICD-11.
The disadvantage of this decision is that none of our partners can use their familiar national coding system for procedures. The advantage, however, is that we can rely on a modern and very comprehensive coding system that allows us to group and analyse different groups of procedures in a meaningful way.

Please always enter valid ICHI codes in the ‘Main procedure code (ICHI)’ and ‘Side procedure code (ICHI)’ fields.

You can find these codes by entering the English name of the procedure (or part of it) in the ‘Search’ field at the top left of the ICHI Reference Classification at https://icd.who.int/dev11/l-ichi/en.

If you have any problems finding the correct code, please contact us and we will be happy to help.

To correct the reported error, please open the form (see [Opening an Event Form](#sec-solution-15)) and enter the ICHI code for the procedure instead of the existing code.
If the form has already been completed, it will need to be reopened for editing (see [Incompleting a Completed Event Form to Make Changes](#sec-solution-9)). If the patient registration has also already been completed, you will also need to reopen it for editing beforehand (see [Reopening a Closed Enrolment to Make Changes](#sec-solution-5)).

### <a id="sec-problem-details-15"></a>The Patient Record Has a Completed Enrolment but no Surveillance End Form

The Surveillance End form is a mandatory form that must always be present before you complete the enrolment so that the data can be analysed afterwards.
This error message will appear in the validation report if the patient record contains a completed enrolment without a Surveillance End Form.

Please open the Tracked Entity Instance Dashboard of the patient record (see [Opening the Tracked Entity Instance Dashboard of a Patient Record](#sec-solution-1)), then the patient enrolment (see [Opening an Enrolment in the Tracked Entity Instance Dashboard](#sec-solution-10)), and reopen it (see [Reopening a Closed Enrolment to Make Changes](#sec-solution-5)). Add a Surveillance End form (see [Adding an Event Form](#sec-solution-14)), fill in the data, complete the form (see [Completing an Event Form](#sec-solution-8)), and then complete the patient enrolment again (see [Completing an Enrolment](#sec-solution-4)).

### <a id="sec-problem-details-16"></a>The Patient Record Has a Completed Enrolment but no Admission Form

The Admission Form is a mandatory form that must exist exactly once for each patient admission.
It is usually created automatically, but like any event form, it can be deleted.
If the Admission form for a patient registration has been deleted, a new Admission form must be created and completed before the patient registration is completed, so that the data can be analysed later.

### <a id="sec-problem-details-17"></a>The Day of Life Stored in the Form Does Not Match the Calculated Value

The value of the day of life at the time of the event, which appears on some forms, is automatically calculated from the date of the event, the admission date of the enrolment and the day of life at the time of admission.

If this error message appears in the validation report, we have determined that the stored value for the day of life is incorrect, which in most cases is due to the admission date of the enrolment having been changed after the form in question was completed.

Please update the day of life value in the form (see [Updating Calculated Values in Event Forms](#sec-solution-11)).

If at the same time the error message appears that the stored day of occurrence after admission does not match the calculated value, which is the majority of cases (see [The Day of Occurrence After Admission Stored in the Form Does Not Match the Calculated Value](#sec-problem-details-18)), you only need to perform the procedure described in [Updating Calculated Values in Event Forms](#sec-solution-11) once to update both values.

If the day of life at the time of admission recorded on the admission form is itself wrong, please correct it first (see [Correcting the Day of Life at Admission](#sec-solution-18)).

### <a id="sec-problem-details-18"></a>The Day of Occurrence After Admission Stored in the Form Does Not Match the Calculated Value

The value of the day of occurrence after admission, which appears on some forms, is automatically calculated from the date of the event and the admission date of the enrolment.

If this error message appears in the validation report, we have determined that the stored value for the day of occurrence after admission is incorrect, which in most cases is due to the admission date of the enrolment having been changed after the form in question was completed.

Please update the value of the day of occurrence after admission in the form (see [Updating Calculated Values in Event Forms](#sec-solution-11)).

If at the same time the error message appears that the stored day of life does not match the calculated value, which is the majority of cases (see [The Day of Life Stored in the Form Does Not Match the Calculated Value](#sec-problem-details-17)), you only need to perform the procedure described in [Updating Calculated Values in Event Forms](#sec-solution-11) once to update both values.

### <a id="sec-problem-details-19"></a>The Infection Occurred Within the First Three Days of Life

This message should not necessarily be read as an entry error, but as a warning that an infection was recorded which the surveillance does not count as hospital-acquired.

The purpose of NeoIPC surveillance is to monitor the infections with a potential for prevention in the neonatal department. Most early-onset infections come from pregnancy and delivery rather than from the department, so the NeoIPC Surveillance Protocol asks that an infection whose first symptoms occur within 72 hours after birth is not recorded in the core module. The Protocol allows that cut-off to be set aside for an infection which is clearly hospital-acquired despite the early timing — a clear catheter infection, for example — and such a record, once the NeoIPC support team has accepted it as an exception, stays out of these findings.

We have found that this rule is sometimes overlooked and that some of our partners record early-onset infections, which distorts their own statistics and the reference data.

Please delete the forms of the infections which are not hospital-acquired under this definition (see [Deleting an Event Form](#sec-solution-12)), and correct the infection date (see [Changing the Date of an Event in an Event Form](#sec-solution-7)) or the admission date (see [Changing the Admission Date](#sec-solution-6)) only where one of them was entered as the wrong date.

The report reads the 72 hours as whole days and flags an infection on a day of life of 1, 2, or 3, the day of birth being day 1. It does not read the day of life stored on the infection form. It counts the days from the admission in the enrolment to the date of the infection, taking that day of admission as day of life 1; only an admission the form records as a transfer or readmission after the day of birth starts instead from the day of life recorded on the admission form. Where that recorded day is itself wrong, correcting it changes the day the report derives (see [Correcting the Day of Life at Admission](#sec-solution-18)); for any other admission the day rests on that admission date alone.

### <a id="sec-problem-details-20"></a>The Infection Occurred Before the Third Day of the Stay

An infection which occurred before the third day of the stay — day 1 or day 2 of it — was most probably already present when the infant came to the department, and the surveillance does not record it. For an infant transferred or readmitted to the department the NeoIPC Surveillance Protocol sets exactly this cut-off: an infection counts as hospital-acquired only where the symptoms begin on or after day 3 of the stay, the day of admission counting as day 1. This report applies that cut-off to every admission, since an infection before the third day of a stay is most probably not acquired in the department; an exception the NeoIPC support team has accepted keeps a record out of these findings.

Please delete the forms of the infections which are not hospital-acquired under this definition (see [Deleting an Event Form](#sec-solution-12)), and correct the infection date (see [Changing the Date of an Event in an Event Form](#sec-solution-7)) or the admission date (see [Changing the Admission Date](#sec-solution-6)) only where one of them was entered as the wrong date.

### <a id="sec-problem-details-21"></a>The Enrolment Has Been Active for More Than 120 Days and Has No Surveillance End Form

An enrolment is normally ended, and then completed, when the infant is discharged, transferred or dies.
This message appears in the validation report when an enrolment has been active for more than 120 days after the admission date and has no Surveillance End form.
A stay this long is exceptional, so in most cases the infant left the department long ago and the record was never closed.
Until it is, the patient's data cannot be included in analyses.

If the infant is in fact still in the department, you can safely ignore this message; it disappears once the surveillance has been ended.

Otherwise, please open the Tracked Entity Instance Dashboard of the patient record (see [Opening the Tracked Entity Instance Dashboard of a Patient Record](#sec-solution-1)), then the enrolment (see [Opening an Enrolment in the Tracked Entity Instance Dashboard](#sec-solution-10)), add a Surveillance End form (see [Adding an Event Form](#sec-solution-14)), fill in the data and complete the form (see [Completing an Event Form](#sec-solution-8)), and only then complete the enrolment (see [Completing an Enrolment](#sec-solution-4)).
The Surveillance End form must be added before the enrolment is completed: a completed enrolment without it lacks the denominator data the rates are calculated from.

To see every patient record of your department with an active enrolment, including the ones this report does not list yet, use the list filter described in [Listing the Patients With an Active Enrolment](#sec-solution-16).

### <a id="sec-problem-details-22"></a>The Enrolment Has Been Active for More Than 120 Days and Its Surveillance End Form Is Not Completed

An enrolment is normally ended, and then completed, when the infant is discharged, transferred or dies.
This message appears in the validation report when an enrolment has been active for more than 120 days after the admission date and its Surveillance End form has been started but not completed.
A stay this long is exceptional, so in most cases the surveillance did end and only the last two steps, completing the form and completing the enrolment, were left out.

If the infant is in fact still in the department, you can safely ignore this message; it disappears once the surveillance has been ended and the form completed.

Otherwise, please open the Tracked Entity Instance Dashboard of the patient record (see [Opening the Tracked Entity Instance Dashboard of a Patient Record](#sec-solution-1)), then the enrolment (see [Opening an Enrolment in the Tracked Entity Instance Dashboard](#sec-solution-10)) and its Surveillance End form (see [Opening an Event Form](#sec-solution-15)), check the data, complete the form (see [Completing an Event Form](#sec-solution-8)), and then complete the enrolment (see [Completing an Enrolment](#sec-solution-4)).
The existing form is the one to complete: an enrolment holds a single Surveillance End form, so a second one cannot be added.

To see every patient record of your department with an active enrolment, including the ones this report does not list yet, use the list filter described in [Listing the Patients With an Active Enrolment](#sec-solution-16).

### <a id="sec-problem-details-23"></a>The Admission Occurred After Day of Life 120

An infant is eligible for the Core Module only if it is admitted to a ward of the neonatal department within 120 days of birth, besides meeting the birth weight or gestational age criterion; the day of birth is day of life 1, so an infant admitted on day of life 121 or later is not eligible for the Core Module.
This message appears in the validation report when the admission form of an infant transferred or readmitted to the hospital the day after birth or later records a day of life at admission above 120.
For the other two admission types the platform sets the day of life to 1 itself, so their forms are not checked.

Please check the admission form.
If the day of life was entered incorrectly, open the admission form (see [Opening an Event Form](#sec-solution-15)), reopen it for editing if it is completed (see [Incompleting a Completed Event Form to Make Changes](#sec-solution-9)) and correct the value.
Afterwards, check whether the day of life values on the enrolment's other forms need to be updated (see [Updating Calculated Values in Event Forms](#sec-solution-11)).
If the infant was in fact admitted after day of life 120, it is not eligible for the Core Module: please delete the enrolment (see [Deleting an Enrolment](#sec-solution-13)), or the whole patient record if this is its only enrolment (see [Deleting a Patient Record](#sec-solution-2)).

### <a id="sec-problem-details-24"></a>The Day of Life at Admission Is Missing or Implausible for a Transferred or Readmitted Infant

For an infant transferred or readmitted to the hospital the day after birth or later, the admission form asks for the infant's day of life on the day of admission, because the platform cannot derive it from the admission date alone; for the other two admission types the platform sets it to 1 itself.
Such an infant is at least one day old when it is admitted, so its day of life at admission is 2 or more.
This message appears in the validation report when the admission form records this admission type but the day of life at admission is missing or below 2.

The value matters beyond the admission form: the day of life recorded on every later form of the enrolment is calculated from it, so a missing or wrong value makes those values wrong or leaves them unchecked.

Please open the admission form (see [Opening an Event Form](#sec-solution-15)), reopen it for editing if it is completed (see [Incompleting a Completed Event Form to Make Changes](#sec-solution-9)) and enter the correct day of life, or correct the admission type if the infant was in fact born in the hospital or admitted on the day of birth.
Afterwards, check whether the day of life values on the enrolment's other forms need to be updated (see [Updating Calculated Values in Event Forms](#sec-solution-11)).

### <a id="sec-problem-details-25"></a>A Later Enrolment Is Recorded as an Admission From the Delivery Room or on the Day of Birth

Each hospital stay of a patient is recorded as an enrolment of its own, and the admission form of each enrolment records how the infant came to the department: from the delivery room after a birth in the hospital, transferred or readmitted to the hospital on the day of birth, or transferred or readmitted the day after birth or later.
An enrolment that follows an earlier enrolment of the same patient is a readmission by definition, and a readmission after the day of birth is recorded with the third of these admission types.
This message appears in the validation report when a later enrolment of a patient records one of the first two.

Either the admission type of the later enrolment is wrong, or the two enrolments describe the same hospital stay.

Please open the later enrolment's admission form (see [Opening an Event Form](#sec-solution-15)), reopen it for editing if it is completed (see [Incompleting a Completed Event Form to Make Changes](#sec-solution-9)) and correct the admission type together with the day of life at admission.
Afterwards, check whether the day of life values on the enrolment's other forms need to be updated (see [Updating Calculated Values in Event Forms](#sec-solution-11)).
If the two enrolments describe one stay, please delete the redundant one instead (see [Deleting an Enrolment](#sec-solution-13)).

### <a id="sec-problem-details-26"></a>The Enrolment Is Dated on or after the Patient's Recorded Death

When an infant dies, its surveillance ends on the day of death, which is recorded on the surveillance end form with 'Death' as the reason.
No other hospital stay of the patient can begin on or after that day.
This message appears in the validation report when a patient has a surveillance end form that gives death as the reason and another enrolment whose admission date is on or after the date of that form.

Either the surveillance end form is wrong, because the reason should be 'Discharge/Transfer' or the date is not the day of death, or the later enrolment is wrong, because its admission date was entered incorrectly or because it belongs to a different infant and was created under this patient's NeoIPC-ID by mistake.

Please check the surveillance end form of the enrolment that recorded the death (see [Opening an Event Form](#sec-solution-15); reopen it for editing if it is completed, see [Incompleting a Completed Event Form to Make Changes](#sec-solution-9)) and the admission date of the later enrolment (see [Changing the Admission Date](#sec-solution-6)).
If the later enrolment belongs to another infant, please delete it here (see [Deleting an Enrolment](#sec-solution-13)) and record it under the correct patient.

### <a id="sec-problem-details-27"></a>The Same Type of Infection Was Recorded Again Within 14 Days

According to the NeoIPC Surveillance Protocol, the same type of infection is registered again for a patient only after a minimum of 14 days and a period without relevant symptoms of infection, and a new infectious agent isolated in the same organ system while an infection is recorded is not a new infection.
This message appears in the validation report when a patient's infection of one type (sepsis, necrotizing enterocolitis, pneumonia, or surgical site infection) is dated fewer than 14 days after that patient's last infection of the same type that itself stands as a new infection, whether the two forms stand in one enrolment or in two enrolments of the patient.
Only completed forms of enrolments that were not cancelled are compared, and an infection whose form carries no date is left out of the comparison.
The later form is the one the message names; when two infections of one type carry the same date, the message names the one no microbiological test confirmed, or, where both are confirmed or both are unconfirmed, the one entered later.
A form the message names opens no new interval: the next infection of the type is measured against the same previous infection.

In most cases the later form records a continuation of the first infection or a further infectious agent isolated during it, or one of the two infection dates was entered incorrectly.

Please check both forms.
If the later form does not record a new infection, delete it (see [Deleting an Event Form](#sec-solution-12)) and record any additional infectious agent in the first form instead.
If a date was entered incorrectly, correct it (see [Changing the Date of an Event in an Event Form](#sec-solution-7)).

### <a id="sec-problem-details-28"></a>The Infection Is Recorded as Device-Associated but the Enrolment Has No Days of That Device

A sepsis is recorded as associated with a central or peripheral venous catheter, and a pneumonia as associated with invasive or non-invasive ventilation, when the device has been in place for at least three consecutive days on the day of infection or the day before.
The surveillance end form of the enrolment counts the days on which each of these devices was in place during the stay, so an enrolment with a device-associated infection has at least one day of that device.
This message appears in the validation report when a sepsis or pneumonia form records a device association but the enrolment's completed surveillance end form counts zero days of that device, or none at all.

Either the device association on the infection form is wrong, or the device days on the surveillance end form are.

Please check both forms (see [Opening an Event Form](#sec-solution-15)), reopen the one that is wrong for editing (see [Incompleting a Completed Event Form to Make Changes](#sec-solution-9)) and correct it: the device association on the sepsis or pneumonia form, or the device days on the surveillance end form.

### <a id="sec-problem-details-29"></a>A Cumulative Day Count Exceeds the Number of Patient Days

Every cumulative count on the surveillance end form counts days of the stay: the days with a central or a peripheral venous catheter, with invasive or non-invasive ventilation, with antibiotics, with human milk, with kangaroo care and with probiotics.
None of them can therefore exceed the number of patient days.
The days of invasive and non-invasive ventilation are bounded together as well: a day of ventilation counts as either invasive or non-invasive, so their sum cannot exceed the patient days either.
The platform checks these bounds when the form is completed, but a form completed before the checks existed, or a value changed afterwards, can still violate them.
This message appears in the validation report when one of the counts exceeds the patient days; there is one message per count.

Please open the surveillance end form (see [Opening an Event Form](#sec-solution-15)), reopen it for editing if it is completed (see [Incompleting a Completed Event Form to Make Changes](#sec-solution-9)) and correct the count.
If the number of patient days is wrong instead, update it (see [Updating Calculated Values in Event Forms](#sec-solution-11)) and check the other counts against the corrected value.

### <a id="sec-problem-details-30"></a>The Antibiotic Substance Entries Are Inconsistent

The surveillance end form records, for each systemic antibiotic substance the infant received, the substance and the number of days on which it was given, in up to nine substance entries.
An entry holds a substance together with its days.
A substance day is an antibiotic day and an antibiotic day is a patient day, so the days of one substance can exceed neither the total antibiotic days nor the patient days.
The protocol counts a substance's days cumulatively: one entry holds the days of all the treatment courses in which the infant received the substance.

Five messages report a violation of these rules:

1. a substance recorded without its days, or days recorded without a substance;
2. a substance whose days exceed the total antibiotic days or the patient days, which includes a substance recorded on a form whose total antibiotic days are zero;
3. the same substance recorded in two entries;
4. a substance whose entries together record more days than the total antibiotic days; and
5. a substance whose entries together record more days than the patient days.

The form shows the first entry once antibiotic days are entered and each further entry once the previous one holds a substance.
It asks for the substance of the first entry and for the days of every entry whose substance is chosen, and it insists on what it asks for only when the form is completed.
It does not ask for the substance of entries 2 to 9 when their days are entered, so days without a substance can be recorded on any form, and a substance without its days on a form that is not completed yet or that was written by a tool that does not apply these checks.
What messages 2 to 5 report is not checked when the data is entered.

A substance recorded in two entries is most often one entry for each treatment course.
The analyses add up a substance's entries, so such entries do not distort the results, and the message is a warning, although the protocol asks for one entry.
If the same course was entered twice, however, its days are counted twice.
The message therefore says what the entries' days suggest: entries with different days are most likely one for each course, and entries with the same days may be one course entered twice.
Entries that together record more days than the total antibiotic days or the patient days cannot all be separate courses, so their message is no warning: either a course was entered twice, an entry records too many days, or the days they are judged against are too few. Where the days they are judged against are the patient days, the stored number can be too low even though every date on the form is right, and another message reports such a number.

Please open the surveillance end form (see [Opening an Event Form](#sec-solution-15)), reopen it for editing if it is completed (see [Incompleting a Completed Event Form to Make Changes](#sec-solution-9)) and complete, correct or clear the entries concerned.
When a substance appears in two entries for separate courses, enter the days of all its courses in the entry with the lower number and remove the other entry.
When the same course was entered twice, remove the entry with the higher number.
When the total antibiotic days are too few, correct them. When the record also carries the message on the stored patient days, correct the patient days first (see [The Number of Patient Days Does Not Match the Calculated Value](#sec-problem-details-10)).

Remove an entry with care.
The form hides an entry while the entry before it holds no substance, and Tracker Capture blanks out the values of an entry it hides.
It says so for each of the entry's two fields in a message, in English whatever the language of the interface, which names the field and says it was blanked out and hidden by your last action.
Clearing an entry that other entries follow therefore blanks out the entry after it, and with a later change the one after that.
To remove an entry that other entries follow, choose in it the substance of the last entry that holds one, without clearing it first, and enter that entry's days; then clear the substance and the days of that last entry.
To remove the last entry that holds a substance, clear its substance and its days.

### <a id="sec-problem-details-31"></a>The Secondary Bloodstream Infection Item Disagrees With the Infectious Agents Recorded

On the pneumonia, necrotizing enterocolitis, and surgical site infection forms, the secondary bloodstream infection item says whether the patient developed a bloodstream infection secondary to that infection: 'Yes', 'No', or 'No follow-up' when the department does not follow its patients for secondary bloodstream infections.
When the item is 'Yes', at least one infectious agent isolated from the blood is recorded in the fields 'Organism 1' to 'Organism 3' of the form's section 'Secondary bloodstream infection (BSI)'; under any other answer none is recorded there.
This message appears in the validation report when the item is 'Yes' and no infectious agent is recorded, or when the item is 'No', 'No follow-up', or unanswered and infectious agents are recorded anyway on a pneumonia or necrotizing enterocolitis form.

The second case arises on a record written by a tool or an older client that did not apply today's checks: as soon as the item is no longer 'Yes', the form clears the infectious agents of the secondary bloodstream infection, but on a completed form they stay visible until it is reopened for editing.

Please open the form (see [Opening an Event Form](#sec-solution-15)) and note the infectious agents that it shows, with their names and resistances, since the platform can delete them once the form is open for editing.
Then reopen the form if it is completed (see [Incompleting a Completed Event Form to Make Changes](#sec-solution-9)), and set the item before you change anything else, leave the form, or reload the page: either to 'Yes', and record the infectious agents of the secondary bloodstream infection, or to the correct answer. With any answer but 'Yes', the form hides and clears the fields for those infectious agents by itself.

### <a id="sec-problem-details-32"></a>Fewer Than Two Infants Recorded for a Multiple Birth

The patient record says whether the infant is part of a multiple birth and, when it is, how many infants were delivered from that pregnancy, the infant included.
A multiple birth has at least two infants, so the number is 2 or more.
This message appears in the validation report when the record marks a multiple birth but the number of infants at birth is below 2.
The platform asks for the number as soon as the multiple birth is marked and warns at seven or more, but it accepts a 1.

Either the infant is not part of a multiple birth, or the number of infants was entered incorrectly.

Please open the patient record's dashboard (see [Opening the Tracked Entity Instance Dashboard of a Patient Record](#sec-solution-1)) and edit its profile (see [Changing the Data in a Patient Record's Profile](#sec-solution-17)): clear the multiple birth mark if the infant is a singleton, or correct the number of infants at birth otherwise.

### <a id="sec-problem-details-33"></a>The Patient Record Holds Neither a Birth Weight Nor a Gestational Age

Eligibility for the Core Module depends on a birth weight below 1500 grams or a gestational age below 32 weeks, and the analyses group the patients by both.
The registration form therefore requires one of the two whenever the other is empty, in every department, and refuses a record without either; a record reaches the platform without both only around that form, such as through an import or from before the requirement existed.
This message appears in the validation report when a patient record holds neither a birth weight nor a gestational age.

Please open the patient record's dashboard (see [Opening the Tracked Entity Instance Dashboard of a Patient Record](#sec-solution-1)) and edit its profile (see [Changing the Data in a Patient Record's Profile](#sec-solution-17)): enter the birth weight, the gestational age, or both.
If your department includes only infants who meet these criteria and neither value is known, the infant cannot be shown to be eligible and the record does not belong in the Core Module: please delete it (see [Deleting a Patient Record](#sec-solution-2)).

### <a id="sec-problem-details-34"></a>The Gestational Age Is Recorded in a Format the Registration Form Does Not Accept

The patient record holds the gestational age at birth as completed weeks and days, in the format the registration form gives as its example: two digits for the completed weeks, from 20 to 49, a plus sign, and one digit for the additional days, from 0 to 6, as in 25+4 for 25 weeks and 4 days.
The platform calculates the total gestation days, on which eligibility for the Core Module and the analyses by gestational age rest, from a gestational age in this format only.
The registration form therefore refuses any other format; a gestational age in another format reaches the platform only around that form, such as through an import or from before the check existed.
This message appears in the validation report when a patient record holds a gestational age in another format, for example with a space in it, without the plus sign, with a single digit for the weeks, or with more than six days.

Please open the patient record's dashboard (see [Opening the Tracked Entity Instance Dashboard of a Patient Record](#sec-solution-1)) and edit its profile (see [Changing the Data in a Patient Record's Profile](#sec-solution-17)): enter the gestational age in the format described above; the platform then calculates the total gestation days from it.

### <a id="sec-problem-details-35"></a>A Sepsis Form Without an Infectious Agent Does Not Meet the Definition of Clinical Sepsis

A sepsis form that records no infectious agent cannot describe a laboratory-confirmed bloodstream infection, so it has to describe a clinical sepsis.
The NeoIPC Surveillance Protocol defines clinical sepsis by three criteria, all of which must be met: no positive blood or cerebrospinal fluid culture, systemic antibiotic therapy for five or more days initiated, and at least two clinical or laboratory features of generalized infection, where the laboratory findings count as one feature together, however many of them are present.
When a sepsis form is completed, the platform checks it against this definition and refuses to complete it if the definition is not met; it also refuses a form that records neither the absence of a positive culture nor an infectious agent, because the first infectious agent is then compulsory.
A completed form that does not meet the definition has therefore reached the platform around these checks, for example through an import, completed before the checks existed, or changed after it was completed.
This message appears in the validation report when a completed sepsis form records no infectious agent and does not meet all three criteria of clinical sepsis; the message gives the number of features of generalized infection the form records.

Please open the form (see [Opening an Event Form](#sec-solution-15)), reopen it for editing (see [Incompleting a Completed Event Form to Make Changes](#sec-solution-9)), check its entries against the definitions, and complete it again (see [Completing an Event Form](#sec-solution-8)), which makes the platform check them again.
If a blood culture was positive, please clear 'No positive blood culture' and record the infectious agent it grew instead; the form hides the infectious-agent fields while that item is ticked.
If the infection meets no definition of sepsis, it cannot be recorded; please delete the form in that case (see [Deleting an Event Form](#sec-solution-12)).

### <a id="sec-problem-details-36"></a>A Necrotizing Enterocolitis Form Meets Neither Definition

The NeoIPC Surveillance Protocol defines necrotizing enterocolitis in two ways: symptom-based, by at least one radiological sign together with at least one clinical sign, or surgical, by at least one surgical or pathological finding.
When a necrotizing enterocolitis form is completed, the platform checks it against these definitions and refuses to complete it if it meets neither.
A completed form that meets neither has therefore reached the platform around this check, for example through an import, completed before the check existed, or changed after it was completed.
This message appears in the validation report when a completed necrotizing enterocolitis form records neither a radiological and a clinical sign nor a surgical or pathological finding; the message gives the number of each the form records.

Please open the form (see [Opening an Event Form](#sec-solution-15)), reopen it for editing (see [Incompleting a Completed Event Form to Make Changes](#sec-solution-9)), check its findings against the definitions, and complete it again (see [Completing an Event Form](#sec-solution-8)), which makes the platform check them again.
If the infection meets neither definition, it cannot be recorded as necrotizing enterocolitis; please delete the form in that case (see [Deleting an Event Form](#sec-solution-12)).

### <a id="sec-problem-details-37"></a>A Surgical Site Infection Form Does Not Meet the Definition of the Type It Records

The surgical site infection form records the type of the infection (superficial incisional, deep incisional, or organ/space), and the NeoIPC Surveillance Protocol defines each type by criteria of its own, all of which have to be met; among them is a list of findings of which the form has to record at least one.
When the form is completed, the platform checks its findings against that list for the type it records and refuses to complete it if the form records none of them.
A completed form that records none of them has therefore reached the platform around this check, for example through an import, completed before the check existed, or changed after it was completed.
This message appears in the validation report when the findings on a completed surgical site infection form do not meet the definition of the type of infection the form records.

Please open the form (see [Opening an Event Form](#sec-solution-15)), reopen it for editing (see [Incompleting a Completed Event Form to Make Changes](#sec-solution-9)), check the type of infection and the findings against the definitions, and complete it again (see [Completing an Event Form](#sec-solution-8)), which makes the platform check them again.
If the findings meet the definition of another type, please correct the type.
If they meet none of the three, the infection cannot be recorded as a surgical site infection; please delete the form in that case (see [Deleting an Event Form](#sec-solution-12)).

### <a id="sec-problem-details-38"></a>The Codes of a Surgical Procedure Leave a Question Open

NeoIPC Surveillance groups a surgical procedure by the codes of the International Classification of Health Interventions (ICHI) recorded on its surgical procedure form: the code of the operation done and, where they apply, the codes of the approach taken and of any further procedures performed.
The four messages below report codes whose relation to what was done the report cannot settle from the record.
All four are warnings: the patient record stays in the analyses, and the message asks the team to look at the form.

One message reports a procedure recorded with wound class I although one of its own codes names an operation that opens a tract.
The NeoIPC Surveillance Protocol rules an operation that opens a tract out of class I, and the full wound criteria decide whether it is class II, III, or IV, so either the wound class was recorded too low or the codes do not describe the operation that was done.

One message reports a procedure whose codes place it among the operations by the approach alone: the codes name a laparoscopy, a thoracotomy, or a craniotomy, and none names the operation done through it, so the operation itself may have been left out of the codes.

One message reports a code NeoIPC cannot group from the codes on the form: no procedure group places it, NeoIPC has asked the partners what the code means, or its group depends on the procedure's other codes or on what was done.
What is open is NeoIPC's grouping of the code, not the code's ICHI classification; where the other codes of the procedure could settle it they have not, and for one of these codes only the team can say what was done.

One message reports one of the two codes of a percutaneous abdominal drainage among the codes of a surgical procedure.
Neither code names a surgical procedure: an open drainage coded percutaneous belongs among the abdominal procedures and should carry their codes, while a drainage truly done through the skin is no procedure and should not stand on a surgical procedure form.
The message asks what the form describes beside the code.

Please open the surgical procedure form (see [Opening an Event Form](#sec-solution-15)), reopen it for editing if it is complete (see [Incompleting a Completed Event Form to Make Changes](#sec-solution-9)) and check the wound class and the codes against the operation that was done.
Correct a recording error where you find one; where the record is correct after all, tell the NeoIPC Surveillance support team what was done.
If you reopened the form, complete it again after the correction (see [Completing an Event Form](#sec-solution-8)).
If the form does not describe a surgical procedure at all, delete it (see [Deleting an Event Form](#sec-solution-12)).
Where you cannot find the correct code, please contact us and we will be happy to help.

### <a id="sec-problem-details-39"></a>The Patient Record Lacks the Birth Weight

The reports group the patients by birth weight: a patient with no recorded birth weight falls outside every birth-weight range and is missing from the reports of those ranges, while the overall report and the reports of the gestational-age groups keep the patient.
The registration form of a site outside the NeoDeco trial requires a birth weight only where the gestational age is missing, so a record that holds a gestational age and no birth weight is accepted by the form there; at a trial site the birth weight is required, and a record that lacks one reached the dataset around the form. Either way, this message asks whether the birth weight is known after all.

Please open the patient record's dashboard (see [Opening the Tracked Entity Instance Dashboard of a Patient Record](#sec-solution-1)) and edit its profile (see [Changing the Data in a Patient Record's Profile](#sec-solution-17)): enter the infant's weight immediately after birth, for instance from the birth register or the delivery or transfer records; where that weight is unknown, the NeoIPC Surveillance Protocol lets the treating physician estimate the birth weight, and the estimate is what the record should hold.
The finding is a warning, and the patient stays in the surveillance whether the birth weight can be recorded or not; a record that holds neither a birth weight nor a gestational age is reported by a different message.

### <a id="sec-problem-details-40"></a>A Record Stands Under a Department Other Than Its Stay's

The NeoIPC Surveillance counts an infection, and its days, for the department of its stay wherever the record was recorded. Two messages report a record whose own department differs from its stay's. Both are warnings: nothing is removed from the analyses, the figures already stand under the department of the stay, and the message asks the team to look at where the record sits.
One message reports an event recorded under a department other than the one its stay stands under. Either the event was recorded under the wrong department or the enrolment itself stands under the wrong one, and where the care actually happened tells the team which side is out of place.
The other message reports a patient record standing under a department none of the patient's stays stands under. Where a patient moved between departments, a record standing under the department of any one of the patient's stays is left alone; what is reported is a record that no stay of the patient can explain, and the team can look at where the patient's care stood to decide which department the record belongs under.

Please check each record against the stay it belongs to, and tell the NeoIPC Surveillance support team which department is the right one, so the record can be placed under it.

### <a id="sec-problem-details-41"></a>The Record Cannot Say Which Operation Opened the Infected Site

NeoIPC Surveillance attributes each surgical site infection by date to the most recent surgical procedure of the patient's record whose follow-up window holds the infection's date, the procedure's own date being the first day of that window: the window is 30 days, or 90 days after a procedure that recorded an implant, and the longer window reaches an infection the form records as deep incisional or as organ/space, and an infection whose type the form does not record.
A procedure recorded as a revision closes the windows of the procedures before it, its own date included in every window it closes, and opens a window of its own if a procedure group places it; one that no procedure group places closes the earlier windows and opens none; a form that is no surgical procedure, and any procedure dated on the patient's death date, closes nothing.
The surgical site infection form names no procedure, so the attribution rests on the dates alone.
The three messages below, those of rules 70, 71, and 72, report infections the dates alone cannot place on one operation with confidence.
All three are warnings: no record is removed and the figures stand as they are calculated, and each message asks the team to look at the surgical procedure forms of the record.

Rule 70 reports a surgical site infection that another surgical procedure's follow-up window holds beside the window of the procedure the infection is attributed to.
The rate counts the infection only under the most recent procedure whose window holds it; what the message reports is that the record cannot tell which of the operations opened the infected site, which the definition of an organ/space surgical site infection needs to know.

Rule 71 reports a surgical site infection that two or more surgical procedures of the most recent date hold in their windows together.
The rate counts the infection once, in the row of the procedures' group where they share a group and otherwise in the overall row alone; the message names one of the procedures that share the infection in the record, and which of them opened the infected site the record cannot tell.

Rule 72 reports a surgical site infection that a surgical procedure form's window holds although no surgical procedure the report counts takes it: no procedure group places the operation the form describes; a recorded revision closed the window of the operation the form describes before the infection's date; a procedure that no procedure group places, dated on or after the most recent procedure whose window holds the infection, has voided the attribution; the form describes no surgical procedure at all; or the operation took place on the patient's death date, which takes only the infection recorded as present at that surgery.
Because no counted procedure holds the infection against itself, it leaves the surgical site infection rate alone while every other count that holds surgical site infections keeps it.

Please open the surgical procedure form the message names (see [Opening an Event Form](#sec-solution-15)), reopen it for editing if it is complete (see [Incompleting a Completed Event Form to Make Changes](#sec-solution-9)), and check its date and its codes against the operation that was done, and look at the patient's other recent surgical procedure forms beside it. Where the operation the message names carries the patient's death date, check in the surgical site infection form whether the infection was recorded as present at that surgery.
Correct a recording error where you find one; where the forms are right as recorded, the finding stands as a warning about what the record cannot tell, and you may tell the NeoIPC Surveillance support team what was done.
If you reopened a form, complete it again after the correction (see [Completing an Event Form](#sec-solution-8)).
If a form does not describe a surgical procedure at all, delete it (see [Deleting an Event Form](#sec-solution-12)).
Where you cannot find the correct code, please contact us and we will be happy to help.

### <a id="sec-problem-details-42"></a>A Day Count Is Missing From the Surveillance End Form

The surveillance end form records the number of days with a central or a peripheral venous catheter, with invasive or non-invasive ventilation, with antibiotics, with human milk, with kangaroo care, and with probiotics.
The form asks for all eight counts when it is completed, so a count can be missing only from a form that another tool wrote or that was completed before the form asked for it.
This message appears in the validation report when a completed form leaves a count blank; there is one message per count.

A blank does not mean zero: it does not say whether there were no such days or whether they were not recorded.
The rate the count enters, such as the CVC days per 100 patient days, is therefore incomplete or cannot be reported.

Please open the surveillance end form (see [Opening an Event Form](#sec-solution-15)) and look for every compulsory answer that it leaves blank, since a reopened form can only be completed with all of them.
Look the answers up, for instance in the patient progress chart or the medical record.
If one of them can no longer be established, leave the form as it is: an open surveillance end form takes the patient out of the analyses.

If the antibiotic days are missing, note the antibiotic substances and their days that the form shows before you reopen it, since the platform can delete them while this count is blank.
If there were antibiotic days, the form also requires the substances, whose days must add up to at least this count.

Then reopen the form for editing (see [Incompleting a Completed Event Form to Make Changes](#sec-solution-9)) and enter the missing answers, the antibiotic days first, with 0 for a count if there were no such days.
If the antibiotic days were missing, check the substances and enter again what is missing.
Complete the form again (see [Completing an Event Form](#sec-solution-8)), and the enrolment as well if you had to reopen it (see [Completing an Enrolment](#sec-solution-4)).

The finding is a warning: the patient and the other counts stay in the analyses.

### <a id="sec-problem-details-43"></a>A Compulsory Answer Is Missing From a Completed Form

The forms ask for certain answers before they can be completed, so such an answer can be missing only from a form that another tool wrote or that was completed before the form asked for it.
This message appears in the validation report when a completed form leaves blank a compulsory answer that the analyses use; there is one message per answer.

A blank does not mean "No": it does not say what the answer would have been.
Depending on the field, the analyses leave the infection or the surgical procedure out of some of the figures, or count it as if the answer were "No".
Without the admission type, they take the stay to begin on the day of birth, so that a hospital-acquired infection can be left out as an early one.
Without the reason for the end of surveillance, a death remains unknown, and a surgical procedure on the day of death stays in the surgical site infection rate.

Please open the form (see [Opening an Event Form](#sec-solution-15)) and look for every compulsory answer that it leaves blank, since a reopened form can only be completed with all of them.
Look the answers up, for instance in the medical record or the operation note.
If one of them can no longer be established, leave the form as it is: a form that remains open after the end of surveillance takes the patient out of the analyses.

If the missing answer is 'Secondary bloodstream infection', 'Culture/non-culture based microbiologic testing' of a pneumonia, or 'Infection involves...' of a surgical site infection, have the infectious agents with their resistances and sources at hand before you reopen the form.
The platform can delete the recorded ones while the answer is blank, and the form does not always show them beforehand.
The answer can also ask for more: 'Yes' requires at least one infectious agent, and the type of a surgical site infection requires findings that meet its definition.

If the admission type is missing, note the day of life that the admission form shows before you reopen it, since the platform sets it to 1 for as long as the type is blank.

Then reopen the form for editing (see [Incompleting a Completed Event Form to Make Changes](#sec-solution-9)) and enter the missing answers first.
When you enter the admission type of an infant transferred or readmitted the day after birth or later, enter the day of life at admission as well.
On the form of a surgical site infection, start with 'Infection involves...' if it is missing, and give the answer to 'Organism(s) identified from...' again if the platform has deleted it, since the form offers the infectious agents of the infection only with this answer.
Where infectious agents were recorded, check them and enter again what is missing.
Complete the form again (see [Completing an Event Form](#sec-solution-8)).
If you entered an admission type, check whether the day of life values on the enrolment's other forms need to be updated (see [Updating Calculated Values in Event Forms](#sec-solution-11)).
Finally, complete the enrolment as well if you had to reopen it (see [Completing an Enrolment](#sec-solution-4)).

The finding is a warning: it does not take the patient out of the analyses.
There is one exception: if the admission form states neither the admission type nor the day of life, the analyses leave out the whole stay, with its infections and patient days, until the form is complete.

## Correcting a Record

The explanations name the steps a correction needs; the sections below explain each step once.

### <a id="sec-solution-1"></a>Opening the Tracked Entity Instance Dashboard of a Patient Record

To work with a patient record or an enrolment, you need to open the associated [Tracked Entity Instance (TEI) Dashboard](https://docs.dhis2.org/en/use/user-guides/dhis-core-version-240/tracking-individual-level-data/tracker-capture.html#about_tracked_entity_instance_dashboard) in DHIS2.

Normally you do this from the [list of enrolled patients](https://docs.dhis2.org/en/use/user-guides/dhis-core-version-240/tracking-individual-level-data/tracker-capture.html#simple_tracked_entity_instance_search) by clicking on the relevant entry.

Unfortunately, this does not work for patient records without enrolment.
If you do have the NeoIPC Patient ID or other data that you can use in a search, you can use the [Tracker Capture search function](https://docs.dhis2.org/en/use/user-guides/dhis-core-version-240/tracking-individual-level-data/tracker-capture.html#advanced_tracked_entity_instance_search) to find and open the patient record.

> **Tip:**
>
> For the records included in this report, the easiest way to open the dashboard is to click on the link we have provided under the corresponding NeoIPC Patient ID.

### <a id="sec-solution-16"></a>Listing the Patients With an Active Enrolment

Tracker Capture can list every patient record of a department that has an active enrolment.
This is the quickest way to find the records the messages about open enrolments refer to, and to see whether any other enrolment is still open that should have been ended.

Open the Tracker Capture app, select your department in the organisation unit tree on the left and the 'NeoIPC Core Module' program at the top, and click 'Lists'.
In the toolbar above the list, click the circle button next to the list type; its tooltip reads 'Only those with active enrollment' (see [The filter for patients with an active enrolment in the list toolbar of Tracker Capture](#fig-active-enrolment-filter)).
The list then shows only the patient records with an active enrolment, and clicking on an entry opens its Tracked Entity Instance Dashboard (see [Opening the Tracked Entity Instance Dashboard of a Patient Record](#sec-solution-1)).
For every record listed whose infant has left the department, end the surveillance and complete the enrolment (see [Completing an Enrolment](#sec-solution-4)).

<a id="fig-active-enrolment-filter"></a>
![The filter for patients with an active enrolment in the list toolbar of Tracker Capture](../reports/Validation-Report/img/fig-active-enrolment-filter.png)

### <a id="sec-solution-10"></a>Opening an Enrolment in the Tracked Entity Instance Dashboard

When you open the Tracked Entity Instance Dashboard (see [Opening the Tracked Entity Instance Dashboard of a Patient Record](#sec-solution-1)) of a patient record that contains an open enrolment, it opens automatically.
You can access other closed enrolments by clicking the 'History' link (see [The 'History' link in the Tracked Entity Instance Dashboard, which allows you to access the history of patient registrations.](#fig-open-enrolment-multiple)) in the top left corner of the Tracked Entity Instance Dashboard under Enrolment and then selecting the one you want to open from the history displayed by date.
If this link is missing, there are no other patient enrolments in the corresponding patient record.

If the Tracked Entity Instance Dashboard of the patient record you are opening does not contain any open patient enrolments, the history of patient enrolments will be displayed directly.

Please note that only one enrolment can be open for editing at any one time.
You will therefore need to close an open enrolment (at least temporarily) in order to reopen another one for editing (also see [Reopening a Closed Enrolment to Make Changes](#sec-solution-5)).

<a id="fig-open-enrolment-multiple"></a>
![The 'History' link in the Tracked Entity Instance Dashboard, which allows you to access the history of patient registrations.](../reports/Validation-Report/img/fig-open-enrolment-multiple.png)

### <a id="sec-solution-17"></a>Changing the Data in a Patient Record's Profile

The data that describes the patient rather than a single hospital stay, such as the sex, the birth weight or whether the infant is part of a multiple birth, is shown in the 'Profile' widget of the Tracked Entity Instance Dashboard (see [Opening the Tracked Entity Instance Dashboard of a Patient Record](#sec-solution-1)).

To change it, click 'Edit' in the heading of the 'Profile' widget, correct the fields concerned, for example 'Multiple birth' or 'Number of infants in birth', and click 'Save'.
'Cancel' leaves the profile as it was.

### <a id="sec-solution-2"></a>Deleting a Patient Record

To delete a patient record, first open the Tracked Entity Instance Dashboard as described in [Opening the Tracked Entity Instance Dashboard of a Patient Record](#sec-solution-1). Click on the red button at the top right of the dashboard, not on the one in the 'Enrollment' block, and then on the 'Delete NeoIPC Patient' button that appears, as shown in [Deleting a NeoIPC Patient record in DHIS2](#fig-delete-patient). If you then confirm the deletion in the dialogue that appears, the patient record will be deleted.

See also '[Delete a TEI](https://docs.dhis2.org/en/use/user-guides/dhis-core-version-240/tracking-individual-level-data/tracker-capture.html#delete_tracked_entity_instance)'.

<a id="fig-delete-patient"></a>
![Deleting a NeoIPC Patient record in DHIS2](../reports/Validation-Report/img/fig-delete-patient.png)

### <a id="sec-solution-3"></a>Adding an Enrolment to a Patient Record

To add an enrolment to a patient record, open the Tracked Entity Instance Dashboard (see [Opening the Tracked Entity Instance Dashboard of a Patient Record](#sec-solution-1)) and click on the 'Add new' link (see [Adding an Enrolment in DHIS2](#fig-add-enrolment)). In the form that opens, you can change the pre-filled values if necessary. Then, click on 'Enroll'.

<a id="fig-add-enrolment"></a>
![Adding an Enrolment in DHIS2](../reports/Validation-Report/img/fig-add-enrolment.png)

### <a id="sec-solution-4"></a>Completing an Enrolment

To complete an enrolment, open the Tracked Entity Instance Dashboard of the patient record (see [Opening the Tracked Entity Instance Dashboard of a Patient Record](#sec-solution-1)) and click on 'Complete'. See [Where to find the "Complete" button in the enrolment form](#fig-complete-enrolment).

<a id="fig-complete-enrolment"></a>
![Where to find the "Complete" button in the enrolment form](../reports/Validation-Report/img/fig-complete-enrolment.png)

### <a id="sec-solution-5"></a>Reopening a Closed Enrolment to Make Changes

If you want to change information in an enrolment that has already been completed and thus protected from changes, you must first reopen it for editing.

To do this, first open the relevant enrolment in the tracked entity dashboard (see [Opening an Enrolment in the Tracked Entity Instance Dashboard](#sec-solution-10)) and click on 'Reopen' (see [Reopening a closed enrolment to make changes](#fig-reopen-enrolment)). Then, usually, the corresponding event form must be opened for editing (see [Incompleting a Completed Event Form to Make Changes](#sec-solution-9)).

Since only one patient enrolment can be open for editing in DHIS2 at a time, another patient enrolment that is currently open for editing may have to be closed (at least temporarily) before another one can be opened for editing. To do this, first open the other patient enrolment in the tracked entity dashboard (see [Opening an Enrolment in the Tracked Entity Instance Dashboard](#sec-solution-10)), then close it (see [Completing an Enrolment](#sec-solution-4)) and then open the patient enrolment you want to edit.
This step is not necessary for patient records that only contain one patient enrolment, and you can open the relevant patient enrolment directly for editing.

> **Note:**
>
> The NeoIPC Surveillance platform permissions system includes specific permissions for reopening patient enrolments.
> If the 'Reopen' button is greyed out or attempts to reopen closed patient enrolments fail, it is likely that your user account does not have the required permissions.
> This is to protect enrolments that have already been fully entered and reviewed from inadvertent changes, but it can also make the process of correcting data more difficult.
> In principle, the person designated as your hospital's project manager in the NeoIPC Surveillance cooperation agreement will always have the necessary permissions and can instruct us to grant or revoke these permissions for other members of your team.

<a id="fig-reopen-enrolment"></a>
![Reopening a closed enrolment to make changes](../reports/Validation-Report/img/fig-reopen-enrolment.png)

### <a id="sec-solution-13"></a>Deleting an Enrolment

To delete a patient enrolment, first open the corresponding patient enrolment in the Tracked Entity Dashboard (see [Opening an Enrolment in the Tracked Entity Instance Dashboard](#sec-solution-10)), then click on ‘Delete’ (see [Deleting an Enrolment](#fig-delete-enrolment)) and confirm the deletion by clicking on 'Yes' in the dialogue that appears (see [Confirmation dialogue for deleting a patient registration](#fig-delete-enrolment-confirm)).

> **Note:**
>
> The NeoIPC Surveillance platform permissions system includes specific permissions for deleting patient enrolments.
> If the 'Delete' button is greyed out or attempts to delete patient enrolments fail, it is likely that your user account does not have the required permissions.
> This is to protect enrolments that have already been fully entered and reviewed from inadvertent deletion, but it can also make the process of data cleaning more difficult.
> In principle, the person designated as your hospital's project manager in the NeoIPC Surveillance cooperation agreement will always have the necessary permissions and can instruct us to grant or revoke these permissions for other members of your team.

<a id="fig-delete-enrolment"></a>
![Deleting an Enrolment](../reports/Validation-Report/img/fig-delete-enrolment.png)

<a id="fig-delete-enrolment-confirm"></a>
![Confirmation dialogue for deleting a patient registration](../reports/Validation-Report/img/fig-delete-enrolment-confirm.png)

### <a id="sec-solution-6"></a>Changing the Admission Date

Unfortunately, because the admission date is captured twice in the NeoIPC Surveillance platform and used for a variety of internal calculations, correcting it after the fact is sometimes a complex procedure.

First of all, you must ensure that you use the same admission date in both the enrolment and the admission form. See also [The Admission Date in the Admission Form Differs From the Admission Date in the Enrolment](#sec-problem-details-3).
This means that any subsequent changes may also have to be made in both forms.
Depending on whether you need to change the admission date in the patient enrolment, in the admission form, or in both, you may need to take additional steps to update the internal calculations.

In any case, you must first open the Tracked Entity Instance Dashboard of the relevant patient record (see [Opening the Tracked Entity Instance Dashboard of a Patient Record](#sec-solution-1)) and possibly also the corresponding patient enrolment (see [Opening an Enrolment in the Tracked Entity Instance Dashboard](#sec-solution-10)).

If the patient enrolment for which you need to change the admission date has already been closed, it must first be reopened. See [Reopening a Closed Enrolment to Make Changes](#sec-solution-5). 

#### <a id="sec-solution-6-1"></a>Changing the Admission Date in the Admission Form

To change the admission date in the admission form, you may have to reopen the admission form (see [Incompleting a Completed Event Form to Make Changes](#sec-solution-9)).
After you have changed the admission date in the admission form (see [Changing the Date of an Event in an Event Form](#sec-solution-7)) and completed the form (see [Completing an Event Form](#sec-solution-8)), you may also have to change the admission date in the patient enrolment (see [Changing the Admission Date in the Enrolment](#sec-solution-6-2)).

#### <a id="sec-solution-6-2"></a>Changing the Admission Date in the Enrolment

To change the admission date in the enrolment, select the ‘Admission date’ field, enter the correct admission date using the dialogue that appears or the keyboard and confirm the change in the warning dialogue that appears (see [If you subsequently change an admission date in the patient registration, a warning dialogue appears](#fig-warning-enrolment-admission-date)).
Afterwards, you must update the calculated values in all event forms that have already been entered (see [Updating Calculated Values in Event Forms](#sec-solution-11)) and possibly also correct the admission date in the admission form (see [Changing the Admission Date in the Admission Form](#sec-solution-6-1)).

> **Important:**
>
> ## Updating Calculated Values After Changing the Admission Date in Patient Enrolment
>
> The NeoIPC Surveillance Platform supports efficient data entry by automatically calculating some values when creating and editing forms.
> Most of these calculated values are based on the admission date entered in the enrolment.
> Unfortunately, DHIS2 does not have a function to perform these calculations even if the corresponding forms are not open.
> For this reason, you must open all event forms that have already been created and update the calculated values after changing the admission date in the enrolment (see [Updating Calculated Values in Event Forms](#sec-solution-11)).

### <a id="sec-solution-7"></a>Changing the Date of an Event in an Event Form

First, you must open the event whose date you want to change in the Tracked Entity Instance Dashboard (see [Opening an Event Form](#sec-solution-15)).
To change the date of an event, it must be open for editing.
If the event is grey in the timeline and has the status 'Completed', it must first be reopened for editing (see [Incompleting a Completed Event Form to Make Changes](#sec-solution-9)).
Once the event is open for editing (indicated by the yellow colour and the status 'Open' in the timeline), select the date field (see [The field for the date of an event in the Tracked Entity Instance Dashboard](#fig-change-event-date); depending on the form it may be called 'Admission date', 'Infection date', 'Procedure date' or 'Surveillance end date') and enter the correct date using the dialogue that appears or the keyboard.

<a id="fig-change-event-date"></a>
![The field for the date of an event in the Tracked Entity Instance Dashboard](../reports/Validation-Report/img/fig-change-event-date.png)

### <a id="sec-solution-15"></a>Opening an Event Form

To open an event form you must first open the relevant enrolment in the Tracked Entity Dashboard (see [Opening an Enrolment in the Tracked Entity Instance Dashboard](#sec-solution-10)) and then select the event in the event timeline.
If an enrolment's event timeline contains a large number of events, it may include a Next and/or Previous button (see [The Next and Previous buttons in the event timeline of the Tracked Entity Instance Dashboard](#fig-event-timeline-full)) which allows you to navigate to the next or previous page of the timeline view to view more events.

<a id="fig-event-timeline-full"></a>
![The Next and Previous buttons in the event timeline of the Tracked Entity Instance Dashboard](../reports/Validation-Report/img/fig-event-timeline-full.png)

### <a id="sec-solution-14"></a>Adding an Event Form

To add an event form, you must first open the corresponding enrolment in the Tracked Entity Dashboard (see [Opening an Enrolment in the Tracked Entity Instance Dashboard](#sec-solution-10)).
If the enrolment has already been completed, you must reopen it before you can add a form (see [Reopening a Closed Enrolment to Make Changes](#sec-solution-5)), and complete it again afterwards (see [Completing an Enrolment](#sec-solution-4)).
Then click the '+' button on the right side of the event timeline (see [The button with the '+' symbol on the right-hand side of the event timeline of the Tracked Entity Instance Dashboard](#fig-add-event)).

<a id="fig-add-event"></a>
![The button with the '+' symbol on the right-hand side of the event timeline of the Tracked Entity Instance Dashboard](../reports/Validation-Report/img/fig-add-event.png)

> **Note:**
>
> Since an enrolment can only contain one admission and one surveillance end event, these two events can only be added if the enrolment in question does not already contain an event of this category.

### <a id="sec-solution-8"></a>Completing an Event Form

First, you have to open the event you want to complete in the Tracked Entity Instance Dashboard (see [Opening an Event Form](#sec-solution-15)).
Then click on the 'Complete' button, which is usually located at the bottom left of the event form (see [The 'Complete' button in an event form of the Tracked Entity Instance Dashboard](#fig-complete-event)).

<a id="fig-complete-event"></a>
![The 'Complete' button in an event form of the Tracked Entity Instance Dashboard](../reports/Validation-Report/img/fig-complete-event.png)

> **Caution:**
>
> ## Event form validity check
>
> When you attempt to complete an event form, a validity check is performed to ensure that the data is complete and that no invalid entries have been made.
> For infection forms, the NeoIPC Surveillance Definitions are also checked.
> If information is missing or invalid, the form cannot be completed until this has been corrected.
>
> The validation process sometimes performs very complex checks which may contain errors. If you feel that the validation process is preventing you from saving forms with valid information, please contact us so that we can review it.

### <a id="sec-solution-9"></a>Incompleting a Completed Event Form to Make Changes

If you want to change information in an event form that has already been completed and is protected from changes, you must first incomplete it.
If the enrolment has already been completed, it must also be reopened for editing before the event form can be incompleted (see [Reopening a Closed Enrolment to Make Changes](#sec-solution-5)).

Before you do so, look for compulsory answers that the form leaves blank, and make sure that you can give all of them: a reopened form can only be completed with every compulsory answer, and a form that remains open after the end of surveillance takes the patient out of the analyses.
While such an answer is blank, the platform can also delete or change other values as soon as the form is open for editing.
In that case, note the values that the form shows before you reopen it, enter the missing answers before you change anything else, leave the form, or reload the page, and check the values afterwards.

To incomplete it, open the relevant event form (see [Opening an Event Form](#sec-solution-15)) in the tracked entity dashboard and then click the 'Incomplete' button, which is usually located at the bottom left of the event form (see [The 'Incomplete' button in an event form of the Tracked Entity Instance Dashboard](#fig-incomplete-event)).

> **Note:**
>
> The NeoIPC Surveillance platform permissions system includes specific permissions for incompleting event forms.
> If the 'Incomplete' button is greyed out or if an attempt to incomplete completed event forms fails, either the patient enrolment is already closed or it is because your user account does not have the required permission.
> This is to protect information that have already been fully entered and reviewed from inadvertent changes, but it can also make the process of correcting data more difficult.
> In principle, the person designated as your hospital's project manager in the NeoIPC Surveillance cooperation agreement will always have the necessary permissions and can instruct us to grant or revoke these permissions for other members of your team.

<a id="fig-incomplete-event"></a>
![The 'Incomplete' button in an event form of the Tracked Entity Instance Dashboard](../reports/Validation-Report/img/fig-incomplete-event.png)

### <a id="sec-solution-12"></a>Deleting an Event Form

To delete an event form, open it in the Tracked Entity Dashboard (see [Opening an Event Form](#sec-solution-15)) and then click on the 'Delete' button, which is usually located at the bottom right of the event form (see [The "Delete" button in an event form of the Tracked Entity Instance Dashboard](#fig-delete-event)).

> **Note:**
>
> The NeoIPC Surveillance platform permissions system includes specific permissions for deleting event forms.
> If the 'Delete' button is greyed out or if an attempt to delete event forms fails, either the patient enrolment is already completed, or it is because your user account does not have the required permission.
> This is to protect information that have already been fully entered and reviewed from inadvertent deletion, but it can also make the process of data cleanup more difficult.
> In principle, the person designated as your hospital's project manager in the NeoIPC Surveillance cooperation agreement will always have the necessary permissions and can instruct us to grant or revoke these permissions for other members of your team.

<a id="fig-delete-event"></a>
![The "Delete" button in an event form of the Tracked Entity Instance Dashboard](../reports/Validation-Report/img/fig-delete-event.png)

### <a id="sec-solution-11"></a>Updating Calculated Values in Event Forms

Sometimes changes to form fields (especially the admission date in the enrolment) mean that other automatically calculated fields need to be updated.
If the affected forms are completed and therefore protected from changes, the calculated fields will not be updated automatically and the update must be initiated manually.
To do this, reopen the relevant form for editing (see [Incompleting a Completed Event Form to Make Changes](#sec-solution-9)) and trigger the recalculation by clicking your browser's refresh button (the F5 key or CTRL+R combination will also refresh the page and trigger the recalculation in most browsers). The updated values should then appear in the relevant data fields. If necessary, check and update the remaining data fields of the form and complete it (see [Completing an Event Form](#sec-solution-8)) and, if necessary, the enrolment (see [Completing an Enrolment](#sec-solution-4)).

### <a id="sec-solution-18"></a>Correcting the Day of Life at Admission

The day of life on the infection and procedure forms of an enrolment is calculated from the day of life at admission recorded on its admission form, so a wrong value there makes the day of life on those forms wrong too.
For an infant admitted from the delivery room or on the day of birth, the platform sets the day of life at admission to 1 itself, but only while the admission form is open for editing; a completed admission form, or one in a completed enrolment, keeps its stored value until it is reopened for editing.
The validation report already uses day of life 1 at admission for such an infant in its calculations, so the values it shows can differ from those on the forms until the forms are corrected.
If the admission form of such an infant records another day of life at admission, reopen it for editing (see [Incompleting a Completed Event Form to Make Changes](#sec-solution-9)); reopening it makes the platform set the value to 1 at once.
Check that the form now shows 1 and complete it again (see [Completing an Event Form](#sec-solution-8)).
Then, for each infection and procedure form of the enrolment, reopen it for editing if it is completed (see [Incompleting a Completed Event Form to Make Changes](#sec-solution-9)), refresh the page as described in [Updating Calculated Values in Event Forms](#sec-solution-11) so that the platform calculates the form's day of life again, and complete it again if it was completed (see [Completing an Event Form](#sec-solution-8)).
If you reopened the enrolment to edit its forms, complete it again as well (see [Completing an Enrolment](#sec-solution-4)).
For an infant transferred or readmitted after the day of birth, the day of life at admission is a value the team records on the admission form, not one the platform sets; if the recorded value is wrong, reopen the admission form for editing (see [Incompleting a Completed Event Form to Make Changes](#sec-solution-9)), correct the day of life, and complete it again (see [Completing an Event Form](#sec-solution-8)).
The infection and procedure forms of the enrolment then need the same treatment as above: reopen them if completed (see [Incompleting a Completed Event Form to Make Changes](#sec-solution-9)), refresh the page (see [Updating Calculated Values in Event Forms](#sec-solution-11)) so the platform calculates their day of life again, and complete them again if they were completed (see [Completing an Event Form](#sec-solution-8)), completing a reopened enrolment too (see [Completing an Enrolment](#sec-solution-4)).

<!-- Generated from the reports' sources by scripts/Build-ValidationRulesPage.ps1; do not edit by hand. -->
