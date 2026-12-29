#Requires -Version 7.6

<#
.SYNOPSIS
    Content lints over the authored metadata directory, as opposed to module logic.

.DESCRIPTION
    These read the real committed files under the authored metadata directory, its CSVs and the infectious-agent
    list, and the translation template built from them, and catch content drift that a synthetic fixture cannot. That
    is the distinction from Metadata.Tests.ps1 and InfectiousAgentValidation.Tests.ps1, which exercise module logic
    against fixtures they construct themselves.

    The motivating defect is worth keeping in view: six SSI organism rules were attached to the BSI program
    stage rather than the SSI one. They were dead — they could never fire — yet every offline gate and the
    end-to-end suite passed, because "attached to a stage whose fields do not exist, so never fires" is
    indistinguishable from "correctly does nothing" unless something cross-references the rule's name
    against its stage. A green suite proves a failure absent, not a safeguard unnecessary; this is the
    cross-reference that would have caught it.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/MetadataContent.Tests.ps1
#>

# The infectious-agent checks are private module functions, reached through InModuleScope, which needs the module
# imported during Pester's discovery phase, so at file top.
Import-Module (Join-Path $PSScriptRoot '..') -Force

Describe 'Program-rule name vs programStage consistency (metadata/common)' {
    BeforeAll {
        $common = (Resolve-Path (Join-Path $PSScriptRoot '../../../../metadata/common')).Path
        $rules = Import-Csv (Join-Path $common 'programRules.csv')

        # NEOIPC_CORE program-stage display name -> the stage TOKEN embedded in that stage's
        # NEOIPC_<TOKEN>_<field> data-element codes (and, by the same convention, in every rule NAME on that stage).
        $stageNameToToken = @{
            'Admission'                 = 'ADMISSION'
            'Surgical Procedure'        = 'SURGERY'
            'Primary Sepsis/BSI'        = 'BSI'
            'Necrotizing enterocolitis' = 'NEC'
            'Surgical Site Infection'   = 'SSI'
            'Pneumonia'                 = 'HAP'
            'Surveillance-End'          = 'SURVEILLANCE_END'
        }
        $stageIdToToken = @{}
        foreach ($s in Import-Csv (Join-Path $common 'programStages.csv')) {
            $tok = $stageNameToToken[$s.name]
            if (-not $tok) { throw "Unmapped program-stage name '$($s.name)' - add it to stageNameToToken." }
            $stageIdToToken[$s.id] = $tok
        }

        # Rule NAME prefix -> the stage token it declares. 'Patient' == enrollment level (no programStage).
        $namePrefixes = @(
            @('SSI ', 'SSI'), @('BSI ', 'BSI'), @('HAP ', 'HAP'), @('NEC ', 'NEC'),
            @('Admission ', 'ADMISSION'), @('Surgical Procedure ', 'SURGERY'), @('SURGERY ', 'SURGERY'),
            @('Surveillance end ', 'SURVEILLANCE_END'), @('Patient ', 'PATIENT'))

        $unmapped = [System.Collections.Generic.List[string]]::new()
        $mismatches = [System.Collections.Generic.List[string]]::new()
        foreach ($r in $rules) {
            $name = [string]$r.name
            $nameTok = $null
            if ($name.StartsWith('NeoIPC ')) {
                $rest = $name.Substring(7)
                foreach ($p in $namePrefixes) { if ($rest.StartsWith($p[0])) { $nameTok = $p[1]; break } }
            }
            if (-not $nameTok) { $unmapped.Add($name); continue }
            $expected = if ($nameTok -eq 'PATIENT') { 'ENROL' } else { $nameTok }
            $actual = if ([string]::IsNullOrEmpty($r.programStage)) { 'ENROL' } else { $stageIdToToken[$r.programStage] }
            if ($expected -ne $actual) { $mismatches.Add("$name : name says $expected, runs on $actual") }
        }
        $script:Unmapped = $unmapped
        $script:Mismatches = $mismatches
    }

    It 'every program-rule name declares a recognised NeoIPC <stage> prefix' {
        $script:Unmapped.Count | Should -Be 0 -Because ('unmapped rule names: ' + ($script:Unmapped -join ' | '))
    }

    It "each rule's name-declared stage equals its programStage (no mis-assignment; no allow-listed exceptions)" {
        $script:Mismatches.Count | Should -Be 0 -Because ('name/stage mismatches: ' + ($script:Mismatches -join ' | '))
    }
}

