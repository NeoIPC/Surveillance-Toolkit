#Requires -Version 7.6

<#
.SYNOPSIS
Move a DHIS2 instance's users from the retired NeoIPC user roles to the current ones, and delete the retired roles and
groups.

.DESCRIPTION
Run after a deployment of a metadata package that carries the roles and groups of metadata/common/README.md, on an
instance whose users still hold the roles of earlier packages. Its writes, in this order:

  1. changes the roles of every user who holds a role it takes, in one update of that user, which sets the roles the
     user keeps. It takes the retired roles, and the role NEOIPC_USER_MANAGER as well on a DHIS2 release not known to
     check the roles a user manager grants (advisory GHSA-358v-xm7h-p6h3: the check is in 2.41.10.1, 2.42.7.1, and
     2.43.2.1 and the later patches of their lines, and in no 2.40 release up to 2.40.12). With
     -AddReopenToDeleteHolders it also adds NEOIPC_REOPEN to every holder of NEOIPC_DELETE who lacks it. DHIS2 marks
     the sessions of a user whose roles an update changes as expired, which takes effect at the user's next page
     request; an app already open goes on with the old roles until then, so restart DHIS2 after the call to end
     every session;
  2. disables every account that holds no role but those it takes, since DHIS2 refuses to leave a user without a
     role. Such an account keeps its roles, and DHIS2 marks its sessions as expired in the same way;
  3. clears the instance's self-registration role when it names a retired role about to be deleted, since DHIS2
     refuses to delete the role it names;
  4. deletes every retired role that no user holds any more, and the retired user groups.

A role it takes has no successor, so an account loses the rights of the retired roles it holds: one that holds a
current role as well keeps only the rights of its current roles, and one that holds none is disabled. The -WhatIf
plan lists every such account, by the roles taken from it or as one to disable; give each the current roles it needs
by hand before the run, and the run then takes only the retired ones.

The retired roles have no code, so they are found by the UIDs the earlier packages gave them; the current roles by
their codes.

Before it writes anything, it reads the instance and stops when its account is no superuser (authority ALL), when
the package's roles NEOIPC_DELETE and NEOIPC_REOPEN are missing, or when the system setting that lets an account grant
the roles it holds itself (keyCanGrantOwnUserAuthorityGroups) is on or cannot be read, since the user manager's role
relies on it being off.

Then, before it asks and under -WhatIf too, it has DHIS2 validate each role change without writing it. DHIS2 changes
a user's roles by importing the whole user again, so it refuses the change for a user whose stored record fails its
checks, such as an e-mail address or a WhatsApp number it rejects, or an OIDC mapping that another user holds. When
DHIS2 would refuse any change, the call stops without writing anything and names each such user with DHIS2's reasons,
listing no plan: correct each of them by hand, for example in the Users app, and run the call again, with -WhatIf
first to read the plan. A validation that gets no answer, or an answer that is not DHIS2's own, stops the call before
any write as well, naming the refusals found before it. Validating a disabled account's role change ends that
account's sessions, as the change itself does, and stores nothing.

It asks once, listing every write, its impact being High. A later run reads the instance afresh and makes only what
is left to make, so a run stopped by a failure is completed by running it again with the same switches.

.PARAMETER Auth
Credentials, as returned by Resolve-NeoIPCAuth, of a superuser.

.PARAMETER Scheme
http or https. Default https.

.PARAMETER Hostname
The DHIS2 host. Mandatory, with no default, so that every call names the instance it writes to.

.PARAMETER Port
The DHIS2 port. Default: the scheme's.

.PARAMETER AddReopenToDeleteHolders
Also adds the role NEOIPC_REOPEN to every user who holds NEOIPC_DELETE and lacks it. The role that NEOIPC_DELETE
succeeds, Update Delete User, whose UID it keeps, also carried F_UNCOMPLETE_EVENT, which NEOIPC_REOPEN now carries
alone. Give the switch in the run that moves an instance's users off the roles of earlier packages, and in every run
that completes that one after a stop, so that no holder of the earlier role loses the right to reopen a completed
form. Leave it out afterwards: a site may give NEOIPC_DELETE without NEOIPC_REOPEN, and nothing on the instance tells
a holder from before the migration from one given the role later, so a run with the switch gives the reopen role to
both.

.PARAMETER WhatIf
Reads the instance, has DHIS2 validate each role change without writing it, and lists every write without making
any; the returned records then show Done as false. When DHIS2 would refuse a role change, it stops as the call does,
naming the users to correct, and lists no writes. Validating a disabled account's role change ends that account's
sessions, as the change itself does.

