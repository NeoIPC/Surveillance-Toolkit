#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Pester tests for the Reference Report builder's edition surface: the preset parameter, the
    department floor, and the always-generated dataset of an online build.

.DESCRIPTION
    Runs the real scripts/Build-ReferenceReport.ps1 in a child pwsh whose PATH leads with stub
    quarto and Rscript scripts that record their arguments and answer success, so every assertion
    reads what the builder handed its children and what it decided between the steps. No DHIS2
    instance is reached: the online builds carry a syntactically valid synthetic token the stubs
    never send anywhere.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/ReferenceReportBuilder.Tests.ps1
#>

BeforeAll {
    $script:ScriptsDir = Join-Path $PSScriptRoot '..' '..' '..'
    $script:BuilderPath = (Resolve-Path (Join-Path $ScriptsDir 'Build-ReferenceReport.ps1')).Path
    $script:PwshPath = (Get-Command pwsh).Source
    # Shape-valid version-2 personal access token, per Test-DHIS2PersonalAccessToken; the checksum
    # is DHIS2's to verify and nothing is ever sent, so this synthetic value names no credential.
    $script:SyntheticToken = 'd2p_' + ('a' * 44) + 'ABC123'
    # The floor gate decodes the dataset in R, so the stub Rscript must forward those calls
    # to the real one; the path is resolved here, before any run leads PATH with the stubs.
    $script:RealRscript = (Get-Command -Name Rscript -ErrorAction SilentlyContinue).Source

    # A child pwsh whose PATH leads with the stubs, run with -File; returns the child's exit code,
    # stdout, and stderr. The fake-* environment variables tell the stubs where to log and what to
    # answer with. The caller's PATH is restored in finally, as in-process environment assignments
    # persist.
    # $EditionMap is the stand-in's slug-to-dataset map of an -EditionSet run;
    # every render-decisions call leaves it $null, which clears the variable.
    # $BuilderPathOverride runs a copy of the builder from another tree, so a
    # test can point it at a scratch presets.json; it defaults to the real one.
    $script:InvokeBuilder = {
        param($StubsDir, $QuartoLog, $RscriptLog, $DatasetForRscript, $Arguments, $EditionMap, $BuilderPathOverride)
        $builderToRun = if ($BuilderPathOverride) { $BuilderPathOverride } else { $BuilderPath }
        $savedPath = $env:PATH
        $savedQuartoLog = ${env:NEOIPC_FAKE_QUARTO_LOG}
        $savedRscriptLog = ${env:NEOIPC_FAKE_RSCRIPT_LOG}
        $savedDataset = ${env:NEOIPC_FAKE_RSCRIPT_DATASET}
        $savedRealRscript = ${env:NEOIPC_FAKE_RSCRIPT_REAL}
        $savedMap = ${env:NEOIPC_FAKE_RSCRIPT_EDITION_MAP}
        try {
            $env:PATH = "$StubsDir$([System.IO.Path]::PathSeparator)$savedPath"
            ${env:NEOIPC_FAKE_QUARTO_LOG} = $QuartoLog
            ${env:NEOIPC_FAKE_RSCRIPT_LOG} = $RscriptLog
            ${env:NEOIPC_FAKE_RSCRIPT_REAL} = $RealRscript
            if ($DatasetForRscript) { ${env:NEOIPC_FAKE_RSCRIPT_DATASET} = $DatasetForRscript }
            else { [Environment]::SetEnvironmentVariable('NEOIPC_FAKE_RSCRIPT_DATASET', [NullString]::Value, 'Process') }
            if ($EditionMap) { ${env:NEOIPC_FAKE_RSCRIPT_EDITION_MAP} = $EditionMap }
            else { [Environment]::SetEnvironmentVariable('NEOIPC_FAKE_RSCRIPT_EDITION_MAP', [NullString]::Value, 'Process') }
            $stdout = & $PwshPath -NoProfile -NonInteractive -File $builderToRun @Arguments 2>&1
            [pscustomobject]@{
                Exit  = $LASTEXITCODE
                Lines = @($stdout | ForEach-Object { "$_" })
            }
        }
        finally {
            $env:PATH = $savedPath
            $restore = @{ NEOIPC_FAKE_QUARTO_LOG = $savedQuartoLog; NEOIPC_FAKE_RSCRIPT_LOG = $savedRscriptLog; NEOIPC_FAKE_RSCRIPT_DATASET = $savedDataset; NEOIPC_FAKE_RSCRIPT_REAL = $savedRealRscript; NEOIPC_FAKE_RSCRIPT_EDITION_MAP = $savedMap }
            foreach ($name in $restore.Keys) {
                if ($null -eq $restore[$name]) { [Environment]::SetEnvironmentVariable($name, [NullString]::Value, 'Process') }
                else { [Environment]::SetEnvironmentVariable($name, $restore[$name], 'Process') }
            }
        }
    }

    $script:ReadBuildReport = {
        param($OutputDir)
        $file = Get-ChildItem -LiteralPath $OutputDir -Filter '*_NeoIPC-Surveillance-Reference-Report-Build.json' |
            Select-Object -First 1
        if (-not $file) { return $null }
        (Get-Content -LiteralPath $file.FullName -Raw) | ConvertFrom-Json
    }

    # The -P argument pairs a stubbed quarto recorded, as 'key:value' strings.
    $script:QuartoParams = {
        param($QuartoLog)
        if (-not (Test-Path -LiteralPath $QuartoLog)) { return @() }
        $lines = Get-Content -LiteralPath $QuartoLog
        for ($i = 0; $i -lt $lines.Count - 1; $i++) {
            if ($lines[$i] -eq '-P') { $lines[$i + 1] }
        }
    }
}

# Decided during discovery, so that it can gate -Skip: every build below runs the floor
# gate, which decodes its dataset in R.
$script:RscriptAvailable = [bool](Get-Command -Name Rscript -ErrorAction SilentlyContinue)

