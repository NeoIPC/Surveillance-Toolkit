#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Pester tests that the report builders and Invoke-WithNeoIPCAuth leave the caller's process
    environment as they found it.

.DESCRIPTION
    The builders run in a runspace of the test process, not a child pwsh: the environment writes
    under test are process-wide, so a child process would hide exactly the leak a caller running
    the builder from its own session suffers. The PATH leads with stub quarto (and, where a route
    decodes a dataset in R, a stub Rscript forwarding expression calls to the real one), and each
    stub logs the command it was called with and its own observation of LC_ALL, read from the
    environment block so that present-but-empty and removed stay distinguishable. The whole process
    environment is snapshotted before each run and compared afterwards. CI is set for every run and
    the routes are the credential-free ones (a DataFile, or -Combined, with a shape-valid synthetic
    token), so no DHIS2 instance is reached: with CI set, Test-NeoIPCCredentialPrompt returns false
    on its first line and Resolve-NeoIPCAuth can neither send a check nor ask for credentials.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/BuilderEnvironmentScope.Tests.ps1
#>

BeforeAll {
    $script:ScriptsDir = Join-Path $PSScriptRoot '..' '..' '..'
    $script:ModulePath = Join-Path $ScriptsDir 'modules/NeoIPC-Tools/NeoIPC-Tools.psd1'
    $script:PwshPath = (Get-Command pwsh).Source
    # Shape-valid version-2 personal access token, per Test-DHIS2PersonalAccessToken; the checksum
    # is DHIS2's to verify and nothing is ever sent, so this synthetic value names no credential.
    $script:SyntheticToken = 'd2p_' + ('a' * 44) + 'ABC123'
    $script:RealRscript = (Get-Command -Name Rscript -ErrorAction SilentlyContinue).Source

    # The builder runs through a caller script replaying the argument tokens as typed code, the
    # same replay as Invoke-BuilderChild in ReferenceReportBuilder.Tests.ps1: -File would bind an
    # array value one token at a time, and a script's exit stays inside the caller script it runs
    # in, which keeps the test session (and Pester) untouched.
    $script:CallerPath = Join-Path $TestDrive 'Invoke-BuilderInRunspace.ps1'
    $callerLines = @(
        'param($Builder, $ArgumentsFile)'
        '$PSStyle.OutputRendering = ''PlainText'''
        '$ErrorView = ''NormalView'''
        '$tokens = @((Get-Content -LiteralPath $ArgumentsFile -Raw | ConvertFrom-Json))'
        '$parts = foreach ($token in $tokens) { if ("$token" -match ''^-[A-Za-z][A-Za-z0-9-]*(:\$(true|false))?$'') { $token } elseif ("$token" -match ''^-'') { throw "cannot replay builder argument: $token" } elseif ($null -eq $token) { "''''" } else { ("''" + ($token -replace "''", "''''") + "''") } }'
        '$call = [scriptblock]::Create("& `$Builder $($parts -join '' ''); `$script:succeeded = `$?")'
        '& $call'
        'if ($LASTEXITCODE) { exit $LASTEXITCODE }'
        'if ($succeeded) { exit 0 } else { exit 1 }'
    )
    [System.IO.File]::WriteAllText($script:CallerPath, (($callerLines -join "`n") + "`n"), [System.Text.UTF8Encoding]::new($false))

    # Test-QuartoInstallation runs `quarto check install` and `quarto check knitr` before any
    # render, and fails the build on a nonzero exit or output matching Error, ERROR, FAILED, or NOT
    # FOUND; the stub therefore answers `check` with a plain ok line and exits 0 there, so only the
    # render is ever made to fail. The render command and its LC_ALL observation share one log line,
    # and the render's exit code is taken from NEOIPC_FAKE_QUARTO_EXIT so a test can make it fail.
    $script:StubsDir = Join-Path $TestDrive 'stubs'
    New-Item -ItemType Directory -Path $script:StubsDir | Out-Null
    @'
#!/usr/bin/env pwsh
#Requires -Version 7.6
$present = [Environment]::GetEnvironmentVariables().Contains('LC_ALL')
$value = [Environment]::GetEnvironmentVariable('LC_ALL', 'Process')
$obs = if (-not $present) { 'absent' } elseif ([string]::IsNullOrEmpty($value)) { 'empty' } else { $value }
if ($args.Length -gt 0 -and $args[0] -eq 'check') { Write-Output 'Quarto installation check ok.'; exit 0 }
Add-Content -LiteralPath ${env:NEOIPC_FAKE_QUARTO_LOG} -Value "$($args[0])`tLC_ALL:$obs"
if ($env:NEOIPC_FAKE_QUARTO_EXIT) { exit [int]$env:NEOIPC_FAKE_QUARTO_EXIT }
exit 0
'@ | Set-Content -LiteralPath (Join-Path $script:StubsDir 'quarto.ps1') -Encoding utf8NoBOM

    # The second directory also stubs Rscript, for routes that name a generation script by --file:
    # the stub copies a prepared dataset over what the call would write, as the harness of
    # ReferenceReportBuilder.Tests.ps1 does, and forwards expression calls (-e) to the real Rscript,
    # whose floor gate must really decode the dataset. The partner route runs without this stub: it
    # decodes its data file with the real Rscript, and swallowing that call would fail the build
    # for a reason unrelated to the environment.
    $script:RscriptStubsDir = Join-Path $TestDrive 'stubs-r'
    New-Item -ItemType Directory -Path $script:RscriptStubsDir | Out-Null
    Copy-Item -LiteralPath (Join-Path $script:StubsDir 'quarto.ps1') -Destination $script:RscriptStubsDir
    @'
#!/usr/bin/env pwsh
#Requires -Version 7.6
$present = [Environment]::GetEnvironmentVariables().Contains('LC_ALL')
$value = [Environment]::GetEnvironmentVariable('LC_ALL', 'Process')
$obs = if (-not $present) { 'absent' } elseif ([string]::IsNullOrEmpty($value)) { 'empty' } else { $value }
Add-Content -LiteralPath ${env:NEOIPC_FAKE_RSCRIPT_LOG} -Value "$($args[0])`tLC_ALL:$obs"
if ($args -ccontains '-e') { & $env:NEOIPC_FAKE_RSCRIPT_REAL @args; exit $LASTEXITCODE }
$fileIndex = [Array]::IndexOf($args, '--file')
if ($fileIndex -ge 0 -and $fileIndex + 1 -lt $args.Count -and ${env:NEOIPC_FAKE_RSCRIPT_DATASET}) {
    Copy-Item -LiteralPath ${env:NEOIPC_FAKE_RSCRIPT_DATASET} -Destination $args[$fileIndex + 1] -Force
}
exit 0
'@ | Set-Content -LiteralPath (Join-Path $script:RscriptStubsDir 'Rscript.ps1') -Encoding utf8NoBOM

    $script:EnvSnapshot = {
        # One element per variable, not one joined string: a value that carries newlines must stay
        # one element, so a change to it cannot cancel out against another variable's line.
        @([Environment]::GetEnvironmentVariables('Process').GetEnumerator() |
            Sort-Object Name | ForEach-Object { "$($_.Key)=$($_.Value)" })
    }

    # One run of one builder in a runspace of this process, with the caller's environment seeded:
    # a caller-sentinel LC_ALL, token, and backup password, and CI to keep every credential path
    # silent. The snapshot is taken after the seeding and the stub PATH, before the run; the
    # environment the test process ends with is not part of the comparison, only the run's effect
    # on the process. The caller's exit code comes back as a sentinel line because a builder that
    # renders successfully never exits and leaves the last native command's code behind.
    $script:InvokeInRunspace = {
        param($BuilderPath, $Arguments, $StubsDir, $QuartoLog, $RscriptLog, $DatasetForRscript, [int]$QuartoExit = 0)
        $names = 'PATH', 'CI', 'LC_ALL', 'NEOIPC_DHIS2_TOKEN', 'NEOIPC_BACKUP_PASSWORD',
            'NEOIPC_FAKE_QUARTO_LOG', 'NEOIPC_FAKE_RSCRIPT_LOG', 'NEOIPC_FAKE_RSCRIPT_REAL',
            'NEOIPC_FAKE_RSCRIPT_DATASET', 'NEOIPC_FAKE_QUARTO_EXIT'
        $saved = [ordered]@{}
        foreach ($name in $names) { $saved[$name] = [Environment]::GetEnvironmentVariable($name, 'Process') }
        try {
            $env:PATH = "$StubsDir$([System.IO.Path]::PathSeparator)$env:PATH"
            $env:CI = 'true'
            $env:LC_ALL = 'de_DE.UTF-8'
            $env:NEOIPC_DHIS2_TOKEN = 'caller-kept'
            $env:NEOIPC_BACKUP_PASSWORD = 'caller-kept'
            ${env:NEOIPC_FAKE_QUARTO_LOG} = $QuartoLog
            ${env:NEOIPC_FAKE_RSCRIPT_LOG} = $RscriptLog
            ${env:NEOIPC_FAKE_RSCRIPT_REAL} = $RealRscript
            if ($DatasetForRscript) { ${env:NEOIPC_FAKE_RSCRIPT_DATASET} = $DatasetForRscript }
            else { [Environment]::SetEnvironmentVariable('NEOIPC_FAKE_RSCRIPT_DATASET', [NullString]::Value, 'Process') }
            if ($QuartoExit -ne 0) { ${env:NEOIPC_FAKE_QUARTO_EXIT} = "$QuartoExit" }
            else { [Environment]::SetEnvironmentVariable('NEOIPC_FAKE_QUARTO_EXIT', [NullString]::Value, 'Process') }
            $before = & $EnvSnapshot
            $argumentsFile = Join-Path $TestDrive ('builder-arguments-' + [guid]::NewGuid().ToString('N') + '.json')
            [System.IO.File]::WriteAllText($argumentsFile, (ConvertTo-Json -InputObject @($Arguments) -Compress -Depth 100))
            $ps = [powershell]::Create()
            try {
                [void]$ps.AddScript("& '$CallerPath' -Builder '$BuilderPath' -ArgumentsFile '$argumentsFile'; 'EXITCODE|' + [string]`$LASTEXITCODE")
                $output = @($ps.Invoke() | ForEach-Object { "$_" })
                $runErrors = @($ps.Streams.Error | ForEach-Object { $_.ToString() })
            } finally { $ps.Dispose() }
            $after = & $EnvSnapshot
            $exitLine = @($output | Where-Object { $_ -like 'EXITCODE|*' }) | Select-Object -First 1
            $exit = if ($exitLine) { [int]$exitLine.Substring(9) } else { -99 }
            [pscustomobject]@{
                Exit   = $exit
                Before = $before
                After  = $after
                Lines  = @($output | Where-Object { $_ -notlike 'EXITCODE|*' })
                Errors = $runErrors
            }
        } finally {
            # $null on this .NET call binds as an empty string, which would leave a name the caller
            # never had present and empty for every later snapshot; NullString is what removes it.
            foreach ($name in $names) {
                if ($null -eq $saved[$name]) { [Environment]::SetEnvironmentVariable($name, [NullString]::Value, 'Process') }
                else { [Environment]::SetEnvironmentVariable($name, $saved[$name], 'Process') }
            }
        }
    }

    # The two assertion texts every builder context repeats: the environment must come back
    # identical, and the stub must have seen the render without an LC_ALL of its own while the
    # caller's sentinel stood outside the run. A failure names the variables that differ, never
    # their values: a build's environment can carry a real credential, and a failing run writes
    # its assertion text into the log of a public build.
    # Compares whole KEY=VALUE elements case-sensitively: a value restored with changed letter
    # case is a changed value, on Linux a name with changed case a changed name.
    $script:EnvironmentDifference = {
        param($Result)
        @(Compare-Object -CaseSensitive $Result.Before $Result.After |
            ForEach-Object { "$($_.SideIndicator) $(($_.InputObject -split '=', 2)[0])" } | Sort-Object -Unique -CaseSensitive)
    }
    $script:AssertEnvironmentUnchanged = {
        param($Result)
        # An empty pipeline binds no parameter set for Should, so the list of differing names is
        # joined to one string before the assertion.
        (& $EnvironmentDifference $Result) -join ' ;; ' | Should -Be '' -Because 'every environment variable must stand after the run as before it, by name and value (=> gained or changed, <= lost or of an older value)'
    }
    $script:AssertRenderSawLcAllRemoved = {
        param($QuartoLog)
        $lines = @(Get-Content -LiteralPath $QuartoLog)
        @($lines | Where-Object { $_ -like "render`t*" }).Count | Should -BeGreaterThan 0 -Because 'the build must really have reached a render'
        $withLocale = @($lines | Where-Object { $_ -like "render`t*" -and $_ -notlike "render`tLC_ALL:absent" })
        $withLocale.Count | Should -Be 0 -Because ('every render child must run with no LC_ALL of its own, not an empty one; observed: ' + ($withLocale -join ' ;; '))
    }
}

