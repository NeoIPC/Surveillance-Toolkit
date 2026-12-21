#Requires -Version 7.6

<#
.SYNOPSIS
    Pester tests for Update-NeoIPCUserRoleAssignment.

.DESCRIPTION
    The DHIS2 reads and writes are mocked at the module's HTTP helpers, with an instance of the tests' own: the current
    roles by code, the retired roles and groups by the UIDs the earlier packages gave them, and users holding them in
    the combinations a migration meets. The writes change that instance and answer as DHIS2 2.40.12 and 2.41.11 do: a
    JSON Patch of a user and the deletion of a role or a group with HTTP 200 and a web message whose status is OK
    (AbstractCrudController.patchObject and deleteObject), disabling a user and clearing the self-registration role
    with HTTP 204 and no body (UserController.disableUser, ConfigurationController.removeSelfRegistrationRole), so that
    a second run reads what the first one left. A role change's validation (the same JSON Patch with
    importMode=VALIDATE) is recorded apart from the writes and answers as DHIS2 does: HTTP 200 and a web message whose
    status is OK, or, for a user whose stored record DHIS2 refuses, HTTP 409 and a web message whose status is ERROR
    with the error reports.
    Each case checks what the call writes, in which order, and what it refuses before writing anything.

    NEOIPC-COMPAT(retired-user-roles): see Private/MetadataTypeMaps.ps1; the whole file goes with the retired lists.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/UserRoleMigration.Tests.ps1
#>

Import-Module (Join-Path $PSScriptRoot '..') -Force

