#Requires -Version 7.6

<#
.SYNOPSIS
    Pester tests that no request of the module leaves its credentials in an error or a stream.

.DESCRIPTION
    Covers the verbs of Private/DHIS2Http.ps1 with Invoke-NeoIPCDhis2Request, through which each of them sends, and
    Send-NeoIPCTokenCheck (Private/Auth.ps1). Each request goes out for real, with made-up credentials, to the loopback
    address: to a port where nobody listens, or to one where the test answers a single request. No proxy is used, whatever
    the environment names.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/RequestCredentials.Tests.ps1
#>

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '..') -Force

InModuleScope 'NeoIPC-Tools' {
    Describe 'The credentials of a request' {
        BeforeAll {
            $script:SavedProxy = [System.Net.Http.HttpClient]::DefaultProxy
            [System.Net.Http.HttpClient]::DefaultProxy = [System.Net.WebProxy]::new()

            $script:Token = 'd2p_' + ('Q' * 44) + '000000'
            $script:Auths = @{
                Token = @{ AuthType = 'Token'; Token = $script:Token }
                Basic = @{ AuthType = 'Basic'; Username = 'someone'; Password = [System.Net.NetworkCredential]::new('', 'MadeUpPassword').SecurePassword }
            }
            # A token, a password, and the form in which a request carries a username with a password.
            $script:Secrets = 'QQQQ', 'MadeUpPassword', [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes('someone:MadeUpPassword'))

            # Answers one request on a loopback port with the text given; the job returns the request it got.
            function Start-Answer([string]$Status, [string[]]$Header, [string]$Body) {
                $listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, 0)
                $listener.Start()
                $answer = (@("HTTP/1.1 $Status") + $Header + "Content-Length: $($Body.Length)" + 'Connection: close' | Where-Object { $_ }) -join "`r`n"
                $job = Start-ThreadJob -ArgumentList $listener, "$answer`r`n`r`n$Body" {
                    param($listener, $answer)
                    $client = $listener.AcceptTcpClient()
                    try {
                        $stream = $client.GetStream()
                        $buffer = [byte[]]::new(8192)
                        $text = ''
                        while (-not $text.Contains("`r`n`r`n")) {
                            $read = $stream.Read($buffer, 0, $buffer.Length)
                            if ($read -eq 0) { break }
                            $text += [System.Text.Encoding]::ASCII.GetString($buffer, 0, $read)
                        }
                        $stream.Write([System.Text.Encoding]::ASCII.GetBytes($answer))
                        $text
                    }
                    finally { $client.Dispose(); $listener.Stop() }
                }
                @{ Port = $listener.LocalEndpoint.Port; Job = $job }
            }

            # What a person can read of an error.
            function Get-RecordText($Record) {
                $Record | Format-List * -Force | Out-String -Width 4096
                Get-Error -InputObject $Record | Out-String -Width 4096
                if ($Record -is [System.Management.Automation.ErrorRecord]) {
                    "$($Record.TargetObject) $($Record.TargetObject.Headers)"
                    $Record.InvocationInfo.BoundParameters | ConvertTo-Json -Depth 5 -WarningAction SilentlyContinue
                }
            }
            # The errors a call added to $Error, which held $Before when it began. The list has a maximum length, so its count
            # need not grow.
            function Get-NewError([object[]]$Before) {
                foreach ($record in @($global:Error)) {
                    if ($Before.Count -gt 0 -and [object]::ReferenceEquals($record, $Before[0])) { break }
                    $record
                }
            }
            function Send-ByVerb([string]$Verb, [hashtable]$Auth, [int]$Port) {
                $request = @{ Auth = $Auth; Path = 'api/x'; Scheme = 'http'; Hostname = '127.0.0.1'; Port = $Port }
                switch ($Verb) {
                    'GET' { Invoke-NeoIPCDhis2Get @request }
                    'GET for the status alone' { Get-NeoIPCDhis2StatusCode @request }
                    'DELETE' { Invoke-NeoIPCDhis2Delete @request -AllowUnencrypted -Confirm:$false }
                    'PUT' { Invoke-NeoIPCDhis2Put @request -Body '{}' -Confirm:$false }
                    'PATCH' { Invoke-NeoIPCDhis2Patch @request -Body '[]' -Confirm:$false }
                    'POST' { Invoke-NeoIPCDhis2Post @request -Body '{}' -Confirm:$false }
                }
            }
        }
        AfterAll { [System.Net.Http.HttpClient]::DefaultProxy = $script:SavedProxy }

        It 'are in no error and no stream after a <Verb> without an answer, by <AuthType>' -ForEach @(
            foreach ($verb in 'GET', 'GET for the status alone', 'DELETE', 'PUT', 'PATCH', 'POST') {
                foreach ($authType in 'Token', 'Basic') { @{ Verb = $verb; AuthType = $authType } }
            }
        ) {
            $before = @($global:Error)
            $caught = [System.Collections.Generic.List[object]]::new()
            $DebugPreference = 'Continue'
            $VerbosePreference = 'Continue'
            $streams = & { try { Send-ByVerb $Verb $script:Auths[$AuthType] 1 } catch { $caught.Add($_) } } *>&1 | Out-String -Width 4096
            $DebugPreference = 'SilentlyContinue'
            $VerbosePreference = 'SilentlyContinue'

            $caught.Count | Should -Be 1
            $new = @(Get-NewError $before)
            @($new | Where-Object { $_.Exception -is [System.Net.Http.HttpRequestException] }).Count | Should -BeGreaterThan 0 -Because 'the error of the request itself is among those read here'
            $text = @(foreach ($record in @($caught) + $new) { Get-RecordText $record }) -join "`n"
            foreach ($secret in $script:Secrets) {
                $text | Should -Not -BeLike "*$secret*"
                $streams | Should -Not -BeLike "*$secret*"
            }
        }

        It 'reach the server with a <Verb>, whose status and body come back, by <AuthType>' -ForEach @(
            foreach ($verb in 'PUT', 'PATCH', 'POST') {
                foreach ($authType in 'Token', 'Basic') { @{ Verb = $verb; AuthType = $authType } }
            }
        ) {
            $server = Start-Answer '409 Conflict' 'Content-Type: application/json' '{"status":"ERROR"}'
            $answer = Send-ByVerb $Verb $script:Auths[$AuthType] $server.Port
            $answer.StatusCode | Should -Be 409
            $answer.Body.status | Should -BeExactly 'ERROR'
            $sent = if ($AuthType -eq 'Token') { "ApiToken $($script:Token)" } else { "Basic $($script:Secrets[2])" }
            $server.Job | Receive-Job -Wait -AutoRemoveJob | Should -BeLike "$Verb /api/x HTTP/1.1*Authorization: $sent*"
        }

        Context 'Send-NeoIPCTokenCheck' {
            It 'sends the token once and returns the status, the challenge, and the body' {
                $server = Start-Answer '401 Unauthorized' 'WWW-Authenticate: ApiToken', 'Content-Type: application/json' '{"message":"x"}'
                $answer = Send-NeoIPCTokenCheck -Uri "http://127.0.0.1:$($server.Port)/api/me?fields=id" -Token $script:Token
                $answer.StatusCode | Should -Be 401
                $answer.Challenge | Should -BeExactly 'ApiToken'
                $answer.Content | Should -BeExactly '{"message":"x"}'
                $server.Job | Receive-Job -Wait -AutoRemoveJob | Should -BeLike "GET /api/me``?fields=id HTTP/1.1*Authorization: ApiToken $($script:Token)*"
            }
            It 'returns <Expected> for <Case>, with the token in no error and no stream' -ForEach @(
                # The address the redirect names answers nobody.
                @{ Case = 'a redirect, which it does not follow'; Answered = $true; Expected = '302' }
                @{ Case = 'a server that does not answer'; Answered = $false; Expected = 'nothing' }
            ) {
                $server = if ($Answered) { Start-Answer '302 Found' 'Location: http://127.0.0.1:1/login' '' } else { @{ Port = 1 } }
                $before = @($global:Error)
                $streams = Send-NeoIPCTokenCheck -Uri "http://127.0.0.1:$($server.Port)/api/me?fields=id" -Token $script:Token -Debug -Verbose *>&1
                if ($Answered) { $null = $server.Job | Receive-Job -Wait -AutoRemoveJob }
                $status = @($streams | Where-Object { $_.PSObject.Properties['StatusCode'] } | ForEach-Object StatusCode)
                "$(if ($status) { $status } else { 'nothing' })" | Should -BeExactly $Expected
                $new = @(Get-NewError $before)
                $new.Count | Should -Be $(if ($Answered) { 0 } else { 1 })
                $text = @(foreach ($record in $new) { Get-RecordText $record }) + ($streams | Out-String -Width 4096) -join "`n"
                $text | Should -Not -BeLike '*QQQQ*'
            }
        }
    }
}
