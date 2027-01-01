#Requires -Version 7.6
# What the cmdlets that check and correct recorded option codes share: the metadata they check recorded values against
# (NEOIPC_CORE's data elements and attributes that have an option set, each with its set's current option codes), a
# complete read of NEOIPC_CORE's events and tracked entities that no single response holds whole, the tally of the
# values those records carry, the update of an event's recorded codes (its payload, the check of what DHIS2 stored,
# and the reading of DHIS2's import report), and the reads that tell whether an option may be deleted: the options a
# code names and what in the metadata names them.

# The releases whose source Find-NeoIPCUnresolvedOptionValue's reads were read in; it also ran against live instances of
# 2.40.12 and 2.41.11. A later patch of one of their lines counts as verified (Test-NeoIPCVerifiedDhis2Version).
$script:NeoIPCOptionValueAuditVerifiedReleases = @([version]'2.40.12', [version]'2.41.11', [version]'2.42.7', [version]'2.43.3')

# The releases whose source Update-NeoIPCRecordedOptionCode's writes were read in and on which it ran against a live
# instance. 2.41.10, 2.42.6, 2.43.1, and the later releases of their lines refuse an update that keeps a completed event
# completed in a stage that blocks its entry form (E1326, BlockEntryFormAfterCompletionValidator), which every
# NEOIPC_CORE stage does.
$script:NeoIPCRecordedOptionCodeUpdateVerifiedReleases = @([version]'2.40.12')

# The releases whose source Remove-NeoIPCUnlistedOption's checks and deletes were read in and on which it ran against a
# live instance. DHIS2 runs an option's DELETE as a metadata import with importStrategy DELETE
# (AbstractCrudController.deleteObject); no deletion handler vetoes an option, the option-group handler drops it from
# every group that lists it (OptionGroupDeletionHandler:43), and a program rule action that names it fails the delete in
# the database (ProgramRuleAction.hbm.xml:46-47, fk_programruleaction_option). Its reads of recorded values are
# Find-NeoIPCUnresolvedOptionValue's.
$script:NeoIPCUnlistedOptionRemovalVerifiedReleases = @([version]'2.40.12', [version]'2.41.11')

# The events one import request of Update-NeoIPCRecordedOptionCode carries, to bound the request's size.
$script:NeoIPCRecordedOptionCodeUpdateChunkSize = 100

# The fields of an event that an update echoes from DHIS2's read of it: those 2.40.12's converter sets from the payload
# whatever the payload holds, so that one left out would be cleared or reset (EventTrackerConverterService.from,
# 213-249: the enrolment, program stage, org unit, occurredAt, scheduledAt, createdAtClient, updatedAtClient, attribute
# option combination, geometry, and status, which defaults to ACTIVE), and those that find the event and resolve the
# others (event, program). Left out: completedAt, which the converter reads only on a change into COMPLETED (238-242);
# notes, which it only adds; and storedBy and the assigned user, neither of which an update can keep. Echoing keeps every
# status but VISITED, which 2.40.12 turns into ACTIVE before it validates or writes (EventStatusPreProcessor), so
# Update-NeoIPCRecordedOptionCode refuses an event stored as VISITED. Nor does echoing keep the completion date and user
# of an event whose status is not COMPLETED: the converter clears both on every update of such an event, whatever the
# payload holds (244-247), so Update-NeoIPCRecordedOptionCode refuses an event that is not completed but holds either.
$script:NeoIPCEventUpdateFields = @('event', 'program', 'programStage', 'enrollment', 'orgUnit', 'status', 'occurredAt',
    'scheduledAt', 'createdAtClient', 'updatedAtClient', 'attributeOptionCombo', 'geometry')

# The field of an event that every update clears and Update-NeoIPCRecordedOptionCode accepts as cleared. An update writes
# back the stored event as the import has loaded it, and 2.40.12 loads it through a mapping that names each field to take
# (ProgramStageInstanceMapper: ignoreByDefault). The mapping leaves out what the payload then sets, and four fields
# beside: storedBy, assignedUser, the date of a synchronization between servers (lastSynchronized), and the messages
# that DHIS2 linked to the event (messageConversations). The converter sets storedBy on a new event alone (210), and the
# assigned user only where the program stage enables one (251-257). The mapping keeps createdBy, so nothing is lost with
# storedBy where both name the same account. They differ on ordinary events: an update through the older api/events sets
# storedBy to the account of the request, unless the request names another (ProgramStageInstanceUpdatePreProcessor), and
# Tracker Capture sends one without storedBy when it completes or reopens an event or saves its due date. So storedBy is
# the account of the event's last full save, and Update-NeoIPCRecordedOptionCode refuses an event in which it is not the
# creator's unless the caller accepts that loss. It always refuses one that has a storedBy and no username of its
# creator, and one with an assigned user. DHIS2's API shows neither of the other two fields, and neither holds anything in
# an event of NEOIPC_CORE: EventSynchronization alone sets lastSynchronized, on events of programs without registration
# (AbstractEventService.getAnonymousEventsForSync:510), and no code of 2.31 to 2.40 fills an event's messageConversations.
$script:NeoIPCEventClearedField = 'storedBy'

# The fields read of an event or of one of its values that name an account, and so mostly a person: a message says that
# one of them changed or would be lost, never which account it holds. The backup and DHIS2 itself show it.
$script:NeoIPCEventAccountFields = @('storedBy', 'createdBy', 'assignedUser', 'completedBy')

# What an update reads of an event, before the update to build it and after it to check what DHIS2 stored: the echoed
# fields, the event's other stored fields, and every data value. The event's updatedAt and updatedBy are not read, since
# every update changes them. Nor are the users DHIS2 stores as the creator and last editor of each value (createdBy and
# updatedBy), which an update leaves as they are by the source of 2.40.12 (EventPersister.handleDataValues), the event's
# notes, which the mapping keeps (ProgramStageInstanceMapper: comments) and the converter only adds to, and its
# relationships, which the relationship's side stores (ProgramStageInstance.hbm.xml: relationshipItems is inverse), so
# the comparison does not cover them.
# 2.40.12's list read of events leaves createdAtClient and updatedAtClient out (dxf2 JdbcEventStore.getEvents sets
# neither), while its read of one event fills them (dxf2 AbstractEventService.getEvent:582-585), so an event is read
# one by one.
$script:NeoIPCEventSnapshotFields = @($script:NeoIPCEventUpdateFields + @('trackedEntity', 'deleted', 'storedBy', 'createdAt',
        'createdBy[uid,username]', 'completedAt', 'completedBy', 'attributeCategoryOptions', 'assignedUser',
        'dataValues[dataElement,value,storedBy,providedElsewhere,createdAt,updatedAt]'))