.PARAMETER Confirm
Asks once, listing all the writes together; -Confirm:$false writes without asking.

.OUTPUTS
NeoIPC.UserRoleMigrationStep. One record per write: Action (ChangeRoles, DisableUser, ClearSelfRegistrationRole,
DeleteRole, DeleteGroup), Target (a username, a role, or a group), Detail (the roles taken and added, or why), and
Done.

.EXAMPLE
Update-NeoIPCUserRoleAssignment -Auth $auth -Hostname dhis2.example.org -AddReopenToDeleteHolders -WhatIf

Lists what the migration's run would write on the instance, without writing.
#>
function Update-NeoIPCUserRoleAssignment {
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    [OutputType('NeoIPC.UserRoleMigrationStep')]
    param(
        [Parameter(Mandatory)] [hashtable]$Auth,
        [Parameter()] [string]$Scheme = 'https',
        [Parameter(Mandatory)] [string]$Hostname,
        [Parameter()] [Nullable[int]]$Port = $null,
        [Parameter()] [switch]$AddReopenToDeleteHolders
    )

    # Everything runs under Stop, so that a failure ends the call whatever the caller's preference.
    $ErrorActionPreference = 'Stop'
    $Hostname = Resolve-NeoIPCDhis2Hostname -Hostname $Hostname
    $target = Get-NeoIPCDhis2BaseUrl -Scheme $Scheme -Hostname $Hostname -Port $Port
    $endpoint = @{ Auth = $Auth; Hostname = $Hostname }
    if ($Scheme) { $endpoint.Scheme = $Scheme }
    if ($null -ne $Port) { $endpoint.Port = $Port }
    $read = @{ AsHashtable = $true; Confirm = $false; WhatIf = $false }
    # NEOIPC-COMPAT(retired-user-roles): see $script:NeoIPCRetiredUserRoles in Private/MetadataTypeMaps.ps1.
    $retiredRoles = $script:NeoIPCRetiredUserRoles
    $retiredGroups = $script:NeoIPCRetiredUserGroups

    # ---- what the instance holds ---------------------------------------------------------------------------------
    $version = ConvertTo-NeoIPCDhis2Version -Text (Get-NeoIPCDhis2VersionText -Endpoint $endpoint)
    $me = Invoke-NeoIPCDhis2Get @endpoint @read -Path 'api/me' -Fields 'authorities'
    if (@($me['authorities']) -cnotcontains 'ALL') {
        throw [System.InvalidOperationException]::new("The account is no superuser on ${target}: moving users between roles and deleting roles needs the authority ALL, so nothing is written.")
    }
    # DHIS2 answers with the setting under its key, and with its default, false, while the instance stores none
    # (DefaultSystemSettingManager.getSystemSettings), so an answer without the key is none of DHIS2's.
    $setting = Invoke-NeoIPCDhis2Get @endpoint @read -Path 'api/systemSettings' -QueryParameters @{ key = 'keyCanGrantOwnUserAuthorityGroups' }
    if (-not ($setting -is [System.Collections.IDictionary] -and $setting.Contains('keyCanGrantOwnUserAuthorityGroups'))) {
        throw [System.InvalidOperationException]::new("${target} answered without the system setting keyCanGrantOwnUserAuthorityGroups, so whether a user manager could grant the roles it holds itself is unknown; nothing is written.")
    }
    $canGrantOwn = $setting['keyCanGrantOwnUserAuthorityGroups']
    if ($canGrantOwn -eq $true -or [string]$canGrantOwn -eq 'true') {
        throw [System.InvalidOperationException]::new("The system setting keyCanGrantOwnUserAuthorityGroups is on on ${target}, so a user manager could grant the roles it holds itself: switch it off first; nothing is written.")
    }
    $roles = @((Invoke-NeoIPCDhis2Get @endpoint @read -Path 'api/userRoles' -Fields 'id', 'code', 'name')['userRoles'])
    $byCode = [System.Collections.Hashtable]::new([System.StringComparer]::Ordinal)
    foreach ($r in $roles) { if ($r['code']) { $byCode[[string]$r['code']] = [string]$r['id'] } }
    foreach ($code in 'NEOIPC_DELETE', 'NEOIPC_REOPEN') {
        if (-not $byCode.ContainsKey($code)) {
            throw [System.InvalidOperationException]::new("${target} holds no role with the code ${code}: deploy the metadata package that carries it first; nothing is written.")
        }
    }
    $deleteRole = $byCode['NEOIPC_DELETE']; $reopenRole = $byCode['NEOIPC_REOPEN']
    $presentRoles = @($roles | Where-Object { $retiredRoles.Contains([string]$_['id']) } | ForEach-Object { [string]$_['id'] })
    $groups = @((Invoke-NeoIPCDhis2Get @endpoint @read -Path 'api/userGroups' -Fields 'id', 'code')['userGroups'])
    $presentGroups = @($groups | Where-Object { $retiredGroups.Contains([string]$_['id']) } | ForEach-Object { [string]$_['id'] })
    $users = @((Invoke-NeoIPCDhis2Get @endpoint @read -Path 'api/users' -Fields 'id', 'username', 'disabled', 'userRoles[id]')['users'])
    # DHIS2 vetoes deleting the role the configuration names for self-registration (ConfigurationDeletionHandler).
    $configuration = Invoke-NeoIPCDhis2Get @endpoint @read -Path 'api/configuration'
    $selfRegistrationRole = if ($configuration -is [System.Collections.IDictionary] -and $configuration['selfRegistrationRole'] -is [System.Collections.IDictionary]) { [string]$configuration['selfRegistrationRole']['id'] } else { '' }

    # The roles taken from their holders, by UID, with the names the plan shows: the retired ones, and the user
    # manager's where DHIS2 is not known to check what it grants.
    $taken = [System.Collections.Specialized.OrderedDictionary]::new([System.StringComparer]::Ordinal)
    foreach ($r in $retiredRoles.Keys) { $taken[$r] = $retiredRoles[$r] }
    $managerRole = $byCode['NEOIPC_USER_MANAGER']
    $managerReason = $null
    # NEOIPC-COMPAT(dhis2-unchecked-role-grant): see Test-NeoIPCDhis2RoleGrantChecked in Private/Dhis2Version.ps1.
    if ($managerRole -and -not (Test-NeoIPCDhis2RoleGrantChecked -Version $version)) {
        $taken[$managerRole] = 'NEOIPC_USER_MANAGER'
        $managerReason = "DHIS2 $version is not known to check the roles a user manager grants (GHSA-358v-xm7h-p6h3)"
    }

    # ---- the plan --------------------------------------------------------------------------------------------------
    $newStep = { param($Action, $Target, $Detail, $Data) [pscustomobject]@{ PSTypeName = 'NeoIPC.UserRoleMigrationStep'; Action = $Action; Target = $Target; Detail = $Detail; Done = $false; Data = $Data } }
    $changes = [System.Collections.Generic.List[object]]::new()
    $disables = [System.Collections.Generic.List[object]]::new()
    # The taken roles that accounts keep, since they hold no other role, with the usernames of those accounts.
    $stillHeld = [System.Collections.Specialized.OrderedDictionary]::new([System.StringComparer]::Ordinal)
    foreach ($u in $users) {
        $held = @($u['userRoles'] | ForEach-Object { [string]$_['id'] })
        $name = [string]$u['username']
        $removed = @($held | Where-Object { $taken.Contains($_) })
        $kept = @($held | Where-Object { -not $taken.Contains($_) })
        $added = @(if ($AddReopenToDeleteHolders -and $held -ccontains $deleteRole -and $held -cnotcontains $reopenRole) { $reopenRole })
        if ($removed.Count -eq 0 -and $added.Count -eq 0) { continue }
        $names = @($removed | ForEach-Object { $taken[$_] }) -join ', '
        if ($kept.Count -eq 0) {
            foreach ($r in $removed) {
                if (-not $stillHeld.Contains($r)) { $stillHeld[$r] = [System.Collections.Generic.List[string]]::new() }
                $stillHeld[$r].Add($name)
            }
            if (-not $u['disabled']) { $disables.Add((& $newStep 'DisableUser' $name "holds no role but $names; DHIS2 refuses to leave a user without a role" @{ User = [string]$u['id'] })) }
            continue
        }
        $detail = @(
            if ($removed.Count -gt 0) { "takes $names" }
            if ($added.Count -gt 0) { 'adds NEOIPC_REOPEN, as the holder of NEOIPC_DELETE' }
            if ($managerReason -and $removed -ccontains $managerRole) { $managerReason }
        ) -join '; '
        $patch = ConvertTo-Json -Depth 100 -Compress -InputObject @([ordered]@{ op = 'replace'; path = '/userRoles'; value = @(@($kept + $added) | ForEach-Object { [ordered]@{ id = $_ } }) })
        $changes.Add((& $newStep 'ChangeRoles' $name $detail @{ User = [string]$u['id']; Patch = $patch }))
    }
    $steps = [System.Collections.Generic.List[object]]::new()
    $steps.AddRange($changes)
    $steps.AddRange($disables)
    $deletions = [System.Collections.Generic.List[object]]::new()
    foreach ($r in $presentRoles) {
        if ($stillHeld.Contains($r)) {
            Write-Warning "The retired role '$($retiredRoles[$r])' stays on ${target}, since DHIS2 refuses both to leave a user without a role and to delete a role that a user holds, and these accounts hold it and no role the migration keeps: $($stillHeld[$r] -join ', '). A later run takes it from such an account once the account holds a current role, and deletes it once no account holds it."
            continue
        }
        if ($r -ceq $selfRegistrationRole) {
            $steps.Add((& $newStep 'ClearSelfRegistrationRole' $retiredRoles[$r] 'the instance names it for self-registration, which DHIS2 keeps from being deleted' @{}))
        }
        $deletions.Add((& $newStep 'DeleteRole' $retiredRoles[$r] 'no user holds it' @{ Role = $r }))
    }
    $steps.AddRange($deletions)
    foreach ($g in $presentGroups) { $steps.Add((& $newStep 'DeleteGroup' $retiredGroups[$g] 'retired with the roles of earlier packages' @{ Group = $g })) }

    $output = { foreach ($s in $steps) { $s.PSObject.Properties.Remove('Data'); $s } }
    if ($steps.Count -eq 0) { return }

    # ---- DHIS2's validation of the role changes, before the question -----------------------------------------------
    # DHIS2 applies a user's JSON Patch by importing the whole patched user through the metadata import, which checks
    # every property the user holds, not only its roles, so a user whose stored record fails that check refuses the
    # change: an e-mail address the schema rejects (E4003), a WhatsApp number it rejects (E4027), an OIDC mapping that
    # another user holds while linked accounts are off (E4054). The same patch with importMode=VALIDATE runs the same
    # checks and writes nothing: AbstractCrudController.patchObject takes the import parameters from the request's query
    # parameters, and DefaultObjectBundleService.commit returns before any write in that mode, the user hooks that mark
    # sessions as expired included. A validation that passes still reaches UserController.postPatchEntity, which for a
    # patch of the roles only ends the sessions of a user who is disabled already. So every role change is validated
    # first, under -WhatIf and before a No too, and one refusal stops the call before any write; DHIS2 refuses with HTTP
    # 409 and a web message whose status is ERROR and whose response holds the error reports. No other write re-imports
    # a user: disabling one (UserController.disableUser) and clearing the self-registration role
    # (ConfigurationController.removeSelfRegistrationRole) write without the metadata import, and the deletion of a role
    # or a group imports that role or group with the strategy DELETE, whose validation runs only the security and
    # deletion checks (ServiceConfig). All of this holds in 2.40.12 and 2.41.11.
    $refusals = [System.Collections.Generic.List[string]]::new()
    foreach ($s in $changes) {
        $path = "api/users/$($s.Data.User)"
        # Any failure of a validation, a request that gets no answer included, ends the call with the refusals found
        # before it, so that one run names every user it has reached.
        try {
            $validation = Invoke-NeoIPCDhis2Patch @endpoint -Path $path -Body $s.Data.Patch -QueryParameters @{ importMode = 'VALIDATE' } -WhatIf:$false -Confirm:$false
            $body = $validation.Body
            $parsed = if ($body -is [string]) { try { $body | ConvertFrom-Json -AsHashtable -ErrorAction Stop } catch { $null } }
            elseif ($null -ne $body) { ConvertTo-Json -InputObject $body -Depth 100 -Compress | ConvertFrom-Json -AsHashtable }
            $reports = @(if ($validation.StatusCode -eq 409 -and $parsed -is [System.Collections.IDictionary] -and $parsed['status'] -ceq 'ERROR' -and $parsed['response'] -is [System.Collections.IDictionary]) {
                    $parsed['response']['errorReports'] | Where-Object { $_ -is [System.Collections.IDictionary] -and $_['message'] }
                })
            if ($reports.Count -eq 0) { Assert-NeoIPCDhis2WriteOk -Response $validation -Path "${path}?importMode=VALIDATE" -Auth $Auth -Method 'PATCH' }
        }
        catch {
            $earlier = if ($refusals.Count -gt 0) { "`nDHIS2 would refuse to change the roles of these users, validated before:`n$($refusals -join "`n")" } else { '' }
            throw [System.InvalidOperationException]::new("On ${target}, the validation of 'ChangeRoles $($s.Target)' failed before any write, so nothing was written: $($_.Exception.Message)$earlier", $_.Exception)
        }
        if ($reports.Count -gt 0) {
            $refusals.Add("  $($s.Target): $(@($reports | ForEach-Object { "$($_['message'])$(if ($_['errorCode']) { " ($($_['errorCode']))" })" }) -join '; ')")
        }
    }
    if ($refusals.Count -gt 0) {
        throw [System.InvalidOperationException]::new("DHIS2 on ${target} would refuse to change the roles of $($refusals.Count) $(if ($refusals.Count -eq 1) { 'user' } else { 'users' }), since it checks each user's whole stored record when it changes the user's roles, so nothing was written:`n$($refusals -join "`n")`nCorrect each of these users by hand, for example in the Users app, and run the call again.")
    }

    $counts = $steps | Group-Object Action | ForEach-Object { "$($_.Count) $($_.Name)" }
    $listing = @($steps | ForEach-Object { "  $($_.Action) $($_.Target): $($_.Detail)" }) -join "`n"
    # A host that cannot present the question (one run with -NonInteractive or with its input closed) raises an
    # exception, which the catch carries to one terminating error here, before any write, saying how to write without
    # asking. -WhatIf and a No answer return $false and write nothing; -Confirm:$false answers Yes.
    $confirmed = $true
    try {
        $confirmed = $PSCmdlet.ShouldProcess("On ${target} ($($counts -join ', ')):`n$listing", "Write this on ${target}?`n$listing", 'Moving users to the current NeoIPC roles')
    }
    catch {
        $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new(
            [System.InvalidOperationException]::new("PowerShell could not ask to confirm the writes on ${target}, so nothing was written: give -Confirm:`$false to write without asking.", $_.Exception),
            'NeoIPCConfirmationUnavailable', 'InvalidOperation', $target))
    }
    if (-not $confirmed) {
        & $output
        return
    }

    # ---- the writes, in the order of the plan --------------------------------------------------------------------
    # Each write accepts only DHIS2's own answer of success, so that a proxy's or a sign-in page's 200 does not mark a
    # write Done that never reached DHIS2: a JSON Patch of a user and the deletion of a role or a group answer HTTP 200
    # with a web message whose status is OK, disabling a user and clearing the self-registration role HTTP 204 with no
    # body (AbstractCrudController.patchObject and deleteObject, UserController.disableUser,
    # ConfigurationController.removeSelfRegistrationRole, 2.40.12 and 2.41.11).
    $done = 0
    foreach ($s in $steps) {
        $d = $s.Data
        try {
            switch ($s.Action) {
                'ChangeRoles' {
                    # One update of the user through the metadata import, whose user hook marks the user's sessions
                    # as expired when its roles change (UserObjectBundleHook.preUpdate and postUpdate); the
                    # role-membership endpoints change the roles without marking them.
                    $path = "api/users/$($d.User)"
                    Assert-NeoIPCDhis2WriteOk -Response (Invoke-NeoIPCDhis2Patch @endpoint -Path $path -Body $d.Patch -Confirm:$false) -Path $path -Auth $Auth -Method 'PATCH'
                }
                'DisableUser' {
                    $path = "api/users/$($d.User)/disabled"
                    Assert-NeoIPCDhis2WriteOk -Response (Invoke-NeoIPCDhis2Post @endpoint -Path $path -Confirm:$false) -Path $path -Auth $Auth -NoContent
                }
                'ClearSelfRegistrationRole' {
                    $path = 'api/configuration/selfRegistrationRole'
                    Assert-NeoIPCDhis2WriteOk -Response (Invoke-NeoIPCDhis2Delete @endpoint -Path $path -AllowUnencrypted -AsResponse -Confirm:$false) -Path $path -Auth $Auth -Method 'DELETE' -NoContent
                }
                'DeleteRole' {
                    $path = "api/userRoles/$($d.Role)"
                    Assert-NeoIPCDhis2WriteOk -Response (Invoke-NeoIPCDhis2Delete @endpoint -Path $path -AllowUnencrypted -AsResponse -Confirm:$false) -Path $path -Auth $Auth -Method 'DELETE'
                }
                'DeleteGroup' {
                    $path = "api/userGroups/$($d.Group)"
                    Assert-NeoIPCDhis2WriteOk -Response (Invoke-NeoIPCDhis2Delete @endpoint -Path $path -AllowUnencrypted -AsResponse -Confirm:$false) -Path $path -Auth $Auth -Method 'DELETE'
                }
            }
        }
        catch {
            throw [System.InvalidOperationException]::new("On ${target}, $done of $($steps.Count) writes were made before '$($s.Action) $($s.Target)' failed; run the call again to make the rest: $($_.Exception.Message)", $_.Exception)
        }
        $s.Done = $true
        $done++
    }
    & $output
}
