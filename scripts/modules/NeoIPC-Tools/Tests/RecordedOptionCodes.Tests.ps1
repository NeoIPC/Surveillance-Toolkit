#Requires -Version 7.6

<#
.SYNOPSIS
    Pester tests for the cmdlets that check and correct recorded option codes, and the reader they share.

.DESCRIPTION
    Covers Private/RecordedOptionCodes.ps1 (the metadata scope, the complete read of NEOIPC_CORE's events and tracked
    entities, the tally of recorded values, the event update, and the reads of options and what names them) and
    Public/RecordedOptionCodes.ps1.

    The tests run against a small in-memory DHIS2 that models what the source of 2.40.12, 2.41.11, 2.42.7, and 2.43.3
    says of the tracker reads the reader makes: the parameter names each version reads (2.40: ouMode, event and
    trackedEntity joined with ';', the list under 'instances'; 2.41 and later: orgUnitMode, events and trackedEntities
    joined with ','); the org-unit modes, of which ACCESSIBLE and CAPTURE keep the records owned within the account's
    data-capture org units and ALL keeps every record; on 2.40, a tracked-entity read with a program that keeps only
    patients owned within the data-capture org units whatever the mode, a tracked-entity read that needs a program, a
    type, or UIDs, and an enrolment read joined to the program owner; from 2.41, reads with a program that reach only
    patients with an owner; the orders (2.40's events by UID when asked, its enrolments by UID when asked, and 2.41's
    and later's records by primary key, newest first); pages of page and pageSize; and soft-deleted records, which no
    read returns. Every tracker read, of a list or of one event, returns only the fields it names, and of a field with
    a nested selection, such as dataValues[dataElement,value,storedBy], only the nested fields named, as DHIS2's field
    filter does (Select-FakeField); a field whose value is null is left out, as DHIS2's JSON writer leaves out nulls.
    The metadata reads, of NEOIPC_CORE through api/metadata and of options, option sets, option groups, and program
    rule actions, apply the same filter to the fields they name. It can be told to miss a record in a paged read of
    whole records or in an inventory, to lose one on a read by UID, to ignore the program, the program stage, the UID
    list of a read by UID, the owner join of a read with a program, the page size, or the page, to return a record
    under a UID that is no DHIS2 UID, to answer a paged read without its list, to return an event without its
    dataValues or a tracked entity without its attributes, and to return an enrolment or an event without its
    trackedEntity, which a read must notice. Like the real helper, the GET mock returns nothing under an inherited
    -WhatIf, so a read that forgets -WhatIf:$false fails.

    For the rewrite it models 2.40.12's read of one event and its synchronous tracker import of event updates: the
    bare import report, HTTP 409 when its status is ERROR and 200 otherwise; the preprocessing that turns a payload's
    status VISITED into ACTIVE (EventStatusPreProcessor); a validation that lists no object report; program rules as its
    source has them, which run in a validation and in a commit alike unless the request sends skipRuleEngine=true,
    although 2.40.12 evaluates none of NEOIPC_CORE's own, so that these tests alone show what the rewrite does where
    rules are evaluated; and a commit that
    sets an event's fields from the payload, clearing one the payload leaves out, setting the status ACTIVE when it is
    missing, and clearing the completion date and user of an event whose status is not COMPLETED
    (EventTrackerConverterService.from), clears the event's own storedBy and its assigned user, which the import does not
    load of the stored event (ProgramStageInstanceMapper), and sets only the payload's values with the payload's
    storedBy. Its program
    rules are three it can be given: one that assigns a value to a data element of every completed event of a stage,
    warning E1308, refusing the event with E1302 when the value does not fit the data element's value type
    (EventRuleEngineValidator validates the values a rule added with DataValuesValidator), and having the commit add
    or overwrite the value without storedBy (AssignDataValueExecutor); one that refuses chosen events with an error
    E1300; and one that warns of chosen events with a warning E1300 (ValidationExecutor). It can also be told to
    refuse events in a validation, to warn of events in a commit, to answer a validation with a web message or a text,
    to fail a given commit, to keep an event's old values on a commit that reports it written, to change a field on a
    commit, which the read-back must notice, and to change a stored event while it validates it, as a user's edit
    between the read of step 5 and the write.

    For the delete of options no set lists it models the metadata reads as 2.40.12 and 2.41.11 answer them (options
    by a code filter with eq, which compares exactly, and every option set, option group, and program rule action)
    and an option's DELETE, which DHIS2 runs as a metadata import and answers with a web message: HTTP 200, also when
    the option stays, which it can be told to do, and HTTP 409 for a delete it can be told to refuse. It can be told
    to ignore the code filter, which the cmdlet must notice, and to answer the read-back of an option with another
    HTTP status than 200 or 404.

    Second runspaces of the scripted host (ScriptedHost.ps1) put the questions of the rewrite and of the delete to a
    host that answers Yes, No, or nothing.

    Self-contained: no live instance is needed and no API call is made.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/RecordedOptionCodes.Tests.ps1
#>

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '..') -Force

