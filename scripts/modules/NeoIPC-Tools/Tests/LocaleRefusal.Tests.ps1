#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Pester tests that each report builder refuses an output language its report does not have.

.DESCRIPTION
    Runs the real scripts/Build-*.ps1 in a child pwsh whose PATH leads with stub quarto and
    (where a route names a generation script by --file) a stub Rscript forwarding expression
    calls to the real one, as in BuilderEnvironmentScope.Tests.ps1. Each stub logs its command
    line and its own observation of LC_ALL. The routes are the credential-free ones (a DataFile,
    or -Combined, with a shape-valid synthetic token) under CI, so no DHIS2 instance is reached:
    with CI set, Resolve-NeoIPCAuth can neither send a check nor ask for credentials. Asked for
    a language the report has no source for, a build must end before its first credential,
    fetch, import, or render, with an error naming the languages the report has; a tag with a
    territory must go on to take the source of its language and hand its children the LC_ALL
    form of the tag. The language set is what the report directory's <Report>.<language>.qmd
    files make; zz stands for a language the report directory has no source for, which the
    assertion reads from the directory itself before it judges the refusal. What a
    builder takes as its language list is the other side of the same question: one
    messy -OutputLocales must fold into one canonical tag per report the build renders.
    The single-language builders besides trim the spaces off their tag and refuse an
    empty one with the same refusal a list of none gets, and a refused build of any
    of them must leave no output folder behind. A route that renders takes the
    report's own generated texts, which scripts/Invoke-Localization.ps1 -Update
    writes; where the localization has not run, the suite writes a stand-in at that
    generated path and removes exactly what it wrote when it is done.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/LocaleRefusal.Tests.ps1
#>

