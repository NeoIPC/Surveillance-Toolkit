#Requires -Version 7.6

<#
.SYNOPSIS
    Pester tests for the DHIS2 personal-access-token format, the token reader, and the credential resolver.

.DESCRIPTION
    Covers Test-DHIS2PersonalAccessToken, Resolve-NeoIPCAuth, and Get-NeoIPCAuthPassword (Public/Auth.ps1);
    Read-NeoIPCToken, Test-NeoIPCCredentialPrompt, Get-NeoIPCTokenRefusal, and Format-NeoIPCMessageValue
    (Private/Auth.ps1); and Invoke-WithNeoIPCAuth (Public/ReportHelpers.ps1). A version-1 token is `d2pat_`, 32 letters or
    digits, and a 10-digit checksum (48 characters); a version-2 token is `d2p_`, 44 letters or digits, and a 6-character
    Base62 checksum (54 characters). The tokens here are made-up strings of those shapes, built part by part so that their
    lengths are plain; no checksum is real, since none is checked here.

    NEOIPC_DHIS2_TOKEN is removed before each test, set to a made-up value where a test needs one, and restored after the
    file, removed again if it was absent. Token files are written to Pester's TestDrive. Self-contained: no request is
    made.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/Auth.Tests.ps1
#>

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '..') -Force