Describe 'First-class code constraints (metadata/common)' {
    # Guards the DHIS2 hard code constraints against the REAL committed directory - hand-authored AND generated codes
    # together, per type. The generator-only whole-surface check in Metadata.Tests.ps1 cannot see a hand code, a
    # config/indicator code, or a hand-vs-generated collision. This lint does, so a future edit introducing a
    # 51-char, malformed, or duplicate code fails here instead of as an import-blocking E4001 at deploy. The 50-char
    # cap and per-type uniqueness are universal DHIS2 rules; the ^[A-Z][A-Z0-9_]*$ shape is the NeoIPC scheme for the
    # first-class types whose NEOIPC_ codes NeoIPC authors (options / antibiotic-domain codes have their own schemes
    # and are only length/uniqueness-checked).
    BeforeAll {
        $common = (Resolve-Path (Join-Path $PSScriptRoot '../../../../metadata/common')).Path
        $script:CodesByType = [ordered]@{}
        foreach ($csv in Get-ChildItem -LiteralPath $common -Filter '*.csv') {
            $rows = @(Import-Csv -LiteralPath $csv.FullName)
            if ($rows.Count -eq 0 -or -not ($rows[0].PSObject.Properties.Name -contains 'code')) { continue }
            $codes = @($rows | ForEach-Object { [string]$_.code } | Where-Object { $_ -ne '' })
            if ($codes.Count) { $script:CodesByType[$csv.BaseName] = $codes }
        }
        # The first-class types whose NEOIPC_ codes NeoIPC authors; they must match the code scheme.
        $script:NeoIPCSchemeTypes = @('programRules', 'programRuleVariables', 'programStages', 'programStageSections',
            'programSections', 'organisationUnitLevels', 'trackedEntityTypes', 'programIndicators')
    }

    It 'no code exceeds the DHIS2 50-character cap (E4001) in any type' {
        $over = foreach ($t in $script:CodesByType.Keys) {
            foreach ($c in $script:CodesByType[$t]) { if ($c.Length -gt 50) { "$t/$c ($($c.Length))" } }
        }
        @($over) | Should -BeNullOrEmpty -Because ('over-length codes: ' + (@($over) -join ' | '))
    }

    It 'codes are unique within each type (DHIS2 per-type unique constraint)' {
        $dups = foreach ($t in $script:CodesByType.Keys) {
            if ($t -eq 'options') { continue }   # an option's code is unique per optionSet, not per type
            foreach ($x in @($script:CodesByType[$t] | Group-Object | Where-Object Count -gt 1)) { "$t/$($x.Name) x$($x.Count)" }
        }
        @($dups) | Should -BeNullOrEmpty -Because ('duplicate codes: ' + (@($dups) -join ' | '))
    }

    It 'first-class NeoIPC codes match ^[A-Z][A-Z0-9_]*$' {
        $bad = foreach ($t in $script:NeoIPCSchemeTypes) {
            if (-not $script:CodesByType.Contains($t)) { continue }
            foreach ($c in $script:CodesByType[$t]) { if ($c -notmatch '^[A-Z][A-Z0-9_]*$') { "$t/$c" } }
        }
        @($bad) | Should -BeNullOrEmpty -Because ('malformed codes: ' + (@($bad) -join ' | '))
    }
}