function ConvertTo-NeoIPCOptionValueElement {
    # One data element or attribute of the metadata read, as the scope holds it, or $null when it has no option set.
    # Throws on a UID that is none, or on an option set without an option code, which no value could resolve to.
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][ValidateSet('Event', 'Attribute')][string]$Source, [AllowNull()]$Element)
    if ($Element -isnot [System.Collections.IDictionary]) { return $null }
    $set = $Element['optionSet']
    if ($set -isnot [System.Collections.IDictionary]) { return $null }
    $noun = if ($Source -eq 'Event') { 'a data element' } else { 'an attribute' }
    foreach ($uid in [string]$Element['id'], [string]$set['id']) {
        if (-not (Test-NeoIPCMetadataUid -Id $uid)) { throw "NEOIPC_CORE's metadata names $noun or option set by '$uid', which is no DHIS2 UID." }
    }
    $codes = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    $ignoringCase = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($option in @($set['options'])) {
        if ($option -isnot [System.Collections.IDictionary]) { continue }
        $code = [string]$option['code']
        if ([string]::IsNullOrEmpty($code)) { throw "The option set '$($set['code'])' lists the option '$($option['id'])' without a code." }
        $null = $codes.Add($code)
        if (-not $ignoringCase.ContainsKey($code)) { $ignoringCase[$code] = $code }
    }
    [pscustomobject]@{
        Source           = $Source
        Id               = [string]$Element['id']
        Code             = [string]$Element['code']
        OptionSetId      = [string]$set['id']
        OptionSet        = [string]$set['code']
        Codes            = $codes
        CodeIgnoringCase = $ignoringCase
        StageIds         = [System.Collections.Generic.List[string]]::new()
    }
}

function Get-NeoIPCOptionValueScope {
    # NEOIPC_CORE, resolved by its code (Get-NeoIPCCoreProgram), and every data element of its stages and every attribute
    # of the program that has an option set, keyed by UID, compared exactly (ConvertTo-NeoIPCOptionValueElement):
    #   1. Codes, the set's current option codes, compared exactly: what a recorded value resolves to, since the reports
    #      join codes exactly;
    #   2. CodeIgnoringCase, each code keyed ignoring case, the first of codes that differ only in case winning: the code
    #      DHIS2's import took a value for, since it compares option codes ignoring case (E1125).
    # A data element lists the stages that hold it (StageIds); StageIds of the scope lists every stage in program order.
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][hashtable]$Endpoint)
    $set = 'optionSet[id,code,options[id,code]]'
    $core = Get-NeoIPCCoreProgram -Endpoint $Endpoint -ProgramField @(
        "programStages[id,code,programStageDataElements[dataElement[id,code,$set]]]",
        "programTrackedEntityAttributes[trackedEntityAttribute[id,code,$set]]")
    $program = $core.Program
    $ordinal = [System.StringComparer]::Ordinal
    $stages = [System.Collections.Generic.List[string]]::new()
    $dataElements = [System.Collections.Generic.Dictionary[string, object]]::new($ordinal)
    $attributes = [System.Collections.Generic.Dictionary[string, object]]::new($ordinal)
    foreach ($stage in @($program['programStages'])) {
        if ($stage -isnot [System.Collections.IDictionary]) { continue }
        $stageId = [string]$stage['id']
        if (-not (Test-NeoIPCMetadataUid -Id $stageId)) { throw "NEOIPC_CORE lists the program stage '$stageId', which is no DHIS2 UID." }
        $stages.Add($stageId)
        foreach ($stageElement in @($stage['programStageDataElements'])) {
            if ($stageElement -isnot [System.Collections.IDictionary]) { continue }
            $element = ConvertTo-NeoIPCOptionValueElement -Source 'Event' -Element $stageElement['dataElement']
            if ($null -eq $element) { continue }
            if (-not $dataElements.ContainsKey($element.Id)) { $dataElements[$element.Id] = $element }
            $dataElements[$element.Id].StageIds.Add($stageId)
        }
    }
    foreach ($programAttribute in @($program['programTrackedEntityAttributes'])) {
        if ($programAttribute -isnot [System.Collections.IDictionary]) { continue }
        $element = ConvertTo-NeoIPCOptionValueElement -Source 'Attribute' -Element $programAttribute['trackedEntityAttribute']
        if ($null -ne $element -and -not $attributes.ContainsKey($element.Id)) { $attributes[$element.Id] = $element }
    }
    [pscustomobject]@{
        ProgramId    = [string]$program['id']
        StageIds     = $stages.ToArray()
        DataElements = $dataElements
        Attributes   = $attributes
    }
}

function Get-NeoIPCTrackerPagedList {
    # Every item of a tracker list read in pages of -PageSize, as ordered dictionaries in the order DHIS2 returns them,
    # each once (by its UID under -IdField): page 1, 2, and so on until a page comes back empty, so that a server that
    # caps the page size below the one asked for still has every page read. The order of the read must be total and
    # stable, which the caller's -Query sets where DHIS2's default order is not. Throws when a response lacks the list's
    # key, when a page holds more items than asked for (DHIS2 did not page the read, and one response might hold the
    # whole instance), when a non-empty page holds no item an earlier page lacked (DHIS2 did not turn the page), and on
    # an item without a UID. The page parameters replace the dialect's paging switch: 2.40 pages a read unless
    # skipPaging is sent, 2.41 and later unless paging=false is.
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory)][hashtable]$Endpoint,
        [Parameter(Mandatory)]$Dialect,
        [Parameter(Mandatory)][ValidateSet('events', 'enrollments', 'trackedEntities')][string]$Resource,
        [Parameter(Mandatory)][hashtable]$Query,
        [Parameter(Mandatory)][string[]]$Fields,
        [Parameter(Mandatory)][string]$IdField,
        [Parameter(Mandatory)][ValidateRange(1, 50000)][int]$PageSize
    )
    $key = $Dialect.ListKey[$Resource]
    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    $items = [System.Collections.Generic.List[object]]::new()
    for ($page = 1; ; $page++) {
        $pageQuery = [System.Collections.Hashtable]::new([System.StringComparer]::Ordinal)
        foreach ($k in $Query.Keys) { $pageQuery[$k] = $Query[$k] }
        $pageQuery['page'] = [string]$page
        $response = Invoke-NeoIPCDhis2Get @Endpoint -Path "api/tracker/$Resource" -QueryParameters $pageQuery -Fields $Fields -PageSize $PageSize -AsHashtable -Confirm:$false -WhatIf:$false
        if ($response -isnot [System.Collections.IDictionary] -or -not $response.Contains($key)) { throw "The tracker $Resource read did not return a '$key' list." }
        $pageItems = @(@($response[$key]) | Where-Object { $_ -is [System.Collections.IDictionary] })
        if ($pageItems.Count -eq 0) { break }
        if ($pageItems.Count -gt $PageSize) {
            throw "DHIS2 answered page $page of the tracker $Resource read with $($pageItems.Count) items, more than the $PageSize it asked for, so it did not page the read."
        }
        $new = 0
        foreach ($item in $pageItems) {
            $uid = [string]$item[$IdField]
            if (-not (Test-NeoIPCMetadataUid -Id $uid)) { throw "The tracker $Resource read returned an item whose $IdField '$uid' is no DHIS2 UID." }
            if ($seen.Add($uid)) { $items.Add($item); $new++ }
        }
        if ($new -eq 0) { throw "DHIS2 answered page $page of the tracker $Resource read with items of earlier pages only, so it did not turn the page." }
    }
    , $items.ToArray()
}

function Assert-NeoIPCCoreEvent {
    # Ends a read with New-NeoIPCUnexpectedItemError's error unless the event belongs to NEOIPC_CORE, to the given stage
    # where one is given, and to the asked UIDs where some are given: DHIS2 ignores a parameter name it does not know and
    # widens the read instead.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Item,
        [Parameter(Mandatory)][string]$ProgramId,
        [string]$ProgramStageId,
        [System.Collections.Generic.HashSet[string]]$Asked
    )
    $uid = [string]$Item['event']
    $why = if ([string]$Item['program'] -cne $ProgramId) { 'which belongs to another program than NEOIPC_CORE' }
    elseif ($ProgramStageId -and [string]$Item['programStage'] -cne $ProgramStageId) { 'whose program stage is not the one it asked for' }
    elseif ($null -ne $Asked -and -not $Asked.Contains($uid)) { 'which it did not ask for' }
    if ($why) { throw (New-NeoIPCUnexpectedItemError -Resource 'events' -Item "the event '$uid'" -Reason $why) }
}