Describe 'Update-NeoIPCUserRoleAssignment' {
    BeforeAll {
        $script:ok = [pscustomobject]@{ httpStatus = 'OK'; httpStatusCode = 200; status = 'OK' }
        # The JSON Patch that sets a user's roles to the given UIDs, as the call sends it.
        $script:rolesPatch = { param([string[]]$Roles) ConvertTo-Json -Depth 100 -Compress -InputObject @([ordered]@{ op = 'replace'; path = '/userRoles'; value = @($Roles | ForEach-Object { [ordered]@{ id = $_ } }) }) }
        $script:rolesOf = { param([string]$User) @(($script:state.Users | Where-Object { $_.id -ceq $User }).userRoles | ForEach-Object { $_.id }) }
    }
    BeforeEach {
        $s = @{
            Version       = '2.41.11'
            Me            = @('ALL')
            Setting       = @{ keyCanGrantOwnUserAuthorityGroups = $false }
            Configuration = @{ selfRegistrationRole = $null }
            Roles         = [System.Collections.Generic.List[object]]@(
                @{ id = 'R2ut3UfHqDZ'; code = 'NEOIPC_DELETE'; name = 'NeoIPC delete' }
                @{ id = 'WZ1uB3z5qjb'; code = 'NEOIPC_REOPEN'; name = 'NeoIPC reopen' }
                @{ id = 'IeOFqOq8C64'; code = 'NEOIPC_DATA_ENTRY'; name = 'NeoIPC data entry' }
                @{ id = 'Mzn3a0kje1N'; code = 'NEOIPC_USER_MANAGER'; name = 'NeoIPC user manager' }
                @{ id = 'HhPyparp7LL'; name = 'Base' }
                @{ id = 'Ec4B4EEQg2b'; name = 'Nothing' }
                @{ id = 'qttHu2VI51O'; name = 'UserReader' })
            Groups        = [System.Collections.Generic.List[object]]@(@{ id = 'EksssaYw4el'; code = 'NEOIPC_ACCESS' }, @{ id = 'zMDKk4Hg20T'; code = 'NEOIPC_SPAIN' })
            Users         = [System.Collections.Generic.List[object]]@(
                @{ id = 'UserData001'; username = 'data.one'; disabled = $false; userRoles = @(@{ id = 'HhPyparp7LL' }, @{ id = 'IeOFqOq8C64' }, @{ id = 'R2ut3UfHqDZ' }) }
                @{ id = 'UserData002'; username = 'data.two'; disabled = $false; userRoles = @(@{ id = 'IeOFqOq8C64' }) })
            Writes        = [System.Collections.Generic.List[string]]::new()
            Patches       = @{}
            FailPath      = $null
            # An answer that replaces DHIS2's to the write on this path: @{ Path; Response }.
            Answer        = $null
            # The validations of role changes (importMode=VALIDATE), apart from the writes, with their bodies; every
            # request in the order sent, validations marked; DHIS2's error reports for a user whose record it refuses,
            # by path; an answer that replaces DHIS2's to the validation on this path: @{ Path; Response }; and the path
            # whose validation gets no answer, as when the connection fails.
            Validations   = [System.Collections.Generic.List[string]]::new()
            Validated     = @{}
            Sequence      = [System.Collections.Generic.List[string]]::new()
            Refuse        = @{}
            ValidationAnswer = $null
            ValidationUnanswered = $null
        }
        $script:state = $s
        $script:params = @{ Auth = @{ AuthType = 'Token'; Token = 'x' }; Hostname = 'dhis2.example.org'; Confirm = $false }
        InModuleScope NeoIPC-Tools -Parameters @{ Scenario = $s; Ok = $script:ok } {
            $script:MigrationTestScenario = $Scenario
            $script:MigrationTestOk = $Ok
            Mock Invoke-NeoIPCDhis2Get {
                $s = $script:MigrationTestScenario
                switch -CaseSensitive ($Path) {
                    'api/system/info' { @{ version = $s.Version } }
                    'api/me' { @{ authorities = $s.Me } }
                    'api/systemSettings' { $s.Setting }
                    'api/configuration' { $s.Configuration }
                    'api/userRoles' { @{ userRoles = @($s.Roles) } }
                    'api/userGroups' { @{ userGroups = @($s.Groups) } }
                    'api/users' { @{ users = @($s.Users) } }
                    default { throw "unexpected read of $Path" }
                }
            }
            # A validation answers as DHIS2 does: HTTP 200 and a web message whose status is OK, or, for a user whose
            # record it refuses, HTTP 409 and a web message whose status is ERROR and whose response holds the error
            # reports (AbstractCrudController.patchObject, WebMessageUtils.objectReport).
            Mock Invoke-NeoIPCDhis2Patch {
                $s = $script:MigrationTestScenario
                if ($QueryParameters) {
                    if ($QueryParameters.Count -ne 1 -or $QueryParameters['importMode'] -cne 'VALIDATE') { throw "unexpected query parameters $($QueryParameters | ConvertTo-Json -Depth 100 -Compress)" }
                    $s.Validations.Add("PATCH $Path")
                    $s.Sequence.Add("VALIDATE $Path")
                    $s.Validated[$Path] = $Body
                    if ($s.ValidationUnanswered -ceq $Path) { throw [System.Net.Http.HttpRequestException]::new('No such host is known.') }
                    if ($s.ValidationAnswer -and $s.ValidationAnswer.Path -ceq $Path) { return $s.ValidationAnswer.Response }
                    if ($s.Refuse.ContainsKey($Path)) {
                        return [pscustomobject]@{ StatusCode = 409; Body = [pscustomobject]@{
                                httpStatus = 'Conflict'; httpStatusCode = 409; status = 'ERROR'
                                message = 'One or more errors occurred, please see full details in import report.'
                                response = [pscustomobject]@{ klass = 'org.hisp.dhis.user.User'; uid = ($Path -split '/')[-1]; errorReports = @($s.Refuse[$Path]) } } }
                    }
                    return [pscustomobject]@{ StatusCode = 200; Body = $script:MigrationTestOk }
                }
                $s.Writes.Add("PATCH $Path")
                $s.Sequence.Add("PATCH $Path")
                $s.Patches[$Path] = $Body
                if ($s.FailPath -ceq $Path) { return [pscustomobject]@{ StatusCode = 409; Body = [pscustomobject]@{ httpStatus = 'Conflict'; httpStatusCode = 409; status = 'ERROR'; message = 'refused' } } }
                if ($s.Answer -and $s.Answer.Path -ceq $Path) { return $s.Answer.Response }
                if ($Path -cnotmatch '^api/users/(\w+)$') { throw "unexpected PATCH $Path" }
                $user = $s.Users | Where-Object { $_.id -ceq $Matches[1] }
                $patch = @($Body | ConvertFrom-Json -AsHashtable)
                if ($patch.Count -ne 1 -or $patch[0]['op'] -cne 'replace' -or $patch[0]['path'] -cne '/userRoles') { throw "unexpected patch $Body" }
                $user.userRoles = @($patch[0]['value'] | ForEach-Object { @{ id = $_['id'] } })
                [pscustomobject]@{ StatusCode = 200; Body = $script:MigrationTestOk }
            }
            Mock Invoke-NeoIPCDhis2Post {
                $s = $script:MigrationTestScenario
                $s.Writes.Add("POST $Path")
                $s.Sequence.Add("POST $Path")
                if ($s.FailPath -ceq $Path) { return [pscustomobject]@{ StatusCode = 409; Body = [pscustomobject]@{ httpStatus = 'Conflict'; httpStatusCode = 409; status = 'ERROR'; message = 'refused' } } }
                if ($s.Answer -and $s.Answer.Path -ceq $Path) { return $s.Answer.Response }
                if ($Path -cnotmatch '^api/users/(\w+)/disabled$') { throw "unexpected POST $Path" }
                ($s.Users | Where-Object { $_.id -ceq $Matches[1] }).disabled = $true
                [pscustomobject]@{ StatusCode = 204; Body = $null }
            }
            # Invoke-NeoIPCDhis2Delete throws on a status outside 2xx; the mock does the same for a refused delete.
            Mock Invoke-NeoIPCDhis2Delete {
                $s = $script:MigrationTestScenario
                $s.Writes.Add("DELETE $Path")
                $s.Sequence.Add("DELETE $Path")
                if (-not $AsResponse) { throw "DELETE $Path without -AsResponse" }
                if ($s.FailPath -ceq $Path) { throw 'DHIS2 refused the delete' }
                if ($s.Answer -and $s.Answer.Path -ceq $Path) { return $s.Answer.Response }
                if ($Path -ceq 'api/configuration/selfRegistrationRole') {
                    $s.Configuration.selfRegistrationRole = $null
                    return [pscustomobject]@{ StatusCode = 204; Body = $null }
                }
                if ($Path -cmatch '^api/userRoles/(\w+)$') { $id = $Matches[1]; [void]$s.Roles.RemoveAll([Predicate[object]] { param($r) $r.id -ceq $id }) }
                elseif ($Path -cmatch '^api/userGroups/(\w+)$') { $id = $Matches[1]; [void]$s.Groups.RemoveAll([Predicate[object]] { param($g) $g.id -ceq $id }) }
                else { throw "unexpected DELETE $Path" }
                [pscustomobject]@{ StatusCode = 200; Body = $script:MigrationTestOk }
            }
        }
    }

    It 'takes the retired roles from each holder in one update of the user, then deletes the unheld roles and the retired groups' {
        $out = @(Update-NeoIPCUserRoleAssignment @script:params)

        @($script:state.Writes) | Should -Be @(
            'PATCH api/users/UserData001'
            'DELETE api/userRoles/HhPyparp7LL'
            'DELETE api/userRoles/Ec4B4EEQg2b'
            'DELETE api/userRoles/qttHu2VI51O'
            'DELETE api/userGroups/zMDKk4Hg20T')
        $script:state.Patches['api/users/UserData001'] | Should -BeExactly (& $script:rolesPatch 'IeOFqOq8C64', 'R2ut3UfHqDZ')
        @($out | ForEach-Object { $_.Action }) | Should -Be @('ChangeRoles', 'DeleteRole', 'DeleteRole', 'DeleteRole', 'DeleteGroup')
        $out[0].Target | Should -BeExactly 'data.one'
        $out[0].Detail | Should -BeExactly 'takes Base'
        @($out | Where-Object { -not $_.Done }).Count | Should -Be 0
        $out[0].PSObject.TypeNames[0] | Should -BeExactly 'NeoIPC.UserRoleMigrationStep'
        $out[0].PSObject.Properties.Name | Should -Be @('Action', 'Target', 'Detail', 'Done')
    }

    It 'changes no user''s roles through the role-membership endpoints, which leave the user''s sessions alive' {
        $script:state.Users.Add(@{ id = 'UserMgr0001'; username = 'manager.one'; disabled = $false; userRoles = @(@{ id = 'IeOFqOq8C64' }, @{ id = 'Mzn3a0kje1N' }, @{ id = 'Ec4B4EEQg2b' }) })
        $script:state.Version = '2.40.12'

        Update-NeoIPCUserRoleAssignment @script:params -AddReopenToDeleteHolders | Out-Null

        @($script:state.Writes | Where-Object { $_ -cmatch '^\w+ api/userRoles/\w+/users/' }).Count | Should -Be 0
        @($script:state.Writes | Where-Object { $_ -clike 'PATCH *' }) | Should -Be @('PATCH api/users/UserData001', 'PATCH api/users/UserMgr0001')
        & $script:rolesOf 'UserMgr0001' | Should -Be @('IeOFqOq8C64')
    }

    It '<Outcome> NEOIPC_REOPEN to the holders of NEOIPC_DELETE when the switch is <Given>' -ForEach @(
        @{ Given = 'given'; Switch = $true; Outcome = 'adds'
            DataOne = @('IeOFqOq8C64', 'R2ut3UfHqDZ', 'WZ1uB3z5qjb'); DeleteOnly = @('IeOFqOq8C64', 'R2ut3UfHqDZ', 'WZ1uB3z5qjb') }
        @{ Given = 'left out'; Switch = $false; Outcome = 'adds no'
            DataOne = @('IeOFqOq8C64', 'R2ut3UfHqDZ'); DeleteOnly = @('IeOFqOq8C64', 'R2ut3UfHqDZ') }
    ) {
        $script:state.Users.Add(@{ id = 'UserDel0001'; username = 'delete.only'; disabled = $false; userRoles = @(@{ id = 'IeOFqOq8C64' }, @{ id = 'R2ut3UfHqDZ' }) })

        $out = @(Update-NeoIPCUserRoleAssignment @script:params -AddReopenToDeleteHolders:$Switch)

        & $script:rolesOf 'UserData001' | Should -Be $DataOne
        & $script:rolesOf 'UserDel0001' | Should -Be $DeleteOnly
        (@($script:state.Writes) -ccontains 'PATCH api/users/UserDel0001') | Should -Be $Switch
        & $script:rolesOf 'UserData002' | Should -Be @('IeOFqOq8C64')
        if ($Switch) {
            @($out | Where-Object { $_.Target -ceq 'data.one' }).Detail | Should -BeExactly 'takes Base; adds NEOIPC_REOPEN, as the holder of NEOIPC_DELETE'
            @($out | Where-Object { $_.Target -ceq 'delete.only' }).Detail | Should -BeExactly 'adds NEOIPC_REOPEN, as the holder of NEOIPC_DELETE'
        }
    }

    It 'leaves a holder of NEOIPC_DELETE who holds NEOIPC_REOPEN as it is under the switch' {
        $script:state.Users.Add(@{ id = 'UserDel0002'; username = 'delete.reopen'; disabled = $false; userRoles = @(@{ id = 'R2ut3UfHqDZ' }, @{ id = 'WZ1uB3z5qjb' }) })

        Update-NeoIPCUserRoleAssignment @script:params -AddReopenToDeleteHolders | Out-Null

        @($script:state.Writes | Where-Object { $_ -clike '*UserDel0002*' }).Count | Should -Be 0
    }

    It 'lists the role changes, the disablings, the self-registration role, the role deletions, and the group deletions in this order' {
        $script:state.Roles.Add(@{ id = 'UPF7N5ryEUJ'; name = 'Self-registered' })
        $script:state.Configuration = @{ selfRegistrationRole = @{ id = 'UPF7N5ryEUJ'; name = 'Self-registered' } }
        $script:state.Users.Insert(0, @{ id = 'UserSvc0001'; username = 'service.one'; disabled = $false; userRoles = @(@{ id = 'qttHu2VI51O' }) })

        $out = @(Update-NeoIPCUserRoleAssignment @script:params -WhatIf -WarningAction SilentlyContinue)

        @($out | ForEach-Object { "$($_.Action) $($_.Target)" }) | Should -Be @(
            'ChangeRoles data.one'
            'DisableUser service.one'
            'ClearSelfRegistrationRole Self-registered'
            'DeleteRole Base'
            'DeleteRole Nothing'
            'DeleteRole Self-registered'
            'DeleteGroup NEOIPC_SPAIN')
    }

    It 'takes DHIS2''s answer of HTTP 204 with an empty body to a disabling and to clearing the self-registration role as success' {
        $script:state.Users.Add(@{ id = 'UserSvc0001'; username = 'service.one'; disabled = $false; userRoles = @(@{ id = 'Ec4B4EEQg2b' }) })
        $script:state.Roles.Add(@{ id = 'UPF7N5ryEUJ'; name = 'Self-registered' })
        $script:state.Configuration = @{ selfRegistrationRole = @{ id = 'UPF7N5ryEUJ' } }

        $out = @(Update-NeoIPCUserRoleAssignment @script:params -WarningAction SilentlyContinue)

        @($out | Where-Object { $_.Action -cin 'DisableUser', 'ClearSelfRegistrationRole' -and $_.Done }).Count | Should -Be 2
    }

    It 'refuses an answer to <Action> that is not DHIS2''s, such as a proxy''s or a sign-in page''s HTTP 200, and names the method' -ForEach @(
        @{ Action = 'a role change'; Path = 'api/users/UserData001'; Method = 'PATCH'; Step = 'ChangeRoles data.one'; Before = 0 }
        @{ Action = 'a disabling'; Path = 'api/users/UserSvc0001/disabled'; Method = 'POST'; Step = 'DisableUser service.one'; Before = 1 }
        @{ Action = 'clearing the self-registration role'; Path = 'api/configuration/selfRegistrationRole'; Method = 'DELETE'; Step = 'ClearSelfRegistrationRole Self-registered'; Before = 2 }
        @{ Action = 'a role deletion'; Path = 'api/userRoles/HhPyparp7LL'; Method = 'DELETE'; Step = 'DeleteRole Base'; Before = 3 }
        @{ Action = 'a group deletion'; Path = 'api/userGroups/zMDKk4Hg20T'; Method = 'DELETE'; Step = 'DeleteGroup NEOIPC_SPAIN'; Before = 6 }
    ) {
        $script:state.Users.Add(@{ id = 'UserSvc0001'; username = 'service.one'; disabled = $false; userRoles = @(@{ id = 'qttHu2VI51O' }) })
        $script:state.Roles.Add(@{ id = 'UPF7N5ryEUJ'; name = 'Self-registered' })
        $script:state.Configuration = @{ selfRegistrationRole = @{ id = 'UPF7N5ryEUJ' } }
        $script:state.Answer = @{ Path = $Path; Response = [pscustomobject]@{ StatusCode = 200; Body = '<html>Sign in</html>' } }

        { Update-NeoIPCUserRoleAssignment @script:params -WarningAction SilentlyContinue } |
            Should -Throw "*$Before of 7 writes were made before '$Step' failed*$Method '$Path' failed with HTTP 200*not DHIS2's*"
    }

    It 'refuses a DHIS2 web message of success to a write DHIS2 answers with HTTP 204 and no body' {
        $script:state.Users.Add(@{ id = 'UserSvc0001'; username = 'service.one'; disabled = $false; userRoles = @(@{ id = 'Ec4B4EEQg2b' }) })
        $script:state.Answer = @{ Path = 'api/users/UserSvc0001/disabled'; Response = [pscustomobject]@{ StatusCode = 200; Body = $script:ok } }

        { Update-NeoIPCUserRoleAssignment @script:params -WarningAction SilentlyContinue } | Should -Throw "*'DisableUser service.one' failed*POST 'api/users/UserSvc0001/disabled' failed with HTTP 200*"
    }

    It 'disables a user whom the removal would leave without a role, keeps its roles, and keeps those roles from deletion' {
        $script:state.Users.Add(@{ id = 'UserSvc0001'; username = 'service.one'; disabled = $false; userRoles = @(@{ id = 'Ec4B4EEQg2b' }, @{ id = 'qttHu2VI51O' }) })

        $out = @(Update-NeoIPCUserRoleAssignment @script:params -WarningVariable warned -WarningAction SilentlyContinue)

        @($script:state.Writes) | Should -Contain 'POST api/users/UserSvc0001/disabled'
        @($script:state.Writes) | Should -Not -Contain 'PATCH api/users/UserSvc0001'
        & $script:rolesOf 'UserSvc0001' | Should -Be @('Ec4B4EEQg2b', 'qttHu2VI51O')
        @($script:state.Writes) | Should -Not -Contain 'DELETE api/userRoles/Ec4B4EEQg2b'
        @($script:state.Writes) | Should -Not -Contain 'DELETE api/userRoles/qttHu2VI51O'
        @($script:state.Writes) | Should -Contain 'DELETE api/userRoles/HhPyparp7LL'
        $disable = @($out | Where-Object { $_.Action -ceq 'DisableUser' })
        $disable.Target | Should -Be 'service.one'
        $disable.Detail | Should -BeExactly 'holds no role but Nothing, UserReader; DHIS2 refuses to leave a user without a role'
        @($warned | Where-Object { "$_" -like "The retired role 'Nothing' stays on *these accounts hold it and no role the migration keeps: service.one.*" }).Count | Should -Be 1
        @($warned | Where-Object { "$_" -like '*delete those accounts*' }).Count | Should -Be 0
    }

    It 'on DHIS2 2.40.12, disables an account that holds a retired role beside NEOIPC_USER_MANAGER, and says why the retired role stays' {
        # NEOIPC-COMPAT(dhis2-unchecked-role-grant): see Private/Dhis2Version.ps1.
        $script:state.Version = '2.40.12'
        $script:state.Users.Add(@{ id = 'UserMgr0003'; username = 'manager.retired'; disabled = $false; userRoles = @(@{ id = 'Mzn3a0kje1N' }, @{ id = 'Ec4B4EEQg2b' }) })

        Update-NeoIPCUserRoleAssignment @script:params -WarningVariable warned -WarningAction SilentlyContinue | Out-Null

        @($script:state.Writes) | Should -Contain 'POST api/users/UserMgr0003/disabled'
        & $script:rolesOf 'UserMgr0003' | Should -Be @('Mzn3a0kje1N', 'Ec4B4EEQg2b')
        @($warned | Where-Object { "$_" -like "The retired role 'Nothing' stays on *, since DHIS2 refuses both to leave a user without a role and to delete a role that a user holds, and these accounts hold it and no role the migration keeps: manager.retired.*" }).Count | Should -Be 1
    }

    It 'leaves a disabled user disabled without writing to it' {
        $script:state.Users.Add(@{ id = 'UserSvc0001'; username = 'service.one'; disabled = $true; userRoles = @(@{ id = 'Ec4B4EEQg2b' }) })

        Update-NeoIPCUserRoleAssignment @script:params -WarningAction SilentlyContinue | Out-Null

        @($script:state.Writes | Where-Object { $_ -like '*UserSvc0001*' }).Count | Should -Be 0
    }

    It 'writes nothing and stops when <Case>' -ForEach @(
        @{ Case = 'the account is no superuser'; Set = { $script:state.Me = @('F_USER_ADD') }; Message = '*no superuser*' }
        @{ Case = 'the setting lets an account grant its own roles'; Set = { $script:state.Setting = @{ keyCanGrantOwnUserAuthorityGroups = $true } }; Message = '*keyCanGrantOwnUserAuthorityGroups is on*' }
        @{ Case = 'the answer lacks the setting'; Set = { $script:state.Setting = @{} }; Message = '*answered without the system setting keyCanGrantOwnUserAuthorityGroups*' }
        @{ Case = 'the package''s reopen role is missing'; Set = { [void]$script:state.Roles.RemoveAll([Predicate[object]] { param($r) $r.code -ceq 'NEOIPC_REOPEN' }) }; Message = '*no role with the code NEOIPC_REOPEN*' }
    ) {
        & $Set
        { Update-NeoIPCUserRoleAssignment @script:params } | Should -Throw $Message
        $script:state.Writes.Count | Should -Be 0
    }

    It 'lists every write under -WhatIf without making one' {
        $out = @(Update-NeoIPCUserRoleAssignment @script:params -AddReopenToDeleteHolders -WhatIf)

        $script:state.Writes.Count | Should -Be 0
        $out.Count | Should -Be 5
        @($out | Where-Object { $_.Done }).Count | Should -Be 0
    }

    It 'on DHIS2 <Version>, <Outcome> NEOIPC_USER_MANAGER from its holders' -ForEach @(
        @{ Version = '2.40.12'; Taken = $true; Outcome = 'takes' }
        @{ Version = '2.41.10'; Taken = $true; Outcome = 'takes' }
        @{ Version = '2.41.10.1'; Taken = $false; Outcome = 'leaves' }
        @{ Version = '2.41.11'; Taken = $false; Outcome = 'leaves' }
        @{ Version = '2.42.7'; Taken = $true; Outcome = 'takes' }
        @{ Version = '2.42.7.1'; Taken = $false; Outcome = 'leaves' }
        @{ Version = '2.43.2'; Taken = $true; Outcome = 'takes' }
        @{ Version = '2.43.2.1'; Taken = $false; Outcome = 'leaves' }
        @{ Version = '2.43.3'; Taken = $false; Outcome = 'leaves' }
        @{ Version = '2.44.0'; Taken = $true; Outcome = 'takes' }
    ) {
        # NEOIPC-COMPAT(dhis2-unchecked-role-grant): see Private/Dhis2Version.ps1.
        $script:state.Version = $Version
        $script:state.Users.Add(@{ id = 'UserMgr0001'; username = 'manager.one'; disabled = $false; userRoles = @(@{ id = 'IeOFqOq8C64' }, @{ id = 'Mzn3a0kje1N' }) })
        $script:state.Users.Add(@{ id = 'UserMgr0002'; username = 'manager.only'; disabled = $false; userRoles = @(@{ id = 'Mzn3a0kje1N' }) })

        $out = @(Update-NeoIPCUserRoleAssignment @script:params -WarningAction SilentlyContinue)

        ((& $script:rolesOf 'UserMgr0001') -ccontains 'Mzn3a0kje1N') | Should -Be (-not $Taken)
        (@($script:state.Writes) -ccontains 'POST api/users/UserMgr0002/disabled') | Should -Be $Taken
        @($script:state.Writes) | Should -Not -Contain 'DELETE api/userRoles/Mzn3a0kje1N'
        if ($Taken) {
            @($out | Where-Object { $_.Target -ceq 'manager.one' }).Detail | Should -BeExactly "takes NEOIPC_USER_MANAGER; DHIS2 $Version is not known to check the roles a user manager grants (GHSA-358v-xm7h-p6h3)"
        }
    }

    It 'clears the self-registration role before the role deletions, when it names a retired role' {
        $script:state.Roles.Add(@{ id = 'UPF7N5ryEUJ'; name = 'Self-registered' })
        $script:state.Configuration = @{ selfRegistrationRole = @{ id = 'UPF7N5ryEUJ'; name = 'Self-registered' } }

        $out = @(Update-NeoIPCUserRoleAssignment @script:params)

        $writes = @($script:state.Writes)
        $clear = [array]::IndexOf($writes, 'DELETE api/configuration/selfRegistrationRole')
        $clear | Should -BeGreaterOrEqual 0
        $clear | Should -BeLessThan ([array]::IndexOf($writes, 'DELETE api/userRoles/UPF7N5ryEUJ'))
        @($writes[0..($clear - 1)] | Where-Object { $_ -clike 'DELETE api/userRoles/*' }).Count | Should -Be 0
        @($out | Where-Object { $_.Action -ceq 'ClearSelfRegistrationRole' }).Target | Should -Be 'Self-registered'
    }

    It 'leaves the self-registration role alone when it names <Case>' -ForEach @(
        @{ Case = 'a current role'; Role = 'IeOFqOq8C64'; HolderRoles = $null }
        @{ Case = 'a retired role that a disabled account keeps'; Role = 'UPF7N5ryEUJ'; HolderRoles = @(@{ id = 'UPF7N5ryEUJ' }) }
    ) {
        $script:state.Roles.Add(@{ id = 'UPF7N5ryEUJ'; name = 'Self-registered' })
        $script:state.Configuration = @{ selfRegistrationRole = @{ id = $Role } }
        if ($HolderRoles) { $script:state.Users.Add(@{ id = 'UserSelf001'; username = 'self.one'; disabled = $false; userRoles = $HolderRoles }) }

        Update-NeoIPCUserRoleAssignment @script:params -WarningAction SilentlyContinue | Out-Null

        @($script:state.Writes) | Should -Not -Contain 'DELETE api/configuration/selfRegistrationRole'
    }

    It 'stops at a failed <Kind>, naming how many writes were made, and a second run with the switch makes only what is left' -ForEach @(
        @{ Kind = 'role deletion'; FailPath = 'api/userRoles/HhPyparp7LL'; Message = "*1 of 5 writes were made before 'DeleteRole Base' failed; run the call again*"
            Second = @('DELETE api/userRoles/HhPyparp7LL', 'DELETE api/userRoles/Ec4B4EEQg2b', 'DELETE api/userRoles/qttHu2VI51O', 'DELETE api/userGroups/zMDKk4Hg20T') }
        @{ Kind = 'role change'; FailPath = 'api/users/UserData001'; Message = "*0 of 5 writes were made before 'ChangeRoles data.one' failed; run the call again*PATCH 'api/users/UserData001' failed with HTTP 409*"
            Second = @('PATCH api/users/UserData001', 'DELETE api/userRoles/HhPyparp7LL', 'DELETE api/userRoles/Ec4B4EEQg2b', 'DELETE api/userRoles/qttHu2VI51O', 'DELETE api/userGroups/zMDKk4Hg20T') }
    ) {
        $script:state.FailPath = $FailPath
        { Update-NeoIPCUserRoleAssignment @script:params -AddReopenToDeleteHolders } | Should -Throw $Message

        $script:state.FailPath = $null
        $script:state.Writes.Clear()
        Update-NeoIPCUserRoleAssignment @script:params -AddReopenToDeleteHolders | Out-Null

        @($script:state.Writes) | Should -Be $Second
        & $script:rolesOf 'UserData001' | Should -Be @('IeOFqOq8C64', 'R2ut3UfHqDZ', 'WZ1uB3z5qjb')
    }

    It 'returns nothing and writes nothing when nothing is left to do' {
        $script:state.Roles = [System.Collections.Generic.List[object]]@($script:state.Roles | Where-Object { $_['code'] })
        $script:state.Groups = [System.Collections.Generic.List[object]]@(@{ id = 'EksssaYw4el'; code = 'NEOIPC_ACCESS' })
        $script:state.Users = [System.Collections.Generic.List[object]]@(@{ id = 'UserData002'; username = 'data.two'; disabled = $false; userRoles = @(@{ id = 'IeOFqOq8C64' }) })

        @(Update-NeoIPCUserRoleAssignment @script:params -AddReopenToDeleteHolders).Count | Should -Be 0
        $script:state.Writes.Count | Should -Be 0
    }

    It 'stops without writing when the reopen role carries its code in other case only' {
        ($script:state.Roles | Where-Object { $_.id -ceq 'WZ1uB3z5qjb' }).code = 'neoipc_reopen'

        { Update-NeoIPCUserRoleAssignment @script:params } | Should -Throw '*no role with the code NEOIPC_REOPEN*'
        $script:state.Writes.Count | Should -Be 0
    }

    It 'leaves a role whose UID differs from a retired role''s only in case with its holder, and plans nothing for it' {
        $script:state.Roles.Add(@{ id = 'hhpyparp7ll'; name = 'Lookalike' })
        $script:state.Users.Add(@{ id = 'UserLook001'; username = 'look.alike'; disabled = $false; userRoles = @(@{ id = 'IeOFqOq8C64' }, @{ id = 'hhpyparp7ll' }) })

        $out = @(Update-NeoIPCUserRoleAssignment @script:params)

        & $script:rolesOf 'UserLook001' | Should -Be @('IeOFqOq8C64', 'hhpyparp7ll')
        @($script:state.Writes | Where-Object { $_ -clike '*UserLook001*' -or $_ -clike '*hhpyparp7ll*' }).Count | Should -Be 0
        @($out | Where-Object { $_.Target -cin 'look.alike', 'Lookalike' }).Count | Should -Be 0
        @($script:state.Roles | Where-Object { $_.id -ceq 'hhpyparp7ll' }).Count | Should -Be 1
    }

    It 'has DHIS2 validate every role change, with the body it then writes, before the first write' {
        $script:state.Users.Add(@{ id = 'UserData003'; username = 'data.three'; disabled = $false; userRoles = @(@{ id = 'qttHu2VI51O' }, @{ id = 'R2ut3UfHqDZ' }) })
        $script:state.Users.Add(@{ id = 'UserSvc0001'; username = 'service.one'; disabled = $false; userRoles = @(@{ id = 'Ec4B4EEQg2b' }) })

        Update-NeoIPCUserRoleAssignment @script:params -AddReopenToDeleteHolders -WarningAction SilentlyContinue | Out-Null

        @($script:state.Validations) | Should -Be @('PATCH api/users/UserData001', 'PATCH api/users/UserData003')
        $script:state.Validated['api/users/UserData001'] | Should -BeExactly (& $script:rolesPatch 'IeOFqOq8C64', 'R2ut3UfHqDZ', 'WZ1uB3z5qjb')
        $script:state.Validated['api/users/UserData003'] | Should -BeExactly (& $script:rolesPatch 'R2ut3UfHqDZ', 'WZ1uB3z5qjb')
        foreach ($p in $script:state.Validated.Keys) { $script:state.Patches[$p] | Should -BeExactly $script:state.Validated[$p] }
        @($script:state.Sequence)[0..1] | Should -Be @('VALIDATE api/users/UserData001', 'VALIDATE api/users/UserData003')
        @($script:state.Sequence | Select-Object -Skip 2 | Where-Object { $_ -clike 'VALIDATE *' }).Count | Should -Be 0
        @($script:state.Writes) | Should -Contain 'POST api/users/UserSvc0001/disabled'
    }

    It 'has DHIS2 validate the role changes under -WhatIf, and writes nothing' {
        $out = @(Update-NeoIPCUserRoleAssignment @script:params -WhatIf)

        @($script:state.Validations) | Should -Be @('PATCH api/users/UserData001')
        $script:state.Writes.Count | Should -Be 0
        @($out | Where-Object { $_.Done }).Count | Should -Be 0
    }

    It 'sends no validation when the plan changes no user''s roles' {
        $script:state.Users = [System.Collections.Generic.List[object]]@(@{ id = 'UserSvc0001'; username = 'service.one'; disabled = $false; userRoles = @(@{ id = 'Ec4B4EEQg2b' }) })

        $out = @(Update-NeoIPCUserRoleAssignment @script:params -WarningAction SilentlyContinue)

        $script:state.Validations.Count | Should -Be 0
        @($out | Where-Object { $_.Action -ceq 'DisableUser' -and $_.Done }).Count | Should -Be 1
    }

    It 'validates every role change, then stops before asking and writes nothing, naming each user DHIS2 refuses with its reasons' {
        $script:state.Users.Add(@{ id = 'UserData003'; username = 'data.three'; disabled = $false; userRoles = @(@{ id = 'qttHu2VI51O' }, @{ id = 'IeOFqOq8C64' }) })
        $script:state.Users.Add(@{ id = 'UserData004'; username = 'data.four'; disabled = $false; userRoles = @(@{ id = 'Ec4B4EEQg2b' }, @{ id = 'IeOFqOq8C64' }) })
        $script:state.Users.Add(@{ id = 'UserSvc0001'; username = 'service.one'; disabled = $false; userRoles = @(@{ id = 'Ec4B4EEQg2b' }) })
        $script:state.Refuse['api/users/UserData001'] = @([pscustomobject]@{ message = 'Property `email` requires a valid email address, was given `data.one@`'; errorCode = 'E4003'; mainKlass = 'org.hisp.dhis.user.User'; errorProperty = 'email' })
        $script:state.Refuse['api/users/UserData004'] = @(
            [pscustomobject]@{ message = 'Value `+00` is not a valid for property `whatsApp`'; errorCode = 'E4027'; mainKlass = 'org.hisp.dhis.user.User'; errorProperty = 'whatsApp' }
            [pscustomobject]@{ message = 'Property `OIDC mapping value` already exists, was given `data.four`.'; errorCode = 'E4054'; mainKlass = 'org.hisp.dhis.user.User'; errorProperty = 'username' })

        $err = $null
        try { Update-NeoIPCUserRoleAssignment @script:params -AddReopenToDeleteHolders -WarningAction SilentlyContinue | Out-Null } catch { $err = $_ }

        $err | Should -Not -BeNullOrEmpty
        $message = $err.Exception.Message
        $message | Should -BeLike '*would refuse to change the roles of 2 users*nothing was written*'
        # DHIS2's messages hold backticks, which a wildcard pattern takes as escapes, so they are matched as plain text.
        $message | Should -Match ([regex]::Escape("`n  data.one: Property ``email`` requires a valid email address, was given ``data.one@`` (E4003)`n"))
        $message | Should -Match ([regex]::Escape("`n  data.four: Value ``+00`` is not a valid for property ``whatsApp`` (E4027); Property ``OIDC mapping value`` already exists, was given ``data.four``. (E4054)`n"))
        $message | Should -BeLike '*Correct each of these users by hand*Users app*run the call again*'
        $message | Should -Not -BeLike '*data.three:*'
        @($script:state.Validations) | Should -Be @('PATCH api/users/UserData001', 'PATCH api/users/UserData003', 'PATCH api/users/UserData004')
        $script:state.Writes.Count | Should -Be 0
    }

    It 'stops without writing when the answer to a validation is <Case>' -ForEach @(
        @{ Case = 'a proxy''s page with HTTP 200'; Response = [pscustomobject]@{ StatusCode = 200; Body = '<html>Sign in</html>' }; Status = 200 }
        @{ Case = 'a gateway''s HTTP 502'; Response = [pscustomobject]@{ StatusCode = 502; Body = '<html>Bad gateway</html>' }; Status = 502 }
        @{ Case = 'a web message with HTTP 200 whose status is not OK'; Response = [pscustomobject]@{ StatusCode = 200; Body = [pscustomobject]@{ httpStatus = 'OK'; httpStatusCode = 200; status = 'WARNING' } }; Status = 200 }
        @{ Case = 'HTTP 409 and ERROR without error reports'; Response = [pscustomobject]@{ StatusCode = 409; Body = [pscustomobject]@{ httpStatus = 'Conflict'; httpStatusCode = 409; status = 'ERROR'; message = 'refused' } }; Status = 409 }
    ) {
        $script:state.Users.Add(@{ id = 'UserData003'; username = 'data.three'; disabled = $false; userRoles = @(@{ id = 'qttHu2VI51O' }, @{ id = 'IeOFqOq8C64' }) })
        $script:state.ValidationAnswer = @{ Path = 'api/users/UserData001'; Response = $Response }

        { Update-NeoIPCUserRoleAssignment @script:params -WarningAction SilentlyContinue } |
            Should -Throw "*validation of 'ChangeRoles data.one' failed before any write, so nothing was written*PATCH 'api/users/UserData001?importMode=VALIDATE' failed with HTTP $Status*"
        $script:state.Writes.Count | Should -Be 0
    }

    It 'stops under -WhatIf too, listing no plan, and names the user DHIS2 refuses' {
        $script:state.Refuse['api/users/UserData001'] = @([pscustomobject]@{ message = 'Value `+00` is not a valid for property `whatsApp`'; errorCode = 'E4027'; mainKlass = 'org.hisp.dhis.user.User'; errorProperty = 'whatsApp' })

        { Update-NeoIPCUserRoleAssignment @script:params -WhatIf } |
            Should -Throw '*would refuse to change the roles of 1 user,*nothing was written*data.one: Value*(E4027)*'
        @($script:state.Validations) | Should -Be @('PATCH api/users/UserData001')
        $script:state.Writes.Count | Should -Be 0
    }

    It 'stops without writing when a validation gets no answer, naming the refusals DHIS2 gave before it' {
        $script:state.Users.Add(@{ id = 'UserData003'; username = 'data.three'; disabled = $false; userRoles = @(@{ id = 'qttHu2VI51O' }, @{ id = 'IeOFqOq8C64' }) })
        $script:state.Refuse['api/users/UserData001'] = @([pscustomobject]@{ message = 'Property `email` requires a valid email address, was given `data.one@`'; errorCode = 'E4003'; mainKlass = 'org.hisp.dhis.user.User'; errorProperty = 'email' })
        $script:state.ValidationUnanswered = 'api/users/UserData003'

        { Update-NeoIPCUserRoleAssignment @script:params -WarningAction SilentlyContinue } |
            Should -Throw "*validation of 'ChangeRoles data.three' failed before any write, so nothing was written: No such host is known.*validated before:*data.one: Property*(E4003)*"
        @($script:state.Validations) | Should -Be @('PATCH api/users/UserData001', 'PATCH api/users/UserData003')
        $script:state.Writes.Count | Should -Be 0
    }
}