Describe 'Retired HAP aggregate rule ships inert (metadata/common)' {
    # The retired aggregate (docs/metadata-deployment.md §5) must reach production inert under its DEPLOYED UID:
    # the write lands on the live rule, the deployment deletes its actions, and clients reload it inert. A row
    # whose id differs from the deployed UID other than in case would stand beside the deployed rule as a second
    # one (E4057); a case variant is refused by the read instead, since the hook compares UIDs ignoring case.
    # An active or action-carrying row silently retires nothing. The read enforces the shape;
    # this checks the committed directory and the assembled package against the deployed values themselves.
    BeforeAll {
        $script:contentCommon = (Resolve-Path (Join-Path $PSScriptRoot '../../../../metadata/common')).Path
        $script:retiredRuleName = 'NeoIPC HAP - set pathogen attribute variables'
        $script:retiredRows = @(Import-Csv (Join-Path $script:contentCommon 'programRules.csv') |
            Where-Object { $_.name -eq $script:retiredRuleName })
    }

    It 'the directory carries exactly one row of the retired name, on the deployed UID, program and stage' {
        $script:retiredRows.Count | Should -Be 1 -Because 'a second row of the name would fail the deployment whole (E4057)'
        $script:retiredRows[0].id | Should -BeExactly 'aWPufeaxUBf' -Because 'the inert write must land on the deployed rule'
        $script:retiredRows[0].program | Should -BeExactly 'D8mSSpOpsKj'
        $script:retiredRows[0].programStage | Should -BeExactly 'gS3zQzPpsgV'
        $script:retiredRows[0].description | Should -BeExactly 'Sets the variables for pathogens attributes.' `
            -Because 'the inert write re-ships the deployed description verbatim, odd spelling included'
    }

    It 'the directory row is inert: lowercase false in its condition file, and no actions' {
        $row = $script:retiredRows[0]
        $row | Should -Not -BeNullOrEmpty
        $row.programRuleActions | Should -BeNullOrEmpty -Because 'an inert rule lists no actions (docs §5)'
        $row.condition | Should -BeExactly 'expressions/programRules/aWPufeaxUBf/condition.dhis2' -Because 'the codeless rule is its own expression folder segment, and the emit rewrites an inline condition to this path'
        (Get-Content -LiteralPath (Join-Path $script:contentCommon $row.condition) -Raw) | Should -BeExactly "false`n"
    }

    It 'the assembled package carries the rule inert under the deployed UID, with no actions' {
        $res = New-NeoIPCMetadataPackage -MetadataDirectory (Split-Path -Parent $script:contentCommon) `
            -SkipGeneration -PassThru -WarningAction SilentlyContinue
        $pkg = $res.Package
        $rules = @($pkg['programRules'] | Where-Object { [string]$_['name'] -eq $script:retiredRuleName })
        $rules.Count | Should -Be 1
        ([string]$rules[0]['id']) | Should -BeExactly 'aWPufeaxUBf' -Because 'a case variant or fresh UID would leave the live rule untouched'
        ([string]$rules[0]['condition']) | Should -BeExactly 'false'
        @($rules[0]['programRuleActions'] | Where-Object { $null -ne $_ }).Count | Should -Be 0
        @(
            $pkg['programRuleActions'] | Where-Object {
                $_['programRule'] -is [System.Collections.IDictionary] -and
                [string]$_['programRule']['id'] -eq 'aWPufeaxUBf'
            }
        ).Count | Should -Be 0 -Because 'the deployment deletes the live actions, so the package must carry none'
    }
}

Describe 'User roles, groups, and sharing (metadata/common)' {
    # metadata/common/README.md states the model these check. DHIS2 lets an account grant a role only if it holds every
    # authority of the role, so the user manager's role must hold every authority of the roles it grants, or it can no
    # longer grant one of them, nor edit its holders, the day an authority is added to it.
    BeforeAll {
        Import-Module powershell-yaml -ErrorAction Stop
        $script:rgCommon = (Resolve-Path (Join-Path $PSScriptRoot '../../../../metadata/common')).Path
        $script:rgRoles = @(Import-Csv (Join-Path $script:rgCommon 'userRoles.csv'))
        $script:rgGroups = @(Import-Csv (Join-Path $script:rgCommon 'userGroups.csv'))
        $script:rgProfiles = Get-Content -LiteralPath (Join-Path $script:rgCommon 'sharing.yaml') -Raw | ConvertFrom-Yaml -Ordered
        $script:rgAuthorities = @{}
        foreach ($r in $script:rgRoles) { $script:rgAuthorities[$r.code] = @(([string]$r.authorities) -split ' ' | Where-Object { $_ }) }
        # Superusers grant the reporting administrator's role and the user manager's; the user manager grants every
        # other role, a role added later among them.
        $script:rgSuperuserGranted = 'NEOIPC_REPORTING_ADMIN', 'NEOIPC_USER_MANAGER'
        $script:rgGranted = @($script:rgAuthorities.Keys | Where-Object { $script:rgSuperuserGranted -notcontains $_ } | Sort-Object)
        # The public reads metadata and nothing more, or nothing at all.
        $script:rgPublicAllowed = 'r-------', '--------'
        # DHIS2's authorities that manage users or act as another user (F_USER_*, F_USERROLE_*, F_USERGROUP_*,
        # F_REPLICATE_USER, F_IMPERSONATE_USER), and the Users app.
        $script:rgUserManagement = '^(F_[A-Z_]*USER[A-Z_]*|M_dhis-web-user)$'
        # DHIS2's authorities that add, change, delete, or share metadata, as its schema descriptors name them at
        # 2.40.12 and 2.41.11 (F_<TYPE>_PUBLIC_ADD, _PRIVATE_ADD, _ADD, _DELETE, _EXTERNAL, the org-unit tree's _MOVE,
        # _MERGE, and _SPLIT, and the few named otherwise), the metadata import, and the Maintenance app. The cascade
        # deletes of patient data and the user manager's F_USER_ADD, which the user-management check governs, are no
        # metadata writes.
        $script:rgMetadataWrite = '^(?!(F_ENROLLMENT_CASCADE_DELETE|F_TEI_CASCADE_DELETE|F_USER_ADD)$)(M_dhis-web-maintenance|F_METADATA_(IMPORT|MANAGE)|F_DATA_APPROVAL_(LEVEL|WORKFLOW)|F_ORGANISATIONUNITLEVEL_UPDATE|F_PROGRAM_RULE_MANAGEMENT|F_OAUTH2_CLIENT_MANAGE|F_SCHEDULING_ADMIN|F_[A-Z0-9_]+_(PUBLIC_ADD|PRIVATE_ADD|ADD|DELETE|EXTERNAL|MOVE|MERGE|SPLIT))$'
        # The authorities DHIS2 2.41 no longer keeps: seven leave its catalogue, and its migration V2_41_1 deletes
        # F_DATAVALUE_DELETE from every stored role.
        $script:rgDropped = 'F_EXPORT_EVENTS', 'F_IMPORT_DATA', 'F_IMPORT_EVENTS', 'F_TRACKER_IMPORTER_EXPERIMENTAL',
        'F_PROGRAM_DASHBOARD_CONFIG_ADMIN', 'F_USERGROUP_MANAGING_RELATIONSHIPS_ADD', 'F_USERGROUP_MANAGING_RELATIONSHIPS_VIEW',
        'F_DATAVALUE_DELETE'
        # The sharing profiles of metadata/common/README.md, grant by grant: the access each profile gives the public
        # and each group, so that no profile gives a group more than the model does.
        $script:rgProfileGrants = [ordered]@{
            PUBLIC_READ     = [ordered]@{ public = 'r-------'; NEOIPC_ADMIN = 'rw------' }
            PROGRAM_DATA    = [ordered]@{ public = 'r-------'; NEOIPC_ACCESS = 'r-r-----'; NEOIPC_DATA_CAPTURE = 'r-rw----'; NEOIPC_ADMIN = 'rw------' }
            SUPERUSERS_ONLY = [ordered]@{ public = '--------' }
        }
    }

    It 'gives every role and every group a NEOIPC_ code' {
        @($script:rgRoles | Where-Object { [string]$_.code -cnotmatch '^NEOIPC_[A-Z0-9_]+$' } | ForEach-Object { $_.name }) | Should -BeNullOrEmpty
        @($script:rgGroups | Where-Object { [string]$_.code -cnotmatch '^NEOIPC_[A-Z0-9_]+$' } | ForEach-Object { $_.name }) | Should -BeNullOrEmpty
    }

    It 'has the roles of the model' {
        foreach ($code in 'NEOIPC_DATA_ENTRY', 'NEOIPC_REPORTS', 'NEOIPC_REOPEN', 'NEOIPC_DELETE', 'NEOIPC_REPORTING_ADMIN', 'NEOIPC_INFECTIOUS_AGENT_CURATOR', 'NEOIPC_USER_MANAGER') {
            $script:rgAuthorities.ContainsKey($code) | Should -BeTrue -Because "the role $code is part of the model"
        }
    }

    It 'gives the user manager every authority of every role it grants, which is every role but the two superusers grant' {
        $script:rgGranted | Should -Contain 'NEOIPC_DATA_ENTRY'
        $needed = @($script:rgGranted | ForEach-Object { $script:rgAuthorities[$_] }) | Sort-Object -Unique
        @($needed | Where-Object { $script:rgAuthorities['NEOIPC_USER_MANAGER'] -cnotcontains $_ }) | Should -BeNullOrEmpty `
            -Because 'DHIS2 lets an account grant a role only if it holds every authority of the role'
    }

    It 'gives no role an authority that writes metadata, nor the Maintenance app' {
        foreach ($code in $script:rgAuthorities.Keys) {
            @($script:rgAuthorities[$code] | Where-Object { $_ -cmatch $script:rgMetadataWrite }) | Should -BeNullOrEmpty -Because "$code writes no metadata"
        }
    }

    It 'takes <Authority> for a metadata write: <Writes>' -ForEach @(
        @{ Authority = 'F_DATAELEMENT_PUBLIC_ADD'; Writes = $true }, @{ Authority = 'F_PROGRAM_PRIVATE_ADD'; Writes = $true }
        @{ Authority = 'F_OPTIONSET_DELETE'; Writes = $true }, @{ Authority = 'F_ORGANISATIONUNIT_MOVE'; Writes = $true }
        @{ Authority = 'F_METADATA_IMPORT'; Writes = $true }, @{ Authority = 'F_METADATA_MANAGE'; Writes = $true }
        @{ Authority = 'F_PROGRAM_RULE_MANAGEMENT'; Writes = $true }, @{ Authority = 'F_USERROLE_PUBLIC_ADD'; Writes = $true }
        @{ Authority = 'M_dhis-web-maintenance'; Writes = $true }
        @{ Authority = 'F_ENROLLMENT_CASCADE_DELETE'; Writes = $false }, @{ Authority = 'F_TEI_CASCADE_DELETE'; Writes = $false }
        @{ Authority = 'F_USER_ADD'; Writes = $false }, @{ Authority = 'F_UNCOMPLETE_EVENT'; Writes = $false }
        @{ Authority = 'F_USER_GROUPS_READ_ONLY_ADD_MEMBERS'; Writes = $false }
    ) {
        ($Authority -cmatch $script:rgMetadataWrite) | Should -Be $Writes
    }

    It 'gives no role an authority that DHIS2 2.41 no longer keeps' {
        foreach ($code in $script:rgAuthorities.Keys) {
            @($script:rgAuthorities[$code] | Where-Object { $script:rgDropped -ccontains $_ }) | Should -BeNullOrEmpty -Because "$code would hold a string the server ignores, written back with every deployment"
        }
    }

    It 'gives no role ALL, and a user-management authority or the Users app to the user manager alone' {
        foreach ($code in $script:rgAuthorities.Keys) {
            $script:rgAuthorities[$code] | Should -Not -Contain 'ALL'
            if ($code -ne 'NEOIPC_USER_MANAGER') {
                @($script:rgAuthorities[$code] | Where-Object { $_ -cmatch $script:rgUserManagement }) | Should -BeNullOrEmpty -Because "$code manages no users"
            }
        }
    }

    It 'takes <Authority> for a user-management authority' -ForEach @(
        @{ Authority = 'F_USER_ADD' }, @{ Authority = 'F_USERROLE_PUBLIC_ADD' }, @{ Authority = 'F_USERGROUP_PRIVATE_ADD' }
        @{ Authority = 'F_REPLICATE_USER' }, @{ Authority = 'F_IMPERSONATE_USER' }, @{ Authority = 'M_dhis-web-user' }
    ) {
        $Authority | Should -Match $script:rgUserManagement
    }

    It 'uses every sharing profile, and defines every profile a row names' {
        $used = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
        foreach ($csv in Get-ChildItem -LiteralPath $script:rgCommon -Filter '*.csv') {
            foreach ($row in Import-Csv -LiteralPath $csv.FullName) {
                if ($row.PSObject.Properties['sharing'] -and $row.sharing) { [void]$used.Add([string]$row.sharing) }
            }
        }
        @($used | Where-Object { -not $script:rgProfiles.Contains($_) }) | Should -BeNullOrEmpty
        @($script:rgProfiles.Keys | Where-Object { -not $used.Contains([string]$_) }) | Should -BeNullOrEmpty
    }

    It 'gives the public no more than metadata read in any profile, and grants only to groups of the package and to no single user' {
        $codes = @($script:rgGroups | ForEach-Object { $_.code })
        foreach ($key in $script:rgProfiles.Keys) {
            $spec = $script:rgProfiles[$key]
            [string]$spec['public'] | Should -BeIn $script:rgPublicAllowed -Because "$key keeps the public to metadata read"
            if ($spec.Contains('userGroups')) { @($spec['userGroups'].Keys | Where-Object { $codes -notcontains $_ }) | Should -BeNullOrEmpty }
            if ($spec.Contains('users') -and $spec['users'] -is [System.Collections.IDictionary]) { @($spec['users'].Keys) | Should -BeNullOrEmpty -Because "$key grants to no single user" }
        }
    }

    It 'gives the public, each group, and each user in <Profile> exactly the access of the model' -ForEach @(
        @{ Profile = 'PUBLIC_READ' }, @{ Profile = 'PROGRAM_DATA' }, @{ Profile = 'SUPERUSERS_ONLY' }
    ) {
        $spec = $script:rgProfiles[$Profile]
        $actual = [ordered]@{ public = [string]$spec['public'] }
        if ($spec.Contains('userGroups')) { foreach ($g in $spec['userGroups'].Keys) { $actual[[string]$g] = [string]$spec['userGroups'][$g] } }
        if ($spec.Contains('users') -and $spec['users'] -is [System.Collections.IDictionary]) { foreach ($u in $spec['users'].Keys) { $actual["user $u"] = [string]$spec['users'][$u] } }
        @($actual.Keys | ForEach-Object { "$_=$($actual[$_])" } | Sort-Object) |
            Should -Be @($script:rgProfileGrants[$Profile].Keys | ForEach-Object { "$_=$($script:rgProfileGrants[$Profile][$_])" } | Sort-Object)
    }

    It 'defines no sharing profile beyond those of the model' {
        @($script:rgProfiles.Keys | Where-Object { -not $script:rgProfileGrants.Contains([string]$_) }) | Should -BeNullOrEmpty
    }

    It 'keeps the administrative groups to superusers, so that no account that may add members to groups it reads adds anyone to them' {
        foreach ($code in 'NEOIPC_ADMIN', 'NEOIPC_INFECTIOUS_AGENT_CURATORS') {
            @($script:rgGroups | Where-Object { $_.code -ceq $code }).sharing | Should -BeExactly 'SUPERUSERS_ONLY' -Because "a member of $code holds a privilege only a superuser hands out"
        }
    }

    It 'gives data access only on the program, its stages, and the tracked entity type, each of which carries PROGRAM_DATA' {
        $carriers = foreach ($csv in Get-ChildItem -LiteralPath $script:rgCommon -Filter '*.csv') {
            foreach ($row in Import-Csv -LiteralPath $csv.FullName) {
                if ($row.PSObject.Properties['sharing'] -and $row.sharing -ceq 'PROGRAM_DATA') { $csv.BaseName }
            }
        }
        @($carriers | Sort-Object -Unique) | Should -Be @('programs', 'programStages', 'trackedEntityTypes')
        foreach ($type in 'programs', 'programStages', 'trackedEntityTypes') {
            @(Import-Csv -LiteralPath (Join-Path $script:rgCommon "$type.csv") | Where-Object { $_.sharing -cne 'PROGRAM_DATA' }).Count | Should -Be 0 -Because "every row of $type carries PROGRAM_DATA"
        }
    }

    It "names exactly one group by each of the WHO exporter's words ACCESS, DATA, and ADMIN" {
        foreach ($word in 'ACCESS', 'DATA', 'ADMIN') {
            @($script:rgGroups | Where-Object { ([string]$_.code -split '_') -ccontains $word }).Count | Should -Be 1 -Because "the exporter finds the $word group by that word"
        }
    }

    It 'builds packages that define no Superuser role, give the public no more than metadata read, and give the play administrator DHIS2''s own Superuser role' {
        $dir = Split-Path -Parent $script:rgCommon
        $production = (New-NeoIPCMetadataPackage -MetadataDirectory $dir -PassThru -WarningAction SilentlyContinue).Package
        $play = (New-NeoIPCMetadataPackage -MetadataDirectory $dir -Play -SkipGeneration -PassThru -WarningAction SilentlyContinue).Package
        foreach ($pkg in $production, $play) {
            @($pkg['userRoles'] | Where-Object { [string]$_['id'] -eq 'yrB6vc5Ip3r' -or [string]$_['code'] -eq 'Superuser' }).Count | Should -Be 0
            $groupIds = @($pkg['userGroups'] | ForEach-Object { [string]$_['id'] })
            foreach ($type in $pkg.Keys) {
                foreach ($o in @($pkg[$type])) {
                    if ($o -isnot [System.Collections.IDictionary] -or -not $o.Contains('sharing')) { continue }
                    [string]$o['sharing']['public'] | Should -BeIn $script:rgPublicAllowed -Because "$type $($o['id']) keeps the public to metadata read"
                    if ($o['sharing'].Contains('userGroups')) {
                        @($o['sharing']['userGroups'].Keys | Where-Object { $groupIds -notcontains $_ }) | Should -BeNullOrEmpty -Because "$type $($o['id']) grants only to groups of the package"
                    }
                }
            }
        }
        $admin = @($play['users'] | Where-Object { [string]$_['username'] -eq 'play.admin' })[0]
        @($admin['userRoles'] | ForEach-Object { [string]$_['id'] }) | Should -Be @('yrB6vc5Ip3r')
    }
}