function Assert-NeoIPCTrackerItemField {
    # Ends a read with an unexpected-item error (NeoIPCTrackerReadUnexpectedItem) unless the item holds each given
    # field, neither null nor empty. DHIS2 2.40.12 to 2.43.3 write an event's dataValues and a tracked entity's
    # attributes as an empty list when the record holds none (view/Event.java and view/TrackedEntity.java initialize
    # both, and the JSON writer leaves out only nulls), and every event and enrolment of a tracker program names its
    # tracked entity, so an item without such a field is an answer the read does not know; counted, it would pass as a
    # record without values.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Item,
        [Parameter(Mandatory)][string]$Resource,
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][AllowEmptyCollection()][string[]]$Field
    )
    foreach ($f in $Field) {
        # Read without the pipeline, which would turn an empty list into nothing.
        $value = $Item.Contains($f) ? $Item[$f] : $null
        if ($null -eq $value -or ($value -is [string] -and $value.Length -eq 0)) {
            throw (New-NeoIPCTrackerReadError -ErrorId 'UnexpectedItem' -Category InvalidResult -TargetObject $Name `
                    -Message "The $Resource read returned $Name, which holds no $f, a field DHIS2 writes for every such record, so this read returns nothing.")
        }
    }
}

function Get-NeoIPCCoreEventById {
    # The NEOIPC_CORE events with the given UIDs that are not deleted, read in every org unit (orgUnitMode ALL, as
    # Get-NeoIPCCompleteEventList explains) in requests of at most -ChunkSize UIDs, with -Fields; event, program, and
    # programStage are always read. An event that does not exist or is deleted is left out; one the read did not ask
    # for ends it.
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory)][hashtable]$Endpoint,
        [Parameter(Mandatory)]$Dialect,
        [Parameter(Mandatory)][string]$ProgramId,
        [AllowEmptyCollection()][string[]]$EventId = @(),
        [AllowEmptyCollection()][string[]]$Fields = @(),
        [ValidateRange(1, 100)][int]$ChunkSize = 100
    )
    $ordinal = [System.StringComparer]::Ordinal
    $readFields = Get-NeoIPCDistinctValue -Value (@('event', 'program', 'programStage') + $Fields)
    $ids = Get-NeoIPCDistinctValue -Value $EventId
    foreach ($id in $ids) { if (-not (Test-NeoIPCMetadataUid -Id $id)) { throw "'$id' is no DHIS2 UID, so no event can be read by it." } }
    $names = $Dialect.EventQuery
    $found = [System.Collections.Generic.List[object]]::new()
    foreach ($chunk in (Split-NeoIPCList -Value $ids -Separator $names.EventSeparator -MaximumCount $ChunkSize)) {
        $asked = [System.Collections.Generic.HashSet[string]]::new([string[]]$chunk, $ordinal)
        $query = [System.Collections.Hashtable]::new($ordinal)
        $query['program'] = $ProgramId
        $query[$Dialect.OrgUnitMode] = 'ALL'
        $query[$names.Events] = $chunk -join $names.EventSeparator
        $unread = [System.Collections.Generic.HashSet[string]]::new([string[]]$chunk, $ordinal)
        foreach ($e in (Get-NeoIPCTrackerList -Endpoint $Endpoint -Dialect $Dialect -Resource 'events' -Query $query -Fields $readFields)) {
            Assert-NeoIPCCoreEvent -Item $e -ProgramId $ProgramId -Asked $asked
            if ($unread.Remove([string]$e['event'])) { $found.Add($e) }
        }
    }
    , $found.ToArray()
}

function Get-NeoIPCCompleteEventList {
    # Every NEOIPC_CORE event of the given stages that is not deleted, in every org unit, with -Fields (event, program,
    # programStage, and trackedEntity are always read), each once, stage by stage. Per stage:
    #   1. an inventory: the UIDs of the stage's events, read in pages of -InventoryPageSize;
    #   2. the events with their fields, read in pages of -PageSize, so that no response holds the whole instance;
    #   3. every inventoried event that step 2 missed, which a change between the pages can shift past a page's edge,
    #      read by its UID (Get-NeoIPCCoreEventById). An inventoried event that cannot be read then ends the read: it was
    #      deleted, or the instance changed, while it was read.
    # Every item is checked against its request (Assert-NeoIPCCoreEvent), and every event read with its fields must
    # hold its trackedEntity and, where -Fields reads them, its dataValues (Assert-NeoIPCTrackerItemField).
    # The reads take orgUnitMode ALL, which only an account with ALL or F_TRACKED_ENTITY_INSTANCE_SEARCH_IN_ALL_ORGUNITS
    # may use: with ACCESSIBLE, DHIS2 before 2.43 selects a CLOSED program's events within the data-capture org units
    # even for a superuser (2.40.12 dxf2 JdbcEventStore.createAccessibleSql:1413), while ALL adds no org-unit condition
    # on any release (2.40.12 JdbcEventStore.getOrgUnitSql:1391; 2.41.11 and 2.42.7 tracker JdbcEventStore.getOrgUnitSql;
    # 2.43.3 OrgUnitQueryBuilder.buildOwnershipClause). From 2.41 a read with a program joins the patient's program
    # owner, so an event whose patient has no owner record in NEOIPC_CORE is beyond every such read, as DHIS2 writes one
    # with each enrolment.
    # The order: 2.41 and later order events by their primary key unless told otherwise (DEFAULT_ORDER 'ev_id desc'),
    # which is total and stable, while 2.40 orders them by lastupdated, which is neither, so 2.40 is asked to order them
    # by UID, to which it adds the primary key (2.40.12 JdbcEventStore.getOrderQuery:1995).
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory)][hashtable]$Endpoint,
        [Parameter(Mandatory)][version]$Version,
        [Parameter(Mandatory)][string]$ProgramId,
        [Parameter(Mandatory)][AllowEmptyCollection()][string[]]$ProgramStageId,
        [AllowEmptyCollection()][string[]]$Fields = @('dataValues[dataElement,value]'),
        [ValidateRange(1, 50000)][int]$PageSize = 250,
        [ValidateRange(1, 50000)][int]$InventoryPageSize = 5000
    )
    $ordinal = [System.StringComparer]::Ordinal
    $dialect = Get-NeoIPCTrackerDialect -Version $Version
    $readFields = Get-NeoIPCDistinctValue -Value (@('event', 'program', 'programStage', 'trackedEntity') + $Fields)
    $required = @('trackedEntity') + @(if (@($Fields | Where-Object { ($_ -split '\[', 2)[0] -ceq 'dataValues' }).Count -gt 0) { 'dataValues' })
    $result = [System.Collections.Generic.List[object]]::new()
    $taken = [System.Collections.Generic.HashSet[string]]::new($ordinal)
    foreach ($stageId in (Get-NeoIPCDistinctValue -Value $ProgramStageId)) {
        if (-not (Test-NeoIPCMetadataUid -Id $stageId)) { throw "'$stageId' is no DHIS2 UID, so no program stage can be read by it." }
        $query = [System.Collections.Hashtable]::new($ordinal)
        $query['program'] = $ProgramId
        $query[$dialect.EventQuery.ProgramStage] = $stageId
        $query[$dialect.OrgUnitMode] = 'ALL'
        # NEOIPC-COMPAT(dhis2-2.40-tracker-dialect): see Get-NeoIPCTrackerDialect.
        if ($Version -lt [version]'2.41') { $query['order'] = 'event:asc' }

        $inventory = Get-NeoIPCTrackerPagedList -Endpoint $Endpoint -Dialect $dialect -Resource 'events' -Query $query -Fields 'event', 'program', 'programStage' -IdField 'event' -PageSize $InventoryPageSize
        foreach ($e in $inventory) { Assert-NeoIPCCoreEvent -Item $e -ProgramId $ProgramId -ProgramStageId $stageId }
        $events = Get-NeoIPCTrackerPagedList -Endpoint $Endpoint -Dialect $dialect -Resource 'events' -Query $query -Fields $readFields -IdField 'event' -PageSize $PageSize
        $read = [System.Collections.Generic.HashSet[string]]::new($ordinal)
        foreach ($e in $events) {
            Assert-NeoIPCCoreEvent -Item $e -ProgramId $ProgramId -ProgramStageId $stageId
            Assert-NeoIPCTrackerItemField -Item $e -Resource 'events' -Name "the event '$($e['event'])'" -Field $required
            $null = $read.Add([string]$e['event'])
        }
        $missed = @($inventory | ForEach-Object { [string]$_['event'] } | Where-Object { -not $read.Contains($_) })
        if ($missed.Count -gt 0) {
            $again = Get-NeoIPCCoreEventById -Endpoint $Endpoint -Dialect $dialect -ProgramId $ProgramId -EventId $missed -Fields $readFields
            foreach ($e in $again) {
                Assert-NeoIPCCoreEvent -Item $e -ProgramId $ProgramId -ProgramStageId $stageId
                Assert-NeoIPCTrackerItemField -Item $e -Resource 'events' -Name "the event '$($e['event'])'" -Field $required
                $null = $read.Add([string]$e['event'])
            }
            $lost = @($missed | Where-Object { -not $read.Contains($_) })
            if ($lost.Count -gt 0) {
                throw (New-NeoIPCTrackerReadError -ErrorId 'Incomplete' -Category InvalidResult -TargetObject $lost `
                        -Message "$($lost.Count) of the events the inventory of the program stage '$stageId' listed could not be read again ($($lost[0])$(if ($lost.Count -gt 1) { ', ...' })): they were deleted, or the instance changed, during the read. Run it again once the instance is quiet.")
            }
            $events = @($events) + @($again)
        }
        foreach ($e in $events) { if ($taken.Add([string]$e['event'])) { $result.Add($e) } }
    }
    , $result.ToArray()
}