InModuleScope 'NeoIPC-Tools' {

    BeforeAll {
        $script:Auth = @{ AuthType = 'Basic' }
        $script:Host1 = 'dhis2.example.org'
        $script:Endpoint = @{ Auth = $script:Auth; Hostname = $script:Host1 }

        # An instance with NEOIPC_CORE, three stages (the admission's without an option-set data element), two
        # attributes (one with an option set), department A in the account's data-capture org units and department B
        # outside them, and records holding values that resolve, match only ignoring case, or match nothing.
        function New-FakeOptionInstance {
            param([string]$Version = '2.43.3')
            $ordinal = [System.StringComparer]::Ordinal
            $substances = @{ id = 'OsSubst0001'; code = 'NEOIPC_ANTIMICROBIAL_SUBSTANCES'; options = @(
                    @{ id = 'OpAmk000001'; code = 'AMK' }, @{ id = 'OpDox000001'; code = 'DOX' }) }
            $agents = @{ id = 'OsAgent0001'; code = 'NEOIPC_INFECTIOUS_AGENTS'; options = @(
                    @{ id = 'OpStaAur001'; code = 'STAAUR' }, @{ id = 'OpEscCol001'; code = 'ESCCOL' }) }
            $sex = @{ id = 'OsSex000001'; code = 'NEOIPC_SEX'; options = @(@{ id = 'OpMale00001'; code = 'M' }, @{ id = 'OpFemale001'; code = 'F' }) }
            $script:Fake = [pscustomobject]@{
                Version           = $Version
                Authorities       = @('ALL')
                ProgramId         = 'PrgCore0001'
                TypeId            = 'TetPatnt001'
                Capture           = [System.Collections.Generic.HashSet[string]]::new([string[]]@('OuDeptA0001'), $ordinal)
                Program           = @{
                    id                             = 'PrgCore0001'
                    code                           = 'NEOIPC_CORE'
                    programStages                  = @(
                        @{ id = 'StgAdm00001'; code = 'NEOIPC_ADMISSION'; programStageDataElements = @(@{ dataElement = @{ id = 'DeWeight001'; code = 'NEOIPC_ADMISSION_WEIGHT' } }) }
                        @{ id = 'StgBsi00001'; code = 'NEOIPC_BSI'; programStageDataElements = @(@{ dataElement = @{ id = 'DePath00001'; code = 'NEOIPC_BSI_PATHOGEN_1'; optionSet = $agents } }) }
                        @{ id = 'StgEnd00001'; code = 'NEOIPC_SURVEILLANCE_END'; programStageDataElements = @(
                                @{ dataElement = @{ id = 'DeSubst0001'; code = 'NEOIPC_SURVEILLANCE_END_AB_SUBST_01'; optionSet = $substances } }
                                @{ dataElement = @{ id = 'DeDays00001'; code = 'NEOIPC_SURVEILLANCE_END_AB_SUBST_01_DAYS' } }
                                @{ dataElement = @{ id = 'DePatDays01'; code = 'NEOIPC_SURVEILLANCE_END_PATIENT_DAYS' } }) }
                    )
                    programTrackedEntityAttributes = @(
                        @{ trackedEntityAttribute = @{ id = 'AtPatId0001'; code = 'NEOIPC_PATIENT_ID' } }
                        @{ trackedEntityAttribute = @{ id = 'AtSex000001'; code = 'NEOIPC_TEA_SEX'; optionSet = $sex } })
                }
                Patients          = [System.Collections.Generic.List[object]]::new()
                Events            = [System.Collections.Generic.List[object]]::new()
                Requests          = [System.Collections.Generic.List[object]]::new()
                HideFromPagedRead = [System.Collections.Generic.HashSet[string]]::new($ordinal)
                HideFromInventory = [System.Collections.Generic.HashSet[string]]::new($ordinal)
                LostOnReread      = [System.Collections.Generic.HashSet[string]]::new($ordinal)
                IgnoreProgram     = $false
                IgnoreStage       = $false
                IgnoreEventIds    = $false
                IgnoreTrackedEntityIds = $false
                IgnoreOwnerJoin   = $false
                IgnorePageSize    = $false
                IgnorePage        = $false
                # The records a list read returns under a UID that is no DHIS2 UID.
                MalformedUid      = [System.Collections.Generic.HashSet[string]]::new($ordinal)
                # The resource ('events' or 'trackedEntities') whose paged read is answered without its list.
                NoListKey         = $null
                # The events and tracked entities a list read returns without dataValues or attributes, and the events
                # and patients (by the patient's UID, for its enrolment) a list read returns without trackedEntity.
                OmitValueField    = [System.Collections.Generic.HashSet[string]]::new($ordinal)
                OmitTrackedEntity = [System.Collections.Generic.HashSet[string]]::new($ordinal)
                # The tracker imports: each request, with the warnings its report carried; the events a validation
                # refuses (UID to error code); the events a commit warns of (UID to warning code); an answer that is no
                # import report ('WebMessage' or 'Text') to a validation; the commit request (counted from 1) that
                # fails; the events whose values a commit keeps while reporting them written; the event whose
                # occurredAt a commit changes; and the edits made to stored events while a validation carries them (UID
                # to a script block given the stored event). The program rules: the one that assigns a value
                # (DataElement, Stage, Value, and optionally the data element's ValueType), or none; and the events a
                # rule refuses, or warns of (UID to the rule's message).
                Posts             = [System.Collections.Generic.List[object]]::new()
                Refuse            = [System.Collections.Hashtable]::new($ordinal)
                CommitWarning     = [System.Collections.Generic.Dictionary[string, string]]::new($ordinal)
                ValidateAnswer    = $null
                FailCommit        = 0
                KeepValueOnCommit = [System.Collections.Generic.HashSet[string]]::new($ordinal)
                AlterOnCommit     = $null
                EditOnValidate    = [System.Collections.Generic.Dictionary[string, scriptblock]]::new($ordinal)
                # What else an import does or answers: the changes a commit makes to a stored event beyond the payload
                # (UID to a script block given the stored event); a commit whose answer never arrives, although it
                # wrote; the events, by UID, whose read by itself fails once a commit was made; an answer to a
                # validation that is an ERROR without an error report; the events a report on a validation or a commit
                # names although the request did not carry them, or, on a validation, that it wrote; the events a commit
                # writes without its report listing them; the events a commit refuses although the validation took them
                # (UID to error code); and whether a commit is answered with a text rather than an import report.
                EditOnCommit      = [System.Collections.Generic.Dictionary[string, scriptblock]]::new($ordinal)
                LoseCommitAnswer  = $false
                FailReadAfterCommit = [System.Collections.Generic.HashSet[string]]::new($ordinal)
                ValidateThrows    = $false
                ForeignOnValidate = @()
                WrittenOnValidate = @()
                ForeignOnCommit   = @()
                UnlistedOnCommit  = [System.Collections.Generic.HashSet[string]]::new($ordinal)
                RefuseCommit      = [System.Collections.Generic.Dictionary[string, string]]::new($ordinal)
                CommitText        = $false
                # The largest page a list read answers with, whatever page size it asks for, or none.
                MaximumPageSize   = $null
                # The event a read of one event answers with instead of the one asked for (UID to UID).
                AnswerWithEvent   = [System.Collections.Generic.Dictionary[string, string]]::new($ordinal)
                # Where each request went: scheme, host, and port as the helpers were given them.
                Endpoints         = [System.Collections.Generic.List[string]]::new()
                Assign            = $null
                RuleError         = [System.Collections.Generic.Dictionary[string, string]]::new($ordinal)
                RuleWarning       = [System.Collections.Generic.Dictionary[string, string]]::new($ordinal)
                # The metadata of the option deletes: every option (those of the program's sets, each with its set,
                # and five that no set lists), every option set, option group, and program rule action; the
                # deletes made; the options whose delete DHIS2 answers with success while keeping them, or refuses
                # with HTTP 409; the answer to an option's delete as it stands (UID to answer), which deletes nothing;
                # the options whose read-back answers another status (UID to status); and whether a read of options by
                # code ignores its filter, or fails once a delete was made.
                Options           = [System.Collections.Generic.List[object]]::new()
                OptionSets        = [System.Collections.Generic.List[object]]::new()
                OptionGroups      = [System.Collections.Generic.List[object]]::new()
                RuleActions       = [System.Collections.Generic.List[object]]::new()
                Deletes           = [System.Collections.Generic.List[string]]::new()
                KeepOnDelete      = [System.Collections.Generic.HashSet[string]]::new($ordinal)
                RefuseDelete      = [System.Collections.Generic.HashSet[string]]::new($ordinal)
                AnswerDelete      = [System.Collections.Generic.Dictionary[string, object]]::new($ordinal)
                # The options whose delete, or whose read-back, draws no answer; the delete is made all the same.
                LoseDeleteAnswer  = [System.Collections.Generic.HashSet[string]]::new($ordinal)
                LoseReadBack      = [System.Collections.Generic.HashSet[string]]::new($ordinal)
                ReadBackStatus    = [System.Collections.Generic.Dictionary[string, int]]::new($ordinal)
                IgnoreOptionFilter = $false
                LoseOptionList    = $false
            }
            foreach ($set in $substances, $agents, $sex) {
                $script:Fake.OptionSets.Add($set)
                foreach ($o in $set.options) { $script:Fake.Options.Add([ordered]@{ id = $o.id; code = $o.code; name = "Option $($o.code)"; optionSet = [ordered]@{ id = $set.id; code = $set.code } }) }
            }
            foreach ($unlisted in @('OpDoxyc0001', 'Doxycilin'), @('OpMetac0001', 'Metacylin'), @('OpPiper0001', 'Piperacillin'), @('OpAen000001', 'AEN'), @('OpAci000001', 'ACI')) {
                $script:Fake.Options.Add([ordered]@{ id = $unlisted[0]; code = $unlisted[1]; name = "Unlisted $($unlisted[1])" })
            }
            Add-FakePatient 'TePat000001' 'OuDeptA0001' 'OuDeptA0001' @{ AtSex000001 = 'M'; AtPatId0001 = 'A-1' }
            Add-FakePatient 'TePat000002' 'OuDeptB0001' 'OuDeptB0001' @{ AtSex000001 = 'm'; AtPatId0001 = 'B-1' }
            # No event: only the inventory of patients finds it.
            Add-FakePatient 'TePat000003' 'OuDeptB0001' 'OuDeptB0001' @{ AtSex000001 = 'X' }
            Add-FakePatient 'TePat000004' 'OuDeptB0001' 'OuDeptB0001' @{ AtSex000001 = 'Q' } -Deleted
            Add-FakeEvent 'EvAdm000001' 'StgAdm00001' 'TePat000001' @{ DeWeight001 = '900' }
            Add-FakeEvent 'EvEnd000001' 'StgEnd00001' 'TePat000001' @{ DeSubst0001 = 'AMK'; DeDays00001 = '3' }
            Add-FakeEvent 'EvEnd000002' 'StgEnd00001' 'TePat000002' @{ DeSubst0001 = 'Doxycilin' }
            Add-FakeEvent 'EvEnd000003' 'StgEnd00001' 'TePat000002' @{ DeSubst0001 = 'amk' }
            Add-FakeEvent 'EvEnd000004' 'StgEnd00001' 'TePat000001' @{ DeSubst0001 = 'Metacylin' } -Deleted
            Add-FakeEvent 'EvBsi000001' 'StgBsi00001' 'TePat000001' @{ DePath00001 = 'STAAUR' }
            Add-FakeEvent 'EvBsi000002' 'StgBsi00001' 'TePat000002' @{ DePath00001 = 'Unknown1' }
        }

        # A patient enrolled in NEOIPC_CORE, or in the program given, whose record there the org unit -Owner owns, or
        # none without one.
        function Add-FakePatient([string]$Uid, [string]$OrgUnit, [AllowNull()][string]$Owner, [hashtable]$Attributes = @{}, [switch]$Deleted, [string]$Program) {
            $script:Fake.Patients.Add([pscustomobject]@{ Uid = $Uid; OrgUnit = $OrgUnit; Owner = $Owner; Enrollment = 'En' + $Uid.Substring(2)
                    Program = $(if ($Program) { $Program } else { $script:Fake.ProgramId }); Attributes = $Attributes; Deleted = [bool]$Deleted })
        }

        # An event of NEOIPC_CORE, or of the program given, completed, with the fields an update must keep, created and
        # stored by 'entry.user' as each of its values is, and without an assigned user.
        function Add-FakeEvent([string]$Uid, [string]$Stage, [string]$Patient, [hashtable]$Values = @{}, [switch]$Deleted, [string]$Program) {
            $p = Get-FakePatient $Patient
            $storedBy = [System.Collections.Hashtable]::new([System.StringComparer]::Ordinal)
            foreach ($k in $Values.Keys) { $storedBy[$k] = 'entry.user' }
            $script:Fake.Events.Add([pscustomobject]@{ Uid = $Uid; Program = $(if ($Program) { $Program } else { $script:Fake.ProgramId }); Stage = $Stage; Patient = $Patient
                    OrgUnit = $p.OrgUnit; Values = $Values; Deleted = [bool]$Deleted
                    Status = 'COMPLETED'; OccurredAt = '2024-03-01T00:00:00.000'; ScheduledAt = '2024-03-01T00:00:00.000'; CreatedAtClient = '2024-03-01T09:15:00.000'
                    UpdatedAtClient = '2024-03-02T09:15:00.000'; AttributeOptionCombo = 'HllvX50cXC0'; Geometry = [ordered]@{ type = 'Point'; coordinates = @(13.4, 52.5) }
                    CompletedAt = '2024-03-02T09:16:00.000'; CompletedBy = 'entry.user'; StoredBy = $storedBy; UpdatedAt = '2024-03-02T09:16:00.000'
                    EventStoredBy = 'entry.user'; CreatedBy = 'entry.user'; AssignedUser = $null
                    # Fields of the event, and of its values by data element, that differ from what
                    # ConvertTo-FakeEventItem gives every event.
                    Other = @{}; OtherOfValue = @{} })
        }

        function Get-FakePatient([string]$Uid) { @($script:Fake.Patients | Where-Object { $_.Uid -ceq $Uid })[0] }

        # An event as DHIS2's tracker API holds it, with every field a read of the reader or of an update asks for, of
        # which Select-FakeField keeps those a read names. A field whose value is null is left out, of the event and of
        # each value, as DHIS2's JSON writer leaves out nulls. An event without an assigned user has an empty one
        # (2.40.12 EventMapper.buildUserInfo).
        function ConvertTo-FakeEventItem($E) {
            $item = [ordered]@{ event = $E.Uid; program = $E.Program; programStage = $E.Stage; enrollment = 'En' + $E.Patient.Substring(2); trackedEntity = $E.Patient
                orgUnit = $E.OrgUnit; status = $E.Status; occurredAt = $E.OccurredAt; scheduledAt = $E.ScheduledAt; createdAtClient = $E.CreatedAtClient
                updatedAtClient = $E.UpdatedAtClient; attributeOptionCombo = $E.AttributeOptionCombo; geometry = $E.Geometry; deleted = $E.Deleted
                storedBy = $E.EventStoredBy; createdBy = $(if ($E.CreatedBy) { [ordered]@{ uid = 'UsEntry0001'; username = $E.CreatedBy; firstName = 'A'; surname = 'B' } })
                assignedUser = $(if ($E.AssignedUser) { [ordered]@{ uid = 'UsAssign001'; username = $E.AssignedUser } } else { [ordered]@{} })
                createdAt = '2024-03-01T09:15:01.000'; completedAt = $E.CompletedAt; completedBy = $E.CompletedBy; updatedAt = $E.UpdatedAt
                dataValues = @(foreach ($k in $E.Values.Keys) {
                        $dv = [ordered]@{ dataElement = $k; value = $E.Values[$k]; storedBy = $E.StoredBy[$k]; providedElsewhere = $false; createdAt = '2024-03-01T09:15:01.000'
                            updatedAt = '2024-03-01T09:15:01.000' }
                        if ($E.OtherOfValue.ContainsKey($k)) { foreach ($name in $E.OtherOfValue[$k].Keys) { $dv[$name] = $E.OtherOfValue[$k][$name] } }
                        foreach ($name in @($dv.Keys)) { if ($null -eq $dv[$name]) { $dv.Remove($name) } }
                        $dv
                    })
            }
            foreach ($name in $E.Other.Keys) { $item[$name] = $E.Other[$name] }
            foreach ($name in @($item.Keys)) { if ($null -eq $item[$name]) { $item.Remove($name) } }
            $item
        }

        # A field list as DHIS2's field filter parses it, such as 'event,dataValues[dataElement,value]': each name keyed
        # to $null, which keeps the field whole, or to the selection of its nested fields.
        function ConvertFrom-FakeFieldList([string]$Text) {
            $selection = [ordered]@{}
            $depth = 0
            $start = 0
            for ($i = 0; $i -le $Text.Length; $i++) {
                if ($i -lt $Text.Length) {
                    $c = $Text[$i]
                    if ($c -eq [char]'[') { $depth++; continue }
                    if ($c -eq [char]']') { $depth--; continue }
                    if ($c -ne [char]',' -or $depth -gt 0) { continue }
                }
                $part = $Text.Substring($start, $i - $start).Trim()
                $start = $i + 1
                if (-not $part) { continue }
                $open = $part.IndexOf('[')
                if ($open -lt 0) { $selection[$part] = $null }
                else { $selection[$part.Substring(0, $open)] = ConvertFrom-FakeFieldList $part.Substring($open + 1, $part.Length - $open - 2) }
            }
            $selection
        }

        function Select-FakeFieldSelection($Item, $Selection) {
            if ($null -eq $Selection -or $Item -isnot [System.Collections.IDictionary]) { return $Item }
            $read = [ordered]@{}
            foreach ($name in $Item.Keys) {
                if (-not $Selection.Contains($name)) { continue }
                $value = $Item[$name]
                $nested = $Selection[$name]
                if ($null -eq $nested) { $read[$name] = $value }
                elseif ($value -is [array]) { $read[$name] = @(foreach ($v in $value) { Select-FakeFieldSelection $v $nested }) }
                else { $read[$name] = Select-FakeFieldSelection $value $nested }
            }
            $read
        }

        # The fields of an item that a read naming -Fields returns, as DHIS2's field filter returns them: a name keeps
        # its field, and a name with a nested selection, such as dataValues[dataElement,value,storedBy], keeps its field
        # with only the nested fields named in each of its items. A read that names no field gets the item whole.
        function Select-FakeField($Item, [string[]]$Fields) {
            if (@($Fields | Where-Object { $_ }).Count -eq 0) { return $Item }
            Select-FakeFieldSelection $Item (ConvertFrom-FakeFieldList ($Fields -join ','))
        }

        # The fields of an item that a metadata list read returns: those it names, or, when it names none, DHIS2's
        # default preset, id and displayName (2.40.12 AbstractFullReadOnlyController.getObjectList:196-198,
        # Preset.defaultPreset).
        function Select-FakeMetadataField($Item, [string[]]$Fields) {
            if (@($Fields | Where-Object { $_ }).Count -eq 0) { $Fields = @('id', 'displayName') }
            Select-FakeField $Item $Fields
        }

        function Test-FakeLegacy { [version]$script:Fake.Version -lt [version]'2.41' }

        # Whether a read in this org-unit mode reaches the patient's records: ALL reaches every one; the other modes
        # reach those owned (or, without an owner, registered) within the data-capture org units.
        function Test-FakeInScope($Patient, [string]$Mode) {
            if ($Mode -ceq 'ALL') { return $true }
            $unit = if ($Patient.Owner) { $Patient.Owner } else { $Patient.OrgUnit }
            $script:Fake.Capture.Contains($unit)
        }

        function Get-FakeListPart($Query, [string]$Legacy, [string]$Current) {
            $sep = if (Test-FakeLegacy) { ';' } else { ',' }
            $name = if (Test-FakeLegacy) { $Legacy } else { $Current }
            if ($Query.ContainsKey($name) -and $Query[$name]) { return , ([string]$Query[$name] -split [regex]::Escape($sep)) }
            $null
        }

        function Get-FakeMode($Query) {
            $name = if (Test-FakeLegacy) { 'ouMode' } else { 'orgUnitMode' }
            if ($Query.ContainsKey($name)) { [string]$Query[$name] } else { 'ACCESSIBLE' }
        }

        # One page of the rows, in the order given, or all of them when the read is unpaged.
        function Select-FakePage([object[]]$Rows, $Query, $PageSize) {
            if ($null -eq $PageSize -or $script:Fake.IgnorePageSize) { return , $Rows }
            $page = if ($script:Fake.IgnorePage -or -not $Query.ContainsKey('page')) { 1 } else { [int]$Query['page'] }
            if ($null -ne $script:Fake.MaximumPageSize) { $PageSize = [Math]::Min($PageSize, $script:Fake.MaximumPageSize) }
            , @($Rows | Select-Object -Skip (($page - 1) * $PageSize) -First $PageSize)
        }

        function Get-FakeSorted([object[]]$Rows, [scriptblock]$Key, [switch]$Descending) {
            $list = [System.Collections.Generic.List[object]]::new()
            foreach ($r in $Rows) { $list.Add($r) }
            $list.Sort([System.Comparison[object]] { param($a, $b) [string]::CompareOrdinal((& $Key $a), (& $Key $b)) })
            if ($Descending) { $list.Reverse() }
            , $list.ToArray()
        }

        function Get-FakeEventList($Query, [string[]]$Fields, $PageSize) {
            $legacy = Test-FakeLegacy
            $mode = Get-FakeMode $Query
            $ids = if (-not $script:Fake.IgnoreEventIds) { Get-FakeListPart $Query 'event' 'events' }
            $rows = @(foreach ($e in $script:Fake.Events) {
                    $p = Get-FakePatient $e.Patient
                    if ($e.Deleted) { continue }
                    if ($Query['program'] -and -not $script:Fake.IgnoreProgram -and $e.Program -cne $Query['program']) { continue }
                    if ($Query['programStage'] -and -not $script:Fake.IgnoreStage -and $e.Stage -cne $Query['programStage']) { continue }
                    if ($null -ne $ids -and $ids -cnotcontains $e.Uid) { continue }
                    if (-not $legacy -and $Query['program'] -and -not $script:Fake.IgnoreOwnerJoin -and -not $p.Owner) { continue }
                    if (-not (Test-FakeInScope $p $mode)) { continue }
                    $e
                })
            if ($null -ne $PageSize) {
                $whole = @($Fields | Where-Object { $_ -like 'dataValues*' }).Count -gt 0
                # Assigned rather than taken from an if, which would enumerate the set.
                $hidden = $script:Fake.HideFromInventory
                if ($whole) { $hidden = $script:Fake.HideFromPagedRead }
                $rows = @($rows | Where-Object { -not $hidden.Contains($_.Uid) })
                if ($legacy) {
                    if ($Query['order'] -cne 'event:asc') { throw 'The fake does not model the order of 2.40''s event pages without an order (by lastupdated).' }
                    $rows = Get-FakeSorted $rows { param($r) $r.Uid }
                }
                else { [array]::Reverse($rows) }
            }
            if ($null -ne $ids) { $rows = @($rows | Where-Object { -not $script:Fake.LostOnReread.Contains($_.Uid) }) }
            if ($null -ne $PageSize -and $script:Fake.NoListKey -ceq 'events') { return @{ pager = @{ page = 1; pageSize = $PageSize } } }
            $items = @(foreach ($e in (Select-FakePage $rows $Query $PageSize)) {
                    $item = ConvertTo-FakeEventItem $e
                    if ($script:Fake.MalformedUid.Contains($e.Uid)) { $item['event'] = "$($e.Uid)!" }
                    if ($script:Fake.OmitValueField.Contains($e.Uid)) { $item.Remove('dataValues') }
                    if ($script:Fake.OmitTrackedEntity.Contains($e.Uid)) { $item.Remove('trackedEntity') }
                    Select-FakeField $item $Fields
                })
            @{ $(if ($legacy) { 'instances' } else { 'events' }) = $items }
        }

        function Get-FakeTrackedEntityList($Query, [string[]]$Fields, $PageSize) {
            $legacy = Test-FakeLegacy
            $mode = Get-FakeMode $Query
            $ids = if (-not $script:Fake.IgnoreTrackedEntityIds) { Get-FakeListPart $Query 'trackedEntity' 'trackedEntities' }
            $program = if (-not $script:Fake.IgnoreProgram) { [string]$Query['program'] }
            if (-not $program -and $null -eq $ids -and -not $Query['trackedEntityType']) {
                throw $(if ($legacy) { 'Either Program or Tracked entity type should be specified' } else { 'Either `program`, `trackedEntityType` or `trackedEntities` should be specified' })
            }
            $rows = @(foreach ($p in $script:Fake.Patients) {
                    if ($p.Deleted) { continue }
                    if ($null -ne $ids -and $ids -cnotcontains $p.Uid) { continue }
                    if ($program -and $p.Program -cne $program) { continue }
                    if ($program -and $legacy -and -not ($p.Owner -and $script:Fake.Capture.Contains($p.Owner))) { continue }
                    if ($program -and -not $script:Fake.IgnoreOwnerJoin -and -not $p.Owner) { continue }
                    if (-not (Test-FakeInScope $p $mode)) { continue }
                    $p
                })
            if ($null -ne $PageSize) {
                if ($legacy) { throw 'The fake does not model 2.40''s tracked-entity pages.' }
                $rows = @($rows | Where-Object { -not $script:Fake.HideFromInventory.Contains($_.Uid) })
                [array]::Reverse($rows)
            }
            if ($null -ne $ids) { $rows = @($rows | Where-Object { -not $script:Fake.LostOnReread.Contains($_.Uid) }) }
            if ($null -ne $PageSize -and $script:Fake.NoListKey -ceq 'trackedEntities') { return @{ pager = @{ page = 1; pageSize = $PageSize } } }
            $items = @(foreach ($p in (Select-FakePage $rows $Query $PageSize)) {
                    $item = [ordered]@{ trackedEntity = $p.Uid; trackedEntityType = $script:Fake.TypeId; orgUnit = $p.OrgUnit
                        programOwners = @(if ($p.Owner) { [ordered]@{ program = $p.Program; orgUnit = $p.Owner } })
                        attributes = @(foreach ($k in $p.Attributes.Keys) { [ordered]@{ attribute = $k; value = $p.Attributes[$k] } })
                    }
                    if ($script:Fake.MalformedUid.Contains($p.Uid)) { $item['trackedEntity'] = "$($p.Uid)!" }
                    if ($script:Fake.OmitValueField.Contains($p.Uid)) { $item.Remove('attributes') }
                    Select-FakeField $item $Fields
                })
            @{ $(if ($legacy) { 'instances' } else { 'trackedEntities' }) = $items }
        }

        function Get-FakeEnrollmentList($Query, [string[]]$Fields, $PageSize) {
            if (-not (Test-FakeLegacy)) { throw 'The reader reads no enrolments from 2.41 on.' }
            $mode = Get-FakeMode $Query
            $rows = @(foreach ($p in $script:Fake.Patients) {
                    if ($p.Deleted -or (-not $script:Fake.IgnoreOwnerJoin -and -not $p.Owner)) { continue }
                    if ($Query['program'] -and -not $script:Fake.IgnoreProgram -and $p.Program -cne $Query['program']) { continue }
                    if (-not (Test-FakeInScope $p $mode)) { continue }
                    $p
                })
            if ($null -ne $PageSize) {
                if ($Query['order'] -cne 'uid:asc') { throw 'The fake does not model the order of 2.40''s enrolment pages without an order (none).' }
                $rows = @($rows | Where-Object { -not $script:Fake.HideFromInventory.Contains($_.Uid) })
                $rows = Get-FakeSorted $rows { param($r) $r.Enrollment }
            }
            $items = @(foreach ($p in (Select-FakePage $rows $Query $PageSize)) {
                    $item = [ordered]@{ enrollment = $p.Enrollment; program = $p.Program; trackedEntity = $p.Uid; orgUnit = $p.Owner }
                    if ($script:Fake.MalformedUid.Contains($p.Uid)) { $item['enrollment'] = "$($p.Enrollment)!" }
                    if ($script:Fake.OmitTrackedEntity.Contains($p.Uid)) { $item.Remove('trackedEntity') }
                    Select-FakeField $item $Fields
                })
            @{ instances = $items }
        }

        # A synchronous tracker import of event updates as 2.40.12's source has it (DefaultTrackerImportService
        # .importTracker): the bare import report, with HTTP 409 when its status is ERROR and 200 otherwise
        # (TrackerImportController.syncPostJsonTracker). First a payload's status VISITED becomes ACTIVE
        # (EventStatusPreProcessor). Then the validation and, unless the request sends skipRuleEngine=true, the program
        # rules run, in a validation and in a commit alike (DefaultTrackerImportService.validate): the rule of
        # $script:Fake.Assign fires for every COMPLETED event of its stage, warns E1308, and adds its value to the event
        # without storedBy, since the payload never holds that value (AssignDataValueExecutor, which builds the value
        # from the data element and the value alone), where DataValuesValidator validates it again and refuses the
        # event with E1302 when it does not fit the data element's value type (EventRuleEngineValidator); the rules of
        # RuleError and RuleWarning raise E1300 (ValidationExecutor). An error ends the import with nothing written;
        # warnings leave the status OK. A validation lists no object report, and makes the edits of EditOnValidate to
        # the stored events it carries. A commit sets each event's fields from the payload, clearing one the payload
        # leaves out, setting the status ACTIVE when it is missing, and clearing completedAt and completedBy unless the
        # status is COMPLETED (EventTrackerConverterService.from, 244-247), clears the event's own storedBy and its
        # assigned user, whatever the payload holds, since the import loads neither of the stored event
        # (ProgramStageInstanceMapper), and sets the payload's values, a value a rule added included, each with the
        # storedBy it carries (EventPersister.handleDataValues).
        function Invoke-FakeTrackerImport($Query, [string]$Body) {
            $mode = [string]$Query['importMode']
            $post = [pscustomobject]@{ Mode = $mode; Query = $Query; Events = @(($Body | ConvertFrom-Json -AsHashtable -DateKind String)['events']); Warnings = @() }
            $script:Fake.Posts.Add($post)
            $answer = { param([int]$Status, $Report) [pscustomobject]@{ StatusCode = $Status; Body = ($Report | ConvertTo-Json -Depth 100 | ConvertFrom-Json) } }
            if ($mode -ceq 'VALIDATE') {
                if ($script:Fake.ValidateAnswer -ceq 'WebMessage') {
                    return & $answer 409 @{ httpStatus = 'Conflict'; httpStatusCode = 409; status = 'ERROR'; message = 'The request was refused.' }
                }
                if ($script:Fake.ValidateAnswer -ceq 'Text') { return [pscustomobject]@{ StatusCode = 502; Body = '<html><body>Bad Gateway</body></html>' } }
                # An import that throws, in a validation too, reports its message with an empty validation report
                # (ImportReport.withError).
                if ($script:Fake.ValidateThrows) {
                    return & $answer 409 @{ status = 'ERROR'; validationReport = @{ errorReports = @(); warningReports = @() }; message = 'Exception:could not read' }
                }
            }
            $listed = { param([string[]]$Uids) @(foreach ($uid in $Uids) { @{ trackerType = 'EVENT'; uid = $uid; index = 0; errorReports = @() } }) }
            # What DHIS2 imports, apart from what the request sent, which the post records.
            $events = @(($Body | ConvertFrom-Json -AsHashtable -DateKind String)['events'])
            foreach ($p in $events) { if ($p['status'] -ceq 'VISITED') { $p['status'] = 'ACTIVE' } }
            $rulesRun = [string]$Query['skipRuleEngine'] -cne 'true'
            $rule = $script:Fake.Assign
            $assigned = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
            $errors = [System.Collections.Generic.List[object]]::new()
            $warnings = [System.Collections.Generic.List[object]]::new()
            foreach ($p in $events) {
                $uid = [string]$p['event']
                # A refusal under the key '' names no event.
                if ($errors.Count -eq 0 -and $script:Fake.Refuse.ContainsKey('')) { $errors.Add(@{ errorCode = $script:Fake.Refuse['']; message = 'The request is refused.' }) }
                if ($script:Fake.Refuse.ContainsKey($uid)) { $errors.Add(@{ uid = $uid; errorCode = $script:Fake.Refuse[$uid]; message = "Event $uid is refused."; trackerType = 'EVENT' }) }
                if ($mode -ceq 'COMMIT' -and $script:Fake.RefuseCommit.ContainsKey($uid)) { $errors.Add(@{ uid = $uid; errorCode = $script:Fake.RefuseCommit[$uid]; message = "Event $uid is refused."; trackerType = 'EVENT' }) }
                if ($rulesRun -and $null -ne $rule -and $p['programStage'] -ceq $rule.Stage -and $p['status'] -ceq 'COMPLETED') {
                    $null = $assigned.Add($uid)
                    $warnings.Add(@{ uid = $uid; warningCode = 'E1308'; message = "Generated by program rule (``PrlPatDays1``) - DataElement ``$($rule.DataElement)`` is being replaced in event ``$uid``"; trackerType = 'EVENT' })
                    # ValidationUtils.valueIsValid's status for this value type.
                    if ($rule['ValueType'] -ceq 'INTEGER_ZERO_OR_POSITIVE' -and [string]$rule.Value -cnotmatch '^(0|[1-9][0-9]*)$') {
                        $errors.Add(@{ uid = $uid; errorCode = 'E1302'; message = "DataElement ``$($rule.DataElement)`` is not valid: ``value_not_zero_or_positive_integer``"; trackerType = 'EVENT' })
                    }
                }
                if ($rulesRun -and $script:Fake.RuleError.ContainsKey($uid)) {
                    $errors.Add(@{ uid = $uid; errorCode = 'E1300'; message = "Generated by program rule (``PrlError001``) - ``$($script:Fake.RuleError[$uid])``"; trackerType = 'EVENT' })
                }
                if ($rulesRun -and $script:Fake.RuleWarning.ContainsKey($uid)) {
                    $warnings.Add(@{ uid = $uid; warningCode = 'E1300'; message = "Generated by program rule (``PrlWarn0001``) - ``$($script:Fake.RuleWarning[$uid])``"; trackerType = 'EVENT' })
                }
                if ($mode -ceq 'COMMIT' -and $script:Fake.CommitWarning.ContainsKey($uid)) {
                    $warnings.Add(@{ uid = $uid; warningCode = $script:Fake.CommitWarning[$uid]; message = "Event $uid is warned of."; trackerType = 'EVENT' })
                }
            }
            $post.Warnings = $warnings.ToArray()
            if ($mode -ceq 'VALIDATE') {
                foreach ($p in $events) {
                    $uid = [string]$p['event']
                    $edit = $null
                    if ($script:Fake.EditOnValidate.TryGetValue($uid, [ref]$edit)) {
                        $null = $script:Fake.EditOnValidate.Remove($uid)
                        & $edit (Get-FakeEvent $uid)
                    }
                }
            }
            $noErrors = @{ errorReports = @(); warningReports = $warnings.ToArray() }
            if ($errors.Count -gt 0) {
                return & $answer 409 @{ status = 'ERROR'; validationReport = @{ errorReports = $errors.ToArray(); warningReports = $warnings.ToArray() }; stats = @{ created = 0; updated = 0; deleted = 0; ignored = $events.Count; total = $events.Count } }
            }
            if ($mode -ceq 'VALIDATE') {
                $named = @($script:Fake.ForeignOnValidate) + @($script:Fake.WrittenOnValidate)
                $types = if ($named.Count -gt 0) { @{ EVENT = @{ trackerType = 'EVENT'; objectReports = & $listed $named } } } else { @{} }
                return & $answer 200 @{ status = 'OK'; validationReport = $noErrors; stats = @{ created = 0; updated = 0; deleted = 0; ignored = 0; total = 0 }; bundleReport = @{ typeReportMap = $types } }
            }
            # A commit that throws reports its message with an empty validation report (ImportReport.withError).
            if (@($script:Fake.Posts | Where-Object Mode -CEQ 'COMMIT').Count -eq $script:Fake.FailCommit) {
                return & $answer 409 @{ status = 'ERROR'; validationReport = @{ errorReports = @(); warningReports = @() }; message = 'Exception:could not execute statement' }
            }
            foreach ($p in $events) {
                $e = @($script:Fake.Events | Where-Object { $_.Uid -ceq [string]$p['event'] })[0]
                $e.Status = if ($p['status']) { $p['status'] } else { 'ACTIVE' }
                if ($e.Status -cne 'COMPLETED') { $e.CompletedAt = $null; $e.CompletedBy = $null }
                $e.OrgUnit = $p['orgUnit']
                $e.OccurredAt = $p['occurredAt']
                $e.ScheduledAt = $p['scheduledAt']
                $e.CreatedAtClient = $p['createdAtClient']
                $e.UpdatedAtClient = $p['updatedAtClient']
                $e.AttributeOptionCombo = if ($p['attributeOptionCombo']) { $p['attributeOptionCombo'] } else { 'DefaultAoc1' }
                $e.Geometry = $p['geometry']
                if (-not $script:Fake.KeepValueOnCommit.Contains($e.Uid)) {
                    $e.EventStoredBy = $null
                    $e.AssignedUser = $null
                    foreach ($dv in @($p['dataValues'])) {
                        $id = [string]$dv['dataElement']
                        if ([string]::IsNullOrEmpty($dv['value'])) { $e.Values.Remove($id) }
                        else { $e.Values[$id] = $dv['value']; $e.StoredBy[$id] = $dv['storedBy'] }
                    }
                }
                if ($assigned.Contains($e.Uid)) { $e.Values[$rule.DataElement] = $rule.Value; $e.StoredBy[$rule.DataElement] = $null }
                $e.UpdatedAt = '2026-12-22T10:00:00.000'
                if ($script:Fake.AlterOnCommit -ceq $e.Uid) { $e.OccurredAt = '2024-02-29T00:00:00.000' }
                $edit = $null
                if ($script:Fake.EditOnCommit.TryGetValue($e.Uid, [ref]$edit)) { & $edit $e }
            }
            if ($script:Fake.LoseCommitAnswer) { throw 'The response ended prematurely.' }
            if ($script:Fake.CommitText) { return [pscustomobject]@{ StatusCode = 502; Body = '<html><body>Bad Gateway</body></html>' } }
            $stats = @{ created = 0; updated = $events.Count; deleted = 0; ignored = 0; total = $events.Count }
            $named = @($events | ForEach-Object { [string]$_['event'] } | Where-Object { -not $script:Fake.UnlistedOnCommit.Contains($_) }) + @($script:Fake.ForeignOnCommit)
            & $answer 200 @{ status = 'OK'; validationReport = $noErrors; stats = $stats; bundleReport = @{ typeReportMap = @{ EVENT = @{ trackerType = 'EVENT'; stats = $stats; objectReports = & $listed $named } } } }
        }

        function Set-FakeOptionMock {
            Mock Invoke-WebRequest { throw 'A test made an HTTP call.' }
            Mock Invoke-RestMethod { throw 'A test made an HTTP call.' }
            Mock Invoke-NeoIPCDhis2Get {
                if ($WhatIfPreference) { return }
                $q = if ($QueryParameters) { $QueryParameters } else { @{} }
                $script:Fake.Requests.Add([pscustomobject]@{ Path = $Path; Query = $q; Fields = @($Fields); Filter = @($Filter); PageSize = $PageSize; Hostname = $Hostname })
                $script:Fake.Endpoints.Add("${Scheme}://${Hostname}:$Port")
                if ($Path -cmatch '^api/tracker/events/(?<uid>[A-Za-z0-9]{11})$') {
                    $uid = $Matches['uid']
                    if ($script:Fake.FailReadAfterCommit.Contains($uid) -and @($script:Fake.Posts | Where-Object Mode -CEQ 'COMMIT').Count -gt 0) { throw 'HTTP 503: Service Unavailable' }
                    if ($script:Fake.AnswerWithEvent.ContainsKey($uid)) { $uid = $script:Fake.AnswerWithEvent[$uid] }
                    $e = @($script:Fake.Events | Where-Object { $_.Uid -ceq $uid -and -not $_.Deleted })
                    if ($e.Count -eq 0) { throw "HTTP 404: Event with id $uid could not be found." }
                    return Select-FakeField (ConvertTo-FakeEventItem $e[0]) $Fields
                }
                switch -CaseSensitive ($Path) {
                    'api/system/info' { return @{ version = $script:Fake.Version } }
                    'api/me' { return @{ authorities = @($script:Fake.Authorities) } }
                    'api/metadata' {
                        if ($q['programs:filter'] -ceq 'code:eq:NEOIPC_CORE') { return @{ programs = @(Select-FakeField $script:Fake.Program ([string]$q['programs:fields'])) } }
                        return @{}
                    }
                    'api/tracker/events' { return Get-FakeEventList $q $Fields $PageSize }
                    'api/tracker/trackedEntities' { return Get-FakeTrackedEntityList $q $Fields $PageSize }
                    'api/tracker/enrollments' { return Get-FakeEnrollmentList $q $Fields $PageSize }
                    # eq compares exactly; a filter the fake does not know fails the read, as DHIS2's query parser does.
                    'api/options' {
                        if ($script:Fake.LoseOptionList -and $script:Fake.Deletes.Count -gt 0) { throw 'HTTP 502: Bad Gateway' }
                        if (@($Filter).Count -ne 1 -or $Filter[0] -cnotmatch '^code:eq:(?<code>.+)$') { throw "HTTP 400: the fake does not model the filter '$Filter'." }
                        $wanted = $Matches['code']
                        $options = @($script:Fake.Options | Where-Object { $script:Fake.IgnoreOptionFilter -or $_.code -ceq $wanted })
                        return @{ options = @(Select-FakePage $options $q $PageSize | ForEach-Object { $_ } | ForEach-Object { Select-FakeMetadataField $_ $Fields }) }
                    }
                    'api/optionSets' { return @{ optionSets = @(Select-FakePage $script:Fake.OptionSets.ToArray() $q $PageSize | ForEach-Object { $_ } | ForEach-Object { Select-FakeMetadataField $_ $Fields }) } }
                    'api/optionGroups' { return @{ optionGroups = @(Select-FakePage $script:Fake.OptionGroups.ToArray() $q $PageSize | ForEach-Object { $_ } | ForEach-Object { Select-FakeMetadataField $_ $Fields }) } }
                    'api/programRuleActions' { return @{ programRuleActions = @(Select-FakePage $script:Fake.RuleActions.ToArray() $q $PageSize | ForEach-Object { $_ } | ForEach-Object { Select-FakeMetadataField $_ $Fields }) } }
                }
                throw "Unexpected GET $Path"
            }
            # An option's DELETE as DHIS2 answers it: the web message of a metadata import, HTTP 200 also when the option
            # stays; HTTP 409 for a delete it refuses.
            Mock Invoke-NeoIPCDhis2Delete {
                if ($WhatIfPreference) { return }
                if ($Path -cnotmatch '^api/options/(?<uid>[A-Za-z0-9]{11})$') { throw "Unexpected DELETE $Path" }
                $uid = $Matches['uid']
                $script:Fake.Endpoints.Add("${Scheme}://${Hostname}:$Port")
                $script:Fake.Deletes.Add($uid)
                if ($script:Fake.AnswerDelete.ContainsKey($uid)) { return $script:Fake.AnswerDelete[$uid] }
                if ($script:Fake.RefuseDelete.Contains($uid)) { throw "HTTP 409: DELETE '$Path' failed: One or more errors occurred, please see full details in import report." }
                if (-not $script:Fake.KeepOnDelete.Contains($uid)) {
                    foreach ($o in @($script:Fake.Options | Where-Object { $_.id -ceq $uid })) { $null = $script:Fake.Options.Remove($o) }
                }
                if ($script:Fake.LoseDeleteAnswer.Contains($uid)) { throw 'The delete drew no answer.' }
                [pscustomobject]@{ StatusCode = 200; Body = [pscustomobject]@{ httpStatus = 'OK'; httpStatusCode = 200; status = 'OK'; response = [pscustomobject]@{ uid = $uid; klass = 'org.hisp.dhis.option.Option' } } }
            }
            Mock Get-NeoIPCDhis2StatusCode {
                if ($Path -cnotmatch '^api/options/(?<uid>[A-Za-z0-9]{11})$') { throw "Unexpected status read of $Path" }
                $uid = $Matches['uid']
                $script:Fake.Endpoints.Add("${Scheme}://${Hostname}:$Port")
                if ($script:Fake.LoseReadBack.Contains($uid)) { throw 'The read-back drew no answer.' }
                if ($script:Fake.ReadBackStatus.ContainsKey($uid)) { return $script:Fake.ReadBackStatus[$uid] }
                if (@($script:Fake.Options | Where-Object { $_.id -ceq $uid }).Count -gt 0) { 200 } else { 404 }
            }
            Mock Invoke-NeoIPCDhis2Post {
                if ($WhatIfPreference) { return }
                if ($Path -cne 'api/tracker') { throw "Unexpected POST $Path" }
                $script:Fake.Endpoints.Add("${Scheme}://${Hostname}:$Port")
                Invoke-FakeTrackerImport $QueryParameters $Body
            }
        }

        function Get-FakeTrackerRequest { @($script:Fake.Requests | Where-Object { $_.Path -clike 'api/tracker/*' }) }

        # A run's records, errors, warnings, and host lines. A run that ends with a terminating error rethrows it, unless
        # -AllowStop asks for it in Stop beside what the run wrote before it.
        function Invoke-Find([hashtable]$Arguments = @{}, [switch]$AllowStop) {
            $splat = @{ Auth = $script:Auth; Hostname = $script:Host1; ErrorAction = 'SilentlyContinue'; ErrorVariable = 'findErrors'
                WarningAction = 'SilentlyContinue'; WarningVariable = 'findWarnings'; OutVariable = 'findOut'
            }
            foreach ($k in $Arguments.Keys) { $splat[$k] = $Arguments[$k] }
            $stop = $null
            $hostLines = @()
            try { $hostLines = @(Find-NeoIPCUnresolvedOptionValue @splat 6>&1 | Where-Object { $_ -is [System.Management.Automation.InformationRecord] }) }
            catch { $stop = $_ }
            if ($stop -and -not $AllowStop) { throw $stop }
            [pscustomobject]@{
                # 6>&1 merges the host lines into the output, and -OutVariable takes them in with the records.
                Results  = @($findOut | Where-Object { $_ -isnot [System.Management.Automation.InformationRecord] })
                Errors   = @($findErrors | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] })
                Warnings = @($findWarnings)
                Host     = @($hostLines | ForEach-Object { "$($_.MessageData)" })
                Stop     = $stop
            }
        }

        # A rewrite of Doxycilin to DOX in the first substance slot, without asking unless the arguments say otherwise,
        # with its records, errors, warnings, host lines, and terminating error, as Invoke-Find returns them.
        function Invoke-Update([hashtable]$Arguments = @{}, [switch]$AllowStop) {
            $splat = @{ Auth = $script:Auth; Hostname = $script:Host1; CodeMap = @{ Doxycilin = 'DOX' }; DataElementCode = 'NEOIPC_SURVEILLANCE_END_AB_SUBST_01'
                Confirm = $false; ErrorAction = 'SilentlyContinue'; ErrorVariable = 'updErrors'; WarningAction = 'SilentlyContinue'; WarningVariable = 'updWarnings'
                OutVariable = 'updOut'
            }
            foreach ($k in $Arguments.Keys) { $splat[$k] = $Arguments[$k] }
            $stop = $null
            $hostLines = @()
            try { $hostLines = @(Update-NeoIPCRecordedOptionCode @splat 6>&1 | Where-Object { $_ -is [System.Management.Automation.InformationRecord] }) }
            catch { $stop = $_ }
            if ($stop -and -not $AllowStop) { throw $stop }
            [pscustomobject]@{
                Results  = @($updOut | Where-Object { $_ -isnot [System.Management.Automation.InformationRecord] })
                Errors   = @($updErrors | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] })
                Warnings = @($updWarnings)
                Host     = @($hostLines | ForEach-Object { "$($_.MessageData)" })
                Stop     = $stop
            }
        }

        # A delete of the four unlisted options that nothing names, of which only a soft-deleted event carries one, on
        # DHIS2 2.40.12 and without asking unless the arguments say otherwise, with its records, errors, warnings, host
        # lines, and terminating error, as Invoke-Find returns them.
        function Invoke-Remove([hashtable]$Arguments = @{}, [switch]$AllowStop) {
            $splat = @{ Auth = $script:Auth; Hostname = $script:Host1; Code = 'Metacylin', 'Piperacillin', 'AEN', 'ACI'
                Confirm = $false; ErrorAction = 'SilentlyContinue'; ErrorVariable = 'remErrors'; WarningAction = 'SilentlyContinue'; WarningVariable = 'remWarnings'
                OutVariable = 'remOut'
            }
            foreach ($k in $Arguments.Keys) { $splat[$k] = $Arguments[$k] }
            $stop = $null
            $hostLines = @()
            try { $hostLines = @(Remove-NeoIPCUnlistedOption @splat 6>&1 | Where-Object { $_ -is [System.Management.Automation.InformationRecord] }) }
            catch { $stop = $_ }
            if ($stop -and -not $AllowStop) { throw $stop }
            [pscustomobject]@{
                Results  = @($remOut | Where-Object { $_ -isnot [System.Management.Automation.InformationRecord] })
                Errors   = @($remErrors | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] })
                Warnings = @($remWarnings)
                Host     = @($hostLines | ForEach-Object { "$($_.MessageData)" })
                Stop     = $stop
            }
        }

        function Get-FakeOptionIds { @($script:Fake.Options | ForEach-Object { $_.id }) }

        function Get-FakeEvent([string]$Uid) { @($script:Fake.Events | Where-Object { $_.Uid -ceq $Uid })[0] }

        function Get-FakePost([string]$Mode) { @($script:Fake.Posts | Where-Object { $_.Mode -ceq $Mode }) }
    }

    # The releases the reads were read in the source of, for -ForEach, which binds at discovery, and those of them that
    # read the 2.41 dialect.
    $versions = @(
        # NEOIPC-COMPAT(dhis2-2.40-tracker-dialect): see Private/TrackerDialect.ps1.
        @{ Version = '2.40.12' }
        @{ Version = '2.41.11' }
        @{ Version = '2.42.7' }
        @{ Version = '2.43.3' }
    )
    $current = @($versions | Where-Object { [version]$_.Version -ge [version]'2.41' })

    Describe 'Find-NeoIPCUnresolvedOptionValue' {
        BeforeEach { New-FakeOptionInstance; Set-FakeOptionMock }

        Context 'what it returns' {
            It 'returns every value that resolves to no current option, in every org unit, on <Version>' -ForEach $versions {
                New-FakeOptionInstance $Version
                $run = Invoke-Find
                $rows = @($run.Results | ForEach-Object { '{0}|{1}|{2}|{3}|{4}|{5}|{6}|{7}' -f $_.Source, $_.Element, $_.OptionSet, $_.Value, $_.Count, $_.Resolves, $_.IgnoringCase, $_.Counted })
                $rows | Should -Be @(
                    'Attribute|NEOIPC_TEA_SEX|NEOIPC_SEX|X|1|False||False'
                    'Attribute|NEOIPC_TEA_SEX|NEOIPC_SEX|m|1|False|M|False'
                    'Event|NEOIPC_BSI_PATHOGEN_1|NEOIPC_INFECTIOUS_AGENTS|Unknown1|1|False||False'
                    'Event|NEOIPC_SURVEILLANCE_END_AB_SUBST_01|NEOIPC_ANTIMICROBIAL_SUBSTANCES|Doxycilin|1|False||False'
                    'Event|NEOIPC_SURVEILLANCE_END_AB_SUBST_01|NEOIPC_ANTIMICROBIAL_SUBSTANCES|amk|1|False|AMK|False'
                )
                $run.Results[0].PSObject.TypeNames | Should -Contain 'NeoIPC.RecordedOptionValue'
            }

            It 'writes one error after the records, naming the distinct values and records that resolve to nothing' {
                $run = Invoke-Find
                $run.Errors.Count | Should -Be 1
                $run.Errors[0].FullyQualifiedErrorId | Should -BeLike 'NeoIPCUnresolvedOptionValueFound*'
                $run.Errors[0].Exception.Message | Should -Match '5 distinct recorded values in 5 records'
                $run.Stop | Should -BeNullOrEmpty
            }

            It 'ends a script under -ErrorAction Stop once the records are out' {
                $run = Invoke-Find @{ ErrorAction = 'Stop' } -AllowStop
                $run.Results.Count | Should -Be 5
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCUnresolvedOptionValueFound*'
            }

            It 'counts the codes -CountCode names, whether they resolve or not' {
                $run = Invoke-Find @{ CountCode = 'AMK', 'Doxycilin', 'Metacylin' }
                $amk = @($run.Results | Where-Object { $_.Value -ceq 'AMK' })
                $amk.Count | Should -Be 1
                $amk[0].Resolves | Should -BeTrue
                $amk[0].Counted | Should -BeTrue
                $amk[0].Count | Should -Be 1
                @($run.Results | Where-Object { $_.Value -ceq 'Doxycilin' }).Counted | Should -Be $true
                @($run.Results | Where-Object { $_.Value -ceq 'amk' }).Counted | Should -Be $false -Because 'a counted code is compared exactly'
                $run.Host[-1] | Should -BeExactly 'Records holding each counted code: AMK 1, Doxycilin 1, Metacylin 0.'
            }

            It 'counts a value recorded under two data elements of one record, and once in another, as one distinct value in two records' {
                foreach ($e in $script:Fake.Events) { if ($e.Values.ContainsKey('DeSubst0001')) { $e.Values['DeSubst0001'] = 'DOX' } }
                foreach ($e in $script:Fake.Events) { if ($e.Values.ContainsKey('DePath00001')) { $e.Values['DePath00001'] = 'ESCCOL' } }
                foreach ($p in $script:Fake.Patients) { $p.Attributes['AtSex000001'] = 'F' }
                $end = @($script:Fake.Program.programStages | Where-Object { $_.id -ceq 'StgEnd00001' })[0]
                $end.programStageDataElements = @($end.programStageDataElements) + @(@{ dataElement = @{ id = 'DeSubst0002'; code = 'NEOIPC_SURVEILLANCE_END_AB_SUBST_02'; optionSet = $script:Fake.OptionSets[0] } })
                $twice = Get-FakeEvent 'EvEnd000002'
                $twice.Values['DeSubst0001'] = 'Doxycilin'
                $twice.Values['DeSubst0002'] = 'Doxycilin'
                Add-FakeEvent 'EvEnd000007' 'StgEnd00001' 'TePat000001' @{ DeSubst0001 = 'Doxycilin' }
                $run = Invoke-Find @{ CountCode = 'Doxycilin' }
                @($run.Results | ForEach-Object { '{0}|{1}|{2}' -f $_.Element, $_.Value, $_.Count }) | Should -Be @(
                    'NEOIPC_SURVEILLANCE_END_AB_SUBST_01|Doxycilin|2'
                    'NEOIPC_SURVEILLANCE_END_AB_SUBST_02|Doxycilin|1'
                ) -Because 'the rows stay one per element and value, each with its own count'
                $run.Host[0] | Should -Match '; 1 distinct value in 2 records resolves to no current option\.$'
                $run.Host[1] | Should -BeExactly 'Records holding each counted code: Doxycilin 2.'
                $run.Errors.Count | Should -Be 1
                $run.Errors[0].Exception.Message | Should -Match '\b1 distinct recorded value in 2 records\b'
            }

            It 'leaves soft-deleted records out' {
                $run = Invoke-Find @{ CountCode = 'Metacylin', 'Q' }
                @($run.Results | Where-Object { $_.Value -cin 'Metacylin', 'Q' }).Count | Should -Be 0
            }

            It 'writes a summary to the host and no error when every value resolves' {
                foreach ($e in $script:Fake.Events) { if ($e.Values.ContainsKey('DeSubst0001')) { $e.Values['DeSubst0001'] = 'DOX' } }
                foreach ($e in $script:Fake.Events) { if ($e.Values.ContainsKey('DePath00001')) { $e.Values['DePath00001'] = 'ESCCOL' } }
                foreach ($p in $script:Fake.Patients) { $p.Attributes['AtSex000001'] = 'F' }
                $run = Invoke-Find
                $run.Results.Count | Should -Be 0
                $run.Errors.Count | Should -Be 0
                $run.Host[0] | Should -Match 'read 5 events and 3 patients, and checked 8 recorded values of 2 option-set data elements and 1 option-set attribute; 0 distinct values in 0 records'
            }

            It 'counts an event and a patient that share a UID as two records' {
                foreach ($e in $script:Fake.Events) { if ($e.Values.ContainsKey('DeSubst0001')) { $e.Values['DeSubst0001'] = 'DOX' } }
                foreach ($e in $script:Fake.Events) { if ($e.Values.ContainsKey('DePath00001')) { $e.Values['DePath00001'] = 'ESCCOL' } }
                foreach ($p in $script:Fake.Patients) { $p.Attributes['AtSex000001'] = 'F' }
                Add-FakePatient 'Shared00001' 'OuDeptA0001' 'OuDeptA0001' @{ AtSex000001 = 'ZZ' }
                Add-FakeEvent 'Shared00001' 'StgEnd00001' 'Shared00001' @{ DeSubst0001 = 'ZZ' }
                $run = Invoke-Find
                @($run.Results | ForEach-Object { '{0}|{1}|{2}' -f $_.Source, $_.Value, $_.Count }) | Should -Be @('Attribute|ZZ|1', 'Event|ZZ|1')
                $run.Host[0] | Should -Match '; 1 distinct value in 2 records resolves to no current option\.$'
                $run.Errors[0].Exception.Message | Should -Match '\b1 distinct recorded value in 2 records\b'
            }
        }

        Context 'the reads' {
            It 'reads every list in pages, or by at most 100 UIDs, in the org-unit mode ALL, on <Version>' -ForEach $versions {
                New-FakeOptionInstance $Version
                $null = Invoke-Find
                # NEOIPC-COMPAT(dhis2-2.40-tracker-dialect): see Private/TrackerDialect.ps1.
                $legacy = [version]$Version -lt [version]'2.41'
                $modeName = if ($legacy) { 'ouMode' } else { 'orgUnitMode' }
                $requests = Get-FakeTrackerRequest
                $requests.Count | Should -BeGreaterThan 0
                foreach ($r in $requests) {
                    $r.Query[$modeName] | Should -BeExactly 'ALL'
                    $r.Query.ContainsKey('trackedEntityType') | Should -BeFalse
                    $uids = @(foreach ($name in 'event', 'events', 'trackedEntity', 'trackedEntities') { if ($r.Query.ContainsKey($name)) { ([string]$r.Query[$name]) -split '[;,]' } })
                    ($null -ne $r.PageSize -or ($uids.Count -ge 1 -and $uids.Count -le 100)) | Should -BeTrue -Because "$($r.Path) is paged or read by UID"
                }
                $teReads = @($requests | Where-Object { $_.Path -ceq 'api/tracker/trackedEntities' })
                # NEOIPC-COMPAT(dhis2-2.40-tracker-dialect): see Private/TrackerDialect.ps1.
                if ($legacy) { @($teReads | Where-Object { $_.Query.ContainsKey('program') }).Count | Should -Be 0 -Because '2.40 keeps only the patients owned in the capture scope of a read with a program' }
                else { @($teReads | Where-Object { $_.Query['program'] -cne 'PrgCore0001' }).Count | Should -Be 0 }
                @($requests | Where-Object { $_.Path -ceq 'api/tracker/events' -and $_.Query['programStage'] -ceq 'StgAdm00001' }).Count | Should -Be 0 -Because 'the admission holds no option-set data element'
            }

            It 'stops before any other read when the account is no superuser' {
                $script:Fake.Authorities = @('F_TRACKED_ENTITY_INSTANCE_SEARCH_IN_ALL_ORGUNITS')
                $run = Invoke-Find -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCUnresolvedOptionValueNotSuperuser*'
                @($script:Fake.Requests | ForEach-Object Path) | Should -Be @('api/me')
            }

            It 'stops on a release it is not verified on before a record is read' {
                $script:Fake.Version = '2.40.11'
                $run = Invoke-Find -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCUnresolvedOptionValueUnverifiedVersion*'
                (Get-FakeTrackerRequest).Count | Should -Be 0
            }

            It 'reads a release it is not verified on after a warning with -AllowUnverifiedVersion' {
                $script:Fake.Version = '2.40.11'
                $run = Invoke-Find @{ AllowUnverifiedVersion = $true }
                $run.Warnings.Count | Should -Be 1
                $run.Results.Count | Should -Be 5
            }

            It 'reads an event a page missed by its UID, on <Version>' -ForEach $versions {
                New-FakeOptionInstance $Version
                $null = $script:Fake.HideFromPagedRead.Add('EvEnd000002')
                $run = Invoke-Find
                @($run.Results | Where-Object { $_.Value -ceq 'Doxycilin' }).Count | Should -Be 1
                # NEOIPC-COMPAT(dhis2-2.40-tracker-dialect): see Private/TrackerDialect.ps1.
                $name = if ([version]$Version -lt [version]'2.41') { 'event' } else { 'events' }
                @(Get-FakeTrackerRequest | Where-Object { $_.Query[$name] -ceq 'EvEnd000002' }).Count | Should -Be 1
            }

            It 'reads the patient of an event that the inventory of patients missed, on <Version>' -ForEach $versions {
                New-FakeOptionInstance $Version
                $null = $script:Fake.HideFromInventory.Add('TePat000002')
                $run = Invoke-Find
                @($run.Results | Where-Object { $_.Value -ceq 'm' }).Count | Should -Be 1
                # A patient with the same gap and no event would stay unread, so the gap is said.
                @($run.Warnings | ForEach-Object { "$_" }) | Should -BeLike "*1 patient of the events read (TePat000002), which are read all the same*a patient missing from it who has no event is not read*"
            }

            It 'gives the number of the patients that the inventory missed' {
                foreach ($id in 'TePat000001', 'TePat000002') { $null = $script:Fake.HideFromInventory.Add($id) }
                @((Invoke-Find).Warnings | ForEach-Object { "$_" }) | Should -BeLike '*lacks 2 patients of the events read (TePat00000*, ...)*'
            }

            It 'warns of no gap in the inventory of patients when it holds the patient of every event, on <Version>' -ForEach $versions {
                New-FakeOptionInstance $Version
                (Invoke-Find).Warnings.Count | Should -Be 0
            }

            It 'stops when the read by UID of an event a page missed returns it without its values' {
                $null = $script:Fake.HideFromPagedRead.Add('EvEnd000002')
                $null = $script:Fake.OmitValueField.Add('EvEnd000002')
                $run = Invoke-Find -AllowStop
                $run.Stop.Exception.Message | Should -BeLike "*EvEnd000002*dataValues*"
            }

            It 'names NEOIPC_CORE in every list read of events, on <Version>' -ForEach $versions {
                New-FakeOptionInstance $Version
                $null = Invoke-Find
                foreach ($r in @(Get-FakeTrackerRequest | Where-Object Path -CEQ 'api/tracker/events')) { $r.Query['program'] | Should -BeExactly 'PrgCore0001' }
            }

            It 'sends every request to the scheme, host, and port it was given, <Scheme>' -ForEach @(@{ Scheme = 'http' }, @{ Scheme = 'https' }) {
                $null = Invoke-Find @{ Scheme = $Scheme; Port = 8443 }
                @($script:Fake.Endpoints | Sort-Object -Unique) | Should -Be @("${Scheme}://dhis2.example.org:8443")
            }

            It 'stops when an inventoried event cannot be read again' {
                $null = $script:Fake.HideFromPagedRead.Add('EvEnd000002')
                $null = $script:Fake.LostOnReread.Add('EvEnd000002')
                $run = Invoke-Find -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCTrackerReadIncomplete*'
                $run.Results.Count | Should -Be 0
            }

            It 'stops when an inventoried patient cannot be read' {
                $null = $script:Fake.LostOnReread.Add('TePat000003')
                $run = Invoke-Find -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCTrackerReadIncomplete*'
            }

            It 'stops when DHIS2 returns an event of another stage than the one asked for' {
                $script:Fake.IgnoreStage = $true
                $run = Invoke-Find -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCTrackerReadUnexpectedItem*'
            }

            It 'stops when the read by UID of an event a page missed returns one it did not ask for, on <Version>' -ForEach $versions {
                New-FakeOptionInstance $Version
                $null = $script:Fake.HideFromPagedRead.Add('EvEnd000002')
                $script:Fake.IgnoreEventIds = $true
                $run = Invoke-Find -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCTrackerReadUnexpectedItem*'
                $run.Stop.Exception.Message | Should -BeLike "The events read returned the event 'EvAdm000001', which it did not ask for.*"
                $run.Results.Count | Should -Be 0
            }

            # NEOIPC-COMPAT(dhis2-2.40-tracker-dialect): see Private/TrackerDialect.ps1.
            It 'stops when the inventory of patients on 2.40.12 returns an enrolment of another program' {
                New-FakeOptionInstance '2.40.12'
                Add-FakePatient 'TeOther0001' 'OuDeptA0001' 'OuDeptA0001' @{ AtSex000001 = 'F' } -Program 'PrgOther001'
                $script:Fake.IgnoreProgram = $true
                $run = Invoke-Find -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCTrackerReadUnexpectedItem*'
                $run.Stop.Exception.Message | Should -BeLike "The enrollments read returned the enrolment 'EnOther0001', which belongs to another program than NEOIPC_CORE.*"
                $run.Results.Count | Should -Be 0
            }

            It 'stops when the inventory of patients returns one without an owner in NEOIPC_CORE, on <Version>' -ForEach $current {
                New-FakeOptionInstance $Version
                Add-FakePatient 'TePat000005' 'OuDeptA0001' $null @{ AtSex000001 = 'F' }
                $script:Fake.IgnoreOwnerJoin = $true
                $run = Invoke-Find -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCTrackerReadUnexpectedItem*'
                $run.Stop.Exception.Message | Should -BeLike "The trackedEntities read returned the tracked entity 'TePat000005', which has no owner in NEOIPC_CORE.*"
                $run.Results.Count | Should -Be 0
            }

            # On 2.40 the read of patients by UID names no program, so a read that ignored the UIDs would name nothing
            # DHIS2 needs and be refused.
            It 'stops when the read by UID of the patients returns one it did not ask for, on <Version>' -ForEach $current {
                New-FakeOptionInstance $Version
                $null = $script:Fake.HideFromInventory.Add('TePat000003')
                $script:Fake.IgnoreTrackedEntityIds = $true
                $run = Invoke-Find -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCTrackerReadUnexpectedItem*'
                $run.Stop.Exception.Message | Should -BeLike "The trackedEntities read returned the tracked entity 'TePat000003', which it did not ask for.*"
                $run.Results.Count | Should -Be 0
            }

            It 'stops when DHIS2 returns an event whose UID is no DHIS2 UID, on <Version>' -ForEach $versions {
                New-FakeOptionInstance $Version
                $null = $script:Fake.MalformedUid.Add('EvEnd000002')
                $run = Invoke-Find -AllowStop
                $run.Stop.Exception.Message | Should -BeExactly "The tracker events read returned an item whose event 'EvEnd000002!' is no DHIS2 UID."
                $run.Results.Count | Should -Be 0
            }

            It 'stops when DHIS2 answers a paged read without its list, on <Version>' -ForEach $versions {
                New-FakeOptionInstance $Version
                $script:Fake.NoListKey = 'events'
                # NEOIPC-COMPAT(dhis2-2.40-tracker-dialect): see Private/TrackerDialect.ps1.
                $key = if ([version]$Version -lt [version]'2.41') { 'instances' } else { 'events' }
                $run = Invoke-Find -AllowStop
                $run.Stop.Exception.Message | Should -BeExactly "The tracker events read did not return a '$key' list."
                $run.Results.Count | Should -Be 0
            }

            # DHIS2 2.40.12 to 2.43.3 write both as empty lists when a record holds no value (view/Event.java and
            # view/TrackedEntity.java initialize them, and the JSON writer leaves out only nulls), so a record without
            # the key is an answer the reader does not know.
            It 'stops when DHIS2 returns <What> without its <Key>, on <Version>' -ForEach @(
                foreach ($v in $versions) {
                    @{ Version = $v.Version; What = 'an event'; Key = 'dataValues'; Uid = 'EvEnd000002'; Resource = 'events'; Item = "the event 'EvEnd000002'" }
                    @{ Version = $v.Version; What = 'a patient'; Key = 'attributes'; Uid = 'TePat000002'; Resource = 'trackedEntities'; Item = "the tracked entity 'TePat000002'" }
                    @{ Version = $v.Version; What = 'an event'; Key = 'trackedEntity'; Uid = 'EvEnd000002'; Resource = 'events'; Item = "the event 'EvEnd000002'" }
                }
            ) {
                New-FakeOptionInstance $Version
                if ($Key -ceq 'trackedEntity') { $null = $script:Fake.OmitTrackedEntity.Add($Uid) }
                else { $null = $script:Fake.OmitValueField.Add($Uid) }
                $run = Invoke-Find -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCTrackerReadUnexpectedItem*'
                $run.Stop.Exception.Message | Should -BeLike "The $Resource read returned $Item, *$Key*"
                $run.Results.Count | Should -Be 0
            }

            It 'reads an event without data values and a patient without attributes as records holding none, on <Version>' -ForEach $versions {
                New-FakeOptionInstance $Version
                $expected = @((Invoke-Find).Results | ForEach-Object { '{0}|{1}|{2}' -f $_.Element, $_.Value, $_.Count })
                Add-FakeEvent 'EvEnd000008' 'StgEnd00001' 'TePat000001' @{}
                (Get-FakePatient 'TePat000003').Attributes = @{}
                $run = Invoke-Find -AllowStop
                $run.Stop | Should -BeNullOrEmpty -Because 'DHIS2 writes an empty list for a record holding no value'
                $expected | Should -Contain 'NEOIPC_TEA_SEX|X|1'
                @($run.Results | ForEach-Object { '{0}|{1}|{2}' -f $_.Element, $_.Value, $_.Count }) |
                    Should -Be @($expected | Where-Object { $_ -cne 'NEOIPC_TEA_SEX|X|1' }) -Because 'only the patient whose attributes are gone held the sex X'
            }

            # NEOIPC-COMPAT(dhis2-2.40-tracker-dialect): see Private/TrackerDialect.ps1.
            It 'stops when the inventory of patients on 2.40.12 returns an enrolment without its patient' {
                New-FakeOptionInstance '2.40.12'
                # A patient without events, holding a value no option has, whom only the inventory finds.
                Add-FakePatient 'TePat000009' 'OuDeptA0001' 'OuDeptA0001' @{ AtSex000001 = 'ZZ' }
                $null = $script:Fake.OmitTrackedEntity.Add('TePat000009')
                $run = Invoke-Find -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCTrackerReadUnexpectedItem*'
                $run.Stop.Exception.Message | Should -BeLike "The enrollments read returned the enrolment 'EnPat000009', *trackedEntity*"
                $run.Results.Count | Should -Be 0
            }

            It 'stops when NEOIPC_CORE''s metadata <Case>' -ForEach @(
                @{ Case = 'lists a program stage by no UID'; Message = "NEOIPC_CORE lists the program stage 'StgEnd00001!', which is no DHIS2 UID." }
                @{ Case = 'names a data element by no UID'; Message = "NEOIPC_CORE's metadata names a data element or option set by 'DeSubst0001!', which is no DHIS2 UID." }
                @{ Case = 'names an option set by no UID'; Message = "NEOIPC_CORE's metadata names a data element or option set by 'OsSubst0001!', which is no DHIS2 UID." }
                @{ Case = 'names an attribute by no UID'; Message = "NEOIPC_CORE's metadata names an attribute or option set by 'AtSex000001!', which is no DHIS2 UID." }
                @{ Case = 'lists an option without a code'; Message = "The option set 'NEOIPC_ANTIMICROBIAL_SUBSTANCES' lists the option 'OpDox000001' without a code." }
            ) {
                $end = @($script:Fake.Program.programStages | Where-Object { $_.id -ceq 'StgEnd00001' })[0]
                $substance = $end.programStageDataElements[0].dataElement
                switch ($Case) {
                    'lists a program stage by no UID' { $end.id = 'StgEnd00001!' }
                    'names a data element by no UID' { $substance.id = 'DeSubst0001!' }
                    'names an option set by no UID' { $substance.optionSet.id = 'OsSubst0001!' }
                    'names an attribute by no UID' { $script:Fake.Program.programTrackedEntityAttributes[1].trackedEntityAttribute.id = 'AtSex000001!' }
                    'lists an option without a code' { $substance.optionSet.options[1].Remove('code') }
                }
                $run = Invoke-Find -AllowStop
                $run.Stop.Exception.Message | Should -BeExactly $Message
                $run.Results.Count | Should -Be 0
                (Get-FakeTrackerRequest).Count | Should -Be 0 -Because 'the metadata is read before any record'
            }

            It 'reads although the caller''s WhatIfPreference is set' {
                $WhatIfPreference = $true
                $run = Invoke-Find
                $run.Results.Count | Should -Be 5
            }
        }

        Context 'its surface' {
            It 'documents every parameter' {
                $help = Get-Help Find-NeoIPCUnresolvedOptionValue -Full
                foreach ($name in 'Auth', 'Hostname', 'Scheme', 'Port', 'CountCode', 'AllowUnverifiedVersion') {
                    ($help.parameters.parameter | Where-Object name -EQ $name).description.Text | Should -Not -BeNullOrEmpty -Because "-$name needs help"
                }
            }

            It 'takes a mandatory host and writes nothing' {
                $command = Get-Command Find-NeoIPCUnresolvedOptionValue
                $command.Parameters['Hostname'].Attributes.Where({ $_ -is [System.Management.Automation.ParameterAttribute] }).Mandatory | Should -Contain $true
                $command.Parameters.ContainsKey('WhatIf') | Should -BeFalse
            }

            It 'has a table view that fits 120 columns' {
                $view = Get-FormatData -TypeName 'NeoIPC.RecordedOptionValue'
                $headers = @($view.FormatViewDefinition[0].Control.Headers)
                $headers.Count | Should -Be 8
                (($headers | Measure-Object -Property Width -Sum).Sum + $headers.Count - 1) | Should -BeLessOrEqual 120
            }
        }
    }

    Describe 'Update-NeoIPCRecordedOptionCode' {
        BeforeEach {
            New-FakeOptionInstance '2.40.12'
            # Beside EvEnd000002's Doxycilin in department B: another Doxycilin beside a days value, and one that
            # matches it only ignoring case.
            Add-FakeEvent 'EvEnd000005' 'StgEnd00001' 'TePat000001' @{ DeSubst0001 = 'Doxycilin'; DeDays00001 = '4' }
            Add-FakeEvent 'EvEnd000006' 'StgEnd00001' 'TePat000001' @{ DeSubst0001 = 'doxycilin' }
            Set-FakeOptionMock
        }
        AfterEach { $script:NeoIPCRecordedOptionCodeUpdateChunkSize = 100 }

        Context 'the rewrite' {
            It 'rewrites every value that holds an old code exactly, in every org unit, and returns each change done' {
                $run = Invoke-Update
                @($run.Results | ForEach-Object { '{0}|{1}|{2}|{3}|{4}|{5}' -f $_.Event, $_.OrgUnit, $_.DataElement, $_.OldCode, $_.NewCode, $_.Done }) | Should -Be @(
                    'EvEnd000002|OuDeptB0001|NEOIPC_SURVEILLANCE_END_AB_SUBST_01|Doxycilin|DOX|True'
                    'EvEnd000005|OuDeptA0001|NEOIPC_SURVEILLANCE_END_AB_SUBST_01|Doxycilin|DOX|True'
                )
                $run.Results[0].PSObject.TypeNames | Should -Contain 'NeoIPC.RecordedOptionCodeChange'
                (Get-FakeEvent 'EvEnd000002').Values['DeSubst0001'] | Should -BeExactly 'DOX'
                (Get-FakeEvent 'EvEnd000005').Values['DeSubst0001'] | Should -BeExactly 'DOX'
                (Get-FakeEvent 'EvEnd000006').Values['DeSubst0001'] | Should -BeExactly 'doxycilin' -Because 'a value matching an old code only ignoring case is left'
                (Get-FakeEvent 'EvEnd000004').Values['DeSubst0001'] | Should -BeExactly 'Metacylin' -Because 'a soft-deleted event is not read'
                $run.Errors.Count | Should -Be 0
                $run.Host[-1] | Should -BeExactly 'On https://dhis2.example.org, rewrote and read back 2 values in 2 events.'
            }

            It 'validates with the program rules and commits without them, every event in one request each, as an atomic update without side effects' {
                $null = Invoke-Update
                foreach ($mode in 'VALIDATE', 'COMMIT') {
                    $posts = Get-FakePost $mode
                    $posts.Count | Should -Be 1
                    $q = $posts[0].Query
                    $names = @('async', 'atomicMode', 'importMode', 'importStrategy', 'reportMode', 'skipSideEffects')
                    if ($mode -ceq 'COMMIT') { $names = @(@($names + 'skipRuleEngine') | Sort-Object) }
                    @($q.Keys | Sort-Object) | Should -Be $names -Because "the $mode request runs the program rules only in the validation"
                    $q['async'] | Should -BeExactly 'false'
                    $q['importStrategy'] | Should -BeExactly 'UPDATE'
                    $q['atomicMode'] | Should -BeExactly 'ALL'
                    $q['reportMode'] | Should -BeExactly 'FULL'
                    $q['skipSideEffects'] | Should -BeExactly 'true'
                    if ($mode -ceq 'COMMIT') { $q['skipRuleEngine'] | Should -BeExactly 'true' }
                    @($posts[0].Events | ForEach-Object { $_['event'] }) | Should -Be @('EvEnd000002', 'EvEnd000005')
                }
                $script:Fake.Posts[0].Mode | Should -BeExactly 'VALIDATE'
            }

            It 'sends the fields DHIS2 2.40.12 overwrites, as read, and only the changed values with their storedBy' {
                # The value to rewrite was stored by another user than the event and its other value, whose storedBy
                # DHIS2 2.40.12 would write onto it (EventPersister.handleDataValues).
                $e = Get-FakeEvent 'EvEnd000005'
                $e.StoredBy['DeSubst0001'] = 'slot.user'
                $e.StoredBy['DeDays00001'] = 'days.user'
                $null = Invoke-Update
                $sent = (Get-FakePost 'COMMIT')[0].Events[1]
                @($sent.Keys) | Should -Be @('event', 'program', 'programStage', 'enrollment', 'orgUnit', 'status', 'occurredAt', 'scheduledAt', 'createdAtClient',
                    'updatedAtClient', 'attributeOptionCombo', 'geometry', 'dataValues')
                $sent['status'] | Should -BeExactly 'COMPLETED'
                $sent['createdAtClient'] | Should -BeExactly '2024-03-01T09:15:00.000'
                $sent['enrollment'] | Should -BeExactly 'EnPat000001'
                @($sent['dataValues']).Count | Should -Be 1 -Because 'DHIS2 keeps the values a payload leaves out'
                $dv = @($sent['dataValues'])[0]
                @($dv.Keys) | Should -Be @('dataElement', 'value', 'storedBy', 'providedElsewhere')
                $dv['dataElement'] | Should -BeExactly 'DeSubst0001'
                $dv['value'] | Should -BeExactly 'DOX'
                $dv['storedBy'] | Should -BeExactly 'slot.user'
                $e.Values['DeDays00001'] | Should -BeExactly '4'
                $e.StoredBy['DeSubst0001'] | Should -BeExactly 'slot.user'
                $e.StoredBy['DeDays00001'] | Should -BeExactly 'days.user'
                $e.Status | Should -BeExactly 'COMPLETED'
                $e.CreatedAtClient | Should -BeExactly '2024-03-01T09:15:00.000'
            }

            It 'accepts that DHIS2 clears the storedBy of an event whose creator is the same account, and says before the question how many hold one' {
                (Get-FakeEvent 'EvEnd000002').EventStoredBy = $null
                $run = Invoke-Update -AllowStop
                $run.Stop | Should -BeNullOrEmpty
                @($run.Results | ForEach-Object { "$($_.Event) $($_.Done)" }) | Should -Be @('EvEnd000002 True', 'EvEnd000005 True')
                (Get-FakeEvent 'EvEnd000005').EventStoredBy | Should -BeNullOrEmpty -Because 'the fake clears it, as DHIS2 does'
                (Get-FakeEvent 'EvEnd000005').CreatedBy | Should -BeExactly 'entry.user'
                @($run.Host | Where-Object { $_ -like '*storedBy*' }) | Should -Be @(
                    "On https://dhis2.example.org, DHIS2 clears an event's storedBy, the account of its last full save, on every update. 1 of the 2 events to rewrite holds one; createdBy names the same account in each and stays.")
                $run.Host -join "`n" | Should -Not -BeLike '*entry.user*' -Because 'an account names a person'
            }

            # One person creates an event and another completes it, which sets storedBy to the second (2.40.12
            # ProgramStageInstanceUpdatePreProcessor).
            It 'rewrites an event whose storedBy is not its creator''s when the caller accepts that loss, and says before the question how many there are, under -WhatIf <WhatIf>' -ForEach @(
                @{ WhatIf = $false; Value = 'DOX'; StoredBy = $null }
                @{ WhatIf = $true; Value = 'Doxycilin'; StoredBy = 'entry.user' }
            ) {
                (Get-FakeEvent 'EvEnd000005').CreatedBy = 'other.user'
                $run = Invoke-Update @{ AcceptClearedStoredBy = $true; WhatIf = $WhatIf } -AllowStop
                $run.Stop | Should -BeNullOrEmpty
                @($run.Results | ForEach-Object { "$($_.Event) $($_.Done)" }) | Should -Be @("EvEnd000002 $(-not $WhatIf)", "EvEnd000005 $(-not $WhatIf)")
                $e = Get-FakeEvent 'EvEnd000005'
                $e.Values['DeSubst0001'] | Should -BeExactly $Value
                $e.EventStoredBy | Should -BeExactly $StoredBy -Because 'the fake clears it with a write, as DHIS2 does'
                $e.CreatedBy, $e.CompletedBy | Should -Be @('other.user', 'entry.user')
                @($run.Host | Where-Object { $_ -like '*storedBy*' }) | Should -Be @(
                    "On https://dhis2.example.org, DHIS2 clears an event's storedBy, the account of its last full save, on every update. 2 of the 2 events to rewrite hold one; createdBy stays. In 1 of them it names another account than storedBy, whose loss -AcceptClearedStoredBy accepts. completedBy keeps it where it names the same account. Elsewhere the event does not say it any more, so go on only with a backup from before this run that you know can be restored: this command neither makes one nor checks it.")
                $run.Host -join "`n" | Should -Not -Match '(?i)(entry|other)\.user' -Because 'an account names a person'
            }

            It 'says nothing of storedBy when no event to rewrite holds one, whoever created it' {
                foreach ($uid in 'EvEnd000002', 'EvEnd000005') { (Get-FakeEvent $uid).EventStoredBy = $null }
                (Get-FakeEvent 'EvEnd000005').CreatedBy = $null
                $run = Invoke-Update
                @($run.Results | Where-Object Done).Count | Should -Be 2
                @($run.Host | Where-Object { $_ -like '*storedBy*' }).Count | Should -Be 0
            }

            # Where DHIS2 evaluates it, the rule of NEOIPC_CORE that assigns the patient days on completion runs in the
            # validation, which warns E1308 for each completed Surveillance-End event, and must not run in the commit,
            # whose write would store the rule's value without the user who entered it.
            It 'leaves a value that a program rule assigns on completion as it was, without a warning, when the rule''s result is <Case> it' -ForEach @(
                @{ Case = 'equal to'; Assigned = '30' }
                @{ Case = 'equal as a number but not as text to'; Assigned = '30.0' }
                @{ Case = 'different from'; Assigned = '31' }
            ) {
                $script:Fake.Assign = @{ DataElement = 'DePatDays01'; Stage = 'StgEnd00001'; Value = $Assigned }
                foreach ($uid in 'EvEnd000002', 'EvEnd000005') {
                    $e = Get-FakeEvent $uid
                    $e.Values['DePatDays01'] = '30'
                    $e.StoredBy['DePatDays01'] = 'entry.user'
                }
                $run = Invoke-Update -AllowStop
                $run.Stop | Should -BeNullOrEmpty
                @((Get-FakePost 'VALIDATE').Warnings | Where-Object { $_.warningCode -ceq 'E1308' } | ForEach-Object { $_.uid }) | Should -Be @('EvEnd000002', 'EvEnd000005') -Because 'the validation ran the rule'
                $run.Warnings.Count | Should -Be 0 -Because 'an assignment that the commit does not make is no problem to show'
                @($run.Results | ForEach-Object { "$($_.Event) $($_.Done)" }) | Should -Be @('EvEnd000002 True', 'EvEnd000005 True')
                foreach ($uid in 'EvEnd000002', 'EvEnd000005') {
                    $e = Get-FakeEvent $uid
                    $e.Values['DeSubst0001'] | Should -BeExactly 'DOX'
                    $e.Values['DePatDays01'] | Should -BeExactly '30' -Because 'the rewrite changes no value but the old codes'
                    $e.StoredBy['DePatDays01'] | Should -BeExactly 'entry.user'
                }
            }

            It 'shows each warning of a program rule in DHIS2''s validation and rewrites every event, under -WhatIf <WhatIf>' -ForEach @(@{ WhatIf = $false }, @{ WhatIf = $true }) {
                $script:NeoIPCRecordedOptionCodeUpdateChunkSize = 1
                $script:Fake.RuleWarning['EvEnd000005'] = 'The patient days are more than 90.'
                $script:Fake.Assign = @{ DataElement = 'DePatDays01'; Stage = 'StgEnd00001'; Value = '30' }
                $run = Invoke-Update @{ WhatIf = $WhatIf } -AllowStop
                $run.Stop | Should -BeNullOrEmpty
                $shown = @($run.Warnings | ForEach-Object { "$_" })
                $shown.Count | Should -Be 1 -Because 'the E1308 of each event announces an assignment that the commit does not make'
                $shown[0] | Should -BeLike '*EvEnd000005*'
                $shown[0] | Should -BeLike '*E1300*'
                # A backtick escapes in a wildcard pattern, so DHIS2's backticks are doubled.
                $shown[0] | Should -BeLike '*Generated by program rule (``PrlWarn0001``) - ``The patient days are more than 90.``*'
                (Get-FakePost 'VALIDATE').Count | Should -Be 2
                (Get-FakePost 'COMMIT').Count | Should -Be $(if ($WhatIf) { 0 } else { 2 })
                @($run.Results | ForEach-Object { "$($_.Event) $($_.Done)" }) | Should -Be @("EvEnd000002 $(-not $WhatIf)", "EvEnd000005 $(-not $WhatIf)")
                foreach ($uid in 'EvEnd000002', 'EvEnd000005') {
                    (Get-FakeEvent $uid).Values['DeSubst0001'] | Should -BeExactly $(if ($WhatIf) { 'Doxycilin' } else { 'DOX' })
                    (Get-FakeEvent $uid).Values.ContainsKey('DePatDays01') | Should -BeFalse -Because 'no rule assigns a value in the commit'
                }
            }

            It 'reads each event it rewrites by itself in step 5, directly before the write, and after it' {
                $null = Invoke-Update
                @($script:Fake.Requests | Where-Object { $_.Path -ceq 'api/tracker/events/EvEnd000002' }).Count | Should -Be 3
                @($script:Fake.Requests | Where-Object { $_.Path -ceq 'api/tracker/events/EvEnd000006' }).Count | Should -Be 0
            }

            It 'writes in requests of the chunk size, each validated before the first write' {
                $script:NeoIPCRecordedOptionCodeUpdateChunkSize = 1
                $run = Invoke-Update
                @($script:Fake.Posts | ForEach-Object { "$($_.Mode) $($_.Events[0]['event'])" }) | Should -Be @(
                    'VALIDATE EvEnd000002', 'VALIDATE EvEnd000005', 'COMMIT EvEnd000002', 'COMMIT EvEnd000005')
                @($run.Results | Where-Object Done).Count | Should -Be 2
            }

            It 'rewrites an event that is not completed and holds no completion date or user, keeping its status' {
                $e = Get-FakeEvent 'EvEnd000005'
                $e.Status = 'ACTIVE'
                $e.CompletedAt = $null
                $e.CompletedBy = $null
                $run = Invoke-Update
                @($run.Results | ForEach-Object { "$($_.Event) $($_.Done)" }) | Should -Be @('EvEnd000002 True', 'EvEnd000005 True')
                $e.Values['DeSubst0001'] | Should -BeExactly 'DOX'
                $e.Status | Should -BeExactly 'ACTIVE'
            }

            It 'returns nothing and writes nothing when no value holds an old code' {
                $run = Invoke-Update @{ CodeMap = @{ Metacylin = 'DOX' } }
                $run.Results.Count | Should -Be 0
                $script:Fake.Posts.Count | Should -Be 0
                $run.Host[-1] | Should -BeLike '*holds an old code of the map, so there is nothing to rewrite.'
            }

            # The shape of a deployment that renames several codes: a map of several, several data elements in more than
            # one stage, and an event that holds more than one of the old codes.
            It 'rewrites each old code to its own new code, in every data element, stage, and value of an event' {
                $set = $script:Fake.OptionSets[0]
                $script:Fake.Program.programStages[2].programStageDataElements += @{ dataElement = @{ id = 'DeSubst0002'; code = 'NEOIPC_SURVEILLANCE_END_AB_SUBST_02'; optionSet = $set } }
                $script:Fake.Program.programStages[1].programStageDataElements += @{ dataElement = @{ id = 'DeSubst0003'; code = 'NEOIPC_BSI_SUBST'; optionSet = $set } }
                Add-FakeEvent 'EvEnd000007' 'StgEnd00001' 'TePat000002' @{ DeSubst0001 = 'Metacylin'; DeSubst0002 = 'Doxycilin'; DeDays00001 = '5' }
                Add-FakeEvent 'EvBsi000003' 'StgBsi00001' 'TePat000001' @{ DePath00001 = 'STAAUR'; DeSubst0003 = 'Metacylin' }
                $run = Invoke-Update @{ CodeMap = [ordered]@{ Doxycilin = 'DOX'; Metacylin = 'AMK' }
                    DataElementCode = 'NEOIPC_SURVEILLANCE_END_AB_SUBST_01', 'NEOIPC_SURVEILLANCE_END_AB_SUBST_02', 'NEOIPC_BSI_SUBST' }
                @($run.Results | ForEach-Object { '{0}|{1}|{2}|{3}|{4}' -f $_.Event, $_.DataElement, $_.OldCode, $_.NewCode, $_.Done } | Sort-Object) | Should -Be @(
                    'EvBsi000003|NEOIPC_BSI_SUBST|Metacylin|AMK|True'
                    'EvEnd000002|NEOIPC_SURVEILLANCE_END_AB_SUBST_01|Doxycilin|DOX|True'
                    'EvEnd000005|NEOIPC_SURVEILLANCE_END_AB_SUBST_01|Doxycilin|DOX|True'
                    'EvEnd000007|NEOIPC_SURVEILLANCE_END_AB_SUBST_01|Metacylin|AMK|True'
                    'EvEnd000007|NEOIPC_SURVEILLANCE_END_AB_SUBST_02|Doxycilin|DOX|True'
                )
                $both = (Get-FakeEvent 'EvEnd000007').Values
                "$($both['DeSubst0001']) $($both['DeSubst0002']) $($both['DeDays00001'])" | Should -BeExactly 'AMK DOX 5'
                $bsi = (Get-FakeEvent 'EvBsi000003').Values
                "$($bsi['DeSubst0003']) $($bsi['DePath00001'])" | Should -BeExactly 'AMK STAAUR'
                (Get-FakeEvent 'EvEnd000002').Values['DeSubst0001'] | Should -BeExactly 'DOX'
            }

            It 'rewrites a code whose new code differs from it in letter case alone' {
                $run = Invoke-Update @{ CodeMap = @{ amk = 'AMK' } }
                @($run.Results | ForEach-Object { "$($_.Event) $($_.Done)" }) | Should -Be @('EvEnd000003 True')
                (Get-FakeEvent 'EvEnd000003').Values['DeSubst0001'] | Should -BeExactly 'AMK'
            }

            It 'sends a value''s providedElsewhere back as read' {
                (Get-FakeEvent 'EvEnd000005').OtherOfValue['DeSubst0001'] = @{ providedElsewhere = $true }
                $null = Invoke-Update
                $sent = @((Get-FakePost 'COMMIT')[0].Events | Where-Object { $_['event'] -ceq 'EvEnd000005' })[0]
                @($sent['dataValues'])[0]['providedElsewhere'] | Should -BeTrue
            }

            It 'leaves an event alone that DHIS2 marks as deleted when it is read by itself' {
                (Get-FakeEvent 'EvEnd000005').Other['deleted'] = $true
                $run = Invoke-Update
                @($run.Results | ForEach-Object Event) | Should -Be @('EvEnd000002')
                (Get-FakeEvent 'EvEnd000005').Values['DeSubst0001'] | Should -BeExactly 'Doxycilin'
            }

            It 'sends every request to the scheme, host, and port it was given, <Scheme>' -ForEach @(@{ Scheme = 'http' }, @{ Scheme = 'https' }) {
                $null = Invoke-Update @{ Scheme = $Scheme; Port = 8443 }
                @($script:Fake.Endpoints | Sort-Object -Unique) | Should -Be @("${Scheme}://dhis2.example.org:8443")
            }
        }

        Context 'the question' {
            It 'under -WhatIf reads and validates, writes nothing, and returns the plan' {
                $run = Invoke-Update @{ WhatIf = $true }
                (Get-FakePost 'VALIDATE').Count | Should -Be 1
                (Get-FakePost 'COMMIT').Count | Should -Be 0
                @($run.Results | ForEach-Object Event) | Should -Be @('EvEnd000002', 'EvEnd000005')
                @($run.Results | Where-Object Done).Count | Should -Be 0
                (Get-FakeEvent 'EvEnd000002').Values['DeSubst0001'] | Should -BeExactly 'Doxycilin'
                $run.Errors.Count | Should -Be 0
            }

            It 'names the number of values per old and new code in its one question' {
                # Under -Confirm:$false, ShouldProcess writes its description as a verbose message instead of asking.
                $verbose = @(Update-NeoIPCRecordedOptionCode -Auth $script:Auth -Hostname $script:Host1 -CodeMap @{ Doxycilin = 'DOX'; Metacylin = 'AMK' } `
                        -DataElementCode 'NEOIPC_SURVEILLANCE_END_AB_SUBST_01' -Confirm:$false -Verbose 6>$null 4>&1 |
                        Where-Object { $_ -is [System.Management.Automation.VerboseRecord] -and $_.Message -like '*rewriting*' })
                $verbose.Count | Should -Be 1
                $verbose[0].Message | Should -BeLike "*On https://dhis2.example.org, rewriting 2 values in 2 events:`n  Doxycilin to DOX: 2 values*"
            }

            It 'shows the warnings of DHIS2''s validation before its one question' {
                $script:Fake.RuleWarning['EvEnd000005'] = 'The patient days are more than 90.'
                # Under -Confirm:$false, ShouldProcess writes its description as a verbose message instead of asking, which
                # the merged streams keep in order with the warnings.
                $records = @(Update-NeoIPCRecordedOptionCode -Auth $script:Auth -Hostname $script:Host1 -CodeMap @{ Doxycilin = 'DOX' } `
                        -DataElementCode 'NEOIPC_SURVEILLANCE_END_AB_SUBST_01' -Confirm:$false -Verbose -WarningAction Continue 6>$null 3>&1 4>&1)
                $warning = @(for ($i = 0; $i -lt $records.Count; $i++) {
                        if ($records[$i] -is [System.Management.Automation.WarningRecord] -and $records[$i].Message -like '*EvEnd000005*') { $i }
                    })
                $question = @(for ($i = 0; $i -lt $records.Count; $i++) {
                        if ($records[$i] -is [System.Management.Automation.VerboseRecord] -and $records[$i].Message -like '*rewriting*') { $i }
                    })
                $warning.Count | Should -Be 1
                $question.Count | Should -Be 1
                $warning[0] | Should -BeLessThan $question[0]
            }

            It 'asks with impact High and takes a mandatory host' {
                $command = Get-Command Update-NeoIPCRecordedOptionCode
                $binding = $command.ScriptBlock.Attributes | Where-Object { $_ -is [System.Management.Automation.CmdletBindingAttribute] }
                $binding.ConfirmImpact | Should -Be 'High'
                $binding.SupportsShouldProcess | Should -BeTrue
                $command.Parameters['Hostname'].Attributes.Where({ $_ -is [System.Management.Automation.ParameterAttribute] }).Mandatory | Should -Contain $true
            }
        }

        Context 'what stops it before any write' {
            It 'refuses a code map that <Case> before any request' -ForEach @(
                @{ Case = 'is empty'; Map = @{}; Message = '*it maps no code*' }
                @{ Case = 'maps a code to itself'; Map = @{ DOX = 'DOX' }; Message = "*'DOX' is mapped to itself*" }
                @{ Case = 'maps to an old code'; Map = @{ Doxycilin = 'Metacylin'; Metacylin = 'DOX' }; Message = "*the new code 'Metacylin' of 'Doxycilin' is an old code as well*" }
                @{ Case = 'holds a blank code'; Map = @{ Doxycilin = ' ' }; Message = '*has a blank code*' }
            ) {
                $run = Invoke-Update @{ CodeMap = $Map } -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCRecordedOptionCodeInvalidCodeMap*'
                $run.Stop.Exception.Message | Should -BeLike $Message
                $script:Fake.Requests.Count | Should -Be 0
            }

            It 'stops before any other read when the account is no superuser' {
                $script:Fake.Authorities = @('F_TRACKED_ENTITY_INSTANCE_SEARCH_IN_ALL_ORGUNITS')
                $run = Invoke-Update -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCRecordedOptionCodeNotSuperuser*'
                @($script:Fake.Requests | ForEach-Object Path) | Should -Be @('api/me')
            }

            It 'stops on <Version>, which it is not verified on, before an event is read' -ForEach @(@{ Version = '2.41.11' }, @{ Version = '2.43.3' }) {
                $script:Fake.Version = $Version
                $run = Invoke-Update -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCRecordedOptionCodeUnverifiedVersion*'
                (Get-FakeTrackerRequest).Count | Should -Be 0
            }

            # 2.41.9, since 2.41.10 and later refuse to update the fixture's completed events (E1326,
            # BlockEntryFormAfterCompletionValidator, which 2.41.9 lacks).
            It 'rewrites on a release it is not verified on after a warning with -AllowUnverifiedVersion' {
                $script:Fake.Version = '2.41.9'
                $run = Invoke-Update @{ AllowUnverifiedVersion = $true }
                $run.Warnings.Count | Should -Be 1
                @($run.Results | Where-Object Done).Count | Should -Be 2
            }

            It 'names every problem with the metadata before reading an event' {
                $run = Invoke-Update @{ CodeMap = @{ AMK = 'DOX'; Doxycilin = 'XYZ' }; DataElementCode = 'NEOIPC_SURVEILLANCE_END_AB_SUBST_01', 'NEOIPC_SURVEILLANCE_END_AB_SUBST_02', 'NEOIPC_SURVEILLANCE_END_AB_SUBST_01_DAYS' } -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCRecordedOptionCodePrecondition*'
                $message = $run.Stop.Exception.Message
                $message | Should -BeLike "*'XYZ' is no current option code of NEOIPC_ANTIMICROBIAL_SUBSTANCES, the option set of NEOIPC_SURVEILLANCE_END_AB_SUBST_01*"
                $message | Should -BeLike "*'AMK' is still a current option code of NEOIPC_ANTIMICROBIAL_SUBSTANCES*"
                $message | Should -BeLike "*no data element with an option set in NEOIPC_CORE's stages has the code 'NEOIPC_SURVEILLANCE_END_AB_SUBST_02'*"
                $message | Should -BeLike "*has the code 'NEOIPC_SURVEILLANCE_END_AB_SUBST_01_DAYS'*"
                (Get-FakeTrackerRequest).Count | Should -Be 0
            }

            It 'stops naming every refusal of every request before any write, under -WhatIf too' -ForEach @(@{ WhatIf = $false }, @{ WhatIf = $true }) {
                $script:NeoIPCRecordedOptionCodeUpdateChunkSize = 1
                $script:Fake.Refuse['EvEnd000002'] = 'E1125'
                $script:Fake.Refuse['EvEnd000005'] = 'E1076'
                $run = Invoke-Update @{ WhatIf = $WhatIf } -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCRecordedOptionCodeRefused*'
                $run.Stop.Exception.Message | Should -BeLike "*DHIS2's validation refuses the changes of 2 events, so nothing was written*EvEnd000002: Event EvEnd000002 is refused. (E1125)*EvEnd000005: Event EvEnd000005 is refused. (E1076)*"
                (Get-FakePost 'VALIDATE').Count | Should -Be 2
                (Get-FakePost 'COMMIT').Count | Should -Be 0
                $run.Results.Count | Should -Be 0
            }

            It 'counts an event that draws several refusals once' {
                $script:Fake.Refuse['EvEnd000005'] = 'E1076'
                $script:Fake.RuleError['EvEnd000005'] = 'The substance days are fewer than the antibiotic days.'
                $run = Invoke-Update -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCRecordedOptionCodeRefused*'
                $run.Stop.Exception.Message | Should -BeLike "*DHIS2's validation refuses the changes of 1 event, so nothing was written*EvEnd000005: Event EvEnd000005 is refused. (E1076)*EvEnd000005: Generated by program rule*(E1300)*"
                (Get-FakePost 'COMMIT').Count | Should -Be 0
            }

            It 'stops naming every event a program rule refuses in DHIS2''s validation, before any write, under -WhatIf <WhatIf>' -ForEach @(@{ WhatIf = $false }, @{ WhatIf = $true }) {
                $script:NeoIPCRecordedOptionCodeUpdateChunkSize = 1
                $script:Fake.RuleError['EvEnd000005'] = 'The substance days are fewer than the antibiotic days.'
                $run = Invoke-Update @{ WhatIf = $WhatIf } -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCRecordedOptionCodeRefused*'
                # A backtick escapes in a wildcard pattern, so DHIS2's backticks are doubled.
                $run.Stop.Exception.Message | Should -BeLike '*DHIS2''s validation refuses the changes of 1 event, so nothing was written*EvEnd000005: Generated by program rule (``PrlError001``) - ``The substance days are fewer than the antibiotic days.`` (E1300)*'
                (Get-FakePost 'VALIDATE').Count | Should -Be 2
                (Get-FakePost 'COMMIT').Count | Should -Be 0
                $run.Results.Count | Should -Be 0
                (Get-FakeEvent 'EvEnd000002').Values['DeSubst0001'] | Should -BeExactly 'Doxycilin'
                (Get-FakeEvent 'EvEnd000005').Values['DeSubst0001'] | Should -BeExactly 'Doxycilin'
            }

            It 'refuses every event stored as VISITED, which DHIS2 would store as ACTIVE, before any import, under -WhatIf <WhatIf>' -ForEach @(@{ WhatIf = $false }, @{ WhatIf = $true }) {
                Add-FakeEvent 'EvEnd000007' 'StgEnd00001' 'TePat000002' @{ DeSubst0001 = 'Doxycilin' }
                (Get-FakeEvent 'EvEnd000002').Status = 'VISITED'
                (Get-FakeEvent 'EvEnd000007').Status = 'VISITED'
                $run = Invoke-Update @{ WhatIf = $WhatIf } -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCRecordedOptionCodeRefused*'
                $run.Stop.Exception.Message | Should -BeLike '*EvEnd000002*EvEnd000007*'
                $run.Stop.Exception.Message | Should -BeLike '*VISITED*ACTIVE*'
                $script:Fake.Posts.Count | Should -Be 0 -Because 'nothing is validated or written'
                $run.Results.Count | Should -Be 0
                foreach ($uid in 'EvEnd000002', 'EvEnd000005', 'EvEnd000007') {
                    (Get-FakeEvent $uid).Values['DeSubst0001'] | Should -BeExactly 'Doxycilin'
                }
                (Get-FakeEvent 'EvEnd000002').Status | Should -BeExactly 'VISITED'
                (Get-FakeEvent 'EvEnd000007').Status | Should -BeExactly 'VISITED'
            }

            # 2.40.12 maps the two fields of a user one by one (EventMapper.buildUserInfo), so an assigned user can come
            # with its uid alone.
            It 'refuses every event of which DHIS2 would clear <What>, before any import, under -WhatIf <WhatIf> and -AcceptClearedStoredBy <Accept>' -ForEach @(
                @{ What = 'the only word on who entered it'; Edit = { param($E) $E.CreatedBy = $null }; Reason = '*no username of its creator*cannot be compared*only word on who entered the event*'; WhatIf = $false; Accept = $false }
                @{ What = 'the only word on who entered it'; Edit = { param($E) $E.CreatedBy = $null }; Reason = '*no username of its creator*cannot be compared*only word on who entered the event*'; WhatIf = $true; Accept = $false }
                @{ What = 'the only word on who entered it'; Edit = { param($E) $E.CreatedBy = $null }; Reason = '*no username of its creator*cannot be compared*only word on who entered the event*'; WhatIf = $false; Accept = $true }
                @{ What = 'an account that cannot be compared with a creator named by the uid alone'; Edit = { param($E) $E.Other['createdBy'] = [ordered]@{ uid = 'UsEntry0001' } }; Reason = '*no username of its creator*cannot be compared*'; WhatIf = $false; Accept = $true }
                @{ What = 'an account other than its creator'; Edit = { param($E) $E.CreatedBy = 'other.user' }; Reason = '*another account than that of the creator*last full save*createdBy stays*-AcceptClearedStoredBy*'; WhatIf = $false; Accept = $false }
                @{ What = 'an account other than its creator'; Edit = { param($E) $E.CreatedBy = 'other.user' }; Reason = '*another account than that of the creator*last full save*createdBy stays*-AcceptClearedStoredBy*'; WhatIf = $true; Accept = $false }
                @{ What = 'an account that differs from its creator in letter case alone'; Edit = { param($E) $E.CreatedBy = 'Entry.User' }; Reason = '*another account than that of the creator*'; WhatIf = $false; Accept = $false }
                @{ What = 'the assigned user'; Edit = { param($E) $E.AssignedUser = 'other.user' }; Reason = '*assignedUser*'; WhatIf = $false; Accept = $false }
                @{ What = 'the assigned user'; Edit = { param($E) $E.AssignedUser = 'other.user' }; Reason = '*assignedUser*'; WhatIf = $true; Accept = $false }
                @{ What = 'the assigned user'; Edit = { param($E) $E.AssignedUser = 'other.user' }; Reason = '*assignedUser*'; WhatIf = $false; Accept = $true }
                @{ What = 'an assigned user that DHIS2 names by its uid alone'; Edit = { param($E) $E.Other['assignedUser'] = [ordered]@{ uid = 'UsAssign001' } }; Reason = '*assignedUser*'; WhatIf = $false; Accept = $false }
            ) {
                $e = Get-FakeEvent 'EvEnd000005'
                & $Edit $e
                $was = $e.EventStoredBy, $e.CreatedBy, $e.AssignedUser
                $run = Invoke-Update @{ WhatIf = $WhatIf; AcceptClearedStoredBy = $Accept } -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCRecordedOptionCodeRefused*'
                $message = $run.Stop.Exception.Message
                $message | Should -BeLike $Reason
                $message | Should -Match '(?m)^  EvEnd000005$'
                $message | Should -Not -BeLike '*EvEnd000002*' -Because 'that event loses nothing'
                $message | Should -Not -Match '(?i)(entry|other)\.user' -Because 'an account names a person'
                $script:Fake.Posts.Count | Should -Be 0 -Because 'nothing is validated or written'
                $run.Results.Count | Should -Be 0
                foreach ($uid in 'EvEnd000002', 'EvEnd000005') { (Get-FakeEvent $uid).Values['DeSubst0001'] | Should -BeExactly 'Doxycilin' }
                $e.EventStoredBy, $e.CreatedBy, $e.AssignedUser | Should -Be $was
            }

            # 2.40.12 clears both on every update of an event whose status is not COMPLETED
            # (EventTrackerConverterService.from, 244-247), as the fake's commit does.
            It 'refuses every event that is not completed but holds a completion date or user, which DHIS2 would clear, before any import, under -WhatIf <WhatIf>' -ForEach @(@{ WhatIf = $false }, @{ WhatIf = $true }) {
                Add-FakeEvent 'EvEnd000007' 'StgEnd00001' 'TePat000002' @{ DeSubst0001 = 'Doxycilin' }
                $both = Get-FakeEvent 'EvEnd000002'
                $both.Status = 'ACTIVE'
                $userOnly = Get-FakeEvent 'EvEnd000005'
                $userOnly.Status = 'ACTIVE'
                $userOnly.CompletedAt = $null
                $clean = Get-FakeEvent 'EvEnd000007'
                $clean.Status = 'ACTIVE'
                $clean.CompletedAt = $null
                $clean.CompletedBy = $null
                Add-FakeEvent 'EvEnd000008' 'StgEnd00001' 'TePat000002' @{ DeSubst0001 = 'Doxycilin' }
                $dateOnly = Get-FakeEvent 'EvEnd000008'
                $dateOnly.Status = 'ACTIVE'
                $dateOnly.CompletedAt = '2024-03-04T10:00:00.000'
                $dateOnly.CompletedBy = $null
                $run = Invoke-Update @{ WhatIf = $WhatIf } -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCRecordedOptionCodeRefused*'
                $message = $run.Stop.Exception.Message
                $message | Should -BeLike '*EvEnd000002*'
                $message | Should -BeLike '*EvEnd000005*'
                $message | Should -BeLike '*EvEnd000008 (ACTIVE; completedAt "2024-03-04T10:00:00.000")*' -Because 'a completion date alone is cleared too'
                $message | Should -Not -BeLike '*EvEnd000007*' -Because 'an event without a completion date or user loses nothing'
                $message | Should -BeLike '*completedAt*'
                $message | Should -BeLike '*EvEnd000005 (ACTIVE; completedBy)*'
                $message | Should -Not -Match '(?i)entry\.user' -Because 'an account names a person'
                $message | Should -BeLike '*clear*'
                $script:Fake.Posts.Count | Should -Be 0 -Because 'nothing is validated or written'
                $run.Results.Count | Should -Be 0
                foreach ($uid in 'EvEnd000002', 'EvEnd000005', 'EvEnd000007', 'EvEnd000008') {
                    (Get-FakeEvent $uid).Values['DeSubst0001'] | Should -BeExactly 'Doxycilin'
                }
                $dateOnly.CompletedAt | Should -BeExactly '2024-03-04T10:00:00.000'
                $both.CompletedAt | Should -BeExactly '2024-03-02T09:16:00.000'
                $both.CompletedBy | Should -BeExactly 'entry.user'
                $userOnly.CompletedBy | Should -BeExactly 'entry.user'
            }

            # In the validation DHIS2 adds an ASSIGN rule's value to the event and validates it against its data element
            # (EventRuleEngineValidator, DataValuesValidator), which the write, running no rule, does not.
            It 'stops naming each event whose value assigned by a program rule DHIS2''s validation refuses, before any write' {
                $script:Fake.Assign = @{ DataElement = 'DePatDays01'; Stage = 'StgEnd00001'; Value = '-2'; ValueType = 'INTEGER_ZERO_OR_POSITIVE' }
                $run = Invoke-Update -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCRecordedOptionCodeRefused*'
                $message = $run.Stop.Exception.Message
                $message | Should -BeLike '*DHIS2''s validation refuses the changes of 2 events, so nothing was written*'
                $message | Should -Not -BeLike '*would refuse*' -Because 'the write, which runs no rule, would not refuse it'
                $message | Should -BeLike '*EvEnd000002: DataElement ``DePatDays01`` is not valid: ``value_not_zero_or_positive_integer`` (E1302)*'
                $message | Should -BeLike '*EvEnd000005: DataElement ``DePatDays01`` is not valid: ``value_not_zero_or_positive_integer`` (E1302)*'
                (Get-FakePost 'COMMIT').Count | Should -Be 0
                $run.Results.Count | Should -Be 0
                (Get-FakeEvent 'EvEnd000002').Values['DeSubst0001'] | Should -BeExactly 'Doxycilin'
            }

            It 'stops before any write when a validation is answered with <Answer> rather than an import report' -ForEach @(@{ Answer = 'WebMessage' }, @{ Answer = 'Text' }) {
                $script:Fake.ValidateAnswer = $Answer
                $run = Invoke-Update -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCRecordedOptionCodeValidationFailed*'
                $run.Stop.Exception.Message | Should -BeLike '*no import report of its own*nothing was written*'
                (Get-FakePost 'COMMIT').Count | Should -Be 0
            }

            It 'stops before any write when a validation ends in an error that names no reason but its message, under -WhatIf <WhatIf>' -ForEach @(@{ WhatIf = $false }, @{ WhatIf = $true }) {
                $script:Fake.ValidateThrows = $true
                $run = Invoke-Update @{ WhatIf = $WhatIf } -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCRecordedOptionCodeRefused*'
                $run.Stop.Exception.Message | Should -BeLike '*refuses the changes of 2 events, so nothing was written*the 2 events from EvEnd000002: Exception:could not read*'
                $run.Results.Count | Should -Be 0
                (Get-FakePost 'COMMIT').Count | Should -Be 0
            }

            It 'counts every event of a request that a refusal without an event refuses' {
                $script:Fake.Refuse[''] = 'E9999'
                $run = Invoke-Update -AllowStop
                $run.Stop.Exception.Message | Should -BeLike '*refuses the changes of 2 events, so nothing was written*the 2 events from EvEnd000002: *(E9999)*'
                (Get-FakePost 'COMMIT').Count | Should -Be 0
            }

            It 'stops before any write when the report on a validation <Case>' -ForEach @(
                @{ Case = 'names an event the request did not carry'; Knob = 'ForeignOnValidate'; Uid = 'EvOther0001' }
                @{ Case = 'lists an event as written'; Knob = 'WrittenOnValidate'; Uid = 'EvEnd000002' }
            ) {
                $script:Fake.$Knob = @($Uid)
                $run = Invoke-Update -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCRecordedOptionCodeValidationFailed*'
                $run.Stop.Exception.Message | Should -BeLike "*names events as written or names events the request did not carry ($Uid)*"
                (Get-FakePost 'COMMIT').Count | Should -Be 0
            }

            It 'stops when DHIS2 answers the read of one event with another' {
                $script:Fake.AnswerWithEvent['EvEnd000002'] = 'EvEnd000005'
                $run = Invoke-Update -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCTrackerReadUnexpectedItem*'
                $script:Fake.Posts.Count | Should -Be 0
            }

            It 'takes the code of a data element in its own letter case alone' {
                $run = Invoke-Update @{ DataElementCode = 'neoipc_surveillance_end_ab_subst_01' } -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCRecordedOptionCodePrecondition*'
                $script:Fake.Posts.Count | Should -Be 0
            }
        }

        Context 'what stops it after a write' {
            # Whatever DHIS2 answered, reading the events back shows what became of each. A later run reads only events that
            # still hold an old code, so nothing would say so again.
            It 'reads every event of a request back and says what became of them, when <Case>' -ForEach @(
                @{ Case = 'the answer to the write does not arrive'; Done = 2; Says = 'shows each as the rewrite should have left it'; Why = 'The response ended prematurely.' }
                @{ Case = 'the report lists fewer events than the request carried'; Done = 2; Says = 'shows each as the rewrite should have left it'; Why = 'DHIS2''s report lists 1 of the 2 events as written' }
                @{ Case = 'the report names an event the request did not carry'; Done = 2; Says = 'shows each as the rewrite should have left it'; Why = 'DHIS2''s report names events the request did not carry (EvOther0001)' }
                @{ Case = 'the answer to the write is no import report'; Done = 2; Says = 'shows each as the rewrite should have left it'; Why = 'The write was answered with HTTP 502 and no import report of DHIS2''s own' }
                # DHIS2 gives this answer for an exception before its commit, as here, and for one after it alike.
                @{ Case = 'the write ends in an error without an error report'; Done = 0; Says = '2 of its 2 events hold what they held before'; Why = 'DHIS2 ended the request with the status ERROR and no error report (Exception:could not execute statement)' }
            ) {
                switch ($Case) {
                    'the answer to the write is no import report' { $script:Fake.CommitText = $true }
                    'the write ends in an error without an error report' { $script:Fake.FailCommit = 1 }
                    'the answer to the write does not arrive' { $script:Fake.LoseCommitAnswer = $true }
                    'the report lists fewer events than the request carried' { $null = $script:Fake.UnlistedOnCommit.Add('EvEnd000005') }
                    'the report names an event the request did not carry' { $script:Fake.ForeignOnCommit = @('EvOther0001') }
                }
                $run = Invoke-Update -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCRecordedOptionCodeWriteFailed*'
                $message = $run.Stop.Exception.Message
                $message | Should -BeLike "*$Done of 2 values were rewritten and read back when the request for the 2 events from EvEnd000002 stopped the run*$Says*Run the call again*"
                $message.Contains($Why) | Should -BeTrue -Because "the message says why: $message"
                $message | Should -Not -BeLike '*by hand*' -Because 'the read-back leaves nothing open'
                $run.Results.Count | Should -Be 0

                $script:Fake.FailCommit = 0
                $script:Fake.LoseCommitAnswer = $script:Fake.CommitText = $false
                $script:Fake.UnlistedOnCommit.Clear()
                $script:Fake.ForeignOnCommit = @()
                (Invoke-Update).Results.Count | Should -Be (2 - $Done) -Because 'a later run rewrites what is left, and nothing twice'
            }

            # The events are read back in the order of the request, EvEnd000002 first.
            It 'names what it found changed and what it could not read back, each event for itself, when the <Position> read fails' -ForEach @(
                @{ Position = 'last'; Changed = 'EvEnd000002'; Unread = 'EvEnd000005' }
                @{ Position = 'first'; Changed = 'EvEnd000005'; Unread = 'EvEnd000002' }
            ) {
                $script:Fake.AlterOnCommit = $Changed
                $null = $script:Fake.FailReadAfterCommit.Add($Unread)
                $run = Invoke-Update -AllowStop
                $message = $run.Stop.Exception.Message
                $message | Should -BeLike "*0 of 2 values were rewritten and read back*Reading its events back found*${Changed}: its occurredAt changed*"
                $message | Should -BeLike "*could not be read back*compare the rest of it with the backup*$Unread (*: Doxycilin to DOX): HTTP 503: Service Unavailable*Settle by hand*"
                $message | Should -Not -BeLike '*hold what they held before*'
            }

            # DHIS2 imports in the thread of the request, which goes on when a proxy, or the caller, has given up on the
            # answer. An event read back as it was may therefore be written a moment later.
            It 'calls no event unwritten while DHIS2 may still be at the request, when <Case>' -ForEach @(
                @{ Case = 'no answer arrives'; Knob = 'LoseCommitAnswer'; Kept = @('EvEnd000002', 'EvEnd000005') }
                @{ Case = 'a proxy answers in its place'; Knob = 'CommitText'; Kept = @('EvEnd000002', 'EvEnd000005') }
                @{ Case = 'the write ends between two read-backs'; Knob = 'LoseCommitAnswer'; Kept = @('EvEnd000002') }
            ) {
                $script:Fake.$Knob = $true
                foreach ($uid in $Kept) { $null = $script:Fake.KeepValueOnCommit.Add($uid) }
                $run = Invoke-Update -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCRecordedOptionCodeWriteFailed*'
                $message = $run.Stop.Exception.Message
                $message | Should -BeLike "*$(2 - $Kept.Count) of 2 values were rewritten and read back*DHIS2 may still be writing them*-WhatIf*Settle by hand*Then run the call again*"
                foreach ($uid in 'EvEnd000002', 'EvEnd000005') {
                    $message -clike "*  $uid (*: Doxycilin to DOX)*" | Should -Be ($uid -cin $Kept) -Because "only an event that was read back as it was is open: $message"
                }
                $message | Should -Not -BeLike '*nothing was written of them*'
                $message | Should -Not -BeLike '*could not be read back*'
                $message | Should -Not -BeLike '*shows each as the rewrite should have left it*'
            }

            # The event still holds its old code, but something has cleared its storedBy, as only an update does.
            It 'does not call an event untouched, or the write open, when only its storedBy is gone after a request without an answer' {
                $script:Fake.LoseCommitAnswer = $true
                $null = $script:Fake.KeepValueOnCommit.Add('EvEnd000005')
                $script:Fake.EditOnCommit['EvEnd000005'] = { param($E) $E.EventStoredBy = $null }
                $run = Invoke-Update -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCRecordedOptionCodeWriteFailed*'
                $message = $run.Stop.Exception.Message
                $message | Should -BeLike '*1 of 2 values were rewritten and read back*Reading its events back found*EvEnd000005: the value of the data element DeSubst0001 is "Doxycilin", not the new code "DOX"*Settle by hand*'
                $message | Should -BeLike '*EvEnd000005: its storedBy changed from an account to none*' -Because 'whoever settles the event by hand has to know of it'
                $message | Should -Not -BeLike '*EvEnd000002: its storedBy*' -Because 'that event was rewritten, and its loss is the one announced'
                $message | Should -Not -BeLike '*DHIS2 may still be writing them*'
                $message | Should -Not -BeLike '*nothing was written of them*'
            }

            It 'has an event settled by hand that could not be read back, also when nothing else is open' {
                $null = $script:Fake.FailReadAfterCommit.Add('EvEnd000005')
                $run = Invoke-Update -AllowStop
                $message = $run.Stop.Exception.Message
                $message | Should -BeLike '*1 of 2 values were rewritten and read back*could not be read back*EvEnd000005 (*: Doxycilin to DOX): HTTP 503: Service Unavailable*Settle by hand*'
                $message | Should -Not -BeLike '*  EvEnd000002*' -Because 'that event was read back as it should be'
            }

            It 'does not call a request as it should be while an event of it could not be read back' {
                $null = $script:Fake.UnlistedOnCommit.Add('EvEnd000005')
                $null = $script:Fake.FailReadAfterCommit.Add('EvEnd000005')
                $run = Invoke-Update -AllowStop
                $message = $run.Stop.Exception.Message
                $message | Should -BeLike '*lists 1 of the 2 events as written*could not be read back*EvEnd000005 (*'
                $message | Should -Not -BeLike '*shows each as the rewrite should have left it*'
            }

            It 'counts the values of the requests before, and names the events of the stopped request alone' {
                $script:NeoIPCRecordedOptionCodeUpdateChunkSize = 1
                $script:Fake.AlterOnCommit = 'EvEnd000005'
                $run = Invoke-Update -AllowStop
                $message = $run.Stop.Exception.Message
                $message | Should -BeLike '*1 of 2 values were rewritten and read back when the request for the 1 event from EvEnd000005 stopped the run*EvEnd000005: its occurredAt changed*'
                $message | Should -Not -BeLike '*EvEnd000002*'
            }

            It 'stops naming what a write changed beside the values: <Field>' -ForEach @(
                @{ Field = 'its status'; Uid = 'EvEnd000005'; FromTo = '"COMPLETED" to "ACTIVE"'; Edit = { param($E) $E.Status = 'ACTIVE' } }
                @{ Field = 'its completedAt'; Uid = 'EvEnd000005'; FromTo = '"2024-03-02T09:16:00.000" to none'; Edit = { param($E) $E.CompletedAt = $null } }
                @{ Field = 'its completedBy'; Uid = 'EvEnd000005'; FromTo = 'an account to another account'; Edit = { param($E) $E.CompletedBy = 'admin' } }
                @{ Field = 'its orgUnit'; Uid = 'EvEnd000005'; FromTo = '"OuDeptA0001" to "OuDeptB0001"'; Edit = { param($E) $E.OrgUnit = 'OuDeptB0001' } }
                @{ Field = 'its scheduledAt'; Uid = 'EvEnd000005'; FromTo = '"2024-03-01T00:00:00.000" to none'; Edit = { param($E) $E.ScheduledAt = $null } }
                @{ Field = 'its geometry'; Uid = 'EvEnd000005'; FromTo = '{"type":"Point","coordinates":[13.4,52.5]} to none'; Edit = { param($E) $E.Geometry = $null } }
                @{ Field = 'its trackedEntity'; Uid = 'EvEnd000005'; FromTo = '"TePat000001" to "TePat000002"'; Edit = { param($E) $E.Other['trackedEntity'] = 'TePat000002' } }
                @{ Field = 'its deleted'; Uid = 'EvEnd000005'; FromTo = 'false to true'; Edit = { param($E) $E.Other['deleted'] = $true } }
                @{ Field = 'its storedBy'; Uid = 'EvEnd000005'; FromTo = 'an account to another account'; Edit = { param($E) $E.Other['storedBy'] = 'Entry.User' } }
                @{ Field = 'its createdAt'; Uid = 'EvEnd000005'; FromTo = '"2024-03-01T09:15:01.000" to "2026-12-22T10:00:00.000"'; Edit = { param($E) $E.Other['createdAt'] = '2026-12-22T10:00:00.000' } }
                @{ Field = 'its programStage'; Uid = 'EvEnd000005'; FromTo = '"StgEnd00001" to "StgBsi00001"'; Edit = { param($E) $E.Other['programStage'] = 'StgBsi00001' } }
                @{ Field = 'its enrollment'; Uid = 'EvEnd000005'; FromTo = '"EnPat000001" to "EnOther0001"'; Edit = { param($E) $E.Other['enrollment'] = 'EnOther0001' } }
                @{ Field = 'its updatedAtClient'; Uid = 'EvEnd000005'; FromTo = '"2024-03-02T09:15:00.000" to "2026-12-22T10:00:00.000"'; Edit = { param($E) $E.Other['updatedAtClient'] = '2026-12-22T10:00:00.000' } }
                @{ Field = 'its attributeOptionCombo'; Uid = 'EvEnd000005'; FromTo = '"HllvX50cXC0" to "AocOther001"'; Edit = { param($E) $E.Other['attributeOptionCombo'] = 'AocOther001' } }
                @{ Field = 'its attributeCategoryOptions'; Uid = 'EvEnd000005'; FromTo = 'none to "xYerKDKCefk"'; Edit = { param($E) $E.Other['attributeCategoryOptions'] = 'xYerKDKCefk' } }
                @{ Field = 'its assignedUser'; Uid = 'EvEnd000005'; FromTo = 'none to an account'; Edit = { param($E) $E.AssignedUser = 'admin' } }
                @{ Field = 'its createdBy'; Uid = 'EvEnd000005'; FromTo = 'an account to none'; Edit = { param($E) $E.CreatedBy = $null } }
                # The account's UID alone: another account with the same username.
                @{ Field = 'its createdBy'; Uid = 'EvEnd000005'; FromTo = 'an account to another account'; Edit = { param($E) $E.Other['createdBy'] = [ordered]@{ uid = 'UsOther0001'; username = 'entry.user' } } }
                @{ Field = 'the value of the data element DeDays00001: value'; Uid = 'EvEnd000002'; FromTo = 'none to "9"'; Edit = { param($E) $E.Values['DeDays00001'] = '9' } }
                @{ Field = 'the value of the data element DeDays00001: createdAt'; Uid = 'EvEnd000005'; FromTo = '"2024-03-01T09:15:01.000" to "2026-12-22T10:00:00.000"'; Edit = { param($E) $E.OtherOfValue['DeDays00001'] = @{ createdAt = '2026-12-22T10:00:00.000' } } }
                @{ Field = 'the value of the data element DeDays00001: providedElsewhere'; Uid = 'EvEnd000005'; FromTo = 'false to true'; Edit = { param($E) $E.OtherOfValue['DeDays00001'] = @{ providedElsewhere = $true } } }
            ) {
                $script:Fake.EditOnCommit[$Uid] = $Edit
                $run = Invoke-Update -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCRecordedOptionCodeWriteFailed*'
                $run.Stop.Exception.Message.Contains("${Uid}: $Field changed from $FromTo") | Should -BeTrue -Because "the read-back shows it: $($run.Stop.Exception.Message)"
                $run.Stop.Exception.Message | Should -Not -Match '(?i)entry\.user|"admin"' -Because 'an account names a person'
                $run.Results.Count | Should -Be 0
            }

            # The switch accepts that storedBy is gone, and nothing else of what the read-back finds.
            It 'stops under -AcceptClearedStoredBy as well when a write changed <What>' -ForEach @(
                @{ What = 'the creator'; Edit = { param($E) $E.CreatedBy = 'admin' }; Difference = 'EvEnd000005: its createdBy changed from an account to another account' }
                @{ What = 'the creator to none'; Edit = { param($E) $E.CreatedBy = $null }; Difference = 'EvEnd000005: its createdBy changed from an account to none' }
                @{ What = 'storedBy to another account'; Edit = { param($E) $E.EventStoredBy = 'admin' }; Difference = 'EvEnd000005: its storedBy changed from an account to another account' }
            ) {
                (Get-FakeEvent 'EvEnd000005').CreatedBy = 'other.user'
                $script:Fake.EditOnCommit['EvEnd000005'] = $Edit
                $run = Invoke-Update @{ AcceptClearedStoredBy = $true } -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCRecordedOptionCodeWriteFailed*'
                $run.Stop.Exception.Message | Should -BeLike "*1 of 2 values were rewritten and read back*$Difference*Settle by hand*"
                $run.Results.Count | Should -Be 0
            }

            It 'stops when DHIS2 keeps a value whose new code differs from it in letter case alone' {
                $null = $script:Fake.KeepValueOnCommit.Add('EvEnd000003')
                $run = Invoke-Update @{ CodeMap = @{ amk = 'AMK' } } -AllowStop
                $run.Stop.Exception.Message | Should -BeLike '*EvEnd000003: the value of the data element DeSubst0001 is "amk", not the new code "AMK"*'
            }

            It 'names the values done when DHIS2 refuses a request, leaving the rest to a later run' {
                $script:NeoIPCRecordedOptionCodeUpdateChunkSize = 1
                $script:Fake.RefuseCommit['EvEnd000005'] = 'E1083'
                $run = Invoke-Update -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCRecordedOptionCodeWriteFailed*'
                $run.Stop.Exception.Message | Should -BeLike '*1 of 2 values were rewritten and read back before the request for the 1 event from EvEnd000005 failed, of which nothing was written; run the call again*DHIS2 refused the request: EvEnd000005 Event EvEnd000005 is refused. (E1083)*'
                (Get-FakeEvent 'EvEnd000002').Values['DeSubst0001'] | Should -BeExactly 'DOX'
                (Get-FakeEvent 'EvEnd000005').Values['DeSubst0001'] | Should -BeExactly 'Doxycilin'

                $script:Fake.RefuseCommit.Clear()
                $rerun = Invoke-Update
                @($rerun.Results | ForEach-Object Event) | Should -Be @('EvEnd000005') -Because 'a later run reads afresh and finds only what is left'
                (Get-FakeEvent 'EvEnd000005').Values['DeSubst0001'] | Should -BeExactly 'DOX'
            }

            # A commit runs no program rule, and 2.40.12 raises no other warning for these updates, so any warning is
            # unforeseen.
            It 'stops after a request whose report carries the warning <Code>, naming it' -ForEach @(@{ Code = 'E1308' }, @{ Code = 'E1120' }) {
                $script:NeoIPCRecordedOptionCodeUpdateChunkSize = 1
                $script:Fake.CommitWarning['EvEnd000002'] = $Code
                $run = Invoke-Update -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCRecordedOptionCodeWriteFailed*'
                $run.Stop.Exception.Message | Should -BeLike "*1 of 2 values were rewritten and read back when the request for the 1 event from EvEnd000002 stopped the run*warned of what the rewrite did not foresee*EvEnd000002*$Code*Settle by hand*"
                (Get-FakePost 'VALIDATE').Count | Should -Be 2
                (Get-FakePost 'COMMIT').Count | Should -Be 1 -Because 'the run stops after that request'
                $run.Results.Count | Should -Be 0
                (Get-FakeEvent 'EvEnd000005').Values['DeSubst0001'] | Should -BeExactly 'Doxycilin'
            }

            It 'reads back a request whose report carries a warning, and names both the warning and what changed' {
                $script:NeoIPCRecordedOptionCodeUpdateChunkSize = 1
                $script:Fake.CommitWarning['EvEnd000002'] = 'E1120'
                $script:Fake.AlterOnCommit = 'EvEnd000002'
                $run = Invoke-Update -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCRecordedOptionCodeWriteFailed*'
                $run.Stop.Exception.Message | Should -BeLike '*warned of what the rewrite did not foresee*EvEnd000002*E1120*Reading its events back found*EvEnd000002: its occurredAt changed*'
                (Get-FakePost 'COMMIT').Count | Should -Be 1 -Because 'the run stops after that request'
            }

            It 'stops when DHIS2 reports an event written that still holds its old code' {
                $null = $script:Fake.KeepValueOnCommit.Add('EvEnd000002')
                $run = Invoke-Update -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCRecordedOptionCodeWriteFailed*'
                $run.Stop.Exception.Message | Should -BeLike '*1 of 2 values were rewritten and read back*EvEnd000002: the value of the data element DeSubst0001 is "Doxycilin", not the new code "DOX"*'
                $run.Results.Count | Should -Be 0 -Because 'no change is returned as done'
                (Get-FakeEvent 'EvEnd000002').Values['DeSubst0001'] | Should -BeExactly 'Doxycilin'
            }

            # The read-back compares with step 5's read, so it cannot see an edit the write set back to that read; only a
            # read directly before the write can.
            It 'stops before the request of an event that changed since step 5''s read, writing nothing of it, when <Case>' -ForEach @(
                @{ Case = 'its occurredAt changed'; Difference = 'EvEnd000005: its occurredAt changed from "2024-03-01T00:00:00.000" to "2024-02-28T00:00:00.000"' }
                @{ Case = 'the value to rewrite changed'; Difference = 'EvEnd000005: the value of the data element DeSubst0001: value changed from "Doxycilin" to "AMK"' }
            ) {
                $script:NeoIPCRecordedOptionCodeUpdateChunkSize = 1
                $script:Fake.EditOnValidate['EvEnd000005'] = if ($Case -ceq 'its occurredAt changed') { { param($E) $E.OccurredAt = '2024-02-28T00:00:00.000' } }
                else { { param($E) $E.Values['DeSubst0001'] = 'AMK'; $E.StoredBy['DeSubst0001'] = 'other.user' } }
                $run = Invoke-Update -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCRecordedOptionCodeWriteFailed*'
                $message = $run.Stop.Exception.Message
                $message | Should -BeLike '*1 of 2 values were rewritten and read back*'
                $message | Should -BeLike '*nothing of that request was written*'
                $message | Should -BeLike "*$Difference*"
                @(Get-FakePost 'COMMIT' | ForEach-Object { $_.Events[0]['event'] }) | Should -Be @('EvEnd000002') -Because 'the run stops before the request of the changed event'
                $run.Results.Count | Should -Be 0
                (Get-FakeEvent 'EvEnd000002').Values['DeSubst0001'] | Should -BeExactly 'DOX'
                $changed = Get-FakeEvent 'EvEnd000005'
                if ($Case -ceq 'its occurredAt changed') {
                    $changed.OccurredAt | Should -BeExactly '2024-02-28T00:00:00.000' -Because 'the user''s edit is kept'
                    $changed.Values['DeSubst0001'] | Should -BeExactly 'Doxycilin'
                }
                else {
                    $changed.Values['DeSubst0001'] | Should -BeExactly 'AMK' -Because 'the user''s edit is kept'
                    $changed.StoredBy['DeSubst0001'] | Should -BeExactly 'other.user'
                }
            }

            # Before a request the run's own update has cleared nothing yet, so a storedBy that is gone is somebody else's
            # update, also where the caller accepts the loss.
            It 'stops before the request of an event whose storedBy has gone since step 5''s read, writing nothing of it, under -AcceptClearedStoredBy <Accept>' -ForEach @(@{ Accept = $false }, @{ Accept = $true }) {
                $script:NeoIPCRecordedOptionCodeUpdateChunkSize = 1
                $script:Fake.EditOnValidate['EvEnd000005'] = { param($E) $E.EventStoredBy = $null }
                $run = Invoke-Update @{ AcceptClearedStoredBy = $Accept } -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCRecordedOptionCodeWriteFailed*'
                $run.Stop.Exception.Message | Should -BeLike '*1 of 2 values were rewritten and read back*nothing of that request was written*EvEnd000005: its storedBy changed from an account to none*'
                @(Get-FakePost 'COMMIT' | ForEach-Object { $_.Events[0]['event'] }) | Should -Be @('EvEnd000002') -Because 'the run stops before the request of the changed event'
                (Get-FakeEvent 'EvEnd000005').Values['DeSubst0001'] | Should -BeExactly 'Doxycilin'
            }

            It 'stops before the request of an event that cannot be read again, writing nothing of it' {
                $script:NeoIPCRecordedOptionCodeUpdateChunkSize = 1
                $script:Fake.EditOnValidate['EvEnd000005'] = { param($E) $E.Deleted = $true }
                $run = Invoke-Update -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCRecordedOptionCodeWriteFailed*'
                $run.Stop.Exception.Message | Should -BeLike '*1 of 2 values were rewritten and read back*nothing of that request was written, since reading its events again before it failed*'
                @(Get-FakePost 'COMMIT' | ForEach-Object { $_.Events[0]['event'] }) | Should -Be @('EvEnd000002') -Because 'the run stops before the request of the event it cannot read'
                (Get-FakeEvent 'EvEnd000005').Values['DeSubst0001'] | Should -BeExactly 'Doxycilin'
            }

            It 'stops naming what the read-back found changed beyond the rewrite' {
                $script:Fake.AlterOnCommit = 'EvEnd000005'
                $run = Invoke-Update -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCRecordedOptionCodeWriteFailed*'
                $run.Stop.Exception.Message | Should -BeLike '*1 of 2 values*Reading its events back found*EvEnd000005: its occurredAt changed from "2024-03-01T00:00:00.000" to "2024-02-29T00:00:00.000"*'
            }

            It 'finds a field that an update leaving it out clears' {
                $fields = $script:NeoIPCEventUpdateFields
                try {
                    $script:NeoIPCEventUpdateFields = @($fields | Where-Object { $_ -cne 'createdAtClient' })
                    $run = Invoke-Update -AllowStop
                }
                finally { $script:NeoIPCEventUpdateFields = $fields }
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCRecordedOptionCodeWriteFailed*'
                $run.Stop.Exception.Message | Should -BeLike '*EvEnd000002: its createdAtClient changed from "2024-03-01T09:15:00.000" to none*'
            }
        }

        Context 'its surface' {
            It 'documents every parameter' {
                $help = Get-Help Update-NeoIPCRecordedOptionCode -Full
                foreach ($name in 'Auth', 'Hostname', 'Scheme', 'Port', 'CodeMap', 'DataElementCode', 'AcceptClearedStoredBy', 'AllowUnverifiedVersion', 'WhatIf', 'Confirm') {
                    ($help.parameters.parameter | Where-Object name -EQ $name).description.Text | Should -Not -BeNullOrEmpty -Because "-$name needs help"
                }
            }

            It 'has a table view that fits 120 columns' {
                $view = Get-FormatData -TypeName 'NeoIPC.RecordedOptionCodeChange'
                $headers = @($view.FormatViewDefinition[0].Control.Headers)
                $headers.Count | Should -Be 6
                (($headers | Measure-Object -Property Width -Sum).Sum + $headers.Count - 1) | Should -BeLessOrEqual 120
            }
        }
    }

    Describe 'Remove-NeoIPCUnlistedOption' {
        BeforeEach { New-FakeOptionInstance '2.40.12'; Set-FakeOptionMock }

        Context 'the deletes' {
            It 'deletes each option, reads it back as gone, and returns each as Deleted, on <Version>' -ForEach @(@{ Version = '2.40.12' }, @{ Version = '2.41.11' }) {
                New-FakeOptionInstance $Version
                $run = Invoke-Remove
                @($run.Results | ForEach-Object { '{0}|{1}|{2}|{3}' -f $_.Code, $_.Option, $_.Name, $_.Outcome }) | Should -Be @(
                    'Metacylin|OpMetac0001|Unlisted Metacylin|Deleted'
                    'Piperacillin|OpPiper0001|Unlisted Piperacillin|Deleted'
                    'AEN|OpAen000001|Unlisted AEN|Deleted'
                    'ACI|OpAci000001|Unlisted ACI|Deleted'
                )
                $run.Results[0].PSObject.TypeNames | Should -Contain 'NeoIPC.UnlistedOptionRemoval'
                $script:Fake.Deletes | Should -Be @('OpMetac0001', 'OpPiper0001', 'OpAen000001', 'OpAci000001')
                Get-FakeOptionIds | Should -Contain 'OpDoxyc0001'
                Get-FakeOptionIds | Should -Not -Contain 'OpMetac0001'
                $run.Errors.Count | Should -Be 0
                $run.Host[-1] | Should -BeExactly 'On https://dhis2.example.org, deleted and read back as gone 4 options.'
            }

            It 'reads each code''s options by an exact filter, and every record in the org-unit mode ALL' {
                $null = Invoke-Remove
                @($script:Fake.Requests | Where-Object Path -CEQ 'api/options' | ForEach-Object { $_.Filter }) | Should -Be @(
                    'code:eq:Metacylin', 'code:eq:Piperacillin', 'code:eq:AEN', 'code:eq:ACI')
                foreach ($path in 'api/optionSets', 'api/optionGroups', 'api/programRuleActions') {
                    @($script:Fake.Requests | Where-Object Path -CEQ $path).Count | Should -Be 1 -Because "every one of $path is read"
                }
                $tracker = Get-FakeTrackerRequest
                @($tracker | Where-Object Path -CEQ 'api/tracker/events').Count | Should -BeGreaterThan 0
                @($tracker | Where-Object Path -CEQ 'api/tracker/trackedEntities').Count | Should -BeGreaterThan 0
                # NEOIPC-COMPAT(dhis2-2.40-tracker-dialect): see Private/TrackerDialect.ps1.
                foreach ($r in $tracker) { $r.Query['ouMode'] | Should -BeExactly 'ALL' }
            }

            It 'sends every request to the scheme, host, and port it was given, <Scheme>' -ForEach @(@{ Scheme = 'http' }, @{ Scheme = 'https' }) {
                $null = Invoke-Remove @{ Scheme = $Scheme; Port = 8443 }
                @($script:Fake.Endpoints | Sort-Object -Unique) | Should -Be @("${Scheme}://dhis2.example.org:8443")
            }

            It 'writes the options to the host before it asks' {
                $run = Invoke-Remove
                $run.Host[0] | Should -BeLike "On https://dhis2.example.org, no option set, option group, or program rule action names these 4 options, and none of the 12 recorded values read in 6 events and 3 patients carries their codes:`n  Metacylin (OpMetac0001) Unlisted Metacylin`n*"
            }
        }

        Context 'the question' {
            It 'under -WhatIf runs every check, deletes nothing, and returns each option as WouldDelete' {
                $run = Invoke-Remove @{ WhatIf = $true }
                @($run.Results | ForEach-Object Outcome) | Should -Be @('WouldDelete', 'WouldDelete', 'WouldDelete', 'WouldDelete')
                $script:Fake.Deletes.Count | Should -Be 0
                Get-FakeOptionIds | Should -Contain 'OpMetac0001'
                @($script:Fake.Requests | Where-Object Path -CEQ 'api/programRuleActions').Count | Should -Be 1
                $run.Errors.Count | Should -Be 0
            }

            It 'names each option in its one question' {
                # Under -Confirm:$false, ShouldProcess writes its description as a verbose message instead of asking.
                $verbose = @(Remove-NeoIPCUnlistedOption -Auth $script:Auth -Hostname $script:Host1 -Code 'Metacylin', 'AEN' -Confirm:$false -Verbose 6>$null 4>&1 |
                        Where-Object { $_ -is [System.Management.Automation.VerboseRecord] -and $_.Message -like '*deleting*' })
                $verbose.Count | Should -Be 1
                $verbose[0].Message | Should -BeLike "*On https://dhis2.example.org, deleting 2 options:`n  Metacylin (OpMetac0001) Unlisted Metacylin`n  AEN (OpAen000001) Unlisted AEN*"
            }

            It 'asks with impact High and takes a mandatory host' {
                $command = Get-Command Remove-NeoIPCUnlistedOption
                $binding = $command.ScriptBlock.Attributes | Where-Object { $_ -is [System.Management.Automation.CmdletBindingAttribute] }
                $binding.ConfirmImpact | Should -Be 'High'
                $binding.SupportsShouldProcess | Should -BeTrue
                $command.Parameters['Hostname'].Attributes.Where({ $_ -is [System.Management.Automation.ParameterAttribute] }).Mandatory | Should -Contain $true
            }
        }

        Context 'what stops it before any delete' {
            It 'names every option that may not be deleted and deletes none, under -WhatIf <WhatIf>' -ForEach @(@{ WhatIf = $false }, @{ WhatIf = $true }) {
                $script:Fake.Options.Add([ordered]@{ id = 'OpAen000002'; code = 'AEN'; name = 'Another AEN' })
                $script:Fake.OptionSets.Add(@{ id = 'OsOther0001'; code = 'NEOIPC_OTHER'; options = @(@{ id = 'OpAci000001'; code = 'ACI' }) })
                $script:Fake.RuleActions.Add([ordered]@{ id = 'PraPiper001'; option = [ordered]@{ id = 'OpPiper0001' }; programRule = [ordered]@{ id = 'PrlRule0001'; name = 'Hide Piperacillin' } })
                $script:Fake.OptionGroups.Add([ordered]@{ id = 'OgWatch0001'; code = 'NEOIPC_WATCH'; options = @([ordered]@{ id = 'OpMetac0001' }) })
                $run = Invoke-Remove @{ WhatIf = $WhatIf; Code = 'Nothing1', 'AEN', 'DOX', 'ACI', 'Piperacillin', 'Metacylin', 'Doxycilin' } -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCUnlistedOptionRefused*'
                $message = $run.Stop.Exception.Message
                $message | Should -BeLike '*the options cannot be deleted, so none was*'
                $message | Should -BeLike "*'Nothing1' is the code of no option*"
                $message | Should -BeLike "*'AEN' is the code of 2 options (OpAen000001, OpAen000002), so it names none of them alone*"
                $message | Should -BeLike "*the option 'DOX' (OpDox000001) belongs to the option set NEOIPC_ANTIMICROBIAL_SUBSTANCES,*"
                $message | Should -BeLike "*the option 'ACI' (OpAci000001) belongs to the option set NEOIPC_OTHER,*"
                $message | Should -BeLike "*the option 'Piperacillin' (OpPiper0001) is the option of the program rule action PraPiper001 of the rule 'Hide Piperacillin'*"
                $message | Should -BeLike "*the option 'Metacylin' (OpMetac0001) is listed by the option group NEOIPC_WATCH*"
                $message | Should -BeLike "*'Doxycilin' is carried by recorded values: 1 record carries it under the data element NEOIPC_SURVEILLANCE_END_AB_SUBST_01, compared ignoring case*"
                $script:Fake.Deletes.Count | Should -Be 0
                $run.Results.Count | Should -Be 0
            }

            It 'refuses an option that names its option set by its own reference, although no set lists it' {
                $script:Fake.Options.Add([ordered]@{ id = 'OpOrphan001'; code = 'ORPHAN'; name = 'Orphan'; optionSet = [ordered]@{ id = 'OsSubst0001'; code = 'NEOIPC_ANTIMICROBIAL_SUBSTANCES' } })
                $run = Invoke-Remove @{ Code = 'ORPHAN', 'AEN' } -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCUnlistedOptionRefused*'
                $run.Stop.Exception.Message | Should -BeLike "*the option 'ORPHAN' (OpOrphan001) belongs to the option set NEOIPC_ANTIMICROBIAL_SUBSTANCES, and only an option no set lists is deleted here*"
                $script:Fake.Deletes.Count | Should -Be 0
                $run.Results.Count | Should -Be 0
            }

            It 'refuses a code that a recorded value carries ignoring case, in an event or a patient' {
                (Get-FakeEvent 'EvEnd000001').Values['DeSubst0001'] = 'piperacillin'
                (Get-FakePatient 'TePat000003').Attributes['AtSex000001'] = 'aci'
                $run = Invoke-Remove -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCUnlistedOptionRefused*'
                $run.Stop.Exception.Message | Should -BeLike "*'Piperacillin' is carried by recorded values: 1 record carries it under the data element NEOIPC_SURVEILLANCE_END_AB_SUBST_01, compared ignoring case*"
                $run.Stop.Exception.Message | Should -BeLike "*'ACI' is carried by recorded values: 1 record carries it under the attribute NEOIPC_TEA_SEX, compared ignoring case*"
                $script:Fake.Deletes.Count | Should -Be 0
            }

            # A data element that has left its stage, or lost its option set, keeps the values recorded under it.
            It 'refuses a code that a recorded value carries under an element without an option set or on no stage' {
                (Get-FakeEvent 'EvEnd000001').Values['DeGone00001'] = 'aen'
                (Get-FakeEvent 'EvAdm000001').Values['DeWeight001'] = 'ACI'
                (Get-FakePatient 'TePat000003').Attributes['AtPatId0001'] = 'Piperacillin'
                $run = Invoke-Remove -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCUnlistedOptionRefused*'
                $message = $run.Stop.Exception.Message
                $message | Should -BeLike "*'AEN' is carried by recorded values: 1 record carries it under the data element DeGone00001, which is no option-set data element of NEOIPC_CORE's stages, compared ignoring case*"
                $message | Should -BeLike "*'ACI' is carried by recorded values: 1 record carries it under the data element DeWeight001, *"
                $message | Should -BeLike "*'Piperacillin' is carried by recorded values: 1 record carries it under the attribute AtPatId0001, *"
                $script:Fake.Deletes.Count | Should -Be 0
            }

            # The audit only warns of such a gap; a delete cannot be taken back.
            It 'stops when the inventory of patients lacks the patient of an event' {
                $null = $script:Fake.HideFromInventory.Add('TePat000002')
                $run = Invoke-Remove -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCTrackerReadIncomplete*'
                $run.Stop.Exception.Message | Should -BeLike '*lacks 1 patient of the events read (TePat000002)*a patient missing from it who has no event is not read*has written nothing*an enrolment without a program owner, which stops every run*'
                $script:Fake.Deletes.Count | Should -Be 0
            }

            It 'reads the patients of a program without an option-set attribute as well' {
                $script:Fake.Program.programTrackedEntityAttributes = @(@{ trackedEntityAttribute = @{ id = 'AtPatId0001'; code = 'NEOIPC_PATIENT_ID' } })
                (Get-FakePatient 'TePat000003').Attributes['AtPatId0001'] = 'ACI'
                $run = Invoke-Remove -AllowStop
                $run.Stop.Exception.Message | Should -BeLike "*'ACI' is carried by recorded values: 1 record carries it under the attribute AtPatId0001, which is no option-set attribute of NEOIPC_CORE, *"
                $script:Fake.Deletes.Count | Should -Be 0
            }

            It 'stops before any other read when the account is no superuser' {
                $script:Fake.Authorities = @('F_OPTIONSET_DELETE')
                $run = Invoke-Remove -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCUnlistedOptionNotSuperuser*'
                @($script:Fake.Requests | ForEach-Object Path) | Should -Be @('api/me')
            }

            It 'stops on <Version>, which it is not verified on, before an option is read' -ForEach @(@{ Version = '2.42.7' }, @{ Version = '2.43.3' }) {
                $script:Fake.Version = $Version
                $run = Invoke-Remove -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCUnlistedOptionUnverifiedVersion*'
                @($script:Fake.Requests | ForEach-Object Path) | Should -Be @('api/me', 'api/system/info')
            }

            It 'deletes on a release it is not verified on after a warning with -AllowUnverifiedVersion' {
                $script:Fake.Version = '2.43.3'
                $run = Invoke-Remove @{ AllowUnverifiedVersion = $true }
                $run.Warnings.Count | Should -Be 1
                @($run.Results | Where-Object Outcome -CEQ 'Deleted').Count | Should -Be 4
            }

            It 'stops when DHIS2 answers a read of options by code with an option of another code' {
                $script:Fake.IgnoreOptionFilter = $true
                $run = Invoke-Remove -AllowStop
                $run.Stop.Exception.Message | Should -BeLike "*DHIS2 answered the read of the options with the code 'Metacylin' with the option *, whose code is *"
                $script:Fake.Deletes.Count | Should -Be 0
            }
        }

        Context 'what stops it after a delete' {
            It 'stops when the read-back still finds an option, naming the options deleted before it' {
                $null = $script:Fake.KeepOnDelete.Add('OpPiper0001')
                $run = Invoke-Remove -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCUnlistedOptionDeleteFailed*'
                $run.Stop.Exception.Message | Should -BeExactly ("On https://dhis2.example.org, 1 of 4 options was deleted and read back as gone (Metacylin) before the delete of the option 'Piperacillin' (OpPiper0001) failed: " +
                    "DHIS2 answered the delete with success, but reading the option back still finds it. Run the call again with the codes not deleted yet ('Piperacillin', 'AEN', 'ACI'), which it checks afresh.")
                $script:Fake.Deletes | Should -Be @('OpMetac0001', 'OpPiper0001')
                $run.Results.Count | Should -Be 0

                $script:Fake.KeepOnDelete.Clear()
                $again = Invoke-Remove @{ Code = 'Metacylin', 'Piperacillin' } -AllowStop
                $again.Stop.Exception.Message | Should -BeLike "*'Metacylin' is the code of no option*" -Because 'a deleted option is gone, so its code stops a later run'
                $rest = Invoke-Remove @{ Code = 'Piperacillin', 'AEN', 'ACI' }
                @($rest.Results | Where-Object Outcome -CEQ 'Deleted').Count | Should -Be 3
            }

            It 'stops when the read-back answers HTTP <Status>, naming the options deleted before it' -ForEach @(@{ Status = 500 }, @{ Status = 403 }) {
                $script:Fake.ReadBackStatus['OpPiper0001'] = $Status
                $run = Invoke-Remove -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCUnlistedOptionDeleteFailed*'
                $run.Stop.Exception.Message | Should -BeLike ("*1 of 4 options was deleted and read back as gone (Metacylin) before the delete of the option 'Piperacillin' (OpPiper0001) failed: " +
                    "reading the option back answered HTTP $Status, which proves neither that it is gone nor that it is there.*")
                $script:Fake.Deletes | Should -Be @('OpMetac0001', 'OpPiper0001') -Because 'the options after it are not deleted'
                $run.Results.Count | Should -Be 0
                # DHIS2 answered the delete with success, so a run with its code would be refused, and none of the rest
                # deleted.
                $run.Stop.Exception.Message | Should -BeLike "*Look *api/options?filter=id:eq:OpPiper0001*Run the call again with the codes not deleted yet ('AEN', 'ACI'), which it checks afresh."
                $rest = Invoke-Remove @{ Code = 'AEN', 'ACI' }
                @($rest.Results | Where-Object Outcome -CEQ 'Deleted').Count | Should -Be 2
            }

            It 'goes on when the answer to a delete does not arrive and the read-back shows the option gone' {
                $null = $script:Fake.LoseDeleteAnswer.Add('OpPiper0001')
                $run = Invoke-Remove
                @($run.Results | ForEach-Object { "$($_.Code) $($_.Outcome)" }) | Should -Be @('Metacylin Deleted', 'Piperacillin Deleted', 'AEN Deleted', 'ACI Deleted')
            }

            # A proxy, or a server on which DHIS2 is not running, answers 404 to everything.
            It 'takes no 404 after a failed delete for a deleted option while DHIS2 still lists it' {
                $script:Fake.AnswerDelete['OpPiper0001'] = [pscustomobject]@{ StatusCode = 404; Body = '<html><body>Not Found</body></html>' }
                $null = $script:Fake.KeepOnDelete.Add('OpPiper0001')
                $script:Fake.ReadBackStatus['OpPiper0001'] = 404
                $run = Invoke-Remove -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCUnlistedOptionDeleteFailed*'
                $run.Stop.Exception.Message | Should -BeLike "*1 of 4 options was deleted and read back as gone (Metacylin) before the delete of the option 'Piperacillin'*Run the call again with the codes not deleted yet ('Piperacillin', 'AEN', 'ACI')*"
            }

            It 'takes no 404 after a failed delete for a deleted option while DHIS2''s list of the options cannot be read' {
                $script:Fake.AnswerDelete['OpPiper0001'] = [pscustomobject]@{ StatusCode = 404; Body = '<html><body>Not Found</body></html>' }
                $script:Fake.ReadBackStatus['OpPiper0001'] = 404
                $script:Fake.LoseOptionList = $true
                $run = Invoke-Remove -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCUnlistedOptionDeleteFailed*'
                $message = $run.Stop.Exception.Message
                $message | Should -BeLike "*1 of 4 options was deleted and read back as gone (Metacylin) before the delete of the option 'Piperacillin'*answered HTTP 404, and DHIS2's list of the options could not be read (*HTTP 502: Bad Gateway*), which proves neither*Run the call again with the codes not deleted yet ('AEN', 'ACI')*"
                $message | Should -BeLike '*api/options?filter=id:eq:OpPiper0001*' -Because 'the list names the option as long as it is there'
                $message | Should -Not -BeLike '*answers HTTP 404 when it is*' -Because 'that answer proved nothing here'
            }

            It 'leaves a code out of the next run when neither the delete nor the read-back draws an answer' {
                $null = $script:Fake.LoseDeleteAnswer.Add('OpPiper0001')
                $null = $script:Fake.LoseReadBack.Add('OpPiper0001')
                $run = Invoke-Remove -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCUnlistedOptionDeleteFailed*'
                $message = $run.Stop.Exception.Message
                $message | Should -BeLike "*The delete drew no answer.; and reading the option back could not be done (The read-back drew no answer.), which proves neither*"
                $message | Should -BeLike "*The option may be gone. Look *api/options?filter=id:eq:OpPiper0001*Run the call again with the codes not deleted yet ('AEN', 'ACI'), which it checks afresh."
            }

            It 'advises no further run when no code is left' {
                $null = $script:Fake.LoseReadBack.Add('OpAci000001')
                $run = Invoke-Remove -AllowStop
                $run.Stop.Exception.Message | Should -BeLike '*DHIS2 answered the delete with success, so the option is probably gone. Look *api/options?filter=id:eq:OpAci000001*'
                $run.Stop.Exception.Message | Should -Not -BeLike '*Run the call again*'
            }

            It 'names DHIS2''s own reason when it answers a delete with a refusal in its body' {
                $script:Fake.AnswerDelete['OpMetac0001'] = [pscustomobject]@{ StatusCode = 409; Body = [pscustomobject]@{ httpStatus = 'Conflict'; httpStatusCode = 409; status = 'ERROR'; message = 'It is in use.' } }
                $run = Invoke-Remove -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCUnlistedOptionDeleteFailed*'
                $run.Stop.Exception.Message | Should -BeLike "*It is in use.*('Metacylin', 'Piperacillin', 'AEN', 'ACI')*"
            }

            It 'stops when DHIS2 refuses a delete' {
                $null = $script:Fake.RefuseDelete.Add('OpMetac0001')
                $run = Invoke-Remove -AllowStop
                $run.Stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCUnlistedOptionDeleteFailed*'
                $run.Stop.Exception.Message | Should -BeLike "*0 of 4 options were deleted and read back as gone before the delete of the option 'Metacylin' (OpMetac0001) failed: HTTP 409*"
                $script:Fake.Deletes | Should -Be @('OpMetac0001')
            }
        }

        Context 'its surface' {
            It 'documents every parameter' {
                $help = Get-Help Remove-NeoIPCUnlistedOption -Full
                foreach ($name in 'Auth', 'Hostname', 'Scheme', 'Port', 'Code', 'AllowUnverifiedVersion', 'WhatIf', 'Confirm') {
                    ($help.parameters.parameter | Where-Object name -EQ $name).description.Text | Should -Not -BeNullOrEmpty -Because "-$name needs help"
                }
            }

            It 'has a table view that fits 120 columns' {
                $view = Get-FormatData -TypeName 'NeoIPC.UnlistedOptionRemoval'
                $headers = @($view.FormatViewDefinition[0].Control.Headers)
                $headers.Count | Should -Be 4
                (($headers | Measure-Object -Property Width -Sum).Sum + $headers.Count - 1) | Should -BeLessOrEqual 120
            }
        }
    }

    Describe 'The event update and its import report' {
        It 'reads a web message, a text, and a report whose status does not fit its HTTP status as no import report' -ForEach @(
            @{ Code = 409; Body = [pscustomobject]@{ httpStatusCode = 409; status = 'ERROR'; message = 'm'; response = [pscustomobject]@{ stats = @{} } } }
            @{ Code = 502; Body = 'Bad Gateway' }
            @{ Code = 200; Body = [pscustomobject]@{ status = 'ERROR'; validationReport = [pscustomobject]@{ errorReports = @() } } }
            @{ Code = 500; Body = [pscustomobject]@{ status = 'ERROR'; validationReport = [pscustomobject]@{ errorReports = @() } } }
            @{ Code = 409; Body = [pscustomobject]@{ status = 'OK'; stats = [pscustomobject]@{ updated = 0 } } }
        ) {
            (ConvertFrom-NeoIPCTrackerEventImportResponse -StatusCode $Code -Body $Body -EventId 'EvEnd000002').IsReport | Should -BeFalse
        }

        It 'builds no update of an event that was read without <Field>' -ForEach @('program', 'programStage', 'enrollment', 'orgUnit', 'status' | ForEach-Object { @{ Field = $_ } }) {
            $snapshot = [ordered]@{ event = 'EvEnd000002'; program = 'PrgCore0001'; programStage = 'StgEnd00001'; enrollment = 'EnPat000001'; orgUnit = 'OuDeptA0001'; status = 'COMPLETED'
                dataValues = @(@{ dataElement = 'DeSubst0001'; value = 'Doxycilin' }) }
            $snapshot.Remove($Field)
            { New-NeoIPCEventUpdatePayload -Snapshot $snapshot -NewValue @{ DeSubst0001 = 'DOX' } } | Should -Throw "*'EvEnd000002' holds no $Field*"
        }

        It 'builds no update that sets a value the event was read without' {
            $snapshot = [ordered]@{ event = 'EvEnd000002'; program = 'PrgCore0001'; programStage = 'StgEnd00001'; enrollment = 'EnPat000001'; orgUnit = 'OuDeptA0001'; status = 'COMPLETED'
                dataValues = @(@{ dataElement = 'DeDays00001'; value = '5' }) }
            { New-NeoIPCEventUpdatePayload -Snapshot $snapshot -NewValue @{ DeSubst0001 = 'DOX' } } | Should -Throw "*holds no value of the data element 'DeSubst0001' to change*"
        }

        It 'reads the events a report names, and those the request did not carry' {
            $body = [pscustomobject]@{ status = 'OK'; validationReport = [pscustomobject]@{ errorReports = @() }
                bundleReport = [pscustomobject]@{ typeReportMap = [pscustomobject]@{ EVENT = [pscustomobject]@{ objectReports = @([pscustomobject]@{ uid = 'EvEnd000002' }, [pscustomobject]@{ uid = 'EvOther0001' }) } } }
            }
            $report = ConvertFrom-NeoIPCTrackerEventImportResponse -StatusCode 200 -Body $body -EventId 'EvEnd000002'
            $report.IsReport | Should -BeTrue
            $report.Reported | Should -Be @('EvEnd000002')
            $report.Foreign | Should -Be @('EvOther0001')
        }

        It 'reads a warning report on an event the request did not carry as foreign, not as a warning' {
            $body = [pscustomobject]@{ status = 'OK'
                validationReport = [pscustomobject]@{ errorReports = @(); warningReports = @(
                        [pscustomobject]@{ uid = 'EvEnd000002'; warningCode = 'E1300'; message = 'Asked.'; trackerType = 'EVENT' }
                        [pscustomobject]@{ uid = 'EvOther0002'; warningCode = 'E1300'; message = 'Not asked.'; trackerType = 'EVENT' }) }
            }
            $report = ConvertFrom-NeoIPCTrackerEventImportResponse -StatusCode 200 -Body $body -EventId 'EvEnd000002'
            $report.IsReport | Should -BeTrue
            @($report.Warnings | ForEach-Object { "$($_.Uid) $($_.WarningCode) $($_.Message)" }) | Should -Be @('EvEnd000002 E1300 Asked.')
            $report.Foreign | Should -Be @('EvOther0002')
        }

        It 'finds nothing to report between two reads of an unchanged event' {
            $before = [ordered]@{ event = 'EvEnd000009'; status = 'COMPLETED'; dataValues = @([ordered]@{ dataElement = 'DeSubst0001'; value = 'Doxycilin'; storedBy = 'a' }, [ordered]@{ dataElement = 'DeDays00001'; value = '4'; storedBy = 'a' }) }
            $after = [ordered]@{ event = 'EvEnd000009'; status = 'COMPLETED'; dataValues = @([ordered]@{ dataElement = 'DeDays00001'; value = '4'; storedBy = 'a' }, [ordered]@{ dataElement = 'DeSubst0001'; value = 'DOX'; storedBy = 'a'; updatedAt = 'now' }) }
            $change = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::Ordinal)
            $change['DeSubst0001'] = 'DOX'
            Compare-NeoIPCEventSnapshot -Before $before -After $after -NewValue $change | Should -BeNullOrEmpty
            $after['dataValues'][0]['storedBy'] = 'b'
            Compare-NeoIPCEventSnapshot -Before $before -After $after -NewValue $change | Should -Be @('the value of the data element DeDays00001: storedBy changed from an account to another account')
        }

        It 'finds a changed value whose <Field> differs after the write' -ForEach @(
            @{ Field = 'storedBy'; Is = 'b'; FromTo = 'an account to another account' }
            @{ Field = 'storedBy'; Is = $null; FromTo = 'an account to none' }
            @{ Field = 'createdAt'; Is = '2026-12-22T10:00:00.000'; FromTo = '"2024-03-01T09:15:01.000" to "2026-12-22T10:00:00.000"' }
            @{ Field = 'providedElsewhere'; Is = $true; FromTo = 'false to true' }
        ) {
            $value = { param([string]$Code) [ordered]@{ dataElement = 'DeSubst0001'; value = $Code; storedBy = 'a'; providedElsewhere = $false; createdAt = '2024-03-01T09:15:01.000' } }
            $before = [ordered]@{ event = 'EvEnd000009'; status = 'COMPLETED'; dataValues = @(& $value 'Doxycilin') }
            $written = & $value 'DOX'
            $written['updatedAt'] = 'now'
            $written[$Field] = $Is
            $after = [ordered]@{ event = 'EvEnd000009'; status = 'COMPLETED'; dataValues = @($written) }
            $change = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::Ordinal)
            $change['DeSubst0001'] = 'DOX'
            Compare-NeoIPCEventSnapshot -Before $before -After $after -NewValue $change | Should -Be @("the value of the data element DeSubst0001: $Field changed from $FromTo")
        }
    }

    Describe 'The complete reader of recorded values' {
        BeforeEach { New-FakeOptionInstance; Set-FakeOptionMock }

        It 'reads every event once in pages of one, on <Version>' -ForEach $versions {
            New-FakeOptionInstance $Version
            $events = Get-NeoIPCCompleteEventList -Endpoint $script:Endpoint -Version $Version -ProgramId 'PrgCore0001' -ProgramStageId 'StgEnd00001', 'StgBsi00001' -PageSize 1 -InventoryPageSize 2
            @($events | ForEach-Object { [string]$_['event'] } | Sort-Object) | Should -Be @('EvBsi000001', 'EvBsi000002', 'EvEnd000001', 'EvEnd000002', 'EvEnd000003')
            foreach ($r in @(Get-FakeTrackerRequest | Where-Object { $null -ne $_.PageSize })) { $r.PageSize | Should -BeLessOrEqual 2 }
        }

        It 'reads every patient once by UID in requests of one, on <Version>' -ForEach $versions {
            New-FakeOptionInstance $Version
            $patients = Get-NeoIPCCompleteTrackedEntityList -Endpoint $script:Endpoint -Version $Version -ProgramId 'PrgCore0001' -TrackedEntityId 'TePat000001' -InventoryPageSize 1 -ChunkSize 1
            @($patients | ForEach-Object { [string]$_['trackedEntity'] } | Sort-Object) | Should -Be @('TePat000001', 'TePat000002', 'TePat000003')
            @(Get-FakeTrackerRequest | Where-Object { $_.Path -ceq 'api/tracker/trackedEntities' -and $null -eq $_.PageSize }).Count | Should -Be 3
        }

        It 'refuses an event of another program that a read by UID returns, on <Version>' -ForEach $versions {
            New-FakeOptionInstance $Version
            Add-FakeEvent 'EvOther0001' 'StgOther001' 'TePat000001' -Program 'PrgOther001'
            $dialect = Get-NeoIPCTrackerDialect -Version $Version
            $read = { Get-NeoIPCCoreEventById -Endpoint $script:Endpoint -Dialect $dialect -ProgramId 'PrgCore0001' -EventId 'EvOther0001' }
            # The function returns its array whole, so @() would wrap it rather than take its items.
            (& $read).Count | Should -Be 0 -Because 'a read naming the program keeps to it'
            $script:Fake.IgnoreProgram = $true
            $stop = $null
            try { $null = & $read } catch { $stop = $_ }
            $stop.FullyQualifiedErrorId | Should -BeLike 'NeoIPCTrackerReadUnexpectedItem*'
            $stop.Exception.Message | Should -BeLike "The events read returned the event 'EvOther0001', which belongs to another program than NEOIPC_CORE.*"
        }

        It 'reads every event from a server that answers with smaller pages than asked for' {
            $script:Fake.MaximumPageSize = 1
            $events = Get-NeoIPCCompleteEventList -Endpoint $script:Endpoint -Version '2.43.3' -ProgramId 'PrgCore0001' -ProgramStageId 'StgEnd00001', 'StgBsi00001' -PageSize 2 -InventoryPageSize 2
            @($events | ForEach-Object { [string]$_['event'] } | Sort-Object) | Should -Be @('EvBsi000001', 'EvBsi000002', 'EvEnd000001', 'EvEnd000002', 'EvEnd000003')
            @(Get-FakeTrackerRequest | Where-Object { $_.Query['programStage'] -ceq 'StgEnd00001' -and @($_.Fields | Where-Object { $_ -like 'dataValues*' }).Count -gt 0 -and [int]$_.Query['page'] -gt 2 }).Count |
                Should -BeGreaterThan 0 -Because 'the pages are turned until one is empty, not until one is short'
        }

        It 'reads no event of another program by itself' {
            Add-FakeEvent 'EvOther0001' 'StgOther001' 'TePat000001' -Program 'PrgOther001'
            { Get-NeoIPCEventSnapshot -Endpoint $script:Endpoint -ProgramId 'PrgCore0001' -EventId 'EvOther0001' } | Should -Throw '*belongs to another program than NEOIPC_CORE*'
        }

        It 'takes no option whose code differs from the one asked for in letter case' {
            $script:Fake.Options.Clear()
            $script:Fake.Options.Add([ordered]@{ id = 'OpAen000003'; code = 'aen'; name = 'Lower' })
            $script:Fake.IgnoreOptionFilter = $true
            { Get-NeoIPCOptionByCode -Endpoint $script:Endpoint -Code 'AEN' } | Should -Throw "*whose code is 'aen'*"
        }

        It 'refuses a page larger than asked for' {
            $script:Fake.IgnorePageSize = $true
            { Get-NeoIPCCompleteEventList -Endpoint $script:Endpoint -Version '2.43.3' -ProgramId 'PrgCore0001' -ProgramStageId 'StgEnd00001' -PageSize 1 -InventoryPageSize 1 } |
                Should -Throw '*more than the 1 it asked for*'
        }

        It 'refuses a page that DHIS2 did not turn' {
            $script:Fake.IgnorePage = $true
            { Get-NeoIPCCompleteEventList -Endpoint $script:Endpoint -Version '2.43.3' -ProgramId 'PrgCore0001' -ProgramStageId 'StgEnd00001' -PageSize 1 -InventoryPageSize 1 } |
                Should -Throw '*did not turn the page*'
        }

        It 'tallies values exactly, or ignoring case with -IgnoreCase' {
            $scope = Get-NeoIPCOptionValueScope -Endpoint $script:Endpoint
            $events = Get-NeoIPCCompleteEventList -Endpoint $script:Endpoint -Version '2.43.3' -ProgramId 'PrgCore0001' -ProgramStageId 'StgEnd00001'
            # The rows come as one array, so a foreach statement, not a pipeline, takes them one by one.
            [string[]]$exact = @(foreach ($r in (Measure-NeoIPCRecordedOptionValue -Scope $scope -EventRecord $events)) { "$($r.Value)=$($r.Count)" })
            [array]::Sort($exact, [System.StringComparer]::Ordinal)
            $exact | Should -Be @('AMK=1', 'Doxycilin=1', 'amk=1')
            # The row shows the spelling met first; 2.43 returns the events newest first.
            [string[]]$folded = @(foreach ($r in (Measure-NeoIPCRecordedOptionValue -Scope $scope -EventRecord $events -IgnoreCase)) { "$($r.Value)=$($r.Count)" })
            [array]::Sort($folded, [System.StringComparer]::Ordinal)
            $folded | Should -Be @('Doxycilin=1', 'amk=2')
        }

        It 'scopes the option-set data elements by UID with their stages, and leaves elements without a set out' {
            $scope = Get-NeoIPCOptionValueScope -Endpoint $script:Endpoint
            @($scope.DataElements.Keys | Sort-Object) | Should -Be @('DePath00001', 'DeSubst0001')
            $scope.DataElements['DeSubst0001'].StageIds | Should -Be @('StgEnd00001')
            @($scope.Attributes.Keys) | Should -Be @('AtSex000001')
            $scope.StageIds | Should -Be @('StgAdm00001', 'StgBsi00001', 'StgEnd00001')
        }
    }
}

Describe 'Update-NeoIPCRecordedOptionCode when PowerShell asks' {
    BeforeAll {
        # A runspace of the scripted host, whose UI answers each question from a queue and fails one that has no answer
        # left, as a PowerShell started with -NonInteractive fails it. Pester's mocks reach no other runspace, so the
        # module's DHIS2 helpers are replaced in its scope by hand: a DHIS2 2.40.12 instance with one event whose
        # substance value is Doxycilin, imports that are recorded, and a commit that sets the value to DOX.
        . (Join-Path $PSScriptRoot 'ScriptedHost.ps1')
        $script:OcHost = [NeoIPCTests.ScriptedHost]::new()
        $script:OcRunspace = [runspacefactory]::CreateRunspace($script:OcHost)
        $script:OcRunspace.Open()
        $setup = [powershell]::Create()
        try {
            $setup.Runspace = $script:OcRunspace
            $manifest = Join-Path (Get-Module NeoIPC-Tools).ModuleBase 'NeoIPC-Tools.psd1'
            [void]$setup.AddScript("Import-Module '$($manifest.Replace("'", "''"))' -Force`n" + @'
function global:Invoke-RestMethod { throw 'A test reached the network.' }
function global:Invoke-WebRequest { throw 'A test reached the network.' }
$global:OcImports = [System.Collections.Generic.List[string]]::new()
$global:OcValue = 'Doxycilin'
& (Get-Module NeoIPC-Tools) {
    function script:Get-OcEvent {
        [ordered]@{ event = 'EvEnd000002'; program = 'PrgCore0001'; programStage = 'StgEnd00001'; enrollment = 'EnPat000002'; orgUnit = 'OuDeptB0001'
            trackedEntity = 'TePat000002'; status = 'COMPLETED'; occurredAt = '2024-03-01T00:00:00.000'; deleted = $false
            dataValues = @([ordered]@{ dataElement = 'DeSubst0001'; value = $global:OcValue; storedBy = 'entry.user'; providedElsewhere = $false }) }
    }
    function script:Invoke-NeoIPCDhis2Get {
        [CmdletBinding(SupportsShouldProcess)]
        param($Auth, $Scheme, $Hostname, $Port, $Path, $Fields, $Filter, $QueryParameters, [switch]$AsHashtable, $PageSize)
        switch -CaseSensitive ($Path) {
            'api/system/info' { return @{ version = '2.40.12' } }
            'api/me' { return @{ authorities = @('ALL') } }
            'api/metadata' {
                return @{ programs = @(@{ id = 'PrgCore0001'; code = 'NEOIPC_CORE'; programStages = @(@{ id = 'StgEnd00001'; programStageDataElements = @(
                                        @{ dataElement = @{ id = 'DeSubst0001'; code = 'NEOIPC_SURVEILLANCE_END_AB_SUBST_01'
                                                optionSet = @{ id = 'OsSubst0001'; code = 'NEOIPC_ANTIMICROBIAL_SUBSTANCES'; options = @(@{ id = 'OpDox000001'; code = 'DOX' }) } } }) }) }) }
            }
            'api/tracker/events' { return @{ instances = @(if ($QueryParameters['page'] -ceq '1') { Get-OcEvent }) } }
            'api/tracker/events/EvEnd000002' { return Get-OcEvent }
        }
        throw "unexpected read of $Path"
    }
    # Sends nothing where ShouldProcess says no, as the module's helper does, so that a -WhatIf the call passes on
    # reaches it.
    function script:Invoke-NeoIPCDhis2Post {
        [CmdletBinding(SupportsShouldProcess)]
        param($Auth, $Scheme, $Hostname, $Port, $Path, $Body, $QueryParameters)
        if (-not $PSCmdlet.ShouldProcess("POST $Path")) { return }
        $mode = $QueryParameters['importMode']
        $global:OcImports.Add($mode)
        $events = @()
        if ($mode -ceq 'COMMIT') {
            $global:OcValue = 'DOX'
            $events = @([pscustomobject]@{ uid = 'EvEnd000002' })
        }
        [pscustomobject]@{ StatusCode = 200; Body = [pscustomobject]@{ status = 'OK'; validationReport = [pscustomobject]@{ errorReports = @() }
                bundleReport = [pscustomobject]@{ typeReportMap = [pscustomobject]@{ EVENT = [pscustomobject]@{ objectReports = $events } } } } }
    }
}
'@)
            [void]$setup.Invoke()
            if ($setup.Streams.Error.Count -gt 0) { throw "Preparing the scripted runspace failed: $($setup.Streams.Error[0])" }
        }
        finally { $setup.Dispose() }

        # Runs the rewrite in the scripted runspace with the answers and arguments given, as a console runs a line with
        # no try above it, and returns its records, the errors (written or thrown out), the prompts, and the imports.
        $script:ocRun = {
            param([string[]]$Answers = @(), [string]$Arguments = '')
            $ui = $script:OcHost.ScriptedUI
            $ui.Answers.Clear(); $ui.Prompts.Clear(); $ui.Inputs.Clear()
            foreach ($a in $Answers) { $ui.Answers.Enqueue($a) }
            $script:OcRunspace.SessionStateProxy.GetVariable('OcImports').Clear()
            $script:OcRunspace.SessionStateProxy.SetVariable('OcValue', 'Doxycilin')
            $ps = [powershell]::Create()
            try {
                $ps.Runspace = $script:OcRunspace
                [void]$ps.AddScript("Update-NeoIPCRecordedOptionCode -Auth @{ AuthType = 'Token'; Token = 'd2pat_TESTtoken' } -Hostname 'dhis2.example.org' -CodeMap @{ Doxycilin = 'DOX' } -DataElementCode 'NEOIPC_SURVEILLANCE_END_AB_SUBST_01' $Arguments")
                $thrown = $null
                $records = try { @($ps.Invoke()) } catch { $thrown = $_; @() }
                $errorRecords = @($ps.Streams.Error)
                if ($thrown) { $errorRecords += $thrown }
                [pscustomobject]@{
                    Records = @($records)
                    Errors  = @($errorRecords | ForEach-Object { $_.Exception.Message } | Select-Object -Unique)
                    Ids     = @($errorRecords | ForEach-Object { $_.FullyQualifiedErrorId } | Where-Object { $_ } | Select-Object -Unique)
                    Prompts = @($ui.Prompts)
                    Imports = @($script:OcRunspace.SessionStateProxy.GetVariable('OcImports'))
                }
            }
            finally { $ps.Dispose() }
        }
    }
    AfterAll {
        if ($script:OcRunspace) { $script:OcRunspace.Dispose() }
    }

    It 'writes nothing and ends at one clean error where nobody can answer the question' {
        $run = & $script:ocRun

        $run.Imports | Should -Be @('VALIDATE')
        $run.Records.Count | Should -Be 0
        $run.Prompts.Count | Should -Be 1
        @($run.Ids | Where-Object { $_ -like 'NeoIPCConfirmationUnavailable*' }).Count | Should -Be 1
        @($run.Errors | Where-Object { $_ -like '*could not ask to confirm*give -Confirm:$false*' }).Count | Should -Be 1
        $run.Errors.Count | Should -Be 1
    }

    It 'writes nothing and ends at one clean error, although the caller passes -ErrorAction SilentlyContinue' {
        $run = & $script:ocRun -Arguments '-ErrorAction SilentlyContinue'

        $run.Imports | Should -Be @('VALIDATE')
        $run.Records.Count | Should -Be 0
        @($run.Ids | Where-Object { $_ -like 'NeoIPCConfirmationUnavailable*' }).Count | Should -Be 1
        $run.Errors.Count | Should -Be 1
    }

    It 'asks its one question and writes when the answer is Yes' {
        $run = & $script:ocRun -Answers 'Yes'

        $run.Imports | Should -Be @('VALIDATE', 'COMMIT')
        $run.Prompts.Count | Should -Be 1
        @($run.Records | Where-Object { $_.Done }).Count | Should -Be 1
        $run.Errors.Count | Should -Be 0
    }

    It 'returns the plan and writes nothing when the answer is No, after DHIS2 validated the changes' {
        $run = & $script:ocRun -Answers 'No'

        $run.Imports | Should -Be @('VALIDATE')
        @($run.Records | ForEach-Object { "$($_.Event) $($_.OldCode) $($_.NewCode) $($_.Done)" }) | Should -Be @('EvEnd000002 Doxycilin DOX False')
        $run.Errors.Count | Should -Be 0
    }

    It 'has DHIS2 validate the changes under -WhatIf, which the helpers obey, and asks nothing and writes nothing' {
        $run = & $script:ocRun -Arguments '-WhatIf'

        $run.Imports | Should -Be @('VALIDATE')
        $run.Prompts.Count | Should -Be 0
        $run.Records.Count | Should -Be 1
        $run.Errors.Count | Should -Be 0
    }
}

Describe 'Remove-NeoIPCUnlistedOption when PowerShell asks' {
    BeforeAll {
        # A runspace of the scripted host, as for the rewrite above: a DHIS2 2.40.12 instance whose NEOIPC_CORE has one
        # stage with an option-set data element and no records, an option 'Doxycilin' that nothing names, and deletes
        # that are recorded and remove the option.
        . (Join-Path $PSScriptRoot 'ScriptedHost.ps1')
        $script:UoHost = [NeoIPCTests.ScriptedHost]::new()
        $script:UoRunspace = [runspacefactory]::CreateRunspace($script:UoHost)
        $script:UoRunspace.Open()
        $setup = [powershell]::Create()
        try {
            $setup.Runspace = $script:UoRunspace
            $manifest = Join-Path (Get-Module NeoIPC-Tools).ModuleBase 'NeoIPC-Tools.psd1'
            [void]$setup.AddScript("Import-Module '$($manifest.Replace("'", "''"))' -Force`n" + @'
function global:Invoke-RestMethod { throw 'A test reached the network.' }
function global:Invoke-WebRequest { throw 'A test reached the network.' }
$global:UoDeletes = [System.Collections.Generic.List[string]]::new()
& (Get-Module NeoIPC-Tools) {
    function script:Invoke-NeoIPCDhis2Get {
        [CmdletBinding(SupportsShouldProcess)]
        param($Auth, $Scheme, $Hostname, $Port, $Path, $Fields, $Filter, $QueryParameters, [switch]$AsHashtable, $PageSize)
        switch -CaseSensitive ($Path) {
            'api/system/info' { return @{ version = '2.40.12' } }
            'api/me' { return @{ authorities = @('ALL') } }
            'api/metadata' {
                return @{ programs = @(@{ id = 'PrgCore0001'; code = 'NEOIPC_CORE'; programStages = @(@{ id = 'StgEnd00001'; programStageDataElements = @(
                                        @{ dataElement = @{ id = 'DeSubst0001'; code = 'NEOIPC_SURVEILLANCE_END_AB_SUBST_01'
                                                optionSet = @{ id = 'OsSubst0001'; code = 'NEOIPC_ANTIMICROBIAL_SUBSTANCES'; options = @(@{ id = 'OpDox000001'; code = 'DOX' }) } } }) }) }) }
            }
            'api/tracker/events' { return @{ instances = @() } }
            'api/tracker/enrollments' { return @{ instances = @() } }
            'api/options' {
                if ($Filter -ceq 'code:eq:Doxycilin' -and $global:UoDeletes.Count -eq 0) { return @{ options = @(@{ id = 'OpDoxyc0001'; code = 'Doxycilin'; name = 'Doxycilin' }) } }
                return @{ options = @() }
            }
            'api/optionSets' { return @{ optionSets = @(@{ id = 'OsSubst0001'; code = 'NEOIPC_ANTIMICROBIAL_SUBSTANCES'; options = @(@{ id = 'OpDox000001' }) }) } }
            'api/optionGroups' { return @{ optionGroups = @() } }
            'api/programRuleActions' { return @{ programRuleActions = @() } }
        }
        throw "unexpected read of $Path"
    }
    # Deletes nothing where ShouldProcess says no, as the module's helper does, so that a -WhatIf the call passes on
    # reaches it.
    function script:Invoke-NeoIPCDhis2Delete {
        [CmdletBinding(SupportsShouldProcess)]
        param($Auth, $Scheme, $Hostname, $Port, $Path, [switch]$AllowUnencrypted, [switch]$AsResponse)
        if (-not $PSCmdlet.ShouldProcess("DELETE $Path")) { return }
        $global:UoDeletes.Add($Path)
        [pscustomobject]@{ StatusCode = 200; Body = [pscustomobject]@{ httpStatus = 'OK'; httpStatusCode = 200; status = 'OK' } }
    }
    function script:Get-NeoIPCDhis2StatusCode {
        param($Auth, $Scheme, $Hostname, $Port, $Path)
        if ($global:UoDeletes -ccontains $Path) { 404 } else { 200 }
    }
}
'@)
            [void]$setup.Invoke()
            if ($setup.Streams.Error.Count -gt 0) { throw "Preparing the scripted runspace failed: $($setup.Streams.Error[0])" }
        }
        finally { $setup.Dispose() }

        # Runs the delete in the scripted runspace with the answers and arguments given, as a console runs a line with
        # no try above it, and returns its records, the errors (written or thrown out), the prompts, and the deletes.
        $script:uoRun = {
            param([string[]]$Answers = @(), [string]$Arguments = '')
            $ui = $script:UoHost.ScriptedUI
            $ui.Answers.Clear(); $ui.Prompts.Clear(); $ui.Inputs.Clear()
            foreach ($a in $Answers) { $ui.Answers.Enqueue($a) }
            $script:UoRunspace.SessionStateProxy.GetVariable('UoDeletes').Clear()
            $ps = [powershell]::Create()
            try {
                $ps.Runspace = $script:UoRunspace
                [void]$ps.AddScript("Remove-NeoIPCUnlistedOption -Auth @{ AuthType = 'Token'; Token = 'd2pat_TESTtoken' } -Hostname 'dhis2.example.org' -Code 'Doxycilin' $Arguments")
                $thrown = $null
                $records = try { @($ps.Invoke()) } catch { $thrown = $_; @() }
                $errorRecords = @($ps.Streams.Error)
                if ($thrown) { $errorRecords += $thrown }
                [pscustomobject]@{
                    Records = @($records)
                    Errors  = @($errorRecords | ForEach-Object { $_.Exception.Message } | Select-Object -Unique)
                    Ids     = @($errorRecords | ForEach-Object { $_.FullyQualifiedErrorId } | Where-Object { $_ } | Select-Object -Unique)
                    Prompts = @($ui.Prompts)
                    Deletes = @($script:UoRunspace.SessionStateProxy.GetVariable('UoDeletes'))
                }
            }
            finally { $ps.Dispose() }
        }
    }
    AfterAll {
        if ($script:UoRunspace) { $script:UoRunspace.Dispose() }
    }

    It 'deletes nothing and ends at one clean error where nobody can answer the question' {
        $run = & $script:uoRun

        $run.Deletes.Count | Should -Be 0
        $run.Records.Count | Should -Be 0
        $run.Prompts.Count | Should -Be 1
        @($run.Ids | Where-Object { $_ -like 'NeoIPCConfirmationUnavailable*' }).Count | Should -Be 1
        @($run.Errors | Where-Object { $_ -like '*could not ask to confirm*give -Confirm:$false*' }).Count | Should -Be 1
        $run.Errors.Count | Should -Be 1
    }

    It 'asks its one question and deletes when the answer is Yes' {
        $run = & $script:uoRun -Answers 'Yes'

        $run.Deletes | Should -Be @('api/options/OpDoxyc0001')
        $run.Prompts.Count | Should -Be 1
        @($run.Records | ForEach-Object { "$($_.Code) $($_.Option) $($_.Outcome)" }) | Should -Be @('Doxycilin OpDoxyc0001 Deleted')
        $run.Errors.Count | Should -Be 0
    }

    It 'returns each option as Declined and deletes nothing when the answer is No' {
        $run = & $script:uoRun -Answers 'No'

        $run.Deletes.Count | Should -Be 0
        $run.Prompts.Count | Should -Be 1
        @($run.Records | ForEach-Object { "$($_.Code) $($_.Option) $($_.Outcome)" }) | Should -Be @('Doxycilin OpDoxyc0001 Declined')
        $run.Errors.Count | Should -Be 0
    }

    It 'asks nothing and deletes nothing under -WhatIf, which the helpers obey' {
        $run = & $script:uoRun -Arguments '-WhatIf'

        $run.Deletes.Count | Should -Be 0
        $run.Prompts.Count | Should -Be 0
        @($run.Records | ForEach-Object { $_.Outcome }) | Should -Be @('WouldDelete')
        $run.Errors.Count | Should -Be 0
    }
}