# Decided during discovery, so that it can gate -Skip: the DataFile routes decode their datasets in R.
$script:RscriptAvailable = [bool](Get-Command -Name Rscript -ErrorAction SilentlyContinue)

Describe 'Build-ValidationReport leaves the caller''s environment alone' {
    BeforeAll { $script:Builder = Join-Path $ScriptsDir 'Build-ValidationReport.ps1' }

    It 'renders the combined report and restores every environment variable' {
        $log = Join-Path $TestDrive 'validation-success-quarto.txt'
        $out = Join-Path $TestDrive 'validation-out-success'
        $result = & $InvokeInRunspace $Builder @('-Combined', '-Token', $SyntheticToken, '-OutputDir', $out, '-Confirm:$false') $StubsDir $log $null $null
        $result.Exit | Should -Be 0 -Because (($result.Lines + $result.Errors) -join ' | ')
        & $AssertEnvironmentUnchanged $result
        & $AssertRenderSawLcAllRemoved $log
    }

    It 'restores every environment variable when the render fails' {
        $log = Join-Path $TestDrive 'validation-failure-quarto.txt'
        $out = Join-Path $TestDrive 'validation-out-failure'
        $result = & $InvokeInRunspace $Builder @('-Combined', '-Token', $SyntheticToken, '-OutputDir', $out, '-Confirm:$false') $StubsDir $log $null $null 1
        $result.Exit | Should -Be 1 -Because ('the made-to-fail render must be what ended the build, with its own code 1; ' + (($result.Lines + $result.Errors) -join ' | '))
        & $AssertEnvironmentUnchanged $result
        & $AssertRenderSawLcAllRemoved $log
    }
}