Describe 'Expressions (metadata/common)' {
    BeforeAll {
        $package = (New-NeoIPCMetadataPackage -MetadataDirectory (Resolve-Path (Join-Path $PSScriptRoot '../../../../metadata')).Path -PassThru -WarningAction SilentlyContinue).Package
    }

    # Deploy-NeoIPCMetadata warns about these findings on every deployment, where nobody acts on them; here a new one
    # fails the suite instead.
    It 'gives the expression lint no warning on the package' {
        @(Test-NeoIPCMetadataExpression -Package $package -MinimumSeverity Warning | ForEach-Object { "$($_.Rule): $($_.ObjectType) $($_.ObjectName)" }) | Should -BeNullOrEmpty
    }

    It 'keeps wording out of the expressions of program rule actions' {
        # DHIS2 translates an action's content and never its expression, so words that an expression adds to a message
        # reach every user in English. PowerShell has no parser for the expressions: the pattern skips the references
        # (#{...}, A{...}, V{...}), whose names hold words too, and reads the string literals.
        $actions = @($package['programRuleActions'] | Where-Object { $_['data'] })
        $actions.Count | Should -BeGreaterThan 0
        @($actions | Where-Object {
                $literals = [regex]::Matches(($_['data'] -replace '[#AVC]\{[^}]*\}', ''), "'[^']*'|""[^""]*""")
                @($literals | Where-Object { $_.Value -match '\p{L}{2,}' }).Count -gt 0
            } | ForEach-Object { [string]$_['id'] }) | Should -BeNullOrEmpty
    }

    It 'appends the admission date recorded with the enrolment, which the rule compares' {
        $directory = Join-Path $PSScriptRoot '../../../../metadata/common/expressions/programRules/NEOIPC_ADM_DATE_MUST_MATCH_ENR_ADM_DATE'
        $message = (Get-Content -LiteralPath (Join-Path $directory 'FZ3kcGyokUb.data.dhis2') -Raw).Trim()
        $condition = (Get-Content -LiteralPath (Join-Path $directory 'condition.dhis2') -Raw).Trim()
        $condition | Should -BeExactly "V{event_date} != $message"
    }
}

