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

Explanations, one for each problem that the rule can find:

- [The Number of Patient Days Does Not Match the Calculated Value](#sec-problem-details-10)
- [The Number of Patient Days Is Missing](#sec-problem-details-64)

### <a id="rule-19"></a>SSI outside the follow-up (19)

A surgical site infection did not occur during the follow-up period of a recorded surgical procedure.

This rule removes the flagged infection alone.

Explanation: [The Surgical Site Infection Did Not Occur During the Follow-Up Period of a Surgical Procedure](#sec-problem-details-11)

### <a id="rule-20"></a>Infectious agent name not recognized (20)

A manually entered infectious agent cannot be assigned to a catalogued one.

This rule removes the whole patient record, with its admissions and forms.

Explanations, one for each problem that the rule can find:

- [The Manually Entered Infectious Agent Cannot Be Assigned](#sec-problem-details-12)
- [The Name of an Infectious Agent Is Missing](#sec-problem-details-65)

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

Explanations, one for each problem that the rule can find:

- [An Antibiotic Substance Entry Has No Days](#sec-problem-details-30)
- [An Antibiotic Substance Entry Has No Substance](#sec-problem-details-58)

### <a id="rule-53"></a>Antibiotic entry with excess days (53)

An antibiotic substance’s days exceed the total antibiotic days or the patient days.

This rule removes the whole patient record, with its admissions and forms.

Explanations, one for each problem that the rule can find:

- [Antibiotic Substances Are Recorded Although the Antibiotic Days Are 0](#sec-problem-details-59)
- [An Antibiotic Substance Entry Has More Days Than the Antibiotic Days](#sec-problem-details-44)
- [An Antibiotic Substance Entry Has More Days Than the Patient Days](#sec-problem-details-45)

### <a id="rule-54"></a>Antibiotic substance entered twice (54)

The same antibiotic substance is recorded in two entries.

A rule that is only a warning removes nothing, and an exception list can keep a record.

Explanation: [The Same Antibiotic Substance Is Recorded in Two Entries](#sec-problem-details-46)

### <a id="rule-55"></a>Contradictory secondary bloodstream infection (55)

The secondary bloodstream infection item disagrees with the infectious agents recorded for the secondary bloodstream infection.

This rule removes the whole patient record, with its admissions and forms.

Explanations, one for each problem that the rule can find:

- [No Infectious Agent Is Recorded for the Secondary Bloodstream Infection](#sec-problem-details-31)
- [Infectious Agents Are Recorded for a Secondary Bloodstream Infection That the Form Does Not Confirm](#sec-problem-details-47)
- [An Answer Is Missing on Which the Infectious Agents Depend](#sec-problem-details-57)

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

Explanations, one for each problem that the rule can find:

- [Antibiotic Substances Are Recorded Although the Antibiotic Days Are 0](#sec-problem-details-59)
- [The Entries of an Antibiotic Substance Together Have More Days Than the Antibiotic Days](#sec-problem-details-60)

### <a id="rule-63"></a>Days of one antibiotic exceed patient days (63)

The entries of one antibiotic substance together record more days than the patient days.

This rule removes the whole patient record, with its admissions and forms.

Explanation: [The Entries of an Antibiotic Substance Together Have More Days Than the Patient Days](#sec-problem-details-61)

### <a id="rule-64"></a>Form under another department (64)

A form belongs to another department than the enrolment.

A rule that is only a warning removes nothing, and an exception list can keep a record.

Explanation: [A Form Belongs to Another Department Than the Enrolment](#sec-problem-details-40)

### <a id="rule-65"></a>Patient under another department (65)

A patient record belongs to a department in which the patient is not enrolled.

A rule that is only a warning removes nothing, and an exception list can keep a record.

Explanation: [The Patient Record Belongs to a Department in Which the Patient Is Not Enrolled](#sec-problem-details-51)

### <a id="rule-66"></a>Doubtful wound class I (66)

A surgical procedure is recorded with wound class I although its code stands for an operation that cannot have this wound class.

A rule that is only a warning removes nothing, and an exception list can keep a record.

Explanation: [The Wound Class Does Not Match the Operation](#sec-problem-details-38)

### <a id="rule-67"></a>Surgical approach without operation (67)

The codes of a surgical procedure only say how the site of the operation was reached.

A rule that is only a warning removes nothing, and an exception list can keep a record.

Explanation: [The Code of the Operation Itself Is Missing](#sec-problem-details-48)

### <a id="rule-68"></a>Procedure that cannot be grouped (68)

A code of a surgical procedure does not tell which kind of operation was done.

A rule that is only a warning removes nothing, and an exception list can keep a record.

Explanation: [A Code Does Not Tell Us Which Kind of Operation Was Done](#sec-problem-details-49)

### <a id="rule-69"></a>Percutaneous abdominal drainage as operation (69)

A percutaneous drainage of the abdomen is recorded as a surgical procedure.

A rule that is only a warning removes nothing, and an exception list can keep a record.

Explanation: [A Percutaneous Drainage Is Recorded as a Surgical Procedure](#sec-problem-details-50)

### <a id="rule-70"></a>SSI with two possible operations (70)

An earlier operation could also have caused a surgical site infection.

A rule that is only a warning removes nothing, and an exception list can keep a record.

Explanation: [An Earlier Operation Could Also Have Caused the Surgical Site Infection](#sec-problem-details-41)

### <a id="rule-71"></a>SSI after same-day operations (71)

Several operations on the same day could have caused a surgical site infection.

A rule that is only a warning removes nothing, and an exception list can keep a record.

Explanation: [Several Operations on the Same Day Could Have Caused the Surgical Site Infection](#sec-problem-details-52)

### <a id="rule-72"></a>SSI without an attributable operation (72)

A surgical site infection cannot be assigned to an operation although the date of a surgical procedure would fit.

A rule that is only a warning removes nothing, and an exception list can keep a record.

Explanation: [The Surgical Site Infection Cannot Be Assigned to an Operation](#sec-problem-details-53)

### <a id="rule-73"></a>Birth weight missing (73)

A patient record holds no birth weight although its gestational age is recorded.

A rule that is only a warning removes nothing, and an exception list can keep a record.

Explanation: [The Birth Weight Is Missing From the Patient Record](#sec-problem-details-39)

### <a id="rule-74"></a>Day count left blank (74)

A completed surveillance end form leaves a day count blank.

A rule that is only a warning removes nothing, and an exception list can keep a record.

Explanations, one for each problem that the rule can find:

- [A Number of Days Is Missing From the Surveillance End Form](#sec-problem-details-42)
- [The Antibiotic Days Are Missing From the Surveillance End Form](#sec-problem-details-54)

### <a id="rule-75"></a>Compulsory answer left blank (75)

A completed form leaves a compulsory answer blank that the analyses use.

A rule that is only a warning removes nothing, and an exception list can keep a record.

Explanations, one for each problem that the rule can find:

- [The Main Procedure Code Is Missing](#sec-problem-details-63)
- [A Compulsory Answer Is Missing From a Completed Form](#sec-problem-details-43)
- [The Admission Type Is Missing From the Admission Form](#sec-problem-details-55)
- [The Reason for the End of the Surveillance Is Missing](#sec-problem-details-56)
- [An Answer Is Missing on Which the Infectious Agents Depend](#sec-problem-details-57)
- [The Type of the Surgical Site Infection Is Missing](#sec-problem-details-62)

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

### <a id="sec-problem-details-64"></a>The Number of Patient Days Is Missing

Many of your rates are calculated from the patient days.
If this message appears in the validation report, the number of patient days is missing from the surveillance end form, and the patient is left out of your results.

Please let the platform calculate the patient days again (see [Updating Calculated Values in Event Forms](#sec-solution-11)).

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

### <a id="sec-problem-details-65"></a>The Name of an Infectious Agent Is Missing

If our list does not contain an infectious agent, the form records it as 'Not listed', together with its name.
If this message appears in the validation report, the name is missing, so we do not know which infectious agent was found.

Please open the form (see [Opening an Event Form](#sec-solution-15)), reopen it for editing if it is completed (see [Incompleting a Completed Event Form to Make Changes](#sec-solution-9)), and enter the name from the microbiological findings.
If our list contains the infectious agent after all, choose it there instead.
Then complete the form again (see [Completing an Event Form](#sec-solution-8)).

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

If at the same time the error message appears that the stored day of occurrence after admission does not match the calculated value, which is the majority of cases, you only need to perform the procedure described in [Updating Calculated Values in Event Forms](#sec-solution-11) once to update both values.

If the day of life at the time of admission recorded on the admission form is itself wrong, please correct it first (see [Correcting the Day of Life at Admission](#sec-solution-18)).

### <a id="sec-problem-details-18"></a>The Day of Occurrence After Admission Stored in the Form Does Not Match the Calculated Value

The value of the day of occurrence after admission, which appears on some forms, is automatically calculated from the date of the event and the admission date of the enrolment.

If this error message appears in the validation report, we have determined that the stored value for the day of occurrence after admission is incorrect, which in most cases is due to the admission date of the enrolment having been changed after the form in question was completed.

Please update the value of the day of occurrence after admission in the form (see [Updating Calculated Values in Event Forms](#sec-solution-11)).

If at the same time the error message appears that the stored day of life does not match the calculated value, which is the majority of cases, you only need to perform the procedure described in [Updating Calculated Values in Event Forms](#sec-solution-11) once to update both values.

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

When an infant dies, its surveillance ends on the day of death, and no other hospital stay can begin on or after that day.
If this message appears in the validation report, a surveillance end form of the patient gives death as the reason, but another enrolment of the patient begins on or after the date of that form.

Please check in this order:

1. Did the patient die on the day that the surveillance end form gives? If not, open this form (see [Opening an Event Form](#sec-solution-15)), reopen it for editing if it is completed (see [Incompleting a Completed Event Form to Make Changes](#sec-solution-9)), and correct the reason or the date.
2. Does the later enrolment belong to this infant? If not, delete it here (see [Deleting an Enrolment](#sec-solution-13)) and record it under the correct patient.
3. If both are right, the admission date of the later enrolment is wrong. Please correct it (see [Changing the Admission Date](#sec-solution-6)).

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
If the number of patient days is wrong instead, update it (see [Updating Calculated Values in Event Forms](#sec-solution-11)).
If it is still wrong, the admission date or the surveillance end date is wrong, because the platform calculates the patient days from them.
Please correct the wrong date (see [Changing the Admission Date](#sec-solution-6) for the admission date and [Changing the Date of an Event in an Event Form](#sec-solution-7) for the surveillance end date).
Check the other counts against the new number of patient days.
Then complete the form again (see [Completing an Event Form](#sec-solution-8)).

### <a id="sec-problem-details-30"></a>An Antibiotic Substance Entry Has No Days

On the surveillance end form, each antibiotic substance is recorded together with the number of days on which the infant received it.
If this message appears in the validation report, an entry has a substance, but its days are missing or 0.

Please open the surveillance end form (see [Opening an Event Form](#sec-solution-15)).
If its antibiotic days are 0 or missing, note all antibiotic substances and their days, because the platform can delete them as soon as the form is open for editing.
Then reopen the form if it is completed (see [Incompleting a Completed Event Form to Make Changes](#sec-solution-9)).
If the antibiotic days are wrong or missing, enter the right number first, and enter every antibiotic substance again that is missing.
Then enter the missing days.
If the infant did not receive this substance, remove the entry instead (see [Removing an Antibiotic Substance Entry](#sec-solution-20)).
Then complete the form again (see [Completing an Event Form](#sec-solution-8)).

### <a id="sec-problem-details-58"></a>An Antibiotic Substance Entry Has No Substance

On the surveillance end form, each antibiotic substance is recorded together with the number of days on which the infant received it.
If this message appears in the validation report, an entry has days, but the substance is missing.

Please open the surveillance end form (see [Opening an Event Form](#sec-solution-15)) and note all antibiotic substances and their days, because the platform can delete the entries that follow as soon as the form is open for editing.
Then reopen the form if it is completed (see [Incompleting a Completed Event Form to Make Changes](#sec-solution-9)), and enter the missing substance before you change anything else.
If the entry should not be there at all, use it for the next substance from your notes instead. If there is no next substance, clear its days, and if the form then holds no substance at all, enter 0 as the antibiotic days.
Check the entries that follow, and enter again what is missing.
Then complete the form again (see [Completing an Event Form](#sec-solution-8)).

### <a id="sec-problem-details-59"></a>Antibiotic Substances Are Recorded Although the Antibiotic Days Are 0

If an infant received a systemic antibiotic, the antibiotic days are at least 1.
If this message appears in the validation report, the surveillance end form holds an antibiotic substance, but the antibiotic days are 0.

Please open the surveillance end form (see [Opening an Event Form](#sec-solution-15)) and note all antibiotic substances and their days, because the platform can delete them as soon as the form is open for editing.
Then reopen the form if it is completed (see [Incompleting a Completed Event Form to Make Changes](#sec-solution-9)).
If the infant received antibiotics, enter the antibiotic days before you change anything else, and enter every antibiotic substance again that is missing. Use one entry for each substance, with the days of all its courses of treatment added up.
If the infant received no antibiotics, make sure that no antibiotic substance is left on the form.
Then complete the form again (see [Completing an Event Form](#sec-solution-8)).

### <a id="sec-problem-details-44"></a>An Antibiotic Substance Entry Has More Days Than the Antibiotic Days

The antibiotic days on the surveillance end form are the days on which the infant was treated with any systemic antibiotic. Of each course of treatment, every day from the first to the last dose counts, days without a dose included.
So a single substance cannot have more days than that.
If this message appears in the validation report, an antibiotic substance entry has more days than the antibiotic days.

Either the days of the substance or the antibiotic days are wrong.

Please open the surveillance end form (see [Opening an Event Form](#sec-solution-15)), reopen it for editing if it is completed (see [Incompleting a Completed Event Form to Make Changes](#sec-solution-9)), and correct the wrong number.
Then complete the form again (see [Completing an Event Form](#sec-solution-8)).

### <a id="sec-problem-details-45"></a>An Antibiotic Substance Entry Has More Days Than the Patient Days

An infant can receive an antibiotic only on a day of its stay, so the days of a substance cannot exceed the patient days.
If this message appears in the validation report, an antibiotic substance entry has more days than the patient days.

Please check the days of the substance first.
If they are wrong, open the surveillance end form (see [Opening an Event Form](#sec-solution-15)), reopen it for editing if it is completed (see [Incompleting a Completed Event Form to Make Changes](#sec-solution-9)), correct them, and complete the form again (see [Completing an Event Form](#sec-solution-8)).

If they are right, update the patient days (see [Updating Calculated Values in Event Forms](#sec-solution-11)).
If the patient days are still too low, the admission date or the surveillance end date is wrong, because the platform calculates the patient days from them.
Please correct the wrong date (see [Changing the Admission Date](#sec-solution-6) for the admission date and [Changing the Date of an Event in an Event Form](#sec-solution-7) for the surveillance end date).

### <a id="sec-problem-details-60"></a>The Entries of an Antibiotic Substance Together Have More Days Than the Antibiotic Days

The antibiotic days on the surveillance end form are the days on which the infant was treated with any systemic antibiotic. Of each course of treatment, every day from the first to the last dose counts, days without a dose included.
So a single substance cannot have more days than that.
If this message appears in the validation report, the same substance stands in several entries, and their days together are more than the antibiotic days.

Please open the surveillance end form (see [Opening an Event Form](#sec-solution-15)), reopen it for editing if it is completed (see [Incompleting a Completed Event Form to Make Changes](#sec-solution-9)), and correct the antibiotic days if they are wrong.
If they are right, the days of the entries are wrong, for example because the same course of treatment was entered twice.
Then add up the days of all courses of treatment with this substance, counting each day only once, enter the sum in its entry with the lowest number, and remove its other entries (see [Removing an Antibiotic Substance Entry](#sec-solution-20)).

Then complete the form again (see [Completing an Event Form](#sec-solution-8)).

### <a id="sec-problem-details-61"></a>The Entries of an Antibiotic Substance Together Have More Days Than the Patient Days

An infant can receive an antibiotic only on a day of its stay, so the days of a substance cannot exceed the patient days.
If this message appears in the validation report, the same substance stands in several entries, and their days together are more than the patient days.

Please update the patient days first (see [Updating Calculated Values in Event Forms](#sec-solution-11)).
If the entries together still have more days, check the admission date and the surveillance end date, because the platform calculates the patient days from them.
If one of them is wrong, correct it (see [Changing the Admission Date](#sec-solution-6) for the admission date and [Changing the Date of an Event in an Event Form](#sec-solution-7) for the surveillance end date).
If both are right, the days of the entries are wrong, for example because the same course of treatment was entered twice.
In every case, add up the days of all courses of treatment with this substance, counting each day only once, enter the sum in its entry with the lowest number, and remove its other entries (see [Removing an Antibiotic Substance Entry](#sec-solution-20)).

### <a id="sec-problem-details-46"></a>The Same Antibiotic Substance Is Recorded in Two Entries

The surveillance end form is meant to hold one entry for each antibiotic substance, with the days of all courses of treatment added up.
If this message appears in the validation report, the same substance stands in two entries.
Usually each of the two holds the days of one course of treatment. If the same course was entered twice, however, its days count twice.

Please enter the days of all courses in the entry with the lower number, and remove the other entry (see [Removing an Antibiotic Substance Entry](#sec-solution-20)).

### <a id="sec-problem-details-31"></a>No Infectious Agent Is Recorded for the Secondary Bloodstream Infection

If a form answers the question about a secondary bloodstream infection with 'Yes', at least one infectious agent isolated from the blood has to be recorded in the section 'Secondary bloodstream infection (BSI)' of the same form.
If this message appears in the validation report, there is none.

Please open the form (see [Opening an Event Form](#sec-solution-15)), reopen it for editing if it is completed (see [Incompleting a Completed Event Form to Make Changes](#sec-solution-9)), and record the infectious agents that were isolated from the blood.
If there was no secondary bloodstream infection, correct the answer instead.
Then complete the form again (see [Completing an Event Form](#sec-solution-8)).

### <a id="sec-problem-details-47"></a>Infectious Agents Are Recorded for a Secondary Bloodstream Infection That the Form Does Not Confirm

The infectious agents of a secondary bloodstream infection are recorded only if the form answers the question about it with 'Yes'.
If this message appears in the validation report, the form holds such infectious agents, but gives another answer.

Please open the form (see [Opening an Event Form](#sec-solution-15)) and note these infectious agents with their resistances, because the platform can delete them as soon as the form is open for editing.
Then reopen the form if it is completed (see [Incompleting a Completed Event Form to Make Changes](#sec-solution-9)), and correct the answer before you change anything else.
If the correct answer is 'Yes', check the infectious agents afterwards and enter again what is missing.
Then complete the form again (see [Completing an Event Form](#sec-solution-8)).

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

### <a id="sec-problem-details-40"></a>A Form Belongs to Another Department Than the Enrolment

All forms of an enrolment should belong to the department in which the patient is enrolled.
If this message appears in the validation report, the form was recorded for another department.
This does not change your results, because we count every form for the department of the enrolment.

Please check in which department the patient was treated, and let us know via our [support email address](mailto:NeoIPC-Support@charite.de) so that we can correct the record.

### <a id="sec-problem-details-51"></a>The Patient Record Belongs to a Department in Which the Patient Is Not Enrolled

A patient record should belong to a department in which the patient is enrolled.
If this message appears in the validation report, all enrolments of the patient belong to other departments than the patient record itself.
This does not change your results, because we count every stay for the department of its enrolment.

Please check in which department the patient was treated, and let us know via our [support email address](mailto:NeoIPC-Support@charite.de) so that we can correct the record.

### <a id="sec-problem-details-38"></a>The Wound Class Does Not Match the Operation

An operation can have wound class I only if it does not open the respiratory, digestive, genital, or urinary tract.
If this message appears in the validation report, the surgical procedure is recorded with wound class I, although one of its codes stands for an operation that opens one of these tracts.

Either the wound class or the code is wrong.

If the wound class is wrong, open the surgical procedure form (see [Opening an Event Form](#sec-solution-15)), reopen it for editing if it is completed (see [Incompleting a Completed Event Form to Make Changes](#sec-solution-9)), correct the wound class, and complete the form again (see [Completing an Event Form](#sec-solution-8)).
If the code is wrong, correct it (see [Correcting the Codes of a Surgical Procedure](#sec-solution-21)).

### <a id="sec-problem-details-63"></a>The Main Procedure Code Is Missing

The main procedure code tells us which operation was done.
If this message appears in the validation report, the surgical procedure form has no such code.
If the form holds no other code either, we cannot compare the operation with similar ones.

Please find the code of the main operation and enter it (see [Correcting the Codes of a Surgical Procedure](#sec-solution-21)).
If it stands in a field 'Side procedure code (ICHI)', move it to the field 'Main procedure code (ICHI)'.

### <a id="sec-problem-details-48"></a>The Code of the Operation Itself Is Missing

Some codes only say how the surgeon reached the site of the operation, for example by a laparoscopy, a thoracotomy, or a craniotomy.
If this message appears in the validation report, the surgical procedure form holds only such a code, and we do not know which operation was done.

Please add the code of the operation (see [Correcting the Codes of a Surgical Procedure](#sec-solution-21)).
If nothing else was done, you do not need to change anything.

### <a id="sec-problem-details-49"></a>A Code Does Not Tell Us Which Kind of Operation Was Done

We group surgical procedures by their codes so that similar operations can be compared with each other.
If this message appears in the validation report, the code is valid, but we cannot tell from it to which group the operation belongs.

Please check whether the code describes the operation precisely, and correct it if there is a better one (see [Correcting the Codes of a Surgical Procedure](#sec-solution-21)).
If the code is right, please tell us in a few words which operation was done, via our [support email address](mailto:NeoIPC-Support@charite.de).

### <a id="sec-problem-details-50"></a>A Percutaneous Drainage Is Recorded as a Surgical Procedure

A drainage of the abdomen through the skin (percutaneous drainage) is not a surgical procedure.
If this message appears in the validation report, a surgical procedure form holds the code of such a drainage.

What to do depends on what was done:

* If the abdomen was opened for the drainage, please replace the code with that of the open operation (see [Correcting the Codes of a Surgical Procedure](#sec-solution-21)).
* If the drainage was done through the skin and the form also describes another operation, please keep the form and remove only the code of the drainage (see [Correcting the Codes of a Surgical Procedure](#sec-solution-21)).
* If the drainage was done through the skin and nothing else, please delete the form (see [Deleting an Event Form](#sec-solution-12)).

### <a id="sec-problem-details-41"></a>An Earlier Operation Could Also Have Caused the Surgical Site Infection

We assign every surgical site infection to the most recent operation whose follow-up period it falls into.
If this message appears in the validation report, the infection also falls into the follow-up period of one or more earlier operations, which the message names. So we cannot be sure which operation caused it.

Please check the dates of the operations (see [Changing the Date of an Event in an Event Form](#sec-solution-7)).
If the most recent operation was a revision of an earlier one, answer 'Revision procedure' with 'Yes' on its form.
If everything is recorded correctly, you do not need to change anything.

### <a id="sec-problem-details-52"></a>Several Operations on the Same Day Could Have Caused the Surgical Site Infection

We assign every surgical site infection to the most recent operation whose follow-up period it falls into.
If this message appears in the validation report, there are several such operations on the same day. So we cannot tell which of them caused the infection.

Please check whether these were really separate operations.
If everything was done during one operation, record all codes on one of the forms (see [Correcting the Codes of a Surgical Procedure](#sec-solution-21)) and delete the others (see [Deleting an Event Form](#sec-solution-12)).
If everything is recorded correctly, you do not need to change anything.

### <a id="sec-problem-details-53"></a>The Surgical Site Infection Cannot Be Assigned to an Operation

We assign every surgical site infection to the operation after which it occurred.
If this message appears in the validation report, the dates of one or more surgical procedure forms, which the message names, would fit, but we cannot assign the infection to any of them.
The infection is then missing from the surgical site infection rate.

Please open each of these surgical procedure forms (see [Opening an Event Form](#sec-solution-15)) and check

* whether its codes describe the operation that was done (see [Correcting the Codes of a Surgical Procedure](#sec-solution-21)),
* whether its date is right (see [Changing the Date of an Event in an Event Form](#sec-solution-7)), and
* whether 'Revision procedure' is answered correctly on this form and on those of later operations.

If the patient died on the day of the operation, please also check 'Infection present at time of surgery' on the surgical site infection form.
If everything is recorded correctly, you do not need to change anything.

### <a id="sec-problem-details-39"></a>The Birth Weight Is Missing From the Patient Record

Many results are given for groups of patients with a similar birth weight.
If this message appears in the validation report, the birth weight is missing, and the patient does not appear in any of these groups.

Please open the patient record's dashboard (see [Opening the Tracked Entity Instance Dashboard of a Patient Record](#sec-solution-1)), edit its profile (see [Changing the Data in a Patient Record's Profile](#sec-solution-17)), and enter the infant's weight immediately after birth, which you may find in the birth register or in the delivery or transfer records.
If this weight is not known, enter the birth weight as estimated by the treating physician.

### <a id="sec-problem-details-42"></a>A Number of Days Is Missing From the Surveillance End Form

If a field for a number of days is empty, we do not know whether there were no such days or whether they were not recorded.
The rate that uses this number is then incomplete or cannot be calculated.

Please enter the missing number, or 0 if there were no such days (see [Entering a Missing Compulsory Answer](#sec-solution-22)).

### <a id="sec-problem-details-54"></a>The Antibiotic Days Are Missing From the Surveillance End Form

If the field for the antibiotic days is empty, we do not know whether the infant received no antibiotics or whether the days were not recorded.
The antibiotic use in your results is then incomplete.

Please open the surveillance end form (see [Opening an Event Form](#sec-solution-15)) and note the antibiotic substances and their days, because the platform can delete them as soon as the form is open for editing.
Then enter the antibiotic days, or 0 if the infant received no antibiotics (see [Entering a Missing Compulsory Answer](#sec-solution-22)).
Check the antibiotic substances before you complete the form, and enter again what is missing.

### <a id="sec-problem-details-43"></a>A Compulsory Answer Is Missing From a Completed Form

If a compulsory field is empty, we do not know what the answer would have been.
The infection or the operation is then missing from some of your results, or it is counted as if the answer were 'No'.

Please enter the missing answer (see [Entering a Missing Compulsory Answer](#sec-solution-22)).

### <a id="sec-problem-details-55"></a>The Admission Type Is Missing From the Admission Form

The admission type says whether an infant came to your department at birth or later.
Without it, we have to assume that the stay began on the day of birth. An infection that was acquired in your department can then be left out of your results because it seems to have occurred too early. If the day of life at admission is missing as well, the whole stay is missing from your results.

Please open the admission form (see [Opening an Event Form](#sec-solution-15)) and note the day of life at admission, because the platform sets it to 1 as soon as the form is open for editing.
Then enter the admission type (see [Entering a Missing Compulsory Answer](#sec-solution-22)). If the infant was transferred or readmitted after the day of birth, enter the day of life at admission again as well.
If the day of life at admission is now another one than before, update the day of life in the other forms of the enrolment, too (see [Updating Calculated Values in Event Forms](#sec-solution-11)).

### <a id="sec-problem-details-56"></a>The Reason for the End of the Surveillance Is Missing

The surveillance end form asks whether the infant was discharged, was transferred, or died.
If this message appears in the validation report, the answer is missing, so a death would remain unknown in your results.

Please enter the reason (see [Entering a Missing Compulsory Answer](#sec-solution-22)).

### <a id="sec-problem-details-57"></a>An Answer Is Missing on Which the Infectious Agents Depend

The form offers the fields for the infectious agents only if this question has been answered.
As long as the answer is missing, the platform can delete the recorded infectious agents as soon as the form is open for editing.

Please open the form (see [Opening an Event Form](#sec-solution-15)) and note the infectious agents that it shows, with their resistances. The form does not always show all of them, so please have the microbiological findings at hand as well.
Then enter the missing answer (see [Entering a Missing Compulsory Answer](#sec-solution-22)).
If infectious agents were recorded, check them before you complete the form, and enter again what is missing.

### <a id="sec-problem-details-62"></a>The Type of the Surgical Site Infection Is Missing

The question 'Infection involves...' on the surgical site infection form asks how deep the infection reaches.
If this message appears in the validation report, the answer is missing.
The platform can then delete the answer to 'Organism(s) identified from...' and the recorded infectious agents as soon as the form is open for editing.

Please open the form (see [Opening an Event Form](#sec-solution-15)) and note the infectious agents that it shows, with their resistances.
It does not always show all of them, and it does not show the answer to 'Organism(s) identified from...' while the type of the infection is missing, so please have the microbiological findings at hand as well.
Then enter the missing answer (see [Entering a Missing Compulsory Answer](#sec-solution-22)).
Check 'Organism(s) identified from...' and the infectious agents before you complete the form, and enter again what is missing.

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

First of all, you must ensure that you use the same admission date in both the enrolment and the admission form.
This means that any subsequent changes may also have to be made in both forms.
Depending on whether you need to change the admission date in the patient enrolment, in the admission form, or in both, you may need to take additional steps to update the internal calculations.

In any case, you must first open the Tracked Entity Instance Dashboard of the relevant patient record (see [Opening the Tracked Entity Instance Dashboard of a Patient Record](#sec-solution-1)) and possibly also the corresponding patient enrolment (see [Opening an Enrolment in the Tracked Entity Instance Dashboard](#sec-solution-10)).

If the patient enrolment for which you need to change the admission date has already been closed, it must first be reopened. See [Reopening a Closed Enrolment to Make Changes](#sec-solution-5). 

#### <a id="sec-solution-6-1"></a>Changing the Admission Date in the Admission Form

To change the admission date in the admission form, you may have to reopen the admission form (see [Incompleting a Completed Event Form to Make Changes](#sec-solution-9)).
After you have changed the admission date in the admission form (see [Changing the Date of an Event in an Event Form](#sec-solution-7)) and completed the form (see [Completing an Event Form](#sec-solution-8)), you may also have to change the admission date in the patient enrolment (see [Changing the Admission Date in the Enrolment](#sec-solution-6-2)).

#### <a id="sec-solution-6-2"></a>Changing the Admission Date in the Enrolment

To change the admission date in the enrolment, select the ‘Admission date’ field, enter the correct admission date using the dialogue that appears or the keyboard and confirm the change in the warning dialogue that appears.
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

If you reopened the event for this, complete it again (see [Completing an Event Form](#sec-solution-8)).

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
If the enrolment has already been completed, it must also be reopened for editing before the event form can be incompleted (see [Reopening a Closed Enrolment to Make Changes](#sec-solution-5)). In that case, complete the enrolment again once you have completed the event form (see [Completing an Enrolment](#sec-solution-4)).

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

### <a id="sec-solution-22"></a>Entering a Missing Compulsory Answer

Open the form (see [Opening an Event Form](#sec-solution-15)) and look for all compulsory fields that are empty, because the form can only be completed again if all of them are filled in.
Look up the answers, for example in the medical record.

If you can no longer find one of the answers, leave the form as it is. A form that you reopen and cannot complete takes the patient out of the analyses.

If you have all answers, reopen the form for editing (see [Incompleting a Completed Event Form to Make Changes](#sec-solution-9)), enter them before you change anything else, and complete the form again (see [Completing an Event Form](#sec-solution-8)).
If you had to reopen the enrolment as well, complete it again, too (see [Completing an Enrolment](#sec-solution-4)).

### <a id="sec-solution-20"></a>Removing an Antibiotic Substance Entry

Open the surveillance end form (see [Opening an Event Form](#sec-solution-15)) and reopen it for editing if it is completed (see [Incompleting a Completed Event Form to Make Changes](#sec-solution-9)).

If the entry is the only one that holds a substance, find out whether the infant received a systemic antibiotic at all.
If so, enter the right substance and its days in this entry instead of removing it.
If not, clear the entry and enter 0 as the antibiotic days.

If several entries hold a substance and this one is the last of them, clear its substance and its days.

If other entries follow it, do not clear it, because the platform then deletes the entries that follow.
Overwrite it with the last entry instead:

1. In the entry you want to remove, choose the substance of the last entry.
2. Enter the days of the last entry.
3. Clear the substance and the days of the last entry.

Then complete the form again (see [Completing an Event Form](#sec-solution-8)).

### <a id="sec-solution-21"></a>Correcting the Codes of a Surgical Procedure

Surgical procedures are recorded with the codes of the International Classification of Health Interventions (ICHI).
To find a code, enter the English name of the procedure (or part of it) in the 'Search' field at the top left of the ICHI Reference Classification at https://icd.who.int/dev11/l-ichi/en.

Then open the surgical procedure form (see [Opening an Event Form](#sec-solution-15)) and reopen it for editing if it is completed (see [Incompleting a Completed Event Form to Make Changes](#sec-solution-9)).
Enter the code of the main operation in the field 'Main procedure code (ICHI)' and the codes of further procedures in the fields 'Side procedure code (ICHI)'.
To remove a code, clear its field. The field 'Main procedure code (ICHI)' must not stay empty, so enter the code of the main operation there instead.
Then complete the form again (see [Completing an Event Form](#sec-solution-8)).

If you have any problems finding the correct code, please contact us and we will be happy to help.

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

### <a id="sec-solution-19"></a>Activating a Cancelled Enrolment

An enrolment that was cancelled by mistake can be activated again in the tracked entity dashboard, where the cancelled enrolment stays visible in the patient record. In this report, each entry in the list of cancelled enrolments links to the tracked entity dashboard of the patient record that holds the enrolment.

Open the patient record in the tracked entity dashboard and select the cancelled enrolment from the history of enrolments, which the dashboard displays by date. Click on 'Activate' and confirm.

Since only one patient enrolment can be open at a time, another patient enrolment that is currently open may have to be completed or closed before a cancelled enrolment can be activated.

> **Note:**
>
> Whether the 'Activate' button is available depends on the permissions of your user account on the NeoIPC Surveillance platform.
> If the button is greyed out or attempts to activate cancelled patient enrolments fail, it is likely that your user account does not have the required permissions.
> In principle, the person designated as your hospital's project manager in the NeoIPC Surveillance cooperation agreement will always have the necessary permissions and can instruct us to grant or revoke these permissions for other members of your team.

<!-- Generated from the reports' sources by scripts/Build-ValidationRulesPage.ps1; do not edit by hand. -->
