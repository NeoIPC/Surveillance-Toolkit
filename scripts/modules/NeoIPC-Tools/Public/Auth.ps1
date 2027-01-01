#Requires -Version 7.6
# DHIS2 personal access tokens come in two versions, told apart by their prefix (dhis2-core ApiTokenType and
# ApiKeyTokenGenerator):
#   1. Version 1: `d2pat_`, 32 alphanumeric characters, and their CRC32 in decimal, zero-padded to 10 digits; 48
#      characters. Only DHIS2 2.40 and earlier issue it. 2.40 builds the 32 characters from Base64 with '-' and '_'
#      replaced by 'x', so the first may be a digit. DHIS2 2.41 and later still read this version, but refuse every
#      token 2.40 issued with 400 "Checksum validation failed" (see Get-NeoIPCDhis2TokenHint).
#   2. Version 2: `d2p_`, 44 alphanumeric characters, and their CRC32 in Base62 (0-9A-Za-z), zero-padded to 6
#      characters; 54 characters. DHIS2 2.41 and later issue only this version.
# The checksum is left to DHIS2, which checks it from 2.41 on; 2.40 checks none.

function Test-DHIS2PersonalAccessToken {
    <#
    .SYNOPSIS
        Test whether a string has the shape of a DHIS2 personal access token, of version 1 or 2.
    .DESCRIPTION
        A version-1 token is `d2pat_`, 32 letters or digits, and a 10-digit checksum (48 characters); a version-2 token
        is `d2p_`, 44 letters or digits, and a 6-character checksum of letters and digits (54 characters). Only ASCII
        letters and digits count, and the whole string must match, so a token with anything around it, a line break
        included, does not. The checksum itself is not verified: DHIS2 does that when the token is used.

        DHIS2 2.41 and later refuse every version-1 token, which only DHIS2 2.40 and earlier issued: create a new token
        on the instance.
    .PARAMETER Token
        The string to test.
    .PARAMETER Invert
        Return the opposite answer: $true when the string is no token.
    .PARAMETER Throw
        Throw instead of returning $false. With -Invert, throw when the string is a token.
    .OUTPUTS
        [bool]
    .EXAMPLE
        Test-DHIS2PersonalAccessToken (Get-Content ./token.txt -TotalCount 1)

        Tells whether the first line of token.txt is a token.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory, Position = 0)]
        [AllowEmptyString()]
        [string]$Token,

        [switch]$Invert,
        [switch]$Throw
    )

    # [0-9] and [A-Za-z0-9] rather than \d and \w, which match Unicode digits and letters in .NET; -cmatch, since a
    # case-insensitive match lets [A-Za-z] take the Kelvin sign; \A and \z, since $ also matches before a final line break.
    # NEOIPC-COMPAT(dhis2-version-1-token): the d2pat_ branch; remove once no supported instance runs DHIS2 2.40 or earlier
    # (/api/system/info version 2.41 or later everywhere), since 2.41 and later refuse every version-1 token 2.40 issued.
    $result = $Token -cmatch '\A(?:d2pat_[A-Za-z0-9]{32}[0-9]{10}|d2p_[A-Za-z0-9]{44}[A-Za-z0-9]{6})\z'

    if ($Invert) {
        $result = -not $result
    }
    if ($Throw -and -not $result) {
        if ($Invert) {
            throw 'The supplied token is a valid DHIS2 personal access token.'
        }
        else {
            throw 'The supplied token is not a valid DHIS2 personal access token.'
        }
    }
    return $result
}