function Get-NeoIPCCompleteTrackedEntityList {
    # Every tracked entity that is not deleted and has an enrolment in NEOIPC_CORE that is not deleted and has a program
    # owner, in every org unit, with -Fields (trackedEntity is always read), each once, together with the ones
    # -TrackedEntityId names, such as the patients of the events Get-NeoIPCCompleteEventList read. A patient whose only
    # such enrolment was deleted is not read, although DHIS2 keeps the patient; and of an attribute that belongs to no
    # tracked-entity type and no program, DHIS2 returns no value (2.40.12 TrackedEntityInstanceAggregate and 2.41.11
    # TrackedEntityAggregate, filterAttributes). Where the inventory lacks a tracked entity that -TrackedEntityId names,
    # a warning gives their number, or, with -StopOnGap, an error ends the read, since one that it lacks and that has no
    # event stays unread. In two steps:
    #   1. an inventory of their UIDs, read in pages of -InventoryPageSize: on 2.41 and later the tracked entities of
    #      NEOIPC_CORE, ordered by their primary key unless told otherwise (DEFAULT_ORDER 'trackedentityid desc'); on
    #      2.40 the patients of NEOIPC_CORE's enrolments, ordered by the enrolment's UID, since its default order is none
    #      (2.40.12 HibernateProgramInstanceStore:241) and its tracked-entity read with a program keeps, for every
    #      account, only those owned within the data-capture org units (2.40.12 TrackedEntityInstanceAggregate:227),
    #      while its enrolment read checks no owner for a superuser
    #      (DefaultTrackerOwnershipManager.canSkipOwnershipCheck), and an enrolment that names its patient by no UID
    #      ends the read;
    #   2. the tracked entities with their fields, read by UID in requests of at most -ChunkSize, so that no response
    #      holds the whole instance. On 2.40 without the program, which needs none with UIDs given and then checks no
    #      owner (2.40.12 DefaultTrackedEntityInstanceService.validate); with it on 2.41 and later, where the attributes
    #      a read returns are the type's and, with a program, the program's (2.42.7 TrackedEntityAggregate). A tracked
    #      entity that step 2 cannot read ends the read: it was deleted, or the instance changed, while it was read; so
    #      does one without its attributes where -Fields reads them (Assert-NeoIPCTrackerItemField).
    # Every read takes orgUnitMode ALL, as Get-NeoIPCCompleteEventList explains; on 2.41 the tracked-entity read with a
    # program then checks no owner either (2.41.11 TrackedEntityAggregate:219). No read names the tracked-entity type:
    # outside the account's data-capture org units, 2.40 to 2.42 cap such a read at the type's maxTeiCountToReturn, and
    # on 2.40 the type's condition ends with a bare number, which PostgreSQL 15 and later refuse before an ORDER BY
    # (2.40.12 HibernateTrackedEntityInstanceStore:652). A paged read also escapes the unpaged read's silent limit of
    # KeyTrackedEntityMaxLimit (50000 by default; 2.40.12 HibernateTrackedEntityInstanceStore:1354); from 2.41 DHIS2
    # refuses a paged tracked-entity read whose page size exceeds that setting where it is above zero (2.41.11, 2.42.7,
    # and 2.43.3 TrackedEntityOperationParamsMapper.validatePagination), so a setting below -InventoryPageSize stops the
    # inventory.
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory)][hashtable]$Endpoint,
        [Parameter(Mandatory)][version]$Version,
        [Parameter(Mandatory)][string]$ProgramId,
        [AllowEmptyCollection()][string[]]$Fields = @('attributes[attribute,value]'),
        [AllowEmptyCollection()][string[]]$TrackedEntityId = @(),
        [switch]$StopOnGap,
        [ValidateRange(1, 50000)][int]$InventoryPageSize = 5000,
        [ValidateRange(1, 100)][int]$ChunkSize = 100
    )
    $ordinal = [System.StringComparer]::Ordinal
    $dialect = Get-NeoIPCTrackerDialect -Version $Version
    $legacy = $Version -lt [version]'2.41'
    $query = [System.Collections.Hashtable]::new($ordinal)
    $query['program'] = $ProgramId
    $query[$dialect.OrgUnitMode] = 'ALL'
    $ids = [System.Collections.Generic.List[string]]::new()
    if ($legacy) {
        # NEOIPC-COMPAT(dhis2-2.40-tracker-dialect): see Get-NeoIPCTrackerDialect.
        $query['order'] = 'uid:asc'
        foreach ($enrollment in (Get-NeoIPCTrackerPagedList -Endpoint $Endpoint -Dialect $dialect -Resource 'enrollments' -Query $query -Fields 'enrollment', 'program', 'trackedEntity' -IdField 'enrollment' -PageSize $InventoryPageSize)) {
            $name = "the enrolment '$($enrollment['enrollment'])'"
            if ([string]$enrollment['program'] -cne $ProgramId) {
                throw (New-NeoIPCUnexpectedItemError -Resource 'enrollments' -Item $name -Reason 'which belongs to another program than NEOIPC_CORE')
            }
            Assert-NeoIPCTrackerItemField -Item $enrollment -Resource 'enrollments' -Name $name -Field 'trackedEntity'
            $patient = [string]$enrollment['trackedEntity']
            if (-not (Test-NeoIPCMetadataUid -Id $patient)) {
                throw (New-NeoIPCTrackerReadError -ErrorId 'UnexpectedItem' -Category InvalidResult -TargetObject $name `
                        -Message "The enrollments read returned $name, whose trackedEntity '$patient' is no DHIS2 UID, so this read returns nothing.")
            }
            $ids.Add($patient)
        }
    }
    else {
        foreach ($te in (Get-NeoIPCTrackerPagedList -Endpoint $Endpoint -Dialect $dialect -Resource 'trackedEntities' -Query $query -Fields 'trackedEntity', 'programOwners[program]' -IdField 'trackedEntity' -PageSize $InventoryPageSize)) {
            $owned = @(@($te['programOwners']) | Where-Object { $_ -is [System.Collections.IDictionary] -and [string]$_['program'] -ceq $ProgramId })
            if ($owned.Count -eq 0) {
                throw (New-NeoIPCUnexpectedItemError -Resource 'trackedEntities' -Item "the tracked entity '$($te['trackedEntity'])'" -Reason 'which has no owner in NEOIPC_CORE')
            }
            $ids.Add([string]$te['trackedEntity'])
        }
    }
    $inventoried = [System.Collections.Generic.HashSet[string]]::new([string[]]$ids.ToArray(), $ordinal)
    $missed = @(foreach ($id in (Get-NeoIPCDistinctValue -Value $TrackedEntityId)) { if (-not $inventoried.Contains($id)) { $id } })
    if ($missed.Count -gt 0) {
        $gap = "DHIS2's list of NEOIPC_CORE's patients lacks $($missed.Count) $(if ($missed.Count -eq 1) { 'patient' } else { 'patients' }) of the events read ($($missed[0])$(if ($missed.Count -gt 1) { ', ...' }))"
        $unseen = 'The list has a gap, then, and a patient missing from it who has no event is not read, and is named nowhere.'
        if ($StopOnGap) {
            # On 2.40.12 the read of the enrolments needs an owner row that the read of the events does without
            # (HibernateProgramInstanceStore, JdbcEventStore), so the second cause stops every run.
            throw (New-NeoIPCTrackerReadError -ErrorId 'Incomplete' -Category InvalidResult -TargetObject $missed -Message ("$gap. $unseen So the run stops here, and has written nothing. " +
                    'Two causes are known: an enrolment deleted while the run read, after which a run that no one works beside goes through; and an enrolment without a program owner, which stops every run.'))
        }
        Write-Warning "$gap, which are read all the same. $unseen"
    }
    $ids.AddRange([string[]]$missed)
    $wanted = Get-NeoIPCDistinctValue -Value $ids
    foreach ($id in $wanted) { if (-not (Test-NeoIPCMetadataUid -Id $id)) { throw "'$id' is no DHIS2 UID, so no tracked entity can be read by it." } }

    $readFields = Get-NeoIPCDistinctValue -Value (@('trackedEntity') + $Fields)
    $required = @(if (@($Fields | Where-Object { ($_ -split '\[', 2)[0] -ceq 'attributes' }).Count -gt 0) { 'attributes' })
    $names = $dialect.TrackedEntityQuery
    $result = [System.Collections.Generic.List[object]]::new()
    $lost = [System.Collections.Generic.List[string]]::new()
    foreach ($chunk in (Split-NeoIPCList -Value $wanted -Separator $names.Separator -MaximumCount $ChunkSize)) {
        $asked = [System.Collections.Generic.HashSet[string]]::new([string[]]$chunk, $ordinal)
        $unread = [System.Collections.Generic.HashSet[string]]::new([string[]]$chunk, $ordinal)
        $chunkQuery = [System.Collections.Hashtable]::new($ordinal)
        $chunkQuery[$dialect.OrgUnitMode] = 'ALL'
        $chunkQuery[$names.TrackedEntities] = $chunk -join $names.Separator
        # NEOIPC-COMPAT(dhis2-2.40-tracker-dialect): see Get-NeoIPCTrackerDialect.
        if (-not $legacy) { $chunkQuery['program'] = $ProgramId }
        foreach ($te in (Get-NeoIPCTrackerList -Endpoint $Endpoint -Dialect $dialect -Resource 'trackedEntities' -Query $chunkQuery -Fields $readFields)) {
            $uid = [string]$te['trackedEntity']
            if (-not $asked.Contains($uid)) {
                throw (New-NeoIPCUnexpectedItemError -Resource 'trackedEntities' -Item "the tracked entity '$uid'" -Reason 'which it did not ask for')
            }
            Assert-NeoIPCTrackerItemField -Item $te -Resource 'trackedEntities' -Name "the tracked entity '$uid'" -Field $required
            if ($unread.Remove($uid)) { $result.Add($te) }
        }
        $lost.AddRange([string[]]@($unread))
    }
    if ($lost.Count -gt 0) {
        throw (New-NeoIPCTrackerReadError -ErrorId 'Incomplete' -Category InvalidResult -TargetObject $lost.ToArray() `
                -Message "$($lost.Count) of the tracked entities the inventory listed could not be read ($($lost[0])$(if ($lost.Count -gt 1) { ', ...' })): they were deleted, or the instance changed, during the read. Run it again once the instance is quiet.")
    }
    , $result.ToArray()
}

function Measure-NeoIPCRecordedOptionValue {
    # The values the records carry under the scope's option-set elements: one row per element and distinct value, with
    # the number of records that hold it under that element (Count) and their UIDs (Records, an event's or a tracked
    # entity's as the element's Source says), so that a caller can count the records holding a value under any element
    # once. Values compare exactly, or ignoring case with -IgnoreCase, a row then showing the spelling met first. An
    # empty value is no recorded value. An event's values are its dataValues, a tracked entity's its attributes, the
    # first value of an attribute counting. Rows come in the order first met. With -EveryElement, the values under every
    # other data element and attribute count as well, each such element with its Source and Id and no Code.
    [CmdletBinding()]
    [OutputType([pscustomobject[]])]
    param(
        [Parameter(Mandatory)][pscustomobject]$Scope,
        [AllowEmptyCollection()][object[]]$EventRecord = @(),
        [AllowEmptyCollection()][object[]]$TrackedEntityRecord = @(),
        [switch]$IgnoreCase,
        [switch]$EveryElement
    )
    $valueComparer = if ($IgnoreCase) { [System.StringComparer]::OrdinalIgnoreCase } else { [System.StringComparer]::Ordinal }
    $byElement = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::Ordinal)
    $rows = [System.Collections.Generic.List[object]]::new()
    $tally = {
        param($Element, [string]$Value, [string]$Record)
        $key = "$($Element.Source)|$($Element.Id)"
        if (-not $byElement.ContainsKey($key)) { $byElement[$key] = [System.Collections.Generic.Dictionary[string, object]]::new($valueComparer) }
        $values = $byElement[$key]
        if (-not $values.ContainsKey($Value)) {
            $values[$Value] = [pscustomobject]@{ Element = $Element; Value = $Value; Count = 0; Records = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal) }
            $rows.Add($values[$Value])
        }
        $values[$Value].Count++
        $null = $values[$Value].Records.Add($Record)
    }
    $elementOf = {
        param([string]$Source, $Listed, [string]$Id)
        if ($Listed.ContainsKey($Id)) { $Listed[$Id] }
        elseif ($EveryElement) { [pscustomobject]@{ Source = $Source; Id = $Id; Code = $null } }
    }
    foreach ($e in $EventRecord) {
        if ($e -isnot [System.Collections.IDictionary]) { continue }
        $held = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
        foreach ($dv in @($e['dataValues'])) {
            if ($dv -isnot [System.Collections.IDictionary]) { continue }
            $id = [string]$dv['dataElement']
            $value = [string]$dv['value']
            $element = & $elementOf 'Event' $Scope.DataElements $id
            if ([string]::IsNullOrEmpty($value) -or $null -eq $element -or -not $held.Add($id)) { continue }
            & $tally $element $value ([string]$e['event'])
        }
    }
    foreach ($te in $TrackedEntityRecord) {
        if ($te -isnot [System.Collections.IDictionary]) { continue }
        $held = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
        foreach ($av in @($te['attributes'])) {
            if ($av -isnot [System.Collections.IDictionary]) { continue }
            $id = [string]$av['attribute']
            $value = [string]$av['value']
            $element = & $elementOf 'Attribute' $Scope.Attributes $id
            if ([string]::IsNullOrEmpty($value) -or $null -eq $element -or -not $held.Add($id)) { continue }
            & $tally $element $value ([string]$te['trackedEntity'])
        }
    }
    , $rows.ToArray()
}