Describe 'Build-PatientDataReport leaves the caller''s environment alone' {
    BeforeAll { $script:Builder = Join-Path $ScriptsDir 'Build-PatientDataReport.ps1' }

    It 'renders the report and restores every environment variable' {
        $log = Join-Path $TestDrive 'patient-success-quarto.txt'
        $out = Join-Path $TestDrive 'patient-out-success'
        $result = & $InvokeInRunspace $Builder @(
            '-PatientId', 'PATIENT-1', '-DepartmentCode', 'DEPT_A1', '-Token', $SyntheticToken, '-OutputDir', $out, '-Confirm:$false'
        ) $RscriptStubsDir $log (Join-Path $TestDrive 'patient-success-rscript.txt') $null
        $result.Exit | Should -Be 0 -Because (($result.Lines + $result.Errors) -join ' | ')
        & $AssertEnvironmentUnchanged $result
        & $AssertRenderSawLcAllRemoved $log
    }

    It 'restores every environment variable when the render fails' {
        $log = Join-Path $TestDrive 'patient-failure-quarto.txt'
        $out = Join-Path $TestDrive 'patient-out-failure'
        $result = & $InvokeInRunspace $Builder @(
            '-PatientId', 'PATIENT-1', '-DepartmentCode', 'DEPT_A1', '-Token', $SyntheticToken, '-OutputDir', $out, '-Confirm:$false'
        ) $RscriptStubsDir $log (Join-Path $TestDrive 'patient-failure-rscript.txt') $null 1
        $result.Exit | Should -Be 1 -Because ('the made-to-fail render must be what ended the build, with its own code 1; ' + (($result.Lines + $result.Errors) -join ' | '))
        & $AssertEnvironmentUnchanged $result
        & $AssertRenderSawLcAllRemoved $log
    }
}

