#Requires -Version 7.6

<#
.SYNOPSIS
List the option codes recorded in a DHIS2 instance's NeoIPC Surveillance data that match no current option of their
element's option set.

.DESCRIPTION
Reads every value recorded under an option-set data element of NEOIPC_CORE's stages in its events, and under an
option-set attribute of the program in its patients, and returns one record per element and distinct value that
resolves to no current option of the element's option set: the value is no option code of the set, compared exactly.
A value that matches an option code only ignoring case does not resolve either: the reports join codes exactly, so it
would drop out of their tables, while DHIS2's import compares option codes ignoring case and so accepted it; such a
record names the code in IgnoringCase. With -CountCode it also returns one record per element and recorded value for
each code given, whether that value resolves or not, to count the records that hold the code.

A run:

  1. stops unless the account is a superuser (authority ALL), before any other read, since only an account with ALL
     reads every org unit's records here;
  2. stops on a DHIS2 release it is not verified on, unless -AllowUnverifiedVersion is given;
  3. reads NEOIPC_CORE by its code, with its stages' data elements and its attributes that have an option set, and the
     current options of each set;
  4. reads every event of each stage that holds such a data element, and every patient with a NEOIPC_CORE record, in
     every org unit, in pages, so that no response holds the whole instance; checks each read against an inventory of
     the records' UIDs, reading any inventoried record a page missed by its UID; reads the patients of the events read
     as well, and warns, with their number, when the patients' inventory lacks any of them, since a patient it lacks
     who has no event would stay unread; and stops when a record cannot be read again, DHIS2 returns a
     record the read did not ask for, or a record lacks the list of its values (an event's dataValues, a patient's
     attributes) or, being an event or an enrolment, its patient, all of which DHIS2 writes for every such record;
  5. returns the records that .OUTPUTS describes, writes a summary to the host (the records read, the values checked,
     the distinct values that resolve to nothing and the records holding one or more of them, and with -CountCode the
     records holding each code), and then, when any value resolves to nothing, writes one error,
     NeoIPCUnresolvedOptionValueFound, naming how many distinct values and records do, so that -ErrorAction Stop ends a
     script there. When every value resolves, it writes no error. A value counts once however many elements record
     it, and a record once however many of its values count, so these figures are not the sums of the records'
     Count.

It writes nothing to the instance. Soft-deleted records are not read, and their values are left out: DHIS2 refuses to
update a deleted event (E1082). Nor is a patient whose every NEOIPC_CORE enrolment was deleted, although DHIS2 keeps the
patient and the patient's attributes. A value is compared as a whole. Every read is checked against its request, since
DHIS2 ignores a request parameter it does not know and widens the read instead of refusing it.

The reads take the org-unit mode ALL. With ACCESSIBLE, DHIS2 2.40 to 2.42 read a CLOSED program's events, such as
NEOIPC_CORE's, only within the account's data-capture org units, even for a superuser. From 2.41 a read of NEOIPC_CORE's
records reaches only patients with a program-owner record for it, which DHIS2 writes with each enrolment; on 2.40 the
patients are found through their enrolments, which need one too. From 2.41, a read of the patients outside the
account's data-capture org units stops with DHIS2's "maxteicountreached" when NEOIPC_CORE's maxTeiCountToReturn is
above zero and the patients outnumber it, and with "At least N attributes should be mentioned in the search criteria."
when its minAttributesRequiredToSearch is above zero; and the paged read of the patients' inventory stops with
"Invalid page size: 5000. It must not exceed the system limit of KeyTrackedEntityMaxLimit N." when that system setting
is above zero and below the inventory's page size of 5000. On 2.40 none of these applies, since the patients are
inventoried through their enrolments and read by UID without the program.

.PARAMETER Auth
Credentials, as returned by Resolve-NeoIPCAuth, of a superuser.

.PARAMETER Hostname
The DHIS2 host. Mandatory, with no default, so that every call names the instance it reads.

.PARAMETER Scheme
http or https. Default https.

.PARAMETER Port
The DHIS2 port. Default: the scheme's.

.PARAMETER CountCode
Codes whose recorded occurrences to count, compared exactly: each element and recorded value equal to one of them is
returned with Counted set, whether it resolves or not, and the summary names the number of records holding each code
under any element, none included.

.PARAMETER AllowUnverifiedVersion
Reads a DHIS2 release the cmdlet is not verified on, after a warning. The reads rely on DHIS2 behaviour read in the
source of 2.40.12, 2.41.11, 2.42.7, and 2.43.3; on 2.40.12 and 2.41.11, runs against local instances with synthetic
records also returned exactly the values planted there. A later patch of one of these lines counts as verified, and any
other release stops the run before a record is read.

.OUTPUTS
NeoIPC.RecordedOptionValue. One record per element and distinct recorded value that resolves to no current option of
the element's set, and, with -CountCode, per element and recorded value equal to a code given: Source (Event or
Attribute), Element (the data element's or attribute's code), OptionSet (its option set's code), Value, Count (the
records holding it under the element), Resolves (whether it is a current option code of the set, compared exactly),
IgnoringCase (for a value that does not resolve, the option code it matches ignoring case, or none), and Counted
(whether -CountCode named it).

.EXAMPLE
Find-NeoIPCUnresolvedOptionValue -Auth $auth -Hostname dhis2.example.org

Lists every recorded value that matches no current option code, and ends with an error when there is one.

.EXAMPLE
Find-NeoIPCUnresolvedOptionValue -Auth $auth -Hostname dhis2.example.org -CountCode 'Doxycilin', 'Metacylin' -ErrorAction Stop