BeforeAll {
    $script:ScriptsDir = Join-Path $PSScriptRoot '..' '..' '..'
    $script:PwshPath = (Get-Command pwsh).Source
    # Shape-valid version-2 personal access token, per Test-DHIS2PersonalAccessToken; the checksum
    # is DHIS2's to verify and nothing is ever sent, so this synthetic value names no credential.
    $script:SyntheticToken = 'd2p_' + ('a' * 44) + 'ABC123'
    # Resolved before any run leads PATH with the stubs, so the stubs can forward to it.
    $script:RealRscript = (Get-Command -Name Rscript -ErrorAction SilentlyContinue).Source
    $script:NoLanguage = 'zz'

    # The builder runs through a caller script replaying the argument tokens as typed code,
    # the same replay as Invoke-BuilderChild in ReferenceReportBuilder.Tests.ps1: -File would
    # bind an array value one token at a time, and a script's exit stays inside the caller
    # script it runs in. An argument token that is itself an array is replayed as a
    # comma-separated quoted list, the way a caller types an array value; the outer layer the
    # embedding comma syntax adds is flattened here.
    $script:CallerPath = Join-Path $TestDrive 'Invoke-BuilderChild.ps1'
    $callerLines = @(
        'param($Builder, $ArgumentsFile)'
        '$PSStyle.OutputRendering = ''PlainText'''
        '$ErrorView = ''NormalView'''
        '$tokens = @((Get-Content -LiteralPath $ArgumentsFile -Raw | ConvertFrom-Json))'
        '$parts = foreach ($token in $tokens) { if ($token -is [Array]) { (@($token | ForEach-Object { ("''" + ("" + $_ -replace "''", "''''") + "''") })) -join "," } elseif ("$token" -match ''^-[A-Za-z][A-Za-z0-9-]*(:\$(true|false))?$'') { $token } elseif ("$token" -match ''^-'') { throw "cannot replay builder argument: $token" } elseif ($null -eq $token) { "''''" } else { ("''" + ($token -replace "''", "''''") + "''") } }'
        '$call = [scriptblock]::Create("& `$Builder $($parts -join '' ''); `$script:succeeded = `$?")'
        '& $call'
        'if ($LASTEXITCODE) { exit $LASTEXITCODE }'
        'if ($succeeded) { exit 0 } else { exit 1 }'
    )
    [System.IO.File]::WriteAllText($script:CallerPath, (($callerLines -join "`n") + "`n"), [System.Text.UTF8Encoding]::new($false))

    # Test-QuartoInstallation runs `quarto check install` and `quarto check knitr` before any
    # render and fails the build on a nonzero exit or output matching Error, ERROR, FAILED, or
    # NOT FOUND; the stub answers `check` with a plain ok line. A render logs its whole command
    # line and its own LC_ALL observation, read from the environment block so that present-but-
    # empty and removed stay distinguishable, in one tab-separated line.
    $script:StubsDir = Join-Path $TestDrive 'stubs'
    New-Item -ItemType Directory -Path $script:StubsDir | Out-Null
    @'
#!/usr/bin/env pwsh
#Requires -Version 7.6
$present = [Environment]::GetEnvironmentVariables().Contains('LC_ALL')
$value = [Environment]::GetEnvironmentVariable('LC_ALL', 'Process')
$obs = if (-not $present) { 'absent' } elseif ([string]::IsNullOrEmpty($value)) { 'empty' } else { $value }
if ($args.Length -gt 0 -and $args[0] -eq 'check') { Write-Output 'Quarto installation check ok.'; exit 0 }
Add-Content -LiteralPath ${env:NEOIPC_FAKE_QUARTO_LOG} -Value ("render`t" + ($args -join ' ') + "`tLC_ALL:" + $obs)
exit 0
'@ | Set-Content -LiteralPath (Join-Path $script:StubsDir 'quarto.ps1') -Encoding utf8NoBOM

    # The second directory also stubs Rscript, for routes that name a generation script by
    # --file: the stub copies a prepared dataset over what the call would write, as the harness
    # of ReferenceReportBuilder.Tests.ps1 does, and forwards expression calls (-e) to the real
    # Rscript, whose gates must really decode a dataset. The partner route asks for the real
    # Rscript besides the stubs: it decodes its data file with an expression call, and
    # swallowing that would fail the build for a reason unrelated to the locale.
    $script:RscriptStubsDir = Join-Path $TestDrive 'stubs-r'
    New-Item -ItemType Directory -Path $script:RscriptStubsDir | Out-Null
    Copy-Item -LiteralPath (Join-Path $script:StubsDir 'quarto.ps1') -Destination $script:RscriptStubsDir
    @'
#!/usr/bin/env pwsh
#Requires -Version 7.6
$present = [Environment]::GetEnvironmentVariables().Contains('LC_ALL')
$value = [Environment]::GetEnvironmentVariable('LC_ALL', 'Process')
$obs = if (-not $present) { 'absent' } elseif ([string]::IsNullOrEmpty($value)) { 'empty' } else { $value }
Add-Content -LiteralPath ${env:NEOIPC_FAKE_RSCRIPT_LOG} -Value ("call`t" + ($args -join ' ') + "`tLC_ALL:" + $obs)
if ($args -ccontains '-e') { & $env:NEOIPC_FAKE_RSCRIPT_REAL @args; exit $LASTEXITCODE }
$fileIndex = [Array]::IndexOf($args, '--file')
if ($fileIndex -ge 0 -and $fileIndex + 1 -lt $args.Count -and ${env:NEOIPC_FAKE_RSCRIPT_DATASET}) {
    Copy-Item -LiteralPath ${env:NEOIPC_FAKE_RSCRIPT_DATASET} -Destination $args[$fileIndex + 1] -Force
}
exit 0
'@ | Set-Content -LiteralPath (Join-Path $script:RscriptStubsDir 'Rscript.ps1') -Encoding utf8NoBOM

    # One builder run in a child pwsh whose PATH leads with $StubsDir; returns the child's
    # exit code and output. CI keeps every credential path silent, as in
    # BuilderEnvironmentScope.Tests.ps1. The caller's PATH is restored in finally, as
    # in-process environment assignments persist.
    $script:InvokeBuilder = {
        param($BuilderPath, $Arguments, $StubsDir, $QuartoLog, $RscriptLog, $DatasetForRscript)
        $names = 'PATH', 'CI', 'NEOIPC_FAKE_QUARTO_LOG', 'NEOIPC_FAKE_RSCRIPT_LOG',
            'NEOIPC_FAKE_RSCRIPT_REAL', 'NEOIPC_FAKE_RSCRIPT_DATASET'
        $saved = [ordered]@{}
        foreach ($name in $names) { $saved[$name] = [Environment]::GetEnvironmentVariable($name, 'Process') }
        try {
            $env:PATH = "$StubsDir$([System.IO.Path]::PathSeparator)$env:PATH"
            $env:CI = 'true'
            ${env:NEOIPC_FAKE_QUARTO_LOG} = $QuartoLog
            ${env:NEOIPC_FAKE_RSCRIPT_LOG} = $RscriptLog
            ${env:NEOIPC_FAKE_RSCRIPT_REAL} = $RealRscript
            if ($DatasetForRscript) { ${env:NEOIPC_FAKE_RSCRIPT_DATASET} = $DatasetForRscript }
            else { [Environment]::SetEnvironmentVariable('NEOIPC_FAKE_RSCRIPT_DATASET', [NullString]::Value, 'Process') }
            $argumentsFile = Join-Path $TestDrive ('builder-arguments-' + [guid]::NewGuid().ToString('N') + '.json')
            [System.IO.File]::WriteAllText($argumentsFile, (ConvertTo-Json -InputObject @($Arguments) -Compress -Depth 100))
            $stdout = & $PwshPath -NoProfile -NonInteractive -File $CallerPath -Builder $BuilderPath -ArgumentsFile $argumentsFile 2>&1
            [pscustomobject]@{
                Exit  = $LASTEXITCODE
                Lines = @($stdout | ForEach-Object { "$_" })
            }
        }
        finally {
            foreach ($name in $names) {
                if ($null -eq $saved[$name]) { [Environment]::SetEnvironmentVariable($name, [NullString]::Value, 'Process') }
                else { [Environment]::SetEnvironmentVariable($name, $saved[$name], 'Process') }
            }
        }
    }

    # The refusal text every builder's error must carry: what the language was and that the
    # languages named are the ones the report has. The list itself is the report directory's
    # own files to decide; these assertions do not fix it.
    $script:AssertRefusal = {
        param($Result, $BaseName)
        $Result.Exit | Should -Not -Be 0 -Because (($Result.Lines + @('---')) -join ' | ')
        $text = (@($Result.Lines) -join ' ')
        $text | Should -Match 'has no source for language' -Because 'the build must say that the asked-for language is what it refuses'
        $text | Should -Match 'Languages the report has' -Because 'the refusal must name the languages the report has'
        # The list belongs to the report directory as it stands, so the test keeps holding
        # while the reports gain translations; the English master counts as English only
        # while it stands, as the code that reads the directory does.
        $reportDir = Join-Path $ScriptsDir '..' 'reports' $BaseName
        $languages = @(Get-ChildItem -LiteralPath $reportDir -File -Filter "$BaseName.*.qmd" |
            ForEach-Object { ($_.BaseName -split '\.', 3)[1] })
        if (Test-Path -LiteralPath (Join-Path $reportDir "$BaseName.qmd")) { $languages += 'en' }
        $languages = @($languages | Sort-Object -Unique)
        $script:NoLanguage | Should -Not -BeIn $languages -Because 'the refused language must be one the report has no source for'
        $joined = "'$($languages -join "', '")'"
        $text | Should -Match ([regex]::Escape($joined)) -Because "the refusal must name exactly the languages of ${BaseName}: $joined"
    }

    # The render lines of a successful build, as the stub wrote them; what the tests
    # assert below must hold of every render, not only of the first.
    $script:RenderLines = {
        param($QuartoLog)
        Test-Path -LiteralPath $QuartoLog | Should -BeTrue -Because 'the build must really have reached a render'
        @(Get-Content -LiteralPath $QuartoLog | Where-Object { $_ -like 'render	*' })
    }

    # The builder requires the report's own generated texts in every non-English
    # language it renders, which scripts/Invoke-Localization.ps1 -Update writes into
    # content.<language>/_sR.yaml beside the source. This suite runs the builders for
    # the languages the reports have, and the test job has no localization run; where
    # the texts of a language do not stand, a stand-in goes at that generated path,
    # and the AfterAll below removes exactly what this block wrote. Where the real
    # files stand, this writes nothing and they stay untouched through the run.
    $script:StandInTexts = @()
    $script:StandInTextDirs = @()
    foreach ($baseName in @('Partner-Report', 'Reference-Report', 'Validation-Report',
        'Partner-Certificate', 'Patient-Data-Report')) {
        $reportDir = Join-Path $ScriptsDir '..' 'reports' $baseName
        $languages = Get-ChildItem -LiteralPath $reportDir -File -Filter "$baseName.*.qmd" |
            ForEach-Object { ($_.BaseName -split '\.', 3)[1] }
        foreach ($language in $languages) {
            $textsDir = Join-Path $reportDir "content.$language"
            $textsFile = Join-Path $textsDir '_sR.yaml'
            if (Test-Path -LiteralPath $textsFile) { continue }
            if (-not (Test-Path -LiteralPath $textsDir)) {
                New-Item -ItemType Directory -Path $textsDir | Out-Null
                $script:StandInTextDirs += $textsDir
            }
            Set-Content -LiteralPath $textsFile -Value '# Test stand-in for the report texts of this language, written by this suite in place of a run of scripts/Invoke-Localization.ps1.' -Encoding utf8NoBOM
            $script:StandInTexts += $textsFile
        }
    }
}

AfterAll {
    foreach ($textsFile in $script:StandInTexts) {
        Remove-Item -LiteralPath $textsFile -Force -ErrorAction SilentlyContinue
    }
    foreach ($textsDir in $script:StandInTextDirs) {
        if ((Test-Path -LiteralPath $textsDir -PathType Container) -and (@(Get-ChildItem -LiteralPath $textsDir -Force).Count -eq 0)) {
            Remove-Item -LiteralPath $textsDir -Force -Recurse -ErrorAction SilentlyContinue
        }
    }
}

# Decided during discovery, so that it can gate -Skip: the Partner and Reference DataFile
# routes decode their datasets in R.
$script:RscriptAvailable = [bool](Get-Command -Name Rscript -ErrorAction SilentlyContinue)

Describe 'Every builder refuses a language its report does not have, before anything else' {
    It 'Build-ValidationReport ends before any credential, fetch, import, or render' {
        $log = Join-Path $TestDrive 'validation-refuse-quarto.txt'
        $out = Join-Path $TestDrive 'validation-refuse-out'
        $result = & $InvokeBuilder (Join-Path $ScriptsDir 'Build-ValidationReport.ps1') @(
            '-Combined', '-OutputLocale', $NoLanguage, '-Token', $SyntheticToken, '-OutputDir', $out, '-Confirm:$false'
        ) $StubsDir $log $null $null
        & $AssertRefusal $result 'Validation-Report'
        Test-Path -LiteralPath $log | Should -BeFalse -Because 'the build must end before its first render'
        Test-Path -LiteralPath $out | Should -BeFalse -Because 'a refused build leaves no output folder behind'
    }

    It 'Build-PatientDataReport ends before any credential, fetch, import, or render' {
        $log = Join-Path $TestDrive 'patient-refuse-quarto.txt'
        $out = Join-Path $TestDrive 'patient-refuse-out'
        $result = & $InvokeBuilder (Join-Path $ScriptsDir 'Build-PatientDataReport.ps1') @(
            '-PatientId', 'PATIENT-1', '-DepartmentCode', 'DEPT_A1', '-OutputLocale', $NoLanguage,
            '-Token', $SyntheticToken, '-OutputDir', $out, '-Confirm:$false'
        ) $StubsDir $log $null $null
        & $AssertRefusal $result 'Patient-Data-Report'
        Test-Path -LiteralPath $log | Should -BeFalse -Because 'the build must end before its first render'
        Test-Path -LiteralPath $out | Should -BeFalse -Because 'a refused build leaves no output folder behind'
    }

    It 'Build-PartnerCertificate ends before any credential, fetch, import, or render' {
        $log = Join-Path $TestDrive 'certificate-refuse-quarto.txt'
        $out = Join-Path $TestDrive 'certificate-refuse-out'
        $signatureImage = Join-Path $TestDrive 'signature.png'
        [System.IO.File]::WriteAllBytes($signatureImage, [byte[]](137, 80, 78, 71))
        $result = & $InvokeBuilder (Join-Path $ScriptsDir 'Build-PartnerCertificate.ps1') @(
            '-Signatory', 'A Signatory', '-SignatureImagePath', $signatureImage,
            '-StartYear', '2025', '-EndYear', '2026', '-NumberOfPatients', '1',
            '-HospitalName', 'Synthetic Hospital', '-OutputLocale', $NoLanguage,
            '-Token', $SyntheticToken, '-OutputDir', $out, '-Confirm:$false'
        ) $StubsDir $log $null $null
        & $AssertRefusal $result 'Partner-Certificate'
        Test-Path -LiteralPath $log | Should -BeFalse -Because 'the build must end before its first render'
        Test-Path -LiteralPath $out | Should -BeFalse -Because 'a refused build leaves no output folder behind'
    }

    It 'Build-PartnerReport ends before its data file is read and before any render' {
        $log = Join-Path $TestDrive 'partner-refuse-quarto.txt'
        $out = Join-Path $TestDrive 'partner-refuse-out'
        $dataFile = Join-Path $TestDrive 'partner-refuse-data.json'
        Set-Content -LiteralPath $dataFile -Value '{}' -Encoding utf8NoBOM
        $result = & $InvokeBuilder (Join-Path $ScriptsDir 'Build-PartnerReport.ps1') @(
            '-DataFile', $dataFile, '-OutputLocales', $NoLanguage, '-OutputDir', $out, '-Confirm:$false'
        ) $StubsDir $log $null $null
        & $AssertRefusal $result 'Partner-Report'
        Test-Path -LiteralPath $log | Should -BeFalse -Because 'the build must end before its first render'
        Test-Path -LiteralPath $out | Should -BeFalse -Because 'a refused build leaves no output folder behind'
    }

    It 'Build-ReferenceReport ends before its data file is read and before any render' {
        $log = Join-Path $TestDrive 'reference-refuse-quarto.txt'
        $out = Join-Path $TestDrive 'reference-refuse-out'
        $dataFile = Join-Path $TestDrive 'reference-refuse-data.json'
        Set-Content -LiteralPath $dataFile -Value '{}' -Encoding utf8NoBOM
        $result = & $InvokeBuilder (Join-Path $ScriptsDir 'Build-ReferenceReport.ps1') @(
            '-DataFile', $dataFile, '-OutputLocales', $NoLanguage, '-OutputDir', $out, '-Confirm:$false'
        ) $StubsDir $log $null $null
        & $AssertRefusal $result 'Reference-Report'
        Test-Path -LiteralPath $log | Should -BeFalse -Because 'the build must end before its first render'
        Test-Path -LiteralPath $out | Should -BeFalse -Because 'a refused build leaves no output folder behind'
    }
}

Describe 'A locale tag with a territory goes on to take the source of its language' {
    It 'Build-ValidationReport renders the German source with the tag''s LC_ALL' {
        $log = Join-Path $TestDrive 'validation-deat-quarto.txt'
        $out = Join-Path $TestDrive 'validation-deat-out'
        $result = & $InvokeBuilder (Join-Path $ScriptsDir 'Build-ValidationReport.ps1') @(
            '-Combined', '-OutputLocale', 'de-AT', '-Token', $SyntheticToken, '-OutputDir', $out, '-Confirm:$false'
        ) $StubsDir $log $null $null
        $result.Exit | Should -Be 0 -Because (($result.Lines + @('---')) -join ' | ')
        $lines = & $RenderLines $log
        $lines.Count | Should -BeGreaterThan 0 -Because 'the build must really have reached a render'
        foreach ($line in $lines) {
            $line | Should -Match 'Validation-Report\.de\.qmd' -Because 'every render must take the German source'
            $line | Should -Match '--profile de ' -Because 'the profile is the language, not the whole tag'
            $line | Should -Match 'LC_ALL:de_AT\.UTF-8' -Because 'every child must see the POSIX form of the asked-for tag'
        }
    }

    It 'Build-PatientDataReport renders the German source with the tag''s LC_ALL' {
        $log = Join-Path $TestDrive 'patient-deat-quarto.txt'
        $out = Join-Path $TestDrive 'patient-deat-out'
        $result = & $InvokeBuilder (Join-Path $ScriptsDir 'Build-PatientDataReport.ps1') @(
            '-PatientId', 'PATIENT-1', '-DepartmentCode', 'DEPT_A1', '-OutputLocale', 'de-AT',
            '-Token', $SyntheticToken, '-OutputDir', $out, '-Confirm:$false'
        ) $RscriptStubsDir $log (Join-Path $TestDrive 'patient-deat-rscript.txt') $null
        $result.Exit | Should -Be 0 -Because (($result.Lines + @('---')) -join ' | ')
        $lines = & $RenderLines $log
        $lines.Count | Should -BeGreaterThan 0 -Because 'the build must really have reached a render'
        foreach ($line in $lines) {
            $line | Should -Match 'Patient-Data-Report\.de\.qmd' -Because 'every render must take the German source'
            $line | Should -Match '--profile de ' -Because 'the profile is the language, not the whole tag'
            $line | Should -Match 'LC_ALL:de_AT\.UTF-8' -Because 'every child must see the POSIX form of the asked-for tag'
        }
    }

    It 'Build-PartnerCertificate renders the German source with the tag''s LC_ALL' {
        $log = Join-Path $TestDrive 'certificate-deat-quarto.txt'
        $out = Join-Path $TestDrive 'certificate-deat-out'
        $signatureImage = Join-Path $TestDrive 'signature.png'
        [System.IO.File]::WriteAllBytes($signatureImage, [byte[]](137, 80, 78, 71))
        $result = & $InvokeBuilder (Join-Path $ScriptsDir 'Build-PartnerCertificate.ps1') @(
            '-Signatory', 'A Signatory', '-SignatureImagePath', $signatureImage,
            '-StartYear', '2025', '-EndYear', '2026', '-NumberOfPatients', '1',
            '-HospitalName', 'Synthetic Hospital', '-OutputLocale', 'de-AT',
            '-Token', $SyntheticToken, '-OutputDir', $out, '-Confirm:$false'
        ) $RscriptStubsDir $log (Join-Path $TestDrive 'certificate-deat-rscript.txt') $null
        $result.Exit | Should -Be 0 -Because (($result.Lines + @('---')) -join ' | ')
        $lines = & $RenderLines $log
        $lines.Count | Should -BeGreaterThan 0 -Because 'the build must really have reached a render'
        foreach ($line in $lines) {
            $line | Should -Match 'Partner-Certificate\.de\.qmd' -Because 'every render must take the German source'
            $line | Should -Match 'LC_ALL:de_AT\.UTF-8' -Because 'every child must see the POSIX form of the asked-for tag'
        }
    }
}

Describe 'A territory tag drives the data-file routes too' -Skip:(-not $script:RscriptAvailable) {
    BeforeAll {
        # The datasets are what the real writers produce, made by the same R that reads them,
        # as in BuilderEnvironmentScope.Tests.ps1: the serialized shape belongs to the
        # installed jsonlite.
        $genPartner = Join-Path $TestDrive 'make-partner-dataset.R'
        @'
args <- commandArgs(trailingOnly = TRUE)
writeLines(jsonlite::serializeJSON(structure(
    list(metadata = list(own = list(dataset_options = list(department_filter = c('NEO_TEST_A'))))),
    class = 'neoipcr_bnch_ds')), args[[1]])
'@ | Set-Content -LiteralPath $genPartner -Encoding utf8NoBOM
        $script:PartnerDataset = Join-Path $TestDrive 'partner-dataset.json'
        & Rscript --vanilla $genPartner $script:PartnerDataset
        if ($LASTEXITCODE -ne 0) { throw "The R fixture writer failed with exit code $LASTEXITCODE." }

        $genReference = Join-Path $TestDrive 'make-reference-dataset.R'
        @'
args <- commandArgs(trailingOnly = TRUE)
writeLines(jsonlite::serializeJSON(structure(list(n_departments = 5L),
             class = c("neoipcr_ref_ds", "neoipcr_rep_ds", "list"))), args[[1]])
'@ | Set-Content -LiteralPath $genReference -Encoding utf8NoBOM
        $script:ReferenceDataset = Join-Path $TestDrive 'reference-dataset.json'
        & Rscript --vanilla $genReference $script:ReferenceDataset
        if ($LASTEXITCODE -ne 0) { throw "The R fixture writer failed with exit code $LASTEXITCODE." }
    }

    It 'Build-PartnerReport renders with the German profile and the tag''s LC_ALL' {
        $log = Join-Path $TestDrive 'partner-deat-quarto.txt'
        $out = Join-Path $TestDrive 'partner-deat-out'
        $result = & $InvokeBuilder (Join-Path $ScriptsDir 'Build-PartnerReport.ps1') @(
            '-DataFile', $PartnerDataset, '-OutputLocales', 'de-AT', '-OutputDir', $out, '-Confirm:$false'
        ) $StubsDir $log $null $null
        $result.Exit | Should -Be 0 -Because (($result.Lines + @('---')) -join ' | ')
        $lines = & $RenderLines $log
        $lines.Count | Should -BeGreaterThan 0 -Because 'the build must really have reached a render'
        foreach ($line in $lines) {
            $line | Should -Match '--profile de ' -Because 'the language of the tag is what every render and the source choice follow'
            $line | Should -Match 'LC_ALL:de_AT\.UTF-8' -Because 'every child must see the POSIX form of the asked-for tag'
        }
    }

    It 'Build-ReferenceReport renders the German source with the tag''s LC_ALL' {
        $log = Join-Path $TestDrive 'reference-deat-quarto.txt'
        $out = Join-Path $TestDrive 'reference-deat-out'
        $result = & $InvokeBuilder (Join-Path $ScriptsDir 'Build-ReferenceReport.ps1') @(
            '-DataFile', $ReferenceDataset, '-OutputLocales', 'de-AT', '-OutputDir', $out, '-Confirm:$false'
        ) $RscriptStubsDir $log (Join-Path $TestDrive 'reference-deat-rscript.txt') $ReferenceDataset
        $result.Exit | Should -Be 0 -Because (($result.Lines + @('---')) -join ' | ')
        $lines = & $RenderLines $log
        $lines.Count | Should -BeGreaterThan 0 -Because 'the build must really have reached a render'
        foreach ($line in $lines) {
            $line | Should -Match 'Reference-Report\.de\.qmd' -Because 'every render must take the German source'
            $line | Should -Match '--profile de ' -Because 'the profile is the language, not the whole tag'
            $line | Should -Match 'LC_ALL:de_AT\.UTF-8' -Because 'every child must see the POSIX form of the asked-for tag'
        }
    }
}

Describe 'Both data-file builders refuse an -OutputLocales that names no language' -Skip:(-not $script:RscriptAvailable) {
    BeforeAll {
        $genPartner = Join-Path $TestDrive 'make-nolanguage-partner-dataset.R'
        @'
args <- commandArgs(trailingOnly = TRUE)
writeLines(jsonlite::serializeJSON(structure(
    list(metadata = list(own = list(dataset_options = list(department_filter = c('NEO_TEST_A'))))),
    class = 'neoipcr_bnch_ds')), args[[1]])
'@ | Set-Content -LiteralPath $genPartner -Encoding utf8NoBOM
        $script:NoLanguagePartnerDataset = Join-Path $TestDrive 'nolanguage-partner-dataset.json'
        & Rscript --vanilla $genPartner $script:NoLanguagePartnerDataset
        if ($LASTEXITCODE -ne 0) { throw "The R fixture writer failed with exit code $LASTEXITCODE." }

        $genReference = Join-Path $TestDrive 'make-nolanguage-reference-dataset.R'
        @'
args <- commandArgs(trailingOnly = TRUE)
writeLines(jsonlite::serializeJSON(structure(list(n_departments = 5L),
             class = c("neoipcr_ref_ds", "neoipcr_rep_ds", "list"))), args[[1]])
'@ | Set-Content -LiteralPath $genReference -Encoding utf8NoBOM
        $script:NoLanguageReferenceDataset = Join-Path $TestDrive 'nolanguage-reference-dataset.json'
        & Rscript --vanilla $genReference $script:NoLanguageReferenceDataset
        if ($LASTEXITCODE -ne 0) { throw "The R fixture writer failed with exit code $LASTEXITCODE." }
    }

    It 'Build-PartnerReport refuses the list' {
        # ',' splits to nothing but empty entries: the build must end in the refusal,
        # write no build report of a success even when asked for one, and start no render.
        $log = Join-Path $TestDrive 'partner-nolanguage-quarto.txt'
        $out = Join-Path $TestDrive 'partner-nolanguage-out'
        $result = & $InvokeBuilder (Join-Path $ScriptsDir 'Build-PartnerReport.ps1') @(
            '-DataFile', $NoLanguagePartnerDataset, '-OutputLocales', ',',
            '-JsonReport', '-OutputDir', $out, '-Confirm:$false'
        ) $StubsDir $log $null $null
        $result.Exit | Should -Not -Be 0 -Because 'a list naming no language is the caller''s error'
        (($result.Lines | Out-String) -join "`n") |
            Should -Match 'names no language' -Because 'the refusal says what was given and what is wanted'
        @($out | Where-Object { Test-Path -LiteralPath $_ } |
            Get-ChildItem -File -Filter '*-Build.json').Count |
            Should -Be 0 -Because 'a refused build writes no build report of a success'
        (Test-Path -LiteralPath $log) | Should -BeFalse -Because 'nothing may be rendered'
    }

    It 'Build-ReferenceReport refuses the list' {
        $log = Join-Path $TestDrive 'reference-nolanguage-quarto.txt'
        $out = Join-Path $TestDrive 'reference-nolanguage-out'
        $result = & $InvokeBuilder (Join-Path $ScriptsDir 'Build-ReferenceReport.ps1') @(
            '-DataFile', $NoLanguageReferenceDataset, '-OutputLocales', ' , ',
            '-JsonReport', '-OutputDir', $out, '-Confirm:$false'
        ) $RscriptStubsDir $log (Join-Path $TestDrive 'reference-nolanguage-rscript.txt') $NoLanguageReferenceDataset
        $result.Exit | Should -Not -Be 0 -Because 'a list naming no language is the caller''s error'
        (($result.Lines | Out-String) -join "`n") |
            Should -Match 'names no language' -Because 'the refusal says what was given and what is wanted'
        @($out | Where-Object { Test-Path -LiteralPath $_ } |
            Get-ChildItem -File -Filter '*-Build.json').Count |
            Should -Be 0 -Because 'a refused build writes no build report of a success'
        (Test-Path -LiteralPath $log) | Should -BeFalse -Because 'nothing may be rendered'
    }
}

Describe 'The single-language builders trim their tag and refuse an empty one' {
    It 'Build-ValidationReport refuses an empty -OutputLocale with the refusal a list of none gets' {
        # A binder error about a Locale parameter nobody typed names no language
        # to the caller; the shared refusal does.
        $log = Join-Path $TestDrive 'validation-empty-quarto.txt'
        $out = Join-Path $TestDrive 'validation-empty-out'
        $result = & $InvokeBuilder (Join-Path $ScriptsDir 'Build-ValidationReport.ps1') @(
            '-Combined', '-OutputLocale', '', '-Token', $SyntheticToken, '-OutputDir', $out, '-Confirm:$false'
        ) $StubsDir $log $null $null
        $result.Exit | Should -Not -Be 0 -Because (($result.Lines + @('---')) -join ' | ')
        (@($result.Lines) -join ' ') |
            Should -Match 'names no language' -Because 'the empty value meets the refusal of a list in which no language is left'
        Test-Path -LiteralPath $log | Should -BeFalse -Because 'nothing may be rendered'
        Test-Path -LiteralPath $out | Should -BeFalse -Because 'a refused build leaves no output folder behind'
    }

    It 'Build-ValidationReport trims the spaces off the tag and takes the source of its language' {
        $log = Join-Path $TestDrive 'validation-de-trim-quarto.txt'
        $out = Join-Path $TestDrive 'validation-de-trim-out'
        $result = & $InvokeBuilder (Join-Path $ScriptsDir 'Build-ValidationReport.ps1') @(
            '-Combined', '-OutputLocale', 'de ', '-Token', $SyntheticToken, '-OutputDir', $out, '-Confirm:$false'
        ) $StubsDir $log $null $null
        $result.Exit | Should -Be 0 -Because (($result.Lines + @('---')) -join ' | ')
        $lines = & $RenderLines $log
        $lines.Count | Should -BeGreaterThan 0 -Because 'the build must really have reached a render'
        foreach ($line in $lines) {
            $line | Should -Match 'Validation-Report\.de\.qmd' -Because 'the trimmed tag goes on to the source of its language'
        }
    }

    It 'Build-PatientDataReport refuses an empty -OutputLocale with the refusal a list of none gets' {
        $log = Join-Path $TestDrive 'patient-empty-quarto.txt'
        $out = Join-Path $TestDrive 'patient-empty-out'
        $result = & $InvokeBuilder (Join-Path $ScriptsDir 'Build-PatientDataReport.ps1') @(
            '-PatientId', 'PATIENT-1', '-DepartmentCode', 'DEPT_A1', '-OutputLocale', '',
            '-Token', $SyntheticToken, '-OutputDir', $out, '-Confirm:$false'
        ) $StubsDir $log $null $null
        $result.Exit | Should -Not -Be 0 -Because (($result.Lines + @('---')) -join ' | ')
        (@($result.Lines) -join ' ') |
            Should -Match 'names no language' -Because 'the empty value meets the refusal of a list in which no language is left'
        Test-Path -LiteralPath $log | Should -BeFalse -Because 'nothing may be rendered'
        Test-Path -LiteralPath $out | Should -BeFalse -Because 'a refused build leaves no output folder behind'
    }

    It 'Build-PatientDataReport trims the spaces off the tag and takes the source of its language' {
        $log = Join-Path $TestDrive 'patient-de-trim-quarto.txt'
        $out = Join-Path $TestDrive 'patient-de-trim-out'
        $result = & $InvokeBuilder (Join-Path $ScriptsDir 'Build-PatientDataReport.ps1') @(
            '-PatientId', 'PATIENT-1', '-DepartmentCode', 'DEPT_A1', '-OutputLocale', 'de ',
            '-Token', $SyntheticToken, '-OutputDir', $out, '-Confirm:$false'
        ) $RscriptStubsDir $log (Join-Path $TestDrive 'patient-de-trim-rscript.txt') $null
        $result.Exit | Should -Be 0 -Because (($result.Lines + @('---')) -join ' | ')
        $lines = & $RenderLines $log
        $lines.Count | Should -BeGreaterThan 0 -Because 'the build must really have reached a render'
        foreach ($line in $lines) {
            $line | Should -Match 'Patient-Data-Report\.de\.qmd' -Because 'the trimmed tag goes on to the source of its language'
        }
    }

    It 'Build-PartnerCertificate refuses an empty -OutputLocale with the refusal a list of none gets' {
        $log = Join-Path $TestDrive 'certificate-empty-quarto.txt'
        $out = Join-Path $TestDrive 'certificate-empty-out'
        $signatureImage = Join-Path $TestDrive 'signature-empty.png'
        [System.IO.File]::WriteAllBytes($signatureImage, [byte[]](137, 80, 78, 71))
        $result = & $InvokeBuilder (Join-Path $ScriptsDir 'Build-PartnerCertificate.ps1') @(
            '-Signatory', 'A Signatory', '-SignatureImagePath', $signatureImage,
            '-StartYear', '2025', '-EndYear', '2026', '-NumberOfPatients', '1',
            '-HospitalName', 'Synthetic Hospital', '-OutputLocale', '',
            '-Token', $SyntheticToken, '-OutputDir', $out, '-Confirm:$false'
        ) $StubsDir $log $null $null
        $result.Exit | Should -Not -Be 0 -Because (($result.Lines + @('---')) -join ' | ')
        (@($result.Lines) -join ' ') |
            Should -Match 'names no language' -Because 'the empty value meets the refusal of a list in which no language is left'
        Test-Path -LiteralPath $log | Should -BeFalse -Because 'nothing may be rendered'
        Test-Path -LiteralPath $out | Should -BeFalse -Because 'a refused build leaves no output folder behind'
    }

    It 'Build-PartnerCertificate trims the spaces off the tag and takes the source of its language' {
        $log = Join-Path $TestDrive 'certificate-de-trim-quarto.txt'
        $out = Join-Path $TestDrive 'certificate-de-trim-out'
        $signatureImage = Join-Path $TestDrive 'signature-trim.png'
        [System.IO.File]::WriteAllBytes($signatureImage, [byte[]](137, 80, 78, 71))
        $result = & $InvokeBuilder (Join-Path $ScriptsDir 'Build-PartnerCertificate.ps1') @(
            '-Signatory', 'A Signatory', '-SignatureImagePath', $signatureImage,
            '-StartYear', '2025', '-EndYear', '2026', '-NumberOfPatients', '1',
            '-HospitalName', 'Synthetic Hospital', '-OutputLocale', 'de ',
            '-Token', $SyntheticToken, '-OutputDir', $out, '-Confirm:$false'
        ) $RscriptStubsDir $log (Join-Path $TestDrive 'certificate-de-trim-rscript.txt') $null
        $result.Exit | Should -Be 0 -Because (($result.Lines + @('---')) -join ' | ')
        $lines = & $RenderLines $log
        $lines.Count | Should -BeGreaterThan 0 -Because 'the build must really have reached a render'
        foreach ($line in $lines) {
            $line | Should -Match 'Partner-Certificate\.de\.qmd' -Because 'the trimmed tag goes on to the source of its language'
        }
    }
}

Describe 'Build-PartnerReport folds the locales it is asked for into one list' -Skip:(-not $script:RscriptAvailable) {
    BeforeAll {
        $genPartner = Join-Path $TestDrive 'make-fold-dataset.R'
        @'
args <- commandArgs(trailingOnly = TRUE)
writeLines(jsonlite::serializeJSON(structure(
    list(metadata = list(own = list(dataset_options = list(department_filter = c('NEO_TEST_A'))))),
    class = 'neoipcr_bnch_ds')), args[[1]])
'@ | Set-Content -LiteralPath $genPartner -Encoding utf8NoBOM
        $script:FoldDataset = Join-Path $TestDrive 'fold-dataset.json'
        & Rscript --vanilla $genPartner $script:FoldDataset
        if ($LASTEXITCODE -ne 0) { throw "The R fixture writer failed with exit code $LASTEXITCODE." }
    }

    It 'renders one report per distinct tag of a messy -OutputLocales' {
        # 'DE_AT' and 'de_at' name the same tag, and 'en,de' carries two tags in one
        # string. The build must take each distinct tag once, in one spelling, and write
        # one report and one build-report entry for it — not a report per spelling.
        $log = Join-Path $TestDrive 'partner-fold-quarto.txt'
        $out = Join-Path $TestDrive 'partner-fold-out'
        $foldArguments = @('-DataFile', $FoldDataset, '-OutputLocales')
        # The three tags ride one array token, so the caller replays them as the single
        # comma-joined list a caller types, -OutputLocales 'DE_AT','de_at','en,de'.
        $foldArguments += , @('DE_AT', 'de_at', 'en,de')
        $foldArguments += @('-JsonReport', '-OutputDir', $out, '-Confirm:$false')
        $result = & $InvokeBuilder (Join-Path $ScriptsDir 'Build-PartnerReport.ps1') $foldArguments $StubsDir $log $null $null
        $result.Exit | Should -Be 0 -Because (($result.Lines + @('---')) -join ' | ')
        $reportFile = Get-ChildItem -LiteralPath $out -File -Filter '*-Build.json' | Select-Object -First 1
        $reportFile | Should -Not -BeNullOrEmpty -Because 'the -JsonReport build leaves its report beside the outputs'
        $report = (Get-Content -LiteralPath $reportFile.FullName -Raw) | ConvertFrom-Json
        $sites = @($report.siteCodes).Count
        $sites | Should -BeGreaterThan 0 -Because 'the fixture dataset names the department the build renders'
        @($report.outputLocales) | Should -BeExactly @('de_at', 'en', 'de') -Because 'the build records each asked-for tag once, in its canonical spelling'
        $names = @($report.outputFilePaths | ForEach-Object { [System.IO.Path]::GetFileName($_) })
        $names.Count | Should -Be (3 * $sites) -Because 'one file per distinct tag and department, from the three tags folded to one list'
        foreach ($tag in 'de_at', 'en', 'de') {
            @($names | Where-Object { $_ -like "*.${tag}.pdf" }).Count | Should -Be $sites -Because "one report for tag '$tag' per department"
        }
        @($names | Where-Object { $_ -cmatch 'DE_AT' }).Count | Should -Be 0 -Because 'the spelling that reaches the file name is the canonical one'
    }
}
