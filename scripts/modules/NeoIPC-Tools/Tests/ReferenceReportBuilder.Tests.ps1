#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Pester tests for the Reference Report builder's edition surface: the preset parameter, the
    department floor, and the always-generated dataset of an online build.

.DESCRIPTION
    Runs the real scripts/Build-ReferenceReport.ps1 in a child pwsh whose PATH leads with stub
    quarto and Rscript scripts that record their arguments and answer success, so every assertion
    reads what the builder handed its children and what it decided between the steps.
    One context runs it in a runspace of its own under a host that answers the
    confirmation prompts, the only way to reach an operator's decline in this
    suite. No DHIS2 instance is reached: the online builds carry a syntactically
    valid synthetic token the stubs never send anywhere.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/ReferenceReportBuilder.Tests.ps1
#>

BeforeAll {
    Import-Module powershell-yaml -ErrorAction Stop
    $script:ScriptsDir = Join-Path $PSScriptRoot '..' '..' '..'
    $script:BuilderPath = (Resolve-Path (Join-Path $ScriptsDir 'Build-ReferenceReport.ps1')).Path
    $script:PwshPath = (Get-Command pwsh).Source
    # What the YAML reader makes of a -P pair: Quarto splits the argument at the first ':' or
    # '=' and reads only what follows as YAML (parseMetadataFlagValue() in quarto-cli's
    # src/command/render/flags.ts); parsing the value half the same way is what the render
    # receives, which is how the Boolean sites below pin the YAML type rather than the spelling.
    # The return is the read value itself, or $null for a pair whose text Quarto would drop;
    # the read-back in QuartoParamQuoting.Tests.ps1 is a different closure returning an object
    # with a Dropped flag, and the call sites of each follow that closure's shape.
    $script:ReadQuartoParamValue = {
        param([string]$Pair)
        $match = [regex]::Match($Pair, '^([^=:]+)[=:](.*)$')
        if (-not $match.Success) { return $null }
        ConvertFrom-Yaml $match.Groups[2].Value
    }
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
    $script:InvokeBuilder = {
        param($StubsDir, $QuartoLog, $RscriptLog, $DatasetForRscript, $Arguments)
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
            if ($DatasetForRscript) { ${env:NEOIPC_FAKE_RSCRIPT_DATASET} = $DatasetForRscript }
            else { [Environment]::SetEnvironmentVariable('NEOIPC_FAKE_RSCRIPT_DATASET', [NullString]::Value, 'Process') }
            $stdout = & $PwshPath -NoProfile -NonInteractive -File $BuilderPath @Arguments 2>&1
            [pscustomobject]@{
                Exit  = $LASTEXITCODE
                Lines = @($stdout | ForEach-Object { "$_" })
            }
        }
        finally {
            $env:PATH = $savedPath
            $restore = @{ NEOIPC_FAKE_QUARTO_LOG = $savedQuartoLog; NEOIPC_FAKE_RSCRIPT_LOG = $savedRscriptLog; NEOIPC_FAKE_RSCRIPT_DATASET = $savedDataset; NEOIPC_FAKE_RSCRIPT_REAL = $savedRealRscript }
            foreach ($name in $restore.Keys) {
                if ($null -eq $restore[$name]) { [Environment]::SetEnvironmentVariable($name, [NullString]::Value, 'Process') }
                else { [Environment]::SetEnvironmentVariable($name, $restore[$name], 'Process') }
            }
        }
    }

    # A call the native -File argument list cannot express, like -OutputLocales with more
    # than one value: -File binds its arguments one token at a time, so an array value
    # cannot cross — a comma token arrives as one string, a second bare token is taken as
    # positional, and repeating the parameter name is refused. The runner script carries
    # the call as PowerShell code, so every argument binds as if typed. Same stub PATH
    # and fake-* environment as $InvokeBuilder, same return shape.
    $script:InvokeBuilderScript = {
        param($StubsDir, $QuartoLog, $RscriptLog, $DatasetForRscript, $RunnerText)
        $runnerPath = Join-Path $StubsDir 'runner.ps1'
        [System.IO.File]::WriteAllText($runnerPath, $RunnerText, (New-Object System.Text.UTF8Encoding $false))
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
            if ($DatasetForRscript) { ${env:NEOIPC_FAKE_RSCRIPT_DATASET} = $DatasetForRscript }
            else { [Environment]::SetEnvironmentVariable('NEOIPC_FAKE_RSCRIPT_DATASET', [NullString]::Value, 'Process') }
            $stdout = & $PwshPath -NoProfile -NonInteractive -File $runnerPath 2>&1
            [pscustomobject]@{
                Exit  = $LASTEXITCODE
                Lines = @($stdout | ForEach-Object { "$_" })
            }
        }
        finally {
            $env:PATH = $savedPath
            $restore = @{ NEOIPC_FAKE_QUARTO_LOG = $savedQuartoLog; NEOIPC_FAKE_RSCRIPT_LOG = $savedRscriptLog; NEOIPC_FAKE_RSCRIPT_DATASET = $savedDataset; NEOIPC_FAKE_RSCRIPT_REAL = $savedRealRscript }
            foreach ($name in $restore.Keys) {
                if ($null -eq $restore[$name]) { [Environment]::SetEnvironmentVariable($name, [NullString]::Value, 'Process') }
                else { [Environment]::SetEnvironmentVariable($name, $restore[$name], 'Process') }
            }
        }
    }

    # A path or word quoted for the runner script's PowerShell code.
    $script:Quote = { param($s) "'" + ($s -replace "'", "''") + "'" }

    # An operator's decline of a ShouldProcess ask exists only where the choice
    # prompt can be answered, and no child pwsh here can hold one: with a console
    # the prompt waits for a keystroke forever, and a -NonInteractive host throws
    # in Read and Prompt instead of answering. A runspace given a host whose
    # PromptForChoice answers stands in for the operator without a console. The
    # choice labels are localized, so the answer takes the No of the choice set by
    # position — index 2 of the five-choice set (Yes, Yes to All, No, No to All,
    # Suspend) observed at this builder's prompts; the two- and four-choice shapes
    # are mapped in case one appears; a shape beyond these is recorded rather than
    # guessed at.
    Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Collections.ObjectModel;