Describe 'The builder edition surface: parameter surface' {
    It 'has a Preset parameter whose tab-completion lists the presets.json names' {
        $command = Get-Command -Name $BuilderPath
        $command.Parameters.Keys | Should -Contain 'Preset'
        $completer = @($command.Parameters['Preset'].Attributes |
            Where-Object { $_ -is [System.Management.Automation.ArgumentCompleterAttribute] })
        $completer.Count | Should -Be 1
        # Completers arrive as an AutocompleteInfo wrapping the script block; call the block as
        # tab-completion would and read the preset names it offers.
        $scriptBlock = $completer[0].ScriptBlock
        $names = @(& $scriptBlock 'Build-ReferenceReport.ps1' 'Preset' '' $null @{})
        $names | Should -Contain 'class-range-edition'
    }
}

Describe 'The builder refuses a conflicting preset of an edition-set build' {
    BeforeAll {
        # The preset-conflict refusal is the builder's call to the module's
        # Get-NeoIPCReferenceEditionPresetConflict; the unit tests prove that
        # function, these prove the builder reaches it. The builder resolves its
        # presets file against its own root, so a copy of the tree whose
        # presets.json carries a conflicting preset drives that call. The
        # refusal sits before credentials and every child, so it runs without R.
        $repoRoot = Join-Path $ScriptsDir '..'
        $copyRoot = Join-Path $TestDrive 'preset-conflict-copy'
        $copyScripts = Join-Path $copyRoot 'scripts'
        $copyModules = Join-Path $copyScripts 'modules'
        New-Item -ItemType Directory -Path $copyModules -Force | Out-Null
        New-Item -ItemType Directory -Path (Join-Path $copyRoot 'reports/Reference-Report') -Force | Out-Null
        Copy-Item -LiteralPath (Join-Path $ScriptsDir 'Build-ReferenceReport.ps1') -Destination $copyScripts -Force
        Copy-Item -Recurse -LiteralPath (Join-Path $ScriptsDir 'modules/NeoIPC-Tools') -Destination $copyModules
        $script:CallSiteBuilder = (Resolve-Path -LiteralPath (Join-Path $copyScripts 'Build-ReferenceReport.ps1')).Path

        # Two presets are added to the copy's presets file, each carrying one
        # reserved parameter the set cannot forward. The harness changes only
        # the presets.json input the builder reads; the builder and module code
        # under test are copied byte for byte.
        $copyPresets = Join-Path $copyRoot 'reports/Reference-Report/presets.json'
        Copy-Item -LiteralPath (Join-Path $repoRoot 'reports/Reference-Report/presets.json') -Destination $copyPresets -Force
        $presetsObj = Get-Content -LiteralPath $copyPresets -Raw | ConvertFrom-Json
        $presetsObj.presets | Add-Member -NotePropertyName 'conflict-file' `
            -NotePropertyValue ([pscustomobject]@{ _comment = 'call-site fixture'; File = 'one-dataset.json' })
        $presetsObj.presets | Add-Member -NotePropertyName 'conflict-edition' `
            -NotePropertyValue ([pscustomobject]@{ _comment = 'call-site fixture'; Edition = 'overall' })
        $presetsObj | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $copyPresets -Encoding utf8NoBOM

        # Stubs that log when a child runs. The message match proves the refusal
        # fired; these logs being absent add that the build stopped before it
        # spawned any child.
        $script:CallSiteStubsDir = Join-Path $TestDrive 'callsite-stubs'
        New-Item -ItemType Directory -Path $CallSiteStubsDir | Out-Null
        @'
#!/usr/bin/env pwsh
#Requires -Version 7.6
Add-Content -LiteralPath ${env:NEOIPC_FAKE_QUARTO_LOG} -Value $args
exit 0
'@ | Set-Content -LiteralPath (Join-Path $CallSiteStubsDir 'quarto.ps1') -Encoding utf8NoBOM
        @'
#!/usr/bin/env pwsh
#Requires -Version 7.6
Add-Content -LiteralPath ${env:NEOIPC_FAKE_RSCRIPT_LOG} -Value $args
exit 0
'@ | Set-Content -LiteralPath (Join-Path $CallSiteStubsDir 'Rscript.ps1') -Encoding utf8NoBOM
    }

    It 'refuses an -EditionSet build whose -Preset carries a reserved parameter, before any child' {
        $quartoLog = Join-Path $TestDrive 'callsite-file-quarto.txt'
        $rscriptLog = Join-Path $TestDrive 'callsite-file-rscript.txt'
        $result = & $InvokeBuilder $CallSiteStubsDir $quartoLog $rscriptLog $null `
            @('-EditionSet', '-Preset', 'conflict-file') $null $CallSiteBuilder
        $result.Exit | Should -Not -Be 0
        $joined = (($result.Lines -join ' ') -replace '\s+', ' ')
        $joined | Should -Match 'the preset carries -File'
        Test-Path -LiteralPath $rscriptLog | Should -BeFalse
        Test-Path -LiteralPath $quartoLog | Should -BeFalse
    }

    It 'names the reserved parameter it found, not a blanket refusal' {
        $quartoLog = Join-Path $TestDrive 'callsite-edition-quarto.txt'
        $rscriptLog = Join-Path $TestDrive 'callsite-edition-rscript.txt'
        $result = & $InvokeBuilder $CallSiteStubsDir $quartoLog $rscriptLog $null `
            @('-EditionSet', '-Preset', 'conflict-edition') $null $CallSiteBuilder
        $result.Exit | Should -Not -Be 0
        $joined = (($result.Lines -join ' ') -replace '\s+', ' ')
        $joined | Should -Match 'the preset carries -Edition'
        $joined | Should -Not -Match 'the preset carries -File'
        Test-Path -LiteralPath $rscriptLog | Should -BeFalse
        Test-Path -LiteralPath $quartoLog | Should -BeFalse
    }
}