function ConvertTo-NeoIPCRecordedOptionCodeMap {
    # A map of old code to new code as Update-NeoIPCRecordedOptionCode takes it, as an ordinal map (Map), and what is
    # wrong with it (Problems): an empty map, a blank code, a code mapped to itself, and a new code that is an old code
    # as well, which one run would leave for the next to rewrite again.
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$CodeMap)
    $map = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::Ordinal)
    $problems = [System.Collections.Generic.List[string]]::new()
    foreach ($key in $CodeMap.Keys) {
        $old = [string]$key
        $new = [string]$CodeMap[$key]
        if ([string]::IsNullOrWhiteSpace($old) -or [string]::IsNullOrWhiteSpace($new)) { $problems.Add("the entry '$old' to '$new' has a blank code"); continue }
        if ($old -ceq $new) { $problems.Add("'$old' is mapped to itself"); continue }
        $map[$old] = $new
    }
    foreach ($old in $map.Keys) {
        if ($map.ContainsKey($map[$old])) { $problems.Add("the new code '$($map[$old])' of '$old' is an old code as well") }
    }
    if ($map.Count -eq 0 -and $problems.Count -eq 0) { $problems.Add('it maps no code') }
    [pscustomobject]@{ Map = $map; Problems = $problems.ToArray() }
}

