#Requires -Version 7.6

<#
.SYNOPSIS
    Pester tests for the NeoIPC metadata pipeline.

.DESCRIPTION
    Covers Private/Metadata.ps1 and Private/MetadataTypeMaps.ps1 — row/object conversion, sharing
    profiles, package assembly, dependency closure, expression externalization and canonicalization, and
    the CSV file I/O contract.

    Self-contained: every fixture is synthetic, so the suite runs against a standalone Surveillance-Toolkit
    checkout with no deployed metadata snapshot present. The round-trip against the full production export
    is a workspace-level gate instead, and is intentionally not reproduced here.

    Internals are reached through InModuleScope so the private, non-exported helpers are in scope. The
    Import-Module at file top runs during Pester's discovery phase, which InModuleScope requires — a
    BeforeAll import would be too late.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/Metadata.Tests.ps1
#>

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '..') -Force

InModuleScope 'NeoIPC-Tools' {

    BeforeAll {
        # Set-TestFileContent — writes fixtures with LF endings on every platform, so a fixture means
        # the same thing on a Windows developer machine and on the Linux CI runner. Dot-sourced here
        # rather than defined at script scope or at the top of InModuleScope: neither of those is
        # visible during Pester's run phase (see the header of TestFileHelpers.ps1).
        . (Join-Path $PSScriptRoot '..' '..' 'TestFileHelpers.ps1')

        # New-LanguagePoText — render a per-language gettext catalogue for the PO reader to parse. It lives in
        # the tests, not the module, for two reasons. The module deliberately cannot write a metadata.<lang>.po
        # at all — Weblate owns those and is their only writer — so there is no production writer to borrow. And
        # a fixture built independently is what makes the reader's coverage real: rendering with the module's own
        # writer and reading it straight back would prove only that the two agree with each other, not that
        # either matches what Weblate produces. Shaped like Weblate's output rather than the module's template
        # writer: no source flags (Weblate strips priority:NNN when writing a language) and no wrapping.
        function New-LanguagePoText {
            param(
                [Parameter(Mandatory)][string]$Locale,
                # msgctxt -> @{ Msgid; Msgstr; Fuzzy }, Fuzzy being the needs-editing flag. Msgid is the object's English,
                # without which the injection takes the entry for the translation of another text.
                [Parameter(Mandatory)][hashtable]$Translation
            )
            $sb = [System.Text.StringBuilder]::new()
            # The empty-msgid record is the gettext HEADER, and only the header. Every real entry below carries an
            # English source as its msgid, which is what Weblate writes; a catalogue of empty msgids would be a
            # shape no parser ever meets.
            [void]$sb.Append("msgid `"`"`nmsgstr `"`"`n`"Language: $Locale\n`"`n" +
                "`"MIME-Version: 1.0\n`"`n`"Content-Type: text/plain; charset=UTF-8\n`"`n")
            foreach ($ctx in $Translation.Keys) {
                $v = $Translation[$ctx]
                if ($v -isnot [System.Collections.IDictionary] -or -not $v.Msgid) { throw "The entry '$ctx' names no English text (Msgid)." }
                if ($v.Fuzzy) { [void]$sb.Append("`n#, fuzzy`n") } else { [void]$sb.Append("`n") }
                [void]$sb.Append("msgctxt `"$ctx`"`nmsgid `"$($v.Msgid)`"`nmsgstr `"$($v.Msgstr)`"`n")
            }
            return $sb.ToString()
        }

        # Round-trip one object through row<->object and report semantic equality the way the comparator
        # sees it (normalized + canonical). Returns the row and rebuilt object too, for cell-level asserts.
        function Get-RowRoundTrip {
            param([string]$Type, $Object)
            $row  = ConvertTo-NeoIPCMetadataRow -Type $Type -Object $Object
            $back = ConvertFrom-NeoIPCMetadataRow -Type $Type -Row $row
            $o1 = ConvertFrom-NeoIPCMetadataJsonText -Json ($Object | ConvertTo-Json -Depth 40)
            $o2 = ConvertFrom-NeoIPCMetadataJsonText -Json ($back | ConvertTo-Json -Depth 40)
            $a = (ConvertTo-NeoIPCMetadataCanonical (Remove-NeoIPCMetadataNoise -Object $o1 -WarningAction SilentlyContinue)) | ConvertTo-Json -Compress -Depth 40
            $b = (ConvertTo-NeoIPCMetadataCanonical (Remove-NeoIPCMetadataNoise -Object $o2 -WarningAction SilentlyContinue)) | ConvertTo-Json -Compress -Depth 40
            @{ Equal = ($a -ceq $b); Row = $row; Back = $back; A = $a; B = $b }
        }

        # Seed the module-scoped sharing-profile registry the row converter consults, built the same way
        # Import-NeoIPCSharingProfile builds it (spec -> sharing object -> canonical-value index) but without
        # a YAML file, so the suite stays self-contained. Grants are keyed by group CODE (UG_TEST), resolved
        # to a UID through this fixture key map, exactly as the real userGroups roster does.
        $script:TestUgKeyMap = @{
            KeyToId = @{ UG_TEST = 'ugTestAAA01'; UG_TEST2 = 'ugTestBBB02' }
            IdToKey = @{ ugTestAAA01 = 'UG_TEST'; ugTestBBB02 = 'UG_TEST2' }
        }
        $script:NeoIPCSharingProfiles = @{ ByKey = [ordered]@{}; ByValue = @{} }
        foreach ($p in @(
                @{ Key = 'PUBLIC_RW'; Spec = @{ public = 'rw------' } },
                @{ Key = 'PUBLIC_R'; Spec = @{ public = 'r-------' } },
                @{ Key = 'PRIVATE'; Spec = @{ public = '--------' } },
                @{ Key = 'NEOIPC_READ'; Spec = @{ public = '--------'; userGroups = @{ UG_TEST = 'r-------' } } },
                @{ Key = 'DATA_EDIT'; Spec = @{ public = '--------'; userGroups = @{ UG_TEST = 'r-r-----'; UG_TEST2 = 'r-rw----' } } }
            )) {
            $sharing = ConvertTo-NeoIPCSharingFromProfileSpec -Spec $p.Spec -KeyToId $script:TestUgKeyMap.KeyToId
            $script:NeoIPCSharingProfiles.ByKey[$p.Key] = $sharing
            $script:NeoIPCSharingProfiles.ByValue[(Get-NeoIPCSharingCanonicalKey -Sharing $sharing)] = $p.Key
        }
    }

    Describe 'Cell coercion' {
        It 'serializes bool $false as "False" and parses it back without flipping' {
            (ConvertTo-NeoIPCMetadataCell -Class bool -Value $false) | Should -BeExactly 'False'
            (ConvertFrom-NeoIPCMetadataCell -Class bool -Cell 'False') | Should -BeFalse
        }
        It 'parses the string "false" to $false on emit (no [bool]-cast truthiness flip)' {
            # Regression: the emit fallback must use [bool]::Parse, not [bool]'false' (which is $true).
            (ConvertTo-NeoIPCMetadataCell -Class bool -Value 'false') | Should -BeExactly 'False'
        }
        It 'round-trips an int larger than Int32.MaxValue (Int64 path, no overflow)' {
            $big = 2147483648            # Int32.MaxValue + 1
            $cell = ConvertTo-NeoIPCMetadataCell -Class int -Value $big
            $cell | Should -BeExactly '2147483648'
            (ConvertFrom-NeoIPCMetadataCell -Class int -Cell $cell) | Should -Be $big
        }
        It 'rejects a fractional value for an int-class property instead of silently rounding' {
            { ConvertTo-NeoIPCMetadataCell -Class int -Value 1.5 } | Should -Throw '*Non-integer value*'
        }
        It 'parses ints with invariant culture (no thousands separators)' {
            (ConvertFrom-NeoIPCMetadataCell -Class int -Cell '1000') | Should -Be 1000
        }
        It 'ordinal-sorts an idArray cell (set semantics, deterministic)' {
            $v = @([ordered]@{ id = 'zzz' }, [ordered]@{ id = 'aaa' }, [ordered]@{ id = 'mmm' })
            (ConvertTo-NeoIPCMetadataCell -Class idArray -Value $v) | Should -BeExactly 'aaa mmm zzz'
        }
        It 'preserves array order for an idArrayOrdered cell (list semantics, order is data)' {
            $v = @([ordered]@{ id = 'zzz' }, [ordered]@{ id = 'aaa' }, [ordered]@{ id = 'mmm' })
            (ConvertTo-NeoIPCMetadataCell -Class idArrayOrdered -Value $v) | Should -BeExactly 'zzz aaa mmm'
        }
        It 'round-trips idArrayOrdered cell back to ref objects in the same order' {
            $back = ConvertFrom-NeoIPCMetadataCell -Class idArrayOrdered -Cell 'zzz aaa mmm'
            @($back | ForEach-Object { $_.id }) | Should -Be @('zzz', 'aaa', 'mmm')
        }
        It 'parses a single-element array cell to a 1-element array, not a scalar (else import rejects the object)' {
            foreach ($cls in 'idArray', 'idArrayOrdered', 'stringArray', 'intArray') {
                $cell = if ($cls -eq 'intArray') { '7' } else { 'onlyOneVal1' }
                $parsed = ConvertFrom-NeoIPCMetadataCell -Class $cls -Cell $cell
                $parsed -is [System.Collections.IEnumerable] -and $parsed -isnot [string] -and $parsed -isnot [System.Collections.IDictionary] | Should -BeTrue -Because "$cls must stay an array"
                @($parsed).Count | Should -Be 1
            }
        }
        It 'tokenizes whitespace-collapsed lists without spurious empties' {
            (Split-NeoIPCMetadataList "  a   b`tc  ") | Should -Be @('a', 'b', 'c')
            (Split-NeoIPCMetadataList '') | Should -Be @()
        }
    }

    Describe 'Row round-trip (representative types)' {
        It 'round-trips a dataElement, dropping noise and empty collections' {
            $de = [ordered]@{ id = 'dataElmnt01'; code = 'NEOIPC_X'; name = 'X'; shortName = 'x'; valueType = 'TEXT'; domainType = 'TRACKER'
                aggregationType = 'NONE'; zeroIsSignificant = $false; categoryCombo = [ordered]@{ id = 'catComboAAA' }
                legendSets = @(); aggregationLevels = @()
                created = '2020-01-01'; lastUpdated = '2021-01-01'; createdBy = [ordered]@{ id = 'userAAA1234' }; displayName = 'X disp'
                sharing = [ordered]@{ public = 'rw------'; owner = 'userAAA1234'; external = $false; users = [ordered]@{}; userGroups = [ordered]@{} }
                translations = @([ordered]@{ locale = 'de'; property = 'NAME'; value = 'X (de)' }) }
            $r = Get-RowRoundTrip 'dataElements' $de
            $r.Equal | Should -BeTrue -Because ($r.A + ' vs ' + $r.B)
            $r.Back.Contains('legendSets') | Should -BeFalse        # empty array dropped
            $r.Back.Contains('created') | Should -BeFalse           # audit noise not carried
            $r.Back['sharing']['public'] | Should -BeExactly 'rw------'
            $r.Back['sharing'].Contains('owner') | Should -BeFalse  # owner/external/empty grants dropped
        }
        It 'round-trips an optionSet and ordinal-sorts its option-ref cell (the package rebuilds the order from each option''s sortOrder)' {
            $os = [ordered]@{ id = 'optSetBBB12'; code = 'NEOIPC_OS'; name = 'OS'; valueType = 'TEXT'; version = 3
                options = @([ordered]@{ id = 'optZZZ99999' }, [ordered]@{ id = 'optAAA11111' }, [ordered]@{ id = 'optMMM55555' })
                created = '2020'; sharing = [ordered]@{ public = 'rw------' } }
            $r = Get-RowRoundTrip 'optionSets' $os
            $r.Equal | Should -BeTrue
            $r.Row['version'] | Should -BeExactly '3'
            $r.Row['options'] | Should -BeExactly 'optAAA11111 optMMM55555 optZZZ99999'
        }
        It 'uses the optionSet|code composite natural key for options' {
            $opt = [ordered]@{ id = 'optZZZ99999'; code = '1'; name = 'Yes'; sortOrder = 2; optionSet = [ordered]@{ id = 'optSetBBB12' } }
            (Get-NeoIPCMetadataNaturalKey -Type 'options' -Object $opt) | Should -BeExactly 'optSetBBB12|1'
        }
        It 'drops an empty pattern string on a trackedEntityAttribute' {
            $tea = [ordered]@{ id = 'teaAAA12345'; code = 'NEOIPC_TEA'; name = 'T'; valueType = 'TEXT'; aggregationType = 'NONE'
                confidential = $false; unique = $true; generated = $false; pattern = ''
                created = 'x'; sharing = [ordered]@{ public = 'rw------' } }
            $r = Get-RowRoundTrip 'trackedEntityAttributes' $tea
            $r.Equal | Should -BeTrue
            $r.Back.Contains('pattern') | Should -BeFalse
        }
        It 'round-trips a programStageSection: renderType flattened, dataElements order preserved' {
            $pss = [ordered]@{ id = 'psSecAAA123'; name = 'Sec1'; sortOrder = 1; programStage = [ordered]@{ id = 'psStageAA01' }
                dataElements = @([ordered]@{ id = 'deBBB22222' }, [ordered]@{ id = 'deAAA11111' }); programIndicators = @()
                renderType = [ordered]@{ DESKTOP = [ordered]@{ type = 'LISTING' }; MOBILE = [ordered]@{ type = 'SEQUENTIAL' } }
                created = 'x'; sharing = [ordered]@{ public = 'rw------' } }
            $r = Get-RowRoundTrip 'programStageSections' $pss
            $r.Equal | Should -BeTrue
            $r.Row['dataElements'] | Should -BeExactly 'deBBB22222 deAAA11111'   # NOT sorted
            $r.Row['renderType_DESKTOP'] | Should -BeExactly 'LISTING'
            $r.Back['renderType']['MOBILE']['type'] | Should -BeExactly 'SEQUENTIAL'
        }
        It 'round-trips a validationRule (leftSide/rightSide; nested translations dropped; nested bool no-flip)' {
            $vr = [ordered]@{ id = 'valRuleA001'; name = 'VR'; operator = 'greater_than'; periodType = 'Monthly'; importance = 'MEDIUM'; skipFormValidation = $false
                organisationUnitLevels = @(3, 1, 2)
                leftSide  = [ordered]@{ expression = '#{a.b}'; missingValueStrategy = 'NEVER_SKIP'; slidingWindow = $false; translations = @([ordered]@{ locale = 'de'; property = 'NAME'; value = 'x' }) }
                rightSide = [ordered]@{ expression = 'V{zero}'; missingValueStrategy = 'NEVER_SKIP'; slidingWindow = $false }
                created = 'x'; sharing = [ordered]@{ public = 'rw------' } }
            $r = Get-RowRoundTrip 'validationRules' $vr
            $r.Equal | Should -BeTrue
            $r.Row['leftSide_slidingWindow'] | Should -BeExactly 'False'
            $r.Back['leftSide']['slidingWindow'] | Should -BeFalse
            $r.Row['leftSide_expression'] | Should -BeExactly '#{a.b}'
        }
        It 'round-trips a trackedEntityType (style.icon nested, unwrapped)' {
            $tet = [ordered]@{ id = 'tetAAA12345'; name = 'Patient'; description = 'P'; featureType = 'NONE'; allowAuditLog = $false
                maxTeiCountToReturn = 0; minAttributesRequiredToSearch = 1
                style = [ordered]@{ icon = 'patient-icon' }; created = 'x'; sharing = [ordered]@{ public = 'rw------' } }
            $r = Get-RowRoundTrip 'trackedEntityTypes' $tet
            $r.Equal | Should -BeTrue
            $r.Back['style']['icon'] | Should -BeExactly 'patient-icon'
        }
        It 'carries program-rule expressions verbatim (multi-line / operators preserved)' {
            $pr = [ordered]@{ id = 'prAAAA12345'; name = 'NeoIPC rule'; condition = 'd2:hasValue(#{x}) && #{x} != 0'; priority = 5
                program = [ordered]@{ id = 'progAAA0001' }; programStage = [ordered]@{ id = 'psStageAA01' }
                programRuleActions = @([ordered]@{ id = 'praAAA11111' }, [ordered]@{ id = 'praAAA22222' }); created = 'x' }
            (Get-RowRoundTrip 'programRules' $pr).Equal | Should -BeTrue
            $pra = [ordered]@{ id = 'praAAA11111'; programRuleActionType = 'ASSIGN'; data = '#{x} + 1'; content = ''
                programRule = [ordered]@{ id = 'prAAAA12345' }; dataElement = [ordered]@{ id = 'deAAA11111' }; created = 'x' }
            (Get-RowRoundTrip 'programRuleActions' $pra).Equal | Should -BeTrue
        }
        It 'strips the displaySubjectTemplate/displayMessageTemplate i18n projections on a programNotificationTemplate' {
            $t = [ordered]@{ id = 'pntTmpl0001'; name = 'T'; subjectTemplate = 'Subj'; messageTemplate = 'Msg'
                notificationTrigger = 'COMPLETION'; notificationRecipient = 'USER_GROUP'
                displaySubjectTemplate = 'Subj (de)'; displayMessageTemplate = 'Msg (de)'   # server-derived mirrors, must not round-trip
                created = 'x'; sharing = [ordered]@{ public = 'rw------' } }
            $r = Get-RowRoundTrip 'programNotificationTemplates' $t
            $r.Equal | Should -BeTrue -Because ($r.A + ' vs ' + $r.B)
            $r.Back.Contains('displaySubjectTemplate') | Should -BeFalse
            $r.Back.Contains('displayMessageTemplate') | Should -BeFalse
            $r.Back['subjectTemplate'] | Should -BeExactly 'Subj'
        }
    }

    Describe 'Sharing profiles' {
        It 'resolves a normalized sharing object to its profile key (the CSV cell value)' {
            $sharing = Convert-NeoIPCSharing ([ordered]@{ public = 'rw------'; owner = 'u'; external = $false })
            (Resolve-NeoIPCSharingProfileKey -Sharing $sharing) | Should -BeExactly 'PUBLIC_RW'
        }
        It 'drops the per-grant displayName when normalizing (keeps id + access only)' {
            $sharing = Convert-NeoIPCSharing ([ordered]@{ public = '--------'
                    userGroups = [ordered]@{ ugTestAAA01 = [ordered]@{ id = 'ugTestAAA01'; access = 'r-------'; displayName = 'Some Group ' } } })
            $sharing['userGroups']['ugTestAAA01'].Contains('displayName') | Should -BeFalse
            $sharing['userGroups']['ugTestAAA01']['access'] | Should -BeExactly 'r-------'
            (Resolve-NeoIPCSharingProfileKey -Sharing $sharing) | Should -BeExactly 'NEOIPC_READ'
        }
        It 'keeps two grants whose user-group ids differ only in case apart, normalized and canonicalized' {
            # Parsed from JSON, as DHIS2's answer and the package are: a PowerShell hashtable literal cannot hold both keys.
            $raw = '{"public":"--------","userGroups":{"ugCASE00001":{"id":"ugCASE00001","access":"r-------"},"UGCASE00001":{"id":"UGCASE00001","access":"rw------"}}}' |
                ConvertFrom-Json -AsHashtable
            $sharing = Convert-NeoIPCSharing $raw
            $canonical = ConvertTo-NeoIPCMetadataCanonical $sharing
            foreach ($map in $sharing['userGroups'], $canonical['userGroups']) {
                $map.Count | Should -Be 2
                $map['ugCASE00001']['access'] | Should -BeExactly 'r-------'
                $map['UGCASE00001']['access'] | Should -BeExactly 'rw------'
            }
        }
        It 'expands a profile key back into a DHIS2 sharing object' {
            $sharing = Expand-NeoIPCSharingProfile -Key 'NEOIPC_READ'
            $sharing['public'] | Should -BeExactly '--------'
            $sharing['userGroups']['ugTestAAA01']['access'] | Should -BeExactly 'r-------'
            $sharing['userGroups']['ugTestAAA01']['id'] | Should -BeExactly 'ugTestAAA01'
        }
        It 'builds a userGroup key map (code and name both resolve; code preferred for writing)' {
            $map = Get-NeoIPCUserGroupKeyMap -UserGroups @(
                [ordered]@{ id = 'ug11111aaaa'; code = 'GRP_A'; name = 'Group A' },
                [ordered]@{ id = 'ug22222bbbb'; name = 'Codeless Group' }
            )
            $map.KeyToId['GRP_A'] | Should -BeExactly 'ug11111aaaa'
            $map.KeyToId['Group A'] | Should -BeExactly 'ug11111aaaa'
            $map.IdToKey['ug11111aaaa'] | Should -BeExactly 'GRP_A'           # code preferred
            $map.KeyToId['Codeless Group'] | Should -BeExactly 'ug22222bbbb'
            $map.IdToKey['ug22222bbbb'] | Should -BeExactly 'Codeless Group'  # name fallback
        }
        It 'resolves a userGroup code to its UID when expanding a profile spec' {
            $sharing = ConvertTo-NeoIPCSharingFromProfileSpec -Spec @{ public = '--------'; userGroups = @{ GRP_A = 'rw------' } } -KeyToId @{ GRP_A = 'ug11111aaaa' }
            $sharing['userGroups']['ug11111aaaa']['access'] | Should -BeExactly 'rw------'
            $sharing['userGroups']['ug11111aaaa']['id'] | Should -BeExactly 'ug11111aaaa'
        }
        It 'fails loud on an unknown userGroup code/name in a profile spec' {
            { ConvertTo-NeoIPCSharingFromProfileSpec -Spec @{ userGroups = @{ NOPE = 'r-------' } } -KeyToId @{} } | Should -Throw '*unknown user group*'
        }
        It 'fails loud when a userGroup name collides with another group''s code' {
            { Get-NeoIPCUserGroupKeyMap -UserGroups @(
                    [ordered]@{ id = 'ugAAAAAAAA1'; code = 'SHARED'; name = 'Group A' },
                    [ordered]@{ id = 'ugBBBBBBBB2'; name = 'SHARED' }
                ) } | Should -Throw "*Ambiguous user-group handle 'SHARED'*"
        }
        It 'fails loud when two codeless groups share a name' {
            { Get-NeoIPCUserGroupKeyMap -UserGroups @(
                    [ordered]@{ id = 'ugAAAAAAAA1'; name = 'Dup Name' },
                    [ordered]@{ id = 'ugBBBBBBBB2'; name = 'Dup Name' }
                ) } | Should -Throw '*Ambiguous user-group handle*'
        }
        It 'refuses two userGroup handles that differ only in case' {
            # Codes are case-exact in object identity (typedEquals, BaseIdentifiableObject.java:547-548), but a
            # sharing profiles file folds mapping keys regardless of case (powershell-yaml's reader), so it
            # cannot carry both spellings apart: the pair is refused at the map build, rather than a grant
            # resolving onto whichever spelling the YAML keeps. Covers a code against another group's name,
            # which shares the same handle map through the codeless-group fallback.
            { Get-NeoIPCUserGroupKeyMap -UserGroups @(
                    [ordered]@{ id = 'ugCaseTwn01'; code = 'GRP_a'; name = 'Group Alpha' },
                    [ordered]@{ id = 'ugcasetwn02'; code = 'GRP_A'; name = 'Group Beta' }
                ) } | Should -Throw '*cannot tell them apart*'
            { Get-NeoIPCUserGroupKeyMap -UserGroups @(
                    [ordered]@{ id = 'ugCaseTwn01'; code = 'GRP_a'; name = 'Group Alpha' },
                    [ordered]@{ id = 'ugcasetwn02'; name = 'grp_A' }
                ) } | Should -Throw '*cannot tell them apart*'
        }
        It 'fails loud when two groups share a code handle and their UIDs differ only in case' {
            # The collision guard must compare the two candidate UIDs as the ordinal map keys: read
            # case-insensitively, case-twin UIDs look like one group and the second silently overwrites the
            # first, last-wins, on the handle every sharing grant resolves through.
            { Get-NeoIPCUserGroupKeyMap -UserGroups @(
                    [ordered]@{ id = 'ugCaseTwn01'; code = 'TWIN_GRP' },
                    [ordered]@{ id = 'ugcasetwn01'; code = 'TWIN_GRP' }
                ) } | Should -Throw "*Ambiguous user-group handle 'TWIN_GRP'*"
        }
        It 'refuses a sharing handle for a codeless group spelled in another case than its name' {
            # The name fallback of a codeless group shares the ordinal handle map, so it resolves the exact
            # name only: a handle mis-cased against the group's name throws 'unknown user group' rather than
            # silently resolving onto a differently spelled name — the loud half of keeping handles case-exact.
            $map = Get-NeoIPCUserGroupKeyMap -UserGroups @([ordered]@{ id = 'ugNoCode001'; name = 'Case Group' })
            { ConvertTo-NeoIPCSharingFromProfileSpec -Spec ([ordered]@{ public = '--------'
                        userGroups = [ordered]@{ 'case group' = 'r-------' } }) -KeyToId $map.KeyToId } |
                Should -Throw '*unknown user group*'
        }
        It 'keeps two profile-spec grants whose resolved UIDs differ only in case apart' {
            # Two grants of one profile to two groups whose resolved UIDs differ only in case are two grants:
            # UIDs are case-exact in object identity (typedEquals, BaseIdentifiableObject.java:547-548).
            # Distinct handles (a spec map cannot carry case-twin handles: its YAML source folds those at
            # parse time) can resolve to case-twin UIDs, and the resolved map is where the fold would
            # silently drop one grant.
            $keyToId = @{ GRP_A = 'ugCaseTwn01'; GRP_B = 'ugcasetwn01' }
            $sharing = ConvertTo-NeoIPCSharingFromProfileSpec -Spec ([ordered]@{ public = '--------'
                        userGroups = [ordered]@{ GRP_A = 'r-------'; GRP_B = 'rw------' } }) -KeyToId $keyToId
            $sharing['userGroups'].Count | Should -Be 2
            $sharing['userGroups']['ugCaseTwn01']['access'] | Should -BeExactly 'r-------'
            $sharing['userGroups']['ugcasetwn01']['access'] | Should -BeExactly 'rw------'
        }
        It 'loads two profiles whose sharing differs only in UID case, without a false same-object' -Skip:(-not (Get-Module -ListAvailable powershell-yaml)) {
            # Two profiles granting to two groups whose UIDs differ only in case are distinct sharing
            # objects — UIDs are case-exact in object identity (typedEquals, BaseIdentifiableObject.java:547-548).
            # The value index is ordinal, so the two profiles key apart; a case-folding index would report the
            # false 'resolve to the same sharing object' collision and block a valid directory.
            # Fixtures resolve handles through KeyToId exactly as the row converter does.
            $tmp = Join-Path $TestDrive 'sharing-casetwin.yaml'
            $saved = $script:NeoIPCSharingProfiles
            try {
                @('PROF_A:', '  public: "--------"', '  userGroups:', '    GRP_A: r-------',
                  'PROF_B:', '  public: "--------"', '  userGroups:', '    GRP_B: r-------') |
                    Set-TestFileContent -LiteralPath $tmp -Encoding utf8
                Import-NeoIPCSharingProfile -Path $tmp -KeyToId @{ GRP_A = 'ugCaseTwn01'; GRP_B = 'ugcasetwn01' }
                @($script:NeoIPCSharingProfiles.ByKey.Keys) | Should -Be @('PROF_A', 'PROF_B')
                @((Expand-NeoIPCSharingProfile -Key 'PROF_A')['userGroups'].Keys) | Should -BeExactly @('ugCaseTwn01')
                @((Expand-NeoIPCSharingProfile -Key 'PROF_B')['userGroups'].Keys) | Should -BeExactly @('ugcasetwn01')
            }
            finally { $script:NeoIPCSharingProfiles = $saved }
        }
        It 'keys two seeded sharing profiles apart when their embedded UIDs differ only in case' {
            # The seed path collects distinct shapes to mint SHARING_NNN keys; two shapes that differ only in
            # the case of an embedded group UID are two shapes, and a fold would hand one profile's grants to
            # the other's groups. Fixtures parsed like the export: ConvertFrom-Json -AsHashtable keeps keys
            # case-sensitive, so the fold happens in the registry's own map, not in the fixture.
            $saved = $script:NeoIPCSharingProfiles
            try {
                $sh1 = '{"public":"--------","userGroups":{"ugCaseTwn01":{"id":"ugCaseTwn01","access":"r-------"}}}' | ConvertFrom-Json -AsHashtable
                $sh2 = '{"public":"--------","userGroups":{"ugcasetwn01":{"id":"ugcasetwn01","access":"r-------"}}}' | ConvertFrom-Json -AsHashtable
                $pkg = [ordered]@{ dataElements = @(
                        [ordered]@{ id = 'deCaseTwn01'; sharing = $sh1 },
                        [ordered]@{ id = 'decasetwn02'; sharing = $sh2 }
                    ) }
                Initialize-NeoIPCSharingProfileFromPackage -Package $pkg
                @($script:NeoIPCSharingProfiles.ByKey.Keys) | Should -Be @('SHARING_001', 'SHARING_002')
                @((Expand-NeoIPCSharingProfile -Key 'SHARING_001')['userGroups'].Keys) | Should -BeExactly @('ugCaseTwn01')
                @((Expand-NeoIPCSharingProfile -Key 'SHARING_002')['userGroups'].Keys) | Should -BeExactly @('ugcasetwn01')
            }
            finally { $script:NeoIPCSharingProfiles = $saved }
        }
        It 'resolves and expands a profile with two distinct userGroup grants (canonical order-independent)' {
            # Grants supplied in the OPPOSITE order to the profile spec — canonicalization must still match.
            $key = Resolve-NeoIPCSharingProfileKey -Sharing (Convert-NeoIPCSharing ([ordered]@{ public = '--------'
                        userGroups = [ordered]@{
                            ugTestBBB02 = [ordered]@{ id = 'ugTestBBB02'; access = 'r-rw----' }
                            ugTestAAA01 = [ordered]@{ id = 'ugTestAAA01'; access = 'r-r-----' }
                        }
                    }))
            $key | Should -BeExactly 'DATA_EDIT'
            $back = Expand-NeoIPCSharingProfile -Key 'DATA_EDIT'
            $back['userGroups']['ugTestAAA01']['access'] | Should -BeExactly 'r-r-----'
            $back['userGroups']['ugTestBBB02']['access'] | Should -BeExactly 'r-rw----'
        }
        It 'fails loud when two profiles resolve to the same sharing object' -Skip:(-not (Get-Module -ListAvailable powershell-yaml)) {
            $tmp = Join-Path ([System.IO.Path]::GetTempPath()) ('neoipc-shc-' + [System.IO.Path]::GetRandomFileName() + '.yaml')
            $saved = $script:NeoIPCSharingProfiles
            try {
                @('PUBLIC_RW:', '  public: "rw------"', 'ALSO_RW:', '  public: "rw------"') | Set-TestFileContent -LiteralPath $tmp -Encoding utf8
                { Import-NeoIPCSharingProfile -Path $tmp } | Should -Throw '*resolve to the same sharing object*'
            }
            finally { $script:NeoIPCSharingProfiles = $saved; Remove-Item -LiteralPath $tmp -ErrorAction SilentlyContinue }
        }
        It 'auto-generates a self-contained sharing.yaml from a package (Initialize -> Export -> Import, ordinal SHARING_NNN)' -Skip:(-not (Get-Module -ListAvailable powershell-yaml)) {
            $saved = $script:NeoIPCSharingProfiles
            $tmp = Join-Path ([System.IO.Path]::GetTempPath()) ('neoipc-shg-' + [System.IO.Path]::GetRandomFileName() + '.yaml')
            try {
                $pkg = [ordered]@{ dataElements = @(
                        [ordered]@{ id = 'deAAAAAAAA1'; sharing = [ordered]@{ public = 'rw------' } },
                        [ordered]@{ id = 'deBBBBBBBB2'; sharing = [ordered]@{ public = '--------'
                                userGroups = [ordered]@{ ugTestAAA01 = [ordered]@{ id = 'ugTestAAA01'; access = 'r-------' } } } }
                    ) }
                Initialize-NeoIPCSharingProfileFromPackage -Package $pkg
                @($script:NeoIPCSharingProfiles.ByKey.Keys) | Should -Be @('SHARING_001', 'SHARING_002')
                # Ordinal sort of the canonical JSON puts "--------" (the grant shape) before "rw------".
                (Resolve-NeoIPCSharingProfileKey -Sharing (Convert-NeoIPCSharing ([ordered]@{ public = 'rw------' }))) | Should -BeExactly 'SHARING_002'
                Export-NeoIPCSharingProfile -Path $tmp -IdToKey $script:TestUgKeyMap.IdToKey
                (Get-Content -LiteralPath $tmp -Raw) | Should -Match 'UG_TEST'   # grant written by code, not UID
                Import-NeoIPCSharingProfile -Path $tmp -KeyToId $script:TestUgKeyMap.KeyToId
                (Expand-NeoIPCSharingProfile -Key 'SHARING_001')['userGroups']['ugTestAAA01']['access'] | Should -BeExactly 'r-------'
            }
            finally { $script:NeoIPCSharingProfiles = $saved; Remove-Item -LiteralPath $tmp -ErrorAction SilentlyContinue }
        }
        It 'writes the profile KEY (not a JSON blob) into the CSV sharing cell, and round-trips it' {
            $de = [ordered]@{ id = 'dataElmnt09'; code = 'NEOIPC_S'; name = 'S'; shortName = 's'; valueType = 'TEXT'; domainType = 'TRACKER'
                aggregationType = 'NONE'; zeroIsSignificant = $false
                sharing = [ordered]@{ public = '--------'; userGroups = [ordered]@{ ugTestAAA01 = [ordered]@{ id = 'ugTestAAA01'; access = 'r-------'; displayName = 'X' } } } }
            $row = ConvertTo-NeoIPCMetadataRow -Type 'dataElements' -Object $de
            $row['sharing'] | Should -BeExactly 'NEOIPC_READ'
            $back = ConvertFrom-NeoIPCMetadataRow -Type 'dataElements' -Row $row
            $back['sharing']['public'] | Should -BeExactly '--------'
            $back['sharing']['userGroups']['ugTestAAA01']['access'] | Should -BeExactly 'r-------'
            $back['sharing']['userGroups']['ugTestAAA01'].Contains('displayName') | Should -BeFalse
        }
        It 'keeps each profile''s grants in authored order, so the package is byte-stable across builds' -Skip:(-not (Get-Module -ListAvailable powershell-yaml)) {
            # Read as a plain hashtable, the grants would follow .NET's per-process string hashing; ten of them in a
            # deliberately unsorted order leave no realistic chance of matching the authored order by accident. The
            # ids sort like the handles, so a sort by either does not pass for the authored order.
            $handles = @('G_J', 'G_C', 'G_H', 'G_A', 'G_F', 'G_I', 'G_B', 'G_E', 'G_D', 'G_G')
            $keyToId = @{}
            foreach ($h in $handles) { $keyToId[$h] = 'ugOrder000' + $h.Substring(2) }
            $tmp = Join-Path $TestDrive 'sharing-order.yaml'
            $saved = $script:NeoIPCSharingProfiles
            try {
                @('ORDERED:', '  public: "--------"', '  userGroups:') + @($handles | ForEach-Object { "    ${_}: r-------" }) |
                    Set-TestFileContent -LiteralPath $tmp -Encoding utf8
                Import-NeoIPCSharingProfile -Path $tmp -KeyToId $keyToId
                @((Expand-NeoIPCSharingProfile -Key 'ORDERED')['userGroups'].Keys) | Should -Be @($handles | ForEach-Object { $keyToId[$_] })
            }
            finally { $script:NeoIPCSharingProfiles = $saved }
        }
        It 'fails loud on an unrecognized sharing pattern (so a new shape is named in sharing.yaml)' {
            $sharing = Convert-NeoIPCSharing ([ordered]@{ public = 'rwrw----' })
            { Resolve-NeoIPCSharingProfileKey -Sharing $sharing } | Should -Throw '*Unrecognized sharing pattern*'
        }
        It 'fails loud on an unknown profile key' {
            { Expand-NeoIPCSharingProfile -Key 'NO_SUCH_PROFILE' } | Should -Throw "*Unknown sharing profile key 'NO_SUCH_PROFILE'*"
        }
        It 'round-trips the registry through Export -> Import keyed by group code (YAML file form)' -Skip:(-not (Get-Module -ListAvailable powershell-yaml)) {
            $tmp = Join-Path ([System.IO.Path]::GetTempPath()) ('neoipc-sh-' + [System.IO.Path]::GetRandomFileName() + '.yaml')
            $saved = $script:NeoIPCSharingProfiles
            try {
                Export-NeoIPCSharingProfile -Path $tmp -IdToKey $script:TestUgKeyMap.IdToKey
                $text = Get-Content -LiteralPath $tmp -Raw
                $text | Should -Match 'UG_TEST'             # grants written by group code...
                $text | Should -Not -Match 'ugTestAAA01'    # ...never the opaque UID
                Import-NeoIPCSharingProfile -Path $tmp -KeyToId $script:TestUgKeyMap.KeyToId
                (Expand-NeoIPCSharingProfile -Key 'NEOIPC_READ')['userGroups']['ugTestAAA01']['access'] | Should -BeExactly 'r-------'
            }
            finally {
                $script:NeoIPCSharingProfiles = $saved
                Remove-Item -LiteralPath $tmp -ErrorAction SilentlyContinue
            }
        }
        It 'refuses to write sharing.yaml outside the portable subset of YAML 1.2.2' -Skip:(-not (Get-Module -ListAvailable powershell-yaml)) {
            # powershell-yaml writes the profile key 1:20 plain, which YAML 1.1 readers take for the number 80.
            $source = Join-Path $TestDrive 'sharing-unportable-source.yaml'
            $tmp = Join-Path $TestDrive 'sharing-unportable.yaml'
            $saved = $script:NeoIPCSharingProfiles
            try {
                @("'1:20':", '  public: "rw------"') | Set-TestFileContent -LiteralPath $source -Encoding utf8
                Import-NeoIPCSharingProfile -Path $source
                { Export-NeoIPCSharingProfile -Path $tmp } | Should -Throw '*portable subset*1:20*'
                Test-Path -LiteralPath $tmp | Should -BeFalse
            }
            finally { $script:NeoIPCSharingProfiles = $saved }
        }
    }

    Describe 'List-order preservation (regression for form-layout scramble)' {
        It 'derives the ordered-ref-prop set from the idArrayOrdered class' {
            $expected = @('categories', 'categoryOptions', 'optionGroups', 'dataElements', 'programIndicators', 'trackedEntityAttributes', 'legendSets')
            foreach ($p in $expected) { $script:NeoIPCMetadataOrderedRefProps.Contains($p) | Should -BeTrue -Because "'$p' must be order-preserving" }
            foreach ($k in 'dataElements|legendSets', 'trackedEntityAttributes|legendSets') {
                $script:NeoIPCMetadataServerOrderedRefs.Contains($k) | Should -BeTrue -Because "DHIS2 maps $k as a <list>, whose first entry is the legend set"
            }
        }
        It 'the comparator treats categoryCombos.categories as order-SENSITIVE' {
            $mk = { param($order) [ordered]@{ categoryCombos = @([ordered]@{ id = 'ccTestAAA01'; code = 'CC'; name = 'CC'
                            categories = @($order | ForEach-Object { [ordered]@{ id = $_ } }) }) } }
            $a = & $mk @('catBBBBBBB1', 'catAAAAAAA1')
            $b = & $mk @('catAAAAAAA1', 'catBBBBBBB1')
            $diffs = Compare-NeoIPCMetadataCore -Reference $a -Difference $b
            @($diffs).Count | Should -Be 1
            $diffs[0].Kind | Should -BeExactly 'Changed'
        }
        It 'the comparator treats a set-mapped idArray (programs.notificationTemplates) as order-INSENSITIVE' {
            $mk = { param($order) [ordered]@{ programs = @([ordered]@{ id = 'progTESTA01'; code = 'P'; name = 'P'; programType = 'WITH_REGISTRATION'
                            notificationTemplates = @($order | ForEach-Object { [ordered]@{ id = $_ } }) }) } }
            $a = & $mk @('pntBBBBBBB1', 'pntAAAAAAA1')
            $b = & $mk @('pntAAAAAAA1', 'pntBBBBBBB1')
            @(Compare-NeoIPCMetadataCore -Reference $a -Difference $b).Count | Should -Be 0
        }
        It 'keeps a single-element collection an array (serializes to [...], not an object — import would reject a HashSet from an object)' {
            $obj = ConvertFrom-NeoIPCMetadataJsonText -Json '{"id":"og000000001","code":"G","options":[{"id":"opt1111aaaa"}]}'
            $cleaned = Remove-NeoIPCMetadataNoise -Object $obj -WarningAction SilentlyContinue
            $cleaned['options'] -is [System.Collections.IEnumerable] -and $cleaned['options'] -isnot [System.Collections.IDictionary] | Should -BeTrue
            ($cleaned | ConvertTo-Json -Depth 6 -Compress) | Should -Match '"options":\['
        }
    }

    Describe 'UID minting and collision' {
        It 'mints a structurally valid DHIS2 UID' {
            $uid = New-NeoIPCMetadataUid -Type 'dataElements' -NaturalKey 'NEOIPC_X'
            Test-NeoIPCMetadataUid -Id $uid | Should -BeTrue
            $uid.Length | Should -Be 11
        }
        It 'mints deterministically (same type+key => same uid)' {
            (New-NeoIPCMetadataUid -Type 'dataElements' -NaturalKey 'NEOIPC_X') |
                Should -BeExactly (New-NeoIPCMetadataUid -Type 'dataElements' -NaturalKey 'NEOIPC_X')
        }
        It 'separates the type and key namespaces (NUL join)' {
            (New-NeoIPCMetadataUid -Type 'ab' -NaturalKey 'c') |
                Should -Not -Be (New-NeoIPCMetadataUid -Type 'a' -NaturalKey 'bc')
        }
        It 'takes a UID only as the whole text, as DHIS2''s CodeGenerator.isValidUid does' {
            Test-NeoIPCMetadataUid -Id 'abcdefghijk' | Should -BeTrue
            Test-NeoIPCMetadataUid -Id "abcdefghijk`n" | Should -BeFalse
            Test-NeoIPCMetadataUid -Id '1bcdefghijk' | Should -BeFalse
            Test-NeoIPCMetadataUid -Id 'abcdefghij' | Should -BeFalse
        }
        It 'draws a random UID from DHIS2''s CodeGenerator alphabets: a letter, then ten letters or digits, each of them used' {
            # CodeGenerator.generateUid draws the first character from its letters and the other ten from its digits
            # and letters. Of 5,000 draws, all leave a letter out of the first place with a chance below 1e-40, and a
            # character out of the others with one below 1e-300.
            $letters = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ'
            $uids = @(for ($i = 0; $i -lt 5000; $i++) { New-NeoIPCRandomUid })
            @($uids | Where-Object { $_.Length -ne 11 }) | Should -BeNullOrEmpty
            $first = [System.Collections.Generic.HashSet[char]]::new()
            $rest = [System.Collections.Generic.HashSet[char]]::new()
            foreach ($uid in $uids) {
                [void]$first.Add($uid[0])
                $rest.UnionWith($uid.Substring(1).ToCharArray())
            }
            $inOrder = { param($Characters) -join @($Characters | Sort-Object { [int]$_ }) }
            (& $inOrder $first) | Should -BeExactly (& $inOrder $letters.ToCharArray())
            (& $inOrder $rest) | Should -BeExactly (& $inOrder ('0123456789' + $letters).ToCharArray())
        }
        It 'preserves a present valid id, mints for an id-less object, and throws on collision' {
            $seen = [System.Collections.Generic.HashSet[string]]::new()
            $de = [ordered]@{ id = 'dataElmnt01'; code = 'NEOIPC_X' }
            (Resolve-NeoIPCMetadataUid -Type 'dataElements' -Object $de -SeenSet $seen) | Should -BeExactly 'dataElmnt01'
            $minted = Resolve-NeoIPCMetadataUid -Type 'dataElements' -Object ([ordered]@{ code = 'NEOIPC_NEW' }) -SeenSet $seen
            Test-NeoIPCMetadataUid -Id $minted | Should -BeTrue
            { Resolve-NeoIPCMetadataUid -Type 'dataElements' -Object ([ordered]@{ id = 'dataElmnt01' }) -SeenSet $seen } |
                Should -Throw '*UID collision*'
        }
    }

    Describe 'Package orchestration (nested-only extract / re-nest / comparator)' {
        BeforeAll {
            $script:pkg0 = [ordered]@{
                programs = @([ordered]@{ id = 'progAAAA001'; code = 'NEOIPC_CORE'; name = 'Core'; programType = 'WITH_REGISTRATION'; version = 1
                        onlyEnrollOnce = $true; categoryCombo = [ordered]@{ id = 'catCmbo0001' }; trackedEntityType = [ordered]@{ id = 'tetAAAA0001' }
                        organisationUnits = @(); programStages = @([ordered]@{ id = 'psAAAA00001' }); programSections = @()
                        created = '2020'; sharing = [ordered]@{ public = 'rw------' }
                        programTrackedEntityAttributes = @([ordered]@{ id = 'pteaAAA0001'; program = [ordered]@{ id = 'progAAAA001' }; trackedEntityAttribute = [ordered]@{ id = 'teaAAAA0001' }
                                mandatory = $true; searchable = $false; sortOrder = 1; valueType = 'TEXT'; created = '2020'; displayName = 'proj' }) })
                programStages = @([ordered]@{ id = 'psAAAA00001'; name = 'Adm'; program = [ordered]@{ id = 'progAAAA001' }; sortOrder = 1; repeatable = $false
                        programStageSections = @(); created = '2020'; sharing = [ordered]@{ public = 'rw------' }
                        programStageDataElements = @([ordered]@{ id = 'psdeAAA0001'; programStage = [ordered]@{ id = 'psAAAA00001' }; dataElement = [ordered]@{ id = 'deAAAA00001' }
                                compulsory = $false; sortOrder = 1; displayInReports = $false; created = '2020'; renderType = [ordered]@{ MOBILE = [ordered]@{ type = 'DEFAULT' } } }) })
                trackedEntityTypes = @([ordered]@{ id = 'tetAAAA0001'; name = 'Patient'; created = '2020'; sharing = [ordered]@{ public = 'rw------' }
                        trackedEntityTypeAttributes = @([ordered]@{ id = 'tetaAAA0001'; trackedEntityType = [ordered]@{ id = 'tetAAAA0001' }; trackedEntityAttribute = [ordered]@{ id = 'teaAAAA0001' }
                                mandatory = $true; searchable = $true }) })
                programIndicators = @([ordered]@{ id = 'piAAAAA0001'; name = 'PI'; expression = '#{psAAAA00001.deAAAA00001}'; analyticsType = 'EVENT'; program = [ordered]@{ id = 'progAAAA001' }
                        created = '2020'; sharing = [ordered]@{ public = 'rw------' }
                        analyticsPeriodBoundaries = @([ordered]@{ id = 'apbAAAA0001'; analyticsPeriodBoundaryType = 'BEFORE_END_OF_REPORTING_PERIOD'; boundaryTarget = 'EVENT_DATE'; created = '2020'; access = [ordered]@{ read = $true } }) })
                users = @([ordered]@{ id = 'userAAAA001'; name = 'Anon'; userCredentials = [ordered]@{ username = 'x' } })
            }
        }
        It 'extracts nested-only children to their own row sets and excludes PII types' {
            $work = ConvertFrom-NeoIPCMetadataJsonText -Json ($script:pkg0 | ConvertTo-Json -Depth 40)
            $rows = ConvertFrom-NeoIPCMetadataPackage -Package $work
            $rows.Contains('programStageDataElements') | Should -BeTrue
            $rows.Contains('programTrackedEntityAttributes') | Should -BeTrue
            $rows.Contains('analyticsPeriodBoundaries') | Should -BeTrue
            $rows.Contains('users') | Should -BeFalse
            [string]$rows['programStageDataElements'][0]['__fk'] | Should -BeExactly 'psAAAA00001'
        }
        It 're-nests children into parents and never leaks __fk / synthetic fk into output' {
            $work = ConvertFrom-NeoIPCMetadataJsonText -Json ($script:pkg0 | ConvertTo-Json -Depth 40)
            $rows = ConvertFrom-NeoIPCMetadataPackage -Package $work
            $pkg  = ConvertTo-NeoIPCMetadataPackage -Rows $rows
            $pkg.Contains('programStageDataElements') | Should -BeFalse
            @($pkg['programStages'][0]['programStageDataElements']).Count | Should -Be 1
            @($pkg['programs'][0]['programTrackedEntityAttributes']).Count | Should -Be 1
            @($pkg['programIndicators'][0]['analyticsPeriodBoundaries']).Count | Should -Be 1
            $pkg['programIndicators'][0]['analyticsPeriodBoundaries'][0].Contains('programIndicator') | Should -BeFalse
            $pkg['programStages'][0]['programStageDataElements'][0].Contains('__fk') | Should -BeFalse
        }
        It 'round-trips the whole package with zero semantic diffs' {
            $work     = ConvertFrom-NeoIPCMetadataJsonText -Json ($script:pkg0 | ConvertTo-Json -Depth 40)
            $baseline = ConvertFrom-NeoIPCMetadataJsonText -Json ($script:pkg0 | ConvertTo-Json -Depth 40)
            $rows = ConvertFrom-NeoIPCMetadataPackage -Package $work
            $pkg  = ConvertTo-NeoIPCMetadataPackage -Rows $rows
            @(Compare-NeoIPCMetadataCore -Reference $baseline -Difference $pkg).Count | Should -Be 0
        }
        It 'emits rows ordinally sorted by natural key (deterministic, review-stable order)' {
            # Unsorted input -> code-ordered output. (Guards the converter sort: the 3-arg [Array]::Sort
            # overload is a silent no-op in PowerShell, so the sort must use the List<object>.Sort path.)
            $pkg = [ordered]@{ optionSets = @(
                    [ordered]@{ id = 'osZZZ00001'; code = 'ZEBRA'; name = 'Z'; valueType = 'TEXT' }
                    [ordered]@{ id = 'osAAA00001'; code = 'ALPHA'; name = 'A'; valueType = 'TEXT' }
                    [ordered]@{ id = 'osMMM00001'; code = 'MIKE';  name = 'M'; valueType = 'TEXT' }) }
            $work = ConvertFrom-NeoIPCMetadataJsonText -Json ($pkg | ConvertTo-Json -Depth 40)
            $rows = ConvertFrom-NeoIPCMetadataPackage -Package $work
            @($rows['optionSets'] | ForEach-Object { [string]$_['code'] }) | Should -Be @('ALPHA', 'MIKE', 'ZEBRA')
        }
        It 'orders options by their optionSet then sortOrder (not row-insertion order)' {
            $pkg = [ordered]@{ options = @(
                    [ordered]@{ id = 'optBBB0002'; code = 'b2'; name = 'B2'; sortOrder = 2; optionSet = [ordered]@{ id = 'osBBB00001' } }
                    [ordered]@{ id = 'optAAA0001'; code = 'a1'; name = 'A1'; sortOrder = 1; optionSet = [ordered]@{ id = 'osAAA00001' } }
                    [ordered]@{ id = 'optBBB0001'; code = 'b1'; name = 'B1'; sortOrder = 1; optionSet = [ordered]@{ id = 'osBBB00001' } }) }
            $work = ConvertFrom-NeoIPCMetadataJsonText -Json ($pkg | ConvertTo-Json -Depth 40)
            $rows = ConvertFrom-NeoIPCMetadataPackage -Package $work
            @($rows['options'] | ForEach-Object { [string]$_['id'] }) | Should -Be @('optAAA0001', 'optBBB0001', 'optBBB0002')
        }
        It 'lists each option set''s options in their authored sortOrder, not the cell''s UID order' {
            # DHIS2 keeps a set's options in the order the package lists them, so this order is what users see.
            # An option without a sortOrder follows the numbered ones, in cell order.
            $rows = [ordered]@{
                optionSets = @([ordered]@{ id = 'osAAA00001'; code = 'OS'; name = 'OS'; valueType = 'TEXT'
                        options = 'optAAA0001 optBBB0002 optCCC0003 optDDD0004' })
                options    = @(
                    [ordered]@{ id = 'optAAA0001'; code = 'a'; name = 'A'; sortOrder = '3'; optionSet = 'osAAA00001' }
                    [ordered]@{ id = 'optBBB0002'; code = 'b'; name = 'B'; sortOrder = ''; optionSet = 'osAAA00001' }
                    [ordered]@{ id = 'optCCC0003'; code = 'c'; name = 'C'; sortOrder = '1'; optionSet = 'osAAA00001' }
                    [ordered]@{ id = 'optDDD0004'; code = 'd'; name = 'D'; sortOrder = '2'; optionSet = 'osAAA00001' })
            }
            $pkg = ConvertTo-NeoIPCMetadataPackage -Rows $rows
            @($pkg['optionSets'][0]['options'] | ForEach-Object { [string]$_['id'] }) |
                Should -Be @('optCCC0003', 'optDDD0004', 'optAAA0001', 'optBBB0002')
        }
        It 'keeps the sortOrder of two options whose ids differ only in case apart' {
            $rows = [ordered]@{
                optionSets = @([ordered]@{ id = 'osAAA00001'; code = 'OS'; name = 'OS'; valueType = 'TEXT'; options = 'OPTCASE0001 optCASE0001' })
                options    = @(
                    [ordered]@{ id = 'OPTCASE0001'; code = 'a'; name = 'A'; sortOrder = '2'; optionSet = 'osAAA00001' }
                    [ordered]@{ id = 'optCASE0001'; code = 'b'; name = 'B'; sortOrder = '1'; optionSet = 'osAAA00001' })
            }
            $pkg = ConvertTo-NeoIPCMetadataPackage -Rows $rows
            @($pkg['optionSets'][0]['options'] | ForEach-Object { [string]$_['id'] }) -join ',' | Should -BeExactly 'optCASE0001,OPTCASE0001'
        }
        It 're-nests each child under its own parent when two parents'' ids differ only in case' {
            $two = [ordered]@{ programStages = @(
                    [ordered]@{ id = 'psCASE00001'; name = 'One'; program = [ordered]@{ id = 'progAAAA001' }; sortOrder = 1; repeatable = $false
                        programStageDataElements = @([ordered]@{ id = 'psdeAAA0001'; programStage = [ordered]@{ id = 'psCASE00001' }; dataElement = [ordered]@{ id = 'deAAAA00001' }; compulsory = $false; sortOrder = 1 }) }
                    [ordered]@{ id = 'PSCASE00001'; name = 'Two'; program = [ordered]@{ id = 'progAAAA001' }; sortOrder = 2; repeatable = $false
                        programStageDataElements = @([ordered]@{ id = 'psdeBBB0002'; programStage = [ordered]@{ id = 'PSCASE00001' }; dataElement = [ordered]@{ id = 'deBBBB00002' }; compulsory = $false; sortOrder = 1 }) }) }
            $work = ConvertFrom-NeoIPCMetadataJsonText -Json ($two | ConvertTo-Json -Depth 40)
            $pkg = ConvertTo-NeoIPCMetadataPackage -Rows (ConvertFrom-NeoIPCMetadataPackage -Package $work)
            foreach ($case in @(@{ Stage = 'psCASE00001'; Child = 'psdeAAA0001' }, @{ Stage = 'PSCASE00001'; Child = 'psdeBBB0002' })) {
                $stage = @($pkg['programStages'] | Where-Object { [string]$_['id'] -ceq $case.Stage })[0]
                @($stage['programStageDataElements'] | ForEach-Object { [string]$_['id'] }) -join ',' | Should -BeExactly $case.Child
            }
        }
        It 'compares two objects whose UIDs differ only in case as the distinct objects they are' {
            # The id match is ordinal because DHIS2 UIDs are case-sensitive: two rows of one type whose ids
            # differ only in case are two objects. A fold reports the pair as one object that CHANGED (or as
            # no difference at all when their fields match apart from the id) and lets a genuinely missing
            # object pass — the Changed/Added-Removed distinction is what tells a rename from a replacement.
            $ref = [ordered]@{ dataElements = @(
                    [ordered]@{ id = 'DeCaseTwn01'; code = 'TWIN_A'; name = 'A'; valueType = 'TEXT' }
                    [ordered]@{ id = 'deCasetwn01'; code = 'TWIN_A'; name = 'A'; valueType = 'TEXT' }) }
            $dif = [ordered]@{ dataElements = @([ordered]@{ id = 'DeCaseTwn01'; code = 'TWIN_A'; name = 'A'; valueType = 'TEXT' }) }
            $d = @(Compare-NeoIPCMetadataCore -Reference $ref -Difference $dif)
            $d.Count | Should -Be 1 -Because 'the case twin is Removed, not an in-place change of the other'
            $d[0].Kind | Should -BeExactly 'Removed'
            $d[0].Id | Should -BeExactly 'deCasetwn01'
        }
    }

    Describe 'Domain option-set exclusion (pathogens / substances sourced from YAML, not the directory)' {
        BeforeAll {
            $script:domPkg = [ordered]@{
                optionSets = @(
                    [ordered]@{ id = 'osPathogen1'; code = 'NEOIPC_PATHOGENS'; name = 'Pathogens'; valueType = 'INTEGER_ZERO_OR_POSITIVE'; options = @([ordered]@{ id = 'optPath0001' }, [ordered]@{ id = 'optPath0002' }) }
                    [ordered]@{ id = 'osSubstanc1'; code = 'NEOIPC_ANTIMICROBIAL_SUBSTANCES'; name = 'Substances'; valueType = 'TEXT'; options = @([ordered]@{ id = 'optSubs0001' }) }
                    [ordered]@{ id = 'osAsaScore1'; code = 'NEOIPC_ASA_SCORE'; name = 'ASA'; valueType = 'INTEGER_POSITIVE'; options = @([ordered]@{ id = 'optAsa00001' }, [ordered]@{ id = 'optAsa00002' }) }
                )
                options = @(
                    [ordered]@{ id = 'optPath0001'; code = 'P1'; name = 'Path1'; sortOrder = 1; optionSet = [ordered]@{ id = 'osPathogen1' } }
                    [ordered]@{ id = 'optPath0002'; code = 'P2'; name = 'Path2'; sortOrder = 2; optionSet = [ordered]@{ id = 'osPathogen1' } }
                    [ordered]@{ id = 'optSubs0001'; code = 'S1'; name = 'Subs1'; sortOrder = 1; optionSet = [ordered]@{ id = 'osSubstanc1' } }
                    [ordered]@{ id = 'optAsa00001'; code = 'A1'; name = 'Asa1'; sortOrder = 1; optionSet = [ordered]@{ id = 'osAsaScore1' } }
                    [ordered]@{ id = 'optAsa00002'; code = 'A2'; name = 'Asa2'; sortOrder = 2; optionSet = [ordered]@{ id = 'osAsaScore1' } }
                )
            }
        }
        It 'drops the domain option SETS from the directory but keeps the others' {
            $work = ConvertFrom-NeoIPCMetadataJsonText -Json ($script:domPkg | ConvertTo-Json -Depth 40)
            $rows = ConvertFrom-NeoIPCMetadataPackage -Package $work
            @($rows['optionSets']).Count | Should -Be 1
            [string]$rows['optionSets'][0]['code'] | Should -BeExactly 'NEOIPC_ASA_SCORE'
        }
        It 'drops options belonging to the domain sets but keeps the others' {
            $work = ConvertFrom-NeoIPCMetadataJsonText -Json ($script:domPkg | ConvertTo-Json -Depth 40)
            $rows = ConvertFrom-NeoIPCMetadataPackage -Package $work
            @($rows['options']).Count | Should -Be 2
            @($rows['options'] | ForEach-Object { [string]$_['id'] } | Sort-Object) | Should -Be @('optAsa00001', 'optAsa00002')
        }
        It 'the comparator treats the domain content as a known non-difference (round-trip stays green)' {
            # Baseline carries the domain sets + their options; the directory-derived (rebuilt) side does not.
            $baseline = ConvertFrom-NeoIPCMetadataJsonText -Json ($script:domPkg | ConvertTo-Json -Depth 40)
            $work     = ConvertFrom-NeoIPCMetadataJsonText -Json ($script:domPkg | ConvertTo-Json -Depth 40)
            $rebuilt  = ConvertTo-NeoIPCMetadataPackage -Rows (ConvertFrom-NeoIPCMetadataPackage -Package $work)
            @(Compare-NeoIPCMetadataCore -Reference $baseline -Difference $rebuilt).Count | Should -Be 0
        }
        It 'covers the domain sets when they exist ONLY on the Difference side (the union pulls UIDs from both sides)' {
            # Mirror of the round-trip case: Reference = the rebuilt (domain-dropped) package, Difference = the
            # baseline (domain present). If the comparator unioned domain UIDs from the Reference side only, the
            # Difference-side sets/options would surface as spurious Added diffs — this guards the .UnionWith line.
            $work     = ConvertFrom-NeoIPCMetadataJsonText -Json ($script:domPkg | ConvertTo-Json -Depth 40)
            $rebuilt  = ConvertTo-NeoIPCMetadataPackage -Rows (ConvertFrom-NeoIPCMetadataPackage -Package $work)   # no domain
            $baseline = ConvertFrom-NeoIPCMetadataJsonText -Json ($script:domPkg | ConvertTo-Json -Depth 40)        # domain present
            @(Compare-NeoIPCMetadataCore -Reference $rebuilt -Difference $baseline).Count | Should -Be 0
        }
        It 'still flags a real change in a NON-domain option set' {
            $baseline = ConvertFrom-NeoIPCMetadataJsonText -Json ($script:domPkg | ConvertTo-Json -Depth 40)
            $mutated  = ConvertFrom-NeoIPCMetadataJsonText -Json ($script:domPkg | ConvertTo-Json -Depth 40)
            $mutated['options'][3]['name'] = 'Asa1-CHANGED'   # optAsa00001 — a non-domain option
            @(Compare-NeoIPCMetadataCore -Reference $baseline -Difference $mutated | Where-Object { $_.Kind -eq 'Changed' }).Count | Should -Be 1
        }
        It 'Test-NeoIPCMetadataDomainExcluded keys sets by code and options by parent set, sparing others' {
            $ids = Get-NeoIPCMetadataDomainOptionSetIds -Package (ConvertFrom-NeoIPCMetadataJsonText -Json ($script:domPkg | ConvertTo-Json -Depth 40))
            @($ids).Count | Should -Be 2
            Test-NeoIPCMetadataDomainExcluded -Type 'optionSets' -Object ([ordered]@{ code = 'NEOIPC_PATHOGENS' }) -DomainSetIds $ids | Should -BeTrue
            Test-NeoIPCMetadataDomainExcluded -Type 'optionSets' -Object ([ordered]@{ code = 'NEOIPC_ASA_SCORE' }) -DomainSetIds $ids | Should -BeFalse
            Test-NeoIPCMetadataDomainExcluded -Type 'options' -Object ([ordered]@{ optionSet = [ordered]@{ id = 'osSubstanc1' } }) -DomainSetIds $ids | Should -BeTrue
            Test-NeoIPCMetadataDomainExcluded -Type 'options' -Object ([ordered]@{ optionSet = [ordered]@{ id = 'osAsaScore1' } }) -DomainSetIds $ids | Should -BeFalse
            Test-NeoIPCMetadataDomainExcluded -Type 'dataElements' -Object ([ordered]@{ code = 'X' }) -DomainSetIds $ids | Should -BeFalse
        }
    }

    Describe 'Directory materialization + retired/option-domain exclusion' {
        BeforeAll {
            # A package mixing the matrix-generated families (now MATERIALIZED into the directory) with hand-authored
            # business metadata (kept) and a RETIRED aggregate rule (omitted — superseded, not in the to-be). The
            # substance PRV / rule names are the DEPLOYED *unpadded* form ("substance 1"), exercising the
            # slot-normalization that matches them to the padded plan ("substance 01").
            $script:genPkg = [ordered]@{
                dataElements = @(
                    [ordered]@{ id = 'deBsiPat001'; code = 'NEOIPC_BSI_PATHOGEN_1'; name = 'NeoIPC BSI Organism 1'; valueType = 'INTEGER_ZERO_OR_POSITIVE' }                          # generated
                    [ordered]@{ id = 'deBsiPat3gc'; code = 'NEOIPC_BSI_PATHOGEN_1_3GCR'; name = 'NeoIPC BSI Organism 1 3GCR'; valueType = 'INTEGER' }                                    # generated
                    [ordered]@{ id = 'deSubst0001'; code = 'NEOIPC_SURVEILLANCE_END_AB_SUBST_01'; name = 'NeoIPC Surveillance end Antibiotic substance 01'; valueType = 'TEXT' }          # generated
                    [ordered]@{ id = 'deNoPosCul1'; code = 'NEOIPC_BSI_NO_POS_CULTURE'; name = 'NeoIPC BSI no positive culture'; valueType = 'TRUE_ONLY' }                                # business, kept
                    [ordered]@{ id = 'deAdmDate01'; code = 'NEOIPC_ADM_DATE'; name = 'NeoIPC Admission date'; valueType = 'DATE' }                                                        # business, kept
                )
                programRuleVariables = @(
                    [ordered]@{ id = 'prvBsiVal01'; name = 'NeoIPC BSI Pathogen 1 value'; programRuleVariableSourceType = 'DATAELEMENT_CURRENT_EVENT' }                                  # generated
                    [ordered]@{ id = 'prvBsiMb3gc'; name = 'NeoIPC BSI Pathogen 1 may be 3GCR'; programRuleVariableSourceType = 'CALCULATED_VALUE' }                                      # generated
                    [ordered]@{ id = 'prvSubVal01'; name = 'NeoIPC Surveillance end Antibiotic substance 1 - current event value'; programRuleVariableSourceType = 'DATAELEMENT_CURRENT_EVENT' }  # generated (unpadded)
                    [ordered]@{ id = 'prvBizAbtv1'; name = 'NeoIPC BSI antibiotic treatment value'; programRuleVariableSourceType = 'DATAELEMENT_CURRENT_EVENT' }                         # business, kept
                )
                programRules = @(
                    [ordered]@{ id = 'rlSet3gcr01'; name = 'NeoIPC BSI Pathogen 1 - set 3GCR'; condition = 'true'; programRuleActions = @([ordered]@{ id = 'acSet3gcr01' }) }            # generated
                    [ordered]@{ id = 'rlWhenEmp01'; name = 'NeoIPC BSI Pathogen 1 - when empty'; condition = '!d2:hasValue(#{x})'; programRuleActions = @([ordered]@{ id = 'acWhenEmp01' }) }  # generated
                    [ordered]@{ id = 'rlSubHide01'; name = 'NeoIPC Surveillance end Antibiotic substance 1 - hide'; condition = 'x'; programRuleActions = @([ordered]@{ id = 'acSubHide01' }) }  # generated (unpadded)
                    [ordered]@{ id = 'rlHapAggr01'; name = 'NeoIPC HAP - set pathogen attribute variables'; condition = 'true'; programRuleActions = @([ordered]@{ id = 'acHapAggr01' }) }  # retired aggregate
                    [ordered]@{ id = 'rlBizInf001'; name = 'NeoIPC BSI infection present'; condition = 'x'; programRuleActions = @([ordered]@{ id = 'acBizInf001' }) }                    # business, kept
                )
                programRuleActions = @(
                    [ordered]@{ id = 'acSet3gcr01'; programRuleActionType = 'ASSIGN'; programRule = [ordered]@{ id = 'rlSet3gcr01' } }
                    [ordered]@{ id = 'acWhenEmp01'; programRuleActionType = 'HIDEFIELD'; programRule = [ordered]@{ id = 'rlWhenEmp01' } }
                    [ordered]@{ id = 'acSubHide01'; programRuleActionType = 'HIDEFIELD'; programRule = [ordered]@{ id = 'rlSubHide01' } }
                    [ordered]@{ id = 'acHapAggr01'; programRuleActionType = 'ASSIGN'; programRule = [ordered]@{ id = 'rlHapAggr01' } }
                    [ordered]@{ id = 'acBizInf001'; programRuleActionType = 'SHOWWARNING'; programRule = [ordered]@{ id = 'rlBizInf001' } }
                )
            }
        }
        It 'Get-NeoIPCMetadataGeneratedKeys resolves the matrix refresh-identity + the retired rule ids' {
            $gk = Get-NeoIPCMetadataGeneratedKeys -Package (ConvertFrom-NeoIPCMetadataJsonText -Json ($script:genPkg | ConvertTo-Json -Depth 40))
            # Refresh identity (which materialized rows are generated): matrix DE codes + variable + rule names.
            $gk.DataElementCodes.Contains('NEOIPC_BSI_PATHOGEN_1') | Should -BeTrue
            $gk.DataElementCodes.Contains('NEOIPC_SURVEILLANCE_END_AB_SUBST_01') | Should -BeTrue
            $gk.DataElementCodes.Contains('NEOIPC_BSI_NO_POS_CULTURE') | Should -BeFalse
            $gk.VariableNames.Contains('NeoIPC BSI Pathogen 1 value') | Should -BeTrue
            # The deployed unpadded substance name is normalized into the (padded) matrix set.
            $gk.VariableNames.Contains('NeoIPC Surveillance end Antibiotic substance 1 - current event value') | Should -BeTrue
            $gk.RuleNames.Contains('NeoIPC BSI Pathogen 1 - set 3GCR') | Should -BeTrue
            $gk.RuleNames.Contains('NeoIPC BSI infection present') | Should -BeFalse
            # The retired aggregate is NOT a materialized matrix rule — it is tracked separately for exclusion.
            $gk.RuleNames.Contains('NeoIPC HAP - set pathogen attribute variables') | Should -BeFalse
            $gk.RetiredRuleNames.Contains('NeoIPC HAP - set pathogen attribute variables') | Should -BeTrue
            # RetiredRuleIds = in-package ids of RETIRED rules (their name-less actions drop by owning id);
            # GeneratedRuleIds = ALL generated rule ids (matrix + retired) for the classified-diff gate's selection.
            @($gk.RetiredRuleIds | Sort-Object) | Should -Be @('rlHapAggr01')
            @($gk.GeneratedRuleIds | Sort-Object) | Should -Be @('rlHapAggr01', 'rlSet3gcr01', 'rlSubHide01', 'rlWhenEmp01')
        }
        It 'Test-NeoIPCMetadataGeneratedExcluded excludes only retired rules + the antibiotic option-domain; matrix families are materialized' {
            $gk = Get-NeoIPCMetadataGeneratedKeys -Package (ConvertFrom-NeoIPCMetadataJsonText -Json ($script:genPkg | ConvertTo-Json -Depth 40))
            # Matrix DEs / PRVs / rules / actions are MATERIALIZED -> NOT excluded.
            Test-NeoIPCMetadataGeneratedExcluded -Type 'dataElements' -Object ([ordered]@{ code = 'NEOIPC_BSI_PATHOGEN_1' }) -GeneratedKeys $gk | Should -BeFalse
            Test-NeoIPCMetadataGeneratedExcluded -Type 'programRuleVariables' -Object ([ordered]@{ name = 'NeoIPC Surveillance end Antibiotic substance 1 - current event value' }) -GeneratedKeys $gk | Should -BeFalse
            Test-NeoIPCMetadataGeneratedExcluded -Type 'programRules' -Object ([ordered]@{ name = 'NeoIPC BSI Pathogen 1 - when empty' }) -GeneratedKeys $gk | Should -BeFalse
            Test-NeoIPCMetadataGeneratedExcluded -Type 'programRuleActions' -Object ([ordered]@{ programRule = [ordered]@{ id = 'rlSet3gcr01' } }) -GeneratedKeys $gk | Should -BeFalse
            # The retired aggregate rule + its actions ARE excluded WHILE ACTIVE (superseded; not in the to-be
            # directory).
            Test-NeoIPCMetadataGeneratedExcluded -Type 'programRules' -Object ([ordered]@{ name = 'NeoIPC HAP - set pathogen attribute variables' }) -GeneratedKeys $gk | Should -BeTrue
            # An INERT retired rule is NOT: the directory may carry the retirement's first write (condition
            # 'false', no actions — docs/metadata-deployment.md §5), and that row must ship so the deployment
            # lands it on the deployed rule's UID.
            Test-NeoIPCMetadataGeneratedExcluded -Type 'programRules' -Object ([ordered]@{ name = 'NeoIPC HAP - set pathogen attribute variables'; condition = 'false'; programRuleActions = @() }) -GeneratedKeys $gk | Should -BeFalse
            # ...and only that exact spelling is inert. A wrongly-cased 'False' is no false condition to DHIS2's
            # grammar, so the rule is neither the live rule nor the inert write: the predicate refuses it rather than
            # reading it as one state or the other.
            { Test-NeoIPCMetadataGeneratedExcluded -Type 'programRules' -Object ([ordered]@{ name = 'NeoIPC HAP - set pathogen attribute variables'; condition = 'False'; programRuleActions = @() }) -GeneratedKeys $gk } | Should -Throw "*restore the rule's live condition*"
            Test-NeoIPCMetadataGeneratedExcluded -Type 'programRuleActions' -Object ([ordered]@{ programRule = [ordered]@{ id = 'rlHapAggr01' } }) -GeneratedKeys $gk | Should -BeTrue
            Test-NeoIPCMetadataGeneratedExcluded -Type 'programRuleActions' -Object ([ordered]@{ programRule = [ordered]@{ id = 'rlBizInf001' } }) -GeneratedKeys $gk | Should -BeFalse
            # The antibiotic option-domain stays generated from the curation CSVs -> excluded by code shape.
            Test-NeoIPCMetadataGeneratedExcluded -Type 'optionGroups' -Object ([ordered]@{ code = 'J01AA' }) -GeneratedKeys $gk | Should -BeTrue
            Test-NeoIPCMetadataGeneratedExcluded -Type 'optionGroups' -Object ([ordered]@{ code = 'WHO_AWARE_WATCH' }) -GeneratedKeys $gk | Should -BeTrue
            Test-NeoIPCMetadataGeneratedExcluded -Type 'optionGroups' -Object ([ordered]@{ code = 'NEOIPC_OTHER_GROUP' }) -GeneratedKeys $gk | Should -BeFalse
            Test-NeoIPCMetadataGeneratedExcluded -Type 'optionGroupSets' -Object ([ordered]@{ code = 'ATC5' }) -GeneratedKeys $gk | Should -BeTrue
            Test-NeoIPCMetadataGeneratedExcluded -Type 'optionGroupSets' -Object ([ordered]@{ code = 'WHO_AWARE' }) -GeneratedKeys $gk | Should -BeTrue
        }
        It 'the exclusion predicate refuses a retired rule written inert but still carrying its actions' {
            # A miswritten retirement reads as active to every consumer: the generated paths would shed the
            # retirement write in silence and the directory would ship the row verbatim, so the deployment
            # re-creates its dead actions under the supposedly-inert rule. The predicate that decides the shed —
            # and, with it, every path that consults it — refuses the intermediate instead of reading it as one
            # state or the other.
            $gk = Get-NeoIPCMetadataGeneratedKeys -Package (ConvertFrom-NeoIPCMetadataJsonText -Json ($script:genPkg | ConvertTo-Json -Depth 40))
            { Test-NeoIPCMetadataGeneratedExcluded -Type 'programRules' -Object ([ordered]@{ name = 'NeoIPC HAP - set pathogen attribute variables'; condition = 'false'; programRuleActions = @([ordered]@{ id = 'acHapAggr01' }) }) -GeneratedKeys $gk } | Should -Throw '*written inert*still carries actions*remove its actions or restore its live condition*'
        }
        It 'the emit materializes the matrix families + business and drops only the retired aggregate' {
            $work = ConvertFrom-NeoIPCMetadataJsonText -Json ($script:genPkg | ConvertTo-Json -Depth 40)
            $rows = ConvertFrom-NeoIPCMetadataPackage -Package $work
            # All five DEs are kept (3 matrix + 2 business) — the matrix families are materialized, not dropped.
            # (Compare-Object asserts set equality, order-independent — Sort-Object is culture-aware.)
            (Compare-Object @($rows['dataElements'] | ForEach-Object { [string]$_['code'] }) @('NEOIPC_ADM_DATE', 'NEOIPC_BSI_NO_POS_CULTURE', 'NEOIPC_BSI_PATHOGEN_1', 'NEOIPC_BSI_PATHOGEN_1_3GCR', 'NEOIPC_SURVEILLANCE_END_AB_SUBST_01')) | Should -BeNullOrEmpty
            (Compare-Object @($rows['programRuleVariables'] | ForEach-Object { [string]$_['name'] }) @('NeoIPC BSI Pathogen 1 value', 'NeoIPC BSI Pathogen 1 may be 3GCR', 'NeoIPC Surveillance end Antibiotic substance 1 - current event value', 'NeoIPC BSI antibiotic treatment value')) | Should -BeNullOrEmpty
            # The retired aggregate is the only rule dropped (superseded); the three matrix rules + business stay.
            (Compare-Object @($rows['programRules'] | ForEach-Object { [string]$_['name'] }) @('NeoIPC BSI Pathogen 1 - set 3GCR', 'NeoIPC BSI Pathogen 1 - when empty', 'NeoIPC Surveillance end Antibiotic substance 1 - hide', 'NeoIPC BSI infection present')) | Should -BeNullOrEmpty
            # Its action drops with it; the four kept rules' actions remain.
            @($rows['programRuleActions'] | ForEach-Object { [string]$_['id'] }) | Should -Not -Contain 'acHapAggr01'
            (Compare-Object @($rows['programRuleActions'] | ForEach-Object { [string]$_['id'] }) @('acSet3gcr01', 'acWhenEmp01', 'acSubHide01', 'acBizInf001')) | Should -BeNullOrEmpty
        }
        It 'the emit materializes an INERT retired rule and still drops only its action' {
            # The retirement's first write: a directory carrying the aggregate made inert (condition 'false', no
            # actions) ships that row so the deployment lands it on the deployed rule's UID, while the dead action
            # the rule no longer lists is still dropped by owning-rule id.
            $pkg = [ordered]@{
                programRules = @(
                    [ordered]@{ id = 'rlHapAggr01'; name = 'NeoIPC HAP - set pathogen attribute variables'; condition = 'false'; programRuleActions = @() }   # inert retirement write
                    [ordered]@{ id = 'rlBizInf001'; name = 'NeoIPC BSI infection present'; condition = 'x'; programRuleActions = @([ordered]@{ id = 'acBizInf001' }) }
                )
                programRuleActions = @(
                    [ordered]@{ id = 'acHapAggr01'; programRuleActionType = 'ASSIGN'; programRule = [ordered]@{ id = 'rlHapAggr01' } }   # dead; rule is inert without it
                    [ordered]@{ id = 'acBizInf001'; programRuleActionType = 'SHOWWARNING'; programRule = [ordered]@{ id = 'rlBizInf001' } }
                )
            }
            $rows = ConvertFrom-NeoIPCMetadataPackage -Package (ConvertFrom-NeoIPCMetadataJsonText -Json ($pkg | ConvertTo-Json -Depth 40))
            @($rows['programRules'] | ForEach-Object { [string]$_['name'] }) | Should -Contain 'NeoIPC HAP - set pathogen attribute variables'
            @($rows['programRuleActions'] | ForEach-Object { [string]$_['id'] }) | Should -Not -Contain 'acHapAggr01'
            @($rows['programRuleActions'] | ForEach-Object { [string]$_['id'] }) | Should -Contain 'acBizInf001'
        }
        It 'the emit keeps an object whose UID is a case twin of a system default UID' {
            # The emit's default-UID skip is ordinal like the id indexes beside it: an object whose UID differs
            # from a default only in case is not that default (typedEquals, BaseIdentifiableObject.java:547-548),
            # and a folding skip would drop the row from the package in silence.
            $pkg = [ordered]@{
                programRules = @(
                    [ordered]@{ id = 'XYERKDKCEFK'; name = 'twin default rule'; condition = 'x'; programRuleActions = @() }
                )
            }
            $rows = ConvertFrom-NeoIPCMetadataPackage -Package (ConvertFrom-NeoIPCMetadataJsonText -Json ($pkg | ConvertTo-Json -Depth 40))
            @(@($rows['programRules']) | Where-Object { $_ -is [System.Collections.IDictionary] -and [string]$_['id'] -ceq 'XYERKDKCEFK' }).Count | Should -Be 1
        }
        It 'materializes a now-directory rule together with its hand-authored action' {
            # The BSI 'when set' rule bundles a hand-authored HIDEFIELD on NEOIPC_BSI_NO_POS_CULTURE alongside the
            # generated SETMANDATORYFIELD on _SOURCE. The rule is now a MATERIALIZED directory row, so BOTH actions
            # (and both DEs) are emitted with it — including the hand-authored one. (The export-independence / BSI
            # step later promotes that hand-authored action to its own stand-alone directory rule.)
            $pkg = [ordered]@{
                dataElements = @(
                    [ordered]@{ id = 'deBsiSrc001'; code = 'NEOIPC_BSI_PATHOGEN_1_SOURCE'; name = 'src'; valueType = 'INTEGER_POSITIVE' }          # matrix
                    [ordered]@{ id = 'deNoPosCul1'; code = 'NEOIPC_BSI_NO_POS_CULTURE'; name = 'no positive culture'; valueType = 'TRUE_ONLY' }       # business
                )
                programRules = @(
                    [ordered]@{ id = 'rlWhenSet01'; name = 'NeoIPC BSI Pathogen 1 - when set'; condition = 'd2:hasValue(#{x})'; programRuleActions = @([ordered]@{ id = 'acSrcMand01' }, [ordered]@{ id = 'acNoPosHid1' }) }
                )
                programRuleActions = @(
                    [ordered]@{ id = 'acSrcMand01'; programRuleActionType = 'SETMANDATORYFIELD'; programRule = [ordered]@{ id = 'rlWhenSet01' }; dataElement = [ordered]@{ id = 'deBsiSrc001' } }
                    [ordered]@{ id = 'acNoPosHid1'; programRuleActionType = 'HIDEFIELD'; programRule = [ordered]@{ id = 'rlWhenSet01' }; dataElement = [ordered]@{ id = 'deNoPosCul1' } }
                )
            }
            $rows = ConvertFrom-NeoIPCMetadataPackage -Package (ConvertFrom-NeoIPCMetadataJsonText -Json ($pkg | ConvertTo-Json -Depth 40))
            @($rows['programRules'] | ForEach-Object { [string]$_['name'] }) | Should -Be @('NeoIPC BSI Pathogen 1 - when set')
            @($rows['programRuleActions'] | ForEach-Object { [string]$_['id'] } | Sort-Object) | Should -Be @('acNoPosHid1', 'acSrcMand01')
            @($rows['dataElements'] | ForEach-Object { [string]$_['code'] } | Sort-Object) | Should -Be @('NEOIPC_BSI_NO_POS_CULTURE', 'NEOIPC_BSI_PATHOGEN_1_SOURCE')
        }
        It 'the comparator round-trips the materialized matrix families and skips the retired aggregate (both directions)' {
            $baseline = ConvertFrom-NeoIPCMetadataJsonText -Json ($script:genPkg | ConvertTo-Json -Depth 40)
            $work     = ConvertFrom-NeoIPCMetadataJsonText -Json ($script:genPkg | ConvertTo-Json -Depth 40)
            $rebuilt  = ConvertTo-NeoIPCMetadataPackage -Rows (ConvertFrom-NeoIPCMetadataPackage -Package $work)
            # The matrix families are materialized, so they survive emit->rebuild and compare equal; the retired
            # aggregate is dropped from $rebuilt, and the comparator keeps it out via RetiredRuleIds on BOTH sides.
            @(Compare-NeoIPCMetadataCore -Reference $baseline -Difference $rebuilt).Count | Should -Be 0
            # Reversed sides: the retired rule + its action live only on the Reference here, guarding the
            # RetiredRuleIds .UnionWith (without it they would surface as spurious Removed).
            @(Compare-NeoIPCMetadataCore -Reference $rebuilt -Difference $baseline).Count | Should -Be 0
        }
        It 'the comparator holds the retired rule out while one side carries it active (live export side vs inert directory side)' {
            # Rule 1 of the comparator header: the export carries the rule active with its dead actions, the
            # directory carries it inert on the deployed UID without them. The active side holds the name out
            # against this legitimate inert opposite, so the pair is equal — the retirement's asymmetry is a
            # known non-difference.
            $live  = ConvertFrom-NeoIPCMetadataJsonText -Json ($script:genPkg | ConvertTo-Json -Depth 40)
            $inert = ConvertFrom-NeoIPCMetadataJsonText -Json ($script:genPkg | ConvertTo-Json -Depth 40)
            $r = @($inert['programRules']) | Where-Object { [string]$_['id'] -eq 'rlHapAggr01' }
            $r['id'] = 'aWPufeaxUBf'; $r['condition'] = 'false'; $r['programRuleActions'] = @()
            $inert['programRuleActions'] = @(@($inert['programRuleActions']) | Where-Object { [string]$_['id'] -ne 'acHapAggr01' })
            @(Compare-NeoIPCMetadataCore -Reference $live -Difference $inert).Count | Should -Be 0
            @(Compare-NeoIPCMetadataCore -Reference $inert -Difference $live).Count | Should -Be 0
        }
        It 'the comparator compares the retired rule when BOTH sides carry it inert' {
            # Rule 2 of the comparator header: two directory sides that each carry the retirement's inert write are
            # compared, matched by name. Identical inert copies are equal; two inert copies that differ surface as
            # exactly one Changed — this is where a dropped or edited inert condition would hide, so it cannot.
            function New-InertPkg {
                $p = ConvertFrom-NeoIPCMetadataJsonText -Json ($script:genPkg | ConvertTo-Json -Depth 40)
                $r = @($p['programRules']) | Where-Object { [string]$_['id'] -eq 'rlHapAggr01' }
                $r['id'] = 'aWPufeaxUBf'; $r['condition'] = 'false'; $r['programRuleActions'] = @()
                $p['programRuleActions'] = @(@($p['programRuleActions']) | Where-Object { [string]$_['id'] -ne 'acHapAggr01' })
                $p
            }
            $a = New-InertPkg
            $b = New-InertPkg
            @(Compare-NeoIPCMetadataCore -Reference $a -Difference $b).Count | Should -Be 0
            # Drift in the shipped row while it stays inert on both sides: the two inert copies differ in one
            # field, so the both-inert compare sees the pair is not identical and flags exactly one Changed. The
            # row stays inert (condition 'false') on both sides — a differing field is compared, proving the
            # inert copies are not blindly skipped.
            $c = New-InertPkg
            (@($c['programRules']) | Where-Object { [string]$_['id'] -eq 'aWPufeaxUBf' })['description'] = 'drifted'
            @(Compare-NeoIPCMetadataCore -Reference $a -Difference $c | Where-Object { $_.Kind -eq 'Changed' }).Count | Should -Be 1
        }
        It 'the comparator reports a shipped inert retired row under a UID that is not the deployed one' {
            # A UID drift leaves the inert shape — an inert write sits on the deployed UID — so rule 3 reports the
            # miswritten copy opposite the inert one, the one Changed an id-keyed pairing would bury in Added and
            # Removed.
            function New-InertPkg {
                $p = ConvertFrom-NeoIPCMetadataJsonText -Json ($script:genPkg | ConvertTo-Json -Depth 40)
                $r = @($p['programRules']) | Where-Object { [string]$_['id'] -eq 'rlHapAggr01' }
                $r['id'] = 'aWPufeaxUBf'; $r['condition'] = 'false'; $r['programRuleActions'] = @()
                $p['programRuleActions'] = @(@($p['programRuleActions']) | Where-Object { [string]$_['id'] -ne 'acHapAggr01' })
                $p
            }
            $a = New-InertPkg
            $d = New-InertPkg
            (@($d['programRules']) | Where-Object { [string]$_['id'] -eq 'aWPufeaxUBf' })['id'] = 'rlHapAggr99'
            @(Compare-NeoIPCMetadataCore -Reference $a -Difference $d | Where-Object { $_.Kind -eq 'Changed' }).Count | Should -Be 1
            @(Compare-NeoIPCMetadataCore -Reference $d -Difference $a | Where-Object { $_.Kind -eq 'Changed' }).Count | Should -Be 1
        }
        It 'the comparator reports an object whose UID is a case twin of a system default UID' {
            # The four default-UID exclusions sit beside the ordinal id indexes and fold while those do not: a UID
            # that differs from a default only in case is not that default (typedEquals,
            # BaseIdentifiableObject.java:547-548), and the case-insensitive membership check silently drops such
            # an object from both sides — a real removal would go unreported.
            $empty = [ordered]@{ programRules = @() }
            $twin = [ordered]@{ programRules = @([ordered]@{ id = 'XYERKDKCEFK'; name = 'twin rule'; condition = 'x'; programRuleActions = @() }) }
            @(Compare-NeoIPCMetadataCore -Reference $empty -Difference $twin | Where-Object { $_.Id -eq 'XYERKDKCEFK' }).Count | Should -Be 1
            @(Compare-NeoIPCMetadataCore -Reference $twin -Difference $empty | Where-Object { $_.Id -eq 'XYERKDKCEFK' }).Count | Should -Be 1
        }
        It 'the comparator reports a shipped inert retired rule that the other side lost' {
            # Rule 3 of the comparator header against a side that simply dropped the row: an inert copy opposite
            # anything that is not the live rule is a difference, so the retirement write cannot vanish from a
            # package in silence.
            function New-InertPkg {
                $p = ConvertFrom-NeoIPCMetadataJsonText -Json ($script:genPkg | ConvertTo-Json -Depth 40)
                $r = @($p['programRules']) | Where-Object { [string]$_['id'] -eq 'rlHapAggr01' }
                $r['id'] = 'aWPufeaxUBf'; $r['condition'] = 'false'; $r['programRuleActions'] = @()
                $p['programRuleActions'] = @(@($p['programRuleActions']) | Where-Object { [string]$_['id'] -ne 'acHapAggr01' })
                $p
            }
            $a = New-InertPkg
            $lost = New-InertPkg
            $lost['programRules'] = @(@($lost['programRules']) | Where-Object { [string]$_['id'] -ne 'aWPufeaxUBf' })
            @(Compare-NeoIPCMetadataCore -Reference $a -Difference $lost | Where-Object { $_.Kind -eq 'Removed' -and $_.Id -eq 'aWPufeaxUBf' }).Count | Should -Be 1
            @(Compare-NeoIPCMetadataCore -Reference $lost -Difference $a | Where-Object { $_.Kind -eq 'Added' -and $_.Id -eq 'aWPufeaxUBf' }).Count | Should -Be 1
        }
        It 'the comparator reports a shipped inert retired rule the other side un-inerted' {
            # Rule 3 again, against a side that broke the row rather than losing it: a wrongly-cased condition is
            # no inert write either, so it is compared, not held out — and here it differs.
            function New-InertPkg {
                $p = ConvertFrom-NeoIPCMetadataJsonText -Json ($script:genPkg | ConvertTo-Json -Depth 40)
                $r = @($p['programRules']) | Where-Object { [string]$_['id'] -eq 'rlHapAggr01' }
                $r['id'] = 'aWPufeaxUBf'; $r['condition'] = 'false'; $r['programRuleActions'] = @()
                $p['programRuleActions'] = @(@($p['programRuleActions']) | Where-Object { [string]$_['id'] -ne 'acHapAggr01' })
                $p
            }
            $a = New-InertPkg
            $broke = New-InertPkg
            (@($broke['programRules']) | Where-Object { [string]$_['id'] -eq 'aWPufeaxUBf' })['condition'] = 'False'
            @(Compare-NeoIPCMetadataCore -Reference $a -Difference $broke | Where-Object { $_.Kind -eq 'Changed' }).Count | Should -Be 1
            # ...and the row written 'true' is the live rule, the retirement's legitimate opposite shape: held out,
            # not a difference.
            $live = New-InertPkg
            (@($live['programRules']) | Where-Object { [string]$_['id'] -eq 'aWPufeaxUBf' })['condition'] = 'true'
            @(Compare-NeoIPCMetadataCore -Reference $a -Difference $live).Count | Should -Be 0
            # ...and the side whose rule row reads as a finished inert write while an action object on that same
            # side still names it is un-inerted too: the row alone hides the action, so the side is judged by its
            # full state and the action surfaces against the clean copy.
            $dirty = New-InertPkg
            $dirty['programRuleActions'] = @(@($dirty['programRuleActions']) + [ordered]@{ id = 'acHapAggr01'; programRule = [ordered]@{ id = 'aWPufeaxUBf' }; programRuleActionType = 'ASSIGN' })
            @(Compare-NeoIPCMetadataCore -Reference $a -Difference $dirty).Count | Should -Be 1
            @(Compare-NeoIPCMetadataCore -Reference $dirty -Difference $a).Count | Should -Be 1
        }
        It 'the comparator reports a half-done inerting whose row id drifted beside an orphan action' {
            # The rule row carries a drifted id, so it is no write on the deployed rule and miswritten on the UID
            # alone, while an action row names the id the opposite side still carries ACTIVE. Rule 1 holds an
            # active copy out only against an inert or absent opposite, so the row pair is compared, and the
            # shed reaches only actions under an owner this side carries ACTIVE, so the orphan survives on its
            # side where the opposite side, holding the rule live, sheds its own.
            function New-DriftedPkg {
                $p = ConvertFrom-NeoIPCMetadataJsonText -Json ($script:genPkg | ConvertTo-Json -Depth 40)
                $r = @($p['programRules']) | Where-Object { [string]$_['id'] -eq 'rlHapAggr01' }
                $r['id'] = 'rlHapAggr99'; $r['condition'] = 'false'; $r['programRuleActions'] = @()
                $kept = @(@($p['programRuleActions']) | Where-Object { [string]$_['id'] -ne 'acHapAggr01' })
                $p['programRuleActions'] = @($kept + [ordered]@{ id = 'acHapAggr01'; programRule = [ordered]@{ id = 'rlHapAggr01' }; programRuleActionType = 'ASSIGN' })
                $p
            }
            $live = ConvertFrom-NeoIPCMetadataJsonText -Json ($script:genPkg | ConvertTo-Json -Depth 40)
            $drifted = New-DriftedPkg
            @(Compare-NeoIPCMetadataCore -Reference $live -Difference $drifted | Where-Object { $_.Kind -eq 'Changed' }).Count | Should -Be 1
            @(Compare-NeoIPCMetadataCore -Reference $live -Difference $drifted | Where-Object { $_.Kind -eq 'Added' }).Count | Should -Be 1
            @(Compare-NeoIPCMetadataCore -Reference $drifted -Difference $live | Where-Object { $_.Kind -eq 'Changed' }).Count | Should -Be 1
            @(Compare-NeoIPCMetadataCore -Reference $drifted -Difference $live | Where-Object { $_.Kind -eq 'Removed' }).Count | Should -Be 1
            @(Compare-NeoIPCMetadataCore -Reference $live -Difference $drifted).Count | Should -Be 2
            @(Compare-NeoIPCMetadataCore -Reference $drifted -Difference $live).Count | Should -Be 2
        }
        It 'the comparator reports the retired rule written inert under a UID that is not the deployed one' {
            # A 'false' row whose id differs from the deployed UID other than in case is no write ON the deployed
            # rule: the package would build and fail whole at deployment as E4057. It is miswritten, and the
            # active opposite holds the name out only against its legitimate inert or absent shape: the pair
            # differs even with no orphan action left to catch it.
            $live = ConvertFrom-NeoIPCMetadataJsonText -Json ($script:genPkg | ConvertTo-Json -Depth 40)
            $uidOnly = ConvertFrom-NeoIPCMetadataJsonText -Json ($script:genPkg | ConvertTo-Json -Depth 40)
            $u = @($uidOnly['programRules']) | Where-Object { [string]$_['id'] -eq 'rlHapAggr01' }
            $u['id'] = 'rlHapAggr99'; $u['condition'] = 'false'; $u['programRuleActions'] = @()
            $uidOnly['programRuleActions'] = @(@($uidOnly['programRuleActions']) | Where-Object { [string]$_['id'] -ne 'acHapAggr01' })
            @(Compare-NeoIPCMetadataCore -Reference $live -Difference $uidOnly).Count | Should -Be 1
            @(Compare-NeoIPCMetadataCore -Reference $uidOnly -Difference $live).Count | Should -Be 1
            # ...and the comparison is ordinal here, unlike the deployment hook's: a case variant of the deployed
            # UID is miswritten too, and the hook compares UIDs ignoring case and never catches that row, so only
            # this comparison and the read refuse it.
            $caseVariant = ConvertFrom-NeoIPCMetadataJsonText -Json ($script:genPkg | ConvertTo-Json -Depth 40)
            $cv = @($caseVariant['programRules']) | Where-Object { [string]$_['id'] -eq 'rlHapAggr01' }
            $cv['id'] = 'AwpufeaxUBf'; $cv['condition'] = 'false'; $cv['programRuleActions'] = @()
            $caseVariant['programRuleActions'] = @(@($caseVariant['programRuleActions']) | Where-Object { [string]$_['id'] -ne 'acHapAggr01' })
            @(Compare-NeoIPCMetadataCore -Reference $live -Difference $caseVariant).Count | Should -Be 1
            @(Compare-NeoIPCMetadataCore -Reference $caseVariant -Difference $live).Count | Should -Be 1
        }
        It 'the comparator refuses a side carrying two rows of the retired name' {
            # Two rows of the name are no retirement state: whichever one a name-keyed slot kept, the other would
            # vanish from the comparison — the directory read already refuses the shape, the comparator refuses
            # to silently pick one.
            function New-TwinPkg {
                $p = ConvertFrom-NeoIPCMetadataJsonText -Json ($script:genPkg | ConvertTo-Json -Depth 40)
                $r = @($p['programRules']) | Where-Object { [string]$_['id'] -eq 'rlHapAggr01' }
                $r['condition'] = 'false'; $r['programRuleActions'] = @()
                $p['programRules'] = @(@($p['programRules']) + [ordered]@{ id = 'rlHapAggrTwin'; name = 'NeoIPC HAP - set pathogen attribute variables'; condition = 'true'; programRuleActions = @() })
                $p
            }
            $twin = New-TwinPkg
            $other = ConvertFrom-NeoIPCMetadataJsonText -Json ($script:genPkg | ConvertTo-Json -Depth 40)
            { Compare-NeoIPCMetadataCore -Reference $other -Difference $twin } | Should -Throw '*two program rule rows of the retired name*'
            { Compare-NeoIPCMetadataCore -Reference $twin -Difference $other } | Should -Throw '*two program rule rows of the retired name*'
        }
        It 'the emitted inert retired rule keeps its false condition and empty actions through a round trip' {
            # The property the comparator's active-side hold-out could otherwise mask: the inert row's own condition and
            # empty actions survive emit AND rebuild, so the object the deployment reads is still inert. A lost
            # condition cell would turn it back into an excluded active rule, so it is pinned on the rebuilt
            # package object (the deployment's input), not the flat cell string.
            $pkg = [ordered]@{
                programRules = @(
                    [ordered]@{ id = 'rlHapAggr01'; name = 'NeoIPC HAP - set pathogen attribute variables'; condition = 'false'; programRuleActions = @() }   # inert retirement write
                    [ordered]@{ id = 'rlBizInf001'; name = 'NeoIPC BSI infection present'; condition = 'x'; programRuleActions = @([ordered]@{ id = 'acBizInf001' }) }
                )
                programRuleActions = @(
                    [ordered]@{ id = 'acHapAggr01'; programRuleActionType = 'ASSIGN'; programRule = [ordered]@{ id = 'rlHapAggr01' } }   # dead; rule is inert without it
                    [ordered]@{ id = 'acBizInf001'; programRuleActionType = 'SHOWWARNING'; programRule = [ordered]@{ id = 'rlBizInf001' } }
                )
            }
            $rows = ConvertFrom-NeoIPCMetadataPackage -Package (ConvertFrom-NeoIPCMetadataJsonText -Json ($pkg | ConvertTo-Json -Depth 40))
            $rebuilt = ConvertTo-NeoIPCMetadataPackage -Rows $rows
            $inert = @(@($rebuilt['programRules']) | Where-Object { [string]$_['id'] -eq 'rlHapAggr01' })
            (@($inert).Count) | Should -Be 1                                        # the inert row survives emit (is not re-excluded)
            ([string]$inert[0]['condition']) | Should -BeExactly 'false'           # survives to the deployment's exact lowercase spelling
            (Test-NeoIPCDeployInertRule -Rule $inert[0]) | Should -BeTrue          # what the deployment reads is inert
        }
        It 'still flags a real change in a business rule' {
            $baseline = ConvertFrom-NeoIPCMetadataJsonText -Json ($script:genPkg | ConvertTo-Json -Depth 40)
            $mutated  = ConvertFrom-NeoIPCMetadataJsonText -Json ($script:genPkg | ConvertTo-Json -Depth 40)
            $mutated['programRules'][4]['condition'] = 'CHANGED'   # rlBizInf001 — a kept business rule
            @(Compare-NeoIPCMetadataCore -Reference $baseline -Difference $mutated | Where-Object { $_.Kind -eq 'Changed' }).Count | Should -Be 1
        }
    }

    Describe 'CSV file I/O (RFC 4180 + UTF-8/no-BOM/LF)' {
        It 'round-trips cells with comma, quote, embedded newline, and leading whitespace' {
            $cols = @('id', 'name', 'description')
            $rows = @(
                [ordered]@{ id = 'a1'; name = 'plain'; description = 'has, comma' }
                [ordered]@{ id = 'a2'; name = 'has "quote"'; description = "line1`nline2" }
                [ordered]@{ id = 'a3'; name = ' leading space'; description = '' }
            )
            $csv = Join-Path $TestDrive 'io.csv'
            Write-NeoIPCMetadataCsv -Path $csv -Columns $cols -Rows $rows
            $back = Read-NeoIPCMetadataCsv -Path $csv
            @($back).Count | Should -Be 3
            $back[0]['description'] | Should -BeExactly 'has, comma'
            $back[1]['name'] | Should -BeExactly 'has "quote"'
            $back[1]['description'] | Should -BeExactly "line1`nline2"
            $back[2]['name'] | Should -BeExactly ' leading space'
            $back[2]['description'] | Should -BeExactly ''
        }
        It 'normalizes CRLF *inside* a cell, so the file cannot come out mixed' {
            # Pinning the row terminator is not enough: a multi-line DHIS2 description entered on Windows
            # arrives as CRLF and lands inside the quoted field, giving LF row endings with CRLF within a
            # cell — a mixed file, which is the state this project treats as corrupt. The whole-file
            # assertion below would not catch it, because it only inspects a row with no embedded newline.
            $csv = Join-Path $TestDrive 'mixed.csv'
            Write-NeoIPCMetadataCsv -Path $csv -Columns @('id', 'description') -Rows @(
                [ordered]@{ id = 'm1'; description = "line1`r`nline2`r`nline3" })
            $bytes = [System.IO.File]::ReadAllBytes($csv)
            ($bytes -contains 0x0D) | Should -BeFalse   # not one CR anywhere, embedded or terminating
            # @() is load-bearing: with a single data row the reader returns a bare hashtable, so [0] would
            # be a KEY lookup for 0 and silently yield $null rather than the first row.
            @(Read-NeoIPCMetadataCsv -Path $csv)[0]['description'] | Should -BeExactly "line1`nline2`nline3"
        }
        It 'writes UTF-8 with no BOM and LF line endings' {
            $csv = Join-Path $TestDrive 'enc.csv'
            Write-NeoIPCMetadataCsv -Path $csv -Columns @('id', 'name') -Rows @([ordered]@{ id = 'x'; name = 'y' })
            $bytes = [System.IO.File]::ReadAllBytes($csv)
            ($bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) | Should -BeFalse
            ($bytes -contains 0x0D) | Should -BeFalse   # no CR
            ($bytes -contains 0x0A) | Should -BeTrue    # has LF
        }

        # The two cases below cover the READ side against non-conforming input. They exist because the
        # fixture writers in this suite are pinned to LF: before that, a Windows developer run happened
        # to feed CRLF fixtures to every reader while CI fed LF, so the CRLF path was covered by
        # accident and would have vanished silently the first time anyone normalized the fixtures.
        # These construct the bytes deliberately with WriteAllText rather than via Set-TestFileContent,
        # which normalizes — writing them through the helper would defeat the point.
        It 'reads a CRLF-terminated CSV identically to the LF form' {
            $body = "id,name,note`na1,plain,x`na2,`"has, comma`",y`n"
            $lfPath   = Join-Path $TestDrive 'read-lf.csv'
            $crlfPath = Join-Path $TestDrive 'read-crlf.csv'
            [System.IO.File]::WriteAllText($lfPath, $body, [System.Text.UTF8Encoding]::new($false))
            [System.IO.File]::WriteAllText($crlfPath, ($body -replace "`n", "`r`n"), [System.Text.UTF8Encoding]::new($false))

            $fromLf   = @(Read-NeoIPCMetadataCsv -Path $lfPath)
            $fromCrlf = @(Read-NeoIPCMetadataCsv -Path $crlfPath)

            $fromCrlf.Count | Should -Be $fromLf.Count
            ($fromCrlf | ConvertTo-Json -Depth 5) | Should -BeExactly ($fromLf | ConvertTo-Json -Depth 5)
            $fromCrlf[1]['name'] | Should -BeExactly 'has, comma'
        }

        It 'reads a BOM-prefixed CSV identically, leaving the first column name unmangled' {
            # Read-NeoIPCMetadataCsv's comment claims Import-Csv is BOM-transparent; assert it, because
            # if it were not, the BOM would land inside the first header cell and every lookup by that
            # column name would silently return nothing.
            $body = "id,name`na1,plain`na2,second`n"
            $plainPath = Join-Path $TestDrive 'read-plain.csv'
            $bomPath   = Join-Path $TestDrive 'read-bom.csv'
            [System.IO.File]::WriteAllText($plainPath, $body, [System.Text.UTF8Encoding]::new($false))
            [System.IO.File]::WriteAllText($bomPath, $body, [System.Text.UTF8Encoding]::new($true))

            # @() because a single-row read unrolls to a bare row object rather than a one-element list,
            # and indexing that by [0] would look up the key "0" and quietly yield $null.
            $fromBom   = @(Read-NeoIPCMetadataCsv -Path $bomPath)
            $fromPlain = @(Read-NeoIPCMetadataCsv -Path $plainPath)

            ($fromBom | ConvertTo-Json -Depth 5) | Should -BeExactly ($fromPlain | ConvertTo-Json -Depth 5)
            $fromBom[0]['id'] | Should -BeExactly 'a1'   # lookup by the first column name still resolves
            $firstKey = @($fromBom[0].Keys | Select-Object -First 1)[0]
            $firstKey | Should -BeExactly 'id'
        }
    }

    Describe 'Per-expression text-file externalization (directory layout)' {
        BeforeAll {
            function New-ExprRows {
                [ordered]@{
                    programRules       = @(
                        [ordered]@{ id = 'Rule1111111'; code = 'NEOIPC_BSI_AGENT_1_SET_3GCR'; name = 'NeoIPC BSI - set 3GCR'; condition = 'd2:hasValue(#{x})' },
                        [ordered]@{ id = 'Rule2222222'; code = 'NEOIPC_TEST_RULE_2'; name = 'A/B rule'; condition = "#{a}`n&& #{b}" }   # multi-line; the slash in the NAME no longer matters (folder is the code)
                    )
                    programRuleActions = @(
                        [ordered]@{ id = 'Act11111111'; programRuleActionType = 'ASSIGN'; programRule = 'Rule1111111'; data = "d2:concatenate(#{x},`n'y')" },
                        [ordered]@{ id = 'Act22222222'; programRuleActionType = 'HIDEFIELD'; programRule = 'Rule1111111'; data = '' },
                        [ordered]@{ id = 'Act33333333'; programRuleActionType = 'SHOWERROR'; programRule = 'Rule2222222'; data = '1 > 0'; content = 'msg' }
                    )
                    programIndicators  = @([ordered]@{ id = 'PI111111111'; code = 'NEOIPC_TEST_PI'; expression = '#{a.b}'; filter = '#{c} > 0' })
                    validationRules    = @([ordered]@{ id = 'VR111111111'; leftSide_expression = 'I{x}'; rightSide_expression = '' })   # code-less -> keyed by UID (the placeholder-VR fallback)
                }
            }
        }
        BeforeEach {
            $script:exprDir = Join-Path $TestDrive ('expr-' + [System.IO.Path]::GetRandomFileName())
            New-Item -ItemType Directory -Path $script:exprDir -Force | Out-Null
        }

        It 'eligibility: condition always; data only for the expression-bearing action types' {
            (Test-NeoIPCMetadataExpressionColumn -Type 'programRules' -Column 'condition' -ActionType $null) | Should -BeTrue
            (Test-NeoIPCMetadataExpressionColumn -Type 'programRuleActions' -Column 'data' -ActionType 'ASSIGN') | Should -BeTrue
            (Test-NeoIPCMetadataExpressionColumn -Type 'programRuleActions' -Column 'data' -ActionType 'SHOWERROR') | Should -BeTrue
            (Test-NeoIPCMetadataExpressionColumn -Type 'programRuleActions' -Column 'data' -ActionType 'HIDEFIELD') | Should -BeFalse
            (Test-NeoIPCMetadataExpressionColumn -Type 'programRuleActions' -Column 'data' -ActionType 'SENDMESSAGE') | Should -BeFalse
            (Test-NeoIPCMetadataExpressionColumn -Type 'programRules' -Column 'name' -ActionType $null) | Should -BeFalse
        }
        It 'rule-segment map keys by code, falling back to the id for a code-less rule' {
            $map = Get-NeoIPCMetadataExpressionRuleSegmentMap -RuleRows @(
                [ordered]@{ id = 'R1'; code = 'NEOIPC_BSI_AGENT_1_SET_3GCR'; name = 'ignored name/with slash' },
                [ordered]@{ id = 'R2coded001'; name = 'no code here' })
            $map['R1'] | Should -BeExactly 'NEOIPC_BSI_AGENT_1_SET_3GCR'   # code, not the sanitized name
            $map['R2coded001'] | Should -BeExactly 'R2coded001'            # code-less -> the id
        }
        It 'rule-segment map fails loud on a path-unsafe segment' {
            $rows = @([ordered]@{ id = 'R1'; code = 'NEOIPC_BAD CODE' })   # space -> not path-safe
            { Get-NeoIPCMetadataExpressionRuleSegmentMap -RuleRows $rows } | Should -Throw '*path-unsafe*'
        }
        It 'writes per-rule co-located files (condition + the rule''s action data) and references in the cells' {
            $rows = New-ExprRows
            Write-NeoIPCMetadataExpressionFiles -Rows $rows -Directory $script:exprDir
            @($rows['programRules'])[0]['condition'] | Should -BeExactly 'expressions/programRules/NEOIPC_BSI_AGENT_1_SET_3GCR/condition.dhis2'
            (Test-Path -LiteralPath (Join-Path $script:exprDir 'expressions/programRules/NEOIPC_BSI_AGENT_1_SET_3GCR/condition.dhis2')) | Should -BeTrue
            # the rule's ASSIGN action data co-locates under the SAME (code-named) rule folder, keyed by its own UID
            @($rows['programRuleActions'])[0]['data'] | Should -BeExactly 'expressions/programRules/NEOIPC_BSI_AGENT_1_SET_3GCR/Act11111111.data.dhis2'
            # rule 2's folder is its CODE; the slash in its name is irrelevant
            @($rows['programRules'])[1]['condition'] | Should -BeExactly 'expressions/programRules/NEOIPC_TEST_RULE_2/condition.dhis2'
            # program indicators key by code; validation rules stay flat per-type (the code-less placeholder keys by UID)
            @($rows['programIndicators'])[0]['expression'] | Should -BeExactly 'expressions/programIndicators/NEOIPC_TEST_PI.expression.dhis2'
            @($rows['programIndicators'])[0]['filter'] | Should -BeExactly 'expressions/programIndicators/NEOIPC_TEST_PI.filter.dhis2'
            @($rows['validationRules'])[0]['leftSide_expression'] | Should -BeExactly 'expressions/validationRules/VR111111111.leftSide_expression.dhis2'
        }
        It 'leaves a non-eligible action''s data inline (HIDEFIELD), and an empty value untouched' {
            $rows = New-ExprRows
            @($rows['programRuleActions'])[1]['data'] = '#{cond}'   # a (hypothetical) inline condition on a HIDEFIELD
            Write-NeoIPCMetadataExpressionFiles -Rows $rows -Directory $script:exprDir
            @($rows['programRuleActions'])[1]['data'] | Should -BeExactly '#{cond}'                   # NOT externalized
            @($rows['validationRules'])[0]['rightSide_expression'] | Should -BeExactly ''             # empty -> no file
        }
        It 'round-trips verbatim through write+read (multi-line preserved)' {
            $rows = New-ExprRows
            $origCond = @($rows['programRules'])[1]['condition']
            $origData = @($rows['programRuleActions'])[0]['data']
            Write-NeoIPCMetadataExpressionFiles -Rows $rows -Directory $script:exprDir
            Read-NeoIPCMetadataExpressionFiles -Rows $rows -Directory $script:exprDir
            @($rows['programRules'])[1]['condition'] | Should -BeExactly $origCond
            @($rows['programRuleActions'])[0]['data'] | Should -BeExactly $origData
        }
        It 'writes conforming text: no trailing whitespace, exactly one closing newline' {
            # Pins the convention the 707 committed expression files were normalized to. Without this the
            # generator could quietly revert to writing verbatim bytes, and the only symptom would be an
            # .editorconfig carve-out reappearing to accommodate it.
            $rows = New-ExprRows
            @($rows['programRules'])[0]['condition'] = "d2:hasValue(#{x})   `t "   # trailing space + tab
            Write-NeoIPCMetadataExpressionFiles -Rows $rows -Directory $script:exprDir
            $file = Join-Path $script:exprDir 'expressions/programRules/NEOIPC_BSI_AGENT_1_SET_3GCR/condition.dhis2'
            $bytes = [System.IO.File]::ReadAllText($file)
            $bytes | Should -BeExactly "d2:hasValue(#{x})`n"
            $bytes | Should -Not -Match '[ \t]\n'          # no whitespace before the newline
            $bytes | Should -Not -Match "`n`n$"            # exactly one, not a blank line
        }
        It 'round-trip is idempotent: trailing whitespace is normalized away, everything else survives' {
            # The safety argument for trimming rests on these preservation properties, so they are asserted
            # rather than asserted-about: leading whitespace and interior newlines must be untouched, and a
            # second write+read must not drift further.
            $rows = New-ExprRows
            @($rows['programRules'])[1]['condition'] = "  #{a}`n&& #{b}  `n"   # leading ws, interior LF, trailing ws
            Write-NeoIPCMetadataExpressionFiles -Rows $rows -Directory $script:exprDir
            Read-NeoIPCMetadataExpressionFiles -Rows $rows -Directory $script:exprDir
            $once = @($rows['programRules'])[1]['condition']
            $once | Should -BeExactly "  #{a}`n&& #{b}"    # leading kept, interior kept, trailing gone

            Write-NeoIPCMetadataExpressionFiles -Rows $rows -Directory $script:exprDir
            Read-NeoIPCMetadataExpressionFiles -Rows $rows -Directory $script:exprDir
            @($rows['programRules'])[1]['condition'] | Should -BeExactly $once   # second pass changes nothing
        }
        It 'read fails loud on a referenced-but-missing expression file' {
            $rows = [ordered]@{ programRules = @([ordered]@{ id = 'Rx'; condition = 'expressions/programRules/ghost/condition.dhis2' }) }
            { Read-NeoIPCMetadataExpressionFiles -Rows $rows -Directory $script:exprDir } | Should -Throw '*not found*'
        }
        It 'read leaves an inline (non-reference) expression untouched' {
            $rows = [ordered]@{ programRules = @([ordered]@{ id = 'Rx'; condition = 'd2:hasValue(#{x})' }) }
            Read-NeoIPCMetadataExpressionFiles -Rows $rows -Directory $script:exprDir
            @($rows['programRules'])[0]['condition'] | Should -BeExactly 'd2:hasValue(#{x})'
        }
        It 'rule-segment map skips a null/absent programRules collection (no crash) and returns an empty map' {
            (Get-NeoIPCMetadataExpressionRuleSegmentMap -RuleRows $null).Count | Should -Be 0
            # the production trigger: a $rows that omits programRules but carries another externalized type must not crash
            $rows = [ordered]@{ programIndicators = @([ordered]@{ id = 'PIonly00001'; expression = '#{a.b}' }) }
            { Write-NeoIPCMetadataExpressionFiles -Rows $rows -Directory $script:exprDir } | Should -Not -Throw
            @($rows['programIndicators'])[0]['expression'] | Should -BeExactly 'expressions/programIndicators/PIonly00001.expression.dhis2'
        }
        It 'wiring: ConvertFrom-/ConvertTo-NeoIPCMetadataJson externalize on emit and re-inline on read (end-to-end)' {
            $pkg = [ordered]@{
                userGroups         = @()
                programRules       = @(
                    [ordered]@{ id = 'IntgRule001'; code = 'NEOIPC_INTG_RULE_1'; name = 'Intg rule one'; program = [ordered]@{ id = 'ProgIntg001' }; condition = "d2:hasValue(#{v})`n&& true" }
                )
                programRuleActions = @(
                    [ordered]@{ id = 'IntgActA001'; programRuleActionType = 'ASSIGN'; programRule = [ordered]@{ id = 'IntgRule001' }; data = "d2:concatenate('a',`n'b')" }
                )
            }
            $jsonPath = Join-Path $script:exprDir 'intg.metadata.json'
            [System.IO.File]::WriteAllText($jsonPath, ($pkg | ConvertTo-Json -Depth 40), [System.Text.UTF8Encoding]::new($false))
            $outDir = Join-Path $script:exprDir 'intg-dir'
            # ConvertFrom-/ConvertTo-NeoIPCMetadataJson (re)initialize the module-global sharing-profile registry;
            # save + restore it so this integration test does not pollute the sharing state other Describes rely on.
            $savedSharing = $script:NeoIPCSharingProfiles
            try {
                ConvertFrom-NeoIPCMetadataJson -Path $jsonPath -OutputDirectory $outDir
                # emit hook: per-rule co-located files written; the CSV cell holds the reference, not the value
                (Test-Path -LiteralPath (Join-Path $outDir 'expressions/programRules/NEOIPC_INTG_RULE_1/condition.dhis2')) | Should -BeTrue
                (Test-Path -LiteralPath (Join-Path $outDir 'expressions/programRules/NEOIPC_INTG_RULE_1/IntgActA001.data.dhis2')) | Should -BeTrue
                @(Import-Csv -LiteralPath (Join-Path $outDir 'programRules.csv'))[0].condition | Should -Match '^expressions/programRules/'
                # read hook: the multi-line expression is re-inlined verbatim
                $back = (ConvertTo-NeoIPCMetadataJson -Path $outDir) | ConvertFrom-Json -AsHashtable
                (@($back['programRules'] | Where-Object { $_['id'] -eq 'IntgRule001' })[0]['condition']) | Should -BeExactly "d2:hasValue(#{v})`n&& true"
                (@($back['programRuleActions'] | Where-Object { $_['id'] -eq 'IntgActA001' })[0]['data']) | Should -BeExactly "d2:concatenate('a',`n'b')"
            }
            finally { $script:NeoIPCSharingProfiles = $savedSharing }
        }
    }

    Describe 'Orphan expression-file sweep (Remove-NeoIPCMetadataOrphanExpressionFiles)' {
        <#
            The sweep that runs after a FULL re-materialize (Update-NeoIPCGeneratedMetadataDirectory): it deletes every
            .dhis2 under expressions/ that no CSV cell names and prunes the directories that then stand empty, so an
            orphan of a dropped or renamed generated object surfaces as a git deletion. This Describe drives the helper
            directly on a hand-built common/ (a small CSV + files, with forward-slash references), which is the sweep's
            whole contract and needs no writer. The Update wiring — the real writer plus this sweep on a real tree — is
            a separate It in the 'Update-... (re-materialize orchestration)' Describe below, where the sweep's absence
            from the writer's file set makes an orphan survive when the sweep is not wired.
        #>
        BeforeAll {
            # Thin ShouldProcess harness: production passes Update-...'s own cmdlet as -CallerCmdlet so the caller's
            # -WhatIf / -Confirm govern removal. This reproduces that exact call through a cmdlet of its own, so the
            # harness's -WhatIf reaches the sweep the same way -WhatIf reaches it in Update-....
            function Invoke-SweepOrphanHarness {
                [CmdletBinding(SupportsShouldProcess)]
                param([Parameter(Mandatory)][string]$CommonDirectory)
                Remove-NeoIPCMetadataOrphanExpressionFiles -CommonDirectory $CommonDirectory -CallerCmdlet $PSCmdlet
            }
            # A synthetic common/ whose programRules.csv names only the referenced files; any other .dhis2 under
            # expressions/ is, by construction, an orphan. -Refs are the expressions/<...>.dhis2 paths the CSV names.
            function New-SweepCommonDir {
                param([string]$Dir, [string[]]$Refs = @())
                New-Item -ItemType Directory -Path $Dir -Force | Out-Null   # the base, even when -Refs is empty
                $expr = Join-Path $Dir 'expressions'
                foreach ($rel in $Refs) {
                    $abs = Join-Path $Dir ($rel -replace '/', [System.IO.Path]::DirectorySeparatorChar)
                    New-Item -ItemType Directory -Path (Split-Path -Parent $abs) -Force | Out-Null
                    Set-TestFileContent -LiteralPath $abs -Value '# expression' -NoNewline
                }
                $csvLines = @('id,condition')
                $i = 0
                foreach ($rel in $Refs) { $i++; $csvLines += "R$i,$rel" }
                Set-TestFileContent -LiteralPath (Join-Path $Dir 'programRules.csv') -Value ($csvLines -join "`n")
                $expr
            }
            function New-OrphanFile {
                param([string]$ExprRoot, [string]$Rel)
                $abs = Join-Path $ExprRoot ($Rel -replace '/', [System.IO.Path]::DirectorySeparatorChar)
                New-Item -ItemType Directory -Path (Split-Path -Parent $abs) -Force | Out-Null
                Set-TestFileContent -LiteralPath $abs -Value '# orphan' -NoNewline
                $abs
            }
        }

        It 'removes the .dhis2 no CSV names and prunes the directories it empties, bottom-up' {
            $dir = Join-Path $TestDrive 'sweep-basic'; $expr = New-SweepCommonDir -Dir $dir -Refs @('expressions/keep/A.dhis2')
            New-OrphanFile $expr 'gone/B.dhis2' | Out-Null                  # its own folder empties and goes
            New-OrphanFile $expr 'nest/deep/C.dhis2' | Out-Null             # a two-deep chain prunes bottom-up
            Invoke-SweepOrphanHarness -CommonDirectory $dir -Confirm:$false
            (Test-Path -LiteralPath (Join-Path $dir 'expressions/keep/A.dhis2')) | Should -BeTrue   # referenced stays
            (Test-Path -LiteralPath (Join-Path $dir 'expressions/gone/B.dhis2')) | Should -BeFalse
            (Test-Path -LiteralPath (Join-Path $dir 'expressions/gone')) | Should -BeFalse          # emptied dir pruned
            (Test-Path -LiteralPath (Join-Path $dir 'expressions/nest/deep')) | Should -BeFalse
            (Test-Path -LiteralPath (Join-Path $dir 'expressions/nest')) | Should -BeFalse          # parent now empty, pruned too
        }
        It 'fails closed and removes nothing when a CSV names a file absent from disk' {
            # A referenced-but-missing file means common/ is not the whole-directory state the sweep assumes; it must
            # refuse the WHOLE run rather than delete orphans against a reference set it cannot trust.
            $dir = Join-Path $TestDrive 'sweep-missing'; $expr = New-SweepCommonDir -Dir $dir -Refs @('expressions/keep/A.dhis2')
            $orphan = New-OrphanFile $expr 'gone/B.dhis2'
            Set-TestFileContent -LiteralPath (Join-Path $dir 'programRules.csv') -Value "id,condition`nR1,expressions/keep/A.dhis2`nR2,expressions/keep/ghost.dhis2"
            { Invoke-SweepOrphanHarness -CommonDirectory $dir -Confirm:$false } | Should -Throw '*not on disk*'
            (Test-Path -LiteralPath $orphan) | Should -BeTrue              # the run aborted before any removal
        }
        It 'keeps a referenced file no generator would write, so a hand-authored expression is never swept' {
            $dir = Join-Path $TestDrive 'sweep-handauth'; $expr = New-SweepCommonDir -Dir $dir -Refs @('expressions/keep/A.dhis2', 'expressions/hand/C.dhis2')
            Set-TestFileContent -LiteralPath (Join-Path $expr 'hand/other.txt') -Value '# not an expression' -NoNewline
            Invoke-SweepOrphanHarness -CommonDirectory $dir -Confirm:$false
            (Test-Path -LiteralPath (Join-Path $dir 'expressions/hand/C.dhis2')) | Should -BeTrue
            (Test-Path -LiteralPath (Join-Path $dir 'expressions/hand')) | Should -BeTrue            # not empty: other.txt keeps it
        }
        It 'spares the expressions/ root itself when everything under it is swept' {
            $dir = Join-Path $TestDrive 'sweep-root'; $expr = New-SweepCommonDir -Dir $dir -Refs @()   # CSV names nothing
            New-OrphanFile $expr 'gone/B.dhis2' | Out-Null
            Invoke-SweepOrphanHarness -CommonDirectory $dir -Confirm:$false
            (Test-Path -LiteralPath $expr) | Should -BeTrue                # root stays; an empty expressions/ is not removed
            @(Get-ChildItem -LiteralPath $expr -Recurse -File -Filter '*.dhis2').Count | Should -Be 0
        }
        It 'under -WhatIf names the removal and changes nothing; a real run then removes it' {
            $dir = Join-Path $TestDrive 'sweep-whatif'; $expr = New-SweepCommonDir -Dir $dir -Refs @('expressions/keep/A.dhis2')
            $orphan = New-OrphanFile $expr 'gone/B.dhis2'
            # An exception here would fail this It on its own, so no -Not -Throw wrapper: a script block's assignment
            # stays local to the block and would leave $named the empty pre-set value.
            $named = @(Invoke-SweepOrphanHarness -CommonDirectory $dir -WhatIf)
            $named | Should -Be @('expressions/gone/B.dhis2')              # the preview names the removal on the success stream
            (Test-Path -LiteralPath $orphan) | Should -BeTrue              # -WhatIf removes nothing
            (Test-Path -LiteralPath (Join-Path $dir 'expressions/gone')) | Should -BeTrue
            Invoke-SweepOrphanHarness -CommonDirectory $dir -Confirm:$false
            (Test-Path -LiteralPath $orphan) | Should -BeFalse             # the same sweep without -WhatIf removes it
        }
        It 'names the removal when the caller only turns on the WhatIf preference' {
            # WhatIf reaches a command through the preference as well as a bound switch, and the sweep reads the
            # preview state from the caller's bound switch or that preference; the preference alone must therefore
            # name the removal on the success stream too.
            $dir = Join-Path $TestDrive 'sweep-whatif-pref'; $expr = New-SweepCommonDir -Dir $dir -Refs @('expressions/keep/A.dhis2')
            $orphan = New-OrphanFile $expr 'gone/B.dhis2'
            $priorWhatIf = $global:WhatIfPreference
            $global:WhatIfPreference = $true
            try { $named = @(Invoke-SweepOrphanHarness -CommonDirectory $dir) }
            finally { $global:WhatIfPreference = $priorWhatIf }
            $named | Should -Be @('expressions/gone/B.dhis2')
            (Test-Path -LiteralPath $orphan) | Should -BeTrue              # the preference previews, it does not remove
        }
        It 'refuses a symbolic-link .dhis2: the run throws and the link content stands' {
            # The sweep takes the folder's word over its own walk: a linked file stands outside its contract, and
            # following it could delete content the metadata directory does not own. The throw stops the run, so
            # this asserts what the refusal protects: nothing behind the link is reached.
            $dir = Join-Path $TestDrive 'sweep-link-file'; $expr = New-SweepCommonDir -Dir $dir -Refs @('expressions/keep/A.dhis2')
            $outFile = Join-Path $TestDrive 'linked-content.dhis2'
            Set-TestFileContent -LiteralPath $outFile -Value '# outside the tree' -NoNewline
            $link = Join-Path $expr 'gone/link.dhis2'
            New-Item -ItemType Directory -Path (Split-Path -Parent $link) -Force | Out-Null
            try { $null = New-Item -ItemType SymbolicLink -Path $link -Target $outFile -ErrorAction Stop }
            catch {
                Set-ItResult -Skipped -Because "this account cannot create a symbolic link here: $($_.Exception.Message)"
                return
            }
            { Invoke-SweepOrphanHarness -CommonDirectory $dir -Confirm:$false } | Should -Throw '*symbolic link*'
            (Get-Item -LiteralPath $link -Force).LinkType | Should -Be 'SymbolicLink'
            (Test-Path -LiteralPath $outFile) | Should -BeTrue             # nothing behind the link was touched
            (Test-Path -LiteralPath (Join-Path $dir 'expressions/keep/A.dhis2')) | Should -BeTrue
        }
        It 'prune spares directory reparse points: the junction with content behind it and the empty one both stand, the emptied sibling is pruned' {
            # Two fixtures, one per way a prune could take a link: the empty junction reads as empty, so only the
            # prune's reparse-point guard spares it (an unguarded prune would unlink it for content it cannot reach);
            # the non-empty junction also proves, from its file behind the link, that Get-ChildItem -Recurse does not
            # descend into the target.
            $dir = Join-Path $TestDrive 'sweep-link-dir'; $expr = New-SweepCommonDir -Dir $dir -Refs @('expressions/keep/A.dhis2')
            $kind = if ($IsWindows) { 'Junction' } else { 'SymbolicLink' }
            $target = Join-Path $TestDrive 'junction-target'
            New-Item -ItemType Directory -Path $target -Force | Out-Null
            Set-TestFileContent -LiteralPath (Join-Path $target 'HIDDEN.dhis2') -Value '# behind link' -NoNewline
            $junction = Join-Path $expr 'linked'
            $null = New-Item -ItemType $kind -Path $junction -Target $target
            $emptyTarget = Join-Path $TestDrive 'junction-target-empty'
            New-Item -ItemType Directory -Path $emptyTarget -Force | Out-Null
            $emptyJunction = Join-Path $expr 'linked-empty'
            $null = New-Item -ItemType $kind -Path $emptyJunction -Target $emptyTarget
            New-OrphanFile $expr 'gone/B.dhis2' | Out-Null                 # its plain folder empties and must go
            Invoke-SweepOrphanHarness -CommonDirectory $dir -Confirm:$false
            (Test-Path -LiteralPath $junction) | Should -BeTrue            # the reparse point keeps its place
            (Test-Path -LiteralPath $emptyJunction) | Should -BeTrue       # reads empty: the reparse guard alone spares it
            (Test-Path -LiteralPath (Join-Path $dir 'expressions/gone')) | Should -BeFalse
            (Test-Path -LiteralPath (Join-Path $target 'HIDDEN.dhis2')) | Should -BeTrue  # nothing behind the link touched
        }
        It 'sweeps with Hidden in sight: the hidden <Kind> orphan goes and its directory is pruned' -ForEach @(
            @{ Kind = 'file'; Slug = 'hf' }
            @{ Kind = 'directory'; Slug = 'hd' }
        ) {
            # Hidden is platform idiom, not a special case here: on Windows the attribute, on Unix a leading dot. The
            # sweep enumerates files and directories alike with -Force — an orphan, or an emptied directory an orphan
            # leaves behind, neither may pin a place in the tree.
            $dir = Join-Path $TestDrive "sweep-hidden-$Slug"; $expr = New-SweepCommonDir -Dir $dir -Refs @('expressions/keep/A.dhis2')
            $goneDir = Join-Path $expr 'gone'
            $goneFinal = $goneDir
            $orphan = New-OrphanFile $expr 'gone/B.dhis2'
            $hide = if ($Kind -eq 'file') { $orphan } else { $goneDir }
            if ($IsWindows) { (Get-Item -LiteralPath $hide -Force).Attributes = (Get-Item -LiteralPath $hide -Force).Attributes -bor [System.IO.FileAttributes]::Hidden }
            else {
                if ($Kind -eq 'file') {
                    $renamed = Join-Path (Split-Path -Parent $orphan) '.B.dhis2'
                    Move-Item -LiteralPath $orphan -Destination $renamed
                    $orphan = $renamed
                }
                else {
                    $goneFinal = Join-Path $expr '.gone'
                    Move-Item -LiteralPath $goneDir -Destination $goneFinal
                    $orphan = Join-Path $goneFinal 'B.dhis2'
                }
            }
            Invoke-SweepOrphanHarness -Confirm:$false -CommonDirectory $dir
            (Test-Path -LiteralPath $orphan) | Should -BeFalse             # hidden does not spare an orphan
            (Test-Path -LiteralPath $goneFinal) | Should -BeFalse
        }
        It 'fails closed when a referenced path differs from the file on disk only in letter case' {
            # The sweep's comparison is case-exact, so a case-split reference cannot keep its file: the run must
            # refuse it like any other reference with no file on disk, never remove the case sibling it does find.
            # (Where the filesystem itself folds cases, Test-Path would have found this reference; the sweep's own
            # membership check, which now fronts the removals, does not.)
            $dir = Join-Path $TestDrive 'sweep-casesplit'; $expr = New-SweepCommonDir -Dir $dir -Refs @('expressions/keep/A.dhis2')
            Set-TestFileContent -LiteralPath (Join-Path $dir 'programRules.csv') -Value "id,condition`nR1,expressions/keep/a.dhis2"
            { Invoke-SweepOrphanHarness -CommonDirectory $dir -Confirm:$false } | Should -Throw '*not on disk*'
            (Test-Path -LiteralPath (Join-Path $expr 'keep/A.dhis2')) | Should -BeTrue   # the named file stands
        }
        It 'refuses to sweep when the tree itself is behind a link: <Level>' -ForEach @(
            @{ Level = 'the expressions root'; Slug = 'expr' }
            @{ Level = 'the common directory one level up'; Slug = 'common' }
        ) {
            # The guards on linked files and directories only hold under real roots: with either root behind a link,
            # the walk resolves through it and removes what stands outside the tree (shown end to end: a junction
            # at common/ once deleted the real file behind it).
            $kind = if ($IsWindows) { 'Junction' } else { 'SymbolicLink' }
            $dir = Join-Path $TestDrive "sweep-link-root-$Slug"
            $real = Join-Path $TestDrive "sweep-link-root-$Slug-real"
            New-Item -ItemType Directory -Path (Join-Path $real 'expressions/keep') -Force | Out-Null
            Set-TestFileContent -LiteralPath (Join-Path $real 'expressions/keep/A.dhis2') -Value '# expression' -NoNewline
            $orphanDir = Join-Path $real 'expressions/gone'
            New-Item -ItemType Directory -Path $orphanDir -Force | Out-Null
            Set-TestFileContent -LiteralPath (Join-Path $orphanDir 'B.dhis2') -Value '# orphan' -NoNewline
            Set-TestFileContent -LiteralPath (Join-Path $real 'programRules.csv') -Value "id,condition`nR1,expressions/keep/A.dhis2"
            if ($Level -eq 'the expressions root') {
                New-Item -ItemType Directory -Path $dir -Force | Out-Null
                Copy-Item -LiteralPath (Join-Path $real 'programRules.csv') -Destination $dir
                $link = Join-Path $dir 'expressions'
                $null = New-Item -ItemType $kind -Path $link -Target (Join-Path $real 'expressions')
            }
            else {
                New-Item -ItemType Directory -Path (Split-Path -Parent $dir) -Force | Out-Null
                $link = $dir
                $null = New-Item -ItemType $kind -Path $link -Target $real
            }
            try {
                { Invoke-SweepOrphanHarness -CommonDirectory $dir -Confirm:$false } | Should -Throw '*reparse point*'
                (Test-Path -LiteralPath (Join-Path $orphanDir 'B.dhis2')) | Should -BeTrue   # nothing behind the link touched
            }
            finally {
                # The link goes explicitly, at the end of the test: teardown removes the TestDrive by recursion, and a
                # leftover reparse point in that recursion has failed it ("cannot be removed because it is not empty"),
                # which lands on this It as a teardown error rather than an assertion. cmd rmdir recognises the reparse
                # point and unlinks it without following, so the target outside the tree stands; on Linux a symbolic
                # link is a plain unlink.
                if ($IsWindows) { & $env:ComSpec /c "rmdir `"$link`"" }
                else { (Get-Item -LiteralPath $link -Force).Delete() }
            }
        }
    }

    Describe 'Expression UID extraction (grammar-complete safety-net scanner)' {
        It 'extracts both UIDs from a 2-part data-element ref #{ps.de}' {
            $r = Get-NeoIPCMetadataExpressionRef -Text '#{stageADM001.deUsed00001}'
            @($r | ForEach-Object { $_.Uid }) | Should -Be @('stageADM001', 'deUsed00001')
            $r[0].Form | Should -BeExactly '#'
        }
        It 'extracts all three UIDs from a #{de.coc.aoc} ref' {
            $r = Get-NeoIPCMetadataExpressionRef -Text '#{deUsed00001.catOptCmb01.catOptCmb02}'
            @($r | ForEach-Object { $_.Uid }) | Should -Be @('deUsed00001', 'catOptCmb01', 'catOptCmb02')
        }
        It 'takes only the dataSet UID from R{dataSet.REPORTING_RATE} (2nd part is not a UID)' {
            $r = Get-NeoIPCMetadataExpressionRef -Text 'R{dataSetAAA1.REPORTING_RATE}'
            @($r).Count | Should -Be 1
            $r[0].Uid | Should -BeExactly 'dataSetAAA1'
            $r[0].Form | Should -BeExactly 'R'
        }
        It 'extracts an org-unit-group UID from the OUG{} form' {
            $r = Get-NeoIPCMetadataExpressionRef -Text 'OUG{ougUnres001} == 1'
            @($r).Count | Should -Be 1
            $r[0].Uid | Should -BeExactly 'ougUnres001'
            $r[0].Form | Should -BeExactly 'OUG'
        }
        It 'yields nothing for V{} program variables' {
            @(Get-NeoIPCMetadataExpressionRef -Text 'V{event_date}').Count | Should -Be 0
        }
        It 'does not mis-read the R in VAR{...} as an R{...} data item (lookbehind)' {
            @(Get-NeoIPCMetadataExpressionRef -Text 'VAR{somevariable}').Count | Should -Be 0
        }
        It 'yields nothing for a program-rule NAME ref (#{name with spaces})' {
            @(Get-NeoIPCMetadataExpressionRef -Text '#{NeoIPC BSI Pathogen 1 value}').Count | Should -Be 0
        }
        It 'reads the bare PS_EVENTDATE:<uid> QUIRKS tag' {
            $r = Get-NeoIPCMetadataExpressionRef -Text 'd2:daysBetween(PS_EVENTDATE:stageADM001, V{event_date})'
            @($r).Count | Should -Be 1
            $r[0].Uid | Should -BeExactly 'stageADM001'
            $r[0].Form | Should -BeExactly 'PS_EVENTDATE'
        }
        It 'reads the quoted UID argument of d2:relationshipCount' {
            $r = Get-NeoIPCMetadataExpressionRef -Text "d2:relationshipCount('relTypeAAA1')"
            @($r).Count | Should -Be 1
            $r[0].Uid | Should -BeExactly 'relTypeAAA1'
            $r[0].Form | Should -BeExactly 'relationshipCount'
        }
        It 'returns empty for empty and null input' {
            @(Get-NeoIPCMetadataExpressionRef -Text '').Count | Should -Be 0
            @(Get-NeoIPCMetadataExpressionRef -Text $null).Count | Should -Be 0
        }
        It 'strips a tag: prefix and extracts the tagged category-option UID from #{ps.co:uid}' {
            $r = Get-NeoIPCMetadataExpressionRef -Text '#{stageADM001.co:catOptn0001}'
            @($r | ForEach-Object { $_.Uid }) | Should -Be @('stageADM001', 'catOptn0001')
        }
        It 'extracts a deGroup: data-element-group UID' {
            $r = Get-NeoIPCMetadataExpressionRef -Text '#{deGroup:dataElGrp01}'
            @($r).Count | Should -Be 1
            $r[0].Uid | Should -BeExactly 'dataElGrp01'
        }
        It 'splits an &-joined tagged UID group (#{ps.coGroup:uidA&uidB})' {
            $r = Get-NeoIPCMetadataExpressionRef -Text '#{stageADM001.coGroup:catOGrp0001&catOGrp0002}'
            @($r | ForEach-Object { $_.Uid }) | Should -Be @('stageADM001', 'catOGrp0001', 'catOGrp0002')
        }
        It 'extracts the bare UID arg of orgUnit.program(uid)' {
            $r = Get-NeoIPCMetadataExpressionRef -Text 'orgUnit.program(progOther01) > 0'
            @($r).Count | Should -Be 1
            $r[0].Uid | Should -BeExactly 'progOther01'
            $r[0].Form | Should -BeExactly 'orgUnit.program'
        }
        It 'extracts multiple bare UID args of orgUnit.group(uid, uid)' {
            $r = Get-NeoIPCMetadataExpressionRef -Text 'd2:count(orgUnit.group(ougAAAA0001, ougBBBB0001))'
            @($r | ForEach-Object { $_.Uid }) | Should -Be @('ougAAAA0001', 'ougBBBB0001')
        }
    }

    Describe 'Dependency closure (the prune)' {
        BeforeAll {
            function New-ClosureFixture {
                # A synthetic NEOIPC_CORE program package exercising every closure edge: forward {id} walk,
                # reverse-by-program / -stage, idString (templateUid) following, the expression-UID safety net
                # (in-package miss + non-indexed unresolved), membership recovery (option / data-element groups),
                # ownership (attributes), refs to a non-closure org unit + an excluded user, and an orphan to drop.
                [ordered]@{
                    programs = @([ordered]@{ id = 'progNEOIPC1'; code = 'NEOIPC_CORE'; name = 'Core'; programType = 'WITH_REGISTRATION'
                            trackedEntityType = [ordered]@{ id = 'tetPatient1' }
                            programStages = @([ordered]@{ id = 'stageADM001' })
                            organisationUnits = @([ordered]@{ id = 'ouOverlay01' })   # non-closure org-unit assignment ref
                            programTrackedEntityAttributes = @([ordered]@{ id = 'pteaCore001'; program = [ordered]@{ id = 'progNEOIPC1' }
                                    trackedEntityAttribute = [ordered]@{ id = 'teaPatID001' } }) })
                    programStages = @([ordered]@{ id = 'stageADM001'; name = 'Admission'; program = [ordered]@{ id = 'progNEOIPC1' }
                            programStageDataElements = @([ordered]@{ id = 'psdeAdm0001'; programStage = [ordered]@{ id = 'stageADM001' }
                                    dataElement = [ordered]@{ id = 'deUsed00001' } }) })
                    programRuleVariables = @([ordered]@{ id = 'prvVar00001'; name = 'NeoIPC var'; program = [ordered]@{ id = 'progNEOIPC1' }
                            dataElement = [ordered]@{ id = 'deVarOnly01' } })   # reverse-by-program -> pulls deVarOnly01 (sole path)
                    programStageSections = @([ordered]@{ id = 'pssSec00001'; name = 'Section 1'; programStage = [ordered]@{ id = 'stageADM001' }
                            dataElements = @([ordered]@{ id = 'deSecOnly01' }) })   # reverse-by-stage -> pulls deSecOnly01 (sole path)
                    trackedEntityTypes = @([ordered]@{ id = 'tetPatient1'; name = 'Patient'
                            trackedEntityTypeAttributes = @([ordered]@{ id = 'tetaPat0001'; trackedEntityType = [ordered]@{ id = 'tetPatient1' }
                                    trackedEntityAttribute = [ordered]@{ id = 'teaPatID001' } }) })
                    trackedEntityAttributes = @([ordered]@{ id = 'teaPatID001'; code = 'NEOIPC_PATIENT_ID'; name = 'Patient ID'; valueType = 'TEXT' })
                    dataElements = @(
                        [ordered]@{ id = 'deUsed00001'; code = 'NEOIPC_ADM_X'; name = 'Used'; valueType = 'TEXT'; optionSet = [ordered]@{ id = 'osYesNo0001' } }
                        [ordered]@{ id = 'deExprOnly1'; code = 'NEOIPC_ADM_E'; name = 'ExprOnly'; valueType = 'NUMBER' }   # referenced ONLY in the PI expression
                        [ordered]@{ id = 'deVarOnly01'; code = 'NEOIPC_ADM_V'; name = 'VarOnly'; valueType = 'TEXT' }       # reachable ONLY via the programRuleVariable
                        [ordered]@{ id = 'deSecOnly01'; code = 'NEOIPC_ADM_S'; name = 'SecOnly'; valueType = 'TEXT' }       # reachable ONLY via the programStageSection
                        [ordered]@{ id = 'deOrphan001'; code = 'NEOIPC_ORPHAN'; name = 'Orphan'; valueType = 'TEXT' })      # unreachable -> dropped
                    optionSets = @([ordered]@{ id = 'osYesNo0001'; code = 'NEOIPC_OS'; name = 'OS'; valueType = 'TEXT'; options = @([ordered]@{ id = 'optYes00001' }) })
                    options = @(
                        [ordered]@{ id = 'optYes00001'; code = '1'; name = 'Yes'; optionSet = [ordered]@{ id = 'osYesNo0001' } }
                        [ordered]@{ id = 'optOther001'; code = '1'; name = 'Other'; optionSet = [ordered]@{ id = 'osOther0001' } })   # not in closure
                    optionGroups = @(
                        [ordered]@{ id = 'ogAtc000001'; code = 'NEOIPC_ATC'; name = 'ATC grp'; options = @([ordered]@{ id = 'optYes00001' }) }   # intersects -> recovered
                        [ordered]@{ id = 'ogOther0001'; code = 'OTHER'; name = 'Other grp'; options = @([ordered]@{ id = 'optOther001' }) })       # no intersection -> dropped
                    optionGroupSets = @([ordered]@{ id = 'ogsAware001'; code = 'NEOIPC_AWARE'; name = 'AWaRe'; optionGroups = @([ordered]@{ id = 'ogAtc000001' }) })   # fixpoint after its group
                    dataElementGroups = @([ordered]@{ id = 'degGroup001'; code = 'NEOIPC_DEG'; name = 'DE grp'; dataElements = @([ordered]@{ id = 'deUsed00001' }) })  # intersects -> recovered
                    programRules = @([ordered]@{ id = 'prRule00001'; name = 'NeoIPC rule'; condition = 'OUG{ougUnres001} == 1'; priority = 1
                            program = [ordered]@{ id = 'progNEOIPC1' }                                  # reached via reverse-by-program
                            programRuleActions = @([ordered]@{ id = 'praAction01' }, [ordered]@{ id = 'praSend0001' }, [ordered]@{ id = 'praSendBad1' }) })
                    programRuleActions = @(
                        [ordered]@{ id = 'praAction01'; programRuleActionType = 'ASSIGN'; data = '#{stageADM001.deUsed00001}'
                            programRule = [ordered]@{ id = 'prRule00001' }; dataElement = [ordered]@{ id = 'deUsed00001' } }
                        [ordered]@{ id = 'praSend0001'; programRuleActionType = 'SENDMESSAGE'; templateUid = 'pntTmpl0001'        # idString -> in package
                            programRule = [ordered]@{ id = 'prRule00001' } }
                        [ordered]@{ id = 'praSendBad1'; programRuleActionType = 'SENDMESSAGE'; templateUid = 'pntMissing1'        # idString -> absent (dangling)
                            programRule = [ordered]@{ id = 'prRule00001' } })
                    programNotificationTemplates = @([ordered]@{ id = 'pntTmpl0001'; name = 'Tmpl'; notificationTrigger = 'COMPLETION'; notificationRecipient = 'USER_GROUP' })
                    programIndicators = @([ordered]@{ id = 'piExpr00001'; name = 'PI'; analyticsType = 'EVENT'
                            program = [ordered]@{ id = 'progNEOIPC1' }                                  # reverse-by-program
                            expression = '#{stageADM001.deExprOnly1}' })                                # deExprOnly1 reachable ONLY here
                    validationRules = @(
                        [ordered]@{ id = 'valRuleIn01'; name = 'Refs closure'; operator = 'not_equal_to'; periodType = 'Monthly'
                            leftSide = [ordered]@{ expression = 'I{piExpr00001}'; missingValueStrategy = 'NEVER_SKIP' }       # references the included PI -> recovered
                            rightSide = [ordered]@{ expression = 'V{zero}'; missingValueStrategy = 'NEVER_SKIP' } }
                        [ordered]@{ id = 'valRuleOut1'; name = 'Refs nothing'; operator = 'not_equal_to'; periodType = 'Monthly'
                            leftSide = [ordered]@{ expression = '#{otherStage1.otherDe0001}'; missingValueStrategy = 'NEVER_SKIP' }   # references nothing in closure -> dropped
                            rightSide = [ordered]@{ expression = 'V{zero}'; missingValueStrategy = 'NEVER_SKIP' } })
                    attributes = @([ordered]@{ id = 'attrCustom1'; code = 'IsTestunit'; name = 'IsTestunit'; valueType = 'BOOLEAN' })   # ownership -> kept wholesale
                    organisationUnits = @([ordered]@{ id = 'ouOverlay01'; name = 'Overlay OU' })   # non-closure type -> never indexed, assignment ref resolves to nothing
                    users = @([ordered]@{ id = 'userPII0001'; name = 'Anon' })   # excluded type
                }
            }
            function Get-Closure { Get-NeoIPCMetadataClosure -Package (New-ClosureFixture) }
        }

        It 'keeps the seed and everything structurally reachable; drops the orphan' {
            $r = Get-Closure
            $r.SeedId | Should -BeExactly 'progNEOIPC1'
            foreach ($id in @('progNEOIPC1', 'stageADM001', 'tetPatient1', 'teaPatID001', 'deUsed00001')) {
                $r.IncludedIds.Contains($id) | Should -BeTrue -Because "$id is reachable"
            }
            $r.IncludedIds.Contains('deOrphan001') | Should -BeFalse
            @($r.Package['dataElements'] | ForEach-Object { $_['id'] }) | Should -Not -Contain 'deOrphan001'
            @($r.Package['dataElements'] | ForEach-Object { $_['id'] }) | Should -Contain 'deUsed00001'
        }
        It 'fails loud when the seed entry''s code differs from the seed code only in case' {
            # A program code is case-exact in DHIS2 (typedEquals, BaseIdentifiableObject.java:547-548): the twin
            # is a different program, so the seed is not found — a case-folded lookup would close over the wrong
            # program's dependency tree in silence.
            $pkg = New-ClosureFixture
            $pkg['programs'][0]['code'] = 'neoipc_core'
            { Get-NeoIPCMetadataClosure -Package $pkg } | Should -Throw "*Closure seed not found*"
        }
        It 'reaches program rules / indicators by the reverse-by-program edge' {
            $r = Get-Closure
            $r.IncludedIds.Contains('prRule00001') | Should -BeTrue
            $r.IncludedIds.Contains('piExpr00001') | Should -BeTrue
            $r.IncludedIds.Contains('praAction01') | Should -BeTrue   # via the rule's forward {id} walk
        }
        It 'follows a SENDMESSAGE templateUid (idString edge) into the closure' {
            $r = Get-Closure
            $r.IncludedIds.Contains('pntTmpl0001') | Should -BeTrue
            @($r.Package['programNotificationTemplates'] | ForEach-Object { $_['id'] }) | Should -Contain 'pntTmpl0001'
        }
        It 'reports a dangling templateUid (idString target absent) without dropping it silently' {
            $dangling = @((Get-Closure).DanglingStringRefs)
            $dangling.Count | Should -Be 1
            $dangling[0].Uid | Should -BeExactly 'pntMissing1'
            $dangling[0].Field | Should -BeExactly 'templateUid'
        }
        It 'rescues a data element referenced ONLY in an expression (the DHIS2-export bug) and reports it' {
            $r = Get-Closure
            $r.IncludedIds.Contains('deExprOnly1') | Should -BeTrue -Because 'the safety net must pull it in'
            @($r.Package['dataElements'] | ForEach-Object { $_['id'] }) | Should -Contain 'deExprOnly1'
            $misses = @($r.ExpressionMisses)
            $misses.Count | Should -Be 1
            $misses[0].Uid | Should -BeExactly 'deExprOnly1'
            $misses[0].TargetType | Should -BeExactly 'dataElements'
        }
        It 'reports an expression ref to a non-indexed target as unresolved (overlay / unmapped)' {
            $r = Get-Closure
            $unres = @($r.ExpressionUnresolved)
            $unres.Count | Should -Be 1
            $unres[0].Uid | Should -BeExactly 'ougUnres001'
            $r.IncludedIds.Contains('ougUnres001') | Should -BeFalse
        }
        It 'recovers grouping objects whose members intersect the closure (membership, with fixpoint)' {
            $r = Get-Closure
            $r.IncludedIds.Contains('ogAtc000001') | Should -BeTrue -Because 'its option is in the closure'
            $r.IncludedIds.Contains('ogsAware001') | Should -BeTrue -Because 'fixpoint: picks up after its option group'
            $r.IncludedIds.Contains('degGroup001') | Should -BeTrue -Because 'its data element is in the closure'
            $r.IncludedIds.Contains('ogOther0001') | Should -BeFalse -Because 'no member intersects the closure'
        }
        It 'recovers a grouping object reachable only via another recovered group drained member (combined fixpoint)' {
            # optionGroup A intersects the closure (optYesInClo) AND carries optCrossLnk, which is NOT otherwise
            # in the closure (the optionSet lists only optYesInClo). optionGroup B's only member is optCrossLnk.
            # B is reachable only after A is recovered AND drained -> needs the membership+drain combined fixpoint.
            $pkg = [ordered]@{
                programs = @([ordered]@{ id = 'progNEOIPC1'; code = 'NEOIPC_CORE'; name = 'Core'; programType = 'WITH_REGISTRATION'
                        programStages = @([ordered]@{ id = 'stageADM001' }) })
                programStages = @([ordered]@{ id = 'stageADM001'; name = 'Adm'; program = [ordered]@{ id = 'progNEOIPC1' }
                        programStageDataElements = @([ordered]@{ id = 'psdeAdm0001'; programStage = [ordered]@{ id = 'stageADM001' }
                                dataElement = [ordered]@{ id = 'deUsed00001' } }) })
                dataElements = @([ordered]@{ id = 'deUsed00001'; code = 'NEOIPC_X'; name = 'X'; valueType = 'TEXT'; optionSet = [ordered]@{ id = 'osYesNo0001' } })
                optionSets = @([ordered]@{ id = 'osYesNo0001'; code = 'OS'; name = 'OS'; valueType = 'TEXT'; options = @([ordered]@{ id = 'optYesInClo' }) })
                options = @(
                    [ordered]@{ id = 'optYesInClo'; code = '1'; name = 'In'; optionSet = [ordered]@{ id = 'osYesNo0001' } }
                    [ordered]@{ id = 'optCrossLnk'; code = '2'; name = 'Cross'; optionSet = [ordered]@{ id = 'osYesNo0001' } })
                optionGroups = @(
                    [ordered]@{ id = 'ogAlpha0001'; code = 'A'; name = 'A'; options = @([ordered]@{ id = 'optYesInClo' }, [ordered]@{ id = 'optCrossLnk' }) }
                    [ordered]@{ id = 'ogBeta00001'; code = 'B'; name = 'B'; options = @([ordered]@{ id = 'optCrossLnk' }) }) }
            $r = Get-NeoIPCMetadataClosure -Package $pkg
            $r.IncludedIds.Contains('ogAlpha0001') | Should -BeTrue
            $r.IncludedIds.Contains('ogBeta00001') | Should -BeTrue -Because 'recovered only after A is drained (combined fixpoint)'
        }
        It 'keeps custom attributes wholesale (ownership) even when unreferenced' {
            $r = Get-Closure
            $r.IncludedIds.Contains('attrCustom1') | Should -BeTrue
            @($r.Package['attributes'] | ForEach-Object { $_['id'] }) | Should -Contain 'attrCustom1'
        }
        It 'recovers a validation rule whose expression references the closure (expression-source recovery)' {
            $r = Get-Closure
            $r.IncludedIds.Contains('valRuleIn01') | Should -BeTrue -Because 'its leftSide references the included program indicator'
            @($r.Package['validationRules'] | ForEach-Object { $_['id'] }) | Should -Contain 'valRuleIn01'
        }
        It 'drops a validation rule that references nothing in the closure' {
            $r = Get-Closure
            $r.IncludedIds.Contains('valRuleOut1') | Should -BeFalse
            @($r.Package['validationRules'] | ForEach-Object { $_['id'] }) | Should -Not -Contain 'valRuleOut1'
        }
        It 'never indexes or includes excluded or non-closure types, and omits them from the pruned package' {
            $r = Get-Closure
            $r.IncludedIds.Contains('ouOverlay01') | Should -BeFalse
            $r.IncludedIds.Contains('userPII0001') | Should -BeFalse
            $r.Package.Contains('users') | Should -BeFalse
            $r.Package.Contains('organisationUnits') | Should -BeFalse
            @($r.StructuredUnresolved | ForEach-Object { $_.Uid }) | Should -Not -Contain 'ouOverlay01'   # non-closure type, not a dropped dependency
        }
        It 'reports a ref to a present-but-unmapped top-level object instead of dropping it silently' {
            # A data element references a top-level legendSet; legendSets is present in the package but is not a
            # mapped/excluded/deferred type, so the closure drops it -> must be flagged, not dropped silently.
            $pkg = [ordered]@{
                programs = @([ordered]@{ id = 'progNEOIPC1'; code = 'NEOIPC_CORE'; name = 'Core'; programType = 'WITH_REGISTRATION'
                        programStages = @([ordered]@{ id = 'stageADM001' }) })
                programStages = @([ordered]@{ id = 'stageADM001'; name = 'Adm'; program = [ordered]@{ id = 'progNEOIPC1' }
                        programStageDataElements = @([ordered]@{ id = 'psdeAdm0001'; programStage = [ordered]@{ id = 'stageADM001' }
                                dataElement = [ordered]@{ id = 'deUsed00001' } }) })
                dataElements = @([ordered]@{ id = 'deUsed00001'; code = 'NEOIPC_X'; name = 'X'; valueType = 'TEXT'
                        legendSets = @([ordered]@{ id = 'lgndSet0001' }) })
                legendSets = @([ordered]@{ id = 'lgndSet0001'; name = 'Legend' }) }   # present top-level, unmapped -> dropped, flagged
            $r = Get-NeoIPCMetadataClosure -Package $pkg
            @($r.StructuredUnresolved | ForEach-Object { $_.Uid }) | Should -Contain 'lgndSet0001'
            $r.IncludedIds.Contains('lgndSet0001') | Should -BeFalse
        }
        It 'reaches a programRuleVariable (reverse-by-program) and its data element (sole path)' {
            $r = Get-Closure
            $r.IncludedIds.Contains('prvVar00001') | Should -BeTrue
            $r.IncludedIds.Contains('deVarOnly01') | Should -BeTrue -Because 'reachable only through the variable'
        }
        It 'reaches a programStageSection (reverse-by-stage) and its data element (sole path)' {
            $r = Get-Closure
            $r.IncludedIds.Contains('pssSec00001') | Should -BeTrue
            $r.IncludedIds.Contains('deSecOnly01') | Should -BeTrue -Because 'reachable only through the section'
        }
        It 'rescues a SECOND-ORDER expression-only reference to a fixpoint (safety net is not single-pass)' {
            # piExpr00001.expression -> deFirstOne1 (1st-order miss); deFirstOne1.description -> deSecond001
            # (2nd-order, reachable ONLY via the rescued object's own field). A single-pass safety net drops it.
            $pkg = [ordered]@{
                programs = @([ordered]@{ id = 'progNEOIPC1'; code = 'NEOIPC_CORE'; name = 'Core'; programType = 'WITH_REGISTRATION'
                        programStages = @([ordered]@{ id = 'stageADM001' }) })
                programStages = @([ordered]@{ id = 'stageADM001'; name = 'Adm'; program = [ordered]@{ id = 'progNEOIPC1' } })
                programIndicators = @([ordered]@{ id = 'piExpr00001'; name = 'PI'; analyticsType = 'EVENT'
                        program = [ordered]@{ id = 'progNEOIPC1' }; expression = '#{stageADM001.deFirstOne1}' })
                dataElements = @(
                    [ordered]@{ id = 'deFirstOne1'; code = 'NEOIPC_F'; name = 'First'; valueType = 'NUMBER'; description = '#{stageADM001.deSecond001}' }
                    [ordered]@{ id = 'deSecond001'; code = 'NEOIPC_S'; name = 'Second'; valueType = 'TEXT' }) }
            $r = Get-NeoIPCMetadataClosure -Package $pkg
            $r.IncludedIds.Contains('deFirstOne1') | Should -BeTrue -Because 'first-order rescue'
            $r.IncludedIds.Contains('deSecond001') | Should -BeTrue -Because 'second-order rescue requires the safety-net fixpoint'
            @($r.ExpressionMisses | ForEach-Object { $_.Uid }) | Should -Contain 'deSecond001'
        }
        It 'throws a clear error when the seed code is not present' {
            { Get-NeoIPCMetadataClosure -Package (New-ClosureFixture) -SeedCode 'NOT_A_PROGRAM' } |
                Should -Throw '*Closure seed not found*'
        }
        It 'keeps in the scoped config only the user roles and groups whose code begins with NEOIPC_, less the retired ones' {
            # NEOIPC-COMPAT(retired-user-roles): see Private/MetadataTypeMaps.ps1; the retired role and group below go
            # with the lists, and the rest of the case stays.
            # An instance also holds DHIS2's own Superuser role, roles and groups of its own (a local group), and, until
            # its users are moved, the retired ones of earlier packages, codeless roles and groups with a NEOIPC_ code
            # among them; reconciling any of them into the directory would write them back into the package.
            $pkg = New-ClosureFixture
            $pkg['userRoles'] = @(
                [ordered]@{ id = 'roleNeo0001'; code = 'NEOIPC_DATA_ENTRY'; name = 'NeoIPC data entry' }
                [ordered]@{ id = 'HhPyparp7LL'; name = 'Base' }
                [ordered]@{ id = 'yrB6vc5Ip3r'; code = 'Superuser'; name = 'Superuser' })
            $pkg['userGroups'] = @(
                [ordered]@{ id = 'ugNeo000001'; code = 'NEOIPC_ACCESS'; name = 'NeoIPC access' }
                [ordered]@{ id = 'ugLocal0001'; code = 'LOCAL_GROUP'; name = 'Local group' }
                [ordered]@{ id = 'sYUratKexos'; code = 'NEOIPC_TESTERS'; name = 'NeoIPC Testers' })
            $s = Get-NeoIPCMetadataScopedConfig -Package $pkg -WarningAction SilentlyContinue
            @($s['userRoles'] | ForEach-Object { [string]$_['id'] }) | Should -Be @('roleNeo0001')
            @($s['userGroups'] | ForEach-Object { [string]$_['id'] }) | Should -Be @('ugNeo000001')
        }
        It 'keeps every attribute in the scoped config but those the package has retired' {
            # NEOIPC-COMPAT(retired-org-unit-attributes): see Private/MetadataTypeMaps.ps1.
            $pkg = New-ClosureFixture
            $pkg['attributes'] = @(
                [ordered]@{ id = 'vVnySvWz1jc'; code = 'IsTestunit'; name = 'IsTestunit'; valueType = 'TRUE_ONLY' }
                [ordered]@{ id = 'attrLocal01'; code = 'LOCAL_ATTRIBUTE'; name = 'Local attribute'; valueType = 'TEXT' }
                [ordered]@{ id = 'QMtyyuercQf'; code = 'OPERATIONAL_CONTACT'; name = 'Operational Contact'; valueType = 'TEXT' }
                [ordered]@{ id = 'LnfELKM5njh'; code = 'NEODECO_INTERVENTION_START'; name = 'NeoDECO Intervention Start'; valueType = 'DATE' })
            $s = Get-NeoIPCMetadataScopedConfig -Package $pkg -WarningAction SilentlyContinue
            @($s['attributes'] | ForEach-Object { [string]$_['id'] }) | Should -Be @('vVnySvWz1jc', 'attrLocal01')
        }
        It 'is deterministic: the pruned package serializes identically across runs' {
            # -WarningAction SilentlyContinue: the fixture deliberately carries a dangling templateUid and an
            # expression-only data element, so the cmdlet's (expected) diagnostic warnings are suppressed here.
            $a = Select-NeoIPCMetadataClosure -Package (New-ClosureFixture) -Compress -WarningAction SilentlyContinue
            $b = Select-NeoIPCMetadataClosure -Package (New-ClosureFixture) -Compress -WarningAction SilentlyContinue
            $a | Should -BeExactly $b
        }
    }

    Describe 'Targeted package merge (full base + supplement templates)' {
        BeforeAll {
            function New-MergeBase {
                [ordered]@{
                    dataElements = @([ordered]@{ id = 'deBase00001'; code = 'BASE_DE'; name = 'Base DE' })
                    programStages = @([ordered]@{ id = 'stageBase01'; name = 'Stage'
                            programStageDataElements = @([ordered]@{ id = 'psdeBase001'; dataElement = [ordered]@{ id = 'deBase00001' }
                                    compulsory = $false; allowFutureDate = $false }) })   # rich nested PSDE
                }
            }
            function New-MergeSupplement {
                [ordered]@{
                    dataElements = @([ordered]@{ id = 'deSuppl0001'; code = 'SUPPL_DE'; name = 'Suppl DE' })   # MUST NOT replace base
                    programStageDataElements = @([ordered]@{ id = 'psdeBase001'; dataElement = [ordered]@{ id = 'deBase00001' } })   # flattened, lower detail -> NOT taken
                    programNotificationTemplates = @(
                        [ordered]@{ id = 'pntTmpl0001'; name = 'T1'; notificationTrigger = 'COMPLETION' }
                        [ordered]@{ id = 'pntTmpl0002'; name = 'T2'; notificationTrigger = 'ENROLLMENT' })
                }
            }
        }
        It 'splices the named type from the supplement and leaves every base type intact' {
            $m = Merge-NeoIPCMetadataPackage -Base (New-MergeBase) -Supplement (New-MergeSupplement)
            @($m['programNotificationTemplates']).Count | Should -Be 2
            @($m['dataElements'] | ForEach-Object { $_['id'] }) | Should -Be @('deBase00001')   # base, not supplement
        }
        It 'does not take the supplement flattened nested-only types' {
            $m = Merge-NeoIPCMetadataPackage -Base (New-MergeBase) -Supplement (New-MergeSupplement)
            $m.Contains('programStageDataElements') | Should -BeFalse
            @($m['programStages'][0]['programStageDataElements']).Count | Should -Be 1
        }
        It 'warns and changes nothing when the supplement lacks the requested type' {
            $m = Merge-NeoIPCMetadataPackage -Base (New-MergeBase) -Supplement ([ordered]@{ dataElements = @() }) -WarningVariable wv -WarningAction SilentlyContinue
            $wv | Should -Not -BeNullOrEmpty
            $m.Contains('programNotificationTemplates') | Should -BeFalse
        }
        It 'does not mutate the input base package' {
            $base = New-MergeBase
            $null = Merge-NeoIPCMetadataPackage -Base $base -Supplement (New-MergeSupplement)
            $base.Contains('programNotificationTemplates') | Should -BeFalse
        }
    }

    Describe 'Expression canonicalization (name-arg d2-functions -> quoted name)' {
        It 'rewrites a #{name} program-rule-variable arg to the quoted form' {
            ConvertTo-NeoIPCCanonicalExpression -Expression 'd2:hasValue(#{NeoIPC BSI Pathogen 1 value})' |
                Should -BeExactly "d2:hasValue('NeoIPC BSI Pathogen 1 value')"
        }
        It 'rewrites the A{}, C{} and V{} prefixes too (all of [A#CV])' {
            ConvertTo-NeoIPCCanonicalExpression -Expression 'd2:hasValue(A{Gestational age})' | Should -BeExactly "d2:hasValue('Gestational age')"
            ConvertTo-NeoIPCCanonicalExpression -Expression 'd2:count(C{some const})' | Should -BeExactly "d2:count('some const')"
            ConvertTo-NeoIPCCanonicalExpression -Expression 'd2:countIfZeroPos(V{event_count})' | Should -BeExactly "d2:countIfZeroPos('event_count')"
        }
        It 'preserves trailing arguments of multi-arg functions (matches only the first arg)' {
            ConvertTo-NeoIPCCanonicalExpression -Expression "d2:countIfValue(#{my var}, 'POS')" |
                Should -BeExactly "d2:countIfValue('my var', 'POS')"
        }
        It 'consumes leading spaces after the paren but leaves the trailing space (engine-faithful)' {
            ConvertTo-NeoIPCCanonicalExpression -Expression 'd2:hasValue( #{x name} )' | Should -BeExactly "d2:hasValue('x name' )"
        }
        It 'rewrites every occurrence in a multi-call expression' {
            ConvertTo-NeoIPCCanonicalExpression -Expression 'd2:hasValue(#{a}) || d2:hasValue(#{b})' |
                Should -BeExactly "d2:hasValue('a') || d2:hasValue('b')"
        }
        It 'does NOT touch a function outside the avoid-replacement set' {
            $e = 'd2:daysBetween(#{x}, V{event_date})'
            ConvertTo-NeoIPCCanonicalExpression -Expression $e | Should -BeExactly $e
        }
        It 'does NOT touch a #{var} reference outside a d2-function call' {
            $e = '#{x} > 0 && #{y} == 1'
            ConvertTo-NeoIPCCanonicalExpression -Expression $e | Should -BeExactly $e
        }
        It 'is idempotent on an already-canonical expression' {
            $e = "d2:hasValue('NeoIPC var') && #{NeoIPC var} != 1"
            ConvertTo-NeoIPCCanonicalExpression -Expression $e | Should -BeExactly $e
        }
    }

    Describe 'Precedence-ambiguity detector (group-scoped)' {
        It 'flags && and || mixed directly in one group' {
            Test-NeoIPCMetadataPrecedenceAmbiguity -Expression 'a && b || c' | Should -BeTrue
            Test-NeoIPCMetadataPrecedenceAmbiguity -Expression '#{x} != 0 && (#{x} < 161) || (#{x} >= 310)' | Should -BeTrue
        }
        It 'does NOT flag sibling groups at the same depth ((a&&b) || (c&&d))' {
            Test-NeoIPCMetadataPrecedenceAmbiguity -Expression '( a && b ) || ( c && d )' | Should -BeFalse
        }
        It 'does NOT flag a fully grouped sub-expression (a && (b || c))' {
            Test-NeoIPCMetadataPrecedenceAmbiguity -Expression 'a && (b || c)' | Should -BeFalse
        }
        It 'does NOT flag a single-operator expression' {
            Test-NeoIPCMetadataPrecedenceAmbiguity -Expression 'a && b && c' | Should -BeFalse
            Test-NeoIPCMetadataPrecedenceAmbiguity -Expression 'a || b || c' | Should -BeFalse
        }
        It 'ignores operators inside quoted strings and {curly} names' {
            Test-NeoIPCMetadataPrecedenceAmbiguity -Expression "d2:hasValue('a || b') && x && y" | Should -BeFalse
            Test-NeoIPCMetadataPrecedenceAmbiguity -Expression '#{name || other} && x && z' | Should -BeFalse
        }
    }

    Describe 'Join-NeoIPCBalancedBooleanChain (balanced boolean-chain builder)' {
        It 'wraps a single term in one parenthesized group' {
            Join-NeoIPCBalancedBooleanChain -Term 'a' -Operator '||' | Should -BeExactly '(a)'
        }
        It 'joins two terms identically to a plain parenthesized join (small chains unchanged)' {
            Join-NeoIPCBalancedBooleanChain -Term 'a', 'b' -Operator '||' | Should -BeExactly '(a||b)'
            Join-NeoIPCBalancedBooleanChain -Term 'a', 'b' -Operator '&&' | Should -BeExactly '(a&&b)'
        }
        It 'balances (does not left-nest) from three terms up' {
            Join-NeoIPCBalancedBooleanChain -Term 'a', 'b', 'c' -Operator '||' | Should -BeExactly '((a||b)||c)'
            Join-NeoIPCBalancedBooleanChain -Term 'a', 'b', 'c', 'd' -Operator '||' | Should -BeExactly '((a||b)||(c||d))'
        }
        It 'keeps a chain of BlockSize or fewer terms on one compact line' {
            $expr = Join-NeoIPCBalancedBooleanChain -Term @(1..20 | ForEach-Object { "v==$_" }) -Operator '||' -BlockSize 20
            $expr | Should -Not -Match "`n"
            @([regex]::Matches($expr, 'v==\d+')).Count | Should -Be 20
        }
        It 'pretty-prints a large chain as balanced flat blocks with bounded, log-scale depth (the SOE fix)' {
            $expr = Join-NeoIPCBalancedBooleanChain -Term @(1..730 | ForEach-Object { "v==$_" }) -Operator '||' -BlockSize 20
            $expr | Should -Match "`n"                         # multi-line (pretty) above the threshold
            # Parentheses balanced, and nesting is O(log blockCount) -- 7 for 37 blocks -- not O(n).
            $depth = 0; $max = 0
            foreach ($ch in $expr.ToCharArray()) {
                if ($ch -eq '(') { $depth++; if ($depth -gt $max) { $max = $depth } }
                elseif ($ch -eq ')') { $depth-- }
            }
            $depth | Should -Be 0
            $max | Should -BeLessOrEqual 10
            # No flat operator run longer than a block bounds the within-block recursion depth. A
            # block is the only place terms share one parenthesis level, so splitting on parentheses
            # isolates each flat run; none may exceed BlockSize.
            $maxRun = ($expr -split '[()]' | ForEach-Object { ([regex]::Matches($_, 'v==\d+')).Count } | Measure-Object -Maximum).Maximum
            $maxRun | Should -BeLessOrEqual 20
        }
        It 'pretty branch: stripping parentheses and whitespace yields exactly the flat operator chain (a dropped or doubled operator fails)' {
            # The structural checks above (depth, balance, flat-run, term count) are all blind to the JOINING operator
            # between blocks/terms — a regression that dropped a '||' would pass them while emitting an invalid
            # expression. Removing every '(' ')' and whitespace must collapse the pretty layout back to the exact flat
            # chain: any missing operator leaves 'v==Nv==M' adjacency, any doubled/extra operator adds a stray '||'.
            foreach ($op in '||', '&&') {
                $terms = @(1..25 | ForEach-Object { "v==$_" })
                $expr = Join-NeoIPCBalancedBooleanChain -Term $terms -Operator $op -BlockSize 4
                $expr | Should -Match "`n"                              # pretty (multi-block) path is exercised
                ($expr -replace '[()\s]', '') | Should -BeExactly ($terms -join $op)
            }
        }
        It 'preserves every term exactly once (rebalancing neither drops nor duplicates)' {
            $expr = Join-NeoIPCBalancedBooleanChain -Term @(1..37 | ForEach-Object { "v==$_" }) -Operator '||'
            @([regex]::Matches($expr, 'v==\d+')).Count | Should -Be 37
            @([regex]::Matches($expr, 'v==\d+') | ForEach-Object { $_.Value } | Sort-Object -Unique).Count | Should -Be 37
        }
        It 'throws on an empty term list' {
            { Join-NeoIPCBalancedBooleanChain -Term @() -Operator '||' } | Should -Throw '*no terms*'
        }
    }

    Describe 'Expression linting (the three NeoIPC issue classes)' {
        It 'flags MixedBooleanPrecedence (Warning)' {
            $f = @(Get-NeoIPCMetadataExpressionFinding -Expression 'a && b || c' -ObjectType 'programRules' -ObjectId 'prX' -Field 'condition')
            ($f | Where-Object Rule -eq 'MixedBooleanPrecedence').Severity | Should -BeExactly 'Warning'
        }
        It 'flags NegativeSentinelComparison for == -1 and != -1 only' {
            @(Get-NeoIPCMetadataExpressionFinding -Expression '#{x} == -1' -ObjectType 'programRules' -ObjectId 'a' -Field 'condition' | Where-Object Rule -eq 'NegativeSentinelComparison').Count | Should -Be 1
            @(Get-NeoIPCMetadataExpressionFinding -Expression '#{x} != -1' -ObjectType 'programRules' -ObjectId 'a' -Field 'condition' | Where-Object Rule -eq 'NegativeSentinelComparison').Count | Should -Be 1
        }
        It 'does NOT flag a comparison against -10, -1.5, or -1e5 (sentinel is exactly -1)' {
            @(Get-NeoIPCMetadataExpressionFinding -Expression '#{x} == -10' -ObjectType 'programRules' -ObjectId 'a' -Field 'condition' | Where-Object Rule -eq 'NegativeSentinelComparison').Count | Should -Be 0
            @(Get-NeoIPCMetadataExpressionFinding -Expression '#{x} == -1.5' -ObjectType 'programRules' -ObjectId 'a' -Field 'condition' | Where-Object Rule -eq 'NegativeSentinelComparison').Count | Should -Be 0
            @(Get-NeoIPCMetadataExpressionFinding -Expression '#{x} == -1e5' -ObjectType 'programRules' -ObjectId 'a' -Field 'condition' | Where-Object Rule -eq 'NegativeSentinelComparison').Count | Should -Be 0
        }
        It 'does NOT flag a non-equality comparison against -1 (>= -1 is a legitimate range check)' {
            @(Get-NeoIPCMetadataExpressionFinding -Expression '#{x} >= -1' -ObjectType 'programRules' -ObjectId 'a' -Field 'condition' | Where-Object Rule -eq 'NegativeSentinelComparison').Count | Should -Be 0
        }
        It 'leaves out a comparison against -1 of an item whose option set has the code -1, and counts the others' {
            $variables = [System.Collections.Generic.HashSet[string]]::new([string[]]@('Not tested var'), [System.StringComparer]::Ordinal)
            $items = [System.Collections.Generic.HashSet[string]]::new([string[]]@('deNotTest01', 'teaNotTest1'), [System.StringComparer]::Ordinal)
            $find = { param($e) @(Get-NeoIPCMetadataExpressionFinding -Expression $e -ObjectType 'programRules' -ObjectId 'a' -Field 'condition' -NegativeOneVariable $variables -NegativeOneItem $items | Where-Object Rule -eq 'NegativeSentinelComparison') }
            (& $find '#{Not tested var} == -1').Count | Should -Be 0
            (& $find 'A{Not tested var}  != -1').Count | Should -Be 0
            (& $find '#{stageAAAA01.deNotTest01} == -1').Count | Should -Be 0
            (& $find 'A{teaNotTest1} == -1').Count | Should -Be 0
            (& $find 'd2:hasValue(''Not tested var'') && (#{Not tested var} == -1)').Count | Should -Be 0
            (& $find '#{Yes no var} == -1').Count | Should -Be 1
            $mixed = & $find '#{Not tested var} == -1 && #{Yes no var} != -1'
            $mixed.Count | Should -Be 1
            $mixed[0].Message | Should -BeLike '*(1 occurrence(s))*'
        }
        It 'counts a comparison against -1 whose left operand is <Case>' -ForEach @(
            @{ Case = 'a longer operand that ends in a known reference'; Expression = '#{Other var} + #{Not tested var} == -1' }
            @{ Case = 'a negated known reference'; Expression = '!#{Not tested var} == -1' }
            @{ Case = 'a known variable''s name after a stage'; Expression = '#{stageAAAA01.Not tested var} == -1' }
            @{ Case = 'a function call'; Expression = 'd2:count(''Not tested var'') == -1' }
            @{ Case = 'a parenthesized operand'; Expression = '(#{Not tested var}) == -1' }
        ) {
            $variables = [System.Collections.Generic.HashSet[string]]::new([string[]]@('Not tested var'), [System.StringComparer]::Ordinal)
            $items = [System.Collections.Generic.HashSet[string]]::new([string[]]@('deNotTest01'), [System.StringComparer]::Ordinal)
            $found = @(Get-NeoIPCMetadataExpressionFinding -Expression $Expression -ObjectType 'programRules' -ObjectId 'a' -Field 'condition' -NegativeOneVariable $variables -NegativeOneItem $items | Where-Object Rule -eq 'NegativeSentinelComparison')
            $found.Count | Should -Be 1
            $found[0].Message | Should -BeLike '*whose left operand is no single reference to an item known to hold the option code -1*'
        }
        It 'flags LegacyD2FunctionArgForm (Info) and clears once canonicalized' {
            @(Get-NeoIPCMetadataExpressionFinding -Expression 'd2:hasValue(#{x})' -ObjectType 'programRules' -ObjectId 'a' -Field 'condition' | Where-Object Rule -eq 'LegacyD2FunctionArgForm').Count | Should -Be 1
            @(Get-NeoIPCMetadataExpressionFinding -Expression "d2:hasValue('x')" -ObjectType 'programRules' -ObjectId 'a' -Field 'condition' | Where-Object Rule -eq 'LegacyD2FunctionArgForm').Count | Should -Be 0
        }
        It 'does NOT flag the legacy d2-arg form in a server-side program-indicator / validation-rule field' {
            # In a server-side expression d2:count(#{ps.de}) is a valid data-item reference, not a legacy form;
            # the rule (and the canonicalizer) apply ONLY to the Tracker-Capture-evaluated fields.
            @(Get-NeoIPCMetadataExpressionFinding -Expression 'd2:count(#{stageADM001.deUsed00001})' -ObjectType 'programIndicators' -Field 'expression' | Where-Object Rule -eq 'LegacyD2FunctionArgForm').Count | Should -Be 0
            @(Get-NeoIPCMetadataExpressionFinding -Expression 'd2:count(#{stageADM001.deUsed00001})' -ObjectType 'validationRules' -Field 'leftSide.expression' | Where-Object Rule -eq 'LegacyD2FunctionArgForm').Count | Should -Be 0
        }

        Context 'Test-NeoIPCMetadataExpression over a package' {
            BeforeAll {
                $script:lintPkg = [ordered]@{
                    programRules = @(
                        [ordered]@{ id = 'prPrec00001'; name = 'Prec'; condition = 'a && b || c' }
                        [ordered]@{ id = 'prLegacy001'; name = 'Legacy'; condition = 'd2:hasValue(#{x}) && #{x} != 1' }
                        [ordered]@{ id = 'prClean0001'; name = 'Clean'; condition = "d2:hasValue('x') && #{x} != 1" })
                    programRuleActions = @([ordered]@{ id = 'praSent0001'; programRuleActionType = 'SHOWERROR'; data = '#{y} == -1' })
                    validationRules = @([ordered]@{ id = 'vrSent00001'; name = 'VR'; operator = 'not_equal_to'
                            leftSide = [ordered]@{ expression = '#{a.b} != -1' }; rightSide = [ordered]@{ expression = 'V{zero}' } })
                }
            }
            It 'returns only Warning-level findings by default' {
                $f = @(Test-NeoIPCMetadataExpression -Package $script:lintPkg)
                $f.Count | Should -Be 3
                ($f | ForEach-Object Rule | Sort-Object -Unique) | Should -Be @('MixedBooleanPrecedence', 'NegativeSentinelComparison')
                ($f | Where-Object Rule -eq 'NegativeSentinelComparison').Count | Should -Be 2
            }
            It 'leaves out comparisons against -1 of items whose option set has the code -1, by variable and by data element' {
                $pkg = [ordered]@{
                    options              = @(
                        [ordered]@{ id = 'opYes000001'; code = '1' }, [ordered]@{ id = 'opNotTest01'; code = '-1' }
                        [ordered]@{ id = 'opYesOnly01'; code = '1' })
                    optionSets           = @(
                        [ordered]@{ id = 'osNotTest01'; options = @([ordered]@{ id = 'opYes000001' }, [ordered]@{ id = 'opNotTest01' }) }
                        [ordered]@{ id = 'osYesOnly01'; options = @([ordered]@{ id = 'opYesOnly01' }) })
                    dataElements         = @(
                        [ordered]@{ id = 'deNotTest01'; optionSet = [ordered]@{ id = 'osNotTest01' } }
                        [ordered]@{ id = 'deYesOnly01'; optionSet = [ordered]@{ id = 'osYesOnly01' } })
                    programRuleVariables = @(
                        [ordered]@{ id = 'prvNotTest1'; name = 'Not tested'; dataElement = [ordered]@{ id = 'deNotTest01' } }
                        [ordered]@{ id = 'prvYesOnly1'; name = 'Yes only'; dataElement = [ordered]@{ id = 'deYesOnly01' } })
                    programRules         = @(
                        [ordered]@{ id = 'prNotTest01'; name = 'Not tested'; condition = '#{Not tested} == -1' }
                        [ordered]@{ id = 'prYesOnly01'; name = 'Yes only'; condition = '#{Yes only} == -1' })
                    validationRules      = @([ordered]@{ id = 'vrNotTest01'; name = 'VR'; operator = 'not_equal_to'
                            leftSide = [ordered]@{ expression = '#{stageAAAA01.deNotTest01} != -1' }; rightSide = [ordered]@{ expression = 'V{zero}' } })
                }
                @(Test-NeoIPCMetadataExpression -Package $pkg | ForEach-Object ObjectId) | Should -Be @('prYesOnly01')
            }
            It 'includes the Info style findings at -MinimumSeverity Info' {
                $f = @(Test-NeoIPCMetadataExpression -Package $script:lintPkg -MinimumSeverity Info)
                ($f | Where-Object Rule -eq 'LegacyD2FunctionArgForm').Count | Should -Be 1
            }
            It 'scans the validation-rule leftSide expression and tags Field/ObjectId' {
                $vr = @(Test-NeoIPCMetadataExpression -Package $script:lintPkg | Where-Object ObjectId -eq 'vrSent00001')
                $vr.Count | Should -Be 1
                $vr[0].Field | Should -BeExactly 'leftSide.expression'
            }
            It 'throws on a non-dictionary package instead of silently reporting clean' {
                # A PSCustomObject (ConvertFrom-Json without -AsHashtable) would index to $null per type and
                # scan empty — a lint tool must fail loudly, not pass dirty input.
                $pso = [pscustomobject]@{ programRules = @([pscustomobject]@{ id = 'r1'; name = 'R'; condition = 'a && b || c' }) }
                { Test-NeoIPCMetadataExpression -Package $pso } | Should -Throw '*dictionary/hashtable*'
            }
        }
    }

    Describe 'Update-NeoIPCMetadata (source transforms)' {
        BeforeAll {
            function New-TransformFixture {
                [ordered]@{
                    programs = @([ordered]@{ id = 'progAAAA001'; code = 'NEOIPC_CORE'; name = 'Core'; programType = 'WITH_REGISTRATION'
                            organisationUnits = @([ordered]@{ id = 'ouOverlay01' })   # absent overlay ref -> must keep its UID
                            programStages = @([ordered]@{ id = 'psAAAA00001' }) })
                    programStages = @([ordered]@{ id = 'psAAAA00001'; name = 'Adm'; program = [ordered]@{ id = 'progAAAA001' }
                            programStageDataElements = @([ordered]@{ id = 'psdeAAA0001'; programStage = [ordered]@{ id = 'psAAAA00001' }
                                    dataElement = [ordered]@{ id = 'deAAAA00001' } }) })
                    dataElements = @([ordered]@{ id = 'deAAAA00001'; code = 'NEOIPC_X'; name = 'X'; valueType = 'TEXT' })
                    programRules = @([ordered]@{ id = 'prAAAA00001'; name = 'R'; condition = 'd2:hasValue(#{NeoIPC var}) && #{NeoIPC var} != 1'
                            program = [ordered]@{ id = 'progAAAA001' } })
                    programIndicators = @([ordered]@{ id = 'piAAAAA0001'; name = 'PI'; analyticsType = 'EVENT'; program = [ordered]@{ id = 'progAAAA001' }
                            expression = '#{psAAAA00001.deAAAA00001} > 0' })
                }
            }
        }
        It 'throws when no transform is requested' {
            { Update-NeoIPCMetadata -Package (New-TransformFixture) } | Should -Throw '*at least one transform*'
        }
        It 'canonicalizes program-rule conditions and counts the changed slots' {
            $r = Update-NeoIPCMetadata -Package (New-TransformFixture) -Canonicalize -PassThru
            $r.CanonicalizedSlots | Should -Be 1
            $r.Package['programRules'][0]['condition'] | Should -BeExactly "d2:hasValue('NeoIPC var') && #{NeoIPC var} != 1"
        }
        It 'does NOT canonicalize a server-side program-indicator expression (only Tracker-Capture fields)' {
            $pkg = [ordered]@{
                programRules = @([ordered]@{ id = 'prAAAA00001'; name = 'R'; condition = 'd2:hasValue(#{NeoIPC var})' })
                programIndicators = @([ordered]@{ id = 'piAAAAA0001'; name = 'PI'; analyticsType = 'EVENT'
                        expression = 'd2:count(#{stageADM001.deUsed00001}) > 0' }) }
            $r = Update-NeoIPCMetadata -Package $pkg -Canonicalize -PassThru
            $r.CanonicalizedSlots | Should -Be 1   # only the program-rule condition
            $r.Package['programRules'][0]['condition'] | Should -BeExactly "d2:hasValue('NeoIPC var')"
            $r.Package['programIndicators'][0]['expression'] | Should -BeExactly 'd2:count(#{stageADM001.deUsed00001}) > 0'   # the data-item ref is untouched
        }
        It 'does not mutate the input package (transforms a clone)' {
            $pkg = New-TransformFixture
            $null = Update-NeoIPCMetadata -Package $pkg -Canonicalize -RegenerateUids
            $pkg['programRules'][0]['condition'] | Should -BeExactly 'd2:hasValue(#{NeoIPC var}) && #{NeoIPC var} != 1'
            $pkg['programs'][0]['id'] | Should -BeExactly 'progAAAA001'
        }

        Context 'UID regeneration' {
            It 'builds a bijective map over OWNED ids only (top-level + nested children, not overlay refs)' {
                $map = New-NeoIPCMetadataUidMap -Package (New-TransformFixture)
                $map.Count | Should -Be 6      # program, stage, PSDE child, dataElement, programRule, programIndicator
                $map.ContainsKey('psdeAAA0001') | Should -BeTrue -Because 'a declared nested-only child is owned'
                $map.ContainsKey('ouOverlay01') | Should -BeFalse -Because 'an absent overlay ref is not owned'
                ($map.Values | Sort-Object -Unique).Count | Should -Be 6
                foreach ($v in $map.Values) { Test-NeoIPCMetadataUid -Id $v | Should -BeTrue }
            }
            It 'keeps a case-twin pair of owned UIDs apart when minting the regeneration map' {
                # A package can carry two owned ids that differ only in case before any instance check — ids
                # are case-exact in object identity (typedEquals, BaseIdentifiableObject.java:547-548). A
                # case-folding map would mint ONE new UID for both, rewrite the second object onto the twin's
                # new UID, and count 1 where 2 are owned.
                $pkg = [ordered]@{ dataElements = @(
                        [ordered]@{ id = 'deCaseTwn01'; name = 'Twin one' },
                        [ordered]@{ id = 'decasetwn01'; name = 'Twin two' } ) }
                $r = Update-NeoIPCMetadata -Package $pkg -RegenerateUids -PassThru
                $r.RegeneratedUids | Should -Be 2
                $r.UidMap['deCaseTwn01'] | Should -Not -BeExactly $r.UidMap['decasetwn01']
                $r.Package['dataElements'][0]['id'] | Should -BeExactly $r.UidMap['deCaseTwn01']
                $r.Package['dataElements'][1]['id'] | Should -BeExactly $r.UidMap['decasetwn01']
            }
            It 'rewrites every owned id and updates structured AND expression-embedded references' {
                $r = Update-NeoIPCMetadata -Package (New-TransformFixture) -RegenerateUids -PassThru
                $p = $r.Package
                $r.RegeneratedUids | Should -Be 6
                # owned ids changed
                $p['programs'][0]['id'] | Should -Not -BeExactly 'progAAAA001'
                # structured ref updated to the new program id
                $p['programStages'][0]['program']['id'] | Should -BeExactly $r.UidMap['progAAAA001']
                $p['programStages'][0]['programStageDataElements'][0]['dataElement']['id'] | Should -BeExactly $r.UidMap['deAAAA00001']
                # expression-embedded UIDs rewritten to the new stage/dataElement ids
                $p['programIndicators'][0]['expression'] | Should -BeExactly ("#{{{0}.{1}}} > 0" -f $r.UidMap['psAAAA00001'], $r.UidMap['deAAAA00001'])
            }
            It 'leaves an absent overlay reference (org unit) untouched' {
                $r = Update-NeoIPCMetadata -Package (New-TransformFixture) -RegenerateUids -PassThru
                $r.Package['programs'][0]['organisationUnits'][0]['id'] | Should -BeExactly 'ouOverlay01'
            }
            It 'does not rewrite a UID-shaped substring embedded in a snake_case code' {
                # The code carries a token that IS an owned UID but glued into a snake_case string; the
                # '_' boundary must prevent the token replace from corrupting it.
                $owned = New-NeoIPCMetadataUid -Type 'dataElements' -NaturalKey 'boundary-probe'
                $pkg = [ordered]@{
                    programs = @([ordered]@{ id = 'progAAAA001'; code = 'NEOIPC_CORE'; name = 'C'; programType = 'WITH_REGISTRATION' })
                    dataElements = @([ordered]@{ id = $owned; code = ("PREFIX_{0}_SUFFIX" -f $owned); name = 'X'; valueType = 'TEXT' }) }
                $r = Update-NeoIPCMetadata -Package $pkg -RegenerateUids -PassThru
                $r.Package['dataElements'][0]['id'] | Should -BeExactly $r.UidMap[$owned]   # bare id field IS rewritten
                $r.Package['dataElements'][0]['code'] | Should -BeExactly ("PREFIX_{0}_SUFFIX" -f $owned)   # embedded-in-snake_case is NOT
            }
            It 'is deterministic across runs (pure mint salted by old id)' {
                $a = New-NeoIPCMetadataUidMap -Package (New-TransformFixture)
                $b = New-NeoIPCMetadataUidMap -Package (New-TransformFixture)
                foreach ($k in $a.Keys) { $a[$k] | Should -BeExactly $b[$k] }
            }
            It 'never re-mints excluded / non-closure / unmapped ids or the system default UIDs' {
                # When a full export carries the excluded (org-unit instances / PII / server-generated) and the
                # non-closure (org-unit groups / user roles) collections top-level plus the system default
                # categoryCombo (referenced by every dataElement), those must keep their UIDs so the package still
                # binds on import. bjDvmb4bfuf is a default-UID member.
                $pkg = [ordered]@{
                    programs = @([ordered]@{ id = 'progAAAA001'; code = 'NEOIPC_CORE'; name = 'C'; programType = 'WITH_REGISTRATION' })
                    dataElements = @([ordered]@{ id = 'deAAAA00001'; code = 'NEOIPC_X'; name = 'X'; valueType = 'TEXT'; categoryCombo = [ordered]@{ id = 'bjDvmb4bfuf' } })
                    categoryCombos = @([ordered]@{ id = 'bjDvmb4bfuf'; code = 'default'; name = 'default'; dataDimensionType = 'DISAGGREGATION' })
                    organisationUnits = @([ordered]@{ id = 'ouRealOrg01'; name = 'Real OU' })          # excluded (authored org-unit instances) -> keeps its UID
                    users = @([ordered]@{ id = 'userReal001'; name = 'Acct' })                          # excluded PII
                    categoryOptionCombos = @([ordered]@{ id = 'cocReal0001'; name = 'COC' })            # excluded server-generated
                    legendSets = @([ordered]@{ id = 'lgndSet0001'; name = 'L' }) }                      # unmapped top-level
                $r = Update-NeoIPCMetadata -Package $pkg -RegenerateUids -PassThru
                foreach ($keep in 'bjDvmb4bfuf', 'ouRealOrg01', 'userReal001', 'cocReal0001', 'lgndSet0001') {
                    $r.UidMap.ContainsKey($keep) | Should -BeFalse -Because "$keep must keep its UID for import binding"
                }
                $r.UidMap.ContainsKey('deAAAA00001') | Should -BeTrue -Because 'a mapped, non-default object IS owned'
                $r.UidMap.ContainsKey('progAAAA001') | Should -BeTrue
                $r.Package['dataElements'][0]['categoryCombo']['id'] | Should -BeExactly 'bjDvmb4bfuf'   # default ref preserved
                $r.Package['categoryCombos'][0]['id'] | Should -BeExactly 'bjDvmb4bfuf'
                $r.Package['organisationUnits'][0]['id'] | Should -BeExactly 'ouRealOrg01'
            }
            It 're-mints a default UID spelled in another case, which is a different object' {
                # The owned-id skip is ordinal like the id map it feeds: a UID differing from a system default
                # only in case is not that default (typedEquals, BaseIdentifiableObject.java:547-548), so it is
                # owned and re-minted — a folding skip would hold such a twin's UID in place while the id map
                # compares UIDs case-exactly.
                $pkg = [ordered]@{
                    programs = @([ordered]@{ id = 'progAAAA001'; code = 'NEOIPC_CORE'; name = 'C'; programType = 'WITH_REGISTRATION' })
                    dataElements = @([ordered]@{ id = 'deAAAA00001'; code = 'NEOIPC_X'; name = 'X'; valueType = 'TEXT'; categoryCombo = [ordered]@{ id = 'GLEVLNI9WKL' } })
                    categoryCombos = @([ordered]@{ id = 'GLEVLNI9WKL'; code = 'twin-default'; name = 'twin default'; dataDimensionType = 'DISAGGREGATION' }) }
                $r = Update-NeoIPCMetadata -Package $pkg -RegenerateUids -PassThru
                $r.UidMap.ContainsKey('GLEVLNI9WKL') | Should -BeTrue -Because 'a case twin of a default UID is a different object and is owned'
                $r.Package['categoryCombos'][0]['id'] | Should -BeExactly $r.UidMap['GLEVLNI9WKL']
                $r.Package['dataElements'][0]['categoryCombo']['id'] | Should -BeExactly $r.UidMap['GLEVLNI9WKL']
            }
        }
    }

    Describe 'Org-unit family (non-closure coverage)' {
        It 'round-trips an organisationUnit: ISO open/closed dates, parent/image id refs, derived path stripped, null PII dropped' {
            $ou = [ordered]@{ id = 'ouDept00001'; name = 'Department'; shortName = 'Dept'
                openingDate = '2020-01-01T00:00:00'; closedDate = '2025-06-15T00:00:00'; level = 4   # closedDate: a closed dept
                parent = [ordered]@{ id = 'ouHosp00001' }; image = [ordered]@{ id = 'fileRes0001' }
                path = '/ouRoot00001/ouHosp00001/ouDept00001'                               # server-derived, stripped
                address = $null; code = $null; comment = $null; geometry = $null            # anonymizer nulls, dropped
                created = '2020-01-01'; lastUpdated = '2021-01-01'; translations = @() }
            $r = Get-RowRoundTrip 'organisationUnits' $ou
            $r.Equal | Should -BeTrue -Because ($r.A + ' vs ' + $r.B)
            $r.Row['openingDate'] | Should -BeExactly '2020-01-01T00:00:00'   # ISO preserved, NOT culture-formatted
            $r.Row['closedDate'] | Should -BeExactly '2025-06-15T00:00:00'    # the closing date round-trips like openingDate
            $r.Back['parent']['id'] | Should -BeExactly 'ouHosp00001'
            $r.Back['image']['id'] | Should -BeExactly 'fileRes0001'
            $r.Back.Contains('path') | Should -BeFalse
            $r.Back.Contains('address') | Should -BeFalse
        }
        It 'drops an empty {} image dict (== absent)' {
            $ou = [ordered]@{ id = 'ouRoot00001'; name = 'Root'; shortName = 'Root'; openingDate = '2020-01-01T00:00:00'; level = 1
                image = [ordered]@{}; created = '2020' }
            $r = Get-RowRoundTrip 'organisationUnits' $ou
            $r.Equal | Should -BeTrue
            $r.Back.Contains('image') | Should -BeFalse
        }
        It 'round-trips an organisationUnitGroup (symbol/color kept), dropping the per-deployment membership' {
            $g = [ordered]@{ id = 'ougDept0001'; code = 'NEO_DEPARTMENT'; name = 'Departments'; shortName = 'Depts'; description = 'd'
                symbol = '12'; color = '#FF0000'
                organisationUnits = @([ordered]@{ id = 'ouZ99999999' }, [ordered]@{ id = 'ouA11111111' }, [ordered]@{ id = 'ouM55555555' })   # anonymized instance membership -> dropped
                sharing = [ordered]@{ public = 'r-------' }; created = '2020' }
            $r = Get-RowRoundTrip 'organisationUnitGroups' $g
            $r.Equal | Should -BeTrue -Because ($r.A + ' vs ' + $r.B)
            $r.Back.Contains('organisationUnits') | Should -BeFalse   # membership stripped -> common groups carry no members (play populates it as an overlay)
            $r.Row['color'] | Should -BeExactly '#FF0000'
        }
        It 'round-trips an organisationUnitGroupSet (bools + group refs)' {
            $gs = [ordered]@{ id = 'ougsCat0001'; code = 'NEOIPC_CATEGORY'; name = 'Category'; shortName = 'Cat'; description = 'd'
                compulsory = $true; dataDimension = $false; includeSubhierarchyInAnalytics = $true
                organisationUnitGroups = @([ordered]@{ id = 'ougDept0001' }); sharing = [ordered]@{ public = 'r-------' }; created = '2020' }
            $r = Get-RowRoundTrip 'organisationUnitGroupSets' $gs
            $r.Equal | Should -BeTrue
            $r.Row['compulsory'] | Should -BeExactly 'True'
            $r.Row['includeSubhierarchyInAnalytics'] | Should -BeExactly 'True'
        }
        It 'round-trips an organisationUnitLevel' {
            $lvl = [ordered]@{ id = 'oulLevel004'; name = 'Department'; level = 4; offlineLevels = 1; created = '2020' }
            $r = Get-RowRoundTrip 'organisationUnitLevels' $lvl
            $r.Equal | Should -BeTrue
            $r.Row['level'] | Should -BeExactly '4'
        }

        Context 'the closure does not reach the org-unit family (code-referenced, not structured)' {
            BeforeAll {
                $script:ouPkg = [ordered]@{
                    programs = @([ordered]@{ id = 'progNEOIPC1'; code = 'NEOIPC_CORE'; name = 'Core'; programType = 'WITH_REGISTRATION'
                            organisationUnits = @([ordered]@{ id = 'ouDept00001' })   # org-unit assignment ref (non-closure target)
                            programStages = @([ordered]@{ id = 'stageADM001' }) })
                    programStages = @([ordered]@{ id = 'stageADM001'; name = 'Adm'; program = [ordered]@{ id = 'progNEOIPC1' } })
                    programRules = @([ordered]@{ id = 'prRule00001'; name = 'R'; condition = "d2:inOrgUnitGroup('NEO_DEPARTMENT')"; priority = 1
                            program = [ordered]@{ id = 'progNEOIPC1' } })   # references the group by CODE, not {id}
                    organisationUnits = @([ordered]@{ id = 'ouDept00001'; name = 'Dept'; shortName = 'D'; openingDate = '2020-01-01T00:00:00'; level = 1 })
                    organisationUnitGroups = @([ordered]@{ id = 'ougDept0001'; code = 'NEO_DEPARTMENT'; name = 'Depts'; organisationUnits = @([ordered]@{ id = 'ouDept00001' }) })
                    organisationUnitGroupSets = @([ordered]@{ id = 'ougsCat0001'; code = 'NEOIPC_CATEGORY'; name = 'Cat'; organisationUnitGroups = @([ordered]@{ id = 'ougDept0001' }) })
                    organisationUnitLevels = @([ordered]@{ id = 'oulLevel001'; name = 'L1'; level = 1 })
                }
            }
            It 'excludes every org-unit-family object from the closure and the pruned package' {
                $r = Get-NeoIPCMetadataClosure -Package $script:ouPkg
                foreach ($id in 'ouDept00001', 'ougDept0001', 'ougsCat0001', 'oulLevel001') {
                    $r.IncludedIds.Contains($id) | Should -BeFalse -Because "$id is non-closure (code-referenced)"
                }
                foreach ($t in 'organisationUnits', 'organisationUnitGroups', 'organisationUnitGroupSets', 'organisationUnitLevels') {
                    $r.Package.Contains($t) | Should -BeFalse
                }
            }
            It 'does not flag the org-unit assignment ref as a dropped dependency' {
                $r = Get-NeoIPCMetadataClosure -Package $script:ouPkg
                @($r.StructuredUnresolved | ForEach-Object { $_.Uid }) | Should -Not -Contain 'ouDept00001'
            }
            It 'leaves the org-unit family out of the UID-regeneration owned set' {
                $map = New-NeoIPCMetadataUidMap -Package $script:ouPkg
                foreach ($id in 'ouDept00001', 'ougDept0001', 'ougsCat0001', 'oulLevel001') {
                    $map.ContainsKey($id) | Should -BeFalse
                }
                $map.ContainsKey('progNEOIPC1') | Should -BeTrue   # the program itself is owned
            }
        }
    }

    Describe 'Access-control config (userRoles / userGroups non-closure coverage)' {
        It 'round-trips a userRole: code, description, sorted authorities (set semantics)' {
            $role = [ordered]@{ id = 'urAdmin0001'; code = 'NEOIPC_ADMIN'; name = 'NeoIPC Admin'
                description = 'NeoIPC reporting administration.'
                authorities = @('F_NEOIPC_ADMIN', 'F_EXPORT_DATA'); restrictions = @()
                sharing = [ordered]@{ public = 'rw------' }; created = '2020'; lastUpdated = '2021'; translations = @() }
            $r = Get-RowRoundTrip 'userRoles' $role
            $r.Equal | Should -BeTrue -Because ($r.A + ' vs ' + $r.B)
            $r.Row['authorities'] | Should -BeExactly 'F_EXPORT_DATA F_NEOIPC_ADMIN'   # stringArray ordinal-sorted
            $r.Row['code'] | Should -BeExactly 'NEOIPC_ADMIN'
        }
        It 'round-trips a userRole with no code and no authorities (both absent)' {
            $role = [ordered]@{ id = 'urNothing01'; name = 'Nothing'; description = 'no rights'
                authorities = @(); restrictions = @(); created = '2020' }
            $r = Get-RowRoundTrip 'userRoles' $role
            $r.Equal | Should -BeTrue
            $r.Back.Contains('code') | Should -BeFalse           # absent code -> empty cell -> absent
            $r.Back.Contains('authorities') | Should -BeFalse    # empty array -> absent
        }
        It 'round-trips a userGroup definition, dropping the per-deployment membership' {
            $g = [ordered]@{ id = 'ugAdmins001'; code = 'NEOIPC_PATHOGEN_LIST_ADMINS'; name = 'NeoIPC Pathogen-List admins'
                users = @([ordered]@{ id = 'U2632294693' }, [ordered]@{ id = 'U1641935444' })   # anonymized membership -> dropped
                managedGroups = @([ordered]@{ id = 'ugTesters01' }, [ordered]@{ id = 'ugEditors01' })
                sharing = [ordered]@{ public = 'rw------' }; attributeValues = @(); created = '2020'; translations = @() }
            $r = Get-RowRoundTrip 'userGroups' $g
            $r.Equal | Should -BeTrue -Because ($r.A + ' vs ' + $r.B)
            $r.Back.Contains('users') | Should -BeFalse                              # membership stripped -> common groups carry no members
            $r.Row['managedGroups'] | Should -BeExactly 'ugEditors01 ugTesters01'    # idArray ordinal-sorted
        }

        Context 'the closure does not reach the access-control types (referenced only by users / stripped sharing / non-closure)' {
            BeforeAll {
                $script:acPkg = [ordered]@{
                    programs = @([ordered]@{ id = 'progNEOIPC1'; code = 'NEOIPC_CORE'; name = 'Core'; programType = 'WITH_REGISTRATION'
                            notificationTemplates = @([ordered]@{ id = 'pntTmpl0001' }) })
                    programNotificationTemplates = @([ordered]@{ id = 'pntTmpl0001'; name = 'T'
                            recipientUserGroup = [ordered]@{ id = 'ugAdmins001' } })   # closure object -> userGroup by {id}
                    userGroups = @([ordered]@{ id = 'ugAdmins001'; code = 'NEOIPC_PATHOGEN_LIST_ADMINS'; name = 'Admins' })
                    userRoles = @([ordered]@{ id = 'urAdmin0001'; code = 'NEOIPC_ADMIN'; name = 'NeoIPC Admin'; authorities = @('F_NEOIPC_ADMIN') })
                }
            }
            It 'excludes userRoles and userGroups from the closure and the pruned package' {
                $r = Get-NeoIPCMetadataClosure -Package $script:acPkg
                $r.IncludedIds.Contains('ugAdmins001') | Should -BeFalse
                $r.IncludedIds.Contains('urAdmin0001') | Should -BeFalse
                $r.Package.Contains('userGroups') | Should -BeFalse
                $r.Package.Contains('userRoles') | Should -BeFalse
            }
            It 'does not flag a notification template recipientUserGroup ref as a dropped dependency' {
                $r = Get-NeoIPCMetadataClosure -Package $script:acPkg
                @($r.StructuredUnresolved | ForEach-Object { $_.Uid }) | Should -Not -Contain 'ugAdmins001'
            }
            It 'leaves the access-control types out of the UID-regeneration owned set' {
                $map = New-NeoIPCMetadataUidMap -Package $script:acPkg
                $map.ContainsKey('ugAdmins001') | Should -BeFalse
                $map.ContainsKey('urAdmin0001') | Should -BeFalse
                $map.ContainsKey('progNEOIPC1') | Should -BeTrue   # the program itself is owned
            }
        }
    }

    Describe 'Authored org-unit reading (UID-keyed directory -> objects)' {
        BeforeAll {
            $script:ouCommon = Join-Path $TestDrive 'common-ou.csv'
            $script:ouPlay = Join-Path $TestDrive 'play-ou.csv'
            @('id,code,name,shortName,openingDate,closedDate,level,parent,image,sharing',
              'ouROOT00001,ROOT,Root,Root,2023-01-01,,1,,,',
              'ouCtryA0001,CtryA,Country A,CtryA,2023-01-01,,2,ouROOT00001,,') | Set-TestFileContent -LiteralPath $script:ouCommon -Encoding utf8
            @('id,code,name,shortName,openingDate,closedDate,level,parent,image,sharing',
              'ouCtryAH001,CtryA_TEST,Hospital A,Hosp A,2023-01-01,,3,ouCtryA0001,,',
              'ouCtryAHD01,CtryA_TEST_TEST,Dept A,Dept A,2023-01-01,,4,ouCtryAH001,,') | Set-TestFileContent -LiteralPath $script:ouPlay -Encoding utf8
        }
        It 'reads UID-keyed CSVs across files, preserving committed ids, level, and parent refs' {
            $ous = Read-NeoIPCAuthoredOrgUnit -Path $script:ouCommon, $script:ouPlay
            $ous.Count | Should -Be 4
            $byCode = @{}; $ous | ForEach-Object { $byCode[$_.code] = $_ }
            $byCode['ROOT'].id | Should -BeExactly 'ouROOT00001'              # committed UID preserved, not minted
            $byCode['ROOT'].level | Should -Be 1                              # coerced from the cell string...
            $byCode['ROOT'].level | Should -BeOfType [long]                   # ...to Int64 (int-class cells parse via [long]::Parse), not a left-over string
            $byCode['ROOT'].Contains('parent') | Should -BeFalse             # root: empty parent cell -> absent
            $byCode['CtryA'].level | Should -Be 2
            $byCode['CtryA_TEST'].level | Should -Be 3                         # parent defined in the OTHER file
            $byCode['CtryA_TEST_TEST'].level | Should -Be 4
            $byCode['CtryA_TEST_TEST']['parent']['id'] | Should -BeExactly 'ouCtryAH001'   # parent UID preserved
        }
        It 'produces valid UID-keyed content (each unit round-trips through the converter)' {
            $ous = Read-NeoIPCAuthoredOrgUnit -Path $script:ouCommon, $script:ouPlay
            foreach ($o in $ous) {
                $r = Get-RowRoundTrip 'organisationUnits' $o
                $r.Equal | Should -BeTrue -Because ($r.A + ' vs ' + $r.B)
            }
        }
        It 'throws on a missing file' {
            { Read-NeoIPCAuthoredOrgUnit -Path (Join-Path $TestDrive 'nope.csv') } | Should -Throw '*Org-unit CSV not found*'
        }
        It 'throws on a duplicate org-unit code across files (would clobber membership / assignment resolution)' {
            $a = Join-Path $TestDrive 'dupcode-a.csv'
            $b = Join-Path $TestDrive 'dupcode-b.csv'
            @('id,code,name,shortName,openingDate,closedDate,level,parent,image,sharing', 'ouDupAAAAA1,DUP,Dup A,Dup A,2023-01-01,,2,,,') | Set-TestFileContent -LiteralPath $a -Encoding utf8
            @('id,code,name,shortName,openingDate,closedDate,level,parent,image,sharing', 'ouDupBBBBB2,DUP,Dup B,Dup B,2023-01-01,,2,,,') | Set-TestFileContent -LiteralPath $b -Encoding utf8
            { Read-NeoIPCAuthoredOrgUnit -Path $a, $b } | Should -Throw "*Duplicate authored org-unit code 'DUP'*"
        }
        It 'throws on a duplicate org-unit UID across files (would collide at idScheme=UID import)' {
            $a = Join-Path $TestDrive 'dupid-a.csv'
            $b = Join-Path $TestDrive 'dupid-b.csv'
            @('id,code,name,shortName,openingDate,closedDate,level,parent,image,sharing', 'ouSameIDAA1,CODEA,A,A,2023-01-01,,2,,,') | Set-TestFileContent -LiteralPath $a -Encoding utf8
            @('id,code,name,shortName,openingDate,closedDate,level,parent,image,sharing', 'ouSameIDAA1,CODEB,B,B,2023-01-01,,2,,,') | Set-TestFileContent -LiteralPath $b -Encoding utf8
            { Read-NeoIPCAuthoredOrgUnit -Path $a, $b } | Should -Throw '*Duplicate authored org-unit UID*'
        }
        It 'throws on a malformed org-unit UID (a blank/invalid id would otherwise slip past the assembly collision guard)' {
            $bad = Join-Path $TestDrive 'badid-ou.csv'
            @('id,code,name,shortName,openingDate,closedDate,level,parent,image,sharing', 'not-a-uid,CODEX,X,X,2023-01-01,,2,,,') | Set-TestFileContent -LiteralPath $bad -Encoding utf8
            { Read-NeoIPCAuthoredOrgUnit -Path $bad } | Should -Throw '*invalid UID*'
        }
        It 'throws on a malformed parent UID' {
            $bad = Join-Path $TestDrive 'badparent-ou.csv'
            @('id,code,name,shortName,openingDate,closedDate,level,parent,image,sharing', 'ouChildAAA1,CHILD,C,C,2023-01-01,,2,badparentX,,') | Set-TestFileContent -LiteralPath $bad -Encoding utf8
            { Read-NeoIPCAuthoredOrgUnit -Path $bad } | Should -Throw '*invalid parent UID*'
        }
        It 'throws on a parent UID that is well-formed but resolves to no org unit in the set (dangling parent)' {
            $bad = Join-Path $TestDrive 'danglingparent-ou.csv'
            @('id,code,name,shortName,openingDate,closedDate,level,parent,image,sharing', 'ouChildAAA1,CHILD,Child,Child,2023-01-01,,2,ouNoSuchAA9,,') | Set-TestFileContent -LiteralPath $bad -Encoding utf8
            { Read-NeoIPCAuthoredOrgUnit -Path $bad } | Should -Throw '*unknown parent UID*'
        }
        It 'throws on a blank DHIS2 not-null field (name / shortName / openingDate)' {
            $bad = Join-Path $TestDrive 'noname-ou.csv'
            @('id,code,name,shortName,openingDate,closedDate,level,parent,image,sharing', 'ouNoNameAA1,NONAME,,Short,2023-01-01,,2,,,') | Set-TestFileContent -LiteralPath $bad -Encoding utf8
            { Read-NeoIPCAuthoredOrgUnit -Path $bad } | Should -Throw '*non-empty name*'
        }
    }

    Describe 'Authored play users (normalized code-keyed tables -> UID-keyed)' {
        BeforeAll {
            $script:uUsers = Join-Path $TestDrive 'users.csv'
            $script:uRoles = Join-Path $TestDrive 'userRoleAssignments.csv'
            $script:uOus   = Join-Path $TestDrive 'userOrgUnitAssignments.csv'
            @('username,firstName,surname',
              'play.a.1,Play,A One',
              'play.admin,Play,Admin') | Set-TestFileContent -LiteralPath $script:uUsers -Encoding utf8
            @('username,role',
              'play.a.1,NEOIPC_REPORTS',
              'play.a.1,NEOIPC_DATA_ENTRY',
              'play.admin,Superuser') | Set-TestFileContent -LiteralPath $script:uRoles -Encoding utf8
            @('username,organisationUnit',
              'play.a.1,DeptA',
              'play.admin,ROOT') | Set-TestFileContent -LiteralPath $script:uOus -Encoding utf8
            $script:roleUid = @{ 'NEOIPC_REPORTS' = 'roleBase001'; 'NEOIPC_DATA_ENTRY' = 'roleData001'; 'Superuser' = 'roleSuper01' }
            $script:ouUid = @{ 'DeptA' = 'ouDeptA0001'; 'ROOT' = 'ouRoot00001' }
        }
        It 'mints a UID per username, sets the password, and joins multi-role + org-unit assignments to all three scopes' {
            $u = ConvertFrom-NeoIPCAuthoredUserCsv -UserPath $script:uUsers -RoleAssignmentPath $script:uRoles -OrgUnitAssignmentPath $script:uOus -RoleUid $script:roleUid -OrgUnitUid $script:ouUid -Password 'district'
            $u.Count | Should -Be 2
            $byName = @{}; $u | ForEach-Object { $byName[$_.username] = $_ }
            $d = $byName['play.a.1']
            Test-NeoIPCMetadataUid -Id $d.id | Should -BeTrue
            $d.id | Should -BeExactly (New-NeoIPCMetadataUid -Type 'users' -NaturalKey 'play.a.1')
            $d.password | Should -BeExactly 'district'
            $d.firstName | Should -BeExactly 'Play'
            @($d.userRoles).Count | Should -Be 2                       # two junction rows, not an in-cell array
            ($d.userRoles | ForEach-Object { $_.id }) -join ',' | Should -BeExactly 'roleBase001,roleData001'
            $d.organisationUnits[0].id | Should -BeExactly 'ouDeptA0001'
            $d.dataViewOrganisationUnits[0].id | Should -BeExactly 'ouDeptA0001'
            $d.teiSearchOrganisationUnits[0].id | Should -BeExactly 'ouDeptA0001'
            $d.Contains('userGroups') | Should -BeFalse                # membership is group-side (group.users[]), not on the user
        }
        It 'preserves a committed UID from a UID-keyed users.csv (instead of minting)' {
            $uidUsers = Join-Path $TestDrive 'users-uid.csv'
            @('id,username,firstName,surname', 'uPreserved1,play.a.1,Play,A One') | Set-TestFileContent -LiteralPath $uidUsers -Encoding utf8
            $ur = Join-Path $TestDrive 'ur-uid.csv'
            @('username,role', 'play.a.1,NEOIPC_REPORTS') | Set-TestFileContent -LiteralPath $ur -Encoding utf8
            $uo = Join-Path $TestDrive 'uo-uid.csv'
            @('username,organisationUnit', 'play.a.1,DeptA') | Set-TestFileContent -LiteralPath $uo -Encoding utf8
            $u = ConvertFrom-NeoIPCAuthoredUserCsv -UserPath $uidUsers -RoleAssignmentPath $ur -OrgUnitAssignmentPath $uo -RoleUid $script:roleUid -OrgUnitUid $script:ouUid
            $u[0].id | Should -BeExactly 'uPreserved1'
        }
        It 'falls back to a deterministic mint when the row id is present but not a valid UID' {
            $badId = Join-Path $TestDrive 'users-badid.csv'
            @('id,username,firstName,surname', 'not-a-uid,play.a.1,Play,A One') | Set-TestFileContent -LiteralPath $badId -Encoding utf8
            $ur = Join-Path $TestDrive 'ur-badid.csv'; @('username,role', 'play.a.1,NEOIPC_REPORTS') | Set-TestFileContent -LiteralPath $ur -Encoding utf8
            $uo = Join-Path $TestDrive 'uo-badid.csv'; @('username,organisationUnit', 'play.a.1,DeptA') | Set-TestFileContent -LiteralPath $uo -Encoding utf8
            $u = ConvertFrom-NeoIPCAuthoredUserCsv -UserPath $badId -RoleAssignmentPath $ur -OrgUnitAssignmentPath $uo -RoleUid $script:roleUid -OrgUnitUid $script:ouUid
            Test-NeoIPCMetadataUid -Id $u[0].id | Should -BeTrue                                       # not the malformed 'not-a-uid'
            $u[0].id | Should -BeExactly (New-NeoIPCMetadataUid -Type 'users' -NaturalKey 'play.a.1')   # minted from the username
        }
        It 'throws on an unknown role' {
            $bad = Join-Path $TestDrive 'ur-badrole.csv'
            @('username,role', 'play.a.1,Nope', 'play.admin,Superuser') | Set-TestFileContent -LiteralPath $bad -Encoding utf8
            { ConvertFrom-NeoIPCAuthoredUserCsv -UserPath $script:uUsers -RoleAssignmentPath $bad -OrgUnitAssignmentPath $script:uOus -RoleUid $script:roleUid -OrgUnitUid $script:ouUid } | Should -Throw '*unknown role*'
        }
        It 'throws on an unknown org unit' {
            $bad = Join-Path $TestDrive 'uo-badou.csv'
            @('username,organisationUnit', 'play.a.1,Nowhere', 'play.admin,ROOT') | Set-TestFileContent -LiteralPath $bad -Encoding utf8
            { ConvertFrom-NeoIPCAuthoredUserCsv -UserPath $script:uUsers -RoleAssignmentPath $script:uRoles -OrgUnitAssignmentPath $bad -RoleUid $script:roleUid -OrgUnitUid $script:ouUid } | Should -Throw '*unknown org unit*'
        }
        It 'throws on a user with no role assignment (DHIS2 requires at least one)' {
            $noRole = Join-Path $TestDrive 'ur-norole.csv'
            @('username,role', 'play.admin,Superuser') | Set-TestFileContent -LiteralPath $noRole -Encoding utf8   # play.a.1 has no role row
            { ConvertFrom-NeoIPCAuthoredUserCsv -UserPath $script:uUsers -RoleAssignmentPath $noRole -OrgUnitAssignmentPath $script:uOus -RoleUid $script:roleUid -OrgUnitUid $script:ouUid } | Should -Throw '*no userRoles*'
        }
        It 'throws on an assignment targeting a user absent from users.csv' {
            $dangling = Join-Path $TestDrive 'ur-dangling.csv'
            @('username,role', 'play.a.1,NEOIPC_REPORTS', 'play.admin,Superuser', 'play.ghost,NEOIPC_REPORTS') | Set-TestFileContent -LiteralPath $dangling -Encoding utf8
            { ConvertFrom-NeoIPCAuthoredUserCsv -UserPath $script:uUsers -RoleAssignmentPath $dangling -OrgUnitAssignmentPath $script:uOus -RoleUid $script:roleUid -OrgUnitUid $script:ouUid } | Should -Throw '*unknown user*'
        }
        It 'throws on a duplicate username in users.csv' {
            $dup = Join-Path $TestDrive 'users-dup.csv'
            @('username,firstName,surname', 'd,Xx,Xx', 'd,Yy,Yy') | Set-TestFileContent -LiteralPath $dup -Encoding utf8
            $dr = Join-Path $TestDrive 'ur-for-dup.csv'
            @('username,role', 'd,NEOIPC_REPORTS') | Set-TestFileContent -LiteralPath $dr -Encoding utf8
            $do = Join-Path $TestDrive 'uo-for-dup.csv'
            @('username,organisationUnit', 'd,DeptA') | Set-TestFileContent -LiteralPath $do -Encoding utf8
            { ConvertFrom-NeoIPCAuthoredUserCsv -UserPath $dup -RoleAssignmentPath $dr -OrgUnitAssignmentPath $do -RoleUid $script:roleUid -OrgUnitUid $script:ouUid } | Should -Throw '*Duplicate*'
        }
        It 'throws on a firstName/surname shorter than 2 characters (DHIS2 @PropertyRange min)' {
            $shortName = Join-Path $TestDrive 'users-short.csv'
            @('username,firstName,surname', 'play.x,P,One') | Set-TestFileContent -LiteralPath $shortName -Encoding utf8   # firstName 'P' is 1 char
            $ur = Join-Path $TestDrive 'ur-short.csv'
            @('username,role', 'play.x,NEOIPC_REPORTS') | Set-TestFileContent -LiteralPath $ur -Encoding utf8
            $uo = Join-Path $TestDrive 'uo-short.csv'
            @('username,organisationUnit', 'play.x,DeptA') | Set-TestFileContent -LiteralPath $uo -Encoding utf8
            { ConvertFrom-NeoIPCAuthoredUserCsv -UserPath $shortName -RoleAssignmentPath $ur -OrgUnitAssignmentPath $uo -RoleUid $script:roleUid -OrgUnitUid $script:ouUid } | Should -Throw '*at least 2 characters*'
        }
        It 'compiles two usernames that differ only in case as two users with their own assignments' {
            # DHIS2's default username lookup is a bare equality: DefaultUserService.java:214 delegates
            # with ignoreCase = false, and only that branch's query omits lower()
            # (HibernateUserStore.java:434-437). The compiler must not fold two users.csv rows whose
            # usernames differ only in case into one account, whatever the instance's database does.
            $twins = Join-Path $TestDrive 'users-twins.csv'
            @('username,firstName,surname', 'play.twin,Play,Twin', 'Play.Twin,Play,Other') | Set-TestFileContent -LiteralPath $twins -Encoding utf8
            $tr = Join-Path $TestDrive 'ur-twins.csv'
            @('username,role', 'play.twin,NEOIPC_REPORTS', 'Play.Twin,Superuser') | Set-TestFileContent -LiteralPath $tr -Encoding utf8
            $to = Join-Path $TestDrive 'uo-twins.csv'
            @('username,organisationUnit', 'play.twin,DeptA', 'Play.Twin,ROOT') | Set-TestFileContent -LiteralPath $to -Encoding utf8
            $u = ConvertFrom-NeoIPCAuthoredUserCsv -UserPath $twins -RoleAssignmentPath $tr -OrgUnitAssignmentPath $to -RoleUid $script:roleUid -OrgUnitUid $script:ouUid
            $lower = @($u | Where-Object { [string]$_.username -ceq 'play.twin' })
            $upper = @($u | Where-Object { [string]$_.username -ceq 'Play.Twin' })
            $lower.Count | Should -Be 1
            $upper.Count | Should -Be 1
            $lower[0].id | Should -BeExactly (New-NeoIPCMetadataUid -Type 'users' -NaturalKey 'play.twin')
            $upper[0].id | Should -BeExactly (New-NeoIPCMetadataUid -Type 'users' -NaturalKey 'Play.Twin')
            $lower[0].userRoles[0].id | Should -BeExactly 'roleBase001'   # its own rows, not the case-twin's
            $upper[0].userRoles[0].id | Should -BeExactly 'roleSuper01'
            $lower[0].organisationUnits[0].id | Should -BeExactly 'ouDeptA0001'
            $upper[0].organisationUnits[0].id | Should -BeExactly 'ouRoot00001'
        }
    }

    Describe 'Authored group memberships (overlays applied group-side)' {
        BeforeAll {
            # A minimal hierarchy exercising all three structural identity groups + the _TEST/_TEST_TEST split.
            $script:gmOu = Join-Path $TestDrive 'gm-ou.csv'
            @('id,code,name,shortName,openingDate,closedDate,level,parent,image,sharing',
              'ouNEOIPC001,NEOIPC,Root,Root,2023-01-01,,1,,,',
              'ouCtryA0001,CtryA,Country A,CtryA,2023-01-01,,2,ouNEOIPC001,,',
              'ouCtryB0001,CtryB,Country B,CtryB,2023-01-01,,2,ouNEOIPC001,,',
              'ouCtryAH001,CtryA_TEST,Hospital A,Hosp A,2023-01-01,,3,ouCtryA0001,,',
              'ouCtryAHD01,CtryA_TEST_TEST,Dept A,Dept A,2023-01-01,,4,ouCtryAH001,,') | Set-TestFileContent -LiteralPath $script:gmOu -Encoding utf8
            $script:gmOrgUnits = Read-NeoIPCAuthoredOrgUnit -Path $script:gmOu
            $script:gmIdByCode = @{}; $script:gmOrgUnits | ForEach-Object { $script:gmIdByCode[$_.code] = $_.id }

            # Synthetic users (via the user compiler) for the user-group membership map.
            $uUsers = Join-Path $TestDrive 'gm-users.csv'
            @('username,firstName,surname', 'play.a.1,Play,A One', 'play.admin,Play,Admin') | Set-TestFileContent -LiteralPath $uUsers -Encoding utf8
            $uRoles = Join-Path $TestDrive 'gm-roles.csv'
            @('username,role', 'play.a.1,NEOIPC_REPORTS', 'play.admin,Superuser') | Set-TestFileContent -LiteralPath $uRoles -Encoding utf8
            $uOus = Join-Path $TestDrive 'gm-userous.csv'
            @('username,organisationUnit', 'play.a.1,CtryA_TEST_TEST', 'play.admin,NEOIPC') | Set-TestFileContent -LiteralPath $uOus -Encoding utf8
            $script:gmUsers = ConvertFrom-NeoIPCAuthoredUserCsv -UserPath $uUsers -RoleAssignmentPath $uRoles -OrgUnitAssignmentPath $uOus -RoleUid @{ 'NEOIPC_REPORTS' = 'roleBase001'; 'Superuser' = 'roleSuper01' } -OrgUnitUid @{ 'CtryA_TEST_TEST' = 'ouDeptA0001'; 'NEOIPC' = 'ouRoot00001' }
            $script:gmIdByUser = @{}; $script:gmUsers | ForEach-Object { $script:gmIdByUser[$_.username] = $_.id }
        }
        It 'derives the three structural identity groups from the hierarchy (suffix + level), no _TEST/_TEST_TEST overlap' {
            $m = ConvertFrom-NeoIPCAuthoredOrgUnitGroupMembership -OrgUnit $script:gmOrgUnits
            @($m['COUNTRY']) | Should -Be @($script:gmIdByCode['CtryA'], $script:gmIdByCode['CtryB'])
            @($m['HOSPITAL']) | Should -Be @($script:gmIdByCode['CtryA_TEST'])
            @($m['NEO_DEPARTMENT']) | Should -Be @($script:gmIdByCode['CtryA_TEST_TEST'])
            @($m['HOSPITAL']) | Should -Not -Contain $script:gmIdByCode['CtryA_TEST_TEST']   # the department is NOT also a hospital
        }
        It 'keeps a level-2 unit whose code differs from TEST_UNITS only in case in COUNTRY' {
            # The container exclusion must compare exactly: DHIS2's getByCode applies a bare equality to
            # the code, so 'test_units' is a second level-2 unit, not the container, and joins COUNTRY.
            $ou = Join-Path $TestDrive 'gm-case-ou.csv'
            @('id,code,name,shortName,openingDate,closedDate,level,parent,image,sharing',
              'ouNEOIPC001,NEOIPC,Root,Root,2023-01-01,,1,,,',
              'ouTESTU0001,TEST_UNITS,Explore,Explore,2023-01-01,,2,ouNEOIPC001,,',
              'outestu0002,test_units,Unit T,Unit T,2023-01-01,,2,ouNEOIPC001,,') | Set-TestFileContent -LiteralPath $ou -Encoding utf8
            $units = Read-NeoIPCAuthoredOrgUnit -Path $ou
            $idByCode = [System.Collections.Hashtable]::new([System.StringComparer]::Ordinal)   # the fixture must not fold the case-twin pair it tests
            $units | ForEach-Object { $idByCode[$_.code] = $_.id }
            $m = ConvertFrom-NeoIPCAuthoredOrgUnitGroupMembership -OrgUnit $units
            @($m['COUNTRY']) | Should -Contain $idByCode['test_units']
            @($m['COUNTRY']) | Should -Not -Contain $idByCode['TEST_UNITS']
        }
        It 'merges authored domain memberships, resolving org-unit code to its minted UID' {
            $dom = Join-Path $TestDrive 'gm-domain.csv'
            @('organisationUnitGroup,organisationUnit',
              'WORLD_BANK_CLASS_H_FY_2026,CtryA',
              'REFERENCE_CENTRE,CtryA_TEST_TEST') | Set-TestFileContent -LiteralPath $dom -Encoding utf8
            $m = ConvertFrom-NeoIPCAuthoredOrgUnitGroupMembership -OrgUnit $script:gmOrgUnits -MembershipPath $dom
            @($m['WORLD_BANK_CLASS_H_FY_2026']) | Should -Be @($script:gmIdByCode['CtryA'])
            @($m['REFERENCE_CENTRE']) | Should -Be @($script:gmIdByCode['CtryA_TEST_TEST'])
            @($m['COUNTRY']).Count | Should -Be 2                                              # structural still present
        }
        It 'merges domain memberships from multiple junction files (common World-Bank + play designations)' {
            $common = Join-Path $TestDrive 'gm-common-mem.csv'
            @('organisationUnitGroup,organisationUnit', 'WORLD_BANK_CLASS_H_FY_2025,CtryA') | Set-TestFileContent -LiteralPath $common -Encoding utf8
            $play = Join-Path $TestDrive 'gm-play-mem.csv'
            @('organisationUnitGroup,organisationUnit', 'TEST_UNITS,CtryA_TEST_TEST') | Set-TestFileContent -LiteralPath $play -Encoding utf8
            $m = ConvertFrom-NeoIPCAuthoredOrgUnitGroupMembership -OrgUnit $script:gmOrgUnits -MembershipPath $common, $play
            @($m['WORLD_BANK_CLASS_H_FY_2025']) | Should -Be @($script:gmIdByCode['CtryA'])
            @($m['TEST_UNITS']) | Should -Be @($script:gmIdByCode['CtryA_TEST_TEST'])
        }
        It 'de-duplicates a member listed by both the structural rule and a domain row' {
            $dom = Join-Path $TestDrive 'gm-dup.csv'
            @('organisationUnitGroup,organisationUnit', 'COUNTRY,CtryA') | Set-TestFileContent -LiteralPath $dom -Encoding utf8
            $m = ConvertFrom-NeoIPCAuthoredOrgUnitGroupMembership -OrgUnit $script:gmOrgUnits -MembershipPath $dom
            @($m['COUNTRY']).Count | Should -Be 2                                              # CtryA not listed twice
        }
        It 'throws on a domain membership row naming an org unit not in the hierarchy' {
            $dom = Join-Path $TestDrive 'gm-badou.csv'
            @('organisationUnitGroup,organisationUnit', 'TEST_UNITS,NOPE') | Set-TestFileContent -LiteralPath $dom -Encoding utf8
            { ConvertFrom-NeoIPCAuthoredOrgUnitGroupMembership -OrgUnit $script:gmOrgUnits -MembershipPath $dom } | Should -Throw '*unknown org unit*'
        }
        It 'compiles user-group memberships, resolving username to the authored user UID' {
            $ug = Join-Path $TestDrive 'gm-usergroups.csv'
            @('userGroup,username',
              'NEOIPC,play.a.1',
              'NEOIPC,play.admin',
              'NEOIPC_USER_MANAGERS,play.admin') | Set-TestFileContent -LiteralPath $ug -Encoding utf8
            $m = ConvertFrom-NeoIPCAuthoredUserGroupMembership -MembershipPath $ug -User $script:gmUsers
            @($m['NEOIPC']) | Should -Be @($script:gmIdByUser['play.a.1'], $script:gmIdByUser['play.admin'])
            @($m['NEOIPC_USER_MANAGERS']) | Should -Be @($script:gmIdByUser['play.admin'])
        }
        It 'throws on a user-group membership row naming an unknown user' {
            $ug = Join-Path $TestDrive 'gm-baduser.csv'
            @('userGroup,username', 'NEOIPC,play.ghost') | Set-TestFileContent -LiteralPath $ug -Encoding utf8
            { ConvertFrom-NeoIPCAuthoredUserGroupMembership -MembershipPath $ug -User $script:gmUsers } | Should -Throw '*unknown user*'
        }
        It 'applies org-unit-group membership group-side as {id} refs, leaving member-less groups untouched' {
            $groups = @(
                [ordered]@{ id = 'gOUG000001'; code = 'COUNTRY'; name = 'Country' },
                [ordered]@{ id = 'gOUG000002'; code = 'HOSPITAL'; name = 'Hospital' },
                [ordered]@{ id = 'gOUG000003'; code = 'NEO_DEPARTMENT'; name = 'Neonatology Department' },
                [ordered]@{ id = 'gOUG000004'; code = 'NEOIPC_SPAIN'; name = 'NeoIPC Spain' }   # no membership entry
            )
            $m = ConvertFrom-NeoIPCAuthoredOrgUnitGroupMembership -OrgUnit $script:gmOrgUnits
            Set-NeoIPCGroupMembership -Group $groups -Membership $m -MemberProperty 'organisationUnits' | Should -Be 3
            $dept = $groups | Where-Object { $_.code -eq 'NEO_DEPARTMENT' }
            @($dept.organisationUnits).Count | Should -Be 1
            $dept.organisationUnits[0].id | Should -BeExactly $script:gmIdByCode['CtryA_TEST_TEST']
            ($groups | Where-Object { $_.code -eq 'NEOIPC_SPAIN' }).Contains('organisationUnits') | Should -BeFalse
        }
        It 'applies user-group membership group-side onto userGroup objects' {
            $ug = Join-Path $TestDrive 'gm-ug-apply.csv'
            @('userGroup,username', 'NEOIPC,play.a.1', 'NEOIPC,play.admin') | Set-TestFileContent -LiteralPath $ug -Encoding utf8
            $m = ConvertFrom-NeoIPCAuthoredUserGroupMembership -MembershipPath $ug -User $script:gmUsers
            $groups = @([ordered]@{ id = 'ug00000001'; code = 'NEOIPC'; name = 'NeoIPC' }, [ordered]@{ id = 'ug00000002'; code = 'NEOIPC_SPAIN'; name = 'NeoIPC Spain' })
            Set-NeoIPCGroupMembership -Group $groups -Membership $m -MemberProperty 'users' | Should -Be 1
            @(($groups | Where-Object { $_.code -eq 'NEOIPC' }).users).Count | Should -Be 2
            ($groups | Where-Object { $_.code -eq 'NEOIPC_SPAIN' }).Contains('users') | Should -BeFalse
        }
        It 'throws when a membership names a group absent from the package' {
            $m = [ordered]@{ 'NOPE_GROUP' = @('x') }
            { Set-NeoIPCGroupMembership -Group @([ordered]@{ id = 'g000000001'; code = 'HOSPITAL' }) -Membership $m -MemberProperty 'organisationUnits' } | Should -Throw '*not present*'
        }
        It 'keeps org-unit and group codes that differ only in case apart' {
            # Read-NeoIPCAuthoredOrgUnit already keeps codes case-exact (its Ordinal seenCode), and the
            # membership resolver it feeds must do the same: a folded map binds a code to the UID
            # written last.
            $ou = Join-Path $TestDrive 'twins-ou.csv'
            @('id,code,name,shortName,openingDate,closedDate,level,parent,image,sharing',
              'ouNEOIPC001,NEOIPC,Root,Root,2023-01-01,,1,,,',
              'ouWardA0001,WardA,Ward A,WardA,2023-01-01,,4,ouNEOIPC001,,',
              'ouwardA0001,wardA,Ward a,Ward a,2023-01-01,,4,ouNEOIPC001,,') | Set-TestFileContent -LiteralPath $ou -Encoding utf8
            $units = Read-NeoIPCAuthoredOrgUnit -Path $ou
            $dom = Join-Path $TestDrive 'twins-domain.csv'
            @('organisationUnitGroup,organisationUnit',
              'ClassX,WardA',
              'classx,wardA') | Set-TestFileContent -LiteralPath $dom -Encoding utf8
            $m = ConvertFrom-NeoIPCAuthoredOrgUnitGroupMembership -OrgUnit $units -MembershipPath $dom
            $byKey = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::Ordinal)
            foreach ($k in $m.Keys) { $byKey[[string]$k] = @($m[$k]) }
            $byKey.Keys.Count | Should -Be 2                                          # 'ClassX' and 'classx' stay two groups
            $byKey['ClassX'] | Should -BeExactly @('ouWardA0001')                    # each row resolved to its exact-case org unit (-Be is case-insensitive)
            $byKey['classx'] | Should -BeExactly @('ouwardA0001')
        }
        It 'binds user-group membership by exact username and exact group code' {
            $twinUsers = @(
                [ordered]@{ id = 'uTwinLower1'; username = 'twin.one' },
                [ordered]@{ id = 'uTwinUpper1'; username = 'Twin.One' }
            )
            $ug = Join-Path $TestDrive 'twins-ug.csv'
            @('userGroup,username',
              'NurseGroup,twin.one',
              'nurseGroup,Twin.One') | Set-TestFileContent -LiteralPath $ug -Encoding utf8
            $m = ConvertFrom-NeoIPCAuthoredUserGroupMembership -MembershipPath $ug -User $twinUsers
            $byKey = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::Ordinal)
            foreach ($k in $m.Keys) { $byKey[[string]$k] = @($m[$k]) }
            $byKey.Keys.Count | Should -Be 2                                          # a case-insensitive map would fold the two group codes into one
            $byKey['NurseGroup'] | Should -Be @('uTwinLower1')
            $byKey['nurseGroup'] | Should -Be @('uTwinUpper1')
            $groups = @([ordered]@{ id = 'ugTwinL0001'; code = 'NurseGroup'; name = 'Nurses' },
                        [ordered]@{ id = 'ugTwinU0001'; code = 'nurseGroup'; name = 'Nurses (case-twin code)' })
            Set-NeoIPCGroupMembership -Group $groups -Membership $m -MemberProperty 'users' | Should -Be 2
            @($groups[0].users) | ForEach-Object { $_.id } | Should -Be @('uTwinLower1')   # the case-twin group got its own member
            @($groups[1].users) | ForEach-Object { $_.id } | Should -Be @('uTwinUpper1')
        }
        It 'keeps each case-twin org-unit group its own members once through the de-dup index' {
            $ou = Join-Path $TestDrive 'twinsets-ou.csv'
            @('id,code,name,shortName,openingDate,closedDate,level,parent,image,sharing',
              'ouNEOIPC001,NEOIPC,Root,Root,2023-01-01,,1,,,',
              'ouWardA0001,WardA,Ward A,WardA,2023-01-01,,4,ouNEOIPC001,,',
              'ouWardB0001,WardB,Ward B,WardB,2023-01-01,,4,ouNEOIPC001,,') | Set-TestFileContent -LiteralPath $ou -Encoding utf8
            $units = Read-NeoIPCAuthoredOrgUnit -Path $ou
            $dom = Join-Path $TestDrive 'twinsets-domain.csv'
            @('organisationUnitGroup,organisationUnit',
              'ClassX,WardA',
              'classx,WardB',
              'ClassX,WardA') | Set-TestFileContent -LiteralPath $dom -Encoding utf8
            $m = ConvertFrom-NeoIPCAuthoredOrgUnitGroupMembership -OrgUnit $units -MembershipPath $dom
            $byKey = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::Ordinal)
            foreach ($k in $m.Keys) { $byKey[[string]$k] = @($m[$k]) }
            $byKey['ClassX'] | Should -BeExactly @('ouWardA0001')    # the repeated row dedups inside the twin's own index
            $byKey['classx'] | Should -BeExactly @('ouWardB0001')
        }
        It 'keeps each case-twin user group its own members once through the de-dup index' {
            $twoUsers = @(
                [ordered]@{ id = 'uMemOne0001'; username = 'member.one' },
                [ordered]@{ id = 'uMemTwo0001'; username = 'member.two' }
            )
            $ug = Join-Path $TestDrive 'twinsets-ug.csv'
            @('userGroup,username',
              'NurseGroup,member.one',
              'nurseGroup,member.one',
              'NurseGroup,member.two',
              'nurseGroup,member.two') | Set-TestFileContent -LiteralPath $ug -Encoding utf8
            $m = ConvertFrom-NeoIPCAuthoredUserGroupMembership -MembershipPath $ug -User $twoUsers
            $byKey = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::Ordinal)
            foreach ($k in $m.Keys) { $byKey[[string]$k] = @($m[$k]) }
            $byKey['NurseGroup'] | Should -BeExactly @('uMemOne0001', 'uMemTwo0001')
            $byKey['nurseGroup'] | Should -BeExactly @('uMemOne0001', 'uMemTwo0001')
        }
    }

    Describe 'Play-package assembly (Join + collision + group-side membership)' {
        BeforeEach {
            # A minimal captured config: a closure type, the non-closure group/role definitions, and a
            # server-generated combo. Rebuilt per test because Join mutates it in place.
            $script:asmConfig = [ordered]@{
                programs               = @([ordered]@{ id = 'prog0000001'; code = 'NEOIPC_CORE'; name = 'Core' })
                organisationUnitGroups = @(
                    [ordered]@{ id = 'oug0000001'; code = 'HOSPITAL'; name = 'Hospital' },
                    [ordered]@{ id = 'oug0000002'; code = 'COUNTRY'; name = 'Country' },
                    [ordered]@{ id = 'oug0000003'; code = 'NEO_DEPARTMENT'; name = 'Neonatology Department' })
                userGroups             = @([ordered]@{ id = 'ug00000001'; code = 'NEOIPC'; name = 'NeoIPC' })
                categoryOptionCombos   = @([ordered]@{ id = 'coc0000001'; name = 'default' })
            }
            $script:asmOus = @(
                [ordered]@{ id = 'ou00000001'; code = 'AT'; level = 2 },
                [ordered]@{ id = 'ou00000002'; code = 'AT_TEST'; level = 3 },
                [ordered]@{ id = 'ou00000003'; code = 'AT_TEST_TEST'; level = 4 })
            $script:asmUsers = @([ordered]@{ id = 'usr0000001'; username = 'play.a' })
        }
        It 'recursively collects object and reference ids' {
            $node = [ordered]@{ id = 'aaaaaaaaaa1'; child = [ordered]@{ id = 'bbbbbbbbbb2' }; list = @([ordered]@{ id = 'cccccccccc3'; ref = [ordered]@{ id = 'dddddddddd4' } }) }
            $acc = [System.Collections.Generic.HashSet[string]]::new()
            Add-NeoIPCMetadataId -Node $node -Accumulator $acc
            $acc.Count | Should -Be 4
            $acc.Contains('dddddddddd4') | Should -BeTrue
        }
        It 'stitches authored org units / users in, drops server-generated combos, applies memberships group-side' {
            $oug = ConvertFrom-NeoIPCAuthoredOrgUnitGroupMembership -OrgUnit $script:asmOus   # structural: COUNTRY/HOSPITAL/NEO_DEPARTMENT
            $ug = [ordered]@{ NEOIPC = @('usr0000001') }
            $pkg = Join-NeoIPCMetadataPackage -Config $script:asmConfig -OrgUnit $script:asmOus -User $script:asmUsers -OrgUnitGroupMembership $oug -UserGroupMembership $ug
            $pkg.Contains('categoryOptionCombos') | Should -BeFalse
            @($pkg['organisationUnits']).Count | Should -Be 3
            @($pkg['users']).Count | Should -Be 1
            ($pkg['organisationUnitGroups'] | Where-Object { $_.code -eq 'HOSPITAL' }).organisationUnits[0].id | Should -BeExactly 'ou00000002'
            ($pkg['organisationUnitGroups'] | Where-Object { $_.code -eq 'COUNTRY' }).organisationUnits[0].id | Should -BeExactly 'ou00000001'
            ($pkg['userGroups'] | Where-Object { $_.code -eq 'NEOIPC' }).users[0].id | Should -BeExactly 'usr0000001'
        }
        It 'throws when an authored org-unit UID collides with a captured object id' {
            $collide = @([ordered]@{ id = 'prog0000001'; code = 'X_TEST'; level = 3 })   # same id as the program
            { Join-NeoIPCMetadataPackage -Config $script:asmConfig -OrgUnit $collide -User @() -OrgUnitGroupMembership ([ordered]@{}) -UserGroupMembership ([ordered]@{}) } | Should -Throw '*collides*'
        }
        It 'throws when an authored user UID collides with an authored org-unit UID (cross-check)' {
            $u = @([ordered]@{ id = 'ou00000001'; username = 'clash' })   # same id as the AT org unit
            { Join-NeoIPCMetadataPackage -Config $script:asmConfig -OrgUnit $script:asmOus -User $u -OrgUnitGroupMembership ([ordered]@{}) -UserGroupMembership ([ordered]@{}) } | Should -Throw '*collides*'
        }
        It 'fails loud (does not silently drop) when a membership names a group type wholly absent from the config' {
            $config = [ordered]@{ programs = @([ordered]@{ id = 'prog0000001'; code = 'NEOIPC_CORE'; name = 'Core' }) }   # no organisationUnitGroups type at all
            $mem = [ordered]@{ NEO_DEPARTMENT = @('ou00000003') }
            { Join-NeoIPCMetadataPackage -Config $config -OrgUnit $script:asmOus -User $script:asmUsers -OrgUnitGroupMembership $mem -UserGroupMembership ([ordered]@{}) } | Should -Throw '*not present*'
        }
    }

    Describe 'New-NeoIPCMetadataPackage (public assembler: export-free directory read; production / -Play)' {
        BeforeAll {
            # A minimal canonical directory — the build reads it ALONE (no export). common/ carries the config the
            # assembler needs: the org-unit scaffold (root + AT country), the userRoles (role-code -> UID map), the
            # sharing profile the generated option-domain takes, and the three structural org-unit groups the derived
            # membership lands on. play/ carries the synthetic test
            # hierarchy (AT_TEST hospital + AT_TEST_TEST dept, one user). No membership files -> exercises the
            # optional-file guards; the only memberships are the structural COUNTRY/HOSPITAL/NEO_DEPARTMENT
            # derivation off the codes.
            $script:asmDir = Join-Path $TestDrive 'asm-mdir'
            $commonDir = Join-Path $script:asmDir 'common'
            $playDir = Join-Path $script:asmDir 'play'
            New-Item -ItemType Directory -Path $commonDir -Force | Out-Null
            New-Item -ItemType Directory -Path $playDir -Force | Out-Null
            @('id,code,name,shortName,openingDate,closedDate,level,parent,image,sharing',
              'ouNEOIPC001,NEOIPC,NeoIPC,NeoIPC,2023-01-01,,1,,,',
              'ouAT0000001,AT,Austria,Austria,2023-01-01,,2,ouNEOIPC001,,') | Set-TestFileContent -LiteralPath (Join-Path $commonDir 'organisationUnits.csv') -Encoding utf8
            @('id,code,name,sharing',
              'roleBase001,NEOIPC_REPORTS,Reports,',
              'roleData001,NEOIPC_DATA_ENTRY,Data entry,') | Set-TestFileContent -LiteralPath (Join-Path $commonDir 'userRoles.csv') -Encoding utf8
            @('PUBLIC_READ:', '  public: "r-------"') | Set-TestFileContent -LiteralPath (Join-Path $commonDir 'sharing.yaml') -Encoding utf8
            @('id,code,name,sharing',
              'oug0000001,HOSPITAL,Hospital,',
              'oug0000002,COUNTRY,Country,',
              'oug0000003,NEO_DEPARTMENT,Neonatology Department,') | Set-TestFileContent -LiteralPath (Join-Path $commonDir 'organisationUnitGroups.csv') -Encoding utf8
            @('id,code,name,shortName,openingDate,closedDate,level,parent,image,sharing',
              'ouATTEST001,AT_TEST,Hospital,Hospital,2023-01-01,,3,ouAT0000001,,',
              'ouATTESTT01,AT_TEST_TEST,Dept,Dept,2023-01-01,,4,ouATTEST001,,') | Set-TestFileContent -LiteralPath (Join-Path $playDir 'organisationUnits.csv') -Encoding utf8
            @('id,username,firstName,surname', 'usrPlayAT01,play.at.user1,Play,AT User 1') | Set-TestFileContent -LiteralPath (Join-Path $playDir 'users.csv') -Encoding utf8
            @('username,role', 'play.at.user1,NEOIPC_REPORTS', 'play.at.user1,NEOIPC_DATA_ENTRY') | Set-TestFileContent -LiteralPath (Join-Path $playDir 'userRoleAssignments.csv') -Encoding utf8
            @('username,organisationUnit', 'play.at.user1,AT_TEST_TEST') | Set-TestFileContent -LiteralPath (Join-Path $playDir 'userOrgUnitAssignments.csv') -Encoding utf8
        }
        It 'assembles the play variant from common + play, preserving committed UIDs and resolving role codes' {
            $res = New-NeoIPCMetadataPackage -MetadataDirectory $script:asmDir -Play -SkipGeneration -PassThru -WarningAction SilentlyContinue
            $res.OrgUnitCount | Should -Be 4          # 2 common + 2 play
            $res.UserCount | Should -Be 1
            $pkg = $res.Package
            @($pkg['organisationUnits']).Count | Should -Be 4
            @($pkg['users']).Count | Should -Be 1
            $pkg['users'][0]['id'] | Should -BeExactly 'usrPlayAT01'                                       # committed UID preserved
            @($pkg['users'][0]['userRoles'] | ForEach-Object { [string]$_['id'] } | Sort-Object) | Should -Be @('roleBase001', 'roleData001')   # role CODE -> directory UID
            ($pkg['organisationUnitGroups'] | Where-Object { $_.code -eq 'COUNTRY' }).organisationUnits[0].id | Should -BeExactly 'ouAT0000001'
            ($pkg['organisationUnitGroups'] | Where-Object { $_.code -eq 'HOSPITAL' }).organisationUnits[0].id | Should -BeExactly 'ouATTEST001'
            ($pkg['organisationUnitGroups'] | Where-Object { $_.code -eq 'NEO_DEPARTMENT' }).organisationUnits[0].id | Should -BeExactly 'ouATTESTT01'
        }
        It 'emits JSON (no -PassThru) carrying the assembled org units' {
            $json = New-NeoIPCMetadataPackage -MetadataDirectory $script:asmDir -Play -SkipGeneration -WarningAction SilentlyContinue
            $json | Should -Match '"organisationUnits"'
        }
        It 'refuses no two directory roles whose names differ only in case' {
            # The assignment file resolves roles by code, and the pair imports as two distinct roles on the instance:
            # DHIS2 2.40.12 runs PostgreSQL, whose unique constraint on the role name is case-sensitive
            # (UserRole.hbm.xml:18; dhis-support-hibernate ships the PostgreSQL dialect for deployment and an H2
            # dialect for tests).
            $twinDir = Join-Path $TestDrive 'asm-twin-roles'
            $twinCommon = Join-Path $twinDir 'common'
            New-Item -ItemType Directory -Path $twinCommon -Force | Out-Null
            @('id,code,name,sharing', 'roleTwin001,NEOIPC_TWIN_ONE,NeoIPC Data,', 'roleTwin002,NEOIPC_TWIN_TWO,NEOIPC DATA,') | Set-TestFileContent -LiteralPath (Join-Path $twinCommon 'userRoles.csv') -Encoding utf8
            $msg = $null
            try {
                New-NeoIPCMetadataPackage -MetadataDirectory $twinDir -SkipGeneration -PassThru -WarningAction SilentlyContinue | Out-Null
            } catch { $msg = $_.Exception.Message }
            "$msg" | Should -Not -BeLike '*Two user roles*'
        }
        It 'refuses two directory roles that carry one code with <Case>' -ForEach @(
            @{ Case = 'different ids'; Rows = @('roleCode001,NEOIPC_DUP,Role one,', 'roleCode002,NEOIPC_DUP,Role two,'); Expected = "*carry the code 'NEOIPC_DUP' (roles 'roleCode001' and 'roleCode002')*" }
            @{ Case = 'blank ids'; Rows = @(',NEOIPC_DUP,Role one,', ',NEOIPC_DUP,Role two,'); Expected = "*carry the code 'NEOIPC_DUP' (roles '' and '')*" }
        ) {
            # An assignment naming the code could mean either role, and two blank ids cannot show one role listed twice.
            $codeDir = Join-Path $TestDrive "asm-code-roles-$($Case -replace '\W', '')"
            $codeCommon = Join-Path $codeDir 'common'
            New-Item -ItemType Directory -Path $codeCommon -Force | Out-Null
            @(@('id,code,name,sharing') + $Rows) | Set-TestFileContent -LiteralPath (Join-Path $codeCommon 'userRoles.csv') -Encoding utf8
            $msg = $null
            try {
                New-NeoIPCMetadataPackage -MetadataDirectory $codeDir -SkipGeneration -PassThru -WarningAction SilentlyContinue | Out-Null
            } catch { $msg = $_.Exception.Message }
            $msg | Should -Not -BeNullOrEmpty -Because 'the build must refuse two roles under one code'
            ($msg -clike $Expected) | Should -BeTrue
        }
        It 'refuses no two directory roles whose codes differ only in case' {
            # Codes are case-exact in DHIS2, so the role map keeps the pair apart.
            $caseDir = Join-Path $TestDrive 'asm-code-case-roles'
            $caseCommon = Join-Path $caseDir 'common'
            New-Item -ItemType Directory -Path $caseCommon -Force | Out-Null
            @('id,code,name,sharing', 'roleCase001,NEOIPC_CASE,Role one,', 'roleCase002,neoipc_case,Role two,') | Set-TestFileContent -LiteralPath (Join-Path $caseCommon 'userRoles.csv') -Encoding utf8
            $msg = $null
            try {
                New-NeoIPCMetadataPackage -MetadataDirectory $caseDir -SkipGeneration -PassThru -WarningAction SilentlyContinue | Out-Null
            } catch { $msg = $_.Exception.Message }
            "$msg" | Should -Not -BeLike '*Two user roles*'
        }
        It 'refuses two directory roles that share a name with different ids' {
            # The instance refuses an identical pair only at import, mid-deployment; a refused build stops the
            # deployment before anything goes out.
            $dupDir = Join-Path $TestDrive 'asm-dup-roles'
            $dupCommon = Join-Path $dupDir 'common'
            New-Item -ItemType Directory -Path $dupCommon -Force | Out-Null
            @('id,name,sharing', 'roleDup0001,NeoIPC Data,', 'roleDup0002,NeoIPC Data,') | Set-TestFileContent -LiteralPath (Join-Path $dupCommon 'userRoles.csv') -Encoding utf8
            $msg = $null
            try {
                New-NeoIPCMetadataPackage -MetadataDirectory $dupDir -SkipGeneration -PassThru -WarningAction SilentlyContinue | Out-Null
            } catch { $msg = $_.Exception.Message }
            $msg | Should -Not -BeNullOrEmpty -Because 'the build must refuse two roles sharing a name'
            # Case-exact and order-pinned: the refusal names both ids with their spellings, as the directory lists them.
            ($msg -clike "*named 'NeoIPC Data' and 'NeoIPC Data' (roles 'roleDup0001' and 'roleDup0002')*") | Should -BeTrue
        }
        It 'refuses two directory roles that share a name with blank ids' {
            # Two blank ids are no identity: equality of emptiness cannot show one object listed twice.
            $blankDir = Join-Path $TestDrive 'asm-blank-roles'
            $blankCommon = Join-Path $blankDir 'common'
            New-Item -ItemType Directory -Path $blankCommon -Force | Out-Null
            @('id,name,sharing', ',NeoIPC Data,', ',NeoIPC Data,') | Set-TestFileContent -LiteralPath (Join-Path $blankCommon 'userRoles.csv') -Encoding utf8
            $msg = $null
            try {
                New-NeoIPCMetadataPackage -MetadataDirectory $blankDir -SkipGeneration -PassThru -WarningAction SilentlyContinue | Out-Null
            } catch { $msg = $_.Exception.Message }
            $msg | Should -Not -BeNullOrEmpty -Because 'two rows under one name without ids cannot be shown to be one role'
            # Case-exact: equality of emptiness is the hole — the refusal must fire on the blank pair as listed.
            ($msg -clike "*named 'NeoIPC Data' and 'NeoIPC Data' (roles '' and '')*") | Should -BeTrue
        }
        It 'without -SkipGeneration, splices the generated option-domain into the package (exercises the generation branch)' {
            # The four option-domain generators are mocked so the branch runs without the YAML / antibiotics sources.
            Mock New-NeoIPCPathogenOptionSet { [ordered]@{ optionSets = @([ordered]@{ id = 'osPbuild'; code = 'NEOIPC_PATHOGENS' }); options = @([ordered]@{ id = 'optP0build'; code = '0'; optionSet = [ordered]@{ id = 'osPbuild' } }) } }
            Mock New-NeoIPCAntimicrobialOptionSet { [ordered]@{ optionSets = @([ordered]@{ id = 'osAbxbuild'; code = 'NEOIPC_ANTIMICROBIAL_SUBSTANCES' }); options = @() } }
            Mock New-NeoIPCAntibioticOptionGroup { [ordered]@{ optionGroups = @([ordered]@{ id = 'ogAtcbuild'; code = 'J01AA' }) } }
            Mock New-NeoIPCAntibioticOptionGroupSet { [ordered]@{ optionGroupSets = @([ordered]@{ id = 'ogsAtcbuild'; code = 'ATC5' }) } }
            $res = New-NeoIPCMetadataPackage -MetadataDirectory $script:asmDir -Play -PassThru -WarningAction SilentlyContinue
            @($res.Package['optionSets'] | Where-Object { [string]$_['code'] -eq 'NEOIPC_PATHOGENS' }).Count | Should -Be 1
            @($res.Package['optionGroups'] | Where-Object { [string]$_['id'] -eq 'ogAtcbuild' }).Count | Should -Be 1
            Should -Invoke New-NeoIPCAntibioticOptionGroupSet -Times 1
        }
        It 'production (no overlay) is the install base — config + groups/roles, no org units or users' {
            $res = New-NeoIPCMetadataPackage -MetadataDirectory $script:asmDir -SkipGeneration -PassThru -WarningAction SilentlyContinue
            $res.OrgUnitCount | Should -Be 0
            $res.UserCount | Should -Be 0
            @($res.Package['organisationUnitGroups']).Count | Should -Be 3      # the group DEFINITIONS are still carried
            @($res.Package['userRoles']).Count | Should -Be 2
        }
        It 'resolves a play user assigned Superuser to DHIS2''s own first-start role, which the package does not define' {
            $suDir = Join-Path $TestDrive 'asm-superuser'
            Copy-Item -LiteralPath $script:asmDir -Destination $suDir -Recurse
            @('id,username,firstName,surname', 'usrPlayAT01,play.at.user1,Play,AT User 1', 'usrPlayAdm1,play.admin,Play,Admin') |
                Set-TestFileContent -LiteralPath (Join-Path $suDir 'play/users.csv') -Encoding utf8
            @('username,role', 'play.at.user1,NEOIPC_DATA_ENTRY', 'play.admin,Superuser') | Set-TestFileContent -LiteralPath (Join-Path $suDir 'play/userRoleAssignments.csv') -Encoding utf8
            @('username,organisationUnit', 'play.at.user1,AT_TEST_TEST', 'play.admin,AT_TEST_TEST') | Set-TestFileContent -LiteralPath (Join-Path $suDir 'play/userOrgUnitAssignments.csv') -Encoding utf8
            $res = New-NeoIPCMetadataPackage -MetadataDirectory $suDir -Play -SkipGeneration -PassThru -WarningAction SilentlyContinue
            $admin = @($res.Package['users'] | Where-Object { $_['username'] -eq 'play.admin' })[0]
            @($admin['userRoles'] | ForEach-Object { [string]$_['id'] }) | Should -Be @('yrB6vc5Ip3r')
            @($res.Package['userRoles'] | Where-Object { [string]$_['id'] -eq 'yrB6vc5Ip3r' }).Count | Should -Be 0
        }
        It 'throws when the directory defines DHIS2''s first-start Superuser role' {
            $defDir = Join-Path $TestDrive 'asm-defines-superuser'
            Copy-Item -LiteralPath $script:asmDir -Destination $defDir -Recurse
            @('id,code,name,sharing', 'roleData001,NEOIPC_DATA_ENTRY,Data entry,', 'yrB6vc5Ip3r,Superuser,Superuser,') |
                Set-TestFileContent -LiteralPath (Join-Path $defDir 'common/userRoles.csv') -Encoding utf8
            { New-NeoIPCMetadataPackage -MetadataDirectory $defDir -Play -SkipGeneration -WarningAction SilentlyContinue } | Should -Throw "*first-start Superuser role*"
        }
        It 'production throws when the -OverlayPath does not exist' {
            { New-NeoIPCMetadataPackage -MetadataDirectory $script:asmDir -OverlayPath (Join-Path $TestDrive 'no-such-overlay') -WarningAction SilentlyContinue } | Should -Throw '*Overlay directory not found*'
        }
        It 'throws when the directory carries a retired rule written inert but still listing its actions' {
            # The build ships directory rows verbatim, so a miswritten retirement (condition 'false' with actions
            # still listed) must stop the production artifact rather than reach an instance, where the deployment
            # would re-create those dead actions under the rule the retirement was written to silence.
            $misDir = Join-Path $TestDrive 'asm-misinert'
            Copy-Item -LiteralPath $script:asmDir -Destination $misDir -Recurse
            $misCommon = Join-Path $misDir 'common'
            @('id,code,name,condition,priority,programRuleActions',
              'aWPufeaxUBf,,NeoIPC HAP - set pathogen attribute variables,false,,acHapAggr01') | Set-TestFileContent -LiteralPath (Join-Path $misCommon 'programRules.csv') -Encoding utf8
            @('id,programRule,programRuleActionType',
              'acHapAggr01,aWPufeaxUBf,ASSIGN') | Set-TestFileContent -LiteralPath (Join-Path $misCommon 'programRuleActions.csv') -Encoding utf8
            { New-NeoIPCMetadataPackage -MetadataDirectory $misDir -Play -SkipGeneration -PassThru -WarningAction SilentlyContinue } | Should -Throw '*written inert*lists actions*'
        }
        It 'throws when the directory carries the retired rule still live' {
            # The directory ships its rows verbatim, so a live retired row reaches the instance as live metadata:
            # the deployment keeps the rule running and the retirement silently never happens.
            $liveDir = Join-Path $TestDrive 'asm-live-retired'
            Copy-Item -LiteralPath $script:asmDir -Destination $liveDir -Recurse
            @('id,code,name,condition,priority,programRuleActions',
              'aWPufeaxUBf,,NeoIPC HAP - set pathogen attribute variables,#{Some program data element},,acHapAggr01') | Set-TestFileContent -LiteralPath (Join-Path (Join-Path $liveDir 'common') 'programRules.csv') -Encoding utf8
            @('id,programRule,programRuleActionType',
              'acHapAggr01,aWPufeaxUBf,ASSIGN') | Set-TestFileContent -LiteralPath (Join-Path (Join-Path $liveDir 'common') 'programRuleActions.csv') -Encoding utf8
            { New-NeoIPCMetadataPackage -MetadataDirectory $liveDir -Play -SkipGeneration -PassThru -WarningAction SilentlyContinue } | Should -Throw "*is retired but the directory carries its condition as*"
        }
        It 'throws when the directory spells the retired rule inert condition with the wrong case' {
            # 'False' is a parse failure to DHIS2, never a false condition: the row is neither live nor inert, and
            # shipping it would leave a broken rule where the retirement was intended.
            $caseDir = Join-Path $TestDrive 'asm-case-retired'
            Copy-Item -LiteralPath $script:asmDir -Destination $caseDir -Recurse
            @('id,code,name,condition,priority,programRuleActions',
              'aWPufeaxUBf,,NeoIPC HAP - set pathogen attribute variables,False,,') | Set-TestFileContent -LiteralPath (Join-Path (Join-Path $caseDir 'common') 'programRules.csv') -Encoding utf8
            { New-NeoIPCMetadataPackage -MetadataDirectory $caseDir -Play -SkipGeneration -PassThru -WarningAction SilentlyContinue } | Should -Throw '*write the condition exactly*false* or drop the row*'
        }
        It 'throws when the directory carries the inert retired row under another UID' {
            # The row exists to land the inert write on the deployed rule, so its UID is part of the shape the
            # read checks: under an id that differs other than in case the package would build and the mistake
            # would surface only as E4057 failing the whole import at deployment. The comparison is ordinal:
            # the deployment hook compares UIDs ignoring case, so a case variant of the deployed UID is refused
            # here, not caught downstream.
            $uidDir = Join-Path $TestDrive 'asm-uid-retired'
            Copy-Item -LiteralPath $script:asmDir -Destination $uidDir -Recurse
            @('id,code,name,condition,priority,programRuleActions',
              'rlHapAggr99,,NeoIPC HAP - set pathogen attribute variables,false,,') | Set-TestFileContent -LiteralPath (Join-Path (Join-Path $uidDir 'common') 'programRules.csv') -Encoding utf8
            { New-NeoIPCMetadataPackage -MetadataDirectory $uidDir -Play -SkipGeneration -PassThru -WarningAction SilentlyContinue } | Should -Throw '*retired under UID*'
            $caseDir = Join-Path $TestDrive 'asm-uidcase-retired'
            Copy-Item -LiteralPath $script:asmDir -Destination $caseDir -Recurse
            @('id,code,name,condition,priority,programRuleActions',
              'AwpufeaxUBf,,NeoIPC HAP - set pathogen attribute variables,false,,') | Set-TestFileContent -LiteralPath (Join-Path (Join-Path $caseDir 'common') 'programRules.csv') -Encoding utf8
            { New-NeoIPCMetadataPackage -MetadataDirectory $caseDir -Play -SkipGeneration -PassThru -WarningAction SilentlyContinue } | Should -Throw '*retired under UID*'
        }
        It 'refuses a case variant of the retired NAME under another UID like the exact spelling' {
            # DHIS2 matches program-rule names ignoring case when it refuses a duplicate (E4057,
            # ProgramRuleObjectBundleHook.java:59-63), so a row carrying the retired name in another
            # case is that same retired rule and the read must not let it through as ordinary metadata.
            # The refusal itself comes from the read's own retired-UID check, which compares the UID
            # case-sensitively and needs no instance to fire; the hook only tells the read why the two
            # spellings are one rule. The guard folds the name it looks up but keeps the UID comparison
            # ordinal.
            $nameDir = Join-Path $TestDrive 'asm-namecase-retired'
            Copy-Item -LiteralPath $script:asmDir -Destination $nameDir -Recurse
            @('id,code,name,condition,priority,programRuleActions',
              'rlHapAggr99,,neoipc hap - SET Pathogen attribute variables,false,,') | Set-TestFileContent -LiteralPath (Join-Path (Join-Path $nameDir 'common') 'programRules.csv') -Encoding utf8
            { New-NeoIPCMetadataPackage -MetadataDirectory $nameDir -Play -SkipGeneration -PassThru -WarningAction SilentlyContinue } | Should -Throw '*retired under UID*'
        }
        It 'holds out a retired rule from the comparator across a case variant of its name' {
            # The comparator judges the retirement by name, so a side that spells the name in another case is
            # the same retirement: an ACTIVE export side against the directory's inert write stays a legitimate
            # pair (rule 1 of the comparator's three numbered retired-rule rules), not a Changed. The variant
            # carries the deployed UID, and the hook's duplicate-name check skips a UID-equal rule
            # (ProgramRuleObjectBundleHook.java:59), so the instance takes the other spelling as an update on
            # the deployed rule — a read of a live instance can carry it.
            $inert = [ordered]@{ programRules = @([ordered]@{ id = 'aWPufeaxUBf'; name = 'NeoIPC HAP - set pathogen attribute variables'; condition = 'false'; programRuleActions = @() }) }
            $liveVariant = [ordered]@{ programRules = @([ordered]@{ id = 'aWPufeaxUBf'; name = 'neoipc hap - SET Pathogen attribute variables'; condition = 'true'; programRuleActions = @() }) }
            @(Compare-NeoIPCMetadataCore -Reference $inert -Difference $liveVariant).Count | Should -Be 0
            @(Compare-NeoIPCMetadataCore -Reference $liveVariant -Difference $inert).Count | Should -Be 0
        }
        It 'reports a retired pair whose two sides spell the name in different case exactly once' {
            # Both sides carry the retirement inert and differ in the name's letter case: the retirement maps
            # resolve either spelling to one slot, so the pair is one pair and the name-case drift surfaces as one
            # Changed. A case-sensitive union of the two sides' keys visits the pair once per spelling and adds
            # the same record twice, which callers that count deltas (the per-type Changed counts, the round-trip
            # gate) would see as two differences for one rule.
            $inert = [ordered]@{ programRules = @([ordered]@{ id = 'aWPufeaxUBf'; name = 'NeoIPC HAP - set pathogen attribute variables'; condition = 'false'; programRuleActions = @() }) }
            $drifted = [ordered]@{ programRules = @([ordered]@{ id = 'aWPufeaxUBf'; name = 'neoipc hap - SET Pathogen attribute variables'; condition = 'false'; programRuleActions = @() }) }
            @(Compare-NeoIPCMetadataCore -Reference $inert -Difference $drifted | Where-Object { $_.Kind -eq 'Changed' }).Count | Should -Be 1
            @(Compare-NeoIPCMetadataCore -Reference $drifted -Difference $inert | Where-Object { $_.Kind -eq 'Changed' }).Count | Should -Be 1
        }
        It 'throws when the UID map carries no deployed UID for a retired name' {
            # Every retired name is a deployed rule, so a name in the set without its UID in the map is an
            # incomplete retirement record — the guard must refuse rather than stand down and ship the shape
            # its own change exists to catch.
            $noUidDir = Join-Path $TestDrive 'asm-nouid-retired'
            Copy-Item -LiteralPath $script:asmDir -Destination $noUidDir -Recurse
            @('id,code,name,condition,priority,programRuleActions',
              'aWPufeaxUBf,,NeoIPC HAP - set pathogen attribute variables,false,,') | Set-TestFileContent -LiteralPath (Join-Path (Join-Path $noUidDir 'common') 'programRules.csv') -Encoding utf8
            $saved = $script:NeoIPCMetadataRetiredRuleUids['NeoIPC HAP - set pathogen attribute variables']
            $script:NeoIPCMetadataRetiredRuleUids.Remove('NeoIPC HAP - set pathogen attribute variables')
            try {
                { New-NeoIPCMetadataPackage -MetadataDirectory $noUidDir -Play -SkipGeneration -PassThru -WarningAction SilentlyContinue } | Should -Throw '*no deployed UID recorded*'
                # The comparator is strict the same way: with no deployed UID recorded, a condition-'false' row
                # cannot be the inert write, so it is miswritten and the live opposite compares against it instead
                # of holding the name out — hand-built packages, since a directory holding this name never gets
                # past the read above.
                $unjudged = [ordered]@{ programRules = @([ordered]@{ id = 'rlHapAggr01'; name = 'NeoIPC HAP - set pathogen attribute variables'; condition = 'false'; programRuleActions = @() }) }
                $liveCopy = [ordered]@{ programRules = @([ordered]@{ id = 'rlHapAggr01'; name = 'NeoIPC HAP - set pathogen attribute variables'; condition = 'true'; programRuleActions = @() }) }
                @(Compare-NeoIPCMetadataCore -Reference $unjudged -Difference $liveCopy).Count | Should -Be 1
                @(Compare-NeoIPCMetadataCore -Reference $liveCopy -Difference $unjudged).Count | Should -Be 1
            }
            finally {
                $script:NeoIPCMetadataRetiredRuleUids['NeoIPC HAP - set pathogen attribute variables'] = $saved
            }
        }
        It 'throws when the directory carries two rows of the retired name' {
            # One retirement is one row; a second live row beside the inert one would ship a duplicate name that
            # DHIS2 only rejects at deployment (E4057), aborting the whole import there instead of here.
            $twoDir = Join-Path $TestDrive 'asm-two-retired'
            Copy-Item -LiteralPath $script:asmDir -Destination $twoDir -Recurse
            @('id,code,name,condition,priority,programRuleActions',
              'rlHapAggr01,,NeoIPC HAP - set pathogen attribute variables,false,,',
              'rlHapAggr99,,NeoIPC HAP - set pathogen attribute variables,#{Some program data element},,') | Set-TestFileContent -LiteralPath (Join-Path (Join-Path $twoDir 'common') 'programRules.csv') -Encoding utf8
            { New-NeoIPCMetadataPackage -MetadataDirectory $twoDir -Play -SkipGeneration -PassThru -WarningAction SilentlyContinue } | Should -Throw '*carries 2 rows for the retired program rule*'
        }
        It 'ConvertTo-NeoIPCMetadataJson refuses the same miswritten retired rows it reads' {
            # The JSON half shares the directory read, so the round-trip gate and the refresh see the same refusal
            # as the build — a miswritten row cannot pass through the write side unread.
            $misDir = Join-Path $TestDrive 'asm-json-refusal'
            Copy-Item -LiteralPath $script:asmDir -Destination $misDir -Recurse
            $misCommon = Join-Path $misDir 'common'
            @('id,code,name,condition,priority,programRuleActions',
              'aWPufeaxUBf,,NeoIPC HAP - set pathogen attribute variables,false,,acHapAggr01') | Set-TestFileContent -LiteralPath (Join-Path $misCommon 'programRules.csv') -Encoding utf8
            @('id,programRule,programRuleActionType',
              'acHapAggr01,aWPufeaxUBf,ASSIGN') | Set-TestFileContent -LiteralPath (Join-Path $misCommon 'programRuleActions.csv') -Encoding utf8
            { ConvertTo-NeoIPCMetadataJson -Path $misCommon } | Should -Throw '*written inert*lists actions*'
        }
        It 'throws when the directory keeps an inert retired rule but its action rows survive beside it' {
            # The same fault in the directory's own shape: the rule row reads as a finished inert write, but
            # the action rows still point at it and ship verbatim, so the deployment re-attaches them to the
            # supposedly-inert rule.
            $rowDir = Join-Path $TestDrive 'asm-inert-rows'
            Copy-Item -LiteralPath $script:asmDir -Destination $rowDir -Recurse
            $rowCommon = Join-Path $rowDir 'common'
            @('id,code,name,condition,priority,programRuleActions',
              'aWPufeaxUBf,,NeoIPC HAP - set pathogen attribute variables,false,,') | Set-TestFileContent -LiteralPath (Join-Path $rowCommon 'programRules.csv') -Encoding utf8
            @('id,programRule,programRuleActionType',
              'acHapAggr01,aWPufeaxUBf,ASSIGN') | Set-TestFileContent -LiteralPath (Join-Path $rowCommon 'programRuleActions.csv') -Encoding utf8
            { New-NeoIPCMetadataPackage -MetadataDirectory $rowDir -Play -SkipGeneration -PassThru -WarningAction SilentlyContinue } | Should -Throw '*written inert*action rows are still present*'
        }
        It 'production reads the supplied -OverlayPath instead of play/' {
            # An overlay with a DIFFERENT user set proves the overlay (not play/) is the variant source.
            $overlay = Join-Path $TestDrive 'asm-prod-overlay'
            New-Item -ItemType Directory -Path $overlay -Force | Out-Null
            Copy-Item (Join-Path $playDir 'organisationUnits.csv') (Join-Path $overlay 'organisationUnits.csv')
            @('id,username,firstName,surname', 'usrProdX0001,prod.x.1,Prod,X One', 'usrProdX0002,prod.x.2,Prod,X Two') | Set-TestFileContent -LiteralPath (Join-Path $overlay 'users.csv') -Encoding utf8
            @('username,role', 'prod.x.1,NEOIPC_DATA_ENTRY', 'prod.x.2,NEOIPC_DATA_ENTRY') | Set-TestFileContent -LiteralPath (Join-Path $overlay 'userRoleAssignments.csv') -Encoding utf8
            @('username,organisationUnit', 'prod.x.1,AT_TEST_TEST', 'prod.x.2,AT_TEST_TEST') | Set-TestFileContent -LiteralPath (Join-Path $overlay 'userOrgUnitAssignments.csv') -Encoding utf8
            $res = New-NeoIPCMetadataPackage -MetadataDirectory $script:asmDir -OverlayPath $overlay -SkipGeneration -PassThru -WarningAction SilentlyContinue
            $res.UserCount | Should -Be 2                                                                  # the overlay's users
            @($res.Package['users'] | ForEach-Object { [string]$_['username'] } | Sort-Object) | Should -Be @('prod.x.1', 'prod.x.2')
        }
        It '-Play and -OverlayPath are mutually exclusive (parameter sets)' {
            { New-NeoIPCMetadataPackage -MetadataDirectory $script:asmDir -Play -OverlayPath $TestDrive -SkipGeneration -WarningAction SilentlyContinue } | Should -Throw
        }
        It 'throws when the metadata directory is missing' {
            { New-NeoIPCMetadataPackage -MetadataDirectory (Join-Path $TestDrive 'no-such-dir') -WarningAction SilentlyContinue } | Should -Throw '*Metadata directory not found*'
        }
        It 'throws when the common/ subdirectory is missing' {
            $bare = Join-Path $TestDrive 'asm-bare'
            New-Item -ItemType Directory -Path (Join-Path $bare 'play') -Force | Out-Null
            { New-NeoIPCMetadataPackage -MetadataDirectory $bare -Play -WarningAction SilentlyContinue } | Should -Throw '*Common metadata directory not found*'
        }
        Context '-Manifest (top-level package manifest)' {
            It 'prepends the manifest as the FIRST top-level key, leaving the assembled package intact' {
                $manifest = [ordered]@{ name = 'NEOIPC_CORE_TRK_test'; code = 'NEOIPC_CORE'; type = 'TRK'; version = '9.9.9'; DHIS2Version = '2.40.3.2' }
                $res = New-NeoIPCMetadataPackage -MetadataDirectory $script:asmDir -SkipGeneration -Manifest $manifest -PassThru -WarningAction SilentlyContinue
                @($res.Package.Keys)[0] | Should -BeExactly 'package'                 # emitted first (local readability choice; field names follow WHO)
                $res.Package['package']['code'] | Should -BeExactly 'NEOIPC_CORE'
                $res.Package['package']['DHIS2Version'] | Should -BeExactly '2.40.3.2'
                @($res.Package['userRoles']).Count | Should -Be 2                      # the rest of the package is untouched
            }
            It 'omits the package key entirely when -Manifest is not supplied' {
                $res = New-NeoIPCMetadataPackage -MetadataDirectory $script:asmDir -SkipGeneration -PassThru -WarningAction SilentlyContinue
                $res.Package.Contains('package') | Should -BeFalse
            }
            It 'emits the manifest first in the JSON output (no -PassThru)' {
                $manifest = [ordered]@{ name = 'NEOIPC_CORE_TRK_test'; code = 'NEOIPC_CORE'; type = 'TRK' }
                $json = New-NeoIPCMetadataPackage -MetadataDirectory $script:asmDir -SkipGeneration -Manifest $manifest -Compress -WarningAction SilentlyContinue
                $json | Should -Match '^\{"package":'
            }
            It 'preserves the existing top-level key order after the prepend (determinism invariant)' {
                $base = New-NeoIPCMetadataPackage -MetadataDirectory $script:asmDir -SkipGeneration -PassThru -WarningAction SilentlyContinue
                $originalKeys = @($base.Package.Keys)
                $manifest = [ordered]@{ name = 'NEOIPC_CORE_TRK_test'; code = 'NEOIPC_CORE' }
                $res = New-NeoIPCMetadataPackage -MetadataDirectory $script:asmDir -SkipGeneration -Manifest $manifest -PassThru -WarningAction SilentlyContinue
                @($res.Package.Keys) | Should -Be (@('package') + $originalKeys)      # package prepended, the rest in their original order
            }
        }
    }

    Describe 'Type-map bases (DHIS2 Identifiable/Nameable factoring)' {
        # Guards the factoring that mirrors DHIS2 BaseIdentifiableObject -> BaseNameableObject. The failure it
        # prevents is the trackedEntityTypes-shortName drop (DHIS2 2.42 E4000): a type re-spelling the name-family
        # instead of sourcing it from the shared base can silently omit a member.
        It 'IdentifiableBase is exactly code, name in order' {
            @($script:NeoIPCMetadataIdentifiableBase.Keys) | Should -Be @('code', 'name')
        }
        It 'NameableBase extends IdentifiableBase with shortName + description, in order' {
            @($script:NeoIPCMetadataNameableBase.Keys) | Should -Be @('code', 'name', 'shortName', 'description')
            foreach ($k in $script:NeoIPCMetadataIdentifiableBase.Keys) {
                $script:NeoIPCMetadataNameableBase.Contains($k) | Should -BeTrue -Because "NameableBase must be a superset of IdentifiableBase"
            }
        }
        It 'each type gets an independent copy of the base (a per-type edit cannot corrupt the shared base)' {
            [object]::ReferenceEquals($script:NeoIPCMetadataTypeMaps['optionGroups'].Properties, $script:NeoIPCMetadataNameableBase) | Should -BeFalse
            $script:NeoIPCMetadataNameableBase.Count | Should -Be 4
        }
        It 'full-nameable types source the name-family from the base (code,name,shortName,description prefix)' {
            # The currently-coded nameable types; trackedEntityTypes joins this list once it authors a code.
            $fullNameable = @('optionGroups', 'programs', 'programIndicators', 'attributes',
                'organisationUnitGroups', 'organisationUnitGroupSets')
            foreach ($t in $fullNameable) {
                @(@($script:NeoIPCMetadataTypeMaps[$t].Properties.Keys)[0..3]) |
                    Should -Be @('code', 'name', 'shortName', 'description') -Because "$t should open with the nameable base"
            }
        }
        It 'the formName exception (dataElements / trackedEntityAttributes) keeps the name-family explicit with formName interleaved' {
            foreach ($t in 'dataElements', 'trackedEntityAttributes') {
                @(@($script:NeoIPCMetadataTypeMaps[$t].Properties.Keys)[0..4]) |
                    Should -Be @('code', 'name', 'shortName', 'formName', 'description') -Because "$t interleaves formName, so it cannot use the nameable base"
            }
        }
        It 'EmbeddedObject nested types carry no code (DHIS2 never resolves them by code)' {
            foreach ($t in 'programStageDataElements', 'programTrackedEntityAttributes',
                'trackedEntityTypeAttributes', 'analyticsPeriodBoundaries') {
                $script:NeoIPCMetadataTypeMaps[$t].Properties.Contains('code') | Should -BeFalse -Because "$t is an EmbeddedObject"
            }
        }
    }

    Describe 'Translation property/token model (intersection with the type maps)' {
        It 'derives translatable fields as type-map Properties intersect the translatable-property table' {
            $f = Get-NeoIPCMetadataTranslatableField -Type 'organisationUnitGroups'
            @($f | ForEach-Object { $_.Property }) | Should -Be @('name', 'shortName', 'description')
            @($f | ForEach-Object { $_.Token }) | Should -Be @('NAME', 'SHORT_NAME', 'DESCRIPTION')
        }
        It 'maps a property to its literal DHIS2 token, not a generic uppercase' {
            $f = Get-NeoIPCMetadataTranslatableField -Type 'programs'
            ($f | Where-Object { $_.Property -eq 'enrollmentDateLabel' }).Token | Should -BeExactly 'ENROLLMENT_DATE_LABEL'
            $nt = Get-NeoIPCMetadataTranslatableField -Type 'programNotificationTemplates'
            ($nt | Where-Object { $_.Property -eq 'subjectTemplate' }).Token | Should -BeExactly 'SUBJECT_TEMPLATE'
        }
        It 'omits a translatable base property the type map does not carry (options has no shortName)' {
            @(Get-NeoIPCMetadataTranslatableField -Type 'options' | ForEach-Object { $_.Property }) | Should -Be @('name')
        }
        It 'returns no fields for a non-translatable type' {
            (Get-NeoIPCMetadataTranslatableField -Type 'analyticsPeriodBoundaries').Count | Should -Be 0
        }
        It 'offers a rule''s messages for translation, but not the names of rules and rule variables' {
            # A translated variable name stops every rule that uses the variable: Capture and Tracker Capture look it
            # up by its displayName, while the rule's expression names it in English. The content of an ASSIGN action
            # is such a name as well.
            $pkg = [ordered]@{
                programRules         = @([ordered]@{ id = 'prRule00001'; code = 'NEOIPC_RULE'; name = 'Rule name'; description = 'Rule description' })
                programRuleVariables = @([ordered]@{ id = 'pvVar000001'; code = 'NEOIPC_VAR'; name = 'Variable name' })
                programRuleActions   = @(
                    [ordered]@{ id = 'paAction001'; content = 'Message'; programRuleActionType = 'SHOWERROR'; programRule = [ordered]@{ id = 'prRule00001' } }
                    [ordered]@{ id = 'paAssign001'; content = '#{Variable name}'; programRuleActionType = 'ASSIGN'; programRule = [ordered]@{ id = 'prRule00001' } }
                )
            }
            @(Get-NeoIPCMetadataTranslationUnit -Package $pkg | ForEach-Object { $_.Msgctxt }) |
                Should -Be @('programRuleActions/paAction001/CONTENT')
        }
        It 'offers a user role''s name for translation, but not its description, which DHIS2 shows untranslated' {
            $role = [ordered]@{ id = 'urReports01'; code = 'NEOIPC_REPORTS'; name = 'Reports'; description = 'Reads the reports' }
            @(Get-NeoIPCMetadataTranslationUnit -Package ([ordered]@{ userRoles = @($role) }) | ForEach-Object { $_.Msgctxt }) |
                Should -Be @('userRoles/NEOIPC_REPORTS/NAME')
            $po = Read-NeoIPCMetadataPoText -Text (New-LanguagePoText -Locale 'de' -Translation @{
                    'userRoles/NEOIPC_REPORTS/NAME'        = @{ Msgid = 'Reports'; Msgstr = 'Berichte' }
                    'userRoles/NEOIPC_REPORTS/DESCRIPTION' = @{ Msgid = 'Reads the reports'; Msgstr = 'Liest die Berichte' } })
            $translated = Add-NeoIPCMetadataTranslationToPackage -Package ([ordered]@{ userRoles = @($role) }) -PoByLocale @{ de = $po }
            @($translated['userRoles'][0]['translations'] | ForEach-Object { "$($_['property'])=$($_['value'])" }) | Should -Be @('NAME=Berichte')
        }
        It 'leaves a rule, a rule variable, and an assignment without a translation, whether the catalogue or the package <Source> one' -ForEach @(
            @{ Source = 'holds' }, @{ Source = 'brings along' }
        ) {
            $brought = { param($property, $value) if ($Source -ceq 'brings along') { @([ordered]@{ property = $property; locale = 'de'; value = $value }) } }
            $pkg = [ordered]@{
                programRules         = @([ordered]@{ id = 'prRule00001'; code = 'NEOIPC_RULE'; name = 'Rule name'; translations = (& $brought 'NAME' 'Regelname') })
                programRuleVariables = @([ordered]@{ id = 'pvVar000001'; code = 'NEOIPC_VAR'; name = 'Variable name'; translations = (& $brought 'NAME' 'Variablenname') })
                programRuleActions   = @(
                    [ordered]@{ id = 'paAction001'; content = 'Message'; programRuleActionType = 'SHOWERROR'; programRule = [ordered]@{ id = 'prRule00001' }; translations = (& $brought 'CONTENT' 'Alte Meldung') }
                    [ordered]@{ id = 'paAssign001'; content = '#{Variable name}'; programRuleActionType = 'ASSIGN'; programRule = [ordered]@{ id = 'prRule00001' }; translations = (& $brought 'CONTENT' '#{Variablenname}') }
                )
            }
            $catalogue = @{ 'programRuleActions/paAction001/CONTENT' = @{ Msgid = 'Message'; Msgstr = 'Meldung' } }
            if ($Source -ceq 'holds') {
                $catalogue['programRules/NEOIPC_RULE/NAME'] = @{ Msgid = 'Rule name'; Msgstr = 'Regelname' }
                $catalogue['programRuleVariables/NEOIPC_VAR/NAME'] = @{ Msgid = 'Variable name'; Msgstr = 'Variablenname' }
                $catalogue['programRuleActions/paAssign001/CONTENT'] = @{ Msgid = '#{Variable name}'; Msgstr = '#{Variablenname}' }
            }
            $po = Read-NeoIPCMetadataPoText -Text (New-LanguagePoText -Locale 'de' -Translation $catalogue)
            $translated = Add-NeoIPCMetadataTranslationToPackage -Package $pkg -PoByLocale @{ de = $po }
            @($translated['programRuleActions'][0]['translations'] | ForEach-Object { $_['value'] }) | Should -Be @('Meldung')
            $translated['programRuleActions'][1].Contains('translations') | Should -BeFalse
            $translated['programRules'][0].Contains('translations') | Should -BeFalse
            $translated['programRuleVariables'][0].Contains('translations') | Should -BeFalse
        }
    }

    Describe 'Translation msgctxt key (stable, code-based)' {
        It 'keys an option by <optionSetCode>/<optionCode>' {
            $opt = [ordered]@{ id = 'OPaaaaaaaa1'; code = '1'; optionSet = [ordered]@{ id = 'OSaaaaaaaa1' } }
            $byId = [System.Collections.Hashtable]::new([System.StringComparer]::Ordinal)
            $byId['OSaaaaaaaa1'] = 'NEOIPC_ASA_SCORE'
            Get-NeoIPCMetadataTranslationKey -Type 'options' -Object $opt -OptionSetCodeById $byId | Should -BeExactly 'NEOIPC_ASA_SCORE/1'
        }
        It 'keys two option sets whose UIDs differ only in case apart' {
            # The option-set code index is keyed by option-set UID, case-exact in object identity (typedEquals,
            # BaseIdentifiableObject.java:547-548): a folded index would hand both sets one code, and the second
            # set's options would carry the first set's msgctxt. The test drives the real producer.
            $pkg = [ordered]@{ optionSets = @(
                    [ordered]@{ id = 'OsTwinAAA1'; code = 'NEOIPC_SET_A' },
                    [ordered]@{ id = 'ostwinaaa1'; code = 'NEOIPC_SET_B' }) }
            $byId = Get-NeoIPCMetadataOptionSetCodeIndex -Package $pkg
            $byId.Count | Should -Be 2
            Get-NeoIPCMetadataTranslationKey -Type 'options' -Object ([ordered]@{ code = '1'; optionSet = [ordered]@{ id = 'OsTwinAAA1' } }) -OptionSetCodeById $byId | Should -BeExactly 'NEOIPC_SET_A/1'
            Get-NeoIPCMetadataTranslationKey -Type 'options' -Object ([ordered]@{ code = '1'; optionSet = [ordered]@{ id = 'ostwinaaa1' } }) -OptionSetCodeById $byId | Should -BeExactly 'NEOIPC_SET_B/1'
        }
        It 'keys a coded object by its code' {
            Get-NeoIPCMetadataTranslationKey -Type 'organisationUnitGroups' -Object ([ordered]@{ code = 'NEO_DEPARTMENT'; name = 'Departments' }) | Should -BeExactly 'NEO_DEPARTMENT'
        }
        It 'keys a code-less object by its UID, not the name (DHIS2 names are not unique)' {
            Get-NeoIPCMetadataTranslationKey -Type 'validationRules' -Object ([ordered]@{ id = 'VRabc123XYZ'; name = 'Rule X' }) | Should -BeExactly 'VRabc123XYZ'
        }
        It 'returns null when an option cannot resolve its set code (no stable identity)' {
            Get-NeoIPCMetadataTranslationKey -Type 'options' -Object ([ordered]@{ code = '1'; optionSet = [ordered]@{ id = 'OSunknown01' } }) | Should -BeNullOrEmpty
        }
    }

    Describe 'Generated-family translation keys (stable semantic msgctxt — change-locality)' {
        It 'derives stable DE-code-scheme keys for every generated rule family (name- and UID-independent)' {
            $idx = Get-NeoIPCMetadataGeneratedTranslationKeyIndex -Package ([ordered]@{})
            # The resistance triple, the field-gating kinds, the substance cluster — keyed by their AUTHORED CODE
            # (PATHOGEN->AGENT, SURVEILLANCE_END->SURV_END, WHEN_*->IF_*, RECOGNIZED->NCC, DAYS_VALIDATE->DAYS_VR).
            $idx.RuleKeyByName['NeoIPC BSI Pathogen 1 - set 3GCR'] | Should -BeExactly 'NEOIPC_BSI_AGENT_1_SET_3GCR'
            $idx.RuleKeyByName['NeoIPC BSI Pathogen 1 - not VRE'] | Should -BeExactly 'NEOIPC_BSI_AGENT_1_NOT_VRE'
            $idx.RuleKeyByName['NeoIPC BSI Pathogen 1 - when empty'] | Should -BeExactly 'NEOIPC_BSI_AGENT_1_IF_EMPTY'
            $idx.RuleKeyByName['NeoIPC BSI Pathogen 1 - set recognized pathogen'] | Should -BeExactly 'NEOIPC_BSI_AGENT_1_SET_NCC'
            $idx.RuleKeyByName['NeoIPC Surveillance end Antibiotic substance 1 - hide'] | Should -BeExactly 'NEOIPC_SURV_END_AB_SUBST_01_HIDE'
            $idx.RuleKeyByName['NeoIPC Surveillance end Antibiotic substance days - validate'] | Should -BeExactly 'NEOIPC_SURV_END_AB_SUBST_DAYS_VR'
        }
        It 'keys a generated action by owning-rule key + action type (+ target DE code), unique across a multi-action rule' {
            $pkg = [ordered]@{
                dataElements = @(
                    [ordered]@{ id = 'deNam2'; code = 'NEOIPC_BSI_PATHOGEN_2_NAME' }
                )
                programRules = @(
                    [ordered]@{ id = 'rlWE1'; name = 'NeoIPC BSI Pathogen 1 - when empty' }
                    [ordered]@{ id = 'rlSet1'; name = 'NeoIPC BSI Pathogen 1 - set 3GCR' }
                )
            }
            $idx = Get-NeoIPCMetadataGeneratedTranslationKeyIndex -Package (ConvertFrom-NeoIPCMetadataJsonText -Json ($pkg | ConvertTo-Json -Depth 40))
            # SHOWERROR with no DE target -> <ruleKey>/SHOWERROR
            Get-NeoIPCMetadataGeneratedTranslationKey -Type 'programRuleActions' -Object ([ordered]@{ programRuleActionType = 'SHOWERROR'; programRule = [ordered]@{ id = 'rlSet1' } }) -Index $idx | Should -BeExactly 'NEOIPC_BSI_AGENT_1_SET_3GCR/SHOWERROR'
            # HIDEFIELD with a DE target -> <ruleKey>/HIDEFIELD/<deCode>
            Get-NeoIPCMetadataGeneratedTranslationKey -Type 'programRuleActions' -Object ([ordered]@{ programRuleActionType = 'HIDEFIELD'; programRule = [ordered]@{ id = 'rlWE1' }; dataElement = [ordered]@{ id = 'deNam2' } }) -Index $idx | Should -BeExactly 'NEOIPC_BSI_AGENT_1_IF_EMPTY/HIDEFIELD/NEOIPC_BSI_PATHOGEN_2_NAME'
            # an action on a non-generated rule -> null (it keeps its UID key)
            Get-NeoIPCMetadataGeneratedTranslationKey -Type 'programRuleActions' -Object ([ordered]@{ programRuleActionType = 'HIDEFIELD'; programRule = [ordered]@{ id = 'rlUnknown' } }) -Index $idx | Should -BeNullOrEmpty
        }
        It 'extract: the message of a generated rule keys by the semantic key, whatever the UIDs; that of a hand-authored rule keeps its UID' {
            foreach ($uid in 'realUID0001', 'mintedXYZ99') {
                $pkg = [ordered]@{
                    programRules       = @(
                        [ordered]@{ id = $uid; name = 'NeoIPC BSI Pathogen 1 - set 3GCR' }            # generated
                        [ordered]@{ id = 'rlHand00001'; name = 'NeoIPC BSI infection present' }       # hand-authored
                    )
                    programRuleActions = @(
                        [ordered]@{ id = "a$uid"; content = 'Generated'; programRuleActionType = 'SHOWWARNING'; programRule = [ordered]@{ id = $uid } }
                        [ordered]@{ id = 'paHand00001'; content = 'Authored'; programRuleActionType = 'SHOWWARNING'; programRule = [ordered]@{ id = 'rlHand00001' } }
                    )
                }
                @(Get-NeoIPCMetadataTranslationUnit -Package $pkg | ForEach-Object { $_.Msgctxt }) | Should -Be @(
                    'programRuleActions/NEOIPC_BSI_AGENT_1_SET_3GCR/SHOWWARNING/CONTENT', 'programRuleActions/paHand00001/CONTENT')
            }
        }
        It 'inject: the message of a generated rule finds its translation by the semantic key' {
            $pkg = [ordered]@{
                programRules       = @([ordered]@{ id = 'realUID0001'; name = 'NeoIPC BSI Pathogen 1 - set 3GCR' })
                programRuleActions = @([ordered]@{ id = 'paGen000001'; content = 'Generated'; programRuleActionType = 'SHOWWARNING'; programRule = [ordered]@{ id = 'realUID0001' } })
            }
            $po = Read-NeoIPCMetadataPoText -Text (New-LanguagePoText -Locale 'de' -Translation @{
                    'programRuleActions/NEOIPC_BSI_AGENT_1_SET_3GCR/SHOWWARNING/CONTENT' = @{ Msgid = 'Generated'; Msgstr = 'Erzeugt' } })
            $translated = Add-NeoIPCMetadataTranslationToPackage -Package $pkg -PoByLocale @{ de = $po }
            $translated['programRuleActions'][0]['translations'][0]['value'] | Should -BeExactly 'Erzeugt'
        }
        It 'adding a slot is additive: every key from a smaller slot count survives unchanged (bounded diff)' {
            $idx3 = Get-NeoIPCMetadataGeneratedTranslationKeyIndex -Package ([ordered]@{}) -PathogenCount 3 -SubstanceCount 9
            $idx4 = Get-NeoIPCMetadataGeneratedTranslationKeyIndex -Package ([ordered]@{}) -PathogenCount 4 -SubstanceCount 9
            foreach ($n in $idx3.RuleKeyByName.Keys) { $idx4.RuleKeyByName[$n] | Should -BeExactly $idx3.RuleKeyByName[$n] }
            $idx4.RuleKeyByName.Count | Should -BeGreaterThan $idx3.RuleKeyByName.Count   # slot 4 only ADDS entries
        }
    }

    Describe 'PO string escaping' {
        It 'escapes and unescapes quote / backslash / newline / tab losslessly' {
            $raw = "a `"quoted`" b\c`nline2`ttab"
            $esc = ConvertTo-NeoIPCPoString $raw
            $esc | Should -Not -Match "`n"
            (ConvertFrom-NeoIPCPoString $esc) | Should -BeExactly $raw
        }
        It 'handles empty / null' {
            (ConvertTo-NeoIPCPoString '') | Should -BeExactly ''
            (ConvertFrom-NeoIPCPoString '') | Should -BeExactly ''
        }
    }

    Describe 'Metadata translation extract / emit / parse / inject (PO round-trip)' {
        BeforeAll {
            function New-TranslationFixture {
                [ordered]@{
                    optionSets        = @( [ordered]@{ id = 'OSaaaaaaaa1'; code = 'NEOIPC_ASA_SCORE'; name = 'ASA score' } )
                    options           = @(
                        [ordered]@{ id = 'OPaaaaaaaa1'; code = '1'; name = 'ASA I'; optionSet = [ordered]@{ id = 'OSaaaaaaaa1' }
                            translations = @( [ordered]@{ property = 'NAME'; locale = 'de'; value = 'ASA I (de)' }, [ordered]@{ property = 'NAME'; locale = 'es'; value = 'ASA I (es)' } )
                        }
                        [ordered]@{ id = 'OPaaaaaaaa2'; code = '2'; name = 'ASA II'; optionSet = [ordered]@{ id = 'OSaaaaaaaa1' } }
                    )
                    organisationUnitGroups = @(
                        [ordered]@{ id = 'OGaaaaaaaa1'; code = 'NEO_DEPARTMENT'; name = 'Departments'; shortName = 'Depts'
                            translations = @( [ordered]@{ property = 'NAME'; locale = 'de'; value = 'Abteilungen' } )
                        }
                    )
                }
            }
            function Get-InjectedFixture {
                # Weblate-shaped per-locale PO -> parse -> inject into a translations-stripped copy. Returns the package.
                $po = @{
                    de = Read-NeoIPCMetadataPoText -Text (New-LanguagePoText -Locale 'de' -Translation @{
                            'options/NEOIPC_ASA_SCORE/1/NAME'            = @{ Msgid = 'ASA I'; Msgstr = 'ASA I (de)' }
                            'organisationUnitGroups/NEO_DEPARTMENT/NAME' = @{ Msgid = 'Departments'; Msgstr = 'Abteilungen' }
                        })
                    es = Read-NeoIPCMetadataPoText -Text (New-LanguagePoText -Locale 'es' -Translation @{
                            'options/NEOIPC_ASA_SCORE/1/NAME' = @{ Msgid = 'ASA I'; Msgstr = 'ASA I (es)' }
                        })
                }
                $clean = ConvertFrom-NeoIPCMetadataJsonText -Json (New-TranslationFixture | ConvertTo-Json -Depth 40)
                foreach ($t in 'options', 'organisationUnitGroups') { foreach ($o in @($clean[$t])) { $o.Remove('translations') | Out-Null } }
                Add-NeoIPCMetadataTranslationToPackage -Package $clean -PoByLocale $po
            }
        }
        It 'extracts one unit per (object, translatable field) with a non-empty base value' {
            $units = Get-NeoIPCMetadataTranslationUnit -Package (New-TranslationFixture)
            @($units | ForEach-Object { $_.Msgctxt }) | Should -Be @(
                'options/NEOIPC_ASA_SCORE/1/NAME', 'options/NEOIPC_ASA_SCORE/2/NAME',
                'optionSets/NEOIPC_ASA_SCORE/NAME', 'organisationUnitGroups/NEO_DEPARTMENT/NAME', 'organisationUnitGroups/NEO_DEPARTMENT/SHORT_NAME')
        }
        It 'orders units by key intrinsically (ordinal) — independent of the order the package carries its objects' {
            # The two options are listed in REVERSE key order in the package; the .pot must still come out key-sorted
            # (an export/assembled build orders objects by closure, not by key — the .pot order must not follow that).
            $pkg = [ordered]@{
                optionSets = @( [ordered]@{ id = 'OSaaaaaaaa1'; code = 'NEOIPC_ASA_SCORE'; name = 'ASA score' } )
                options    = @(
                    [ordered]@{ id = 'OPaaaaaaaa2'; code = '2'; name = 'ASA II'; optionSet = [ordered]@{ id = 'OSaaaaaaaa1' } }
                    [ordered]@{ id = 'OPaaaaaaaa1'; code = '1'; name = 'ASA I'; optionSet = [ordered]@{ id = 'OSaaaaaaaa1' } }
                )
            }
            @(Get-NeoIPCMetadataTranslationUnit -Package $pkg | ForEach-Object { $_.Msgctxt }) | Should -Be @(
                'options/NEOIPC_ASA_SCORE/1/NAME', 'options/NEOIPC_ASA_SCORE/2/NAME', 'optionSets/NEOIPC_ASA_SCORE/NAME')
        }
        It 'recognizes ATC level-4 (5-char) and level-5 (7-char) codes, not other codes' {
            (Test-NeoIPCAtcCode -Code 'J01CG') | Should -BeTrue       # ATC level 4 (drug-class group)
            (Test-NeoIPCAtcCode -Code 'J01AA01') | Should -BeTrue     # ATC level 5 (substance)
            (Test-NeoIPCAtcCode -Code 'WHO_AWARE_ACCESS') | Should -BeFalse
            (Test-NeoIPCAtcCode -Code 'NEOIPC_ASA_SCORE') | Should -BeFalse
        }
        It 'excludes the whole antibiotic domain (ATC + AWaRe groups, ATC5/WHO_AWARE group-sets) from the metadata PO, keeping non-antibiotic groups' {
            $pkg = [ordered]@{
                optionGroups    = @(
                    [ordered]@{ id = 'OGaaaaaaaa1'; code = 'J01CG'; name = 'Beta-lactamase inhibitors' }
                    [ordered]@{ id = 'OGaaaaaaaa2'; code = 'WHO_AWARE_ACCESS'; name = 'AWaRe Access' }
                    [ordered]@{ id = 'OGaaaaaaaa3'; code = 'NEOIPC_PATHOGEN_LIST'; name = 'Pathogen list' }
                )
                optionGroupSets = @(
                    [ordered]@{ id = 'OGSaaaaaaa1'; code = 'ATC5'; name = 'ATC-5 Groups' }
                    [ordered]@{ id = 'OGSaaaaaaa2'; code = 'WHO_AWARE'; name = 'AWaRe Groups' }
                    [ordered]@{ id = 'OGSaaaaaaa3'; code = 'NEO_ORG_GROUP_SET'; name = 'Organism group set' }
                )
            }
            $units = Get-NeoIPCMetadataTranslationUnit -Package $pkg
            $keys = @($units | ForEach-Object { $_.Key })
            $keys | Should -Not -Contain 'J01CG'            # ATC group -> the dedicated antibiotic component
            $keys | Should -Not -Contain 'WHO_AWARE_ACCESS' # AWaRe group -> the dedicated antibiotic component
            $keys | Should -Not -Contain 'ATC5'             # ATC5 group-set -> the dedicated antibiotic component
            $keys | Should -Not -Contain 'WHO_AWARE'        # WHO_AWARE group-set -> the dedicated antibiotic component
            $keys | Should -Contain 'NEOIPC_PATHOGEN_LIST'  # non-antibiotic group stays in the metadata PO
            $keys | Should -Contain 'NEO_ORG_GROUP_SET'     # non-antibiotic group-set stays in the metadata PO
        }
        It 'excludes organisationUnit INSTANCES from extraction (authored content) but keeps the group classification labels' {
            # Org-unit instances are authored content (real UIDs / ISO codes / country names) the export anonymizes,
            # so they are an excluded type — never extracted to the metadata PO. The org-unit GROUPS / GROUP-SETS,
            # however, are translatable classification config and stay (e.g. NEO_DEPARTMENT, World-Bank classes).
            $pkg = [ordered]@{
                organisationUnits      = @( [ordered]@{ id = 'OUaaaaaaaa1'; code = 'AT'; name = 'Austria'; shortName = 'Austria'
                        translations = @( [ordered]@{ property = 'NAME'; locale = 'de'; value = 'Oesterreich' } ) } )
                organisationUnitGroups = @( [ordered]@{ id = 'OGaaaaaaaa1'; code = 'NEO_DEPARTMENT'; name = 'Departments' } )
            }
            $keys = @(Get-NeoIPCMetadataTranslationUnit -Package $pkg | ForEach-Object { $_.Msgctxt })
            $keys | Should -Not -Contain 'organisationUnits/AT/NAME'                  # instance excluded (authored)
            $keys | Should -Not -Contain 'organisationUnits/AT/SHORT_NAME'
            $keys | Should -Contain 'organisationUnitGroups/NEO_DEPARTMENT/NAME'      # group label kept
        }
        It 'sources msgid from the English base value' {
            $units = Get-NeoIPCMetadataTranslationUnit -Package (New-TranslationFixture)
            $u = $units | Where-Object { $_.Msgctxt -eq 'options/NEOIPC_ASA_SCORE/1/NAME' }
            $u.Msgid | Should -BeExactly 'ASA I'
        }
        It 'emits an English template whose every msgstr is empty, whatever the package already carries' {
            # The fixture's option and department BOTH carry translations[]; none of them may reach the template.
            # A translated string in a .pot would be a translation this repository authored into Weblate's domain.
            $units = Get-NeoIPCMetadataTranslationUnit -Package (New-TranslationFixture)
            $pot = Write-NeoIPCMetadataPoText -Entry (ConvertTo-NeoIPCMetadataPoEntry -Unit $units)
            $pot | Should -Match '(?m)^msgctxt "organisationUnitGroups/NEO_DEPARTMENT/NAME"'
            $pot | Should -Match '(?m)^"Language: en\\n"'
            $pot | Should -Not -Match 'Abteilungen'
            $pot | Should -Not -Match 'ASA I \((de|es)\)'
            @(($pot -split "`n") | Where-Object { $_ -match '^msgstr ' -and $_ -ne 'msgstr ""' }) | Should -BeNullOrEmpty
        }
        It 'parses a language catalogue back, skipping the header entry' {
            $entries = Read-NeoIPCMetadataPoText -Text (New-LanguagePoText -Locale 'de' -Translation @{
                    'organisationUnitGroups/NEO_DEPARTMENT/NAME' = @{ Msgid = 'Departments'; Msgstr = 'Abteilungen' }
                })
            @($entries | Where-Object { -not $_.Msgctxt }).Count | Should -Be 0          # no empty-context header entry
            ($entries | Where-Object { $_.Msgctxt -eq 'organisationUnitGroups/NEO_DEPARTMENT/NAME' }).Msgstr | Should -BeExactly 'Abteilungen'
        }
        It 'parses gettext multi-line continuation (msgmerge-style wrapped value)' {
            $wrapped = "msgctxt `"x/y/NAME`"`nmsgid `"`"`n`"part one `"`n`"part two`"`nmsgstr `"`"`n`"trans one `"`n`"trans two`"`n"
            $e = Read-NeoIPCMetadataPoText -Text $wrapped
            $e.Count | Should -Be 1
            $e[0].Msgid | Should -BeExactly 'part one part two'
            $e[0].Msgstr | Should -BeExactly 'trans one trans two'
        }
        It 'reconstructs translations[] losslessly through PO (de + es)' {
            $inj = Get-InjectedFixture
            $opt1 = @($inj['options']) | Where-Object { $_['code'] -eq '1' }
            @($opt1['translations'] | ForEach-Object { '{0}:{1}={2}' -f $_['property'], $_['locale'], $_['value'] }) |
                Should -Be @('NAME:de=ASA I (de)', 'NAME:es=ASA I (es)')
            $grp = @($inj['organisationUnitGroups']) | Where-Object { $_['code'] -eq 'NEO_DEPARTMENT' }
            @($grp['translations'] | ForEach-Object { '{0}:{1}={2}' -f $_['property'], $_['locale'], $_['value'] }) | Should -Be @('NAME:de=Abteilungen')
        }
        It 'keeps a single-element translations[] an array (serializes as JSON [...] for import)' {
            $inj = Get-InjectedFixture
            $grp = @($inj['organisationUnitGroups']) | Where-Object { $_['code'] -eq 'NEO_DEPARTMENT' }
            $grp['translations'] -is [System.Collections.IEnumerable] -and $grp['translations'] -isnot [System.Collections.IDictionary] | Should -BeTrue
            ($inj | ConvertTo-Json -Depth 100) | Should -Match '"translations": \['
        }
        It 'leaves an untranslated object without a translations property' {
            $inj = Get-InjectedFixture
            $opt2 = @($inj['options']) | Where-Object { $_['code'] -eq '2' }
            $opt2.Contains('translations') | Should -BeFalse
        }
        It 'warns about a translations[] entry on a token the type map does not carry' {
            $pkg = [ordered]@{ options = @( [ordered]@{ id = 'OPaaaaaaaa1'; code = '1'; name = 'ASA I'; optionSet = [ordered]@{ id = 'OSaaaaaaaa1' }
                        translations = @( [ordered]@{ property = 'DESCRIPTION'; locale = 'de'; value = 'x' } ) } )
                optionSets = @( [ordered]@{ id = 'OSaaaaaaaa1'; code = 'NEOIPC_ASA_SCORE'; name = 'ASA' } ) }
            $warnings = $null
            Get-NeoIPCMetadataTranslationUnit -Package $pkg -WarningVariable warnings -WarningAction SilentlyContinue | Out-Null
            @($warnings | Where-Object { $_ -match 'token DESCRIPTION' }).Count | Should -BeGreaterThan 0
        }
    }

    Describe 'PO projection + fuzzy handling' {
        BeforeAll {
            function New-Entry { param($Ctx, $Id, $Str = '', $Fuzzy = $false) [ordered]@{ Msgctxt = $Ctx; Msgid = $Id; Msgstr = $Str; Fuzzy = $Fuzzy } }
            function New-EntryList { $l = [System.Collections.Generic.List[object]]::new(); foreach ($e in $args) { $l.Add($e) }; return , $l }
        }
        It 'projects a unit to a template entry with an empty msgstr even when the object is already translated' {
            $units = Get-NeoIPCMetadataTranslationUnit -Package ([ordered]@{
                    optionSets = @( [ordered]@{ id = 'OSaaaaaaaa1'; code = 'S'; name = 'Set' } )
                    options    = @( [ordered]@{ id = 'OPaaaaaaaa1'; code = '1'; name = 'One'; optionSet = [ordered]@{ id = 'OSaaaaaaaa1' }
                            translations = @( [ordered]@{ property = 'NAME'; locale = 'de'; value = 'Eins' } ) } ) })
            $optName = $units | Where-Object { $_.Msgctxt -eq 'options/S/1/NAME' }
            $projected = ConvertTo-NeoIPCMetadataPoEntry -Unit (New-EntryList $optName)
            ($projected | ForEach-Object { $_.Msgstr }) | Should -Be @('')
        }
        It 'exposes no way to project or render a translated language catalogue' {
            # Structural, not behavioural, and that is the point: the guarantee is that no parameter exists to
            # ask for one. A behavioural check ("this call produced an empty msgstr") would pass just as well
            # against a writer that still takes a locale and merely was not given one here.
            (Get-Command ConvertTo-NeoIPCMetadataPoEntry).Parameters.Keys | Should -Not -Contain 'Locale'
            (Get-Command Write-NeoIPCMetadataPoText).Parameters.Keys | Should -Not -Contain 'Locale'
            (Get-Command Export-NeoIPCMetadataTranslation).Parameters.Keys | Should -Not -Contain 'Locale'
        }
        It 'round-trips the fuzzy flag through write/read' {
            $entries = New-EntryList (New-Entry 'a/b/NAME' 'Hello' 'Hallo' $true)
            $back = Read-NeoIPCMetadataPoText -Text (Write-NeoIPCMetadataPoText -Entry $entries)
            $back[0].Fuzzy | Should -BeTrue
        }
        It 'injection skips a fuzzy entry (unreviewed translation is not applied)' {
            $pkg = [ordered]@{ organisationUnitGroups = @( [ordered]@{ id = 'OGaaaaaaaa1'; code = 'NEO_DEPARTMENT'; name = 'Departments' } ) }
            $po = @{ de = (New-EntryList (New-Entry 'organisationUnitGroups/NEO_DEPARTMENT/NAME' 'Departments' 'Abteilungen' $true)) }
            $inj = Add-NeoIPCMetadataTranslationToPackage -Package $pkg -PoByLocale $po
            @($inj['organisationUnitGroups'])[0].Contains('translations') | Should -BeFalse
        }
    }

    Describe 'Export / Import-NeoIPCMetadataTranslation (public PO cmdlets)' {
        BeforeAll {
            $script:trExport = Join-Path $TestDrive 'tr-export.json'
            $script:trPoDir = Join-Path $TestDrive 'tr-po'
            $pkg = [ordered]@{
                optionSets        = @( [ordered]@{ id = 'OSaaaaaaaa1'; code = 'NEOIPC_ASA_SCORE'; name = 'ASA score' } )
                options           = @( [ordered]@{ id = 'OPaaaaaaaa1'; code = '1'; name = 'ASA I'; optionSet = [ordered]@{ id = 'OSaaaaaaaa1' }
                        translations = @( [ordered]@{ property = 'NAME'; locale = 'de'; value = 'ASA I (de)' } ) } )
                organisationUnitGroups = @( [ordered]@{ id = 'OGaaaaaaaa1'; code = 'NEO_DEPARTMENT'; name = 'Departments'; shortName = 'Depts' } )
            }
            [System.IO.File]::WriteAllText($script:trExport, ($pkg | ConvertTo-Json -Depth 40), [System.Text.UTF8Encoding]::new($false))
        }
        It 'writes metadata.pot and nothing else' {
            # The load-bearing half is the second assertion. Weblate owns every metadata.<lang>.po and is their
            # only writer; a run of this cmdlet must leave the directory holding exactly one file it authored.
            $dir = Join-Path $TestDrive 'tr-pot-only'
            Export-NeoIPCMetadataTranslation -Path $script:trExport -PoDirectory $dir
            @(Get-ChildItem -LiteralPath $dir -File | ForEach-Object { $_.Name }) | Should -Be @('metadata.pot')
        }
        It 'does not overwrite or delete a language catalogue that is already there' {
            # The realistic shape: po/ already holds Weblate's catalogues when the exporter runs over it.
            $dir = Join-Path $TestDrive 'tr-existing'
            New-Item -ItemType Directory -Path $dir -Force | Out-Null
            $de = Join-Path $dir 'metadata.de.po'
            $before = New-LanguagePoText -Locale 'de' -Translation @{ 'options/NEOIPC_ASA_SCORE/1/NAME' = @{ Msgid = 'ASA I'; Msgstr = 'ASA I (de)' } }
            [System.IO.File]::WriteAllText($de, $before, [System.Text.UTF8Encoding]::new($false))
            Export-NeoIPCMetadataTranslation -Path $script:trExport -PoDirectory $dir
            [System.IO.File]::ReadAllText($de) | Should -BeExactly $before
        }
        It 'emits an empty msgstr in the .pot template' {
            Export-NeoIPCMetadataTranslation -Path $script:trExport -PoDirectory $script:trPoDir
            $pot = Get-Content (Join-Path $script:trPoDir 'metadata.pot') -Raw
            $pot | Should -Match 'msgctxt "options/NEOIPC_ASA_SCORE/1/NAME"'
            $pot | Should -Not -Match 'ASA I \(de\)'
        }
        It 'keeps the creation date already on disk when nothing else changed' {
            # Seeded with an obviously old stamp rather than exported twice in a row: POT-Creation-Date has
            # minute resolution, so two consecutive runs agree anyway and the test would pass with no
            # suppression at all -- proving nothing about the thing it names.
            $dir = Join-Path $TestDrive 'tr-stamp-kept'
            Export-NeoIPCMetadataTranslation -Path $script:trExport -PoDirectory $dir
            $pot = Join-Path $dir 'metadata.pot'
            $seeded = ([System.IO.File]::ReadAllText($pot) -replace
                '(?m)^"POT-Creation-Date: .+\\n"$', '"POT-Creation-Date: 2020-01-01 00:00+0000\n"')
            [System.IO.File]::WriteAllText($pot, $seeded, [System.Text.UTF8Encoding]::new($false))

            Export-NeoIPCMetadataTranslation -Path $script:trExport -PoDirectory $dir
            [System.IO.File]::ReadAllText($pot) | Should -BeExactly $seeded
        }
        It 'advances the creation date when the template really changed' {
            # The dangerous direction: a suppression that fires on a real change would keep a stale template
            # and silently drop a source string. The seeded file differs in a msgid, so the re-render cannot
            # match it and the fresh stamp has to win.
            $dir = Join-Path $TestDrive 'tr-stamp-advanced'
            Export-NeoIPCMetadataTranslation -Path $script:trExport -PoDirectory $dir
            $pot = Join-Path $dir 'metadata.pot'
            $seeded = (([System.IO.File]::ReadAllText($pot) -replace
                '(?m)^"POT-Creation-Date: .+\\n"$', '"POT-Creation-Date: 2020-01-01 00:00+0000\n"') -replace
                'ASA I', 'ASA one')
            [System.IO.File]::WriteAllText($pot, $seeded, [System.Text.UTF8Encoding]::new($false))

            Export-NeoIPCMetadataTranslation -Path $script:trExport -PoDirectory $dir
            $written = [System.IO.File]::ReadAllText($pot)
            $written | Should -Not -Match '2020-01-01 00:00'
            $written | Should -Not -Match 'ASA one'
        }
        It 'Import reconstructs translations[] from the language catalogues Weblate wrote' {
            $dir = Join-Path $TestDrive 'tr-import'
            New-Item -ItemType Directory -Path $dir -Force | Out-Null
            [System.IO.File]::WriteAllText((Join-Path $dir 'metadata.de.po'),
                (New-LanguagePoText -Locale 'de' -Translation @{ 'options/NEOIPC_ASA_SCORE/1/NAME' = @{ Msgid = 'ASA I'; Msgstr = 'ASA I (de)' } }),
                [System.Text.UTF8Encoding]::new($false))
            $inj = Import-NeoIPCMetadataTranslation -Path $script:trExport -PoDirectory $dir -PassThru
            $opt = @($inj['options'])[0]
            @($opt['translations'] | ForEach-Object { '{0}:{1}={2}' -f $_['property'], $_['locale'], $_['value'] }) | Should -Be @('NAME:de=ASA I (de)')
        }
        It 'Import discovers the catalogues present rather than consulting a fixed language list' {
            # A language Weblate adds must import without a code change here; metadata.pot must not be mistaken
            # for a catalogue (its name differs only in the trailing character).
            $dir = Join-Path $TestDrive 'tr-discover'
            New-Item -ItemType Directory -Path $dir -Force | Out-Null
            Export-NeoIPCMetadataTranslation -Path $script:trExport -PoDirectory $dir
            foreach ($loc in 'de', 'pt_BR') {
                [System.IO.File]::WriteAllText((Join-Path $dir "metadata.$loc.po"),
                    (New-LanguagePoText -Locale $loc -Translation @{ 'options/NEOIPC_ASA_SCORE/1/NAME' = @{ Msgid = 'ASA I'; Msgstr = "ASA I ($loc)" } }),
                    [System.Text.UTF8Encoding]::new($false))
            }
            $inj = Import-NeoIPCMetadataTranslation -Path $script:trExport -PoDirectory $dir -PassThru
            # -BeExactly so a locale whose casing drifted (pt_br for pt_BR) fails rather than compares equal.
            @(@($inj['options'])[0]['translations'] | ForEach-Object { $_['locale'] }) | Should -BeExactly @('de', 'pt_BR')
        }
        It 'Import omits a translation identical to the base value, because DHIS2 falls back to it' {
            # A translator confirming that a Latin name is correct-unchanged in their language is a real decision
            # and the catalogue keeps it — but the package need not carry it, since the fallback already yields
            # that string. Without this, a fully confirmed nomenclature catalogue would inject thousands of
            # entries that change nothing a client sees.
            $dir = Join-Path $TestDrive 'tr-same'
            New-Item -ItemType Directory -Path $dir -Force | Out-Null
            [System.IO.File]::WriteAllText((Join-Path $dir 'metadata.de.po'),
                (New-LanguagePoText -Locale 'de' -Translation @{
                        'options/NEOIPC_ASA_SCORE/1/NAME'            = @{ Msgid = 'ASA I'; Msgstr = 'ASA I' }
                        'organisationUnitGroups/NEO_DEPARTMENT/NAME' = @{ Msgid = 'Departments'; Msgstr = 'Abteilungen' }
                    }), [System.Text.UTF8Encoding]::new($false))
            $inj = Import-NeoIPCMetadataTranslation -Path $script:trExport -PoDirectory $dir -PassThru
            @($inj['options'])[0].Contains('translations') | Should -BeFalse          # identical to 'ASA I' — omitted
            @(@($inj['organisationUnitGroups'])[0]['translations'] | ForEach-Object { $_['value'] }) |
                Should -BeExactly @('Abteilungen')                                     # genuinely different — kept
        }
        It 'Import skips a needs-editing entry read from a Weblate-shaped catalogue' {
            # The fuzzy skip is asserted elsewhere against a hand-built entry list; this exercises the whole
            # path — a '#, fuzzy' line in real catalogue text, through the parser, to the injection filter.
            $dir = Join-Path $TestDrive 'tr-fuzzy'
            New-Item -ItemType Directory -Path $dir -Force | Out-Null
            [System.IO.File]::WriteAllText((Join-Path $dir 'metadata.de.po'),
                (New-LanguagePoText -Locale 'de' -Translation @{
                        'options/NEOIPC_ASA_SCORE/1/NAME' = @{ Msgid = 'ASA I'; Msgstr = 'ASA I (unreviewed)'; Fuzzy = $true }
                    }), [System.Text.UTF8Encoding]::new($false))
            $inj = Import-NeoIPCMetadataTranslation -Path $script:trExport -PoDirectory $dir -PassThru
            @($inj['options'])[0].Contains('translations') | Should -BeFalse
        }
        It 'Import refuses rather than stripping when no catalogue matches' {
            # Injection rebuilds translations[] from what is loaded, so an empty set deletes rather than skips.
            $empty = Join-Path $TestDrive 'tr-empty'
            New-Item -ItemType Directory -Path $empty -Force | Out-Null
            { Import-NeoIPCMetadataTranslation -Path $script:trExport -PoDirectory $empty } | Should -Throw '*strip*'
        }
        It 'Import uses the catalogue spelling of a locale, not the caller mis-cased argument' {
            # -in compares case-insensitively, so 'DE' passes the narrowing filter; the emitted locale must
            # still be 'de', because DHIS2 resolves locale identifiers case-sensitively.
            $dir = Join-Path $TestDrive 'tr-case'
            New-Item -ItemType Directory -Path $dir -Force | Out-Null
            [System.IO.File]::WriteAllText((Join-Path $dir 'metadata.de.po'),
                (New-LanguagePoText -Locale 'de' -Translation @{ 'options/NEOIPC_ASA_SCORE/1/NAME' = @{ Msgid = 'ASA I'; Msgstr = 'ASA I (de)' } }),
                [System.Text.UTF8Encoding]::new($false))
            $inj = Import-NeoIPCMetadataTranslation -Path $script:trExport -PoDirectory $dir -Locale DE -PassThru
            # -BeExactly, not -Be: Should -Be is case-INSENSITIVE, so it would accept the very 'DE' this test
            # exists to reject. A casing assertion written with -Be cannot fail.
            @(@($inj['options'])[0]['translations'] | ForEach-Object { $_['locale'] }) | Should -BeExactly @('de')
        }
        It 'Import narrows to the named locales when -Locale is given' {
            $dir = Join-Path $TestDrive 'tr-narrow'
            New-Item -ItemType Directory -Path $dir -Force | Out-Null
            foreach ($loc in 'de', 'fr') {
                [System.IO.File]::WriteAllText((Join-Path $dir "metadata.$loc.po"),
                    (New-LanguagePoText -Locale $loc -Translation @{ 'options/NEOIPC_ASA_SCORE/1/NAME' = @{ Msgid = 'ASA I'; Msgstr = "ASA I ($loc)" } }),
                    [System.Text.UTF8Encoding]::new($false))
            }
            # 'el' is named but has no catalogue — skipped, not an error.
            $inj = Import-NeoIPCMetadataTranslation -Path $script:trExport -PoDirectory $dir -Locale de, el -PassThru
            @(@($inj['options'])[0]['translations'] | ForEach-Object { $_['locale'] }) | Should -Be @('de')
        }
        It 'throws on a missing export file / PO directory' {
            { Export-NeoIPCMetadataTranslation -Path (Join-Path $TestDrive 'no.json') -PoDirectory $script:trPoDir } | Should -Throw '*not found*'
            { Import-NeoIPCMetadataTranslation -Path $script:trExport -PoDirectory (Join-Path $TestDrive 'no-po-dir') } | Should -Throw '*not found*'
        }
        It '-Validate throws when msgfmt reports the generated template invalid' {
            Mock Test-NeoIPCMetadataPoSyntax { $false }
            { Export-NeoIPCMetadataTranslation -Path $script:trExport -PoDirectory (Join-Path $TestDrive 'tr-val-bad') -Validate } | Should -Throw '*failed msgfmt validation*'
        }
        It '-Validate does not throw when the generated template is valid' {
            Mock Test-NeoIPCMetadataPoSyntax { $true }
            { Export-NeoIPCMetadataTranslation -Path $script:trExport -PoDirectory (Join-Path $TestDrive 'tr-val-ok') -Validate } | Should -Not -Throw
        }
    }

    Describe 'Translation priority (full surface, internal strings deprioritized)' {
        It 'elevates a user-facing token and deprioritizes an unlisted one on the same object' {
            $pkg = [ordered]@{ dataElements = @( [ordered]@{ id = 'DEaaaaaaaa1'; code = 'DE1'; name = 'Internal element name'; formName = 'Field label' } ) }
            $units = Get-NeoIPCMetadataTranslationUnit -Package $pkg
            ($units | Where-Object { $_.Token -eq 'FORM_NAME' }).Priority | Should -Be 200   # data-entry label (elevated)
            ($units | Where-Object { $_.Token -eq 'NAME' }).Priority | Should -Be 10          # internal name (deprioritized)
        }
        It 'deprioritizes an entirely unlisted type to the low priority' {
            $pkg = [ordered]@{ userRoles = @( [ordered]@{ id = 'URaaaaaaaa1'; name = 'Internal role name' } ) }
            (Get-NeoIPCMetadataTranslationUnit -Package $pkg)[0].Priority | Should -Be 10
        }
        It 'puts what users read when they need it behind the labels and before the internal names' {
            $pkg = [ordered]@{
                dataElements       = @( [ordered]@{ id = 'DEaaaaaaaa1'; code = 'DE1'; name = 'Internal element name'; formName = 'Field label'; description = 'Help text' } )
                programRuleActions = @( [ordered]@{ id = 'RAaaaaaaaa1'; programRuleActionType = 'SHOWWARNING'; content = 'Warning' } )
            }
            $units = Get-NeoIPCMetadataTranslationUnit -Package $pkg
            ($units | Where-Object { $_.Token -eq 'DESCRIPTION' }).Priority | Should -Be 150
            ($units | Where-Object { $_.Token -eq 'CONTENT' }).Priority | Should -Be 150
        }
        It 'puts a text that states a definition first, whatever kind of text it is' {
            $script:NeoIPCMetadataDefinitionTexts | Should -Contain 'dataElements/NEOIPC_BSI_AB_TREATMENT/FORM_NAME'
            $pkg = [ordered]@{ dataElements = @( [ordered]@{ id = 'DEaaaaaaaa1'; code = 'NEOIPC_BSI_AB_TREATMENT'; name = 'Internal element name'; formName = 'Field label' } ) }
            $units = Get-NeoIPCMetadataTranslationUnit -Package $pkg
            ($units | Where-Object { $_.Token -eq 'FORM_NAME' }).Priority | Should -Be 300
            ($units | Where-Object { $_.Token -eq 'NAME' }).Priority | Should -Be 10          # its internal name states nothing
        }
        It 'emits a priority flag only for non-default values and round-trips it through read' {
            $e = [System.Collections.Generic.List[object]]::new()
            $e.Add([ordered]@{ Msgctxt = 'a/b/FORM_NAME'; Msgid = 'X'; Msgstr = ''; Fuzzy = $false; Priority = 200 })
            $e.Add([ordered]@{ Msgctxt = 'a/c/NAME'; Msgid = 'Y'; Msgstr = ''; Fuzzy = $false; Priority = 100 })
            $e.Add([ordered]@{ Msgctxt = 'a/d/NAME'; Msgid = 'Z'; Msgstr = ''; Fuzzy = $true; Priority = 10 })
            $txt = Write-NeoIPCMetadataPoText -Entry $e
            $txt | Should -Match '#, priority:200'
            $txt | Should -Match '#, fuzzy, priority:10'                          # fuzzy + priority combine
            ($txt -split "`n" | Where-Object { $_ -eq '#, priority:100' }).Count | Should -Be 0   # default omitted
            $back = Read-NeoIPCMetadataPoText -Text $txt
            ($back | Where-Object { $_.Msgctxt -eq 'a/b/FORM_NAME' }).Priority | Should -Be 200
            ($back | Where-Object { $_.Msgctxt -eq 'a/c/NAME' }).Priority | Should -Be 100   # no flag -> default
            ($back | Where-Object { $_.Msgctxt -eq 'a/d/NAME' }).Fuzzy | Should -BeTrue
        }
    }

    Describe 'Translation regressions (adversarial-review hardening)' {
        BeforeAll {
            function New-Entry { param($Ctx, $Id, $Str = '', $Fuzzy = $false) [ordered]@{ Msgctxt = $Ctx; Msgid = $Id; Msgstr = $Str; Fuzzy = $Fuzzy } }
            function New-EntryList { $l = [System.Collections.Generic.List[object]]::new(); foreach ($e in $args) { $l.Add($e) }; return , $l }
        }
        It 'gives two same-named code-less objects DISTINCT (unique) msgctxt via their UIDs' {
            $pkg = [ordered]@{ programStageSections = @(
                    [ordered]@{ id = 'PSSaaaaaaa1'; name = 'BSI/Sepsis' }
                    [ordered]@{ id = 'PSSaaaaaaa2'; name = 'BSI/Sepsis' } ) }
            $units = Get-NeoIPCMetadataTranslationUnit -Package $pkg
            @($units | ForEach-Object { $_.Msgctxt }) | Should -Be @('programStageSections/PSSaaaaaaa1/NAME', 'programStageSections/PSSaaaaaaa2/NAME')
        }
        It 'THROWS on a genuine duplicate msgctxt (two objects mapping to the same key)' {
            $pkg = [ordered]@{ organisationUnitGroups = @(
                    [ordered]@{ id = 'OGaaaaaaaa1'; code = 'DUP'; name = 'A' }
                    [ordered]@{ id = 'OGaaaaaaaa2'; code = 'DUP'; name = 'B' } ) }
            { Get-NeoIPCMetadataTranslationUnit -Package $pkg } | Should -Throw '*Duplicate translation msgctxt*'
        }
        It 'names BOTH colliding UIDs when they differ only in case' {
            # The thrown detail must name every colliding object, and two UIDs differing only in case name two
            # distinct objects (DHIS2 keeps UIDs case-exactly); the detail's UID de-duplication is ORDINAL
            # (case-exact, culture-free), so neither UID is dropped and the report reads the same on every machine,
            # not by the running culture (da-DK orders the twins the other way round).
            $pkg = [ordered]@{ organisationUnitGroups = @(
                    [ordered]@{ id = 'OGdupTwins1'; code = 'DUP'; name = 'A' }
                    [ordered]@{ id = 'OGDUPTWINS1'; code = 'DUP'; name = 'B' } ) }
            $message = { Get-NeoIPCMetadataTranslationUnit -Package $pkg } | Should -Throw -PassThru | ForEach-Object { $_.Exception.Message }
            $message | Should -MatchExactly 'OGdupTwins1'
            $message | Should -MatchExactly 'OGDUPTWINS1'
            $message | Should -MatchExactly 'OGDUPTWINS1 \+ OGdupTwins1'
        }
        It 'excludes the domain option sets (pathogens / substances) from extraction' {
            $pkg = [ordered]@{
                optionSets = @( [ordered]@{ id = 'OSdomain001'; code = 'NEOIPC_PATHOGENS'; name = 'Pathogens' } )
                options    = @( [ordered]@{ id = 'OPdomain001'; code = 'P1'; name = 'E. coli'; optionSet = [ordered]@{ id = 'OSdomain001' } } )
            }
            (Get-NeoIPCMetadataTranslationUnit -Package $pkg).Count | Should -Be 0
        }
        It 'drops the redundant FORM_NAME on nameable config types (empty base) WITHOUT warning, and never re-injects it' {
            # programs / programStages / trackedEntityTypes carry a FORM_NAME translation that duplicates NAME
            # while the base formName is empty; DHIS2 falls back to the NAME translation, so it is intentionally
            # not carried (NeoIPCMetadataTranslationIgnoredTokens) — no drift warning, and import never rebuilds it.
            $pkg = [ordered]@{ programStages = @( [ordered]@{ id = 'psFORM00001'; name = 'Admission'
                        translations = @(
                            [ordered]@{ property = 'NAME'; locale = 'de'; value = 'Aufnahme' }
                            [ordered]@{ property = 'FORM_NAME'; locale = 'de'; value = 'Aufnahme' } ) } ) }
            $units = Get-NeoIPCMetadataTranslationUnit -Package $pkg -WarningVariable warns -WarningAction SilentlyContinue
            @($units | Where-Object { $_.Token -eq 'FORM_NAME' }).Count | Should -Be 0   # not extracted
            @($units | Where-Object { $_.Token -eq 'NAME' }).Count | Should -Be 1         # NAME still carried
            @($warns | Where-Object { "$_" -match 'FORM_NAME' }).Count | Should -Be 0     # no drift warning
            $back = Add-NeoIPCMetadataTranslationToPackage -Package $pkg -PoByLocale @{ de = (New-EntryList) }
            @(@($back['programStages'])[0]['translations'] | Where-Object { $_.property -eq 'FORM_NAME' }).Count | Should -Be 0
        }
        It 'Import preserves translations[] on every excluded antibiotic-domain object (ATC + AWaRe groups, ATC5/WHO_AWARE group-sets, domain option) it does not own' {
            # An EMPTY PO would REBUILD (and so wipe) translations[] on any object the injection does not skip. So if
            # the broadened Test-NeoIPCAntibioticTranslationExcluded failed to exclude the AWaRe groups or the
            # group-sets on the injection side, their translations[] would be dropped — this guards exactly that.
            $pkg = [ordered]@{
                optionSets      = @( [ordered]@{ id = 'OSdomain001'; code = 'NEOIPC_ANTIMICROBIAL_SUBSTANCES'; name = 'Substances' } )
                options         = @( [ordered]@{ id = 'OPdomain001'; code = 'J01AA01'; name = 'Demeclocycline'; optionSet = [ordered]@{ id = 'OSdomain001' }
                        translations = @( [ordered]@{ property = 'NAME'; locale = 'de'; value = 'Demeclocyclin' } ) } )
                optionGroups    = @(
                    [ordered]@{ id = 'OGatc000001'; code = 'J01CG'; name = 'Beta-lactamase inhibitors'
                        translations = @( [ordered]@{ property = 'NAME'; locale = 'de'; value = 'Beta-Laktamase-Inhibitoren' } ) }
                    [ordered]@{ id = 'OGaware0001'; code = 'WHO_AWARE_ACCESS'; name = 'AWaRe Access'
                        translations = @( [ordered]@{ property = 'NAME'; locale = 'de'; value = 'AWaRe Zugang' } ) } )
                optionGroupSets = @(
                    [ordered]@{ id = 'OGSatc00001'; code = 'ATC5'; name = 'ATC-5 Groups'
                        translations = @( [ordered]@{ property = 'NAME'; locale = 'de'; value = 'ATC-5-Gruppen' } ) }
                    [ordered]@{ id = 'OGSaware001'; code = 'WHO_AWARE'; name = 'AWaRe Groups'
                        translations = @( [ordered]@{ property = 'NAME'; locale = 'de'; value = 'AWaRe-Gruppen' } ) } )
            }
            $inj = Add-NeoIPCMetadataTranslationToPackage -Package $pkg -PoByLocale @{ de = (New-EntryList) }
            @($inj['options'])[0]['translations'] | Should -Not -BeNullOrEmpty
            foreach ($g in @($inj['optionGroups'])) { $g['translations'] | Should -Not -BeNullOrEmpty }        # ATC + AWaRe groups kept
            foreach ($s in @($inj['optionGroupSets'])) { $s['translations'] | Should -Not -BeNullOrEmpty }     # ATC5 + WHO_AWARE group-sets kept
        }
        It 'carries the source priority into the template, where Weblate reads it' {
            # priority:NNN is a property of the SOURCE string, so it belongs in the template and nowhere else:
            # Weblate treats the template as this bilingual component's source translation and strips the flag
            # when writing each language. Emitting it per language is churn Weblate undoes on its next write.
            $units = Get-NeoIPCMetadataTranslationUnit -Package ([ordered]@{
                    dataElements = @( [ordered]@{ id = 'DEaaaaaaaa1'; code = 'DE1'; name = 'Internal'; formName = 'Label' } ) })
            $txt = Write-NeoIPCMetadataPoText -Entry (ConvertTo-NeoIPCMetadataPoEntry -Unit $units)
            $txt | Should -Match '(?m)^#, priority:200$'      # the data-entry label, elevated
            $txt | Should -Match '(?m)^#, priority:10$'       # the internal name, deprioritized
        }
        It 'injects translations[] in deterministic (locale asc, then token) order regardless of PoByLocale key order' {
            $pkg = [ordered]@{ organisationUnitGroups = @( [ordered]@{ id = 'OGaaaaaaaa1'; code = 'NEO_DEPARTMENT'; name = 'Departments'; shortName = 'Depts' } ) }
            $po = [ordered]@{}
            $po['es'] = (New-EntryList (New-Entry 'organisationUnitGroups/NEO_DEPARTMENT/NAME' 'Departments' 'Departments-es') (New-Entry 'organisationUnitGroups/NEO_DEPARTMENT/SHORT_NAME' 'Depts' 'Depts-es'))
            $po['de'] = (New-EntryList (New-Entry 'organisationUnitGroups/NEO_DEPARTMENT/NAME' 'Departments' 'Abteilungen') (New-Entry 'organisationUnitGroups/NEO_DEPARTMENT/SHORT_NAME' 'Depts' 'Abk'))
            $inj = Add-NeoIPCMetadataTranslationToPackage -Package $pkg -PoByLocale $po
            @(@($inj['organisationUnitGroups'])[0]['translations'] | ForEach-Object { '{0}/{1}' -f $_.locale, $_.property }) |
                Should -Be @('de/NAME', 'de/SHORT_NAME', 'es/NAME', 'es/SHORT_NAME')
        }
        It 'Test-NeoIPCAtcCode is case-sensitive (a lowercased code is not treated as ATC)' {
            (Test-NeoIPCAtcCode -Code 'j01cg') | Should -BeFalse
        }
        It 'parses a wrapped (continuation) msgctxt' {
            $txt = "msgctxt `"`"`n`"options/SET/`"`n`"1/NAME`"`nmsgid `"X`"`nmsgstr `"Y`"`n"
            $e = Read-NeoIPCMetadataPoText -Text $txt
            $e.Count | Should -Be 1
            $e[0].Msgctxt | Should -BeExactly 'options/SET/1/NAME'
        }
        It 'writes PO text with LF line endings (no CRLF)' {
            $txt = Write-NeoIPCMetadataPoText -Entry (New-EntryList (New-Entry 'a/b/NAME' 'X' 'Y'))
            $txt.Contains("`r`n") | Should -BeFalse
            $txt.Contains("`n") | Should -BeTrue
        }
    }

    Describe 'Pathogen option-set generation' {
        BeforeAll {
            Import-Module powershell-yaml -ErrorAction Stop
            # Author the fixture as real YAML text (the exact path the cmdlet exercises): higher-rank nodes carry
            # no Id; genus / species / synonym nodes do; a synonym is itself an Id-bearing, selectable option.
            $yaml = @'
Hierarchies:
- Name: Not listed
  ConceptType: Unknown
  Id: 0
- Name: Bacteria
  ConceptType: Domain
  Children:
  - Name: Escherichia
    ConceptType: Genus
    Id: 10
    Children:
    - Name: Escherichia coli
      ConceptType: Species
      Id: 11
      Synonyms:
      - Name: Bacillus coli
        Id: 12
'@
            # In a directory of its own, with the UID sidecar beside it that the generator reads by default.
            $onto = Join-Path $TestDrive 'onto'
            $null = New-Item -ItemType Directory -Path $onto -Force
            $script:GenYaml = Join-Path $onto 'NeoIPC-Infectious-Agents.yaml'
            Set-TestFileContent -LiteralPath $script:GenYaml -Value $yaml -Encoding utf8
            $script:GenTree = (Get-Content -LiteralPath $script:GenYaml -Raw | ConvertFrom-Yaml)
            $script:GenUids = [ordered]@{ '0' = 'optNotLst00'; '10' = 'optEscher10'; '11' = 'optEcoli011'; '12' = 'optBcoli012' }
            $script:GenSidecarText = "id,uid`n" + (@($script:GenUids.GetEnumerator() | ForEach-Object { "$($_.Key),$($_.Value)" }) -join "`n")
            Set-TestFileContent -LiteralPath (Join-Path $onto 'NeoIPC-Infectious-Agents.uids.csv') -Value $script:GenSidecarText -Encoding utf8
        }

        It 'walks the tree depth-first (Hierarchies/Synonyms/Children), emitting every Id-bearing node (synonyms included)' {
            $concepts = @(Get-NeoIPCInfectiousAgentConcept -Node $script:GenTree)
            @($concepts | ForEach-Object { $_.Id }) | Should -Be @(0, 10, 11, 12)
            @($concepts | ForEach-Object { $_.Name }) | Should -Be @('Not listed', 'Escherichia', 'Escherichia coli', 'Bacillus coli')
        }
        It 'captures each node''s ConceptType (rank) and flags synonym-list members' {
            $concepts = @(Get-NeoIPCInfectiousAgentConcept -Node $script:GenTree)
            $concepts[0].ConceptType | Should -BeExactly 'Unknown'   # Not listed
            $concepts[1].ConceptType | Should -BeExactly 'Genus'     # Escherichia
            $concepts[2].ConceptType | Should -BeExactly 'Species'   # Escherichia coli
            $concepts[3].ConceptType | Should -BeNullOrEmpty         # Bacillus coli (synonym, no ConceptType)
            @($concepts | ForEach-Object { [bool]$_.IsSynonym }) | Should -Be @($false, $false, $false, $true)
        }
        It 'does not propagate the synonym flag into a synonym''s own children (they are concepts)' {
            $tree = [ordered]@{ Hierarchies = @(
                    [ordered]@{ Name = 'Genus'; ConceptType = 'Genus'; Id = 100; Synonyms = @(
                            [ordered]@{ Name = 'Old genus'; ConceptType = 'Genus'; Id = 101; Children = @(
                                    [ordered]@{ Name = 'Child species'; ConceptType = 'Species'; Id = 102 }) }) }
                ) }
            $byId = @{}
            foreach ($c in @(Get-NeoIPCInfectiousAgentConcept -Node $tree)) { $byId[$c.Id] = $c }
            $byId[101].IsSynonym | Should -BeTrue    # direct Synonyms member
            $byId[102].IsSynonym | Should -BeFalse   # a synonym's child is a concept
        }
        It 'Get-NeoIPCPathogenOptionLabel appends the rank tag, [synonym] for synonyms, and no tag for Unknown/absent/blank' {
            (Get-NeoIPCPathogenOptionLabel -Name 'Escherichia coli' -ConceptType 'Species' -IsSynonym $false) | Should -BeExactly 'Escherichia coli [species]'
            (Get-NeoIPCPathogenOptionLabel -Name 'Mycobacterium avium complex' -ConceptType 'Species complex' -IsSynonym $false) | Should -BeExactly 'Mycobacterium avium complex [species complex]'
            (Get-NeoIPCPathogenOptionLabel -Name 'Bacillus coli' -ConceptType 'Species' -IsSynonym $true) | Should -BeExactly 'Bacillus coli [synonym]'
            (Get-NeoIPCPathogenOptionLabel -Name 'Not listed' -ConceptType 'Unknown' -IsSynonym $false) | Should -BeExactly 'Not listed'
            (Get-NeoIPCPathogenOptionLabel -Name 'Unidentifiable' -ConceptType $null -IsSynonym $false) | Should -BeExactly 'Unidentifiable'
            (Get-NeoIPCPathogenOptionLabel -Name 'Blank rank' -ConceptType '' -IsSynonym $false) | Should -BeExactly 'Blank rank'
        }
        It 'a synonym carrying its own ConceptType is still tagged [synonym] (synonym precedence) end-to-end' {
            $y = Join-Path $TestDrive 'onto-synonym.yaml'
            Set-TestFileContent -LiteralPath $y -Encoding utf8 -Value @'
Hierarchies:
- Name: Escherichia coli
  ConceptType: Species
  Id: 11
  Synonyms:
  - Name: Bacillus coli
    ConceptType: Species
    Id: 12
'@
            $sidecar = Join-Path $TestDrive 'uids-synonym.csv'
            Set-TestFileContent -LiteralPath $sidecar -Encoding utf8 -Value "id,uid`n11,optEcoli011`n12,optBcoli012"
            $frag = New-NeoIPCPathogenOptionSet -Path $y -UidSidecarPath $sidecar
            (@($frag['options'] | Where-Object { $_['code'] -eq '12' })[0]['name']) | Should -BeExactly 'Bacillus coli [synonym]'
            (@($frag['options'] | Where-Object { $_['code'] -eq '11' })[0]['name']) | Should -BeExactly 'Escherichia coli [species]'
        }
        It 'emits a node''s synonyms before its children (deterministic visit order, not file order)' {
            # A node carrying BOTH an Id-bearing Synonym and an Id-bearing Child, child listed first in the source.
            $tree = [ordered]@{ Hierarchies = @(
                    [ordered]@{ Name = 'Genus'; Id = 100; Children = @([ordered]@{ Name = 'Child species'; Id = 102 }); Synonyms = @([ordered]@{ Name = 'Old genus'; Id = 101 }) }
                ) }
            @(Get-NeoIPCInfectiousAgentConcept -Node $tree | ForEach-Object { $_.Id }) | Should -Be @(100, 101, 102)
        }
        It 'skips higher-rank nodes that carry no Id' {
            (@(Get-NeoIPCInfectiousAgentConcept -Node $script:GenTree) | Where-Object { $_.Name -eq 'Bacteria' }).Count | Should -Be 0
        }
        It 'fails loud on an Id-bearing node with a blank or non-integer Id' {
            { Get-NeoIPCInfectiousAgentConcept -Node ([ordered]@{ Hierarchies = @([ordered]@{ Name = 'X'; Id = '' }) }) } | Should -Throw '*blank or non-integer Id*'
            { Get-NeoIPCInfectiousAgentConcept -Node ([ordered]@{ Hierarchies = @([ordered]@{ Name = 'X'; Id = 'abc' }) }) } | Should -Throw '*blank or non-integer Id*'
        }
        It 'fails loud on an Id-bearing node with a blank Name' {
            { Get-NeoIPCInfectiousAgentConcept -Node ([ordered]@{ Hierarchies = @([ordered]@{ Name = ''; Id = 7 }) }) } | Should -Throw '*blank Name*'
        }
        It 'lists the options as users look for them: Unidentifiable, Not listed, then the agents alphabetically, wherever the ontology has them' {
            # The ontology's order is the taxonomy's: the viruses first, a synonym beside its concept, a genus with its species.
            $directory = Join-Path $TestDrive 'onto-order'
            $null = New-Item -ItemType Directory -Path $directory -Force
            $y = Join-Path $directory 'NeoIPC-Infectious-Agents.yaml'
            Set-TestFileContent -LiteralPath $y -Encoding utf8 -Value @'
Hierarchies:
- Name: Not listed
  ConceptType: Unknown
  Id: 0
- Name: Viruses
  ConceptType: Domain
  Children:
  - Name: Zika virus
    ConceptType: Species
    Id: 40
  - Name: Orthoherpesviridae
    ConceptType: Family
    Id: 41
- Name: Bacteria
  ConceptType: Domain
  Children:
  - Name: Staphylococcus
    ConceptType: Genus
    Id: 30
    Children:
    - Name: Staphylococcus epidermidis
      ConceptType: Species
      Id: 32
    - Name: Staphylococcus aureus
      ConceptType: Species
      Id: 31
  - Name: Escherichia coli
    ConceptType: Species
    Id: 20
    Synonyms:
    - Name: bacillus coli
      Id: 21
- Name: Unidentifiable
  ConceptType: Unknown
  Id: 3561
'@
            Set-TestFileContent -LiteralPath (Join-Path $directory 'NeoIPC-Infectious-Agents.uids.csv') -Encoding utf8 -Value (
                "id,uid`n" + ((0, 20, 21, 30, 31, 32, 40, 41, 3561 | ForEach-Object { "$_,optOrd$('{0:d5}' -f $_)" }) -join "`n"))
            $session = [CultureInfo]::CurrentCulture
            try {
                [CultureInfo]::CurrentCulture = 'et-EE'   # Estonian sorts Z before T.
                $frag = New-NeoIPCPathogenOptionSet -Path $y
            }
            finally { [CultureInfo]::CurrentCulture = $session }
            @($frag['options'] | ForEach-Object { $_['name'] }) | Should -BeExactly @(
                'Unidentifiable', 'Not listed', 'bacillus coli [synonym]', 'Escherichia coli [species]', 'Orthoherpesviridae [family]',
                'Staphylococcus [genus]', 'Staphylococcus aureus [species]', 'Staphylococcus epidermidis [species]', 'Zika virus [species]')
            @($frag['options'] | ForEach-Object { $_['sortOrder'] }) | Should -Be @(1..9)
            # DHIS2 takes the order from the set's list.
            @($frag['optionSets'][0]['options'] | ForEach-Object { $_['id'] }) | Should -BeExactly @($frag['options'] | ForEach-Object { $_['id'] })
        }
        It 'emits one option per Id-bearing node (code=Id, name=Name+tag, 1-based sortOrder)' {
            $frag = New-NeoIPCPathogenOptionSet -Path $script:GenYaml
            @($frag['optionSets']).Count | Should -Be 1
            @($frag['options']).Count | Should -Be 4
            $os = @($frag['optionSets'])[0]
            $os['code'] | Should -BeExactly 'NEOIPC_PATHOGENS'
            $os['valueType'] | Should -BeExactly 'INTEGER_ZERO_OR_POSITIVE'
            @($os['options']).Count | Should -Be 4
            @($frag['options'] | ForEach-Object { $_['code'] }) | Should -Be @('0', '12', '10', '11')
            @($frag['options'] | ForEach-Object { $_['sortOrder'] }) | Should -Be @(1, 2, 3, 4)
            @($frag['options'] | ForEach-Object { $_['name'] }) | Should -Be @('Not listed', 'Bacillus coli [synonym]', 'Escherichia [genus]', 'Escherichia coli [species]')
            (@($frag['options'])[0]['optionSet']['id']) | Should -BeExactly $os['id']
            (Test-NeoIPCMetadataUid -Id $os['id']) | Should -BeTrue
        }
        It 'takes every option UID from the sidecar beside the ontology, deriving none' {
            $frag = New-NeoIPCPathogenOptionSet -Path $script:GenYaml
            @($frag['options'] | ForEach-Object { "$($_['code']),$($_['id'])" } | Sort-Object) |
                Should -Be @($script:GenUids.GetEnumerator() | ForEach-Object { "$($_.Key),$($_.Value)" } | Sort-Object)
        }
        It 'takes the option-set + option UIDs from source (-OptionSetUid + the sidecar) and sharing from the export' {
            $sidecar = Join-Path $TestDrive 'uids-export.csv'
            Set-TestFileContent -LiteralPath $sidecar -Encoding utf8 -Value "id,uid`n0,optExist000`n10,optExist010`n11,optExist001`n12,optExist012"
            $existing = @{
                optionSets = @([ordered]@{ id = 'osPathogn01'; code = 'NEOIPC_PATHOGENS'; name = 'old'; sharing = @{ public = 'rw------' } })
                options    = @([ordered]@{ id = 'optExist001'; code = '11'; name = 'old'; optionSet = [ordered]@{ id = 'osPathogn01' } })
            }
            $frag = New-NeoIPCPathogenOptionSet -Path $script:GenYaml -OptionSetUid 'osPathogn01' -UidSidecarPath $sidecar -ExistingPackage $existing
            (@($frag['optionSets'])[0]['id']) | Should -BeExactly 'osPathogn01'   # from -OptionSetUid (source)
            (@($frag['optionSets'])[0]['sharing']) | Should -Not -BeNullOrEmpty    # from the export
            (@($frag['options'] | Where-Object { $_['code'] -eq '11' })[0]['id']) | Should -BeExactly 'optExist001'   # from the sidecar
            (@($frag['options'] | Where-Object { $_['code'] -eq '12' })[0]['id']) | Should -BeExactly 'optExist012'   # deployed or not
        }
        It 'identity is SOURCE, not the export: when the sidecar/-OptionSetUid disagree with the export, source wins' {
            # The export carries DIFFERENT well-formed UIDs for the same deployed code 11 — they must be ignored for
            # identity (the export is read only for sharing + the no-silent-drop validation). No other test fails were
            # identity taken from the export by code.
            $sidecar = Join-Path $TestDrive 'uids-source.csv'
            Set-TestFileContent -LiteralPath $sidecar -Encoding utf8 -Value "id,uid`n0,srcUID00000`n10,srcUID00010`n11,srcUID00011`n12,srcUID00012"
            $existing = @{
                optionSets = @([ordered]@{ id = 'osExport001'; code = 'NEOIPC_PATHOGENS'; name = 'old' })
                options    = @([ordered]@{ id = 'expUID00011'; code = '11'; name = 'old'; optionSet = [ordered]@{ id = 'osExport001' } })
            }
            $frag = New-NeoIPCPathogenOptionSet -Path $script:GenYaml -OptionSetUid 'osSource001' -UidSidecarPath $sidecar -ExistingPackage $existing
            $os = @($frag['optionSets'])[0]
            $os['id'] | Should -BeExactly 'osSource001'      # from -OptionSetUid (source)
            $os['id'] | Should -Not -Be 'osExport001'        # NOT the export's option-set id
            $o11 = @($frag['options'] | Where-Object { $_['code'] -eq '11' })[0]
            $o11['id'] | Should -BeExactly 'srcUID00011'     # from the sidecar (source)
            $o11['id'] | Should -Not -Be 'expUID00011'       # NOT the export's option id, even though code 11 matches
            $o12 = @($frag['options'] | Where-Object { $_['code'] -eq '12' })[0]
            $o12['id'] | Should -BeExactly 'srcUID00012'
        }
        It 'fails loud when the export carries a deployed code absent from the ontology (no silent drop)' {
            $existing = @{
                optionSets = @([ordered]@{ id = 'osPathogn01'; code = 'NEOIPC_PATHOGENS'; name = 'old' })
                options    = @([ordered]@{ id = 'optGhost001'; code = '9999'; name = 'ghost'; optionSet = [ordered]@{ id = 'osPathogn01' } })
            }
            { New-NeoIPCPathogenOptionSet -Path $script:GenYaml -ExistingPackage $existing } | Should -Throw '*9999*'
        }
        It 'fails loud when the export option set code differs from the target code only in case' {
            # A code is case-exact in DHIS2 (typedEquals, BaseIdentifiableObject.java:547-548): the twin set is a
            # different object, so the supplied package carries no deployed set and the lookup must fail loud,
            # not reconcile against the twin's sharing.
            $existing = @{
                optionSets = @([ordered]@{ id = 'osPathogn01'; code = 'neoipc_pathogens'; name = 'old'; sharing = @{ public = 'rw------' } })
                options    = @([ordered]@{ id = 'optExist001'; code = '11'; name = 'old'; optionSet = [ordered]@{ id = 'osPathogn01' } })
            }
            { New-NeoIPCPathogenOptionSet -Path $script:GenYaml -ExistingPackage $existing } |
                Should -Throw '*was not found in the supplied*'
        }
        It 'does not fold an option owned by a case twin of the option set UID into the deployed code set' {
            # The owner reference decides ownership by UID, and DHIS2 objects compare UIDs case-exactly
            # (typedEquals, BaseIdentifiableObject.java:547-548); the ghost option belongs to another set and must
            # stay out of this set's deployed-code accounting, not fail it with a drop.
            $existing = @{
                optionSets = @([ordered]@{ id = 'osPathogn01'; code = 'NEOIPC_PATHOGENS'; name = 'old' })
                options    = @([ordered]@{ id = 'optGhost002'; code = '9998'; name = 'ghost'; optionSet = [ordered]@{ id = 'ospathogn01' } })
            }
            { New-NeoIPCPathogenOptionSet -Path $script:GenYaml -ExistingPackage $existing } | Should -Not -Throw
        }
        It 'fails loud on a duplicate Id in the ontology' {
            # In a directory of its own, so that no sidecar lies beside it for the generator to read first.
            $dupDirectory = Join-Path $TestDrive 'onto-duplicate'
            $null = New-Item -ItemType Directory -Path $dupDirectory -Force
            $dupYaml = Join-Path $dupDirectory 'NeoIPC-Infectious-Agents.yaml'
            Set-TestFileContent -LiteralPath $dupYaml -Encoding utf8 -Value @'
Hierarchies:
- Name: A
  Id: 5
- Name: B
  Id: 5
'@
            { New-NeoIPCPathogenOptionSet -Path $dupYaml } | Should -Throw '*Duplicate option code 5*'
        }
        It 'refuses an option-set UID that is no DHIS2 UID, deriving none' {
            { New-NeoIPCPathogenOptionSet -Path $script:GenYaml -OptionSetUid 'BAD!' } | Should -Throw "*'BAD!' is not a DHIS2 UID*"
        }
        It 'refuses option codes whose sidecar UID is missing or malformed, naming each with its own remedy, and derives none' {
            $sidecar = Join-Path $TestDrive 'uids-lacking.csv'
            Set-TestFileContent -LiteralPath $sidecar -Encoding utf8 -Value "id,uid`n0,optNotLst00`n10,short`n11,`n"   # 10 and 11 malformed, 12 absent
            $message = { New-NeoIPCPathogenOptionSet -Path $script:GenYaml -UidSidecarPath $sidecar } | Should -Throw -PassThru | ForEach-Object { $_.Exception.Message }
            $message | Should -BeLike '1 option code(s) have no UID in the sidecar*: 12. Add-NeoIPCInfectiousAgentUid draws a random one for each Id without one. *'
            $message | Should -BeLike '* 2 option code(s) have a malformed UID in the sidecar*: 10, 11. Restore each from the sidecar''s history*'
            { New-NeoIPCPathogenOptionSet -Path $script:GenYaml -UidSidecarPath (Join-Path $TestDrive 'no-such-sidecar.csv') } | Should -Throw '*4 option code(s) have no UID in the sidecar*: 0, 10, 11, 12.*'
        }
        It 'fails loud when two option codes in the sidecar share a UID' {
            $sidecar = Join-Path $TestDrive 'uids-shared.csv'
            Set-TestFileContent -LiteralPath $sidecar -Encoding utf8 -Value "id,uid`n0,optNotLst00`n10,optEscher10`n11,dupSharedAA`n12,dupSharedAA"   # valid UID shape, shared
            { New-NeoIPCPathogenOptionSet -Path $script:GenYaml -UidSidecarPath $sidecar } | Should -Throw '*UID collision*'
        }
        It 'fails loud when the ontology has no Id-bearing concepts (would orphan the bindings)' {
            $emptyDirectory = Join-Path $TestDrive 'onto-empty'
            $null = New-Item -ItemType Directory -Path $emptyDirectory -Force
            $emptyYaml = Join-Path $emptyDirectory 'NeoIPC-Infectious-Agents.yaml'
            Set-TestFileContent -LiteralPath $emptyYaml -Encoding utf8 -Value @'
Hierarchies:
- Name: Bacteria
  ConceptType: Domain
  Children:
  - Name: Escherichia
    ConceptType: Genus
'@
            { New-NeoIPCPathogenOptionSet -Path $emptyYaml } | Should -Throw '*No Id-bearing concepts*'
        }
        It 'fails loud when -ExistingPackage is supplied but lacks the target option set' {
            $existing = @{ optionSets = @([ordered]@{ id = 'osPathogn01'; code = 'SOME_OTHER_SET' }); options = @() }
            { New-NeoIPCPathogenOptionSet -Path $script:GenYaml -ExistingPackage $existing } | Should -Throw '*not found in the supplied*'
        }
        It 'regenerates the option and set names from the ontology, not a preserved drifted name' {
            $existing = @{
                optionSets = @([ordered]@{ id = 'osPathogn01'; code = 'NEOIPC_PATHOGENS'; name = 'DRIFTED SET NAME' })
                options    = @([ordered]@{ id = 'optExist001'; code = '11'; name = 'DRIFTED OPTION'; optionSet = [ordered]@{ id = 'osPathogn01' } })
            }
            $frag = New-NeoIPCPathogenOptionSet -Path $script:GenYaml -ExistingPackage $existing
            (@($frag['optionSets'])[0]['name']) | Should -BeExactly 'NeoIPC Pathogen options'
            (@($frag['options'] | Where-Object { $_['code'] -eq '11' })[0]['name']) | Should -BeExactly 'Escherichia coli [species]'
        }
        It 'emits optionSet.options in the same order as the options list / sortOrder (the DHIS2 ordering authority)' {
            $frag = New-NeoIPCPathogenOptionSet -Path $script:GenYaml
            $os = @($frag['optionSets'])[0]
            @($os['options'] | ForEach-Object { $_['id'] }) | Should -Be @($frag['options'] | ForEach-Object { $_['id'] })
        }
        It 'honours the -OptionSetCode / -OptionSetName / -ValueType overrides' {
            $frag = New-NeoIPCPathogenOptionSet -Path $script:GenYaml -OptionSetCode 'MY_SET' -OptionSetName 'Custom name' -ValueType 'TEXT'
            $os = @($frag['optionSets'])[0]
            $os['code'] | Should -BeExactly 'MY_SET'
            $os['name'] | Should -BeExactly 'Custom name'
            $os['valueType'] | Should -BeExactly 'TEXT'
            $os['id'] | Should -BeExactly $script:NeoIPCPathogenOptionSetUid   # the default -OptionSetUid (source), not derived from the code
        }
        It 'Get-NeoIPCPathogenUidMap reads id->uid, is empty when absent, and fails loud on a blank/duplicate id' {
            (Get-NeoIPCPathogenUidMap -Path (Join-Path $TestDrive 'no-such-sidecar.csv')).Count | Should -Be 0
            $ok = Join-Path $TestDrive 'uids-ok.csv'
            Set-TestFileContent -LiteralPath $ok -Encoding utf8 -Value "id,uid`n11,optExist001`n12,optExist002"
            $m = Get-NeoIPCPathogenUidMap -Path $ok
            $m['11'] | Should -BeExactly 'optExist001'
            $m.ContainsKey('99') | Should -BeFalse
            $dup = Join-Path $TestDrive 'uids-dup.csv'
            Set-TestFileContent -LiteralPath $dup -Encoding utf8 -Value "id,uid`n11,a`n11,b"
            { Get-NeoIPCPathogenUidMap -Path $dup } | Should -Throw '*Duplicate*'
            $blank = Join-Path $TestDrive 'uids-blank.csv'
            Set-TestFileContent -LiteralPath $blank -Encoding utf8 -Value "id,uid`n,xUID00abcde"
            { Get-NeoIPCPathogenUidMap -Path $blank } | Should -Throw '*blank id*'
        }
        It 'generates from source alone (no -ExistingPackage): set UID from -OptionSetUid, options from the sidecar' {
            $sidecar = Join-Path $TestDrive 'uids-source-alone.csv'
            Set-TestFileContent -LiteralPath $sidecar -Encoding utf8 -Value "id,uid`n0,optSrc00000`n10,optSrc00010`n11,optSrc00011`n12,optSrc00012"
            $frag = New-NeoIPCPathogenOptionSet -Path $script:GenYaml -OptionSetUid 'osSrcOnly01' -UidSidecarPath $sidecar
            @($frag['optionSets'])[0]['id'] | Should -BeExactly 'osSrcOnly01'
            @($frag['optionSets'])[0].Contains('sharing') | Should -BeFalse
            @($frag['options'] | Where-Object { $_['code'] -eq '11' })[0]['id'] | Should -BeExactly 'optSrc00011'
            @($frag['options'] | Where-Object { $_['code'] -eq '12' })[0]['id'] | Should -BeExactly 'optSrc00012'
        }
        It 'Get-NeoIPCPoTranslationMap reads a po4a YAML .po: skips header/untranslated/identical/obsolete, joins wrapped' {
            $po = Join-Path $TestDrive 'map.po'
            Set-TestFileContent -LiteralPath $po -Encoding utf8 -Value @'
msgid ""
msgstr ""
"Language: de\n"

#. type: Hash Value: Hierarchies ConceptType
#: metadata/common/infectious-agents/NeoIPC-Infectious-Agents.yaml:1
#, no-wrap
msgid "Species"
msgstr "Art"

msgid "Untranslated"
msgstr ""

msgid "Identical"
msgstr "Identical"

#~ msgid "obsolete-key"
#~ msgstr "obsolete-value"

#, fuzzy, no-wrap
#| msgid "synonym for {0}"
msgid "synonym"
msgstr "Synonym für {0}"

msgid "Wrapped"
msgstr ""
"Wra"
"pped-DE"
'@
            $map = Get-NeoIPCPoTranslationMap -Path $po
            $map['Species'] | Should -BeExactly 'Art'
            $map['Wrapped'] | Should -BeExactly 'Wrapped-DE'
            $map.Contains('Untranslated') | Should -BeFalse
            $map.Contains('Identical') | Should -BeFalse
            $map.Contains('obsolete-key') | Should -BeFalse
            $map.Contains('synonym') | Should -BeFalse    # fuzzy msgmerge guess — skipped, like gettext
            $map.Count | Should -Be 2

            $withIdentical = Get-NeoIPCPoTranslationMap -Path $po -IncludeIdentical
            $withIdentical['Identical'] | Should -BeExactly 'Identical'
            $withIdentical.Contains('Untranslated') | Should -BeFalse
            $withIdentical.Contains('synonym') | Should -BeFalse
            $withIdentical.Count | Should -Be 3
        }
        It 'Get-NeoIPCPoTranslationMap returns an empty map for an absent catalogue' {
            $map = Get-NeoIPCPoTranslationMap -Path (Join-Path $TestDrive 'no-such.po')
            $map.Count | Should -Be 0
        }
        It 'composes per-locale option labels from a .po: localized name + rank/synonym word, English fallback, no tag for Unknown' {
            $dir = Join-Path $TestDrive 'po-composed'
            New-Item -ItemType Directory -Path $dir | Out-Null
            Set-TestFileContent -LiteralPath (Join-Path $dir 'infectious_agents.de.po') -Encoding utf8 -Value @'
msgid ""
msgstr ""
"Language: de\n"

msgid "Genus"
msgstr "Gattung"

msgid "Species"
msgstr "Art"

msgid "synonym"
msgstr "Synonym"

msgid "Not listed"
msgstr "Nicht aufgeführt"

msgid "Escherichia coli"
msgstr "Escherichia coli"
'@
            $frag = New-NeoIPCPathogenOptionSet -Path $script:GenYaml -PoDirectory $dir
            $byCode = @{}; foreach ($o in @($frag['options'])) { $byCode[[string]$o['code']] = $o }
            # English source names are unchanged.
            $byCode['10']['name'] | Should -BeExactly 'Escherichia [genus]'
            $byCode['11']['name'] | Should -BeExactly 'Escherichia coli [species]'
            # Each option carries exactly the composed German label: localized rank (verbatim casing), the
            # synonym word, the localized name where translated, English fallback otherwise, no tag for Unknown.
            (@($byCode['0']['translations']) | Where-Object { $_.locale -eq 'de' }).value  | Should -BeExactly 'Nicht aufgeführt'
            (@($byCode['10']['translations']) | Where-Object { $_.locale -eq 'de' }).value | Should -BeExactly 'Escherichia [Gattung]'
            (@($byCode['11']['translations']) | Where-Object { $_.locale -eq 'de' }).value | Should -BeExactly 'Escherichia coli [Art]'
            (@($byCode['12']['translations']) | Where-Object { $_.locale -eq 'de' }).value | Should -BeExactly 'Bacillus coli [Synonym]'
            @($byCode['11']['translations'])[0].property | Should -BeExactly 'NAME'   # DHIS2 ObjectTranslation token (uppercase, case-sensitive)
        }
        It 'omits a translations[] entry where the locale leaves the label identical to the English source' {
            $dir = Join-Path $TestDrive 'po-identical'
            New-Item -ItemType Directory -Path $dir | Out-Null
            # Only the genus rank is translated, so only the genus option's label differs; the rest stay English.
            Set-TestFileContent -LiteralPath (Join-Path $dir 'infectious_agents.it.po') -Encoding utf8 -Value @'
msgid ""
msgstr ""
"Language: it\n"

msgid "Genus"
msgstr "Genere"
'@
            $frag = New-NeoIPCPathogenOptionSet -Path $script:GenYaml -PoDirectory $dir
            $byCode = @{}; foreach ($o in @($frag['options'])) { $byCode[[string]$o['code']] = $o }
            (@($byCode['10']['translations']) | Where-Object { $_.locale -eq 'it' }).value | Should -BeExactly 'Escherichia [Genere]'
            $byCode['0']['translations']  | Should -BeNullOrEmpty
            $byCode['11']['translations'] | Should -BeNullOrEmpty
            $byCode['12']['translations'] | Should -BeNullOrEmpty
        }
        It 'emits one translations[] entry per translated locale, in deterministic (filename-sorted) locale order' {
            $dir = Join-Path $TestDrive 'po-locales'
            New-Item -ItemType Directory -Path $dir | Out-Null
            Set-TestFileContent -LiteralPath (Join-Path $dir 'infectious_agents.de.po') -Encoding utf8 -Value @'
msgid ""
msgstr ""
"Language: de\n"

msgid "Genus"
msgstr "Gattung"
'@
            Set-TestFileContent -LiteralPath (Join-Path $dir 'infectious_agents.es.po') -Encoding utf8 -Value @'
msgid ""
msgstr ""
"Language: es\n"

msgid "Genus"
msgstr "Género"
'@
            $frag = New-NeoIPCPathogenOptionSet -Path $script:GenYaml -PoDirectory $dir
            $genus = @($frag['options'] | Where-Object { [string]$_['code'] -eq '10' })[0]
            $t = @($genus['translations'])
            $t.Count | Should -Be 2
            @($t | ForEach-Object { $_.locale }) | Should -Be @('de', 'es')   # filename-sorted, deterministic
            @($t | ForEach-Object { $_.property }) | Should -Be @('NAME', 'NAME')
            ($t | Where-Object { $_.locale -eq 'de' }).value | Should -BeExactly 'Escherichia [Gattung]'
            ($t | Where-Object { $_.locale -eq 'es' }).value | Should -BeExactly 'Escherichia [Género]'
        }
    }

    Describe 'Resistance effective-flag computation (own-or-inherited, false overrides)' {
        BeforeAll {
            Import-Module powershell-yaml -ErrorAction Stop
            # A genus carries Carbapenems; its species inherits it; a synonym under the species inherits it too.
            # A sibling genus carries nothing (all categories false). Verifies inheritance down Children + Synonyms
            # and the YAML-key -> category-key mapping (Carbapenems -> carbapenem-resistant).
            $yaml = @'
Hierarchies:
- Name: Not listed
  Id: 0
  MRSA: true
  VRE: true
  3GCR: true
  Carbapenems: true
  Colistin: true
- Name: Bacteria
  Children:
  - Name: Klebsiella
    Id: 100
    Carbapenems: true
    Children:
    - Name: Klebsiella pneumoniae
      Id: 101
      Synonyms:
      - Name: Old klebsiella
        Id: 102
  - Name: Lactobacillus
    Id: 200
    Children:
    - Name: Lactobacillus acidophilus
      Id: 201
'@
            $script:FlagTree = ($yaml | ConvertFrom-Yaml)
        }

        It 'inherits a flag down Children and Synonyms (genus -> species -> synonym)' {
            $flags = @(Get-NeoIPCResistanceFlag -Node $script:FlagTree)
            ($flags | Where-Object { $_.Id -eq 100 })['carbapenem-resistant'] | Should -BeTrue
            ($flags | Where-Object { $_.Id -eq 101 })['carbapenem-resistant'] | Should -BeTrue
            ($flags | Where-Object { $_.Id -eq 102 })['carbapenem-resistant'] | Should -BeTrue
        }
        It 'defaults to false where no flag is set on the node or any ancestor' {
            $flags = @(Get-NeoIPCResistanceFlag -Node $script:FlagTree)
            ($flags | Where-Object { $_.Id -eq 201 })['carbapenem-resistant'] | Should -BeFalse
            ($flags | Where-Object { $_.Id -eq 101 })['MRSA'] | Should -BeFalse
        }
        It 'maps the YAML flag keys to the DHIS2 category keys' {
            $flags = @(Get-NeoIPCResistanceFlag -Node $script:FlagTree)
            $notListed = $flags | Where-Object { $_.Id -eq 0 }
            @($notListed.Keys) | Should -Be @('Id', '3GCR', 'carbapenem-resistant', 'colistin-resistant', 'MRSA', 'VRE')
            $notListed['colistin-resistant'] | Should -BeTrue
        }
        It 'honours an explicit false that overrides an inherited true (and re-inherits below)' {
            $tree = [ordered]@{ Hierarchies = @(
                    [ordered]@{ Name = 'Genus'; Id = 1; Carbapenems = $true; Children = @(
                            [ordered]@{ Name = 'Exception species'; Id = 2; Carbapenems = $false; Children = @(
                                    [ordered]@{ Name = 'Sub'; Id = 3 }
                                ) }
                            [ordered]@{ Name = 'Normal species'; Id = 4 }
                        ) }
                ) }
            $flags = @(Get-NeoIPCResistanceFlag -Node $tree)
            ($flags | Where-Object { $_.Id -eq 1 })['carbapenem-resistant'] | Should -BeTrue
            ($flags | Where-Object { $_.Id -eq 2 })['carbapenem-resistant'] | Should -BeFalse
            ($flags | Where-Object { $_.Id -eq 3 })['carbapenem-resistant'] | Should -BeFalse
            ($flags | Where-Object { $_.Id -eq 4 })['carbapenem-resistant'] | Should -BeTrue
        }
        It 'fails loud on a non-boolean flag value' {
            $tree = [ordered]@{ Hierarchies = @([ordered]@{ Name = 'X'; Id = 9; Carbapenems = 'maybe' }) }
            { Get-NeoIPCResistanceFlag -Node $tree } | Should -Throw '*non-boolean*'
        }

        It 'aggregates code sets per category, ascending and category-keyed' {
            $sets = Get-NeoIPCResistanceCodeSet -Node $script:FlagTree
            @($sets.Keys) | Should -Be @('3GCR', 'carbapenem-resistant', 'colistin-resistant', 'MRSA', 'VRE')
            # Id 0 (all flags) + the carbapenem-flagged Klebsiella clade (100/101/102); Lactobacillus excluded.
            @($sets['carbapenem-resistant']) | Should -Be @(0, 100, 101, 102)
            # Only Id 0 carries 3GCR/MRSA/VRE/colistin in this fixture.
            @($sets['3GCR']) | Should -Be @(0)
            @($sets['MRSA']) | Should -Be @(0)
            @($sets['colistin-resistant']) | Should -Be @(0)
        }
        It 'sorts numerically, not lexically' {
            $tree = [ordered]@{ Hierarchies = @(
                    [ordered]@{ Name = 'A'; Id = 100; MRSA = $true }
                    [ordered]@{ Name = 'B'; Id = 9; MRSA = $true }
                    [ordered]@{ Name = 'C'; Id = 21; MRSA = $true }
                ) }
            @((Get-NeoIPCResistanceCodeSet -Node $tree)['MRSA']) | Should -Be @(9, 21, 100)
        }
    }

    Describe 'Pathogen data-element generation' {
        BeforeAll {
            $script:DePlan = @(Get-NeoIPCPathogenDataElementPlan)
            # Synthetic export covering every matrix DE (stub: id + description + categoryCombo) plus the option
            # sets the DEs bind, so the generator can reuse content and resolve option-set codes.
            $des = foreach ($d in $script:DePlan) {
                [ordered]@{
                    id            = (New-NeoIPCMetadataUid -Type 'dataElements' -NaturalKey $d.Code)
                    code          = $d.Code
                    description   = ('desc for {0}' -f $d.Code)
                    categoryCombo = [ordered]@{ id = 'bjDvmb4bfuf' }
                }
            }
            $script:DePackage = @{
                dataElements = @($des)
                optionSets   = @(
                    [ordered]@{ id = 'osPathogn01'; code = 'NEOIPC_PATHOGENS' },
                    [ordered]@{ id = 'TnE2yuSrqEP'; code = 'NEOIPC_YES_NO_NOT_TESTED' },
                    [ordered]@{ id = 'B3oP3uOI5Ef'; code = 'NEOIPC_BSI_PATHOGEN_RECOVERED_FROM' },
                    [ordered]@{ id = 'Y64Emj9405U'; code = 'NEOIPC_HAP_RESPIRATORY_TRACT_SAMPLE_SOURCES' }
                )
            }
        }

        It 'expands the capability matrix to 135 per-slot data elements' {
            $script:DePlan.Count | Should -Be 135
        }
        It 'gives a BSI primary slot the full suffix set (base + NAME + 5 resistance + SOURCE + MULTIPLE), in order' {
            @($script:DePlan | Where-Object { $_.Code -like 'NEOIPC_BSI_PATHOGEN_1*' } | ForEach-Object { $_.Code }) | Should -Be @(
                'NEOIPC_BSI_PATHOGEN_1', 'NEOIPC_BSI_PATHOGEN_1_NAME', 'NEOIPC_BSI_PATHOGEN_1_3GCR',
                'NEOIPC_BSI_PATHOGEN_1_CAR', 'NEOIPC_BSI_PATHOGEN_1_COR', 'NEOIPC_BSI_PATHOGEN_1_MRSA',
                'NEOIPC_BSI_PATHOGEN_1_VRE', 'NEOIPC_BSI_PATHOGEN_1_SOURCE', 'NEOIPC_BSI_PATHOGEN_1_MULTIPLE')
        }
        It 'gives HAP primary a SOURCE but no MULTIPLE; SSI primary neither' {
            (@($script:DePlan | Where-Object { $_.Code -eq 'NEOIPC_HAP_PATHOGEN_1_SOURCE' }).Count) | Should -Be 1
            (@($script:DePlan | Where-Object { $_.Code -eq 'NEOIPC_HAP_PATHOGEN_1_MULTIPLE' }).Count) | Should -Be 0
            (@($script:DePlan | Where-Object { $_.Code -eq 'NEOIPC_SSI_PATHOGEN_1_SOURCE' }).Count) | Should -Be 0
        }
        It 'gives a secondary-BSI slot only base + NAME + 5 resistance (no SOURCE/MULTIPLE)' {
            $nec1 = @($script:DePlan | Where-Object { $_.Code -like 'NEOIPC_NEC_SEC_BSI_PATHOGEN_1*' })
            $nec1.Count | Should -Be 7
            (@($nec1 | Where-Object { $_.Code -match '_(SOURCE|MULTIPLE)$' }).Count) | Should -Be 0
            (@($nec1)[0].Name) | Should -BeExactly 'NeoIPC NEC Secondary BSI organism 1'
            (@($nec1)[0].OptionSetCode) | Should -BeExactly 'NEOIPC_PATHOGENS'
        }
        It 'binds the correct option sets, value types and names per suffix' {
            $base = @($script:DePlan | Where-Object { $_.Code -eq 'NEOIPC_BSI_PATHOGEN_1' })[0]
            $base.ValueType | Should -BeExactly 'INTEGER_ZERO_OR_POSITIVE'
            $base.OptionSetCode | Should -BeExactly 'NEOIPC_PATHOGENS'
            $base.FormName | Should -BeExactly 'Organism 1'
            $gcr = @($script:DePlan | Where-Object { $_.Code -eq 'NEOIPC_BSI_PATHOGEN_1_3GCR' })[0]
            $gcr.ValueType | Should -BeExactly 'INTEGER'
            $gcr.OptionSetCode | Should -BeExactly 'NEOIPC_YES_NO_NOT_TESTED'
            $gcr.Name | Should -BeExactly 'NeoIPC BSI Organism 1 3GCR'
            $gcr.FormName | Should -BeExactly '- 3GCR'
            (@($script:DePlan | Where-Object { $_.Code -eq 'NEOIPC_BSI_PATHOGEN_1_SOURCE' })[0].OptionSetCode) | Should -BeExactly 'NEOIPC_BSI_PATHOGEN_RECOVERED_FROM'
            (@($script:DePlan | Where-Object { $_.Code -eq 'NEOIPC_HAP_PATHOGEN_1_SOURCE' })[0].OptionSetCode) | Should -BeExactly 'NEOIPC_HAP_RESPIRATORY_TRACT_SAMPLE_SOURCES'
            $mult = @($script:DePlan | Where-Object { $_.Code -eq 'NEOIPC_BSI_PATHOGEN_1_MULTIPLE' })[0]
            $mult.ValueType | Should -BeExactly 'TRUE_ONLY'
            $mult.OptionSetCode | Should -BeNullOrEmpty
        }

        It 'generates 135 DEs, reusing id/description/categoryCombo and resolving option-set bindings' {
            $frag = New-NeoIPCPathogenDataElement -ExistingPackage $script:DePackage
            @($frag['dataElements']).Count | Should -Be 135
            $byCode = @{}; foreach ($de in @($frag['dataElements'])) { $byCode[[string]$de['code']] = $de }
            $base = $byCode['NEOIPC_BSI_PATHOGEN_1']
            $base['optionSet']['id'] | Should -BeExactly 'osPathogn01'
            $base['valueType'] | Should -BeExactly 'INTEGER_ZERO_OR_POSITIVE'
            $base['name'] | Should -BeExactly 'NeoIPC BSI Organism 1'
            $base['description'] | Should -BeExactly 'desc for NEOIPC_BSI_PATHOGEN_1'
            $base['categoryCombo']['id'] | Should -BeExactly 'bjDvmb4bfuf'
            $base['id'] | Should -BeExactly (New-NeoIPCMetadataUid -Type 'dataElements' -NaturalKey 'NEOIPC_BSI_PATHOGEN_1')
            $base['zeroIsSignificant'] | Should -BeTrue
            $byCode['NEOIPC_BSI_PATHOGEN_1_3GCR']['optionSet']['id'] | Should -BeExactly 'TnE2yuSrqEP'
            $byCode['NEOIPC_HAP_PATHOGEN_1_SOURCE']['optionSet']['id'] | Should -BeExactly 'Y64Emj9405U'
            $byCode['NEOIPC_BSI_PATHOGEN_1_NAME']['valueType'] | Should -BeExactly 'TEXT'
            $byCode['NEOIPC_BSI_PATHOGEN_1_NAME'].Contains('optionSet') | Should -BeFalse
            $byCode['NEOIPC_BSI_PATHOGEN_1_MULTIPLE']['valueType'] | Should -BeExactly 'TRUE_ONLY'
            $byCode['NEOIPC_BSI_PATHOGEN_1_MULTIPLE'].Contains('optionSet') | Should -BeFalse
        }
        It 'fails loud when a matrix data element is missing from the package' {
            $pkg = @{
                dataElements = @($script:DePackage['dataElements'] | Where-Object { [string]$_['code'] -ne 'NEOIPC_SSI_PATHOGEN_3_VRE' })
                optionSets   = $script:DePackage['optionSets']
            }
            { New-NeoIPCPathogenDataElement -ExistingPackage $pkg } | Should -Throw '*NEOIPC_SSI_PATHOGEN_3_VRE*'
        }
        It 'fails loud when a bound option set is absent from the package' {
            $pkg = @{
                dataElements = $script:DePackage['dataElements']
                optionSets   = @($script:DePackage['optionSets'] | Where-Object { [string]$_['code'] -ne 'NEOIPC_YES_NO_NOT_TESTED' })
            }
            { New-NeoIPCPathogenDataElement -ExistingPackage $pkg } | Should -Throw '*NEOIPC_YES_NO_NOT_TESTED*'
        }
        It 'normalizes _SOURCE zeroIsSignificant to false for both BSI and HAP (deployed has them inconsistent)' {
            $frag = New-NeoIPCPathogenDataElement -ExistingPackage $script:DePackage
            $byCode = @{}; foreach ($de in @($frag['dataElements'])) { $byCode[[string]$de['code']] = $de }
            $byCode['NEOIPC_BSI_PATHOGEN_1_SOURCE']['zeroIsSignificant'] | Should -BeFalse
            $byCode['NEOIPC_HAP_PATHOGEN_1_SOURCE']['zeroIsSignificant'] | Should -BeFalse
        }
        It 're-mints deterministically when an existing data element carries a structurally invalid id' {
            $des = foreach ($d in $script:DePackage['dataElements']) {
                $c = [ordered]@{}; foreach ($k in $d.Keys) { $c[$k] = $d[$k] }
                if ($c['code'] -eq 'NEOIPC_BSI_PATHOGEN_1') { $c['id'] = 'BAD!' }
                $c
            }
            $frag = New-NeoIPCPathogenDataElement -ExistingPackage @{ dataElements = @($des); optionSets = $script:DePackage['optionSets'] }
            $id = @($frag['dataElements'] | Where-Object { $_['code'] -eq 'NEOIPC_BSI_PATHOGEN_1' })[0]['id']
            (Test-NeoIPCMetadataUid -Id $id) | Should -BeTrue
            $id | Should -BeExactly (New-NeoIPCMetadataUid -Type 'dataElements' -NaturalKey 'NEOIPC_BSI_PATHOGEN_1')
        }
        It 'regenerates name/shortName/formName from the matrix, not a drifted export value' {
            $des = foreach ($d in $script:DePackage['dataElements']) {
                $c = [ordered]@{}; foreach ($k in $d.Keys) { $c[$k] = $d[$k] }
                if ($c['code'] -eq 'NEOIPC_BSI_PATHOGEN_1') { $c['name'] = 'DRIFT'; $c['shortName'] = 'DRIFT'; $c['formName'] = 'DRIFT' }
                $c
            }
            $frag = New-NeoIPCPathogenDataElement -ExistingPackage @{ dataElements = @($des); optionSets = $script:DePackage['optionSets'] }
            $base = @($frag['dataElements'] | Where-Object { $_['code'] -eq 'NEOIPC_BSI_PATHOGEN_1' })[0]
            $base['name'] | Should -BeExactly 'NeoIPC BSI Organism 1'
            $base['shortName'] | Should -BeExactly 'NeoIPC BSI Org. 1'
            $base['formName'] | Should -BeExactly 'Organism 1'
        }
        It 'fails loud when two matrix DE codes in the export share a UID' {
            $des = foreach ($d in $script:DePackage['dataElements']) {
                $c = [ordered]@{}; foreach ($k in $d.Keys) { $c[$k] = $d[$k] }
                if ($c['code'] -in 'NEOIPC_BSI_PATHOGEN_1', 'NEOIPC_BSI_PATHOGEN_2') { $c['id'] = 'dupSharedAA' }
                $c
            }
            { New-NeoIPCPathogenDataElement -ExistingPackage @{ dataElements = @($des); optionSets = $script:DePackage['optionSets'] } } | Should -Throw '*Duplicate data-element id*'
        }
        It 'fails loud when the package carries two data elements with the same code' {
            $des = @($script:DePackage['dataElements']) + , ([ordered]@{ id = 'extraDupAA01'; code = 'NEOIPC_BSI_PATHOGEN_1'; categoryCombo = [ordered]@{ id = 'bjDvmb4bfuf' } })
            { New-NeoIPCPathogenDataElement -ExistingPackage @{ dataElements = @($des); optionSets = $script:DePackage['optionSets'] } } | Should -Throw '*Duplicate data-element code*'
        }
    }

    Describe 'Pathogen program-rule-variable generation' {
        BeforeAll {
            $script:PrvPlan = @(Get-NeoIPCPathogenVariablePlan)
            $baseCodes = @($script:PrvPlan | Where-Object { $_.Kind -eq 'value' } | ForEach-Object { $_.DataElementCode })
            $des = foreach ($c in $baseCodes) { [ordered]@{ code = $c; id = (New-NeoIPCMetadataUid -Type 'dataElements' -NaturalKey $c) } }
            $script:PrvPackage = @{
                programs             = @([ordered]@{ code = 'NEOIPC_CORE'; id = 'progCore001' })
                dataElements         = @($des)
                # one pre-existing PRV, to prove UID preservation by name
                programRuleVariables = @([ordered]@{ name = 'NeoIPC BSI Pathogen 1 value'; id = 'prvBsiP1Val' })
            }
        }

        It 'expands to 108 resistance variables (18 value + 90 may-be)' {
            $script:PrvPlan.Count | Should -Be 108
            (@($script:PrvPlan | Where-Object { $_.Kind -eq 'value' }).Count) | Should -Be 18
            (@($script:PrvPlan | Where-Object { $_.Kind -eq 'mayBe' }).Count) | Should -Be 90
        }
        It 'gives each slot one value + five may-be variables with the right shapes and names' {
            $slot = @($script:PrvPlan | Where-Object { $_.Name -like 'NeoIPC BSI Pathogen 1*' })
            $slot.Count | Should -Be 6
            $val = @($slot | Where-Object { $_.Kind -eq 'value' })[0]
            $val.Name | Should -BeExactly 'NeoIPC BSI Pathogen 1 value'
            $val.SourceType | Should -BeExactly 'DATAELEMENT_CURRENT_EVENT'
            $val.ValueType | Should -BeExactly 'INTEGER_ZERO_OR_POSITIVE'
            $val.UseCodeForOptionSet | Should -BeTrue
            $val.DataElementCode | Should -BeExactly 'NEOIPC_BSI_PATHOGEN_1'
            @($slot | Where-Object { $_.Kind -eq 'mayBe' } | ForEach-Object { $_.Name }) | Should -Be @(
                'NeoIPC BSI Pathogen 1 may be 3GCR', 'NeoIPC BSI Pathogen 1 may be carbapenem-resistant',
                'NeoIPC BSI Pathogen 1 may be colistin-resistant', 'NeoIPC BSI Pathogen 1 may be MRSA',
                'NeoIPC BSI Pathogen 1 may be VRE')
            $mb = @($slot | Where-Object { $_.Kind -eq 'mayBe' })[0]
            $mb.SourceType | Should -BeExactly 'CALCULATED_VALUE'
            $mb.ValueType | Should -BeExactly 'BOOLEAN'
            $mb.DataElementCode | Should -BeNullOrEmpty
        }
        It 'uses the secondary-BSI name template for secondary slots' {
            (@($script:PrvPlan | Where-Object { $_.Kind -eq 'value' -and $_.Stage -eq 'NEC' })[0].Name) |
                Should -BeExactly 'NeoIPC NEC Secondary BSI pathogen 1 value'
        }

        It 'generates 108 PRVs, resolving the base DE + program and preserving the UID by name' {
            $frag = New-NeoIPCPathogenVariable -ExistingPackage $script:PrvPackage
            @($frag['programRuleVariables']).Count | Should -Be 108
            $byName = @{}; foreach ($v in @($frag['programRuleVariables'])) { $byName[[string]$v['name']] = $v }
            $val = $byName['NeoIPC BSI Pathogen 1 value']
            $val['id'] | Should -BeExactly 'prvBsiP1Val'   # preserved from the package
            $val['programRuleVariableSourceType'] | Should -BeExactly 'DATAELEMENT_CURRENT_EVENT'
            $val['useCodeForOptionSet'] | Should -BeTrue
            $val['program']['id'] | Should -BeExactly 'progCore001'
            $val['dataElement']['id'] | Should -BeExactly (New-NeoIPCMetadataUid -Type 'dataElements' -NaturalKey 'NEOIPC_BSI_PATHOGEN_1')
            $mb = $byName['NeoIPC BSI Pathogen 1 may be 3GCR']
            $mb['programRuleVariableSourceType'] | Should -BeExactly 'CALCULATED_VALUE'
            $mb['valueType'] | Should -BeExactly 'BOOLEAN'
            $mb.Contains('dataElement') | Should -BeFalse
            # a value PRV not pre-existing is minted deterministically by name
            $byName['NeoIPC HAP Pathogen 1 value']['id'] | Should -BeExactly (New-NeoIPCMetadataUid -Type 'programRuleVariables' -NaturalKey 'NeoIPC HAP Pathogen 1 value')
        }
        It 'fails loud when the program is absent from the package' {
            $pkg = @{ programs = @(); dataElements = $script:PrvPackage['dataElements']; programRuleVariables = @() }
            { New-NeoIPCPathogenVariable -ExistingPackage $pkg } | Should -Throw '*NEOIPC_CORE*'
        }
        It 'fails loud when the package program code differs from the requested code only in case' {
            # A program code is case-exact in DHIS2 (typedEquals, BaseIdentifiableObject.java:547-548); resolving
            # the twin would emit every reference against a program the caller never asked for.
            $pkg = @{ programs = @([ordered]@{ code = 'neoipc_core'; id = 'progCore001' }); dataElements = $script:PrvPackage['dataElements']; programRuleVariables = @() }
            { New-NeoIPCPathogenVariable -ExistingPackage $pkg } | Should -Throw "*Program 'NEOIPC_CORE' not found*"
        }
        It 'fails loud when a base data element is absent from the package' {
            $pkg = @{
                programs             = $script:PrvPackage['programs']
                dataElements         = @($script:PrvPackage['dataElements'] | Where-Object { [string]$_['code'] -ne 'NEOIPC_BSI_PATHOGEN_1' })
                programRuleVariables = @()
            }
            { New-NeoIPCPathogenVariable -ExistingPackage $pkg } | Should -Throw '*NEOIPC_BSI_PATHOGEN_1*'
        }
        It 're-mints deterministically when a pre-existing PRV carries a structurally invalid id' {
            $pkg = @{
                programs             = $script:PrvPackage['programs']
                dataElements         = $script:PrvPackage['dataElements']
                programRuleVariables = @([ordered]@{ name = 'NeoIPC BSI Pathogen 1 value'; id = 'BAD!' })
            }
            $id = @((New-NeoIPCPathogenVariable -ExistingPackage $pkg)['programRuleVariables'] | Where-Object { $_['name'] -eq 'NeoIPC BSI Pathogen 1 value' })[0]['id']
            (Test-NeoIPCMetadataUid -Id $id) | Should -BeTrue
            $id | Should -BeExactly (New-NeoIPCMetadataUid -Type 'programRuleVariables' -NaturalKey 'NeoIPC BSI Pathogen 1 value')
        }
        It 'fails loud when two PRV names in the export share a UID' {
            $pkg = @{
                programs             = $script:PrvPackage['programs']
                dataElements         = $script:PrvPackage['dataElements']
                programRuleVariables = @(
                    [ordered]@{ name = 'NeoIPC BSI Pathogen 1 value'; id = 'dupSharedAA' },
                    [ordered]@{ name = 'NeoIPC BSI Pathogen 1 may be 3GCR'; id = 'dupSharedAA' })
            }
            { New-NeoIPCPathogenVariable -ExistingPackage $pkg } | Should -Throw '*UID collision for program-rule variable*'
        }
        It 'fails loud when the package carries two PRVs with the same name' {
            $pkg = @{
                programs             = $script:PrvPackage['programs']
                dataElements         = $script:PrvPackage['dataElements']
                programRuleVariables = @(
                    [ordered]@{ name = 'NeoIPC BSI Pathogen 1 value'; id = 'prvDupAAA01' },
                    [ordered]@{ name = 'NeoIPC BSI Pathogen 1 value'; id = 'prvDupAAA02' })
            }
            { New-NeoIPCPathogenVariable -ExistingPackage $pkg } | Should -Throw '*Duplicate program-rule-variable name*'
        }
        It 'honours the -ProgramCode override (and fails loud without it)' {
            $pkg = @{
                programs             = @([ordered]@{ code = 'MY_PROGRAM'; id = 'MyProgram01' })
                dataElements         = $script:PrvPackage['dataElements']
                programRuleVariables = @()
            }
            (@((New-NeoIPCPathogenVariable -ExistingPackage $pkg -ProgramCode 'MY_PROGRAM')['programRuleVariables'])[0]['program']['id']) | Should -BeExactly 'MyProgram01'
            { New-NeoIPCPathogenVariable -ExistingPackage $pkg } | Should -Throw '*NEOIPC_CORE*'
        }
    }

    Describe 'Pathogen resistance-rule generation' {
        BeforeAll {
            Import-Module powershell-yaml -ErrorAction Stop
            $script:RulePlan = @(Get-NeoIPCPathogenRulePlan)

            # Tiny ontology: Id 0 carries every flag; Klebsiella (100) carbapenem only. So the effective code sets
            # are carbapenem-resistant = {0,100} and every other category = {0} — small enough to assert exactly.
            $script:RuleYaml = Join-Path ([System.IO.Path]::GetTempPath()) ('neoipc-rule-{0}.yaml' -f ([guid]::NewGuid().ToString('N')))
            Set-TestFileContent -LiteralPath $script:RuleYaml -Encoding utf8 -Value @'
Hierarchies:
- Name: Not listed
  Id: 0
  3GCR: true
  Carbapenems: true
  Colistin: true
  MRSA: true
  VRE: true
- Name: Bacteria
  Children:
  - Name: Klebsiella
    Id: 100
    Carbapenems: true
'@
            # A package covering the four program stages (each by its NEOIPC_STG_ code — the key the generator now
            # resolves against), every `_<CAT>` resistance DE (by code) and the program — the minimum the generator
            # resolves against. Built from the DE plan so it stays in lockstep. The stages also carry the DE→stage
            # links the real export has (kept for realism; no longer used for stage resolution).
            $repDe = @{ BSI = 'NEOIPC_BSI_PATHOGEN_1_3GCR'; HAP = 'NEOIPC_HAP_PATHOGEN_1_3GCR'; SSI = 'NEOIPC_SSI_PATHOGEN_1_3GCR'; NEC = 'NEOIPC_NEC_SEC_BSI_PATHOGEN_1_3GCR' }
            $stages = foreach ($s in 'BSI', 'HAP', 'SSI', 'NEC') {
                [ordered]@{
                    code                     = "NEOIPC_STG_$s"
                    id                       = (New-NeoIPCMetadataUid -Type 'programStages' -NaturalKey "NEOIPC_$s")
                    programStageDataElements = @([ordered]@{ dataElement = [ordered]@{ id = (New-NeoIPCMetadataUid -Type 'dataElements' -NaturalKey $repDe[$s]) } })
                }
            }
            $resCats = @('3GCR', 'CAR', 'COR', 'MRSA', 'VRE')
            $resDe = foreach ($d in (Get-NeoIPCPathogenDataElementPlan)) {
                if ($d.Suffix -in $resCats) { [ordered]@{ code = $d.Code; id = (New-NeoIPCMetadataUid -Type 'dataElements' -NaturalKey $d.Code) } }
            }
            $script:RulePkg = @{
                programs           = @([ordered]@{ code = 'NEOIPC_CORE'; id = 'progCore001' })
                programStages      = @($stages)
                dataElements       = @($resDe)
                programRules       = @()
                programRuleActions = @()
            }
        }
        AfterAll {
            if ($script:RuleYaml -and (Test-Path -LiteralPath $script:RuleYaml)) { Remove-Item -LiteralPath $script:RuleYaml -Force }
        }

        It 'expands to 270 rules (90 set + 90 may-be + 90 not)' {
            $script:RulePlan.Count | Should -Be 270
            (@($script:RulePlan | Where-Object { $_.Kind -eq 'set' }).Count) | Should -Be 90
            (@($script:RulePlan | Where-Object { $_.Kind -eq 'mayBe' }).Count) | Should -Be 90
            (@($script:RulePlan | Where-Object { $_.Kind -eq 'not' }).Count) | Should -Be 90
        }
        It 'the PathogenCount parameter drives slot expansion (1 -> 90, 3 -> 270)' {
            (@(Get-NeoIPCPathogenRulePlan -PathogenCount 1)).Count | Should -Be 90
            (@(Get-NeoIPCPathogenRulePlan -PathogenCount 3)).Count | Should -Be 270
        }
        It 'produces well-formed single-digit slot codes and names up to the max slot 9' {
            $plan = @(Get-NeoIPCPathogenRulePlan -PathogenCount 9)
            (@($plan | Where-Object { $_.Name -eq 'NeoIPC BSI Pathogen 9 - set carbapenem-resistant' }).Count) | Should -Be 1
            $mb = @($plan | Where-Object { $_.Name -eq 'NeoIPC BSI Pathogen 9 - may be carbapenem-resistant' })[0]
            $mb.CategoryDeCode | Should -BeExactly 'NEOIPC_BSI_PATHOGEN_9_CAR'
            $mb.ValueVariable | Should -BeExactly 'NeoIPC BSI Pathogen 9 value'
        }
        It 'caps the pathogen count at 1..9 (single digit)' {
            { Get-NeoIPCPathogenRulePlan -PathogenCount 0 } | Should -Throw
            { Get-NeoIPCPathogenRulePlan -PathogenCount 10 } | Should -Throw
            # 6 stage-instances (3 primary + 3 secondary) x slots x 5 categories x 3 kinds.
            (@(Get-NeoIPCPathogenRulePlan -PathogenCount 9)).Count | Should -Be (6 * 9 * 5 * 3)
        }
        It 'gives set priority 0 and may-be / not priority 1 (the load-bearing ASSIGN-before-consumer order)' {
            (@($script:RulePlan | Where-Object { $_.Kind -eq 'set' -and $_.Priority -ne 0 }).Count) | Should -Be 0
            (@($script:RulePlan | Where-Object { $_.Kind -in 'mayBe', 'not' -and $_.Priority -ne 1 }).Count) | Should -Be 0
        }
        It 'makes the not condition the exact complement of the may-be condition (mandatory implies shown)' {
            $byKey = @{}
            foreach ($d in $script:RulePlan) { $byKey["$($d.Stage)|$($d.SlotKind)|$($d.Index)|$($d.Category)|$($d.Kind)"] = $d }
            foreach ($d in @($script:RulePlan | Where-Object { $_.Kind -eq 'mayBe' })) {
                $not = $byKey["$($d.Stage)|$($d.SlotKind)|$($d.Index)|$($d.Category)|not"]
                $not.Condition | Should -BeExactly ('!' + $d.Condition)
            }
        }

        It 'generates 270 rules and 270 actions' {
            $frag = New-NeoIPCPathogenRule -Path $script:RuleYaml -ExistingPackage $script:RulePkg
            @($frag['programRules']).Count | Should -Be 270
            @($frag['programRuleActions']).Count | Should -Be 270
        }
        It 'forwards PathogenCount to expansion (1 -> 90 rules + 90 actions)' {
            $frag = New-NeoIPCPathogenRule -Path $script:RuleYaml -ExistingPackage $script:RulePkg -PathogenCount 1
            @($frag['programRules']).Count | Should -Be 90
            @($frag['programRuleActions']).Count | Should -Be 90
        }
        It 'builds the set rule: condition true, priority 0, ASSIGN content=may-be var, data=hasValue + ascending enumeration' {
            $frag = New-NeoIPCPathogenRule -Path $script:RuleYaml -ExistingPackage $script:RulePkg
            $rules = @{}; foreach ($r in @($frag['programRules'])) { $rules[[string]$r['name']] = $r }
            $acts = @{}; foreach ($a in @($frag['programRuleActions'])) { $acts[[string]$a['id']] = $a }

            $car = $rules['NeoIPC BSI Pathogen 1 - set carbapenem-resistant']
            $car['condition'] | Should -BeExactly 'true'
            $car['priority'] | Should -Be 0
            $carAct = $acts[[string]@($car['programRuleActions'])[0]['id']]
            $carAct['programRuleActionType'] | Should -BeExactly 'ASSIGN'
            $carAct['content'] | Should -BeExactly '#{NeoIPC BSI Pathogen 1 may be carbapenem-resistant}'
            $carAct['data'] | Should -BeExactly 'd2:hasValue(#{NeoIPC BSI Pathogen 1 value})&&(#{NeoIPC BSI Pathogen 1 value}==0||#{NeoIPC BSI Pathogen 1 value}==100)'
            # A single-code category emits a bare term with no `||`.
            $g = $rules['NeoIPC BSI Pathogen 1 - set 3GCR']
            $acts[[string]@($g['programRuleActions'])[0]['id']]['data'] | Should -BeExactly 'd2:hasValue(#{NeoIPC BSI Pathogen 1 value})&&(#{NeoIPC BSI Pathogen 1 value}==0)'
        }
        It 'builds the may-be rule: priority 1, condition #{var}, SETMANDATORYFIELD on the _<CAT> data element' {
            $frag = New-NeoIPCPathogenRule -Path $script:RuleYaml -ExistingPackage $script:RulePkg
            $rules = @{}; foreach ($r in @($frag['programRules'])) { $rules[[string]$r['name']] = $r }
            $acts = @{}; foreach ($a in @($frag['programRuleActions'])) { $acts[[string]$a['id']] = $a }
            $mb = $rules['NeoIPC BSI Pathogen 1 - may be carbapenem-resistant']
            $mb['priority'] | Should -Be 1
            $mb['condition'] | Should -BeExactly '#{NeoIPC BSI Pathogen 1 may be carbapenem-resistant}'
            $act = $acts[[string]@($mb['programRuleActions'])[0]['id']]
            $act['programRuleActionType'] | Should -BeExactly 'SETMANDATORYFIELD'
            $act['dataElement']['id'] | Should -BeExactly (New-NeoIPCMetadataUid -Type 'dataElements' -NaturalKey 'NEOIPC_BSI_PATHOGEN_1_CAR')
        }
        It 'builds the not rule: priority 1, condition !#{var}, HIDEFIELD on the same _<CAT> data element' {
            $frag = New-NeoIPCPathogenRule -Path $script:RuleYaml -ExistingPackage $script:RulePkg
            $rules = @{}; foreach ($r in @($frag['programRules'])) { $rules[[string]$r['name']] = $r }
            $acts = @{}; foreach ($a in @($frag['programRuleActions'])) { $acts[[string]$a['id']] = $a }
            $not = $rules['NeoIPC BSI Pathogen 1 - not carbapenem-resistant']
            $not['priority'] | Should -Be 1
            $not['condition'] | Should -BeExactly '!#{NeoIPC BSI Pathogen 1 may be carbapenem-resistant}'
            $act = $acts[[string]@($not['programRuleActions'])[0]['id']]
            $act['programRuleActionType'] | Should -BeExactly 'HIDEFIELD'
            $act['dataElement']['id'] | Should -BeExactly (New-NeoIPCMetadataUid -Type 'dataElements' -NaturalKey 'NEOIPC_BSI_PATHOGEN_1_CAR')
        }
        It 'resolves each rule programStage via DE->stage membership (stages carry no code)' {
            $frag = New-NeoIPCPathogenRule -Path $script:RuleYaml -ExistingPackage $script:RulePkg
            $rules = @{}; foreach ($r in @($frag['programRules'])) { $rules[[string]$r['name']] = $r }
            $rules['NeoIPC BSI Pathogen 1 - set 3GCR']['programStage']['id'] |
                Should -BeExactly (New-NeoIPCMetadataUid -Type 'programStages' -NaturalKey 'NEOIPC_BSI')
            $rules['NeoIPC NEC Secondary BSI pathogen 1 - set 3GCR']['programStage']['id'] |
                Should -BeExactly (New-NeoIPCMetadataUid -Type 'programStages' -NaturalKey 'NEOIPC_NEC')
        }
        It 'preserves rule UID + action UID from the export by name; uses the plan description; mints otherwise' {
            $pkg = @{
                programs           = $script:RulePkg['programs']
                programStages      = $script:RulePkg['programStages']
                dataElements       = $script:RulePkg['dataElements']
                programRules       = @([ordered]@{ name = 'NeoIPC BSI Pathogen 1 - set 3GCR'; id = 'RULEseed001'; description = 'Seeded description.' })
                programRuleActions = @([ordered]@{ id = 'ACTseed0001'; programRule = [ordered]@{ id = 'RULEseed001' }; programRuleActionType = 'ASSIGN' })
            }
            $frag = New-NeoIPCPathogenRule -Path $script:RuleYaml -ExistingPackage $pkg
            $rules = @{}; foreach ($r in @($frag['programRules'])) { $rules[[string]$r['name']] = $r }
            $seeded = $rules['NeoIPC BSI Pathogen 1 - set 3GCR']
            $seeded['id'] | Should -BeExactly 'RULEseed001'
            # Description is the canonical plan wording — it OVERWRITES the deployed/seeded text (rule descriptions
            # are not load-bearing; the deployed copy carried drift). UID + action UID are still preserved.
            $expectedDesc = [string](@(Get-NeoIPCPathogenRulePlan | Where-Object { [string]$_['Name'] -eq 'NeoIPC BSI Pathogen 1 - set 3GCR' })[0]['Description'])
            $expectedDesc | Should -Not -BeNullOrEmpty
            $seeded['description'] | Should -BeExactly $expectedDesc
            @($seeded['programRuleActions'])[0]['id'] | Should -BeExactly 'ACTseed0001'
            # A rule not in the export mints rule + action deterministically.
            $minted = $rules['NeoIPC BSI Pathogen 1 - not 3GCR']
            $minted['id'] | Should -BeExactly (New-NeoIPCMetadataUid -Type 'programRules' -NaturalKey 'NeoIPC BSI Pathogen 1 - not 3GCR')
            @($minted['programRuleActions'])[0]['id'] | Should -BeExactly (New-NeoIPCMetadataUid -Type 'programRuleActions' -NaturalKey 'NeoIPC BSI Pathogen 1 - not 3GCR|HIDEFIELD')
        }
        It 'mints deterministically across runs' {
            $a = New-NeoIPCPathogenRule -Path $script:RuleYaml -ExistingPackage $script:RulePkg
            $b = New-NeoIPCPathogenRule -Path $script:RuleYaml -ExistingPackage $script:RulePkg
            @($a['programRules'] | ForEach-Object { $_['id'] }) | Should -Be @($b['programRules'] | ForEach-Object { $_['id'] })
            @($a['programRuleActions'] | ForEach-Object { $_['id'] }) | Should -Be @($b['programRuleActions'] | ForEach-Object { $_['id'] })
        }
        It 'fails loud when a program stage is missing from the package' {
            $pkg = @{
                programs           = $script:RulePkg['programs']
                programStages      = @($script:RulePkg['programStages'] | Where-Object { [string]$_['code'] -ne 'NEOIPC_STG_NEC' })
                dataElements       = $script:RulePkg['dataElements']
                programRules       = @()
                programRuleActions = @()
            }
            { New-NeoIPCPathogenRule -Path $script:RuleYaml -ExistingPackage $pkg } | Should -Throw '*NEOIPC_STG_NEC*'
        }
        It 'fails loud when a resistance data element is missing from the package' {
            $pkg = @{
                programs           = $script:RulePkg['programs']
                programStages      = $script:RulePkg['programStages']
                dataElements       = @($script:RulePkg['dataElements'] | Where-Object { [string]$_['code'] -ne 'NEOIPC_BSI_PATHOGEN_1_CAR' })
                programRules       = @()
                programRuleActions = @()
            }
            { New-NeoIPCPathogenRule -Path $script:RuleYaml -ExistingPackage $pkg } | Should -Throw '*NEOIPC_BSI_PATHOGEN_1_CAR*'
        }
        It 'fails loud when the program is absent' {
            $pkg = @{ programs = @(); programStages = $script:RulePkg['programStages']; dataElements = $script:RulePkg['dataElements']; programRules = @(); programRuleActions = @() }
            { New-NeoIPCPathogenRule -Path $script:RuleYaml -ExistingPackage $pkg } | Should -Throw '*NEOIPC_CORE*'
        }
        It 'fails loud when the package program code differs from the requested code only in case' {
            # A program code is case-exact in DHIS2 (typedEquals, BaseIdentifiableObject.java:547-548); resolving
            # the twin would emit every rule against a program the caller never asked for.
            $pkg = @{ programs = @([ordered]@{ code = 'neoipc_core'; id = 'progCore001' }); programStages = $script:RulePkg['programStages']; dataElements = $script:RulePkg['dataElements']; programRules = @(); programRuleActions = @() }
            { New-NeoIPCPathogenRule -Path $script:RuleYaml -ExistingPackage $pkg } | Should -Throw "*Program 'NEOIPC_CORE' not found*"
        }
    }

    Describe 'Substance cluster generation (surveillance-end)' {
        BeforeAll {
            $script:SubDePlan = @(Get-NeoIPCSubstanceDataElementPlan)
            $script:SubPrvPlan = @(Get-NeoIPCSubstanceVariablePlan)
            $script:SubRulePlan = @(Get-NeoIPCSubstanceRulePlan)
            $script:SubCcId = New-NeoIPCMetadataUid -Type 'categoryCombos' -NaturalKey 'default'
            $script:SubDeId = { param($code) New-NeoIPCMetadataUid -Type 'dataElements' -NaturalKey $code }

            # Package with the deployed substance + days DEs (slots 1-9), the total AB-days DE, the option set, the
            # program and the surveillance-end stage. DEs carry a categoryCombo + description so reuse-by-code is exercised.
            $subDes = foreach ($d in $script:SubDePlan) {
                [ordered]@{ code = $d.Code; id = (& $script:SubDeId $d.Code); description = "deployed $($d.Code) desc"; categoryCombo = [ordered]@{ id = $script:SubCcId } }
            }
            $abDays = [ordered]@{ code = 'NEOIPC_SURVEILLANCE_END_AB_DAYS'; id = (& $script:SubDeId 'NEOIPC_SURVEILLANCE_END_AB_DAYS'); categoryCombo = [ordered]@{ id = $script:SubCcId } }
            $script:SubPkg = @{
                programs             = @([ordered]@{ code = 'NEOIPC_CORE'; id = 'progCore001' })
                programStages        = @([ordered]@{ code = 'NEOIPC_STG_SURV_END'; id = 'psSurvEnd01'; programStageDataElements = @([ordered]@{ dataElement = [ordered]@{ id = (& $script:SubDeId 'NEOIPC_SURVEILLANCE_END_AB_DAYS') } }) })
                optionSets           = @([ordered]@{ code = 'NEOIPC_ANTIMICROBIAL_SUBSTANCES'; id = 'osSubstan01' })
                dataElements         = @($subDes) + @($abDays)
                programRuleVariables = @()
                programRules         = @()
                programRuleActions   = @()
            }
        }

        It 'normalizes the slot number for padding-insensitive matching' {
            ConvertTo-NeoIPCSubstanceUnpaddedName -Name 'NeoIPC Surveillance end Antibiotic substance 02 days - current event value' |
                Should -BeExactly 'NeoIPC Surveillance end Antibiotic substance 2 days - current event value'
            ConvertTo-NeoIPCSubstanceUnpaddedName -Name 'NeoIPC Surveillance end Antibiotic substance days - validate' |
                Should -BeExactly 'NeoIPC Surveillance end Antibiotic substance days - validate'
            ConvertTo-NeoIPCSubstanceUnpaddedName -Name 'NeoIPC Surveillance end Antibiotic substance 10 - hide' |
                Should -BeExactly 'NeoIPC Surveillance end Antibiotic substance 10 - hide'
        }

        It 'DE plan: 2 per slot; code/name/shortName padded, formName unpadded' {
            $script:SubDePlan.Count | Should -Be 18
            $sub = @($script:SubDePlan | Where-Object { $_.Code -eq 'NEOIPC_SURVEILLANCE_END_AB_SUBST_01' })[0]
            $sub.Name | Should -BeExactly 'NeoIPC Surveillance end Antibiotic substance 01'
            $sub.ShortName | Should -BeExactly 'NeoIPC Surv. end AB 01'
            $sub.FormName | Should -BeExactly 'Antibiotic substance 1'
            $sub.ValueType | Should -BeExactly 'TEXT'
            $sub.OptionSetCode | Should -BeExactly 'NEOIPC_ANTIMICROBIAL_SUBSTANCES'
            $sub.CommentOptionSetCode | Should -BeExactly 'NEOIPC_ANTIMICROBIAL_SUBSTANCES'
            $days = @($script:SubDePlan | Where-Object { $_.Code -eq 'NEOIPC_SURVEILLANCE_END_AB_SUBST_01_DAYS' })[0]
            $days.ValueType | Should -BeExactly 'INTEGER_POSITIVE'
            $days.ZeroIsSignificant | Should -BeTrue
            $days.FormName | Should -BeExactly 'Antibiotic substance 1 days'
        }

        It 'PRV plan: substance value TEXT/useCode true, days value INTEGER_POSITIVE/useCode false (padded names)' {
            $script:SubPrvPlan.Count | Should -Be 18
            $sv = @($script:SubPrvPlan | Where-Object { $_.Name -eq 'NeoIPC Surveillance end Antibiotic substance 01 - current event value' })[0]
            $sv.SourceType | Should -BeExactly 'DATAELEMENT_CURRENT_EVENT'
            $sv.ValueType | Should -BeExactly 'TEXT'
            $sv.UseCodeForOptionSet | Should -BeTrue
            $sv.DataElementCode | Should -BeExactly 'NEOIPC_SURVEILLANCE_END_AB_SUBST_01'
            $dv = @($script:SubPrvPlan | Where-Object { $_.Name -eq 'NeoIPC Surveillance end Antibiotic substance 01 days - current event value' })[0]
            $dv.UseCodeForOptionSet | Should -BeFalse
            $dv.ValueType | Should -BeExactly 'INTEGER_POSITIVE'
        }

        It 'rule plan: 2*N+2 rules with cascading-reveal / require / validate shapes' {
            $script:SubRulePlan.Count | Should -Be (2 * 9 + 2)
            $hide1 = @($script:SubRulePlan | Where-Object { $_.Name -eq 'NeoIPC Surveillance end Antibiotic substance 01 - hide' })[0]
            $hide1.Condition | Should -BeExactly '#{NeoIPC Surveillance end AB days - current event value} <= 0'
            @($hide1.Actions).Count | Should -Be 2
            @($hide1.Actions | ForEach-Object { $_.Type }) | Should -Be @('HIDEFIELD', 'HIDEFIELD')
            @($hide1.Actions | ForEach-Object { $_.DataElementCode }) | Should -Be @('NEOIPC_SURVEILLANCE_END_AB_SUBST_01', 'NEOIPC_SURVEILLANCE_END_AB_SUBST_01_DAYS')
            $hide2 = @($script:SubRulePlan | Where-Object { $_.Name -eq 'NeoIPC Surveillance end Antibiotic substance 02 - hide' })[0]
            $hide2.Condition | Should -BeExactly '!d2:hasValue(#{NeoIPC Surveillance end Antibiotic substance 01 - current event value})'
            $req = @($script:SubRulePlan | Where-Object { $_.Kind -eq 'substanceRequire' })
            $req.Count | Should -Be 1
            $req[0].Name | Should -BeExactly 'NeoIPC Surveillance end Antibiotic substance 01 - require'
            $req[0].Condition | Should -BeExactly '#{NeoIPC Surveillance end AB days - current event value} >= 1'
            $daysReq = @($script:SubRulePlan | Where-Object { $_.Kind -eq 'daysRequire' })
            $daysReq.Count | Should -Be 9
            $dr1 = @($daysReq | Where-Object { $_.Name -eq 'NeoIPC Surveillance end Antibiotic substance 01 days - require' })[0]
            $dr1.Condition | Should -BeExactly 'd2:hasValue(#{NeoIPC Surveillance end Antibiotic substance 01 - current event value})'
            @($dr1.Actions).Count | Should -Be 1
            @($dr1.Actions)[0].Type | Should -BeExactly 'SETMANDATORYFIELD'
            @($dr1.Actions)[0].DataElementCode | Should -BeExactly 'NEOIPC_SURVEILLANCE_END_AB_SUBST_01_DAYS'
            $val = @($script:SubRulePlan | Where-Object { $_.Kind -eq 'validate' })[0]
            $val.Priority | Should -Be 1
            $val.Condition | Should -BeLike '(#{NeoIPC Surveillance end Antibiotic substance 01 days - current event value} + *#{NeoIPC Surveillance end Antibiotic substance 09 days - current event value}) < #{NeoIPC Surveillance end AB days - current event value}'
            @($val.Actions)[0].Type | Should -BeExactly 'SHOWERROR'
            @($val.Actions)[0].Content | Should -BeExactly 'The sum of all antibiotic substance days must be greater than or equal to antibiotic days'
            # The default-count assertion above wildcards the middle terms; pin the full enumeration at a small count.
            $val3 = @(Get-NeoIPCSubstanceRulePlan -SubstanceCount 3 | Where-Object { $_.Kind -eq 'validate' })[0]
            $val3.Condition | Should -BeExactly ('(#{NeoIPC Surveillance end Antibiotic substance 01 days - current event value}' +
                ' + #{NeoIPC Surveillance end Antibiotic substance 02 days - current event value}' +
                ' + #{NeoIPC Surveillance end Antibiotic substance 03 days - current event value})' +
                ' < #{NeoIPC Surveillance end AB days - current event value}')
        }

        It 'count parameter aligns the three plans and caps at 1..99' {
            (@(Get-NeoIPCSubstanceDataElementPlan -SubstanceCount 4)).Count | Should -Be 8
            (@(Get-NeoIPCSubstanceVariablePlan -SubstanceCount 4)).Count | Should -Be 8
            (@(Get-NeoIPCSubstanceRulePlan -SubstanceCount 4)).Count | Should -Be (2 * 4 + 2)
            { Get-NeoIPCSubstanceDataElementPlan -SubstanceCount 0 } | Should -Throw
            { Get-NeoIPCSubstanceDataElementPlan -SubstanceCount 100 } | Should -Throw
        }

        It 'DE generator: 18 DEs, reusing UID/categoryCombo/description by code, resolving option + comment option set' {
            $frag = New-NeoIPCSubstanceDataElement -ExistingPackage $script:SubPkg
            @($frag['dataElements']).Count | Should -Be 18
            $byCode = @{}; foreach ($de in @($frag['dataElements'])) { $byCode[[string]$de['code']] = $de }
            $sub = $byCode['NEOIPC_SURVEILLANCE_END_AB_SUBST_01']
            $sub['id'] | Should -BeExactly (& $script:SubDeId 'NEOIPC_SURVEILLANCE_END_AB_SUBST_01')
            $sub['name'] | Should -BeExactly 'NeoIPC Surveillance end Antibiotic substance 01'
            $sub['formName'] | Should -BeExactly 'Antibiotic substance 1'
            $sub['description'] | Should -BeExactly 'deployed NEOIPC_SURVEILLANCE_END_AB_SUBST_01 desc'
            $sub['categoryCombo']['id'] | Should -BeExactly $script:SubCcId
            $sub['optionSet']['id'] | Should -BeExactly 'osSubstan01'
            $sub['commentOptionSet']['id'] | Should -BeExactly 'osSubstan01'
            $byCode['NEOIPC_SURVEILLANCE_END_AB_SUBST_01_DAYS'].Contains('optionSet') | Should -BeFalse
        }

        It 'DE generator: grows beyond the deployed slots (mint UID + sibling categoryCombo + templated description)' {
            # Package with only slots 1-3; ask for 5 -> slots 4-5 are minted.
            $smallDes = foreach ($d in (Get-NeoIPCSubstanceDataElementPlan -SubstanceCount 3)) {
                [ordered]@{ code = $d.Code; id = (& $script:SubDeId $d.Code); categoryCombo = [ordered]@{ id = $script:SubCcId } }
            }
            $pkg = @{
                programs     = $script:SubPkg['programs']
                optionSets   = $script:SubPkg['optionSets']
                dataElements = @($smallDes)
            }
            $frag = New-NeoIPCSubstanceDataElement -ExistingPackage $pkg -SubstanceCount 5
            @($frag['dataElements']).Count | Should -Be 10
            $byCode = @{}; foreach ($de in @($frag['dataElements'])) { $byCode[[string]$de['code']] = $de }
            $new = $byCode['NEOIPC_SURVEILLANCE_END_AB_SUBST_04']
            $new['id'] | Should -BeExactly (& $script:SubDeId 'NEOIPC_SURVEILLANCE_END_AB_SUBST_04')
            $new['categoryCombo']['id'] | Should -BeExactly $script:SubCcId
            $new['description'] | Should -BeExactly 'Systemic antibiotic substance number 4 the infant received.'
            $byCode['NEOIPC_SURVEILLANCE_END_AB_SUBST_04_DAYS']['description'] | Should -BeExactly 'The cumulative number of days the infant received antibiotic substance number 4.'
        }

        It 'DE generator: fails loud when the option set is absent' {
            $pkg = @{ programs = $script:SubPkg['programs']; optionSets = @(); dataElements = $script:SubPkg['dataElements'] }
            { New-NeoIPCSubstanceDataElement -ExistingPackage $pkg } | Should -Throw '*NEOIPC_ANTIMICROBIAL_SUBSTANCES*'
        }

        It 'PRV generator: 18 PRVs, preserving UID by slot-normalized name, resolving the base DE' {
            $pkg = $script:SubPkg.Clone()
            $pkg['programRuleVariables'] = @([ordered]@{ name = 'NeoIPC Surveillance end Antibiotic substance 2 - current event value'; id = 'SUBprv00002' })
            $frag = New-NeoIPCSubstanceVariable -ExistingPackage $pkg
            @($frag['programRuleVariables']).Count | Should -Be 18
            $byName = @{}; foreach ($v in @($frag['programRuleVariables'])) { $byName[[string]$v['name']] = $v }
            $v2 = $byName['NeoIPC Surveillance end Antibiotic substance 02 - current event value']
            $v2['id'] | Should -BeExactly 'SUBprv00002'   # preserved across the padding rename
            $v2['useCodeForOptionSet'] | Should -BeTrue
            $v2['dataElement']['id'] | Should -BeExactly (& $script:SubDeId 'NEOIPC_SURVEILLANCE_END_AB_SUBST_02')
            $byName['NeoIPC Surveillance end Antibiotic substance 03 - current event value']['id'] |
                Should -BeExactly (New-NeoIPCMetadataUid -Type 'programRuleVariables' -NaturalKey 'NeoIPC Surveillance end Antibiotic substance 03 - current event value')
        }

        It 'rule generator: hide (2 HIDEFIELD), validate (SHOWERROR), stage by DE membership, padding-insensitive UID preserve' {
            $hideSubId = & $script:SubDeId 'NEOIPC_SURVEILLANCE_END_AB_SUBST_01'
            $hideDaysId = & $script:SubDeId 'NEOIPC_SURVEILLANCE_END_AB_SUBST_01_DAYS'
            $pkg = $script:SubPkg.Clone()
            $pkg['programRules'] = @([ordered]@{ name = 'NeoIPC Surveillance end Antibiotic substance 1 - hide'; id = 'SUBrule0001' })
            $pkg['programRuleActions'] = @(
                [ordered]@{ id = 'SUBact00001'; programRule = [ordered]@{ id = 'SUBrule0001' }; programRuleActionType = 'HIDEFIELD'; dataElement = [ordered]@{ id = $hideSubId } },
                [ordered]@{ id = 'SUBact00002'; programRule = [ordered]@{ id = 'SUBrule0001' }; programRuleActionType = 'HIDEFIELD'; dataElement = [ordered]@{ id = $hideDaysId } })
            $frag = New-NeoIPCSubstanceRule -ExistingPackage $pkg
            @($frag['programRules']).Count | Should -Be (2 * 9 + 2)
            $rules = @{}; foreach ($r in @($frag['programRules'])) { $rules[[string]$r['name']] = $r }
            $acts = @{}; foreach ($a in @($frag['programRuleActions'])) { $acts[[string]$a['id']] = $a }

            $hide = $rules['NeoIPC Surveillance end Antibiotic substance 01 - hide']
            $hide['id'] | Should -BeExactly 'SUBrule0001'                  # preserved across the padding rename
            $hide['programStage']['id'] | Should -BeExactly 'psSurvEnd01'  # resolved via the NEOIPC_STG_SURV_END code
            @($hide['programRuleActions']).Count | Should -Be 2
            $hideActIds = @($hide['programRuleActions'] | ForEach-Object { [string]$_['id'] })
            $hideActIds | Should -Contain 'SUBact00001'                    # action UID preserved by (type + target DE)
            $hideActIds | Should -Contain 'SUBact00002'
            ($acts['SUBact00001']['dataElement']['id']) | Should -BeExactly $hideSubId
            $hide.Contains('priority') | Should -BeFalse                   # null priority -> omitted

            $val = $rules['NeoIPC Surveillance end Antibiotic substance days - validate']
            $val['priority'] | Should -Be 1
            $valAct = $acts[[string]@($val['programRuleActions'])[0]['id']]
            $valAct['programRuleActionType'] | Should -BeExactly 'SHOWERROR'
            $valAct['content'] | Should -BeExactly 'The sum of all antibiotic substance days must be greater than or equal to antibiotic days'
            $valAct['dataElement']['id'] | Should -BeExactly (& $script:SubDeId 'NEOIPC_SURVEILLANCE_END_AB_DAYS')
        }

        It 'rule generator: fails loud when the surveillance-end stage is absent' {
            $pkg = $script:SubPkg.Clone()
            $pkg['programStages'] = @()
            { New-NeoIPCSubstanceRule -ExistingPackage $pkg } | Should -Throw '*surveillance-end*'
        }
        It 'rule generator: emits the per-slot days-require rule (SETMANDATORYFIELD on the _DAYS DE)' {
            $frag = New-NeoIPCSubstanceRule -ExistingPackage $script:SubPkg
            $rules = @{}; foreach ($r in @($frag['programRules'])) { $rules[[string]$r['name']] = $r }
            $acts = @{}; foreach ($a in @($frag['programRuleActions'])) { $acts[[string]$a['id']] = $a }
            $dr = $rules['NeoIPC Surveillance end Antibiotic substance 01 days - require']
            $dr['condition'] | Should -BeExactly 'd2:hasValue(#{NeoIPC Surveillance end Antibiotic substance 01 - current event value})'
            $act = $acts[[string]@($dr['programRuleActions'])[0]['id']]
            $act['programRuleActionType'] | Should -BeExactly 'SETMANDATORYFIELD'
            $act['dataElement']['id'] | Should -BeExactly (& $script:SubDeId 'NEOIPC_SURVEILLANCE_END_AB_SUBST_01_DAYS')
        }
        It 'rule generator: fails loud when the package program code differs from the requested code only in case' {
            # A program code is case-exact in DHIS2 (typedEquals, BaseIdentifiableObject.java:547-548); resolving
            # the twin would emit every rule against a program the caller never asked for.
            $pkg = $script:SubPkg.Clone()
            $pkg['programs'] = @([ordered]@{ code = 'neoipc_core'; id = 'progCore001' })
            { New-NeoIPCSubstanceRule -ExistingPackage $pkg } | Should -Throw "*Program 'NEOIPC_CORE' not found*"
        }
        It 'rule generator: does not reuse a deployed action whose data element UID differs from the target only in case' {
            # The deployed action's dataElement reference names a UID, and DHIS2 objects compare UIDs case-exactly
            # (typedEquals, BaseIdentifiableObject.java:547-548): the twin-targeted action belongs to another data
            # element; taking its UID would silently bind the generated action to a UID that is not it on the
            # instance. The action must be minted from its natural key instead.
            $pkg = $script:SubPkg.Clone()
            $pkg['programRules'] = @([ordered]@{ name = 'NeoIPC Surveillance end Antibiotic substance 01 days - require'; id = 'SubRuleTwn1' })
            $pkg['programRuleActions'] = @([ordered]@{
                id = 'SubActTwn01'; programRule = [ordered]@{ id = 'SubRuleTwn1' }; programRuleActionType = 'SETMANDATORYFIELD'
                dataElement = [ordered]@{ id = (& $script:SubDeId 'NEOIPC_SURVEILLANCE_END_AB_SUBST_01_DAYS').ToLowerInvariant() } })
            $frag = New-NeoIPCSubstanceRule -ExistingPackage $pkg
            $rules = @{}; foreach ($r in @($frag['programRules'])) { $rules[[string]$r['name']] = $r }
            $acts = @{}; foreach ($a in @($frag['programRuleActions'])) { $acts[[string]$a['id']] = $a }
            $dr = $rules['NeoIPC Surveillance end Antibiotic substance 01 days - require']
            @($dr['programRuleActions'])[0]['id'] |
                Should -BeExactly (New-NeoIPCMetadataUid -Type 'programRuleActions' -NaturalKey 'NeoIPC Surveillance end Antibiotic substance 01 days - require|SETMANDATORYFIELD|NEOIPC_SURVEILLANCE_END_AB_SUBST_01_DAYS')
        }
        It 'variable generator: fails loud when the package program code differs from the requested code only in case' {
            # A program code is case-exact in DHIS2 (typedEquals, BaseIdentifiableObject.java:547-548).
            $pkg = @{ programs = @([ordered]@{ code = 'neoipc_core'; id = 'progCore001' }); dataElements = $script:SubPkg['dataElements']; programRuleVariables = @() }
            { New-NeoIPCSubstanceVariable -ExistingPackage $pkg } | Should -Throw "*Program 'NEOIPC_CORE' not found*"
        }
        It 'PRV generator: fail-loud paths (program / base DE absent; invalid id re-mints)' {
            $noProg = @{ programs = @(); dataElements = $script:SubPkg['dataElements']; programRuleVariables = @() }
            { New-NeoIPCSubstanceVariable -ExistingPackage $noProg } | Should -Throw '*NEOIPC_CORE*'
            $noDe = @{
                programs             = $script:SubPkg['programs']
                dataElements         = @($script:SubPkg['dataElements'] | Where-Object { [string]$_['code'] -ne 'NEOIPC_SURVEILLANCE_END_AB_SUBST_01' })
                programRuleVariables = @()
            }
            { New-NeoIPCSubstanceVariable -ExistingPackage $noDe } | Should -Throw '*NEOIPC_SURVEILLANCE_END_AB_SUBST_01*'
            # A deployed PRV with an invalid id, matched across the padding rename, re-mints by the padded name.
            $badId = @{
                programs             = $script:SubPkg['programs']
                dataElements         = $script:SubPkg['dataElements']
                programRuleVariables = @([ordered]@{ name = 'NeoIPC Surveillance end Antibiotic substance 1 - current event value'; id = 'BAD!' })
            }
            $v = @((New-NeoIPCSubstanceVariable -ExistingPackage $badId)['programRuleVariables'] | Where-Object { $_['name'] -eq 'NeoIPC Surveillance end Antibiotic substance 01 - current event value' })[0]
            (Test-NeoIPCMetadataUid -Id $v['id']) | Should -BeTrue
            $v['id'] | Should -BeExactly (New-NeoIPCMetadataUid -Type 'programRuleVariables' -NaturalKey 'NeoIPC Surveillance end Antibiotic substance 01 - current event value')
        }
        It 'DE generator: fails loud when a slot has no categoryCombo and no sibling to copy one from' {
            $noCcDes = foreach ($d in (Get-NeoIPCSubstanceDataElementPlan -SubstanceCount 2)) {
                [ordered]@{ code = $d.Code; id = (& $script:SubDeId $d.Code) }   # deliberately NO categoryCombo
            }
            $pkg = @{ programs = $script:SubPkg['programs']; optionSets = $script:SubPkg['optionSets']; dataElements = @($noCcDes) }
            { New-NeoIPCSubstanceDataElement -ExistingPackage $pkg -SubstanceCount 3 } | Should -Throw '*categoryCombo*'
        }
    }

    Describe 'Common-commensal effective-flag computation (own-or-inherited, false overrides)' {
        BeforeAll {
            Import-Module powershell-yaml -ErrorAction Stop
            # A genus carries CommonCommensal; its species inherits it; a synonym under the species inherits it too.
            # A sibling genus carries nothing (default false). Verifies inheritance down Children + Synonyms and the
            # default-false fallback — the same model as the resistance flag but for the single CommonCommensal flag.
            $yaml = @'
Hierarchies:
- Name: Not listed
  Id: 0
  CommonCommensal: true
- Name: Bacteria
  Children:
  - Name: Staphylococcus
    Id: 100
    CommonCommensal: true
    Children:
    - Name: Staphylococcus epidermidis
      Id: 101
      Synonyms:
      - Name: Old epidermidis name
        Id: 102
  - Name: Escherichia
    Id: 200
    Children:
    - Name: Escherichia coli
      Id: 201
'@
            $script:CcTree = ($yaml | ConvertFrom-Yaml)
        }

        It 'inherits the flag down Children and Synonyms (genus -> species -> synonym)' {
            $flags = @(Get-NeoIPCCommonCommensalFlag -Node $script:CcTree)
            ($flags | Where-Object { $_.Id -eq 100 })['CommonCommensal'] | Should -BeTrue
            ($flags | Where-Object { $_.Id -eq 101 })['CommonCommensal'] | Should -BeTrue
            ($flags | Where-Object { $_.Id -eq 102 })['CommonCommensal'] | Should -BeTrue
        }
        It 'defaults to false where no flag is set on the node or any ancestor' {
            $flags = @(Get-NeoIPCCommonCommensalFlag -Node $script:CcTree)
            ($flags | Where-Object { $_.Id -eq 200 })['CommonCommensal'] | Should -BeFalse
            ($flags | Where-Object { $_.Id -eq 201 })['CommonCommensal'] | Should -BeFalse
        }
        It 'honours an explicit false that overrides an inherited true (and re-inherits below)' {
            $tree = [ordered]@{ Hierarchies = @(
                    [ordered]@{ Name = 'Genus'; Id = 1; CommonCommensal = $true; Children = @(
                            [ordered]@{ Name = 'Exception species'; Id = 2; CommonCommensal = $false; Children = @(
                                    [ordered]@{ Name = 'Sub'; Id = 3 }
                                ) }
                            [ordered]@{ Name = 'Normal species'; Id = 4 }
                        ) }
                ) }
            $flags = @(Get-NeoIPCCommonCommensalFlag -Node $tree)
            ($flags | Where-Object { $_.Id -eq 1 })['CommonCommensal'] | Should -BeTrue
            ($flags | Where-Object { $_.Id -eq 2 })['CommonCommensal'] | Should -BeFalse
            ($flags | Where-Object { $_.Id -eq 3 })['CommonCommensal'] | Should -BeFalse
            ($flags | Where-Object { $_.Id -eq 4 })['CommonCommensal'] | Should -BeTrue
        }
        It 'fails loud on a non-boolean flag value' {
            $tree = [ordered]@{ Hierarchies = @([ordered]@{ Name = 'X'; Id = 9; CommonCommensal = 'maybe' }) }
            { Get-NeoIPCCommonCommensalFlag -Node $tree } | Should -Throw '*non-boolean*'
        }
        It 'fails loud on a non-integer Id' {
            $tree = [ordered]@{ Hierarchies = @([ordered]@{ Name = 'X'; Id = 'not-a-number'; CommonCommensal = $true }) }
            { Get-NeoIPCCommonCommensalFlag -Node $tree } | Should -Throw '*non-integer Id*'
        }

        It 'aggregates the code set ascending, true ids only' {
            @(Get-NeoIPCCommonCommensalCodeSet -Node $script:CcTree) | Should -Be @(0, 100, 101, 102)
        }
        It 'sorts numerically, not lexically' {
            $tree = [ordered]@{ Hierarchies = @(
                    [ordered]@{ Name = 'A'; Id = 100; CommonCommensal = $true }
                    [ordered]@{ Name = 'B'; Id = 9; CommonCommensal = $true }
                    [ordered]@{ Name = 'C'; Id = 21; CommonCommensal = $true }
                ) }
            @(Get-NeoIPCCommonCommensalCodeSet -Node $tree) | Should -Be @(9, 21, 100)
        }
        It 'returns an empty set when nothing is flagged' {
            $tree = [ordered]@{ Hierarchies = @([ordered]@{ Name = 'A'; Id = 1 }, [ordered]@{ Name = 'B'; Id = 2 }) }
            @(Get-NeoIPCCommonCommensalCodeSet -Node $tree).Count | Should -Be 0
        }
    }

    Describe 'Virus classification generation (ontology-driven set-virus rule)' {
        BeforeAll {
            Import-Module powershell-yaml -ErrorAction Stop
            # Ontology with a top-level Viruses node (a genus + a species + a synonym under it = 3 virus Ids: 10, 11, 12)
            # and a non-virus Bacteria branch (200) that must be excluded. Small virus set so the ASSIGN chain stays
            # compact (<= BlockSize) and is exactly assertable.
            $script:VirusYaml = Join-Path ([System.IO.Path]::GetTempPath()) ('neoipc-virus-{0}.yaml' -f ([guid]::NewGuid().ToString('N')))
            Set-TestFileContent -LiteralPath $script:VirusYaml -Encoding utf8 -Value @'
Hierarchies:
- Name: Viruses
  Children:
  - Name: Simplexvirus
    Id: 12
    Children:
    - Name: Herpes simplex virus type 1
      Id: 10
      Synonyms:
      - Name: HSV-1 old name
        Id: 11
- Name: Bacteria
  Children:
  - Name: Escherichia coli
    Id: 200
'@
            $script:VirusTree = (Get-Content -LiteralPath $script:VirusYaml -Raw | ConvertFrom-Yaml)

            # Fixture package: NEOIPC_CORE program, the HAP stage resolved by its NEOIPC_STG_HAP code, every pathogen DE
            # (so the gating targets resolve), and empty rule/action/variable collections.
            $hapAnchor = 'NEOIPC_HAP_PATHOGEN_1_3GCR'
            $hapStage = [ordered]@{
                code                     = 'NEOIPC_STG_HAP'
                id                       = 'hapStage001'
                programStageDataElements = @([ordered]@{ dataElement = [ordered]@{ id = (New-NeoIPCMetadataUid -Type 'dataElements' -NaturalKey $hapAnchor) } })
            }
            $des = foreach ($d in (Get-NeoIPCPathogenDataElementPlan)) {
                [ordered]@{ code = $d.Code; id = (New-NeoIPCMetadataUid -Type 'dataElements' -NaturalKey $d.Code) }
            }
            $script:VirusPkg = @{
                programs             = @([ordered]@{ code = 'NEOIPC_CORE'; id = 'progCore001' })
                programStages        = @($hapStage)
                dataElements         = @($des)
                programRuleVariables = @()
                programRules         = @()
                programRuleActions   = @()
            }
        }
        AfterAll {
            if ($script:VirusYaml -and (Test-Path -LiteralPath $script:VirusYaml)) { Remove-Item -LiteralPath $script:VirusYaml -Force }
        }

        # ---- code-set walker ---------------------------------------------------------------------------------------
        It 'code set: the ascending Ids under the Viruses node (concepts + synonyms), excluding non-viruses' {
            @(Get-NeoIPCVirusCodeSet -Node $script:VirusTree) | Should -Be @(10, 11, 12)
        }
        It 'code set: accepts a subtree root directly and sorts numerically, not lexically' {
            $tree = [ordered]@{ Hierarchies = @(
                    [ordered]@{ Name = 'Viruses'; Children = @(
                            [ordered]@{ Name = 'A'; Id = 100 }, [ordered]@{ Name = 'B'; Id = 9 }, [ordered]@{ Name = 'C'; Id = 21 }
                        ) }
                ) }
            @(Get-NeoIPCVirusCodeSet -Node $tree) | Should -Be @(9, 21, 100)
        }
        It 'code set: fails loud when the ontology carries no Viruses node' {
            $tree = [ordered]@{ Hierarchies = @([ordered]@{ Name = 'Bacteria'; Children = @([ordered]@{ Name = 'E. coli'; Id = 1 }) }) }
            { Get-NeoIPCVirusCodeSet -Node $tree } | Should -Throw '*Viruses*'
        }

        # ---- variable generator ------------------------------------------------------------------------------------
        It 'variable generator: one is-virus BOOLEAN CALCULATED_VALUE per HAP slot; preserves UID by name, mints otherwise' {
            $pkg = $script:VirusPkg.Clone()
            $pkg['programRuleVariables'] = @([ordered]@{ name = 'NeoIPC HAP Pathogen 1 is virus'; id = 'virHapP1AAA' })
            $frag = New-NeoIPCPathogenVirusVariable -ExistingPackage $pkg
            @($frag['programRuleVariables']).Count | Should -Be 3
            $byName = @{}; foreach ($v in @($frag['programRuleVariables'])) { $byName[[string]$v['name']] = $v }
            $p1 = $byName['NeoIPC HAP Pathogen 1 is virus']
            $p1['id'] | Should -BeExactly 'virHapP1AAA'   # preserved
            $p1['programRuleVariableSourceType'] | Should -BeExactly 'CALCULATED_VALUE'
            $p1['valueType'] | Should -BeExactly 'BOOLEAN'
            $p1['program']['id'] | Should -BeExactly 'progCore001'
            $byName['NeoIPC HAP Pathogen 2 is virus']['id'] |
                Should -BeExactly (New-NeoIPCMetadataUid -Type 'programRuleVariables' -NaturalKey 'NeoIPC HAP Pathogen 2 is virus')
        }
        It 'variable generator: fails loud when the program is absent' {
            { New-NeoIPCPathogenVirusVariable -ExistingPackage @{ programs = @(); programRuleVariables = @() } } | Should -Throw '*NEOIPC_CORE*'
        }
        It 'variable generator: fails loud when the package program code differs from the requested code only in case' {
            # A program code is case-exact in DHIS2 (typedEquals, BaseIdentifiableObject.java:547-548).
            { New-NeoIPCPathogenVirusVariable -ExistingPackage @{ programs = @([ordered]@{ id = 'progCore001'; code = 'neoipc_core' }); programRuleVariables = @() } } |
                Should -Throw "*Program 'NEOIPC_CORE' not found*"
        }

        # ---- rule generator ----------------------------------------------------------------------------------------
        It 'rule generator: one HAP rule (condition true, priority 0) with one positive-membership ASSIGN per slot' {
            $frag = New-NeoIPCPathogenVirusRule -Path $script:VirusYaml -ExistingPackage $script:VirusPkg
            @($frag['programRules']).Count | Should -Be 1
            $rule = @($frag['programRules'])[0]
            $rule['name'] | Should -BeExactly 'NeoIPC HAP - set virus'
            $rule['condition'] | Should -BeExactly 'true'
            $rule['priority'] | Should -Be 0
            $rule['programStage']['id'] | Should -BeExactly 'hapStage001'
            $acts = @($frag['programRuleActions'])
            $acts.Count | Should -Be 3
            $a1 = @($acts | Where-Object { $_['content'] -eq '#{NeoIPC HAP Pathogen 1 is virus}' })[0]
            $a1['programRuleActionType'] | Should -BeExactly 'ASSIGN'
            # Positive membership (a virus), balanced compact form for the 3-code set, ascending.
            $a1['data'] | Should -BeExactly 'd2:hasValue(#{NeoIPC HAP Pathogen 1 value})&&((#{NeoIPC HAP Pathogen 1 value}==10||#{NeoIPC HAP Pathogen 1 value}==11)||#{NeoIPC HAP Pathogen 1 value}==12)'
            $a1.Contains('dataElement') | Should -BeFalse
        }
        It 'rule generator: preserves the deployed rule + action UIDs (rule by name, action by assigned variable)' {
            $pkg = $script:VirusPkg.Clone()
            # Seed a description DISTINCT from the generator's fallback ('Sets the virus variables') so the assertion
            # actually proves the deployed description is preserved, not merely that the fallback was re-emitted.
            $pkg['programRules'] = @([ordered]@{ name = 'NeoIPC HAP - set virus'; id = 'virRuleAAAA'; description = 'Deployed virus rule description (preserved verbatim).' })
            $pkg['programRuleActions'] = @([ordered]@{ id = 'virActP2AAA'; programRuleActionType = 'ASSIGN'; content = '#{NeoIPC HAP Pathogen 2 is virus}'; programRule = [ordered]@{ id = 'virRuleAAAA' } })
            $frag = New-NeoIPCPathogenVirusRule -Path $script:VirusYaml -ExistingPackage $pkg
            @($frag['programRules'])[0]['id'] | Should -BeExactly 'virRuleAAAA'
            @($frag['programRules'])[0]['description'] | Should -BeExactly 'Deployed virus rule description (preserved verbatim).'
            (@($frag['programRuleActions'] | Where-Object { $_['content'] -eq '#{NeoIPC HAP Pathogen 2 is virus}' })[0])['id'] | Should -BeExactly 'virActP2AAA'
        }
        It 'rule generator: does not take another rule''s actions — an owning rule UID differing only in case is not the deployed rule' {
            # The action's programRule reference names a UID, and DHIS2 objects compare UIDs case-exactly
            # (typedEquals, BaseIdentifiableObject.java:547-548): those actions belong to another rule, their UIDs
            # must not be reused here — the action is minted from its natural key instead.
            $pkg = $script:VirusPkg.Clone()
            $pkg['programRules'] = @([ordered]@{ name = 'NeoIPC HAP - set virus'; id = 'virRuleAAAA' })
            $pkg['programRuleActions'] = @([ordered]@{ id = 'virActTwn01'; programRuleActionType = 'ASSIGN'; content = '#{NeoIPC HAP Pathogen 2 is virus}'; programRule = [ordered]@{ id = 'virRuleAAAA'.ToUpperInvariant() } })
            $frag = New-NeoIPCPathogenVirusRule -Path $script:VirusYaml -ExistingPackage $pkg
            $a2 = @($frag['programRuleActions'] | Where-Object { $_['content'] -eq '#{NeoIPC HAP Pathogen 2 is virus}' })[0]
            $a2['id'] | Should -Not -BeExactly 'virActTwn01'
            $a2['id'] | Should -BeExactly (New-NeoIPCMetadataUid -Type 'programRuleActions' -NaturalKey 'NeoIPC HAP - set virus|ASSIGN|#{NeoIPC HAP Pathogen 2 is virus}')
        }
        It 'rule generator: PathogenCount drives slot expansion (1 -> a single ASSIGN)' {
            @((New-NeoIPCPathogenVirusRule -Path $script:VirusYaml -ExistingPackage $script:VirusPkg -PathogenCount 1)['programRuleActions']).Count | Should -Be 1
        }
        It 'rule generator: fails loud when the package program code differs from the requested code only in case' {
            # A program code is case-exact in DHIS2 (typedEquals, BaseIdentifiableObject.java:547-548); resolving
            # the twin would emit the rule against a program the caller never asked for.
            $pkg = @{ programs = @([ordered]@{ code = 'neoipc_core'; id = 'progCore001' }); programStages = $script:VirusPkg['programStages']; programRuleVariables = $script:VirusPkg['programRuleVariables']; programRules = @(); programRuleActions = @() }
            { New-NeoIPCPathogenVirusRule -Path $script:VirusYaml -ExistingPackage $pkg } | Should -Throw "*Program 'NEOIPC_CORE' not found*"
        }
        It 'rule generator: fails loud when the HAP stage anchor is unresolvable' {
            $noStage = $script:VirusPkg.Clone(); $noStage['programStages'] = @()
            { New-NeoIPCPathogenVirusRule -Path $script:VirusYaml -ExistingPackage $noStage } | Should -Throw '*HAP program stage*'
        }
        It 'rule generator: fails loud on an empty virus set' {
            $emptyYaml = Join-Path ([System.IO.Path]::GetTempPath()) ('neoipc-virus-empty-{0}.yaml' -f ([guid]::NewGuid().ToString('N')))
            Set-TestFileContent -LiteralPath $emptyYaml -Encoding utf8 -Value "Hierarchies:`n- Name: Viruses`n"
            try { { New-NeoIPCPathogenVirusRule -Path $emptyYaml -ExistingPackage $script:VirusPkg } | Should -Throw '*virus code set is empty*' }
            finally { Remove-Item -LiteralPath $emptyYaml -Force }
        }
    }

    Describe 'Get-NeoIPCGeneratedCode (generated-code vocabulary)' {
        # The single derivation the generators (minting `code`) and the translation-key index (the msgctxt of a rule's
        # actions) both call, so the two agree by construction. Maps a DE-code-scheme semantic key to the finalized
        # rule/variable-code vocabulary. Guards each transform, every generated family, and the identity case.
        It 'applies the finalized vocabulary to each generated family' {
            InModuleScope NeoIPC-Tools {
                Get-NeoIPCGeneratedCode -SemanticKey 'NEOIPC_BSI_PATHOGEN_1_VALUE'                      | Should -BeExactly 'NEOIPC_BSI_AGENT_1_VAL'
                Get-NeoIPCGeneratedCode -SemanticKey 'NEOIPC_SURVEILLANCE_END_AB_SUBST_01_DAYS_VALUE'   | Should -BeExactly 'NEOIPC_SURV_END_AB_SUBST_01_DAYS_VAL'
                Get-NeoIPCGeneratedCode -SemanticKey 'NEOIPC_BSI_PATHOGEN_1_SET_3GCR'                   | Should -BeExactly 'NEOIPC_BSI_AGENT_1_SET_3GCR'
                Get-NeoIPCGeneratedCode -SemanticKey 'NEOIPC_HAP_SEC_BSI_PATHOGEN_2_MAYBE_CAR'          | Should -BeExactly 'NEOIPC_HAP_SEC_BSI_AGENT_2_MAYBE_CAR'
                Get-NeoIPCGeneratedCode -SemanticKey 'NEOIPC_BSI_PATHOGEN_1_IS_RECOGNIZED'              | Should -BeExactly 'NEOIPC_BSI_AGENT_1_IS_NCC'
                Get-NeoIPCGeneratedCode -SemanticKey 'NEOIPC_BSI_PATHOGEN_1_SET_RECOGNIZED'             | Should -BeExactly 'NEOIPC_BSI_AGENT_1_SET_NCC'
                Get-NeoIPCGeneratedCode -SemanticKey 'NEOIPC_BSI_PATHOGEN_1_WHEN_SET'                   | Should -BeExactly 'NEOIPC_BSI_AGENT_1_IF_SET'
                Get-NeoIPCGeneratedCode -SemanticKey 'NEOIPC_BSI_PATHOGEN_1_WHEN_EMPTY'                 | Should -BeExactly 'NEOIPC_BSI_AGENT_1_IF_EMPTY'
                Get-NeoIPCGeneratedCode -SemanticKey 'NEOIPC_BSI_PATHOGEN_1_WHEN_EMPTY_OR_LISTED'       | Should -BeExactly 'NEOIPC_BSI_AGENT_1_IF_EMPTY_LISTED'
                Get-NeoIPCGeneratedCode -SemanticKey 'NEOIPC_BSI_PATHOGEN_1_WHEN_NOT_LISTED'            | Should -BeExactly 'NEOIPC_BSI_AGENT_1_IF_NOT_LISTED'
                Get-NeoIPCGeneratedCode -SemanticKey 'NEOIPC_HAP_PATHOGEN_1_IS_VIRUS'                   | Should -BeExactly 'NEOIPC_HAP_AGENT_1_IS_VIRUS'
                Get-NeoIPCGeneratedCode -SemanticKey 'NEOIPC_SURVEILLANCE_END_AB_SUBST_07_HIDE'         | Should -BeExactly 'NEOIPC_SURV_END_AB_SUBST_07_HIDE'
                Get-NeoIPCGeneratedCode -SemanticKey 'NEOIPC_SURVEILLANCE_END_AB_SUBST_07_DAYS_REQUIRE' | Should -BeExactly 'NEOIPC_SURV_END_AB_SUBST_07_DAYS_REQUIRE'
                Get-NeoIPCGeneratedCode -SemanticKey 'NEOIPC_SURVEILLANCE_END_AB_SUBST_DAYS_VALIDATE'   | Should -BeExactly 'NEOIPC_SURV_END_AB_SUBST_DAYS_VR'
            }
        }
        It 'leaves a key carrying no vocabulary token unchanged (the single virus rule code)' {
            InModuleScope NeoIPC-Tools {
                Get-NeoIPCGeneratedCode -SemanticKey 'NEOIPC_HAP_SET_VIRUS' | Should -BeExactly 'NEOIPC_HAP_SET_VIRUS'
            }
        }
    }

    Describe 'Get-NeoIPCGeneratedObjectCode (whole generated code surface)' {
        # Derives every generated variable/rule code from its plan at the MAX slot counts (9 pathogen, 99 substance) —
        # the full surface the generators will mint and the translation index will key. Guards the two DHIS2 hard
        # constraints across all of it: code shape + the 50-char cap (E4001), and per-type uniqueness. This is the
        # load-bearing check that the vocabulary + slot growth never overflow or collide.
        BeforeAll {
            $script:GenVarCodes = InModuleScope NeoIPC-Tools {
                $P = 9; $S = 99
                @(@(Get-NeoIPCPathogenVariablePlan -PathogenCount $P            | ForEach-Object { Get-NeoIPCGeneratedObjectCode -PlanItem $_ -Family 'pathogenVar' }) +
                  @(Get-NeoIPCPathogenFieldGatingVariablePlan -PathogenCount $P | ForEach-Object { Get-NeoIPCGeneratedObjectCode -PlanItem $_ -Family 'fieldGatingVar' }) +
                  @(Get-NeoIPCSubstanceVariablePlan -SubstanceCount $S          | ForEach-Object { Get-NeoIPCGeneratedObjectCode -PlanItem $_ -Family 'substanceVar' }) +
                  @(Get-NeoIPCPathogenVirusVariablePlan -PathogenCount $P       | ForEach-Object { Get-NeoIPCGeneratedObjectCode -PlanItem $_ -Family 'virusVar' }))
            }
            $script:GenRuleCodes = InModuleScope NeoIPC-Tools {
                $P = 9; $S = 99
                @(@(Get-NeoIPCPathogenRulePlan -PathogenCount $P            | ForEach-Object { Get-NeoIPCGeneratedObjectCode -PlanItem $_ -Family 'pathogenRule' }) +
                  @(Get-NeoIPCPathogenFieldGatingRulePlan -PathogenCount $P | ForEach-Object { Get-NeoIPCGeneratedObjectCode -PlanItem $_ -Family 'fieldGatingRule' }) +
                  @(Get-NeoIPCSubstanceRulePlan -SubstanceCount $S          | ForEach-Object { Get-NeoIPCGeneratedObjectCode -PlanItem $_ -Family 'substanceRule' }) +
                  @(Get-NeoIPCPathogenVirusRulePlan -PathogenCount $P       | ForEach-Object { Get-NeoIPCGeneratedObjectCode -PlanItem $_ -Family 'virusRule' }))
            }
        }
        It 'every generated code is upper-snake (^[A-Z][A-Z0-9_]*$) and <= 50 characters' {
            @($script:GenVarCodes + $script:GenRuleCodes | Where-Object { $_ -notmatch '^[A-Z][A-Z0-9_]*$' -or $_.Length -gt 50 }) | Should -BeNullOrEmpty
        }
        It 'generated variable codes are unique, and rule codes are unique (per-type constraint)' {
            @($script:GenVarCodes | Group-Object | Where-Object Count -gt 1).Count | Should -Be 0
            @($script:GenRuleCodes | Group-Object | Where-Object Count -gt 1).Count | Should -Be 0
        }
    }

    Describe 'Pathogen slot-suffix matrix' {
        It 'gives a BSI primary slot the full suffix set (base + NAME + 5 resistance + SOURCE + MULTIPLE), in order' {
            @(Get-NeoIPCPathogenSlotSuffix -Stage 'BSI' -IsPrimary $true) |
                Should -Be @('', 'NAME', '3GCR', 'CAR', 'COR', 'MRSA', 'VRE', 'SOURCE', 'MULTIPLE')
        }
        It 'gives HAP primary a SOURCE but no MULTIPLE' {
            @(Get-NeoIPCPathogenSlotSuffix -Stage 'HAP' -IsPrimary $true) |
                Should -Be @('', 'NAME', '3GCR', 'CAR', 'COR', 'MRSA', 'VRE', 'SOURCE')
        }
        It 'gives SSI primary neither SOURCE nor MULTIPLE' {
            @(Get-NeoIPCPathogenSlotSuffix -Stage 'SSI' -IsPrimary $true) |
                Should -Be @('', 'NAME', '3GCR', 'CAR', 'COR', 'MRSA', 'VRE')
        }
        It 'gives a secondary slot the core suffixes only, on every stage that carries them' {
            foreach ($s in 'HAP', 'NEC', 'SSI') {
                @(Get-NeoIPCPathogenSlotSuffix -Stage $s -IsPrimary $false) |
                    Should -Be @('', 'NAME', '3GCR', 'CAR', 'COR', 'MRSA', 'VRE')
            }
        }
    }

    Describe 'Pathogen field-gating generation' {
        BeforeAll {
            Import-Module powershell-yaml -ErrorAction Stop
            $script:FgVarPlan = @(Get-NeoIPCPathogenFieldGatingVariablePlan)
            $script:FgRulePlan = @(Get-NeoIPCPathogenFieldGatingRulePlan)

            # Tiny ontology: Id 0 and the Staphylococcus genus (100) are common commensals; S. aureus (101) overrides
            # to false. So the effective CC code set is {0,100} — small enough to pin the negated ASSIGN exactly.
            $script:FgYaml = Join-Path ([System.IO.Path]::GetTempPath()) ('neoipc-fg-{0}.yaml' -f ([guid]::NewGuid().ToString('N')))
            Set-TestFileContent -LiteralPath $script:FgYaml -Encoding utf8 -Value @'
Hierarchies:
- Name: Not listed
  Id: 0
  CommonCommensal: true
- Name: Bacteria
  Children:
  - Name: Staphylococcus
    Id: 100
    CommonCommensal: true
    Children:
    - Name: Staphylococcus aureus
      Id: 101
      CommonCommensal: false
  - Name: Escherichia coli
    Id: 200
'@
            # The four pathogen stages (BSI/HAP/SSI/NEC), each resolved by its NEOIPC_STG_ code, plus every pathogen DE
            # (so every gating target resolves), the program, and empty rule/action collections. Built from the DE plan
            # so it stays in lockstep. The stages also carry their DE→stage links for realism (no longer used to resolve
            # the stage).
            $repDe = @{ BSI = 'NEOIPC_BSI_PATHOGEN_1_3GCR'; HAP = 'NEOIPC_HAP_PATHOGEN_1_3GCR'; SSI = 'NEOIPC_SSI_PATHOGEN_1_3GCR'; NEC = 'NEOIPC_NEC_SEC_BSI_PATHOGEN_1_3GCR' }
            $stages = foreach ($s in 'BSI', 'HAP', 'SSI', 'NEC') {
                [ordered]@{
                    code                     = "NEOIPC_STG_$s"
                    id                       = (New-NeoIPCMetadataUid -Type 'programStages' -NaturalKey "NEOIPC_$s")
                    programStageDataElements = @([ordered]@{ dataElement = [ordered]@{ id = (New-NeoIPCMetadataUid -Type 'dataElements' -NaturalKey $repDe[$s]) } })
                }
            }
            $des = foreach ($d in (Get-NeoIPCPathogenDataElementPlan)) {
                [ordered]@{ code = $d.Code; id = (New-NeoIPCMetadataUid -Type 'dataElements' -NaturalKey $d.Code) }
            }
            $script:FgPkg = @{
                programs           = @([ordered]@{ code = 'NEOIPC_CORE'; id = 'progCore001' })
                programStages      = @($stages)
                dataElements       = @($des)
                programRules       = @()
                programRuleActions = @()
            }
        }
        AfterAll {
            if ($script:FgYaml -and (Test-Path -LiteralPath $script:FgYaml)) { Remove-Item -LiteralPath $script:FgYaml -Force }
        }

        # ---- variable plan -------------------------------------------------------------------------------------------
        It 'variable plan: one is-recognized-pathogen boolean per BSI primary slot, BSI only' {
            $script:FgVarPlan.Count | Should -Be 3
            @($script:FgVarPlan | Where-Object { $_.Stage -ne 'BSI' }).Count | Should -Be 0
            $v = @($script:FgVarPlan | Where-Object { $_.Index -eq 1 })[0]
            $v.Name | Should -BeExactly 'NeoIPC BSI Pathogen 1 is recognized pathogen'
            $v.SourceType | Should -BeExactly 'CALCULATED_VALUE'
            $v.ValueType | Should -BeExactly 'BOOLEAN'
            $v.DataElementCode | Should -BeNullOrEmpty
        }
        It 'variable plan: PathogenCount drives slot expansion (1 -> 1, 9 -> 9, named up to the max slot)' {
            @(Get-NeoIPCPathogenFieldGatingVariablePlan -PathogenCount 1).Count | Should -Be 1
            $nine = @(Get-NeoIPCPathogenFieldGatingVariablePlan -PathogenCount 9)
            $nine.Count | Should -Be 9
            @($nine | Where-Object { $_.Name -eq 'NeoIPC BSI Pathogen 9 is recognized pathogen' }).Count | Should -Be 1
        }

        # ---- rule plan -----------------------------------------------------------------------------------------------
        It 'rule plan: 56 rules at count 3, broken down by kind' {
            # recognizedPathogen 3 (BSI primary) + whenSet 3 (BSI primary) + whenEmpty 14 + whenEmptyOrListed 18 +
            # whenNotListed 18. whenEmpty = 14: BSI/HAP primary all 3 slots (own SOURCE/MULTIPLE always hide) = 6;
            # SSI primary + the 3 secondary stages emit it only where a downstream slot exists (slots 1-2) = 4*2 = 8.
            $script:FgRulePlan.Count | Should -Be 56
            (@($script:FgRulePlan | Where-Object { $_.Kind -eq 'recognizedPathogen' }).Count) | Should -Be 3
            (@($script:FgRulePlan | Where-Object { $_.Kind -eq 'whenSet' }).Count) | Should -Be 3
            (@($script:FgRulePlan | Where-Object { $_.Kind -eq 'whenEmpty' }).Count) | Should -Be 14
            (@($script:FgRulePlan | Where-Object { $_.Kind -eq 'whenEmptyOrListed' }).Count) | Should -Be 18
            (@($script:FgRulePlan | Where-Object { $_.Kind -eq 'whenNotListed' }).Count) | Should -Be 18
        }
        It 'rule plan: recognizedPathogen and whenSet exist only on BSI primary slots' {
            foreach ($k in 'recognizedPathogen', 'whenSet') {
                @($script:FgRulePlan | Where-Object { $_.Kind -eq $k -and -not ($_.Stage -eq 'BSI' -and $_.SlotKind -eq 'primary') }).Count |
                    Should -Be 0
            }
        }
        It 'rule plan: whenEmpty is omitted only when a slot has no own-extra and no downstream slot' {
            # SSI primary slot 3 (no SOURCE/MULTIPLE, no downstream) -> no whenEmpty; slot 1 (downstream 2,3) -> has one.
            @($script:FgRulePlan | Where-Object { $_.Kind -eq 'whenEmpty' -and $_.Stage -eq 'SSI' -and $_.SlotKind -eq 'primary' -and $_.Index -eq 3 }).Count | Should -Be 0
            @($script:FgRulePlan | Where-Object { $_.Kind -eq 'whenEmpty' -and $_.Stage -eq 'SSI' -and $_.SlotKind -eq 'primary' -and $_.Index -eq 1 }).Count | Should -Be 1
            # The last secondary slot likewise drops whenEmpty; BSI primary keeps it on every slot (own SOURCE/MULTIPLE).
            @($script:FgRulePlan | Where-Object { $_.Kind -eq 'whenEmpty' -and $_.SlotKind -eq 'secondary' -and $_.Index -eq 3 }).Count | Should -Be 0
            @($script:FgRulePlan | Where-Object { $_.Kind -eq 'whenEmpty' -and $_.Stage -eq 'BSI' -and $_.Index -eq 3 }).Count | Should -Be 1
        }
        It 'rule plan: recognizedPathogen is priority 0, every other kind priority 1' {
            (@($script:FgRulePlan | Where-Object { $_.Kind -eq 'recognizedPathogen' -and $_.Priority -ne 0 }).Count) | Should -Be 0
            (@($script:FgRulePlan | Where-Object { $_.Kind -ne 'recognizedPathogen' -and $_.Priority -ne 1 }).Count) | Should -Be 0
        }
        It 'rule plan: whenNotListed is the exact De Morgan complement of whenEmptyOrListed (mandatory iff shown)' {
            # !(hasValue && ==0) == (!hasValue || !=0): the name field is required exactly when it is not hidden.
            foreach ($nl in @($script:FgRulePlan | Where-Object { $_.Kind -eq 'whenNotListed' })) {
                $v = $nl.ValueVariable
                $eol = @($script:FgRulePlan | Where-Object { $_.Kind -eq 'whenEmptyOrListed' -and $_.Stage -eq $nl.Stage -and $_.SlotKind -eq $nl.SlotKind -and $_.Index -eq $nl.Index })[0]
                $nl.Condition | Should -BeExactly "d2:hasValue(#{$v}) && #{$v} == 0"
                $eol.Condition | Should -BeExactly "!d2:hasValue(#{$v}) || #{$v} != 0"
            }
        }
        It 'rule plan: uses the secondary-BSI name template for secondary slots' {
            (@($script:FgRulePlan | Where-Object { $_.Kind -eq 'whenNotListed' -and $_.Stage -eq 'NEC' -and $_.Index -eq 1 })[0].Name) |
                Should -BeExactly 'NeoIPC NEC Secondary BSI pathogen 1 - when not listed'
        }

        # ---- variable generator --------------------------------------------------------------------------------------
        It 'variable generator: 3 PRVs, resolving the program and preserving the UID by name; mints otherwise' {
            $pkg = $script:FgPkg.Clone()
            $pkg['programRuleVariables'] = @([ordered]@{ name = 'NeoIPC BSI Pathogen 1 is recognized pathogen'; id = 'fgRecP1AAAA' })
            $frag = New-NeoIPCPathogenFieldGatingVariable -ExistingPackage $pkg
            @($frag['programRuleVariables']).Count | Should -Be 3
            $byName = @{}; foreach ($v in @($frag['programRuleVariables'])) { $byName[[string]$v['name']] = $v }
            $p1 = $byName['NeoIPC BSI Pathogen 1 is recognized pathogen']
            $p1['id'] | Should -BeExactly 'fgRecP1AAAA'   # preserved
            $p1['programRuleVariableSourceType'] | Should -BeExactly 'CALCULATED_VALUE'
            $p1['valueType'] | Should -BeExactly 'BOOLEAN'
            $p1['program']['id'] | Should -BeExactly 'progCore001'
            $p1.Contains('dataElement') | Should -BeFalse
            $byName['NeoIPC BSI Pathogen 2 is recognized pathogen']['id'] |
                Should -BeExactly (New-NeoIPCMetadataUid -Type 'programRuleVariables' -NaturalKey 'NeoIPC BSI Pathogen 2 is recognized pathogen')
        }
        It 'variable generator: fails loud when the package program code differs from the requested code only in case' {
            # A program code is case-exact in DHIS2 (typedEquals, BaseIdentifiableObject.java:547-548).
            { New-NeoIPCPathogenFieldGatingVariable -ExistingPackage @{ programs = @([ordered]@{ id = 'progCore001'; code = 'neoipc_core' }); programRuleVariables = @() } } |
                Should -Throw "*Program 'NEOIPC_CORE' not found*"
        }
        It 'variable generator: fail-loud paths (program absent; invalid id re-mints; duplicate name; UID collision)' {
            { New-NeoIPCPathogenFieldGatingVariable -ExistingPackage @{ programs = @(); programRuleVariables = @() } } | Should -Throw '*NEOIPC_CORE*'
            $badId = $script:FgPkg.Clone()
            $badId['programRuleVariables'] = @([ordered]@{ name = 'NeoIPC BSI Pathogen 1 is recognized pathogen'; id = 'BAD!' })
            $v = @((New-NeoIPCPathogenFieldGatingVariable -ExistingPackage $badId)['programRuleVariables'] | Where-Object { $_['name'] -eq 'NeoIPC BSI Pathogen 1 is recognized pathogen' })[0]
            (Test-NeoIPCMetadataUid -Id $v['id']) | Should -BeTrue
            $dupName = $script:FgPkg.Clone()
            $dupName['programRuleVariables'] = @(
                [ordered]@{ name = 'NeoIPC BSI Pathogen 1 is recognized pathogen'; id = 'fgDupAAAA01' },
                [ordered]@{ name = 'NeoIPC BSI Pathogen 1 is recognized pathogen'; id = 'fgDupAAAA02' })
            { New-NeoIPCPathogenFieldGatingVariable -ExistingPackage $dupName } | Should -Throw '*Duplicate program-rule-variable name*'
        }

        # ---- rule generator ------------------------------------------------------------------------------------------
        It 'rule generator: 56 rules and 177 actions' {
            $frag = New-NeoIPCPathogenFieldGatingRule -Path $script:FgYaml -ExistingPackage $script:FgPkg
            @($frag['programRules']).Count | Should -Be 56
            # 3 ASSIGN + 3 whenSet + 18 whenEmptyOrListed + 18 whenNotListed + 135 whenEmpty HIDEFIELDs.
            @($frag['programRuleActions']).Count | Should -Be 177
        }
        It 'rule generator: forwards PathogenCount (1 -> the single-slot subset)' {
            $frag = New-NeoIPCPathogenFieldGatingRule -Path $script:FgYaml -ExistingPackage $script:FgPkg -PathogenCount 1
            # Per slot-1-only group: BSI {recognized, whenSet, whenEmpty, EOL, NL}=5; HAP primary {whenEmpty,EOL,NL}=3;
            # SSI primary {EOL,NL}=2 (no own-extra, no downstream); 3 secondary stages {EOL,NL}=2 each = 6. Total 16.
            @($frag['programRules']).Count | Should -Be 16
        }
        It 'rule generator: recognizedPathogen ASSIGN content = the is-recognized var, data = hasValue && negated CC set (ascending)' {
            $frag = New-NeoIPCPathogenFieldGatingRule -Path $script:FgYaml -ExistingPackage $script:FgPkg
            $rules = @{}; foreach ($r in @($frag['programRules'])) { $rules[[string]$r['name']] = $r }
            $acts = @{}; foreach ($a in @($frag['programRuleActions'])) { $acts[[string]$a['id']] = $a }
            $rp = $rules['NeoIPC BSI Pathogen 1 - set recognized pathogen']
            $rp['condition'] | Should -BeExactly 'true'
            $rp['priority'] | Should -Be 0
            $act = $acts[[string]@($rp['programRuleActions'])[0]['id']]
            $act['programRuleActionType'] | Should -BeExactly 'ASSIGN'
            $act['content'] | Should -BeExactly '#{NeoIPC BSI Pathogen 1 is recognized pathogen}'
            $act['data'] | Should -BeExactly 'd2:hasValue(#{NeoIPC BSI Pathogen 1 value}) && !(#{NeoIPC BSI Pathogen 1 value}==0||#{NeoIPC BSI Pathogen 1 value}==100)'
            $act.Contains('dataElement') | Should -BeFalse
        }
        It 'rule generator: whenSet makes _SOURCE mandatory; condition is d2:hasValue on the slot value' {
            $frag = New-NeoIPCPathogenFieldGatingRule -Path $script:FgYaml -ExistingPackage $script:FgPkg
            $rules = @{}; foreach ($r in @($frag['programRules'])) { $rules[[string]$r['name']] = $r }
            $acts = @{}; foreach ($a in @($frag['programRuleActions'])) { $acts[[string]$a['id']] = $a }
            $ws = $rules['NeoIPC BSI Pathogen 1 - when set']
            $ws['condition'] | Should -BeExactly 'd2:hasValue(#{NeoIPC BSI Pathogen 1 value})'
            $ws['priority'] | Should -Be 1
            $act = $acts[[string]@($ws['programRuleActions'])[0]['id']]
            $act['programRuleActionType'] | Should -BeExactly 'SETMANDATORYFIELD'
            $act['dataElement']['id'] | Should -BeExactly (New-NeoIPCMetadataUid -Type 'dataElements' -NaturalKey 'NEOIPC_BSI_PATHOGEN_1_SOURCE')
        }
        It 'rule generator: whenEmpty hides own SOURCE/MULTIPLE + every downstream slot field (progressive reveal)' {
            $frag = New-NeoIPCPathogenFieldGatingRule -Path $script:FgYaml -ExistingPackage $script:FgPkg
            $rules = @{}; foreach ($r in @($frag['programRules'])) { $rules[[string]$r['name']] = $r }
            $acts = @{}; foreach ($a in @($frag['programRuleActions'])) { $acts[[string]$a['id']] = $a }
            $we = $rules['NeoIPC BSI Pathogen 1 - when empty']
            $we['condition'] | Should -BeExactly '!d2:hasValue(#{NeoIPC BSI Pathogen 1 value})'
            $hidden = @($we['programRuleActions'] | ForEach-Object { $acts[[string]$_['id']] })
            ($hidden | ForEach-Object { $_['programRuleActionType'] } | Select-Object -Unique) | Should -Be 'HIDEFIELD'
            # Own SOURCE + MULTIPLE, then slots 2 and 3 x 7 core fields = 2 + 14 = 16.
            $hidden.Count | Should -Be 16
            $targetIds = @($hidden | ForEach-Object { $_['dataElement']['id'] })
            foreach ($c in 'NEOIPC_BSI_PATHOGEN_1_SOURCE', 'NEOIPC_BSI_PATHOGEN_1_MULTIPLE', 'NEOIPC_BSI_PATHOGEN_2', 'NEOIPC_BSI_PATHOGEN_3_VRE') {
                $targetIds | Should -Contain (New-NeoIPCMetadataUid -Type 'dataElements' -NaturalKey $c)
            }
            # A downstream slot's own SOURCE/MULTIPLE are hidden by THAT slot's own whenEmpty, never repeated here.
            $targetIds | Should -Not -Contain (New-NeoIPCMetadataUid -Type 'dataElements' -NaturalKey 'NEOIPC_BSI_PATHOGEN_2_SOURCE')
        }
        It 'rule generator: whenEmptyOrListed hides _NAME; whenNotListed requires _NAME (complementary conditions)' {
            $frag = New-NeoIPCPathogenFieldGatingRule -Path $script:FgYaml -ExistingPackage $script:FgPkg
            $rules = @{}; foreach ($r in @($frag['programRules'])) { $rules[[string]$r['name']] = $r }
            $acts = @{}; foreach ($a in @($frag['programRuleActions'])) { $acts[[string]$a['id']] = $a }
            $nameId = New-NeoIPCMetadataUid -Type 'dataElements' -NaturalKey 'NEOIPC_BSI_PATHOGEN_1_NAME'
            $eol = $rules['NeoIPC BSI Pathogen 1 - when empty or listed']
            $eol['condition'] | Should -BeExactly '!d2:hasValue(#{NeoIPC BSI Pathogen 1 value}) || #{NeoIPC BSI Pathogen 1 value} != 0'
            $eolAct = $acts[[string]@($eol['programRuleActions'])[0]['id']]
            $eolAct['programRuleActionType'] | Should -BeExactly 'HIDEFIELD'
            $eolAct['dataElement']['id'] | Should -BeExactly $nameId
            $nl = $rules['NeoIPC BSI Pathogen 1 - when not listed']
            $nl['condition'] | Should -BeExactly 'd2:hasValue(#{NeoIPC BSI Pathogen 1 value}) && #{NeoIPC BSI Pathogen 1 value} == 0'
            $nlAct = $acts[[string]@($nl['programRuleActions'])[0]['id']]
            $nlAct['programRuleActionType'] | Should -BeExactly 'SETMANDATORYFIELD'
            $nlAct['dataElement']['id'] | Should -BeExactly $nameId
        }
        It 'rule generator: resolves each rule programStage via DE->stage membership (stages carry no code)' {
            $frag = New-NeoIPCPathogenFieldGatingRule -Path $script:FgYaml -ExistingPackage $script:FgPkg
            $rules = @{}; foreach ($r in @($frag['programRules'])) { $rules[[string]$r['name']] = $r }
            $rules['NeoIPC BSI Pathogen 1 - when not listed']['programStage']['id'] |
                Should -BeExactly (New-NeoIPCMetadataUid -Type 'programStages' -NaturalKey 'NEOIPC_BSI')
            $rules['NeoIPC NEC Secondary BSI pathogen 1 - when not listed']['programStage']['id'] |
                Should -BeExactly (New-NeoIPCMetadataUid -Type 'programStages' -NaturalKey 'NEOIPC_NEC')
        }
        It 'rule generator: preserves rule UID + action UID from the export by name; uses the plan description; mints otherwise' {
            $pkg = $script:FgPkg.Clone()
            $pkg['programRules'] = @([ordered]@{ name = 'NeoIPC BSI Pathogen 1 - when set'; id = 'RULEseed001'; description = 'Seeded description.' })
            $pkg['programRuleActions'] = @([ordered]@{ id = 'ACTseed0001'; programRule = [ordered]@{ id = 'RULEseed001' }; programRuleActionType = 'SETMANDATORYFIELD'; dataElement = [ordered]@{ id = (New-NeoIPCMetadataUid -Type 'dataElements' -NaturalKey 'NEOIPC_BSI_PATHOGEN_1_SOURCE') } })
            $frag = New-NeoIPCPathogenFieldGatingRule -Path $script:FgYaml -ExistingPackage $pkg
            $rules = @{}; foreach ($r in @($frag['programRules'])) { $rules[[string]$r['name']] = $r }
            $seeded = $rules['NeoIPC BSI Pathogen 1 - when set']
            $seeded['id'] | Should -BeExactly 'RULEseed001'
            # Description is the canonical plan wording — it OVERWRITES the deployed/seeded text; UID + action UID kept.
            $expectedDesc = [string](@(Get-NeoIPCPathogenFieldGatingRulePlan | Where-Object { [string]$_['Name'] -eq 'NeoIPC BSI Pathogen 1 - when set' })[0]['Description'])
            $expectedDesc | Should -Not -BeNullOrEmpty
            $seeded['description'] | Should -BeExactly $expectedDesc
            @($seeded['programRuleActions'])[0]['id'] | Should -BeExactly 'ACTseed0001'
            # A rule absent from the export mints rule + action deterministically.
            $minted = $rules['NeoIPC BSI Pathogen 1 - when not listed']
            $minted['id'] | Should -BeExactly (New-NeoIPCMetadataUid -Type 'programRules' -NaturalKey 'NeoIPC BSI Pathogen 1 - when not listed')
            @($minted['programRuleActions'])[0]['id'] |
                Should -BeExactly (New-NeoIPCMetadataUid -Type 'programRuleActions' -NaturalKey 'NeoIPC BSI Pathogen 1 - when not listed|SETMANDATORYFIELD|NEOIPC_BSI_PATHOGEN_1_NAME')
        }
        It 'rule generator: does not reuse a deployed action whose data element UID differs from the target only in case' {
            # The deployed action's dataElement reference names a UID, and DHIS2 objects compare UIDs case-exactly
            # (typedEquals, BaseIdentifiableObject.java:547-548): the twin-targeted action belongs to another data
            # element; taking its UID would silently bind the generated action to a UID that is not it on the
            # instance. The action must be minted from its natural key instead.
            $pkg = $script:FgPkg.Clone()
            $pkg['programRules'] = @([ordered]@{ name = 'NeoIPC BSI Pathogen 1 - when set'; id = 'RULEseed001' })
            $pkg['programRuleActions'] = @([ordered]@{
                id = 'ACTseedTwn1'; programRule = [ordered]@{ id = 'RULEseed001' }; programRuleActionType = 'SETMANDATORYFIELD'
                dataElement = [ordered]@{ id = (New-NeoIPCMetadataUid -Type 'dataElements' -NaturalKey 'NEOIPC_BSI_PATHOGEN_1_SOURCE').ToLowerInvariant() } })
            $frag = New-NeoIPCPathogenFieldGatingRule -Path $script:FgYaml -ExistingPackage $pkg
            $rules = @{}; foreach ($r in @($frag['programRules'])) { $rules[[string]$r['name']] = $r }
            @($rules['NeoIPC BSI Pathogen 1 - when set']['programRuleActions'])[0]['id'] |
                Should -BeExactly (New-NeoIPCMetadataUid -Type 'programRuleActions' -NaturalKey 'NeoIPC BSI Pathogen 1 - when set|SETMANDATORYFIELD|NEOIPC_BSI_PATHOGEN_1_SOURCE')
        }
        It 'rule generator: mints deterministically across runs' {
            $a = New-NeoIPCPathogenFieldGatingRule -Path $script:FgYaml -ExistingPackage $script:FgPkg
            $b = New-NeoIPCPathogenFieldGatingRule -Path $script:FgYaml -ExistingPackage $script:FgPkg
            @($a['programRules'] | ForEach-Object { $_['id'] }) | Should -Be @($b['programRules'] | ForEach-Object { $_['id'] })
            @($a['programRuleActions'] | ForEach-Object { $_['id'] }) | Should -Be @($b['programRuleActions'] | ForEach-Object { $_['id'] })
        }
        It 'rule generator: fails loud when the program is absent' {
            $pkg = @{ programs = @(); programStages = $script:FgPkg['programStages']; dataElements = $script:FgPkg['dataElements']; programRules = @(); programRuleActions = @() }
            { New-NeoIPCPathogenFieldGatingRule -Path $script:FgYaml -ExistingPackage $pkg } | Should -Throw '*NEOIPC_CORE*'
        }
        It 'rule generator: fails loud when the package program code differs from the requested code only in case' {
            # A program code is case-exact in DHIS2 (typedEquals, BaseIdentifiableObject.java:547-548); resolving
            # the twin would emit every rule against a program the caller never asked for.
            $pkg = @{ programs = @([ordered]@{ code = 'neoipc_core'; id = 'progCore001' }); programStages = $script:FgPkg['programStages']; dataElements = $script:FgPkg['dataElements']; programRules = @(); programRuleActions = @() }
            { New-NeoIPCPathogenFieldGatingRule -Path $script:FgYaml -ExistingPackage $pkg } | Should -Throw "*Program 'NEOIPC_CORE' not found*"
        }
        It 'rule generator: fails loud when a program stage is absent (stage unresolvable)' {
            $pkg = $script:FgPkg.Clone()
            $pkg['programStages'] = @($script:FgPkg['programStages'] | Where-Object { [string]$_['code'] -ne 'NEOIPC_STG_NEC' })
            { New-NeoIPCPathogenFieldGatingRule -Path $script:FgYaml -ExistingPackage $pkg } | Should -Throw '*program stage*'
        }
        It 'rule generator: fails loud when a gating target data element is absent' {
            $pkg = $script:FgPkg.Clone()
            $pkg['dataElements'] = @($script:FgPkg['dataElements'] | Where-Object { [string]$_['code'] -ne 'NEOIPC_BSI_PATHOGEN_1_NAME' })
            { New-NeoIPCPathogenFieldGatingRule -Path $script:FgYaml -ExistingPackage $pkg } | Should -Throw '*NEOIPC_BSI_PATHOGEN_1_NAME*'
        }
        It 'rule generator: fails loud when the common-commensal set is empty (no recognized-pathogen expression)' {
            $emptyYaml = Join-Path ([System.IO.Path]::GetTempPath()) ('neoipc-fg-empty-{0}.yaml' -f ([guid]::NewGuid().ToString('N')))
            Set-TestFileContent -LiteralPath $emptyYaml -Encoding utf8 -Value "Hierarchies:`n- Name: Bacteria`n  Id: 1`n"
            try {
                { New-NeoIPCPathogenFieldGatingRule -Path $emptyYaml -ExistingPackage $script:FgPkg } | Should -Throw '*common-commensal code set is empty*'
            }
            finally { Remove-Item -LiteralPath $emptyYaml -Force }
        }
    }

    Describe 'Add-NeoIPCGeneratedMetadata (generated-class splice)' {
        # The generators are tested in their own Describes; here they are MOCKED to return small controlled
        # fragments so this exercises only the splice — replacement by id/code/name, the stale-aggregate drop, the
        # non-family-action salvage, and the duplicate-id guard — without a full pathogen-machinery fixture.
        # Reproduced objects carry the deployed id (preserve-by-key); optNEW + prvFG1 are mint-only additions.
        BeforeAll {
            function New-SpliceConfig {
                [ordered]@{
                    optionSets           = @([ordered]@{ id = 'osOther'; code = 'OTHER_SET' }, [ordered]@{ id = 'osP'; code = 'NEOIPC_PATHOGENS' }, [ordered]@{ id = 'osAbx'; code = 'NEOIPC_ANTIMICROBIAL_SUBSTANCES' })
                    options              = @([ordered]@{ id = 'optOther'; code = 'x'; optionSet = [ordered]@{ id = 'osOther' } }, [ordered]@{ id = 'optA'; code = '0'; optionSet = [ordered]@{ id = 'osP' } }, [ordered]@{ id = 'optAbxOld'; code = 'J01AA01'; optionSet = [ordered]@{ id = 'osAbx' } })
                    optionGroups         = @([ordered]@{ id = 'ogAtc'; code = 'J01AA' }, [ordered]@{ id = 'ogAw'; code = 'WHO_AWARE_WATCH' })
                    optionGroupSets      = @([ordered]@{ id = 'ogsAtc'; code = 'ATC5' }, [ordered]@{ id = 'ogsAw'; code = 'WHO_AWARE' })
                    dataElements         = @([ordered]@{ id = 'deOther'; code = 'NEOIPC_ADM_X' }, [ordered]@{ id = 'deP1'; code = 'NEOIPC_BSI_PATHOGEN_1' })
                    programRuleVariables = @([ordered]@{ id = 'prvOther'; name = 'Some other var' }, [ordered]@{ id = 'prvR1'; name = 'NeoIPC BSI Pathogen 1 value' })
                    programRules         = @(
                        [ordered]@{ id = 'ruleDef'; name = 'Some definition rule' },
                        [ordered]@{ id = 'ruleAgg'; name = 'NeoIPC HAP - set pathogen attribute variables' },
                        [ordered]@{ id = 'ruleWS'; name = 'NeoIPC BSI Pathogen 1 - when set' },
                        [ordered]@{ id = 'ruleSV'; name = 'NeoIPC Surveillance end Antibiotic substance days - validate' }
                    )
                    programRuleActions   = @(
                        [ordered]@{ id = 'actDef'; programRule = [ordered]@{ id = 'ruleDef' }; programRuleActionType = 'HIDEFIELD'; dataElement = [ordered]@{ id = 'deOther' } },
                        [ordered]@{ id = 'actAgg'; programRule = [ordered]@{ id = 'ruleAgg' }; programRuleActionType = 'ASSIGN' },
                        [ordered]@{ id = 'actWSsrc'; programRule = [ordered]@{ id = 'ruleWS' }; programRuleActionType = 'SETMANDATORYFIELD'; dataElement = [ordered]@{ id = 'deSrc' } },
                        [ordered]@{ id = 'actNoPos'; programRule = [ordered]@{ id = 'ruleWS' }; programRuleActionType = 'HIDEFIELD'; dataElement = [ordered]@{ id = 'deNoPos' } },
                        [ordered]@{ id = 'actSV'; programRule = [ordered]@{ id = 'ruleSV' }; programRuleActionType = 'SHOWERROR'; dataElement = [ordered]@{ id = 'deABdays' } }
                    )
                }
            }
        }
        BeforeEach {
            Mock New-NeoIPCPathogenOptionSet { [ordered]@{ optionSets = @([ordered]@{ id = 'osP'; code = 'NEOIPC_PATHOGENS' }); options = @([ordered]@{ id = 'optA'; code = '0'; optionSet = [ordered]@{ id = 'osP' } }, [ordered]@{ id = 'optNEW'; code = '999'; optionSet = [ordered]@{ id = 'osP' } }) } }
            Mock New-NeoIPCPathogenDataElement { [ordered]@{ dataElements = @([ordered]@{ id = 'deP1'; code = 'NEOIPC_BSI_PATHOGEN_1' }, [ordered]@{ id = 'deSrc'; code = 'NEOIPC_BSI_PATHOGEN_1_SOURCE' }) } }
            Mock New-NeoIPCSubstanceDataElement { [ordered]@{ dataElements = @([ordered]@{ id = 'deS1'; code = 'NEOIPC_SURVEILLANCE_END_AB_SUBST_01' }) } }
            Mock New-NeoIPCPathogenVariable { [ordered]@{ programRuleVariables = @([ordered]@{ id = 'prvR1'; name = 'NeoIPC BSI Pathogen 1 value' }) } }
            Mock New-NeoIPCPathogenFieldGatingVariable { [ordered]@{ programRuleVariables = @([ordered]@{ id = 'prvFG1'; name = 'NeoIPC BSI Pathogen 1 is recognized pathogen' }) } }
            Mock New-NeoIPCSubstanceVariable { [ordered]@{ programRuleVariables = @([ordered]@{ id = 'prvS1'; name = 'NeoIPC Surveillance end Antibiotic substance 01 - current event value' }) } }
            Mock New-NeoIPCPathogenRule { [ordered]@{ programRules = @([ordered]@{ id = 'ruleR1'; name = 'NeoIPC BSI Pathogen 1 - set 3GCR'; programRuleActions = @([ordered]@{ id = 'actR1' }) }); programRuleActions = @([ordered]@{ id = 'actR1'; programRule = [ordered]@{ id = 'ruleR1' }; programRuleActionType = 'ASSIGN' }) } }
            Mock New-NeoIPCPathogenFieldGatingRule { [ordered]@{ programRules = @([ordered]@{ id = 'ruleWS'; name = 'NeoIPC BSI Pathogen 1 - when set'; programRuleActions = @([ordered]@{ id = 'actWSsrc' }) }); programRuleActions = @([ordered]@{ id = 'actWSsrc'; programRule = [ordered]@{ id = 'ruleWS' }; programRuleActionType = 'SETMANDATORYFIELD'; dataElement = [ordered]@{ id = 'deSrc' } }) } }
            Mock New-NeoIPCSubstanceRule { [ordered]@{ programRules = @([ordered]@{ id = 'ruleSV'; name = 'NeoIPC Surveillance end Antibiotic substance days - validate'; programRuleActions = @([ordered]@{ id = 'actSV' }) }); programRuleActions = @([ordered]@{ id = 'actSV'; programRule = [ordered]@{ id = 'ruleSV' }; programRuleActionType = 'SHOWERROR'; dataElement = [ordered]@{ id = 'deABdays' }; content = 'x' }) } }
            Mock New-NeoIPCPathogenVirusVariable { [ordered]@{ programRuleVariables = @([ordered]@{ id = 'prvVirus1'; name = 'NeoIPC HAP Pathogen 1 is virus' }) } }
            Mock New-NeoIPCPathogenVirusRule { [ordered]@{ programRules = @([ordered]@{ id = 'ruleVirus'; name = 'NeoIPC HAP - set virus'; programRuleActions = @([ordered]@{ id = 'actVirus' }) }); programRuleActions = @([ordered]@{ id = 'actVirus'; programRule = [ordered]@{ id = 'ruleVirus' }; programRuleActionType = 'ASSIGN'; content = '#{NeoIPC HAP Pathogen 1 is virus}' }) } }
            # Antibiotic generators: reproduce the deployed option set + groups + group-sets in place (same ids),
            # plus one new option (optAbx1 replacing the deployed optAbxOld by membership).
            Mock New-NeoIPCAntimicrobialOptionSet { [ordered]@{ optionSets = @([ordered]@{ id = 'osAbx'; code = 'NEOIPC_ANTIMICROBIAL_SUBSTANCES' }); options = @([ordered]@{ id = 'optAbx1'; code = 'J01AA01'; optionSet = [ordered]@{ id = 'osAbx' } }) } }
            Mock New-NeoIPCAntibioticOptionGroup { [ordered]@{ optionGroups = @([ordered]@{ id = 'ogAtc'; code = 'J01AA' }, [ordered]@{ id = 'ogAw'; code = 'WHO_AWARE_WATCH' }) } }
            Mock New-NeoIPCAntibioticOptionGroupSet { [ordered]@{ optionGroupSets = @([ordered]@{ id = 'ogsAtc'; code = 'ATC5' }, [ordered]@{ id = 'ogsAw'; code = 'WHO_AWARE' }) } }
        }

        It 'replaces the generated classes (by id/code/name) and keeps non-generated objects' {
            $out = Add-NeoIPCGeneratedMetadata -Config (New-SpliceConfig) -Export ([ordered]@{})
            @($out['optionSets'] | ForEach-Object { [string]$_['id'] } | Sort-Object) | Should -Be @('osAbx', 'osOther', 'osP')              # other kept, pathogen + antimicrobial replaced, no dup
            @($out['options'] | ForEach-Object { [string]$_['id'] } | Sort-Object) | Should -Be @('optA', 'optAbx1', 'optNEW', 'optOther')  # optA + optAbxOld replaced, optNEW added, other kept
            @($out['dataElements'] | ForEach-Object { [string]$_['id'] } | Sort-Object) | Should -Be @('deOther', 'deP1', 'deS1', 'deSrc')
            @($out['programRuleVariables'] | ForEach-Object { [string]$_['id'] } | Sort-Object) | Should -Be @('prvFG1', 'prvOther', 'prvR1', 'prvS1', 'prvVirus1')
            @($out['optionGroups'] | ForEach-Object { [string]$_['id'] } | Sort-Object) | Should -Be @('ogAtc', 'ogAw')                     # antibiotic ATC + AWaRe groups, replaced in place
            @($out['optionGroupSets'] | ForEach-Object { [string]$_['id'] } | Sort-Object) | Should -Be @('ogsAtc', 'ogsAw')
        }
        It 'incorporates the generated virus family (rule + action + variable) into the spliced collections' {
            # Guards the New-NeoIPCPathogenVirusVariable/Rule wiring in Add-NeoIPCGeneratedMetadata: if either virus
            # fragment were dropped from $genVariables/$genRules/$genActions, the whole 'set virus' feature would be
            # silently absent from the regenerated package with every other splice assertion still green.
            $out = Add-NeoIPCGeneratedMetadata -Config (New-SpliceConfig) -Export ([ordered]@{})
            @($out['programRules'] | Where-Object { [string]$_['id'] -eq 'ruleVirus' }).Count | Should -Be 1
            @($out['programRuleActions'] | Where-Object { [string]$_['id'] -eq 'actVirus' }).Count | Should -Be 1
            @($out['programRuleVariables'] | Where-Object { [string]$_['id'] -eq 'prvVirus1' }).Count | Should -Be 1
        }
        It 'drops the stale HAP aggregate rule and its actions; keeps the definition rule' {
            $out = Add-NeoIPCGeneratedMetadata -Config (New-SpliceConfig) -Export ([ordered]@{})
            @($out['programRules'] | Where-Object { [string]$_['id'] -eq 'ruleAgg' }).Count | Should -Be 0
            @($out['programRuleActions'] | Where-Object { [string]$_['id'] -eq 'actAgg' }).Count | Should -Be 0
            @($out['programRules'] | Where-Object { [string]$_['id'] -eq 'ruleDef' }).Count | Should -Be 1
            @($out['programRuleActions'] | Where-Object { [string]$_['id'] -eq 'actDef' }).Count | Should -Be 1
        }
        It 'drops an ACTIVE stale aggregate whose name differs from the retirement only in case' {
            # The instance takes a case variant of the retired rule's name as the same rule (E4057,
            # ProgramRuleObjectBundleHook.java:59-63), so the stale-aggregate match ignores case: an ACTIVE
            # aggregate spelled in another case is the same stale row and sheds with its actions. A
            # case-sensitive (Ordinal) match would ship it as a kept rule with its dead ASSIGNs.
            $cfg = New-SpliceConfig
            (@($cfg['programRules']) | Where-Object { [string]$_['id'] -eq 'ruleAgg' })['name'] = 'NEOIPC hap - SET PATHOGEN attribute VARIABLES'
            $out = Add-NeoIPCGeneratedMetadata -Config $cfg -Export ([ordered]@{})
            @($out['programRules'] | Where-Object { [string]$_['id'] -eq 'ruleAgg' }).Count | Should -Be 0
            @($out['programRuleActions'] | Where-Object { [string]$_['id'] -eq 'actAgg' }).Count | Should -Be 0
        }
        It 'keeps an INERT stale aggregate as the retirement write and still drops its action' {
            # The retirement's first write: the directory carries the aggregate with condition 'false' and no
            # actions, so the splice keeps the row (it is what lands on the deployed rule's UID) while the dead
            # action is still shed.
            $cfg = New-SpliceConfig
            $agg = @($cfg['programRules']) | Where-Object { [string]$_['id'] -eq 'ruleAgg' }
            $agg['condition'] = 'false'; $agg['programRuleActions'] = @()
            $out = Add-NeoIPCGeneratedMetadata -Config $cfg -Export ([ordered]@{})
            @($out['programRules'] | Where-Object { [string]$_['id'] -eq 'ruleAgg' }).Count | Should -Be 1
            @($out['programRuleActions'] | Where-Object { [string]$_['id'] -eq 'actAgg' }).Count | Should -Be 0
        }
        It 'throws when the stale aggregate is written inert but still carries its actions' {
            # Between the two states the assembler refuses to decide: keeping the row ships the actions the
            # inerting exists to remove, dropping it sheds the retirement write in silence.
            $cfg = New-SpliceConfig
            $agg = @($cfg['programRules']) | Where-Object { [string]$_['id'] -eq 'ruleAgg' }
            $agg['condition'] = 'false'; $agg['programRuleActions'] = @([ordered]@{ id = 'actAgg' })
            { Add-NeoIPCGeneratedMetadata -Config $cfg -Export ([ordered]@{}) } | Should -Throw '*written inert*still carries actions*remove its actions or restore its live condition*'
        }
        It 'splices a config without any rule of a retired name and keeps every owned action' {
            # The committed production directory carries no rule of a retired name — the inert row arrives with
            # the retirement commit — so the stale-aggregate id set is EMPTY here, and an empty set is still a
            # set: the splice completes and every kept rule keeps its actions.
            $cfg = New-SpliceConfig
            $cfg['programRules'] = @(@($cfg['programRules']) | Where-Object { [string]$_['id'] -ne 'ruleAgg' })
            $out = Add-NeoIPCGeneratedMetadata -Config $cfg -Export ([ordered]@{})
            @($out['programRules'] | Where-Object { [string]$_['id'] -eq 'ruleDef' }).Count | Should -Be 1
            @($out['programRuleActions'] | Where-Object { [string]$_['id'] -eq 'actDef' }).Count | Should -Be 1
        }
        It 'keeps a rule whose name is only a fragment of a retired name' {
            # A shorter name that merely shares a fragment ('HAP') names a different rule: the retired-name match
            # is an exact set membership, never a substring test.
            $cfg = New-SpliceConfig
            $cfg['programRules'] = @($cfg['programRules']) + [ordered]@{ id = 'ruleHapFrag'; name = 'HAP' }
            $cfg['programRuleActions'] = @($cfg['programRuleActions']) + [ordered]@{ id = 'actHapFrag'; programRule = [ordered]@{ id = 'ruleHapFrag' }; programRuleActionType = 'HIDEFIELD'; dataElement = [ordered]@{ id = 'deOther' } }
            $out = Add-NeoIPCGeneratedMetadata -Config $cfg -Export ([ordered]@{})
            @($out['programRules'] | Where-Object { [string]$_['id'] -eq 'ruleHapFrag' }).Count | Should -Be 1
            @($out['programRuleActions'] | Where-Object { [string]$_['id'] -eq 'actHapFrag' }).Count | Should -Be 1
        }
        It 'salvages a non-family-target hand-authored action onto the regenerated rule' {
            $out = Add-NeoIPCGeneratedMetadata -Config (New-SpliceConfig) -Export ([ordered]@{})
            $ws = @($out['programRules'] | Where-Object { [string]$_['id'] -eq 'ruleWS' })[0]
            @($ws['programRuleActions'] | ForEach-Object { [string]$_['id'] } | Sort-Object) | Should -Be @('actNoPos', 'actWSsrc')
            $salv = @($out['programRuleActions'] | Where-Object { [string]$_['id'] -eq 'actNoPos' })
            $salv.Count | Should -Be 1
            $salv[0]['programRule']['id'] | Should -BeExactly 'ruleWS'
        }
        It 'does NOT salvage an action the generator already reproduces (the validate SHOWERROR)' {
            $out = Add-NeoIPCGeneratedMetadata -Config (New-SpliceConfig) -Export ([ordered]@{})
            @($out['programRuleActions'] | Where-Object { [string]$_['id'] -eq 'actSV' }).Count | Should -Be 1
        }
        It 'produces no duplicate ids across the spliced types' {
            $out = Add-NeoIPCGeneratedMetadata -Config (New-SpliceConfig) -Export ([ordered]@{})
            foreach ($t in 'optionSets', 'options', 'optionGroups', 'optionGroupSets', 'dataElements', 'programRuleVariables', 'programRules', 'programRuleActions') {
                $ids = @($out[$t] | ForEach-Object { [string]$_['id'] })
                ($ids | Sort-Object -Unique).Count | Should -Be $ids.Count
            }
        }
        It 'fails loud on a duplicate id introduced by the splice' {
            Mock New-NeoIPCPathogenDataElement { [ordered]@{ dataElements = @([ordered]@{ id = 'dup'; code = 'A' }, [ordered]@{ id = 'dup'; code = 'B' }) } }
            { Add-NeoIPCGeneratedMetadata -Config (New-SpliceConfig) -Export ([ordered]@{}) } | Should -Throw '*duplicate id*'
        }
        It 'forwards the slot counts to the generators' {
            $null = Add-NeoIPCGeneratedMetadata -Config (New-SpliceConfig) -Export ([ordered]@{}) -PathogenCount 5 -SubstanceCount 7
            Should -Invoke New-NeoIPCPathogenRule -ParameterFilter { $PathogenCount -eq 5 } -Times 1 -Exactly
            Should -Invoke New-NeoIPCSubstanceRule -ParameterFilter { $SubstanceCount -eq 7 } -Times 1 -Exactly
        }
    }

    Describe 'Update-NeoIPCGeneratedMetadataDirectory (re-materialize orchestration)' {
        # The generation + splice + directory-writer pieces are tested in their own Describes; here the internals are
        # MOCKED so this exercises only the ORCHESTRATION — the load-bearing decision that the UID-preservation Export
        # is the assembled install base (which carries the option-set UIDs common/ omits) while the Config is the
        # committed common/ tree, and that the regenerated package is written back INTO common/.
        It 'fails loud when the metadata directory is absent' {
            { Update-NeoIPCGeneratedMetadataDirectory -MetadataDirectory (Join-Path $TestDrive 'no-such-dir') -Confirm:$false } |
                Should -Throw '*Metadata directory not found*'
        }
        It 'fails loud when common/ is absent' {
            $bare = Join-Path $TestDrive ('bare-{0}' -f ([guid]::NewGuid().ToString('N')))
            New-Item -ItemType Directory -Path $bare -Force | Out-Null
            { Update-NeoIPCGeneratedMetadataDirectory -MetadataDirectory $bare -Confirm:$false } |
                Should -Throw '*Common metadata directory not found*'
        }
        It 'wires the assembled install base as the Export and common/ as the Config, and writes the regen back to common/' {
            $md = Join-Path $TestDrive ('md-{0}' -f ([guid]::NewGuid().ToString('N')))
            $common = Join-Path $md 'common'
            New-Item -ItemType Directory -Path $common -Force | Out-Null
            Mock New-NeoIPCMetadataPackage { 'EXPORT_JSON' }
            Mock ConvertTo-NeoIPCMetadataJson { 'CONFIG_JSON' }
            Mock ConvertFrom-NeoIPCMetadataJsonText { [ordered]@{ marker = $Json } }
            Mock Add-NeoIPCGeneratedMetadata { [ordered]@{ regenerated = $true } }
            Mock ConvertFrom-NeoIPCMetadataJson { }

            Update-NeoIPCGeneratedMetadataDirectory -MetadataDirectory $md -Confirm:$false

            # In no language, since common/ holds no translation: an absent -Language would read the package's list.
            Should -Invoke New-NeoIPCMetadataPackage -Times 1 -Exactly -ParameterFilter { $MetadataDirectory -eq $md -and $null -ne $Language -and $Language.Count -eq 0 }
            Should -Invoke ConvertTo-NeoIPCMetadataJson -Times 1 -Exactly -ParameterFilter { $Path -eq $common }
            # Export is the assembled install base; Config is the committed common/ tree (not the other way round).
            Should -Invoke Add-NeoIPCGeneratedMetadata -Times 1 -Exactly -ParameterFilter {
                $Export['marker'] -eq 'EXPORT_JSON' -and $Config['marker'] -eq 'CONFIG_JSON'
            }
            # The regenerated package is written back into common/.
            Should -Invoke ConvertFrom-NeoIPCMetadataJson -Times 1 -Exactly -ParameterFilter { $OutputDirectory -eq $common }
        }
        It 'forwards PathogenCount and SubstanceCount to the generators' {
            $md = Join-Path $TestDrive ('md2-{0}' -f ([guid]::NewGuid().ToString('N')))
            New-Item -ItemType Directory -Path (Join-Path $md 'common') -Force | Out-Null
            Mock New-NeoIPCMetadataPackage { 'E' }
            Mock ConvertTo-NeoIPCMetadataJson { 'C' }
            Mock ConvertFrom-NeoIPCMetadataJsonText { [ordered]@{} }
            Mock Add-NeoIPCGeneratedMetadata { [ordered]@{} }
            Mock ConvertFrom-NeoIPCMetadataJson { }
            Update-NeoIPCGeneratedMetadataDirectory -MetadataDirectory $md -PathogenCount 5 -SubstanceCount 7 -Confirm:$false
            Should -Invoke Add-NeoIPCGeneratedMetadata -Times 1 -Exactly -ParameterFilter { $PathogenCount -eq 5 -and $SubstanceCount -eq 7 }
        }

        Context 'orphan sweep on a real tree (writer and sweep run for real)' {
            # The It above mocks ConvertFrom-NeoIPCMetadataJson (the writer), so no file is ever written there and the
            # orphan sweep is invisible. These drive Update-... with the generation chain mocked but the WRITER real,
            # so the just-written CSVs and expression files meet the sweep exactly as they do in a build — the load-
            # bearing path is the sweep call Update-... makes right after ConvertFrom-NeoIPCMetadataJson, which is
            # what makes a dropped or renamed rule leave no orphan.
            BeforeAll {
                function New-RegenPackage {
                    param([string[]]$RuleCodes)
                    $rules = foreach ($c in $RuleCodes) {
                        [ordered]@{ id = "Id_$c"; code = $c; name = "rule $c"; program = [ordered]@{ id = 'P1' }
                            condition = "d2:hasValue(#{v_$c})" }
                    }
                    [ordered]@{ userGroups = @(); programRules = @($rules) }
                }
                function Get-TreeSnapshot {
                    param([string]$Root)
                    @(Get-ChildItem -LiteralPath $Root -Recurse -File | ForEach-Object {
                        [pscustomobject]@{
                            Rel   = $_.FullName.Substring($Root.Length).TrimStart('\', '/').Replace('\', '/')
                            Bytes = (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash
                        }
                    } | Sort-Object Rel)
                }
            }
            BeforeEach {
                # The writer (re)initializes the module-global sharing registry; save + restore it so these
                # real-writer tests do not pollute the sharing state the sibling Describes rely on.
                $script:SavedSharing = $script:NeoIPCSharingProfiles
            }
            AfterEach {
                $script:NeoIPCSharingProfiles = $script:SavedSharing
                # Null the per-test module state the Add mock's closure reads, so it cannot leak into a later Describe
                # that mocks Add-NeoIPCGeneratedMetadata (a stale pass counter would drive that mock's branch).
                $script:SweepDropPass = $null
                $script:SweepRenamePass = $null
                $script:SweepWhatIfPass = $null
            }

            It 'writes the generated expression files and is byte-identical across two full re-materializes' {
                $md = Join-Path $TestDrive 'sweep-idem-md'
                New-Item -ItemType Directory -Path (Join-Path $md 'common') -Force | Out-Null
                # ConvertFrom-NeoIPCMetadataJsonText STAYS REAL: the writer parses its input through it, so mocking it
                # would hand the writer an empty package. The export/config it parses are throwaway here (the Add mock
                # ignores them), so the two assemblers that feed them return an empty package — '{}' parses cleanly.
                Mock New-NeoIPCMetadataPackage { '{}' }
                Mock ConvertTo-NeoIPCMetadataJson { '{}' }
                Mock Add-NeoIPCGeneratedMetadata { New-RegenPackage @('NEOIPC_SWEEP_1') }
                Update-NeoIPCGeneratedMetadataDirectory -MetadataDirectory $md -Confirm:$false
                $common = Join-Path $md 'common'
                # The real writer externalized the rule's condition; the just-wired sweep found nothing to remove.
                (Test-Path -LiteralPath (Join-Path $common 'expressions/programRules/NEOIPC_SWEEP_1/condition.dhis2')) | Should -BeTrue
                $snap1 = Get-TreeSnapshot $common
                Update-NeoIPCGeneratedMetadataDirectory -MetadataDirectory $md -Confirm:$false
                $snap2 = Get-TreeSnapshot $common
                # Idempotence: the same regen written twice is identical on disk, and the sweep removed nothing.
                (@($snap1 | ForEach-Object { "$($_.Rel)|$($_.Bytes)" })) | Should -Be (@($snap2 | ForEach-Object { "$($_.Rel)|$($_.Bytes)" }))
            }
            It 'a rule dropped between two re-materializes leaves no orphan file and no empty directory' {
                # The defect this sweep closes: with the additive writer alone, dropping a rule rewrites programRules.csv
                # but leaves its expressions/<rule>/*.dhis2 as an unchanged tracked file git does not flag. Without
                # Update-... calling the sweep, NEOIPC_SWEEP_GONE's file survives this run.
                $md = Join-Path $TestDrive 'sweep-drop-md'
                New-Item -ItemType Directory -Path (Join-Path $md 'common') -Force | Out-Null
                Mock New-NeoIPCMetadataPackage { '{}' }
                Mock ConvertTo-NeoIPCMetadataJson { '{}' }
                Mock Add-NeoIPCGeneratedMetadata {
                    if ($script:SweepDropPass -eq 1) { New-RegenPackage @('NEOIPC_SWEEP_KEEP', 'NEOIPC_SWEEP_GONE') }
                    else { New-RegenPackage @('NEOIPC_SWEEP_KEEP') }
                }
                $script:SweepDropPass = 1
                Update-NeoIPCGeneratedMetadataDirectory -MetadataDirectory $md -Confirm:$false
                $common = Join-Path $md 'common'
                $goneFile = Join-Path $common 'expressions/programRules/NEOIPC_SWEEP_GONE/condition.dhis2'
                $keepFile = Join-Path $common 'expressions/programRules/NEOIPC_SWEEP_KEEP/condition.dhis2'
                (Test-Path -LiteralPath $goneFile) | Should -BeTrue
                (Test-Path -LiteralPath $keepFile) | Should -BeTrue
                $script:SweepDropPass = 2
                Update-NeoIPCGeneratedMetadataDirectory -MetadataDirectory $md -Confirm:$false
                # programRules.csv now names only KEEP, so GONE's file is an orphan; the sweep deletes it and prunes its folder.
                (Test-Path -LiteralPath $goneFile) | Should -BeFalse
                (Test-Path -LiteralPath (Join-Path $common 'expressions/programRules/NEOIPC_SWEEP_GONE')) | Should -BeFalse
                (Test-Path -LiteralPath $keepFile) | Should -BeTrue         # the surviving rule is untouched
                @(Import-Csv -LiteralPath (Join-Path $common 'programRules.csv')) | ForEach-Object { $_.condition } |
                    Should -Not -Match 'NEOIPC_SWEEP_GONE'
            }
            It 'a rule renamed between two re-materializes leaves its new file and sweeps the old one' {
                # The harder half of the rename the sweep must handle: within ONE pass the writer externalizes the new
                # code's file while the old code's file becomes unreferenced. The sweep, running after every write,
                # deletes the old and keeps the new. A drop test cannot show the two coexisting in one run.
                $md = Join-Path $TestDrive 'sweep-rename-md'
                New-Item -ItemType Directory -Path (Join-Path $md 'common') -Force | Out-Null
                Mock New-NeoIPCMetadataPackage { '{}' }
                Mock ConvertTo-NeoIPCMetadataJson { '{}' }
                Mock Add-NeoIPCGeneratedMetadata {
                    if ($null -eq $script:SweepRenamePass) { throw 'SweepRenamePass must be set before this mock runs' }
                    if ($script:SweepRenamePass -eq 1) { New-RegenPackage @('NEOIPC_SWEEP_OLD') }
                    else { New-RegenPackage @('NEOIPC_SWEEP_NEW') }
                }
                $script:SweepRenamePass = 1
                Update-NeoIPCGeneratedMetadataDirectory -MetadataDirectory $md -Confirm:$false
                $common = Join-Path $md 'common'
                $oldFile = Join-Path $common 'expressions/programRules/NEOIPC_SWEEP_OLD/condition.dhis2'
                (Test-Path -LiteralPath $oldFile) | Should -BeTrue          # the first code's file is on disk
                $script:SweepRenamePass = 2
                Update-NeoIPCGeneratedMetadataDirectory -MetadataDirectory $md -Confirm:$false
                $newFile = Join-Path $common 'expressions/programRules/NEOIPC_SWEEP_NEW/condition.dhis2'
                (Test-Path -LiteralPath $newFile) | Should -BeTrue          # the renamed code's file is written
                (Test-Path -LiteralPath $oldFile) | Should -BeFalse         # the old code's orphan is swept
                (Test-Path -LiteralPath (Join-Path $common 'expressions/programRules/NEOIPC_SWEEP_OLD')) | Should -BeFalse
                @(Import-Csv -LiteralPath (Join-Path $common 'programRules.csv')) | ForEach-Object { $_.condition } |
                    Should -Not -Match 'NEOIPC_SWEEP_OLD'
            }
            It 'under -WhatIf names the dropped rule it would remove, changes nothing, and the real run then removes exactly that' {
                # -WhatIf writes no tables, so the sweep cannot read the reference set from disk: Update-... reads it
                # from the regenerated package through the collect-only conversion instead. The preview must therefore
                # name the very orphan the same generation removes for real — and name only it.
                $md = Join-Path $TestDrive 'sweep-whatif-md'
                New-Item -ItemType Directory -Path (Join-Path $md 'common') -Force | Out-Null
                Mock New-NeoIPCMetadataPackage { '{}' }
                Mock ConvertTo-NeoIPCMetadataJson { '{}' }
                Mock Add-NeoIPCGeneratedMetadata {
                    if ($script:SweepWhatIfPass -eq 1) { New-RegenPackage @('NEOIPC_SWEEP_KEEP', 'NEOIPC_SWEEP_GONE') }
                    else { New-RegenPackage @('NEOIPC_SWEEP_KEEP') }
                }
                $script:SweepWhatIfPass = 1
                Update-NeoIPCGeneratedMetadataDirectory -MetadataDirectory $md -Confirm:$false
                $common = Join-Path $md 'common'
                $goneFile = Join-Path $common 'expressions/programRules/NEOIPC_SWEEP_GONE/condition.dhis2'
                (Test-Path -LiteralPath $goneFile) | Should -BeTrue
                $script:SweepWhatIfPass = 2
                # The ShouldProcess WhatIf prompt goes to the host and reaches no stream, capturable or not; the
                # machine-readable preview is the sweep's success stream, which under -WhatIf emits exactly the
                # relative paths it names.
                $preview = @(Update-NeoIPCGeneratedMetadataDirectory -MetadataDirectory $md -WhatIf)
                $preview | Should -Be @('expressions/programRules/NEOIPC_SWEEP_GONE/condition.dhis2')
                # Nothing changed on disk: the file stands and the tables still carry the previous run's rows.
                (Test-Path -LiteralPath $goneFile) | Should -BeTrue
                (Test-Path -LiteralPath (Join-Path $common 'expressions/programRules/NEOIPC_SWEEP_GONE')) | Should -BeTrue
                @(Import-Csv -LiteralPath (Join-Path $common 'programRules.csv') | ForEach-Object { $_.condition }) |
                    Should -Contain 'expressions/programRules/NEOIPC_SWEEP_GONE/condition.dhis2'
                # The real run of the same generation removes what the preview named, and only that.
                $removed = @(Update-NeoIPCGeneratedMetadataDirectory -MetadataDirectory $md -Confirm:$false)
                $removed | Should -Be $preview
                (Test-Path -LiteralPath $goneFile) | Should -BeFalse
                (Test-Path -LiteralPath (Join-Path $common 'expressions/programRules/NEOIPC_SWEEP_KEEP/condition.dhis2')) | Should -BeTrue
            }
        }
    }

    Describe 'Add-NeoIPCGeneratedOptionMetadata (export-free option-domain splice)' {
        # The export-independent build path. The four option-domain generators are MOCKED to small fragments that
        # carry NO sharing / dataDimension, so this exercises only the splice: the pure ADD into the directory
        # config, the PUBLIC_READ sharing default (from the loaded sharing.yaml) + dataDimension=true default, the
        # no-override of a generator-supplied value, and the duplicate-id guard. No -Export, no seed.
        BeforeAll {
            $script:genSharingSaved = $script:NeoIPCSharingProfiles
            $genSharingYaml = Join-Path $TestDrive 'gen-sharing.yaml'
            @('PUBLIC_READ:', '  public: "r-------"', '  userGroups:', '    NEOIPC_ADMIN: "rw------"') |
                Set-TestFileContent -LiteralPath $genSharingYaml -Encoding utf8
            Import-NeoIPCSharingProfile -Path $genSharingYaml -KeyToId @{ NEOIPC_ADMIN = 'ugAdmin0001' }
        }
        AfterAll { $script:NeoIPCSharingProfiles = $script:genSharingSaved }
        BeforeEach {
            Mock New-NeoIPCPathogenOptionSet { [ordered]@{ optionSets = @([ordered]@{ id = 'osP'; code = 'NEOIPC_PATHOGENS' }); options = @([ordered]@{ id = 'optP0'; code = '0'; optionSet = [ordered]@{ id = 'osP' } }) } }
            Mock New-NeoIPCAntimicrobialOptionSet { [ordered]@{ optionSets = @([ordered]@{ id = 'osAbx'; code = 'NEOIPC_ANTIMICROBIAL_SUBSTANCES' }); options = @([ordered]@{ id = 'optAbx1'; code = 'J01AA01'; optionSet = [ordered]@{ id = 'osAbx' } }) } }
            Mock New-NeoIPCAntibioticOptionGroup { [ordered]@{ optionGroups = @([ordered]@{ id = 'ogAtc'; code = 'J01AA' }) } }
            Mock New-NeoIPCAntibioticOptionGroupSet { [ordered]@{ optionGroupSets = @([ordered]@{ id = 'ogsAtc'; code = 'ATC5' }) } }
        }
        It 'adds the generated option-domain to the directory config (pure ADD; keeps the materialized matrix + config)' {
            $config = [ordered]@{
                dataElements = @([ordered]@{ id = 'deDir'; code = 'NEOIPC_BSI_PATHOGEN_1' })       # materialized matrix DE — untouched
                optionSets   = @([ordered]@{ id = 'osYn'; code = 'NEOIPC_YES_NO_NOT_TESTED' })       # config option set — kept
            }
            $out = Add-NeoIPCGeneratedOptionMetadata -Config $config
            @($out['dataElements'] | ForEach-Object { [string]$_['id'] }) | Should -Be @('deDir')
            @($out['optionSets'] | ForEach-Object { [string]$_['id'] } | Sort-Object) | Should -Be @('osAbx', 'osP', 'osYn')
            @($out['options'] | ForEach-Object { [string]$_['id'] } | Sort-Object) | Should -Be @('optAbx1', 'optP0')
            @($out['optionGroups'] | ForEach-Object { [string]$_['id'] }) | Should -Be @('ogAtc')
            @($out['optionGroupSets'] | ForEach-Object { [string]$_['id'] }) | Should -Be @('ogsAtc')
        }
        It 'applies the PUBLIC_READ profile to the generated option sets + groups, one object each' {
            $out = Add-NeoIPCGeneratedOptionMetadata -Config ([ordered]@{})
            $objects = @($out['optionSets']) + @($out['optionGroups'])
            foreach ($o in $objects) {
                [string]$o['sharing']['public'] | Should -BeExactly 'r-------'
                @($o['sharing']['userGroups'].Keys) | Should -Be @('ugAdmin0001')
                [string]$o['sharing']['userGroups']['ugAdmin0001']['access'] | Should -BeExactly 'rw------'
            }
            [object]::ReferenceEquals($objects[0]['sharing'], $objects[1]['sharing']) | Should -BeFalse
        }
        It 'defaults dataDimension=true and PUBLIC_READ on the option-group-set' {
            $out = Add-NeoIPCGeneratedOptionMetadata -Config ([ordered]@{})
            $gs = @($out['optionGroupSets'])[0]
            $gs['dataDimension'] | Should -BeTrue
            [string]$gs['sharing']['public'] | Should -BeExactly 'r-------'
        }
        It 'fails loud when no sharing profiles are loaded' {
            $script:NeoIPCSharingProfiles = $null
            try { { Add-NeoIPCGeneratedOptionMetadata -Config ([ordered]@{}) } | Should -Throw '*No sharing profiles loaded*' }
            finally { Import-NeoIPCSharingProfile -Path (Join-Path $TestDrive 'gen-sharing.yaml') -KeyToId @{ NEOIPC_ADMIN = 'ugAdmin0001' } }
        }
        It 'does not override a sharing / dataDimension value a generator already supplied' {
            Mock New-NeoIPCAntibioticOptionGroupSet { [ordered]@{ optionGroupSets = @([ordered]@{ id = 'ogsAtc'; code = 'ATC5'; dataDimension = $false; sharing = [ordered]@{ public = 'r-------' } }) } }
            $out = Add-NeoIPCGeneratedOptionMetadata -Config ([ordered]@{})
            $gs = @($out['optionGroupSets'])[0]
            $gs['dataDimension'] | Should -BeFalse
            [string]$gs['sharing']['public'] | Should -BeExactly 'r-------'
        }
        It 'fails loud on a duplicate id introduced by the splice' {
            $config = [ordered]@{ optionSets = @([ordered]@{ id = 'osP'; code = 'SOME_CONFIG_SET' }) }   # collides with the generated pathogen-set id
            { Add-NeoIPCGeneratedOptionMetadata -Config $config } | Should -Throw '*duplicate id*'
        }
    }

    Describe 'Antibiotic-domain generation (option set + ATC/AWaRe groups + group-sets)' {
        # Synthetic fixtures: a 5-substance source (incl. the Minocycline route-split + the Micronomicin tmp code)
        # and a 2-group source. UIDs are SOURCE identity (the `uid` column); the oral split J01AA08_O carries no uid
        # (not yet deployed -> minted). The mock export supplies only sharing + the validation/deployed code set.
        BeforeAll {
            $script:abxCsv = Join-Path $TestDrive 'NeoIPC-Antibiotics.csv'
            @('id,atc_code,name,atc_group,aware_category,uid',
                'J01AA01,J01AA01,Demeclocycline,J01AA,Watch,OptAbxAA011',
                'J01AA08_O,J01AA08,Minocycline (oral),J01AA,Watch,',
                'J01AA08_P,J01AA08,Minocycline (i. v.),J01AA,Reserve,OptAbxAA081',
                'tmp_001,,Micronomicin,J01GB,Watch,OptAbxMicr1',
                'J01GB06,J01GB06,Amikacin,J01GB,Access,OptAbxGB061') | Set-TestFileContent -LiteralPath $script:abxCsv -Encoding utf8NoBOM
            $script:abxGrpCsv = Join-Path $TestDrive 'NeoIPC-Antibiotic-Groups.csv'
            @('code,name,shortName,description,uid',
                'J01AA,Tetracyclines,Tetracyclines,Tetracycline antibacterials.,GrpAtcAA001',
                'J01GB,Other aminoglycosides,Aminoglycosides,Aminoglycoside antibacterials.,GrpAtcGB001') | Set-TestFileContent -LiteralPath $script:abxGrpCsv -Encoding utf8NoBOM
            function New-AbxExport {
                [ordered]@{
                    optionSets      = @([ordered]@{ id = 'OptSetAbx01'; code = 'NEOIPC_ANTIMICROBIAL_SUBSTANCES'; name = 'NeoIPC Antimicrobial Substances'; valueType = 'TEXT' })
                    options         = @(
                        [ordered]@{ id = 'OptAbxAA011'; code = 'J01AA01'; optionSet = [ordered]@{ id = 'OptSetAbx01' } },
                        [ordered]@{ id = 'OptAbxAA081'; code = 'J01AA08'; optionSet = [ordered]@{ id = 'OptSetAbx01' } },        # -> J01AA08_P
                        [ordered]@{ id = 'OptAbxMicr1'; code = 'Micronomicin'; optionSet = [ordered]@{ id = 'OptSetAbx01' } }, # -> tmp_001
                        [ordered]@{ id = 'OptAbxGB061'; code = 'J01GB06'; optionSet = [ordered]@{ id = 'OptSetAbx01' } })
                    optionGroups    = @(
                        [ordered]@{ id = 'GrpAtcAA001'; code = 'J01AA'; name = 'Tetracyclines'; shortName = 'Tetracyclines' },
                        [ordered]@{ id = 'GrpAtcGB001'; code = 'J01GB'; name = 'Other aminoglycosides'; shortName = 'Aminoglycosides' },
                        [ordered]@{ id = 'GrpAwAcce01'; code = 'WHO_AWARE_ACCESS'; name = 'AWaRe Access'; shortName = 'AWaRe A'; description = 'Access antibiotics.' },
                        [ordered]@{ id = 'GrpAwWatc01'; code = 'WHO_AWARE_WATCH'; name = 'AWaRe Watch'; shortName = 'AWaRe W' },
                        [ordered]@{ id = 'GrpAwRese01'; code = 'WHO_AWARE_RESERVE'; name = 'AWaRe Reserve'; shortName = 'AWaRe R' })
                    optionGroupSets = @(
                        [ordered]@{ id = 'GrpSetAtc01'; code = 'ATC5'; name = 'ATC-5 Groups'; dataDimension = $true; optionSet = [ordered]@{ id = 'OptSetAbx01' } },
                        [ordered]@{ id = 'GrpSetAware'; code = 'WHO_AWARE'; name = 'AWaRe Groups'; description = 'AWaRe classification.'; dataDimension = $true; optionSet = [ordered]@{ id = 'OptSetAbx01' } })
                }
            }
        }

        It 'option set: one option per substance; UID from the source column; mints the new oral split (blank uid)' {
            $f = New-NeoIPCAntimicrobialOptionSet -Path $script:abxCsv -OptionSetUid 'OptSetAbx01' -ExistingPackage (New-AbxExport)
            @($f['options']).Count | Should -Be 5
            $f['optionSets'][0]['id'] | Should -BeExactly 'OptSetAbx01'   # from -OptionSetUid (source)
            $f['optionSets'][0]['valueType'] | Should -BeExactly 'TEXT'
            @($f['options'] | Where-Object { $_['code'] -eq 'J01AA01' })[0]['id'] | Should -BeExactly 'OptAbxAA011'
            @($f['options'] | Where-Object { $_['code'] -eq 'J01AA08_O' })[0]['id'] | Should -Not -BeNullOrEmpty   # blank uid -> minted
        }
        It 'option set: the documented code renames carry the inherited deployed UID in the source column' {
            $f = New-NeoIPCAntimicrobialOptionSet -Path $script:abxCsv -ExistingPackage (New-AbxExport)
            @($f['options'] | Where-Object { $_['code'] -eq 'J01AA08_P' })[0]['id'] | Should -BeExactly 'OptAbxAA081'
            @($f['options'] | Where-Object { $_['code'] -eq 'tmp_001' })[0]['id'] | Should -BeExactly 'OptAbxMicr1'
        }
        It 'option set: sortOrder is 1-based alphabetical by name' {
            $f = New-NeoIPCAntimicrobialOptionSet -Path $script:abxCsv -ExistingPackage (New-AbxExport)
            @($f['options'] | Sort-Object { $_['sortOrder'] } | ForEach-Object { $_['name'] })[0] | Should -BeExactly 'Amikacin'
        }
        It 'option set: the order is the English one whatever the session''s culture' {
            # Estonian sorts Z before T.
            $csv = Join-Path $TestDrive 'order.csv'
            @('id,atc_code,name,atc_group,aware_category,uid',
                'J01AA01,J01AA01,Tigecycline,J01AA,Watch,OptAbxAA011',
                'J01AA02,J01AA02,Zoliflodacin,J01AA,Watch,OptAbxAA021') | Set-TestFileContent -LiteralPath $csv -Encoding utf8NoBOM
            $session = [CultureInfo]::CurrentCulture
            try {
                [CultureInfo]::CurrentCulture = 'et-EE'
                $f = New-NeoIPCAntimicrobialOptionSet -Path $csv
            }
            finally { [CultureInfo]::CurrentCulture = $session }
            @($f['options'] | Sort-Object { $_['sortOrder'] } | ForEach-Object { $_['name'] }) | Should -BeExactly @('Tigecycline', 'Zoliflodacin')
        }
        It 'option set: fails loud when a deployed code is absent from the source' {
            $pkg = New-AbxExport
            $pkg['options'] = @($pkg['options']) + @([ordered]@{ id = 'GhostOpt001'; code = 'J01ZZ99'; optionSet = [ordered]@{ id = 'OptSetAbx01' } })
            { New-NeoIPCAntimicrobialOptionSet -Path $script:abxCsv -ExistingPackage $pkg } | Should -Throw '*J01ZZ99*'
        }
        It 'option set: fails loud when the set is absent from the package' {
            { New-NeoIPCAntimicrobialOptionSet -Path $script:abxCsv -ExistingPackage ([ordered]@{ optionSets = @(); options = @() }) } | Should -Throw '*was not found*'
        }
        It 'option set: fails loud when a deployed code differs from a source code only in case' {
            # DHIS2 keeps option codes case-exactly (the import's duplicate check compares them with
            # String.equals), so the deployed 'j01aa01' is a second option the source does not carry; the
            # no-silent-drop check must name it, and a case-insensitive index resolves it to 'J01AA01'
            # through the fold instead, dropping the deployed option in silence.
            $pkg = New-AbxExport
            $pkg['options'] = @($pkg['options']) + @([ordered]@{ id = 'OptTwins001'; code = 'j01aa01'; optionSet = [ordered]@{ id = 'OptSetAbx01' } })
            $message = { New-NeoIPCAntimicrobialOptionSet -Path $script:abxCsv -ExistingPackage $pkg } | Should -Throw -PassThru | ForEach-Object { $_.Exception.Message }
            $message | Should -Match 'Regeneration would drop 1 deployed option code'
            $message | Should -MatchExactly 'j01aa01'
        }
        It 'option set: fails loud when the export carries only an option set whose code differs from the target only in case' {
            # DHIS2 compares an option set's code case-exactly (typedEquals, BaseIdentifiableObject.java:547-548),
            # so the case-twin set is a different object and the package carries no deployed set to reconcile
            # against. A case-insensitive comparison resolves the twin, takes its valueType and validates against
            # the wrong set instead of failing.
            $pkg = New-AbxExport
            $pkg['optionSets'][0]['code'] = 'neoipc_antimicrobial_substances'
            { New-NeoIPCAntimicrobialOptionSet -Path $script:abxCsv -ExistingPackage $pkg } |
                Should -Throw '*was not found in the supplied*'
        }
        It 'option set: an option whose optionSet reference names a case twin of the deployed set UID is not the deployed set''s option' {
            # The reference carries a UID, so an option owned by 'optsetabx01' belongs to another object (DHIS2
            # resolves the reference case-exactly); it must not enter this set's deployed-code accounting and
            # block regeneration with a drop warning for a code that was never this set's.
            $pkg = New-AbxExport
            $pkg['options'] = @($pkg['options']) + @([ordered]@{ id = 'GhostTwinn1'; code = 'J01ZZ99'; optionSet = [ordered]@{ id = 'optsetabx01' } })
            $f = New-NeoIPCAntimicrobialOptionSet -Path $script:abxCsv -ExistingPackage $pkg
            @($f['options']).Count | Should -Be 5
        }
        It 'option set: localizes option names from the antibiotic catalogue (property NAME)' {
            $poDir = Join-Path $TestDrive 'abxpo'; New-Item -ItemType Directory -Path $poDir -Force | Out-Null
            @('msgid ""', 'msgstr ""', '', 'msgid "Amikacin"', 'msgstr "Amikacin DE"') | Set-TestFileContent -LiteralPath (Join-Path $poDir 'antibiotics.de.po') -Encoding utf8NoBOM
            $f = New-NeoIPCAntimicrobialOptionSet -Path $script:abxCsv -ExistingPackage (New-AbxExport) -PoDirectory $poDir
            $t = @(@($f['options'] | Where-Object { $_['code'] -eq 'J01GB06' })[0]['translations'] | Where-Object { $_['locale'] -eq 'de' })[0]
            $t['property'] | Should -BeExactly 'NAME'
            $t['value'] | Should -BeExactly 'Amikacin DE'
        }
        It 'option groups: ATC + AWaRe groups with derived membership; tmp assigned to its clinical ATC group' {
            $os = New-NeoIPCAntimicrobialOptionSet -Path $script:abxCsv -ExistingPackage (New-AbxExport)
            $og = New-NeoIPCAntibioticOptionGroup -OptionSet $os -SubstancePath $script:abxCsv -GroupPath $script:abxGrpCsv -ExistingPackage (New-AbxExport)
            @($og['optionGroups']).Count | Should -Be 5
            $byUid = @{}; $os['options'] | ForEach-Object { $byUid[$_['id']] = $_['code'] }
            $gb = @($og['optionGroups'] | Where-Object { $_['code'] -eq 'J01GB' })[0]
            @($gb['options'] | ForEach-Object { $byUid[$_['id']] }) | Should -Contain 'tmp_001'
            @(@($og['optionGroups'] | Where-Object { $_['code'] -eq 'WHO_AWARE_WATCH' })[0]['options']).Count | Should -Be 3
        }
        It 'option groups: a single-member group keeps array options (regression: scalar-collapse import 500)' {
            # A group with exactly ONE member must still serialize `options` as a one-element JSON ARRAY. The
            # member-resolver scriptblock returns an array that PowerShell unrolls on return, so a single member
            # collapsed to a scalar object on assignment — which DHIS2 rejects on import ("Cannot deserialize value
            # of type HashSet<Option> from Object value"). This fixture makes every group single-member.
            $csv = Join-Path $TestDrive 'abx-single.csv'
            @('id,atc_code,name,atc_group,aware_category,uid',
                'J01XA01,J01XA01,Vancomycin,J01XA,Access,OptAbxSng01',
                'J01XB01,J01XB01,Colistin,J01XB,Watch,OptAbxSng02',
                'J01XX08,J01XX08,Linezolid,J01XX,Reserve,OptAbxSng03') | Set-TestFileContent -LiteralPath $csv -Encoding utf8NoBOM
            $grpCsv = Join-Path $TestDrive 'abx-single-groups.csv'
            @('code,name,shortName,description,uid',
                'J01XA,Glycopeptide antibacterials,Glycopeptides,Glycopeptide antibacterials.,GrpSng0001',
                'J01XB,Polymyxins,Polymyxins,Polymyxin antibacterials.,GrpSng0002',
                'J01XX,Other antibacterials,Other,Other antibacterials.,GrpSng0003') | Set-TestFileContent -LiteralPath $grpCsv -Encoding utf8NoBOM
            $os = New-NeoIPCAntimicrobialOptionSet -Path $csv
            $og = New-NeoIPCAntibioticOptionGroup -OptionSet $os -SubstancePath $csv -GroupPath $grpCsv
            $singles = @($og['optionGroups'] | Where-Object { @($_['options']).Count -eq 1 })
            $singles.Count | Should -BeGreaterThan 0   # the fixture builds every group with exactly one member
            foreach ($g in $og['optionGroups']) {
                ($g['options'] -is [System.Array]) | Should -BeTrue -Because "group '$($g['code'])' options must be a JSON array, not a scalar object"
            }
            # the real failure mode: a single-member group must serialize as "options":[ ... ], not "options":{ ... }
            (@($singles)[0] | ConvertTo-Json -Depth 6) | Should -Match '"options":\s*\['
        }
        It 'option groups: ATC group codes differing only in case keep distinct memberships (ordinal key)' {
            # A source can carry two ATC group rows whose codes differ only in case ('J01AA' / 'j01AA'); the
            # membership map is keyed ORDINALLY like every other code index in this module, so each group
            # resolves to its own substances. A case-insensitive map (a plain @{ }) folds the two keys into one
            # merged list and hands each group the other's substances in silence. The case-twin codes are a
            # synthetic source condition — real ATC codes are case-fixed.
            $csv = Join-Path $TestDrive 'abx-twins.csv'
            # one substance per AWaRe category (the generator always builds all three AWaRe groups)
            @('id,atc_code,name,atc_group,aware_category,uid',
                'J01AA01,J01AA01,Demeclocycline,J01AA,Watch,OptAbxTwn01',
                'J01AA03,J01AA03,Chlortetracycline,J01AA,Reserve,OptAbxTwn03',
                'J01AA08,J01AA08,Minocycline,j01AA,Access,OptAbxTwn02') | Set-TestFileContent -LiteralPath $csv -Encoding utf8NoBOM
            $grpCsv = Join-Path $TestDrive 'abx-twins-groups.csv'
            @('code,name,shortName,description,uid',
                'J01AA,Tetracyclines,Tetracyclines,Tetracycline antibacterials.,GrpAtcTwn01',
                'j01AA,Tetracyclines twin,Tetracyclines t,Case-twin group shell.,GrpAtcTwn02') | Set-TestFileContent -LiteralPath $grpCsv -Encoding utf8NoBOM
            $os = New-NeoIPCAntimicrobialOptionSet -Path $csv
            $og = New-NeoIPCAntibioticOptionGroup -OptionSet $os -SubstancePath $csv -GroupPath $grpCsv
            $upper = @($og['optionGroups'] | Where-Object { [string]$_['code'] -ceq 'J01AA' })
            $lower = @($og['optionGroups'] | Where-Object { [string]$_['code'] -ceq 'j01AA' })
            $upper.Count | Should -Be 1
            $lower.Count | Should -Be 1
            @($upper[0]['options'] | ForEach-Object { $_['id'] }) | Should -Be @('OptAbxTwn01', 'OptAbxTwn03')
            @($lower[0]['options'] | ForEach-Object { $_['id'] }) | Should -Be @('OptAbxTwn02')
        }
        It 'option groups: fails loud when a substance atc_group matches no group row case-exactly' {
            # Under the ordinal membership map a substance whose atc_group differs from a group row's code only in
            # letter case matches no group and stands in no ATC group in silence — the group-side throw only sees
            # empty groups, and a case-insensitive map folds such a substance into its group without a word. The
            # substance side carries the same drift check: a substance no group row names case-exactly is drift,
            # not something to drop silently.
            $csv = Join-Path $TestDrive 'abx-orphan.csv'
            @('id,atc_code,name,atc_group,aware_category,uid',
                'J01AA01,J01AA01,Demeclocycline,J01AA,Watch,OptAbxOrp01',
                'J01AA03,J01AA03,Chlortetracycline,J01AA,Reserve,OptAbxOrp02',
                'J01AA08,J01AA08,Minocycline,J01Aa,Access,OptAbxOrp03') | Set-TestFileContent -LiteralPath $csv -Encoding utf8NoBOM
            $grpCsv = Join-Path $TestDrive 'abx-orphan-groups.csv'
            @('code,name,shortName,description,uid',
                'J01AA,Tetracyclines,Tetracyclines,Tetracycline antibacterials.,GrpOrp0001') | Set-TestFileContent -LiteralPath $grpCsv -Encoding utf8NoBOM
            $os = New-NeoIPCAntimicrobialOptionSet -Path $csv
            $message = { New-NeoIPCAntibioticOptionGroup -OptionSet $os -SubstancePath $csv -GroupPath $grpCsv } | Should -Throw -PassThru | ForEach-Object { $_.Exception.Message }
            $message | Should -MatchExactly 'atc_group ''J01Aa'''
        }
        It 'option groups: each option in <=1 group per group-set (the pivot_wider invariant)' {
            $os = New-NeoIPCAntimicrobialOptionSet -Path $script:abxCsv -ExistingPackage (New-AbxExport)
            $og = New-NeoIPCAntibioticOptionGroup -OptionSet $os -SubstancePath $script:abxCsv -GroupPath $script:abxGrpCsv -ExistingPackage (New-AbxExport)
            foreach ($fam in @('ATC', 'AWaRe')) {
                $grps = @($og['optionGroups'] | Where-Object { if ($fam -eq 'AWaRe') { $_['code'] -like 'WHO_AWARE_*' } else { $_['code'] -notlike 'WHO_AWARE_*' } })
                $count = @{}; $grps | ForEach-Object { foreach ($o in @($_['options'])) { $count[[string]$o['id']] = 1 + $count[[string]$o['id']] } }
                @($count.Values | Where-Object { $_ -gt 1 }).Count | Should -Be 0
            }
        }
        It 'option groups: fails loud when an ATC group has no member options' {
            $grp2 = Join-Path $TestDrive 'grp2.csv'
            @('code,name,shortName,description', 'J01AA,Tetracyclines,Tetra,x', 'J01ZZ,Empty group,Empty,y') | Set-TestFileContent -LiteralPath $grp2 -Encoding utf8NoBOM
            $os = New-NeoIPCAntimicrobialOptionSet -Path $script:abxCsv -ExistingPackage (New-AbxExport)
            { New-NeoIPCAntibioticOptionGroup -OptionSet $os -SubstancePath $script:abxCsv -GroupPath $grp2 -ExistingPackage (New-AbxExport) } | Should -Throw '*J01ZZ*'
        }
        It 'option group-sets: ATC5 enrols the ATC groups, WHO_AWARE the AWaRe groups (UID from the source constant)' {
            $os = New-NeoIPCAntimicrobialOptionSet -Path $script:abxCsv -OptionSetUid 'OptSetAbx01' -ExistingPackage (New-AbxExport)
            $og = New-NeoIPCAntibioticOptionGroup -OptionSet $os -SubstancePath $script:abxCsv -GroupPath $script:abxGrpCsv -ExistingPackage (New-AbxExport)
            $ogs = New-NeoIPCAntibioticOptionGroupSet -OptionGroup $og -ExistingPackage (New-AbxExport)
            @($ogs['optionGroupSets']).Count | Should -Be 2
            $atc5 = @($ogs['optionGroupSets'] | Where-Object { $_['code'] -eq 'ATC5' })[0]
            $atc5['id'] | Should -BeExactly $script:NeoIPCAntibioticGroupSet['ATC5'].Uid   # source identity (the module constant)
            $atc5['optionSet']['id'] | Should -BeExactly 'OptSetAbx01'                      # ref threaded from the option set, not the export
            @($atc5['optionGroups']).Count | Should -Be 2
            @(@($ogs['optionGroupSets'] | Where-Object { $_['code'] -eq 'WHO_AWARE' })[0]['optionGroups']).Count | Should -Be 3
        }
        It 'option group-sets: name comes from the canonical constant and is localized from the catalogue (-PoDirectory)' {
            $poDir = Join-Path $TestDrive 'abxgspo'; New-Item -ItemType Directory -Path $poDir -Force | Out-Null
            @('msgid ""', 'msgstr ""', '', 'msgid "ATC-5 Groups"', 'msgstr "ATC-5-Gruppen"', '', 'msgid "AWaRe Groups"', 'msgstr "AWaRe-Gruppen"') | Set-TestFileContent -LiteralPath (Join-Path $poDir 'antibiotics.de.po') -Encoding utf8NoBOM
            $os = New-NeoIPCAntimicrobialOptionSet -Path $script:abxCsv -ExistingPackage (New-AbxExport)
            $og = New-NeoIPCAntibioticOptionGroup -OptionSet $os -SubstancePath $script:abxCsv -GroupPath $script:abxGrpCsv -ExistingPackage (New-AbxExport)
            $ogs = New-NeoIPCAntibioticOptionGroupSet -OptionGroup $og -ExistingPackage (New-AbxExport) -PoDirectory $poDir
            $atc5 = @($ogs['optionGroupSets'] | Where-Object { $_['code'] -eq 'ATC5' })[0]
            $atc5['name'] | Should -BeExactly 'ATC-5 Groups'   # canonical English name from $script:NeoIPCAntibioticGroupSet
            @($atc5['translations'] | Where-Object { $_['locale'] -eq 'de' -and $_['property'] -eq 'NAME' })[0]['value'] | Should -BeExactly 'ATC-5-Gruppen'
            @(@($ogs['optionGroupSets'] | Where-Object { $_['code'] -eq 'WHO_AWARE' })[0]['translations'] | Where-Object { $_['locale'] -eq 'de' -and $_['property'] -eq 'NAME' })[0]['value'] | Should -BeExactly 'AWaRe-Gruppen'
        }
        It 'ConvertTo-NeoIPCAntibioticCanonicalCode maps the migrated codes and passes others through' {
            ConvertTo-NeoIPCAntibioticCanonicalCode -Code 'J01AA08' | Should -BeExactly 'J01AA08_P'
            ConvertTo-NeoIPCAntibioticCanonicalCode -Code 'Cefoselis' | Should -BeExactly 'tmp_002'
            ConvertTo-NeoIPCAntibioticCanonicalCode -Code 'J01GB06' | Should -BeExactly 'J01GB06'
        }
        It 'Get-NeoIPCAntibioticSubstance fails loud on a duplicate id' {
            $dup = Join-Path $TestDrive 'dup.csv'
            @('id,atc_code,name,atc_group,aware_category', 'J01AA01,J01AA01,A,J01AA,Watch', 'J01AA01,J01AA01,B,J01AA,Watch') | Set-TestFileContent -LiteralPath $dup -Encoding utf8NoBOM
            { Get-NeoIPCAntibioticSubstance -Path $dup } | Should -Throw '*Duplicate*'
        }
        It 'Test-NeoIPCMetadataGeneratedExcluded excludes antibiotic option groups + group-sets, spares others' {
            $gk = Get-NeoIPCMetadataGeneratedKeys -Package (New-AbxExport)
            (Test-NeoIPCMetadataGeneratedExcluded -Type 'optionGroups' -Object ([ordered]@{ code = 'J01AA' }) -GeneratedKeys $gk) | Should -BeTrue
            (Test-NeoIPCMetadataGeneratedExcluded -Type 'optionGroups' -Object ([ordered]@{ code = 'WHO_AWARE_WATCH' }) -GeneratedKeys $gk) | Should -BeTrue
            (Test-NeoIPCMetadataGeneratedExcluded -Type 'optionGroupSets' -Object ([ordered]@{ code = 'ATC5' }) -GeneratedKeys $gk) | Should -BeTrue
            (Test-NeoIPCMetadataGeneratedExcluded -Type 'optionGroupSets' -Object ([ordered]@{ code = 'WHO_AWARE' }) -GeneratedKeys $gk) | Should -BeTrue
            (Test-NeoIPCMetadataGeneratedExcluded -Type 'optionGroups' -Object ([ordered]@{ code = 'NEO_ORGANISM_GROUP' }) -GeneratedKeys $gk) | Should -BeFalse
        }
        It 'the code-rename map is exactly the four documented migrations (pins the gate''s SubstanceCodeMigration trust)' {
            $script:NeoIPCAntibioticCodeRename.Count | Should -Be 4
            $script:NeoIPCAntibioticCodeRename['J01AA08'] | Should -BeExactly 'J01AA08_P'
            $script:NeoIPCAntibioticCodeRename['J01XX01'] | Should -BeExactly 'J01XX01_P'
            $script:NeoIPCAntibioticCodeRename['Cefoselis'] | Should -BeExactly 'tmp_002'
            $script:NeoIPCAntibioticCodeRename['Micronomicin'] | Should -BeExactly 'tmp_001'
        }
        It 'option groups: localizes both ATC and AWaRe group names from the antibiotic catalogue' {
            $poDir = Join-Path $TestDrive 'abxpogrp'; New-Item -ItemType Directory -Path $poDir -Force | Out-Null
            @('msgid ""', 'msgstr ""', '', 'msgid "Tetracyclines"', 'msgstr "Tetrazykline"', '', 'msgid "AWaRe Watch"', 'msgstr "AWaRe Watch DE"') | Set-TestFileContent -LiteralPath (Join-Path $poDir 'antibiotics.de.po') -Encoding utf8NoBOM
            $os = New-NeoIPCAntimicrobialOptionSet -Path $script:abxCsv -ExistingPackage (New-AbxExport)
            $og = New-NeoIPCAntibioticOptionGroup -OptionSet $os -SubstancePath $script:abxCsv -GroupPath $script:abxGrpCsv -ExistingPackage (New-AbxExport) -PoDirectory $poDir
            @(@($og['optionGroups'] | Where-Object { $_['code'] -eq 'J01AA' })[0]['translations'] | Where-Object { $_['locale'] -eq 'de' })[0]['value'] | Should -BeExactly 'Tetrazykline'
            @(@($og['optionGroups'] | Where-Object { $_['code'] -eq 'WHO_AWARE_WATCH' })[0]['translations'] | Where-Object { $_['locale'] -eq 'de' })[0]['value'] | Should -BeExactly 'AWaRe Watch DE'
        }
        It 'option groups: localizes the full surface (shortName + description), not just the name' {
            $poDir = Join-Path $TestDrive 'abxpofull'; New-Item -ItemType Directory -Path $poDir -Force | Out-Null
            @('msgid ""', 'msgstr ""', '', 'msgid "Tetracyclines"', 'msgstr "Tetrazykline"', '', 'msgid "Tetracycline antibacterials."', 'msgstr "Tetrazyklin-Mittel."') | Set-TestFileContent -LiteralPath (Join-Path $poDir 'antibiotics.de.po') -Encoding utf8NoBOM
            $os = New-NeoIPCAntimicrobialOptionSet -Path $script:abxCsv -ExistingPackage (New-AbxExport)
            $og = New-NeoIPCAntibioticOptionGroup -OptionSet $os -SubstancePath $script:abxCsv -GroupPath $script:abxGrpCsv -ExistingPackage (New-AbxExport) -PoDirectory $poDir
            $de = @(@($og['optionGroups'] | Where-Object { $_['code'] -eq 'J01AA' })[0]['translations'] | Where-Object { $_['locale'] -eq 'de' })
            @($de | Where-Object { $_['property'] -eq 'NAME' })[0]['value'] | Should -BeExactly 'Tetrazykline'
            @($de | Where-Object { $_['property'] -eq 'SHORT_NAME' })[0]['value'] | Should -BeExactly 'Tetrazykline'
            @($de | Where-Object { $_['property'] -eq 'DESCRIPTION' })[0]['value'] | Should -BeExactly 'Tetrazyklin-Mittel.'
        }
        It 'reuses the deployed sharing onto the generated option set, group, and group-set' {
            $pkg = New-AbxExport
            $sh = [ordered]@{ owner = 'OwnerUser01'; external = $false; users = [ordered]@{}; userGroups = [ordered]@{}; public = 'rw------' }
            $pkg['optionSets'][0]['sharing'] = $sh
            @($pkg['optionGroups'] | Where-Object { $_['code'] -eq 'J01AA' })[0]['sharing'] = $sh
            @($pkg['optionGroupSets'] | Where-Object { $_['code'] -eq 'ATC5' })[0]['sharing'] = $sh
            $os = New-NeoIPCAntimicrobialOptionSet -Path $script:abxCsv -ExistingPackage $pkg
            $os['optionSets'][0]['sharing'] | Should -Not -BeNullOrEmpty
            $og = New-NeoIPCAntibioticOptionGroup -OptionSet $os -SubstancePath $script:abxCsv -GroupPath $script:abxGrpCsv -ExistingPackage $pkg
            @($og['optionGroups'] | Where-Object { $_['code'] -eq 'J01AA' })[0]['sharing'] | Should -Not -BeNullOrEmpty
            $ogs = New-NeoIPCAntibioticOptionGroupSet -OptionGroup $og -ExistingPackage $pkg
            @($ogs['optionGroupSets'] | Where-Object { $_['code'] -eq 'ATC5' })[0]['sharing'] | Should -Not -BeNullOrEmpty
        }
        It 'readers expose the optional uid column (present -> value; absent column -> empty)' {
            (@(Get-NeoIPCAntibioticSubstance -Path $script:abxCsv) | Where-Object { $_.Id -eq 'J01AA01' }).Uid | Should -BeExactly 'OptAbxAA011'
            (@(Get-NeoIPCAntibioticSubstance -Path $script:abxCsv) | Where-Object { $_.Id -eq 'J01AA08_O' }).Uid | Should -BeExactly ''
            (@(Get-NeoIPCAntibioticGroup -Path $script:abxGrpCsv) | Where-Object { $_.Code -eq 'J01AA' }).Uid | Should -BeExactly 'GrpAtcAA001'
            $noUid = Join-Path $TestDrive 'no-uid.csv'
            @('id,atc_code,name,atc_group,aware_category', 'J01AA01,J01AA01,A,J01AA,Watch') | Set-TestFileContent -LiteralPath $noUid -Encoding utf8NoBOM
            (@(Get-NeoIPCAntibioticSubstance -Path $noUid)[0]).Uid | Should -BeExactly ''
        }
        It 'generates the whole antibiotic domain from source alone (no -ExistingPackage; identity preserved, no sharing)' {
            $os = New-NeoIPCAntimicrobialOptionSet -Path $script:abxCsv -OptionSetUid 'OptSetAbx01'
            $os['optionSets'][0]['id'] | Should -BeExactly 'OptSetAbx01'
            $os['optionSets'][0].Contains('sharing') | Should -BeFalse
            @($os['options'] | Where-Object { $_['code'] -eq 'J01AA01' })[0]['id'] | Should -BeExactly 'OptAbxAA011'
            $og = New-NeoIPCAntibioticOptionGroup -OptionSet $os -SubstancePath $script:abxCsv -GroupPath $script:abxGrpCsv
            $j01aa = @($og['optionGroups'] | Where-Object { $_['code'] -eq 'J01AA' })[0]
            $j01aa['id'] | Should -BeExactly 'GrpAtcAA001'
            $j01aa.Contains('sharing') | Should -BeFalse
            $ogs = New-NeoIPCAntibioticOptionGroupSet -OptionGroup $og
            $atc5 = @($ogs['optionGroupSets'] | Where-Object { $_['code'] -eq 'ATC5' })[0]
            $atc5['id'] | Should -BeExactly $script:NeoIPCAntibioticGroupSet['ATC5'].Uid
            $atc5['optionSet']['id'] | Should -BeExactly 'OptSetAbx01'
        }
        It 'identity is SOURCE, not the export: a source uid that differs from the export option id wins' {
            # The export carries DIFFERENT well-formed UIDs for the option set + the deployed code J01AA01 — they must
            # be ignored for identity. Pins the guarantee against a future export-by-code identity fallback.
            $csv = Join-Path $TestDrive 'abx-divergent.csv'
            @('id,atc_code,name,atc_group,aware_category,uid', 'J01AA01,J01AA01,Demeclocycline,J01AA,Watch,srcAbxUID01') | Set-TestFileContent -LiteralPath $csv -Encoding utf8NoBOM
            $export = [ordered]@{
                optionSets = @([ordered]@{ id = 'osExpAbx011'; code = 'NEOIPC_ANTIMICROBIAL_SUBSTANCES'; valueType = 'TEXT' })
                options    = @([ordered]@{ id = 'expAbxUID01'; code = 'J01AA01'; optionSet = [ordered]@{ id = 'osExpAbx011' } })
            }
            $f = New-NeoIPCAntimicrobialOptionSet -Path $csv -OptionSetUid 'osSrcAbx011' -ExistingPackage $export
            $f['optionSets'][0]['id'] | Should -BeExactly 'osSrcAbx011'   # from -OptionSetUid (source)
            $f['optionSets'][0]['id'] | Should -Not -Be 'osExpAbx011'
            $opt = @($f['options'] | Where-Object { $_['code'] -eq 'J01AA01' })[0]
            $opt['id'] | Should -BeExactly 'srcAbxUID01'                   # from the source uid column
            $opt['id'] | Should -Not -Be 'expAbxUID01'                     # NOT the export option id, even though the code matches
        }
        It 'mints a group UID deterministically when the source uid is blank' {
            $grpBlank = Join-Path $TestDrive 'grp-blank-uid.csv'
            @('code,name,shortName,description,uid', 'J01AA,Tetracyclines,Tetra,x,', 'J01GB,Other aminoglycosides,Aminoglycosides,y,') | Set-TestFileContent -LiteralPath $grpBlank -Encoding utf8NoBOM
            $os = New-NeoIPCAntimicrobialOptionSet -Path $script:abxCsv -OptionSetUid 'OptSetAbx01'
            $og = New-NeoIPCAntibioticOptionGroup -OptionSet $os -SubstancePath $script:abxCsv -GroupPath $grpBlank
            @($og['optionGroups'] | Where-Object { $_['code'] -eq 'J01AA' })[0]['id'] | Should -BeExactly (New-NeoIPCMetadataUid -Type 'optionGroups' -NaturalKey 'J01AA')
        }
        It 'fails loud on a group UID collision across the generated groups' {
            $grpDup = Join-Path $TestDrive 'grp-dup-uid.csv'
            @('code,name,shortName,description,uid', 'J01AA,Tetracyclines,Tetra,x,SharedGrp01', 'J01GB,Other aminoglycosides,Amino,y,SharedGrp01') | Set-TestFileContent -LiteralPath $grpDup -Encoding utf8NoBOM
            $os = New-NeoIPCAntimicrobialOptionSet -Path $script:abxCsv -OptionSetUid 'OptSetAbx01'
            { New-NeoIPCAntibioticOptionGroup -OptionSet $os -SubstancePath $script:abxCsv -GroupPath $grpDup } | Should -Throw '*collision*'
        }
    }

    Describe 'Compare-NeoIPCGeneratedMetadata (antibiotic buckets)' {
        # The pathogen/substance generators are mocked EMPTY and the antibiotic generators mocked to a small
        # controlled domain, so the diff classifier produces only the antibiotic deltas — exercising each antibiotic
        # bucket (SubstanceCodeMigration / SubstanceNaming / SubstanceAddition / GroupMembership / GroupSetNormalisation
        # / OptionSetGrowth) and the Unclassified failure path for an UNDOCUMENTED code change.
        BeforeAll {
            function New-AbxDiffDeployed {
                [ordered]@{
                    optionSets      = @([ordered]@{ id = 'OptSetAbx01'; code = 'NEOIPC_ANTIMICROBIAL_SUBSTANCES'; valueType = 'TEXT'; options = @([ordered]@{ id = 'AbxOptRen01' }, [ordered]@{ id = 'AbxOptNam01' }) })
                    options         = @(
                        [ordered]@{ id = 'AbxOptRen01'; code = 'J01AA08'; name = 'Minocycline (i. v.)'; sortOrder = 1; optionSet = [ordered]@{ id = 'OptSetAbx01' } },
                        [ordered]@{ id = 'AbxOptNam01'; code = 'J01GB06'; name = 'Amikacin'; sortOrder = 2; optionSet = [ordered]@{ id = 'OptSetAbx01' } })
                    optionGroups    = @([ordered]@{ id = 'AbxGrpAA01'; code = 'J01AA'; name = 'Tetracyclines'; options = @([ordered]@{ id = 'AbxOptRen01' }) })
                    optionGroupSets = @([ordered]@{ id = 'AbxSetAtc1'; code = 'ATC5'; optionGroups = @([ordered]@{ id = 'AbxGrpAA01' }, [ordered]@{ id = 'AbxGrpZZ01' }) })
                }
            }
        }
        BeforeEach {
            Mock New-NeoIPCPathogenOptionSet { [ordered]@{ optionSets = @(); options = @() } }
            Mock New-NeoIPCPathogenDataElement { [ordered]@{ dataElements = @() } }
            Mock New-NeoIPCSubstanceDataElement { [ordered]@{ dataElements = @() } }
            Mock New-NeoIPCPathogenVariable { [ordered]@{ programRuleVariables = @() } }
            Mock New-NeoIPCPathogenFieldGatingVariable { [ordered]@{ programRuleVariables = @() } }
            Mock New-NeoIPCSubstanceVariable { [ordered]@{ programRuleVariables = @() } }
            Mock New-NeoIPCPathogenRule { [ordered]@{ programRules = @(); programRuleActions = @() } }
            Mock New-NeoIPCPathogenFieldGatingRule { [ordered]@{ programRules = @(); programRuleActions = @() } }
            Mock New-NeoIPCSubstanceRule { [ordered]@{ programRules = @(); programRuleActions = @() } }
            Mock New-NeoIPCPathogenVirusVariable { [ordered]@{ programRuleVariables = @() } }
            Mock New-NeoIPCPathogenVirusRule { [ordered]@{ programRules = @(); programRuleActions = @() } }
            Mock New-NeoIPCAntimicrobialOptionSet { [ordered]@{
                    optionSets = @([ordered]@{ id = 'OptSetAbx01'; code = 'NEOIPC_ANTIMICROBIAL_SUBSTANCES'; valueType = 'TEXT'; options = @([ordered]@{ id = 'AbxOptRen01' }, [ordered]@{ id = 'AbxOptNam01' }, [ordered]@{ id = 'AbxOptAdd01' }) })
                    options    = @(
                        [ordered]@{ id = 'AbxOptRen01'; code = 'J01AA08_P'; name = 'Minocycline (i. v.)'; sortOrder = 1; optionSet = [ordered]@{ id = 'OptSetAbx01' } },
                        [ordered]@{ id = 'AbxOptNam01'; code = 'J01GB06'; name = 'Amikacin renamed'; sortOrder = 2; optionSet = [ordered]@{ id = 'OptSetAbx01' } },
                        [ordered]@{ id = 'AbxOptAdd01'; code = 'J01AA08_O'; name = 'Minocycline (oral)'; sortOrder = 3; optionSet = [ordered]@{ id = 'OptSetAbx01' } }) } }
            Mock New-NeoIPCAntibioticOptionGroup { [ordered]@{ optionGroups = @([ordered]@{ id = 'AbxGrpAA01'; code = 'J01AA'; name = 'Tetracyclines'; options = @([ordered]@{ id = 'AbxOptRen01' }, [ordered]@{ id = 'AbxOptAdd01' }) }) } }
            Mock New-NeoIPCAntibioticOptionGroupSet { [ordered]@{ optionGroupSets = @([ordered]@{ id = 'AbxSetAtc1'; code = 'ATC5'; optionGroups = @([ordered]@{ id = 'AbxGrpZZ01' }, [ordered]@{ id = 'AbxGrpAA01' }) }) } }
        }
        It 'classifies every antibiotic delta into its bucket and reports nothing Unclassified' {
            $r = @(Compare-NeoIPCGeneratedMetadata -ExistingPackage (New-AbxDiffDeployed))
            function HasC($type, $kind, $class) { @($r | Where-Object { $_.Type -eq $type -and $_.Kind -eq $kind -and $_.Class -eq $class }).Count }
            (HasC 'optionSets' 'Changed' 'OptionSetGrowth') | Should -BeGreaterThan 0
            (HasC 'options' 'Changed' 'SubstanceCodeMigration') | Should -BeGreaterThan 0
            (HasC 'options' 'Changed' 'SubstanceNaming') | Should -BeGreaterThan 0
            (HasC 'options' 'Added' 'SubstanceAddition') | Should -BeGreaterThan 0
            (HasC 'optionGroups' 'Changed' 'GroupMembership') | Should -BeGreaterThan 0
            (HasC 'optionGroupSets' 'Changed' 'GroupSetNormalisation') | Should -BeGreaterThan 0
            @($r | Where-Object { $_.Class -eq 'Unclassified' }).Count | Should -Be 0
        }
        It 'classifies a generated option by its option set UID case-exactly (pathogen twin of the antibiotic set is no antibiotic option)' {
            # Which generated set owns an option is a UID question (typedEquals,
            # BaseIdentifiableObject.java:547-548): a pathogen set whose UID differs from the antibiotic set's
            # only in case is a different set, so a name change on its option is the pathogen rename bucket, not
            # the antibiotic one. A case-insensitive comparison of the generated option's owner to the antibiotic
            # set id files it under the wrong bucket and the gate reads the diff through the wrong rules.
            Mock New-NeoIPCPathogenOptionSet { [ordered]@{
                    optionSets = @([ordered]@{ id = 'optsetabx01'; code = 'NEOIPC_PATHOGENS'; valueType = 'INTEGER_ZERO_OR_POSITIVE' })
                    options    = @([ordered]@{ id = 'PathTwinn01'; code = '77'; name = 'Twin-set organism'; sortOrder = 1; optionSet = [ordered]@{ id = 'optsetabx01' } }) } }
            $dep = New-AbxDiffDeployed
            $dep['optionSets'] = @($dep['optionSets']) + @([ordered]@{ id = 'optsetabx01'; code = 'NEOIPC_PATHOGENS'; valueType = 'INTEGER_ZERO_OR_POSITIVE' })
            $dep['options'] = @($dep['options']) + @([ordered]@{ id = 'PathTwinn01'; code = '77'; name = 'Original name'; sortOrder = 1; optionSet = [ordered]@{ id = 'optsetabx01' } })
            $genResult = Compare-NeoIPCGeneratedMetadata -ExistingPackage $dep
            $r = @($genResult)
            $e = @($r | Where-Object { $_.Type -eq 'options' -and $_.Id -eq 'PathTwinn01' })
            $e.Count | Should -Be 1
            $e[0].Class | Should -BeExactly 'TaxonomicNaming'
        }
        It 'flags an UNDOCUMENTED antibiotic code change as Unclassified (not a benign SubstanceCodeMigration)' {
            Mock New-NeoIPCAntimicrobialOptionSet { [ordered]@{
                    optionSets = @([ordered]@{ id = 'OptSetAbx01'; code = 'NEOIPC_ANTIMICROBIAL_SUBSTANCES'; valueType = 'TEXT'; options = @([ordered]@{ id = 'AbxOptRen01' }, [ordered]@{ id = 'AbxOptNam01' }) })
                    options    = @(
                        [ordered]@{ id = 'AbxOptRen01'; code = 'J01ZZ99'; name = 'Minocycline (i. v.)'; sortOrder = 1; optionSet = [ordered]@{ id = 'OptSetAbx01' } },
                        [ordered]@{ id = 'AbxOptNam01'; code = 'J01GB06'; name = 'Amikacin'; sortOrder = 2; optionSet = [ordered]@{ id = 'OptSetAbx01' } }) } }
            $r = @(Compare-NeoIPCGeneratedMetadata -ExistingPackage (New-AbxDiffDeployed))
            @($r | Where-Object { $_.Id -eq 'AbxOptRen01' -and $_.Kind -eq 'Changed' -and $_.Class -eq 'Unclassified' }).Count | Should -Be 1
        }
    }

    Describe 'Compare-NeoIPCGeneratedMetadata (classified-diff validation gate)' {
        # The nine generators are MOCKED to return small controlled fragments; the deployed package uses REAL
        # generated-family codes/names (slot-1 BSI + the retired aggregate) so the real Get-NeoIPCMetadataGeneratedKeys
        # scopes them in-family. This exercises the diff + classification (every bucket + the Unclassified failure
        # path) without a full pathogen-machinery fixture or a real export.
        BeforeAll {
            function New-DiffDeployed {
                [ordered]@{
                    optionSets   = @([ordered]@{ id = 'osP'; code = 'NEOIPC_PATHOGENS'; version = 1 })
                    options      = @([ordered]@{ id = 'optA'; code = '0'; name = 'Acinetobacter sp'; sortOrder = 1; optionSet = [ordered]@{ id = 'osP' } })
                    dataElements = @(
                        [ordered]@{ id = 'deP1'; code = 'NEOIPC_BSI_PATHOGEN_1'; name = 'Organism 1'; valueType = 'INTEGER_ZERO_OR_POSITIVE' },
                        [ordered]@{ id = 'deSrc'; code = 'NEOIPC_BSI_PATHOGEN_1_SOURCE'; name = 'src'; valueType = 'INTEGER_POSITIVE' }
                    )
                    programRuleVariables = @()
                    programRules = @(
                        [ordered]@{ id = 'ruleAgg'; name = 'NeoIPC HAP - set pathogen attribute variables' },
                        [ordered]@{ id = 'ruleWS'; name = 'NeoIPC BSI Pathogen 1 - when set'; programRuleActions = @([ordered]@{ id = 'actWSsrc' }, [ordered]@{ id = 'actNoPos' }) }
                    )
                    programRuleActions = @(
                        [ordered]@{ id = 'actAgg'; programRule = [ordered]@{ id = 'ruleAgg' }; programRuleActionType = 'ASSIGN' },
                        [ordered]@{ id = 'actWSsrc'; programRule = [ordered]@{ id = 'ruleWS' }; programRuleActionType = 'SETMANDATORYFIELD'; dataElement = [ordered]@{ id = 'deSrc' } },
                        [ordered]@{ id = 'actNoPos'; programRule = [ordered]@{ id = 'ruleWS' }; programRuleActionType = 'HIDEFIELD'; dataElement = [ordered]@{ id = 'deNoPos' } }
                    )
                }
            }
        }
        BeforeEach {
            # Generated side: optA renamed (TaxonomicNaming) + optNEW added; osP version bump; deP1 renamed
            # (DataElementNormalisation), deSrc unchanged; ruleSet added (+ its action); ruleWS reproduced but with
            # only the SOURCE action (so deployed actNoPos -> HandAuthoredAction, the aggregate -> Superseded).
            Mock New-NeoIPCPathogenOptionSet { [ordered]@{ optionSets = @([ordered]@{ id = 'osP'; code = 'NEOIPC_PATHOGENS'; version = 2 }); options = @([ordered]@{ id = 'optA'; code = '0'; name = 'Acinetobacter'; sortOrder = 1; optionSet = [ordered]@{ id = 'osP' } }, [ordered]@{ id = 'optNEW'; code = '999'; name = 'New organism'; sortOrder = 2; optionSet = [ordered]@{ id = 'osP' } }) } }
            Mock New-NeoIPCPathogenDataElement { [ordered]@{ dataElements = @([ordered]@{ id = 'deP1'; code = 'NEOIPC_BSI_PATHOGEN_1'; name = 'Organism 1 renamed'; valueType = 'INTEGER_ZERO_OR_POSITIVE' }, [ordered]@{ id = 'deSrc'; code = 'NEOIPC_BSI_PATHOGEN_1_SOURCE'; name = 'src'; valueType = 'INTEGER_POSITIVE' }) } }
            Mock New-NeoIPCSubstanceDataElement { [ordered]@{ dataElements = @() } }
            Mock New-NeoIPCPathogenVariable { [ordered]@{ programRuleVariables = @() } }
            Mock New-NeoIPCPathogenFieldGatingVariable { [ordered]@{ programRuleVariables = @() } }
            Mock New-NeoIPCSubstanceVariable { [ordered]@{ programRuleVariables = @() } }
            Mock New-NeoIPCPathogenRule { [ordered]@{ programRules = @([ordered]@{ id = 'ruleSet'; name = 'NeoIPC BSI Pathogen 1 - set 3GCR'; programRuleActions = @([ordered]@{ id = 'actSet' }) }); programRuleActions = @([ordered]@{ id = 'actSet'; programRule = [ordered]@{ id = 'ruleSet' }; programRuleActionType = 'ASSIGN'; data = 'enum' }) } }
            Mock New-NeoIPCPathogenFieldGatingRule { [ordered]@{ programRules = @([ordered]@{ id = 'ruleWS'; name = 'NeoIPC BSI Pathogen 1 - when set'; programRuleActions = @([ordered]@{ id = 'actWSsrc' }) }); programRuleActions = @([ordered]@{ id = 'actWSsrc'; programRule = [ordered]@{ id = 'ruleWS' }; programRuleActionType = 'SETMANDATORYFIELD'; dataElement = [ordered]@{ id = 'deSrc' } }) } }
            Mock New-NeoIPCSubstanceRule { [ordered]@{ programRules = @(); programRuleActions = @() } }
            Mock New-NeoIPCPathogenVirusVariable { [ordered]@{ programRuleVariables = @() } }
            Mock New-NeoIPCPathogenVirusRule { [ordered]@{ programRules = @(); programRuleActions = @() } }
            # Antibiotic generators mocked empty: this Describe exercises the pathogen/substance classification.
            # The antibiotic buckets are exercised in the 'Compare-NeoIPCGeneratedMetadata (antibiotic buckets)' Describe.
            Mock New-NeoIPCAntimicrobialOptionSet { [ordered]@{ optionSets = @(); options = @() } }
            Mock New-NeoIPCAntibioticOptionGroup { [ordered]@{ optionGroups = @() } }
            Mock New-NeoIPCAntibioticOptionGroupSet { [ordered]@{ optionGroupSets = @() } }
        }
        It 'classifies every delta into its documented bucket and reports nothing Unclassified' {
            $r = @(Compare-NeoIPCGeneratedMetadata -ExistingPackage (New-DiffDeployed))
            function HasDelta($type, $kind, $class) { @($r | Where-Object { $_.Type -eq $type -and $_.Kind -eq $kind -and $_.Class -eq $class }).Count }
            (HasDelta 'optionSets' 'Changed' 'OptionSetGrowth') | Should -BeGreaterThan 0
            (HasDelta 'options' 'Changed' 'TaxonomicNaming') | Should -BeGreaterThan 0
            (HasDelta 'options' 'Added' 'TaxonomicAddition') | Should -BeGreaterThan 0
            (HasDelta 'dataElements' 'Changed' 'DataElementNormalisation') | Should -BeGreaterThan 0
            (HasDelta 'programRules' 'Removed' 'SupersededAggregate') | Should -BeGreaterThan 0
            (HasDelta 'programRules' 'Added' 'CoverageAddition') | Should -BeGreaterThan 0
            (HasDelta 'programRuleActions' 'Removed' 'HandAuthoredAction') | Should -BeGreaterThan 0
            (HasDelta 'programRuleActions' 'Added' 'CoverageAddition') | Should -BeGreaterThan 0
            @($r | Where-Object { $_.Class -eq 'Unclassified' }).Count | Should -Be 0
        }
        It 'classifies a removed rule whose name is a case twin of the retired name as SupersededAggregate' {
            # The gate classifies removed rules by name against the retired set, and that set matches ignoring
            # case (E4057: the instance takes the other spelling as the same rule), so a deployed aggregate
            # spelled in another case supersedes exactly like the exact spelling. A case-sensitive (Ordinal)
            # match would drop it into Unclassified and fail the gate on a legitimate deployment.
            $dep = New-DiffDeployed
            (@($dep['programRules']) | Where-Object { [string]$_['id'] -eq 'ruleAgg' })['name'] = 'NEOIPC hap - SET PATHOGEN attribute VARIABLES'
            $r = @(Compare-NeoIPCGeneratedMetadata -ExistingPackage $dep)
            @($r | Where-Object { $_.Type -eq 'programRules' -and $_.Kind -eq 'Removed' -and $_.Id -eq 'ruleAgg' -and $_.Class -eq 'SupersededAggregate' }).Count | Should -Be 1
            @($r | Where-Object { $_.Type -eq 'programRuleActions' -and $_.Kind -eq 'Removed' -and $_.Id -eq 'actAgg' -and $_.Class -eq 'SupersededAggregate' }).Count | Should -Be 1
            @($r | Where-Object { $_.Class -eq 'Unclassified' }).Count | Should -Be 0
        }
        It 'classifies a generated rule that authors a code the pre-code export lacks as CodeAuthoring, not Unclassified' {
            # Guards step 6: once the generators mint codes, a `code` the pre-code deployed export lacks must classify
            # as its own CodeAuthoring bucket, NOT vanish into RuleNormalisation or trip Unclassified. Reproduce ruleWS
            # with a code added; the deployed ruleWS carries none.
            Mock New-NeoIPCPathogenFieldGatingRule { [ordered]@{ programRules = @([ordered]@{ id = 'ruleWS'; code = 'NEOIPC_BSI_AGENT_1_IF_SET'; name = 'NeoIPC BSI Pathogen 1 - when set'; programRuleActions = @([ordered]@{ id = 'actWSsrc' }) }); programRuleActions = @([ordered]@{ id = 'actWSsrc'; programRule = [ordered]@{ id = 'ruleWS' }; programRuleActionType = 'SETMANDATORYFIELD'; dataElement = [ordered]@{ id = 'deSrc' } }) } }
            $r = @(Compare-NeoIPCGeneratedMetadata -ExistingPackage (New-DiffDeployed))
            # Exactly one programRules delta is CodeAuthoring, and `code` is the field that drove it (not a
            # normalization class, not Unclassified).
            @($r | Where-Object { $_.Type -eq 'programRules' -and $_.Class -eq 'CodeAuthoring' -and (($_.DiffFields -split ',') -contains 'code') }).Count | Should -Be 1
            @($r | Where-Object { $_.Class -eq 'Unclassified' }).Count | Should -Be 0
        }
        It 'flags an unexpected data-element field change (valueType) as Unclassified — the gate failure path' {
            Mock New-NeoIPCPathogenDataElement { [ordered]@{ dataElements = @([ordered]@{ id = 'deP1'; code = 'NEOIPC_BSI_PATHOGEN_1'; name = 'Organism 1'; valueType = 'TEXT' }, [ordered]@{ id = 'deSrc'; code = 'NEOIPC_BSI_PATHOGEN_1_SOURCE'; name = 'src'; valueType = 'INTEGER_POSITIVE' }) } }
            $r = @(Compare-NeoIPCGeneratedMetadata -ExistingPackage (New-DiffDeployed))
            @($r | Where-Object { $_.Id -eq 'deP1' -and $_.Kind -eq 'Changed' -and $_.Class -eq 'Unclassified' }).Count | Should -Be 1
        }
        It 'flags an unexpected in-family rule removal (not the retired aggregate) as Unclassified' {
            Mock New-NeoIPCPathogenFieldGatingRule { [ordered]@{ programRules = @(); programRuleActions = @() } }   # ruleWS no longer reproduced
            $r = @(Compare-NeoIPCGeneratedMetadata -ExistingPackage (New-DiffDeployed))
            @($r | Where-Object { $_.Id -eq 'ruleWS' -and $_.Kind -eq 'Removed' -and $_.Class -eq 'Unclassified' }).Count | Should -Be 1
        }
        It 'runs the family checks on empty generated key sets when the generators produce nothing' {
            # The gate's own key sets are HashSets built by New-NeoIPCDiffKeySet: emitted bare they arrive from
            # the pipeline enumerated — an empty set as $null — and the first family check then throws at a
            # method call on nothing. Enveloped, an empty set stays a set: the gate completes and classifies
            # the deployed side's removals.
            Mock New-NeoIPCPathogenOptionSet { [ordered]@{ optionSets = @(); options = @() } }
            Mock New-NeoIPCPathogenDataElement { [ordered]@{ dataElements = @() } }
            Mock New-NeoIPCPathogenRule { [ordered]@{ programRules = @(); programRuleActions = @() } }
            Mock New-NeoIPCPathogenFieldGatingRule { [ordered]@{ programRules = @(); programRuleActions = @() } }
            $r = @(Compare-NeoIPCGeneratedMetadata -ExistingPackage (New-DiffDeployed))
            @($r | Where-Object { $_.Type -eq 'programRules' -and $_.Kind -eq 'Removed' -and $_.Id -eq 'ruleAgg' }).Count | Should -Be 1
        }
    }

    Describe 'Antibiotic translation catalogue (po/antibiotics.*)' {
        BeforeAll {
            $script:tcDir = Join-Path $TestDrive 'abxtrans'
            New-Item -ItemType Directory -Path $script:tcDir -Force | Out-Null
            # Substances WITH the optional short_name/description columns (one populated, one not).
            $script:tcSub = Join-Path $script:tcDir 'NeoIPC-Antibiotics.csv'
            @('id,atc_code,name,atc_group,aware_category,short_name,description',
                'J01AA01,J01AA01,Demeclocycline,J01AA,Watch,,',
                'tmp_001,,Micronomicin,J01GB,Watch,Micron,A demo description.') | Set-TestFileContent -LiteralPath $script:tcSub -Encoding utf8NoBOM
            $script:tcGrp = Join-Path $script:tcDir 'NeoIPC-Antibiotic-Groups.csv'
            @('code,name,shortName,description',
                'J01AA,Tetracyclines,Tetracyclines,Tetracycline antibacterials.',
                'J01GB,Other aminoglycosides,Aminoglycosides,') | Set-TestFileContent -LiteralPath $script:tcGrp -Encoding utf8NoBOM
            $script:tcAware = Join-Path $script:tcDir 'NeoIPC-Antibiotic-AWaRe-Groups.csv'
            @('code,category,name,shortName,description',
                'WHO_AWARE_ACCESS,Access,AWaRe Access,AWaRe A,Access desc.',
                'WHO_AWARE_WATCH,Watch,AWaRe Watch,AWaRe W,Watch desc.',
                'WHO_AWARE_RESERVE,Reserve,AWaRe Reserve,AWaRe R,Reserve desc.') | Set-TestFileContent -LiteralPath $script:tcAware -Encoding utf8NoBOM
            $script:tcList = Join-Path $script:tcDir 'ListElements.csv'
            @('id,value', 'substance,Substance', 'atc_code,ATC-Code') | Set-TestFileContent -LiteralPath $script:tcList -Encoding utf8NoBOM
        }

        It 'Get-NeoIPCAntibioticSubstance carries optional short_name/description when present' {
            $s = @(Get-NeoIPCAntibioticSubstance -Path $script:tcSub)
            $m = @($s | Where-Object { $_.Id -eq 'tmp_001' })[0]
            $m.ShortName | Should -BeExactly 'Micron'
            $m.Description | Should -BeExactly 'A demo description.'
            @($s | Where-Object { $_.Id -eq 'J01AA01' })[0].Description | Should -BeExactly ''
        }
        It 'Get-NeoIPCAntibioticSubstance defaults optional fields to empty when the columns are absent' {
            $p = Join-Path $TestDrive 'nocols.csv'
            @('id,atc_code,name,atc_group,aware_category', 'J01AA01,J01AA01,Demeclocycline,J01AA,Watch') | Set-TestFileContent -LiteralPath $p -Encoding utf8NoBOM
            $s = @(Get-NeoIPCAntibioticSubstance -Path $p)[0]
            $s.ShortName | Should -BeExactly ''
            $s.FormName | Should -BeExactly ''
            $s.Description | Should -BeExactly ''
        }
        It 'Get-NeoIPCAntibioticTranslatableValues keeps name always + only non-empty optionals, in field order' {
            (Get-NeoIPCAntibioticTranslatableValues -Name 'N' -ShortName '' -FormName $null -Description 'D').Keys | Should -Be @('name', 'description')
            (Get-NeoIPCAntibioticTranslatableValues -Name 'N' -ShortName 'S' -FormName 'F' -Description 'D').Keys | Should -Be @('name', 'shortName', 'formName', 'description')
        }
        It 'Get-NeoIPCAntibioticAwareGroup reads the groups with category + content, fails loud on a bad category' {
            $a = @(Get-NeoIPCAntibioticAwareGroup -Path $script:tcAware)
            $a.Count | Should -Be 3
            @($a | Where-Object { $_.Code -eq 'WHO_AWARE_WATCH' })[0].Category | Should -BeExactly 'Watch'
            $bad = Join-Path $TestDrive 'badaware.csv'
            @('code,category,name,shortName,description', 'WHO_AWARE_X,Nonsense,X,X,X') | Set-TestFileContent -LiteralPath $bad -Encoding utf8NoBOM
            { Get-NeoIPCAntibioticAwareGroup -Path $bad } | Should -Throw '*category*'
        }
        It 'Add-NeoIPCAntibioticTranslations emits one entry per locale per non-empty differing field' {
            $de = [System.Collections.Hashtable]::new([System.StringComparer]::Ordinal)
            $de['Carbapenems'] = 'Carbapeneme'; $de['A group desc'] = 'Gruppenbeschreibung'
            $maps = [System.Collections.Generic.List[object]]::new()
            $maps.Add([pscustomobject]@{ Locale = 'de'; Map = $de })
            $fields = [ordered]@{ name = 'Carbapenems'; shortName = 'Carbapenems'; description = 'A group desc' }
            $obj = Add-NeoIPCAntibioticTranslations -Object ([ordered]@{ id = 'g1' }) -EnglishValue $fields -LocaleMaps $maps
            $t = @($obj['translations'])
            @($t | Where-Object { $_.property -eq 'NAME' })[0].value | Should -BeExactly 'Carbapeneme'
            @($t | Where-Object { $_.property -eq 'SHORT_NAME' })[0].value | Should -BeExactly 'Carbapeneme'
            @($t | Where-Object { $_.property -eq 'DESCRIPTION' })[0].value | Should -BeExactly 'Gruppenbeschreibung'
        }
        It 'Add-NeoIPCAntibioticTranslations skips empty/identical fields and is a no-op without locale maps' {
            $m = [System.Collections.Hashtable]::new([System.StringComparer]::Ordinal); $m['Name'] = 'Name'   # identical -> no translation
            $maps = [System.Collections.Generic.List[object]]::new(); $maps.Add([pscustomobject]@{ Locale = 'de'; Map = $m })
            (Add-NeoIPCAntibioticTranslations -Object ([ordered]@{ id = 'x' }) -EnglishValue ([ordered]@{ name = 'Name'; description = '' }) -LocaleMaps $maps).Contains('translations') | Should -BeFalse
            (Add-NeoIPCAntibioticTranslations -Object ([ordered]@{ id = 'y' }) -EnglishValue ([ordered]@{ name = 'Z' }) -LocaleMaps ([System.Collections.Generic.List[object]]::new())).Contains('translations') | Should -BeFalse
        }
        It 'ConvertTo-NeoIPCAntibioticPoField renders single-line and splits multi-line at newlines' {
            (ConvertTo-NeoIPCAntibioticPoField -Keyword 'msgid' -Value 'Hello').Trim() | Should -BeExactly 'msgid "Hello"'
            $ml = ConvertTo-NeoIPCAntibioticPoField -Keyword 'msgid' -Value "a`nb"
            $ml | Should -Match '(?m)^msgid ""'
            $ml | Should -Match '(?m)^"a\\n"'
            $ml | Should -Match '(?m)^"b"'
        }
        It 'Write/Read-NeoIPCAntibioticPoText round-trips entries incl. fuzzy + multi-line, skipping the header' {
            $entries = [System.Collections.Generic.List[object]]::new()
            $entries.Add([ordered]@{ Msgid = 'Simple'; Msgstr = 'Einfach'; Fuzzy = $false })
            $entries.Add([ordered]@{ Msgid = "multi`nline"; Msgstr = ''; Fuzzy = $true })
            $text = Write-NeoIPCAntibioticPoText -Entry $entries -Locale 'de'
            $text | Should -Match '(?m)^"Language: de\\n"'
            $parsed = Read-NeoIPCAntibioticPoText -Text $text
            $parsed.Count | Should -Be 2
            @($parsed | Where-Object { $_.Msgid -eq 'Simple' })[0].Msgstr | Should -BeExactly 'Einfach'
            $mlEntry = @($parsed | Where-Object { $_.Msgid -eq "multi`nline" })[0]
            $mlEntry | Should -Not -BeNullOrEmpty
            $mlEntry.Fuzzy | Should -BeTrue
        }
        It 'Merge-NeoIPCAntibioticPoEntry preserves msgstr by msgid, drops obsolete, adds new empty' {
            $existing = [System.Collections.Generic.List[object]]::new()
            $existing.Add([ordered]@{ Msgid = 'Keep'; Msgstr = 'Behalten'; Fuzzy = $false })
            $existing.Add([ordered]@{ Msgid = 'Gone'; Msgstr = 'Weg'; Fuzzy = $false })
            $src = [System.Collections.Generic.List[string]]::new(); $src.Add('Keep'); $src.Add('New')
            $merged = Merge-NeoIPCAntibioticPoEntry -SourceMsgid $src -Existing $existing
            @($merged | ForEach-Object { $_.Msgid }) | Should -Be @('Keep', 'New')
            @($merged | Where-Object { $_.Msgid -eq 'Keep' })[0].Msgstr | Should -BeExactly 'Behalten'
            @($merged | Where-Object { $_.Msgid -eq 'New' })[0].Msgstr | Should -BeExactly ''
        }
        It 'Get-NeoIPCAntibioticTranslationString collects the full surface, de-duplicated' {
            $strings = Get-NeoIPCAntibioticTranslationString -SubstancePath $script:tcSub -GroupPath $script:tcGrp -AwareGroupPath $script:tcAware -ListElementsPath $script:tcList
            $strings | Should -Contain 'Demeclocycline'                  # substance name
            $strings | Should -Contain 'A demo description.'             # substance description (optional col)
            $strings | Should -Contain 'Tetracycline antibacterials.'    # ATC group description
            $strings | Should -Contain 'AWaRe Watch'                     # AWaRe group name
            $strings | Should -Contain 'Watch desc.'                     # AWaRe group description
            $strings | Should -Contain 'Substance'                       # printed-list UI label
            $strings | Should -Contain 'ATC-5 Groups'                    # group-set name (structural constant)
            @($strings | Where-Object { $_ -ceq 'Tetracyclines' }).Count | Should -Be 1   # name == shortName -> one entry
        }
        It 'Export-NeoIPCAntibioticTranslation writes the .pot and msgmerge-updates an existing .po' {
            $poDir = Join-Path $TestDrive 'exportpo'; New-Item -ItemType Directory -Path $poDir -Force | Out-Null
            @('msgid ""', 'msgstr ""', '', 'msgid "Demeclocycline"', 'msgstr "Demeclocyclin"', '', 'msgid "Obsolete term"', 'msgstr "Veraltet"') | Set-TestFileContent -LiteralPath (Join-Path $poDir 'antibiotics.de.po') -Encoding utf8NoBOM
            $r = Export-NeoIPCAntibioticTranslation -SubstancePath $script:tcSub -GroupPath $script:tcGrp -AwareGroupPath $script:tcAware -ListElementsPath $script:tcList -PoDirectory $poDir
            Test-Path (Join-Path $poDir 'antibiotics.pot') | Should -BeTrue
            $r.UpdatedLocales | Should -Contain 'de'
            $de = Read-NeoIPCAntibioticPoText -Text (Get-Content -LiteralPath (Join-Path $poDir 'antibiotics.de.po') -Raw)
            @($de | Where-Object { $_.Msgid -eq 'Demeclocycline' })[0].Msgstr | Should -BeExactly 'Demeclocyclin'   # preserved
            @($de | Where-Object { $_.Msgid -eq 'Obsolete term' }).Count | Should -Be 0                              # dropped
            $pot = Read-NeoIPCAntibioticPoText -Text (Get-Content -LiteralPath (Join-Path $poDir 'antibiotics.pot') -Raw)
            @($pot | Where-Object { $_.Msgstr -ne '' }).Count | Should -Be 0                                          # template: all empty
        }
        It 'Export-NeoIPCAntibioticTranslation creates no new locales (only updates existing .po)' {
            $poDir = Join-Path $TestDrive 'exportpo2'; New-Item -ItemType Directory -Path $poDir -Force | Out-Null
            Export-NeoIPCAntibioticTranslation -SubstancePath $script:tcSub -GroupPath $script:tcGrp -AwareGroupPath $script:tcAware -ListElementsPath $script:tcList -PoDirectory $poDir | Out-Null
            Test-Path (Join-Path $poDir 'antibiotics.pot') | Should -BeTrue
            @(Get-ChildItem -Path $poDir -Filter 'antibiotics.*.po').Count | Should -Be 0
        }
    }

    Describe 'Reconcile mode (Update-NeoIPCMetadataDirectory)' {
        BeforeEach {
            # A directory with committed-style files: authored org units (must never be re-emitted from the export),
            # a config CSV, and an authored sharing.yaml. The heavy engine is mocked; only the orchestration is tested.
            $script:rcDir = Join-Path $TestDrive ('rc-dir-' + [System.IO.Path]::GetRandomFileName())
            New-Item -ItemType Directory -Path $script:rcDir -Force | Out-Null
            Set-TestFileContent -LiteralPath (Join-Path $script:rcDir 'organisationUnits.csv') -Value "id,code,name`nOUaaaaaaaa1,AT,Austria" -NoNewline
            Set-TestFileContent -LiteralPath (Join-Path $script:rcDir 'dataElements.csv') -Value "id,code,name`nDEaaaaaaaa1,OLD_DE,Old" -NoNewline
            Set-TestFileContent -LiteralPath (Join-Path $script:rcDir 'sharing.yaml') -Value "PUBLIC_RW:`n  public: `"rw------`"" -NoNewline
            # Tiny export the cmdlet parses for the template-presence check; includes a template (present case).
            $script:rcExport = Join-Path $TestDrive ('rc-exp-' + [System.IO.Path]::GetRandomFileName() + '.json')
            Set-TestFileContent -LiteralPath $script:rcExport -Value '{ "dataElements": [ { "id": "DEaaaaaaaa1", "code": "OLD_DE", "name": "Old" } ], "programNotificationTemplates": [ { "id": "PNTaaaaaaa1", "name": "T" } ] }'

            Mock ConvertTo-NeoIPCMetadataJson { '{}' }                       # the directory's "current" package (core diff is mocked, so content is irrelevant)
            Mock Compare-NeoIPCMetadataCore {
                @(
                    [pscustomobject]@{ Type = 'dataElements'; Id = 'DEnewwwwww1'; Kind = 'Added' }
                    [pscustomobject]@{ Type = 'indicatorTypes'; Id = 'ITaaaaaaaa1'; Kind = 'Added' }
                    [pscustomobject]@{ Type = 'organisationUnits'; Id = 'OUbbbbbbbb2'; Kind = 'Added' }   # authored -> report-only
                )
            }
            Mock Compare-NeoIPCGeneratedMetadata {
                # Returned as ONE protected collection (unary-comma), like the real cmdlet — so this also locks the
                # @()-enumeration: the report must count these as 3 (2 classified + 1 Unclassified), not 1.
                $l = [System.Collections.Generic.List[object]]::new()
                $l.Add([pscustomobject]@{ Type = 'options'; Kind = 'Changed'; Id = 'o1'; Key = '1'; Class = 'TaxonomicNaming' })
                $l.Add([pscustomobject]@{ Type = 'programRuleActions'; Kind = 'Removed'; Id = 'a1'; Key = ''; Class = 'HandAuthoredAction' })
                $l.Add([pscustomobject]@{ Type = 'dataElements'; Kind = 'Added'; Id = 'd9'; Key = 'X'; Class = 'Unclassified' })
                , $l
            }
            Mock Export-NeoIPCMetadataTranslation { }
            Mock ConvertFrom-NeoIPCMetadataJson {
                # Simulate the re-emit into the temp dir: the affected config CSVs PLUS an anonymized org-units CSV
                # (which the cmdlet must NOT copy back, because organisationUnits is authored / report-only).
                Set-TestFileContent -LiteralPath (Join-Path $OutputDirectory 'dataElements.csv') -Value "id,code,name`nDEnewwwwww1,NEW_DE,New" -NoNewline
                Set-TestFileContent -LiteralPath (Join-Path $OutputDirectory 'indicatorTypes.csv') -Value "id,name`nITaaaaaaaa1,Number" -NoNewline
                Set-TestFileContent -LiteralPath (Join-Path $OutputDirectory 'organisationUnits.csv') -Value "id,code,name`nOUanon00001,," -NoNewline
            }
            # The SCOPED incoming. The config diff / generated diff are mocked, so the scope content is irrelevant —
            # an empty package keeps Get-NeoIPCMetadataScopedConfig from running the real closure on the tiny export.
            Mock Get-NeoIPCMetadataScopedConfig { [ordered]@{} }
            # The git safety net has its own (real-git) tests below; the orchestration tests skip it.
            Mock Assert-NeoIPCReconcileGitClean { }
        }

        It 'report-only by default: classifies the drift and writes nothing' {
            $r = Update-NeoIPCMetadataDirectory -ExportPath $script:rcExport -MetadataDirectory $script:rcDir -WarningAction SilentlyContinue
            $r.Applied | Should -BeFalse
            @($r.AutoWrite | ForEach-Object { $_.Type }) | Should -Contain 'dataElements'
            @($r.AutoWrite | ForEach-Object { $_.Type }) | Should -Contain 'indicatorTypes'
            @($r.AutoWrite | ForEach-Object { $_.Type }) | Should -Not -Contain 'organisationUnits'
            $r.AuthoredReportOnly | Should -Contain 'organisationUnits'
            (Get-Content -LiteralPath (Join-Path $script:rcDir 'dataElements.csv') -Raw) | Should -Match 'OLD_DE'   # untouched
            Should -Not -Invoke ConvertFrom-NeoIPCMetadataJson
            Should -Not -Invoke Export-NeoIPCMetadataTranslation
            Should -Invoke Get-NeoIPCMetadataScopedConfig                  # the diff is against the SCOPED package, never the raw export
            Should -Not -Invoke Assert-NeoIPCReconcileGitClean             # report-only never touches the git safety net
        }

        It 'enumerates the generated collection (the protected-list return), not a 1-element wrapper' {
            $r = Update-NeoIPCMetadataDirectory -ExportPath $script:rcExport -MetadataDirectory $script:rcDir -WarningAction SilentlyContinue
            (@($r.GeneratedReportOnly) | Measure-Object Count -Sum).Sum | Should -Be 2          # the 2 non-Unclassified deltas
            @($r.GeneratedReportOnly | Where-Object { $_.Class -eq 'HandAuthoredAction' }).Count | Should -Be 1
            $r.Unclassified.Count | Should -Be 1
            $r.Unclassified[0].Id | Should -BeExactly 'd9'
        }

        It 'surfaces Unclassified deltas as a warning' {
            Update-NeoIPCMetadataDirectory -ExportPath $script:rcExport -MetadataDirectory $script:rcDir -WarningVariable w -WarningAction SilentlyContinue | Out-Null
            @($w | Where-Object { $_ -match 'Unclassified' }).Count | Should -BeGreaterThan 0
        }

        It '-Apply row-merges the affected config CSVs (keeping existing rows), never organisationUnits, and refreshes the PO from the scoped package' {
            $poDir = Join-Path $TestDrive ('rc-po-' + [System.IO.Path]::GetRandomFileName())
            $r = Update-NeoIPCMetadataDirectory -ExportPath $script:rcExport -MetadataDirectory $script:rcDir -PoDirectory $poDir -Apply -WarningAction SilentlyContinue
            $r.Applied | Should -BeTrue
            $deCsv = (Get-Content -LiteralPath (Join-Path $script:rcDir 'dataElements.csv') -Raw)
            $deCsv | Should -Match 'NEW_DE'                                                                                # the Added row is merged in
            $deCsv | Should -Match 'OLD_DE'                                                                               # the directory's existing row is KEPT (row-merge, not whole-file replace)
            (Test-Path -LiteralPath (Join-Path $script:rcDir 'indicatorTypes.csv')) | Should -BeTrue                       # new type materialized
            (Get-Content -LiteralPath (Join-Path $script:rcDir 'organisationUnits.csv') -Raw) | Should -Match 'Austria'    # authored org units untouched
            (Get-Content -LiteralPath (Join-Path $script:rcDir 'organisationUnits.csv') -Raw) | Should -Not -Match 'OUanon00001'
            $r.PoUpdated | Should -BeTrue
            Should -Invoke Assert-NeoIPCReconcileGitClean -Times 1                                                         # -Apply runs the git safety net
            # PO sourced from the scoped package, not a raw -Path export. An unbound -Path is no variable in the filter,
            # so `-not $Path` would read whatever $Path the caller's scopes hold.
            Should -Invoke Export-NeoIPCMetadataTranslation -Times 1 -Exactly -ParameterFilter { $Package -and -not $PesterBoundParameters.ContainsKey('Path') }
        }

        It 'treats programNotificationTemplates as report-only when the export lacks them' {
            $noTpl = Join-Path $TestDrive ('rc-notpl-' + [System.IO.Path]::GetRandomFileName() + '.json')
            Set-TestFileContent -LiteralPath $noTpl -Value '{ "dataElements": [ { "id": "DEaaaaaaaa1", "code": "OLD_DE", "name": "Old" } ] }'
            Mock Compare-NeoIPCMetadataCore { @([pscustomobject]@{ Type = 'programNotificationTemplates'; Id = 'PNTxxxxxxx9'; Kind = 'Removed' }) }
            $r = Update-NeoIPCMetadataDirectory -ExportPath $noTpl -MetadataDirectory $script:rcDir -WarningAction SilentlyContinue
            @($r.AutoWrite | ForEach-Object { $_.Type }) | Should -Not -Contain 'programNotificationTemplates'
            $r.AuthoredReportOnly | Should -Contain 'programNotificationTemplates'
        }
        It '-Apply mirrors a changed program-rule-ACTION expression even when only programRuleActions is affected' {
            # An action `data` expression lives under expressions/programRules/<rule>/<actionId>.data.dhis2 (co-located
            # with its owning rule), so a data-only change makes programRuleActions the sole affected type. The mirror
            # must still re-sync the owning programRules subtree, or the new expression is silently dropped.
            $exprDir = Join-Path $script:rcDir (Join-Path 'expressions' (Join-Path 'programRules' 'rl_test'))
            New-Item -ItemType Directory -Path $exprDir -Force | Out-Null
            Set-TestFileContent -LiteralPath (Join-Path $exprDir 'acT1.data.dhis2') -Value '1 + 1' -NoNewline      # OLD content in the directory
            Mock Compare-NeoIPCMetadataCore { @([pscustomobject]@{ Type = 'programRuleActions'; Id = 'acT1'; Kind = 'Changed' }) }
            Mock ConvertFrom-NeoIPCMetadataJson {
                $d = Join-Path $OutputDirectory (Join-Path 'expressions' (Join-Path 'programRules' 'rl_test'))
                New-Item -ItemType Directory -Path $d -Force | Out-Null
                Set-TestFileContent -LiteralPath (Join-Path $d 'acT1.data.dhis2') -Value '2 + 2' -NoNewline        # NEW content from the export
                Set-TestFileContent -LiteralPath (Join-Path $OutputDirectory 'programRuleActions.csv') -Value "id,programRuleActionType,data`nacT1,ASSIGN,expressions/programRules/rl_test/acT1.data.dhis2" -NoNewline
            }
            Update-NeoIPCMetadataDirectory -ExportPath $script:rcExport -MetadataDirectory $script:rcDir -Apply -WarningAction SilentlyContinue | Out-Null
            # One closing newline: the writer emits conforming text (TrimEnd + a single "`n") so the file
            # obeys the same insert_final_newline/trim_trailing_whitespace rules as everything else and
            # needs no .editorconfig carve-out. The reader strips it again, so the expression itself is
            # unchanged — asserted on the round-trip elsewhere.
            (Get-Content -LiteralPath (Join-Path $exprDir 'acT1.data.dhis2') -Raw) | Should -BeExactly "2 + 2`n"
        }

        It 'keeps a Removed config object: reports it, never auto-deletes it from the directory' {
            Mock Compare-NeoIPCMetadataCore { @([pscustomobject]@{ Type = 'dataElements'; Id = 'DEaaaaaaaa1'; Kind = 'Removed' }) }
            $r = Update-NeoIPCMetadataDirectory -ExportPath $script:rcExport -MetadataDirectory $script:rcDir -Apply -WarningAction SilentlyContinue
            @($r.AutoWrite | ForEach-Object { $_.Type }) | Should -Not -Contain 'dataElements'           # a Removed-only type is not auto-written
            @($r.RemovedReportOnly | ForEach-Object { $_.Type }) | Should -Contain 'dataElements'         # reported, report-only
            (Get-Content -LiteralPath (Join-Path $script:rcDir 'dataElements.csv') -Raw) | Should -Match 'OLD_DE'   # the row is KEPT, not deleted
            Should -Not -Invoke ConvertFrom-NeoIPCMetadataJson                                            # no Changed/Added -> nothing to re-emit
        }

        It 'warns before -Apply when the deployment is not yet migrated (large generated diff)' {
            Mock Compare-NeoIPCGeneratedMetadata {
                $l = [System.Collections.Generic.List[object]]::new()
                1..150 | ForEach-Object { $l.Add([pscustomobject]@{ Type = 'options'; Kind = 'Changed'; Id = "o$_"; Key = "$_"; Class = 'TaxonomicNaming' }) }
                , $l
            }
            Update-NeoIPCMetadataDirectory -ExportPath $script:rcExport -MetadataDirectory $script:rcDir -Apply -WarningVariable w -WarningAction SilentlyContinue | Out-Null
            @($w | Where-Object { $_ -match 'not yet migrated' }).Count | Should -BeGreaterThan 0
        }

        It 'does not warn about migration when the generated diff is small (below the threshold)' {
            Update-NeoIPCMetadataDirectory -ExportPath $script:rcExport -MetadataDirectory $script:rcDir -Apply -WarningVariable w -WarningAction SilentlyContinue | Out-Null
            @($w | Where-Object { $_ -match 'not yet migrated' }).Count | Should -Be 0     # the BeforeEach mock returns 3 deltas
        }
    }

    Describe 'Reconcile -Apply git safety net (Assert-NeoIPCReconcileGitClean)' {
        It 'passes for a clean git working tree' {
            $repo = Join-Path $TestDrive ('git-clean-' + [System.IO.Path]::GetRandomFileName())
            New-Item -ItemType Directory -Path $repo -Force | Out-Null
            Set-TestFileContent -LiteralPath (Join-Path $repo 'a.csv') -Value 'x' -NoNewline
            & git -C $repo init -q
            & git -C $repo -c user.email=t@t -c user.name=t add -A
            & git -C $repo -c user.email=t@t -c user.name=t commit -q -m init
            { Assert-NeoIPCReconcileGitClean -Path $repo } | Should -Not -Throw
        }
        It 'refuses a dirty git working tree' {
            $repo = Join-Path $TestDrive ('git-dirty-' + [System.IO.Path]::GetRandomFileName())
            New-Item -ItemType Directory -Path $repo -Force | Out-Null
            Set-TestFileContent -LiteralPath (Join-Path $repo 'a.csv') -Value 'x' -NoNewline
            & git -C $repo init -q
            & git -C $repo -c user.email=t@t -c user.name=t add -A
            & git -C $repo -c user.email=t@t -c user.name=t commit -q -m init
            Set-TestFileContent -LiteralPath (Join-Path $repo 'a.csv') -Value 'y' -NoNewline       # uncommitted change
            { Assert-NeoIPCReconcileGitClean -Path $repo } | Should -Throw '*CLEAN*'
        }
        It 'refuses a directory that is not under git at all' {
            $bare = Join-Path $TestDrive ('git-none-' + [System.IO.Path]::GetRandomFileName())
            New-Item -ItemType Directory -Path $bare -Force | Out-Null
            { Assert-NeoIPCReconcileGitClean -Path $bare } | Should -Throw '*git working tree*'
        }
    }

    Describe 'Import-NeoIPCMetadata' {
        BeforeAll {
            $script:wrappedReport = '{"httpStatus":"OK","httpStatusCode":200,"status":"OK","response":{"responseType":"ImportReport","status":"OK","stats":{"created":5,"updated":2,"deleted":0,"ignored":1,"total":8},"typeReports":[]}}' | ConvertFrom-Json
            $script:plainReport = '{"responseType":"ImportReport","status":"WARNING","stats":{"created":0,"updated":3,"deleted":0,"ignored":2,"total":5}}' | ConvertFrom-Json
            # A real DHIS2 409 puts WARNING at the WebMessage top level and the ERROR under .response.status
            # (WebMessageUtils.importReport builds `new WebMessage(Status.WARNING, CONFLICT)`); the cmdlet reads
            # .response.status first, so it still surfaces ERROR. The fixture mirrors that real shape.
            $script:errorReport = '{"httpStatus":"Conflict","httpStatusCode":409,"status":"WARNING","response":{"responseType":"ImportReport","status":"ERROR","stats":{"created":0,"updated":0,"deleted":0,"ignored":4,"total":4}}}' | ConvertFrom-Json
            # A persistence-layer failure (e.g. a Hibernate not-null/transient flush) comes back as a BARE WebMessage:
            # top-level status/message/devMessage and NO .response/typeReports node, so the structured stats are all
            # null and the real cause lives only in `message` — the case the ErrorMessage surfacing exists for.
            $script:bareWebMessage = '{"httpStatus":"Conflict","httpStatusCode":409,"status":"ERROR","message":"Could not commit transaction.","devMessage":"PersistenceException: not-null property references a null or transient value"}' | ConvertFrom-Json
            $script:testAuth = @{ AuthType = 'Token'; Token = 'd2pat_xTESTtoken' }
        }

        It 'sends importMode=VALIDATE on a dry-run' {
            Mock Invoke-NeoIPCDhis2Post { [pscustomobject]@{ StatusCode = 200; Body = $script:wrappedReport } }
            Import-NeoIPCMetadata -Json '{"programs":[]}' -Auth $script:testAuth -Hostname 'dhis2.example.org' -DryRun | Out-Null
            Should -Invoke Invoke-NeoIPCDhis2Post -Times 1 -Exactly -ParameterFilter {
                $QueryParameters['importMode'] -eq 'VALIDATE' -and $Path -eq 'api/metadata'
            }
        }

        It 'sends importMode=COMMIT with the default strategy / atomic mode on a real import' {
            Mock Invoke-NeoIPCDhis2Post { [pscustomobject]@{ StatusCode = 200; Body = $script:wrappedReport } }
            Import-NeoIPCMetadata -Json '{"programs":[]}' -Auth $script:testAuth -Hostname 'dhis2.example.org' -Confirm:$false | Out-Null
            Should -Invoke Invoke-NeoIPCDhis2Post -Times 1 -Exactly -ParameterFilter {
                $QueryParameters['importMode'] -eq 'COMMIT' -and
                $QueryParameters['importStrategy'] -eq 'CREATE_AND_UPDATE' -and
                $QueryParameters['atomicMode'] -eq 'ALL'
            }
        }

        It 'forwards -ImportStrategy and -AtomicMode to the query' {
            Mock Invoke-NeoIPCDhis2Post { [pscustomobject]@{ StatusCode = 200; Body = $script:wrappedReport } }
            Import-NeoIPCMetadata -Json '{}' -Auth $script:testAuth -Hostname 'dhis2.example.org' -ImportStrategy 'CREATE' -AtomicMode 'NONE' -Confirm:$false | Out-Null
            Should -Invoke Invoke-NeoIPCDhis2Post -Times 1 -Exactly -ParameterFilter {
                $QueryParameters['importStrategy'] -eq 'CREATE' -and $QueryParameters['atomicMode'] -eq 'NONE'
            }
        }

        It 'reads the package file for -Path and posts its content as the body' {
            $pkg = Join-Path $TestDrive ('pkg-' + [System.IO.Path]::GetRandomFileName() + '.json')
            Set-TestFileContent -LiteralPath $pkg -Value '{"dataElements":[{"id":"abc"}]}' -NoNewline
            Mock Invoke-NeoIPCDhis2Post { [pscustomobject]@{ StatusCode = 200; Body = $script:wrappedReport } }
            Import-NeoIPCMetadata -Path $pkg -Auth $script:testAuth -Hostname 'dhis2.example.org' -Confirm:$false | Out-Null
            Should -Invoke Invoke-NeoIPCDhis2Post -Times 1 -Exactly -ParameterFilter {
                $Body -eq '{"dataElements":[{"id":"abc"}]}'
            }
        }

        It 'throws for a missing -Path' {
            { Import-NeoIPCMetadata -Path (Join-Path $TestDrive 'nope.json') -Auth $script:testAuth -Hostname 'dhis2.example.org' } |
                Should -Throw '*not found*'
        }

        It 'normalizes a WebMessage-wrapped ImportReport (stats under .response)' {
            Mock Invoke-NeoIPCDhis2Post { [pscustomobject]@{ StatusCode = 200; Body = $script:wrappedReport } }
            $r = Import-NeoIPCMetadata -Json '{}' -Auth $script:testAuth -Hostname 'dhis2.example.org' -DryRun
            $r.DryRun | Should -BeTrue
            $r.HttpStatusCode | Should -Be 200
            $r.Status | Should -Be 'OK'
            $r.Created | Should -Be 5
            $r.Updated | Should -Be 2
            $r.Ignored | Should -Be 1
            $r.Total | Should -Be 8
        }

        It 'normalizes a plain (un-wrapped) ImportReport (stats at top level)' {
            Mock Invoke-NeoIPCDhis2Post { [pscustomobject]@{ StatusCode = 200; Body = $script:plainReport } }
            $r = Import-NeoIPCMetadata -Json '{}' -Auth $script:testAuth -Hostname 'dhis2.example.org' -Confirm:$false
            $r.Status | Should -Be 'WARNING'
            $r.Updated | Should -Be 3
            $r.Ignored | Should -Be 2
            $r.Total | Should -Be 5
        }

        It 'reports an ERROR import (HTTP 409) without throwing' {
            Mock Invoke-NeoIPCDhis2Post { [pscustomobject]@{ StatusCode = 409; Body = $script:errorReport } }
            $r = Import-NeoIPCMetadata -Json '{}' -Auth $script:testAuth -Hostname 'dhis2.example.org' -Confirm:$false
            $r.HttpStatusCode | Should -Be 409
            $r.Status | Should -Be 'ERROR'
        }

        It 'does not POST under -WhatIf' {
            Mock Invoke-NeoIPCDhis2Post { [pscustomobject]@{ StatusCode = 200; Body = $script:wrappedReport } }
            Import-NeoIPCMetadata -Json '{}' -Auth $script:testAuth -Hostname 'dhis2.example.org' -WhatIf | Out-Null
            Should -Invoke Invoke-NeoIPCDhis2Post -Times 0 -Exactly
        }

        It 'surfaces the joined message / devMessage when DHIS2 returns a bare WebMessage (no .response)' {
            Mock Invoke-NeoIPCDhis2Post { [pscustomobject]@{ StatusCode = 409; Body = $script:bareWebMessage } }
            $r = Import-NeoIPCMetadata -Json '{}' -Auth $script:testAuth -Hostname 'dhis2.example.org' -Confirm:$false
            $r.HttpStatusCode | Should -Be 409
            $r.Status | Should -Be 'ERROR'
            $r.ErrorMessage | Should -Be 'Could not commit transaction. / PersistenceException: not-null property references a null or transient value'
        }

        # DHIS2 2.41 and later refuse a token whose checksum fails before the import runs, and the POST is the only request.
        It 'adds to ErrorMessage what to do about the token when DHIS2 refuses its checksum, for <Case>' -ForEach @(
            # NEOIPC-COMPAT(dhis2-version-1-token): see Public/Auth.ps1.
            @{ Case = 'a version-1 token'; Kind = 'Version1'; Expected = 'Checksum validation failed. The token is a version-1 token (d2pat_), which only DHIS2 2.40 and earlier issued and which 2.41 and later refuse: create a new token on this instance.' }
            @{ Case = 'a version-2 token'; Kind = 'Version2'; Expected = 'Checksum validation failed. The token''s checksum does not match its text: check that the whole token was copied.' }
            @{ Case = 'Basic authentication, which sends no token'; Kind = 'Basic'; Expected = 'Checksum validation failed' }
        ) {
            Mock Invoke-NeoIPCDhis2Post {
                [pscustomobject]@{ StatusCode = 400; Body = ('{"httpStatus":"Bad Request","httpStatusCode":400,"status":"ERROR","message":"Checksum validation failed"}' | ConvertFrom-Json) }
            }
            $auth = switch ($Kind) {
                'Version1' { @{ AuthType = 'Token'; Token = 'd2pat_' + ('a' * 32) + ('0' * 10) } }
                'Version2' { @{ AuthType = 'Token'; Token = 'd2p_' + ('b' * 44) + '000000' } }
                'Basic' { @{ AuthType = 'Basic'; Username = 'admin'; Password = [System.Net.NetworkCredential]::new('', 'made-up').SecurePassword } }
            }
            $r = Import-NeoIPCMetadata -Json '{}' -Auth $auth -Hostname 'dhis2.example.org' -Confirm:$false
            $r.HttpStatusCode | Should -Be 400
            $r.Status | Should -Be 'ERROR'
            $r.ErrorMessage | Should -BeExactly $Expected
            if ($auth.Token) { $r.ErrorMessage | Should -Not -BeLike "*$($auth.Token)*" }
        }

        It 'leaves ErrorMessage null on a happy-path (WebMessage-wrapped) import' {
            Mock Invoke-NeoIPCDhis2Post { [pscustomobject]@{ StatusCode = 200; Body = $script:wrappedReport } }
            $r = Import-NeoIPCMetadata -Json '{}' -Auth $script:testAuth -Hostname 'dhis2.example.org' -DryRun
            $r.ErrorMessage | Should -BeNullOrEmpty
        }

        It 'posts once, and requires the host to be named (no default target)' {
            Mock Invoke-NeoIPCDhis2Post { [pscustomobject]@{ StatusCode = 200; Body = $script:wrappedReport } }
            Import-NeoIPCMetadata -Json '{}' -Auth $script:testAuth -Hostname 'dhis2.example.org' -Confirm:$false | Out-Null
            Should -Invoke Invoke-NeoIPCDhis2Post -Times 1 -Exactly -ParameterFilter { $Hostname -eq 'dhis2.example.org' }
            $hostParam = (Get-Command Import-NeoIPCMetadata).Parameters['Hostname']
            @($hostParam.Attributes | Where-Object { $_ -is [System.Management.Automation.ParameterAttribute] -and $_.Mandatory }).Count | Should -Be 1
        }
    }

    Describe 'Import-NeoIPCMetadata when PowerShell cannot ask' {
        BeforeAll {
            # A runspace of the scripted host, whose UI fails a question that has no answer left, as a PowerShell started
            # with -NonInteractive fails it. Pester's mocks reach no other runspace, so the POST is recorded in the module's
            # scope by hand; a call made without -Confirm:$false asks, and the failed question must not reach that POST.
            . (Join-Path $PSScriptRoot 'ScriptedHost.ps1')
            $script:MDHost = [NeoIPCTests.ScriptedHost]::new()
            $script:MDRunspace = [runspacefactory]::CreateRunspace($script:MDHost)
            $script:MDRunspace.Open()
            $setup = [powershell]::Create()
            try {
                $setup.Runspace = $script:MDRunspace
                $manifest = Join-Path (Get-Module NeoIPC-Tools).ModuleBase 'NeoIPC-Tools.psd1'
                [void]$setup.AddScript(@"
Import-Module '$($manifest.Replace("'", "''"))' -Force
function global:Invoke-RestMethod { throw 'A test reached the network.' }
function global:Invoke-WebRequest { throw 'A test reached the network.' }
`$global:MdPosts = [System.Collections.Generic.List[string]]::new()
& (Get-Module NeoIPC-Tools) {
    function script:Invoke-NeoIPCDhis2Post {
        [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
        param(`$Auth, `$Scheme, `$Hostname, `$Port, `$Path, `$Body, `$QueryParameters)
        if (-not `$PSCmdlet.ShouldProcess("POST `$Path", 'Send data to DHIS2')) { return }
        `$global:MdPosts.Add(`$Path)
        [pscustomobject]@{ StatusCode = 200; Body = ('{"httpStatus":"OK","httpStatusCode":200,"status":"OK","response":{"responseType":"ImportReport","status":"OK","stats":{"created":0,"updated":0,"deleted":0,"ignored":0,"total":0}}}' | ConvertFrom-Json) }
    }
}
"@)
                [void]$setup.Invoke()
                if ($setup.Streams.Error.Count -gt 0) { throw "Preparing the scripted runspace failed: $($setup.Streams.Error[0])" }
            }
            finally { $setup.Dispose() }

            # Runs the import in the scripted runspace with the answers and arguments given, as a console runs a line with
            # no try above it, and returns its records, the errors (written or thrown out), the prompts, and the POSTs sent.
            $script:mdImport = {
                param([string[]]$Answers = @(), [string]$Arguments = '', [string]$Target = "-Json '{}'")
                $ui = $script:MDHost.ScriptedUI
                $ui.Answers.Clear(); $ui.Prompts.Clear(); $ui.Inputs.Clear()
                foreach ($a in $Answers) { $ui.Answers.Enqueue($a) }
                $script:MDRunspace.SessionStateProxy.GetVariable('MdPosts').Clear()
                $ps = [powershell]::Create()
                try {
                    $ps.Runspace = $script:MDRunspace
                    [void]$ps.AddScript("Import-NeoIPCMetadata -Auth @{ AuthType = 'Token'; Token = 'd2pat_TESTtoken' } -Hostname 'dhis2.example.org' $Target $Arguments")
                    $thrown = $null
                    $output = try { @($ps.Invoke()) } catch { $thrown = $_; @() }
                    $errorRecords = @($ps.Streams.Error)
                    if ($thrown) { $errorRecords += $thrown }
                    [pscustomobject]@{
                        Records = @($output)
                        Errors  = @($errorRecords | ForEach-Object { $_.Exception.Message } | Select-Object -Unique)
                        Ids     = @($errorRecords | ForEach-Object { $_.FullyQualifiedErrorId } | Where-Object { $_ } | Select-Object -Unique)
                        Prompts = @($ui.Prompts)
                        Posts   = @($script:MDRunspace.SessionStateProxy.GetVariable('MdPosts'))
                    }
                }
                finally { $ps.Dispose() }
            }
        }
        AfterAll {
            if ($script:MDRunspace) { $script:MDRunspace.Dispose() }
        }

        It 'sends nothing and ends at one clean error where nobody can answer the question' {
            $run = & $script:mdImport

            $run.Posts.Count | Should -Be 0
            $run.Records.Count | Should -Be 0
            # The question reached the host once, so the failure is the missing answer, not a prompt that was never raised.
            $run.Prompts.Count | Should -Be 1
            @($run.Ids | Where-Object { $_ -like 'NeoIPCConfirmationUnavailable*' }).Count | Should -Be 1
            @($run.Errors | Where-Object { $_ -like '*could not ask to confirm*give -Confirm:$false*' }).Count | Should -Be 1
            @($run.Errors | Where-Object { $_ -like '*Asked with no answer left*' }).Count | Should -Be 0
        }

        It 'sends nothing and ends at one clean error, although the caller passes -ErrorAction SilentlyContinue' {
            $run = & $script:mdImport -Arguments '-ErrorAction SilentlyContinue'

            $run.Posts.Count | Should -Be 0
            $run.Records.Count | Should -Be 0
            $run.Prompts.Count | Should -Be 1
            @($run.Ids | Where-Object { $_ -like 'NeoIPCConfirmationUnavailable*' }).Count | Should -Be 1
            @($run.Errors | Where-Object { $_ -like '*could not ask to confirm*give -Confirm:$false*' }).Count | Should -Be 1
        }

        It 'asks its one question and posts when the answer is Yes' {
            $run = & $script:mdImport -Answers 'Yes'

            $run.Posts | Should -Be @('api/metadata')
            $run.Records.Count | Should -Be 1
            $run.Prompts.Count | Should -Be 1
        }

        It 'sends nothing at a missing package file, although the caller passes -ErrorAction SilentlyContinue' {
            # The runspace runs the line with no try above it, so a plain throw under SilentlyContinue is dropped and the
            # next statement runs: a missing package file must end the cmdlet with its error before the POST, whatever the
            # error preference.
            $missing = Join-Path $TestDrive 'no-such-metadata-package.json'
            $run = & $script:mdImport -Target "-Path '$($missing.Replace("'", "''"))'" -Arguments '-Confirm:$false -ErrorAction SilentlyContinue'

            $run.Posts.Count | Should -Be 0
            $run.Records.Count | Should -Be 0
            @($run.Ids | Where-Object { $_ -like 'NeoIPCMetadataPackageNotFound*' }).Count | Should -Be 1
            @($run.Errors | Where-Object { $_ -like '*not found*' }).Count | Should -Be 1
        }

        It 'sends nothing at an unreadable package file, although the caller passes -ErrorAction SilentlyContinue' {
            # A path Test-Path accepts but ReadAllText cannot read — here a directory — must end the call before the POST,
            # not drop the read under SilentlyContinue and post an empty body.
            $dir = Join-Path $TestDrive 'a-directory-as-package'
            New-Item -ItemType Directory -Path $dir -Force | Out-Null
            $run = & $script:mdImport -Target "-Path '$($dir.Replace("'", "''"))'" -Arguments '-Confirm:$false -ErrorAction SilentlyContinue'

            $run.Posts.Count | Should -Be 0
            $run.Records.Count | Should -Be 0
            @($run.Ids | Where-Object { $_ -like 'NeoIPCMetadataPackageUnreadable*' }).Count | Should -Be 1
        }
    }

    Describe 'Invoke-NeoIPCDhis2Post' {
        It 'builds the URI with scheme/host/port/path, encodes the query, and returns the parsed body' {
            Mock Invoke-RestMethod { [pscustomobject]@{ ok = $true } }
            $auth = @{ AuthType = 'Basic'; Username = 'admin'; Password = (ConvertTo-SecureString 'district' -AsPlainText -Force) }
            $res = Invoke-NeoIPCDhis2Post -Auth $auth -Path 'api/metadata' -Scheme 'http' -Hostname 'localhost' -Port 8080 `
                -Body '{}' -QueryParameters @{ importMode = 'VALIDATE'; atomicMode = 'NONE' } -Confirm:$false
            $res.Body.ok | Should -BeTrue
            Should -Invoke Invoke-RestMethod -Times 1 -Exactly -ParameterFilter {
                $Method -eq 'Post' -and
                $Uri.AbsoluteUri -like 'http://localhost:8080/api/metadata*' -and
                $Uri.Query -like '*importMode=VALIDATE*' -and
                $Authentication -eq 'Basic' -and
                $AllowUnencryptedAuthentication -eq $true
            }
        }
    }
}