Describe 'The builder edition surface: render decisions' -Skip:(-not $script:RscriptAvailable) {
    BeforeAll {
        $script:StubsDir = Join-Path $TestDrive 'stubs'
        New-Item -ItemType Directory -Path $StubsDir | Out-Null
        @'
#!/usr/bin/env pwsh
#Requires -Version 7.6
Add-Content -LiteralPath ${env:NEOIPC_FAKE_QUARTO_LOG} -Value $args
exit 0
'@ | Set-Content -LiteralPath (Join-Path $StubsDir 'quarto.ps1') -Encoding utf8NoBOM
        @'
#!/usr/bin/env pwsh
#Requires -Version 7.6
Add-Content -LiteralPath ${env:NEOIPC_FAKE_RSCRIPT_LOG} -Value $args
# Only the generation call is stubbed: an expression call is the floor gate decoding a
# dataset in R, which only the real Rscript can answer.
if ($args -ccontains '-e') {
    & $env:NEOIPC_FAKE_RSCRIPT_REAL @args
    exit $LASTEXITCODE
}
$fileIndex = [Array]::IndexOf($args, '--file')
if ($fileIndex -ge 0 -and $fileIndex + 1 -lt $args.Count) {
    Copy-Item -LiteralPath ${env:NEOIPC_FAKE_RSCRIPT_DATASET} -Destination $args[$fileIndex + 1] -Force
}
exit 0
'@ | Set-Content -LiteralPath (Join-Path $StubsDir 'Rscript.ps1') -Encoding utf8NoBOM

        $script:QuartoLog = Join-Path $TestDrive 'quarto-args.txt'
        $script:RscriptLog = Join-Path $TestDrive 'rscript-args.txt'

        # The datasets are what Generate-ReferenceData.R's writer really produces, made here
        # by the same R that reads them: the serialized shape belongs to the installed
        # jsonlite and has shifted across package versions, so a hand-written fixture can
        # pin a shape no writer writes.
        $gen = Join-Path $TestDrive 'make-datasets.R'
        @'
args <- commandArgs(trailingOnly = TRUE)
writeLines(jsonlite::serializeJSON(structure(list(n_departments = 5L),
             class = c("neoipcr_ref_ds", "neoipcr_rep_ds", "list"))), args[[1]])
writeLines(jsonlite::serializeJSON(structure(list(n_departments = 4L),
             class = c("neoipcr_ref_ds", "neoipcr_rep_ds", "list"))), args[[2]])
'@ | Set-Content -LiteralPath $gen -Encoding utf8NoBOM
        $script:Dataset5 = Join-Path $TestDrive 'dataset-5.json'
        $script:Dataset4 = Join-Path $TestDrive 'dataset-4.json'
        & Rscript --vanilla $gen $Dataset5 $Dataset4
        if ($LASTEXITCODE -ne 0) {
            throw "The R fixture writer failed with exit code $LASTEXITCODE."
        }
    }

    Context 'DataFile mode renders with the preset applied' {
        BeforeAll {
            $script:Out = Join-Path $TestDrive 'out-preset'
            $script:Result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $null @(
                '-DataFile', $Dataset5, '-OutputDir', $Out, '-Preset', 'minimal'
            )
        }

        It 'hands the preset parameters to the render' {
            $params = & $QuartoParams $QuartoLog
            $params | Should -Contain 'includeMethodsTexts:False'
            $params | Should -Contain 'includeConfidenceIntervals:none'
        }

        It 'still renders' {
            $Result.Exit | Should -Be 0
        }
    }

    Context 'DataFile mode keeps an explicit parameter over the preset' {
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog -ErrorAction SilentlyContinue
            $script:Out = Join-Path $TestDrive 'out-explicit'
            $script:Result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $null @(
                '-DataFile', $Dataset5, '-OutputDir', $Out, '-Preset', 'minimal', '-ConfidenceIntervals', 'pooled'
            )
        }

        It 'lets the command line win and does not pass the preset value as well' {
            $params = & $QuartoParams $QuartoLog
            @($params | Where-Object { $_ -like 'includeConfidenceIntervals:*' }) | Should -BeExactly 'includeConfidenceIntervals:pooled'
        }

        It 'still applies the preset parameters nobody overrode' {
            $params = & $QuartoParams $QuartoLog
            $params | Should -Contain 'includeMethodsTexts:False'
        }
    }

    Context 'DataFile mode lifts a preset false with the switch given false outright' {
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog -ErrorAction SilentlyContinue
            $script:Out = Join-Path $TestDrive 'out-explicitfalse'
            $script:Result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $null @(
                '-DataFile', $Dataset5, '-OutputDir', $Out, '-Preset', 'minimal', '-HideIntroductionTexts:$false'
            )
        }

        It 'renders the introduction texts the preset turned off' {
            $Result.Exit | Should -Be 0
            $params = & $QuartoParams $QuartoLog
            @($params | Where-Object { $_ -like 'includeIntroductionTexts:*' }) | Should -BeExactly 'includeIntroductionTexts:true'
        }
    }

    Context 'A case variant of the infectious-agent row version is forwarded lower-cased' {
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog -ErrorAction SilentlyContinue
            $script:Out = Join-Path $TestDrive 'out-rowcase'
            $script:Result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $null @(
                '-DataFile', $Dataset5, '-OutputDir', $Out, '-InfectiousAgentRows', 'Ontology'
            )
        }

        It 'hands the render the value the report setup compares' {
            # Parameter binding folds the case of ValidateSet members, the setup's
            # comparison does not: what reaches the render must be lower case.
            $params = & $QuartoParams $QuartoLog
            @($params | Where-Object { $_ -like 'infectiousAgentRows:*' }) |
                Should -BeExactly 'infectiousAgentRows:ontology'
        }
    }

    Context 'A case variant of the confidence-interval list is forwarded lower-cased' {
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog -ErrorAction SilentlyContinue
            $script:Out = Join-Path $TestDrive 'out-cicase'
            $script:Result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $null @(
                '-DataFile', $Dataset5, '-OutputDir', $Out, '-ConfidenceIntervals', 'All'
            )
        }

        It 'hands the render the value the report setup compares' {
            # A spelling the case-insensitive ValidateSet accepts must still
            # reach the setup in the case its comparison takes, or the report
            # silently renders no interval.
            $params = & $QuartoParams $QuartoLog
            @($params | Where-Object { $_ -like 'includeConfidenceIntervals:*' }) |
                Should -BeExactly 'includeConfidenceIntervals:all'
        }
    }

    It 'refuses a name the presets file lacks, without rendering' {
        Remove-Item -LiteralPath $QuartoLog -ErrorAction SilentlyContinue
        $Out = Join-Path $TestDrive 'out-badname'
        $result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $null @(
            '-DataFile', $Dataset5, '-OutputDir', $Out, '-Preset', 'no-such-preset'
        )
        $result.Exit | Should -Not -Be 0
        # Match the reader's own message: on a builder without -Preset the child fails the
        # same way on parameter binding, so only the refusal text ties this to the feature.
        @($result.Lines | Where-Object { $_ -match 'No preset named' }) | Should -Not -BeNullOrEmpty
        Test-Path -LiteralPath $QuartoLog | Should -BeFalse -Because 'a preset the file does not know must stop the build before any render'
    }

    Context 'The floor of five contributing departments stops an edition' {
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog -ErrorAction SilentlyContinue
            $script:Out = Join-Path $TestDrive 'out-floor'
            # A dataset one department below the floor, and one of exactly five below: the
            # pair pins the floor at five, where 2 and 5 would also pass a floor of four.
            $script:Result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $null @(
                '-DataFile', $Dataset4, '-OutputDir', $Out, '-JsonReport'
            )
        }

        It 'ends the build with the builder''s cancellation exit code' {
            $Result.Exit | Should -Be 1
        }

        It 'warns about the department count' {
            # Match the message body, not the prefix: Write-Warning localizes the word
            # 'WARNING' to the host's language.
            @($Result.Lines | Where-Object { $_ -match 'departments contribute' }) | Should -Not -BeNullOrEmpty
        }

        It 'renders nothing' {
            Test-Path -LiteralPath $QuartoLog | Should -BeFalse
        }

        It 'reports the build as cancelled, with no outputs' {
            $report = & $ReadBuildReport $Out
            $report | Should -Not -BeNullOrEmpty
            $report.status | Should -BeExactly 'cancelled'
            @($report.outputFilePaths).Count | Should -Be 0
        }
    }

    Context 'A dataset of five departments passes the floor' {
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog -ErrorAction SilentlyContinue
            $script:Out = Join-Path $TestDrive 'out-floor-pass'
            $script:Result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $null @(
                '-DataFile', $Dataset5, '-OutputDir', $Out, '-JsonReport'
            )
        }

        It 'renders and succeeds' {
            $Result.Exit | Should -Be 0
            Test-Path -LiteralPath $QuartoLog | Should -BeTrue
            (& $ReadBuildReport $Out).status | Should -BeExactly 'success'
        }
    }

    Context 'An online build generates its dataset first and gates on it' {
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog, $RscriptLog -ErrorAction SilentlyContinue
            $script:Out = Join-Path $TestDrive 'out-online'
            $script:Result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $Dataset5 @(
                '-Token', $SyntheticToken, '-OutputDir', $Out, '-JsonReport',
                '-ReportingPeriodFrom', '2024-01-01', '-ReportingPeriodTo', '2026-10-31'
            )
        }

        It 'acquires the dataset through R before rendering' {
            Test-Path -LiteralPath $RscriptLog | Should -BeTrue
        }

        It 'renders from the generated dataset' {
            $params = & $QuartoParams $QuartoLog
            @($params | Where-Object { $_ -like 'referenceDataFile:*' }).Count | Should -Be 1 -Because 'an online build gates the floor on its dataset, so the render reads the dataset the build generated'
        }

        It 'marks the generated dataset as intermediate when the caller asked for no json output' {
            $report = & $ReadBuildReport $Out
            $report.status | Should -BeExactly 'success'
            $report.generatedDataFile.intermediate | Should -BeTrue
        }

        It 'removes the intermediate dataset once the build completed' {
            $report = & $ReadBuildReport $Out
            Test-Path -LiteralPath $report.generatedDataFile.filePath | Should -BeFalse
        }
    }

    Context 'An online build of fewer than five departments stops before rendering' {
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog, $RscriptLog -ErrorAction SilentlyContinue
            $script:Out = Join-Path $TestDrive 'out-online-floor'
            $script:Result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $Dataset4 @(
                '-Token', $SyntheticToken, '-OutputDir', $Out, '-JsonReport',
                '-ReportingPeriodFrom', '2024-01-01', '-ReportingPeriodTo', '2026-10-31'
            )
        }

        It 'never reaches the render' {
            Test-Path -LiteralPath $QuartoLog | Should -BeFalse
            $Result.Exit | Should -Be 1
        }

        It 'reports the build as cancelled' {
            (& $ReadBuildReport $Out).status | Should -BeExactly 'cancelled'
        }

        It 'keeps the acquired dataset the cancelled build report names' {
            $report = & $ReadBuildReport $Out
            $report.generatedDataFile.filePath | Should -Not -BeNullOrEmpty
            Test-Path -LiteralPath $report.generatedDataFile.filePath | Should -BeTrue -Because 'the report names this path as what the build acquired, and the operator needs the dataset behind a below-floor count'
        }
    }
}