function Get-NeoIPCEventSnapshot {
    # The NEOIPC_CORE events with the given UIDs as an update reads them ($script:NeoIPCEventSnapshotFields), one request
    # each, keyed by UID in the order given. Ends the read with New-NeoIPCUnexpectedItemError's error when an answer is
    # no event, another event than the one asked for, or an event of another program; an event DHIS2 does not find ends
    # it with the GET helper's error.
    [CmdletBinding()]
    [OutputType([System.Collections.Generic.Dictionary[string, object]])]
    param(
        [Parameter(Mandatory)][hashtable]$Endpoint,
        [Parameter(Mandatory)][string]$ProgramId,
        [Parameter(Mandatory)][AllowEmptyCollection()][string[]]$EventId
    )
    $result = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::Ordinal)
    foreach ($id in (Get-NeoIPCDistinctValue -Value $EventId)) {
        if (-not (Test-NeoIPCMetadataUid -Id $id)) { throw "'$id' is no DHIS2 UID, so no event can be read by it." }
        $read = Invoke-NeoIPCDhis2Get @Endpoint -Path "api/tracker/events/$id" -Fields $script:NeoIPCEventSnapshotFields -AsHashtable -Confirm:$false -WhatIf:$false
        $why = if ($read -isnot [System.Collections.IDictionary]) { 'which is no event' }
        elseif ([string]$read['event'] -cne $id) { "the event '$($read['event'])', which it did not ask for" }
        elseif ([string]$read['program'] -cne $ProgramId) { 'which belongs to another program than NEOIPC_CORE' }
        if ($why) { throw (New-NeoIPCUnexpectedItemError -Resource 'events' -Item "an answer to the read of the event '$id'" -Reason $why) }
        $result[$id] = $read
    }
    $result
}

function Get-NeoIPCEventClearedProblem {
    # What an update by 2.40.12's import would lose of an event read by Get-NeoIPCEventSnapshot, since the import clears
    # both fields on every update ($script:NeoIPCEventClearedField): 'StoredBy' when storedBy is another account than the
    # one that createdBy names, 'OnlyStoredBy' when createdBy has no username that it could be compared with, whether or not
    # it has a UID, and 'AssignedUser' when a user is assigned to it. 2.40.12 answers a read of an event without an assigned user with an empty one
    # (EventMapper.buildUserInfo), so the user's own fields decide.
    [CmdletBinding()]
    [OutputType([string[]])]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Snapshot)
    $name = { param($User, [string[]]$Field) if ($User -is [System.Collections.IDictionary]) { foreach ($f in $Field) { if ($User[$f]) { [string]$User[$f] } } } else { [string]$User } }
    $storedBy = [string]$Snapshot[$script:NeoIPCEventClearedField]
    $createdBy = [string](& $name $Snapshot['createdBy'] 'username')
    $problems = @(
        if ($storedBy -and -not $createdBy) { 'OnlyStoredBy' }
        elseif ($storedBy -and $storedBy -cne $createdBy) { 'StoredBy' }
        if (@(& $name $Snapshot['assignedUser'] 'uid', 'username' | Where-Object { $_ }).Count -gt 0) { 'AssignedUser' }
    )
    , [string[]]$problems
}