Counts the records that hold either code as well, and ends a script when any value resolves to nothing.
#>
function Find-NeoIPCUnresolvedOptionValue {
    [CmdletBinding()]
    [OutputType('NeoIPC.RecordedOptionValue')]
    param(
        [Parameter(Mandatory)][hashtable]$Auth,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Hostname,
        [string]$Scheme = 'https',
        [Nullable[int]]$Port = $null,
        [ValidateNotNullOrEmpty()][string[]]$CountCode,
        [switch]$AllowUnverifiedVersion
    )

    # The error that reports unresolved values is written under the caller's preference. Everything else runs under
    # Stop, so that a failure ends the call whatever the caller's preference.
    $callerErrorAction = $ErrorActionPreference
    $ErrorActionPreference = 'Stop'
    $ordinal = [System.StringComparer]::Ordinal
    try {
        $Hostname = Resolve-NeoIPCDhis2Hostname -Hostname $Hostname
        $target = Get-NeoIPCDhis2BaseUrl -Scheme $Scheme -Hostname $Hostname -Port $Port
        $endpoint = @{ Auth = $Auth; Scheme = $Scheme; Hostname = $Hostname }
        if ($null -ne $Port) { $endpoint['Port'] = $Port }
        $stop = {
            param([string]$ErrorId, [string]$Message, [System.Management.Automation.ErrorCategory]$Category)
            $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new(
                    [System.InvalidOperationException]::new($Message), "NeoIPCUnresolvedOptionValue$ErrorId", $Category, $target))
        }

        # ---- 1. the account, before any other read -------------------------------------------------------------------
        $me = Invoke-NeoIPCDhis2Get @endpoint -Path 'api/me' -Fields 'authorities' -AsHashtable -Confirm:$false -WhatIf:$false
        if (-not ($me -is [System.Collections.IDictionary] -and @($me['authorities']) -ccontains 'ALL')) {
            & $stop 'NotSuperuser' "The account is no superuser on ${target}: reading every org unit's NEOIPC_CORE records needs the authority ALL, so nothing was read." PermissionDenied
        }

        # ---- 2. the release ------------------------------------------------------------------------------------------
        $versionText = Get-NeoIPCDhis2VersionText -Endpoint $endpoint
        $releases = $script:NeoIPCOptionValueAuditVerifiedReleases
        if (-not (Test-NeoIPCVerifiedDhis2Version -Text $versionText -Release $releases)) {
            $detail = 'DHIS2 {0} on {1} is no release this audit was verified on ({2}, or a later patch of one of their lines).' -f $versionText, $target, (($releases | ForEach-Object { "$_" }) -join ', ')
            if (-not $AllowUnverifiedVersion) { & $stop 'UnverifiedVersion' "$detail No record was read. Once the audit has been checked on this release, pass -AllowUnverifiedVersion." InvalidOperation }
            Write-Warning "$detail Going on, as -AllowUnverifiedVersion asks."
        }
        $version = ConvertTo-NeoIPCDhis2Version -Text $versionText

        # ---- 3. the metadata -----------------------------------------------------------------------------------------
        $scope = Get-NeoIPCOptionValueScope -Endpoint $endpoint

        # ---- 4. the records ------------------------------------------------------------------------------------------
        $stages = @($scope.StageIds | Where-Object { $id = $_; @($scope.DataElements.Values | Where-Object { $_.StageIds -ccontains $id }).Count -gt 0 })
        $events = Get-NeoIPCCompleteEventList -Endpoint $endpoint -Version $version -ProgramId $scope.ProgramId -ProgramStageId $stages
        $patients = @()
        if ($scope.Attributes.Count -gt 0) {
            $patients = Get-NeoIPCCompleteTrackedEntityList -Endpoint $endpoint -Version $version -ProgramId $scope.ProgramId `
                -TrackedEntityId @($events | ForEach-Object { [string]$_['trackedEntity'] })
        }

        # ---- 5. the values -------------------------------------------------------------------------------------------
        # A value recorded under several elements is one distinct value, and a record holding values under several
        # elements is one record, so the figures are sets of values and of records (Source and UID) rather than sums
        # of the rows' counts.
        $counted = [System.Collections.Generic.HashSet[string]]::new([string[]]@($CountCode | Where-Object { $_ }), $ordinal)
        $countedRecords = [System.Collections.Generic.Dictionary[string, object]]::new($ordinal)
        foreach ($code in $counted) { $countedRecords[$code] = [System.Collections.Generic.HashSet[string]]::new($ordinal) }
        $unresolvedValues = [System.Collections.Generic.HashSet[string]]::new($ordinal)
        $unresolvedRecords = [System.Collections.Generic.HashSet[string]]::new($ordinal)
        $found = [System.Collections.Generic.List[object]]::new()
        $checked = 0
        foreach ($row in (Measure-NeoIPCRecordedOptionValue -Scope $scope -EventRecord $events -TrackedEntityRecord $patients)) {
            $element = $row.Element
            $checked += $row.Count
            $resolves = $element.Codes.Contains($row.Value)
            $isCounted = $counted.Contains($row.Value)
            $records = @($row.Records | ForEach-Object { "$($element.Source)|$_" })
            if ($isCounted) { $countedRecords[$row.Value].UnionWith([string[]]$records) }
            if ($resolves -and -not $isCounted) { continue }
            if (-not $resolves) { $null = $unresolvedValues.Add($row.Value); $unresolvedRecords.UnionWith([string[]]$records) }
            $match = $null
            $ignoringCase = if (-not $resolves -and $element.CodeIgnoringCase.TryGetValue($row.Value, [ref]$match)) { $match } else { $null }
            $found.Add([pscustomobject]@{
                    PSTypeName   = 'NeoIPC.RecordedOptionValue'
                    Source       = $element.Source
                    Element      = $element.Code
                    OptionSet    = $element.OptionSet
                    Value        = $row.Value
                    Count        = $row.Count
                    Resolves     = $resolves
                    IgnoringCase = $ignoringCase
                    Counted      = $isCounted
                })
        }
        $found.Sort([System.Comparison[object]] {
                param($a, $b)
                $c = [string]::CompareOrdinal($a.Source, $b.Source)
                if ($c -eq 0) { $c = [string]::CompareOrdinal($a.Element, $b.Element) }
                if ($c -eq 0) { $c = [string]::CompareOrdinal($a.Value, $b.Value) }
                $c
            })
    }
    catch { $PSCmdlet.ThrowTerminatingError($_) }

    $found
    $count = { param([int]$Number, [string]$One, [string]$Many) "$Number $(if ($Number -eq 1) { $One } else { $Many })" }
    $values = $unresolvedValues.Count
    $recordsText = & $count $unresolvedRecords.Count 'record' 'records'
    Write-Host ('On {0}, read {1} and {2}, and checked {3} of {4} and {5}; {6} in {7} {8} to no current option.' -f
        $target, (& $count $events.Count 'event' 'events'), (& $count $patients.Count 'patient' 'patients'),
        (& $count $checked 'recorded value' 'recorded values'), (& $count $scope.DataElements.Count 'option-set data element' 'option-set data elements'),
        (& $count $scope.Attributes.Count 'option-set attribute' 'option-set attributes'), (& $count $values 'distinct value' 'distinct values'),
        $recordsText, $(if ($values -eq 1) { 'resolves' } else { 'resolve' }))
    if ($counted.Count -gt 0) {
        Write-Host ('Records holding each counted code: {0}.' -f (@(foreach ($code in (Get-NeoIPCDistinctValue -Value $CountCode)) { "$code $($countedRecords[$code].Count)" }) -join ', '))
    }
    if ($values -gt 0) {
        $ErrorActionPreference = $callerErrorAction
        $PSCmdlet.WriteError([System.Management.Automation.ErrorRecord]::new(
                [System.InvalidOperationException]::new("On ${target}, $values distinct recorded $(if ($values -eq 1) { 'value' } else { 'values' }) in $recordsText $(if ($values -eq 1) { 'resolves' } else { 'resolve' }) to no current option of their element's option set."),
                'NeoIPCUnresolvedOptionValueFound', [System.Management.Automation.ErrorCategory]::InvalidData, $target))
    }
}

<#
.SYNOPSIS
Rewrite option codes recorded in a DHIS2 instance's NeoIPC Surveillance events from old codes to new ones.

.DESCRIPTION
Run after a deployment that changed the codes of options in place, on the data elements whose recorded values still
carry the old codes: every value of one of the data elements given, in every non-deleted NEOIPC_CORE event, that
equals an old code of -CodeMap, compared exactly, is set to its new code. A value that matches an old code only
ignoring case is left as it is; Find-NeoIPCUnresolvedOptionValue reports it. It corrects a recorded code that no option
of the set carries, such as that of an option its set has dropped, in the same way and at any time. It changes no
patient's attribute, and removes no value.

A run:

  1. checks -CodeMap before any request: it stops when the map is empty, holds a blank code, maps a code to itself, or
     maps a code to one that is an old code as well;
  2. stops unless the account is a superuser (authority ALL), before any other read, since only an account with ALL
     reads and writes every org unit's events here;
  3. stops on a DHIS2 release it is not verified on, unless -AllowUnverifiedVersion is given;
  4. reads NEOIPC_CORE by its code and stops, naming every problem, when a data element given is no data element of
     its stages with an option set, a new code is no current option code of that set, or an old code still is one,
     since the deployment has then not changed it yet and the rewrite would come too early;
  5. reads every event of the stages that hold the data elements, in every org unit, completely, as
     Find-NeoIPCUnresolvedOptionValue reads them, then each event that holds an old code once more by itself, with
     every field that DHIS2's API shows of it, except the times and users that every update sets, and except what an
     update leaves as it is by DHIS2's source: the users it holds as the creator and last editor of each value
     (createdBy, updatedBy), the event's notes, and its relationships; plans one change per value to rewrite; stops
     before any import request (POST api/tracker), naming each event and what DHIS2 would change, when an event to
     rewrite
       a. is stored as VISITED, which DHIS2 turns into ACTIVE on any update,
       b. is not completed but holds a completion date (completedAt) or user (completedBy), both of which DHIS2 clears
          on any update of an event that is not completed,
       c. holds in storedBy another account than that of its creator (createdBy), since DHIS2 clears storedBy on any
          update, unless -AcceptClearedStoredBy is given,
       d. holds a storedBy and no username of its creator, so that the two accounts cannot be compared and storedBy may
          be the only word on who entered it, or
       e. has an assigned user, whom DHIS2 clears on such an update;
     and returns nothing, after a line to the host, when there is nothing to rewrite;
  6. has DHIS2 validate every change without writing it (importMode=VALIDATE), 100 events per request, and stops,
     naming every refusal of every request, before any write; it shows every warning of the validation as a PowerShell
     warning naming the event, its code, and DHIS2's message, and goes on, but passes over E1308, which announces a
     value a program rule would assign, since the writes run no program rule;
  7. asks once, listing the number of values per old and new code, its impact being High;
  8. writes the changes, 100 events per request (importMode=COMMIT, atomicMode=ALL, so that DHIS2 writes all of a
     request's events or none), without the program rules (skipRuleEngine); directly before each request it reads the
     request's events again and stops, writing nothing of that request, when any field or value read in step 5 has
     changed; it stops after a request whose report carries any warning; and after each request it reads each of its
     events back and checks that every value changed holds its new code and that every other value and field read in
     step 5 is as it was, except for the event's storedBy, which DHIS2 has cleared.

Every rewrite costs the event its storedBy: DHIS2 2.40.12 clears it on every update of an event through its tracker
import, whatever the request holds. Who created the event stays known, since createdBy stays. storedBy holds the account
of the event's last full save: Tracker Capture sets it when somebody completes or reopens the event or saves its due
date, but not when somebody enters a value. So it differs from createdBy in every event that one person created and
another completed, and the rewrite loses that account; completedBy, which stays, usually names it as well. A run
therefore refuses such an event unless -AcceptClearedStoredBy is given. A line to the host says before the question how
many events hold a storedBy, and in how many it is not the creator's. By DHIS2's source the same update clears two more
fields, which its API does not show: the date of a synchronization between servers, and the messages linked to the
event. Neither holds anything in an event of NEOIPC_CORE: the synchronization marks events of programs without
registration alone, and no release from 2.31 to 2.40 links a message to an event.

DHIS2 2.40.12 evaluates none of NEOIPC_CORE's program rules in an import, and its answer does not say so. So the
validation finds no event that breaks a rule, and such an event is rewritten like any other; what it breaks stays as it
was entered. The entry forms, which evaluate the rules themselves, are not affected.

The validation leaves the program rules on all the same. By DHIS2's source, a release whose import evaluates them checks
the whole event, its stored data values merged with the changed ones, and a rule's error then refuses the event before
any write. Such a release also adds the value an ASSIGN rule computes to the event and validates it against its data
element, so a refusal such as E1302 may name a data element the rewrite does not send. An example is a Surveillance-End
event dated before its enrolment, whose computed patient days are negative; it needs a correction by hand.

The writes skip the program rules, so that no rule can change a value: where DHIS2 evaluates them, it would write the
values its ASSIGN rules compute, such as the patient days of a completed Surveillance-End event, each without the user
who stored it.

DHIS2 writes only the changed values: each request sends of an event the fields DHIS2 2.40.12 overwrites on an update
whatever the request holds, as read in step 5, and only the values that change, each with the user it was stored by,
and DHIS2 keeps every value a request leaves out. The requests also skip DHIS2's side effects of an import
(skipSideEffects), such as the notifications of its program rules. Beyond the event's values and its own last update,
each rewrite sets the lastUpdated and lastUpdatedBy of the event's patient (tracked entity) to the run's time and
account, as 2.40.12 does for the patient of every event it updates, whatever skipSideEffects says; and DHIS2's change
log of tracker data, which 2.40.12 keeps by default, records each changed value with the run's account.

A run stops at the first request that fails, naming how many values were rewritten and read back. A later run reads the
instance afresh and rewrites only the values that still carry an old code, so a stopped run is completed by running it
again.

Whatever DHIS2 answers to a request, unless its error report proves that it wrote nothing, each event of the request is
read back: also when no answer came, when the report does not list exactly the events sent, or when an error carries no
error report, which DHIS2 can also give after its commit. The stop then says how many events hold what they held
before. What it lists needs a look by hand before the next run, which reads only events that still hold an old code:

  a. what a read-back found changed beside the codes, with what it was before, but for an account (storedBy, createdBy,
     assignedUser, completedBy), which mostly names a person: of these it says only that one changed or is gone, and the
     backup holds what it was; of an event listed for another reason, a storedBy that is gone as well; and a warning of
     the report;
  b. the events that could not be read back, each with the codes it was to get: look whether it holds the new code, and
     compare the rest of it with the backup;
  c. the events that still held their old codes when the request drew no answer of DHIS2's own, since DHIS2 may still be
     writing them: make sure that the import has ended, for example by restarting DHIS2, and run the call again with
     -WhatIf. An event it no longer lists was written after all; compare the rest of it with the backup.

Run it while no one enters data. Directly before each request the call reads its events again and stops, writing
nothing of that request, when anything read in step 5 has changed. An edit in the moment between that read and the
write is still set back to what step 5 read, and the read-back, which compares with step 5's read, cannot see it.

Soft-deleted events are not read and keep their values: DHIS2 refuses to update a deleted event (E1082).

.PARAMETER Auth
Credentials, as returned by Resolve-NeoIPCAuth, of a superuser.

.PARAMETER Hostname
The DHIS2 host. Mandatory, with no default, so that every call names the instance it writes to.

.PARAMETER Scheme
http or https. Default https.

.PARAMETER Port
The DHIS2 port. Default: the scheme's.

.PARAMETER CodeMap
The old codes, each mapped to its new code, compared exactly, such as
@{ 'J01AA08' = 'J01AA08_P'; 'Cefoselis' = 'tmp_002' }. Every new code must be a current option code of each data
element's option set, and no old code may be one any more.

.PARAMETER DataElementCode
The codes of the data elements whose values to rewrite, each a data element with an option set in a stage of
NEOIPC_CORE, such as NEOIPC_SURVEILLANCE_END_AB_SUBST_01 to NEOIPC_SURVEILLANCE_END_AB_SUBST_09.

.PARAMETER AcceptClearedStoredBy
Rewrites the events as well in which storedBy is another account than that of the creator, and so accepts that DHIS2
loses the account of their last full save. completedBy keeps it where it names the same account; elsewhere it cannot be
had from the event afterwards. So make sure, before you give this switch, that a backup of the instance from before the
run exists and can be restored: the command neither makes one nor checks it, with or without a question. An event that
holds a storedBy and no username of its creator is refused all the same.

.PARAMETER AllowUnverifiedVersion
Writes on a DHIS2 release the cmdlet is not verified on, after a warning. The update relies on DHIS2 behaviour read in
the source of 2.40.12; runs against local instances of it with synthetic records also rewrote every old code and
changed nothing else of the events but what the description says. A later patch of the 2.40 line counts as verified, and any other release stops the
run before an event is read. DHIS2 2.41.10, 2.42.6, 2.43.1, and the later releases of their lines refuse to update an
event that is completed and stays completed in a stage that blocks its entry form after completion (E1326), which every
NEOIPC_CORE stage does; step 6's validation then names every such event, as it did in a run on 2.41.11, which wrote
nothing.

.PARAMETER WhatIf
Reads the instance, has DHIS2 validate every change without writing it, shows the validation's warnings as a run does,
and returns the plan without writing; Done is then false throughout. When DHIS2's validation refuses a change, or an
event is one of those that step 5 names, it stops as a run does, naming them.

.PARAMETER Confirm
Asks once, listing the number of values per old and new code; -Confirm:$false writes without asking.

.OUTPUTS
NeoIPC.RecordedOptionCodeChange. One record per value to rewrite: Event (its UID), OrgUnit (the event's org unit's
UID), DataElement (the data element's code), OldCode, NewCode, and Done (whether the value was rewritten and read
back), in the order of the events read.

.EXAMPLE
Update-NeoIPCRecordedOptionCode -Auth $auth -Hostname dhis2.example.org -CodeMap @{ 'J01AA08' = 'J01AA08_P' } -DataElementCode (1..9 | ForEach-Object { 'NEOIPC_SURVEILLANCE_END_AB_SUBST_{0:d2}' -f $_ }) -WhatIf

Lists every value of the nine substance slots that holds J01AA08 and that DHIS2 would accept as J01AA08_P, without
writing.
#>
function Update-NeoIPCRecordedOptionCode {
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    [OutputType('NeoIPC.RecordedOptionCodeChange')]
    param(
        [Parameter(Mandatory)][hashtable]$Auth,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Hostname,
        [string]$Scheme = 'https',
        [Nullable[int]]$Port = $null,
        [Parameter(Mandatory)][System.Collections.IDictionary]$CodeMap,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string[]]$DataElementCode,
        [switch]$AcceptClearedStoredBy,
        [switch]$AllowUnverifiedVersion
    )

    # Everything runs under Stop, so that a failure ends the call whatever the caller's preference.
    $ErrorActionPreference = 'Stop'
    $ordinal = [System.StringComparer]::Ordinal
    try {
        $Hostname = Resolve-NeoIPCDhis2Hostname -Hostname $Hostname
        $target = Get-NeoIPCDhis2BaseUrl -Scheme $Scheme -Hostname $Hostname -Port $Port
        $endpoint = @{ Auth = $Auth; Scheme = $Scheme; Hostname = $Hostname }
        if ($null -ne $Port) { $endpoint['Port'] = $Port }
        $stop = {
            param([string]$ErrorId, [string]$Message, [System.Management.Automation.ErrorCategory]$Category)
            $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new(
                    [System.InvalidOperationException]::new($Message), "NeoIPCRecordedOptionCode$ErrorId", $Category, $target))
        }

        # ---- 1. the code map, before any request ---------------------------------------------------------------------
        $codes = ConvertTo-NeoIPCRecordedOptionCodeMap -CodeMap $CodeMap
        if ($codes.Problems.Count -gt 0) {
            & $stop 'InvalidCodeMap' "The code map cannot be used, since $($codes.Problems -join '; '). Nothing was read or written." InvalidArgument
        }
        $map = $codes.Map
        $elementCodes = Get-NeoIPCDistinctValue -Value $DataElementCode

        # ---- 2. the account, before any other read -------------------------------------------------------------------
        $me = Invoke-NeoIPCDhis2Get @endpoint -Path 'api/me' -Fields 'authorities' -AsHashtable -Confirm:$false -WhatIf:$false
        if (-not ($me -is [System.Collections.IDictionary] -and @($me['authorities']) -ccontains 'ALL')) {
            & $stop 'NotSuperuser' "The account is no superuser on ${target}: rewriting the codes recorded in every org unit's NEOIPC_CORE events needs the authority ALL, so nothing was read or written." PermissionDenied
        }

        # ---- 3. the release ------------------------------------------------------------------------------------------
        $versionText = Get-NeoIPCDhis2VersionText -Endpoint $endpoint
        $releases = $script:NeoIPCRecordedOptionCodeUpdateVerifiedReleases
        if (-not (Test-NeoIPCVerifiedDhis2Version -Text $versionText -Release $releases)) {
            $detail = 'DHIS2 {0} on {1} is no release this rewrite was verified on ({2}, or a later patch of one of their lines).' -f $versionText, $target, (($releases | ForEach-Object { "$_" }) -join ', ')
            if (-not $AllowUnverifiedVersion) { & $stop 'UnverifiedVersion' "$detail No event was read or written. Once the rewrite has been checked on this release, pass -AllowUnverifiedVersion." InvalidOperation }
            Write-Warning "$detail Going on, as -AllowUnverifiedVersion asks."
        }
        $version = ConvertTo-NeoIPCDhis2Version -Text $versionText

        # ---- 4. the metadata, and what it must hold ------------------------------------------------------------------
        $scope = Get-NeoIPCOptionValueScope -Endpoint $endpoint
        $byCode = [System.Collections.Generic.Dictionary[string, object]]::new($ordinal)
        foreach ($element in $scope.DataElements.Values) { $byCode[$element.Code] = $element }
        $newCodes = Get-NeoIPCDistinctValue -Value @($map.Values)
        $problems = [System.Collections.Generic.List[string]]::new()
        $elements = [System.Collections.Generic.List[object]]::new()
        foreach ($code in $elementCodes) {
            if (-not $byCode.ContainsKey($code)) { $problems.Add("no data element with an option set in NEOIPC_CORE's stages has the code '$code'"); continue }
            $element = $byCode[$code]
            $elements.Add($element)
            foreach ($new in $newCodes) {
                if (-not $element.Codes.Contains($new)) { $problems.Add("'$new' is no current option code of $($element.OptionSet), the option set of $code") }
            }
            foreach ($old in $map.Keys) {
                if ($element.Codes.Contains($old)) { $problems.Add("'$old' is still a current option code of $($element.OptionSet), the option set of $code, so its values are no old ones yet") }
            }
        }
        if ($problems.Count -gt 0) {
            & $stop 'Precondition' "On ${target}, the rewrite cannot run, so nothing was written:`n$(@($problems | ForEach-Object { "  $_" }) -join "`n")" InvalidData
        }
        $elementIds = [System.Collections.Generic.HashSet[string]]::new([string[]]@($elements | ForEach-Object { $_.Id }), $ordinal)

        # ---- 5. the events, and the plan -----------------------------------------------------------------------------
        $stages = Get-NeoIPCDistinctValue -Value @($elements | ForEach-Object { $_.StageIds })
        $events = Get-NeoIPCCompleteEventList -Endpoint $endpoint -Version $version -ProgramId $scope.ProgramId -ProgramStageId $stages
        $held = @(foreach ($e in $events) {
                $hit = @(@($e['dataValues']) | Where-Object { $_ -is [System.Collections.IDictionary] -and $elementIds.Contains([string]$_['dataElement']) -and $map.ContainsKey([string]$_['value']) })
                if ($hit.Count -gt 0) { [string]$e['event'] }
            })
        $snapshots = Get-NeoIPCEventSnapshot -Endpoint $endpoint -ProgramId $scope.ProgramId -EventId $held
        $plan = [System.Collections.Generic.List[object]]::new()
        $steps = [System.Collections.Generic.List[object]]::new()
        $visited = [System.Collections.Generic.List[string]]::new()
        $cleared = [System.Collections.Generic.List[string]]::new()
        $others = [System.Collections.Generic.List[string]]::new()
        $unnamed = [System.Collections.Generic.List[string]]::new()
        $assigned = [System.Collections.Generic.List[string]]::new()
        foreach ($id in $snapshots.Keys) {
            $snapshot = $snapshots[$id]
            if ($snapshot['deleted'] -eq $true) { continue }
            $newValue = [System.Collections.Generic.Dictionary[string, string]]::new($ordinal)
            $eventSteps = [System.Collections.Generic.List[object]]::new()
            foreach ($dv in @($snapshot['dataValues'])) {
                if ($dv -isnot [System.Collections.IDictionary]) { continue }
                $dataElement = [string]$dv['dataElement']
                $value = [string]$dv['value']
                if (-not $elementIds.Contains($dataElement) -or -not $map.ContainsKey($value)) { continue }
                $newValue[$dataElement] = $map[$value]
                $eventSteps.Add([pscustomobject]@{
                        PSTypeName  = 'NeoIPC.RecordedOptionCodeChange'
                        Event       = $id
                        OrgUnit     = [string]$snapshot['orgUnit']
                        DataElement = $scope.DataElements[$dataElement].Code
                        OldCode     = $value
                        NewCode     = $map[$value]
                        Done        = $false
                    })
            }
            if ($newValue.Count -eq 0) { continue }
            # 2.40.12 turns a status VISITED into ACTIVE before it validates or writes an event
            # (EventStatusPreProcessor), so the update would change the status, and it clears the completion date and
            # user of every event it updates whose status is not COMPLETED (EventTrackerConverterService.from,
            # 244-247). It clears storedBy and the assigned user of every event it updates
            # ($script:NeoIPCEventClearedField). Every event that would lose something by it is named before any import,
            # without the accounts ($script:NeoIPCEventAccountFields), but for a storedBy whose loss the caller accepts.
            $status = [string]$snapshot['status']
            $completion = @(foreach ($field in 'completedAt', 'completedBy') {
                    if ([string]::IsNullOrEmpty([string]$snapshot[$field])) { continue }
                    if ($script:NeoIPCEventAccountFields -ccontains $field) { $field } else { "$field `"$($snapshot[$field])`"" }
                })
            $refused = $false
            if ($status -ceq 'VISITED') { $visited.Add($id); $refused = $true }
            if ($status -cne 'COMPLETED' -and $completion.Count -gt 0) { $cleared.Add("$id ($status; $($completion -join ', '))"); $refused = $true }
            $lost = Get-NeoIPCEventClearedProblem -Snapshot $snapshot
            if ($lost -ccontains 'StoredBy') { $others.Add($id); if (-not $AcceptClearedStoredBy) { $refused = $true } }
            if ($lost -ccontains 'OnlyStoredBy') { $unnamed.Add($id); $refused = $true }
            if ($lost -ccontains 'AssignedUser') { $assigned.Add($id); $refused = $true }
            if ($refused) { continue }
            $plan.Add([pscustomobject]@{ Id = $id; Snapshot = $snapshot; NewValue = $newValue; Steps = $eventSteps.ToArray()
                    Payload = (New-NeoIPCEventUpdatePayload -Snapshot $snapshot -NewValue $newValue) })
            $steps.AddRange($eventSteps)
        }
        $unaccepted = @(if (-not $AcceptClearedStoredBy) { $others })
        if ($visited.Count -gt 0 -or $cleared.Count -gt 0 -or $unaccepted.Count -gt 0 -or $unnamed.Count -gt 0 -or $assigned.Count -gt 0) {
            $reasons = @(
                if ($visited.Count -gt 0) {
                    "$($visited.Count) of the events to rewrite $(if ($visited.Count -eq 1) { 'is' } else { 'are' }) stored as VISITED, which DHIS2 would store as ACTIVE on any update, so the rewrite would change their status:`n$(@($visited | ForEach-Object { "  $_" }) -join "`n")"
                }
                if ($cleared.Count -gt 0) {
                    "$($cleared.Count) of the events to rewrite $(if ($cleared.Count -eq 1) { 'is' } else { 'are' }) not completed but $(if ($cleared.Count -eq 1) { 'holds' } else { 'hold' }) a completion date (completedAt) or user (completedBy), which DHIS2 would clear on any update of an event that is not completed:`n$(@($cleared | ForEach-Object { "  $_" }) -join "`n")"
                }
                if ($unaccepted.Count -gt 0) {
                    "$($unaccepted.Count) of the events to rewrite $(if ($unaccepted.Count -eq 1) { 'holds' } else { 'hold' }) in storedBy another account than that of the creator (createdBy). DHIS2 would clear storedBy on any update, and with it the account of the event's last full save, such as its completion; createdBy stays. -AcceptClearedStoredBy accepts that loss. completedBy then keeps the account where it names the same one, and elsewhere only a backup from before the run does, which this command neither makes nor checks:`n$(@($unaccepted | ForEach-Object { "  $_" }) -join "`n")"
                }
                if ($unnamed.Count -gt 0) {
                    "$($unnamed.Count) of the events to rewrite $(if ($unnamed.Count -eq 1) { 'holds' } else { 'hold' }) a storedBy and no username of its creator (createdBy), so that the two accounts cannot be compared. DHIS2 would clear storedBy on any update, which may be the only word on who entered the event:`n$(@($unnamed | ForEach-Object { "  $_" }) -join "`n")"
                }
                if ($assigned.Count -gt 0) {
                    "$($assigned.Count) of the events to rewrite $(if ($assigned.Count -eq 1) { 'has' } else { 'have' }) an assigned user (assignedUser), whom DHIS2 would clear on this update:`n$(@($assigned | ForEach-Object { "  $_" }) -join "`n")"
                }
            )
            & $stop 'Refused' "On ${target}, the rewrite would change more of some events than their values, so nothing was validated or written:`n$($reasons -join "`n")" InvalidData
        }
        if ($plan.Count -eq 0) {
            Write-Host "On ${target}, no value of $($elementCodes -join ', ') holds an old code of the map, so there is nothing to rewrite."
            return
        }
        $stored = @($plan | Where-Object { -not [string]::IsNullOrEmpty([string]$_.Snapshot[$script:NeoIPCEventClearedField]) }).Count
        if ($stored -gt 0) {
            $loss = if ($others.Count -eq 0) { 'createdBy names the same account in each and stays.' }
            else { "createdBy stays. In $($others.Count) of them it names another account than storedBy, whose loss -AcceptClearedStoredBy accepts. completedBy keeps it where it names the same account. Elsewhere the event does not say it any more, so go on only with a backup from before this run that you know can be restored: this command neither makes one nor checks it." }
            Write-Host "On ${target}, DHIS2 clears an event's storedBy, the account of its last full save, on every update. $stored of the $($plan.Count) events to rewrite $(if ($stored -eq 1) { 'holds' } else { 'hold' }) one; $loss"
        }
        $size = $script:NeoIPCRecordedOptionCodeUpdateChunkSize
        $chunks = [System.Collections.Generic.List[object[]]]::new()
        for ($i = 0; $i -lt $plan.Count; $i += $size) { $chunks.Add($plan.GetRange($i, [Math]::Min($size, $plan.Count - $i)).ToArray()) }
        # UPDATE refuses an event that does not exist rather than creating it (E1032). skipSideEffects leaves out what an
        # import triggers after its commit, such as the notifications of program rules (2.40.12
        # DefaultTrackerImportService.commitBundle:241-249). The validation leaves the program rules on, so that where
        # DHIS2 evaluates them, a rule's error refuses an event before any write; they then check the whole event, since
        # the rule engine and both mandatory checks merge the stored data values into the payload's
        # (EventTrackerConverterService.fromForRuleEngine; ValidationUtils.validateMandatoryDataValue, which
        # DataValuesValidator and SetMandatoryFieldExecutor call). 2.40.12 evaluates none of NEOIPC_CORE's rules, in a
        # validation or a commit, whether or not a request asks it to skip them.
        # The commit skips them (skipRuleEngine, RequestParams:74; DefaultTrackerImportService.validate:145), since an
        # ASSIGN rule's value would otherwise be written beside the changed ones, without the user who stored the value
        # (AssignDataValueExecutor), such as the patient days of every completed Surveillance-End event. Never
        # validationMode: a superuser's SKIP would bypass every check DHIS2 makes.
        $newQuery = {
            param([string]$ImportMode)
            $query = [System.Collections.Hashtable]::new($ordinal)
            $query['async'] = 'false'
            $query['importStrategy'] = 'UPDATE'
            $query['atomicMode'] = 'ALL'
            $query['importMode'] = $ImportMode
            $query['reportMode'] = 'FULL'
            $query['skipSideEffects'] = 'true'
            if ($ImportMode -ceq 'COMMIT') { $query['skipRuleEngine'] = 'true' }
            $query
        }
        $newBody = { param([object[]]$Chunk) ConvertTo-Json -Depth 100 -Compress -InputObject @{ events = @($Chunk | ForEach-Object { $_.Payload }) } }
        $describe = { param([object[]]$Chunk) "the $($Chunk.Count) $(if ($Chunk.Count -eq 1) { 'event' } else { 'events' }) from $($Chunk[0].Id)" }

        # ---- 6. DHIS2's validation of every change, before the question ----------------------------------------------
        $refusals = [System.Collections.Generic.List[string]]::new()
        # The events refused, apart from the refusals themselves: one event can draw several error reports, and a
        # refusal that names no event refuses its whole request.
        $refusedEvents = [System.Collections.Generic.HashSet[string]]::new($ordinal)
        foreach ($chunk in $chunks) {
            $ids = [string[]]@($chunk | ForEach-Object { $_.Id })
            $earlier = if ($refusals.Count -gt 0) { "`nDHIS2's validation refused these changes before:`n$($refusals -join "`n")" } else { '' }
            try { $answer = Invoke-NeoIPCDhis2Post @endpoint -Path 'api/tracker' -Body (& $newBody $chunk) -QueryParameters (& $newQuery 'VALIDATE') -Confirm:$false -WhatIf:$false }
            catch { & $stop 'ValidationFailed' "On ${target}, the validation of $(& $describe $chunk) failed before any write, so nothing was written: $($_.Exception.Message)$earlier" ConnectionError }
            $report = ConvertFrom-NeoIPCTrackerEventImportResponse -StatusCode $answer.StatusCode -Body $answer.Body -EventId $ids
            if (-not $report.IsReport) {
                & $stop 'ValidationFailed' "On ${target}, DHIS2 answered the validation of $(& $describe $chunk) with HTTP $($report.HttpStatusCode) and no import report of its own$(if ($report.Message) { " ($($report.Message))" }), so nothing was written.$earlier" InvalidResult
            }
            if ($report.Foreign.Count -gt 0 -or $report.Reported.Count -gt 0) {
                & $stop 'ValidationFailed' "On ${target}, DHIS2's report on the validation of $(& $describe $chunk) names events as written or names events the request did not carry ($(@($report.Reported) + @($report.Foreign) -join ', ')). Check them before anything else.$earlier" InvalidResult
            }
            foreach ($er in $report.Errors) {
                $refusals.Add("  $(if ($er.Uid) { $er.Uid } else { & $describe $chunk }): $($er.Message)$(if ($er.ErrorCode) { " ($($er.ErrorCode))" })")
                if ($er.Uid) { $null = $refusedEvents.Add($er.Uid) } else { $refusedEvents.UnionWith($ids) }
            }
            # E1308 announces a value an ASSIGN rule would set, which the commit, running no rule, does not set. Every
            # other warning is a check that DHIS2 accepts, a program rule's warning, which the operator sees. In the
            # validation the ASSIGN rule's value is also added to the event and validated against its data element
            # (2.40.12 EventRuleEngineValidator: all(ruleEngineValidator, new DataValuesValidator())), so an error such
            # as E1302 may name a data element the payload does not carry, which the commit, running no rule, would
            # not raise. That stop fails safe: such an event, for example a Surveillance-End event dated before its
            # enrolment, whose computed patient days are negative, needs a correction by hand.
            foreach ($w in $report.Warnings) {
                if ($w.WarningCode -ceq 'E1308') { continue }
                Write-Warning "On ${target}, DHIS2's validation warns of $(if ($w.Uid) { "the event $($w.Uid)" } else { & $describe $chunk })$(if ($w.WarningCode) { " ($($w.WarningCode))" }): $($w.Message) DHIS2 accepts the change, so the rewrite goes on."
            }
            if ($report.Status -ceq 'ERROR' -and $report.Errors.Count -eq 0) {
                $refusals.Add("  $(& $describe $chunk): $(if ($report.Message) { $report.Message } else { 'an error without error reports' })")
                $refusedEvents.UnionWith($ids)
            }
        }
        if ($refusals.Count -gt 0) {
            $refusedCount = $refusedEvents.Count
            & $stop 'Refused' "On ${target}, DHIS2's validation refuses the changes of $refusedCount $(if ($refusedCount -eq 1) { 'event' } else { 'events' }), so nothing was written:`n$($refusals -join "`n")" InvalidData
        }

        # ---- 7. the question -----------------------------------------------------------------------------------------
        $pairs = [System.Collections.Specialized.OrderedDictionary]::new($ordinal)
        foreach ($s in $steps) { $pair = "$($s.OldCode) to $($s.NewCode)"; if (-not $pairs.Contains($pair)) { $pairs[$pair] = 0 }; $pairs[$pair]++ }
        $listing = @(foreach ($pair in $pairs.Keys) { "  ${pair}: $($pairs[$pair]) $(if ($pairs[$pair] -eq 1) { 'value' } else { 'values' })" }) -join "`n"
        $summary = "$($steps.Count) $(if ($steps.Count -eq 1) { 'value' } else { 'values' }) in $($plan.Count) $(if ($plan.Count -eq 1) { 'event' } else { 'events' })"
        # A host that cannot present the question (one run with -NonInteractive or with its input closed) raises an
        # exception, which the catch carries to one terminating error here, before any write, saying how to write without
        # asking. -WhatIf and a No answer return $false and write nothing; -Confirm:$false answers Yes.
        $confirmed = $true
        try {
            $confirmed = $PSCmdlet.ShouldProcess("On ${target}, rewriting ${summary}:`n$listing", "Rewrite $summary on ${target}?`n$listing", 'Rewriting recorded option codes')
        }
        catch {
            $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new(
                    [System.InvalidOperationException]::new("PowerShell could not ask to confirm the writes on ${target}, so nothing was written: give -Confirm:`$false to write without asking.", $_.Exception),
                    'NeoIPCConfirmationUnavailable', 'InvalidOperation', $target))
        }
        if (-not $confirmed) {
            $steps
            return
        }

        # ---- 8. the writes, each request read back -------------------------------------------------------------------
        $done = 0
        $unchanged = [System.Collections.Generic.Dictionary[string, string]]::new($ordinal)
        foreach ($chunk in $chunks) {
            $ids = [string[]]@($chunk | ForEach-Object { $_.Id })
            $before = "On ${target}, $done of $($steps.Count) values were rewritten and read back before the request for $(& $describe $chunk), and nothing of that request was written"
            # The payload echoes step 5's read, and the read-back compares with it, so an edit made since that read would
            # be set back unseen. Reading the request's events again directly before it narrows that window to the
            # moment between this read and the write.
            try { $current = Get-NeoIPCEventSnapshot -Endpoint $endpoint -ProgramId $scope.ProgramId -EventId $ids }
            catch { & $stop 'WriteFailed' "${before}, since reading its events again before it failed: $($_.Exception.Message)" InvalidResult }
            $edited = @(foreach ($entry in $chunk) {
                    foreach ($d in (Compare-NeoIPCEventSnapshot -Before $entry.Snapshot -After $current[$entry.Id] -NewValue $unchanged)) { "  $($entry.Id): $d" }
                })
            if ($edited.Count -gt 0) {
                & $stop 'WriteFailed' "${before}, since reading its events again before it found what changed since step 5's read, which the write would set back:`n$($edited -join "`n")`nRun the call again once no one enters data; it reads the instance afresh." InvalidResult
            }
            # What DHIS2's answer leaves open, $null once it reports every event as written. Only an error report proves that
            # nothing was written: 2.40.12 answers an exception with the status ERROR and a message alone
            # (ImportReport.withError), and the one it throws while it updates the patients' lastUpdated comes after the
            # events' own transaction has committed (DefaultTrackerImportService.importTracker: commit, then
            # postCommit).
            $doubt = $null
            $refused = $null
            $warned = @()
            # Without a report of its own, DHIS2 may still be at the request: 2.40.12 imports in the request's thread
            # (TrackerImportController.syncPostJsonTracker), which goes on when a proxy, or this call, has given up on the
            # answer.
            $running = $false
            try {
                $answer = Invoke-NeoIPCDhis2Post @endpoint -Path 'api/tracker' -Body (& $newBody $chunk) -QueryParameters (& $newQuery 'COMMIT') -Confirm:$false
                $report = ConvertFrom-NeoIPCTrackerEventImportResponse -StatusCode $answer.StatusCode -Body $answer.Body -EventId $ids
                $written = [System.Collections.Generic.HashSet[string]]::new([string[]]$report.Reported, $ordinal)
                if (-not $report.IsReport) {
                    $running = $true
                    $doubt = "The write was answered with HTTP $($report.HttpStatusCode) and no import report of DHIS2's own$(if ($report.Message) { " ($($report.Message))" })"
                }
                elseif ($report.Foreign.Count -gt 0) { $doubt = "DHIS2's report names events the request did not carry ($($report.Foreign -join ', '))" }
                elseif ($report.Errors.Count -gt 0) {
                    $refused = "DHIS2 refused the request: $(@(@($report.Errors | ForEach-Object { "$($_.Uid) $($_.Message) ($($_.ErrorCode))" }) + @($report.Message) | Where-Object { $_ }) -join '; ')"
                }
                elseif ($report.Status -cne 'OK') { $doubt = "DHIS2 ended the request with the status $($report.Status) and no error report$(if ($report.Message) { " ($($report.Message))" })" }
                elseif ($written.Count -ne $ids.Count) { $doubt = "DHIS2's report lists $($written.Count) of the $($ids.Count) events as written" }
                # A commit runs no program rule, and 2.40.12 raises no other warning for these updates (E1119 is for notes
                # and E1120 for an assigned user, neither of which the payload carries), so any warning is one the rewrite
                # did not foresee.
                $warned = @($report.Warnings | ForEach-Object { "  $(if ($_.Uid) { $_.Uid } else { & $describe $chunk }): $($_.Message)$(if ($_.WarningCode) { " ($($_.WarningCode))" })" })
            }
            catch {
                $running = $true
                $doubt = "The request drew no answer that could be read: $($_.Exception.Message)"
            }
            if ($refused) {
                & $stop 'WriteFailed' "On ${target}, $done of $($steps.Count) values were rewritten and read back before the request for $(& $describe $chunk) failed, of which nothing was written; run the call again to rewrite the rest, which it reads afresh: $refused" InvalidResult
            }
            # Every event is read back whatever DHIS2 answered, each on its own, so that a read that fails hides no other.
            # A later run reads only events that still hold an old code, so what is not found here is found by none.
            $differences = [System.Collections.Generic.List[string]]::new()
            $unread = [System.Collections.Generic.List[string]]::new()
            $pending = [System.Collections.Generic.List[string]]::new()
            $untouched = 0
            foreach ($entry in $chunk) {
                $named = "  $($entry.Id) ($(@($entry.Steps | ForEach-Object { "$($_.DataElement): $($_.OldCode) to $($_.NewCode)" }) -join ', '))"
                try { $after = (Get-NeoIPCEventSnapshot -Endpoint $endpoint -ProgramId $scope.ProgramId -EventId $entry.Id)[$entry.Id] }
                catch { $unread.Add("${named}: $($_.Exception.Message)"); continue }
                $differs = @(foreach ($d in (Compare-NeoIPCEventSnapshot -Before $entry.Snapshot -After $after -NewValue $entry.NewValue -AcceptCleared)) { $d })
                if ($differs.Count -eq 0) { foreach ($s in $entry.Steps) { $s.Done = $true; $done++ } }
                elseif ($doubt -and @(foreach ($d in (Compare-NeoIPCEventSnapshot -Before $entry.Snapshot -After $after -NewValue $unchanged)) { $d }).Count -eq 0) {
                    if ($running) { $pending.Add($named) } else { $untouched++ }
                }
                else {
                    # Of an event that is not as the rewrite should have left it, a storedBy that is gone is named as well,
                    # since somebody now compares the event with the backup.
                    foreach ($d in (Compare-NeoIPCEventSnapshot -Before $entry.Snapshot -After $after -NewValue $entry.NewValue)) { $differences.Add("  $($entry.Id): $d") }
                }
            }
            $found = @(
                if ($doubt) { $doubt }
                if ($warned.Count -gt 0) { "DHIS2's report warned of what the rewrite did not foresee:`n$($warned -join "`n")" }
                if ($differences.Count -gt 0) { "Reading its events back found what the rewrite should have left as it was, or did not rewrite:`n$($differences -join "`n")" }
                if ($unread.Count -gt 0) { "DHIS2 may have written these events, and they could not be read back. Look whether each holds its new code, and compare the rest of it with the backup:`n$($unread -join "`n")" }
                if ($pending.Count -gt 0) { "These events hold what they held before, but DHIS2 may still be writing them, since it carries an import to its end even when its answer reaches no one. Make sure that the import has ended, for example by restarting DHIS2. Then run the call again with -WhatIf: an event below that it no longer lists was written after all, so compare the rest of it with the backup:`n$($pending -join "`n")" }
                if ($untouched -gt 0) { "$untouched of its $($ids.Count) events hold what they held before, so nothing was written of them." }
                elseif ($doubt -and $differences.Count -eq 0 -and $unread.Count -eq 0 -and $pending.Count -eq 0) { 'Reading its events back shows each as the rewrite should have left it.' }
            )
            if ($found.Count -gt 0) {
                $advice = "$(if ($warned.Count -gt 0 -or $differences.Count -gt 0 -or $unread.Count -gt 0 -or $pending.Count -gt 0) { 'Settle by hand what is listed here first, since a later run reads only events that still hold an old code. Then run' } else { 'Run' }) the call again to rewrite the rest, which it reads afresh."
                & $stop 'WriteFailed' "On ${target}, $done of $($steps.Count) values were rewritten and read back when the request for $(& $describe $chunk) stopped the run.`n$($found -join "`n")`n$advice" InvalidResult
            }
        }
    }
    catch { $PSCmdlet.ThrowTerminatingError($_) }

    Write-Host "On ${target}, rewrote and read back $summary."
    $steps
}

<#
.SYNOPSIS
Delete options that no option set lists from a DHIS2 instance, once nothing names them and no NeoIPC Surveillance
record carries their codes.

.DESCRIPTION
Deletes options by their codes, each an option that no option set lists, as an option is left behind when its set
drops it: a deployment does not delete single options. An option is deleted only when nothing would change with it but
the option itself.

A run:

  1. stops unless the account is a superuser (authority ALL), before any other read, since only an account with ALL
     reads every org unit's records here;
  2. stops on a DHIS2 release it is not verified on, unless -AllowUnverifiedVersion is given;
  3. reads the options whose code equals each code given, compared exactly, and every option set, option group, and
     program rule action;
  4. reads every value recorded in the events of every NEOIPC_CORE stage and in the program's patients, in every org
     unit, as Find-NeoIPCUnresolvedOptionValue reads them, whatever its data element or attribute: one that has left its
     stage or lost its option set keeps the codes recorded under it. Where the audit only warns that DHIS2's list of the
     patients has a gap, it stops. DHIS2 returns no value of an attribute that belongs to no tracked-entity type and no
     program, so such a value is not seen;
  5. stops before any delete, naming every problem, when:
       a. a code is the code of no option, or of more than one;
       b. an option belongs to an option set, by its own reference to the set or in the set's list of options;
       c. a program rule action names an option, since DHIS2's database then refuses the delete
          (fk_programruleaction_option);
       d. an option group lists an option, since DHIS2 would drop the option from the group without a word, changing
          a group a deployment may own;
       e. a recorded value carries a code, compared ignoring case: DHIS2's import compares option codes ignoring case
          (E1125), so it took such a value for the option while a set listed it. A value that equals the code by chance
          counts as well, such as a number under a data element that never had an option set, since nothing tells the
          two apart;
  6. writes the options to the host and asks once, its impact being High;
  7. deletes the options one by one (DELETE api/options/{id}) and reads each back, which must answer HTTP 404: DHIS2
     runs the delete as a metadata import and answers HTTP 200 also when the import deleted nothing.

-WhatIf runs steps 1 to 5 and returns every option as WouldDelete. A run stops at the first delete that fails or that
the read-back does not show as gone, naming the options deleted before it; a code whose option is gone is the code of no
option and stops a later run, so run it again with the codes it names as not deleted yet. The read-back decides also
when the delete itself failed or drew no answer; a 404 then counts only if DHIS2's list of the options lacks the option
too, since a proxy can answer 404 as well. Where it tells nothing either (another status than 200 or 404, or no answer),
the code is left out of them, and the error says where to look.

Soft-deleted records are not read, nor is a patient whose every NEOIPC_CORE enrolment was deleted, and a value only they
carry does not stop a delete.

.PARAMETER Auth
Credentials, as returned by Resolve-NeoIPCAuth, of a superuser.

.PARAMETER Hostname
The DHIS2 host. Mandatory, with no default, so that a deletion always names its target.

.PARAMETER Scheme
http or https. Default https.

.PARAMETER Port
The DHIS2 port. Default: the scheme's.

.PARAMETER Code
The codes of the options to delete, compared exactly, each the code of one option that no option set lists, such as
'Doxycilin', 'Metacylin'.

.PARAMETER AllowUnverifiedVersion
Deletes on a DHIS2 release the cmdlet is not verified on, after a warning. The checks and the delete rely on DHIS2
behaviour read in the source of 2.40.12 and 2.41.11; on both, runs against local instances with synthetic records also
deleted an option, and refused one that a set lists, one that a group lists, and one whose code a record carries. A
later patch of one of these lines counts as verified, and any other release stops the run before an option is read.

.PARAMETER WhatIf
Reads the instance and runs every check, and returns every option as WouldDelete without deleting one. When a check
fails, it stops as a run does, naming the problems.

.PARAMETER Confirm
Asks once, listing the options; -Confirm:$false deletes without asking.

.OUTPUTS
NeoIPC.UnlistedOptionRemoval. One record per code given: Code, Option (the option's UID), Name, and Outcome: Deleted
(deleted and read back as gone), WouldDelete (under -WhatIf), or Declined (the question was answered No).

.EXAMPLE
Remove-NeoIPCUnlistedOption -Auth $auth -Hostname dhis2.example.org -Code 'Doxycilin', 'Metacylin', 'Piperacillin', 'AEN', 'ACI' -WhatIf

Checks that the five options may be deleted, and lists them without deleting one.
#>
function Remove-NeoIPCUnlistedOption {
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    [OutputType('NeoIPC.UnlistedOptionRemoval')]
    param(
        [Parameter(Mandatory)][hashtable]$Auth,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Hostname,
        [string]$Scheme = 'https',
        [Nullable[int]]$Port = $null,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string[]]$Code,
        [switch]$AllowUnverifiedVersion
    )

    # Everything runs under Stop, so that a failure ends the call whatever the caller's preference.
    $ErrorActionPreference = 'Stop'
    $ordinal = [System.StringComparer]::Ordinal
    try {
        $Hostname = Resolve-NeoIPCDhis2Hostname -Hostname $Hostname
        $target = Get-NeoIPCDhis2BaseUrl -Scheme $Scheme -Hostname $Hostname -Port $Port
        $endpoint = @{ Auth = $Auth; Scheme = $Scheme; Hostname = $Hostname }
        if ($null -ne $Port) { $endpoint['Port'] = $Port }
        $stop = {
            param([string]$ErrorId, [string]$Message, [System.Management.Automation.ErrorCategory]$Category)
            $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new(
                    [System.InvalidOperationException]::new($Message), "NeoIPCUnlistedOption$ErrorId", $Category, $target))
        }
        $codes = Get-NeoIPCDistinctValue -Value $Code

        # ---- 1. the account, before any other read -------------------------------------------------------------------
        $me = Invoke-NeoIPCDhis2Get @endpoint -Path 'api/me' -Fields 'authorities' -AsHashtable -Confirm:$false -WhatIf:$false
        if (-not ($me -is [System.Collections.IDictionary] -and @($me['authorities']) -ccontains 'ALL')) {
            & $stop 'NotSuperuser' "The account is no superuser on ${target}: checking that no NEOIPC_CORE record in any org unit carries the codes needs the authority ALL, so nothing was read or deleted." PermissionDenied
        }

        # ---- 2. the release ------------------------------------------------------------------------------------------
        $versionText = Get-NeoIPCDhis2VersionText -Endpoint $endpoint
        $releases = $script:NeoIPCUnlistedOptionRemovalVerifiedReleases
        if (-not (Test-NeoIPCVerifiedDhis2Version -Text $versionText -Release $releases)) {
            $detail = 'DHIS2 {0} on {1} is no release this deletion was verified on ({2}, or a later patch of one of their lines).' -f $versionText, $target, (($releases | ForEach-Object { "$_" }) -join ', ')
            if (-not $AllowUnverifiedVersion) { & $stop 'UnverifiedVersion' "$detail No option was read or deleted. Once the deletion has been checked on this release, pass -AllowUnverifiedVersion." InvalidOperation }
            Write-Warning "$detail Going on, as -AllowUnverifiedVersion asks."
        }
        $version = ConvertTo-NeoIPCDhis2Version -Text $versionText

        # ---- 3. the options, and what names them ---------------------------------------------------------------------
        $byCode = Get-NeoIPCOptionByCode -Endpoint $endpoint -Code $codes
        $references = Get-NeoIPCOptionReference -Endpoint $endpoint -OptionId @(foreach ($c in $codes) { foreach ($o in $byCode[$c]) { [string]$o['id'] } })

        # ---- 4. the recorded values ----------------------------------------------------------------------------------
        # Every value of every stage, not only those of the option-set elements: a data element that has left its stage or
        # lost its option set keeps the codes recorded under it.
        $scope = Get-NeoIPCOptionValueScope -Endpoint $endpoint
        $events = Get-NeoIPCCompleteEventList -Endpoint $endpoint -Version $version -ProgramId $scope.ProgramId -ProgramStageId $scope.StageIds
        $patients = Get-NeoIPCCompleteTrackedEntityList -Endpoint $endpoint -Version $version -ProgramId $scope.ProgramId `
            -TrackedEntityId @($events | ForEach-Object { [string]$_['trackedEntity'] }) -StopOnGap
        $carried = [System.Collections.Generic.Dictionary[string, object]]::new($ordinal)
        foreach ($c in $codes) { $carried[$c] = [System.Collections.Generic.List[string]]::new() }
        $checked = 0
        foreach ($row in (Measure-NeoIPCRecordedOptionValue -Scope $scope -EventRecord $events -TrackedEntityRecord $patients -IgnoreCase -EveryElement)) {
            $checked += $row.Count
            foreach ($c in $codes) {
                if ([string]::Equals($row.Value, $c, [System.StringComparison]::OrdinalIgnoreCase)) {
                    $what = if ($row.Element.Source -ceq 'Event') { 'data element' } else { 'attribute' }
                    $which = if ($row.Element.Code) { $row.Element.Code }
                    elseif ($row.Element.Source -ceq 'Event') { "$($row.Element.Id), which is no option-set data element of NEOIPC_CORE's stages" }
                    else { "$($row.Element.Id), which is no option-set attribute of NEOIPC_CORE" }
                    $carried[$c].Add("$($row.Count) $(if ($row.Count -eq 1) { 'record carries' } else { 'records carry' }) it under the $what $which, compared ignoring case")
                }
            }
        }

        # ---- 5. what may not be deleted ------------------------------------------------------------------------------
        $problems = [System.Collections.Generic.List[string]]::new()
        $removals = [System.Collections.Generic.List[object]]::new()
        foreach ($c in $codes) {
            $before = $problems.Count
            $options = @($byCode[$c])
            if ($options.Count -eq 0) { $problems.Add("'$c' is the code of no option") }
            elseif ($options.Count -gt 1) { $problems.Add("'$c' is the code of $($options.Count) options ($(@($options | ForEach-Object { $_['id'] }) -join ', ')), so it names none of them alone") }
            else {
                $id = [string]$options[0]['id']
                $named = "the option '$c' ($id)"
                $ref = $references[$id]
                $own = $options[0]['optionSet']
                $sets = Get-NeoIPCDistinctValue -Value (@(if ($own -is [System.Collections.IDictionary]) { if ($own['code']) { [string]$own['code'] } else { [string]$own['id'] } }) + @($ref.OptionSets))
                if ($sets.Count -gt 0) { $problems.Add("$named belongs to the option set $($sets -join ', '), and only an option no set lists is deleted here") }
                if ($ref.RuleActions.Count -gt 0) { $problems.Add("$named is the option of the program rule action $($ref.RuleActions -join ', '), and DHIS2's database refuses to delete an option a rule action names") }
                if ($ref.OptionGroups.Count -gt 0) { $problems.Add("$named is listed by the option group $($ref.OptionGroups -join ', '), from which DHIS2 would drop it without a word") }
            }
            foreach ($line in $carried[$c]) { $problems.Add("'$c' is carried by recorded values: $line") }
            if ($problems.Count -eq $before) {
                $removals.Add([pscustomobject]@{
                        PSTypeName = 'NeoIPC.UnlistedOptionRemoval'
                        Code       = $c
                        Option     = [string]$options[0]['id']
                        Name       = [string]$options[0]['name']
                        Outcome    = 'WouldDelete'
                    })
            }
        }
        if ($problems.Count -gt 0) {
            & $stop 'Refused' "On ${target}, the options cannot be deleted, so none was:`n$(@($problems | ForEach-Object { "  $_" }) -join "`n")" InvalidData
        }

        # ---- 6. the question -----------------------------------------------------------------------------------------
        $summary = "$($removals.Count) $(if ($removals.Count -eq 1) { 'option' } else { 'options' })"
        $listing = @($removals | ForEach-Object { "  $($_.Code) ($($_.Option)) $($_.Name)" }) -join "`n"
        Write-Host "On ${target}, no option set, option group, or program rule action names these $summary, and none of the $checked recorded values read in $($events.Count) events and $($patients.Count) patients carries their codes:`n$listing"
        # A host that cannot present the question (one run with -NonInteractive or with its input closed) raises an
        # exception, which the catch carries to one terminating error here, before any delete, saying how to delete
        # without asking. -WhatIf and a No answer return $false and delete nothing; -Confirm:$false answers Yes.
        $confirmed = $true
        try {
            $confirmed = $PSCmdlet.ShouldProcess("On ${target}, deleting ${summary}:`n$listing", "Delete $summary on ${target}?`n$listing", 'Deleting options no option set lists')
        }
        catch {
            $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new(
                    [System.InvalidOperationException]::new("PowerShell could not ask to confirm the deletes on ${target}, so nothing was deleted: give -Confirm:`$false to delete without asking.", $_.Exception),
                    'NeoIPCConfirmationUnavailable', 'InvalidOperation', $target))
        }
        if (-not $confirmed) {
            if (-not $WhatIfPreference) { foreach ($r in $removals) { $r.Outcome = 'Declined' } }
            $removals
            return
        }

        # ---- 7. the deletes, each read back --------------------------------------------------------------------------
        $deleted = [System.Collections.Generic.List[string]]::new()
        foreach ($r in $removals) {
            $path = "api/options/$($r.Option)"
            # The option is read back whatever came of the delete, since an answer that never arrived says nothing of what
            # DHIS2 did. An option that is gone is deleted; only one that is still there goes into the next run, which a
            # code that names no option would stop before it deletes any of the rest.
            $refusal = $null
            try { Assert-NeoIPCDhis2WriteOk -Response (Invoke-NeoIPCDhis2Delete @endpoint -Path $path -AllowUnencrypted -AsResponse -Confirm:$false) -Path $path -Auth $Auth -Method 'DELETE' }
            catch { $refusal = $_.Exception.Message }
            $status = $null
            $unread = $null
            try { $status = Get-NeoIPCDhis2StatusCode @endpoint -Path $path }
            catch { $unread = "could not be done ($($_.Exception.Message))" }
            if ($null -eq $unread -and $status -ne 404 -and -not ($status -ge 200 -and $status -lt 300)) { $unread = "answered HTTP $status" }
            # After a delete that failed, a 404 can also be that of a proxy, or of a server on which DHIS2 is not running, so
            # DHIS2's own list of the options decides.
            if ($refusal -and $status -eq 404) {
                try { if (@((Get-NeoIPCOptionByCode -Endpoint $endpoint -Code $r.Code)[$r.Code]).Count -gt 0) { $status = 200 } }
                catch { $unread = "answered HTTP 404, and DHIS2's list of the options could not be read ($($_.Exception.Message))" }
            }
            $failure = if ($unread) { "$(if ($refusal) { "$refusal; and " })reading the option back $unread, which proves neither that it is gone nor that it is there" }
            elseif ($status -ne 404) { if ($refusal) { $refusal } else { 'DHIS2 answered the delete with success, but reading the option back still finds it' } }
            if ($failure) {
                $left = @($removals | Where-Object { -not $deleted.Contains($_.Code) -and -not ($unread -and $_.Code -ceq $r.Code) } | ForEach-Object { "'$($_.Code)'" }) -join ', '
                $next = @(
                    if ($unread) { "$(if ($refusal) { 'The option may be gone' } else { 'DHIS2 answered the delete with success, so the option is probably gone' }). Look whether DHIS2 still lists it, at api/options?filter=id:eq:$($r.Option), before you name its code again." }
                    if ($left) { "Run the call again with the codes not deleted yet ($left), which it checks afresh." }
                ) -join ' '
                & $stop 'DeleteFailed' "On ${target}, $($deleted.Count) of $summary $(if ($deleted.Count -eq 1) { 'was' } else { 'were' }) deleted and read back as gone$(if ($deleted.Count -gt 0) { " ($($deleted -join ', '))" }) before the delete of the option '$($r.Code)' ($($r.Option)) failed: $failure. $next" InvalidResult
            }
            $r.Outcome = 'Deleted'
            $deleted.Add($r.Code)
        }
    }
    catch { $PSCmdlet.ThrowTerminatingError($_) }

    Write-Host "On ${target}, deleted and read back as gone $summary."
    $removals
}