Describe 'Build-PartnerCertificate leaves the caller''s environment alone' {
    BeforeAll {
        $script:Builder = Join-Path $ScriptsDir 'Build-PartnerCertificate.ps1'
        $signatureImage = Join-Path $TestDrive 'signature.png'
        [System.IO.File]::WriteAllBytes($signatureImage, [byte[]](137, 80, 78, 71))
    }

    It 'renders the certificate and restores every environment variable' {
        $log = Join-Path $TestDrive 'certificate-success-quarto.txt'
        $out = Join-Path $TestDrive 'certificate-out-success'
        $result = & $InvokeInRunspace $Builder @(
            '-Signatory', 'A Signatory', '-SignatureImagePath', $signatureImage,
            '-StartYear', '2025', '-EndYear', '2026', '-NumberOfPatients', '1',
            '-HospitalName', 'Synthetic Hospital', '-Token', $SyntheticToken, '-OutputDir', $out, '-Confirm:$false'
        ) $RscriptStubsDir $log (Join-Path $TestDrive 'certificate-success-rscript.txt') $null
        $result.Exit | Should -Be 0 -Because (($result.Lines + $result.Errors) -join ' | ')
        & $AssertEnvironmentUnchanged $result
        & $AssertRenderSawLcAllRemoved $log
    }

    It 'restores every environment variable when the render fails' {
        $log = Join-Path $TestDrive 'certificate-failure-quarto.txt'
        $out = Join-Path $TestDrive 'certificate-out-failure'
        $result = & $InvokeInRunspace $Builder @(
            '-Signatory', 'A Signatory', '-SignatureImagePath', $signatureImage,
            '-StartYear', '2025', '-EndYear', '2026', '-NumberOfPatients', '1',
            '-HospitalName', 'Synthetic Hospital', '-Token', $SyntheticToken, '-OutputDir', $out, '-Confirm:$false'
        ) $RscriptStubsDir $log (Join-Path $TestDrive 'certificate-failure-rscript.txt') $null 1
        $result.Exit | Should -Be 1 -Because ('the made-to-fail render must be what ended the build, with its own code 1; ' + (($result.Lines + $result.Errors) -join ' | '))
        & $AssertEnvironmentUnchanged $result
        & $AssertRenderSawLcAllRemoved $log
    }
}