function New-NeoIPCEventUpdatePayload {
    # The import payload of one event that sets the given data values (data element UID to new value) and leaves the
    # rest of the event as DHIS2 holds it, unless its status is VISITED, which the import turns into ACTIVE, or it is
    # not completed but holds a completion date or user, which the import clears (see $script:NeoIPCEventUpdateFields;
    # Update-NeoIPCRecordedOptionCode refuses both before any import): the fields $script:NeoIPCEventUpdateFields
    # names, echoed from the read, and only the data values that change, since 2.40.12's persister keeps every stored
    # value the payload leaves out (EventPersister.handleDataValues:193-244) and its validation checks only the
    # payload's values against their option sets (DataValuesValidator:70). The timestamps go back as DHIS2 wrote them,
    # which is the text it parses them from again: 2.40.12 writes and reads an instant as the same text without a zone
    # (WriteInstantStdSerializer:45, ParseInstantStdDeserializer:50). Throws when the read lacks a field an update needs
    # or a value to change.
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Snapshot,
        [Parameter(Mandatory)][System.Collections.IDictionary]$NewValue
    )
    $ordinal = [System.StringComparer]::Ordinal
    $uid = [string]$Snapshot['event']
    $payload = [System.Collections.Specialized.OrderedDictionary]::new($ordinal)
    foreach ($field in $script:NeoIPCEventUpdateFields) { if ($Snapshot.Contains($field)) { $payload[$field] = $Snapshot[$field] } }
    foreach ($field in 'event', 'program', 'programStage', 'enrollment', 'orgUnit', 'status') {
        if ([string]::IsNullOrEmpty([string]$payload[$field])) { throw "DHIS2's read of the event '$uid' holds no $field, which an update of the event must carry." }
    }
    $read = [System.Collections.Generic.Dictionary[string, object]]::new($ordinal)
    foreach ($dv in @($Snapshot['dataValues'])) { if ($dv -is [System.Collections.IDictionary]) { $read[[string]$dv['dataElement']] = $dv } }
    $values = [System.Collections.Generic.List[object]]::new()
    foreach ($dataElement in $NewValue.Keys) {
        $id = [string]$dataElement
        if (-not $read.ContainsKey($id)) { throw "DHIS2's read of the event '$uid' holds no value of the data element '$id' to change." }
        # The persister stores the payload's storedBy, null included (EventPersister:222), and audits its
        # providedElsewhere (325), so both go back as read. updatedAt stays out: the persister would store it as the
        # changed value's lastUpdated (314), dating the change back.
        $value = [System.Collections.Specialized.OrderedDictionary]::new($ordinal)
        $value['dataElement'] = $id
        $value['value'] = [string]$NewValue[$dataElement]
        $value['storedBy'] = $read[$id]['storedBy']
        $value['providedElsewhere'] = [bool]$read[$id]['providedElsewhere']
        $values.Add($value)
    }
    $payload['dataValues'] = $values.ToArray()
    $payload
}

function Compare-NeoIPCEventSnapshot {
    # What differs between an event's read before an update and its read after it beyond the update's own changes (data
    # element UID to new value), one line each: a changed value must hold its new code and keep its storedBy,
    # providedElsewhere, and createdAt; every other value and every other field read must be as before. With
    # -AcceptCleared the event's own storedBy may be gone ($script:NeoIPCEventClearedField), but hold no other account.
    # A field that names an account ($script:NeoIPCEventAccountFields) is said to have changed without the account.
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Before,
        [Parameter(Mandatory)][System.Collections.IDictionary]$After,
        [Parameter(Mandatory)][System.Collections.IDictionary]$NewValue,
        [switch]$AcceptCleared
    )
    $ordinal = [System.StringComparer]::Ordinal
    $differences = [System.Collections.Generic.List[string]]::new()
    $text = { param($v) if ($null -eq $v) { '' } else { ConvertTo-Json -InputObject $v -Depth 100 -Compress } }
    $compare = {
        param([System.Collections.IDictionary]$Old, [System.Collections.IDictionary]$New, [string[]]$Skip, [string]$What)
        foreach ($field in (Get-NeoIPCDistinctValue -Value (@($Old.Keys) + @($New.Keys)))) {
            if ($Skip -ccontains $field) { continue }
            $was = & $text $Old[$field]
            $is = & $text $New[$field]
            if ($was -ceq $is) { continue }
            if ($script:NeoIPCEventAccountFields -ccontains $field) {
                # An event without an assigned user is read with an empty one.
                $was = if ($was -and $was -cne '{}') { 'an account' }
                $is = if ($is -and $is -cne '{}') { if ($was) { 'another account' } else { 'an account' } }
            }
            $differences.Add("$What $field changed from $(if ($was) { $was } else { 'none' }) to $(if ($is) { $is } else { 'none' })")
        }
    }
    $cleared = $AcceptCleared -and [string]::IsNullOrEmpty([string]$After[$script:NeoIPCEventClearedField])
    & $compare $Before $After @('dataValues'; if ($cleared) { $script:NeoIPCEventClearedField }) 'its'
    $values = {
        param($Record)
        $byElement = [System.Collections.Generic.Dictionary[string, object]]::new($ordinal)
        foreach ($dv in @($Record['dataValues'])) { if ($dv -is [System.Collections.IDictionary]) { $byElement[[string]$dv['dataElement']] = $dv } }
        $byElement
    }
    $old = & $values $Before
    $new = & $values $After
    $empty = [System.Collections.Generic.Dictionary[string, object]]::new($ordinal)
    $changed = [System.Collections.Generic.HashSet[string]]::new([string[]]@($NewValue.Keys), $ordinal)
    foreach ($id in (Get-NeoIPCDistinctValue -Value (@($old.Keys) + @($new.Keys) + @($NewValue.Keys)))) {
        $was = if ($old.ContainsKey($id)) { $old[$id] } else { $empty }
        $is = if ($new.ContainsKey($id)) { $new[$id] } else { $empty }
        if ($changed.Contains($id)) {
            if ([string]$is['value'] -cne [string]$NewValue[$id]) {
                $differences.Add("the value of the data element $id is $(& $text $is['value']), not the new code $(& $text ([string]$NewValue[$id]))")
            }
            & $compare $was $is @('dataElement', 'value', 'updatedAt') "the value of the data element ${id}:"
        }
        else { & $compare $was $is @() "the value of the data element ${id}:" }
    }
    , $differences.ToArray()
}

