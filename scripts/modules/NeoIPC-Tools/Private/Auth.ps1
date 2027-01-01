#Requires -Version 7.6
# The DHIS2 personal access token a caller gives, through -Token or the environment variable NEOIPC_DHIS2_TOKEN.

function Read-NeoIPCToken {
    # The token -Token holds or, when -Token is empty, the environment variable NEOIPC_DHIS2_TOKEN holds; $null when
    # neither holds a value, so that the caller can ask for a username and password instead. A value of a token's shape
    # (Test-DHIS2PersonalAccessToken) is the token; any other value must be the path of an existing file whose first line
    # is the token. A value that is neither ends the call with an error that names where the value came from. No message
    # holds the value or the file's content, since either may be a token.
    [CmdletBinding()]
    [OutputType([string])]
    param([AllowNull()][AllowEmptyString()][string]$Token)

    $value = $Token
    $source = '-Token'
    if ([string]::IsNullOrWhiteSpace($value)) {
        $value = $env:NEOIPC_DHIS2_TOKEN
        $source = 'the environment variable NEOIPC_DHIS2_TOKEN'
    }
    if ([string]::IsNullOrWhiteSpace($value)) { return $null }
    $value = $value.Trim()
    if (Test-DHIS2PersonalAccessToken -Token $value) { return $value }

    function New-TokenError([string]$ErrorId, [string]$Message, [System.Management.Automation.ErrorCategory]$Category, [Exception]$InnerException) {
        [System.Management.Automation.ErrorRecord]::new([System.ArgumentException]::new($Message, $InnerException), "NeoIPCToken$ErrorId", $Category, $source)
    }
    # Test-Path answers a value no path can be (one holding a NUL character, or one too long) with an error besides $false,
    # which would reach the console unless it stops here; and it finds an item of any provider, an environment variable
    # (Env:\PATH) among them, while only a file counts.
    $item = $null
    try {
        if (Test-Path -LiteralPath $value -ErrorAction Stop) { $item = Get-Item -LiteralPath $value -Force -ErrorAction Stop }
    }
    catch { $item = $null }
    $sentenceSource = $source.Substring(0, 1).ToUpperInvariant() + $source.Substring(1)
    if ($item -is [System.IO.DirectoryInfo]) {
        throw (New-TokenError -ErrorId 'Folder' -Category 'InvalidArgument' `
                -Message "$sentenceSource holds the path of a folder, not of a file with a DHIS2 personal access token.")
    }
    if ($item -isnot [System.IO.FileInfo]) {
        throw (New-TokenError -ErrorId 'NotFound' -Category 'ObjectNotFound' `
                -Message "$sentenceSource holds neither a DHIS2 personal access token nor the path of an existing file.")
    }
    # The reason a read fails stays in the inner exception, whose message names the file.
    try { $line = Get-Content -LiteralPath $value -TotalCount 1 -Encoding utf8 -ErrorAction Stop }
    catch {
        throw (New-TokenError -ErrorId 'FileUnreadable' -Category 'ReadError' -InnerException $_.Exception `
                -Message "The token file that $source names could not be read.")
    }
    if ($null -eq $line) { throw (New-TokenError -ErrorId 'FileEmpty' -Category 'InvalidData' -Message "The token file that $source names is empty.") }
    $line = ([string]$line).Trim()
    if (-not (Test-DHIS2PersonalAccessToken -Token $line)) {
        throw (New-TokenError -ErrorId 'FileWithoutToken' -Category 'InvalidData' `
                -Message "The first line of the token file that $source names holds no DHIS2 personal access token.")
    }
    $line
}

function Get-NeoIPCConsoleState {
    # What the process tells of its console, for Test-NeoIPCCredentialPrompt.
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param()
    [pscustomobject]@{
        InputRedirected  = [Console]::IsInputRedirected
        OutputRedirected = [Console]::IsOutputRedirected
        HostName         = $Host.Name
        Argument         = [Environment]::GetCommandLineArgs()
    }
}

function Test-NeoIPCCredentialPrompt {
    # Whether somebody can answer a question for a username and a password, so that a missing token, or one that does not
    # work, leads to one instead of an error. A question that nobody answers would hold a build or a service for ever, so whatever
    # speaks against a person counts:
    #   1. the variable CI, which the common build servers set, unless it says false;
    #   2. a session without a user (Test-NeoIPCInteractive), such as a Windows service's;
    #   3. redirected input, which holds no answer, and redirected output, where nobody sees the question; .NET takes the
    #      null device for a redirection;
    #   4. the switch -NonInteractive of pwsh, which shows in the command line alone. Any argument that begins like it
    #      counts, one meant for a script too, since a wrong no only ends the call. The PowerShell extension of Visual
    #      Studio Code starts its console with the switch and answers questions all the same, so it counts only in
    #      pwsh's own host.
    # A host that refuses the question although nothing here speaks against it is the caller's to handle.
    [CmdletBinding()]
    [OutputType([bool])]
    param()
    if (-not [string]::IsNullOrWhiteSpace($env:CI) -and $env:CI.Trim() -ne 'false') { return $false }
    if (-not (Test-NeoIPCInteractive)) { return $false }
    $console = Get-NeoIPCConsoleState
    if ($console.InputRedirected -or $console.OutputRedirected) { return $false }
    -not ($console.HostName -eq 'ConsoleHost' -and @($console.Argument -match '^(?:--?|/)noni').Count -gt 0)
}

