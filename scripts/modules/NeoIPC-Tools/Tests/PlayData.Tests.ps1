#Requires -Version 7.6

<#
.SYNOPSIS
    Pester tests for the play demo-data pipeline.

.DESCRIPTION
    Covers Private/PlayData.ps1 and Public/PlayData.ps1. Self-contained: the pure assembler, serializer
    and directory reader are exercised with hand-built code maps and temporary CSVs, so the suite needs no
    DHIS2 instance.

    The live import and the code-map fetch are driven offline too, each at its own boundary: the mocked-POST cases
    through Pester mocks of the HTTP helpers; the cannot-ask and -WhatIf runspaces over a mocked HTTP boundary installed in
    the runspace's own module scope, where a Pester mock does not reach, so the real code-map fetch and the real CSV writes
    run. The pure assembler, serializer and directory reader use a hand-built code map in place of the fetch. No DHIS2
    instance is reached. A default Pester mock of the transport — the GET and POST helpers and the raw Invoke-WebRequest
    and Invoke-RestMethod — throws naming the request, so a test that arranges no HTTP mock of its own fails at that
    boundary rather than reaching the network.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/PlayData.Tests.ps1
#>

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '..') -Force

InModuleScope 'NeoIPC-Tools' {

    BeforeAll {
        # Set-TestFileContent — writes fixtures with LF endings on every platform. Dot-sourced here
        # because neither script scope nor the top of InModuleScope is visible during Pester's run
        # phase (see the header of TestFileHelpers.ps1).
        . (Join-Path $PSScriptRoot '..' '..' 'TestFileHelpers.ps1')

        # A faked HTTP boundary for every test here, at two layers. The two DHIS2 transport helpers throw naming the
        # request when a call matches no test's own Mock, so a regression reaching an unexpected path fails here rather
        # than reaching the network; this also catches a test that arranges no HTTP Mock of its own (the payload-file
        # guards), where the real helper would otherwise run. Below them the raw cmdlets throw too, the module's belt-and-
        # braces, in case a path reaches the transport directly rather than through the helpers. Pester serves each test's
        # own Mock for the paths it filters and falls back to these defaults for any other.
        Mock Invoke-NeoIPCDhis2Get { throw "PlayData test reached an unarranged HTTP GET for '$Path'." }
        Mock Invoke-NeoIPCDhis2Post { throw "PlayData test reached an unarranged HTTP POST for '$Path'." }
        Mock Invoke-WebRequest { throw 'PlayData test reached the network through Invoke-WebRequest.' }
        Mock Invoke-RestMethod { throw 'PlayData test reached the network through Invoke-RestMethod.' }

        # A hand-built code map — the offline stand-in for Get-NeoIPCPlayDataCodeMap's fetch. Map values are
        # opaque UIDs the converters copy through; only the play-data row ids must be real 11-char UIDs.
        $script:Map = @{
            ProgramId         = 'progAAAAAA1'
            TrackedEntityType = 'tetAAAAAAA1'
            TeaCodeToId       = @{ NEOIPC_PATIENT_ID = 'teaPIDAAAA1'; NEOIPC_TEA_SEX = 'teaSEXAAAA1' }
            TeaIdToCode       = @{ teaPIDAAAA1 = 'NEOIPC_PATIENT_ID'; teaSEXAAAA1 = 'NEOIPC_TEA_SEX' }
            DeCodeToId        = @{ NEOIPC_ADMISSION_TYPE = 'deADMTYPAA1'; NEOIPC_ADMISSION_DOL = 'deADMDOLAA1'; NEOIPC_SURVEILLANCE_END_REASON = 'deENDRSNAA1' }
            DeIdToCode        = @{ deADMTYPAA1 = 'NEOIPC_ADMISSION_TYPE'; deADMDOLAA1 = 'NEOIPC_ADMISSION_DOL'; deENDRSNAA1 = 'NEOIPC_SURVEILLANCE_END_REASON' }
            StageKeyToId      = @{ adm = 'stgADMAAAA1'; end = 'stgENDAAAA1'; bsi = 'stgBSIAAAA1' }
            StageIdToKey      = @{ stgADMAAAA1 = 'adm'; stgENDAAAA1 = 'end'; stgBSIAAAA1 = 'bsi' }
            OrgUnitCodeToId   = @{ AT_TEST_TEST = 'ouATAAAAAA1'; DE_TEST_TEST = 'ouDEAAAAAA1' }
            OrgUnitIdToCode   = @{ ouATAAAAAA1 = 'AT_TEST_TEST'; ouDEAAAAAA1 = 'DE_TEST_TEST' }
        }

        # The Tracker Capture fixture shape: one tracked entity, a COMPLETED enrollment (Admission ->
        # Surveillance-End) plus a later ACTIVE enrollment with only a COMPLETED Admission event.
        function New-FixtureRows {
            @{
                TrackedEntities = @(
                    [ordered]@{ id = 'trkFixAAAA1'; orgUnit = 'AT_TEST_TEST'; Attributes = [ordered]@{ NEOIPC_PATIENT_ID = 'E2E-TC-FIXTURE'; NEOIPC_TEA_SEX = 'm' } }
                )
                Enrollments     = @(
                    [ordered]@{ id = 'enrCmpAAAA1'; trackedEntity = 'trkFixAAAA1'; orgUnit = 'AT_TEST_TEST'; enrolledAt = '2025-01-01'; occurredAt = '2025-01-01'; status = 'COMPLETED'; completedAt = '2025-02-01' }
                    [ordered]@{ id = 'enrActAAAA1'; trackedEntity = 'trkFixAAAA1'; orgUnit = 'AT_TEST_TEST'; enrolledAt = '2025-03-01'; occurredAt = '2025-03-01'; status = 'ACTIVE'; completedAt = '' }
                )
                Events          = @(
                    [ordered]@{ id = 'evtAdmCAAA1'; enrollment = 'enrCmpAAAA1'; programStage = 'adm'; orgUnit = 'AT_TEST_TEST'; occurredAt = '2025-01-01'; status = 'COMPLETED'; completedAt = '2025-01-01' }
                    [ordered]@{ id = 'evtEndCAAA1'; enrollment = 'enrCmpAAAA1'; programStage = 'end'; orgUnit = 'AT_TEST_TEST'; occurredAt = '2025-02-01'; status = 'COMPLETED'; completedAt = '2025-02-01' }
                    [ordered]@{ id = 'evtAdmAAAA1'; enrollment = 'enrActAAAA1'; programStage = 'adm'; orgUnit = 'AT_TEST_TEST'; occurredAt = '2025-03-01'; status = 'COMPLETED'; completedAt = '2025-03-01' }
                )
                EventDataValues = @(
                    [ordered]@{ event = 'evtAdmCAAA1'; dataElement = 'NEOIPC_ADMISSION_TYPE'; value = '1' }
                    [ordered]@{ event = 'evtAdmCAAA1'; dataElement = 'NEOIPC_ADMISSION_DOL'; value = '1' }
                    [ordered]@{ event = 'evtEndCAAA1'; dataElement = 'NEOIPC_SURVEILLANCE_END_REASON'; value = '1' }
                    [ordered]@{ event = 'evtAdmAAAA1'; dataElement = 'NEOIPC_ADMISSION_TYPE'; value = '1' }
                    [ordered]@{ event = 'evtAdmAAAA1'; dataElement = 'NEOIPC_ADMISSION_DOL'; value = '1' }
                )
            }
        }
    }

    Describe 'ConvertTo-NeoIPCPlayDataPayload' {
        It 'assembles one tracked entity with resolved TE-type and org-unit UIDs' {
            $p = ConvertTo-NeoIPCPlayDataPayload -Rows (New-FixtureRows) -Maps $script:Map
            @($p.trackedEntities).Count | Should -Be 1
            $te = $p.trackedEntities[0]
            $te.trackedEntity | Should -Be 'trkFixAAAA1'
            $te.trackedEntityType | Should -Be 'tetAAAAAAA1'
            $te.orgUnit | Should -Be 'ouATAAAAAA1'
        }
        It 'resolves attribute codes to UIDs' {
            $te = (ConvertTo-NeoIPCPlayDataPayload -Rows (New-FixtureRows) -Maps $script:Map).trackedEntities[0]
            @($te.attributes).Count | Should -Be 2
            ($te.attributes | Where-Object { $_.attribute -eq 'teaPIDAAAA1' }).value | Should -Be 'E2E-TC-FIXTURE'
        }
        It 'nests both enrollments, emitting completedAt only for the COMPLETED one' {
            $te = (ConvertTo-NeoIPCPlayDataPayload -Rows (New-FixtureRows) -Maps $script:Map).trackedEntities[0]
            @($te.enrollments).Count | Should -Be 2
            $completed = $te.enrollments | Where-Object { $_.status -eq 'COMPLETED' }
            $active = $te.enrollments | Where-Object { $_.status -eq 'ACTIVE' }
            $completed.Contains('completedAt') | Should -BeTrue
            $completed['completedAt'] | Should -Be '2025-02-01'
            $active.Contains('completedAt') | Should -BeFalse
        }
        It 'nests the events and their resolved data values under each enrollment' {
            $te = (ConvertTo-NeoIPCPlayDataPayload -Rows (New-FixtureRows) -Maps $script:Map).trackedEntities[0]
            $completed = $te.enrollments | Where-Object { $_.status -eq 'COMPLETED' }
            $active = $te.enrollments | Where-Object { $_.status -eq 'ACTIVE' }
            @($completed.events).Count | Should -Be 2
            @($active.events).Count | Should -Be 1
            $adm = $active.events[0]
            $adm.programStage | Should -Be 'stgADMAAAA1'
            @($adm.dataValues).Count | Should -Be 2
            ($adm.dataValues | Where-Object { $_.dataElement -eq 'deADMTYPAA1' }).value | Should -Be '1'
        }
        It 'filters to the requested department' {
            $p = ConvertTo-NeoIPCPlayDataPayload -Rows (New-FixtureRows) -Maps $script:Map -OrgUnitCode 'DE_TEST_TEST'
            @($p.trackedEntities).Count | Should -Be 0
        }
        It 'fails loud on an org-unit code the map does not resolve, and points to the account''s data-capture org units' {
            $rows = New-FixtureRows
            $rows.TrackedEntities[0]['orgUnit'] = 'XX_TEST_TEST'
            { ConvertTo-NeoIPCPlayDataPayload -Rows $rows -Maps $script:Map } | Should -Throw "*'XX_TEST_TEST'*did not resolve*the account's data-capture org units*"
        }
        It 'fails loud on a data-element code the map does not resolve' {
            $rows = New-FixtureRows
            $rows.EventDataValues[0]['dataElement'] = 'NEOIPC_NOT_A_REAL_DE'
            { ConvertTo-NeoIPCPlayDataPayload -Rows $rows -Maps $script:Map } | Should -Throw '*did not resolve*'
        }
    }

    Describe 'Read-NeoIPCPlayDataDirectory' {
        BeforeEach {
            $script:Dir = Join-Path $TestDrive ([System.Guid]::NewGuid().ToString('N'))
            foreach ($tier in 'bulk', 'curated') { New-Item -ItemType Directory -Path (Join-Path $script:Dir $tier) -Force | Out-Null }
            # A minimal valid one-patient set in curated/; bulk/ stays header-only.
            Set-TestFileContent -LiteralPath (Join-Path $script:Dir 'curated/trackedEntities.csv') -Value "id,orgUnit,NEOIPC_PATIENT_ID,NEOIPC_TEA_SEX`ntrkFixAAAA1,AT_TEST_TEST,E2E-TC-FIXTURE,m"
            Set-TestFileContent -LiteralPath (Join-Path $script:Dir 'curated/enrollments.csv') -Value "id,trackedEntity,orgUnit,enrolledAt,occurredAt,status,completedAt`nenrActAAAA1,trkFixAAAA1,AT_TEST_TEST,2025-03-01,2025-03-01,ACTIVE,"
            Set-TestFileContent -LiteralPath (Join-Path $script:Dir 'curated/events.csv') -Value "id,enrollment,programStage,orgUnit,occurredAt,status,completedAt`nevtAdmAAAA1,enrActAAAA1,adm,AT_TEST_TEST,2025-03-01,COMPLETED,2025-03-01"
            Set-TestFileContent -LiteralPath (Join-Path $script:Dir 'curated/eventDataValues.csv') -Value "event,dataElement,value`nevtAdmAAAA1,NEOIPC_ADMISSION_TYPE,1"
            foreach ($f in 'trackedEntities', 'enrollments', 'events', 'eventDataValues') {
                Set-TestFileContent -LiteralPath (Join-Path $script:Dir "bulk/$f.csv") -Value (Get-Content -LiteralPath (Join-Path $script:Dir "curated/$f.csv") -TotalCount 1)
            }
        }
        It 'reads and merges the tiers, exposing the TEA columns as an Attributes map' {
            $rows = Read-NeoIPCPlayDataDirectory -Path $script:Dir
            $rows.TrackedEntities.Count | Should -Be 1
            $rows.Enrollments.Count | Should -Be 1
            $te = $rows.TrackedEntities[0]
            $te['Attributes']['NEOIPC_PATIENT_ID'] | Should -Be 'E2E-TC-FIXTURE'
            $te['Attributes'].Contains('id') | Should -BeFalse
        }
        It 'rejects an invalid tracked-entity UID' {
            Set-TestFileContent -LiteralPath (Join-Path $script:Dir 'curated/trackedEntities.csv') -Value "id,orgUnit,NEOIPC_PATIENT_ID`nnope,AT_TEST_TEST,E2E-TC-FIXTURE"
            { Read-NeoIPCPlayDataDirectory -Path $script:Dir } | Should -Throw '*invalid UID*'
        }
        It 'rejects a tracked entity with no NEOIPC_PATIENT_ID' {
            Set-TestFileContent -LiteralPath (Join-Path $script:Dir 'curated/trackedEntities.csv') -Value "id,orgUnit,NEOIPC_TEA_SEX`ntrkFixAAAA1,AT_TEST_TEST,m"
            { Read-NeoIPCPlayDataDirectory -Path $script:Dir } | Should -Throw '*no NEOIPC_PATIENT_ID*'
        }
        It 'rejects a dangling enrollment.trackedEntity reference' {
            Set-TestFileContent -LiteralPath (Join-Path $script:Dir 'curated/enrollments.csv') -Value "id,trackedEntity,orgUnit,enrolledAt,occurredAt,status,completedAt`nenrActAAAA1,trkOtherAA1,AT_TEST_TEST,2025-03-01,2025-03-01,ACTIVE,"
            { Read-NeoIPCPlayDataDirectory -Path $script:Dir } | Should -Throw '*unknown tracked entity*'
        }
        It 'rejects an invalid enrollment status' {
            Set-TestFileContent -LiteralPath (Join-Path $script:Dir 'curated/enrollments.csv') -Value "id,trackedEntity,orgUnit,enrolledAt,occurredAt,status,completedAt`nenrActAAAA1,trkFixAAAA1,AT_TEST_TEST,2025-03-01,2025-03-01,OPEN,"
            { Read-NeoIPCPlayDataDirectory -Path $script:Dir } | Should -Throw '*invalid status*'
        }
        It 'rejects an unknown programStage key' {
            Set-TestFileContent -LiteralPath (Join-Path $script:Dir 'curated/events.csv') -Value "id,enrollment,programStage,orgUnit,occurredAt,status,completedAt`nevtAdmAAAA1,enrActAAAA1,xyz,AT_TEST_TEST,2025-03-01,COMPLETED,2025-03-01"
            { Read-NeoIPCPlayDataDirectory -Path $script:Dir } | Should -Throw '*unknown programStage*'
        }
        It 'rejects a programStage key spelled in another case than the minted key' {
            # The minted keys are lowercase and the payload resolver matches them ordinally; the validator
            # must refuse a key that differs only in case here rather than accept it and let the resolver
            # miss it later as "did not resolve".
            Set-TestFileContent -LiteralPath (Join-Path $script:Dir 'curated/events.csv') -Value "id,enrollment,programStage,orgUnit,occurredAt,status,completedAt`nevtAdmAAAA1,enrActAAAA1,ADM,AT_TEST_TEST,2025-03-01,COMPLETED,2025-03-01"
            { Read-NeoIPCPlayDataDirectory -Path $script:Dir } | Should -Throw '*unknown programStage key*'
        }
        It 'rejects a dangling event.enrollment reference' {
            Set-TestFileContent -LiteralPath (Join-Path $script:Dir 'curated/events.csv') -Value "id,enrollment,programStage,orgUnit,occurredAt,status,completedAt`nevtAdmAAAA1,enrOtherAA1,adm,AT_TEST_TEST,2025-03-01,COMPLETED,2025-03-01"
            { Read-NeoIPCPlayDataDirectory -Path $script:Dir } | Should -Throw '*unknown enrollment*'
        }
        It 'rejects a dangling eventDataValue.event reference' {
            Set-TestFileContent -LiteralPath (Join-Path $script:Dir 'curated/eventDataValues.csv') -Value "event,dataElement,value`nevtNoSuchE1,NEOIPC_ADMISSION_TYPE,1"
            { Read-NeoIPCPlayDataDirectory -Path $script:Dir } | Should -Throw '*unknown event*'
        }
        It 'rejects a duplicate tracked-entity UID across tiers' {
            Set-TestFileContent -LiteralPath (Join-Path $script:Dir 'bulk/trackedEntities.csv') -Value "id,orgUnit,NEOIPC_PATIENT_ID`ntrkFixAAAA1,DE_TEST_TEST,DEMO-9999"
            { Read-NeoIPCPlayDataDirectory -Path $script:Dir } | Should -Throw '*Duplicate tracked-entity UID*'
        }
        It 'rejects a duplicate NEOIPC_PATIENT_ID within the same org unit' {
            Set-TestFileContent -LiteralPath (Join-Path $script:Dir 'bulk/trackedEntities.csv') -Value "id,orgUnit,NEOIPC_PATIENT_ID`ntrkDupAAAA1,AT_TEST_TEST,E2E-TC-FIXTURE"
            { Read-NeoIPCPlayDataDirectory -Path $script:Dir } | Should -Throw '*Duplicate NEOIPC_PATIENT_ID*'
        }
        It 'allows the same NEOIPC_PATIENT_ID in different org units (the attribute is unique per org unit)' {
            # DEMO-#### legitimately repeats across departments in the generated bulk tier.
            Set-TestFileContent -LiteralPath (Join-Path $script:Dir 'bulk/trackedEntities.csv') -Value "id,orgUnit,NEOIPC_PATIENT_ID`ntrkDupAAAA1,DE_TEST_TEST,E2E-TC-FIXTURE"
            (Read-NeoIPCPlayDataDirectory -Path $script:Dir).TrackedEntities.Count | Should -Be 2
        }
        It 'rejects an enrollment that sets completedAt on a non-COMPLETED status' {
            Set-TestFileContent -LiteralPath (Join-Path $script:Dir 'curated/enrollments.csv') -Value "id,trackedEntity,orgUnit,enrolledAt,occurredAt,status,completedAt`nenrActAAAA1,trkFixAAAA1,AT_TEST_TEST,2025-03-01,2025-03-01,ACTIVE,2025-04-01"
            { Read-NeoIPCPlayDataDirectory -Path $script:Dir } | Should -Throw '*completedAt*'
        }
        It 'allows a COMPLETED enrollment with a blank completedAt (the server fills it on completion)' {
            Set-TestFileContent -LiteralPath (Join-Path $script:Dir 'curated/enrollments.csv') -Value "id,trackedEntity,orgUnit,enrolledAt,occurredAt,status,completedAt`nenrActAAAA1,trkFixAAAA1,AT_TEST_TEST,2025-03-01,2025-03-01,COMPLETED,"
            (Read-NeoIPCPlayDataDirectory -Path $script:Dir).Enrollments.Count | Should -Be 1
        }
        It 'rejects an event that sets completedAt on a non-COMPLETED status' {
            Set-TestFileContent -LiteralPath (Join-Path $script:Dir 'curated/events.csv') -Value "id,enrollment,programStage,orgUnit,occurredAt,status,completedAt`nevtAdmAAAA1,enrActAAAA1,adm,AT_TEST_TEST,2025-03-01,ACTIVE,2025-03-02"
            { Read-NeoIPCPlayDataDirectory -Path $script:Dir } | Should -Throw '*completedAt*'
        }
    }

    Describe 'ConvertTo-NeoIPCPlayDataRow (bulk re-freeze serializer)' {
        BeforeAll {
            # Two departments, same generator patient id 'DEMO-0001' — the per-department natural key must keep
            # their minted tracked-entity UIDs distinct. The AT patient has a COMPLETED + an ACTIVE enrollment.
            $script:GenPayload = [pscustomobject]@{ trackedEntities = @(
                    [pscustomobject]@{ orgUnit = 'ouATAAAAAA1'; attributes = @([pscustomobject]@{ attribute = 'teaPIDAAAA1'; value = 'DEMO-0001' }); enrollments = @(
                            [pscustomobject]@{ orgUnit = 'ouATAAAAAA1'; enrolledAt = '2025-01-01'; occurredAt = '2025-01-01'; status = 'COMPLETED'; completedAt = '2025-02-01'; events = @(
                                    [pscustomobject]@{ programStage = 'stgADMAAAA1'; orgUnit = 'ouATAAAAAA1'; occurredAt = '2025-01-01'; status = 'COMPLETED'; completedAt = '2025-01-01'; dataValues = @([pscustomobject]@{ dataElement = 'deADMTYPAA1'; value = '1' }) }
                                ) }
                            [pscustomobject]@{ orgUnit = 'ouATAAAAAA1'; enrolledAt = '2025-03-01'; occurredAt = '2025-03-01'; status = 'ACTIVE'; events = @() }
                        ) }
                    [pscustomobject]@{ orgUnit = 'ouDEAAAAAA1'; attributes = @([pscustomobject]@{ attribute = 'teaPIDAAAA1'; value = 'DEMO-0001' }); enrollments = @() }
                ) }
        }
        It 'reverse-maps UIDs to codes and mints per-department-unique tracked-entity UIDs' {
            $rows = ConvertTo-NeoIPCPlayDataRow -Payload @($script:GenPayload) -Maps $script:Map
            $rows.TrackedEntities.Count | Should -Be 2
            @($rows.TrackedEntities | ForEach-Object { $_['NEOIPC_PATIENT_ID'] } | Select-Object -Unique) | Should -Be 'DEMO-0001'
            @($rows.TrackedEntities.orgUnit | Sort-Object) | Should -Be @('AT_TEST_TEST', 'DE_TEST_TEST')
            @($rows.TrackedEntities | ForEach-Object { $_['id'] } | Select-Object -Unique).Count | Should -Be 2
            foreach ($r in $rows.TrackedEntities) { Test-NeoIPCMetadataUid -Id $r['id'] | Should -BeTrue }
        }
        It 'is deterministic — a second run mints byte-identical ids' {
            $a = (ConvertTo-NeoIPCPlayDataRow -Payload @($script:GenPayload) -Maps $script:Map).TrackedEntities[0]['id']
            $b = (ConvertTo-NeoIPCPlayDataRow -Payload @($script:GenPayload) -Maps $script:Map).TrackedEntities[0]['id']
            $a | Should -Be $b
        }
        It 'writes completedAt for a completed enrollment and blank for an active one' {
            $rows = ConvertTo-NeoIPCPlayDataRow -Payload @($script:GenPayload) -Maps $script:Map
            $completed = $rows.Enrollments | Where-Object { $_['status'] -eq 'COMPLETED' }
            $active = $rows.Enrollments | Where-Object { $_['status'] -eq 'ACTIVE' }
            $completed['completedAt'] | Should -Be '2025-02-01'
            $active['completedAt'] | Should -Be ''
        }
        It 'reverse-maps the event stage and data-element to codes' {
            $rows = ConvertTo-NeoIPCPlayDataRow -Payload @($script:GenPayload) -Maps $script:Map
            $rows.Events[0]['programStage'] | Should -Be 'adm'
            $rows.EventDataValues[0]['dataElement'] | Should -Be 'NEOIPC_ADMISSION_TYPE'
        }
        It 'fails loud on an org-unit UID absent from the reverse map, and points to the account''s data-capture org units' {
            $bad = [pscustomobject]@{ trackedEntities = @([pscustomobject]@{ orgUnit = 'ouXXAAAAAA1'; attributes = @([pscustomobject]@{ attribute = 'teaPIDAAAA1'; value = 'DEMO-9' }); enrollments = @() }) }
            { ConvertTo-NeoIPCPlayDataRow -Payload @($bad) -Maps $script:Map } | Should -Throw "*'ouXXAAAAAA1'*did not reverse-resolve*the account's data-capture org units*"
        }
    }

    Describe 'Export-NeoIPCPlayDataCsv (offline, mocked HTTP)' {
        It 'keeps a tracked-entity-attribute column whose code is a case twin of a preferred code' {
            # The row map carries tracked-entity-attribute codes ordinally, so a code that is a case twin of a
            # preferred code is its own column: the preferred pick and the extras union must match it with the
            # same case sensitivity,
            # or the column and its values never reach trackedEntities.csv, without an error.
            Mock Invoke-NeoIPCDhis2Get -ParameterFilter { $Path -eq 'api/metadata' } {
                [pscustomobject]@{ programs = @([pscustomobject]@{
                        id = 'progAAAAAA1'; trackedEntityType = [pscustomobject]@{ id = 'tetAAAAAAA1' }
                        programTrackedEntityAttributes = @(
                            [pscustomobject]@{ trackedEntityAttribute = [pscustomobject]@{ id = 'teaPIDAAAA1'; code = 'NEOIPC_PATIENT_ID' } }
                            [pscustomobject]@{ trackedEntityAttribute = [pscustomobject]@{ id = 'teaSEXAAAA1'; code = 'NEOIPC_TEA_SEX' } }
                            [pscustomobject]@{ trackedEntityAttribute = [pscustomobject]@{ id = 'teaSexTwin01'; code = 'NeoIPC_TEA_SEX' } }
                        )
                        programStages = @() }) }
            }
            Mock Invoke-NeoIPCDhis2Get -ParameterFilter { $Path -eq 'api/me' } {
                [ordered]@{ organisationUnits = @([ordered]@{ id = 'ouHospP0001'; path = '/ouHospP0001' }) }
            }
            Mock Invoke-NeoIPCDhis2Get -ParameterFilter { $Path -eq 'api/organisationUnits' } {
                # Ordered dictionaries with paths under the capture root: the org-unit lookup now runs through
                # Get-NeoIPCHierarchyOrgUnit, which reads the response as dictionaries and keeps only units whose
                # path holds the capture.
                [ordered]@{ organisationUnits = @([ordered]@{ id = 'ouATAAAAAA1'; code = 'AT_TEST_TEST'; path = '/ouHospP0001/ouATAAAAAA1' }) }
            }
            $json = '{"trackedEntities":[{"orgUnit":"ouATAAAAAA1","attributes":[{"attribute":"teaPIDAAAA1","value":"T-1"},{"attribute":"teaSEXAAAA1","value":"m"},{"attribute":"teaSexTwin01","value":"f"}],"enrollments":[]}]}'
            $out = Join-Path $TestDrive 'teacsv'
            Export-NeoIPCPlayDataCsv -InputJson @($json) -OutputDirectory $out -Auth @{ } -Hostname 'example.invalid' -Confirm:$false
            $header = (Get-Content -LiteralPath (Join-Path $out 'trackedEntities.csv') -TotalCount 1)
            (@($header -split ',') | Where-Object { $_ -ceq 'NEOIPC_TEA_SEX' }).Count | Should -Be 1
            (@($header -split ',') | Where-Object { $_ -ceq 'NeoIPC_TEA_SEX' }).Count | Should -Be 1
        }
    }

    Describe 'Write-NeoIPCPlayDataCsv' {
        It 'writes a header + rows, quotes only cells that need it, blanks absent columns, LF endings' {
            $path = Join-Path $TestDrive 'w.csv'
            Write-NeoIPCPlayDataCsv -Path $path -Column @('a', 'b', 'c') -Row @(
                [ordered]@{ a = 'x'; b = 'has,comma' },
                [ordered]@{ a = 'y' }
            )
            $text = [System.IO.File]::ReadAllText($path)
            $text | Should -Be "a,b,c`nx,`"has,comma`",`ny,,`n"
        }
        It 'writes a header-only file for an empty row set' {
            $path = Join-Path $TestDrive 'empty.csv'
            Write-NeoIPCPlayDataCsv -Path $path -Column @('a', 'b') -Row @()
            [System.IO.File]::ReadAllText($path) | Should -Be "a,b`n"
        }
    }

    Describe 'Import-NeoIPCPlayData (offline, mocked POST)' {
        # The live POST is mocked, so this exercises the load-bearing pure logic offline: the per-org-unit
        # split (one POST per tracked-entity org unit — the E1064 within-payload-uniqueness workaround), the
        # cross-POST stats/report aggregation, the OK/WARNING/ERROR derivation, the transport-error fold, the
        # representative Raw, and leaving out the events DHIS2 holds as COMPLETED. -SkipRuleEngine:$false pins the
        # rule-engine gate off; the version read, which picks the tracker dialect, is mocked.
        BeforeEach {
            $script:PlayVersion = '2.41.10'
            $script:PlayEvents = @()
            Mock Invoke-NeoIPCDhis2Get -ParameterFilter { $Path -eq 'api/system/info' } { @{ version = $script:PlayVersion } }
            # The events read in the version's dialect: 2.40 lists them under `instances`, 2.41 and later under `events`.
            Mock Invoke-NeoIPCDhis2Get -ParameterFilter { $Path -eq 'api/tracker/events' } {
                $key = if ($script:PlayVersion -like '2.40.*') { 'instances' } else { 'events' }
                @{ $key = @($script:PlayEvents) }
            }
        }
        BeforeAll {
            # One tracked entity per listed org unit; the importer groups by orgUnit, so the codes drive the split.
            function New-PlayImportJson([string[]]$OrgUnit) {
                $i = 0
                $tes = @($OrgUnit | ForEach-Object { $i++; [ordered]@{ trackedEntity = ('trkImp{0:D5}' -f $i); orgUnit = $_; attributes = @(); enrollments = @() } })
                @{ trackedEntities = $tes } | ConvertTo-Json -Depth 100
            }
            # DHIS2 tracker import reports as the server returns them (WebMessage-wrapped in .response).
            function New-OkBody([int]$Created = 1) {
                [pscustomobject]@{ status = 'OK'; response = [pscustomobject]@{ status = 'OK'; stats = [pscustomobject]@{ created = $Created; updated = 0; deleted = 0; ignored = 0; total = $Created }; validationReport = [pscustomobject]@{ errorReports = @(); warningReports = @() } } }
            }
            function New-ErrorBody {
                [pscustomobject]@{ status = 'ERROR'; response = [pscustomobject]@{ status = 'ERROR'; stats = [pscustomobject]@{ created = 0; updated = 0; deleted = 0; ignored = 1; total = 1 }; validationReport = [pscustomobject]@{ errorReports = @([pscustomobject]@{ errorCode = 'E9999'; message = 'boom' }); warningReports = @() } } }
            }
            function New-WarningBody {
                [pscustomobject]@{ status = 'WARNING'; response = [pscustomobject]@{ status = 'WARNING'; stats = [pscustomobject]@{ created = 1; updated = 0; deleted = 0; ignored = 0; total = 1 }; validationReport = [pscustomobject]@{ errorReports = @(); warningReports = @([pscustomobject]@{ warningCode = 'W1000'; message = 'heads up' }) } } }
            }
        }
        It 'POSTs once per org unit and sums the stats across the groups' {
            Mock Invoke-NeoIPCDhis2Post { [pscustomobject]@{ StatusCode = 200; Body = (New-OkBody 1) } }
            $r = Import-NeoIPCPlayData -Json (New-PlayImportJson @('ouAAAAAAAA1', 'ouBBBBBBBB1', 'ouCCCCCCCC1')) -Auth @{} -Hostname 'dhis2.example.org' -SkipRuleEngine:$false -Confirm:$false
            Should -Invoke Invoke-NeoIPCDhis2Post -Times 3 -Exactly
            $r.OrgUnitGroups | Should -Be 3
            $r.Created | Should -Be 3
            $r.Status | Should -Be 'OK'
        }
        It 'reports ERROR and aggregates errorReports when any group fails' {
            Mock Invoke-NeoIPCDhis2Post -ParameterFilter { $Body -match 'ouZZZ' } { [pscustomobject]@{ StatusCode = 409; Body = (New-ErrorBody) } }
            Mock Invoke-NeoIPCDhis2Post -ParameterFilter { $Body -notmatch 'ouZZZ' } { [pscustomobject]@{ StatusCode = 200; Body = (New-OkBody 1) } }
            $r = Import-NeoIPCPlayData -Json (New-PlayImportJson @('ouAAAAAAAA1', 'ouZZZAAAAA1')) -Auth @{} -Hostname 'dhis2.example.org' -SkipRuleEngine:$false -Confirm:$false
            $r.Status | Should -Be 'ERROR'
            $r.ErrorReports.Count | Should -BeGreaterThan 0
            $r.HttpStatusCode | Should -Be 409
        }
        It 'sets Raw to an earlier failing group''s body, not a later success' {
            # Group-Object orders groups by orgUnit ascending, so the FAILING ouAAA group posts BEFORE the
            # ouZZZ success. Raw must be the ERROR body — proving the earlier failure survives the later
            # success. (The old "keep the last body" behaviour would wrongly yield the ouZZZ success here, so
            # this ordering — failure first — is what makes the assertion distinguish new code from old.)
            Mock Invoke-NeoIPCDhis2Post -ParameterFilter { $Body -match 'ouAAA' } { [pscustomobject]@{ StatusCode = 409; Body = (New-ErrorBody) } }
            Mock Invoke-NeoIPCDhis2Post -ParameterFilter { $Body -notmatch 'ouAAA' } { [pscustomobject]@{ StatusCode = 200; Body = (New-OkBody 1) } }
            $r = Import-NeoIPCPlayData -Json (New-PlayImportJson @('ouAAAAAAAA1', 'ouZZZAAAAA1')) -Auth @{} -Hostname 'dhis2.example.org' -SkipRuleEngine:$false -Confirm:$false
            $r.Raw.status | Should -Be 'ERROR'
        }
        It 'does not surface a later success in Raw when an earlier group failed with no body' {
            # A bare transport failure (HTTP 502, null body) posts first (ouAAA sorts first); a later group
            # succeeds with a body. Once a failure is seen, Raw must NOT fall back to that success — the
            # aggregate Status carries the failure, so Raw stays null rather than masking it with an OK body.
            Mock Invoke-NeoIPCDhis2Post -ParameterFilter { $Body -match 'ouAAA' } { [pscustomobject]@{ StatusCode = 502; Body = $null } }
            Mock Invoke-NeoIPCDhis2Post -ParameterFilter { $Body -notmatch 'ouAAA' } { [pscustomobject]@{ StatusCode = 200; Body = (New-OkBody 1) } }
            $r = Import-NeoIPCPlayData -Json (New-PlayImportJson @('ouAAAAAAAA1', 'ouZZZAAAAA1')) -Auth @{} -Hostname 'dhis2.example.org' -SkipRuleEngine:$false -Confirm:$false
            $r.Status | Should -Be 'ERROR'
            $r.Raw | Should -BeNullOrEmpty
        }
        It 'folds a non-2xx transport failure with no parseable report into ERROR' {
            Mock Invoke-NeoIPCDhis2Post { [pscustomobject]@{ StatusCode = 502; Body = $null } }
            $r = Import-NeoIPCPlayData -Json (New-PlayImportJson @('ouAAAAAAAA1')) -Auth @{} -Hostname 'dhis2.example.org' -SkipRuleEngine:$false -Confirm:$false
            $r.Status | Should -Be 'ERROR'
            $r.HttpStatusCode | Should -Be 502
            $r.ErrorMessage | Should -Match 'no parseable import report'
        }
        It 'reports WARNING (not ERROR) when a group warns and none error' {
            Mock Invoke-NeoIPCDhis2Post { [pscustomobject]@{ StatusCode = 200; Body = (New-WarningBody) } }
            $r = Import-NeoIPCPlayData -Json (New-PlayImportJson @('ouAAAAAAAA1')) -Auth @{} -Hostname 'dhis2.example.org' -SkipRuleEngine:$false -Confirm:$false
            $r.Status | Should -Be 'WARNING'
            $r.WarningReports.Count | Should -BeGreaterThan 0
        }
        It 'validates only (importMode=VALIDATE) under -DryRun' {
            Mock Invoke-NeoIPCDhis2Post { [pscustomobject]@{ StatusCode = 200; Body = (New-OkBody 0) } }
            $null = Import-NeoIPCPlayData -Json (New-PlayImportJson @('ouAAAAAAAA1')) -Auth @{} -Hostname 'dhis2.example.org' -SkipRuleEngine:$false -DryRun
            Should -Invoke Invoke-NeoIPCDhis2Post -Times 1 -Exactly -ParameterFilter { $QueryParameters.importMode -eq 'VALIDATE' }
        }

        Context 'events DHIS2 already holds as COMPLETED' {
            BeforeAll {
                # One tracked entity in ouAAA whose enrollment carries two events; the first is COMPLETED live.
                function New-EventPayload {
                    $te = [ordered]@{ trackedEntity = 'trkImp00001'; orgUnit = 'ouAAAAAAAA1'; attributes = @()
                        enrollments = @([ordered]@{ enrollment = 'enrImp00001'; program = 'progImp0001'; orgUnit = 'ouAAAAAAAA1'
                                events = @([ordered]@{ event = 'evtDone0001'; status = 'COMPLETED' }, [ordered]@{ event = 'evtOpen0002'; status = 'ACTIVE' }) }) }
                    @{ trackedEntities = @($te) } | ConvertTo-Json -Depth 100
                }
            }
            It 'leaves a completed event out of the payload and counts it, in the <Version> dialect, under <Strategy>' -ForEach @(
                # NEOIPC-COMPAT(dhis2-2.40-tracker-dialect): see Private/TrackerDialect.ps1.
                @{ Version = '2.40.12'; ModeParameter = 'ouMode'; PagingParameter = 'skipPaging'; Strategy = 'CREATE_AND_UPDATE' }
                @{ Version = '2.43.1'; ModeParameter = 'orgUnitMode'; PagingParameter = $null; Strategy = 'CREATE_AND_UPDATE' }
                @{ Version = '2.43.1'; ModeParameter = 'orgUnitMode'; PagingParameter = $null; Strategy = 'UPDATE' }
            ) {
                $script:PlayVersion = $Version
                # The completed event is reported in another department than its tracked entity: the read is not
                # limited to the payload's org units.
                $script:PlayEvents = @(@{ event = 'evtDone0001'; status = 'COMPLETED'; orgUnit = 'ouOTHERDEP1' }, @{ event = 'evtOpen0002'; status = 'ACTIVE' })
                Mock Invoke-NeoIPCDhis2Post { [pscustomobject]@{ StatusCode = 200; Body = (New-OkBody 1) } }
                $r = Import-NeoIPCPlayData -Json (New-EventPayload) -Auth @{} -Hostname 'dhis2.example.org' -ImportStrategy $Strategy -SkipRuleEngine:$false -Confirm:$false
                $r.SkippedCompletedEvents | Should -Be 1
                Should -Invoke Invoke-NeoIPCDhis2Post -Times 1 -Exactly -ParameterFilter { $Body -notmatch 'evtDone0001' -and $Body -match 'evtOpen0002' }
                Should -Invoke Invoke-NeoIPCDhis2Get -Times 1 -Exactly -ParameterFilter {
                    $Path -eq 'api/tracker/events' -and $QueryParameters['program'] -eq 'progImp0001' -and $QueryParameters[$ModeParameter] -eq 'ACCESSIBLE' -and
                    $(if ($PagingParameter) { $QueryParameters[$PagingParameter] -eq 'true' } else { $true })
                }
            }
            It 'sends every event under <Strategy>, the completed one included, without reading the live events' -ForEach @(
                @{ Strategy = 'DELETE' }
                @{ Strategy = 'CREATE' }
            ) {
                $script:PlayVersion = '2.43.1'
                $script:PlayEvents = @(@{ event = 'evtDone0001'; status = 'COMPLETED' }, @{ event = 'evtOpen0002'; status = 'ACTIVE' })
                Mock Invoke-NeoIPCDhis2Post { [pscustomobject]@{ StatusCode = 200; Body = (New-OkBody 1) } }
                $r = Import-NeoIPCPlayData -Json (New-EventPayload) -Auth @{} -Hostname 'dhis2.example.org' -ImportStrategy $Strategy -SkipRuleEngine:$false -Confirm:$false
                $r.SkippedCompletedEvents | Should -Be 0
                Should -Invoke Invoke-NeoIPCDhis2Post -Times 1 -Exactly -ParameterFilter { $Body -match 'evtDone0001' -and $Body -match 'evtOpen0002' -and $QueryParameters['importStrategy'] -eq $Strategy }
                Should -Invoke Invoke-NeoIPCDhis2Get -Times 0 -Exactly -ParameterFilter { $Path -eq 'api/tracker/events' }
            }
            It 'fails rather than import when the events read returns no list under the expected key' {
                $script:PlayVersion = '2.43.1'
                Mock Invoke-NeoIPCDhis2Get -ParameterFilter { $Path -eq 'api/tracker/events' } { @{ instances = @() } }
                Mock Invoke-NeoIPCDhis2Post { [pscustomobject]@{ StatusCode = 200; Body = (New-OkBody 1) } }
                { Import-NeoIPCPlayData -Json (New-EventPayload) -Auth @{} -Hostname 'dhis2.example.org' -SkipRuleEngine:$false -Confirm:$false } |
                    Should -Throw "*did not return a 'events' list*"
                Should -Invoke Invoke-NeoIPCDhis2Post -Times 0 -Exactly
            }
        }
    }

    Describe 'Import-NeoIPCPlayData when PowerShell cannot ask' {
        BeforeAll {
            # A runspace of the scripted host, whose UI fails a question that has no answer left, as a PowerShell started
            # with -NonInteractive fails it. Pester's mocks reach no other runspace, so the HTTP boundary is faked by hand
            # in the module's scope; a real commit made without -Confirm:$false asks, and the failed question must not
            # reach the tracker POST.
            . (Join-Path $PSScriptRoot 'ScriptedHost.ps1')
            $script:PDHost = [NeoIPCTests.ScriptedHost]::new()
            $script:PDRunspace = [runspacefactory]::CreateRunspace($script:PDHost)
            $script:PDRunspace.Open()
            $setup = [powershell]::Create()
            try {
                $setup.Runspace = $script:PDRunspace
                $manifest = Join-Path (Get-Module NeoIPC-Tools).ModuleBase 'NeoIPC-Tools.psd1'
                [void]$setup.AddScript(@"
Import-Module '$($manifest.Replace("'", "''"))' -Force
function global:Invoke-RestMethod { throw 'A test reached the network.' }
function global:Invoke-WebRequest { throw 'A test reached the network.' }
`$global:PlayPosts = [System.Collections.Generic.List[string]]::new()
& (Get-Module NeoIPC-Tools) {
    function script:Invoke-NeoIPCDhis2Get {
        [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Low')]
        param([Parameter(Mandatory)]`$Auth, [Parameter(Mandatory)]`$Path, [string]`$Scheme, [string]`$Hostname, [Nullable[int]]`$Port, [string[]]`$Fields, [string[]]`$Filter, [hashtable]`$QueryParameters, [switch]`$AsHashtable, [Nullable[int]]`$PageSize)
        if (`$Path -eq 'api/system/info') { return @{ version = '2.41.10' } }
        if (`$Path -eq 'api/tracker/events') { return @{ events = @() } }
        throw "PlayData import runspace test reached an unarranged HTTP GET for '`$Path'."
    }
    function script:Invoke-NeoIPCDhis2Post {
        [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
        param(`$Auth, [string]`$Scheme, [string]`$Hostname, [Nullable[int]]`$Port, `$Path, `$Body, `$QueryParameters)
        `$global:PlayPosts.Add(`$Path)
        [pscustomobject]@{ StatusCode = 200; Body = [pscustomobject]@{ status = 'OK'; response = [pscustomobject]@{ status = 'OK'; stats = [pscustomobject]@{ created = 1; updated = 0; deleted = 0; ignored = 0; total = 1 }; validationReport = [pscustomobject]@{ errorReports = @(); warningReports = @() } } } }
    }
}
"@)
                [void]$setup.Invoke()
                if ($setup.Streams.Error.Count -gt 0) { throw "Preparing the scripted runspace failed: $($setup.Streams.Error[0])" }
            }
            finally { $setup.Dispose() }

            # Runs the import in the scripted runspace as a console runs a line with no try above it, sending the given
            # answers and common parameters, and returns its records, the errors (written or thrown out), the prompts,
            # and the tracker POSTs sent. -Path selects the missing-file case; -Payload otherwise carries the package.
            $script:pdImport = {
                param([string[]]$Answers = @(), [hashtable]$Extra = @{}, [string]$Path = '',
                      [string]$Payload = '{"trackedEntities":[{"orgUnit":"ouAAAAAAAA1","enrollments":[]}]}')
                $ui = $script:PDHost.ScriptedUI
                $ui.Answers.Clear(); $ui.Prompts.Clear(); $ui.Inputs.Clear()
                foreach ($a in $Answers) { $ui.Answers.Enqueue($a) }
                $sp = $script:PDRunspace.SessionStateProxy
                $sp.GetVariable('PlayPosts').Clear()
                $sp.SetVariable('PdPayload', $Payload); $sp.SetVariable('PdPath', $Path); $sp.SetVariable('PdExtra', $Extra)
                $ps = [powershell]::Create()
                try {
                    $ps.Runspace = $script:PDRunspace
                    [void]$ps.AddScript(@'
$params = @{ Auth = @{ AuthType = 'Token'; Token = 'd2pat_TESTtoken' }; Hostname = 'dhis2.example.org'; SkipRuleEngine = $false }
if ($PdPath) { $params.Path = $PdPath } else { $params.Json = $PdPayload }
foreach ($k in $PdExtra.Keys) { $params[$k] = $PdExtra[$k] }
Import-NeoIPCPlayData @params
'@)
                    $thrown = $null
                    $output = try { @($ps.Invoke()) } catch { $thrown = $_; @() }
                    $errorRecords = @($ps.Streams.Error)
                    if ($thrown) { $errorRecords += $thrown }
                    [pscustomobject]@{
                        Records = @($output)
                        Errors  = @($errorRecords | ForEach-Object { $_.Exception.Message } | Select-Object -Unique)
                        Ids     = @($errorRecords | ForEach-Object { $_.FullyQualifiedErrorId } | Where-Object { $_ } | Select-Object -Unique)
                        Prompts = @($ui.Prompts)
                        Posts   = @($script:PDRunspace.SessionStateProxy.GetVariable('PlayPosts'))
                    }
                }
                finally { $ps.Dispose() }
            }
        }
        AfterAll { if ($script:PDRunspace) { $script:PDRunspace.Dispose() } }

        It 'posts nothing and ends at one clean error where nobody can answer the question' {
            $run = & $script:pdImport

            $run.Posts.Count | Should -Be 0
            $run.Records.Count | Should -Be 0
            # The question reached the host once, so the failure is the missing answer, not a prompt that was never raised.
            $run.Prompts.Count | Should -Be 1
            @($run.Ids | Where-Object { $_ -like 'NeoIPCConfirmationUnavailable*' }).Count | Should -Be 1
            @($run.Errors | Where-Object { $_ -like '*could not ask to confirm*give -Confirm:$false*' }).Count | Should -Be 1
            @($run.Errors | Where-Object { $_ -like '*Asked with no answer left*' }).Count | Should -Be 0
        }

        It 'posts nothing and ends at one clean error, although the caller passes -ErrorAction SilentlyContinue' {
            $run = & $script:pdImport -Extra @{ ErrorAction = 'SilentlyContinue' }

            $run.Posts.Count | Should -Be 0
            $run.Records.Count | Should -Be 0
            $run.Prompts.Count | Should -Be 1
            @($run.Ids | Where-Object { $_ -like 'NeoIPCConfirmationUnavailable*' }).Count | Should -Be 1
            @($run.Errors | Where-Object { $_ -like '*could not ask to confirm*give -Confirm:$false*' }).Count | Should -Be 1
        }

        It 'asks its one question and posts when the answer is Yes' {
            $run = & $script:pdImport -Answers 'Yes'

            $run.Posts | Should -Be @('api/tracker')
            $run.Records.Count | Should -Be 1
            $run.Prompts.Count | Should -Be 1
        }

        It 'ends at a missing package file with an error, although the caller passes -ErrorAction SilentlyContinue' {
            # The runspace runs the line with no try above it, so a plain throw under SilentlyContinue is dropped and the
            # import reads on into an empty OK result. A missing package file must end the call with its error first.
            $missing = Join-Path $TestDrive 'no-such-play-payload.json'
            $run = & $script:pdImport -Path $missing -Extra @{ Confirm = $false; ErrorAction = 'SilentlyContinue' }

            $run.Posts.Count | Should -Be 0
            $run.Records.Count | Should -Be 0
            @($run.Ids | Where-Object { $_ -like 'NeoIPCPlayDataPayloadNotFound*' }).Count | Should -Be 1
            @($run.Errors | Where-Object { $_ -like '*not found*' }).Count | Should -Be 1
        }

        It 'ends at an unreadable package file without posting, although the caller passes -ErrorAction SilentlyContinue' {
            # A path Test-Path accepts but ReadAllText cannot read — here a directory — must end the call before any POST,
            # not drop the read under SilentlyContinue and post an empty body.
            $dir = Join-Path $TestDrive 'a-directory-as-payload'
            New-Item -ItemType Directory -Path $dir -Force | Out-Null
            $run = & $script:pdImport -Path $dir -Extra @{ Confirm = $false; ErrorAction = 'SilentlyContinue' }

            $run.Posts.Count | Should -Be 0
            $run.Records.Count | Should -Be 0
            @($run.Ids | Where-Object { $_ -like 'NeoIPCPlayDataPayloadUnreadable*' }).Count | Should -Be 1
        }
    }

    Describe 'Export-NeoIPCPlayDataCsv when PowerShell cannot ask' {
        BeforeAll {
            # A runspace of the scripted host, whose UI fails a question that has no answer left. Pester's mocks reach no
            # other runspace, so the HTTP boundary the code-map fetch reads through is faked by hand in the module's scope,
            # while the real fetch and the CSV writes below run — the writes are real filesystem writes the caller observes
            # on disk. -Confirm forces the ask even at this command's Medium confirm impact, so a failed question must not
            # reach the writes.
            . (Join-Path $PSScriptRoot 'ScriptedHost.ps1')
            $script:PDHost2 = [NeoIPCTests.ScriptedHost]::new()
            $script:PDRunspace2 = [runspacefactory]::CreateRunspace($script:PDHost2)
            $script:PDRunspace2.Open()
            $setup = [powershell]::Create()
            try {
                $setup.Runspace = $script:PDRunspace2
                $manifest = Join-Path (Get-Module NeoIPC-Tools).ModuleBase 'NeoIPC-Tools.psd1'
                [void]$setup.AddScript(@"
Import-Module '$($manifest.Replace("'", "''"))' -Force
function global:Invoke-RestMethod { throw 'A test reached the network.' }
function global:Invoke-WebRequest {
    [CmdletBinding()]
    param(`$Uri, `$Method, [switch]`$SkipHttpErrorCheck, [hashtable]`$Headers, [int]`$ConnectionTimeoutSeconds, [int]`$OperationTimeoutSeconds)
    `$u = [string]`$Uri
    if (`$u -match 'api/metadata') {
        return [pscustomobject]@{ StatusCode = 200; Content = '{"programs":[{"id":"progAAAAAA1","trackedEntityType":{"id":"tetAAAAAAA1"},"programTrackedEntityAttributes":[{"trackedEntityAttribute":{"id":"teaPIDAAAA1","code":"NEOIPC_PATIENT_ID"}}],"programStages":[]}]}' }
    }
    if (`$u -match 'api/me') {
        return [pscustomobject]@{ StatusCode = 200; Content = '{"organisationUnits":[{"id":"ouHospP0001","path":"/ouHospP0001"}]}' }
    }
    if (`$u -match 'api/organisationUnits') {
        return [pscustomobject]@{ StatusCode = 200; Content = '{"organisationUnits":[{"id":"ouATAAAAAA1","code":"AT_TEST_TEST","path":"/ouHospP0001/ouATAAAAAA1"}]}' }
    }
    throw "A test reached the network: `$u"
}
"@)
                [void]$setup.Invoke()
                if ($setup.Streams.Error.Count -gt 0) { throw "Preparing the scripted runspace failed: $($setup.Streams.Error[0])" }
            }
            finally { $setup.Dispose() }

            $script:pdExport = {
                param([string[]]$Answers = @(), [hashtable]$Extra = @{}, [string]$OutDir)
                $ui = $script:PDHost2.ScriptedUI
                $ui.Answers.Clear(); $ui.Prompts.Clear(); $ui.Inputs.Clear(); $ui.HostLines.Clear()
                foreach ($a in $Answers) { $ui.Answers.Enqueue($a) }
                $sp = $script:PDRunspace2.SessionStateProxy
                $sp.SetVariable('PdOutDir', $OutDir); $sp.SetVariable('PdExtra', $Extra)
                $sp.SetVariable('PdPayload', '{"trackedEntities":[{"orgUnit":"ouATAAAAAA1","attributes":[{"attribute":"teaPIDAAAA1","value":"DEMO-0001"}],"enrollments":[]}]}')
                $ps = [powershell]::Create()
                try {
                    $ps.Runspace = $script:PDRunspace2
                    [void]$ps.AddScript(@'
$params = @{ Auth = @{ AuthType = 'Token'; Token = 'd2pat_TESTtoken' }; Hostname = 'dhis2.example.org'; OutputDirectory = $PdOutDir; InputJson = @($PdPayload) }
foreach ($k in $PdExtra.Keys) { $params[$k] = $PdExtra[$k] }
Export-NeoIPCPlayDataCsv @params
'@)
                    $thrown = $null
                    $null = try { @($ps.Invoke()) } catch { $thrown = $_ }
                    $errorRecords = @($ps.Streams.Error)
                    if ($thrown) { $errorRecords += $thrown }
                    [pscustomobject]@{
                        Errors  = @($errorRecords | ForEach-Object { $_.Exception.Message } | Select-Object -Unique)
                        Ids     = @($errorRecords | ForEach-Object { $_.FullyQualifiedErrorId } | Where-Object { $_ } | Select-Object -Unique)
                        Prompts = @($ui.Prompts)
                        HostLines = @($ui.HostLines)
                    }
                }
                finally { $ps.Dispose() }
            }
        }
        AfterAll { if ($script:PDRunspace2) { $script:PDRunspace2.Dispose() } }

        It 'fails at its own question where nobody can answer, although the metadata read succeeds' {
            $out = Join-Path $TestDrive 'pd-export-cannot-ask'
            New-Item -ItemType Directory -Path $out -Force | Out-Null
            $run = & $script:pdExport -OutDir $out -Extra @{ Confirm = $true }

            # The inner code-map read is suppressed from confirming, so it answers and the command reaches its own question;
            # that is where the cannot-ask failure lands, not the misleading "NEOIPC_CORE not found" a first prompt gives.
            @($run.Errors | Where-Object { $_ -like '*NEOIPC_CORE*' }).Count | Should -Be 0
            @($run.Ids | Where-Object { $_ -like 'NeoIPCConfirmationUnavailable*' }).Count | Should -Be 1
            $run.Prompts.Count | Should -Be 1
            @($run.Errors | Where-Object { $_ -like '*could not ask to confirm*give -Confirm:$false*' }).Count | Should -Be 1
            @($run.Errors | Where-Object { $_ -like '*Asked with no answer left*' }).Count | Should -Be 0
            # An existing directory, so a write would land files a revert could produce; the failed question must write none.
            # No file at all, so the check covers all four CSVs the command could write.
            @(Get-ChildItem -LiteralPath $out -File) | Should -BeNullOrEmpty
        }

        It 'fails at its own question, although the caller passes -ErrorAction SilentlyContinue' {
            $out = Join-Path $TestDrive 'pd-export-cannot-ask-silent'
            New-Item -ItemType Directory -Path $out -Force | Out-Null
            $run = & $script:pdExport -OutDir $out -Extra @{ Confirm = $true; ErrorAction = 'SilentlyContinue' }

            @($run.Errors | Where-Object { $_ -like '*NEOIPC_CORE*' }).Count | Should -Be 0
            @($run.Ids | Where-Object { $_ -like 'NeoIPCConfirmationUnavailable*' }).Count | Should -Be 1
            $run.Prompts.Count | Should -Be 1
            @($run.Errors | Where-Object { $_ -like '*could not ask to confirm*give -Confirm:$false*' }).Count | Should -Be 1
            @($run.Errors | Where-Object { $_ -like '*Asked with no answer left*' }).Count | Should -Be 0
            @(Get-ChildItem -LiteralPath $out -File) | Should -BeNullOrEmpty
        }

        It 'reports its own What if, naming the count, and writes nothing under -WhatIf' {
            $out = Join-Path $TestDrive 'pd-export-whatif'
            New-Item -ItemType Directory -Path $out -Force | Out-Null
            $run = & $script:pdExport -OutDir $out -Extra @{ WhatIf = $true }

            # -WhatIf:$false on the inner read lets the code-map fetch answer even under -WhatIf, so the command reaches its
            # own report instead of the misleading "not found"; the writes are its own ShouldProcess, which -WhatIf declines.
            @($run.Errors | Where-Object { $_ -like '*NEOIPC_CORE*' }).Count | Should -Be 0
            $run.Prompts.Count | Should -Be 0
            @($run.HostLines | Where-Object { $_ -like '*What if*Write play-data CSVs*1 tracked entities*' }).Count | Should -Be 1
            @(Get-ChildItem -LiteralPath $out -File) | Should -BeNullOrEmpty
        }

        It 'asks its one question and writes the CSVs when the answer is Yes' {
            # The inner code-map read and the output directory are both suppressed from confirming, so -Confirm asks exactly
            # one question — the command's own — before it writes.
            $out = Join-Path $TestDrive 'pd-export-yes'
            $run = & $script:pdExport -OutDir $out -Answers 'Yes' -Extra @{ Confirm = $true }

            Test-Path (Join-Path $out 'trackedEntities.csv') | Should -BeTrue
            Test-Path (Join-Path $out 'eventDataValues.csv') | Should -BeTrue
            $run.Prompts.Count | Should -Be 1
        }
    }

    Describe 'Export-NeoIPCPlayDataCsv payload file guards' {
        It 'ends at a missing generator payload without writing, although the caller passes -ErrorAction SilentlyContinue' {
            # A missing payload must end the call at one terminating error, not a plain throw a -ErrorAction SilentlyContinue
            # caller drops while CSVs are written from the payloads that did read. The guard runs before any fetch, so this
            # needs no HTTP.
            $out = Join-Path $TestDrive 'pd-payload-missing'
            $missing = Join-Path $TestDrive 'no-such-generator.json'
            $thrown = $null
            try {
                Export-NeoIPCPlayDataCsv -Auth @{ AuthType = 'Token'; Token = 'x' } -Hostname 'dhis2.example.org' -OutputDirectory $out -InputPath $missing -Confirm:$false -ErrorAction SilentlyContinue
            }
            catch { $thrown = $_ }
            $thrown | Should -Not -BeNullOrEmpty
            $thrown.FullyQualifiedErrorId | Should -BeLike 'NeoIPCGeneratorPayloadNotFound*'
            # The guard throws before the output directory is created, so the call leaves no output behind at all.
            Test-Path $out | Should -BeFalse
        }

        It 'ends at an unreadable generator payload without writing, although the caller passes -ErrorAction SilentlyContinue' {
            $out = Join-Path $TestDrive 'pd-payload-unreadable'
            $dir = Join-Path $TestDrive 'a-directory-as-payload'
            New-Item -ItemType Directory -Path $dir -Force | Out-Null
            $thrown = $null
            try {
                Export-NeoIPCPlayDataCsv -Auth @{ AuthType = 'Token'; Token = 'x' } -Hostname 'dhis2.example.org' -OutputDirectory $out -InputPath $dir -Confirm:$false -ErrorAction SilentlyContinue
            }
            catch { $thrown = $_ }
            $thrown | Should -Not -BeNullOrEmpty
            $thrown.FullyQualifiedErrorId | Should -BeLike 'NeoIPCGeneratorPayloadUnreadable*'
            Test-Path $out | Should -BeFalse
        }
    }

    Describe 'Get-NeoIPCPlayDataCodeMap org-unit lookups (fake instance, DHIS2 2.42)' {
        # The org-unit lookups go through the caller's data-capture hierarchy (Resolve-NeoIPCOrgUnit), where a code
        # holding ',' or ']' is looked up by like filter: `in` lists split on ',' in every release, which loses a ','
        # in the value, and DHIS2 2.42 and later receive an object list's filters joined with ',' and split them
        # again, ending a bracketed value at its first ']' (GetObjectListParams.splitFilters). The fake instance
        # below reads the filters as the fake of OrgUnitHierarchy.Tests.ps1 reads them, at 2.42.
        BeforeAll {
            $script:PDAuth = @{ AuthType = 'Token'; Token = 'not-a-real-token' }
            $script:PDCapture = 'OuHospP0001'
            $script:PDVersion = '2.42.7'
            $script:PDUnits = @(
                @{ id = 'OuRootP0001'; code = 'ROOT_P'; path = '/OuRootP0001' }
                @{ id = 'OuHospP0001'; code = 'HOSP_P'; path = '/OuRootP0001/OuHospP0001' }
                @{ id = 'OuDeptP0002'; code = 'DEPT,A2'; path = '/OuRootP0001/OuHospP0001/OuDeptP0002' }
                @{ id = 'OuDeptP0005'; code = 'DEPT]A5'; path = '/OuRootP0001/OuHospP0001/OuDeptP0005' }
                @{ id = 'OuHospQ0001'; code = 'HOSP_Q'; path = '/OuRootP0001/OuHospQ0001' }
                @{ id = 'OuDeptQ0001'; code = 'DEPT_B1'; path = '/OuRootP0001/OuHospQ0001/OuDeptQ0001' }
            )

            # What this fake instance needs of the filter reading OrgUnitHierarchy.Tests.ps1 describes in full:
            # the 2.42 split pattern, the like semantics, and the property/operator/value reading.
            function Split-PDFakeFilter([string[]]$Filter, [string]$Version) {
                $sent = @($Filter | Where-Object { $_ })
                $joined = $sent -join ','
                if ((ConvertTo-NeoIPCDhis2Version -Text $Version) -lt [version]'2.42.0' -or -not $joined.Contains(',')) { return $sent }
                @([regex]::Matches($joined, '(?<property>[a-zA-Z0-9.]+):(?<op>[!$a-zA-Z]{2,10})(?::(?<value>\[[^]]*]|[^,\n\r]+))?') | ForEach-Object { $_.Value })
            }
            function Get-PDFakeLikeText([string]$Value) { [regex]::Replace($Value.Replace('%', ''), '\\(.)', '$1') }
            function ConvertFrom-PDFakeFilter([string]$Filter, [string]$Version) {
                $parts = [System.Collections.Generic.List[string]]::new([string[]]$Filter.Split(':'))
                while ($parts.Count -gt 0 -and $parts[$parts.Count - 1] -eq '') { $parts.RemoveAt($parts.Count - 1) }
                if ($parts.Count -lt 3) { throw "The fake does not read the filter '$Filter', which DHIS2 reads without a value." }
                $value = if ((ConvertTo-NeoIPCDhis2Version -Text $Version) -ge [version]'2.42.0') { $parts.GetRange(2, $parts.Count - 2) -join ':' }
                else { $Filter.Substring($parts[0].Length + $parts[1].Length + 2) }
                $parts[0], $parts[1], $value
            }
            function Select-PDFakeUnit($Rows, [string]$Filter) {
                $property, $operator, $value = ConvertFrom-PDFakeFilter $Filter $script:PDVersion
                $list = if ($operator -eq 'in') {
                    if (-not ($value.StartsWith('[') -and $value.EndsWith(']'))) { throw "The fake does not read the filter '$Filter', whose value is no list." }
                    @($value.Substring(1, $value.Length - 2) -split ',')
                }
                @($Rows | Where-Object {
                        $row = $_
                        switch ("${property}:$operator") {
                            'path:like' { $row.path.Contains($value, [System.StringComparison]::Ordinal) }
                            'code:in' { @($list | Where-Object { [string]::Equals($_, $row.code, [System.StringComparison]::OrdinalIgnoreCase) }).Count -gt 0 }
                            'code:like' { ([string]$row.code).IndexOf((Get-PDFakeLikeText $value), [System.StringComparison]::OrdinalIgnoreCase) -ge 0 }
                            'id:in' { $list -ccontains $row.id }
                            default { throw "The fake does not read the filter '$Filter'." }
                        }
                    })
            }
        }
        BeforeEach {
            $script:PDRequests = [System.Collections.Generic.List[string]]::new()
            Mock Invoke-NeoIPCDhis2Get {
                $script:PDRequests.Add($Path)
                switch ($Path) {
                    'api/metadata' {
                        return [pscustomobject]@{ programs = @([pscustomobject]@{
                                id = 'progAAAAAA1'; trackedEntityType = [pscustomobject]@{ id = 'tetAAAAAAA1' }
                                programTrackedEntityAttributes = @(); programStages = @() }) }
                    }
                    'api/me' {
                        return [ordered]@{ organisationUnits = @($script:PDUnits | Where-Object { $_.id -ceq $script:PDCapture } | ForEach-Object { [ordered]@{ id = $_.id; path = $_.path } }) }
                    }
                    'api/organisationUnits' {
                        $rows = $script:PDUnits
                        foreach ($f in @(Split-PDFakeFilter $Filter $script:PDVersion)) { $rows = Select-PDFakeUnit $rows $f }
                        return [ordered]@{ organisationUnits = @($rows | ForEach-Object { [ordered]@{ id = $_.id; code = $_.code; path = $_.path } }) }
                    }
                }
                throw "Unexpected GET $Path"
            }
        }

        It 'finds codes holding a comma and a bracket within the caller''s hierarchy' {
            $map = Get-NeoIPCPlayDataCodeMap -Auth $script:PDAuth -Hostname 'given.example.org' -OrgUnitCode 'DEPT,A2', 'DEPT]A5'
            $map.OrgUnitCodeToId['DEPT,A2'] | Should -BeExactly 'OuDeptP0002'
            $map.OrgUnitCodeToId['DEPT]A5'] | Should -BeExactly 'OuDeptP0005'
            $map.OrgUnitIdToCode['OuDeptP0002'] | Should -BeExactly 'DEPT,A2' -Because 'the resolved unit enters both directions of the map'
        }
        It 'resolves no org unit outside the caller''s hierarchy, although its code exists on the instance' {
            # The lookup stays within the hierarchy, as every org-unit lookup in the module does; the converter
            # must fail loud on the code the map does not hold, not silently take a unit from elsewhere.
            $map = Get-NeoIPCPlayDataCodeMap -Auth $script:PDAuth -Hostname 'given.example.org' -OrgUnitCode 'DEPT_B1'
            $map.OrgUnitCodeToId.ContainsKey('DEPT_B1') | Should -BeFalse
            $map.OrgUnitIdToCode.ContainsKey('OuDeptQ0001') | Should -BeFalse
        }
        It 'resolves org units by UID within the caller''s hierarchy too' {
            $map = Get-NeoIPCPlayDataCodeMap -Auth $script:PDAuth -Hostname 'given.example.org' -OrgUnitId 'OuDeptP0002', 'OuDeptQ0001'
            $map.OrgUnitIdToCode['OuDeptP0002'] | Should -BeExactly 'DEPT,A2'
            $map.OrgUnitIdToCode.ContainsKey('OuDeptQ0001') | Should -BeFalse
        }
        It 'reads no org unit when the map is built without org units' {
            # No list asked for, no read: not even the capture-root read a hierarchy lookup starts from.
            # Counted rather than piped to Should -BeEmpty: an empty pipeline never binds an assertion.
            $null = Get-NeoIPCPlayDataCodeMap -Auth $script:PDAuth -Hostname 'given.example.org'
            @($script:PDRequests | Where-Object { $_ -cne 'api/metadata' }).Count | Should -Be 0
        }
    }
}
