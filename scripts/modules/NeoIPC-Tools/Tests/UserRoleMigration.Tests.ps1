#Requires -Version 7.6

<#
.SYNOPSIS
    Pester tests for Update-NeoIPCUserRoleAssignment.

.DESCRIPTION
    The DHIS2 reads and writes are mocked at the module's HTTP helpers, with an instance of the tests' own: the current
    roles by code, the retired roles and groups by the UIDs the earlier packages gave them, and users holding them in
    the combinations a migration meets. The writes change that instance and answer as DHIS2 2.40.12 and 2.41.11 do:
    adding a user to a role and disabling a user with HTTP 204 and no body (UserRoleController.addUserToRole,
    UserController.disableUser), so that a second run reads what the first one left. Each case checks what the call
    writes, in which order, and what it refuses before writing anything.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/UserRoleMigration.Tests.ps1
#>

Import-Module (Join-Path $PSScriptRoot '..') -Force

Describe 'Update-NeoIPCUserRoleAssignment' {
    BeforeEach {
        $s = @{
            Version       = '2.41.11'
            Me            = @('ALL')
            Setting       = @{}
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
            FailPath      = $null
            Answer        = $null
        }
        $script:state = $s
        $script:params = @{ Auth = @{ AuthType = 'Token'; Token = 'x' }; Hostname = 'dhis2.example.org'; Confirm = $false }
        InModuleScope NeoIPC-Tools -Parameters @{ Scenario = $s } {
            $script:MigrationTestScenario = $Scenario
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
            Mock Invoke-NeoIPCDhis2Post {
                $s = $script:MigrationTestScenario
                $s.Writes.Add("POST $Path")
                if ($s.FailPath -ceq $Path) { return [pscustomobject]@{ StatusCode = 409; Body = [pscustomobject]@{ httpStatus = 'Conflict'; httpStatusCode = 409; status = 'ERROR'; message = 'refused' } } }
                if ($null -ne $s.Answer) { return $s.Answer }
                if ($Path -cmatch '^api/userRoles/(\w+)/users/(\w+)$') {
                    $role = $Matches[1]
                    $user = $s.Users | Where-Object { $_.id -ceq $Matches[2] }
                    $user.userRoles = @($user.userRoles) + @(@{ id = $role })
                }
                elseif ($Path -cmatch '^api/users/(\w+)/disabled$') { ($s.Users | Where-Object { $_.id -ceq $Matches[1] }).disabled = $true }
                else { throw "unexpected POST $Path" }
                [pscustomobject]@{ StatusCode = 204; Body = $null }
            }
            Mock Invoke-NeoIPCDhis2Delete {
                $s = $script:MigrationTestScenario
                $s.Writes.Add("DELETE $Path")
                if ($s.FailPath -ceq $Path) { throw 'DHIS2 refused the delete' }
                if ($Path -cmatch '^api/userRoles/(\w+)/users/(\w+)$') {
                    $role = $Matches[1]
                    $user = $s.Users | Where-Object { $_.id -ceq $Matches[2] }
                    $user.userRoles = @($user.userRoles | Where-Object { $_.id -cne $role })
                }
                elseif ($Path -cmatch '^api/userRoles/(\w+)$') { $id = $Matches[1]; [void]$s.Roles.RemoveAll([Predicate[object]] { param($r) $r.id -ceq $id }) }
                elseif ($Path -cmatch '^api/userGroups/(\w+)$') { $id = $Matches[1]; [void]$s.Groups.RemoveAll([Predicate[object]] { param($g) $g.id -ceq $id }) }
                elseif ($Path -ceq 'api/configuration/selfRegistrationRole') { $s.Configuration.selfRegistrationRole = $null }
                else { throw "unexpected DELETE $Path" }
            }
        }
    }

    It 'adds the reopen role to the delete role''s holders first, then removes the retired roles, then deletes the unheld ones and the retired groups' {
        $out = @(Update-NeoIPCUserRoleAssignment @script:params)

        @($script:state.Writes) | Should -Be @(
            'POST api/userRoles/WZ1uB3z5qjb/users/UserData001'
            'DELETE api/userRoles/HhPyparp7LL/users/UserData001'
            'DELETE api/userRoles/HhPyparp7LL'
            'DELETE api/userRoles/Ec4B4EEQg2b'
            'DELETE api/userRoles/qttHu2VI51O'
            'DELETE api/userGroups/zMDKk4Hg20T')
        @($out | ForEach-Object { $_.Action }) | Should -Be @('AddRole', 'RemoveRole', 'DeleteRole', 'DeleteRole', 'DeleteRole', 'DeleteGroup')
        @($out | Where-Object { -not $_.Done }).Count | Should -Be 0
        $out[0].PSObject.TypeNames[0] | Should -BeExactly 'NeoIPC.UserRoleMigrationStep'
        $out[0].PSObject.Properties.Name | Should -Be @('Action', 'Target', 'Detail', 'Done')
    }

    It 'takes DHIS2''s answer of HTTP 204 with an empty body to a role addition and a disabling as success' {
        $script:state.Users.Add(@{ id = 'UserSvc0001'; username = 'service.one'; disabled = $false; userRoles = @(@{ id = 'Ec4B4EEQg2b' }) })
        $script:state.Answer = [pscustomobject]@{ StatusCode = 204; Body = '' }

        $out = @(Update-NeoIPCUserRoleAssignment @script:params -WarningAction SilentlyContinue)

        @($out | Where-Object { $_.Action -cin 'AddRole', 'DisableUser' -and $_.Done }).Count | Should -Be 2
    }

    It 'refuses an answer to a role addition that is not DHIS2''s HTTP 204, such as a proxy''s page, and names the method' {
        $script:state.Answer = [pscustomobject]@{ StatusCode = 200; Body = '<html>Gateway</html>' }

        { Update-NeoIPCUserRoleAssignment @script:params } | Should -Throw "*0 of 6 writes were made before 'AddRole data.one' failed*POST 'api/userRoles/WZ1uB3z5qjb/users/UserData001' failed with HTTP 200*not DHIS2's*"
    }

    It 'disables a user whom the removal would leave without a role, keeps its roles, and keeps those roles' {
        $script:state.Users.Add(@{ id = 'UserSvc0001'; username = 'service.one'; disabled = $false; userRoles = @(@{ id = 'Ec4B4EEQg2b' }, @{ id = 'qttHu2VI51O' }) })

        $out = @(Update-NeoIPCUserRoleAssignment @script:params -WarningVariable warned -WarningAction SilentlyContinue)

        @($script:state.Writes) | Should -Contain 'POST api/users/UserSvc0001/disabled'
        @($script:state.Writes | Where-Object { $_ -like '*/users/UserSvc0001' }).Count | Should -Be 0
        @($script:state.Writes) | Should -Not -Contain 'DELETE api/userRoles/Ec4B4EEQg2b'
        @($script:state.Writes) | Should -Not -Contain 'DELETE api/userRoles/qttHu2VI51O'
        @($script:state.Writes) | Should -Contain 'DELETE api/userRoles/HhPyparp7LL'
        @($warned | Where-Object { "$_" -like "The retired role 'Nothing' stays*" }).Count | Should -Be 1
        @($out | Where-Object { $_.Action -ceq 'DisableUser' }).Target | Should -Be 'service.one'
    }

    It 'leaves a disabled user disabled without writing to it' {
        $script:state.Users.Add(@{ id = 'UserSvc0001'; username = 'service.one'; disabled = $true; userRoles = @(@{ id = 'Ec4B4EEQg2b' }) })

        Update-NeoIPCUserRoleAssignment @script:params -WarningAction SilentlyContinue | Out-Null

        @($script:state.Writes | Where-Object { $_ -like '*UserSvc0001*' }).Count | Should -Be 0
    }

    It 'writes nothing and stops when <Case>' -ForEach @(
        @{ Case = 'the account is no superuser'; Set = { $script:state.Me = @('F_USER_ADD') }; Message = '*no superuser*' }
        @{ Case = 'the setting lets an account grant its own roles'; Set = { $script:state.Setting = @{ keyCanGrantOwnUserAuthorityGroups = $true } }; Message = '*keyCanGrantOwnUserAuthorityGroups is on*' }
        @{ Case = 'the package''s reopen role is missing'; Set = { [void]$script:state.Roles.RemoveAll([Predicate[object]] { param($r) $r.code -ceq 'NEOIPC_REOPEN' }) }; Message = '*no role with the code NEOIPC_REOPEN*' }
    ) {
        & $Set
        { Update-NeoIPCUserRoleAssignment @script:params } | Should -Throw $Message
        $script:state.Writes.Count | Should -Be 0
    }

    It 'lists every write under -WhatIf without making one' {
        $out = @(Update-NeoIPCUserRoleAssignment @script:params -WhatIf)

        $script:state.Writes.Count | Should -Be 0
        $out.Count | Should -Be 6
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
        $script:state.Version = $Version
        $script:state.Users.Add(@{ id = 'UserMgr0001'; username = 'manager.one'; disabled = $false; userRoles = @(@{ id = 'IeOFqOq8C64' }, @{ id = 'Mzn3a0kje1N' }) })
        $script:state.Users.Add(@{ id = 'UserMgr0002'; username = 'manager.only'; disabled = $false; userRoles = @(@{ id = 'Mzn3a0kje1N' }) })

        Update-NeoIPCUserRoleAssignment @script:params -WarningAction SilentlyContinue | Out-Null

        (@($script:state.Writes) -ccontains 'DELETE api/userRoles/Mzn3a0kje1N/users/UserMgr0001') | Should -Be $Taken
        (@($script:state.Writes) -ccontains 'POST api/users/UserMgr0002/disabled') | Should -Be $Taken
        @($script:state.Writes) | Should -Not -Contain 'DELETE api/userRoles/Mzn3a0kje1N'
    }

    It 'clears the self-registration role before deleting the retired role it names, and only then' {
        $script:state.Roles.Add(@{ id = 'UPF7N5ryEUJ'; name = 'Self-registered' })
        $script:state.Configuration = @{ selfRegistrationRole = @{ id = 'UPF7N5ryEUJ'; name = 'Self-registered' } }

        $out = @(Update-NeoIPCUserRoleAssignment @script:params)

        $writes = @($script:state.Writes)
        $clear = [array]::IndexOf($writes, 'DELETE api/configuration/selfRegistrationRole')
        $clear | Should -BeGreaterOrEqual 0
        $writes[$clear + 1] | Should -BeExactly 'DELETE api/userRoles/UPF7N5ryEUJ'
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

    It 'stops at a failed <Kind>, naming how many writes were made, and a second run makes only what is left' -ForEach @(
        @{ Kind = 'role deletion'; FailPath = 'api/userRoles/HhPyparp7LL'; Message = "*2 of 6 writes were made before 'DeleteRole Base' failed; run the call again*"
            Second = @('DELETE api/userRoles/HhPyparp7LL', 'DELETE api/userRoles/Ec4B4EEQg2b', 'DELETE api/userRoles/qttHu2VI51O', 'DELETE api/userGroups/zMDKk4Hg20T') }
        @{ Kind = 'role addition'; FailPath = 'api/userRoles/WZ1uB3z5qjb/users/UserData001'; Message = "*0 of 6 writes were made before 'AddRole data.one' failed; run the call again*HTTP 409*"
            Second = @('POST api/userRoles/WZ1uB3z5qjb/users/UserData001', 'DELETE api/userRoles/HhPyparp7LL/users/UserData001', 'DELETE api/userRoles/HhPyparp7LL', 'DELETE api/userRoles/Ec4B4EEQg2b', 'DELETE api/userRoles/qttHu2VI51O', 'DELETE api/userGroups/zMDKk4Hg20T') }
    ) {
        $script:state.FailPath = $FailPath
        { Update-NeoIPCUserRoleAssignment @script:params } | Should -Throw $Message

        $script:state.FailPath = $null
        $script:state.Writes.Clear()
        Update-NeoIPCUserRoleAssignment @script:params | Out-Null

        @($script:state.Writes) | Should -Be $Second
    }

    It 'returns nothing and writes nothing when nothing is left to do' {
        $script:state.Roles = [System.Collections.Generic.List[object]]@($script:state.Roles | Where-Object { $_['code'] })
        $script:state.Groups = [System.Collections.Generic.List[object]]@(@{ id = 'EksssaYw4el'; code = 'NEOIPC_ACCESS' })
        $script:state.Users = [System.Collections.Generic.List[object]]@(@{ id = 'UserData002'; username = 'data.two'; disabled = $false; userRoles = @(@{ id = 'IeOFqOq8C64' }) })

        @(Update-NeoIPCUserRoleAssignment @script:params).Count | Should -Be 0
        $script:state.Writes.Count | Should -Be 0
    }
}

Describe 'Update-NeoIPCUserRoleAssignment when PowerShell cannot ask' {
    BeforeAll {
        # A runspace of the scripted host, whose UI fails a question that has no answer left, as a PowerShell started with
        # -NonInteractive fails it. Pester's mocks reach no other runspace, so the module's DHIS2 helpers are replaced in
        # its scope by hand: an instance where one user holds a retired role beside a current one, which plans a role
        # removal and the retired role's deletion, and writes that are only recorded.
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
& (Get-Module NeoIPC-Tools) {
    function script:Invoke-NeoIPCDhis2Get {
        [CmdletBinding(SupportsShouldProcess)]
        param($Auth, $Scheme, $Hostname, $Port, $Path, $Fields, $QueryParameters, [switch]$AsHashtable)
        switch -CaseSensitive ($Path) {
            'api/system/info' { @{ version = '2.41.11' } }
            'api/me' { @{ authorities = @('ALL') } }
            'api/systemSettings' { @{} }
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
    function script:Invoke-NeoIPCDhis2Post {
        [CmdletBinding(SupportsShouldProcess)]
        param($Auth, $Scheme, $Hostname, $Port, $Path, $Body, $QueryParameters)
        $global:UrmWrites.Add("POST $Path")
        [pscustomobject]@{ StatusCode = 204; Body = $null }
    }
    function script:Invoke-NeoIPCDhis2Delete {
        [CmdletBinding(SupportsShouldProcess)]
        param($Auth, $Scheme, $Hostname, $Port, $Path, [switch]$AllowUnencrypted)
        $global:UrmWrites.Add("DELETE $Path")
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
            param([string[]]$Answers = @(), [string]$Arguments = '')
            $ui = $script:UrmHost.ScriptedUI
            $ui.Answers.Clear(); $ui.Prompts.Clear(); $ui.Inputs.Clear()
            foreach ($a in $Answers) { $ui.Answers.Enqueue($a) }
            $script:UrmRunspace.SessionStateProxy.GetVariable('UrmWrites').Clear()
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

        $run.Writes | Should -Be @('DELETE api/userRoles/HhPyparp7LL/users/UserData001', 'DELETE api/userRoles/HhPyparp7LL')
        @($run.Records | Where-Object { $_.Done }).Count | Should -Be 2
        $run.Prompts.Count | Should -Be 1
    }

    It 'returns the plan and writes nothing when the answer is No' {
        $run = & $script:urmRun -Answers 'No'

        $run.Writes.Count | Should -Be 0
        @($run.Records | ForEach-Object { $_.Action }) | Should -Be @('RemoveRole', 'DeleteRole')
        @($run.Records | Where-Object { $_.Done }).Count | Should -Be 0
        $run.Errors.Count | Should -Be 0
    }
}