Describe 'Update-NeoIPCUserRoleAssignment when PowerShell cannot ask' {
    BeforeAll {
        # A runspace of the scripted host, whose UI fails a question that has no answer left, as a PowerShell started with
        # -NonInteractive fails it. Pester's mocks reach no other runspace, so the module's DHIS2 helpers are replaced in
        # its scope by hand: an instance where one user holds a retired role beside a current one, which plans a role
        # change and the retired role's deletion, and writes and validations that are only recorded.
        . (Join-Path $PSScriptRoot 'ScriptedHost.ps1')
        $script:UrmHost = [NeoIPCTests.ScriptedHost]::new()
        $script:UrmRunspace = [runspacefactory]::CreateRunspace($script:UrmHost)
        $script:UrmRunspace.Open()
        $setup = [powershell]::Create()
        try {
            $setup.Runspace = $script:UrmRunspace
            $manifest = Join-Path (Get-Module NeoIPC-Tools).ModuleBase 'NeoIPC-Tools.psd1'
            [void]$setup.AddScript("Import-Module '$($manifest.Replace("'", "''"))' -Force`n" + @'
function global:Invoke-RestMethod { throw 'A test reached the network.' }
function global:Invoke-WebRequest { throw 'A test reached the network.' }
$global:UrmWrites = [System.Collections.Generic.List[string]]::new()
$global:UrmValidations = [System.Collections.Generic.List[string]]::new()
$global:UrmRefuse = $false
& (Get-Module NeoIPC-Tools) {
    function script:Invoke-NeoIPCDhis2Get {
        [CmdletBinding(SupportsShouldProcess)]
        param($Auth, $Scheme, $Hostname, $Port, $Path, $Fields, $QueryParameters, [switch]$AsHashtable)
        switch -CaseSensitive ($Path) {
            'api/system/info' { @{ version = '2.41.11' } }
            'api/me' { @{ authorities = @('ALL') } }
            'api/systemSettings' { @{ keyCanGrantOwnUserAuthorityGroups = $false } }
            'api/configuration' { @{ selfRegistrationRole = $null } }
            'api/userRoles' {
                @{ userRoles = @(
                        @{ id = 'R2ut3UfHqDZ'; code = 'NEOIPC_DELETE' }
                        @{ id = 'WZ1uB3z5qjb'; code = 'NEOIPC_REOPEN' }
                        @{ id = 'IeOFqOq8C64'; code = 'NEOIPC_DATA_ENTRY' }
                        @{ id = 'HhPyparp7LL'; name = 'Base' }) }
            }
            'api/userGroups' { @{ userGroups = @(@{ id = 'EksssaYw4el'; code = 'NEOIPC_ACCESS' }) } }
            'api/users' { @{ users = @(@{ id = 'UserData001'; username = 'data.one'; disabled = $false; userRoles = @(@{ id = 'HhPyparp7LL' }, @{ id = 'IeOFqOq8C64' }) }) } }
            default { throw "unexpected read of $Path" }
        }
    }
    # Sends nothing where ShouldProcess says no, as the module's helper does, so that a -WhatIf the call passes on
    # reaches it; with $UrmRefuse set, DHIS2 refuses the role change in its validation.
    function script:Invoke-NeoIPCDhis2Patch {
        [CmdletBinding(SupportsShouldProcess)]
        param($Auth, $Scheme, $Hostname, $Port, $Path, $Body, [hashtable]$QueryParameters)
        if (-not $PSCmdlet.ShouldProcess("PATCH $Path")) { return }
        if ($QueryParameters) {
            $global:UrmValidations.Add("PATCH ${Path}?importMode=$($QueryParameters['importMode'])")
            if ($global:UrmRefuse) {
                return [pscustomobject]@{ StatusCode = 409; Body = [pscustomobject]@{ httpStatus = 'Conflict'; httpStatusCode = 409; status = 'ERROR'
                        message = 'One or more errors occurred, please see full details in import report.'
                        response = [pscustomobject]@{ errorReports = @([pscustomobject]@{ message = 'Value `+00` is not a valid for property `whatsApp`'; errorCode = 'E4027' }) } } }
            }
        }
        else { $global:UrmWrites.Add("PATCH $Path") }
        [pscustomobject]@{ StatusCode = 200; Body = [pscustomobject]@{ httpStatus = 'OK'; httpStatusCode = 200; status = 'OK' } }
    }
    function script:Invoke-NeoIPCDhis2Post {
        [CmdletBinding(SupportsShouldProcess)]
        param($Auth, $Scheme, $Hostname, $Port, $Path, $Body, $QueryParameters)
        $global:UrmWrites.Add("POST $Path")
        [pscustomobject]@{ StatusCode = 204; Body = $null }
    }
    function script:Invoke-NeoIPCDhis2Delete {
        [CmdletBinding(SupportsShouldProcess)]
        param($Auth, $Scheme, $Hostname, $Port, $Path, [switch]$AllowUnencrypted, [switch]$AsResponse)
        $global:UrmWrites.Add("DELETE $Path")
        [pscustomobject]@{ StatusCode = 200; Body = [pscustomobject]@{ httpStatus = 'OK'; httpStatusCode = 200; status = 'OK' } }
    }
}
'@)
            [void]$setup.Invoke()
            if ($setup.Streams.Error.Count -gt 0) { throw "Preparing the scripted runspace failed: $($setup.Streams.Error[0])" }
        }
        finally { $setup.Dispose() }

        # Runs the migration in the scripted runspace with the answers and arguments given, as a console runs a line with
        # no try above it, and returns its records, the errors (written or thrown out), the prompts, and the writes made.
        $script:urmRun = {
            param([string[]]$Answers = @(), [string]$Arguments = '', [switch]$Refuse)
            $ui = $script:UrmHost.ScriptedUI
            $ui.Answers.Clear(); $ui.Prompts.Clear(); $ui.Inputs.Clear()
            foreach ($a in $Answers) { $ui.Answers.Enqueue($a) }
            $script:UrmRunspace.SessionStateProxy.GetVariable('UrmWrites').Clear()
            $script:UrmRunspace.SessionStateProxy.GetVariable('UrmValidations').Clear()
            $script:UrmRunspace.SessionStateProxy.SetVariable('UrmRefuse', [bool]$Refuse)
            $ps = [powershell]::Create()
            try {
                $ps.Runspace = $script:UrmRunspace
                [void]$ps.AddScript("Update-NeoIPCUserRoleAssignment -Auth @{ AuthType = 'Token'; Token = 'd2pat_TESTtoken' } -Hostname 'dhis2.example.org' $Arguments")
                $thrown = $null
                $records = try { @($ps.Invoke()) } catch { $thrown = $_; @() }
                $errorRecords = @($ps.Streams.Error)
                if ($thrown) { $errorRecords += $thrown }
                [pscustomobject]@{
                    Records = @($records)
                    Errors  = @($errorRecords | ForEach-Object { $_.Exception.Message } | Select-Object -Unique)
                    Ids     = @($errorRecords | ForEach-Object { $_.FullyQualifiedErrorId } | Where-Object { $_ } | Select-Object -Unique)
                    Prompts = @($ui.Prompts)
                    Writes  = @($script:UrmRunspace.SessionStateProxy.GetVariable('UrmWrites'))
                    Validations = @($script:UrmRunspace.SessionStateProxy.GetVariable('UrmValidations'))
                }
            }
            finally { $ps.Dispose() }
        }
    }
    AfterAll {
        if ($script:UrmRunspace) { $script:UrmRunspace.Dispose() }
    }

    It 'writes nothing and ends at one clean error where nobody can answer the question' {
        $run = & $script:urmRun

        $run.Validations | Should -Be @('PATCH api/users/UserData001?importMode=VALIDATE')
        $run.Writes.Count | Should -Be 0
        $run.Records.Count | Should -Be 0
        # The question reached the host once, so the failure is the missing answer, not a prompt that was never raised.
        $run.Prompts.Count | Should -Be 1
        @($run.Ids | Where-Object { $_ -like 'NeoIPCConfirmationUnavailable*' }).Count | Should -Be 1
        @($run.Errors | Where-Object { $_ -like '*could not ask to confirm*give -Confirm:$false*' }).Count | Should -Be 1
        # One error, so the host's own failure does not reach the caller beside it.
        $run.Errors.Count | Should -Be 1
        @($run.Errors | Where-Object { $_ -like '*Asked with no answer left*' }).Count | Should -Be 0
    }

    It 'writes nothing and ends at one clean error, although the caller passes -ErrorAction SilentlyContinue' {
        $run = & $script:urmRun -Arguments '-ErrorAction SilentlyContinue'

        $run.Writes.Count | Should -Be 0
        $run.Records.Count | Should -Be 0
        $run.Prompts.Count | Should -Be 1
        @($run.Ids | Where-Object { $_ -like 'NeoIPCConfirmationUnavailable*' }).Count | Should -Be 1
        @($run.Errors | Where-Object { $_ -like '*could not ask to confirm*give -Confirm:$false*' }).Count | Should -Be 1
        $run.Errors.Count | Should -Be 1
    }

    It 'asks its one question and makes the writes when the answer is Yes' {
        $run = & $script:urmRun -Answers 'Yes'

        $run.Validations | Should -Be @('PATCH api/users/UserData001?importMode=VALIDATE')
        $run.Writes | Should -Be @('PATCH api/users/UserData001', 'DELETE api/userRoles/HhPyparp7LL')
        @($run.Records | Where-Object { $_.Done }).Count | Should -Be 2
        $run.Prompts.Count | Should -Be 1
    }

    It 'has DHIS2 validate the role change under -WhatIf, which the helpers obey, and asks nothing and writes nothing' {
        $run = & $script:urmRun -Arguments '-WhatIf'

        $run.Validations | Should -Be @('PATCH api/users/UserData001?importMode=VALIDATE')
        $run.Writes.Count | Should -Be 0
        $run.Prompts.Count | Should -Be 0
        @($run.Records | ForEach-Object { $_.Action }) | Should -Be @('ChangeRoles', 'DeleteRole')
        $run.Errors.Count | Should -Be 0
    }

    It 'stops at DHIS2''s refusal before raising the question, so a host that cannot answer is asked nothing, and writes nothing' {
        $run = & $script:urmRun -Refuse

        $run.Validations | Should -Be @('PATCH api/users/UserData001?importMode=VALIDATE')
        $run.Writes.Count | Should -Be 0
        $run.Records.Count | Should -Be 0
        $run.Prompts.Count | Should -Be 0
        $run.Errors.Count | Should -Be 1
        $run.Errors[0] | Should -BeLike '*would refuse to change the roles of 1 user,*nothing was written*data.one: Value*(E4027)*'
    }

    It 'returns the plan and writes nothing when the answer is No, after DHIS2 validated the role change' {
        $run = & $script:urmRun -Answers 'No'

        $run.Validations | Should -Be @('PATCH api/users/UserData001?importMode=VALIDATE')
        $run.Writes.Count | Should -Be 0
        @($run.Records | ForEach-Object { $_.Action }) | Should -Be @('ChangeRoles', 'DeleteRole')
        @($run.Records | Where-Object { $_.Done }).Count | Should -Be 0
        $run.Errors.Count | Should -Be 0
    }
}