InModuleScope 'NeoIPC-Tools' {
    Describe 'DHIS2 personal access tokens and credentials' {
        BeforeAll {
            $script:SavedTokenVariable = [Environment]::GetEnvironmentVariable('NEOIPC_DHIS2_TOKEN', 'Process')
            $script:V1LetterFirst = 'd2pat_' + ('a' * 32) + ('0' * 10)
            $script:V1DigitFirst = 'd2pat_' + '5' + ('a' * 31) + ('0' * 10)
            $script:V2LetterFirst = 'd2p_' + 'Q' + ('a' * 43) + '0aZ9zZ'
            $script:V2DigitFirst = 'd2p_' + '7' + ('b' * 43) + '000000'
            $script:ArabicIndicFive = [string][char]0x0665
            $script:KelvinSign = [string][char]0x212A

            # The error record a call ended with, or $null.
            function Get-ThrownRecord([scriptblock]$Call) {
                try { & $Call; $null } catch { $_ }
            }
            # A token file as a person would save it: LF or CRLF line ends, without a byte order mark.
            function New-TokenFile([string]$Name, [string]$Content) {
                $path = Join-Path $TestDrive $Name
                [System.IO.File]::WriteAllText($path, $Content, [System.Text.UTF8Encoding]::new($false))
                $path
            }
        }
        AfterAll {
            # [NullString]::Value removes the variable; $null would bind as '' and leave it present but empty.
            $restore = if ($null -eq $script:SavedTokenVariable) { [NullString]::Value } else { $script:SavedTokenVariable }
            [Environment]::SetEnvironmentVariable('NEOIPC_DHIS2_TOKEN', $restore, 'Process')
        }
        BeforeEach {
            [Environment]::SetEnvironmentVariable('NEOIPC_DHIS2_TOKEN', [NullString]::Value, 'Process')
            Mock Invoke-WebRequest { throw 'A test made an HTTP call.' }
            Mock Invoke-RestMethod { throw 'A test made an HTTP call.' }
        }

        Describe 'Test-DHIS2PersonalAccessToken' {
            It 'accepts a <Case>' -ForEach @(
                # NEOIPC-COMPAT(dhis2-version-1-token): see Public/Auth.ps1.
                @{ Case = 'version-1 token whose body starts with a letter'; Value = 'd2pat_' + ('a' * 32) + ('0' * 10) }
                # DHIS2 2.40 builds the body from Base64, so its first character may be a digit (d2pat_5xVA...).
                @{ Case = 'version-1 token whose body starts with a digit'; Value = 'd2pat_' + '5' + ('a' * 31) + ('0' * 10) }
                @{ Case = 'version-2 token whose body starts with a letter'; Value = 'd2p_' + 'Q' + ('a' * 43) + '0aZ9zZ' }
                @{ Case = 'version-2 token whose body starts with a digit'; Value = 'd2p_' + '7' + ('b' * 43) + '000000' }
            ) {
                Test-DHIS2PersonalAccessToken $Value | Should -BeTrue
            }

            It 'rejects <Case>' -ForEach @(
                @{ Case = 'a version-1 token one character short'; Value = 'd2pat_' + ('a' * 31) + ('0' * 10) }
                @{ Case = 'a version-1 token one character long'; Value = 'd2pat_' + ('a' * 33) + ('0' * 10) }
                @{ Case = 'a version-2 token one character short'; Value = 'd2p_' + ('a' * 43) + '000000' }
                @{ Case = 'a version-2 token one character long'; Value = 'd2p_' + ('a' * 45) + '000000' }
                @{ Case = 'another prefix'; Value = 'xxpat_' + ('a' * 32) + ('0' * 10) }
                @{ Case = 'a prefix in upper case'; Value = 'D2P_' + ('a' * 44) + '000000' }
                @{ Case = 'a version-1 body behind the version-2 prefix'; Value = 'd2p_' + ('a' * 32) + ('0' * 10) }
                @{ Case = 'a version-2 body behind the version-1 prefix'; Value = 'd2pat_' + ('a' * 44) + '000000' }
                @{ Case = 'a version-1 checksum that is not all digits'; Value = 'd2pat_' + ('a' * 32) + ('a' * 10) }
                @{ Case = 'a version-1 body with a hyphen'; Value = 'd2pat_' + ('a' * 31) + '-' + ('0' * 10) }
                @{ Case = 'a version-2 body with an underscore'; Value = 'd2p_' + ('a' * 43) + '_' + '000000' }
                # .NET's \d matches every Unicode decimal digit.
                @{ Case = 'a version-1 checksum of non-ASCII digits'; Value = 'd2pat_' + ('a' * 32) + ([string][char]0x0665 * 10) }
                @{ Case = 'a version-2 body with a non-ASCII digit'; Value = 'd2p_' + ([string][char]0x0665) + ('a' * 43) + '000000' }
                # A case-insensitive match lets [A-Za-z] take the Kelvin sign, whose lower case is 'k'.
                @{ Case = 'a version-2 body with the Kelvin sign'; Value = 'd2p_' + ([string][char]0x212A) + ('a' * 43) + '000000' }
                @{ Case = 'a token with a character before it'; Value = 'x' + 'd2p_' + ('a' * 44) + '000000' }
                @{ Case = 'a token with a character after it'; Value = 'd2p_' + ('a' * 44) + '000000' + 'x' }
                # A regex '$' also matches before a final line break.
                @{ Case = 'a version-2 token with a line break after it'; Value = 'd2p_' + ('a' * 44) + '000000' + "`n" }
                @{ Case = 'a version-1 token with a line break after it'; Value = 'd2pat_' + ('a' * 32) + ('0' * 10) + "`n" }
                @{ Case = 'an empty string'; Value = '' }
            ) {
                Test-DHIS2PersonalAccessToken $Value | Should -BeFalse
            }

            It '-Invert inverts the answer' {
                Test-DHIS2PersonalAccessToken $script:V2DigitFirst -Invert | Should -BeFalse
                Test-DHIS2PersonalAccessToken 'nope' -Invert | Should -BeTrue
            }
            It '-Throw throws on a string that is no token, without the string' {
                $record = Get-ThrownRecord { Test-DHIS2PersonalAccessToken 'd2p_not-quite-a-token' -Throw }
                $record.Exception.Message | Should -BeLike '*not a valid DHIS2 personal access token*'
                $record.Exception.Message | Should -Not -BeLike '*d2p_not-quite*'
            }
            It '-Throw passes a token of either version' {
                { Test-DHIS2PersonalAccessToken $script:V1DigitFirst -Throw } | Should -Not -Throw
                { Test-DHIS2PersonalAccessToken $script:V2LetterFirst -Throw } | Should -Not -Throw
            }
        }

        Describe 'Read-NeoIPCToken' {
            It 'returns the token -Token holds, trimmed' {
                Read-NeoIPCToken -Token "  $($script:V2LetterFirst)`t" | Should -BeExactly $script:V2LetterFirst
            }
            It 'returns the token NEOIPC_DHIS2_TOKEN holds when -Token is empty' {
                [Environment]::SetEnvironmentVariable('NEOIPC_DHIS2_TOKEN', $script:V2DigitFirst, 'Process')
                Read-NeoIPCToken -Token '' | Should -BeExactly $script:V2DigitFirst
            }
            It 'takes -Token over NEOIPC_DHIS2_TOKEN' {
                [Environment]::SetEnvironmentVariable('NEOIPC_DHIS2_TOKEN', $script:V2DigitFirst, 'Process')
                Read-NeoIPCToken -Token $script:V1LetterFirst | Should -BeExactly $script:V1LetterFirst
            }
            It 'returns nothing when neither holds a value' {
                Read-NeoIPCToken -Token '  ' | Should -BeNullOrEmpty
            }
            It 'reads the first line of the file that <Source> names' -ForEach @(
                @{ Source = '-Token' }
                @{ Source = 'NEOIPC_DHIS2_TOKEN' }
            ) {
                $path = New-TokenFile 'token.txt' "$($script:V2LetterFirst)  `r`nsecond line`r`n"
                $argument = if ($Source -eq '-Token') { $path } else { [Environment]::SetEnvironmentVariable('NEOIPC_DHIS2_TOKEN', $path, 'Process'); '' }
                Read-NeoIPCToken -Token $argument | Should -BeExactly $script:V2LetterFirst
            }
            It 'names <Source> and neither the value nor a path when the value is neither a token nor an existing file' -ForEach @(
                @{ Source = '-Token'; Expected = '-Token holds neither a DHIS2 personal access token nor the path of an existing file.' }
                @{ Source = 'NEOIPC_DHIS2_TOKEN'; Expected = 'The environment variable NEOIPC_DHIS2_TOKEN holds neither a DHIS2 personal access token nor the path of an existing file.' }
            ) {
                $missing = Join-Path $TestDrive 'no-such-token.txt'
                $argument = if ($Source -eq '-Token') { $missing } else { [Environment]::SetEnvironmentVariable('NEOIPC_DHIS2_TOKEN', $missing, 'Process'); '' }
                $record = Get-ThrownRecord { Read-NeoIPCToken -Token $argument }
                $record.Exception.Message | Should -BeExactly $Expected
                $record.CategoryInfo.Category | Should -Be 'ObjectNotFound'
                $record.ToString() | Should -Not -BeLike '*no-such-token*'
                [string]$record.TargetObject | Should -Not -BeLike '*no-such-token*'
            }
            It 'takes <Case> for neither a token nor a file' -ForEach @(
                @{ Case = 'a value no path can be'; Value = "token$([char]0)file" }
                @{ Case = 'an item of a provider other than the file system'; Value = 'Env:\NEOIPC_TEST_TOKEN_HOLDER' }
            ) {
                [Environment]::SetEnvironmentVariable('NEOIPC_TEST_TOKEN_HOLDER', $script:V2LetterFirst, 'Process')
                try {
                    # The error stream is what reaches the console; the error variable would also hold errors the reader
                    # handles.
                    $caught = [System.Collections.Generic.List[object]]::new()
                    $streamed = @(& { try { $null = Read-NeoIPCToken -Token $Value } catch { $caught.Add($_) } } 2>&1)
                    $caught.Count | Should -Be 1
                    $caught[0].Exception.Message | Should -BeExactly '-Token holds neither a DHIS2 personal access token nor the path of an existing file.'
                    $streamed.Count | Should -Be 0 -Because 'nothing else, such as the path check''s own error, may reach the console'
                }
                finally { [Environment]::SetEnvironmentVariable('NEOIPC_TEST_TOKEN_HOLDER', [NullString]::Value, 'Process') }
            }
            It 'never shows a malformed token it was given' {
                $malformed = 'd2p_' + ('S' * 43) + '000000'
                $record = Get-ThrownRecord { Read-NeoIPCToken -Token $malformed }
                $record.Exception.Message | Should -BeExactly '-Token holds neither a DHIS2 personal access token nor the path of an existing file.'
                $record.ToString() | Should -Not -BeLike '*SSSS*'
                [string]$record.TargetObject | Should -Not -BeLike '*SSSS*'
            }
            It 'says once that the token file is empty' {
                $path = New-TokenFile 'empty.txt' ''
                $record = Get-ThrownRecord { Read-NeoIPCToken -Token $path }
                $record.Exception.Message | Should -BeExactly 'The token file that -Token names is empty.'
                $record.Exception.InnerException | Should -BeNullOrEmpty
                $record.ToString() | Should -Not -BeLike '*empty.txt*'
            }
            It 'says that the first line of the token file holds no token, without showing it' {
                $path = New-TokenFile 'junk.txt' "d2p_TooShortToBeAToken`nd2p_$('a' * 44)000000`n"
                [Environment]::SetEnvironmentVariable('NEOIPC_DHIS2_TOKEN', $path, 'Process')
                $record = Get-ThrownRecord { Read-NeoIPCToken -Token '' }
                $record.Exception.Message | Should -BeExactly 'The first line of the token file that the environment variable NEOIPC_DHIS2_TOKEN names holds no DHIS2 personal access token.'
                $record.ToString() | Should -Not -BeLike '*TooShort*'
                $record.ToString() | Should -Not -BeLike '*junk.txt*'
            }
        }

        Describe 'Format-NeoIPCMessageValue' {
            It 'withholds a value that begins like a token, of <Version>' -ForEach @(
                @{ Version = 'version 1'; Value = 'd2pat_' + ('a' * 32) + ('0' * 10) }
                @{ Version = 'version 2'; Value = 'd2p_' + ('a' * 44) + '000000' }
                @{ Version = 'version 2, malformed'; Value = 'd2p_abc' }
            ) {
                Format-NeoIPCMessageValue -Value $Value | Should -Not -BeLike '*aaa*'
                Format-NeoIPCMessageValue -Value $Value | Should -Not -BeLike '*abc*'
            }
            It 'withholds a token''s prefix anywhere in a value, <Case>' -ForEach @(
                @{ Case = 'after a space'; Value = ' d2p_' + ('a' * 44) + '000000' }
                @{ Case = 'after the ApiToken scheme of an Authorization header'; Value = 'ApiToken d2p_' + ('a' * 44) + '000000' }
                @{ Case = 'in upper case'; Value = 'D2PAT_' + ('a' * 32) + ('0' * 10) }
            ) {
                Format-NeoIPCMessageValue -Value $Value | Should -BeExactly '(a personal access token, not shown)'
            }
            It 'shows any other value as it is, a UID beginning with d2p included' {
                Format-NeoIPCMessageValue -Value 'd2pAbcdefgh' | Should -BeExactly 'd2pAbcdefgh'
                Format-NeoIPCMessageValue -Value '../users/x' | Should -BeExactly '../users/x'
            }
        }

        Describe 'Resolve-NeoIPCAuth' {
            BeforeEach { Mock Test-NeoIPCCredentialPrompt { $true } }
            It 'returns token auth for a token of <Version>' -ForEach @(
                @{ Version = 'version 2'; Value = 'd2p_' + 'Q' + ('a' * 43) + '0aZ9zZ' }
                # NEOIPC-COMPAT(dhis2-version-1-token): see Public/Auth.ps1.
                @{ Version = 'version 1'; Value = 'd2pat_' + ('a' * 32) + ('0' * 10) }
            ) {
                Mock Read-Host { throw 'Resolve-NeoIPCAuth asked for credentials.' }
                $auth = Resolve-NeoIPCAuth -Token $Value
                $auth.AuthType | Should -Be 'Token'
                $auth.Token | Should -BeExactly $Value
            }
            It 'ends with the reader''s message, unwrapped, for a token file that does not exist' {
                Mock Test-NeoIPCCredentialPrompt { $false }
                $record = Get-ThrownRecord { Resolve-NeoIPCAuth -Token (Join-Path $TestDrive 'missing.txt') }
                $record.Exception.Message | Should -BeExactly '-Token holds neither a DHIS2 personal access token nor the path of an existing file.'
            }
            It 'ends with one message for an empty token file' {
                Mock Test-NeoIPCCredentialPrompt { $false }
                $record = Get-ThrownRecord { Resolve-NeoIPCAuth -Token (New-TokenFile 'empty.txt' '') }
                $record.Exception.Message | Should -BeExactly 'The token file that -Token names is empty.'
            }
            It 'asks for the username and the password when no token is given' {
                Mock Read-Host { if ($AsSecureString) { [System.Net.NetworkCredential]::new('', 'made-up').SecurePassword } else { 'someone' } }
                $auth = Resolve-NeoIPCAuth
                $auth.AuthType | Should -Be 'Basic'
                $auth.Username | Should -BeExactly 'someone'
                Get-NeoIPCAuthPassword -Auth $auth | Should -BeExactly 'made-up'
                Should -Invoke Read-Host -Times 2 -Exactly
            }
            It 'asks only for the password when -UserName is given' {
                Mock Read-Host { if ($AsSecureString) { [System.Net.NetworkCredential]::new('', 'made-up').SecurePassword } else { throw 'asked for the username' } }
                (Resolve-NeoIPCAuth -UserName 'admin').Username | Should -BeExactly 'admin'
                Should -Invoke Read-Host -Times 1 -Exactly
            }
            It 'ends an empty password before anything is sent' {
                Mock Read-Host { if ($AsSecureString) { [System.Net.NetworkCredential]::new('', '').SecurePassword } else { 'someone' } }
                $record = Get-ThrownRecord { Resolve-NeoIPCAuth }
                $record | Should -Not -BeNullOrEmpty -Because 'the sign-in must end where the password is empty, not return an auth to send'
                $record.Exception.Message | Should -BeExactly 'No password provided.'
            }
            It 'ends input that stops at the password with the module''s own sentence' {
                # A closed input answers Read-Host with nothing; this ends the sign-in here, before an auth that
                # cannot work is built and sent.
                Mock Read-Host { if ($AsSecureString) { $null } else { 'someone' } }
                $record = Get-ThrownRecord { Resolve-NeoIPCAuth }
                $record | Should -Not -BeNullOrEmpty
                $record.Exception.Message | Should -BeExactly 'The input ended before the password, so no sign-in was made.'
            }
        }

        Describe 'Resolve-NeoIPCAuth with a token that does not work' {
            BeforeAll {
                $script:Server = @{ Scheme = 'https'; Hostname = 'dhis2.example.org' }
                # What DHIS2 answers to a token it refuses: the challenge and a JSON body with the reason.
                function New-Answer([int]$Status, [string]$Message, [string]$Challenge = 'ApiToken') {
                    [pscustomobject]@{
                        StatusCode = $Status
                        Challenge  = $Challenge
                        Content    = (@{ httpStatusCode = $Status; message = $Message } | ConvertTo-Json -Depth 100)
                    }
                }
            }
            BeforeEach {
                Mock Test-NeoIPCCredentialPrompt { $true }
                Mock Send-NeoIPCTokenCheck { throw 'A test made an HTTP call.' }
                Mock Read-Host { if ($AsSecureString) { [System.Net.NetworkCredential]::new('', 'made-up').SecurePassword } else { 'someone' } }
            }

            It 'says what is wrong with <Case> and asks for a username and a password' -ForEach @(
                @{ Case = 'a value that is neither a token nor a file'; Name = $null; Content = $null
                    Expected = '-Token holds neither a DHIS2 personal access token nor the path of an existing file.' }
                @{ Case = 'the path of a folder'; Name = '.'; Content = $null
                    Expected = '-Token holds the path of a folder, not of a file with a DHIS2 personal access token.' }
                @{ Case = 'an empty file'; Name = 'empty.txt'; Content = ''; Expected = 'The token file that -Token names is empty.' }
                @{ Case = 'a file without a token'; Name = 'junk.txt'; Content = "SecretJunk`n"
                    Expected = 'The first line of the token file that -Token names holds no DHIS2 personal access token.' }
            ) {
                $value = if ($null -eq $Name) { 'SecretJunk' } elseif ($null -eq $Content) { (Get-Item $TestDrive).FullName } else { New-TokenFile $Name $Content }
                $auth = Resolve-NeoIPCAuth -Token $value -WarningVariable said -WarningAction SilentlyContinue
                $auth.AuthType | Should -Be 'Basic'
                $auth.Username | Should -BeExactly 'someone'
                Get-NeoIPCAuthPassword -Auth $auth | Should -BeExactly 'made-up'
                "$said" | Should -BeExactly "$Expected Please sign in with a username and a password instead."
            }
            It 'names the environment variable where the value came from it, and shows no part of the value' {
                [Environment]::SetEnvironmentVariable('NEOIPC_DHIS2_TOKEN', 'd2p_SecretJunk', 'Process')
                $null = Resolve-NeoIPCAuth -WarningVariable said -WarningAction SilentlyContinue
                "$said" | Should -BeLike 'The environment variable NEOIPC_DHIS2_TOKEN holds neither*'
                "$said" | Should -Not -BeLike '*SecretJunk*'
            }
            It 'asks only for the password where -UserName names the account' {
                (Resolve-NeoIPCAuth -Token 'SecretJunk' -UserName 'admin' -WarningAction SilentlyContinue).Username | Should -BeExactly 'admin'
                Should -Invoke Read-Host -Times 1 -Exactly
            }

            It 'says why the server refuses the token, <Expected>, and asks' -ForEach @(
                @{ Status = 401; Message = 'Failed to authenticate API token, token has expired.'; Expected = 'It has expired.' }
                @{ Status = 401; Message = 'The API token does not exist.'; Expected = 'The server does not know it. It may have been deleted, or belong to another server.' }
                @{ Status = 401; Message = 'The API token owner does not exist.'; Expected = 'The account that it belongs to no longer exists.' }
                @{ Status = 401; Message = 'The API token is disabled, locked or 2FA is enabled.'
                    Expected = 'The account that it belongs to is disabled or locked, or uses two-factor authentication, with which DHIS2 accepts neither a token nor a password here.' }
                @{ Status = 401; Message = 'Failed to authenticate API token, request ip address is not allowed.'
                    Expected = 'It is restricted to other addresses or referrers than those of this request.' }
                @{ Status = 401; Message = 'Something else.'; Expected = 'The server gives no reason.' }
                @{ Status = 400; Message = 'Checksum validation failed'; Expected = 'The token''s checksum does not match its text: check that the whole token was copied.' }
            ) {
                Mock Send-NeoIPCTokenCheck { New-Answer $Status $Message }
                $auth = Resolve-NeoIPCAuth -Token $script:V2LetterFirst @script:Server -WarningVariable said -WarningAction SilentlyContinue
                $auth.AuthType | Should -Be 'Basic'
                "$said" | Should -BeExactly "The DHIS2 server at https://dhis2.example.org refuses the personal access token from -Token. $Expected Please sign in with a username and a password instead."
                "$said" | Should -Not -BeLike '*d2p_*'
                Should -Invoke Send-NeoIPCTokenCheck -Times 1 -Exactly
            }
            # NEOIPC-COMPAT(dhis2-version-1-token): see Public/Auth.ps1.
            It 'says of a version-1 token that DHIS2 2.41 and later refuse it' {
                Mock Send-NeoIPCTokenCheck { New-Answer 400 'Checksum validation failed' }
                $null = Resolve-NeoIPCAuth -Token $script:V1LetterFirst @script:Server -WarningVariable said -WarningAction SilentlyContinue
                "$said" | Should -BeLike '*version-1 token*create a new token on this instance.*'
                "$said" | Should -Not -BeLike '*aaaa*'
            }
            It 'keeps the token on <Case>, which says nothing of it' -ForEach @(
                @{ Case = 'success'; Status = 200; Challenge = '' }
                @{ Case = 'a redirect'; Status = 302; Challenge = '' }
                @{ Case = 'a 400 that is no answer to the token'; Status = 400; Challenge = '' }
                @{ Case = 'a refused permission'; Status = 403; Challenge = '' }
                @{ Case = 'an address that does not exist'; Status = 404; Challenge = '' }
                @{ Case = 'a fault of the server'; Status = 502; Challenge = '' }
                @{ Case = 'a proxy''s 401, which names no token challenge'; Status = 401; Challenge = '' }
            ) {
                Mock Send-NeoIPCTokenCheck { New-Answer $Status 'Something' $Challenge }
                $auth = Resolve-NeoIPCAuth -Token $script:V2LetterFirst @script:Server -WarningVariable said
                $auth.Token | Should -BeExactly $script:V2LetterFirst
                "$said" | Should -BeNullOrEmpty
                Should -Invoke Read-Host -Times 0 -Exactly
            }
            It 'keeps the token where no answer comes' {
                Mock Send-NeoIPCTokenCheck { }
                (Resolve-NeoIPCAuth -Token $script:V2LetterFirst @script:Server).Token | Should -BeExactly $script:V2LetterFirst
            }
            It 'keeps a token that is limited to other methods than the check''s' {
                Mock Send-NeoIPCTokenCheck { New-Answer 401 'Failed to authenticate API token, request http method is not allowed.' }
                (Resolve-NeoIPCAuth -Token $script:V2LetterFirst @script:Server).Token | Should -BeExactly $script:V2LetterFirst
            }
            It 'asks the address the caller''s requests go to, <Expected>' -ForEach @(
                @{ Given = @{ Port = 8443 }; Expected = 'https://dhis2.example.org:8443/api/me?fields=id' }
                @{ Given = @{ ApiPath = '/demo/api/' }; Expected = 'https://dhis2.example.org/demo/api/me?fields=id' }
                @{ Given = @{ Scheme = ''; ApiPath = ''; Port = $null }; Expected = 'https://dhis2.example.org/api/me?fields=id' }
            ) {
                Mock Send-NeoIPCTokenCheck { New-Answer 200 'OK' '' }
                $null = Resolve-NeoIPCAuth -Token $script:V2LetterFirst -Hostname $script:Server.Hostname @Given
                Should -Invoke Send-NeoIPCTokenCheck -Times 1 -Exactly -ParameterFilter { "$Uri" -ceq $Expected -and $Token -ceq $script:V2LetterFirst }
            }
            It 'asks no server that the caller did not name' {
                $saved = $env:NEOIPC_DHIS2_HOST
                try {
                    $env:NEOIPC_DHIS2_HOST = 'other.example.org'
                    (Resolve-NeoIPCAuth -Token $script:V2LetterFirst).Token | Should -BeExactly $script:V2LetterFirst
                }
                finally { [Environment]::SetEnvironmentVariable('NEOIPC_DHIS2_HOST', $(if ($null -eq $saved) { [NullString]::Value } else { $saved }), 'Process') }
                Should -Invoke Send-NeoIPCTokenCheck -Times 0 -Exactly
            }

            Context 'where nobody can answer' {
                BeforeEach { Mock Test-NeoIPCCredentialPrompt { $false } }
                It 'ends with the reader''s error and asks nothing' {
                    $record = Get-ThrownRecord { Resolve-NeoIPCAuth -Token 'SecretJunk' @script:Server }
                    $record.Exception.Message | Should -BeExactly '-Token holds neither a DHIS2 personal access token nor the path of an existing file.'
                    Should -Invoke Read-Host -Times 0 -Exactly
                }
                It 'ends so whatever the caller''s error preference' {
                    $saved = $global:ErrorActionPreference
                    try {
                        $global:ErrorActionPreference = 'SilentlyContinue'
                        $auth = Resolve-NeoIPCAuth -Token 'SecretJunk' @script:Server
                    }
                    catch { $auth = 'an error' }
                    finally { $global:ErrorActionPreference = $saved }
                    $auth | Should -Be 'an error'
                    Should -Invoke Read-Host -Times 0 -Exactly
                }
                It 'ends with an error where no token is given, <Case>' -ForEach @(
                    @{ Case = 'with a username'; Given = @{ UserName = 'admin' } }
                    @{ Case = 'without one'; Given = @{} }
                ) {
                    $record = Get-ThrownRecord { Resolve-NeoIPCAuth @Given }
                    $record.Exception.Message | Should -BeLike 'No DHIS2 personal access token given, and nobody can be asked*'
                    Should -Invoke Read-Host -Times 0 -Exactly
                }
                It 'sends the server no request' {
                    (Resolve-NeoIPCAuth -Token $script:V2LetterFirst @script:Server).Token | Should -BeExactly $script:V2LetterFirst
                    Should -Invoke Send-NeoIPCTokenCheck -Times 0 -Exactly
                }
            }
            Context 'where nobody turns out to be there' {
                It 'ends with what is wrong with the token when <Case>' -ForEach @(
                    @{ Case = 'PowerShell refuses the question'; Ask = { throw [System.Management.Automation.PSInvalidOperationException]::new('PowerShell is in NonInteractive mode.') } }
                    @{ Case = 'the host has no user interface'; Ask = { throw [System.Management.Automation.Host.HostException]::new('No user interface.') } }
                    @{ Case = 'the input ends'; Ask = { } }
                ) {
                    Mock Read-Host $Ask
                    $record = Get-ThrownRecord { Resolve-NeoIPCAuth -Token 'SecretJunk' -WarningAction SilentlyContinue }
                    $record.Exception.Message | Should -BeExactly '-Token holds neither a DHIS2 personal access token nor the path of an existing file.'
                    Mock Send-NeoIPCTokenCheck { New-Answer 401 'Failed to authenticate API token, token has expired.' }
                    $record = Get-ThrownRecord { Resolve-NeoIPCAuth -Token $script:V2LetterFirst @script:Server -WarningAction SilentlyContinue }
                    $record.Exception.Message | Should -BeExactly 'The DHIS2 server at https://dhis2.example.org refuses the personal access token from -Token. It has expired.'
                    $record.CategoryInfo.Category | Should -Be 'AuthenticationError'
                    "$record $($record.TargetObject)" | Should -Not -BeLike '*d2p_*'
                }
            }
        }

        Describe 'Test-NeoIPCCredentialPrompt' {
            BeforeEach {
                $script:SavedCi = [Environment]::GetEnvironmentVariable('CI', 'Process')
                [Environment]::SetEnvironmentVariable('CI', [NullString]::Value, 'Process')
                $script:Console = [pscustomobject]@{ InputRedirected = $false; OutputRedirected = $false; HostName = 'ConsoleHost'; Argument = [string[]]@('pwsh', '-NoProfile') }
                Mock Get-NeoIPCConsoleState { $script:Console }
                Mock Test-NeoIPCInteractive { $true }
            }
            AfterEach {
                [Environment]::SetEnvironmentVariable('CI', $(if ($null -eq $script:SavedCi) { [NullString]::Value } else { $script:SavedCi }), 'Process')
            }
            It 'takes a console with a person for one that can answer' {
                Test-NeoIPCCredentialPrompt | Should -BeTrue
            }
            It 'takes CI=<Value> for <Expected>' -ForEach @(
                @{ Value = 'true'; Expected = $false }
                @{ Value = '1'; Expected = $false }
                @{ Value = 'false'; Expected = $true }
            ) {
                [Environment]::SetEnvironmentVariable('CI', $Value, 'Process')
                Test-NeoIPCCredentialPrompt | Should -Be $Expected
            }
            It 'finds nobody in a session without a user' {
                Mock Test-NeoIPCInteractive { $false }
                Test-NeoIPCCredentialPrompt | Should -BeFalse
            }
            It 'finds nobody where <Stream> is redirected' -ForEach @(@{ Stream = 'InputRedirected' }, @{ Stream = 'OutputRedirected' }) {
                $script:Console.$Stream = $true
                Test-NeoIPCCredentialPrompt | Should -BeFalse
            }
            It 'finds nobody in a PowerShell started with <Switch>' -ForEach @(@{ Switch = '-NonInteractive' }, @{ Switch = '-noni' }, @{ Switch = '/NonInteractive' }) {
                $script:Console.Argument = [string[]]@('pwsh', $Switch, '-File', 'x.ps1')
                Test-NeoIPCCredentialPrompt | Should -BeFalse
            }
            It 'does not take the switch with which an editor starts its own console host for a sign that nobody is there' {
                $script:Console.HostName = 'Visual Studio Code Host'
                $script:Console.Argument = [string[]]@('pwsh', '-NonInteractive', '-Command', 'x')
                Test-NeoIPCCredentialPrompt | Should -BeTrue
            }
            It 'never waits in a PowerShell whose input is redirected, <Case>' -ForEach @(
                @{ Case = 'with a value that is no token'; Arguments = '-Token SecretJunk'; Expected = 'error: -Token holds neither*' }
                @{ Case = 'without a token'; Arguments = ''; Expected = 'error: No DHIS2 personal access token given*' }
                @{ Case = 'without a token but with a username'; Arguments = '-UserName admin'; Expected = 'error: No DHIS2 personal access token given*' }
            ) {
                $module = (Get-Module NeoIPC-Tools).ModuleBase
                $start = [System.Diagnostics.ProcessStartInfo]::new((Get-Process -Id $PID).Path)
                foreach ($argument in '-NoProfile', '-Command', "Import-Module '$module'; try { Resolve-NeoIPCAuth $Arguments } catch { `"error: `$_`" }") { $start.ArgumentList.Add($argument) }
                $start.RedirectStandardInput = $true
                $start.RedirectStandardOutput = $true
                $start.UseShellExecute = $false
                $null = $start.Environment.Remove('CI')
                $process = [System.Diagnostics.Process]::Start($start)
                try {
                    # The input stays open, as a parent's pipe does, so a question would wait for it.
                    $process.WaitForExit(120000) | Should -BeTrue
                    $process.StandardOutput.ReadToEnd() | Should -BeLike $Expected
                }
                finally { if (-not $process.HasExited) { $process.Kill($true) }; $process.Dispose() }
            }
        }

        Describe 'The callers of Resolve-NeoIPCAuth' {
            It 'ask for nothing under -WhatIf where no request is made' {
                Mock Resolve-NeoIPCAuth { throw 'The credentials were resolved.' }
                $removed = Remove-DHIS2PersonalAccessToken -Id 'TokAlice001' -Token 'SecretJunk' -Hostname dhis2.example.org -WhatIf 6>$null
                $removed.Outcome | Should -Be 'WouldDelete'
            }
            It 'all name the server the token is for, so that a refused one is found before the work begins' {
                $moduleBase = (Get-Module NeoIPC-Tools).ModuleBase
                $files = @(Get-ChildItem (Join-Path $moduleBase 'Public'), (Join-Path $moduleBase 'Private') -Filter *.ps1) +
                    @(Get-ChildItem (Join-Path $moduleBase '../..') -Filter *.ps1)
                $calls = foreach ($file in $files) {
                    $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$null, [ref]$null)
                    $ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] -and $node.GetCommandName() -eq 'Resolve-NeoIPCAuth' }, $true)
                }
                @($calls).Count | Should -BeGreaterOrEqual 14
                foreach ($call in $calls) {
                    $given = @($call.CommandElements | Where-Object { $_ -is [System.Management.Automation.Language.CommandParameterAst] }).ParameterName
                    foreach ($name in 'Hostname', 'Scheme', 'Port') {
                        $given | Should -Contain $name -Because "$(Split-Path -Leaf $call.Extent.File):$($call.Extent.StartLineNumber) calls it"
                    }
                }
            }
        }

        Describe 'Invoke-WithNeoIPCAuth' {
            It 'removes the token that the credentials take the place of, and leaves no variable behind that the caller did not have' {
                $names = 'NEOIPC_DHIS2_USER', 'NEOIPC_DHIS2_PASSWORD', 'NEOIPC_DHIS2_SESSION_ID', 'NEOIPC_TEST_EXTRA'
                $before = @{}
                foreach ($name in $names) {
                    $before[$name] = [Environment]::GetEnvironmentVariable($name, 'Process')
                    [Environment]::SetEnvironmentVariable($name, [NullString]::Value, 'Process')
                }
                [Environment]::SetEnvironmentVariable('NEOIPC_DHIS2_TOKEN', 'd2p_SecretJunk', 'Process')
                try {
                    $auth = @{ AuthType = 'Basic'; Username = 'someone'; Password = [System.Net.NetworkCredential]::new('', 'made-up').SecurePassword }
                    $inside = Invoke-WithNeoIPCAuth -Auth $auth -ExtraEnvVars @{ NEOIPC_TEST_EXTRA = $null } -ScriptBlock {
                        [pscustomobject]@{ User = $env:NEOIPC_DHIS2_USER; Password = $env:NEOIPC_DHIS2_PASSWORD
                            Present = @('NEOIPC_DHIS2_TOKEN', 'NEOIPC_DHIS2_SESSION_ID', 'NEOIPC_TEST_EXTRA' | Where-Object { Test-Path "Env:$_" }) }
                    }
                    $inside.User | Should -BeExactly 'someone'
                    $inside.Password | Should -BeExactly 'made-up'
                    $inside.Present | Should -BeNullOrEmpty
                    $env:NEOIPC_DHIS2_TOKEN | Should -BeExactly 'd2p_SecretJunk'
                    @($names | Where-Object { Test-Path "Env:$_" }) | Should -BeNullOrEmpty
                }
                finally { foreach ($name in $names) { [Environment]::SetEnvironmentVariable($name, $before[$name] ?? [NullString]::Value, 'Process') } }
            }
        }

        Describe 'Get-NeoIPCAuthPassword' {
            It 'returns nothing for token auth' {
                Get-NeoIPCAuthPassword -Auth @{ AuthType = 'Token'; Token = $script:V2LetterFirst } | Should -BeNullOrEmpty
            }
        }

        Describe 'Help' {
            It 'documents every parameter of <Name>' -ForEach @(
                @{ Name = 'Test-DHIS2PersonalAccessToken' }
                @{ Name = 'Resolve-NeoIPCAuth' }
                @{ Name = 'Get-NeoIPCAuthPassword' }
            ) {
                $help = Get-Help $Name -Full
                $help.Synopsis | Should -Not -BeLike "*$Name*" -Because 'a missing help block leaves Get-Help a synthesized syntax line'
                @($help.parameters.parameter | Where-Object { -not $_.description } | ForEach-Object name) | Should -BeNullOrEmpty
            }
            It 'parses a help block for every function of Public/Auth.ps1' {
                $path = Join-Path (Get-Module NeoIPC-Tools).ModuleBase 'Public/Auth.ps1'
                $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$null, [ref]$null)
                $functions = @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false))
                $functions.Count | Should -Be 3
                foreach ($f in $functions) { $f.GetHelpContent().Synopsis | Should -Not -BeNullOrEmpty -Because "$($f.Name) needs help" }
            }
        }
    }
}
