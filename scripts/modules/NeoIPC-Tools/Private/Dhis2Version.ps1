#Requires -Version 7.6
# The DHIS2 version a function talks to: read from the instance, parsed, and checked against verified releases.

function Get-NeoIPCDhis2VersionText {
    # The instance's version text, /api/system/info `version` ('2.41.10', '2.42.6.1', '2.43-SNAPSHOT'). It reads with
    # -WhatIf:$false, since the GET helper asks ShouldProcess and a caller's -WhatIf would otherwise leave nothing to
    # choose a dialect or a verified release by. Throws when the answer carries no version.
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][hashtable]$Endpoint)
    $info = Invoke-NeoIPCDhis2Get @Endpoint -Path 'api/system/info' -Fields 'version' -AsHashtable -Confirm:$false -WhatIf:$false
    $text = if ($info -is [System.Collections.IDictionary]) { [string]$info['version'] } else { '' }
    if ([string]::IsNullOrWhiteSpace($text)) { throw 'DHIS2 answered api/system/info without a version.' }
    $text
}

function ConvertTo-NeoIPCDhis2Version {
    # DHIS2's version text (/api/system/info `version`: '2.41.10', '2.42.6.1', '2.43-SNAPSHOT') -> [version], from its
    # leading numeric components. Throws on text without major.minor, so a misread version never selects a branch.
    [CmdletBinding()]
    [OutputType([version])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Text)
    if ($Text -notmatch '^(\d+)\.(\d+)(?:\.(\d+))?(?:\.(\d+))?') { throw "Unparsable DHIS2 version '$Text'." }
    $parts = [System.Collections.Generic.List[string]]::new()
    $parts.Add($Matches[1]); $parts.Add($Matches[2])
    $parts.Add($(if ($Matches[3]) { $Matches[3] } else { '0' }))
    if ($Matches[4]) { $parts.Add($Matches[4]) }
    [version]($parts -join '.')
}

function Test-NeoIPCVerifiedDhis2Version {
    # Whether DHIS2's version text names one of the given verified releases or a later patch of its line. A build with
    # a suffix ('2.43.1-SNAPSHOT', '2.43.1-RC1') is none of them, whatever its numbers.
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)][AllowEmptyString()][string]$Text,
        [Parameter(Mandatory)][version[]]$Release
    )
    if ($Text -notmatch '^\d+\.\d+\.\d+(\.\d+)?$') { return $false }
    $version = ConvertTo-NeoIPCDhis2Version -Text $Text
    foreach ($v in $Release) {
        if ($version.Major -eq $v.Major -and $version.Minor -eq $v.Minor) { return $version -ge $v }
    }
    $false
}

function Test-NeoIPCDhis2RoleGrantChecked {
    # NEOIPC-COMPAT(dhis2-unchecked-role-grant): remove, with the removal of NEOIPC_USER_MANAGER from its holders in
    # Update-NeoIPCUserRoleAssignment, once no supported instance runs a release for which this returns false
    # (/api/system/info version). Whether DHIS2 at this version refuses an account that grants a user a role whose
    # authorities it does not all hold (DHIS2-21665, advisory GHSA-358v-xm7h-p6h3). The fix is in 2.41.10.1, 2.42.7.1,
    # and 2.43.2.1 and the later patches of each line, the release tags that carry its commits in dhis2-core. No 2.40
    # release tag carries it up to 2.40.12, though DHIS2's 2.40 branch has it after that tag (e48cb504b5,
    # 4498555b56); a later 2.40 release, like a line not listed here, is taken as unchecked until its tag is read.
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][version]$Version)
    foreach ($fixed in [version]'2.41.10.1', [version]'2.42.7.1', [version]'2.43.2.1') {
        if ($Version.Major -eq $fixed.Major -and $Version.Minor -eq $fixed.Minor) { return $Version -ge $fixed }
    }
    $false
}