Describe 'Build-PartnerReport leaves the caller''s environment alone' -Skip:(-not $script:RscriptAvailable) {
    BeforeAll {
        $script:Builder = Join-Path $ScriptsDir 'Build-PartnerReport.ps1'
        # The dataset is what the real writer produces, made by the same R that reads it, as in
        # PartnerReportBuilder.Tests.ps1: the serialized shape belongs to the installed jsonlite.
        $gen = Join-Path $TestDrive 'make-partner-dataset.R'
        @'
args <- commandArgs(trailingOnly = TRUE)
writeLines(jsonlite::serializeJSON(structure(
    list(metadata = list(own = list(dataset_options = list(department_filter = c('NEO_TEST_A'))))),
    class = 'neoipcr_bnch_ds')), args[[1]])
'@ | Set-Content -LiteralPath $gen -Encoding utf8NoBOM
        $script:Dataset = Join-Path $TestDrive 'partner-dataset.json'
        & Rscript --vanilla $gen $Dataset
        if ($LASTEXITCODE -ne 0) { throw "The R fixture writer failed with exit code $LASTEXITCODE." }
    }

    It 'renders from the data file and restores every environment variable' {
        $log = Join-Path $TestDrive 'partner-success-quarto.txt'
        $out = Join-Path $TestDrive 'partner-out-success'
        $result = & $InvokeInRunspace $Builder @('-DataFile', $Dataset, '-OutputDir', $out, '-Confirm:$false') $StubsDir $log $null $null
        $result.Exit | Should -Be 0 -Because (($result.Lines + $result.Errors) -join ' | ')
        & $AssertEnvironmentUnchanged $result
        # The render loop runs once per site and locale; the default locale has no territory, so
        # every render child must have run without an LC_ALL of its own.
        & $AssertRenderSawLcAllRemoved $log
    }

    It 'restores every environment variable when the render fails' {
        $log = Join-Path $TestDrive 'partner-failure-quarto.txt'
        $out = Join-Path $TestDrive 'partner-out-failure'
        $result = & $InvokeInRunspace $Builder @('-DataFile', $Dataset, '-OutputDir', $out, '-Confirm:$false') $StubsDir $log $null $null 1
        $result.Exit | Should -Be 1 -Because ('the made-to-fail render must be what ended the build, with its own code 1; ' + (($result.Lines + $result.Errors) -join ' | '))
        & $AssertEnvironmentUnchanged $result
        & $AssertRenderSawLcAllRemoved $log
    }
}