using System.Globalization;
using System.Linq;
using System.Management.Automation;
using System.Management.Automation.Host;
using System.Security;
public sealed class PromptChoiceAnswerUI : PSHostUserInterface {
    public readonly List<string> Prompts = new List<string>();
    public readonly List<string> DeclineContains = new List<string>();
    public override PSHostRawUserInterface RawUI => null;
    public override string ReadLine() => "";
    public override SecureString ReadLineAsSecureString() => new SecureString();
    public override void Write(string value) { }
    public override void Write(ConsoleColor f, ConsoleColor b, string value) { }
    public override void WriteLine(string value) { }
    public override void WriteErrorLine(string value) { }
    public override void WriteDebugLine(string message) { }
    public override void WriteProgress(long sourceId, ProgressRecord record) { }
    public override void WriteVerboseLine(string message) { }
    public override void WriteWarningLine(string message) { }
    public override Dictionary<string, PSObject> Prompt(string caption, string message, Collection<FieldDescription> descriptions) => throw new NotSupportedException();
    public override PSCredential PromptForCredential(string c, string m, string u, string t) => throw new NotSupportedException();
    public override PSCredential PromptForCredential(string c, string m, string u, string t, PSCredentialTypes a, PSCredentialUIOptions o) => throw new NotSupportedException();
    public override int PromptForChoice(string caption, string message, Collection<ChoiceDescription> choices, int defaultChoice) {
        bool decline = message != null && DeclineContains.Any(d => message.Contains(d, StringComparison.Ordinal));
        int choice;
        string answer;
        if (decline) {
            switch (choices.Count) {
                case 2: choice = 1; answer = "no"; break;
                case 4: choice = 1; answer = "no"; break;
                case 5: choice = 2; answer = "no"; break;
                default: choice = defaultChoice; answer = "unshaped"; break;
            }
        } else {
            choice = 0;
            answer = "yes";
        }
        Prompts.Add(answer + " msg: " + (message ?? "").Replace("\r", " ").Replace("\n", " | "));
        return choice;
    }
}
public sealed class PromptChoiceAnswerHost : PSHost {
    private readonly Guid id = Guid.NewGuid();
    public readonly PromptChoiceAnswerUI AnswerUserInterface = new PromptChoiceAnswerUI();
    public override string Name => "PromptChoiceAnswerHost";
    public override Version Version => new Version(1, 0);
    public override Guid InstanceId => id;
    public override PSHostUserInterface UI => AnswerUserInterface;
    public override CultureInfo CurrentCulture => CultureInfo.InvariantCulture;
    public override CultureInfo CurrentUICulture => CultureInfo.InvariantCulture;
    public override void SetShouldExit(int exitCode) { }
    public override void EnterNestedPrompt() => throw new NotSupportedException();
    public override void ExitNestedPrompt() => throw new NotSupportedException();
    public override void NotifyBeginApplication() { }
    public override void NotifyEndApplication() { }
}
'@

    # Runs the builder in a runspace of that host — same stub PATH and fake-*
    # environment as $InvokeBuilder — answering no at every prompt whose message
    # carries one of $DeclineContains and yes at every other ask. Returns what the
    # operator saw: the thrown error, the error and warning streams, and the
    # prompt records.
    $script:InvokeBuilderAnsweredHost = {
        param($StubsDir, $QuartoLog, $RscriptLog, $DatasetForRscript, $CallText, $DeclineContains)
        $savedPath = $env:PATH
        $savedQuartoLog = ${env:NEOIPC_FAKE_QUARTO_LOG}
        $savedRscriptLog = ${env:NEOIPC_FAKE_RSCRIPT_LOG}
        $savedDataset = ${env:NEOIPC_FAKE_RSCRIPT_DATASET}
        $savedRealRscript = ${env:NEOIPC_FAKE_RSCRIPT_REAL}
        $h = [PromptChoiceAnswerHost]::new()
        foreach ($needle in $DeclineContains) { $h.AnswerUserInterface.DeclineContains.Add($needle) }
        $rs = [System.Management.Automation.Runspaces.RunspaceFactory]::CreateRunspace($h)
        $rs.Open()
        $ps = $null
        try {
            $env:PATH = "$StubsDir$([System.IO.Path]::PathSeparator)$savedPath"
            ${env:NEOIPC_FAKE_QUARTO_LOG} = $QuartoLog
            ${env:NEOIPC_FAKE_RSCRIPT_LOG} = $RscriptLog
            ${env:NEOIPC_FAKE_RSCRIPT_REAL} = $RealRscript
            if ($DatasetForRscript) { ${env:NEOIPC_FAKE_RSCRIPT_DATASET} = $DatasetForRscript }
            else { [Environment]::SetEnvironmentVariable('NEOIPC_FAKE_RSCRIPT_DATASET', [NullString]::Value, 'Process') }
            $ps = [powershell]::Create()
            $ps.Runspace = $rs
            $null = $ps.AddScript($CallText)
            $thrown = $null
            try { $null = $ps.Invoke() } catch { $thrown = $_.Exception.Message }
            [pscustomobject]@{
                Thrown   = $thrown
                Errors   = @($ps.Streams.Error | ForEach-Object { "$_" })
                Warnings = @($ps.Streams.Warning | ForEach-Object { $_.Message })
                Prompts  = @($h.AnswerUserInterface.Prompts)
            }
        }
        finally {
            if ($ps) { $ps.Dispose() }
            $rs.Dispose()
            $env:PATH = $savedPath
            $restore = @{ NEOIPC_FAKE_QUARTO_LOG = $savedQuartoLog; NEOIPC_FAKE_RSCRIPT_LOG = $savedRscriptLog; NEOIPC_FAKE_RSCRIPT_DATASET = $savedDataset; NEOIPC_FAKE_RSCRIPT_REAL = $savedRealRscript }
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

    # The --metadata argument pairs a stubbed quarto recorded, as 'key:value' strings.
    $script:QuartoMetadata = {
        param($QuartoLog)
        if (-not (Test-Path -LiteralPath $QuartoLog)) { return @() }
        $lines = Get-Content -LiteralPath $QuartoLog
        for ($i = 0; $i -lt $lines.Count - 1; $i++) {
            if ($lines[$i] -eq '--metadata') { $lines[$i + 1] }
        }
    }

    # The --metadata-file argument paths a stubbed quarto recorded, one per render.
    $script:QuartoMetadataFiles = {
        param($QuartoLog)
        if (-not (Test-Path -LiteralPath $QuartoLog)) { return @() }
        $lines = Get-Content -LiteralPath $QuartoLog
        for ($i = 0; $i -lt $lines.Count - 1; $i++) {
            if ($lines[$i] -eq '--metadata-file') { $lines[$i + 1] }
        }
    }

    # The citation title the builder forwards, read from the English Quarto profile the default
    # locale renders with: the same source the builder reads, so the tests check the forwarding
    # itself, not a hard-coded title a profile edit would move.
    $profilePath = Join-Path $PSScriptRoot '..' '..' '..' '..' 'reports/Reference-Report/_quarto-en.yml'
    $script:QuartoProfileTitle = (Get-Content -LiteralPath $profilePath -Raw | ConvertFrom-Yaml)['title']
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

Describe 'The builder edition surface: render decisions' -Skip:(-not $script:RscriptAvailable) {
    BeforeAll {
        $script:StubsDir = Join-Path $TestDrive 'stubs'
        New-Item -ItemType Directory -Path $StubsDir | Out-Null
        @'
#!/usr/bin/env pwsh
#Requires -Version 7.6
Add-Content -LiteralPath ${env:NEOIPC_FAKE_QUARTO_LOG} -Value $args
# A fallback title reaches Quarto in a file that exists only during the render, so
# the stub copies it beside the log for the tests to read.
$metaIndex = [Array]::IndexOf($args, '--metadata-file')
if ($metaIndex -ge 0 -and $metaIndex + 1 -lt $args.Count) {
    Copy-Item -LiteralPath $args[$metaIndex + 1] -Destination "${env:NEOIPC_FAKE_QUARTO_LOG}.metafile" -Force
}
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
            $params | Should -Contain 'includeMethodsTexts:false'
            $params | Should -Contain 'includeConfidenceIntervals:''none'''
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
            @($params | Where-Object { $_ -like 'includeConfidenceIntervals:*' }) | Should -BeExactly 'includeConfidenceIntervals:''pooled'''
        }

        It 'still applies the preset parameters nobody overrode' {
            $params = & $QuartoParams $QuartoLog
            # The exact wire text and the type it reads as: the quoting of a Boolean is a
            # contract with the render, and a pair that came out quoted would arrive as the
            # string "False", which is not false.
            $pair = @($params | Where-Object { $_ -clike 'includeMethodsTexts:*' })
            $pair | Should -HaveCount 1
            $pair[0] | Should -BeExactly 'includeMethodsTexts:false'
            (& $ReadQuartoParamValue $pair[0]) | Should -BeOfType ([bool])
            (& $ReadQuartoParamValue $pair[0]) | Should -BeFalse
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
            # The lifted preset must reach the render as an unquoted true: the exact wire text
            # pins what Quarto receives, the typed read-back what it reads.
            $pair = @($params | Where-Object { $_ -clike 'includeIntroductionTexts:*' })
            $pair | Should -HaveCount 1
            $pair[0] | Should -BeExactly 'includeIntroductionTexts:true'
            (& $ReadQuartoParamValue $pair[0]) | Should -BeOfType ([bool])
            (& $ReadQuartoParamValue $pair[0]) | Should -BeTrue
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
                Should -BeExactly 'infectiousAgentRows:''ontology'''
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
                Should -BeExactly 'includeConfidenceIntervals:''all'''
        }
    }

    Context 'An element override forces the surgical-site infection rate table' {
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog -ErrorAction SilentlyContinue
            $script:Out = Join-Path $TestDrive 'out-ssi-element'
            $script:Result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $null @(
                '-DataFile', $Dataset5, '-OutputDir', $Out, '-EnableElements', 'SurgicalSiteInfectionRates'
            )
        }

        It 'hands the render the visibility flag the table file reads' {
            $Result.Exit | Should -Be 0
            $params = & $QuartoParams $QuartoLog
            @($params | Where-Object { $_ -like 'includeSsiRateTable:*' }) | Should -BeExactly 'includeSsiRateTable:true'
        }
    }

    Context 'Disabling the Surgery element hides both surgery tables' {
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog -ErrorAction SilentlyContinue
            $script:Out = Join-Path $TestDrive 'out-surgery-off'
            $script:Result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $null @(
                '-DataFile', $Dataset5, '-OutputDir', $Out, '-DisableElements', 'Surgery'
            )
        }

        It 'turns off the procedure-rates table' {
            $params = & $QuartoParams $QuartoLog
            @($params | Where-Object { $_ -like 'includeSurgicalProcedureRateTable:*' }) |
                Should -BeExactly 'includeSurgicalProcedureRateTable:false'
        }

        It 'turns off the surgical-site infection rate table with it' {
            $params = & $QuartoParams $QuartoLog
            @($params | Where-Object { $_ -like 'includeSsiRateTable:*' }) | Should -BeExactly 'includeSsiRateTable:false'
        }
    }

    Context 'The groups-and-strata switch reaches the render' {
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog -ErrorAction SilentlyContinue
            $script:Out = Join-Path $TestDrive 'out-ssi-columns'
            $script:Result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $null @(
                '-DataFile', $Dataset5, '-OutputDir', $Out, '-IncludeSsiRateGroupsAndStrata'
            )
        }

        It 'lifts the table default of hiding them' {
            $Result.Exit | Should -Be 0
            $params = & $QuartoParams $QuartoLog
            @($params | Where-Object { $_ -like 'includeSsiRateGroupsAndStrata:*' }) |
                Should -BeExactly 'includeSsiRateGroupsAndStrata:true'
        }
    }

    Context 'The groups-and-strata switch given false stands' {
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog -ErrorAction SilentlyContinue
            $script:Out = Join-Path $TestDrive 'out-ssi-columns-false'
            $script:Result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $null @(
                '-DataFile', $Dataset5, '-OutputDir', $Out, '-IncludeSsiRateGroupsAndStrata:$false'
            )
        }

        It 'names the hide and does not stay silent on the parameter' {
            # The switch's bound value belongs in the call either way, as with
            # -HideIntroductionTexts: naming the switch false must hand the render a false
            # and win over any preset's value, not stay silent and let one stand.
            $Result.Exit | Should -Be 0
            $params = & $QuartoParams $QuartoLog
            @($params | Where-Object { $_ -like 'includeSsiRateGroupsAndStrata:*' }) |
                Should -BeExactly 'includeSsiRateGroupsAndStrata:false'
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
            # The host writes the warning as its own prefix beside the body;
            # the body carries our text, so the match reads the body.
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

    Context 'A build of the <Format> format' -ForEach @(
        @{ Format = 'html'; Embeds = $true }
        @{ Format = 'pdf'; Embeds = $false }
        @{ Format = 'docx'; Embeds = $false }
    ) {
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog -ErrorAction SilentlyContinue
            $script:Out = Join-Path $TestDrive "out-format-$Format"
            $script:Result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $null @(
                '-DataFile', $Dataset5, '-OutputDir', $Out, '-OutputFormats', $Format
            )
        }

        It 'asks Quarto to embed the figures: <Embeds>' {
            # Quarto writes the figures of every HTML report rendered from one .qmd to files of the
            # same names, so without this a report shows the figures of the one rendered after it.
            $Result.Exit | Should -Be 0
            $words = @(Get-Content -LiteralPath $QuartoLog)
            $words[$words.IndexOf('--to') + 1] | Should -BeExactly $Format
            $words -ccontains '--embed-resources' | Should -Be $Embeds
        }
    }

    Context 'The citation title and DOI reach the render' {
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog -ErrorAction SilentlyContinue
            $script:Out = Join-Path $TestDrive 'out-citation'
            $script:Result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $null @(
                '-DataFile', $Dataset5, '-OutputDir', $Out, '-CitationDoi', '10.5281/neoipc.1234567',
                '-CitationEdition', 'December 2026'
            )
        }

        It 'forwards the DOI the edition reserved for its release render' {
            $params = & $QuartoParams $QuartoLog
            @($params | Where-Object { $_ -like 'citationDoi:*' }) |
                Should -BeExactly 'citationDoi:''10.5281/neoipc.1234567'''
        }

        It 'forwards the edition label the release names the edition by' {
            $params = & $QuartoParams $QuartoLog
            @($params | Where-Object { $_ -like 'citationEdition:*' }) |
                Should -BeExactly 'citationEdition:''December 2026'''
        }

        It 'forwards the title the render''s own Quarto profile carries' {
            # The citation names the report by the title of the profile this render uses; no
            # documented route reaches a profile's merged front matter from an R chunk, so the
            # build reads it and hands it down.
            $params = & $QuartoParams $QuartoLog
            @($params | Where-Object { $_ -like 'citationTitle:*' }) |
                Should -BeExactly ('citationTitle:''' + $QuartoProfileTitle + '''')
        }
    }

    Context 'A -P value carrying a colon and a space reaches the render whole' {
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog -ErrorAction SilentlyContinue
            $script:Out = Join-Path $TestDrive 'out-citation-colon'
            $script:ColonDoi = '10.5281/neoipc.2026: release edition'
            $script:Result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $null @(
                '-DataFile', $Dataset5, '-OutputDir', $Out, '-CitationDoi', $ColonDoi
            )
        }

        It 'forwards the DOI so that Quarto''s YAML parse reads the whole string' {
            # Quarto hands a -P value to its YAML parser: a bare "10.5281/neoipc.2026: release
            # edition" arrives as a mapping, not the DOI, and the render's guard then drops the
            # citation without a message. The forwarded value must therefore parse back to the
            # string the caller gave.
            $params = & $QuartoParams $QuartoLog
            $line = @($params | Where-Object { $_ -like 'citationDoi:*' })
            $line.Count | Should -Be 1
            $value = $line[0].Substring('citationDoi:'.Length)
            (ConvertFrom-Yaml $value) | Should -BeExactly $ColonDoi
        }
    }

    Context 'A -P value carrying a space and a hash reaches the render whole' {
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog -ErrorAction SilentlyContinue
            $script:Out = Join-Path $TestDrive 'out-citation-hash'
            $script:HashDoi = '10.5281/neoipc.2026 #release'
            $script:Result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $null @(
                '-DataFile', $Dataset5, '-OutputDir', $Out, '-CitationDoi', $HashDoi
            )
        }

        It 'forwards the DOI so that Quarto''s YAML parse keeps the part after " #"' {
            # A YAML plain scalar ends at " #", so a bare value carrying one reaches the
            # render cut short. The build hands it as a single-quoted scalar, where every
            # character but the quote itself reaches the render as given.
            $params = & $QuartoParams $QuartoLog
            $line = @($params | Where-Object { $_ -like 'citationDoi:*' })
            $line.Count | Should -Be 1
            $value = $line[0].Substring('citationDoi:'.Length)
            (ConvertFrom-Yaml $value) | Should -BeExactly $HashDoi
        }
    }

    Context 'A locale whose Quarto profile po4a never wrote falls back to the English title' -Skip:(
        # The fallback's premise is the profile's absence; a machine where po4a has since
        # written it has nothing to fall back from.
        (Test-Path (Join-Path $PSScriptRoot '..' '..' '..' '..' 'reports/Reference-Report/_quarto-el.yml'))
    ) {
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath "$QuartoLog.metafile" -ErrorAction SilentlyContinue
            $script:Out = Join-Path $TestDrive 'out-elprofile'
            $script:Result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $null @(
                '-DataFile', $Dataset5, '-OutputDir', $Out, '-OutputLocales', 'el'
            )
        }

        It 'warns naming the missing profile and the locale instead of refusing the build' {
            # The match reads the body, not the host's prefix. The name is the
            # file the builder looked for, language part without
            # territory, so the warning carries it beside the requested locale.
            @($Result.Lines | Where-Object {
                $_ -match 'language profile ._quarto-el\.yml. for locale .el. does not exist'
            }) | Should -Not -BeNullOrEmpty
        }

        It 'names the document title beside the citation in that warning' {
            # The fallback's labels must match what the render holds: the warning
            # promises the English title, and the render then carries one.
            @($Result.Lines | Where-Object {
                $_ -match 'does not exist, so its document title and its citation take the English profile'
            }) | Should -Not -BeNullOrEmpty
        }

        It 'renders with the English profile title as the citation title' {
            $Result.Exit | Should -Be 0
            $params = & $QuartoParams $QuartoLog
            @($params | Where-Object { $_ -like 'citationTitle:*' }) |
                Should -BeExactly ('citationTitle:''' + $QuartoProfileTitle + '''')
            @((Get-Content -LiteralPath $QuartoLog) | Where-Object { $_ -eq 'Reference-Report.el.qmd' }) |
                Should -Not -BeNullOrEmpty -Because 'the Greek render itself must have run'
        }

        It 'hands the render the English profile title in a metadata file of its own' {
            # The document title lives only in the profile this locale has no file
            # for, and Quarto skips a --profile whose file is absent without a word,
            # so a fallback render handed no title prints without one. A --metadata
            # pair would not carry it either: Quarto hands a metadata name it does
            # not consume itself to pandoc raw and keeps it out of its own metadata,
            # which the HTML page title is built from. A metadata file joins that
            # metadata the way a profile's own title: entry does, so the page title,
            # the title block, and the PDF title all come out as the English render's.
            $paths = @(& $QuartoMetadataFiles $QuartoLog | Select-Object -Unique)
            $paths.Count | Should -Be 1 -Because 'the fallback render must be handed its document title in a metadata file'
            [System.IO.Path]::IsPathRooted($paths[0]) | Should -BeTrue -Because 'the render runs in the report directory, so the path must not depend on it'
        }

        It 'writes the title into the metadata file with LF endings and no byte-order mark' {
            # The stub copies the file it was handed; ConvertTo-Yaml ends its lines
            # with CRLF on Windows, and every text writer here is LF, UTF-8 without
            # a mark, so both are asserted on what Quarto read.
            $metaCopy = "$QuartoLog.metafile"
            Test-Path -LiteralPath $metaCopy | Should -BeTrue -Because 'the fallback render must have been handed a file to read'
            $bytes = [System.IO.File]::ReadAllBytes($metaCopy)
            ($bytes.Length -ge 3 -and $bytes[0] -eq 239 -and $bytes[1] -eq 187 -and $bytes[2] -eq 191) |
                Should -BeFalse -Because 'a byte-order mark hides a character from every reader of the file'
            @($bytes | Where-Object { $_ -eq 13 }).Count | Should -Be 0 -Because 'the file is written on a platform whose writers end lines with CRLF'
            $written = (Get-Content -LiteralPath $metaCopy -Raw | ConvertFrom-Yaml)['title']
            $written | Should -BeExactly $QuartoProfileTitle
        }

        It 'removes the title metadata file once the renders returned' {
            # The file is render scaffolding, not a build output: what the build
            # directory keeps is what the build delivered.
            $paths = @(& $QuartoMetadataFiles $QuartoLog | Select-Object -Unique)
            $paths.Count | Should -Be 1 -Because 'the removal is asserted on the path the render was handed'
            foreach ($path in $paths) {
                Test-Path -LiteralPath $path | Should -BeFalse
            }
        }
    }

    Context '-WhatIf with a locale whose Quarto profile po4a never wrote' -Skip:(
        # The fallback's premise is the profile's absence; a machine where po4a has since
        # written it has nothing to fall back from.
        (Test-Path (Join-Path $PSScriptRoot '..' '..' '..' '..' 'reports/Reference-Report/_quarto-el.yml'))
    ) {
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog -ErrorAction SilentlyContinue
            $script:Out = Join-Path $TestDrive 'out-elwhatif'
            $script:Result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $null @(
                '-DataFile', $Dataset5, '-OutputDir', $Out, '-OutputLocales', 'el', '-WhatIf'
            )
        }

        It 'previews without throwing and renders nothing' {
            # The citation title's profile read runs before ShouldProcess, so it may read
            # and warn but must not throw: a preview asked for nothing but the preview.
            $Result.Exit | Should -Be 0
            Test-Path -LiteralPath $QuartoLog | Should -BeFalse
        }

        It 'does not warn about skipping the render' {
            # The builder skips a fallback render when the write of its title metadata
            # file was declined, so it never prints without a document title. Under
            # -WhatIf every write is declined and nothing renders anyway, so the same
            # decline must not read to the operator as a skipped render.
            @($Result.Lines | Where-Object { $_ -match 'Skipping the render' }) | Should -BeNullOrEmpty
        }
    }

    Context '-WhatIf with two locales whose Quarto profiles po4a never wrote' -Skip:(
        # The title file serves every fallback locale of a build, so the ask and its
        # preview must appear once however many locales take the fallback; the premise
        # again is these two profiles' absence.
        (Test-Path (Join-Path $PSScriptRoot '..' '..' '..' '..' 'reports/Reference-Report/_quarto-el.yml')) -or
        (Test-Path (Join-Path $PSScriptRoot '..' '..' '..' '..' 'reports/Reference-Report/_quarto-et.yml'))
    ) {
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog -ErrorAction SilentlyContinue
            $script:Out = Join-Path $TestDrive 'out-elwhatif2'
            # The two locales ride through $InvokeBuilderScript: -OutputLocales with more
            # than one value cannot cross a native -File argument list.
            $script:Result = & $InvokeBuilderScript $StubsDir $QuartoLog $RscriptLog $null (
                "& $(& $Quote $BuilderPath) -DataFile $(& $Quote $Dataset5) -OutputDir $(& $Quote $Out) -OutputLocales @('el', 'et') -WhatIf`nexit `$LASTEXITCODE"
            )
        }

        It 'previews the title metadata file''s write once for the whole build' {
            # Both locales take the same English title, so one file serves the build.
            # The decision whether to write it is asked once: a second preview line
            # would mean a second prompt in the interactive build this previews.
            # The preview sentence itself is localized (a German host prints
            # 'Der Vorgang „Write“ wird für das Ziel … ausgeführt'), while the
            # operation and the target are strings this script hands
            # ShouldProcess and stand verbatim in every language — count the lines
            # carrying both, which is what the count of asks is read from.
            $Result.Exit | Should -Be 0
            @($Result.Lines | Where-Object {
                $_ -like '*Write*the render title metadata file*'
            }).Count | Should -Be 1
        }
    }

    Context 'A build of a fallback locale under -Confirm, with the prompts answered by a host' -Skip:(
        # The premise is the fallback locale's absent profile, as in the -WhatIf
        # contexts: only that locale's ask is the decline this build drives.
        (Test-Path (Join-Path $PSScriptRoot '..' '..' '..' '..' 'reports/Reference-Report/_quarto-el.yml'))
    ) {
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog -ErrorAction SilentlyContinue
            $script:Out = Join-Path $TestDrive 'out-elconfirm'
            $script:Result = & $InvokeBuilderAnsweredHost $StubsDir $QuartoLog $RscriptLog $null (
                "& $(& $Quote $BuilderPath) -DataFile $(& $Quote $Dataset5) -OutputDir $(& $Quote $Out) -OutputLocales el -Confirm -JsonReport"
            ) @('the render title metadata file')
            $script:Report = & $ReadBuildReport $Out
        }

        It 'answers no to the title metadata ask alone' {
            $Result.Thrown | Should -BeNullOrEmpty
            $title = @($Result.Prompts | Where-Object { $_ -like '*the render title metadata file*' })
            $title.Count | Should -Be 1 -Because 'the write is asked once, and the no must name that one ask'
            $title[0] | Should -BeLike 'no msg:*'
            @($Result.Prompts | Where-Object { $_ -notin $title -and $_ -notlike 'yes msg:*' }).Count | Should -Be 0 -Because 'every other ask — the output directory creation included — is answered yes'
            @($Result.Prompts | Where-Object { $_ -like 'unshaped*' }).Count | Should -Be 0 -Because 'the host met only the choice shapes whose No position is known'
        }

        It 'warns that the render is skipped and completes the build' {
            @($Result.Warnings | Where-Object { $_ -like "Skipping the render for locale 'el'*" }).Count | Should -Be 1
            $Result.Errors | Should -BeNullOrEmpty
            $Report.status | Should -BeExactly 'success' -Because 'a declined locale is a decision, not a failed build'
        }

        It 'records the declined locale and its reason in the build report' {
            # The field answers which requested locales got no file and why; the
            # console warning is gone once the terminal is, and a scheduled build's
            # reader has only this file. The key is read for its own sake: without
            # it the count below would stand on one null element, not on an entry.
            $Report.PSObject.Properties.Name | Should -Contain 'skippedLocales'
            @($Report.skippedLocales).Count | Should -Be 1 -Because 'the operator declined the only locale this build asked for'
            $Report.skippedLocales[0].locale | Should -BeExactly 'el'
            $Report.skippedLocales[0].format | Should -BeExactly '' -Because 'a declined title write stands for every format of the locale, so its entry names none'
            $Report.skippedLocales[0].reason | Should -BeExactly 'the render title metadata file was not written, so the report would print without its document title'
        }

        It 'renders nothing for the declined locale' {
            Test-Path -LiteralPath $QuartoLog | Should -BeFalse -Because 'the decline skips the locale before Quarto is ever called'
        }
    }

    Context 'A build under -Confirm with the render prompt declined' {
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog -ErrorAction SilentlyContinue
            $script:Out = Join-Path $TestDrive 'out-renderdecline'
            # 'en' owns its Quarto profile, so no title ask comes into this build and
            # the render prompt is the only ask of its own it can decline; the decline
            # names the render's own action words, which ShouldProcess shows verbatim
            # whatever language the host answers in.
            $script:Result = & $InvokeBuilderAnsweredHost $StubsDir $QuartoLog $RscriptLog $null (
                "& $(& $Quote $BuilderPath) -DataFile $(& $Quote $Dataset5) -OutputDir $(& $Quote $Out) -OutputLocales en -Confirm -JsonReport"
            ) @('Render pdf for')
            $script:Report = & $ReadBuildReport $Out
        }

        It 'answers no to the render ask alone' {
            $Result.Thrown | Should -BeNullOrEmpty
            $render = @($Result.Prompts | Where-Object { $_ -like '*Render pdf for*' })
            $render.Count | Should -Be 1 -Because 'the default build renders the one format of the one locale it asked for'
            $render[0] | Should -BeLike 'no msg:*'
            @($Result.Prompts | Where-Object { $_ -notin $render -and $_ -notlike 'yes msg:*' }).Count | Should -Be 0 -Because 'every other ask — the output directory creation included — is answered yes'
            @($Result.Prompts | Where-Object { $_ -like 'unshaped*' }).Count | Should -Be 0 -Because 'the host met only the choice shapes whose No position is known'
        }

        It 'records the declined render and its reason in the build report' {
            # A declined render leaves no file exactly as a declined title write does,
            # and the reader of a scheduled build sees only this file: the decline
            # is what fills the field for it.
            $Report.PSObject.Properties.Name | Should -Contain 'skippedLocales'
            @($Report.skippedLocales).Count | Should -Be 1 -Because 'the operator declined the only render this build asked for'
            $Report.skippedLocales[0].locale | Should -BeExactly 'en'
            $Report.skippedLocales[0].format | Should -BeExactly 'pdf' -Because 'a declined render stands for the one format the entry records'
            $Report.skippedLocales[0].reason | Should -BeExactly 'the pdf render was declined at the prompt, so no file was written'
        }

        It 'completes the build without the declined render' {
            Test-Path -LiteralPath $QuartoLog | Should -BeFalse -Because 'the decline skips the render before Quarto is ever called'
            $Result.Errors | Should -BeNullOrEmpty
            $Report.status | Should -BeExactly 'success' -Because 'a render the operator declined is a decision, not a failed build'
        }
    }

    Context 'A -WhatIf build of a locale owning its Quarto profile' {
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog -ErrorAction SilentlyContinue
            $script:Out = Join-Path $TestDrive 'out-whatif-en'
            # The build report writer gates no write of its own, so the preview's
            # report stands and the field is observable here: what the preview
            # declines is its manner, not a skipped render.
            $script:Result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $null @(
                '-DataFile', $Dataset5, '-OutputDir', $Out, '-OutputLocales', 'en', '-WhatIf', '-JsonReport'
            )
            $script:Report = & $ReadBuildReport $Out
        }

        It 'records no skipped render for the preview' {
            $Result.Exit | Should -Be 0
            $Report.PSObject.Properties.Name | Should -Contain 'skippedLocales'
            @($Report.skippedLocales).Count | Should -Be 0 -Because 'the preview declines every write and render as its own manner, which is no skip to record'
        }
    }

    Context 'A build of a fallback locale and a locale whose Quarto profile exists' -Skip:(
        # The pin is on which render is handed the title file; its premise is the
        # fallback locale's profile being the absent one, as on every checkout where
        # po4a has not written it.
        (Test-Path (Join-Path $PSScriptRoot '..' '..' '..' '..' 'reports/Reference-Report/_quarto-et.yml'))
    ) {
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath "$QuartoLog.metafile" -ErrorAction SilentlyContinue
            $script:Out = Join-Path $TestDrive 'out-mixedlocales'
            # As in the two-locale -WhatIf context: the array parameter needs the runner
            # script, and the et locale renders first so the file is already written when
            # the English render comes round.
            $script:Result = & $InvokeBuilderScript $StubsDir $QuartoLog $RscriptLog $null (
                "& $(& $Quote $BuilderPath) -DataFile $(& $Quote $Dataset5) -OutputDir $(& $Quote $Out) -OutputLocales @('et', 'en')`nexit `$LASTEXITCODE"
            )
        }

        It 'hands the title metadata file to the fallback render and not to the locale with its own profile' {
            # The title file stands in for the title the absent profile would have
            # carried; the locale whose profile exists takes its title from that file,
            # where its translators maintain it, and a builder-supplied title would
            # override profile edits. The per-locale gate matters once the file
            # exists for the build: the English render comes round with the path
            # already set and must still not be handed it.
            $Result.Exit | Should -Be 0
            $lines = @(Get-Content -LiteralPath $QuartoLog)
            $renderStarts = 0..($lines.Count - 1) | Where-Object { $lines[$_] -eq 'render' }
            $renderStarts.Count | Should -Be 2 -Because 'one render per locale'
            $firstChunk = $lines[$renderStarts[0]..($renderStarts[1] - 1)]
            $secondChunk = $lines[$renderStarts[1]..($lines.Count - 1)]
            ($firstChunk -contains 'Reference-Report.et.qmd') | Should -BeTrue -Because 'the fallback locale renders first'
            ($secondChunk -contains 'Reference-Report.qmd') | Should -BeTrue -Because 'the English locale renders the base entry point, the only locale without a wrapper of its own'
            ($firstChunk -contains '--metadata-file') | Should -BeTrue
            ($secondChunk -contains '--metadata-file') | Should -BeFalse -Because 'the English profile carries its own title'
            @(& $QuartoMetadataFiles $QuartoLog | Select-Object -Unique).Count | Should -Be 1 -Because 'this build writes one title file in total, for its one fallback locale'
        }
    }

    Context 'A render without a DOI omits only the DOI' {
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog -ErrorAction SilentlyContinue
            $script:Out = Join-Path $TestDrive 'out-nodoi'
            $script:Result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $null @(
                '-DataFile', $Dataset5, '-OutputDir', $Out
            )
        }

        It 'forwards the title it was given and omits only the DOI' {
            $params = & $QuartoParams $QuartoLog
            @($params | Where-Object { $_ -like 'citationTitle:*' }) |
                Should -BeExactly ('citationTitle:''' + $QuartoProfileTitle + '''')
            @($params | Where-Object { $_ -like 'citationDoi:*' }).Count | Should -Be 0 -Because (
                'a test render has no reserved DOI, so the citation must print without the DOI ' +
                'clause rather than with an empty one')
            @($params | Where-Object { $_ -like 'citationEdition:*' }).Count | Should -Be 0 -Because (
                'a build that names no edition must hand the render no edition label')
        }

        It 'hands no title metadata to a render whose own profile carries the title' {
            $metadata = & $QuartoMetadata $QuartoLog
            @($metadata | Where-Object { $_ -like 'title:*' }).Count | Should -Be 0 -Because (
                'a locale with its own profile takes the document title from that ' +
                'profile, and a builder-supplied title would override profile edits')
            @(& $QuartoMetadataFiles $QuartoLog).Count | Should -Be 0 -Because 'the metadata file is the fallback route alone'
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

        It 'carries the skipped-locale field empty when the build skipped nothing' {
            # The field answers which requested locales got no file and why on
            # every Reference build, so a build that dropped none says so with an
            # empty array: a reader finding no key at all cannot tell a build that
            # skipped nothing from a report written before the field existed.
            $report = & $ReadBuildReport $Out
            $report.PSObject.Properties.Name | Should -Contain 'skippedLocales'
            @($report.skippedLocales).Count | Should -Be 0 -Because 'the build requested its locales and rendered them all'
        }
    }

    Context 'The data steps skip a whitespace-only parameter value' {
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog, $RscriptLog -ErrorAction SilentlyContinue
            $script:Out = Join-Path $TestDrive 'out-whitespace'
            # A value of spaces is a caller's silence, not a file name: the data step hands
            # each -P parameter to the R script as --<key> <value>, and R's own truthiness
            # reads '   ' as a value present, which would switch on a feature the caller
            # never asked for.
            $script:Result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $Dataset5 @(
                '-Token', $SyntheticToken, '-OutputDir', $Out,
                '-ReportingPeriodFrom', '2024-01-01', '-ReportingPeriodTo', '2026-10-31',
                '-ValidationExceptionFile', '   '
            )
        }

        It 'gives the R data step no validationExceptionFile argument' {
            Test-Path -LiteralPath $RscriptLog | Should -BeTrue
            $lines = Get-Content -LiteralPath $RscriptLog
            @($lines | Where-Object { $_ -ceq '--validationExceptionFile' }) | Should -BeNullOrEmpty -Because 'a whitespace-only value must not reach the R script, where R would read it as a named exception file'
        }

        It 'gives the render no validationExceptionFile pair' {
            $params = & $QuartoParams $QuartoLog
            @($params | Where-Object { $_ -clike 'validationExceptionFile:*' }) | Should -BeNullOrEmpty
        }

        It 'still renders' {
            $Result.Exit | Should -Be 0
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