InModuleScope 'NeoIPC-Tools' {
    Describe 'Definition texts that translators are offered first (metadata/common, po/metadata.pot)' {
        # $NeoIPCMetadataDefinitionTexts names the texts, and only a person can say whether a text states a definition. So
        # every text of the four infections' forms stands in that list or matches an exception here, and a new field,
        # section, option, or message fails the second test until somebody has decided.
        BeforeAll {
            $common = Join-Path $script:NeoIPCRepoRoot 'metadata' 'common'
            $script:Template = Read-NeoIPCMetadataPoText -Text ([System.IO.File]::ReadAllText((Join-Path $script:NeoIPCRepoRoot 'po' 'metadata.pot')))

            $infectionStages = 'NEOIPC_STG_BSI', 'NEOIPC_STG_HAP', 'NEOIPC_STG_NEC', 'NEOIPC_STG_SSI'
            $script:StageIds = @(Import-Csv (Join-Path $common 'programStages.csv') | Where-Object { $_.code -cin $infectionStages } | ForEach-Object { $_.id })
            # The objects of the four forms, each as the <type>/<key> its texts are named by.
            $script:FormObjects = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
            $elements = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::Ordinal)
            foreach ($row in Import-Csv (Join-Path $common 'dataElements.csv')) { $elements[$row.id] = $row.code }
            foreach ($row in Import-Csv (Join-Path $common 'programStageDataElements.csv')) {
                if ($row.programStage -cin $script:StageIds) { [void]$script:FormObjects.Add("dataElements/$($elements[$row.dataElement])") }
            }
            foreach ($row in Import-Csv (Join-Path $common 'programStageSections.csv')) {
                if ($row.programStage -cin $script:StageIds) { [void]$script:FormObjects.Add("programStageSections/$($row.code)") }
            }
            $rules = @(Import-Csv (Join-Path $common 'programRules.csv') | Where-Object { $_.programStage -cin $script:StageIds } | ForEach-Object { $_.id })
            foreach ($row in Import-Csv (Join-Path $common 'programRuleActions.csv')) {
                if ($row.programRule -cin $rules) { [void]$script:FormObjects.Add("programRuleActions/$($row.id)") }
            }

            # What the forms show: a data element by its form name and help text, never by its internal names. An option
            # belongs to an infection by its set's code, since the sets that several forms share state no definition.
            $script:FormTexts = @($script:Template | ForEach-Object { $_.Msgctxt } | Where-Object {
                    $object = $_.Substring(0, $_.LastIndexOf('/'))
                    ($script:FormObjects.Contains($object) -and $_ -cnotmatch '^dataElements/.*/(NAME|SHORT_NAME)$') -or
                    $_ -cmatch '^options/NEOIPC_(BSI|HAP|NEC|SSI)_'
                })

            # The texts of the forms that state nothing of a definition.
            $script:NoDefinition = @(
                '^dataElements/NEOIPC_(BSI|HAP|NEC|SSI)_(DOL|LOS)/'                                                       # computed: the day of life and of the stay
                '^dataElements/NEOIPC_(BSI|HAP|SSI|(HAP|NEC|SSI)_SEC_BSI)_PATHOGEN_\d(_(NAME|SOURCE|3GCR|CAR|COR|MRSA|VRE))?/' # the infectious agents, their source, and their resistance
                '^programStageSections/NEOIPC_(BSI|HAP|SSI)_STG_SECT_AGENTS/NAME$'                                        # the heading above them
            )
        }

        It 'names only texts that the template has, and the template puts just these first' {
            $present = [System.Collections.Generic.HashSet[string]]::new([string[]]@($script:Template | ForEach-Object { $_.Msgctxt }), [System.StringComparer]::Ordinal)
            @($script:NeoIPCMetadataDefinitionTexts | Where-Object { -not $present.Contains($_) }) | Should -BeNullOrEmpty
            @($script:Template | Where-Object { $_.Priority -eq $script:NeoIPCMetadataDefinitionTranslationPriority } | ForEach-Object { $_.Msgctxt } | Sort-Object) |
                Should -BeExactly @($script:NeoIPCMetadataDefinitionTexts | Sort-Object)
        }

        It 'names every text of the forms of the four infections, but for the exceptions' {
            $script:StageIds.Count | Should -Be 4
            foreach ($type in 'dataElements', 'programStageSections', 'programRuleActions', 'options') {
                @($script:FormTexts | Where-Object { $_.StartsWith("$type/", [System.StringComparison]::Ordinal) }).Count | Should -BeGreaterThan 0 -Because "the forms have texts of $type"
            }
            $undecided = @($script:FormTexts | Where-Object {
                    $text = $_
                    -not $script:NeoIPCMetadataDefinitionTexts.Contains($text) -and -not @($script:NoDefinition | Where-Object { $text -cmatch $_ }).Count
                })
            $undecided | Should -BeNullOrEmpty -Because 'each belongs into $NeoIPCMetadataDefinitionTexts, or into the exceptions of this test where it states nothing of a definition'
        }

        It 'has no exception that a listed text matches or that matches no text of the forms' {
            foreach ($pattern in $script:NoDefinition) {
                @($script:NeoIPCMetadataDefinitionTexts | Where-Object { $_ -cmatch $pattern }) | Should -BeNullOrEmpty
                @($script:FormTexts | Where-Object { $_ -cmatch $pattern }).Count | Should -BeGreaterThan 0 -Because "$pattern stands for texts that exist"
            }
        }
    }

    Describe 'Infectious-agent list (metadata/common/infectious-agents)' {
        # The checks of Private/InfectiousAgentValidation.ps1, applied to the committed list. The release check reads
        # the infectious-agents-v* tags, so it needs a clone with its tags, as a full history has them; it fails rather
        # than passes in a clone without them, but for the tag of the release the VERSION file names while [Unreleased]
        # lists no change, a tag pushed once that release's preparation has merged.
        BeforeAll {
            Import-Module powershell-yaml -ErrorAction Stop
            $script:RepositoryRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..')).Path
            $script:ListDirectory = Join-Path $script:RepositoryRoot 'metadata/common/infectious-agents'
            $script:ListText = [System.IO.File]::ReadAllText((Join-Path $script:ListDirectory 'NeoIPC-Infectious-Agents.yaml'))
            $script:ListTree = $script:ListText | ConvertFrom-Yaml
            $script:UidRows = @(Import-Csv -LiteralPath (Join-Path $script:ListDirectory 'NeoIPC-Infectious-Agents.uids.csv') -Encoding utf8NoBOM)

            function Format-Finding {
                # The first findings, one per line of the failure message.
                param([AllowEmptyCollection()][object[]]$Finding)
                (@($Finding | Select-Object -First 20 | ForEach-Object { "$($_.Rule) at $($_.Location): $($_.Message)" })) -join "`n"
            }
        }

        # Repeated keys, anchors, and aliases are YamlPortability.Tests.ps1's, which holds every committed YAML file,
        # this one included, to the portable subset.
        It 'spells every key as its place in the list has it, keeps every structure in its place, and writes each Id, record number, and flag in its form' {
            $findings = @(Get-NeoIPCInfectiousAgentKeyFinding -Text $script:ListText)
            $findings | Should -BeNullOrEmpty -Because (Format-Finding $findings)
        }

        It 'gives every node an integer Id of its own, a Name, a rank, a known source with its record number, and Boolean flags' {
            $findings = @(Get-NeoIPCInfectiousAgentNodeFinding -Tree $script:ListTree)
            $findings | Should -BeNullOrEmpty -Because (Format-Finding $findings)
        }

        It 'tells every node from every other: a synonym by an Id of its own, a record by one node, an ICTV taxon by one concept, and a NeoIPC concept by an integer ConceptId' {
            $findings = @(Get-NeoIPCInfectiousAgentIdentityFinding -Tree $script:ListTree)
            $findings | Should -BeNullOrEmpty -Because (Format-Finding $findings)
        }

        # A warning fails the test too: it is settled by a flag, or by Comments.CommonCommensal on the node it names.
        It 'sets each common-commensal flag on a concept, only where it changes the inherited status and some Id-bearing node takes it, with its reason, and says why wherever one flag would hold for all beneath a node' {
            $findings = @(Get-NeoIPCInfectiousAgentFlagFinding -Tree $script:ListTree)
            $findings | Should -BeNullOrEmpty -Because (Format-Finding $findings)
        }

        It 'generates option labels that are distinct and fit DHIS2' {
            $findings = @(Get-NeoIPCInfectiousAgentLabelFinding -Tree $script:ListTree)
            $findings | Should -BeNullOrEmpty -Because (Format-Finding $findings)
        }

        It 'gives every Id of the list, and nothing else, a well-formed UID of its own in the UID sidecar' {
            $findings = @(Get-NeoIPCInfectiousAgentUidFinding -Tree $script:ListTree -UidRow $script:UidRows)
            $findings | Should -BeNullOrEmpty -Because (Format-Finding $findings)
        }

        It 'keeps every released Id, name and UID, and adds new Ids above the released ones' {
            $concepts = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::Ordinal)
            foreach ($c in @(Get-NeoIPCInfectiousAgentConcept -Node $script:ListTree)) { $concepts[[string]$c.Id] = $c.Name }
            $uids = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::Ordinal)
            foreach ($row in $script:UidRows) { $uids[[string]$row.id] = [string]$row.uid }
            $changelog = Join-Path $script:ListDirectory 'CHANGELOG.md'
            $findings = @(Get-NeoIPCInfectiousAgentReleaseFinding -Current ([pscustomobject]@{ Concepts = $concepts; Uids = $uids }) `
                    -Release @(Read-NeoIPCInfectiousAgentRelease -RepositoryRoot $script:RepositoryRoot) `
                    -ChangelogRelease @(Get-NeoIPCChangelogRelease -Path $changelog) `
                    -PreparedVersion ([System.IO.File]::ReadAllText((Join-Path $script:ListDirectory 'VERSION')).Trim()) `
                    -HasUnreleasedEntry (Test-NeoIPCChangelogUnreleasedEntry -Path $changelog))
            $findings | Should -BeNullOrEmpty -Because (Format-Finding $findings)
        }

        # NEOIPC-COMPAT(legacy-infectious-agent-csv): see Private/InfectiousAgentValidation.ps1.
        It 'keeps the two CSVs that readers outside this repository download byte for byte' {
            $findings = @(Get-NeoIPCFrozenInfectiousAgentCsvFinding -Directory $script:ListDirectory)
            $findings | Should -BeNullOrEmpty -Because (Format-Finding $findings)
        }
    }

    Describe 'Infectious-agent reporting classification (metadata/common/infectious-agents)' {
        # The checks of Private/InfectiousAgentReportingGroupValidation.ps1, applied to the committed classification and
        # the list it classifies. YamlPortability.Tests.ps1 holds the classification to the portable subset.
        BeforeAll {
            Import-Module powershell-yaml -ErrorAction Stop
            $directory = Join-Path $PSScriptRoot '..' '..' '..' '..' 'metadata/common/infectious-agents'
            $script:ListTree = [System.IO.File]::ReadAllText((Join-Path $directory 'NeoIPC-Infectious-Agents.yaml')) | ConvertFrom-Yaml
            $script:Classification = [System.IO.File]::ReadAllText((Join-Path $directory 'NeoIPC-Infectious-Agent-Reporting-Groups.yaml')) | ConvertFrom-Yaml

            function Format-Finding {
                # The first findings, one per line of the failure message.
                param([AllowEmptyCollection()][object[]]$Finding)
                (@($Finding | Select-Object -First 20 | ForEach-Object { "$($_.Rule) at $($_.Location): $($_.Message)" })) -join "`n"
            }
        }

        It 'spells every key as its place has it and builds a tree of groups with unique keys and names, ECDC categories, cited members, and attributes with their vocabularies' {
            $findings = @(Get-NeoIPCReportingGroupStructureFinding -Classification $script:Classification)
            $findings | Should -BeNullOrEmpty -Because (Format-Finding $findings)
        }

        It 'puts every Id-bearing node in one leaf group, but for the Ids 0 and 3561, through members that each name one node and serve some Id' {
            $findings = @(Get-NeoIPCReportingGroupMemberFinding -Classification $script:Classification -Tree $script:ListTree)
            $findings | Should -BeNullOrEmpty -Because (Format-Finding $findings)
        }

        It 'gives every Id-bearing bacterial node one value of each attribute, through assignments that each name one node and serve some Id' {
            $findings = @(Get-NeoIPCReportingGroupAttributeFinding -Classification $script:Classification -Tree $script:ListTree)
            $findings | Should -BeNullOrEmpty -Because (Format-Finding $findings)
        }

        It 'offers the translation catalogue, by paths and never by keys, the labels of the classification and the names, ranks, and terms of the list' {
            $configuration = [System.IO.File]::ReadAllText((Join-Path $PSScriptRoot '..' '..' '..' '..' 'po/infectious_agents.po4a.cfg'))
            $findings = @(Get-NeoIPCPo4aConfigurationFinding -Configuration $configuration -Classification $script:Classification -Tree $script:ListTree `
                    -ClassificationMaster 'metadata/common/infectious-agents/NeoIPC-Infectious-Agent-Reporting-Groups.yaml' `
                    -TreeMaster 'metadata/common/infectious-agents/NeoIPC-Infectious-Agents.yaml')
            $findings | Should -BeNullOrEmpty -Because (Format-Finding $findings)
        }
    }
}