function Resolve-NeoIPCAuth {
    <#
    .SYNOPSIS
        Resolve the credentials for DHIS2: a personal access token if one is given, else a username and password.
    .DESCRIPTION
        Takes the token from -Token or, when -Token is empty, from the environment variable NEOIPC_DHIS2_TOKEN. Either
        may hold the token itself or the path of a file whose first line is the token; a token of either version is
        accepted (see Test-DHIS2PersonalAccessToken). With no token at all, it asks for the username (unless -UserName
        gives it) and the password.

        A token that does not work leads to the same question, after a warning that says what is wrong with it:
        1. The value is neither a token nor the path of an existing file, or the file is empty, cannot be read, or holds
           no token in its first line. The warning names where the value came from, never the value itself.
        2. The server that -Hostname names refuses the token, because it has expired or been deleted, for example. One
           request asks the server. Without -Hostname, no server is asked, and a refused token shows at the first
           request made with it.

        Where nobody can answer, no question is asked, no request is sent, and a missing token and case 1 end the call
        with an error: on a build server (the environment variable CI is set), in a session without a user, with
        redirected input or output, and in a PowerShell started with -NonInteractive.

        Returns a hashtable the module's DHIS2 functions take as -Auth:
          @{ AuthType = 'Token'; Token = '...' }
          @{ AuthType = 'Basic'; Username = '...'; Password = <SecureString> }
    .PARAMETER Token
        A personal access token, or the path of a file whose first line is one. When empty, the environment variable
        NEOIPC_DHIS2_TOKEN is read instead. A token written into a script or a command line can turn up wherever
        PowerShell quotes that line, the message of an error included: pass the path of a file rather than the
        token itself.
    .PARAMETER UserName
        The DHIS2 username for Basic authentication when no token is available or the token does not work; the prompt
        then asks only for the password.
    .PARAMETER Hostname
        The DHIS2 host the credentials are for. Given, and where somebody can answer, a token is checked against it.
    .PARAMETER Scheme
        http or https, for that check. Default https.
    .PARAMETER Port
        The port of that host. Default none (the scheme's).
    .PARAMETER ApiPath
        The path of the API on that host. Default /api.
    .OUTPUTS
        [hashtable]
    .EXAMPLE
        $auth = Resolve-NeoIPCAuth -Token ./my-token.txt

        Reads the token from the first line of my-token.txt.
    .EXAMPLE
        $auth = Resolve-NeoIPCAuth -Hostname dhis2.example.org

        Takes the token from NEOIPC_DHIS2_TOKEN, and asks for a username and a password when dhis2.example.org refuses it.
    .EXAMPLE
        $auth = Resolve-NeoIPCAuth -UserName admin

        Without -Token and NEOIPC_DHIS2_TOKEN, asks for the password of the user admin.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Position = 0)]
        [string]$Token,

        [Parameter()]
        [string]$UserName,

        [Parameter()]
        [string]$Hostname,

        [Parameter()]
        [string]$Scheme,

        [Parameter()]
        [Nullable[int]]$Port = $null,

        [Parameter()]
        [string]$ApiPath
    )

    # Under a caller's SilentlyContinue, a throw with no try around it does not end the function, which would then go on
    # and ask where nobody can answer.
    $ErrorActionPreference = 'Stop'

    # The error that says what is wrong with the token, where one was given that does not work.
    $problem = $null
    try { $resolved = Read-NeoIPCToken -Token $Token }
    catch {
        if ($_.FullyQualifiedErrorId -notlike 'NeoIPCToken*' -or -not (Test-NeoIPCCredentialPrompt)) { throw }
        $resolved = $null
        $problem = $_
    }
    if ($resolved) {
        $refusal = $null
        if (-not [string]::IsNullOrWhiteSpace($Hostname) -and (Test-NeoIPCCredentialPrompt)) {
            $server = @{ Scheme = $(if ($Scheme) { $Scheme } else { 'https' }); Hostname = $Hostname.Trim(); Port = $Port }
            $refusal = Get-NeoIPCTokenRefusal -Token $resolved @server -ApiPath $(if ($ApiPath) { $ApiPath } else { '/api' })
        }
        if (-not $refusal) {
            return @{
                AuthType = 'Token'
                Token    = $resolved
            }
        }
        $source = if ([string]::IsNullOrWhiteSpace($Token)) { 'the environment variable NEOIPC_DHIS2_TOKEN' } else { '-Token' }
        $problem = [System.Management.Automation.ErrorRecord]::new(
            [System.UnauthorizedAccessException]::new("The DHIS2 server at $(Get-NeoIPCDhis2BaseUrl @server) refuses the personal access token from $source. $refusal"),
            'NeoIPCTokenRefused', [System.Management.Automation.ErrorCategory]::AuthenticationError, $source)
    }

    if (-not $problem -and -not (Test-NeoIPCCredentialPrompt)) {
        throw 'No DHIS2 personal access token given, and nobody can be asked for a username and a password: pass -Token or set the environment variable NEOIPC_DHIS2_TOKEN.'
    }
    if ($problem) { Write-Warning "$($problem.Exception.Message) Please sign in with a username and a password instead." }
    # Read-Host refuses a question in a PowerShell that cannot ask with one of these two exceptions, and returns nothing at
    # the end of its input (Test-NeoIPCInteractive). What is wrong with the token then says more than either.
    try {
        if ([string]::IsNullOrWhiteSpace($UserName)) { $UserName = Read-Host -Prompt 'DHIS2 username' }
        if (-not [string]::IsNullOrWhiteSpace($UserName)) { $securePassword = Read-Host -Prompt 'DHIS2 password' -AsSecureString }
    }
    catch [System.Management.Automation.PSInvalidOperationException], [System.Management.Automation.Host.HostException] {
        if ($problem) { throw $problem }
        throw
    }
    if ([string]::IsNullOrWhiteSpace($UserName)) {
        if ($problem) { throw $problem }
        throw 'No username provided.'
    }
    # Read-Host returns nothing at the end of its input and an empty SecureString for an empty line; either ends
    # the sign-in here, before a credential that cannot work reaches an instance.
    if ($null -eq $securePassword) {
        if ($problem) { throw $problem }
        throw 'The input ended before the password, so no sign-in was made.'
    }
    if ($securePassword.Length -eq 0) {
        if ($problem) { throw $problem }
        throw 'No password provided.'
    }

    return @{
        AuthType = 'Basic'
        Username = $UserName
        Password = $securePassword
    }
}

function Get-NeoIPCAuthPassword {
    <#
    .SYNOPSIS
        Get the plaintext password from a Resolve-NeoIPCAuth result.
    .DESCRIPTION
        Converts the SecureString password of a Basic auth result to plaintext, for a child process that needs it.
        Returns $null for Token auth.
    .PARAMETER Auth
        The hashtable Resolve-NeoIPCAuth returned.
    .OUTPUTS
        [string]
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Auth
    )

    if ($Auth.AuthType -ne 'Basic') { return $null }
    [System.Net.NetworkCredential]::new('', $Auth.Password).Password
}