function Send-NeoIPCTokenCheck {
    # The answer to one GET with a token, as its status, its WWW-Authenticate challenge, and its body, or nothing where no
    # answer comes within 10 seconds. The request's headers reach no stream and no error. A redirect is an answer and is
    # not followed, so that the token goes to no other address.
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][uri]$Uri,
        [Parameter(Mandatory)][string]$Token
    )
    $handler = [System.Net.Http.SocketsHttpHandler]::new()
    $handler.AllowAutoRedirect = $false
    $client = [System.Net.Http.HttpClient]::new($handler)
    $request = [System.Net.Http.HttpRequestMessage]::new([System.Net.Http.HttpMethod]::Get, $Uri)
    $response = $null
    try {
        $client.Timeout = [timespan]::FromSeconds(10)
        $client.MaxResponseContentBufferSize = 1MB
        $null = $request.Headers.TryAddWithoutValidation('Authorization', "ApiToken $Token")
        $null = $request.Headers.TryAddWithoutValidation('Accept', 'application/json')
        $response = $client.Send($request)
        [pscustomobject]@{
            StatusCode = [int]$response.StatusCode
            Challenge  = "$($response.Headers.WwwAuthenticate)"
            Content    = $response.Content.ReadAsStringAsync().GetAwaiter().GetResult()
        }
    }
    catch { Write-Debug "The token was not checked: $($_.Exception.GetBaseException().Message)" }
    finally {
        if ($response) { $response.Dispose() }
        $request.Dispose()
        $client.Dispose()
    }
}

function Get-NeoIPCTokenRefusal {
    # Why DHIS2 refuses a token, as a sentence without any part of it, or nothing where it does not refuse it. One GET of
    # /api/me asks. DHIS2 2.40 to 2.43 answer a token they refuse alike (Dhis2ApiTokenFilter,
    # DhisApiTokenAuthenticationEntryPoint, and ApiTokenErrors at 2.40.12, 2.41.11, 2.42.7.1, and 2.43.3): with the
    # challenge "WWW-Authenticate: ApiToken" and the reason in the body's message, under 401, or under 400 for a checksum
    # that does not fit, which 2.41 and later check. Any other answer, a time-out, and no answer say nothing of the token,
    # and the next request reports them.
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][string]$Token,
        [Parameter(Mandatory)][string]$Scheme,
        [Parameter(Mandatory)][string]$Hostname,
        [Nullable[int]]$Port,
        # The path of the API on the server.
        [string]$ApiPath = '/api'
    )
    $uri = New-NeoIPCDhis2Uri -Scheme $Scheme -Hostname $Hostname -Port $Port -Path "$($ApiPath.Trim('/'))/me" -QueryPart 'fields=id'
    $response = Send-NeoIPCTokenCheck -Uri $uri -Token $Token
    if (-not $response) { return }
    # The challenge is the sign that DHIS2 itself refused: both its refusals, the 401 and the 400 of a checksum
    # that does not fit, carry "WWW-Authenticate: ApiToken". A 401 from a proxy in front of the instance names no
    # challenge and says nothing about the token, which the caller's own request may well carry through.
    $challenged = $response.Challenge.TrimStart().StartsWith('ApiToken', [System.StringComparison]::OrdinalIgnoreCase)
    if (-not $challenged) { return }
    if ($response.StatusCode -ne 401 -and $response.StatusCode -ne 400) { return }

    $message = (Get-NeoIPCDhis2ErrorDetail -Content $response.Content).Message
    # A token limited to other methods than GET, such as one for deletions alone, can serve the caller's own requests.
    if ($message -match 'method is not allowed') { return }
    $hint = Get-NeoIPCDhis2TokenHint -StatusCode $response.StatusCode -Message $message -Auth @{ AuthType = 'Token'; Token = $Token }
    if ($hint) { return $hint }
    # The order matters: DHIS2 says of a token without its owner that the owner "does not exist" as well.
    if ($message -match 'has expired') { return 'It has expired.' }
    if ($message -match 'owner') { return 'The account that it belongs to no longer exists.' }
    if ($message -match 'does not exist') { return 'The server does not know it. It may have been deleted, or belong to another server.' }
    if ($message -match '2FA') {
        return 'The account that it belongs to is disabled or locked, or uses two-factor authentication, with which DHIS2 accepts neither a token nor a password here.'
    }
    if ($message -match 'not allowed') { return 'It is restricted to other addresses or referrers than those of this request.' }
    'The server gives no reason.'
}

function Format-NeoIPCMessageValue {
    # What a message or a result shows for a value the caller gave as an id: the value itself, unless it holds a personal
    # access token's prefix (d2p_ or d2pat_) anywhere, in any case, since a token given by mistake, even behind a space or
    # "ApiToken ", must not reach the console or a log. No UID holds a '_', so no UID is withheld.
    [CmdletBinding()]
    [OutputType([string])]
    param([AllowNull()][AllowEmptyString()][string]$Value)
    if ([regex]::IsMatch($Value, 'd2p(?:at)?_', [System.Text.RegularExpressions.RegexOptions]'IgnoreCase, CultureInvariant')) {
        return '(a personal access token, not shown)'
    }
    $Value
}