Describe 'Build-ReferenceReport leaves the caller''s environment alone' -Skip:(-not $script:RscriptAvailable) {
    BeforeAll {
        $script:Builder = Join-Path $ScriptsDir 'Build-ReferenceReport.ps1'
        $gen = Join-Path $TestDrive 'make-reference-dataset.R'
        @'
args <- commandArgs(trailingOnly = TRUE)
writeLines(jsonlite::serializeJSON(structure(list(n_departments = 5L),
             class = c("neoipcr_ref_ds", "neoipcr_rep_ds", "list"))), args[[1]])
'@ | Set-Content -LiteralPath $gen -Encoding utf8NoBOM
        $script:Dataset = Join-Path $TestDrive 'reference-dataset.json'
        & Rscript --vanilla $gen $Dataset
        if ($LASTEXITCODE -ne 0) { throw "The R fixture writer failed with exit code $LASTEXITCODE." }
    }

    It 'renders from the data file and restores every environment variable' {
        $log = Join-Path $TestDrive 'reference-success-quarto.txt'
        $out = Join-Path $TestDrive 'reference-out-success'
        $result = & $InvokeInRunspace $Builder @('-DataFile', $Dataset, '-OutputDir', $out, '-Confirm:$false') $RscriptStubsDir $log (Join-Path $TestDrive 'reference-success-rscript.txt') $Dataset
        $result.Exit | Should -Be 0 -Because (($result.Lines + $result.Errors) -join ' | ')
        & $AssertEnvironmentUnchanged $result
        & $AssertRenderSawLcAllRemoved $log
    }

    It 'restores every environment variable when the render fails' {
        $log = Join-Path $TestDrive 'reference-failure-quarto.txt'
        $out = Join-Path $TestDrive 'reference-out-failure'
        $result = & $InvokeInRunspace $Builder @('-DataFile', $Dataset, '-OutputDir', $out, '-Confirm:$false') $RscriptStubsDir $log (Join-Path $TestDrive 'reference-failure-rscript.txt') $Dataset 1
        $result.Exit | Should -Be 1 -Because ('the made-to-fail render must be what ended the build, with its own code 1; ' + (($result.Lines + $result.Errors) -join ' | '))
        & $AssertEnvironmentUnchanged $result
        & $AssertRenderSawLcAllRemoved $log
    }
}

