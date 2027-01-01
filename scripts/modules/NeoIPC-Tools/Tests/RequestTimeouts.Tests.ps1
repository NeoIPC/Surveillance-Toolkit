#Requires -Version 7.6

<#
.SYNOPSIS
    Pester tests that a DHIS2 request of the module ends within its time limits, and that the limits it sets are
    the ones PowerShell documents.

.DESCRIPTION
    Covers the two limits of Invoke-NeoIPCDhis2Request (Private/DHIS2Http.ps1) and the two protections no test
    held: the 10-second bound of the token check (Private/Auth.ps1) and that a redirected ordinary request
    (Invoke-NeoIPCDhis2Get) carries its token to no second server. The module holds the two numbers in one place; these tests set them small
    inside the module the way a child of the test process can: & (Get-Module NeoIPC-Tools) { $script:<name> = 2 }.
    Each timed case runs the module call in a child pwsh that bounds itself: a request with no limit ends that
    child with Ended=false rather than hang the suite. The servers are loopback TcpListeners of the RequestCredentials
    suite's shape: one that takes the connection and never answers, one that answers with headers and the first byte
    of the body and then goes silent, and two ports for the redirect, one of which captures its request.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/RequestTimeouts.Tests.ps1
#>

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '..') -Force

InModuleScope 'NeoIPC-Tools' {
    Describe 'The time a request may take' {
        BeforeAll {
            # Emptied, so that a machine proxy cannot answer a loopback address in place of the test server.
            $script:SavedProxy = [System.Net.Http.HttpClient]::DefaultProxy
            [System.Net.Http.HttpClient]::DefaultProxy = [System.Net.WebProxy]::new()

            $script:Token = 'd2p_' + ('Q' * 44) + '000000'
            # The synthetic token reaches the child through a file, never its command line: the -Token help of
            # this module warns that a token on a command line turns up wherever PowerShell quotes that line.
            $script:TokenFile = Join-Path $TestDrive 'token.txt'
            [System.IO.File]::WriteAllText($script:TokenFile, $script:Token, [System.Text.UTF8Encoding]::new($false))
            # The child that runs one module call and bounds itself, so that a request without a limit fails the
            # test instead of hanging the suite: it measures the call, and reports Ended=false when the call has
            # not returned after 30 seconds.
            $script:Runner = @'
#Requires -Version 7.6
param([string]$ModuleRoot, [string]$Case, [int]$Port, [int]$Conn, [int]$Op, [string]$TokenFile, [string]$OutFile)
[System.Net.Http.HttpClient]::DefaultProxy = [System.Net.WebProxy]::new()
$call = {
    param($ModuleRoot, $Case, $Port, $TokenFile, $Conn, $Op)
    $Token = [System.IO.File]::ReadAllText($TokenFile).Trim()
    Import-Module -Name $ModuleRoot -Force
    $auth = @{ AuthType = 'Token'; Token = $Token }
    # Inside the module, where its private request functions are visible and the two limit numbers live. A caught
    # error is re-raised as a terminating one, so the run carries one error record for the test to read.
    $run = {
        param($caseName, $a, $p, $connLimit, $opLimit)
        $script:Dhis2ConnectionTimeoutSeconds = $connLimit
        $script:Dhis2OperationTimeoutSeconds = $opLimit
        switch ($caseName) {
            'get-silent' { $null = Invoke-NeoIPCDhis2Get -Auth $a -Scheme 'http' -Hostname '127.0.0.1' -Port $p -Path 'api/x' -Confirm:$false }
            'post-silent' { $null = Invoke-NeoIPCDhis2Post -Auth $a -Scheme 'http' -Hostname '127.0.0.1' -Port $p -Path 'api/x' -Body '{}' -Confirm:$false }
            'get-stalled' { $null = Invoke-NeoIPCDhis2Get -Auth $a -Scheme 'http' -Hostname '127.0.0.1' -Port $p -Path 'api/x' -Confirm:$false }
            'post-stalled' { $null = Invoke-NeoIPCDhis2Post -Auth $a -Scheme 'http' -Hostname '127.0.0.1' -Port $p -Path 'api/x' -Body '{}' -Confirm:$false }
            'delete-silent' { $null = Invoke-NeoIPCDhis2Delete -Auth $a -Scheme 'http' -Hostname '127.0.0.1' -Port $p -Path 'api/x' -Confirm:$false }
        }
    }
    switch ($Case) {
        { $_ -in 'get-silent', 'post-silent', 'get-stalled', 'post-stalled', 'delete-silent' } {
            try { & (Get-Module NeoIPC-Tools) $run $Case $auth $Port $Conn $Op }
            catch {
                # Read here, where the record is still the one the module threw: rebuilt for the journey through
                # EndInvoke, a record comes back with its message but a category of NotSpecified and an error id
                # of RuntimeException.
                return [pscustomobject]@{
                    Category = "$($_.CategoryInfo.Category)"
                    ErrorId  = "$($_.FullyQualifiedErrorId)"
                    Message  = "$($_.Exception.Message)"
                }
            }
        }
        'token-check' {
            # The check's own refusal on a silent server is the end state; its text is no part of the test.
            try { & (Get-Module NeoIPC-Tools) { param($u, $t) $null = Send-NeoIPCTokenCheck -Uri $u -Token $t } "http://127.0.0.1:$Port/api/me?fields=id" $Token } catch { }
        }
    }
}
$ps = [powershell]::Create()
$null = $ps.AddScript($call).AddArgument($ModuleRoot).AddArgument($Case).AddArgument($Port).AddArgument($TokenFile).AddArgument($Conn).AddArgument($Op)
$stopped = [System.Diagnostics.Stopwatch]::StartNew()
# This build offers no Invoke(TimeSpan) overload, so the bound is the wait on the async handle.
$handle = $ps.BeginInvoke()
$ended = $handle.AsyncWaitHandle.WaitOne(30000)
$thrown = $null
$output = @()
if (-not $ended) { try { $ps.Stop() } catch { } } else { try { $output = @($ps.EndInvoke($handle)) } catch { $thrown = $_ } }
$stopped.Stop()
$records = @($ps.Streams.Error)
# A terminating error is not in the error stream: EndInvoke raises it, and the record it hands over is rebuilt
# across the boundary with a category of NotSpecified and an error id of RuntimeException. The timed cases catch
# their error inside and return its category, id and message as output; the fall-backs read the records that
# arrive on their own.
$last = if ($records.Count -gt 0) { $records[-1] } else { $null }
if ($thrown -and $thrown.Exception.ErrorRecord) { $last = $thrown.Exception.ErrorRecord }
$inside = if ($output.Count -gt 0 -and $null -ne $output[-1]) { $output[-1] } else { $null }
$answer = [pscustomobject]@{
    Ended    = $ended
    Seconds  = [math]::Round($stopped.Elapsed.TotalSeconds, 1)
    Category = $(if ($inside) { $inside.Category } elseif ($last) { "$($last.CategoryInfo.Category)" } else { '' })
    ErrorId  = $(if ($inside) { $inside.ErrorId } elseif ($last) { "$($last.FullyQualifiedErrorId)" } else { '' })
    Text     = ((@(foreach ($record in $records) { "$($record.Exception.Message)" }) + @(if ($last) { "$($last.Exception.Message)"; Get-Error -InputObject $last -ErrorAction SilentlyContinue | Out-String }) + @(if ($thrown) { "$($thrown.Exception.Message)" }) + @(if ($inside) { $inside.Message })) -join "`n")
}
[System.IO.File]::WriteAllText($OutFile, ($answer | ConvertTo-Json -Depth 100), [System.Text.UTF8Encoding]::new($false))
if (-not $ended) { [System.Environment]::Exit(3) }
'@
            function Start-BoundedCall {
                param([string]$Case, [int]$Port, [int]$Conn, [int]$Op)
                $runner = Join-Path $TestDrive "$([System.Guid]::NewGuid().ToString('N')).ps1"
                $outFile = "$runner.out"
                [System.IO.File]::WriteAllText($runner, $script:Runner, [System.Text.UTF8Encoding]::new($false))
                Write-Host "  [$Case] child starting against port $Port"
                & pwsh -NoProfile -NonInteractive -File $runner -ModuleRoot (Join-Path $PSScriptRoot '..') -Case $Case -Port $Port `
                    -Conn $Conn -Op $Op -TokenFile $script:TokenFile -OutFile $outFile 2>&1 | Out-Null
                if (-not (Test-Path -LiteralPath $outFile)) { return [pscustomobject]@{ Ended = $false; Seconds = -1; Category = ''; Text = 'the child wrote nothing' } }
                $answer = Get-Content -Raw -LiteralPath $outFile | ConvertFrom-Json
                Write-Host "  [$Case] child ended=$($answer.Ended) after $($answer.Seconds) s"
                $answer
            }

            # The loopback servers. Each answer case stops with its job; the silent ones are stopped by the test.
            function Start-SilentServer {
                $listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, 0)
                $listener.Start()
                $job = Start-ThreadJob -ArgumentList $listener {
                    param($listener)
                    $client = $null
                    try {
                        $client = $listener.AcceptTcpClient()
                        # The connection stays open and nothing answers: the wait a limit must end. The loop is
                        # chunked so Stop-Job can reach it, and the finally closes the socket on the way out.
                        while ($true) { Start-Sleep -Milliseconds 200 }
                    } catch { }
                    finally { if ($client) { $client.Dispose() } }
                }
                @{ Port = $listener.LocalEndpoint.Port; Job = $job; Listener = $listener }
            }
            # Headers and the first byte of a longer body, then silence: the answer stops between its parts.
            function Start-StalledServer {
                $listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, 0)
                $listener.Start()
                $job = Start-ThreadJob -ArgumentList $listener {
                    param($listener)
                    $client = $listener.AcceptTcpClient()
                    try {
                        $stream = $client.GetStream()
                        $head = "HTTP/1.1 200 OK`r`nContent-Type: application/json`r`nContent-Length: 1000`r`n`r`nx"
                        $stream.Write([System.Text.Encoding]::ASCII.GetBytes($head))
                        $stream.Flush()
                        # Chunked so Stop-Job can reach it.
                        while ($true) { Start-Sleep -Milliseconds 200 }
                    } catch { }
                    finally { $client.Dispose() }
                }
                @{ Port = $listener.LocalEndpoint.Port; Job = $job; Listener = $listener }
            }
            # Answers the request one time with the text given and returns what it was asked, as Start-Answer of the
            # RequestCredentials suite does.
            function Start-AnswerServer([string]$Status, [string[]]$Header, [string]$Body) {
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
            function Stop-Server($server) {
                # The listener first: a job sitting in AcceptTcpClient cannot be stopped while the socket waits,
                # and closing it is what lets that call throw and the job end.
                if ($server.Listener) { $server.Listener.Dispose() }
                if ($server.Job) { $null = $server.Job | Wait-Job -Timeout 3 | Stop-Job; $null = Remove-Job -Force -Job $server.Job -ErrorAction SilentlyContinue }
            }
        }
        AfterAll {
            [System.Net.Http.HttpClient]::DefaultProxy = $script:SavedProxy
        }
        BeforeEach { $script:Server = $null }
        AfterEach { if ($script:Server) { Stop-Server $script:Server } }

        It 'ships a connection limit wide enough for an import and an operation limit for the silence between parts' {
            # The timed cases above set their own small limits, so this is where the shipped values are pinned:
            # a tighter connection limit would cut off a metadata import that legitimately runs long, and these
            # tests bound the wait, never the length of a sound answer.
            $script:Dhis2ConnectionTimeoutSeconds | Should -Be 1800
            $script:Dhis2OperationTimeoutSeconds | Should -Be 120
        }

        It 'ends a <Case> within the connection limit, naming the host and the limit' -ForEach @(
            @{ Case = 'get-silent'; Writes = $false; ErrorId = 'NeoIPCDhis2ConnectionTimeout' }
            @{ Case = 'post-silent'; Writes = $true; ErrorId = 'NeoIPCDhis2ConnectionTimeout' }
            @{ Case = 'delete-silent'; Writes = $true; ErrorId = 'NeoIPCDhis2ConnectionTimeout' }
        ) {
            # A server that takes the connection and never answers: the wait PowerShell bounds is the one up to the
            # response headers, which covers the connection, the request's upload, and the server's thinking.
            $script:Server = Start-SilentServer
            $answer = Start-BoundedCall -Case $Case -Port $script:Server.Port -Conn '2' -Op '2'
            $answer.Ended | Should -BeTrue -Because 'the request must not run for ever; without a limit this child would end with Ended=false after its own 30 seconds'
            $answer.Seconds | Should -BeLessThan 12
            $answer.Category | Should -Be 'OperationTimeout'
            $answer.ErrorId | Should -Be $ErrorId -Because 'the error says which of the two limits it ran out of'
            $answer.Text | Should -BeLike '*127.0.0.1*' -Because 'the error names the host it waited on'
            $answer.Text | Should -BeLike '*connection limit of 2 seconds*'
            if ($Writes) {
                $answer.Text | Should -BeLike '*look at the server before you send it again*' -Because 'a request that writes may yet have been carried out'
            } else {
                $answer.Text | Should -Not -BeLike '*send it again*' -Because 'a GET leaves nothing the server could have carried out'
            }
        }

        It 'ends a <Case> within the operation limit when the answer stops between its parts' -ForEach @(
            @{ Case = 'get-stalled'; Writes = $false; ErrorId = 'NeoIPCDhis2OperationTimeout' }
            @{ Case = 'post-stalled'; Writes = $true; ErrorId = 'NeoIPCDhis2OperationTimeout' }
        ) {
            # Headers and one byte at once, then silence: only a limit on the silence between two reads ends this.
            $script:Server = Start-StalledServer
            $answer = Start-BoundedCall -Case $Case -Port $script:Server.Port -Conn '2' -Op '2'
            $answer.Ended | Should -BeTrue -Because 'the answer must not run for ever; without a limit this child would end with Ended=false after its own 30 seconds'
            $answer.Seconds | Should -BeLessThan 12
            $answer.Category | Should -Be 'OperationTimeout'
            $answer.ErrorId | Should -Be $ErrorId -Because 'the error says which of the two limits it ran out of'
            $answer.Text | Should -BeLike '*127.0.0.1*'
            $answer.Text | Should -BeLike '*went silent for more than 2 seconds*'
            if ($Writes) {
                $answer.Text | Should -BeLike '*look at the server before you send it again*' -Because 'a request that writes may yet have been carried out'
            } else {
                $answer.Text | Should -Not -BeLike '*send it again*' -Because 'a GET leaves nothing the server could have carried out'
            }
        }

        Context 'The protections no test held' {
            It 'the token check gives up on a server that takes the connection within the 10 seconds it sets' {
                # The check of Private/Auth.ps1 sets its own HttpClient of 10 seconds; this pins that bound so a
                # change to it has to say so here.
                $script:Server = Start-SilentServer
                $answer = Start-BoundedCall -Case 'token-check' -Port $script:Server.Port -Conn '2' -Op '2'
                $answer.Ended | Should -BeTrue -Because 'the check must give up; without its limit this child would end with Ended=false after its own 30 seconds'
                $answer.Seconds | Should -BeGreaterOrEqual 8 -Because 'the silent server answers nothing, so this is the 10-second bound, not a faster refusal'
                $answer.Seconds | Should -BeLessThan 25
            }
            It 'a redirect of an ordinary request carries the token to no second server' {
                # Two local ports: the redirect names the second one, which captures the request it gets. The second
                # must see the request and none of the token; seeing the request is what keeps this from passing
                # because nothing ever reached it.
                # A body Invoke-RestMethod parses to a value: '{}' alone parses to nothing, which would make the test
                # fail on an empty answer and not on what the redirect carried.
                $target = Start-AnswerServer '200 OK' @('Content-Type: application/json') '{"id":"x"}'
                $script:Server = Start-AnswerServer '302 Found' @("Location: http://127.0.0.1:$($target.Port)/api/y") ''
                Write-Host "  [redirect] asking port $($script:Server.Port), redirected to $($target.Port)"
                $answer = $null
                $caught = [System.Collections.Generic.List[object]]::new()
                try { $answer = Invoke-NeoIPCDhis2Get -Auth @{ AuthType = 'Token'; Token = $script:Token } -Scheme 'http' -Hostname '127.0.0.1' -Port $script:Server.Port -Path 'api/x' -Confirm:$false }
                catch { $caught.Add($_) }
                $asked = $target.Job | Receive-Job -Wait -AutoRemoveJob -ErrorAction SilentlyContinue
                $null = $script:Server.Job | Receive-Job -Wait -AutoRemoveJob
                $caught.Count | Should -Be 0 -Because "the second server answers 200; $([string]::Join('; ', @($caught | ForEach-Object { $_.Exception.Message })))"
                $answer | Should -Not -BeNullOrEmpty
                "$asked" | Should -BeLike '*GET /api/y HTTP*' -Because 'the request really went to the second server'
                "$asked" | Should -Not -BeLike '*QQQQ*' -Because 'the token of the first request must not reach the server the redirect names'
            }
        }
    }
}