function ConvertFrom-NeoIPCTrackerEventImportResponse {
    # DHIS2's answer to a synchronous tracker import of events, read for the events the request carried. IsReport tells
    # DHIS2's import report, which 2.40.12 answers bare, with HTTP 409 when its status is ERROR and 200 otherwise
    # (TrackerImportController.syncPostJsonTracker:139-144), from everything else: a web message (which carries
    # httpStatusCode), a body that is no JSON object, and a status that does not fit the report's. Errors lists the
    # report's error reports for the request's events or for none (a commit that throws reports its message alone,
    # ImportReport.withError), Warnings the report's warning reports for the request's events or for none, which leave
    # its status OK (a program rule's warning, or E1308 for a value an ASSIGN rule sets; 2.40.12 ValidationReport
    # serializes them as warningReports, each with uid, warningCode, and message), Foreign the UIDs an error or warning
    # report names that the request did not carry, and Reported the request's events the report's EVENT object reports
    # list, which only a commit fills (AbstractTrackerPersister:142-143).
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [AllowNull()]$StatusCode,
        [AllowNull()]$Body,
        [Parameter(Mandatory)][string[]]$EventId
    )
    $ordinal = [System.StringComparer]::Ordinal
    $asked = [System.Collections.Generic.HashSet[string]]::new([string[]]$EventId, $ordinal)
    $report = if ($Body -is [System.Collections.IDictionary]) { $Body }
    elseif ($null -ne $Body -and $Body -isnot [string] -and $Body -isnot [System.ValueType]) {
        ConvertTo-Json -InputObject $Body -Depth 100 -Compress | ConvertFrom-Json -AsHashtable
    }
    $status = if ($report -is [System.Collections.IDictionary]) { [string]$report['status'] } else { '' }
    $code = if ($null -ne $StatusCode) { [int]$StatusCode } else { $null }
    $isReport = $report -is [System.Collections.IDictionary] -and -not $report.Contains('httpStatusCode') -and
    $status -cin 'OK', 'WARNING', 'ERROR' -and ($report.Contains('validationReport') -or $report.Contains('stats') -or $report.Contains('bundleReport')) -and
    (($status -ceq 'ERROR' -and $code -eq 409) -or ($status -cne 'ERROR' -and $code -eq 200))
    $errors = [System.Collections.Generic.List[object]]::new()
    $warnings = [System.Collections.Generic.List[object]]::new()
    $foreign = [System.Collections.Generic.List[string]]::new()
    $reported = [System.Collections.Generic.List[string]]::new()
    if ($isReport) {
        $validation = $report['validationReport']
        $errorReports = if ($validation -is [System.Collections.IDictionary]) { @($validation['errorReports']) } else { @() }
        foreach ($er in $errorReports) {
            if ($er -isnot [System.Collections.IDictionary]) { continue }
            $uid = [string]$er['uid']
            if ($uid -and -not $asked.Contains($uid)) { $foreign.Add($uid); continue }
            $errors.Add([pscustomobject]@{ Uid = $uid; ErrorCode = [string]$er['errorCode']; Message = [string]$er['message'] })
        }
        $warningReports = if ($validation -is [System.Collections.IDictionary]) { @($validation['warningReports']) } else { @() }
        foreach ($wr in $warningReports) {
            if ($wr -isnot [System.Collections.IDictionary]) { continue }
            $uid = [string]$wr['uid']
            if ($uid -and -not $asked.Contains($uid)) { $foreign.Add($uid); continue }
            $warnings.Add([pscustomobject]@{ Uid = $uid; WarningCode = [string]$wr['warningCode']; Message = [string]$wr['message'] })
        }
        $bundle = $report['bundleReport']
        $types = if ($bundle -is [System.Collections.IDictionary]) { $bundle['typeReportMap'] }
        $events = if ($types -is [System.Collections.IDictionary]) { $types['EVENT'] }
        $objectReports = if ($events -is [System.Collections.IDictionary]) { @($events['objectReports']) } else { @() }
        foreach ($or in $objectReports) {
            if ($or -isnot [System.Collections.IDictionary]) { continue }
            $uid = [string]$or['uid']
            if ($asked.Contains($uid)) { $reported.Add($uid) } else { $foreign.Add($uid) }
        }
    }
    [pscustomobject]@{
        HttpStatusCode = $code
        IsReport       = [bool]$isReport
        Status         = $status
        Message        = $(if ($report -is [System.Collections.IDictionary]) { [string]$report['message'] } elseif ($Body -is [string]) { $Body.Substring(0, [Math]::Min(300, $Body.Length)) } else { '' })
        Errors         = $errors.ToArray()
        Warnings       = $warnings.ToArray()
        Foreign        = $foreign.ToArray()
        Reported       = $reported.ToArray()
    }
}

function Get-NeoIPCOptionByCode {
    # The options whose code equals each given code exactly, keyed by the code, compared exactly, in the order given:
    # for each an array of ordered dictionaries with id, code, name, and optionSet (absent for an option no set lists),
    # empty when no option has the code. DHIS2 keeps an option's code unique within its set only, so a code can name
    # several options. One request per code, filtered with eq, which compares exactly (2.40.12 and 2.41.11
    # DefaultJpaQueryParser:117, beside ieq, which ignores case). Throws on an answer without an options list, and on an
    # option whose code is not the one asked for or whose id is no UID: DHIS2 widens a read whose filter it ignores.
    [CmdletBinding()]
    [OutputType([System.Collections.Generic.Dictionary[string, object]])]
    param(
        [Parameter(Mandatory)][hashtable]$Endpoint,
        [Parameter(Mandatory)][AllowEmptyCollection()][string[]]$Code
    )
    $result = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::Ordinal)
    foreach ($c in (Get-NeoIPCDistinctValue -Value $Code)) {
        $response = Invoke-NeoIPCDhis2Get @Endpoint -Path 'api/options' -Fields 'id', 'code', 'name', 'optionSet[id,code]' -Filter "code:eq:$c" -AsHashtable -Confirm:$false -WhatIf:$false
        if ($response -isnot [System.Collections.IDictionary] -or $null -eq $response['options']) { throw "DHIS2's read of the options with the code '$c' returned no 'options' list." }
        $found = [System.Collections.Generic.List[object]]::new()
        foreach ($option in @($response['options'])) {
            if ($option -isnot [System.Collections.IDictionary]) { continue }
            if ([string]$option['code'] -cne $c -or -not (Test-NeoIPCMetadataUid -Id ([string]$option['id']))) {
                throw "DHIS2 answered the read of the options with the code '$c' with the option '$($option['id'])', whose code is '$($option['code'])'. DHIS2 ignores a filter it cannot apply and widens the read instead of refusing it."
            }
            $found.Add($option)
        }
        $result[$c] = $found.ToArray()
    }
    $result
}

function Get-NeoIPCOptionReference {
    # What in DHIS2's metadata names each given option, keyed by its UID, compared exactly: OptionSets, the option sets
    # whose options list it; OptionGroups, the option groups that list it; and RuleActions, the program rule actions
    # whose option it is, each named by its code, or its UID where it has none, a rule action by its UID and its rule's
    # name. Every option set, option group, and program rule action is read and matched here, so that no answer hangs
    # on how DHIS2 filters by a property of a nested object.
    [CmdletBinding()]
    [OutputType([System.Collections.Generic.Dictionary[string, object]])]
    param(
        [Parameter(Mandatory)][hashtable]$Endpoint,
        [Parameter(Mandatory)][AllowEmptyCollection()][string[]]$OptionId
    )
    $result = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::Ordinal)
    foreach ($id in (Get-NeoIPCDistinctValue -Value $OptionId)) {
        $result[$id] = [pscustomobject]@{
            OptionSets   = [System.Collections.Generic.List[string]]::new()
            OptionGroups = [System.Collections.Generic.List[string]]::new()
            RuleActions  = [System.Collections.Generic.List[string]]::new()
        }
    }
    if ($result.Count -eq 0) { return $result }
    $label = { param([System.Collections.IDictionary]$Object) if ($Object['code']) { [string]$Object['code'] } else { [string]$Object['id'] } }
    foreach ($set in (Get-NeoIPCMetadataLiveList -Endpoint $Endpoint -Type 'optionSets' -Field 'id', 'code', 'options[id]')) {
        foreach ($option in @($set['options'])) {
            if ($option -is [System.Collections.IDictionary] -and $result.ContainsKey([string]$option['id'])) { $result[[string]$option['id']].OptionSets.Add((& $label $set)) }
        }
    }
    foreach ($group in (Get-NeoIPCMetadataLiveList -Endpoint $Endpoint -Type 'optionGroups' -Field 'id', 'code', 'options[id]')) {
        foreach ($option in @($group['options'])) {
            if ($option -is [System.Collections.IDictionary] -and $result.ContainsKey([string]$option['id'])) { $result[[string]$option['id']].OptionGroups.Add((& $label $group)) }
        }
    }
    foreach ($action in (Get-NeoIPCMetadataLiveList -Endpoint $Endpoint -Type 'programRuleActions' -Field 'id', 'option[id]', 'programRule[id,name]')) {
        $option = $action['option']
        if ($option -isnot [System.Collections.IDictionary] -or -not $result.ContainsKey([string]$option['id'])) { continue }
        $rule = $action['programRule']
        $ruleName = if ($rule -is [System.Collections.IDictionary]) { [string]$rule['name'] } else { '' }
        $result[[string]$option['id']].RuleActions.Add("$($action['id'])$(if ($ruleName) { " of the rule '$ruleName'" })")
    }
    $result
}