Describe 'Invoke-WithNeoIPCAuth scopes the credential to the script block' {
    BeforeAll { Import-Module $script:ModulePath -Force }

    It 'hands the resolved token to a child while the caller''s own value stays out' {
        $env:CI = 'true'
        $env:LC_ALL = 'de_DE.UTF-8'
        $env:NEOIPC_DHIS2_TOKEN = 'caller-kept'
        try {
            $before = & $EnvSnapshot
            $auth = Resolve-NeoIPCAuth -Token $SyntheticToken
            $fromChild = Invoke-WithNeoIPCAuth -Auth $auth -ScriptBlock {
                & $PwshPath -NoProfile -NonInteractive -Command '$env:NEOIPC_DHIS2_TOKEN'
            }
            $after = & $EnvSnapshot
            $fromChild | Should -BeExactly $SyntheticToken -Because 'the child of the build must see the resolved credential'
            $env:NEOIPC_DHIS2_TOKEN | Should -BeExactly 'caller-kept' -Because 'the caller''s own value must stand after the call'
            & $AssertEnvironmentUnchanged @{ Before = $before; After = $after }
        } finally {
            [Environment]::SetEnvironmentVariable('CI', [NullString]::Value, 'Process')
            [Environment]::SetEnvironmentVariable('LC_ALL', [NullString]::Value, 'Process')
            [Environment]::SetEnvironmentVariable('NEOIPC_DHIS2_TOKEN', [NullString]::Value, 'Process')
        }
    }

    It 'restores the environment when the script block throws' {
        $env:CI = 'true'
        $env:NEOIPC_DHIS2_TOKEN = 'caller-kept'
        try {
            $before = & $EnvSnapshot
            $auth = Resolve-NeoIPCAuth -Token $SyntheticToken
            { Invoke-WithNeoIPCAuth -Auth $auth -ScriptBlock { throw 'the build fails' } } | Should -Throw 'the build fails'
            $after = & $EnvSnapshot
            & $AssertEnvironmentUnchanged @{ Before = $before; After = $after }
        } finally {
            [Environment]::SetEnvironmentVariable('CI', [NullString]::Value, 'Process')
            [Environment]::SetEnvironmentVariable('NEOIPC_DHIS2_TOKEN', [NullString]::Value, 'Process')
        }
    }

    It 'removes a variable the caller carried when -ExtraEnvVars clears it, and brings it back' {
        $env:CI = 'true'
        $env:NEOIPC_DHIS2_TOKEN = 'caller-kept'
        $env:NEOIPC_TEST_KEEP = 'caller'
        try {
            $before = & $EnvSnapshot
            $auth = Resolve-NeoIPCAuth -Token $SyntheticToken
            $seenByChild = Invoke-WithNeoIPCAuth -Auth $auth -ExtraEnvVars @{ NEOIPC_TEST_KEEP = $null } -ScriptBlock {
                & $PwshPath -NoProfile -NonInteractive -Command 'if (-not [Environment]::GetEnvironmentVariables().Contains(''NEOIPC_TEST_KEEP'')) { ''absent'' } elseif ([string]::IsNullOrEmpty([Environment]::GetEnvironmentVariable(''NEOIPC_TEST_KEEP'', ''Process''))) { ''empty'' } else { ''value'' }'
            }
            $after = & $EnvSnapshot
            $seenByChild | Should -BeExactly 'absent' -Because 'a variable cleared for the build must be gone from its children, not present and empty'
            $env:NEOIPC_TEST_KEEP | Should -BeExactly 'caller' -Because 'the caller''s own value must stand again after the call'
            & $AssertEnvironmentUnchanged @{ Before = $before; After = $after }
        } finally {
            [Environment]::SetEnvironmentVariable('CI', [NullString]::Value, 'Process')
            [Environment]::SetEnvironmentVariable('NEOIPC_DHIS2_TOKEN', [NullString]::Value, 'Process')
            [Environment]::SetEnvironmentVariable('NEOIPC_TEST_KEEP', [NullString]::Value, 'Process')
        }
    }
}