Describe 'The builder edition set: -EditionSet' -Skip:(-not $script:RscriptAvailable) {
    BeforeAll {
        # Stubs of the render decisions' shape, plus an Rscript stub that answers the
        # edition-set generation call: a child called with --edition slug=path pairs
        # writes each path as its slug's fixture dataset, so the floor gate decodes a
        # real serialized file per edition. The map file gives a slug's dataset as
        # '<slug><TAB><file>' lines; a slug it does not list gets the default.
        $script:StubsDir = Join-Path $TestDrive 'set-stubs'
        New-Item -ItemType Directory -Path $StubsDir | Out-Null
        @'
#!/usr/bin/env pwsh
#Requires -Version 7.6
Add-Content -LiteralPath ${env:NEOIPC_FAKE_QUARTO_LOG} -Value $args
exit 0
'@ | Set-Content -LiteralPath (Join-Path $StubsDir 'quarto.ps1') -Encoding utf8NoBOM
        @'
#!/usr/bin/env pwsh
#Requires -Version 7.6
Add-Content -LiteralPath ${env:NEOIPC_FAKE_RSCRIPT_LOG} -Value $args
if ($args -ccontains '-e') {
    & $env:NEOIPC_FAKE_RSCRIPT_REAL @args
    exit $LASTEXITCODE
}
$fileIndex = [Array]::IndexOf($args, '--file')
if ($fileIndex -ge 0 -and $fileIndex + 1 -lt $args.Count) {
    Copy-Item -LiteralPath ${env:NEOIPC_FAKE_RSCRIPT_DATASET} -Destination $args[$fileIndex + 1] -Force
}
$map = @{}
if (${env:NEOIPC_FAKE_RSCRIPT_EDITION_MAP}) {
    foreach ($line in (Get-Content -LiteralPath ${env:NEOIPC_FAKE_RSCRIPT_EDITION_MAP})) {
        $parts = $line -split "`t", 2
        if ($parts.Count -eq 2) { $map[$parts[0]] = $parts[1] }
    }
}
for ($i = 0; $i -lt $args.Count; $i++) {
    if ($args[$i] -eq '--edition' -and $i + 1 -lt $args.Count) {
        $spec = "$($args[$i + 1])"
        $eq = $spec.IndexOf('=')
        if ($eq -gt 0) {
            $slug = $spec.Substring(0, $eq)
            $dest = $spec.Substring($eq + 1)
            $src = if ($map.ContainsKey($slug)) { $map[$slug] } else { ${env:NEOIPC_FAKE_RSCRIPT_DATASET} }
            Copy-Item -LiteralPath $src -Destination $dest -Force
        }
    }
}
exit 0
'@ | Set-Content -LiteralPath (Join-Path $StubsDir 'Rscript.ps1') -Encoding utf8NoBOM

        $script:QuartoLog = Join-Path $TestDrive 'set-quarto-args.txt'
        $script:RscriptLog = Join-Path $TestDrive 'set-rscript-args.txt'

        $gen = Join-Path $TestDrive 'set-make-datasets.R'
        @'
args <- commandArgs(trailingOnly = TRUE)
writeLines(jsonlite::serializeJSON(structure(list(n_departments = 5L),
             class = c("neoipcr_ref_ds", "neoipcr_rep_ds", "list"))), args[[1]])
writeLines(jsonlite::serializeJSON(structure(list(n_departments = 4L),
             class = c("neoipcr_ref_ds", "neoipcr_rep_ds", "list"))), args[[2]])
'@ | Set-Content -LiteralPath $gen -Encoding utf8NoBOM
        $script:Dataset5 = Join-Path $TestDrive 'set-dataset-5.json'
        $script:Dataset4 = Join-Path $TestDrive 'set-dataset-4.json'
        & Rscript --vanilla $gen $Dataset5 $Dataset4
        if ($LASTEXITCODE -ne 0) {
            throw "The R fixture writer failed with exit code $LASTEXITCODE."
        }

        # The preset parameters the edition renders must apply, read through the same
        # function the builder calls, so the assertions follow presets.json rather
        # than a marker copied out of it. The module stands loaded as it does in an
        # operator's shell; the builder resolves the function in its own child.
        if (-not (Get-Command -Name Get-NeoIPCReportPreset -ErrorAction SilentlyContinue)) {
            Import-Module (Join-Path $PSScriptRoot '..' 'NeoIPC-Tools.psd1') -Force
        }
        $script:PresetsFile = Join-Path (Join-Path $ScriptsDir '..') 'reports/Reference-Report/presets.json'

        # The published slugs, read from reports/common/reference-editions.R
        # itself rather than copied out: the builder's list and the assertions
        # below hold only while they agree with what the R child names, and a
        # slug entering one side alone must turn these tests red. The real
        # Rscript answers here, not a stub: this is the R side's own table.
        $editionsRFile = (Resolve-Path -LiteralPath (
            Join-Path (Join-Path $ScriptsDir '..') 'reports/common/reference-editions.R')).Path
        $script:PublishedEditionSlugs = @(
            & $script:RealRscript --vanilla -e "source('$($editionsRFile -replace '\\', '/')'); cat(reference_edition_slugs(), sep = '\n')"
        )
        if ($LASTEXITCODE -ne 0 -or -not $script:PublishedEditionSlugs) {
            throw "The edition slugs could not be read from reference-editions.R (exit code $LASTEXITCODE)."
        }
        $script:ClassEditionSlugs = @($script:PublishedEditionSlugs | Where-Object { $_ -ne 'overall' })

        # The lines of one child call among the logged calls: each Rscript call begins
        # with '--vanilla', each quarto render call with the 'render' word as its first
        # logged argument.
        $script:CallGroups = {
            param($LogPath, $Marker)
            if (-not (Test-Path -LiteralPath $LogPath)) { return @() }
            $lines = Get-Content -LiteralPath $LogPath
            $groups = @()
            $current = $null
            foreach ($line in $lines) {
                if ($line -eq $Marker) {
                    if ($null -ne $current) { $groups += ,@($current) }
                    $current = New-Object System.Collections.Generic.List[string]
                }
                if ($null -ne $current) { $current.Add($line) }
            }
            if ($null -ne $current) { $groups += ,@($current) }
            $groups
        }
    }

    Context 'An online build with -EditionSet' {
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog, $RscriptLog -ErrorAction SilentlyContinue
            $script:Out = Join-Path $TestDrive 'out-set'
            $script:Result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $Dataset5 @(
                '-Token', $SyntheticToken, '-EditionSet', '-OutputDir', $Out, '-JsonReport',
                '-ReportingPeriodFrom', '2024-01-01', '-ReportingPeriodTo', '2026-10-31'
            ) $null
        }

        It 'generates the whole edition set in one R process' {
            Test-Path -LiteralPath $RscriptLog | Should -BeTrue
            # The floor gate's department counts are Rscript calls too; the generation call is
            # the one that runs Generate-ReferenceData.R.
            $calls = & $CallGroups $RscriptLog '--vanilla'
            $generation = @($calls | Where-Object {
                @($_ | Where-Object { $_ -like '*Generate-ReferenceData.R' }).Count -gt 0
            })
            $generation.Count | Should -Be 1 -Because 'one import over the whole range stands behind every edition'
            $specPattern = '^(' + (($script:PublishedEditionSlugs | ForEach-Object { [regex]::Escape($_) }) -join '|') + ')='
            @(($generation[0] | Where-Object { $_ -match $specPattern })) |
                Should -HaveCount $script:PublishedEditionSlugs.Count -Because 'the child gets one name=path spec per edition, overall among them'
            $generation[0] | Should -Not -Contain '--file' -Because 'the set names its datasets by the --edition specs alone, so the child never takes a second output path'
        }

        It 'names every edition the set publishes, overall among them' {
            $calls = & $CallGroups $RscriptLog '--vanilla'
            $generation = @($calls | Where-Object {
                @($_ | Where-Object { $_ -like '*Generate-ReferenceData.R' }).Count -gt 0
            })
            $specPattern = '^(' + (($script:PublishedEditionSlugs | ForEach-Object { [regex]::Escape($_) }) -join '|') + ')='
            $specs = @($generation[0] | Where-Object { $_ -match $specPattern })
            @($specs | ForEach-Object { $_.Split('=')[0] } | Sort-Object) |
                Should -BeExactly @($script:PublishedEditionSlugs | Sort-Object) -Because 'the builder names exactly the editions the R side publishes, no more and none missing'
        }

        It 'renders every edition from its own dataset' {
            $Result.Exit | Should -Be 0
            $calls = & $CallGroups $QuartoLog 'render'
            $calls.Count | Should -Be $script:PublishedEditionSlugs.Count
            $dataFiles = @()
            foreach ($call in $calls) {
                $dataFiles += @($call | Where-Object { $_ -like 'referenceDataFile:*' } | ForEach-Object { $_.Substring('referenceDataFile:'.Length) })
            }
            $dataFiles.Count | Should -Be $script:PublishedEditionSlugs.Count
            @($dataFiles | Select-Object -Unique).Count | Should -Be $script:PublishedEditionSlugs.Count -Because 'no edition renders from another edition''s dataset'
            foreach ($call in $calls) {
                $oIndex = $call.IndexOf('-o')
                $outName = $call[$oIndex + 1]
                $dataFile = @($call | Where-Object { $_ -like 'referenceDataFile:*' } | Select-Object -First 1).Substring('referenceDataFile:'.Length)
                $slug = $null
                foreach ($classSlug in $script:ClassEditionSlugs) {
                    if ($outName -like ('*.' + $classSlug + '.en.pdf')) { $slug = $classSlug }
                }
                if ($slug) {
                    $dataFile | Should -Match ('\.' + [regex]::Escape($slug) + '\.json$') -Because "the render of $slug reads the dataset that carries its slug"
                } else {
                    $dataFile | Should -Match '_NeoIPC-Surveillance-Reference-Report\.json$' -Because 'the overall render reads the unslugged dataset'
                }
            }
        }

        It 'applies every class and range preset parameter to the four edition renders and not to the overall render' {
            $preset = Get-NeoIPCReportPreset -PresetsFilePath $PresetsFile -Name 'class-range-edition'
            $pairs = @($preset.GetEnumerator() | ForEach-Object { "$($_.Key):$($_.Value)" })
            $pairs.Count | Should -Not -Be 0 -Because 'the preset the edition renders apply has parameters to hand over'
            $calls = & $CallGroups $QuartoLog 'render'
            $editionNamePattern = '\.(' + (($script:ClassEditionSlugs | ForEach-Object { [regex]::Escape($_) }) -join '|') + ')\.en\.pdf$'
            $editionCalls = @($calls | Where-Object {
                $i = $_.IndexOf('-o'); $i -ge 0 -and $_[$i + 1] -match $editionNamePattern
            })
            $editionCalls.Count | Should -Be $script:ClassEditionSlugs.Count
            $overallCalls = @($calls | Where-Object {
                $i = $_.IndexOf('-o'); $i -ge 0 -and $_[$i + 1] -match '_NeoIPC-Surveillance-Reference-Report\.en\.pdf$'
            })
            $overallCalls.Count | Should -Be 1
            foreach ($pair in $pairs) {
                foreach ($call in $editionCalls) {
                    $call | Should -Contain $pair -Because "the edition render of '$($call[$call.IndexOf('-o') + 1])' switches the preset's tables off"
                }
                $overallCalls[0] | Should -Not -Contain $pair -Because 'the overall render keeps the full report, preset parameters off'
            }
        }

        It 'names each edition render output with its slug and keeps the overall output unslugged' {
            $calls = & $CallGroups $QuartoLog 'render'
            foreach ($slug in $script:ClassEditionSlugs) {
                @($calls | Where-Object { $i = $_.IndexOf('-o'); $i -ge 0 -and $_[$i + 1] -like "*.$slug.en.pdf" }) |
                    Should -Not -BeNullOrEmpty -Because "the render of $slug names its output with the slug"
            }
            @($calls | Where-Object { $i = $_.IndexOf('-o'); $i -ge 0 -and $_[$i + 1] -match '_NeoIPC-Surveillance-Reference-Report\.en\.pdf$' }) |
                Should -HaveCount 1 -Because 'the overall render keeps the unslugged output name, with no slug before the language'
        }

        It 'keeps every edition dataset of the set as an output, none intermediate' {
            $report = & $ReadBuildReport $Out
            $report.status | Should -BeExactly 'success'
            $report.generatedDataFile.intermediate | Should -BeFalse
            $report.editions.PSObject.Properties.Name | Should -Contain 'overall'
            $report.editions.overall.contributingDepartments | Should -Be 5 -Because 'the overall edition''s count, the value its hard stop reads, stands in the build report'
            # The overall dataset keeps the name a single build has always
            # written; a class or range edition's name carries its slug. The
            # names are pinned in their literal shape, not re-derived from the
            # value under test.
            $overallDataset = $report.editions.overall.datasetFilePath
            $overallDataset | Should -BeExactly $report.generatedDataFile.filePath -Because 'the overall edition of the set is the dataset the build has always generated'
            $overallDataset | Should -Match '_NeoIPC-Surveillance-Reference-Report\.json$' -Because 'the overall dataset name carries the report stem and no slug'
            Test-Path -LiteralPath $overallDataset | Should -BeTrue -Because 'the stub writes each dataset path the generation call names, so its presence proves the spec carried the overall name'
            $seen = @($overallDataset)
            foreach ($slug in $script:ClassEditionSlugs) {
                $report.editions.PSObject.Properties.Name | Should -Contain $slug
                $dataset = $report.editions.$slug.datasetFilePath
                $dataset | Should -Not -BeNullOrEmpty
                $dataset | Should -Match ('_NeoIPC-Surveillance-Reference-Report\.' + [regex]::Escape($slug) + '\.json$') -Because "the dataset name of '$slug' carries the report stem and its slug directly, not a value re-derived here"
                Test-Path -LiteralPath $dataset | Should -BeTrue -Because 'each edition dataset stands beside the overall one for the upload'
                $seen += $dataset
                $report.editions.$slug.contributingDepartments | Should -Be 5
            }
            @($seen | Select-Object -Unique).Count | Should -Be $script:PublishedEditionSlugs.Count -Because 'no edition shares another edition''s dataset'
            foreach ($datasetPath in $seen) {
                @($report.outputFilePaths) | Should -Contain $datasetPath -Because 'every edition dataset stands among the build outputs, none intermediate'
            }
            Test-Path -LiteralPath $report.generatedDataFile.filePath | Should -BeTrue
        }
    }

    Context 'An edition set build with an explicit -Preset' {
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog, $RscriptLog -ErrorAction SilentlyContinue
            $script:Out = Join-Path $TestDrive 'out-set-preset'
            $script:Result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $Dataset5 @(
                '-Token', $SyntheticToken, '-EditionSet', '-OutputDir', $Out, '-JsonReport',
                '-Preset', 'minimal',
                '-ReportingPeriodFrom', '2024-01-01', '-ReportingPeriodTo', '2026-10-31'
            ) $null
        }

        It 'hands the explicit preset parameters to every edition render, the overall render among them' {
            $Result.Exit | Should -Be 0
            $preset = Get-NeoIPCReportPreset -PresetsFilePath $PresetsFile -Name 'minimal'
            $pairs = @($preset.GetEnumerator() | ForEach-Object { "$($_.Key):$($_.Value)" })
            $pairs.Count | Should -Not -Be 0 -Because 'the preset named for the set build has parameters to hand over'
            $calls = & $CallGroups $QuartoLog 'render'
            $calls.Count | Should -Be $script:PublishedEditionSlugs.Count
            foreach ($pair in $pairs) {
                foreach ($call in $calls) {
                    $call | Should -Contain $pair -Because 'an explicit -Preset of a set build reaches every render, the overall render among them'
                }
            }
        }

        It 'still applies every class and range preset parameter to the four edition renders' {
            $preset = Get-NeoIPCReportPreset -PresetsFilePath $PresetsFile -Name 'class-range-edition'
            $pairs = @($preset.GetEnumerator() | ForEach-Object { "$($_.Key):$($_.Value)" })
            $calls = & $CallGroups $QuartoLog 'render'
            $editionNamePattern = '\.(' + (($script:ClassEditionSlugs | ForEach-Object { [regex]::Escape($_) }) -join '|') + ')\.en\.pdf$'
            $editionCalls = @($calls | Where-Object {
                $i = $_.IndexOf('-o'); $i -ge 0 -and $_[$i + 1] -match $editionNamePattern
            })
            $editionCalls.Count | Should -Be $script:ClassEditionSlugs.Count
            foreach ($pair in $pairs) {
                foreach ($call in $editionCalls) {
                    $call | Should -Contain $pair -Because 'the class preset stands beneath the explicit one, not in its place'
                }
            }
        }
    }

    Context 'An edition set build with one edition below the floor' {
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog, $RscriptLog -ErrorAction SilentlyContinue
            $script:Out = Join-Path $TestDrive 'out-set-floor'
            $map = Join-Path $TestDrive 'edition-map.tsv'
            "28-31-weeks`t$Dataset4" | Set-Content -LiteralPath $map -Encoding utf8NoBOM
            $script:Result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $Dataset5 @(
                '-Token', $SyntheticToken, '-EditionSet', '-OutputDir', $Out, '-JsonReport',
                '-ReportingPeriodFrom', '2024-01-01', '-ReportingPeriodTo', '2026-10-31'
            ) $map
        }

        It 'warns with the edition and its count and continues' {
            $Result.Exit | Should -Be 0
            @($Result.Lines | Where-Object { $_ -match '28-31-weeks' -and $_ -match 'found 4' }) |
                Should -Not -BeNullOrEmpty -Because 'the warning names the edition and the department count that fell below five'
            $calls = & $CallGroups $QuartoLog 'render'
            $calls.Count | Should -Be $script:PublishedEditionSlugs.Count -Because 'publication stays the principal investigator''s call, so the build renders the below-floor edition too'
        }

        It 'records the count in the build report' {
            $report = & $ReadBuildReport $Out
            $report.status | Should -BeExactly 'success'
            $report.editions.'28-31-weeks'.contributingDepartments | Should -Be 4
            $report.editions.overall.contributingDepartments | Should -Be 5 -Because 'the sound overall count stands beside the one that fell below the floor'
        }
    }

    Context 'An edition set build the overall floor cancels' {
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog, $RscriptLog -ErrorAction SilentlyContinue
            $script:Out = Join-Path $TestDrive 'out-set-overall-floor'
            $map = Join-Path $TestDrive 'edition-map-overall.tsv'
            "overall`t$Dataset4" | Set-Content -LiteralPath $map -Encoding utf8NoBOM
            $script:Result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $Dataset5 @(
                '-Token', $SyntheticToken, '-EditionSet', '-OutputDir', $Out, '-JsonReport',
                '-ReportingPeriodFrom', '2024-01-01', '-ReportingPeriodTo', '2026-10-31'
            ) $map
        }

        It 'never reaches the render' {
            $Result.Exit | Should -Be 1
            Test-Path -LiteralPath $QuartoLog | Should -BeFalse -Because 'the overall floor keeps its hard stop in a set build: nothing publishes without the overall reference'
            # The exit code alone would also follow a build that never got to
            # the floor at all, a parameter-binding failure included; only the
            # floor's own warning can be what stopped this build.
            @($Result.Lines | Where-Object { $_ -match 'renders no Reference Report' }) |
                Should -Not -BeNullOrEmpty -Because 'the build ends on the overall floor warning, not on an earlier failure that merely exits non-zero'
        }

        It 'records every edition''s count in the cancelled build report' {
            $report = & $ReadBuildReport $Out
            $report.status | Should -BeExactly 'cancelled'
            $report.editions.overall.contributingDepartments | Should -Be 4 -Because 'the overall count that cancelled the build stands in the report the operator reads'
            foreach ($slug in $script:ClassEditionSlugs) {
                $report.editions.$slug.contributingDepartments |
                    Should -Be 5 -Because 'the counts read before the cancellation stay in the report, so the operator sees which class editions were sound'
            }
        }
    }

    Context 'An edition set build refuses inputs that fight the whole-range import' {
        It 'refuses an import bound by a birth weight' {
            Remove-Item -LiteralPath $RscriptLog, $QuartoLog -ErrorAction SilentlyContinue
            $Out = Join-Path $TestDrive 'out-set-bound'
            $result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $Dataset5 @(
                '-Token', $SyntheticToken, '-EditionSet', '-OutputDir', $Out, '-BirthWeightFrom', '500'
            ) $null
            $result.Exit | Should -Not -Be 0
            @($result.Lines | Where-Object { $_ -match 'whole-range import' }) |
                Should -Not -BeNullOrEmpty -Because 'the refusal says why: the set calculates every edition from one whole-range import'
            Test-Path -LiteralPath $RscriptLog | Should -BeFalse
        }

        It 'refuses the DataFile parameter set' {
            Remove-Item -LiteralPath $RscriptLog, $QuartoLog -ErrorAction SilentlyContinue
            $Out = Join-Path $TestDrive 'out-set-datafile'
            $result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $null @(
                '-DataFile', $Dataset5, '-EditionSet', '-OutputDir', $Out
            ) $null
            $result.Exit | Should -Not -Be 0
            @($result.Lines | Where-Object { $_ -match 'renders one existing dataset' }) |
                Should -Not -BeNullOrEmpty -Because 'the refusal says why: the set mode acquires the whole-range import itself'
            Test-Path -LiteralPath $QuartoLog | Should -BeFalse
        }

        It 'refuses a parameter value that reads as an option to the child' {
            Remove-Item -LiteralPath $RscriptLog, $QuartoLog -ErrorAction SilentlyContinue
            $Out = Join-Path $TestDrive 'out-set-dashvalue'
            # The route is an in-process splat of a free-text parameter: the
            # command-line binder never hands a value that starts like an
            # option to a parameter, and a ValidateSet parameter refuses it at
            # binding too, so the guard has to stand where a plain string
            # parameter carries it into the child's arguments. The stubs stand
            # behind the in-process call as they do behind $InvokeBuilder's
            # child, so a run that reached a child would hit the stubs, never
            # a real Rscript.
            $savedPath = $env:PATH
            $savedQuartoLog = ${env:NEOIPC_FAKE_QUARTO_LOG}
            $savedRscriptLog = ${env:NEOIPC_FAKE_RSCRIPT_LOG}
            $savedDataset = ${env:NEOIPC_FAKE_RSCRIPT_DATASET}
            $savedRealRscript = ${env:NEOIPC_FAKE_RSCRIPT_REAL}
            try {
                $env:PATH = "$StubsDir$([System.IO.Path]::PathSeparator)$savedPath"
                ${env:NEOIPC_FAKE_QUARTO_LOG} = $QuartoLog
                ${env:NEOIPC_FAKE_RSCRIPT_LOG} = $RscriptLog
                ${env:NEOIPC_FAKE_RSCRIPT_REAL} = $RealRscript
                ${env:NEOIPC_FAKE_RSCRIPT_DATASET} = $Dataset5
                $params = @{
                    Token = $SyntheticToken
                    EditionSet = $true
                    OutputDir = $Out
                    ValidationExceptionFile = '--edition=overall=sneak.json'
                }
                # The refusal is a throw before the script-level catch, so a
                # child run turns it into the child's error text and non-zero
                # exit while an in-process run lets it escape to the caller;
                # the caller asserts on the thrown refusal either way.
                $thrown = $null
                $lines = @()
                try {
                    $lines = @((& $BuilderPath @params 2>&1) | ForEach-Object { "$_" })
                } catch {
                    $thrown = $_
                }
            } finally {
                $env:PATH = $savedPath
                ${env:NEOIPC_FAKE_QUARTO_LOG} = $savedQuartoLog
                ${env:NEOIPC_FAKE_RSCRIPT_LOG} = $savedRscriptLog
                ${env:NEOIPC_FAKE_RSCRIPT_DATASET} = $savedDataset
                ${env:NEOIPC_FAKE_RSCRIPT_REAL} = $savedRealRscript
            }
            $refusalLines = @($lines + @(if ($null -ne $thrown) { $thrown.Exception.Message }))
            @($refusalLines | Where-Object { $_ -match 'starting with a dash' }) |
                Should -Not -BeNullOrEmpty -Because 'the refusal says why: the child would read the value as one more option token, an edition specification no caller named'
            Test-Path -LiteralPath $RscriptLog | Should -BeFalse -Because 'the refusal ends the build before the child runs'
        }
    }
}
